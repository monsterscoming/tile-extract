class_name ClosePhoneCommand
extends GxCommand
## 意图：关闭电话界面（0 回合）：
## - directory：直接收起；
## - ringing：拒接 / 暂时忽略，未接来电放进 inbox（之后可在通讯录回拨），再尝试弹出同场景队列下一通；
## - active：主动挂断，当前进度（所在 node_id）存进 inbox 供稍后继续，已执行的先前选项代价不退还。
## 不增加回合、不推进敌方阶段。

var applied := false
var mode := ""


func _on_execute() -> void:
	var phone := get_model(PhoneModel) as PhoneModel
	var system := get_system(PhoneSystem) as PhoneSystem
	if phone == null or system == null or phone.state == PhoneModel.STATE_IDLE:
		return
	mode = phone.state
	if mode == PhoneModel.STATE_DIRECTORY:
		phone.clear_session()
		applied = true
		phone.notify_changed()
		return

	if mode == PhoneModel.STATE_RINGING or mode == PhoneModel.STATE_ACTIVE:
		var saved_call := phone.call_id
		var saved_contact := phone.contact_id
		var saved_node := phone.node_id
		var ctx := phone.origin
		var title := String(system.call_def(saved_call).get("title", "未接通讯"))
		phone.push_inbox(saved_call, saved_contact, saved_node, title)
		phone.clear_session()
		applied = true
		phone.notify_changed()
		send_command(TriggerPhoneCallCommand.new("", "", ctx))
