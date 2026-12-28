class_name InventorySystem
extends GxSystem
## 网格摆放规则：越界 / 重叠判定（支持旋转）、找空位、自动摆放、占格与价值统计。
## 背包、仓库、容器战利品格全都是 GridModel，共用这一套逻辑。

## 能否把 def_id 以左上角 (x, y)、按 rotated 朝向往进 grid。ignore_uid >= 0 时忽略该物品自身（拖动自己）。
func fits(grid: GridModel, def_id: String, x: int, y: int, ignore_uid: int = -1, rotated: bool = false) -> bool:
	if grid == null:
		return false
	var size_cells: Vector2i = LootCatalog.item_size(def_id, rotated)
	if size_cells.x <= 0 or size_cells.y <= 0:
		return false
	if x < 0 or y < 0 or x + size_cells.x > grid.width or y + size_cells.y > grid.height:
		return false
	for item: Dictionary in grid.get_items():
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
func find_free_spot(grid: GridModel, def_id: String, ignore_uid: int = -1, rotated: bool = false) -> Vector2i:
	if grid == null:
		return Vector2i(-1, -1)
	for y: int in range(grid.height):
		for x: int in range(grid.width):
			if fits(grid, def_id, x, y, ignore_uid, rotated):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## 自动放到第一个空位：先试不旋转，放不下再试旋转；都放不下返回 false。
func auto_place(grid: GridModel, item: Dictionary) -> bool:
	if grid == null:
		return false
	var def_id: String = String(item.get("def_id", ""))
	var spot: Vector2i = find_free_spot(grid, def_id)
	var rotated: bool = false
	if spot.x < 0:
		spot = find_free_spot(grid, def_id, -1, true)
		rotated = true
	if spot.x < 0:
		return false
	grid.add_item({
		"uid": int(item.get("uid", 0)),
		"def_id": def_id,
		"x": spot.x,
		"y": spot.y,
		"rotated": rotated,
	})
	return true


func used_cells(grid: GridModel) -> int:
	if grid == null:
		return 0
	var total: int = 0
	for item: Dictionary in grid.get_items():
		var size_cells: Vector2i = LootCatalog.item_size(String(item.get("def_id", "")), bool(item.get("rotated", false)))
		total += size_cells.x * size_cells.y
	return total


func total_value(grid: GridModel) -> int:
	if grid == null:
		return 0
	var total: int = 0
	for item: Dictionary in grid.get_items():
		var def: Dictionary = LootCatalog.item_def(String(item.get("def_id", "")))
		total += int(def.get("value", 0))
	return total
