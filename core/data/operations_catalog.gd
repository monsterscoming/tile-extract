class_name OperationsCatalog
extends RefCounted
## 部门任务和设施的数据入口；任务目标只统计接取后的成功撤离。
# >>> NOTION TUNING:TASKS >>>
const TASKS := [
	{"id": "signal", "kind": "主线", "department": "指挥部", "title": "重新建立联系",
		"brief": "中继站仍在发送微弱的呼叫。进入封锁区，活着回来，让据点知道你还在。",
		"objective": "成功撤离一次", "metric": "extract", "target": 1, "reward": 600, "requires": ""},
	{"id": "supply_line", "kind": "主线", "department": "指挥部", "title": "重建补给线",
		"brief": "联系已经恢复。把封锁区里的物资带回据点，为下一次行动建立储备。",
		"objective": "累计撤离带回 5 件新物资", "metric": "items", "target": 5, "reward": 1200, "requires": "signal"},
	{"id": "survey", "kind": "支线", "department": "勘探部", "title": "尘封的储藏室",
		"brief": "旧矿区的储物箱仍有回收价值。完成搜索后安全撤离，勘探部会记录你的发现。",
		"objective": "成功撤离时累计搜完 3 个容器", "metric": "search", "target": 3, "reward": 700, "requires": ""},
	{"id": "routes", "kind": "支线", "department": "勘探部", "title": "熟悉归途",
		"brief": "每一次归来都能完善我们的撤离记录。保持耐心，带队员回家。",
		"objective": "累计成功撤离 3 次", "metric": "extract", "target": 3, "reward": 1000, "requires": ""},
	{"id": "salvage", "kind": "委托", "department": "后勤部", "title": "回收订单 · 01",
		"brief": "后勤部正在补充零件储备。接取订单后带回任意三件新物资，即可领取报酬。",
		"objective": "累计撤离带回 3 件新物资", "metric": "items", "target": 3, "reward": 500, "requires": ""},
	{"id": "valuable", "kind": "委托", "department": "后勤部", "title": "有价值的发现",
		"brief": "不是所有遗物都值得冒险。带回有价值的物资，后勤部会支付额外报酬。",
		"objective": "累计撤离带回价值 600 的新物资", "metric": "value", "target": 600, "reward": 900, "requires": ""},
]
# <<< NOTION TUNING:TASKS <<<
# >>> NOTION TUNING:FACILITIES >>>
const FACILITIES := [
	{"id": "storage", "title": "仓储中心", "code": "01 / STORAGE", "icon": "仓",
		"brief": "扩建安全仓储区，为下一次搜刮留出余量。", "cost": 600},
	{"id": "training", "title": "训练中心", "code": "02 / TRAINING", "icon": "训",
		"brief": "强化体能与行动耐力，提高出击时的生命上限。", "cost": 800},
	{"id": "power", "title": "能源工作台", "code": "03 / POWER", "icon": "能",
		"brief": "改良便携供能组件，增加进入封锁区时的能量。", "cost": 500},
]
# <<< NOTION TUNING:FACILITIES <<<
const MAX_LEVEL := 4
const EXTRACTION_PAY := 150


static func task(id: String) -> Dictionary:
	for entry: Dictionary in TASKS:
		if entry.id == id:
			return entry
	return {}


static func facility(id: String) -> Dictionary:
	for entry: Dictionary in FACILITIES:
		if entry.id == id:
			return entry
	return {}


static func effect(id: String, level: int) -> String:
	match id:
		"storage":
			return "仓库容量  %d 格" % (24 + (level - 1) * 12)
		"training":
			return "出击生命  +%d" % ((level - 1) * 10)
		"power":
			return "初始能量  +%d" % (level - 1)
	return ""
