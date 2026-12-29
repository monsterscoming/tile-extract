class_name VaultCatalog
extends RefCounted
## 保险箱规格表：2 / 4 / 6 / 9 格 = 1×2 / 2×2 / 2×3 / 3×3，
## 与驻地工坊「保险库」1–4 级（绿 / 蓝 / 紫 / 金阶）一一对应；只升不降。
const SIZES: Array[Vector2i] = [Vector2i(1, 2), Vector2i(2, 2), Vector2i(2, 3), Vector2i(3, 3)]


static func size_of(level: int) -> Vector2i:
	return SIZES[clampi(level - 1, 0, SIZES.size() - 1)]


static func cells_of(level: int) -> int:
	var size_cells: Vector2i = size_of(level)
	return size_cells.x * size_cells.y


## 形如「1×2（2 格 · 绿阶）」的规格名（HUD / 总结 / 工坊文案共用）。
static func name_of(level: int) -> String:
	var size_cells: Vector2i = size_of(level)
	return "%d×%d（%d 格 · %s）" % [size_cells.x, size_cells.y, size_cells.x * size_cells.y, OperationsCatalog.rank_name(level)]
