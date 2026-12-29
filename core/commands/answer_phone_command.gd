class_name AnswerPhoneCommand
extends GxCommand
## 意图：接通当前响铃来电，或在通讯录里回拨某个剧本 / 某位联系人。
## 支持从未接箱恢复到挂断前的节点（node_id 有效时）。全程 0 回合，不发 AdvanceRaidCommand。

var _call_id: String
var _contact_id: String
var _context: String

var applied := false
var reason := ""
var opened_call_id := ""


func _init(call_id: String = "", contact_id: String = "", context: String = "") -> void:
	_call_id = call_id
	_contact_id = contact_id
	_context = context


func _on_execute() -> void:
	var phone := get_model(PhoneModel) as PhoneModel
	var system := get_system(PhoneSystem) as PhoneSystem
	if phone == null or system == null:
		return
	var ctx := _context if not _context.is_empty() else phone.origin

	# 1) 当前正在响铃：接听响铃（参数留空走这里；指定 call_id 一致也走这里）
	if phone.state == PhoneModel.STATE_RINGING and (_call_id.is_empty() or _call_id == phone.call_id):
		var cur := phone.call_id
		_enter(phone, system, cur, phone.contact_id, phone.node_id, ctx, false)
		return

	if phone.state != PhoneModel.STATE_DIRECTORY and phone.state != PhoneModel.STATE_IDLE:
		reason = "请先结束当前通话。"
		return

	var target := _call_id
	if target.is_empty() and not _contact_id.is_empty():
		target = system.actionable_call_for_contact(_contact_id, ctx)
		if target.is_empty():
			reason = "该联系人当前没有待回复的通讯。"
			return
	if target.is_empty() or not system.is_call_open(target):
		reason = "该来电不存在或已经办结。"
		return

	var def := system.call_def(target)
	var id_contact := String(def.get("contact", ""))
	var start_node := system.start_node_for(def)
	var resumed := false
	var idx := phone.inbox_index_for_call(target)
	if idx >= 0:
		var saved_node := String(phone.inbox[idx].get("node_id", ""))
		if not saved_node.is_empty() and not system.node_def(target, saved_node).is_empty():
			start_node = saved_node
			resumed = true
		phone.inbox.remove_at(idx)
	_remove_from_queue(phone, target)
	_enter(phone, system, target, id_contact, start_node, ctx, resumed)


func _remove_from_queue(phone: PhoneModel, target: String) -> void:
	for i: int in range(phone.queue.size() - 1, -1, -1):
		if String(phone.queue[i].get("call_id", "")) == target:
			phone.queue.remove_at(i)


func _enter(phone: PhoneModel, system: PhoneSystem, target: String, id_contact: String, target_node: String, ctx: String, resumed: bool) -> void:
	var speaker := String(system.contact_def(id_contact).get("name", id_contact))
	var text := system.node_text(target, target_node)
	if text.is_empty():
		reason = "信号为空，无法建立通话。"
		return
	phone.connect_to_node(target, id_contact, target_node, speaker, text, ctx, resumed)
	opened_call_id = target
	applied = true
	phone.notify_changed()
	send_event(PhoneCallStartedEvent.create(target, id_contact, ctx))
