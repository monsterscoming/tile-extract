class_name MatchResolvedEvent
extends GxEvent
## 四消结算完成（连击里的每一步各发一次）：清掉了哪些格、每格旧色/新色、引力滑落了哪些色块、装备与能量变化。
## 规则写入在 MovePlayerCommand / BattleSystem；这个事件只描述「已经发生的事实」，
## 表现层收到后播消除/滑落动画与效果弹窗文字（纯表现，不改状态）。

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
## {Vector2i 格: 颜色字符串} 消除前 / 结算（消除 + 引力滑落）后的颜色；空白格为空字符串。
## 覆盖所有被清格与因引力移动的格子，用于回放动画。
var before_colors: Dictionary = {}
var after_colors: Dictionary = {}
## 引力滑落的色块去向：[{from: Vector2i 原格, to: Vector2i 落点, color: String}]，
## 表现层据此把 to 格的新色块从 from 位置滑过来（没有引力墙或没滑动时为空）。
var moves: Array[Dictionary] = []
## 这一步被清掉的污染（惩罚）色块位置（这些格子不给能量，并给玩家挂上负面状态）。
var penalty_cells: Array[Vector2i] = []
## 这一步被清掉、因而原地开门的传送门色块位置。
var portal_cells: Array[Vector2i] = []
## 这一步实际挂上的负面状态回合数：{状态 id: 本次新增回合}（例如 {"drag": 2}）。
var status_added: Dictionary = {}
