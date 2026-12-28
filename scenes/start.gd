extends GxControllerNode
## 标题画面：开始游戏 / 设置 / 退出游戏。
## 开始游戏发 RequestStartGameCommand，由 GameFlow 判定并切到仓库场景；
## 退出游戏是纯引擎动作（不改变任何业务状态），不走架构。

const SETTINGS_PANEL_SCENE := preload("res://scenes/ui/settings_panel.tscn")

@onready var _root: Control = %Root
@onready var _start_button: Button = %StartButton
@onready var _settings_button: Button = %SettingsButton
@onready var _quit_button: Button = %QuitButton


func _on_controller_ready() -> void:
	_start_button.pressed.connect(_on_start_pressed)
	_settings_button.pressed.connect(_on_settings_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)


func _on_start_pressed() -> void:
	send_command(RequestStartGameCommand.new())


func _on_settings_pressed() -> void:
	UIManager.push_panel(SETTINGS_PANEL_SCENE)


func _on_quit_pressed() -> void:
	GameFlow.shutdown()
