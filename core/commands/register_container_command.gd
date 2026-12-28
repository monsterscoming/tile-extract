class_name RegisterContainerCommand
extends GxCommand
## 意图：把场景里的容器占位注册进模型（id + 档位 → 搜索总回合数）。
## 重复注册同一个 id 只更新档位与回合数，不重置进度。

var _container_id: int
var _tier: String


func _init(container_id: int, tier: String) -> void:
	_container_id = container_id
	_tier = tier


func _on_execute() -> void:
	var loot_model := get_model(LootModel) as LootModel
	var loot_system := get_system(LootSystem) as LootSystem
	if loot_model == null or loot_system == null:
		return
	var total: int = loot_system.container_turns(_tier)
	if total <= 0:
		push_warning("RegisterContainerCommand: unknown container tier '%s'" % _tier)
		return
	loot_model.register_container(_container_id, _tier, total)
