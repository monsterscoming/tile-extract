class_name EnterSubRoomCommand
extends GxCommand
## 意图：站在主图的副本入口格上按 E → 进入「独立限时副本」子关卡（规则书 v1.0）。
## 规则：
##   · 进门花主图 1 回合（按搜索 / 交易同价；不推进主图敌方阶段——人已离场），主图负面状态照常递减一次；
##   · 主图全部状态（盘面 / 敌人 / 中立者 / 宝箱与容器 / 探索 / 机关 / 补给站 / 已开的门 / 延时罐 / 回合 / 状态）
##     拍快照存进 BattleModel._sub_return，主图时钟冻结；
##   · 子关卡用自己 RaidRoom 的 turn_limit 与 exit_cell（返回信标），turn 从 0 开始计时；
##   · 背包 / 血量 / 能量 / 当前武器 / 补给栏 / 装备加成跨层保留（带伤进、带伤出）；
##   · 子关卡里倒下或副本时限耗尽 → FinishRaidCommand 整局失败；回到主图由 ExitSubRoomCommand 负责。
## 只支持一层嵌套（子关卡不能再带副本入口）。

const ENTRY_TURN_COST := 1

var _portal: Vector2i


func _init(portal: Vector2i) -> void:
	_portal = portal


func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var system := get_system(BattleSystem) as BattleSystem
	var loot := get_model(LootModel) as LootModel
	if model == null or system == null or loot == null:
		return
	if model.phase != "player" or not model.in_raid() or model.in_sub_room() or not model.report.is_empty():
		return
	if model.player_pos != _portal:
		return
	var path: String = model.sub_portal_target(_portal)
	if path == "":
		return
	var sub_room: RaidRoom = RoomLibrary.load_path(path)
	if sub_room == null or not sub_room.problem().is_empty():
		send_event(BattleLogEvent.create("副本入口无法读取，这一步没有生效。", "info"))
		return
	# 1) 进门代价：主图回合 +1（不推进主图敌方阶段）；主图状态照常递减一次
	model.set_turn(model.turn + ENTRY_TURN_COST)
	model.tick_statuses()
	# 2) 拍主图快照（战斗盘 + 容器），并记下要带进副本的玩家状态
	var battle_snapshot: Dictionary = model.capture_raid_snapshot()
	var loot_snapshot: Dictionary = loot.capture_raid_snapshot()
	var carry_max_hp: int = model.player_max_hp
	var carry_hp: int = model.player_hp
	var carry_energy: int = model.energy
	var carry_equipped: String = model.equipped_color
	var carry_gear: bool = model.has_gear
	var carried_loadout: Array[Dictionary] = model.get_loadout()
	var carried_uids: Array[int] = model.start_uids.duplicate()
	# 3) 搭子关卡盘面：同一套 build_tiles / spawn_units；玩家落在子关卡出生点
	var def: Dictionary = sub_room.definition()
	var w: int = int(def.get("w", 0))
	var h: int = int(def.get("h", 0))
	model.begin_level(sub_room.title, w, h)
	system.build_tiles(model, def)
	var spawn_raw: Variant = def.get("player", [0, 0])
	if spawn_raw is Array and (spawn_raw as Array).size() >= 2:
		model.set_player_pos(Vector2i(int(spawn_raw[0]), int(spawn_raw[1])))
	model.set_facing(Vector2i(1, 0))
	system.spawn_units(model, def)
	# 4) 子关卡自己的时钟 / 点位 / 机关 / 回合道具；主图容器先撤下（快照里已保存）
	loot.remove_containers_from(BattleModel.CHEST_CONTAINER_BASE)
	model.configure_sub_room(sub_room)
	model.carry_player_state(carry_max_hp, carry_hp, carry_energy, carry_equipped, carry_gear)
	model.start_uids.clear()
	for uid: int in carried_uids:
		model.start_uids.append(uid)
	model.set_loadout(carried_loadout)
	# 5) 记下主图快照并开副本上下文
	model.set_sub_context(true, {"battle": battle_snapshot, "loot": loot_snapshot, "portal": _portal})
	system.sync_death_chests(model, loot)
	system.compute_intents(model)
	send_event(BattleLogEvent.create("进入副本【%s】：独立时限 %d 回合（主图时钟已冻结）。" % [sub_room.title, model.turn_limit], "sub_enter"))
