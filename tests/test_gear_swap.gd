extends SceneTree
## 局内背包与换装（v1.2 P2）：
## 1) 四槽装备（主武器 / 护具 / 核心 / 背包）与背包三档 6×3 / 6×4 / 6×5；
## 2) 大厅 RigCommand 换背包：改 BackpackModel 尺寸并重排；缩容放不下整笔拒绝；
## 3) 局内 GearSwapCommand（面板内一切操作 0 回合，2026-12-29 用户裁定）：主武器共振色 / 护具 HP min 规则 / 核心即时 / 背包重排，成功不耗回合、不进敌方阶段；
## 4) 错槽 / 放不下 / 装不下整笔拒绝：两边不动；
## 5) 装备掉率：只有蓝 / 紫 / 金容器会掉装备，白 / 绿 / 死亡宝箱不掉。

var a := GameArchitecture.new()
var failed := 0
var _model: BattleModel
var _rig: RigModel
var _bag: BackpackModel
var _stash: StashModel
var _ops: OperationsModel
var _inv: InventorySystem
var _uid := 7000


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
	_rig = a.get_model(RigModel) as RigModel
	_bag = a.get_model(BackpackModel) as BackpackModel
	_stash = a.get_model(StashModel) as StashModel
	_ops = a.get_model(OperationsModel) as OperationsModel
	_inv = a.get_system(InventorySystem) as InventorySystem
	_test_catalog()
	_test_gear_drops()
	a.send_command(RigCommand.new())
	_test_lobby_pack_swap()
	_test_field_swap()
	a.deinitialize()
	print("GEAR_SWAP: all passed" if failed == 0 else "GEAR_SWAP: %d failures" % failed)
	quit(0 if failed == 0 else 1)


## 10×8 无障碍测试场；exit (8,1)、spawn (1,6)，时限 40。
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
	room.title = "换装测试场"
	room.brief = "换装测试"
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


func _stash_uid(def_id: String) -> int:
	for item: Dictionary in _stash.get_items():
		if String(item.get("def_id", "")) == def_id:
			return int(item.get("uid", -1))
	return -1


func _test_catalog() -> void:
	_check(FieldKit.SLOTS == ["主武器", "护具", "核心", "背包"], "四槽名称含背包")
	_check(FieldKit.GEAR.size() == 4 and FieldKit.GEAR[3].size() == 3, "第 4 行 3 件背包")
	_check(FieldKit.pack_size(0) == Vector2i(6, 3) and FieldKit.pack_size(1) == Vector2i(6, 4) and FieldKit.pack_size(2) == Vector2i(6, 5), "背包三档 6×3 / 6×4 / 6×5")
	_check(FieldKit.DEFAULT_PACK == 1, "默认背包档位 = 标准外勤包")
	_check(FieldKit.item_id(3, 0) == "kit_pack_light" and FieldKit.item_id(3, 1) == "kit_pack_std" and FieldKit.item_id(3, 2) == "kit_pack_heavy", "背包装备 id")
	_check(FieldKit.lookup("kit_pack_heavy") == Vector2i(3, 2), "lookup 识别背包装备")
	var pack_def: Dictionary = LootCatalog.item_def("kit_pack_heavy")
	_check(String(pack_def.get("tag", "")) == "背包" and String(pack_def.get("tier", "")) == "blue" and int(pack_def.get("w", 0)) == 1 and int(pack_def.get("h", 0)) == 1, "背包装备解析为 1×1 蓝品「背包」")
	_check(FieldKit.valid(Vector3i(0, 1, 0)) and FieldKit.valid(Vector3i(0, 1, 0), 1), "三槽 + 默认背包合法")
	_check(not FieldKit.valid(Vector3i(0, 1, 0), -1) and not FieldKit.valid(Vector3i(0, 1, 0), 3), "背包空槽 / 越界不合法")
	_check(FieldKit.names(Vector3i(0, 1, 0), 1).ends_with("标准外勤包"), "names 含背包名")
	_check(LootCatalog.gear_pool().size() == 12 and LootCatalog.gear_pool().has("kit_pack_std"), "装备掉落池 12 件")


func _test_gear_drops() -> void:
	var loot_system := LootSystem.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var pool: Array[String] = LootCatalog.gear_pool()
	for tier: String in ["white", "green", "corpse"]:
		var leaked := false
		for _i: int in range(120):
			for def_id: String in loot_system.roll_def_ids(tier, rng):
				if def_id.begins_with("kit_"):
					leaked = true
		_check(not leaked, "%s 容器不掉装备" % tier)
	var kit_hits := 0
	for _i: int in range(300):
		for def_id: String in loot_system.roll_def_ids("blue", rng):
			if def_id.begins_with("kit_"):
				kit_hits += 1
				_check(pool.has(def_id), "掉的装备来自 FieldKit 池：%s" % def_id)
	_check(kit_hits > 0, "蓝箱会掉装备")
	var gold_hits := 0
	for _i: int in range(200):
		for def_id: String in loot_system.roll_def_ids("gold", rng):
			if def_id.begins_with("kit_"):
				gold_hits += 1
	_check(gold_hits > 0, "金箱会掉装备")
	_check(float(LootCatalog.container_def("blue").get("gear_chance", 0)) == 8.0 and float(LootCatalog.container_def("purple").get("gear_chance", 0)) == 15.0 and float(LootCatalog.container_def("gold").get("gear_chance", 0)) == 20.0, "装备掉率 8 / 15 / 20")


## 大厅换背包：先扩到 6×5，再试缩到 6×3（放不下则整笔拒绝）。
func _test_lobby_pack_swap() -> void:
	_check(_rig.current_pack() == FieldKit.DEFAULT_PACK and _bag.width == 6 and _bag.height == 4, "初始装备标准外勤包 6×4")
	var heavy_uid := _stash_uid("kit_pack_heavy")
	var light_uid := _stash_uid("kit_pack_light")
	_check(heavy_uid > 0 and light_uid > 0, "配发入仓的背包（轻装 / 加重）")
	var std_uid := int(_rig.sockets[RigModel.PACK_PORT].get_items()[0]["uid"])
	a.send_command(RigCommand.new("stash", "pack", heavy_uid))
	_check(_rig.current_pack() == 2 and _bag.width == 6 and _bag.height == 5, "大厅换加重背架 → 6×5")
	_check(not _stash.item_by_uid(std_uid).is_empty(), "换下的标准外勤包回到仓库")
	# 放不下 6×3 时拒绝：背包放两顶王冠（24 格）+ 1 个螺栓，缩到 18 格放不下
	GxWriteGuard.begin()
	_bag.clear()
	_bag.add_item({"uid": _next_uid(), "def_id": "kings_crown", "x": 0, "y": 0})
	_bag.add_item({"uid": _next_uid(), "def_id": "kings_crown", "x": 3, "y": 0})
	_bag.add_item({"uid": _next_uid(), "def_id": "bolt", "x": 0, "y": 4})
	GxWriteGuard.end()
	a.send_command(RigCommand.new("stash", "pack", light_uid))
	_check(_rig.current_pack() == 2 and _bag.height == 5 and not _stash.item_by_uid(light_uid).is_empty(), "缩容放不下整笔拒绝（不扣回合、两边不动）")
	_check(_bag.item_count() == 3, "拒绝后背包物品不变")
	# 清空后换轻装背囊 → 6×3（新背囊来自仓库，换下的加重背架回到新背囊腾出的仓库格）
	GxWriteGuard.begin()
	_bag.clear()
	_bag.add_item({"uid": _next_uid(), "def_id": "bolt", "x": 0, "y": 0})
	GxWriteGuard.end()
	a.send_command(RigCommand.new("stash", "pack", light_uid))
	_check(_rig.current_pack() == 0 and _bag.width == 6 and _bag.height == 3, "大厅换轻装背囊 → 6×3")
	_check(_bag.item_count() == 1 and _has_def("bolt") and not _stash.item_by_uid(heavy_uid).is_empty(), "仓库来源：换下的加重背架回到仓库，背包只剩原物资")
	# 背包来源（src=backpack）：把加重背架从背包拖进背包槽 → 6×5，换下的轻装背囊重排进背包
	var heavy2 := _next_uid()
	GxWriteGuard.begin()
	_bag.add_item({"uid": heavy2, "def_id": "kit_pack_heavy", "x": 1, "y": 0})
	GxWriteGuard.end()
	a.send_command(RigCommand.new("backpack", "pack", heavy2))
	_check(_rig.current_pack() == 2 and _bag.width == 6 and _bag.height == 5 and _rig.sockets[RigModel.PACK_PORT].item_by_uid(heavy2).is_empty() == false, "大厅从背包换加重背架 → 6×5（装备进槽、旧背囊进背包）")
	_check(_bag.item_count() == 2 and _has_def("bolt") and _has_def("kit_pack_light"), "背包来源：换下的轻装背囊重排进背包，物品不丢")
	# 换回标准外勤包（从仓库取回）→ 6×4，清理现场
	a.send_command(RigCommand.new("stash", "pack", std_uid))
	_check(_rig.current_pack() == 1 and _bag.width == 6 and _bag.height == 4, "换回标准外勤包 → 6×4")
	_check(not _stash.item_by_uid(heavy2).is_empty() and _bag.item_count() == 2, "换下的加重背架回到仓库")
	GxWriteGuard.begin()
	_bag.clear()
	GxWriteGuard.end()


func _enter_raid(items: Array) -> void:
	GxWriteGuard.begin()
	_bag.clear()
	for raw: Variant in items:
		if raw is Dictionary:
			_bag.add_item(raw)
	GxWriteGuard.end()
	a.send_command(PrepareRaidCommand.new(_make_room(), _rig.current()))
	a.send_command(SetupBattleCommand.new("gear_test", _model.selected_room))
	GxWriteGuard.begin()
	_model.add_enemy("melee", Vector2i(8, 6), 50, 99)
	GxWriteGuard.end()


func _has_def(def_id: String) -> bool:
	for item: Dictionary in _bag.get_items():
		if String(item.get("def_id", "")) == def_id:
			return true
	return false


func _test_field_swap() -> void:
	# 先在大厅把护具换成复合重甲（默认配发是蓄能背心 kit.y=1）→ rig.current() = (0,0,0)
	var plate_lobby := _stash_uid("kit_plate")
	_check(plate_lobby > 0, "仓库里有复合重甲")
	a.send_command(RigCommand.new("stash", "armor", plate_lobby))
	_check(_rig.current() == Vector3i(0, 0, 0), "大厅换重甲 → kit (0,0,0)")
	# 初始 kit (0,0,0)：阔剑 / 复合重甲(130 HP, 4 能量) / 共振；背包里备好可换的四件
	var weapon_uid := _next_uid()
	var armor_uid := _next_uid()
	var core_uid := _next_uid()
	var pack_uid := _next_uid()
	_enter_raid([
		{"uid": weapon_uid, "def_id": "kit_orange", "x": 0, "y": 0},
		{"uid": armor_uid, "def_id": "kit_coil", "x": 1, "y": 0},
		{"uid": core_uid, "def_id": "kit_flow", "x": 2, "y": 0},
		{"uid": pack_uid, "def_id": "kit_pack_heavy", "x": 3, "y": 0},
	])
	_check(_model.in_raid() and _model.kit == Vector3i(0, 0, 0) and _model.player_max_hp == 130 and _model.equipped_color == "blue", "进入测试场：阔剑 / 重甲 / 共振")
	_check(_model.weapon_damage() == int(BattleCatalog.weapon("blue")["damage"]) + 10, "初始共振生效")
	var turn := _model.turn

	# 1) 错槽拒绝：主武器装备拖进护具槽 → 不扣回合、不动装备
	var wrong := GearSwapCommand.new("backpack", "armor", weapon_uid)
	a.send_command(wrong)
	_check(not wrong.applied and wrong.reason != "" and _model.turn == turn and _model.kit == Vector3i(0, 0, 0), "错槽拒绝且不扣回合")
	_check(not _bag.item_by_uid(weapon_uid).is_empty(), "拒绝后装备仍在背包")

	# 2) 换主武器：kit.x 改共振色，当前武器色不变（共振失效 → 伤害 -10）；0 回合
	var dmg_before := _model.weapon_damage()
	var swap := GearSwapCommand.new("backpack", "weapon", weapon_uid)
	a.send_command(swap)
	_check(swap.applied and _model.kit.x == 1 and _model.turn == turn and _model.phase == "player", "换主武器成功且 0 回合（不进敌方阶段）")
	_check(_model.equipped_color == "blue", "换主武器不改当前武器色")
	_check(_model.weapon_damage() == dmg_before - 10, "共振色改吃橙 → 当前蓝武不再 +10")
	_check(_bag.item_by_uid(weapon_uid).is_empty() and _bag.item_by_uid(int(_rig.sockets[0].get_items()[0]["uid"])) == _bag.item_by_uid(weapon_uid) and _rig.current().x == 1, "旧主武器回到背包")
	_check(_bag.item_count() == 4, "换装不改变背包物品总数")

	# 3) 换护具：max = 新护具 HP + 工坊加成；hp = min(hp, max) 不回血
	turn = _model.turn
	GxWriteGuard.begin()
	_model.set_player_hp(120)
	GxWriteGuard.end()
	var armor_swap := GearSwapCommand.new("backpack", "armor", armor_uid)
	a.send_command(armor_swap)
	_check(armor_swap.applied and _model.kit.y == 1 and _model.turn == turn and _model.phase == "player", "换护具成功且 0 回合")
	_check(_model.player_max_hp == 100 + _ops.hp_bonus() and _model.player_hp == 100, "换轻甲：上限 100，当前 120 → 100（不回血）")
	# 换回重甲：上限 130，当前仍 100（不回血）
	var plate_uid := _next_uid()
	GxWriteGuard.begin()
	_bag.add_item({"uid": plate_uid, "def_id": "kit_plate", "x": 4, "y": 2})
	GxWriteGuard.end()
	turn = _model.turn
	var back_swap := GearSwapCommand.new("backpack", "armor", plate_uid)
	a.send_command(back_swap)
	_check(back_swap.applied and _model.player_max_hp == 130 + _ops.hp_bonus() and _model.player_hp == 100 and _model.turn == turn, "换回重甲：上限 130，当前 100 不回血，0 回合")

	# 4) 换核心：立即生效（kit.z）
	turn = _model.turn
	var core_swap := GearSwapCommand.new("backpack", "core", core_uid)
	a.send_command(core_swap)
	_check(core_swap.applied and _model.kit.z == 1 and _model.turn == turn, "换核心成功且 0 回合")
	_check(_model.weapon_damage() == int(BattleCatalog.weapon("blue")["damage"]), "换回流后不再有共振 +10")
	_check(_has_def("kit_resonance") and _rig.current().z == 1, "换下的共振回到背包、核心槽为回流")

	# 5) 换背包扩容：从 6×4 → 6×5，物品全部保留并重排
	turn = _model.turn
	var count_before := _bag.item_count()
	var pack_swap := GearSwapCommand.new("backpack", "pack", pack_uid)
	a.send_command(pack_swap)
	_check(pack_swap.applied and _model.turn == turn and _model.phase == "player", "换加重背架成功且 0 回合")
	_check(_bag.width == 6 and _bag.height == 5 and _rig.current_pack() == 2, "背包 6×5、背包槽为加重背架")
	_check(_bag.item_count() == count_before and _bag.get_items().size() > 0, "换背包不丢物品")
	var all_placed := true
	for item: Dictionary in _bag.get_items():
		if not _inv.fits(_bag, String(item["def_id"]), int(item["x"]), int(item["y"]), int(item["uid"]), bool(item.get("rotated", false))):
			all_placed = false
	_check(all_placed, "重排后物品均在 6×5 内且互不重叠")

	# 6) 缩容放不下 → 整笔拒绝：6×5 里放两顶王冠（24 格）+ 轻装背囊（换下的标准外包 1 格共 25 格 > 6×3 的 18 格）
	_enter_raid([
		{"uid": _next_uid(), "def_id": "kings_crown", "x": 0, "y": 0},
		{"uid": _next_uid(), "def_id": "kings_crown", "x": 3, "y": 0},
		{"uid": _next_uid(), "def_id": "kit_pack_light", "x": 0, "y": 4},
	])
	# _enter_raid 只清背包物品、不改尺寸：上一段已换过加重背架，这里仍是 6×5（5 行）
	var light_uid := -1
	for item: Dictionary in _bag.get_items():
		if String(item["def_id"]) == "kit_pack_light":
			light_uid = int(item["uid"])
	_check(_bag.width == 6 and _bag.height == 5 and light_uid > 0, "换装场景：6×5 放 32 格物资 + 轻装背囊")
	turn = _model.turn
	var kit_before := _model.kit
	var shrink := GearSwapCommand.new("backpack", "pack", light_uid)
	a.send_command(shrink)
	_check(not shrink.applied and shrink.reason != "" and _model.turn == turn and _model.kit == kit_before, "缩容放不下：拒绝且不扣回合")
	_check(_bag.width == 6 and _bag.height == 5 and _rig.current_pack() == 2 and not _bag.item_by_uid(light_uid).is_empty(), "拒绝后背包规格与物品都不变")

	# 7) win 阶段换装不耗回合
	GxWriteGuard.begin()
	_model.set_phase("win")
	GxWriteGuard.end()
	turn = _model.turn
	var core_uid2 := -1
	GxWriteGuard.begin()
	var revert_uid := _next_uid()
	_bag.add_item({"uid": revert_uid, "def_id": "kit_resonance", "x": 5, "y": 4})
	GxWriteGuard.end()
	core_uid2 = revert_uid
	var win_swap := GearSwapCommand.new("backpack", "core", core_uid2)
	a.send_command(win_swap)
	_check(win_swap.applied and _model.kit.z == 0 and _model.turn == turn, "win 阶段换装 0 回合")
	GxWriteGuard.begin()
	_model.set_phase("player")
	GxWriteGuard.end()

	# 8) 卸下槽位（局内不允许）：槽位 → 背包 拒绝
	var unequip := GearSwapCommand.new("weapon", "backpack", int(_rig.sockets[0].get_items()[0]["uid"]))
	a.send_command(unequip)
	_check(not unequip.applied and _model.turn == turn + 0, "局内不允许把槽位装备卸回背包")
	# 9) 背包里不存在的 uid：空操作
	var missing := GearSwapCommand.new("backpack", "core", 999999)
	a.send_command(missing)
	_check(not missing.applied, "不存在的装备：空操作")
