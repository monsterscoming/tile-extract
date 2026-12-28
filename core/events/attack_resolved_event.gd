class_name AttackResolvedEvent
extends GxEvent
## 一次攻击（玩家武器 / 范围道具 / 弹反）结算完成：攻击者位置、朝向、武器色、命中格与每个目标的结果。
## 规则写入在 AttackCommand / UseConsumableCommand / ResolveEnemyActionCommand；
## 这个事件只描述「已经发生的事实」，表现层收到后播突进/刀光/命中爆点与伤害弹窗文字（纯表现，不改状态）。

var attacker_pos: Vector2i = Vector2i.ZERO
var facing: Vector2i = Vector2i(1, 0)
## 武器槽位色（"blue"/"orange"/"purple"）；道具/弹反等非武器攻击留空，表现层用默认火光色。
var weapon_color: String = ""
## 招式名（武器名 / 道具名 / "弹反"）
var label: String = ""
## 本次攻击覆盖的命中格（按武器形态算出的全部格，没打中人也用于画挥砍范围）
var hit_cells: Array[Vector2i] = []
## 命中目标列表：每项 {enemy_id: int, cell: Vector2i, damage: int, killed: bool}
var targets: Array[Dictionary] = []
## 完全没打到任何目标（挥空）
var whiff: bool = false
