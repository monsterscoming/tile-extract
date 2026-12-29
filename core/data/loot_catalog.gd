@tool
class_name LootCatalog
extends RefCounted
## 数据表：物品定义、容器定义、品质色板。纯静态数据，不含规则。
## 规则（能不能放、搜几回合、掉什么）分别归 InventorySystem / LootSystem。

const TIER_WHITE := "white"
const TIER_GREEN := "green"
const TIER_BLUE := "blue"
const TIER_PURPLE := "purple"
const TIER_GOLD := "gold"
const TIER_RED := "red"

const TIER_NAMES := {
	"white": "白",
	"green": "绿",
	"blue": "蓝",
	"purple": "紫",
	"gold": "金",
	"red": "红",
	"corpse": "死亡",
}

const TIER_COLORS := {
	"white": Color(0.86, 0.86, 0.88),
	"green": Color(0.38, 0.80, 0.45),
	"blue": Color(0.33, 0.64, 1.0),
	"purple": Color(0.72, 0.45, 1.0),
	"gold": Color(1.0, 0.80, 0.30),
	"red": Color(1.0, 0.36, 0.36),
	"corpse": Color(0.80, 0.62, 0.36),
}

## 物品：id -> {name, tier, w, h, tag, value}。w/h 是占格（背包 6×4）。
# >>> NOTION TUNING:ITEMS >>>（本区块由 tools/notion_sync 生成，手改会被 Notion 同步覆盖）
const ITEMS := {
	# 白：废料
	"gear": {"name": "齿轮", "tier": "white", "w": 1, "h": 1, "tag": "废料", "value": 10},
	"cloth": {"name": "布片", "tier": "white", "w": 1, "h": 1, "tag": "废料", "value": 8},
	"old_battery": {"name": "旧电池", "tier": "white", "w": 1, "h": 1, "tag": "废料", "value": 12},
	"bolt": {"name": "螺栓", "tier": "white", "w": 1, "h": 2, "tag": "废料", "value": 16},
	# 绿：基础材料
	"copper_wire": {"name": "铜线", "tier": "green", "w": 1, "h": 1, "tag": "材料", "value": 25},
	"tape": {"name": "胶带", "tier": "green", "w": 1, "h": 1, "tag": "消耗品", "value": 20},
	"smoke_pod": {"name": "烟雾弹", "tier": "green", "w": 1, "h": 1, "tag": "消耗品", "value": 35},
	"spring": {"name": "弹簧", "tier": "green", "w": 1, "h": 2, "tag": "材料", "value": 40},
	"fuse": {"name": "保险丝", "tier": "green", "w": 1, "h": 1, "tag": "材料", "value": 30},
	# 蓝：进阶材料 / 消耗品
	"molotov": {"name": "燃烧瓶", "tier": "blue", "w": 1, "h": 2, "tag": "消耗品", "value": 60},
	"scope_lens": {"name": "瞄准镜片", "tier": "blue", "w": 1, "h": 2, "tag": "组件", "value": 90},
	"ration": {"name": "军粮", "tier": "blue", "w": 1, "h": 1, "tag": "消耗品", "value": 50},
	"ignite_vial": {"name": "燃素罐", "tier": "blue", "w": 1, "h": 1, "tag": "消耗品", "value": 70},
	"drill_bit": {"name": "电钻钻头", "tier": "blue", "w": 2, "h": 1, "tag": "材料", "value": 70},
	# 紫：武器盘 / 关键组件
	"saw_disk": {"name": "链锯盘", "tier": "purple", "w": 2, "h": 2, "tag": "武器", "value": 150},
	"afterimage_chip": {"name": "残影芯片", "tier": "purple", "w": 1, "h": 2, "tag": "组件", "value": 140},
	"ap_mag": {"name": "破甲弹", "tier": "purple", "w": 1, "h": 1, "tag": "消耗品", "value": 110},
	"cryo_vial": {"name": "冷凝罐", "tier": "purple", "w": 1, "h": 1, "tag": "消耗品", "value": 130},
	"medkit": {"name": "急救包", "tier": "purple", "w": 1, "h": 1, "tag": "消耗品", "value": 120},
	"tactical_grip": {"name": "战术握把", "tier": "purple", "w": 2, "h": 1, "tag": "组件", "value": 120},
	# 金：稀有组件 / 背包
	"big_pack": {"name": "大背包", "tier": "gold", "w": 2, "h": 2, "tag": "组件", "value": 300},
	"vault_ext": {"name": "保险箱扩容", "tier": "gold", "w": 2, "h": 1, "tag": "组件", "value": 260},
	"precision_disk": {"name": "精密武器盘", "tier": "gold", "w": 2, "h": 3, "tag": "武器", "value": 420},
	# 红：任务 / 剧情级大件
	"kings_crown": {"name": "疯王的王冠", "tier": "red", "w": 3, "h": 4, "tag": "任务", "value": 1500},
	"black_floppy": {"name": "黑色软盘阵列", "tier": "red", "w": 2, "h": 3, "tag": "任务", "value": 700},
}
# <<< NOTION TUNING:ITEMS <<<

## 容器：tier -> {name, turns, count: [min, max], drops: [{tier, weight}]}
# >>> NOTION TUNING:CONTAINERS >>>
const CONTAINERS := {
	"white": {"name": "普通箱", "turns": 2, "count": [1, 1], "drops": [{"tier": "white", "weight": 70}, {"tier": "green", "weight": 30}]},
	"green": {"name": "军用箱", "turns": 4, "count": [1, 2], "drops": [{"tier": "white", "weight": 30}, {"tier": "green", "weight": 50}, {"tier": "blue", "weight": 20}]},
	"blue": {"name": "精密箱", "turns": 6, "count": [1, 2], "drops": [{"tier": "green", "weight": 30}, {"tier": "blue", "weight": 50}, {"tier": "purple", "weight": 20}], "gear_chance": 8},
	"purple": {"name": "加密箱", "turns": 8, "count": [2, 2], "drops": [{"tier": "blue", "weight": 40}, {"tier": "purple", "weight": 45}, {"tier": "gold", "weight": 15}], "gear_chance": 15},
	"gold": {"name": "首领箱", "turns": 10, "count": [2, 3], "drops": [{"tier": "purple", "weight": 40}, {"tier": "gold", "weight": 45}, {"tier": "red", "weight": 15}], "gear_chance": 20},
	# 死亡宝箱：敌人倒下后留在原地、可以在战斗中搜索的容器（不进主场景的 5 个常驻容器档位）
	"corpse": {"name": "死亡宝箱", "turns": 2, "count": [1, 2], "drops": [{"tier": "white", "weight": 40}, {"tier": "green", "weight": 45}, {"tier": "blue", "weight": 15}]},
}
# <<< NOTION TUNING:CONTAINERS <<<


static func item_def(def_id: String) -> Dictionary:
	var slot := FieldKit.lookup(def_id)
	if slot.x >= 0:
		var gear: Dictionary = FieldKit.GEAR[slot.x][slot.y]
		return {"name":gear["name"], "tag":FieldKit.SLOTS[slot.x], "desc":gear["desc"], "tier":FieldKit.tier_of(slot), "w":1, "h":1, "value":0}
	var def: Variant = ITEMS.get(def_id, null)
	if def is Dictionary:
		return def
	return {}


static func container_def(tier: String) -> Dictionary:
	var def: Variant = CONTAINERS.get(tier, null)
	if def is Dictionary:
		return def
	return {}


static func tier_name(tier: String) -> String:
	return String(TIER_NAMES.get(tier, tier))


static func tier_color(tier: String) -> Color:
	var col: Variant = TIER_COLORS.get(tier, null)
	if col is Color:
		return col
	return Color(0.8, 0.8, 0.8)


static func container_tiers() -> Array[String]:
	var out: Array[String] = []
	for tier: String in ["white", "green", "blue", "purple", "gold"]:
		out.append(tier)
	return out


static func items_of_tier(tier: String) -> Array[String]:
	var out: Array[String] = []
	for def_id: String in ITEMS:
		var def: Dictionary = ITEMS[def_id]
		if String(def.get("tier", "")) == tier:
			out.append(def_id)
	return out


## 装备掉落池：FieldKit 全部 12 件（主武器 / 护具 / 核心 / 背包各 3），def_id 为 kit_*。
static func gear_pool() -> Array[String]:
	var out: Array[String] = []
	for i: int in range(FieldKit.GEAR.size()):
		for j: int in range(FieldKit.GEAR[i].size()):
			out.append(FieldKit.item_id(i, j))
	return out


## 占格尺寸（单位：格）；rotated = true 时宽高互换。未知物品返回 (0,0)。
static func item_size(def_id: String, rotated: bool = false) -> Vector2i:
	var def: Dictionary = item_def(def_id)
	if def.is_empty():
		return Vector2i.ZERO
	var w: int = int(def.get("w", 0))
	var h: int = int(def.get("h", 0))
	if rotated:
		return Vector2i(h, w)
	return Vector2i(w, h)


## 物品图标路径约定：统一 Aseprite 物件切片，缺图时由表现层回退。
static func icon_path(def_id: String) -> String:
	return "res://assets/art/yunling/inventory/%s.png" % def_id
