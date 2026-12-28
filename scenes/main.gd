extends GxControllerNode
## 整备大厅只显示角色装备、库存和可出击地点。局内物资全部来自实际关卡。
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
var _slots := Vector3i(0, 1, 0)
var _room: RaidRoom


func _on_controller_ready() -> void:
	_backpack = get_model(BackpackModel) as BackpackModel
	_stash = get_model(StashModel) as StashModel
	_inventory = get_system(InventorySystem) as InventorySystem
	_battle = get_model(BattleModel) as BattleModel
	_rig = get_model(RigModel) as RigModel
	_settings = get_model(SettingsModel) as SettingsModel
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
	_refresh()


func _editor() -> void:
	if _drag.is_dragging() or UIManager.stack_size() > 0:
		return
	var panel := preload("res://scenes/ui/level_workshop.gd").new()
	panel.setup(maps, _built_in.size(), _room)
	panel.saved.connect(_reload_maps)
	UIManager.push_panel_node(panel)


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
		%LogLabel.text = "装备已调整    /    " + str(LootCatalog.item_def(payload.def_id)["name"]) if request.applied else "请放入对应类型的装备槽"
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
	%LogLabel.text = "已调整位置  /  " + str(LootCatalog.item_def(payload.def_id)["name"])
	return true


func _quick_transfer(payload: DragPayload, _at: Vector2) -> void:
	_drag.cancel()
	if payload.source in RigModel.PORTS:
		var spot := _inventory.find_free_spot(_stash, payload.def_id)
		if spot.x < 0:
			%LogLabel.text = "仓库已满，拖到背包或同类装备上换装。"
			return
		send_command(RigCommand.new(payload.source, "stash", payload.uid, spot))
	elif payload.source == "backpack":
		send_command(StoreItemCommand.new(payload.uid))
	else:
		send_command(TakeFromStashCommand.new(payload.uid))
	%LogLabel.text = "转移完成" if _grid(payload.source).item_by_uid(payload.uid).is_empty() else "没有足够的连续空间"


func _store_all() -> void:
	var count := _backpack.item_count()
	for item: Dictionary in _backpack.get_items():
		send_command(StoreItemCommand.new(int(item["uid"])))
	%LogLabel.text = "已入库 %d 件，背包剩余 %d 件" % [count - _backpack.item_count(), _backpack.item_count()]


func _preview_gear() -> void:
	_slots = _rig.current()
	for i: int in range(3):
		_equip_views[i].set_state(_rig.sockets[i].get_items())
		var label: Label = [%WeaponSpec, %ArmorSpec, %CoreSpec][i]
		label.text = "空槽" if _slots[i] < 0 else FieldKit.GEAR[i][_slots[i]]["name"]
	var complete := FieldKit.valid(_slots)
	%GearName.text = "生命 %d     /     初始能量 %d     /     %s" % [FieldKit.HP[_slots.y], FieldKit.ENERGY[_slots.y], FieldKit.GEAR[2][_slots.z]["desc"]] if complete else "缺少装备：请从背包或仓库拖到角色对应位置。"
	%BattleButton.disabled = not complete or not _map_ok
	%BattleButton.text = "确认整备      /      出击" if complete else "请先装齐三个槽位"


func _select_map(index: int) -> void:
	_room = maps[%MapPick.get_item_id(index)] if index >= 0 else null
	var problem := "请在 Main 的 Maps 中添加关卡" if _room == null else _room.problem()
	_map_ok = problem.is_empty()
	%BattleButton.disabled = not _map_ok or not FieldKit.valid(_slots)
	%Chart.configure(_room if problem.is_empty() else null)
	if not problem.is_empty():
		%MapInfo.text = problem
		%MapBrief.text = "关卡配置错误"
		return
	var rows := _room.rows()
	%MapInfo.text = "%d×%d  ·  %d 区域  ·  %d 回合" % [rows[0].length(), rows.size(), maxi(1, _room.regions.size()), _room.turn_limit]
	%MapBrief.text = _room.brief
	%MapInfo.modulate = Color("ffca78")
	_commit()


func _commit() -> void:
	if _room != null and not %BattleButton.disabled:
		send_command(PrepareRaidCommand.new(_room, _slots))


func _refresh(_value: int = 0) -> void:
	_pack_view.set_state(_backpack.get_items())
	_stash_view.set_state(_stash.get_items())
	%StoreAllButton.disabled = _backpack.item_count() == 0
	%SummaryLabel.text = "占用 %d / 24     价值 %d" % [_inventory.used_cells(_backpack), _inventory.total_value(_backpack)]
	%StashSummary.text = "占用 %d / 24     价值 %d" % [_inventory.used_cells(_stash), _inventory.total_value(_stash)]
	var kit: Array[Dictionary] = send_query(LoadoutQuery.new())
	var names: PackedStringArray = []
	for item: Dictionary in kit:
		names.append(LootCatalog.item_def(item["def_id"])["name"])
	%Kit.text = "快捷补给    " + ("未携带" if names.is_empty() else " / ".join(names))
	_preview_gear()


func _confirm() -> void:
	if _room == null or not FieldKit.valid(_slots) or UIManager.stack_size() > 0:
		return
	_commit()
	if _battle.selected_room != _room or _battle.kit != _slots:
		%LogLabel.text = "整备未生效，请检查所选关卡。"
		return
	var panel := DECISION.instantiate() as DecisionPanel
	panel.decided.connect(func(yes: bool) -> void:
		if yes:
			send_command(EnterBattleCommand.new())
	)
	var msg: String = FieldKit.names(_slots) + "\n" + %Kit.text
	msg += "\n\n四消换武器。%s 搜箱，%s 查看地图，Shift + 方向原地攻击。\n绿色信标连续按 %s %d 次撤离。机关数字 1 表示下一步触发。" % [_settings.key_name("搜索"), _settings.key_name("地图"), _settings.key_name("撤离"), _room.exit_turns]
	panel.present(_room.title + "   /   出击", msg, "出击")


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
		_pause()
	else:
		return
	get_viewport().set_input_as_handled()


func _pause() -> void:
	var panel := PAUSE.instantiate() as PausePanel
	panel.resume_requested.connect(UIManager.pop_panel)
	panel.return_to_start_requested.connect(_leave)
	UIManager.push_panel_node(panel)


func _leave() -> void:
	var panel := DECISION.instantiate() as DecisionPanel
	panel.decided.connect(func(yes: bool) -> void:
		if yes:
			UIManager.clear()
			send_command(ReturnToStartCommand.new())
	)
	panel.present("返回标题？", "本次运行中的装备和物资会保留，退出程序后不保留。", "返回标题")
