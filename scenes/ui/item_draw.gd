class_name ItemDraw
extends RefCounted
## 物品块的统一画法（背包格、拖拽残影、仓库行共用）：品质底 + 品质描边 + 图标 + 名字。

const CELL := 48


## rect 为物品外框；highlighted 时会加粗描边（拖拽残影 / 选中态）。
static func draw_item(canvas: CanvasItem, font: Font, rect: Rect2, def_id: String, rotated: bool, highlighted: bool) -> void:
	var def: Dictionary = LootCatalog.item_def(def_id)
	if def.is_empty():
		return
	var tier: String = String(def.get("tier", ""))
	var col: Color = LootCatalog.tier_color(tier)
	canvas.draw_rect(rect, Color(col.r, col.g, col.b, 0.26), true)
	canvas.draw_rect(rect, col, false, 3.0 if highlighted else 1.5)
	var icon: Texture2D = ItemIcons.texture(def_id)
	var icon_size: float = 24.0
	var wide: bool = rect.size.y <= 64.0 and rect.size.x >= 120.0
	var item_name: String = String(def.get("name", ""))
	if wide:
		var icon_pos := Vector2(rect.position.x + 8.0, rect.position.y + (rect.size.y - icon_size) * 0.5)
		if icon != null:
			canvas.draw_texture_rect(icon, Rect2(icon_pos, Vector2(icon_size, icon_size)), false)
		else:
			canvas.draw_rect(Rect2(icon_pos, Vector2(icon_size, icon_size)), Color(col.r, col.g, col.b, 0.5), true)
		canvas.draw_string(font, Vector2(rect.position.x + 40.0, rect.position.y + rect.size.y * 0.5 + 5.0), item_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, Color.WHITE)
	else:
		var icon_pos := Vector2(rect.position.x + (rect.size.x - icon_size) * 0.5, rect.position.y + 4.0)
		if icon != null:
			canvas.draw_texture_rect(icon, Rect2(icon_pos, Vector2(icon_size, icon_size)), false)
		else:
			canvas.draw_rect(Rect2(icon_pos, Vector2(icon_size, icon_size)), Color(col.r, col.g, col.b, 0.5), true)
		var font_size: int = 14 if rect.size.x >= 90.0 else 12
		canvas.draw_string(font, Vector2(rect.position.x, rect.position.y + rect.size.y - 5.0), item_name, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, Color.WHITE)
		if rotated and rect.size.x >= 90.0:
			canvas.draw_string(font, Vector2(rect.position.x + 4.0, rect.position.y + rect.size.y - 5.0), "R", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(0.85, 0.88, 0.95))


## 容器物品格（LootGridView 用）：一格 = 品质底 + 品质描边 + 图标 + 名字，不体现占格尺寸。
static func draw_slot(canvas: CanvasItem, font: Font, rect: Rect2, def_id: String) -> void:
	var def: Dictionary = LootCatalog.item_def(def_id)
	if def.is_empty():
		return
	var col: Color = LootCatalog.tier_color(String(def.get("tier", "")))
	canvas.draw_rect(rect, Color(col.r, col.g, col.b, 0.24), true)
	canvas.draw_rect(rect, col, false, 1.5)
	var icon: Texture2D = ItemIcons.texture(def_id)
	var icon_size: float = 28.0
	var icon_pos := Vector2(rect.position.x + (rect.size.x - icon_size) * 0.5, rect.position.y + 4.0)
	if icon != null:
		canvas.draw_texture_rect(icon, Rect2(icon_pos, Vector2(icon_size, icon_size)), false)
	else:
		canvas.draw_rect(Rect2(icon_pos, Vector2(icon_size, icon_size)), Color(col.r, col.g, col.b, 0.5), true)
	canvas.draw_string(font, Vector2(rect.position.x, rect.position.y + rect.size.y - 4.0), String(def.get("name", "")), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 12, Color.WHITE)
