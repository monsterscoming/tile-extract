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


## 整理规划：把 extra_item 也塞进 grid，现有物品全部允许重新摆放（可旋转），是否存在合法布局？
## 用于"空格总数够、但被切碎成不连续的小块，auto_place 找不到落点"时：双击拾取先问这里，能解就重排后放入。
## 返回 {}                                             → 无解（总空格面积不足 / 摆不下 / 搜索超限）
## 返回 {"placements": [{uid, def_id, x, y, rotated}], "new": {uid, def_id, x, y, rotated}}
##   → placements 是现有物品的新位置（全部现有物品都重新给一遍），new 是新物品的落点。
func plan_repack(grid: GridModel, extra_item: Dictionary) -> Dictionary:
	if grid == null:
		return {}
	var extra_def: String = String(extra_item.get("def_id", ""))
	var extra_size: Vector2i = LootCatalog.item_size(extra_def, false)
	if extra_size.x <= 0 or extra_size.y <= 0:
		return {}
	if grid.width * grid.height - used_cells(grid) < extra_size.x * extra_size.y:
		return {}
	var entries: Array[Dictionary] = []
	for item: Dictionary in grid.get_items():
		var item_def: String = String(item.get("def_id", ""))
		var item_size: Vector2i = LootCatalog.item_size(item_def, false)
		if item_size.x <= 0 or item_size.y <= 0:
			continue
		entries.append({"uid": int(item.get("uid", 0)), "def_id": item_def, "is_new": false})
	var marked: Dictionary = extra_item.duplicate()
	marked["is_new"] = true
	entries.append(marked)
	var packed: Dictionary = repack_all(entries, grid.width, grid.height)
	if not bool(packed.get("ok", false)):
		return {}
	var placed: Array = packed.get("placements", [])
	var placements: Array[Dictionary] = []
	var new_place: Dictionary = {}
	for p: Dictionary in placed:
		var entry: Dictionary = {"uid": int(p.get("uid", 0)), "def_id": String(p.get("def_id", "")), "x": int(p.get("x", 0)), "y": int(p.get("y", 0)), "rotated": bool(p.get("rotated", false))}
		if bool(p.get("is_new", false)):
			new_place = entry
		else:
			placements.append(entry)
	if new_place.is_empty():
		return {}
	return {"placements": placements, "new": new_place}


## 重排规划（通用）：把 items 全部重新摆进 w×h 网格（可旋转、可整批重排）。
## 返回 {"ok": bool, "placements": [{uid, def_id, x, y, rotated, is_new}]}；ok=false 表示无解。
## 用于换背包时校验新规格能否装下现有全部物品（空物品集 ok=true、placements 空）。
func repack_all(items: Array[Dictionary], w: int, h: int) -> Dictionary:
	if w <= 0 or h <= 0:
		return {"ok": false, "placements": []}
	var area: int = 0
	var entries: Array[Dictionary] = []
	for item: Dictionary in items:
		var def_id: String = String(item.get("def_id", ""))
		var item_size: Vector2i = LootCatalog.item_size(def_id, false)
		if item_size.x <= 0 or item_size.y <= 0:
			return {"ok": false, "placements": []}
		area += item_size.x * item_size.y
		entries.append({"uid": int(item.get("uid", 0)), "def_id": def_id, "is_new": bool(item.get("is_new", false))})
	if area > w * h:
		return {"ok": false, "placements": []}
	if entries.is_empty():
		return {"ok": true, "placements": []}
	# 大件先试：回溯按面积降序尝试，剪枝更快，排出来的布局也更紧凑
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: Vector2i = LootCatalog.item_size(String(a.get("def_id", "")), false)
		var sb: Vector2i = LootCatalog.item_size(String(b.get("def_id", "")), false)
		return sa.x * sa.y > sb.x * sb.y)
	var occ: Array[int] = []
	occ.resize(w * h)
	occ.fill(0)
	var used: Array[bool] = []
	used.resize(entries.size())
	used.fill(false)
	var state: Dictionary = {"occ": occ, "placements": [], "nodes": 0, "limit": 50000}
	if not _repack_search(w, h, entries, used, state):
		return {"ok": false, "placements": []}
	var placements: Array[Dictionary] = []
	var placed_raw: Variant = state.get("placements", [])
	if placed_raw is Array:
		for raw: Variant in placed_raw:
			if not (raw is Dictionary):
				continue
			var p: Dictionary = raw
			placements.append({"uid": int(p.get("uid", 0)), "def_id": String(p.get("def_id", "")), "x": int(p.get("x", 0)), "y": int(p.get("y", 0)), "rotated": bool(p.get("rotated", false)), "is_new": bool(p.get("is_new", false))})
	return {"ok": true, "placements": placements}


## 按传入顺序从左到右、从上到下重排，并保留可旋转与回溯能力。
## 与 repack_all 的“按面积优先”不同，这个版本用于玩家主动整理，
## 必须让排序结果直接对应格子中的阅读顺序。
func repack_in_order(items: Array[Dictionary], w: int, h: int) -> Dictionary:
	if w <= 0 or h <= 0:
		return {"ok": false, "placements": []}
	var entries: Array[Dictionary] = []
	var area := 0
	for item: Dictionary in items:
		var def_id := String(item.get("def_id", ""))
		var item_size := LootCatalog.item_size(def_id, false)
		if item_size.x <= 0 or item_size.y <= 0:
			return {"ok": false, "placements": []}
		area += item_size.x * item_size.y
		entries.append({
			"uid": int(item.get("uid", 0)),
			"def_id": def_id,
		})
	if area > w * h:
		return {"ok": false, "placements": []}
	if entries.is_empty():
		return {"ok": true, "placements": []}
	var state: Dictionary = {"occ": [], "placements": [], "nodes": 0, "limit": 50000}
	var occ: Array[int] = []
	occ.resize(w * h)
	occ.fill(0)
	state["occ"] = occ
	if not _repack_search_in_order(w, h, entries, 0, state):
		return {"ok": false, "placements": []}
	var placements: Array[Dictionary] = []
	for raw: Variant in state.get("placements", []):
		if raw is Dictionary:
			var p: Dictionary = raw
			placements.append({
				"uid": int(p.get("uid", 0)),
				"def_id": String(p.get("def_id", "")),
				"x": int(p.get("x", 0)),
				"y": int(p.get("y", 0)),
				"rotated": bool(p.get("rotated", false)),
			})
	return {"ok": true, "placements": placements}


func _repack_search_in_order(w: int, h: int, entries: Array[Dictionary], index: int, state: Dictionary) -> bool:
	var nodes: int = int(state.get("nodes", 0)) + 1
	if nodes > int(state.get("limit", 50000)):
		return false
	state["nodes"] = nodes
	if index >= entries.size():
		return true
	var entry: Dictionary = entries[index]
	var def_id := String(entry.get("def_id", ""))
	var base := LootCatalog.item_size(def_id, false)
	var occ: Array = state.get("occ", [])
	var placements: Array = state.get("placements", [])
	for y: int in range(h):
		for x: int in range(w):
			for r: int in range(2):
				var rotated := r == 1
				var size := LootCatalog.item_size(def_id, rotated)
				if rotated and size == base:
					continue
				if x + size.x > w or y + size.y > h:
					continue
				if not _repack_region_free(occ, w, x, y, size.x, size.y):
					continue
				_repack_fill(occ, w, x, y, size.x, size.y, 1)
				placements.append({"uid": int(entry.get("uid", 0)), "def_id": def_id,
					"x": x, "y": y, "rotated": rotated})
				if _repack_search_in_order(w, h, entries, index + 1, state):
					return true
				placements.pop_back()
				_repack_fill(occ, w, x, y, size.x, size.y, 0)
	return false


## 回溯：每次取"按行优先第一个空格"，该格必须由某件尚未摆放的物品覆盖（所以物品左上角只能落在这格）；
## 同占格（同尺寸同朝向）的物品在同一格只试一次，剪掉等价分支；节点数超限就放弃（返回 false）。
func _repack_search(w: int, h: int, entries: Array[Dictionary], used: Array[bool], state: Dictionary) -> bool:
	var nodes: int = int(state.get("nodes", 0)) + 1
	if nodes > int(state.get("limit", 50000)):
		return false
	state["nodes"] = nodes
	# 所有物品都摆放完毕即成功（剩余空格允许留空——换背包重排时盘面通常不是满的）
	var all_used := true
	for u: bool in used:
		if not u:
			all_used = false
			break
	if all_used:
		return true
	var occ: Array = state.get("occ", [])
	var first_empty: int = -1
	for idx: int in range(occ.size()):
		if int(occ[idx]) == 0:
			first_empty = idx
			break
	if first_empty < 0:
		for u: bool in used:
			if not u:
				return false
		return true
	var cx: int = first_empty % w
	var cy: int = first_empty / w
	var tried: Dictionary = {}
	var placements: Array = state.get("placements", [])
	for i: int in range(entries.size()):
		if used[i]:
			continue
		var entry: Dictionary = entries[i]
		var def_id: String = String(entry.get("def_id", ""))
		var base: Vector2i = LootCatalog.item_size(def_id, false)
		for r: int in range(2):
			var rotated: bool = r == 1
			var sz: Vector2i = LootCatalog.item_size(def_id, rotated)
			if rotated and sz == base:
				continue
			var key: String = "%dx%d" % [sz.x, sz.y]
			if tried.has(key):
				continue
			tried[key] = true
			if cx + sz.x > w or cy + sz.y > h:
				continue
			if not _repack_region_free(occ, w, cx, cy, sz.x, sz.y):
				continue
			_repack_fill(occ, w, cx, cy, sz.x, sz.y, 1)
			used[i] = true
			placements.append({"uid": int(entry.get("uid", 0)), "def_id": def_id, "is_new": bool(entry.get("is_new", false)), "x": cx, "y": cy, "rotated": rotated})
			if _repack_search(w, h, entries, used, state):
				return true
			placements.pop_back()
			used[i] = false
			_repack_fill(occ, w, cx, cy, sz.x, sz.y, 0)
	return false


func _repack_region_free(occ: Array, w: int, x: int, y: int, rw: int, rh: int) -> bool:
	for yy: int in range(y, y + rh):
		for xx: int in range(x, x + rw):
			if int(occ[yy * w + xx]) != 0:
				return false
	return true


func _repack_fill(occ: Array, w: int, x: int, y: int, rw: int, rh: int, value: int) -> void:
	for yy: int in range(y, y + rh):
		for xx: int in range(x, x + rw):
			occ[yy * w + xx] = value


## 落点计划：把 uid 拖到 (x, y)、按 rotated 放下，会发生什么？##   返回 {}                                  → 不合法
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
		# 先原朝向塞腾出来的矩形 → 旋转 90° 塞矩形 → 原朝向找全盘 → 旋转 90° 找全盘
		var spot: Vector2i = _find_spot_in_region(sim, b_def, b_rotated, pocket)
		var use_rotated: bool = b_rotated
		if spot.x < 0:
			spot = _find_spot_in_region(sim, b_def, not b_rotated, pocket)
			use_rotated = not b_rotated
		if spot.x < 0:
			spot = find_free_spot(sim, b_def, -1, b_rotated)
			use_rotated = b_rotated
		if spot.x < 0:
			spot = find_free_spot(sim, b_def, -1, not b_rotated)
			use_rotated = not b_rotated
		if spot.x < 0:
			return {}
		sim.add_item({"uid": b_uid, "def_id": b_def, "x": spot.x, "y": spot.y, "rotated": use_rotated})
		placements.append({"uid": b_uid, "def_id": b_def, "x": spot.x, "y": spot.y, "rotated": use_rotated})
	return {"kind": "swap", "to": Vector2i(x, y), "placements": placements}


## 跨网格落点计划：把 src 里的 uid 拖到另一个网格 dst 的 (x, y) 按 rotated 放下，会发生什么？
##   返回 {}                                  → 不合法（越界 / 交换后被压到的物品在 src 放不下）
##   返回 {"kind": "move", "to": Vector2i(x, y)} → 落点空，普通放入
##   返回 {"kind": "swap", "to": Vector2i(x, y), "placements": [{uid, def_id, x, y, rotated}, ...]}
##        → 压到 dst 里一件或多件物品：自己落到 dst 的 (x, y)，被压到的 dst 物品搬进 src ——
##          优先塞进自己在 src 里腾出的那块矩形，塞不下再找 src 其余空位（原朝向放不下会试旋转 90°）；
##          全部放得下才算数，否则拒绝（两边都不动）。
func plan_drop_between(src: GridModel, dst: GridModel, uid: int, def_id: String, x: int, y: int, rotated: bool) -> Dictionary:
	if src == null or dst == null:
		return {}
	var moving: Dictionary = src.item_by_uid(uid)
	if moving.is_empty():
		return {}
	if fits(dst, def_id, x, y, -1, rotated):
		return {"kind": "move", "to": Vector2i(x, y)}
	var me_size: Vector2i = LootCatalog.item_size(def_id, rotated)
	if me_size.x <= 0 or me_size.y <= 0:
		return {}
	if x < 0 or y < 0 or x + me_size.x > dst.width or y + me_size.y > dst.height:
		return {}
	var blockers: Array[Dictionary] = overlapping_items(dst, def_id, x, y, rotated, -1)
	if blockers.is_empty():
		return {}
	# 模拟 src 盘面：拿走自己，把被压到的 dst 物品往 src 里安置
	var sim := GridModel.new()
	sim.width = src.width
	sim.height = src.height
	for item: Dictionary in src.get_items():
		if int(item.get("uid", -1)) == uid:
			continue
		sim.add_item(item)
	var old_size: Vector2i = LootCatalog.item_size(String(moving.get("def_id", "")), bool(moving.get("rotated", false)))
	var pocket := Rect2i(int(moving.get("x", 0)), int(moving.get("y", 0)), old_size.x, old_size.y)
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
		var b_size: Vector2i = LootCatalog.item_size(b_def, b_rotated)
		if b_size.x <= 0 or b_size.y <= 0:
			return {}
		var spot: Vector2i = _find_spot_in_region(sim, b_def, b_rotated, pocket)
		var use_rotated: bool = b_rotated
		if spot.x < 0:
			spot = _find_spot_in_region(sim, b_def, not b_rotated, pocket)
			use_rotated = not b_rotated
		if spot.x < 0:
			spot = find_free_spot(sim, b_def, -1, b_rotated)
			use_rotated = b_rotated
		if spot.x < 0:
			spot = find_free_spot(sim, b_def, -1, not b_rotated)
			use_rotated = not b_rotated
		if spot.x < 0:
			return {}
		sim.add_item({"uid": b_uid, "def_id": b_def, "x": spot.x, "y": spot.y, "rotated": use_rotated})
		placements.append({"uid": b_uid, "def_id": b_def, "x": spot.x, "y": spot.y, "rotated": use_rotated})
	return {"kind": "swap", "to": Vector2i(x, y), "placements": placements}


## 把 plan_drop_between 的结果应用到两个真实网格：src 的 uid 落到 dst 的 plan.to，dst 里被压到的物品搬进 src。
## plan 为空 / uid 不在 src → 什么都不做并返回 false。
func apply_drop_between(src: GridModel, dst: GridModel, uid: int, def_id: String, rotated: bool, plan: Dictionary) -> bool:
	if src == null or dst == null or plan.is_empty():
		return false
	var to: Vector2i = plan.get("to", Vector2i(-1, -1))
	if to.x < 0 or to.y < 0:
		return false
	if src.item_by_uid(uid).is_empty():
		return false
	src.remove_by_uid(uid)
	if String(plan.get("kind", "")) == "swap":
		var placements_raw: Variant = plan.get("placements", [])
		if placements_raw is Array:
			for raw: Variant in placements_raw:
				if not (raw is Dictionary):
					continue
				var p: Dictionary = raw
				var b_uid: int = int(p.get("uid", -1))
				var b_def: String = String(p.get("def_id", ""))
				dst.remove_by_uid(b_uid)
				src.add_item({
					"uid": b_uid,
					"def_id": b_def,
					"x": int(p.get("x", 0)),
					"y": int(p.get("y", 0)),
					"rotated": bool(p.get("rotated", false)),
				})
	dst.add_item({"uid": uid, "def_id": def_id, "x": to.x, "y": to.y, "rotated": rotated})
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
