extends SceneTree
## 保险箱（v1.2 P1）：
## 1) 四档规格 1×2 / 2×2 / 2×3 / 3×3（2/4/6/9 格）与驻地工坊「保险库」4 级同步；
## 2) 背包 ↔ 安全箱搬运（放入 / 取出 / 压物交换 / 保险箱内整理 / 越界拒绝 / 容量硬边界 kings_crown）；
## 3) 死亡/放弃失败清空背包全部物资（含本局带入）与四个装备槽，安全箱与安全仓库保留，报告单列 vault_names / vault_value；
## 4) 成功撤离的任务 metric 不重复计入安全箱物品；副本快照不含安全箱；
## 5) 真实场景：大厅仓库页保险箱网格随升级扩容，可从仓库拖入安全箱。

var a := GameArchitecture.new()
var failed := 0
var _model: BattleModel
var _bag: BackpackModel
var _vault: VaultModel
var _stash: StashModel
var _ops: OperationsModel
var _inv: InventorySystem
var _metrics: Dictionary = {}
var _uid := 5000


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, message: String) -> void:
	if not value:
		failed += 1
		print("FAIL: ", message)


func _next_uid() -> int:
	_uid += 1
	return _uid


func _run() -> void:
	a.initialize()
	_model = a.get_model(BattleModel) as BattleModel
	_bag = a.get_model(BackpackModel) as BackpackModel
	_vault = a.get_model(VaultModel) as VaultModel
	_stash = a.get_model(StashModel) as StashModel
	_ops = a.get_model(OperationsModel) as OperationsModel
	_inv = a.get_system(InventorySystem) as InventorySystem
	# 开局配发整套装备（四槽各穿默认件，其余备件进仓库），供失败全损用例验证装备一并丢失
	a.send_command(RigCommand.new())
	var handler := func(event: RaidFinishedEvent) -> void:
		_metrics = event.metrics.duplicate()
	a.register_event(RaidFinishedEvent, handler)
	_test_catalog()
	_test_upgrade_sync()
	_test_transfer()
	_test_failure_keeps_vault()
	_test_success_metrics_exclude_vault()
	_test_snapshot_untouched()
	a.unregister_event(RaidFinishedEvent, handler)
	a.deinitialize()
	await _navigation()
	print("VAULT: all passed" if failed == 0 else "VAULT: %d failures" % failed)
	quit(0 if failed == 0 else 1)


## 10×8 无障碍测试场；exit (8,1)、spawn (1,6)，exit_turns 3、时限 40。
func _make_room() -> RaidRoom:
	var rows: Array[String] = ["##########"]
	for y: int in range(1, 7):
		var line := "#"
		for x: int in range(1, 9):
			line += "bop"[(x + y) % 3]
		line += "#"
		rows.append(line)
	rows.append("##########")
	var room := RaidRoom.new()
	room.title = "保险箱测试场"
	room.brief = "保险箱测试"
	room.terrain = "\n".join(rows)
	room.spawn = Vector2i(1, 6)
	room.exit_cell = Vector2i(8, 1)
	room.cache_cell = RaidRoom.OFF
	room.melee = RaidRoom.OFF
	room.crossbow = RaidRoom.OFF
	room.turn_limit = 40
	room.exit_turns = 3
	room.turn_pickups = 0
	return room


func _reset_grids() -> void:
	GxWriteGuard.begin()
	_bag.clear()
	_vault.clear()
	_stash.clear()
	GxWriteGuard.end()


func _enter_raid(items: Array = []) -> void:
	GxWriteGuard.begin()
	_bag.clear()
	_vault.clear()
	for raw: Variant in items:
		if raw is Dictionary:
			_bag.add_item(raw)
	GxWriteGuard.end()
	a.send_command(SetupBattleCommand.new("vault_test", _make_room()))
	_metrics = {}


func _test_catalog() -> void:
	var sizes: Array[Vector2i] = [Vector2i(1, 2), Vector2i(2, 2), Vector2i(2, 3), Vector2i(3, 3)]
	var cells: Array[int] = [2, 4, 6, 9]
	for level: int in range(1, 5):
		_check(VaultCatalog.size_of(level) == sizes[level - 1], "规格 %d 级 = %s" % [level, str(sizes[level - 1])])
		_check(VaultCatalog.cells_of(level) == cells[level - 1], "格数 %d 级 = %d" % [level, cells[level - 1]])
	_check(VaultCatalog.name_of(1) == "1×2（2 格 · 绿阶）", "规格名含尺寸与颜色等级：%s" % VaultCatalog.name_of(1))
	_check(VaultCatalog.name_of(4) == "3×3（9 格 · 金阶）", "4 级名含金阶：%s" % VaultCatalog.name_of(4))
	var facility := OperationsCatalog.facility("vault")
	_check(facility.get("title", "") == "保险库" and int(facility.get("cost", 0)) == 500, "工坊第 4 设施「保险库」，基础消耗 500")
	_check(OperationsCatalog.effect("vault", 4) == "保险箱规格  3×3（9 格）", "effect 文案：%s" % OperationsCatalog.effect("vault", 4))
	# 初始 VaultModel：1 级 1×2；工坊初始等级表含 vault
	_check(_vault.level == 1 and _vault.width == 1 and _vault.height == 2, "保险箱初始 1×2")
	_check(int(_ops.levels.get("vault", 0)) == 1, "OperationsModel 初始含 vault 等级 1")
	# 容量硬边界：1×2 / 2×2 装不下 2×3 的黑色软盘；3×4 的王冠任何规格都装不进
	_check(_inv.fits(_vault, "black_floppy", 0, 0) == false, "1×2 装不下 2×3 黑色软盘")
	_check(_inv.fits(_vault, "bolt", 0, 0) == true, "1×2 可放 1×2 螺栓")
	_check(_inv.fits(_vault, "kings_crown", 0, 0) == false, "1×2 装不下 3×4 王冠")
	for level: int in range(1, 5):
		GxWriteGuard.begin()
		_vault.apply_level(level)
		GxWriteGuard.end()
		_check(_inv.fits(_vault, "kings_crown", 0, 0) == false, "王冠塞不进 %d 级保险箱" % level)
		_check(_inv.fits(_vault, "black_floppy", 0, 0) == (level >= 3), "%d 级保险箱装 2×3 黑色软盘 = %s" % [level, str(level >= 3)])
	# 复原 1 级
	GxWriteGuard.begin()
	_vault.apply_level(1)
	GxWriteGuard.end()


func _test_upgrade_sync() -> void:
	_reset_grids()
	GxWriteGuard.begin()
	_ops.levels["vault"] = 1
	_ops.credits = 1200
	_vault.apply_level(1)
	GxWriteGuard.end()
	var rev_before: int = int(_vault.revision.get_value())
	a.send_command(OperationsCommand.new("upgrade", "vault"))
	_check(_ops.credits == 700 and _vault.level == 2, "升级保险库 1→2：扣 500，等级 2")
	_check(_vault.width == 2 and _vault.height == 2, "2 级保险箱 2×2")
	_check(int(_vault.revision.get_value()) > rev_before, "升级后 revision 递增（视图重画）")
	# 下一阶 1000 > 余额 700：拒绝且不扣费
	a.send_command(OperationsCommand.new("upgrade", "vault"))
	_check(_ops.credits == 700 and _vault.level == 2, "余额不足拒绝升级")
	# 已有物品升级后保持原坐标
	GxWriteGuard.begin()
	_vault.add_item({"uid": _next_uid(), "def_id": "ap_mag", "x": 1, "y": 1})
	GxWriteGuard.end()
	var kept_uid: int = int(_vault.get_items()[0]["uid"])
	GxWriteGuard.begin()
	_ops.credits = 5000
	GxWriteGuard.end()
	a.send_command(OperationsCommand.new("upgrade", "vault"))
	_check(_vault.level == 3 and _vault.width == 2 and _vault.height == 3, "3 级保险箱 2×3，扣 1000")
	_check(_ops.credits == 4000, "3 级升级后余额 4000")
	var kept: Dictionary = _vault.item_by_uid(kept_uid)
	_check(not kept.is_empty() and int(kept.get("x", -1)) == 1 and int(kept.get("y", -1)) == 1, "升级后已有物品坐标不变")
	a.send_command(OperationsCommand.new("upgrade", "vault"))
	_check(_vault.level == 4 and _vault.width == 3 and _vault.height == 3 and _ops.credits == 2500, "4 级保险箱 3×3，扣 1500")
	a.send_command(OperationsCommand.new("upgrade", "vault"))
	_check(_vault.level == 4 and _ops.credits == 2500, "满级后不再扣费")
	# 复原 1 级给后续用例
	GxWriteGuard.begin()
	_ops.levels["vault"] = 1
	_ops.credits = 1200
	_vault.apply_level(1)
	_vault.clear()
	GxWriteGuard.end()


func _test_transfer() -> void:
	_reset_grids()
	# 大厅：保险箱 ↔ 仓库 互通
	var s_uid := _next_uid()
	GxWriteGuard.begin()
	_stash.add_item({"uid": s_uid, "def_id": "spring", "x": 0, "y": 0})
	GxWriteGuard.end()
	a.send_command(VaultMoveCommand.new("stash", "vault", s_uid, 0, 0, false))
	_check(not _vault.item_by_uid(s_uid).is_empty() and _stash.item_by_uid(s_uid).is_empty(), "大厅：仓库 → 保险箱拖入")
	a.send_command(VaultMoveCommand.new("vault", "stash", s_uid))
	_check(_vault.item_by_uid(s_uid).is_empty() and not _stash.item_by_uid(s_uid).is_empty(), "大厅：保险箱 → 仓库双击取出")
	# 局内：保险箱只与背包互通
	_enter_raid([])
	var u1 := _next_uid()
	var u2 := _next_uid()
	var u3 := _next_uid()
	GxWriteGuard.begin()
	_bag.add_item({"uid": u1, "def_id": "bolt", "x": 0, "y": 0})
	_bag.add_item({"uid": u2, "def_id": "gear", "x": 4, "y": 0})
	_stash.add_item({"uid": u3, "def_id": "ap_mag", "x": 0, "y": 0})
	GxWriteGuard.end()
	# 1) 背包 → 安全箱（指定落点）
	a.send_command(VaultMoveCommand.new("backpack", "vault", u1, 0, 0, false))
	var moved: Dictionary = _vault.item_by_uid(u1)
	_check(not moved.is_empty() and int(moved.get("x", -1)) == 0 and int(moved.get("y", -1)) == 0, "局内：螺栓放入安全箱 (0,0)")
	_check(_bag.item_by_uid(u1).is_empty(), "局内：放入后离开背包")
	_check(_model.turn == 0, "安全箱存取不耗回合")
	# 2) 局内不能直接与仓库互通
	a.send_command(VaultMoveCommand.new("stash", "vault", u3, 0, 0, false))
	_check(not _stash.item_by_uid(u3).is_empty() and _vault.item_by_uid(u3).is_empty(), "局内：仓库不能直接放入保险箱")
	a.send_command(VaultMoveCommand.new("vault", "stash", u1, 0, 0, false))
	_check(not _vault.item_by_uid(u1).is_empty(), "局内：保险箱不能直接放回仓库")
	# 3) 越界 / 容量拒绝：2×3 黑色软盘放不进 1×2 安全箱
	var floppy := _next_uid()
	GxWriteGuard.begin()
	_bag.add_item({"uid": floppy, "def_id": "black_floppy", "x": 0, "y": 1})
	GxWriteGuard.end()
	# 背包 6×4：2×3 放 (0,1) 占 y=1..3 可行
	a.send_command(VaultMoveCommand.new("backpack", "vault", floppy, 0, 0, false))
	_check(not _bag.item_by_uid(floppy).is_empty() and _vault.item_by_uid(floppy).is_empty(), "1×2 安全箱拒收 2×3 黑色软盘")
	# 4) 压物交换：齿轮（背包 1×1）拖到安全箱 (0,1) 压住螺栓（1×2）→ 齿轮落入 (0,1)，螺栓搬回背包空位
	a.send_command(VaultMoveCommand.new("backpack", "vault", u2, 0, 1, false))
	var gear_in_vault: Dictionary = _vault.item_by_uid(u2)
	var bolt_back: Dictionary = _bag.item_by_uid(u1)
	_check(not gear_in_vault.is_empty() and int(gear_in_vault.get("y", -1)) == 1, "交换：齿轮落入安全箱 (0,1)")
	_check(not bolt_back.is_empty(), "交换：被压住的螺栓搬回背包")
	# 5) 保险箱内整理：齿轮 (0,1) → (0,0)
	a.send_command(VaultMoveCommand.new("vault", "vault", u2, 0, 0, false))
	gear_in_vault = _vault.item_by_uid(u2)
	_check(not gear_in_vault.is_empty() and int(gear_in_vault.get("y", -1)) == 0, "安全箱内整理：齿轮移到 (0,0)")
	# 6) 取回背包（自动找空位）
	a.send_command(VaultMoveCommand.new("vault", "backpack", u2))
	_check(_vault.item_by_uid(u2).is_empty() and not _bag.item_by_uid(u2).is_empty(), "安全箱 → 背包双击取出")


func _test_failure_keeps_vault() -> void:
	var rig := a.get_model(RigModel) as RigModel
	_check(rig.issued and rig.current() == Vector3i(0, 1, 0) and rig.sockets[3].get_items().size() == 1,
		"配发后四槽到位、默认整备 (0,1,0) + 标准外勤包")
	# 1) 放弃行动：背包全部物资（含本局带入）与装备槽全丢，安全箱与仓库全留
	var old := _next_uid()
	_enter_raid([{"uid": old, "def_id": "ration", "x": 0, "y": 0}])
	var fresh_item := _next_uid()
	var v1 := _next_uid()
	var v2 := _next_uid()
	GxWriteGuard.begin()
	_bag.add_item({"uid": fresh_item, "def_id": "copper_wire", "x": 1, "y": 0})
	_vault.add_item({"uid": v1, "def_id": "ap_mag", "x": 0, "y": 0})
	_vault.add_item({"uid": v2, "def_id": "ration", "x": 0, "y": 1})
	GxWriteGuard.end()
	var stash_before: Array[Dictionary] = _stash.get_items()
	a.send_command(FinishRaidCommand.new(true))
	_check(not bool(_model.report.get("success", true)) and _model.report.get("cause", "") == "放弃行动", "放弃行动 → 失败结算")
	_check(_bag.get_items().is_empty() and _bag.item_by_uid(old).is_empty() and _bag.item_by_uid(fresh_item).is_empty(),
		"失败清空背包全部物资（含带入物）")
	_check(not _vault.item_by_uid(v1).is_empty() and not _vault.item_by_uid(v2).is_empty(), "失败后安全箱内物品全部保留")
	var vault_names: PackedStringArray = _model.report.get("vault_names", PackedStringArray())
	_check(vault_names.size() == 2 and vault_names.has("破甲弹") and vault_names.has("军粮"), "报告 vault_names 列出保底物品：%s" % str(vault_names))
	_check(int(_model.report.get("vault_value", 0)) == 110 + 50, "报告 vault_value = 160，实际 %d" % int(_model.report.get("vault_value", -1)))
	var lost: PackedStringArray = _model.report.get("names", PackedStringArray())
	_check(lost.size() == 2 and lost.has("军粮") and lost.has("铜线"), "报告损失清单列出背包全部物资（含带入，共 2 件）：%s" % str(lost))
	var lost_gear: PackedStringArray = _model.report.get("gear_names", PackedStringArray())
	_check(lost_gear.size() == 4 and lost_gear.has("折锋阔剑") and lost_gear.has("蓄能背心") and lost_gear.has("共振") and lost_gear.has("标准外勤包"),
		"报告损失装备列出四槽装备：%s" % str(lost_gear))
	_check(rig.sockets[0].get_items().is_empty() and rig.sockets[1].get_items().is_empty()
		and rig.sockets[2].get_items().is_empty() and rig.sockets[3].get_items().is_empty(), "失败后四个装备槽全部清空")
	_check(not _model.has_gear and _model.kit == Vector3i(-1, -1, -1) and _model.equipped_color == "",
		"失败后出击整备失效（无装备 / 无武器色）")
	_check(_stash.get_items() == stash_before, "失败后安全仓库原样保留")
	# 2) 行动中倒下：同样背包全损、装备槽全空、安全箱全留
	var old2 := _next_uid()
	_enter_raid([{"uid": old2, "def_id": "ration", "x": 0, "y": 0}])
	var fresh2 := _next_uid()
	var v3 := _next_uid()
	var v4 := _next_uid()
	GxWriteGuard.begin()
	_bag.add_item({"uid": fresh2, "def_id": "tape", "x": 1, "y": 0})
	_vault.add_item({"uid": v3, "def_id": "ap_mag", "x": 0, "y": 0})
	_vault.add_item({"uid": v4, "def_id": "ration", "x": 0, "y": 1})
	_model.set_player_hp(0)
	GxWriteGuard.end()
	a.send_command(FinishRaidCommand.new())
	_check(_model.report.get("cause", "") == "行动中倒下", "HP 归零 → 倒下结算")
	_check(_bag.get_items().is_empty() and _bag.item_by_uid(fresh2).is_empty() and _bag.item_by_uid(old2).is_empty(),
		"倒下：清空背包全部物资（含带入）")
	_check(not _vault.item_by_uid(v3).is_empty() and not _vault.item_by_uid(v4).is_empty(), "倒下：安全箱内容保留")
	_check(_model.report.get("gear_names", PackedStringArray()).is_empty(), "倒下：已无装备可丢时损失装备为空")


func _test_success_metrics_exclude_vault() -> void:
	var old := _next_uid()
	_enter_raid([{"uid": old, "def_id": "ration", "x": 0, "y": 0}])
	var fresh_item := _next_uid()
	var v1 := _next_uid()
	GxWriteGuard.begin()
	_bag.add_item({"uid": fresh_item, "def_id": "copper_wire", "x": 1, "y": 0})
	_vault.add_item({"uid": v1, "def_id": "ap_mag", "x": 0, "y": 0})
	_model.set_reward_granted(true)
	_model.set_player_pos(_model.exit_cell)
	_model.exit_progress = _model.exit_required
	GxWriteGuard.end()
	a.send_command(FinishRaidCommand.new())
	_check(bool(_model.report.get("success", false)) and _model.report.get("cause", "") == "撤离成功", "撤离成功结算")
	_check(int(_metrics.get("items", -1)) == 1, "任务 metric items 只算背包新得（1），安全箱不计：%s" % str(_metrics))
	_check(int(_metrics.get("value", -1)) == 25, "任务 metric value 只算背包新得价值 25：%s" % str(_metrics))
	_check(not _vault.item_by_uid(v1).is_empty(), "成功撤离后安全箱内容不动")


func _test_snapshot_untouched() -> void:
	var old := _next_uid()
	_enter_raid([{"uid": old, "def_id": "ration", "x": 0, "y": 0}])
	var v1 := _next_uid()
	GxWriteGuard.begin()
	_vault.add_item({"uid": v1, "def_id": "ap_mag", "x": 0, "y": 0})
	GxWriteGuard.end()
	var snap: Dictionary = _model.capture_raid_snapshot()
	_check(not snap.has("vault"), "副本快照不含安全箱")
	GxWriteGuard.begin()
	_vault.clear()
	_model.restore_raid_snapshot(snap)
	GxWriteGuard.end()
	_check(_vault.item_by_uid(v1).is_empty(), "快照恢复不改安全箱（不随快照重置）")


func _navigation() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await process_frame
	await process_frame
	var main := current_scene
	var grid := main.get_node_or_null("%VaultGrid") as GridGridView
	_check(grid != null, "大厅仓库页有保险箱网格 %VaultGrid")
	if grid == null:
		return
	_check(grid.grid_width == 1 and grid.grid_height == 2, "大厅保险箱初装 1×2")
	_check(grid.cell_size == 40, "大厅保险箱用 40px 格子（3×3 也能放进仓库页）")
	var inst := GameArchitecture.get_instance()
	var ops := inst.get_model(OperationsModel) as OperationsModel
	var vault := inst.get_model(VaultModel) as VaultModel
	GxWriteGuard.begin()
	ops.credits = 5000
	GxWriteGuard.end()
	inst.send_command(OperationsCommand.new("upgrade", "vault"))
	for i: int in range(5):
		await process_frame
	_check(vault.level == 2 and vault.width == 2 and vault.height == 2, "升级保险库后模型 2×2")
	_check(grid.grid_width == 2 and grid.grid_height == 2, "升级保险库后大厅网格随之刷新 2×2")
	_check(grid.get_combined_minimum_size() == Vector2(92, 92), "2×2 保险箱最小尺寸 92×92，实际 %s" % str(grid.get_combined_minimum_size()))
	# 真实拖拽分发：从仓库把装备拖进保险箱
	var stash_grid := main.get_node("%StashGrid") as GridGridView
	var payload: DragPayload = stash_grid.payload_at(Vector2(20, 20))
	_check(payload != null, "仓库里有可拖拽物品")
	if payload != null:
		_check(bool(main.call("_drop", grid, stash_grid, payload, Vector2i(0, 0))), "仓库 → 保险箱拖拽被接受")
		_check(not vault.item_by_uid(payload.uid).is_empty(), "拖入后物品进入 VaultModel")
		_check(grid.payload_at(Vector2(20, 20)) != null, "保险箱网格视图显示已放入的物品")
	# 视图尺寸：2×2 @40px + 12 padding = 92×92
	_check(grid.size == Vector2(92, 92), "2×2 保险箱视图尺寸 92×92，实际 %s" % str(grid.size))
	main.queue_free()
	await process_frame
	await process_frame
