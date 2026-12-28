class_name StartSearchCommand
extends GxCommand
## 意图：选一个容器等级开始搜索（进度归零；已搜出的待拾取物品保留）。

var _tier: String


func _init(tier: String) -> void:
	_tier = tier


func _on_execute() -> void:
	var loot_model := get_model(LootModel) as LootModel
	var loot_system := get_system(LootSystem) as LootSystem
	if loot_model == null or loot_system == null:
		return
	var total: int = loot_system.container_turns(_tier)
	if total <= 0:
		push_warning("StartSearchCommand: unknown container tier '%s'" % _tier)
		return
	loot_model.begin_search(_tier, total)
	send_event(SearchProgressedEvent.create(_tier, 0, total, false))
