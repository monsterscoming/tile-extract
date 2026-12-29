extends SceneTree
## 回合数道具「延时罐」（规则书 v0.9）：数据表、候选空地、数量校验、随机散布（种子可复现 / 不压点位 /
## 每局会变）、踩格即拾取（+5 回合、只拾一次、能续命防超时）、拾取日志、存档往返、三张图数量。

var a := GameArchitecture.new()
var failed := 0
var logs: Array[Dictionary] = []
var _model: BattleModel
var _system: BattleSystem
var _room: RaidRoom
var _room_fixed: RaidRoom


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
	var log_handler := func(event: BattleLogEvent) -> void:
		logs.append({"text": event.text, "kind": event.kind})
	a.register_event(BattleLogEvent, log_handler)
	_room = _make_room()
	_room_fixed = _make_special_room()
	_test_catalog()
	_test_candidates_and_problem()
	_test_shipped_counts()
	_test_random_scatter()
	_test_pickup_on_step()
	_test_pickup_prevents_timeout()
	_test_library_roundtrip()
	a.unregister_event(BattleLogEvent, log_handler)
	_room = null
	_room_fixed = null
	a.deinitialize()
	print("TURN_PICKUP: all passed" if failed == 0 else "TURN_PICKUP: %d failures" % failed)
	quit(0 if failed == 0 else 1)


## 10×8 无内墙、无实体的测试场：48 个空地减去出生 (1,6) 与撤离 (8,1) → 46 个可放延时罐的候选格。
func _make_room() -> RaidRoom:
	var rows: Array[String] = [
		"##########",
		"#bopbopbo#",
		"#opbopbop#",
		"#pbopbopb#",
		"#opbopbop#",
		"#bopbopbo#",
		"#opbopbop#",
		"##########",
	]
	var room := RaidRoom.new()
	room.title = "道具测试场"
	room.brief = "回合道具测试"
	room.terrain = "\n".join(rows)
	room.spawn = Vector2i(1, 6)
	room.exit_cell = Vector2i(8, 1)
	room.cache_cell = RaidRoom.OFF
	room.melee = RaidRoom.OFF
	room.crossbow = RaidRoom.OFF
	room.turn_limit = 60
	room.exit_turns = 3
	room.turn_pickups = 3
	return room


## 12×8 带特殊块与点位的测试场：墙 / 引力墙 / 污染 B / 传送门 1、2 各一 / 箱子 / 补给站 / 机关 / 敌人 / 中立者。
## 候选格必须把这些全部排除：内区 10×6 = 60 − 2 墙 − 3 特殊块 − 7 点位 = 48 个纯空地。
func _make_special_room() -> RaidRoom:
	var rows: Array[String] = [
		"############",
		"#b1o2bBp#op#",
		"#opbopbopbp#",
		"#p<opbopbop#",
		"#opbopbopbo#",
		"#bopbopbopb#",
		"#opbopbopbo#",
		"############",
	]
	var room := RaidRoom.new()
	room.title = "特殊块测试场"
	room.brief = "候选格排除测试"
	room.terrain = "\n".join(rows)
	room.spawn = Vector2i(1, 1)
	room.exit_cell = Vector2i(10, 6)
	room.cache_cell = Vector2i(3, 4)
	room.cache_tier = "green"
	room.melee = Vector2i(5, 5)
	room.crossbow = RaidRoom.OFF
	room.points = {Vector2i(7, 4): "med", Vector2i(7, 5): "teeth", Vector2i(8, 2): "scavenger"}
	room.turn_limit = 40
	room.exit_turns = 3
	room.turn_pickups = 2
	return room


## 8×6 窄图：内区 24 格被 6 个传送门块 + 4 个污染块 + 出生 / 撤离 / 箱子占掉，只剩 11 个纯空地，
## 用来测「候选空位刚好够 / 不够」的校验边界（数量上限 12）。
func _make_tight_room() -> RaidRoom:
	var rows: Array[String] = [
		"########",
		"#oo1B1B#",
		"#pb2B2B#",
		"#op1o1p#",
		"#bopbop#",
		"########",
	]
	var room := RaidRoom.new()
	room.title = "窄图测试场"
	room.brief = "候选格不足边界测试"
	room.terrain = "\n".join(rows)
	room.spawn = Vector2i(1, 1)
	room.exit_cell = Vector2i(6, 4)
	room.cache_cell = Vector2i(2, 2)
	room.melee = RaidRoom.OFF
	room.crossbow = RaidRoom.OFF
	room.turn_limit = 40
	room.exit_turns = 3
	room.turn_pickups = 2
	return room


func _setup(room: RaidRoom, seed_value: int = 0) -> void:
	if seed_value != 0:
		GxWriteGuard.begin()
		_model.pickup_rng.seed = seed_value
		GxWriteGuard.end()
	a.send_command(SetupBattleCommand.new(room.title, room))
	logs.clear()


func _pickup_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in _model.get_pickups():
		out.append(cell)
	return out


func _has_log(kind: String, needle: String = "") -> bool:
	for entry: Dictionary in logs:
		if String(entry.get("kind", "")) == kind and (needle == "" or String(entry.get("text", "")).contains(needle)):
			return true
	return false


func _test_catalog() -> void:
	_check(PickupCatalog.has_pickup("delay_tank"), "延时罐已定义")
	_check(not PickupCatalog.has_pickup("nope"), "未知道具判否")
	var def: Dictionary = PickupCatalog.pickup("delay_tank")
	_check(String(def.get("name", "")) == "延时罐" and String(def.get("glyph", "")) == "时", "延时罐名称与字形")
	_check(int(def.get("turns", 0)) == 5 and PickupCatalog.turns_of("delay_tank") == 5, "延时罐 +5 回合")
	_check(def.get("color", null) is Color, "延时罐有表现色")
	_check(PickupCatalog.turns_of("nope") == 0 and PickupCatalog.pickup("nope").is_empty(), "未知道具回合数为 0")
	_check(PickupCatalog.pickup_text("delay_tank").contains("延时罐") and PickupCatalog.pickup_text("delay_tank").contains("+5"), "拾取日志文案")
	_check(PickupCatalog.has_pickup(PickupCatalog.SCATTER_KIND), "随机散布类型在数据表里")


func _test_candidates_and_problem() -> void:
	_check(_room.problem().is_empty() and _room_fixed.problem().is_empty(), "测试房间通过校验")
	_check(_room.pickup_candidates().size() == 46, "道具测试场候选格 = 48 空地 − 出生 − 撤离 = 46，实际 %d" % _room.pickup_candidates().size())
	var cand: Array[Vector2i] = _room_fixed.pickup_candidates()
	_check(cand.size() == 48, "特殊块测试场候选格 = 48，实际 %d" % cand.size())
	_check(cand.has(Vector2i(4, 2)), "普通色块空地是候选格")
	var excluded: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(8, 1), Vector2i(2, 3),           # 墙 / 内墙 / 引力墙
		Vector2i(2, 1), Vector2i(4, 1), Vector2i(6, 1),           # 传送门 1、传送门 2、污染 B
		Vector2i(1, 1), Vector2i(10, 6),                          # 出生 / 撤离
		Vector2i(3, 4), Vector2i(5, 5), Vector2i(7, 4), Vector2i(7, 5), Vector2i(8, 2),  # 箱子 / 敌人 / 补给站 / 机关 / 中立者
	]
	for cell: Vector2i in excluded:
		_check(not cand.has(cell), "候选格排除 %s" % str(cell))
	var ok_room := _make_tight_room()
	ok_room.turn_pickups = 11
	_check(ok_room.pickup_candidates().size() == 11, "窄图候选格 = 11")
	_check(ok_room.problem().is_empty(), "候选格刚好够（11/11）时通过校验")
	var too_many := _make_tight_room()
	too_many.turn_pickups = 12
	_check(too_many.problem().contains("空位不足"), "延时罐数量超过候选格时校验报错")
	var negative := _room_fixed.duplicate(true) as RaidRoom
	negative.turn_pickups = -1
	_check(not negative.problem().is_empty(), "负数量校验报错")
	var over := _room_fixed.duplicate(true) as RaidRoom
	over.turn_pickups = 13
	_check(not over.problem().is_empty(), "超过 12 个校验报错")
	var none := _room_fixed.duplicate(true) as RaidRoom
	none.turn_pickups = 0
	_check(none.problem().is_empty(), "0 个（不摆）合法")
	_setup(none, 101)
	_check(_model.pickup_count() == 0, "数量 0 时开局不摆延时罐")


func _test_shipped_counts() -> void:
	var expected := {"relay": 1, "basin": 3, "tidal": 4}
	for key: String in expected:
		var room := load("res://core/data/%s.tres" % key) as RaidRoom
		_check(room != null and room.problem().is_empty(), "%s 通过校验" % key)
		if room == null:
			continue
		_check(room.turn_pickups == int(expected[key]), "%s 延时罐数量 = %d，实际 %d" % [key, int(expected[key]), room.turn_pickups])
		_check(room.pickup_candidates().size() >= room.turn_pickups, "%s 候选空位足够" % key)
		# 真实关卡布阵一次：实际摆出的数量与配置一致，且全部落在候选空地上
		_setup(room, 42)
		_check(_model.pickup_count() == room.turn_pickups, "%s 开局实际摆出 %d 个延时罐，实际 %d" % [key, room.turn_pickups, _model.pickup_count()])
		var cand: Array[Vector2i] = room.pickup_candidates()
		for cell: Vector2i in _pickup_cells():
			_check(cand.has(cell), "%s 的延时罐 %s 落在候选空地上" % [key, str(cell)])


func _test_random_scatter() -> void:
	_setup(_room, 11)
	var first := _pickup_cells()
	_check(first.size() == 3, "种子 11：开局摆 3 个延时罐")
	var cand: Array[Vector2i] = _room.pickup_candidates()
	var seen_seed: Dictionary = {}
	for cell: Vector2i in first:
		_check(cand.has(cell), "延时罐落在候选空地上 %s" % str(cell))
		_check(not seen_seed.has(cell), "延时罐不重叠 %s" % str(cell))
		seen_seed[cell] = true
		_check(String(_model.pickup_at(cell)) == PickupCatalog.SCATTER_KIND, "格子上记录的是延时罐 id")
	_check(not seen_seed.has(_room.spawn) and not seen_seed.has(_room.exit_cell), "不压出生 / 撤离")
	# 同种子复现：同一组位置（排序后比较，不依赖字典顺序）
	first.sort()
	_setup(_room, 11)
	var again := _pickup_cells()
	again.sort()
	_check(again == first, "相同种子散布结果可复现")
	# 不同种子：位置应发生变化（6 个种子至少出现 2 组不同布局）
	var layouts := {}
	for seed_value: int in [1, 2, 3, 4, 5, 6]:
		_setup(_room, seed_value)
		var cells := _pickup_cells()
		cells.sort()
		layouts[str(cells)] = true
	_check(layouts.size() >= 2, "不同种子散布位置会变（实际出现 %d 种布局）" % layouts.size())
	# turn_pickups 改变数量
	_room.turn_pickups = 5
	_setup(_room, 7)
	_check(_model.pickup_count() == 5, "数量改为 5 时摆 5 个")
	_room.turn_pickups = 3


func _test_pickup_on_step() -> void:
	_setup(_room, 20261229)
	var cells := _pickup_cells()
	_check(cells.size() == 3, "拾取测试：开局 3 个延时罐")
	if cells.is_empty():
		return
	var p: Vector2i = cells[0]
	var from := Vector2i(-1, -1)
	var step := Vector2i.ZERO
	for d: Vector2i in BattleModel.DIRS4:
		var c: Vector2i = p + d
		if _model.in_bounds(c) and _model.pickup_at(c) == "" and _system.is_free_cell(_model, c):
			from = c
			step = p - c
			break
	_check(from != Vector2i(-1, -1), "延时罐旁边有可站立的格")
	if from == Vector2i(-1, -1):
		return
	_check(_system.is_free_cell(_model, p), "延时罐格可走（不挡路）")
	var limit0: int = _model.turn_limit
	var count0: int = _model.pickup_count()
	GxWriteGuard.begin()
	_model.set_player_pos(from)
	_model.set_facing(Vector2i(step.y * -1, step.x))  # 先朝向与目标垂直的方向，验证会转向
	GxWriteGuard.end()
	logs.clear()
	a.send_command(MovePlayerCommand.new(step))
	_check(_model.player_pos == p, "踩进延时罐格")
	_check(_model.turn == 1, "踩延时罐这一步走位照常花 1 回合")
	_check(_model.turn_limit == limit0 + 5, "拾取后行动时限 +5（%d → %d）" % [limit0, _model.turn_limit])
	_check(_model.turn_limit - _model.turn == limit0 - 1 + 5, "剩余回合同步多出 5")
	_check(_model.pickup_count() == count0 - 1 and _model.pickup_at(p) == "" and not _model.has_pickup_at(p), "延时罐被拾取后从场上移除")
	_check(_model.facing == step, "走向延时罐时朝向跟着转")
	_check(_has_log("pickup", "延时罐") and _has_log("pickup", "+5"), "拾取日志 kind=pickup，说明 +5 回合")
	# 原地离开再踩回去：不会二次加回合（已拾取的格子就是普通空地）
	var limit1: int = _model.turn_limit
	a.send_command(MovePlayerCommand.new(-step))
	a.send_command(MovePlayerCommand.new(step))
	_check(_model.player_pos == p and _model.turn == 3, "离开再踩回：照常走位")
	_check(_model.turn_limit == limit1, "同一格不会重复拾取")


func _test_pickup_prevents_timeout() -> void:
	_setup(_room, 77)
	var cells := _pickup_cells()
	if cells.is_empty():
		_check(false, "续命测试：开局应有延时罐")
		return
	var p: Vector2i = cells[0]
	var from := Vector2i(-1, -1)
	var step := Vector2i.ZERO
	for d: Vector2i in BattleModel.DIRS4:
		var c: Vector2i = p + d
		if _model.in_bounds(c) and _model.pickup_at(c) == "" and _system.is_free_cell(_model, c):
			from = c
			step = p - c
			break
	if from == Vector2i(-1, -1):
		_check(false, "续命测试：延时罐旁边没有空位")
		return
	var base_limit: int = _model.turn_limit
	GxWriteGuard.begin()
	_model.set_player_pos(from)
	_model.set_turn(base_limit - 1)
	GxWriteGuard.end()
	# 没有延时罐的话这一步会走到 turn == turn_limit 触发超时失败；踩到延时罐后上限 +5，不会超时
	a.send_command(MovePlayerCommand.new(step))
	_check(_model.turn == base_limit, "续命测试：回合走到原上限")
	_check(_model.turn_limit == base_limit + 5, "续命测试：上限被延时罐抬到 +5")
	_check(_model.turn_limit - _model.turn == 5, "续命测试：还剩 5 回合（原剩 1 − 本步 1 + 延时罐 5）")
	_check(_model.report.is_empty() and _model.phase != "lose" and _model.phase != "extracted", "续命测试：没有因超时结算")


func _test_library_roundtrip() -> void:
	var folder := "res://.godot/pickup-test-%d/" % Time.get_ticks_usec()
	_check(DirAccess.make_dir_recursive_absolute(folder) == OK, "临时目录")
	_check(RoomLibrary.store(_room, folder) == OK, "写入含延时罐数量的关卡")
	var file := folder + _room.title.sha256_text() + ".cfg"
	var read := RoomLibrary.read(file)
	_check(read != null and read.turn_pickups == 3, "读回 turn_pickups = 3")
	var zero := _room.duplicate(true) as RaidRoom
	zero.title = "道具测试场零数量"
	zero.turn_pickups = 0
	_check(RoomLibrary.store(zero, folder) == OK, "写入 turn_pickups = 0 的关卡")
	var read_zero := RoomLibrary.read(folder + zero.title.sha256_text() + ".cfg")
	_check(read_zero != null and read_zero.turn_pickups == 0, "读回 turn_pickups = 0（旧存档默认值不覆盖显式 0）")
	# 旧格式存档（没有 turn_pickups 字段）：仍可读，数量回落默认 3
	var legacy_title := "道具测试场旧档"
	var legacy_file := folder + legacy_title.sha256_text() + ".cfg"
	var cf := ConfigFile.new()
	cf.set_value("meta", "version", 1)
	for key: String in ["brief", "terrain", "spawn", "exit_cell", "turn_limit", "exit_turns", "regions", "accent"]:
		cf.set_value("room", key, _room.get(key))
	cf.set_value("room", "title", legacy_title)
	cf.set_value("room", "points", _room.features())
	_check(cf.save(legacy_file) == OK, "写出缺少 turn_pickups 的旧格式存档")
	var read_legacy := RoomLibrary.read(legacy_file)
	_check(read_legacy != null and read_legacy.turn_pickups == 3, "旧存档缺 turn_pickups 时回落默认 3")
	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(folder + zero.title.sha256_text() + ".cfg")
	DirAccess.remove_absolute(legacy_file)
	DirAccess.remove_absolute(folder)
