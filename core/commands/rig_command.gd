class_name RigCommand
extends GxCommand
## 无参数为首次整备。其他情况按库存真实物品与位置重新校验，不接受 UI 伪造的属性。
var src: String
var dst: String
var uid: int
var pos: Vector2i
var rotated: bool
var applied := false


func _init(from: String = "", to: String = "", id: int = -1, cell := Vector2i.ZERO, turn := false) -> void:
	src = from
	dst = to
	uid = id
	pos = cell
	rotated = turn


func _grid(rig: RigModel, kind: String) -> GridModel:
	if kind == "backpack":
		return get_model(BackpackModel) as GridModel
	if kind == "stash":
		return get_model(StashModel) as GridModel
	var index := RigModel.PORTS.find(kind)
	return rig.sockets[index] if index >= 0 else null


func _on_execute() -> void:
	var rig := get_model(RigModel) as RigModel
	var battle := get_model(BattleModel) as BattleModel
	var inv := get_system(InventorySystem) as InventorySystem
	if rig == null or battle == null or inv == null or (battle.in_raid() and battle.report.is_empty()):
		return
	if src.is_empty():
		if rig.issued:
			return
		var stash := get_model(StashModel) as StashModel
		var loot := get_model(LootModel) as LootModel
		if stash.width * stash.height - inv.used_cells(stash) < 6:
			return
		rig.issued = true
		for i: int in range(3):
			for j: int in range(3):
				var target := rig.sockets[i] if battle.kit[i] == j else stash as GridModel
				inv.auto_place(target, {"uid":loot.new_uid(), "def_id":FieldKit.item_id(i, j)})
	else:
		if not rig.issued or (not src in RigModel.PORTS and not dst in RigModel.PORTS):
			return
		var a := _grid(rig, src)
		var b := _grid(rig, dst)
		if a == null or b == null:
			return
		var item := a.item_by_uid(uid)
		if item.is_empty():
			return
		var id: String = item["def_id"]
		var plan := inv.plan_drop_between(a, b, uid, id, pos.x, pos.y, rotated)
		if not rig.accepts(src, dst, id, plan) or not inv.apply_drop_between(a, b, uid, id, rotated, plan):
			return
	applied = true
	if FieldKit.valid(rig.current()):
		battle.select_deployment(battle.selected_room, rig.current())
	rig.notify_changed()
