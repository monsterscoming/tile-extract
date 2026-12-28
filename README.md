# TileExtract（Godot 4.4+）

回合制三消搜打撤 demo，基于 `game-template` 骨架（架构见 [`ARCHITECTURE.md`](ARCHITECTURE.md)，
项目规则见 [`agent.md`](agent.md)，通用规则见 [`addons/gd-common/agent.md`](addons/gd-common/agent.md)）。

设计文档在 `docs/design/`：

| 文件 | 内容 |
|---|---|
| `docs/design/rulebook.md` | 规则书（v0.6）：回合结构、数值公式、回合上限、搜刮与品质 |
| `docs/design/demo_core_mechanics.md` | Godot Demo 核心机制清单（M01–M11、占位数值表、里程碑） |
| `docs/design/reference_chivalware_teardown.md` | 机制参考拆解（Chivalware） |
| `docs/design/feasibility_v0.1.md` | 立项可行性评估（历史） |

---

## 当前进度（v0.2：搜刮 / 背包 / 仓库）

已实现并在 Godot 4.7 实跑通过（门禁 14/14 套件）：

- **搜刮（多容器 · 各自独立格子）**：场景里摆了 5 个容器占位（普通箱/军用箱/精密箱/加密箱/首领箱，各 2/4/6/8/10 回合）。点某个容器 → **先转圈**（搜索环外圈旋转，`SearchTimer` 默认 0.45 秒自动推进 1 回合）→ **转完才显示该容器的战利品格**（6×4 网格：物品按真实占格摆放，和背包/仓库同一套逻辑；**拿完东西后仍显示空网格**，只把标题改成「已全部取走」）；没点容器时搜索区什么都不显示。容器里的物品 **双击才进背包**，或直接拖到背包格子上放下。
- **已搜完的容器**：再次打开只切到它的列表，**不消耗回合、不重新搜索、不重骰**；进度/列表/是否搜完都按容器分别记账。重置后容器注册保留、全部回到「未搜索」。
- **容器占位场景**：`scenes/ui/container_slot.tscn`（`ContainerSlot`），导出 `container_id`（对应哪个槽位）、`tier`（白/绿/蓝/紫/金：改它就改搜索回合数与掉落表）、`display_name`（留空用档位表名）、`icon`（换图）。在 `scenes/main.tscn` 的 `ContainersFlow` 里直接增删/改属性即可。
- **三个网格同一套逻辑**：背包、仓库、容器战利品格都是 `GridModel`（6×4）+ `InventorySystem`（fits / find_free_spot / auto_place / 旋转 / 占格统计）+ `GridGridView`（同一个脚本画格子、算命中）。21 件物品占格 1×1 ~ 3×4，支持旋转。
- **背包 6×4**：拖拽移动，拖拽中按 **R** 旋转；**拖到别的物品上 = 交换位置**（一件或多件都行：大物件可以盖住几个小物件，自己落到落点，被压到的全部搬进自己原来的空间——优先塞回原矩形、塞不下再用盘面空位；**空间不够就整个拒绝**）；越界落点会被拒绝。
- **仓库 6×4**：把背包物品**拖到仓库格子**即存入；把仓库物品**拖到背包格子**即取出（同样可 R 旋转）；**仓库内部也能像背包一样自由拖动摆放**（拖拽 + R 旋转 + 覆盖交换，规则与背包完全相同）；放不下就留在原处。「全部存入仓库」一键存入并提示放不下的件数。
- **拖拽是自己驱动的**（不用引擎内置拖放预览）：残影节点每帧对齐鼠标；抓取点记录的是**像素级的相对位置**（0~1），所以抓起来时和原位置完全重合（不跳），拖动时鼠标下的那一点始终不变（不吸角、不抖），按 R 旋转时抓取点跟着物品一起转；松手按落点发 Command。容器里的物品**双击**才自动进背包（单击不动作）。
- **三个独立的弹窗/窗口**（各自一块面板，在 `scenes/main.tscn` 里用绝对锚点摆位，编辑器里各自拖位置）：
  - `ContainerPopup`：点容器才出现；转圈时显示 `SearchRing`，转完显示 `LootGrid`（拿空也保留空网格）；不点容器时整块隐藏。
  - `BackpackWindow`：背包网格 + 统计 + 全部存入按钮。
  - `StashWindow`：仓库网格。
  容器格子和背包**不在同一个面板里**，是各自独立的界面。三个网格节点都是 `GridGridView`，导出 `source / grid_width / grid_height / cell_size / padding / accept_drop / accept_sources` 可在编辑器里调；`ContainersPanel` 放容器占位与状态文字。
- **图标预留**：物品图标 32×32 PNG，约定 `res://assets/icons/items/<def_id>.png`（`LootCatalog.icon_path()`）；容器占位图标 48×48 PNG 在 `assets/icons/containers/<tier>.png`（也可在场景里直接换 `icon` 属性）。换图标覆盖同名 PNG 即可，缺图自动回落为品质色方块。
- **回合**：每推进 1 格搜索 = 1 回合，与规则书口径一致（每步都花回合）。

### 战斗演示（D1 · `scenes/battle.tscn`，从仓库界面右上角「去战斗演示」进入）

12×8 棋盘（`#` 墙 / 地板 / 蓝橙紫充能格）+ 同步回合 + 敌人意图 + 交锋窗口，按 `docs/design/demo_core_mechanics.md` 的 D1 范围实现：

- **回合**：你行动一次（方向键/WASD 走 1 格 或 J 攻击，各算 1 回合）→ 敌方阶段所有敌人按头顶意图行动 → 轮到你。玩家不行动世界静止。
- **三消充能**：踩到充能格且同色连通组 ≥3 → 装备该色武器、能量 +格数（上限 10）、该组原地随机重刷并保底有解；可消组在盘面上高亮。
- **三把武器**：蓝槽阔剑 ⚡3 · 35 伤 · 前方 3 格扇面；橙槽战锤 ⚡4 · 45 伤 · 前方 1 格；紫槽连弩 ⚡2 · 20 伤 · 直线 3 格（被墙截断）。攻击扣能量、算 1 回合；没装备/能量不足无效。
- **敌人意图**：近战兵（HP 80，十字 1 格 20 伤）与弩手（HP 55，直线 3 格 15 伤），都是每 2 个玩家行动攻击 1 次，其余行动朝玩家走 1 格；攻击前红区 + 伤害可见。
- **交锋窗口**：敌人每次攻击结算前 0.7 秒窗口，按方向键走 1 格（不耗回合、不触发三消）：走出红区＝完美闪避；留在/进入红区＝弹反（反弹 100% 该次伤害 + 攻击者硬直跳过下次行动）；不按就吃伤害；出手前已离开红区＝打空。
- **胜负**：清空敌人＝胜利；HP ≤ 0＝失败；「重置战斗」重开 /「返回仓库」回主界面（经 `BattleRequestedEvent` / `ReturnToMainEvent` 由 GameFlow 切场景）。
- 数据在 `core/data/battle_catalog.gd`（武器 / 敌人 / 关卡字符画），想换关卡改 `LEVELS` 即可。

尚未实现（下一步）：回合上限 T（严格时钟）、盾色敌人、战斗与搜刮/背包的打通（带出/失去）、存档。

---

## 快速开始

```bash
git submodule update --init --recursive      # 若尚未拉取 gd-common
godot --headless --path . --import           # 首次必须跑：生成全局类缓存
```

用 **Godot 4.4 或更高版本** 打开（4.4 / 4.5 / 4.6 / 4.7 均可），确认 **项目设置 → 插件 → gd-common** 已启用，F5 运行。

界面说明（主场景 `scenes/main.tscn`）：

1. 点左侧任一容器占位 → 下方**弹出容器弹窗**（独立面板）先**转圈**，自动每 0.45 秒推进 1 回合；转完圈后同一弹窗里换成**物品格子**（这个容器自己的战利品）。再点别的容器会切到那个容器的转圈/格子；不点容器时弹窗不出现。
2. 格子里**双击**物品 → 自动放进背包第一个空位（先试不旋转，再试旋转）；**从格子拖到背包格子上**也能直接放下（拖拽中按 R 旋转）。单击不会拾取。已搜完的容器再点直接显示它的格子、不扣回合。
3. 背包里**拖拽**物品移动，拖拽中按 **R** 旋转；**拖到别的物品上会互相交换位置**（大物件可以一次换多个小物件，被压到的搬进它腾出的空间，空间不够就拒绝）；越界落点会被拒绝。
4. 把背包物品**拖到右侧仓库格子**上 → 存入仓库（自动落位）；仓库里的物品可以**在仓库内自由拖动摆放**（拖拽 + R 旋转），也可以**拖到背包格子**取出（按落点放下、可按 R 旋转）；「全部存入仓库」一键存入。

---

## 目录

```text
addons/gd-common/           通用层（submodule，不写玩法）
core/
├── game_architecture.gd    GameArchitecture —— 注册中心，唯一实例
├── game_flow.gd            [autoload GameFlow] 流程状态机 + 换场景（当前只有 main 阶段）
├── data/loot_catalog.gd    数据表：物品 / 容器 / 品质色板
├── models/                 GridModel（通用 6×4 网格）· BackpackModel · StashModel · LootModel · BattleModel（战斗盘）
├── systems/                InventorySystem（摆放规则）· LootSystem（容器回合与掉落）· BattleSystem（连通组/射程/意图）
├── commands/               RegisterContainer / OpenContainer / SearchTurn / PickupLoot /
│                           MoveBackpackItem / MoveStashItem / StoreItem / TakeFromStash / ResetRun /
│                           SetupBattle / MovePlayer / Attack / ResolveEnemyAction / EnterBattle / ReturnToMain
├── queries/                BackpackSummaryQuery · CanPlaceQuery
└── events/                 SearchProgressedEvent · LootFoundEvent
scenes/
├── main.tscn + main.gd     仓库界面（GxControllerNode）
├── battle.tscn + battle.gd 战斗演示（GxControllerNode；输入/交锋窗口计时/await 敌方阶段）
└── ui/                     container_slot.tscn（容器占位场景）· grid_view.gd（GridGridView：三个网格共用）·
                            SearchRingView（转圈）· ItemDraw / ItemIcons · DragPayload / ItemGhost（拖拽残影）·
                            battle_board_view.gd（战斗棋盘绘制）
tests/                      项目层回归（test_loot_inventory · test_battle_logic）+ run_all.sh
scripts/verify.sh           提交前门禁（跑完三条通过标准）
visual/                     可复用画面风格模块（模板自带）
docs/design/                设计文档
```

---

## autoload

| 名字 | 来源 | 作用 |
|---|---|---|
| `EventBus` | gd-common | 跨 autoload 的轻量通知（字符串键，业务状态不用） |
| `SaveSystem` | gd-common | 存档读写机制（当前未接入） |
| `AudioManager` | gd-common | SFX / BGM / 环境音 |
| `UIManager` | gd-common | Control 模态面板栈 |
| `GameFlow` | 本项目 | 流程状态机与换场景 |

**不要新增第六个** —— 门槛见 `agent.md` 第 4.2 节。业务状态变化走类型化架构 Event，
`EventBus` 只用于跨 autoload 的轻量通知（`agent.md` 4.6）。

`GameArchitecture` 故意不是 autoload：全局可达的架构会让分层规则失效。

---

## 架构一眼看懂（以'搜满 → 拾取'为例）

```text
点「搜索 1 回合」→ scenes/main.gd ── send_command ─▶ SearchTurnCommand
                       （GxControllerNode）               │  扣 1 回合：LootModel.advance_search()
                                                         │  搜满：LootSystem.roll_def_ids() → LootModel.add_pending()
                                                         ▼
                                    SearchProgressedEvent / LootFoundEvent
                                                         │
                  ┌──────────────────────────────────────┴───────────────┐
                  ▼                                                      ▼
           main.gd（register_event → 日志）                    其他订阅者
      bind(LootModel.revision) → _refresh() 重画进度环 / 列表 / 背包
点「搜到的物品」→ main.gd ── send_query(CanPlaceQuery)?? 实际先查 InventorySystem.find_free_spot
               └─ send_command(PickupLootCommand) → InventorySystem.auto_place() → BackpackModel
```

表现层只做四件事：`get_model / get_system`、`bind`、`register_event`、`send_command / send_query`。
视图形状（`BackpackView` / `SearchRingView`）只负责画和把点击信号抛上来。
护栏与流程规则见 `agent.md` 4.7 / 4.8。

---

## 加一个新功能（照现有代码改）

| 想看什么 | 看哪个文件 |
|---|---|
| 架构注册 | `core/game_architecture.gd` |
| 数据表 | `core/data/loot_catalog.gd` |
| Model（状态 + revision 绑定） | `core/models/backpack_model.gd` |
| System（规则） | `core/systems/inventory_system.gd` |
| Command（唯一写入路径） | `core/commands/search_turn_command.gd` |
| Query（只读答案） | `core/queries/backpack_summary_query.gd` |
| Event（已发生的事实） | `core/events/loot_found_event.gd` |
| 表现层接法 | `scenes/main.gd` |
| 视图组件（纯绘制） | `scenes/ui/backpack_view.gd` |
| 流程状态机 | `core/game_flow.gd` |
| 项目层测试写法 | `tests/test_loot_inventory.gd` |

新增 Model / System 必须注册进 `GameArchitecture._on_register()`，否则 `get_model()` 返回 `null`。

---

## 验证

```bash
bash scripts/verify.sh                           # 一条命令跑完三条通过标准
```

门禁自动执行 `--import` → `--quit`（0 ERROR / 0 泄漏）→ 磁盘上所有 `test_*.gd` 套件
（每个都要打印 `all passed`，项目层套件另需 0 泄漏），最后打印 `GATE: PASSED`。
新增测试会自动纳入，无需改脚本。

Windows 下设置 `GODOT` 后用 Git Bash 执行：

```powershell
$env:GODOT = 'D:\SoftWare\Godot\Godot_v4.7-stable_win64_console.exe'
& 'C:\Program Files\Git\bin\bash.exe' scripts/verify.sh
```

单独跑某一层：

```bash
godot --headless --path . --import               # 全新 clone 必须先跑这步
bash addons/gd-common/tests/run_all.sh           # 共享库 12 个套件
bash tests/run_all.sh                            # 项目层 2 个套件
```

当前状态（Godot 4.7 stable）：启动 0 错误 0 泄漏，14/14 套件通过，项目层 0 泄漏。
`test_visual_style` 的查重用例会故意触发一条重复实例 warning，属预期输出。

---

## 更新共享库

```bash
git -C addons/gd-common pull origin main
git add addons/gd-common
git commit -m "chore: bump gd-common"
godot --headless --path . --quit
```

submodule 指针是一次提交。忘记 `git add addons/gd-common`，别人 clone 到的还是旧版本。
