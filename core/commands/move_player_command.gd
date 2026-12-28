class_name MovePlayerCommand
extends GxCommand
## 意图：玩家朝 dir 走 1 格（玩家回合算 1 回合；全灭后的 win 阶段也能走，用来走到宝箱旁边，不耗回合不进敌方阶段）。
## 墙/死亡宝箱/越界 → 无效且不消耗回合（死亡宝箱是障碍物，挡路；按 E 在相邻格搜索）。
## 自动攻击：目标格里有敌人时，这一下不是"撞墙"而是"朝敌人方向移动 = 主动攻击"——
## 转向 dir 后转交 AttackCommand(dir)（没装备 / 能量不足由它拒绝，同样不消耗回合）。
## 敌人触发范围：走完这一步立刻检测有没有休眠敌人被走进触发范围（BattleSystem.update_alerts）——
## 被发现的敌人当回合就警觉并算好意图，紧接着的敌方阶段它会立刻行动（发 BattleLogEvent kind="alert"）。
## 四消：玩家是万能格。走到的位置上，只要某种颜色经玩家连起来的同色块 >= 3
## （同色块 + 主角 = 4，「四消」；同色块之间不必直接相邻），就触发消除：
##   装备该色武器、能量 + 被消色块数（上限 10）、被消色块 + 主角脚下格一起随机重刷。
## 多种颜色同时满足 → 一起消。
## 连击：每次四消后按 BattleSystem.CHAIN_CONTINUE_CHANCE 掷一次闸门——通过才允许下一步连击
## （重刷保底在主角脚下再凑出一次四消）；没通过时重刷会避开主角脚下的四消，连击到此为止。最多 MAX_CHAIN 步。
## 每一步四消都会发 MatchResolvedEvent（表现层用它回放消除动画与弹窗文字）和 BattleLogEvent（日志）。

const MAX_CHAIN := 4

var _dir: Vector2i


func _init(dir: Vector2i) -> void:
	_dir = dir


func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var system := get_system(BattleSystem) as BattleSystem
	if model == null or system == null:
		return
	if (model.phase != "player" and model.phase != "win") or not system.is_dir4(_dir):
		return
	var target: Vector2i = model.player_pos + _dir
	if not model.enemy_at(target).is_empty():
		send_command(AttackCommand.new(_dir))
		return
	if not system.is_free_cell(model, target):
		return
	model.set_player_pos(target)
	model.set_facing(_dir)
	if model.player_hp <= 0 and model.in_raid():
		model.set_turn(model.turn + 1)
		send_command(FinishRaidCommand.new())
		return
	_resolve_matches(model, system, target)
	_emit_alert_logs(system.update_alerts(model))
	if model.phase != "player":
		# win 阶段：纯走位去够宝箱，不进敌方阶段也不耗回合
		return
	if model.in_raid():
		send_command(AdvanceRaidCommand.new())
		return
	model.set_turn(model.turn + 1)
	model.begin_enemy_phase()


## 本次行动新发现玩家的敌人 → 各发一条 BattleLogEvent(kind="alert")，表现层据此提示「被发现！」。
func _emit_alert_logs(woken: Array[Dictionary]) -> void:
	for entry: Dictionary in woken:
		var def: Dictionary = BattleCatalog.enemy(String(entry.get("type", "")))
		send_event(BattleLogEvent.create("%s 发现了你！" % String(def.get("name", "敌人")), "alert"))


func _resolve_matches(model: BattleModel, system: BattleSystem, at: Vector2i) -> void:
	var combo: int = 0
	while combo < MAX_CHAIN:
		var matches: Dictionary = system.find_player_matches(model, at)
		if matches.is_empty():
			break
		combo += 1
		# 消除前先把所有将被清除的格子的旧颜色记下来（含主角脚下格），供表现层回放"旧块碎掉 → 新块落下"
		var watched: Array[Vector2i] = [at]
		for color: String in BattleCatalog.COLOR_ORDER:
			if not matches.has(color):
				continue
			var raw_cells: Variant = matches[color]
			if not (raw_cells is Array):
				continue
			for c: Variant in raw_cells:
				if c is Vector2i:
					watched.append(c as Vector2i)
		var before_colors: Dictionary = {}
		for cell: Vector2i in watched:
			before_colors[cell] = model.tile_color(cell)
		# 连击闸门：通过才允许这一步重刷继续留出下一次四消；否则重刷会避开主角脚下的四消
		var allow_chain: bool = combo < MAX_CHAIN and model.rng.randf() < system.CHAIN_CONTINUE_CHANCE
		var result: Dictionary = system.clear_and_refill_matches(model, matches, at, allow_chain)
		var after_colors: Dictionary = {}
		for cell: Vector2i in watched:
			after_colors[cell] = model.tile_color(cell)
		var cleared: int = int(result.get("cleared", 0))
		var main_color: String = String(result.get("main_color", ""))
		if main_color != "":
			model.set_equipped(main_color)
		var gain := cleared + (2 if model.has_gear and model.kit.z == 1 else 0)
		model.set_energy(model.energy + gain)
		var counts: Dictionary = {}
		var counts_raw: Variant = result.get("color_counts", {})
		if counts_raw is Dictionary:
			counts = (counts_raw as Dictionary).duplicate()
		var cleared_cells: Array[Vector2i] = []
		var cleared_raw: Variant = result.get("cleared_cells", null)
		if cleared_raw is Array:
			for c: Variant in cleared_raw:
				if c is Vector2i:
					cleared_cells.append(c as Vector2i)
		var parts: Array[String] = []
		for color: String in BattleCatalog.COLOR_ORDER:
			if counts.has(color):
				parts.append("%s×%d" % [BattleCatalog.color_name(color), int(counts[color])])
		var weapon: Dictionary = BattleCatalog.weapon(main_color)
		var title: String = "四消" if combo == 1 else "四消连击 ×%d" % combo
		send_event(BattleLogEvent.create("%s！消除 %s（%d 格 + 主角）→ 装备【%s】，能量 +%d（现在 %d）" % [
			title, "、".join(parts), cleared, String(weapon.get("name", main_color)), gain, model.energy,
		], "match"))
		var event := MatchResolvedEvent.new()
		event.player_pos = at
		event.combo = combo
		event.main_color = main_color
		event.equipped_color = main_color
		event.color_counts = counts
		event.cleared_cells = cleared_cells
		event.cleared_tiles = cleared
		event.energy_gained = gain
		event.energy_after = model.energy
		event.before_colors = before_colors
		event.after_colors = after_colors
		send_event(event)
