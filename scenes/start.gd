extends GxControllerNode
## 标题画面：春风若有怜花意。开始游戏 / 设置 / 退出游戏。
## 开始游戏发 RequestStartGameCommand，由 GameFlow 判定并切到仓库场景；
## 退出游戏是纯引擎动作（不改变任何业务状态），不走架构。

const SETTINGS_PANEL_SCENE := preload("res://scenes/ui/settings_panel.tscn")

@onready var _root: Control = %Root
@onready var _start_button: Button = %StartButton
@onready var _settings_button: Button = %SettingsButton
@onready var _quit_button: Button = %QuitButton


func _on_controller_ready() -> void:
	UICursor.apply_hand_cursor(self)
	_start_button.pressed.connect(_on_start_pressed)
	_settings_button.pressed.connect(_on_settings_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)
	for button: Button in [_start_button, _settings_button, _quit_button]:
		button.mouse_entered.connect(button.grab_focus)
	# 初始焦点落在主行动按钮上，键盘可直接回车开始；设置弹窗关闭后焦点回到原按钮。
	_start_button.grab_focus()


func _on_start_pressed() -> void:
	send_command(RequestStartGameCommand.new())


func _on_settings_pressed() -> void:
	var prev: Control = get_viewport().gui_get_focus_owner()
	var panel: Control = UIManager.push_panel(SETTINGS_PANEL_SCENE)
	UICursor.restore_focus_on_exit(panel, prev)


func _on_quit_pressed() -> void:
	GameFlow.shutdown()
