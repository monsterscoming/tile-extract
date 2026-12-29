@tool
class_name BattleBoardView
extends Control
## 云岭夜班。只读取战局：湿地与四消 → 物件 → 人物 → 意图、状态 → 雾幕。
## 插值、假血与回放队列只存在于视图。交互键统一由 HUD 根据改键设置展示。
const Marks := preload("res://scenes/ui/field_marks.gd")
const NIGHT := Color("091421")
const AMBER := Color("ffcf69")

@export_group("关卡与贴图")
@export var room: RaidRoom:
	set(value):
		if room != null and room.changed.is_connected(_layout_changed):
			room.changed.disconnect(_layout_changed)
		room = value
		if room != null:
			room.changed.connect(_layout_changed)
		_layout_changed()
@export var art: FieldArt:
	set(value):
		if art != null and art.changed.is_connected(queue_redraw):
			art.changed.disconnect(queue_redraw)
		art = value
		if art != null:
			art.changed.connect(queue_redraw)
		queue_redraw()
## 勾选后拖动 Board 四角即可使棋盘自动适配。
@export var fit_board := true:
	set(value):
		fit_board = value
		_layout_changed()
@export_range(24, 96) var tile_size: int = 48:
	set(value):
		tile_size = value
		queue_redraw()
	get:
		if fit_board and _fitted > 0:
			return _fitted
		return tile_size
@export_range(0.3, 0.8, 0.01) var token_radius := 0.54:
	set(value):
		token_radius = value
		queue_redraw()
@export_range(0.1, 1.0, 0.05) var symbol_alpha := 0.6:
	set(value):
		symbol_alpha = value
		queue_redraw()
## 编辑器全图预览，游戏按设置选择 32、64 或 96 像素。
var prefs := SettingsModel.DEFAULTS.duplicate()
var _fitted := 0


func apply_options(options: Dictionary) -> void:
	prefs = options.duplicate()
	_layout_changed()

var selected_chest := -1
## 仅决定撤离门挂锁和灯色。
var exit_blocked := false
## 元素选格模式（v1.3，battle.gd 写入）：合法目标格 / 光标格 / 道具 id（冷凝罐蓝白、燃素罐橙红）；只读，不写状态。
var _targeting := false
var _target_tool := ""
var _target_cells: Array[Vector2i] = []
var _target_cursor := Vector2i.ZERO
## 雾天圆形视野遮罩（v1.3 修订）：径向渐变贴图缓存（按可见半径 + 屏幕覆盖半径生成，只在变化时重建）。
var _fog_tex: GradientTexture2D = null
var _fog_key := ""
## 假血（v1.3）：任何有血条的单位（主角 / 敌人 / 和平中立者）受伤后，血条先保留一段亮色「滞留血量」，
## 等待 GHOST_HOLD 秒后以 max_hp / GHOST_DRAIN_TIME 的速度向左排空到真实血量；回血 / 重开立即贴合。
## key: "player" / 敌人 int id / "n%d" 中立者 id；值 {"value": float, "last": int, "delay": float}。纯表现层，不改模型。
const GHOST_HOLD := 0.35
const GHOST_DRAIN_TIME := 0.9
var _hp_fx: Dictionary = {}

const SMOOTH_SPEED := 14.0
const POPUP_DURATION := 0.6
const POPUP_RISE_PX := 22.0
const BANNER_DURATION := 1.15
## 四消动画两段：旧块先闪白放大碎掉，新块再从上方回弹落下。
const FX_CLEAR_TIME := 0.24
const FX_REFILL_TIME := 0.28
## 攻击动画时长（突进出刀 → 刀光 → 命中爆点 → 收势回位）。
const ATTACK_FX_TIME := 0.42
## 主角突进距离（×格子）：出刀瞬间 token 朝朝向冲出这么远再收回。
const ATTACK_LUNGE_CELLS := 0.50
## 保留旧皮肤的公开参数；新人物使用 32 像素透明轮廓，不再需要底托。
const UNIT_RADIUS_IMPORTANT := 0.68
const TILE_FILL_ALPHA := 0.13
const TILE_BORDER_ALPHA := 0.40
const TILE_GLYPH_ALPHA := 0.52
const FACING_ANCHOR := {
	"down": Vector2(10, 40), "up": Vector2(10, -19),
	"left": Vector2(-12, 10), "right": Vector2(33, 10),
}

var _pool_light: GradientTexture2D
var _model: BattleModel = null
var _move_hints: Array[Vector2i] = []
var _attack_hints: Array[Vector2i] = []
var _match_previews: Dictionary = {}
var _window_cells: Array[Vector2i] = []
var _window_remaining: float = 0.0
## 窗口总时长（倒计时进度条的分母；set_window 时记下，update_window 不改）
var _window_total: float = 0.0
var _window_move: Vector2i = Vector2i.ZERO
var _window_parry: bool = false
var _window_active: bool = false

# 位置/朝向的视觉插值（token："player" 或 "e<id>"）
var _visual_pos: Dictionary = {}
var _facing_angle: float = 0.0

# 操作反馈：震屏 + 浮动文字 + 顶部效果横幅
var _shake_time: float = 0.0
var _shake_magnitude: float = 0.0
var _popups: Array[Dictionary] = []
var _banner: Dictionary = {}
var _banner_style: StyleBoxFlat = null

# 四消动画队列：每项 = 一次 MatchResolvedEvent（旧色/新色/主角格/弹窗文案），按顺序逐个播
var _fx_queue: Array[Dictionary] = []
var _active_fx: Dictionary = {}
var _fx_time: float = 0.0
## 动画期间"静止显示色"：还没轮到 / 已经播完的格子用它，而不是 Model 里已经被重刷后的最终色
var _fx_rest_colors: Dictionary = {}
var _particles: Array[Dictionary] = []

# 攻击动画（AttackResolvedEvent）：突进 + 刀光 + 命中爆点；伤害弹窗直接复用 _popups
var _attack_fx: Dictionary = {}
var _attack_time: float = 0.0
var _clock: float = 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(_layout_changed)
	_layout_changed()
	set_process(not Engine.is_editor_hint())


func _layout_changed() -> void:
	if not is_inside_tree():
		return
	if room != null and room.problem().is_empty():
		var lines := room.rows()
		_fitted = maxi(1, floori(minf((size.x - 16) / lines[0].length(), (size.y - 16) / lines.size())))
		if not Engine.is_editor_hint():
			var base := 32 * (int(prefs.zoom) + 1)
			_fitted = maxi(32, floori(base * size.y / 720.0 / 32.0) * 32)
	else:
		_fitted = 0
	if Engine.is_editor_hint():
		update_configuration_warnings()
	queue_redraw()


func _get_configuration_warnings() -> PackedStringArray:
	if room == null:
		return ["请指定关卡资源 Room。"]
	return [room.problem()] if not room.problem().is_empty() else []


## 统一按 32px 源格绘制；资源槽清空时用简明几何色块兜底。
func _stamp(key: String, rect: Rect2, tint := Color.WHITE, fallback := Color.TRANSPARENT) -> void:
	var sprite: Texture2D
	if art != null:
		if key in FieldArt.DETAIL_CELLS:
			sprite = art.detail(key)
		elif key in art:
			sprite = art.get(key) as Texture2D
	if sprite != null:
		draw_texture_rect(sprite, rect, false, tint)
	elif fallback.a > 0.0:
		draw_rect(rect, fallback * tint)


## 灯位固定在世界格，不随摄像机或重绘抖动。自定义整墙时不夹入默认砖墙。
func _wall_key(pos: Vector2i) -> String:
	if art == null or not art.wall is AtlasTexture or (art.wall as AtlasTexture).atlas != art.night_sheet:
		return "wall"
	match posmod(pos.x + pos.y * 7 + pos.y % 3, 11):
		1, 2: return "window"
		6: return "lamp"
		4: return "pipe"
		9: return "ivy"
	return "wall"


func _wall(rect: Rect2, pos: Vector2i, gravity := "") -> void:
	_stamp(_wall_key(pos) if gravity.is_empty() else "wall", rect, Color.WHITE, Color("101c2a"))
	if not gravity.is_empty() and tile_size >= 12:
		PixelUI.draw_gravity_arrow(self, rect.position, tile_size / 32.0, 8, 8, gravity)


func _reflect(rect: Rect2, pos: Vector2i) -> void:
	var above := pos + Vector2i.UP
	if above.y < 0:
		return
	var key := _wall_key(above)
	if key != "lamp" and key != "window":
		return
	if Engine.is_editor_hint():
		if room.rows()[above.y][above.x] != "#":
			return
	elif not _model.known(above) or not _model.is_wall(above) or _model.is_lava(above) or _model.is_gravity_wall(above):
		return
	_stamp("warm_pool" if key == "lamp" else "cold_pool", rect)


## 反射高光在单格像素层，漫光用共用渐变跨格衰减。逐格裁剪，不照亮未探明区域。
func _draw_wet_light(origin: Vector2, source: Vector2i, warm: bool) -> void:
	if _pool_light == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
		grad.colors = PackedColorArray([Color.WHITE, Color("ffffffaa"), Color("ffffff37"), Color("ffffff00")])
		_pool_light = GradientTexture2D.new()
		_pool_light.gradient = grad
		_pool_light.fill = GradientTexture2D.FILL_RADIAL
		_pool_light.fill_from = Vector2(0.5, 0.5)
		_pool_light.fill_to = Vector2(1.0, 0.5)
		_pool_light.width = 96
		_pool_light.height = 128
	var tint := Color("ffa25042") if warm else Color("8acbf72e")
	for y: int in range(-1, 3):
		for x: int in range(-1, 2):
			var pos := source + Vector2i(x, y)
			if not _model.in_bounds(pos) or not _model.known(pos):
				continue
			var uv := Rect2((x + 1) * 32, (y + 1) * 32, 32, 32)
			draw_texture_rect_region(_pool_light, _cell_rect(origin, pos, 0), uv, tint)


func _draw_color_tile(origin: Vector2, pos: Vector2i, color: String, alpha: float, scale: float, y_offset: float, flash: float, x_offset: float = 0.0) -> void:
	var base := _cell_rect(origin, pos, 0)
	var extent := base.size * scale
	var rect := Rect2((base.get_center() - extent * 0.5 + Vector2(x_offset, y_offset)).round(), extent)
	var tint := Color(0.80, 0.85, 0.94, alpha)
	if color.is_empty():
		_stamp("spent", rect, tint, Color("162535"))
	else:
		_stamp("floor_" + color, rect, tint, NIGHT.lerp(BattleCatalog.color_of(color), 2.0 * TILE_FILL_ALPHA))
	var grain := posmod(pos.x * 17 + pos.y * 13 + pos.x * pos.y * 3, 29)
	if grain < 4:
		_stamp("ripple", rect, tint)
	elif grain == 8:
		_stamp("drain", rect, tint)
	if rect == base:
		_reflect(rect, pos)
	if not color.is_empty() and tile_size >= 12:
		_stamp(color, rect, Color(Color.WHITE, symbol_alpha * alpha * 0.75))
	if flash > 0 and prefs.flash:
		draw_rect(rect, Color(1, 1, 1, flash * alpha * 0.65))


func _paint_terrain(origin: Vector2, pos: Vector2i, kind: String) -> void:
	var rect := _cell_rect(origin, pos, 0)
	_stamp(kind, rect, Color.WHITE, TerrainCatalog.color_of(kind).darkened(0.48))
	if kind in ["water", "swamp", "ice"]:
		_reflect(rect, pos)


func _badge(rect: Rect2, key: String, x: int, y: int, fallback: Color) -> void:
	var u := rect.size.x / 32.0
	_stamp(key, Rect2(rect.position + Vector2(x, y) * u, Vector2.ONE * 10 * u), Color.WHITE, fallback)


func _corners(rect: Rect2, color: Color, reach := 0.18) -> void:
	var w := maxf(1.0, rect.size.x / 25.0)
	var span := rect.size.x * reach
	for d: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var p := rect.get_center() + d * (rect.size.x * 0.5 - w)
		draw_polyline(PackedVector2Array([p - Vector2(span * d.x, 0), p, p - Vector2(0, span * d.y)]), color, w)


func _draw_penalty_mark(origin: Vector2, pos: Vector2i) -> void:
	var rect := _cell_rect(origin, pos, 0)
	_badge(rect, "hazard", 0, 21, Color.SALMON)
	draw_rect(Rect2(rect.position + rect.size * Vector2(0, 0.94), rect.size * Vector2(1, 0.06)), Color("d95639"))


func _draw_portal_mark(origin: Vector2, pos: Vector2i) -> void:
	var rect := _cell_rect(origin, pos, 0)
	for i: int in range(4):
		var angle := i * PI * 0.5
		draw_arc(rect.get_center(), tile_size * 0.35, angle + 0.3, angle + 1.27, 8, Color("76c6dc"), maxf(1, tile_size / 24.0))


func _draw_portal(origin: Vector2, pos: Vector2i, ready: bool) -> void:
	_stamp("portal", _cell_rect(origin, pos, 0), Color.WHITE if ready else Color("726f80"), PixelUI.CYAN)


## 预览只读 RaidRoom，不创建战局或滚随机数。
func _draw_preview() -> void:
	if room == null or not room.problem().is_empty():
		draw_string(get_theme_default_font(), Vector2(8, 32), "请选择 Room" if room == null else room.problem(), HORIZONTAL_ALIGNMENT_LEFT, size.x, 16, Color.SALMON)
		return
	var rows := room.rows()
	var origin := ((size - Vector2(rows[0].length(), rows.size()) * tile_size) * 0.5).round()
	for y: int in range(rows.size()):
		for x: int in range(rows[y].length()):
			var pos := Vector2i(x, y)
			var key: String = rows[y][x]
			var terrain := TerrainCatalog.by_glyph(key)
			if terrain != "":
				_paint_terrain(origin, pos, terrain)
			elif RaidRoom.is_wall_symbol(key):
				_wall(_cell_rect(origin, pos, 0), pos, key if key in RaidRoom.GRAVITY else "")
			else:
				_draw_color_tile(origin, pos, BattleCatalog.tile_color_for(key), 1, 1, 0, 0)
				if BattleCatalog.is_penalty_glyph(key):
					_draw_penalty_mark(origin, pos)
				elif BattleCatalog.is_portal_glyph(key):
					_draw_portal_mark(origin, pos)
	var features := room.features()
	features[room.spawn] = "runner"
	features[room.exit_cell] = "exit"
	for cell: Vector2i in room.sub_portals:
		features[cell] = "sub_portal"
	for cell: Vector2i in features:
		var kind: String = features[cell]
		var rect := _cell_rect(origin, cell, 0)
		if kind in RaidRoom.UNITS or kind in RaidRoom.PADS or kind in ["runner", "scavenger", "exit", "sub_portal"]:
			_stamp(kind, rect, Color.WHITE, Color.WHITE if kind == "runner" else Color.SALMON)
		else:
			_stamp("chest", rect, Color.WHITE, AMBER)
		if kind in TurnDevices.RULES:
			_countdown(rect, TurnDevices.remaining(kind, 0))


func camera_origin() -> Vector2:
	if _model == null:
		return Vector2.ZERO
	var extent := Vector2(_model.width, _model.height) * tile_size
	var base := (size - extent) * 0.5
	var focus := (_visual_cell("player", Vector2(_model.player_pos)) + Vector2.ONE * 0.5) * tile_size
	for axis: int in [0, 1]:
		if extent[axis] > size[axis]:
			var edge := size[axis] * 0.14 if (_model.reveal_radius > 0 or _model.sight_radius > 0) else 0.0
			base[axis] = clampf(size[axis] * 0.5 - focus[axis], size[axis] - extent[axis] - edge, edge)
	return base.round()


## move_hints：当前可走的相邻格；attack_hints：当前武器命中预览格；
## match_previews：{目标格: 主消颜色}（走上去会触发四消的相邻格，金框提示）。
func set_state(model: BattleModel, move_hints: Array[Vector2i] = [], attack_hints: Array[Vector2i] = [], match_previews: Dictionary = {}) -> void:
	if model != _model:
		_hp_fx.clear()
	_model = model
	_move_hints = move_hints
	_attack_hints = attack_hints
	_match_previews = match_previews
	_sync_visual_tokens()
	queue_redraw()


## 元素选格模式（v1.3）：合法目标格 / 光标格 / 道具 id（空串 = 退出）。
func set_targeting(active: bool, tool_id: String, cells: Array[Vector2i], cursor: Vector2i) -> void:
	_targeting = active
	_target_tool = tool_id
	_target_cells = cells.duplicate()
	_target_cursor = cursor
	queue_redraw()


func set_window(cells: Array[Vector2i], remaining: float) -> void:
	_window_cells = cells
	_window_remaining = remaining
	_window_total = maxf(0.01, remaining)
	_window_move = Vector2i.ZERO
	_window_parry = false
	_window_active = true
	queue_redraw()


func update_window(remaining: float, move: Vector2i, parry: bool = false) -> void:
	_window_remaining = remaining
	_window_move = move
	_window_parry = parry
	queue_redraw()


func clear_window() -> void:
	_window_active = false
	_window_cells.clear()
	_window_move = Vector2i.ZERO
	_window_parry = false
	queue_redraw()


## 轻微震屏，magnitude 是像素级抖动幅度（受击越重传越大）。
func shake(magnitude: float, duration: float = 0.18) -> void:
	_shake_magnitude = maxf(_shake_magnitude, magnitude * float(prefs.shake) / 100.0)
	_shake_time = maxf(_shake_time, duration)


## 在某个格子上方弹出一个淡出上浮的文字（伤害数字/治疗数字/消除能量数字）。
## offset：额外像素偏移（同一格要叠两条弹窗时用，比如伤害数字 + 击杀）。
func spawn_popup(cell: Vector2i, text: String, color: Color, duration: float = POPUP_DURATION, font_size: int = 16, offset: Vector2 = Vector2.ZERO) -> void:
	_popups.append({"cell": Vector2(cell), "text": text, "color": color, "t": 0.0, "duration": duration, "size": font_size, "offset": offset})


## 顶部横幅弹窗：多行文字 + 主色描边，淡入停留后淡出（四消后的效果说明用它）。
func spawn_banner(lines: Array[String], color: Color, duration: float = BANNER_DURATION) -> void:
	_banner = {"lines": lines.duplicate(), "color": color, "t": 0.0, "duration": duration}
	queue_redraw()


## 收到一次四消结算事件：入队一段回放（清旧块 → 落新块）+ 顶部效果横幅 + 能量浮字。
func play_match_fx(event: MatchResolvedEvent) -> void:
	if event == null:
		return
	var cleared_lookup: Dictionary = {}
	for c: Vector2i in event.cleared_cells:
		cleared_lookup[c] = true
	var move_from: Dictionary = {}
	for m: Dictionary in event.moves:
		var to_raw: Variant = m.get("to", null)
		var from_raw: Variant = m.get("from", null)
		if to_raw is Vector2i and from_raw is Vector2i:
			move_from[to_raw] = from_raw
	var cells: Array[Dictionary] = []
	var seen: Dictionary = {}
	for key: Variant in event.before_colors.keys():
		if not (key is Vector2i):
			continue
		var cell: Vector2i = key as Vector2i
		seen[cell] = true
		var before: String = String(event.before_colors[key])
		var after: String = String(event.after_colors.get(key, before))
		var entry: Dictionary = {"cell": cell, "before": before, "after": after, "cleared": cleared_lookup.has(cell)}
		if move_from.has(cell):
			entry["from"] = move_from[cell]
		cells.append(entry)
		if not _fx_rest_colors.has(cell):
			_fx_rest_colors[cell] = before
	# 兜底：事件没有给出颜色表的被清格，用模型当前色直接补（正常路径不会走到）
	for cell: Vector2i in event.cleared_cells:
		if seen.has(cell):
			continue
		var fallback_color: String = _model.tile_color(cell) if _model != null else ""
		cells.append({"cell": cell, "before": fallback_color, "after": fallback_color, "cleared": true})
	var color: Color = BattleCatalog.color_of(event.main_color)
	_fx_queue.append({
		"cells": cells,
		"player_pos": event.player_pos,
		"combo": event.combo,
		"color": color,
		"lines": _match_banner_lines(event),
		"energy_gained": event.energy_gained,
	})
	if _active_fx.is_empty():
		_start_next_fx()
	queue_redraw()


## 收到一次攻击结算事件：主角朝朝向突进出刀 → 刀光 → 命中爆点；并立刻弹出伤害数字（击杀附「击杀！」/ 挥空弹「挥空」）。
## 弹窗文字绑定事件（指定落点、字号更大），保证"打没打中"一眼可见（击杀的敌人已从 Model 移除，不能靠血条差分）。
func play_attack_fx(event: AttackResolvedEvent) -> void:
	if event == null:
		return
	var color: Color = BattleCatalog.color_of(event.weapon_color) if event.weapon_color != "" else Color(1.0, 0.56, 0.24)
	var targets: Array[Dictionary] = []
	for t: Dictionary in event.targets:
		targets.append(t.duplicate(true))
	var hit_cells: Array[Vector2i] = []
	for c: Vector2i in event.hit_cells:
		hit_cells.append(c)
	_attack_fx = {
		"attacker_pos": event.attacker_pos,
		"facing": event.facing if event.facing != Vector2i.ZERO else Vector2i(1, 0),
		"color": color,
		"hit_cells": hit_cells,
		"targets": targets,
		"whiff": event.whiff,
		"label": event.label,
	}
	_attack_time = 0.0
	shake(3.6 if not targets.is_empty() else 2.2, 0.20)
	if targets.is_empty() or event.whiff:
		spawn_popup(event.attacker_pos, "挥空", Color(0.82, 0.85, 0.92), 0.85, 19)
	for t: Dictionary in targets:
		var cell: Vector2i = t.get("cell", Vector2i.ZERO)
		var dmg: int = int(t.get("damage", 0))
		var killed: bool = bool(t.get("killed", false))
		var dmg_color: Color = Color(1.0, 0.90, 0.36) if not killed else Color(1.0, 0.56, 0.32)
		spawn_popup(cell, "-%d" % dmg, dmg_color, 1.0, 26)
		if killed:
			spawn_popup(cell, "击杀！", Color(1.0, 0.42, 0.32), 1.0, 17, Vector2(0.0, -26.0))
	queue_redraw()


## 还有消除/攻击动画在排队或播放中（battle.gd 会等它播完再进敌方阶段，避免动画被敌方行动打断）。
func has_active_fx() -> bool:
	return not _fx_queue.is_empty() or not _active_fx.is_empty() or not _attack_fx.is_empty()


## 等当前所有消除动画播完（逐帧等待；只在场景树里运行时有意义）。
func wait_fx_done() -> void:
	while has_active_fx():
		await get_tree().process_frame


## 清空所有临时表现（重置战斗 / 切场景时用），不碰 Model。
func reset_view() -> void:
	_visual_pos.clear()
	_facing_angle = 0.0
	selected_chest = -1
	clear_fx()


func clear_fx() -> void:
	_fx_queue.clear()
	_active_fx = {}
	_fx_time = 0.0
	_fx_rest_colors.clear()
	_particles.clear()
	_attack_fx = {}
	_attack_time = 0.0
	_banner = {}
	_popups.clear()
	_shake_time = 0.0
	_shake_magnitude = 0.0
	queue_redraw()


func _match_banner_lines(event: MatchResolvedEvent) -> Array[String]:
	var penalty_line: String = ""
	if not event.penalty_cells.is_empty():
		var sname: String = String(BattleCatalog.status(BattleModel.PENALTY_STATUS_ID).get("name", "滞重"))
		penalty_line = "污染色块 ×%d 不给能量 · %s +%d" % [event.penalty_cells.size(), sname, int(event.status_added.get(BattleModel.PENALTY_STATUS_ID, 0))]
	if _model != null and _model.in_raid():
		var name_text := String(BattleCatalog.weapon(event.equipped_color).get("name", ""))
		var result: Array[String] = ["%s   /   %d 能量" % [name_text, event.energy_after]]
		if event.combo > 1:
			result[0] += "   ×%d" % event.combo
		if penalty_line != "":
			result.append(penalty_line)
		if not event.portal_cells.is_empty():
			result.append("传送门色块 ×%d 已开门" % event.portal_cells.size())
		return result
	var parts: Array[String] = []
	for color: String in BattleCatalog.COLOR_ORDER:
		if event.color_counts.has(color):
			parts.append("%s×%d" % [BattleCatalog.color_name(color), int(event.color_counts[color])])
	var title: String = "四消！" if event.combo <= 1 else "四消连击 ×%d！" % event.combo
	var weapon: Dictionary = BattleCatalog.weapon(event.equipped_color)
	var weapon_name: String = String(weapon.get("name", event.equipped_color))
	var lines: Array[String] = [
		"%s  %s + 主角" % [title, "、".join(parts)],
		"装备【%s】　能量 +%d（%d/%d）" % [weapon_name, event.energy_gained, event.energy_after, BattleModel.ENERGY_MAX],
	]
	if penalty_line != "":
		lines.append(penalty_line)
	if not event.portal_cells.is_empty():
		lines.append("传送门色块 ×%d 已开门" % event.portal_cells.size())
	return lines


func _start_next_fx() -> void:
	if _fx_queue.is_empty():
		_active_fx = {}
		# 队列清空时 Model 里的颜色已经是最后一步的新色，静止显示色可以丢掉了
		_fx_rest_colors.clear()
		return
	_active_fx = _fx_queue.pop_front()
	_fx_time = 0.0
	var cells_raw: Variant = _active_fx.get("cells", [])
	if cells_raw is Array:
		for entry_raw: Variant in cells_raw:
			if not (entry_raw is Dictionary):
				continue
			var entry: Dictionary = entry_raw
			var before: String = String(entry.get("before", ""))
			if before == "" or not bool(entry.get("cleared", true)):
				continue
			var col: Color = BattleCatalog.color_of(before)
			var cell: Vector2i = entry.get("cell", Vector2i.ZERO)
			# 粒子坐标相对棋盘左上角（origin），画的时候再叠 origin
			var center_px: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * float(tile_size)
			for _k: int in range(5):
				var ang: float = randf() * TAU
				var spd: float = randf_range(45.0, 140.0)
				var life: float = randf_range(0.22, 0.40)
				_particles.append({
					"pos": center_px + Vector2(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0)),
					"vel": Vector2(cos(ang), sin(ang)) * spd,
					"life": life,
					"max_life": life,
					"color": col,
					"radius": randf_range(1.8, 3.4),
				})
	var combo: int = int(_active_fx.get("combo", 1))
	shake(1.2 + 0.5 * float(combo), 0.14)
	var energy_gained: int = int(_active_fx.get("energy_gained", 0))
	if energy_gained > 0:
		# 上移一格内高度，避免落在主角顶部生命条上。
		spawn_popup(_active_fx.get("player_pos", Vector2i.ZERO), "+%d 能量" % energy_gained, Color(1.0, 0.86, 0.35), 0.85, 15, Vector2(0.0, -float(tile_size) * 0.62))
	var lines_raw: Variant = _active_fx.get("lines", null)
	if lines_raw is Array:
		var lines: Array[String] = []
		for l: Variant in lines_raw:
			lines.append(String(l))
		if prefs.banners:
			spawn_banner(lines, _active_fx.get("color", Color(1.0, 0.9, 0.5)))


func _finish_active_fx() -> void:
	var cells_raw: Variant = _active_fx.get("cells", [])
	if cells_raw is Array:
		for entry_raw: Variant in cells_raw:
			if not (entry_raw is Dictionary):
				continue
			var entry: Dictionary = entry_raw
			_fx_rest_colors[entry.get("cell", Vector2i.ZERO)] = String(entry.get("after", ""))
	_active_fx = {}
	_start_next_fx()


func _process(delta: float) -> void:
	if _model == null:
		return
	var moving: bool = false
	_clock += delta
	if _update_hp_ghosts(delta):
		moving = true
	for token: String in _visual_pos.keys():
		var target: Vector2 = _visual_pos[token]["target"]
		var current: Vector2 = _visual_pos[token]["pos"]
		if current.distance_to(target) > 0.001:
			current = current.lerp(target, clampf(delta * SMOOTH_SPEED, 0.0, 1.0))
			_visual_pos[token]["pos"] = current
			moving = true
	var target_angle: float = Vector2(_facing_vector()).angle()
	if absf(angle_difference(_facing_angle, target_angle)) > 0.001:
		_facing_angle = lerp_angle(_facing_angle, target_angle, clampf(delta * SMOOTH_SPEED, 0.0, 1.0))
		moving = true
	if _shake_time > 0.0:
		_shake_time = maxf(0.0, _shake_time - delta)
		if _shake_time <= 0.0:
			_shake_magnitude = 0.0
		moving = true
	if not _active_fx.is_empty():
		_fx_time += delta
		if _fx_time >= FX_CLEAR_TIME + FX_REFILL_TIME:
			_finish_active_fx()
		moving = true
	if not _attack_fx.is_empty():
		_attack_time += delta
		if _attack_time >= ATTACK_FX_TIME:
			_attack_fx = {}
		moving = true
	if _targeting or _model.weather in ["rain", "heat", "cold"] or _model.player_hp <= _model.player_max_hp * PixelUI.HP_CRIT_RATIO:
		moving = true
	if not _particles.is_empty():
		_update_particles(delta)
		moving = true
	if not _banner.is_empty():
		_banner["t"] = float(_banner["t"]) + delta
		if float(_banner["t"]) >= float(_banner["duration"]):
			_banner = {}
		moving = true
	if not _popups.is_empty():
		var i: int = _popups.size() - 1
		while i >= 0:
			_popups[i]["t"] = float(_popups[i]["t"]) + delta
			var duration: float = float(_popups[i].get("duration", POPUP_DURATION))
			if float(_popups[i]["t"]) >= duration:
				_popups.remove_at(i)
			i -= 1
		moving = true
	if moving:
		queue_redraw()


func _update_particles(delta: float) -> void:
	var i: int = _particles.size() - 1
	while i >= 0:
		var p: Dictionary = _particles[i]
		var vel: Vector2 = p.get("vel", Vector2.ZERO)
		vel += Vector2(0.0, 260.0) * delta
		p["vel"] = vel
		p["pos"] = (p.get("pos", Vector2.ZERO) as Vector2) + vel * delta
		p["life"] = float(p.get("life", 0.0)) - delta
		if float(p["life"]) <= 0.0:
			_particles.remove_at(i)
		i -= 1


func _facing_vector() -> Vector2i:
	var f: Vector2i = _model.facing if _model != null else Vector2i(1, 0)
	return f if f != Vector2i.ZERO else Vector2i(1, 0)


## 把 _visual_pos 的 token 集合同步成"玩家 + 存活敌人 + 和平中立者"：新 token 直接定位到目标格
## （不从远处滑进来），消失的 token（敌人死亡 / 中立者被激怒或离开）直接丢弃，避免字典无限增长。
func _sync_visual_tokens() -> void:
	if _model == null:
		return
	var keep: Dictionary = {}
	_set_visual_target("player", Vector2(_model.player_pos))
	keep["player"] = true
	for enemy: Dictionary in _model.get_enemies():
		var token: String = "e%d" % int(enemy.get("id", -1))
		# 被激怒的中立者：把原和平 token "n<origin>" 的视觉位置继承过来，避免这一拍跳格
		if bool(enemy.get("neutral", false)) and int(enemy.get("origin_id", -1)) >= 0:
			var origin_token: String = "n%d" % int(enemy.get("origin_id", -1))
			if _visual_pos.has(origin_token) and not _visual_pos.has(token):
				_visual_pos[token] = _visual_pos[origin_token]
		_set_visual_target(token, Vector2(enemy.get("pos", Vector2i.ZERO)))
		keep[token] = true
	for neutral: Dictionary in _model.get_neutrals():
		var token: String = "n%d" % int(neutral.get("id", -1))
		_set_visual_target(token, Vector2(neutral.get("pos", Vector2i.ZERO)))
		keep[token] = true
	for token: String in _visual_pos.keys():
		if not keep.has(token):
			_visual_pos.erase(token)


func _set_visual_target(token: String, target: Vector2) -> void:
	if _visual_pos.has(token):
		_visual_pos[token]["target"] = target
	else:
		_visual_pos[token] = {"pos": target, "target": target}


func _visual_cell(token: String, fallback: Vector2) -> Vector2:
	if _visual_pos.has(token):
		return _visual_pos[token]["pos"]
	return fallback


func _cell_rect(origin: Vector2, pos: Vector2i, inset: float) -> Rect2:
	return _cell_rect_f(origin, Vector2(pos), inset)


func _cell_rect_f(origin: Vector2, pos: Vector2, inset: float) -> Rect2:
	return Rect2(origin + pos * float(tile_size), Vector2(tile_size, tile_size)).grow(-inset)


## 假血追踪（v1.3，纯表现层）：读模型当前血量，维护每个有血条单位的滞留血量与延迟。
## 返回这一帧是否仍有假血在显示 / 排空（用于触发重绘）。
func _update_hp_ghosts(delta: float) -> bool:
	var was_active := false
	for k: Variant in _hp_fx.keys():
		if float(_hp_fx[k]["value"]) > float(_hp_fx[k]["last"]) + 0.4:
			was_active = true
			break
	var seen := {}
	_track_hp_ghost("player", _model.player_hp, _model.player_max_hp, delta, seen)
	for enemy: Dictionary in _model.get_enemies():
		_track_hp_ghost(int(enemy.get("id", -1)), int(enemy.get("hp", 0)), int(enemy.get("max_hp", 1)), delta, seen)
	for neutral: Dictionary in _model.get_neutrals():
		_track_hp_ghost("n%d" % int(neutral.get("id", -1)), int(neutral.get("hp", 0)), int(neutral.get("max_hp", 1)), delta, seen)
	for k: Variant in _hp_fx.keys():
		if not seen.has(k):
			_hp_fx.erase(k)
	var active := false
	for k: Variant in _hp_fx.keys():
		if float(_hp_fx[k]["value"]) > float(_hp_fx[k]["last"]) + 0.4:
			active = true
			break
	return active or was_active


func _track_hp_ghost(key: Variant, hp: int, max_hp: int, delta: float, seen: Dictionary) -> void:
	seen[key] = true
	if not _hp_fx.has(key):
		_hp_fx[key] = {"value": float(hp), "last": hp, "delay": 0.0}
		return
	var fx: Dictionary = _hp_fx[key]
	var prev_last: int = int(fx["last"])
	var ghost: float = float(fx["value"])
	if hp > prev_last or ghost < float(hp) - 0.4:
		# 回血 / 重开 / 新关卡：假血直接贴回真实血量
		fx["value"] = float(hp)
		fx["last"] = hp
		fx["delay"] = 0.0
		return
	if hp < prev_last:
		# 新受伤：从上一帧血量起保留滞留块，并重置等待时间
		ghost = maxf(ghost, float(prev_last))
		fx["value"] = ghost
		fx["delay"] = GHOST_HOLD
	fx["last"] = hp
	if float(fx["delay"]) > 0.0:
		fx["delay"] = maxf(0.0, float(fx["delay"]) - delta)
	elif ghost > float(hp):
		var drain: float = maxf(1.0, float(max_hp) / GHOST_DRAIN_TIME) * delta
		fx["value"] = maxf(float(hp), ghost - drain)


## 某单位当前应显示的假血血量（int）；没有滞留时等于真实血量。
func _ghost_of(key: Variant, hp: int, max_hp: int) -> int:
	if not _hp_fx.has(key):
		return hp
	var g: float = float(_hp_fx[key].get("value", hp))
	if g <= float(hp) + 0.4:
		return hp
	return clampi(int(round(g)), hp, max_hp)


func _chest_highlight_id() -> int:
	if _model == null:
		return -1
	if _model.phase != "player" and _model.phase != "win":
		return -1
	if selected_chest >= 0 and _model.chest_in_reach(selected_chest):
		return selected_chest - BattleModel.CHEST_CONTAINER_BASE
	var chest: Dictionary = _model.chest_near(_model.player_pos, 1)
	if chest.is_empty():
		return -1
	return int(chest.get("id", -1))


## 休眠敌人的触发边界只标短线，不在每个格子上再套一重框。
func _draw_aggro_range(origin: Vector2, enemy_pos: Vector2i, aggro_range: int) -> void:
	if _model == null or aggro_range <= 0:
		return
	for y: int in range(maxi(0, enemy_pos.y - aggro_range), mini(_model.height, enemy_pos.y + aggro_range + 1)):
		for x: int in range(maxi(0, enemy_pos.x - aggro_range), mini(_model.width, enemy_pos.x + aggro_range + 1)):
			if absi(x - enemy_pos.x) + absi(y - enemy_pos.y) != aggro_range:
				continue
			var pos := Vector2i(x, y)
			if not _model.known(pos) or _model.is_wall(pos) or _model.has_chest_at(pos):
				continue
			var rect := _cell_rect(origin, pos, 0)
			draw_rect(Rect2(rect.position + rect.size * Vector2(0.39, 0.83), rect.size * Vector2(0.22, 0.045)), Color("dfab5e99"))


## 攻击突进量（0..1）：前 32% 时间朝朝向冲出，之后收回原位。
func _attack_lunge() -> float:
	if _attack_fx.is_empty():
		return 0.0
	var tn: float = clampf(_attack_time / ATTACK_FX_TIME, 0.0, 1.0)
	var out_t: float = clampf(tn / 0.32, 0.0, 1.0)
	var back_t: float = clampf((tn - 0.36) / 0.64, 0.0, 1.0)
	return ease(out_t, 0.35) * (1.0 - ease(back_t, 0.5))


## 受击后仰：被攻击命中的敌人，在命中相位朝攻击方向后仰一段再弹回。
func _enemy_hit_kick(eid: int) -> Vector2:
	if _attack_fx.is_empty():
		return Vector2.ZERO
	var ip: float = clampf((_attack_time / ATTACK_FX_TIME - 0.22) / 0.50, 0.0, 1.0)
	if ip <= 0.0 or ip >= 1.0:
		return Vector2.ZERO
	var targets_raw: Variant = _attack_fx.get("targets", [])
	if not (targets_raw is Array):
		return Vector2.ZERO
	for t_raw: Variant in targets_raw:
		if t_raw is Dictionary and int((t_raw as Dictionary).get("enemy_id", -1)) == eid:
			var facing: Vector2i = _attack_fx.get("facing", Vector2i(1, 0))
			if facing == Vector2i.ZERO:
				facing = Vector2i(1, 0)
			return Vector2(facing) * sin(ip * PI) * 7.0
	return Vector2.ZERO


## 画攻击动效：主角面前的扇形刀光 + 每个命中格的闪白/扩散光环/放射线（击杀再加红环与更多射线）。
func _draw_attack_fx(origin: Vector2, _font: Font) -> void:
	if _attack_fx.is_empty():
		return
	var tn: float = clampf(_attack_time / ATTACK_FX_TIME, 0.0, 1.0)
	var facing: Vector2i = _attack_fx.get("facing", Vector2i(1, 0))
	if facing == Vector2i.ZERO:
		facing = Vector2i(1, 0)
	var dir: Vector2 = Vector2(facing).normalized()
	var ang: float = dir.angle()
	var color: Color = _attack_fx.get("color", Color(1.0, 0.6, 0.3))
	var s: float = float(tile_size)
	var attacker: Vector2i = _attack_fx.get("attacker_pos", Vector2i.ZERO)
	# 1) 刀光：在主角面前扫出扇形弧（先快后慢扫出，随命中淡出）
	var sweep_t: float = clampf((tn - 0.12) / 0.38, 0.0, 1.0)
	if sweep_t > 0.0 and tn < 0.88:
		var fade: float = 1.0 - clampf((tn - 0.48) / 0.40, 0.0, 1.0)
		var front: Vector2 = origin + (Vector2(attacker) + Vector2(0.5, 0.5)) * s + dir * s * 0.62
		var r: float = s * 0.78
		var a0: float = ang - 1.30
		var a1: float = a0 + 2.60 * ease(sweep_t, 0.45)
		draw_arc(front, r, a0, a1, 20, Color(color.r, color.g, color.b, 0.85 * fade), 7.0)
		draw_arc(front, r - 6.0, a0 + 0.10, a1, 20, Color(1.0, 1.0, 1.0, 0.92 * fade), 2.6)
	# 2) 命中范围格：短暂高亮（让玩家看清这一刀覆盖了哪些格）
	var hit_cells_raw: Variant = _attack_fx.get("hit_cells", [])
	if hit_cells_raw is Array:
		for c_raw: Variant in hit_cells_raw:
			if c_raw is Vector2i:
				var cell: Vector2i = c_raw
				var crect: Rect2 = _cell_rect(origin, cell, 4.0)
				draw_rect(crect, Color(1.0, 0.92, 0.55, 0.15 * (1.0 - tn)), true)
	# 3) 命中爆点：闪白 + 扩散光环 + 放射线
	var targets_raw: Variant = _attack_fx.get("targets", [])
	if not (targets_raw is Array):
		return
	for t_raw: Variant in targets_raw:
		if not (t_raw is Dictionary):
			continue
		var t: Dictionary = t_raw
		var ip: float = clampf((tn - 0.22) / 0.50, 0.0, 1.0)
		if ip <= 0.0 or ip >= 1.0:
			continue
		var cell: Vector2i = t.get("cell", Vector2i.ZERO)
		var killed: bool = bool(t.get("killed", false))
		var c: Vector2 = origin + (Vector2(cell) + Vector2(0.5, 0.5)) * s
		var fade2: float = 1.0 - ip
		draw_circle(c, s * (0.20 + 0.34 * ip), Color(1.0, 1.0, 1.0, 0.55 * fade2))
		draw_arc(c, s * (0.30 + 0.44 * ip), 0.0, TAU, 28, Color(color.r, color.g, color.b, 0.90 * fade2), 3.5)
		if killed:
			draw_arc(c, s * (0.42 + 0.62 * ip), 0.0, TAU, 32, Color(1.0, 0.45, 0.32, 0.85 * fade2), 3.0)
		var rays: int = 12 if killed else 8
		for i: int in range(rays):
			var ra: float = TAU * float(i) / float(rays) + 0.25
			var rd: Vector2 = Vector2(cos(ra), sin(ra))
			var r0: float = s * (0.14 + 0.30 * ip)
			var r1: float = r0 + s * (0.26 if killed else 0.18) * (0.4 + 0.6 * fade2)
			draw_line(c + rd * r0, c + rd * r1, Color(1.0, 0.96, 0.78, 0.95 * fade2), 2.6)


func _draw_objects(origin: Vector2, items: Dictionary) -> void:
	if _model.in_raid() and _model.known(_model.exit_cell):
		_stamp("exit", _cell_rect(origin, _model.exit_cell, 0), Color("ffb487") if exit_blocked else Color.WHITE, Color("478061"))
	for group: Dictionary in [_model.pads, _model.devices]:
		for pos: Vector2i in group:
			if _model.known(pos):
				_stamp(group[pos], _cell_rect(origin, pos, 0), Color.WHITE, Color("765347"))
	for pos: Vector2i in _model.pickups:
		if _model.known(pos):
			_stamp("time_can", _cell_rect(origin, pos, 0), Color.WHITE, AMBER)
	for pos: Vector2i in _model.sub_portals:
		if _model.known(pos):
			_stamp("sub_portal", _cell_rect(origin, pos, 0), Color.WHITE, Color("967ec4"))
	var selected := _chest_highlight_id()
	for chest: Dictionary in _model.get_chests():
		if _model.known(chest.pos):
			var rect := _cell_rect(origin, chest.pos, 0)
			_stamp("chest", rect, Color.WHITE, Color("97603b"))
			if chest.id == selected:
				_corners(rect, AMBER)
	for pos: Vector2i in items:
		var rect := _cell_rect(origin, pos, 0)
		if art != null and art.quest_item != null:
			_stamp("quest_item", rect)
		else:
			var paper := rect.grow(-tile_size * 0.2)
			paper = paper.grow_individual(0, -tile_size * 0.1, 0, -tile_size * 0.1)
			draw_rect(paper, AMBER)
			draw_polyline(PackedVector2Array([paper.position, paper.get_center(), Vector2(paper.end.x, paper.position.y)]), NIGHT, 2.0)


func _draw_hints(origin: Vector2) -> void:
	var u := tile_size / 32.0
	for pos: Vector2i in _move_hints:
		if _model.known(pos) and not _match_previews.has(pos):
			var at := _cell_rect(origin, pos, 0).position
			draw_rect(Rect2(at + Vector2(13, 27) * u, Vector2(6, 2) * u), PixelUI.MOVE_HI)
	for pos: Vector2i in _attack_hints:
		if _model.known(pos) and not _match_previews.has(pos):
			_corners(_cell_rect(origin, pos, u), PixelUI.ATTACK_HI, 0.13)
	for pos: Vector2i in _match_previews:
		if _model.known(pos):
			var rect := _cell_rect(origin, pos, 0)
			_corners(rect, AMBER, 0.31)
			var chip := Rect2(rect.position + Vector2(11, 26) * u, Vector2(10, 3) * u)
			draw_rect(chip.grow(u), AMBER)
			draw_rect(chip, BattleCatalog.color_of(_match_previews[pos]))


func _actor_rect(origin: Vector2, actor: Dictionary, neutral: bool) -> Rect2:
	var key := ("n%d" if neutral else "e%d") % int(actor.id)
	var cell := _visual_cell(key, Vector2(actor.pos))
	return Rect2((origin + cell * tile_size).round(), Vector2.ONE * tile_size)


func _draw_person(rect: Rect2, kind: String, tint: Color) -> void:
	# 和平/任务 NPC 仍属于棋盘格：先铺回格子底框，再叠人物贴图，避免透明角色直接“浮”在色块上。
	if NeutralCatalog.is_neutral(kind):
		_stamp("cell", rect, Color.WHITE, Color("13120ef0"))
	if art != null and kind in art and art.get(kind) is Texture2D:
		_stamp(kind, rect, tint)
	else:
		var col := AMBER if kind == "runner" else Color("a8cf9f") if NeutralCatalog.is_neutral(kind) else Color.SALMON
		draw_circle(rect.get_center(), minf(token_radius, 0.42) * tile_size, col * tint)


func _draw_people(origin: Vector2, enemies: Array[Dictionary], neutrals: Array[Dictionary]) -> void:
	for npc: Dictionary in neutrals:
		if _model.known(npc.pos):
			_draw_person(_actor_rect(origin, npc, true), npc.type, Color.WHITE if npc.traded < npc.stock else Color("a7acb9"))
	for enemy: Dictionary in enemies:
		if not _model.known(enemy.pos):
			continue
		var rect := _actor_rect(origin, enemy, false)
		var kick := _enemy_hit_kick(enemy.id)
		rect.position += kick.round()
		var tint := Color.WHITE if enemy.alerted else Color("c3cbd9")
		_draw_person(rect, enemy.type, tint * (1.0 + kick.length() * 0.07))
	var rect := _player_rect(origin)
	if not _attack_fx.is_empty():
		var dir: Vector2i = _attack_fx.facing
		rect.position += (Vector2(dir) * _attack_lunge() * tile_size * ATTACK_LUNGE_CELLS).round()
	_draw_person(rect, "runner", Color.WHITE)


func _player_rect(origin: Vector2) -> Rect2:
	var cell := _visual_cell("player", Vector2(_model.player_pos))
	return Rect2((origin + cell * tile_size).round(), Vector2.ONE * tile_size)


func _warn(origin: Vector2, pos: Vector2i, col: Color) -> void:
	if not _model.in_bounds(pos) or not _model.known(pos):
		return
	var u := tile_size / 32.0
	var rect := _cell_rect(origin, pos, u)
	draw_rect(rect, Color(col, 0.13))
	draw_rect(rect, col, false, u * 1.5)
	for x: int in [3, 8, 19, 24]:
		var start := rect.position + Vector2(x, 29) * u
		draw_line(start, start + Vector2(3, -3) * u, col, u * 1.5)


func _draw_intents(origin: Vector2, enemies: Array[Dictionary]) -> void:
	if prefs.danger:
		for pos: Vector2i in _model.devices:
			var kind: String = _model.devices[pos]
			if _model.known(pos) and TurnDevices.remaining(kind, _model.turn) == 1:
				for cell: Vector2i in TurnDevices.cells(kind, pos, _model):
					_warn(origin, cell, Color("ff764a"))
	for enemy: Dictionary in enemies:
		if not _model.known(enemy.pos):
			continue
		var intent: Dictionary = enemy.intent
		if intent.get("kind") == "move":
			var dir: Vector2i = intent.get("dir", Vector2i.ZERO)
			if dir != Vector2i.ZERO and _model.known(enemy.pos + dir):
				var corner := _cell_rect(origin, enemy.pos, 0).position
				PixelUI.draw_intent_arrow(self, corner, tile_size / 32.0, 11 + dir.x * 17, 11 + dir.y * 17, PixelUI.dir4_name(dir))
		elif intent.get("kind") == "attack":
			for cell: Vector2i in intent.get("cells", []):
				_warn(origin, cell, Color("ff594b"))
	if _window_active:
		for pos: Vector2i in _window_cells:
			_warn(origin, pos, AMBER)


func _countdown(rect: Rect2, count: int, left := false) -> void:
	if count <= 0 or tile_size < 16:
		return
	var u := rect.size.x / 32.0
	var text := str(count)
	var width := text.length() * 4 + 3
	var at := rect.position + Vector2(0 if left else 32 - width, 22) * u
	draw_rect(Rect2(at, Vector2(width, 8) * u), Color("a22821") if count == 1 else NIGHT)
	PixelUI.draw_pixel_digits(self, at, u, 2, 1, text, Color.WHITE if count == 1 else AMBER)


func _actor_status(origin: Vector2, actor: Dictionary, neutral: bool) -> void:
	if not _model.known(actor.pos):
		return
	var rect := _actor_rect(origin, actor, neutral)
	var u := tile_size / 32.0
	var key: Variant = "n%d" % int(actor.id) if neutral else actor.id
	var ghost := _ghost_of(key, actor.hp, actor.max_hp)
	var y := 0 if actor.pos == _model.player_pos + Vector2i.DOWN else -4
	if neutral:
		PixelUI.draw_player_plate(self, rect.position, u, 3, y, actor.hp, actor.max_hp, [Color("d1d5a0"), Color("939d6c"), Color("505f47")], "", -1, ghost)
		_badge(rect, "talk" if actor.traded < actor.stock else "sold", 0, 21, AMBER)
		return
	PixelUI.draw_enemy_plate(self, rect.position, u, 3, y, actor.hp, actor.max_hp, not actor.alerted, ghost)
	if actor.get("neutral", false):
		_badge(rect, "anger", 0, 21, Color.SALMON)
	if actor.staggered:
		_badge(rect, "stagger", 22, 21, AMBER)
	elif int(actor.get("sleep", 0)) > 0:
		_badge(rect, "sleep", 22, 21, PixelUI.CYAN)
	elif not actor.alerted:
		_badge(rect, "idle", 22, 21, Color.GRAY)


func _draw_player_status(cell_origin: Vector2, hp: int, max_hp: int, energy: int, energy_max: int, weapon_color: String, facing: Vector2i) -> void:
	var u := tile_size / 32.0
	var ratio := clampf(float(hp) / maxi(1, max_hp), 0.0, 1.0)
	var blink := -1.0
	if ratio <= PixelUI.HP_CRIT_RATIO:
		blink = 0.5 + 0.5 * sin(_clock * TAU / PixelUI.CRIT_BLINK_PERIOD)
	PixelUI.draw_player_plate(self, cell_origin, u, 3, -5, hp, max_hp, PixelUI.hp_palette(ratio), "", blink, _ghost_of("player", hp, max_hp))
	if prefs.arcs:
		var below := _model.player_pos + Vector2i.DOWN
		var packed := not _model.enemy_at(below).is_empty() or _model.has_neutral_at(below)
		PixelUI.draw_player_plate(self, cell_origin, u, 3, 24 if packed else 30, energy, energy_max, PixelUI.energy_palette(weapon_color))
	var dir := Vector2(facing if facing != Vector2i.ZERO else Vector2i.RIGHT)
	# 纵向朝向标靠左侧，避开上下相邻角色的生命条和顶部交锋计时条。
	var tip := cell_origin + (Vector2(16, 16) + dir * 20) * u
	if dir.y != 0:
		tip = cell_origin + Vector2(3, 5 if dir.y < 0 else 23) * u
	var back := tip - dir * 4 * u
	var wing := dir.orthogonal() * 3 * u
	var arrow := PackedVector2Array([back + wing, tip, back - wing])
	draw_polyline(arrow, NIGHT, u * 4)
	draw_polyline(arrow, AMBER, u * 2)


func _draw_status(origin: Vector2, enemies: Array[Dictionary], neutrals: Array[Dictionary], goals: Dictionary) -> void:
	for npc: Dictionary in neutrals:
		_actor_status(origin, npc, true)
	for enemy: Dictionary in enemies:
		_actor_status(origin, enemy, false)
	_draw_player_status(_player_rect(origin).position, _model.player_hp, _model.player_max_hp, _model.energy, BattleModel.ENERGY_MAX, _model.equipped_color, _model.facing)
	if exit_blocked and _model.in_raid() and _model.known(_model.exit_cell):
		_badge(_cell_rect(origin, _model.exit_cell, 0), "lock", 1, 19, AMBER)
	for pos: Vector2i in _model.devices:
		if _model.known(pos):
			_countdown(_cell_rect(origin, pos, 0), TurnDevices.remaining(_model.devices[pos], _model.turn), true)
	var turns := _model.get_terrain_turns()
	for pos: Vector2i in turns:
		if _model.known(pos):
			_countdown(_cell_rect(origin, pos, 0), turns[pos])
	for pos: Vector2i in goals:
		var rect := _cell_rect(origin, pos, 0)
		if pos == _model.player_pos + Vector2i.DOWN and prefs.arcs:
			rect.position.y += tile_size * 0.25
		elif pos == _model.player_pos or _model.has_neutral_at(pos) or not _model.enemy_at(pos).is_empty():
			rect.position.y += tile_size * 0.125
		if art != null and art.quest_target != null:
			_stamp("quest_target", rect)
		else:
			var p := rect.position + Vector2(tile_size, 0)
			draw_colored_polygon(PackedVector2Array([p, p + Vector2.LEFT * tile_size * 0.3, p + Vector2.DOWN * tile_size * 0.3]), AMBER)


func _draw() -> void:
	if Engine.is_editor_hint():
		_draw_preview()
		return
	if _model == null:
		return
	var font: Font = get_theme_default_font()
	var origin := camera_origin()
	if _shake_time > 0.0 and _shake_magnitude > 0.0:
		origin += Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_magnitude
	origin = origin.round()
	# 暗街景只透出棋盘外，未探索格依旧不透明；避免在整屏大图上重复绘制暗幕。
	var playfield := Rect2(origin, Vector2(_model.width, _model.height) * tile_size)
	draw_rect(playfield.grow(5), Color("070d14de"))
	draw_rect(playfield.grow(1), NIGHT)
	# 当前消除动画覆盖的格子与阶段（clear = 旧块碎掉，refill = 新块落下）
	var active_cells: Dictionary = {}
	var fx_phase: String = ""
	var fx_t: float = 0.0
	if not _active_fx.is_empty():
		if _fx_time < FX_CLEAR_TIME:
			fx_phase = "clear"
			fx_t = clampf(_fx_time / FX_CLEAR_TIME, 0.0, 1.0)
		else:
			fx_phase = "refill"
			fx_t = clampf((_fx_time - FX_CLEAR_TIME) / FX_REFILL_TIME, 0.0, 1.0)
		var raw_cells: Variant = _active_fx.get("cells", null)
		if raw_cells is Array:
			for entry_raw: Variant in raw_cells:
				if entry_raw is Dictionary:
					var entry: Dictionary = entry_raw
					active_cells[entry.get("cell", Vector2i.ZERO)] = entry
	# 1) 地形与色块（动画期间按"旧色/新色"覆盖 Model 里的最终色）
	var first := Vector2i((-origin / tile_size).floor()).max(Vector2i.ZERO)
	var last := Vector2i(((size - origin) / tile_size).ceil()).min(Vector2i(_model.width, _model.height))
	for y: int in range(first.y, last.y):
		for x: int in range(first.x, last.x):
			var pos := Vector2i(x, y)
			if not _draw_cell_visible(pos):
				continue
			if _model.is_gravity_wall(pos):
				_wall(_cell_rect(origin, pos, 0), pos, _model.gravity_kind(pos))
				continue
			var terrain := _model.terrain_at(pos)
			if terrain != "":
				_paint_terrain(origin, pos, terrain)
				continue
			if _model.is_wall(pos):
				_wall(_cell_rect(origin, pos, 0), pos)
				continue
			var color: String = ""
			var has_fx_entry: bool = active_cells.has(pos)
			if has_fx_entry:
				var fx_entry: Dictionary = active_cells[pos]
				color = String(fx_entry.get("before", "")) if fx_phase == "clear" else String(fx_entry.get("after", ""))
			elif _fx_rest_colors.has(pos):
				color = String(_fx_rest_colors[pos])
			else:
				color = _model.tile_color(pos)
			if color == "":
				_draw_color_tile(origin, pos, "", 1, 1, 0, 0)
				if not has_fx_entry and _model.known(pos) and _model.is_portal_open(pos):
					_draw_portal(origin, pos, _model.portal_ready(pos))
				continue
			if not has_fx_entry:
				_draw_color_tile(origin, pos, color, 1, 1, 0, 0)
				if not _model.known(pos):
					continue
				if _model.is_penalty_tile(pos):
					_draw_penalty_mark(origin, pos)
				if _model.is_portal_open(pos):
					_draw_portal(origin, pos, _model.portal_ready(pos))
				elif _model.is_portal_tile(pos):
					_draw_portal_mark(origin, pos)
				continue
			var active_entry: Dictionary = active_cells[pos]
			if fx_phase == "clear":
				if not bool(active_entry.get("cleared", true)):
					# 没被消除、只是随后会被引力带走的旧色块：静止留在原位，等下一阶段再滑走
					_draw_color_tile(origin, pos, color, 1.0, 1.0, 0.0, 0.0)
					continue
				# 碎掉：放大 + 闪白 + 淡出
				var clear_scale: float = 1.0 + 0.38 * fx_t
				var clear_alpha: float = 1.0 - fx_t * fx_t
				var clear_flash: float = sin(fx_t * PI) * 0.95
				_draw_color_tile(origin, pos, color, clear_alpha, clear_scale, -5.0 * fx_t, clear_flash)
				var base_rect: Rect2 = _cell_rect(origin, pos, 2.0)
				var c_center: Vector2 = base_rect.position + base_rect.size * 0.5
				draw_arc(c_center, float(tile_size) * (0.30 + 0.28 * fx_t), 0.0, TAU, 24, Color(1.0, 1.0, 1.0, (1.0 - fx_t) * 0.55), 2.0)
			else:
				var from_raw: Variant = active_entry.get("from", null)
				if from_raw is Vector2i and (from_raw as Vector2i) != pos:
					# 引力滑落：从原格沿直线滑到落点（落点格的新色块）
					var from_cell: Vector2i = from_raw as Vector2i
					var slide_t: float = ease(fx_t, 0.45)
					var delta: Vector2i = from_cell - pos
					var slide_x: float = float(delta.x) * float(tile_size) * (1.0 - slide_t)
					var slide_y: float = float(delta.y) * float(tile_size) * (1.0 - slide_t)
					_draw_color_tile(origin, pos, color, 1.0, 1.0, slide_y, 0.0, slide_x)
					continue
				# 兜底（没有滑落来源的结算格）：从上方滑入 + 缩放回弹
				var refill_scale: float
				if fx_t < 0.65:
					refill_scale = lerpf(0.35, 1.12, ease(fx_t / 0.65, 0.45))
				else:
					refill_scale = lerpf(1.12, 1.0, ease((fx_t - 0.65) / 0.35, 0.5))
				var refill_alpha: float = clampf(fx_t / 0.35, 0.0, 1.0)
				var drop_y: float = -14.0 * (1.0 - fx_t) * (1.0 - fx_t)
				var refill_flash: float = (1.0 - clampf(fx_t / 0.30, 0.0, 1.0)) * 0.55
				_draw_color_tile(origin, pos, color, refill_alpha, refill_scale, drop_y, refill_flash)
	# 镜头外两格的光也会落进视区，避免灯刚出屏时反光突然消失。
	for y: int in range(maxi(0, first.y - 2), mini(_model.height, last.y + 1)):
		for x: int in range(maxi(0, first.x - 1), mini(_model.width, last.x + 1)):
			var source := Vector2i(x, y)
			if not _model.is_wall(source) or not _model.known(source) or _model.is_gravity_wall(source) or _model.is_lava(source):
				continue
			var fixture := _wall_key(source)
			if fixture == "lamp" or fixture == "window":
				_draw_wet_light(origin, source, fixture == "lamp")
	# 1.5) 消除粒子
	for p: Dictionary in _particles:
		var life_ratio: float = clampf(float(p.get("life", 0.0)) / maxf(0.001, float(p.get("max_life", 1.0))), 0.0, 1.0)
		var pcol: Color = p.get("color", Color(1, 1, 1))
		pcol.a = life_ratio
		draw_circle(origin + (p.get("pos", Vector2.ZERO) as Vector2), float(p.get("radius", 2.0)) * (0.5 + 0.5 * life_ratio), pcol)
	var enemies := _model.get_enemies()
	var neutrals := _model.get_neutrals()
	for enemy: Dictionary in enemies:
		if not enemy.alerted and _model.known(enemy.pos):
			var entry := BattleCatalog.unit_def(enemy.type)
			_draw_aggro_range(origin, enemy.pos, int(entry.get("aggro_range", 0)))
	_draw_weather(origin)
	_draw_objects(origin, Marks.items(_model, true))
	_draw_hints(origin)
	_draw_people(origin, enemies, neutrals)
	_draw_attack_fx(origin, font)
	_draw_targeting(origin)
	_draw_intents(origin, enemies)
	_draw_status(origin, enemies, neutrals, Marks.targets(_model, true))
	_draw_window_bar(origin)
	# 7) 浮动数字（伤害/治疗/能量）
	for popup: Dictionary in _popups:
		var duration: float = maxf(0.001, float(popup.get("duration", POPUP_DURATION)))
		var t: float = float(popup["t"])
		var fade: float = 1.0 - clampf(t / duration, 0.0, 1.0)
		var cell: Vector2 = popup["cell"]
		if not _model.known(Vector2i(cell)):
			continue
		var popup_offset: Vector2 = popup.get("offset", Vector2.ZERO)
		var base: Vector2 = origin + (cell + Vector2(0.5, 0.2)) * float(tile_size) + popup_offset
		var rise: Vector2 = Vector2(0.0, -POPUP_RISE_PX * (t / duration))
		var col: Color = popup["color"]
		col.a = fade
		var fsize: int = int(popup.get("size", 16))
		var text: String = String(popup["text"])
		var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		var pos: Vector2 = base + rise + Vector2(-tw * 0.5, 0.0)
		draw_string(font, pos + Vector2(1.5, 1.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.0, 0.0, 0.0, 0.75 * fade))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)
	if _model.reveal_radius > 0 and _model.sight_radius <= 0:
		for y: int in range(first.y, last.y):
			for x: int in range(first.x, last.x):
				var pos := Vector2i(x, y)
				var fog := smoothstep(4.0, 9.8, Vector2(pos).distance_to(_visual_cell("player", Vector2(_model.player_pos))))
				if fog > 0.0:
					draw_rect(_cell_rect(origin, pos, 0), Color(NIGHT, fog * 0.88))
	_draw_fog_veil(origin)
	# 8) 顶部效果横幅弹窗（四消后说明获得了什么效果）
	if not _banner.is_empty():
		if not _window_active:
			# 让开顶部回合 HUD 面板（约 0..102）。
			_draw_banner(Vector2(0, 132), size, font)


## 交锋窗口倒计时（v1.3 修订）：玩家 token 头顶（**在血条 / 能量条之上**）一条很细但亮眼的进度条
## （暗底轨道 + 光晕 + 高亮芯 + 白色前沿），从满格随剩余时间向左收缩；只在窗口激活期间绘制（窗口外不显示）。
## 已做出选择（弹反 / 借步）时转为金色定格。绘制顺序上放在所有 token / 状态牌 / 特效之后，保证不被遮挡。
func _draw_window_bar(origin: Vector2) -> void:
	if _model == null or not _window_active:
		return
	var tile: float = float(tile_size)
	var unit: float = tile / 32.0
	var pv: Vector2 = _visual_cell("player", Vector2(_model.player_pos))
	var w: float = tile * 0.92
	var h: float = clampf(tile * 0.066, 2.5, 4.2)
	var x0: float = origin.x + (pv.x + 0.5) * tile - w * 0.5
	var plate_top := origin.y + pv.y * tile - 5.0 * unit
	var y0: float = plate_top - maxf(6.0, 4.0 * unit) - h
	var frac: float = clampf(_window_remaining / maxf(_window_total, 0.001), 0.0, 1.0)
	var chosen: bool = _window_parry or _window_move != Vector2i.ZERO
	var core: Color = Color(1.0, 0.88, 0.48) if chosen else Color(0.76, 0.97, 1.0)
	var glow: Color = Color(1.0, 0.80, 0.30) if chosen else Color(0.42, 0.84, 1.0)
	var pulse: float = 0.5 + 0.5 * sin(_clock * 22.0)
	# 暗底轨道（保证在任何背景上都读得清）
	draw_rect(Rect2(x0 - 1.5, y0 - 1.5, w + 3.0, h + 3.0), Color(0.015, 0.02, 0.03, 0.88), true)
	# 外发光（很淡的宽垫层 + 随剩余时间脉动）
	draw_rect(Rect2(x0 - 2.5, y0 - 2.5, w + 5.0, h + 5.0), Color(glow.r, glow.g, glow.b, 0.18 + 0.10 * pulse), true)
	# 剩余时间填充条（左端固定，右端随倒计时向左收）
	var fill_w: float = w * frac
	if fill_w > 0.0:
		draw_rect(Rect2(x0, y0, fill_w, h), core, true)
		# 芯线上沿一条更白的高光
		draw_rect(Rect2(x0, y0, fill_w, maxf(1.0, h * 0.36)), Color(1.0, 1.0, 1.0, 0.72), true)
		# 右端白色前沿（最亮的一点，指示剩余时间）
		draw_rect(Rect2(x0 + fill_w - maxf(1.8, h * 0.55), y0 - 0.8, maxf(1.8, h * 0.55), h + 1.6), Color(1.0, 1.0, 1.0, 0.96), true)
		draw_circle(Vector2(x0 + fill_w, y0 + h * 0.5), h * 0.95, Color(glow.r, glow.g, glow.b, 0.35))


## 元素选格（v1.3）：合法目标格脉冲描边（冷凝罐蓝白 / 燃素罐橙红）+ 玩家→光标投掷线 + 光标格白框。
func _draw_targeting(origin: Vector2) -> void:
	if not _targeting or _model == null:
		return
	var col: Color = TerrainCatalog.color_of("ice") if _target_tool == "cryo_vial" else TerrainCatalog.color_of("fire")
	var pulse: float = 0.5 + 0.5 * sin(_clock * 4.0)
	for cell: Vector2i in _target_cells:
		if not _model.known(cell):
			continue
		var rect: Rect2 = _cell_rect(origin, cell, 2.0)
		draw_rect(rect, Color(col.r, col.g, col.b, 0.16 + 0.08 * pulse), true)
		draw_rect(rect, Color(col.r, col.g, col.b, 0.72 + 0.20 * pulse), false, 1.6)
	if not _model.known(_target_cursor):
		return
	var a: Vector2 = origin + (Vector2(_model.player_pos) + Vector2.ONE * 0.5) * float(tile_size)
	var b: Vector2 = origin + (Vector2(_target_cursor) + Vector2.ONE * 0.5) * float(tile_size)
	var valid_cursor: bool = _target_cells.has(_target_cursor)
	draw_line(a, b, Color(col.r, col.g, col.b, 0.55 if valid_cursor else 0.20), maxf(1.5, float(tile_size) / 22.0))
	draw_rect(_cell_rect(origin, _target_cursor, 5.0), Color(col.r, col.g, col.b, 0.30 if valid_cursor else 0.20), true)
	draw_rect(_cell_rect(origin, _target_cursor, 1.0), Color(1.0, 1.0, 1.0, 0.95 if valid_cursor else 0.45), false, 3.0)


## 棋盘格子这一帧要不要画（v1.3 修订）：`known()` 是规则层的可见判定（雾天严格 4 格圆内）；
## 渲染层再往外多画 2 格"半可见"做柔边，交给 `_draw_fog_veil` 的径向渐变把它们逐渐压暗，避免格子硬切边。
func _draw_cell_visible(pos: Vector2i) -> bool:
	if _model.known(pos):
		return true
	if _model.sight_radius <= 0:
		return false
	var r: int = _model.sight_radius + 2
	return pos.distance_squared_to(_model.player_pos) <= r * r


## 雾天圆形视野遮罩（v1.3 修订，照《卡片魔王：只剩个头！》的可见度变低）：
## 以玩家为中心的径向渐变贴图盖住整个棋盘区域——中心（可见半径内）全透明，向外平滑减淡到深雾，
## 没有硬边圆圈；外圈黑雾颜色贴近背景。
func _draw_fog_veil(origin: Vector2) -> void:
	if _model == null or _model.sight_radius <= 0:
		return
	var sr: float = float(_model.sight_radius)
	var tile: float = float(tile_size)
	var center: Vector2 = origin + (Vector2(_model.player_pos) + Vector2.ONE * 0.5) * tile
	var reach: float = 0.0
	for c: Vector2 in [Vector2.ZERO, Vector2(size.x, 0.0), Vector2(0.0, size.y), size]:
		reach = maxf(reach, center.distance_to(c))
	var radius: float = maxf(reach + tile, tile * (sr + 3.0))
	var key: String = "%d:%.1f:%.1f" % [_model.sight_radius, radius, tile]
	if _fog_tex == null or _fog_key != key:
		_fog_key = key
		var clear_r: float = sr * tile
		var fade_r: float = (sr + 2.6) * tile
		var t0: float = clampf(clear_r / radius, 0.0, 0.94)
		var t1: float = clampf(fade_r / radius, t0 + 0.02, 0.995)
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, t0, lerpf(t0, t1, 0.35), lerpf(t0, t1, 0.7), t1, 1.0])
		var fog := Color(0.018, 0.02, 0.028, 1.0)
		grad.colors = PackedColorArray([
			Color(fog.r, fog.g, fog.b, 0.0),
			Color(fog.r, fog.g, fog.b, 0.0),
			Color(fog.r, fog.g, fog.b, 0.14),
			Color(fog.r, fog.g, fog.b, 0.52),
			Color(fog.r, fog.g, fog.b, 0.93),
			Color(fog.r, fog.g, fog.b, 0.96),
		])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 512
		tex.height = 512
		_fog_tex = tex
	draw_texture_rect(_fog_tex, Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0)), false)


## 天气叠层（v1.3）：只画在棋盘范围上的低透明度动效；不读写模型状态。
func _draw_weather(origin: Vector2) -> void:
	if _model == null:
		return
	var w: String = _model.weather
	if w == WeatherCatalog.DEFAULT_ID:
		return
	var board_rect := Rect2(origin, Vector2(_model.width, _model.height) * float(tile_size))
	match w:
		"rain":
			var visible := board_rect.intersection(Rect2(Vector2.ZERO, size))
			if not visible.has_area():
				return
			var drops := int(visible.get_area() / 5800.0)
			for i: int in range(drops):
				var speed := 105.0 + float(i % 5) * 21.0
				var x := fposmod(i * 137.3 - _clock * speed * 0.16, visible.size.x)
				var y := fposmod(i * 71.7 + _clock * speed, visible.size.y)
				var start := (visible.position + Vector2(x, y)).round()
				var pos := Vector2i(((start - origin) / tile_size).floor())
				if _model.known(pos):
					draw_line(start, start + Vector2(-2, 8 + i % 6), Color("adcfe02c"), 1.0)
		"fog":
			# 雾天的主体表现在 _draw_fog_veil（圆形径向减淡视野）；这里不再额外叠层
			pass
		"heat":
			draw_rect(board_rect, Color(0.95, 0.50, 0.20, 0.10), true)
			for i: int in range(3):
				var rx: float = board_rect.position.x + board_rect.size.x * (0.2 + 0.3 * float(i)) + sin(_clock * 1.3 + float(i)) * 10.0
				draw_line(Vector2(rx, board_rect.position.y + board_rect.size.y * 0.15), Vector2(rx + 4.0, board_rect.position.y + board_rect.size.y * 0.85), Color(1.0, 0.72, 0.42, 0.10), 2.0)
		"cold":
			draw_rect(board_rect, Color(0.55, 0.74, 0.95, 0.10), true)
			var step2: float = float(tile_size) * 2.3
			var yy: float = board_rect.position.y + step2 * 0.5
			while yy < board_rect.end.y:
				var xx: float = board_rect.position.x + step2 * 0.5
				while xx < board_rect.end.x:
					draw_circle(Vector2(xx + sin(_clock * 0.8 + xx * 0.02) * 3.0, yy), 1.6, Color(0.92, 0.96, 1.0, 0.35))
					xx += step2
				yy += step2


func _draw_banner(origin: Vector2, board_px: Vector2, font: Font) -> void:
	var raw_lines: Variant = _banner.get("lines", null)
	var lines: Array[String] = []
	if raw_lines is Array:
		for raw: Variant in raw_lines:
			lines.append(String(raw))
	if lines.is_empty():
		return
	var t: float = float(_banner.get("t", 0.0))
	var duration: float = maxf(0.001, float(_banner.get("duration", BANNER_DURATION)))
	var alpha: float = clampf(t / 0.12, 0.0, 1.0) * clampf((duration - t) / 0.30, 0.0, 1.0)
	if alpha <= 0.0:
		return
	if _banner_style == null:
		_banner_style = StyleBoxFlat.new()
		_banner_style.set_corner_radius_all(0)
		_banner_style.border_width_bottom = 2
	var color: Color = _banner.get("color", Color(1.0, 0.90, 0.50))
	var max_w: float = 0.0
	for line: String in lines:
		max_w = maxf(max_w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
	var panel_w: float = minf(board_px.x - 16.0, max_w + 36.0)
	var line_h: float = 23.0
	var panel_h: float = 14.0 + line_h * float(lines.size()) + 8.0
	var slide: float = (1.0 - clampf(t / 0.12, 0.0, 1.0)) * -10.0
	var panel_pos := Vector2(origin.x + (board_px.x - panel_w) * 0.5, maxf(0.0, origin.y - 24.0) + slide)
	_banner_style.bg_color = Color(0.025, 0.06, 0.06, 0.78 * alpha)
	_banner_style.border_color = Color(color.r, color.g, color.b, 0.95 * alpha)
	draw_style_box(_banner_style, Rect2(panel_pos, Vector2(panel_w, panel_h)))
	var y: float = panel_pos.y + 10.0
	for i: int in range(lines.size()):
		var fs: int = 16 if i == 0 else 14
		var line_col: Color
		if i == 0:
			line_col = Color(minf(1.0, color.r + 0.25), minf(1.0, color.g + 0.25), minf(1.0, color.b + 0.20), alpha)
		else:
			line_col = Color(0.94, 0.95, 0.98, alpha)
		y += float(fs)
		draw_string(font, Vector2(panel_pos.x + 12.0, y), lines[i], HORIZONTAL_ALIGNMENT_CENTER, panel_w - 24.0, fs, line_col)
		y += 7.0


func _dir_arrow(dir: Vector2i) -> String:
	if dir == Vector2i(1, 0):
		return "→"
	if dir == Vector2i(-1, 0):
		return "←"
	if dir == Vector2i(0, -1):
		return "↑"
	if dir == Vector2i(0, 1):
		return "↓"
	return ""
