class_name BattleSystem
extends GxSystem
## 战斗规则：四消（主角万能格）匹配与重刷（连击概率闸门 / 不连击时避开主角脚下的四消）、
## 可行走判定、武器与敌人攻击范围、敌人意图、借步窗口结果判定（闪避/弹反/命中/打空）、
## 死亡宝箱容器同步。

## 连击概率闸门：一次四消结算后，只有这个概率允许「开连击」（重刷时保底在主角脚下再凑一次四消）。
## 没通过（默认 75%）时重刷会尽量避开主角脚下的四消，连击到此为止，避免动不动就一路连消。
const CHAIN_CONTINUE_CHANCE := 0.25


func _sign(value: int) -> int:
	if value > 0:
		return 1
	if value < 0:
		return -1
	return 0


func is_dir4(dir: Vector2i) -> bool:
	return BattleModel.DIRS4.has(dir)


## 格子是否算「障碍」：墙，或敌人留下的死亡宝箱（宝箱当障碍物：挡路、挡直线攻击、不参与四消连通）。
func is_blocked_cell(model: BattleModel, pos: Vector2i) -> bool:
	if model == null:
		return true
	return model.is_wall(pos) or model.has_chest_at(pos)


## 玩家能不能踏进这格：在界内、不是墙、不是死亡宝箱、没有敌人。
func is_free_cell(model: BattleModel, pos: Vector2i) -> bool:
	if model == null or not model.in_bounds(pos):
		return false
	if model.is_wall(pos) or model.has_chest_at(pos):
		return false
	return model.enemy_at(pos).is_empty()


## 敌人能不能踏进这格：在界内、不是墙、不是死亡宝箱、不是玩家所在格、没有别的敌人。
func is_free_for_enemy(model: BattleModel, pos: Vector2i, enemy_id: int) -> bool:
	if model == null or not model.in_bounds(pos):
		return false
	if model.is_wall(pos) or model.has_chest_at(pos):
		return false
	if pos == model.player_pos or (model.in_raid() and pos == model.exit_cell):
		return false
	return model.enemy_at(pos, enemy_id).is_empty()


## 四消（主角是万能格）：以 pos 为枢纽，对每种颜色收集所有与主角相连的同色连通块。
## 同色块之间不必直接相邻 —— 只要分别挨着主角（左 2 橙 + 主角 + 右 1 橙 = 3 橙 + 1 主角），
## 就会经主角汇合成同一组。返回 {颜色: Array[Vector2i]}，只包含「同色块数 + 主角 >= 4」
## 即同色块 >= 3 的颜色。主角脚下格本身不参与颜色收集（它是万能枢纽）。
func find_player_matches(model: BattleModel, pos: Vector2i) -> Dictionary:
	var out: Dictionary = {}
	if model == null or not model.in_bounds(pos) or is_blocked_cell(model, pos):
		return out
	for color: String in BattleCatalog.COLOR_ORDER:
		var cells: Array[Vector2i] = []
		var visited: Dictionary = {pos: true}
		var stack: Array[Vector2i] = []
		for d: Vector2i in BattleModel.DIRS4:
			var start: Vector2i = pos + d
			if visited.has(start) or not model.in_bounds(start) or is_blocked_cell(model, start):
				continue
			if model.tile_color(start) == color:
				visited[start] = true
				stack.append(start)
		while not stack.is_empty():
			var cur: Vector2i = stack.pop_back()
			cells.append(cur)
			for d: Vector2i in BattleModel.DIRS4:
				var nxt: Vector2i = cur + d
				if visited.has(nxt) or not model.in_bounds(nxt) or is_blocked_cell(model, nxt):
					continue
				if model.tile_color(nxt) == color:
					visited[nxt] = true
					stack.append(nxt)
		if cells.size() >= 3:
			out[color] = cells
	return out


## 盘面上是否还存在至少一个可四消的位置（任何非墙、非宝箱格站上去都能凑出四消）。
func has_any_match_potential(model: BattleModel) -> bool:
	if model == null:
		return false
	for y: int in range(model.height):
		for x: int in range(model.width):
			var pos := Vector2i(x, y)
			if is_blocked_cell(model, pos):
				continue
			if not find_player_matches(model, pos).is_empty():
				return true
	return false


## 一步四消结算：matches 里所有颜色的色块 + 主角脚下格一起清掉、随机重刷成三色。
## keep_chain = true：这一步之后允许连击 → 重刷保底在主角脚下再凑出一次四消；
## keep_chain = false（默认）：不连击 → 重刷尽量避开主角脚下的四消，同时保底盘面仍有可四消点。
## 主角格也参与重刷：主角仍是万能格，底牌颜色只是换新。
## 返回 {cleared: 被清掉的色块数（不含主角格，用于加能量）, main_color: 消除最多的颜色
## （并列按 COLOR_ORDER：蓝 > 橙 > 紫）, color_counts: {颜色: 格数}, cleared_cells: 所有被清格子}。
func clear_and_refill_matches(model: BattleModel, matches: Dictionary, player_pos: Vector2i, keep_chain: bool = false) -> Dictionary:
	var cleared: Dictionary = {player_pos: true}
	var color_counts: Dictionary = {}
	var main_color: String = ""
	var best: int = -1
	for color: String in BattleCatalog.COLOR_ORDER:
		if not matches.has(color):
			continue
		var raw: Variant = matches[color]
		if not (raw is Array):
			continue
		var cells: Array = raw
		color_counts[color] = cells.size()
		if cells.size() > best:
			best = cells.size()
			main_color = color
		for c: Variant in cells:
			cleared[c] = true
	var cleared_tiles: int = maxi(0, cleared.size() - 1)
	_reroll_cells(model, cleared, player_pos, keep_chain)
	var cleared_cells: Array[Vector2i] = []
	for key: Variant in cleared.keys():
		if key is Vector2i:
			cleared_cells.append(key as Vector2i)
	return {
		"cleared": cleared_tiles,
		"main_color": main_color,
		"color_counts": color_counts,
		"cleared_cells": cleared_cells,
	}


## 把给定格子随机重刷为三色（最多试 40 次）：
##   keep_chain = true  → 保底在 player_pos 脚下凑出下一次四消（连击继续），凑不出就强制涂 3 个同色邻格；
##   keep_chain = false → 尽量不让 player_pos 脚下立刻再四消（不再无脑连消），同时保底盘面仍有可四消点。
func _reroll_cells(model: BattleModel, cells: Dictionary, player_pos: Vector2i = Vector2i(-1, -1), keep_chain: bool = false) -> void:
	if model == null:
		return
	var positions: Array[Vector2i] = []
	for key: Variant in cells.keys():
		if key is Vector2i:
			positions.append(key as Vector2i)
	if positions.is_empty():
		return
	var has_pos: bool = model.in_bounds(player_pos)
	for _attempt: int in range(12 if model.reveal_radius > 0 else 40):
		for pos: Vector2i in positions:
			model.set_charge(pos, BattleCatalog.COLOR_ORDER[model.rng.randi_range(0, 2)])
		if has_pos:
			var matched_here: bool = not find_player_matches(model, player_pos).is_empty()
			if keep_chain != matched_here:
				continue
		if keep_chain or (model.reveal_radius > 0 and _nearby_charge(model, player_pos)) or has_any_match_potential(model):
			return
	if keep_chain and has_pos:
		_force_match_at(model, player_pos)
		return
	# 大图只修补附近，不让远处未探索的色块因保底而被反复改写。
	if model.reveal_radius > 0 and has_pos:
		_repair_avoid_match(model, player_pos, [])
		if not _nearby_charge(model, player_pos):
			for d: Vector2i in BattleModel.DIRS4:
				var center := player_pos + d * 2
				if model.in_bounds(center) and not is_blocked_cell(model, center) and _pick_paint_neighbors(model, center).size() == 3:
					_force_match_at(model, center)
					break
		return
	# 避开连击失败（极小概率）：保底盘面有解，并尽量不让主角脚下立刻再四消
	_force_match_potential(model, player_pos if has_pos else Vector2i(-1, -1))


func _nearby_charge(model: BattleModel, here: Vector2i) -> bool:
	for d: Vector2i in BattleModel.DIRS4:
		if not find_player_matches(model, here + d).is_empty():
			return true
	return false


## 保底在 center 脚下凑出一次四消：把 center 的 3 个非墙/非宝箱邻格涂成同色（center 是万能格）。
func _force_match_at(model: BattleModel, center: Vector2i) -> void:
	if model == null or not model.in_bounds(center):
		return
	var color: String = BattleCatalog.COLOR_ORDER[model.rng.randi_range(0, 2)]
	var painted: int = 0
	for d: Vector2i in BattleModel.DIRS4:
		if painted >= 3:
			break
		var n: Vector2i = center + d
		if model.in_bounds(n) and not is_blocked_cell(model, n):
			model.set_charge(n, color)
			painted += 1


## 兜底：随机重刷没造出可四消点（几乎不可能）时，手动给某个格子的 3 个邻格涂成同色。
## avoid_pos 有效时（不连击分支）：优先选涂完不会让 avoid_pos 立刻再四消的格子/颜色，
## 避不开才退化成普通保底（优先保证盘面有解）。
func _force_match_potential(model: BattleModel, avoid_pos: Vector2i = Vector2i(-1, -1)) -> void:
	if model == null:
		return
	var candidates: Array[Vector2i] = []
	for y: int in range(model.height):
		for x: int in range(model.width):
			var pos := Vector2i(x, y)
			if is_blocked_cell(model, pos):
				continue
			var free_n: int = 0
			for d: Vector2i in BattleModel.DIRS4:
				var n: Vector2i = pos + d
				if model.in_bounds(n) and not is_blocked_cell(model, n):
					free_n += 1
			if free_n >= 3:
				candidates.append(pos)
	if candidates.is_empty():
		return
	var avoid_valid: bool = model.in_bounds(avoid_pos)
	_shuffle_positions(candidates, model.rng)
	# 1) 先找"涂完不会让 avoid_pos 再四消"的候选格 + 颜色（必要时修补 avoid_pos 的邻格）
	for center: Vector2i in candidates:
		if avoid_valid and center == avoid_pos:
			continue
		var neigh: Array[Vector2i] = _pick_paint_neighbors(model, center)
		if neigh.size() < 3:
			continue
		for _color_i: int in range(3):
			var color: String = BattleCatalog.COLOR_ORDER[model.rng.randi_range(0, 2)]
			for n: Vector2i in neigh:
				model.set_charge(n, color)
			if not avoid_valid:
				return
			if find_player_matches(model, avoid_pos).is_empty():
				return
			if _repair_avoid_match(model, avoid_pos, neigh):
				return
	# 2) 全避不开：普通保底（随便挑一个，优先不选 avoid_pos），之后仍尽量修一次
	for center: Vector2i in candidates:
		if avoid_valid and center == avoid_pos and candidates.size() > 1:
			continue
		var neigh2: Array[Vector2i] = _pick_paint_neighbors(model, center)
		if neigh2.size() < 3:
			continue
		var color2: String = BattleCatalog.COLOR_ORDER[model.rng.randi_range(0, 2)]
		for n: Vector2i in neigh2:
			model.set_charge(n, color2)
		if not avoid_valid or find_player_matches(model, avoid_pos).is_empty():
			return
		if _repair_avoid_match(model, avoid_pos, neigh2):
			return


func _pick_paint_neighbors(model: BattleModel, center: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d: Vector2i in BattleModel.DIRS4:
		if out.size() >= 3:
			break
		var n: Vector2i = center + d
		if model.in_bounds(n) and not is_blocked_cell(model, n):
			out.append(n)
	return out


## 修补：改 avoid_pos 某个邻格（不在已涂三格 protected_cells 里的普通格）的颜色来打破它脚下的四消；
## 成功返回 true（不破坏已涂好的三格保底）。
func _repair_avoid_match(model: BattleModel, avoid_pos: Vector2i, protected_cells: Array[Vector2i]) -> bool:
	if find_player_matches(model, avoid_pos).is_empty():
		return true
	for d: Vector2i in BattleModel.DIRS4:
		var n: Vector2i = avoid_pos + d
		if not model.in_bounds(n) or is_blocked_cell(model, n) or n == avoid_pos or protected_cells.has(n):
			continue
		var old: String = model.tile_color(n)
		for color: String in BattleCatalog.COLOR_ORDER:
			if color == old:
				continue
			model.set_charge(n, color)
			if find_player_matches(model, avoid_pos).is_empty():
				return true
		model.set_charge(n, old)
	return find_player_matches(model, avoid_pos).is_empty()


func _shuffle_positions(arr: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


## 把战斗中掉落的「死亡宝箱」注册成 LootModel 容器（容器 id 从 BattleModel.CHEST_CONTAINER_BASE 起，
## 避开主场景常驻容器的 0..4），让宝箱复用同一套搜索进度 / 战利品格 / 拾取规则。重复调用安全（已注册的跳过）。
func sync_death_chests(model: BattleModel, loot_model: LootModel) -> void:
	if model == null or loot_model == null:
		return
	for chest: Dictionary in model.get_chests():
		var cid: int = int(chest.get("container_id", -1))
		if cid < 0 or not loot_model.get_container(cid).is_empty():
			continue
		var edef: Dictionary = BattleCatalog.enemy(String(chest.get("type", "")))
		var tier: String = String(chest.get("tier", edef.get("chest_tier", "corpse")))
		var total: int = int(LootCatalog.container_def(tier).get("turns", 0))
		if total <= 0:
			tier = "corpse"
			total = int(LootCatalog.container_def(tier).get("turns", 0))
		loot_model.register_container(cid, tier, total)


## 武器的命中格：以 origin + facing 算，按 pattern 取格（越界/墙/死亡宝箱会被挡掉）。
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
				if not model.in_bounds(c) or is_blocked_cell(model, c):
					break
				raw.append(c)
	for c: Vector2i in raw:
		if model.in_bounds(c) and not is_blocked_cell(model, c):
			out.append(c)
	return out


## 敌人攻击红区：以敌人位置按 pattern 生成；line3 朝玩家所在方向打一条直线（墙/死亡宝箱同样挡格）。
func enemy_attack_cells(model: BattleModel, enemy_pos: Vector2i, pattern: String, target_pos: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if model == null:
		return out
	if pattern == "pulse":
		for dir: Vector2i in BattleModel.DIRS4:
			for i: int in range(1, 4):
				var cell := enemy_pos + dir * i
				if not model.in_bounds(cell) or is_blocked_cell(model, cell):
					break
				out.append(cell)
		return out
	if pattern == "cross":
		for c: Vector2i in [enemy_pos, enemy_pos + Vector2i(0, -1), enemy_pos + Vector2i(0, 1), enemy_pos + Vector2i(-1, 0), enemy_pos + Vector2i(1, 0)]:
			if model.in_bounds(c) and not is_blocked_cell(model, c):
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
			if not model.in_bounds(c) or is_blocked_cell(model, c):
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


## 敌人是否在触发范围内：与玩家的曼哈顿距离 <= aggro_range。
func player_in_aggro(model: BattleModel, enemy_pos: Vector2i, aggro_range: int) -> bool:
	if model == null:
		return false
	return absi(enemy_pos.x - model.player_pos.x) + absi(enemy_pos.y - model.player_pos.y) <= aggro_range


## 单个已发现玩家的敌人的意图：硬直 → 待机一轮；counter <= 0 → 攻击（红区）；否则朝玩家走一步。
func _intent_for(model: BattleModel, enemy: Dictionary) -> Dictionary:
	var eid: int = int(enemy.get("id", -1))
	var def: Dictionary = BattleCatalog.enemy(String(enemy.get("type", "")))
	if def.is_empty():
		return {"kind": "wait"}
	if bool(enemy.get("staggered", false)):
		model.set_enemy_staggered(eid, false)
		return {"kind": "wait"}
	var epos: Vector2i = enemy.get("pos", Vector2i.ZERO)
	if model.reveal_radius > 0 and epos.distance_squared_to(model.player_pos) > 81:
		return {"kind":"wait"}
	if int(enemy.get("counter", 0)) <= 0:
		var cells: Array[Vector2i] = enemy_attack_cells(model, epos, String(def.get("pattern", "cross")), model.player_pos)
		if model.reveal_radius > 0 and epos.distance_squared_to(model.player_pos) > 16:
			return {"kind":"move", "dir":_step_towards(model, epos, model.player_pos)}
		return {"kind": "attack", "cells": cells, "damage": int(def.get("damage", 0))}
	var dir: Vector2i = _step_towards(model, epos, model.player_pos)
	return {"kind": "move", "dir": dir}


## 给所有敌人算下一轮意图（在敌方阶段结束后 / 开局时调用）。
## 触发范围：未警觉的敌人若玩家不在 aggro_range 内 → 意图 "dormant"（休眠：不动、不攻击、不亮红区）；
## 玩家走进范围 → 标记警觉并按正常逻辑算意图。一旦警觉就一直警觉（会一直追/打）。
func compute_intents(model: BattleModel) -> void:
	if model == null:
		return
	for enemy: Dictionary in model.get_enemies():
		var eid: int = int(enemy.get("id", -1))
		var def: Dictionary = BattleCatalog.enemy(String(enemy.get("type", "")))
		var alerted: bool = bool(enemy.get("alerted", false))
		if not alerted and not def.is_empty():
			if player_in_aggro(model, enemy.get("pos", Vector2i.ZERO), int(def.get("aggro_range", 0))):
				alerted = true
				model.set_enemy_alerted(eid, true)
		if not alerted:
			model.set_enemy_intent(eid, {"kind": "dormant"})
			continue
		model.set_enemy_intent(eid, _intent_for(model, enemy))


## 玩家行动后（移动 / 攻击 / 用补给）立刻检测「发现玩家」：意图还是 dormant 的敌人，
## 只要挨了打（damage_enemy 会标记 alerted）或玩家已走进它的触发范围，就标记警觉并立刻算好本轮意图，
## 这样紧接着的敌方阶段它就会行动，而不是白等一回合。返回本次新警觉的敌人列表（供日志/提示）。
func update_alerts(model: BattleModel) -> Array[Dictionary]:
	var woken: Array[Dictionary] = []
	if model == null:
		return woken
	for enemy: Dictionary in model.get_enemies():
		if String(enemy.get("intent", {}).get("kind", "")) != "dormant":
			continue
		var def: Dictionary = BattleCatalog.enemy(String(enemy.get("type", "")))
		if def.is_empty():
			continue
		var alerted: bool = bool(enemy.get("alerted", false))
		if not alerted:
			alerted = player_in_aggro(model, enemy.get("pos", Vector2i.ZERO), int(def.get("aggro_range", 0)))
		if not alerted:
			continue
		var eid: int = int(enemy.get("id", -1))
		model.set_enemy_alerted(eid, true)
		model.set_enemy_intent(eid, _intent_for(model, enemy))
		woken.append({"id": eid, "type": String(enemy.get("type", "")), "pos": enemy.get("pos", Vector2i.ZERO)})
	return woken


## 借步窗口结果判定（纯函数）：
##   "dodge" 红区内走出红区；"parry" 红区外朝敌人踏入红区；
##   "hit"   其余仍被命中（在红区里没走出去 / 从外踏入但方向不对 / 从外踏入红区横移）；
##   "miss"  红区外打空。
func evaluate_window(cells: Array, start_pos: Vector2i, end_pos: Vector2i, step: Vector2i, enemy_pos: Vector2i) -> String:
	var in_before: bool = cells.has(start_pos)
	var in_after: bool = cells.has(end_pos)
	if in_before:
		return "dodge" if not in_after else "hit"
	if in_after:
		if step != Vector2i.ZERO and step_moves_toward(start_pos, step, enemy_pos):
			return "parry"
		return "hit"
	return "miss"


## 这一步是否「朝攻击者方向」：必须正交一步，且沿该轴把与攻击者的距离拉近（斜向/背离/横移都不算）。
func step_moves_toward(from: Vector2i, step: Vector2i, target: Vector2i) -> bool:
	if not is_dir4(step):
		return false
	var delta: Vector2i = target - from
	if step.x != 0:
		return step.y == 0 and delta.x != 0 and step.x == _sign(delta.x)
	return delta.y != 0 and step.y == _sign(delta.y)


## 战斗与搜刮打通：胜利时按关卡的 reward_tier 从 LootCatalog 抽 1 件塞进背包。
## 由 model.reward_granted 防重复（调用方只在刚检测到 enemy_count()==0 → 判胜那一刻调用，
## 但 phase 会一直停在 "win" 直到重置，这期间 _refresh() 可能再触发好几次 set_state，
## 不加这个守卫会每次都发一次奖励）。背包放不下就什么都不给，不强行挤破包。
## 返回实际发到的 def_id；没发成功（已发过/卡池为空/包满）统一返回空字符串。
func grant_victory_reward(model: BattleModel, backpack: BackpackModel, loot_model: LootModel, inventory: InventorySystem) -> String:
	if model == null or model.reward_granted:
		return ""
	model.set_reward_granted(true)
	if backpack == null or loot_model == null or inventory == null:
		return ""
	var level: Dictionary = BattleCatalog.level(model.level_id)
	var tier: String = String(level.get("reward_tier", "blue" if model.in_raid() else "white"))
	var pool: Array[String] = LootCatalog.items_of_tier(tier)
	if pool.is_empty():
		return ""
	var def_id: String = pool[model.rng.randi_range(0, pool.size() - 1)]
	var uid: int = loot_model.new_uid()
	if not inventory.auto_place(backpack, {"uid": uid, "def_id": def_id}):
		return ""
	return def_id
