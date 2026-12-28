@tool
class_name QuickBar
extends Control
## 整备大厅角色面板底部的快捷补给栏：显示 LoadoutQuery 选出的消耗品（最多 SetupBattleCommand.MAX_LOADOUT 件）
## 及对应按键。只画格子与物品图标，不改任何状态；格数随 MAX_LOADOUT 自动变化。

const SLOT_SIZE := 60.0
const SLOT_GAP := 8.0
const SLOT_COUNT := SetupBattleCommand.MAX_LOADOUT

@export var art: FieldArt:
	set(value):
		if art != null and art.changed.is_connected(queue_redraw):
			art.changed.disconnect(queue_redraw)
		art = value
		if art != null:
			art.changed.connect(queue_redraw)
		queue_redraw()

var _items: Array[Dictionary] = []
var _keys: PackedStringArray = PackedStringArray()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(SLOT_COUNT * SLOT_SIZE + (SLOT_COUNT - 1) * SLOT_GAP, SLOT_SIZE)
	queue_redraw()


## 由 main.gd 在刷新时注入：items 为 LoadoutQuery 结果，keys 为各槽位当前按键名。
func set_loadout(items: Array[Dictionary], keys: PackedStringArray) -> void:
	_items = items
	_keys = keys
	queue_redraw()


func _slot_rect(slot: int) -> Rect2:
	return Rect2(Vector2(slot * (SLOT_SIZE + SLOT_GAP), 0.0), Vector2(SLOT_SIZE, SLOT_SIZE))


func _slot_at(local_pos: Vector2) -> int:
	for i: int in range(SLOT_COUNT):
		if _slot_rect(i).has_point(local_pos):
			return i
	return -1


func _get_tooltip(at_position: Vector2) -> String:
	var slot: int = _slot_at(at_position)
	if slot < 0 or slot >= _items.size():
		return ""
	var def: Dictionary = LootCatalog.item_def(String(_items[slot].get("def_id", "")))
	if def.is_empty():
		return ""
	var key_name: String = _keys[slot] if slot < _keys.size() else "?"
	if def.has("desc"):
		return "%s   /   %s\n%s" % [def["tag"], def["name"], def["desc"]]
	return "%s   /   %s\n战斗中按 %s 使用，用掉即消耗" % [def["tag"], def["name"], key_name]


func _draw() -> void:
	var font: Font = get_theme_default_font()
	for i: int in range(SLOT_COUNT):
		var rect: Rect2 = _slot_rect(i).grow(-1.5)
		if art != null and art.cell != null:
			draw_texture_rect(art.cell, rect, false)
		else:
			draw_rect(rect, PixelUI.PANEL_TOP, true)
			draw_rect(rect, PixelUI.GOLD_SH, false, 1.5)
		if i < _items.size():
			ItemDraw.draw_item(self, font, _slot_rect(i).grow(-2.0), String(_items[i].get("def_id", "")), false, false, art)
		if i < _keys.size():
			var badge := Rect2(_slot_rect(i).position + Vector2(3.0, 3.0), Vector2(15.0, 15.0))
			draw_rect(badge, Color(0.039, 0.035, 0.027, 0.92), true)
			draw_string(font, badge.position + Vector2(0.0, 12.0), _keys[i], HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 11, PixelUI.GOLD_HI)
