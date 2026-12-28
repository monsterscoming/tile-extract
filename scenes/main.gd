extends GxControllerNode
## 搜刮 / 背包 / 仓库 演示界面。
## 流程：点容器 → 先转圈（搜索环自动推进回合）→ 搜完显示该容器自己的战利品格。
## 三个网格（背包 / 仓库 / 容器格）都是 GridGridView，同一套占格/旋转/拖拽逻辑；
## 拖拽由本脚本统一驱动：残影每帧对齐鼠标（跟手），按 R 旋转，松手按落点发 Command。

@onready var _root: Control = %Root
@onready var _turn_label: Label = %TurnLabel
@onready var _battle_button: Button = %BattleButton
@onready var _reset_button: Button = %ResetButton
@onready var _containers_flow: HFlowContainer = %ContainersFlow
@onready var _tier_status: Label = %TierStatus
@onready var _container_popup: PanelContainer = %ContainerPopup
@onready var _ring_center: CenterContainer = %RingCenter
@onready var _ring: SearchRingView = %SearchRing
@onready var _loot_title: Label = %LootTitle
@onready var _loot_grid: GridGridView = %LootGrid
@onready var _backpack_view: GridGridView = %BackpackGrid
@onready var _summary_label: Label = %SummaryLabel
@onready var _store_all_button: Button = %StoreAllButton
@onready var _stash_grid: GridGridView = %StashGrid
@onready var _log_label: Label = %LogLabel
@onready var _search_timer: Timer = %SearchTimer

var _backpack: BackpackModel
var _stash: StashModel
var _loot: LootModel
var _inventory: InventorySystem
var _slots: Array[ContainerSlot] = []
var _views: Array[GridGridView] = []

# 拖拽状态（自己驱动，不用内置拖放预览）
var _drag_payload: DragPayload = null
var _drag_ghost: ItemGhost = null
var _drag_source: GridGridView = null
var _press_local: Vector2 = Vector2.ZERO
var _drag_moved: bool = false


func _on_controller_ready() -> void:
	_backpack = get_model(BackpackModel) as BackpackModel
	_stash = get_model(StashModel) as StashModel
	_loot = get_model(LootModel) as LootModel
	_inventory = get_system(InventorySystem) as InventorySystem
	if _backpack == null or _stash == null or _loot == null or _inventory == null:
		push_error("Main: architecture is missing inventory models/systems")
		return
	_root.theme = _make_theme()
	_views = [_backpack_view, _stash_grid, _loot_grid]
	for view: GridGridView in _views:
		view.item_pressed.connect(_on_item_pressed.bind(view))
		view.item_double_clicked.connect(_on_item_double_clicked.bind(view))
	_backpack_view.can_place = _make_can_place(_backpack)
	_backpack_view.can_drop_same = _make_can_same_drop(_backpack)
	_stash_grid.can_place = _make_can_place(_stash)
	_stash_grid.can_drop_same = _make_can_same_drop(_stash)
	_drag_ghost = ItemGhost.new()
	_drag_ghost.visible = false
	_drag_ghost.z_index = 100
	_root.add_child(_drag_ghost)
	if _containers_flow != null:
		for child: Node in _containers_flow.get_children():
			if child is ContainerSlot:
				var slot: ContainerSlot = child as ContainerSlot
				_slots.append(slot)
				slot.opened.connect(_on_container_opened)
				send_command(RegisterContainerCommand.new(slot.container_id, slot.tier))
	_battle_button.pressed.connect(_on_battle_pressed)
	_reset_button.pressed.connect(_on_reset_pressed)
	_store_all_button.pressed.connect(_on_store_all_pressed)
	_search_timer.timeout.connect(_on_search_timer_timeout)
	bind(_backpack.revision, _on_model_changed)
	bind(_stash.revision, _on_model_changed)
	bind(_loot.revision, _on_model_changed)
	register_event(SearchProgressedEvent, _on_search_progressed)
	register_event(LootFoundEvent, _on_loot_found)
	_refresh()
	_set_log("点上方容器 → 弹出它自己的容器窗口（先转圈，转完显示物品格子）；背包窗口在中间、仓库窗口在右边，三个窗口各自独立。物品可拖拽：按 R 旋转，拖到背包/仓库格子放下（盖住别的物品=交换）；容器里的物品双击才进背包。")


func _make_theme() -> Theme:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "Arial"])
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 15
	var backgrounds := {
		"normal": Color(0.17, 0.19, 0.24),
		"hover": Color(0.24, 0.27, 0.34),
		"pressed": Color(0.18, 0.20, 0.26),
		"disabled": Color(0.11, 0.12, 0.16),
	}
	for state_name: String in backgrounds.keys():
		var box := StyleBoxFlat.new()
		box.bg_color = backgrounds[state_name]
		box.border_color = Color(0.30, 0.33, 0.40)
		box.set_border_width_all(1)
		box.set_corner_radius_all(6)
		box.content_margin_left = 10.0
		box.content_margin_right = 10.0
		box.content_margin_top = 5.0
		box.content_margin_bottom = 5.0
		theme.set_stylebox(state_name, "Button", box)
	theme.set_color("font_color", "Button", Color(0.92, 0.93, 0.96))
	theme.set_color("font_disabled_color", "Button", Color(0.45, 0.48, 0.55))
	return theme


func _make_can_place(grid: GridModel) -> Callable:
	return func(def_id: String, x: int, y: int, ignore_uid: int, rotated: bool) -> bool:
		return _inventory.fits(grid, def_id, x, y, ignore_uid, rotated)


## 同网格内拖放校验：移动或交换都算合法（plan_drop 非空）。
func _make_can_same_drop(grid: GridModel) -> Callable:
	return func(uid: int, def_id: String, x: int, y: int, rotated: bool) -> bool:
		return not _inventory.plan_drop(grid, uid, def_id, x, y, rotated).is_empty()


func _def_name(def_id: String) -> String:
	return String(LootCatalog.item_def(def_id).get("name", def_id))


func _uid_name(grid: GridModel, uid: int) -> String:
	var item: Dictionary = grid.item_by_uid(uid)
	if item.is_empty():
		return "?"
	return _def_name(String(item.get("def_id", "")))


## 交换日志用：把被换走的那几件（可能多件）的名字拼起来。
func _swapped_names(grid: GridModel, plan: Dictionary) -> String:
	var names: Array[String] = []
	var raw: Variant = plan.get("placements", null)
	if raw is Array:
		var placements: Array = raw
		for p: Dictionary in placements:
			names.append(_uid_name(grid, int(p.get("uid", -1))))
	if names.is_empty():
		return "?"
	return "、".join(names)



func _global_to_local(ctrl: Control, global_pos: Vector2) -> Vector2:
	return ctrl.get_global_transform().affine_inverse() * global_pos


func _local_to_global(ctrl: Control, local_pos: Vector2) -> Vector2:
	return ctrl.get_global_transform() * local_pos


# ---------------------------------------------------------------- 拖拽（自己驱动，残影跟手）

func _on_item_pressed(payload: DragPayload, mouse_global: Vector2, view: GridGridView) -> void:
	_drag_payload = payload
	_drag_source = view
	_press_local = _global_to_local(_root, mouse_global)
	_drag_moved = false
	view.set_dragging_uid(payload.uid)
	_drag_ghost.setup(payload, _root.get_theme_default_font())
	_drag_ghost.visible = true
	_drag_ghost.position = _root.get_local_mouse_position()
	_drag_ghost.queue_redraw()


func _process(_delta: float) -> void:
	if _drag_payload == null:
		return
	var mouse_local: Vector2 = _root.get_local_mouse_position()
	_drag_ghost.position = mouse_local
	if not _drag_moved and mouse_local.distance_to(_press_local) > 5.0:
		_drag_moved = true


func _input(event: InputEvent) -> void:
	if _drag_payload == null:
		return
	if event is InputEventMouseMotion:
		# 鼠标移动当帧就对一次，不等 _process
		_drag_ghost.position = _root.get_local_mouse_position()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_finish_drag()
	elif event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_R:
				_drag_payload.rotate_cw()
				_drag_ghost.queue_redraw()
			elif key.keycode == KEY_ESCAPE:
				_end_drag()
				_refresh()


func _finish_drag() -> void:
	if _drag_payload == null:
		return
	var payload: DragPayload = _drag_payload
	var mouse_local: Vector2 = _root.get_local_mouse_position()
	var mouse_global: Vector2 = _local_to_global(_root, mouse_local)
	var moved: bool = _drag_moved or mouse_local.distance_to(_press_local) > 5.0
	var handled: bool = false
	for view: GridGridView in _views:
		if not is_instance_valid(view) or not view.visible:
			continue
		if not view.get_global_rect().has_point(mouse_global):
			continue
		var local: Vector2 = _global_to_local(view, mouse_global)
		if not view.can_drop_at(payload, local):
			continue
		var origin: Vector2i = view.drop_origin_at(payload, local)
		if _apply_drop(view, payload, origin):
			handled = true
			break
	# 单击不拖动 = 什么都不做；容器里的物品要"双击"才进背包（见 _on_item_double_clicked）
	if not handled and not moved:
		pass
	_end_drag()
	_refresh()


func _end_drag() -> void:
	_drag_payload = null
	_drag_source = null
	if _drag_ghost != null:
		_drag_ghost.visible = false
	for view: GridGridView in _views:
		if is_instance_valid(view):
			view.set_dragging_uid(-1)


## 松手落点的分发：看清是"从哪个网格拖到哪个网格"。返回是否处理成功。
func _apply_drop(view: GridGridView, payload: DragPayload, origin: Vector2i) -> bool:
	var def: Dictionary = LootCatalog.item_def(payload.def_id)
	var def_name: String = String(def.get("name", payload.def_id))
	var suffix: String = "（已旋转）" if payload.rotated else ""
	if view == _backpack_view and payload.source == "backpack":
		var plan: Dictionary = _inventory.plan_drop(_backpack, payload.uid, payload.def_id, origin.x, origin.y, payload.rotated)
		if plan.is_empty():
			return false
		send_command(MoveBackpackItemCommand.new(payload.uid, origin.x, origin.y, payload.rotated))
		if String(plan.get("kind", "")) == "swap":
			_set_log("交换：%s ↔ %s%s" % [def_name, _swapped_names(_backpack, plan), suffix])
		else:
			_set_log("移动：%s → (%d,%d)%s" % [def_name, origin.x, origin.y, suffix])
		return true
	if view == _stash_grid and payload.source == "backpack":
		var spot: Vector2i = _inventory.find_free_spot(_stash, payload.def_id)
		if spot.x < 0:
			spot = _inventory.find_free_spot(_stash, payload.def_id, -1, true)
		if spot.x < 0:
			_set_log("仓库放不下【%s】：仓库满了。" % def_name)
			return false
		send_command(StoreItemCommand.new(payload.uid))
		_set_log("存入仓库：%s → 仓库 (%d,%d)" % [def_name, spot.x, spot.y])
		return true
	if view == _stash_grid and payload.source == "stash":
		var plan: Dictionary = _inventory.plan_drop(_stash, payload.uid, payload.def_id, origin.x, origin.y, payload.rotated)
		if plan.is_empty():
			return false
		send_command(MoveStashItemCommand.new(payload.uid, origin.x, origin.y, payload.rotated))
		if String(plan.get("kind", "")) == "swap":
			_set_log("交换（仓库）：%s ↔ %s%s" % [def_name, _swapped_names(_stash, plan), suffix])
		else:
			_set_log("移动（仓库）：%s → (%d,%d)%s" % [def_name, origin.x, origin.y, suffix])
		return true
	if view == _backpack_view and payload.source == "stash":
		send_command(TakeFromStashCommand.new(payload.uid, origin.x, origin.y, payload.rotated))
		_set_log("从仓库取出：%s → 背包 (%d,%d)%s" % [def_name, origin.x, origin.y, suffix])
		return true
	if view == _backpack_view and payload.source == "loot":
		var active_id: int = int(_loot.active_container_id.get_value())
		send_command(PickupLootCommand.new(active_id, payload.uid, origin.x, origin.y, payload.rotated))
		_set_log("从容器格子取出：%s → 背包 (%d,%d)%s" % [def_name, origin.x, origin.y, suffix])
		return true
	return false


## 双击容器格子里的物品 → 自动放进背包。
func _on_item_double_clicked(payload: DragPayload, _mouse_global: Vector2, view: GridGridView) -> void:
	if view != _loot_grid:
		return
	if _drag_payload != null:
		_end_drag()
	_pickup_from_container(payload.uid)
	_refresh()


## 双击/从容器格子拖进背包时的自动落位拾取。
func _pickup_from_container(uid: int) -> void:
	var active_id: int = int(_loot.active_container_id.get_value())
	if active_id < 0:
		return
	var def_id: String = ""
	for item: Dictionary in _loot.get_loot(active_id):
		if int(item.get("uid", 0)) == uid:
			def_id = String(item.get("def_id", ""))
			break
	if def_id == "":
		return
	var def: Dictionary = LootCatalog.item_def(def_id)
	var spot: Vector2i = _inventory.find_free_spot(_backpack, def_id)
	if spot.x < 0:
		spot = _inventory.find_free_spot(_backpack, def_id, -1, true)
	if spot.x < 0:
		_set_log("背包放不下【%s】：没有合适的空位，先整理或把物品拖进仓库。" % String(def.get("name", def_id)))
		return
	send_command(PickupLootCommand.new(active_id, uid))
	_set_log("放进背包：%s → (%d,%d)。" % [String(def.get("name", def_id)), spot.x, spot.y])


# ---------------------------------------------------------------- 刷新界面

func _on_model_changed(_value: int) -> void:
	_refresh()


func _refresh() -> void:
	_turn_label.text = "回合：%d" % _loot.turns_used
	_refresh_slot_status()
	_refresh_loot_area()
	_backpack_view.set_state(_backpack.get_items())
	_stash_grid.set_state(_stash.get_items())

	var summary: Dictionary = send_query(BackpackSummaryQuery.new())
	_summary_label.text = "已用 %d / %d 格 · 物品 %d 件 · 总价值 %d" % [
		int(summary.get("used_cells", 0)),
		int(summary.get("capacity_cells", 0)),
		int(summary.get("item_count", 0)),
		int(summary.get("total_value", 0)),
	]


## 左侧搜索区：没点容器时什么都不显示；搜索中显示转圈；搜完显示格子（占格与背包一致）。
func _refresh_loot_area() -> void:
	var active_id: int = int(_loot.active_container_id.get_value())
	var active: Dictionary = _loot.get_active_container()
	if active.is_empty():
		_tier_status.text = "点上方容器：先转圈，转完显示物品格子"
		# 不点容器：容器弹窗整体不出现（弹窗与背包窗口是各自独立的两个界面）
		_container_popup.visible = false
		_ring_center.visible = false
		_loot_title.visible = false
		_loot_grid.visible = false
		if not _search_timer.is_stopped():
			_search_timer.stop()
		return
	_container_popup.visible = true

	var tier: String = String(active.get("tier", ""))
	var container: Dictionary = LootCatalog.container_def(tier)
	var container_name: String = String(container.get("name", tier))
	var done: int = int(active.get("done", 0))
	var total: int = int(active.get("total", 0))
	var searched: bool = bool(active.get("searched", false))
	var searching: bool = _loot.is_searching(active_id)

	if searching:
		_tier_status.text = "当前容器：%s · 搜索中 %d / %d" % [container_name, done, total]
		_ring_center.visible = true
		_ring.set_progress(tier, done, total, true)
		_loot_title.visible = false
		_loot_grid.visible = false
		if _search_timer.is_stopped():
			_search_timer.start()
		return

	if not _search_timer.is_stopped():
		_search_timer.stop()
	_ring_center.visible = false
	_ring.set_progress(tier, done, total, false)
	var loot: Array[Dictionary] = _loot.get_loot(active_id)
	if searched:
		_tier_status.text = "当前容器：%s · 已搜完 %d / %d" % [container_name, done, total]
		_loot_title.visible = true
		# 拿完东西也照样显示 6×4 网格（空网格），不再用纯文字代替
		_loot_grid.visible = true
		_loot_grid.set_state(loot)
		if loot.is_empty():
			_loot_title.text = "【%s】已搜完：物品已全部取走" % container_name
		else:
			_loot_title.text = "【%s】物品 %d 件（双击放进背包，或拖到背包格子）" % [container_name, loot.size()]
	else:
		_tier_status.text = "点上方容器：先转圈，转完显示物品格子"
		_container_popup.visible = false
		_loot_title.visible = false
		_loot_grid.visible = false


func _refresh_slot_status() -> void:
	for slot: ContainerSlot in _slots:
		if not is_instance_valid(slot):
			continue
		var container: Dictionary = _loot.get_container(slot.container_id)
		if container.is_empty():
			slot.set_status("—")
		elif bool(container.get("searched", false)):
			slot.set_status("已搜完 %d/%d" % [int(container.get("done", 0)), int(container.get("total", 0))])
		elif int(container.get("done", 0)) > 0:
			slot.set_status("搜索中 %d/%d" % [int(container.get("done", 0)), int(container.get("total", 0))])
		else:
			slot.set_status("未搜索")


# ---------------------------------------------------------------- 交互

func _container_label(container_id: int) -> String:
	var container: Dictionary = _loot.get_container(container_id)
	if container.is_empty():
		return "容器 #%d" % container_id
	return String(LootCatalog.container_def(String(container.get("tier", ""))).get("name", "容器"))


func _on_container_opened(container_id: int) -> void:
	var before: Dictionary = _loot.get_container(container_id)
	if before.is_empty():
		return
	var was_searched: bool = bool(before.get("searched", false))
	var total: int = int(before.get("total", 0))
	send_command(OpenContainerCommand.new(container_id))
	if was_searched:
		_set_log("【%s】已经搜完了：直接显示它的物品格子，不消耗回合。" % _container_label(container_id))
	else:
		_set_log("打开【%s】：先转圈，%d 回合，每 %0.2f 秒自动推进 1 回合。" % [_container_label(container_id), total, _search_timer.wait_time])


func _on_search_timer_timeout() -> void:
	var id: int = int(_loot.active_container_id.get_value())
	if _loot.is_searching(id):
		send_command(SearchTurnCommand.new())


func _on_store_all_pressed() -> void:
	var items: Array[Dictionary] = _backpack.get_items()
	if items.is_empty():
		_set_log("背包是空的。")
		return
	var before: int = _stash.item_count()
	for item: Dictionary in items:
		send_command(StoreItemCommand.new(int(item.get("uid", 0))))
	var stored: int = _stash.item_count() - before
	_refresh()
	if stored < items.size():
		_set_log("已存入仓库 %d 件；仓库放不下，还有 %d 件留在背包。" % [stored, items.size() - stored])
	else:
		_set_log("背包里的 %d 件物品已全部存入仓库。" % stored)


func _on_battle_pressed() -> void:
	send_command(EnterBattleCommand.new())


func _on_reset_pressed() -> void:
	if _drag_payload != null:
		_end_drag()
	send_command(ResetRunCommand.new())
	_refresh()
	_set_log("演示已重置：所有容器回到未搜索，背包与仓库清空。")


func _on_search_progressed(event: SearchProgressedEvent) -> void:
	if event.completed:
		_set_log("【%s】转圈完成：%d / %d 回合，显示物品格子。" % [_container_label(event.container_id), event.done, event.total])
	else:
		_set_log("【%s】搜索中… %d / %d 回合" % [_container_label(event.container_id), event.done, event.total])


func _on_loot_found(event: LootFoundEvent) -> void:
	_set_log("从【%s】搜出 %d 件物品：双击进背包，或拖到背包格子。" % [_container_label(event.container_id), event.count])


func _set_log(text: String) -> void:
	if _log_label != null:
		_log_label.text = text
