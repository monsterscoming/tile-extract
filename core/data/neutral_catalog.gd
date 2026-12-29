@tool
class_name NeutralCatalog
extends RefCounted
## 中立者表（规则书 v0.8）：非敌非我、按自己的规则对玩家反应的实体，[PLACEHOLDER] 未试玩。
## 状态机（规则在 BattleSystem）：
##   和平 peace（存在 BattleModel._neutrals）──被攻击 / 同类被攻击──▶ 敌对 hostile（迁入 _enemies，带 neutral=true）
##   敌对 ──被激怒后经过 provoked_turns 个敌方阶段且与玩家距离 > pack_radius──▶ 冷静回和平（迁回 _neutrals）
##   敌对 ──HP <= max_hp * flee_hp_ratio──▶ 逃跑离场（移除，不留死亡宝箱）
## 字段：
##   hp / damage / pattern / period：敌对后按普通敌人规则行动（对玩家出手照常开交锋窗口）
##   aggro_range：0 = 不主动发现玩家（中立者默认）；>0 时按触发范围发现
##   temper：by_stander（旁观）/ territorial（护域）/ rival（互斗）——本期只落 by_stander 行为
##   pack_radius：群体仇恨半径（曼哈顿距离）：攻击一个，半径内同类一起转敌对
##   provoked_turns：被激怒后至少持续多少个敌方阶段（到期且拉开距离才冷静）
##   flee_hp_ratio：血量压到多少比例以下时逃跑离场（0 = 不逃）
##   trade：{tag: 背包里哪种标签的物品, gives: 换到的物品档位, stock: 本局总货量}；交易固定花 1 回合
##   chest_tier：被击杀后的死亡宝箱档位（复用 corpse 容器）

# >>> NOTION TUNING:NEUTRALS >>>
const NEUTRALS := {
	"scavenger": {"name": "拾荒客", "glyph": "拾", "desc": "你不犯它，它不犯你；站在旁边按 F 交谈，可在对话里用 1 件消耗品换 1 件绿品（每局限 2 件），也可交付委托道具。惹了它，5 格内的同类一起动手。", "hp": 90, "damage": 18, "pattern": "cross", "period": 3, "aggro_range": 0, "temper": "by_stander", "pack_radius": 5, "provoked_turns": 6, "flee_hp_ratio": 0.3, "trade": {"tag": "消耗品", "gives": "green", "stock": 2}, "chest_tier": "corpse", "color": Color(0.85, 0.78, 0.55)},
}
# <<< NOTION TUNING:NEUTRALS <<<


static func neutral(kind: String) -> Dictionary:
	var def: Variant = NEUTRALS.get(kind, null)
	if def is Dictionary:
		return def
	return {}


static func is_neutral(kind: String) -> bool:
	return NEUTRALS.has(kind)
