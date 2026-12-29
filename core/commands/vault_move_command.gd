class_name VaultMoveCommand
extends GxCommand
## 意图：在保险箱内挪动物品，或在保险箱与背包 / 仓库之间移动物品
## （大厅：保险箱 ↔ 背包 / 仓库；局内：只允许 保险箱 ↔ 背包）。
## 不带坐标（x < 0）→ 自动找空位放入（双击转移走这条）；带坐标 → 按拖拽落点放入 / 压物交换。
## 规则完全复用 InventorySystem.plan_drop / plan_drop_between / apply_drop_between；
## 不合法时什么都不发生（两边都不动）。不耗回合、不触发敌方阶段：保险箱保的是死后的账，不是战力。

var _src: String
var _dst: String
var _uid: int
var _x: int
var _y: int
var _rotated: bool
var applied := false


func _init(src: String, dst: String, uid: int, x: int = -1, y: int = -1, rotated: bool = false) -> void:
	_src = src
	_dst = dst
	_uid = uid
	_x = x
	_y = y
	_rotated = rotated


func _grid(kind: String) -> GridModel:
	match kind:
		"vault":
			return get_model(VaultModel) as GridModel
		"backpack":
			return get_model(BackpackModel) as GridModel
		"stash":
			return get_model(StashModel) as GridModel
	return null


func _on_execute() -> void:
	var battle := get_model(BattleModel) as BattleModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if inventory == null:
		return
	if not _src in ["vault", "backpack", "stash"] or not _dst in ["vault", "backpack", "stash"]:
		return
	var vault := get_model(VaultModel) as GridModel
	if vault == null:
		return
	# 保险箱内部整理：移动 / 压物交换（与背包内拖动同一套 plan_drop）
	if _src == "vault" and _dst == "vault":
		if _x < 0 or _y < 0:
			return
		var item: Dictionary = vault.item_by_uid(_uid)
		if item.is_empty():
			return
		var plan: Dictionary = inventory.plan_drop(vault, _uid, String(item.get("def_id", "")), _x, _y, _rotated)
		if plan.is_empty():
			return
		if String(plan.get("kind", "")) == "move":
			vault.set_position(_uid, _x, _y, _rotated)
			applied = true
			return
		var to: Vector2i = plan.get("to", Vector2i(_x, _y))
		vault.set_position(_uid, to.x, to.y, _rotated)
		var placements_raw: Variant = plan.get("placements", null)
		if placements_raw is Array:
			for p: Variant in placements_raw:
				if p is Dictionary:
					var entry: Dictionary = p
					vault.set_position(int(entry.get("uid", -1)), int(entry.get("x", _x)), int(entry.get("y", _y)), bool(entry.get("rotated", false)))
		applied = true
		return
	if _src == _dst or not (_src == "vault" or _dst == "vault"):
		return
	# 局内保险箱只与背包互通（不直接连通仓库）
	if battle != null and battle.in_raid() and (_src == "stash" or _dst == "stash"):
		return
	var src := _grid(_src)
	var dst := _grid(_dst)
	if src == null or dst == null:
		return
	var item2: Dictionary = src.item_by_uid(_uid)
	if item2.is_empty():
		return
	var def_id: String = String(item2.get("def_id", ""))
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
