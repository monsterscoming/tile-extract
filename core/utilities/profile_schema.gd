extends RefCounted
## 单档 v1 的纯数据约束。只认目录中的 ID 和普通 JSON 值；不查询或改动架构实例。

const OUTCOMES := ["success", "partial", "failed", "promised"]


static func count_ok(n: Variant, low: int = 0, high: int = 2147483647) -> bool:
	return n is int and n >= low and n <= high


static func flags_ok(flags: Variant) -> bool:
	if not flags is Dictionary or flags.size() > 2048:
		return false
	for key: Variant in flags:
		if not key is String or key.is_empty() or key.length() > 160:
			return false
		if not flags.get(key) is bool or not flags.get(key):
			return false
	return true


static func operations_ok(ops: Variant) -> bool:
	if not ops is Dictionary or not count_ok(ops.get("credits")) or not count_ok(ops.get("extractions")):
		return false
	var levels: Variant = ops.get("levels")
	if not levels is Dictionary or levels.size() != OperationsCatalog.FACILITIES.size():
		return false
	for facility: Dictionary in OperationsCatalog.FACILITIES:
		if not count_ok(levels.get(facility.id), 1, OperationsCatalog.MAX_LEVEL):
			return false
	var accepted: Variant = ops.get("accepted")
	var claimed: Variant = ops.get("claimed")
	var tracked: Variant = ops.get("tracked")
	var progress: Variant = ops.get("progress")
	if not tracked is String or not progress is Dictionary:
		return false
	# 任务目录还可能包含工坊委托，不能拿内置 TASKS 的条数限制已接任务。
	# 只问现有目录要定义，不读任何档案指定的路径。分阶段任务也只比较 progress 与 target。
	if not accepted is Array or not claimed is Array or accepted.size() > 2048 or claimed.size() > accepted.size():
		return false
	var targets := {}
	for id: Variant in accepted:
		if not id is String or id.is_empty() or id.length() > 160 or targets.has(id):
			return false
		var task := OperationsCatalog.task(id)
		if task.is_empty():
			return false
		for required: String in NarrativePack.dependencies(task):
			if required not in claimed:
				return false
		targets[id] = int(task.get("target", 0))
	for id: Variant in progress:
		if not targets.has(id) or not count_ok(progress.get(id), 0, targets.get(id)):
			return false
	var done := {}
	for id: Variant in claimed:
		if not id is String or not targets.has(id) or done.has(id) or progress.get(id, 0) != targets.get(id):
			return false
		done[id] = true
	return tracked.is_empty() or (targets.has(tracked) and not done.has(tracked))


static func phone_ok(phone: Variant) -> bool:
	if not phone is Dictionary or not count_ok(phone.get("eased_regrets")):
		return false
	if not flags_ok(phone.get("flags")) or not flags_ok(phone.get("used_options")):
		return false
	for key: String in ["trust", "completed", "promises", "resume"]:
		if not phone.get(key) is Dictionary:
			return false
	var trust: Dictionary = phone.get("trust")
	var completed: Dictionary = phone.get("completed")
	var promises: Dictionary = phone.get("promises")
	for id: Variant in trust:
		if not PhoneCatalog.CONTACTS.has(id) or not count_ok(trust.get(id), 0, 100):
			return false
	for id: Variant in completed:
		if _contact(id).is_empty() or not completed.get(id) in OUTCOMES:
			return false
	for id: Variant in promises:
		if not _promise_ok(id, promises.get(id), completed):
			return false
	var limits := {"history": PhoneModel.MAX_HISTORY, "queue": PhoneModel.MAX_QUEUE, "inbox": PhoneModel.MAX_INBOX}
	var pending := {}
	for key: String in limits:
		var entries: Variant = phone.get(key)
		if not entries is Array or entries.size() > int(limits.get(key)):
			return false
		for entry: Variant in entries:
			if not entry is Dictionary or not _entry_ok(entry, key):
				return false
			if key == "history":
				continue
			var call_id: String = entry.get("call_id")
			if pending.has(call_id) or completed.has(call_id):
				return false
			pending[call_id] = true
	var resume: Dictionary = phone.get("resume")
	if resume.is_empty():
		return true
	var target: Variant = resume.get("call_id")
	return _entry_ok(resume, "resume") and not pending.has(target) and not completed.has(target) \
		and resume.get("outcome") in OUTCOMES and resume.get("ringing") is bool


static func _contact(id: Variant) -> String:
	if not id is String:
		return ""
	if id == PhoneCatalog.FOREMAN_CHECKIN_ID:
		return "foreman"
	if id == PhoneCatalog.TRADER_CALL_ID:
		return PhoneCatalog.TRADER_CONTACT
	if id.begins_with("promise_"):
		var contact := String(id).trim_prefix("promise_")
		return contact if PhoneCatalog.CONTACTS.has(contact) else ""
	return PhoneCatalog.call_def(id).get("contact", "")


static func _entry_ok(entry: Dictionary, key: String) -> bool:
	var id: Variant = entry.get("call_id")
	var contact := _contact(id)
	if contact.is_empty():
		return false
	if key == "queue":
		return entry.get("context") in [PhoneCatalog.SCOPE_HUB, PhoneCatalog.SCOPE_RAID]
	if not entry.get("contact_id") is String or entry.get("contact_id") != contact:
		return false
	if key != "resume" and not entry.get("title") is String:
		return false
	if key == "history":
		return entry.get("outcome") in OUTCOMES
	var node: Variant = entry.get("node_id")
	if not node is String or id.begins_with("promise_"):
		return false
	if id == PhoneCatalog.FOREMAN_CHECKIN_ID:
		return node == "root"
	if id == PhoneCatalog.TRADER_CALL_ID:
		return node in ["root", "sell", "gear_menu", "gear_weapon", "gear_armor", "gear_core", "gear_pack", "stock", "barter"]
	return PhoneCatalog.call_def(id).get("nodes", {}).has(node)


## 承诺的物品、数量和报酬必须能在原剧本中找到，不能从档案注入奖励。
static func _promise_ok(contact: Variant, promise: Variant, completed: Dictionary) -> bool:
	if not promise is Dictionary or not promise.get("note") is String:
		return false
	var source: Variant = promise.get("source_call")
	if not source is String or _contact(source) != contact or completed.get(source) != "promised":
		return false
	if not count_ok(promise.get("count"), 1) or not count_ok(promise.get("credits")):
		return false
	if not promise.get("item") is String or LootCatalog.item_def(promise.get("item")).is_empty():
		return false
	var nodes: Dictionary = PhoneCatalog.call_def(source).get("nodes", {})
	for node: Dictionary in nodes.values():
		for option: Dictionary in node.get("options", []):
			var spec: Dictionary = option.get("promise", {})
			if spec.get("item") == promise.get("item") and spec.get("count", 1) == promise.get("count") \
					and spec.get("credits", 0) == promise.get("credits"):
				return true
	return false
