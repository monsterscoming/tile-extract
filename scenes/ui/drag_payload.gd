class_name DragPayload
extends RefCounted
## 一次拖拽的载荷：从哪来（backpack / stash）、谁、抓在物品的第几格、拖拽中是否旋转。
## 由 _get_drag_data 创建，拖拽残影（ItemGhost）在按 R 时直接改它的 rotated / offset，
## _drop_data 读同一份对象（引用共享）。

var source: String = ""
var uid: int = -1
var def_id: String = ""
var rotated: bool = false
## 光标按在物品的第几格（以当前朝向的格子坐标计）
var offset: Vector2i = Vector2i.ZERO


func _init(p_source: String = "", p_uid: int = -1, p_def_id: String = "", p_rotated: bool = false, p_offset: Vector2i = Vector2i.ZERO) -> void:
	source = p_source
	uid = p_uid
	def_id = p_def_id
	rotated = p_rotated
	offset = p_offset


## 顺时针旋转 90°：朝向翻转，同时把"抓在第几格"一起转过去，保证光标下的那块不变。
func rotate_cw() -> void:
	var old_size: Vector2i = LootCatalog.item_size(def_id, rotated)
	rotated = not rotated
	offset = Vector2i(old_size.y - 1 - offset.y, offset.x)
