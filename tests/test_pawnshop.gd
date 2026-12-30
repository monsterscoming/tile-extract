extends SceneTree

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL: " + message)


func _frames(count := 3) -> void:
	for i: int in range(count):
		await process_frame


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)
	await _frames()
	event.pressed = false
	root.push_input(event, true)


func _click(button: Control) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_rect().get_center()
	event.global_position = event.position
	event.pressed = true
	root.push_input(event, true)
	await _frames(1)
	event.pressed = false
	root.push_input(event, true)
	await _frames()


func _rules() -> void:
	var arch := GameArchitecture.new()
	arch.initialize()
	var stock := arch.get_model(StashModel) as StashModel
	var bag := arch.get_model(BackpackModel) as BackpackModel
	var ops := arch.get_model(OperationsModel) as OperationsModel
	var counter := arch.get_model(CounterModel) as CounterModel
	var battle := arch.get_model(BattleModel) as BattleModel
	var phone := arch.get_model(PhoneModel) as PhoneModel
	var offer := counter.current(ops.extractions)
	var credits := ops.credits
	var turn := battle.turn
	GxWriteGuard.begin()
	stock.clear()
	bag.clear()
	bag.add_item({"uid": 901, "def_id": offer.item, "x": 0, "y": 0})
	GxWriteGuard.end()
	var missing := ServeCustomerCommand.new(offer.token)
	arch.send_command(missing)
	_check(not missing.applied and ops.credits == credits and bag.item_count() == 1,
		"no stock: do not sell backpack or mint credits")
	GxWriteGuard.begin()
	stock.add_item({"uid": 902, "def_id": offer.item, "x": 0, "y": 0})
	GxWriteGuard.end()
	arch.send_command(OpenPhoneDirectoryCommand.new("hub"))
	var busy := ServeCustomerCommand.new(offer.token)
	arch.send_command(busy)
	_check(not busy.applied and stock.item_count() == 1, "phone modal blocks counter sale")
	arch.send_command(ClosePhoneCommand.new())
	arch.send_command(CounterTradeCommand.new("sync"))
	arch.send_command(CounterTradeCommand.new("move", "stash", "counter", 902, Vector2i.ZERO))
	var sale := ServeCustomerCommand.new(offer.token)
	arch.send_command(sale)
	_check(sale.applied and stock.item_count() == 0 and ops.credits == credits + int(offer.price),
		"sale consumes exactly one actual item and pays catalog amount")
	_check(battle.turn == turn and phone.state == PhoneModel.STATE_IDLE,
		"counter sale neither advances combat nor opens a phone trade")
	var duplicate := ServeCustomerCommand.new(offer.token)
	arch.send_command(duplicate)
	_check(not duplicate.applied and ops.credits == credits + int(offer.price),
		"stale visitor ticket cannot pay twice")
	for i: int in range(2):
		var visitor := counter.current(ops.extractions)
		arch.send_command(ServeCustomerCommand.new(visitor.token, false))
	_check(counter.current(ops.extractions).is_empty(), "finite visitors per extraction")
	GxWriteGuard.begin()
	ops.extractions += 1
	GxWriteGuard.end()
	_check(not counter.current(ops.extractions).is_empty(), "safe extraction refreshes visitors")
	arch.deinitialize()


func _presentation() -> void:
	var view := PawnshopView.new()
	view.size = Vector2(1280, 720)
	root.add_child(view)
	view.set_ledger(1200, "", false)
	view.set_phone("", false, false)
	view.set_customer({})
	_check(not view.get_node("PhoneStatus").visible, "idle phone has no filler text")
	_check(not view.get_node("TrackedTask").visible, "empty ledger has no filler text")
	_check(view.customer_portrait().is_empty(), "empty counter has no visitor portrait")
	_check(not view.has_node("CustomerTicket"), "order card is replaced by dialogue")
	root.gui_release_focus()
	for spot: ShopHotspot in view.hotspots.values():
		_check(spot.tooltip_text.is_empty(), "hotspots have no tutorial tooltip")
		_check(not spot.caption_is_visible(), "idle objects have no permanent labels")
	var phone_spot := view.hotspots.phone as ShopHotspot
	view.set_phone("来电 · 小芳", true, false)
	_check(view.get_node("PhoneStatus").visible and phone_spot.attention,
		"real incoming call remains visible")
	_check(not phone_spot.caption_is_visible(), "attention alone does not show action label")
	phone_spot.grab_focus()
	_check(phone_spot.caption_is_visible(), "keyboard focus reveals contextual action")
	root.gui_release_focus()
	_check(not phone_spot.caption_is_visible(), "blur removes contextual action")
	view.set_phone("", false, false)
	_check(not view.get_node("PhoneStatus").visible, "clearing call restores quiet counter")
	view.set_ledger(1200, "委托 · 1/3", true)
	_check(view.get_node("TrackedTask").visible, "tracked task remains visible")
	var items: Array[Dictionary] = []
	for i: int in range(40):
		items.append({"uid": 2000 + i, "def_id": "cloth", "x": 0, "y": i})
	view.set_inventory(items)
	for child: Node in view.get_children():
		if child is Label:
			_check(not child.text.contains("柜下货格") and not child.text.contains("展示"),
				"overflow inventory does not restore explanatory header")
	_check(items.size() == 40 and int(items[39].y) == 39,
		"preview packing does not change source inventory")
	view.set_inventory([])
	_check(view.has_node("ShelfScroll/ShelfGrid") and not view.has_node("StashScroll")
		and not view.has_node("BackpackScroll") and not view.has_node("VaultScroll"),
		"lobby counter shows only the independent shelf")
	var shelf_scroll := view.get_node("ShelfScroll") as Control
	_check(shelf_scroll.position.x >= 396.0 and shelf_scroll.position.x + shelf_scroll.size.x <= 940.0
		and shelf_scroll.position.y >= 508.0 and shelf_scroll.position.y + shelf_scroll.size.y <= 670.0,
		"shelf grid sits inside the wooden tray instead of leaning on the frame")
	_check((view.get_node("ShelfScroll/ShelfGrid") as GridGridView).item_at_cell(Vector2i.ZERO).is_empty(),
		"empty inventory clears preview")
	view.free()


func _cell_click(shop: PawnshopView, source: String, cell := Vector2i.ZERO) -> void:
	var grid: GridGridView
	for view: GridGridView in shop.container_views:
		if view.source == source:
			grid = view
	_check(grid != null, "container exists: " + source)
	if grid == null:
		return
	var point := grid.get_global_transform() * (
		Vector2(cell) * grid.cell_size + Vector2.ONE * (grid.padding + grid.cell_size * 0.5))
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.global_position = point
	event.pressed = true
	root.push_input(event, true)
	await _frames(2)
	event.pressed = false
	root.push_input(event, true)
	await _frames(2)


func _stage_customer_goods(home: Node, shop: PawnshopView) -> void:
	await _cell_click(shop, "shelf")
	var drag: GridDragController = home.get("_drag")
	_check(drag.is_dragging(), "single click picks up actual shelf item")
	await _cell_click(shop, "counter")
	_check(not drag.is_dragging(), "second click places onto counter during dialogue")


func _drag_flow(home: Node, shop: PawnshopView, stock: ShelfModel, uid: int) -> void:
	var drag: GridDragController = home.get("_drag")
	var counter: CounterModel = home.get("_counter")
	await _cell_click(shop, "shelf")
	_check(drag.is_dragging(), "shelf is pickable without opening warehouse page")
	await _key(KEY_B)
	_check(home.get_node("%HubPage").visible, "holding item blocks unrelated page shortcuts")
	await _cell_click(shop, "counter", Vector2i(14, 0))
	_check(drag.is_dragging() and stock.item_count() == 1,
		"invalid click placement keeps item held and inventory intact")
	await _key(KEY_ESCAPE)
	_check(not drag.is_dragging() and stock.item_count() == 1, "Escape cancels pickup only")
	var from: GridGridView = shop.get_node("ShelfScroll/ShelfGrid")
	var to: GridGridView = shop.get_node("TradeGrid")
	var start := from.get_global_transform() * (
		Vector2.ONE * (from.padding + from.cell_size * 0.5))
	var finish := to.get_global_transform() * (Vector2(2, 0) * to.cell_size
		+ Vector2.ONE * (to.padding + to.cell_size * 0.5))
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.position = start
	button.global_position = start
	button.pressed = true
	root.push_input(button, true)
	await _frames(2)
	var motion := InputEventMouseMotion.new()
	motion.position = finish
	motion.global_position = finish
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	await _frames(2)
	button.position = finish
	button.global_position = finish
	button.pressed = false
	root.push_input(button, true)
	await _frames(3)
	_check(not drag.is_dragging() and counter.grid("counter").item_count() == 1,
		"press-move-release drag still places real draft goods")
	_check(stock.item_count() == 1, "dragging to tray does not prematurely sell")
	await _cell_click(shop, "counter", Vector2i(2, 0))
	await _key(KEY_R)
	await _cell_click(shop, "shelf", Vector2i(1, 0))
	_check(not drag.is_dragging() and int(stock.item_by_uid(uid).get("x", -1)) == 1,
		"click-to-place supports returning goods to another real slot")
	_check(bool(stock.item_by_uid(uid).get("rotated", false)), "R rotation is retained")
	await _cell_click(shop, "shelf", Vector2i(1, 0))
	await _cell_click(shop, "shelf")
	_check(counter.grid("counter").item_count() == 0, "returned goods clear trade staging")
	# 货架底部的真实格子也可通过滚动拿取，不再只渲染前几个物品。
	GxWriteGuard.begin()
	stock.add_item({"uid": 5002, "def_id": "cloth", "x": 0, "y": 4})
	GxWriteGuard.end()
	await _frames(3)
	var scroll := shop.get_node("ShelfScroll") as ScrollContainer
	scroll.scroll_vertical = 10000
	await _frames(3)
	await _cell_click(shop, "shelf", Vector2i(0, 4))
	_check(drag.is_dragging() and drag.current_payload().uid == 5002,
		"scrolled lower shelf row remains clickable")
	await _cell_click(shop, "counter")
	_check(not counter.grid("counter").item_by_uid(5002).is_empty(),
		"scrolled shelf goods can be placed on tray")
	await _key(KEY_V)
	await _key(KEY_ESCAPE)
	_check(int(stock.item_by_uid(5002).get("y", -1)) == 4,
		"cancelling staged lower-row goods restores their real original coordinates")
	GxWriteGuard.begin()
	stock.remove_by_uid(5002)
	GxWriteGuard.end()
	scroll.scroll_vertical = 0
	await _frames(3)


func _customer_flow(home: Node, shop: PawnshopView) -> void:
	var arch := GameArchitecture.get_instance()
	var stock := arch.get_model(ShelfModel) as ShelfModel
	var ops := arch.get_model(OperationsModel) as OperationsModel
	var counter := arch.get_model(CounterModel) as CounterModel
	var battle := arch.get_model(BattleModel) as BattleModel
	var phone := arch.get_model(PhoneModel) as PhoneModel
	var battle_dialogue := arch.get_model(DialogueModel) as DialogueModel
	var offer := counter.current(ops.extractions)
	var credits := ops.credits
	var turn := battle.turn
	GxWriteGuard.begin()
	stock.clear()
	stock.add_item({"uid": 5001, "def_id": offer.item, "x": 0, "y": 0})
	GxWriteGuard.end()
	await _drag_flow(home, shop, stock, 5001)
	await _click(shop.hotspots.customer)
	await create_timer(0.25).timeout
	var layer := shop.customer_dialogue
	_check(shop.customer_is_open() and layer.visible, "visitor opens actual DialogueLayer")
	_check(not layer.hint_label.visible, "counter dialogue has no tutorial footer")
	_check(layer.speaker_label.text == String(offer.name), "dialogue identifies current visitor")
	_check(shop.customer_portrait() == String(offer.portrait), "visitor has matching portrait")
	_check(layer.option_ids() == ["pass", "wait"], "stock alone does not authorize sale")
	await _stage_customer_goods(home, shop)
	_check(stock.item_count() == 1 and ops.credits == credits,
		"staging goods neither removes real stock nor pays money")
	_check(layer.option_ids() == ["sell", "pass", "wait"], "staged goods unlock confirmation")
	await _key(KEY_M)
	await _key(KEY_C)
	await _key(KEY_B)
	await _key(KEY_U)
	await _key(KEY_TAB)
	_check(not home.get_node("%Deployment").visible and home.get_node("%HubPage").visible,
		"conversation blocks other lobby shortcuts")
	_check(phone.state == PhoneModel.STATE_IDLE, "conversation blocks phone shortcut")
	await _click(home.get_node("%MenuButton"))
	_check(root.get_node("UIManager").stack_size() == 0,
		"dialogue overlay blocks mouse clicks through to menu")
	await _key(KEY_SPACE)
	_check(not layer.is_typing() and ops.credits == credits,
		"Space completes text without buying or selling")
	# 暂缓不消耗票；再次进入还是同一位。
	await _key(KEY_3)
	_check(not shop.customer_is_open() and counter.current(ops.extractions).token == offer.token,
		"wait choice preserves visitor ticket")
	_check(stock.item_count() == 1 and counter.grid("counter").item_count() == 0,
		"cancelling the conversation restores original ownership and shelf position")
	await create_timer(0.2).timeout
	await _click(shop.hotspots.customer)
	await create_timer(0.25).timeout
	await _stage_customer_goods(home, shop)
	await _key(KEY_SPACE)
	await _click(layer.options_box.get_child(0))
	_check(stock.item_count() == 0 and ops.credits == credits + int(offer.price),
		"real mouse dialogue sale consumes one item and pays once")
	_check(shop.customer_is_open() and layer.option_ids() == ["bye"],
		"sale ends with farewell instead of replacing speaker immediately")
	_check(layer.speaker_label.text == String(offer.name)
		and shop.customer_portrait() == String(offer.portrait),
		"old portrait and speaker survive synchronous inventory refresh")
	shop.call("_customer_choice", "sell")
	_check(ops.credits == credits + int(offer.price), "duplicate sale input cannot pay twice")
	await _key(KEY_SPACE)
	await _key(KEY_F)
	_check(not shop.customer_is_open(), "farewell closes dialogue")
	var next := counter.current(ops.extractions)
	_check(shop.customer_portrait() == String(next.portrait), "next visitor enters after farewell")
	await create_timer(0.2).timeout
	await _key(KEY_V)
	await create_timer(0.25).timeout
	_check(layer.option_ids() == ["pass", "wait"], "no inventory means no sale option")
	await _key(KEY_SPACE)
	await _key(KEY_1)
	_check(layer.option_ids() == ["bye"] and ops.credits == credits + int(offer.price),
		"out-of-stock departure advances queue without payment")
	await _key(KEY_ESCAPE)
	_check(not shop.customer_is_open(), "Escape also closes farewell")
	_check(battle.turn == turn and not battle_dialogue.active,
		"counter uses dialogue view without activating battle dialogue or advancing turns")
	await create_timer(0.2).timeout
	var last_portrait := shop.customer_portrait()
	await _key(KEY_V)
	await create_timer(0.25).timeout
	await _key(KEY_SPACE)
	await _key(KEY_1)
	_check(shop.customer_portrait() == last_portrait and not last_portrait.is_empty(),
		"last visitor remains during farewell")
	await _key(KEY_ESCAPE)
	_check(counter.current(ops.extractions).is_empty() and shop.customer_portrait().is_empty(),
		"last farewell leaves the window empty")
	_check((shop.hotspots.customer as Button).disabled, "empty window is not actionable")


func _run() -> void:
	_rules()
	_presentation()
	change_scene_to_file("res://scenes/start.tscn")
	await _frames(5)
	_check(current_scene.get_node("%StartButton").has_focus(), "title has keyboard focus")
	await _click(current_scene.get_node("%StartButton"))
	await _frames(5)
	var home := current_scene
	home.set("_hub_phone_fired", true)
	var shop := home.get_node("%HubPage") as PawnshopView
	_check(shop != null and shop.hotspots.size() == 7, "shop has all seven scene entrances")
	_check(not home.get_node("%Header").visible, "home contains no top-level tab bar")
	_check(not home.get_node("%LogLabel").visible, "lobby has no permanent tutorial footer")
	_check(root.gui_get_focus_owner() == null, "entering lobby does not auto-highlight map")
	await _key(KEY_TAB)
	_check(root.gui_get_focus_owner() is ShopHotspot, "Tab still discovers interactive objects")
	await _click(shop.hotspots.stash)
	_check(home.get_node("%HubPage").visible and home.get_node("%CabinetDrawer").visible,
		"real click on cabinet slides out the stash drawer")
	_check(not home.get_node("%WarehousePage").visible, "cabinet does not open the full warehouse page")
	_check(not home.get_node("%BackpackGrid").is_visible_in_tree()
		and not home.get_node("%Operator").is_visible_in_tree(),
		"cabinet drawer shows stash without backpack or character")
	_check(home.get_node("%CabinetStashGrid").is_visible_in_tree(), "cabinet drawer shows the stash grid")
	await _key(KEY_ESCAPE)
	await create_timer(0.25).timeout
	_check(not home.get_node("%CabinetDrawer").visible, "Escape closes the cabinet drawer")
	await _click(shop.hotspots.map)
	_check(home.get_node("%Deployment").visible, "map still opens action preparation")
	await _click(home.get_node("%OpenStash"))
	_check(home.get_node("%WarehousePage").visible, "action preparation opens the full warehouse")
	_check(home.get_node("%BackpackGrid").is_visible_in_tree()
		and home.get_node("%Operator").is_visible_in_tree()
		and home.get_node_or_null("%ShelfGrid") == null,
		"full warehouse keeps backpack and character without a shelf panel")
	await _key(KEY_ESCAPE)
	await _click(shop.hotspots.ledger)
	_check(home.get_node("%TasksPage").visible, "real click on ledger opens tasks")
	await _key(KEY_ESCAPE)
	await _key(KEY_U)
	_check(home.get_node("%FacilitiesPage").visible, "workshop shortcut opens upgrades")
	await _key(KEY_ESCAPE)
	await _click(shop.hotspots.map)
	_check(home.get_node("%Deployment").visible, "real click opens folded map")
	for i: int in range(6):
		await _key(KEY_TAB)
		var focus := root.gui_get_focus_owner()
		_check(focus != null and home.get_node("%Deployment").is_ancestor_of(focus),
			"Tab focus stays on the unfolded map")
	await _key(KEY_C)
	var phone := GameArchitecture.get_instance().get_model(PhoneModel) as PhoneModel
	_check(phone.state == PhoneModel.STATE_IDLE, "deployment owns input, C cannot steal focus")
	await _key(KEY_ESCAPE)
	_check(not home.get_node("%Deployment").visible and shop.hotspots.map.has_focus(),
		"folding map restores focus")
	await _click(shop.hotspots.customer)
	_check(shop.customer_is_open(), "counter opens visitor ticket")
	await _key(KEY_ESCAPE)
	_check(not shop.customer_is_open(), "Escape closes customer before pause")
	await _click(shop.hotspots.photo)
	var ui := root.get_node("UIManager")
	_check(ui.stack_size() == 1, "photo can be inspected")
	await _key(KEY_M)
	_check(not home.get_node("%Deployment").visible, "photo modal blocks map shortcut")
	await _key(KEY_ESCAPE)
	_check(ui.stack_size() == 0, "Escape puts the photo back without opening pause")
	await _frames()
	await _click(shop.hotspots.phone)
	_check(phone.state == PhoneModel.STATE_DIRECTORY, "physical phone opens existing directory")
	await _key(KEY_ESCAPE)
	await _frames(20)
	# 真实时间动画不能用 headless 的帧数估算；等电话退场后再点柜台。
	await create_timer(0.4).timeout
	await _customer_flow(home, shop)
	# 成功 / 错误通知仍显示，但结束后不恢复教学条。
	home.call("_toast", "柜台结款完成")
	_check(home.get_node("%LogLabel").visible, "actual operation feedback remains visible")
	await create_timer(2.1).timeout
	_check(not home.get_node("%LogLabel").visible, "toast expiry restores quiet lobby")
	_check(GxWriteGuard.violation_count() == 0, "UI and sales obey model write guard")
	home.queue_free()
	current_scene = null
	await _frames()
	print("PAWNSHOP_TEST: all passed" if _failures == 0 else "PAWNSHOP_TEST: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
