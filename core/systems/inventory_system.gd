class_name InventorySystem
extends GxSystem
## 背包摆放规则：越界 / 重叠判定、找空位、自动摆放、占格与价值统计。


## 能否把 def_id 以左上角 (x, y) 放进背包。ignore_uid >= 0 时忽略该物品自身（拖动自己）。
func fits(backpack: BackpackModel, def_id: String, x: int, y: int, ignore_uid: int = -1) -> bool:
	if backpack == null:
		return false
	var def: Dictionary = LootCatalog.item_def(def_id)
	if def.is_empty():
		return false
	var w: int = int(def.get("w", 0))
	var h: int = int(def.get("h", 0))
	if w <= 0 or h <= 0:
		return false
	if x < 0 or y < 0 or x + w > BackpackModel.WIDTH or y + h > BackpackModel.HEIGHT:
		return false
	for item: Dictionary in backpack.get_items():
		if int(item.get("uid", -1)) == ignore_uid:
			continue
		var other: Dictionary = LootCatalog.item_def(String(item.get("def_id", "")))
		if other.is_empty():
			continue
		var ox: int = int(item.get("x", 0))
		var oy: int = int(item.get("y", 0))
		var ow: int = int(other.get("w", 0))
		var oh: int = int(other.get("h", 0))
		if x < ox + ow and ox < x + w and y < oy + oh and oy < y + h:
			return false
	return true


## 按行优先（从上到下、从左到右）找第一个能放下的位置；找不到返回 (-1, -1)。
func find_free_spot(backpack: BackpackModel, def_id: String, ignore_uid: int = -1) -> Vector2i:
	if backpack == null:
		return Vector2i(-1, -1)
	for y: int in range(BackpackModel.HEIGHT):
		for x: int in range(BackpackModel.WIDTH):
			if fits(backpack, def_id, x, y, ignore_uid):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## 自动放到第一个空位；放不下返回 false。
func auto_place(backpack: BackpackModel, item: Dictionary) -> bool:
	if backpack == null:
		return false
	var def_id: String = String(item.get("def_id", ""))
	var spot: Vector2i = find_free_spot(backpack, def_id)
	if spot.x < 0:
		return false
	backpack.add_item({
		"uid": int(item.get("uid", 0)),
		"def_id": def_id,
		"x": spot.x,
		"y": spot.y,
	})
	return true


func used_cells(backpack: BackpackModel) -> int:
	if backpack == null:
		return 0
	var total: int = 0
	for item: Dictionary in backpack.get_items():
		var def: Dictionary = LootCatalog.item_def(String(item.get("def_id", "")))
		total += int(def.get("w", 0)) * int(def.get("h", 0))
	return total


func total_value(backpack: BackpackModel) -> int:
	if backpack == null:
		return 0
	var total: int = 0
	for item: Dictionary in backpack.get_items():
		var def: Dictionary = LootCatalog.item_def(String(item.get("def_id", "")))
		total += int(def.get("value", 0))
	return total
