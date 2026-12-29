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
	var def: Dictionary = _room.definition() if _room != null else BattleCatalog.level(_level_id)
	if def.is_empty():
		push_warning("SetupBattleCommand: unknown level '%s'" % _level_id)
		return
	var w: int = int(def.get("w", 0))
	var h: int = int(def.get("h", 0))
	model.begin_level(_room.title if _room != null else _level_id, w, h)
	# 上一局留下的死亡宝箱容器一并清掉（主场景常驻容器 id 0..4 不受影响）
	var loot_model := get_model(LootModel) as LootModel
	if loot_model != null:
		loot_model.remove_containers_from(BattleModel.CHEST_CONTAINER_BASE)
	var cells_raw: Variant = def.get("cells", null)
	if cells_raw is Array:
		var cells: Array = cells_raw
		# 传送门色块按行序两两配对：第 1、2 个门格一对（pair 0），第 3、4 个一对（pair 1）…
		var portal_seq: int = 0
		for y: int in range(mini(h, cells.size())):
			var row: String = String(cells[y])
			for x: int in range(mini(w, row.length())):
				var pos := Vector2i(x, y)
				var glyph: String = row.substr(x, 1)
				if BattleModel.GRAVITY_PULL.has(glyph):
					model.add_gravity_wall(pos, glyph)
					continue
				if glyph == "#":
					model.add_wall(pos)
					continue
				var color: String = BattleCatalog.tile_color_for(glyph)
				if color == "":
					continue
				if BattleCatalog.is_penalty_glyph(glyph):
					model.add_penalty_tile(pos, color)
				elif BattleCatalog.is_portal_glyph(glyph):
					model.add_portal_tile(pos, color, portal_seq / 2)
					portal_seq += 1
				else:
					model.set_charge(pos, color)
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
	var enemies_raw: Variant = def.get("enemies", null)
	if enemies_raw is Array:
		var enemies: Array = enemies_raw
		for e: Dictionary in enemies:
			var kind: String = String(e.get("type", "melee"))
			var edef: Dictionary = BattleCatalog.enemy(kind)
			if edef.is_empty():
				continue
			model.add_enemy(
				kind,
				Vector2i(int(e.get("x", 0)), int(e.get("y", 0))),
				int(edef.get("hp", 10)),
				int(edef.get("period", 2)),
			)
	if _room != null:
		var pack := get_model(BackpackModel) as BackpackModel
		var items: Array[Dictionary] = []
		if pack != null:
			items = pack.get_items()
		model.configure_raid(_room, items)
		send_event(RaidPreparedEvent.new())
		system.sync_death_chests(model, loot_model)
	system.compute_intents(model)
	_bring_loadout(model)
	send_event(BattleLogEvent.create("进入战斗：%d×%d 房间，%d 个敌人。方向键/WASD 移动（朝敌人方向走即攻击），1-4 用补给，E 搜索附近死亡宝箱。" % [w, h, model.enemy_count()], "info"))


func _bring_loadout(model: BattleModel) -> void:
	var picked: Array[Dictionary] = send_query(LoadoutQuery.new())
	model.set_loadout(picked)
