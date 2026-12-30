class_name OperationsModel
extends GxModel
## 与现有库存一致，进度在当前游戏会话内保留。

var credits := 1200
var levels := {"storage": 1, "training": 1, "power": 1, "vault": 1}
var accepted: Array[String] = ["signal"]
var claimed: Array[String] = []
var progress: Dictionary = {}
var tracked := "signal"
var extractions := 0
var revision := GxBindableProperty.new(0)


func status(id: String) -> String:
	var def := OperationsCatalog.task(id)
	if def.is_empty():
		return "不存在"
	if id in claimed:
		return "已完成"
	for prior: String in NarrativePack.dependencies(def):
		if prior not in claimed:
			return "未解锁"
	if not id in accepted:
		return "可接取"
	return "可领取" if int(progress.get(id, 0)) >= int(def.target) else "进行中"


func upgrade_cost(id: String) -> int:
	var def := OperationsCatalog.facility(id)
	return int(def.get("cost", 0)) * int(levels.get(id, 1))


func hp_bonus() -> int:
	return (int(levels.training) - 1) * 10


func energy_bonus() -> int:
	return int(levels.power) - 1


func notify_changed() -> void:
	revision.set_value(int(revision.get_value()) + 1)
