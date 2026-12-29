extends SceneTree
## 只在内存中布置场景，不读取或写回玩家工单和档案。
const Readout := preload("res://scenes/ui/raid_hud_quests.gd")
const Hud := preload("res://scenes/ui/raid_hud.gd")
var failed := 0


class TestLibrary:
	static func all_tasks() -> Array:
		return [{"id":"dispatch", "title":"交班簿", "metric":"stages", "target":2,
			"stages":[{"goal":"collect", "x":3, "y":4}, {"goal":"talk"}]}]

	static func objective(_task: Dictionary, progress: int) -> String:
		return ["北岭 · 带回工牌", "家属院 · 找值班员"][progress]


class TestReader extends Readout:
	var reached := {}

	func _done(_battle: BattleModel) -> Dictionary:
		return reached


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, text: String) -> void:
	if not ok:
		failed += 1
		print("FAIL: ", text)


func _frames(n: int = 3) -> void:
	for i: int in range(n):
		await process_frame


func _stage_changes() -> void:
	var ops := OperationsModel.new()
	var battle := BattleModel.new()
	var reader := TestReader.new()
	reader._library = TestLibrary
	ops.accepted.assign(["dispatch"])
	ops.tracked = "dispatch"
	reader.begin_raid(ops, battle)
	var first := reader.tracked(ops, battle)
	_check(first.icon == "collect" and first.count == "0/2" and first.tip.contains("北岭"), "first objective")
	_check(reader.changes(ops, battle).is_empty(), "silent start")
	reader.reached.dispatch = true
	var pending := reader.tracked(ops, battle)
	_check(pending.pending and pending.icon == "extract" and pending.fraction == 0.0, "pending is not credited")
	_check(reader.changes(ops, battle).size() == 1 and reader.changes(ops, battle).is_empty(), "notify once")
	_check(reader.settlement(ops, battle, false)[0].contains("未撤离") and ops.progress.is_empty(), "failure not credited")
	ops.progress.dispatch = 1
	battle.report = {"success":true}
	var second := reader.tracked(ops, battle)
	_check(second.count == "1/2" and second.icon == "talk" and second.tip.contains("家属院"), "stage advances")
	_check(reader.settlement(ops, battle, true)[0].contains("家属院"), "next stage in report")
	ops.claimed.append("dispatch")
	_check(reader.tracked(ops, battle).is_empty(), "no stale badge")


func _run() -> void:
	_stage_changes()
	var arch := GameArchitecture.get_instance()
	var model := arch.get_model(BattleModel) as BattleModel
	var rig := arch.get_model(RigModel) as RigModel
	var opts := arch.get_model(SettingsModel) as SettingsModel
	var ops := arch.get_model(OperationsModel) as OperationsModel
	arch.send_command(RigCommand.new())
	var room := (load("res://core/data/relay.tres") as RaidRoom).duplicate(true) as RaidRoom
	room.weather = "rain"
	room.turn_pickups = 0
	room.exit_conditions.assign([{"type":"flag", "flag":"gate", "label":"开闸"}])
	arch.send_command(PrepareRaidCommand.new(room, rig.current()))
	var err := change_scene_to_file("res://scenes/battle.tscn")
	await _frames(5)
	if err != OK or current_scene == null or current_scene.get("_model") == null:
		print("FAIL: real battle failed to initialize")
		quit(1)
		return
	var scene := current_scene
	var hud := scene.get_node("%Hud") as Hud
	var bar := scene.get_node("%HudQuickBar") as QuickBar
	var toast := scene.get("_toast") as BattleToast
	_check(hud._sheet != null and hud._sheet.get_size() == Vector2(128, 64) and Hud.MARKS.size() == 32, "32 original marks")
	_check(hud._weather == "rain" and hud._clock == str(model.turn_limit), "live weather and clock")
	_check(not hud._has_point(hud.size / 2) and bar.position.x < 40, "center open")
	_check(toast.active_texts().is_empty(), "no opening toast")
	_check(not scene.get_node("%FieldTaskObjective").is_visible_in_tree(), "task text off board")
	_check(hud._get_tooltip(Vector2(46, 38)).contains(WeatherCatalog.desc_of("rain")), "station hover includes weather")
	for tip: Dictionary in hud._tips:
		_check(Rect2(Vector2.ZERO, hud.size).encloses(tip.rect), "HUD clipped: " + tip.text)
		_check(tip.rect.end.y <= 84 or tip.rect.position.y >= hud.size.y - 180, "keep playfield clear")
	var before := model.turn
	arch.send_command(OpenPhoneDirectoryCommand.new("raid"))
	await _frames()
	_check(not hud.visible and scene.get("_phone_layer").mode() == "directory", "telephone owns input and display")
	arch.send_command(ClosePhoneCommand.new())
	await _frames()
	_check(hud.visible and model.turn == before, "0-turn telephone restores HUD")
	var keys := SettingsModel.KEYS.duplicate()
	keys["上"] = KEY_I
	keys["交互"] = KEY_G
	keys["背包"] = KEY_B
	keys["地图"] = KEY_N
	keys["补给一"] = KEY_7
	keys["弹反"] = KEY_Q
	GxWriteGuard.begin()
	opts.set_options(opts.prefs, keys)
	model.set_player_pos(room.cache_cell + Vector2i.LEFT)
	model.add_status("drag", 2)
	GxWriteGuard.end()
	await _frames()
	_check(hud.prompts.size() > 0 and hud.prompts[0].icon == "search" and hud.prompts[0].key == "G", "search uses binding")
	_check(bar._keys[0] == "7" and bar.slot_at(Vector2(52, 11)) == 1 and bar.slot_at(Vector2(48, 11)) == -1, "slot gaps and keys")
	_check(hud._equipment.back().icon == "drag" and hud._equipment.back().count == "2", "timed debuff")
	scene.call("_map_toggle")
	await _frames()
	var help: String = scene.get_node("%MapKeys").text
	_check(help.contains("I ") and help.contains("Q ") and help.contains("G ") and help.contains("B "), "map uses remapped keys")
	_check(scene.get_node("%Conditions").text.contains(WeatherCatalog.desc_of("rain")), "map weather")
	_check(scene.get_node("%ExitNotes").text.contains("开闸"), "map unmet condition")
	_check(scene.get_node("%CloseMap").text.ends_with("N"), "map binding")
	_check(not scene.get_node("%Chart").get_global_rect().intersects(scene.get_node("%FieldNotes").get_global_rect()), "chart and notes separated")
	if not ops.tracked.is_empty() and ops.tracked in ops.accepted:
		_check(not scene.get_node("%FieldTaskObjective").text.is_empty(), "tracked objective")
	scene.call("_map_toggle")
	scene.call("_toggle_chest")
	_check(scene.get_node("%ChestCloseButton").text.ends_with("G"), "single chest close key")
	scene.call("_close_chest")
	GxWriteGuard.begin()
	model.set_player_pos(room.exit_cell)
	model.set_turn(model.turn_limit - 5)
	model.set_energy(3)
	GxWriteGuard.end()
	await _frames()
	_check(hud._urgent and hud._clock == "5" and hud.prompts.back().icon == "lock", "urgent and locked")
	var threatened: Array[Vector2i] = [model.player_pos]
	scene.set("_window_cells", threatened)
	scene.set("_window_active", true)
	hud.window_total = 0.95
	scene.set("_window_remaining", 0.475)
	scene.call("_refresh_hud_extract")
	_check(hud.prompts[0].icon == "parry" and hud.prompts[0].key == "Q" and not hud._show_keys, "parry overrides extraction")
	_check(is_equal_approx(hud._window, 0.5), "extended reaction window is half spent")
	GxWriteGuard.begin()
	model.set_energy(0)
	GxWriteGuard.end()
	scene.call("_refresh_hud_extract")
	_check(not hud.prompts.any(func(row: Dictionary) -> bool: return row.icon == "parry"), "no unaffordable parry")
	scene.set("_window_active", false)
	GxWriteGuard.begin()
	model.set_flag("gate")
	model.exit_progress = 1
	GxWriteGuard.end()
	scene.call("_refresh")
	_check(hud.prompts.back().icon == "extract" and is_equal_approx(float(hud.prompts.back().fraction), 1.0 / model.exit_required), "actual extraction progress")
	_check(model.turn == model.turn_limit - 5, "UI consumes no turn")
	toast.show_message("同一提示")
	toast.show_message("同一提示")
	_check(toast.active_texts().count("同一提示") == 1, "deduplicate")
	toast._process(3.0)
	_check(toast.active_texts().is_empty() and not toast.visible, "toast expires")
	arch.send_command(FinishRaidCommand.new(true))
	scene.call("_show_report")
	await _frames(6)
	var ui := root.get_node("UIManager")
	var panel: Control = ui.get_top()
	_check(panel != null and panel.get_node("%Details").text.contains("用时"), "report details retained")
	if panel != null:
		_check(panel.get_node("%Details").get_parent().size.y > 0, "report readable")
		_check(panel.get_node("%Accept").get_global_rect().end.y <= root.get_visible_rect().size.y, "return button visible")
		ui.pop_panel()
	# 同 field_flow：让真实结算提示音自然离开混音队列，避免退出时仍持有 WAV。
	var sound := scene.get("sfx_fail") as AudioStream
	scene.queue_free()
	await _frames()
	if sound != null:
		await create_timer(sound.get_length() + 0.3, true, false, true).timeout
	print("RAID_HUD: all passed" if failed == 0 else "RAID_HUD: %d failures" % failed)
	quit(0 if failed == 0 else 1)
