class_name MovePlayerCommand
extends GxCommand
## 意图：玩家朝 dir 走 1 格（玩家回合算 1 回合；全灭后的 win 阶段也能走，用来走到宝箱旁边，不耗回合不进敌方阶段）。
## 墙/死亡宝箱/和平中立者/越界 → 走不过去，但**原地转向到 dir**（不消耗回合、不触发敌方阶段、不结算四消）：
##   站在障碍物或中立者旁边的玩家可以按方向键面向它（朝向箭头 / 下次攻击方向都看 facing）。
##   死亡宝箱是障碍物，挡路；按 E 在相邻格搜索。
## 回合道具（延时罐，v0.9）：目标格上有延时罐时，走上去那一步由 BattleModel.set_player_pos 直接拾取
##   （行动时限 turn_limit += 5，HUD 剩余回合同步变多），并在这里发一条 kind="pickup" 的日志；撞向延时罐所在格不会被挡。
## 特殊地形（v1.0；v1.3 改）：水域不可走（冻成冰面才能过去），撞上原地转向、不耗回合（原「涉水 +1 回合」已删）；
##   沼泽可走，踩上去由 BattleModel.set_player_pos 挂「滞重」2 回合（本步不加价，后续移动变慢）；
##   岩浆不可走（登记为题名墙，走不进去也不触发四消）；冰面可走、无额外回合税。沼泽发日志 kind = "swamp"。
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
## 特殊色块：
##   · 污染（惩罚）色块：被清掉时不产能量（能量只按普通色块数加），并给玩家挂负面状态
##     （BattleModel.PENALTY_STATUS_ID，每格 +PENALTY_STATUS_TURNS 回合，叠到 STATUS_MAX_TURNS 封顶）。
##   · 传送门色块：被清掉后原地开门；一对门都打开后互通，玩家踩进任一扇门 → 同一次移动内传到对端
##     （不额外耗行动；落点照常结算四消、触发警报）。
##   · 负面状态「滞重」（BattleCatalog.STATUSES.drag）：移动开始时带有该状态 → 本次移动额外耗 1 回合
##     （触发它的这拍本身不加价；状态在行动结算后经 tick_statuses 递减，本拍刚挂上的不扣）。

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
		# 撞墙 / 死亡宝箱 / 和平中立者 / 地图边界：原地转向到按键方向（不耗回合、不进敌方阶段、不结算四消）
		if model.facing != _dir:
			model.set_facing(_dir)
		return
	# 移动开始时生效的负面状态决定本步额外耗几回合（本步刚被污染/沼泽挂上的状态不算进这一步）
	var extra_turns: int = system.move_turn_extra(model)
	var picked: String = model.pickup_at(target)
	var stepped_swamp: bool = model.is_swamp(target)
	model.set_player_pos(target)
	model.set_facing(_dir)
	if picked != "" and not model.has_pickup_at(target):
		send_event(BattleLogEvent.create(PickupCatalog.pickup_text(picked), "pickup"))
	if stepped_swamp:
		send_event(BattleLogEvent.create("踏入沼泽：滞重 +%d 回合。" % BattleModel.PENALTY_STATUS_TURNS, "swamp"))
	if model.player_hp <= 0 and model.in_raid():
		model.set_turn(model.turn + 1)
		model.tick_statuses()
		send_command(FinishRaidCommand.new())
		return
	# 传送门：踩进已连通的门 → 这一拍内直接落到对端（同一次移动，不额外耗行动），落点照常结算四消
	var portal_dest: Vector2i = system.portal_destination(model, target)
	if portal_dest != Vector2i(-1, -1):
		model.set_player_pos(portal_dest)
		send_event(BattleLogEvent.create("踩进传送门：传送到 %s。" % str(portal_dest), "portal"))
	_resolve_matches(model, system, model.player_pos)
	_emit_alert_logs(system.update_alerts(model))
	if model.phase != "player":
		# win 阶段：纯走位去够宝箱，不进敌方阶段也不耗回合
		return
	if model.in_raid():
		send_command(AdvanceRaidCommand.new(false, extra_turns))
		return
	model.set_turn(model.turn + 1 + extra_turns)
	model.tick_statuses()
	model.begin_enemy_phase()


## 本次行动新发现玩家的敌人 → 各发一条 BattleLogEvent(kind="alert")，表现层据此提示「被发现！」。
func _emit_alert_logs(woken: Array[Dictionary]) -> void:
	for entry: Dictionary in woken:
		var def: Dictionary = BattleCatalog.unit_def(String(entry.get("type", "")))
		send_event(BattleLogEvent.create("%s 发现了你！" % String(def.get("name", "敌人")), "alert"))


func _resolve_matches(model: BattleModel, system: BattleSystem, at: Vector2i) -> void:
	var combo: int = 0
	# 本拍已报过「连通」的门对（同一次连击里只报一次）
	var linked_pairs: Dictionary = {}
	while combo < MAX_CHAIN:
		var matches: Dictionary = system.find_player_matches(model, at)
		if matches.is_empty():
			break
		combo += 1
		# 消除 + 引力结算：清掉的格子留空白，带颜色的色块向引力墙滑落；结果自带动画要用的前后颜色与滑落去向
		var result: Dictionary = system.clear_and_settle_matches(model, matches, at)
		var cleared: int = int(result.get("cleared", 0))
		var reward_tiles: int = int(result.get("reward_tiles", cleared))
		var main_color: String = String(result.get("main_color", ""))
		if main_color != "":
			model.set_equipped(main_color)
		# 流动核心（kit.z == 1）：每次四消额外 +2 能量；污染色块部分不给能量
		var gain := reward_tiles + (2 if model.has_gear and model.kit.z == 1 else 0)
		model.set_energy(model.energy + gain)
		var penalty_cells: Array[Vector2i] = _cell_list(result.get("penalty_cells", []))
		var portal_cells: Array[Vector2i] = _cell_list(result.get("portal_cells", []))
		# 污染色块：被清掉 → 挂负面状态（每格 +PENALTY_STATUS_TURNS 回合，封顶由 BattleModel 控制）
		var status_added: Dictionary = {}
		if not penalty_cells.is_empty():
			var before: int = model.status_turns(BattleModel.PENALTY_STATUS_ID)
			model.add_status(BattleModel.PENALTY_STATUS_ID, BattleModel.PENALTY_STATUS_TURNS * penalty_cells.size())
			var applied: int = model.status_turns(BattleModel.PENALTY_STATUS_ID) - before
			if applied > 0:
				status_added[BattleModel.PENALTY_STATUS_ID] = applied
		var counts: Dictionary = {}
		var counts_raw: Variant = result.get("color_counts", {})
		if counts_raw is Dictionary:
			counts = (counts_raw as Dictionary).duplicate()
		var cleared_cells: Array[Vector2i] = _cell_list(result.get("cleared_cells", []))
		var parts: Array[String] = []
		for color: String in BattleCatalog.COLOR_ORDER:
			if counts.has(color):
				parts.append("%s×%d" % [BattleCatalog.color_name(color), int(counts[color])])
		var weapon: Dictionary = BattleCatalog.weapon(main_color)
		var title: String = "四消" if combo == 1 else "四消连击 ×%d" % combo
		var log_text: String = "%s！消除 %s（%d 格 + 主角）→ 装备【%s】，能量 +%d（现在 %d）" % [
			title, "、".join(parts), cleared, String(weapon.get("name", main_color)), gain, model.energy,
		]
		if not penalty_cells.is_empty():
			var status_name: String = String(BattleCatalog.status(BattleModel.PENALTY_STATUS_ID).get("name", BattleModel.PENALTY_STATUS_ID))
			log_text += "；污染色块 ×%d 不产能量，【%s】+%d 回合（现在 %d）" % [
				penalty_cells.size(), status_name, int(status_added.get(BattleModel.PENALTY_STATUS_ID, 0)),
				model.status_turns(BattleModel.PENALTY_STATUS_ID),
			]
		if not portal_cells.is_empty():
			log_text += "；传送门色块 ×%d 已开门" % portal_cells.size()
		send_event(BattleLogEvent.create(log_text, "match"))
		# 传送门：报出开了一扇门，或者这一下让一对门都打开（互通）
		for pcell: Vector2i in portal_cells:
			var partner: Vector2i = model.portal_partner(pcell)
			if partner != Vector2i(-1, -1) and model.is_portal_open(partner):
				var pid: int = model.portal_pair_id(pcell)
				if not linked_pairs.has(pid):
					linked_pairs[pid] = true
					send_event(BattleLogEvent.create("传送门已连通：%s ↔ %s，踩进去即传到对端。" % [str(pcell), str(partner)], "portal_link"))
			else:
				send_event(BattleLogEvent.create("传送门已开启：%s（对端还没开）。" % str(pcell), "portal"))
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
		event.penalty_cells = penalty_cells
		event.portal_cells = portal_cells
		event.status_added = status_added
		send_event(event)


## 从结算结果 / 事件字段里的 Variant 数组取出 Vector2i 列表（过滤类型，避免脏数据）。
func _cell_list(raw: Variant) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if raw is Array:
		for c: Variant in raw:
			if c is Vector2i:
				out.append(c as Vector2i)
	return out
