# v1.0 世界层扩展设计说明：特殊地形 · 嵌套副本 · 大厅交互 / 改名 / 状态牌

> 状态：**已落地**（规则正文已并入 `docs/design/rulebook.md` v1.0 §1.9–§1.11、§3、§6、§7；实现与测试见文末「落地清单」）。
> 来源：用户五项指示（2026-12-29）＋四项设计方向确认：地形＝**代价通行**；副本＝**独立限时副本**；大厅导航＝**保持现状，只修交互**；改名＝**全套废土风**。

## 0. 一句话

这一版不新增第二套时钟（副本除外、且由用户拍板），而是把**「棋盘上多几样要算的东西」**做成决策：地形给走位定价，副本入口给贪心定价，名字与颜色等级给整备界面去重。

## 1. 特殊地形（代价通行）

**Fun hypothesis**：让"这一步走哪里"在原有四消 / 敌人 / 机关之外再多一层可计算的小账——水让你算绕路，沼泽让你算先后，岩浆让你算地形本身。

| 地形 | 决策问题 | 规则 | 为什么这样定价 |
|---|---|---|---|
| 水域 `~` | 「为了抄近路涉水多花 1 回合值不值？」 | 踏入水域格那一步 +1 回合（与滞重叠加） | 走位本身就是回合货币：+1 回合 ≈ 一步路的价，绕路 2 步以上就不划算；与滞重共用同一笔加价口径，便于心算 |
| 沼泽 `%` | 「现在踩进去，接下来 2 步都会被拖慢 1 回合，顺序换不换？」 | 踩上挂「滞重」2 回合（复用污染色块同一状态、上限 6） | 不新增状态、不新增 UI：HUD 已有的「· 滞重 N」直接可见；惩罚延后生效，制造"先办急事再走泥地"的排序决策 |
| 岩浆 `L` | 「这条路被封了，绕哪边？」 | 不可走（登记为题名墙：挡路 / 射线 / 红区 / 四消连线 / 引力滑落） | 不给新伤害系统，避免与 HP / 医疗站抢语义；作为地形硬边界使用，可读性最高 |

**设计纪律对照**：不写"水域只是贴图"；不引入新状态表（沼泽直接挂 `drag`）；借步免回合所以不吃涉水税（规则书 §1.9 写明）；敌人不受地形加价（单一回合制下敌人没有时钟）。

## 2. 嵌套副本（独立限时副本）

**Fun hypothesis**：主图上有一扇「花 1 回合买的小保险箱」——进去是一段独立倒计时的小关卡，拿够就走；贪一点就会「被困在副本里」。

**为什么选独立限时（用户拍板，破例记录）**：主图时钟冻结 + 副本自己的 `turn_limit`，让副本成为一段**结构独立**的遭遇（可以给固定的敌人编成 / 箱子 / 地形，不污染主图 `T`）。代价是打破 v0.3「单一货币＝回合」——已记入规则书 §7 #9 为已确认裁定；主图平衡公式不动。

**规则要点**（正文见规则书 §1.10）：

- 入口：`RaidRoom.sub_portals: {入口格: 子关卡资源路径}`，主图点位上站住按 E；HUD 相邻 / 站上都提示；棋盘紫色「入」拱环 token。
- 进门：主图 +1 回合（不推进主图敌方阶段）；拍主图完整快照（战斗盘 + 容器）；切子关卡（`turn=0`、自己的 `turn_limit` 与返回信标 `exit_cell`）。
- 出门：站在子关卡返回信标按 E；副本 +1 回合后恢复主图快照（地图 / 敌人 / 宝箱与容器进度 / 探索 / 机关 / 补给站 / 门 / 延时罐 / 回合 / 负面状态）；**带出来的**只有玩家当前血量 / 能量 / 当前武器 / 背包；补给栏按背包剪枝。
- 失败：副本里倒下或副本时限耗尽 → 整局失败（cause「副本超时」）；回主图时主图已耗尽 → 「撤离超时」；副本内 F 撤离无效。
- 只支持一层嵌套（子关卡不能再带 `sub_portals`），避免递归快照。
- 档位：`sunk_hold.tres`「沉降货舱」14×10、时限 26、返回拍数 1、延时罐 1、2 个敌人、绿 / 白箱各 1、三种新地形各一片；沉雾 (6,21) 与潮汐 (7,28) 两个入口。

**系统交互矩阵摘要**

| 交互 | 定性 | 备注 |
|---|---|---|
| 副本 × LootModel 容器 | intended | 主图容器进快照、副本容器重新分配 id，返回整体替换；`_next_uid` 不回退（防副本新物品与后续 uid 撞车） |
| 副本 × 补给栏 / 背包 | intended | 共用 BackpackModel；回主图剪掉副本里用掉的补给 |
| 副本 × 任务结算 | intended | 只有回主图撤离才发 `RaidFinishedEvent`；`selected_room` 始终主图 |
| 副本 × 清场奖励 | acceptable | 副本内全灭不是胜利，需回主图撤离 |

## 3. 大厅顶栏页签交互修复（保持现状）

**现象**：在「委托板 / 驻地工坊」页点击顶栏四个页签或「菜单 Esc」没有反应。
**根因**：`OperationsPanel._rebuild()` 里 `_body = Control.new()` 全屏且 `mouse_filter` 默认 STOP，压在顶栏之上把真实鼠标事件吃掉了（此前测试只用 `pressed.emit()` 程序触发，没测真实点击）。
**修复**：`_body.mouse_filter = MOUSE_FILTER_IGNORE`（子节点按钮 / 面板照常响应）；布局与页签保持原样。回归：`tests/test_operations.gd` 用真实 `InputEventMouseButton` 点击四个页签互相切换。

## 4. 改名去三角洲化 + 颜色等级

| 旧（三角洲同名） | 新 |
|---|---|
| 部门 / 指挥部 / 勘探部 / 后勤部 | 委托板 / 调度所 / 勘探组 / 补给组 |
| 特勤处 | 驻地工坊 |
| 仓储中心 / 训练中心 / 能源工作台 | 库房 / 体能房 / 供能台 |
| 外勤干员 | 外勤员 |
| 设施 `LV.01–04` | 绿阶 / 蓝阶 / 紫阶 / 金阶（取物品品质同一套色板） |

**为什么用颜色等级**：物品 / 容器已有白→绿→蓝→紫→金→红一套品质色，设施再造一套数字刻度就是第二把尺子；改成同色板四阶后，卡片右上角阶名按阶染色、下一阶写「下一阶 蓝阶：…」、升级确认写「等级 绿阶 → 蓝阶」，示意图等级条也用四色阶点。
**边界**：`据点信用` 保留；Notion 侧旧表分组文案未同步（留在待办）。

## 5. 主角状态条与小兵统一 + 移除左下 HUD

- 主角 token 上下两条状态牌改成与小兵血条同款：26×8 黑描边 + 深槽 + 单色浮雕填充 + 居中 3×5 数字（`PixelUI.draw_player_plate`）。生命按比例走绿→琥珀→红（濒危外描边呼吸）；能量取当前武器色，只显示当前值（满格即上限，与小兵只显示当前生命一致）。
- 玩家配色原色偏亮、白字压不住，绘制时整体压暗一档做底（小兵用红色威胁色天然够对比，不压）。
- 移除左下 `HudVitals` 面板（生命 / 能量文字条）与 `VitalBar` 控件：信息只在主角 token 的状态牌上，打开 M 地图时仍有 Atlas 详细读数。
- 顺带去掉旧的 `draw_hp_plate` / `draw_energy_plate` 分段宝石切片函数。

## 6. 失败信号（试玩前写死，全部 `[PLACEHOLDER]`）

| 观测量 | 红灯 | 说明 |
|---|---|---|
| 因地形多烧回合 ÷ `T` | 中位 >10% 或 <1% | 太痛 / 只是贴图 |
| 地形后果辨识率 | <70% | 「水 / 沼 / 岩」说不清 |
| 见到副本入口后进入率 | <25% | 不值 1 回合门票或入口不显眼 |
| 副本超时失败占比（进入的局） | >10% | 时限太紧 / 返回点提示不够 |
| 副本带出价值 ÷ 主图物资价值 | <15% | 副本奖励不值 |

## 7. Tuning levers

| 想调什么 | 位置 |
|---|---|
| 地形位置 / 数量 | 三张图 `.tres` 的 `terrain` 字符 `~ % L`（工作台画笔） |
| ~~水域加价几回合~~（v1.3 起水域改为不可走，见 `v1_3_elements_weather_design.md`；当前调冰面拍数 `TerrainCatalog.ICE_TURNS`） | ~~`BattleSystem.terrain_move_tax`~~（已删） |
| 沼泽挂滞重几层 | `BattleModel.set_player_pos` 里 `PENALTY_STATUS_TURNS`（与污染共用 2） |
| 副本入口位置 / 目标 | `RaidRoom.sub_portals`（工作台「副本门」+ 副本路径框） |
| 副本地图内容 / 时限 | `core/data/sunk_hold.tres`（`turn_limit` 26、`exit_turns` 1、`turn_pickups` 1、points） |
| 设施颜色等级 | `OperationsCatalog.RANKS`（当前 4 档，对应 `MAX_LEVEL=4`） |
| 状态牌尺寸 / 配色 | `PixelUI.draw_player_plate`、`_draw_player_status` |

## 8. 落地清单

| 层 | 文件 |
|---|---|
| 数据 | `core/data/terrain_catalog.gd`（新）、`core/data/sunk_hold.tres`（新）、`core/data/raid_room.gd`（`TERRAIN_SYMBOLS`、`WALL_SYMBOLS` 含 `L`、`sub_portals`、校验）、`core/utilities/room_library.gd`（`load_path`、`sub_portals` 读写）、三图 `.tres`（地形 + 入口） |
| 模型 / 规则 | `core/models/battle_model.gd`（`_terrain`、岩浆登记墙、沼泽挂滞重、`sub_portals`、`active_room`、`_sub_active/_sub_return`、`capture/restore_raid_snapshot`、`configure_sub_room`、`carry_player_state`、`prune_loadout`）、`core/models/loot_model.gd`（容器快照 / 恢复）、`core/systems/battle_system.gd`（`build_tiles`、`spawn_units`、~~`terrain_move_tax`~~ v1.3 删、`blocks_walk`、引力滑落跳过地形） |
| 命令 | `core/commands/enter_sub_room_command.gd`（新）、`exit_sub_room_command.gd`（新）、`setup_battle_command.gd`（复用 `build_tiles/spawn_units`、`clear_sub_context`）、`move_player_command.gd`（涉水 / 沼泽日志）、`resolve_enemy_action_command.gd`（借步沼泽）、`advance_raid_command.gd`（副本内禁撤离）、`finish_raid_command.gd`（「副本超时」） |
| 表现 / 编辑器 | `scenes/battle.gd`（E 分流、HUD 提示、横幅、`active_room` 同步、F 禁用）、`scenes/ui/battle_board_view.gd`（地形绘制、副本入口 token、返回信标 E 徽章、主角状态牌）、`scenes/ui/pixel_ui.gd`（`draw_player_plate`）、`scenes/ui/field_chart.gd`（地形色、入口 / 延时罐 pin）、`scenes/main.gd` + `main.tscn` + `scenes/ui/operations_panel.gd`（改名、颜色等级、`_body` 鼠标过滤）、`scenes/ui/level_workshop.gd`、`addons/raid_painter/plugin.gd`、`scenes/battle.tscn`（删 `HudVitals`）、删 `scenes/ui/vital_bar.gd` |
| 测试 / 门禁 | `tests/test_terrain.gd`（新）、`tests/test_subroom.gd`（新）、`tests/test_operations.gd`（改名 / 颜色等级 / 真实鼠标点击）、`tests/run_all.sh`；门禁 25 套件全绿 |
| 文档 | `docs/design/rulebook.md` v1.0、`docs/design/world_v1_design.md`（本文）、`ARCHITECTURE.md`、`README.md`、`EDITOR.md` |

未做 / 待办：Notion 数值表与新命名同步（任务 / 设施 / 分组文案 + 新地形与副本页）；多档位地形 / 多档位延时罐；副本内独立存档式持久化。
