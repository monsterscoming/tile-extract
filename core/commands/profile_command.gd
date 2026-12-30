extends GxCommand
## 只在冷启动进入大厅前恢复一次。已发放整备的会话不可重读旧档。
## 事件随命令定义，仍按 GxTypeEventSystem 的 Script 键同步派发。

const Store := preload("res://core/utilities/profile_store.gd")
const Schema := preload("res://core/utilities/profile_schema.gd")
const ROOMS := {
	"basin": preload("res://core/data/basin.tres"),
	"tidal": preload("res://core/data/tidal.tres"),
	"relay": preload("res://core/data/relay.tres"),
}

enum Action { OPEN, SAVE }

class Loaded extends GxEvent:
	var restored := false
	var writable := false
	var notice := ""

class Saved extends GxEvent:
	var error := ""

var _action: Action


func _init(action: Action) -> void:
	_action = action


func _on_execute() -> void:
	var battle := get_model(BattleModel) as BattleModel
	var rig := get_model(RigModel) as RigModel
	if battle.in_raid() and battle.report.is_empty():
		return
	var store := get_utility(Store) as Store
	if _action == Action.OPEN:
		if rig.issued or battle.in_raid():
			return
		var loaded := Loaded.new()
		_open(store, loaded)
		send_event(loaded)
	elif _action == Action.SAVE and rig.issued:
		var saved := Saved.new()
		var data := _capture()
		if _valid(data):
			saved.error = store.save(data)
		else:
			saved.error = "局外数据校验失败，已保留旧档"
		send_event(saved)


func _open(store: Store, event: Loaded) -> void:
	var missing := true
	for backup: bool in [false, true]:
		var candidate := store.read_candidate(backup)
		if candidate.has("blocked"):
			event.notice = String(candidate.get("blocked")) + "。本次只在内存中游玩，不覆盖原档。"
			return
		if candidate.has("missing"):
			continue
		missing = false
		var data: Dictionary = candidate.get("data", {})
		if not _valid(data):
			continue
		_restore(data)
		event.restored = true
		event.writable = true
		store.allow_writes("" if backup else candidate.get("checksum", ""))
		if backup:
			event.notice = "主存档缺失或损坏，已恢复上一次有效备份。"
		return
	if missing:
		store.allow_writes("")
		event.writable = true
	else:
		event.notice = "存档损坏且没有可用备份。本次只在内存中游玩，原文件已保留。"


func _capture() -> Dictionary:
	var rig := get_model(RigModel) as RigModel
	var ops := get_model(OperationsModel) as OperationsModel
	var pack := get_model(BackpackModel) as BackpackModel
	var loot := get_model(LootModel) as LootModel
	var battle := get_model(BattleModel) as BattleModel
	var sockets := {}
	for i: int in range(RigModel.PORTS.size()):
		sockets[RigModel.PORTS[i]] = rig.sockets[i].get_items()
	var room_key: Variant = ROOMS.find_key(battle.selected_room)
	# 槽位反向拖换时以实际穿戴为准，若有物品超界则拒绝整笔，不擅自搬移或删除。
	var pack_size := rig.current_pack()
	if pack_size < 0:
		pack_size = FieldKit.PACK_SIZES.find(Vector2i(pack.width, pack.height))
	return {
		"issued": rig.issued, "sockets": sockets, "next_uid": loot._next_uid,
		"pack_size": pack_size,
		"backpack": pack.get_items(), "stash": (get_model(StashModel) as StashModel).get_items(),
		"vault": (get_model(VaultModel) as VaultModel).get_items(),
		"shelf": (get_model(ShelfModel) as ShelfModel).get_items(),
		"room": room_key if room_key != null else "",
		"operations": {
			"credits": ops.credits, "levels": ops.levels, "extractions": ops.extractions,
			"accepted": ops.accepted, "claimed": ops.claimed, "progress": ops.progress, "tracked": ops.tracked,
		},
		"phone": _capture_phone(), "dialogue_read": (get_model(DialogueModel) as DialogueModel).read,
	}


func _capture_phone() -> Dictionary:
	var phone := get_model(PhoneModel) as PhoneModel
	var resume := {}
	# 只保存未完剧情的定位点，不保存 UI、外勤触发器或对白文本。承诺由 promises 重建。
	# 交易员是随库存/信用现算的常驻伪剧本，不存定位点（重读后回 idle，再次拨通即可）。
	if phone.state in [PhoneModel.STATE_RINGING, PhoneModel.STATE_ACTIVE] and not phone.call_id.begins_with("promise_") \
			and phone.call_id != PhoneCatalog.TRADER_CALL_ID:
		resume = {"call_id": phone.call_id, "contact_id": phone.contact_id, "node_id": phone.node_id,
			"outcome": phone.pending_outcome, "ringing": phone.state == PhoneModel.STATE_RINGING}
	return {
		"queue": phone.queue, "inbox": phone.inbox, "history": phone.history, "trust": phone.trust,
		"completed": phone.completed, "used_options": phone.used_options, "flags": phone.flags,
		"promises": phone.promises, "eased_regrets": phone.eased_regrets, "resume": resume,
	}


func _stash_size(levels: Dictionary) -> Vector2i:
	return StashModel.size_for_level(int(levels.get("storage", 1)))


## 不改真实 Model。用临时网格和现有摆放判定检查类型、占格、槽位、全档唯一 UID。
func _valid(data: Dictionary) -> bool:
	if not data.get("issued") is bool or not data.get("issued"):
		return false
	if not Schema.operations_ok(data.get("operations")) or not Schema.phone_ok(data.get("phone")):
		return false
	if not Schema.flags_ok(data.get("dialogue_read")) or not Schema.count_ok(data.get("next_uid"), 1):
		return false
	if not data.get("room") is String or (not data.get("room").is_empty() and not ROOMS.has(data.get("room"))):
		return false
	var sockets: Variant = data.get("sockets")
	var size_id: Variant = data.get("pack_size")
	if not sockets is Dictionary or sockets.size() != RigModel.PORTS.size():
		return false
	if not Schema.count_ok(size_id, 0, FieldKit.PACK_SIZES.size() - 1):
		return false
	var levels: Dictionary = data.get("operations").get("levels")
	var seen := {}
	for i: int in range(RigModel.PORTS.size()):
		var items: Variant = sockets.get(RigModel.PORTS[i])
		if not _grid_ok(items, Vector2i.ONE, seen, i):
			return false
		# 大厅卸下背包不会收缩实际网格；空槽也必须保持卸下前的规格。
		if i == RigModel.PACK_PORT and not items.is_empty() and FieldKit.lookup(items.front().get("def_id")).y != size_id:
			return false
	if not _grid_ok(data.get("backpack"), FieldKit.pack_size(size_id), seen):
		return false
	if not _grid_ok(data.get("stash"), _stash_size(levels), seen):
		return false
	if not _grid_ok(data.get("vault"), VaultCatalog.size_of(levels.get("vault")), seen):
		return false
	if not _grid_ok(data.get("shelf"), ShelfModel.SIZE, seen):
		return false
	for uid: int in seen:
		if uid >= int(data.get("next_uid")):
			return false
	return true


func _grid_ok(items: Variant, size: Vector2i, seen: Dictionary, port: int = -1) -> bool:
	if not items is Array or items.size() > size.x * size.y:
		return false
	var grid := GridModel.new()
	grid.width = size.x
	grid.height = size.y
	var inventory := get_system(InventorySystem) as InventorySystem
	for item: Variant in items:
		if not item is Dictionary or item.size() != 5:
			return false
		var uid: Variant = item.get("uid")
		var id: Variant = item.get("def_id")
		if not Schema.count_ok(uid, 1) or seen.has(uid) or not id is String or not item.get("rotated") is bool:
			return false
		if not Schema.count_ok(item.get("x"), 0, size.x - 1) or not Schema.count_ok(item.get("y"), 0, size.y - 1):
			return false
		if port >= 0 and FieldKit.lookup(id).x != port:
			return false
		if not inventory.fits(grid, id, item.get("x"), item.get("y"), -1, item.get("rotated")):
			return false
		grid.add_item(item)
		seen[uid] = true
	return true


func _restore(data: Dictionary) -> void:
	var ops := get_model(OperationsModel) as OperationsModel
	var values: Dictionary = data.get("operations", {})
	ops.credits = values.get("credits", ops.credits)
	ops.levels = values.get("levels", ops.levels)
	ops.extractions = values.get("extractions", 0)
	ops.accepted.assign(values.get("accepted", []))
	ops.claimed.assign(values.get("claimed", []))
	ops.progress = values.get("progress", {})
	ops.tracked = values.get("tracked", "")
	var rig := get_model(RigModel) as RigModel
	var sockets: Dictionary = data.get("sockets", {})
	for i: int in range(RigModel.PORTS.size()):
		_restore_grid(rig.sockets[i], sockets.get(RigModel.PORTS[i], []), Vector2i.ONE)
	rig.issued = data.get("issued", true)
	var vault := get_model(VaultModel) as VaultModel
	vault.level = ops.levels.get("vault", 1)
	_restore_grid(vault, data.get("vault", []), VaultCatalog.size_of(vault.level))
	_restore_grid(get_model(StashModel) as GridModel, data.get("stash", []), _stash_size(ops.levels))
	_restore_grid(get_model(ShelfModel) as GridModel, data.get("shelf", []), ShelfModel.SIZE)
	var pack_size := FieldKit.pack_size(data.get("pack_size", FieldKit.DEFAULT_PACK))
	_restore_grid(get_model(BackpackModel) as GridModel, data.get("backpack", []), pack_size)
	# 现有 LootModel 只公开自增，不提供设置高水位的接口。不要调用 new_uid() 循环追赶。
	var loot := get_model(LootModel) as LootModel
	loot._next_uid = maxi(loot._next_uid, data.get("next_uid", 1))
	var battle := get_model(BattleModel) as BattleModel
	battle.selected_room = ROOMS.get(data.get("room", "")) as RaidRoom
	if FieldKit.valid(rig.current()):
		battle.kit = rig.current()
	var dialogue := get_model(DialogueModel) as DialogueModel
	dialogue.read = data.get("dialogue_read", {})
	_restore_phone(data.get("phone", {}))
	for model: Variant in [rig, ops, battle, dialogue, get_model(PhoneModel)]:
		model.revision.set_value_silent(int(model.revision.get_value()) + 1)


func _restore_grid(grid: GridModel, items: Array, size: Vector2i) -> void:
	# 经过 fits 和字段校验的完整快照一次替换；逐件 add_item 会在半成品上发 revision。
	grid.width = size.x
	grid.height = size.y
	grid._items.assign(items)
	grid.revision.set_value_silent(int(grid.revision.get_value()) + 1)


func _restore_phone(data: Dictionary) -> void:
	var phone := get_model(PhoneModel) as PhoneModel
	phone.clear_session()
	phone.origin = PhoneCatalog.SCOPE_HUB
	phone.raid_triggers_fired.clear()
	phone.queue.assign(data.get("queue", []))
	phone.inbox.assign(data.get("inbox", []))
	phone.history.assign(data.get("history", []))
	phone.trust = data.get("trust", {})
	phone.completed = data.get("completed", {})
	phone.used_options = data.get("used_options", {})
	phone.flags = data.get("flags", {})
	phone.promises = data.get("promises", {})
	phone.eased_regrets = data.get("eased_regrets", 0)
	var resume: Dictionary = data.get("resume", {})
	if resume.is_empty():
		return
	var id: String = resume.get("call_id", "")
	var contact: String = resume.get("contact_id", "")
	var node: String = resume.get("node_id", "")
	if resume.get("ringing", false):
		phone.begin_ringing(id, contact, node, PhoneCatalog.SCOPE_HUB)
	else:
		var system := get_system(PhoneSystem) as PhoneSystem
		var speaker: String = system.contact_def(contact).get("name", contact)
		phone.connect_to_node(id, contact, node, speaker, system.node_text(id, node), PhoneCatalog.SCOPE_HUB, true)
		phone.pending_outcome = resume.get("outcome", "success")
