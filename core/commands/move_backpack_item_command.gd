class_name MoveBackpackItemCommand
extends GxCommand
## 意图：把背包里 uid 物品挪到左上角 (x, y)，可带旋转状态。
## 落点没压到别人 → 普通移动；压到一件或多件 → 交换位置（自己落到目标格，被压到的搬进自己原来的空间，空间不够就拒绝）；
## 不合法（越界 / 交换后放不下）→ 什么都不发生。

var _uid: int
var _x: int
var _y: int
var _rotated: bool


func _init(uid: int, x: int, y: int, rotated: bool = false) -> void:
	_uid = uid
	_x = x
	_y = y
	_rotated = rotated


func _on_execute() -> void:
	var backpack := get_model(BackpackModel) as BackpackModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if backpack == null or inventory == null:
		return
	var item: Dictionary = backpack.item_by_uid(_uid)
	if item.is_empty():
		return
	var plan: Dictionary = inventory.plan_drop(backpack, _uid, String(item.get("def_id", "")), _x, _y, _rotated)
	if plan.is_empty():
		return
	if String(plan.get("kind", "")) == "move":
		backpack.set_position(_uid, _x, _y, _rotated)
		return
	var to: Vector2i = plan.get("to", Vector2i(_x, _y))
	backpack.set_position(_uid, to.x, to.y, _rotated)
	var placements_raw: Variant = plan.get("placements", null)
	if placements_raw is Array:
		var placements: Array = placements_raw
		for p: Dictionary in placements:
			backpack.set_position(int(p.get("uid", -1)), int(p.get("x", _x)), int(p.get("y", _y)), bool(p.get("rotated", false)))
