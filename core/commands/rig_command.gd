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
	var backpack := get_model(BackpackModel) as BackpackModel
	if src.is_empty():
		if rig.issued:
			return
		var stash := get_model(StashModel) as StashModel
		var loot := get_model(LootModel) as LootModel
		# 配发：每个槽位只穿当前默认件，其余同槽装备进仓库（4 槽 × 每槽 3 件 → 穿 4 入 8）
		var need := 0
		for i: int in range(FieldKit.slot_count()):
			need += maxi(0, FieldKit.slot_size(i) - 1)
		if stash.width * stash.height - inv.used_cells(stash) < need:
			return
		rig.issued = true
		for i: int in range(FieldKit.slot_count()):
			for j: int in range(FieldKit.GEAR[i].size()):
				var worn: bool = j == FieldKit.DEFAULT_PACK if i == RigModel.PACK_PORT else battle.kit[i] == j
				var target: GridModel = rig.sockets[i] if worn else stash as GridModel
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
		# 换背包先校验新规格能装下全部背包物品（放不下整笔拒绝、两边不动）
		var new_pack := -1
		var pack_placements: Array = []
		if dst == "pack" and backpack != null:
			new_pack = int(FieldKit.lookup(id).y)
			var target_size: Vector2i = FieldKit.pack_size(new_pack)
			if target_size != Vector2i(backpack.width, backpack.height):
				var old_pack_items: Array[Dictionary] = rig.sockets[RigModel.PACK_PORT].get_items()
				var prospective: Array[Dictionary] = []
				for it: Dictionary in backpack.get_items():
					if src == "backpack" and int(it.get("uid", -1)) == uid:
						continue
					prospective.append(it)
				if src == "backpack":
					prospective.append_array(old_pack_items)
				var packed: Dictionary = inv.repack_all(prospective, target_size.x, target_size.y)
				if not bool(packed.get("ok", false)):
					return
				pack_placements = packed.get("placements", [])
		var plan := inv.plan_drop_between(a, b, uid, id, pos.x, pos.y, rotated)
		if not rig.accepts(src, dst, id, plan) or not inv.apply_drop_between(a, b, uid, id, rotated, plan):
			return
		if new_pack >= 0 and backpack != null:
			backpack.apply_pack(new_pack)
			for p: Dictionary in pack_placements:
				backpack.set_position(int(p.get("uid", -1)), int(p.get("x", 0)), int(p.get("y", 0)), bool(p.get("rotated", false)))
	applied = true
	if FieldKit.valid(rig.current(), rig.current_pack()):
		battle.select_deployment(battle.selected_room, rig.current())
	rig.notify_changed()
