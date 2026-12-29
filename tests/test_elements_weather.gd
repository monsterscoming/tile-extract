extends SceneTree
## v1.3 元素道具与可带进局内的消耗品：
## 1) 数据表：4 件新消耗品（烟雾弹 / 燃素罐 / 冷凝罐 / 急救包）+ EFFECTS + 按品级自动进掉落池 + LoadoutQuery 仍按背包顺序取前 4 件；
## 2) 选格合法性：射程 6、曼哈顿距离、投掷线被墙挡、转换表（无效格拒绝）、不烧污染 / 传送门色块；
## 3) 使用：无效目标 / 缺 target 不扣物品不耗回合；确认扣 1 件 + 1 回合；
## 4) 地形状态机：冰 4 拍可走（无涉水税，玩家与敌人都能踩）、蒸汽 3 拍不可走、火 2 拍不可走 + 每拍 15 伤 + 烧掉原色块；
##    水 ⇄ 冰 ⇄ 蒸汽 ⇄ 水 闭环；到期去向（冰 / 蒸汽→水、火→空格）；占位时冰融化顺延；触发当拍不扣（fresh）；快照往返；
## 5) 立即型：急救包 +50 HP（上限夹紧）、烟雾弹 3×3 敌人休眠 2 回合（不攻击、被打即醒）；
## 6) 真实 battle.tscn：按 1 进选格 → 屏蔽 M / 移动 → Esc 取消（0 回合不扣物品）→ 再按 1 → F 确认 → 冰面生成 + 扣物品 + 耗 1 回合。

var a := GameArchitecture.new()
var failed := 0
var logs: Array[Dictionary] = []
var _model: BattleModel
var _system: BattleSystem
var _bag: BackpackModel
var _room: RaidRoom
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
	var log_handler := func(event: BattleLogEvent) -> void:
		logs.append({"text": event.text, "kind": event.kind})
	a.register_event(BattleLogEvent, log_handler)
	_room = _make_room()
	_test_catalog()
	_test_targeting_valid()
	_test_use_actions()
	_test_terrain_states()
	_test_chain()
	_test_smoke_and_medkit()
	_test_loadout_slot_command()
	_test_snapshot()
	await _test_scene_targeting()
	a.unregister_event(BattleLogEvent, log_handler)
	_room = null
	a.deinitialize()
	print("ELEMENTS: all passed" if failed == 0 else "ELEMENTS: %d failures" % failed)
	quit(0 if failed == 0 else 1)


## 12×8 测试场：水 (3,2) (5,3) (3,6) (9,6)；墙 (4,3)；出生 (1,6)；撤离 (10,5)。无敌人（需要时测试自己加）。
func _make_room() -> RaidRoom:
	var rows: Array[String] = [
		"############",
		"#bopbopbopb#",
		"#op~opbopbo#",
		"#pbo#~obpbo#",
		"#opbopbopbo#",
		"#bopbopbopb#",
		"#op~opbop~o#",
		"############",
	]
	var room := RaidRoom.new()
	room.title = "元素测试场"
	room.brief = "元素与消耗品测试"
	room.terrain = "\n".join(rows)
	room.spawn = Vector2i(1, 6)
	room.exit_cell = Vector2i(10, 5)
	room.cache_cell = RaidRoom.OFF
	room.melee = RaidRoom.OFF
	room.crossbow = RaidRoom.OFF
	room.turn_limit = 80
	room.exit_turns = 3
	room.turn_pickups = 0
	room.weather = "clear"
	return room


func _item(def_id: String, x: int = 0, y: int = 0) -> Dictionary:
	_uid += 1
	return {"uid": _uid, "def_id": def_id, "x": x, "y": y, "rotated": false}


## 重置背包物品并重开测试场（不碰全局实例）。
func _fresh(items: Array) -> void:
	GxWriteGuard.begin()
	_bag.clear()
	for it: Dictionary in items:
		_bag.add_item(it)
	GxWriteGuard.end()
	a.send_command(SetupBattleCommand.new(_room.title, _room))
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


## 结算敌方阶段（测试里没有表现层推进）。
func _flush_enemy() -> void:
	var guard := 0
	while _model.phase == "enemy" and guard < 16:
		guard += 1
		var pending: Dictionary = _model.next_pending_enemy()
		if pending.is_empty():
			break
		a.send_command(ResolveEnemyActionCommand.new(int(pending.get("id", -1))))


func _test_catalog() -> void:
	var expected := {"smoke_pod": ["烟雾弹", "green"], "ignite_vial": ["燃素罐", "blue"], "cryo_vial": ["冷凝罐", "purple"], "medkit": ["急救包", "purple"]}
	for id: String in expected:
		var def: Dictionary = LootCatalog.item_def(id)
		_check(String(def.get("name", "")) == expected[id][0] and String(def.get("tier", "")) == expected[id][1], "新消耗品数据：" + id)
		_check(String(def.get("tag", "")) == "消耗品" and int(def.get("w", 0)) == 1 and int(def.get("h", 0)) == 1, "1×1 消耗品标签：" + id)
		_check(LootCatalog.items_of_tier(String(expected[id][1])).has(id), "按品级自动进掉落池：" + id)
	_check(UseConsumableCommand.EFFECTS.has("medkit") and int(UseConsumableCommand.EFFECTS["medkit"].get("heal", 0)) == 50, "急救包 +50 HP")
	_check(int(UseConsumableCommand.EFFECTS["smoke_pod"].get("smoke", 0)) == 2, "烟雾弹休眠 2 回合")
	_check(String(UseConsumableCommand.EFFECTS["cryo_vial"].get("element", "")) == "cryo_vial" and String(UseConsumableCommand.EFFECTS["ignite_vial"].get("element", "")) == "ignite_vial", "冷凝罐 / 燃素罐是选格型元素道具")
	# 快捷栏仍 4 格：背包 5 件消耗品 → 只带前 4 件（按加入顺序）
	_fresh([_item("cryo_vial", 0, 0), _item("ignite_vial", 1, 0), _item("smoke_pod", 2, 0), _item("medkit", 3, 0), _item("tape", 4, 0)])
	var ids: Array[String] = []
	for entry: Dictionary in _model.get_loadout():
		ids.append(String(entry.get("def_id", "")))
	_check(ids == ["cryo_vial", "ignite_vial", "smoke_pod", "medkit"], "LoadoutQuery 按背包顺序取前 4 件（含新消耗品）：%s" % str(ids))


func _test_targeting_valid() -> void:
	_fresh([_item("cryo_vial", 0, 0), _item("ignite_vial", 1, 0)])
	_check(_system.element_range(_model) == 6, "基础射程 6")
	_check(_system.element_valid(_model, "cryo_vial", Vector2i(3, 6)), "冷凝罐：2 格外水面可选中")
	_check(_system.element_valid(_model, "cryo_vial", Vector2i(3, 2)), "冷凝罐：恰好 6 格外的水面可选中")
	_check(not _system.element_valid(_model, "cryo_vial", Vector2i(9, 6)), "冷凝罐：8 格外超出射程")
	_check(not _system.element_valid(_model, "cryo_vial", Vector2i(2, 6)), "冷凝罐：普通格无效（转换表无结果）")
	_check(not _system.element_valid(_model, "cryo_vial", Vector2i(1, 6)), "不能选玩家自己脚下")
	_check(_system.element_valid(_model, "ignite_vial", Vector2i(3, 6)), "燃素罐：水面可选中（→ 蒸汽）")
	_check(_system.element_valid(_model, "ignite_vial", Vector2i(2, 6)), "燃素罐：普通格可选中（→ 着火）")
	var targets: Array[Vector2i] = _system.element_targets(_model, "cryo_vial")
	_check(targets.has(Vector2i(3, 6)) and targets.has(Vector2i(3, 2)) and not targets.has(Vector2i(9, 6)), "element_targets 列出射程内合法格")
	# 投掷线被墙挡：玩家站在 (3,3)，想要冻 (5,3) 的水，但 (4,3) 是墙
	_place(Vector2i(3, 3))
	_check(not _system.element_valid(_model, "cryo_vial", Vector2i(5, 3)), "投掷线被墙挡住：不可选中")
	# 污染色块不能被点燃（防破坏惩罚 / 配对）
	_fresh([_item("ignite_vial", 0, 0)])
	GxWriteGuard.begin()
	_model.add_penalty_tile(Vector2i(2, 5), "blue")
	GxWriteGuard.end()
	_check(not _system.element_valid(_model, "ignite_vial", Vector2i(2, 5)), "燃素罐不能点燃污染色块")


func _test_use_actions() -> void:
	_fresh([_item("cryo_vial", 0, 0), _item("ignite_vial", 1, 0)])
	var before: int = _bag.item_count()
	# 缺 target：选中格类道具直接无效（不扣物品、不耗回合）
	a.send_command(UseConsumableCommand.new(0))
	_check(_bag.item_count() == before and _model.turn == 0 and _model.get_loadout().size() == 2, "缺 target：不扣物品不耗回合")
	# 非法目标：同样无效
	a.send_command(UseConsumableCommand.new(0, Vector2i(2, 6)))
	_check(_bag.item_count() == before and _model.turn == 0 and _model.get_loadout().size() == 2, "非法目标：不扣物品不耗回合")
	_check(_has_log("info", "不能选这里"), "非法目标给提示日志")
	logs.clear()
	# 合法目标：扣 1 件 + 1 回合 + 冰面 4 拍（触发当拍不扣）
	a.send_command(UseConsumableCommand.new(0, Vector2i(3, 6)))
	_check(_model.terrain_at(Vector2i(3, 6)) == "ice", "冷凝罐把水冻成冰面")
	_check(_model.terrain_turns_at(Vector2i(3, 6)) == 4, "冰面初始 4 拍（本拍不扣），实际 %d" % _model.terrain_turns_at(Vector2i(3, 6)))
	_check(_model.turn == 1 and _bag.item_count() == before - 1 and _model.get_loadout().size() == 1, "用掉：+1 回合、扣 1 件、补给栏移除")
	_check(_has_log("element", "冰面"), "元素日志 kind=element")
	# 冰面计时：3 次有效行动后剩 1 拍，第 4 次到期变回水
	for i: int in range(3):
		a.send_command(AdvanceRaidCommand.new())
	_check(_model.terrain_at(Vector2i(3, 6)) == "ice" and _model.terrain_turns_at(Vector2i(3, 6)) == 1, "3 拍后冰面剩 1 拍")
	logs.clear()
	a.send_command(AdvanceRaidCommand.new())
	_check(_model.terrain_at(Vector2i(3, 6)) == "water" and _model.terrain_turns_at(Vector2i(3, 6)) == 0, "第 4 拍到期的冰面融回水域（无计时）")
	_check(_has_log("terrain", "冰面消散"), "到期日志 kind=terrain")


func _test_terrain_states() -> void:
	_fresh([])
	# 水不可走；冰可走、无涉水税、敌人也可踩
	_check(not _system.is_free_cell(_model, Vector2i(3, 6)), "水不可步行（玩家）")
	_check(not _system.is_free_for_enemy(_model, Vector2i(3, 6), -1), "水不可步行（敌人）")
	GxWriteGuard.begin()
	_model.set_terrain(Vector2i(3, 6), "ice", 4)
	GxWriteGuard.end()
	_check(_system.is_free_cell(_model, Vector2i(3, 6)) and _system.is_free_for_enemy(_model, Vector2i(3, 6), -1), "冰面玩家与敌方都可走")
	_place(Vector2i(2, 6), Vector2i(1, 0))
	a.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	_check(_model.player_pos == Vector2i(3, 6) and _model.turn == 1, "踩上冰面只花 1 回合（无涉水税）")
	_check(_model.terrain_turns_at(Vector2i(3, 6)) == 3, "行动结算后冰面 4 → 3")
	# 冰融化时格上有单位：顺延 1 拍（不能把人埋进水里）
	_place(Vector2i(3, 6), Vector2i(1, 0))
	GxWriteGuard.begin()
	_model.set_terrain(Vector2i(3, 6), "ice", 1)
	GxWriteGuard.end()
	a.send_command(AdvanceRaidCommand.new())
	_check(_model.terrain_at(Vector2i(3, 6)) == "ice" and _model.terrain_turns_at(Vector2i(3, 6)) == 1, "玩家站在冰上：融化顺延 1 拍")
	a.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	_check(_model.player_pos == Vector2i(4, 6), "走到岸上")
	a.send_command(AdvanceRaidCommand.new())
	_check(_model.terrain_at(Vector2i(3, 6)) == "water", "离岸后冰面到期融回水")
	# 蒸汽：不可走、3 拍后凝回水；蒸汽上不可能有单位
	_fresh([])
	GxWriteGuard.begin()
	_model.set_terrain(Vector2i(3, 6), "steam", 3)
	GxWriteGuard.end()
	_check(not _system.is_free_cell(_model, Vector2i(3, 6)) and not _system.is_free_for_enemy(_model, Vector2i(3, 6), -1), "蒸汽不可步行")
	for i: int in range(3):
		a.send_command(AdvanceRaidCommand.new())
	_check(_model.terrain_at(Vector2i(3, 6)) == "water", "蒸汽 3 拍后凝回水")
	# 着火：不可走、每拍对格上敌人 15 伤、2 拍后熄灭成空格（原色块被烧掉）
	_fresh([])
	GxWriteGuard.begin()
	var eid: int = _model.add_enemy("melee", Vector2i(2, 6), 50, 3)
	_model.set_terrain(Vector2i(2, 6), "fire", 2, true)
	GxWriteGuard.end()
	_check(not _system.is_free_cell(_model, Vector2i(2, 6)) and not _system.is_free_for_enemy(_model, Vector2i(2, 6), eid), "着火格不可步行")
	_check(_model.tile_color(Vector2i(2, 6)) == "", "着火格原来色块已被烧掉")
	GxWriteGuard.begin()
	var changes: Array[Dictionary] = _system.tick_terrain(_model)
	GxWriteGuard.end()
	_check(_model.enemy_by_id(eid).get("hp", 0) == 35, "火每拍对格上敌人 15 伤（50 → 35），实际 %s" % str(_model.enemy_by_id(eid).get("hp", 0)))
	_check(not changes.is_empty() and String(changes[0].get("event", "")) == "burn", "tick_terrain 返回 burn 事件")
	GxWriteGuard.begin()
	changes = _system.tick_terrain(_model)
	GxWriteGuard.end()
	_check(_model.terrain_at(Vector2i(2, 6)) == "" and _model.terrain_turns_at(Vector2i(2, 6)) == 0, "火 2 拍后熄灭成空格")
	_check(_model.enemy_by_id(eid).get("hp", 0) == 20, "第 2 拍再烧 15 伤（35 → 20）")


func _test_chain() -> void:
	# 水 —火→ 蒸汽；蒸汽 —冰→ 水；水 —冰→ 冰；冰 —火→ 水；火 —冰→ 空地（闭环）
	_fresh([_item("ignite_vial", 0, 0), _item("cryo_vial", 1, 0)])
	a.send_command(UseConsumableCommand.new(0, Vector2i(3, 6)))
	_check(_model.terrain_at(Vector2i(3, 6)) == "steam" and _model.terrain_turns_at(Vector2i(3, 6)) == 3, "燃素罐烧水 → 蒸汽 3 拍")
	a.send_command(AdvanceRaidCommand.new())
	_check(_model.terrain_turns_at(Vector2i(3, 6)) == 2, "蒸汽 3 → 2 拍")
	# v1.3 槽位固定：用掉 1 号位（槽 0）后不左移，冷凝罐仍在 2 号位（槽 1）
	a.send_command(UseConsumableCommand.new(1, Vector2i(3, 6)))
	_check(_model.terrain_at(Vector2i(3, 6)) == "water" and _model.terrain_turns_at(Vector2i(3, 6)) == 0, "冷凝罐把蒸汽立刻凝回水（永久，无计时）")
	# 再冻一次水 → 冰，然后用火融回水
	_fresh([_item("cryo_vial", 0, 0), _item("ignite_vial", 1, 0)])
	a.send_command(UseConsumableCommand.new(0, Vector2i(3, 6)))
	_check(_model.terrain_at(Vector2i(3, 6)) == "ice", "水 → 冰")
	a.send_command(UseConsumableCommand.new(1, Vector2i(3, 6)))
	_check(_model.terrain_at(Vector2i(3, 6)) == "water", "火（燃素罐，槽 1）把冰融回水")
	# 火 → 凝回空地：先燃素罐点普通格造火，再冷凝罐灭掉
	_fresh([_item("ignite_vial", 0, 0), _item("cryo_vial", 1, 0)])
	var color_before: String = _model.tile_color(Vector2i(2, 6))
	_check(color_before != "", "普通格原本有色块")
	a.send_command(UseConsumableCommand.new(0, Vector2i(2, 6)))
	_check(_model.terrain_at(Vector2i(2, 6)) == "fire" and _model.tile_color(Vector2i(2, 6)) == "", "燃素罐点普通格：着火并烧掉原色块")
	a.send_command(UseConsumableCommand.new(1, Vector2i(2, 6)))
	_check(_model.terrain_at(Vector2i(2, 6)) == "", "冷凝罐（槽 1）灭火 → 变回空地")
	_check(_model.tile_color(Vector2i(2, 6)) == "", "烧掉的色块不会回来（空格）")


func _test_smoke_and_medkit() -> void:
	# 急救包 +50 HP，且不超过上限
	_fresh([_item("medkit", 0, 0)])
	GxWriteGuard.begin()
	_model.set_player_hp(40)
	GxWriteGuard.end()
	a.send_command(UseConsumableCommand.new(0))
	_check(_model.player_hp == 90 and _model.turn == 1, "急救包回复 50（40 → 90）并耗 1 回合")
	_check(_has_log("item", "急救包"), "急救包日志")
	_fresh([_item("medkit", 0, 0)])
	GxWriteGuard.begin()
	_model.set_player_hp(80)
	GxWriteGuard.end()
	a.send_command(UseConsumableCommand.new(0))
	_check(_model.player_hp == _model.player_max_hp, "急救包不超过生命上限（80 → %d）" % _model.player_max_hp)
	# 烟雾弹：3×3 内敌人休眠 2 回合，不攻击、意图 wait；被打立刻醒
	_fresh([_item("smoke_pod", 0, 0)])
	GxWriteGuard.begin()
	var eid: int = _model.add_enemy("melee", Vector2i(2, 6), 80, 1)
	_model.set_enemy_alerted(eid, true)
	_model.set_enemy_intent(eid, {"kind": "attack", "damage": 20, "cells": [Vector2i(1, 6), Vector2i(2, 6), Vector2i(3, 6)]})
	GxWriteGuard.end()
	var hp_before: int = _model.player_hp
	a.send_command(UseConsumableCommand.new(0))
	var enemy: Dictionary = _model.enemy_by_id(eid)
	_check(int(enemy.get("sleep", 0)) == 2, "烟雾弹让 3×3 内敌人休眠 2 回合")
	_check(String(enemy.get("intent", {}).get("kind", "")) == "wait", "休眠当拍意图改为 wait（红区消失）")
	_check(_model.phase == "enemy", "用补给后进入敌方阶段")
	_flush_enemy()
	_check(_model.player_hp == hp_before, "休眠的敌人这一轮没有出手（玩家生命不变）")
	_check(int(_model.enemy_by_id(eid).get("sleep", -1)) == 1, "敌方阶段结束后休眠 2 → 1")
	_check(String(_model.enemy_by_id(eid).get("intent", {}).get("kind", "")) == "wait", "休眠中下一轮意图仍是 wait")
	GxWriteGuard.begin()
	_model.damage_enemy(eid, 1)
	GxWriteGuard.end()
	_check(int(_model.enemy_by_id(eid).get("sleep", -1)) == 0, "被打立刻醒（sleep 清零）")


## v1.3：局内快捷栏装卸（固定 4 槽 + SetLoadoutSlotCommand）。
func _test_loadout_slot_command() -> void:
	_fresh([_item("smoke_pod", 0, 0), _item("ration", 1, 0), _item("tape", 2, 0), _item("cryo_vial", 3, 0), _item("ignite_vial", 4, 0), _item("cloth", 5, 0)])
	var by_def := {}
	for it: Dictionary in _bag.get_items():
		by_def[String(it["def_id"])] = int(it["uid"])
	var ignite_uid: int = by_def.get("ignite_vial", -1)
	var cloth_uid: int = by_def.get("cloth", -1)
	_check(ignite_uid > 0 and cloth_uid > 0, "测试背包含第 5 件消耗品与非消耗品")
	_check(String(_model.loadout_item(0).get("def_id", "")) == "smoke_pod" and String(_model.loadout_item(3).get("def_id", "")) == "cryo_vial", "开局 loadout 按顺序占槽 0..3")
	_check(_model.loadout_slots().size() == 4 and _model.get_loadout().size() == 4, "固定 4 槽：loadout_slots 恒 4 项、紧凑列表 4 件")
	var turn: int = _model.turn
	# 1) 装到槽 0：替换 smoke_pod（旧件仍留在背包）
	var to0 := SetLoadoutSlotCommand.new(0, ignite_uid)
	a.send_command(to0)
	_check(to0.applied and String(_model.loadout_item(0).get("def_id", "")) == "ignite_vial", "装到快捷栏 1 号位（槽 0）")
	_check(_model.turn == turn, "装卸快捷栏 0 回合")
	_check(not _bag.item_by_uid(by_def["smoke_pod"]).is_empty(), "被替换的消耗品仍留在背包")
	# 2) 同一件挪到槽 2：原槽清空、槽 2 替换 tape
	var to2 := SetLoadoutSlotCommand.new(2, ignite_uid)
	a.send_command(to2)
	_check(to2.applied and _model.loadout_item(0).is_empty() and String(_model.loadout_item(2).get("def_id", "")) == "ignite_vial", "已装入的物品挪到槽 2：原槽清空")
	_check(_model.get_loadout().size() == 3, "槽位固定：紧凑列表按空槽过滤后 3 件")
	_check(not _bag.item_by_uid(by_def["tape"]).is_empty(), "目标槽原物品留在背包")
	# 3) 清空槽 2
	var clear := SetLoadoutSlotCommand.new(2, -1)
	a.send_command(clear)
	_check(clear.applied and _model.loadout_item(2).is_empty() and _model.get_loadout().size() == 2, "清空快捷栏格：槽 2 变空")
	# 4) 拒绝：非消耗品 / 越界槽 / 不存在 uid / 清空已空槽
	var bad_item := SetLoadoutSlotCommand.new(0, cloth_uid)
	a.send_command(bad_item)
	_check(not bad_item.applied and bad_item.reason != "" and _model.loadout_item(0).is_empty(), "非消耗品不能装快捷栏")
	var bad_slot := SetLoadoutSlotCommand.new(9, ignite_uid)
	a.send_command(bad_slot)
	_check(not bad_slot.applied, "越界槽位拒绝")
	var bad_uid := SetLoadoutSlotCommand.new(1, 999999)
	a.send_command(bad_uid)
	_check(not bad_uid.applied, "不存在的 uid 拒绝")
	var empty_clear := SetLoadoutSlotCommand.new(3, -1)
	# 槽 3 当前是 cryo 已占用 → 先清空再试清空已空槽
	a.send_command(SetLoadoutSlotCommand.new(3, -1))
	empty_clear = SetLoadoutSlotCommand.new(3, -1)
	a.send_command(empty_clear)
	_check(not empty_clear.applied, "清空已空槽位无效")
	# 5) 使用某槽物品只清空该槽，其余槽不左移（此时槽 1 = ration）
	_fresh([_item("ration", 0, 0), _item("cryo_vial", 1, 0)])
	GxWriteGuard.begin()
	_model.set_player_hp(40)
	GxWriteGuard.end()
	a.send_command(UseConsumableCommand.new(0))
	_check(_model.player_hp == 70 and _model.loadout_item(0).is_empty() and String(_model.loadout_item(1).get("def_id", "")) == "cryo_vial", "用掉槽 0：只清槽 0，槽 1 不左移")
	# 6) 快照往返保留固定槽位
	var snap: Dictionary = _model.capture_raid_snapshot()
	GxWriteGuard.begin()
	_model.restore_raid_snapshot(snap)
	GxWriteGuard.end()
	_check(_model.loadout_item(0).is_empty() and String(_model.loadout_item(1).get("def_id", "")) == "cryo_vial", "快照往返保留空槽与槽位")


func _test_snapshot() -> void:
	_fresh([])
	GxWriteGuard.begin()
	_model.set_terrain(Vector2i(3, 6), "ice", 3)
	_model.set_terrain(Vector2i(2, 6), "fire", 2, true)
	GxWriteGuard.end()
	var snap: Dictionary = _model.capture_raid_snapshot()
	_check(snap.has("terrain_turns") and snap.has("weather"), "快照含 terrain_turns 与 weather")
	GxWriteGuard.begin()
	_model.set_terrain(Vector2i(3, 6), "water", 0)
	_model.set_terrain(Vector2i(2, 6), "", 0)
	_model.weather = "rain"
	GxWriteGuard.end()
	GxWriteGuard.begin()
	_model.restore_raid_snapshot(snap)
	GxWriteGuard.end()
	_check(_model.terrain_at(Vector2i(3, 6)) == "ice" and _model.terrain_turns_at(Vector2i(3, 6)) == 3, "快照恢复：冰面与剩余拍数")
	_check(_model.terrain_at(Vector2i(2, 6)) == "fire" and _model.terrain_turns_at(Vector2i(2, 6)) == 2, "快照恢复：着火与剩余拍数")
	_check(_model.weather == "clear", "快照恢复：天气")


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


func _test_scene_targeting() -> void:
	var arch := GameArchitecture.get_instance()
	var model := arch.get_model(BattleModel) as BattleModel
	var rig := arch.get_model(RigModel) as RigModel
	var bag := arch.get_model(BackpackModel) as BackpackModel
	var loot := arch.get_model(LootModel) as LootModel
	arch.send_command(RigCommand.new())
	GxWriteGuard.begin()
	bag.clear()
	bag.add_item({"uid": loot.new_uid(), "def_id": "cryo_vial", "x": 0, "y": 0, "rotated": false})
	GxWriteGuard.end()
	arch.send_command(PrepareRaidCommand.new(_make_room(), rig.current()))
	change_scene_to_file("res://scenes/battle.tscn")
	await _frames(5)
	_check(current_scene != null and current_scene.name == "Battle", "进入真实战斗场景")
	if current_scene == null or current_scene.name != "Battle":
		return
	var scene := current_scene
	var board := scene.get_node("%Board") as BattleBoardView
	_check(model.get_loadout().size() == 1 and String(model.get_loadout()[0].get("def_id", "")) == "cryo_vial", "冷凝罐进入快捷补给栏槽 0")
	# v1.3：打开背包面板（Tab）也要有 4 格快捷补给栏（显示当前 loadout 与按键）
	await _key(KEY_TAB)
	var inv := scene.get("_inv_panel") as InventoryPanel
	_check(inv != null and bool(scene.get("_inventory_open")), "Tab 打开局内背包面板")
	if inv != null:
		var qb := inv.quick_bar
		var qb_items: Array = qb.get("_items") if qb != null else []
		var qb_keys: PackedStringArray = qb.get("_keys") if qb != null else PackedStringArray()
		_check(qb != null and QuickBar.SLOT_COUNT == 4, "背包面板挂 4 格快捷补给栏")
		_check(qb != null and qb_items.size() == 4 and qb_keys.size() == 4 and qb.slot_filled(0) and not qb.slot_filled(1), "快捷补给栏按槽位显示（槽 0 冷凝罐、其余空）与 4 个按键")
		_check(qb != null and (qb as Control).custom_minimum_size.x >= 4.0 * 60.0, "快捷补给栏宽度容纳 4 格")
		# 操作提示不内联进面板，改走屏幕中上方 Toast 弹窗（v1.3）
		var toast := scene.get("_toast") as BattleToast
		_check(toast != null, "战斗场景挂载顶部提示弹窗 BattleToast")
		_check(inv.get_node_or_null("%InvNotice") == null, "背包面板不再有内联提示行")
		# 点击已占用快捷栏格 = 移出快捷栏（物品仍在背包）→ 双击背包里的消耗品 = 装回第一个空槽
		qb.slot_clicked.emit(0)
		await _frames(2)
		_check(model.loadout_item(0).is_empty() and bag.item_count() == 1, "点快捷栏格：移出快捷栏，物品仍留在背包")
		_check(not qb.slot_filled(0), "快捷栏槽 0 变空")
		_check(toast != null and toast.active_texts().has("已移出快捷栏：冷凝罐"), "顶部 Toast 显示移出快捷栏提示")
		var bp_payload: DragPayload = inv.backpack_grid.payload_at(Vector2(16, 16))
		_check(bp_payload != null and bp_payload.def_id == "cryo_vial", "背包网格上有冷凝罐可双击")
		if bp_payload != null:
			scene.call("_inventory_double_click", bp_payload, inv.backpack_grid)
			await _frames(2)
		_check(String(model.loadout_item(0).get("def_id", "")) == "cryo_vial" and qb.slot_filled(0), "双击背包消耗品：装回快捷栏 1 号位")
		_check(toast != null and toast.active_texts().has("已装到快捷栏 1 号位：冷凝罐"), "顶部 Toast 显示装回快捷栏提示")
	await _key(KEY_TAB)
	_check(not bool(scene.get("_inventory_open")), "再按 Tab 关闭背包面板")
	# 按 1 进入选格模式：世界静止、不扣物品不耗回合
	await _key(KEY_1)
	_check(bool(scene.get("_targeting")) and bool(board.get("_targeting")), "按 1 进入选格模式（场景 + 棋盘）")
	_check(Vector2i(scene.get("_target_cursor")) == Vector2i(3, 6), "初始光标落在最近的合法格（水面 (3,6)），实际 %s" % str(scene.get("_target_cursor")))
	_check(model.turn == 0 and bag.item_count() == 1, "进入选格不耗回合、不扣物品")
	# 选格中屏蔽移动 / 地图 / 背包
	await _key(KEY_D)
	await _key(KEY_M)
	await _key(KEY_TAB)
	_check(model.player_pos == Vector2i(1, 6) and model.turn == 0, "选格期间移动被屏蔽")
	_check(not scene.get_node("%Atlas").visible and not bool(scene.get("_inventory_open")), "选格期间 M / Tab 被屏蔽")
	# 光标移动：初始 (3,6) → D 到 (4,6) → A 回到 (3,6)（合法格）
	_check(Vector2i(scene.get("_target_cursor")) == Vector2i(4, 6), "光标可移到相邻格 (4,6)")
	await _key(KEY_A)
	_check(Vector2i(scene.get("_target_cursor")) == Vector2i(3, 6), "光标可移回合法格 (3,6)")
	# 移到无效格时 F 不会扣物品（先移到 (4,6) 再确认）
	await _key(KEY_D)
	await _key(KEY_F)
	_check(bool(scene.get("_targeting")) and model.turn == 0 and bag.item_count() == 1, "无效格确认：仍停在选格、不扣物品")
	# Esc 取消：退出选格、0 回合、不扣物品
	await _key(KEY_ESCAPE)
	_check(not bool(scene.get("_targeting")) and not bool(board.get("_targeting")), "Esc 退出选格模式")
	_check(model.turn == 0 and bag.item_count() == 1 and model.get_loadout().size() == 1, "取消选格：0 回合、不扣物品")
	# 重新选格（光标回到最近的合法格 (3,6)）→ F 确认 → 冰面生成、扣物品、耗 1 回合
	await _key(KEY_1)
	_check(bool(scene.get("_targeting")), "再次进入选格")
	_check(Vector2i(scene.get("_target_cursor")) == Vector2i(3, 6), "重新进入时光标回到最近的合法格")
	await _key(KEY_F)
	await _frames(4)
	_check(not bool(scene.get("_targeting")), "确认后退出选格")
	_check(model.terrain_at(Vector2i(3, 6)) == "ice" and model.terrain_turns_at(Vector2i(3, 6)) == 4, "确认后水面冻成冰面（4 拍）")
	_check(model.turn == 1 and bag.item_count() == 0 and model.get_loadout().is_empty(), "确认后耗 1 回合、扣掉冷凝罐、补给栏移除")
	scene.queue_free()
	await _frames(3)
