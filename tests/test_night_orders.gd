extends SceneTree
## 真任务库、真场景和真 Command。用受控夹具缩短长途行走，不修改原图或玩家文件。
var failed := 0
var a := GameArchitecture.new()
var model: BattleModel
var ops: OperationsModel
var relay: RaidRoom
var basin: RaidRoom


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
		print("FAIL: ", message)


func _run() -> void:
	a.initialize()
	model = a.get_model(BattleModel)
	ops = a.get_model(OperationsModel)
	relay = QuestLibrary.room(NightOrders.RELAY)
	basin = QuestLibrary.room(NightOrders.BASIN)
	for task: Dictionary in NightOrders.TASKS:
		var error := QuestLibrary.validate(task)
		check(error.is_empty(), str(task.id) + " " + error)
	if failed == 0:
		_campaign()
		_disk_and_conflict()
		await _workshop()
	a.deinitialize()
	print("NIGHT_ORDERS: all passed" if failed == 0 else "NIGHT_ORDERS: %d failures" % failed)
	quit(int(failed != 0))


func _at(pos: Vector2i) -> void:
	GxWriteGuard.begin()
	model.set_player_pos(pos)
	GxWriteGuard.end()


func _exit() -> void:
	_at(model.exit_cell)
	GxWriteGuard.begin()
	model.set_phase("player")
	model.exit_progress = model.exit_required
	GxWriteGuard.end()
	a.send_command(FinishRaidCommand.new())
	check(model.report.get("success", false), "成功撤离夹具")


func _talk(target: Vector2i, adjacent: Vector2i) -> void:
	var npc := model.neutral_at(target)
	check(not npc.is_empty() and not model.order_line(target).is_empty(), "指定人物、任务台词")
	if npc.is_empty():
		return
	_at(adjacent)
	a.send_command(OpenDialogueCommand.new(npc.id))
	a.send_command(CloseDialogueCommand.new())


func _campaign() -> void:
	var original := relay.features()
	a.send_command(SetupBattleCommand.new("test", relay))
	check(model.quest_jobs.is_empty() and model.neutral_count() == 0, "未接取不叠加")
	a.send_command(FinishRaidCommand.new(true))
	a.send_command(OperationsCommand.new("accept", "night_mail"))
	check(ops.status("night_mail") == "进行中", "接取首张工作票")
	a.send_command(SetupBattleCommand.new("test", basin))
	check(model.quest_jobs.is_empty(), "错图不生效")
	_exit()
	check(ops.progress.get("night_mail", 0) == 0, "错图撤离不推进")
	for retry: int in range(2):
		a.send_command(SetupBattleCommand.new("test", relay))
		check(model.active_room != relay and not model.quest_done.has("night_mail"), "重建独立投影")
		_talk(Vector2i(2, 5), Vector2i(2, 6))
		check(model.quest_done.has("night_mail") and model.turn == 0, "对话完成且不耗时")
		if retry == 0:
			a.send_command(FinishRaidCommand.new(true))
			check(ops.progress.get("night_mail", 0) == 0, "放弃重试不提交")
		else:
			_exit()
	check(ops.progress.get("night_mail", 0) == 1 and relay.features() == original, "同局仅推进一次，不写回原图")
	a.send_command(SetupBattleCommand.new("test", basin))
	var letter := Vector2i(7, 21)
	check(model.quest_items.has(letter) and not model.devices.has(letter) and not model.pickups.has(letter), "屏蔽地刺、信封独占")
	check(basin.points[letter] == "teeth", "原图地刺保留")
	_at(letter)
	check(model.quest_items.is_empty() and model.quest_done.has("night_mail"), "真实走格拾取")
	_exit()
	var before := ops.credits
	a.send_command(OperationsCommand.new("claim", "night_mail"))
	a.send_command(OperationsCommand.new("claim", "night_mail"))
	check(ops.credits == before + 850 and ops.status("night_switch") == "可接取", "领奖一次与前置解锁")
	a.send_command(OperationsCommand.new("accept", "night_switch"))
	a.send_command(SetupBattleCommand.new("test", relay))
	var door := Vector2i(4, 4)
	check(model.sub_portal_target(door) == NightOrders.EXCHANGE and model.get_chests().is_empty(), "固定箱替换为门")
	_at(door)
	a.send_command(EnterSubRoomCommand.new(door))
	check(model.in_sub_room() and model.quest_done.is_empty(), "进门还不算完成")
	_at(model.exit_cell)
	a.send_command(ExitSubRoomCommand.new())
	check(not model.in_sub_room() and model.quest_done.has("night_switch"), "正确返回主图才达标")
	_exit()
	a.send_command(SetupBattleCommand.new("test", QuestLibrary.room(NightOrders.TIDAL)))
	var pos := Vector2i(10, 27)
	_at(pos + Vector2i.LEFT)
	var found := false
	for box: Dictionary in model.get_chests():
		if box.pos != pos:
			continue
		found = true
		check(box.tier == "blue", "底图白箱已替换")
		a.send_command(OpenContainerCommand.new(box.container_id))
		for n: int in range(20):
			GxWriteGuard.begin()
			model.set_phase("player")
			GxWriteGuard.end()
			a.send_command(SearchDeathChestCommand.new(box.container_id))
			if model.quest_done.has("night_switch"):
				break
	check(found and model.quest_done.has("night_switch"), "指定容器搜完才记数")
	_exit()
	a.send_command(OperationsCommand.new("claim", "night_switch"))
	a.send_command(OperationsCommand.new("accept", "night_reply"))
	a.send_command(SetupBattleCommand.new("test", relay))
	check(model.get_chests().size() == 1 and model.sub_portals.is_empty(), "前一阶段覆层退出")
	_talk(Vector2i(8, 1), Vector2i(7, 1))
	_exit()
	a.send_command(OperationsCommand.new("claim", "night_reply"))
	check(ops.status("night_reply") == "已完成", "整条夜班邮路可完成")
	a.send_command(SetupBattleCommand.new("test", relay))
	check(model.active_room == relay and model.quest_targets.is_empty() and relay.features() == original, "原图完整恢复")
	a.send_command(FinishRaidCommand.new(true))


func _disk_and_conflict() -> void:
	var t: Dictionary = NightOrders.TASKS[0].duplicate(true)
	t.id = "paper_a"
	t.stages.resize(1)
	t.target = 1
	check(QuestLibrary.save_task(t).is_empty(), "首存")
	t.title = "修订后的邮袋"
	check(QuestLibrary.save_task(t).is_empty(), "二次保存")
	QuestLibrary.reload()
	check(OperationsCatalog.task(t.id).get("title") == t.title, "重读 JSON 后进目录")
	var other := t.duplicate(true)
	other.id = "paper_b"
	check(QuestLibrary.save_task(other).is_empty(), "第二张本地工作票")
	a.send_command(OperationsCommand.new("accept", t.id))
	a.send_command(OperationsCommand.new("accept", other.id))
	var result := QuestLayers.compose(relay, ops)
	check(result.jobs.has(other.id) and not result.jobs.has(t.id) and result.skipped.size() == 1, "追踪优先，冲突整单拒绝")
	other.requires = "paper_a"
	check(QuestLibrary.save_task(other).is_empty(), "接上前置")
	t.requires = "paper_b"
	check(not QuestLibrary.validate(t).is_empty(), "不准循环依赖")
	t.requires = ""
	t.stages[0].ops[0].x = 0
	check(not QuestLibrary.validate(t).is_empty(), "拒绝墙上点位")
	t.id = "../not_an_id"
	check(not QuestLibrary.save_task(t).is_empty(), "拒绝非法标识")
	check(not QuestLibrary.is_room_key("user://sectors/../oops.cfg"), "只解析本项目地图键")


func _workshop() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await process_frame
	await process_frame
	var home := current_scene
	home.get_node("%TasksTab").pressed.emit()
	var ui := root.get_node("UIManager")
	home.get_node("%QuestEditor").pressed.emit()
	# SceneTree --script 在 autoload 之前编译；入树后再解析带 UIManager 的工作台。
	var panel: Variant = ui.call("get_top")
	check(panel != null and panel.has_method("_validate"), "委托板入口打开真实编辑器")
	if panel == null:
		return
	panel._open("night_mail", true)
	panel._edit("id", "handoff")
	panel._validate(true)
	await process_frame
	await process_frame
	check(OperationsCatalog.task("handoff").get("target") == 2 and ui.call("stack_size") == 0, "样例复制、存盘、退栈")
	var page := home.get_node("%TasksPage") as OperationsPanel
	check(page._selected == "handoff" and page.visible, "自动定位自制委托")
	page.action_requested.emit("accept", "handoff")
	check(home.get("_room") == relay and home.get("_operations").status("handoff") == "进行中", "接取即选中目标地图")
	change_scene_to_file("res://scenes/start.tscn")
	await process_frame
	await process_frame
