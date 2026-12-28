extends GxControllerNode
## 搜刮 / 背包 / 仓库 演示界面。
## 节点占位全部在 scenes/main.tscn（可在编辑器里调大小与位置）；本脚本只做
## 读状态、bind、register_event、send_command / send_query，以及把拖拽结果翻译成命令。

const TIERS := ["white", "green", "blue", "purple", "gold"]

@onready var _root: Control = %Root
@onready var _turn_label: Label = %TurnLabel
@onready var _reset_button: Button = %ResetButton
@onready var _tier_status: Label = %TierStatus
@onready var _ring: SearchRingView = %SearchRing
@onready var _loot_list: VBoxContainer = %LootList
@onready var _backpack_view: BackpackView = %BackpackGrid
@onready var _summary_label: Label = %SummaryLabel
@onready var _store_all_button: Button = %StoreAllButton
@onready var _stash_panel: StashDropZone = %StashPanel
@onready var _stash_list: VBoxContainer = %StashList
@onready var _log_label: Label = %LogLabel
@onready var _search_timer: Timer = %SearchTimer
@onready var _tier_buttons: Dictionary = {
	"white": %TierWhite,
	"green": %TierGreen,
	"blue": %TierBlue,
	"purple": %TierPurple,
	"gold": %TierGold,
}

var _backpack: BackpackModel
var _stash: StashModel
var _loot: LootModel
var _inventory: InventorySystem


func _on_controller_ready() -> void:
	_backpack = get_model(BackpackModel) as BackpackModel
	_stash = get_model(StashModel) as StashModel
	_loot = get_model(LootModel) as LootModel
	_inventory = get_system(InventorySystem) as InventorySystem
	if _backpack == null or _stash == null or _loot == null or _inventory == null:
		push_error("Main: architecture is missing inventory models/systems")
		return
	_root.theme = _make_theme()
	for tier: String in TIERS:
		var container: Dictionary = LootCatalog.container_def(tier)
		var button: Button = _tier_buttons[tier] as Button
		button.text = "%s %d" % [LootCatalog.tier_name(tier), int(container.get("turns", 0))]
		button.tooltip_text = "%s：%d 回合搜满（开启后自动推进回合）" % [String(container.get("name", "")), int(container.get("turns", 0))]
		button.add_theme_color_override("font_color", LootCatalog.tier_color(tier))
		button.pressed.connect(_on_tier_pressed.bind(tier))
	_reset_button.pressed.connect(_on_reset_pressed)
	_store_all_button.pressed.connect(_on_store_all_pressed)
	_search_timer.timeout.connect(_on_search_timer_timeout)
	_backpack_view.can_place = Callable(self, "_can_place")
	_backpack_view.item_dropped.connect(_on_backpack_item_dropped)
	_stash_panel.stash_drop_requested.connect(_on_stash_drop_requested)
	bind(_backpack.revision, _on_model_changed)
	bind(_stash.revision, _on_model_changed)
	bind(_loot.revision, _on_model_changed)
	register_event(SearchProgressedEvent, _on_search_progressed)
	register_event(LootFoundEvent, _on_loot_found)
	_refresh()
	_set_log("点容器等级即开始搜索，回合自动推进；背包里拖拽移动、拖拽中按 R 旋转；把背包物品拖进右侧仓库即存入，仓库物品拖到背包格子即取出。")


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

	# 搜索自动推进：还有进度时确保计时器在跑，搜满或重置就停。
	var searching: bool = _loot.is_searching() and not _loot.is_search_complete()
	if searching:
		if _search_timer.is_stopped():
			_search_timer.start()
	elif not _search_timer.is_stopped():
		_search_timer.stop()

	_refresh_loot_list()
	_backpack_view.set_state(_backpack.get_items())

	var summary: Dictionary = send_query(BackpackSummaryQuery.new())
	_summary_label.text = "已用 %d / %d 格 · 物品 %d 件 · 总价值 %d" % [
		int(summary.get("used_cells", 0)),
		int(summary.get("capacity_cells", 0)),
		int(summary.get("item_count", 0)),
		int(summary.get("total_value", 0)),
	]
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
		var def_id: String = String(item.get("def_id", ""))
		var def: Dictionary = LootCatalog.item_def(def_id)
		if def.is_empty():
			continue
		var tier: String = String(def.get("tier", ""))
		var button := Button.new()
		button.text = " %s %s（%d×%d · 价值 %d）" % [
			LootCatalog.tier_name(tier),
			String(def.get("name", "")),
			int(def.get("w", 0)),
			int(def.get("h", 0)),
			int(def.get("value", 0)),
		]
		button.icon = ItemIcons.texture(def_id)
		button.expand_icon = false
		button.add_theme_constant_override("icon_max_width", 24)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_color_override("font_color", LootCatalog.tier_color(tier))
		button.pressed.connect(_on_loot_pressed.bind(i))
		_loot_list.add_child(button)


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

func _on_tier_pressed(tier: String) -> void:
	send_command(StartSearchCommand.new(tier))
	var container: Dictionary = LootCatalog.container_def(tier)
	_set_log("开始搜索【%s】：%d 回合，每 %0.2f 秒自动推进 1 回合。" % [
		String(container.get("name", tier)), _loot.search_total, _search_timer.wait_time,
	])


func _on_search_timer_timeout() -> void:
	if _loot.is_searching() and not _loot.is_search_complete():
		send_command(SearchTurnCommand.new())


func _on_loot_pressed(index: int) -> void:
	var pending: Array[Dictionary] = _loot.get_pending()
	if index < 0 or index >= pending.size():
		return
	var def_id: String = String(pending[index].get("def_id", ""))
	var def: Dictionary = LootCatalog.item_def(def_id)
	var spot: Vector2i = _inventory.find_free_spot(_backpack, def_id)
	if spot.x < 0:
		spot = _inventory.find_free_spot(_backpack, def_id, -1, true)
	if spot.x < 0:
		_set_log("背包放不下【%s】：没有合适的空位，先整理或拖进仓库。" % String(def.get("name", def_id)))
		return
	send_command(PickupLootCommand.new(index))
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
