class_name BattleModel
extends GxModel
## 战斗状态：12×8 棋盘（墙 / 充能格）、玩家（位置/朝向/HP/共享能量/当前武器）、敌人（位置/HP/意图/硬直）、回合与阶段。
## 阶段 phase：player（等玩家行动）/ enemy（敌方行动中，由表现层逐个结算）/ win / lose。
## 只存状态与读写方法；移动、消除、伤害、意图等规则在 BattleSystem / Command。

const ENERGY_MAX := 10

var revision := GxBindableProperty.new(0)

var level_id := ""
var width := 0
var height := 0
var phase := "player"
var turn := 0

var player_pos := Vector2i.ZERO
var facing := Vector2i(1, 0)
var player_hp := 100
var player_max_hp := 100
var energy := 0
var equipped_color := ""

var rng := RandomNumberGenerator.new()

var _walls: Dictionary = {}
var _charge: Dictionary = {}
var _enemies: Array[Dictionary] = []
var _acted: Array[int] = []
var _next_id := 1

const DIRS4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


func new_id() -> int:
	var id: int = _next_id
	_next_id += 1
	return id


## 重置为一关的初始空状态（具体格子由 SetupBattleCommand 填）。
func begin_level(p_level_id: String, p_width: int, p_height: int) -> void:
	level_id = p_level_id
	width = p_width
	height = p_height
	phase = "player"
	turn = 0
	player_pos = Vector2i.ZERO
	facing = Vector2i(1, 0)
	player_hp = 100
	player_max_hp = 100
	energy = 0
	equipped_color = ""
	_walls.clear()
	_charge.clear()
	_enemies.clear()
	_acted.clear()
	_next_id = 1
	_bump()


func in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.y >= 0 and pos.x < width and pos.y < height


func is_wall(pos: Vector2i) -> bool:
	return _walls.has(pos)


func add_wall(pos: Vector2i) -> void:
	_walls[pos] = true
	_bump()


func tile_color(pos: Vector2i) -> String:
	var col: Variant = _charge.get(pos, null)
	if col is String:
		return col
	return ""


func set_charge(pos: Vector2i, color: String) -> void:
	_charge[pos] = color
	_bump()


func clear_charge(pos: Vector2i) -> void:
	_charge.erase(pos)
	_bump()


func get_charge_cells() -> Dictionary:
	return _charge.duplicate()


func enemy_at(pos: Vector2i, ignore_id: int = -1) -> Dictionary:
	for enemy: Dictionary in _enemies:
		if int(enemy.get("id", -1)) == ignore_id:
			continue
		if enemy.get("pos", Vector2i.ZERO) == pos:
			return enemy.duplicate(true)
	return {}


func enemy_by_id(id: int) -> Dictionary:
	for enemy: Dictionary in _enemies:
		if int(enemy.get("id", -1)) == id:
			return enemy.duplicate(true)
	return {}


func get_enemies() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for enemy: Dictionary in _enemies:
		out.append(enemy.duplicate(true))
	return out


func enemy_count() -> int:
	return _enemies.size()


func add_enemy(kind: String, pos: Vector2i, hp: int, period: int, intent: Dictionary = {}) -> int:
	var id: int = new_id()
	_enemies.append({
		"id": id,
		"type": kind,
		"pos": pos,
		"hp": hp,
		"max_hp": hp,
		"period": period,
		"counter": maxi(0, period - 1),
		"staggered": false,
		"intent": intent.duplicate(true),
	})
	_bump()
	return id


## 扣血；返回是否已死亡（死亡即从列表移除）。
func damage_enemy(id: int, amount: int) -> bool:
	for i: int in range(_enemies.size()):
		if int(_enemies[i].get("id", -1)) == id:
			_enemies[i]["hp"] = int(_enemies[i].get("hp", 0)) - amount
			if int(_enemies[i]["hp"]) <= 0:
				_enemies.remove_at(i)
				_bump()
				return true
			_bump()
			return false
	return false


func set_enemy_pos(id: int, pos: Vector2i) -> void:
	for enemy: Dictionary in _enemies:
		if int(enemy.get("id", -1)) == id:
			enemy["pos"] = pos
			_bump()
			return


func set_enemy_counter(id: int, value: int) -> void:
	for enemy: Dictionary in _enemies:
		if int(enemy.get("id", -1)) == id:
			enemy["counter"] = value
			_bump()
			return


func set_enemy_intent(id: int, intent: Dictionary) -> void:
	for enemy: Dictionary in _enemies:
		if int(enemy.get("id", -1)) == id:
			enemy["intent"] = intent.duplicate(true)
			_bump()
			return


func set_enemy_staggered(id: int, value: bool) -> void:
	for enemy: Dictionary in _enemies:
		if int(enemy.get("id", -1)) == id:
			enemy["staggered"] = value
			_bump()
			return


## 下一次敌方阶段里第一个还没行动的敌人；全部行动完返回空字典。
func next_pending_enemy() -> Dictionary:
	for enemy: Dictionary in _enemies:
		if not _acted.has(int(enemy.get("id", -1))):
			return enemy.duplicate(true)
	return {}


func mark_acted(id: int) -> void:
	if not _acted.has(id):
		_acted.append(id)
	_bump()


func clear_acted() -> void:
	_acted.clear()
	_bump()


func all_acted() -> bool:
	for enemy: Dictionary in _enemies:
		if not _acted.has(int(enemy.get("id", -1))):
			return false
	return true


func set_phase(value: String) -> void:
	phase = value
	_bump()


func set_turn(value: int) -> void:
	turn = value
	_bump()


func set_player_pos(pos: Vector2i) -> void:
	player_pos = pos
	_bump()


func set_facing(dir: Vector2i) -> void:
	facing = dir
	_bump()


func set_energy(value: int) -> void:
	energy = clampi(value, 0, ENERGY_MAX)
	_bump()


func set_equipped(color: String) -> void:
	equipped_color = color
	_bump()


func set_player_hp(value: int) -> void:
	player_hp = clampi(value, 0, player_max_hp)
	_bump()


func set_player_max_hp(value: int) -> void:
	player_max_hp = value
	_bump()


func damage_player(amount: int) -> void:
	set_player_hp(player_hp - amount)


func _bump() -> void:
	revision.set_value(int(revision.get_value()) + 1)
