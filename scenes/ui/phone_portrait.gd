class_name PhonePortrait
extends Control
## 2077 风格通讯头像框（纯自绘）：切角卡片 + 角色专属几何轮廓/护目/头饰 + 扫描线 + 右下角代号章。
## 不依赖外部立绘素材；联系人只改 accent 与 style_kind 即可区分形象。

var accent := Color(0.36, 0.86, 0.92)
var glyph := "讯"
var style_kind := 0

var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if visible:
		_time += delta
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return
	# 切角面板底
	var bg := PackedVector2Array([
		Vector2(0, 0), Vector2(w - 14, 0), Vector2(w, 14), Vector2(w, h),
		Vector2(12, h), Vector2(0, h - 12),
	])
	draw_colored_polygon(bg, Color(0.03, 0.07, 0.10, 0.96))
	draw_polyline(bg + PackedVector2Array([bg[0]]), Color(accent.r, accent.g, accent.b, 0.55), 1.5)

	# 横向扫描细线
	var y := 4.0
	while y < h - 4.0:
		draw_line(Vector2(3, y), Vector2(w - 3, y), Color(accent.r, accent.g, accent.b, 0.05), 1.0)
		y += 5.0

	# 人物肩部与头部剪影（按联系人类型换轮廓）
	var cx := w * 0.52
	var shoulder_top := h * 0.68
	var body := PackedVector2Array([
		Vector2(w * 0.12, h - 8), Vector2(w * 0.16, shoulder_top), Vector2(cx - 16, shoulder_top - 10),
		Vector2(cx + 16, shoulder_top - 10), Vector2(w * 0.84, shoulder_top), Vector2(w - 10, h - 8),
	])
	draw_colored_polygon(body, Color(0.09, 0.16, 0.21))
	draw_polyline(PackedVector2Array([Vector2(w * 0.16, shoulder_top), Vector2(cx - 16, shoulder_top - 10)]), accent.darkened(0.25), 2.0)

	# 衣领高光条
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - 22, shoulder_top - 10), Vector2(cx - 6, h - 8), Vector2(cx - 16, h - 8), Vector2(cx - 30, shoulder_top - 6),
	]), Color(accent.r, accent.g, accent.b, 0.38))

	var head_w := 44.0
	var head_h := 52.0
	var hx := cx - head_w * 0.5
	var hy := h * 0.23
	var skin_dark := Color(0.14, 0.23, 0.29)
	match style_kind:
		0: # 老鼹鼠：兜帽 + 圆护目镜
			draw_colored_polygon(PackedVector2Array([
				Vector2(hx - 10, hy + head_h + 6), Vector2(hx - 12, hy + 4), Vector2(cx, hy - 12),
				Vector2(hx + head_w + 12, hy + 4), Vector2(hx + head_w + 10, hy + head_h + 6),
			]), Color(0.11, 0.22, 0.28))
			draw_rect(Rect2(hx + 3, hy + 8, head_w - 6, head_h - 8), skin_dark)
			draw_circle(Vector2(cx - 11, hy + 26), 8.5, Color(accent.r, accent.g, accent.b, 0.85))
			draw_circle(Vector2(cx + 11, hy + 26), 8.5, Color(accent.r, accent.g, accent.b, 0.85))
			draw_circle(Vector2(cx - 11, hy + 26), 5.0, Color(0.03, 0.08, 0.11))
			draw_circle(Vector2(cx + 11, hy + 26), 5.0, Color(0.03, 0.08, 0.11))
		1: # 灰修女：头巾 + 十字医疗徽记 + 面罩
			draw_colored_polygon(PackedVector2Array([
				Vector2(hx - 8, hy + head_h + 12), Vector2(hx - 6, hy - 4), Vector2(hx + head_w + 6, hy - 4),
				Vector2(hx + head_w + 8, hy + head_h + 12), Vector2(hx + head_w - 2, hy + 4), Vector2(hx + 2, hy + 4),
			]), Color(0.20, 0.10, 0.14))
			draw_rect(Rect2(hx + 4, hy + 4, head_w - 8, head_h - 6), skin_dark)
			draw_rect(Rect2(hx + 2, hy + 30, head_w - 4, 20), Color(0.08, 0.13, 0.17))
			draw_rect(Rect2(cx - 2, hy - 2, 4, 11), accent)
			draw_rect(Rect2(cx - 5.5, hy + 1.5, 11, 4), accent)
			draw_line(Vector2(hx + 9, hy + 17), Vector2(hx + 15, hy + 17), accent, 2.0)
			draw_line(Vector2(hx + head_w - 15, hy + 17), Vector2(hx + head_w - 9, hy + 17), accent, 2.0)
		2: # 火花·薇拉：短碎发 + 宽护目镜 + 天线
			draw_rect(Rect2(hx - 2, hy - 5, head_w + 4, 18), Color(0.26, 0.21, 0.06))
			draw_rect(Rect2(hx, hy + 2, head_w, head_h - 2), skin_dark)
			draw_rect(Rect2(hx - 4, hy + 15, head_w + 8, 13), Color(accent.r, accent.g, accent.b, 0.85))
			draw_rect(Rect2(hx - 4, hy + 19, head_w + 8, 3), Color(1, 1, 1, 0.6))
			draw_line(Vector2(hx + head_w, hy + 4), Vector2(hx + head_w + 10, hy - 16), accent, 2.0)
			draw_circle(Vector2(hx + head_w + 10, hy - 16), 2.5, accent)
		3: # 港灯陈伯：安全帽 + 络腮胡 + 对讲耳麦
			draw_rect(Rect2(hx, hy + 4, head_w, head_h - 4), skin_dark)
			draw_rect(Rect2(hx - 6, hy - 9, head_w + 12, 15), Color(0.18, 0.28, 0.20))
			draw_rect(Rect2(hx - 10, hy + 4, head_w + 20, 5), accent.darkened(0.2))
			draw_rect(Rect2(hx + 5, hy + 34, head_w - 10, 14), Color(0.09, 0.14, 0.18))
			draw_line(Vector2(hx - 6, hy + 14), Vector2(hx - 6, hy + 36), accent, 2.0)
			draw_line(Vector2(hx - 6, hy + 36), Vector2(cx - 6, hy + 38), accent, 2.0)
		4: # 白鸦：高翻领风衣 + 半脸面具 + 斜檐礼帽
			draw_colored_polygon(PackedVector2Array([
				Vector2(hx - 16, shoulder_top + 8), Vector2(hx - 6, shoulder_top - 18), Vector2(hx + 4, shoulder_top - 10),
			]), Color(0.18, 0.12, 0.28))
			draw_colored_polygon(PackedVector2Array([
				Vector2(hx + head_w + 16, shoulder_top + 8), Vector2(hx + head_w + 6, shoulder_top - 18), Vector2(hx + head_w - 4, shoulder_top - 10),
			]), Color(0.18, 0.12, 0.28))
			draw_rect(Rect2(hx + 2, hy + 2, head_w - 4, head_h - 2), skin_dark)
			draw_colored_polygon(PackedVector2Array([
				Vector2(hx - 14, hy + 2), Vector2(hx + head_w + 16, hy - 4), Vector2(hx + head_w + 12, hy - 14), Vector2(hx - 8, hy - 10),
			]), Color(0.14, 0.09, 0.22))
			draw_rect(Rect2(hx + 4, hy + 26, head_w - 8, 22), Color(0.22, 0.16, 0.30))
			draw_line(Vector2(hx + 10, hy + 16), Vector2(hx + 17, hy + 14), accent, 2.5)
			draw_line(Vector2(hx + head_w - 17, hy + 14), Vector2(hx + head_w - 10, hy + 16), accent, 2.5)
		_: # 07号调度员：制式耳机 + 银色面罩 + 肩部军衔条
			draw_rect(Rect2(hx + 2, hy + 2, head_w - 4, head_h - 2), skin_dark)
			draw_rect(Rect2(hx - 5, hy + 12, 8, 24), accent.darkened(0.3))
			draw_rect(Rect2(hx + head_w - 3, hy + 12, 8, 24), accent.darkened(0.3))
			draw_line(Vector2(hx - 3, hy + 14), Vector2(hx - 3, hy - 2), accent, 2.0)
			draw_arc(Vector2(cx, hy + 6), head_w * 0.5 + 2, PI, TAU, 20, accent, 2.0)
			draw_rect(Rect2(hx + 5, hy + 30, head_w - 10, 16), Color(0.20, 0.26, 0.32))
			draw_line(Vector2(hx + 8, hy + 17), Vector2(hx + 16, hy + 17), accent, 2.5)
			draw_line(Vector2(hx + head_w - 16, hy + 17), Vector2(hx + head_w - 8, hy + 17), accent, 2.5)

	# 移动扫描光束
	var beam_y := fposmod(_time * 58.0, h)
	draw_rect(Rect2(3, beam_y, w - 6, 5), Color(accent.r, accent.g, accent.b, 0.16))

	# 左上角信号强度条
	for i: int in range(4):
		var sh := 4.0 + i * 3.0
		draw_rect(Rect2(7.0 + i * 6.0, 22.0 - sh, 4.0, sh), accent if i < 3 or fposmod(_time * 3.0, 1.0) > 0.4 else Color(accent.r, accent.g, accent.b, 0.25))

	# 左下角代号方章
	draw_rect(Rect2(7, h - 31, 24, 24), accent)
	var font := get_theme_default_font()
	if font != null:
		draw_string(font, Vector2(7, h - 12), glyph, HORIZONTAL_ALIGNMENT_CENTER, 24, 16, Color(0.03, 0.06, 0.09))
	# 四角取景框
	var l := 10.0
	var col := Color(accent.r, accent.g, accent.b, 0.95)
	draw_line(Vector2(1, 1), Vector2(1 + l, 1), col, 2.0)
	draw_line(Vector2(1, 1), Vector2(1, 1 + l), col, 2.0)
	draw_line(Vector2(w - 1, h - 1), Vector2(w - 1 - l, h - 1), col, 2.0)
	draw_line(Vector2(w - 1, h - 1), Vector2(w - 1, h - 1 - l), col, 2.0)
