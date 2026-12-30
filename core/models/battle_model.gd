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
## 当前正在玩的关卡（主图，或进入副本后的子关卡）。selected_room 始终是大厅那次出击选的主图。
var active_room: RaidRoom
## 任务记录独立于子关卡快照，只在主图响应目标，重新出击时全部重建。
var quest_jobs: Dictionary = {}
var quest_items: Dictionary = {}
var quest_targets: Dictionary = {}
var quest_done: Dictionary = {}
var quest_skipped: Array = []
## 副本入口（v1.0）：{Vector2i 入口格: 子关卡资源路径}，来自当前关卡的 RaidRoom.sub_portals。
var sub_portals: Dictionary = {}
var kit := Vector3i(0, 1, 0)
var has_gear := false
var pads := {}
var devices := {}
## 场上随机散布的回合道具（延时罐等）：{Vector2i 格: 拾取物 id}。开局由 configure_raid 按
## RaidRoom.turn_pickups 从空地随机抽格摆放；玩家踩上去即拾取（set_player_pos 里加行动时限）。
var pickups := {}
var explored := {}
var reveal_radius := 0
## 天气强制的可见半径（v1.3 修订）：0 = 不限制；雾天 = 4（只看得清玩家周围一圈，圈外连已探明格也看不见）。
## 与 reveal_radius（大图探索迷雾半径 9）独立：雾天覆盖它。
var sight_radius := 0
## 天气（v1.3）：来自 RaidRoom.weather（"clear"/"rain"/"fog"/"heat"/"cold"）；整局固定，只改数值
## （动态地形持续拍数 / 元素射程 / 视野半径），见 WeatherCatalog。副本用子关卡自己的 weather。
var weather: String = "clear"
var level_id := ""
var width := 0
var height := 0
var phase := "player"
var turn := 0
var turn_limit := 0
var exit_cell := Vector2i(-1, -1)
var exit_progress := 0
var exit_required := 0
## 撤离点开放条件（v1.1）：来自 RaidRoom.exit_conditions；空 = 无条件开放。判定在 BattleSystem.exit_unmet / exit_is_open。
var exit_conditions: Array = []
## 世界标记（v1.1）：{名称: true}，如 "gate_open"（闸门已开）。撤离条件 type=flag 读它；
## 以后闸门 / 开关 / 事件用 set_flag 写入；随主图快照保存 / 恢复（进副本前冻结）。
var flags: Dictionary = {}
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
## 回合道具随机散布专用 RNG（与掉落用的 rng 分开，摆放顺序不会影响宝箱/奖励的随机序列）。
var pickup_rng := RandomNumberGenerator.new()

var _walls: Dictionary = {}
## 引力墙：{Vector2i 格: 方向字符 "v"/"^"/"<"/">"}；引力墙同时登记在 `_walls` 里（挡路、不参与四消）。
var _gravity: Dictionary = {}
## 特殊地形（v1.0）：{Vector2i 格: 地形 id "water"/"swamp"/"lava"}；
## v1.3 起新增动态地形 "ice"/"steam"/"fire"（由元素道具生成，见 TerrainCatalog）。
## 只有岩浆登记在 `_walls` 里（挡路 / 射线 / 四消连线 / 引力滑落）；水 / 蒸汽 / 火只挡步行（BattleSystem.is_free_cell）。
var _terrain: Dictionary = {}
## 动态地形的剩余拍数（v1.3）：{Vector2i 格: 剩余拍数}（只对 ice / steam / fire 有值；每次有效行动后 tick_terrain 递减）。
var _terrain_turns: Dictionary = {}
## 本拍刚生成 / 刷新的动态地形：紧跟着的同一次行动结算不扣它一拍（与「滞重」触发当拍不扣同一口径）。
var _fresh_terrain: Dictionary = {}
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
## 和平状态的中立者（拾荒客等）：[{id, type, pos, hp, max_hp, period, traded, stock}]。
## 被激怒后转成 `_enemies` 里的敌人（带 neutral=true / traded / stock / provoked_left / origin_id）；
## 冷静后由 BattleSystem.tick_neutral_tempers 迁回这里；逃跑则直接移除。
var _neutrals: Array[Dictionary] = []
## 副本上下文（v1.0）：_sub_active = 当前在副本里（主图时钟冻结）；_sub_return 存主图快照
## {"battle": 战斗盘快照, "loot": 容器快照, "portal": 主图入口格}，退出副本时由 ExitSubRoomCommand 恢复。
var _sub_active := false
var _sub_return: Dictionary = {}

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
	exit_conditions.clear()
	flags.clear()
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
	_terrain.clear()
	_terrain_turns.clear()
	_fresh_terrain.clear()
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
	_neutrals.clear()
	weather = WeatherCatalog.DEFAULT_ID
	_bump()


func select_deployment(room: RaidRoom, slots: Vector3i) -> void:
	selected_room = room
	kit = slots
	_bump()


func _reset_field() -> void:
	pads.clear()
	devices.clear()
	pickups.clear()
	sub_portals.clear()
	explored.clear()
	reveal_radius = 0
	sight_radius = 0
	has_gear = false


## 天气视野（v1.3 修订）：大图保留探索迷雾半径 9；雾天再叠一个强制可见半径（`sight_radius = 4`，
## 小图大图都生效：只看得清玩家周围一圈，圈外不可见）。见 WeatherCatalog.sight_radius。
func _refresh_weather_sight() -> void:
	reveal_radius = 9 if width > 16 or height > 10 else 0
	sight_radius = WeatherCatalog.sight_radius(weather)


func _reveal() -> void:
	if reveal_radius <= 0:
		return
	for y: int in range(maxi(0, player_pos.y - reveal_radius), mini(height, player_pos.y + reveal_radius + 1)):
		for x: int in range(maxi(0, player_pos.x - reveal_radius), mini(width, player_pos.x + reveal_radius + 1)):
			var cell := Vector2i(x, y)
			if cell.distance_squared_to(player_pos) <= reveal_radius * reveal_radius:
				explored[cell] = true


func known(cell: Vector2i) -> bool:
	if sight_radius > 0:
		return cell.distance_squared_to(player_pos) <= sight_radius * sight_radius
	return reveal_radius == 0 or explored.has(cell)


func weapon_damage() -> int:
	var damage := int(BattleCatalog.weapon(equipped_color).get("damage", 0))
	if has_gear and kit.z == 0 and equipped_color == BattleCatalog.COLOR_ORDER[kit.x]:
		damage += 10
	return damage


func in_raid() -> bool:
	return turn_limit > 0


func configure_raid(room: RaidRoom, items: Array[Dictionary]) -> void:
	active_room = room
	turn_limit = room.turn_limit
	exit_cell = room.exit_cell
	exit_required = room.exit_turns
	exit_conditions.clear()
	for raw: Variant in room.exit_conditions:
		if raw is Dictionary:
			exit_conditions.append((raw as Dictionary).duplicate(true))
	for key: Variant in room.sub_portals:
		if key is Vector2i:
			sub_portals[key] = String(room.sub_portals[key])
	for item: Dictionary in items:
		start_uids.append(int(item.get("uid", -1)))
	var all := room.features()
	for cell: Vector2i in all:
		var kind: String = all[cell]
		if kind in TurnDevices.RULES:
			devices[cell] = kind
		elif kind in RaidRoom.PADS:
			pads[cell] = kind
		elif kind in RaidRoom.NEUTRALS or kind in RaidRoom.UNITS:
			pass
		elif not kind in RaidRoom.UNITS:
			_box_at[cell] = true
			var seq := _chests.size()
			_chests.append({"id": seq, "container_id": CHEST_CONTAINER_BASE + seq, "pos": cell, "tier": kind, "type": "cache"})
	_next_chest_id = maxi(1, _chests.size())
	# 回合道具（延时罐）：按 RaidRoom.turn_pickups 的数量从空地随机抽格摆放（位置每局随机）
	_place_turn_pickups(room)
	weather = WeatherCatalog.sanitize(room.weather)
	_terrain_turns.clear()
	_refresh_weather_sight()
	_reveal()
	# 失败结算会清空装备槽：没有合法整备时仍允许开一局（例如测试直接 SetupBattleCommand），
	# 但按无装备基线（生命 100 / 能量 0 / 无武器色）走，不能拿 -1 当索引取到数组末项。
	if FieldKit.valid(kit):
		has_gear = true
		player_max_hp = FieldKit.HP[kit.y]
		player_hp = player_max_hp
		energy = FieldKit.ENERGY[kit.y]
		equipped_color = BattleCatalog.COLOR_ORDER[kit.x]
	else:
		has_gear = false
		player_max_hp = 100
		player_hp = player_max_hp
		energy = 0
		equipped_color = ""
	_bump()


## 回合道具随机散布：从 RaidRoom.pickup_candidates()（空地、非墙、非特殊色块、非点位/出生/撤离）
## 里不重复地抽 room.turn_pickups 个格子，每个放一个延时罐。随机源是 pickup_rng（默认随机种子，每局不同；
## 测试可先设置 model.pickup_rng.seed 固定结果）。
func _place_turn_pickups(room: RaidRoom) -> void:
	if room == null or room.turn_pickups <= 0:
		return
	var pool: Array[Vector2i] = room.pickup_candidates()
	var count: int = mini(room.turn_pickups, pool.size())
	for i: int in range(count):
		var idx: int = pickup_rng.randi_range(0, pool.size() - 1)
		pickups[pool[idx]] = PickupCatalog.SCATTER_KIND
		pool.remove_at(idx)
	if count > 0:
		_bump()


## 这一格上的回合道具 id（没有返回 ""）。
func pickup_at(pos: Vector2i) -> String:
	var kind: Variant = pickups.get(pos, null)
	return kind if kind is String else ""


## 这一格有没有还没被拾取的回合道具。
func has_pickup_at(pos: Vector2i) -> bool:
	return pickups.has(pos)


## 场上还剩几个回合道具。
func pickup_count() -> int:
	return pickups.size()


## 场上剩余回合道具的副本 {Vector2i: id}（给表现层画）。
func get_pickups() -> Dictionary:
	return pickups.duplicate()


# ---------------------------------------------------------------- 世界标记（v1.1，撤离条件用）

## 设置 / 清除一个世界标记（如 "gate_open"：闸门已开）。以后闸门开关 / 事件在规则处调用它。
func set_flag(name: String, value: bool = true) -> void:
	if name.is_empty():
		return
	if value:
		flags[name] = true
	else:
		flags.erase(name)
	_bump()


func has_flag(name: String) -> bool:
	return bool(flags.get(name, false))


func get_flags() -> Dictionary:
	return flags.duplicate()


# ---------------------------------------------------------------- 副本（独立限时子关卡，v1.0）

## 这一格是不是副本入口（是就返回子关卡资源路径，否则 ""）。
func sub_portal_target(pos: Vector2i) -> String:
	var raw: Variant = sub_portals.get(pos, null)
	return String(raw) if raw is String else ""


## 当前是否在副本（子关卡）里：主图时钟与主图状态冻结，倒计时用子关卡自己的 turn_limit / turn。
func in_sub_room() -> bool:
	return _sub_active


## 副本退出后要恢复的主图快照（{battle, loot, portal}）；不在副本里返回空字典。
func sub_return_state() -> Dictionary:
	return _sub_return


func set_sub_context(active: bool, saved: Dictionary = {}) -> void:
	_sub_active = active
	_sub_return = {} if not active else saved.duplicate(true)
	_bump()


## 清掉副本上下文（重新开始一次出击 / 返回大厅时用；不恢复快照）。
func clear_sub_context() -> void:
	_sub_active = false
	_sub_return = {}
	_bump()


## 把当前已经铺好地形与单位的盘面配置成副本关卡（EnterSubRoomCommand 调用）：
## 读 room 的点位 / 机关 / 回合道具 / 迷雾，设它自己的行动时限（turn 从 0 起）与返回信标（exit_cell）。
## 不改玩家的血量 / 能量 / 当前武器 / 补给栏 / 起手物品清单（这些由命令在调用前后搬运）。
func configure_sub_room(room: RaidRoom) -> void:
	if room == null:
		return
	active_room = room
	turn = 0
	turn_limit = room.turn_limit
	exit_cell = room.exit_cell
	exit_required = room.exit_turns
	exit_progress = 0
	exit_conditions.clear()
	flags.clear()
	phase = "player"
	statuses.clear()
	_fresh_statuses.clear()
	report.clear()
	borrow_available = false
	dodge_bonus_ready = false
	var all := room.features()
	for cell: Vector2i in all:
		var kind: String = all[cell]
		if kind in TurnDevices.RULES:
			devices[cell] = kind
		elif kind in RaidRoom.PADS:
			pads[cell] = kind
		elif kind in RaidRoom.NEUTRALS or kind in RaidRoom.UNITS:
			pass
		elif not kind in RaidRoom.UNITS:
			_box_at[cell] = true
			var seq := _chests.size()
			_chests.append({"id": seq, "container_id": CHEST_CONTAINER_BASE + seq, "pos": cell, "tier": kind, "type": "cache"})
	_next_chest_id = maxi(1, _chests.size())
	_place_turn_pickups(room)
	weather = WeatherCatalog.sanitize(room.weather)
	_terrain_turns.clear()
	_refresh_weather_sight()
	_reveal()
	sub_portals.clear()
	for key: Variant in room.sub_portals:
		if key is Vector2i:
			sub_portals[key] = String(room.sub_portals[key])
	_bump()


## 进入副本后把玩家自身状态搬进子关卡（begin_level 会把它们重置成默认值）：血量 / 上限 / 能量 / 当前武器 / 装备生效标记。
func carry_player_state(max_hp: int, hp: int, energy_value: int, equipped: String, gear_active: bool) -> void:
	player_max_hp = maxi(1, max_hp)
	player_hp = clampi(hp, 0, player_max_hp)
	energy = clampi(energy_value, 0, ENERGY_MAX)
	equipped_color = equipped
	has_gear = gear_active
	_bump()


## 把补给栏里背包已不存在的条目剪掉（副本里用掉 / 交出的消耗品，回主图恢复快照后不复活）。
func prune_loadout(pack: BackpackModel) -> void:
	if pack == null:
		return
	var changed: bool = false
	for i: int in range(loadout.size()):
		if loadout[i].is_empty():
			continue
		if pack.item_by_uid(int(loadout[i].get("uid", -1))).is_empty():
			loadout[i] = {}
			changed = true
	if changed:
		_bump()


## 捕获当前关卡的完整运行时状态（进副本前给主图拍快照；退出时原样恢复）。
## 不含 selected_room / kit（跨关卡保留）与 _sub_active / _sub_return（由命令管理）。
func capture_raid_snapshot() -> Dictionary:
	return {
		"active_room": active_room,
		"level_id": level_id, "width": width, "height": height,
		"has_gear": has_gear,
		"pads": pads.duplicate(true), "devices": devices.duplicate(true), "pickups": pickups.duplicate(true),
		"sub_portals": sub_portals.duplicate(true), "explored": explored.duplicate(true), "reveal_radius": reveal_radius,
		"sight_radius": sight_radius,
		"weather": weather,
		"phase": phase, "turn": turn, "turn_limit": turn_limit,
		"exit_cell": exit_cell, "exit_progress": exit_progress, "exit_required": exit_required,
		"exit_conditions": exit_conditions.duplicate(true), "flags": flags.duplicate(true),
		"start_uids": start_uids.duplicate(), "report": report.duplicate(true),
		"player_pos": player_pos, "facing": facing, "player_hp": player_hp, "player_max_hp": player_max_hp,
		"energy": energy, "equipped_color": equipped_color,
		"borrow_available": borrow_available, "dodge_bonus_ready": dodge_bonus_ready,
		"statuses": statuses.duplicate(true), "fresh_statuses": _fresh_statuses.duplicate(true),
		"loadout": loadout.duplicate(true), "reward_granted": reward_granted,
		"walls": _walls.duplicate(), "gravity": _gravity.duplicate(), "terrain": _terrain.duplicate(),
		"terrain_turns": _terrain_turns.duplicate(),
		"charge": _charge.duplicate(), "penalty": _penalty.duplicate(),
		"portal_pair": _portal_pair.duplicate(), "portals_open": _portals_open.duplicate(),
		"enemies": _enemies.duplicate(true), "acted": _acted.duplicate(), "next_id": _next_id,
		"chests": _chests.duplicate(true), "next_chest_id": _next_chest_id, "box_at": _box_at.duplicate(),
		"neutrals": _neutrals.duplicate(true),
	}


## 用快照原样恢复关卡状态；carry 里的玩家自身状态（血量 / 能量 / 当前武器）用副本带出来的最新值覆盖。
func restore_raid_snapshot(snap: Dictionary, carry: Dictionary = {}) -> void:
	if snap.is_empty():
		return
	active_room = snap.get("active_room", null)
	level_id = String(snap.get("level_id", ""))
	width = int(snap.get("width", 0))
	height = int(snap.get("height", 0))
	has_gear = bool(snap.get("has_gear", false))
	pads = _copy_dict(snap.get("pads", {}), true)
	devices = _copy_dict(snap.get("devices", {}), true)
	pickups = _copy_dict(snap.get("pickups", {}), true)
	sub_portals = _copy_dict(snap.get("sub_portals", {}), true)
	explored = _copy_dict(snap.get("explored", {}), true)
	reveal_radius = int(snap.get("reveal_radius", 0))
	sight_radius = int(snap.get("sight_radius", 0))
	weather = WeatherCatalog.sanitize(String(snap.get("weather", WeatherCatalog.DEFAULT_ID)))
	phase = String(snap.get("phase", "player"))
	turn = int(snap.get("turn", 0))
	turn_limit = int(snap.get("turn_limit", 0))
	exit_cell = snap.get("exit_cell", Vector2i(-1, -1))
	exit_progress = int(snap.get("exit_progress", 0))
	exit_required = int(snap.get("exit_required", 0))
	exit_conditions.clear()
	var raw_conditions: Variant = snap.get("exit_conditions", [])
	if raw_conditions is Array:
		for raw_cond: Variant in raw_conditions:
			if raw_cond is Dictionary:
				exit_conditions.append((raw_cond as Dictionary).duplicate(true))
	flags = _copy_dict(snap.get("flags", {}), true)
	start_uids.clear()
	var uids: Variant = snap.get("start_uids", [])
	if uids is Array:
		for raw_uid: Variant in uids:
			start_uids.append(int(raw_uid))
	report = _copy_dict(snap.get("report", {}), true)
	player_pos = snap.get("player_pos", Vector2i.ZERO)
	facing = snap.get("facing", Vector2i(1, 0))
	player_hp = int(snap.get("player_hp", 100))
	player_max_hp = int(snap.get("player_max_hp", 100))
	energy = int(snap.get("energy", 0))
	equipped_color = String(snap.get("equipped_color", ""))
	borrow_available = bool(snap.get("borrow_available", false))
	dodge_bonus_ready = bool(snap.get("dodge_bonus_ready", false))
	statuses = _copy_dict(snap.get("statuses", {}), true)
	_fresh_statuses = _copy_dict(snap.get("fresh_statuses", {}), true)
	loadout.clear()
	for item: Variant in snap.get("loadout", []):
		if item is Dictionary:
			loadout.append((item as Dictionary).duplicate(true))
	while loadout.size() < LOADOUT_SLOTS:
		loadout.append({})
	while loadout.size() > LOADOUT_SLOTS:
		loadout.pop_back()
	reward_granted = bool(snap.get("reward_granted", false))
	_walls = _copy_dict(snap.get("walls", {}), false)
	_gravity = _copy_dict(snap.get("gravity", {}), false)
	_terrain = _copy_dict(snap.get("terrain", {}), false)
	_terrain_turns = _copy_dict(snap.get("terrain_turns", {}), false)
	_charge = _copy_dict(snap.get("charge", {}), false)
	_penalty = _copy_dict(snap.get("penalty", {}), false)
	_portal_pair = _copy_dict(snap.get("portal_pair", {}), false)
	_portals_open = _copy_dict(snap.get("portals_open", {}), false)
	_enemies.clear()
	for raw_enemy: Variant in snap.get("enemies", []):
		if raw_enemy is Dictionary:
			_enemies.append((raw_enemy as Dictionary).duplicate(true))
	_acted.clear()
	for raw_acted: Variant in snap.get("acted", []):
		_acted.append(int(raw_acted))
	_next_id = int(snap.get("next_id", 1))
	_chests.clear()
	for raw_chest: Variant in snap.get("chests", []):
		if raw_chest is Dictionary:
			_chests.append((raw_chest as Dictionary).duplicate(true))
	_next_chest_id = int(snap.get("next_chest_id", 1))
	_box_at = _copy_dict(snap.get("box_at", {}), false)
	_neutrals.clear()
	for raw_neutral: Variant in snap.get("neutrals", []):
		if raw_neutral is Dictionary:
			_neutrals.append((raw_neutral as Dictionary).duplicate(true))
	if carry.has("player_hp"):
		player_hp = clampi(int(carry.get("player_hp", player_hp)), 0, player_max_hp)
	if carry.has("energy"):
		energy = clampi(int(carry.get("energy", energy)), 0, ENERGY_MAX)
	if carry.has("equipped_color"):
		equipped_color = String(carry.get("equipped_color", equipped_color))
	_bump()


func _copy_dict(value: Variant, deep: bool) -> Dictionary:
	if value is Dictionary:
		return (value as Dictionary).duplicate(deep)
	return {}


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


## 登记一格特殊地形（v1.0 水域 / 沼泽 / 岩浆；v1.3 动态地形冰 / 蒸汽 / 火；未知 id 忽略）。
## 岩浆同时算墙（不可通行、挡射线与四消连线）；其它地形只挡步行（BattleSystem.blocks_walk）。
func add_terrain(pos: Vector2i, kind: String) -> void:
	if not TerrainCatalog.has_terrain(kind):
		return
	_terrain[pos] = kind
	if TerrainCatalog.blocks(kind):
		_walls[pos] = true
	_bump()


## 改写 / 清除一格地形（v1.3，元素道具与计时到期用）：
##   kind == "" 清除地形；turns > 0 记入持续拍数（动态地形）；clear_color = true 时同时清掉该格色块
##   （燃素罐点普通格造着火：该格原来的色块被烧掉，火熄灭后留空格）。
func set_terrain(pos: Vector2i, kind: String, turns: int = 0, clear_color: bool = false, fresh: bool = false) -> void:
	if kind == "":
		_terrain.erase(pos)
	elif TerrainCatalog.has_terrain(kind):
		_terrain[pos] = kind
		if TerrainCatalog.blocks(kind):
			_walls[pos] = true
	else:
		return
	if turns > 0:
		_terrain_turns[pos] = turns
		if fresh:
			_fresh_terrain[pos] = true
		else:
			_fresh_terrain.erase(pos)
	else:
		_terrain_turns.erase(pos)
		_fresh_terrain.erase(pos)
	if clear_color:
		_charge.erase(pos)
		_penalty.erase(pos)
		_portals_open.erase(pos)
	_bump()


## 本拍刚生成的动态地形：取走标记并返回 true（tick_terrain 据此跳过这一拍的递减）。
func consume_fresh_terrain(pos: Vector2i) -> bool:
	if not _fresh_terrain.has(pos):
		return false
	_fresh_terrain.erase(pos)
	return true


## 动态地形剩余拍数（非动态地形返回 0）。
func terrain_turns_at(pos: Vector2i) -> int:
	var raw: Variant = _terrain_turns.get(pos, 0)
	return int(raw) if raw is int else 0


## 场上全部动态地形的剩余拍数副本 {Vector2i: int}（快照 / 测试用）。
func get_terrain_turns() -> Dictionary:
	return _terrain_turns.duplicate()


## 这一格的特殊地形 id（水域 water / 沼泽 swamp / 岩浆 lava；普通格返回 ""）。
func terrain_at(pos: Vector2i) -> String:
	var kind: Variant = _terrain.get(pos, null)
	return kind if kind is String else ""


func is_water(pos: Vector2i) -> bool:
	return terrain_at(pos) == "water"


func is_swamp(pos: Vector2i) -> bool:
	return terrain_at(pos) == "swamp"


func is_lava(pos: Vector2i) -> bool:
	return terrain_at(pos) == "lava"


## 场上所有特殊地形的副本 {Vector2i: id}（给表现层画 / 小地图 / 快照用）。
func get_terrain_cells() -> Dictionary:
	return _terrain.duplicate()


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


func add_enemy(kind: String, pos: Vector2i, hp: int, period: int, intent: Dictionary = {}, extra: Dictionary = {}) -> int:
	var id: int = new_id()
	var enemy := {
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
	}
	for key: Variant in extra.keys():
		enemy[key] = extra[key]
	_enemies.append(enemy)
	_bump()
	return id


## 扣血；返回是否已死亡（死亡即从列表移除，并在原地留下一只死亡宝箱）。
## 挨了打就一定会警觉（哪怕它在触发范围外）。
func damage_enemy(id: int, amount: int) -> bool:
	for i: int in range(_enemies.size()):
		if int(_enemies[i].get("id", -1)) == id:
			_enemies[i]["alerted"] = true
			# 被打即醒（烟雾弹的休眠）：受伤立刻解除 sleep 并重新警觉
			_enemies[i]["sleep"] = 0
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


## 改敌人的任意附加字段（中立者被激怒后的 provoked_left 等）；没有这个敌人时什么都不做。
func set_enemy_field(id: int, key: String, value: Variant) -> void:
	for enemy: Dictionary in _enemies:
		if int(enemy.get("id", -1)) == id:
			enemy[key] = value
			_bump()
			return


## 把一个敌人从场上移除且**不**留死亡宝箱（中立者冷静回和平 / 逃跑离场用）；返回被移除的副本。
func drop_enemy(id: int) -> Dictionary:
	for i: int in range(_enemies.size()):
		if int(_enemies[i].get("id", -1)) == id:
			var removed: Dictionary = _enemies[i].duplicate(true)
			_enemies.remove_at(i)
			var left: Array[int] = []
			for acted_id: int in _acted:
				if acted_id != id:
					left.append(acted_id)
			_acted = left
			_bump()
			return removed
	return {}


## 找「由某个中立者 id 转成」的敌人（被激怒那一刻的 origin_id）；没有返回空字典。
func enemy_by_origin(origin_id: int) -> Dictionary:
	for enemy: Dictionary in _enemies:
		if int(enemy.get("origin_id", -1)) == origin_id:
			return enemy.duplicate(true)
	return {}


# ---------------------------------------------------------------- 中立者（和平状态）

## 登记一个和平状态的中立者；`hp` / `max_hp` 默认都由定义表给（恢复时用 restore_neutral 带原血量）。
func add_neutral(kind: String, pos: Vector2i, hp: int, stock: int) -> int:
	var id: int = new_id()
	_neutrals.append({
		"id": id,
		"type": kind,
		"pos": pos,
		"hp": hp,
		"max_hp": hp,
		"period": 0,
		"traded": 0,
		"stock": stock,
	})
	_bump()
	return id


## 从敌对状态冷静回和平：保留原血量 / 已交易次数 / 货量（用新 id 登记）。
func restore_neutral(kind: String, pos: Vector2i, hp: int, max_hp: int, traded: int, stock: int) -> int:
	var id: int = new_id()
	_neutrals.append({
		"id": id,
		"type": kind,
		"pos": pos,
		"hp": hp,
		"max_hp": maxi(1, max_hp),
		"period": 0,
		"traded": traded,
		"stock": stock,
	})
	_bump()
	return id


func get_neutrals() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for neutral: Dictionary in _neutrals:
		out.append(neutral.duplicate(true))
	return out


func neutral_count() -> int:
	return _neutrals.size()


func neutral_by_id(id: int) -> Dictionary:
	for neutral: Dictionary in _neutrals:
		if int(neutral.get("id", -1)) == id:
			return neutral.duplicate(true)
	return {}


func neutral_at(pos: Vector2i, ignore_id: int = -1) -> Dictionary:
	for neutral: Dictionary in _neutrals:
		if int(neutral.get("id", -1)) == ignore_id:
			continue
		if neutral.get("pos", Vector2i.ZERO) == pos:
			return neutral.duplicate(true)
	return {}


func has_neutral_at(pos: Vector2i) -> bool:
	return not neutral_at(pos).is_empty()


## 离 pos 最近、曼哈顿距离 <= distance 的和平中立者（找不到返回空字典）。
func neutral_near(pos: Vector2i, distance: int = 1) -> Dictionary:
	var best: Dictionary = {}
	var best_d: int = distance + 1
	for neutral: Dictionary in _neutrals:
		var npos: Vector2i = neutral.get("pos", Vector2i.ZERO)
		var d: int = absi(npos.x - pos.x) + absi(npos.y - pos.y)
		if d <= distance and d < best_d:
			best_d = d
			best = neutral.duplicate(true)
	return best


func set_neutral_pos(id: int, pos: Vector2i) -> void:
	for neutral: Dictionary in _neutrals:
		if int(neutral.get("id", -1)) == id:
			neutral["pos"] = pos
			_bump()
			return


func set_neutral_traded(id: int, count: int) -> void:
	for neutral: Dictionary in _neutrals:
		if int(neutral.get("id", -1)) == id:
			neutral["traded"] = count
			_bump()
			return


## 扣中立者血；返回是否已死亡（死亡即从列表移除，并在原地留下一只死亡宝箱）。
func damage_neutral(id: int, amount: int) -> bool:
	for i: int in range(_neutrals.size()):
		if int(_neutrals[i].get("id", -1)) == id:
			_neutrals[i]["hp"] = int(_neutrals[i].get("hp", 0)) - amount
			if int(_neutrals[i]["hp"]) <= 0:
				_record_death(_neutrals[i])
				_neutrals.remove_at(i)
				_bump()
				return true
			_bump()
			return false
	return false


## 移除一个和平中立者（被转成敌人或离开时用）；返回被移除的副本。
func remove_neutral(id: int) -> Dictionary:
	for i: int in range(_neutrals.size()):
		if int(_neutrals[i].get("id", -1)) == id:
			var removed: Dictionary = _neutrals[i].duplicate(true)
			_neutrals.remove_at(i)
			_bump()
			return removed
	return {}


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


## 电话远程支援等外部效果调整行动时限（只改上限，不改当前已耗回合 turn，也不推进阶段）。
func add_turn_limit(delta: int) -> void:
	turn_limit = maxi(1, turn_limit + delta)
	_bump()


func start_orders(projection: Dictionary) -> void:
	quest_jobs = projection.jobs.duplicate(true)
	quest_items = projection.items.duplicate()
	quest_skipped = projection.skipped.duplicate()
	quest_done.clear()
	quest_targets.clear()
	for job: Dictionary in quest_jobs.values():
		quest_targets[job.cell] = job.goal


func record_order(action: String, at: Vector2i) -> void:
	if in_sub_room() or quest_jobs.is_empty():
		return
	var changed := false
	if action == "collect":
		if not quest_items.erase(at):
			return
		changed = true
	for id: String in quest_jobs:
		var job: Dictionary = quest_jobs[id]
		if job.goal != action or job.cell != at or quest_done.has(id):
			continue
		quest_done[id] = true
		quest_targets.erase(at)
		changed = true
	if changed:
		_bump()


func order_line(at: Vector2i) -> String:
	if not in_sub_room():
		for job: Dictionary in quest_jobs.values():
			if job.goal == "talk" and job.cell == at:
				return job.line
	return ""


func set_player_pos(pos: Vector2i) -> void:
	if pos != exit_cell:
		exit_progress = 0
	player_pos = pos
	_reveal()
	# begin_level 后、configure_sub_room 前布置出生点时 turn_limit 为零，不能误拾主图信封。
	if turn_limit > 0 and quest_items.has(pos):
		record_order("collect", pos)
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
	# 回合道具（延时罐）：踩上去即拾取，行动时限（turn_limit）直接加上它的回合数（HUD「剩余回合」同步变多）
	if pickups.has(pos):
		var pickup_kind: String = String(pickups[pos])
		pickups.erase(pos)
		turn_limit += PickupCatalog.turns_of(pickup_kind)
	# 特殊地形（v1.0）：踩进沼泽格 → 挂「滞重」2 回合（与污染色块同一状态；触发当拍不递减）
	if is_swamp(pos):
		add_status(PENALTY_STATUS_ID, PENALTY_STATUS_TURNS)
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


## 局内换装（v1.2）：只改 kit 的单个分量，不碰背包槽（背包不影响战斗数值）。
func set_kit_slot(slot: int, index: int) -> void:
	match slot:
		0:
			kit.x = index
		1:
			kit.y = index
		2:
			kit.z = index
		_:
			return
	_bump()


func damage_player(amount: int) -> void:
	set_player_hp(player_hp - amount)


## 快捷补给栏槽位固定为 4 个（与 SetupBattleCommand.MAX_LOADOUT / 设置键位「补给一~四」对齐）：
## `loadout` 内部按下标 = 槽位存储，空槽用 `{}` 占位（v1.3：局内背包面板可把消耗品拖到指定槽位，槽位不再左移）。
const LOADOUT_SLOTS := 4


## 补齐内部 loadout 到 4 个槽位（空槽 {}）。只补尾部，不改已有槽位。
func _ensure_loadout_slots() -> void:
	while loadout.size() < LOADOUT_SLOTS:
		loadout.append({})


## 设置本局带进来的补给（按顺序放进槽位 0..3；多余的忽略）。
func set_loadout(items: Array[Dictionary]) -> void:
	loadout.clear()
	for i: int in range(LOADOUT_SLOTS):
		loadout.append(items[i].duplicate() if i < items.size() else {})
	_bump()


## 4 个槽位的副本（下标 = 槽位，空槽为 {}）——HUD 快捷栏与局内背包面板按槽位显示用。
func loadout_slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in range(LOADOUT_SLOTS):
		out.append(loadout[i].duplicate() if i < loadout.size() and not loadout[i].is_empty() else {})
	return out


## 紧凑列表（只含已装入槽位的条目，按槽位顺序）——兼容旧调用点 / 测试计数。
func get_loadout() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in loadout:
		if not item.is_empty():
			out.append(item.duplicate())
	return out


func loadout_item(slot: int) -> Dictionary:
	if slot < 0 or slot >= loadout.size():
		return {}
	return loadout[slot].duplicate()


## 把一件消耗品装到第 slot 格（局内背包面板拖放 / 双击）：若该 uid 已在别的格先清空原格；
## 目标格原有物品只是解除绑定（仍留在背包里）。纯状态写入，校验在 SetLoadoutSlotCommand。
func assign_loadout_slot(slot: int, entry: Dictionary) -> void:
	if slot < 0 or slot >= LOADOUT_SLOTS or entry.is_empty():
		return
	_ensure_loadout_slots()
	var uid: int = int(entry.get("uid", -1))
	for i: int in range(LOADOUT_SLOTS):
		if not loadout[i].is_empty() and int(loadout[i].get("uid", -1)) == uid:
			loadout[i] = {}
	loadout[slot] = entry.duplicate()
	_bump()


## 清空第 slot 格（局内背包面板点击移出 / 清空格子）；返回被清掉的那件，空槽返回 {}。
func clear_loadout_slot(slot: int) -> Dictionary:
	if slot < 0 or slot >= loadout.size() or loadout[slot].is_empty():
		return {}
	var removed: Dictionary = loadout[slot]
	loadout[slot] = {}
	_bump()
	return removed


## 用掉（清除）第 slot 个补给，返回被清掉的那件；越界 / 空槽返回空字典。
## v1.3：槽位固定——只清空该槽，其它槽位键位不变（原实现 remove_at 会让后面的物品左移）。
func remove_loadout_slot(slot: int) -> Dictionary:
	return clear_loadout_slot(slot)


## 按背包物品 uid 清空补给栏里的对应槽位（中立者交易把消耗品交出去时用）。
func remove_loadout_by_uid(uid: int) -> void:
	for i: int in range(loadout.size()):
		if not loadout[i].is_empty() and int(loadout[i].get("uid", -1)) == uid:
			loadout[i] = {}
			_bump()
			return


func set_reward_granted(value: bool) -> void:
	reward_granted = value
	_bump()


func _bump() -> void:
	revision.set_value(int(revision.get_value()) + 1)
