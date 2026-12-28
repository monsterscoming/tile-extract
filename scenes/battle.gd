extends GxControllerNode
## 战斗演示（D1）：12×8 充能格三消 + 同步回合 + 敌人意图 + 交锋窗口（闪避 / 弹反）。
## 流程：玩家行动（方向键移动 / J 攻击，各算 1 回合）→ 敌方阶段逐个结算意图；
## 敌人攻击时开 0.7 秒交锋窗口，按方向键走 1 格：走出红区=闪避，留在/进入红区=弹反（反伤+硬直）。
## 本脚本只管输入、时序（await）与把结果交给 Command；规则在 BattleSystem / Command。

const WINDOW_TIME := 0.7

@onready var _root: Control = %Root
@onready var _board: BattleBoardView = %Board
@onready var _hp_label: Label = %HpLabel
@onready var _energy_label: Label = %EnergyLabel
@onready var _weapon_label: Label = %WeaponLabel
@onready var _enemy_label: Label = %EnemyLabel
@onready var _turn_label: Label = %TurnLabel
@onready var _hint_label: Label = %HintLabel
@onready var _log_label: Label = %LogLabel
@onready var _reset_button: Button = %ResetButton
@onready var _back_button: Button = %BackButton

var _model: BattleModel
var _system: BattleSystem
var _logs: Array[String] = []
var _busy: bool = false

var _window_active: bool = false
var _window_done: bool = false
var _window_remaining: float = 0.0
var _window_move: Vector2i = Vector2i.ZERO


func _on_controller_ready() -> void:
	_model = get_model(BattleModel) as BattleModel
	_system = get_system(BattleSystem) as BattleSystem
	if _model == null or _system == null:
		push_error("Battle: architecture is missing BattleModel/BattleSystem")
		return
	_root.theme = _make_theme()
	_reset_button.pressed.connect(_on_reset_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	bind(_model.revision, _on_model_changed)
	register_event(BattleLogEvent, _on_battle_log)
	send_command(SetupBattleCommand.new("demo_room"))
	_refresh()


func _make_theme() -> Theme:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "Arial"])
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 15
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.17, 0.19, 0.24)
	box.border_color = Color(0.30, 0.33, 0.40)
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	box.content_margin_top = 5.0
	box.content_margin_bottom = 5.0
	theme.set_stylebox("normal", "Button", box)
	theme.set_color("font_color", "Button", Color(0.92, 0.93, 0.96))
	return theme


# ---------------------------------------------------------------- 刷新

func _on_model_changed(_value: int) -> void:
	_refresh()


func _refresh() -> void:
	if _model == null or not is_instance_valid(_board):
		return
	_hp_label.text = "生命：%d / %d" % [_model.player_hp, _model.player_max_hp]
	_energy_label.text = "能量：%d / %d" % [_model.energy, BattleModel.ENERGY_MAX]
	if _model.equipped_color == "":
		_weapon_label.text = "当前武器：无（踩一组 ≥3 同色充能格来装备）"
	else:
		var weapon: Dictionary = BattleCatalog.weapon(_model.equipped_color)
		_weapon_label.text = "当前武器：%s（%s槽 · ⚡%d · %d 伤）" % [
			String(weapon.get("name", "")), _model.equipped_color, int(weapon.get("cost", 0)), int(weapon.get("damage", 0)),
		]
	var lines: Array[String] = []
	for enemy: Dictionary in _model.get_enemies():
		var edef: Dictionary = BattleCatalog.enemy(String(enemy.get("type", "")))
		var intent: Dictionary = enemy.get("intent", {})
		var intent_text: String = "—"
		match String(intent.get("kind", "")):
			"attack":
				intent_text = "攻击 %d 伤（红区）" % int(intent.get("damage", 0))
			"move":
				intent_text = "移动"
			"wait":
				intent_text = "硬直/待机"
		lines.append("%s  HP %d/%d  意图：%s" % [String(edef.get("name", "敌人")), int(enemy.get("hp", 0)), int(enemy.get("max_hp", 0)), intent_text])
	if lines.is_empty():
		lines.append("（没有敌人了）")
	_enemy_label.text = "\n".join(lines)
	_turn_label.text = "回合：%d　%s" % [_model.turn, _phase_text()]
	_hint_label.text = "方向键/WASD 移动 · J 攻击（各算 1 回合）· 敌人攻击时按方向键：走出红区=闪避 / 留在红区=弹反 · Esc 重置"
	_log_label.text = "\n".join(_logs)
	_board.set_state(_model, _system.find_group_cells(_model, 3))


func _phase_text() -> String:
	match _model.phase:
		"player":
			return "你的回合"
		"enemy":
			return "敌方行动中…"
		"win":
			return "胜利！按「重置战斗」再来"
		"lose":
			return "你倒下了…按「重置战斗」再来"
	return ""


# ---------------------------------------------------------------- 输入

func _input(event: InputEvent) -> void:
	if _model == null:
		return
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if not key.pressed or key.echo:
			return
		# 1) 交锋窗口优先：方向键/WASD = 走 1 格（闪避/弹反）
		if _window_active and not _window_done:
			var wdir: Vector2i = _key_to_dir(key.keycode)
			if wdir != Vector2i.ZERO:
				_window_move = wdir
				_window_done = true
				_board.update_window(_window_remaining, _window_move)
			return
		# 2) 玩家回合
		if key.keycode == KEY_ESCAPE:
			_on_reset_pressed()
			return
		if _busy or _model.phase != "player":
			return
		var dir: Vector2i = _key_to_dir(key.keycode)
		if dir != Vector2i.ZERO:
			send_command(MovePlayerCommand.new(dir))
			_after_player_action()
		elif key.keycode == KEY_J:
			send_command(AttackCommand.new())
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


# ---------------------------------------------------------------- 敌方阶段（含交锋窗口）

func _after_player_action() -> void:
	if _model.phase != "enemy":
		return
	_busy = true
	await _run_enemy_phase()
	_busy = false
	_refresh()


func _run_enemy_phase() -> void:
	var guard: int = 0
	while _model.phase == "enemy" and guard < 32:
		guard += 1
		var pending: Dictionary = _model.next_pending_enemy()
		if pending.is_empty():
			break
		var eid: int = int(pending.get("id", -1))
		var intent: Dictionary = pending.get("intent", {})
		var move: Vector2i = Vector2i.ZERO
		if String(intent.get("kind", "")) == "attack":
			move = await _open_window(pending)
		send_command(ResolveEnemyActionCommand.new(eid, move))
		_refresh()


func _open_window(enemy: Dictionary) -> Vector2i:
	var intent: Dictionary = enemy.get("intent", {})
	var cells_raw: Variant = intent.get("cells", null)
	var cells: Array[Vector2i] = []
	if cells_raw is Array:
		var raw: Array = cells_raw
		for c: Variant in raw:
			cells.append(c as Vector2i)
	_window_active = true
	_window_done = false
	_window_remaining = WINDOW_TIME
	_window_move = Vector2i.ZERO
	_board.set_window(cells, WINDOW_TIME)
	while not _window_done:
		await get_tree().process_frame
	_window_active = false
	_board.clear_window()
	return _window_move


func _process(delta: float) -> void:
	if not _window_active or _window_done:
		return
	_window_remaining -= delta
	_board.update_window(_window_remaining, _window_move)
	if _window_remaining <= 0.0:
		_window_done = true


# ---------------------------------------------------------------- 按钮 / 日志

func _on_reset_pressed() -> void:
	if _window_active:
		_window_done = true
	_logs.clear()
	send_command(SetupBattleCommand.new("demo_room"))
	_refresh()


func _on_back_pressed() -> void:
	send_command(ReturnToMainCommand.new())


func _on_battle_log(event: BattleLogEvent) -> void:
	_logs.append(event.text)
	while _logs.size() > 6:
		_logs.pop_front()
	if _log_label != null:
		_log_label.text = "\n".join(_logs)
