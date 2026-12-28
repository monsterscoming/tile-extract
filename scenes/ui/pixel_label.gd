class_name PixelLabel
extends Control
## 像素数字标签（大厅/菜单用）：数字与 '/' '+' '-' 走 PixelUI 的 3×5 点阵（放大 unit 倍），
## 其他字符回退主题字体（中文仍用雅黑），可选前缀一枚像素菱形宝石（数据/信用）。
## 纯表现控件，不碰架构；只负责绘制，不做业务。

@export var unit: int = 2:
	set(value):
		unit = maxi(1, value)
		queue_redraw()
@export var pixel_text: String = "":
	set(value):
		pixel_text = value
		queue_redraw()
@export var show_diamond: bool = false:
	set(value):
		show_diamond = value
		queue_redraw()
@export var text_color: Color = PixelUI.TEXT:
	set(value):
		text_color = value
		queue_redraw()
@export var font_size: int = 14:
	set(value):
		font_size = maxi(6, value)
		queue_redraw()
@export var align_center: bool = false:
	set(value):
		align_center = value
		queue_redraw()


func _draw() -> void:
	var font: Font = get_theme_default_font()
	var cy: float = size.y * 0.5
	var baseline: float = cy + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	var x: float = 0.0
	if show_diamond:
		_draw_diamond(Vector2(8.0, cy), 5)
		x = 20.0
	if align_center:
		x += (size.x - (x + _measure(pixel_text, font))) * 0.5
	for i: int in range(pixel_text.length()):
		var ch: String = pixel_text[i]
		if PixelUI.DIGIT_GLYPHS.has(ch):
			var glyph: Array = PixelUI.DIGIT_GLYPHS[ch]
			var top: float = round(cy - float(5 * unit) * 0.5)
			for ry: int in range(glyph.size()):
				var row: String = glyph[ry]
				for rx: int in range(row.length()):
					if row[rx] == "1":
						draw_rect(Rect2(Vector2(x + rx * unit, top + ry * unit), Vector2(unit, unit)), text_color)
			x += float(4 * unit)
		else:
			draw_string(font, Vector2(x, baseline), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_color)
			x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func _measure(text: String, font: Font) -> float:
	var w: float = 0.0
	for i: int in range(text.length()):
		var ch: String = text[i]
		if PixelUI.DIGIT_GLYPHS.has(ch):
			w += float(4 * unit)
		else:
			w += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return w


## 像素菱形宝石：左上高光 / 右下暗面 / 左上角最亮高光点。
func _draw_diamond(center: Vector2, r: int) -> void:
	for dy: int in range(-r, r + 1):
		var span: int = r - absi(dy)
		for dx: int in range(-span, span + 1):
			var c: Color = PixelUI.GOLD
			if dx + dy < 0:
				c = PixelUI.GOLD_HI
			elif dx + dy > 0:
				c = PixelUI.GOLD_SH
			draw_rect(Rect2(center + Vector2(dx, dy), Vector2.ONE), c)
	draw_rect(Rect2(center + Vector2(-1, -1), Vector2.ONE), PixelUI.GOLD_SPEC)
