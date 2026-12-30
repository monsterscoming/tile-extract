class_name StashModel
extends GridModel
## 仓库状态：初始 6×12（72 格）网格库存，与背包共用同一套 GridModel + InventorySystem 规则（占格、旋转、拖拽）。
## 规格由驻地工坊「库房」等级决定（size_for_level）：初始 6×12，每升一级 +2 行（84 / 96 / 108 格）。

const INITIAL_HEIGHT := 12


func _init() -> void:
	width = GridModel.DEFAULT_WIDTH
	height = INITIAL_HEIGHT


## 库房等级（1..MAX_LEVEL）对应的仓库规格：初始 6×12，每升一级 +2 行。
static func size_for_level(level: int) -> Vector2i:
	return Vector2i(GridModel.DEFAULT_WIDTH, INITIAL_HEIGHT + 2 * maxi(level - 1, 0))
