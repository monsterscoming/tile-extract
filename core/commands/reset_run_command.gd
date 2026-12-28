class_name ResetRunCommand
extends GxCommand
## 意图：清空背包、仓库与搜刮状态（演示用重置）。

func _on_execute() -> void:
	var backpack := get_model(BackpackModel) as BackpackModel
	var stash := get_model(StashModel) as StashModel
	var loot_model := get_model(LootModel) as LootModel
	if backpack != null:
		backpack.clear()
	if stash != null:
		stash.clear()
	if loot_model != null:
		loot_model.reset_run()
