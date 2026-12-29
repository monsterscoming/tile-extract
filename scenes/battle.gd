extends GxControllerNode
## 局内只常驻场地。M 查看探索和详细状态；Esc 管理出击。
## 行动命令结束后刷新，避免铺大地图时每写入一个格子都重建预览。
const WINDOW_TIME := 0.7
const DECISION := preload("res://scenes/ui/decision_panel.tscn")
const PAUSE_PANEL_SCENE := preload("res://scenes/ui/pause_panel.tscn")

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
@onready var _hud_area: Label = %HudArea
@onready var _hud_weapon: Label = %HudWeapon
@onready var _hud_turn: Label = %HudTurn
@onready var _hud_phase: Label = %HudPhase
@onready var _hud_extract: Label = %HudExtract
@onready var _hud_hp: Label = %HudHp
@onready var _hud_energy: Label = %HudEnergy
@onready var _hud_quick_bar: QuickBar = %HudQuickBar
@onready var _hud_quick_title: Label = %HudQuickTitle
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

var _model: BattleModel
var _system: BattleSystem
var _loot: LootModel
var _backpack: BackpackModel
var _inventory: InventorySystem
var _views: Array[GridGridView] = []
var _drag: GridDragController = null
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

# 受击反馈：对 player_hp 做前后差分，掉血震屏+红色数字，回血绿色数字。
# 只读 Model 算差异，驱动 _board 的纯表现层效果，不写任何状态。
# （敌人伤害/击杀/挥空的弹窗与攻击动效由 AttackResolvedEvent 驱动，不在这里差分。）
var _last_player_hp: int = -1


var _settings: SettingsModel
## 快捷补给栏 4 个槽位的当前按键名（随设置改键刷新）。
var _supply_keys: PackedStringArray = PackedStringArray()


func _apply_prefs(_revision: int) -> void:
	var prefs := _settings.prefs.duplicate()
	prefs.search_key = _settings.key_name("搜索")
	prefs.extract_key = _settings.key_name("撤离")
	prefs.parry_key = _settings.key_name("弹反")
	_board.apply_options(prefs)
	%CloseMap.text = "收起    " + _settings.key_name("地图")
	_supply_keys = PackedStringArray()
	for action: String in SettingsModel.SUPPLY_ACTIONS:
		_supply_keys.append(_settings.key_name(action))
	%MapKeys.text = "%s%s%s%s 移动  /  Shift 定向攻击  /  %s 搜箱  /  %s 补给  /  %s 撤离  /  数字 1 的机关下步触发  /  Esc 暂停" % [_settings.key_name("上"),_settings.key_name("左"),_settings.key_name("下"),_settings.key_name("右"),prefs.search_key," ".join(_supply_keys),prefs.extract_key]
	if _model != null and _model.width > 0:
		_on_model_changed(0)
	_refresh_hud_quickbar()


func _on_controller_ready() -> void:
	UICursor.apply_hand_cursor(self)
	_settings = get_model(SettingsModel) as SettingsModel
	bind(_settings.revision, _apply_prefs)
	_apply_prefs(0)
	_model = get_model(BattleModel) as BattleModel
	_system = get_system(BattleSystem) as BattleSystem
	_loot = get_model(LootModel) as LootModel
	_backpack = get_model(BackpackModel) as BackpackModel
	_inventory = get_system(InventorySystem) as InventorySystem
	if _model == null or _system == null or _backpack == null or _inventory == null:
		push_error("Battle: architecture is missing BattleModel/BattleSystem/BackpackModel/InventorySystem")
		return
	_views = [_backpack_view, _chest_grid]
	_drag = GridDragController.new()
	_drag.setup(_root, _views, _apply_drop)
	for view: GridGridView in _views:
		view.item_pressed.connect(_drag.on_item_pressed.bind(view))
		view.item_double_clicked.connect(_on_item_double_clicked.bind(view))
	_backpack_view.can_drop_cross = _make_can_drop_cross("backpack")
	_backpack_view.can_drop_same = _make_can_same_drop(_backpack)
	_chest_grid.can_drop_cross = _make_can_drop_cross("loot")
	_chest_grid.can_drop_same = _make_chest_can_same_drop()
	%NextBox.pressed.connect(_next_box)
	%CloseMap.pressed.connect(_map_toggle)
	_chest_close_button.pressed.connect(_on_chest_close_pressed)
	_chest_timer.timeout.connect(_on_chest_search_tick)
	bind(_model.revision, _on_model_changed)
	bind(_backpack.revision, _on_model_changed)
	if _loot != null:
		bind(_loot.revision, _on_model_changed)
	register_event(DevicePulseEvent, _pulse)
	register_event(BattleLogEvent, _on_battle_log)
	register_event(MatchResolvedEvent, _on_match_resolved)
	register_event(AttackResolvedEvent, _on_attack_resolved)
	register_event(SearchProgressedEvent, _on_chest_progress)
	register_event(LootFoundEvent, _on_chest_loot_found)
	if _model.selected_room != null:
		_board.room = _model.selected_room
	_start_raid()


func _start_raid() -> void:
	_atlas.hide()
	_reported = false
	_next_action = "main"
	_last_player_hp = -1
	_close_chest()
	_board.reset_view()
	if _board.room == null or not _board.room.problem().is_empty():
		var alert := DECISION.instantiate() as DecisionPanel
		alert.decided.connect(func(_yes: bool) -> void: send_command(ReturnToMainCommand.new()))
		alert.present("关卡配置有误", "请选择 Board 的 Room。" if _board.room == null else _board.room.problem(), "返回大厅", "")
		return
	send_command(SetupBattleCommand.new("demo_room", _board.room))
	_resync_feedback_baseline()
	_refresh()
	_board.spawn_banner([_board.room.area_at(_model.player_pos)], _board.room.accent, 1.8)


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
	if _busy or _reported or _chest_open or _pause_open or _model.phase != "player":
		return
	_atlas.visible = not _atlas.visible
	if _atlas.visible:
		%AreaTitle.text = _board.room.title + "     /     " + _board.room.area_at(_model.player_pos)
		%Chart.configure(_board.room, _model)
		_refresh()


func _refresh() -> void:
	_pending_refresh = false
	if _model == null or not is_instance_valid(_board):
		return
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
	var left := _model.turn_limit - _model.turn
	_turn_label.text = "剩余 %d 回合  /  %s" % [left, _phase_text()]
	_turn_label.modulate = Color.SALMON if left <= _model.exit_required + 5 else Color.WHITE
	_refresh_hud(left)
	_board.set_state(_model, _move_hints(), _attack_hints(), _match_previews())
	_refresh_chest_ui()


## 局内常驻 HUD（类似《逃离鸭科夫》的关键信息面板）：左上区域/武器、顶部回合倒计时、左下生命/能量、底部快捷补给栏 + 撤离提示。
## 只读 Model 刷新文字/图标，不改任何状态；打开 M 地图时被全屏 Atlas 盖住。
func _refresh_hud(left: int) -> void:
	if _hud_turn == null or _model == null:
		return
	if _board != null and _board.room != null:
		var area_name: String = _board.room.area_at(_model.player_pos)
		# 区域名与地图标题同名时只显示一次，避免“北岭中继站 / 北岭中继站”。
		_hud_area.text = _board.room.title if area_name == _board.room.title else "%s   /   %s" % [_board.room.title, area_name]
	elif _model.level_id != "":
		_hud_area.text = _model.level_id
	_hud_weapon.text = _weapon_label.text + _status_suffix()
	_hud_turn.text = "剩余 %d 回合" % left if _model.turn_limit > 0 else "回合 %d" % _model.turn
	_hud_turn.modulate = _turn_label.modulate
	if _model.turn_limit > 0:
		_hud_phase.text = _phase_text()
	else:
		_hud_phase.text = _phase_text()
	_hud_hp.text = _hp_label.text
	_hud_energy.text = _energy_label.text
	%HealthBar.max_value = _model.player_max_hp
	%HealthBar.value = _model.player_hp
	%EnergyBar.max_value = BattleModel.ENERGY_MAX
	%EnergyBar.value = _model.energy
	%EnergyBar.energy_color = _model.equipped_color
	%FieldKeys.text = "%s  地图    /    Esc  菜单" % _settings.key_name("地图")
	var operations := get_model(OperationsModel) as OperationsModel
	var task := OperationsCatalog.task(operations.tracked)
	%TaskTracker.visible = not task.is_empty()
	if not task.is_empty():
		%FieldTaskTitle.text = String(task.title)
		%FieldTaskObjective.text = String(task.objective)
	_refresh_hud_extract(left)
	_refresh_hud_quickbar()


## 顶部回合面板里的撤离/倒计时提示（替代原先画在棋盘底部中央的文字，避免和快捷栏重叠）。
func _refresh_hud_extract(left: int = -9999) -> void:
	if _hud_extract == null or _model == null:
		return
	var remain: int = (_model.turn_limit - _model.turn) if left == -9999 else left
	var msg := ""
	if _model.in_raid() and not _window_active:
		if _model.player_pos == _model.exit_cell:
			msg = "踩住信标   撤离 %d / %d（按 %s）" % [_model.exit_progress, _model.exit_required, _settings.key_name("撤离")]
		if remain <= maxi(10, _model.exit_required):
			if msg != "":
				msg += "    ·    "
			msg += "仅剩 %d 回合" % remain
	_hud_extract.text = msg
	_hud_extract.visible = not msg.is_empty()
	_hud_extract.modulate = Color.SALMON if remain <= _model.exit_required + 5 else Color.WHITE


## 底部常驻快捷补给栏（复用整备大厅的 QuickBar）：按当前 loadout 与改键显示 4 格消耗品。
## 用掉/背包里已不存在的补给自动不显示；没有携带时标题提示「未携带」。
func _refresh_hud_quickbar() -> void:
	if _hud_quick_bar == null or _model == null:
		return
	var items: Array[Dictionary] = []
	for entry: Dictionary in _model.get_loadout():
		if _backpack != null and _backpack.item_by_uid(int(entry.get("uid", -1))).is_empty():
			continue
		items.append(entry)
	var keys: PackedStringArray = _supply_keys
	if keys.is_empty():
		for action: String in SettingsModel.SUPPLY_ACTIONS:
			keys.append(_settings.key_name(action) if _settings != null else "?")
	_hud_quick_bar.set_loadout(items, keys)
	if _hud_quick_title != null:
		_hud_quick_title.text = "快捷补给" if not items.is_empty() else "快捷补给 · 未携带"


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
	var loadout: Array[Dictionary] = _model.get_loadout()
	if loadout.is_empty():
		return ""
	var parts: Array[String] = []
	for i: int in range(loadout.size()):
		if _backpack.item_by_uid(int(loadout[i].get("uid", -1))).is_empty():
			continue
		var def: Dictionary = LootCatalog.item_def(String(loadout[i].get("def_id", "")))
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
	if _atlas.visible:
		if event is InputEventKey and event.pressed and not event.echo and _settings.translated(event.keycode) in [KEY_M, KEY_ESCAPE]:
			_map_toggle()
			get_viewport().set_input_as_handled()
		return
	# 0) 拖拽中：拖拽控制器优先消费（Esc 取消拖拽 / R 旋转 / 松开左键落点），期间不触发战斗按键
	if _drag != null and _drag.is_dragging():
		if _drag.handle_input(event):
			if not _drag.is_dragging():
				_refresh()
		return
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if not key.pressed or key.echo:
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
		if code == KEY_TAB and _chest_open:
			get_viewport().set_input_as_handled()
			_next_box()
			return
		if code == KEY_M:
			_map_toggle()
			return
		if code == KEY_F:
			_extract()
			return
		if code == KEY_E and not _busy and (_model.phase == "player" or _model.phase == "win"):
			_toggle_chest()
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
			if _model.has_chest_at(_model.player_pos + dir):
				_board.spawn_popup(_model.player_pos, "按 %s 搜索" % _settings.key_name("搜索"), Color(0.86, 0.90, 0.98), 0.7, 15)
			var old_area := _board.room.area_at(_model.player_pos)
			var target := _model.player_pos + dir
			var pad: String = _model.pads.get(target, "")
			send_command(MovePlayerCommand.new(dir))
			if _model.player_pos == target:
				var area := _board.room.area_at(target)
				if old_area != area:
					_board.spawn_banner([area], _board.room.accent, 1.5)
				if not pad.is_empty():
					_board.spawn_popup(target, {"med":"医疗站", "power":"蓄能站", "spike":"电网"}[pad], Color.WHITE, 0.9, 15, Vector2(0, 27))
			_after_player_action()
		else:
			var slot: int = _key_to_loadout_slot(code)
			if slot >= 0:
				send_command(UseConsumableCommand.new(slot))
				_after_player_action()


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

func _extract() -> void:
	if _busy or _pause_open or _chest_open or UIManager.stack_size() > 0 or _model.phase != "player":
		return
	if _model.player_pos != _model.exit_cell:
		_board.spawn_popup(_model.player_pos, "先抵达绿色信标", Color.AQUAMARINE)
		return
	send_command(AdvanceRaidCommand.new(true))
	_after_player_action()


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
	_window_remaining = WINDOW_TIME + (0.25 if _model.has_gear and _model.kit.y == 2 else 0.0)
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
	return _window_move


func _process(delta: float) -> void:
	if _drag != null:
		_drag.process()
	if not _window_active or _window_done:
		return
	_window_remaining -= delta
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
	panel.present("放弃本次行动？", "本局新拾取的物资将丢失。已消耗或留在箱内的物品不会返还。安全仓库不受影响。", "确认放弃")
	_sync_chest_timer()


func _show_report() -> void:
	if _model.report.is_empty() or _reported:
		return
	_reported = true
	_close_chest()
	var r := _model.report
	var sound := sfx_extract if r["success"] else sfx_fail
	if sound != null:
		AudioManager.play_sfx(sound, -5)
	var names: PackedStringArray = r["names"]
	var detail := "行动用时  %d / %d 回合    ·    背包剩余 %d 件" % [r["turn"], _model.turn_limit, r["remaining"]]
	detail += "\n\n%s %d 件    /    价值 %d\n%s" % ["新带出" if r["success"] else "损失", names.size(), r["value"], "无新增物资" if names.is_empty() else "、".join(names)]
	if r["success"] and _model.enemy_count() == 0:
		detail += "\n清场奖励：" + ("背包空间不足" if r["bonus"] == "" else String(LootCatalog.item_def(r["bonus"])["name"]))
	if r["success"]:
		detail += "\n\n行动报酬  +%d 据点信用" % OperationsCatalog.EXTRACTION_PAY
		var operations := get_model(OperationsModel) as OperationsModel
		for task: Dictionary in OperationsCatalog.TASKS:
			if operations.status(task.id) == "可领取":
				detail += "\n任务可交付  /  " + String(task.title)
	var panel := DECISION.instantiate() as DecisionPanel
	panel.decided.connect(_report_closed)
	panel.present(r["cause"], detail, {"main":"返回大厅", "retry":"重新出击", "start":"返回标题"}[_next_action], "")


func _report_closed(_accepted: bool) -> void:
	match _next_action:
		"retry":
			_start_raid()
		"start":
			send_command(ReturnToStartCommand.new())
		_:
			send_command(ReturnToMainCommand.new())


func _open_pause() -> void:
	if _pause_open or _busy or _window_active or _reported:
		return
	_pause_open = true
	_sync_chest_timer()
	var panel: PausePanel = PAUSE_PANEL_SCENE.instantiate() as PausePanel
	panel.get_node("%ResetButton").show()
	panel.get_node("%BackButton").show()
	panel.get_node("%PauseHint").text = "%s 地图    /    %s 搜索    /    %s 撤离" % [_settings.key_name("地图"),_settings.key_name("搜索"),_settings.key_name("撤离")]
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


func _on_pause_return_to_start() -> void:
	_confirm_leave("start")


func _pulse(event: DevicePulseEvent) -> void:
	for hit: Dictionary in event.hits:
		var pos: Vector2i = hit["cell"]
		if not _model.known(pos) or pos.distance_squared_to(_model.player_pos) > 81:
			continue
		_board.spawn_popup(pos, ("-%d" % hit["amount"]) if hit["enemy"] else "▲", Color("ff7649"), 0.45, 18)


func _on_battle_log(event: BattleLogEvent) -> void:
	_push_log(event.text)
	_show_log_feedback(event)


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
			_board.spawn_banner(["传送门已连通", "踩进任一扇门传到对端"], Color(0.45, 0.88, 1.0), 1.4)
		"win":
			_board.spawn_banner(["区域威胁已清除", "前往信标撤离"], Color(0.6, 0.87, 0.72), 1.6)
		"lose":
			_board.spawn_banner(["行动信号中断"], Color(1.0, 0.42, 0.36), 1.2)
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
		_push_log("【%s】搜索完成 %d/%d：物品已摆进箱子，拖到背包（或双击）拿取。" % [cname, event.done, event.total])
	else:
		_push_log("【%s】搜索中… %d/%d" % [cname, event.done, event.total])


func _on_chest_loot_found(event: LootFoundEvent) -> void:
	if event == null or event.container_id != _chest_container_id:
		return
	if sfx_search != null:
		AudioManager.play_sfx(sfx_search, -7)
	_push_log("从【%s】搜出 %d 件物品。" % [String(LootCatalog.container_def(event.tier).get("name", "死亡宝箱")), event.count])


## E 键：身边（含脚下）有死亡宝箱就打开它的「搜索界面」（容器弹窗 + 背包窗口）；已开则关闭。
## 打开后若宝箱还在搜索中，会由 ChestSearchTimer 自动推进搜索（不用手点）。
func _toggle_chest() -> void:
	if _busy or _reported or _pause_open:
		return
	if _chest_open:
		_close_chest()
		return
	var chest: Dictionary = _model.chest_near(_model.player_pos, 1)
	if chest.is_empty():
		_board.spawn_popup(_model.player_pos, "请先靠近箱子", Color.AQUAMARINE)
		return
	_chest_open = true
	_chest_container_id = int(chest.get("container_id", -1))
	_chest_notice = ""
	_refresh()


func _nearby_boxes() -> Array[int]:
	var ids: Array[int] = []
	for chest: Dictionary in _model.get_chests():
		var id := int(chest["container_id"])
		if _model.chest_in_reach(id):
			ids.append(id)
	return ids


func _next_box() -> void:
	var boxes := _nearby_boxes()
	if not _chest_open or _busy or boxes.size() < 2 or _drag.is_dragging():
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
	_refresh()


func _on_chest_close_pressed() -> void:
	_close_chest()


## 自动搜索：每拍推进 1 格。玩家回合里算 1 回合（进入敌方阶段，存活敌人照常行动）；
## 全灭后的胜利阶段原地搜不耗回合。敌方行动/借步窗口/拖拽期间计时器停表（_sync_chest_timer）。
func _on_chest_search_tick() -> void:
	if UIManager.stack_size() > 0 or _busy or not _chest_open or _chest_container_id < 0 or _loot == null:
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
	if UIManager.stack_size() == 0 and _chest_open and _chest_container_id >= 0 and _loot != null and not _busy and not _pause_open and not dragging and _model != null:
		if _model.phase == "player" or _model.phase == "win":
			run = _loot.is_searching(_chest_container_id)
	if run:
		if _chest_timer.is_stopped():
			_chest_timer.start()
	elif not _chest_timer.is_stopped():
		_chest_timer.stop()


# ---------------------------------------------------------------- 死亡宝箱的「搜索弹窗 + 背包」拖拽

## 当前打开的死亡宝箱的战利品格（未打开 / 未搜完时返回 null，不能往里放东西）。
func _chest_loot_grid() -> GridModel:
	if not _chest_open or _chest_container_id < 0 or _loot == null:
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
	if view == _backpack_view:
		return _backpack
	if view == _chest_grid:
		return _chest_loot_grid()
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
	if _busy or _chest_container_id < 0:
		return false
	if _model.phase != "player" and _model.phase != "win":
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
		_set_chest_notice("放不下【%s】：(%d,%d) 越界，或交换后原网格放不回去。" % [def_name, origin.x, origin.y])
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
func _on_item_double_clicked(payload: DragPayload, _mouse_global: Vector2, view: GridGridView) -> void:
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
		_set_chest_notice("背包放不下【%s】：先整理背包，或和箱子里的空位/物品换位。" % item_name)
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
	%NextBox.text = "Tab  切换箱子  %d/%d" % [nearby.find(_chest_container_id) + 1, nearby.size()]
	var tier: String = String(container.get("tier", ""))
	var cname: String = String(LootCatalog.container_def(tier).get("name", "死亡宝箱"))
	var done: int = int(container.get("done", 0))
	var total: int = int(container.get("total", 0))
	var searched: bool = bool(container.get("searched", false))
	var searching: bool = _loot.is_searching(_chest_container_id)
	var loot: Array[Dictionary] = _loot.get_loot(_chest_container_id)
	# 背包窗口
	_backpack_view.set_state(_backpack.get_items())
	_backpack_summary.text = "已用 %d / %d 格 · 物品 %d 件" % [
		_inventory.used_cells(_backpack),
		_backpack.width * _backpack.height,
		_backpack.item_count(),
	]
	# 容器弹窗：搜索中 → 自动转圈推进；搜完 → 6×4 战利品格（空也保留网格）
	_chest_grid.set_state(loot)
	if searching:
		_chest_title.text = "【%s】搜索中 %d / %d" % [cname, done, total]
	elif searched:
		_chest_title.text = "【%s】已搜完 %d / %d" % [cname, done, total]
	else:
		_chest_title.text = "【%s】" % cname
	_chest_ring_center.visible = searching
	_chest_ring.set_progress(tier, done, total, searching)
	_chest_grid.visible = searched
	if _chest_notice != "":
		_chest_status.text = _chest_notice
	elif searching:
		if _model.phase == "win":
			_chest_status.text = "搜索中 · 区域安全"
		else:
			_chest_status.text = "搜索中 · 每次推进消耗 1 回合，注意周围敌人"
	elif loot.is_empty():
		_chest_status.text = "容器已空"
	else:
		_chest_status.text = "%d 件物资  /  双击收取 · 拖动交换 · R 旋转" % loot.size()
	_sync_chest_timer()


func _set_chest_visible(on: bool) -> void:
	if _chest_panel != null:
		_chest_panel.visible = on
	if _backpack_window != null:
		_backpack_window.visible = on
	if not on:
		_sync_chest_timer()
