class_name AttackCommand
extends GxCommand
## 意图：用当前装备的武器攻击（算 1 回合，扣 ⚡耗能，按朝向与形态命中）。
## 没装备 / 能量不足 / 不在玩家阶段 → 无效且不消耗回合。

func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var system := get_system(BattleSystem) as BattleSystem
	if model == null or system == null:
		return
	if model.phase != "player":
		return
	if model.equipped_color == "":
		send_event(BattleLogEvent.create("没有装备武器：先踩一组 ≥3 的同色充能格。", "info"))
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
	var damage: int = int(weapon.get("damage", 0))
	var hit_any: bool = false
	for c: Vector2i in cells:
		var enemy: Dictionary = model.enemy_at(c)
		if enemy.is_empty():
			continue
		hit_any = true
		var eid: int = int(enemy.get("id", -1))
		var def: Dictionary = BattleCatalog.enemy(String(enemy.get("type", "")))
		var killed: bool = model.damage_enemy(eid, damage)
		if killed:
			send_event(BattleLogEvent.create("击杀 %s！" % String(def.get("name", "敌人")), "kill"))
		else:
			send_event(BattleLogEvent.create("命中 %s：-%d（剩 %d）" % [String(def.get("name", "敌人")), damage, int(model.enemy_by_id(eid).get("hp", 0))], "hit"))
	if not hit_any:
		send_event(BattleLogEvent.create("%s 挥空（攻击范围内没有敌人）。" % String(weapon.get("name", "")), "miss"))
	model.set_turn(model.turn + 1)
	model.set_phase("enemy")
	model.clear_acted()
	if model.enemy_count() == 0:
		model.set_phase("win")
		send_event(BattleLogEvent.create("胜利！所有敌人清空。", "win"))
