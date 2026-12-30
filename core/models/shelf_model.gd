class_name ShelfModel
extends GridModel
## 货架：独立于安全仓库的额外储存。大厅柜台只展示这一格；失败结算不清空。

const SIZE := Vector2i(16, 5)


func _init() -> void:
	width = SIZE.x
	height = SIZE.y
