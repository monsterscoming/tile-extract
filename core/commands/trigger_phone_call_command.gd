class_name TriggerPhoneCallCommand
extends GxCommand
## 意图：触发一通电话（指定 call_id、或按 trigger 标签选剧本、或只传 context 把队列里该场景的下一通推上来）。
## 只改 PhoneModel 的响铃 / 排队状态；绝不改变 BattleModel.turn / phase，0 回合。
## 电话正忙（响铃 / 通话 / 通讯录打开）时进入队列（去重、上限 PhoneModel.MAX_QUEUE）。
## context："hub" / "raid"，留空按当前 BattleModel 状态推断；raid 触发标签每局只受理一次（raid_triggers_fired）。

var _call_id: String
var _trigger: String
var _context: String

var applied := false
var queued := false
var started_call_id := ""
var reason := ""


func _init(call_id: String = "", trigger: String = "", context: String = "") -> void:
	_call_id = call_id
	_trigger = trigger
	_context = context


func _on_execute() -> void:
	var phone := get_model(PhoneModel) as PhoneModel
	var system := get_system(PhoneSystem) as PhoneSystem
	if phone == null or system == null:
		return
	var battle := get_model(BattleModel) as BattleModel
	var ctx := _context
	if ctx.is_empty():
		ctx = PhoneCatalog.SCOPE_RAID if (battle != null and battle.in_raid() and battle.report.is_empty()) else PhoneCatalog.SCOPE_HUB

	# 纯泵队列模式：把当前场景上下文里排在最前的可接来电推成响铃（仅在 idle 时生效）。
	if _call_id.is_empty() and _trigger.is_empty():
		if phone.state != PhoneModel.STATE_IDLE:
			return
		var next_id := system.peek_queued_call(ctx)
		if next_id.is_empty():
			return
		_remove_from_queue(phone, next_id)
		_start_ring(phone, system, next_id, ctx)
		return

	var target := _call_id
	if target.is_empty():
		if _trigger != "hub":
			if ctx != PhoneCatalog.SCOPE_RAID or phone.raid_triggers_fired.has(_trigger):
				return
			if battle == null or not battle.in_raid() or not battle.report.is_empty():
				return
		target = system.pick_trigger_call(_trigger)
		if target.is_empty():
			return
		if _trigger != "hub":
			phone.raid_triggers_fired[_trigger] = true

	if not system.is_call_open(target):
		reason = "该通讯已办结或不存在。"
		return
	if phone.state != PhoneModel.STATE_IDLE and phone.call_id != target:
		if not phone.has_queue_call(target) and phone.queue.size() < PhoneModel.MAX_QUEUE:
			phone.queue.append({"call_id": target, "context": ctx})
			queued = true
			applied = true
			phone.notify_changed()
		elif phone.has_queue_call(target):
			queued = true
			applied = true
		return
	if phone.state != PhoneModel.STATE_IDLE:
		return
	_remove_from_queue(phone, target)
	_start_ring(phone, system, target, ctx)


func _remove_from_queue(phone: PhoneModel, target: String) -> void:
	for i: int in range(phone.queue.size() - 1, -1, -1):
		if String(phone.queue[i].get("call_id", "")) == target:
			phone.queue.remove_at(i)


func _start_ring(phone: PhoneModel, system: PhoneSystem, target: String, ctx: String) -> void:
	var def := system.call_def(target)
	if def.is_empty():
		return
	var contact_id := String(def.get("contact", ""))
	var start_node := system.start_node_for(def)
	if system.node_def(target, start_node).is_empty():
		return
	phone.begin_ringing(target, contact_id, start_node, ctx)
	started_call_id = target
	applied = true
	phone.notify_changed()
