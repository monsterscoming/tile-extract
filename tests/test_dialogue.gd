extends SceneTree
## 电影化对话与交付型委托（v1.2 P3）：
## 1) DialogueCatalog / DialogueSystem：选项条件过滤（trade 看余货、deliver 看委托状态 + 持有道具）、交付项置顶 + tone 语义；
## 2) Open / Choose / CloseDialogueCommand：0 回合世界静止、伪造选项无效、goto / end / trade / deliver、已读记录；
## 3) deliver 型委托 archive「会说话的软盘」：接取 / 交付扣道具（背包优先、安全箱其次）/ 发奖 / 直接完成、撤离结算不累加；
## 4) DialogueLayer 纯视图：颜色语义标记（◆ / ◇ / ·）、打字机（空格跳完）、↑↓/F/数字直选、黑边滑入滑出、同签名不重播；
## 5) 真实战斗场景：F 开对话、黑边收窄 + 输入屏蔽（移动 / Tab / M）、键盘选项、Esc 关闭、trade 选项关对话后仍耗 1 回合。

var a := GameArchitecture.new()
var failed := 0
var _model: BattleModel
var _bag: BackpackModel
var _vault: VaultModel
var _ops: OperationsModel
var _dm: DialogueModel
var _ds: DialogueSystem
var _room: RaidRoom
var logs: Array[Dictionary] = []
var _uid := 8000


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
	_model = a.get_model(BattleModel) as BattleModel
	_bag = a.get_model(BackpackModel) as BackpackModel
	_vault = a.get_model(VaultModel) as VaultModel
	_ops = a.get_model(OperationsModel) as OperationsModel
	_dm = a.get_model(DialogueModel) as DialogueModel
	_ds = a.get_system(DialogueSystem) as DialogueSystem
	var log_handler := func(event: BattleLogEvent) -> void:
		logs.append({"text": event.text, "kind": event.kind})
	a.register_event(BattleLogEvent, log_handler)
	_room = _make_room()
	_test_catalog()
	_test_open_and_navigation()
	_test_trade_option()
	_test_deliver()
	await _test_layer()
	a.unregister_event(BattleLogEvent, log_handler)
	a.deinitialize()
	await _test_scene()
	print("DIALOGUE: all passed" if failed == 0 else "DIALOGUE: %d failures" % failed)
	quit(0 if failed == 0 else 1)


## 10×8 无障碍测试场：spawn (1,6)、拾荒客 (5,6)、近战兵 (8,1)（保证交易后有敌方阶段可推进）。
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
	room.title = "对话测试场"
	room.brief = "对话测试"
	room.terrain = "\n".join(rows)
	room.spawn = Vector2i(1, 6)
	room.exit_cell = Vector2i(8, 6)
	room.cache_cell = RaidRoom.OFF
	room.melee = RaidRoom.OFF
	room.crossbow = RaidRoom.OFF
	room.points = {Vector2i(5, 6): "scavenger", Vector2i(8, 1): "melee"}
	room.turn_limit = 80
	room.exit_turns = 3
	room.turn_pickups = 0
	return room


func _item(def_id: String, x: int = 0, y: int = 0) -> Dictionary:
	return {"uid": _next_uid(), "def_id": def_id, "x": x, "y": y, "rotated": false}


## 重装背包 + 重置对话 / 委托状态 → 重新布阵（带中立者与 1 个远处敌人）。
## fixture：""（只接受 signal）/ "unlocked"（survey 已完成，archive 可接取）/ "accepted"（archive 已接取进行中）。
func _fresh(items: Array = [], fixture: String = "") -> void:
	GxWriteGuard.begin()
	_bag.clear()
	for raw: Variant in items:
		if raw is Dictionary:
			_bag.add_item(raw)
	_ops.credits = 1200
	_ops.accepted.clear()
	_ops.accepted.append("signal")
	_ops.claimed.clear()
	_ops.progress.clear()
	_ops.tracked = "signal"
	_ops.extractions = 0
	if fixture == "unlocked" or fixture == "accepted":
		_ops.claimed.append("survey")
	if fixture == "accepted":
		_ops.accepted.append("archive")
		_ops.tracked = "archive"
	_dm.active = false
	_dm.npc_id = -1
	_dm.dialog_id = ""
	_dm.node_id = ""
	_dm.read.clear()
	GxWriteGuard.end()
	a.send_command(SetupBattleCommand.new("dialogue_test", _room))
	logs.clear()


func _place_player(pos: Vector2i) -> void:
	GxWriteGuard.begin()
	_model.set_player_pos(pos)
	GxWriteGuard.end()


func _neutral_at(pos: Vector2i) -> Dictionary:
	for neutral: Dictionary in _model.get_neutrals():
		if neutral.get("pos", Vector2i.ZERO) == pos:
			return neutral
	return {}


func _has_log(kind: String, needle: String = "") -> bool:
	for entry: Dictionary in logs:
		if String(entry.get("kind", "")) == kind and (needle == "" or String(entry.get("text", "")).contains(needle)):
			return true
	return false


func _resolve_enemy_phase() -> void:
	var guard: int = 0
	while _model.phase == "enemy" and guard < 16:
		guard += 1
		var pending: Dictionary = _model.next_pending_enemy()
		if pending.is_empty():
			break
		a.send_command(ResolveEnemyActionCommand.new(int(pending.get("id", -1)), Vector2i.ZERO))


func _option_ids() -> Array[String]:
	var out: Array[String] = []
	var def := DialogueCatalog.dialogue(_dm.dialog_id)
	var neutral: Dictionary = _model.neutral_by_id(_dm.npc_id)
	for opt: Dictionary in _ds.options_for(_dm.dialog_id, _dm.node_id, neutral):
		out.append(String(opt.get("id", "")))
	return out


func _test_catalog() -> void:
	_check(DialogueCatalog.has_dialogue("scavenger") and not DialogueCatalog.has_dialogue("melee"), "对话表：拾荒客有对话、普通敌人没有")
	var def := DialogueCatalog.dialogue("scavenger")
	_check(String(def.get("speaker", "")) == "拾荒客" and String(def.get("glyph", "")) == "拾", "对话表：说话人与头像字")
	_check(String(def.get("start", "")) == "root" and (def.get("nodes", {}) as Dictionary).has("root_empty"), "对话表：默认开场 root + 空货开场 root_empty")
	var archive := OperationsCatalog.task("archive")
	_check(String(archive.get("title", "")) == "会说话的软盘" and String(archive.get("metric", "")) == "deliver"
		and String(archive.get("item", "")) == "black_floppy" and String(archive.get("npc", "")) == "scavenger"
		and int(archive.get("reward", 0)) == 1400 and String(archive.get("requires", "")) == "survey"
		and String(archive.get("kind", "")) == "委托" and String(archive.get("department", "")) == "勘探组",
		"交付型委托 archive：勘探组 / deliver / black_floppy / scavenger / 1400 / requires survey")
	_check(String(LootCatalog.item_def("black_floppy").get("tag", "")) == "任务", "黑色软盘阵列是任务道具")


func _test_open_and_navigation() -> void:
	_fresh()
	var nid: int = int(_neutral_at(Vector2i(5, 6)).get("id", -1))
	_check(nid >= 0, "测试场摆有拾荒客")
	# 1) 不邻接 / 不存在的目标 → 拒绝且不耗回合
	_place_player(Vector2i(1, 6))
	var not_near := OpenDialogueCommand.new(nid)
	a.send_command(not_near)
	_check(not not_near.applied and not_near.reason != "" and not _dm.active, "不邻接不能对话")
	var ghost := OpenDialogueCommand.new(99999)
	a.send_command(ghost)
	_check(not ghost.applied and not _dm.active, "不存在的目标不能对话")
	# 2) 相邻：打开对话，0 回合、世界静止
	_place_player(Vector2i(4, 6))
	var open_cmd := OpenDialogueCommand.new(nid)
	a.send_command(open_cmd)
	_check(open_cmd.applied and _dm.active and _dm.npc_id == nid and _dm.dialog_id == "scavenger" and _dm.node_id == "root",
		"相邻按 F 打开对话：停在 root")
	_check(_model.turn == 0 and _model.phase == "player", "打开对话 0 回合、不进敌方阶段")
	# 3) 选项过滤：未接取委托 / 无道具 → 没有交付项；trade / rumor / leave
	var neutral: Dictionary = _model.neutral_by_id(nid)
	var opts: Array[Dictionary] = _ds.options_for("scavenger", "root", neutral)
	var ids: Array[String] = []
	for opt: Dictionary in opts:
		ids.append(String(opt.get("id", "")))
	_check(ids == ["trade", "rumor", "leave"], "root 选项：trade / rumor / leave（无交付项）")
	_check(String(opts[0].get("tone", "")) == "normal" and String(opts[1].get("tone", "")) == "new" and String(opts[2].get("tone", "")) == "normal",
		"tone：未读分支 = new（金 ◆），直接动作 = normal（白 ·）")
	# 4) 伪造 / 不可见选项：无效
	var forged := ChooseDialogueCommand.new("deliver_floppy")
	a.send_command(forged)
	_check(not forged.applied and _dm.active and _dm.node_id == "root" and not _dm.read.has("scavenger:root:deliver_floppy"),
		"不可见的交付项伪造选择无效")
	var bogus := ChooseDialogueCommand.new("nope")
	a.send_command(bogus)
	_check(not bogus.applied and _dm.active and _dm.node_id == "root", "不存在的选项无效")
	# 5) goto：选 rumor → 到 rumor 节点；已读记录
	var rumor := ChooseDialogueCommand.new("rumor")
	a.send_command(rumor)
	_check(rumor.applied and _dm.active and _dm.node_id == "rumor" and _model.turn == 0, "选 rumor 跳到 rumor 节点（0 回合）")
	_check(_dm.is_read("scavenger", "root", "rumor"), "选过的选项记入已读")
	_check(_option_ids() == ["back"], "rumor 节点只有「明白了」")
	# 6) 返回 root：rumor 选项变灰（read）
	var back := ChooseDialogueCommand.new("back")
	a.send_command(back)
	_check(back.applied and _dm.active and _dm.node_id == "root", "选 back 回到 root")
	var back_opts: Array[Dictionary] = _ds.options_for("scavenger", "root", neutral)
	_check(String(back_opts[1].get("id", "")) == "rumor" and String(back_opts[1].get("tone", "")) == "read", "已读分支 tone = read（灰 ◇）")
	# 7) end：离开关闭
	var leave := ChooseDialogueCommand.new("leave")
	a.send_command(leave)
	_check(leave.applied and not _dm.active and _model.turn == 0, "选「走了」关闭对话（0 回合）")
	_check(_dm.is_read("scavenger", "root", "leave"), "离开选项也记已读")
	# 8) Esc = CloseDialogueCommand；重复关闭无效
	var reopen := OpenDialogueCommand.new(nid)
	a.send_command(reopen)
	_check(reopen.applied and _dm.active and _dm.node_id == "root", "再次打开对话")
	var close := CloseDialogueCommand.new()
	a.send_command(close)
	_check(close.applied and not _dm.active and _dm.npc_id == -1 and _dm.node_id == "", "关闭命令清空会话状态")
	var close_again := CloseDialogueCommand.new()
	a.send_command(close_again)
	_check(not close_again.applied, "重复关闭无效")
	# 9) 已被激怒的中立者不可对话
	GxWriteGuard.begin()
	_model.damage_neutral(nid, 10)
	GxWriteGuard.end()
	_check(not _model.neutral_by_id(nid).is_empty(), "受伤但未死仍处和平")
	var provoke := AttackCommand.new()
	_place_player(Vector2i(4, 6))
	_arm_for_provoke()
	a.send_command(provoke)
	_check(_model.neutral_by_id(nid).is_empty(), "攻击后中立者迁入敌对")
	var angry := OpenDialogueCommand.new(nid)
	a.send_command(angry)
	_check(not angry.applied and not _dm.active, "敌对后不能对话")
	_resolve_enemy_phase()


func _arm_for_provoke() -> void:
	GxWriteGuard.begin()
	_model.set_energy(5)
	_model.set_equipped("orange")
	GxWriteGuard.end()


func _test_trade_option() -> void:
	var t1 := _item("tape", 0, 0)
	var t2 := _item("tape", 1, 0)
	var t3 := _item("tape", 2, 0)
	_fresh([t1, t2, t3])
	_check(_model.get_loadout().size() == 3, "消耗品进入补给栏")
	_place_player(Vector2i(4, 6))
	var nid: int = int(_neutral_at(Vector2i(5, 6)).get("id", -1))
	a.send_command(OpenDialogueCommand.new(nid))
	_check(_dm.active and _dm.node_id == "root", "打开对话")
	var trade := ChooseDialogueCommand.new("trade")
	a.send_command(trade)
	_check(trade.applied and trade.traded and not _dm.active, "trade 选项：关闭对话并转交交易命令")
	_check(_model.turn == 1 and _model.phase == "enemy", "交易仍花 1 回合并进入敌方阶段")
	_check(_bag.item_by_uid(int(t1.uid)).is_empty() and _bag.item_count() == 3 and _has_log("trade", "换得"), "交出 1 件消耗品、换回 1 件物品（件数不变）")
	var obtained := 0
	for item: Dictionary in _bag.get_items():
		var item_uid: int = int(item.get("uid", 0))
		if item_uid != int(t1.uid) and item_uid != int(t2.uid) and item_uid != int(t3.uid):
			obtained += 1
			_check(String(LootCatalog.item_def(String(item.get("def_id", ""))).get("tier", "")) == "green", "换到的是绿档物品")
	_check(obtained == 1, "只换回 1 件新物品")
	_check(int(_neutral_at(Vector2i(5, 6)).get("traded", 0)) == 1 and _model.neutral_count() == 1, "交易计数 +1、不激怒中立者")
	_check(_dm.is_read("scavenger", "root", "trade"), "trade 选项记已读")
	_resolve_enemy_phase()
	# 第二次交易
	a.send_command(OpenDialogueCommand.new(nid))
	var trade2 := ChooseDialogueCommand.new("trade")
	a.send_command(trade2)
	_check(trade2.traded and _model.turn == 2 and int(_neutral_at(Vector2i(5, 6)).get("traded", 0)) == 2, "第二次交易仍生效并耗 1 回合")
	_resolve_enemy_phase()
	# 货换完：开场节点换成 root_empty，trade 选项消失，伪造无效
	a.send_command(OpenDialogueCommand.new(nid))
	_check(_dm.active and _dm.node_id == "root_empty", "货换完后开场改用 root_empty")
	var ids := _option_ids()
	_check(ids == ["rumor", "leave"], "root_empty 没有 trade 选项")
	var forged := ChooseDialogueCommand.new("trade")
	a.send_command(forged)
	_check(not forged.applied and _dm.active and _model.turn == 2, "余货为 0 时伪造 trade 无效")
	a.send_command(CloseDialogueCommand.new())


func _test_deliver() -> void:
	# 1) 未接取 / 未解锁：交付选项不显示
	_fresh([_item("black_floppy", 0, 0)])
	_place_player(Vector2i(4, 6))
	var nid: int = int(_neutral_at(Vector2i(5, 6)).get("id", -1))
	_check(_ops.status("archive") == "未解锁", "archive 初始未解锁（需先完成 survey）")
	a.send_command(OpenDialogueCommand.new(nid))
	_check(_option_ids() == ["trade", "rumor", "leave"], "未解锁：没有交付项")
	a.send_command(CloseDialogueCommand.new())
	# 2) 前置完成但尚未接取：仍无交付项
	_fresh([_item("black_floppy", 0, 0)], "unlocked")
	_place_player(Vector2i(4, 6))
	_check(_ops.status("archive") == "可接取", "survey 完成后 archive 可接取")
	a.send_command(OpenDialogueCommand.new(nid))
	_check(_option_ids() == ["trade", "rumor", "leave"], "未接取（可接取状态）也没有交付项")
	a.send_command(CloseDialogueCommand.new())
	# 3) 已接取且持有：交付项置顶 + 金色，选后扣道具 / 完成委托 / 发奖 / 跳 deliver_ok，全程 0 回合
	_fresh([_item("black_floppy", 0, 0)], "accepted")
	_place_player(Vector2i(4, 6))
	_check(_ops.status("archive") == "进行中" and _ops.tracked == "archive", "接取后 archive 进行中并被追踪")
	logs.clear()
	a.send_command(OpenDialogueCommand.new(nid))
	_check(_dm.active and _dm.node_id == "root", "接取后打开对话")
	var opts: Array[Dictionary] = _ds.options_for("scavenger", "root", _model.neutral_by_id(nid))
	_check(not opts.is_empty() and String(opts[0].get("id", "")) == "deliver_floppy" and String(opts[0].get("tone", "")) == "new",
		"交付项永远排最上面且为金色（new）")
	_check(String(opts[0].get("text", "")) == "交付：黑色软盘阵列。", "交付选项文案")
	var turn_before := _model.turn
	var deliver := ChooseDialogueCommand.new("deliver_floppy")
	a.send_command(deliver)
	_check(deliver.applied and not deliver.traded and _dm.active and _dm.node_id == "deliver_ok", "交付成功并跳到 deliver_ok 节点")
	_check(_bag.item_count() == 0, "交付扣掉 1 件黑色软盘阵列")
	_check(int(_ops.progress.get("archive", 0)) == 1 and "archive" in _ops.claimed and _ops.status("archive") == "已完成",
		"交付后委托直接已完成（不走撤离结算、无需回大厅领取）")
	_check(_ops.credits == 2600, "交付发 1400 信用（1200 + 1400）")
	_check(_ops.tracked == "" and _has_log("task", "会说话的软盘") and _has_log("task", "1400"), "清追踪并发出委托完成日志")
	_check(_model.turn == turn_before and _model.phase == "player", "交付全程 0 回合、世界静止")
	var ok := ChooseDialogueCommand.new("ok")
	a.send_command(ok)
	_check(ok.applied and not _dm.active, "选「成交」关闭对话")
	# 4) 已完成：再开对话不再出现交付项
	a.send_command(OpenDialogueCommand.new(nid))
	_check(_option_ids() == ["trade", "rumor", "leave"], "已完成委托不再显示交付项")
	a.send_command(CloseDialogueCommand.new())
	# 5) 安全箱交付：背包没有、安全箱有（升级到 3×3 才放得下 2×3 软盘）
	_fresh([], "accepted")
	GxWriteGuard.begin()
	_vault.apply_level(4)
	_vault.clear()
	_vault.add_item({"uid": _next_uid(), "def_id": "black_floppy", "x": 0, "y": 0, "rotated": false})
	GxWriteGuard.end()
	_check(_vault.item_count() == 1 and _ops.status("archive") == "进行中", "场景：软盘在 3×3 安全箱里")
	_place_player(Vector2i(4, 6))
	a.send_command(OpenDialogueCommand.new(nid))
	var vault_deliver := ChooseDialogueCommand.new("deliver_floppy")
	a.send_command(vault_deliver)
	_check(vault_deliver.applied and _vault.item_count() == 0 and _bag.item_count() == 0, "背包没有时从安全箱交付（扣安全箱那件）")
	_check(_ops.status("archive") == "已完成" and _ops.credits == 1200 + 1400, "安全箱交付同样完成并发奖")
	a.send_command(CloseDialogueCommand.new())
	# 6) 接取但未持有：没有交付项，伪造无效
	_fresh([], "accepted")
	GxWriteGuard.begin()
	_vault.clear()
	_vault.apply_level(1)
	GxWriteGuard.end()
	_place_player(Vector2i(4, 6))
	a.send_command(OpenDialogueCommand.new(nid))
	_check(_option_ids() == ["trade", "rumor", "leave"], "未持有道具时没有交付项")
	var no_item := ChooseDialogueCommand.new("deliver_floppy")
	a.send_command(no_item)
	_check(not no_item.applied and _dm.active and _dm.node_id == "root" and _ops.credits == 1200 and _ops.status("archive") == "进行中",
		"未持有道具时伪造交付无效")
	a.send_command(CloseDialogueCommand.new())
	# 7) 撤离结算不累加 deliver 型任务（metrics 里没有 deliver 键）
	_fresh([], "accepted")
	GxWriteGuard.begin()
	_model.set_player_pos(_model.exit_cell)
	_model.exit_progress = _model.exit_required
	GxWriteGuard.end()
	a.send_command(FinishRaidCommand.new())
	_check(_model.report.get("success", false), "撤离结算成功")
	_check(int(_ops.progress.get("archive", 0)) == 0 and _ops.status("archive") == "进行中", "撤离结算不推进 deliver 型任务")


# ---------------------------------------------------------------- DialogueLayer 纯视图

func _layer_present(layer: DialogueLayer, sig: String, text: String, options: Array) -> void:
	layer.present(sig, "拾荒客", "拾", text, options)


func _test_layer() -> void:
	var scene := load("res://scenes/ui/dialogue_layer.tscn") as PackedScene
	_check(scene != null, "DialogueLayer 场景可加载")
	var layer := scene.instantiate() as DialogueLayer
	root.add_child(layer)
	_check(not layer.visible, "对话层初始隐藏")
	var chosen: Array[String] = []
	layer.option_chosen.connect(func(id: String) -> void: chosen.append(id))
	var opts: Array = [
		{"id": "deliver_floppy", "text": "交付：黑色软盘阵列。", "tone": "new", "action": "deliver"},
		{"id": "rumor", "text": "这一带有什么值得跑的？", "tone": "read", "action": ""},
		{"id": "leave", "text": "走了。", "tone": "normal", "action": "end"},
	]
	_layer_present(layer, "scavenger:root", "别站在风口。你身上有我要的东西吗？", opts)
	_check(layer.visible, "present 后对话层可见")
	_check(layer.option_count() == 3 and layer.option_ids() == ["deliver_floppy", "rumor", "leave"], "选项列表注入")
	_check(layer.option_text(0).begins_with("◆") and layer.option_text(0).contains("交付"), "金色语义（可交付）= ◆")
	_check(layer.option_text(1).begins_with("◇"), "已读语义 = ◇")
	_check(layer.option_text(2).begins_with("·"), "普通动作 = ·")
	_check(layer.is_typing() and layer.text_label.visible_characters == 0, "打字机从头开始")
	_check(layer.is_locked(), "进场锁输入")
	# 空格：先跳完打字，不确认选项
	_check(layer.handle_key(KEY_SPACE), "空格被消费")
	_check(not layer.is_typing() and layer.text_label.visible_characters == -1 and chosen.is_empty(), "打字中按空格只跳完文本不选选项")
	# 方向键循环高亮 + F 确认，Enter 不确认
	layer.handle_key(KEY_DOWN)
	_check(layer.highlight_index() == 1, "↓ 下移高亮")
	layer.handle_key(KEY_DOWN)
	layer.handle_key(KEY_DOWN)
	_check(layer.highlight_index() == 0, "高亮在列表内循环")
	layer.handle_key(KEY_DOWN)
	layer.handle_key(KEY_ENTER)
	_check(chosen.is_empty(), "Enter 不确认当前高亮选项")
	layer.handle_key(KEY_F)
	_check(chosen == ["rumor"], "F 确认当前高亮选项")
	# 数字键直选
	chosen.clear()
	layer.handle_key(KEY_3)
	_check(chosen == ["leave"], "数字键 3 直选第三项")
	# 同签名不重播打字机 / 换节点重播并替换选项
	chosen.clear()
	_layer_present(layer, "scavenger:root", "别站在风口。你身上有我要的东西吗？", opts)
	_check(not layer.is_typing(), "同签名刷新不重播打字机")
	_layer_present(layer, "scavenger:rumor", "旧井口往下是沉降货舱，限时。", [{"id": "back", "text": "明白了。", "tone": "new", "action": ""}])
	_check(layer.is_typing() and layer.option_count() == 1 and layer.option_ids() == ["back"], "换节点：文本与选项一起替换")
	layer.handle_key(KEY_SPACE)
	layer.click_option(0)
	_check(chosen == ["back"], "鼠标点击选项发出 option_chosen")
	# 黑边动画：滑入后上黑边 = 画面高度 10%（1280×720 画布 → 72px）；收起后隐藏并归零
	await create_timer(0.26).timeout
	var view_h: float = maxf(layer.size.y, 1.0)
	var expect_bar: float = view_h * DialogueLayer.BAR_RATIO
	_check(layer.top_bar.offset_bottom > 0.0 and absf(layer.top_bar.offset_bottom - expect_bar) <= 1.0
		and is_equal_approx(layer.bottom_bar.offset_top, -layer.top_bar.offset_bottom),
		"黑边滑入到画面高度 10%%（%d / %d px）" % [int(layer.top_bar.offset_bottom), int(view_h)])
	await process_frame
	# v1.3 布局修订：对话语句是单行居中「说话人：正文」（名字在左、正文在右）显示在底部黑条里；
	# 选项列在屏幕右下侧、黑条上沿之上（参考巫师三）
	_check(layer.text_label.global_position.y >= layer.size.y - expect_bar - 2.0, "对话语句显示在底部黑条内（y=%d / 黑条上沿 %d）" % [int(layer.text_label.global_position.y), int(layer.size.y - expect_bar)])
	_check(layer.speaker_label.get_global_rect().end.x <= layer.text_label.global_position.x + 0.5, "说话人名在正文左边（名字：正文）")
	_check(absf(layer.speaker_label.get_global_rect().get_center().y - layer.text_label.get_global_rect().get_center().y) <= 3.0, "说话人名与正文同一行")
	_check(layer.line_box.alignment == BoxContainer.ALIGNMENT_CENTER, "对话行整体水平居中")
	_check(layer.options_box.global_position.x > layer.size.x * 0.5, "选项列位于屏幕右侧（x=%d / 半宽 %d）" % [int(layer.options_box.global_position.x), int(layer.size.x * 0.5)])
	_check(layer.options_box.get_global_rect().end.y <= layer.size.y - expect_bar + 1.0, "选项列在底部黑条上沿之上（底 %d / 上沿 %d）" % [int(layer.options_box.get_global_rect().end.y), int(layer.size.y - expect_bar)])
	layer.dismiss()
	await create_timer(0.32).timeout
	_check(not layer.visible and is_zero_approx(layer.top_bar.offset_bottom) and is_zero_approx(layer.bottom_bar.offset_top),
		"dismiss 后黑边滑出、对话层隐藏")
	layer.queue_free()
	await process_frame


# ---------------------------------------------------------------- 真实战斗场景

func _frames(count: int = 3) -> void:
	for i: int in range(count):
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
	var deadline := Time.get_ticks_msec() + 4000
	while current_scene != null and bool(current_scene.get("_busy")) and Time.get_ticks_msec() < deadline:
		await process_frame


## 等打字机把当前文本播完（真实时间；上限 3 秒）。
func _wait_typing(layer: DialogueLayer) -> void:
	var deadline := Time.get_ticks_msec() + 3000
	while layer.is_typing() and Time.get_ticks_msec() < deadline:
		await process_frame


func _test_scene() -> void:
	var arch := GameArchitecture.get_instance()
	var model := arch.get_model(BattleModel) as BattleModel
	var rig := arch.get_model(RigModel) as RigModel
	var bag := arch.get_model(BackpackModel) as BackpackModel
	var loot := arch.get_model(LootModel) as LootModel
	var dm := arch.get_model(DialogueModel) as DialogueModel
	arch.send_command(RigCommand.new())
	GxWriteGuard.begin()
	bag.clear()
	bag.add_item({"uid": loot.new_uid(), "def_id": "tape", "x": 0, "y": 0, "rotated": false})
	GxWriteGuard.end()
	arch.send_command(PrepareRaidCommand.new(_make_room(), rig.current()))
	change_scene_to_file("res://scenes/battle.tscn")
	await _frames(5)
	_check(current_scene != null and current_scene.name == "Battle", "进入真实战斗场景")
	if current_scene == null or current_scene.name != "Battle":
		return
	var scene := current_scene
	var layer := scene.get("_dialogue_layer") as DialogueLayer
	_check(layer != null, "战斗场景挂上 DialogueLayer")
	if layer == null:
		return
	# 走到 (4,6) 与拾荒客 (5,6) 相邻（3 步）
	for i: int in range(3):
		await _key(KEY_D)
	_check(model.player_pos == Vector2i(4, 6), "走到拾荒客旁边")
	var turn_before: int = model.turn
	# F 开对话：对话层出现、黑边滑入、HUD 提示仍在
	await _key(KEY_F)
	_check(dm.active and bool(scene.get("_dialogue_open")), "F 打开对话（模型 + 表现层）")
	await create_timer(0.3).timeout
	_check(layer.visible and layer.top_bar.offset_bottom > 1.0 and layer.bottom_bar.offset_top < -1.0, "黑边滑入")
	_check(layer.speaker_label.text == "拾荒客" and layer.option_ids() == ["trade", "rumor", "leave"], "显示拾荒客根节点选项")
	_check(layer.option_text(1).begins_with("◆") and layer.option_text(0).begins_with("·"), "选项颜色语义：未读分支 ◆、交易普通 ·")
	_check(model.turn == turn_before, "打开对话不耗回合")
	# 输入屏蔽：移动 / 背包 / 地图全被对话框吃住（对话里 W/S 是 ↑↓ 导航：高亮 0 → W 到 2 → W 到 1）
	await _key(KEY_W)
	await _key(KEY_TAB)
	await _key(KEY_M)
	_check(model.player_pos == Vector2i(4, 6) and model.turn == turn_before, "对话期间移动被屏蔽")
	_check(not bool(scene.get("_inventory_open")) and not scene.get_node("%Atlas").visible, "对话期间 Tab / M 被屏蔽")
	# 键盘选项：等打字机播完 → W 再上移一格到 rumor（高亮 1）→ F
	await _wait_typing(layer)
	_check(not layer.is_typing(), "打字机播完文本")
	await _key(KEY_W)
	_check(layer.highlight_index() == 1, "对话里 W/S 作为 ↑↓ 导航")
	await _key(KEY_F)
	await _frames(3)
	_check(dm.node_id == "rumor" and layer.signature() == "scavenger:rumor", "选 rumor 切到 rumor 节点")
	_check(layer.option_ids() == ["back"] and layer.text_label.text.contains("旧井口"), "rumor 节点文案与选项刷新")
	await _wait_typing(layer)
	await _key(KEY_F)
	await _frames(3)
	_check(dm.node_id == "root", "选「明白了」回到 root")
	await _wait_typing(layer)
	_check(layer.option_text(1).begins_with("◇"), "回 root 后已读分支变灰 ◇")
	# Esc 关闭 → 黑边滑出、输入恢复
	await _key(KEY_ESCAPE)
	_check(not dm.active and not bool(scene.get("_dialogue_open")), "Esc 关闭对话")
	await create_timer(0.3).timeout
	_check(not layer.visible, "关闭后对话层隐藏")
	var turn_closed: int = model.turn
	await _key(KEY_W)
	_check(model.player_pos == Vector2i(4, 5) and model.turn == turn_closed + 1, "关闭对话后移动恢复")
	await _key(KEY_S)
	_check(model.player_pos == Vector2i(4, 6), "走回拾荒客旁边")
	# 通过对话选项交易：关对话 + 仍 1 回合、交 1 件消耗品换 1 件绿品
	var turn_trade: int = model.turn
	var tape_uid: int = int(bag.get_items()[0].get("uid", -1))
	await _key(KEY_F)
	await create_timer(0.3).timeout
	_check(bool(scene.get("_dialogue_open")), "再次打开对话")
	await _wait_typing(layer)
	await _key(KEY_F)
	_check(not dm.active and model.turn == turn_trade + 1, "对话 trade 选项：关对话且仍耗 1 回合")
	_check(bag.item_by_uid(tape_uid).is_empty() and bag.item_count() == 1, "交易交出消耗品、换回 1 件物品")
	var neutral_traded := 0
	for neutral: Dictionary in model.get_neutrals():
		neutral_traded = int(neutral.get("traded", 0))
	_check(neutral_traded == 1, "交易计数 +1")
	await create_timer(0.3).timeout
	_check(not layer.visible, "交易后对话层收起")
	# 结束：释放场景
	scene.queue_free()
	await _frames(3)
