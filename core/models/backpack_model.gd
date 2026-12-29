class_name BackpackModel
extends GridModel
## 背包状态：默认 6×4 网格库存；尺寸由装备槽「背包」档位决定（FieldKit.PACK_SIZES）。
## 占格 / 旋转 / 摆放规则与仓库、容器战利品格完全一致（都在 GridModel + InventorySystem）。


## 按背包档位改网格尺寸（只改宽高，物品位置由换背包命令重排后写入）。
func apply_pack(pack: int) -> void:
	var size_cells: Vector2i = FieldKit.pack_size(pack)
	if width == size_cells.x and height == size_cells.y:
		return
	width = size_cells.x
	height = size_cells.y
	_bump()
