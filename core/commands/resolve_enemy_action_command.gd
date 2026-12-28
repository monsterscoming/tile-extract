class_name ResolveEnemyActionCommand
extends GxCommand
## 意图：结算某个敌人的一次行动（按它的 intent）。
## window_move：敌方攻击时「交锋窗口」里玩家按的方向（ZERO = 没按）。
##   · 走到红区外 → 完美闪避（0 伤）
##   · 走完仍在/进入红区 → 弹反：反弹 100% 该次伤害给攻击者 + 攻击者硬直（跳过下次行动）
##   · 没按（或位移无效）→ 仍在红区就按原伤害吃下
##   · 玩家在敌方出手前已走出红区 → 打空

var _enemy_id: int
var _window_move: Vector2i


func _init(enemy_id: int, window_move: Vector2i = Vector2i.ZERO) -> void:
	_enemy_id = enemy_id
	_window_move = window_move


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
	var edef: Dictionary = BattleCatalog.enemy(String(enemy.get("type", "")))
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
	elif kind == "wait":
		pass
	model.mark_acted(_enemy_id)
	if model.player_hp <= 0:
		model.set_phase("lose")
		send_event(BattleLogEvent.create("你倒下了……", "lose"))
		return
	if model.enemy_count() == 0:
		model.set_phase("win")
		send_event(BattleLogEvent.create("胜利！所有敌人清空。", "win"))
		return
	if model.all_acted():
		model.clear_acted()
		system.compute_intents(model)
		model.set_phase("player")


func _resolve_attack(model: BattleModel, system: BattleSystem, enemy: Dictionary, enemy_name: String, intent: Dictionary) -> void:
	var cells: Array = intent.get("cells", [])
	var damage: int = int(intent.get("damage", 0))
	var move: Vector2i = _window_move
	if move != Vector2i.ZERO:
		if not system.is_dir4(move):
			move = Vector2i.ZERO
		else:
			var new_pos: Vector2i = model.player_pos + move
			if system.is_free_cell(model, new_pos):
				model.set_player_pos(new_pos)
			else:
				move = Vector2i.ZERO
	var landed: bool = cells.has(model.player_pos)
	if move != Vector2i.ZERO and landed:
		# 弹反：反 100% 伤害 + 硬直（跳过下次行动）
		var killed: bool = model.damage_enemy(_enemy_id, damage)
		if killed:
			send_event(BattleLogEvent.create("弹反 %s：反弹 %d 伤害，直接击杀！" % [enemy_name, damage], "parry"))
		else:
			model.set_enemy_staggered(_enemy_id, true)
			send_event(BattleLogEvent.create("弹反 %s：反弹 %d 伤害并使其硬直（跳过下次行动）。" % [enemy_name, damage], "parry"))
	elif move != Vector2i.ZERO:
		send_event(BattleLogEvent.create("完美闪避 %s 的攻击！" % enemy_name, "dodge"))
	elif landed:
		model.damage_player(damage)
		send_event(BattleLogEvent.create("被 %s 击中：-%d（HP %d/%d）" % [enemy_name, damage, model.player_hp, model.player_max_hp], "hit"))
	else:
		send_event(BattleLogEvent.create("%s 的攻击打空了。" % enemy_name, "miss"))
	model.set_enemy_counter(_enemy_id, int(enemy.get("period", 2)) - 1)
