extends SceneTree
## 项目层回归：搜刮 / 背包 / 仓库 的规则、命令、事件与查询。
## Run: godot --headless --path . --script res://tests/test_loot_inventory.gd
##
## 套件自建裸 GxArchitecture，不依赖 autoload 装配，才能 headless 运行。

const ARRANGE_STASH := preload("res://core/commands/arrange_stash_command.gd")

var _done := false
var _architectures: Array[GxArchitecture] = []


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var failures := 0
	failures += _t_catalog_is_consistent()
	failures += _t_fits_bounds_and_overlap()
	failures += _t_auto_place_finds_spot_and_respects_capacity()
	failures += _t_search_turns_and_completion()
	failures += _t_containers_have_own_lists_and_reopen_costs_no_turns()
	failures += _t_roll_tiers_are_bounded()
	failures += _t_pickup_respects_capacity_and_removes_pending()
	failures += _t_pickup_loot_at_cell_with_rotation()
	failures += _t_pickup_repacks_fragmented_backpack()
	failures += _t_put_backpack_item_into_container()
	failures += _t_cross_grid_swap_backpack_and_container()
	failures += _t_cross_grid_swap_refused_when_source_full()
	failures += _t_cross_grid_swap_rotates_displaced_item()
	failures += _t_cross_grid_swap_loot_and_stash()
	failures += _t_move_loot_item_inside_container()
	failures += _t_cross_grid_store_and_take_swap()
	failures += _t_main_scene_grids_share_cell_size()
	failures += _t_stash_actions_have_store_and_arrange_buttons()
	failures += _t_battle_scene_chest_ui_uses_shared_grids()
	failures += _t_stash_is_a_grid_with_footprints()
	failures += _t_move_stash_item_command()
	failures += _t_arrange_stash_command()
	failures += _t_swap_when_space_allows()
	failures += _t_swap_refused_when_no_room()
	failures += _t_swap_rotated_and_stash_swap()
	failures += _t_swap_big_item_with_multiple_small_items()
	failures += _t_container_loot_grid_uses_footprints()
	failures += _t_move_command_rejects_overlap_and_accepts_valid()
	failures += _t_store_and_take_roundtrip()
	failures += _t_summary_query_counts_cells_and_value()
	failures += _t_can_place_query_matches_system()
	failures += _t_reset_clears_everything()
	failures += _t_rotation_swaps_footprint()
	failures += _t_move_command_with_rotation()
	failures += _t_auto_place_falls_back_to_rotated()
	failures += _t_take_from_stash_at_cell_with_rotation()
	failures += _t_can_place_query_with_rotation()
	failures += _t_drag_payload_rotation()
	failures += _t_drop_origin_is_pixel_precise()
	failures += _t_chest_reveal_blocks_pickup_until_loaded()
	failures += _t_view_does_not_write_models_directly()
	for architecture: GxArchitecture in _architectures:
		if is_instance_valid(architecture):
			architecture.deinitialize()
	GameArchitecture.reset_instance()
	GxArchitecture.clear_default()
	if failures > 0:
		print("LOOT_INVENTORY_TEST: %d failure(s)" % failures)
		quit(1)
	else:
		print("LOOT_INVENTORY_TEST: all passed")
		quit(0)
	return true


func _fail(label: String) -> int:
	print("  FAIL: %s" % label)
	return 1


func _make_architecture() -> GxArchitecture:
	var architecture := GxArchitecture.new()
	_architectures.append(architecture)
	architecture.initialize()
	architecture.register_model(BackpackModel.new())
	architecture.register_model(StashModel.new())
	architecture.register_model(LootModel.new())
	architecture.register_system(InventorySystem.new())
	architecture.register_system(LootSystem.new())
	return architecture


func _seed_loot(architecture: GxArchitecture, container_id: int, item: Dictionary) -> void:
	var loot_model := architecture.get_model(LootModel) as LootModel
	var inventory := architecture.get_system(InventorySystem) as InventorySystem
	GxWriteGuard.begin()
	inventory.auto_place(loot_model.get_loot_grid(container_id), item)
	GxWriteGuard.end()


func _t_catalog_is_consistent() -> int:
	var expected_turns := {"white": 2, "green": 4, "blue": 6, "purple": 8, "gold": 10}
	for tier: String in LootCatalog.container_tiers():
		var container: Dictionary = LootCatalog.container_def(tier)
		if container.is_empty():
			return _fail("container tier '%s' has no definition" % tier)
		if int(container.get("turns", -1)) != int(expected_turns[tier]):
			return _fail("container '%s' turns should be %d" % [tier, int(expected_turns[tier])])
		var drops: Array = container.get("drops", [])
		if drops.is_empty():
			return _fail("container '%s' has no drops" % tier)
		for drop: Dictionary in drops:
			if LootCatalog.items_of_tier(String(drop.get("tier", ""))).is_empty():
				return _fail("drop tier '%s' has no items" % String(drop.get("tier", "")))
			if float(drop.get("weight", 0)) <= 0.0:
				return _fail("drop weight must be positive")
		var count_range: Array = container.get("count", [])
		if count_range.size() != 2 or int(count_range[0]) > int(count_range[1]):
			return _fail("container '%s' has a bad count range" % tier)
	for def_id: String in LootCatalog.ITEMS:
		var def: Dictionary = LootCatalog.item_def(def_id)
		var w: int = int(def.get("w", 0))
		var h: int = int(def.get("h", 0))
		if w <= 0 or h <= 0 or w > GridModel.DEFAULT_WIDTH or h > GridModel.DEFAULT_HEIGHT:
			return _fail("item '%s' has an invalid footprint" % def_id)
		if int(def.get("value", -1)) <= 0:
			return _fail("item '%s' needs a positive value" % def_id)
	var crown: Dictionary = LootCatalog.item_def("kings_crown")
	if crown.is_empty() or int(crown.get("w", 0)) != 3 or int(crown.get("h", 0)) != 4:
		return _fail("kings_crown must be the 3x4 red big item")
	return 0


func _t_fits_bounds_and_overlap() -> int:
	var backpack := BackpackModel.new()
	var inventory := InventorySystem.new()
	backpack.add_item({"uid": 1, "def_id": "saw_disk", "x": 1, "y": 1})
	if not inventory.fits(backpack, "gear", 0, 0):
		return _fail("a 1x1 item should fit at (0,0)")
	if inventory.fits(backpack, "gear", 1, 1):
		return _fail("(1,1) is occupied by the 2x2 item")
	if inventory.fits(backpack, "gear", 2, 2):
		return _fail("(2,2) is occupied by the 2x2 item")
	if not inventory.fits(backpack, "gear", 3, 1):
		return _fail("(3,1) should be free next to the 2x2 item")
	if inventory.fits(backpack, "gear", GridModel.DEFAULT_WIDTH, 0):
		return _fail("out of bounds x must not fit")
	if inventory.fits(backpack, "kings_crown", 4, 0):
		return _fail("a 3x4 item at x=4 must not fit in a 6-wide backpack")
	if not inventory.fits(backpack, "saw_disk", 4, 2):
		return _fail("the 2x2 item should move to (4,2)")
	if inventory.fits(backpack, "saw_disk", 5, 2):
		return _fail("a 2x2 item at x=5 must not fit")
	if inventory.fits(backpack, "no_such_item", 0, 0):
		return _fail("unknown def_id must not fit")
	if not inventory.fits(backpack, "kings_crown", 0, 0, 1):
		return _fail("ignoring its own uid should allow the 3x4 crown at (0,0)")
	return 0


func _t_auto_place_finds_spot_and_respects_capacity() -> int:
	var backpack := BackpackModel.new()
	var inventory := InventorySystem.new()
	# 6×4 = 24 格，2×2 的物品刚好能放 6 个
	for i: int in range(6):
		if not inventory.auto_place(backpack, {"uid": i + 1, "def_id": "saw_disk"}):
			return _fail("auto_place should fit 2x2 item #%d into a 6x4 backpack" % (i + 1))
	if inventory.auto_place(backpack, {"uid": 99, "def_id": "gear"}):
		return _fail("a full backpack must reject a 1x1 item")
	if inventory.used_cells(backpack) != GridModel.DEFAULT_WIDTH * GridModel.DEFAULT_HEIGHT:
		return _fail("six 2x2 items should use all 24 cells, used=%d" % inventory.used_cells(backpack))
	return 0


func _t_search_turns_and_completion() -> int:
	var architecture := _make_architecture()
	var loot_model := architecture.get_model(LootModel) as LootModel
	var progress_events: Array[String] = []
	var found_counts: Array[int] = []
	architecture.register_event(SearchProgressedEvent, func(event: SearchProgressedEvent) -> void:
		progress_events.append("%d:%d/%d/%s" % [event.container_id, event.done, event.total, str(event.completed)]))
	architecture.register_event(LootFoundEvent, func(event: LootFoundEvent) -> void:
		found_counts.append(event.count))
	# 还没注册/打开容器：推进回合无效
	architecture.send_command(SearchTurnCommand.new())
	if loot_model.turns_used != 0:
		return _fail("searching before registering/opening a container must do nothing")
	architecture.send_command(RegisterContainerCommand.new(0, "white"))
	architecture.send_command(OpenContainerCommand.new(0))
	if int(loot_model.get_container(0).get("total", 0)) != 2:
		return _fail("white container should need 2 turns")
	if int(loot_model.get_container(0).get("done", 0)) != 0:
		return _fail("opening a fresh container should start at 0/2")
	architecture.send_command(SearchTurnCommand.new())
	if int(loot_model.get_container(0).get("done", 0)) != 1 or loot_model.turns_used != 1:
		return _fail("first search turn should advance to 1/2 and spend 1 turn")
	if not loot_model.get_loot(0).is_empty():
		return _fail("loot should only appear after the final search turn")
	architecture.send_command(SearchTurnCommand.new())
	var container: Dictionary = loot_model.get_container(0)
	if not bool(container.get("searched", false)):
		return _fail("second search turn should complete the white container")
	if loot_model.turns_used != 2:
		return _fail("two search turns should spend exactly 2 turns")
	if loot_model.get_loot(0).size() != 1:
		return _fail("white container should yield exactly 1 item, got %d" % loot_model.get_loot(0).size())
	if found_counts != [1]:
		return _fail("LootFoundEvent should fire once with count 1, got %s" % str(found_counts))
	if progress_events.size() != 3:
		return _fail("expected 3 progress events (open + 2 turns), got %d" % progress_events.size())
	if not progress_events[0].begins_with("0:0/2/"):
		return _fail("first progress event should be the open event 0/2, got %s" % progress_events[0])
	architecture.send_command(SearchTurnCommand.new())
	if loot_model.turns_used != 2 or loot_model.get_loot(0).size() != 1:
		return _fail("searching a completed container must be a no-op")
	return 0

func _t_containers_have_own_lists_and_reopen_costs_no_turns() -> int:
	var architecture := _make_architecture()
	var loot_model := architecture.get_model(LootModel) as LootModel
	architecture.send_command(RegisterContainerCommand.new(0, "white"))
	architecture.send_command(RegisterContainerCommand.new(1, "green"))
	architecture.send_command(RegisterContainerCommand.new(2, "gold"))
	# 容器 0：白箱 2 回合 → 它自己的列表
	architecture.send_command(OpenContainerCommand.new(0))
	architecture.send_command(SearchTurnCommand.new())
	architecture.send_command(SearchTurnCommand.new())
	var loot0: Array[Dictionary] = loot_model.get_loot(0)
	if loot0.size() != 1:
		return _fail("white container should have its own 1 item, got %d" % loot0.size())
	# 容器 1：绿箱 4 回合 → 它自己的列表
	architecture.send_command(OpenContainerCommand.new(1))
	if loot_model.turns_used != 2:
		return _fail("opening another container must not spend a turn by itself")
	architecture.send_command(SearchTurnCommand.new())
	if int(loot_model.get_container(1).get("done", 0)) != 1 or int(loot_model.get_container(0).get("done", 0)) != 2:
		return _fail("progress must be tracked per container")
	for _i: int in range(3):
		architecture.send_command(SearchTurnCommand.new())
	if not bool(loot_model.get_container(1).get("searched", false)):
		return _fail("green container should be searched after 4 turns")
	var loot1: Array[Dictionary] = loot_model.get_loot(1)
	if loot1.is_empty() or loot1.size() > 2:
		return _fail("green container should hold 1-2 items in its own list, got %d" % loot1.size())
	if loot_model.turns_used != 6:
		return _fail("turns_used should be 2 + 4 = 6, got %d" % loot_model.turns_used)
	# 再次打开已搜过的容器 0：只切列表，不消耗回合、不重新搜索
	architecture.send_command(OpenContainerCommand.new(0))
	if int(loot_model.active_container_id.get_value()) != 0:
		return _fail("reopening a searched container should switch the active container")
	if loot_model.turns_used != 6:
		return _fail("reopening a searched container must not spend turns, got %d" % loot_model.turns_used)
	architecture.send_command(SearchTurnCommand.new())
	if loot_model.turns_used != 6:
		return _fail("SearchTurnCommand on a searched container must be a no-op")
	if loot_model.get_loot(0).size() != loot0.size():
		return _fail("reopening must not reroll or clear the container's own list")
	# 容器 2 仍是未搜索状态，不受影响
	var c2: Dictionary = loot_model.get_container(2)
	if int(c2.get("done", 0)) != 0 or bool(c2.get("searched", false)):
		return _fail("an untouched container must stay unsearched")
	if not loot_model.get_loot(2).is_empty():
		return _fail("an untouched container should have no loot")
	return 0

func _t_roll_tiers_are_bounded() -> int:
	var loot_system := LootSystem.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for tier: String in LootCatalog.container_tiers():
		var container: Dictionary = LootCatalog.container_def(tier)
		var allowed: Array[String] = []
		for drop: Dictionary in container.get("drops", []):
			allowed.append(String(drop.get("tier", "")))
		var count_range: Array = container.get("count", [1, 1])
		for _i: int in range(200):
			var rolled: Array[String] = loot_system.roll_def_ids(tier, rng)
			if rolled.size() < int(count_range[0]) or rolled.size() > int(count_range[1]):
				return _fail("roll size %d out of range for tier '%s'" % [rolled.size(), tier])
			for def_id: String in rolled:
				var def: Dictionary = LootCatalog.item_def(def_id)
				if def.is_empty():
					return _fail("rolled unknown item '%s'" % def_id)
				if def_id.begins_with("kit_"):
					# v1.2 装备掉率：只有配置了 gear_chance 的容器能掉装备（替换掉原品质池的一件）
					if float(container.get("gear_chance", 0.0)) <= 0.0:
						return _fail("container '%s' rolled gear '%s' without gear_chance" % [tier, def_id])
					continue
				if not allowed.has(String(def.get("tier", ""))):
					return _fail("container '%s' rolled a forbidden tier '%s'" % [tier, String(def.get("tier", ""))])
	return 0


func _t_pickup_respects_capacity_and_removes_pending() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	var loot_model := architecture.get_model(LootModel) as LootModel
	# 注册两个容器，确认拾取只动指定容器的列表
	architecture.send_command(RegisterContainerCommand.new(0, "white"))
	architecture.send_command(RegisterContainerCommand.new(1, "white"))
	_seed_loot(architecture, 0, {"uid": 201, "def_id": "gear"})
	_seed_loot(architecture, 1, {"uid": 301, "def_id": "gear"})
	architecture.send_command(PickupLootCommand.new(0, 201))
	if not loot_model.get_loot(0).is_empty():
		return _fail("a successful pickup must remove the item from that container's list")
	if loot_model.get_loot(1).size() != 1:
		return _fail("picking from container 0 must not touch container 1's list")
	if backpack.get_items().size() != 1:
		return _fail("a successful pickup must place the item in the backpack")
	# 背包被两顶王冠（3×4 ×2 = 24 格）占满：连 1×1 也放不下
	architecture.send_command(ResetRunCommand.new())
	GxWriteGuard.begin()
	backpack.add_item({"uid": 101, "def_id": "kings_crown", "x": 0, "y": 0})
	backpack.add_item({"uid": 102, "def_id": "kings_crown", "x": 3, "y": 0})
	GxWriteGuard.end()
	_seed_loot(architecture, 0, {"uid": 202, "def_id": "gear"})
	architecture.send_command(PickupLootCommand.new(0, 202))
	if loot_model.get_loot(0).size() != 1:
		return _fail("a full 24-cell backpack must reject the pickup")
	if backpack.get_items().size() != 2:
		return _fail("a rejected pickup must not change the backpack")
	architecture.send_command(PickupLootCommand.new(0, 999))
	if loot_model.get_loot(0).size() != 1:
		return _fail("an out-of-range loot index must be a no-op")
	return 0

func _t_pickup_repacks_fragmented_backpack() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	var loot_model := architecture.get_model(LootModel) as LootModel
	var inventory := architecture.get_system(InventorySystem) as InventorySystem
	architecture.send_command(RegisterContainerCommand.new(0, "white"))
	# 碎片化背包：王冠(3×4) + 两个链锯盘(2×2) + 竖放螺栓(1×2@5,1)；只剩 (5,0) 与 (5,3) 两个不相邻空格（总面积 2）
	GxWriteGuard.begin()
	backpack.add_item({"uid": 501, "def_id": "kings_crown", "x": 0, "y": 0})
	backpack.add_item({"uid": 502, "def_id": "saw_disk", "x": 3, "y": 0})
	backpack.add_item({"uid": 503, "def_id": "saw_disk", "x": 3, "y": 2})
	backpack.add_item({"uid": 504, "def_id": "bolt", "x": 5, "y": 1})
	GxWriteGuard.end()
	if inventory.find_free_spot(backpack, "bolt").x >= 0 or inventory.find_free_spot(backpack, "bolt", -1, true).x >= 0:
		return _fail("the fragmented backpack should have no contiguous 1x2 or 2x1 free spot")
	_seed_loot(architecture, 0, {"uid": 402, "def_id": "bolt"})
	if inventory.plan_repack(backpack, {"uid": 402, "def_id": "bolt"}).is_empty():
		return _fail("plan_repack should find a layout for the fragmented backpack plus a bolt")
	architecture.send_command(PickupLootCommand.new(0, 402))
	if not loot_model.get_loot(0).is_empty():
		return _fail("a repacked pickup should remove the item from the container")
	if backpack.item_by_uid(402).is_empty():
		return _fail("the picked item should be in the backpack after repacking")
	var bad: int = _grid_layout_is_valid(backpack, inventory, 5)
	if bad != 0:
		return bad
	if inventory.used_cells(backpack) != 24:
		return _fail("4 existing items (22 cells) + bolt (2 cells) should fill all 24 cells, got %d" % inventory.used_cells(backpack))
	# 总空格够但几何上无解（剩余 4 格是 1 宽的整列，放不下 2×2）：规划器拒绝，命令保持背包不变、物品留在容器
	architecture.send_command(ResetRunCommand.new())
	GxWriteGuard.begin()
	backpack.add_item({"uid": 511, "def_id": "kings_crown", "x": 0, "y": 0})
	backpack.add_item({"uid": 512, "def_id": "saw_disk", "x": 3, "y": 0})
	backpack.add_item({"uid": 513, "def_id": "saw_disk", "x": 3, "y": 2})
	GxWriteGuard.end()
	_seed_loot(architecture, 0, {"uid": 403, "def_id": "saw_disk"})
	if not inventory.plan_repack(backpack, {"uid": 403, "def_id": "saw_disk"}).is_empty():
		return _fail("plan_repack must reject a 2x2 item when the only 4 free cells form a 1-wide column")
	architecture.send_command(PickupLootCommand.new(0, 403))
	if loot_model.get_loot(0).size() != 1 or backpack.item_count() != 3:
		return _fail("an unsolvable repack must leave both the backpack and the container untouched")
	return 0


## 校验网格里所有物品都在界内、互不重叠，且 used_cells 与实际占格数一致。
func _grid_layout_is_valid(grid: GridModel, inventory: InventorySystem, expected_count: int) -> int:
	var items: Array[Dictionary] = grid.get_items()
	if items.size() != expected_count:
		return _fail("grid should hold %d items, got %d" % [expected_count, items.size()])
	var cells: Dictionary = {}
	for i: int in range(items.size()):
		var item: Dictionary = items[i]
		var def_id: String = String(item.get("def_id", ""))
		var rotated: bool = bool(item.get("rotated", false))
		var size_cells: Vector2i = LootCatalog.item_size(def_id, rotated)
		var ax: int = int(item.get("x", -1))
		var ay: int = int(item.get("y", -1))
		if size_cells.x <= 0 or ax < 0 or ay < 0 or ax + size_cells.x > grid.width or ay + size_cells.y > grid.height:
			return _fail("item %d (%s) is out of bounds: (%d,%d) size %s" % [i, def_id, ax, ay, str(size_cells)])
		for yy: int in range(ay, ay + size_cells.y):
			for xx: int in range(ax, ax + size_cells.x):
				var key: String = "%d,%d" % [xx, yy]
				if cells.has(key):
					return _fail("cell %s is occupied by two items" % key)
				cells[key] = true
	if inventory.used_cells(grid) != cells.size():
		return _fail("used_cells (%d) should match occupied cells (%d)" % [inventory.used_cells(grid), cells.size()])
	return 0


func _t_put_backpack_item_into_container() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	var loot_model := architecture.get_model(LootModel) as LootModel
	var inventory := architecture.get_system(InventorySystem) as InventorySystem
	architecture.send_command(RegisterContainerCommand.new(0, "white"))
	# 未搜完的容器不能放东西进去（uid 避开容器掉落物的自增 uid）
	GxWriteGuard.begin()
	backpack.add_item({"uid": 701, "def_id": "gear", "x": 0, "y": 0})
	GxWriteGuard.end()
	architecture.send_command(PutInContainerCommand.new(0, 701, 2, 1, false))
	if backpack.item_by_uid(701).is_empty() or inventory.used_cells(loot_model.get_loot_grid(0)) != 0:
		return _fail("an unsearched container must not accept deposited items")
	# 搜完白箱（2 回合，1 件战利品）后再放
	architecture.send_command(OpenContainerCommand.new(0))
	architecture.send_command(SearchTurnCommand.new())
	architecture.send_command(SearchTurnCommand.new())
	var grid: GridModel = loot_model.get_loot_grid(0)
	var before_count: int = grid.item_count()
	GxWriteGuard.begin()
	backpack.add_item({"uid": 2, "def_id": "bolt", "x": 5, "y": 0})
	GxWriteGuard.end()
	# 指定空格 + 旋转：螺栓 1x2 旋转成 2x1 放在 (4,3)
	architecture.send_command(PutInContainerCommand.new(0, 2, 4, 3, true))
	if not backpack.item_by_uid(2).is_empty():
		return _fail("a deposited item should leave the backpack")
	var deposited: Dictionary = grid.item_by_uid(2)
	if deposited.is_empty() or int(deposited.get("x", -1)) != 4 or int(deposited.get("y", -1)) != 3 or not bool(deposited.get("rotated", false)):
		return _fail("the deposited bolt should land at (4,3) with rotated=true, got %s" % str(deposited))
	if grid.item_count() != before_count + 1:
		return _fail("the container loot grid should gain one item, got %d -> %d" % [before_count, grid.item_count()])
	var bad: int = _grid_layout_is_valid(grid, inventory, before_count + 1)
	if bad != 0:
		return bad
	# 越界落点：拒绝，物品留在背包
	architecture.send_command(PutInContainerCommand.new(0, 701, 6, 0, false))
	if backpack.item_by_uid(701).is_empty():
		return _fail("an out-of-bounds deposit must be rejected")
	# 压到容器里已有物品：交换 —— 齿轮落进容器的 (ex, ey)，被压到的那件搬回背包
	var existing: Dictionary = grid.get_items()[0]
	var existing_uid: int = int(existing.get("uid", -1))
	var existing_def: String = String(existing.get("def_id", ""))
	var ex: int = int(existing.get("x", 0))
	var ey: int = int(existing.get("y", 0))
	architecture.send_command(PutInContainerCommand.new(0, 701, ex, ey, false))
	if not backpack.item_by_uid(701).is_empty() or grid.item_by_uid(701).is_empty():
		return _fail("a deposit overlapping an existing container item should swap instead of being rejected")
	var landed: Dictionary = grid.item_by_uid(701)
	if int(landed.get("x", -1)) != ex or int(landed.get("y", -1)) != ey:
		return _fail("the swapped-in gear should land on the container item's cell (%d,%d), got %s" % [ex, ey, str(landed)])
	var displaced: Dictionary = backpack.item_by_uid(existing_uid)
	if displaced.is_empty() or String(displaced.get("def_id", "")) != existing_def:
		return _fail("the container item displaced by the swap should move into the backpack")
	if grid.item_count() != before_count + 1:
		return _fail("a swap inside the container should keep its item count at %d, got %d" % [before_count + 1, grid.item_count()])
	bad = _grid_layout_is_valid(grid, inventory, before_count + 1)
	if bad != 0:
		return bad
	bad = _grid_layout_is_valid(backpack, inventory, 1)
	if bad != 0:
		return bad
	# 背包里没有该件时命令应为空操作
	architecture.send_command(PutInContainerCommand.new(0, 999, 0, 0, false))
	return 0


## 大厅仓库页保留背包 / 仓库网格，货柜抽屉另有一块仓库网格；三者必须使用同一格大小。
func _t_main_scene_grids_share_cell_size() -> int:
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if scene == null:
		return _fail("could not load scenes/main.tscn")
	var state: SceneState = scene.get_state()
	var sources: Array[String] = []
	var cell_sizes: Array[int] = []
	var min_sizes: Array[Vector2] = []
	for i: int in range(state.get_node_count()):
		var is_grid: bool = false
		var cell_size: int = 0
		var min_size := Vector2.ZERO
		for p: int in range(state.get_node_property_count(i)):
			var prop_name: String = String(state.get_node_property_name(i, p))
			var value: Variant = state.get_node_property_value(i, p)
			if prop_name == "source" and value is String and String(value) in ["backpack", "stash", "loot"]:
				is_grid = true
				sources.append(String(value))
			elif prop_name == "cell_size":
				cell_size = int(value)
			elif prop_name == "custom_minimum_size" and value is Vector2:
				min_size = value
		if not is_grid:
			continue
		cell_sizes.append(cell_size)
		min_sizes.append(min_size)
	if cell_sizes.size() != 3 or sources.count("backpack") != 1 or sources.count("stash") != 2 or sources.has("loot"):
		return _fail("lobby should have backpack, warehouse stash and cabinet stash grids: %s" % str(sources))
	for i: int in range(cell_sizes.size()):
		if cell_sizes[i] != 48:
			return _fail("grid %d should use cell_size 48 to match the backpack, got %d" % [i, cell_sizes[i]])
		if min_sizes[i] != Vector2(300, 204):
			return _fail("grid %d should have custom_minimum_size (300,204) = 6x4 cells at 48 + 12 padding, got %s" % [i, str(min_sizes[i])])
	return 0


func _t_stash_actions_have_store_and_arrange_buttons() -> int:
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if scene == null:
		return _fail("could not load main scene for stash actions")
	var state: SceneState = scene.get_state()
	var ratios := {}
	for i: int in range(state.get_node_count()):
		var node_name := String(state.get_node_name(i))
		if node_name not in ["StoreAllButton", "ArrangeStashButton"]:
			continue
		for p: int in range(state.get_node_property_count(i)):
			if String(state.get_node_property_name(i, p)) == "size_flags_stretch_ratio":
				ratios[node_name] = float(state.get_node_property_value(i, p))
	if not ratios.has("StoreAllButton") or not ratios.has("ArrangeStashButton"):
		return _fail("stash actions should contain separate store-all and arrange buttons")
	if float(ratios["StoreAllButton"]) >= float(ratios["ArrangeStashButton"]):
		return _fail("arrange button should be wider than store-all button")
	return 0


## 战斗场景的死亡宝箱「搜索弹窗 + 背包窗口」：两个网格与主界面同规格（6×4、格子 48、source=loot/backpack）。
func _t_battle_scene_chest_ui_uses_shared_grids() -> int:
	var scene: PackedScene = load("res://scenes/battle.tscn") as PackedScene
	if scene == null:
		return _fail("could not load scenes/battle.tscn")
	var state: SceneState = scene.get_state()
	var node_names: Array[String] = []
	var sources: Array[String] = []
	var mismatches: int = 0
	for i: int in range(state.get_node_count()):
		node_names.append(String(state.get_node_name(i)))
		var is_grid: bool = false
		var cell_size: int = 0
		var min_size := Vector2.ZERO
		var source: String = ""
		for p: int in range(state.get_node_property_count(i)):
			var prop_name: String = String(state.get_node_property_name(i, p))
			var value: Variant = state.get_node_property_value(i, p)
			if prop_name == "source" and value is String and String(value) in ["backpack", "stash", "loot"]:
				is_grid = true
				source = String(value)
			elif prop_name == "cell_size":
				cell_size = int(value)
			elif prop_name == "custom_minimum_size" and value is Vector2:
				min_size = value
		if not is_grid:
			continue
		sources.append(source)
		if cell_size != 48 or min_size != Vector2(300, 204):
			mismatches += 1
	if sources.size() != 2 or not sources.has("loot") or not sources.has("backpack"):
		return _fail("battle.tscn should contain the chest loot grid and backpack grid, found %s" % str(sources))
	if mismatches > 0:
		return _fail("battle chest grids should use cell_size 48 and min size (300,204) like the main scene")
	for required: String in ["ChestPanel", "ChestGrid", "ChestRingCenter", "ChestSearchTimer", "ChestBackpackWindow", "BackpackGrid"]:
		if not node_names.has(required):
			return _fail("battle.tscn is missing chest UI node '%s'" % required)
	# 宝箱搜索改成自动推进：不再有手动的「搜索」按钮
	if node_names.has("ChestSearchButton"):
		return _fail("battle.tscn should auto-advance chest search via ChestSearchTimer without a manual search button")
	# 状态只允许在按需地图内查看。
	for required_hud: String in ["HpLabel", "EnergyLabel", "WeaponLabel", "LoadoutLabel", "TurnLabel"]:
		if not node_names.has(required_hud):
			return _fail("battle.tscn is missing compact HUD node '%s'" % required_hud)
	for removed_hud: String in ["EnemyLabel", "HintLabel", "LogLabel", "Status", "Objective", "Keys", "Header", "ExtractButton", "SearchButton"]:
		if node_names.has(removed_hud):
			return _fail("battle.tscn HUD should stay compact; '%s' should be removed" % removed_hud)
	return 0


func _t_pickup_loot_at_cell_with_rotation() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	var loot_model := architecture.get_model(LootModel) as LootModel
	architecture.send_command(RegisterContainerCommand.new(0, "white"))
	_seed_loot(architecture, 0, {"uid": 401, "def_id": "bolt"})
	# 指定坐标 + 旋转：放到 (4,0) → 2x1
	architecture.send_command(PickupLootCommand.new(0, 401, 4, 0, true))
	var item: Dictionary = backpack.item_by_uid(401)
	if item.is_empty():
		return _fail("PickupLootCommand with a cell target should place the item")
	if int(item.get("x", -1)) != 4 or int(item.get("y", -1)) != 0 or not bool(item.get("rotated", false)):
		return _fail("the picked loot should land at (4,0) with rotated=true")
	if not loot_model.get_loot(0).is_empty():
		return _fail("the picked item should leave the container list")
	# 越界落点（旋转后 2x1 放到 x=5）：拒绝，物品留在容器列表
	_seed_loot(architecture, 0, {"uid": 402, "def_id": "bolt"})
	architecture.send_command(PickupLootCommand.new(0, 402, 5, 0, true))
	if loot_model.get_loot(0).size() != 1:
		return _fail("an out-of-bounds cell target must refuse the pickup")
	return 0


func _t_move_command_rejects_overlap_and_accepts_valid() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 1, "def_id": "saw_disk", "x": 0, "y": 0})
	backpack.add_item({"uid": 2, "def_id": "gear", "x": 4, "y": 0})
	GxWriteGuard.end()
	# 压到齿轮 → 交换：链锯盘去 (4,0)，齿轮回链锯盘原来的 (0,0)
	architecture.send_command(MoveBackpackItemCommand.new(1, 4, 0))
	var saw: Dictionary = backpack.item_by_uid(1)
	var gear: Dictionary = backpack.item_by_uid(2)
	if int(saw.get("x", -1)) != 4 or int(saw.get("y", -1)) != 0:
		return _fail("the dragged saw disk should take the drop spot (4,0)")
	if int(gear.get("x", -1)) != 0 or int(gear.get("y", -1)) != 0:
		return _fail("the gear should move into the saw disk's old spot (0,0)")
	# 越界落点（2x2 放到 x=5）→ 拒绝
	architecture.send_command(MoveBackpackItemCommand.new(1, 5, 0))
	saw = backpack.item_by_uid(1)
	if int(saw.get("x", -1)) != 4:
		return _fail("an out-of-bounds move must be rejected")
	# 空位普通移动 → 成功
	architecture.send_command(MoveBackpackItemCommand.new(1, 2, 2))
	saw = backpack.item_by_uid(1)
	if int(saw.get("x", -1)) != 2 or int(saw.get("y", -1)) != 2:
		return _fail("moving to a free 2x2 spot should succeed")
	return 0

func _t_store_and_take_roundtrip() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	var stash := architecture.get_model(StashModel) as StashModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 7, "def_id": "saw_disk", "x": 0, "y": 0})
	GxWriteGuard.end()
	architecture.send_command(StoreItemCommand.new(7))
	if not backpack.get_items().is_empty():
		return _fail("stored item should leave the backpack")
	if stash.get_items().size() != 1:
		return _fail("stored item should appear in the stash")
	architecture.send_command(TakeFromStashCommand.new(7))
	if stash.get_items().size() != 0:
		return _fail("taken item should leave the stash")
	if backpack.get_items().size() != 1:
		return _fail("taken item should return to the backpack")
	# 把背包塞满（两顶王冠 = 24 格）后，仓库里的物品取不出来
	architecture.send_command(StoreItemCommand.new(7))
	GxWriteGuard.begin()
	backpack.add_item({"uid": 8, "def_id": "kings_crown", "x": 0, "y": 0})
	backpack.add_item({"uid": 9, "def_id": "kings_crown", "x": 3, "y": 0})
	GxWriteGuard.end()
	architecture.send_command(TakeFromStashCommand.new(7))
	if stash.get_items().size() != 1:
		return _fail("take must be refused when the backpack has no room")
	if backpack.get_items().size() != 2:
		return _fail("a refused take must not change the backpack")
	return 0


func _t_summary_query_counts_cells_and_value() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 1, "def_id": "saw_disk", "x": 0, "y": 0})
	backpack.add_item({"uid": 2, "def_id": "gear", "x": 4, "y": 0})
	GxWriteGuard.end()
	var summary: Dictionary = architecture.send_query(BackpackSummaryQuery.new())
	if int(summary.get("used_cells", -1)) != 5:
		return _fail("used_cells should be 2x2 + 1 = 5, got %s" % str(summary.get("used_cells", -1)))
	if int(summary.get("capacity_cells", -1)) != 24:
		return _fail("capacity_cells should be 6x4 = 24")
	if int(summary.get("item_count", -1)) != 2:
		return _fail("item_count should be 2")
	if int(summary.get("total_value", -1)) != 160:
		return _fail("total_value should be 150 + 10 = 160, got %s" % str(summary.get("total_value", -1)))
	return 0


func _t_can_place_query_matches_system() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 1, "def_id": "saw_disk", "x": 0, "y": 0})
	GxWriteGuard.end()
	if not bool(architecture.send_query(CanPlaceQuery.new("gear", 4, 3))):
		return _fail("CanPlaceQuery should allow a free cell")
	if bool(architecture.send_query(CanPlaceQuery.new("gear", 0, 0))):
		return _fail("CanPlaceQuery should reject an occupied cell")
	if not bool(architecture.send_query(CanPlaceQuery.new("saw_disk", 0, 0, 1))):
		return _fail("CanPlaceQuery should allow moving an item onto its own cells")
	return 0


func _t_reset_clears_everything() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	var stash := architecture.get_model(StashModel) as StashModel
	var loot_model := architecture.get_model(LootModel) as LootModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 1, "def_id": "gear", "x": 0, "y": 0})
	stash.add_item({"uid": 2, "def_id": "gear"})
	GxWriteGuard.end()
	architecture.send_command(RegisterContainerCommand.new(0, "green"))
	architecture.send_command(OpenContainerCommand.new(0))
	architecture.send_command(SearchTurnCommand.new())
	architecture.send_command(ResetRunCommand.new())
	if not backpack.get_items().is_empty() or not stash.get_items().is_empty():
		return _fail("reset must clear backpack and stash")
	if loot_model.turns_used != 0:
		return _fail("reset must clear turns_used")
	if int(loot_model.active_container_id.get_value()) != -1:
		return _fail("reset must clear the active container")
	var c: Dictionary = loot_model.get_container(0)
	if c.is_empty() or int(c.get("done", 0)) != 0 or bool(c.get("searched", false)):
		return _fail("reset must keep container registration but clear its progress")
	if not loot_model.get_loot(0).is_empty():
		return _fail("reset must clear container loot")
	return 0

func _t_rotation_swaps_footprint() -> int:
	var backpack := BackpackModel.new()
	var inventory := InventorySystem.new()
	if LootCatalog.item_size("bolt", false) != Vector2i(1, 2):
		return _fail("bolt should be 1x2 unrotated")
	if LootCatalog.item_size("bolt", true) != Vector2i(2, 1):
		return _fail("bolt should be 2x1 rotated")
	if not inventory.fits(backpack, "bolt", 5, 0, -1, false):
		return _fail("a 1x2 bolt at x=5,y=0 should fit (6 wide)")
	if inventory.fits(backpack, "bolt", 5, 0, -1, true):
		return _fail("a 2x1 rotated bolt at x=5 would overflow (x+2 > 6)")
	if not inventory.fits(backpack, "bolt", 4, 0, -1, true):
		return _fail("a 2x1 rotated bolt at x=4 should fit")
	# 已放置的旋转物品，其它物品要按旋转后的尺寸避让
	backpack.add_item({"uid": 1, "def_id": "bolt", "x": 0, "y": 0, "rotated": true})
	if inventory.fits(backpack, "gear", 1, 0):
		return _fail("(1,0) is occupied by the rotated 2x1 bolt")
	if not inventory.fits(backpack, "gear", 0, 1):
		return _fail("(0,1) is free below the rotated 2x1 bolt")
	return 0


func _t_move_command_with_rotation() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 1, "def_id": "bolt", "x": 0, "y": 0})
	GxWriteGuard.end()
	# 旋转后 2 格宽，放到 x=5 会越界 → 拒绝
	architecture.send_command(MoveBackpackItemCommand.new(1, 5, 0, true))
	var item: Dictionary = backpack.item_by_uid(1)
	if int(item.get("x", -1)) != 0 or bool(item.get("rotated", true)):
		return _fail("an out-of-bounds rotated move must be rejected")
	# 旋转后放到 (4, 3) 合法
	architecture.send_command(MoveBackpackItemCommand.new(1, 4, 3, true))
	item = backpack.item_by_uid(1)
	if int(item.get("x", -1)) != 4 or int(item.get("y", -1)) != 3 or not bool(item.get("rotated", false)):
		return _fail("a valid rotated move should apply position and rotated=true")
	return 0


func _t_auto_place_falls_back_to_rotated() -> int:
	var backpack := BackpackModel.new()
	var inventory := InventorySystem.new()
	# 占满到只剩 (4,3) 与 (5,3) 两格相邻：1x2 放不下，旋转成 2x1 才放得下
	backpack.add_item({"uid": 1, "def_id": "kings_crown", "x": 0, "y": 0})
	backpack.add_item({"uid": 2, "def_id": "precision_disk", "x": 3, "y": 0})
	backpack.add_item({"uid": 3, "def_id": "gear", "x": 3, "y": 3})
	backpack.add_item({"uid": 6, "def_id": "gear", "x": 5, "y": 0})
	backpack.add_item({"uid": 7, "def_id": "gear", "x": 5, "y": 1})
	backpack.add_item({"uid": 8, "def_id": "gear", "x": 5, "y": 2})
	if not inventory.auto_place(backpack, {"uid": 4, "def_id": "bolt"}):
		return _fail("auto_place should fall back to the rotated orientation for the 1x2 bolt")
	var placed: Dictionary = backpack.item_by_uid(4)
	if int(placed.get("x", -1)) != 4 or int(placed.get("y", -1)) != 3:
		return _fail("the rotated bolt should land at (4,3), got (%s,%s)" % [str(placed.get("x", -1)), str(placed.get("y", -1))])
	if not bool(placed.get("rotated", false)):
		return _fail("a fallback placement must mark rotated=true")
	if inventory.auto_place(backpack, {"uid": 5, "def_id": "gear"}):
		return _fail("the backpack is now full and must reject another 1x1")
	return 0


func _t_take_from_stash_at_cell_with_rotation() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	var stash := architecture.get_model(StashModel) as StashModel
	GxWriteGuard.begin()
	stash.add_item({"uid": 7, "def_id": "bolt"})
	GxWriteGuard.end()
	# 指定坐标 + 旋转：放到 (4, 0) 旋转后 2x1
	architecture.send_command(TakeFromStashCommand.new(7, 4, 0, true))
	var item: Dictionary = backpack.item_by_uid(7)
	if item.is_empty():
		return _fail("taking from stash at a cell should place the item")
	if int(item.get("x", -1)) != 4 or int(item.get("y", -1)) != 0 or not bool(item.get("rotated", false)):
		return _fail("the taken item should land at (4,0) with rotated=true")
	if not stash.get_items().is_empty():
		return _fail("the taken item should leave the stash")
	# 越界坐标：拒绝，物品留在仓库
	GxWriteGuard.begin()
	stash.add_item({"uid": 8, "def_id": "bolt"})
	GxWriteGuard.end()
	architecture.send_command(TakeFromStashCommand.new(8, 5, 0, true))
	if stash.get_items().size() != 1:
		return _fail("an out-of-bounds take must leave the item in the stash")
	return 0


func _t_can_place_query_with_rotation() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 1, "def_id": "kings_crown", "x": 0, "y": 0})
	GxWriteGuard.end()
	# 王冠占 3 列（0–2），剩 3 列（3–5）：1x2 竖放可以，2x1 横放只能放到 x<=4
	if not bool(architecture.send_query(CanPlaceQuery.new("bolt", 5, 0, -1, false))):
		return _fail("unrotated 1x2 bolt at (5,0) should fit")
	if bool(architecture.send_query(CanPlaceQuery.new("bolt", 5, 0, -1, true))):
		return _fail("rotated 2x1 bolt at (5,0) should not fit")
	if not bool(architecture.send_query(CanPlaceQuery.new("bolt", 4, 0, -1, true))):
		return _fail("rotated 2x1 bolt at (4,0) should fit")
	return 0


func _t_drag_payload_rotation() -> int:
	# 抓在 3x4 王冠的 (0.7, 0.3) 相对位置：旋转 90° 后相对位置应变成 (1-0.3, 0.7)
	var payload := DragPayload.new("backpack", 1, "kings_crown", false, Vector2(0.7, 0.3), 48.0)
	if LootCatalog.item_size(payload.def_id, payload.rotated) != Vector2i(3, 4):
		return _fail("kings_crown should be 3x4 unrotated")
	payload.rotate_cw()
	if not payload.rotated:
		return _fail("DragPayload.rotate_cw should toggle rotated")
	if not payload.grab_frac.is_equal_approx(Vector2(0.7, 0.7)):
		return _fail("rotated grab point should be (0.7, 0.7), got %s" % str(payload.grab_frac))
	if LootCatalog.item_size(payload.def_id, payload.rotated) != Vector2i(4, 3):
		return _fail("rotated kings_crown footprint should be 4x3")
	# 抓取点对应的像素位置也必须跟着转：旧 (gx,gy) → 新 (H-gy, gx)
	var old_grab_px := Vector2(0.7, 0.3) * Vector2(3.0, 4.0) * 48.0
	var new_grab_px: Vector2 = payload.grab_frac * Vector2(4.0, 3.0) * 48.0
	if not new_grab_px.is_equal_approx(Vector2(4.0 * 48.0 - old_grab_px.y, old_grab_px.x)):
		return _fail("grab pixel should rotate with the item, got %s" % str(new_grab_px))
	payload.rotate_cw()
	if payload.rotated or not payload.grab_frac.is_equal_approx(Vector2(0.3, 0.7)):
		return _fail("two clockwise turns should give a 180-degree grab point (0.3, 0.7), got %s" % str(payload.grab_frac))
	return 0


func _t_drop_origin_is_pixel_precise() -> int:
	var view := GridGridView.new()
	view.cell_size = 48
	view.grid_width = 6
	view.grid_height = 4
	view.padding = 6.0
	view.set_state([{"uid": 1, "def_id": "bolt", "x": 1, "y": 1, "rotated": false}])
	# 在 1x2 螺栓里偏一点的像素上按下去：相对位置要精确记住，原地松手落点必须回到 (1,1)
	var local := Vector2(6.0 + 1 * 48 + 12.0, 6.0 + 1 * 48 + 30.0)
	var payload: DragPayload = view.payload_at(local)
	if payload == null:
		view.free()
		return _fail("payload_at should return a payload over the item")
	if not payload.grab_frac.is_equal_approx(Vector2(12.0 / 48.0, 30.0 / 96.0)):
		view.free()
		return _fail("grab_frac should record the exact pixel grab point, got %s" % str(payload.grab_frac))
	if view.drop_origin_at(payload, local) != Vector2i(1, 1):
		view.free()
		return _fail("dropping at the same pixel should snap back to (1,1), got %s" % str(view.drop_origin_at(payload, local)))
	if view.drop_origin_at(payload, local + Vector2(48, 48)) != Vector2i(2, 2):
		view.free()
		return _fail("moving the mouse by one cell should move the origin by one cell")
	# 拖出网格外 → 无效落点
	if view.drop_origin_at(payload, Vector2(-10, 10)) != Vector2i(-1, -1):
		view.free()
		return _fail("dropping outside the grid must return (-1,-1)")
	# 旋转后：抓取点保持在物品上的同一块（相对像素点跟着转）
	payload.rotate_cw()
	var grab_px: Vector2 = payload.grab_frac * Vector2(2.0, 1.0) * 48.0
	if not grab_px.is_equal_approx(Vector2(96.0 - 30.0, 12.0)):
		view.free()
		return _fail("rotated grab pixel should be (66,12), got %s" % str(grab_px))
	view.free()
	return 0


func _t_chest_reveal_blocks_pickup_until_loaded() -> int:
	var view := GridGridView.new()
	view.cell_size = 48
	view.grid_width = 6
	view.grid_height = 4
	view.padding = 6.0
	view.set_state([{"uid": 77, "def_id": "big_pack", "x": 0, "y": 0, "rotated": false}])
	var local := Vector2(6.0 + 48.0, 6.0 + 48.0)
	if view.payload_at(local) == null:
		view.free()
		return _fail("a searched loot item should be pickable before reveal state is applied")
	view.set_reveal_state([77], 77, "gold", 1.23)
	if view.payload_at(local) != null:
		view.free()
		return _fail("an unrevealed loot item must not create a pickup payload")
	if ItemDraw.reveal_spin_count("white") != 1 or ItemDraw.reveal_spin_count("green") != 1:
		view.free()
		return _fail("white/green loot should use one reveal spin")
	if ItemDraw.reveal_spin_count("blue") != 2 or ItemDraw.reveal_spin_count("purple") != 4:
		view.free()
		return _fail("blue/purple loot should use two/four reveal spins")
	if ItemDraw.reveal_spin_count("gold") != 4 or ItemDraw.reveal_spin_count("red") != 4:
		view.free()
		return _fail("gold/red loot should both use four reveal spins")
	view.set_reveal_state([], -1)
	if view.payload_at(local) == null:
		view.free()
		return _fail("a revealed loot item should become pickable again")
	view.free()
	return 0



func _t_stash_is_a_grid_with_footprints() -> int:
	var inventory := InventorySystem.new()
	var stash := StashModel.new()
	if stash.width != 6 or stash.height != 12:
		return _fail("stash should start as a 6x12 (72-cell) grid, got %dx%d" % [stash.width, stash.height])
	if not inventory.auto_place(stash, {"uid": 1, "def_id": "saw_disk"}):
		return _fail("stash should auto-place a 2x2 item on its 6x12 grid")
	if inventory.used_cells(stash) != 4:
		return _fail("a 2x2 item should occupy 4 cells in the stash, got %d" % inventory.used_cells(stash))
	var placed: Dictionary = stash.item_by_uid(1)
	if not placed.has("x") or not placed.has("y"):
		return _fail("stored stash items must carry grid coordinates")
	if not inventory.auto_place(stash, {"uid": 2, "def_id": "kings_crown"}):
		return _fail("stash should accept a 3x4 crown beside the 2x2 item")
	if not inventory.auto_place(stash, {"uid": 3, "def_id": "kings_crown"}):
		return _fail("a 72-cell stash should still accept a second 3x4 crown")
	if not inventory.auto_place(stash, {"uid": 4, "def_id": "bolt"}):
		return _fail("a 1x2 bolt should still fit in the remaining stash space")
	# 容量硬边界仍在：改回 6x4 时只剩 8 格，第二顶王冠放不下
	var small := StashModel.new()
	small.width = 6
	small.height = 4
	if not inventory.auto_place(small, {"uid": 11, "def_id": "saw_disk"}) \
			or not inventory.auto_place(small, {"uid": 12, "def_id": "kings_crown"}):
		return _fail("a 6x4 stash should hold a 2x2 item beside one 3x4 crown")
	if inventory.auto_place(small, {"uid": 13, "def_id": "kings_crown"}):
		return _fail("a 6x4 stash has only 8 cells left and must reject a second 3x4 crown")
	return 0


func _t_move_stash_item_command() -> int:
	var architecture := _make_architecture()
	var stash := architecture.get_model(StashModel) as StashModel
	GxWriteGuard.begin()
	stash.add_item({"uid": 1, "def_id": "bolt", "x": 0, "y": 0})
	stash.add_item({"uid": 2, "def_id": "gear", "x": 3, "y": 0})
	GxWriteGuard.end()
	# 压到齿轮 → 交换：螺栓去 (3,0)，齿轮回 (0,0)
	architecture.send_command(MoveStashItemCommand.new(1, 3, 0, false))
	var bolt: Dictionary = stash.item_by_uid(1)
	var gear: Dictionary = stash.item_by_uid(2)
	if int(bolt.get("x", -1)) != 3 or int(bolt.get("y", -1)) != 0:
		return _fail("stash swap: the dragged bolt should take the drop spot (3,0)")
	if int(gear.get("x", -1)) != 0 or int(gear.get("y", -1)) != 0:
		return _fail("stash swap: the gear should move into the bolt's old spot (0,0)")
	# 合法 + 旋转（1x2 → 2x1 放到 (4,3)）
	architecture.send_command(MoveStashItemCommand.new(1, 4, 3, true))
	bolt = stash.item_by_uid(1)
	if int(bolt.get("x", -1)) != 4 or int(bolt.get("y", -1)) != 3 or not bool(bolt.get("rotated", false)):
		return _fail("a valid rotated move inside the stash should apply")
	# 越界（旋转后 2x1 放 x=5）→ 拒绝
	architecture.send_command(MoveStashItemCommand.new(1, 5, 3, true))
	bolt = stash.item_by_uid(1)
	if int(bolt.get("x", -1)) != 4:
		return _fail("an out-of-bounds move inside the stash must be rejected")
	return 0


func _t_arrange_stash_command() -> int:
	var architecture := _make_architecture()
	var stash := architecture.get_model(StashModel) as StashModel
	GxWriteGuard.begin()
	stash.add_item({"uid": 1, "def_id": "gear", "x": 0, "y": 0})
	stash.add_item({"uid": 2, "def_id": "cryo_vial", "x": 1, "y": 0})
	stash.add_item({"uid": 3, "def_id": "big_pack", "x": 2, "y": 0})
	stash.add_item({"uid": 4, "def_id": "precision_disk", "x": 4, "y": 0})
	GxWriteGuard.end()
	var request := ARRANGE_STASH.new()
	architecture.send_command(request)
	if not request.applied:
		return _fail("arrange stash should apply a valid sorted layout")
	var gold: Dictionary = stash.item_by_uid(4)
	var gold_component: Dictionary = stash.item_by_uid(3)
	var purple: Dictionary = stash.item_by_uid(2)
	var white: Dictionary = stash.item_by_uid(1)
	if int(gold.get("y", -1)) != 0 or int(gold.get("x", -1)) != 0:
		return _fail("highest quality item should start at the first row-left cell")
	if int(gold_component.get("y", -1)) < int(gold.get("y", -1)):
		return _fail("same quality items should remain after the higher-priced weapon group")
	if int(purple.get("y", -1)) < int(gold_component.get("y", -1)):
		return _fail("purple items should be placed after gold items")
	if int(white.get("y", -1)) < int(purple.get("y", -1)):
		return _fail("white items should be placed after higher quality items")
	return 0

func _t_swap_when_space_allows() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 1, "def_id": "gear", "x": 0, "y": 0})
	backpack.add_item({"uid": 2, "def_id": "saw_disk", "x": 2, "y": 0})
	GxWriteGuard.end()
	# 把 1x1 的齿轮拖到 2x2 的链锯盘上 → 交换位置
	architecture.send_command(MoveBackpackItemCommand.new(1, 2, 0, false))
	var gear: Dictionary = backpack.item_by_uid(1)
	var saw: Dictionary = backpack.item_by_uid(2)
	if int(gear.get("x", -1)) != 2 or int(gear.get("y", -1)) != 0:
		return _fail("the dragged gear should take the saw disk's spot (2,0), got (%s,%s)" % [str(gear.get("x", -1)), str(gear.get("y", -1))])
	if int(saw.get("x", -1)) != 0 or int(saw.get("y", -1)) != 0:
		return _fail("the saw disk should move to the gear's old spot (0,0), got (%s,%s)" % [str(saw.get("x", -1)), str(saw.get("y", -1))])
	return 0


func _t_swap_refused_when_no_room() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 1, "def_id": "kings_crown", "x": 0, "y": 0})
	backpack.add_item({"uid": 2, "def_id": "bolt", "x": 3, "y": 0})
	backpack.add_item({"uid": 3, "def_id": "gear", "x": 3, "y": 2})
	GxWriteGuard.end()
	# 把螺栓拖到王冠上：螺栓能进 (0,0)，但王冠回不到 (3,0)（被 (3,2) 的齿轮挡住）→ 不能交换
	architecture.send_command(MoveBackpackItemCommand.new(2, 0, 0, false))
	var crown: Dictionary = backpack.item_by_uid(1)
	var bolt: Dictionary = backpack.item_by_uid(2)
	var gear: Dictionary = backpack.item_by_uid(3)
	if int(crown.get("x", -1)) != 0 or int(crown.get("y", -1)) != 0:
		return _fail("a refused swap must leave the crown untouched")
	if int(bolt.get("x", -1)) != 3 or int(bolt.get("y", -1)) != 0:
		return _fail("a refused swap must leave the bolt at its old spot")
	if int(gear.get("x", -1)) != 3 or int(gear.get("y", -1)) != 2:
		return _fail("a refused swap must leave the blocking gear untouched")
	# 盘面几乎满了：再拖一颗 1x1 到王冠上（(5,3) 的齿轮）→ 王冠搬不走（没有任何 3x4 空位）→ 也拒绝
	GxWriteGuard.begin()
	backpack.add_item({"uid": 4, "def_id": "gear", "x": 5, "y": 3})
	GxWriteGuard.end()
	var inventory := architecture.get_system(InventorySystem) as InventorySystem
	if not inventory.plan_drop(backpack, 4, "gear", 0, 0, false).is_empty():
		return _fail("with no 3x4 free space left, swapping the gear into the crown's spot must be refused")
	return 0


func _t_swap_big_item_with_multiple_small_items() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 1, "def_id": "kings_crown", "x": 0, "y": 0})
	backpack.add_item({"uid": 2, "def_id": "gear", "x": 3, "y": 0})
	backpack.add_item({"uid": 3, "def_id": "gear", "x": 4, "y": 0})
	backpack.add_item({"uid": 4, "def_id": "bolt", "x": 3, "y": 1})
	GxWriteGuard.end()
	# 把 3x4 的王冠拖到 (3,0)，压到齿轮、齿轮、螺栓 3 件 → 3 件小物件搬进王冠腾出的 3x4 区域
	architecture.send_command(MoveBackpackItemCommand.new(1, 3, 0, false))
	var crown: Dictionary = backpack.item_by_uid(1)
	if int(crown.get("x", -1)) != 3 or int(crown.get("y", -1)) != 0:
		return _fail("the 3x4 crown should land on the drop spot (3,0)")
	var g2: Dictionary = backpack.item_by_uid(2)
	var g3: Dictionary = backpack.item_by_uid(3)
	var bolt: Dictionary = backpack.item_by_uid(4)
	for item: Dictionary in [g2, g3, bolt]:
		var item_size: Vector2i = LootCatalog.item_size(String(item.get("def_id", "")), bool(item.get("rotated", false)))
		var ix: int = int(item.get("x", -1))
		var iy: int = int(item.get("y", -1))
		if ix < 0 or iy < 0 or ix + item_size.x > 3 or iy + item_size.y > 4:
			return _fail("displaced small items should be packed inside the vacated 3x4 region, got (%d,%d) size %s" % [ix, iy, str(item_size)])
	# 三件两两不重叠
	var displaced: Array[Dictionary] = [g2, g3, bolt]
	for i: int in range(displaced.size()):
		var a: Dictionary = displaced[i]
		var sa: Vector2i = LootCatalog.item_size(String(a.get("def_id", "")), bool(a.get("rotated", false)))
		for j: int in range(i + 1, displaced.size()):
			var b: Dictionary = displaced[j]
			var sb: Vector2i = LootCatalog.item_size(String(b.get("def_id", "")), bool(b.get("rotated", false)))
			if int(a.get("x", 0)) < int(b.get("x", 0)) + sb.x and int(b.get("x", 0)) < int(a.get("x", 0)) + sa.x and int(a.get("y", 0)) < int(b.get("y", 0)) + sb.y and int(b.get("y", 0)) < int(a.get("y", 0)) + sa.y:
				return _fail("displaced small items must not overlap each other")
	return 0


func _t_swap_rotated_and_stash_swap() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	var stash := architecture.get_model(StashModel) as StashModel
	GxWriteGuard.begin()
	backpack.add_item({"uid": 1, "def_id": "bolt", "x": 0, "y": 0})
	backpack.add_item({"uid": 2, "def_id": "gear", "x": 2, "y": 0})
	stash.add_item({"uid": 11, "def_id": "gear", "x": 0, "y": 0})
	stash.add_item({"uid": 12, "def_id": "bolt", "x": 2, "y": 0})
	GxWriteGuard.end()
	# 背包：1x2 螺栓旋转成 2x1 拖到 1x1 齿轮上 → 交换，螺栓保持旋转
	architecture.send_command(MoveBackpackItemCommand.new(1, 2, 0, true))
	var bolt: Dictionary = backpack.item_by_uid(1)
	var gear: Dictionary = backpack.item_by_uid(2)
	if int(bolt.get("x", -1)) != 2 or int(bolt.get("y", -1)) != 0 or not bool(bolt.get("rotated", false)):
		return _fail("a rotated swap should place the rotated bolt at the gear's old origin")
	if int(gear.get("x", -1)) != 0 or int(gear.get("y", -1)) != 0:
		return _fail("the gear should take the bolt's old origin (0,0)")
	# 仓库内同样能交换
	architecture.send_command(MoveStashItemCommand.new(12, 0, 0, false))
	var s_bolt: Dictionary = stash.item_by_uid(12)
	var s_gear: Dictionary = stash.item_by_uid(11)
	if int(s_bolt.get("x", -1)) != 0 or int(s_bolt.get("y", -1)) != 0:
		return _fail("stash swap: the dragged bolt should take the gear's spot (0,0)")
	if int(s_gear.get("x", -1)) != 2 or int(s_gear.get("y", -1)) != 0:
		return _fail("stash swap: the gear should move to the bolt's old spot (2,0)")
	return 0


func _t_container_loot_grid_uses_footprints() -> int:
	var architecture := _make_architecture()
	var loot_model := architecture.get_model(LootModel) as LootModel
	var inventory := architecture.get_system(InventorySystem) as InventorySystem
	architecture.send_command(RegisterContainerCommand.new(0, "green"))
	architecture.send_command(OpenContainerCommand.new(0))
	for _i: int in range(4):
		architecture.send_command(SearchTurnCommand.new())
	var grid: GridModel = loot_model.get_loot_grid(0)
	if grid == null:
		return _fail("a container should own a loot grid")
	var items: Array[Dictionary] = grid.get_items()
	if items.is_empty():
		return _fail("a searched green container should hold 1-2 items in its loot grid")
	if grid.width != 6 or grid.height != 4:
		return _fail("container loot grid should be 6x4, got %dx%d" % [grid.width, grid.height])
	for i: int in range(items.size()):
		var a: Dictionary = items[i]
		var sa: Vector2i = LootCatalog.item_size(String(a.get("def_id", "")), bool(a.get("rotated", false)))
		var ax: int = int(a.get("x", -1))
		var ay: int = int(a.get("y", -1))
		if ax < 0 or ay < 0 or ax + sa.x > grid.width or ay + sa.y > grid.height:
			return _fail("container item %d is out of the 6x4 loot grid" % i)
		for j: int in range(i + 1, items.size()):
			var b: Dictionary = items[j]
			var sb: Vector2i = LootCatalog.item_size(String(b.get("def_id", "")), bool(b.get("rotated", false)))
			var bx: int = int(b.get("x", -1))
			var by: int = int(b.get("y", -1))
			if ax < bx + sb.x and bx < ax + sa.x and ay < by + sb.y and by < ay + sa.y:
				return _fail("container loot grid items %d and %d overlap" % [i, j])
	if inventory.used_cells(grid) < items.size():
		return _fail("footprints in the loot grid should count at least 1 cell per item")
	return 0


## 造一个"已搜完但格子清空"的容器，方便测试用固定物品/坐标布置战利品格。
func _prepare_searched_container(architecture: GxArchitecture, container_id: int, tier: String) -> GridModel:
	var loot_model := architecture.get_model(LootModel) as LootModel
	architecture.send_command(RegisterContainerCommand.new(container_id, tier))
	architecture.send_command(OpenContainerCommand.new(container_id))
	var turns: int = int(LootCatalog.container_def(tier).get("turns", 0))
	for _i: int in range(turns):
		architecture.send_command(SearchTurnCommand.new())
	var grid: GridModel = loot_model.get_loot_grid(container_id)
	GxWriteGuard.begin()
	grid.clear()
	GxWriteGuard.end()
	return grid


## 直接往网格里摆一件物品（测试夹具，包写守卫）。
func _place_on(grid: GridModel, uid: int, def_id: String, x: int, y: int, rotated: bool = false) -> void:
	GxWriteGuard.begin()
	grid.add_item({"uid": uid, "def_id": def_id, "x": x, "y": y, "rotated": rotated})
	GxWriteGuard.end()


## 跨网格交换（背包 ↔ 容器）：压到容器里已有物品时互相换位（被压到的搬回背包）。
func _t_cross_grid_swap_backpack_and_container() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	var inventory := architecture.get_system(InventorySystem) as InventorySystem
	var grid: GridModel = _prepare_searched_container(architecture, 0, "white")
	_place_on(grid, 3001, "saw_disk", 1, 1)
	_place_on(backpack, 1, "gear", 0, 0)
	_place_on(backpack, 2, "bolt", 4, 0)
	# 背包 1x1 齿轮拖到容器 2x2 链锯盘上：齿轮落到 (1,1)，链锯盘搬回背包（背包有 2x2 空位）
	architecture.send_command(PutInContainerCommand.new(0, 1, 1, 1, false))
	if not backpack.item_by_uid(1).is_empty():
		return _fail("cross swap: the gear should leave the backpack")
	var gear_in_grid: Dictionary = grid.item_by_uid(1)
	if gear_in_grid.is_empty() or int(gear_in_grid.get("x", -1)) != 1 or int(gear_in_grid.get("y", -1)) != 1:
		return _fail("cross swap: the gear should land on the container item's cell (1,1), got %s" % str(gear_in_grid))
	var saw_in_bag: Dictionary = backpack.item_by_uid(3001)
	if saw_in_bag.is_empty() or int(saw_in_bag.get("x", -1)) != 0 or int(saw_in_bag.get("y", -1)) != 0:
		return _fail("cross swap: the displaced saw disk should move into the backpack (0,0), got %s" % str(saw_in_bag))
	if not grid.item_by_uid(3001).is_empty():
		return _fail("cross swap: the saw disk should leave the container grid")
	var bad: int = _grid_layout_is_valid(grid, inventory, 1)
	if bad != 0:
		return bad
	bad = _grid_layout_is_valid(backpack, inventory, 2)
	if bad != 0:
		return bad
	# 反向：容器里的齿轮拖到背包螺栓 (4,0) 上 → 齿轮落 (4,0)，1x2 螺栓搬回容器（容器空格足够）
	architecture.send_command(PickupLootCommand.new(0, 1, 4, 0, false))
	var gear_in_bag: Dictionary = backpack.item_by_uid(1)
	if gear_in_bag.is_empty() or int(gear_in_bag.get("x", -1)) != 4 or int(gear_in_bag.get("y", -1)) != 0:
		return _fail("cross swap: the picked gear should land on the backpack cell (4,0), got %s" % str(gear_in_bag))
	if not backpack.item_by_uid(2).is_empty() or grid.item_by_uid(2).is_empty():
		return _fail("cross swap: the displaced bolt should move from the backpack into the container")
	bad = _grid_layout_is_valid(grid, inventory, 1)
	if bad != 0:
		return bad
	bad = _grid_layout_is_valid(backpack, inventory, 2)
	if bad != 0:
		return bad
	return 0


## 跨网格交换被拒：源网格放不下被压到的物品时，两边都不动。
func _t_cross_grid_swap_refused_when_source_full() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	var inventory := architecture.get_system(InventorySystem) as InventorySystem
	var grid: GridModel = _prepare_searched_container(architecture, 0, "white")
	_place_on(grid, 4001, "saw_disk", 0, 0)
	# 背包塞满 24 格：王冠(3x4) + 两个链锯盘(2x2) + 螺栓(1x2) + 两个齿轮(1x1)
	_place_on(backpack, 1, "kings_crown", 0, 0)
	_place_on(backpack, 2, "saw_disk", 3, 0)
	_place_on(backpack, 3, "saw_disk", 3, 2)
	_place_on(backpack, 4, "bolt", 5, 1)
	_place_on(backpack, 5, "gear", 5, 0)
	_place_on(backpack, 6, "gear", 5, 3)
	if inventory.used_cells(backpack) != 24:
		return _fail("fixture: the backpack should be completely full, used=%d" % inventory.used_cells(backpack))
	if not inventory.plan_drop_between(backpack, grid, 4, "bolt", 0, 0, false).is_empty():
		return _fail("cross swap into a 2x2 item must be refused when the 1x2 pocket cannot hold it and the backpack is full")
	architecture.send_command(PutInContainerCommand.new(0, 4, 0, 0, false))
	var bolt: Dictionary = backpack.item_by_uid(4)
	if bolt.is_empty() or int(bolt.get("x", -1)) != 5 or int(bolt.get("y", -1)) != 1:
		return _fail("a refused cross swap must leave the bolt at (5,1), got %s" % str(bolt))
	var saw: Dictionary = grid.item_by_uid(4001)
	if saw.is_empty() or int(saw.get("x", -1)) != 0 or int(saw.get("y", -1)) != 0:
		return _fail("a refused cross swap must leave the container item untouched")
	if backpack.item_count() != 6 or grid.item_count() != 1:
		return _fail("a refused cross swap must not change either grid's item count")
	return 0


## 跨网格交换时被压到的物品在腾出的空间里原朝向放不下 → 自动旋转 90° 放进去。
func _t_cross_grid_swap_rotates_displaced_item() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	var inventory := architecture.get_system(InventorySystem) as InventorySystem
	var grid: GridModel = _prepare_searched_container(architecture, 0, "white")
	_place_on(grid, 3, "bolt", 2, 2)
	# 背包：2x1 电钻钻头在 (0,0)（腾出的口袋 2x1），右边王冠占满右侧
	_place_on(backpack, 1, "drill_bit", 0, 0)
	_place_on(backpack, 2, "kings_crown", 3, 0)
	# 钻头拖到容器里的 1x2 螺栓上：螺栓原朝向塞不进 2x1 口袋，旋转成 2x1 就能塞回去
	architecture.send_command(PutInContainerCommand.new(0, 1, 2, 2, false))
	var bit: Dictionary = grid.item_by_uid(1)
	if bit.is_empty() or int(bit.get("x", -1)) != 2 or int(bit.get("y", -1)) != 2:
		return _fail("cross swap: the drill bit should land on the bolt's cell (2,2), got %s" % str(bit))
	var bolt: Dictionary = backpack.item_by_uid(3)
	if bolt.is_empty() or int(bolt.get("x", -1)) != 0 or int(bolt.get("y", -1)) != 0 or not bool(bolt.get("rotated", false)):
		return _fail("cross swap: the displaced bolt should be rotated 2x1 into the vacated pocket (0,0), got %s" % str(bolt))
	if not backpack.item_by_uid(1).is_empty() or not grid.item_by_uid(3).is_empty():
		return _fail("cross swap: both items should have left their original grid")
	var bad: int = _grid_layout_is_valid(backpack, inventory, 2)
	if bad != 0:
		return bad
	bad = _grid_layout_is_valid(grid, inventory, 1)
	if bad != 0:
		return bad
	return 0


## 跨网格交换（容器 ↔ 仓库）：两边都按占格走，压到已有物品就互相换位。
func _t_cross_grid_swap_loot_and_stash() -> int:
	var architecture := _make_architecture()
	var stash := architecture.get_model(StashModel) as StashModel
	var inventory := architecture.get_system(InventorySystem) as InventorySystem
	var grid: GridModel = _prepare_searched_container(architecture, 0, "white")
	_place_on(grid, 5001, "gear", 0, 0)
	_place_on(grid, 5002, "bolt", 2, 0)
	_place_on(stash, 6001, "saw_disk", 0, 0)
	_place_on(stash, 6002, "gear", 5, 3)
	# 容器齿轮拖到仓库 2x2 链锯盘上：齿轮落 (0,0)，链锯盘在容器腾出的 1x1 口袋放不下 → 找容器其余空位
	architecture.send_command(StoreLootInStashCommand.new(0, 5001, 0, 0, false))
	var gear_in_stash: Dictionary = stash.item_by_uid(5001)
	if gear_in_stash.is_empty() or int(gear_in_stash.get("x", -1)) != 0 or int(gear_in_stash.get("y", -1)) != 0:
		return _fail("loot->stash swap: the gear should land on the stash cell (0,0), got %s" % str(gear_in_stash))
	var saw_in_grid: Dictionary = grid.item_by_uid(6001)
	if saw_in_grid.is_empty() or int(saw_in_grid.get("x", -1)) != 0 or int(saw_in_grid.get("y", -1)) != 0:
		return _fail("loot->stash swap: the displaced saw disk should move into the container grid (0,0), got %s" % str(saw_in_grid))
	if not grid.item_by_uid(5001).is_empty() or not stash.item_by_uid(6001).is_empty():
		return _fail("loot->stash swap: both items should have left their original grid")
	var bad: int = _grid_layout_is_valid(grid, inventory, 2)
	if bad != 0:
		return bad
	bad = _grid_layout_is_valid(stash, inventory, 2)
	if bad != 0:
		return bad
	# 反向：仓库剩下的 1x1 齿轮拖到容器里的 1x2 螺栓上 → 齿轮落 (2,0)，螺栓搬回仓库空位
	architecture.send_command(TakeFromStashToLootCommand.new(0, 6002, 2, 0, false))
	var gear2_in_grid: Dictionary = grid.item_by_uid(6002)
	if gear2_in_grid.is_empty() or int(gear2_in_grid.get("x", -1)) != 2 or int(gear2_in_grid.get("y", -1)) != 0:
		return _fail("stash->loot swap: the gear should land on the container cell (2,0), got %s" % str(gear2_in_grid))
	if not stash.item_by_uid(6002).is_empty():
		return _fail("stash->loot swap: the gear should leave the stash")
	if stash.item_by_uid(5002).is_empty() or not grid.item_by_uid(5002).is_empty():
		return _fail("stash->loot swap: the displaced bolt should move into the stash")
	bad = _grid_layout_is_valid(grid, inventory, 2)
	if bad != 0:
		return bad
	bad = _grid_layout_is_valid(stash, inventory, 2)
	if bad != 0:
		return bad
	# 未搜完的容器不接受仓库物品
	architecture.send_command(RegisterContainerCommand.new(1, "white"))
	_place_on(stash, 6003, "gear", 5, 3)
	architecture.send_command(TakeFromStashToLootCommand.new(1, 6003, 0, 0, false))
	var grid1: GridModel = (architecture.get_model(LootModel) as LootModel).get_loot_grid(1)
	if stash.item_by_uid(6003).is_empty() or not grid1.get_items().is_empty():
		return _fail("an unsearched container must not accept stash items")
	return 0


## 容器格子内部也能拖拽移动 / 交换（与背包、仓库同一套规则）。
func _t_move_loot_item_inside_container() -> int:
	var architecture := _make_architecture()
	var loot_model := architecture.get_model(LootModel) as LootModel
	var inventory := architecture.get_system(InventorySystem) as InventorySystem
	architecture.send_command(RegisterContainerCommand.new(0, "white"))
	var grid: GridModel = loot_model.get_loot_grid(0)
	_place_on(grid, 7001, "gear", 0, 0)
	_place_on(grid, 7002, "saw_disk", 2, 0)
	# 压到 2x2 链锯盘 → 交换：齿轮去 (2,0)，链锯盘回 (0,0)
	architecture.send_command(MoveLootItemCommand.new(0, 7001, 2, 0, false))
	var gear: Dictionary = grid.item_by_uid(7001)
	var saw: Dictionary = grid.item_by_uid(7002)
	if int(gear.get("x", -1)) != 2 or int(gear.get("y", -1)) != 0:
		return _fail("loot swap: the gear should take the saw disk's cell (2,0), got %s" % str(gear))
	if int(saw.get("x", -1)) != 0 or int(saw.get("y", -1)) != 0:
		return _fail("loot swap: the saw disk should move into the gear's old cell (0,0), got %s" % str(saw))
	# 空位移动 + 旋转
	architecture.send_command(MoveLootItemCommand.new(0, 7001, 4, 2, true))
	gear = grid.item_by_uid(7001)
	if int(gear.get("x", -1)) != 4 or int(gear.get("y", -1)) != 2 or not bool(gear.get("rotated", false)):
		return _fail("loot move: the gear should move to (4,2) rotated, got %s" % str(gear))
	# 越界拒绝
	architecture.send_command(MoveLootItemCommand.new(0, 7001, 6, 2, false))
	gear = grid.item_by_uid(7001)
	if int(gear.get("x", -1)) != 4:
		return _fail("an out-of-bounds loot move must be rejected")
	var bad: int = _grid_layout_is_valid(grid, inventory, 2)
	if bad != 0:
		return bad
	return 0


## 背包 ↔ 仓库 指定落点：压到已有物品时交换（不再只能放空格 / 自动找空位）。
func _t_cross_grid_store_and_take_swap() -> int:
	var architecture := _make_architecture()
	var backpack := architecture.get_model(BackpackModel) as BackpackModel
	var stash := architecture.get_model(StashModel) as StashModel
	var inventory := architecture.get_system(InventorySystem) as InventorySystem
	_place_on(backpack, 8001, "gear", 0, 0)
	_place_on(stash, 8101, "saw_disk", 2, 1)
	# 背包齿轮拖到仓库链锯盘上 → 齿轮落 (2,1)，链锯盘搬回背包
	architecture.send_command(StoreItemCommand.new(8001, 2, 1, false))
	var gear_in_stash: Dictionary = stash.item_by_uid(8001)
	if gear_in_stash.is_empty() or int(gear_in_stash.get("x", -1)) != 2 or int(gear_in_stash.get("y", -1)) != 1:
		return _fail("store swap: the gear should land on the stash cell (2,1), got %s" % str(gear_in_stash))
	var saw_in_bag: Dictionary = backpack.item_by_uid(8101)
	if saw_in_bag.is_empty() or int(saw_in_bag.get("x", -1)) != 0 or int(saw_in_bag.get("y", -1)) != 0:
		return _fail("store swap: the displaced saw disk should move into the backpack (0,0), got %s" % str(saw_in_bag))
	var bad: int = _grid_layout_is_valid(backpack, inventory, 1)
	if bad != 0:
		return bad
	bad = _grid_layout_is_valid(stash, inventory, 1)
	if bad != 0:
		return bad
	# 取回：仓库齿轮拖到背包链锯盘上 → 齿轮落 (0,0)，链锯盘搬回仓库 (0,0)
	architecture.send_command(TakeFromStashCommand.new(8001, 0, 0, false))
	var gear_in_bag: Dictionary = backpack.item_by_uid(8001)
	if gear_in_bag.is_empty() or int(gear_in_bag.get("x", -1)) != 0 or int(gear_in_bag.get("y", -1)) != 0:
		return _fail("take swap: the gear should land on the backpack cell (0,0), got %s" % str(gear_in_bag))
	var saw_in_stash: Dictionary = stash.item_by_uid(8101)
	if saw_in_stash.is_empty() or int(saw_in_stash.get("x", -1)) != 0 or int(saw_in_stash.get("y", -1)) != 0:
		return _fail("take swap: the displaced saw disk should move into the stash (0,0), got %s" % str(saw_in_stash))
	bad = _grid_layout_is_valid(backpack, inventory, 1)
	if bad != 0:
		return bad
	bad = _grid_layout_is_valid(stash, inventory, 1)
	if bad != 0:
		return bad
	return 0


func _t_view_does_not_write_models_directly() -> int:
	var main_text: String = FileAccess.get_file_as_string("res://scenes/main.gd")
	if main_text.is_empty():
		return _fail("could not read scenes/main.gd")
	var forbidden := ["set_value(", ".add_item(", ".remove_by_uid(", ".add_pending(", ".begin_search(", ".advance_search(", ".set_position("]
	for token: String in forbidden:
		if main_text.contains(token):
			return _fail("presentation must not write models directly (found '%s')" % token)
	if main_text.contains("GameArchitecture.get_instance()"):
		return _fail("presentation must not call GameArchitecture.get_instance() directly")
	return 0
