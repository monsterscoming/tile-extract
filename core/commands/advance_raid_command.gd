class_name AdvanceRaidCommand
extends GxCommand
## 已合法执行的动作统一扣时。撤离最后一拍也须先承受敌方行动，最后一回合允许恰好撤离。
var _extract: bool


func _init(extract: bool = false) -> void:
	_extract = extract


func _on_execute() -> void:
	var m := get_model(BattleModel) as BattleModel
	if m == null or not m.in_raid() or m.phase != "player" or not m.report.is_empty():
		return
	if _extract and m.player_pos != m.exit_cell:
		return
	m.exit_progress = m.exit_progress + 1 if _extract else 0
	m.set_turn(m.turn + 1)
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
