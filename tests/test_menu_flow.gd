extends SceneTree
## 项目层回归：开始/暂停/设置菜单 —— SettingsModel 读写、SetMasterVolumeCommand、
## GameFlow 新增的 start 阶段映射、Request/Return 流程事件。
## Run: godot --headless --path . --script res://tests/test_menu_flow.gd

var _done := false
var _architectures: Array[GxArchitecture] = []
var _nodes: Array[Node] = []


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var failures := 0
	failures += _t_settings_model_clamps_and_bumps()
	failures += _t_settings_has_four_supply_keys()
	failures += _t_display_defaults_fill_screen()
	failures += _t_set_master_volume_command_updates_model()
	failures += _t_audio_preferences_apply_to_buses()
	failures += _t_flow_has_start_scene()
	failures += _t_start_game_requested_event_fires()
	failures += _t_return_to_start_event_fires()
	failures += _t_pause_and_settings_panels_are_control_and_push_safely()
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()
	for architecture: GxArchitecture in _architectures:
		if is_instance_valid(architecture):
			architecture.deinitialize()
	GameArchitecture.reset_instance()
	GxArchitecture.clear_default()
	if failures > 0:
		print("MENU_FLOW_TEST: %d failure(s)" % failures)
		quit(1)
	else:
		print("MENU_FLOW_TEST: all passed")
		quit(0)
	return true


func _fail(label: String) -> int:
	print("  FAIL: %s" % label)
	return 1


func _make_architecture() -> GxArchitecture:
	var architecture := GxArchitecture.new()
	_architectures.append(architecture)
	architecture.initialize()
	architecture.register_utility(AudioBusUtility.new())
	architecture.register_model(SettingsModel.new())
	return architecture


func _t_settings_model_clamps_and_bumps() -> int:
	var architecture := _make_architecture()
	var model := architecture.get_model(SettingsModel) as SettingsModel
	if model.master_volume != 1.0:
		return _fail("SettingsModel default master_volume should be 1.0, got %s" % model.master_volume)
	var before: int = int(model.revision.get_value())
	GxWriteGuard.begin()
	model.set_master_volume(2.0)
	GxWriteGuard.end()
	if model.master_volume != 1.0:
		return _fail("set_master_volume(2.0) should clamp to 1.0, got %s" % model.master_volume)
	GxWriteGuard.begin()
	model.set_master_volume(-5.0)
	GxWriteGuard.end()
	if model.master_volume != 0.0:
		return _fail("set_master_volume(-5.0) should clamp to 0.0, got %s" % model.master_volume)
	if int(model.revision.get_value()) <= before:
		return _fail("set_master_volume should bump revision")
	return 0


func _t_set_master_volume_command_updates_model() -> int:
	var architecture := _make_architecture()
	architecture.send_command(SetMasterVolumeCommand.new(0.25))
	var model := architecture.get_model(SettingsModel) as SettingsModel
	if absf(model.master_volume - 0.25) > 0.001:
		return _fail("SetMasterVolumeCommand(0.25) should set master_volume to 0.25, got %s" % model.master_volume)
	return 0


func _t_audio_preferences_apply_to_buses() -> int:
	var architecture := _make_architecture()
	var added: Array[String] = []
	for bus: String in ["Music", "FieldFX", "Dynamo"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			added.append(bus)
	var audio := architecture.get_utility(AudioBusUtility) as AudioBusUtility
	var prefs := SettingsModel.DEFAULTS.duplicate()
	prefs["volume"] = 25
	prefs["music"] = 60
	prefs["effects"] = 35
	prefs["ambient"] = 10
	prefs["mute"] = false
	audio.apply_preferences(prefs)
	var failures := 0
	var expected := {"Master": 0.25, "Music": 0.60, "FieldFX": 0.35, "Dynamo": 0.10}
	for bus: String in expected:
		var idx := AudioServer.get_bus_index(bus)
		var actual := db_to_linear(AudioServer.get_bus_volume_db(idx))
		if absf(actual - float(expected[bus])) > 0.01 or AudioServer.is_bus_mute(idx):
			failures += _fail("audio preference should apply to %s" % bus)
	prefs["mute"] = true
	audio.apply_preferences(prefs)
	for bus: String in expected:
		var idx := AudioServer.get_bus_index(bus)
		if not AudioServer.is_bus_mute(idx):
			failures += _fail("mute preference should mute %s" % bus)
	for bus: String in added:
		var idx := AudioServer.get_bus_index(bus)
		if idx >= 0:
			AudioServer.remove_bus(idx)
	return failures


func _t_flow_has_start_scene() -> int:
	var script: Script = load("res://core/game_flow.gd") as Script
	var constants: Dictionary = script.get_script_constant_map()
	var scenes: Dictionary = constants.get("PHASE_SCENES", {})
	if not scenes.has(&"start") or not scenes.has(&"main") or not scenes.has(&"battle"):
		return _fail("GameFlow should map start/main/battle phases")
	for phase: StringName in scenes:
		if not ResourceLoader.exists(String(scenes[phase])):
			return _fail("phase '%s' points to a missing scene" % phase)
	return 0


func _t_start_game_requested_event_fires() -> int:
	var architecture := _make_architecture()
	# 用 Array 当"收到了吗"标记：lambda 捕获外层局部变量是按值快照，闭包内重新
	# 赋值不会同步回外层；Array/Dictionary 是引用类型，append() 改的是同一个对象。
	var got: Array = []
	var handler := func(_event: StartGameRequestedEvent) -> void:
		got.append(true)
	architecture.register_event(StartGameRequestedEvent, handler)
	architecture.send_command(RequestStartGameCommand.new())
	architecture.unregister_event(StartGameRequestedEvent, handler)
	if got.is_empty():
		return _fail("RequestStartGameCommand should send StartGameRequestedEvent")
	return 0


func _t_return_to_start_event_fires() -> int:
	var architecture := _make_architecture()
	var got: Array = []
	var handler := func(_event: ReturnToStartEvent) -> void:
		got.append(true)
	architecture.register_event(ReturnToStartEvent, handler)
	architecture.send_command(ReturnToStartCommand.new())
	architecture.unregister_event(ReturnToStartEvent, handler)
	if got.is_empty():
		return _fail("ReturnToStartCommand should send ReturnToStartEvent")
	return 0


## 回归用例：pause_panel.tscn / settings_panel.tscn 的根节点必须真的是 Control，
## 否则 UIManager.push_panel_node() 在运行时会报 "argument 1 should be Control"
## （踩过一次：脚本当时 extends GxControllerNode，本质是 Node，和 Control 根冲突）。
func _t_pause_and_settings_panels_are_control_and_push_safely() -> int:
	var architecture := _make_architecture()
	GxArchitecture.set_default(architecture)
	var failures := 0
	var manager_script: Script = load("res://addons/gd-common/core/ui_manager.gd")
	var manager: Node = manager_script.new()
	_nodes.append(manager)
	root.add_child(manager)
	var pause_scene: PackedScene = load("res://scenes/ui/pause_panel.tscn")
	var pause_panel: Control = pause_scene.instantiate() as Control
	if pause_panel == null:
		failures += _fail("pause_panel.tscn root should be a Control")
	else:
		_nodes.append(pause_panel)
		if manager.push_panel_node(pause_panel) != pause_panel:
			failures += _fail("UIManager.push_panel_node should accept PausePanel")
	var settings_scene: PackedScene = load("res://scenes/ui/settings_panel.tscn")
	var settings_panel: Control = settings_scene.instantiate() as Control
	if settings_panel == null:
		failures += _fail("settings_panel.tscn root should be a Control")
	else:
		_nodes.append(settings_panel)
		if manager.push_panel_node(settings_panel) != settings_panel:
			failures += _fail("UIManager.push_panel_node should accept SettingsPanel")
		else:
			var mute_row := settings_panel.get_node_or_null("Center/Box/Margin/Column/Page1/mute") as HBoxContainer
			var slot := mute_row.get_child(1) as HBoxContainer if mute_row != null and mute_row.get_child_count() > 1 else null
			var toggle := slot.get_child(slot.get_child_count() - 1) as CheckButton if slot != null and slot.get_child_count() > 0 else null
			if mute_row == null or slot == null or toggle == null:
				failures += _fail("全部静音 should use the same expanded control slot as other settings")
	GxArchitecture.clear_default()
	return failures


## 快捷补给 4 格与设置面板键位同步：默认绑定 1-4 且互不重复，旧配置文件缺「补给四」时回落到默认 4。
func _t_settings_has_four_supply_keys() -> int:
	var architecture := _make_architecture()
	var model := architecture.get_model(SettingsModel) as SettingsModel
	if SettingsModel.SUPPLY_ACTIONS.size() != SetupBattleCommand.MAX_LOADOUT:
		return _fail("supply key actions %d should match MAX_LOADOUT %d" % [SettingsModel.SUPPLY_ACTIONS.size(), SetupBattleCommand.MAX_LOADOUT])
	for i: int in range(SettingsModel.SUPPLY_ACTIONS.size()):
		var action: String = String(SettingsModel.SUPPLY_ACTIONS[i])
		if not SettingsModel.KEYS.has(action):
			return _fail("SettingsModel.KEYS should contain '%s'" % action)
		if int(SettingsModel.KEYS[action]) != KEY_1 + i:
			return _fail("default key for '%s' should be %s" % [action, OS.get_keycode_string(KEY_1 + i)])
	# 旧版配置：只有 v1.1 的 10 个键位（含已废弃的「搜索」，缺「背包」「补给四」）→ 缺的回落默认，废弃键不生效
	var old_controls := {"上": KEY_W, "下": KEY_S, "左": KEY_A, "右": KEY_D, "搜索": KEY_E, "地图": KEY_M,
		"补给一": KEY_1, "补给二": KEY_2, "补给三": KEY_3, "弹反": KEY_SPACE}
	GxWriteGuard.begin()
	model.set_options(SettingsModel.DEFAULTS.duplicate(), old_controls)
	GxWriteGuard.end()
	for action: String in SettingsModel.SUPPLY_ACTIONS:
		if model.bindings.get(action, KEY_NONE) != SettingsModel.KEYS[action]:
			return _fail("missing '%s' in old config should fall back to default, got %s" % [action, str(model.bindings.get(action, KEY_NONE))])
	if model.bindings.get("交互", KEY_NONE) != KEY_F or model.bindings.get("背包", KEY_NONE) != KEY_TAB:
		return _fail("v1.2 keys 交互=F / 背包=Tab should fall back to default for old configs")
	if model.bindings.values().has(KEY_E):
		return _fail("legacy 搜索 binding should no longer be saved")
	return 0


## 默认全屏 + expand 拉伸：任意窗口比例都铺满整屏，不出现左右黑边。
func _t_display_defaults_fill_screen() -> int:
	if String(ProjectSettings.get_setting("display/window/stretch/aspect", "")) != "expand":
		return _fail("project stretch aspect should be 'expand' so non-16:9 windows fill without black bars")
	if not bool(SettingsModel.DEFAULTS.get("fullscreen", false)):
		return _fail("SettingsModel.DEFAULTS.fullscreen should default to true")
	return 0
