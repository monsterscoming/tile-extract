@tool
class_name FieldKit
extends RefCounted
## 三个常备装备位独立于战利品，四消仍会切换当前武器。
const SLOTS := ["主武器", "护具", "核心"]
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


static func valid(slots: Vector3i) -> bool:
	for i: int in range(GEAR.size()):
		if slots[i] < 0 or slots[i] >= GEAR[i].size():
			return false
	return true


static func names(slots: Vector3i) -> String:
	return "%s  /  %s  /  %s" % [GEAR[0][slots.x]["name"], GEAR[1][slots.y]["name"], GEAR[2][slots.z]["name"]]
