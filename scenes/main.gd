extends GxControllerNode
## 搜刮 / 背包 / 仓库 演示界面。
## 流程：点容器 → 先显示转圈（搜索环，自动推进回合）→ 搜完显示该容器自己的物品格子（LootGrid）。
## 节点占位全部在 scenes/main.tscn（容器是 ContainerSlot 占位场景实例），本脚本只做
## 读状态、bind、register_event、send_command / send_query，以及把拖拽结果翻译成命令。

@onready var _root: Control = %Root
@onready var _turn_label: Label = %TurnLabel
@onready var _reset_button: Button = %ResetButton
@onready var _containers_flow: HFlowContainer = %ContainersFlow
@onready var _tier_status: Label = %TierStatus
@onready var _ring_center: CenterContainer = %RingCenter
@onready var _ring: SearchRingView = %SearchRing
@onready var _loot_title: Label = %LootTitle
@onready var _loot_grid: LootGridView = %LootGrid
@onready var _backpack_view: BackpackView = %BackpackGrid
@onready var _summary_label: Label = %SummaryLabel
@onready var _store_all_button: Button = %StoreAllButton
@onready var _stash_panel: StashDropZone = %StashPanel
@onready var _stash_list: VBoxContainer = %StashList
@onready var _log_label: Label = %LogLabel
@onready var _search_timer: Timer = %SearchTimer

var _backpack: BackpackModel
var _stash: StashModel
var _loot: LootModel
var _inventory: InventorySystem
var _slots: Array[ContainerSlot] = []


func _on_controller_ready() -> void:
	_backpack = get_model(BackpackModel) as BackpackModel
	_stash = get_model(StashModel) as StashModel
	_loot = get_model(LootModel) as LootModel
	_inventory = get_system(InventorySystem) as InventorySystem
	if _backpack == null or _stash == null or _loot == null or _inventory == null:
		push_error("Main: architecture is missing inventory models/systems")
		return
	_root.theme = _make_theme()
	if _containers_flow != null:
		for child: Node in _containers_flow.get_children():
			if child is ContainerSlot:
				var slot: ContainerSlot = child as ContainerSlot
				_slots.append(slot)
				slot.opened.connect(_on_container_opened)
				send_command(RegisterContainerCommand.new(slot.container_id, slot.tier))
	_reset_button.pressed.connect(_on_reset_pressed)
	_store_all_button.pressed.connect(_on_store_all_pressed)
	_search_timer.timeout.connect(_on_search_timer_timeout)
	_backpack_view.can_place = Callable(self, "_can_place")
	_backpack_view.item_dropped.connect(_on_backpack_item_dropped)
	_stash_panel.stash_drop_requested.connect(_on_stash_drop_requested)
	_loot_grid.loot_clicked.connect(_on_loot_grid_clicked)
	bind(_backpack.revision, _on_model_changed)
	bind(_stash.revision, _on_model_changed)
	bind(_loot.revision, _on_model_changed)
	register_event(SearchProgressedEvent, _on_search_progressed)
	register_event(LootFoundEvent, _on_loot_found)
	_refresh()
	_set_log("点上方任意容器：先转圈（回合自动推进），转完显示它自己的物品格子；格子里的物品点一下或拖到背包格子即可带走。已搜完的容器再点只看格子、不扣回合。")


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


# ---------------------------------------------------------------- 刷新界面

func _on_model_changed(_value: int) -> void:
	_refresh()


func _refresh() -> void:
	_turn_label.text = "回合：%d" % _loot.turns_used
	_refresh_slot_status()
	_refresh_loot_area()
	_backpack_view.set_state(_backpack.get_items())

	var summary: Dictionary = send_query(BackpackSummaryQuery.new())
	_summary_label.text = "已用 %d / %d 格 · 物品 %d 件 · 总价值 %d" % [
		int(summary.get("used_cells", 0)),
		int(summary.get("capacity_cells", 0)),
		int(summary.get("item_count", 0)),
		int(summary.get("total_value", 0)),
	]
	_refresh_stash_list()


## 左侧搜索区：没点容器时什么都不显示；搜索中显示转圈；搜完显示格子。
func _refresh_loot_area() -> void:
	var active_id: int = int(_loot.active_container_id.get_value())
	var active: Dictionary = _loot.get_active_container()
	if active.is_empty():
		_tier_status.text = "点上方容器：先转圈，转完显示物品格子"
		_ring_center.visible = false
		_loot_title.visible = false
		_loot_grid.visible = false
		if not _search_timer.is_stopped():
			_search_timer.stop()
		return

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

	# 不在搜索中：停表。已搜完 → 显示格子；未开始/异常 → 隐藏
	if not _search_timer.is_stopped():
		_search_timer.stop()
	_ring_center.visible = false
	_ring.set_progress(tier, done, total, false)
	var loot: Array[Dictionary] = _loot.get_loot(active_id)
	if searched:
		_tier_status.text = "当前容器：%s · 已搜完 %d / %d" % [container_name, done, total]
		_loot_title.visible = true
		if loot.is_empty():
			_loot_title.text = "【%s】已搜完：物品已全部取走" % container_name
			_loot_grid.visible = false
		else:
			_loot_title.text = "【%s】物品 %d 件（点一下放进背包，或拖到背包格子）" % [container_name, loot.size()]
			_loot_grid.visible = true
			_loot_grid.set_loot(loot)
	else:
		_tier_status.text = "点上方容器：先转圈，转完显示物品格子"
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


func _clear_children(box: VBoxContainer) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _refresh_stash_list() -> void:
	_clear_children(_stash_list)
	var items: Array[Dictionary] = _stash.get_items()
	if items.is_empty():
		var empty := Label.new()
		empty.text = "（仓库是空的：把背包物品拖到这一栏）"
		empty.modulate = Color(0.60, 0.63, 0.70)
		_stash_list.add_child(empty)
		return
	for item: Dictionary in items:
		var def_id: String = String(item.get("def_id", ""))
		if LootCatalog.item_def(def_id).is_empty():
			continue
		var row := StashItemRow.new()
		row.setup(int(item.get("uid", 0)), def_id)
		row.backpack_dropped.connect(_on_stash_row_dropped)
		_stash_list.add_child(row)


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


## 容器物品格子被点了一下 → 自动放进背包（先不旋转，放不下再试旋转）。
func _on_loot_grid_clicked(index: int) -> void:
	var active_id: int = int(_loot.active_container_id.get_value())
	if active_id < 0:
		return
	var loot: Array[Dictionary] = _loot.get_loot(active_id)
	if index < 0 or index >= loot.size():
		return
	var def_id: String = String(loot[index].get("def_id", ""))
	var def: Dictionary = LootCatalog.item_def(def_id)
	var spot: Vector2i = _inventory.find_free_spot(_backpack, def_id)
	if spot.x < 0:
		spot = _inventory.find_free_spot(_backpack, def_id, -1, true)
	if spot.x < 0:
		_set_log("背包放不下【%s】：没有合适的空位，先整理或拖进仓库。" % String(def.get("name", def_id)))
		return
	send_command(PickupLootCommand.new(active_id, index))
	_set_log("放进背包：%s → (%d,%d)。" % [String(def.get("name", def_id)), spot.x, spot.y])


## BackpackView 的落点校验：把布尔问题转成 CanPlaceQuery（只读）。
func _can_place(def_id: String, x: int, y: int, ignore_uid: int, rotated: bool) -> bool:
	return bool(send_query(CanPlaceQuery.new(def_id, x, y, ignore_uid, rotated)))


func _on_backpack_item_dropped(payload: DragPayload, origin: Vector2i) -> void:
	var def: Dictionary = LootCatalog.item_def(payload.def_id)
	var suffix: String = "（已旋转）" if payload.rotated else ""
	if payload.source == "backpack":
		send_command(MoveBackpackItemCommand.new(payload.uid, origin.x, origin.y, payload.rotated))
		_set_log("移动：%s → (%d,%d)%s" % [String(def.get("name", payload.def_id)), origin.x, origin.y, suffix])
	elif payload.source == "stash":
		send_command(TakeFromStashCommand.new(payload.uid, origin.x, origin.y, payload.rotated))
		_set_log("从仓库取出：%s → 背包 (%d,%d)%s" % [String(def.get("name", payload.def_id)), origin.x, origin.y, suffix])
	elif payload.source == "loot":
		var active_id: int = int(_loot.active_container_id.get_value())
		var loot: Array[Dictionary] = _loot.get_loot(active_id)
		var index: int = -1
		for i: int in range(loot.size()):
			if int(loot[i].get("uid", 0)) == payload.uid:
				index = i
				break
		if index >= 0:
			send_command(PickupLootCommand.new(active_id, index, origin.x, origin.y, payload.rotated))
			_set_log("从容器取出：%s → 背包 (%d,%d)%s" % [String(def.get("name", payload.def_id)), origin.x, origin.y, suffix])
	_refresh()


func _on_stash_row_dropped(payload: DragPayload) -> void:
	_store_payload(payload)


func _on_stash_drop_requested(payload: DragPayload) -> void:
	_store_payload(payload)


func _store_payload(payload: DragPayload) -> void:
	if payload.source != "backpack":
		return
	var def: Dictionary = LootCatalog.item_def(payload.def_id)
	send_command(StoreItemCommand.new(payload.uid))
	_refresh()
	_set_log("存入仓库：%s。" % String(def.get("name", payload.def_id)))


func _on_store_all_pressed() -> void:
	var items: Array[Dictionary] = _backpack.get_items()
	if items.is_empty():
		_set_log("背包是空的。")
		return
	for item: Dictionary in items:
		send_command(StoreItemCommand.new(int(item.get("uid", 0))))
	_refresh()
	_set_log("背包里的 %d 件物品已全部存入仓库。" % items.size())


func _on_reset_pressed() -> void:
	send_command(ResetRunCommand.new())
	_refresh()
	_set_log("演示已重置：所有容器回到未搜索，背包与仓库清空。")


func _on_search_progressed(event: SearchProgressedEvent) -> void:
	if event.completed:
		_set_log("【%s】转圈完成：%d / %d 回合，显示物品格子。" % [_container_label(event.container_id), event.done, event.total])
	else:
		_set_log("【%s】搜索中… %d / %d 回合" % [_container_label(event.container_id), event.done, event.total])


func _on_loot_found(event: LootFoundEvent) -> void:
	_set_log("从【%s】搜出 %d 件物品，在格子里点一下或拖进背包。" % [_container_label(event.container_id), event.count])


func _set_log(text: String) -> void:
	if _log_label != null:
		_log_label.text = text
