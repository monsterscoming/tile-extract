extends SceneTree
## 使用真实命令和隔离的架构实例，不读写存档。

var _failures := 0
var _a: GxArchitecture
var _m: BattleModel
var _pack: BackpackModel
var _loot: LootModel
var _room: RaidRoom


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, text: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL: ", text)


func _begin() -> void:
	_a.send_command(SetupBattleCommand.new("demo_room", _room))


func _resolve() -> void:
	for i: int in range(4):
		if _m.phase != "enemy":
			return
		var e := _m.next_pending_enemy()
		if e.is_empty():
			break
		_a.send_command(ResolveEnemyActionCommand.new(int(e["id"])))
	_check(_m.phase != "enemy", "enemy phase must terminate")


func _run() -> void:
	_a = GameArchitecture.new()
	_a.initialize()
	_m = _a.get_model(BattleModel) as BattleModel
	_pack = _a.get_model(BackpackModel) as BackpackModel
	_loot = _a.get_model(LootModel) as LootModel
	_room = (load("res://core/data/relay.tres") as RaidRoom).duplicate(true) as RaidRoom
	_check(_room.problem().is_empty(), "default room must be valid")
	var bad := _room.duplicate(true) as RaidRoom
	bad.melee = bad.spawn
	_check(not bad.problem().is_empty(), "stacked units")
	bad.melee = _room.melee
	bad.terrain = "########\n#bbbbbb#\n########\n#b#oooo#\n#b#oooo#\n########"
	bad.spawn = Vector2i(1, 1)
	bad.melee = Vector2i(5, 1)
	bad.crossbow = Vector2i(6, 1)
	bad.exit_cell = Vector2i(6, 4)
	bad.cache_cell = Vector2i(2, 1)
	_check(not bad.problem().is_empty(), "unreachable exit")
	GxWriteGuard.begin()
	var initial := _loot.new_uid()
	_pack.add_item({"uid":initial, "def_id":"ration"})
	GxWriteGuard.end()
	_begin()
	_check(_m.turn_limit == _room.turn_limit and _m.has_chest_at(_room.cache_cell), "room loaded")
	_check(_m.get_loadout() == _a.send_query(LoadoutQuery.new()), "deployment preview")
	var box := BattleModel.CHEST_CONTAINER_BASE
	_a.send_command(AdvanceRaidCommand.new(true))
	_a.send_command(SearchDeathChestCommand.new(box))
	_a.send_command(MovePlayerCommand.new(Vector2i.LEFT))
	_check(_m.turn == 0, "invalid actions are free")
	_a.send_command(MovePlayerCommand.new(Vector2i.RIGHT))
	_resolve()
	_check(_m.turn == 1 and _m.energy > 0, "opening match and clock")
	GxWriteGuard.begin()
	_m.set_player_pos(_room.cache_cell + Vector2i.LEFT)
	GxWriteGuard.end()
	for i: int in range(2):
		_a.send_command(SearchDeathChestCommand.new(box))
		_resolve()
	_check(_m.turn == 3 and _loot.get_loot(box).size() == 1, "two search turns")
	if not _loot.get_loot(box).is_empty():
		_a.send_command(PickupLootCommand.new(box, int(_loot.get_loot(box)[0]["uid"])))
	_check(_pack.item_count() == 2, "pickup")
	_a.send_command(FinishRaidCommand.new(true))
	_check(_pack.item_count() == 0 and _pack.item_by_uid(initial).is_empty(),
		"abandon loses all backpack loot including brought-in")
	_check(_m.phase == "lose" and _m.report.get("value", 0) > 0, "lost value reported")
	# 新一局再带一份军粮进去，验证局内用掉后超时照样无返还
	GxWriteGuard.begin()
	var supply := _loot.new_uid()
	_pack.add_item({"uid": supply, "def_id": "ration"})
	GxWriteGuard.end()
	_begin()
	GxWriteGuard.begin()
	_m.set_turn(_m.turn_limit - 1)
	GxWriteGuard.end()
	_a.send_command(UseConsumableCommand.new(0))
	_check(_m.phase == "lose" and _m.report.get("cause") == "撤离超时" and _pack.item_count() == 0, "timeout on supply, no refund")
	_begin()
	GxWriteGuard.begin()
	for e: Dictionary in _m.get_enemies():
		_m.damage_enemy(int(e["id"]), 999)
	_m.set_player_pos(_room.exit_cell)
	GxWriteGuard.end()
	_a.send_command(AdvanceRaidCommand.new(true))
	_check(_m.exit_progress == 1 and _m.phase == "player", "clear is not victory")
	_a.send_command(MovePlayerCommand.new(Vector2i.LEFT))
	_check(_m.exit_progress == 0 and _m.turn == 2, "leaving resets extraction")
	_a.send_command(MovePlayerCommand.new(Vector2i.RIGHT))
	GxWriteGuard.begin()
	_m.set_turn(_room.turn_limit - _room.exit_turns)
	GxWriteGuard.end()
	for i: int in range(_room.exit_turns):
		_a.send_command(AdvanceRaidCommand.new(true))
	_check(_m.phase == "extracted" and _pack.item_count() == 1, "last turn extraction and bonus")
	_a.send_command(FinishRaidCommand.new(true))
	_check(_pack.item_count() == 1 and _m.report.get("success", false), "idempotent report")
	_begin()
	GxWriteGuard.begin()
	_m.set_player_pos(_room.exit_cell)
	_m.set_player_hp(1)
	_m.exit_progress = _room.exit_turns - 1
	var attacker := int(_m.get_enemies()[0]["id"])
	_m.set_enemy_intent(attacker, {"kind":"attack", "damage": 20, "cells":[_room.exit_cell]})
	GxWriteGuard.end()
	_a.send_command(AdvanceRaidCommand.new(true))
	_check(_m.phase == "enemy", "last tick does not skip enemy")
	_resolve()
	_check(_m.report.get("cause") == "行动中倒下", "death before extraction")
	var art := load("res://assets/art/field.tres") as FieldArt
	for key: String in LootCatalog.ITEMS:
		_check(art.get(key) is Texture2D, "art: " + key)
	var view := GridGridView.new()
	view.cell_size = 64
	_check(view.get_combined_minimum_size() == Vector2(396, 268), "cell size updates layout")
	_check(view.cell_at(Vector2(71, 72)) == Vector2i(1, 1), "hit testing matches cell size")
	view.free()
	_a.deinitialize()
	_a = null
	print("RAID_TEST: all passed" if _failures == 0 else "RAID_TEST: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
