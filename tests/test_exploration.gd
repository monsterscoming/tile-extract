extends SceneTree
## 探索、配装和多区域战斗回归。
var failures := 0
var a := GameArchitecture.new()
var m: BattleModel


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok:
		print("FAIL: ", what)
		failures += 1


func _run() -> void:
	a.initialize()
	m = a.get_model(BattleModel) as BattleModel
	var loot := a.get_model(LootModel) as LootModel
	var system := a.get_system(BattleSystem) as BattleSystem
	var small := load("res://core/data/relay.tres") as RaidRoom
	for x: int in range(3):
		for y: int in range(3):
			for z: int in range(3):
				var kit := Vector3i(x, y, z)
				a.send_command(PrepareRaidCommand.new(small, kit))
				a.send_command(SetupBattleCommand.new("field", small))
				check(m.kit == kit and m.equipped_color == BattleCatalog.COLOR_ORDER[x], "primary")
				check(m.player_max_hp == FieldKit.HP[y] and m.energy == FieldKit.ENERGY[y], "armor")
				var expected := int(BattleCatalog.weapon(m.equipped_color)["damage"]) + (10 if z == 0 else 0)
				check(m.weapon_damage() == expected, "damage")
				a.send_command(PrepareRaidCommand.new(small, Vector3i(0, 0, 0)))
				check(m.kit == kit, "cannot change during raid")
				a.send_command(FinishRaidCommand.new(true))
	for name: String in ["basin", "tidal"]:
		var room := load("res://core/data/" + name + ".tres") as RaidRoom
		check(room.problem() == "", name + room.problem())
		if not room.problem().is_empty():
			continue
		# 探索记忆在晴朗天气下测（v1.3：内置沉雾矿谷为浓雾，雾天只看得清玩家周围一圈、不保留探索记忆；见 test_weather）
		room = room.duplicate(true) as RaidRoom
		room.weather = "clear"
		a.send_command(PrepareRaidCommand.new(room, Vector3i(1, 0, 1)))
		a.send_command(SetupBattleCommand.new("field", room))
		check(m.width > 40 and m.height > 24 and m.enemy_count() >= 7, "multiple areas")
		check(m.known(room.spawn) and not m.known(room.exit_cell), "initial fog")
		check(m.get_chests().size() >= 6 and m.pads.size() >= 6, "rich objects")
		var initial_area := room.area_at(room.spawn)
		var start_cells := m.explored.size()
		var view := BattleBoardView.new()
		view.size = Vector2(1280, 720)
		view.room = room
		root.add_child(view)
		view.set_state(m)
		var before := view.camera_origin()
		check(view.tile_size >= 48, "do not squeeze map")
		GxWriteGuard.begin()
		m.set_player_pos(room.exit_cell)
		GxWriteGuard.end()
		view.set_state(m)
		view._process(0.2)
		check(before != view.camera_origin(), "camera follows")
		check(m.known(room.spawn) and m.known(room.exit_cell) and m.explored.size() > start_cells, "map remembers")
		check(room.area_at(room.exit_cell) != initial_area, "new zone")
		# v1.3 假血：受伤后血条先保留旧血量（亮色滞留块），等待 GHOST_HOLD 后按 max_hp / GHOST_DRAIN_TIME 排空到真实血量
		var hp_before: int = m.player_hp
		GxWriteGuard.begin()
		m.set_player_hp(hp_before - 25)
		GxWriteGuard.end()
		view._process(0.05)
		check(int(view.call("_ghost_of", "player", m.player_hp, m.player_max_hp)) == hp_before, "damage ghost holds old hp")
		for i: int in range(30):
			view._process(0.05)
		check(int(view.call("_ghost_of", "player", m.player_hp, m.player_max_hp)) == m.player_hp, "damage ghost drains to real hp")
		GxWriteGuard.begin()
		m.set_player_hp(hp_before)
		GxWriteGuard.end()
		view._process(0.05)
		check(int(view.call("_ghost_of", "player", m.player_hp, m.player_max_hp)) == hp_before, "heal/reset snaps ghost to real hp")
		view.free()
		var kinds := {}
		GxWriteGuard.begin()
		for cell: Vector2i in m.pads.keys():
			var kind: String = m.pads[cell]
			m.set_player_hp(55)
			m.set_energy(0)
			m.set_player_pos(cell)
			kinds[kind] = true
			check(not m.pads.has(cell), "once")
			if kind == "spike":
				check(m.player_hp == 43, "hazard")
			if kind == "med":
				check(m.player_hp == 85, "healing")
			if kind == "power":
				check(m.energy == 5, "battery")
		var enemy := m.get_enemies()[0]
		m.damage_enemy(enemy["id"], 999)
		system.sync_death_chests(m, loot)
		GxWriteGuard.end()
		check(kinds.size() == 3, "all pads")
		var ids := {}
		for box: Dictionary in m.get_chests():
			var id: int = box["container_id"]
			check(not ids.has(id) and not loot.get_container(id).is_empty(), "unique field and death chest ids")
			ids[id] = true
		check(system.enemy_attack_cells(m, room.spawn, "pulse", room.exit_cell).size() > 4, "warden telegraph")
		a.send_command(FinishRaidCommand.new(true))
	a.deinitialize()
	print("EXPLORATION: all passed" if failures == 0 else "EXPLORATION: %d failures" % failures)
	quit(0 if failures == 0 else 1)
