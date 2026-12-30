extends SceneTree
const Schema := preload("res://core/utilities/profile_schema.gd")
## 电话交易员「信托商店·老周」（trader_trade）：
## 1) 通讯录 8 位常驻联系人含 trader，大厅可拨通、局内接不通；trader_trade 是常驻动态伪剧本（不进 CALLS）；
## 2) 回收：按 TraderCatalog.sell_price 折价换信用，扣物顺序 背包 → 仓库 → 保险箱，可重复卖同一种，0 回合；
## 3) 信用求购：装备（四槽各 3 件）与常备物资，扣信用入背包，信用不足灰置并写明原因；
## 4) 以物换物：交齐多件材料直接换装备（不花信用），缺件灰置并写明原因；
## 5) 交易即时结清、可重复：不写 used_options / completed / history、不计 eased_regrets；挂断也不办结，可反复拨通；
## 6) 存档 schema 接受 trader 节点、交易员通话不存续接；真实大厅场景通讯录可点通交易员并看到柜台菜单。

var a := GameArchitecture.new()
var failed := 0
var _bag: BackpackModel
var _stash: StashModel
var _vault: VaultModel
var _ops: OperationsModel
var _pm: PhoneModel
var _ps: PhoneSystem
var _loot: LootModel
var _battle: BattleModel
var _uid := 9000


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, message: String) -> void:
	if not value:
		failed += 1
		print("FAIL: ", message)


func _next_uid() -> int:
	_uid += 1
	return _uid


func _run() -> void:
	a.initialize()
	_bag = a.get_model(BackpackModel) as BackpackModel
	_stash = a.get_model(StashModel) as StashModel
	_vault = a.get_model(VaultModel) as VaultModel
	_ops = a.get_model(OperationsModel) as OperationsModel
	_pm = a.get_model(PhoneModel) as PhoneModel
	_ps = a.get_system(PhoneSystem) as PhoneSystem
	_loot = a.get_model(LootModel) as LootModel
	_battle = a.get_model(BattleModel) as BattleModel
	_test_catalog()
	_test_sell()
	_test_buy()
	_test_barter()
	_test_end_and_schema()
	a.deinitialize()
	await _test_hub_scene()
	print("TRADER: all passed" if failed == 0 else "TRADER: %d failures" % failed)
	quit(0 if failed == 0 else 1)


func _reset(credits: int = 100) -> void:
	GxWriteGuard.begin()
	_bag.clear()
	_stash.clear()
	_vault.clear()
	_pm.clear_session()
	_pm.queue.clear()
	_pm.inbox.clear()
	_pm.completed.clear()
	_pm.promises.clear()
	_pm.flags.clear()
	_pm.used_options.clear()
	_pm.history.clear()
	_pm.eased_regrets = 0
	_ops.credits = credits
	_pm.notify_changed()
	GxWriteGuard.end()


func _add(grid: GridModel, def_id: String, x: int = 0, y: int = 0) -> int:
	var uid := _next_uid()
	GxWriteGuard.begin()
	grid.add_item({"uid": uid, "def_id": def_id, "x": x, "y": y})
	GxWriteGuard.end()
	return uid


func _count_def(grid: GridModel, def_id: String) -> int:
	var n := 0
	for item: Dictionary in grid.get_items():
		if String(item.get("def_id", "")) == def_id:
			n += 1
	return n


func _opt_ids(call_id: String, node_id: String) -> Array[String]:
	var out: Array[String] = []
	for opt: Dictionary in _ps.options_for(call_id, node_id, PhoneCatalog.SCOPE_HUB):
		out.append(String(opt.get("option_id", "")))
	return out


func _opt(call_id: String, node_id: String, opt_id: String) -> Dictionary:
	for opt: Dictionary in _ps.options_for(call_id, node_id, PhoneCatalog.SCOPE_HUB):
		if String(opt.get("option_id", "")) == opt_id:
			return opt
	return {}


func _open_trader() -> void:
	a.send_command(OpenPhoneDirectoryCommand.new(PhoneCatalog.SCOPE_HUB))
	a.send_command(AnswerPhoneCommand.new("", PhoneCatalog.TRADER_CONTACT, PhoneCatalog.SCOPE_HUB))


func _choose(option_id: String) -> ChoosePhoneOptionCommand:
	var cmd := ChoosePhoneOptionCommand.new(option_id)
	a.send_command(cmd)
	return cmd


func _test_catalog() -> void:
	_check(PhoneCatalog.CONTACT_ORDER.size() == 8 and PhoneCatalog.CONTACT_ORDER.has(PhoneCatalog.TRADER_CONTACT),
		"通讯录 8 位常驻联系人含交易员 trader")
	var cdef := PhoneCatalog.contact(PhoneCatalog.TRADER_CONTACT)
	_check(String(cdef.get("name", "")) == "信托商店·老周" and String(cdef.get("glyph", "")) == "周"
		and int(cdef.get("default_trust", -1)) == 50, "交易员联系人：信托商店·老周 / 周 / 初始交情 50")
	_check(not PhoneCatalog.CALLS.has(PhoneCatalog.TRADER_CALL_ID) and PhoneCatalog.CALLS.size() == 14,
		"trader_trade 是动态伪剧本，不进 CALLS 正式剧本表")
	var def := _ps.call_def(PhoneCatalog.TRADER_CALL_ID)
	var nodes: Dictionary = def.get("nodes", {})
	var all_nodes := ["root", "sell", "gear_menu", "gear_weapon", "gear_armor", "gear_core", "gear_pack", "stock", "barter"]
	var nodes_ok := String(def.get("contact", "")) == PhoneCatalog.TRADER_CONTACT \
		and String(def.get("scope", "")) == PhoneCatalog.SCOPE_HUB and String(def.get("start", "")) == "root"
	for node_id: String in all_nodes:
		if not nodes.has(node_id):
			nodes_ok = false
	_check(nodes_ok, "trader_trade 伪剧本：联系人 trader / 大厅 scope / 起节点 root / 9 个节点齐全")
	_check(_ps.is_call_open(PhoneCatalog.TRADER_CALL_ID), "trader_trade 始终可接（未办结概念）")
	_check(_ps.actionable_call_for_contact(PhoneCatalog.TRADER_CONTACT, PhoneCatalog.SCOPE_HUB) == PhoneCatalog.TRADER_CALL_ID,
		"大厅通讯录点交易员 → 拨通 trader_trade")
	_check(_ps.actionable_call_for_contact(PhoneCatalog.TRADER_CONTACT, PhoneCatalog.SCOPE_RAID) == "",
		"局内通讯录接不通交易员（回大厅再拨）")
	# 占位定价
	_check(TraderCatalog.sell_price("ration") == 30 and TraderCatalog.sell_price("ap_mag") == 66
		and TraderCatalog.sell_price("copper_wire") == 15 and TraderCatalog.sell_price("kings_crown") == 900,
		"回收价 = 物品价值 × 0.6 向下取整")
	_check(TraderCatalog.sell_price("kit_blue") == 180 and TraderCatalog.sell_price("kit_orange") == 228
		and TraderCatalog.sell_price("kit_pack_heavy") == 204, "装备按柜台价 × 0.6 回收")
	_check(TraderCatalog.sell_price("no_such_item") == 0, "未知物品不可回收")
	_check(TraderCatalog.buy_price("kit_orange") == 380 and TraderCatalog.buy_price("ration") == 100
		and TraderCatalog.buy_price("medkit") == 240, "柜台价：装备按 GEAR_PRICES，物资按价值 × 2")
	_check(TraderCatalog.STOCK.size() == 5 and TraderCatalog.BARTER.size() == 4, "柜台常备 5 种物资、4 条以物换物配方")


func _test_sell() -> void:
	_reset(100)
	# 军粮 ×2（背包 1 + 仓库 1）、铜线（保险箱）、破甲弹（仓库）
	_add(_bag, "ration", 0, 0)
	_add(_stash, "ration", 0, 0)
	_add(_vault, "copper_wire", 0, 0)
	_add(_stash, "ap_mag", 0, 1)
	_open_trader()
	_check(_pm.state == PhoneModel.STATE_ACTIVE and _pm.call_id == PhoneCatalog.TRADER_CALL_ID
		and _pm.contact_id == PhoneCatalog.TRADER_CONTACT and _pm.node_id == "root" and _pm.origin == PhoneCatalog.SCOPE_HUB,
		"大厅通讯录拨通交易员：停在 root / origin hub")
	_check(not _pm.transcript.is_empty() and String(_pm.transcript[0].get("speaker", "")) == "信托商店·老周",
		"接通后首条对白由老周说出")
	var root_ids := _opt_ids(PhoneCatalog.TRADER_CALL_ID, "root")
	_check(root_ids == ["to_sell", "to_gear", "to_stock", "to_barter", "end"], "柜台 root 菜单齐全：%s" % str(root_ids))
	for opt: Dictionary in _ps.options_for(PhoneCatalog.TRADER_CALL_ID, "root", PhoneCatalog.SCOPE_HUB):
		_check(not bool(opt.get("disabled", true)), "柜台菜单项可点：%s" % String(opt.get("option_id", "")))
	var go := _choose("to_sell")
	_check(go.applied and not go.finished and _pm.node_id == "sell", "进入回收页（不办结）")
	var sell_ids := _opt_ids(PhoneCatalog.TRADER_CALL_ID, "sell")
	_check(sell_ids.has("sell_ration") and sell_ids.has("sell_copper_wire") and sell_ids.has("sell_ap_mag")
		and sell_ids.has("back"), "回收清单按持有物列出：%s" % str(sell_ids))
	var ration_opt := _opt(PhoneCatalog.TRADER_CALL_ID, "sell", "sell_ration")
	_check(String(ration_opt.get("text", "")).contains("回收 军粮 ×1") and String(ration_opt.get("text", "")).contains("+30 信用")
		and String(ration_opt.get("text", "")).contains("持有 2"), "回收项文案：%s" % String(ration_opt.get("text", "")))
	_check(not bool(ration_opt.get("disabled", true)), "有库存时回收项可点")
	# 第一次回收军粮：先扣背包（仓库那份保留）
	var s1 := _choose("sell_ration")
	_check(s1.applied and not s1.finished and s1.summary.contains("成交"), "回收军粮成功并给出成交提示：%s" % s1.summary)
	_check(_ops.credits == 130, "回收军粮 +30 信用 → 130（实际 %d）" % _ops.credits)
	_check(_count_def(_bag, "ration") == 0 and _count_def(_stash, "ration") == 1, "扣物顺序：先扣背包，仓库那份保留")
	_check(_pm.state == PhoneModel.STATE_ACTIVE and _pm.node_id == "sell", "回收后留在回收页继续挑")
	_check(_pm.used_options.is_empty() and not _pm.completed.has(PhoneCatalog.TRADER_CALL_ID)
		and _pm.history.is_empty() and _pm.eased_regrets == 0, "交易不写 used_options / completed / history，不计帮人次数")
	_check(_battle.turn == 0, "电话交易 0 回合")
	_check(String(_pm.transcript.back().get("speaker", "")) == "成交" and String(_pm.transcript.back().get("side", "")) == "system",
		"交易结果写入对话流（成交 / system）")
	# 第二次回收军粮：仓库那份被扣，清单里该物品消失
	var s2 := _choose("sell_ration")
	_check(s2.applied and _ops.credits == 160, "同一种物资可重复回收（仓库那份 +30 → 160，实际 %d）" % _ops.credits)
	_check(_count_def(_stash, "ration") == 0 and not _opt_ids(PhoneCatalog.TRADER_CALL_ID, "sell").has("sell_ration"),
		"仓库那份扣完后，回收清单不再列出军粮")
	# 保险箱里的铜线也能回收，信用 +15
	var s3 := _choose("sell_copper_wire")
	_check(s3.applied and _ops.credits == 175 and _count_def(_vault, "copper_wire") == 0,
		"保险箱物资同样可回收（铜线 +15 → 175，实际 %d）" % _ops.credits)
	var s4 := _choose("sell_ap_mag")
	_check(s4.applied and _ops.credits == 241 and _count_def(_stash, "ap_mag") == 0,
		"破甲弹回收 +66 → 241（实际 %d）" % _ops.credits)
	var back := _choose("back")
	_check(back.applied and not back.finished and _pm.node_id == "root", "回收页可回到柜台 root")


func _test_buy() -> void:
	_reset(1000)
	_open_trader()
	_choose("to_gear")
	_check(_pm.node_id == "gear_menu", "进入装备求购菜单")
	var menu_ids := _opt_ids(PhoneCatalog.TRADER_CALL_ID, "gear_menu")
	_check(menu_ids == ["gear_weapon", "gear_armor", "gear_core", "gear_pack", "back"], "装备菜单按四槽分页：%s" % str(menu_ids))
	_choose("gear_weapon")
	_check(_pm.node_id == "gear_weapon", "进入主武器货架")
	var weapon_ids := _opt_ids(PhoneCatalog.TRADER_CALL_ID, "gear_weapon")
	_check(weapon_ids.has("buy_kit_blue") and weapon_ids.has("buy_kit_orange") and weapon_ids.has("buy_kit_purple")
		and weapon_ids.has("back"), "主武器货架 3 件 + 返回：%s" % str(weapon_ids))
	var orange := _opt(PhoneCatalog.TRADER_CALL_ID, "gear_weapon", "buy_kit_orange")
	_check(String(orange.get("text", "")).contains("熔芯战锤") and String(orange.get("text", "")).contains("-380 信用")
		and not bool(orange.get("disabled", true)), "装备文案含名称 / 信用价 / 描述：%s" % String(orange.get("text", "")))
	var b1 := _choose("buy_kit_orange")
	_check(b1.applied and not b1.finished and b1.summary.contains("成交"), "信用换装备成交：%s" % b1.summary)
	_check(_ops.credits == 620 and _count_def(_bag, "kit_orange") == 1, "扣 380 信用 → 620，熔芯战锤进背包")
	_check(_pm.state == PhoneModel.STATE_ACTIVE and _pm.node_id == "gear_weapon" and _pm.used_options.is_empty(),
		"买完留在货架、不写 used_options")
	var b2 := _choose("buy_kit_orange")
	_check(b2.applied and _ops.credits == 240 and _count_def(_bag, "kit_orange") == 2, "同一件装备可重复购买（620 → 240）")
	var poor := _opt(PhoneCatalog.TRADER_CALL_ID, "gear_weapon", "buy_kit_orange")
	_check(bool(poor.get("disabled", false)) and String(poor.get("reason", "")) == "信用不足（需 380）",
		"余额 240 时 380 的装备灰置并写明原因：%s" % String(poor.get("reason", "")))
	var short_cmd := _choose("buy_kit_orange")
	_check(not short_cmd.applied and _ops.credits == 240 and _count_def(_bag, "kit_orange") == 2, "信用不足时拒绝且不扣款")
	_choose("back")
	_check(_pm.node_id == "gear_menu", "货架返回装备菜单")
	_choose("back")
	_check(_pm.node_id == "root", "装备菜单返回柜台 root")
	# 求购常用物资
	_choose("to_stock")
	_check(_pm.node_id == "stock", "进入常用物资货架")
	var stock_ids := _opt_ids(PhoneCatalog.TRADER_CALL_ID, "stock")
	_check(stock_ids.has("stock_ration") and stock_ids.has("stock_tape") and stock_ids.has("stock_medkit")
		and stock_ids.has("back"), "常备物资货架 5 种 + 返回：%s" % str(stock_ids))
	var st := _choose("stock_ration")
	_check(st.applied and _ops.credits == 140 and _count_def(_bag, "ration") == 1, "买军粮 -100 信用 → 140，军粮进背包")
	GxWriteGuard.begin()
	_ops.credits = 20
	GxWriteGuard.end()
	var poor_stock := _opt(PhoneCatalog.TRADER_CALL_ID, "stock", "stock_ration")
	_check(bool(poor_stock.get("disabled", false)) and String(poor_stock.get("reason", "")) == "信用不足（需 100）",
		"余额 20 时军粮（需 100）灰置：%s" % String(poor_stock.get("reason", "")))
	# 信用不足时求购装备也可从 root 进去看到灰置：直接重置信用复查四槽其余货架存在
	_choose("back")
	_check(_pm.node_id == "root", "物资货架返回柜台 root")


func _test_barter() -> void:
	_reset(5)
	# 螺栓 1 个 + 弹簧 2 个（仓库里），缺 1 个螺栓
	_add(_stash, "bolt", 0, 0)
	_add(_stash, "spring", 1, 0)
	_add(_stash, "spring", 2, 0)
	_open_trader()
	_choose("to_barter")
	_check(_pm.node_id == "barter", "进入以物换物页")
	var barter_ids := _opt_ids(PhoneCatalog.TRADER_CALL_ID, "barter")
	_check(barter_ids.has("barter_kit_blue") and barter_ids.has("barter_kit_plate")
		and barter_ids.has("barter_kit_resonance") and barter_ids.has("barter_kit_pack_light") and barter_ids.has("back"),
		"以物换物配方 4 条 + 返回：%s" % str(barter_ids))
	var blue_opt := _opt(PhoneCatalog.TRADER_CALL_ID, "barter", "barter_kit_blue")
	_check(String(blue_opt.get("text", "")) == "换 折锋阔剑：交 螺栓×2 + 弹簧×2",
		"换物文案列出目标与材料：%s" % String(blue_opt.get("text", "")))
	_check(bool(blue_opt.get("disabled", false)) and String(blue_opt.get("reason", "")) == "缺少 螺栓（1/2）",
		"缺件时灰置并写明缺什么：%s" % String(blue_opt.get("reason", "")))
	var plate_opt := _opt(PhoneCatalog.TRADER_CALL_ID, "barter", "barter_kit_plate")
	_check(bool(plate_opt.get("disabled", false)) and String(plate_opt.get("reason", "")).contains("缺少 布片（0/4）"),
		"多材料配方逐项校验：%s" % String(plate_opt.get("reason", "")))
	var refused := _choose("barter_kit_blue")
	_check(not refused.applied and _count_def(_stash, "bolt") == 1 and _ops.credits == 5, "缺件时拒绝且材料 / 信用不动")
	# 补上第二个螺栓 → 可换
	_add(_stash, "bolt", 3, 0)
	_check(not bool(_opt(PhoneCatalog.TRADER_CALL_ID, "barter", "barter_kit_blue").get("disabled", true)),
		"补齐材料后换物项可点")
	var trade := _choose("barter_kit_blue")
	_check(trade.applied and not trade.finished and trade.summary.contains("成交"), "以物换物成交：%s" % trade.summary)
	_check(_count_def(_stash, "bolt") == 0 and _count_def(_stash, "spring") == 0, "扣掉 螺栓×2 与 弹簧×2")
	_check(_count_def(_bag, "kit_blue") == 1, "换到的折锋阔剑进背包")
	_check(_ops.credits == 5, "以物换物不花信用（仍 5）")
	_check(trade.result_deltas.has("-螺栓 ×2") and trade.result_deltas.has("-弹簧 ×2") and trade.result_deltas.has("获得 折锋阔剑"),
		"成交明细列出扣材料与获得装备：%s" % str(trade.result_deltas))
	_check(_pm.state == PhoneModel.STATE_ACTIVE and _pm.node_id == "barter", "换完留在换物页")
	_check(bool(_opt(PhoneCatalog.TRADER_CALL_ID, "barter", "barter_kit_blue").get("disabled", true)),
		"材料用完后换物项重新灰置")
	_check(_pm.used_options.is_empty() and _pm.completed.is_empty() and _pm.history.is_empty(),
		"换物同样不写 used_options / completed / history")


func _test_end_and_schema() -> void:
	_reset(100)
	_add(_bag, "ration", 0, 0)
	_open_trader()
	_choose("to_sell")
	_choose("sell_ration")
	_choose("back")
	_check(_pm.node_id == "root", "回收后回柜台再挂断")
	var end_cmd := _choose("end")
	_check(end_cmd.finished and end_cmd.outcome == "success" and _pm.state == PhoneModel.STATE_IDLE,
		"交易员菜单「挂了」挂断：finished / outcome success / 回 idle")
	_check(not _pm.completed.has(PhoneCatalog.TRADER_CALL_ID) and _pm.history.is_empty() and _pm.eased_regrets == 0,
		"挂断不办结、不记历史、不计帮人次数")
	_check(end_cmd.summary.contains("已挂断"), "挂断提示：%s" % end_cmd.summary)
	# 可反复拨通
	_open_trader()
	_check(_pm.state == PhoneModel.STATE_ACTIVE and _pm.call_id == PhoneCatalog.TRADER_CALL_ID and _pm.node_id == "root",
		"挂断后再次拨通交易员仍回到 root")
	# 中途挂断（ClosePhoneCommand）也不写 completed
	a.send_command(ClosePhoneCommand.new())
	_check(_pm.state == PhoneModel.STATE_IDLE and not _pm.completed.has(PhoneCatalog.TRADER_CALL_ID) and _pm.history.is_empty(),
		"通话中直接挂断不写 completed / history")
	# 存档 schema：接受 trader 伪剧本节点，拒绝未知节点
	var ok_entry := {"call_id": PhoneCatalog.TRADER_CALL_ID, "contact_id": PhoneCatalog.TRADER_CONTACT, "node_id": "sell", "title": "信托商店 · 回收与换购"}
	_check(Schema._entry_ok(ok_entry, "inbox"), "存档 schema 接受未接箱里的 trader 节点 sell")
	var bad_entry := ok_entry.duplicate(true)
	bad_entry["node_id"] = "nowhere"
	_check(not Schema._entry_ok(bad_entry, "inbox"), "存档 schema 拒绝 trader 未知节点")
	_check(Schema._entry_ok({"call_id": PhoneCatalog.TRADER_CALL_ID, "contact_id": PhoneCatalog.TRADER_CONTACT, "node_id": "barter"}, "resume"),
		"存档 schema 认识 trader 续接（实际不持久化交易员续接）")
	# 交易员挂断后未接箱不留残余
	_open_trader()
	_choose("to_sell")
	_choose("back")
	_choose("end")
	_check(_pm.inbox.is_empty() and _pm.state == PhoneModel.STATE_IDLE, "交易员挂断后未接箱不留残余")


func _frames(n: int = 3) -> void:
	for i: int in range(n):
		await process_frame


func _test_hub_scene() -> void:
	var arch := GameArchitecture.get_instance()
	change_scene_to_file("res://scenes/main.tscn")
	await _frames(6)
	var main := current_scene
	if main == null:
		_check(false, "进入大厅场景")
		return
	main.set("_hub_phone_fired", true)
	main.set("_hub_phone_delay", 999.0)
	var pm := arch.get_model(PhoneModel) as PhoneModel
	var ops := arch.get_model(OperationsModel) as OperationsModel
	var bag := arch.get_model(BackpackModel) as BackpackModel
	var loot := arch.get_model(LootModel) as LootModel
	GxWriteGuard.begin()
	pm.clear_session()
	pm.queue.clear()
	pm.inbox.clear()
	pm.completed.clear()
	pm.promises.clear()
	pm.flags.clear()
	pm.used_options.clear()
	pm.history.clear()
	pm.eased_regrets = 0
	bag.clear()
	ops.credits = 500
	bag.add_item({"uid": loot.new_uid(), "def_id": "ration", "x": 0, "y": 0})
	pm.notify_changed()
	GxWriteGuard.end()
	arch.send_command(OpenPhoneDirectoryCommand.new(PhoneCatalog.SCOPE_HUB))
	main.call("_refresh_phone_ui")
	await _frames(2)
	var layer := main.get("_phone_layer") as PhoneLayer
	if layer == null:
		_check(false, "大厅挂载 PhoneLayer")
		return
	var ids := layer.option_ids()
	var idx := ids.find("contact:" + PhoneCatalog.TRADER_CONTACT)
	_check(layer.mode() == "directory" and idx >= 0, "大厅电话簿列出交易员 contact:trader")
	if idx >= 0:
		var row_text := layer.option_text(idx)
		_check(row_text.contains("信托商店·老周") and row_text.contains("交易") and row_text.contains("回收物资")
			and not row_text.contains("✕"), "交易员行可点且标注交易：%s" % row_text)
	main.call("_phone_contact_chosen", PhoneCatalog.TRADER_CONTACT)
	await _frames(2)
	_check(pm.state == PhoneModel.STATE_ACTIVE and pm.call_id == PhoneCatalog.TRADER_CALL_ID, "大厅点交易员接通 trader_trade")
	_check(layer.mode() == "active" and layer.option_ids().has("to_sell") and layer.option_ids().has("to_gear")
		and layer.option_ids().has("to_stock") and layer.option_ids().has("to_barter"),
		"交易员柜台菜单出现在电话面板：%s" % str(layer.option_ids()))
	# 等解锁后通过场景接口选择「回收」页
	await create_timer(0.2).timeout
	main.call("_phone_choose", "to_sell")
	await _frames(2)
	_check(pm.node_id == "sell" and layer.option_ids().has("sell_ration"), "大厅点回收页进入并列出可回收军粮")
	main.queue_free()
	current_scene = null
	await _frames(2)
