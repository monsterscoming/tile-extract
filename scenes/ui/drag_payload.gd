class_name DragPayload
extends RefCounted
## 一次拖拽的载荷：从哪来（backpack / stash / loot）、谁、光标在物品里的相对位置、拖拽中是否旋转。
## grab_frac 是 0~1 的相对坐标（按物品当前朝向的像素外框算），所以残影始终以"抓的那一点"对着鼠标，
## 抓起来不跳、拖着不抖；旋转 90° 时这个点也跟着转过去。

var source: String = ""
var uid: int = -1
var def_id: String = ""
var rotated: bool = false
## 光标在物品里的相对位置（0~1）
var grab_frac: Vector2 = Vector2.ZERO
## 抓取时来源网格的格宽（残影按这个像素尺寸画，和原格子一样大）
var cell_px: float = 48.0


func _init(p_source: String = "", p_uid: int = -1, p_def_id: String = "", p_rotated: bool = false, p_grab_frac: Vector2 = Vector2.ZERO, p_cell_px: float = 48.0) -> void:
	source = p_source
	uid = p_uid
	def_id = p_def_id
	rotated = p_rotated
	grab_frac = p_grab_frac
	cell_px = p_cell_px


## 顺时针旋转 90°：朝向翻转，抓取点按像素外框一起转（旧的 (fx,fy) → (1-fy, fx)）。
func rotate_cw() -> void:
	rotated = not rotated
	grab_frac = Vector2(1.0 - grab_frac.y, grab_frac.x)
