extends SceneTree
## 配发、错误类型、双向交换、机关、配置与地图往返。
var a := GameArchitecture.new()
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, message: String) -> void:
	if not value:
		failed += 1
		print("FAIL: ",message)


func _run() -> void:
	a.initialize()
	var rig := a.get_model(RigModel) as RigModel
	var stash := a.get_model(StashModel) as StashModel
	var pack := a.get_model(BackpackModel) as BackpackModel
	var model := a.get_model(BattleModel) as BattleModel
	var loot := a.get_model(LootModel) as LootModel
	a.send_command(RigCommand.new())
	_check(stash.item_count() == 8 and rig.current() == Vector3i(0,1,0) and rig.current_pack() == FieldKit.DEFAULT_PACK,"one-time issue")
	var uid := int(stash.get_items()[0]["uid"])
	var old := int(rig.sockets[0].get_items()[0]["uid"])
	a.send_command(RigCommand.new("stash","armor",uid))
	_check(stash.item_count() == 8 and rig.current() == Vector3i(0,1,0),"wrong type refused")
	a.send_command(RigCommand.new("stash","weapon",uid))
	_check(rig.current().x == 1 and not stash.item_by_uid(old).is_empty(),"swap from stash")
	a.send_command(TakeFromStashCommand.new(old))
	a.send_command(RigCommand.new("backpack","weapon",old))
	_check(rig.current().x == 0 and not pack.item_by_uid(uid).is_empty(),"swap from backpack")
	a.send_command(RigCommand.new("weapon","backpack",old,Vector2i(1,0)))
	_check(rig.current().x == -1 and pack.item_count() == 2,"unequip")
	a.send_command(RigCommand.new("backpack","weapon",old))
	var ids := {}
	for grid: GridModel in [stash,pack,rig.sockets[0],rig.sockets[1],rig.sockets[2],rig.sockets[3]]:
		for item: Dictionary in grid.get_items():
			ids[item.uid] = true
	_check(ids.size() == 12 and pack.item_count() == 1 and stash.item_count() == 7,"twelve unique items")
	var room := (load("res://core/data/relay.tres") as RaidRoom).duplicate(true) as RaidRoom
	room.melee = RaidRoom.OFF
	room.crossbow = RaidRoom.OFF
	room.points = {Vector2i(2,6):"teeth", Vector2i(5,3):"vent", Vector2i(8,4):"arc"}
	_check(room.problem().is_empty(),"trial room")
	a.send_command(SetupBattleCommand.new("test",room))
	var start := model.player_hp
	a.send_command(RigCommand.new("backpack","weapon",uid))
	_check(rig.current().x == 0,"blocked in field")
	a.send_command(MovePlayerCommand.new(Vector2i.LEFT))
	_check(model.turn == 0 and TurnDevices.remaining("teeth",model.turn) == 3,"blocked move free")
	a.send_command(MovePlayerCommand.new(Vector2i.RIGHT))
	a.send_command(AdvanceRaidCommand.new())
	_check(model.turn == 2 and model.player_hp == start and TurnDevices.remaining("teeth",2) == 1,"telegraph")
	a.send_command(AdvanceRaidCommand.new())
	_check(model.player_hp == start-18 and model.devices.size() == 3,"teeth hit")
	for i: int in range(3):
		a.send_command(AdvanceRaidCommand.new())
	_check(model.player_hp == start-36,"repeated hit")
	_check(not TurnDevices.cells("arc",Vector2i(8,4),model).has(Vector2i(8,3)),"arc is horizontal")
	_check(not TurnDevices.cells("vent",Vector2i(5,3),model).has(Vector2i(6,3)),"wall blocks steam")
	GxWriteGuard.begin()
	model.set_player_pos(Vector2i(1,6))
	model.add_enemy("melee",Vector2i(2,6),10,2)
	model.set_turn(8)
	GxWriteGuard.end()
	a.send_command(AdvanceRaidCommand.new())
	_check(model.enemy_count() == 0 and model.has_chest_at(Vector2i(2,6)) and not loot.get_container(BattleModel.CHEST_CONTAINER_BASE+1).is_empty(),"trap awards chest")
	var folder := "res://.godot/sector-test-%d/" % Time.get_ticks_usec()
	_check(DirAccess.make_dir_recursive_absolute(folder) == OK, "scratch directory")
	_check(RoomLibrary.store(room,folder) == OK,"store level")
	var file := folder + room.title.sha256_text() + ".cfg"
	var read := RoomLibrary.read(file)
	_check(read != null and read.features() == room.features() and read.terrain == room.terrain,"reload level")
	room.turn_limit += 12
	_check(RoomLibrary.store(room,folder) == OK and RoomLibrary.read(file).turn_limit == room.turn_limit,"resave")
	var options := a.get_model(SettingsModel) as SettingsModel
	var keys := SettingsModel.KEYS.duplicate()
	keys["地图"] = KEY_P
	var prefs := SettingsModel.DEFAULTS.duplicate()
	prefs.volume = 43
	prefs.hints = false
	a.send_command(OptionsCommand.new(prefs,keys,folder+"options.cfg"))
	a.send_command(OptionsCommand.new({}, {},folder+"options.cfg"))
	_check(options.translated(KEY_P)==KEY_M and options.translated(KEY_M)==KEY_NONE and not options.prefs.hints and is_equal_approx(options.master_volume,0.43),"saved prefs and bindings")
	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(folder+"options.cfg")
	DirAccess.remove_absolute(folder)
	a.deinitialize()
	print("SECTOR_SIX: all passed" if failed==0 else "SECTOR_SIX: %d failures" % failed)
	quit(0 if failed==0 else 1)
