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

## 阶段 BGM 路径：试听库已归档到 archive/legacy 分支（见 docs/ARCHIVE.md）。
## 路径保留不动 —— `git checkout archive/legacy -- assets/audio/_audition` 取回后自动生效；缺失时静默跳过。
const PHASE_MUSIC := {
	&"start": "res://assets/audio/_audition/bgm/02_hub_home.wav",
	&"main": "res://assets/audio/_audition/bgm/01_hub_night_rain.wav",
	&"battle": "res://assets/audio/_audition/bgm/04_raid_mineshaft_i1.wav",
}

## 阶段已经切换。表现层想跟随流程时监听这个，不要去读状态机内部。
signal phase_changed(from_phase: StringName, to_phase: StringName)

var _machine: GxStateMachine
var _settings: SettingsModel
var _hum: AudioStreamPlayer
var _quitting := false
var _last_window := Vector2i(-1,-1)

const ProfileStore := preload("res://core/utilities/profile_store.gd")
const ProfileCommand := preload("res://core/commands/profile_command.gd")
var _profile_enabled := false
var _profile_opened := false
var _profile_writable := false
var _profile_pending := false
var _profile_error := ""
var _profile_notice: CanvasLayer


func _resolve_architecture() -> GxArchitecture:
	var architecture := GameArchitecture.get_instance()
	# 只在正常游戏的组合入口使用 GxArchitecture 支持的延迟注册。
	_profile_enabled = ProfileStore.runtime_allowed()
	if _profile_enabled:
		architecture.register_utility(ProfileStore.new())
	return architecture


func _on_controller_ready() -> void:
	_settings = get_model(SettingsModel) as SettingsModel
	for bus: String in ["FieldFX", "Music", "Dynamo"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	AudioManager.set_buses(&"FieldFX", &"Music", &"Dynamo")
	if DisplayServer.get_name() != "headless":
		get_tree().auto_accept_quit = false
		get_window().close_requested.connect(shutdown)
		send_command(OptionsCommand.new())
		var hum_path := "res://assets/audio/sfx_passive_machinery.wav"
		var hum: AudioStreamWAV = null
		if ResourceLoader.exists(hum_path):
			hum = load(hum_path) as AudioStreamWAV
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
	_play_phase_music(PHASE_START)
	register_event(StartGameRequestedEvent, _on_start_game_requested)
	register_event(BattleRequestedEvent, _on_battle_requested)
	register_event(ReturnToMainEvent, _on_return_to_main)
	register_event(ReturnToStartEvent, _on_return_to_start)


## 显式退出时先停止音频，再给混音线程时间释放最后一个循环缓冲区。
func shutdown() -> void:
	if _quitting:
		return
	var had_error := not _profile_error.is_empty()
	_flush_profile()
	if not had_error and not _profile_error.is_empty():
		return # 首次在关闭窗口时发现写入失败，留出查看提示和重试的机会。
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
	if _profile_pending and not _quitting and not _controller.is_disposed():
		_flush_profile()
	_machine = null
	GameArchitecture.reset_instance()


func _open_profile() -> void:
	if _profile_opened or not _profile_enabled:
		return
	_profile_opened = true
	register_event(ProfileCommand.Loaded, _on_profile_loaded)
	register_event(ProfileCommand.Saved, _on_profile_saved)
	register_event(RaidFinishedEvent, _on_profile_settled)
	send_command(ProfileCommand.new(ProfileCommand.Action.OPEN))


func _on_profile_loaded(event: ProfileCommand.Loaded) -> void:
	# 读档和 bind 首次回放均不标脏；新场景随后 bind 也会拿到已恢复的全量值。
	for script: Script in [BackpackModel, StashModel, VaultModel, ShelfModel, RigModel, OperationsModel,
			PhoneModel, DialogueModel, BattleModel]:
		var revision: GxBindableProperty = get_model(script).get("revision")
		if event.restored:
			revision.notify()
		if event.writable:
			bind(revision, _mark_profile_dirty)
	_profile_writable = event.writable
	if not event.notice.is_empty():
		_show_profile_notice(event.notice, not event.writable)


func _mark_profile_dirty(_revision: int) -> void:
	if not _profile_writable or _profile_pending or current_phase() != PHASE_MAIN or _quitting:
		return
	# 一条命令可能先移出再放入、先扣款再发奖。只在同步调用链全部结束后取快照。
	_profile_pending = true
	_flush_pending_profile.call_deferred()


func _flush_pending_profile() -> void:
	if _profile_pending and current_phase() == PHASE_MAIN:
		_flush_profile()


func _on_profile_settled(_event: RaidFinishedEvent) -> void:
	# OperationsSystem 在架构初始化时已先订阅，此时奖励/进度和失败清理均已完成。
	# 必须同步提交：结算面板可原地重开，不一定经过大厅。
	if current_phase() == PHASE_BATTLE:
		_flush_profile()


func _flush_profile() -> void:
	_profile_pending = false
	if not _profile_writable or _quitting:
		return
	var battle := get_model(BattleModel) as BattleModel
	if current_phase() != PHASE_MAIN and not (current_phase() == PHASE_BATTLE and not battle.report.is_empty()):
		return
	send_command(ProfileCommand.new(ProfileCommand.Action.SAVE))


func _on_profile_saved(event: ProfileCommand.Saved) -> void:
	if event.error == _profile_error:
		return
	_profile_error = event.error
	if event.error.is_empty():
		_show_profile_notice("存档已恢复写入。", false)
	else:
		_show_profile_notice("保存失败：%s。退出可能丢失进度，请检查后重试。" % event.error, true)


func _show_profile_notice(message: String, persistent: bool) -> void:
	if persistent:
		push_warning(message)
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	if is_instance_valid(_profile_notice):
		_profile_notice.queue_free()
	_profile_notice = CanvasLayer.new()
	_profile_notice.layer = UIManager.get_layer() + 1
	add_child(_profile_notice)
	var label := Label.new()
	label.text = message
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_color_override("font_color", Color.WHEAT)
	_profile_notice.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	label.offset_top = 12.0
	if not persistent:
		get_tree().create_timer(6.0).timeout.connect(_profile_notice.queue_free)


## 切换到某个阶段。目标等于当前阶段时状态机会告警并忽略。
func go(phase: StringName) -> void:
	if _machine == null:
		push_error("GameFlow.go: flow is not ready yet")
		return
	if _profile_opened and phase != current_phase():
		var battle := get_model(BattleModel) as BattleModel
		if current_phase() == PHASE_BATTLE and battle.in_raid() and battle.report.is_empty():
			_show_profile_notice("行动尚未结算，请通过暂停菜单放弃或完成撤离。", false)
			return
		_flush_profile()
	_machine.transition_to(phase)


func current_phase() -> StringName:
	return _machine.current_name() if _machine != null else &""


func _on_start_game_requested(_event: StartGameRequestedEvent) -> void:
	var scene := get_tree().current_scene
	if current_phase() == PHASE_START and scene != null and scene.scene_file_path == PHASE_SCENES[PHASE_START]:
		_open_profile()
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
	_play_phase_music(to_phase)
	# 延迟到帧末再换场景，避免在信号回调里销毁正在发信号的节点。
	get_tree().change_scene_to_file.call_deferred(PHASE_SCENES[to_phase])


func _play_phase_music(phase: StringName) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var path := String(PHASE_MUSIC.get(phase, ""))
	if path.is_empty():
		return
	if not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream != null:
		AudioManager.play_music(stream, 1.2, true)


func _apply_preferences(_revision: int) -> void:
	var p := _settings.prefs
	var audio := get_controller().get_architecture().get_utility(AudioBusUtility) as AudioBusUtility
	if audio != null:
		audio.apply_preferences(p)
	if DisplayServer.get_name() == "headless":
		return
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
