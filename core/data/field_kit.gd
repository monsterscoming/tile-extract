@tool
class_name FieldKit
extends RefCounted
## 四个常备装备位独立于战利品，四消仍会切换当前武器。
## 前三槽写进 BattleModel.kit（Vector3i）；第 4 槽「背包」独立于 kit，只决定 BackpackModel 尺寸。
const SLOTS := ["主武器", "护具", "核心", "背包"]
## 背包三档：只改行数，固定 6 列宽（与 GridModel.DEFAULT_WIDTH 一致）。
const PACK_SIZES: Array[Vector2i] = [Vector2i(6, 3), Vector2i(6, 4), Vector2i(6, 5)]
## 默认配发的背包档位 = 标准外勤包（6×4，与 GridModel 默认尺寸一致）。
const DEFAULT_PACK := 1
const SLOT_TIERS := ["gold", "white", "green", "blue"]
# >>> NOTION TUNING:KIT >>>
const GEAR := [
	[
		{"name": "折锋阔剑", "id": "blue", "desc": "扇形扫击 · 35 伤 / 3 能"},
		{"name": "熔芯战锤", "id": "orange", "desc": "正面重击 · 45 伤 / 4 能"},
		{"name": "穿云连弩", "id": "purple", "desc": "直线穿透 · 20 伤 / 2 能"},
	], [
		{"name": "复合重甲", "id": "plate", "desc": "生命 130 · 初始能量 4"},
		{"name": "蓄能背心", "id": "coil", "desc": "生命 100 · 初始能量 8"},
		{"name": "反应披风", "id": "dash", "desc": "生命 90 · 初始能量 5 · 借步 +0.25 秒"},
	], [
		{"name": "共振", "id": "resonance", "desc": "主武器色攻击额外造成 10 伤害"},
		{"name": "回流", "id": "flow", "desc": "每次四消额外回复 2 点能量"},
		{"name": "逆转", "id": "reverse", "desc": "成功闪避或弹反时恢复 8 生命"},
	], [
		{"name": "轻装背囊", "id": "pack_light", "desc": "背包 6×3 · 18 格"},
		{"name": "标准外勤包", "id": "pack_std", "desc": "背包 6×4 · 24 格"},
		{"name": "加重背架", "id": "pack_heavy", "desc": "背包 6×5 · 30 格"},
	]
]
const HP := [130, 100, 90]
const ENERGY := [4, 8, 5]
# <<< NOTION TUNING:KIT <<<


static func item_id(i: int, j: int) -> String:
	return "kit_" + String(GEAR[i][j]["id"])


static func lookup(id: String) -> Vector2i:
	if id.begins_with("kit_"):
		for i: int in range(GEAR.size()):
			for j: int in range(GEAR[i].size()):
				if id == item_id(i, j):
					return Vector2i(i, j)
	return Vector2i(-1, -1)


static func slot_count() -> int:
	return GEAR.size()


## 某个装备槽的装备件数（用于初始配发与掉落池）。
static func slot_size(slot: int) -> int:
	if slot < 0 or slot >= GEAR.size():
		return 0
	return GEAR[slot].size()


## 第 4 槽（背包）档位 → 网格尺寸。
static func pack_size(pack: int) -> Vector2i:
	return PACK_SIZES[clampi(pack, 0, PACK_SIZES.size() - 1)]


static func tier_of(slot: Vector2i) -> String:
	return SLOT_TIERS[clampi(slot.x, 0, SLOT_TIERS.size() - 1)]


## 前三槽必须合法；pack 默认按标准外勤包校验（兼容只传 Vector3i 的旧调用点）。
static func valid(slots: Vector3i, pack: int = DEFAULT_PACK) -> bool:
	for i: int in range(3):
		if slots[i] < 0 or slots[i] >= GEAR[i].size():
			return false
	return pack >= 0 and pack < GEAR[3].size()


static func names(slots: Vector3i, pack: int = -1) -> String:
	var text: String = "%s  /  %s  /  %s" % [GEAR[0][slots.x]["name"], GEAR[1][slots.y]["name"], GEAR[2][slots.z]["name"]]
	if pack >= 0 and pack < GEAR[3].size():
		text += "  /  " + String(GEAR[3][pack]["name"])
	return text
