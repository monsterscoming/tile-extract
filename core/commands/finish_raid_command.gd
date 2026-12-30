class_name FinishRaidCommand
extends GxCommand
## 统一结算出口；失败时背包内全部物资与四个装备槽的装备都丢失（保险箱、安全仓库与货架保留），已消耗的物品不返还。

var _abandon: bool


func _init(abandon: bool = false) -> void:
	_abandon = abandon


func _on_execute() -> void:
	var m := get_model(BattleModel) as BattleModel
	var pack := get_model(BackpackModel) as BackpackModel
	if m == null or pack == null or not m.in_raid() or not m.report.is_empty():
		return
	var system := get_system(BattleSystem) as BattleSystem
	var cause := ""
	if m.player_hp <= 0:
		cause = "行动中倒下"
	elif m.exit_progress >= m.exit_required and m.player_pos == m.exit_cell and m.phase == "player" and (system == null or system.exit_is_open(m)):
		cause = "撤离成功"
	elif m.turn >= m.turn_limit:
		# 副本内时限耗尽：整局失败（副本时钟独立，报错文案与主图撤离超时区分）
		cause = "副本超时" if m.in_sub_room() else "撤离超时"
	elif _abandon:
		cause = "放弃行动"
	else:
		return
	var success := cause == "撤离成功"
	var bonus := ""
	if success and m.enemy_count() == 0:
		if system != null:
			bonus = system.grant_victory_reward(m, pack, get_model(LootModel) as LootModel, get_system(InventorySystem) as InventorySystem)
	var names: PackedStringArray = []
	var gear_names: PackedStringArray = []
	var value := 0
	var rig := get_model(RigModel) as RigModel
	if success:
		for item: Dictionary in pack.get_items():
			var uid := int(item.get("uid", -1))
			if m.start_uids.has(uid):
				continue
			var def := LootCatalog.item_def(String(item.get("def_id", "")))
			names.append(String(def.get("name", "物品")))
			value += int(def.get("value", 0))
	else:
		# 失败全损：背包里的全部物资（含本局带入的）与装备槽上的装备一并丢失，只保保险箱与安全仓库。
		for item: Dictionary in pack.get_items():
			var def := LootCatalog.item_def(String(item.get("def_id", "")))
			names.append(String(def.get("name", "物品")))
			value += int(def.get("value", 0))
		pack.clear()
		m.prune_loadout(pack)
		if rig != null:
			for i: int in range(rig.sockets.size()):
				for item: Dictionary in rig.sockets[i].get_items():
					var gdef := LootCatalog.item_def(String(item.get("def_id", "")))
					gear_names.append(String(gdef.get("name", "装备")))
				rig.sockets[i].clear()
			rig.notify_changed()
			# 装备清空后出击整备失效：大厅按钮会提示重新整备，装备可向电话交易员回收或换购。
			m.kit = rig.current()
		m.has_gear = false
		m.equipped_color = ""
	# 撤离成功时结算「上交信用」类条件（中途离开信标 / 失败不扣）
	var exit_cost: int = system.pay_exit_cost(m, pack) if success and system != null else 0
	# 保险箱保底：失败不动保险箱；安全箱内一切原样保留，报告单列出来让玩家看得见
	var vault := get_model(VaultModel) as VaultModel
	var vault_names: PackedStringArray = []
	var vault_value := 0
	if vault != null:
		for item: Dictionary in vault.get_items():
			var vdef := LootCatalog.item_def(String(item.get("def_id", "")))
			vault_names.append(String(vdef.get("name", "物品")))
			vault_value += int(vdef.get("value", 0))
	var report_data := {"success": success, "cause": cause, "names": names, "value": value, "bonus": bonus,
		"turn": m.turn, "limit": m.turn_limit, "remaining": pack.item_count(), "exit_cost": exit_cost,
		"gear_names": gear_names, "vault_names": vault_names, "vault_value": vault_value}
	var loot := get_model(LootModel) as LootModel
	# 在副本里结束（超时 / 倒下 / 放弃）：先把副本上下文撤掉、主图快照恢复回来，
	# 这样报告背后和「重新出击 / 返回大厅」看到的都是主图（active_room = 主图），不会卡在副本里。
	if m.in_sub_room():
		var saved: Dictionary = m.sub_return_state()
		var battle_raw: Variant = saved.get("battle", {})
		var loot_raw: Variant = saved.get("loot", {})
		var carry := {"player_hp": m.player_hp, "energy": m.energy, "equipped_color": m.equipped_color}
		if battle_raw is Dictionary:
			m.restore_raid_snapshot(battle_raw, carry)
		m.set_sub_context(false)
		if loot_raw is Dictionary and loot != null:
			loot.restore_raid_snapshot(loot_raw)
		m.prune_loadout(pack)
	m.report = report_data
	m.set_phase("extracted" if success else "lose")
	var searched := 0
	for chest: Dictionary in m.get_chests():
		var container := loot.get_container(int(chest.get("container_id", -1)))
		if bool(container.get("searched", false)):
			searched += 1
	var event := RaidFinishedEvent.new()
	event.success = success
	if success:
		m.record_order("extract", m.exit_cell)
	event.metrics = {"extract": 1, "items": names.size(), "value": value, "search": searched,
		"weather": m.weather, "orders": m.quest_done.duplicate() if success else {}}
	send_event(event)
