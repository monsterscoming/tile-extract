class_name ExitSubRoomCommand
extends GxCommand
## 意图：站在副本返回信标（子关卡 exit_cell）上按 E → 离开副本回到主图（规则书 v1.0）。
## 规则：
##   · 离开动作让副本回合 +1（按下 E 即成功离开，不触发副本敌方阶段，也不会因副本时限被判失败）；
##   · 用进入时拍的快照原样恢复主图（地图 / 敌人 / 宝箱与容器 / 探索 / 机关 / 补给站 / 已开的门 / 延时罐 / 回合 / 负面状态）；
##   · 从副本带出来的是玩家当前状态：血量、能量、当前武器、背包（含副本里捡的物资）；补给栏按背包现存物品剪枝；
##   · 回到主图后若主图剩余回合已为 0（进门时只剩 1 回合），按正常超时结算（FinishRaidCommand）。

func _init() -> void:
	pass


func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var system := get_system(BattleSystem) as BattleSystem
	var loot := get_model(LootModel) as LootModel
	var pack := get_model(BackpackModel) as BackpackModel
	if model == null or system == null or loot == null:
		return
	if model.phase != "player" or not model.in_sub_room() or not model.report.is_empty():
		return
	if model.player_pos != model.exit_cell:
		return
	var saved: Dictionary = model.sub_return_state()
	if saved.is_empty():
		return
	var battle_snapshot: Dictionary = {}
	var loot_snapshot: Dictionary = {}
	var battle_raw: Variant = saved.get("battle", {})
	var loot_raw: Variant = saved.get("loot", {})
	if battle_raw is Dictionary:
		battle_snapshot = battle_raw
	if loot_raw is Dictionary:
		loot_snapshot = loot_raw
	# 离开动作：副本时钟走 1 拍（不触发副本敌方阶段，也不因副本耗尽失败）
	model.set_turn(model.turn + 1)
	# 带出玩家状态：血量 / 能量 / 当前武器
	var carry := {
		"player_hp": model.player_hp,
		"energy": model.energy,
		"equipped_color": model.equipped_color,
	}
	# 恢复主图与主图容器（副本容器整体撤掉），清掉副本上下文
	model.restore_raid_snapshot(battle_snapshot, carry)
	model.set_sub_context(false)
	loot.restore_raid_snapshot(loot_snapshot)
	model.record_order("visit", saved.get("portal", RaidRoom.OFF))
	model.prune_loadout(pack)
	var back_name: String = model.active_room.title if model.active_room != null else "主图"
	send_event(BattleLogEvent.create("返回主图【%s】。" % back_name, "sub_exit"))
	# 主图超时判定：进门时主图只剩 1 回合 → 回来时已到时限，按正常超时结算（失败）
	if model.player_hp <= 0 or (model.turn >= model.turn_limit and model.exit_progress < model.exit_required):
		send_command(FinishRaidCommand.new())
		return
	system.compute_intents(model)
