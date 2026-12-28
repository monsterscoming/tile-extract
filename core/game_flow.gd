extends GxControllerNode
## Autoload: GameFlow —— 顶层流程控制器（仓库 main ↔ 战斗演示 battle）。
##
## 阶段转换由架构事件驱动（BattleRequestedEvent / ReturnToMainEvent），表现层只发 Command，
## 不直接调 go()/current_phase()。通过覆写 _resolve_architecture() 把架构创建钉在这里。

const PHASE_MAIN := &"main"
const PHASE_BATTLE := &"battle"

const PHASE_SCENES := {
	&"main": "res://scenes/main.tscn",
	&"battle": "res://scenes/battle.tscn",
}

## 阶段已经切换。表现层想跟随流程时监听这个，不要去读状态机内部。
signal phase_changed(from_phase: StringName, to_phase: StringName)

var _machine: GxStateMachine


func _resolve_architecture() -> GxArchitecture:
	return GameArchitecture.get_instance()


func _on_controller_ready() -> void:
	_machine = GxStateMachine.new(self)
	for phase: StringName in PHASE_SCENES:
		_machine.add_state(phase, GxState.new())
	_machine.state_changed.connect(_on_phase_changed)
	# start() 不触发 state_changed：主场景已经是 main.tscn，不需要再切一次。
	_machine.start(PHASE_MAIN)
	register_event(BattleRequestedEvent, _on_battle_requested)
	register_event(ReturnToMainEvent, _on_return_to_main)


func _exit_tree() -> void:
	# 退出时释放架构：GameArchitecture._instance 是 static var，不会随场景树消失。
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


func _on_battle_requested(_event: BattleRequestedEvent) -> void:
	if current_phase() != PHASE_BATTLE:
		go(PHASE_BATTLE)


func _on_return_to_main(_event: ReturnToMainEvent) -> void:
	if current_phase() != PHASE_MAIN:
		go(PHASE_MAIN)


func _on_phase_changed(from_phase: StringName, to_phase: StringName) -> void:
	phase_changed.emit(from_phase, to_phase)
	if not PHASE_SCENES.has(to_phase):
		push_error("GameFlow: phase '%s' has no scene mapping" % to_phase)
		return
	# 延迟到帧末再换场景，避免在信号回调里销毁正在发信号的节点。
	get_tree().change_scene_to_file.call_deferred(PHASE_SCENES[to_phase])
