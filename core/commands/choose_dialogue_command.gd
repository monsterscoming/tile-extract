class_name ChooseDialogueCommand
extends GxCommand
## 意图：在当前对话节点选择一个选项（只能选当前可见选项；伪造 / 已失效的选项直接忽略）。
## 0 回合、世界静止——唯一例外是 trade：关对话后转交原 TradeNeutralCommand（仍 1 回合、仍进敌方阶段、仍受 stock 限制）；
## 表现层看到 traded == true 时需走 _after_player_action() 推进敌方阶段。
## 动作：goto / end / deliver（扣 1 件道具 + 完成委托 + 发信用）/ accept_task / give / set_flag / trade。
## 交付查持有：背包优先，其次安全箱；交付成功后委托直接「已完成」并结算（不走撤离结算）。
var option_id: String
var applied := false
var traded := false
var reason: String = ""


func _init(id: String) -> void:
	option_id = id


func _on_execute() -> void:
	var battle := get_model(BattleModel) as BattleModel
	var dmodel := get_model(DialogueModel) as DialogueModel
	var system := get_system(DialogueSystem) as DialogueSystem
	if battle == null or dmodel == null or system == null or not dmodel.active:
		return
	var neutral: Dictionary = battle.neutral_by_id(dmodel.npc_id)
	if neutral.is_empty():
		reason = "对方已经不在场。"
		_mark_read(dmodel)
		_end(dmodel)
		return
	var opt: Dictionary = system.find_option(dmodel.dialog_id, dmodel.node_id, option_id, neutral)
	if opt.is_empty():
		return
	var action := String(opt.get("action", ""))
	if action.is_empty():
		action = "goto" if opt.has("goto") else "end"
	match action:
		"deliver":
			if not _deliver(opt, system):
				reason = "交付未成立。"
				return
		"accept_task":
			if not _accept(opt):
				reason = "现在无法接取。"
				return
		"give":
			if not _give(opt):
				reason = "背包放不下。"
				return
		"set_flag":
			var flag := String(opt.get("flag", ""))
			if not flag.is_empty():
				battle.set_flag(flag, true)
		"trade":
			# 先关对话，再执行原交易命令（同一命令、同一 1 回合、同一 stock、同一"交易不激怒"）
			var npc_id := dmodel.npc_id
			_mark_read(dmodel)
			_end(dmodel, false)
			send_command(TradeNeutralCommand.new(npc_id))
			traded = true
			applied = true
			dmodel.notify_changed()
			return
		"end":
			_mark_read(dmodel)
			_end(dmodel)
			applied = true
			return
	_mark_read(dmodel)
	var goto_id := String(opt.get("goto", ""))
	var dialog_def := DialogueCatalog.dialogue(dmodel.dialog_id)
	if action != "end" and not goto_id.is_empty() and not system.node(dialog_def, goto_id).is_empty():
		dmodel.node_id = goto_id
		applied = true
		dmodel.notify_changed()
		return
	_end(dmodel)
	applied = true


func _mark_read(dmodel: DialogueModel) -> void:
	dmodel.read[dmodel.read_key(dmodel.dialog_id, dmodel.node_id, option_id)] = true


func _end(dmodel: DialogueModel, notify: bool = true) -> void:
	dmodel.active = false
	dmodel.npc_id = -1
	dmodel.node_id = ""
	if notify:
		dmodel.notify_changed()


## 交付任务道具：扣 1 件（背包优先，其次安全箱）→ 委托进度 = target → 记入已完成 → 发信用 → 日志。
func _deliver(opt: Dictionary, system: DialogueSystem) -> bool:
	var ops := get_model(OperationsModel) as OperationsModel
	var battle := get_model(BattleModel) as BattleModel
	var backpack := get_model(BackpackModel) as BackpackModel
	var vault := get_model(VaultModel) as VaultModel
	var task_id := String(opt.get("task", ""))
	var item := String(opt.get("item", ""))
	if ops == null or battle == null or backpack == null or vault == null:
		return false
	if not system.deliver_ok(task_id, item):
		return false
	var uid := -1
	var in_vault := false
	for entry: Dictionary in backpack.get_items():
		if String(entry.get("def_id", "")) == item:
			uid = int(entry.get("uid", -1))
			break
	if uid < 0:
		for entry: Dictionary in vault.get_items():
			if String(entry.get("def_id", "")) == item:
				uid = int(entry.get("uid", -1))
				in_vault = true
				break
	if uid < 0:
		return false
	if in_vault:
		vault.remove_by_uid(uid)
	else:
		backpack.remove_by_uid(uid)
		battle.remove_loadout_by_uid(uid)
	var def: Dictionary = OperationsCatalog.task(task_id)
	ops.progress[task_id] = int(def.get("target", 1))
	if not task_id in ops.claimed:
		ops.claimed.append(task_id)
	var reward := int(def.get("reward", 0))
	ops.credits += reward
	if ops.tracked == task_id:
		ops.tracked = ""
	ops.notify_changed()
	var item_name := String(LootCatalog.item_def(item).get("name", item))
	send_event(BattleLogEvent.create("委托完成 · %s：交出【%s】，报酬 +%d 信用" % [String(def.get("title", task_id)), item_name, reward], "task"))
	return true


func _accept(opt: Dictionary) -> bool:
	var ops := get_model(OperationsModel) as OperationsModel
	var task_id := String(opt.get("task", ""))
	if ops == null or task_id.is_empty() or ops.status(task_id) != "可接取":
		return false
	ops.accepted.append(task_id)
	ops.tracked = task_id
	ops.notify_changed()
	send_event(BattleLogEvent.create("接取委托 · %s" % String(OperationsCatalog.task(task_id).get("title", task_id)), "task"))
	return true


func _give(opt: Dictionary) -> bool:
	var backpack := get_model(BackpackModel) as BackpackModel
	var loot := get_model(LootModel) as LootModel
	var inventory := get_system(InventorySystem) as InventorySystem
	var item := String(opt.get("item", ""))
	if backpack == null or loot == null or inventory == null or item.is_empty():
		return false
	return inventory.auto_place(backpack, {"uid": loot.new_uid(), "def_id": item})
