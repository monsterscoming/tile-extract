class_name AdvanceRaidCommand
extends GxCommand
## 已合法执行的动作统一扣时。撤离最后一拍也须先承受敌方行动，最后一回合允许恰好撤离。
## 撤离（_extract）：只允许玩家站在主图 exit_cell 上、且撤离点条件全部满足（BattleSystem.exit_is_open）时推进 1 拍；
## 条件未满足 / 在副本里 / 不在信标上 → 无效且不扣回合。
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
	var system := get_system(BattleSystem) as BattleSystem
	if _extract:
		if m.player_pos != m.exit_cell or m.in_sub_room():
			return
		if system == null or not system.exit_is_open(m):
			return
	m.exit_progress = m.exit_progress + 1 if _extract else 0
	m.set_turn(m.turn + 1 + _extra_turns)
	m.tick_statuses()
	if system != null:
		_apply_terrain_tick(m, system)
	if not m.devices.is_empty():
		var pulse := DevicePulseEvent.new()
		pulse.hits = TurnDevices.resolve(m)
		if not pulse.hits.is_empty():
			if system != null:
				system.sync_death_chests(m, get_model(LootModel) as LootModel)
			send_event(pulse)
	if m.player_hp <= 0 or (m.turn >= m.turn_limit and m.exit_progress < m.exit_required):
		send_command(FinishRaidCommand.new())
	elif m.enemy_count() > 0:
		m.begin_enemy_phase()
	else:
		send_command(FinishRaidCommand.new())


## 动态地形计时（v1.3）：着火格灼烧格上敌人；冰 / 蒸汽 / 火剩余拍数 -1，到期按 expire 变回（冰→水、蒸汽→水、火→空格）。
func _apply_terrain_tick(m: BattleModel, system: BattleSystem) -> void:
	var changes: Array[Dictionary] = system.tick_terrain(m)
	if changes.is_empty():
		return
	var loot := get_model(LootModel) as LootModel
	var chests_dirty: bool = false
	for entry: Dictionary in changes:
		match String(entry.get("event", "")):
			"burn":
				var dmg: int = int(entry.get("damage", 0))
				if bool(entry.get("killed", false)):
					send_event(BattleLogEvent.create("火焰灼烧：击杀！", "kill"))
					chests_dirty = true
				else:
					send_event(BattleLogEvent.create("火焰灼烧：-%d 生命。" % dmg, "hit"))
			"expire":
				var from_kind: String = String(entry.get("from", ""))
				var to_kind: String = String(entry.get("to", ""))
				var text: String = "%s消散" % TerrainCatalog.name_of(from_kind)
				if to_kind != "":
					text += "，变回%s" % TerrainCatalog.name_of(to_kind)
				send_event(BattleLogEvent.create(text + "。", "terrain"))
	if chests_dirty and loot != null:
		system.sync_death_chests(m, loot)
