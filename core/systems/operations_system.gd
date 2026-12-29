class_name OperationsSystem
extends GxSystem
## 目标事件仅记录在当局；阶段及信用在撤离结算后才持久化。


func _on_init() -> void:
	register_event(RaidPreparedEvent, _prepared)
	register_event(SearchProgressedEvent, _searched)
	register_event(RaidFinishedEvent, _finished)


func _prepared(_event: RaidPreparedEvent) -> void:
	var base := get_model(OperationsModel) as OperationsModel
	var battle := get_model(BattleModel) as BattleModel
	battle.set_player_max_hp(battle.player_max_hp + base.hp_bonus())
	battle.set_player_hp(battle.player_max_hp)
	battle.set_energy(battle.energy + base.energy_bonus())


func _searched(event: SearchProgressedEvent) -> void:
	if not event.completed:
		return
	var battle := get_model(BattleModel) as BattleModel
	if battle.quest_jobs.is_empty() or battle.in_sub_room() or not battle.in_raid():
		return
	for chest: Dictionary in battle.get_chests():
		if chest.container_id == event.container_id and chest.get("type") == "cache":
			battle.record_order("search", chest.pos)
			return


func _finished(event: RaidFinishedEvent) -> void:
	if not event.success:
		return
	var base := get_model(OperationsModel) as OperationsModel
	base.extractions += 1
	base.credits += OperationsCatalog.EXTRACTION_PAY
	for id: String in base.accepted:
		if id in base.claimed:
			continue
		var def := OperationsCatalog.task(id)
		if def.is_empty():
			continue
		var amount := 0
		match def.metric:
			"stages":
				amount = int(event.metrics.get("orders", {}).get(id, false))
			"weather":
				amount = int(event.metrics.get("weather", "") == def.get("weather", ""))
			_:
				amount = int(event.metrics.get(def.metric, 0))
		base.progress[id] = mini(int(def.target), int(base.progress.get(id, 0)) + amount)
	base.notify_changed()
