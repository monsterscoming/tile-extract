class_name ItemGhost
extends Control
## 拖拽残影：由 GridDragController 每帧把 position 直接对齐到鼠标（自己驱动，不用内置拖放预览）。
## 画法：物品左上角画在本地坐标 -grab_frac * 物品像素尺寸 → 抓的那一点永远在鼠标正下方，
## 抓起来时和原位置完全重合（不跳、不抖、不吸角）。残影按来源格子的格宽（cell_px）画。

var _payload: DragPayload
var _font: Font
var art: FieldArt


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
	var size_px: Vector2 = Vector2(size_cells) * _payload.cell_px
	var origin: Vector2 = -_payload.grab_frac * size_px
	var rect := Rect2(origin, size_px).grow(-2.0)
	ItemDraw.draw_item(self, _font, rect, _payload.def_id, _payload.rotated, true, art)
