class_name ItemGhost
extends Control
## 拖拽残影：由 main.gd 每帧把 position 对齐到鼠标（自己驱动，不用内置拖放预览，保证跟手）。
## 画法：抓在物品的第 offset 格 → 物品左上角画在本地坐标 -offset*CELL，光标下的那块始终是抓的那一块。

var _payload: DragPayload
var _font: Font


func setup(payload: DragPayload, font: Font) -> void:
	_payload = payload
	_font = font
	queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if _payload == null:
		return
	var size_cells: Vector2i = LootCatalog.item_size(_payload.def_id, _payload.rotated)
	if size_cells.x <= 0:
		return
	var origin: Vector2 = -Vector2(_payload.offset) * float(ItemDraw.CELL)
	var rect := Rect2(origin, Vector2(size_cells) * float(ItemDraw.CELL)).grow(-2.0)
	ItemDraw.draw_item(self, _font, rect, _payload.def_id, _payload.rotated, true)
