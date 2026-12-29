class_name SetupBattleCommand
extends GxCommand
## 意图：（重新）加载关卡：铺墙 / 满盘色块 / 玩家 / 敌人，并算出第一轮敌人意图。重置也用它。
## 战斗与搜刮打通：同时从背包挑最多 MAX_LOADOUT 件"消耗品"标签的物品带进战斗补给栏
## （UseConsumableCommand 用的那个），不消耗、不移出背包——真正扣除发生在用掉的那一刻。
## 每次（重新）布阵都会按背包当前状态重新挑一次：上一局用掉的东西自然不会再出现。

const MAX_LOADOUT := 4

var _level_id: String
var _room: RaidRoom


func _init(level_id: String = "demo_room", room: RaidRoom = null) -> void:
	_room = room
	_level_id = level_id


func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var system := get_system(BattleSystem) as BattleSystem
	if model == null or system == null:
		return
	if _room != null and not _room.problem().is_empty():
		push_warning(_room.problem())
		return
	var orders := get_model(OperationsModel) as OperationsModel if _room != null else null
	var deployment := QuestLayers.compose(_room, orders)
	var effective: RaidRoom = deployment.room
	var def: Dictionary = effective.definition() if effective != null else BattleCatalog.level(_level_id)
	if def.is_empty():
		push_warning("SetupBattleCommand: unknown level '%s'" % _level_id)
		return
	model.start_orders(deployment)
	var w: int = int(def.get("w", 0))
	var h: int = int(def.get("h", 0))
	# 新一局外勤：重置电话局内触发节流；若上局结算或切场景时还开着电话，先收起模型会话（0 回合）。
	var phone := get_model(PhoneModel) as PhoneModel
	if phone != null:
		if phone.state == PhoneModel.STATE_ACTIVE:
			var phone_system := get_system(PhoneSystem) as PhoneSystem
			var title := "外勤通讯"
			if phone_system != null:
				title = String(phone_system.call_def(phone.call_id).get("title", title))
			phone.push_inbox(phone.call_id, phone.contact_id, phone.node_id, title)
		phone.clear_session()
		phone.reset_raid_session()
	model.begin_level(_room.title if _room != null else _level_id, w, h)
	# 重新出击 / 重置：清掉上一局留下的副本上下文（主图快照等）
	model.clear_sub_context()
	# 上一局留下的死亡宝箱容器一并清掉（主场景常驻容器 id 0..4 不受影响）
	var loot_model := get_model(LootModel) as LootModel
	if loot_model != null:
		loot_model.remove_containers_from(BattleModel.CHEST_CONTAINER_BASE)
	system.build_tiles(model, def)
	var pl_raw: Variant = def.get("player", null)
	if pl_raw is Array:
		var pl: Array = pl_raw
		if pl.size() >= 2:
			model.set_player_pos(Vector2i(int(pl[0]), int(pl[1])))
	model.set_facing(Vector2i(1, 0))
	model.set_player_max_hp(100)
	model.set_player_hp(100)
	model.set_energy(0)
	model.set_equipped("")
	system.spawn_units(model, def)
	if _room != null:
		var pack := get_model(BackpackModel) as BackpackModel
		var items: Array[Dictionary] = []
		if pack != null:
			items = pack.get_items()
		model.configure_raid(effective, items)
		send_event(RaidPreparedEvent.new())
		system.sync_death_chests(model, loot_model)
	system.compute_intents(model)
	_bring_loadout(model)
	send_event(BattleLogEvent.create("进入战斗：%d×%d，%d 个敌人" % [w, h, model.enemy_count()], "info"))


func _bring_loadout(model: BattleModel) -> void:
	var picked: Array[Dictionary] = send_query(LoadoutQuery.new())
	model.set_loadout(picked)
