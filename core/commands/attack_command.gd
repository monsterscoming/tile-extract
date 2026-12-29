class_name AttackCommand
extends GxCommand
## 意图：用当前装备的武器攻击（算 1 回合，扣 ⚡耗能，按朝向与形态命中）。
## dir：可选攻击方向（四方向之一）——传了就先把朝向转到该方向再出手（"朝敌人方向移动 = 自动攻击"用）；
## 不传（ZERO）则沿用当前朝向。
## 没装备 / 能量不足 / 不在玩家阶段 → 无效且不消耗回合（传了合法方向时朝向仍会转过去，给出"在朝那边出手"的反馈）。
## 完美闪避奖励：若 model.dodge_bonus_ready 为真，本次攻击伤害 +50%（向上取整）并清掉标记；
## 攻击一旦成立（哪怕挥空）就消耗这次增伤。

var _dir: Vector2i


func _init(dir: Vector2i = Vector2i.ZERO) -> void:
	_dir = dir


func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var system := get_system(BattleSystem) as BattleSystem
	if model == null or system == null:
		return
	if model.phase != "player":
		return
	if system.is_dir4(_dir):
		model.set_facing(_dir)
	if model.equipped_color == "":
		send_event(BattleLogEvent.create("没有装备武器：先走到能凑四消的位置（经你连起 3 个同色块，连你是 4 个）。", "info"))
		return
	var weapon: Dictionary = BattleCatalog.weapon(model.equipped_color)
	if weapon.is_empty():
		return
	var cost: int = int(weapon.get("cost", 0))
	if model.energy < cost:
		send_event(BattleLogEvent.create("能量不足：%s 需要 %d 点能量（现在 %d）。" % [String(weapon.get("name", "")), cost, model.energy], "info"))
		return
	model.set_energy(model.energy - cost)
	var cells: Array[Vector2i] = system.weapon_cells(model, model.equipped_color, model.player_pos, model.facing)
	var damage: int = model.weapon_damage()
	if model.consume_dodge_bonus():
		damage = int(ceil(float(damage) * 1.5))
		send_event(BattleLogEvent.create("闪避增伤：本次攻击 +50%%（%d 伤害）。" % damage, "info"))
	var hit_any: bool = false
	var targets: Array[Dictionary] = []
	for c: Vector2i in cells:
		var enemy: Dictionary = model.enemy_at(c)
		if not enemy.is_empty():
			hit_any = true
			var eid: int = int(enemy.get("id", -1))
			var def: Dictionary = BattleCatalog.unit_def(String(enemy.get("type", "")))
			var killed: bool = model.damage_enemy(eid, damage)
			targets.append({"enemy_id": eid, "cell": c, "damage": damage, "killed": killed})
			if killed:
				send_event(BattleLogEvent.create("击杀 %s！" % String(def.get("name", "敌人")), "kill"))
			elif not system.check_neutral_flee(model, eid):
				send_event(BattleLogEvent.create("命中 %s：-%d（剩 %d）" % [String(def.get("name", "敌人")), damage, int(model.enemy_by_id(eid).get("hp", 0))], "hit"))
			else:
				send_event(BattleLogEvent.create("%s 逃走了。" % String(def.get("name", "敌人")), "info"))
				targets[targets.size() - 1]["fled"] = true
			continue
		# 中立者（和平状态）：打到它就激怒它 + pack_radius 内同类一起转敌对（群体仇恨）
		var neutral: Dictionary = model.neutral_at(c)
		if neutral.is_empty():
			continue
		hit_any = true
		var nid: int = int(neutral.get("id", -1))
		var ndef: Dictionary = NeutralCatalog.neutral(String(neutral.get("type", "")))
		var nname: String = String(ndef.get("name", "中立者"))
		var nkilled: bool = model.damage_neutral(nid, damage)
		var fx_id: int = nid
		if nkilled:
			var pack_killed: Array[Dictionary] = system.provoke_pack(model, c, int(ndef.get("pack_radius", 0)))
			send_event(BattleLogEvent.create("击杀 %s！" % nname, "kill"))
			if not pack_killed.is_empty():
				send_event(BattleLogEvent.create("附近 %d 个%s 的同类被激怒！" % [pack_killed.size(), nname], "provoke"))
		else:
			var provoked: Array[Dictionary] = system.provoke_neutral(model, nid)
			var converted: Dictionary = model.enemy_by_origin(nid)
			if not converted.is_empty():
				fx_id = int(converted.get("id", nid))
			send_event(BattleLogEvent.create("命中 %s：-%d —— 它被激怒了！（同类 %d 个加入）" % [nname, damage, maxi(0, provoked.size() - 1)], "hit"))
			if provoked.size() > 1:
				send_event(BattleLogEvent.create("%s 的同类围了上来：共 %d 个。" % [nname, provoked.size()], "provoke"))
		targets.append({"enemy_id": fx_id, "cell": c, "damage": damage, "killed": nkilled, "neutral": not nkilled})
	if not hit_any:
		send_event(BattleLogEvent.create("%s 挥空（攻击范围内没有敌人）。" % String(weapon.get("name", "")), "miss"))
	# 攻击会惊动附近休眠的敌人：被打到的敌人必定警觉（damage_enemy），触发范围内没被打到的也会发现玩家；
	# 立刻算好它们的本轮意图，紧接着的敌方阶段就会行动。
	_emit_alert_logs(system.update_alerts(model))
	# 攻击结算事件：表现层用它播突进/刀光/命中爆点与伤害弹窗（挥空也会发，让玩家知道已经出手了）
	var event := AttackResolvedEvent.new()
	event.attacker_pos = model.player_pos
	event.facing = model.facing
	event.weapon_color = model.equipped_color
	event.label = String(weapon.get("name", ""))
	event.hit_cells = cells
	event.targets = targets
	event.whiff = not hit_any
	send_event(event)
	# 击杀的敌人原地变成死亡宝箱：同步注册成 LootModel 容器（可搜索/拾取）
	var loot_model := get_model(LootModel) as LootModel
	system.sync_death_chests(model, loot_model)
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
