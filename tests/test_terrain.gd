extends SceneTree
## 特殊地形（规则书 v1.0；v1.3 改）：水域 / 沼泽 / 岩浆 / 冰面 / 蒸汽 / 着火的数据表、字符校验、候选格排除、铺盘、
## 水域不可通行（v1.3：原涉水 +1 回合规则删除；冻成冰面后可走、无额外回合税）、
## 沼泽挂滞重 2 回合、岩浆不可通行（挡路 / 挡射线 / 挡引力滑落）、三张内置图铺设。

var a := GameArchitecture.new()
var failed := 0
var logs: Array[Dictionary] = []
var _model: BattleModel
var _system: BattleSystem
var _room: RaidRoom
var _uid := 6000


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
	_test_catalog()
	_test_validation()
	_test_setup()
	_test_water_blocked()
	_test_swamp_drag()
	_test_lava_blocking()
	_test_gravity_blocked()
	_test_shipped_maps()
	a.unregister_event(BattleLogEvent, log_handler)
	_room = null
	a.deinitialize()
	print("TERRAIN: all passed" if failed == 0 else "TERRAIN: %d failures" % failed)
	quit(0 if failed == 0 else 1)


## 10×8 测试场：水域 (3,2)、沼泽 (3,3)、岩浆 (4,4)；无敌人，走位后仍停在玩家回合。
func _make_room() -> RaidRoom:
	var rows: Array[String] = [
		"##########",
		"#bopbopbo#",
		"#op~opbop#",
		"#pb%pbopb#",
		"#opbLbopb#",
		"#bopbopbo#",
		"#opbopbop#",
		"##########",
	]
	var room := RaidRoom.new()
	room.title = "地形测试场"
	room.brief = "特殊地形测试"
	room.terrain = "\n".join(rows)
	room.spawn = Vector2i(1, 6)
	room.exit_cell = Vector2i(8, 1)
	room.cache_cell = RaidRoom.OFF
	room.melee = RaidRoom.OFF
	room.crossbow = RaidRoom.OFF
	room.turn_limit = 60
	room.exit_turns = 3
	room.turn_pickups = 0
	return room


func _setup(room: RaidRoom) -> void:
	a.send_command(SetupBattleCommand.new(room.title, room))
	logs.clear()


func _has_log(kind: String, needle: String = "") -> bool:
	for entry: Dictionary in logs:
		if String(entry.get("kind", "")) == kind and (needle == "" or String(entry.get("text", "")).contains(needle)):
			return true
	return false


func _place(pos: Vector2i, facing: Vector2i = Vector2i(1, 0)) -> void:
	GxWriteGuard.begin()
	_model.set_player_pos(pos)
	_model.set_facing(facing)
	_model.set_turn(0)
	GxWriteGuard.end()
	logs.clear()


func _test_catalog() -> void:
	for id: String in ["water", "swamp", "lava", "ice", "steam", "fire"]:
		_check(TerrainCatalog.has_terrain(id), "地形已定义：" + id)
	_check(TerrainCatalog.by_glyph("~") == "water" and TerrainCatalog.by_glyph("%") == "swamp" and TerrainCatalog.by_glyph("L") == "lava", "地形字符映射 ~ % L")
	_check(TerrainCatalog.by_glyph("b") == "" and not TerrainCatalog.is_terrain_glyph("b"), "普通色块不是特殊地形")
	_check(TerrainCatalog.name_of("water") == "水域" and TerrainCatalog.name_of("swamp") == "沼泽" and TerrainCatalog.name_of("lava") == "岩浆", "地形中文名")
	_check(TerrainCatalog.name_of("ice") == "冰面" and TerrainCatalog.name_of("steam") == "蒸汽" and TerrainCatalog.name_of("fire") == "着火", "动态地形中文名")
	_check(TerrainCatalog.blocks("lava") and not TerrainCatalog.blocks("water") and not TerrainCatalog.blocks("swamp"), "只有岩浆登记为墙（挡射线与四消）")
	_check(TerrainCatalog.blocks_walk("water") and TerrainCatalog.blocks_walk("steam") and TerrainCatalog.blocks_walk("fire") and TerrainCatalog.blocks_walk("lava"), "水 / 蒸汽 / 火 / 岩浆不可步行")
	_check(not TerrainCatalog.blocks_walk("ice") and not TerrainCatalog.blocks_walk("swamp") and not TerrainCatalog.blocks_walk(""), "冰面 / 沼泽 / 普通格可步行")
	_check(TerrainCatalog.turns_of("ice") == 4 and TerrainCatalog.turns_of("steam") == 3 and TerrainCatalog.turns_of("fire") == 2, "动态地形基础拍数 4 / 3 / 2")
	_check(TerrainCatalog.expire_of("ice") == "water" and TerrainCatalog.expire_of("steam") == "water" and TerrainCatalog.expire_of("fire") == "", "到期去向：冰/蒸汽→水，火→空地")
	_check(TerrainCatalog.transform("cryo_vial", "water") == "ice" and TerrainCatalog.transform("cryo_vial", "steam") == "water" and TerrainCatalog.transform("cryo_vial", "fire") == "floor", "冷凝罐转换表")
	_check(TerrainCatalog.transform("ignite_vial", "water") == "steam" and TerrainCatalog.transform("ignite_vial", "ice") == "water" and TerrainCatalog.transform("ignite_vial", "") == "fire", "燃素罐转换表")
	_check(TerrainCatalog.transform("cryo_vial", "") == "none" and TerrainCatalog.transform("ignite_vial", "steam") == "none" and TerrainCatalog.transform("cryo_vial", "ice") == "none", "无效转换返回 none")
	for id: String in ["water", "swamp", "lava"]:
		_check(TerrainCatalog.desc_of(id) != "" and TerrainCatalog.glyph_of(id) != "", "地形有描述与字符：" + id)


func _test_validation() -> void:
	_check(_room.problem().is_empty(), "地形测试场通过校验")
	var cand: Array[Vector2i] = _room.pickup_candidates()
	_check(not cand.has(Vector2i(3, 2)) and not cand.has(Vector2i(3, 3)) and not cand.has(Vector2i(4, 4)), "延时罐候选格排除特殊地形")
	_check(cand.has(Vector2i(2, 2)), "普通空地仍是延时罐候选格")
	# 点位压在特殊地形上 → 校验失败
	var bad := _room.duplicate(true) as RaidRoom
	bad.points = {Vector2i(3, 2): "med"}
	_check(bad.problem().contains("特殊地形"), "补给站压在特殊地形上被拒绝")
	bad = _room.duplicate(true) as RaidRoom
	bad.spawn = Vector2i(3, 3)
	_check(bad.problem().contains("特殊地形"), "出生点压在沼泽上被拒绝")
	bad = _room.duplicate(true) as RaidRoom
	bad.exit_cell = Vector2i(4, 4)
	_check(bad.problem().contains("特殊地形"), "撤离点压在岩浆上被拒绝")
	# 未知字符提示包含新字符
	var broken := _room.duplicate(true) as RaidRoom
	broken.terrain = broken.terrain.replace("~", "x")
	_check(broken.problem().contains("~ % L"), "非法字符报错文案列出特殊地形字符")


func _test_setup() -> void:
	_setup(_room)
	_check(_model.is_water(Vector2i(3, 2)) and _model.is_swamp(Vector2i(3, 3)) and _model.is_lava(Vector2i(4, 4)), "Setup 识别三类特殊地形")
	_check(_model.terrain_at(Vector2i(2, 2)) == "" and _model.terrain_at(Vector2i(3, 2)) == "water", "terrain_at 查询")
	_check(_model.is_wall(Vector2i(4, 4)) and not _model.is_wall(Vector2i(3, 2)) and not _model.is_wall(Vector2i(3, 3)), "岩浆登记为不可通行墙，水域 / 沼泽不登记为墙")
	_check(not _system.is_free_cell(_model, Vector2i(3, 2)) and _system.is_free_cell(_model, Vector2i(3, 3)), "水域不可踏入，沼泽可踏入（v1.3）")
	_check(not _system.is_free_cell(_model, Vector2i(4, 4)), "岩浆不可踏入")
	_check(_model.tile_color(Vector2i(3, 2)) == "" and _model.tile_color(Vector2i(3, 3)) == "" and _model.tile_color(Vector2i(4, 4)) == "", "特殊地形格没有充能色块")
	_check(_model.get_terrain_cells().size() == 3, "场上共 3 格特殊地形")


## v1.3：水域改为不可通行（删涉水 +1 回合）；撞水原地转向不耗回合；冻成冰面后可走且无额外回合税；敌人同样不可进水。
func _test_water_blocked() -> void:
	_setup(_room)
	_place(Vector2i(2, 2), Vector2i(1, 0))
	a.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	_check(_model.player_pos == Vector2i(2, 2) and _model.turn == 0 and _model.phase == "player", "撞水域不移动不耗回合")
	_check(_model.facing == Vector2i(1, 0), "撞水只转向（与撞墙同一套原地转向）")
	_check(not _has_log("water"), "没有涉水日志（规则已删）")
	_check(not _system.is_free_for_enemy(_model, Vector2i(3, 2), -1), "敌人同样不能踏进水域")
	# 冻成冰面：可走、只花 1 回合（没有涉水税）、敌人也能踩
	GxWriteGuard.begin()
	_model.set_terrain(Vector2i(3, 2), "ice", 4)
	GxWriteGuard.end()
	_check(_system.is_free_cell(_model, Vector2i(3, 2)) and _system.is_free_for_enemy(_model, Vector2i(3, 2), -1), "冰面玩家与敌人都可踏入")
	a.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	_check(_model.player_pos == Vector2i(3, 2) and _model.turn == 1, "踩上冰面只花 1 回合（无涉水税），实际 turn=%d" % _model.turn)
	_check(_model.terrain_at(Vector2i(3, 2)) == "ice" and _model.terrain_turns_at(Vector2i(3, 2)) == 3, "行动结算后冰面剩余拍数 4 → 3，实际 %d" % _model.terrain_turns_at(Vector2i(3, 2)))
	# 滞重照旧加价：冰面 1 + 滞重 1 = 2 回合
	_place(Vector2i(2, 2), Vector2i(1, 0))
	GxWriteGuard.begin()
	_model.set_terrain(Vector2i(3, 2), "ice", 4)
	_model.add_status("drag", 2)
	GxWriteGuard.end()
	a.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	_check(_model.player_pos == Vector2i(3, 2) and _model.turn == 2, "冰面 + 滞重：只吃滞重加价共 2 回合，实际 %d" % _model.turn)
	_check(_model.has_status("drag"), "滞重仍在")


func _test_swamp_drag() -> void:
	# 踩进沼泽：本步照常 1 回合，挂「滞重」2 回合（触发当拍不扣），之后移动每步 +1
	_setup(_room)
	_place(Vector2i(2, 3))
	a.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	_check(_model.player_pos == Vector2i(3, 3), "走进沼泽格")
	_check(_model.turn == 1, "踩进沼泽这一步只花 1 回合（不加价），实际 %d" % _model.turn)
	_check(_model.has_status("drag") and _model.status_turns("drag") == 2, "沼泽挂「滞重」2 回合（触发当拍不扣），实际 %d" % _model.status_turns("drag"))
	_check(_has_log("swamp", "沼泽") and _has_log("swamp", "滞重 +2"), "沼泽日志 kind=swamp")
	a.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	_check(_model.player_pos == Vector2i(4, 3) and _model.turn == 3, "带着滞重离开沼泽：下一步花 2 回合（1 + 滞重 1），实际 turn=%d" % _model.turn)
	_check(_model.status_turns("drag") == 1, "行动结算后滞重递减为 1，实际 %d" % _model.status_turns("drag"))
	# 借步（交锋窗口位移）踩进沼泽同样挂滞重
	_setup(_room)
	_place(Vector2i(2, 3))
	GxWriteGuard.begin()
	_model.begin_enemy_phase()
	_model.set_energy(5)
	var enemy_id: int = _model.add_enemy("melee", Vector2i(6, 6), 80, 2)
	_model.set_enemy_intent(enemy_id, {"kind": "attack", "damage": 20, "cells": [Vector2i(6, 6)]})
	_model.mark_acted(enemy_id)
	GxWriteGuard.end()
	a.send_command(ResolveEnemyActionCommand.new(enemy_id, Vector2i(1, 0)))
	_check(_model.player_pos == Vector2i(3, 3), "借步走进沼泽")
	_check(_model.has_status("drag") and _model.status_turns("drag") == 2, "借步踩进沼泽也挂滞重 2 回合")
	_check(_has_log("swamp", "借步"), "借步踩沼泽日志")


func _test_lava_blocking() -> void:
	_setup(_room)
	_place(Vector2i(3, 4), Vector2i(-1, 0))
	a.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	_check(_model.player_pos == Vector2i(3, 4) and _model.turn == 0 and _model.phase == "player", "撞岩浆不移动不耗回合")
	_check(_model.facing == Vector2i(1, 0), "撞岩浆只转向（与撞墙同一套原地转向）")
	# 岩浆挡直线攻击：从 (2,4) 朝右的连弩只命中 (3,4)，打不到岩浆后面的 (5,4)
	var cells: Array[Vector2i] = _system.weapon_cells(_model, "purple", Vector2i(2, 4), Vector2i(1, 0))
	_check(cells == [Vector2i(3, 4)], "连弩直线被岩浆截断：%s" % str(cells))
	# 岩浆挡敌人直线红区
	var red: Array[Vector2i] = _system.enemy_attack_cells(_model, Vector2i(6, 4), "line3", Vector2i(1, 4))
	_check(red == [Vector2i(5, 4)], "敌人直线红区被岩浆截断：%s" % str(red))


func _test_gravity_blocked() -> void:
	# 引力滑落：色块不会滑进水域 / 沼泽 / 岩浆格（地形格不是可放色块的格子）
	var arch := GameArchitecture.new()
	arch.initialize()
	var model := arch.get_model(BattleModel) as BattleModel
	var system := arch.get_system(BattleSystem) as BattleSystem
	GxWriteGuard.begin()
	model.begin_level("gravity_terrain", 6, 3)
	for x: int in range(6):
		model.add_wall(Vector2i(x, 0))
		model.add_wall(Vector2i(x, 2))
	model.add_wall(Vector2i(0, 1))
	model.set_charge(Vector2i(1, 1), "blue")
	model.set_charge(Vector2i(2, 1), "orange")
	model.add_terrain(Vector2i(3, 1), "water")
	model.add_gravity_wall(Vector2i(4, 1), ">")
	GxWriteGuard.end()
	var result: Dictionary = system.settle_gravity(model)
	_check(int(result.get("moved", -1)) == 0, "色块不会滑进水域格（moved=%d）" % int(result.get("moved", -1)))
	_check(model.tile_color(Vector2i(1, 1)) == "blue" and model.tile_color(Vector2i(2, 1)) == "orange" and model.is_water(Vector2i(3, 1)), "水域格保持为空地形、色块留在原位")
	arch.deinitialize()


func _test_shipped_maps() -> void:
	# 三张内置图都铺了特殊地形并通过校验
	var expected := {
		"relay": {"water": [Vector2i(6, 5)], "swamp": [Vector2i(7, 4)], "lava": [Vector2i(9, 4)]},
		"basin": {"water": [Vector2i(35, 20), Vector2i(36, 20), Vector2i(37, 20)], "swamp": [Vector2i(35, 21), Vector2i(35, 22)], "lava": [Vector2i(21, 19), Vector2i(22, 19)]},
		"tidal": {"water": [Vector2i(5, 27), Vector2i(6, 27), Vector2i(7, 27)], "swamp": [Vector2i(22, 28), Vector2i(23, 28), Vector2i(24, 28)], "lava": [Vector2i(6, 15), Vector2i(7, 15)]},
	}
	for key: String in expected:
		var room := load("res://core/data/%s.tres" % key) as RaidRoom
		_check(room != null and room.problem().is_empty(), "%s 通过校验" % key)
		if room == null:
			continue
		var arch := GameArchitecture.new()
		arch.initialize()
		arch.send_command(SetupBattleCommand.new(key, room))
		var model := arch.get_model(BattleModel) as BattleModel
		for kind: String in ["water", "swamp", "lava"]:
			var cells: Array = expected[key][kind]
			for cell: Vector2i in cells:
				_check(model.terrain_at(cell) == kind, "%s %s 在 %s" % [key, kind, str(cell)])
		arch.deinitialize()
