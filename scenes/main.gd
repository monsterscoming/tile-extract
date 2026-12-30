extends GxControllerNode
## 据点四页共用导航；现有库存拖拽保留在仓库页。
const DECISION := preload("res://scenes/ui/decision_panel.tscn")
const PAUSE := preload("res://scenes/ui/pause_panel.tscn")
const PHONE_LAYER := preload("res://scenes/ui/phone_layer.tscn")
const ENDING_LAYER := preload("res://scenes/ui/ending_overlay.tscn")
const ARRANGE_STASH := preload("res://core/commands/arrange_stash_command.gd")
## 将新的 RaidRoom 文件拖入此数组即可加入选图列表。
@export var maps: Array[RaidRoom] = []
@onready var _pack_view: GridGridView = %BackpackGrid
@onready var _stash_view: GridGridView = %StashGrid
@onready var _vault_view: GridGridView = %VaultGrid
@onready var _cabinet_stash_view: GridGridView = %CabinetStashGrid
@onready var _equip_views: Array[GridGridView] = [%WeaponSocket, %ArmorSocket, %CoreSocket, %PackSocket]
@onready var _readiness_grid: GridGridView = %ReadinessGrid
var _rig: RigModel
var _built_in: Array[RaidRoom] = []
var _map_ok := false
var _settings: SettingsModel
var _backpack: BackpackModel
var _stash: StashModel
var _vault: VaultModel
var _shelf: ShelfModel
var _inventory: InventorySystem
var _battle: BattleModel
var _drag := GridDragController.new()
var _kit: Array[Dictionary] = []
var _slots := Vector3i(0, 1, 0)
var _room: RaidRoom
var _operations: OperationsModel
var _counter: CounterModel
var _counter_system: CounterSystem
var _counter_refreshing := false
@onready var _shop: PawnshopView = %HubPage
## 电话系统（2077 风格左侧通话层）：大厅来电文字展开 + 通讯录回拨 / 承诺交付。
var _phone: PhoneModel
var _phone_system: PhoneSystem
var _phone_layer: PhoneLayer
var _phone_notice := ""
var _hub_phone_delay := 2.4
var _hub_phone_fired := false
var _phone_pump_cd := 0.0
## 开放式结局过场层（监听架构事件 OpenEndingRequestedEvent，结束后回大厅生活继续）
var _ending_layer: EndingOverlay = null
var _page := 0
var _pages: Array[Control] = []
var _tabs: Array[Button] = []
## 底部日志：静态页面提示与操作结果（toast）分离；toast 2 秒后回落到当前页提示。
var _log_hint := ""
var _toast_seq := 0
const CABINET_DOCK_X := 914.0
const CABINET_HIDDEN_X := 1288.0
var _cabinet_tween: Tween


func _on_controller_ready() -> void:
	UICursor.apply_hand_cursor(self)
	_backpack = get_model(BackpackModel) as BackpackModel
	_stash = get_model(StashModel) as StashModel
	_vault = get_model(VaultModel) as VaultModel
	_shelf = get_model(ShelfModel) as ShelfModel
	_inventory = get_system(InventorySystem) as InventorySystem
	_battle = get_model(BattleModel) as BattleModel
	_rig = get_model(RigModel) as RigModel
	_settings = get_model(SettingsModel) as SettingsModel
	_operations = get_model(OperationsModel) as OperationsModel
	_counter = get_model(CounterModel) as CounterModel
	_counter_system = get_system(CounterSystem) as CounterSystem
	_shop.destination_chosen.connect(_shop_destination)
	_shop.customer_served.connect(_serve_customer)
	_shop.customer_closed.connect(_on_customer_closed)
	%CloseDeployment.pressed.connect(_close_deployment)
	%CloseCabinet.pressed.connect(_close_cabinet)
	%CabinetStoreAllButton.pressed.connect(_store_all)
	%CabinetArrangeButton.pressed.connect(_arrange_stash)
	_pages.assign([%HubPage, %WarehousePage, %TasksPage, %FacilitiesPage])
	_tabs.assign([%HomeTab, %StashTab, %TasksTab, %BaseTab])
	for i: int in range(_tabs.size()):
		_tabs[i].toggle_mode = true
		_tabs[i].pressed.connect(_show_page.bind(i))
	%OpenStash.pressed.connect(_show_page.bind(1))
	%TasksPage.action_requested.connect(_operation_requested)
	%FacilitiesPage.action_requested.connect(_operation_requested)
	send_command(RigCommand.new())
	_slots = _rig.current()
	var views: Array[GridGridView] = [_pack_view, _stash_view, _vault_view]
	views.append_array(_equip_views)
	var drag_views: Array[GridGridView] = views.duplicate()
	drag_views.append(_cabinet_stash_view)
	drag_views.append_array(_shop.container_views)
	_drag.click_to_pick = true
	_drag.setup(%Root, drag_views, _drop)
	for view: GridGridView in _shop.container_views:
		view.item_pressed.connect(_drag.on_item_pressed.bind(view))
		view.item_double_clicked.connect(_quick_transfer.bind(view))
		view.can_drop_same = _counter_same.bind(view.source)
		view.can_drop_cross = _counter_between.bind(view.source)
	_cabinet_stash_view.item_pressed.connect(_drag.on_item_pressed.bind(_cabinet_stash_view))
	_cabinet_stash_view.item_double_clicked.connect(_quick_transfer.bind(_cabinet_stash_view))
	_cabinet_stash_view.can_drop_same = _cabinet_same
	_cabinet_stash_view.can_drop_cross = _cabinet_between
	_readiness_grid.accept_drop = false
	_readiness_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for view: GridGridView in views:
		view.item_pressed.connect(_drag.on_item_pressed.bind(view))
		view.item_double_clicked.connect(_quick_transfer.bind(view))
		view.can_drop_same = _same.bind(_grid(view.source))
		view.can_drop_cross = _between.bind(view.source)
		if view == _vault_view:
			# 保险箱只与背包 / 仓库互通；不能直接放装备
			view.accept_sources = PackedStringArray(["backpack", "stash"])
		elif view in _equip_views:
			view.accept_sources = PackedStringArray(["backpack", "stash", "weapon", "armor", "core", "pack"])
		else:
			view.accept_sources = PackedStringArray(["backpack", "stash", "weapon", "armor", "core", "pack", "vault"])
	%EditorButton.pressed.connect(_editor)
	%QuestEditor.pressed.connect(_quest_editor)
	%MenuButton.pressed.connect(_pause)
	%StoreAllButton.pressed.connect(_store_all)
	%ArrangeStashButton.pressed.connect(_arrange_stash)
	%BattleButton.pressed.connect(_confirm)
	%MapPick.item_selected.connect(_select_map)
	_built_in.assign(maps)
	_reload_maps()
	bind(_backpack.revision, _refresh)
	bind(_stash.revision, _refresh)
	bind(_vault.revision, _refresh)
	bind(_shelf.revision, _refresh)
	bind(_rig.revision, _refresh)
	bind(_operations.revision, _refresh_operations)
	bind(_counter.revision, _refresh_customer)
	_phone = get_model(PhoneModel) as PhoneModel
	_phone_system = get_system(PhoneSystem) as PhoneSystem
	if _phone != null and _phone_system != null:
		_phone_layer = PHONE_LAYER.instantiate() as PhoneLayer
		%Root.add_child(_phone_layer)
		_phone_layer.answer_requested.connect(_phone_answer_current)
		_phone_layer.option_chosen.connect(_phone_choose)
		_phone_layer.contact_chosen.connect(_phone_contact_chosen)
		_phone_layer.close_requested.connect(_phone_close)
		bind(_phone.revision, _on_phone_changed)
	_ending_layer = ENDING_LAYER.instantiate() as EndingOverlay
	%Root.add_child(_ending_layer)
	_ending_layer.finished.connect(_on_ending_finished)
	register_event(OpenEndingRequestedEvent, _on_open_ending_requested)
	_refresh()
	_refresh_operations()
	_show_page(0)
	_update_phone_card()


func _show_page(index: int) -> void:
	if UIManager.stack_size() > 0 or _phone_ui_locking():
		return
	_close_cabinet(true)
	_close_deployment()
	_shop.close_customer()
	_drag.cancel()
	_page = index
	if index != 0:
		send_command(CounterTradeCommand.new("cancel"))
	else:
		_refresh_counter()
	for i: int in range(_pages.size()):
		_pages[i].visible = i == index
		_tabs[i].set_pressed_no_signal(i == index)
	%Root.get_node("Shade").color = Color(0.039, 0.035, 0.027, 0.18 if index == 0 else 0.86)
	%Root.get_node("Background").visible = index != 0
	%EditorButton.visible = index == 1
	%QuestEditor.visible = index == 1 or index == 2
	for node: Control in [%Header, %Brand, %Terminal, %Credits, %TasksDot]:
		node.visible = index != 0
	%TasksDot.visible = index != 0 and _has_rewards()
	for tab: Button in _tabs:
		tab.visible = index != 0
	var hints := [
		"", # 大厅不常驻教学，操作反馈结束后恢复留白。
		"拖入槽位 · 双击转移 · R 旋转 · Esc 返回大厅",
		"接取 · 追踪 · 领取",
		"升级设施 · 下一次出击生效",
	]
	_set_hint(hints[index])
	_refresh()
	if index == 0:
		# 不在进入大厅时自动点亮地图；Tab 仍可从首个物件开始导航。
		get_viewport().gui_release_focus()
	else:
		_tabs[index].grab_focus()


func _set_hint(text: String) -> void:
	_log_hint = text
	_toast_seq += 1
	_show_log(text, PixelUI.TEXT_MUTE)


func _shop_destination(destination: String) -> void:
	if _page != 0 or UIManager.stack_size() > 0 or _phone_ui_locking() or %Deployment.visible \
			or _shop.customer_is_open() or _drag.is_dragging():
		return
	_shop.close_customer()
	if destination != "stash":
		_close_cabinet(true)
	match destination:
		"map":
			_open_deployment()
		"stash":
			_toggle_cabinet()
		"ledger":
			_show_page(2)
		"workshop":
			_show_page(3)
		"phone":
			_phone_button_pressed()
		"customer":
			_shop.open_customer()
		"photo":
			var panel := DECISION.instantiate() as DecisionPanel
			panel.name = "PhotoInspection"
			panel.present("柜台边的旧合影", "相纸已经泛黄，边角收在旧木框里。\n\n你把相框摆正，又轻轻放回原处。", "放回原处", "")


func _open_deployment() -> void:
	_close_cabinet(true)
	_shop.close_customer()
	%Deployment.show()
	for spot: ShopHotspot in _shop.hotspots.values():
		spot.focus_mode = Control.FOCUS_NONE
	%MenuButton.focus_mode = Control.FOCUS_NONE
	var controls: Array[Control] = [%MapPick, %BattleButton, %OpenStash, %CloseDeployment]
	for i: int in range(controls.size()):
		controls[i].focus_next = controls[(i + 1) % controls.size()].get_path()
		controls[i].focus_previous = controls[posmod(i - 1, controls.size())].get_path()
	%MapPick.grab_focus()


func _close_deployment() -> void:
	var was_open: bool = %Deployment.visible
	%Deployment.hide()
	if was_open:
		for spot: ShopHotspot in _shop.hotspots.values():
			spot.focus_mode = Control.FOCUS_ALL
		%MenuButton.focus_mode = Control.FOCUS_ALL
		(_shop.hotspots.map as Button).grab_focus()


func _refresh_customer(_revision: int = 0) -> void:
	if _counter != null and _operations != null and not _counter.committing:
		_shop.set_customer(_counter.current(_operations.extractions))
		_refresh_counter()


func _refresh_counter() -> void:
	if _page != 0 or _counter == null or _counter.committing or _counter_refreshing \
			or _shop.customer_waiting_for_farewell():
		_refresh_cabinet()
		return
	_counter_refreshing = true
	send_command(CounterTradeCommand.new("sync"))
	if _counter.active:
		_shop.set_counter_state(_counter, _counter_system.issue().is_empty())
	_counter_refreshing = false
	_refresh_cabinet()


func _on_customer_closed(cancelled: bool) -> void:
	_drag.cancel()
	_counter_refreshing = true
	if cancelled:
		send_command(CounterTradeCommand.new("cancel"))
	_counter_refreshing = false
	_refresh_counter()


func _counter_same(uid: int, _id: String, x: int, y: int, rotated: bool, source: String) -> bool:
	return not _counter_system.plan(source, source, uid, Vector2i(x, y), rotated).is_empty()


func _counter_between(src: String, uid: int, _id: String, x: int, y: int,
		rotated: bool, dst: String) -> bool:
	return not _counter_system.plan(src, dst, uid, Vector2i(x, y), rotated).is_empty()


func _cabinet_same(uid: int, id: String, x: int, y: int, rotated: bool) -> bool:
	if _counter != null and _counter.active:
		return _counter_same(uid, id, x, y, rotated, "stash")
	return _same(uid, id, x, y, rotated, _stash)


func _cabinet_between(src: String, uid: int, id: String, x: int, y: int, rotated: bool) -> bool:
	if _counter != null and _counter.active:
		return _counter_between(src, uid, id, x, y, rotated, "stash")
	return _between(src, uid, id, x, y, rotated, "stash")


func _cabinet_open() -> bool:
	return %CabinetDrawer.visible


func _toggle_cabinet() -> void:
	if _cabinet_open():
		_close_cabinet()
	else:
		_open_cabinet()


func _open_cabinet() -> void:
	if _page != 0 or UIManager.stack_size() > 0 or _phone_ui_locking() or %Deployment.visible \
			or _shop.customer_is_open() or _drag.is_dragging():
		return
	if _cabinet_tween != null:
		_cabinet_tween.kill()
	%CabinetDrawer.show()
	%CabinetPanel.position = Vector2(CABINET_HIDDEN_X, %CabinetPanel.position.y)
	_refresh_cabinet()
	_cabinet_tween = create_tween()
	_cabinet_tween.tween_property(%CabinetPanel, "position:x", CABINET_DOCK_X, 0.22) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	%CloseCabinet.grab_focus()


func _close_cabinet(immediate: bool = false) -> void:
	if not %CabinetDrawer.visible:
		return
	_drag.cancel()
	if _cabinet_tween != null:
		_cabinet_tween.kill()
		_cabinet_tween = null
	if immediate:
		%CabinetDrawer.hide()
		%CabinetPanel.position.x = CABINET_DOCK_X
		if _page == 0:
			(_shop.hotspots.stash as Button).grab_focus()
		return
	_cabinet_tween = create_tween()
	_cabinet_tween.tween_property(%CabinetPanel, "position:x", CABINET_HIDDEN_X, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_cabinet_tween.finished.connect(func() -> void:
		%CabinetDrawer.hide()
		%CabinetPanel.position.x = CABINET_DOCK_X
		if _page == 0 and is_inside_tree():
			(_shop.hotspots.stash as Button).grab_focus()
	, CONNECT_ONE_SHOT)


func _lobby_grid(view: GridGridView) -> bool:
	return view == _cabinet_stash_view or view in _shop.container_views


func _refresh_cabinet() -> void:
	if _cabinet_stash_view == null or _stash == null:
		return
	var grid: GridModel = _stash
	if _counter != null and _counter.active and _counter.grid("stash") != null:
		grid = _counter.grid("stash")
	_sync_grid_view(_cabinet_stash_view, grid)
	_cabinet_stash_view.set_state(grid.get_items())
	%CabinetStashSummary.text = "%d / %d 格  ·  价值 %d" % [
		_inventory.used_cells(grid), grid.width * grid.height, _inventory.total_value(grid)]
	var pending := _counter != null and _counter.has_pending()
	%CabinetStoreAllButton.disabled = pending or _backpack.item_count() == 0
	%CabinetArrangeButton.disabled = pending or grid.item_count() < 2


func _serve_customer(token: String, sell: bool) -> void:
	if _page != 0 or UIManager.stack_size() > 0 or _phone_ui_locking():
		return
	_drag.cancel()
	var request := ServeCustomerCommand.new(token, sell)
	send_command(request)
	_refresh_customer()
	if _shop.customer_is_open():
		_shop.finish_customer(request.applied, request.reason, sell)
	else:
		_toast(request.reason, not request.applied)


## 操作结果提示：成功=亮金，警告=红；2 秒后自动回落到当前页的静态提示。
func _toast(text: String, warn: bool = false) -> void:
	_toast_seq += 1
	var seq := _toast_seq
	_show_log(text, PixelUI.HP_CRIT_BASE if warn else PixelUI.GOLD_HI)
	var timer := get_tree().create_timer(2.0)
	timer.timeout.connect(func() -> void:
		if seq == _toast_seq and is_inside_tree():
			_show_log(_log_hint, PixelUI.TEXT_MUTE)
	)


func _show_log(text: String, color: Color) -> void:
	%LogLabel.text = text
	%LogLabel.visible = not text.is_empty()
	%LogLabel.add_theme_color_override("font_color", color)


func _refresh_operations(_revision: int = 0) -> void:
	%Credits.pixel_text = str(_operations.credits)
	%Credits.tooltip_text = "据点信用：用于设施升级。每次成功撤离 +%d，任务提供额外报酬。" % OperationsCatalog.EXTRACTION_PAY
	%TasksPage.set_state(_operations)
	%FacilitiesPage.set_state(_operations)
	var task := OperationsCatalog.task(_operations.tracked)
	var count := int(_operations.progress.get(_operations.tracked, 0))
	var task_text := "" if task.is_empty() else "%s · %d/%d" % [task.title, count, task.target]
	_shop.set_ledger(_operations.credits, task_text, _has_rewards())
	%TasksTab.text = "委托板"
	%TasksDot.visible = _page != 0 and _has_rewards()
	_refresh_customer()
	_preview_gear()
	_update_phone_card()


func _has_rewards() -> bool:
	for task: Dictionary in QuestLibrary.all_tasks():
		if _operations.status(task.id) == "可领取":
			return true
	return false


func _operation_requested(action: String, id: String) -> void:
	if action != "upgrade":
		var task := OperationsCatalog.task(id)
		if action == "accept" and task.get("metric") == "stages":
			var issue := QuestLibrary.validate(task)
			if not issue.is_empty():
				_toast(issue, true)
				return
		send_command(OperationsCommand.new(action, id))
		if action in ["accept", "track"] and _operations.tracked == id:
			var step := QuestLibrary.stage(task, int(_operations.progress.get(id, 0)))
			if not step.is_empty():
				for i: int in range(%MapPick.item_count):
					if QuestLibrary.room_key(maps[%MapPick.get_item_id(i)]) == step.map:
						%MapPick.select(i)
						_select_map(i)
						break
		return
	var def := OperationsCatalog.facility(id)
	var level := int(_operations.levels[id])
	var cost := _operations.upgrade_cost(id)
	var panel := DECISION.instantiate() as DecisionPanel
	panel.decided.connect(func(yes: bool) -> void:
		if yes:
			send_command(OperationsCommand.new("upgrade", id))
	)
	panel.present("升级 · " + String(def.title),
		"等级  %s → %s\n\n%s\n\n%s\n\n消耗 %d 据点信用" % [
			OperationsCatalog.rank_name(level), OperationsCatalog.rank_name(level + 1),
			OperationsCatalog.effect(id, level), OperationsCatalog.effect(id, level + 1), cost], "确认升级")


func _editor() -> void:
	if _drag.is_dragging() or UIManager.stack_size() > 0:
		return
	var panel := preload("res://scenes/ui/level_workshop.gd").new()
	panel.setup(maps, _built_in.size(), _room)
	panel.saved.connect(_reload_maps)
	_push_panel(panel)


func _quest_editor() -> void:
	if _drag.is_dragging() or UIManager.stack_size() > 0 or _phone_ui_locking():
		return
	var panel := QuestWorkshop.new()
	panel.setup(maps, _room, _operations.accepted + _operations.claimed)
	panel.saved.connect(_order_saved)
	_push_panel(panel)


func _order_saved(id: String) -> void:
	_refresh_operations()
	%TasksPage.focus_task(id)
	_show_page.call_deferred(2)


## 打开弹窗并把键盘焦点还给关闭后的原控件（统一弹窗焦点链路）。
func _push_panel(panel: Control) -> void:
	var prev: Control = get_viewport().gui_get_focus_owner()
	UIManager.push_panel_node(panel)
	UICursor.restore_focus_on_exit(panel, prev)


func _reload_maps(preferred := "") -> void:
	maps = _built_in.duplicate()
	maps.append_array(RoomLibrary.load_local())
	if preferred.is_empty() and _battle.selected_room != null:
		preferred = _battle.selected_room.title
	var picker := %MapPick as OptionButton
	picker.clear()
	var selected := -1
	for i: int in range(maps.size()):
		var room := maps[i]
		if room == null:
			continue
		var j := picker.item_count
		picker.item_count += 1
		picker.set_item_text(j, room.title)
		picker.set_item_id(j, i)
		picker.set_item_tooltip(j, room.brief)
		if selected < 0 or room.title == preferred:
			selected = j
	if selected >= 0:
		%MapPick.select(selected)
	_select_map(selected)


func _grid(kind: String) -> GridModel:
	if kind in RigModel.PORTS:
		return _rig.sockets[RigModel.PORTS.find(kind)]
	if kind == "vault":
		return _vault
	if kind == "shelf":
		return _shelf
	return _backpack if kind == "backpack" else _stash


func _same(uid: int, id: String, x: int, y: int, rotated: bool, grid: GridModel) -> bool:
	return not _inventory.plan_drop(grid, uid, id, x, y, rotated).is_empty()


func _between(kind: String, uid: int, id: String, x: int, y: int, rotated: bool, dst: String) -> bool:
	var plan := _inventory.plan_drop_between(_grid(kind), _grid(dst), uid, id, x, y, rotated)
	return _rig.accepts(kind, dst, id, plan)


func _drop(view: GridGridView, src: GridGridView, payload: DragPayload, pos: Vector2i) -> bool:
	if _lobby_grid(view) and _lobby_grid(src):
		if _counter != null and _counter.active:
			var move := CounterTradeCommand.new("move", src.source, view.source,
				payload.uid, pos, payload.rotated)
			send_command(move)
			return move.applied
		if src.source == "stash" and view.source == "stash":
			send_command(MoveStashItemCommand.new(payload.uid, pos.x, pos.y, payload.rotated))
			_toast("已调整  " + str(LootCatalog.item_def(payload.def_id)["name"]))
			return true
		if src.source == "shelf" or view.source == "shelf":
			var shelf_move := ShelfMoveCommand.new(src.source, view.source, payload.uid, pos.x, pos.y, payload.rotated)
			send_command(shelf_move)
			if shelf_move.applied:
				_toast("已调整  " + str(LootCatalog.item_def(payload.def_id)["name"]))
			else:
				_toast("放不下", true)
			return shelf_move.applied
		return false
	if _lobby_grid(view) or _lobby_grid(src):
		return false
	if src.source == "shelf" or view.source == "shelf":
		return false
	if src.source in RigModel.PORTS or view.source in RigModel.PORTS:
		var request := RigCommand.new(src.source, view.source, payload.uid, pos, payload.rotated)
		send_command(request)
		if request.applied:
			_toast("已调整  " + str(LootCatalog.item_def(payload.def_id)["name"]))
		else:
			_toast("槽位不匹配", true)
		return request.applied
	if src.source == "vault" or view.source == "vault":
		if src.source == view.source and src.source != "vault":
			return false
		var move := VaultMoveCommand.new(src.source, view.source, payload.uid, pos.x, pos.y, payload.rotated)
		send_command(move)
		if move.applied:
			_toast("已调整  " + str(LootCatalog.item_def(payload.def_id)["name"]))
		else:
			_toast("放不下", true)
		return move.applied
	if src == view:
		if view == _pack_view:
			send_command(MoveBackpackItemCommand.new(payload.uid, pos.x, pos.y, payload.rotated))
		else:
			send_command(MoveStashItemCommand.new(payload.uid, pos.x, pos.y, payload.rotated))
	elif view == _pack_view:
		send_command(TakeFromStashCommand.new(payload.uid, pos.x, pos.y, payload.rotated))
	else:
		send_command(StoreItemCommand.new(payload.uid, pos.x, pos.y, payload.rotated))
	_toast("已调整  " + str(LootCatalog.item_def(payload.def_id)["name"]))
	return true


func _quick_transfer(payload: DragPayload, _at: Vector2, view: GridGridView = null) -> void:
	_drag.cancel()
	if view in _shop.container_views:
		var destination := "shelf" if payload.source == "counter" else "counter"
		send_command(CounterTradeCommand.new("move", payload.source, destination, payload.uid))
		return
	if view == _cabinet_stash_view:
		if _counter != null and _counter.active:
			send_command(CounterTradeCommand.new("move", "stash", "shelf", payload.uid))
		else:
			send_command(ShelfMoveCommand.new("stash", "shelf", payload.uid))
		if _stash.item_by_uid(payload.uid).is_empty() \
				or (_counter != null and _counter.active and _counter.grid("stash") != null \
				and _counter.grid("stash").item_by_uid(payload.uid).is_empty()):
			_toast("已放到货架")
		else:
			_toast("货架空间不足", true)
		return
	if payload.source in RigModel.PORTS:
		var spot := _inventory.find_free_spot(_stash, payload.def_id)
		if spot.x < 0:
			_toast("仓库已满", true)
			return
		send_command(RigCommand.new(payload.source, "stash", payload.uid, spot))
	elif payload.source == "vault":
		# 双击保险箱物品：先试背包，背包放不下再试仓库
		send_command(VaultMoveCommand.new("vault", "backpack", payload.uid))
		if not _vault.item_by_uid(payload.uid).is_empty():
			send_command(VaultMoveCommand.new("vault", "stash", payload.uid))
	elif payload.source == "backpack":
		send_command(StoreItemCommand.new(payload.uid))
	else:
		send_command(TakeFromStashCommand.new(payload.uid))
	if _grid(payload.source).item_by_uid(payload.uid).is_empty():
		_toast("转移完成")
	else:
		_toast("空间不足", true)


func _store_all() -> void:
	if _counter != null and _counter.has_pending():
		_toast("请先完成或取消台面交易", true)
		return
	var count := _backpack.item_count()
	for item: Dictionary in _backpack.get_items():
		send_command(StoreItemCommand.new(int(item["uid"])))
	_toast("已入库 %d 件" % [count - _backpack.item_count()])


func _arrange_stash() -> void:
	if _counter != null and _counter.has_pending():
		_toast("请先完成或取消台面交易", true)
		return
	var request := ARRANGE_STASH.new()
	send_command(request)
	_toast("仓库已整理" if request.applied else "仓库暂时无法整理", not request.applied)


func _preview_gear() -> void:
	_slots = _rig.current()
	var pack := _rig.current_pack()
	var picked: Array[int] = [_slots.x, _slots.y, _slots.z, pack]
	var specs: Array[Label] = [%WeaponSpec, %ArmorSpec, %CoreSpec, %PackSpec]
	var readiness_items: Array[Dictionary] = []
	for i: int in range(_equip_views.size()):
		_equip_views[i].set_state(_rig.sockets[i].get_items())
		specs[i].text = "空槽" if picked[i] < 0 else String(FieldKit.GEAR[i][picked[i]]["name"])
		if picked[i] >= 0 and picked[i] < FieldKit.GEAR[i].size():
			readiness_items.append({"x": i, "y": 0, "def_id": FieldKit.item_id(i, picked[i])})
	if pack >= 0:
		var pack_cells: Vector2i = FieldKit.pack_size(pack)
		%PackSpec.text = "%s %d×%d" % [String(FieldKit.GEAR[3][pack]["name"]), pack_cells.x, pack_cells.y]
	_readiness_grid.set_state(readiness_items)
	var complete := FieldKit.valid(_slots, pack)
	%GearName.text = "生命 %d  /  初始能量 %d  /  %s" % [FieldKit.HP[_slots.y] + _operations.hp_bonus(), mini(BattleModel.ENERGY_MAX, FieldKit.ENERGY[_slots.y] + _operations.energy_bonus()), FieldKit.GEAR[2][_slots.z]["desc"]] if complete else "装备未齐全 · 拨电话找信托商店老周换购，或把备件拖进装备槽"
	%BattleButton.disabled = not complete or not _map_ok
	%BattleButton.text = "行动准备" if complete else "请先完成装备整备"
	%BattleButton.tooltip_text = "" if not %BattleButton.disabled else ("装备未齐全：拨电话找信托商店老周换购，或把背包 / 仓库里的备件拖进装备槽" if not complete else "关卡配置有误")


func _select_map(index: int) -> void:
	_room = maps[%MapPick.get_item_id(index)] if index >= 0 else null
	var problem := "请在 Main 的 Maps 中添加关卡" if _room == null else _room.problem()
	_map_ok = problem.is_empty()
	%BattleButton.disabled = not _map_ok or not FieldKit.valid(_slots, _rig.current_pack())
	%Chart.configure(_room if problem.is_empty() else null)
	if not problem.is_empty():
		%MapInfo.pixel_text = problem
		%MapBrief.text = "关卡配置错误"
		_preview_gear()
		return
	var rows := _room.rows()
	%MapInfo.pixel_text = "%d×%d  ·  %d 区域  ·  %d 回合  ·  延时罐 %d" % [rows[0].length(), rows.size(), maxi(1, _room.regions.size()), _room.turn_limit, _room.turn_pickups]
	%MapBrief.text = _room.brief
	_preview_gear()
	_commit()


func _commit() -> void:
	if _room != null and not %BattleButton.disabled:
		send_command(PrepareRaidCommand.new(_room, _slots))


func _refresh(_value: int = 0) -> void:
	if _counter != null and _counter.committing:
		return
	_sync_grid_view(_pack_view, _backpack)
	_sync_grid_view(_stash_view, _stash)
	_sync_grid_view(_vault_view, _vault)
	_pack_view.set_state(_backpack.get_items())
	_stash_view.set_state(_stash.get_items())
	_refresh_counter()
	_vault_view.set_state(_vault.get_items())
	_refresh_cabinet()
	%StoreAllButton.disabled = _backpack.item_count() == 0
	%ArrangeStashButton.disabled = _stash.item_count() < 2
	%SummaryLabel.text = "%d / %d 格  ·  价值 %d" % [_inventory.used_cells(_backpack), _backpack.width * _backpack.height, _inventory.total_value(_backpack)]
	%StashSummary.text = "%d / %d 格  ·  价值 %d" % [_inventory.used_cells(_stash), _stash.width * _stash.height, _inventory.total_value(_stash)]
	%VaultSummary.text = "%d / %d  ·  %s" % [_inventory.used_cells(_vault), _vault.width * _vault.height, OperationsCatalog.rank_name(_vault.level)]
	var kit: Array[Dictionary] = send_query(LoadoutQuery.new())
	_kit = kit
	%QuickBar.set_loadout(_kit, _supply_keys())
	_preview_gear()


## 网格视图尺寸随模型规格刷新（背包 / 仓库 / 保险箱都会变尺寸）。
func _sync_grid_view(view: GridGridView, grid: GridModel) -> void:
	if view.grid_width != grid.width or view.grid_height != grid.height:
		view.grid_width = grid.width
		view.grid_height = grid.height
	view.update_minimum_size()
	view.size = Vector2(grid.width, grid.height) * float(view.cell_size) + Vector2.ONE * view.padding * 2.0


func _supply_keys() -> PackedStringArray:
	var key_names: PackedStringArray = PackedStringArray()
	for action: String in SettingsModel.SUPPLY_ACTIONS:
		key_names.append(_settings.key_name(action))
	return key_names


func _kit_text() -> String:
	if _kit.is_empty():
		return "快捷补给：未携带"
	var keys := _supply_keys()
	var parts: PackedStringArray = PackedStringArray()
	for i: int in range(_kit.size()):
		var def: Dictionary = LootCatalog.item_def(String(_kit[i].get("def_id", "")))
		parts.append("%s %s" % [keys[i], String(def.get("name", "?"))])
	return "快捷补给： " + "  /  ".join(parts)


func _confirm() -> void:
	if _room == null or not FieldKit.valid(_slots, _rig.current_pack()) or UIManager.stack_size() > 0 or _phone_ui_locking():
		return
	_commit()
	if _battle.selected_room != _room or _battle.kit != _slots:
		_toast("整备未生效", true)
		return
	var panel := DECISION.instantiate() as DecisionPanel
	var return_to_map: bool = %Deployment.visible
	_close_deployment()
	panel.decided.connect(func(yes: bool) -> void:
		if yes:
			send_command(EnterBattleCommand.new())
		elif return_to_map:
			_open_deployment.call_deferred()
	)
	var msg: String = FieldKit.names(_slots, _rig.current_pack()) + "\n" + _kit_text()
	msg += "\n\n行动时限  %d 回合\n撤离准备  %d 回合" % [_room.turn_limit, _room.exit_turns]
	if _room.turn_pickups > 0:
		msg += "\n场上随机散布延时罐 ×%d（踩到 +%d 回合）" % [_room.turn_pickups, PickupCatalog.turns_of(PickupCatalog.SCATTER_KIND)]
	var task := OperationsCatalog.task(_operations.tracked)
	if not task.is_empty():
		var progress := int(_operations.progress.get(task.id, 0))
		var current := QuestLibrary.stage(task, progress)
		var caption := "追踪" if current.is_empty() or current.map == QuestLibrary.room_key(_room) else "目标在别处"
		msg += "\n\n%s · %s\n%s" % [caption, task.title, QuestLibrary.objective(task, progress)]
	var projection := QuestLayers.compose(_room, _operations)
	if not projection.skipped.is_empty():
		msg += "\n本次未加载 %d 张工单 · %s" % [projection.skipped.size(), projection.skipped[0]]
	msg += "\n\n行动失败将失去背包内全部物资与身上装备（保险箱与安全仓库保留）。"
	panel.present(_room.title + "   /   行动简报", msg, "确认出击", "继续整备")


func _process(_delta: float) -> void:
	_drag.process()
	var payload := _drag.current_payload()
	for i: int in range(_equip_views.size()):
		_equip_views[i].modulate = Color.WHITE if payload == null or FieldKit.lookup(payload.def_id).x == i else Color(0.45, 0.4, 0.4)
	if _phone == null:
		return
	# 工坊、设置等弹层延迟来电，不消耗本次回大厅的派活机会。
	if not _hub_phone_fired and UIManager.stack_size() == 0 and _page == 0 and not _phone_ui_locking() and not %Deployment.visible and not _shop.customer_is_open():
		_hub_phone_delay -= _delta
		if _hub_phone_delay <= 0.0:
			_hub_phone_fired = true
			if _phone.state == PhoneModel.STATE_IDLE:
				send_command(TriggerPhoneCallCommand.new("", "hub", "hub"))
	if _phone.state == PhoneModel.STATE_IDLE and not _phone.queue.is_empty() and UIManager.stack_size() == 0 and not _shop.customer_is_open() and not %Deployment.visible:
		_phone_pump_cd -= _delta
		if _phone_pump_cd <= 0.0:
			_phone_pump_cd = 0.8
			send_command(TriggerPhoneCallCommand.new("", "", "hub"))


func _input(event: InputEvent) -> void:
	# 开放式结局过场盖在最上层时吃掉全部输入（只过镜头或点「日子接着过」）
	if _ending_layer != null and _ending_layer.visible:
		get_viewport().set_input_as_handled()
		if event is InputEventKey:
			var ek := event as InputEventKey
			if ek.pressed and not ek.echo:
				_ending_layer.handle_key(ek.keycode)
		return
	if event.is_action_pressed("ui_cancel") and UIManager.stack_size() > 0 and UIManager.get_top().name == "PhotoInspection":
		UIManager.pop_panel()
		(_shop.hotspots.photo as Button).grab_focus()
		get_viewport().set_input_as_handled()
		return
	if %Deployment.visible and UIManager.stack_size() == 0:
		if event.is_action_pressed("ui_cancel"):
			_close_deployment()
			get_viewport().set_input_as_handled()
		return
	# 搬货优先于营业对话：Esc 先放回物品，R 仍能旋转，鼠标能穿过对话空白。
	if UIManager.stack_size() == 0 and not _phone_ui_locking() and not %Deployment.visible \
			and _drag.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if _shop.customer_is_open() and UIManager.stack_size() == 0:
		# 对话独占键盘；鼠标交给 DialogueLayer，不能提前吞掉选项点击。
		if event is InputEventKey:
			get_viewport().set_input_as_handled()
			var customer_key := event as InputEventKey
			if customer_key.pressed and not customer_key.echo:
				if customer_key.keycode == KEY_ESCAPE:
					_shop.close_customer()
				else:
					_shop.handle_customer_key(_settings.translated(customer_key.keycode))
		return
	# 编辑工单时 C、Enter 与输入法确认键只属于表单，不能让背景电话拦截。
	if UIManager.get_top() is QuestWorkshop:
		return
	# 电话输入分流：接通/通讯录锁输入并吃 Esc（不触发页签返回或暂停菜单）；响铃仅拦接听/忽略键。
	if _phone != null and _phone_layer != null and UIManager.stack_size() == 0:
		if _phone_ui_locking():
			get_viewport().set_input_as_handled()
			if event is InputEventKey:
				var pk := event as InputEventKey
				if pk.pressed and not pk.echo:
					_phone_layer.handle_key(_settings.translated(pk.keycode))
			return
		if event is InputEventKey:
			var phk := event as InputEventKey
			if phk.pressed and not phk.echo:
				var pcode := _settings.translated(phk.keycode)
				if _phone.state == PhoneModel.STATE_RINGING:
					if pcode == PhoneCatalog.PHONE_KEY or pcode == KEY_F:
						get_viewport().set_input_as_handled()
						_phone_answer_current()
						return
					if pcode == KEY_ESCAPE and UIManager.stack_size() == 0:
						get_viewport().set_input_as_handled()
						_phone_close()
						return
				elif _phone.state == PhoneModel.STATE_IDLE and pcode == PhoneCatalog.PHONE_KEY and UIManager.stack_size() == 0 and not _drag.is_dragging():
					get_viewport().set_input_as_handled()
					_phone_notice = ""
					send_command(OpenPhoneDirectoryCommand.new("hub"))
					_refresh_phone_ui()
					return
	if event is InputEventKey and _page == 0 and UIManager.stack_size() == 0:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_TAB and get_viewport().gui_get_focus_owner() == null:
				(_shop.hotspots.map as Button).grab_focus()
				get_viewport().set_input_as_handled()
				return
			var destinations := {KEY_M: "map", KEY_J: "ledger", KEY_B: "stash", KEY_U: "workshop", KEY_V: "customer"}
			if destinations.has(key.keycode):
				_shop_destination(destinations[key.keycode])
				get_viewport().set_input_as_handled()
				return
	if not event.is_action_pressed("ui_cancel"):
		return
	if UIManager.get_top() is PausePanel:
		UIManager.pop_panel()
	elif UIManager.stack_size() == 0:
		if _cabinet_open():
			_close_cabinet()
		elif _page != 0:
			_show_page(0)
		else:
			_pause()
	else:
		return
	get_viewport().set_input_as_handled()


func _pause() -> void:
	if _phone_ui_locking() or _shop.customer_is_open():
		return
	var panel := PAUSE.instantiate() as PausePanel
	panel.resume_requested.connect(UIManager.pop_panel)
	panel.return_to_start_requested.connect(_leave)
	_push_panel(panel)


func _leave() -> void:
	var panel := DECISION.instantiate() as DecisionPanel
	panel.decided.connect(func(yes: bool) -> void:
		if yes:
			UIManager.clear()
			send_command(ReturnToStartCommand.new())
	)
	panel.present("返回标题？", "本次运行中的装备和物资会保留，退出程序后不保留。", "返回标题")


# ---------------------------------------------------------------- 电话系统（左侧 2077 通话层）

func _phone_ui_locking() -> bool:
	return _phone != null and (_phone.state == PhoneModel.STATE_ACTIVE or _phone.state == PhoneModel.STATE_DIRECTORY)


func _on_phone_changed(_value: int) -> void:
	if _phone_ui_locking():
		_close_cabinet(true)
		_shop.close_customer()
		_drag.cancel()
		send_command(CounterTradeCommand.new("cancel"))
		get_viewport().gui_release_focus()
	_update_phone_card()
	_refresh_phone_ui()
	_refresh_counter()


func _update_phone_card() -> void:
	if _phone == null or not is_inside_tree():
		return
	var ringing := _phone.state == PhoneModel.STATE_RINGING
	var status := ""
	if ringing:
		status = "来电 · " + String(PhoneCatalog.contact(_phone.contact_id).get("name", "未知来电"))
	elif _phone.state == PhoneModel.STATE_ACTIVE:
		status = "正在通话"
	elif not _phone.promises.is_empty():
		status = "%d 句未了的应承" % _phone.promises.size()
	elif not _phone.inbox.is_empty():
		status = "%d 通未接" % _phone.inbox.size()
	_shop.set_phone(status, ringing, not _phone.inbox.is_empty() or not _phone.promises.is_empty())


func _refresh_phone_ui() -> void:
	if _phone_layer == null or _phone == null or _phone_system == null:
		return
	if _phone.state == PhoneModel.STATE_IDLE:
		if _phone_layer.visible:
			_phone_layer.dismiss()
		return
	var turn_info := "当铺座机"
	var origin_label := "柜台上的电话"
	if _phone.state == PhoneModel.STATE_RINGING:
		if _phone_layer.visible:
			_phone_layer.dismiss()
		return
	if _phone.state == PhoneModel.STATE_ACTIVE:
		var cdef := _phone_system.contact_def(_phone.contact_id)
		var opts := _phone_system.options_for(_phone.call_id, _phone.node_id, _phone.origin)
		var sig := "%s:%s:%d" % [_phone.call_id, _phone.node_id, _phone.transcript.size()]
		_phone_layer.present_call(sig, cdef, _phone.transcript, opts, _phone.trust_of(_phone.contact_id), origin_label, turn_info)
		return
	if _phone.state == PhoneModel.STATE_DIRECTORY:
		var rows: Array[Dictionary] = []
		for cid: String in PhoneCatalog.CONTACT_ORDER:
			var cd := PhoneCatalog.contact(cid)
			var act := _phone_system.actionable_call_for_contact(cid, "hub")
			var has_promise := _phone.promises.has(cid)
			var state_word := "这会儿没事"
			var tag := "安稳"
			var tone := PhoneCatalog.TONE_NORMAL
			if has_promise:
				state_word = "答应的东西还没送"
				tag = "承诺"
				tone = PhoneCatalog.TONE_SUPPLY
			elif cid == "foreman":
				state_word = "问活 / 聊进度"
				tag = "问活"
				tone = PhoneCatalog.TONE_RELAY
			elif cid == PhoneCatalog.TRADER_CONTACT:
				state_word = "回收物资 / 求购装备 / 以物换物"
				tag = "交易"
				tone = PhoneCatalog.TONE_PAY
			elif not act.is_empty():
				state_word = "有话等你回"
				tag = "回拨"
				tone = PhoneCatalog.TONE_RELAY
			rows.append({
				"id": "contact:" + cid,
				"tag": tag,
				"tone": tone,
				"text": "%s  ·  交情 %d   ·   %s" % [String(cd.get("name", cid)), _phone.trust_of(cid), state_word],
				"disabled": act.is_empty(),
				"reason": "暂时没找你的事，遇上难事了对方会打来",
			})
		var summary := "未接来电 %d 通  ·  未了承诺 %d 句  ·  已帮 %d 件事少留遗憾" % [_phone.inbox.size(), _phone.promises.size(), _phone.eased_regrets]
		_phone_layer.present_directory(rows, summary, origin_label, turn_info, _phone_notice)


## 终局电话挂断（架构事件 OpenEndingRequestedEvent）→ 播放开放式结局过场；结束后回大厅继续。
func _on_open_ending_requested(_event: OpenEndingRequestedEvent) -> void:
	if _ending_layer == null or _phone == null or _ending_layer.visible:
		return
	if _phone.state != PhoneModel.STATE_IDLE:
		send_command(ClosePhoneCommand.new())
	_refresh_phone_ui()
	# 电影式硬切到黑场，不等电话面板滑出动画（背后不留残影）
	if _phone_layer != null:
		_phone_layer.dismiss()
		_phone_layer.visible = false
	get_viewport().gui_release_focus()
	_ending_layer.play(EndingOverlay.build_shots(_phone))


func _on_ending_finished() -> void:
	get_viewport().gui_release_focus()
	_toast("桌上的电话还在等着，窗外的天照常亮了。日子接着过。")


func _phone_button_pressed() -> void:
	if _phone == null:
		return
	if _phone.state == PhoneModel.STATE_IDLE:
		if UIManager.stack_size() > 0:
			return
		_phone_notice = ""
		send_command(OpenPhoneDirectoryCommand.new("hub"))
	elif _phone.state == PhoneModel.STATE_RINGING:
		_phone_answer_current()
	elif _phone.state == PhoneModel.STATE_DIRECTORY:
		send_command(ClosePhoneCommand.new())
	_refresh_phone_ui()


func _phone_answer_current() -> void:
	if _phone == null:
		return
	send_command(AnswerPhoneCommand.new("", "", "hub"))
	_refresh_phone_ui()


func _phone_choose(option_id: String) -> void:
	if _phone == null or _phone.state != PhoneModel.STATE_ACTIVE:
		return
	if _phone_layer != null and _phone_layer.is_locked():
		return
	var cmd := ChoosePhoneOptionCommand.new(option_id)
	send_command(cmd)
	if cmd.finished:
		_toast(_phone_summary_text(cmd), cmd.outcome == "failed")
	elif not cmd.applied and not cmd.summary.is_empty():
		_toast(cmd.summary, true)
	_refresh_phone_ui()


func _phone_summary_text(cmd: ChoosePhoneOptionCommand) -> String:
	var text := cmd.summary
	if not cmd.result_deltas.is_empty():
		text += "  （" + "、".join(cmd.result_deltas) + "）"
	return text


func _phone_contact_chosen(contact_id: String) -> void:
	if _phone == null:
		return
	var cmd := AnswerPhoneCommand.new("", contact_id, "hub")
	send_command(cmd)
	_phone_notice = "" if cmd.applied else cmd.reason
	_refresh_phone_ui()


func _phone_close() -> void:
	if _phone == null:
		return
	var was_active := _phone.state == PhoneModel.STATE_ACTIVE
	send_command(ClosePhoneCommand.new())
	if was_active:
		_toast("已挂断电话")
	_refresh_phone_ui()
