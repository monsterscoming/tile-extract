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
	failures += _t_set_master_volume_command_updates_model()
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
	GxArchitecture.clear_default()
	return failures
