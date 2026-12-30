class_name ChoosePhoneOptionCommand
extends GxCommand
## 意图：在当前电话节点选择一个已启用选项。
## 原子校验：物品、信用、奖励背包空间、已用标记全部由 PhoneSystem.find_option 预先判过，通过后才扣代价发收益。
## 动作：goto（跳节点）/ end（办结，写 completed 并发 PhoneCallFinishedEvent）/ promise（记承诺并结束本轮沟通）。
## 0 回合铁律：不调用 AdvanceRaidCommand、不修改 BattleModel.turn、不进入敌方阶段；支援收益同样 0 回合即时生效。

var _option_id: String

var applied := false
var finished := false
var outcome := ""
var summary := ""
var result_deltas: Array[String] = []


func _init(option_id: String) -> void:
	_option_id = option_id


func _on_execute() -> void:
	var phone := get_model(PhoneModel) as PhoneModel
	var system := get_system(PhoneSystem) as PhoneSystem
	if phone == null or system == null or phone.state != PhoneModel.STATE_ACTIVE:
		return
	var target_call := phone.call_id
	var target_node := phone.node_id
	var id_contact := phone.contact_id
	var ctx := phone.origin
	var opt := system.find_option(target_call, target_node, _option_id, ctx)
	if opt.is_empty():
		summary = "当前无法选择该选项"
		return

	# 1) 扣代价（已通过 find_option 校验，理论上必定足额；仍做防御性检查保证原子性）
	var action := String(opt.get("action", "goto" if opt.has("goto") else "end"))
	var item_cost := String(opt.get("item", ""))
	var item_count: int = maxi(1, int(opt.get("count", 1)))
	var credit_cost: int = maxi(0, int(opt.get("credits", 0)))
	var extra_cost: Dictionary = {}
	var raw_extra: Variant = opt.get("items", {})
	if raw_extra is Dictionary:
		extra_cost = raw_extra
	if credit_cost > system.credits_now():
		summary = "信用不足，未执行。"
		return
	if not item_cost.is_empty() and system.held_count(item_cost, ctx) < item_count:
		summary = "物资不足，未执行。"
		return
	for iid: Variant in extra_cost:
		if system.held_count(String(iid), ctx) < maxi(1, int(extra_cost[iid])):
			summary = "物资不足，未执行。"
			return
	if credit_cost > 0:
		_change_credits(-credit_cost)
		result_deltas.append("-%d 信用" % credit_cost)
	if not item_cost.is_empty() and not _take_items(item_cost, item_count, ctx, system):
		summary = "物资扣除失败，未执行。"
		return
	if not item_cost.is_empty():
		result_deltas.append("-%s ×%d" % [String(LootCatalog.item_def(item_cost).get("name", item_cost)), item_count])
	for iid: Variant in extra_cost:
		var need_id := String(iid)
		var need_count: int = maxi(1, int(extra_cost[iid]))
		if not _take_items(need_id, need_count, ctx, system):
			summary = "物资扣除失败，未执行。"
			return
		result_deltas.append("-%s ×%d" % [String(LootCatalog.item_def(need_id).get("name", need_id)), need_count])

	# 交易选项可重复执行（不写 used_options）；交易员是随库存/信用现算的常驻伪剧本，整通电话都不写一次性标记。
	if action != "trade" and target_call != PhoneCatalog.TRADER_CALL_ID:
		phone.used_options[system.used_key(target_call, target_node, _option_id)] = true
	var say_text := String(opt.get("say", ""))
	if say_text.is_empty():
		say_text = String(opt.get("text", ""))
	phone.append_player_choice(say_text)
	_apply_effects(opt.get("effects", {}), phone, id_contact, ctx)

	# 交易动作（电话交易员）：即时结清、可重复、不办结，留在当前页面按最新库存/信用重算选项。
	if action == "trade":
		if result_deltas.is_empty():
			summary = "没有成交。"
			return
		phone.add_transcript("成交", "、".join(result_deltas), "system")
		summary = "成交  （%s）" % "、".join(result_deltas)
		applied = true
		phone.notify_changed()
		return

	# 功能动作：从马站长问活菜单跳到对应主线剧本（当前会话延续，不办结、不写 completed）
	if action == "open_call":
		var next_call := String(opt.get("target_call", ""))
		if system.is_call_open(next_call) and not system.node_def(next_call, system.start_node_for(system.call_def(next_call))).is_empty():
			var next_def := system.call_def(next_call)
			var next_contact := String(next_def.get("contact", id_contact))
			var speaker_next := String(system.contact_def(next_contact).get("name", next_contact))
			var next_start := system.start_node_for(next_def)
			phone.connect_to_node(next_call, next_contact, next_start, speaker_next, system.node_text(next_call, next_start), ctx, false)
			applied = true
			phone.notify_changed()
		return

	# 功能动作：由大厅电话接取主线任务（走原 OperationsCommand，0 回合，写回委托追踪）
	if action == "accept_task":
		var task_id := String(opt.get("task", ""))
		send_command(OperationsCommand.new("accept", task_id))
		var ops_after := get_model(OperationsModel) as OperationsModel
		if ops_after == null or not (task_id in ops_after.accepted):
			summary = "工作暂时未能接取。"
			return
		var task_title := String(OperationsCatalog.task(task_id).get("title", task_id))
		result_deltas.append("已接下工作「%s」" % task_title)
		summary = "已接取 · %s" % task_title

	# 纯收起不办结（例如主线派活选「再想想」：不写 completed，之后仍可回拨或等来电网派活）
	if action == "close":
		phone.clear_session()
		applied = true
		phone.notify_changed()
		send_command(TriggerPhoneCallCommand.new("", "", ctx))
		return
	if action == "promise":
		_make_promise(opt, phone, system, id_contact, target_call, ctx)
		return
	if (action == "goto" or action == "accept_task") and not String(opt.get("goto", "")).is_empty():
		var next_node := String(opt["goto"])
		if not system.node_def(target_call, next_node).is_empty():
			if opt.has("outcome"):
				phone.pending_outcome = String(opt["outcome"])
			var speaker := String(system.contact_def(id_contact).get("name", id_contact))
			phone.advance_to_node(next_node, speaker, system.node_text(target_call, next_node))
			if not result_deltas.is_empty():
				phone.add_transcript("代价与结果", "、".join(result_deltas), "system")
			applied = true
			phone.notify_changed()
			return

	_finish(phone, system, target_call, id_contact, String(opt.get("outcome", phone.pending_outcome)), ctx)


func _finish(phone: PhoneModel, system: PhoneSystem, target_call: String, id_contact: String, end_outcome: String, ctx: String) -> void:
	var is_promise_pseudo := system.is_promise_call(target_call)
	# 常驻伪剧本：马站长问活 / 电话交易员。挂断不写 completed、不记历史、不计帮人次数，可反复拨通。
	var is_checkin := target_call == PhoneCatalog.FOREMAN_CHECKIN_ID
	var is_trade := target_call == PhoneCatalog.TRADER_CALL_ID
	if is_promise_pseudo:
		if end_outcome != "promised":
			phone.promises.erase(id_contact)
			phone.completed[target_call] = end_outcome
	elif not is_checkin and not is_trade:
		phone.completed[target_call] = end_outcome
	var is_main_dispatch := target_call in PhoneCatalog.MAIN_CALL_ORDER or target_call == PhoneCatalog.FINAL_CALL_ID
	if end_outcome == "success" and not is_checkin and not is_trade and not is_main_dispatch:
		# 宏愿「让世界少一些遗憾」：每次真正帮人接住难处，计数 +1（派活电话与终局自我节点不计）。
		phone.eased_regrets += 1
	var idx := phone.inbox_index_for_call(target_call)
	if idx >= 0:
		phone.inbox.remove_at(idx)
	if end_outcome != "promised" or not is_promise_pseudo:
		if not is_trade:
			phone.push_history(target_call, id_contact, end_outcome, String(system.call_def(target_call).get("title", "电话")))
	if summary.is_empty():
		if is_trade:
			summary = "%s · 已挂断" % String(system.contact_def(id_contact).get("name", id_contact))
		else:
			var outcome_words := {"success": "已协助解决", "partial": "部分解决", "failed": "未能谈拢", "promised": "约定了后续"}
			var outcome_word := String(outcome_words.get(end_outcome, "已结束"))
			summary = "%s · %s" % [String(system.contact_def(id_contact).get("name", id_contact)), outcome_word]
	phone.clear_session()
	for i: int in range(phone.queue.size() - 1, -1, -1):
		if String(phone.queue[i].get("call_id", "")) == target_call:
			phone.queue.remove_at(i)
	applied = true
	finished = true
	outcome = end_outcome
	phone.notify_changed()
	send_event(PhoneCallFinishedEvent.create(target_call, id_contact, end_outcome, summary))
	send_event(BattleLogEvent.create("电话 · %s" % summary, "phone"))
	# 队列里还有当前场景的等待来电 → 接着响下一通
	send_command(TriggerPhoneCallCommand.new("", "", ctx))
	# 终局来电挂断后发出一次性请求事件，由大厅播放开放式过场（不解除主角遗憾、不弹通关结算）
	if target_call == PhoneCatalog.FINAL_CALL_ID:
		send_event(OpenEndingRequestedEvent.new())


func _make_promise(opt: Dictionary, phone: PhoneModel, system: PhoneSystem, id_contact: String, source_call: String, ctx: String) -> void:
	var raw_p: Variant = opt.get("promise", {})
	if not (raw_p is Dictionary):
		_finish(phone, system, source_call, id_contact, "failed", ctx)
		return
	var p: Dictionary = raw_p
	var item_id := String(p.get("item", ""))
	if item_id.is_empty():
		_finish(phone, system, source_call, id_contact, "failed", ctx)
		return
	var count: int = maxi(1, int(p.get("count", 1)))
	phone.promises[id_contact] = {
		"item": item_id,
		"count": count,
		"credits": maxi(0, int(p.get("credits", 0))),
		"note": String(p.get("note", "")),
		"source_call": source_call,
	}
	var item_name := String(LootCatalog.item_def(item_id).get("name", item_id))
	summary = "已记下承诺：给 %s 捎 %s ×%d（通讯录回拨交付）" % [
		String(system.contact_def(id_contact).get("name", id_contact)), item_name, count]
	_finish(phone, system, source_call, id_contact, "promised", ctx)


func _apply_effects(raw: Variant, phone: PhoneModel, id_contact: String, ctx: String) -> void:
	if not (raw is Dictionary):
		return
	var fx: Dictionary = raw
	var credit_delta := int(fx.get("credits", 0))
	if credit_delta != 0:
		_change_credits(credit_delta)
		result_deltas.append("%+d 信用" % credit_delta)
	var trust_delta := int(fx.get("trust", 0))
	if trust_delta != 0:
		phone.add_trust(id_contact, trust_delta)
		result_deltas.append("信任 %+d" % trust_delta)
	var other_contact := String(fx.get("other_contact", ""))
	var other_trust := int(fx.get("other_trust", 0))
	if not other_contact.is_empty() and other_trust != 0:
		phone.add_trust(other_contact, other_trust)
	var give_id := String(fx.get("give", ""))
	if not give_id.is_empty() and _give_item(give_id, ctx):
		result_deltas.append("获得 %s" % String(LootCatalog.item_def(give_id).get("name", give_id)))
	var flag := String(fx.get("set_flag", ""))
	if not flag.is_empty():
		phone.flags[flag] = true
	var clear_flag := String(fx.get("clear_flag", ""))
	if not clear_flag.is_empty():
		phone.flags.erase(clear_flag)
	var raw_flags: Variant = fx.get("set_flags", [])
	if raw_flags is Array:
		for entry: Variant in raw_flags:
			var f := String(entry)
			if not f.is_empty():
				phone.flags[f] = true
	# 以下战斗收益仅在局内未结算时生效；绝不改变当前回合 turn
	var battle := get_model(BattleModel) as BattleModel
	if battle != null and battle.in_raid() and battle.report.is_empty():
		var heal := int(fx.get("heal", 0))
		if heal != 0:
			battle.set_player_hp(battle.player_hp + heal)
			result_deltas.append("生命 %+d" % heal)
		var energy := int(fx.get("energy", 0))
		if energy != 0:
			battle.set_energy(battle.energy + energy)
			result_deltas.append("能量 %+d" % energy)
		var turns := int(fx.get("turns", 0))
		if turns != 0:
			battle.add_turn_limit(turns)
			result_deltas.append("时限 %+d" % turns)
		var raid_flag := String(fx.get("raid_flag", ""))
		if not raid_flag.is_empty():
			battle.set_flag(raid_flag, true)


func _change_credits(delta: int) -> void:
	var ops := get_model(OperationsModel) as OperationsModel
	if ops == null:
		return
	ops.credits = maxi(0, ops.credits + delta)
	ops.notify_changed()


func _give_item(def_id: String, ctx: String) -> bool:
	var inventory := get_system(InventorySystem) as InventorySystem
	var loot := get_model(LootModel) as LootModel
	var bag := get_model(BackpackModel) as BackpackModel
	if inventory == null or loot == null or bag == null:
		return false
	if inventory.auto_place(bag, {"uid": loot.new_uid(), "def_id": def_id}):
		return true
	if ctx == PhoneCatalog.SCOPE_HUB:
		var stash := get_model(StashModel) as StashModel
		if stash != null and inventory.auto_place(stash, {"uid": loot.new_uid(), "def_id": def_id}):
			return true
	return false


func _take_items(def_id: String, count: int, ctx: String, system: PhoneSystem) -> bool:
	var battle := get_model(BattleModel) as BattleModel
	var bag := get_model(BackpackModel) as BackpackModel
	var remaining := count
	for grid: GridModel in system.item_sources(ctx):
		for item: Dictionary in grid.get_items():
			if remaining <= 0:
				break
			if String(item.get("def_id", "")) == def_id:
				var uid := int(item.get("uid", -1))
				if grid.remove_by_uid(uid).is_empty():
					continue
				if grid == bag and battle != null:
					battle.remove_loadout_by_uid(uid)
				remaining -= 1
	return remaining == 0
