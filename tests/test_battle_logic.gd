extends SceneTree
## 项目层回归：战斗（D1）—— 关卡加载、移动/三消充能、攻击耗能/击杀/胜负、敌人意图、闪避/弹反/受击。
## Run: godot --headless --path . --script res://tests/test_battle_logic.gd

var _done := false
var _architectures: Array[GxArchitecture] = []


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var failures := 0
	failures += _t_setup_loads_level()
	failures += _t_move_wall_noop_and_match_trigger()
	failures += _t_attack_energy_damage_kill_and_win()
	failures += _t_dodge_parry_hit_and_whiff()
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
	architecture.register_system(BattleSystem.new())
	return architecture


func _fresh() -> GxArchitecture:
	var architecture := _make_architecture()
	architecture.send_command(SetupBattleCommand.new("demo_room"))
	return architecture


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
	if model.width != 12 or model.height != 8:
		return _fail("demo level should be 12x8")
	if model.player_pos != Vector2i(1, 6):
		return _fail("player should spawn at (1,6), got %s" % str(model.player_pos))
	if model.player_hp != 100 or model.energy != 0 or model.equipped_color != "":
		return _fail("initial player state should be hp 100 / energy 0 / no weapon")
	if model.phase != "player" or model.turn != 0:
		return _fail("battle should start in player phase on turn 0")
	if not model.is_wall(Vector2i(0, 0)):
		return _fail("border cells should be walls")
	if model.tile_color(Vector2i(3, 2)) != "blue" or model.tile_color(Vector2i(6, 2)) != "orange" or model.tile_color(Vector2i(2, 4)) != "purple":
		return _fail("charge tiles should load with their colors")
	if model.tile_color(Vector2i(1, 6)) != "":
		return _fail("player spawn should be a floor tile")
	if model.enemy_count() != 2:
		return _fail("demo level should spawn 2 enemies")
	var intents_ok: bool = true
	for enemy: Dictionary in model.get_enemies():
		if String(enemy.get("intent", {}).get("kind", "")) != "move":
			intents_ok = false
	if not intents_ok:
		return _fail("enemies should start with a move intent (counter = period - 1)")
	var melee: Dictionary = model.enemy_by_id(1)
	if melee.get("pos", Vector2i.ZERO) != Vector2i(9, 2):
		return _fail("melee enemy should spawn at (9,2)")
	var dir: Vector2i = melee.get("intent", {}).get("dir", Vector2i.ZERO)
	if dir != Vector2i(-1, 0):
		return _fail("melee should intend to step toward the player (left), got %s" % str(dir))
	return 0


func _t_move_wall_noop_and_match_trigger() -> int:
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	var system := architecture.get_system(BattleSystem) as BattleSystem
	# 撞墙：无效且不消耗回合
	architecture.send_command(MovePlayerCommand.new(Vector2i(-1, 0)))
	if model.player_pos != Vector2i(1, 6) or model.turn != 0 or model.phase != "player":
		return _fail("walking into a wall must not consume a turn")
	# 向上走到 (1,5) 地板：算 1 回合 → 敌方阶段
	architecture.send_command(MovePlayerCommand.new(Vector2i(0, -1)))
	if model.player_pos != Vector2i(1, 5) or model.turn != 1 or model.phase != "enemy":
		return _fail("a valid move should spend 1 turn and enter the enemy phase")
	if model.facing != Vector2i(0, -1):
		return _fail("facing should follow the last move")
	_resolve_enemy_phase(architecture)
	if model.phase != "player":
		return _fail("enemy phase should hand the turn back to the player")
	# 向右踩到紫色组（(2,5),(3,5),(2,4) 三连）：能量 +3、装备紫色（连弩）
	architecture.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	if model.player_pos != Vector2i(2, 5):
		return _fail("player should step onto (2,5)")
	if model.energy != 3:
		return _fail("a 3-tile match should grant 3 energy, got %d" % model.energy)
	if model.equipped_color != "purple":
		return _fail("equipped slot should become purple, got '%s'" % model.equipped_color)
	if model.turn != 2:
		return _fail("turn should be 2 after two player actions")
	if model.phase != "enemy":
		return _fail("a match move should still hand over to the enemy phase")
	if system.find_group_cells(model, 3).is_empty():
		return _fail("refilled board must keep at least one >=3 group")
	if model.tile_color(Vector2i(2, 5)) == "":
		return _fail("matched tiles should be refilled with a color, not left empty")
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
	return 0


func _t_dodge_parry_hit_and_whiff() -> int:
	# 弩手（id 2）放在 (7,5)，玩家 (8,5)：line3 朝右打 (8,5)-(10,5)
	var setup_move := func(model: BattleModel, system: BattleSystem) -> Dictionary:
		GxWriteGuard.begin()
		model.set_player_pos(Vector2i(8, 5))
		model.set_facing(Vector2i(-1, 0))
		model.set_enemy_pos(2, Vector2i(7, 5))
		model.set_enemy_counter(2, 0)
		system.compute_intents(model)
		model.set_phase("enemy")
		model.clear_acted()
		var intent: Dictionary = model.enemy_by_id(2).get("intent", {})
		GxWriteGuard.end()
		return intent

	# 0) 意图应为攻击，红区含 (8,5)/(9,5)/(10,5)
	var architecture := _fresh()
	var model := architecture.get_model(BattleModel) as BattleModel
	var system := architecture.get_system(BattleSystem) as BattleSystem
	var intent: Dictionary = setup_move.call(model, system)
	if String(intent.get("kind", "")) != "attack":
		return _fail("crossbow with counter 0 should intend to attack")
	var cells: Array = intent.get("cells", [])
	if not (cells.has(Vector2i(8, 5)) and cells.has(Vector2i(9, 5)) and cells.has(Vector2i(10, 5))):
		return _fail("line3 red zone should cover (8,5),(9,5),(10,5), got %s" % str(cells))
	if int(intent.get("damage", 0)) != 15:
		return _fail("crossbow attack damage should be 15")

	# 1) 受击：不按方向键 → 吃 15 伤害
	architecture.send_command(ResolveEnemyActionCommand.new(2, Vector2i.ZERO))
	if model.player_hp != 85:
		return _fail("a hit should deal 15 damage (100 -> 85), got %d" % model.player_hp)

	# 2) 完美闪避：按 ↑ 走到 (8,4)，在红区外 → 0 伤害
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	system = architecture.get_system(BattleSystem) as BattleSystem
	setup_move.call(model, system)
	architecture.send_command(ResolveEnemyActionCommand.new(2, Vector2i(0, -1)))
	if model.player_pos != Vector2i(8, 4):
		return _fail("window move should relocate the player to (8,4), got %s" % str(model.player_pos))
	if model.player_hp != 100:
		return _fail("a perfect dodge should take 0 damage, got hp %d" % model.player_hp)
	if int(model.enemy_by_id(2).get("hp", 0)) != 55:
		return _fail("dodging should not hurt or help the enemy")

	# 3) 弹反：按 → 走进红区 (9,5) → 反弹 15 给弩手（55 → 40）+ 硬直（下次行动变 wait）
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	system = architecture.get_system(BattleSystem) as BattleSystem
	setup_move.call(model, system)
	architecture.send_command(ResolveEnemyActionCommand.new(2, Vector2i(1, 0)))
	var crossbow: Dictionary = model.enemy_by_id(2)
	if int(crossbow.get("hp", 0)) != 40:
		return _fail("parry should reflect 15 damage (55 -> 40), got %s" % str(crossbow.get("hp", -1)))
	if not bool(crossbow.get("staggered", false)):
		return _fail("a successful parry should stagger the attacker")
	if model.player_hp != 100:
		return _fail("a parry should take 0 damage")
	_resolve_enemy_phase(architecture)
	if model.phase != "player":
		return _fail("enemy phase should end after all enemies acted")
	if String(model.enemy_by_id(2).get("intent", {}).get("kind", "")) != "wait":
		return _fail("a staggered enemy should waste its next action (intent = wait)")

	# 4) 打空：意图亮出后玩家先走出红区（模拟上一回合已离开）→ 伤害 0
	architecture = _fresh()
	model = architecture.get_model(BattleModel) as BattleModel
	system = architecture.get_system(BattleSystem) as BattleSystem
	setup_move.call(model, system)
	GxWriteGuard.begin()
	model.set_player_pos(Vector2i(8, 4))
	GxWriteGuard.end()
	architecture.send_command(ResolveEnemyActionCommand.new(2, Vector2i.ZERO))
	if model.player_hp != 100:
		return _fail("an attack that misses its red zone should deal 0 damage")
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
