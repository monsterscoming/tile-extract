extends SceneTree
## 电话系统测试（1993 云岭版）：
## 1) 叙事四拍结构硬锁 + 世界观年代审查 + 「主角具体遗憾不明说」文本审查；
## 2) 核心规则：0 回合、原子代价、承诺/借款/信任、未接箱续接、防刷与队列；
## 3) 主要任务由大厅电话接取（accept_task / 暂缓 close 不锁死 / foreman 回拨 open_call / 委托板主线按钮禁用，双轨指标不变）；
## 4) 终局来电解锁、OpenEndingRequestedEvent 与 EndingOverlay 开放式过场（含真实大厅场景走完回大厅）；
## 5) PhoneLayer 纯视图与真实战斗场景（响铃不挡走位、接通全锁停计时、事件触发电话）。

var a := GameArchitecture.new()
var failed := 0
var _battle: BattleModel
var _bag: BackpackModel
var _stash: StashModel
var _vault: VaultModel
var _ops: OperationsModel
var _pm: PhoneModel
var _ps: PhoneSystem
var _loot: LootModel
var _room: RaidRoom


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, message: String) -> void:
	if not value:
		failed += 1
		print("FAIL: ", message)


func _run() -> void:
	a.initialize()
	_battle = a.get_model(BattleModel) as BattleModel
	_bag = a.get_model(BackpackModel) as BackpackModel
	_stash = a.get_model(StashModel) as StashModel
	_vault = a.get_model(VaultModel) as VaultModel
	_ops = a.get_model(OperationsModel) as OperationsModel
	_pm = a.get_model(PhoneModel) as PhoneModel
	_ps = a.get_system(PhoneSystem) as PhoneSystem
	_loot = a.get_model(LootModel) as LootModel
	_room = _make_room()
	_test_catalog_structure()
	_test_core()
	_test_main_via_phone()
	_test_final_logic()
	await _test_layer()
	await _test_hub_scene()
	await _test_battle_scene()
	print("PHONE: all passed" if failed == 0 else "PHONE: %d failures" % failed)
	quit(0 if failed == 0 else 1)


func _ui_stack() -> int:
	var ui := root.get_node_or_null("UIManager")
	return int(ui.stack_size()) if ui != null else 0


func _frames(n: int = 3) -> void:
	for i: int in range(n):
		await process_frame


func _key(code: Key) -> void:
	var press := InputEventKey.new()
	press.keycode = code
	press.pressed = true
	root.push_input(press, true)
	var release := press.duplicate() as InputEventKey
	release.pressed = false
	root.push_input(release, true)
	await _frames(2)
	var deadline := Time.get_ticks_msec() + 3000
	while current_scene != null and Time.get_ticks_msec() < deadline:
		var bval: Variant = current_scene.get("_busy")
		if not (bval is bool and bool(bval)):
			break
		await process_frame


func _make_room() -> RaidRoom:
	var rows: Array[String] = ["##########"]
	for y: int in range(1, 7):
		var line := "#"
		for x: int in range(1, 9):
			line += "bop"[(x + y) % 3]
		line += "#"
		rows.append(line)
	rows.append("##########")
	var room := RaidRoom.new()
	room.title = "电话测试场"
	room.brief = "电话测试"
	room.terrain = "\n".join(rows)
	room.spawn = Vector2i(1, 6)
	room.exit_cell = Vector2i(8, 6)
	room.cache_cell = RaidRoom.OFF
	room.melee = RaidRoom.OFF
	room.crossbow = RaidRoom.OFF
	room.points = {}
	room.turn_limit = 40
	room.exit_turns = 3
	room.turn_pickups = 0
	return room


func _fresh_core(hub: bool = true, items: Array = []) -> void:
	GxWriteGuard.begin()
	_pm.clear_session()
	_pm.queue.clear()
	_pm.inbox.clear()
	_pm.history.clear()
	_pm.completed.clear()
	_pm.used_options.clear()
	_pm.flags.clear()
	_pm.promises.clear()
	_pm.raid_triggers_fired.clear()
	_pm.trust.clear()
	_pm.eased_regrets = 0
	_bag.clear()
	_stash.clear()
	_vault.clear()
	_ops.accepted.clear()
	_ops.accepted.append("signal")
	_ops.claimed.clear()
	_ops.progress.clear()
	_ops.tracked = "signal"
	for i: int in range(items.size()):
		var d: String = String(items[i])
		_bag.add_item({"uid": 100 + i, "def_id": d, "x": i % 6, "y": int(i / 6), "rotated": false})
	_ops.credits = 1000
	_battle.begin_level("电话测试", 10, 8)
	if not hub:
		_battle.configure_raid(_room, _bag.get_items())
		_battle.set_turn(7)
	GxWriteGuard.end()


func _dfs_beats(nodes: Dictionary, cur: String, next_req: int, visited: Dictionary) -> bool:
	if not nodes.has(cur):
		return false
	var key := "%s:%d" % [cur, next_req]
	if visited.has(key):
		return false
	visited[key] = true
	var nd: Dictionary = nodes[cur]
	var b := String(nd.get("beat", ""))
	var req := next_req
	if b == "起" and next_req <= 1:
		req = 2
	elif b == "承" and next_req == 2:
		req = 3
	elif b == "转" and next_req == 3:
		req = 4
	elif b == "合" and next_req == 4:
		return true
	var raw_opts: Variant = nd.get("options", [])
	if raw_opts is Array:
		for opt: Variant in raw_opts:
			if opt is Dictionary:
				var gid := String((opt as Dictionary).get("goto", ""))
				if not gid.is_empty() and _dfs_beats(nodes, gid, req, visited.duplicate()):
					return true
	return false


func _mark_reachable(nodes: Dictionary, cur: String, out: Dictionary) -> void:
	if out.has(cur) or not nodes.has(cur):
		return
	out[cur] = true
	for opt: Variant in nodes[cur].get("options", []):
		if opt is Dictionary:
			var gid := String((opt as Dictionary).get("goto", ""))
			if not gid.is_empty():
				_mark_reachable(nodes, gid, out)


func _test_catalog_structure() -> void:
	_check(PhoneCatalog.CONTACT_ORDER.size() == 8, "通讯录 8 位常驻联系人（含马站长与信托商店老周；终局陌生来电人另列）")
	_check(PhoneCatalog.CALLS.size() == 14, "CALLS 共 14 个正式剧本（2 主线 + 1 终局 + 6 日常解忧 + 1 借款回访 + 4 局内）")
	_check(String(PhoneCatalog.CORE_THEME.get("principle", "")) != "", "核心处世准则已入数据表")
	_check(OperationsCatalog.task("signal").get("metric", "") == "extract" and String(OperationsCatalog.task("signal").get("title", "")) == "去北岭接通老电话", "主线第一环年代文案落地且撤离 metric 未改（双轨）")

	var problems: Array[String] = []
	var reveal_leaks: Array[String] = []
	var forbidden_reveal := ["代号渡鸦", "07-渡鸦", "沉雾七号事故", "原来那天敲管子的一直是你", "求救母带", "莫启衡", "频段掐掉"]
	var forbidden_scifi := ["频段", "无人机", "第六区", "加密路由"]
	for call_id: String in PhoneCatalog.CALLS:
		var def := PhoneCatalog.call_def(call_id)
		var cid := String(def.get("contact", ""))
		var nodes: Dictionary = def.get("nodes", {})
		var start := String(def.get("start", "root"))
		if PhoneCatalog.contact(cid).is_empty() or nodes.is_empty() or not nodes.has(start):
			problems.append(call_id + ":start/contact")
			continue
		var reach := {}
		_mark_reachable(nodes, start, reach)
		if reach.size() != nodes.size():
			problems.append("%s:孤立节点" % call_id)
		if String(nodes[start].get("beat", "")) != PhoneCatalog.BEAT_OPEN:
			problems.append("%s:root非起" % call_id)
		var has_build := false
		var has_turn := false
		for nid: String in nodes:
			var nd: Dictionary = nodes[nid]
			var txt := String(nd.get("text", ""))
			for w: String in forbidden_reveal:
				if txt.contains(w):
					reveal_leaks.append(call_id + "." + nid + " 剧透:" + w)
			for w: String in forbidden_scifi:
				if txt.contains(w):
					reveal_leaks.append(call_id + "." + nid + " 旧科幻词:" + w)
			var b := String(nd.get("beat", ""))
			if b == PhoneCatalog.BEAT_BUILD:
				has_build = true
			elif b == PhoneCatalog.BEAT_TURN:
				has_turn = true
			if String(nd.get("value_shift", "")).is_empty():
				problems.append("%s:%s无value_shift" % [call_id, nid])
			var opts: Array = nd.get("options", [])
			var is_leaf := not opts.is_empty()
			for opt: Dictionary in opts:
				var gid := String(opt.get("goto", ""))
				if not gid.is_empty():
					is_leaf = false
					if not nodes.has(gid):
						problems.append("%s:%s坏goto" % [call_id, nid])
			if is_leaf and b != PhoneCatalog.BEAT_CLOSE:
				problems.append("%s:%s叶子节点非合" % [call_id, nid])
		if not has_build or not has_turn:
			problems.append("%s:缺承或转" % call_id)
		if not _dfs_beats(nodes, start, 1, {}):
			problems.append("%s:无完整起承转合可达路径" % call_id)
	_check(problems.is_empty(), "14 个剧本全部满足起承转合、节点可达、价值变化标注与叶子为合（问题=%s）" % str(problems))
	_check(reveal_leaks.is_empty(), "所有剧本台词不直揭主角遗憾、无残留科幻世界观词（泄漏=%s）" % str(reveal_leaks))


func _test_core() -> void:
	# 1) 完整四拍路径与挂断前结局回应展示
	_fresh_core(true)
	a.send_command(TriggerPhoneCallCommand.new("hub_mole_pump"))
	_check(_pm.state == PhoneModel.STATE_RINGING and _pm.contact_id == "mole", "触发电话进入响铃态")
	a.send_command(AnswerPhoneCommand.new())
	_check(_pm.state == PhoneModel.STATE_ACTIVE and _pm.node_id == "root", "接听后停在起节点 root")
	var turn_before := _battle.turn
	var c0 := _ops.credits
	var eased0 := _pm.eased_regrets
	a.send_command(ChoosePhoneOptionCommand.new("swim"))
	_check(_pm.node_id == "swim_bad" and _battle.turn == turn_before, "催老许捞铜线进入落水节点（0 回合）")
	a.send_command(ChoosePhoneOptionCommand.new("pull_self"))
	_check(_pm.node_id == "pump_ready", "道歉补救进入水泵修好的承节点")
	a.send_command(ChoosePhoneOptionCommand.new("ask_box"))
	_check(_pm.node_id == "box_truth" and _pm.transcript.size() >= 8, "进入「转」节点（铅笔盒秘密），此前对话保留")
	var trust_m_before := _pm.trust_of("mole")
	a.send_command(ChoosePhoneOptionCommand.new("stay"))
	_check(_pm.node_id == "end_box" and _pm.pending_outcome == "success", "选安抚进入「合」结局节点不立即关窗")
	_check(_ops.credits == c0 + 120 and _pm.trust_of("mole") == trust_m_before + 10 and _pm.flags.has("gift_for_kid"), "分支代价收益先结算：+120、交情 +10、礼物 flag")
	var has_delta_line := false
	for entry: Dictionary in _pm.transcript:
		if String(entry.get("side", "")) == "system" and String(entry.get("text", "")).contains("120"):
			has_delta_line = true
	_check(has_delta_line and String(_pm.transcript[_pm.transcript.size() - 2].get("text", "")).contains("老家"), "结局回应（含极轻家常暗示）与代价结果都在挂断前展示")
	a.send_command(ChoosePhoneOptionCommand.new("end"))
	_check(_pm.state == PhoneModel.STATE_IDLE and _pm.completed.get("hub_mole_pump", "") == "success" and _pm.eased_regrets == eased0 + 1, "手动挂断办结：继承 success、少遗憾计数 +1")
	_check(_battle.turn == turn_before, "完整四拍电话全程 0 回合")
	var again := TriggerPhoneCallCommand.new("hub_mole_pump")
	a.send_command(again)
	_check(not again.applied and _pm.state == PhoneModel.STATE_IDLE, "已办结剧情不可重复触发刷奖励")

	# 2) 跨容器扣物 + 伪造拒绝
	_fresh_core(true)
	GxWriteGuard.begin()
	_stash.add_item({"uid": 501, "def_id": "medkit", "x": 0, "y": 0, "rotated": false})
	GxWriteGuard.end()
	a.send_command(TriggerPhoneCallCommand.new("hub_ash_triage"))
	a.send_command(AnswerPhoneCommand.new())
	a.send_command(ChoosePhoneOptionCommand.new("medkit"))
	_check(_stash.item_count() == 0 and _pm.node_id == "medic_work", "卫生院送急救包扣仓库那件并进入承节点")
	var c_before_legal := _ops.credits
	a.send_command(ChoosePhoneOptionCommand.new("open_door_decide"))
	a.send_command(ChoosePhoneOptionCommand.new("ref_dispatch"))
	a.send_command(ChoosePhoneOptionCommand.new("end"))
	_check(_pm.completed.get("hub_ash_triage", "") == "success" and _ops.credits == c_before_legal + 200 and _pm.flags.has("triage_witness"), "请方姐接安全科结局：+200、证人标记")

	# 缺货灰置（小芳胶带需 tape，只给 gear 时缺 tape）
	_fresh_core(true, ["gear"])
	a.send_command(TriggerPhoneCallCommand.new("hub_sparks_tower"))
	a.send_command(AnswerPhoneCommand.new())
	var wire_opt: Dictionary = {}
	for opt: Dictionary in _ps.options_for("hub_sparks_tower", "root", "hub"):
		if String(opt.get("id", "")) == "wire":
			wire_opt = opt
	_check(bool(wire_opt.get("disabled", false)) and String(wire_opt.get("reason", "")).contains("胶带"), "缺胶带时物资选项灰置并写明缺什么")
	var fake := ChoosePhoneOptionCommand.new("wire")
	a.send_command(fake)
	_check(not fake.applied and _bag.item_count() == 1 and _pm.node_id == "root", "伪造缺货选项不扣物不推进")

	# 3) 承诺链
	_fresh_core(true)
	a.send_command(TriggerPhoneCallCommand.new("hub_mole_pump"))
	a.send_command(AnswerPhoneCommand.new())
	a.send_command(ChoosePhoneOptionCommand.new("promise"))
	_check(_pm.promises.has("mole") and _pm.completed.get("hub_mole_pump", "") == "promised" and _pm.eased_regrets == 0, "答应捎保险丝只记承诺，不算已消除遗憾")
	a.send_command(OpenPhoneDirectoryCommand.new("hub"))
	a.send_command(AnswerPhoneCommand.new("", "mole"))
	_check(_pm.call_id == "promise_mole", "电话本回拨打开承诺节点")
	a.send_command(ChoosePhoneOptionCommand.new("later"))
	_check(_pm.state == PhoneModel.STATE_IDLE and _pm.promises.has("mole"), "选择宽限后承诺继续保留")
	GxWriteGuard.begin()
	_bag.add_item({"uid": 777, "def_id": "fuse", "x": 0, "y": 0, "rotated": false})
	GxWriteGuard.end()
	var c_pre_p := _ops.credits
	a.send_command(OpenPhoneDirectoryCommand.new("hub"))
	a.send_command(AnswerPhoneCommand.new("", "mole"))
	a.send_command(ChoosePhoneOptionCommand.new("fulfill"))
	_check(_bag.item_count() == 0 and not _pm.promises.has("mole") and _ops.credits == c_pre_p + 240 and _pm.eased_regrets == 1, "兑现承诺：扣保险丝、+240、少遗憾计数 +1")

	# 4) 借款链（fresh_core 已让 signal 在进行中，所以派活电话不抢位，优先回访）
	_fresh_core(true)
	var cs := _ops.credits
	a.send_command(TriggerPhoneCallCommand.new("hub_harbor_wage"))
	a.send_command(AnswerPhoneCommand.new())
	a.send_command(ChoosePhoneOptionCommand.new("pay"))
	_check(_ops.credits == cs - 200 and _pm.flags.has("harbor_loan") and _pm.node_id == "ledger_photo", "借 200 写借款 flag 并继续到承节点")
	a.send_command(ChoosePhoneOptionCommand.new("read_stamp"))
	_check(_pm.node_id == "black_ledger", "翻到住院催款单进入「转」")
	var loan_again: Dictionary = {}
	for opt: Dictionary in _ps.options_for("hub_harbor_wage", "black_ledger", "hub"):
		if String(opt.get("id", "")) == "lend_now":
			loan_again = opt
	_check(bool(loan_again.get("disabled", false)), "已经借过钱时再借项灰置防重复借款")
	a.send_command(ChoosePhoneOptionCommand.new("archive_now"))
	a.send_command(ChoosePhoneOptionCommand.new("end"))
	_check(_pm.flags.has("harbor_ledger") and _ps.pick_hub_call() == "hub_harbor_repay", "调解煤款结案得 harbor_ledger，大厅优先还钱回访")
	a.send_command(TriggerPhoneCallCommand.new("", "hub"))
	a.send_command(AnswerPhoneCommand.new())
	a.send_command(ChoosePhoneOptionCommand.new("accept"))
	a.send_command(ChoosePhoneOptionCommand.new("look_roster"))
	a.send_command(ChoosePhoneOptionCommand.new("give_back"))
	a.send_command(ChoosePhoneOptionCommand.new("end"))
	_check(not _pm.flags.has("harbor_loan") and _pm.flags.has("roster_signature") and _ops.credits > cs, "陈伯还本金交近道草图，借款 flag 清除")

	# 5) 交情门槛（老白初始 40 < 45）
	_fresh_core(true)
	a.send_command(TriggerPhoneCallCommand.new("hub_broker_auction"))
	a.send_command(AnswerPhoneCommand.new())
	a.send_command(ChoosePhoneOptionCommand.new("probe"))
	a.send_command(ChoosePhoneOptionCommand.new("press"))
	_check(_pm.node_id == "dead_coordinates", "老白剧情进入「压了三年的信」转节点")
	var free_opt: Dictionary = {}
	for opt: Dictionary in _ps.options_for("hub_broker_auction", "dead_coordinates", "hub"):
		if String(opt.get("id", "")) == "free_gift":
			free_opt = opt
	_check(bool(free_opt.get("disabled", false)), "老白初始交情 40 < 45 时劝亲自送选项灰置")

	# 6) 未接箱恢复挂断节点
	_fresh_core(true)
	a.send_command(TriggerPhoneCallCommand.new("hub_broker_auction"))
	a.send_command(ClosePhoneCommand.new())
	_check(_pm.inbox.size() == 1 and not _pm.completed.has("hub_broker_auction"), "忽略响铃进未接箱不锁死")
	a.send_command(OpenPhoneDirectoryCommand.new("hub"))
	a.send_command(AnswerPhoneCommand.new("", "broker"))
	a.send_command(ChoosePhoneOptionCommand.new("probe"))
	_check(_pm.node_id == "probe_answer", "进入试探承节点")
	a.send_command(ClosePhoneCommand.new())
	a.send_command(OpenPhoneDirectoryCommand.new("hub"))
	a.send_command(AnswerPhoneCommand.new("", "broker"))
	_check(_pm.node_id == "probe_answer" and _pm.transcript.size() == 2, "回拨恢复到挂断节点（带重连提示）")

	# 7) 局内收益 0 回合与事件节流
	_fresh_core(false)
	GxWriteGuard.begin()
	_battle.set_player_hp(50)
	GxWriteGuard.end()
	a.send_command(TriggerPhoneCallCommand.new("", "alert", "raid"))
	a.send_command(AnswerPhoneCommand.new())
	var t_turn := _battle.turn
	a.send_command(ChoosePhoneOptionCommand.new("calm"))
	a.send_command(ChoosePhoneOptionCommand.new("notice_tap"))
	_check(_pm.node_id == "knock_code", "局内电话走到「转」（哼的小调）")
	a.send_command(ChoosePhoneOptionCommand.new("oath"))
	_check(_battle.player_hp == 80 and _pm.node_id == "end_oath" and _battle.turn == t_turn, "岔开话题结局回血 +30（50→80）且 turn 不变")
	a.send_command(ChoosePhoneOptionCommand.new("end"))
	_check(_pm.state == PhoneModel.STATE_IDLE and _battle.turn == t_turn and _battle.phase == "player", "办结仍 0 回合不进敌方阶段")
	a.send_command(TriggerPhoneCallCommand.new("", "alert", "raid"))
	_check(_pm.state == PhoneModel.STATE_IDLE, "同局同事件触发节流")

	# 8) 忙时队列衔接
	_fresh_core(true)
	a.send_command(TriggerPhoneCallCommand.new("hub_mole_pump"))
	a.send_command(TriggerPhoneCallCommand.new("hub_ash_triage"))
	a.send_command(AnswerPhoneCommand.new())
	a.send_command(ChoosePhoneOptionCommand.new("ref_sparks"))
	a.send_command(ChoosePhoneOptionCommand.new("look_pump"))
	a.send_command(ChoosePhoneOptionCommand.new("ask_box"))
	a.send_command(ChoosePhoneOptionCommand.new("ref_harbor"))
	a.send_command(ChoosePhoneOptionCommand.new("end"))
	_check(_pm.state == PhoneModel.STATE_RINGING and _pm.call_id == "hub_ash_triage" and _pm.queue.is_empty(), "上一通办结自动响下一通")


func _collect_buttons(node: Node, out: Array[Button]) -> void:
	if node is Button:
		out.append(node as Button)
	for ch: Node in node.get_children():
		_collect_buttons(ch, out)


func _test_main_via_phone() -> void:
	# 1) signal 可接取时：pick_hub_call 优先派马站长主线电话
	_fresh_core(true)
	GxWriteGuard.begin()
	_ops.accepted.clear()
	GxWriteGuard.end()
	_check(_ops.status("signal") == "可接取" and _ps.pick_hub_call() == "main_signal_call", "signal 可接取时大厅优先响马站长派活电话（主要任务电话接取）")

	# 选「再想想」action=close 不写 completed、不锁死主线
	a.send_command(TriggerPhoneCallCommand.new("", "hub", "hub"))
	a.send_command(AnswerPhoneCommand.new())
	a.send_command(ChoosePhoneOptionCommand.new("think_more"))
	_check(_pm.node_id == "defer_note", "选再想想进入暂缓节点")
	a.send_command(ChoosePhoneOptionCommand.new("end"))
	_check(_pm.state == PhoneModel.STATE_IDLE and not _pm.completed.has("main_signal_call") and _ops.status("signal") == "可接取", "暂缓挂断不写 completed，主线仍可接取不锁死")

	# 2) 通过通讯录回拨马站长 → 直接回到可接的主线剧本 → 走四拍 accept_task 接取
	a.send_command(OpenPhoneDirectoryCommand.new("hub"))
	a.send_command(AnswerPhoneCommand.new("", "foreman", "hub"))
	_check(_pm.state == PhoneModel.STATE_ACTIVE and _pm.call_id == "main_signal_call", "通讯录点马站长优先进入当前可接主线电话")
	a.send_command(ChoosePhoneOptionCommand.new("ask_detail"))
	a.send_command(ChoosePhoneOptionCommand.new("continue_detail"))
	_check(_pm.node_id == "why_others" and _ops.status("signal") == "可接取", "起→承→转讲完风险真相前尚未接取任务")
	var turn_pre := _battle.turn
	a.send_command(ChoosePhoneOptionCommand.new("accept_after_truth"))
	_check(_pm.node_id == "accepted" and _ops.status("signal") == "进行中" and _ops.tracked == "signal", "在电话合节点前选择接取：走 OperationsCommand 接取并自动追踪撤离目标")
	_check(_battle.turn == turn_pre and _battle.phase != "enemy", "电话接取主线 0 回合、不进敌方阶段")
	var eased_before_main := _pm.eased_regrets
	a.send_command(ChoosePhoneOptionCommand.new("end"))
	_check(_pm.state == PhoneModel.STATE_IDLE and _pm.eased_regrets == eased_before_main and _pm.completed.has("main_signal_call"), "挂断后主线任务保持已接取，且派活电话不虚增帮人计数")

	# 3) 任务进行中无新主线可接时，回拨马站长打开常驻问活伪剧本（不写 completed 不刷计数）
	a.send_command(OpenPhoneDirectoryCommand.new("hub"))
	a.send_command(AnswerPhoneCommand.new("", "foreman", "hub"))
	_check(_pm.call_id == PhoneCatalog.FOREMAN_CHECKIN_ID, "无新可接主线时马站长走常驻问活回话")
	a.send_command(ChoosePhoneOptionCommand.new("ok"))
	_check(_pm.state == PhoneModel.STATE_IDLE and not _pm.completed.has(PhoneCatalog.FOREMAN_CHECKIN_ID), "问活挂断不锁死可反复询问")

	# 4) open_call 动作：问活菜单里一键切入未接主线剧本
	_fresh_core(true)
	GxWriteGuard.begin()
	_ops.accepted.clear()
	GxWriteGuard.end()
	a.send_command(TriggerPhoneCallCommand.new(PhoneCatalog.FOREMAN_CHECKIN_ID))
	a.send_command(AnswerPhoneCommand.new())
	var has_jump := false
	for opt: Dictionary in _ps.options_for(_pm.call_id, _pm.node_id, "hub"):
		if String(opt.get("id", "")) == "to_signal" and not bool(opt.get("disabled", true)):
			has_jump = true
	_check(has_jump, "可接主线出现在问活伪剧本跳转项里")
	a.send_command(ChoosePhoneOptionCommand.new("to_signal"))
	_check(_pm.state == PhoneModel.STATE_ACTIVE and _pm.call_id == "main_signal_call" and _pm.node_id == "root", "open_call 直接切入 main_signal_call 的 root 节点")
	a.send_command(ClosePhoneCommand.new())

	# 5) 委托板 UI：主线可接取按钮禁用为「由大厅电话接取」，非主线（支线）仍可直接接取
	_fresh_core(true)
	GxWriteGuard.begin()
	_ops.accepted.clear()
	GxWriteGuard.end()
	var panel := OperationsPanel.new()
	panel.page = "tasks"
	root.add_child(panel)
	panel.set_state(_ops)
	var btns: Array[Button] = []
	_collect_buttons(panel, btns)
	var main_phone_only := false
	for b: Button in btns:
		if b.text == "由大厅电话接取" and b.disabled:
			main_phone_only = true
	_check(main_phone_only, "委托板主线「可接取」按钮已禁用并标注「由大厅电话接取」")
	panel.call("_choose_task", "survey")
	btns.clear()
	_collect_buttons(panel, btns)
	var side_direct := false
	for b: Button in btns:
		if b.text == "接取任务" and not b.disabled:
			side_direct = true
	_check(side_direct, "委托板支线/委托仍可直接接取（双轨中的普通撤离指标不变）")
	panel.queue_free()


func _test_final_logic() -> void:
	# 1) 办结数门槛解锁终局来电；走完发 OpenEndingRequestedEvent 且不直揭遗憾
	_fresh_core(true)
	GxWriteGuard.begin()
	_pm.completed["hub_mole_pump"] = "success"
	_pm.completed["hub_ash_triage"] = "partial"
	GxWriteGuard.end()
	_check(_ps.pick_hub_call() != PhoneCatalog.FINAL_CALL_ID, "办结数不足 3 时不触发终局来电")
	GxWriteGuard.begin()
	_pm.completed["hub_sparks_tower"] = "failed"
	GxWriteGuard.end()
	# signal 已在进行中所以主线不抢位，借还款无 flag；终局优先于日常
	_check(_ps.pick_hub_call() == PhoneCatalog.FINAL_CALL_ID, "累计 3 个已回应的人生事件后解锁终局未留号码来电")

	var end_events: Array = []
	var on_end := func(ev: OpenEndingRequestedEvent) -> void: end_events.append(ev)
	a.register_event(OpenEndingRequestedEvent, on_end)
	a.send_command(TriggerPhoneCallCommand.new("", "hub", "hub"))
	a.send_command(AnswerPhoneCommand.new())
	var eased_before := _pm.eased_regrets
	a.send_command(ChoosePhoneOptionCommand.new("ask_who"))
	a.send_command(ChoosePhoneOptionCommand.new("ask_city"))
	_check(_pm.node_id == "coin_out", "终局来电推进到硬币用尽挂断的「转」节点")
	a.send_command(ChoosePhoneOptionCommand.new("hang_face_it"))
	_check(_pm.node_id == "end_noodles" and end_events.is_empty(), "在合节点先让玩家看到今晚的收场，尚未播过场")
	a.send_command(ChoosePhoneOptionCommand.new("end"))
	a.unregister_event(OpenEndingRequestedEvent, on_end)
	_check(end_events.size() == 1 and _pm.state == PhoneModel.STATE_IDLE and _pm.completed.has(PhoneCatalog.FINAL_CALL_ID), "挂断终局电话发出唯一一次 OpenEndingRequestedEvent")
	_check(_pm.eased_regrets == eased_before, "终局自我节点不增减帮人计数")

	# 2) 过场镜头文本：有群像蒙太奇、有「半个称呼」与铁皮青蛙的亲人暗示、无具体亲属称谓泄露、以生活继续收尾
	var shots := EndingOverlay.build_shots(_pm)
	var joined := "\n".join(shots)
	_check(shots.size() >= 6, "开放式过场镜头数量充足（%d 镜）" % shots.size())
	_check(joined.contains("半个称呼") and joined.contains("铁皮青蛙") and joined.contains("日子接着过"), "过场含亲人关系的模糊暗示物件与「日子接着过」开放收尾")
	var no_names := not (joined.contains("姐姐") or joined.contains("哥哥") or joined.contains("母亲") or joined.contains("父亲") or joined.contains("妈妈") or joined.contains("爸爸"))
	_check(no_names and not joined.contains("已经去世") and not joined.contains("死了"), "过场明确「某位亲人相关」的暗示但不点名具体亲属或死亡事实")
	_check(joined.contains("老许") or joined.contains("邮电") or joined.contains("林兰"), "过场群像蒙太奇包含玩家曾回应过的熟人近况")


func _test_layer() -> void:
	var packed := load("res://scenes/ui/phone_layer.tscn") as PackedScene
	_check(packed != null, "PhoneLayer 场景可加载")
	if packed == null:
		return
	var layer := packed.instantiate() as PhoneLayer
	root.add_child(layer)
	_check(not layer.visible, "电话层初始隐藏")
	_check(layer.log_scroll != null and layer.log_text.fit_content, "电话记录使用可拖拽滚动容器并按内容撑高")
	var answers := [0]
	var chosen: Array[String] = []
	layer.answer_requested.connect(func() -> void: answers[0] += 1)
	layer.option_chosen.connect(func(id: String) -> void: chosen.append(id))
	var cdef := PhoneCatalog.contact("mole")
	layer.present_ring("ring:1", cdef, "小陈呐，水进防空洞了……", 55, "家里那部电话", "当前回合")
	_check(layer.visible and layer.mode() == "ringing" and layer.slide_panel_position_x() < 0.0, "响铃从屏幕左外侧滑出")
	_check(layer.freq_label.text == String(cdef.get("freq", "")) and not layer.freq_label.text.contains("MHz"), "号码/线路说明直接显示，不再带 MHz 科幻频段前缀")
	_check(not layer.handle_key(KEY_D) and not layer.handle_key(KEY_ENTER) and answers[0] == 0, "响铃态方向键穿透，Enter 不确认")
	_check(layer.handle_key(KEY_F) and answers[0] == 1, "响铃态 F 发接听信号")

	var long_text := "这段文字足够长用来验证文字信道的打字机效果，按下空格之后应该立刻完整展开全部内容供玩家阅读。"
	var transcript: Array[Dictionary] = [{"speaker": String(cdef.get("name", "老许")), "text": long_text, "side": "them"}]
	var opts: Array = [
		{"id": "lack", "tag": "物资", "text": "交付急救包", "tone": PhoneCatalog.TONE_SUPPLY, "disabled": true, "reason": "缺少 急救包（0/1）"},
		{"id": "talk", "tag": "安抚", "text": "先安抚他的情绪", "tone": PhoneCatalog.TONE_WORDS, "disabled": false},
	]
	layer.present_call("c:1", cdef, transcript, opts, 55, "家里那部电话", "回合 3/40")
	await create_timer(0.16).timeout
	_check(layer.is_typing() and layer.highlight_index() == 1 and layer.trust_label.text.begins_with("交情"), "打字机启动、跳过禁用项、信任改称「交情」")
	_check(layer.header_tag.text == "话筒已接通" and layer.hint_label.text == "F 确认 · Space 展开", "电话层隐藏通话记录摊开文案并保留简短按键提示")
	_check(is_equal_approx(layer.close_btn.anchor_top, 1.0) and is_equal_approx(layer.close_btn.anchor_bottom, 1.0) and layer.close_btn.offset_left > 300.0 and layer.close_btn.offset_bottom < 0.0, "挂机按钮锚定在电话层右下角")
	_check(not layer.handle_key(KEY_ENTER) and chosen.is_empty(), "通话中 Enter 不确认")
	layer.handle_key(KEY_F)
	_check(chosen == ["talk"], "通话中 F 确认当前分支")
	chosen.clear()
	layer.click_option(1)
	_check(chosen == ["talk"], "鼠标点击电话分支直接确认")
	chosen.clear()
	layer.handle_key(KEY_SPACE)
	_check(not layer.is_typing() and layer.log_text.visible_characters == -1 and chosen.is_empty(), "Space 只负责把文字完整展开，不选分支")
	layer.handle_key(KEY_1)
	_check(chosen.is_empty(), "数字键 1 对应禁用选项不触发回调")
	layer.handle_key(KEY_2)
	_check(chosen == ["talk"], "数字键 2 直选可用的安抚分支")
	chosen.clear()
	var scroll_layer := packed.instantiate() as PhoneLayer
	root.add_child(scroll_layer)
	var scroll_transcript: Array[Dictionary] = []
	for i: int in range(18):
		scroll_transcript.append({"speaker": String(cdef.get("name", "老许")), "text": "第 %d 段：这是一段较长的电话记录，用来确认鼠标悬停在文本上时仍然可以滚动。" % (i + 1), "side": "them"})
	scroll_layer.present_call("c:scroll", cdef, scroll_transcript, opts, 55, "家里那部电话", "回合 3/40")
	scroll_layer.handle_key(KEY_SPACE)
	await _frames(3)
	# 测试固定高度的记录窗口，避免无窗口尺寸的 headless 运行把面板撑满视口。
	scroll_layer.log_scroll.anchor_top = 0.0
	scroll_layer.log_scroll.anchor_bottom = 0.0
	scroll_layer.log_scroll.offset_top = 0.0
	scroll_layer.log_scroll.offset_bottom = 126.0
	await _frames(1)
	var log_bar := scroll_layer.log_scroll.get_v_scroll_bar()
	var log_bottom := maxf(log_bar.min_value, log_bar.max_value - log_bar.page)
	_check(scroll_layer.log_text.mouse_filter == Control.MOUSE_FILTER_STOP and log_bar.max_value > log_bar.page, "电话记录文本接收鼠标事件并产生可滚动内容")
	_check(is_equal_approx(log_bar.value, log_bottom), "新电话记录自动滚到末尾")
	var wheel_up := InputEventMouseButton.new()
	wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_up.pressed = true
	wheel_up.position = scroll_layer.log_box.get_global_rect().position + Vector2(24.0, 24.0)
	var before_wheel := log_bar.value
	scroll_layer._input(wheel_up)
	_check(log_bar.value < before_wheel, "鼠标悬停在电话文本区域时滚轮可向上滚动")
	scroll_layer.queue_free()
	# 选项区滚轮：选项按钮是 MOUSE_FILTER_STOP 会吞掉滚轮，仍须能把选项列表滚起来（与通话记录同一类问题）
	var opt_layer := packed.instantiate() as PhoneLayer
	root.add_child(opt_layer)
	var dir_rows: Array = []
	for i: int in range(8):
		var disabled := i % 3 == 1
		dir_rows.append({"id": "contact:c%d" % i, "tag": "安稳" if disabled else "回拨",
			"tone": PhoneCatalog.TONE_RELAY, "text": "联系人 %d · 交情 50 · 有话等你回" % i,
			"disabled": disabled, "reason": "暂时没找你的事，遇上难事了对方会打来"})
	dir_rows.append({"id": "__close", "tag": "", "tone": PhoneCatalog.TONE_NORMAL, "text": "收起终端（返回）", "disabled": false})
	opt_layer.present_directory(dir_rows, "未接来电 0 通", "家里那部电话", "家里座机")
	await _frames(3)
	await create_timer(0.16).timeout
	var opt_bar := opt_layer.options_scroll.get_v_scroll_bar()
	_check(opt_bar.max_value > opt_bar.page and opt_layer.options_scroll.size.y > 0.0,
		"选项列表超出窗口并产生可滚动内容（可见高度 %.0f）" % opt_layer.options_scroll.size.y)
	var opt_btns := opt_layer.get_node("%PhoneOptions")
	var btn_point := (opt_btns.get_child(0) as Control).get_global_rect().get_center()
	var opt_wheel_down := InputEventMouseButton.new()
	opt_wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	opt_wheel_down.pressed = true
	opt_wheel_down.position = btn_point
	var opt_before := opt_bar.value
	opt_layer._input(opt_wheel_down)
	_check(opt_layer.options_scroll.scroll_vertical > 0 and opt_bar.value > opt_before,
		"鼠标停在选项按钮上滚轮可向下滚动选项列表")
	var opt_top := opt_bar.value
	var opt_wheel_up := InputEventMouseButton.new()
	opt_wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP
	opt_wheel_up.pressed = true
	opt_wheel_up.position = btn_point
	opt_layer._input(opt_wheel_up)
	_check(opt_bar.value < opt_top, "鼠标停在选项按钮上滚轮可向上滚动选项列表")
	for i: int in range(20):
		opt_layer._input(opt_wheel_up)
	_check(is_zero_approx(opt_bar.value) and opt_layer.options_scroll.scroll_vertical == 0, "选项列表滚到顶后停住")
	for i: int in range(40):
		opt_layer._input(opt_wheel_down)
	var opt_bottom := maxf(opt_bar.min_value, opt_bar.max_value - opt_bar.page)
	_check(is_equal_approx(opt_bar.value, opt_bottom), "选项列表滚到底后停住")
	# 键盘上下移动高亮项时，选项列表自动把当前项滚进视野
	opt_layer.options_scroll.scroll_vertical = 0
	await _frames(1)
	opt_layer.set("_lock_left", 0.0)
	for i: int in range(6):
		opt_layer.handle_key(KEY_DOWN)
		await _frames(1)
	await _frames(2)
	var hl := opt_layer.highlight_index()
	var hl_rect := (opt_btns.get_child(hl) as Control).get_global_rect()
	var view_rect := opt_layer.options_scroll.get_global_rect()
	_check(hl > 4 and opt_layer.options_scroll.scroll_vertical > 0
		and hl_rect.position.y >= view_rect.position.y - 1.0 and hl_rect.end.y <= view_rect.end.y + 1.0,
		"键盘下移高亮时选项列表自动跟随滚动（高亮 %d，scroll=%d）" % [hl, opt_layer.options_scroll.scroll_vertical])
	# 切换到另一组选项后滚动位置归零
	opt_layer.present_directory(dir_rows, "未接来电 0 通", "家里那部电话", "家里座机")
	await _frames(2)
	_check(opt_layer.options_scroll.scroll_vertical == 0, "选项列表刷新后回到顶部")
	opt_layer.queue_free()
	await _frames(2)
	layer.present_call("c:1", cdef, transcript, opts, 55, "家里那部电话", "回合 3/40")
	_check(not layer.is_typing(), "同签名刷新不重播打字机")
	await create_timer(0.2).timeout
	var px := layer.slide_panel_position_x()
	_check(px >= 0.0 and px < 64.0, "面板最终停在屏幕左侧（x=%.1f）" % px)
	layer.dismiss()
	await create_timer(0.28).timeout
	_check(not layer.visible, "dismiss 后收起隐藏")
	layer.queue_free()
	await _frames(2)


func _reset_phone_singleton(arch: GameArchitecture) -> void:
	var pm := arch.get_model(PhoneModel) as PhoneModel
	GxWriteGuard.begin()
	pm.clear_session()
	pm.queue.clear()
	pm.inbox.clear()
	pm.completed.clear()
	pm.promises.clear()
	pm.flags.clear()
	pm.used_options.clear()
	pm.raid_triggers_fired.clear()
	pm.eased_regrets = 0
	pm.notify_changed()
	GxWriteGuard.end()


func _clear_scene_to_file(path: String) -> void:
	if current_scene != null:
		current_scene.queue_free()
		current_scene = null
		await _frames(2)
	change_scene_to_file(path)
	await _frames(6)


func _test_hub_scene() -> void:
	var arch := GameArchitecture.get_instance()
	var pm := arch.get_model(PhoneModel) as PhoneModel
	var bag := arch.get_model(BackpackModel) as BackpackModel
	arch.send_command(RigCommand.new())
	await _clear_scene_to_file("res://scenes/main.tscn")
	_reset_phone_singleton(arch)
	_check(current_scene != null and current_scene.name == "Main", "进入大厅场景")
	if current_scene == null:
		return
	var scene := current_scene
	scene.set("_hub_phone_fired", true)
	scene.set("_hub_phone_delay", 999.0)
	await _frames(2)
	var layer := scene.get("_phone_layer") as PhoneLayer
	var ending := scene.get("_ending_layer") as EndingOverlay
	_check(layer != null and ending != null, "大厅挂载 PhoneLayer 与 EndingOverlay")
	_check(String(scene.get_node("%Brand").text) == "云岭矿区" and String(scene.get_node("%OperatorName").text) == "陈默", "大厅顶栏品牌改「云岭矿区」、人物名牌改「陈默」")
	_check(scene.get_node_or_null("Root/Content/HubPage/HubTitle") == null and scene.get_node_or_null("Root/Content/HubPage/HubSubtitle") == null and scene.get_node_or_null("Root/Content/PhoneButton") == null, "旧标语文字移除、顶栏无电话按钮")
	var card := scene.get_node_or_null("Root/Content/HubPage/HubPhoneCard") as Panel
	_check(card != null and absf(card.position.x - 32.0) < 1.0 and card.position.y > 90.0 and card.position.y < 120.0, "电话卡片在左上原红框位置")
	if layer == null or card == null or ending == null:
		return

	var action_btn := card.get_node("PhoneCardAction") as Button
	action_btn.pressed.emit()
	await _frames(2)
	_check(pm.state == PhoneModel.STATE_DIRECTORY and layer.mode() == "directory" and _ui_stack() == 0, "点左上电话卡片打开左侧电话簿")
	await _key(KEY_ESCAPE)
	_check(pm.state == PhoneModel.STATE_IDLE and _ui_stack() == 0, "电话簿 Esc 合上且不弹暂停菜单")
	await create_timer(0.25).timeout

	GxWriteGuard.begin()
	bag.clear()
	GxWriteGuard.end()
	arch.send_command(TriggerPhoneCallCommand.new("hub_sparks_tower"))
	await create_timer(0.3).timeout
	_check(String((card.get_node("PhoneCardStatus") as Label).text).contains("小芳"), "左上电话卡片同步显示年代来电人（小芳）")
	await _key(KEY_F)
	await create_timer(0.16).timeout
	layer.handle_key(KEY_SPACE)
	_check(layer.handle_key(KEY_2), "数字键直选分支")
	await _frames(2)
	_check(pm.node_id == "voice_down", "大厅选安抚分支推进到 voice_down（0 回合）")
	await _key(KEY_ESCAPE)
	_check(pm.state == PhoneModel.STATE_IDLE and _ui_stack() == 0, "通话中 Esc 挂断且不开大厅暂停")
	await create_timer(0.25).timeout

	# 真实大厅里的终局流程：触发终局来电 → 走完四拍 → 触发事件打开过场 → 按键播完 → 回到大厅继续
	arch.send_command(TriggerPhoneCallCommand.new(PhoneCatalog.FINAL_CALL_ID))
	await create_timer(0.3).timeout
	arch.send_command(AnswerPhoneCommand.new())
	for opt_id: String in ["ask_who", "ask_city", "go_downstairs", "end"]:
		arch.send_command(ChoosePhoneOptionCommand.new(opt_id))
	await _frames(3)
	_check(ending.visible and not layer.visible and pm.state == PhoneModel.STATE_IDLE, "终局挂断后自动打开全屏开放式过场、收起通话面板")
	if ending.visible:
		var shots_before := ending.shot_count()
		for i: int in range(30):
			if ending.is_done():
				break
			ending.handle_key(KEY_SPACE)
		_check(ending.is_done() and not ending.visible and current_scene == scene and shots_before >= 6, "过场逐镜推进结束后留在当前大厅场景（未解遗憾但日子继续）")
	scene.queue_free()
	current_scene = null
	await _frames(3)


func _test_battle_scene() -> void:
	var arch := GameArchitecture.get_instance()
	var pm := arch.get_model(PhoneModel) as PhoneModel
	var model := arch.get_model(BattleModel) as BattleModel
	var bag := arch.get_model(BackpackModel) as BackpackModel
	arch.send_command(RigCommand.new())
	GxWriteGuard.begin()
	bag.clear()
	bag.add_item({"uid": arch.get_model(LootModel).new_uid(), "def_id": "tape", "x": 0, "y": 0, "rotated": false})
	GxWriteGuard.end()
	_reset_phone_singleton(arch)
	arch.send_command(PrepareRaidCommand.new(_room, arch.get_model(RigModel).current()))
	await _clear_scene_to_file("res://scenes/battle.tscn")
	_check(current_scene != null and current_scene.name == "Battle", "进入真实战斗场景")
	if current_scene == null or current_scene.name != "Battle":
		return
	var scene := current_scene
	var layer := scene.get("_phone_layer") as PhoneLayer
	if layer == null:
		_check(false, "战斗场景挂载 PhoneLayer")
		return

	arch.send_event(BattleLogEvent.create("测试敌人发现了你！", "alert"))
	await _frames(2)
	_check(pm.state == PhoneModel.STATE_RINGING and pm.call_id == "raid_first_alert", "alert 事件触发林护士局内来电")
	var pos0: Vector2i = model.player_pos
	await _key(KEY_D)
	_check(model.player_pos != pos0, "响铃开着时方向键仍可走位")

	await _key(KEY_F)
	await create_timer(0.16).timeout
	_check(pm.state == PhoneModel.STATE_ACTIVE and bool(scene.get("_phone_open")), "F 接听进入局内通话")
	var pos_call: Vector2i = model.player_pos
	var turn_call: int = model.turn
	await _key(KEY_D)
	await _key(KEY_TAB)
	await _key(KEY_M)
	_check(model.player_pos == pos_call and model.turn == turn_call and not bool(scene.get("_inventory_open")) and not scene.get_node("%Atlas").visible, "通话中移动、Tab 背包、M 地图全屏蔽且回合不变")

	GxWriteGuard.begin()
	model.set_player_pos(model.exit_cell)
	model.set_player_hp(40)
	GxWriteGuard.end()
	scene.call("_sync_extract_timer")
	await _frames(2)
	var extract_timer := scene.get("_extract_timer") as Timer
	_check(extract_timer != null and extract_timer.is_stopped(), "电话接通时自动撤离计时器停表")
	extract_timer.timeout.emit()
	_check(model.turn == turn_call, "手动触发计时器超时也绝不偷跑回合")

	for step: String in ["起", "承", "转", "合"]:
		layer.handle_key(KEY_SPACE)
		layer.handle_key(KEY_1)
		await _frames(3)
	_check(model.player_hp == 70 and model.turn == turn_call and pm.state == PhoneModel.STATE_IDLE, "局内四拍走完：HP 40→70、全程 0 回合、自然挂断回 idle")
	_check(pm.eased_regrets >= 1, "局内成功援助也累计帮人少遗憾计数")

	arch.send_event(BattleLogEvent.create("传送门已连通：测试", "portal_link"))
	await _frames(2)
	_check(pm.state == PhoneModel.STATE_RINGING and pm.call_id == "raid_portal_open", "portal_link 事件触发老白来电")
	await _key(KEY_ESCAPE)
	_check(pm.state == PhoneModel.STATE_IDLE and pm.inbox_index_for_call("raid_portal_open") >= 0, "Esc 忽略来电进未接箱（0 回合）")
	await _key(KEY_C)
	_check(pm.state == PhoneModel.STATE_DIRECTORY and layer.option_ids().size() == PhoneCatalog.CONTACT_ORDER.size() + 1, "局内按 C 打开电话本并列出全部常驻联系人")
	scene.send_command(ClosePhoneCommand.new())
	await _frames(2)
	scene.queue_free()
	current_scene = null
	await _frames(3)
