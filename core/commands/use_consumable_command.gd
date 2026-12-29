class_name UseConsumableCommand
extends GxCommand
## 意图：用战斗补给栏（BattleModel.loadout）里第 slot 个消耗品，算 1 回合。
## 没有这个槽位 / 效果未知（不在 EFFECTS 表里）/ 不在玩家回合 → 无效且不消耗回合、不扣物品。
## 用掉即消耗：同时从 loadout 和背包里移除，不会物归原处。
## 战斗与搜刮打通：补给是 SetupBattleCommand 进本局时从背包挑出来的（见那边的注释）。

## def_id -> 效果。heal：回复生命；energy：回复能量；aoe_damage：对场上所有敌人造成伤害。
# >>> NOTION TUNING:CONSUMABLES >>>
const EFFECTS := {
	"ration": {"heal": 30},
	"tape": {"heal": 15},
	"ap_mag": {"energy": 4},
	"molotov": {"aoe_damage": 20},
}
# <<< NOTION TUNING:CONSUMABLES <<<

var _slot: int


func _init(slot: int) -> void:
	_slot = slot


func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var backpack := get_model(BackpackModel) as BackpackModel
	var system := get_system(BattleSystem) as BattleSystem
	if model == null or backpack == null or system == null:
		return
	if model.phase != "player":
		return
	var item: Dictionary = model.loadout_item(_slot)
	if item.is_empty():
		return
	var def_id: String = String(item.get("def_id", ""))
	var actual := backpack.item_by_uid(int(item.get("uid", -1)))
	if actual.get("def_id", "") != def_id:
		return
	var effect: Dictionary = EFFECTS.get(def_id, {})
	if effect.is_empty():
		return
	if model.reveal_radius > 0 and effect.has("aoe_damage"):
		var nearby := false
		for enemy: Dictionary in model.get_enemies():
			var cell: Vector2i = enemy["pos"]
			if cell.distance_squared_to(model.player_pos) <= 25:
				nearby = true
				break
		if not nearby:
			send_event(BattleLogEvent.create("五格内没有敌人。", "info"))
			return
	var def: Dictionary = LootCatalog.item_def(def_id)
	var item_name: String = String(def.get("name", def_id))
	_apply_effect(model, system, effect, item_name)
	# 用补给也算一次行动：范围伤害打到的敌人必定警觉（damage_enemy），触发范围内没被打到的也会发现玩家
	_emit_alert_logs(system.update_alerts(model))
	model.remove_loadout_slot(_slot)
	backpack.remove_by_uid(int(item.get("uid", 0)))
	if model.in_raid():
		send_command(AdvanceRaidCommand.new())
		return
	model.set_turn(model.turn + 1)
	model.tick_statuses()
	model.begin_enemy_phase()
	if model.enemy_count() == 0:
		model.set_phase("win")
		send_event(BattleLogEvent.create("胜利！所有敌人清空。", "win"))
		_grant_reward(model, system)


func _apply_effect(model: BattleModel, system: BattleSystem, effect: Dictionary, item_name: String) -> void:
	if effect.has("heal"):
		var amount: int = int(effect["heal"])
		model.set_player_hp(model.player_hp + amount)
		send_event(BattleLogEvent.create("使用【%s】：回复 %d 点生命（HP %d/%d）。" % [item_name, amount, model.player_hp, model.player_max_hp], "item"))
	elif effect.has("energy"):
		var amount: int = int(effect["energy"])
		model.set_energy(model.energy + amount)
		send_event(BattleLogEvent.create("使用【%s】：能量 +%d（现在 %d）。" % [item_name, amount, model.energy], "item"))
	elif effect.has("aoe_damage"):
		var dmg: int = int(effect["aoe_damage"])
		var enemies: Array[Dictionary] = model.get_enemies()
		if enemies.is_empty():
			send_event(BattleLogEvent.create("使用【%s】，但场上没有敌人。" % item_name, "info"))
			return
		var targets: Array[Dictionary] = []
		var hit_cells: Array[Vector2i] = []
		for enemy: Dictionary in enemies:
			var eid: int = int(enemy.get("id", -1))
			var epos: Vector2i = enemy.get("pos", Vector2i.ZERO)
			if model.reveal_radius > 0 and epos.distance_squared_to(model.player_pos) > 25:
				continue
			var edef: Dictionary = BattleCatalog.enemy(String(enemy.get("type", "")))
			var killed: bool = model.damage_enemy(eid, dmg)
			targets.append({"enemy_id": eid, "cell": epos, "damage": dmg, "killed": killed})
			hit_cells.append(epos)
			if killed:
				send_event(BattleLogEvent.create("【%s】炸到 %s：击杀！" % [item_name, String(edef.get("name", "敌人"))], "kill"))
			else:
				send_event(BattleLogEvent.create("【%s】炸到 %s：-%d" % [item_name, String(edef.get("name", "敌人")), dmg], "hit"))
		# 范围道具同样发攻击结算事件：表现层播火光爆炸与伤害弹窗
		var event := AttackResolvedEvent.new()
		event.attacker_pos = model.player_pos
		event.facing = model.facing
		event.weapon_color = ""
		event.label = item_name
		event.hit_cells = hit_cells
		event.targets = targets
		event.whiff = false
		send_event(event)
		var loot_model := get_model(LootModel) as LootModel
		system.sync_death_chests(model, loot_model)


func _emit_alert_logs(woken: Array[Dictionary]) -> void:
	for entry: Dictionary in woken:
		var def: Dictionary = BattleCatalog.enemy(String(entry.get("type", "")))
		send_event(BattleLogEvent.create("%s 发现了你！" % String(def.get("name", "敌人")), "alert"))


func _grant_reward(model: BattleModel, system: BattleSystem) -> void:
	var backpack := get_model(BackpackModel) as BackpackModel
	var loot_model := get_model(LootModel) as LootModel
	var inventory := get_system(InventorySystem) as InventorySystem
	var reward_id: String = system.grant_victory_reward(model, backpack, loot_model, inventory)
	if reward_id != "":
		send_event(BattleLogEvent.create("战斗奖励：获得【%s】。" % String(LootCatalog.item_def(reward_id).get("name", reward_id)), "reward"))
