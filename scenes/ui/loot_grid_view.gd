class_name LootGridView
extends Control
## 容器物品格子视图：容器搜完之后才显示，一格格展示该容器搜出的物品。
## 点一下 → loot_clicked(index)（主程序负责自动放进背包）；
## 按住拖动 → 拖拽残影（拖拽中按 R 旋转），拖到背包格子上放下也是合法的落点。

signal loot_clicked(index: int)

## 每格像素与列数、间距（可在编辑器里调；custom_minimum_size 会按它们自动同步）
@export var slot_size: int = 60
@export var columns: int = 4
@export var gap: int = 4

var _loot: Array[Dictionary] = []
var _press_index := -1
var _dragged := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_sync_min_size()


func set_loot(loot: Array[Dictionary]) -> void:
	_loot = loot
	_sync_min_size()
	queue_redraw()


func _sync_min_size() -> void:
	var cols: int = maxi(1, columns)
	var rows: int = maxi(1, int(ceil(float(_loot.size()) / float(cols))))
	custom_minimum_size = Vector2(
		cols * slot_size + (cols - 1) * gap,
		rows * slot_size + (rows - 1) * gap,
	)


func _slot_rect(index: int) -> Rect2:
	var cols: int = maxi(1, columns)
	var col: int = index % cols
	var row: int = index / cols
	return Rect2(Vector2(col * (slot_size + gap), row * (slot_size + gap)), Vector2(slot_size, slot_size))


func _slot_at(pos: Vector2) -> int:
	var total: int = maxi(_loot.size(), maxi(1, columns))
	for i: int in range(total):
		if _slot_rect(i).has_point(pos):
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		var index: int = _slot_at(mb.position)
		if mb.pressed:
			_press_index = index
			_dragged = false
		else:
			# 按下未拖动、原地松手才算"点一下"；拖动由 _get_drag_data 接管
			if index >= 0 and index == _press_index and not _dragged and index < _loot.size():
				loot_clicked.emit(index)
			_press_index = -1
			_dragged = false


func _get_drag_data(at_position: Vector2) -> Variant:
	var index: int = _slot_at(at_position)
	if index < 0 or index >= _loot.size():
		return null
	_dragged = true
	var item: Dictionary = _loot[index]
	var payload := DragPayload.new("loot", int(item.get("uid", 0)), String(item.get("def_id", "")), false, Vector2i.ZERO)
	var ghost := ItemGhost.new()
	ghost.setup(payload, get_theme_default_font())
	set_drag_preview(ghost)
	return payload


func _draw() -> void:
	var font: Font = get_theme_default_font()
	var cols: int = maxi(1, columns)
	var total: int = maxi(_loot.size(), cols)
	for i: int in range(total):
		var rect: Rect2 = _slot_rect(i).grow(-1.0)
		if i < _loot.size():
			ItemDraw.draw_slot(self, font, rect, String(_loot[i].get("def_id", "")))
		else:
			draw_rect(rect, Color(0.12, 0.13, 0.17), true)
			draw_rect(rect, Color(0.22, 0.24, 0.30), false, 1.5)
