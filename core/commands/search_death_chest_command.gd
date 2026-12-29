class_name SearchDeathChestCommand
extends GxCommand
## 意图：在战斗中搜索「死亡宝箱」——敌人倒下后留在原地、超过格子边界的容器——推进 1 格搜索进度。
## 搜满时按宝箱档位抽战利品，用与背包/容器相同的 InventorySystem.auto_place 摆进它自己的 6×4 容器格。
## 玩家回合里搜索算 1 回合：推进回合并进入敌方阶段（还活着的敌人照常行动）；
## 已全灭（phase == "win"）时只是原地搜，不进入敌方阶段、不耗回合。
## 不是死亡宝箱容器（id 小于 CHEST_CONTAINER_BASE）/ 已搜完 / 不存在 → 无效。

var _container_id: int


func _init(container_id: int) -> void:
	_container_id = container_id


func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var loot_model := get_model(LootModel) as LootModel
	var loot_system := get_system(LootSystem) as LootSystem
	var inventory := get_system(InventorySystem) as InventorySystem
	if model == null or loot_model == null or loot_system == null or inventory == null:
		return
	if model.phase != "player" and model.phase != "win":
		return
	if _container_id < BattleModel.CHEST_CONTAINER_BASE or (model.in_raid() and not model.chest_in_reach(_container_id)):
		return
	var container: Dictionary = loot_model.get_container(_container_id)
	if container.is_empty() or not loot_model.is_searching(_container_id):
		return
	var tier: String = String(container.get("tier", ""))
	var total: int = int(container.get("total", 0))
	var done: int = loot_model.advance_search(_container_id)
	if done < total:
		send_event(SearchProgressedEvent.create(_container_id, tier, done, total, false))
	else:
		var def_ids: Array[String] = loot_system.roll_def_ids(tier, loot_model.rng)
		var loot_grid: GridModel = loot_model.get_loot_grid(_container_id)
		var placed: int = 0
		for def_id: String in def_ids:
			if loot_grid != null and inventory.auto_place(loot_grid, {"uid": loot_model.new_uid(), "def_id": def_id}):
				placed += 1
		loot_model.complete_container(_container_id)
		send_event(SearchProgressedEvent.create(_container_id, tier, done, total, true))
		send_event(LootFoundEvent.create(_container_id, tier, placed))
	if model.phase == "player":
		if model.in_raid():
			send_command(AdvanceRaidCommand.new())
			return
		model.set_turn(model.turn + 1)
		model.tick_statuses()
		model.begin_enemy_phase()
