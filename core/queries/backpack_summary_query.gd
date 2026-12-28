class_name BackpackSummaryQuery
extends GxQuery
## 只读问题：背包当前占用 / 容量 / 件数 / 总价值。

func _on_run() -> Variant:
	var backpack := get_model(BackpackModel) as BackpackModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if backpack == null or inventory == null:
		return {}
	return {
		"used_cells": inventory.used_cells(backpack),
		"capacity_cells": backpack.width * backpack.height,
		"item_count": backpack.item_count(),
		"total_value": inventory.total_value(backpack),
	}
