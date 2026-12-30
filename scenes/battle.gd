extends GxControllerNode
## 局内只常驻场地。M 查看探索和详细状态；Esc 管理出击。
## 行动命令结束后刷新，避免铺大地图时每写入一个格子都重建预览。
const WINDOW_TIME := 0.7
const DECISION := preload("res://scenes/ui/decision_panel.tscn")
const PAUSE_PANEL_SCENE := preload("res://scenes/ui/pause_panel.tscn")
const INVENTORY_PANEL_SCENE := preload("res://scenes/ui/inventory_panel.tscn")
const DIALOGUE_LAYER_SCENE := preload("res://scenes/ui/dialogue_layer.tscn")
const PHONE_LAYER_SCENE := preload("res://scenes/ui/phone_layer.tscn")
const RaidHud := preload("res://scenes/ui/raid_hud.gd")
const QuestReadout := preload("res://scenes/ui/raid_hud_quests.gd")
const CHEST_REVEAL_BASE_DURATION := 0.35
const CHEST_REVEAL_PER_SPIN := 0.22

@export_group("操作音效")
@export var sfx_search: AudioStream
@export var sfx_warn: AudioStream
@export var sfx_strike: AudioStream
@export var sfx_match: AudioStream
@export var sfx_extract: AudioStream
@export var sfx_fail: AudioStream

@onready var _root: Control = %Root
@onready var _board: BattleBoardView = %Board
@onready var _hp_label: Label = %HpLabel
@onready var _energy_label: Label = %EnergyLabel
@onready var _weapon_label: Label = %WeaponLabel
@onready var _loadout_label: Label = %LoadoutLabel
@onready var _turn_label: Label = %TurnLabel
@onready var _hud: RaidHud = %Hud
@onready var _hud_quick_bar: QuickBar = %HudQuickBar
@onready var _atlas: Control = %Atlas
@onready var _chest_panel: PanelContainer = %ChestPanel
@onready var _chest_title: Label = %ChestTitle
@onready var _chest_ring_center: CenterContainer = %ChestRingCenter
@onready var _chest_ring: SearchRingView = %ChestRing
@onready var _chest_grid: GridGridView = %ChestGrid
@onready var _chest_close_button: Button = %ChestCloseButton
@onready var _chest_status: Label = %ChestStatus
@onready var _backpack_window: PanelContainer = %ChestBackpackWindow
@onready var _backpack_view: GridGridView = %BackpackGrid
@onready var _backpack_summary: Label = %BackpackSummary
@onready var _chest_timer: Timer = %ChestSearchTimer
## 自动撤离读条计时器（v1.1）：站在开放的撤离点上自动每拍推进 1 回合，不用手动按键（节奏同宝箱搜索 0.45s）。
@onready var _extract_timer: Timer = %ExtractTimer

var _model: BattleModel
var _system: BattleSystem
var _operations: OperationsModel
var _quests := QuestReadout.new()
var _loot: LootModel
var _backpack: BackpackModel
var _vault: VaultModel
var _rig: RigModel
var _inventory: InventorySystem
var _views: Array[GridGridView] = []
var _drag: GridDragController = null
## 局内背包面板（Tab）：独立场景挂到 Root 下；装备槽 / 背包 / 安全箱视图都并入同一个拖拽控制器。
var _inv_panel: InventoryPanel = null
var _inv_backpack_view: GridGridView = null
var _inv_vault_view: GridGridView = null
var _inv_equip_views: Array[GridGridView] = []
var _inventory_open: bool = false
## 面板反馈统一走右上角短消息，空串忽略。
var _inv_notice: String = "":
	set(value):
		if value != "":
			_show_battle_toast(value)
var _toast: BattleToast = null
## 电影化对话（v1.2）：DialogueModel 存会话状态；DialogueLayer 是挂在 Root 下的纯视图。
var _dialogue: DialogueModel = null
var _dialogue_system: DialogueSystem = null
var _dialogue_layer: DialogueLayer = null
var _dialogue_open: bool = false
## 左侧电话层：接通/通讯录时锁定其它输入并停表（0 回合）。
var _phone: PhoneModel = null
var _phone_system: PhoneSystem = null
var _phone_layer: PhoneLayer = null
var _phone_open: bool = false
var _phone_notice: String = ""
var _phone_pump_cd: float = 0.0
## 元素选格模式（v1.3）：按快捷栏键选中的元素道具（冷凝罐 / 燃素罐）不立即使用，先在棋盘上选目标格：
## WASD / 方向键移光标、F / Enter / 鼠标左键确认、Esc / 鼠标右键取消（取消 0 回合不扣物品；确认才扣物品并耗 1 回合）。
var _targeting: bool = false
var _target_slot: int = -1
var _target_tool: String = ""
var _target_cursor: Vector2i = Vector2i.ZERO
var _target_cells: Array[Vector2i] = []
var _logs: Array[String] = []
var _busy: bool = false
var _reported := false
var _next_action := "main"

var _window_active: bool = false
var _window_done: bool = false
var _window_remaining: float = 0.0
var _window_move: Vector2i = Vector2i.ZERO
## 本窗口红区（来自 intent.cells）：按空格弹反前要先确认玩家此刻站在红区内。
var _window_cells: Array[Vector2i] = []
## 窗口里是否按了空格弹反。
var _window_parry: bool = false

# 暂停面板
var _pause_open: bool = false

# 死亡宝箱面板（战斗中按 E 打开最近的一个宝箱容器）
var _chest_open: bool = false
var _chest_container_id: int = -1
# 宝箱面板底部那行状态的临时提示（拖拽/拿取/放不进的结果），空串=显示默认状态
var _chest_notice: String = ""
# 搜索完成后的逐件鉴定（纯表现，不发送命令、不推进回合）。
var _chest_reveal_container_id: int = -1
var _chest_reveal_queue: Array[int] = []
var _chest_reveal_hidden: Dictionary = {}
var _chest_reveal_loading_uid: int = -1
var _chest_reveal_elapsed: float = 0.0
var _chest_reveal_duration: float = 0.0
var _chest_reveal_grid_container_id: int = -1
var _chest_revealed_containers: Dictionary = {}

# 受击反馈：对 player_hp 做前后差分，掉血震屏+红色数字，回血绿色数字。
# 只读 Model 算差异，驱动 _board 的纯表现层效果，不写任何状态。
# （敌人伤害/击杀/挥空的弹窗与攻击动效由 AttackResolvedEvent 驱动，不在这里差分。）
var _last_player_hp: int = -1
## 副本入口路径 → 子关卡标题缓存（HUD 提示用，避免每次刷新都读资源）。
var _portal_titles: Dictionary = {}


var _settings: SettingsModel
## 快捷补给栏 4 个槽位的当前按键名（随设置改键刷新）。
var _supply_keys: PackedStringArray = PackedStringArray()


func _apply_prefs(_revision: int) -> void:
	var prefs := _settings.prefs.duplicate()
	prefs.search_key = _settings.key_name("交互")
	prefs.parry_key = _settings.key_name("弹反")
	_board.apply_options(prefs)
	%CloseMap.text = "收起    " + _settings.key_name("地图")
	_supply_keys = PackedStringArray()
	for action: String in SettingsModel.SUPPLY_ACTIONS:
		_supply_keys.append(_settings.key_name(action))
	%MapKeys.text = "%s  移动 / 借步    Shift + 方向  攻击    %s  弹反\n%s  交互 / 确认    %s  背包    %s  补给    Esc  取消 / 暂停" % [
		_direction_keys(), prefs.parry_key, prefs.search_key, _settings.key_name("背包"), " ".join(_supply_keys)]
	if _model != null and _model.width > 0:
		_on_model_changed(0)
	_refresh_hud_quickbar()


func _direction_keys() -> String:
	var names := PackedStringArray()
	for action: String in ["上", "左", "下", "右"]:
		names.append(_settings.key_name(action))
	return " ".join(names)


func _on_controller_ready() -> void:
	UICursor.apply_hand_cursor(self)
	_settings = get_model(SettingsModel) as SettingsModel
	bind(_settings.revision, _apply_prefs)
	_apply_prefs(0)
	_model = get_model(BattleModel) as BattleModel
	_system = get_system(BattleSystem) as BattleSystem
	_operations = get_model(OperationsModel) as OperationsModel
	bind(_operations.revision, _on_model_changed)
	_loot = get_model(LootModel) as LootModel
	_backpack = get_model(BackpackModel) as BackpackModel
	_vault = get_model(VaultModel) as VaultModel
	_rig = get_model(RigModel) as RigModel
	_inventory = get_system(InventorySystem) as InventorySystem
	_dialogue = get_model(DialogueModel) as DialogueModel
	_dialogue_system = get_system(DialogueSystem) as DialogueSystem
	if _model == null or _system == null or _backpack == null or _inventory == null or _vault == null or _rig == null:
		push_error("Battle: architecture is missing BattleModel/BattleSystem/BackpackModel/VaultModel/RigModel/InventorySystem")
		return
	if _dialogue == null or _dialogue_system == null:
		push_error("Battle: architecture is missing DialogueModel/DialogueSystem")
		return
	_dialogue_layer = DIALOGUE_LAYER_SCENE.instantiate() as DialogueLayer
	_root.add_child(_dialogue_layer)
	_dialogue_layer.option_chosen.connect(_dialogue_choose)
	_phone = get_model(PhoneModel) as PhoneModel
	_phone_system = get_system(PhoneSystem) as PhoneSystem
	if _phone != null and _phone_system != null:
		_phone_layer = PHONE_LAYER_SCENE.instantiate() as PhoneLayer
		_root.add_child(_phone_layer)
		_phone_layer.answer_requested.connect(_try_answer_phone)
		_phone_layer.option_chosen.connect(_phone_choose)
		_phone_layer.contact_chosen.connect(_phone_contact_chosen)
		_phone_layer.close_requested.connect(_phone_close)
	_inv_panel = INVENTORY_PANEL_SCENE.instantiate() as InventoryPanel
	_root.add_child(_inv_panel)
	_inv_backpack_view = _inv_panel.backpack_grid
	_inv_vault_view = _inv_panel.vault_grid
	_inv_equip_views = _inv_panel.equip_views.duplicate()
	_inv_panel.close_button.pressed.connect(_close_inventory)
	# 局内背包面板的 4 格快捷补给栏：点击已占用格 = 移出快捷栏（v1.3）
	_inv_panel.quick_bar.slot_clicked.connect(_on_quick_slot_clicked)
	# 右上短消息在背包面板之上；查地图时让出工单正文。
	_toast = BattleToast.new()
	_root.add_child(_toast)
	_atlas.visibility_changed.connect(func() -> void: _toast.modulate.a = 0.0 if _atlas.visible else 1.0)
	_views = [_backpack_view, _chest_grid, _inv_backpack_view, _inv_vault_view]
	_views.append_array(_inv_equip_views)
	_drag = GridDragController.new()
	_drag.setup(_root, _views, _apply_drop)
	for view: GridGridView in _views:
		view.item_pressed.connect(_drag.on_item_pressed.bind(view))
		view.item_double_clicked.connect(_on_item_double_clicked.bind(view))
	_backpack_view.can_drop_cross = _make_can_drop_cross("backpack")
	_backpack_view.can_drop_same = _make_can_same_drop(_backpack)
	_chest_grid.can_drop_cross = _make_can_drop_cross("loot")
	_chest_grid.can_drop_same = _make_chest_can_same_drop()
	# 局内背包面板：背包 ↔ 安全箱 / 装备槽；装备槽只接受背包里对应类型的装备（同类替换）
	_inv_backpack_view.can_drop_same = _make_can_same_drop(_backpack)
	_inv_backpack_view.can_drop_cross = _inv_between_for(_inv_backpack_view)
	_inv_backpack_view.accept_sources = PackedStringArray(["backpack", "vault", "weapon", "armor", "core", "pack"])
	_inv_vault_view.can_drop_same = _make_can_same_drop(_vault)
	_inv_vault_view.can_drop_cross = _inv_between_for(_inv_vault_view)
	_inv_vault_view.accept_sources = PackedStringArray(["vault", "backpack"])
	for socket_view: GridGridView in _inv_equip_views:
		socket_view.can_drop_same = func(_uid: int, _def_id: String, _x: int, _y: int, _rotated: bool) -> bool: return false
		socket_view.can_drop_cross = _inv_between_for(socket_view)
		socket_view.accept_sources = PackedStringArray([socket_view.source, "backpack"])
	%NextBox.pressed.connect(_next_box)
	%CloseMap.pressed.connect(_map_toggle)
	_chest_close_button.pressed.connect(_on_chest_close_pressed)
	_chest_timer.timeout.connect(_on_chest_search_tick)
	_extract_timer.timeout.connect(_on_extract_tick)
	bind(_model.revision, _on_model_changed)
	bind(_backpack.revision, _on_model_changed)
	bind(_vault.revision, _on_model_changed)
	bind(_rig.revision, _on_model_changed)
	if _dialogue != null:
		bind(_dialogue.revision, _on_model_changed)
	if _phone != null:
		bind(_phone.revision, _on_phone_changed)
	if _loot != null:
		bind(_loot.revision, _on_model_changed)
	register_event(DevicePulseEvent, _pulse)
	register_event(BattleLogEvent, _on_battle_log)
	register_event(MatchResolvedEvent, _on_match_resolved)
	register_event(AttackResolvedEvent, _on_attack_resolved)
	register_event(SearchProgressedEvent, _on_chest_progress)
	register_event(LootFoundEvent, _on_chest_loot_found)
	# 大厅选图（selected_room）永远是主图；active_room 可能还停在上一局失败的副本里，不能优先它
	if _model.selected_room != null:
		_board.room = _model.selected_room
	elif _model.active_room != null:
		_board.room = _model.active_room
	_start_raid()


func _start_raid() -> void:
	if _toast != null:
		_toast.clear_messages()
	_atlas.hide()
	_reported = false
	_next_action = "main"
	_last_player_hp = -1
	_portal_titles.clear()
	_close_chest()
	_close_inventory()
	if _dialogue != null and _dialogue.active:
		send_command(CloseDialogueCommand.new())
	_close_dialogue_ui()
	_cancel_targeting()
	_board.reset_view()
	# 初始出击 / 失败后「重新出击」：一定从大厅选的主图（selected_room）重开，不能沿用上一局切到副本的 _board.room
	if _model != null:
		var main_room: RaidRoom = _model.selected_room if _model.selected_room != null else _board.room
		if main_room != null and _board.room != main_room:
			_board.room = main_room
	if _board.room == null or not _board.room.problem().is_empty():
		var alert := DECISION.instantiate() as DecisionPanel
		alert.decided.connect(func(_yes: bool) -> void: send_command(ReturnToMainCommand.new()))
		alert.present("关卡配置有误", "请选择 Board 的 Room。" if _board.room == null else _board.room.problem(), "返回大厅", "")
		return
	send_command(SetupBattleCommand.new("demo_room", _board.room))
	_quests.begin_raid(_operations, _model)
	_resync_feedback_baseline()
	_refresh()


# ---------------------------------------------------------------- 刷新

var _pending_refresh := false


func _on_model_changed(_value: int) -> void:
	if not _pending_refresh:
		_pending_refresh = true
		_refresh_if_pending.call_deferred()


func _refresh_if_pending() -> void:
	if _pending_refresh and is_inside_tree():
		_refresh()


func _map_toggle() -> void:
	if _busy or _reported or _chest_open or _pause_open or _inventory_open or _dialogue_open or _targeting or _phone_ui_locking() or _model.phase != "player":
		return
	_atlas.visible = not _atlas.visible
	if _atlas.visible:
		%FieldNotes.scroll_vertical = 0
		%Chart.configure(_board.room, _model)
		_refresh()


## 当前区域标签：区域名（+ 有群落时「区域名 · 群落名」）。
func _area_label() -> String:
	var area_name: String = _board.room.area_at(_model.player_pos)
	var biome_name: String = BiomeCatalog.name_of(_board.room.biome_at(_model.player_pos))
	if biome_name == "":
		return area_name
	return "%s · %s" % [area_name, biome_name]


func _refresh() -> void:
	_pending_refresh = false
	if _model == null or not is_instance_valid(_board):
		return
	# 进 / 出副本时当前关卡（active_room）会换成子关卡或换回主图：棋盘跟着换 Room（区域名 / 群落 / 退出点都读它）
	if _model.active_room != null and _board.room != _model.active_room:
		_board.room = _model.active_room
	_handle_feedback_diff()
	_hp_label.text = "生命 %d / %d" % [_model.player_hp, _model.player_max_hp]
	_energy_label.text = "能量 %d / %d" % [_model.energy, BattleModel.ENERGY_MAX]
	if _model.equipped_color == "":
		_weapon_label.text = "武器：无"
	else:
		var weapon: Dictionary = BattleCatalog.weapon(_model.equipped_color)
		_weapon_label.text = "武器：%s ⚡%d · %d伤" % [
			String(weapon.get("name", "")), int(weapon.get("cost", 0)), _model.weapon_damage(),
		]
	if _model.dodge_bonus_ready:
		_weapon_label.text += " ★闪避+50%"
	_loadout_label.text = _loadout_text()
	_loadout_label.visible = not _loadout_label.text.is_empty()
	var left := maxi(0, _model.turn_limit - _model.turn)
	_turn_label.text = "剩余 %d 回合  /  %s" % [left, _phase_text()]
	_turn_label.modulate = RaidHud.RED if left <= maxi(8, _model.exit_required + 5) else Color.WHITE
	# 撤离点被条件锁住时棋盘信标改画琥珀色 + 「锁」徽章（副本内 exit_cell 是返回信标，不算锁定）
	_board.exit_blocked = not _model.in_sub_room() and not _system.exit_unmet(_model).is_empty()
	_board.set_state(_model, _move_hints(), _attack_hints(), _match_previews())
	_refresh_chest_ui()
	_refresh_inventory_ui()
	_refresh_dialogue_ui()
	_refresh_phone_ui()
	_refresh_hud(left)
	_sync_targeting_board()
	_sync_extract_timer()


## 现场只留边角仪表，详细说明与地图读数共用来源。
func _refresh_hud(left: int) -> void:
	var room := _board.room
	var area := room.area_at(_model.player_pos)
	var region := _area_label()
	%AreaTitle.text = room.title if region == room.title else room.title + "   /   " + region
	var conditions := "%s · %s" % [WeatherCatalog.name_of(_model.weather), WeatherCatalog.desc_of(_model.weather)]
	var biome := BiomeCatalog.biome(room.biome_at(_model.player_pos))
	if not biome.is_empty():
		conditions += "\n" + String(biome.get("hint", ""))
	%Conditions.text = conditions
	var unmet := _system.exit_unmet(_model)
	if _model.in_sub_room():
		area = "副本 · " + area
		%ExitNotes.text = "独立时限 · 主图计时冻结\n%s  在信标返回主图" % _settings.key_name("交互")
	elif not unmet.is_empty():
		%ExitNotes.text = "信标锁定\n" + "\n".join(unmet)
	else:
		%ExitNotes.text = "驻留信标自动撤离  %d/%d" % [_model.exit_progress, _model.exit_required]
	var task := _quests.tracked(_operations, _model)
	%TaskTracker.visible = not task.is_empty()
	%FieldTaskTitle.text = task.get("title", "")
	%FieldTaskObjective.text = task.get("objective", "")
	for line: String in _quests.changes(_operations, _model):
		_toast.show_message(line, RaidHud.AMBER)
	_weapon_label.text += _status_suffix()
	var time_tip := "%s · %d/%d\n%s" % [_phase_text(), left, _model.turn_limit, %ExitNotes.text]
	_hud.refresh(_model, _settings, area, %AreaTitle.text + "\n" + conditions, _weapon_label.text,
		time_tip, task, _inventory.used_cells(_backpack), _backpack.width * _backpack.height)
	_refresh_hud_extract()
	_refresh_hud_quickbar()


## 交锋与选格优先，撤离独立于交互键，不把自动动作画成可按键。
func _refresh_hud_extract() -> void:
	var rows: Array[Dictionary] = []
	var free := not _busy and not _chest_open and _model.phase in ["player", "win"]
	_hud.visible = not (_dialogue_open or _inventory_open or _phone_ui_locking() or _reported)
	_hud_quick_bar.selected_slot = _target_slot if _targeting else -1
	if _window_active:
		var hit := _window_cells.has(_model.player_pos)
		var can_parry := hit and _model.energy >= BattleModel.PARRY_COST
		if can_parry:
			rows.append({"icon":"parry", "text":"弹反", "key":_settings.key_name("弹反"), "warn":true})
		if _model.borrow_available:
			rows.append({"icon":"step", "text":"借步", "key":_direction_keys(), "warn":hit})
		if rows.is_empty():
			rows.append({"icon":"danger" if hit else "wait", "text":"能量不足" if hit else "红区外", "warn":hit})
		_hud.set_prompts(rows, false, _window_remaining)
		return
	if _targeting:
		var valid := _target_cells.has(_target_cursor)
		var caption := "射程 %d · 确认" % _system.element_range(_model) if valid else "无效目标"
		rows.append({"icon":"return", "text":"取消", "key":"Esc"})
		rows.append({"icon":"aim", "text":caption, "tip":_targeting_hint(), "warn":not valid,
			"key":_settings.key_name("交互") if valid else ""})
	elif _model.in_raid() and _model.report.is_empty():
		if free:
			var action := _interaction_prompt()
			if not action.is_empty():
				rows.append(action)
		if not _model.in_sub_room() and _model.player_pos == _model.exit_cell and not _chest_open:
			var unmet := _system.exit_unmet(_model)
			if not unmet.is_empty():
				rows.append({"icon":"lock", "text":unmet[0], "tip":"\n".join(unmet), "warn":true})
			elif _model.phase == "player" or _model.exit_progress > 0:
				rows.append({"icon":"extract", "text":"撤离  %d/%d" % [_model.exit_progress, _model.exit_required],
					"fraction":float(_model.exit_progress) / maxi(1, _model.exit_required), "tip":%ExitNotes.text})
	_hud.set_prompts(rows, free and not _targeting and _model.phase == "player")


## 和 _input 的交互优先级一致。相邻的道具与副本入口只能提示走近，不显示交互键。
func _interaction_prompt() -> Dictionary:
	var key := _settings.key_name("交互")
	var pos := _model.player_pos
	if _model.in_sub_room() and pos == _model.exit_cell:
		return {"icon":"return", "text":"返回", "key":key, "tip":"返回主图"}
	var path := _model.sub_portal_target(pos)
	if not _model.in_sub_room() and not path.is_empty():
		return {"icon":"visit", "text":"进入", "key":key, "tip":_sub_portal_title(path)}
	var chest := _model.chest_near(pos, 1)
	if not chest.is_empty():
		var box := _loot.get_container(int(chest.container_id))
		var label := "打开" if box.get("searched", false) else "搜索"
		if not box.get("searched", false) and int(box.get("total", 0)) > 0:
			label += "  %d/%d" % [box.get("done", 0), box.total]
		return {"icon":"search", "text":label, "key":key}
	var talk := _neutral_prompt()
	if not talk.is_empty():
		return {"icon":"talk", "text":"交谈", "key":key, "tip":talk}
	if _model.in_sub_room():
		return {}
	if "quest_items" in _model:
		var items: Dictionary = _model.get("quest_items")
		for dir: Vector2i in BattleModel.DIRS4:
			var cell := pos + dir
			if items.has(cell) and _model.in_bounds(cell) and _model.known(cell):
				return {"icon":"collect", "text":String(items[cell]), "tip":"走到任务物品所在格"}
	var near := _near_sub_portal()
	if not near.is_empty():
		return {"icon":"visit", "text":_sub_portal_title(near), "tip":"站上入口后进入副本"}
	return {}


## 身边（相邻 1 格）有和平中立者时的交谈提示（查看不耗回合：站在旁边就能看到规则、余货；交易在对话选项里，仍花 1 回合）。
## 只读 Model，不写状态；没有中立者返回空字符串。
func _neutral_prompt() -> String:
	if _model == null or _model.phase != "player":
		return ""
	var neutral: Dictionary = _model.neutral_near(_model.player_pos, 1)
	if neutral.is_empty():
		return ""
	var def: Dictionary = NeutralCatalog.neutral(String(neutral.get("type", "")))
	if def.is_empty():
		return ""
	var trade: Dictionary = def.get("trade", {})
	var left: int = int(neutral.get("stock", 0)) - int(neutral.get("traded", 0))
	var nname: String = String(def.get("name", "中立者"))
	if trade.is_empty():
		return "%s 交谈  %s" % [_settings.key_name("交互"), nname]
	if left <= 0:
		return "%s 交谈  %s（货尽）" % [_settings.key_name("交互"), nname]
	return "%s 交谈  %s（余 %d）" % [_settings.key_name("交互"), nname, left]


## 副本入口路径 → 子关卡标题（缓存；读不到时回落「未知副本」）。
func _sub_portal_title(path: String) -> String:
	if _portal_titles.has(path):
		return String(_portal_titles[path])
	var room: RaidRoom = RoomLibrary.load_path(path)
	var title: String = room.title if room != null else "未知副本"
	_portal_titles[path] = title
	return title


## 与主角相邻（曼哈顿 1）的副本入口目标路径；没有返回 ""。
func _near_sub_portal() -> String:
	for d: Vector2i in BattleModel.DIRS4:
		var path: String = _model.sub_portal_target(_model.player_pos + d)
		if path != "":
			return path
	return ""




## HUD 与背包共用四槽数据。空栏仅在背包内保留，允许拖入补给。
func _quickbar_items() -> Array[Dictionary]:
	# 按下标 = 槽位返回 4 项（空槽 {}）；背包里已不存在的条目当作空槽。
	var slots: Array[Dictionary] = []
	if _model == null:
		return slots
	slots = _model.loadout_slots()
	for i: int in range(slots.size()):
		var entry: Dictionary = slots[i]
		if entry.is_empty():
			continue
		if _backpack != null and _backpack.item_by_uid(int(entry.get("uid", -1))).is_empty():
			slots[i] = {}
	return slots


func _quickbar_keys() -> PackedStringArray:
	if not _supply_keys.is_empty():
		return _supply_keys
	var keys := PackedStringArray()
	for action: String in SettingsModel.SUPPLY_ACTIONS:
		keys.append(_settings.key_name(action) if _settings != null else "?")
	return keys


## 底部常驻快捷补给栏（复用整备大厅的 QuickBar）：按当前 loadout 与改键显示 4 格消耗品。
func _refresh_hud_quickbar() -> void:
	if _hud_quick_bar == null or _model == null:
		return
	var items: Array[Dictionary] = _quickbar_items()
	_hud_quick_bar.set_loadout(items, _quickbar_keys())
	_hud_quick_bar.visible = items.any(func(item: Dictionary) -> bool: return not item.is_empty())


## 当前可走的相邻格（只在玩家回合 / 全灭后的胜利阶段给预览，供 _board 画绿色描边；死亡宝箱会挡掉）。
func _move_hints() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not _settings.prefs.hints or (_model.phase != "player" and _model.phase != "win"):
		return out
	for d: Vector2i in BattleModel.DIRS4:
		var target: Vector2i = _model.player_pos + d
		if _system.is_free_cell(_model, target):
			out.append(target)
	return out


## 预览可命中敌人的攻击方向，包括 Shift 定向攻击。
## （去重）。只在玩家回合画；没装备 / 能量不够就不画，避免预告一个打不出来的攻击。
func _attack_hints() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if _model.phase != "player" or _model.equipped_color == "":
		return out
	var weapon: Dictionary = BattleCatalog.weapon(_model.equipped_color)
	if weapon.is_empty() or _model.energy < int(weapon.get("cost", 0)):
		return out
	var seen: Dictionary = {}
	for d: Vector2i in BattleModel.DIRS4:
		var cells := _system.weapon_cells(_model, _model.equipped_color, _model.player_pos, d)
		var has_target := false
		for cell: Vector2i in cells:
			if not _model.enemy_at(cell).is_empty():
				has_target = true
				break
		if not has_target:
			continue
		for c: Vector2i in cells:
			if seen.has(c):
				continue
			seen[c] = true
			out.append(c)
	return out


## 四消预览：对每个可走的相邻格，若踩上去会触发四消，返回 {目标格: 主消颜色}（只取玩家回合；胜利阶段也能走，同样给预览）。
## 纯提示用，不写状态；棋盘上会用金框标出这些「一步可四消」的格子。
func _match_previews() -> Dictionary:
	var out: Dictionary = {}
	if not _settings.prefs.hints or (_model.phase != "player" and _model.phase != "win"):
		return out
	for d: Vector2i in BattleModel.DIRS4:
		var target: Vector2i = _model.player_pos + d
		if not _system.is_free_cell(_model, target):
			continue
		var matches: Dictionary = _system.find_player_matches(_model, target)
		if matches.is_empty():
			continue
		var best_color: String = ""
		var best_count: int = -1
		for color: String in BattleCatalog.COLOR_ORDER:
			if not matches.has(color):
				continue
			var cells: Array = matches[color]
			if cells.size() > best_count:
				best_count = cells.size()
				best_color = color
		out[target] = best_color
	return out


func _loadout_text() -> String:
	var slots: Array[Dictionary] = _model.loadout_slots()
	var parts: Array[String] = []
	for i: int in range(slots.size()):
		var entry: Dictionary = slots[i]
		if entry.is_empty():
			continue
		if _backpack.item_by_uid(int(entry.get("uid", -1))).is_empty():
			continue
		var def: Dictionary = LootCatalog.item_def(String(entry.get("def_id", "")))
		parts.append("%s.%s" % [_settings.key_name(String(SettingsModel.SUPPLY_ACTIONS[i])), String(def.get("name", "?"))])
	return "" if parts.is_empty() else "补给 " + "  ".join(parts)


## 受击反馈：对比上一次刷新的 HP，掉血=红色数字+震屏，回血（用补给）=绿色数字。
## 只读 Model，不写任何状态；第一次调用（_last_player_hp 还没初始化）不触发，避免
## 战斗重置时 HP 从上一局的残血跳回满血被误判成"回血"。
## 敌人身上的伤害数字/击杀/挥空由 AttackResolvedEvent 驱动（见 _on_attack_resolved）。
func _handle_feedback_diff() -> void:
	if _last_player_hp >= 0 and _model.player_hp != _last_player_hp:
		var delta: int = _model.player_hp - _last_player_hp
		if delta < 0:
			_board.spawn_popup(_model.player_pos, "-%d" % -delta, Color(1.0, 0.35, 0.35), 0.9, 24)
			_board.shake(5.0)
		else:
			_board.spawn_popup(_model.player_pos, "+%d" % delta, Color(0.4, 1.0, 0.55), 0.9, 22)
	_last_player_hp = _model.player_hp


## 每次（重新）布阵后把反馈基线和当前状态对齐，避免把"重置战斗/第一次进入"产生的
## HP 跳变误判成受击/回血特效。
func _resync_feedback_baseline() -> void:
	_last_player_hp = _model.player_hp


func _phase_text() -> String:
	match _model.phase:
		"player":
			return "你的回合"
		"enemy":
			return "敌方行动"
		"win":
			return "胜利"
		"extracted":
			return "已撤离"
		"lose":
			return "行动结束"
	return ""


## 玩家身上的负面状态摘要（HUD 武器行后缀）：例如「  ·  滞重 2」（状态名 + 剩余回合）。
func _status_suffix() -> String:
	if _model == null or _model.statuses.is_empty():
		return ""
	var parts: Array[String] = []
	for id: Variant in _model.statuses.keys():
		var turns: int = int(_model.statuses[id])
		if turns <= 0:
			continue
		var def: Dictionary = BattleCatalog.status(String(id))
		parts.append("%s %d" % [String(def.get("name", String(id))), turns])
	return "" if parts.is_empty() else "  ·  " + " / ".join(parts)


# ---------------------------------------------------------------- 输入

func _input(event: InputEvent) -> void:
	if UIManager.stack_size() > 0:
		if UIManager.get_top() is PausePanel and event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_close_pause()
		return
	if _model == null:
		return
	# 电话层输入分流：接通/通讯录全锁其余按键；响铃不挡走位，F / C 接听、安全时 Esc 忽略。
	if _phone != null and _phone_layer != null:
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
						_try_answer_phone()
						return
					if pcode == KEY_ESCAPE and not _atlas.visible and not _inventory_open and not _chest_open and not _targeting and not _pause_open and not _window_active:
						get_viewport().set_input_as_handled()
						_phone_close()
						return
				elif _phone.state == PhoneModel.STATE_IDLE and pcode == PhoneCatalog.PHONE_KEY and not _busy and not _window_active and (_model.phase == "player" or _model.phase == "win"):
					get_viewport().set_input_as_handled()
					_phone_notice = ""
					send_command(OpenPhoneDirectoryCommand.new("raid"))
					_refresh()
					return
	if _atlas.visible:
		if event is InputEventKey and event.pressed and not event.echo and _settings.translated(event.keycode) in [KEY_M, KEY_ESCAPE]:
			_map_toggle()
			get_viewport().set_input_as_handled()
		return
	# 0) 拖拽中：拖拽控制器优先消费（Esc 取消拖拽 / R 旋转 / 松开左键落点），期间不触发战斗按键
	if _drag != null and _drag.is_dragging():
		# 局内背包面板：拖消耗品松到 4 格快捷栏某格 = 装到该格（0 回合）
		if _try_quickbar_drop(event):
			return
		if _drag.handle_input(event):
			if not _drag.is_dragging():
				_refresh()
		return
	# 0.4) 元素选格模式（v1.3）：鼠标移动高亮 / 左键确认 / 右键取消（键盘在下面 0.7 分流）
	if _targeting and (event is InputEventMouseMotion or event is InputEventMouseButton):
		_handle_target_mouse(event)
		return
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if not key.pressed or key.echo:
			return
		# 0.5) 局内背包面板（Tab）打开中：只认 Tab / Esc 关闭，其余输入全部屏蔽（拖拽已在上面优先处理）
		if _inventory_open:
			var inv_code := _settings.translated(key.keycode)
			if inv_code == KEY_ESCAPE or inv_code == KEY_TAB:
				get_viewport().set_input_as_handled()
				_close_inventory()
			return
		# 0.6) 对话打开中：只认对话按键（↑↓/WS、F、空格、数字直选、Esc 离开），其余输入全部屏蔽
		if _dialogue_open:
			var dlg_code := _settings.translated(key.keycode)
			get_viewport().set_input_as_handled()
			if dlg_code == KEY_ESCAPE:
				_close_dialogue()
				return
			if _dialogue_layer != null and not _dialogue_layer.is_locked():
				_dialogue_layer.handle_key(dlg_code)
			return
		# 0.7) 元素选格模式（v1.3）：只认 移动光标 / 确认 / 取消，其余输入全部屏蔽（0 回合、世界静止）
		if _targeting:
			var tcode := _settings.translated(key.keycode)
			get_viewport().set_input_as_handled()
			if tcode == KEY_ESCAPE:
				_cancel_targeting()
				return
			if tcode == KEY_F or tcode == KEY_ENTER or tcode == KEY_KP_ENTER:
				_confirm_targeting()
				return
			var tdir: Vector2i = _key_to_dir(tcode)
			if tdir != Vector2i.ZERO:
				_move_target_cursor(tdir)
			return
		# 1) 交锋窗口优先：空格 = 弹反（站在红区内 + 耗 1 能量，只受能量限制），方向键/WASD = 借步走 1 格（闪避/走位，每敌方阶段 1 次）；暂停也不能打断判定
		var code := _settings.translated(key.keycode)
		if _window_active and not _window_done:
			if code == KEY_SPACE:
				get_viewport().set_input_as_handled()
				if _model.energy < BattleModel.PARRY_COST:
					_board.spawn_popup(_model.player_pos, "能量不足", Color(0.86, 0.90, 0.98), 0.7, 15)
				elif not _window_cells.has(_model.player_pos):
					_board.spawn_popup(_model.player_pos, "不在红区内", Color(0.86, 0.90, 0.98), 0.7, 15)
				else:
					_window_parry = true
					_window_done = true
					_board.update_window(_window_remaining, Vector2i.ZERO, true)
				return
			var wdir: Vector2i = _key_to_dir(code)
			if wdir != Vector2i.ZERO:
				get_viewport().set_input_as_handled()
				if not _model.borrow_available:
					_board.spawn_popup(_model.player_pos, "借步已用", Color(0.86, 0.90, 0.98), 0.7, 15)
					return
				_window_move = wdir
				_window_done = true
				_board.update_window(_window_remaining, _window_move)
			return
		if code == KEY_ESCAPE:
			if _chest_open and not _busy:
				_close_chest()
			else:
				_open_pause()
			return
		if code == KEY_TAB:
			_open_inventory()
			return
		if code == KEY_M:
			_map_toggle()
			return
		if code == KEY_F and not _busy and (_model.phase == "player" or _model.phase == "win"):
			if _chest_open:
				# 宝箱面板开着：身边有 ≥2 个可搜箱 → 切下一个；只有 1 个 → 关箱
				if _nearby_boxes().size() > 1:
					_next_box()
				else:
					_close_chest()
			elif _model.in_sub_room() and _model.player_pos == _model.exit_cell:
				# 副本返回信标：按 F 回主图（恢复主图快照）
				send_command(ExitSubRoomCommand.new())
				_after_player_action()
			elif not _model.in_sub_room() and _model.sub_portal_target(_model.player_pos) != "":
				# 主图副本入口：按 F 进入独立限时副本
				send_command(EnterSubRoomCommand.new(_model.player_pos))
				_after_player_action()
			elif not _model.chest_near(_model.player_pos, 1).is_empty():
				_toggle_chest()
			else:
				_open_dialogue()
			return
		if _busy or (_model.phase != "player" and _model.phase != "win"):
			return
		var dir: Vector2i = _key_to_dir(code)
		if dir != Vector2i.ZERO:
			get_viewport().set_input_as_handled()
			if _chest_open:
				_close_chest()
			# 保留撞敌自动攻击；主动定向出手可在相邻格为空时射击和扇扫。
			if key.shift_pressed:
				send_command(AttackCommand.new(dir))
				_after_player_action()
				return
			var target := _model.player_pos + dir
			var pad: String = _model.pads.get(target, "")
			send_command(MovePlayerCommand.new(dir))
			if _model.player_pos == target and not pad.is_empty():
				_board.spawn_popup(target, {"med":"医疗站", "power":"蓄能站", "spike":"电网"}[pad], Color.WHITE, 0.9, 15, Vector2(0, 27))
			_after_player_action()
		else:
			var slot: int = _key_to_loadout_slot(code)
			if slot >= 0:
				_use_slot(slot)


## 按快捷栏键：选格类元素道具（冷凝罐 / 燃素罐）进入选格模式（v1.3）；立即型照旧直接使用并结算回合。
func _use_slot(slot: int) -> void:
	var item: Dictionary = _model.loadout_item(slot)
	if item.is_empty():
		return
	var def_id: String = String(item.get("def_id", ""))
	var actual: Dictionary = _backpack.item_by_uid(int(item.get("uid", -1)))
	if String(actual.get("def_id", "")) != def_id:
		return
	var effect: Dictionary = UseConsumableCommand.EFFECTS.get(def_id, {})
	if effect.has("element"):
		if _model.phase != "player" or _busy or _window_active:
			return
		_begin_targeting(slot, String(effect["element"]))
		return
	send_command(UseConsumableCommand.new(slot))
	_after_player_action()


# ---------------------------------------------------------------- 元素选格模式（v1.3）

func _begin_targeting(slot: int, tool_id: String) -> void:
	_targeting = true
	_target_slot = slot
	_target_tool = tool_id
	_target_cells = _system.element_targets(_model, tool_id)
	_target_cursor = _initial_target_cursor()
	_sync_targeting_board()
	_refresh_hud_extract()
	_refresh_hud_quickbar()


## 光标初始位置：玩家面朝方向的第 1 格（合法则）；否则最近的合法格；一个都没有则停在面前格。
func _initial_target_cursor() -> Vector2i:
	var preferred: Vector2i = _model.player_pos + _model.facing
	if _target_cells.has(preferred) or _target_cells.is_empty():
		return preferred
	var best: Vector2i = preferred
	var best_d: int = 1 << 30
	for cell: Vector2i in _target_cells:
		var d: int = absi(cell.x - _model.player_pos.x) + absi(cell.y - _model.player_pos.y)
		if d < best_d:
			best_d = d
			best = cell
	return best


func _move_target_cursor(dir: Vector2i) -> void:
	var next: Vector2i = _target_cursor + dir
	if not _model.in_bounds(next):
		return
	_target_cursor = next
	_sync_targeting_board()
	_refresh_hud_extract()


func _confirm_targeting() -> void:
	if not _targeting:
		return
	if not _target_cells.has(_target_cursor):
		_board.spawn_popup(_target_cursor, "无效目标", Color(0.86, 0.90, 0.98), 0.7, 15)
		return
	var slot: int = _target_slot
	var target: Vector2i = _target_cursor
	_cancel_targeting()
	send_command(UseConsumableCommand.new(slot, target))
	_after_player_action()


## 退出选格模式（取消 / 确认 / 重开 / 结算）：0 回合、不扣物品、不推敌方阶段。
func _cancel_targeting() -> void:
	_targeting = false
	_target_slot = -1
	_target_tool = ""
	_target_cells = []
	_target_cursor = Vector2i.ZERO
	if _board != null:
		_board.set_targeting(false, "", [], Vector2i.ZERO)
	if _hud != null and _model != null and _model.width > 0:
		_refresh_hud_extract()


func _sync_targeting_board() -> void:
	if _board == null:
		return
	if _targeting:
		_board.set_targeting(true, _target_tool, _target_cells, _target_cursor)
	else:
		_board.set_targeting(false, "", [], Vector2i.ZERO)


func _targeting_hint() -> String:
	var def: Dictionary = LootCatalog.item_def(_target_tool)
	return "%s  ·  射程 %d\n%s 选格  ·  %s 确认  ·  Esc 取消" % [
		String(def.get("name", _target_tool)), _system.element_range(_model), _direction_keys(), _settings.key_name("交互"),
	]


## 选格模式下的鼠标：移动 = 高亮格子；左键确认 / 右键取消。
func _handle_target_mouse(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var cell: Vector2i = _mouse_cell()
		if cell.x >= 0 and cell != _target_cursor:
			_target_cursor = cell
			_sync_targeting_board()
			_refresh_hud_extract()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			var cell2: Vector2i = _mouse_cell()
			if cell2.x >= 0:
				_target_cursor = cell2
			_confirm_targeting()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_cancel_targeting()
		get_viewport().set_input_as_handled()


## 屏幕鼠标位置 → 棋盘格（不在棋盘内返回 (-1,-1)）。
func _mouse_cell() -> Vector2i:
	if _board == null or _model == null:
		return Vector2i(-1, -1)
	var local: Vector2 = _board.get_local_mouse_position() - _board.camera_origin()
	var cell := Vector2i(floori(local.x / float(_board.tile_size)), floori(local.y / float(_board.tile_size)))
	return cell if _model.in_bounds(cell) else Vector2i(-1, -1)


func _key_to_dir(keycode: int) -> Vector2i:
	match keycode:
		KEY_UP, KEY_W:
			return Vector2i(0, -1)
		KEY_DOWN, KEY_S:
			return Vector2i(0, 1)
		KEY_LEFT, KEY_A:
			return Vector2i(-1, 0)
		KEY_RIGHT, KEY_D:
			return Vector2i(1, 0)
	return Vector2i.ZERO


func _key_to_loadout_slot(keycode: int) -> int:
	for i: int in range(SettingsModel.SUPPLY_ACTIONS.size()):
		if keycode == int(SettingsModel.KEYS[SettingsModel.SUPPLY_ACTIONS[i]]):
			return i
	return -1


# ---------------------------------------------------------------- 敌方阶段（含借步窗口）

func _after_player_action() -> void:
	_busy = true
	_refresh()
	if _board.has_active_fx():
		await _board.wait_fx_done()
	if _model.phase == "enemy":
		await _run_enemy_phase()
	if _board.has_active_fx():
		await _board.wait_fx_done()
	_busy = false
	_refresh()
	_pump_phone_queue()
	_show_report()


func _run_enemy_phase() -> void:
	var guard: int = 0
	var count := _model.enemy_count()
	while _model.phase == "enemy" and guard < count:
		guard += 1
		var pending: Dictionary = _model.next_pending_enemy()
		if pending.is_empty():
			break
		var eid: int = int(pending.get("id", -1))
		var intent: Dictionary = pending.get("intent", {})
		var move: Vector2i = Vector2i.ZERO
		var parry: bool = false
		var is_attack: bool = String(intent.get("kind", "")) == "attack"
		var reachable := true
		if is_attack and _model.reveal_radius > 0:
			reachable = false
			for cell: Vector2i in intent.get("cells", []):
				var delta := cell - _model.player_pos
				if absi(delta.x) + absi(delta.y) <= 1:
					reachable = true
					break
		# 窗口开给两种输入：还在额度内的借步（方向键）或付得起 1 格能量的弹反（空格）。
		if is_attack and reachable and (_model.borrow_available or _model.energy >= BattleModel.PARRY_COST):
			move = await _open_window(pending)
			parry = _window_parry
		send_command(ResolveEnemyActionCommand.new(eid, move, parry))


func _open_window(enemy: Dictionary) -> Vector2i:
	if _pause_open:
		_close_pause()
	var intent: Dictionary = enemy.get("intent", {})
	var cells_raw: Variant = intent.get("cells", null)
	var cells: Array[Vector2i] = []
	if cells_raw is Array:
		var raw: Array = cells_raw
		for c: Variant in raw:
			cells.append(c as Vector2i)
	_window_active = true
	_window_done = false
	_sync_extract_timer()
	_window_remaining = WINDOW_TIME + (0.25 if _model.has_gear and _model.kit.y == 2 else 0.0)
	_hud.window_total = _window_remaining
	_window_move = Vector2i.ZERO
	_window_cells = cells
	_window_parry = false
	_refresh_hud_extract()
	if sfx_warn != null:
		AudioManager.play_sfx(sfx_warn, -7)
	_board.set_window(cells, _window_remaining)
	while not _window_done:
		await get_tree().process_frame
	_window_active = false
	_board.clear_window()
	_refresh_hud_extract()
	_sync_extract_timer()
	return _window_move


func _process(delta: float) -> void:
	if _drag != null:
		_drag.process()
	if _phone != null and _phone.state == PhoneModel.STATE_IDLE and not _phone.queue.is_empty():
		_phone_pump_cd -= delta
		if _phone_pump_cd <= 0.0:
			_phone_pump_cd = 0.6
			_pump_phone_queue()
	_process_chest_reveal(delta)
	# 局内背包面板拖拽消耗品时：快捷栏跟随鼠标高亮悬停槽位（-1 清除）
	if _inv_panel != null and _inv_panel.quick_bar != null:
		var hover := -1
		if _inventory_open and _drag != null and _drag.is_dragging():
			var payload: DragPayload = _drag.current_payload()
			if payload != null and String(LootCatalog.item_def(payload.def_id).get("tag", "")) == "消耗品":
				hover = _quickbar_slot_at(get_viewport().get_mouse_position())
		_inv_panel.quick_bar.set_drop_hover(hover)
	if not _window_active or _window_done:
		return
	_window_remaining -= delta
	_hud.set_window_remaining(maxf(0.0, _window_remaining))
	_board.update_window(_window_remaining, _window_move, _window_parry)
	if _window_remaining <= 0.0:
		_window_done = true



# ---------------------------------------------------------------- 按钮 / 日志

func _on_reset_pressed() -> void:
	_confirm_leave("retry")


func _on_back_pressed() -> void:
	_confirm_leave("main")


func _confirm_leave(destination: String) -> void:
	if _busy or _window_active or _reported or _drag.is_dragging():
		return
	var panel := DECISION.instantiate() as DecisionPanel
	panel.decided.connect(func(yes: bool) -> void:
		if not yes:
			_sync_chest_timer()
			return
		UIManager.clear()
		_pause_open = false
		_next_action = destination
		_close_chest()
		send_command(FinishRaidCommand.new(true))
		_show_report()
	)
	panel.present("放弃本次行动？", "背包内全部物资和身上装备都会丢失（保险箱与安全仓库保留）。已消耗的物品不会返还。", "确认放弃")
	_sync_chest_timer()


func _show_report() -> void:
	if _model.report.is_empty() or _reported:
		return
	_reported = true
	_close_chest()
	_cancel_targeting()
	var r := _model.report
	var sound := sfx_extract if r["success"] else sfx_fail
	if sound != null:
		AudioManager.play_sfx(sound, -5)
	var success := bool(r.get("success", false))
	var names: PackedStringArray = r["names"]
	# 副本里失败后主图快照已恢复，回合上限取结算时记下的值（否则会拿主图上限去配副本用时）
	var detail := "%s\n用时 %d / %d 回合    ·    背包 %d 件" % ["行动完成" if success else "行动中止", r["turn"], int(r.get("limit", _model.turn_limit)), r["remaining"]]
	detail += "\n\n%s\n%d 件    /    价值 %d\n%s" % ["新带出物资" if success else "损失物资", names.size(), r["value"], "无新增物资" if success and names.is_empty() else ("背包已空" if names.is_empty() else "、".join(names))]
	var gear_names: PackedStringArray = r.get("gear_names", PackedStringArray())
	if not gear_names.is_empty():
		detail += "\n\n损失装备\n%d 件\n%s" % [gear_names.size(), "、".join(gear_names)]
	var vault_names: PackedStringArray = r.get("vault_names", PackedStringArray())
	if not vault_names.is_empty():
		detail += "\n\n保险箱保留 %d 件    /    价值 %d\n%s" % [vault_names.size(), int(r.get("vault_value", 0)), "、".join(vault_names)]
	if success and _model.enemy_count() == 0:
		detail += "\n清场奖励：" + ("背包空间不足" if r["bonus"] == "" else String(LootCatalog.item_def(r["bonus"])["name"]))
	if success and int(r.get("exit_cost", 0)) > 0:
		detail += "\n信标费用  -%d 据点信用" % int(r.get("exit_cost", 0))
	if success:
		detail += "\n\n行动报酬  +%d 据点信用" % OperationsCatalog.EXTRACTION_PAY
	var changes := _quests.settlement(_operations, _model, r.success)
	if not changes.is_empty():
		detail += "\n\n" + "\n".join(changes)
	var panel := DECISION.instantiate() as DecisionPanel
	# 结算报告使用固定宽度的卡片与独立滚动正文，避免长清单把弹窗撑满屏幕。
	var details := panel.get_node("%Details") as Label
	var body := details.get_parent() as VBoxContainer
	body.custom_minimum_size = Vector2(650, 0)
	body.add_theme_constant_override("separation", 14)
	var heading := panel.get_node("%Heading") as Label
	heading.add_theme_font_size_override("font_size", 26)
	heading.add_theme_color_override("font_color", PixelUI.GOLD_HI if success else PixelUI.HP_CRIT_BASE)
	details.add_theme_font_size_override("font_size", 16)
	details.add_theme_constant_override("line_spacing", 6)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.custom_minimum_size = Vector2(640, 0)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(640, 220)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	body.move_child(scroll, details.get_index())
	details.owner = null
	details.reparent(scroll, false)
	details.owner = panel
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.minimum_size_changed.connect(func() -> void:
		scroll.custom_minimum_size.y = clampf(details.get_minimum_size().y + 8.0, 180.0, 260.0))
	panel.decided.connect(_report_closed)
	# 装备随失败全损后不能再原地「重新出击」，先回大厅整备（或找电话交易员换购）。
	if _next_action == "retry" and not _can_rearm():
		_next_action = "main"
	panel.present("撤离成功" if success else String(r["cause"]), detail, {"main":"返回大厅", "retry":"重新出击", "start":"返回标题"}[_next_action], "")


## 当前装备是否足以再次出击（三个战斗槽 + 背包槽齐全）。
func _can_rearm() -> bool:
	return _rig != null and FieldKit.valid(_rig.current(), _rig.current_pack())


func _report_closed(_accepted: bool) -> void:
	match _next_action:
		"retry":
			if _can_rearm():
				_start_raid()
			else:
				send_command(ReturnToMainCommand.new())
		"start":
			send_command(ReturnToStartCommand.new())
		_:
			send_command(ReturnToMainCommand.new())


func _open_pause() -> void:
	if _pause_open or _busy or _window_active or _reported or _inventory_open or _dialogue_open or _targeting or _phone_ui_locking():
		return
	_pause_open = true
	_sync_chest_timer()
	_sync_extract_timer()
	var panel: PausePanel = PAUSE_PANEL_SCENE.instantiate() as PausePanel
	panel.get_node("%ResetButton").show()
	panel.get_node("%BackButton").show()
	panel.get_node("%PauseHint").text = "%s 地图  ·  %s 交互  ·  %s 背包" % [_settings.key_name("地图"), _settings.key_name("交互"), _settings.key_name("背包")]
	panel.get_node("%PauseHint").show()
	panel.get_node("%ResetButton").pressed.connect(_on_reset_pressed)
	panel.get_node("%BackButton").pressed.connect(_on_back_pressed)
	panel.resume_requested.connect(_close_pause)
	panel.return_to_start_requested.connect(_on_pause_return_to_start)
	UIManager.push_panel_node(panel)


func _close_pause() -> void:
	if not _pause_open:
		return
	_pause_open = false
	UIManager.pop_panel()
	_sync_chest_timer()
	_sync_extract_timer()


func _on_pause_return_to_start() -> void:
	_confirm_leave("start")


func _pulse(event: DevicePulseEvent) -> void:
	if event != null and _phone != null and _model != null and _model.in_raid() and _model.report.is_empty():
		for hit: Dictionary in event.hits:
			if not bool(hit.get("enemy", true)):
				send_command(TriggerPhoneCallCommand.new("", "device_hit", "raid"))
				break
	for hit: Dictionary in event.hits:
		var pos: Vector2i = hit["cell"]
		if not _model.known(pos) or pos.distance_squared_to(_model.player_pos) > 81:
			continue
		_board.spawn_popup(pos, ("-%d" % hit["amount"]) if hit["enemy"] else "▲", Color("ff7649"), 0.45, 18)


func _on_battle_log(event: BattleLogEvent) -> void:
	_push_log(event.text)
	_show_log_feedback(event)
	# 局内事件触发电话（0 回合）：警觉被发现 / 进入副本 / 传送门连通。TriggerPhoneCallCommand 自带每局节流与防重。
	if event != null and _phone != null and _model != null and _model.in_raid() and _model.report.is_empty():
		var trigger := String(PhoneCatalog.BATTLE_LOG_TRIGGERS.get(event.kind, ""))
		if trigger != "":
			send_command(TriggerPhoneCallCommand.new("", trigger, "raid"))


## HUD 精简后不再有日志栏：只把"棋盘上没别处体现"的结果做成棋盘浮字/横幅，
## 其余（命中/击杀/伤害数字、四消效果）已经由 MatchResolvedEvent / AttackResolvedEvent 的画法覆盖。
func _show_log_feedback(event: BattleLogEvent) -> void:
	if event == null or _board == null:
		return
	var text: String = event.text
	match event.kind:
		"alert":
			_board.spawn_popup(_model.player_pos, "被发现！", Color(1.0, 0.58, 0.36), 1.0, 18)
		"dodge":
			_board.spawn_popup(_model.player_pos, "闪避！", Color(0.45, 1.0, 0.60), 0.9, 20)
		"parry":
			_board.spawn_popup(_model.player_pos, "弹反！", Color(1.0, 0.86, 0.42), 0.9, 20)
		"portal":
			_board.spawn_popup(_model.player_pos, "传送！", Color(0.55, 0.92, 1.0), 0.9, 19)
		"portal_link":
			_show_battle_toast("传送门连通")
		"trade":
			_show_battle_toast("交易完成")
		"task":
			_show_battle_toast(text)
		"provoke":
			_board.spawn_popup(_model.player_pos, "激怒", Color(1.0, 0.50, 0.36), 1.0, 18)
		"calm":
			_board.spawn_popup(_model.player_pos, "平静", Color(0.82, 0.86, 0.92), 0.9, 16)
		"pickup":
			_show_battle_toast("时限 +%d" % PickupCatalog.turns_of(PickupCatalog.SCATTER_KIND))
		"water":
			_show_battle_toast("涉水 +1 回合")
		"swamp":
			_show_battle_toast("滞重 +2")
		"sub_enter":
			_show_battle_toast("副本 · 主图计时冻结")
		"sub_exit":
			_show_battle_toast("主图计时恢复")
		"win":
			_show_battle_toast("清场 · 前往信标")
		"lose":
			_show_battle_toast("行动信号中断")
		"info":
			var brief: String = ""
			if text.contains("能量不足"):
				brief = "能量不足"
			elif text.contains("没有装备武器"):
				brief = "未装备武器"
			elif text.contains("没有敌人"):
				brief = "没有敌人"
			if brief != "":
				_board.spawn_popup(_model.player_pos, brief, Color(0.86, 0.90, 0.98), 0.9, 16)


func _push_log(text: String) -> void:
	_logs.append(text)
	while _logs.size() > 6:
		_logs.pop_front()


## 四消结算事件 → 棋盘播消除动画 + 顶部效果弹窗（纯表现，不改状态）。
func _on_match_resolved(event: MatchResolvedEvent) -> void:
	if _board != null:
		if sfx_match != null:
			AudioManager.play_sfx(sfx_match, -7)
		_board.play_match_fx(event)
		# 污染色块 / 传送门色块被消掉时在格子上打标记，和普通消除区分开
		for cell: Vector2i in event.penalty_cells:
			_board.spawn_popup(cell, "污染", Color(1.0, 0.45, 0.30), 0.95, 17)
		for cell: Vector2i in event.portal_cells:
			_board.spawn_popup(cell, "门开了", Color(0.55, 0.92, 1.0), 0.95, 15)


## 攻击结算事件 → 棋盘播突进/刀光/命中爆点 + 伤害数字弹窗（纯表现，不改状态）。
func _on_attack_resolved(event: AttackResolvedEvent) -> void:
	if _board != null:
		if sfx_strike != null:
			AudioManager.play_sfx(sfx_strike, -7)
		_board.play_attack_fx(event)


# ---------------------------------------------------------------- 死亡宝箱（敌人死后的容器）

## 搜索进度事件 → 当前打开的死亡宝箱记一条日志。
func _on_chest_progress(event: SearchProgressedEvent) -> void:
	if event == null or event.container_id != _chest_container_id:
		return
	var cname: String = String(LootCatalog.container_def(event.tier).get("name", "死亡宝箱"))
	if event.completed:
		_begin_chest_reveal(event.container_id)
		_push_log("【%s】搜索完成 %d/%d：物品正在逐件鉴定，完成后可拾取。" % [cname, event.done, event.total])
	else:
		_push_log("【%s】搜索中… %d/%d" % [cname, event.done, event.total])


func _on_chest_loot_found(event: LootFoundEvent) -> void:
	if event == null or event.container_id != _chest_container_id:
		return
	if sfx_search != null:
		AudioManager.play_sfx(sfx_search, -7)
	_push_log("从【%s】搜出 %d 件物品。" % [String(LootCatalog.container_def(event.tier).get("name", "死亡宝箱")), event.count])


func _reveal_hidden_uids() -> Array[int]:
	var result: Array[int] = []
	for key in _chest_reveal_hidden.keys():
		result.append(int(key))
	return result


func _chest_revealing() -> bool:
	return _chest_reveal_container_id == _chest_container_id and not _chest_reveal_hidden.is_empty()


func _clear_chest_reveal_view() -> void:
	if _chest_reveal_grid_container_id >= 0 and _chest_grid != null:
		_chest_grid.clear_reveal_state()
	_chest_reveal_grid_container_id = -1


func _bind_chest_reveal_view() -> void:
	if not _chest_revealing():
		_clear_chest_reveal_view()
		return
	if _chest_reveal_grid_container_id == _chest_container_id:
		return
	var loading_tier := ""
	if _chest_reveal_loading_uid >= 0 and _loot != null:
		for item: Dictionary in _loot.get_loot(_chest_container_id):
			if int(item.get("uid", -1)) == _chest_reveal_loading_uid:
				loading_tier = String(LootCatalog.item_def(String(item.get("def_id", ""))).get("tier", ""))
				break
	_chest_grid.set_reveal_state(_reveal_hidden_uids(), _chest_reveal_loading_uid, loading_tier, _chest_reveal_duration)
	_chest_reveal_grid_container_id = _chest_container_id


func _begin_chest_reveal(container_id: int) -> void:
	if _loot == null or container_id < 0 or _chest_revealed_containers.has(container_id):
		return
	var items := _loot.get_loot(container_id)
	if items.is_empty():
		_chest_revealed_containers[container_id] = true
		return
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ay := int(a.get("y", 0))
		var by := int(b.get("y", 0))
		if ay != by:
			return ay < by
		return int(a.get("x", 0)) < int(b.get("x", 0))
	)
	_chest_reveal_container_id = container_id
	_chest_reveal_queue.clear()
	_chest_reveal_hidden.clear()
	for item: Dictionary in items:
		var uid := int(item.get("uid", -1))
		if uid < 0:
			continue
		_chest_reveal_queue.append(uid)
		_chest_reveal_hidden[uid] = true
	_chest_reveal_loading_uid = -1
	_chest_reveal_elapsed = 0.0
	_chest_reveal_duration = 0.0
	_clear_chest_reveal_view()
	_start_next_chest_reveal()


func _start_next_chest_reveal() -> void:
	if _loot == null or _chest_reveal_container_id < 0:
		return
	if _chest_reveal_queue.is_empty():
		_chest_reveal_loading_uid = -1
		_chest_reveal_hidden.clear()
		_chest_revealed_containers[_chest_reveal_container_id] = true
		_clear_chest_reveal_view()
		_refresh()
		return
	_chest_reveal_loading_uid = int(_chest_reveal_queue.pop_front())
	var tier := ""
	for item: Dictionary in _loot.get_loot(_chest_reveal_container_id):
		if int(item.get("uid", -1)) == _chest_reveal_loading_uid:
			tier = String(LootCatalog.item_def(String(item.get("def_id", ""))).get("tier", ""))
			break
	var spins := ItemDraw.reveal_spin_count(tier)
	_chest_reveal_duration = CHEST_REVEAL_BASE_DURATION + float(spins) * CHEST_REVEAL_PER_SPIN
	_chest_reveal_elapsed = 0.0
	if _chest_open and _chest_container_id == _chest_reveal_container_id:
		_chest_grid.set_reveal_state(_reveal_hidden_uids(), _chest_reveal_loading_uid, tier, _chest_reveal_duration)
		_chest_reveal_grid_container_id = _chest_container_id


func _process_chest_reveal(delta: float) -> void:
	if _chest_reveal_loading_uid < 0 or _chest_reveal_container_id < 0:
		return
	# 关掉面板或切到别的箱子时暂停动画，重新打开时继续；这里不碰回合系统。
	if not _chest_open or _chest_container_id != _chest_reveal_container_id:
		return
	_chest_reveal_elapsed += delta
	if _chest_reveal_elapsed < _chest_reveal_duration:
		return
	_chest_reveal_hidden.erase(_chest_reveal_loading_uid)
	_chest_reveal_loading_uid = -1
	_chest_grid.set_reveal_state(_reveal_hidden_uids(), -1)
	_chest_reveal_grid_container_id = _chest_container_id
	_start_next_chest_reveal()


## 身边有死亡宝箱就打开它的「搜索界面」（容器弹窗 + 背包窗口）；已开则关闭。
## 打开后若宝箱还在搜索中，会由 ChestSearchTimer 自动推进搜索（不用手点）。
func _toggle_chest() -> void:
	if _busy or _reported or _pause_open or _dialogue_open or _targeting or _phone_ui_locking():
		return
	if _chest_open:
		_close_chest()
		return
	var chest: Dictionary = _model.chest_near(_model.player_pos, 1)
	if chest.is_empty():
		_show_battle_toast("请靠近箱子")
		return
	_chest_open = true
	_chest_container_id = int(chest.get("container_id", -1))
	_chest_notice = ""
	_refresh()


## 右侧短消息，不在主角或格子上叠按键说明。
func _show_battle_toast(text: String) -> void:
	if _toast != null:
		_toast.show_message(text)


## 相邻和平中立者可交谈（0 回合）；选中交易后才执行 TradeNeutralCommand。
func _open_dialogue() -> void:
	if _busy or _reported or _pause_open or _window_active or _atlas.visible or _inventory_open or _targeting or _phone_ui_locking() or _dialogue_layer == null or _model == null:
		return
	if _model.phase != "player" and _model.phase != "win":
		return
	if not _model.in_raid() or UIManager.stack_size() > 0:
		return
	var neutral: Dictionary = _model.neutral_near(_model.player_pos, 1)
	if neutral.is_empty():
		_show_battle_toast("请靠近箱子或交谈对象")
		return
	if _chest_open:
		_close_chest()
	send_command(OpenDialogueCommand.new(int(neutral.get("id", -1))))
	if not _dialogue.active:
		return
	_dialogue_open = true
	_refresh()


## 对话选项确认（DialogueLayer.option_chosen 信号 → ChooseDialogueCommand）。
## trade 选项：命令已关闭对话并转交 TradeNeutralCommand → 收起对话层并按一次玩家行动推进敌方阶段。
func _dialogue_choose(option_id: String) -> void:
	if not _dialogue_open or _dialogue == null:
		return
	if _dialogue_layer != null and _dialogue_layer.is_locked():
		return
	var cmd := ChooseDialogueCommand.new(option_id)
	send_command(cmd)
	if cmd.traded:
		_close_dialogue_ui()
		_after_player_action()
		return
	_refresh()
	if not _dialogue.active:
		_close_dialogue_ui()


## Esc / 主动离开对话：发 CloseDialogueCommand 关模型状态，再收起对话层（0 回合）。
func _close_dialogue() -> void:
	if not _dialogue_open:
		return
	if _dialogue != null and _dialogue.active:
		send_command(CloseDialogueCommand.new())
	_close_dialogue_ui()


## 收起对话层（只改表现状态；模型里 active 已由命令置 false）。
func _close_dialogue_ui() -> void:
	if not _dialogue_open:
		return
	_dialogue_open = false
	if _dialogue_layer != null:
		_dialogue_layer.dismiss()
	_refresh()


## 对话层刷新：模型 active 且本层处于打开态 → 以 (dialog:node) 签名喂给 DialogueLayer（签名不变不重播打字机）；
## 模型已不 active（交付后离开 / 交易关闭 / 目标消失）→ 收起对话层。
func _refresh_dialogue_ui() -> void:
	if _dialogue_layer == null or _dialogue == null or not _dialogue_open:
		return
	if not _dialogue.active:
		_close_dialogue_ui()
		return
	var dialog_def: Dictionary = DialogueCatalog.dialogue(_dialogue.dialog_id)
	if dialog_def.is_empty():
		_close_dialogue_ui()
		return
	var neutral: Dictionary = _model.neutral_by_id(_dialogue.npc_id)
	if neutral.is_empty():
		_close_dialogue_ui()
		return
	var speaker := String(dialog_def.get("speaker", "？"))
	var glyph := String(dialog_def.get("glyph", "语"))
	var text: String = _dialogue_system.node_text(dialog_def, _dialogue.node_id)
	var line := _model.order_line(neutral.get("pos", RaidRoom.OFF))
	if not line.is_empty() and _dialogue.node_id == _dialogue_system.start_node(dialog_def, neutral):
		text = line
	var opts: Array[Dictionary] = _dialogue_system.options_for(_dialogue.dialog_id, _dialogue.node_id, neutral)
	var sig := "%s:%s" % [_dialogue.dialog_id, _dialogue.node_id]
	_dialogue_layer.present(sig, speaker, glyph, text, opts)


# ---------------------------------------------------------------- 电话系统（左侧 2077 通话层）

func _phone_ui_locking() -> bool:
	return _phone != null and (_phone.state == PhoneModel.STATE_ACTIVE or _phone.state == PhoneModel.STATE_DIRECTORY)


func _on_phone_changed(_value: int) -> void:
	_phone_open = _phone != null and _phone.state == PhoneModel.STATE_ACTIVE
	if _phone_ui_locking():
		if _drag != null and _drag.is_dragging():
			_drag.cancel()
		if _chest_open:
			_close_chest()
		if _inventory_open:
			_close_inventory()
		if _atlas != null and _atlas.visible:
			_atlas.visible = false
		if _targeting:
			_cancel_targeting()
		if _dialogue_open:
			_close_dialogue()
	_refresh_phone_ui()
	if _model != null and _model.width > 0:
		_refresh_hud_extract()
	_sync_chest_timer()
	_sync_extract_timer()


func _phone_turn_text() -> String:
	if _model == null:
		return "当前回合"
	return "回合 %d/%d" % [_model.turn, _model.turn_limit]


func _phone_origin_label() -> String:
	return "场里借的电话线" if (_phone != null and _phone.origin == "raid") else "家里那部电话"


func _refresh_phone_ui() -> void:
	if _phone_layer == null or _phone == null or _phone_system == null:
		return
	if _phone.state == PhoneModel.STATE_IDLE:
		if _phone_layer.visible:
			_phone_layer.dismiss()
		return
	var turn_info := _phone_turn_text()
	var origin_label := _phone_origin_label()
	if _phone.state == PhoneModel.STATE_RINGING:
		var cdef := _phone_system.contact_def(_phone.contact_id)
		var teaser := String(_phone_system.call_def(_phone.call_id).get("teaser", _phone_system.node_text(_phone.call_id, _phone.node_id)))
		_phone_layer.present_ring("ring:%s:%s" % [_phone.call_id, _phone.contact_id], cdef, teaser, _phone.trust_of(_phone.contact_id), origin_label, turn_info)
		return
	if _phone.state == PhoneModel.STATE_ACTIVE:
		var cdef := _phone_system.contact_def(_phone.contact_id)
		var text_opts := _phone_system.options_for(_phone.call_id, _phone.node_id, _phone.origin)
		var sig := "%s:%s:%d" % [_phone.call_id, _phone.node_id, _phone.transcript.size()]
		_phone_layer.present_call(sig, cdef, _phone.transcript, text_opts, _phone.trust_of(_phone.contact_id), origin_label, turn_info)
		return
	if _phone.state == PhoneModel.STATE_DIRECTORY:
		var rows: Array[Dictionary] = []
		for cid: String in PhoneCatalog.CONTACT_ORDER:
			var cd := PhoneCatalog.contact(cid)
			var act := _phone_system.actionable_call_for_contact(cid, "raid")
			var has_promise := _phone.promises.has(cid)
			var state_word := "暂无新来电"
			var tag := "已读"
			var tone := PhoneCatalog.TONE_NORMAL
			if has_promise:
				state_word = "承诺待交付"
				tag = "承诺"
				tone = PhoneCatalog.TONE_SUPPLY
			elif cid == PhoneCatalog.TRADER_CONTACT:
				state_word = "回大厅再拨"
				tag = "交易"
				tone = PhoneCatalog.TONE_PAY
			elif not act.is_empty():
				state_word = "可回拨通讯"
				tag = "回拨"
				tone = PhoneCatalog.TONE_RELAY
			rows.append({
				"id": "contact:" + cid,
				"tag": tag,
				"tone": tone,
				"text": "%s  ·  交情 %d   ·   %s" % [String(cd.get("name", cid)), _phone.trust_of(cid), state_word],
				"disabled": act.is_empty(),
				"reason": "外勤时接不进商店柜台线，回大厅再拨" if cid == PhoneCatalog.TRADER_CONTACT else "当前没有可回的话",
			})
		var summary := "待回拨 %d 条  ·  待兑现承诺 %d 笔  ·  已办结 %d 通" % [_phone.inbox.size(), _phone.promises.size(), _phone.history.size()]
		_phone_layer.present_directory(rows, summary, origin_label, turn_info, _phone_notice)


func _try_answer_phone() -> void:
	if _phone == null or _phone.state != PhoneModel.STATE_RINGING or _model == null:
		return
	if _busy or _window_active or _reported or UIManager.stack_size() > 0 or _pause_open or (_model.phase != "player" and _model.phase != "win"):
		_show_battle_toast("交战结算中，等这一轮停下再接听")
		return
	if _dialogue_open:
		_close_dialogue()
	send_command(AnswerPhoneCommand.new("", "", "raid"))


func _phone_choose(option_id: String) -> void:
	if _phone == null or _phone.state != PhoneModel.STATE_ACTIVE:
		return
	if _phone_layer != null and _phone_layer.is_locked():
		return
	var cmd := ChoosePhoneOptionCommand.new(option_id)
	send_command(cmd)
	if cmd.finished:
		_show_battle_toast(_phone_summary_text(cmd))
	elif not cmd.applied and not cmd.summary.is_empty():
		_show_battle_toast(cmd.summary)
	_refresh()


func _phone_summary_text(cmd: ChoosePhoneOptionCommand) -> String:
	var text := cmd.summary
	if not cmd.result_deltas.is_empty():
		text += "  （" + "、".join(cmd.result_deltas) + "）"
	return text


func _phone_contact_chosen(contact_id: String) -> void:
	if _phone == null:
		return
	var cmd := AnswerPhoneCommand.new("", contact_id, "raid")
	send_command(cmd)
	if cmd.applied:
		_phone_notice = ""
	elif cmd.reason != "":
		_phone_notice = cmd.reason
	_refresh()


func _phone_close() -> void:
	if _phone == null:
		return
	var was_active := _phone.state == PhoneModel.STATE_ACTIVE
	send_command(ClosePhoneCommand.new())
	if was_active:
		_show_battle_toast("已挂断电话，可在通讯录回拨继续")
	_refresh()


func _pump_phone_queue() -> void:
	if _phone == null or _model == null or _phone.state != PhoneModel.STATE_IDLE or _phone.queue.is_empty():
		return
	if _busy or _window_active or _reported or UIManager.stack_size() > 0 or _pause_open or _dialogue_open or _inventory_open or _targeting or _atlas.visible or _chest_open:
		return
	if _model.phase != "player" and _model.phase != "win":
		return
	send_command(TriggerPhoneCallCommand.new("", "", "raid"))


func _nearby_boxes() -> Array[int]:
	var ids: Array[int] = []
	for chest: Dictionary in _model.get_chests():
		var id := int(chest["container_id"])
		if _model.chest_in_reach(id):
			ids.append(id)
	return ids


func _next_box() -> void:
	var boxes := _nearby_boxes()
	if not _chest_open or _busy or boxes.size() < 2 or _drag.is_dragging() or _chest_revealing():
		return
	_chest_timer.stop()
	_chest_container_id = boxes[(boxes.find(_chest_container_id) + 1) % boxes.size()]
	_chest_notice = ""
	_refresh()


func _close_chest() -> void:
	if _drag != null and _drag.is_dragging():
		_drag.cancel()
	if not _chest_open and _chest_container_id < 0:
		return
	_chest_open = false
	_chest_container_id = -1
	_chest_notice = ""
	_clear_chest_reveal_view()
	_refresh()


func _on_chest_close_pressed() -> void:
	_close_chest()


## 自动搜索：每拍推进 1 格。玩家回合里算 1 回合（进入敌方阶段，存活敌人照常行动）；
## 全灭后的胜利阶段原地搜不耗回合。敌方行动/借步窗口/拖拽期间计时器停表（_sync_chest_timer）。
func _on_chest_search_tick() -> void:
	if UIManager.stack_size() > 0 or _busy or _phone_ui_locking() or not _chest_open or _chest_container_id < 0 or _loot == null:
		return
	if _pause_open or (_drag != null and _drag.is_dragging()):
		return
	if _model.phase != "player" and _model.phase != "win":
		return
	if not _loot.is_searching(_chest_container_id):
		return
	_chest_notice = ""
	send_command(SearchDeathChestCommand.new(_chest_container_id))
	_refresh()
	_after_player_action()


## 死亡宝箱自动搜索的开关：只在「面板打开 + 宝箱还在搜 + 玩家/胜利阶段 + 不忙 + 没暂停 + 没在拖拽」时走表。
func _sync_chest_timer() -> void:
	if _chest_timer == null:
		return
	var dragging: bool = _drag != null and _drag.is_dragging()
	var run: bool = false
	if UIManager.stack_size() == 0 and _chest_open and _chest_container_id >= 0 and _loot != null and not _busy and not _pause_open and not _inventory_open and not _dialogue_open and not _phone_ui_locking() and not dragging and _model != null:
		if _model.phase == "player" or _model.phase == "win":
			run = _loot.is_searching(_chest_container_id)
	if run:
		if _chest_timer.is_stopped():
			_chest_timer.start()
	elif not _chest_timer.is_stopped():
		_chest_timer.stop()


## 自动撤离（v1.1）：站在开放的撤离点（exit_cell）上，每拍自动推进 1 格撤离读条——
## 与宝箱搜索同一节奏（ExtractTimer 0.45 秒），不需要手动按键。每拍走 AdvanceRaidCommand(true)：
## 耗 1 回合、触发机关、存活敌人照常行动；进度到 exit_required 后由敌方阶段收尾 / 直接 FinishRaidCommand 结算。
## 走离信标 → exit_progress 归零、计时器停表；信标被条件锁住 → 不读条（每拍刷新 HUD「信标未开放：缺什么」与棋盘「锁」）。
func _on_extract_tick() -> void:
	if UIManager.stack_size() > 0 or _busy or _pause_open or _chest_open or _window_active or _inventory_open or _dialogue_open or _phone_ui_locking():
		return
	if _reported or _model == null or _system == null:
		return
	if not _model.in_raid() or _model.phase != "player" or _model.report.is_empty() == false:
		return
	if _model.in_sub_room() or _model.player_pos != _model.exit_cell:
		return
	if not _system.exit_is_open(_model):
		# 条件还没满足（闸门未开 / 信用不够 / 背包有货…）：不读条，只刷新 HUD 与棋盘锁标记；
		# 计时器保持走表，条件在之后被满足（如开关翻起、信用变化）下一拍自动开始读条。
		_refresh()
		return
	send_command(AdvanceRaidCommand.new(true))
	_refresh()
	_after_player_action()


## 自动撤离计时器开关：只在「主图 + 玩家回合 + 站在撤离点 + 不忙 / 没暂停 / 没开面板 / 没在借步窗口 / 没拖拽」时走表。
## 注意：站在信标上但撤离点被条件锁住时也走表——每拍只刷新锁状态，条件满足后的下一拍自动开始读条。
func _sync_extract_timer() -> void:
	if _extract_timer == null:
		return
	var dragging: bool = _drag != null and _drag.is_dragging()
	var run: bool = false
	if UIManager.stack_size() == 0 and not _busy and not _pause_open and not _chest_open and not _window_active and not _inventory_open and not _dialogue_open and not _phone_ui_locking() and not dragging and not _reported and _model != null and _system != null:
		if _model.in_raid() and _model.phase == "player" and _model.report.is_empty():
			if not _model.in_sub_room() and _model.player_pos == _model.exit_cell:
				run = true
	if run:
		if _extract_timer.is_stopped():
			_extract_timer.start()
	elif not _extract_timer.is_stopped():
		_extract_timer.stop()


# ---------------------------------------------------------------- 死亡宝箱的「搜索弹窗 + 背包」拖拽

## 当前打开的死亡宝箱的战利品格（未打开 / 未搜完时返回 null，不能往里放东西）。
func _chest_loot_grid() -> GridModel:
	if not _chest_open or _chest_container_id < 0 or _loot == null:
		return null
	if _chest_revealing():
		return null
	var container: Dictionary = _loot.get_container(_chest_container_id)
	if container.is_empty() or not bool(container.get("searched", false)):
		return null
	return _loot.get_loot_grid(_chest_container_id)


## 同网格内拖放校验：移动或交换都算合法（plan_drop 非空）。
func _make_can_same_drop(grid: GridModel) -> Callable:
	return func(uid: int, def_id: String, x: int, y: int, rotated: bool) -> bool:
		return not _inventory.plan_drop(grid, uid, def_id, x, y, rotated).is_empty()


## 宝箱格子的同网格校验：战利品格随当前打开的宝箱切换，每次现取。
func _make_chest_can_same_drop() -> Callable:
	return func(uid: int, def_id: String, x: int, y: int, rotated: bool) -> bool:
		var loot_grid: GridModel = _chest_loot_grid()
		if loot_grid == null:
			return false
		return not _inventory.plan_drop(loot_grid, uid, def_id, x, y, rotated).is_empty()


## 来源/目标类别（"backpack" / "loot"）→ 对应网格。
func _grid_for_kind(kind: String) -> GridModel:
	if kind == "backpack":
		return _backpack
	if kind == "loot":
		return _chest_loot_grid()
	return null


## 视图 → 对应网格（拖拽落点分发用）。
func _view_grid(view: GridGridView) -> GridModel:
	if view == _backpack_view or view == _inv_backpack_view:
		return _backpack
	if view == _chest_grid:
		return _chest_loot_grid()
	if view == _inv_vault_view:
		return _vault
	if _inv_equip_views.has(view):
		return _rig.sockets[_inv_equip_views.find(view)]
	return null


## 拖拽载荷的 source 名 → 网格（局内背包面板的跨网格校验用）。
func _grid_of_source(source: String) -> GridModel:
	if source == "backpack":
		return _backpack
	if source == "vault":
		return _vault
	var idx: int = RigModel.PORTS.find(source)
	if idx >= 0 and idx < _rig.sockets.size():
		return _rig.sockets[idx]
	return null


## 跨网格落点校验：空格可放入，压到目标网格里已有的物品可交换（两个网格都放得下才算数）。
func _make_can_drop_cross(target_kind: String) -> Callable:
	return func(source: String, uid: int, def_id: String, x: int, y: int, rotated: bool) -> bool:
		var src_grid: GridModel = _grid_for_kind(source)
		var dst_grid: GridModel = _grid_for_kind(target_kind)
		if src_grid == null or dst_grid == null:
			return false
		if def_id.begins_with("kit_"):
			return false
		var plan := _inventory.plan_drop_between(src_grid, dst_grid, uid, def_id, x, y, rotated)
		for other: Dictionary in plan.get("placements", []):
			if String(other["def_id"]).begins_with("kit_"):
				return false
		return not plan.is_empty()


## 松手落点分发：背包内部移动/交换；背包 ↔ 宝箱格子 放入/交换（与主界面同一套 plan_drop / plan_drop_between 规则）。
func _apply_drop(view: GridGridView, src_view: GridGridView, payload: DragPayload, origin: Vector2i) -> bool:
	if _busy:
		return false
	if _model.phase != "player" and _model.phase != "win":
		return false
	# 局内背包面板（Tab）的视图：装备槽 / 背包 / 安全箱
	if _inventory_open and (_inv_equip_views.has(view) or _inv_equip_views.has(src_view) or view == _inv_vault_view or src_view == _inv_vault_view or view == _inv_backpack_view or src_view == _inv_backpack_view):
		return _apply_inventory_drop(view, src_view, payload, origin)
	if _chest_container_id < 0:
		return false
	var src_grid: GridModel = _view_grid(src_view)
	var dst_grid: GridModel = _view_grid(view)
	if src_grid == null or dst_grid == null:
		return false
	var def: Dictionary = LootCatalog.item_def(payload.def_id)
	var def_name: String = String(def.get("name", payload.def_id))
	var suffix: String = "（已旋转）" if payload.rotated else ""
	# --- 同一网格内：移动 / 交换 ---
	if src_view == view:
		var plan: Dictionary = _inventory.plan_drop(src_grid, payload.uid, payload.def_id, origin.x, origin.y, payload.rotated)
		if plan.is_empty():
			return false
		if view == _backpack_view:
			send_command(MoveBackpackItemCommand.new(payload.uid, origin.x, origin.y, payload.rotated))
		else:
			send_command(MoveLootItemCommand.new(_chest_container_id, payload.uid, origin.x, origin.y, payload.rotated))
		if String(plan.get("kind", "")) == "swap":
			_set_chest_notice("交换：%s ↔ %s%s" % [def_name, _swapped_names(dst_grid, plan), suffix])
		else:
			_set_chest_notice("移动：%s → (%d,%d)%s" % [def_name, origin.x, origin.y, suffix])
		_refresh()
		return true
	# --- 跨网格：放入空位 / 与目标里的物品交换 ---
	var cross: Dictionary = _inventory.plan_drop_between(src_grid, dst_grid, payload.uid, payload.def_id, origin.x, origin.y, payload.rotated)
	if cross.is_empty():
		_set_chest_notice("放不下 %s" % def_name)
		return false
	var is_swap: bool = String(cross.get("kind", "")) == "swap"
	var swapped: String = _swapped_names(dst_grid, cross) if is_swap else ""
	if src_view == _backpack_view and view == _chest_grid:
		send_command(PutInContainerCommand.new(_chest_container_id, payload.uid, origin.x, origin.y, payload.rotated))
		_set_chest_notice(_transfer_text("放进宝箱", def_name, swapped, is_swap, origin, suffix))
	elif src_view == _chest_grid and view == _backpack_view:
		send_command(PickupLootCommand.new(_chest_container_id, payload.uid, origin.x, origin.y, payload.rotated))
		_set_chest_notice(_transfer_text("从宝箱取出", def_name, swapped, is_swap, origin, suffix))
	else:
		return false
	_refresh()
	return true


## 双击宝箱格子里的物品 → 自动放进背包（空格被切碎时 PickupLootCommand 会自动整理后放入）。
## 局内背包面板（Tab）双击：背包里的装备 = 直接穿上（0 回合）；安全箱物品 = 取回背包；背包非装备 = 塞进安全箱。
func _on_item_double_clicked(payload: DragPayload, _mouse_global: Vector2, view: GridGridView) -> void:
	if _inventory_open:
		if _drag != null and _drag.is_dragging():
			_drag.cancel()
		_inventory_double_click(payload, view)
		return
	if view != _chest_grid or _busy or _chest_container_id < 0 or _loot == null:
		return
	if _model.phase != "player" and _model.phase != "win":
		return
	if _drag != null and _drag.is_dragging():
		_drag.cancel()
	var def: Dictionary = LootCatalog.item_def(payload.def_id)
	var item_name: String = String(def.get("name", payload.def_id))
	send_command(PickupLootCommand.new(_chest_container_id, payload.uid))
	var still_in_chest: bool = false
	for item: Dictionary in _loot.get_loot(_chest_container_id):
		if int(item.get("uid", 0)) == payload.uid:
			still_in_chest = true
			break
	if still_in_chest:
		_set_chest_notice("背包放不下 %s" % item_name)
	else:
		_set_chest_notice("拿取【%s】放进背包。" % item_name)
	_refresh()


func _uid_name(grid: GridModel, uid: int) -> String:
	var item: Dictionary = grid.item_by_uid(uid)
	if item.is_empty():
		return "?"
	return String(LootCatalog.item_def(String(item.get("def_id", ""))).get("name", "?"))


func _swapped_names(grid: GridModel, plan: Dictionary) -> String:
	var names: Array[String] = []
	var raw: Variant = plan.get("placements", null)
	if raw is Array:
		for p: Variant in raw:
			if p is Dictionary:
				names.append(_uid_name(grid, int((p as Dictionary).get("uid", -1))))
	if names.is_empty():
		return "?"
	return "、".join(names)


func _transfer_text(action: String, def_name: String, swapped: String, is_swap: bool, origin: Vector2i, suffix: String) -> String:
	if is_swap:
		return "%s（交换）：%s ↔ %s%s" % [action, def_name, swapped, suffix]
	return "%s：%s → (%d,%d)%s" % [action, def_name, origin.x, origin.y, suffix]


## 宝箱面板底部状态行的临时提示（显示一次操作结果；下次打开/继续搜索时清掉）。
func _set_chest_notice(text: String) -> void:
	_chest_notice = text
	if _chest_status != null:
		_chest_status.text = text


## 刷新死亡宝箱「搜索弹窗 + 背包窗口」：搜索中显示转圈 + 搜索按钮；搜完显示 6×4 战利品格。
## 敌方行动/失败阶段不显示（不挡棋盘与借步窗口），面板状态保留，回到玩家/胜利阶段自动再显示。
func _refresh_chest_ui() -> void:
	_board.selected_chest = _chest_container_id if _chest_open else -1
	if not _chest_open or _chest_container_id < 0 or _loot == null:
		_set_chest_visible(false)
		return
	if _model.phase != "player" and _model.phase != "win":
		if _drag != null and _drag.is_dragging():
			_drag.cancel()
		_set_chest_visible(false)
		return
	# 走远了就自动收起（只在主角身边 / 脚下有对应宝箱时保持打开）
	if not _model.chest_in_reach(_chest_container_id):
		if _drag != null and _drag.is_dragging():
			_drag.cancel()
		_chest_open = false
		_chest_container_id = -1
		_set_chest_visible(false)
		return
	var container: Dictionary = _loot.get_container(_chest_container_id)
	if container.is_empty():
		_chest_open = false
		_chest_container_id = -1
		_set_chest_visible(false)
		return
	_set_chest_visible(true)
	var nearby := _nearby_boxes()
	%NextBox.visible = nearby.size() > 1
	var key := _settings.key_name("交互")
	_chest_close_button.text = "关闭  %s" % ("Esc" if nearby.size() > 1 else key)
	%NextBox.text = "切换  %d/%d   %s" % [nearby.find(_chest_container_id) + 1, nearby.size(), key]
	var tier: String = String(container.get("tier", ""))
	var cname: String = String(LootCatalog.container_def(tier).get("name", "死亡宝箱"))
	var done: int = int(container.get("done", 0))
	var total: int = int(container.get("total", 0))
	var searched: bool = bool(container.get("searched", false))
	var searching: bool = _loot.is_searching(_chest_container_id)
	var loot: Array[Dictionary] = _loot.get_loot(_chest_container_id)
	# 背包窗口
	_sync_grid_view(_backpack_view, _backpack)
	_backpack_view.set_state(_backpack.get_items())
	_backpack_summary.text = "%d / %d 格  ·  %d 件" % [
		_inventory.used_cells(_backpack),
		_backpack.width * _backpack.height,
		_backpack.item_count(),
	]
	# 搜索环已包含容器名和拍数，不在标题、说明里重复。
	_chest_grid.set_state(loot)
	_bind_chest_reveal_view()
	_chest_grid.accept_drop = not _chest_revealing()
	_chest_title.visible = not searching
	_chest_title.text = cname
	_chest_ring_center.visible = searching
	_chest_ring.set_progress(tier, done, total, searching)
	_chest_grid.visible = searched
	if _chest_notice != "":
		_chest_status.text = _chest_notice
	elif searching:
		_chest_status.text = "区域安全" if _model.phase == "win" else "每拍 1 回合"
	elif _chest_revealing():
		_chest_status.text = "逐件鉴定中…"
	elif loot.is_empty():
		_chest_status.text = "容器已空"
	else:
		_chest_status.text = "%d 件  ·  双击收取" % loot.size()
	_sync_chest_timer()


func _set_chest_visible(on: bool) -> void:
	if _chest_panel != null:
		_chest_panel.visible = on
	if _backpack_window != null:
		_backpack_window.visible = on
	if not on:
		_sync_chest_timer()


# ---------------------------------------------------------------- 局内背包面板（Tab）：4 装备槽 + 背包 + 安全箱

## 打开局内背包面板：打开时收起宝箱面板，世界静止（不耗回合），撤离读条停表（_sync_extract_timer）。
func _open_inventory() -> void:
	if _busy or _reported or _pause_open or _window_active or _atlas.visible or _dialogue_open or _targeting or _phone_ui_locking() or _inv_panel == null or _model == null:
		return
	if _model.phase != "player" and _model.phase != "win":
		return
	if not _model.in_raid():
		return
	if UIManager.stack_size() > 0:
		return
	if _chest_open:
		_close_chest()
	_inventory_open = true
	_inv_notice = ""
	_inv_panel.visible = true
	_refresh()
	get_viewport().set_input_as_handled()


func _close_inventory() -> void:
	if _drag != null and _drag.is_dragging():
		_drag.cancel()
	if not _inventory_open:
		return
	_inventory_open = false
	_inv_notice = ""
	if _inv_panel != null:
		_inv_panel.visible = false
	_refresh()


## 局内背包面板刷新：装备槽 / 背包 / 安全箱网格与摘要、数值摘要、快捷补给、操作提示。
func _refresh_inventory_ui() -> void:
	if _inv_panel == null:
		return
	if not _inventory_open:
		_inv_panel.visible = false
		return
	var kit := _model.kit
	var weapon_name := "无"
	if kit.x >= 0 and kit.x < FieldKit.GEAR[0].size():
		weapon_name = String(FieldKit.GEAR[0][kit.x]["name"])
	var armor_name := "无"
	if kit.y >= 0 and kit.y < FieldKit.GEAR[1].size():
		armor_name = String(FieldKit.GEAR[1][kit.y]["name"])
	var core_name := "无"
	var core_desc := "缺少核心"
	if kit.z >= 0 and kit.z < FieldKit.GEAR[2].size():
		core_name = String(FieldKit.GEAR[2][kit.z]["name"])
		core_desc = String(FieldKit.GEAR[2][kit.z]["desc"])
	var stats := "生命 %d / %d  ·  能量 %d / %d  ·  %s：%s" % [
		_model.player_hp, _model.player_max_hp,
		_model.energy, BattleModel.ENERGY_MAX, core_name, core_desc,
	]
	var pack_head := "背包  %d×%d" % [_backpack.width, _backpack.height]
	var pack_line := "%d / %d 格  ·  %d 件  ·  价值 %d" % [
		_inventory.used_cells(_backpack), _backpack.width * _backpack.height,
		_backpack.item_count(), _inventory.total_value(_backpack),
	]
	var vault_head := "保险箱"
	var vault_line := "%d / %d 格  ·  死亡保留" % [_inventory.used_cells(_vault), _vault.width * _vault.height]
	_inv_panel.refresh(_rig, _backpack, _vault, pack_head, pack_line, vault_head, vault_line, stats, _quickbar_items(), _quickbar_keys())


## 局内背包面板的跨网格落点校验（视图的 can_drop_cross 用）。
func _inv_between_for(view: GridGridView) -> Callable:
	return func(source: String, uid: int, def_id: String, x: int, y: int, rotated: bool) -> bool:
		return _inv_between(source, uid, def_id, x, y, rotated, view)


func _inv_between(source: String, uid: int, def_id: String, x: int, y: int, rotated: bool, view: GridGridView) -> bool:
	if not _inventory_open:
		return false
	var src_grid: GridModel = _grid_of_source(source)
	var dst_grid: GridModel = _view_grid(view)
	if src_grid == null or dst_grid == null:
		return false
	if _inv_equip_views.has(view):
		# 装备槽：只接受背包里对应类型的装备（同类替换）；槽位之间、槽位内移动都不合法
		if source != "backpack":
			return false
		if FieldKit.lookup(def_id).x != _inv_equip_views.find(view):
			return false
		return not _inventory.plan_drop_between(src_grid, dst_grid, uid, def_id, x, y, rotated).is_empty()
	# 局内不允许把槽位装备卸回背包（卸下只在大厅做）
	if source in RigModel.PORTS:
		return false
	if view == _inv_vault_view and source != "backpack":
		return false
	if view == _inv_backpack_view and source != "vault":
		return false
	return not _inventory.plan_drop_between(src_grid, dst_grid, uid, def_id, x, y, rotated).is_empty()


## 局内背包面板的落点分发（面板内一切操作 0 回合，2026-12-29 用户裁定）：
##   装备槽 = 背包 → 槽位同类替换（GearSwapCommand，0 回合，面板保持打开）
##   安全箱 ↔ 背包 / 安全箱内整理 = VaultMoveCommand（0 回合）
##   背包内整理 = MoveBackpackItemCommand（0 回合）
func _apply_inventory_drop(view: GridGridView, src_view: GridGridView, payload: DragPayload, origin: Vector2i) -> bool:
	var src_grid: GridModel = _view_grid(src_view)
	var dst_grid: GridModel = _view_grid(view)
	if src_grid == null or dst_grid == null:
		return false
	var item_name: String = _item_name(payload.def_id)
	if _inv_equip_views.has(view) or _inv_equip_views.has(src_view):
		if src_view == _inv_backpack_view and _inv_equip_views.has(view):
			var swap := GearSwapCommand.new("backpack", String(view.source), payload.uid)
			send_command(swap)
			if swap.applied:
				_inv_notice = swap.notice
				_refresh()
			else:
				_inv_notice = swap.reason if swap.reason != "" else "不能这样换"
				_refresh()
			return swap.applied
		_inv_notice = "只能拖入对应槽位"
		_refresh()
		return false
	if view == _inv_vault_view or src_view == _inv_vault_view:
		var src_kind := "vault" if src_view == _inv_vault_view else "backpack"
		var dst_kind := "vault" if view == _inv_vault_view else "backpack"
		if src_view != view and src_kind == dst_kind:
			return false
		var move := VaultMoveCommand.new(src_kind, dst_kind, payload.uid, origin.x, origin.y, payload.rotated)
		send_command(move)
		if move.applied:
			_inv_notice = ""
		else:
			_inv_notice = "放不下 %s" % item_name
		_refresh()
		return move.applied
	if src_view == _inv_backpack_view and view == _inv_backpack_view:
		var plan: Dictionary = _inventory.plan_drop(_backpack, payload.uid, payload.def_id, origin.x, origin.y, payload.rotated)
		if plan.is_empty():
			return false
		send_command(MoveBackpackItemCommand.new(payload.uid, origin.x, origin.y, payload.rotated))
		_inv_notice = ""
		_refresh()
		return true
	return false


## 局内背包面板双击：背包里的装备 = 直接穿上；安全箱物品 = 取回背包；背包里的非装备 = 塞进安全箱。
func _inventory_double_click(payload: DragPayload, view: GridGridView) -> void:
	if _model.phase != "player" and _model.phase != "win":
		return
	if _inv_equip_views.has(view):
		_inv_notice = "只能替换，不能卸下"
		_refresh()
		return
	if view == _inv_vault_view:
		var back := VaultMoveCommand.new("vault", "backpack", payload.uid)
		send_command(back)
		_inv_notice = "" if back.applied else "%s 放不下" % _item_name(payload.def_id)
		_refresh()
		return
	if view == _inv_backpack_view:
		if payload.def_id.begins_with("kit_"):
			var gear: Vector2i = FieldKit.lookup(payload.def_id)
			if gear.x < 0 or gear.x >= RigModel.PORTS.size():
				_inv_notice = "槽位不符"
				_refresh()
				return
			var swap := GearSwapCommand.new("backpack", String(RigModel.PORTS[gear.x]), payload.uid)
			send_command(swap)
			if swap.applied:
				_inv_notice = swap.notice
			else:
				_inv_notice = swap.reason if swap.reason != "" else "不能这样换"
			_refresh()
			return
		if String(LootCatalog.item_def(payload.def_id).get("tag", "")) == "消耗品":
			# v1.3：双击消耗品 = 装到第一个空快捷栏格；已装则移出；非消耗品仍双击入保险箱
			_quick_equip_or_remove(payload.uid)
			return
		var put := VaultMoveCommand.new("backpack", "vault", payload.uid)
		send_command(put)
		_inv_notice = "" if put.applied else "保险箱放不下 %s" % _item_name(payload.def_id)
		_refresh()


# ---------------------------------------------------------------- 快捷补给栏装卸（v1.3）

## 双击背包里的消耗品：没在快捷栏 → 装到第一个空槽；已在快捷栏 → 移出该格；快捷栏满 → 提示。
func _quick_equip_or_remove(uid: int) -> void:
	var slots: Array[Dictionary] = _model.loadout_slots()
	var equipped := -1
	var empty := -1
	for i: int in range(slots.size()):
		var entry: Dictionary = slots[i]
		if not entry.is_empty() and int(entry.get("uid", -1)) == uid:
			equipped = i
		elif entry.is_empty() and empty < 0:
			empty = i
	var target: int = equipped if equipped >= 0 else empty
	if target < 0:
		_inv_notice = "快捷栏已满，拖到指定格替换。"
		_refresh()
		return
	var cmd := SetLoadoutSlotCommand.new(target, -1 if equipped >= 0 else uid)
	send_command(cmd)
	_inv_notice = cmd.notice if cmd.applied else (cmd.reason if cmd.reason != "" else "不能放进快捷栏。")
	_refresh()


## 点击局内背包面板里的已占用快捷栏格 = 清空该格（物品仍留在背包里）。
func _on_quick_slot_clicked(slot: int) -> void:
	if not _inventory_open or _busy:
		return
	var cmd := SetLoadoutSlotCommand.new(slot, -1)
	send_command(cmd)
	_inv_notice = cmd.notice if cmd.applied else (cmd.reason if cmd.reason != "" else "")
	_refresh()


## 拖拽中把消耗品松到快捷栏：左键松开且落点在快捷栏某格 → SetLoadoutSlotCommand（0 回合）+ 取消拖拽。
## 其余事件（移动 / R / Esc / 非左键）返回 false，交回拖拽控制器处理。
func _try_quickbar_drop(event: InputEvent) -> bool:
	if not _inventory_open or _inv_panel == null or _drag == null:
		return false
	if not (event is InputEventMouseButton):
		return false
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT or mb.pressed:
		return false
	var slot: int = _quickbar_slot_at(mb.position)
	if slot < 0:
		return false
	var payload: DragPayload = _drag.current_payload()
	if payload == null:
		return false
	if String(LootCatalog.item_def(payload.def_id).get("tag", "")) != "消耗品":
		_inv_notice = "只有消耗品能放进快捷栏。"
		_drag.cancel()
		_refresh()
		return true
	var cmd := SetLoadoutSlotCommand.new(slot, payload.uid)
	send_command(cmd)
	if cmd.applied:
		_inv_notice = cmd.notice
	else:
		_inv_notice = cmd.reason if cmd.reason != "" else "不能放进快捷栏。"
	_drag.cancel()
	_refresh()
	return true


## 全局坐标 → 局内背包面板快捷栏槽位（不在快捷栏上 / 面板未开返回 -1）。
func _quickbar_slot_at(global_pos: Vector2) -> int:
	if not _inventory_open or _inv_panel == null or _inv_panel.quick_bar == null:
		return -1
	var qb: QuickBar = _inv_panel.quick_bar
	if not qb.is_visible_in_tree():
		return -1
	var local: Vector2 = qb.get_global_transform().affine_inverse() * global_pos
	return qb.slot_at(local)


func _item_name(def_id: String) -> String:
	return String(LootCatalog.item_def(def_id).get("name", def_id))


## 网格视图尺寸随模型规格刷新（背包三档 / 保险箱四档）。
func _sync_grid_view(view: GridGridView, grid: GridModel) -> void:
	if view == null or grid == null:
		return
	if view.grid_width != grid.width or view.grid_height != grid.height:
		view.grid_width = grid.width
		view.grid_height = grid.height
	view.custom_minimum_size = Vector2.ZERO
	view.update_minimum_size()
	view.size = Vector2(grid.width, grid.height) * float(view.cell_size) + Vector2.ONE * view.padding * 2.0
