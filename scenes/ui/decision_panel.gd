class_name DecisionPanel
extends Control
## 由调用者提供标题、信息和动作。本层只处理弹窗栈和按键，不碰游戏数据。
signal decided(accepted: bool)
var _locked := false


func present(heading: String, details: String, action: String, cancel: String = "取消") -> void:
	%Heading.text = heading
	%Details.text = details
	%Accept.text = action
	%Cancel.text = cancel
	%Cancel.visible = not cancel.is_empty()
	%Accept.pressed.connect(_answer.bind(true))
	%Cancel.pressed.connect(_answer.bind(false))
	UIManager.push_panel_node(self)
	var prev: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	UICursor.restore_focus_on_exit(self, prev)
	if %Cancel.visible:
		%Cancel.grab_focus()
	else:
		%Accept.grab_focus()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and UIManager.get_top() == self:
		get_viewport().set_input_as_handled()
		if %Cancel.visible:
			_answer(false)


func _answer(accepted: bool) -> void:
	if _locked or UIManager.get_top() != self:
		return
	_locked = true
	UIManager.pop_panel()
	decided.emit(accepted)
