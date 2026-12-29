class_name GearSwapCommand
extends GxCommand
## 局内换装（v1.2）：把背包里的装备拖入对应槽位，与槽位上的旧装备同类替换（旧装备回到新装备腾出的背包格）。
## 回合成本：TURN_COST = 0（2026-12-29 用户裁定「装备整理和对话不算回合」，面板内一切操作免费）：
##   不推进回合、不进敌方阶段、不触发机关；把 TURN_COST 改回 >0 即恢复「换装 1 回合」（player 阶段走 AdvanceRaidCommand）。
## 局内不允许把槽位装备卸回背包：前三槽卸下会让 kit 分量变 -1（护具没有 HP 口径、主武器共振判定失效）。卸下只在大厅仓库页做（RigCommand）。
## 失败（错槽 / 背包放不下旧装备 / 新背包规格装不下全部物资）整笔拒绝：两边不动，reason 给表现层提示。
const TURN_COST := 0
var src: String
var dst: String
var uid: int
var applied := false
var reason: String = ""
var notice: String = ""


func _init(from: String, to: String, id: int) -> void:
	src = from
	dst = to
	uid = id


func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var rig := get_model(RigModel) as RigModel
	var backpack := get_model(BackpackModel) as BackpackModel
	var inv := get_system(InventorySystem) as InventorySystem
	if model == null or rig == null or backpack == null or inv == null:
		return
	if not model.in_raid() or not model.report.is_empty():
		return
	if model.phase != "player" and model.phase != "win":
		return
	var slot: int = RigModel.PORTS.find(dst)
	if src != "backpack" or slot < 0:
		reason = "只能把背包里的对应装备拖入槽位（同类替换）。"
		return
	var item: Dictionary = backpack.item_by_uid(uid)
	if item.is_empty():
		return
	var def_id: String = String(item.get("def_id", ""))
	var gear: Vector2i = FieldKit.lookup(def_id)
	if gear.x != slot:
		reason = "该装备不能放进这个槽位。"
		return
	if slot == RigModel.PACK_PORT:
		_swap_pack(model, rig, backpack, inv, slot, uid, def_id, gear.y)
	else:
		_swap_slot(model, rig, backpack, inv, slot, uid, def_id, gear.y)


func _swap_slot(model: BattleModel, rig: RigModel, backpack: BackpackModel, inv: InventorySystem, slot: int, uid: int, def_id: String, index: int) -> void:
	var socket: GridModel = rig.sockets[slot]
	var plan: Dictionary = inv.plan_drop_between(backpack, socket, uid, def_id, 0, 0, false)
	if plan.is_empty() or not rig.accepts("backpack", dst, def_id, plan):
		reason = "背包里放不下换下来的装备。"
		return
	if not inv.apply_drop_between(backpack, socket, uid, def_id, false, plan):
		return
	var gear_name: String = String(FieldKit.GEAR[slot][index]["name"])
	match slot:
		0:
			var color: String = String(FieldKit.GEAR[0][index]["id"])
			model.set_kit_slot(0, index)
			notice = "换主武器【%s】：共振改吃%s色攻击（当前武器不变）。" % [gear_name, String(BattleCatalog.weapon(color).get("name", color))]
			# 空手时补装：当前武器色切到新主武器色（已有武器色不动）
			if model.equipped_color == "":
				model.set_equipped(color)
		1:
			var ops := get_model(OperationsModel) as OperationsModel
			var bonus: int = ops.hp_bonus() if ops != null else 0
			model.set_kit_slot(1, index)
			model.set_player_max_hp(FieldKit.HP[index] + bonus)
			model.set_player_hp(mini(model.player_hp, model.player_max_hp))
			notice = "换护具【%s】：生命上限 %d，当前 %d / %d（不回血）。" % [gear_name, model.player_max_hp, model.player_hp, model.player_max_hp]
		2:
			model.set_kit_slot(2, index)
			notice = "换核心【%s】：%s。" % [gear_name, String(FieldKit.GEAR[2][index]["desc"])]
	applied = true
	rig.notify_changed()
	send_event(BattleLogEvent.create(notice, "item"))
	_finish_turn(model)


## 换背包：新规格必须能装下「现有背包物品 − 新背包装备 + 换下的旧背包装备」（InventorySystem.repack_all 回溯）；
## 装不下整笔拒绝。装得下则改 BackpackModel 尺寸并按重排结果落位。
func _swap_pack(model: BattleModel, rig: RigModel, backpack: BackpackModel, inv: InventorySystem, slot: int, uid: int, def_id: String, index: int) -> void:
	if index == rig.current_pack():
		reason = "已经装备了这个背包。"
		return
	var new_size: Vector2i = FieldKit.pack_size(index)
	var socket: GridModel = rig.sockets[slot]
	var old_items: Array[Dictionary] = socket.get_items()
	var items: Array[Dictionary] = []
	for it: Dictionary in backpack.get_items():
		if int(it.get("uid", -1)) != uid:
			items.append(it.duplicate())
	items.append_array(old_items)
	var packed: Dictionary = inv.repack_all(items, new_size.x, new_size.y)
	if not bool(packed.get("ok", false)):
		reason = "现有物资放不进 %d×%d 的新背包。" % [new_size.x, new_size.y]
		return
	var placements: Array = packed.get("placements", [])
	backpack.remove_by_uid(uid)
	socket.clear()
	socket.add_item({"uid": uid, "def_id": def_id, "x": 0, "y": 0, "rotated": false})
	backpack.apply_pack(index)
	for old: Dictionary in old_items:
		backpack.add_item({"uid": int(old.get("uid", 0)), "def_id": String(old.get("def_id", "")), "x": 0, "y": 0, "rotated": false})
	for p: Dictionary in placements:
		backpack.set_position(int(p.get("uid", -1)), int(p.get("x", 0)), int(p.get("y", 0)), bool(p.get("rotated", false)))
	var gear_name: String = String(FieldKit.GEAR[slot][index]["name"])
	notice = "换背包【%s】：%d×%d（%d 格）。" % [gear_name, new_size.x, new_size.y, new_size.x * new_size.y]
	applied = true
	rig.notify_changed()
	send_event(BattleLogEvent.create(notice, "item"))
	_finish_turn(model)


func _finish_turn(model: BattleModel) -> void:
	if TURN_COST > 0 and model.phase == "player":
		send_command(AdvanceRaidCommand.new())
