class_name SearchTurnCommand
extends GxCommand
## 意图：让"当前打开的容器"自动推进 1 格搜索。
## 搜满时按容器权重表抽战利品，用与背包/仓库相同的 InventorySystem.auto_place 摆进容器的 6×4 战利品格。
## 没有活动容器、容器已搜完、或不在搜索中时什么都不做（保证重复打开不扣回合）。

func _on_execute() -> void:
	var loot_model := get_model(LootModel) as LootModel
	var loot_system := get_system(LootSystem) as LootSystem
	var inventory := get_system(InventorySystem) as InventorySystem
	if loot_model == null or loot_system == null or inventory == null:
		return
	var id: int = int(loot_model.active_container_id.get_value())
	var container: Dictionary = loot_model.get_container(id)
	if container.is_empty() or not loot_model.is_searching(id):
		return
	var tier: String = String(container.get("tier", ""))
	var total: int = int(container.get("total", 0))
	var done: int = loot_model.advance_search(id)
	if done < total:
		send_event(SearchProgressedEvent.create(id, tier, done, total, false))
		return
	var def_ids: Array[String] = loot_system.roll_def_ids(tier, loot_model.rng)
	var loot_grid: GridModel = loot_model.get_loot_grid(id)
	var placed: int = 0
	for def_id: String in def_ids:
		if loot_grid != null and inventory.auto_place(loot_grid, {"uid": loot_model.new_uid(), "def_id": def_id}):
			placed += 1
	loot_model.complete_container(id)
	send_event(SearchProgressedEvent.create(id, tier, done, total, true))
	send_event(LootFoundEvent.create(id, tier, placed))
