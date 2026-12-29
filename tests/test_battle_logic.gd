extends SceneTree
## 项目层回归：战斗（D2）—— 关卡加载（满铺色块）、移动与回合流转、四消（主角万能格 /
## 多色同消 / 消掉留空白格不重刷 / 引力墙向墙压紧 / 自然连击）、攻击耗能/击杀/胜负/闪避增伤、敌人意图、
## 交锋窗口判定（闪避/命中/打空）、空格弹反（耗 1 能量、仅红区内、只受能量限制）、每敌方阶段 1 次借步额度、胜利奖励、补给。
## Run: godot --headless --path . --script res://tests/test_battle_logic.gd

var _done := false
var _architectures: Array[GxArchitecture] = []


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var failures := 0
	failures += _t_setup_loads_level()
	failures += _t_move_wall_noop_and_turn_flow()
	failures += _t_four_match_wildcard_connects_two_sides()
	failures += _t_four_match_requires_straight_line()
	failures += _t_four_match_multi_color_and_player_cell_blanks()
	failures += _t_move_four_match_integration()
	failures += _t_finite_tiles_leave_blanks_without_refill()
	failures += _t_gravity_pulls_tiles_to_wall()
	failures += _t_gravity_opposite_walls_nearest_and_tie()
	failures += _t_gravity_respects_range()
	failures += _t_gravity_creates_natural_chain()
	failures += _t_gravity_walls_parse_and_block()
	failures += _t_penalty_tile_no_energy_and_drag_tax()
	failures += _t_penalty_drag_extra_turn_in_raid()
	failures += _t_portal_tiles_open_link_and_teleport()
	failures += _t_special_tiles_parse_and_validate()
	failures += _t_match_resolved_event_payload()
	failures += _t_board_match_fx_lifecycle()
	failures += _t_attack_energy_damage_kill_and_win()
	failures += _t_attack_event_and_fx_lifecycle()
	failures += _t_move_into_enemy_auto_attacks()
	failures += _t_bump_turns_facing_without_turn_cost()
	failures += _t_board_facing_arrow_follows_model_facing()
	failures += _t_enemy_aggro_range_wakes_on_approach()
	failures += _t_death_chest_is_obstacle()
	failures += _t_death_chest_on_kill_and_win_phase_search()
	failures += _t_death_chest_search_costs_turn_and_setup_clears()
	failures += _t_dodge_bonus_boosts_next_attack()
	failures += _t_window_evaluate_strict_rules()
	failures += _t_window_borrow_and_enemy_resolution()
	failures += _t_victory_grants_reward_once()
	failures += _t_setup_brings_consumables_into_loadout()
	failures += _t_loadout_caps_at_four_slots()
	failures += _t_use_consumable_heals_and_consumes_from_backpack()
	failures += _t_use_consumable_aoe_damages_all_enemies()
	failures += _t_use_consumable_invalid_slot_is_noop()
	failures += _t_flow_has_battle_scene()
	for architecture: GxArchitecture in _architectures:
		if is_instance_valid(architecture):
			architecture.deinitialize()
	GameArchitecture.reset_instance()
	GxArchitecture.clear_default()
	if failures > 0:
		print("BATTLE_LOGIC_TEST: %d failure(s)" % failures)
		quit(1)
	else:
		print("BATTLE_LOGIC_TEST: all passed")
		quit(0)
	return true


func _fail(label: String) -> int:
	print("  FAIL: %s" % label)
	return 1


func _make_architecture() -> GxArchitecture:
	var architecture := GxArchitecture.new()
	_architectures.append(architecture)
	architecture.initialize()
	architecture.register_model(BattleModel.new())
	architecture.register_model(BackpackModel.new())
	architecture.register_model(LootModel.new())
	architecture.register_model(PhoneModel.new())
	architecture.register_model(OperationsModel.new())
	architecture.register_system(BattleSystem.new())
	architecture.register_system(InventorySystem.new())
	architecture.register_system(LootSystem.new())
	return architecture


func _fresh() -> GxArchitecture:
	var architecture := _make_architecture()
	architecture.send_command(SetupBattleCommand.new("demo_room"))
	return architecture


## 在架构里的 BattleModel 上直接铺一个小盘面（墙/引力墙/三色块/污染块 B O P/门色块 1 2 3，玩家位置），不经过关卡表。
## 门色块与 SetupBattleCommand 一致：按行序两两配对（第 1、2 个一对 = pair 0）。
func _load_board(architecture: GxArchitecture, rows: Array[String], player: Vector2i) -> BattleModel:
	var model := architecture.get_model(BattleModel) as BattleModel
	var w: int = 0
	for row: String in rows:
		w = maxi(w, row.length())
	GxWriteGuard.begin()
	model.begin_level("test_board", w, rows.size())
	var portal_seq: int = 0
	for y: int in range(rows.size()):
		var row: String = rows[y]
		for x: int in range(row.length()):
			var pos := Vector2i(x, y)
			var glyph: String = row.substr(x, 1)
			if BattleModel.GRAVITY_PULL.has(glyph):
				model.add_gravity_wall(pos, glyph)
				continue
			if glyph == "#":
				model.add_wall(pos)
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
	model.set_player_pos(player)
	GxWriteGuard.end()
	return model


func _resolve_enemy_phase(architecture: GxArchitecture) -> void:
	var model := architecture.get_model(BattleModel) as BattleModel
	var guard: int = 0
	while model.phase == "enemy" and guard < 16:
		guard += 1
		var pending: Dictionary = model.next_pending_enemy()
		if pending.is_empty():
			break
		architecture.send_command(ResolveEnemyActionCommand.new(int(pending.get("id", -1)), Vector2i.ZERO))


func _t_setup_loads_level() -> int:
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	var system := architecture.get_system(BattleSystem) as BattleSystem
	if model.width != 12 or model.height != 8:
		return _fail("demo level should be 12x8")
	if model.player_pos != Vector2i(1, 6):
		return _fail("player should spawn at (1,6), got %s" % str(model.player_pos))
	if model.player_hp != 100 or model.energy != 0 or model.equipped_color != "":
		return _fail("initial player state should be hp 100 / energy 0 / no weapon")
	if model.phase != "player" or model.turn != 0:
		return _fail("battle should start in player phase on turn 0")
	if model.borrow_available or model.dodge_bonus_ready:
		return _fail("borrow / dodge bonus should start unavailable")
	if not model.is_wall(Vector2i(0, 0)):
		return _fail("border cells should be walls")
	# 除墙外铺满色块（不留空地）
	for y: int in range(model.height):
		for x: int in range(model.width):
			var pos := Vector2i(x, y)
			if model.is_wall(pos):
				continue
			if model.tile_color(pos) == "":
				return _fail("non-wall cell %s should be covered by a color tile" % str(pos))
	if model.tile_color(Vector2i(3, 2)) != "blue" or model.tile_color(Vector2i(1, 2)) != "orange" or model.tile_color(Vector2i(3, 3)) != "purple":
		return _fail("board tiles should load with their colors")
	if model.tile_color(Vector2i(1, 6)) != "blue":
		return _fail("player spawn tile (1,6) should keep its underlying color tile")
	if not system.has_any_match_potential(model):
		return _fail("demo board should contain at least one four-match spot")
	if model.enemy_count() != 2:
		return _fail("demo level should spawn 2 enemies")
	var melee: Dictionary = model.enemy_by_id(1)
	if melee.get("pos", Vector2i.ZERO) != Vector2i(9, 2):
		return _fail("melee enemy should spawn at (9,2)")
	if model.enemy_by_id(2).get("pos", Vector2i.ZERO) != Vector2i(10, 5):
		return _fail("crossbow enemy should spawn at (10,5)")
	# 触发范围：开局玩家离两个敌人都很远 → 都处于休眠（未发现玩家、意图 dormant）
	for enemy: Dictionary in model.get_enemies():
		if bool(enemy.get("alerted", true)):
			return _fail("enemies should start dormant (not alerted) while far from the player")
		if String(enemy.get("intent", {}).get("kind", "")) != "dormant":
			return _fail("dormant enemies should start with intent 'dormant', got %s" % str(enemy.get("intent", {})))
	return 0


func _t_move_wall_noop_and_turn_flow() -> int:
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	# 撞墙：无效且不消耗回合，只把朝向转到按键方向
	architecture.send_command(MovePlayerCommand.new(Vector2i(-1, 0)))
	if model.player_pos != Vector2i(1, 6) or model.turn != 0 or model.phase != "player":
		return _fail("walking into a wall must not consume a turn")
	if model.facing != Vector2i(-1, 0):
		return _fail("bumping a wall should turn facing toward it without spending a turn, got %s" % str(model.facing))
	# 向上走到 (1,5)：算 1 回合 → 敌方阶段，并补满借步额度
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, -1)))
	if model.player_pos != Vector2i(1, 5) or model.turn != 1 or model.phase != "enemy":
		return _fail("a valid move should spend 1 turn and enter the enemy phase")
	if model.facing != Vector2i(0, -1):
		return _fail("facing should follow the last move")
	if not model.borrow_available:
		return _fail("entering the enemy phase should refill the borrow budget")
	_resolve_enemy_phase(architecture)
	if model.phase != "player":
		return _fail("enemy phase should hand the turn back to the player")
	if model.borrow_available:
		return _fail("borrow budget should be cleared after the enemy phase ends")
	return 0


## 四消：主角是万能格 —— 左 2 橙 + 主角 + 右 1 橙 = 3 橙 + 1 主角 = 4，触发消除。
func _t_four_match_wildcard_connects_two_sides() -> int:
	var architecture := _make_architecture()
	var system := architecture.get_system(BattleSystem) as BattleSystem
	var rows: Array[String] = [
		"######",
		"#b#b##",
		"#oopo#",
		"#b#b##",
		"######",
	]
	var model: BattleModel = _load_board(architecture, rows, Vector2i(3, 1))
	# 玩家从 (3,1) 下到 (3,2)：同一横排左 (2,2),(1,2) 两橙 + 右 (4,2) 一橙，与主角连成横向 4 连
	var target := Vector2i(3, 2)
	var matches: Dictionary = system.find_player_matches(model, target)
	if not matches.has("orange"):
		return _fail("2 orange on the left + 1 on the right in the same row should form a horizontal four-match")
	if matches.has("blue") or matches.has("purple"):
		return _fail("only orange forms a straight 4-line through the player in this layout")
	var cells: Array = matches["orange"]
	if cells.size() != 3:
		return _fail("orange group should be 3 tiles (+ player = 4), got %d" % cells.size())
	for expected: Vector2i in [Vector2i(1, 2), Vector2i(2, 2), Vector2i(4, 2)]:
		if not cells.has(expected):
			return _fail("orange group should include %s" % str(expected))
	# 结算：清 3 个橙 + 主角格；清掉的格子原地变空白格（不重刷、不生成新色块）
	var before_count: int = model.get_charge_cells().size()
	GxWriteGuard.begin()
	var result: Dictionary = system.clear_and_settle_matches(model, matches, target)
	GxWriteGuard.end()
	if int(result.get("cleared", -1)) != 3:
		return _fail("clear should count 3 cleared color tiles (excluding the player cell), got %s" % str(result.get("cleared")))
	if String(result.get("main_color", "")) != "orange":
		return _fail("main color should be orange, got '%s'" % String(result.get("main_color", "")))
	var cleared_cells: Array = result.get("cleared_cells", [])
	if cleared_cells.size() != 4 or not cleared_cells.has(target):
		return _fail("cleared set should include the 3 tiles plus the player cell (%s)" % str(cleared_cells))
	for cell: Vector2i in cleared_cells:
		if model.tile_color(cell) != "":
			return _fail("cleared cell %s should stay a blank tile (no refill), got '%s'" % [str(cell), model.tile_color(cell)])
	if model.get_charge_cells().size() != before_count - 4:
		return _fail("clearing must not spawn any new color tile: colored %d -> %d (expected %d)" % [before_count, model.get_charge_cells().size(), before_count - 4])
	return 0


## 新规则：只认横或竖一条直线上的 4 个（主角万能格占 1 格）；十字 / L 形弯折不算，另一轴的色块不并入。
func _t_four_match_requires_straight_line() -> int:
	var architecture := _make_architecture()
	var system := architecture.get_system(BattleSystem) as BattleSystem
	var cross: Array[String] = [
		"#####",
		"##o##",
		"#o?o#",
		"##o##",
		"#####",
	]
	var model: BattleModel = _load_board(architecture, cross, Vector2i(2, 2))
	var matches: Dictionary = system.find_player_matches(model, Vector2i(2, 2))
	if not matches.is_empty():
		return _fail("a cross around the player must not match under straight-line rules, got %s" % str(matches.keys()))
	var vertical: Array[String] = [
		"#####",
		"##b##",
		"#obo#",
		"##b##",
		"##b##",
		"#####",
	]
	model = _load_board(architecture, vertical, Vector2i(2, 2))
	matches = system.find_player_matches(model, Vector2i(2, 2))
	if not matches.has("blue"):
		return _fail("1 blue above + 2 blue below the player should form a vertical four-match")
	if matches.has("orange"):
		return _fail("orange tiles on the sides must not join a vertical match")
	var cells: Array = matches["blue"]
	if cells.size() != 3:
		return _fail("vertical line should be exactly 3 blue tiles (+ player = 4), got %d (%s)" % [cells.size(), str(cells)])
	for expected: Vector2i in [Vector2i(2, 1), Vector2i(2, 3), Vector2i(2, 4)]:
		if not cells.has(expected):
			return _fail("blue line cells should include %s, got %s" % [str(expected), str(cells)])
	return 0


## 多色同时满足 → 一起消（横向一条 + 竖向一条各自成 4 连）；清掉后都留空白格，不生成新色块；并列时主色按 蓝 > 橙 > 紫。
func _t_four_match_multi_color_and_player_cell_blanks() -> int:
	var architecture := _make_architecture()
	var system := architecture.get_system(BattleSystem) as BattleSystem
	var rows: Array[String] = [
		"#######",
		"###b###",
		"#oopo##",
		"###b###",
		"###b###",
		"#######",
	]
	var model: BattleModel = _load_board(architecture, rows, Vector2i(2, 2))
	var target := Vector2i(3, 2)
	var matches: Dictionary = system.find_player_matches(model, target)
	if not matches.has("orange") or not matches.has("blue"):
		return _fail("horizontal orange line + vertical blue line through the player should both reach 4, got %s" % str(matches.keys()))
	if matches.has("purple"):
		return _fail("purple should not match here (player cell color is ignored)")
	var before_count: int = model.get_charge_cells().size()
	GxWriteGuard.begin()
	var result: Dictionary = system.clear_and_settle_matches(model, matches, target)
	GxWriteGuard.end()
	if int(result.get("cleared", -1)) != 6:
		return _fail("both colors should clear together (3 + 3 = 6 tiles), got %s" % str(result.get("cleared")))
	var counts: Dictionary = result.get("color_counts", {})
	if int(counts.get("orange", -1)) != 3 or int(counts.get("blue", -1)) != 3:
		return _fail("color_counts should record both colors as 3, got %s" % str(counts))
	if String(result.get("main_color", "")) != "blue":
		return _fail("tie should resolve to blue (COLOR_ORDER priority), got '%s'" % String(result.get("main_color", "")))
	var cleared_cells: Array = result.get("cleared_cells", [])
	if cleared_cells.size() != 7 or not cleared_cells.has(target):
		return _fail("cleared set should be 6 tiles + player cell = 7, got %d" % cleared_cells.size())
	var removed_colored: int = 0
	for cell: Vector2i in cleared_cells:
		if String(result.get("before_colors", {}).get(cell, "")) != "":
			removed_colored += 1
		if model.tile_color(cell) != "":
			return _fail("cleared cell %s should become a blank tile, got '%s'" % [str(cell), model.tile_color(cell)])
	if model.get_charge_cells().size() != before_count - removed_colored:
		return _fail("clearing must not spawn new color tiles (%d -> %d, removed %d)" % [before_count, model.get_charge_cells().size(), removed_colored])
	return 0


## 移动触发四消的完整 Command 链：装备主色武器、加能量、清掉可消组并保底有解。
func _t_move_four_match_integration() -> int:
	var architecture := _make_architecture()
	var rows: Array[String] = [
		"######",
		"#b#b##",
		"#oopo#",
		"#b#b##",
		"######",
	]
	var model: BattleModel = _load_board(architecture, rows, Vector2i(3, 1))
	var system := architecture.get_system(BattleSystem) as BattleSystem
	model.rng.seed = 20261228
	var logs: Array[String] = []
	var handler := func(event: BattleLogEvent) -> void:
		logs.append(event.text)
	architecture.register_event(BattleLogEvent, handler)
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, 1)))
	architecture.unregister_event(BattleLogEvent, handler)
	if model.player_pos != Vector2i(3, 2):
		return _fail("player should move down to (3,2), got %s" % str(model.player_pos))
	if model.turn != 1 or model.phase != "enemy":
		return _fail("a match move should still spend 1 turn and enter the enemy phase")
	if model.energy < 3:
		return _fail("a four-match should grant at least 3 energy, got %d" % model.energy)
	if model.equipped_color == "":
		return _fail("a four-match should equip a weapon")
	var has_match_log: bool = false
	var first_log_hammer: bool = false
	for i: int in range(logs.size()):
		var line: String = logs[i]
		if line.contains("四消"):
			has_match_log = true
			if i == 0 and line.contains("战锤"):
				first_log_hammer = true
	if not has_match_log:
		return _fail("move should log a 四消 event, got %s" % str(logs))
	if not first_log_hammer:
		return _fail("first match should clear orange and equip the hammer (战锤), logs: %s" % str(logs))
	if system.find_player_matches(model, model.player_pos).is_empty() != true:
		return _fail("after the cascade loop finishes, no four-match should remain at the player's cell")
	# 被清掉的格子留空白格（这张盘没有引力墙，所以原地都是空白）
	for cell: Vector2i in [Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2)]:
		if model.tile_color(cell) != "":
			return _fail("cleared cell %s should be a blank tile, got '%s'" % [str(cell), model.tile_color(cell)])
	return 0


## 有限色块：消掉的格子留空白格（可走、无颜色、不参与四消），不再随机生成新色块。
func _t_finite_tiles_leave_blanks_without_refill() -> int:
	var architecture := _make_architecture()
	var system := architecture.get_system(BattleSystem) as BattleSystem
	var rows: Array[String] = [
		"#######",
		"###b###",
		"#oopo##",
		"###b###",
		"###b###",
		"#######",
	]
	var model: BattleModel = _load_board(architecture, rows, Vector2i(2, 2))
	var target := Vector2i(3, 2)
	var matches: Dictionary = system.find_player_matches(model, target)
	if not matches.has("orange") or not matches.has("blue"):
		return _fail("setup should match orange horizontally and blue vertically, got %s" % str(matches.keys()))
	var before_count: int = model.get_charge_cells().size()
	GxWriteGuard.begin()
	var result: Dictionary = system.clear_and_settle_matches(model, matches, target)
	GxWriteGuard.end()
	var cleared_cells: Array = result.get("cleared_cells", [])
	for cell: Vector2i in cleared_cells:
		if model.tile_color(cell) != "":
			return _fail("cleared cell %s must stay blank, got '%s'" % [str(cell), model.tile_color(cell)])
		# 空白格可走
		if not system.is_free_cell(model, cell) and cell != model.player_pos:
			return _fail("blank cleared cell %s should be walkable" % str(cell))
	# 没有任何新色块出现：剩下的带色格 = 原来的色块减去被清掉的带色格
	var removed_colored: int = 0
	var before_colors: Dictionary = result.get("before_colors", {})
	for cell: Vector2i in cleared_cells:
		if String(before_colors.get(cell, "")) != "":
			removed_colored += 1
	if model.get_charge_cells().size() != before_count - removed_colored:
		return _fail("no new color tiles should spawn after a clear: %d -> %d (removed %d colored)" % [before_count, model.get_charge_cells().size(), removed_colored])
	# 空白格不参与四消：把主角放到空白格上不应该凭空凑出四消
	for cell: Vector2i in cleared_cells:
		if cell == target:
			continue
		GxWriteGuard.begin()
		model.set_player_pos(cell)
		GxWriteGuard.end()
		if not system.find_player_matches(model, cell).is_empty():
			return _fail("blank cell %s must not form a four-match" % str(cell))
	return 0


## 引力结算基础：下方 v 墙把同列色块向下压紧（空隙留在远离墙的上方）；左侧 < 墙把同行色块向左压紧。
func _t_gravity_pulls_tiles_to_wall() -> int:
	var architecture := _make_architecture()
	var system := architecture.get_system(BattleSystem) as BattleSystem
	# 1) 向下：b 在 (1,1)，p 在 (1,3)，(1,2) 空，(1,4) 是 v 墙 → p 贴墙不动，b 滑到 (1,2) 紧挨 p
	var rows: Array[String] = [
		"#####",
		"#b.##",
		"#..##",
		"#p.##",
		"#v.##",
		"#####",
	]
	var model: BattleModel = _load_board(architecture, rows, Vector2i(2, 1))
	GxWriteGuard.begin()
	var settled: Dictionary = system.settle_gravity(model)
	GxWriteGuard.end()
	if model.tile_color(Vector2i(1, 2)) != "blue" or model.tile_color(Vector2i(1, 1)) != "":
		return _fail("v wall should pull the blue tile down into (1,2); got (1,1)='%s' (1,2)='%s'" % [model.tile_color(Vector2i(1, 1)), model.tile_color(Vector2i(1, 2))])
	if model.tile_color(Vector2i(1, 3)) != "purple":
		return _fail("the purple tile already next to the wall should stay at (1,3)")
	var moves: Array = settled.get("moves", [])
	if moves.size() != 1:
		return _fail("only the blue tile should move, got %d move(s): %s" % [moves.size(), str(moves)])
	if moves[0].get("from", Vector2i.ZERO) != Vector2i(1, 1) or moves[0].get("to", Vector2i.ZERO) != Vector2i(1, 2) or String(moves[0].get("color", "")) != "blue":
		return _fail("move record should be (1,1)->(1,2) blue, got %s" % str(moves[0]))
	if model.tile_color(Vector2i(2, 1)) != "" or model.tile_color(Vector2i(2, 3)) != "":
		return _fail("other columns must not be affected by a wall in column 1")
	# 2) 向左：< 墙在 (1,1) 左侧，行内 b 在 (2,1)（贴墙），p 在 (4,1)，(3,1) 空 → p 滑到 (3,1)
	rows = [
		"######",
		"#<b.p#",
		"#....#",
		"######",
	]
	model = _load_board(architecture, rows, Vector2i(1, 2))
	GxWriteGuard.begin()
	system.settle_gravity(model)
	GxWriteGuard.end()
	if model.tile_color(Vector2i(2, 1)) != "blue":
		return _fail("blue next to the < wall should stay at (2,1)")
	if model.tile_color(Vector2i(3, 1)) != "purple" or model.tile_color(Vector2i(4, 1)) != "":
		return _fail("< wall should pull the purple tile left into (3,1); got (3,1)='%s' (4,1)='%s'" % [model.tile_color(Vector2i(3, 1)), model.tile_color(Vector2i(4, 1))])
	return 0


## 同一行左右两侧都有引力墙：离哪边近往哪边滑，距离相等不动。
func _t_gravity_opposite_walls_nearest_and_tie() -> int:
	var architecture := _make_architecture()
	var system := architecture.get_system(BattleSystem) as BattleSystem
	# 9 宽：x1 是 < 墙，x7 是 > 墙，中间 x2..x6 五个格，正中间 x4 到两墙距离都是 3
	var rows: Array[String] = [
		"#########",
		"#<...o.>#",
		"#<..b..>#",
		"#<.p...>#",
		"#########",
	]
	var model: BattleModel = _load_board(architecture, rows, Vector2i(4, 3))
	GxWriteGuard.begin()
	var settled: Dictionary = system.settle_gravity(model)
	GxWriteGuard.end()
	# 行 1：o 在 x5 → 离右墙近 → 滑到 x6 贴墙
	if model.tile_color(Vector2i(6, 1)) != "orange" or model.tile_color(Vector2i(5, 1)) != "":
		return _fail("orange at (5,1) is nearer the right wall and should slide to (6,1); got (5,1)='%s' (6,1)='%s'" % [model.tile_color(Vector2i(5, 1)), model.tile_color(Vector2i(6, 1))])
	# 行 2：b 在正中 x4 → 到两墙等距 → 不动
	if model.tile_color(Vector2i(4, 2)) != "blue":
		return _fail("equidistant tile at (4,2) must not move, got '%s'" % model.tile_color(Vector2i(4, 2)))
	# 行 3：p 在 x3 → 离左墙近 → 滑到 x2 贴墙
	if model.tile_color(Vector2i(2, 3)) != "purple" or model.tile_color(Vector2i(3, 3)) != "":
		return _fail("purple at (3,3) is nearer the left wall and should slide to (2,3); got (2,3)='%s' (3,3)='%s'" % [model.tile_color(Vector2i(2, 3)), model.tile_color(Vector2i(3, 3))])
	var moved_cells: Array[String] = []
	for m: Dictionary in settled.get("moves", []):
		moved_cells.append("%s->%s" % [str(m.get("from", Vector2i.ZERO)), str(m.get("to", Vector2i.ZERO))])
	if moved_cells.has("(4, 2)->(4, 2)") or moved_cells.size() != 2:
		return _fail("only orange and purple should move (2 moves), got %s" % str(moved_cells))
	return 0


## 引力墙作用范围：只吸距离 ≤ GRAVITY_RANGE（10 格）的色块，更远的原地不动。
func _t_gravity_respects_range() -> int:
	var architecture := _make_architecture()
	var system := architecture.get_system(BattleSystem) as BattleSystem
	if BattleSystem.GRAVITY_RANGE != 10:
		return _fail("gravity range should be 10, got %d" % BattleSystem.GRAVITY_RANGE)
	# 高 14：底行 y13 是 v 墙；o 在 y3（距离 10，会被吸到底部 y12），b 在 y1（距离 12，超出范围不动）
	var rows: Array[String] = [
		"###",
		"#b#",
		"#.#",
		"#o#",
		"#.#",
		"#.#",
		"#.#",
		"#.#",
		"#.#",
		"#.#",
		"#.#",
		"#.#",
		"#.#",
		"#v#",
	]
	var model: BattleModel = _load_board(architecture, rows, Vector2i(1, 2))
	GxWriteGuard.begin()
	system.settle_gravity(model)
	GxWriteGuard.end()
	if model.tile_color(Vector2i(1, 12)) != "orange" or model.tile_color(Vector2i(1, 3)) != "":
		return _fail("orange at distance 10 from the v wall should be pulled to (1,12); got (1,3)='%s' (1,12)='%s'" % [model.tile_color(Vector2i(1, 3)), model.tile_color(Vector2i(1, 12))])
	if model.tile_color(Vector2i(1, 1)) != "blue":
		return _fail("blue at distance 12 exceeds the 10-cell range and must stay at (1,1), got '%s'" % model.tile_color(Vector2i(1, 1)))
	return 0


## 自然连击：消除 + 引力滑落之后，主角脚下若自然又成四连就继续消（不掷概率、无保底）；没有就结束。
func _t_gravity_creates_natural_chain() -> int:
	var rows: Array[String] = [
		"#######",
		"##o####",
		"#bpb.b>",
		"##o####",
		"##o####",
		"#######",
	]
	# 第一步：竖向 3 橙 + 主角（2,2）→ 清掉；随后同一行的 > 墙把 3 个蓝块向右压紧，自然凑成横向四连 → 第二步消蓝
	for seed_value: int in range(1, 6):
		var architecture := _make_architecture()
		var model: BattleModel = _load_board(architecture, rows, Vector2i(2, 1))
		model.rng.seed = seed_value
		var events: Array[MatchResolvedEvent] = []
		var handler := func(event: MatchResolvedEvent) -> void:
			events.append(event)
		architecture.register_event(MatchResolvedEvent, handler)
		architecture.send_command(MovePlayerCommand.new(Vector2i(0, 1)))
		architecture.unregister_event(MatchResolvedEvent, handler)
		if events.size() != 2:
			return _fail("gravity should naturally create a second match (2 combos), got %d (seed %d)" % [events.size(), seed_value])
		if events[0].combo != 1 or events[0].main_color != "orange" or events[1].combo != 2 or events[1].main_color != "blue":
			return _fail("chain should be combo1 orange -> combo2 blue, got %s -> %s (seed %d)" % [events[0].main_color, events[1].main_color, seed_value])
		if events[0].moves.is_empty():
			return _fail("first match should report gravity moves in the event")
		if model.energy != 6:
			return _fail("two 3-tile clears should grant 6 energy, got %d (seed %d)" % [model.energy, seed_value])
		var system := architecture.get_system(BattleSystem) as BattleSystem
		if not system.find_player_matches(model, model.player_pos).is_empty():
			return _fail("no match should remain at the player's cell after the chain ends")
		if events.size() > MovePlayerCommand.MAX_CHAIN:
			return _fail("chain must be capped at MAX_CHAIN=%d" % MovePlayerCommand.MAX_CHAIN)
	return 0


## 地形里的引力墙字符：RaidRoom 校验接受 v ^ < > 并当作墙（不可站立）；SetupBattleCommand 会把它登记成引力墙。
func _t_gravity_walls_parse_and_block() -> int:
	var room := (load("res://core/data/relay.tres") as RaidRoom).duplicate(true) as RaidRoom
	if not room.problem().is_empty():
		return _fail("relay with gravity walls should be a valid room: %s" % room.problem())
	var broken := room.duplicate(true) as RaidRoom
	broken.terrain = broken.terrain.replace("v", "x")
	if broken.problem().is_empty():
		return _fail("RaidRoom.problem must reject unknown terrain symbols like 'x'")
	var architecture := _make_architecture()
	architecture.send_command(SetupBattleCommand.new("gravity_room", room))
	var model := architecture.get_model(BattleModel) as BattleModel
	var system := architecture.get_system(BattleSystem) as BattleSystem
	if not model.is_gravity_wall(Vector2i(2, 7)):
		return _fail("relay bottom border x=2 should be registered as a gravity wall")
	if model.gravity_kind(Vector2i(2, 7)) != "v" or model.gravity_pull(Vector2i(2, 7)) != Vector2i(0, 1):
		return _fail("gravity wall at (2,7) should be kind 'v' pulling down, got kind='%s' pull=%s" % [model.gravity_kind(Vector2i(2, 7)), str(model.gravity_pull(Vector2i(2, 7)))])
	if not model.is_wall(Vector2i(2, 7)):
		return _fail("a gravity wall must also count as a wall")
	if system.is_free_cell(model, Vector2i(2, 7)):
		return _fail("player must not be able to stand on a gravity wall")
	if model.tile_color(Vector2i(2, 7)) != "":
		return _fail("a gravity wall cell must not hold a color tile")
	# 边界外沿的其它方向字符也要能读到
	if model.gravity_kind(Vector2i(0, 3)) != "<" or model.gravity_kind(Vector2i(11, 2)) != ">":
		return _fail("relay left/right border gravity walls should load as '<' and '>', got '%s' / '%s'" % [model.gravity_kind(Vector2i(0, 3)), model.gravity_kind(Vector2i(11, 2))])
	var gravity_cells: Dictionary = model.get_gravity_cells()
	if gravity_cells.size() != 8:
		return _fail("relay should have 8 gravity walls (4 bottom + 2 left + 2 right), got %d" % gravity_cells.size())
	return 0


## 非探索（demo）流程里一步走后会进入敌方阶段且没有敌人可结算：把阶段拨回 player 以便测试连续走位（仅测试用）。
func _next_player_phase(model: BattleModel) -> void:
	GxWriteGuard.begin()
	model.set_phase("player")
	GxWriteGuard.end()


## 污染（惩罚）色块：被四消清掉的那格不产能量，并给玩家挂「滞重」（之后 2 次行动内每次移动额外耗 1 回合）。
func _t_penalty_tile_no_energy_and_drag_tax() -> int:
	var architecture := _make_architecture()
	var rows: Array[String] = [
		"######",
		"#b#b##",
		"#oOpo#",
		"#b#b##",
		"######",
	]
	var model: BattleModel = _load_board(architecture, rows, Vector2i(3, 1))
	if model.tile_color(Vector2i(2, 2)) != "orange" or not model.is_penalty_tile(Vector2i(2, 2)):
		return _fail("(2,2) should load as an orange penalty tile")
	if model.has_status(BattleModel.PENALTY_STATUS_ID):
		return _fail("player should start without the penalty status")
	var events: Array[MatchResolvedEvent] = []
	var handler := func(event: MatchResolvedEvent) -> void:
		events.append(event)
	architecture.register_event(MatchResolvedEvent, handler)
	# (3,1) 下到 (3,2)：横向 3 橙（其中 (2,2) 是污染块）+ 主角 = 四消
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, 1)))
	if events.is_empty():
		return _fail("clearing a line that contains a penalty tile should emit MatchResolvedEvent")
	var first: MatchResolvedEvent = events[0]
	if first.cleared_tiles != 3:
		return _fail("3 orange tiles (incl. 1 penalty) should be cleared, got %d" % first.cleared_tiles)
	if first.energy_gained != 2 or model.energy != 2:
		return _fail("penalty tile must not grant energy: expected +2 for 2 normal tiles, got gained=%d energy=%d" % [first.energy_gained, model.energy])
	if first.penalty_cells != [Vector2i(2, 2)]:
		return _fail("event.penalty_cells should list (2,2), got %s" % str(first.penalty_cells))
	if int(first.status_added.get(BattleModel.PENALTY_STATUS_ID, 0)) != BattleModel.PENALTY_STATUS_TURNS:
		return _fail("event.status_added should add %d drag turns, got %s" % [BattleModel.PENALTY_STATUS_TURNS, str(first.status_added)])
	if not model.has_status(BattleModel.PENALTY_STATUS_ID) or model.status_turns(BattleModel.PENALTY_STATUS_ID) != 2:
		return _fail("clearing 1 penalty tile should apply drag for 2 actions, got %s" % str(model.statuses))
	if model.is_penalty_tile(Vector2i(2, 2)):
		return _fail("penalty marker should be removed after the tile is cleared")
	if model.turn != 1 or model.player_pos != Vector2i(3, 2):
		return _fail("the triggering move itself should still cost 1 turn: pos=%s turn=%d" % [str(model.player_pos), model.turn])
	# 第 2 步（移动开始时带滞重）：移动到 (3,3)，本步耗 2 回合
	_next_player_phase(model)
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, 1)))
	if model.player_pos != Vector2i(3, 3) or model.turn != 3:
		return _fail("a move under drag should cost 2 turns: pos=%s turn=%d (expected (3,3) / 3)" % [str(model.player_pos), model.turn])
	if model.status_turns(BattleModel.PENALTY_STATUS_ID) != 1:
		return _fail("drag should tick down to 1 after the next action, got %d" % model.status_turns(BattleModel.PENALTY_STATUS_ID))
	# 第 3 步（仍带滞重）：回 (3,2)，再耗 2 回合，状态到期
	_next_player_phase(model)
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, -1)))
	if model.player_pos != Vector2i(3, 2) or model.turn != 5:
		return _fail("second drag-taxed move should cost 2 turns: pos=%s turn=%d (expected (3,2) / 5)" % [str(model.player_pos), model.turn])
	if model.has_status(BattleModel.PENALTY_STATUS_ID):
		return _fail("drag should expire after 2 actions, got %s" % str(model.statuses))
	# 第 4 步（状态已过期）：只耗 1 回合
	_next_player_phase(model)
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, 1)))
	if model.player_pos != Vector2i(3, 3) or model.turn != 6:
		return _fail("after drag expires a move should cost 1 turn again: pos=%s turn=%d (expected (3,3) / 6)" % [str(model.player_pos), model.turn])
	architecture.unregister_event(MatchResolvedEvent, handler)
	# 叠加上限：连续清多格 / 多次触发不会超过 STATUS_MAX_TURNS
	GxWriteGuard.begin()
	model.add_status(BattleModel.PENALTY_STATUS_ID, 99)
	GxWriteGuard.end()
	if model.status_turns(BattleModel.PENALTY_STATUS_ID) != BattleModel.STATUS_MAX_TURNS:
		return _fail("status stacking should cap at STATUS_MAX_TURNS=%d, got %d" % [BattleModel.STATUS_MAX_TURNS, model.status_turns(BattleModel.PENALTY_STATUS_ID)])
	return 0


## 探索流程（in_raid）里「滞重」的加价走 AdvanceRaidCommand(extra_turns) 这条路：每步 +1 回合，2 次行动后到期恢复 1 回合。
func _t_penalty_drag_extra_turn_in_raid() -> int:
	var architecture := _make_architecture()
	var rows: Array[String] = [
		"##########",
		"#oOoo....#",
		"#####.####",
		"##########",
		"########.#",
	]
	var model: BattleModel = _load_board(architecture, rows, Vector2i(5, 2))
	GxWriteGuard.begin()
	model.turn_limit = 40
	model.exit_cell = Vector2i(1, 1)
	model.exit_required = 3
	model.add_enemy("melee", Vector2i(8, 4), 80, 2)
	model.set_phase("player")
	GxWriteGuard.end()
	if not model.in_raid():
		return _fail("test board should be in raid mode (turn_limit > 0)")
	# 上到 (5,1) 触发橙色四消（4 橙，其中 (2,1) 是污染块）
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, -1)))
	_resolve_enemy_phase(architecture)
	if model.player_pos != Vector2i(5, 1) or model.turn != 1 or model.energy != 3:
		return _fail("opening penalty match should be pos (5,1) / turn 1 / energy 3, got %s / %d / %d" % [str(model.player_pos), model.turn, model.energy])
	if model.status_turns(BattleModel.PENALTY_STATUS_ID) != 2:
		return _fail("drag should be 2 after the triggering move, got %s" % str(model.statuses))
	# 第 2 步（滞重）：右到 (6,1)，耗 2 回合，状态 2 → 1
	architecture.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	_resolve_enemy_phase(architecture)
	if model.turn != 3 or model.player_pos != Vector2i(6, 1) or model.status_turns(BattleModel.PENALTY_STATUS_ID) != 1:
		return _fail("drag move #1 should reach (6,1) at turn 3 with drag 1, got %s turn %d drag %d" % [str(model.player_pos), model.turn, model.status_turns(BattleModel.PENALTY_STATUS_ID)])
	# 第 3 步（滞重）：右到 (7,1)，耗 2 回合，状态到期
	architecture.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	_resolve_enemy_phase(architecture)
	if model.turn != 5 or model.player_pos != Vector2i(7, 1) or model.has_status(BattleModel.PENALTY_STATUS_ID):
		return _fail("drag move #2 should reach (7,1) at turn 5 and expire, got %s turn %d statuses %s" % [str(model.player_pos), model.turn, str(model.statuses)])
	# 第 4 步（已恢复）：右到 (8,1)，只耗 1 回合
	architecture.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	_resolve_enemy_phase(architecture)
	if model.turn != 6 or model.player_pos != Vector2i(8, 1):
		return _fail("move after drag expires should cost 1 turn: pos=%s turn=%d (expected (8,1) / 6)" % [str(model.player_pos), model.turn])
	return 0


## 传送门色块：一对门色块分别被四消清掉后原地开门，一对都打开才互通；踩进连通的门在一次行动内传到对端；
## 单边打开不传、对端被敌人占着不传（停在门格上）；引力滑落时污染 / 未打开的门标记跟着色块一起走。
func _t_portal_tiles_open_link_and_teleport() -> int:
	var rows: Array[String] = [
		"#########",
		"#b1bbp###",
		"#####b###",
		"#o2oop###",
		"#####b###",
		"#########",
	]
	var architecture := _make_architecture()
	var model: BattleModel = _load_board(architecture, rows, Vector2i(5, 4))
	var system := architecture.get_system(BattleSystem) as BattleSystem
	if model.portal_pair_id(Vector2i(2, 3)) != 0 or model.portal_pair_id(Vector2i(2, 1)) != 0 or model.portal_partner(Vector2i(2, 3)) != Vector2i(2, 1):
		return _fail("portal tiles (2,3) and (2,1) should be pair 0 (reading order)")
	var events: Array[MatchResolvedEvent] = []
	var kinds: Array[String] = []
	var ev_handler := func(event: MatchResolvedEvent) -> void:
		events.append(event)
	var log_handler := func(event: BattleLogEvent) -> void:
		kinds.append(event.kind)
	architecture.register_event(MatchResolvedEvent, ev_handler)
	architecture.register_event(BattleLogEvent, log_handler)
	# 1) 上到 (5,3) 清掉橙色一排 → (2,3) 的门打开（单边）
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, -1)))
	if not model.is_portal_open(Vector2i(2, 3)) or model.is_portal_open(Vector2i(2, 1)):
		return _fail("clearing the orange line should open only the portal at (2,3)")
	if model.portal_ready(Vector2i(2, 3)) or system.portal_destination(model, Vector2i(2, 3)) != Vector2i(-1, -1):
		return _fail("a lone open portal must not teleport before its partner opens")
	if events.is_empty() or not events[events.size() - 1].portal_cells.has(Vector2i(2, 3)):
		return _fail("MatchResolvedEvent.portal_cells should include the opened portal tile (2,3)")
	if events[events.size() - 1].penalty_cells.size() != 0:
		return _fail("clearing a portal tile must not report penalty cells")
	# 2) 单边打开时踩进去：不传送，停在门格上
	GxWriteGuard.begin()
	model.set_player_pos(Vector2i(3, 3))
	model.set_phase("player")
	GxWriteGuard.end()
	architecture.send_command(MovePlayerCommand.new(Vector2i(-1, 0)))
	if model.player_pos != Vector2i(2, 3):
		return _fail("stepping onto a lone open portal should keep the player at (2,3), got %s" % str(model.player_pos))
	# 3) 到 (5,1) 清掉蓝色一排 → (2,1) 的门打开，一对门连通
	_next_player_phase(model)
	GxWriteGuard.begin()
	model.set_player_pos(Vector2i(5, 2))
	GxWriteGuard.end()
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, -1)))
	if not model.is_portal_open(Vector2i(2, 1)) or not model.portal_ready(Vector2i(2, 1)) or not model.portal_ready(Vector2i(2, 3)):
		return _fail("both portals should be open and linked, open=%s/%s" % [str(model.is_portal_open(Vector2i(2, 1))), str(model.is_portal_open(Vector2i(2, 3)))])
	if model.portal_destination(Vector2i(2, 1)) != Vector2i(2, 3) or model.portal_destination(Vector2i(2, 3)) != Vector2i(2, 1):
		return _fail("linked portals should point at each other")
	if not kinds.has("portal_link"):
		return _fail("opening the second portal should log a portal_link event, kinds=%s" % str(kinds))
	if events.is_empty() or not events[events.size() - 1].portal_cells.has(Vector2i(2, 1)):
		return _fail("MatchResolvedEvent.portal_cells should include the opened portal tile (2,1)")
	# 4) 踩进 (2,1)：一次行动内传到对端 (2,3)，只耗 1 回合
	_next_player_phase(model)
	architecture.send_command(MovePlayerCommand.new(Vector2i(-1, 0)))
	_next_player_phase(model)
	architecture.send_command(MovePlayerCommand.new(Vector2i(-1, 0)))
	if model.player_pos != Vector2i(3, 1):
		return _fail("player should walk to (3,1) before the teleport step, got %s" % str(model.player_pos))
	_next_player_phase(model)
	var turn_before: int = model.turn
	architecture.send_command(MovePlayerCommand.new(Vector2i(-1, 0)))
	if model.player_pos != Vector2i(2, 3):
		return _fail("stepping into a linked portal at (2,1) should teleport the player to (2,3), got %s" % str(model.player_pos))
	if model.turn != turn_before + 1:
		return _fail("teleport is part of the same move: turn should increase by 1, was %d now %d" % [turn_before, model.turn])
	if not kinds.has("portal"):
		return _fail("teleport should log a portal event, kinds=%s" % str(kinds))
	# 5) 对端被敌人占着：不传送，停在入口门格上
	var arch2 := _make_architecture()
	var model2: BattleModel = _load_board(arch2, rows, Vector2i(3, 1))
	var system2 := arch2.get_system(BattleSystem) as BattleSystem
	GxWriteGuard.begin()
	model2.open_portal(Vector2i(2, 1))
	model2.open_portal(Vector2i(2, 3))
	model2.add_enemy("melee", Vector2i(2, 3), 30, 2)
	GxWriteGuard.end()
	if system2.portal_destination(model2, Vector2i(2, 1)) != Vector2i(-1, -1):
		return _fail("a portal whose partner is occupied by an enemy must not teleport")
	arch2.send_command(MovePlayerCommand.new(Vector2i(-1, 0)))
	if model2.player_pos != Vector2i(2, 1) or model2.turn != 1:
		return _fail("blocked teleport should leave the player on the entry portal at (2,1) after 1 turn, got %s turn %d" % [str(model2.player_pos), model2.turn])
	# 6) 引力滑落：污染标记 / 未打开的门标记跟着色块一起滑到新格
	var arch3 := _make_architecture()
	var model3: BattleModel = _load_board(arch3, [
		"######",
		"#1#P##",
		"#.#.##",
		"#b#b##",
		"#v#v##",
	], Vector2i(2, 2))
	var system3 := arch3.get_system(BattleSystem) as BattleSystem
	GxWriteGuard.begin()
	system3.settle_gravity(model3)
	GxWriteGuard.end()
	if not model3.is_portal_tile(Vector2i(1, 2)) or model3.is_portal_tile(Vector2i(1, 1)) or model3.tile_color(Vector2i(1, 2)) != "blue" or model3.portal_pair_id(Vector2i(1, 2)) != 0:
		return _fail("portal tile marker should slide with its tile from (1,1) to (1,2)")
	if not model3.is_penalty_tile(Vector2i(3, 2)) or model3.is_penalty_tile(Vector2i(3, 1)) or model3.tile_color(Vector2i(3, 2)) != "purple":
		return _fail("penalty marker should slide with its tile from (3,1) to (3,2)")
	return 0


## 三张图（北岭/沉雾/潮汐）都铺了传送门与污染色块：RaidRoom 校验通过、SetupBattleCommand 正确解析；
## 并校验「传送门必须成对」「特殊色块不能压在出生点/点位」。
func _t_special_tiles_parse_and_validate() -> int:
	var expected := {
		"relay": {"portals": [Vector2i(10, 3), Vector2i(8, 6)], "penalties": [Vector2i(4, 6), Vector2i(8, 5)]},
		"basin": {"portals": [Vector2i(37, 3), Vector2i(7, 19)], "penalties": [Vector2i(22, 6), Vector2i(4, 15), Vector2i(33, 18), Vector2i(36, 22), Vector2i(5, 26)]},
		"tidal": {"portals": [Vector2i(55, 19), Vector2i(8, 27)], "penalties": [Vector2i(10, 28), Vector2i(22, 29), Vector2i(28, 30), Vector2i(38, 25), Vector2i(42, 20)]},
	}
	for key: String in expected.keys():
		var room := (load("res://core/data/%s.tres" % key) as RaidRoom).duplicate(true) as RaidRoom
		if not room.problem().is_empty():
			return _fail("%s with penalty/portal tiles should be valid: %s" % [key, room.problem()])
		var architecture := _make_architecture()
		architecture.send_command(SetupBattleCommand.new(key, room))
		var model := architecture.get_model(BattleModel) as BattleModel
		var portals: Array[Dictionary] = model.get_portals()
		if portals.size() != 2:
			return _fail("%s should load 2 portal tiles, got %d" % [key, portals.size()])
		for portal: Dictionary in portals:
			if int(portal.get("pair", -1)) != 0 or bool(portal.get("open", true)):
				return _fail("%s portal %s should be closed and in pair 0, got %s" % [key, str(portal.get("pos", Vector2i.ZERO)), str(portal)])
		var p0: Vector2i = expected[key]["portals"][0]
		var p1: Vector2i = expected[key]["portals"][1]
		if model.portal_partner(p0) != p1 or model.tile_color(p0) == "" or model.tile_color(p1) == "":
			return _fail("%s portal tiles %s/%s should be paired and still carry a color tile until cleared" % [key, str(p0), str(p1)])
		var penalties: Array = expected[key]["penalties"]
		if model.get_penalty_cells().size() != penalties.size():
			return _fail("%s should load %d penalty tiles, got %d" % [key, penalties.size(), model.get_penalty_cells().size()])
		for cell: Vector2i in penalties:
			if not model.is_penalty_tile(cell) or model.tile_color(cell) == "":
				return _fail("%s cell %s should be a colored penalty tile" % [key, str(cell)])
	# 北岭教学图：门块在原色三连里（(8,6) 紫、 (10,3) 橙），污染块保留原色（消掉前照常参与四消）
	var relay_room := (load("res://core/data/relay.tres") as RaidRoom).duplicate(true) as RaidRoom
	var relay_arch := _make_architecture()
	relay_arch.send_command(SetupBattleCommand.new("relay", relay_room))
	var relay := relay_arch.get_model(BattleModel) as BattleModel
	if relay.tile_color(Vector2i(10, 3)) != "orange" or relay.tile_color(Vector2i(8, 6)) != "purple":
		return _fail("relay portal tiles should keep their colors: (10,3)=orange, (8,6)=purple")
	if relay.tile_color(Vector2i(4, 6)) != "orange" or relay.tile_color(Vector2i(8, 5)) != "purple":
		return _fail("relay penalty tiles should keep their colors: O=orange at (4,6), P=purple at (8,5)")
	if not relay.is_wall(Vector2i(0, 0)) or relay.is_wall(Vector2i(10, 3)) or relay.is_wall(Vector2i(4, 6)):
		return _fail("special tiles must stay walkable (not walls)")
	# 校验器：小房间探针（8×6）
	var probe := RaidRoom.new()
	probe.title = "探针房间"
	probe.spawn = Vector2i(1, 1)
	probe.exit_cell = Vector2i(6, 3)
	probe.cache_cell = RaidRoom.OFF
	probe.melee = RaidRoom.OFF
	probe.crossbow = RaidRoom.OFF
	probe.turn_limit = 50
	probe.exit_turns = 3
	probe.terrain = "########\n#b1bbpp#\n#bopbpp#\n#bopbpp#\n#bopbpp#\n########"
	if probe.problem().is_empty():
		return _fail("odd number of portal tiles must be rejected")
	probe.terrain = "########\n#b1bbpp#\n#bopbpp#\n#1opbpp#\n#bopbpp#\n########"
	if not probe.problem().is_empty():
		return _fail("a room with a paired portal set should be valid: %s" % probe.problem())
	probe.terrain = "########\n#1bb1pp#\n#bopbpp#\n#bopbpp#\n#bopbpp#\n########"
	if probe.problem().is_empty():
		return _fail("a portal tile on the spawn point must be rejected")
	probe.terrain = "########\n#b1bbpp#\n#boOppp#\n#1opbpp#\n#bopbpp#\n########"
	probe.points = {Vector2i(3, 2): "med"}
	if probe.problem().is_empty():
		return _fail("a penalty tile on a feature cell must be rejected")
	probe.points = {}
	if not probe.problem().is_empty():
		return _fail("the same room without the feature overlap should be valid: %s" % probe.problem())
	return 0


## 四消结算事件：每一步连击发一次，带全"清哪些格 / 旧色 / 新色 / 滑落去向 / 装备 / 能量"，供表现层回放动画。
func _t_match_resolved_event_payload() -> int:
	var architecture := _make_architecture()
	var rows: Array[String] = [
		"######",
		"#b#b##",
		"#oopo#",
		"#b#b##",
		"######",
	]
	var model: BattleModel = _load_board(architecture, rows, Vector2i(3, 1))
	model.rng.seed = 20261228
	var events: Array[MatchResolvedEvent] = []
	var handler := func(event: MatchResolvedEvent) -> void:
		events.append(event)
	architecture.register_event(MatchResolvedEvent, handler)
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, 1)))
	architecture.unregister_event(MatchResolvedEvent, handler)
	if events.is_empty():
		return _fail("moving into a four-match should emit MatchResolvedEvent")
	var first: MatchResolvedEvent = events[0]
	if first.combo != 1:
		return _fail("first event should have combo=1, got %d" % first.combo)
	if first.main_color != "orange" or first.equipped_color != "orange":
		return _fail("first event should be orange (equip hammer), got main='%s' equipped='%s'" % [first.main_color, first.equipped_color])
	if int(first.color_counts.get("orange", -1)) != 3:
		return _fail("first event color_counts.orange should be 3, got %s" % str(first.color_counts))
	if first.cleared_tiles != 3 or first.energy_gained != 3 or first.energy_after < 3:
		return _fail("first event should clear 3 tiles and gain 3 energy, got tiles=%d gained=%d after=%d" % [first.cleared_tiles, first.energy_gained, first.energy_after])
	if not first.cleared_cells.has(Vector2i(3, 2)):
		return _fail("cleared_cells should include the player's hub cell (3,2), got %s" % str(first.cleared_cells))
	if first.cleared_cells.size() != 4:
		return _fail("3 orange tiles + hub should be 4 cleared cells, got %d" % first.cleared_cells.size())
	if String(first.before_colors.get(Vector2i(2, 2), "")) != "orange" or String(first.before_colors.get(Vector2i(3, 2), "")) != "purple":
		return _fail("before_colors should record old colors (2,2)=orange, (3,2)=purple, got %s" % str(first.before_colors))
	for cell: Vector2i in first.cleared_cells:
		if not first.before_colors.has(cell) or not first.after_colors.has(cell):
			return _fail("before/after colors must cover every cleared cell; missing %s" % str(cell))
		var after: String = String(first.after_colors[cell])
		if after != "":
			return _fail("after_colors cell %s should be blank (no refill) on a board without gravity walls, got '%s'" % [str(cell), after])
	for i: int in range(events.size()):
		if events[i].combo != i + 1:
			return _fail("combo should increase sequentially from 1, event %d has %d" % [i, events[i].combo])
		if events[i].player_pos != Vector2i(3, 2):
			return _fail("event player_pos should be the hub (3,2), got %s" % str(events[i].player_pos))
	return 0


## 棋盘消除动画队列：入队 → 清块阶段 → 落块阶段 → 播完自动清空，不依赖场景树也能验证生命周期。
func _t_board_match_fx_lifecycle() -> int:
	var view := BattleBoardView.new()
	view.tile_size = 48
	var model := BattleModel.new()
	model.begin_level("fx_test", 4, 4)
	model.set_charge(Vector2i(1, 1), "blue")
	view.set_state(model)
	if view.has_active_fx():
		view.free()
		return _fail("board should have no active fx before a match resolves")
	var event := MatchResolvedEvent.new()
	event.player_pos = Vector2i(1, 1)
	event.combo = 1
	event.main_color = "orange"
	event.equipped_color = "orange"
	event.color_counts = {"orange": 3}
	event.cleared_tiles = 3
	event.energy_gained = 3
	event.energy_after = 3
	event.cleared_cells = [Vector2i(1, 1), Vector2i(0, 1), Vector2i(2, 1), Vector2i(1, 0)]
	event.before_colors = {Vector2i(1, 1): "blue", Vector2i(0, 1): "orange", Vector2i(2, 1): "orange", Vector2i(1, 0): "orange"}
	event.after_colors = {Vector2i(1, 1): "purple", Vector2i(0, 1): "blue", Vector2i(2, 1): "blue", Vector2i(1, 0): "purple"}
	view.play_match_fx(event)
	if not view.has_active_fx():
		view.free()
		return _fail("play_match_fx should queue an active match animation")
	view.call("_process", 0.10)
	view.call("_process", 0.10)
	if not view.has_active_fx():
		view.free()
		return _fail("fx should still be playing during the clear phase (0.20s < 0.24s)")
	for _i: int in range(20):
		view.call("_process", 0.05)
	if view.has_active_fx():
		view.free()
		return _fail("fx should finish after clear + refill time elapses")
	# 连击两段排队：第一段播完后第二段自动接上，全部播完才结束
	view.play_match_fx(event)
	view.play_match_fx(event)
	view.call("_process", 0.60)
	if not view.has_active_fx():
		view.free()
		return _fail("a queued second chain fx should start automatically after the first finishes")
	view.call("_process", 0.60)
	if view.has_active_fx():
		view.free()
		return _fail("two queued fx should both finish within ~1.2s")
	view.free()
	return 0


func _t_attack_energy_damage_kill_and_win() -> int:
	# 1) 命中：战锤（橙，⚡4，45 伤，前 1 格）
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	GxWriteGuard.begin()
	model.set_energy(5)
	model.set_equipped("orange")
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(1, 0))
	GxWriteGuard.end()
	architecture.send_command(AttackCommand.new())
	var melee: Dictionary = model.enemy_by_id(1)
	if not melee.is_empty() and int(melee.get("hp", 0)) != 35:
		return _fail("hammer should deal 45 damage to the melee (80 -> 35), got %s" % str(melee.get("hp", -1)))
	if model.energy != 1:
		return _fail("hammer should cost 4 energy (5 -> 1), got %d" % model.energy)
	if model.turn != 1 or model.phase != "enemy":
		return _fail("an attack should spend 1 turn and enter the enemy phase")
	if not model.borrow_available:
		return _fail("an attack should enter the enemy phase with a fresh borrow budget")

	# 2) 能量不足 / 没有武器：无效且不消耗回合
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	GxWriteGuard.begin()
	model.set_energy(2)
	model.set_equipped("blue")
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(1, 0))
	GxWriteGuard.end()
	architecture.send_command(AttackCommand.new())
	if model.energy != 2 or model.turn != 0 or model.phase != "player":
		return _fail("attacking without enough energy must be a no-op")
	if int(model.enemy_by_id(1).get("hp", -1)) != 80:
		return _fail("a refused attack must not damage anyone")
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	architecture.send_command(AttackCommand.new())
	if model.turn != 0 or model.phase != "player":
		return _fail("attacking with no weapon equipped must be a no-op")

	# 3) 击杀最后一个敌人 → 胜利
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	GxWriteGuard.begin()
	model.damage_enemy(1, 60)          # melee 80 -> 20
	model.damage_enemy(2, 999)         # 只剩近战兵
	model.set_energy(4)
	model.set_equipped("orange")
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(1, 0))
	GxWriteGuard.end()
	architecture.send_command(AttackCommand.new())
	if model.enemy_count() != 0:
		return _fail("the 45-damage hammer should finish the 20-hp melee")
	if model.phase != "win":
		return _fail("killing the last enemy should set phase to win, got '%s'" % model.phase)
	if model.energy != 0:
		return _fail("energy should drop to 0 after the kill")
	if model.borrow_available:
		return _fail("win phase must not leave a borrow budget open")
	return 0


## 攻击结算事件（命中 / 挥空 / 范围道具）与棋盘攻击动效生命周期。
func _t_attack_event_and_fx_lifecycle() -> int:
	# 1) 命中：AttackCommand 发出 AttackResolvedEvent（目标格 / 伤害 / 击杀 / 命中格 / 武器）
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	GxWriteGuard.begin()
	model.set_energy(5)
	model.set_equipped("orange")
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(1, 0))
	GxWriteGuard.end()
	var events: Array[AttackResolvedEvent] = []
	var handler := func(event: AttackResolvedEvent) -> void:
		events.append(event)
	architecture.register_event(AttackResolvedEvent, handler)
	architecture.send_command(AttackCommand.new())
	architecture.unregister_event(AttackResolvedEvent, handler)
	if events.size() != 1:
		return _fail("a hit attack should emit exactly 1 AttackResolvedEvent, got %d" % events.size())
	var ev: AttackResolvedEvent = events[0]
	if ev.whiff or ev.weapon_color != "orange" or ev.attacker_pos != Vector2i(8, 2) or ev.facing != Vector2i(1, 0):
		return _fail("attack event should carry attacker pos/facing/weapon and not be a whiff")
	if ev.targets.size() != 1:
		return _fail("hammer hit should report exactly 1 target, got %d" % ev.targets.size())
	var t0: Dictionary = ev.targets[0]
	if t0.get("cell", Vector2i.ZERO) != Vector2i(9, 2) or int(t0.get("damage", 0)) != 45 or bool(t0.get("killed", true)):
		return _fail("target should be melee at (9,2) taking 45 non-lethal damage, got %s" % str(t0))
	if not ev.hit_cells.has(Vector2i(9, 2)):
		return _fail("event hit_cells should include the attacked cell (9,2), got %s" % str(ev.hit_cells))

	# 2) 挥空也会发事件（whiff = true, targets 空），让玩家知道已经出手
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	GxWriteGuard.begin()
	model.set_energy(5)
	model.set_equipped("orange")
	model.set_player_pos(Vector2i(1, 6))
	model.set_facing(Vector2i(-1, 0))
	GxWriteGuard.end()
	events.clear()
	architecture.register_event(AttackResolvedEvent, handler)
	architecture.send_command(AttackCommand.new())
	architecture.unregister_event(AttackResolvedEvent, handler)
	if events.size() != 1 or not events[0].whiff or not events[0].targets.is_empty():
		return _fail("a whiff attack should still emit an AttackResolvedEvent with whiff=true and no targets")

	# 3) 范围道具（燃烧瓶）也发攻击结算事件：每个敌人一个目标
	var aoe_arch := _make_architecture()
	var aoe_bag := aoe_arch.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	aoe_bag.add_item({"uid": 401, "def_id": "molotov", "x": 0, "y": 0, "rotated": false})
	GxWriteGuard.end()
	aoe_arch.send_command(SetupBattleCommand.new("demo_room"))
	var aoe_events: Array[AttackResolvedEvent] = []
	var aoe_handler := func(event: AttackResolvedEvent) -> void:
		aoe_events.append(event)
	aoe_arch.register_event(AttackResolvedEvent, aoe_handler)
	aoe_arch.send_command(UseConsumableCommand.new(0))
	aoe_arch.unregister_event(AttackResolvedEvent, aoe_handler)
	if aoe_events.size() != 1 or aoe_events[0].targets.size() != 2:
		return _fail("molotov should emit 1 AttackResolvedEvent with 2 targets, got %d event(s)" % aoe_events.size())

	# 4) 棋盘攻击动效生命周期：入队 → 播放中 → 播完自动清空
	var view := BattleBoardView.new()
	view.tile_size = 48
	var board_model := BattleModel.new()
	board_model.begin_level("atk_fx", 4, 4)
	board_model.set_charge(Vector2i(1, 1), "blue")
	view.set_state(board_model)
	if view.has_active_fx():
		view.free()
		return _fail("board should have no active fx before an attack resolves")
	var atk := AttackResolvedEvent.new()
	atk.attacker_pos = Vector2i(0, 1)
	atk.facing = Vector2i(1, 0)
	atk.weapon_color = "orange"
	var atk_cells: Array[Vector2i] = [Vector2i(1, 1)]
	var atk_targets: Array[Dictionary] = [{"enemy_id": 1, "cell": Vector2i(1, 1), "damage": 45, "killed": true}]
	atk.hit_cells = atk_cells
	atk.targets = atk_targets
	view.play_attack_fx(atk)
	if not view.has_active_fx():
		view.free()
		return _fail("play_attack_fx should start an active attack animation")
	view.call("_process", 0.20)
	if not view.has_active_fx():
		view.free()
		return _fail("attack fx should still be playing at 0.20s (< ATTACK_FX_TIME)")
	view.call("_process", 0.30)
	if view.has_active_fx():
		view.free()
		return _fail("attack fx should finish after ATTACK_FX_TIME elapses")
	view.free()
	return 0


## 死亡宝箱（容器）：击杀 → 原地注册容器 → 胜利阶段原地搜索（不耗回合）→ 搜满掉物品 → 拿取进背包。
func _t_death_chest_on_kill_and_win_phase_search() -> int:
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	var loot_model := architecture.get_model(LootModel) as LootModel
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	model.damage_enemy(2, 999)         # 弩手先直接死 → 掉自己的宝箱
	model.damage_enemy(1, 60)          # melee 80 -> 20
	model.set_energy(4)
	model.set_equipped("orange")
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(1, 0))
	GxWriteGuard.end()
	architecture.send_command(AttackCommand.new())
	if model.phase != "win" or model.enemy_count() != 0:
		return _fail("setup should finish the battle in win phase")
	var chests: Array[Dictionary] = model.get_chests()
	if chests.size() != 2:
		return _fail("every dead enemy should leave a death chest, got %d" % chests.size())
	var melee_chest: Dictionary = model.chest_near(Vector2i(8, 2), 1)
	if melee_chest.is_empty() or melee_chest.get("pos", Vector2i.ZERO) != Vector2i(9, 2) or String(melee_chest.get("type", "")) != "melee":
		return _fail("killed melee should leave its chest at (9,2), got %s" % str(melee_chest))
	var cid: int = int(melee_chest.get("container_id", -1))
	if cid < BattleModel.CHEST_CONTAINER_BASE:
		return _fail("death chest container id should start at CHEST_CONTAINER_BASE, got %d" % cid)
	var container: Dictionary = loot_model.get_container(cid)
	if container.is_empty():
		return _fail("death chest should be registered as a LootModel container")
	if String(container.get("tier", "")) != "corpse" or int(container.get("total", 0)) != 2 or bool(container.get("searched", false)):
		return _fail("death chest container should be tier corpse / 2 turns / unsearched, got %s" % str(container))
	# 胜利阶段原地搜索：不耗回合、不离开 win 阶段
	var turn_before: int = model.turn
	architecture.send_command(SearchDeathChestCommand.new(cid))
	if int(loot_model.get_container(cid).get("done", 0)) != 1 or bool(loot_model.get_container(cid).get("searched", true)):
		return _fail("first search should advance the chest to 1/2 without completing it")
	if model.phase != "win" or model.turn != turn_before:
		return _fail("searching in win phase must not spend a turn or leave the win phase")
	architecture.send_command(SearchDeathChestCommand.new(cid))
	if not bool(loot_model.get_container(cid).get("searched", false)):
		return _fail("second search should complete the chest (2/2)")
	var loot: Array[Dictionary] = loot_model.get_loot(cid)
	if loot.is_empty():
		return _fail("completed death chest should contain at least 1 rolled item")
	# 已搜完再搜是空操作（不重复掉东西）
	architecture.send_command(SearchDeathChestCommand.new(cid))
	if loot_model.get_loot(cid).size() != loot.size():
		return _fail("searching a completed death chest must be a no-op")
	# 拿取进背包
	var uid: int = int(loot[0].get("uid", 0))
	var bag_before: int = backpack.item_count()
	architecture.send_command(PickupLootCommand.new(cid, uid))
	if backpack.item_by_uid(uid).is_empty():
		return _fail("PickupLootCommand should move the chest item into the backpack")
	if backpack.item_count() != bag_before + 1 or loot_model.get_loot(cid).size() != loot.size() - 1:
		return _fail("pickup should move exactly one item from chest to backpack")
	return 0


## 玩家回合里搜索死亡宝箱要消耗 1 回合（存活敌人照常行动）；重开战斗会清掉上一局的宝箱容器但不碰常驻容器。
func _t_death_chest_search_costs_turn_and_setup_clears() -> int:
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	var loot_model := architecture.get_model(LootModel) as LootModel
	GxWriteGuard.begin()
	model.damage_enemy(1, 60)          # melee 80 -> 20
	model.set_energy(4)
	model.set_equipped("orange")
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(1, 0))
	GxWriteGuard.end()
	architecture.send_command(AttackCommand.new())
	if model.phase != "enemy" or model.enemy_count() != 1:
		return _fail("killing the melee while the crossbow lives should enter the enemy phase")
	_resolve_enemy_phase(architecture)
	if model.phase != "player":
		return _fail("enemy phase should hand the turn back to the player")
	var chest: Dictionary = model.chest_near(Vector2i(8, 2), 1)
	var cid: int = int(chest.get("container_id", -1))
	if cid < BattleModel.CHEST_CONTAINER_BASE or loot_model.get_container(cid).is_empty():
		return _fail("killed melee should register a death chest container")
	var turn_before: int = model.turn
	architecture.send_command(SearchDeathChestCommand.new(cid))
	if model.turn != turn_before + 1 or model.phase != "enemy":
		return _fail("searching a death chest in the player phase should spend 1 turn and enter the enemy phase")
	_resolve_enemy_phase(architecture)
	if int(loot_model.get_container(cid).get("done", 0)) != 1:
		return _fail("chest search should have advanced to 1/2")
	# 非死亡宝箱容器不能走死亡宝箱搜索命令（主场景常驻容器 0 不受影响）
	architecture.send_command(RegisterContainerCommand.new(0, "white"))
	architecture.send_command(SearchDeathChestCommand.new(0))
	if int(loot_model.get_container(0).get("done", 0)) != 0:
		return _fail("SearchDeathChestCommand must ignore non-chest containers")
	# 重新布阵：旧宝箱容器被清掉、宝箱列表清零，而常驻容器 0 保留
	architecture.send_command(SetupBattleCommand.new("demo_room"))
	if not loot_model.get_container(cid).is_empty():
		return _fail("SetupBattleCommand should remove death chest containers from the previous run")
	if not model.get_chests().is_empty():
		return _fail("SetupBattleCommand should clear the death chest list")
	if loot_model.get_container(0).is_empty():
		return _fail("SetupBattleCommand must not remove regular containers")
	return 0


## 完美闪避奖励：下次攻击伤害 +50%（向上取整）；被拒绝的攻击（没能量/没武器）不消耗奖励。
func _t_dodge_bonus_boosts_next_attack() -> int:
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	GxWriteGuard.begin()
	model.damage_enemy(2, 999)         # 只留近战兵，方便验证伤害
	model.set_energy(0)
	model.set_equipped("orange")
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(1, 0))
	model.set_dodge_bonus(true)
	GxWriteGuard.end()
	architecture.send_command(AttackCommand.new())
	if not model.dodge_bonus_ready:
		return _fail("a refused attack (no energy) must not consume the dodge bonus")
	GxWriteGuard.begin()
	model.set_energy(4)
	GxWriteGuard.end()
	architecture.send_command(AttackCommand.new())
	var melee: Dictionary = model.enemy_by_id(1)
	if int(melee.get("hp", -1)) != 12:
		return _fail("boosted hammer should deal ceil(45 * 1.5) = 68 (80 -> 12), got %s" % str(melee.get("hp", -1)))
	if model.dodge_bonus_ready:
		return _fail("the dodge bonus should be consumed by the next executed attack")
	return 0


## 交锋窗口结果判定（纯函数）：走出红区=闪避；其余吃招；区外=打空；踏入红区不再算弹反。
## 弹反改由空格触发，条件单独由 can_parry 判：站在红区内 + 能量 ≥ PARRY_COST。
func _t_window_evaluate_strict_rules() -> int:
	var architecture := _fresh()
	var system := architecture.get_system(BattleSystem) as BattleSystem
	var cells: Array = [Vector2i(2, 2), Vector2i(3, 2)]
	# 红区内 → 走出红区 = 闪避
	if system.evaluate_window(cells, Vector2i(2, 2), Vector2i(2, 1)) != "dodge":
		return _fail("leaving the red zone from inside should be a dodge")
	# 红区内 → 在红区内横移 = 命中
	if system.evaluate_window(cells, Vector2i(2, 2), Vector2i(3, 2)) != "hit":
		return _fail("moving inside the red zone must be a hit")
	# 红区内 → 没动（没按/撞墙） = 命中
	if system.evaluate_window(cells, Vector2i(2, 2), Vector2i(2, 2)) != "hit":
		return _fail("staying inside the red zone must be a hit")
	# 红区外 → 踏入红区（无论方向）= 命中：走位踏入不再算弹反
	if system.evaluate_window(cells, Vector2i(1, 2), Vector2i(2, 2)) != "hit":
		return _fail("stepping into the red zone must be a hit, never a parry")
	# 红区外 → 一直在外 = 打空
	if system.evaluate_window(cells, Vector2i(1, 2), Vector2i(1, 1)) != "miss":
		return _fail("staying outside the red zone should be a whiff")
	# can_parry：站在红区内 + 能量够付 PARRY_COST 才成立
	if BattleModel.PARRY_COST != 1:
		return _fail("parry should cost exactly 1 energy, got %d" % BattleModel.PARRY_COST)
	if not system.can_parry(cells, Vector2i(2, 2), BattleModel.PARRY_COST):
		return _fail("parry should be allowed when inside the red zone with enough energy")
	if system.can_parry(cells, Vector2i(2, 2), BattleModel.PARRY_COST - 1):
		return _fail("parry must be denied when energy is below PARRY_COST")
	if system.can_parry(cells, Vector2i(1, 2), 9):
		return _fail("parry must be denied when the player is outside the red zone")
	return 0


## 交锋窗口与 Command 结算：受击 / 闪避 / 空格弹反（耗能、反伤+硬直）/ 额度已用无法再借步 / 打空。
## 弩手（id 2）放在 (7,5)。玩家在 (8,5) 时 line3 红区 = (8,5),(9,5),(10,5)。
func _t_window_borrow_and_enemy_resolution() -> int:
	var setup := func(architecture: GxArchitecture, player_pos: Vector2i, energy: int = 0) -> Dictionary:
		var model := architecture.get_model(BattleModel) as BattleModel
		var system := architecture.get_system(BattleSystem) as BattleSystem
		GxWriteGuard.begin()
		model.set_player_pos(player_pos)
		model.set_energy(energy)
		model.set_facing(Vector2i(-1, 0))
		model.set_enemy_pos(2, Vector2i(7, 5))
		model.set_enemy_counter(2, 0)
		system.compute_intents(model)
		model.begin_enemy_phase()
		var intent: Dictionary = model.enemy_by_id(2).get("intent", {})
		GxWriteGuard.end()
		return intent

	# 0) 意图应为攻击，红区含 (8,5)/(9,5)/(10,5)
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	var intent: Dictionary = setup.call(architecture, Vector2i(8, 5))
	if String(intent.get("kind", "")) != "attack":
		return _fail("crossbow with counter 0 should intend to attack")
	var cells: Array = intent.get("cells", [])
	if not (cells.has(Vector2i(8, 5)) and cells.has(Vector2i(9, 5)) and cells.has(Vector2i(10, 5))):
		return _fail("line3 red zone should cover (8,5),(9,5),(10,5), got %s" % str(cells))
	if int(intent.get("damage", 0)) != 15:
		return _fail("crossbow attack damage should be 15")

	# 1) 受击：不按方向键 → 吃 15 伤害，借步额度保留给同一阶段后续敌人
	architecture.send_command(ResolveEnemyActionCommand.new(2, Vector2i.ZERO))
	if model.player_hp != 85:
		return _fail("a hit should deal 15 damage (100 -> 85), got %d" % model.player_hp)
	if not model.borrow_available:
		return _fail("not pressing in a window should keep the borrow budget for later attacks")

	# 2) 完美闪避：红区内按 ↑ 走到 (8,4) → 0 伤害 + 下次攻击增伤 + 用掉借步
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	setup.call(architecture, Vector2i(8, 5))
	architecture.send_command(ResolveEnemyActionCommand.new(2, Vector2i(0, -1)))
	if model.player_pos != Vector2i(8, 4):
		return _fail("window step should relocate the player to (8,4), got %s" % str(model.player_pos))
	if model.player_hp != 100:
		return _fail("a perfect dodge should take 0 damage, got hp %d" % model.player_hp)
	if not model.dodge_bonus_ready:
		return _fail("a perfect dodge should grant the next-attack bonus")
	if model.borrow_available:
		return _fail("using a window step should consume the borrow budget")
	if int(model.enemy_by_id(2).get("hp", 0)) != 55:
		return _fail("dodging should not hurt the enemy")
	# 借步也是玩家"往这个方向移动"：朝向要跟着走的方向转（否则箭头/预览还指着旧方向）
	if model.facing != Vector2i(0, -1):
		return _fail("a window step should turn facing to the step direction (0,-1), got %s" % str(model.facing))

	# 3) 空格弹反：红区内 (8,5) 能量 3 按空格 → 原地不动、扣 1 能量、反弹 15（55 -> 40）+ 硬直，
	#    不占借步额度（弹反只受能量限制）
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	setup.call(architecture, Vector2i(8, 5), 3)
	architecture.send_command(ResolveEnemyActionCommand.new(2, Vector2i.ZERO, true))
	if model.player_pos != Vector2i(8, 5):
		return _fail("a space parry must not move the player, got %s" % str(model.player_pos))
	if model.energy != 2:
		return _fail("a parry should cost 1 energy (3 -> 2), got %d" % model.energy)
	var crossbow: Dictionary = model.enemy_by_id(2)
	if int(crossbow.get("hp", 0)) != 40:
		return _fail("parry should reflect 15 damage (55 -> 40), got %s" % str(crossbow.get("hp", -1)))
	if not bool(crossbow.get("staggered", false)):
		return _fail("a successful parry should stagger the attacker")
	if model.player_hp != 100:
		return _fail("a parry should take 0 damage")
	if model.dodge_bonus_ready:
		return _fail("a parry should not also grant the dodge bonus")
	if not model.borrow_available:
		return _fail("a parry consumes energy only, never the borrow budget")
	_resolve_enemy_phase(architecture)
	if model.phase != "player":
		return _fail("enemy phase should end after all enemies acted")
	if String(model.enemy_by_id(2).get("intent", {}).get("kind", "")) != "wait":
		return _fail("a staggered enemy should waste its next action (intent = wait)")

	# 4) 走位踏入红区不再弹反：红区外 (8,4) 按 ↓ 踏进 (8,5) → 吃 15 伤害，能量不动、额度照扣
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	setup.call(architecture, Vector2i(8, 4), 3)
	architecture.send_command(ResolveEnemyActionCommand.new(2, Vector2i(0, 1)))
	if model.player_pos != Vector2i(8, 5):
		return _fail("a borrow step should still enter the red zone at (8,5), got %s" % str(model.player_pos))
	if model.player_hp != 85:
		return _fail("stepping into the red zone must take the 15 damage now, got hp %d" % model.player_hp)
	if model.energy != 3:
		return _fail("a borrow step must not spend energy, got %d" % model.energy)
	if int(model.enemy_by_id(2).get("hp", 0)) != 55:
		return _fail("stepping into the red zone must not reflect damage anymore, got %s" % str(model.enemy_by_id(2).get("hp", -1)))
	if model.borrow_available:
		return _fail("using a borrow step should still consume the borrow budget")

	# 5) 能量不足按空格弹不出来：红区内能量 0 按空格 → 不扣能量、照吃 15 伤害、不打敌人
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	setup.call(architecture, Vector2i(8, 5), 0)
	architecture.send_command(ResolveEnemyActionCommand.new(2, Vector2i.ZERO, true))
	if model.energy != 0:
		return _fail("a failed parry must not spend energy, got %d" % model.energy)
	if model.player_hp != 85:
		return _fail("a parry without energy should take the 15 damage, got hp %d" % model.player_hp)
	if int(model.enemy_by_id(2).get("hp", 0)) != 55:
		return _fail("a parry without energy must not hurt the enemy")
	if model.dodge_bonus_ready:
		return _fail("a failed parry must not grant the dodge bonus")

	# 6) 红区外按空格弹不出来：玩家在 (8,4) 能量 3 按空格 → 不扣能量、打空 0 伤害
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	setup.call(architecture, Vector2i(8, 4), 3)
	architecture.send_command(ResolveEnemyActionCommand.new(2, Vector2i.ZERO, true))
	if model.energy != 3:
		return _fail("a parry outside the red zone must not spend energy, got %d" % model.energy)
	if model.player_hp != 100:
		return _fail("a parry outside the red zone resolves as a whiff (0 damage), got hp %d" % model.player_hp)
	if int(model.enemy_by_id(2).get("hp", 0)) != 55:
		return _fail("a parry outside the red zone must not hurt the enemy")

	# 7) 只受能量限制：同一敌方阶段两个攻击你的敌人可各弹一次，各扣 1 能量、都不占借步额度
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	var system := architecture.get_system(BattleSystem) as BattleSystem
	GxWriteGuard.begin()
	model.set_player_pos(Vector2i(8, 5))
	model.set_energy(2)
	model.set_facing(Vector2i(-1, 0))
	# 近战兵（id 1）贴到 (8,4)：cross 红区 = (8,4),(8,3),(8,5),(7,4),(9,4)，也罩住玩家 (8,5)
	model.set_enemy_pos(1, Vector2i(8, 4))
	model.set_enemy_counter(1, 0)
	model.set_enemy_pos(2, Vector2i(7, 5))
	model.set_enemy_counter(2, 0)
	system.compute_intents(model)
	model.begin_enemy_phase()
	GxWriteGuard.end()
	if String(model.enemy_by_id(1).get("intent", {}).get("kind", "")) != "attack":
		return _fail("melee at (8,4) should intend to attack the player at (8,5)")
	architecture.send_command(ResolveEnemyActionCommand.new(1, Vector2i.ZERO, true))
	if model.player_hp != 100 or int(model.enemy_by_id(1).get("hp", 0)) != 60:
		return _fail("first parry should reflect 20 damage (80 -> 60) without hurting the player, hp %d / enemy %s" % [model.player_hp, str(model.enemy_by_id(1).get("hp", -1))])
	if model.energy != 1:
		return _fail("first parry should leave 1 energy (2 -> 1), got %d" % model.energy)
	if not model.borrow_available:
		return _fail("parrying must not consume the borrow budget")
	architecture.send_command(ResolveEnemyActionCommand.new(2, Vector2i.ZERO, true))
	if model.energy != 0:
		return _fail("second parry in the same enemy phase should cost the last energy (1 -> 0), got %d" % model.energy)
	if model.player_hp != 100 or int(model.enemy_by_id(2).get("hp", 0)) != 40:
		return _fail("second parry should reflect 15 damage (55 -> 40) without hurting the player, hp %d / enemy %s" % [model.player_hp, str(model.enemy_by_id(2).get("hp", -1))])
	if model.phase != "player":
		return _fail("enemy phase should end after both enemies acted, phase=%s" % model.phase)

	# 8) 额度已用：同一敌方阶段借步无效（按了方向也不动，照吃伤害）
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	setup.call(architecture, Vector2i(8, 5))
	GxWriteGuard.begin()
	model.consume_borrow()
	GxWriteGuard.end()
	architecture.send_command(ResolveEnemyActionCommand.new(2, Vector2i(0, -1)))
	if model.player_pos != Vector2i(8, 5):
		return _fail("without a borrow budget the window step must be ignored")
	if model.player_hp != 85:
		return _fail("without a borrow budget the player should take the 15 damage, got hp %d" % model.player_hp)

	# 5) 打空：意图亮出后玩家已在红区外（模拟上一回合已离开）→ 0 伤害
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	setup.call(architecture, Vector2i(8, 5))
	GxWriteGuard.begin()
	model.set_player_pos(Vector2i(8, 4))
	GxWriteGuard.end()
	architecture.send_command(ResolveEnemyActionCommand.new(2, Vector2i.ZERO))
	if model.player_hp != 100:
		return _fail("an attack that misses its red zone should deal 0 damage")
	return 0


## 战斗与搜刮打通：胜利发奖励，且只发一次（守卫靠 reward_granted，不是"还有没有敌人"）。
func _t_victory_grants_reward_once() -> int:
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	var loot_model := architecture.get_model(LootModel) as LootModel
	var inventory := architecture.get_system(InventorySystem) as InventorySystem
	var system := architecture.get_system(BattleSystem) as BattleSystem
	GxWriteGuard.begin()
	model.damage_enemy(1, 60)          # melee 80 -> 20
	model.damage_enemy(2, 999)         # 只剩近战兵
	model.set_energy(4)
	model.set_equipped("orange")
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(1, 0))
	GxWriteGuard.end()
	architecture.send_command(AttackCommand.new())
	if model.phase != "win":
		return _fail("setup should finish the battle in win phase")
	if not model.reward_granted:
		return _fail("winning should mark reward_granted")
	if backpack.item_count() != 1:
		return _fail("winning should place exactly 1 reward item in the backpack, got %d" % backpack.item_count())
	var reward_def: String = String(backpack.get_items()[0].get("def_id", ""))
	if LootCatalog.item_def(reward_def).is_empty():
		return _fail("reward item '%s' should be a real item def" % reward_def)
	var before_count: int = backpack.item_count()
	var second: String = system.grant_victory_reward(model, backpack, loot_model, inventory)
	if second != "":
		return _fail("grant_victory_reward should return '' once reward_granted is already true")
	if backpack.item_count() != before_count:
		return _fail("reward must only be granted once per battle")
	return 0


## 战斗与搜刮打通：进战斗时从背包挑"消耗品"标签的物品带入补给栏，非消耗品不带。
func _t_setup_brings_consumables_into_loadout() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 101, "def_id": "ration", "x": 0, "y": 0, "rotated": false})
	backpack.add_item({"uid": 102, "def_id": "gear", "x": 1, "y": 0, "rotated": false})
	backpack.add_item({"uid": 103, "def_id": "tape", "x": 2, "y": 0, "rotated": false})
	GxWriteGuard.end()
	architecture.send_command(SetupBattleCommand.new("demo_room"))
	var model := architecture.get_model(BattleModel) as BattleModel
	var loadout: Array[Dictionary] = model.get_loadout()
	if loadout.size() != 2:
		return _fail("loadout should only pick the 2 '消耗品'-tagged items, got %d" % loadout.size())
	var def_ids: Array[String] = []
	for item: Dictionary in loadout:
		def_ids.append(String(item.get("def_id", "")))
	if not def_ids.has("ration") or not def_ids.has("tape"):
		return _fail("loadout should contain ration and tape, got %s" % str(def_ids))
	if def_ids.has("gear"):
		return _fail("loadout must not include non-consumable items like gear")
	return 0


## 快捷补给扩到 4 格：背包里超过 4 件消耗品时只带前 4 件。
func _t_loadout_caps_at_four_slots() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	for i: int in range(5):
		backpack.add_item({"uid": 300 + i, "def_id": "tape" if i % 2 == 1 else "ration", "x": i, "y": 0, "rotated": false})
	GxWriteGuard.end()
	architecture.send_command(SetupBattleCommand.new("demo_room"))
	var model := architecture.get_model(BattleModel) as BattleModel
	var loadout: Array[Dictionary] = model.get_loadout()
	if SetupBattleCommand.MAX_LOADOUT != 4:
		return _fail("MAX_LOADOUT should be 4, got %d" % SetupBattleCommand.MAX_LOADOUT)
	if loadout.size() != 4:
		return _fail("loadout should cap at 4 consumables, got %d" % loadout.size())
	var uids: Array[int] = []
	for item: Dictionary in loadout:
		uids.append(int(item.get("uid", -1)))
	for expected: int in [300, 301, 302, 303]:
		if not uids.has(expected):
			return _fail("loadout should keep first 4 consumables in pack order, got %s" % str(uids))
	return 0


## 战斗与搜刮打通：用补给栏的回复道具回血，并且真的从背包里扣掉了（不是只扣补给栏）。
func _t_use_consumable_heals_and_consumes_from_backpack() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 201, "def_id": "ration", "x": 0, "y": 0, "rotated": false})
	GxWriteGuard.end()
	architecture.send_command(SetupBattleCommand.new("demo_room"))
	var model := architecture.get_model(BattleModel) as BattleModel
	GxWriteGuard.begin()
	model.set_player_hp(50)
	GxWriteGuard.end()
	architecture.send_command(UseConsumableCommand.new(0))
	if model.player_hp != 80:
		return _fail("ration should heal 30 (50 -> 80), got %d" % model.player_hp)
	if not model.get_loadout().is_empty():
		return _fail("used consumable should be removed from the loadout")
	if not backpack.item_by_uid(201).is_empty():
		return _fail("used consumable should be removed from the backpack too")
	if model.turn != 1 or model.phase != "enemy":
		return _fail("using a consumable should spend a turn like move/attack")
	if not model.borrow_available:
		return _fail("using a consumable should enter the enemy phase with a fresh borrow budget")
	return 0


## 战斗与搜刮打通：燃烧瓶是群攻，场上每个敌人都挨一下。
func _t_use_consumable_aoe_damages_all_enemies() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 301, "def_id": "molotov", "x": 0, "y": 0, "rotated": false})
	GxWriteGuard.end()
	architecture.send_command(SetupBattleCommand.new("demo_room"))
	var model := architecture.get_model(BattleModel) as BattleModel
	var melee_before: int = int(model.enemy_by_id(1).get("hp", 0))
	var crossbow_before: int = int(model.enemy_by_id(2).get("hp", 0))
	architecture.send_command(UseConsumableCommand.new(0))
	if int(model.enemy_by_id(1).get("hp", 0)) != melee_before - 20:
		return _fail("molotov should deal 20 aoe damage to the melee enemy")
	if int(model.enemy_by_id(2).get("hp", 0)) != crossbow_before - 20:
		return _fail("molotov should deal 20 aoe damage to the crossbow enemy too")
	return 0


## 空补给槽：无效且不消耗回合（和没装备武器打空拳一个道理）。
func _t_use_consumable_invalid_slot_is_noop() -> int:
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	architecture.send_command(UseConsumableCommand.new(0))
	if model.turn != 0 or model.phase != "player":
		return _fail("using an empty loadout slot must not consume a turn")
	return 0


## 朝敌人方向移动 = 自动攻击：撞上敌人格的那一步不是移动，而是转向该方向后出手（AttackCommand(dir)）。
## 没装备 / 能量不足仍无效且不消耗回合（只把朝向转过去），走进空位仍是普通移动。
func _t_move_into_enemy_auto_attacks() -> int:
	# 1) 装备战锤、能量够：朝右边相邻的近战兵 (9,2) 走 → 原地转向右、命中 45 伤、扣 4 能量、耗 1 回合进敌方阶段
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	GxWriteGuard.begin()
	model.set_energy(5)
	model.set_equipped("orange")
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(-1, 0))
	GxWriteGuard.end()
	architecture.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	if model.player_pos != Vector2i(8, 2):
		return _fail("moving into an enemy should attack instead of moving, pos=%s" % str(model.player_pos))
	if model.facing != Vector2i(1, 0):
		return _fail("bumping an enemy should turn facing to that direction (1,0), got %s" % str(model.facing))
	if int(model.enemy_by_id(1).get("hp", -1)) != 35:
		return _fail("hammer bump should deal 45 damage (80 -> 35), got %s" % str(model.enemy_by_id(1).get("hp", -1)))
	if model.energy != 1 or model.turn != 1 or model.phase != "enemy":
		return _fail("auto attack should cost 4 energy, spend 1 turn and enter the enemy phase, got energy=%d turn=%d phase=%s" % [model.energy, model.turn, model.phase])

	# 2) 没装备武器：撞敌人无效且不消耗回合（朝向仍转到撞的方向，给出"在朝那边出手"的反馈）
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	GxWriteGuard.begin()
	model.set_energy(5)
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(-1, 0))
	GxWriteGuard.end()
	architecture.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	if model.player_pos != Vector2i(8, 2) or model.turn != 0 or model.phase != "player":
		return _fail("bumping an enemy without a weapon must not move or spend a turn")
	if int(model.enemy_by_id(1).get("hp", -1)) != 80 or model.energy != 5:
		return _fail("a refused auto attack must not damage or cost energy")
	if model.facing != Vector2i(1, 0):
		return _fail("a refused auto attack should still turn toward the bumped direction, got %s" % str(model.facing))

	# 3) 能量不足：同样无效且不消耗回合
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	GxWriteGuard.begin()
	model.set_energy(2)
	model.set_equipped("blue")
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(-1, 0))
	GxWriteGuard.end()
	architecture.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	if model.energy != 2 or model.turn != 0 or model.phase != "player" or model.player_pos != Vector2i(8, 2):
		return _fail("bumping an enemy without enough energy must be a no-op")
	if int(model.enemy_by_id(1).get("hp", -1)) != 80:
		return _fail("a refused auto attack (no energy) must not damage anyone")

	# 4) AttackCommand(dir) 也能先转向再出手（不等于当前朝向）
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	GxWriteGuard.begin()
	model.set_energy(4)
	model.set_equipped("orange")
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(-1, 0))
	GxWriteGuard.end()
	architecture.send_command(AttackCommand.new(Vector2i(1, 0)))
	if model.facing != Vector2i(1, 0) or int(model.enemy_by_id(1).get("hp", -1)) != 35:
		return _fail("AttackCommand(dir) should turn to dir before swinging, facing=%s hp=%s" % [str(model.facing), str(model.enemy_by_id(1).get("hp", -1))])

	# 5) 走进空位仍是普通移动（顺带把朝向转过去）
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	architecture.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	if model.player_pos != Vector2i(2, 6) or model.facing != Vector2i(1, 0) or model.turn != 1:
		return _fail("stepping into an empty cell should still move normally, pos=%s facing=%s turn=%d" % [str(model.player_pos), str(model.facing), model.turn])
	return 0


## 撞障碍物原地转向（规则书 v0.9）：朝墙 / 死亡宝箱 / 越界按方向键 → 只把朝向转过去，
## 不移动、不耗回合、不触发敌方阶段、不结算四消。朝中立者的转向在 test_biome_npc 里测。
func _t_bump_turns_facing_without_turn_cost() -> int:
	# 1) 撞墙：初始朝右，按左撞墙 → 朝向变左，位置/回合/阶段不变
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	if model.facing != Vector2i(1, 0):
		return _fail("fresh player should face right, got %s" % str(model.facing))
	architecture.send_command(MovePlayerCommand.new(Vector2i(-1, 0)))
	if model.facing != Vector2i(-1, 0):
		return _fail("bumping a wall should turn facing left, got %s" % str(model.facing))
	if model.player_pos != Vector2i(1, 6) or model.turn != 0 or model.phase != "player":
		return _fail("bumping a wall to turn must not move or spend a turn, pos=%s turn=%d phase=%s" % [str(model.player_pos), model.turn, model.phase])
	# 2) 撞越界（无墙边界的盘面）：按上方超出地图 → 朝向变上，其余不变
	architecture = _make_architecture()
	var open_rows: Array[String] = ["bp#", "#op"]
	model = _load_board(architecture, open_rows, Vector2i(0, 0))
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, -1)))
	if model.facing != Vector2i(0, -1) or model.player_pos != Vector2i(0, 0) or model.turn != 0 or model.phase != "player":
		return _fail("bumping out of bounds should only turn facing up, facing=%s pos=%s turn=%d" % [str(model.facing), str(model.player_pos), model.turn])
	# 3) 已经朝着那个方向：再按一次不产生变化（不耗回合）
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, -1)))
	if model.player_pos != Vector2i(0, 0) or model.turn != 0 or model.phase != "player" or model.facing != Vector2i(0, -1):
		return _fail("pressing into the same obstacle again must stay a no-op")
	# 4) 方向合法且目标可走时仍是普通移动（转向由移动本身负责）
	architecture.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	if model.player_pos != Vector2i(1, 0) or model.facing != Vector2i(1, 0) or model.turn != 1:
		return _fail("stepping into a free cell should still move and turn normally, pos=%s facing=%s turn=%d" % [str(model.player_pos), str(model.facing), model.turn])
	return 0


## 棋盘朝向箭头：_facing_angle 平滑逼近 model.facing 的角度，画出来的箭头方向必须与 facing 一致（四方向）。
func _t_board_facing_arrow_follows_model_facing() -> int:
	var view := BattleBoardView.new()
	view.tile_size = 48
	var model := BattleModel.new()
	model.begin_level("facing_test", 4, 4)
	view.set_state(model)
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0)]
	for dir: Vector2i in dirs:
		model.set_facing(dir)
		for _i: int in range(40):
			view.call("_process", 0.05)
		var drawn: Vector2 = Vector2.RIGHT.rotated(float(view.get("_facing_angle")))
		if drawn.dot(Vector2(dir)) < 0.99:
			view.free()
			return _fail("facing arrow should point along %s, drew %s" % [str(dir), str(drawn)])
	view.free()
	return 0


## 敌人触发范围：玩家走进 aggro_range（曼哈顿距离）才开始启动——之前是休眠（不动不打、无红区）；
## 走进范围当回合就警觉并算好意图，紧接着的敌方阶段立刻行动；被打到也会警觉。
func _t_enemy_aggro_range_wakes_on_approach() -> int:
	# 1) 数据表 + 开局都休眠
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	var system := architecture.get_system(BattleSystem) as BattleSystem
	if int(BattleCatalog.enemy("melee").get("aggro_range", 0)) != 4 or int(BattleCatalog.enemy("crossbow").get("aggro_range", 0)) != 6:
		return _fail("catalog aggro ranges should be melee=4 / crossbow=6")
	if bool(model.enemy_by_id(1).get("alerted", true)) or bool(model.enemy_by_id(2).get("alerted", true)):
		return _fail("fresh enemies should start dormant (alerted = false)")
	# 2) 休眠敌人轮到行动时什么都不做（不移动、不攻击、不耗血）
	GxWriteGuard.begin()
	model.begin_enemy_phase()
	GxWriteGuard.end()
	architecture.send_command(ResolveEnemyActionCommand.new(1, Vector2i.ZERO))
	if model.enemy_by_id(1).get("pos", Vector2i.ZERO) != Vector2i(9, 2) or model.player_hp != 100:
		return _fail("a dormant enemy should do nothing when its turn resolves")
	_resolve_enemy_phase(architecture)
	if model.phase != "player" or model.player_hp != 100:
		return _fail("dormant enemies must not move or hurt the player during the enemy phase")
	# 3) 玩家从 (4,6) 往右走到 (5,6)：弩手 (10,5) 距离 6 进触发范围 → 警觉；近战兵 (9,2) 距离 8 仍休眠
	GxWriteGuard.begin()
	model.set_player_pos(Vector2i(4, 6))
	model.set_facing(Vector2i(1, 0))
	model.set_phase("player")
	system.compute_intents(model)
	GxWriteGuard.end()
	if bool(model.enemy_by_id(2).get("alerted", true)) or String(model.enemy_by_id(2).get("intent", {}).get("kind", "")) != "dormant":
		return _fail("crossbow at distance 7 should still be dormant before the step")
	var alert_logs: Array[String] = []
	var handler := func(e: BattleLogEvent) -> void:
		if e.kind == "alert":
			alert_logs.append(e.text)
	architecture.register_event(BattleLogEvent, handler)
	architecture.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	architecture.unregister_event(BattleLogEvent, handler)
	if model.player_pos != Vector2i(5, 6):
		return _fail("player should step right to (5,6), got %s" % str(model.player_pos))
	var crossbow: Dictionary = model.enemy_by_id(2)
	if not bool(crossbow.get("alerted", false)):
		return _fail("crossbow should wake once the player is within aggro range 6")
	var ci: Dictionary = crossbow.get("intent", {})
	if String(ci.get("kind", "")) != "move" or ci.get("dir", Vector2i.ZERO) != Vector2i(-1, 0):
		return _fail("woken crossbow should immediately intend to move toward the player (-1,0), got %s" % str(ci))
	if bool(model.enemy_by_id(1).get("alerted", false)) or String(model.enemy_by_id(1).get("intent", {}).get("kind", "")) != "dormant":
		return _fail("melee at distance 8 should stay dormant")
	if alert_logs.size() != 1 or not alert_logs[0].contains("弩手"):
		return _fail("waking an enemy should log exactly 1 alert for 弩手, got %s" % str(alert_logs))
	# 4) 紧接着的敌方阶段它立刻行动（走到 (9,5)），休眠的近战兵原地不动
	if model.phase != "enemy" or model.turn != 1:
		return _fail("walking into aggro range should still spend 1 turn and enter the enemy phase")
	_resolve_enemy_phase(architecture)
	if model.enemy_by_id(2).get("pos", Vector2i.ZERO) != Vector2i(9, 5):
		return _fail("woken crossbow should move left to (9,5) in the very next enemy phase, got %s" % str(model.enemy_by_id(2).get("pos", Vector2i.ZERO)))
	if model.enemy_by_id(1).get("pos", Vector2i.ZERO) != Vector2i(9, 2):
		return _fail("dormant melee must not move")
	if model.phase != "player":
		return _fail("enemy phase should hand the turn back to the player")
	# 5) 挨打也会警觉：远处直接打伤近战兵 → alerted + 意图不再是 dormant
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	system = architecture.get_system(BattleSystem) as BattleSystem
	GxWriteGuard.begin()
	model.damage_enemy(1, 10)
	GxWriteGuard.end()
	if not bool(model.enemy_by_id(1).get("alerted", false)):
		return _fail("damaging an enemy should mark it alerted")
	GxWriteGuard.begin()
	system.compute_intents(model)
	GxWriteGuard.end()
	if String(model.enemy_by_id(1).get("intent", {}).get("kind", "")) == "dormant":
		return _fail("an alerted enemy should no longer get a dormant intent")
	return 0


## 死亡宝箱是障碍物：不能走进去、挡住敌人与直线攻击/红区、不参与四消连通；相邻仍可交互（chest_near）。
## 全灭后（win 阶段）可以走位绕过宝箱去够掉在远处的宝箱（不耗回合、不进敌方阶段）。
func _t_death_chest_is_obstacle() -> int:
	# --- A. 战斗中击杀近战兵 (9,2) → 原地留宝箱，弩手还活着（玩家回合里验证阻挡） ---
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	var system := architecture.get_system(BattleSystem) as BattleSystem
	GxWriteGuard.begin()
	model.damage_enemy(1, 60)          # melee 80 -> 20
	model.set_energy(10)
	model.set_equipped("orange")
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(1, 0))
	GxWriteGuard.end()
	architecture.send_command(AttackCommand.new())
	if not model.has_chest_at(Vector2i(9, 2)):
		return _fail("killing the melee should leave a chest at (9,2)")
	if model.phase != "enemy":
		return _fail("crossbow is still alive, killing the melee should enter the enemy phase")
	_resolve_enemy_phase(architecture)
	if model.phase != "player":
		return _fail("enemy phase should hand the turn back to the player")
	# 1) 宝箱格对玩家和敌人都不可进入
	if system.is_free_cell(model, Vector2i(9, 2)):
		return _fail("a death chest cell must not be walkable for the player")
	if system.is_free_for_enemy(model, Vector2i(9, 2), 2):
		return _fail("a death chest cell must not be walkable for enemies")
	# 2) 玩家朝宝箱走：被挡住，原地不动、不耗回合，只把朝向转过去
	GxWriteGuard.begin()
	model.set_facing(Vector2i(-1, 0))
	GxWriteGuard.end()
	var turn_before: int = model.turn
	architecture.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	if model.player_pos != Vector2i(8, 2) or model.turn != turn_before or model.phase != "player":
		return _fail("walking into a death chest cell must be a no-op, got pos=%s turn=%d phase=%s" % [str(model.player_pos), model.turn, model.phase])
	if model.facing != Vector2i(1, 0):
		return _fail("bumping a death chest should turn facing toward it without spending a turn, got %s" % str(model.facing))
	# 3) 站在宝箱旁边仍能交互到它
	var near_chest: Dictionary = model.chest_near(model.player_pos, 1)
	if near_chest.is_empty() or near_chest.get("pos", Vector2i.ZERO) != Vector2i(9, 2):
		return _fail("standing next to the chest should still find it for E interaction, got %s" % str(near_chest))
	# 4) 直线攻击被宝箱截断：玩家在 (6,2) 朝右的连弩只打到 (7,2),(8,2)，打不到宝箱后面的 (9,2)
	var line_cells: Array[Vector2i] = system.weapon_cells(model, "purple", Vector2i(6, 2), Vector2i(1, 0))
	if line_cells.has(Vector2i(9, 2)) or line_cells.size() != 2:
		return _fail("a death chest should block line3 shots, got %s" % str(line_cells))
	# 5) 敌人直线红区同样被宝箱截断（(10,2) 朝左打 (8,2)：第一格 (9,2) 是宝箱 → 红区为空）
	var red_cells: Array[Vector2i] = system.enemy_attack_cells(model, Vector2i(10, 2), "line3", Vector2i(8, 2))
	if not red_cells.is_empty():
		return _fail("a death chest should block enemy line3 red-zone cells, got %s" % str(red_cells))
	# 6) 敌人寻路绕不过被宝箱堵死的直线：朝玩家走一步返回零（贪心前方被挡）
	if system._step_towards(model, Vector2i(10, 2), Vector2i(8, 2)) != Vector2i.ZERO:
		return _fail("a death chest between enemy and player should block the greedy step")
	# 7) 宝箱格不参与四消连通
	if not system.find_player_matches(model, Vector2i(9, 2)).is_empty():
		return _fail("a death chest cell should not act as a four-match hub")

	# --- B. 全灭后的 win 阶段：可以走位绕过宝箱（不耗回合），但宝箱格仍走不上去 ---
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	GxWriteGuard.begin()
	model.damage_enemy(1, 60)          # melee 80 -> 20
	model.damage_enemy(2, 999)         # crossbow dead → 宝箱 (10,5)
	model.set_energy(10)
	model.set_equipped("orange")
	model.set_player_pos(Vector2i(8, 2))
	model.set_facing(Vector2i(1, 0))
	GxWriteGuard.end()
	architecture.send_command(AttackCommand.new())
	if model.phase != "win" or not model.has_chest_at(Vector2i(9, 2)):
		return _fail("killing the last enemy should enter win phase and leave a chest at (9,2)")
	var win_turn: int = model.turn
	architecture.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	if model.player_pos != Vector2i(8, 2):
		return _fail("a chest cell should still block movement in win phase")
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, 1)))
	if model.player_pos != Vector2i(8, 3):
		return _fail("win phase should allow walking around to reach chests, got %s" % str(model.player_pos))
	if model.phase != "win":
		return _fail("walking in win phase must stay in win phase, got '%s'" % model.phase)
	if model.turn != win_turn:
		return _fail("walking in win phase should not spend a turn (turn %d -> %d)" % [win_turn, model.turn])
	architecture.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	if model.player_pos != Vector2i(9, 3):
		return _fail("win phase should walk right to (9,3), got %s" % str(model.player_pos))
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, -1)))
	if model.player_pos != Vector2i(9, 3):
		return _fail("the chest at (9,2) should still block stepping up onto it")
	if model.chest_near(model.player_pos, 1).is_empty():
		return _fail("standing at (9,3) should be adjacent to the chest at (9,2)")
	return 0


func _t_flow_has_battle_scene() -> int:
	var script: Script = load("res://core/game_flow.gd") as Script
	var constants: Dictionary = script.get_script_constant_map()
	var scenes: Dictionary = constants.get("PHASE_SCENES", {})
	if not scenes.has(&"main") or not scenes.has(&"battle"):
		return _fail("GameFlow should map both main and battle phases")
	for phase: StringName in scenes:
		if not ResourceLoader.exists(String(scenes[phase])):
			return _fail("phase '%s' points to a missing scene" % phase)
	return 0
