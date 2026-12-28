class_name StashItemRow
extends Control
## 仓库里的一行物品：可拖到背包（带旋转）；也接受背包物品拖到这一行上（= 存入仓库）。

signal backpack_dropped(payload: DragPayload)

var uid: int = 0
var def_id: String = ""


func setup(p_uid: int, p_def_id: String) -> void:
	uid = p_uid
	def_id = p_def_id


func _ready() -> void:
	custom_minimum_size = Vector2(0, 44)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var def: Dictionary = LootCatalog.item_def(def_id)
	tooltip_text = "%s（%d×%d，价值 %d）\n拖到背包格子取出，拖拽中按 R 旋转；背包物品拖到此处可存入仓库" % [
		String(def.get("name", "")),
		int(def.get("w", 0)),
		int(def.get("h", 0)),
		int(def.get("value", 0)),
	]


func _get_drag_data(_at_position: Vector2) -> Variant:
	var payload := DragPayload.new("stash", uid, def_id, false, Vector2i.ZERO)
	var ghost := ItemGhost.new()
	ghost.setup(payload, get_theme_default_font())
	set_drag_preview(ghost)
	return payload


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is DragPayload and (data as DragPayload).source == "backpack"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if data is DragPayload:
		backpack_dropped.emit(data as DragPayload)


func _draw() -> void:
	var font: Font = get_theme_default_font()
	ItemDraw.draw_item(self, font, Rect2(Vector2.ZERO, size).grow(-1.0), def_id, false, false)
	var def: Dictionary = LootCatalog.item_def(def_id)
	var detail: String = "%d×%d · 价值 %d" % [
		int(def.get("w", 0)),
		int(def.get("h", 0)),
		int(def.get("value", 0)),
	]
	draw_string(font, Vector2(size.x - 126.0, size.y * 0.5 + 5.0), detail, HORIZONTAL_ALIGNMENT_RIGHT, 118.0, 12, Color(0.75, 0.78, 0.85))
