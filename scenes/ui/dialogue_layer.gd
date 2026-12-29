class_name DialogueLayer
extends Control
## 电影化对话层（v1.2，参考《巫师三》；布局 v1.3 修订）：上下黑边滑入把可见画面收窄成宽银幕观感，
## 对话语句是一行「说话人：正文」直接居中显示在下部黑条里（名字在左、正文在右，无大面板 / 立绘框）；
## 选项列在屏幕右下侧（黑条上沿之上，右对齐、无边框卡片，像《巫师三》那样叠在画面上）。
## 纯视图：只负责显示与输入导航，不写任何游戏状态；选项确认经信号 option_chosen 交给 battle.gd。
signal option_chosen(option_id: String)

## 黑边高度占画面高度的比例（1280×720 下 = 72px）。
const BAR_RATIO := 0.10
const TWEEN_IN := 0.22
const TWEEN_OUT := 0.16
## 打字机速度：每字秒数。
const TYPE_SPEED := 0.02
## 黑边滑入期间锁输入时长（秒）。
const LOCK_TIME := 0.15
## 选项颜色语义：金色 = 可交付 / 未读过的分支，灰色 = 已读分支，白色 = 普通动作。
const TONE_NEW := Color(1.0, 0.86, 0.45)
const TONE_READ := Color(0.55, 0.57, 0.60)
const TONE_NORMAL := Color(0.92, 0.92, 0.88)
const MARK_NEW := "◆"
const MARK_READ := "◇"
const MARK_NORMAL := "·"
const HIGHLIGHT_MODULATE := Color(1.0, 1.0, 1.0, 1.0)
const IDLE_MODULATE := Color(1.0, 1.0, 1.0, 0.58)
const BAR_COLOR := Color(0.043, 0.051, 0.063, 1.0)

@onready var top_bar: ColorRect = %DlgTopBar
@onready var bottom_bar: ColorRect = %DlgBottomBar
@onready var content: Control = %DlgContent
@onready var line_box: HBoxContainer = %DlgLine
@onready var speaker_label: Label = %DlgSpeaker
@onready var text_label: Label = %DlgText
@onready var options_box: VBoxContainer = %DlgOptions
@onready var hint_label: Label = %DlgHint

var _signature := ""
var _options: Array[Dictionary] = []
var _buttons: Array[Button] = []
var _highlight := 0
var _typing := false
var _type_left := 0.0
var _lock_left := 0.0
var _tween: Tween = null
var _hide_on_finish := false


func _ready() -> void:
	visible = false
	top_bar.color = BAR_COLOR
	bottom_bar.color = BAR_COLOR
	top_bar.offset_bottom = 0.0
	bottom_bar.offset_top = 0.0
	content.modulate.a = 0.0
	resized.connect(_layout)
	_layout()
	set_process(true)


## 选项列贴在屏幕右下侧、底部黑条上沿之上（右对齐、向上向左自动撑开）。
func _layout() -> void:
	if options_box == null:
		return
	var bottom_y: float = -(_bar_height() + 22.0)
	options_box.offset_left = -56.0
	options_box.offset_right = -56.0
	options_box.offset_top = bottom_y
	options_box.offset_bottom = bottom_y


func _process(delta: float) -> void:
	if not visible:
		return
	if _lock_left > 0.0:
		_lock_left = maxf(0.0, _lock_left - delta)
	if _typing:
		_type_left -= delta
		var total: int = text_label.text.length()
		if total <= 0 or _type_left <= 0.0:
			_finish_typing()
		else:
			var shown: int = total - int(ceil(_type_left / TYPE_SPEED))
			text_label.visible_characters = clampi(shown, 0, total)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _typing:
			_finish_typing()
			accept_event()


## 显示一个对话节点；签名（dialog:node）相同则什么都不做（刷新不重播打字机）。
func present(signature: String, speaker: String, glyph: String, text: String, options: Array) -> void:
	if not is_inside_tree():
		return
	if visible and signature == _signature:
		return
	var was_visible: bool = visible
	_hide_on_finish = false
	_signature = signature
	speaker_label.text = speaker
	text_label.text = text
	text_label.visible_characters = 0
	_type_left = float(text.length()) * TYPE_SPEED
	_typing = not text.is_empty()
	_set_options(options)
	if not was_visible:
		_layout()
		_play_bars(true)
		_lock_left = LOCK_TIME


## 收起对话层（黑边滑出 + 面板淡出，动画结束隐藏）。
func dismiss() -> void:
	if not visible:
		return
	_signature = ""
	_typing = false
	_options.clear()
	_clear_buttons()
	_hide_on_finish = true
	_play_bars(false)


func signature() -> String:
	return _signature


func is_locked() -> bool:
	return _lock_left > 0.0


func is_typing() -> bool:
	return _typing


func option_count() -> int:
	return _options.size()


func option_ids() -> Array[String]:
	var out: Array[String] = []
	for opt: Dictionary in _options:
		out.append(String(opt.get("id", "")))
	return out


func option_text(index: int) -> String:
	if index < 0 or index >= _buttons.size():
		return ""
	return _buttons[index].text


func highlight_index() -> int:
	return _highlight


## 键盘导航（battle.gd 在对话打开且未锁输入时调用）：↑↓/WS 移动，Enter/空格确认，数字直选。
## 返回是否消费了该按键（Esc 由 battle.gd 处理：发 CloseDialogueCommand）。
func handle_key(code: int) -> bool:
	if not visible:
		return false
	match code:
		KEY_UP, KEY_W:
			_move_highlight(-1)
			return true
		KEY_DOWN, KEY_S:
			_move_highlight(1)
			return true
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if _typing:
				_finish_typing()
			elif _highlight >= 0 and _highlight < _options.size():
				_choose(String(_options[_highlight].get("id", "")))
			return true
	if code >= KEY_1 and code <= KEY_9:
		var idx: int = code - KEY_1
		if idx < _options.size():
			_choose(String(_options[idx].get("id", "")))
		return true
	return false


## 鼠标点击选项（测试也用它模拟点击）。
func click_option(index: int) -> void:
	if index < 0 or index >= _options.size():
		return
	_choose(String(_options[index].get("id", "")))


func _choose(option_id: String) -> void:
	if option_id.is_empty():
		return
	option_chosen.emit(option_id)


func _move_highlight(delta_index: int) -> void:
	if _options.is_empty():
		return
	_highlight = posmod(_highlight + delta_index, _options.size())
	_refresh_highlight()


func _refresh_highlight() -> void:
	for i: int in range(_buttons.size()):
		_buttons[i].modulate = HIGHLIGHT_MODULATE if i == _highlight else IDLE_MODULATE


func _finish_typing() -> void:
	_typing = false
	_type_left = 0.0
	text_label.visible_characters = -1


func _clear_buttons() -> void:
	for b: Button in _buttons:
		if is_instance_valid(b):
			b.queue_free()
	_buttons.clear()


func _set_options(options: Array) -> void:
	_clear_buttons()
	_options.clear()
	_highlight = 0
	for raw: Variant in options:
		if not (raw is Dictionary):
			continue
		var opt: Dictionary = raw
		var tone: String = String(opt.get("tone", "normal"))
		var col: Color = TONE_NORMAL
		var mark: String = MARK_NORMAL
		if tone == "new":
			col = TONE_NEW
			mark = MARK_NEW
		elif tone == "read":
			col = TONE_READ
			mark = MARK_READ
		var opt_id: String = String(opt.get("id", ""))
		var btn := Button.new()
		btn.text = "%s  %s" % [mark, String(opt.get("text", ""))]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.add_theme_font_size_override("font_size", 18)
		btn.add_theme_color_override("font_color", col)
		btn.add_theme_color_override("font_hover_color", col.lightened(0.18))
		btn.add_theme_color_override("font_pressed_color", col.lightened(0.18))
		btn.add_theme_color_override("font_focus_color", col)
		btn.add_theme_stylebox_override("normal", _option_style(Color(0.03, 0.035, 0.045, 0.58), 0))
		btn.add_theme_stylebox_override("hover", _option_style(Color(col.r, col.g, col.b, 0.16), 3))
		btn.add_theme_stylebox_override("pressed", _option_style(Color(col.r, col.g, col.b, 0.24), 3))
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("disabled", _option_style(Color(0, 0, 0, 0), 0))
		btn.pressed.connect(_on_button_pressed.bind(opt_id))
		btn.mouse_entered.connect(_on_button_hover.bind(_options.size()))
		options_box.add_child(btn)
		_buttons.append(btn)
		_options.append({"id": opt_id, "text": String(opt.get("text", "")), "tone": tone, "action": String(opt.get("action", ""))})
	_refresh_highlight()


func _option_style(bg: Color, bar_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = Color(TONE_NEW.r, TONE_NEW.g, TONE_NEW.b, 0.85)
	style.border_width_left = bar_width
	style.content_margin_left = 14.0
	style.content_margin_right = 16.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


func _on_button_pressed(option_id: String) -> void:
	_choose(option_id)


func _on_button_hover(index: int) -> void:
	# 鼠标移到某个选项上时同步键盘高亮
	if index >= 0 and index < _options.size():
		_highlight = index
		_refresh_highlight()


func _bar_height() -> float:
	var h: float = size.y
	if h <= 0.0:
		var rect: Rect2 = get_viewport_rect()
		h = rect.size.y
	if h <= 0.0:
		h = 720.0
	return round(h * BAR_RATIO)


func _play_bars(open: bool) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	if open:
		visible = true
	else:
		_hide_on_finish = true
	var target_h: float = _bar_height() if open else 0.0
	var target_alpha: float = 1.0 if open else 0.0
	_tween.tween_property(top_bar, "offset_bottom", target_h, TWEEN_IN if open else TWEEN_OUT)
	_tween.tween_property(bottom_bar, "offset_top", -target_h, TWEEN_IN if open else TWEEN_OUT)
	_tween.tween_property(content, "modulate:a", target_alpha, TWEEN_IN if open else TWEEN_OUT)
	if not open:
		_tween.finished.connect(_on_close_finished)


func _on_close_finished() -> void:
	if _hide_on_finish:
		_hide_on_finish = false
		visible = false
		top_bar.offset_bottom = 0.0
		bottom_bar.offset_top = 0.0
		content.modulate.a = 0.0
