class_name ResolveEnemyActionCommand
extends GxCommand
## 意图：结算某个敌人的一次行动（按它的 intent）。
## window_move：敌攻击时「借步窗口」里玩家按的方向（ZERO = 没按）。
## 借步 = 一次真实走位（墙/敌人/边界挡得住），每敌方阶段只有 1 次额度：
##   · 红区内 → 走出红区：完美闪避（0 伤）+ 下次攻击 +50%
##   · 红区内 → 仍在红区（横移/没走动）：吃原伤害
##   · 红区外 → 踏入红区：吃原伤害（走位踏入不再算弹反）
##   · 红区外 → 没踏进红区：打空（0 伤）
## 窗口里按了方向键就算用掉本阶段额度（走没走成都算），防止无脑连按。
## parry：窗口里按空格请求弹反（不占借步额度，只受能量限制）——
##   必须「此刻站在红区内 + 能量 >= BattleModel.PARRY_COST」才成立：扣 1 能量 → 反弹 100% 伤害 + 攻击者硬直
##   （反死原地变死亡宝箱）；不成立则不扣能量、按原判定结算（在区内吃伤害 / 区外打空）。

var _enemy_id: int
var _window_move: Vector2i
var _parry: bool


func _init(enemy_id: int, window_move: Vector2i = Vector2i.ZERO, parry: bool = false) -> void:
	_enemy_id = enemy_id
	_window_move = window_move
	_parry = parry


func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var system := get_system(BattleSystem) as BattleSystem
	if model == null or system == null:
		return
	if model.phase != "enemy":
		return
	var enemy: Dictionary = model.enemy_by_id(_enemy_id)
	if enemy.is_empty():
		return
	var intent: Dictionary = enemy.get("intent", {})
	var kind: String = String(intent.get("kind", "wait"))
	var edef: Dictionary = BattleCatalog.unit_def(String(enemy.get("type", "")))
	var enemy_name: String = String(edef.get("name", "敌人"))
	if kind == "move":
		var dir: Vector2i = intent.get("dir", Vector2i.ZERO)
		if dir != Vector2i.ZERO:
			var target: Vector2i = enemy.get("pos", Vector2i.ZERO) + dir
			if system.is_free_for_enemy(model, target, _enemy_id):
				model.set_enemy_pos(_enemy_id, target)
		model.set_enemy_counter(_enemy_id, maxi(0, int(enemy.get("counter", 0)) - 1))
	elif kind == "attack":
		_resolve_attack(model, system, enemy, enemy_name, intent)
	elif kind == "wait" or kind == "dormant":
		# 硬直待机 / 还没发现玩家的休眠敌人 / 烟雾弹休眠（v1.3）：什么都不做；烟雾的 sleep 回合在这里递减
		if int(enemy.get("sleep", 0)) > 0:
			model.set_enemy_field(_enemy_id, "sleep", int(enemy.get("sleep", 0)) - 1)
	model.mark_acted(_enemy_id)
	if model.in_raid():
		if model.player_hp <= 0:
			send_command(FinishRaidCommand.new())
		elif model.all_acted():
			model.clear_acted()
			_emit_calmed(system.tick_neutral_tempers(model))
			system.compute_intents(model)
			model.set_phase("player")
			send_command(FinishRaidCommand.new())
		return
	if model.player_hp <= 0:
		model.set_phase("lose")
		send_event(BattleLogEvent.create("你倒下了……", "lose"))
		return
	if model.enemy_count() == 0:
		model.set_phase("win")
		send_event(BattleLogEvent.create("胜利！所有敌人清空。", "win"))
		_grant_reward(model, system)
		return
	if model.all_acted():
		model.clear_acted()
		_emit_calmed(system.tick_neutral_tempers(model))
		system.compute_intents(model)
		model.set_phase("player")


func _grant_reward(model: BattleModel, system: BattleSystem) -> void:
	var backpack := get_model(BackpackModel) as BackpackModel
	var loot_model := get_model(LootModel) as LootModel
	var inventory := get_system(InventorySystem) as InventorySystem
	var reward_id: String = system.grant_victory_reward(model, backpack, loot_model, inventory)
	if reward_id != "":
		send_event(BattleLogEvent.create("战斗奖励：获得【%s】。" % String(LootCatalog.item_def(reward_id).get("name", reward_id)), "reward"))


## 被激怒的中立者冷静回和平：逐个提示（盘面上 token 由红变回黄，玩家知道它不再追了）。
func _emit_calmed(calmed: Array[Dictionary]) -> void:
	for entry: Dictionary in calmed:
		var def: Dictionary = NeutralCatalog.neutral(String(entry.get("type", "")))
		send_event(BattleLogEvent.create("%s 冷静下来了（回到和平状态）。" % String(def.get("name", "中立者")), "calm"))


func _resolve_attack(model: BattleModel, system: BattleSystem, enemy: Dictionary, enemy_name: String, intent: Dictionary) -> void:
	var cells_raw: Variant = intent.get("cells", null)
	var cells: Array = cells_raw if cells_raw is Array else []
	var damage: int = int(intent.get("damage", 0))
	var enemy_pos: Vector2i = enemy.get("pos", Vector2i.ZERO)
	var start_pos: Vector2i = model.player_pos
	var step: Vector2i = Vector2i.ZERO
	var parry_ok: bool = _parry and system.can_parry(cells, start_pos, model.energy)
	if parry_ok:
		model.set_energy(model.energy - BattleModel.PARRY_COST)
	elif _window_move != Vector2i.ZERO and model.borrow_available:
		model.consume_borrow()
		if system.is_dir4(_window_move):
			step = _window_move
			var new_pos: Vector2i = start_pos + step
			if system.is_free_cell(model, new_pos):
				var picked: String = model.pickup_at(new_pos)
				var stepped_swamp: bool = model.is_swamp(new_pos)
				model.set_player_pos(new_pos)
				# 借步也是玩家"往这个方向移动"：朝向跟着转过去（箭头/下次攻击方向都看 facing）
				model.set_facing(step)
				# 借步踩到延时罐：同样由 set_player_pos 加行动时限，这里补一条拾取日志
				if picked != "" and not model.has_pickup_at(new_pos):
					send_event(BattleLogEvent.create("借步" + PickupCatalog.pickup_text(picked), "pickup"))
				# 借步踩进沼泽：同样挂「滞重」（借步本身不耗回合，水域的涉水税不适用于借步）
				if stepped_swamp:
					send_event(BattleLogEvent.create("借步踏入沼泽：滞重 +%d 回合。" % BattleModel.PENALTY_STATUS_TURNS, "swamp"))
	if model.player_hp <= 0:
		return
	var end_pos: Vector2i = model.player_pos
	var outcome: String = "parry" if parry_ok else system.evaluate_window(cells, start_pos, end_pos)
	if model.has_gear and model.kit.z == 2 and outcome in ["dodge", "parry"]:
		model.set_player_hp(model.player_hp + 8)
	match outcome:
		"parry":
			var killed: bool = model.damage_enemy(_enemy_id, damage)
			if killed:
				send_event(BattleLogEvent.create("弹反 %s：反弹 %d 伤害，直接击杀！" % [enemy_name, damage], "parry"))
			elif system.check_neutral_flee(model, _enemy_id):
				send_event(BattleLogEvent.create("弹反 %s：反弹 %d 伤害，%s 逃走了。" % [enemy_name, damage, enemy_name], "parry"))
			else:
				model.set_enemy_staggered(_enemy_id, true)
				send_event(BattleLogEvent.create("弹反 %s：反弹 %d 伤害并使其硬直（跳过下次行动）。" % [enemy_name, damage], "parry"))
			# 弹反也算一次攻击：表现层播主角反击的突进/爆点与伤害弹窗；被弹死的敌人原地变死亡宝箱
			var event := AttackResolvedEvent.new()
			event.attacker_pos = model.player_pos
			event.facing = _facing_toward(model.player_pos, enemy_pos)
			event.weapon_color = model.equipped_color
			event.label = "弹反"
			var hit_cells: Array[Vector2i] = [enemy_pos]
			var targets: Array[Dictionary] = [{"enemy_id": _enemy_id, "cell": enemy_pos, "damage": damage, "killed": killed}]
			event.hit_cells = hit_cells
			event.targets = targets
			event.whiff = false
			send_event(event)
			var loot_model := get_model(LootModel) as LootModel
			system.sync_death_chests(model, loot_model)
		"dodge":
			model.set_dodge_bonus(true)
			send_event(BattleLogEvent.create("完美闪避 %s 的攻击！（下次攻击 +50%% 伤害）" % enemy_name, "dodge"))
		"hit":
			model.damage_player(damage)
			send_event(BattleLogEvent.create("被 %s 击中：-%d（HP %d/%d）" % [enemy_name, damage, model.player_hp, model.player_max_hp], "hit"))
		_:
			send_event(BattleLogEvent.create("%s 的攻击打空了。" % enemy_name, "miss"))
	model.set_enemy_counter(_enemy_id, int(enemy.get("period", 2)) - 1)


func _facing_toward(from: Vector2i, to: Vector2i) -> Vector2i:
	var delta: Vector2i = to - from
	if absi(delta.x) >= absi(delta.y):
		if delta.x != 0:
			return Vector2i(signi(delta.x), 0)
		if delta.y != 0:
			return Vector2i(0, signi(delta.y))
	else:
		if delta.y != 0:
			return Vector2i(0, signi(delta.y))
		if delta.x != 0:
			return Vector2i(signi(delta.x), 0)
	return Vector2i(1, 0)
