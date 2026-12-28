@tool
class_name TurnDevices
extends RefCounted
## turn 是已完成动作数。预报剩余 1 表示下一步动作结束就触发。
# >>> NOTION TUNING:DEVICES >>>
const RULES := {
	"teeth": {"name": "升降地刺", "period": 3, "damage": 18},
	"vent": {"name": "蒸汽阀", "period": 4, "damage": 12},
	"arc": {"name": "放电线圈", "period": 2, "damage": 10},
}
# <<< NOTION TUNING:DEVICES <<<


static func remaining(kind: String, turn: int) -> int:
	var period: int = RULES[kind]["period"]
	return period - turn % period


static func cells(kind: String, center: Vector2i, model: BattleModel) -> Array[Vector2i]:
	var result: Array[Vector2i] = [center]
	if kind == "teeth":
		return result
	for d: Vector2i in BattleModel.DIRS4:
		if kind == "arc" and d.y != 0:
			continue
		for step: int in range(1, 3 if kind == "arc" else 2):
			var target := center + d * step
			if not model.in_bounds(target) or model.is_wall(target) or model.has_chest_at(target):
				break
			result.append(target)
	return result


static func resolve(model: BattleModel) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var damage := {}
	# 先快照所有作用区域，再统一伤害，避免新生成的死亡箱改变同一拍的结算。
	for pos: Vector2i in model.devices:
		var kind: String = model.devices[pos]
		if model.turn <= 0 or model.turn % int(RULES[kind]["period"]) != 0:
			continue
		for cell: Vector2i in cells(kind, pos, model):
			damage[cell] = int(damage.get(cell, 0)) + int(RULES[kind]["damage"])
	for cell: Vector2i in damage:
		var amount: int = damage[cell]
		if cell == model.player_pos:
			model.damage_player(amount)
		var enemy := model.enemy_at(cell)
		if not enemy.is_empty():
			model.damage_enemy(enemy["id"], amount)
		hits.append({"cell":cell, "amount":amount, "enemy":not enemy.is_empty()})
	return hits
