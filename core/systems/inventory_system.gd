class_name InventorySystem
extends GxSystem
## 背包摆放规则：越界 / 重叠判定（支持旋转）、找空位、自动摆放、占格与价值统计。
## 占格尺寸一律通过 LootCatalog.item_size(def_id, rotated) 获取，旋转 = 宽高互换。


## 能否把 def_id 以左上角 (x, y) 放进背包。ignore_uid >= 0 时忽略该物品自身（拖动自己）。
func fits(backpack: BackpackModel, def_id: String, x: int, y: int, ignore_uid: int = -1, rotated: bool = false) -> bool:
	if backpack == null:
		return false
	var size_cells: Vector2i = LootCatalog.item_size(def_id, rotated)
	if size_cells.x <= 0 or size_cells.y <= 0:
		return false
	if x < 0 or y < 0 or x + size_cells.x > BackpackModel.WIDTH or y + size_cells.y > BackpackModel.HEIGHT:
		return false
	for item: Dictionary in backpack.get_items():
		if int(item.get("uid", -1)) == ignore_uid:
			continue
		var other: Vector2i = LootCatalog.item_size(String(item.get("def_id", "")), bool(item.get("rotated", false)))
		if other.x <= 0 or other.y <= 0:
			continue
		var ox: int = int(item.get("x", 0))
		var oy: int = int(item.get("y", 0))
		if x < ox + other.x and ox < x + size_cells.x and y < oy + other.y and oy < y + size_cells.y:
			return false
	return true


## 按行优先（从上到下、从左到右）找第一个能放下的位置；找不到返回 (-1, -1)。
func find_free_spot(backpack: BackpackModel, def_id: String, ignore_uid: int = -1, rotated: bool = false) -> Vector2i:
	if backpack == null:
		return Vector2i(-1, -1)
	for y: int in range(BackpackModel.HEIGHT):
		for x: int in range(BackpackModel.WIDTH):
			if fits(backpack, def_id, x, y, ignore_uid, rotated):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## 自动放到第一个空位：先试不旋转，放不下再试旋转；都放不下返回 false。
func auto_place(backpack: BackpackModel, item: Dictionary) -> bool:
	if backpack == null:
		return false
	var def_id: String = String(item.get("def_id", ""))
	var spot: Vector2i = find_free_spot(backpack, def_id)
	var rotated: bool = false
	if spot.x < 0:
		spot = find_free_spot(backpack, def_id, -1, true)
		rotated = true
	if spot.x < 0:
		return false
	backpack.add_item({
		"uid": int(item.get("uid", 0)),
		"def_id": def_id,
		"x": spot.x,
		"y": spot.y,
		"rotated": rotated,
	})
	return true


func used_cells(backpack: BackpackModel) -> int:
	if backpack == null:
		return 0
	var total: int = 0
	for item: Dictionary in backpack.get_items():
		var size_cells: Vector2i = LootCatalog.item_size(String(item.get("def_id", "")), bool(item.get("rotated", false)))
		total += size_cells.x * size_cells.y
	return total


func total_value(backpack: BackpackModel) -> int:
	if backpack == null:
		return 0
	var total: int = 0
	for item: Dictionary in backpack.get_items():
		var def: Dictionary = LootCatalog.item_def(String(item.get("def_id", "")))
		total += int(def.get("value", 0))
	return total
