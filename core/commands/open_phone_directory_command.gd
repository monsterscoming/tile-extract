class_name OpenPhoneDirectoryCommand
extends GxCommand
## 意图：玩家主动打开左侧电话通讯录（按键 C / 电话按钮）。若当前正在响铃则直接接听。
## 全程 0 回合，不推进敌方阶段。

var _context: String
var applied := false


func _init(context: String = PhoneCatalog.SCOPE_HUB) -> void:
	_context = context


func _on_execute() -> void:
	var phone := get_model(PhoneModel) as PhoneModel
	if phone == null:
		return
	if phone.state == PhoneModel.STATE_RINGING:
		send_command(AnswerPhoneCommand.new())
		applied = phone.state == PhoneModel.STATE_ACTIVE
		return
	if phone.state != PhoneModel.STATE_IDLE:
		return
	phone.state = PhoneModel.STATE_DIRECTORY
	phone.call_id = ""
	phone.contact_id = ""
	phone.node_id = ""
	phone.origin = _context
	phone.transcript.clear()
	applied = true
	phone.notify_changed()
