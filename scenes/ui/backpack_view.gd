class_name BackpackView
extends Control
## 背包 6×4 网格视图：只画格子与物品；点击后把 uid / 格子坐标交给上层（main.gd）。

signal item_clicked(uid: int)
signal cell_clicked(cell: Vector2i)

const CELL := 48
const PAD := 6

var _items: Array[Dictionary] = []
var _selected_uid := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(
		PAD * 2 + BackpackModel.WIDTH * CELL,
		PAD * 2 + BackpackModel.HEIGHT * CELL,
	)


func set_state(items: Array[Dictionary], selected_uid: int) -> void:
	_items = items
	_selected_uid = selected_uid
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var cell: Vector2i = _cell_at(mb.position)
			if cell.x < 0:
				return
			var uid: int = _item_uid_at(cell)
			if uid >= 0:
				item_clicked.emit(uid)
			else:
				cell_clicked.emit(cell)


func _cell_at(pos: Vector2) -> Vector2i:
	var local: Vector2 = pos - Vector2(PAD, PAD)
	if local.x < 0.0 or local.y < 0.0:
		return Vector2i(-1, -1)
	var cx: int = int(local.x / float(CELL))
	var cy: int = int(local.y / float(CELL))
	if cx >= BackpackModel.WIDTH or cy >= BackpackModel.HEIGHT:
		return Vector2i(-1, -1)
	return Vector2i(cx, cy)


func _item_uid_at(cell: Vector2i) -> int:
	for item: Dictionary in _items:
		var def: Dictionary = LootCatalog.item_def(String(item.get("def_id", "")))
		if def.is_empty():
			continue
		var x: int = int(item.get("x", 0))
		var y: int = int(item.get("y", 0))
		var w: int = int(def.get("w", 0))
		var h: int = int(def.get("h", 0))
		if cell.x >= x and cell.x < x + w and cell.y >= y and cell.y < y + h:
			return int(item.get("uid", -1))
	return -1


func _draw() -> void:
	var font: Font = get_theme_default_font()
	var cell_bg := Color(0.12, 0.13, 0.17)
	var cell_line := Color(0.25, 0.27, 0.33)
	for y: int in range(BackpackModel.HEIGHT):
		for x: int in range(BackpackModel.WIDTH):
			var rect := Rect2(Vector2(PAD + x * CELL, PAD + y * CELL), Vector2(CELL, CELL)).grow(-1.5)
			draw_rect(rect, cell_bg, true)
			draw_rect(rect, cell_line, false, 1.5)
	for item: Dictionary in _items:
		var uid: int = int(item.get("uid", 0))
		var def: Dictionary = LootCatalog.item_def(String(item.get("def_id", "")))
		if def.is_empty():
			continue
		var w: int = int(def.get("w", 1))
		var h: int = int(def.get("h", 1))
		var origin: Vector2 = Vector2(PAD + int(item.get("x", 0)) * CELL, PAD + int(item.get("y", 0)) * CELL)
		var rect := Rect2(origin, Vector2(w * CELL, h * CELL)).grow(-2.0)
		var col: Color = LootCatalog.tier_color(String(def.get("tier", "")))
		draw_rect(rect, Color(col.r, col.g, col.b, 0.30), true)
		draw_rect(rect, col, false, 3.0 if uid == _selected_uid else 1.5)
		draw_string(font, origin + Vector2(6, 20), String(def.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14 if w >= 2 else 12, Color.WHITE)
		draw_string(font, origin + Vector2(6, 38), "%d×%d" % [w, h], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color(0.82, 0.84, 0.90))
