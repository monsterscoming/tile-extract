extends SceneTree
## 货架：独立于仓库的额外储存；大厅只展示货架；货柜抽屉可与货架互搬；失败结算保留。

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL: " + message)


func _run() -> void:
	var arch := GameArchitecture.new()
	arch.initialize()
	arch.send_command(RigCommand.new())
	var shelf := arch.get_model(ShelfModel) as ShelfModel
	var stash := arch.get_model(StashModel) as StashModel
	var bag := arch.get_model(BackpackModel) as BackpackModel
	_check(shelf.width == 16 and shelf.height == 5, "shelf is a 16x5 extra grid")
	_check(stash.width != shelf.width or stash.height != shelf.height, "shelf size is independent of stash")
	var loot := arch.get_model(LootModel) as LootModel
	GxWriteGuard.begin()
	var uid := loot.new_uid()
	stash.add_item({"uid": uid, "def_id": "cloth", "x": 0, "y": 0})
	GxWriteGuard.end()
	var move := ShelfMoveCommand.new("stash", "shelf", uid, 2, 1, false)
	arch.send_command(move)
	_check(move.applied and stash.item_by_uid(uid).is_empty()
		and int(shelf.item_by_uid(uid).get("x", -1)) == 2, "stash goods can be placed on the shelf")
	var back := ShelfMoveCommand.new("shelf", "stash", uid)
	arch.send_command(back)
	_check(back.applied and shelf.item_by_uid(uid).is_empty()
		and not stash.item_by_uid(uid).is_empty(), "shelf goods can return to stash")
	GxWriteGuard.begin()
	shelf.add_item({"uid": uid, "def_id": "cloth", "x": 0, "y": 0})
	stash.remove_by_uid(uid)
	var bag_uid := loot.new_uid()
	bag.add_item({"uid": bag_uid, "def_id": "tape", "x": 0, "y": 0})
	GxWriteGuard.end()
	arch.send_command(SetupBattleCommand.new("shelf_test", load("res://core/data/basin.tres") as RaidRoom))
	arch.send_command(FinishRaidCommand.new(true))
	_check(not shelf.item_by_uid(uid).is_empty() and bag.item_by_uid(bag_uid).is_empty(),
		"failed raid keeps shelf goods")
	arch.deinitialize()

	change_scene_to_file("res://scenes/main.tscn")
	await process_frame
	await process_frame
	var main := current_scene
	var shop := main.get_node("%HubPage") as PawnshopView
	_check(shop.has_node("ShelfScroll") and not shop.has_node("BackpackScroll")
		and not shop.has_node("VaultScroll") and not shop.has_node("StashScroll"),
		"lobby shows shelf without backpack or vault")
	_check(main.get_node_or_null("%ShelfGrid") == null, "warehouse page does not stack a shelf")
	_check(main.get_node_or_null("%CabinetStashGrid") != null, "lobby cabinet drawer keeps a stash grid")
	main.queue_free()
	await process_frame
	_check(GxWriteGuard.violation_count() == 0, "shelf writes stay inside commands")
	print("SHELF_TEST: all passed" if _failures == 0 else "SHELF_TEST: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
