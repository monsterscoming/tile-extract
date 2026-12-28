class_name StashDropZone
extends PanelContainer
## 仓库面板的空白处：接受「背包物品」拖进来（= 存入仓库）。仓库行由 StashItemRow 单独处理。

signal stash_drop_requested(payload: DragPayload)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is DragPayload and (data as DragPayload).source == "backpack"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if data is DragPayload:
		stash_drop_requested.emit(data as DragPayload)
