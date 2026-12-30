class_name ShelfMoveCommand
extends GxCommand
## 意图：在货架内挪动物品，或在货架与仓库 / 背包 / 保险箱之间移动。
## 不带坐标（x < 0）→ 自动找空位；带坐标 → 按拖拽落点放入 / 压物交换。
## 规则复用 InventorySystem；不合法时两边都不动。货架只在大厅使用。

var _src: String
var _dst: String
var _uid: int
var _x: int
var _y: int
var _rotated: bool
var applied := false

const KINDS := ["shelf", "stash", "backpack", "vault"]


func _init(src: String, dst: String, uid: int, x: int = -1, y: int = -1, rotated: bool = false) -> void:
	_src = src
	_dst = dst
	_uid = uid
	_x = x
	_y = y
	_rotated = rotated


func _grid(kind: String) -> GridModel:
	match kind:
		"shelf":
			return get_model(ShelfModel) as GridModel
		"stash":
			return get_model(StashModel) as GridModel
		"backpack":
			return get_model(BackpackModel) as GridModel
		"vault":
			return get_model(VaultModel) as GridModel
	return null


func _on_execute() -> void:
	var battle := get_model(BattleModel) as BattleModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if inventory == null or battle == null or battle.in_raid():
		return
	if _src not in KINDS or _dst not in KINDS:
		return
	if _src != "shelf" and _dst != "shelf":
		return
	var src := _grid(_src)
	var dst := _grid(_dst)
	if src == null or dst == null:
		return
	var item: Dictionary = src.item_by_uid(_uid)
	if item.is_empty():
		return
	var def_id := String(item.get("def_id", ""))
	if _src == _dst:
		if _x < 0 or _y < 0:
			return
		var plan: Dictionary = inventory.plan_drop(src, _uid, def_id, _x, _y, _rotated)
		if plan.is_empty():
			return
		if String(plan.get("kind", "")) == "move":
			src.set_position(_uid, _x, _y, _rotated)
			applied = true
			return
		var to: Vector2i = plan.get("to", Vector2i(_x, _y))
		src.set_position(_uid, to.x, to.y, _rotated)
		var placements_raw: Variant = plan.get("placements", null)
		if placements_raw is Array:
			for p: Variant in placements_raw:
				if p is Dictionary:
					var entry: Dictionary = p
					src.set_position(int(entry.get("uid", -1)), int(entry.get("x", _x)), int(entry.get("y", _y)), bool(entry.get("rotated", false)))
		applied = true
		return
	if _x < 0 or _y < 0:
		if not inventory.auto_place(dst, {"uid": _uid, "def_id": def_id}):
			return
		src.remove_by_uid(_uid)
		applied = true
		return
	var cross: Dictionary = inventory.plan_drop_between(src, dst, _uid, def_id, _x, _y, _rotated)
	if cross.is_empty():
		return
	if not inventory.apply_drop_between(src, dst, _uid, def_id, _rotated, cross):
		return
	applied = true
