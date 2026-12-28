class_name SearchTurnCommand
extends GxCommand
## 意图：花 1 个回合推进搜索 1 格；搜满这一回合就摇战利品并放入待拾取列表。

func _on_execute() -> void:
	var loot_model := get_model(LootModel) as LootModel
	var loot_system := get_system(LootSystem) as LootSystem
	if loot_model == null or loot_system == null:
		return
	var tier: String = String(loot_model.container_tier.get_value())
	if not loot_model.is_searching() or loot_model.is_search_complete():
		return
	var done: int = loot_model.advance_search()
	var total: int = loot_model.search_total
	if done < total:
		send_event(SearchProgressedEvent.create(tier, done, total, false))
		return
	var def_ids: Array[String] = loot_system.roll_def_ids(tier, loot_model.rng)
	for def_id: String in def_ids:
		loot_model.add_pending({"uid": loot_model.new_uid(), "def_id": def_id})
	send_event(SearchProgressedEvent.create(tier, done, total, true))
	send_event(LootFoundEvent.create(tier, def_ids.size()))
