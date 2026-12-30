extends SceneTree
## 真实场景回归：正常启动、选图、装备、暂停、出击、原始地图走位、拾取、撤离、回大厅。
## 不直接设置玩家坐标、敌人状态或背包数据。
var _failures := 0
var _ui: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL: ", msg)


func _frames(count: int = 4) -> void:
	for i: int in range(count):
		await process_frame


func _key(code: Key) -> void:
	var press := InputEventKey.new()
	press.pressed = true
	press.keycode = code
	root.push_input(press, true)
	var release := press.duplicate() as InputEventKey
	release.pressed = false
	root.push_input(release, true)
	await _frames(2)
	var deadline := Time.get_ticks_msec() + 5000
	while current_scene != null and current_scene.name == "Battle" and current_scene.get("_busy") == true:
		if Time.get_ticks_msec() > deadline:
			_check(false, "action is stuck")
			return
		await process_frame


func _press(owner: Node, id: String) -> void:
	var button := owner.get_node_or_null("%" + id) as Button
	_check(button != null and button.is_visible_in_tree() and not button.disabled, id)
	if button != null:
		button.pressed.emit()


func _run() -> void:
	Engine.time_scale = 6.0
	_ui = root.get_node("UIManager")
	change_scene_to_file("res://scenes/start.tscn")
	await _frames()
	_press(current_scene, "StartButton")
	await _frames()
	_check(current_scene.name == "Main", "enter main")
	var main := current_scene
	var loot := GameArchitecture.get_instance().get_model(LootModel) as LootModel
	_check(main.find_child("ContainersFlow") == null and main.find_child("SupplyWindow") == null, "no lobby loot faucet")
	var maps := main.get_node("%MapPick") as OptionButton
	_check(maps.item_count >= 3, "available maps")
	var training := maps.get_item_index(main.get("maps").find(load("res://core/data/relay.tres")))
	_check(training >= 0, "training room selectable")
	maps.select(training)
	maps.item_selected.emit(training)
	var armor := main.get_node("%ArmorSocket") as GridGridView
	var stash := main.get_node("%StashGrid") as GridGridView
	var plate := stash.payload_at(Vector2(120,24))
	_check(plate != null and plate.def_id == "kit_plate", "issued plate")
	if plate != null:
		_check(main.call("_drop", armor, stash, plate, Vector2i.ZERO), "equip from stash")
	_press(main, "MenuButton")
	_press(_ui.get_top(), "SettingsButton")
	_check(loot.get_containers().is_empty() and loot.turns_used == 0, "no test containers registered")
	await _key(KEY_ESCAPE)
	_check(_ui.stack_size() == 1 and _ui.get_top().scene_file_path == "res://scenes/ui/pause_panel.tscn", "Esc closes only settings")
	await _key(KEY_ESCAPE)
	_check(_ui.stack_size() == 0, "resume")
	await _key(KEY_M)
	_check(main.get_node("%Deployment").visible, "wall map opens deployment")
	_press(main, "BattleButton")
	_press(_ui.get_top(), "Cancel")
	await _frames()
	_check(main.get_node("%Deployment").visible, "cancel briefing returns to the map")
	_press(main, "BattleButton")
	_press(_ui.get_top(), "Accept")
	await _frames()
	_check(current_scene.name == "Battle", "enter battle")
	var m := GameArchitecture.get_instance().get_model(BattleModel) as BattleModel
	var pack := GameArchitecture.get_instance().get_model(BackpackModel) as BackpackModel
	var view := current_scene.get_node("%Board") as BattleBoardView
	_check(m.player_max_hp == 130 and m.energy == 4 and m.level_id == "北岭中继站", "load selected room and armor")
	_check(current_scene.find_child("Status") == null and current_scene.find_child("Objective") == null, "no sidebar")
	_check(not current_scene.get_node("%Atlas").visible, "immersive by default")
	await _key(KEY_M)
	_check(current_scene.get_node("%Atlas").visible, "map opens")
	await _key(KEY_D)
	_check(m.turn == 0, "map blocks movement")
	await _key(KEY_ESCAPE)
	_check(not current_scene.get_node("%Atlas").visible, "Esc closes map only")
	var old_size := view.size
	var old_tile := view.tile_size
	view.size *= 0.8
	_check(view.tile_size < old_tile, "resize should shrink board")
	view.size = old_size
	await _key(KEY_F)
	_check(m.turn == 0, "F key no longer extracts (v1.1 auto extraction)")
	for key: Key in [KEY_D, KEY_D, KEY_W, KEY_W]:
		await _key(key)
	await _key(KEY_F)
	current_scene.call("_open_pause")
	var before_pause := m.turn
	current_scene.get_node("%ChestSearchTimer").timeout.emit()
	_check(m.turn == before_pause, "pause freezes real chest timer")
	await _key(KEY_ESCAPE)
	var deadline := Time.get_ticks_msec() + 4000
	while not current_scene.get_node("%ChestGrid").is_visible_in_tree() and Time.get_ticks_msec() < deadline:
		await process_frame
	var cid := BattleModel.CHEST_CONTAINER_BASE
	# 北岭开局四连会清掉 (4,6) 的污染色块 → 挂「滞重」2 次行动：前两步各多耗 1 回合（4 步共 6 回合），搜索 2 步 → 8
	_check(m.turn == 8 and loot.get_loot(cid).size() == 1, "two automatic search steps")
	var grid := current_scene.get_node("%ChestGrid") as GridGridView
	var reveal_turn := m.turn
	var reveal_deadline := Time.get_ticks_msec() + 5000
	while grid.payload_at(Vector2(12, 12)) == null and Time.get_ticks_msec() < reveal_deadline:
		await process_frame
	_check(m.turn == reveal_turn, "loot reveal does not consume a turn")
	var payload := grid.payload_at(Vector2(12, 12))
	if payload != null:
		grid.item_double_clicked.emit(payload, Vector2.ZERO)
	_check(pack.item_count() == 1, "chest to inventory")
	await _key(KEY_F)
	for i: int in range(3):
		await _key(KEY_W)
	for i: int in range(7):
		await _key(KEY_D)
	_check(m.player_pos == m.exit_cell, "walk to extraction")
	# v1.1：站在开放的撤离点上自动读条（ExtractTimer 每拍自动 AdvanceRaidCommand(true)，不用按 F）
	var extract_deadline := Time.get_ticks_msec() + 15000
	while m.phase != "extracted" and m.report.is_empty() and Time.get_ticks_msec() < extract_deadline:
		await process_frame
	_check(m.phase == "extracted" and m.turn == 21, "successful extraction (auto countdown without F)")
	_check(m.report.get("value", 0) > 0 and _ui.stack_size() == 1, "report and loot")
	if _ui.stack_size() > 0:
		_press(_ui.get_top(), "Accept")
	await _frames()
	_check(current_scene.name == "Main" and _ui.stack_size() == 0 and pack.item_count() == 1, "back to lobby with item")
	_check(current_scene.get_node("%MapPick").selected == training and current_scene.get_node("%ArmorSocket").payload_at(Vector2(38,38)).def_id == "kit_plate", "selection retained on return")
	Engine.time_scale = 1.0
	# 音频混音线程不受模拟时钟倍率影响。让最后的结算提示音退出播放队列。
	root.get_node("AudioManager").stop_all_sfx()
	await create_timer(1.1, true, false, true).timeout
	print("FIELD_FLOW: all passed" if _failures == 0 else "FIELD_FLOW: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
