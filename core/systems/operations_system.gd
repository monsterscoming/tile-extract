class_name OperationsSystem
extends GxSystem
## 部门目标统计和设施加成不依赖任何界面是否打开。


func _on_init() -> void:
	register_event(RaidPreparedEvent, _prepared)
	register_event(RaidFinishedEvent, _finished)


func _prepared(_event: RaidPreparedEvent) -> void:
	var base := get_model(OperationsModel) as OperationsModel
	var battle := get_model(BattleModel) as BattleModel
	battle.set_player_max_hp(battle.player_max_hp + base.hp_bonus())
	battle.set_player_hp(battle.player_max_hp)
	battle.set_energy(battle.energy + base.energy_bonus())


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
		var amount := int(event.metrics.get(String(def.metric), 0))
		base.progress[id] = mini(int(def.target), int(base.progress.get(id, 0)) + amount)
	base.notify_changed()
