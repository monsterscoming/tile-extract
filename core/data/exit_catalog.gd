@tool
class_name ExitCatalog
extends RefCounted
## 撤离点开放条件表（v1.1）。RaidRoom.exit_conditions 是条件字典数组；空数组 = 无条件开放（默认）。
## 每个条件 {"type": id, ...参数}：
##   backpack_empty        背包必须为空（0 件物品）——「不带背包」
##   credits {amount}      需持有 amount 点据点信用，撤离成功时扣除（OperationsModel.credits）——「上交钱币」
##   flag {flag, label?}   世界标记必须已达成（BattleModel.set_flag，如 gate_open = 闸门已开）；label 用于 HUD 文案——「开闸门」
##   enemies_clear         场上敌人必须全部清空——「清场」
## 规则判定在 BattleSystem.exit_unmet / exit_is_open / pay_exit_cost（HUD、AdvanceRaidCommand、FinishRaidCommand 共用同一份判定）。
## 以后加新条件：在此表加一行 + 在 BattleSystem.exit_unmet 加一个分支 + RaidRoom.problem 校验即可。
const CONDITIONS := {
	"backpack_empty": {
		"name": "空手撤离",
		"desc": "撤离时背包里没有任何物品（0 件）",
		"text": "背包必须为空",
	},
	"credits": {
		"name": "上交信用",
		"desc": "撤离前需持有 amount 点据点信用；撤离成功时从 OperationsModel.credits 扣除",
		"text": "需上交 %d 据点信用",
	},
	"flag": {
		"name": "达成标记（闸门等）",
		"desc": "撤离前必须已完成 flag 世界标记（BattleModel.set_flag，如 gate_open）；label 填 HUD 提示的动作名（如「打开闸门」）",
		"text": "需要先%s",
	},
	"enemies_clear": {
		"name": "清场",
		"desc": "场上敌人必须全部清空",
		"text": "需清除场上全部敌人",
	},
}


static func condition(type: String) -> Dictionary:
	var def: Variant = CONDITIONS.get(type, null)
	if def is Dictionary:
		return def
	return {}


static func has_condition(type: String) -> bool:
	return CONDITIONS.has(type)


## 校验一条条件字典，合法返回 ""，否则返回错误文案（RaidRoom.problem 用）。
static func validate_condition(raw: Variant) -> String:
	if not (raw is Dictionary):
		return "撤离条件必须是字典：{\"type\": ...}。"
	var cond: Dictionary = raw
	var kind: String = String(cond.get("type", "")).strip_edges()
	if not has_condition(kind):
		return "未知撤离条件类型：%s（支持 %s）。" % [kind, " / ".join(CONDITIONS.keys())]
	if kind == "credits":
		var amount: Variant = cond.get("amount", null)
		if not (amount is int or amount is float) or float(amount) < 1.0 or float(amount) != floor(float(amount)):
			return "上交信用条件需要 amount（>= 1 的整数）。"
	if kind == "flag":
		if not cond.get("flag", null) is String or String(cond.get("flag", "")).strip_edges().is_empty():
			return "标记条件需要 flag（非空字符串，如 gate_open）。"
	return ""


## 把一个条件渲染成「未满足时给玩家看的一句话」。ctx 可带 credits / items / enemies 当前值。
static func describe(cond: Dictionary, ctx: Dictionary = {}) -> String:
	var kind: String = String(cond.get("type", ""))
	match kind:
		"credits":
			var amount: int = maxi(0, int(cond.get("amount", 0)))
			if ctx.has("credits"):
				return "需上交 %d 据点信用（当前 %d）" % [amount, int(ctx["credits"])]
			return "需上交 %d 据点信用" % amount
		"flag":
			var label: String = String(cond.get("label", "")).strip_edges()
			if label.is_empty():
				label = String(cond.get("flag", "达成目标"))
			return "需要先%s" % label
		"backpack_empty":
			if ctx.has("items"):
				return "背包必须为空（当前 %d 件）" % int(ctx["items"])
			return "背包必须为空"
		"enemies_clear":
			if ctx.has("enemies"):
				return "需清除场上全部敌人（剩 %d）" % int(ctx["enemies"])
			return "需清除场上全部敌人"
	return "未知撤离条件：%s" % kind


## 这组条件里「上交信用」总共要扣多少点（无 / 非整数按 0）。
static func credits_cost(conditions: Array) -> int:
	var total: int = 0
	for raw: Variant in conditions:
		if raw is Dictionary and String((raw as Dictionary).get("type", "")) == "credits":
			total += maxi(0, int((raw as Dictionary).get("amount", 0)))
	return total
