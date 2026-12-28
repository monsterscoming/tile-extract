extends GxControllerNode
## 据点四页共用导航；现有库存拖拽保留在仓库页。
const DECISION := preload("res://scenes/ui/decision_panel.tscn")
const PAUSE := preload("res://scenes/ui/pause_panel.tscn")
## 将新的 RaidRoom 文件拖入此数组即可加入选图列表。
@export var maps: Array[RaidRoom] = []
@onready var _pack_view: GridGridView = %BackpackGrid
@onready var _stash_view: GridGridView = %StashGrid
@onready var _equip_views: Array[GridGridView] = [%WeaponSocket, %ArmorSocket, %CoreSocket]
var _rig: RigModel
var _built_in: Array[RaidRoom] = []
var _map_ok := false
var _settings: SettingsModel
var _backpack: BackpackModel
var _stash: StashModel
var _inventory: InventorySystem
var _battle: BattleModel
var _drag := GridDragController.new()
var _kit: Array[Dictionary] = []
var _slots := Vector3i(0, 1, 0)
var _room: RaidRoom
var _operations: OperationsModel
var _page := 0
var _pages: Array[Control] = []
var _tabs: Array[Button] = []
## 底部日志：静态页面提示与操作结果（toast）分离；toast 2 秒后回落到当前页提示。
var _log_hint := ""
var _toast_seq := 0


func _on_controller_ready() -> void:
	UICursor.apply_hand_cursor(self)
	_backpack = get_model(BackpackModel) as BackpackModel
	_stash = get_model(StashModel) as StashModel
	_inventory = get_system(InventorySystem) as InventorySystem
	_battle = get_model(BattleModel) as BattleModel
	_rig = get_model(RigModel) as RigModel
	_settings = get_model(SettingsModel) as SettingsModel
	_operations = get_model(OperationsModel) as OperationsModel
	_pages.assign([%HubPage, %WarehousePage, %TasksPage, %FacilitiesPage])
	_tabs.assign([%HomeTab, %StashTab, %TasksTab, %BaseTab])
	for i: int in range(_tabs.size()):
		_tabs[i].toggle_mode = true
		_tabs[i].pressed.connect(_show_page.bind(i))
	%OpenStash.pressed.connect(_show_page.bind(1))
	%OpenTasks.pressed.connect(_show_page.bind(2))
	%BackToDeploy.pressed.connect(_show_page.bind(0))
	%TasksPage.action_requested.connect(_operation_requested)
	%FacilitiesPage.action_requested.connect(_operation_requested)
	send_command(RigCommand.new())
	_slots = _rig.current()
	var views: Array[GridGridView] = [_pack_view, _stash_view]
	views.append_array(_equip_views)
	_drag.setup(%Root, views, _drop)
	for view: GridGridView in views:
		view.item_pressed.connect(_drag.on_item_pressed.bind(view))
		view.item_double_clicked.connect(_quick_transfer)
		view.can_drop_same = _same.bind(_grid(view.source))
		view.can_drop_cross = _between.bind(view.source)
		view.accept_sources = PackedStringArray(["backpack", "stash", "weapon", "armor", "core"])
	%EditorButton.pressed.connect(_editor)
	%MenuButton.pressed.connect(_pause)
	%StoreAllButton.pressed.connect(_store_all)
	%BattleButton.pressed.connect(_confirm)
	%MapPick.item_selected.connect(_select_map)
	_built_in.assign(maps)
	_reload_maps()
	bind(_backpack.revision, _refresh)
	bind(_stash.revision, _refresh)
	bind(_rig.revision, _refresh)
	bind(_operations.revision, _refresh_operations)
	_refresh()
	_refresh_operations()
	_show_page(0)


func _show_page(index: int) -> void:
	if UIManager.stack_size() > 0:
		return
	_drag.cancel()
	_page = index
	for i: int in range(_pages.size()):
		_pages[i].visible = i == index
		_tabs[i].set_pressed_no_signal(i == index)
	%Root.get_node("Shade").color = Color(0.039, 0.035, 0.027, 0.18 if index == 0 else 0.86)
	%EditorButton.visible = index == 1
	var hints := [
		"据点通讯在线  /  选择行动地点，准备出击。",
		"拖入槽位换装  /  双击转移  /  R 旋转  /  Esc 返回大厅",
		"部门档案在线  /  接取后开始累计，成功撤离推进目标。",
		"设施管理在线  /  完成任务与成功撤离获得据点信用。",
	]
	_set_hint(hints[index])
	_tabs[index].grab_focus()


func _set_hint(text: String) -> void:
	_log_hint = text
	_toast_seq += 1
	_show_log(text, PixelUI.TEXT_MUTE)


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
	%LogLabel.add_theme_color_override("font_color", color)


func _refresh_operations(_revision: int = 0) -> void:
	%Credits.pixel_text = str(_operations.credits)
	%Credits.tooltip_text = "据点信用：用于设施升级。每次成功撤离 +%d，任务提供额外报酬。" % OperationsCatalog.EXTRACTION_PAY
	%TasksPage.set_state(_operations)
	%FacilitiesPage.set_state(_operations)
	var task := OperationsCatalog.task(_operations.tracked)
	%TrackedTitle.text = "暂无追踪任务" if task.is_empty() else String(task.title)
	%TrackedObjective.text = "前往部门接取新的目标。" if task.is_empty() else "%s  ·  %d / %d" % [task.objective, _operations.progress.get(task.id, 0), task.target]
	%TasksTab.text = "部门"
	%TasksDot.visible = _has_rewards()
	_preview_gear()


func _has_rewards() -> bool:
	for task: Dictionary in OperationsCatalog.TASKS:
		if _operations.status(task.id) == "可领取":
			return true
	return false


func _operation_requested(action: String, id: String) -> void:
	if action != "upgrade":
		send_command(OperationsCommand.new(action, id))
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
		"LV.%d -> LV.%d\n\n%s\n\n%s\n\n消耗 %d 据点信用" % [
			level, level + 1, OperationsCatalog.effect(id, level),
			OperationsCatalog.effect(id, level + 1), cost], "确认升级")


func _editor() -> void:
	if _drag.is_dragging() or UIManager.stack_size() > 0:
		return
	var panel := preload("res://scenes/ui/level_workshop.gd").new()
	panel.setup(maps, _built_in.size(), _room)
	panel.saved.connect(_reload_maps)
	_push_panel(panel)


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
	return _backpack if kind == "backpack" else _stash


func _same(uid: int, id: String, x: int, y: int, rotated: bool, grid: GridModel) -> bool:
	return not _inventory.plan_drop(grid, uid, id, x, y, rotated).is_empty()


func _between(kind: String, uid: int, id: String, x: int, y: int, rotated: bool, dst: String) -> bool:
	var plan := _inventory.plan_drop_between(_grid(kind), _grid(dst), uid, id, x, y, rotated)
	return _rig.accepts(kind, dst, id, plan)


func _drop(view: GridGridView, src: GridGridView, payload: DragPayload, pos: Vector2i) -> bool:
	if src.source in RigModel.PORTS or view.source in RigModel.PORTS:
		var request := RigCommand.new(src.source, view.source, payload.uid, pos, payload.rotated)
		send_command(request)
		if request.applied:
			_toast("装备已调整    /    " + str(LootCatalog.item_def(payload.def_id)["name"]))
		else:
			_toast("请放入对应类型的装备槽", true)
		return request.applied
	if src == view:
		if view == _pack_view:
			send_command(MoveBackpackItemCommand.new(payload.uid, pos.x, pos.y, payload.rotated))
		else:
			send_command(MoveStashItemCommand.new(payload.uid, pos.x, pos.y, payload.rotated))
	elif view == _pack_view:
		send_command(TakeFromStashCommand.new(payload.uid, pos.x, pos.y, payload.rotated))
	else:
		send_command(StoreItemCommand.new(payload.uid, pos.x, pos.y, payload.rotated))
	_toast("已调整位置  /  " + str(LootCatalog.item_def(payload.def_id)["name"]))
	return true


func _quick_transfer(payload: DragPayload, _at: Vector2) -> void:
	_drag.cancel()
	if payload.source in RigModel.PORTS:
		var spot := _inventory.find_free_spot(_stash, payload.def_id)
		if spot.x < 0:
			_toast("仓库已满，拖到背包或同类装备上换装。", true)
			return
		send_command(RigCommand.new(payload.source, "stash", payload.uid, spot))
	elif payload.source == "backpack":
		send_command(StoreItemCommand.new(payload.uid))
	else:
		send_command(TakeFromStashCommand.new(payload.uid))
	if _grid(payload.source).item_by_uid(payload.uid).is_empty():
		_toast("转移完成")
	else:
		_toast("没有足够的连续空间", true)


func _store_all() -> void:
	var count := _backpack.item_count()
	for item: Dictionary in _backpack.get_items():
		send_command(StoreItemCommand.new(int(item["uid"])))
	_toast("已入库 %d 件，背包剩余 %d 件" % [count - _backpack.item_count(), _backpack.item_count()])


func _preview_gear() -> void:
	_slots = _rig.current()
	for i: int in range(3):
		_equip_views[i].set_state(_rig.sockets[i].get_items())
		var label: Label = [%WeaponSpec, %ArmorSpec, %CoreSpec][i]
		label.text = "空槽" if _slots[i] < 0 else FieldKit.GEAR[i][_slots[i]]["name"]
	var complete := FieldKit.valid(_slots)
	%GearName.text = "生命 %d  /  初始能量 %d  /  %s" % [FieldKit.HP[_slots.y] + _operations.hp_bonus(), mini(BattleModel.ENERGY_MAX, FieldKit.ENERGY[_slots.y] + _operations.energy_bonus()), FieldKit.GEAR[2][_slots.z]["desc"]] if complete else "缺少装备：请从仓库拖入对应槽位。"
	%ReadinessGear.text = FieldKit.names(_slots) if complete else "装备未齐全，请先进入仓库整备。"
	%BattleButton.disabled = not complete or not _map_ok
	%BattleButton.text = "行动准备" if complete else "请先完成装备整备"
	%BattleButton.tooltip_text = "" if not %BattleButton.disabled else ("装备未齐全，请先进入仓库整备。" if not complete else "所选关卡配置有误，请换一张地图。")


func _select_map(index: int) -> void:
	_room = maps[%MapPick.get_item_id(index)] if index >= 0 else null
	var problem := "请在 Main 的 Maps 中添加关卡" if _room == null else _room.problem()
	_map_ok = problem.is_empty()
	%BattleButton.disabled = not _map_ok or not FieldKit.valid(_slots)
	%Chart.configure(_room if problem.is_empty() else null)
	if not problem.is_empty():
		%MapInfo.pixel_text = problem
		%MapBrief.text = "关卡配置错误"
		_preview_gear()
		return
	var rows := _room.rows()
	%MapInfo.pixel_text = "%d×%d  ·  %d 区域  ·  %d 回合" % [rows[0].length(), rows.size(), maxi(1, _room.regions.size()), _room.turn_limit]
	%MapBrief.text = _room.brief
	_preview_gear()
	_commit()


func _commit() -> void:
	if _room != null and not %BattleButton.disabled:
		send_command(PrepareRaidCommand.new(_room, _slots))


func _refresh(_value: int = 0) -> void:
	_pack_view.set_state(_backpack.get_items())
	_stash_view.set_state(_stash.get_items())
	%StoreAllButton.disabled = _backpack.item_count() == 0
	%SummaryLabel.text = "%d / %d 格  ·  价值 %d" % [_inventory.used_cells(_backpack), _backpack.width * _backpack.height, _inventory.total_value(_backpack)]
	_stash_view.grid_height = _stash.height
	_stash_view.update_minimum_size()
	%StashSummary.text = "%d / %d 格  ·  价值 %d" % [_inventory.used_cells(_stash), _stash.width * _stash.height, _inventory.total_value(_stash)]
	var kit: Array[Dictionary] = send_query(LoadoutQuery.new())
	_kit = kit
	%QuickBar.set_loadout(_kit, _supply_keys())
	_preview_gear()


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
	if _room == null or not FieldKit.valid(_slots) or UIManager.stack_size() > 0:
		return
	_commit()
	if _battle.selected_room != _room or _battle.kit != _slots:
		_toast("整备未生效，请检查所选关卡。", true)
		return
	var panel := DECISION.instantiate() as DecisionPanel
	panel.decided.connect(func(yes: bool) -> void:
		if yes:
			send_command(EnterBattleCommand.new())
	)
	var msg: String = FieldKit.names(_slots) + "\n" + _kit_text()
	msg += "\n\n行动时限  %d 回合\n撤离准备  %d 回合" % [_room.turn_limit, _room.exit_turns]
	var task := OperationsCatalog.task(_operations.tracked)
	if not task.is_empty():
		msg += "\n\n追踪任务  /  " + String(task.title)
	msg += "\n\n行动失败将失去本局新拾取的物资。"
	panel.present(_room.title + "   /   行动简报", msg, "确认出击", "继续整备")


func _process(_delta: float) -> void:
	_drag.process()
	var payload := _drag.current_payload()
	for i: int in range(3):
		_equip_views[i].modulate = Color.WHITE if payload == null or FieldKit.lookup(payload.def_id).x == i else Color(0.45, 0.4, 0.4)


func _input(event: InputEvent) -> void:
	if _drag.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	if UIManager.get_top() is PausePanel:
		UIManager.pop_panel()
	elif UIManager.stack_size() == 0:
		if _page != 0:
			_show_page(0)
		else:
			_pause()
	else:
		return
	get_viewport().set_input_as_handled()


func _pause() -> void:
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
