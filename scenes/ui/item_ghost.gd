class_name ItemGhost
extends Control
## 拖拽残影：跟随鼠标画被拖的物品；拖拽过程中按 R 翻转朝向（改 DragPayload）。

var _payload: DragPayload
var _font: Font


func setup(payload: DragPayload, font: Font) -> void:
	_payload = payload
	_font = font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
	if _payload == null:
		return
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_R:
			_payload.rotate_cw()
			queue_redraw()


func _draw() -> void:
	if _payload == null:
		return
	var size_cells: Vector2i = LootCatalog.item_size(_payload.def_id, _payload.rotated)
	if size_cells.x <= 0:
		return
	var origin: Vector2 = -Vector2(_payload.offset) * float(ItemDraw.CELL)
	var rect := Rect2(origin, Vector2(size_cells) * float(ItemDraw.CELL)).grow(-2.0)
	ItemDraw.draw_item(self, _font, rect, _payload.def_id, _payload.rotated, true)
