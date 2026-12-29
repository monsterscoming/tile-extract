class_name BattleSystem
extends GxSystem
## 战斗规则：四消（主角万能格）匹配与结算（清掉即留空白格、不再生成新色块）、引力墙结算（向墙压紧）、
## 可行走判定、武器与敌人攻击范围、敌人意图、借步窗口结果判定（闪避/命中/打空）、
## 空格弹反条件（can_parry）、死亡宝箱容器同步。

## 引力墙的作用范围（格）：一面引力墙只吸它正对的那条线（同列/同行）上、朝它吸的方向距离 ≤ 此值的色块。
const GRAVITY_RANGE := 10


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


## 玩家能不能踏进这格：在界内、不是墙、不是死亡宝箱、没有敌人、没有和平中立者、不是挡步地形（水 / 蒸汽 / 火 / 岩浆）。
func is_free_cell(model: BattleModel, pos: Vector2i) -> bool:
	if model == null or not model.in_bounds(pos):
		return false
	if model.is_wall(pos) or model.has_chest_at(pos):
		return false
	if TerrainCatalog.blocks_walk(model.terrain_at(pos)):
		return false
	if model.has_neutral_at(pos):
		return false
	return model.enemy_at(pos).is_empty()


## 敌人能不能踏进这格：在界内、不是墙、不是死亡宝箱、不是挡步地形、不是玩家所在格、没有别的敌人、没有和平中立者。
func is_free_for_enemy(model: BattleModel, pos: Vector2i, enemy_id: int) -> bool:
	if model == null or not model.in_bounds(pos):
		return false
	if model.is_wall(pos) or model.has_chest_at(pos):
		return false
	if TerrainCatalog.blocks_walk(model.terrain_at(pos)):
		return false
	if pos == model.player_pos or (model.in_raid() and pos == model.exit_cell):
		return false
	if model.has_neutral_at(pos):
		return false
	return model.enemy_at(pos, enemy_id).is_empty()


## 按关卡定义（cells 字符画）铺盘面地形：墙 / 引力墙 / 特殊地形（水域 / 沼泽 / 岩浆）/ 色块 / 污染色块 / 传送门色块。
## 不改玩家位置、回合、点位与回合道具；SetupBattleCommand 与副本进入命令共用。
func build_tiles(model: BattleModel, def: Dictionary) -> void:
	if model == null:
		return
	var h: int = int(def.get("h", 0))
	var w: int = int(def.get("w", model.width))
	var cells_raw: Variant = def.get("cells", null)
	if not (cells_raw is Array):
		return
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
			var terrain_kind: String = TerrainCatalog.by_glyph(glyph)
			if terrain_kind != "":
				model.add_terrain(pos, terrain_kind)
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


## 按关卡定义摆放敌人与和平中立者（不清空已有敌人 / 中立者；需要全新盘面时先 begin_level）。
func spawn_units(model: BattleModel, def: Dictionary) -> void:
	if model == null:
		return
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
	# 中立者（拾荒客等）：和平开局，坐标来自关卡点位 definition()["neutrals"]
	var neutrals_raw: Variant = def.get("neutrals", null)
	if neutrals_raw is Array:
		var neutrals: Array = neutrals_raw
		for n: Dictionary in neutrals:
			var nkind: String = String(n.get("type", ""))
			var ndef: Dictionary = NeutralCatalog.neutral(nkind)
			if ndef.is_empty():
				continue
			var trade: Dictionary = ndef.get("trade", {})
			model.add_neutral(
				nkind,
				Vector2i(int(n.get("x", 0)), int(n.get("y", 0))),
				int(ndef.get("hp", 10)),
				int(trade.get("stock", 0)),
			)


# ---------------------------------------------------------------- 撤离点条件（v1.1）

## 撤离点未满足的条件（给 HUD / AdvanceRaidCommand / FinishRaidCommand 共用）；空数组 = 撤离点开放。
## 条件表见 ExitCatalog：backpack_empty（背包为空）/ credits（持有并扣除 amount 据点信用）/
## flag（世界标记已达成，如闸门已开）/ enemies_clear（场上敌人清空）。
func exit_unmet(model: BattleModel) -> Array[String]:
	var out: Array[String] = []
	if model == null or model.exit_conditions.is_empty():
		return out
	var need_pack: bool = false
	var need_ops: bool = false
	for raw: Variant in model.exit_conditions:
		if not (raw is Dictionary):
			continue
		var kind: String = String((raw as Dictionary).get("type", ""))
		if kind == "backpack_empty":
			need_pack = true
		elif kind == "credits":
			need_ops = true
	var pack: BackpackModel = get_model(BackpackModel) as BackpackModel if need_pack else null
	var ops: OperationsModel = get_model(OperationsModel) as OperationsModel if need_ops else null
	for raw: Variant in model.exit_conditions:
		if not (raw is Dictionary):
			continue
		var cond: Dictionary = raw
		var kind: String = String(cond.get("type", ""))
		match kind:
			"backpack_empty":
				if pack != null and pack.item_count() > 0:
					out.append(ExitCatalog.describe(cond, {"items": pack.item_count()}))
			"credits":
				var amount: int = maxi(0, int(cond.get("amount", 0)))
				var have: int = ops.credits if ops != null else 0
				if ops == null or ops.credits < amount:
					out.append(ExitCatalog.describe(cond, {"credits": have}))
			"flag":
				var flag_name: String = String(cond.get("flag", ""))
				if not flag_name.is_empty() and not model.has_flag(flag_name):
					out.append(ExitCatalog.describe(cond))
			"enemies_clear":
				if model.enemy_count() > 0:
					out.append(ExitCatalog.describe(cond, {"enemies": model.enemy_count()}))
			_:
				out.append("未知撤离条件：%s" % kind)
	return out


## 撤离点是否开放（条件全部满足；无条件时恒为真）。
func exit_is_open(model: BattleModel) -> bool:
	return exit_unmet(model).is_empty()


## 撤离成功时结算「上交信用」类条件：从 OperationsModel.credits 扣除，返回实际扣除点数。
## 只在 FinishRaidCommand 判定撤离成功后调用一次（撤离失败 / 中途离开信标不扣）。
func pay_exit_cost(model: BattleModel, _backpack: BackpackModel = null) -> int:
	if model == null:
		return 0
	var total: int = ExitCatalog.credits_cost(model.exit_conditions)
	if total <= 0:
		return 0
	var ops := get_model(OperationsModel) as OperationsModel
	if ops == null:
		return 0
	var paid: int = mini(total, maxi(0, ops.credits))
	if paid > 0:
		ops.credits -= paid
		ops.notify_changed()
	return paid


## 玩家当前负面状态带来的「每次移动额外耗回合」总和（滞重等）。新状态只要在 BattleCatalog.STATUSES
## 里带 move_tax 字段就会自动累加（见 STATUSES 注释里的扩展方式）。
## v1.3：水域改为不可通行，原「涉水 +1 回合」(terrain_move_tax) 规则删除。
func move_turn_extra(model: BattleModel) -> int:
	if model == null:
		return 0
	var extra: int = 0
	for id: Variant in model.statuses.keys():
		if int(model.statuses[id]) <= 0:
			continue
		extra += int(BattleCatalog.status(String(id)).get("move_tax", 0))
	return extra


# ---------------------------------------------------------------- 元素与动态地形（v1.3）

## 元素道具当前射程：基础 6 格 + 天气修正（雾 -2），下限 1。
func element_range(model: BattleModel) -> int:
	var weather: String = model.weather if model != null else WeatherCatalog.DEFAULT_ID
	return maxi(1, TerrainCatalog.ELEMENT_RANGE + WeatherCatalog.range_mod(weather))


## 动态地形在当前的天气下的持续拍数：基础 + 天气修正，下限 1 拍。
func element_turns(model: BattleModel, terrain_id: String) -> int:
	var weather: String = model.weather if model != null else WeatherCatalog.DEFAULT_ID
	return maxi(1, TerrainCatalog.turns_of(terrain_id) + WeatherCatalog.duration_mod(weather, terrain_id))


## 从 a 到 b 的投掷线是否被挡（只看中间格：墙 / 岩浆 / 死亡宝箱）。用 Bresenham 网格线。
func _line_blocked(model: BattleModel, a: Vector2i, b: Vector2i) -> bool:
	var dx: int = absi(b.x - a.x)
	var dy: int = absi(b.y - a.y)
	var sx: int = 1 if a.x < b.x else -1
	var sy: int = 1 if a.y < b.y else -1
	var err: int = dx - dy
	var pos: Vector2i = a
	while pos != b:
		var e2: int = 2 * err
		if e2 > -dy:
			err -= dy
			pos.x += sx
		if e2 < dx:
			err += dx
			pos.y += sy
		if pos != b and is_blocked_cell(model, pos):
			return true
	return false


## 元素道具能不能作用在目标格上（选格合法的唯一判定）：
## 界内、已探明、曼哈顿 1..射程、投掷线不被挡、目标地形在转换表里有有效结果。
func element_valid(model: BattleModel, tool_id: String, pos: Vector2i) -> bool:
	if model == null or not TerrainCatalog.is_element_tool(tool_id):
		return false
	if not model.in_bounds(pos) or not model.known(pos):
		return false
	if pos == model.player_pos:
		return false
	var dist: int = absi(pos.x - model.player_pos.x) + absi(pos.y - model.player_pos.y)
	if dist < 1 or dist > element_range(model):
		return false
	if _line_blocked(model, model.player_pos, pos):
		return false
	var kind: String = model.terrain_at(pos)
	if TerrainCatalog.transform(tool_id, kind) == "none":
		return false
	# 燃素罐点普通格造火：不烧污染 / 传送门色块（会破坏配对与惩罚标记）与撤离点 / 副本入口
	if TerrainCatalog.transform(tool_id, kind) == "fire":
		if model.is_penalty_tile(pos) or model.is_portal_tile(pos) or model.is_portal_open(pos):
			return false
		if pos == model.exit_cell or model.sub_portal_target(pos) != "":
			return false
	return true


## 当前元素道具的全部合法目标格（选格模式高亮用；按行序返回）。
func element_targets(model: BattleModel, tool_id: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if model == null or not TerrainCatalog.is_element_tool(tool_id):
		return out
	var r: int = element_range(model)
	for y: int in range(maxi(0, model.player_pos.y - r), mini(model.height, model.player_pos.y + r + 1)):
		for x: int in range(maxi(0, model.player_pos.x - r), mini(model.width, model.player_pos.x + r + 1)):
			var pos := Vector2i(x, y)
			if element_valid(model, tool_id, pos):
				out.append(pos)
	return out


## 把元素道具作用在 pos 上（不扣物品、不推回合；扣物品与计时在 UseConsumableCommand）：
## 按 TerrainCatalog.transform 改写地形并记入天气修正后的持续拍数。返回 {ok, pos, from, to, turns}。
func apply_element(model: BattleModel, tool_id: String, pos: Vector2i) -> Dictionary:
	if model == null or not element_valid(model, tool_id, pos):
		return {"ok": false}
	var from: String = model.terrain_at(pos)
	var result: String = TerrainCatalog.transform(tool_id, from)
	if result == "floor":
		model.set_terrain(pos, "", 0)
		return {"ok": true, "pos": pos, "from": from, "to": "", "turns": 0}
	if result == "" or result == "water":
		# 永久地形（水 / 空地）不记计时
		model.set_terrain(pos, result, 0)
		return {"ok": true, "pos": pos, "from": from, "to": result, "turns": 0}
	var turns: int = element_turns(model, result)
	# 燃素罐在普通格上造火：烧掉该格原来的色块（火熄灭后留空格）；fresh = 触发当拍不扣这一拍
	var igniting: bool = result == "fire" and from == ""
	model.set_terrain(pos, result, turns, igniting, true)
	return {"ok": true, "pos": pos, "from": from, "to": result, "turns": turns}


func _occupied(model: BattleModel, pos: Vector2i) -> bool:
	if pos == model.player_pos:
		return true
	if not model.enemy_at(pos).is_empty():
		return true
	return model.has_neutral_at(pos)


## 玩家每次有效行动结算后推进地形计时（v1.3；AdvanceRaidCommand 在 tick_statuses 之后调用）：
## 1) 着火格：对站在格上的敌人每拍 FIRE_DAMAGE；2) 冰 / 蒸汽 / 火剩余拍数 -1，归零时按 expire 变回（冰→水、蒸汽→水、火→空地）；
##    冰融化时若格上有单位则顺延 1 拍（不能把人埋进水里）。
## 返回本次变化列表（AdvanceRaidCommand 据此写日志 / 同步死亡宝箱）。
func tick_terrain(model: BattleModel) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if model == null:
		return out
	# 本拍刚由元素道具生成 / 刷新的地形：这一拍既不灼烧也不递减（触发当拍不扣）
	var fresh_now: Dictionary = {}
	for key: Variant in model.get_terrain_turns().keys():
		if key is Vector2i and model.consume_fresh_terrain(key as Vector2i):
			fresh_now[key] = true
	var cells: Dictionary = model.get_terrain_cells()
	for key: Variant in cells.keys():
		if not (key is Vector2i):
			continue
		var pos: Vector2i = key as Vector2i
		if fresh_now.has(pos):
			continue
		if model.terrain_at(pos) != "fire":
			continue
		var enemy: Dictionary = model.enemy_at(pos)
		if enemy.is_empty():
			continue
		var eid: int = int(enemy.get("id", -1))
		var killed: bool = model.damage_enemy(eid, TerrainCatalog.FIRE_DAMAGE)
		out.append({"event": "burn", "pos": pos, "enemy_id": eid, "damage": TerrainCatalog.FIRE_DAMAGE, "killed": killed})
	var turns_map: Dictionary = model.get_terrain_turns()
	for key: Variant in turns_map.keys():
		if not (key is Vector2i):
			continue
		var pos: Vector2i = key as Vector2i
		var kind: String = model.terrain_at(pos)
		if kind == "" or not model.get_terrain_turns().has(pos):
			continue
		if fresh_now.has(pos):
			continue
		var left: int = int(turns_map[key]) - 1
		if left > 0:
			model.set_terrain(pos, kind, left)
			continue
		var next: String = TerrainCatalog.expire_of(kind)
		if TerrainCatalog.blocks_walk(next) and _occupied(model, pos):
			model.set_terrain(pos, kind, 1)
			continue
		model.set_terrain(pos, next, 0)
		out.append({"event": "expire", "pos": pos, "from": kind, "to": next})
	return out


## 玩家从 pos 踩进传送门会被传到哪一格：门未连通 / 对端被敌人或宝箱占着时返回 (-1,-1)（不传送，停在原地）。
## 敌人不踩传送门（is_free_for_enemy 不理会门）。
func portal_destination(model: BattleModel, pos: Vector2i) -> Vector2i:
	if model == null:
		return Vector2i(-1, -1)
	var dest: Vector2i = model.portal_destination(pos)
	if dest == Vector2i(-1, -1):
		return dest
	if not is_free_cell(model, dest):
		return Vector2i(-1, -1)
	return dest


## 四消（主角是万能格）：只认横或竖一条直线上的连续同色块，主角脚下格充当这条直线中的 1 格。
## 沿横轴与竖轴分别向两侧延伸统计同色连续格（墙、死亡宝箱、异色或边界都会截断），
## 某一轴上的同色块数 + 主角 >= 4 即同色块 >= 3 才达成；横竖都达成时取并集，不同颜色可同时达成。
## 返回 {颜色: Array[Vector2i]}，只包含达成颜色的同色块（不含主角脚下格）。
## 主角脚下格本身不参与颜色收集（它是万能格）。
func find_player_matches(model: BattleModel, pos: Vector2i) -> Dictionary:
	var out: Dictionary = {}
	if model == null or not model.in_bounds(pos) or is_blocked_cell(model, pos):
		return out
	for color: String in BattleCatalog.COLOR_ORDER:
		var cells: Array[Vector2i] = []
		for axis: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var run: Array[Vector2i] = []
			for sign_dir: int in [-1, 1]:
				var cur: Vector2i = pos + axis * sign_dir
				while model.in_bounds(cur) and not is_blocked_cell(model, cur) and model.tile_color(cur) == color:
					run.append(cur)
					cur += axis * sign_dir
			if run.size() < 3:
				continue
			for cell: Vector2i in run:
				if not cells.has(cell):
					cells.append(cell)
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


## 一步四消结算：matches 里所有颜色的色块 + 主角脚下格一起清掉（清掉后原地留下空白格，不再生成新色块），
## 然后做引力墙结算（settle_gravity）：带颜色的色块按就近的引力墙方向滑落压紧。
## 特殊色块：被清格里的污染（惩罚）色块清掉污染标记（由调用方据此不给能量、挂状态）；
## 传送门色块清掉后原地开门（记入 model 的已开传送门，供踩入传送）。
## 返回 {cleared: 被清掉的色块数（不含主角格，含污染/传送门色块）,
## reward_tiles: 其中可产能量的普通色块数（cleared − 污染色块数）,
## main_color: 消除最多的颜色（并列按 COLOR_ORDER：蓝 > 橙 > 紫）, color_counts: {颜色: 格数},
## cleared_cells: 所有被清格子, penalty_cells: 被清掉的污染色块, portal_cells: 这次被打开的门色块,
## before_colors / after_colors: 所有「被清格 + 因引力移动的格」的前后颜色（供表现层回放动画）,
## moves: [{from, to, color}] 引力滑落的色块去向（from = 滑落前原格，to = 最终落点）}。
func clear_and_settle_matches(model: BattleModel, matches: Dictionary, player_pos: Vector2i) -> Dictionary:
	if model == null:
		return {}
	var before_all: Dictionary = model.get_charge_cells()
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
	var penalty_cells: Array[Vector2i] = []
	var portal_cells: Array[Vector2i] = []
	for key: Variant in cleared.keys():
		if not (key is Vector2i):
			continue
		var cell: Vector2i = key as Vector2i
		if model.is_penalty_tile(cell):
			penalty_cells.append(cell)
		if model.is_portal_tile(cell) and not model.is_portal_open(cell):
			portal_cells.append(cell)
		model.clear_charge(cell)
		model.remove_penalty(cell)
		model.open_portal(cell)
	penalty_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	portal_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	var settled: Dictionary = settle_gravity(model)
	var moves: Array[Dictionary] = []
	var raw_moves: Variant = settled.get("moves", [])
	if raw_moves is Array:
		for m: Variant in raw_moves:
			if m is Dictionary:
				moves.append((m as Dictionary).duplicate())
	var after_all: Dictionary = model.get_charge_cells()
	var touched: Dictionary = {}
	for key: Variant in cleared.keys():
		if key is Vector2i:
			touched[key] = true
	for key: Variant in before_all.keys():
		if key is Vector2i:
			touched[key] = true
	for key: Variant in after_all.keys():
		if key is Vector2i:
			touched[key] = true
	var before_colors: Dictionary = {}
	var after_colors: Dictionary = {}
	for key: Variant in touched.keys():
		var pos: Vector2i = key as Vector2i
		var was: String = String(before_all.get(pos, ""))
		var now: String = String(after_all.get(pos, ""))
		if was == now and not cleared.has(pos):
			continue
		before_colors[pos] = was
		after_colors[pos] = now
	var cleared_cells: Array[Vector2i] = []
	for key: Variant in cleared.keys():
		if key is Vector2i:
			cleared_cells.append(key as Vector2i)
	return {
		"cleared": cleared_tiles,
		"reward_tiles": maxi(0, cleared_tiles - penalty_cells.size()),
		"main_color": main_color,
		"color_counts": color_counts,
		"cleared_cells": cleared_cells,
		"penalty_cells": penalty_cells,
		"portal_cells": portal_cells,
		"before_colors": before_colors,
		"after_colors": after_colors,
		"moves": moves,
	}


## 引力结算：把棋盘上所有带颜色的色块朝就近的引力墙滑落压紧（像俄罗斯方块滑到底，
## 空隙留在远离墙的一侧；空白格由消除产生，这里绝不生成新色块）。
## 规则：
##   - 一面引力墙只吸它正对的那条线（同列/同行）、位于其吸力反方向且距离 ≤ GRAVITY_RANGE 的色块；
##   - 同一行/列两侧都有引力墙时，每个色块比较到两面墙的格距：离哪边近往哪边滑，距离相等不动；
##   - 墙、引力墙、死亡宝箱是滑落障碍（色块停在它们旁边）；空白格、玩家、敌人都不挡色块。
## 返回 {moves: [{from, to, color}]（每个移动过的色块一条，from 是滑落前原格）, moved: 移动过的色块数}。
func settle_gravity(model: BattleModel) -> Dictionary:
	if model == null:
		return {"moves": [], "moved": 0}
	var walls: Array[Dictionary] = []
	var raw: Dictionary = model.get_gravity_cells()
	for key: Variant in raw.keys():
		if not (key is Vector2i):
			continue
		var pos: Vector2i = key as Vector2i
		var pull: Vector2i = model.gravity_pull(pos)
		if pull != Vector2i.ZERO:
			walls.append({"pos": pos, "pull": pull})
	if walls.is_empty():
		return {"moves": [], "moved": 0}
	# origin：当前格 → 这个色块最初的格子（用于把多步滑动合并成一条 from→to 记录）
	var origin: Dictionary = {}
	for key: Variant in model.get_charge_cells().keys():
		if key is Vector2i:
			origin[key] = key
	var max_rounds: int = model.width + model.height + 4
	var rounds: int = 0
	var changed: bool = true
	while changed and rounds < max_rounds:
		changed = false
		rounds += 1
		var cells: Array[Vector2i] = []
		for key: Variant in model.get_charge_cells().keys():
			if key is Vector2i:
				cells.append(key as Vector2i)
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			if a.y != b.y:
				return a.y < b.y
			return a.x < b.x
		)
		for pos: Vector2i in cells:
			var color: String = model.tile_color(pos)
			if color == "":
				continue
			var pull: Vector2i = _gravity_pull_for(model, pos, walls)
			if pull == Vector2i.ZERO:
				continue
			var to: Vector2i = pos + pull
			if not model.in_bounds(to) or is_blocked_cell(model, to) or model.terrain_at(to) != "":
				continue
			if model.tile_color(to) != "":
				continue
			var src: Vector2i = origin.get(pos, pos)
			model.clear_charge(pos)
			model.set_charge(to, color)
			# 污染标记 / 未打开的门色块跟着色块一起滑过去（门不会留在原地）
			model.move_tile_marker(pos, to)
			origin.erase(pos)
			origin[to] = src
			changed = true
	var moves: Array[Dictionary] = []
	var after_all: Dictionary = model.get_charge_cells()
	for key: Variant in after_all.keys():
		if not (key is Vector2i):
			continue
		var to_pos: Vector2i = key as Vector2i
		var src_pos: Vector2i = origin.get(to_pos, to_pos)
		if src_pos == to_pos:
			continue
		moves.append({"from": src_pos, "to": to_pos, "color": String(after_all[key])})
	return {"moves": moves, "moved": moves.size()}


## 某个色块格受哪面引力墙吸：返回吸力方向，不受任何墙影响或两侧等距抵消时返回 Vector2i.ZERO。
## 每面墙只吸「它的吸力反方向、同线、距离 1..GRAVITY_RANGE」的色块；多面墙都能吸到时取最近的那面，
## 最近的并列（典型是同一行左右各一面墙且距离相等）则互相抵消 → 不动。
func _gravity_pull_for(model: BattleModel, pos: Vector2i, walls: Array[Dictionary]) -> Vector2i:
	var best: int = 0
	var best_pull: Vector2i = Vector2i.ZERO
	for wall: Dictionary in walls:
		var anchor: Vector2i = wall.get("pos", Vector2i.ZERO)
		var pull: Vector2i = wall.get("pull", Vector2i.ZERO)
		var delta: Vector2i = pos - anchor
		var dist: int = 0
		if pull.x != 0:
			if delta.y != 0 or delta.x * pull.x >= 0:
				continue
			dist = absi(delta.x)
		else:
			if delta.x != 0 or delta.y * pull.y >= 0:
				continue
			dist = absi(delta.y)
		if dist < 1 or dist > GRAVITY_RANGE:
			continue
		if best == 0 or dist < best:
			best = dist
			best_pull = pull
		elif dist == best:
			best_pull = Vector2i.ZERO
	return best_pull


## 把战斗中掉落的「死亡宝箱」注册成 LootModel 容器（容器 id 从 BattleModel.CHEST_CONTAINER_BASE 起，
## 避开主场景常驻容器的 0..4），让宝箱复用同一套搜索进度 / 战利品格 / 拾取规则。重复调用安全（已注册的跳过）。
func sync_death_chests(model: BattleModel, loot_model: LootModel) -> void:
	if model == null or loot_model == null:
		return
	for chest: Dictionary in model.get_chests():
		var cid: int = int(chest.get("container_id", -1))
		if cid < 0 or not loot_model.get_container(cid).is_empty():
			continue
		# 敌人与中立者共用死亡宝箱：先查敌人表，再查中立者表（拾荒客 → corpse 档）
		var edef: Dictionary = BattleCatalog.unit_def(String(chest.get("type", "")))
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
	var def: Dictionary = BattleCatalog.unit_def(String(enemy.get("type", "")))
	if def.is_empty():
		return {"kind": "wait"}
	# 烟雾弹休眠（v1.3）：sleep > 0 时这轮只待机（不攻击、不移动）；被打立刻醒（damage_enemy 清 sleep）
	if int(enemy.get("sleep", 0)) > 0:
		return {"kind": "wait"}
	if bool(enemy.get("staggered", false)):
		model.set_enemy_staggered(eid, false)
		return {"kind": "wait"}
	var epos: Vector2i = enemy.get("pos", Vector2i.ZERO)
	# 雾天（v1.3 修订）：玩家周围一圈以外什么也看不见 → 圈外敌人这轮不行动（不算意图、不攻击也不靠近）
	if model.sight_radius > 0 and epos.distance_squared_to(model.player_pos) > model.sight_radius * model.sight_radius:
		return {"kind": "wait"}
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
		var def: Dictionary = BattleCatalog.unit_def(String(enemy.get("type", "")))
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
		var def: Dictionary = BattleCatalog.unit_def(String(enemy.get("type", "")))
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


## 把 center 周围 pack_radius 内的和平中立者一起转敌对（群体仇恨）。返回被激怒列表：
## [{id（新敌人 id）, origin（原中立者 id）, type, pos}]。
## 单次冒犯的外部性：在窝里动手 = 窝里所有同类一起算账（P2 全可见：它们在盘面上是看得见的同类）。
func provoke_pack(model: BattleModel, center: Vector2i, radius: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if model == null:
		return out
	for neutral: Dictionary in model.get_neutrals():
		var npos: Vector2i = neutral.get("pos", Vector2i.ZERO)
		if absi(npos.x - center.x) + absi(npos.y - center.y) > radius:
			continue
		var enemy_id: int = _neutral_to_enemy(model, neutral)
		if enemy_id < 0:
			continue
		out.append({
			"id": enemy_id,
			"origin": int(neutral.get("id", -1)),
			"type": String(neutral.get("type", "")),
			"pos": npos,
		})
	return out


## 激怒一个中立者：它自己 + 它 pack_radius 内的同类全部转敌对。
func provoke_neutral(model: BattleModel, neutral_id: int) -> Array[Dictionary]:
	if model == null:
		return []
	var target: Dictionary = model.neutral_by_id(neutral_id)
	if target.is_empty():
		return []
	var def: Dictionary = NeutralCatalog.neutral(String(target.get("type", "")))
	return provoke_pack(model, target.get("pos", Vector2i.ZERO), int(def.get("pack_radius", 0)))


## 中立者 → 敌人：迁入 `_enemies`（带 neutral=true / origin_id / traded / stock / provoked_left）。
## 刚被激怒时 counter=0（下一拍就按意图还手），意图立刻算好（红区当拍可见，P2）。
func _neutral_to_enemy(model: BattleModel, neutral: Dictionary) -> int:
	var kind: String = String(neutral.get("type", ""))
	var def: Dictionary = NeutralCatalog.neutral(kind)
	if def.is_empty():
		return -1
	var eid: int = model.add_enemy(
		kind,
		neutral.get("pos", Vector2i.ZERO),
		int(neutral.get("hp", 0)),
		int(def.get("period", 2)),
		{},
		{
			"neutral": true,
			"origin_id": int(neutral.get("id", -1)),
			"alerted": true,
			"counter": 0,
			"max_hp": int(neutral.get("max_hp", int(def.get("hp", 1)))),
			"traded": int(neutral.get("traded", 0)),
			"stock": int(neutral.get("stock", 0)),
			"provoked_left": int(def.get("provoked_turns", 0)),
		}
	)
	model.remove_neutral(int(neutral.get("id", -1)))
	var enemy: Dictionary = model.enemy_by_id(eid)
	if not enemy.is_empty():
		model.set_enemy_intent(eid, _intent_for(model, enemy))
	return eid


## 敌方阶段收尾（clear_acted 之后、compute_intents 之前）调用：
## 被激怒的中立者每过一个敌方阶段 provoked_left −1；归零且与玩家距离 > pack_radius 时冷静回和平
## （恢复成 `_neutrals`，保留当前血量/已交易次数/余货）。返回本次冷静下来的列表（供日志）。
func tick_neutral_tempers(model: BattleModel) -> Array[Dictionary]:
	var calmed: Array[Dictionary] = []
	if model == null:
		return calmed
	for enemy: Dictionary in model.get_enemies():
		if not bool(enemy.get("neutral", false)):
			continue
		var eid: int = int(enemy.get("id", -1))
		var kind: String = String(enemy.get("type", ""))
		var def: Dictionary = NeutralCatalog.neutral(kind)
		var left: int = int(enemy.get("provoked_left", 0)) - 1
		var pos: Vector2i = enemy.get("pos", Vector2i.ZERO)
		var dist: int = absi(pos.x - model.player_pos.x) + absi(pos.y - model.player_pos.y)
		if left <= 0 and dist > int(def.get("pack_radius", 0)):
			var removed: Dictionary = model.drop_enemy(eid)
			if removed.is_empty():
				continue
			var nid: int = model.restore_neutral(
				kind, pos,
				int(removed.get("hp", 0)),
				int(removed.get("max_hp", 0)),
				int(removed.get("traded", 0)),
				int(removed.get("stock", 0))
			)
			calmed.append({"id": nid, "origin": int(removed.get("origin_id", -1)), "type": kind, "pos": pos})
		else:
			model.set_enemy_field(eid, "provoked_left", maxi(0, left))
	return calmed


## 被激怒的中立者血量压到 flee_hp_ratio 以下 → 逃跑离场（不留死亡宝箱）。逃了返回 true。
func check_neutral_flee(model: BattleModel, enemy_id: int) -> bool:
	if model == null:
		return false
	var enemy: Dictionary = model.enemy_by_id(enemy_id)
	if enemy.is_empty() or not bool(enemy.get("neutral", false)):
		return false
	var def: Dictionary = NeutralCatalog.neutral(String(enemy.get("type", "")))
	var ratio: float = float(def.get("flee_hp_ratio", 0.0))
	if ratio <= 0.0:
		return false
	if float(int(enemy.get("hp", 0))) > ratio * float(maxi(1, int(enemy.get("max_hp", 1)))):
		return false
	return not model.drop_enemy(enemy_id).is_empty()


## 借步窗口结果判定（纯函数，弹反不走这里——弹反由空格触发，见 can_parry）：
##   "dodge" 红区内走出红区；"hit" 其余仍被命中（在红区里没走出去 / 从红区外踏入红区——踏入不再算弹反）；
##   "miss"  红区外打空。
func evaluate_window(cells: Array, start_pos: Vector2i, end_pos: Vector2i) -> String:
	var in_before: bool = cells.has(start_pos)
	var in_after: bool = cells.has(end_pos)
	if in_before:
		return "dodge" if not in_after else "hit"
	if in_after:
		return "hit"
	return "miss"


## 空格弹反成立条件（纯函数）：此刻站在红区内 且 能量够付 BattleModel.PARRY_COST。
func can_parry(cells: Array, player_pos: Vector2i, energy: int) -> bool:
	return energy >= BattleModel.PARRY_COST and cells.has(player_pos)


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
