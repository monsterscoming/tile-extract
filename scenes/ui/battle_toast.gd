class_name BattleToast
extends Control
## 沿右侧仪表向下排，不拦点击。只在有消息时驱动淡入淡出。
const TOP_Y := 84.0
const GAP := 5.0
const FONT_SIZE := 15
const PAD_X := 14.0
const HOLD := 1.8
const FADE_IN := 0.12
const FADE_OUT := 0.32
const MAX_VISIBLE := 3
const DEFAULT_COLOR := Color("eee4da")

var _items: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clear_messages()


func show_message(text: String, color: Color = DEFAULT_COLOR) -> void:
	var msg := text.strip_edges()
	if msg.is_empty():
		return
	for i: int in range(_items.size()):
		if _items[i].text == msg:
			_items.remove_at(i)
			break
	_items.append({"text":msg, "color":color, "t":0.0})
	if _items.size() > MAX_VISIBLE:
		_items.pop_front()
	visible = true
	set_process(true)
	queue_redraw()


func clear_messages() -> void:
	_items.clear()
	visible = false
	set_process(false)
	queue_redraw()


func active_texts() -> Array[String]:
	var out: Array[String] = []
	for it: Dictionary in _items:
		out.append(it.text)
	return out


func _process(delta: float) -> void:
	for it: Dictionary in _items:
		it.t += delta
	while not _items.is_empty() and _items[0].t >= HOLD + FADE_OUT:
		_items.pop_front()
	if _items.is_empty():
		clear_messages()
	else:
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var max_width := minf(320.0, size.x * 0.32)
	var y := TOP_Y
	for it: Dictionary in _items:
		var t: float = it.t
		var fade := clampf(t / FADE_IN, 0.0, 1.0)
		var alpha := fade * clampf((HOLD + FADE_OUT - t) / FADE_OUT, 0.0, 1.0)
		var text: String = it.text
		var w := minf(max_width, ceilf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x) + 2.0 * PAD_X)
		var inner := w - PAD_X * 2.0
		var h := ceilf(font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, inner, FONT_SIZE, 3).y) + 12.0
		var x := roundf(size.x - w - 18.0 + 8.0 * (1.0 - fade))
		var rect := Rect2(x, y, w, h)
		draw_rect(rect, Color(Color("101b26"), 0.96 * alpha))
		draw_rect(rect, Color(Color("617581"), 0.78 * alpha), false, 1.0)
		draw_rect(Rect2(rect.end.x - 4.0, y + 2, 3, h - 4), Color(Color("dc983e"), alpha))
		draw_multiline_string(font, Vector2(x + PAD_X, y + 6 + font.get_ascent(FONT_SIZE)), text, HORIZONTAL_ALIGNMENT_LEFT, inner, FONT_SIZE, 3, Color(it.color, alpha))
		y += h + GAP
