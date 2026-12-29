class_name BattleModel
extends GxModel
## 战斗状态：棋盘色块盘（墙 / 引力墙 / 三色色块 + 空白格）、玩家（位置/朝向/HP/共享能量/当前武器）、
## 敌人（位置/HP/意图/硬直）、回合与阶段。
## 色块是有限的：`_charge` 里只存当前还带颜色的格子，没有颜色的空格就是「空白格」
## （可走、无颜色、不参与四消，`tile_color` 返回空字符串）。
## 阶段 phase：player（等玩家行动）/ enemy（敌方行动中，由表现层逐个结算）/ win / lose。
## 只存状态与读写方法；移动、消除、伤害、意图等规则在 BattleSystem / Command。

const ENERGY_MAX := 10
## 空格弹反的耗能：窗口里按空格弹反成功就扣这么多能量（只受能量限制，不占借步额度）。
const PARRY_COST := 1
## 死亡宝箱在 LootModel 里的容器 id 起点（9000 起，避开场景容器的 0..4）。
const CHEST_CONTAINER_BASE := 9000
## 污染（惩罚）色块消掉后挂上的负面状态：状态 id（见 BattleCatalog.STATUSES）、每清掉 1 格增加的回合数、
## 同一状态叠加的剩余回合上限（防止连清多格直接锁死整局）。
const PENALTY_STATUS_ID := "drag"
const PENALTY_STATUS_TURNS := 2
const STATUS_MAX_TURNS := 6

var revision := GxBindableProperty.new(0)

## 整备跨场景保留；探索数据每次出击重置。
var selected_room: RaidRoom
var kit := Vector3i(0, 1, 0)
var has_gear := false
var pads := {}
var devices := {}
var explored := {}
var reveal_radius := 0
var level_id := ""
var width := 0
var height := 0
var phase := "player"
var turn := 0
var turn_limit := 0
var exit_cell := Vector2i(-1, -1)
var exit_progress := 0
var exit_required := 0
var start_uids: Array[int] = []
var report: Dictionary = {}

var player_pos := Vector2i.ZERO
var facing := Vector2i(1, 0)
var player_hp := 100
var player_max_hp := 100
var energy := 0
var equipped_color := ""

## 借步额度：每个敌方阶段只有 1 次（一回合两动：1 次正常行动 + 最多 1 次借步）。
## 窗口里按了方向键就算用掉额度（走没走成都算），防止无脑连按。空格弹反不占这个额度。
var borrow_available := false
## 完美闪避的奖励：下次攻击伤害 +50%（由 AttackCommand 取用并清掉）。
var dodge_bonus_ready := false
## 玩家负面状态：{状态 id: 剩余回合数}（见 BattleCatalog.STATUSES）。效果在 BattleSystem 查询，
## 剩余回合由 tick_statuses 在每次玩家行动结算后 −1。
var statuses: Dictionary = {}

## 战斗与搜刮打通：进本局前从背包带进来的消耗品（{uid, def_id}），用掉就从这里和背包里
## 一起移除；reward_granted 防止胜利奖励在 phase 停在 "win" 期间被反复发放。
var loadout: Array[Dictionary] = []
var reward_granted := false

var rng := RandomNumberGenerator.new()

var _walls: Dictionary = {}
## 引力墙：{Vector2i 格: 方向字符 "v"/"^"/"<"/">"}；引力墙同时登记在 `_walls` 里（挡路、不参与四消）。
var _gravity: Dictionary = {}
var _charge: Dictionary = {}
## 污染（惩罚）色块标记：{Vector2i: true}。格子在 `_charge` 里仍是一个普通同色块（参与四消、
## 受引力滑落），只是被清掉时不给能量并挂负面状态。
var _penalty: Dictionary = {}
## 传送门色块：{Vector2i: pair_id}（按行序两两配对，pair_id 从 0 起）。未打开前也只是普通同色块。
var _portal_pair: Dictionary = {}
## 已打开的传送门：{Vector2i: true}（对应格子的 `_charge` 已清空：可站立、不挡人也不挡色块滑落）。
var _portals_open: Dictionary = {}
## 本拍刚挂上的状态：下一次 tick_statuses 不减（「持续 N 回合」= 之后 N 次行动生效，不含触发当拍）。
var _fresh_statuses: Dictionary = {}
var _enemies: Array[Dictionary] = []
var _acted: Array[int] = []
var _next_id := 1
## 敌人死亡后留在倒下位置的「死亡宝箱」（{id, container_id, pos, type}）；具体战利品在 LootModel 的对应容器里。
var _chests: Array[Dictionary] = []
var _next_chest_id := 1
var _box_at: Dictionary = {}

const DIRS4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
## 引力墙字符 → 吸力方向（色块被吸着移动的方向）。`v` 墙在下方把同列色块向下吸，`<` 墙在左侧把同行色块向左吸，
## 以此类推；`^` 向上、`>` 向右。
const GRAVITY_PULL := {
	"v": Vector2i(0, 1),
	"^": Vector2i(0, -1),
	"<": Vector2i(-1, 0),
	">": Vector2i(1, 0),
}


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
	turn_limit = 0
	exit_cell = Vector2i(-1, -1)
	exit_progress = 0
	exit_required = 0
	start_uids.clear()
	report.clear()
	_reset_field()
	player_pos = Vector2i.ZERO
	facing = Vector2i(1, 0)
	player_hp = 100
	player_max_hp = 100
	energy = 0
	equipped_color = ""
	borrow_available = false
	dodge_bonus_ready = false
	loadout.clear()
	reward_granted = false
	_walls.clear()
	_gravity.clear()
	_charge.clear()
	_penalty.clear()
	_portal_pair.clear()
	_portals_open.clear()
	statuses.clear()
	_fresh_statuses.clear()
	_enemies.clear()
	_acted.clear()
	_next_id = 1
	_chests.clear()
	_box_at.clear()
	_next_chest_id = 1
	_bump()


func select_deployment(room: RaidRoom, slots: Vector3i) -> void:
	selected_room = room
	kit = slots
	_bump()


func _reset_field() -> void:
	pads.clear()
	devices.clear()
	explored.clear()
	reveal_radius = 0
	has_gear = false


func _reveal() -> void:
	if reveal_radius <= 0:
		return
	for y: int in range(maxi(0, player_pos.y - reveal_radius), mini(height, player_pos.y + reveal_radius + 1)):
		for x: int in range(maxi(0, player_pos.x - reveal_radius), mini(width, player_pos.x + reveal_radius + 1)):
			var cell := Vector2i(x, y)
			if cell.distance_squared_to(player_pos) <= reveal_radius * reveal_radius:
				explored[cell] = true


func known(cell: Vector2i) -> bool:
	return reveal_radius == 0 or explored.has(cell)


func weapon_damage() -> int:
	var damage := int(BattleCatalog.weapon(equipped_color).get("damage", 0))
	if has_gear and kit.z == 0 and equipped_color == BattleCatalog.COLOR_ORDER[kit.x]:
		damage += 10
	return damage


func in_raid() -> bool:
	return turn_limit > 0


func configure_raid(room: RaidRoom, items: Array[Dictionary]) -> void:
	turn_limit = room.turn_limit
	exit_cell = room.exit_cell
	exit_required = room.exit_turns
	for item: Dictionary in items:
		start_uids.append(int(item.get("uid", -1)))
	var all := room.features()
	for cell: Vector2i in all:
		var kind: String = all[cell]
		if kind in TurnDevices.RULES:
			devices[cell] = kind
		elif kind in RaidRoom.PADS:
			pads[cell] = kind
		elif not kind in RaidRoom.UNITS:
			_box_at[cell] = true
			var seq := _chests.size()
			_chests.append({"id": seq, "container_id": CHEST_CONTAINER_BASE + seq, "pos": cell, "tier": kind, "type": "cache"})
	_next_chest_id = maxi(1, _chests.size())
	reveal_radius = 9 if width > 16 or height > 10 else 0
	_reveal()
	has_gear = true
	player_max_hp = FieldKit.HP[kit.y]
	player_hp = player_max_hp
	energy = FieldKit.ENERGY[kit.y]
	equipped_color = BattleCatalog.COLOR_ORDER[kit.x]
	_bump()


func chest_in_reach(cid: int) -> bool:
	for chest: Dictionary in _chests:
		if int(chest.get("container_id", -1)) == cid:
			var delta: Vector2i = chest["pos"] - player_pos
			return absi(delta.x) + absi(delta.y) <= 1
	return false


func in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.y >= 0 and pos.x < width and pos.y < height


func is_wall(pos: Vector2i) -> bool:
	return _walls.has(pos)


func add_wall(pos: Vector2i) -> void:
	_walls[pos] = true
	_bump()


## 登记一面引力墙：既是墙（挡住移动/射线/色块，不参与四消），又按方向字符持续吸附范围内的同线色块。
func add_gravity_wall(pos: Vector2i, kind: String) -> void:
	if not GRAVITY_PULL.has(kind):
		return
	_walls[pos] = true
	_gravity[pos] = kind
	_bump()


## 这一格是不是引力墙。
func is_gravity_wall(pos: Vector2i) -> bool:
	return _gravity.has(pos)


## 引力墙的方向字符（不是引力墙返回空字符串）。
func gravity_kind(pos: Vector2i) -> String:
	var kind: Variant = _gravity.get(pos, null)
	return kind if kind is String else ""


## 引力墙的吸力方向（不是引力墙返回 Vector2i.ZERO）。
func gravity_pull(pos: Vector2i) -> Vector2i:
	return GRAVITY_PULL.get(gravity_kind(pos), Vector2i.ZERO)


## 场上所有引力墙的副本 {Vector2i: 方向字符}。
func get_gravity_cells() -> Dictionary:
	return _gravity.duplicate()


## 色块颜色；空白格返回空字符串 ""（可走、无颜色、不参与四消）。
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


## 登记一格污染（惩罚）色块：同色块 + 污染标记（消掉时不给能量并挂负面状态）。
func add_penalty_tile(pos: Vector2i, color: String) -> void:
	_charge[pos] = color
	_penalty[pos] = true
	_bump()


## 这一格是不是污染（惩罚）色块。
func is_penalty_tile(pos: Vector2i) -> bool:
	return _penalty.has(pos)


## 清掉污染标记（色块被消掉时由 BattleSystem 调用）。
func remove_penalty(pos: Vector2i) -> void:
	if _penalty.has(pos):
		_penalty.erase(pos)
		_bump()


## 场上所有污染色块的位置。
func get_penalty_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for key: Variant in _penalty.keys():
		if key is Vector2i:
			out.append(key as Vector2i)
	return out


## 登记一格传送门色块：同色块 + 门标记（pair_id 相同的两格是一对，由按行序两两配对得到）。
func add_portal_tile(pos: Vector2i, color: String, pair_id: int) -> void:
	_charge[pos] = color
	_portal_pair[pos] = pair_id
	_bump()


## 这一格有没有传送门色块（未打开或已打开都算：已打开的门仍占着这一格作为门）。
func is_portal_tile(pos: Vector2i) -> bool:
	return _portal_pair.has(pos)


## 传送门色块的配对编号；不是门色块返回 -1。
func portal_pair_id(pos: Vector2i) -> int:
	var raw: Variant = _portal_pair.get(pos, -1)
	return int(raw) if raw is int else -1


## 同对的另一扇门色块在哪一格；没配对返回 (-1,-1)。
func portal_partner(pos: Vector2i) -> Vector2i:
	if not _portal_pair.has(pos):
		return Vector2i(-1, -1)
	var pid: int = portal_pair_id(pos)
	for key: Variant in _portal_pair.keys():
		if key is Vector2i and key != pos and int(_portal_pair[key]) == pid:
			return key as Vector2i
	return Vector2i(-1, -1)


## 把 pos 上的门色块打开：清色后原地生成传送门。不是门色块 / 已打开时不做事。
func open_portal(pos: Vector2i) -> void:
	if not _portal_pair.has(pos) or _portals_open.has(pos):
		return
	_portals_open[pos] = true
	_bump()


## 这一格的门是否已打开。
func is_portal_open(pos: Vector2i) -> bool:
	return _portals_open.has(pos)


## 这一格的门是否已连通：自己打开 + 同对的对端也打开。
func portal_ready(pos: Vector2i) -> bool:
	if not _portals_open.has(pos):
		return false
	var partner: Vector2i = portal_partner(pos)
	return partner != Vector2i(-1, -1) and _portals_open.has(partner)


## 从 pos 踩进传送门会被传到哪一格：已连通 → 对端格；否则 (-1,-1)。
## （这里只看门本身；对端格被敌人/宝箱占着不能落脚的检查在 BattleSystem.portal_destination。）
func portal_destination(pos: Vector2i) -> Vector2i:
	if not portal_ready(pos):
		return Vector2i(-1, -1)
	return portal_partner(pos)


## 场上所有传送门色块与开合状态（按行序）：[{pos, pair, open, ready, partner}]（给表现层画）。
func get_portals() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var keys: Array = _portal_pair.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	for key: Variant in keys:
		if key is Vector2i:
			var pos: Vector2i = key as Vector2i
			out.append({
				"pos": pos,
				"pair": portal_pair_id(pos),
				"open": _portals_open.has(pos),
				"ready": portal_ready(pos),
				"partner": portal_partner(pos),
			})
	return out


## 引力滑落：色块从 from 滑到 to 时，把它附带的标记（污染 / 未打开的门）一起搬过去。
func move_tile_marker(from: Vector2i, to: Vector2i) -> void:
	var changed: bool = false
	if _penalty.has(from):
		_penalty.erase(from)
		_penalty[to] = true
		changed = true
	if _portal_pair.has(from) and not _portals_open.has(from):
		var pid: Variant = _portal_pair[from]
		_portal_pair.erase(from)
		_portal_pair[to] = pid
		changed = true
	if changed:
		_bump()


## 玩家是否正带着某个负面状态。
func has_status(id: String) -> bool:
	return int(statuses.get(id, 0)) > 0


## 某个负面状态还剩几回合（没有返回 0）。
func status_turns(id: String) -> int:
	return int(statuses.get(id, 0))


## 挂 / 叠加负面状态：剩余回合 +turns，封顶 STATUS_MAX_TURNS；本拍不递减（见 tick_statuses）。
func add_status(id: String, turns: int) -> void:
	if turns <= 0:
		return
	statuses[id] = mini(STATUS_MAX_TURNS, int(statuses.get(id, 0)) + turns)
	_fresh_statuses[id] = true
	_bump()


## 一次玩家行动结算完：所有状态剩余回合 −1（到 0 移除）；本拍刚挂上的状态本拍不扣。
func tick_statuses() -> void:
	var changed: bool = false
	for id: Variant in statuses.keys():
		if _fresh_statuses.has(id):
			_fresh_statuses.erase(id)
			continue
		var left: int = int(statuses[id]) - 1
		if left <= 0:
			statuses.erase(id)
		else:
			statuses[id] = left
		changed = true
	if changed:
		_bump()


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
		## 是否已发现玩家：开局 false（休眠，意图 dormant）；玩家走进触发范围（aggro_range）或打伤它才警觉，
		## 一旦警觉就保持警觉，之后照常追击/攻击。
		"alerted": false,
		"intent": intent.duplicate(true),
	})
	_bump()
	return id


## 扣血；返回是否已死亡（死亡即从列表移除，并在原地留下一只死亡宝箱）。
## 挨了打就一定会警觉（哪怕它在触发范围外）。
func damage_enemy(id: int, amount: int) -> bool:
	for i: int in range(_enemies.size()):
		if int(_enemies[i].get("id", -1)) == id:
			_enemies[i]["alerted"] = true
			_enemies[i]["hp"] = int(_enemies[i].get("hp", 0)) - amount
			if int(_enemies[i]["hp"]) <= 0:
				_record_death(_enemies[i])
				_enemies.remove_at(i)
				_bump()
				return true
			_bump()
			return false
	return false


func _record_death(enemy: Dictionary) -> void:
	_box_at[enemy["pos"]] = true
	pads.erase(enemy.get("pos", Vector2i.ZERO))
	var seq: int = _next_chest_id
	_next_chest_id += 1
	_chests.append({
		"id": seq,
		"container_id": CHEST_CONTAINER_BASE + seq,
		"pos": enemy.get("pos", Vector2i.ZERO),
		"type": String(enemy.get("type", "")),
	})


## 场上所有死亡宝箱的副本（按死亡顺序）。
func get_chests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for chest: Dictionary in _chests:
		out.append(chest.duplicate(true))
	return out


## 这一格有没有死亡宝箱（宝箱是障碍物：不能走进去、挡住直线攻击）。
func has_chest_at(pos: Vector2i) -> bool:
	return _box_at.has(pos)


## 离 pos 最近、曼哈顿距离 <= distance 的死亡宝箱（找不到返回空字典）。
## 宝箱本身是障碍物（不能站上去），所以交互距离一般是 1（相邻四格）。
func chest_near(pos: Vector2i, distance: int = 1) -> Dictionary:
	var best: Dictionary = {}
	var best_d: int = distance + 1
	for chest: Dictionary in _chests:
		var cpos: Vector2i = chest.get("pos", Vector2i.ZERO)
		var d: int = absi(cpos.x - pos.x) + absi(cpos.y - pos.y)
		if d <= distance and d < best_d:
			best_d = d
			best = chest.duplicate(true)
	return best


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


func set_enemy_alerted(id: int, value: bool) -> void:
	for enemy: Dictionary in _enemies:
		if int(enemy.get("id", -1)) == id:
			if bool(enemy.get("alerted", false)) == value:
				return
			enemy["alerted"] = value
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
	if value != "enemy":
		borrow_available = false
	_bump()


## 玩家行动结束、进入敌方阶段：清空「本阶段已行动」并补满每阶段 1 次的借步额度。
func begin_enemy_phase() -> void:
	phase = "enemy"
	_acted.clear()
	borrow_available = true
	_bump()


## 用掉本敌方阶段的借步额度（窗口里按了方向键就算用掉）。
func consume_borrow() -> void:
	if borrow_available:
		borrow_available = false
		_bump()


## 设置/清除闪避奖励（完美闪避触发）。
func set_dodge_bonus(value: bool) -> void:
	dodge_bonus_ready = value
	_bump()


## 取用闪避奖励：返回本次攻击是否带 +50% 增伤，并清掉标记。
func consume_dodge_bonus() -> bool:
	if not dodge_bonus_ready:
		return false
	dodge_bonus_ready = false
	_bump()
	return true


func set_turn(value: int) -> void:
	turn = value
	_bump()


func set_player_pos(pos: Vector2i) -> void:
	if pos != exit_cell:
		exit_progress = 0
	player_pos = pos
	_reveal()
	if pads.has(pos):
		var effect: String = pads[pos]
		pads.erase(pos)
		match effect:
			"med":
				set_player_hp(player_hp + 30)
			"spike":
				damage_player(12)
			"power":
				set_energy(energy + 5)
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


## 设置本局带进来的补给（最多几件由调用方决定，这里只管存取）。
func set_loadout(items: Array[Dictionary]) -> void:
	loadout.clear()
	for item: Dictionary in items:
		loadout.append(item.duplicate())
	_bump()


func get_loadout() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in loadout:
		out.append(item.duplicate())
	return out


func loadout_item(slot: int) -> Dictionary:
	if slot < 0 or slot >= loadout.size():
		return {}
	return loadout[slot].duplicate()


## 用掉（移除）第 slot 个补给，返回被移除的那件；越界返回空字典。
func remove_loadout_slot(slot: int) -> Dictionary:
	if slot < 0 or slot >= loadout.size():
		return {}
	var removed: Dictionary = loadout[slot]
	loadout.remove_at(slot)
	_bump()
	return removed


func set_reward_granted(value: bool) -> void:
	reward_granted = value
	_bump()


func _bump() -> void:
	revision.set_value(int(revision.get_value()) + 1)
