extends SceneTree
## v1.3 天气：
## 1) 数据表：5 种天气（clear / rain / fog / heat / cold）与修正函数（时长 / 射程 / 视野）；
## 2) RaidRoom.weather 校验 + RoomLibrary 存取往返（旧档缺 weather 缺省 clear / 非法值回落 clear）；
## 3) 模型应用：configure_raid 写入 weather 与视野修正（大图雾 9→6）、快照往返、内置图分配
##    （北岭 clear / 沉雾 fog / 潮汐 rain / 沉降货舱 clear）；
## 4) 玩法修正：雨天火 -1 / 蒸汽 +1、高温冰 -1 / 火 +1、严寒冰 +2 / 火 -1、雾天射程 6 → 4（远格不可选）；
## 5) 天气委托 weather_watch「看天吃饭」：浓雾成功撤离 +1、晴天撤离不推进；FinishRaidCommand metrics 带 weather。

var a := GameArchitecture.new()
var failed := 0
var _model: BattleModel
var _system: BattleSystem
var _bag: BackpackModel
var _uid := 8000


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
	_test_catalog()
	_test_room_and_library()
	_test_model_apply()
	_test_fog_visibility()
	_test_weather_mods()
	_test_weather_task()
	a.deinitialize()
	print("WEATHER: all passed" if failed == 0 else "WEATHER: %d failures" % failed)
	quit(0 if failed == 0 else 1)


## 10×8 测试场：水 (3,4)（距出生 4）与 (6,5)（距出生 6）。无敌人。
func _make_room(weather_id: String = "clear") -> RaidRoom:
	var rows: Array[String] = [
		"##########",
		"#bopbopbo#",
		"#opbopbop#",
		"#pbopbopb#",
		"#op~bopbo#",
		"#bopbo~bo#",
		"#opbopbop#",
		"##########",
	]
	var room := RaidRoom.new()
	room.title = "天气测试场"
	room.brief = "天气修正测试"
	room.terrain = "\n".join(rows)
	room.spawn = Vector2i(1, 6)
	room.exit_cell = Vector2i(8, 6)
	room.cache_cell = RaidRoom.OFF
	room.melee = RaidRoom.OFF
	room.crossbow = RaidRoom.OFF
	room.turn_limit = 60
	room.exit_turns = 3
	room.turn_pickups = 0
	room.weather = weather_id
	return room


func _item(def_id: String, x: int = 0, y: int = 0) -> Dictionary:
	_uid += 1
	return {"uid": _uid, "def_id": def_id, "x": x, "y": y, "rotated": false}


func _setup(room: RaidRoom, items: Array = []) -> void:
	GxWriteGuard.begin()
	_bag.clear()
	for it: Dictionary in items:
		_bag.add_item(it)
	GxWriteGuard.end()
	a.send_command(SetupBattleCommand.new(room.title, room))


func _test_catalog() -> void:
	_check(WeatherCatalog.IDS == ["clear", "rain", "fog", "heat", "cold"], "天气全集 5 种")
	for id: String in WeatherCatalog.IDS:
		_check(WeatherCatalog.has_weather(id) and WeatherCatalog.name_of(id) != "" and WeatherCatalog.desc_of(id) != "", "天气有中文名与一句话：" + id)
	_check(WeatherCatalog.name_of("rain") == "酸雨" and WeatherCatalog.name_of("fog") == "浓雾" and WeatherCatalog.name_of("heat") == "高温" and WeatherCatalog.name_of("cold") == "严寒", "天气中文名")
	_check(WeatherCatalog.sanitize("acid") == "clear" and WeatherCatalog.sanitize("") == "clear" and WeatherCatalog.sanitize("fog") == "fog", "sanitize 非法回落晴朗")
	# 修正表
	_check(WeatherCatalog.duration_mod("clear", "fire") == 0 and WeatherCatalog.duration_mod("clear", "ice") == 0 and WeatherCatalog.duration_mod("clear", "steam") == 0, "晴朗无修正")
	_check(WeatherCatalog.duration_mod("rain", "fire") == -1 and WeatherCatalog.duration_mod("rain", "steam") == 1 and WeatherCatalog.duration_mod("rain", "ice") == 0, "雨：火 -1 / 蒸汽 +1")
	_check(WeatherCatalog.range_mod("fog") == -2 and WeatherCatalog.sight_radius("fog") == 4 and WeatherCatalog.duration_mod("fog", "fire") == 0, "雾：射程 -2 / 强制可见半径 4（周围一圈）")
	_check(WeatherCatalog.sight_radius("clear") == 0 and WeatherCatalog.sight_radius("rain") == 0, "非雾天气不限制可见半径")
	_check(WeatherCatalog.duration_mod("heat", "ice") == -1 and WeatherCatalog.duration_mod("heat", "fire") == 1, "高温：冰 -1 / 火 +1")
	_check(WeatherCatalog.duration_mod("cold", "ice") == 2 and WeatherCatalog.duration_mod("cold", "fire") == -1, "严寒：冰 +2 / 火 -1")
	_check(WeatherCatalog.range_mod("clear") == 0 and WeatherCatalog.sight_radius("clear") == 0, "晴朗射程 / 可见半径修正 0")


func _test_room_and_library() -> void:
	var bad := _make_room("acid")
	_check(bad.problem().contains("天气"), "非法天气 id 校验失败")
	var good := _make_room("rain")
	_check(good.problem().is_empty(), "合法天气通过校验")
	var folder := "res://.godot/weather-test-%d/" % Time.get_ticks_usec()
	_check(DirAccess.make_dir_recursive_absolute(folder) == OK, "临时目录")
	_check(RoomLibrary.store(good, folder) == OK, "写入带天气的关卡")
	var file := folder + good.title.sha256_text() + ".cfg"
	var read := RoomLibrary.read(file)
	_check(read != null and read.weather == "rain", "读回 weather 一致")
	# 旧档（没有 weather 字段）→ 缺省 clear
	var cfg := ConfigFile.new()
	cfg.load(file)
	cfg.erase_section_key("room", "weather")
	cfg.save(file)
	var legacy := RoomLibrary.read(file)
	_check(legacy != null and legacy.weather == "clear", "旧档缺 weather 缺省 clear")
	# 非法值写入 → 回落 clear（不判失败）
	cfg.load(file)
	cfg.set_value("room", "weather", "acid")
	cfg.save(file)
	var wrong := RoomLibrary.read(file)
	_check(wrong != null and wrong.weather == "clear", "存档里的非法天气值回落 clear")
	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(folder)


func _test_model_apply() -> void:
	# 小图不吃视野修正
	_setup(_make_room("rain"))
	_check(_model.weather == "rain" and _model.reveal_radius == 0, "小图雨天：weather=rain、无视野修正（reveal_radius 0）")
	# 快照往返
	var snap: Dictionary = _model.capture_raid_snapshot()
	GxWriteGuard.begin()
	_model.weather = "cold"
	_model.restore_raid_snapshot(snap)
	GxWriteGuard.end()
	_check(_model.weather == "rain", "快照往返恢复天气")
	# 内置图分配 + 雾的可见半径（sight_radius=4 覆盖探索半径；大图 reveal_radius 仍记 9）
	var expected := {"relay": ["clear", 0, 0], "basin": ["fog", 9, 4], "tidal": ["rain", 9, 0], "sunk_hold": ["clear", 0, 0]}
	for key: String in expected:
		var room := load("res://core/data/%s.tres" % key) as RaidRoom
		_check(room != null and room.problem().is_empty(), "%s 通过校验" % key)
		if room == null:
			continue
		_check(room.weather == expected[key][0], "%s 天气 = %s" % [key, expected[key][0]])
		_setup(room)
		_check(_model.weather == expected[key][0], "%s 模型 weather 同步" % key)
		_check(_model.reveal_radius == expected[key][1], "%s reveal_radius = %d（实际 %d）" % [key, expected[key][1], _model.reveal_radius])
		_check(_model.sight_radius == expected[key][2], "%s sight_radius = %d（实际 %d）" % [key, expected[key][2], _model.sight_radius])
	# 晴天的沉雾矿谷（同一张大图）应回到探索视野 9、无强制可见半径
	var clear_basin := load("res://core/data/basin.tres") as RaidRoom
	var rain_basin: RaidRoom = clear_basin.duplicate(true) as RaidRoom
	rain_basin.weather = "clear"
	_setup(rain_basin)
	_check(_model.reveal_radius == 9 and _model.sight_radius == 0, "同一张 44×28 大图改晴朗 → 视野 9、sight_radius 0，实际 %d / %d" % [_model.reveal_radius, _model.sight_radius])


## 雾天可见度（v1.3 修订）：只有玩家周围 4 格可见；圈外连可走格 / 撤离点都不可见，圈外敌人不算意图不行动。
func _test_fog_visibility() -> void:
	_setup(_make_room("fog"))
	_check(_model.sight_radius == 4 and _model.reveal_radius == 0, "小图雾天：sight_radius=4、reveal_radius=0")
	_check(_model.known(Vector2i(1, 6)) and _model.known(Vector2i(5, 6)), "雾天：4 格内可见（含边界距离 4）")
	_check(not _model.known(Vector2i(6, 6)) and not _model.known(Vector2i(8, 6)), "雾天：5 格 / 8 格外不可见（含撤离点）")
	_setup(_make_room("clear"))
	_check(_model.sight_radius == 0 and _model.known(Vector2i(6, 6)) and _model.known(Vector2i(8, 6)), "晴天：不限制可见，远处可见")
	# 雾天圈外敌人不算意图、不行动；圈内敌人照常
	_setup(_make_room("fog"))
	GxWriteGuard.begin()
	var far_id: int = _model.add_enemy("melee", Vector2i(7, 6), 80, 2)
	var near_id: int = _model.add_enemy("melee", Vector2i(3, 6), 80, 2)
	_model.set_enemy_alerted(far_id, true)
	_model.set_enemy_alerted(near_id, true)
	GxWriteGuard.end()
	GxWriteGuard.begin()
	_system.compute_intents(_model)
	GxWriteGuard.end()
	_check(String(_model.enemy_by_id(far_id).get("intent", {}).get("kind", "")) == "wait", "雾天：4 格外的敌人意图 wait（看不见你）")
	_check(String(_model.enemy_by_id(near_id).get("intent", {}).get("kind", "")) != "wait", "雾天：4 格内的敌人照常（攻击 / 移动）")
	# 同一位置在晴天会照常行动
	_setup(_make_room("clear"))
	GxWriteGuard.begin()
	var clear_far: int = _model.add_enemy("melee", Vector2i(7, 6), 80, 2)
	_model.set_enemy_alerted(clear_far, true)
	GxWriteGuard.end()
	GxWriteGuard.begin()
	_system.compute_intents(_model)
	GxWriteGuard.end()
	_check(String(_model.enemy_by_id(clear_far).get("intent", {}).get("kind", "")) != "wait", "晴天：同样的 6 格外敌人照常行动")


func _test_weather_mods() -> void:
	# 雨天：蒸汽 3 → 4、火 2 → 1
	_setup(_make_room("rain"), [_item("ignite_vial", 0, 0), _item("cryo_vial", 1, 0)])
	a.send_command(UseConsumableCommand.new(0, Vector2i(3, 4)))
	_check(_model.terrain_at(Vector2i(3, 4)) == "steam" and _model.terrain_turns_at(Vector2i(3, 4)) == 4, "雨天烧水：蒸汽 3 + 1 = 4 拍，实际 %d" % _model.terrain_turns_at(Vector2i(3, 4)))
	_setup(_make_room("rain"), [_item("ignite_vial", 0, 0)])
	a.send_command(UseConsumableCommand.new(0, Vector2i(2, 6)))
	_check(_model.terrain_at(Vector2i(2, 6)) == "fire" and _model.terrain_turns_at(Vector2i(2, 6)) == 1, "雨天点火：火 2 - 1 = 1 拍，实际 %d" % _model.terrain_turns_at(Vector2i(2, 6)))
	a.send_command(AdvanceRaidCommand.new())
	_check(_model.terrain_at(Vector2i(2, 6)) == "", "雨天 1 拍后火就熄了")
	# 高温：冰 4 → 3、火 2 → 3
	_setup(_make_room("heat"), [_item("cryo_vial", 0, 0)])
	a.send_command(UseConsumableCommand.new(0, Vector2i(3, 4)))
	_check(_model.terrain_at(Vector2i(3, 4)) == "ice" and _model.terrain_turns_at(Vector2i(3, 4)) == 3, "高温冻水：冰 4 - 1 = 3 拍，实际 %d" % _model.terrain_turns_at(Vector2i(3, 4)))
	_setup(_make_room("heat"), [_item("ignite_vial", 0, 0)])
	a.send_command(UseConsumableCommand.new(0, Vector2i(2, 6)))
	_check(_model.terrain_turns_at(Vector2i(2, 6)) == 3, "高温点火：火 2 + 1 = 3 拍")
	# 严寒：冰 4 → 6、火 2 → 1
	_setup(_make_room("cold"), [_item("cryo_vial", 0, 0), _item("ignite_vial", 1, 0)])
	a.send_command(UseConsumableCommand.new(0, Vector2i(3, 4)))
	_check(_model.terrain_at(Vector2i(3, 4)) == "ice" and _model.terrain_turns_at(Vector2i(3, 4)) == 6, "严寒冻水：冰 4 + 2 = 6 拍，实际 %d" % _model.terrain_turns_at(Vector2i(3, 4)))
	a.send_command(UseConsumableCommand.new(1, Vector2i(2, 6)))
	_check(_model.terrain_turns_at(Vector2i(2, 6)) == 1, "严寒点火（槽 1）：火 2 - 1 = 1 拍")
	# 雾天射程 6 → 4：近水 (3,4) 可选、远水 (6,5)（距 6）不可选；晴天两者都可选
	_setup(_make_room("fog"), [_item("cryo_vial", 0, 0)])
	_check(_system.element_range(_model) == 4, "雾天射程 6 - 2 = 4")
	_check(_system.element_valid(_model, "cryo_vial", Vector2i(3, 4)), "雾天 4 格内水面可选中")
	_check(not _system.element_valid(_model, "cryo_vial", Vector2i(6, 5)), "雾天 6 格外水面超出射程")
	_setup(_make_room("clear"), [_item("cryo_vial", 0, 0)])
	_check(_system.element_range(_model) == 6 and _system.element_valid(_model, "cryo_vial", Vector2i(6, 5)), "晴天 6 格水面可选中")


func _test_weather_task() -> void:
	# 独立架构实例：大厅里接取（in_raid 为 false），再出击结算
	var b := GameArchitecture.new()
	b.initialize()
	var bm := b.get_model(BattleModel) as BattleModel
	var base := b.get_model(OperationsModel) as OperationsModel
	var finished: Array[Dictionary] = []
	var handler := func(event: RaidFinishedEvent) -> void:
		finished.append(event.metrics.duplicate(true))
	b.register_event(RaidFinishedEvent, handler)
	# 接取 weather_watch：先完成前置 signal（claimed）才解锁
	GxWriteGuard.begin()
	base.progress["signal"] = 1
	GxWriteGuard.end()
	b.send_command(OperationsCommand.new("claim", "signal"))
	b.send_command(OperationsCommand.new("accept", "weather_watch"))
	_check(base.status("weather_watch") == "进行中", "解锁并接取看天吃饭")
	# 晴天成功撤离：不推进天气委托，但 metrics 带 weather
	var clear_room := _make_room("clear")
	b.send_command(SetupBattleCommand.new(clear_room.title, clear_room))
	GxWriteGuard.begin()
	bm.set_player_pos(clear_room.exit_cell)
	bm.exit_progress = bm.exit_required
	GxWriteGuard.end()
	b.send_command(FinishRaidCommand.new())
	_check(int(base.progress.get("weather_watch", 0)) == 0, "晴天撤离不推进浓雾委托，实际 %d" % int(base.progress.get("weather_watch", 0)))
	_check(base.status("weather_watch") == "进行中", "委托仍在进行中")
	_check(not finished.is_empty() and String(finished[0].get("weather", "")) == "clear", "RaidFinishedEvent.metrics 带 weather=clear")
	# 浓雾成功撤离：+1 → 可领取
	finished.clear()
	var fog_room := _make_room("fog")
	b.send_command(SetupBattleCommand.new(fog_room.title, fog_room))
	GxWriteGuard.begin()
	bm.set_player_pos(fog_room.exit_cell)
	bm.exit_progress = bm.exit_required
	GxWriteGuard.end()
	var credits_before: int = base.credits
	b.send_command(FinishRaidCommand.new())
	_check(int(base.progress.get("weather_watch", 0)) == 1 and base.status("weather_watch") == "可领取", "浓雾天成功撤离：看天吃饭进度 1（可领取）")
	_check(not finished.is_empty() and String(finished[0].get("weather", "")) == "fog", "RaidFinishedEvent.metrics 带 weather=fog")
	b.send_command(OperationsCommand.new("claim", "weather_watch"))
	_check(base.status("weather_watch") == "已完成" and base.credits == credits_before + 150 + 900, "领取奖励 +900（另加这次撤离报酬 +150）")
	b.unregister_event(RaidFinishedEvent, handler)
	b.deinitialize()
