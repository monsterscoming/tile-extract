# TileExtract · 回合制四消搜打撤

Godot 4 俯视角 2D 原型（**v0.6「第 06 勘探队」** · 引擎 Godot 4.7 / 4.4+ · 纯 GDScript，无第三方运行时依赖）。

> **一句话**：在 6×4 的背包里拼战利品，带三件常备装备进 8×6 ~ 128×96 的连续地图。走位就是攻击和充能——踩上色块凑够四消切武器，边躲敌人的红区意图和倒计时的场地机关，边把箱子里的东西塞进背包，最后走到撤离点读条带回仓库；倒下只丢本局新得的东西，仓库是安全的。

## 核心循环

大厅现在拆成四个入口：**开始游戏 / 仓库 / 部门 / 特勤处**。默认首页展示据点与干员、追踪任务和行动部署；原有装备拖拽与物品管理保留在仓库。子页面按 Esc 返回首页，首页按 Esc 打开菜单。「场景工坊」放在仓库页右下角。

部门包含主线、支线、一次性委托，共 6 个初始任务，支持接取、追踪、进度、前置解锁和单次领奖。只统计接取后的成功撤离，失败不增加进度；局内右上角显示当前目标，结算提示可交付任务。后续任务从 `core/data/operations_catalog.gd` 扩展。

特勤处有仓储、训练和能源三个设施，初始信用 1,200。成功撤离获得 150 信用，任务提供额外报酬。设施最多 4 级：仓库每级增加 12 格（24 → 60），训练每级增加 10 生命，能源每级增加 1 初始能量（受原能量上限约束）。升级确认会展示消耗与前后效果。**库存、任务与设施仍沿用会话内状态：返回标题保留，退出程序不保留；尚未接入持久化存档。**

```
整备大厅（三槽位装备 → 选图出击）
   ↓
进图：移动 / 攻击 / 用补给 / 搜索 各占一拍；踩上色块让横/竖直线凑满 4 个同色（主角万能格）→ 四消（消掉留空白格）→ 切武器 + 回能；引力墙把范围内同线色块向墙压紧；污染色块（`B/O/P`）不产能量并挂「滞重」，传送门色块（`1/2/3`）成对清开后互通传送
   ↓                                   ↑
结算：先机关、再敌人（意图提前亮红区，0.7 秒交锋窗口：方向键借步闪避 / 空格耗 1 能量弹反）
   ↓
搜刮：开容器转圈计数 → 6×4 战利品格 → 拖 / 双击塞进背包（回字形摆放或自动整理）
   ↓
撤离：踩信标按 F 读条（exit_turns 拍）或清场拿奖励 → 回大厅存入仓库
```

## 现在有什么

| 模块 | 内容 |
|---|---|
| 搜刮与背包 | 容器 / 6×4 背包 / 6×4 仓库三张同规则 48px 网格；R 旋转、压物交换、跨网格拖放交换、双击自动整理放入；每个容器独立记账 |
| 战前整备 | 主武器 / 护具 / 核心三个实体槽位（9 件装备），从仓库或背包拖入，错槽拒绝、同类交换；首发 9 件套只配发一次 |
| 同步回合战斗 | 有限三色块 + 主角万能格，四消切换同色武器并回能，消掉的格子留空白格不再刷新；引力墙（`v`/`^`/`<`/`>`，范围 10 格）把同线色块向墙压紧（左右都有墙时离哪边近往哪边、等距不动），引力后自然连击最多 4 段；**特殊色块**：污染 `B`/`O`/`P` 不产能量 + 挂负面状态「滞重」（之后每次移动额外耗 1 回合、2 次行动、叠到 6 封顶），传送门 `1`/`2`/`3` 清掉开门、成对连通后踩入传到对端；敌人分休眠/警觉与攻击意图，交锋窗口内可借步闪避（下次攻击 ×1.5）或站在红区按空格耗 1 能量弹反 |
| 地图与机关 | 3 张连续地图（沉雾矿谷 44×28、潮汐船坞 60×36、北岭中继站 12×8）；大地图探索迷雾（视野 9 格）；医疗站 / 蓄能站 / 电网；周期机关 地刺 / 蒸汽阀 / 放电线圈（倒计时预报、敌我通伤、倒下留死亡宝箱） |
| 撤离与结算 | 行动限与撤离读条，撤离点按 F 或清场拿奖励；失败 / 放弃只扣本局新得且仍在背包里的物品 |
| 关卡编辑器 | 游戏内「关卡编辑器」：新建 8×6 ~ 128×96、画地形与点位、区域名、撤销重做、校验、保存选用与导出 `.tres`（见 [EDITOR.md](EDITOR.md)） |
| 数值表 | Notion 11 张数值表（全局 / 武器 / 敌人 / 整备 / 物品 / 容器 / 消耗品 / 机关 / 关卡 / 特勤处任务 / 特勤处设施）作为调参入口，`tools/notion_sync/notion_tuning.py` 双向同步回 GDScript 数据表与 `.tres`（见 [docs/tuning/README.md](docs/tuning/README.md)） |
| 质量门禁 | `scripts/verify.sh`：headless 导入 → 启动 0 错误 0 泄漏 → 全部测试套件（当前 21 套，含 gd-common）；CI 同款见 `.github/workflows/verify.yml` |

## 怎么跑起来

```bash
git clone --recurse-submodules https://github.com/monsterscoming/tile-extract.git
cd tile-extract
godot --headless --path . --import     # 首次必须：生成全局类缓存
```

用 Godot 4.4+ 打开项目，确认 **项目设置 → 插件 → gd-common** 已启用，按 F5 从标题画面开始。操作与制图细节见 [EDITOR.md](EDITOR.md)，本项目规则见 [agent.md](agent.md)、通用层规则见 [addons/gd-common/agent.md](addons/gd-common/agent.md)，架构见 [ARCHITECTURE.md](ARCHITECTURE.md)。

提交前门禁：`GODOT=<Godot 可执行文件> bash scripts/verify.sh`（或 PATH 里有 `godot` 时直接 `bash scripts/verify.sh`）。

## 文档导航

| 文件 | 内容 |
|---|---|
| [EDITOR.md](EDITOR.md) | 当前版本操作手册：关卡编辑器、周期机关、键位与显示设置 |
| [ARCHITECTURE.md](ARCHITECTURE.md) | 分层架构、目录职责与改动约束 |
| [docs/tuning/README.md](docs/tuning/README.md) | 数值总表、评估派生列、Notion ↔ 项目双向同步 · Notion 页：<https://app.notion.com/p/4447db3aad2981e3abefd2fd6e12d5b4> |
| `docs/design/rulebook.md` | 规则书（v0.7）：回合结构、数值公式、回合上限、搜刮与品质、特殊色块（污染/传送门/滞重） |
| `docs/design/demo_core_mechanics.md` | Godot Demo 核心机制清单（M01–M11、占位数值表、里程碑） |
| `docs/design/reference_chivalware_teardown.md` | 机制参考拆解（Chivalware） |
| `docs/design/feasibility_v0.1.md` | 立项可行性评估（历史） |

## 项目状态与已知边界

- 原型 / 纵向切片阶段；全部数值仍是占位（`[PLACEHOLDER]`），没有经过试玩校准，改 Notion 表即可同步回项目试。
- 没有跨进程存档（个人偏好与自制关卡会存到 `user://`，背包与仓库不跨进程保存）。
- 下文保留从 v0.2 到 v0.6 的逐版本记录（含旧操作方式与历史实现），当前操作与规则以「当前版本 v0.6」和 [EDITOR.md](EDITOR.md) 为准。

---

## 当前版本 v0.6 · 第 06 勘探队

Godot 4.7，F5 进入游戏。完整操作与制图步骤见 [关卡与整备手册](EDITOR.md)。

- 大厅人物周围是核心、护甲、主武器三个实体槽，可从仓库或背包拖入，错槽拒绝，同类交换。人物面板底部有 4 格快捷补给栏（默认键 1-4，可在设置改键），按背包加入顺序显示带入战斗的消耗品。九件配发装备每次运行只初始化一次。
- 右上「关卡编辑器」可新建地图、载入副本、连画、撤销、验证、保存选用、导出 Godot 资源。两张大图加入地刺、放电线圈和蒸汽阀。倒计时 1 表示下一次有效行动结束时触发。
- 32×32 地块、单位与装备，默认整数放大两倍；默认全屏启动并铺满任意比例窗口（无左右黑边），标题和暂停可调整显示、音频、键位、战斗辅助。本机保存偏好和自制图，背包不跨进程保存。

## 历史版本 v0.5 · 多区探索与战前构筑

请先看 [编辑器操作手册](EDITOR.md)。Godot 4.7，F5 从大厅选图，F6 试跑 Board 上的 Room。默认沉雾矿谷，另有潮汐船坞、北岭中继站。复制 `core/data/basin.tres`，用画笔改点位和区域，加入 `scenes/main.tscn` 根节点的 `Maps` 即可选用。

- 大厅取消测试补给箱、物资重置和搜索区，保留双库存转移。武器、护具、核心有 27 种常备组合，四消仍在局内切换武器。
- 局内全幅棋盘，M 查看地图和状态，Esc 暂停、重开或离场。方向键撞敌，Shift + 方向原地攻击，E 搜箱，F 撤离。大图按区域探索，新增医疗站、蓄能站、电网和守望者。
- 支持 8×6 到 128×96 的单张连续地图。尚无跨进程存档、区域解锁技能树和人物纸娃娃换装。
- 回归入口为 `scripts/verify.sh`。保留历史版本记录以便追溯，旧版描述不适用于当前操作与地图上限。

## 历史版本 v0.4 · 雾线撤离

Godot 4.7，F5：标题 → 整备大厅 → 确认出击 → 搜打撤 → 结算回大厅。设计画布 1280×720，窗口等比缩放。

- 大厅五个容器、背包和仓库保留原拖拽交换。确认界面和实战使用同一个 `LoadoutQuery`。搜索计时在弹窗打开时不推进，Esc 只关闭最上层菜单。
- 选 `battle.tscn → Root/Board → Room`，检查器有点击式关卡画笔，支持撤销、重做；默认资源 `core/data/relay.tres`。改 `assets/art/field.tres` 换棋盘与物品贴图，改 `field_theme.tres` 换主题。音效在场景根节点配置。
- 默认行动限 55 回合。相邻按 E 自动搜索，多个箱子用 Tab 切换。抵达绿色信标，连续按 3 次 F 完成撤离，每次消耗一回合。清场后依然计时，清场奖励在成功撤离时发放。失败或放弃仅扣除本局新获得、仍在背包的物品；已消耗及留箱物品不返还。仓库安全。未实现跨进程存档、盾色敌人和多关卡选择。
- 项目测试增加 `test_raid`（规则边界）和 `test_field_flow`（标题起步到带物品撤回大厅的输入集成）。`scripts/verify.sh` 自动发现套件。

以下 v0.2、v0.3 为历史开发记录，原有 `demo_room` 无 Room 参数时的清场胜利行为只用于练习逻辑回归。当前操作、布局和规则以本节与编辑手册为准。

## 历史 v0.3：开始/暂停/设置菜单

已实现并在 Godot 4.7 实跑通过（门禁 16/16 套件）：

- **标题画面**（`scenes/start.tscn`，游戏启动场景）：开始游戏 / 设置 / 退出游戏。「开始游戏」发
  `RequestStartGameCommand` → `StartGameRequestedEvent`，由 `GameFlow` 判定切到仓库场景；
  「退出游戏」是纯引擎动作（`get_tree().quit()`），不走架构。
- **暂停菜单**：仓库（`main.tscn`）与战斗（`battle.tscn`）里 Esc（战斗里避开借步窗口期间）或
  点「菜单」按钮 → 弹出 `scenes/ui/pause_panel.tscn`（继续 / 设置 / 返回标题），用
  `UIManager.push_panel_node()` 压栈，不是新开场景。「返回标题」会先 `UIManager.clear()`
  清空面板栈再发 `ReturnToStartCommand`，避免面板残留跨场景。
- **设置面板**（`scenes/ui/settings_panel.tscn`）：当前只有主音量滑条，写入新增的
  `SettingsModel`（会话内状态，未接入存档，重启恢复默认 100%），并通过新增的
  `AudioBusUtility` 把线性音量应用到引擎 `Master` 总线。
- **界面主题**（`assets/art/field_theme.tres` + `assets/art/ui/*.png`）：v2「复古铆钉宝石风」，
  窗框/按钮/导航页签/进度条都是 9-slice 贴图皮肤（由 `tools/gen_ui_skin.py` 生成），
  Label/Button 的字色字号与变体（`Section` / `PanelTitle` / `Title` / `Caption` / `Muted` /
  `Accent` / `Eyebrow` / `Action` / `Nav` 等）统一在主题里定义；场景不再写颜色/字号 override。
  像素数字用 `scenes/ui/pixel_label.gd`（`PixelLabel`），HUD 生命/能量条用
  `scenes/ui/vital_bar.gd`（`VitalBar`），交互光标统一由 `scenes/ui/ui_cursor.gd` 设置。

## 搜刮 / 背包 / 仓库（v0.2）

- **搜刮（多容器 · 各自独立格子）**：场景里摆了 5 个容器占位（普通箱/军用箱/精密箱/加密箱/首领箱，各 2/4/6/8/10 回合）。点某个容器 → **先转圈**（搜索环外圈旋转，`SearchTimer` 默认 0.45 秒自动推进 1 回合）→ **转完才显示该容器的战利品格**（6×4 网格：物品按真实占格摆放，和背包/仓库同一套逻辑；**拿完东西后仍显示空网格**，只把标题改成「已全部取走」）；没点容器时搜索区什么都不显示。容器里的物品 **双击才进背包**（背包空格被切碎时会自动整理背包后放入），或直接拖到背包格子上放下；反过来，**背包物品也能拖进容器格子**（容器必须已搜完，按落点放下、拖拽中按 R 旋转；越界拒绝；**压到容器里已有物品就互相换位**——自己落进容器，被压到的搬回背包腾出的空间，放不下才整个拒绝）。
- **已搜完的容器**：再次打开只切到它的列表，**不消耗回合、不重新搜索、不重骰**；进度/列表/是否搜完都按容器分别记账。重置后容器注册保留、全部回到「未搜索」。
- **容器占位场景**：`scenes/ui/container_slot.tscn`（`ContainerSlot`），导出 `container_id`（对应哪个槽位）、`tier`（白/绿/蓝/紫/金：改它就改搜索回合数与掉落表）、`display_name`（留空用档位表名）、`icon`（换图）。在 `scenes/main.tscn` 的 `ContainersFlow` 里直接增删/改属性即可。
- **三个网格同一套逻辑**：背包、仓库、容器战利品格都是 `GridModel`（6×4）+ `InventorySystem`（fits / find_free_spot / auto_place / plan_repack 整理规划 / 旋转 / 占格统计）+ `GridGridView`（同一个脚本画格子、算命中）。21 件物品占格 1×1 ~ 3×4，支持旋转。
- **双击自动整理放入**：双击容器物品默认放进背包第一个空位；如果总空格够、但被切碎成不连续的小块导致放不下，`InventorySystem.plan_repack` 会用回溯把「现有物品 + 新物品」重新排一遍（可旋转，大件优先），有解就重排后放入（`PickupLootCommand` 应用）；确实没解（空格面积不够，或总空格够但几何上摆不下）就保持拒绝——背包和容器都不动。
- **背包 6×4**：拖拽移动，拖拽中按 **R** 旋转；**拖到别的物品上 = 交换位置**（一件或多件都行：大物件可以盖住几个小物件，自己落到落点，被压到的全部搬进自己原来的空间——优先塞回原矩形、塞不下再用盘面空位；**空间不够就整个拒绝**）；越界落点会被拒绝。
- **仓库 6×4**：把背包物品**拖到仓库格子**即存入（按落点放下，盖住仓库里已有物品 = 交换，被压到的搬回背包）；把仓库物品**拖到背包格子**即取出（同样按落点、可 R 旋转、盖住已有物品 = 交换）；**仓库内部也能像背包一样自由拖动摆放**（拖拽 + R 旋转 + 覆盖交换，规则与背包完全相同）；放不下就留在原处。「全部存入仓库」一键存入并提示放不下的件数。
- **跨网格拖放一律支持「重叠交换」**：背包 ↔ 仓库、背包 ↔ 容器、容器 ↔ 仓库、容器内部 都是同一套 `InventorySystem.plan_drop_between` 规则——自己落到目标格，被压到的一件或多件搬进自己原网格腾出的那块矩形（原朝向放不下会旋转 90° 试放，再不行找原网格其余空位）；两边都放得下才算成功，否则整个拒绝、两边都不动。`GridGridView.can_drop_cross` 让拖拽悬停时就能判定落点是否可交换。
- **拖拽是自己驱动的**（不用引擎内置拖放预览）：残影节点每帧对齐鼠标；抓取点记录的是**像素级的相对位置**（0~1），所以抓起来时和原位置完全重合（不跳），拖动时鼠标下的那一点始终不变（不吸角、不抖），按 R 旋转时抓取点跟着物品一起转；松手按落点发 Command。容器里的物品**双击**才自动进背包（单击不动作）。
- **三个独立的弹窗/窗口**（各自一块面板，在 `scenes/main.tscn` 里用绝对锚点摆位，编辑器里各自拖位置）：
  - `ContainerPopup`：点容器才出现；转圈时显示 `SearchRing`，转完显示 `LootGrid`（拿空也保留空网格）；不点容器时整块隐藏。
  - `BackpackWindow`：背包网格 + 统计 + 全部存入按钮。
  - `StashWindow`：仓库网格。
  容器格子和背包**不在同一个面板里**，是各自独立的界面。三个网格节点都是 `GridGridView`，导出 `source / grid_width / grid_height / cell_size / padding / accept_drop / accept_sources` 可在编辑器里调；**三个网格统一 `cell_size = 48`（6×4 → 300×204 像素）**，保证格子大小与拖拽手感一致（`tests/test_loot_inventory.gd` 有回归锁死）；`ContainersPanel` 放容器占位与状态文字。
- **图标预留**：物品图标 32×32 PNG，约定 `res://assets/icons/items/<def_id>.png`（`LootCatalog.icon_path()`）；容器占位图标 48×48 PNG 在 `assets/icons/containers/<tier>.png`（也可在场景里直接换 `icon` 属性）。换图标覆盖同名 PNG 即可，缺图自动回落为品质色方块。
- **回合**：每推进 1 格搜索 = 1 回合，与规则书口径一致（每步都花回合）。

### 战斗演示（D2 · `scenes/battle.tscn`，从仓库界面右上角「去战斗演示」进入）

12×8 色块盘（`#` 墙 / 引力墙 `v` `^` `<` `>` / 蓝橙紫三色块 / 污染色块 `B` `O` `P` / 传送门色块 `1` `2` `3` / 消除后留下的空白格，主角是万能格）+ 同步回合 + 敌人意图 + 交锋窗口（借步闪避 / 空格弹反）：

- **回合**：你行动一次（方向键/WASD 走 1 格，**朝相邻敌人走 = 自动转向该方向出手攻击** / 数字键 1-4 用补给 / E 打开身边死亡宝箱（搜索自动推进），各算 1 回合）→ 敌方阶段所有敌人按头顶意图行动 → 轮到你。玩家不行动世界静止。**没有单独的攻击键**：方向键只有"朝这个方向移动"一种意图，目标格是空位就移动、是敌人就转交 `AttackCommand(dir)`（`MovePlayerCommand` 内部判断；没装备/能量不足仍无效且不耗回合）。
- **四消（主角万能格）**：除墙外每格开局铺色块，**局内色块是有限的**：主角可以在任意非墙、无敌人的格子上走（空白格也能走）。主角所在格是万能格——走到某格后，**横排或竖列**只要经主角连成一条 4 个连续同色（主角 + 同色块 ≥ 3，如「左 2 橙 + 主角 + 右 1 橙」或「上 1 蓝 + 主角 + 下 2 蓝」）即触发四消；**只认直线，十字 / L 形拐弯不算**，异色、墙、引力墙、死亡宝箱、边界都会截断直线。效果：装备该色武器（覆盖旧的）、能量 + 被消色块数（不含主角格，上限 10）；被消色块 **+ 主角脚下那格**清掉后**原地留下空白格**（可走、无颜色、不参与四消、不带任何标记），**不再随机生成新色块**。
- **引力墙（`v` 向下 / `^` 向上 / `<` 向左 / `>` 向右）**：地形里的方向字符，本身是墙（挡路、挡射线、不参与四消）。每次四消清掉格子后做一次引力结算（`BattleSystem.settle_gravity`）：每面引力墙沿它正对的那条线（同列/同行）把**距离 ≤ `BattleSystem.GRAVITY_RANGE = 10` 格**的带颜色块朝墙压紧——像俄罗斯方块滑到底，空隙留在远离墙的一侧；贴墙移动后空出的远端由空白格顶上，绝不生成新彩块。同一行/列两侧都有引力墙时：**每个色块比较到两面墙的格距，离哪边近往哪边滑，距离相等（正中）不动**；墙、引力墙、死亡宝箱是滑落障碍，玩家/敌人/空白格不挡色块。
- **污染（惩罚）色块（`B` 蓝 / `O` 橙 / `P` 紫，v0.7）**：先是普通色块（颜色照常参与四消、随引力滑落），被四消清掉那格**不产能量**（能量只按普通色块数加，事件字段 `reward_tiles`），并给玩家挂负面状态 **「滞重」**（`BattleCatalog.STATUSES.drag`）：每清 1 格挂 `PENALTY_STATUS_TURNS = 2` 次行动，一次清多格叠加、封顶 `STATUS_MAX_TURNS = 6`；滞重期间**每次移动额外耗 1 回合**（`BattleSystem.move_turn_extra`，攻击/搜索/补给不加价，触发当拍也不加价），每次有效行动结算后 `tick_statuses()` −1，到期消失。HUD 武器名后追加「· 滞重 N」；清掉时浮字「污染」+ 横幅「污染色块 ×N 不给能量 · 滞重 +k 回合」。状态表一行一个负面状态，以后加新负面效果只需加行 + 在规则处读字段。
- **传送门色块（`1` 蓝 / `2` 橙 / `3` 紫，v0.7）**：先是普通色块；被四消清掉后该格原地开门（空白格 + 门环，未连通是暗环 / 连通是亮青呼吸双环）。关卡里的门色块**按行序两两配对**（校验器要求总数为偶数，且不得压在出生点/撤离点/点位上）；同一对两扇门都被清掉后**互通**（日志 `portal_link` + 横幅「传送门已连通」），之后玩家**踩进任一扇门** → 同一次移动内落到对端（仍耗 1 回合；落点照常结算四消与警报；对端被敌人/宝箱占着则不传、停在入口门格）。引力滑落时门/污染标记跟着色块走（`move_tile_marker`），已开的门是格子属性不随色块动。北岭教学：开局污染 → 紫列 (8,6) 开门 → 橙列 (10,3) 连通 → 踩门绕过弩手直达撤离点上层。
- **多色同消 + 自然连击**：同一位置横向一条 + 竖向一条分别满足不同颜色就一起消（主色按消除最多取，并列 蓝 > 橙 > 紫，装备主色武器）。结算（含引力滑落）后，**如果主角脚下自然又凑出四消就继续消**，没有就结束——没有随机重刷、没有概率闸门、没有保底；最多连 `MovePlayerCommand.MAX_CHAIN = 4` 步。只有玩家正常移动后判定；攻击 / 补给 / 借步不触发四消。
- **三把武器**：蓝槽阔剑 ⚡3 · 35 伤 · 前方 3 格扇面；橙槽战锤 ⚡4 · 45 伤 · 前方 1 格；紫槽连弩 ⚡2 · 20 伤 · 直线 3 格（被墙截断）。攻击扣能量、算 1 回合；没装备/能量不足无效。
- **敌人意图 + 触发范围**：近战兵（HP 80，十字 1 格 20 伤，触发范围 4）与弩手（HP 55，直线 3 格 15 伤，触发范围 6），都是每 2 个玩家行动攻击 1 次，其余行动朝玩家走 1 格；攻击前红区 + 伤害可见。**触发范围（`aggro_range`，曼哈顿距离）**：玩家走进范围前敌人是**休眠**的——意图 `dormant`，不移动、不攻击、不亮红区；玩家走进范围（移动后立刻检测）或把它打伤（`damage_enemy`）才警觉启动，且**当回合就警觉并算好本轮意图**，紧接着的敌方阶段立刻行动；一旦警觉就一直警觉。棋盘上休眠敌人画成压暗 token +「?」徽章，并画出触发范围边界（淡琥珀细框，`BattleSystem.update_alerts` 发 `BattleLogEvent(kind="alert")` → 玩家头上浮「被发现！」）。
- **交锋窗口（借步闪避 + 空格弹反，参考《卡片魔王：只剩个头！》的“一回合两动”，不是无敌闪避键）**：敌人每次攻击结算前 0.7 秒窗口（反应披风配发给 +0.25 秒），窗口内只接受一次输入，二选一：
  - **方向键 / WASD = 借步**：做**一次真实走位**（受墙/敌人/边界阻挡；不耗回合、不触发四消、朝向跟着走的方向转）。**每个敌方阶段只有 1 次借步额度**（按了方向键就算用掉，走没走成都算；不按则额度可留给同阶段后续敌人）。判定（红区按上一拍冻结）：红区内→走出去＝**完美闪避**（0 伤 + 下次攻击 +50%）；红区内→仍在红区（横移/没走动）＝吃伤害；红区外→踏入红区＝吃伤害（走位踏入不再算弹反）；红区外→没踏进红区＝打空。
  - **空格 = 弹反**：成立条件只有两条——此刻**站在红区内** + **能量 ≥ 1**（`BattleModel.PARRY_COST = 1`）。成立则原地不动、扣 1 能量，**反弹 100% 该次伤害 + 攻击者硬直**（跳过下次行动；反死原地变死亡宝箱）；不成立不扣能量、按原判定结算（区内站桩吃伤害 / 区外打空）。**只受能量限制，不占借步额度**：同一敌方阶段每个攻击窗口都能弹，只要付得起能量；闪避增伤与弹反互不叠加。空格键位可在设置里改绑（`SettingsModel.KEYS["弹反"]`）。
- **胜负**：清空敌人＝胜利；HP ≤ 0＝失败；「重置战斗」重开 /「返回仓库」回主界面（经 `BattleRequestedEvent` / `ReturnToMainEvent` 由 GameFlow 切场景）。
- **移动/战斗手感**（`battle_board_view.gd`）：玩家与敌人的位置/朝向都是对格子坐标做指数平滑插值，不再瞬间跳格（普通移动 / 借步走位都会把朝向 `facing` 转到走的方向，箭头与攻击预览跟着转）；玩家回合常驻显示**移动范围预览**（可走的相邻格绿框）、**四消预览**（踩上去会触发四消的相邻格金框 + 主消颜色点）和**攻击范围预览**（按每个相邻敌人的方向，当前武器会命中的格；能量不够不显示）；受击有**震屏 + 浮动伤害数字**（红掉血/绿回血），纯读 Model 前后差分驱动，不改任何状态。**色块做得更淡**（填充 0.13 / 描边 0.40 / 字 0.52，常量 `TILE_FILL_ALPHA` 等），不再抢路线规划（金框预览/红区/单位 token）的视觉。
- **局内常驻 HUD**（`scenes/battle.tscn` 的 `Root/Hud`，参考《逃离鸭科夫》的关键信息面板；全部只读 `BattleModel` 刷新，不改状态）：左上 `HudInfo` 显示区域名 / 当前所在分区 + 武器（名称 + 耗能 + 伤害，闪避增伤时附「★闪避+50%」）；顶部居中 `HudTurnPanel` 用大号字显示剩余回合（低回合变红）与「回合 x / 上限 · 阶段」，踩住信标或最后 10 回合时多一行撤离/倒计时提示（原先画在棋盘底部的撤离文字已迁到这里；交锋窗口打开时隐藏）；左下 `HudVitals` 显示生命 / 能量；底部居中 `HudQuickBar` 复用大厅 `QuickBar` 显示 4 格快捷补给（图标 + 按键角标 + 名称，背包里用掉/没有的自动不显示，没带时标题显示「快捷补给 · 未携带」）。打开 `M` 地图时全屏 `Atlas` 会盖住 HUD，地图内的 `Readout` 仍显示详细状态（生命 / 能量 / 武器 / 补给 / 回合）。闪避/弹反/能量不足/未装备武器用棋盘浮字提示，胜利/倒下用棋盘顶部横幅提示（四消效果横幅已下移到顶部 HUD 下方，不再被回合面板挡住）。
- **攻击动效 + 伤害弹窗**（参考《卡片魔王：只剩个头！》的出击感）：`AttackResolvedEvent`（武器攻击 / 范围道具 / 弹反都会发）驱动棋盘：主角 token 朝朝向**突进出刀**（0.42s 内冲出再收回，`_attack_lunge`）→ 面前扫出**扇形刀光** → 命中格**闪白 + 扩散光环 + 放射线**，被命中敌人**受击后仰 + 提亮**，击杀再加一圈红环与更多射线；同时弹出**大号伤害数字**（`-45`，击杀附「击杀！」、挥空弹「挥空」），`battle.gd` 会等攻击/消除动画播完再进敌方阶段。
- **死亡宝箱（敌人死后的容器 · 障碍物）**：敌人被击杀（攻击 / 范围道具 / 弹反都算）后在原地留下一只**死亡宝箱**——`BattleModel` 记 `{container_id, pos, type}`，`BattleSystem.sync_death_chests` 把它注册成 `LootModel` 容器（id 从 `BattleModel.CHEST_CONTAINER_BASE = 9000` 起，档位 `LootCatalog.CONTAINERS["corpse"]`：2 回合、1~2 件白/绿/蓝物品），复用同一套搜索进度 / 战利品格 / `PickupLootCommand` 拿取规则。**宝箱就是障碍物**：玩家和敌人都走不进去（`is_free_cell` / `is_free_for_enemy` 都挡；方向键撞上去弹「宝箱挡路（按 E）」）、挡住连弩/弩手的直线攻击与红区（`weapon_cells` / `enemy_attack_cells` 按格子截断）、不参与四消连线（`BattleSystem.is_blocked_cell`）。全灭后的**胜利阶段可以走位**绕过宝箱去够掉在远处的宝箱（`MovePlayerCommand` 支持 win 阶段：不耗回合、不进敌方阶段）。棋盘把它画成**比格子更大的木箱 token**（1.18×0.92 格，压出格子边界）；主角站在旁边时箱体金光呼吸 + 上方浮出「E」徽章。按 **E** 开关宝箱的「搜索界面」（`ChestPanel` 容器弹窗 + `ChestBackpackWindow` 背包窗口，与主界面同一套 6×4 `GridGridView`）：没搜完时显示转圈（`SearchRing`），并由 **`ChestSearchTimer`（`battle.tscn` 里的 0.45 秒/拍 Timer）自动推进搜索，不用手点**——玩家回合里每推进 1 格**消耗 1 回合**（存活敌人照常行动，`SearchDeathChestCommand`；敌方阶段 / 借步窗口 / 拖拽期间自动停表，回到玩家回合接着走；按 E 关闭也停表）；搜满后弹窗里换成 6×4 战利品格，可**拖到背包（或双击自动进背包）**，跨网格压到已有物品同样**交换**（与主界面共用 `GridDragController` + `InventorySystem.plan_drop_between`），背包物品也能拖回箱子 / 在背包内拖动；全灭后的**胜利阶段**原地免费搜索/拿取。敌方行动或失败阶段面板自动隐藏（不挡棋盘与借步窗口），走远自动收起。重开战斗（`SetupBattleCommand`）会清掉上一局的宝箱容器，不动主场景常驻容器 0..4。
- **四消消除动效**：`MovePlayerCommand` 每一步连击都发 `MatchResolvedEvent`（清哪些格、每格旧色/新色、引力滑落去向 `from→to`、主色、装备、能量变化）。棋盘把它排队回放：被消的旧色块**闪白放大碎掉 + 粒子飞散**（0.24s）→ 被引力带动的色块**从原格沿直线滑到落点**（0.28s），被清掉的格子留在原地变成空白格（不再有新色块补进来），连击逐段接播；动画播完前 `battle.gd` 不会进敌方阶段（`_busy` 挡输入），结算后的新色也不会提前显示。
- **单位 token 突出格子**：主角（紫色圆形「我」+ 外侧朝向箭头）、敌人（专属色圆形 + 名称字 + 硬直「晕」徽章）都画成**半径 0.56~0.68 格的大 token**（带投影/深色底圈/高光/描边/外发光），刻意压出格子边界、叠在盘面之上；**血条**统一压在 token 顶部边缘（参考图像素风）：纯黑描边 + 深色空槽 + 彩色填充，中间叠白色黑描边数字直接显示当前生命；敌人用红色填充（休眠时压暗）；**主角特意做成另一套样式**——顶部生命条是**青绿填充 + 金色外框**（生命低于 30% 变橙红提醒），显示当前生命数值；vital 能量则单独在 token **底部**画一条**当前武器色**的能量条（显示 `当前/上限`，如 `10/10`，设置「贴身能量条」开关），与顶部生命条上下分居不再重合（`_draw_player_status`）。数据表里给敌人加 `"important": true` 会套用更大的 0.68 格金色光环 token（重要资源/精英单位用，当前示例关卡未放）。
- **消除效果弹窗文字**：沿用现有浮动文字系统（`spawn_popup`，能量 `+N 能量` 浮字），并新增顶部横幅 `spawn_banner`：每次四消在棋盘顶部弹出两行效果说明，如「四消连击 ×2！ 蓝×4、橙×3 + 主角」/「装备【阔剑】 能量 +7（7/10）」，主色描边、淡入停留淡出。
- **战斗补给（战斗与搜刮打通）**：进战斗时自动从背包挑最多 4 件「消耗品」标签的物品带入补给栏（`SetupBattleCommand._bring_loadout`），按数字键 1-4 使用（`UseConsumableCommand`，算 1 回合，真的从背包扣掉）：军粮/胶带回血，破甲弹回能量，燃烧瓶对场上所有敌人群攻。胜利时按关卡的 `reward_tier` 随机抽 1 件奖励塞进背包（`BattleSystem.grant_victory_reward`，背包满就什么都不给，整局只发一次）。
- 数据在 `core/data/battle_catalog.gd`（武器 / 敌人 / 关卡字符画：除墙外每格写 b/o/p 三色，含 `reward_tier`，敌人可选 `aggro_range` 触发范围与 `chest_tier` 死亡宝箱档位，默认 `corpse`），想换关卡改 `LEVELS` 即可。

当时尚未实现（历史）：回合上限 T（严格时钟）、盾色敌人、战斗失败对背包的影响（目前只有胜利加成，没有失败惩罚）、存档、战斗音效（操作反馈目前只有视觉震屏/浮动数字，没有音频——项目还没有可用的战斗音效素材文件）。

---

## 快速开始

```bash
git submodule update --init --recursive      # 若尚未拉取 gd-common
godot --headless --path . --import           # 首次必须跑：生成全局类缓存
```

用 **Godot 4.4 或更高版本** 打开（4.4 / 4.5 / 4.6 / 4.7 均可），确认 **项目设置 → 插件 → gd-common** 已启用，F5 运行。

启动即进入**标题画面**（`scenes/start.tscn`）：「进入整备大厅」进仓库，「设置」调主音量，「退出游戏」关程序。
仓库（`scenes/main.tscn`）和战斗（`scenes/battle.tscn`）里按 Esc 或点「菜单」随时弹出**暂停菜单**
（继续 / 设置 / 返回标题）。

大厅界面说明（战斗入口与结算见上方 v0.4）：

1. 点左侧任一容器占位 → 下方**弹出容器弹窗**（独立面板）先**转圈**，自动每 0.45 秒推进 1 回合；转完圈后同一弹窗里换成**物品格子**（这个容器自己的战利品）。再点别的容器会切到那个容器的转圈/格子；不点容器时弹窗不出现。
2. 格子里**双击**物品 → 自动放进背包第一个空位（先试不旋转，再试旋转）；**空格被切碎放不下时会自动整理背包（重排现有物品）再放进去**，日志会提示「已自动整理背包后放入」；真放不下才提示「背包放不下」。**从格子拖到背包格子上**也能直接放下（按落点，拖拽中按 R 旋转；**压到背包里已有物品会互换位置**，被压到的搬回容器腾出的空间，放不下才拒绝）。单击不会拾取。已搜完的容器再点直接显示它的格子、不扣回合。
3. 背包里**拖拽**物品移动，拖拽中按 **R** 旋转；**拖到别的物品上会互相交换位置**（大物件可以一次换多个小物件，被压到的搬进它腾出的空间，空间不够就拒绝）；越界落点会被拒绝。
4. 把背包物品**拖到右侧仓库格子**上 → 存入仓库（按落点放下；盖住仓库已有物品 = 交换，被压到的搬回背包）；仓库里的物品可以**在仓库内自由拖动摆放**（拖拽 + R 旋转 + 覆盖交换），也可以**拖到背包格子**取出（按落点、可 R 旋转、盖住已有物品 = 交换）；「全部存入仓库」一键存入。
5. 把背包或仓库的物品**拖到左侧容器格子**上 → 放进当前容器（容器必须已搜完；按落点放下、可按 R 旋转；**盖住容器里已有物品 = 交换**，被压到的搬回原网格）；容器格子里的物品仍可**双击**、**拖回背包**、**拖进仓库**，也能在容器格子内拖动/交换。三个网格的格子大小一致（48px）。

---

## 目录

```text
addons/gd-common/           通用层（submodule，不写玩法）
core/
├── game_architecture.gd    GameArchitecture —— 注册中心，唯一实例
├── game_flow.gd            [autoload GameFlow] 流程状态机 + 换场景（start → main ↔ battle）
├── data/loot_catalog.gd    数据表：物品 / 容器 / 品质色板（battle_catalog.gd：武器/敌人/关卡）
├── models/                 GridModel（通用 6×4 网格）· BackpackModel · StashModel · LootModel ·
│                           BattleModel（战斗盘 + loadout 补给栏 + reward_granted 奖励守卫）·
│                           SettingsModel（会话内设置，当前只有主音量）
├── systems/                InventorySystem（摆放规则）· LootSystem（容器回合与掉落）·
│                           BattleSystem（四消万能格匹配 / 引力墙结算 · 射程 · 意图 · 借步判定 · can_parry ·
│                           死亡宝箱容器同步 · grant_victory_reward 战斗奖励）
├── utilities/              AudioBusUtility（把线性音量应用到引擎 Master 总线；本项目第一个 Utility）
├── commands/               RegisterContainer / OpenContainer / SearchTurn / PickupLoot / PutInContainer /
│                           MoveBackpackItem / MoveStashItem / MoveLootItem / StoreItem / TakeFromStash /
│                           StoreLootInStash / TakeFromStashToLoot / ResetRun /
│                           SetupBattle（含战斗与搜刮打通：进局带补给、清上一局死亡宝箱容器）/ MovePlayer /
│                           Attack / UseConsumable（用补给）/ ResolveEnemyAction / SearchDeathChest（战斗内搜死亡宝箱）/
│                           EnterBattle / ReturnToMain / RequestStartGame / ReturnToStart / SetMasterVolume
├── queries/                BackpackSummaryQuery · CanPlaceQuery
└── events/                 SearchProgressedEvent · LootFoundEvent · StartGameRequestedEvent · ReturnToStartEvent ·
                            MatchResolvedEvent · AttackResolvedEvent
scenes/
├── start.tscn + start.gd   标题画面（GxControllerNode；开始游戏 / 设置 / 退出游戏）
├── main.tscn + main.gd     仓库界面（GxControllerNode）
├── battle.tscn + battle.gd 战斗演示（GxControllerNode；输入/借步窗口计时/await 敌方阶段/死亡宝箱搜索界面）
└── ui/                     container_slot.tscn（容器占位场景）· grid_view.gd（GridGridView：所有网格共用）·
                            grid_drag_controller.gd（GridDragController：主界面与战斗宝箱共用的拖拽控制器）·
                            SearchRingView（转圈）· ItemDraw / ItemIcons · DragPayload / ItemGhost（拖拽残影）·
                            battle_board_view.gd（战斗棋盘绘制）· pause_panel.tscn（暂停菜单）·
                            settings_panel.tscn（设置面板）· pixel_label.gd（像素数字标签）· vital_bar.gd（HUD 分段条）·
                            ui_cursor.gd（统一手指光标）· operation_panel / quick_bar / field_chart
tests/                      项目层回归（test_loot_inventory · test_battle_logic · test_visual_style · test_menu_flow）+ run_all.sh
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
| Model（状态 + revision 绑定） | `core/models/backpack_model.gd`、`core/models/settings_model.gd` |
| System（规则） | `core/systems/inventory_system.gd` |
| Utility（引擎/平台 API 封装） | `core/utilities/audio_bus_utility.gd` |
| Command（唯一写入路径） | `core/commands/search_turn_command.gd` |
| Query（只读答案） | `core/queries/backpack_summary_query.gd` |
| Event（已发生的事实） | `core/events/loot_found_event.gd` |
| 表现层接法 | `scenes/main.gd` |
| 视图组件（纯绘制） | `scenes/ui/backpack_view.gd` |
| UI 模态面板（UIManager 栈） | `scenes/ui/pause_panel.gd` / `scenes/ui/settings_panel.gd` |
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
bash tests/run_all.sh                            # 项目层 6 个套件
```

v0.3 当时状态（Godot 4.7 stable）：启动 0 错误 0 泄漏，16/16 套件通过，项目层 0 泄漏。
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
