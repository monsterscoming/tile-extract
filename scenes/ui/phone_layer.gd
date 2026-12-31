class_name PhoneLayer
extends Control
## 云岭 1993 话务台左侧通讯界面（纯视图，不写任何 Model）：
## - 整块面板从屏幕左外侧滑入（PANEL_W 宽、切角黑铁蓝灰、琥珀信号灯 + 雨光遥测 + 动态声纹波形）；
## - ringing：左侧响铃卡（接听 / 暂时忽略，来电台词文字展开），局内不挡移动；
## - active：话务文字信道（头像扫描 + 联系频段 + 信任条 + 历史对话流 + 最新一句打字机展开）+ 分支选项；
## - directory：通讯录（回拨未接/未办结通讯、兑现承诺）；
## 只通过信号 answer_requested / option_chosen / contact_chosen / close_requested 把意图抛给场景。

signal answer_requested
signal option_chosen(option_id: String)
signal contact_chosen(contact_id: String)
signal close_requested

const PANEL_W := 476.0
const SLIDE_X := 18.0
const TWEEN_IN := 0.26
const TWEEN_OUT := 0.19
const LOCK_TIME := 0.12
## 打字机速度（字/秒），约 0.018 秒/字。
const TYPE_CHARS_PER_SEC := 56.0

## 云岭搪瓷话务台配色：琥珀信号灯 + 雨光信息色 + 黑铁蓝灰底（沿用左滑切角构图）
const YELLOW := PixelUI.ENAMEL_AMBER
const CYAN := PixelUI.ENAMEL_RAIN
const BG_DARK := Color(0.031, 0.059, 0.090, 0.95)  # PixelUI.DIM @ 95%，常量表达式不能用函数调用
const TEXT_MAIN := PixelUI.TEXT

const TONE_COLORS := {
	PhoneCatalog.TONE_SUPPLY: PixelUI.ENAMEL_AMBER,
	PhoneCatalog.TONE_WORDS: PixelUI.ENAMEL_RAIN,
	PhoneCatalog.TONE_RELAY: PixelUI.ENAMEL_DAWN,
	PhoneCatalog.TONE_PAY: PixelUI.ENAMEL_PAPER,
	PhoneCatalog.TONE_DANGER: PixelUI.ENAMEL_SEAL,
	PhoneCatalog.TONE_NORMAL: PixelUI.TEXT,
}

@onready var slide_panel: Control = %PhoneSlide
@onready var avatar: PhonePortrait = %PhoneAvatar
@onready var header_tag: Label = %PhoneHeaderTag
@onready var status_label: Label = %PhoneStatus
@onready var turn_badge: Label = %PhoneTurnBadge
@onready var name_label: Label = %PhoneName
@onready var role_label: Label = %PhoneRole
@onready var freq_label: Label = %PhoneFreq
@onready var trust_label: Label = %PhoneTrust
@onready var trust_bar: ProgressBar = %PhoneTrustBar
@onready var badges_label: Label = %PhoneBadges
@onready var wave_anchor: Control = %PhoneWaveAnchor
@onready var log_box: Panel = %PhoneLogBox
@onready var log_scroll: ScrollContainer = %PhoneLogScroll
@onready var log_text: RichTextLabel = %PhoneLogText
@onready var options_scroll: ScrollContainer = %PhoneOptionsScroll
@onready var options_box: VBoxContainer = %PhoneOptions
@onready var hint_label: Label = %PhoneHint
@onready var close_btn: Button = %PhoneCloseBtn

var _mode := "active"
var _signature := ""
var _options: Array[Dictionary] = []
var _buttons: Array[Button] = []
var _button_colors: Array[Color] = []
var _highlight := 0
var _typing := false
var _type_progress := 0.0
var _type_total := 0
var _type_speed: float = TYPE_CHARS_PER_SEC
var _base_chars := 0
var _lock_left := 0.0
var _time := 0.0
var _call_elapsed := 0.0
var _accent := CYAN
var _contact_name := ""
var _origin_label := "驻地内网"
var _turn_text := ""
var _tween: Tween = null
var _hide_on_finish := false
var _notice_text := ""
var _log_auto_follow := true
var _log_scroll_guard := false
var _log_follow_pending := false


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_styles()
	resized.connect(_layout)
	_layout()
	set_process(true)
	set_process_input(true)
	# 日志文本和外框都会吃掉一部分鼠标事件；滚轮最终由 _input 统一处理，
	# 保证鼠标停在文字、空白边缘或 ScrollContainer 上都能滚动。
	log_box.gui_input.connect(_on_log_gui_input)
	log_text.gui_input.connect(_on_log_gui_input)
	log_text.mouse_filter = Control.MOUSE_FILTER_STOP


func _apply_styles() -> void:
	header_tag.add_theme_font_size_override("font_size", 12)
	header_tag.add_theme_color_override("font_color", CYAN)
	status_label.add_theme_font_size_override("font_size", 14)
	status_label.add_theme_color_override("font_color", YELLOW)
	turn_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	turn_badge.add_theme_font_size_override("font_size", 13)
	turn_badge.add_theme_color_override("font_color", YELLOW)
	name_label.add_theme_font_size_override("font_size", 24)
	name_label.add_theme_color_override("font_color", TEXT_MAIN)
	role_label.add_theme_font_size_override("font_size", 13)
	role_label.add_theme_color_override("font_color", CYAN)
	freq_label.add_theme_font_size_override("font_size", 12)
	freq_label.add_theme_color_override("font_color", PixelUI.TEXT_SUB)
	trust_label.add_theme_font_size_override("font_size", 12)
	trust_label.add_theme_color_override("font_color", YELLOW)
	badges_label.add_theme_font_size_override("font_size", 12)
	badges_label.add_theme_color_override("font_color", PixelUI.ENAMEL_RAIN)
	hint_label.add_theme_font_size_override("font_size", 12)
	hint_label.add_theme_color_override("font_color", PixelUI.TEXT_MUTE)

	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = PixelUI.with_alpha(PixelUI.ENAMEL_DEEP, 0.95)
	bar_bg.content_margin_top = 1.0
	bar_bg.content_margin_bottom = 1.0
	trust_bar.add_theme_stylebox_override("background", bar_bg)
	_update_trust_bar_style()

	var log_style := StyleBoxFlat.new()
	log_style.bg_color = PixelUI.with_alpha(PixelUI.DIM, 0.88)
	log_style.border_color = PixelUI.with_alpha(PixelUI.ENAMEL_EDGE, 0.60)
	log_style.border_width_left = 2
	log_style.border_width_top = 1
	log_style.border_width_right = 1
	log_style.border_width_bottom = 1
	log_box.add_theme_stylebox_override("panel", log_style)
	log_text.add_theme_color_override("default_color", TEXT_MAIN)
	log_text.add_theme_font_size_override("normal_font_size", 15)
	log_text.add_theme_font_size_override("bold_font_size", 15)
	log_text.add_theme_font_size_override("italics_font_size", 14)

	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.add_theme_color_override("font_color", PixelUI.ENAMEL_SEAL)
	close_btn.add_theme_stylebox_override("normal", _flat_box(PixelUI.with_alpha(PixelUI.ENAMEL_DEEP, 0.85), PixelUI.with_alpha(PixelUI.ENAMEL_SEAL, 0.6), 1, 8.0, 5.0))
	close_btn.add_theme_stylebox_override("hover", _flat_box(PixelUI.with_alpha(PixelUI.ENAMEL_RUST, 0.92), PixelUI.ENAMEL_SEAL, 1, 8.0, 5.0))
	close_btn.add_theme_stylebox_override("pressed", _flat_box(PixelUI.ENAMEL_RUST, PixelUI.ENAMEL_PAPER, 1, 8.0, 5.0))
	close_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	log_scroll.gui_input.connect(_on_log_gui_input)
	var scroll_bar := _log_scroll_bar()
	if scroll_bar != null:
		# 保证滚动条本身不会被父级面板吞掉，鼠标拖拽滑块也能生效。
		scroll_bar.mouse_filter = Control.MOUSE_FILTER_STOP
		scroll_bar.value_changed.connect(_on_log_scroll_changed)
		scroll_bar.scrolling.connect(_on_log_scroll_started)
	# 选项区的按钮是 MOUSE_FILTER_STOP，会吞掉滚轮事件；选项区同样由 _input 统一接管滚轮。
	options_scroll.gui_input.connect(_on_options_gui_input)
	options_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	var options_bar := _options_scroll_bar()
	if options_bar != null:
		options_bar.mouse_filter = Control.MOUSE_FILTER_STOP


func _update_trust_bar_style() -> void:
	var fill := StyleBoxFlat.new()
	fill.bg_color = _accent if _accent != Color() else CYAN
	trust_bar.add_theme_stylebox_override("fill", fill)


func _layout() -> void:
	if slide_panel == null:
		return
	var sx := slide_panel.offset_left
	slide_panel.offset_top = 20.0
	slide_panel.offset_bottom = -20.0
	slide_panel.offset_left = sx
	slide_panel.offset_right = sx + PANEL_W

	header_tag.position = Vector2(22, 16)
	header_tag.size = Vector2(346, 20)
	status_label.position = Vector2(22, 40)
	status_label.size = Vector2(290, 24)
	turn_badge.position = Vector2(316, 40)
	turn_badge.size = Vector2(136, 24)
	close_btn.anchor_left = 0.0
	close_btn.anchor_right = 0.0
	close_btn.anchor_top = 1.0
	close_btn.anchor_bottom = 1.0
	close_btn.offset_left = 354.0
	close_btn.offset_right = 454.0
	close_btn.offset_top = -44.0
	close_btn.offset_bottom = -14.0

	avatar.position = Vector2(22, 78)
	avatar.size = Vector2(128, 136)
	name_label.position = Vector2(164, 78)
	name_label.size = Vector2(290, 34)
	role_label.position = Vector2(164, 113)
	role_label.size = Vector2(290, 22)
	freq_label.position = Vector2(164, 135)
	freq_label.size = Vector2(290, 20)
	trust_label.position = Vector2(164, 158)
	trust_label.size = Vector2(290, 20)
	trust_bar.position = Vector2(164, 180)
	trust_bar.size = Vector2(280, 7)
	badges_label.position = Vector2(164, 192)
	badges_label.size = Vector2(290, 22)

	wave_anchor.position = Vector2(22, 224)
	wave_anchor.size = Vector2(432, 30)

	# 选项区贴底，日志区占据上方所有剩余高度（展开文字显示）
	var slide_h := maxf(520.0, slide_panel.size.y)
	var opt_h := _desired_options_height()
	var opt_top := slide_h - 48.0 - opt_h
	options_scroll.clip_contents = true
	options_scroll.anchor_top = 1.0
	options_scroll.anchor_bottom = 1.0
	options_scroll.offset_left = 22.0
	options_scroll.offset_right = 454.0
	options_scroll.offset_top = -48.0 - opt_h
	options_scroll.offset_bottom = -48.0
	log_box.position = Vector2(22, 258)
	log_box.size = Vector2(432, maxf(120.0, opt_top - 10.0 - 258.0))
	_queue_log_follow()

	hint_label.anchor_top = 1.0
	hint_label.anchor_bottom = 1.0
	hint_label.offset_left = 22.0
	hint_label.offset_right = 330.0
	hint_label.offset_top = -40.0
	hint_label.offset_bottom = -14.0


func _desired_options_height() -> float:
	var sep := 6.0
	var total := 0.0
	for i: int in range(_buttons.size()):
		var b := _buttons[i]
		if is_instance_valid(b):
			total += maxf(44.0, b.get_combined_minimum_size().y) + sep
	if total <= 0.0:
		return 104.0
	return clampf(total, 96.0, 214.0)


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if _mode == "active":
		_call_elapsed += delta
		_update_status_clock()
	if _lock_left > 0.0:
		_lock_left = maxf(0.0, _lock_left - delta)
	if _typing:
		_type_progress += delta * _type_speed
		if _type_progress >= float(_type_total) or _type_total <= 0:
			_finish_typing()
		else:
			_log_scroll_guard = true
			log_text.visible_characters = clampi(_base_chars + int(_type_progress), 0, _base_chars + _type_total)
			_log_scroll_guard = false
			_queue_log_follow()
	queue_redraw()


func _update_status_clock() -> void:
	if _mode != "active":
		return
	var secs := int(_call_elapsed)
	status_label.text = "通话中  %02d:%02d" % [secs / 60, secs % 60]


func _draw() -> void:
	if not visible or slide_panel == null:
		return
	var r := slide_panel.get_rect()
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	# 2077 切角主体面板
	var body := PackedVector2Array([
		Vector2(x, y), Vector2(x + w - 26, y), Vector2(x + w, y + 26),
		Vector2(x + w, y + h - 24), Vector2(x + w - 24, y + h), Vector2(x + 12, y + h), Vector2(x, y + h - 12),
	])
	draw_colored_polygon(body, BG_DARK)
	# 轻微扫描线
	var sy := y + 8.0
	while sy < y + h - 8.0:
		draw_line(Vector2(x + 4, sy), Vector2(x + w - 4, sy), Color(CYAN.r, CYAN.g, CYAN.b, 0.024), 1.0)
		sy += 7.0
	# 顶部荧光黄识别块与青色副块
	draw_colored_polygon(PackedVector2Array([
		Vector2(x + 22, y), Vector2(x + 120, y), Vector2(x + 112, y + 5), Vector2(x + 22, y + 5),
	]), YELLOW)
	draw_rect(Rect2(x + 128, y, 34, 5), CYAN)
	# 右边双层描边（黄 + 错位青）
	draw_polyline(PackedVector2Array([Vector2(x + w - 26, y), Vector2(x + w, y + 26), Vector2(x + w, y + h - 24), Vector2(x + w - 24, y + h)]), YELLOW, 2.0)
	draw_line(Vector2(x + w + 3, y + 30), Vector2(x + w + 3, y + h - 30), Color(CYAN.r, CYAN.g, CYAN.b, 0.55), 2.0)
	draw_line(Vector2(x, y + 16), Vector2(x, y + h - 16), CYAN, 3.0)
	# 顶部信息分隔细线
	draw_line(Vector2(x + 22, y + 68), Vector2(x + w - 22, y + 68), Color(CYAN.r, CYAN.g, CYAN.b, 0.30), 1.0)
	# 动态声纹波形
	var wr := Rect2(Vector2(x, y) + wave_anchor.position, wave_anchor.size)
	var bars := 44
	var bw := wr.size.x / float(bars)
	for i: int in range(bars):
		var pulse := 0.5 + 0.5 * sin(_time * (13.0 if _typing else 4.0) + float(i) * 0.72)
		var pulse2 := 0.5 + 0.5 * sin(_time * 6.3 - float(i) * 0.31)
		var amp := (0.28 + 0.72 * pulse * pulse2) if _typing else (0.16 + 0.24 * pulse)
		if _mode == "ringing":
			amp = 0.25 + 0.7 * absf(sin(_time * 9.0 + float(i % 7)))
		var bh := maxf(2.0, wr.size.y * amp)
		var col := YELLOW if i % 6 == 0 else _accent
		col.a = 0.55 + 0.4 * amp
		draw_rect(Rect2(wr.position.x + i * bw, wr.position.y + (wr.size.y - bh) * 0.5, bw - 2.0, bh), col)
	# 日志框左上角黄标
	var lr := log_box.get_rect()
	var lx := x + lr.position.x
	var ly := y + lr.position.y
	draw_colored_polygon(PackedVector2Array([
		Vector2(lx, ly), Vector2(lx + 34, ly), Vector2(lx, ly + 12),
	]), YELLOW)


# ---------------------------------------------------------------- 对外呈现接口

func present_ring(signature: String, contact: Dictionary, teaser: String, trust: int, origin_label: String, turn_info: String) -> void:
	if not is_inside_tree():
		return
	if visible and _mode == "ringing" and signature == _signature:
		turn_badge.text = turn_info
		_turn_text = turn_info
		return
	var was_visible := visible and not _hide_on_finish
	_mode = "ringing"
	_hide_on_finish = false
	_signature = signature
	_origin_label = origin_label
	_turn_text = turn_info
	turn_badge.text = turn_info
	_contact_name = String(contact.get("name", "未知来电"))
	_accent = contact.get("color", CYAN) as Color
	_update_trust_bar_style()
	header_tag.text = "外线振铃 · 电话线接进来"
	status_label.text = "● 电话铃响 · 等你接起"
	turn_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_label.text = _contact_name
	name_label.add_theme_color_override("font_color", _accent.lightened(0.18))
	role_label.text = String(contact.get("role", ""))
	freq_label.text = String(contact.get("freq", ""))
	trust_label.text = "交情  %d / 100" % trust
	trust_bar.value = trust
	badges_label.text = "%s" % origin_label
	avatar.accent = _accent
	avatar.glyph = String(contact.get("glyph", "讯"))
	avatar.style_kind = _portrait_style_for(contact)
	avatar.queue_redraw()
	close_btn.text = "不接 ✕"
	hint_label.text = "F 接听"
	_set_log_single(_contact_name, teaser, true, 78.0)
	_set_options([
		{"id": "__answer", "tag": "接听", "text": "拿起听筒，听对方把话说完", "tone": PhoneCatalog.TONE_SUPPLY, "disabled": false},
		{"id": "__ignore", "tag": "", "text": "暂时忽略（稍后在通讯录回拨）", "tone": PhoneCatalog.TONE_NORMAL, "disabled": false},
	])
	if not was_visible:
		_play_slide(true)
		_lock_left = LOCK_TIME
	_play_ring_sfx()


func present_call(signature: String, contact: Dictionary, transcript: Array, options: Array, trust: int, origin_label: String, turn_info: String) -> void:
	if not is_inside_tree():
		return
	if visible and _mode == "active" and signature == _signature and not _hide_on_finish:
		turn_badge.text = turn_info
		return
	var was_open := visible and _mode == "active" and not _hide_on_finish
	_mode = "active"
	_hide_on_finish = false
	_signature = signature
	_origin_label = origin_label
	_turn_text = turn_info
	turn_badge.text = turn_info
	_contact_name = String(contact.get("name", "联系人"))
	_accent = contact.get("color", CYAN) as Color
	_update_trust_bar_style()
	header_tag.text = "话筒已接通"
	name_label.text = _contact_name
	name_label.add_theme_color_override("font_color", _accent.lightened(0.18))
	role_label.text = String(contact.get("role", ""))
	freq_label.text = String(contact.get("freq", ""))
	trust_label.text = "交情  %d / 100" % trust
	trust_bar.value = trust
	badges_label.text = "%s" % origin_label
	avatar.accent = _accent
	avatar.glyph = String(contact.get("glyph", "讯"))
	avatar.style_kind = _portrait_style_for(contact)
	avatar.queue_redraw()
	close_btn.text = "挂机 ✕"
	hint_label.text = "F 确认 · Space 展开"
	_set_log_transcript(transcript, String(contact.get("name", "联系人")))
	_set_options(options)
	if not was_open:
		_call_elapsed = 0.0
		_play_slide(true)
		_lock_left = LOCK_TIME
		_update_status_clock()
	else:
		_play_blip_sfx()


func present_directory(rows: Array, summary_text: String, origin_label: String, turn_info: String, notice: String = "") -> void:
	if not is_inside_tree():
		return
	_mode = "directory"
	_hide_on_finish = false
	_origin_label = origin_label
	_turn_text = turn_info
	turn_badge.text = turn_info
	_signature = "directory:%d" % rows.size()
	_accent = YELLOW
	_update_trust_bar_style()
	header_tag.text = "翻电话簿 · 常用号码与欠下的人情"
	status_label.text = "翻电话本 · 找人回话"
	name_label.text = "常用电话号码本"
	name_label.add_theme_color_override("font_color", YELLOW)
	role_label.text = "挑一位熟人回拨：补接未接的、兑现承诺、找马站长问活"
	freq_label.text = "家属院座机 · 长途走邮电支局总机"
	trust_label.text = summary_text
	trust_bar.value = 100.0
	badges_label.text = "%s   ·   电话本" % origin_label
	avatar.accent = CYAN
	avatar.glyph = "簿"
	avatar.style_kind = 5
	avatar.queue_redraw()
	close_btn.text = "合上 ✕"
	hint_label.text = "F 拨号"
	var body := summary_text
	if not notice.is_empty():
		body += "\n\n[color=#f5cc44]%s[/color]" % _esc_bb(notice)
	else:
		body += "\n\n[color=#8fbec8]· 标着「承诺」「回拨」的熟人那儿，还有等你回的话。\n· 想找马站长接新活，点「马站长」随时问。[/color]"
	_log_auto_follow = true
	_log_scroll_guard = true
	log_text.text = body
	_typing = false
	log_text.visible_characters = -1
	_log_scroll_guard = false
	_queue_log_follow()
	var opts: Array = []
	for r: Variant in rows:
		if r is Dictionary:
			opts.append(r)
	opts.append({"id": "__close", "text": "收起终端（返回）", "tag": "", "tone": PhoneCatalog.TONE_NORMAL, "disabled": false})
	_set_options(opts)
	if not visible:
		_play_slide(true)
		_lock_left = LOCK_TIME


func dismiss() -> void:
	if not visible:
		return
	_signature = ""
	_typing = false
	_options.clear()
	_clear_buttons()
	_hide_on_finish = true
	_play_slide(false)


func mode() -> String:
	return _mode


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


func slide_panel_position_x() -> float:
	return slide_panel.position.x if slide_panel != null else 0.0


# ---------------------------------------------------------------- 输入与选项交互

func handle_key(code: int) -> bool:
	if not visible:
		return false
	if _lock_left > 0.0 and _mode != "ringing" and code != KEY_ESCAPE:
		return true
	if _mode == "ringing":
		match code:
			KEY_F:
				answer_requested.emit()
				return true
			KEY_ESCAPE:
				close_requested.emit()
				return true
			KEY_1:
				answer_requested.emit()
				return true
			KEY_2:
				close_requested.emit()
				return true
		return false

	if code == KEY_ESCAPE:
		close_requested.emit()
		return true
	match code:
		KEY_UP, KEY_W:
			_move_highlight(-1)
			return true
		KEY_DOWN, KEY_S:
			_move_highlight(1)
			return true
		KEY_F:
			_choose_highlight()
			return true
		KEY_SPACE:
			# Space 只负责把文字信道展开完整，永远不确认分支（防误触）。
			if _typing:
				_finish_typing()
			return true
	if code >= KEY_1 and code <= KEY_9:
		var idx: int = code - KEY_1
		if _typing:
			_finish_typing()
		elif idx >= 0 and idx < _options.size():
			_choose_index(idx)
		return true
	return false


## 鼠标点击选项：直接确认点击的分支。
func click_option(index: int) -> void:
	_choose_index(index)


func _choose_index(index: int) -> void:
	if index < 0 or index >= _options.size():
		return
	var opt: Dictionary = _options[index]
	if bool(opt.get("disabled", false)):
		return
	_choose(String(opt.get("id", "")))


func _choose_highlight() -> void:
	if _highlight >= 0 and _highlight < _options.size():
		_choose_index(_highlight)


func _choose(option_id: String) -> void:
	if option_id == "__answer":
		answer_requested.emit()
	elif option_id == "__ignore":
		close_requested.emit()
	elif option_id == "__close":
		close_requested.emit()
	elif option_id.begins_with("contact:"):
		contact_chosen.emit(option_id.substr(8))
	elif not option_id.is_empty():
		option_chosen.emit(option_id)


func _move_highlight(step: int) -> void:
	if _options.is_empty():
		return
	if _highlight < 0 or _highlight >= _options.size():
		_highlight = 0
	var guard := 0
	var idx := _highlight
	while guard < _options.size():
		idx = posmod(idx + step, _options.size())
		guard += 1
		if not bool(_options[idx].get("disabled", false)):
			_highlight = idx
			_refresh_highlight()
			_ensure_option_visible(idx)
			return


func _ensure_option_visible(index: int) -> void:
	if options_scroll == null or not is_instance_valid(options_scroll):
		return
	if index < 0 or index >= _buttons.size():
		return
	var btn := _buttons[index]
	if not is_instance_valid(btn):
		return
	var bar := _options_scroll_bar()
	if bar == null or bar.max_value <= bar.page:
		return
	var view_rect := options_scroll.get_global_rect()
	var btn_rect := btn.get_global_rect()
	var delta := 0.0
	if btn_rect.position.y < view_rect.position.y:
		delta = btn_rect.position.y - view_rect.position.y
	elif btn_rect.end.y > view_rect.end.y:
		delta = btn_rect.end.y - view_rect.end.y
	if absf(delta) > 0.5:
		_set_options_scroll_value(bar.value + delta)


func _on_log_gui_input(event: InputEvent) -> void:
	if not _handle_log_wheel(event):
		return
	accept_event()


func _on_options_gui_input(event: InputEvent) -> void:
	if _handle_options_wheel(event):
		accept_event()


func _handle_options_wheel(event: InputEvent) -> bool:
	if not (event is InputEventMouseButton):
		return false
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		return false
	if mb.button_index != MOUSE_BUTTON_WHEEL_UP and mb.button_index != MOUSE_BUTTON_WHEEL_DOWN:
		return false
	var bar := _options_scroll_bar()
	if bar == null or bar.max_value <= bar.page:
		return false
	var step := 48.0
	var target := bar.value - step if mb.button_index == MOUSE_BUTTON_WHEEL_UP else bar.value + step
	_set_options_scroll_value(target)
	return true


func _set_options_scroll_value(value: float) -> void:
	var bar := _options_scroll_bar()
	if bar == null:
		return
	var bottom := maxf(bar.min_value, bar.max_value - bar.page)
	var target := clampf(value, bar.min_value, bottom)
	bar.value = target
	options_scroll.scroll_vertical = roundi(target)


func _options_scroll_bar() -> VScrollBar:
	if options_scroll == null or not is_instance_valid(options_scroll):
		return null
	return options_scroll.get_v_scroll_bar()


func _input(event: InputEvent) -> void:
	if not visible or log_box == null or not is_instance_valid(log_box):
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or (mb.button_index != MOUSE_BUTTON_WHEEL_UP and mb.button_index != MOUSE_BUTTON_WHEEL_DOWN):
		return
	# _input 收到的 position 是视口坐标，比再次读取鼠标位置可靠；
	# 没有坐标的合成事件才回退到当前鼠标位置。
	var pointer := mb.position
	if pointer == Vector2.ZERO:
		pointer = get_viewport().get_mouse_position()
	# 滚轮先给通话记录区，再给选项区（两块区域不重叠）；子控件吞掉滚轮时仍由这里兜底。
	if log_box.get_global_rect().has_point(pointer):
		if _handle_log_wheel(event):
			get_viewport().set_input_as_handled()
		return
	if options_scroll != null and is_instance_valid(options_scroll) \
			and options_scroll.get_global_rect().has_point(pointer):
		if _handle_options_wheel(event):
			get_viewport().set_input_as_handled()


func _handle_log_wheel(event: InputEvent) -> bool:
	if not (event is InputEventMouseButton):
		return false
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		return false
	var scroll_bar := _log_scroll_bar()
	if scroll_bar == null:
		return false
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		_set_log_scroll_value(scroll_bar.value - 48.0)
		_log_auto_follow = false
		return true
	elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_set_log_scroll_value(scroll_bar.value + 48.0)
		_log_auto_follow = _log_is_at_bottom()
		return true
	return false


func _on_log_scroll_changed(_value: float) -> void:
	if _log_scroll_guard or _log_follow_pending:
		return
	_log_auto_follow = _log_is_at_bottom()


func _on_log_scroll_started() -> void:
	if not _log_scroll_guard:
		_log_auto_follow = false


func _log_is_at_bottom() -> bool:
	var scroll_bar := _log_scroll_bar()
	if scroll_bar == null:
		return true
	var bottom := maxf(scroll_bar.min_value, scroll_bar.max_value - scroll_bar.page)
	return scroll_bar.value >= bottom - 2.0


func _set_log_scroll_value(value: float) -> void:
	var scroll_bar := _log_scroll_bar()
	if scroll_bar == null:
		return
	_log_scroll_guard = true
	var bottom := maxf(scroll_bar.min_value, scroll_bar.max_value - scroll_bar.page)
	var target := clampf(value, scroll_bar.min_value, bottom)
	scroll_bar.value = target
	log_scroll.scroll_vertical = roundi(target)
	_log_scroll_guard = false


func _log_scroll_bar() -> VScrollBar:
	if log_scroll == null or not is_instance_valid(log_scroll):
		return null
	return log_scroll.get_v_scroll_bar()


func _queue_log_follow() -> void:
	if _log_follow_pending:
		return
	_log_follow_pending = true
	call_deferred("_apply_log_follow")


func _apply_log_follow() -> void:
	_log_follow_pending = false
	if not _log_auto_follow or log_text == null or not is_instance_valid(log_text):
		return
	_log_scroll_guard = true
	var scroll_bar := _log_scroll_bar()
	if scroll_bar != null:
		var bottom := maxf(scroll_bar.min_value, scroll_bar.max_value - scroll_bar.page)
		scroll_bar.value = bottom
		log_scroll.scroll_vertical = roundi(bottom)
	_log_scroll_guard = false


# ---------------------------------------------------------------- 内部渲染

func _set_log_single(speaker: String, text: String, type_it: bool, speed: float) -> void:
	_log_auto_follow = true
	_log_scroll_guard = true
	log_text.text = "%s" % _line_bbcode(speaker, text, "them")
	if type_it:
		_base_chars = 0
		_type_total = log_text.get_total_character_count()
		_type_speed = speed
		_type_progress = 0.0
		_typing = _type_total > 0
		log_text.visible_characters = 0 if _typing else -1
	else:
		_typing = false
		log_text.visible_characters = -1
	_log_scroll_guard = false
	_queue_log_follow()


func _set_log_transcript(transcript: Array, fallback_speaker: String) -> void:
	_log_auto_follow = true
	_log_scroll_guard = true
	if transcript.is_empty():
		_typing = false
		log_text.text = "[color=#8fbec8]（等待对方语音转文字……）[/color]"
		log_text.visible_characters = -1
		_log_scroll_guard = false
		_queue_log_follow()
		return
	var prefix_parts: PackedStringArray = PackedStringArray()
	for i: int in range(transcript.size() - 1):
		var entry: Dictionary = transcript[i]
		prefix_parts.append(_line_bbcode(String(entry.get("speaker", "")), String(entry.get("text", "")), String(entry.get("side", "them"))))
	var last_entry: Dictionary = transcript[transcript.size() - 1]
	var last_bb := _line_bbcode(String(last_entry.get("speaker", fallback_speaker)), String(last_entry.get("text", "")), String(last_entry.get("side", "them")))
	var prefix_bb := "\n".join(prefix_parts)
	if prefix_parts.is_empty():
		log_text.text = ""
		_base_chars = 0
	else:
		log_text.text = prefix_bb
		_base_chars = log_text.get_total_character_count()
	_type_speed = TYPE_CHARS_PER_SEC
	var sep_len := 0 if prefix_bb.is_empty() else 1
	log_text.text = (prefix_bb + "\n" if not prefix_bb.is_empty() else "") + last_bb
	_type_total = maxi(0, log_text.get_total_character_count() - _base_chars - sep_len)
	_type_progress = 0.0
	_typing = _type_total > 0
	log_text.visible_characters = _base_chars + sep_len if _typing else -1
	_log_scroll_guard = false
	_queue_log_follow()


func _finish_typing() -> void:
	_typing = false
	_type_progress = float(_type_total)
	if log_text != null:
		_log_scroll_guard = true
		log_text.visible_characters = -1
		_log_scroll_guard = false
	_queue_log_follow()


func _line_bbcode(speaker: String, text: String, side: String) -> String:
	var hex_accent := _accent.to_html(false)
	match side:
		"me":
			return "[color=#fcee14]你 ▸[/color] [color=#ffe98a]%s[/color]" % _esc_bb(text)
		"system":
			return "[color=#7db4c2]※ %s[/color]" % _esc_bb(text)
	return "[color=#%s]%s：[/color]%s" % [hex_accent, _esc_bb(speaker), _esc_bb(text)]


func _esc_bb(s: String) -> String:
	return s.replace("[", "[lb]")


func _strip_bb(s: String) -> String:
	var re := RegEx.new()
	re.compile("\\[[^\\]]*\\]")
	return re.sub(s, "", true)


func _clear_buttons() -> void:
	for b: Button in _buttons:
		if is_instance_valid(b):
			b.queue_free()
	_buttons.clear()
	_button_colors.clear()


func _set_options(options: Array) -> void:
	_clear_buttons()
	_options.clear()
	_highlight = 0
	if options_scroll != null and is_instance_valid(options_scroll):
		options_scroll.scroll_vertical = 0
	var first_enabled := -1
	for raw: Variant in options:
		if not (raw is Dictionary):
			continue
		var opt: Dictionary = raw
		var opt_id := String(opt.get("id", ""))
		var disabled := bool(opt.get("disabled", false))
		var tag := String(opt.get("tag", ""))
		var tone := String(opt.get("tone", PhoneCatalog.TONE_NORMAL))
		var col: Color = TONE_COLORS.get(tone, Color(0.88, 0.93, 0.95)) as Color
		var prefix := ("[%s] " % tag) if not tag.is_empty() else "· "
		var label_text := prefix + String(opt.get("text", ""))
		if disabled and String(opt.get("reason", "")) != "":
			label_text += "\n      ✕ " + String(opt["reason"])
		var btn := Button.new()
		btn.text = label_text
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.focus_mode = Control.FOCUS_NONE
		btn.disabled = disabled
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.custom_minimum_size = Vector2(0, 38.0 if not disabled else 48.0)
		btn.add_theme_font_size_override("font_size", 14 if not disabled else 13)
		btn.add_theme_color_override("font_color", col)
		btn.add_theme_color_override("font_hover_color", col.lightened(0.2))
		btn.add_theme_color_override("font_pressed_color", YELLOW)
		btn.add_theme_color_override("font_disabled_color", Color(0.48, 0.58, 0.62, 0.82))
		btn.add_theme_stylebox_override("disabled", _opt_style(col, false, true))
		btn.add_theme_stylebox_override("normal", _opt_style(col, false, false))
		btn.add_theme_stylebox_override("hover", _opt_style(col, true, false))
		btn.add_theme_stylebox_override("pressed", _opt_style(YELLOW, true, false))
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.pressed.connect(_on_button_pressed.bind(opt_id))
		btn.mouse_entered.connect(_on_button_hover.bind(_options.size()))
		options_box.add_child(btn)
		_buttons.append(btn)
		_button_colors.append(col)
		_options.append({"id": opt_id, "text": label_text, "tag": tag, "tone": tone, "disabled": disabled})
		if first_enabled < 0 and not disabled:
			first_enabled = _options.size() - 1
	_highlight = maxi(0, first_enabled)
	_refresh_highlight()
	_layout()
	# 等容器完成最小尺寸计算后再刷新一次高度
	_layout.call_deferred()


func _refresh_highlight() -> void:
	for i: int in range(_buttons.size()):
		if not is_instance_valid(_buttons[i]):
			continue
		var col: Color = _button_colors[i] if i < _button_colors.size() else CYAN
		var is_cur := i == _highlight and not bool(_options[i].get("disabled", false))
		_buttons[i].modulate = Color(1, 1, 1, 1.0) if (is_cur or bool(_options[i].get("disabled", false))) else Color(1, 1, 1, 0.74)
		if not bool(_options[i].get("disabled", false)):
			_buttons[i].add_theme_stylebox_override("normal", _opt_style(col, is_cur, false))


func _opt_style(col: Color, active: bool, disabled: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(col.r, col.g, col.b, 0.16 if active else 0.06) if not disabled else PixelUI.with_alpha(PixelUI.DIM, 0.55)
	s.border_color = Color(col.r, col.g, col.b, 0.9 if active else 0.24) if not disabled else PixelUI.with_alpha(PixelUI.ENAMEL_EDGE, 0.15)
	s.border_width_left = 4 if active else 2
	s.border_width_top = 1 if active else 0
	s.border_width_bottom = 1 if active else 0
	s.content_margin_left = 12.0
	s.content_margin_right = 12.0
	s.content_margin_top = 7.0
	s.content_margin_bottom = 7.0
	return s


func _flat_box(bg: Color, border: Color, border_w: int, pad_x: float, pad_y: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.border_width_left = border_w
	s.border_width_top = border_w
	s.border_width_right = border_w
	s.border_width_bottom = border_w
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


func _on_button_pressed(option_id: String) -> void:
	_choose(option_id)


func _on_button_hover(index: int) -> void:
	if index >= 0 and index < _options.size() and not bool(_options[index].get("disabled", false)):
		_highlight = index
		_refresh_highlight()


func _portrait_style_for(contact: Dictionary) -> int:
	var styles := {"mole": 0, "sister_ash": 1, "sparks": 2, "harbor": 3, "broker": 4, "trader": 4, "dispatch": 5, "foreman": 5, "stranger": 4}
	return int(styles.get(_contact_key_from(contact), 5))


func _contact_key_from(contact: Dictionary) -> String:
	# 根据颜色/代号反查顺序以选头像轮廓；找不到时返回空串（用默认轮廓）
	var glyph := String(contact.get("glyph", ""))
	for cid: String in PhoneCatalog.CONTACT_ORDER:
		if String(PhoneCatalog.contact(cid).get("glyph", "")) == glyph:
			return cid
	return ""


func _play_slide(open: bool) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	if open:
		visible = true
		_hide_on_finish = false
		slide_panel.modulate.a = 0.55
		_set_slide_x(-PANEL_W - 40.0)
	var target_x := SLIDE_X if open else (-PANEL_W - 44.0)
	var duration := TWEEN_IN if open else TWEEN_OUT
	_tween.tween_method(_set_slide_x, slide_panel.offset_left, target_x, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if open else Tween.EASE_IN)
	_tween.tween_property(slide_panel, "modulate:a", 1.0 if open else 0.0, duration)
	if not open:
		_tween.chain().tween_callback(_on_slide_hidden)


func _set_slide_x(x: float) -> void:
	if slide_panel == null:
		return
	slide_panel.offset_left = x
	slide_panel.offset_right = x + PANEL_W
	_layout()


func _on_slide_hidden() -> void:
	if _hide_on_finish:
		visible = false
		_hide_on_finish = false
		_set_slide_x(-PANEL_W - 40.0)


func _play_ring_sfx() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stream := load("res://assets/audio/sfx_ui_notify.wav") as AudioStream
	var am := get_tree().root.get_node_or_null("AudioManager") if is_inside_tree() else null
	if stream != null and am != null:
		am.call("play_sfx", stream, -8.0)


func _play_blip_sfx() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stream := load("res://assets/audio/sfx_ui_click.wav") as AudioStream
	var am := get_tree().root.get_node_or_null("AudioManager") if is_inside_tree() else null
	if stream != null and am != null:
		am.call("play_sfx", stream, -9.0)
