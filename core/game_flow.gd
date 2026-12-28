extends GxControllerNode
## Autoload: GameFlow —— 顶层流程控制器（标题 start → 仓库 main ↔ 战斗演示 battle）。
##
## 阶段转换由架构事件驱动（StartGameRequestedEvent / BattleRequestedEvent /
## ReturnToMainEvent / ReturnToStartEvent），表现层只发 Command，不直接调
## go()/current_phase()。通过覆写 _resolve_architecture() 把架构创建钉在这里。

const PHASE_START := &"start"
const PHASE_MAIN := &"main"
const PHASE_BATTLE := &"battle"

const PHASE_SCENES := {
	&"start": "res://scenes/start.tscn",
	&"main": "res://scenes/main.tscn",
	&"battle": "res://scenes/battle.tscn",
}

## 阶段已经切换。表现层想跟随流程时监听这个，不要去读状态机内部。
signal phase_changed(from_phase: StringName, to_phase: StringName)

var _machine: GxStateMachine
var _settings: SettingsModel
var _hum: AudioStreamPlayer
var _quitting := false
var _last_window := Vector2i(-1,-1)


func _resolve_architecture() -> GxArchitecture:
	return GameArchitecture.get_instance()


func _on_controller_ready() -> void:
	_settings = get_model(SettingsModel) as SettingsModel
	for bus: String in ["FieldFX", "Dynamo"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	AudioManager.set_buses(&"FieldFX", &"Master", &"Dynamo")
	if DisplayServer.get_name() != "headless":
		get_tree().auto_accept_quit = false
		get_window().close_requested.connect(shutdown)
		send_command(OptionsCommand.new())
		var hum := load("res://assets/audio/dynamo.wav") as AudioStreamWAV
		if hum != null:
			hum.loop_mode = AudioStreamWAV.LOOP_FORWARD
			hum.loop_end = int(hum.get_length() * hum.mix_rate)
			_hum = AudioManager.play_ambient(hum, 0.0, &"hum")
	bind(_settings.revision, _apply_preferences)
	_apply_preferences(0)
	_machine = GxStateMachine.new(self)
	for phase: StringName in PHASE_SCENES:
		_machine.add_state(phase, GxState.new())
	_machine.state_changed.connect(_on_phase_changed)
	# start() 不触发 state_changed：主场景已经是 start.tscn，不需要再切一次。
	_machine.start(PHASE_START)
	register_event(StartGameRequestedEvent, _on_start_game_requested)
	register_event(BattleRequestedEvent, _on_battle_requested)
	register_event(ReturnToMainEvent, _on_return_to_main)
	register_event(ReturnToStartEvent, _on_return_to_start)


## 显式退出时先停止音频，再给混音线程时间释放最后一个循环缓冲区。
func shutdown() -> void:
	if _quitting:
		return
	_quitting = true
	if is_instance_valid(_hum):
		_hum.stop()
		_hum.stream = null
		_hum = null
	AudioManager.stop_all(0.0)
	await get_tree().create_timer(0.20, true, false, true).timeout
	get_tree().quit()


func _exit_tree() -> void:
	# 退出时释放架构：GameArchitecture._instance 是 static var，不会随场景树消失。
	if is_instance_valid(_hum):
		_hum.stop()
		_hum.stream = null
		AudioManager.stop_ambient(&"hum", 0.0)
	_machine = null
	GameArchitecture.reset_instance()


## 切换到某个阶段。目标等于当前阶段时状态机会告警并忽略。
func go(phase: StringName) -> void:
	if _machine == null:
		push_error("GameFlow.go: flow is not ready yet")
		return
	_machine.transition_to(phase)


func current_phase() -> StringName:
	return _machine.current_name() if _machine != null else &""


func _on_start_game_requested(_event: StartGameRequestedEvent) -> void:
	if current_phase() != PHASE_MAIN:
		go(PHASE_MAIN)


func _on_battle_requested(_event: BattleRequestedEvent) -> void:
	if current_phase() != PHASE_BATTLE:
		go(PHASE_BATTLE)


func _on_return_to_main(_event: ReturnToMainEvent) -> void:
	if current_phase() != PHASE_MAIN:
		go(PHASE_MAIN)


func _on_return_to_start(_event: ReturnToStartEvent) -> void:
	if current_phase() != PHASE_START:
		go(PHASE_START)


func _on_phase_changed(from_phase: StringName, to_phase: StringName) -> void:
	phase_changed.emit(from_phase, to_phase)
	if not PHASE_SCENES.has(to_phase):
		push_error("GameFlow: phase '%s' has no scene mapping" % to_phase)
		return
	# 延迟到帧末再换场景，避免在信号回调里销毁正在发信号的节点。
	get_tree().change_scene_to_file.call_deferred(PHASE_SCENES[to_phase])


func _apply_preferences(_revision: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var p := _settings.prefs
	AudioServer.set_bus_mute(0, p.mute or p.volume == 0)
	for bus: String in ["FieldFX", "Dynamo"]:
		var idx := AudioServer.get_bus_index(bus)
		var level := float(p.effects if bus == "FieldFX" else p.ambient) / 100.0
		AudioServer.set_bus_mute(idx, level == 0)
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(0.0001, level)))
	Engine.max_fps = SettingsModel.LIMITS[p.fps]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if p.vsync else DisplayServer.VSYNC_DISABLED)
	var window := Vector2i(int(p.fullscreen), int(p.resolution))
	if window == _last_window:
		return
	_last_window = window
	if get_window().is_embedded():
		return
	if p.fullscreen:
		get_window().mode = Window.MODE_FULLSCREEN
	else:
		get_window().mode = Window.MODE_WINDOWED
		var area := DisplayServer.screen_get_usable_rect(get_window().current_screen)
		var target: Vector2i = SettingsModel.SIZES[p.resolution]
		if area.size.x > 0:
			var scale_factor := minf(1.0, minf(float(area.size.x) / target.x, float(area.size.y - 45) / target.y))
			target = Vector2i(Vector2(target) * scale_factor)
			get_window().size = target
			get_window().position = area.position + (area.size - target) / 2
