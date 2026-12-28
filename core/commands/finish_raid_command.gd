class_name FinishRaidCommand
extends GxCommand
## 统一结算出口；失败仅丢本局新拾取的物品，已消耗和主动留在箱内的物品不返还。

var _abandon: bool


func _init(abandon: bool = false) -> void:
	_abandon = abandon


func _on_execute() -> void:
	var m := get_model(BattleModel) as BattleModel
	var pack := get_model(BackpackModel) as BackpackModel
	if m == null or pack == null or not m.in_raid() or not m.report.is_empty():
		return
	var cause := ""
	if m.player_hp <= 0:
		cause = "行动中倒下"
	elif m.exit_progress >= m.exit_required and m.player_pos == m.exit_cell and m.phase == "player":
		cause = "撤离成功"
	elif m.turn >= m.turn_limit:
		cause = "撤离超时"
	elif _abandon:
		cause = "放弃行动"
	else:
		return
	var success := cause == "撤离成功"
	var bonus := ""
	if success and m.enemy_count() == 0:
		var system := get_system(BattleSystem) as BattleSystem
		bonus = system.grant_victory_reward(m, pack, get_model(LootModel) as LootModel, get_system(InventorySystem) as InventorySystem)
	var names: PackedStringArray = []
	var value := 0
	for item: Dictionary in pack.get_items():
		var uid := int(item.get("uid", -1))
		if m.start_uids.has(uid):
			continue
		var def := LootCatalog.item_def(String(item.get("def_id", "")))
		names.append(String(def.get("name", "物品")))
		value += int(def.get("value", 0))
		if not success:
			pack.remove_by_uid(uid)
	m.report = {"success": success, "cause": cause, "names": names, "value": value, "bonus": bonus, "turn": m.turn, "remaining": pack.item_count()}
	m.set_phase("extracted" if success else "lose")
	var searched := 0
	var loot := get_model(LootModel) as LootModel
	for chest: Dictionary in m.get_chests():
		var container := loot.get_container(int(chest.get("container_id", -1)))
		if bool(container.get("searched", false)):
			searched += 1
	var event := RaidFinishedEvent.new()
	event.success = success
	event.metrics = {"extract": 1, "items": names.size(), "value": value, "search": searched}
	send_event(event)
