class_name PausePanel
extends Control
## 暂停面板：由 main.gd / battle.gd 通过 UIManager.push_panel_node() 实例化。
## 根节点必须是 Control（UIManager.push_panel()/push_panel_node() 的硬性要求：
## 签名就是 "-> Control"）。本面板完全不碰架构（没有 get_model/send_command），
## 继续/设置在本面板内部直接处理；返回标题只发信号——去哪个阶段、要不要清栈由
## 调用方（main.gd/battle.gd）决定，本面板不知道 GameFlow 的存在。
##
## 之前这里 extends GxControllerNode（本质是 Node），和 Control 根节点冲突：
## UIManager.push_panel_node() 会在运行时报 "argument 1 should be Control but is
## PausePanel"。GxControllerNode 自己的文档也写了："节点必须已经 extends 别的引擎
## 类型（Control、CharacterBody2D…）时，组合持有一个 GxController，不要继承它。"
## 本面板不需要架构访问，干脆直接 extends Control，连 GxController 组合都省了。

signal resume_requested
signal return_to_start_requested

const SETTINGS_PANEL_SCENE := preload("res://scenes/ui/settings_panel.tscn")

@onready var _resume_button: Button = %ResumeButton
@onready var _settings_button: Button = %SettingsButton
@onready var _return_button: Button = %ReturnToStartButton


func _ready() -> void:
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	_settings_button.pressed.connect(_on_settings_pressed)
	_return_button.pressed.connect(func() -> void: return_to_start_requested.emit())
	_resume_button.grab_focus()


func _on_settings_pressed() -> void:
	UIManager.push_panel(SETTINGS_PANEL_SCENE)
