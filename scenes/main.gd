extends GxControllerNode
## 搜刮 / 背包 / 仓库 演示界面。
## 表现层只做四件事：get_model|get_system、bind、register_event、send_command|send_query。
## 状态变更全部走 Command；view 只负责画和把点击抛上来。

const TIERS := ["white", "green", "blue", "purple", "gold"]

var _backpack: BackpackModel
var _stash: StashModel
var _loot: LootModel
var _inventory: InventorySystem

var _root: Control
var _turn_label: Label
var _tier_status: Label
var _ring: SearchRingView
var _search_button: Button
var _loot_list: VBoxContainer
var _backpack_view: BackpackView
var _summary_label: Label
var _store_button: Button
var _stash_list: VBoxContainer
var _log_label: Label
var _selected_uid := -1


func _on_controller_ready() -> void:
	_backpack = get_model(BackpackModel) as BackpackModel
	_stash = get_model(StashModel) as StashModel
	_loot = get_model(LootModel) as LootModel
	_inventory = get_system(InventorySystem) as InventorySystem
	if _backpack == null or _stash == null or _loot == null or _inventory == null:
		push_error("Main: architecture is missing inventory models/systems")
		return
	_build_ui()
	bind(_backpack.revision, _on_model_changed)
	bind(_stash.revision, _on_model_changed)
	bind(_loot.revision, _on_model_changed)
	register_event(SearchProgressedEvent, _on_search_progressed)
	register_event(LootFoundEvent, _on_loot_found)
	_refresh()
	_set_log("点左侧容器开始搜索；搜满后点物品放进背包；点背包物品选中，再点空格移动，或按「存入仓库」。")


# ---------------------------------------------------------------- 界面构建

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = _make_theme()
	add_child(_root)

	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.075, 0.10)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 14)
	_root.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var top := HBoxContainer.new()
	_turn_label = Label.new()
	top.add_child(_turn_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	var reset_button := Button.new()
	reset_button.text = "重置演示"
	reset_button.pressed.connect(_on_reset_pressed)
	top.add_child(reset_button)
	column.add_child(top)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	body.add_child(_build_search_panel())
	body.add_child(_build_backpack_panel())
	body.add_child(_build_stash_panel())

	_log_label = Label.new()
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_log_label)


func _build_search_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.custom_minimum_size = Vector2(300, 0)
	panel.add_theme_constant_override("separation", 8)

	var title := Label.new()
	title.text = "① 搜刮：点容器等级开始搜索"
	panel.add_child(title)

	var tier_row := HBoxContainer.new()
	tier_row.add_theme_constant_override("separation", 4)
	for tier: String in TIERS:
		var container: Dictionary = LootCatalog.container_def(tier)
		var button := Button.new()
		button.text = "%s %d" % [LootCatalog.tier_name(tier), int(container.get("turns", 0))]
		button.tooltip_text = "%s：%d 回合搜满" % [String(container.get("name", "")), int(container.get("turns", 0))]
		button.add_theme_color_override("font_color", LootCatalog.tier_color(tier))
		button.pressed.connect(_on_tier_pressed.bind(tier))
		tier_row.add_child(button)
	panel.add_child(tier_row)

	_tier_status = Label.new()
	panel.add_child(_tier_status)

	var ring_center := CenterContainer.new()
	ring_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ring = SearchRingView.new()
	ring_center.add_child(_ring)
	panel.add_child(ring_center)

	_search_button = Button.new()
	_search_button.text = "搜索 1 回合"
	_search_button.pressed.connect(_on_search_pressed)
	panel.add_child(_search_button)

	var loot_title := Label.new()
	loot_title.text = "搜到的物品（点一下放进背包）"
	panel.add_child(loot_title)

	_loot_list = VBoxContainer.new()
	_loot_list.add_theme_constant_override("separation", 4)
	panel.add_child(_loot_list)
	return panel


func _build_backpack_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 8)

	var title := Label.new()
	title.text = "② 背包 6×4（点物品选中，再点空格放下）"
	panel.add_child(title)

	_backpack_view = BackpackView.new()
	_backpack_view.item_clicked.connect(_on_item_clicked)
	_backpack_view.cell_clicked.connect(_on_cell_clicked)
	panel.add_child(_backpack_view)

	_summary_label = Label.new()
	panel.add_child(_summary_label)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	_store_button = Button.new()
	_store_button.text = "存入仓库（选中）"
	_store_button.pressed.connect(_on_store_pressed)
	actions.add_child(_store_button)
	var store_all := Button.new()
	store_all.text = "全部存入仓库"
	store_all.pressed.connect(_on_store_all_pressed)
	actions.add_child(store_all)
	panel.add_child(actions)
	return panel


func _build_stash_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.custom_minimum_size = Vector2(300, 0)
	panel.add_theme_constant_override("separation", 8)

	var title := Label.new()
	title.text = "③ 仓库（点物品 → 自动放进背包）"
	panel.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_stash_list = VBoxContainer.new()
	_stash_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stash_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_stash_list)
	panel.add_child(scroll)
	return panel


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
	var tier: String = String(_loot.container_tier.get_value())
	_turn_label.text = "回合：%d" % _loot.turns_used

	var container: Dictionary = LootCatalog.container_def(tier)
	if container.is_empty():
		_tier_status.text = "当前容器：未选择"
	else:
		_tier_status.text = "当前容器：%s（%d 回合）" % [String(container.get("name", "")), _loot.search_total]

	_ring.set_progress(tier, _loot.search_done, _loot.search_total)
	var can_search: bool = tier != "" and not _loot.is_search_complete()
	_search_button.disabled = not can_search
	if tier == "":
		_search_button.text = "先选一个容器"
	elif can_search:
		_search_button.text = "搜索 1 回合"
	else:
		_search_button.text = "搜索完成，选新容器"

	_refresh_loot_list()
	_backpack_view.set_state(_backpack.get_items(), _selected_uid)

	var summary: Dictionary = send_query(BackpackSummaryQuery.new())
	_summary_label.text = "已用 %d / %d 格 · 物品 %d 件 · 总价值 %d" % [
		int(summary.get("used_cells", 0)),
		int(summary.get("capacity_cells", 0)),
		int(summary.get("item_count", 0)),
		int(summary.get("total_value", 0)),
	]
	_store_button.disabled = _selected_uid < 0
	_refresh_stash_list()


func _clear_children(box: VBoxContainer) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _refresh_loot_list() -> void:
	_clear_children(_loot_list)
	var pending: Array[Dictionary] = _loot.get_pending()
	if pending.is_empty():
		var empty := Label.new()
		empty.text = "（还没有搜到东西）"
		empty.modulate = Color(0.60, 0.63, 0.70)
		_loot_list.add_child(empty)
		return
	for i: int in range(pending.size()):
		var item: Dictionary = pending[i]
		var def: Dictionary = LootCatalog.item_def(String(item.get("def_id", "")))
		if def.is_empty():
			continue
		var tier: String = String(def.get("tier", ""))
		var button := Button.new()
		button.text = "%s %s（%d×%d，价值 %d）" % [
			LootCatalog.tier_name(tier),
			String(def.get("name", "")),
			int(def.get("w", 0)),
			int(def.get("h", 0)),
			int(def.get("value", 0)),
		]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_color_override("font_color", LootCatalog.tier_color(tier))
		button.pressed.connect(_on_loot_pressed.bind(i))
		_loot_list.add_child(button)


func _refresh_stash_list() -> void:
	_clear_children(_stash_list)
	var items: Array[Dictionary] = _stash.get_items()
	if items.is_empty():
		var empty := Label.new()
		empty.text = "（仓库是空的：把背包里的物品存进来）"
		empty.modulate = Color(0.60, 0.63, 0.70)
		_stash_list.add_child(empty)
		return
	for item: Dictionary in items:
		var def: Dictionary = LootCatalog.item_def(String(item.get("def_id", "")))
		if def.is_empty():
			continue
		var tier: String = String(def.get("tier", ""))
		var uid: int = int(item.get("uid", 0))
		var button := Button.new()
		button.text = "■ %s %s（%d×%d）" % [
			LootCatalog.tier_name(tier),
			String(def.get("name", "")),
			int(def.get("w", 0)),
			int(def.get("h", 0)),
		]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_color_override("font_color", LootCatalog.tier_color(tier))
		button.pressed.connect(_on_stash_pressed.bind(uid))
		_stash_list.add_child(button)


# ---------------------------------------------------------------- 交互

func _on_tier_pressed(tier: String) -> void:
	_selected_uid = -1
	send_command(StartSearchCommand.new(tier))
	var container: Dictionary = LootCatalog.container_def(tier)
	_set_log("开始搜索【%s】：需要 %d 回合搜满（每搜索 1 次算 1 回合）。" % [String(container.get("name", tier)), _loot.search_total])


func _on_search_pressed() -> void:
	send_command(SearchTurnCommand.new())


func _on_loot_pressed(index: int) -> void:
	var pending: Array[Dictionary] = _loot.get_pending()
	if index < 0 or index >= pending.size():
		return
	var pending_item: Dictionary = pending[index]
	var def_id: String = String(pending_item.get("def_id", ""))
	var def: Dictionary = LootCatalog.item_def(def_id)
	var spot: Vector2i = _inventory.find_free_spot(_backpack, def_id)
	if spot.x < 0:
		_set_log("背包放不下【%s】：没有合适的空位，先整理背包或存进仓库。" % String(def.get("name", def_id)))
		return
	send_command(PickupLootCommand.new(index))
	_set_log("放进背包：%s（自动落在 (%d,%d)）。" % [String(def.get("name", def_id)), spot.x, spot.y])


func _on_item_clicked(uid: int) -> void:
	_selected_uid = -1 if _selected_uid == uid else uid
	_refresh()
	if _selected_uid >= 0:
		var item: Dictionary = _backpack.item_by_uid(_selected_uid)
		var def: Dictionary = LootCatalog.item_def(String(item.get("def_id", "")))
		_set_log("选中【%s】：点一个空格放下它，或按「存入仓库」。" % String(def.get("name", "")))


func _on_cell_clicked(cell: Vector2i) -> void:
	if _selected_uid < 0:
		return
	var item: Dictionary = _backpack.item_by_uid(_selected_uid)
	if item.is_empty():
		_selected_uid = -1
		return
	var def_id: String = String(item.get("def_id", ""))
	var allowed: bool = bool(send_query(CanPlaceQuery.new(def_id, cell.x, cell.y, _selected_uid)))
	if not allowed:
		_set_log("放不下：越界，或会压到别的物品。")
		return
	send_command(MoveBackpackItemCommand.new(_selected_uid, cell.x, cell.y))
	_selected_uid = -1
	_refresh()
	_set_log("已移动到 (%d,%d)。" % [cell.x, cell.y])


func _on_store_pressed() -> void:
	if _selected_uid < 0:
		return
	send_command(StoreItemCommand.new(_selected_uid))
	_selected_uid = -1
	_refresh()
	_set_log("已存入仓库。")


func _on_store_all_pressed() -> void:
	var items: Array[Dictionary] = _backpack.get_items()
	if items.is_empty():
		_set_log("背包是空的。")
		return
	for item: Dictionary in items:
		send_command(StoreItemCommand.new(int(item.get("uid", 0))))
	_selected_uid = -1
	_refresh()
	_set_log("背包里的 %d 件物品已全部存入仓库。" % items.size())


func _on_stash_pressed(uid: int) -> void:
	var def_id: String = ""
	for item: Dictionary in _stash.get_items():
		if int(item.get("uid", 0)) == uid:
			def_id = String(item.get("def_id", ""))
			break
	if def_id == "":
		return
	var def: Dictionary = LootCatalog.item_def(def_id)
	var spot: Vector2i = _inventory.find_free_spot(_backpack, def_id)
	if spot.x < 0:
		_set_log("背包放不下【%s】：没有合适的空位。" % String(def.get("name", def_id)))
		return
	send_command(TakeFromStashCommand.new(uid))
	_set_log("从仓库取出：%s → 背包 (%d,%d)。" % [String(def.get("name", def_id)), spot.x, spot.y])


func _on_reset_pressed() -> void:
	_selected_uid = -1
	send_command(ResetRunCommand.new())
	_refresh()
	_set_log("演示已重置。")


func _on_search_progressed(event: SearchProgressedEvent) -> void:
	if event.completed:
		_set_log("搜索完成【%s】：%d / %d 回合。" % [LootCatalog.tier_name(event.tier), event.done, event.total])
	else:
		_set_log("搜索中… %d / %d 回合（容器：%s）" % [event.done, event.total, LootCatalog.tier_name(event.tier)])


func _on_loot_found(event: LootFoundEvent) -> void:
	_set_log("从【%s】搜出 %d 件物品，点清单里的条目放进背包。" % [LootCatalog.tier_name(event.tier), event.count])


func _set_log(text: String) -> void:
	if _log_label != null:
		_log_label.text = text
