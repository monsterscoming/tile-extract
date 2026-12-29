class_name SettingsPanel
extends Control

const PAGES := ["显示", "声音", "按键", "战斗辅助"]
const AUDIO_KEYS := ["volume", "music", "effects", "ambient", "mute"]
var ctrl: GxController
var model: SettingsModel
var values: Dictionary
var keys: Dictionary
var entries: Array[VBoxContainer] = []
var buttons: Array[Button] = []
var key_buttons := {}
var listen := ""
var active := 0
@onready var column: VBoxContainer = $Center/Box/Margin/Column
var notice: Label


func _ready() -> void:
	ctrl = GxController.new(self)
	model = ctrl.get_model(SettingsModel) as SettingsModel
	values = model.prefs.duplicate()
	keys = model.bindings.duplicate()
	column.custom_minimum_size = Vector2(790, 520)
	var title := Label.new()
	title.text = "系统设置     /     ПУЛЬТ   06"
	title.theme_type_variation = &"Section"
	column.add_child(title)
	var tabs := HBoxContainer.new()
	column.add_child(tabs)
	for i: int in range(PAGES.size()):
		var button := _button(tabs, PAGES[i], _show.bind(i))
		buttons.append(button)
		var page := VBoxContainer.new()
		page.name = "Page%d" % i
		page.add_theme_constant_override("separation", 10)
		page.size_flags_vertical = SIZE_EXPAND_FILL
		column.add_child(page)
		entries.append(page)
	notice = Label.new()
	notice.theme_type_variation = &"Caption"
	column.add_child(notice)
	var actions := HBoxContainer.new()
	column.add_child(actions)
	_button(actions, "恢复全部默认", _reset)
	_button(actions, "取消    Esc", _cancel)
	_button(actions, "应用并保存", _apply).theme_type_variation = &"Action"
	_build()
	buttons[active].grab_focus()


func _button(parent: Control, text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _row(parent: Control, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 40
	parent.add_child(row)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 210
	row.add_child(label)
	return row


func _control_slot(row: HBoxContainer) -> HBoxContainer:
	var slot := HBoxContainer.new()
	slot.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(slot)
	return slot


func _option(page: int, key: String, title: String, choices: Array = []) -> void:
	var row := _row(entries[page], title)
	row.name = key
	if not choices.is_empty():
		var pick := OptionButton.new()
		for text: String in choices:
			pick.add_item(text)
		pick.select(values[key])
		pick.size_flags_horizontal = SIZE_EXPAND_FILL
		pick.item_selected.connect(func(index: int) -> void: values[key] = index)
		_control_slot(row).add_child(pick)
	elif values[key] is bool:
		var slot := _control_slot(row)
		var toggle := CheckButton.new()
		toggle.button_pressed = values[key]
		toggle.text = "开启" if toggle.button_pressed else "关闭"
		toggle.custom_minimum_size = Vector2(112, 40)
		var spacer := Control.new()
		spacer.size_flags_horizontal = SIZE_EXPAND_FILL
		slot.add_child(spacer)
		slot.add_child(toggle)
		toggle.toggled.connect(func(on: bool) -> void:
			values[key] = on
			toggle.text = "开启" if on else "关闭"
			if AUDIO_KEYS.has(key):
				_preview_audio()
		)
	else:
		var slot := _control_slot(row)
		var slider := HSlider.new()
		var number := Label.new()
		number.custom_minimum_size.x = 65
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		slider.size_flags_horizontal = SIZE_EXPAND_FILL
		slider.max_value = 100
		slider.step = 1
		slider.value = values[key]
		number.text = "%d%%" % slider.value
		slider.value_changed.connect(func(v: float) -> void:
			values[key] = int(v)
			number.text = "%d%%" % v
			if AUDIO_KEYS.has(key):
				_preview_audio()
		)
		slot.add_child(slider)
		slot.add_child(number)


func _preview_audio() -> void:
	if model == null:
		return
	var audio := model.get_utility(AudioBusUtility) as AudioBusUtility
	if audio != null:
		audio.apply_preferences(values)


func _build() -> void:
	for page: VBoxContainer in entries:
		for child: Node in page.get_children():
			page.remove_child(child)
			child.queue_free()
	key_buttons.clear()
	_option(0,"fullscreen","全屏显示")
	_option(0,"resolution","窗口分辨率",["1280 × 720", "1600 × 900", "1920 × 1080", "960 × 540"])
	_option(0,"vsync","垂直同步")
	_option(0,"fps","帧率上限",["不限", "30", "60", "120", "144"])
	_option(0,"zoom","战场像素倍率",["1×   原生 32 px", "2×   标准 64 px", "3×   近景 96 px"])
	_option(1,"volume","总音量")
	_option(1,"music","背景音乐")
	_option(1,"effects","动作与警报音效")
	_option(1,"ambient","发电机环境声")
	_option(1,"mute","全部静音")
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 12)
	entries[2].add_child(grid)
	for action: String in SettingsModel.KEYS:
		var label := Label.new()
		label.text = action
		label.custom_minimum_size.x = 120
		grid.add_child(label)
		var b := _button(grid, OS.get_keycode_string(keys[action]), _capture.bind(action))
		b.custom_minimum_size = Vector2(170,42)
		key_buttons[action] = b
	_option(3,"shake","屏幕震动强度")
	_option(3,"flash","四消闪光")
	_option(3,"hints","移动与四消预览")
	_option(3,"danger","机关范围高亮")
	_option(3,"arcs","贴身能量条")
	_option(3,"banners","四消武器横幅")
	_show(active)


func _show(i: int) -> void:
	active = i
	listen = ""
	for j: int in range(PAGES.size()):
		entries[j].visible = j == i
		buttons[j].theme_type_variation = &"Action" if j == i else &""
	for action: String in keys:
		key_buttons[action].text = OS.get_keycode_string(keys[action])
	notice.text = ["仅窗口模式生效", "应用后生效", "按键后绑定（Tab 仅「背包」可用）", "关闭高亮仍显示机关倒计时"][i]


func _capture(action: String) -> void:
	_show(2)
	listen = action
	key_buttons[action].text = "等待按键…"
	notice.text = "Esc 取消 · 不能重复"


func _input(event: InputEvent) -> void:
	if UIManager.get_top() != self or not event is InputEventKey or not event.pressed or event.echo:
		return
	var code: int = event.keycode
	if not listen.is_empty():
		get_viewport().set_input_as_handled()
		if code == KEY_ESCAPE:
			_show(2)
		elif not SettingsModel.allowed(code):
			notice.text = "请选择字母 / 数字 / 空格 / Tab"
		elif keys.values().has(code) and keys[listen] != code:
			notice.text = "该键已用于「%s」，请换一个。" % keys.find_key(code)
		else:
			keys[listen] = code
			_show(2)
	elif code == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_cancel()
	elif code in [KEY_LEFT, KEY_RIGHT]:
		# 焦点停在页签按钮上时，左右方向键切换页签（焦点在滑条上时不抢方向键）。
		var owner: Control = get_viewport().gui_get_focus_owner()
		if owner is Button and buttons.has(owner):
			get_viewport().set_input_as_handled()
			var next: int = (active + (1 if code == KEY_RIGHT else -1) + PAGES.size()) % PAGES.size()
			_show(next)
			buttons[next].grab_focus()


func _reset() -> void:
	values = SettingsModel.DEFAULTS.duplicate()
	keys = SettingsModel.KEYS.duplicate()
	_build()
	_preview_audio()
	notice.text = "已恢复默认（未保存）"


func _cancel() -> void:
	if model != null:
		var audio := model.get_utility(AudioBusUtility) as AudioBusUtility
		if audio != null:
			audio.apply_preferences(model.prefs)
	UIManager.pop_panel()


func _apply() -> void:
	ctrl.send_command(OptionsCommand.new(values, keys))
	if model.save_error != OK:
		notice.text = "写入失败：" + error_string(model.save_error)
		return
	UIManager.pop_panel()
