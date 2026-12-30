class_name VaultModel
extends GridModel
## 保险箱状态：独立于背包与副本快照的网格库存。
## 失败结算（FinishRaidCommand）会清空背包与装备槽，但不动保险箱，因此箱内物品天然保留。
## 规格由驻地工坊「保险库」等级决定（VaultCatalog）；只升不降，已有物品坐标保持不动。

var level := 1


func _init() -> void:
	apply_level(1)


## 按工坊等级同步网格尺寸；只有尺寸真的变化时才 bump revision。
func apply_level(value: int) -> void:
	level = clampi(value, 1, VaultCatalog.SIZES.size())
	var size_cells: Vector2i = VaultCatalog.size_of(level)
	if width == size_cells.x and height == size_cells.y:
		return
	width = size_cells.x
	height = size_cells.y
	_bump()
