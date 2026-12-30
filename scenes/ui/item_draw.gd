@tool
class_name ItemDraw
extends RefCounted
## 物品块的统一画法（三个网格 + 拖拽残影共用）：品质底 + 品质描边 + 图标 + 名字。
## 小格子（高 < 44px）自动改用紧凑字号/图标，保证 6×4 小网格里也清楚。

const CELL := 48


## 战利品鉴定动画的圈数：白/绿 1 圈、蓝 2 圈、紫/金/红 4 圈。
static func reveal_spin_count(tier: String) -> int:
	match tier:
		"blue":
			return 2
		"purple", "gold", "red":
			return 4
		_:
			return 1


## 搜索完成后，物品先用黑色斜线遮罩；loading 时只画中央转圈，不暴露物品图标和名称。
static func draw_reveal_placeholder(canvas: CanvasItem, rect: Rect2, loading: bool, phase: float) -> void:
	var inner := rect.grow(-1.0)
	canvas.draw_rect(inner, Color("090b0f"), true)
	# 45° 斜线（x + y = c）：保持原来的起点 phase（c 从 -高-8 起、每 12px 一条）、颜色与线宽，
	# 只把每条线按矩形四边裁剪后再画——原实现按 y 端点整条画，多格大物品的斜线会溢出物品格/面板铺到屏幕上。
	var x1: float = inner.position.x
	var y1: float = inner.position.y
	var x2: float = inner.end.x
	var y2: float = inner.end.y
	var c: float = x1 + y1 - float(int(inner.size.y) + 8)
	while c <= x2 + y2:
		var sx: float = maxf(x1, c - y2)
		var ex: float = minf(x2, c - y1)
		if sx <= ex:
			canvas.draw_line(Vector2(sx, c - sx), Vector2(ex, c - ex), Color(0.16, 0.18, 0.22, 0.9), 3.0)
		c += 12.0
	canvas.draw_rect(inner, Color(0.28, 0.32, 0.38, 0.95), false, 2.0)
	if not loading:
		return
	var center := inner.get_center()
	var radius: float = minf(inner.size.x, inner.size.y) * 0.22
	var segments := 12
	for index: int in range(segments):
		var start_angle := phase + float(index) / float(segments) * TAU
		var alpha := 0.18 + 0.82 * float(index + 1) / float(segments)
		canvas.draw_arc(center, radius, start_angle, start_angle + 0.25, 5, Color(1.0, 0.82, 0.34, alpha), 3.0, true)
	canvas.draw_circle(center, 2.5, Color(1.0, 0.9, 0.6, 0.95))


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
