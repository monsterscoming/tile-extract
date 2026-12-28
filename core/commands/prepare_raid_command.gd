class_name PrepareRaidCommand
extends GxCommand
## 大厅选图与整备保存在会话模型，不能在进行中的行动里换装。
var _room: RaidRoom
var _slots: Vector3i


func _init(room: RaidRoom, slots: Vector3i) -> void:
	_room = room
	_slots = slots


func _on_execute() -> void:
	var m := get_model(BattleModel) as BattleModel
	if m == null or (m.in_raid() and m.report.is_empty()):
		return
	if _room == null or not _room.problem().is_empty() or not FieldKit.valid(_slots):
		return
	var rig := get_model(RigModel) as RigModel
	if rig != null and rig.issued and rig.current() != _slots:
		return
	m.select_deployment(_room, _slots)
