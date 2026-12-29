@tool
class_name PickupCatalog
extends RefCounted
## 场上拾取物（回合数道具）数据表：id → {name, glyph, desc, turns, color}。纯静态数据，不含规则。
## 规则分布：摆放/拾取效果在 BattleModel（configure_raid 随机抽格、set_player_pos 踩格即拾取），
## 候选格与数量校验在 RaidRoom（turn_pickups / pickup_candidates / problem），
## 拾取日志在 MovePlayerCommand 与 ResolveEnemyActionCommand（借步）。
# >>> NOTION TUNING:PICKUPS >>>
const PICKUPS := {
	"delay_tank": {"name": "延时罐", "glyph": "时", "desc": "踩上去即拾取：行动时限 +5 回合", "turns": 5, "color": Color(0.98, 0.84, 0.40)},
}
# <<< NOTION TUNING:PICKUPS <<<

## 每张图按 RaidRoom.turn_pickups 数量随机散布的拾取物（当前只有延时罐一种）。
const SCATTER_KIND := "delay_tank"


static func pickup(id: String) -> Dictionary:
	var def: Variant = PICKUPS.get(id, null)
	if def is Dictionary:
		return def
	return {}


static func has_pickup(id: String) -> bool:
	return PICKUPS.has(id)


## 拾取后加到行动时限上的回合数（未知 id 返回 0）。
static func turns_of(id: String) -> int:
	return int(pickup(id).get("turns", 0))


## 拾取日志文案（移动 / 借步共用）。
static func pickup_text(id: String) -> String:
	var def: Dictionary = pickup(id)
	if def.is_empty():
		return ""
	return "拾取【%s】：行动时限 +%d 回合。" % [String(def.get("name", id)), int(def.get("turns", 0))]
