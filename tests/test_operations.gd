extends SceneTree
## 真实命令覆盖任务交付、重复结算、升级与出击属性；真实场景覆盖大厅分区。
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL: ", message)


func _run() -> void:
	_rules()
	await _navigation()
	print("OPERATIONS_TEST: all passed" if _failures == 0 else
		"OPERATIONS_TEST: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _rules() -> void:
	var a := GameArchitecture.new()
	a.initialize()
	var base := a.get_model(OperationsModel) as OperationsModel
	var stash := a.get_model(StashModel) as StashModel
	var pack := a.get_model(BackpackModel) as BackpackModel
	var battle := a.get_model(BattleModel) as BattleModel
	var loot := a.get_model(LootModel) as LootModel
	var inv := a.get_system(InventorySystem) as InventorySystem
	var room := load("res://core/data/relay.tres") as RaidRoom
	# 开局配发整套装备：四槽各穿默认件，其余 8 件备件进仓库（失败全损后要从这些备件里重新穿回）
	a.send_command(RigCommand.new())
	_check(OperationsCatalog.task("signal").department == "调度所"
		and OperationsCatalog.task("survey").department == "勘探组"
		and OperationsCatalog.task("salvage").department == "补给组",
		"发布方改名（去三角洲化）：调度所 / 勘探组 / 补给组")
	_check(OperationsCatalog.facility("storage").title == "库房"
		and OperationsCatalog.facility("training").title == "体能房"
		and OperationsCatalog.facility("power").title == "供能台",
		"设施改名（去三角洲化）：库房 / 体能房 / 供能台")
	_check(OperationsCatalog.rank_name(1) == "绿阶" and OperationsCatalog.rank_name(2) == "蓝阶"
		and OperationsCatalog.rank_name(3) == "紫阶" and OperationsCatalog.rank_name(4) == "金阶",
		"设施等级改颜色等级：绿阶 / 蓝阶 / 紫阶 / 金阶")
	_check(OperationsCatalog.rank_color(1) == LootCatalog.tier_color("green")
		and OperationsCatalog.rank_color(4) == LootCatalog.tier_color("gold")
		and OperationsCatalog.rank_name(99) == "金阶",
		"颜色等级与物品品质同色板，越界钳到金阶")
	a.send_command(OperationsCommand.new("claim", "signal"))
	_check(base.credits == 1200, "cannot claim an incomplete task")
	a.send_command(OperationsCommand.new("accept", "supply_line"))
	_check(base.status("supply_line") == "未解锁", "main quest prerequisite enforced")
	GxWriteGuard.begin()
	inv.auto_place(stash, {"uid": loot.new_uid(), "def_id": "ration"})
	GxWriteGuard.end()
	var before := stash.get_items()
	a.send_command(OperationsCommand.new("upgrade", "storage"))
	_check(stash.height == StashModel.size_for_level(2).y and stash.get_items() == before,
		"expansion keeps inventory intact")
	_check(base.credits == 600 and base.levels.storage == 2, "upgrade charges exactly once")
	a.send_command(OperationsCommand.new("upgrade", "storage"))
	_check(stash.height == StashModel.size_for_level(2).y and base.credits == 600,
		"insufficient funds do not upgrade")
	a.send_command(OperationsCommand.new("upgrade", "power"))
	_check(base.credits == 100 and base.energy_bonus() == 1, "power upgrade")
	a.send_command(OperationsCommand.new("accept", "salvage"))
	a.send_command(SetupBattleCommand.new("raid", room))
	_check(battle.energy == FieldKit.ENERGY[battle.kit.y] + 1, "facility applies to deployment")
	a.send_command(OperationsCommand.new("accept", "survey"))
	_check(base.status("survey") == "可接取", "cannot accept tasks during a raid")
	GxWriteGuard.begin()
	for i: int in range(3):
		inv.auto_place(pack, {"uid": loot.new_uid(), "def_id": "ration"})
	battle.set_player_pos(room.exit_cell)
	battle.exit_progress = battle.exit_required
	GxWriteGuard.end()
	a.send_command(FinishRaidCommand.new())
	_check(base.status("signal") == "可领取" and base.status("salvage") == "可领取",
		"successful extraction advances accepted objectives")
	_check(base.status("survey") == "可接取", "unaccepted objectives do not advance")
	_check(base.credits == 250 and base.extractions == 1, "extraction salary")
	a.send_command(FinishRaidCommand.new())
	_check(base.credits == 250 and base.extractions == 1, "duplicate settlement is ignored")
	a.send_command(OperationsCommand.new("claim", "signal"))
	a.send_command(OperationsCommand.new("claim", "signal"))
	_check(base.credits == 850 and base.status("supply_line") == "可接取",
		"reward only once and next chapter unlocks")
	a.send_command(OperationsCommand.new("upgrade", "training"))
	a.send_command(SetupBattleCommand.new("raid", room))
	_check(battle.player_max_hp == FieldKit.HP[battle.kit.y] + 10, "training grants health")
	a.send_command(FinishRaidCommand.new(true))
	_check(base.extractions == 1 and base.credits == 50, "abandon gives no salary or progress")
	# 失败全损后装备槽被清空：重新从仓库备件里穿回装备，才能继续验证出击加成
	_rearm(a)
	a.send_command(SetupBattleCommand.new("raid", room))
	_check(battle.player_max_hp == FieldKit.HP[battle.kit.y] + 10,
		"repeated deployment does not stack bonuses")
	a.send_command(FinishRaidCommand.new(true))
	GxWriteGuard.begin()
	base.credits = 100000
	GxWriteGuard.end()
	for i: int in range(8):
		a.send_command(OperationsCommand.new("upgrade", "storage"))
	_check(base.levels.storage == 4 and stash.height == 18, "warehouse caps at 108 cells")
	var cap_credits := base.credits
	a.send_command(OperationsCommand.new("upgrade", "storage"))
	a.send_command(OperationsCommand.new("upgrade", "unknown"))
	_check(base.credits == cap_credits, "invalid and capped upgrades do not charge")
	a.deinitialize()


## 失败结算清空四个装备槽后，把仓库里的同槽备件重新穿上（每槽穿第一件可用备件）。
func _rearm(a: GameArchitecture) -> void:
	var rig := a.get_model(RigModel) as RigModel
	var stash := a.get_model(StashModel) as StashModel
	for item: Dictionary in stash.get_items():
		var gear := FieldKit.lookup(String(item.get("def_id", "")))
		if gear.x < 0 or gear.x >= RigModel.PORTS.size():
			continue
		if not rig.sockets[gear.x].get_items().is_empty():
			continue
		a.send_command(RigCommand.new("stash", String(RigModel.PORTS[gear.x]), int(item.get("uid", -1))))


func _click_control(main: Node, id: String) -> void:
	var button := main.get_node("%" + id) as Control
	var pos: Vector2 = button.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	root.push_input(down, true)
	await process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	up.global_position = pos
	root.push_input(up, true)
	await process_frame
	await process_frame


func _navigation() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await process_frame
	await process_frame
	var main := current_scene
	_check(main.get_node("%HubPage").visible, "default page is home")
	_check(not main.get_node("%BackpackGrid").is_visible_in_tree(), "home hides inventory")
	_check(not main.get_node("%BattleButton").is_visible_in_tree(), "deployment stays folded until map opens")
	var shop := main.get_node("%HubPage") as PawnshopView
	_check(shop != null and shop.hotspots.has("map"), "home exposes deployment through the wall map")
	_check(shop != null and shop.find_children("*Operator*", "Sprite2D", true, false).is_empty(), "shop has no operator figure")
	shop.hotspots.map.pressed.emit()
	_check(main.get_node("%BattleButton").is_visible_in_tree(), "wall map opens real deployment controls")
	main.get_node("%CloseDeployment").pressed.emit()
	_check(not main.get_node("%Header").visible, "shop uses environmental entrances instead of the navigation bar")
	main.get_node("%StashTab").pressed.emit()
	_check(main.get_node("%BackpackGrid").is_visible_in_tree(), "warehouse opens real inventory")
	_check(not main.get_node("%BattleButton").is_visible_in_tree(), "warehouse has separate focus")
	main.get_node("%TasksTab").pressed.emit()
	_check(main.get_node("%TasksPage").visible, "department page")
	main.get_node("%BaseTab").pressed.emit()
	_check(main.get_node("%FacilitiesPage").visible, "facility page")
	# 真实鼠标点击回归（v1.0）：在委托板 / 驻地工坊页（全屏 _body 曾以 STOP 挡住顶栏）也能点页签切换
	await _click_control(main, "StashTab")
	_check(main.get_node("%WarehousePage").visible, "real click switches from base page to warehouse")
	await _click_control(main, "BaseTab")
	_check(main.get_node("%FacilitiesPage").visible, "real click opens base page from warehouse")
	await _click_control(main, "TasksTab")
	_check(main.get_node("%TasksPage").visible, "real click opens tasks page from base page")
	await _click_control(main, "HomeTab")
	_check(main.get_node("%HubPage").visible, "real click returns home from tasks page")
	var base := GameArchitecture.get_instance().get_model(OperationsModel) as OperationsModel
	var ui := root.get_node("UIManager")
	main.get_node("%FacilitiesPage").action_requested.emit("upgrade", "storage")
	_check(ui.stack_size() == 1, "upgrade opens a cost confirmation")
	ui.get_top().get_node("%Cancel").pressed.emit()
	_check(base.credits == 1200, "cancel upgrade preserves funds")
	main.get_node("%FacilitiesPage").action_requested.emit("upgrade", "storage")
	ui.get_top().get_node("%Accept").pressed.emit()
	_check(base.credits == 600 and main.get_node("%StashGrid").grid_height == StashModel.size_for_level(2).y,
		"confirmed upgrade refreshes the real grid")
	main.get_node("%StashTab").pressed.emit()
	await process_frame
	var grid := main.get_node("%StashGrid") as Control
	var clip := main.get_node("%StashScroll") as Control
	var drag: GridDragController = main.get("_drag")
	_check(drag._contains_visible_point(grid, grid.global_position + Vector2(24, 24)),
		"visible warehouse cells accept drops")
	# 模拟最高等级仓库：视图延伸到按钮下方时仍须尊重滚动窗口裁切。
	grid.size.y = 600
	var hidden_point := Vector2(grid.global_position.x + 24, clip.get_global_rect().end.y + 8)
	_check(not drag._contains_visible_point(grid, hidden_point), "clipped cells reject drops")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	_check(main.get_node("%HubPage").visible, "Escape returns to home before opening menu")
	main.get_node("%MenuButton").pressed.emit()
	main.get_node("%StashTab").pressed.emit()
	_check(main.get_node("%HubPage").visible and ui.stack_size() == 1,
		"modal blocks background navigation")
	ui.clear()
	main.queue_free()
	await process_frame
	await process_frame
