class_name AdvanceRaidCommand
extends GxCommand
## 已合法执行的动作统一扣时。撤离最后一拍也须先承受敌方行动，最后一回合允许恰好撤离。
## extra_turns：这次行动额外消耗的回合数（玩家带「滞重」等负面状态时移动加价，由 MovePlayerCommand 传入）；
## 每次行动结算后统一递减玩家负面状态剩余回合（BattleModel.tick_statuses，本拍刚挂上的状态不扣）。
var _extract: bool
var _extra_turns: int


func _init(extract: bool = false, extra_turns: int = 0) -> void:
	_extract = extract
	_extra_turns = maxi(0, extra_turns)


func _on_execute() -> void:
	var m := get_model(BattleModel) as BattleModel
	if m == null or not m.in_raid() or m.phase != "player" or not m.report.is_empty():
		return
	if _extract and m.player_pos != m.exit_cell:
		return
	m.exit_progress = m.exit_progress + 1 if _extract else 0
	m.set_turn(m.turn + 1 + _extra_turns)
	m.tick_statuses()
	if not m.devices.is_empty():
		var pulse := DevicePulseEvent.new()
		pulse.hits = TurnDevices.resolve(m)
		if not pulse.hits.is_empty():
			var system := get_system(BattleSystem) as BattleSystem
			system.sync_death_chests(m, get_model(LootModel) as LootModel)
			send_event(pulse)
	if m.player_hp <= 0 or (m.turn >= m.turn_limit and m.exit_progress < m.exit_required):
		send_command(FinishRaidCommand.new())
	elif m.enemy_count() > 0:
		m.begin_enemy_phase()
	else:
		send_command(FinishRaidCommand.new())
