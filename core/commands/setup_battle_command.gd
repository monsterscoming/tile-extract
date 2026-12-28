class_name SetupBattleCommand
extends GxCommand
## 意图：（重新）加载关卡：铺墙 / 充能格 / 玩家 / 敌人，并算出第一轮敌人意图。重置也用它。

var _level_id: String


func _init(level_id: String = "demo_room") -> void:
	_level_id = level_id


func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var system := get_system(BattleSystem) as BattleSystem
	if model == null or system == null:
		return
	var def: Dictionary = BattleCatalog.level(_level_id)
	if def.is_empty():
		push_warning("SetupBattleCommand: unknown level '%s'" % _level_id)
		return
	var w: int = int(def.get("w", 0))
	var h: int = int(def.get("h", 0))
	model.begin_level(_level_id, w, h)
	var cells_raw: Variant = def.get("cells", null)
	if cells_raw is Array:
		var cells: Array = cells_raw
		for y: int in range(mini(h, cells.size())):
			var row: String = String(cells[y])
			for x: int in range(mini(w, row.length())):
				var pos := Vector2i(x, y)
				match row.substr(x, 1):
					"#":
						model.add_wall(pos)
					"b":
						model.set_charge(pos, "blue")
					"o":
						model.set_charge(pos, "orange")
					"p":
						model.set_charge(pos, "purple")
	var pl_raw: Variant = def.get("player", null)
	if pl_raw is Array:
		var pl: Array = pl_raw
		if pl.size() >= 2:
			model.set_player_pos(Vector2i(int(pl[0]), int(pl[1])))
	model.set_facing(Vector2i(1, 0))
	model.set_player_max_hp(100)
	model.set_player_hp(100)
	model.set_energy(0)
	model.set_equipped("")
	var enemies_raw: Variant = def.get("enemies", null)
	if enemies_raw is Array:
		var enemies: Array = enemies_raw
		for e: Dictionary in enemies:
			var kind: String = String(e.get("type", "melee"))
			var edef: Dictionary = BattleCatalog.enemy(kind)
			if edef.is_empty():
				continue
			model.add_enemy(
				kind,
				Vector2i(int(e.get("x", 0)), int(e.get("y", 0))),
				int(edef.get("hp", 10)),
				int(edef.get("period", 2)),
			)
	system.compute_intents(model)
	send_event(BattleLogEvent.create("进入战斗：%d×%d 房间，%d 个敌人。方向键/WASD 移动，J 攻击。" % [w, h, model.enemy_count()], "info"))
