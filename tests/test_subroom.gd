extends SceneTree
## 嵌套副本 · 独立限时副本（规则书 v1.0）：入口绑定与校验、进入 / 退出命令、
## 主图快照冻结与原样恢复、独立时钟、携带状态（血量 / 能量 / 武器 / 背包）、补给栏剪枝、
## 副本超时失败、回主图超时失败、存档往返与三图入口。

var a := GameArchitecture.new()
var failed := 0
var logs: Array[Dictionary] = []
var _model: BattleModel
var _system: BattleSystem
var _bag: BackpackModel
var _loot: LootModel
var _inventory: InventorySystem
var _room: RaidRoom
var _sub: RaidRoom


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
	_loot = a.get_model(LootModel) as LootModel
	_inventory = a.get_system(InventorySystem) as InventorySystem
	var log_handler := func(event: BattleLogEvent) -> void:
		logs.append({"text": event.text, "kind": event.kind})
	a.register_event(BattleLogEvent, log_handler)
	_sub = load("res://core/data/sunk_hold.tres") as RaidRoom
	_room = _make_main_room()
	_test_validation()
	_test_roundtrip()
	_test_shipped()
	_test_enter_and_exit_roundtrip()
	_test_cannot_extract_in_sub()
	_test_sub_timeout_fails_raid()
	_test_return_overdue_fails_raid()
	a.unregister_event(BattleLogEvent, log_handler)
	_room = null
	_sub = null
	a.deinitialize()
	print("SUBROOM: all passed" if failed == 0 else "SUBROOM: %d failures" % failed)
	quit(0 if failed == 0 else 1)


## 10×8 主图：入口 (4,4) → res://core/data/sunk_hold.tres；近战兵 (7,2)、白箱 (5,5)。
func _make_main_room() -> RaidRoom:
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
	room.title = "副本测试主图"
	room.brief = "嵌套副本测试"
	room.terrain = "\n".join(rows)
	room.spawn = Vector2i(1, 6)
	room.exit_cell = Vector2i(8, 1)
	room.cache_cell = Vector2i(5, 5)
	room.cache_tier = "white"
	room.melee = RaidRoom.OFF
	room.crossbow = RaidRoom.OFF
	room.points = {Vector2i(7, 2): "melee"}
	room.turn_limit = 40
	room.exit_turns = 3
	room.turn_pickups = 1
	room.sub_portals = {Vector2i(4, 4): "res://core/data/sunk_hold.tres"}
	return room


func _fresh_bag(items: Array = []) -> void:
	GxWriteGuard.begin()
	_bag.clear()
	for raw: Variant in items:
		if raw is Dictionary:
			_bag.add_item(raw)
	GxWriteGuard.end()


## 进入主图关卡（默认带一件军粮当补给，方便测补给栏剪枝）。返回军粮 uid。
func _setup_main(with_ration: bool = true) -> int:
	GxWriteGuard.begin()
	_bag.clear()
	# 模拟大厅出击前的选图：selected_room = 主图、kit = 默认整备
	_model.select_deployment(_room, Vector3i(0, 1, 0))
	var ration_uid := 0
	if with_ration:
		ration_uid = _loot.new_uid()
		_bag.add_item({"uid": ration_uid, "def_id": "ration", "x": 0, "y": 0})
	GxWriteGuard.end()
	a.send_command(SetupBattleCommand.new(_room.title, _room))
	logs.clear()
	return ration_uid


func _has_log(kind: String, needle: String = "") -> bool:
	for entry: Dictionary in logs:
		if String(entry.get("kind", "")) == kind and (needle == "" or String(entry.get("text", "")).contains(needle)):
			return true
	return false


func _place(pos: Vector2i) -> void:
	GxWriteGuard.begin()
	_model.set_player_pos(pos)
	GxWriteGuard.end()


func _test_validation() -> void:
	_check(_room.problem().is_empty(), "主图（带副本入口）通过校验")
	_check(_sub != null and _sub.problem().is_empty(), "子关卡 sunk_hold 通过校验")
	_check(_sub != null and _sub.sub_portals.is_empty(), "子关卡自身不带副本入口")
	var cand: Array[Vector2i] = _room.pickup_candidates()
	_check(not cand.has(Vector2i(4, 4)), "延时罐候选格排除副本入口格")
	# 空路径
	var bad := _room.duplicate(true) as RaidRoom
	bad.sub_portals = {Vector2i(4, 4): ""}
	_check(bad.problem().contains("必须填写子关卡资源路径"), "空路径被拒绝")
	# 不存在的路径
	bad = _room.duplicate(true) as RaidRoom
	bad.sub_portals = {Vector2i(4, 4): "res://core/data/no_such_room.tres"}
	_check(bad.problem().contains("不存在"), "不存在的子关卡路径被拒绝")
	# 自己指自己
	bad = _room.duplicate(true) as RaidRoom
	bad.title = "沉降货舱"
	_check(bad.problem().contains("不能是当前关卡自己"), "子关卡不能是当前关卡自己")
	# 压在墙上 / 出生点 / 其它点位上
	bad = _room.duplicate(true) as RaidRoom
	bad.sub_portals = {Vector2i(0, 0): "res://core/data/sunk_hold.tres"}
	_check(bad.problem().contains("占墙"), "副本入口不能压在墙上")
	bad = _room.duplicate(true) as RaidRoom
	bad.sub_portals = {Vector2i(1, 6): "res://core/data/sunk_hold.tres"}
	_check(bad.problem().contains("重叠"), "副本入口不能压在出生点上")
	bad = _room.duplicate(true) as RaidRoom
	bad.sub_portals = {Vector2i(7, 2): "res://core/data/sunk_hold.tres"}
	_check(bad.problem().contains("重叠"), "副本入口不能压在其它点位上")
	# 子关卡不能再带副本入口（只支持一层嵌套）
	var nested := RaidRoom.new()
	nested.title = "嵌套测试图"
	nested.terrain = _room.terrain
	nested.spawn = Vector2i(1, 6)
	nested.exit_cell = Vector2i(8, 1)
	nested.cache_cell = RaidRoom.OFF
	nested.melee = RaidRoom.OFF
	nested.crossbow = RaidRoom.OFF
	nested.turn_limit = 40
	nested.exit_turns = 3
	nested.turn_pickups = 0
	nested.sub_portals = {Vector2i(4, 4): "res://core/data/sunk_hold.tres"}
	var nested_path := "res://.godot/tmp_nested_portal.tres"
	var saved: int = ResourceSaver.save(nested, nested_path)
	_check(saved == OK, "写出临时嵌套关卡资源")
	if saved == OK:
		bad = _room.duplicate(true) as RaidRoom
		bad.sub_portals = {Vector2i(4, 4): nested_path}
		_check(bad.problem().contains("只支持一层嵌套"), "子关卡不能再带副本入口")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(nested_path))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(nested_path + ".uid"))
	_check(_room.problem().is_empty(), "清理后主图仍通过校验")


func _test_roundtrip() -> void:
	var folder := "res://.godot/subroom-test-%d/" % Time.get_ticks_usec()
	_check(DirAccess.make_dir_recursive_absolute(folder) == OK, "临时目录")
	_check(RoomLibrary.store(_room, folder) == OK, "写入含副本入口的关卡")
	var file := folder + _room.title.sha256_text() + ".cfg"
	var read := RoomLibrary.read(file)
	_check(read != null and read.sub_portals == _room.sub_portals, "读回 sub_portals 一致")
	_check(RoomLibrary.load_path(file) != null and RoomLibrary.load_path(file).sub_portals == _room.sub_portals, "load_path 可读取自制 .cfg 关卡")
	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(folder)


func _test_shipped() -> void:
	var basin := load("res://core/data/basin.tres") as RaidRoom
	_check(basin != null and basin.problem().is_empty() and basin.sub_portals.get(Vector2i(6, 21), "") == "res://core/data/sunk_hold.tres", "沉雾矿谷：旧井口 (6,21) 入口 → 沉降货舱")
	var tidal := load("res://core/data/tidal.tres") as RaidRoom
	_check(tidal != null and tidal.problem().is_empty() and tidal.sub_portals.get(Vector2i(7, 28), "") == "res://core/data/sunk_hold.tres", "潮汐船坞：沉船滩 (7,28) 入口 → 沉降货舱")
	var relay := load("res://core/data/relay.tres") as RaidRoom
	_check(relay != null and relay.sub_portals.is_empty(), "北岭教学图不设副本入口")
	# 布阵沉雾矿谷：入口格是空地（可走、不是墙 / 特殊地形），模型能查到目标路径
	a.send_command(SetupBattleCommand.new("basin", basin))
	_check(_model.sub_portal_target(Vector2i(6, 21)) == "res://core/data/sunk_hold.tres", "Setup 后模型登记主图副本入口")
	_check(_system.is_free_cell(_model, Vector2i(6, 21)), "副本入口格可走")
	_check(_model.sub_portal_target(Vector2i(5, 21)) == "", "非入口格返回空路径")


func _test_enter_and_exit_roundtrip() -> void:
	var ration_uid := _setup_main(true)
	_check(_model.get_loadout().size() == 1 and int(_model.get_loadout()[0].get("uid", -1)) == ration_uid, "主图补给栏带进军粮")
	# 给主图贴状态标签：回合 / 血量 / 能量 / 武器 / 击杀敌人留死亡宝箱 / 滞重 / 延时罐
	GxWriteGuard.begin()
	_model.set_turn(5)
	_model.set_player_hp(77)
	_model.set_energy(3)
	_model.set_equipped("orange")
	_model.set_player_pos(Vector2i(4, 4))
	_model.damage_enemy(1, 999)
	_model.add_status("drag", 2)
	GxWriteGuard.end()
	var death_cid := -1
	for chest: Dictionary in _model.get_chests():
		if String(chest.get("type", "")) == "melee":
			death_cid = int(chest.get("container_id", -1))
	_check(death_cid >= 0 and _model.has_chest_at(Vector2i(7, 2)), "主图近战兵倒下留死亡宝箱")
	GxWriteGuard.begin()
	_system.sync_death_chests(_model, _loot)
	var death_grid := _loot.get_loot_grid(death_cid)
	if death_grid != null:
		death_grid.add_item({"uid": _loot.new_uid(), "def_id": "ration", "x": 0, "y": 0})
	_loot.advance_search(death_cid)
	GxWriteGuard.end()
	_check(_loot.get_container(death_cid).get("done", -1) == 1 and _loot.get_loot(death_cid).size() == 1, "主图死亡宝箱容器已搜 1 拍且有 1 件物品")
	var main_pickups: Array[Vector2i] = []
	for cell: Vector2i in _model.get_pickups():
		main_pickups.append(cell)
	var main_max_hp: int = _model.player_max_hp

	# ---- 进入副本 ----
	logs.clear()
	a.send_command(EnterSubRoomCommand.new(Vector2i(4, 4)))
	_check(_model.in_sub_room(), "进入副本后 in_sub_room() 为真")
	_check(_model.active_room == _sub and _model.selected_room == _room, "active_room = 子关卡，selected_room 仍是主图")
	_check(_model.level_id == "沉降货舱" and _model.width == 14 and _model.height == 10, "盘面换成子关卡 14×10")
	_check(_model.turn == 0 and _model.turn_limit == 26, "副本时钟从 0 开始、自己的时限 26（主图 40 被冻结）")
	_check(_model.exit_cell == Vector2i(12, 1), "副本返回信标 = 子关卡 exit_cell")
	_check(_model.player_pos == Vector2i(1, 8), "落在子关卡出生点")
	_check(_model.player_hp == 77 and _model.energy == 3 and _model.equipped_color == "orange" and _model.player_max_hp == main_max_hp, "血量 / 能量 / 武器 / 血量上限带进副本")
	_check(_model.enemy_count() == 2, "子关卡有 2 个敌人")
	_check(_model.get_chests().size() == 2 and _model.pickup_count() == 1, "子关卡有 2 个箱子与 1 个延时罐")
	_check(_model.get_terrain_cells().size() == 9, "子关卡 9 格特殊地形")
	_check(not _model.has_status("drag"), "副本从干净状态开始（主图滞重留在快照里）")
	_check(_model.start_uids.has(ration_uid), "起手物品 uid 清单带进副本（失败扣物用）")
	_check(_model.get_loadout().size() == 1 and int(_model.get_loadout()[0].get("uid", -1)) == ration_uid, "补给栏带进副本")
	_check(_model.sub_portals.is_empty(), "子关卡内没有副本入口")
	_check(_has_log("sub_enter", "沉降货舱") and _has_log("sub_enter", "26"), "进入副本日志")
	var sub_containers: Array[Dictionary] = _loot.get_containers()
	_check(sub_containers.size() == 2, "容器换成子关卡的 2 个箱子，实际 %d" % sub_containers.size())
	_check(_loot.get_container(death_cid).is_empty() or int(_loot.get_container(death_cid).get("done", -1)) == 0, "主图死亡宝箱进度不在子关卡里冒出来")

	# ---- 副本里做点事：捡一件物品进背包、用掉军粮、改血量 / 能量 / 武器 ----
	GxWriteGuard.begin()
	var found := _inventory.auto_place(_bag, {"uid": _loot.new_uid(), "def_id": "gear"})
	GxWriteGuard.end()
	_check(found, "副本里捡到 1 件齿轮放进背包")
	var gear_uid := -1
	for item: Dictionary in _bag.get_items():
		if String(item.get("def_id", "")) == "gear":
			gear_uid = int(item.get("uid", -1))
	GxWriteGuard.begin()
	_model.remove_loadout_slot(0)
	_bag.remove_by_uid(ration_uid)
	_model.set_player_pos(Vector2i(12, 1))
	_model.set_player_hp(60)
	_model.set_energy(7)
	_model.set_equipped("purple")
	GxWriteGuard.end()

	# ---- 退出副本 ----
	logs.clear()
	a.send_command(ExitSubRoomCommand.new())
	_check(not _model.in_sub_room(), "退出副本后 in_sub_room() 为假")
	_check(_model.active_room == _room and _model.selected_room == _room, "回到主图（active_room / selected_room）")
	_check(_model.level_id == _room.title and _model.width == 10 and _model.height == 8, "盘面换回主图 10×8")
	_check(_model.exit_cell == _room.exit_cell and _model.player_pos == Vector2i(4, 4), "玩家回到主图入口格")
	_check(_model.turn == 6 and _model.turn_limit == 40, "主图回合 = 进场时 5 + 进门 1 = 6（出门不再扣主图回合），时限 40")
	_check(_model.player_hp == 60 and _model.energy == 7 and _model.equipped_color == "purple", "副本里的当前血量 / 能量 / 武器带出来")
	_check(_model.player_max_hp == main_max_hp, "血量上限不变")
	_check(_model.enemy_count() == 0 and _model.has_chest_at(Vector2i(7, 2)), "主图敌人状态原样恢复（死掉的近战兵与死亡宝箱）")
	_check(_model.get_chests().size() == 2, "主图宝箱列表恢复：地图箱 + 死亡宝箱，实际 %d" % _model.get_chests().size())
	var restored_loot: Dictionary = _loot.get_container(death_cid)
	_check(restored_loot.get("done", -1) == 1 and _loot.get_loot(death_cid).size() == 1 and String(_loot.get_loot(death_cid)[0].get("def_id", "")) == "ration", "主图死亡宝箱容器（进度 1 拍 + 1 件军粮）原样恢复")
	_check(_loot.get_containers().size() == 2, "主图容器数量恢复为 2，实际 %d" % _loot.get_containers().size())
	var pickups_back: Array[Vector2i] = []
	for cell: Vector2i in _model.get_pickups():
		pickups_back.append(cell)
	_check(pickups_back == main_pickups, "主图延时罐原样恢复")
	_check(_model.has_status("drag") and _model.status_turns("drag") == 2, "主图滞重状态原样恢复（副本里不继续流逝）")
	_check(not _bag.item_by_uid(gear_uid).is_empty(), "副本里捡到的齿轮带回背包")
	_check(_bag.item_by_uid(ration_uid).is_empty(), "副本里用掉的军粮没有复活")
	_check(_model.get_loadout().is_empty(), "补给栏已剪枝：用掉的军粮不回到补给栏")
	_check(_has_log("sub_exit", _room.title), "返回主图日志")
	_check(_model.phase == "player" and _model.report.is_empty(), "回到主图后仍在玩家回合、没有结算")


func _test_cannot_extract_in_sub() -> void:
	_setup_main(false)
	_place(Vector2i(4, 4))
	a.send_command(EnterSubRoomCommand.new(Vector2i(4, 4)))
	_check(_model.in_sub_room(), "进入副本")
	_place(Vector2i(12, 1))
	a.send_command(AdvanceRaidCommand.new(true))
	_check(_model.exit_progress == 0 and _model.turn == 0 and _model.report.is_empty(), "副本内站在返回信标上不会推进主图撤离读条")
	_check(_model.phase == "player", "撤离无效不进敌方阶段")


func _test_sub_timeout_fails_raid() -> void:
	var ration_uid := _setup_main(true)
	_place(Vector2i(4, 4))
	a.send_command(EnterSubRoomCommand.new(Vector2i(4, 4)))
	_check(_model.in_sub_room() and _model.turn_limit == 26, "进入副本")
	GxWriteGuard.begin()
	var gear_uid := _loot.new_uid()
	_inventory.auto_place(_bag, {"uid": gear_uid, "def_id": "gear"})
	_model.set_turn(_model.turn_limit - 1)
	GxWriteGuard.end()
	a.send_command(AdvanceRaidCommand.new(false))
	_check(not _model.report.is_empty() and _model.report.get("cause") == "副本超时" and not bool(_model.report.get("success", true)), "副本时限耗尽 → 整局失败，原因「副本超时」")
	_check(_model.phase == "lose", "失败阶段")
	_check(_bag.item_by_uid(gear_uid).is_empty(), "副本里新捡的齿轮随失败丢失")
	_check(_bag.get_items().is_empty() and _bag.item_by_uid(ration_uid).is_empty(),
		"失败全损：出击前带入的军粮也一并丢失")
	_check(_model.selected_room == _room, "失败后 selected_room 仍是主图（回大厅整备校验不炸）")
	# 副本里死亡/超时后：立刻撤掉副本上下文、主图快照恢复（active_room 回主图），不会「重进游戏还在副本里」
	_check(not _model.in_sub_room() and _model.active_room == _room, "副本失败后 active_room 回到主图、in_sub_room() 为假")
	_check(_model.level_id == _room.title and _model.turn_limit == 40 and _model.exit_cell == _room.exit_cell, "副本失败后盘面/时钟/撤离点是主图的")
	_check(int(_model.report.get("limit", -1)) == 26 and int(_model.report.get("turn", -1)) == 26, "报告记录结算时的副本用时 / 副本时限 26")
	_check(_model.sub_return_state().is_empty(), "副本上下文已清空")
	# 重新出击（SetupBattleCommand 再来一局）：重新从主图开始，而不是又落进副本
	a.send_command(SetupBattleCommand.new(_room.title, _room))
	_check(_model.active_room == _room and not _model.in_sub_room() and _model.level_id == _room.title, "重新出击回到主图")
	_check(_model.enemy_count() == 1 and _model.turn_limit == 40 and _model.player_pos == _room.spawn, "重新出击按主图重铺（1 个敌人 / 40 回合 / 主图出生点）")
	_check(_model.report.is_empty() and _model.phase == "player", "重新出击清掉上一局失败报告")


func _test_return_overdue_fails_raid() -> void:
	_setup_main(false)
	GxWriteGuard.begin()
	_model.set_player_pos(Vector2i(4, 4))
	_model.set_turn(_model.turn_limit - 1)
	GxWriteGuard.end()
	a.send_command(EnterSubRoomCommand.new(Vector2i(4, 4)))
	_check(_model.in_sub_room(), "主图只剩 1 回合时仍可进门（回到主图会立刻超时）")
	GxWriteGuard.begin()
	_model.set_player_pos(Vector2i(12, 1))
	GxWriteGuard.end()
	a.send_command(ExitSubRoomCommand.new())
	_check(_model.report.get("cause") == "撤离超时" and not bool(_model.report.get("success", true)), "回主图时主图回合已耗尽 → 撤离超时")
	_check(_model.phase == "lose" and not _model.in_sub_room(), "回到主图并失败结算")
