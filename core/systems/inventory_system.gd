class_name InventorySystem
extends GxSystem
## 网格摆放规则：越界 / 重叠判定（支持旋转）、找空位、自动摆放、落点计划（移动 / 交换）、占格与价值统计。
## 背包、仓库、容器战利品格全都是 GridModel，共用这一套逻辑。

## 能否把 def_id 以左上角 (x, y)、按 rotated 朝向往进 grid。ignore_uid >= 0 时忽略该物品自身（拖动自己）。
func fits(grid: GridModel, def_id: String, x: int, y: int, ignore_uid: int = -1, rotated: bool = false) -> bool:
	var ignore: Array[int] = []
	if ignore_uid >= 0:
		ignore.append(ignore_uid)
	return _fits_ignoring(grid, def_id, x, y, rotated, ignore)


## 同 fits，但可以一次忽略多个 uid（交换时要把"A 和它压到的那些"都当空气检查）。
func _fits_ignoring(grid: GridModel, def_id: String, x: int, y: int, rotated: bool, ignore_uids: Array[int]) -> bool:
	if grid == null:
		return false
	var size_cells: Vector2i = LootCatalog.item_size(def_id, rotated)
	if size_cells.x <= 0 or size_cells.y <= 0:
		return false
	if x < 0 or y < 0 or x + size_cells.x > grid.width or y + size_cells.y > grid.height:
		return false
	for item: Dictionary in grid.get_items():
		if ignore_uids.has(int(item.get("uid", -1))):
			continue
		var other: Vector2i = LootCatalog.item_size(String(item.get("def_id", "")), bool(item.get("rotated", false)))
		if other.x <= 0 or other.y <= 0:
			continue
		var ox: int = int(item.get("x", 0))
		var oy: int = int(item.get("y", 0))
		if x < ox + other.x and ox < x + size_cells.x and y < oy + other.y and oy < y + size_cells.y:
			return false
	return true


## 以 (x, y)、rotated 放下去会压到哪些物品（忽略 ignore_uid）。
func overlapping_items(grid: GridModel, def_id: String, x: int, y: int, rotated: bool, ignore_uid: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if grid == null:
		return out
	var size_cells: Vector2i = LootCatalog.item_size(def_id, rotated)
	if size_cells.x <= 0 or size_cells.y <= 0:
		return out
	for item: Dictionary in grid.get_items():
		if int(item.get("uid", -1)) == ignore_uid:
			continue
		var other: Vector2i = LootCatalog.item_size(String(item.get("def_id", "")), bool(item.get("rotated", false)))
		if other.x <= 0 or other.y <= 0:
			continue
		var ox: int = int(item.get("x", 0))
		var oy: int = int(item.get("y", 0))
		if x < ox + other.x and ox < x + size_cells.x and y < oy + other.y and oy < y + size_cells.y:
			out.append(item)
	return out


## 按行优先（从上到下、从左到右）找第一个能放下的位置；找不到返回 (-1, -1)。
func find_free_spot(grid: GridModel, def_id: String, ignore_uid: int = -1, rotated: bool = false) -> Vector2i:
	if grid == null:
		return Vector2i(-1, -1)
	for y: int in range(grid.height):
		for x: int in range(grid.width):
			if fits(grid, def_id, x, y, ignore_uid, rotated):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## 只在指定矩形区域内找空位（交换时优先把被压到的物品塞回移走物品腾出的那块地方）。
func _find_spot_in_region(grid: GridModel, def_id: String, rotated: bool, region: Rect2i) -> Vector2i:
	var size_cells: Vector2i = LootCatalog.item_size(def_id, rotated)
	if size_cells.x <= 0 or size_cells.y <= 0:
		return Vector2i(-1, -1)
	for y: int in range(region.position.y, region.end.y):
		for x: int in range(region.position.x, region.end.x):
			if x + size_cells.x > region.end.x or y + size_cells.y > region.end.y:
				continue
			if fits(grid, def_id, x, y, -1, rotated):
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


## 落点计划：把 uid 拖到 (x, y)、按 rotated 放下，会发生什么？
##   返回 {}                                  → 不合法
##   返回 {"kind": "move"}                    → 普通移动
##   返回 {"kind": "swap", "to": Vector2i, "placements": [{uid, x, y, rotated}, ...]}
##        → 与压到的物品（一件或多件）交换位置：自己落到 (x, y)，被压到的全部搬进自己原来的空间；
##          优先塞进自己原来的那块矩形，塞不下再用盘面其余空位；全部放得下才算数（空间不够就拒绝）。
func plan_drop(grid: GridModel, uid: int, def_id: String, x: int, y: int, rotated: bool) -> Dictionary:
	if grid == null:
		return {}
	var moving: Dictionary = grid.item_by_uid(uid)
	if moving.is_empty():
		return {}
	if fits(grid, def_id, x, y, uid, rotated):
		return {"kind": "move"}
	var me_size: Vector2i = LootCatalog.item_size(def_id, rotated)
	if me_size.x <= 0 or me_size.y <= 0:
		return {}
	if x < 0 or y < 0 or x + me_size.x > grid.width or y + me_size.y > grid.height:
		return {}
	var blockers: Array[Dictionary] = overlapping_items(grid, def_id, x, y, rotated, uid)
	if blockers.is_empty():
		return {}
	# 搭建模拟盘面：别的物品不动 + 自己已放到新位置；被压到的物品从盘面上拿掉，待会儿重新安置
	var sim := GridModel.new()
	sim.width = grid.width
	sim.height = grid.height
	var blocker_uids: Array[int] = []
	for blocker: Dictionary in blockers:
		blocker_uids.append(int(blocker.get("uid", -1)))
	for item: Dictionary in grid.get_items():
		var item_uid: int = int(item.get("uid", -1))
		if item_uid == uid or blocker_uids.has(item_uid):
			continue
		sim.add_item(item)
	sim.add_item({"uid": -1, "def_id": def_id, "x": x, "y": y, "rotated": rotated})
	# 原来占的那块矩形 = 腾出来的空间
	var old_size: Vector2i = LootCatalog.item_size(String(moving.get("def_id", "")), bool(moving.get("rotated", false)))
	var pocket := Rect2i(int(moving.get("x", 0)), int(moving.get("y", 0)), old_size.x, old_size.y)
	# 被压到的物品按面积从大到小安置：先塞进腾出来的矩形，塞不下再找全盘空位
	var ordered: Array[Dictionary] = blockers.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: Vector2i = LootCatalog.item_size(String(a.get("def_id", "")), bool(a.get("rotated", false)))
		var sb: Vector2i = LootCatalog.item_size(String(b.get("def_id", "")), bool(b.get("rotated", false)))
		return sa.x * sa.y > sb.x * sb.y)
	var placements: Array[Dictionary] = []
	for blocker: Dictionary in ordered:
		var b_uid: int = int(blocker.get("uid", -1))
		var b_def: String = String(blocker.get("def_id", ""))
		var b_rotated: bool = bool(blocker.get("rotated", false))
		var spot: Vector2i = _find_spot_in_region(sim, b_def, b_rotated, pocket)
		if spot.x < 0:
			spot = find_free_spot(sim, b_def, -1, b_rotated)
		if spot.x < 0:
			return {}
		sim.add_item({"uid": b_uid, "def_id": b_def, "x": spot.x, "y": spot.y, "rotated": b_rotated})
		placements.append({"uid": b_uid, "x": spot.x, "y": spot.y, "rotated": b_rotated})
	return {"kind": "swap", "to": Vector2i(x, y), "placements": placements}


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
