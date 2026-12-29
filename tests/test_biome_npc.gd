extends SceneTree
## 群落与中立者（规则书 v0.8）：数据表、群落绑定与校验、关卡点位、中立者三态机
## （和平 → 被激怒呼援 → 冷静 / 逃跑）、交易命令与存档往返。

var a := GameArchitecture.new()
var failed := 0
var logs: Array[Dictionary] = []
var _room: RaidRoom
var _model: BattleModel
var _bag: BackpackModel
var _loot: LootModel
var _system: BattleSystem
var _uid := 9000


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, message: String) -> void:
	if not value:
		failed += 1
		print("FAIL: ", message)


func _run() -> void:
	a.initialize()
	_model = a.get_model(BattleModel) as BattleModel
	_bag = a.get_model(BackpackModel) as BackpackModel
	_loot = a.get_model(LootModel) as LootModel
	_system = a.get_system(BattleSystem) as BattleSystem
	var log_handler := func(event: BattleLogEvent) -> void:
		logs.append({"text": event.text, "kind": event.kind})
	a.register_event(BattleLogEvent, log_handler)
	_room = _make_room()
	_test_catalogs()
	_test_room_binding()
	_test_shipped_rooms()
	_test_library_roundtrip()
	_test_setup_and_blocking()
	_test_trade()
	_test_attack_provoke_pack()
	_test_calm()
	_test_kill_and_flee()
	a.unregister_event(BattleLogEvent, log_handler)
	_room = null
	a.deinitialize()
	print("BIOME_NPC: all passed" if failed == 0 else "BIOME_NPC: %d failures" % failed)
	quit(0 if failed == 0 else 1)


## 16×10 无内墙测试场：两处区域中心（绑矿区 / 湿地）+ 三个拾荒客点位
## （(5,4) 与 (7,6) 相距 4 格同在 pack_radius 5 内；(13,8) 与 (5,4) 相距 12 格在半径外）。
func _make_room() -> RaidRoom:
	var rows: Array[String] = ["################"]
	for y: int in range(1, 9):
		var line := "#"
		for x: int in range(1, 15):
			line += "bop"[(x + y) % 3]
		line += "#"
		rows.append(line)
	rows.append("################")
	var room := RaidRoom.new()
	room.title = "群落测试场"
	room.brief = "测试用营地"
	room.terrain = "\n".join(rows)
	room.spawn = Vector2i(1, 8)
	room.exit_cell = Vector2i(14, 1)
	room.cache_cell = RaidRoom.OFF
	room.melee = RaidRoom.OFF
	room.crossbow = RaidRoom.OFF
	room.turn_limit = 80
	room.exit_turns = 3
	room.regions = {Vector2i(2, 2): "甲区", Vector2i(13, 7): "乙区"}
	room.region_biomes = {Vector2i(2, 2): "mine", Vector2i(13, 7): "wetland"}
	room.points = {
		Vector2i(5, 4): "scavenger",
		Vector2i(7, 6): "scavenger",
		Vector2i(13, 8): "scavenger",
	}
	return room


func _item(def_id: String, x: int = 0, y: int = 0) -> Dictionary:
	_uid += 1
	return {"uid": _uid, "def_id": def_id, "x": x, "y": y, "rotated": false}


## 重装背包（可带初始物品）→ 重新布阵关卡（进 raid 模式，带中立者）。
func _fresh(items: Array = []) -> void:
	GxWriteGuard.begin()
	_bag.clear()
	for raw: Variant in items:
		if raw is Dictionary:
			_bag.add_item(raw)
	GxWriteGuard.end()
	a.send_command(SetupBattleCommand.new("biome_test", _room))
	logs.clear()


func _place_player(pos: Vector2i, facing: Vector2i = Vector2i(1, 0)) -> void:
	GxWriteGuard.begin()
	_model.set_player_pos(pos)
	_model.set_facing(facing)
	GxWriteGuard.end()


func _arm(color: String, energy: int = 5) -> void:
	GxWriteGuard.begin()
	_model.set_energy(energy)
	_model.set_equipped(color)
	GxWriteGuard.end()


func _neutral_at(pos: Vector2i) -> Dictionary:
	for neutral: Dictionary in _model.get_neutrals():
		if neutral.get("pos", Vector2i.ZERO) == pos:
			return neutral
	return {}


func _has_log(kind: String, needle: String = "") -> bool:
	for entry: Dictionary in logs:
		if String(entry.get("kind", "")) == kind and (needle == "" or String(entry.get("text", "")).contains(needle)):
			return true
	return false


func _resolve_enemy_phase() -> void:
	var guard: int = 0
	while _model.phase == "enemy" and guard < 16:
		guard += 1
		var pending: Dictionary = _model.next_pending_enemy()
		if pending.is_empty():
			break
		a.send_command(ResolveEnemyActionCommand.new(int(pending.get("id", -1)), Vector2i.ZERO))


func _test_catalogs() -> void:
	for bid: String in ["mine", "furnace", "wetland", "outpost"]:
		_check(BiomeCatalog.has_biome(bid), "群落已定义：" + bid)
	_check(not BiomeCatalog.has_biome("swamp"), "未定义群落 id 判否")
	_check(BiomeCatalog.name_of("mine") == "矿区" and BiomeCatalog.name_of("furnace") == "熔炉", "群落中文名")
	_check(String(BiomeCatalog.biome("wetland").get("hint", "")) != "", "群落给玩家一句话提示")
	var sdef: Dictionary = NeutralCatalog.neutral("scavenger")
	_check(NeutralCatalog.is_neutral("scavenger") and not NeutralCatalog.is_neutral("melee"), "中立者表")
	_check(int(sdef.get("hp", 0)) == 90 and int(sdef.get("damage", 0)) == 18, "拾荒客数值")
	var trade: Dictionary = sdef.get("trade", {})
	_check(String(trade.get("tag", "")) == "消耗品" and String(trade.get("gives", "")) == "green" and int(trade.get("stock", 0)) == 2, "拾荒客交易规则")
	_check(int(sdef.get("pack_radius", 0)) == 5 and int(sdef.get("provoked_turns", 0)) == 6 and is_equal_approx(float(sdef.get("flee_hp_ratio", 0.0)), 0.3), "拾荒客群体仇恨 / 冷静 / 逃跑参数")
	_check(String(BattleCatalog.unit_def("scavenger").get("name", "")) == "拾荒客", "unit_def 回落中立者表")
	_check(String(BattleCatalog.unit_def("melee").get("name", "")) == "近战兵", "unit_def 不影响普通敌人")
	_check(BattleCatalog.unit_def("nope").is_empty(), "未知单位返回空定义")


func _test_room_binding() -> void:
	_check(_room.problem().is_empty(), "测试房间通过校验")
	_check(_room.biome_at(Vector2i(2, 2)) == "mine" and _room.biome_at(Vector2i(13, 7)) == "wetland", "biome_at 取最近的绑定区域中心")
	_check(_room.biome_at(Vector2i(8, 8)) == "wetland", "两群落之间按距离归属")
	var neutrals: Array = _room.definition().get("neutrals", [])
	_check(neutrals.size() == 3, "definition 输出 3 个中立者点位")
	var bad := _room.duplicate(true) as RaidRoom
	bad.region_biomes = {Vector2i(2, 2): "swamp"}
	_check(not bad.problem().is_empty(), "非法群落 id 被校验拦下")
	bad = _room.duplicate(true) as RaidRoom
	bad.region_biomes = {Vector2i(3, 3): "mine"}
	_check(not bad.problem().is_empty(), "群落必须绑定已有区域中心")
	bad = _room.duplicate(true) as RaidRoom
	bad.region_biomes = {}
	_check(bad.problem().is_empty() and bad.biome_at(Vector2i(2, 2)) == "", "未绑定群落时 biome_at 为空")
	bad = _room.duplicate(true) as RaidRoom
	bad.points = _room.points.duplicate()
	bad.points[Vector2i(0, 0)] = "scavenger"
	_check(not bad.problem().is_empty(), "中立者点位不能压墙")
	bad = _room.duplicate(true) as RaidRoom
	bad.points = _room.points.duplicate()
	bad.points[Vector2i(5, 4)] = "mystery_npc"
	_check(not bad.problem().is_empty(), "未知点位类型被拒绝")


func _test_shipped_rooms() -> void:
	var relay := load("res://core/data/relay.tres") as RaidRoom
	_check(relay != null and relay.problem().is_empty(), "北岭中继站通过校验")
	if relay != null:
		_check(relay.region_biomes.is_empty() and relay.biome_at(Vector2i(1, 1)) == "", "北岭教学图不设群落")
		_check((relay.definition().get("neutrals", []) as Array).is_empty(), "北岭教学图不摆中立者")
	var basin := load("res://core/data/basin.tres") as RaidRoom
	_check(basin != null and basin.problem().is_empty(), "沉雾矿谷通过校验")
	if basin != null:
		_check(basin.biome_at(Vector2i(5, 21)) == "mine", "沉雾矿谷·旧井口=矿区")
		_check(basin.biome_at(Vector2i(21, 20)) == "furnace", "沉雾矿谷·地下熔炉=熔炉")
		_check(basin.biome_at(Vector2i(36, 21)) == "wetland", "沉雾矿谷·冷却池=湿地")
		_check(basin.biome_at(Vector2i(21, 6)) == "outpost", "沉雾矿谷·高架轨道=据点")
		var basin_neutrals: Array = basin.definition().get("neutrals", [])
		_check(basin_neutrals.size() == 2, "沉雾矿谷摆 2 个中立者")
		for entry: Dictionary in basin_neutrals:
			_check(String(entry.get("type", "")) == "scavenger", "沉雾矿谷中立者类型为拾荒客")
	var tidal := load("res://core/data/tidal.tres") as RaidRoom
	_check(tidal != null and tidal.problem().is_empty(), "潮汐船坞通过校验")
	if tidal != null:
		_check(tidal.biome_at(Vector2i(6, 28)) == "wetland", "潮汐船坞·沉船滩=湿地")
		_check(tidal.biome_at(Vector2i(24, 18)) == "furnace", "潮汐船坞·中央船坞=熔炉")
		_check(tidal.biome_at(Vector2i(22, 5)) == "mine", "潮汐船坞·起重桥=矿区")
		_check(tidal.biome_at(Vector2i(8, 6)) == "outpost", "潮汐船坞·观潮台=据点")
		var tidal_neutrals: Array = tidal.definition().get("neutrals", [])
		_check(tidal_neutrals.size() == 2, "潮汐船坞摆 2 个中立者")
		for entry: Dictionary in tidal_neutrals:
			_check(String(entry.get("type", "")) == "scavenger", "潮汐船坞中立者类型为拾荒客")


func _test_library_roundtrip() -> void:
	var folder := "res://.godot/biome-test-%d/" % Time.get_ticks_usec()
	_check(DirAccess.make_dir_recursive_absolute(folder) == OK, "临时目录")
	_check(RoomLibrary.store(_room, folder) == OK, "写入含群落的关卡")
	var file := folder + _room.title.sha256_text() + ".cfg"
	var read := RoomLibrary.read(file)
	_check(read != null and read.region_biomes == _room.region_biomes and read.points == _room.points, "读回群落绑定与点位")
	var legacy := _room.duplicate(true) as RaidRoom
	legacy.title = "群落测试场旧档"
	legacy.region_biomes = {}
	_check(RoomLibrary.store(legacy, folder) == OK, "写入无群落的旧格式关卡")
	var legacy_file := folder + legacy.title.sha256_text() + ".cfg"
	var read_legacy := RoomLibrary.read(legacy_file)
	_check(read_legacy != null and read_legacy.region_biomes.is_empty() and read_legacy.points == legacy.points, "旧存档缺省 region_biomes 仍可读")
	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(legacy_file)
	DirAccess.remove_absolute(folder)


func _test_setup_and_blocking() -> void:
	_fresh()
	_check(_model.neutral_count() == 3, "Setup 载入 3 个和平中立者")
	_check(_model.enemy_count() == 0, "开局没有敌对单位")
	var first: Dictionary = _neutral_at(Vector2i(5, 4))
	_check(not first.is_empty(), "中立者落点来自关卡点位")
	_check(int(first.get("hp", 0)) == 90 and int(first.get("max_hp", 0)) == 90 and int(first.get("stock", 0)) == 2 and int(first.get("traded", 0)) == 0, "中立者初始血量与货量")
	_check(not _model.neutral_by_id(int(first.get("id", -1))).is_empty(), "按 id 取中立者")
	_check(_model.neutral_near(Vector2i(4, 4), 1).get("pos", Vector2i.ZERO) == Vector2i(5, 4), "查到相邻中立者")
	_check(_model.neutral_near(Vector2i(1, 8), 1).is_empty(), "远处查不到相邻中立者")
	_check(not _system.is_free_cell(_model, Vector2i(5, 4)), "和平中立者挡路")
	_check(not _system.is_free_for_enemy(_model, Vector2i(5, 4), -1), "敌人不能踏进中立者格")
	_place_player(Vector2i(4, 4), Vector2i(-1, 0))
	a.send_command(MovePlayerCommand.new(Vector2i(1, 0)))
	_check(_model.player_pos == Vector2i(4, 4) and _model.turn == 0, "走向中立者无效且不耗回合")
	_check(_model.facing == Vector2i(1, 0), "朝中立者按方向键只转向（面向它）不耗回合")


func _test_trade() -> void:
	var t1 := _item("tape", 0, 0)
	var t2 := _item("tape", 1, 0)
	var t3 := _item("tape", 2, 0)
	_fresh([t1, t2, t3])
	var nid: int = int(_neutral_at(Vector2i(5, 4)).get("id", -1))
	_check(_model.get_loadout().size() == 3, "三件消耗品进补给栏")
	# 1) 不邻接：拒绝
	_place_player(Vector2i(1, 8))
	a.send_command(TradeNeutralCommand.new(nid))
	_check(_model.turn == 0 and not _bag.item_by_uid(int(t1.uid)).is_empty() and int(_neutral_at(Vector2i(5, 4)).get("traded", 0)) == 0, "不邻接不能交易")
	# 2) 相邻交易：花 1 回合 + 交出 1 件消耗品 + 换回 1 件绿品 + 补给栏同步移除
	_place_player(Vector2i(4, 4))
	a.send_command(TradeNeutralCommand.new(nid))
	_check(_model.turn == 1, "交易花 1 回合")
	_check(_bag.item_by_uid(int(t1.uid)).is_empty(), "交出一件消耗品")
	_check(_bag.item_count() == 3, "换回一件物品（件数不变）")
	var initial_uids := {int(t1.uid): true, int(t2.uid): true, int(t3.uid): true}
	var obtained: Array[String] = []
	for item: Dictionary in _bag.get_items():
		if not initial_uids.has(int(item.get("uid", 0))):
			obtained.append(String(item.get("def_id", "")))
	_check(obtained.size() == 1 and String(LootCatalog.item_def(obtained[0]).get("tier", "")) == "green", "换到的是 1 件绿档物品")
	_check(_model.get_loadout().size() == 2, "交出的那件从补给栏移除")
	_check(int(_neutral_at(Vector2i(5, 4)).get("traded", 0)) == 1, "交易次数 +1")
	_check(_model.neutral_count() == 3 and _model.enemy_count() == 0, "交易不激怒中立者")
	_check(_has_log("trade", "换得"), "发出交易日志")
	# 3) 第二次交易；第三次因货换完被拒绝
	a.send_command(TradeNeutralCommand.new(nid))
	_check(_model.turn == 2 and int(_neutral_at(Vector2i(5, 4)).get("traded", 0)) == 2, "第二件货换出")
	_check(_model.get_loadout().size() == 1 and int(_model.get_loadout()[0].get("uid", -1)) == int(t3.uid), "第二件交出的也从补给栏移除")
	logs.clear()
	a.send_command(TradeNeutralCommand.new(nid))
	_check(_model.turn == 2 and not _bag.item_by_uid(int(t3.uid)).is_empty(), "货换完后交易被拒绝")
	_check(_has_log("info", "换完"), "货换完给出说明")
	# 4) 没带消耗品：拒绝
	_fresh([_item("gear", 0, 0)])
	_place_player(Vector2i(4, 4))
	nid = int(_neutral_at(Vector2i(5, 4)).get("id", -1))
	a.send_command(TradeNeutralCommand.new(nid))
	_check(_model.turn == 0 and _bag.item_count() == 1 and int(_neutral_at(Vector2i(5, 4)).get("traded", 0)) == 0, "没有消耗品不能交易")
	_check(_has_log("info", "只收"), "缺货给出说明")


func _test_attack_provoke_pack() -> void:
	_fresh()
	_place_player(Vector2i(4, 4))
	_arm("orange", 5)
	var a_nid: int = int(_neutral_at(Vector2i(5, 4)).get("id", -1))
	var b_nid: int = int(_neutral_at(Vector2i(7, 6)).get("id", -1))
	var c_nid: int = int(_neutral_at(Vector2i(13, 8)).get("id", -1))
	var events: Array[AttackResolvedEvent] = []
	var handler := func(event: AttackResolvedEvent) -> void:
		events.append(event)
	a.register_event(AttackResolvedEvent, handler)
	a.send_command(AttackCommand.new())
	a.unregister_event(AttackResolvedEvent, handler)
	_check(_model.phase == "enemy", "攻击中立者后进入敌方阶段")
	var a_enemy: Dictionary = _model.enemy_by_origin(a_nid)
	_check(not a_enemy.is_empty() and a_enemy.get("pos", Vector2i.ZERO) == Vector2i(5, 4), "被打的中立者迁入敌人表")
	_check(bool(a_enemy.get("neutral", false)) and bool(a_enemy.get("alerted", false)), "迁入敌人后带 neutral / alerted 标记")
	_check(int(a_enemy.get("hp", 0)) == 45 and int(a_enemy.get("max_hp", 0)) == 90, "保留受伤血量与血量上限")
	_check(int(a_enemy.get("provoked_left", 0)) == 6, "被激怒后至少持续 6 个敌方阶段")
	_check(not _model.enemy_by_origin(b_nid).is_empty(), "pack_radius 内的同类一起转敌对")
	_check(_model.neutral_by_id(a_nid).is_empty() and _model.neutral_by_id(b_nid).is_empty(), "转敌对的中立者离开和平列表")
	_check(not _model.neutral_by_id(c_nid).is_empty() and _model.neutral_count() == 1, "pack_radius 外的同类保持和平")
	_check(_model.enemy_count() == 2, "敌人表里两个被激怒的中立者")
	var target: Dictionary = {}
	if not events.is_empty() and not events[0].targets.is_empty():
		target = events[0].targets[0]
	_check(not target.is_empty() and bool(target.get("neutral", false)) and not bool(target.get("killed", true)), "攻击事件把命中标记为中立者")
	_check(int(target.get("enemy_id", -1)) == int(a_enemy.get("id", -2)), "事件目标 id 指向转成的敌人（击退反馈用）")
	_check(_has_log("hit", "被激怒了") and _has_log("provoke", "同类围了上来"), "激怒与呼援日志")
	var hp_before: int = _model.player_hp
	_resolve_enemy_phase()
	_check(_model.phase == "player", "敌方阶段结算完回到玩家回合")
	_check(_model.player_hp == hp_before - 18, "被激怒的拾荒客照常出手（18 伤害）")


func _test_calm() -> void:
	# 1) 冷静计时归零 + 拉开距离（> pack_radius）→ 迁回和平，保留血量 / 余货
	_fresh()
	_place_player(Vector2i(4, 4))
	_arm("orange", 5)
	var a_nid: int = int(_neutral_at(Vector2i(5, 4)).get("id", -1))
	var b_nid: int = int(_neutral_at(Vector2i(7, 6)).get("id", -1))
	a.send_command(AttackCommand.new())
	_resolve_enemy_phase()
	_check(_model.phase == "player" and _model.enemy_count() == 2, "激怒阶段结算完成")
	logs.clear()
	GxWriteGuard.begin()
	_model.set_enemy_field(int(_model.enemy_by_origin(a_nid).get("id", -1)), "provoked_left", 1)
	_model.set_enemy_field(int(_model.enemy_by_origin(b_nid).get("id", -1)), "provoked_left", 1)
	_model.set_player_pos(Vector2i(13, 1))
	GxWriteGuard.end()
	a.send_command(AdvanceRaidCommand.new())
	_check(_model.phase == "enemy", "下一拍进入敌方阶段")
	_resolve_enemy_phase()
	_check(_model.enemy_count() == 0 and _model.neutral_count() == 3, "冷静后迁回和平列表")
	_check(_has_log("calm", "冷静下来了"), "发出冷静日志")
	var calmed: Dictionary = _neutral_at(Vector2i(5, 4))
	_check(not calmed.is_empty() and int(calmed.get("hp", 0)) == 45 and int(calmed.get("max_hp", 0)) == 90, "冷静保留剩余血量与上限")
	_check(int(calmed.get("stock", 0)) == 2 and int(calmed.get("traded", 0)) == 0, "冷静保留余货与交易次数")
	# 2) 仍在 pack_radius 内 → 不冷静（不能靠贴脸等它消气）
	_fresh()
	_place_player(Vector2i(4, 4))
	_arm("orange", 5)
	a_nid = int(_neutral_at(Vector2i(5, 4)).get("id", -1))
	b_nid = int(_neutral_at(Vector2i(7, 6)).get("id", -1))
	a.send_command(AttackCommand.new())
	_resolve_enemy_phase()
	GxWriteGuard.begin()
	var a_eid: int = int(_model.enemy_by_origin(a_nid).get("id", -1))
	var b_eid: int = int(_model.enemy_by_origin(b_nid).get("id", -1))
	_model.set_player_pos(Vector2i(4, 4))
	_model.set_enemy_pos(a_eid, Vector2i(5, 4))
	_model.set_enemy_pos(b_eid, Vector2i(7, 6))
	_model.set_enemy_field(a_eid, "provoked_left", 0)
	_model.set_enemy_field(b_eid, "provoked_left", 0)
	GxWriteGuard.end()
	a.send_command(AdvanceRaidCommand.new())
	_resolve_enemy_phase()
	_check(_model.enemy_count() == 2 and _model.neutral_count() == 1, "距离不超过 pack_radius 不冷静")
	_check(not _model.enemy_by_origin(a_nid).is_empty(), "被激怒的拾荒客仍在敌人表")


func _test_kill_and_flee() -> void:
	# 1) 击杀中立者：原地留死亡宝箱（可搜索容器），5 格内同类一起转敌对
	_fresh()
	_place_player(Vector2i(4, 4))
	_arm("orange", 5)
	var a_nid: int = int(_neutral_at(Vector2i(5, 4)).get("id", -1))
	var b_nid: int = int(_neutral_at(Vector2i(7, 6)).get("id", -1))
	GxWriteGuard.begin()
	_model.damage_neutral(a_nid, 50)
	GxWriteGuard.end()
	a.send_command(AttackCommand.new())
	_check(_model.neutral_by_id(a_nid).is_empty(), "被击杀的中立者离开和平列表")
	_check(_model.has_chest_at(Vector2i(5, 4)), "击杀中立者原地留下死亡宝箱")
	var chest: Dictionary = _model.chest_near(Vector2i(5, 4), 0)
	_check(not chest.is_empty() and not _loot.get_container(int(chest.get("container_id", -1))).is_empty(), "死亡宝箱注册为可搜索容器")
	_check(not _model.enemy_by_origin(b_nid).is_empty(), "击杀也会激怒 pack_radius 内的同类")
	_check(_has_log("kill", "击杀 拾荒客") and _has_log("provoke", "同类被激怒"), "击杀与群体仇恨日志")
	# 2) 逃跑：血量压到 flee_hp_ratio 以下，挨打即逃走，不留宝箱（记录在攻击事件 fled 上）
	_fresh()
	_place_player(Vector2i(4, 4))
	_arm("orange", 5)
	a_nid = int(_neutral_at(Vector2i(5, 4)).get("id", -1))
	b_nid = int(_neutral_at(Vector2i(7, 6)).get("id", -1))
	a.send_command(AttackCommand.new())
	_resolve_enemy_phase()
	var a_eid: int = int(_model.enemy_by_origin(a_nid).get("id", -1))
	_check(a_eid >= 0 and _model.phase == "player", "激怒后回到玩家回合")
	_place_player(Vector2i(4, 4))
	_arm("purple", 5)
	GxWriteGuard.begin()
	_model.set_enemy_field(a_eid, "hp", 30)
	GxWriteGuard.end()
	var events: Array[AttackResolvedEvent] = []
	var handler := func(event: AttackResolvedEvent) -> void:
		events.append(event)
	a.register_event(AttackResolvedEvent, handler)
	a.send_command(AttackCommand.new())
	a.unregister_event(AttackResolvedEvent, handler)
	_check(_model.enemy_by_origin(a_nid).is_empty(), "血量压到 30% 以下挨打即逃走")
	_check(not _model.has_chest_at(Vector2i(5, 4)), "逃走的拾荒客不留死亡宝箱")
	_check(not _model.enemy_by_origin(b_nid).is_empty(), "同类仍处敌对状态")
	var target: Dictionary = {}
	if not events.is_empty() and not events[0].targets.is_empty():
		target = events[0].targets[0]
	_check(bool(target.get("fled", false)) and not bool(target.get("killed", true)) and int(target.get("damage", 0)) == 20, "攻击事件标记 fled 且不显示击杀")
	_check(_has_log("info", "逃走了"), "逃走日志")
	# 3) 逃跑只针对中立者：普通敌人不会触发
	GxWriteGuard.begin()
	var melee_id: int = _model.add_enemy("melee", Vector2i(12, 8), 30, 2)
	GxWriteGuard.end()
	_check(not _system.check_neutral_flee(_model, melee_id), "普通敌人不会逃跑")
