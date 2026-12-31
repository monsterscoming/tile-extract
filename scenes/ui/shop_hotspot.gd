class_name ShopHotspot
extends Button
## 场景物件命中区；只在悬停或键盘聚焦时绘制标签，待办保留小光点。

var caption := ""
var key_hint := ""
var attention := false
var label_at_top := false


func _ready() -> void:
	flat = true
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func caption_is_visible() -> bool:
	return not disabled and (is_hovered() or has_focus())


func _draw() -> void:
	if disabled:
		return
	if not caption_is_visible():
		# 待办只留物件旁的小光点，不把功能标签常驻在场景上。
		if attention:
			var marker := Vector2(size.x * 0.5, 15 if label_at_top else size.y - 15)
			draw_rect(Rect2(floorf(marker.x) - 1.0, floorf(marker.y) - 1.0, 3.0, 3.0), PixelUI.ENAMEL_AMBER)
		return
	var ink := PixelUI.ENAMEL_PAPER
	var font := get_theme_font("font")
	var label_text := caption + ("  ·  " + key_hint if not key_hint.is_empty() else "")
	var width := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 24
	var tag := Rect2((size.x - width) / 2.0, 0 if label_at_top else size.y - 30, width, 30)
	draw_rect(tag, PixelUI.ENAMEL_DEEP)
	draw_line(tag.position + Vector2(0, 29), tag.end - Vector2(0, 1), ink.darkened(0.45), 1)
	draw_string(font, tag.position + Vector2(12, 21), label_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)
	if attention:
		draw_rect(Rect2(floorf(tag.position.x) - 7.0, floorf(tag.position.y) + 14.0, 3.0, 3.0), PixelUI.ENAMEL_AMBER)
	var corners := [Vector2(0, 0), Vector2(size.x, 0), size, Vector2(0, size.y)]
	for i: int in range(4):
		var p: Vector2 = corners[i]
		var sx := 1 if i == 0 or i == 3 else -1
		var sy := 1 if i < 2 else -1
		draw_line(p, p + Vector2(12 * sx, 0), ink, 2)
		draw_line(p, p + Vector2(0, 12 * sy), ink, 2)
