class_name MatchResolvedEvent
extends GxEvent
## 四消结算完成（连击里的每一步各发一次）：清掉了哪些格、每格旧色/新色、装备与能量变化。
## 规则写入在 MovePlayerCommand / BattleSystem；这个事件只描述「已经发生的事实」，
## 表现层收到后播消除动画与效果弹窗文字（纯表现，不改状态）。

var player_pos: Vector2i = Vector2i.ZERO
## 连击序号，从 1 开始（1 = 首次四消，2 = 自动连击第 2 步…）
var combo: int = 1
var main_color: String = ""
var equipped_color: String = ""
## {颜色: 该色被消除的色块数}（不含主角脚下格）
var color_counts: Dictionary = {}
## 被消除的所有格子（含主角脚下格）
var cleared_cells: Array[Vector2i] = []
## 被消除的色块数（不含主角脚下格）
var cleared_tiles: int = 0
var energy_gained: int = 0
var energy_after: int = 0
## {Vector2i 格: 颜色字符串} 消除前 / 重刷后的颜色（用于回放动画）
var before_colors: Dictionary = {}
var after_colors: Dictionary = {}
