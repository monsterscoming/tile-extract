class_name SearchTurnCommand
extends GxCommand
## 意图：让"当前打开的容器"自动推进 1 格搜索。
## 没有活动容器、容器已搜完、或不在搜索中时什么都不做（保证重复打开不扣回合）。

func _on_execute() -> void:
	var loot_model := get_model(LootModel) as LootModel
	var loot_system := get_system(LootSystem) as LootSystem
	if loot_model == null or loot_system == null:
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
	for def_id: String in def_ids:
		loot_model.add_loot(id, {"uid": loot_model.new_uid(), "def_id": def_id})
	loot_model.complete_container(id)
	send_event(SearchProgressedEvent.create(id, tier, done, total, true))
	send_event(LootFoundEvent.create(id, tier, def_ids.size()))
