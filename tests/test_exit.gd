extends SceneTree
## 撤离点条件框架（规则书 v1.1）：ExitCatalog 数据表、RaidRoom.exit_conditions 校验与存档、
## 四类内建条件（空手 / 上交信用 / 世界标记闸门 / 清场）、未满足时 AdvanceRaidCommand(extract) 被拒、
## 撤离成功时扣信用、条件/世界标记进快照。
## （站在开放撤离点上自动读条的实机行为由 tests/test_field_flow.gd 用真实场景计时器覆盖。）

var a := GameArchitecture.new()
var failed := 0
var _model: BattleModel
var _system: BattleSystem
var _bag: BackpackModel
var _ops: OperationsModel
var _uid := 7000


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, message: String) -> void:
	if not value:
		failed += 1
		print("FAIL: ", message)


func _run() -> void:
	a.initialize()
	_model = a.get_model(BattleModel) as BattleModel
	_system = a.get_system(BattleSystem) as BattleSystem
	_bag = a.get_model(BackpackModel) as BackpackModel
	_ops = a.get_model(OperationsModel) as OperationsModel
	_test_catalog_and_validation()
	_test_library_roundtrip()
	_test_default_open()
	_test_flag_condition()
	_test_credits_condition()
	_test_backpack_empty_condition()
	_test_enemies_clear_condition()
	_test_multiple_conditions()
	_test_snapshot_flags()
	a.deinitialize()
	print("EXIT: all passed" if failed == 0 else "EXIT: %d failures" % failed)
	quit(0 if failed == 0 else 1)


## 10×8 无障碍测试场；exit (8,1)、spawn (1,6)，exit_turns 3、时限 40；可选条件与敌人。
func _make_room(conditions: Array = [], with_enemy: bool = false) -> RaidRoom:
	var rows: Array[String] = ["##########"]
	for y: int in range(1, 7):
		var line := "#"
		for x: int in range(1, 9):
			line += "bop"[(x + y) % 3]
		line += "#"
		rows.append(line)
	rows.append("##########")
	var room := RaidRoom.new()
	room.title = "撤离条件测试场"
	room.brief = "撤离条件测试"
	room.terrain = "\n".join(rows)
	room.spawn = Vector2i(1, 6)
	room.exit_cell = Vector2i(8, 1)
	room.cache_cell = RaidRoom.OFF
	room.melee = RaidRoom.OFF
	room.crossbow = RaidRoom.OFF
	room.points = {Vector2i(7, 2): "melee"} if with_enemy else {}
	room.turn_limit = 40
	room.exit_turns = 3
	room.turn_pickups = 0
	room.exit_conditions = conditions
	return room


func _setup(room: RaidRoom) -> void:
	GxWriteGuard.begin()
	_bag.clear()
	_ops.credits = 1200
	GxWriteGuard.end()
	a.send_command(SetupBattleCommand.new(room.title, room))


func _at_exit() -> void:
	GxWriteGuard.begin()
	_model.set_player_pos(_model.exit_cell)
	GxWriteGuard.end()


func _test_catalog_and_validation() -> void:
	for kind: String in ["backpack_empty", "credits", "flag", "enemies_clear"]:
		_check(ExitCatalog.has_condition(kind), "撤离条件已定义：" + kind)
	_check(not ExitCatalog.has_condition("pay_coins"), "未定义条件判否")
	_check(ExitCatalog.validate_condition({"type": "backpack_empty"}) == "", "空手条件合法")
	_check(ExitCatalog.validate_condition({"type": "credits", "amount": 150}) == "", "信用条件合法")
	_check(ExitCatalog.validate_condition({"type": "flag", "flag": "gate_open", "label": "打开闸门"}) == "", "标记条件合法")
	_check(ExitCatalog.validate_condition({"type": "enemies_clear"}) == "", "清场条件合法")
	_check(ExitCatalog.validate_condition({"type": "nope"}).contains("未知撤离条件"), "未知类型被拒")
	_check(ExitCatalog.validate_condition("empty").contains("必须是字典"), "非字典被拒")
	_check(not ExitCatalog.validate_condition({"type": "credits"}).is_empty(), "信用条件缺 amount 被拒")
	_check(not ExitCatalog.validate_condition({"type": "credits", "amount": 0}).is_empty(), "信用条件 amount=0 被拒")
	_check(not ExitCatalog.validate_condition({"type": "credits", "amount": 3.5}).is_empty(), "信用条件小数被拒")
	_check(not ExitCatalog.validate_condition({"type": "flag"}).is_empty(), "标记条件缺 flag 被拒")
	_check(not ExitCatalog.validate_condition({"type": "flag", "flag": "  "}).is_empty(), "标记条件空 flag 被拒")
	# 关卡校验接上条件校验
	var room := _make_room([{"type": "credits", "amount": 150}])
	_check(room.problem().is_empty(), "带合法撤离条件的关卡通过校验")
	room = _make_room([{"type": "credits", "amount": 0}])
	_check(not room.problem().is_empty(), "带非法撤离条件的关卡校验失败")
	room = _make_room([{"type": "flag", "flag": "gate_open", "label": "打开闸门"}])
	_check(room.problem().is_empty(), "带标记条件的关卡通过校验")


func _test_library_roundtrip() -> void:
	var folder := "res://.godot/exit-test-%d/" % Time.get_ticks_usec()
	_check(DirAccess.make_dir_recursive_absolute(folder) == OK, "临时目录")
	var room := _make_room([{"type": "credits", "amount": 200}, {"type": "flag", "flag": "gate_open", "label": "打开闸门"}])
	_check(RoomLibrary.store(room, folder) == OK, "写入带撤离条件的关卡")
	var file := folder + room.title.sha256_text() + ".cfg"
	var read := RoomLibrary.read(file)
	_check(read != null and read.exit_conditions == room.exit_conditions, "读回 exit_conditions 一致")
	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(folder)


func _test_default_open() -> void:
	_setup(_make_room())
	_check(_system.exit_unmet(_model).is_empty() and _system.exit_is_open(_model), "无条件时撤离点默认开放")
	_check(_model.exit_conditions.is_empty(), "无条件关卡模型 exit_conditions 为空")


func _test_flag_condition() -> void:
	_setup(_make_room([{"type": "flag", "flag": "gate_open", "label": "打开闸门"}]))
	_check(_system.exit_unmet(_model) == ["需要先打开闸门"], "闸门未开：HUD 提示「需要先打开闸门」")
	_check(not _system.exit_is_open(_model), "闸门未开：撤离点锁定")
	_at_exit()
	a.send_command(AdvanceRaidCommand.new(true))
	_check(_model.turn == 0 and _model.exit_progress == 0 and _model.phase == "player", "撤离点锁定时推进撤离无效（不扣回合）")
	GxWriteGuard.begin()
	_model.set_flag("gate_open")
	GxWriteGuard.end()
	_check(_model.has_flag("gate_open") and _system.exit_is_open(_model), "set_flag 后撤离点开放")
	a.send_command(AdvanceRaidCommand.new(true))
	_check(_model.exit_progress == 1 and _model.turn == 1, "开放后推进撤离成功 +1 拍")
	GxWriteGuard.begin()
	_model.set_flag("gate_open", false)
	GxWriteGuard.end()
	_check(not _model.has_flag("gate_open") and not _system.exit_is_open(_model), "清除标记后重新锁定")
	a.send_command(AdvanceRaidCommand.new(true))
	_check(_model.exit_progress == 1 and _model.turn == 1, "重新锁定后不再推进")
	# 没站在信标上：即使开放也无效
	_setup(_make_room())
	a.send_command(AdvanceRaidCommand.new(true))
	_check(_model.exit_progress == 0 and _model.turn == 0, "不在信标上推进撤离无效")


func _test_credits_condition() -> void:
	_setup(_make_room([{"type": "credits", "amount": 200}]))
	GxWriteGuard.begin()
	_ops.credits = 100
	GxWriteGuard.end()
	_check(_system.exit_unmet(_model) == ["需上交 200 据点信用（当前 100）"], "信用不足：提示需上交 / 当前值")
	_at_exit()
	a.send_command(AdvanceRaidCommand.new(true))
	_check(_model.exit_progress == 0 and _model.turn == 0, "信用不足时不能推进撤离")
	GxWriteGuard.begin()
	_ops.credits = 500
	GxWriteGuard.end()
	_check(_system.exit_is_open(_model), "信用足够后撤离点开放")
	for i: int in range(3):
		a.send_command(AdvanceRaidCommand.new(true))
	_check(not _model.report.is_empty() and bool(_model.report.get("success", false)) and _model.report.get("cause") == "撤离成功", "3 拍读条完成 → 撤离成功")
	_check(int(_model.report.get("exit_cost", 0)) == 200, "报告记录信标费用 200")
	# 500 - 200（上交）+ 150（成功撤离报酬） = 450
	_check(_ops.credits == 450, "撤离成功时扣除 200 信用（并结算 +150 报酬），实际 %d" % _ops.credits)
	_check(_model.exit_progress == 3 and _model.phase == "extracted", "撤离进度与阶段正确")


func _test_backpack_empty_condition() -> void:
	_setup(_make_room([{"type": "backpack_empty"}]))
	GxWriteGuard.begin()
	_bag.add_item({"uid": _uid, "def_id": "ration", "x": 0, "y": 0})
	GxWriteGuard.end()
	_check(_system.exit_unmet(_model) == ["背包必须为空（当前 1 件）"], "背包有货：提示背包必须为空")
	_at_exit()
	a.send_command(AdvanceRaidCommand.new(true))
	_check(_model.exit_progress == 0 and _model.turn == 0, "背包没清空不能推进撤离")
	GxWriteGuard.begin()
	_bag.clear()
	GxWriteGuard.end()
	_check(_system.exit_is_open(_model), "清空背包后撤离点开放")
	a.send_command(AdvanceRaidCommand.new(true))
	_check(_model.exit_progress == 1 and _model.turn == 1, "清空背包后可推进撤离")


func _test_enemies_clear_condition() -> void:
	_setup(_make_room([{"type": "enemies_clear"}], true))
	_check(_model.enemy_count() == 1, "测试场有 1 个敌人")
	_check(_system.exit_unmet(_model) == ["需清除场上全部敌人（剩 1）"], "有敌人：提示需清场")
	_at_exit()
	a.send_command(AdvanceRaidCommand.new(true))
	_check(_model.exit_progress == 0 and _model.turn == 0, "未清场不能推进撤离")
	GxWriteGuard.begin()
	for e: Dictionary in _model.get_enemies():
		_model.damage_enemy(int(e["id"]), 999)
	GxWriteGuard.end()
	_check(_system.exit_is_open(_model), "清场后撤离点开放")


func _test_multiple_conditions() -> void:
	_setup(_make_room([
		{"type": "flag", "flag": "gate_open", "label": "打开闸门"},
		{"type": "credits", "amount": 100},
	]))
	GxWriteGuard.begin()
	_ops.credits = 50
	GxWriteGuard.end()
	var unmet: Array[String] = _system.exit_unmet(_model)
	_check(unmet.size() == 2 and unmet.has("需要先打开闸门") and unmet.has("需上交 100 据点信用（当前 50）"), "多条件同时列出：%s" % str(unmet))
	GxWriteGuard.begin()
	_model.set_flag("gate_open")
	GxWriteGuard.end()
	_check(_system.exit_unmet(_model) == ["需上交 100 据点信用（当前 50）"], "满足一个后仍列剩下的")
	GxWriteGuard.begin()
	_ops.credits = 100
	GxWriteGuard.end()
	_check(_system.exit_is_open(_model), "全部满足后开放")
	_check(ExitCatalog.credits_cost(_model.exit_conditions) == 100, "credits_cost 汇总上交信用")


func _test_snapshot_flags() -> void:
	_setup(_make_room([{"type": "flag", "flag": "gate_open", "label": "打开闸门"}]))
	GxWriteGuard.begin()
	_model.set_flag("gate_open")
	GxWriteGuard.end()
	var snap: Dictionary = _model.capture_raid_snapshot()
	GxWriteGuard.begin()
	_model.begin_level("cleared", 4, 4)
	GxWriteGuard.end()
	_check(not _model.has_flag("gate_open") and _model.exit_conditions.is_empty(), "begin_level 清掉标记与条件")
	GxWriteGuard.begin()
	_model.restore_raid_snapshot(snap)
	GxWriteGuard.end()
	_check(_model.has_flag("gate_open"), "快照恢复世界标记")
	_check(_model.exit_conditions.size() == 1 and String(_model.exit_conditions[0].get("flag", "")) == "gate_open", "快照恢复撤离条件")
	_check(_system.exit_is_open(_model), "恢复后撤离点开放")
