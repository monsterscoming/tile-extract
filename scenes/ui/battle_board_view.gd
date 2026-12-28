class_name BattleBoardView
extends Control
## 战斗棋盘绘制（只画，不改状态）：充能格（可消组高亮）、墙、玩家、敌人、意图红区、交锋窗口倒数。
## 尺寸由场景里的 custom_minimum_size / tile_size 决定；tile_size 默认 48，换 32×32 像素贴图时可调回 32。

@export var tile_size: int = 48

var _model: BattleModel = null
var _highlight: Array[Vector2i] = []
var _window_cells: Array[Vector2i] = []
var _window_remaining: float = 0.0
var _window_move: Vector2i = Vector2i.ZERO
var _window_active: bool = false


func set_state(model: BattleModel, highlight: Array[Vector2i]) -> void:
	_model = model
	_highlight = highlight
	queue_redraw()


func set_window(cells: Array[Vector2i], remaining: float) -> void:
	_window_cells = cells
	_window_remaining = remaining
	_window_move = Vector2i.ZERO
	_window_active = true
	queue_redraw()


func update_window(remaining: float, move: Vector2i) -> void:
	_window_remaining = remaining
	_window_move = move
	queue_redraw()


func clear_window() -> void:
	_window_active = false
	_window_cells.clear()
	_window_move = Vector2i.ZERO
	queue_redraw()


func _cell_rect(origin: Vector2, pos: Vector2i, inset: float) -> Rect2:
	return Rect2(origin + Vector2(pos) * float(tile_size), Vector2(tile_size, tile_size)).grow(-inset)


func _draw() -> void:
	if _model == null:
		return
	var font: Font = get_theme_default_font()
	var board_px := Vector2(_model.width, _model.height) * float(tile_size)
	var origin: Vector2 = (size - board_px) * 0.5
	# 1) 地形与充能格
	for y: int in range(_model.height):
		for x: int in range(_model.width):
			var pos := Vector2i(x, y)
			var rect: Rect2 = _cell_rect(origin, pos, 2.0)
			if _model.is_wall(pos):
				draw_rect(rect, Color(0.08, 0.09, 0.12), true)
				draw_rect(rect, Color(0.18, 0.19, 0.24), false, 1.0)
				continue
			var color: String = _model.tile_color(pos)
			if color == "":
				draw_rect(rect, Color(0.12, 0.13, 0.17), true)
				draw_rect(rect, Color(0.21, 0.23, 0.29), false, 1.0)
				continue
			var c: Color = BattleCatalog.color_of(color)
			var lit: bool = _highlight.has(pos)
			draw_rect(rect, Color(c.r, c.g, c.b, 0.42 if lit else 0.22), true)
			draw_rect(rect, c, false, 3.5 if lit else 1.5)
			var wname: String = String(BattleCatalog.weapon(color).get("name", "?"))
			draw_string(font, Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + 5.0), wname.substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 15, Color(c.r, c.g, c.b, 0.95))
	# 2) 敌人意图红区
	for enemy: Dictionary in _model.get_enemies():
		var intent: Dictionary = enemy.get("intent", {})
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
	# 3) 交锋窗口：红区高亮 + 顶部提示
	if _window_active:
		for cell: Vector2i in _window_cells:
			if not _model.in_bounds(cell):
				continue
			var rect: Rect2 = _cell_rect(origin, cell, 7.0)
			draw_rect(rect, Color(1.0, 0.75, 0.3, 0.25), true)
			draw_rect(rect, Color(1.0, 0.82, 0.42, 0.95), false, 2.5)
		var text: String = "交锋窗口 %.2fs ｜ 方向键：闪避 / 弹反" % maxf(_window_remaining, 0.0)
		if _window_move != Vector2i.ZERO:
			text += " ｜ 已选 %s" % _dir_arrow(_window_move)
		draw_string(font, Vector2(10.0, 24.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, Color(1.0, 0.86, 0.48))
	# 4) 敌人
	for enemy: Dictionary in _model.get_enemies():
		var epos: Vector2i = enemy.get("pos", Vector2i.ZERO)
		var edef: Dictionary = BattleCatalog.enemy(String(enemy.get("type", "")))
		var ecol: Color = edef.get("color", Color(0.9, 0.4, 0.4))
		var rect: Rect2 = _cell_rect(origin, epos, 8.0)
		draw_rect(rect, Color(ecol.r, ecol.g, ecol.b, 0.88), true)
		draw_rect(rect, Color(1, 1, 1, 0.85), false, 1.5)
		var ename: String = String(edef.get("name", "敌"))
		draw_string(font, Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + 5.0), ename.substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 16, Color(1, 1, 1, 0.95))
		draw_string(font, Vector2(rect.position.x, rect.position.y + rect.size.y - 3.0), str(int(enemy.get("hp", 0))), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 12, Color(1, 1, 1, 0.95))
		if bool(enemy.get("staggered", false)):
			draw_string(font, Vector2(rect.position.x, rect.position.y + 13.0), "晕", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 12, Color(1.0, 0.95, 0.5))
	# 5) 玩家（圆 + 朝向箭头）
	var ppos: Vector2i = _model.player_pos
	var pcenter: Vector2 = origin + (Vector2(ppos) + Vector2(0.5, 0.5)) * float(tile_size)
	draw_circle(pcenter, float(tile_size) * 0.28, Color(0.72, 0.45, 1.0))
	draw_arc(pcenter, float(tile_size) * 0.28, 0.0, TAU, 24, Color(1, 1, 1, 0.9), 2.0)
	var f: Vector2i = _model.facing
	if f == Vector2i.ZERO:
		f = Vector2i(1, 0)
	draw_line(pcenter + Vector2(f) * float(tile_size) * 0.16, pcenter + Vector2(f) * float(tile_size) * 0.44, Color(1, 1, 1, 0.95), 3.0)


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
