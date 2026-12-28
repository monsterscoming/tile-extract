class_name MovePlayerCommand
extends GxCommand
## 意图：玩家朝 dir 走 1 格（玩家回合算 1 回合；全灭后的 win 阶段也能走，用来走到宝箱旁边，不耗回合不进敌方阶段）。
## 墙/死亡宝箱/越界 → 无效且不消耗回合（死亡宝箱是障碍物，挡路；按 E 在相邻格搜索）。
## 自动攻击：目标格里有敌人时，这一下不是"撞墙"而是"朝敌人方向移动 = 主动攻击"——
## 转向 dir 后转交 AttackCommand(dir)（没装备 / 能量不足由它拒绝，同样不消耗回合）。
## 敌人触发范围：走完这一步立刻检测有没有休眠敌人被走进触发范围（BattleSystem.update_alerts）——
## 被发现的敌人当回合就警觉并算好意图，紧接着的敌方阶段它会立刻行动（发 BattleLogEvent kind="alert"）。
## 四消：玩家是万能格。走到的位置上，只要是横或竖一条经过主角的直线凑出 4 个连续同色
## （主角 + 同色块 >= 3 且不能拐弯，即「四消」），就触发消除：
##   装备该色武器、能量 + 被消色块数（上限 10）；被消色块 + 主角脚下格清掉后原地留空白格（不生成新色块），
##   随后按引力墙做引力结算（BattleSystem.settle_gravity）：带颜色的色块朝就近的引力墙滑落压紧。
## 多种颜色同时满足 → 一起消。
## 自然连击：一步结算（含引力滑落）后，如果主角脚下自然又凑出四消就继续消，没有就结束；最多 MAX_CHAIN 段。
## 每一步四消都会发 MatchResolvedEvent（表现层用它回放消除/滑落动画与弹窗文字）和 BattleLogEvent（日志）。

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
		# 消除 + 引力结算：清掉的格子留空白，带颜色的色块向引力墙滑落；结果自带动画要用的前后颜色与滑落去向
		var result: Dictionary = system.clear_and_settle_matches(model, matches, at)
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
		var before_colors: Dictionary = {}
		var before_raw: Variant = result.get("before_colors", {})
		if before_raw is Dictionary:
			before_colors = (before_raw as Dictionary).duplicate()
		var after_colors: Dictionary = {}
		var after_raw: Variant = result.get("after_colors", {})
		if after_raw is Dictionary:
			after_colors = (after_raw as Dictionary).duplicate()
		var moves: Array[Dictionary] = []
		var moves_raw: Variant = result.get("moves", [])
		if moves_raw is Array:
			for m: Variant in moves_raw:
				if m is Dictionary:
					moves.append((m as Dictionary).duplicate())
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
		event.moves = moves
		send_event(event)
