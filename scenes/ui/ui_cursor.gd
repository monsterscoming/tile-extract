class_name UICursor
extends RefCounted
## 统一交互光标：把子树内所有 BaseButton 的鼠标指针设为"手指"。
## Godot 的主题没有 cursor 项，只能在控件上逐个设置；场景静态按钮在控制器就绪时
## 调 apply_hand_cursor(self) 一次，代码动态创建的按钮（任务卡 / 设置按钮等）在构造处直接设。


static func apply_hand_cursor(root: Node) -> void:
	if root is BaseButton:
		(root as BaseButton).mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for child: Node in root.get_children():
		apply_hand_cursor(child)


## 弹窗关闭（tree_exited）时把键盘焦点还给打开它的控件。
## 焦点目标用 InstanceID 捕获而不是直接捕获对象：面板随场景一起销毁时，
## 直接捕获会触发 "Lambda capture was freed" 告警。
static func restore_focus_on_exit(panel: Node, target: Control) -> void:
	if panel == null or not is_instance_valid(target) or target == panel:
		return
	var target_id: int = target.get_instance_id()
	panel.tree_exited.connect(func() -> void:
		var control := instance_from_id(target_id) as Control
		if control != null and control.is_inside_tree() and control.is_visible_in_tree():
			control.grab_focus()
	)
