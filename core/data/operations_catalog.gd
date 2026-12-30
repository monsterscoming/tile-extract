class_name OperationsCatalog
extends RefCounted
## 委托板（任务）与驻地工坊（设施）的数据入口；任务目标只统计接取后的成功撤离。
## v1.0 改名去三角洲化：部门→委托板（调度所 / 勘探组 / 补给组），特勤处→驻地工坊（库房 / 体能房 / 供能台）。
## 设施等级不再用 LV.01–04 数字，统一用颜色等级：绿阶 → 蓝阶 → 紫阶 → 金阶（与物品品质同一套 LootCatalog 色板）。
# >>> NOTION TUNING:TASKS >>>
const TASKS := [
	{"id": "signal", "kind": "主线", "department": "调度所", "title": "去北岭接通老电话",
		"brief": "北岭老变电所的电话线断了，井下几个班组跟地面联系不上。马站长来电话派活：进去把旧线接通，人活着回来，这趟才算交差。",
		"objective": "成功撤离一次", "metric": "extract", "target": 1, "reward": 600, "requires": ""},
	{"id": "supply_line", "kind": "主线", "department": "调度所", "title": "给家属院凑物资",
		"brief": "电话里答应马站长的事不能食言。供销社配额紧、天冷得早，去老库房里搜罗些家属院用得上的物资，带够五件回来。",
		"objective": "累计撤离带回 5 件新物资", "metric": "items", "target": 5, "reward": 1200, "requires": "signal"},
	{"id": "survey", "kind": "支线", "department": "勘探组", "title": "尘封的储藏室",
		"brief": "旧矿区的储物箱仍有回收价值。完成搜索后安全撤离，勘探组会记录你的发现。",
		"objective": "成功撤离时累计搜完 3 个容器", "metric": "search", "target": 3, "reward": 700, "requires": ""},
	{"id": "routes", "kind": "支线", "department": "勘探组", "title": "熟悉归途",
		"brief": "每一次归来都能完善我们的撤离记录。保持耐心，带队员回家。",
		"objective": "累计成功撤离 3 次", "metric": "extract", "target": 3, "reward": 1000, "requires": ""},
	{"id": "salvage", "kind": "委托", "department": "补给组", "title": "回收订单 · 01",
		"brief": "补给组正在补充零件储备。接取订单后带回任意三件新物资，即可领取报酬。",
		"objective": "累计撤离带回 3 件新物资", "metric": "items", "target": 3, "reward": 500, "requires": ""},
	{"id": "valuable", "kind": "委托", "department": "补给组", "title": "有价值的发现",
		"brief": "不是所有遗物都值得冒险。带回有价值的物资，补给组会支付额外报酬。",
		"objective": "累计撤离带回价值 600 的新物资", "metric": "value", "target": 600, "reward": 900, "requires": ""},
	{"id": "archive", "kind": "委托", "department": "勘探组", "title": "会说话的软盘",
		"brief": "旧矿区的归档盘落进了封锁区。把它交给矿区的拾荒客，他知道谁在收。",
		"objective": "把黑色软盘阵列交给拾荒客", "metric": "deliver", "item": "black_floppy",
		"npc": "scavenger", "target": 1, "reward": 1400, "requires": "survey"},
	{"id": "weather_watch", "kind": "支线", "department": "勘探组", "title": "看天吃饭",
		"brief": "沉雾矿谷终年起雾。趁雾里看不清的时候进去、活着回来——勘探组要知道雾天是不是该停飞。",
		"objective": "在浓雾天气下成功撤离 1 次", "metric": "weather", "weather": "fog",
		"target": 1, "reward": 900, "requires": "signal"},
]
# <<< NOTION TUNING:TASKS <<<
# >>> NOTION TUNING:FACILITIES >>>
const FACILITIES := [
	{"id": "storage", "title": "库房", "code": "库房 / STORAGE", "icon": "仓",
		"brief": "扩建安全库房，为下一次搜刮留出余量。", "cost": 600},
	{"id": "training", "title": "体能房", "code": "体能房 / TRAINING", "icon": "训",
		"brief": "强化体能与行动耐力，提高出击时的生命上限。", "cost": 800},
	{"id": "power", "title": "供能台", "code": "供能台 / POWER", "icon": "能",
		"brief": "改良便携供能组件，增加进入封锁区时的能量。", "cost": 500},
	{"id": "vault", "title": "保险库", "code": "保险库 / VAULT", "icon": "险",
		"brief": "扩建随行保险箱：倒下时，箱内物资仍能带出，只升不降。", "cost": 500},
]
# <<< NOTION TUNING:FACILITIES <<<
const MAX_LEVEL := 4
const EXTRACTION_PAY := 150
## 设施等级颜色：1 级绿 → 2 级蓝 → 3 级紫 → 4 级金（与物品品质 LootCatalog.TIER_COLORS 同一套色板）。
const RANKS: Array[String] = ["green", "blue", "purple", "gold"]


static func task(id: String) -> Dictionary:
	for entry: Dictionary in TASKS:
		if entry.id == id:
			return entry
	return QuestLibrary.extra(id)


static func facility(id: String) -> Dictionary:
	for entry: Dictionary in FACILITIES:
		if entry.id == id:
			return entry
	return {}


## 等级 1..MAX_LEVEL 对应的颜色键（green / blue / purple / gold）；越界钳到端点。
static func rank_key(level: int) -> String:
	return RANKS[clampi(level - 1, 0, RANKS.size() - 1)]


## 颜色等级的显示名：「绿阶」「蓝阶」「紫阶」「金阶」。
static func rank_name(level: int) -> String:
	return LootCatalog.tier_name(rank_key(level)) + "阶"


## 颜色等级对应的颜色（= 物品品质色板里同名的那个颜色）。
static func rank_color(level: int) -> Color:
	return LootCatalog.tier_color(rank_key(level))


static func effect(id: String, level: int) -> String:
	match id:
		"storage":
			var cells := StashModel.size_for_level(level)
			return "库房容量  %d 格" % (cells.x * cells.y)
		"training":
			return "出击生命  +%d" % ((level - 1) * 10)
		"power":
			return "初始能量  +%d" % (level - 1)
		"vault":
			var size_cells: Vector2i = VaultCatalog.size_of(level)
			return "保险箱规格  %d×%d（%d 格）" % [size_cells.x, size_cells.y, size_cells.x * size_cells.y]
	return ""
