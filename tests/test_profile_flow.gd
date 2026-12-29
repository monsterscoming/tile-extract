extends SceneTree
## 在无头自动化下验证真实 GameFlow。显式注入沙盒，不接受命令行传入真实路径。
const Store := preload("res://core/utilities/profile_store.gd")
const Command := preload("res://core/commands/profile_command.gd")

var _id := "flow_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var _failed := 0
var _file := ""
var _writes := 0
var _opens := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, message: String) -> void:
	if not value:
		_failed += 1
		print("FAIL: ", message)


func _frames() -> void:
	for i: int in range(4):
		await process_frame


func _disk() -> Dictionary:
	return Store.new(_id).read_candidate(false).get("data", {})


func _run() -> void:
	var flow := root.get_node("GameFlow")
	var store := Store.new(_id)
	if Store.runtime_allowed() or flow.get("_profile_enabled") or not store.path.begins_with("user://profile_tests/"):
		print("FAIL: profile isolation")
		quit(1)
		return
	_file = store.path
	var a := GameArchitecture.get_instance()
	a.register_utility(store)
	a.register_event(Command.Saved, func(_event: Command.Saved) -> void: _writes += 1)
	a.register_event(Command.Loaded, func(_event: Command.Loaded) -> void: _opens += 1)
	flow.set("_profile_enabled", true)
	change_scene_to_file("res://scenes/start.tscn")
	await _frames()
	_check(_opens == 0 and not FileAccess.file_exists(_file), "title alone does not read or write")
	a.send_command(RequestStartGameCommand.new())
	await _frames()
	_check(_opens == 1 and current_scene.name == "Main" and _disk().get("issued", false), "open before automatic rig issue")
	if _failed > 0:
		quit(1)
		return
	var loot := a.get_model(LootModel) as LootModel
	var bag := a.get_model(BackpackModel) as BackpackModel
	var rig := a.get_model(RigModel) as RigModel
	var m := a.get_model(BattleModel) as BattleModel
	var vault := a.get_model(VaultModel) as VaultModel
	var ops := a.get_model(OperationsModel) as OperationsModel
	var before := _writes
	GxWriteGuard.begin()
	var uid := loot.new_uid()
	bag.add_item({"uid": uid, "def_id": "ration"})
	GxWriteGuard.end()
	a.send_command(VaultMoveCommand.new("backpack", "vault", uid))
	a.send_command(OperationsCommand.new("upgrade", "storage"))
	_check(_writes == before, "no mid-command snapshot")
	await _frames()
	_check(_writes == before + 1 and _disk().vault.size() == 1 and _disk().backpack.is_empty(), "single complete snapshot per batch")
	a.send_command(VaultMoveCommand.new("vault", "backpack", uid))
	a.send_command(PrepareRaidCommand.new(Command.ROOMS.relay, rig.current()))
	a.send_command(EnterBattleCommand.new())
	var launch := FileAccess.get_file_as_string(_file)
	_check(_disk().vault.is_empty() and _disk().backpack.size() == 1 and _disk().room == "relay", "deployment synchronous save")
	await _frames()
	_check(current_scene.name == "Battle" and m.in_raid() and m.report.is_empty(), "raid started")
	GxWriteGuard.begin()
	bag.remove_by_uid(uid)
	bag.add_item({"uid": loot.new_uid(), "def_id": "cloth"})
	vault.add_item({"uid": loot.new_uid(), "def_id": "gear"})
	GxWriteGuard.end()
	a.send_command(TriggerPhoneCallCommand.new("hub_mole_pump", "", "raid"))
	a.send_command(AnswerPhoneCommand.new())
	a.send_command(ChoosePhoneOptionCommand.new("promise"))
	a.send_command(Command.new(Command.Action.SAVE))
	a.send_command(Command.new(Command.Action.OPEN))
	flow.call("_flush_profile")
	a.send_command(ReturnToMainCommand.new())
	await _frames()
	_check(_opens == 1 and current_scene.name == "Battle" and FileAccess.get_file_as_string(_file) == launch, "unsettled raid never leaks to disk or hub")
	var interrupted := _disk()
	_check(interrupted.backpack[0].uid == uid and interrupted.vault.is_empty() and interrupted.phone.promises.is_empty(), "interruption keeps the whole checkpoint")
	a.send_command(FinishRaidCommand.new(true))
	var abandoned := _disk()
	_check(abandoned.backpack.is_empty() and abandoned.vault.size() == 1 and abandoned.phone.promises.has("mole"), "normal abandon commits consumed supplies, vault and story together")
	_check(abandoned.operations.extractions == 0, "no rewards for abandonment")
	# 重开不经过大厅：结算事件必须在本帧已落盘。
	a.send_command(SetupBattleCommand.new("demo_room", Command.ROOMS.relay))
	GxWriteGuard.begin()
	bag.add_item({"uid": loot.new_uid(), "def_id": "cloth"})
	m.set_player_pos(m.exit_cell)
	m.exit_progress = m.exit_required
	GxWriteGuard.end()
	a.send_command(FinishRaidCommand.new())
	var settled := _disk()
	_check(settled.operations.extractions == 1 and settled.operations.credits == ops.credits and settled.backpack.size() == 1, "success includes task system payout before scene change")
	_check(settled.operations.progress == ops.progress and not settled.has("battle"), "only final counters, no raid state")
	a.send_command(ReturnToMainCommand.new())
	await _frames()
	a.send_command(OperationsCommand.new("accept", "survey"))
	a.send_command(ReturnToStartCommand.new())
	await _frames()
	_check(_disk().operations.accepted.has("survey"), "return to title flushes last hub edit")
	a.send_command(RequestStartGameCommand.new())
	await _frames()
	_check(_opens == 1 and _disk().operations.extractions == 1 and _disk().backpack.size() == 1, "re-entering title does not reload or grant twice")
	# 只破坏测试目录内的临时目标，模拟真实写文件失败；主档和备份都必须保留。
	var previous := FileAccess.get_file_as_string(_file)
	var backup := FileAccess.get_file_as_string(_file + ".bak")
	var blocked := _file + ".%d.tmp" % OS.get_process_id()
	_check(DirAccess.make_dir_recursive_absolute(blocked) == OK, "simulate unwritable temporary file")
	a.send_command(OperationsCommand.new("track", "survey"))
	await _frames()
	_check(not String(flow.get("_profile_error")).is_empty(), "write failure reaches player notification channel")
	_check(FileAccess.get_file_as_string(_file) == previous and FileAccess.get_file_as_string(_file + ".bak") == backup, "write failure preserves both generations")
	_check(GxWriteGuard.violation_count() == 0 and GameArchitecture.unexpected_access_warnings() == 0, "architecture guards clean")
	print("PROFILE_FLOW: all passed" if _failed == 0 else "PROFILE_FLOW: %d failures" % _failed)
	quit(0 if _failed == 0 else 1)
