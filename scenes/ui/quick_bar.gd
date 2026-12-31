@tool
class_name QuickBar
extends Control
## 快捷补给栏（v1.3）：大厅角色面板底部、战斗 HUD 底部、局内背包面板共用。
## 显示 4 个固定槽位（最多 SetupBattleCommand.MAX_LOADOUT 件）及对应按键；`items` 可以是紧凑列表，
## 也可以是按下标 = 槽位的 4 项数组（空槽为 {}，局内背包面板可把消耗品拖到指定格）。
## 纯视图：只画格子 / 物品图标 / 按键角标，不改任何状态；点击已占用格经信号 slot_clicked 交给场景处理。

signal slot_clicked(slot: int)

const SLOT_SIZE := 60.0
const SLOT_GAP := 8.0
const SLOT_COUNT := SetupBattleCommand.MAX_LOADOUT

## 仅战斗边栏使用。大厅和背包保留原来的尺寸、物名、拖放和点击热区。
@export var field_strip := false
var selected_slot := -1:
	set(value):
		if value != selected_slot:
			selected_slot = value
			queue_redraw()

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
## 拖拽悬停高亮槽位（局内背包面板拖消耗品到快捷栏时由 battle.gd 写入；-1 = 无）
var _drop_hover := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS if field_strip else Control.MOUSE_FILTER_STOP
	custom_minimum_size = _slot_rect(SLOT_COUNT - 1).end
	queue_redraw()


## 由 main.gd 在刷新时注入：items 为 LoadoutQuery 结果，keys 为各槽位当前按键名。
func set_loadout(items: Array[Dictionary], keys: PackedStringArray) -> void:
	_items = items
	_keys = keys
	queue_redraw()


func _slot_rect(slot: int) -> Rect2:
	if field_strip:
		return Rect2(slot * 50, 0, 46, 54)
	return Rect2(Vector2(slot * (SLOT_SIZE + SLOT_GAP), 0.0), Vector2(SLOT_SIZE, SLOT_SIZE))


func slot_at(local_pos: Vector2) -> int:
	for i: int in range(SLOT_COUNT):
		if _slot_rect(i).has_point(local_pos):
			return i
	return -1


## 拖拽悬停槽位（-1 清除高亮）；只重绘，不改数据。
func set_drop_hover(slot: int) -> void:
	if slot == _drop_hover:
		return
	_drop_hover = slot
	queue_redraw()


func _slot_entry(slot: int) -> Dictionary:
	if slot < 0 or slot >= SLOT_COUNT or slot >= _items.size():
		return {}
	var entry: Dictionary = _items[slot]
	if entry.is_empty() or String(entry.get("def_id", "")) == "":
		return {}
	return entry


## 某槽位是否有已装入的消耗品（只读，测试 / 场景用）。
func slot_filled(slot: int) -> bool:
	return not _slot_entry(slot).is_empty()


func _gui_input(event: InputEvent) -> void:
	if not field_strip and event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var slot: int = slot_at(mb.position)
			if slot >= 0 and slot_filled(slot):
				slot_clicked.emit(slot)
				accept_event()


func _get_tooltip(at_position: Vector2) -> String:
	var slot: int = slot_at(at_position)
	var entry: Dictionary = _slot_entry(slot)
	if entry.is_empty():
		return "空槽 · 从背包装入补给" if field_strip and slot >= 0 else ""
	var def: Dictionary = LootCatalog.item_def(String(entry.get("def_id", "")))
	if def.is_empty():
		return ""
	var key_name: String = _keys[slot] if slot < _keys.size() else "?"
	if field_strip:
		return ("%s  %s\n%s" % [key_name, def.name, def.get("desc", "")]).strip_edges()
	if def.has("desc"):
		return "%s   /   %s\n%s" % [def["tag"], def["name"], def["desc"]]
	return "%s   /   %s\n战斗中按 %s 使用，用掉即消耗" % [def["tag"], def["name"], key_name]


func _draw_strip_slot(slot: int, font: Font) -> void:
	var r := _slot_rect(slot)
	var entry := _slot_entry(slot)
	var active := selected_slot == slot
	var ink := PixelUI.ENAMEL_AMBER if active else PixelUI.TEXT_SUB
	draw_rect(r, PixelUI.with_alpha(PixelUI.ENAMEL_BLACK, 0.85))
	draw_rect(r.grow(-1), ink if active else PixelUI.ENAMEL_EDGE, false, 2 if active else 1)
	if not entry.is_empty():
		var icon := ItemIcons.texture(entry.def_id)
		if icon != null:
			draw_texture_rect(icon, Rect2(r.position + Vector2(7, 4), Vector2(32, 32)), false)
		else:
			draw_string(font, r.position + Vector2(3, 25), String(LootCatalog.item_def(entry.def_id).get("name", "?")).left(3), HORIZONTAL_ALIGNMENT_CENTER, 40, 12, ink)
		draw_rect(Rect2(r.position + Vector2(8, 1), Vector2(30, 2)), PixelUI.ENAMEL_COPPER)
	else:
		draw_rect(Rect2(r.position + Vector2(18, 19), Vector2(10, 2)), PixelUI.ENAMEL_STEEL)
	if slot < _keys.size():
		draw_string(font, r.position + Vector2(2, 48), _keys[slot], HORIZONTAL_ALIGNMENT_CENTER, 42, 12, ink if not entry.is_empty() else PixelUI.ENAMEL_ASH)


func _draw() -> void:
	var font: Font = get_theme_default_font()
	for i: int in range(SLOT_COUNT):
		if field_strip:
			_draw_strip_slot(i, font)
			continue
		var rect: Rect2 = _slot_rect(i).grow(-1.5)
		if art != null and art.cell != null:
			draw_texture_rect(art.cell, rect, false)
		else:
			draw_rect(rect, PixelUI.ENAMEL_IRON, true)
			draw_rect(rect, PixelUI.ENAMEL_COPPER, false, 1.5)
		var entry: Dictionary = _slot_entry(i)
		if not entry.is_empty():
			ItemDraw.draw_item(self, font, _slot_rect(i).grow(-2.0), String(entry.get("def_id", "")), false, false, art)
		if i < _keys.size():
			var badge := Rect2(_slot_rect(i).position + Vector2(3.0, 3.0), Vector2(15.0, 15.0))
			draw_rect(badge, PixelUI.with_alpha(PixelUI.ENAMEL_DEEP, 0.92), true)
			draw_string(font, badge.position + Vector2(0.0, 12.0), _keys[i], HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 11, PixelUI.ENAMEL_PAPER)
		if i == _drop_hover:
			draw_rect(_slot_rect(i).grow(-1.0), PixelUI.with_alpha(PixelUI.ENAMEL_AMBER, 0.95), false, 3.0)
			draw_rect(_slot_rect(i).grow(-3.5), PixelUI.with_alpha(PixelUI.ENAMEL_AMBER, 0.18), true)
