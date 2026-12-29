@tool
class_name BattleBoardView
extends Control
## 战斗棋盘绘制（只画，不改状态）：满盘色块（淡色，不抢路线/单位视觉）、墙、死亡宝箱、玩家、敌人、
## 意图红区、借步窗口倒数、移动/攻击范围预览、四消预览（金框标出一步可四消的格子）、
## 受击反馈（震屏 + 浮动伤害数字）。
## 尺寸由场景里的 custom_minimum_size / tile_size 决定；tile_size 默认 48，换 32×32 像素贴图时可调回 32。
##
## 表现层动效（都只读 Model / 事件，不写回架构）：
## 1) 四消动画：收到 MatchResolvedEvent 后把"旧块闪白放大碎掉（+粒子飞散）→ 被引力带动/滑落的色块从原格滑到落点"
##    排队回放；清掉的格子留在原地变成空白格（不再有新色块补进来）。连击的每一步依次播；
##    结算后的色块在动画播完前不会提前显示。
## 2) 单位 token：主角 / 敌人（以及数据表里标了 important 的重要单位）都画成比格子更大的圆形 token
##    （半径 0.56~0.68 格，带投影、描边、高光、外发光），刻意压出格子边界、凸显在棋盘之上；
##    敌人 token 顶部压黑底红条 + 白字数值显示当前生命；主角则是顶部青绿金边生命条（数值）+ 底部独立能量条
##    （当前武器色填充 + 当前/上限数值），与敌人一眼区分且两条不重合。
## 3) 攻击动画（收到 AttackResolvedEvent）：主角 token 朝朝向突进出刀 → 扇形刀光 → 命中格闪白/扩散光环/放射线，
##    被命中的敌人受击后仰 + 提亮；击杀再加一圈红环；同时弹出大号伤害数字（击杀附"击杀！"，挥空弹"挥空"）。
## 4) 死亡宝箱（敌人倒下后留在原地的容器）：画成比格子更大的木箱 token（压出格子边界）；
##    主角站在旁边时箱体发金光并浮出「E」提示徽章，表示可以按 E 搜索。
## 5) 弹窗文字：浮动文字（spawn_popup，伤害/能量数字）+ 顶部横幅（spawn_banner，四消效果说明）。
##
## 玩家/敌人的视觉位置是对 model 里的格子坐标做指数平滑（_process 里逼近），不是瞬间跳格；
## 这些纯属表现层插值状态，不读写架构，regular `set_state()` 之外不碰 Model。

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
## 单位 token 半径（×格子）：全部大于 0.5，刻意超出格子边界。
const UNIT_RADIUS_IMPORTANT := 0.68
## 色块透明度：做得淡一些，避免抢走路线规划（金框预览/红区/单位）的视觉。消除动画里 flash 仍用高亮白。
const TILE_FILL_ALPHA := 0.13
const TILE_BORDER_ALPHA := 0.40
const TILE_GLYPH_ALPHA := 0.52
## 主角朝向箭头（11×11 像素）相对所在格左上角的锚点（vpx），挂在状态牌外侧、不压血条/能量条/角色。
## 取值见 docs/design/ui/battle_hud_review.md §5「玩家朝向标」。
const FACING_ANCHOR := {
	"down": Vector2(10, 40), "up": Vector2(10, -19),
	"left": Vector2(-12, 10), "right": Vector2(33, 10),
}

var _model: BattleModel = null
var _move_hints: Array[Vector2i] = []
var _attack_hints: Array[Vector2i] = []
var _match_previews: Dictionary = {}
var _window_cells: Array[Vector2i] = []
var _window_remaining: float = 0.0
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
# 表现层计时（死亡宝箱的金光呼吸、徽章浮动）
var _clock: float = 0.0


func _ready() -> void:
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


func _paint_wall(rect: Rect2) -> void:
	if art != null and art.wall != null:
		draw_texture_rect(art.wall, rect, false)
	else:
		draw_rect(rect, Color("26343e"))


## 引力墙：底色同墙，再叠双线浮雕青色切角框（四角铆钉）+ 指向吸力方向的 16×16 像素箭头
## （v 向下 / ^ 向上 / < 向左 / > 向右，见 PixelUI.draw_gravity_arrow）。
func _paint_gravity_wall(origin: Vector2, pos: Vector2i, kind: String) -> void:
	var rect: Rect2 = _cell_rect(origin, pos, 0)
	if art != null and art.wall != null:
		draw_texture_rect(art.wall, rect, false)
	else:
		draw_rect(rect, Color("26343e"))
	if tile_size < 12:
		return
	var unit: float = float(tile_size) / 32.0
	PixelUI.draw_ornate_frame(self, rect.position, unit, 1, 1, 30, 30, PixelUI.CYAN_HI, PixelUI.CYAN_SH, PixelUI.CYAN_SPEC, Color(0.08, 0.22, 0.26, 0.50))
	if tile_size >= 16:
		PixelUI.draw_gravity_arrow(self, rect.position, unit, 8, 8, kind)


func _paint_exit(origin: Vector2, cell: Vector2i) -> void:
	var rect := _cell_rect(origin, cell, 1.0)
	if art != null and art.exit != null:
		draw_texture_rect(art.exit, rect, false)
	else:
		draw_rect(rect, Color("164c40"))
		draw_string(get_theme_default_font(), rect.position + Vector2(0, tile_size * 0.62), "撤", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 20)
	draw_rect(rect, Color("77ffd4"), false, 3.0)


## 只读取 Resource，不在编辑器创建游戏架构、开局或滚动随机数。
func _draw_preview() -> void:
	if room == null or not room.problem().is_empty():
		draw_string(get_theme_default_font(), Vector2(8, 32), "请选择 Room" if room == null else room.problem(), HORIZONTAL_ALIGNMENT_LEFT, size.x, 16, Color.SALMON)
		return
	var rows := room.rows()
	var origin := (size - Vector2(rows[0].length(), rows.size()) * tile_size) * 0.5
	var color_keys := {"b": "blue", "o": "orange", "p": "purple"}
	for y: int in range(rows.size()):
		for x: int in range(rows[y].length()):
			var cell := Vector2i(x, y)
			var key: String = rows[y][x]
			var glyph_color: String = BattleCatalog.tile_color_for(key)
			if tile_size < 12:
				if key == "#":
					draw_rect(_cell_rect(origin, cell, 0), Color("1b2b34"))
				elif RaidRoom.GRAVITY.has(key):
					draw_rect(_cell_rect(origin, cell, 0), Color("27505c"))
				else:
					var preview_color: String = glyph_color if glyph_color != "" else String(color_keys.get(key, "blue"))
					draw_rect(_cell_rect(origin, cell, 0), BattleCatalog.color_of(preview_color).darkened(0.46))
			elif key == "#":
				_paint_wall(_cell_rect(origin, cell, 2))
			elif RaidRoom.GRAVITY.has(key):
				_paint_gravity_wall(origin, cell, key)
			elif glyph_color != "":
				_draw_color_tile(origin, cell, glyph_color, 1, 1, 0, 0)
				if BattleCatalog.is_penalty_glyph(key):
					_draw_penalty_mark(origin, cell)
				elif BattleCatalog.is_portal_glyph(key):
					_draw_portal_mark(origin, cell)
			else:
				_draw_color_tile(origin, cell, String(color_keys.get(key, "blue")), 1, 1, 0, 0)
	_paint_exit(origin, room.exit_cell)
	var features := room.features()
	features[room.spawn] = "runner"
	for cell: Vector2i in features:
		var key: String = features[cell]
		var center := origin + (Vector2(cell) + Vector2.ONE * 0.5) * tile_size
		if key in RaidRoom.PADS:
			_draw_pad(origin, cell, key)
		elif key == "runner" or key in RaidRoom.UNITS:
			if tile_size < 22:
				draw_circle(center, tile_size * 0.47, Color.WHITE if key == "runner" else Color.SALMON)
			else:
				_draw_unit_token(center, tile_size * token_radius, Color("435965"), {"runner":"我", "melee":"近", "crossbow":"弩", "warden":"守"}[key], 16, key == "runner" or key == "warden", key)
		elif tile_size < 22:
			draw_circle(center, tile_size * 0.4, Color.GOLD)
		else:
			_draw_chest_token(origin, cell, false, get_theme_default_font(), 0)


func _draw_pad(origin: Vector2, cell: Vector2i, kind: String) -> void:
	var rect := _cell_rect(origin, cell, 0)
	var sprite := art.get(kind) as Texture2D if art != null and kind in art else null
	if sprite != null:
		draw_texture_rect(sprite, rect, false)
	else:
		draw_rect(rect, Color("563726"))
	if not kind in TurnDevices.RULES or tile_size < 16:
		return
	var live := not Engine.is_editor_hint() and _model != null
	var left := TurnDevices.remaining(kind, _model.turn if live else 0)
	var c := Color("ff6341") if left == 1 else Color("ffd386")
	draw_rect(rect.grow(-1), c, false, 2)
	var tag := Rect2(rect.end - Vector2(19, 20), Vector2(19, 20))
	draw_rect(tag, Color("14130f"))
	draw_string(get_theme_default_font(), tag.position + Vector2(0, 16), str(left), HORIZONTAL_ALIGNMENT_CENTER, 19, 16, c)


## 污染（惩罚）色块标记：暗红内框 + 左下角「!」警示徽章（形状 + 文字，不只靠颜色区分）。
func _draw_penalty_mark(origin: Vector2, pos: Vector2i) -> void:
	if tile_size < 12:
		return
	var rect: Rect2 = _cell_rect(origin, pos, 2.0)
	draw_rect(rect, Color(0.42, 0.05, 0.04, 0.30), true)
	draw_rect(rect, Color(1.0, 0.36, 0.22, 0.92), false, maxf(1.5, float(tile_size) / 18.0))
	var unit: float = float(tile_size) / 32.0
	var c: Vector2 = rect.position + Vector2(8.0 * unit, rect.size.y - 8.0 * unit)
	draw_circle(c, 8.0 * unit, Color(0.12, 0.03, 0.03, 0.95))
	draw_circle(c, 6.6 * unit, Color(1.0, 0.42, 0.24, 0.98))
	if tile_size >= 16:
		draw_string(get_theme_default_font(), Vector2(c.x - 6.6 * unit, c.y + 4.0 * unit), "!", HORIZONTAL_ALIGNMENT_CENTER, 13.2 * unit, int(12.0 * unit), Color(0.16, 0.04, 0.02, 0.98))


## 未打开的传送门色块：四段断开的青色圆环（「没闭合」= 门还没开）。
func _draw_portal_mark(origin: Vector2, pos: Vector2i) -> void:
	if tile_size < 12:
		return
	var rect: Rect2 = _cell_rect(origin, pos, 0)
	var center: Vector2 = rect.position + rect.size * 0.5
	var r: float = float(tile_size) * 0.33
	var w: float = maxf(1.5, float(tile_size) / 16.0)
	for i: int in range(4):
		var a0: float = float(i) * TAU / 4.0 + 0.28
		draw_arc(center, r, a0, a0 + TAU / 4.0 - 0.56, 10, Color(0.55, 0.92, 1.0, 0.88), w)


## 已打开的传送门：深色底 + 实心圆环（单边打开 = 暗灰；一对门都打开 ready = 亮青呼吸双环 + 中心亮核）。
func _draw_portal(origin: Vector2, pos: Vector2i, ready: bool) -> void:
	var rect: Rect2 = _cell_rect(origin, pos, 1.5)
	var center: Vector2 = rect.position + rect.size * 0.5
	var pulse: float = 0.5 + 0.5 * sin(_clock * 3.2)
	var r: float = float(tile_size) * 0.40
	var w: float = maxf(1.5, float(tile_size) / 14.0)
	if ready:
		draw_circle(center, r, Color(0.05, 0.20, 0.24, 0.95))
		draw_arc(center, r, 0.0, TAU, 28, Color(0.45, 0.95, 1.0, 0.62 + 0.38 * pulse), w)
		draw_arc(center, r * 0.62, _clock * 1.4, _clock * 1.4 + PI * 1.2, 20, Color(0.80, 0.68, 1.0, 0.75 + 0.25 * pulse), maxf(1.2, w * 0.6))
		draw_circle(center, r * (0.20 + 0.06 * pulse), Color(0.86, 1.0, 1.0, 0.92))
	else:
		draw_circle(center, r, Color(0.07, 0.09, 0.12, 0.92))
		draw_arc(center, r, 0.0, TAU, 24, Color(0.42, 0.50, 0.58, 0.78), maxf(1.5, w * 0.7))
		draw_arc(center, r * 0.55, 0.0, TAU, 20, Color(0.34, 0.40, 0.48, 0.62), maxf(1.2, w * 0.5))


func _danger(origin: Vector2) -> void:
	for pos: Vector2i in _model.devices:
		if not _model.known(pos):
			continue
		var kind: String = _model.devices[pos]
		_draw_pad(origin, pos, kind)
		if prefs.danger and TurnDevices.remaining(kind, _model.turn) == 1:
			for c: Vector2i in TurnDevices.cells(kind, pos, _model):
				if _model.known(c):
					var rect := _cell_rect(origin, c, 2)
					draw_rect(rect, Color(0.95, 0.14, 0.03, 0.25))
					draw_rect(rect, Color("ff7145"), false, 2)


func camera_origin() -> Vector2:
	if _model == null:
		return Vector2.ZERO
	var extent := Vector2(_model.width, _model.height) * tile_size
	var base := (size - extent) * 0.5
	var focus := (_visual_cell("player", Vector2(_model.player_pos)) + Vector2.ONE * 0.5) * tile_size
	for axis: int in [0, 1]:
		if extent[axis] > size[axis]:
			var edge := size[axis] * 0.14 if _model.reveal_radius > 0 else 0.0
			base[axis] = clampf(size[axis] * 0.5 - focus[axis], size[axis] - extent[axis] - edge, edge)
	return base.round()


## move_hints：当前可走的相邻格；attack_hints：当前武器命中预览格；
## match_previews：{目标格: 主消颜色}（走上去会触发四消的相邻格，金框提示）。
func set_state(model: BattleModel, move_hints: Array[Vector2i] = [], attack_hints: Array[Vector2i] = [], match_previews: Dictionary = {}) -> void:
	_model = model
	_move_hints = move_hints
	_attack_hints = attack_hints
	_match_previews = match_previews
	_sync_visual_tokens()
	queue_redraw()


func set_window(cells: Array[Vector2i], remaining: float) -> void:
	_window_cells = cells
	_window_remaining = remaining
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
	if _chest_highlight_id() >= 0:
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


## 把 _visual_pos 的 token 集合同步成"玩家 + 当前存活敌人"：新 token 直接定位到目标格
## （不从远处滑进来），消失的 token（敌人死亡）直接丢弃，避免字典无限增长。
func _sync_visual_tokens() -> void:
	if _model == null:
		return
	var keep: Dictionary = {}
	_set_visual_target("player", Vector2(_model.player_pos))
	keep["player"] = true
	for enemy: Dictionary in _model.get_enemies():
		var token: String = "e%d" % int(enemy.get("id", -1))
		_set_visual_target(token, Vector2(enemy.get("pos", Vector2i.ZERO)))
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


## 画一块色块；alpha/scale/y_offset/flash 供消除动画缩放淡出、回弹落下使用（静置时是 1/1/0/0）。
## 静置颜色刻意做淡（填充 0.13 / 描边 0.40 / 字 0.52），把视觉让给单位 token、路线预览与红区。
func _draw_color_tile(origin: Vector2, pos: Vector2i, color: String, alpha: float, scale: float, y_offset: float, flash: float, x_offset: float = 0.0) -> void:
	var c: Color = BattleCatalog.color_of(color)
	var base: Rect2 = _cell_rect(origin, pos, 0)
	var center: Vector2 = base.position + base.size * 0.5
	var sz: Vector2 = base.size * scale
	var rect := Rect2(center - sz * 0.5 + Vector2(x_offset, y_offset), sz)
	var floor_key := "floor_" + color
	var plate := art.get(floor_key) as Texture2D if art != null and floor_key in art else null
	if plate != null:
		draw_texture_rect(plate, rect, false, Color(1, 1, 1, alpha))
	else:
		draw_rect(rect, Color(c.r, c.g, c.b, TILE_FILL_ALPHA * alpha))
	if flash > 0 and prefs.flash:
		draw_rect(rect, Color(1, 1, 1, flash * alpha * 0.65))
	var font: Font = get_theme_default_font()
	var symbol: Texture2D = art.get(color) as Texture2D if art != null and color in BattleCatalog.COLOR_ORDER else null
	if symbol != null:
		draw_texture_rect(symbol, rect, false, Color(1, 1, 1, alpha * symbol_alpha))
		return
	var wname: String = String(BattleCatalog.weapon(color).get("name", "?"))
	var font_size: int = int(round(15.0 * scale))
	draw_string(font, Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + float(font_size) * 0.35), wname.substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, Color(c.r, c.g, c.b, TILE_GLYPH_ALPHA * alpha))


## 画单位 token：比格子更大的圆（带投影/深色底圈/高光/描边），important 时再加金色外发光。
func _draw_unit_token(center: Vector2, radius: float, fill: Color, glyph: String, glyph_size: int, important: bool = false, kind: String = "") -> void:
	var font: Font = get_theme_default_font()
	var portrait := art.get(kind) as Texture2D if art != null and kind in art else null
	if portrait != null:
		var rect := Rect2((center - Vector2.ONE * tile_size * 0.5).round(), Vector2.ONE * tile_size)
		draw_rect(rect.grow(-1), Color("13120ef0"))
		if important:
			draw_rect(rect, Color("f8ce75"), false, 2)
		draw_texture_rect(portrait, rect, false)
		return
	draw_circle(center, radius, fill)
	var glyph_text: String = glyph.substr(0, 1)
	var text_size: Vector2 = font.get_string_size(glyph_text, HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_size)
	var baseline: Vector2 = center + Vector2(-text_size.x * 0.5, float(glyph_size) * 0.36)
	draw_string(font, baseline + Vector2(1.5, 1.5), glyph_text, HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_size, Color(0.0, 0.0, 0.0, 0.60))
	draw_string(font, baseline, glyph_text, HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_size, Color(1.0, 1.0, 1.0, 0.98))


## 敌人血条：26×8 像素宝石槽（黑描边 + 深色空槽 + 红色宝石切面填充）+ 3×5 像素数字居中，
## 压在 token 顶部边缘；dim = true（休眠未警觉）时整体压暗至 60%，数字仍清晰。
func _draw_unit_hp_bar(center: Vector2, radius: float, hp: int, max_hp: int, _font: Font, dim: bool = false) -> void:
	var unit: float = float(tile_size) / 32.0
	var w: float = 26.0 * unit
	var h: float = 8.0 * unit
	var top_left := Vector2(center.x - w * 0.5, center.y - radius * 0.78 - h * 0.5)
	PixelUI.drop_shadow(self, top_left, unit, 0, 0, 26, 8)
	PixelUI.draw_enemy_plate(self, top_left, unit, 0, 0, hp, max_hp, dim)


## 主角专属状态（与敌人区分开）：32×7 像素宝石血条挂在格子正上方（不遮脸，濒危时外描边 0.4s 呼吸闪烁）+
## 32×6 能量宝石槽挂在格子正下方（当前武器色填充，prefs.arcs 关闭时隐藏；无武器用中性灰）+
## 11×11 像素朝向箭头挂在状态牌外侧（FACING_ANCHOR，四向不压血条/能量条/角色）。
## cell_origin = 角色所在格左上角屏幕坐标（不含突进/震屏视觉偏移，状态牌钉在格子栅格上不跟着角色抖）。
func _draw_player_status(cell_origin: Vector2, hp: int, max_hp: int, energy: int, energy_max: int, weapon_color: String, facing: Vector2i) -> void:
	var unit: float = float(tile_size) / 32.0
	var hp_ratio: float = clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)
	var blink: float = -1.0
	if hp_ratio <= PixelUI.HP_CRIT_RATIO:
		blink = 0.5 + 0.5 * sin(_clock * TAU / PixelUI.CRIT_BLINK_PERIOD)
	PixelUI.drop_shadow(self, cell_origin, unit, 0, -8, 32, 7)
	PixelUI.draw_hp_plate(self, cell_origin, unit, 0, -8, hp_ratio, blink)
	if bool(prefs.get("arcs", true)):
		PixelUI.drop_shadow(self, cell_origin, unit, 0, 35, 32, 6)
		PixelUI.draw_energy_plate(self, cell_origin, unit, 0, 35, energy, energy_max, weapon_color)
	var dir_name: String = PixelUI.dir4_name(facing)
	var anchor: Vector2 = FACING_ANCHOR.get(dir_name, FACING_ANCHOR["right"])
	PixelUI.draw_facing_arrow(self, cell_origin, unit, int(anchor.x), int(anchor.y), dir_name)


## 当前可以按 E 交互的死亡宝箱 id（主角站在箱子上或旁边、且处于玩家回合 / 胜利阶段）；没有返回 -1。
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


## 画死亡宝箱 token：木箱 + 金色包边 + 锁孔，尺寸约 1.18×0.92 格（压出格子边界）。
## highlighted 时加金色呼吸光环；上方浮出「E」提示徽章（主角站在旁边可搜索）。
func _draw_chest_token(origin: Vector2, pos: Vector2i, highlighted: bool, font: Font, pulse: float) -> void:
	if not Engine.is_editor_hint() and (_model == null or not _model.in_bounds(pos)):
		return
	var s: float = float(tile_size)
	var center: Vector2 = origin + (Vector2(pos) + Vector2(0.5, 0.5)) * s
	center.y += sin(pulse * 2.2 + float(pos.x) * 0.9) * 1.2
	if highlighted:
		var glow: float = 0.5 + 0.5 * sin(pulse * 4.0)
		draw_arc(center, s * 0.72, 0.0, TAU, 32, Color(1.0, 0.84, 0.40, 0.28 + 0.22 * glow), 8.0)
		draw_arc(center, s * 0.78, 0.0, TAU, 32, Color(1.0, 0.90, 0.55, 0.85), 2.0)
	var w: float = s * 1.18
	var h: float = s * 0.92
	var body := Rect2(center - Vector2(w * 0.5, h * 0.5 - s * 0.04), Vector2(w, h))
	# 地面投影
	draw_circle(center + Vector2(0.0, h * 0.46), w * 0.42, Color(0.0, 0.0, 0.0, 0.42))
	if art != null and art.chest != null:
		draw_texture_rect(art.chest, _cell_rect(origin, pos, 0), false)
	else:
		# 箱体
		draw_rect(body.grow(3.0), Color(0.05, 0.035, 0.025, 0.98), true)
		draw_rect(body, Color(0.50, 0.33, 0.17, 0.98), true)
		var lid := Rect2(body.position, Vector2(body.size.x, body.size.y * 0.36))
		draw_rect(lid, Color(0.63, 0.42, 0.21, 0.98), true)
		draw_rect(Rect2(lid.position + Vector2(2.0, 2.0), Vector2(lid.size.x - 4.0, 2.0)), Color(1.0, 0.86, 0.58, 0.45), true)
		# 金色包边 / 中缝 / 锁扣
		draw_rect(Rect2(body.position + Vector2(0.0, body.size.y * 0.36 - 1.5), Vector2(body.size.x, 3.0)), Color(0.90, 0.72, 0.32, 0.95), true)
		draw_rect(Rect2(body.position + Vector2(body.size.x * 0.5 - 3.0, body.size.y * 0.36 - 3.0), Vector2(6.0, body.size.y * 0.52)), Color(0.92, 0.76, 0.36, 0.95), true)
		draw_rect(body, Color(1.0, 0.86, 0.45, 0.88), false, 2.0)
		draw_circle(center + Vector2(0.0, body.size.y * 0.10), 3.4, Color(0.14, 0.09, 0.03, 0.95))
		# 字样
		draw_string(font, Vector2(body.position.x, body.position.y + body.size.y * 0.82), "宝", HORIZONTAL_ALIGNMENT_CENTER, body.size.x, 14, Color(1.0, 0.95, 0.82, 0.92))
	# 可交互提示：上方浮一个「E」徽章
	if highlighted:
		var badge: Vector2 = center + Vector2(0.0, -h * 0.5 - 15.0 - 2.0 * sin(pulse * 4.0))
		draw_circle(badge + Vector2(0.0, 1.5), 11.0, Color(0.0, 0.0, 0.0, 0.55))
		draw_circle(badge, 10.5, Color(0.07, 0.06, 0.04, 0.96))
		draw_arc(badge, 10.5, 0.0, TAU, 20, Color(1.0, 0.86, 0.45, 0.98), 2.0)
		draw_string(font, Vector2(badge.x - 10.5, badge.y + 5.0), str(prefs.get("search_key", "E")), HORIZONTAL_ALIGNMENT_CENTER, 21.0, 14, Color(1.0, 0.92, 0.55, 0.98))


## 休眠敌人（还没发现玩家）的触发范围边界：曼哈顿距离恰好 == aggro_range 的格子画淡琥珀细框
## （墙/宝箱格不画）。玩家走进这个范围，敌人才会警觉启动。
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
			var rect: Rect2 = _cell_rect(origin, pos, 8.0)
			draw_rect(rect, Color(1.0, 0.72, 0.34, 0.22), false, 1.5)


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
			if not _model.known(pos):
				continue
			if _model.is_gravity_wall(pos):
				_paint_gravity_wall(origin, pos, _model.gravity_kind(pos))
				continue
			if _model.is_wall(pos):
				var wall_rect: Rect2 = _cell_rect(origin, pos, 0)
				_paint_wall(wall_rect)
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
				var empty_rect: Rect2 = _cell_rect(origin, pos, 2.0)
				draw_rect(empty_rect, Color(0.12, 0.13, 0.17), true)
				draw_rect(empty_rect, Color(0.21, 0.23, 0.29), false, 1.0)
				# 门色块被清掉后原地留下的传送门（格子已无色块、可站立）
				if not has_fx_entry and _model.is_portal_open(pos):
					_draw_portal(origin, pos, _model.portal_ready(pos))
				continue
			if not has_fx_entry:
				_draw_color_tile(origin, pos, color, 1.0, 1.0, 0.0, 0.0)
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
	if _model.in_raid() and _model.known(_model.exit_cell):
		_paint_exit(origin, _model.exit_cell)
	_danger(origin)
	for pad: Vector2i in _model.pads:
		if _model.known(pad):
			_draw_pad(origin, pad, _model.pads[pad])
	if _model.reveal_radius > 0:
		for y: int in range(first.y, last.y):
			for x: int in range(first.x, last.x):
				var pos := Vector2i(x, y)
				var fog := smoothstep(4.0, 9.8, Vector2(pos).distance_to(_visual_cell("player", Vector2(_model.player_pos))))
				if fog > 0.0:
					draw_rect(_cell_rect(origin, pos, 0), Color(0.04, 0.036, 0.022, fog * 0.88))
	# 1.5) 消除粒子
	for p: Dictionary in _particles:
		var life_ratio: float = clampf(float(p.get("life", 0.0)) / maxf(0.001, float(p.get("max_life", 1.0))), 0.0, 1.0)
		var pcol: Color = p.get("color", Color(1, 1, 1))
		pcol.a = life_ratio
		draw_circle(origin + (p.get("pos", Vector2.ZERO) as Vector2), float(p.get("radius", 2.0)) * (0.5 + 0.5 * life_ratio), pcol)
	# 2) 移动/攻击范围预览（只在玩家回合画，按键按下去的瞬间状态立刻过时，纯提示用）
	var hint_unit: float = float(tile_size) / 32.0
	for cell: Vector2i in _move_hints:
		var mrect: Rect2 = _cell_rect(origin, cell, 0)
		PixelUI.draw_corner_brackets(self, mrect.position, hint_unit, PixelUI.MOVE_HI, PixelUI.MOVE_SH)
	for key: Variant in _match_previews.keys():
		if not (key is Vector2i):
			continue
		var cell: Vector2i = key as Vector2i
		var mprect: Rect2 = _cell_rect(origin, cell, 0)
		PixelUI.draw_match_frame(self, mprect.position, hint_unit, String(_match_previews[key]))
	for cell: Vector2i in _attack_hints:
		var arect: Rect2 = _cell_rect(origin, cell, 0)
		PixelUI.draw_corner_brackets(self, arect.position, hint_unit, PixelUI.ATTACK_HI, PixelUI.ATTACK_SH)
	# 3) 敌人意图红区 + 休眠敌人的触发范围边界
	for enemy: Dictionary in _model.get_enemies():
		if not _model.known(enemy["pos"]):
			continue
		if not bool(enemy.get("alerted", false)):
			var edef_r: Dictionary = BattleCatalog.enemy(String(enemy.get("type", "")))
			_draw_aggro_range(origin, enemy.get("pos", Vector2i.ZERO), int(edef_r.get("aggro_range", 0)))
		var intent: Dictionary = enemy.get("intent", {})
		if intent.get("kind", "") == "move":
			var direction: Vector2i = intent.get("dir", Vector2i.ZERO)
			if direction != Vector2i.ZERO:
				# 9×9 空心折角箭头，贴在朝目标格移动方向的格边（marker 逻辑与旧折线版一致，仅改画法）。
				var icell_origin: Vector2 = _cell_rect(origin, enemy["pos"], 0).position
				var ix: int = int(round(16.0 + float(direction.x) * 24.3 - 4.5))
				var iy: int = int(round(16.0 + float(direction.y) * 24.3 - 4.5))
				PixelUI.draw_intent_arrow(self, icell_origin, hint_unit, ix, iy, PixelUI.dir4_name(direction))
		if String(intent.get("kind", "")) != "attack":
			continue
		var cells_raw: Variant = intent.get("cells", null)
		if not (cells_raw is Array):
			continue
		var cells: Array = cells_raw
		for c_raw: Variant in cells:
			var cell: Vector2i = c_raw
			if not _model.in_bounds(cell):
				continue
			var rect: Rect2 = _cell_rect(origin, cell, 5.0)
			draw_rect(rect, Color(1.0, 0.25, 0.25, 0.28), true)
			draw_rect(rect, Color(1.0, 0.35, 0.35, 0.85), false, 2.0)
	# 4) 交锋窗口：红区高亮 + 顶部提示（空格弹反 / 方向键借步）
	if _window_active:
		for cell: Vector2i in _window_cells:
			if not _model.in_bounds(cell):
				continue
			var rect: Rect2 = _cell_rect(origin, cell, 7.0)
			draw_rect(rect, Color(1.0, 0.75, 0.3, 0.25), true)
			draw_rect(rect, Color(1.0, 0.82, 0.42, 0.95), false, 2.5)
		var can_parry: bool = _model.energy >= BattleModel.PARRY_COST and _window_cells.has(_model.player_pos)
		var text: String = "方向键闪避    %.2f s" % maxf(_window_remaining, 0.0)
		if can_parry:
			text = "%s 弹反 · 方向键闪避    %.2f s" % [prefs.get("parry_key", "Space"), maxf(_window_remaining, 0.0)]
		if _window_parry:
			text = "准备弹反    %.2f s" % maxf(_window_remaining, 0.0)
		elif _window_move != Vector2i.ZERO:
			text += " ｜ 已选 %s" % _dir_arrow(_window_move)
		draw_rect(Rect2(size.x * 0.5 - 210, 108, 420, 34), Color(0.02, 0.06, 0.08, 0.92))
		draw_string(font, Vector2(10.0, 132.0), text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 20, 15, Color(1.0, 0.86, 0.48))
	# 4.5) 死亡宝箱：敌人倒下后留在原地的容器 token（压出格子边界；主角在旁边时金光呼吸 + E 提示徽章）
	var highlight_chest_id: int = _chest_highlight_id()
	for chest: Dictionary in _model.get_chests():
		if not _model.known(chest["pos"]):
			continue
		var highlighted: bool = int(chest.get("id", -2)) == highlight_chest_id
		_draw_chest_token(origin, chest.get("pos", Vector2i.ZERO), highlighted, font, _clock)
	# 5) 敌人：大号 token（压出格子边界），带投影/描边/血条/血量数字/硬直徽章；休眠（未发现玩家）时压暗 + 「?」徽章
	for enemy: Dictionary in _model.get_enemies():
		var eid: int = int(enemy.get("id", -1))
		var epos_logical: Vector2i = enemy.get("pos", Vector2i.ZERO)
		if not _model.known(epos_logical):
			continue
		var epos: Vector2 = _visual_cell("e%d" % eid, Vector2(epos_logical))
		var edef: Dictionary = BattleCatalog.enemy(String(enemy.get("type", "")))
		var ecol: Color = edef.get("color", Color(0.9, 0.4, 0.4))
		var ename: String = String(edef.get("name", "敌"))
		var important: bool = bool(edef.get("important", false))
		var alerted: bool = bool(enemy.get("alerted", false))
		if not alerted:
			# 休眠：还没发现玩家 → 压暗去饱和（和已警觉的亮色 token 一眼区分）
			ecol = ecol.lerp(Color(0.52, 0.55, 0.63), 0.62).darkened(0.10)
			important = false
		var radius: float = float(tile_size) * (UNIT_RADIUS_IMPORTANT if important else token_radius * 0.94)
		var center: Vector2 = origin + (epos + Vector2(0.5, 0.5)) * float(tile_size)
		# 攻击命中时：敌人朝攻击方向后仰 + 提亮作为受击反馈
		var kick: Vector2 = _enemy_hit_kick(eid)
		if kick.length() > 0.001:
			center += kick
			ecol = ecol.lightened(0.38 * clampf(kick.length() / 7.0, 0.0, 1.0))
		_draw_unit_token(center, radius, ecol, ename.substr(0, 1), int(radius * 0.80), important, String(enemy.get("type", "")))
		# 血条：压在 token 顶部边缘（参考图样式：黑底红条 + 白字数值），休眠时压暗
		_draw_unit_hp_bar(center, radius, int(enemy.get("hp", 0)), int(enemy.get("max_hp", 1)), font, not alerted)
		if not alerted:
			var q_c: Vector2 = center + Vector2(radius * 0.76, radius * 0.76)
			draw_circle(q_c, 10.0, Color(0.06, 0.07, 0.10, 0.95))
			draw_circle(q_c, 8.6, Color(0.56, 0.61, 0.71, 0.98))
			draw_string(font, Vector2(q_c.x - 8.6, q_c.y + 4.5), "?", HORIZONTAL_ALIGNMENT_CENTER, 17.2, 11, Color(0.08, 0.10, 0.14, 0.98))
		if bool(enemy.get("staggered", false)):
			var badge_c: Vector2 = center + Vector2(radius * 0.76, radius * 0.76)
			draw_circle(badge_c, 10.5, Color(0.08, 0.07, 0.02, 0.95))
			draw_circle(badge_c, 9.0, Color(1.0, 0.85, 0.35, 0.98))
			draw_string(font, Vector2(badge_c.x - 9.0, badge_c.y + 4.5), "晕", HORIZONTAL_ALIGNMENT_CENTER, 18.0, 11, Color(0.15, 0.10, 0.02, 0.95))
	# 6) 玩家：大号圆形 token（压出格子边界）+ 外侧朝向箭头；攻击时朝朝向突进出刀
	var ppos: Vector2 = _visual_cell("player", Vector2(_model.player_pos))
	var pcenter: Vector2 = origin + (ppos + Vector2(0.5, 0.5)) * float(tile_size)
	var lunge: float = _attack_lunge()
	if lunge > 0.0 and not _attack_fx.is_empty():
		var afacing: Vector2i = _attack_fx.get("facing", _model.facing)
		if afacing == Vector2i.ZERO:
			afacing = Vector2i(1, 0)
		pcenter += Vector2(afacing) * lunge * float(tile_size) * ATTACK_LUNGE_CELLS
	var pradius: float = float(tile_size) * token_radius * (1.0 + 0.08 * lunge)
	_draw_unit_token(pcenter, pradius, Color(0.72, 0.45, 1.0), "我", int(pradius * 0.82), true, "runner")
	# 主角状态（与敌人区分）：血条/能量条/朝向箭头钉在格子栅格原点上（不用 pcenter，避免攻击突进时状态牌跟着抖）。
	var pcell_origin: Vector2 = origin + ppos * float(tile_size)
	_draw_player_status(pcell_origin, _model.player_hp, _model.player_max_hp, _model.energy, BattleModel.ENERGY_MAX, _model.equipped_color, _model.facing)
	# 单位踩在周期机关上时重绘倒计时，防止被角色贴图盖住。
	for cell: Vector2i in _model.devices:
		if not _model.known(cell) or (cell != _model.player_pos and _model.enemy_at(cell).is_empty()):
			continue
		var left := TurnDevices.remaining(_model.devices[cell], _model.turn)
		var badge := _cell_rect(origin, cell, 0).position
		draw_rect(Rect2(badge, Vector2(19,20)), Color("b03121") if left == 1 else Color("4f371e"))
		draw_string(font, badge + Vector2(0,16), str(left), HORIZONTAL_ALIGNMENT_CENTER, 19,16,Color.WHITE)
	# 6.5) 攻击动效：刀光 + 命中爆点（画在单位之上、弹窗之下）
	_draw_attack_fx(origin, font)
	# 7) 浮动数字（伤害/治疗/能量）
	for popup: Dictionary in _popups:
		var duration: float = maxf(0.001, float(popup.get("duration", POPUP_DURATION)))
		var t: float = float(popup["t"])
		var fade: float = 1.0 - clampf(t / duration, 0.0, 1.0)
		var cell: Vector2 = popup["cell"]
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
	# 8) 顶部效果横幅弹窗（四消后说明获得了什么效果）
	if not _banner.is_empty():
		if not _window_active:
			# 让开顶部回合 HUD 面板（约 0..102）。
			_draw_banner(Vector2(0, 132), size, font)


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
