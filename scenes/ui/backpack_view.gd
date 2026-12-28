class_name BackpackView
extends Control
## 背包 6×4 网格视图。
## 画格子与物品；拖拽走 Godot 内置拖放 API（_get_drag_data / _can_drop_data / _drop_data），
## 拖拽过程中按 R 由 ItemGhost 翻转朝向。落点合法性通过注入的 can_place Callable 询问。

signal item_dropped(payload: DragPayload, origin_cell: Vector2i)

## 每格像素（可调）；场景里同时调 custom_minimum_size = 6*cell_size+2*padding × 4*cell_size+2*padding
@export var cell_size: int = 48
@export var padding: float = 6.0
## main.gd 注入：can_place(def_id, x, y, ignore_uid, rotated) -> bool
var can_place: Callable = Callable()

var _items: Array[Dictionary] = []
var _dragging_uid := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_state(items: Array[Dictionary], dragging_uid: int = -1) -> void:
	_items = items
	_dragging_uid = dragging_uid
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_dragging_uid = -1
		queue_redraw()


func _get_drag_data(at_position: Vector2) -> Variant:
	var cell: Vector2i = _cell_at(at_position)
	if cell.x < 0:
		return null
	var item: Dictionary = _item_at(cell)
	if item.is_empty():
		return null
	var uid: int = int(item.get("uid", 0))
	var def_id: String = String(item.get("def_id", ""))
	var rotated: bool = bool(item.get("rotated", false))
	var offset := Vector2i(cell.x - int(item.get("x", 0)), cell.y - int(item.get("y", 0)))
	var payload := DragPayload.new("backpack", uid, def_id, rotated, offset)
	_dragging_uid = uid
	queue_redraw()
	var ghost := ItemGhost.new()
	ghost.setup(payload, get_theme_default_font())
	set_drag_preview(ghost)
	return payload


func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if not (data is DragPayload):
		return false
	if not can_place.is_valid():
		return false
	var payload: DragPayload = data as DragPayload
	var target: Vector2i = _drop_origin(at_position, payload)
	if target.x < 0:
		return false
	var ignore_uid: int = payload.uid if payload.source == "backpack" else -1
	return bool(can_place.call(payload.def_id, target.x, target.y, ignore_uid, payload.rotated))


func _drop_data(at_position: Vector2, data: Variant) -> void:
	if not (data is DragPayload):
		return
	var payload: DragPayload = data as DragPayload
	var target: Vector2i = _drop_origin(at_position, payload)
	_dragging_uid = -1
	queue_redraw()
	if target.x < 0:
		return
	item_dropped.emit(payload, target)


func _drop_origin(at_position: Vector2, payload: DragPayload) -> Vector2i:
	var cell: Vector2i = _cell_at(at_position)
	if cell.x < 0:
		return Vector2i(-1, -1)
	return cell - payload.offset


func _cell_at(pos: Vector2) -> Vector2i:
	var local: Vector2 = pos - Vector2(padding, padding)
	if local.x < 0.0 or local.y < 0.0:
		return Vector2i(-1, -1)
	var cx: int = int(local.x / float(cell_size))
	var cy: int = int(local.y / float(cell_size))
	if cx >= BackpackModel.WIDTH or cy >= BackpackModel.HEIGHT:
		return Vector2i(-1, -1)
	return Vector2i(cx, cy)


func _item_at(cell: Vector2i) -> Dictionary:
	for item: Dictionary in _items:
		var def_id: String = String(item.get("def_id", ""))
		var size_cells: Vector2i = LootCatalog.item_size(def_id, bool(item.get("rotated", false)))
		var x: int = int(item.get("x", 0))
		var y: int = int(item.get("y", 0))
		if cell.x >= x and cell.x < x + size_cells.x and cell.y >= y and cell.y < y + size_cells.y:
			return item
	return {}


func _draw() -> void:
	var font: Font = get_theme_default_font()
	var cell_bg := Color(0.12, 0.13, 0.17)
	var cell_line := Color(0.25, 0.27, 0.33)
	for y: int in range(BackpackModel.HEIGHT):
		for x: int in range(BackpackModel.WIDTH):
			var rect := Rect2(Vector2(padding + x * cell_size, padding + y * cell_size), Vector2(cell_size, cell_size)).grow(-1.5)
			draw_rect(rect, cell_bg, true)
			draw_rect(rect, cell_line, false, 1.5)
	for item: Dictionary in _items:
		var uid: int = int(item.get("uid", 0))
		if uid == _dragging_uid:
			continue
		var def_id: String = String(item.get("def_id", ""))
		var rotated: bool = bool(item.get("rotated", false))
		var size_cells: Vector2i = LootCatalog.item_size(def_id, rotated)
		if size_cells.x <= 0:
			continue
		var origin := Vector2(padding + int(item.get("x", 0)) * cell_size, padding + int(item.get("y", 0)) * cell_size)
		var rect := Rect2(origin, Vector2(size_cells) * float(cell_size)).grow(-2.0)
		ItemDraw.draw_item(self, font, rect, def_id, rotated, false)
