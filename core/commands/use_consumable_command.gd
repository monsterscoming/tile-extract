class_name UseConsumableCommand
extends GxCommand
## 意图：用战斗补给栏（BattleModel.loadout）里第 slot 个消耗品，算 1 回合。
## 没有这个槽位 / 效果未知（不在 EFFECTS 表里）/ 不在玩家回合 → 无效且不消耗回合、不扣物品。
## 用掉即消耗：同时从 loadout 和背包里移除，不会物归原处。
## 战斗与搜刮打通：补给是 SetupBattleCommand 进本局时从背包挑出来的（见那边的注释）。
## v1.3：
##   · 立即型（heal / energy / aoe_damage / smoke）直接生效；
##   · 选格型（element：冷凝罐 / 燃素罐）必须传 target（远程指定格）；没传 / 不合法 → 无效且不扣物品不耗回合，
##     合法时按 TerrainCatalog.transform 改写地形（地形计时在 AdvanceRaidCommand → BattleSystem.tick_terrain）。

## def_id -> 效果。heal：回复生命；energy：回复能量；aoe_damage：对场上所有敌人造成伤害；
## smoke：以玩家为中心 3×3（切比雪夫半径 SMOKE_RADIUS）内敌人休眠 N 回合；element：选格型元素道具（值 = 道具 id）。
# >>> NOTION TUNING:CONSUMABLES >>>
const EFFECTS := {
	"ration": {"heal": 30},
	"tape": {"heal": 15},
	"ap_mag": {"energy": 4},
	"molotov": {"aoe_damage": 20},
	"medkit": {"heal": 50},
	"smoke_pod": {"smoke": 2},
	"cryo_vial": {"element": "cryo_vial"},
	"ignite_vial": {"element": "ignite_vial"},
}
# <<< NOTION TUNING:CONSUMABLES <<<
## 烟雾弹作用半径（切比雪夫距离：3×3）。
const SMOKE_RADIUS := 1

var _slot: int
var _target: Vector2i


func _init(slot: int, target: Vector2i = Vector2i(-1, -1)) -> void:
	_slot = slot
	_target = target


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
	if not _apply_effect(model, system, effect, item_name):
		return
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


## 施加效果；返回 false 表示这一发无效（不扣物品、不耗回合、不进敌方阶段）。
func _apply_effect(model: BattleModel, system: BattleSystem, effect: Dictionary, item_name: String) -> bool:
	if effect.has("element"):
		return _apply_element(model, system, item_name, String(effect["element"]))
	if effect.has("smoke"):
		_apply_smoke(model, int(effect["smoke"]), item_name)
		return true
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
			return true
		var targets: Array[Dictionary] = []
		var hit_cells: Array[Vector2i] = []
		for enemy: Dictionary in enemies:
			var eid: int = int(enemy.get("id", -1))
			var epos: Vector2i = enemy.get("pos", Vector2i.ZERO)
			if model.reveal_radius > 0 and epos.distance_squared_to(model.player_pos) > 25:
				continue
			var edef: Dictionary = BattleCatalog.unit_def(String(enemy.get("type", "")))
			var killed: bool = model.damage_enemy(eid, dmg)
			var fled: bool = (not killed) and system.check_neutral_flee(model, eid)
			targets.append({"enemy_id": eid, "cell": epos, "damage": dmg, "killed": killed, "fled": fled})
			hit_cells.append(epos)
			if killed:
				send_event(BattleLogEvent.create("【%s】炸到 %s：击杀！" % [item_name, String(edef.get("name", "敌人"))], "kill"))
			elif fled:
				send_event(BattleLogEvent.create("【%s】炸到 %s：%s 逃走了。" % [item_name, String(edef.get("name", "敌人")), String(edef.get("name", "敌人"))], "hit"))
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
	return true


## 选格型元素道具（v1.3）：必须传入合法 target；不合法 → 不扣物品、不耗回合。
func _apply_element(model: BattleModel, system: BattleSystem, item_name: String, tool_id: String) -> bool:
	if not system.element_valid(model, tool_id, _target):
		send_event(BattleLogEvent.create("%s：不能选这里（射程 %d；只能作用在水 / 蒸汽 / 冰 / 火或普通格，墙与岩浆会挡住）。" % [item_name, system.element_range(model)], "info"))
		return false
	var result: Dictionary = system.apply_element(model, tool_id, _target)
	if not bool(result.get("ok", false)):
		return false
	var from_kind: String = String(result.get("from", ""))
	var to_kind: String = String(result.get("to", ""))
	var turns: int = int(result.get("turns", 0))
	var text: String = ""
	if to_kind == "":
		text = "使用【%s】：%s熄灭，变回空格。" % [item_name, TerrainCatalog.name_of(from_kind)]
	elif to_kind == "fire" and from_kind == "":
		text = "使用【%s】：点燃一格（%d 拍后熄灭，每拍对格上敌人 %d 伤）。" % [item_name, turns, TerrainCatalog.FIRE_DAMAGE]
	elif to_kind == "ice":
		text = "使用【%s】：水面冻成冰面（%d 拍后融回水）。" % [item_name, turns]
	elif to_kind == "steam":
		text = "使用【%s】：水烧成蒸汽（%d 拍后凝回水）。" % [item_name, turns]
	elif to_kind == "water":
		text = "使用【%s】：%s凝回水。" % [item_name, TerrainCatalog.name_of(from_kind)]
	else:
		text = "使用【%s】：%s → %s。" % [item_name, _terrain_label(from_kind), _terrain_label(to_kind)]
	send_event(BattleLogEvent.create(text, "element"))
	return true


func _terrain_label(kind: String) -> String:
	return "普通格" if kind == "" else TerrainCatalog.name_of(kind)


## 烟雾弹（v1.3）：以玩家为中心 3×3 内敌人休眠 N 回合（intent 立刻改 wait，本轮不行动；被打立刻醒）。
func _apply_smoke(model: BattleModel, turns: int, item_name: String) -> void:
	var count: int = 0
	for enemy: Dictionary in model.get_enemies():
		var epos: Vector2i = enemy.get("pos", Vector2i.ZERO)
		if maxi(absi(epos.x - model.player_pos.x), absi(epos.y - model.player_pos.y)) > SMOKE_RADIUS:
			continue
		var eid: int = int(enemy.get("id", -1))
		model.set_enemy_field(eid, "sleep", turns)
		model.set_enemy_intent(eid, {"kind": "wait"})
		count += 1
	if count > 0:
		send_event(BattleLogEvent.create("使用【%s】：%d 个敌人陷入烟雾休眠 %d 回合（被打会醒）。" % [item_name, count, turns], "item"))
	else:
		send_event(BattleLogEvent.create("使用【%s】，但 3×3 内没有敌人。" % item_name, "info"))


func _emit_alert_logs(woken: Array[Dictionary]) -> void:
	for entry: Dictionary in woken:
		var def: Dictionary = BattleCatalog.unit_def(String(entry.get("type", "")))
		send_event(BattleLogEvent.create("%s 发现了你！" % String(def.get("name", "敌人")), "alert"))


func _grant_reward(model: BattleModel, system: BattleSystem) -> void:
	var backpack := get_model(BackpackModel) as BackpackModel
	var loot_model := get_model(LootModel) as LootModel
	var inventory := get_system(InventorySystem) as InventorySystem
	var reward_id: String = system.grant_victory_reward(model, backpack, loot_model, inventory)
	if reward_id != "":
		send_event(BattleLogEvent.create("战斗奖励：获得【%s】。" % String(LootCatalog.item_def(reward_id).get("name", reward_id)), "reward"))
