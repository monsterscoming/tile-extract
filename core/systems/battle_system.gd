class_name BattleSystem
extends GxSystem
## 战斗规则：连通组 / 可消高亮、可行走判定、武器与敌人攻击范围、敌人意图、消除后重刷保底。


func _sign(value: int) -> int:
	if value > 0:
		return 1
	if value < 0:
		return -1
	return 0


func is_dir4(dir: Vector2i) -> bool:
	return BattleModel.DIRS4.has(dir)


## 玩家能不能踏进这格：在界内、不是墙、没有敌人。
func is_free_cell(model: BattleModel, pos: Vector2i) -> bool:
	if model == null or not model.in_bounds(pos):
		return false
	if model.is_wall(pos):
		return false
	return model.enemy_at(pos).is_empty()


## 敌人能不能踏进这格：在界内、不是墙、不是玩家所在格、没有别的敌人。
func is_free_for_enemy(model: BattleModel, pos: Vector2i, enemy_id: int) -> bool:
	if model == null or not model.in_bounds(pos):
		return false
	if model.is_wall(pos):
		return false
	if pos == model.player_pos:
		return false
	return model.enemy_at(pos, enemy_id).is_empty()


## 同色充能格的 4 邻接连通组（起点的颜色决定组色；地板/墙返回空）。
func connected_group(model: BattleModel, start: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var color: String = model.tile_color(start)
	if color == "":
		return out
	var seen: Dictionary = {start: true}
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var cur: Vector2i = stack.pop_back()
		out.append(cur)
		for d: Vector2i in BattleModel.DIRS4:
			var nxt: Vector2i = cur + d
			if seen.has(nxt):
				continue
			if model.tile_color(nxt) == color:
				seen[nxt] = true
				stack.append(nxt)
	return out


## 盘面上所有「大小 ≥ min_size 的连通组」里的格子（用于高亮可消组）。
func find_group_cells(model: BattleModel, min_size: int = 3) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if model == null:
		return out
	var seen: Dictionary = {}
	for y: int in range(model.height):
		for x: int in range(model.width):
			var pos := Vector2i(x, y)
			if seen.has(pos) or model.tile_color(pos) == "":
				continue
			var group: Array[Vector2i] = connected_group(model, pos)
			for cell: Vector2i in group:
				seen[cell] = true
			if group.size() >= min_size:
				for cell: Vector2i in group:
					out.append(cell)
	return out


## 武器的命中格：以 origin + facing 算，按 pattern 取格（越界/墙会被挡掉）。
func weapon_cells(model: BattleModel, color: String, origin: Vector2i, facing: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var weapon: Dictionary = BattleCatalog.weapon(color)
	if weapon.is_empty() or model == null:
		return out
	var f: Vector2i = facing
	if not is_dir4(f):
		f = Vector2i(1, 0)
	var perp := Vector2i(-f.y, f.x)
	var raw: Array[Vector2i] = []
	match String(weapon.get("pattern", "")):
		"fan":
			raw.append(origin + f)
			raw.append(origin + f + perp)
			raw.append(origin + f - perp)
		"front":
			raw.append(origin + f)
		"line3":
			for i: int in range(1, 4):
				var c: Vector2i = origin + f * i
				if not model.in_bounds(c) or model.is_wall(c):
					break
				raw.append(c)
	for c: Vector2i in raw:
		if model.in_bounds(c) and not model.is_wall(c):
			out.append(c)
	return out


## 敌人攻击红区：以敌人位置按 pattern 生成；line3 朝玩家所在方向打一条直线。
func enemy_attack_cells(model: BattleModel, enemy_pos: Vector2i, pattern: String, target_pos: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if model == null:
		return out
	if pattern == "cross":
		for c: Vector2i in [enemy_pos, enemy_pos + Vector2i(0, -1), enemy_pos + Vector2i(0, 1), enemy_pos + Vector2i(-1, 0), enemy_pos + Vector2i(1, 0)]:
			if model.in_bounds(c) and not model.is_wall(c):
				out.append(c)
		return out
	if pattern == "line3":
		var delta: Vector2i = target_pos - enemy_pos
		var dir := Vector2i(1, 0)
		if delta != Vector2i.ZERO:
			if absi(delta.x) >= absi(delta.y):
				dir = Vector2i(_sign(delta.x), 0)
			else:
				dir = Vector2i(0, _sign(delta.y))
		for i: int in range(1, 4):
			var c: Vector2i = enemy_pos + dir * i
			if not model.in_bounds(c) or model.is_wall(c):
				break
			out.append(c)
		return out
	return out


## 朝目标走一步的贪心方向（优先差距大的轴；两轴都堵返回零）。
func _step_towards(model: BattleModel, from: Vector2i, to: Vector2i) -> Vector2i:
	var delta: Vector2i = to - from
	if delta == Vector2i.ZERO:
		return Vector2i.ZERO
	var order: Array[Vector2i] = []
	if absi(delta.x) >= absi(delta.y):
		if delta.x != 0:
			order.append(Vector2i(_sign(delta.x), 0))
		if delta.y != 0:
			order.append(Vector2i(0, _sign(delta.y)))
	else:
		if delta.y != 0:
			order.append(Vector2i(0, _sign(delta.y)))
		if delta.x != 0:
			order.append(Vector2i(_sign(delta.x), 0))
	for d: Vector2i in order:
		if is_free_for_enemy(model, from + d, -1):
			return d
	return Vector2i.ZERO


## 给所有敌人算下一轮意图（在敌方阶段结束后 / 开局时调用）。
func compute_intents(model: BattleModel) -> void:
	if model == null:
		return
	for enemy: Dictionary in model.get_enemies():
		var eid: int = int(enemy.get("id", -1))
		if bool(enemy.get("staggered", false)):
			model.set_enemy_staggered(eid, false)
			model.set_enemy_intent(eid, {"kind": "wait"})
			continue
		var def: Dictionary = BattleCatalog.enemy(String(enemy.get("type", "")))
		if def.is_empty():
			model.set_enemy_intent(eid, {"kind": "wait"})
			continue
		var epos: Vector2i = enemy.get("pos", Vector2i.ZERO)
		if int(enemy.get("counter", 0)) <= 0:
			var cells: Array[Vector2i] = enemy_attack_cells(model, epos, String(def.get("pattern", "cross")), model.player_pos)
			model.set_enemy_intent(eid, {"kind": "attack", "cells": cells, "damage": int(def.get("damage", 0))})
		else:
			var dir: Vector2i = _step_towards(model, epos, model.player_pos)
			model.set_enemy_intent(eid, {"kind": "move", "dir": dir})


## 消除这组（已判定 ≥3）：原地随机重刷三色，并保底盘面上仍有 ≥1 个 ≥3 组。
func consume_and_refill(model: BattleModel, group: Array[Vector2i], _color: String) -> void:
	if model == null or group.size() < 3:
		return
	var colors: Array[String] = ["blue", "orange", "purple"]
	for attempt: int in range(30):
		for pos: Vector2i in group:
			model.set_charge(pos, colors[model.rng.randi_range(0, 2)])
		if not find_group_cells(model, 3).is_empty():
			return
	# 极小概率 30 次随机都无解：把这一组刷成同色（组本身连通，必然 ≥3 可消）
	var fixed: String = colors[model.rng.randi_range(0, 2)]
	for pos: Vector2i in group:
		model.set_charge(pos, fixed)
