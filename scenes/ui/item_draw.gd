@tool
class_name ItemDraw
extends RefCounted
## 物品块的统一画法（三个网格 + 拖拽残影共用）：品质底 + 品质描边 + 图标 + 名字。
## 小格子（高 < 44px）自动改用紧凑字号/图标，保证 6×4 小网格里也清楚。

const CELL := 48


## rect 为物品外框；highlighted 时会加粗描边（拖拽残影）。
static func draw_item(canvas: CanvasItem, font: Font, rect: Rect2, def_id: String, rotated: bool, highlighted: bool, art: FieldArt = null) -> void:
	var def: Dictionary = LootCatalog.item_def(def_id)
	if def.is_empty():
		return
	var tier: String = String(def.get("tier", ""))
	var col: Color = LootCatalog.tier_color(tier)
	canvas.draw_rect(rect, Color(col.r, col.g, col.b, 0.26), true)
	canvas.draw_rect(rect, col, false, 3.0 if highlighted else 1.5)
	var icon: Texture2D = art.get(def_id) as Texture2D if art != null and def_id in art else null
	if icon == null:
		icon = ItemIcons.texture(def_id)
	if def_id.begins_with("kit_") and icon != null:
		var side := 64.0 if rect.size.x >= 64 else 32.0
		canvas.draw_texture_rect(icon, Rect2((rect.get_center() - Vector2.ONE * side * 0.5).round(), Vector2.ONE * side), false)
		return
	var compact: bool = rect.size.y < 44.0
	var icon_size: float = 18.0 if compact else 24.0
	var icon_y: float = 2.0 if compact else 4.0
	var wide: bool = rect.size.y <= 64.0 and rect.size.x >= 120.0
	var item_name: String = String(def.get("name", ""))
	if wide:
		var icon_pos := Vector2(rect.position.x + 8.0, rect.position.y + (rect.size.y - icon_size) * 0.5)
		if icon != null:
			canvas.draw_texture_rect(icon, Rect2(icon_pos, Vector2(icon_size, icon_size)), false)
		else:
			canvas.draw_rect(Rect2(icon_pos, Vector2(icon_size, icon_size)), Color(col.r, col.g, col.b, 0.5), true)
		canvas.draw_string(font, Vector2(rect.position.x + 40.0, rect.position.y + rect.size.y * 0.5 + 5.0), item_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, Color.WHITE)
		return
	var icon_pos := Vector2(rect.position.x + (rect.size.x - icon_size) * 0.5, rect.position.y + icon_y)
	if icon != null:
		canvas.draw_texture_rect(icon, Rect2(icon_pos, Vector2(icon_size, icon_size)), false)
	else:
		canvas.draw_rect(Rect2(icon_pos, Vector2(icon_size, icon_size)), Color(col.r, col.g, col.b, 0.5), true)
	var font_size: int = 11 if compact else (14 if rect.size.x >= 90.0 else 12)
	var baseline_y: float = rect.position.y + rect.size.y - (3.0 if compact else 5.0)
	canvas.draw_string(font, Vector2(rect.position.x, baseline_y), item_name, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, Color.WHITE)
	if rotated and rect.size.x >= 90.0:
		canvas.draw_string(font, Vector2(rect.position.x + 4.0, baseline_y), "R", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(0.85, 0.88, 0.95))
