class_name MovePlayerCommand
extends GxCommand
## 意图：玩家朝 dir 走 1 格（算 1 回合）。
## 墙/敌人/越界 → 无效且不消耗回合。踩到充能格且所在同色连通组 ≥3：
## 装备该色武器、能量 +格数（上限 10）、这组原地随机重刷并保底有解。

var _dir: Vector2i


func _init(dir: Vector2i) -> void:
	_dir = dir


func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var system := get_system(BattleSystem) as BattleSystem
	if model == null or system == null:
		return
	if model.phase != "player" or not system.is_dir4(_dir):
		return
	var target: Vector2i = model.player_pos + _dir
	if not system.is_free_cell(model, target):
		return
	model.set_player_pos(target)
	model.set_facing(_dir)
	var color: String = model.tile_color(target)
	if color != "":
		var group: Array[Vector2i] = system.connected_group(model, target)
		if group.size() >= 3:
			var gained: int = group.size()
			model.set_energy(model.energy + gained)
			model.set_equipped(color)
			system.consume_and_refill(model, group, color)
			var weapon: Dictionary = BattleCatalog.weapon(color)
			send_event(BattleLogEvent.create("消除 %s组 %d 格 → 装备【%s】，能量 +%d（现在 %d）" % [color, gained, String(weapon.get("name", color)), gained, model.energy], "match"))
	model.set_turn(model.turn + 1)
	model.set_phase("enemy")
	model.clear_acted()
