extends SceneTree
## godot --headless --path . --script res://tests/test_profile.gd
## 默认档案构造器在脚本模式下无路径。此套件只向本次独立的 profile_tests 子目录写入。

const Store := preload("res://core/utilities/profile_store.gd")
const Command := preload("res://core/commands/profile_command.gd")
const Schema := preload("res://core/utilities/profile_schema.gd")

var _failed := 0
var _id := "probe_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var _a: GameArchitecture
var _store: Store
var _load_event: Command.Loaded
var _saves: Array[String] = []
var _increments := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed += 1
		print("FAIL: ", message)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_check(not Store.runtime_allowed() and Store.new().path.is_empty(), "script never opens the player profile")
	_check(Store.new("../escape").path.is_empty(), "sandbox ID cannot select a path")
	if args.size() == 2 and args[0] == "--profile-probe":
		_id = args[1]
		_check(_id.begins_with("probe_") and _id.is_valid_identifier(), "child uses isolated test ID")
		if _failed == 0:
			_verify_process()
			await _verify_title()
	else:
		_test_isolation()
		_create()
		if _failed == 0:
			_child()
			_recovery()
			_bad_payloads()
			_conflict()
			_empty_slots_and_interruption()
	if _a != null:
		_a.deinitialize()
	_check(GxWriteGuard.violation_count() == 0, "no unguarded writes")
	print("PROFILE: all passed" if _failed == 0 else "PROFILE: %d failures" % _failed)
	quit(0 if _failed == 0 else 1)


func _verify_title() -> void:
	var flow := root.get_node("GameFlow")
	var sandbox := Store.new(_id)
	if flow.get("_profile_enabled") or not sandbox.path.begins_with("user://profile_tests/"):
		_check(false, "no player profile in child process")
		return
	var original := FileAccess.get_file_as_string(sandbox.path)
	var game := GameArchitecture.get_instance()
	game.register_utility(sandbox)
	flow.set("_profile_enabled", true)
	change_scene_to_file("res://scenes/start.tscn")
	for i: int in range(4):
		await process_frame
	(current_scene.get_node("%StartButton") as Button).pressed.emit()
	for i: int in range(4):
		await process_frame
	var bag := game.get_model(BackpackModel) as BackpackModel
	var stash := game.get_model(StashModel) as StashModel
	_check(current_scene.name == "Main" and bag.height == 5 and stash.item_count() == 9, "cold title start restores before issue")
	_check((game.get_model(PhoneModel) as PhoneModel).node_id == "ledger_photo", "hub keeps the restored conversation")
	_check(FileAccess.get_file_as_string(sandbox.path) == original and not FileAccess.file_exists(sandbox.path + ".bak"), "UI bind does not rotate or rewrite a valid save")


func _test_isolation() -> void:
	for arg: String in ["--headless", "--quit", "--quit-after=3", "--script", "-s", "--write-movie",
			"--automation", "--smoke", "--shots", "--import", "--test", "--no-profile", "res://tools/capture_ui.gd", "res://.godot/shots6.gd",
			"res://tests/test_field_flow.gd", "res://addons/gd-common/tests/test_save_system.gd", "--screenshot"]:
		_check(not Store.normal_launch(PackedStringArray([arg])), "disable: " + arg)
	_check(Store.normal_launch(PackedStringArray(["--path", "E:/GDProjects/tile-extract", "res://scenes/start.tscn"])), "normal game allowed")
	_check(root.get_node("GameFlow").get("_profile_enabled") == false, "autoload disabled in scripted runs")


func _open() -> void:
	if _a != null:
		_a.deinitialize()
	_a = GameArchitecture.new()
	_a.initialize()
	_store = Store.new(_id)
	_check(_store.path.begins_with("user://profile_tests/"), "test namespace")
	_a.register_utility(_store)
	_load_event = null
	_saves.clear()
	_increments = 0
	_a.register_event(Command.Loaded, func(event: Command.Loaded) -> void: _load_event = event)
	_a.register_event(Command.Saved, func(event: Command.Saved) -> void: _saves.append(event.error))
	_a.register_event(RaidFinishedEvent, func(_event: RaidFinishedEvent) -> void: _increments += 1)
	_a.register_event(PhoneCallFinishedEvent, func(_event: PhoneCallFinishedEvent) -> void: _increments += 1)
	var stash := _a.get_model(StashModel) as StashModel
	stash.revision.bind_without_init(func(_v: Variant) -> void: _increments += 1)
	_a.send_command(Command.new(Command.Action.OPEN))
	_check(_load_event != null and _increments == 0 and _saves.is_empty(), "load is silent, one completion, no reward or writeback")


func _save() -> void:
	_a.send_command(Command.new(Command.Action.SAVE))


func _create() -> void:
	_open()
	_check(_load_event.writable and not _load_event.restored and not FileAccess.file_exists(_store.path), "no save on first open")
	_a.send_command(RigCommand.new())
	var stash := _a.get_model(StashModel) as StashModel
	var bag := _a.get_model(BackpackModel) as BackpackModel
	var rig := _a.get_model(RigModel) as RigModel
	var loot := _a.get_model(LootModel) as LootModel
	var ops := _a.get_model(OperationsModel) as OperationsModel
	var vault := _a.get_model(VaultModel) as VaultModel
	for item: Dictionary in stash.get_items():
		if item.def_id == "kit_pack_heavy":
			_a.send_command(RigCommand.new("stash", "pack", item.uid))
		elif item.def_id == "kit_plate":
			_a.send_command(RigCommand.new("stash", "armor", item.uid))
	_a.send_command(PrepareRaidCommand.new(Command.ROOMS.relay, rig.current()))
	_a.send_command(OperationsCommand.new("upgrade", "storage"))
	_a.send_command(OperationsCommand.new("upgrade", "vault"))
	_a.send_command(OperationsCommand.new("accept", "survey"))
	GxWriteGuard.begin()
	ops.progress["signal"] = 1
	ops.progress["survey"] = 2
	ops.extractions = 9
	bag.add_item({"uid": loot.new_uid(), "def_id": "bolt", "x": 4, "y": 4, "rotated": true})
	vault.add_item({"uid": loot.new_uid(), "def_id": "fuse", "x": 1, "y": 1})
	stash.add_item({"uid": loot.new_uid(), "def_id": "cloth", "x": 5, "y": 5})
	loot.new_uid()
	var dialogue := _a.get_model(DialogueModel) as DialogueModel
	dialogue.read["scavenger:root:deliver_floppy"] = true
	GxWriteGuard.end()
	_a.send_command(OperationsCommand.new("claim", "signal"))
	_a.send_command(TriggerPhoneCallCommand.new("hub_mole_pump"))
	_a.send_command(AnswerPhoneCommand.new())
	_a.send_command(ChoosePhoneOptionCommand.new("promise"))
	_a.send_command(TriggerPhoneCallCommand.new("hub_broker_auction"))
	_a.send_command(AnswerPhoneCommand.new())
	_a.send_command(ChoosePhoneOptionCommand.new("probe"))
	_a.send_command(ClosePhoneCommand.new())
	_a.send_command(TriggerPhoneCallCommand.new("hub_harbor_wage"))
	_a.send_command(AnswerPhoneCommand.new())
	_a.send_command(ChoosePhoneOptionCommand.new("pay"))
	_a.send_command(TriggerPhoneCallCommand.new("hub_ash_triage"))
	_check(bag.height == 5 and ops.credits == 500 and rig.current().y == 0, "fixture uses real equipment and costs")
	_save()
	_check(_saves == [""] and FileAccess.file_exists(_store.path), "first snapshot saved: " + str(_saves))
	_save()
	_check(not FileAccess.file_exists(_store.path + ".bak"), "equal payload never rotates backup")


func _child() -> void:
	var output: Array = []
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/test_profile.gd", "--", "--profile-probe", _id])
	var rc := OS.execute(OS.get_executable_path(), args, output, true)
	var result := "\n".join(output)
	_check(rc == 0 and result.contains("PROFILE: all passed") and not result.contains("SCRIPT ERROR") \
		and not result.contains("leaked at exit"), "fresh process reads snapshot: " + result)


func _verify_process() -> void:
	_open()
	_check(_load_event.restored and _load_event.writable and _load_event.notice.is_empty(), "fresh process restored")
	var ops := _a.get_model(OperationsModel) as OperationsModel
	var rig := _a.get_model(RigModel) as RigModel
	var bag := _a.get_model(BackpackModel) as BackpackModel
	var stash := _a.get_model(StashModel) as StashModel
	var vault := _a.get_model(VaultModel) as VaultModel
	var phone := _a.get_model(PhoneModel) as PhoneModel
	var battle := _a.get_model(BattleModel) as BattleModel
	var dialogue := _a.get_model(DialogueModel) as DialogueModel
	_check(ops.levels.storage == 2 and ops.levels.vault == 2 and ops.credits == 500 and ops.extractions == 9, "facilities and economy")
	_check(ops.accepted.has("survey") and ops.claimed.has("signal") and ops.tracked == "survey" and ops.progress.get("survey") == 2, "task progress, claimed and tracking")
	_check(rig.issued and rig.current_pack() == 2 and rig.current().y == 0 and battle.kit == rig.current(), "four sockets and kit")
	_check(battle.selected_room == Command.ROOMS.relay and not battle.in_raid() and battle.report.is_empty(), "only allowlisted deployment, no resumed raid")
	_check(bag.height == 5 and bag.item_count() == 1 and bag.get_items()[0].rotated and bag.get_items()[0].y == 4, "rotated item on expanded pack")
	_check(vault.width == 2 and vault.level == 2 and vault.item_count() == 1 and vault.get_items()[0].x == 1, "vault size and item")
	_check(stash.height == StashModel.size_for_level(ops.levels.storage).y and stash.item_count() == 9 and stash.get_items().back().y == 5, "stash size, order and item")
	_check((_a.get_model(ShelfModel) as ShelfModel).width == ShelfModel.SIZE.x, "shelf restored independently of stash")
	_check(dialogue.is_read("scavenger", "root", "deliver_floppy") and not dialogue.active, "dialogue read markers")
	_check(phone.flags.has("harbor_loan") and phone.used_options.has("hub_harbor_wage:root:pay") and phone.trust.has("harbor"), "trust and one-shot decisions")
	_check(phone.inbox_index_for_call("hub_broker_auction") >= 0 and phone.has_queue_call("hub_ash_triage"), "pending and queued calls")
	_check(phone.promises.has("mole") and phone.history.size() == 1 and phone.completed.get("hub_mole_pump") == "promised", "promise and history")
	_check(phone.node_id == "ledger_photo" and phone.in_conversation(), "resume at the paid node, not at the reward")
	var before := stash.get_items()
	_a.send_command(RigCommand.new())
	_a.send_command(OperationsCommand.new("claim", "signal"))
	_check(stash.get_items() == before and ops.credits == 500, "no second issue or duplicate claim")
	var loot := _a.get_model(LootModel) as LootModel
	GxWriteGuard.begin()
	var uid := loot.new_uid()
	GxWriteGuard.end()
	_check(uid == 17, "UID high-water mark includes consumed IDs")
	_a.send_command(ClosePhoneCommand.new())
	_a.send_command(ClosePhoneCommand.new())
	_a.send_command(AnswerPhoneCommand.new("", "mole"))
	_a.send_command(ChoosePhoneOptionCommand.new("fulfill"))
	_check(vault.item_count() == 0 and phone.eased_regrets == 1 and ops.credits == 740, "promise redeemed once after restart")


func _write(file_path: String, text: String) -> void:
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _recovery() -> void:
	var file := _store.path
	var good := FileAccess.get_file_as_string(file)
	_a.send_command(OperationsCommand.new("track", "survey"))
	_save()
	_check(FileAccess.get_file_as_string(file + ".bak") == good, "previous profile retained")
	var envelope: Dictionary = JSON.parse_string(good)
	envelope.data.operations.credits += 1
	_write(file, JSON.stringify(envelope))
	_open()
	_check(_load_event.restored and not _load_event.notice.is_empty() and (_a.get_model(OperationsModel) as OperationsModel).credits == 500, "checksum mismatch falls back")
	_save()
	_check(FileAccess.get_file_as_string(file + ".bak") == good, "bad primary never replaces good backup")
	var restored := FileAccess.get_file_as_string(file)
	var future: Dictionary = JSON.parse_string(restored)
	future.version = Store.VERSION + 1
	_write(file, JSON.stringify(future))
	_open()
	_check(not _load_event.writable and not _load_event.restored, "future primary not overwritten even when backup valid")
	_write(file, "{broken")
	_write(file + ".bak", "Object(Resource,script=\"user://untrusted.gd\")")
	_open()
	_a.send_command(RigCommand.new())
	_save()
	_check(not _load_event.writable and not _saves.back().is_empty() and FileAccess.get_file_as_string(file) == "{broken", "both broken: preserve bytes, no object loading")
	_write(file, restored)
	_write(file + ".bak", good)
	_open()
	var legacy: Dictionary = JSON.parse_string(restored)
	legacy.data.erase("shelf")
	legacy.version = 1
	var legacy_text := JSON.stringify(legacy)
	var parsed_legacy: Dictionary = JSON.parse_string(legacy_text)
	_check(Store._normalize(parsed_legacy.data, 0), "legacy payload normalizes")
	legacy.data = parsed_legacy.data
	legacy.sha256 = Store._checksum(legacy.data, 1)
	legacy_text = JSON.stringify(legacy)
	_write(file, legacy_text)
	_write(file + ".bak", legacy_text)
	_open()
	_check(_load_event.restored and (_a.get_model(ShelfModel) as ShelfModel).item_count() == 0,
		"v1 profile without shelf migrates to an empty shelf")
	_write(file, restored)
	_write(file + ".bak", good)
	_open()


func _bad_payloads() -> void:
	var file := _store.path
	var valid := _store.path + ".bak"
	var good := FileAccess.get_file_as_string(valid)
	var sample: Dictionary = JSON.parse_string(good)
	var data: Dictionary = sample.data
	_check(Store._normalize(data, 0) and Schema.operations_ok(data.operations), "normalize integers")
	_check(not data.operations.has("stage") and not data.operations.has("stages"), "task uses only progress counters")
	for kind: String in ["overlap", "unknown", "uid", "port", "bounds", "credit", "progress", "promise", "phone", "resource", "fraction"]:
		var bad := data.duplicate(true)
		match kind:
			"overlap":
				bad.stash[1].x = bad.stash[0].x
				bad.stash[1].y = bad.stash[0].y
			"unknown": bad.stash[0].def_id = "user://bad.gd"
			"uid": bad.vault[0].uid = bad.backpack[0].uid
			"port": bad.sockets.weapon[0].def_id = "kit_plate"
			"bounds": bad.backpack[0].x = 5
			"credit": bad.operations.credits = "400"
			"progress": bad.operations.progress.survey = 9999
			"promise": bad.phone.promises.mole.credits = 999999
			"phone": bad.phone.inbox = [42]
			"resource": bad.room = "user://bad.tres"
			"fraction": bad.operations.credits = 1.5
		_write(file, JSON.stringify({"data": bad, "version": Store.VERSION, "sha256": Store._checksum(bad, Store.VERSION)}))
		_open()
		_check(_load_event.restored and not _load_event.notice.is_empty(), "semantic fallback: " + kind)
		_check((_a.get_model(StashModel) as StashModel).item_count() == 9, "no partial load: " + kind)
	_write(file, good)
	_open()


func _empty_slots_and_interruption() -> void:
	_open()
	var file := _store.path
	var rig := _a.get_model(RigModel) as RigModel
	var pack := rig.sockets[RigModel.PACK_PORT].get_items()[0]
	_a.send_command(RigCommand.new("pack", "stash", pack.uid, Vector2i(0, 4)))
	_save()
	_check(_saves == [""] and rig.current_pack() == -1, "save empty socket with full-size bag")
	# 模拟在两次改名之间退出。临时文件即使存在也不是完整提交。
	var old := FileAccess.get_file_as_string(file)
	_check(DirAccess.rename_absolute(file, file + ".bak") == OK, "simulate interrupted rotation")
	_write(file + ".%d.tmp" % OS.get_process_id(), "{incomplete")
	_open()
	_check(_load_event.restored and not _load_event.notice.is_empty(), "backup survives interrupted replacement")
	_a.send_command(RigCommand.new())
	rig = _a.get_model(RigModel) as RigModel
	var bag := _a.get_model(BackpackModel) as BackpackModel
	_check(rig.issued and rig.current_pack() == -1 and bag.height == 5 and bag.get_items()[0].y == 4, "no reissue, unworn bag preserves size")
	_save()
	_check(FileAccess.get_file_as_string(file + ".bak") == old and FileAccess.file_exists(file), "recovered save preserves last good backup")


func _conflict() -> void:
	var file := _store.path
	var writer := Store.new(_id)
	var old := writer.read_candidate(false)
	writer.allow_writes(old.get("checksum", ""))
	var data: Dictionary = old.get("data", {})
	data.operations.credits += 10
	_check(writer.save(data).is_empty(), "second process writes first")
	var newer := FileAccess.get_file_as_string(file)
	_a.send_command(OperationsCommand.new("track", "survey"))
	_save()
	_check(not _saves.back().is_empty() and FileAccess.get_file_as_string(file) == newer, "stale writer notifies and preserves newer profile")
