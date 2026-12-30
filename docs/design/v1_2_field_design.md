# v1.2 局内纵深设计：保险箱 · 局内背包换装 · 电影化对话

> 状态：**已确认（2026-12-29）** —— 用户确认 Q1–Q8 按默认，并追加一条：**世界内交互统一用一个键 `F`**（原 `E` 搜索/进副本/交谈全部并入 `F`；`Tab` 只开背包）。已按 [ARCHITECTURE.md](../../ARCHITECTURE.md) §4 落地，落地记录见文末 §9。
> 来源：用户三项指示（2026-12-29）：① 保险箱（三角洲式，死后保底，2/4/6/9 四规格）；② 局内 Tab 背包界面，可换背包 / 护甲 / 武器等；③ 与中立 / 友好 NPC 的电影化对话（上下黑边、选项、提交任务道具，参考《巫师三》）。
> 口径基准：`docs/design/rulebook.md` v1.1、`README.md`、`ARCHITECTURE.md`、`agent.md`（已读）。所有数值 `[PLACEHOLDER]`，未经试玩。
> 标注约定：`[假设]` = 我按现有文档推导、需要你确认的前提；## 7 待确认 里列出会影响方向的选项。

---

## 0. 一句话

三个系统共用同一根主轴——**把"带什么回去"从一次性决定，拆成一局内可反复计算的账**：保险箱给最值钱的几格买死亡险（容量定价），局内换装把捡到的装备变成当场的构筑选择（1 回合定价），对话把任务交付从大厅面板搬到 NPC 面前（零回合、不产生战力）。

**Fun hypothesis（合并一句）**：玩家最爽的瞬间，是在倒计时压力下把「最值钱的塞进保险箱 / 捡到好甲要不要花 1 回合换上 / 这个人值不值得把包里那件任务货交出去」排成一条**亏得起、算得清、看得见后果**的路线。

**与既有设计支柱（规则书 §0）的对照**

| 支柱 | 保险箱 | 局内换装 | 电影化对话 |
|---|---|---|---|
| P1 一步一价 | 放入/取出免费（不产生战力、世界静止）；死亡保底是容量商品不是免费午餐 | **替换装备 = 1 回合**（与用补给同价、进敌方阶段）；整理/安全箱移动 = 0 回合 | 对话与选项 **0 回合**（世界静止）；不发放即时战力——奖励进背包不自动装备、信用不参与战斗 |
| P2 全可见可计算 | 安全箱网格与规格常驻面板；失败报告单列「保险箱保留」 | 装备槽数值摘要常驻；护甲换装不回血（只钳上限），规则写死 | 选项颜色语义固定；交付选项只在你「已接委托 + 持有道具」时出现，不显示灰锁 |
| P3 贪有价 | 格数小、只容小件、3×4 王冠永远塞不进 → 最大件的贪永远有代价 | 1 回合的账 vs 换来的收益；失败交换不扣回合 | 对话不烧回合，但交付道具一旦交出就离开背包（死亡不再返还） |
| P4 一眼读懂 | 4 规格 ↔ 4 颜色等级（绿/蓝/紫/金）同一套色板 | 装备槽沿用 1×1 实体格与金/白/绿/蓝品质色 | 黑边 = 进入对话的全局信号；金色菱形 = 新 / 可交付；灰色 = 已读 |

---

## 1. 保险箱（Vault）

### 1.1 Fun hypothesis

把「这一趟带什么回去」从"背包全押、死了全丢"变成"给背包里最值钱的几件买一张限额死亡险"——格子小、只容小件，所以每一格都要选：塞最贵的单格，还是留格给下一件。

### 1.2 规格（2 / 4 / 6 / 9 四档）

`[假设]` 「2 / 4 / 6 / 9」按三角洲安全箱的**格数**理解，对应四种矩形：**1×2、2×2、2×3、3×3**。规格与驻地工坊既有颜色等级绑定：绿阶 / 蓝阶 / 紫阶 / 金阶。

| 规格 | 网格 | 格数 | 颜色等级 | 单格保底价值参考（现有物品） | 能装下的关键件 |
|---|---:|---:|---|---|---|
| 2 格 | 1×2 | 2 | 绿阶 | 紫 `ap_mag` 110/格；金 `vault_ext` 130/格 | 1×1 小件、1×2（`bolt`/`spring`/`molotov`…） |
| 4 格 | 2×2 | 4 | 蓝阶 | 4 × 1×1 紫 ≈ 440 | 2×2 `saw_disk`（链锯盘） |
| 6 格 | 2×3 | 6 | 紫阶 | 金 `precision_disk` 420；红 `black_floppy` 700 | 2×3 的精密武器盘 / 黑色软盘阵列 |
| 9 格 | 3×3 | 9 | 金阶 | 9 格理论满值 ≈ 630–1170 | 除 3×4 `kings_crown` 以外几乎都能装 |

**硬边界（有意保留）**：`kings_crown`（疯王王冠）3×4，任何规格都塞不进——"最大件的贪"永远不能被保险。

### 1.3 获取：驻地工坊新增第 4 个设施「保险库」

复用现有 `OperationsCatalog.FACILITIES` + `OperationsModel.levels` + `OperationsCommand("upgrade")` 的整套设施升级（4 档、颜色等级、`upgrade_cost = cost × 当前等级`），不引入新系统。

| 设施 | id | 图标字 | 1 级（初装） | 2 级 | 3 级 | 4 级 | 升级消耗（累计） |
|---|---|---|---|---|---:|---:|
| 保险库 | `vault` | 险 | 1×2（2 格·绿阶） | 2×2（4 格·蓝阶） | 2×3（6 格·紫阶） | 3×3（9 格·金阶） | 500 / 1000 / 1500（共 3000） |

**定价 rationale**：初始据点信用 1200、每次成功撤离 +150、初始 6 个委托合计 4900 信用。升到 9 格金阶需 3000 ≈ 20 次净撤离（或做掉大部分委托）。对照库房每阶 +12 格仅 600 起（每格 ~50 信用），保险箱每新增 1 格折价 250 / 500 / 500 信用——**约 5–10 倍的「保底溢价」**，对得起它"死了也带走"的价值；又因为 9 格满值 ≈ 630–1170（相当于 4–8 次撤离报酬），必须让金阶成为中后期投资而不是开局福利。`[PLACEHOLDER]`，杠杆：`FACILITIES["vault"].cost`。

- 初始 1 级就能用（2 格），保证新玩家第一次阵亡时能"看懂"保险箱是干什么的。
- 可选变体（不在默认方案）：把现有无用途的金品 `vault_ext`（保险箱扩容，2×1，260）做成升级材料（每档 1 件 + 信用）。`[假设]` 默认不做，保持与其它三个设施同构；若想让金品有出口再加。

### 1.4 规则

| 项 | 规则 | 理由 / 边界 |
|---|---|---|
| 局内入口 | 局内 **Tab 背包面板**右侧的安全箱网格（见 §2）；同时可与宝箱面板的背包窗口共存（互斥打开，见 §2.6） | 与三角洲一致：背包与安全箱在同一屏里交换 |
| 放入 / 取出 | 背包 ↔ 安全箱双向拖拽，规则完全复用 `InventorySystem.plan_drop_between` / `apply_drop_between`（占格、旋转、压物交换、越界拒绝）；**只与背包互通**，不能直接与容器战利品格/仓库拖 | 一套规则、零新摆放逻辑；限制"只与背包互通"防止绕过背包容量筛选，也少一条交互矩阵 |
| 回合成本 | **0 回合**（与背包内拖动同级，世界静止） | 安全箱保的是"死后的账"，不是战力；它的成本是**容量与解锁价格**，不叠回合税，避免与 P3 的双重惩罚打架 |
| 旋转 | 拖拽中按 `R`，与背包一致 | 复用 `GridDragController` |
| 能否放入带进来的东西 | 可以（`start_uids` 中的物品也能放） | v1.4 起失败全损（含带入物与四槽装备），把带入物放进保险箱才有保底；不做额外禁令 |
| 安全箱里的消耗品 | 不算快捷补给（`LoadoutQuery` 只扫背包）；移入后原快捷栏位自动不显示（`_refresh_hud_quickbar` 已有检查），并 `prune_loadout` | 想用先取回背包 |
| 能否直接使用 | 不能直接按 1-4 用；拖回背包后再用 | 快捷补给栏只认背包，保持单一入口 |
| 撤离成功 | 安全箱内容**不动**（原样留在大厅安全箱界面） | 与现有"成功时物品留在背包"同构，不强制自动入库 |
| 撤离失败（倒下 / 超时 / 放弃） | **（v1.4 更新）清空背包全部物资（含带入物）与四个装备槽的装备**；安全箱内一切（本局新得 + 带入物）**原样保留**；安全仓库不受影响。规则一句话：**失败丢背包全部物资与身上装备；保险箱里的一切留下**（v1.2 原为只丢本局新得，见规则书 §1.20） |
| 失败报告 | `report_data` 增加 `vault_names` / `vault_value`；结算面板单列一行「保险箱保留 N 件 / 价值 X」 | 让保底"看得见"，否则玩家学不会 |
| 任务统计 | `RaidFinishedEvent.metrics` 仍只统计成功撤离时背包里的新得（`items` / `value`）；安全箱保底**不计入**任何任务进度 | 防"送死刷任务"；成功撤离也不把安全箱物品重复计入 `items` |
| 任务道具 | 安全箱里的任务道具可用于对话交付（见 §3.5）；`kings_crown` 永远进不了安全箱 | 鼓励"把小任务件保底、大件靠命" |
| 与副本 | 安全箱模型独立于副本快照（`capture_raid_snapshot` 不含它）；进副本 / 从副本失败恢复主图都不动它 | 零联动成本，测试只需锁一句"副本往返后安全箱不变" |
| 与大厅 | 仓库页新增安全箱窗口（可容纳 3×3=9 格），可把安全箱物品拖进仓库 / 背包；大厅里安全箱只与仓库 / 背包互通 | 玩家在局外也能整理，不需要"必须先进一局" |
| 规格变化 | 只升不降；升级时 `VaultModel` 改 `width/height` 并 bump revision，已有物品保持原坐标（变大不会挤掉）；新格子可用 | 与 `OperationsCommand.upgrade("storage")` 改 `StashModel.height` 的现有写法一致 |

### 1.5 系统交互矩阵（保险箱）

| 交互对 | 定性 | 说明 |
|---|---|---|
| 保险箱 × 失败结算 | intended | 失败全损：背包与装备槽清空；安全箱全留；报告单列（v1.4） |
| 保险箱 × 任务统计 | intended | 保底物品不进任务 metric；成功撤离也不重复计数 |
| 保险箱 × 副本快照 | intended | 独立模型，进出副本 / 失败恢复主图均不动 |
| 保险箱 × 快捷补给 | acceptable | 只认背包；移入安全箱即从快捷栏消失（已有检查），需先取回 |
| 保险箱 × 交易 / 对话交付 | intended | 交付/交易先查背包，找不到再查安全箱（见 §3.5）；交易仍是"背包里 1 件消耗品"的旧口径可另议 |
| 保险箱 × 工坊升级 | intended | 复用设施管线；`OperationsCatalog.effect("vault", level)` 文案为「保险箱规格 1×2（2 格）」等 |
| 保险箱 × 编辑器 / 关卡 | 无交互 | 不需要新点位、新画笔、关卡字段 |

### 1.6 失败信号（试玩前写死，`[PLACEHOLDER]`）

| 观测量 | 红灯 | 说明 |
|---|---|---|
| 失败局中「保险箱保底价值 ÷ 该局背包新得总价值」中位 | > 60% | 死亡惩罚被掏空，抬 `vault.cost` 或压缩规格 |
| 安全箱从未放入任何物品的局占比 | > 50% | 规则没被感知或入口不显眼（反馈通道问题） |
| 有 ≥4 格安全箱的玩家中「把最值钱件留在背包继续贪」的占比 | < 20% | 保险让玩家过度保守，风险偏好被抹平 → 减格 / 增价 |
| 保险库升到 3 级及以上的玩家占比（首个 10 局后） | < 30% | 定价过高或价值不足以感知 |
| 能说对「保险箱里死了也带走、王冠塞不进」的玩家比例 | < 70% | 规则教学失败 |

### 1.7 Tuning levers

| 想调什么 | 位置 |
|---|---|
| 四档规格尺寸 | `core/data/vault_catalog.gd`（新，`VAULT_SIZES = [Vector2i(1,2), Vector2i(2,2), Vector2i(2,3), Vector2i(3,3)]`；或并入 `OperationsCatalog` 常量） |
| 升级价格 | `OperationsCatalog.FACILITIES` 的 `vault.cost`（当前 500，`upgrade_cost = cost × level`） |
| 安全箱只与背包互通 | `GridDragController` / `battle.gd::_apply_drop` 的 `can_drop_cross` 白名单 |
| 是否自动入库 | `FinishRaidCommand`（默认不入库，留在安全箱） |

---

## 2. 局内背包（Tab）与换装

### 2.1 Fun hypothesis

「捡到什么，就能当场变成什么」：搜到一具更硬的护甲或一枚不同核心，花 **1 回合**换上，然后带着新的上限去打下一波；同时这笔 1 回合的账必须明码标价——**现在换，还是先打完这波**。

### 2.2 入口与面板（Tab）

- **键位**：`Tab` = 开 / 关局内背包面板（新增设置项「背包：`KEY_TAB`」；`SettingsModel.allowed()` 扩一个 `KEY_TAB`，`settings_panel` 键位列表自动多一行）。`Tab` 只负责背包，不再参与宝箱切箱。
- **互斥规则**：面板打开时屏蔽移动 / 攻击 / 补给 / 地图 / 宝箱 / 对话输入；`Esc` 关面板；`Tab` 再按关闭。与 `_chest_open` / `_atlas` / `_pause_open` / `_reported` / `_window_active` / `_busy` 互斥（任一占用时打不开）。
- **世界交互键统一为 `F`**（用户指示 2026-12-29）：`SettingsModel.KEYS` 将原「搜索」动作更名为「交互」、默认 `KEY_F`；`F` 一个键承担所有世界内交互：宝箱开关（面板开着时若身边有 ≥2 个可搜箱则切到下一个，单箱则关闭）、副本入口进入 / 返回信标退出、和平 NPC 交谈。`Tab` 只开背包，不再切箱；`NextBox` 按钮文案改「F 切换箱子」。
- **停表**：面板打开时 `ChestSearchTimer` 与 **`ExtractTimer` 停表**（`_sync_extract_timer` 加 `not _inventory_open`），站在信标上开背包撤离读条暂停、关面板续读——与打开 `M` 地图的待遇一致，防止白嫖读条。
- **布局（1280×720 画布，`field_theme` 9-slice 风格）**：

```
┌─ 局内背包（Tab 关闭）─────────────────────────────────────────────┐
│ 装备            │  背包 6×4（或当前规格）   │  保险箱 1×2（或当前规格）│
│ ┌──┐  主武器    │  ┌──┬──┬──┬──┬──┬──┐      │  ┌──┬──┐               │
│ │剑│  折锋阔剑  │  ├──┼──┼──┼──┼──┼──┤      │  ├──┼──┤               │
│ └──┘            │  ├──┼──┼──┼──┼──┼──┤      │  └──┴──┘               │
│ ┌──┐  护具      │  ├──┼──┼──┼──┼──┼──┤      │                        │
│ │甲│  复合重甲  │  └──┴──┴──┴──┴──┴──┘      │                        │
│ └──┘            │                            │                        │
│ ┌──┐  核心      │                            │                        │
│ │核│  共振      │                            │                        │
│ └──┘            │                            │                        │
│ ┌──┐  背包      │                            │                        │
│ │包│  标准外勤包│                            │                        │
│ └──┘            │                            │                        │
│ 生命上限 130 · 初始能量 4 · 共振：主武器色 +10 伤害                  │
│ 快捷补给 [1 军粮] [2 胶带] [3 —] [4 —]                              │
│ 提示：拖装备到槽位替换（耗 1 回合） · 背包内整理 / 安全箱存取不耗回合 │
└──────────────────────────────────────────────────────────────────────┘
```

- 复用现有 `GridGridView`（3 张：背包装备槽视图 / 背包网格 / 安全箱网格）+ `GridDragController`（`_views` 扩容，跨网格拖拽与压物交换全部走 `InventorySystem.plan_drop_between`）。装备槽视图 1×1 格，与 `RigModel.sockets` 同构。
- **与宝箱面板的关系**：`ChestPanel` + `ChestBackpackWindow` 保持现状（搜索宝箱时出现）；打开任一即关闭另一个。两者都绑定 `BackpackModel.revision`，不会同时显示。
- **双击**：双击背包装备 = 自动穿上（同类交换，走换装规则）；双击装备槽 = 卸入背包（若放得下）。沿用 `_on_item_double_clicked` 既有模式。

### 2.3 装备模型：三槽 → 四槽（新增「背包」槽）

| 项 | 现状 | 改动 | 理由 |
|---|---|---|---|
| 槽位 | `FieldKit.SLOTS = [主武器, 护具, 核心]`，`RigModel.PORTS` 三个 1×1 `GridModel` | 追加第 4 槽 `pack`「背包」；`RigModel.sockets` 随 `PORTS.size()` 生成 | 用户明确要换背包；1×1 实体槽与现有三槽完全同构 |
| `BattleModel.kit` | `Vector3i`，参与 `weapon_damage`（`kit.x` 共振）、`configure_raid`（HP / 初始能量 / 开局武器色）、`_open_window`（`kit.y == 2` 反应披风） | **保持 `Vector3i` 不动**；背包槽独立于 `kit`，不进 `BattleModel.kit` | 避免 `Vector3i → Vector4i` 波及战斗核心、`prepare_raid_command`、`select_deployment` 等所有调用点；背包不影响战斗数值，只影响 `BackpackModel` 尺寸 |
| 初始配发 | `RigCommand(src="")` 发 9 件（穿 3 入 6） | 发 10 件：追加「标准外勤包」穿在 `pack` 槽 | 默认 6×4 不变，不破坏现有首局体验与 `battle.kit` 默认值 |
| `FieldKit.GEAR` | 3 行 × 3 件 | 增第 4 行 3 件（名称 / id / desc），`LootCatalog.item_def` 的 kit tier 映射扩为 `["gold","white","green","blue"][slot.x]` | kit 物品都 1×1；背包三件同为 1×1 装备格 |

**背包三档（只改行数，不改 6 列宽）** `[假设]`：宽度固定在 6 列，网格像素宽 300px 不变，只增减高度 48px，战斗里 `ChestBackpackWindow` 与大厅 `BackpackWindow` 的锚点/尺寸几乎不用重做；物品表里所有物品 `w ≤ 3`、`h ≤ 4`，6 列宽度不会造成"横向截断"。

| id | 名称 | 网格 | 格数 | 相对标准 | 品质 | 说明 |
|---|---|---|---:|---|---|---|
| `kit_pack_light` | 轻装背囊 | 6×3 | 18 | −6 | 蓝 | 更小；换装时若现有物品装不下 18 格 → 拒绝 |
| `kit_pack_std` | 标准外勤包 | 6×4 | 24 | 0 | 蓝 | 默认配发（现有 6×4） |
| `kit_pack_heavy` | 加重背架 | 6×5 | 30 | +6 | 蓝/金 | 更大的容量；规则书 §4 早期口径「背包可升 1 次 +8 格」的正式落地替代 |

- `LootCatalog` 里已有的 `big_pack`（大背包，金，2×2）与 `vault_ext`（保险箱扩容，金，2×1）**不动**，继续作为高价战利品/组件；`big_pack` 不是背包装备（占 2×2 战利品格），避免改它的占格/槽位语义。`[假设]` 若你本意是"大背包就是可穿的大背包"，则改走"2×2 装备槽"方案，改动面明显更大（见 §7 Q4）。
- **换背包的容量校验**：新尺寸必须能装下背包现有全部物品（用 `InventorySystem.plan_repack` 的同一套回溯，按新 `width/height` 试排）；装不下 → **整个交换拒绝**，不扣回合、两边不动；装得下 → 重排后应用，旧背包回到新物品腾出的背包格。

### 2.4 换装规则（核心表）

| 换装对象 | 生效什么 | 回合成本 | 边界与理由 |
|---|---|---|---|
| **主武器**（`kit.x`） | 改共振匹配色（`weapon_damage` 实时读 `kit.x`）；若当前 `equipped_color == ""`（空手）则同时切到新主武器色；**当前已有武器色不变** | 1 回合 | 不即时切当前武器：四消的"清色换武器"节奏不能被换装快捷键绕过；换主武器只改"哪一色吃共振 + 空手补装" |
| **护具**（`kit.y`） | `player_max_hp = FieldKit.HP[新护具] + OperationsModel.hp_bonus()`；`player_hp = min(player_hp, player_max_hp)`；**不回血、不按比例缩放**；不补能量（`FieldKit.ENERGY` 只影响下一局开局） | 1 回合 | 若"按差值加血"或"按比例"，残血换重甲 = 免费治疗，破坏药价表；`min` 制让换甲只影响上限 |
| **核心**（`kit.z`） | 立即生效（共振 / 回流 / 逆转）；反应披风不在核心槽 | 1 回合 | 与 `BattleModel` 现有实时判定一致，无迁移状态 |
| **背包**（`pack` 槽） | `BackpackModel.width/height` 变为新规格并重排；校验见 §2.3 | 1 回合 | 缩容放不下拒绝；扩容后多出来的格子立即可用 |
| **安全箱存取 / 背包内整理 / 卸下槽位** | 仅移动物品 | **0 回合** | 不产生战力与位置变化，与宝箱面板内拖动同源 |
| **拒绝的交换**（错槽、越界、容量不够） | 无变化 | 0 回合 | 与 `RigCommand` 现有 `accepts` 语义一致：失败即整笔拒绝 |

**回合推进**：`phase == "player"` 且成功换装 → 走 `AdvanceRaidCommand.new()`（与 `UseConsumableCommand` 同一路径：敌方阶段、机关、滞重 tick、撤离时钟照常）；`phase == "win"`（清场后）允许换装且**不耗回合**（与 `MovePlayerCommand` 在 win 阶段不耗回合一致）。

**状态归属**：局内换装改的是全局 `RigModel` 的 `sockets` + `BattleModel.kit` 对应分量（新命令内更新，不改 `selected_room`）——所以**带回大厅后仍穿着新装备**，符合"捡到什么就能变成什么"；回大厅可再拖回仓库。

**为什么 1 回合**：换装改变的是"接下来怎么打"（上限、核心规则、共振色、容量），和用补给（回血 / 回能 / 群伤）同属战力改写；补给 1 回合，换装也给 1 回合。若试玩发现"没人愿意花 1 回合换甲" → 杠杆：`GearSwapCommand.TURN_COST` 可设 0 或改为"每局首换免费"（`[PLACEHOLDER]`，先按 1 回合做）。

### 2.5 局内装备从哪来

目前 `kit_*` 装备只在配发时出现，容器掉落表 `LootCatalog.CONTAINERS.drops` 按 `items_of_tier` 只抽 `ITEMS`，**装备不会从箱子掉**。要让"局内捡到并换上"成立，需要给装备开一个战利品入口 `[PLACEHOLDER]`：

| 容器 | 装备掉率（`gear` 独立权重） | 说明 |
|---|---:|---|
| 白箱 / 绿箱 / 死亡宝箱 | 0 | 装备是构筑级物品，不该在白箱掉 |
| 蓝箱 | 8% | 至少打到中段箱才有机会 |
| 紫箱 | 15% | |
| 金箱 | 20% | 首领箱 |

- 掉落实现：`LootSystem.roll_def_ids` 在按品质抽完后，以 `gear` 权重掷一次，命中则从 `FieldKit` 全部 10 件（3×3×3 + 3 背包）中随机 1 件（`kit_*` def_id，`LootCatalog.item_def` 已能解析名称/描述/品质，占格 1×1）。容器 `drops` 数组加一行 `{"tier": "gear", "weight": N}` 或容器单独字段 `gear_chance`。
- 同件可重复持有（`RigModel` 按 uid 移动，`FieldKit.lookup(def_id)` 只判槽位）——两件"复合重甲"可并存，换装走同类交换。
- 备选来源（后续）：对话系统里用战利品换装备；特定委托奖励发装备。本期只做箱子掉率。

### 2.6 系统交互矩阵（局内背包 / 换装）

| 交互对 | 定性 | 说明 |
|---|---|---|
| 局内背包 × 宝箱面板 | intended | 互斥；开背包时 `ChestSearchTimer` 停表（宝箱面板关着本来就不跑） |
| 局内背包 × 撤离读条 | intended | `_sync_extract_timer` 加 `not _inventory_open`；开面板停表，关面板续读 |
| 局内背包 × 交锋窗口 | intended | `_window_active` / `_busy` 时不响应 `Tab`；窗口期间面板打不开 |
| 局内背包 × 地图 `M` | intended | 互斥：`M` 打开时 `Tab` 不响应（反之亦然） |
| 换装 × 四消 / 当前武器 | intended | 换主武器只改共振色 + 空手补装；已有 `equipped_color` 不变 |
| 换装 × 护甲 HP | intended | `hp = min(hp, 新上限)`，不回血；`player_max_hp` 立即变 |
| 换装 × 反应披风窗口 | intended | 换护具时 `kit.y` 同步，下一轮交锋窗口时长按新护具判 |
| 换装 × 开局奖励 / 补给栏 | intended | `LoadoutQuery` 每次出击才重算；局内换装不改 `loadout`（换下的装备若在 loadout 中则 `prune_loadout` 剪枝） |
| 换装 × 负重 / 背包容量 | intended | 换背包先校验全部物品能装下；放不下整笔拒绝、0 回合 |
| 换装 × 死亡结算 | intended | `start_uids` 不因换装变化；换下来的旧装备仍是"带入物"（起点 uids 在开局时记下） |
| 换背包 × 网格尺寸锁死测试 | acceptable | `tests/test_loot_inventory.gd` 有「三网格 48px / 300×204（6×4）」断言；规则变更为尺寸可变后，改为断言**标准背囊 6×4 时**仍为 300×204，并补 6×3 / 6×5 尺寸断言（不是放宽门禁，是规则变了改锁的对象） |
| 局内背包 × 对话 | intended | 互斥 |
| 背包槽 × `BattleModel.kit` | intended | 背包不进 `kit`；只改 `BackpackModel` 尺寸与 `RigModel.sockets[3]` |

### 2.7 失败信号（试玩前写死，`[PLACEHOLDER]`）

| 观测量 | 红灯 | 说明 |
|---|---|---|
| 有可换装备的局里，换装次数中位 | < 0.5 次/局 | 1 回合代价太高或收益看不出来 |
| 换装后当回合内死亡比例 | > 35% | 换装回合成本过重（或玩家误判敌方阶段） |
| 换装后 3 回合内未用到新装备/新容量的比例 | > 50% | 换了不用，说明装备说明或数值感知缺失 |
| 背包更换次数（除去为扩容量） | < 15% 的局 | 背包档位差异不够 / 难获得 |
| 把 `kit_*` 装备当普通战利品卖给/丢在箱里的比例 | > 30% | 装备的"可装备"属性没被识别（反馈通道：图标/标签） |

### 2.8 Tuning levers

| 想调什么 | 位置 |
|---|---|
| 换装回合成本 | `GearSwapCommand.TURN_COST`（默认 1；0 = 免费） |
| 背包三档尺寸 | `FieldKit.GEAR[3]`（6×3 / 6×4 / 6×5） |
| 装备掉率 | `LootCatalog.CONTAINERS` 的 `gear` 权重（当前 0/0/8/15/20%，蓝/紫/金） |
| 装备数值 | `FieldKit.HP` / `ENERGY` / `GEAR`（既有） |
| Tab 键位 | `SettingsModel.KEYS["背包"] = KEY_TAB` |

---

## 3. 电影化对话（参考《巫师三》）

### 3.1 Fun hypothesis

把"遇到一个活人"做成一段两分钟的小剧场：**上下黑边一收，棋盘静下来，对方开口**——你选的话会改变你带走什么、留下什么；把委托交付从大厅面板搬到 NPC 面前，给世界一个"不打架的决策面"。

### 3.2 机制活检（《巫师三》→ 本作适配）

| 机制 | 《巫师三》怎么做 | 本作怎么借（回合制 2D 俯视棋盘） | 不借 |
|---|---|---|---|
| 电影化构图 | 对话镜头、推近、过肩、上下黑边 | 无 3D 镜头：**上下黑边滑入把可视画面高度收窄**（16:9 → 约 2.2:1 宽银幕感），棋盘与 HUD 压暗，对话面板浮在画面下沿；棋盘位置不动 | 运镜、面部表情动画、口型 |
| 选项列表与颜色语义 | 列表式；**金色 = 推进 / 新选项，灰色 = 已读**，条件不足的选项直接不出现 | 列表式；金色菱形 = 未读过 / 可交付，灰色 = 已读，白色 = 普通；条件不满足**不显示**（不做"灰锁+原因"） | 手柄轮盘、语音 |
| 选项后果 | 改变任务、物品、态度 | 选项效果数据化（`action`）：交易 / 交付道具 / 接委托 / 结束；HUD 浮字反馈 | 声望数值、多结局大分支 |
| 任务物品交付 | 对话里出现带物品图标的交付选项 | 条件 =「对应委托已接取 + 持有道具」→ 出现金色交付项；扣 1 件、完成委托、发奖励 | 复杂任务树 |
| NPC 状态改台词 | 同 NPC 不同阶段不同开场 | 根节点按条件选（货换完了 / 敌对不可对话 / 正常）；`read` 记已读 | 全语音、剧情脚本引擎 |
| 对话期间的状态 | 暂停探索 | 世界静止、**0 回合**；不允许在对话中移动 / 攻击 / 补给 / 开地图 / 开背包 | 时间流逝、对话中战斗 |

### 3.3 入口与规则

| 项 | 规则 | 理由 / 边界 |
|---|---|---|
| 触发 | 玩家与**和平状态**的中立 / 友好 NPC（`BattleModel._neutrals`）曼哈顿距离 ≤ 1，`phase == "player"` 或 `"win"`，按交互键 `F` 打开对话 | 与现 `_try_trade` 的前置判定相同，只是把"直接交易"换成"打开对话" |
| `F` 的优先级 | 保持现有顺序：**宝箱 > 副本入口/返回 > NPC 对话**（原 `_try_trade` 位） | 不改变已有肌肉记忆；相邻既有箱又有 NPC 时箱子优先（HUD 已有提示） |
| 敌对 NPC | 不在 `_neutrals`（迁入 `_enemies`）→ 不能对话；`F` 落到"请先靠近箱子或中立者" | 复用 `neutral_by_id` / `neutral_near` 的现成判定 |
| 回合成本 | **打开 / 选择选项 / 关闭：0 回合**，不触发 `AdvanceRaidCommand`，敌方不行动 | 对话不产生战力（见下条），不需要用回合给它定价；若这里也收回合，对话会变成"不敢看的奢侈品" |
| 战力边界 | 对话内**任何效果都不立即改变战力**：奖励物品进背包（不自动装备）、信用不进战斗、装备要穿得回背包花 1 回合换装 | 守住 P1：免费动作不得产出免费战力 |
| 唯一例外：交易 | 选项 `trade` = **先关闭对话 → 执行原 `TradeNeutralCommand`**（仍花 1 回合、仍进敌方阶段、仍受 `stock` 限制、交易不激怒） | 交易规则一字不改，只换入口 |
| 输入屏蔽 | 对话期间屏蔽移动 / 攻击 / 补给 / 地图 / 宝箱 / 背包；`Esc` = 关闭对话；交锋窗口与 `_busy` 期间不能打开对话 | 与 `_atlas` / `_chest_open` 同级处理 |
| 计时器 | 对话期间 `ExtractTimer` 停表（`_sync_extract_timer` 加 `not _dialogue_open`）；对话本来不能在 `_window_active` 打开 | 防止站信标开对话白嫖读条 |
| 已读记录 | `DialogueModel.read` 记 `"<dialog>:<node>:<option>"`（会话内，不存档）；已读选项变灰 | 巫师三式"已读过"的轻量版；项目无跨进程存档 |
| 关闭方式 | 选到 `action: "end"` 的选项 / `Esc` / 点关闭按钮；关闭即回到玩家回合 | |

### 3.4 表现层规格（黑边 / 面板 / 颜色）

- 节点：`scenes/battle.tscn → Root/DialogueLayer`（全屏 `Control`，`mouse_filter = STOP`，初始隐藏）；由 `scenes/battle.gd` 持有开关，或独立 `scenes/ui/dialogue_layer.gd`（`GxControllerNode` 子节点）。
- **黑边（letterbox）**：`TopBar` / `BottomBar` 两条 `ColorRect`，色 `#0b0d10`，高度 `0 → 72px`（画布 1280×720 的 10%），Tween `0.22s` ease-out 滑入；关闭 `0.16s` 滑出。可见画面高度收窄到 ~80%（16:9 → 约 2.2:1 的宽银幕观感）。`[假设]` 你说的"把上下屏幕黑边收窄"按**"上下各加一条黑边、把可见画面收窄"**理解；若本意是"已有黑边要变窄"请指出（现有战斗画面没有常驻黑边）。
- **压暗**：`Root/Board` 与 `Root/Hud` 的 `modulate` 过渡到 `Color(0.62, 0.62, 0.66)`（压暗 + 轻微去饱和），关闭恢复白色。
- **对话面板**：横跨画面下沿、压在下黑边之上：
  - `Speaker`（NPC 名，金色小字 + 下划细线）＋ `Portrait`（可选：NPC token 放大版——圆底 + glyph「拾」；缺图时用 glyph 圆，不依赖新美术）
  - `Text`：打字机逐字（0.02s/字），点击 / 空格一次跳完；`[PLACEHOLDER]`
  - `Options`：`VBoxContainer` 列表，每项 `Button`，左侧菱形标记：金色 ◆ = 新 / 可交付，灰色 ◇ = 已读，白色 · = 普通
  - `Hint`：「↑↓ 选择 · Enter 确认 · Esc 离开」
- **键盘 + 鼠标**：↑/↓ 移动高亮，Enter/空格确认，数字 1-9 直选，Esc 关闭；鼠标点击选项。
- **音效**：进入/翻页/选项确认可选挂 `AudioManager.play_sfx`，无素材则留空（项目目前无对话音效素材）。
- **进场顺序**：E 按下 → 黑边滑入 + 棋盘压暗 + 面板淡入 → 显示根节点；关闭反向。动画期间输入锁 0.15s。

### 3.5 数据表：`core/data/dialogue_catalog.gd`

```gdscript
class_name DialogueCatalog
extends RefCounted
## 对话表：以中立者 kind 为 key（与 NeutralCatalog 对齐）。
## 节点：{text, options: [{id, text, goto?, action?, item?, task?, condition?, tone?}]}
## 条件（condition 字典，全部满足才显示选项 / 才回落到该开场）：
##   item: 持有道具 def_id（背包或保险箱）      task: 委托 id
##   task_status: 进行中 / 可领取               flag: BattleModel.has_flag(name)
##   stock: "left" 交易余货 > 0                  read: false 仅未读时显示
## 动作（action）：
##   goto 跳节点 | end 结束 | trade 交易（关闭对话后执行 TradeNeutralCommand）
##   deliver 交付任务道具（扣 1 件 + 完成委托 + 发奖励）| accept_task | set_flag | give
const DIALOGUES := {
	"scavenger": {
		"speaker": "拾荒客",
		"glyph": "拾",
		"start": "root",
		"nodes": {
			"root": {
				"text": "别站在风口。你身上有我要的东西吗？没有的话，看看货也行。",
				"options": [
					{"id": "deliver_floppy", "text": "交付：黑色软盘阵列。", "action": "deliver",
						"item": "black_floppy", "task": "archive", "goto": "deliver_ok"},
					{"id": "trade", "text": "看看你的货。", "action": "trade",
						"condition": {"stock": "left"}},
					{"id": "rumor", "text": "这一带有什么值得跑的？", "goto": "rumor"},
					{"id": "leave", "text": "走了。", "action": "end"},
				],
			},
			"rumor": {
				"text": "旧井口往下是沉降货舱，限时。带够回合再下去，别贪。",
				"options": [{"id": "back", "text": "明白了。", "goto": "root"}],
			},
			"deliver_ok": {
				"text": "……货真价实。答应你的东西拿好。",
				"options": [{"id": "ok", "text": "成交。", "action": "end"}],
			},
		},
	},
}
```

**条件与选项规则**
- 选项按顺序求值：`condition` 全部满足 + `action` 的专属条件（`deliver` 要"委托已接取 + 持有道具"；`trade` 要"余货 > 0"）→ 不满足就不显示。
- 交付选项**永远排在最上面**并用金色（可交付 / 新）；已读的普通选项变灰。
- 根节点开场可按条件选：`stock` 用尽时 `trade` 选项消失；如果某节点没有任何选项，自动补一个 `action: end`「离开」兜底（防止死胡同）。
- 文本上限：单节点 ≤ 3 行短句（1280 宽下 ~60 字/行），避免长段阅读破坏"电影感"。`[PLACEHOLDER]`

### 3.6 与任务系统的对接（交付型委托）

当前 `OperationsCatalog.TASKS` 只有 4 种统计型 `metric`（`extract` / `items` / `search` / `value`），交付型任务是新增的第 5 种：

| 项 | 规则 |
|---|---|
| 任务字段 | `{"kind": "交付", "metric": "deliver", "item": "<def_id>", "target": 1, "npc": "scavenger"}`；可选 `reward_items` |
| 新增样例（`[PLACEHOLDER]`） | `archive`「会说话的软盘」：勘探组，`brief`「旧矿区的归档盘落进了封锁区。把它交给矿区的拾荒客，他知道谁在收。」`objective`「把黑色软盘阵列交给拾荒客」`metric: deliver` `item: black_floppy` `target: 1` `reward: 1400` `requires: survey` |
| 为什么用现有两件红品 | `black_floppy`（2×3）与 `kings_crown`（3×4）在 `LootCatalog.ITEMS` 里已标 `tag: "任务"` 且当前**没有任何任务用到**；`black_floppy` 2×3 只有 9 格安全箱能保底，`kings_crown` 3×4 永远塞不进安全箱（必须活着带出）——两件都是天然的交付型任务载体。本期先落 `archive` 一条，`kings_crown` 留给后续友好 NPC 或主线。 |
| 接取与追踪 | 与其他委托一样在委托板接取 / 追踪；`OperationsModel.status` 的「可领取 / 进行中」语义沿用（交付成功后直接结算，不再需要回大厅点领取） |
| 交付条件 | 委托状态 == 进行中 && `metric == "deliver"` && 持有 `item` ≥ 1（查背包优先，其次安全箱）&& 背包放得下奖励（若发物品） |
| 交付效果 | 扣 1 件道具（背包或安全箱；若在 `loadout` 中同步剪枝）→ `progress[id] = target` → `claimed.append(id)`（或走现有 `claim` 语义）→ `credits += reward`（+ 可选物品 `auto_place` 进背包，放不下则整笔拒绝、不扣道具）→ `OperationsModel.notify_changed()` → `BattleLogEvent(kind="task")` → 棋盘浮字/横幅「委托完成 · 会说话的软盘」 |
| 为什么不走 `RaidFinishedEvent` | 交付发生在局内，不应要求活着撤离（否则中途死亡 = 交了白交）；直接结算，委托板同步显示已完成 |
| `OperationsSystem._finished` | `metric == "deliver"` 的任务不参与撤离结算累加（`metrics.get("deliver", 0)` 永远 0，天然不累加，无需特判；但 `objective` 类任务进度上限保护仍在） |
| 奖励物品 & 上限 | 奖励只发信用 +（可选）物品；不直接发装备/穿装备（守住 §3.3 的战力边界） |

### 3.7 与拾荒客既有规则的关系（零回归）

| 旧行为 | 新行为 |
|---|---|
| 站相邻按 `E` → 直接 `TradeNeutralCommand` | 站相邻按 `F` → 开对话 → 选「看看你的货」→ 关对话 + `TradeNeutralCommand`（同一命令、同一 1 回合、同一 `stock`、同一"交易不激怒"） |
| HUD 提示：`E 交易 拾荒客：给 1 件消耗品 → 换 1 件绿品（余 N · 花 1 回合）` | HUD 提示：`F 交谈 拾荒客（余 N · 交易花 1 回合）`；对话根节点承担原来的"规则说明" |
| 货换完：`E` → `TradeNeutralCommand` 拒绝并日志「货已经换完了」 | 货换完：根节点 `trade` 选项消失；根节点文本可换成"货没了"版本（按 `stock` 条件选开场节点） |
| 被激怒后：`neutral_by_id` 为空 / 在 `_enemies` | 不能对话（`F` 无反应，与旧行为一致：原 `_try_trade` 也找不到 `_neutrals` 里的它） |
| `TradeNeutralCommand` 自身 | **不改**（保持单一职责与既有测试） |

**是否新增友好 NPC**（`prospector 勘探员`）：`NeutralCatalog` 已有 `temper`/`trade`/`flee_hp_ratio` 等字段，新 kind 可配置为"无交易、有对话、被打也激怒、血量低会逃"。但它要求 `RaidRoom.NEUTRALS`、`EXTRAS` 加 kind、工作台画笔与关卡 `.tres` 摆点、三图测试断言更新——**建议 P2（对话系统在拾荒客上验证后再加第二类 NPC）**。`[假设]` 本期只做拾荒客对话。

### 3.8 系统交互矩阵（对话）

| 交互对 | 定性 | 说明 |
|---|---|---|
| 对话 × 回合 / 敌方阶段 | intended | 对话、选项、关闭全 0 回合；世界静止；不触发 `AdvanceRaidCommand` |
| 对话 × 交易 | intended | `trade` 选项 = 先关对话，再 `TradeNeutralCommand`（1 回合，进敌方阶段） |
| 对话 × 拾荒客三态机 | intended | 只有 `_neutrals`（和平）可对话；被激怒迁入 `_enemies` 后不可对话；冷静回 `_neutrals` 后恢复 |
| 对话 × 委托板 | intended | offer 委托状态实时同步；`deliver` 型在对话内完成并领奖；`OperationsSystem._finished` 不参与 |
| 对话 × 保险箱 | intended | 交付查背包优先、安全箱其次；`kings_crown` 永不进安全箱 → 大件必须活着带出 |
| 对话 × 黑边 / 输入 | intended | 对话期间屏蔽移动 / 攻击 / 补给 / 地图 / 宝箱 / 背包；`Esc` 关闭；黑边滑入期间锁输入 0.15s |
| 对话 × 宝箱面板 / 地图 / 暂停 / 报告 | intended | 互斥：任一打开时 `F` 不触发对话；对话打开时这些不响应 |
| 对话 × 计时器 | intended | 对话期间 `ExtractTimer` 停表（`_dialogue_open` 条件）；`ChestSearchTimer` 本来依赖 `_chest_open` |
| 对话 × 背包 / 武器 | intended | 对话不发即时战力：奖励物品进背包不自动装备；换装仍走 §2.4 |
| 对话 × 已读状态 | acceptable | `DialogueModel.read` 会话内有效，不跨进程存档（项目无跨进程存档） |
| 对话 × 副本 | intended | 拾荒客点位在主图；进副本后无 NPC 可对话；回主图恢复 |

### 3.9 失败信号（试玩前写死，`[PLACEHOLDER]`）

| 观测量 | 红灯 | 说明 |
|---|---|---|
| 遇到和平 NPC 后按 `F` 交谈的比例 | < 40% | 入口提示不清（HUD「F 交谈」不够显眼） |
| 接取了 `deliver` 委托且持道具的玩家中，选交付选项的比例 | < 50% | 交付选项不显眼 / 条件不可发现 |
| 对话平均停留选项数 | < 2 就退出（跳过率 > 70%） | 文本太长 / 无信息量 / 黑边动画太慢 |
| 改造后交易参与率 ÷ 改造前交易参与率 | < 60% | 交易被藏太深，原 `E 直接交易` 的用户流失 |
| 对话局中回合数变化 / 敌方阶段推进 | 任意 > 0 | bug：输入/回合推进未屏蔽 |
| 黑边期间误触移动 / 打开其他面板 | > 5% 对话 | bug：输入屏蔽或动画锁未生效 |
| 能说对「金色选项=可交付、灰色=已读」的玩家比例 | < 70% | P4 颜色语义失败 |

### 3.10 Tuning levers

| 想调什么 | 位置 |
|---|---|
| 对话文案 / 节点 / 选项 / 条件 | `core/data/dialogue_catalog.gd` |
| 黑边高度与速度 | `DialogueLayer.BAR_RATIO`（0.10）/ `TWEEN_IN`（0.22s）/ `TWEEN_OUT`（0.16s） |
| 打字速度 | `DialogueLayer.TYPE_SPEED`（0.02s/字） |
| 选项颜色语义 | `DialogueLayer` 的 `TONE_NEW / TONE_READ / TONE_NORMAL` 常量 |
| 交付型委托数值 | `OperationsCatalog.TASKS`（`archive` 的 `reward` / `requires` / `item`） |
| 对话触发范围 | 与 `neutral_near(pos, 1)` 一致（曼哈顿 ≤ 1） |

---

## 4. 跨系统交互矩阵（三系统 × 现有系统）

| 交互对 | 定性 | 说明 |
|---|---|---|
| 保险箱 × 局内背包面板 | intended | 安全箱网格是 Tab 面板的一部分；打开面板时宝箱/撤离计时停表 |
| 保险箱 × 换装 | intended | 换装只读装备槽与背包；安全箱物品不参与 |
| 保险箱 × 对话交付 | intended | 交付查持有：背包 → 安全箱 |
| 换装 × 对话 | intended | 互斥面板；对话奖励不自动装备 |
| 换装 × 安全箱 | intended | 安全箱不能放"已穿的装备"（槽位 1 个格，不放网格） |
| 三系统 × 副本快照 | acceptable | 安全箱独立、装备槽/RigModel 本就不在快照、对话模型不存快照（进副本前必须关闭对话） |
| 三系统 × 双时钟（主图 + 副本） | intended | 换装耗 1 回合用 `AdvanceRaidCommand` 自动适配当前时钟；对话 0 回合；保险箱 0 回合 |
| 三系统 × `_busy` / 交锋窗口 | intended | 面板/对话在 `_busy` 或 `_window_active` 期间不可打开；换装在窗口内不可发生（面板打不开） |
| 三系统 × 现有 26 套测试 | acceptable | 新增 3 套（`test_vault` / `test_gear_swap` / `test_dialogue`）；改 `test_loot_inventory` 的 6×4 锁死为"标准背囊 6×4 时为 300×204"；`test_operations` 补第 4 设施与 `deliver` 任务；`test_biome_npc` 补"交易入口改为对话"的集成断言 |

---

## 5. 架构落点清单（确认后按 `ARCHITECTURE.md` §4 落地）

> 所有新增 Model / System 必须在 `core/game_architecture.gd::_on_register()` 注册；`ARCHITECTURE.md` §1 决策表按行补索引（只加索引不抄正文）。

| 层 | 新增 / 改动 | 说明 |
|---|---|---|
| 数据 | `core/data/vault_catalog.gd`（新） | `VAULT_SIZES` 四档规格、名称、颜色等级；`OperationsCatalog.FACILITIES` 加 `vault` 行；`OperationsCatalog.effect("vault", level)` |
| 数据 | `core/data/dialogue_catalog.gd`（新） | §3.5 结构；拾荒客对话；交付型委托相关文本 |
| 数据 | `core/data/field_kit.gd` | `GEAR` 第 4 行背包 3 件、`SLOTS` 第 4 项；`LootCatalog.item_def` 的 kit tier 映射扩 1 项 |
| 数据 | `core/data/loot_catalog.gd` | `CONTAINERS` 装备掉率字段（蓝 8 / 紫 15 / 金 20）；`items_of_tier` 或 `LootSystem` 支持 `gear` 抽取 |
| 数据 | `core/data/operations_catalog.gd` | `TASKS` 加 `archive`（`deliver` 型）；FACILITIES 加 `vault` |
| 模型 | `core/models/vault_model.gd`（新） | `extends GridModel`；`apply_level(level)` 设尺寸；注册 |
| 模型 | `core/models/dialogue_model.gd`（新） | `active / npc_id / dialog_id / node_id / read`；`revision`；注册 |
| 模型 | `RigModel` | `PORTS` 加 `pack`；`sockets` 随 `PORTS.size()` 生成；`current()` 不改三槽语义（背包槽单独读取） |
| 模型 | `BackpackModel` | 已是 `GridModel`，尺寸可改；`DEFAULT_WIDTH/HEIGHT` 仍是 6×4；新增 `set_size(w, h)` 或在命令里直接改并 bump |
| 模型 | `BattleModel` | 少量 API：`set_kit_slot(slot, index)`（局内换装同步 `kit` 分量）；`gear` 相关不改快照语义 |
| 系统 | `core/systems/dialogue_system.gd`（新） | 选项条件求值、选项列表构造、动作执行的分发（纯规则，不碰节点） |
| 系统 | `OperationsSystem` | `_finished` 对 `deliver` 型天然不累加（`metrics` 无该键）；无需特判，补断言锁死 |
| 系统 | `InventorySystem` | 复用 `plan_repack`；换背包校验可加 `can_fit_all(w, h, items)` 轻封装 |
| 命令 | `core/commands/vault_move_command.gd`（新） | 背包 ↔ 安全箱（复用 `plan_drop_between` / `apply_drop_between`） |
| 命令 | `core/commands/gear_swap_command.gd`（新） | 局内换装：校验槽位 / 容量 / 护甲 HP 规则；成功耗 1 回合（`AdvanceRaidCommand`）；win 阶段 0 回合 |
| 命令 | `open_dialogue_command.gd` / `choose_dialogue_command.gd` / `close_dialogue_command.gd`（新） | 对话三件套；`choose` 内处理 `deliver` / `trade` / `goto` / `end` / `accept_task` |
| 命令 | `finish_raid_command.gd`（改） | 报告加 `vault_names` / `vault_value`；失败清理循环保持不变（只遍历背包，安全箱天然保留） |
| 命令 | `operations_command.gd`（改） | `upgrade("vault")` 时同步 `VaultModel.apply_level` |
| 命令 | `rig_command.gd`（改） | 初始配发 10 件；`rig.accepts` 适配第 4 槽；局内仍由 `GearSwapCommand` 处理（`RigCommand` 继续拒绝行动中改装备） |
| 事件 | `DialogueUpdatedEvent`（可选） | 也可只靠 `DialogueModel.revision` bind；若表现层需要"对话结束"事实再加 |
| 表现 | `scenes/battle.tscn` + `scenes/battle.gd` | `Tab` 输入分流；交互键 `F` 全部走 `_settings.key_name("交互")` 绑定（原 `E` 分支全改）；`_inventory_open` / `_dialogue_open` 状态与互斥；`_sync_extract_timer` 加两条件；挂 `InventoryPanel` 与 `DialogueLayer` 节点；HUD `_neutral_prompt` 改「F 交谈」；`NextBox` 文案改「F 切换箱子」；`SettingsModel.KEYS` 改名「搜索」→「交互」、默认 `KEY_F`、`allowed()` 扩 `KEY_TAB`；`settings_panel` / `test_menu_flow` 键位断言同步 |
| 表现 | `scenes/ui/inventory_panel.gd/.tscn`（新） | 4 槽 + 背包网格 + 安全箱网格 + 快捷补给 + 提示；复用 `GridDragController` / `GridGridView` |
| 表现 | `scenes/ui/dialogue_layer.gd/.tscn`（新） | 黑边 Tween、压暗、打字机、选项列表（颜色语义 / 键盘鼠标） |
| 表现 | `scenes/ui/grid_view.gd` | 网格尺寸随模型刷新（已支持 `grid_width/grid_height` 导出；补 `sync_from_model` 或调用点） |
| 表现 | `scenes/main.gd` + `scenes/main.tscn` | 仓库页加安全箱窗口（可拖入仓库/背包）+ 第 4 装备槽（背包）；背包窗口尺寸随 `BackpackModel` 刷新 |
| 表现 | `scenes/ui/operations_panel.gd` | 已核查：设施卡按 `OperationsCatalog.FACILITIES.size()` 循环渲染（`operations_panel.gd:191`），`vault` 加行即自动出现卡片，只需确认卡片布局不按 3 项硬编码 |
| 测试 | `tests/test_vault.gd`（新） | 四档尺寸、放入/取出/交换、失败全损与保险箱保留及报告（v1.4 起含四槽装备损失 `gear_names`）、任务 metric 不计入、副本往返不动安全箱、升级尺寸同步 |
| 测试 | `tests/test_gear_swap.gd`（新） | 1 回合成本、护甲 HP `min` 规则、核心即时、主武器共振色 / 空手补装、背包缩容拒绝 / 扩容重排、win 阶段 0 回合、失败交换不动状态 |
| 测试 | `tests/test_dialogue.gd`（新） | 选项条件过滤、已读变灰、交付扣道具与发奖、交易选项走 `TradeNeutralCommand`、副本/死亡/0 回合断言、输入屏蔽（真实场景按键） |
| 测试 | `tests/test_loot_inventory.gd`（改） | 三网格 48px / 300×204 的断言改为"标准背囊 6×4 时"，补 6×3 / 6×5 断言 |
| 测试 | `tests/test_operations.gd`（改） | 第 4 设施卡片、`upgrade("vault")` 效果、`deliver` 型任务状态流转 |
| 测试 | `tests/test_biome_npc.gd`（改） | `F` 入口改对话后：和平可对话 / 激怒不可对话 / 交易仍 1 回合 |
| 文档 | `docs/design/rulebook.md`、`ARCHITECTURE.md` §1、`README.md`、`EDITOR.md` | 已补规则正文、决策表索引、操作说明（Tab 背包 / F 交互 / 保险箱 / 对话） |

---

## 6. 分期落地（一次一个系统，每期独立跑门禁）

| 期 | 内容 | 依赖 | 改动面 | 备注 |
|---|---|---|---|---|
| **P1 · 保险箱** | `VaultModel` + 工坊第 4 设施「保险库」+ 局内安全箱网格（可先放在宝箱/背包窗口旁，或并入 Tab 面板的雏形）+ 失败报告 + `test_vault` | 最小：网格/设施/结算三处 | 小 | 最早能验证"保底是否掏空死亡惩罚" |
| **P2 · 局内背包换装** | Tab 面板（4 槽 + 背包 + 安全箱）+ `GearSwapCommand` + `RigModel` 第 4 槽 + 背包 6×3/6×4/6×5 + 装备掉率 + `test_gear_swap` | 依赖 P1 的安全箱网格（同一面板）；改 `test_loot_inventory` 尺寸锁死 | **最大**：4 槽、尺寸可变、UI 面板、交互互斥 | 风险点：`kit`/`Vector3i` 不动（已论证）；6 列宽固定只改高度以控制 UI 返工 |
| **P3 · 电影化对话** | `DialogueModel/System/Command` + `DialogueCatalog`（拾荒客）+ 黑边 `DialogueLayer` + `deliver` 型委托 `archive` + `E` 入口改造 + `test_dialogue` | 依赖现有 `NeutralCatalog` / `OperationsModel`；与 P1 的保险箱（交付查安全箱）有一处联动 | 中：新 UI 层 + 任务扩展 + 交易入口回归 | 友好 NPC「勘探员」与 `kings_crown` 交付留到 P4（需工作台画笔 + 点位） |

**为什么这个顺序**：保险箱只需要"一个新网格模型 + 一行设施 + 一行结算"，先落地就能验证最大的设计风险（保底是否破坏 P3）；换装改动面最大，放在网格/面板基础设施之后；对话独立但与换装共用"局内面板互斥"约定（`_chest_open / _atlas / _pause_open / _inventory_open / _dialogue_open` 统一成一个 `_panel_blocking()` 判定最好一次写对，避免每加一个面板就漏一条输入分支）。

---

## 7. 待确认（只留真正会改方向的，附我的默认）

| # | 问题 | 我的默认（推荐） | 备选 | 影响面 |
|---|---|---|---|---|
| Q1 | 保险箱 2/4/6/9 含义与获取 | **2/4/6/9 = 1×2 / 2×2 / 2×3 / 3×3 格数；驻地工坊新增「保险库」4 档（绿/蓝/紫/金），信用升级 500/1000/1500（累计 3000），初装 1×2 可用** | B. 初始直接给 2 格，升级需「保险箱扩容」金品 + 信用；C. 只做 2 格不做 4 档 | 工坊表、设施 UI、数值 |
| Q2 | 失败后安全箱物品去哪 | **留在安全箱里（大厅仓库页展示安全箱窗口，可拖进仓库）**；报告单列「保险箱保留 N 件 / 价值 X」 | B. 自动并入仓库（放不下留安全箱） | 结算命令、大厅仓库页 UI |
| Q3 | 换装回合成本 | **替换装备 = 1 回合（进敌方阶段）；整理 / 安全箱存取 = 0 回合** | B. 全部 0 回合（纯免费）；C. 每局首次免费、之后 1 回合 | 换装命令、平衡 |
| Q4 | 可换背包做到什么程度 | **只改行数 6×3 / 6×4 / 6×5 三档（6 列宽不动），背包槽独立于 `BattleModel.kit`，默认「标准外勤包」6×4**；`big_pack` 仍是金品战利品 | B. 不做可换背包（只换护甲/武器/核心）；C. 把 `big_pack` 做成 2×2 大背包装备（要改装备槽为 2×2，改动大） | 装备模型、网格尺寸、UI、测试锁死 |
| Q5 | `Tab` 与宝箱「切相邻箱」冲突 | **已确认（2026-12-29）：`Tab` 只开/关背包；宝箱「切相邻箱」并入交互键 `F`**（面板开着时按 `F`：有多个相邻箱则切下一个，只有一个则关箱；`Esc`/关闭按钮随时关；`NextBox` 文案改「F 切换箱子」，`EDITOR.md` 同步） | B. 切箱另设 `Q` | 输入分流、操作文档 |
| Q6 | 交互键与对话入口 | **已确认（2026-12-29）：所有世界内交互统一为一个键 `F`**（原 `E` 的搜箱 / 副本进出 / 交谈全部并入；`SettingsModel` 的「搜索」动作改名「交互」、默认 `KEY_F`）；`F` 打开对话，「交易」作为对话选项（关闭对话后走原 `TradeNeutralCommand`，仍 1 回合）；`Esc` 关闭；对话内的选项选择用鼠标 / ↑↓+Enter | B. 交易独立键；C. 保留 `E` | 输入分流、HUD 提示、回归测试、设置面板键位表 |
| Q7 | 首批对话 NPC 范围 | **只做和平拾荒客对话 + 1 条 `deliver` 型委托（`archive` 交黑色软盘阵列）** | B. 同时新增友好 NPC「勘探员」（需 `RaidRoom.NEUTRALS/EXTRAS`、工作台画笔、三图点位、测试） | 关卡工具、点位数据、测试 |
| Q8 | 交付型委托接取后是否自动结算 | **是：对话里交付即完成并直接发奖励（信用 + 可选物品），委托板同步「已完成」** | B. 交付后仍需回大厅委托板点领取 | 任务系统、委托板 UI |

> 其余已随 2026-12-29 确认一并成立：① 黑边 = 上下各加 10% 黑条把**可见画面收窄**（如果你说的"把上下屏幕黑边收窄"是指别的效果，请纠正）；② 本期**不做**跨进程存档，安全箱/对话已读/已接委托仍是会话内状态（与项目现状一致）。

---

## 8. 证据与边界

- 现状依据（已读）：`README.md`（v1.1 模块表、验证基线）、`ARCHITECTURE.md`（分层红线、§1 决策表、§4 升级路径）、`agent.md`（项目约定、4.7 写守卫、4.8 流程规则）、`docs/design/rulebook.md`（§0 支柱、§1.7 中立者、§4 搜刮、§6 失败信号、§7 待确认）、`core/data/{loot_catalog,field_kit,neutral_catalog,operations_catalog}.gd`、`core/models/{battle_model,rig_model,grid_model,operations_model}.gd`、`core/commands/{finish_raid_command,rig_command,trade_neutral_command,operations_command,use_consumable_command}.gd`、`scenes/battle.gd`、`scenes/main.gd`、`tests/test_loot_inventory.gd`。
- 与规则书 §4 既有口径的关系：规则书 §4 写"背包 6×4=24 格起（可升 1 次 +8 格）；安全箱 1×2（死亡保留其中物品）"——§4 的"安全箱 1×2"与本提案四档规格的**最低档**一致；"背包可升 1 次 +8 格"在本提案中被"可更换背包三档（6×3/6×4/6×5）"取代（正式落地时需改 §4 正文并在 §7 待确认记一条裁定）。`[假设]` 若你想保留"+8 格"的数值，可把三档改为 6×4 / 6×5（+6）/ 6×6（+12）。
- 全部数值 `[PLACEHOLDER]`：保险库成本 500/1000/1500、装备掉率 8/15/20%、交付委托奖励 1400、黑边 10%、打字速度 0.02s/字、换装 1 回合——**未经任何试玩**；每个都给了杠杆与失败信号。
- 落地状态：见 §9 落地记录。已核查：`operations_panel.gd` 按 `FACILITIES` 循环渲染设施卡；`settings_panel.gd` 键位列表遍历 `SettingsModel.KEYS`（加 `"背包": KEY_TAB` 会自动多一行，`SettingsModel.allowed()` 需扩 `KEY_TAB`）；`battle.gd:1277` 的 `NextBox` 文案与 `battle.tscn:405` / `EDITOR.md:77` 写死 `Tab` 切箱，Q5 选 A 时需同步改。

---

## 9. 落地记录（2026-12-29，P1 → P2 → P3 全部完成）

门禁：`scripts/verify.sh` → `GATE: PASSED (29 suites, clean startup)`（12 gd-common + 17 项目层）；`--import` 无 SCRIPT ERROR / Parse Error。**无真人试玩**。

### 9.1 各期落地文件

| 期 | 新增 | 改动 |
|---|---|---|
| **P1 保险箱** | `core/data/vault_catalog.gd`、`core/models/vault_model.gd`、`core/commands/vault_move_command.gd`、`tests/test_vault.gd` | `core/game_architecture.gd`（注册 `VaultModel`）、`core/data/operations_catalog.gd`（`FACILITIES` 加 `vault` 行 + `effect("vault", level)`）、`core/commands/operations_command.gd`（升级同步 `apply_level`）、`core/commands/finish_raid_command.gd`（报告 `vault_names/vault_value`）、`core/data/operations_model.gd`、`scenes/ui/operations_panel.gd`（设施卡循环自动出现）、`scenes/main.gd` + `main.tscn`（仓库页 `%VaultGrid` / `%VaultSummary` 保险箱窗口；`accept_sources` 白名单）、`scenes/battle.gd::_show_report()`（报告单列「保险箱保留 N 件 / 价值 X」） |
| **P2 局内背包与换装** | `core/commands/gear_swap_command.gd`、`scenes/ui/inventory_panel.gd` + `inventory_panel.tscn`、`tests/test_gear_swap.gd` | `core/data/field_kit.gd`（`SLOTS` 四槽 / `GEAR[3]` 三档背包 / `PACK_SIZES` / `DEFAULT_PACK` / `pack_size` / `valid(slots, pack)` / `names`）、`core/models/rig_model.gd`（`PORTS` 四槽 / `PACK_PORT` / `current_pack()`）、`core/models/backpack_model.gd`（`apply_pack(pack)`）、`core/systems/inventory_system.gd`（`repack_all(items, w, h) -> {ok, placements}`、`plan_repack` 早退优化）、`core/models/battle_model.gd`（`set_kit_slot(slot, index)`，`kit` 仍 `Vector3i`）、`core/data/loot_catalog.gd`（`CONTAINERS.gear_chance` 蓝 8 / 紫 15 / 金 20、`gear_pool()` 10 件 `kit_*`）、`core/systems/loot_system.gd`（`roll_def_ids` 命中替换一件）、`core/commands/rig_command.gd`（初始配发 12 件：4 槽 × 3 件，穿 4 入 8、大厅换背包）、`core/models/settings_model.gd`（`KEYS["背包"] = KEY_TAB`、`allowed()` 扩 `KEY_TAB`）、`scenes/ui/settings_panel.gd`（键位表随 `KEYS` 自动多一行）、`scenes/battle.gd`（`Tab` 开关面板、互斥、停表、面板拖拽 / 双击）、`scenes/battle.tscn` + `scenes/main.tscn`、`scenes/ui/battle_board_view.gd`、`scenes/main.gd`（大厅第 4 槽 / 背包窗口尺寸随模型）、`tests/test_loot_inventory.gd` / `test_sector_six.gd` / `test_field_flow.gd` / `test_menu_flow.gd`（尺寸锁死与键位） |
| **P3 电影化对话与交付** | `core/data/dialogue_catalog.gd`、`core/models/dialogue_model.gd`、`core/systems/dialogue_system.gd`、`core/commands/open_dialogue_command.gd` / `choose_dialogue_command.gd` / `close_dialogue_command.gd`、`scenes/ui/dialogue_layer.gd` + `dialogue_layer.tscn`、`tests/test_dialogue.gd` | `core/game_architecture.gd`（注册 `DialogueModel` / `DialogueSystem`）、`core/data/operations_catalog.gd`（`TASKS.archive` `deliver` 型）、`core/data/neutral_catalog.gd`（拾荒客说明改为按 F 交谈）、`scenes/battle.gd`（`F` 打开对话、`_dialogue_open` 互斥与停表、`_refresh_dialogue_ui`、对话中只放行 Esc 与 `handle_key`、交易选后关面板并走 `_after_player_action`）、`scenes/battle.tscn`（挂 `DialogueLayer` 由代码实例化）、`tests/run_all.sh`（SUITES 追加 `test_sector_six` / `test_operations` / `test_vault` / `test_gear_swap` / `test_dialogue`） |

### 9.2 与提案的偏差（以落地代码为准）

| # | 提案 | 落地 | 原因 |
|---|---|---|---|
| 1 | `VaultCatalog.VAULT_SIZES` | 常量名 `VaultCatalog.SIZES`；另有 `size_of / cells_of / name_of`（`name_of(1)` =「1×2（2 格 · 绿阶）」） | 文案集中一处，HUD / 报告 / 工坊 / 测试共用 |
| 2 | 大厅换背包「旧背包回到新物品腾出的背包格」 | 大厅 `RigCommand` 换背包：旧背架回**来源格**（仓库来源→仓库；背包来源→背包并整批重排；`prospective` 仅在 `src=="backpack"` 时并入 `old_pack_items`）；局内 `GearSwapCommand` 才走「旧装备回新装备腾出的背包格」 | 大厅三张网格并存，来源格语义与其他装备槽（`RigCommand` 现有行为）一致，不会把旧包塞进仓库来源的交换里 |
| 3 | 局内双击装备槽 = 卸入背包 | **局内不允许卸下槽位**（`GearSwapCommand` 只有 `backpack → 槽位`）；卸下只在大厅做（`RigCommand` / 双击槽位入仓库） | 前三槽卸下会让 `BattleModel.kit` 分量变 −1（护具无 HP 口径、主武器共振判定失效）；换装已改为 0 回合（见 §9.4），「卸下」不再有回合漏洞但保留禁令以守住 `kit` 合法性 |
| 4 | 装备掉率走容器 `drops` 数组加 `{"tier": "gear", "weight": N}` | 容器新增独立字段 `gear_chance`（百分数 8/15/20），`LootSystem.roll_def_ids` 按品质抽完后掷一次，命中**替换**其中一件为 `gear_pool()` 随机一件 | 保持 `drops` 权重语义（总和 100）不变、`count` 范围不变，不破坏现有掉落权重测试 |
| 5 | `DialogueCatalog` 只写 `start` | 加 `empty_start`（货换完时用 `root_empty`）；选项 `deliver` 置顶、空选项自动补「离开」兜底；`DialogueModel` 只有 `revision` 绑定（没有独立 `DialogueUpdatedEvent`） | 拾荒客余货 0 时根节点换词 + 去掉 `trade` 选项；表现层只需 `bind(revision)` 刷新 |
| 6 | 黑边固定 72px（1280×720 画布 10%） | 按**当前视口画面高度 × `BAR_RATIO`（0.10）** 动态计算（`DialogueLayer._bar_height`）；Tween 改 `offset_bottom / offset_top / modulate:a` | 项目拉伸模式为 canvas_items + expand，窗口非 16:9 时视口高度会变；固定像素会错位；纯逻辑测试根视口 1280×720 下高度 128px（画面高度 10%） |
| 7 | 对话内键盘只写 `↑↓ + Enter` | `handle_key` 同时把 `W/S` 当 ↑↓；打字中 `Enter/空格` 只跳完打字，再按才确认；`LOCK_TIME = 0.15s` 期间不吃键；`present(signature, ...)` 同签名不重播 | 与 WASD 移动键位一致；防止黑边滑入期间误触 |
| 8 | `F` 输入分流分散在各 `_try_*` | `battle.gd::_input` 顶部先判 `_dialogue_open`（只放行 Esc → `_close_dialogue()` 与 `handle_key`，其余一律 `set_input_as_handled()`）与 `_inventory_open`（只认 Tab / Esc）；`F` 分支末位 `_try_trade()` 换成 `_open_dialogue()`；`NextBox` 文案 `"%s  切换箱子  i/n"` 用 `key_name("交互")` | 一处拦截比每个分支各加条件更不容易漏；改键后文案自动跟着走 |
| 9 | `ChooseDialogueCommand` 的 `trade` 直接发交易 | 先 `_end()` 关闭对话（`active=false`）再 `send_command(TradeNeutralCommand.new(npc_id))`，`traded = true`；表现层见 `traded` 时 `_close_dialogue_ui()` + `_after_player_action()` | 复用原交易命令的回合推进 / 敌方阶段 / 日志；对话面板不留在敌方阶段上 |
| 10 | `test_dialogue` 只做纯逻辑 | 除规则断言外增加 `_test_layer`（黑边滑入 / 打字机 / 已读变灰 / 键盘与鼠标 / 同签名不重播）与 `_test_scene`（`change_scene_to_file("res://scenes/battle.tscn")`，真实走 3 步 → `F` 对话 → 等黑边 → `W` 导航 → `Tab`/`M` 被屏蔽 → `Esc` 关闭后 `W` 恢复移动 → 再 `F`→`Enter` 交易） | 门禁要求真实输入走一条核心循环；纯逻辑 mock 不算验证 |
| 11 | 其他 | `BackpackModel.DEFAULT_WIDTH/HEIGHT` 仍 6×4；`LootCatalog` 的 `big_pack` / `vault_ext` 未动（仍是金品战利品，不是装备）；`BattleModel._sub_return` 快照不含 `VaultModel` 与 `DialogueModel`；`tests/test_loot_inventory.gd` 的 48px / 300×204 锁死改为「标准背囊 6×4 时」并补 6×3 / 6×5 断言 | 控制改动面与回归风险 |

### 9.3 未落地 / 待后续

- 友好 NPC「勘探员」与 `kings_crown`（疯王的王冠）交付型委托（需 `RaidRoom` 点位、工作台画笔、三图摆点）——留 P4。
- 跨进程存档（安全箱 / 已读记录 / 已接委托仍是会话内状态）；对话音效（无素材）；`big_pack` 2×2 大背包装备方案（Q4 选 A，未做）。
- 全部数值与失败信号阈值仍为 `[PLACEHOLDER]`，未经试玩校准。

### 9.4 后续裁定变更（2026-12-29，落地后）

| 变更 | 内容 | 涉及文件 |
|---|---|---|
| **换装改为 0 回合**（用户指示「装备整理和对话不算回合」，并确认「换装也改成 0 回合，面板内一切操作都免费」） | `GearSwapCommand.TURN_COST` 1 → **0**：成功换装不推进回合、不进敌方阶段、不触发机关、不烧撤离时钟；`battle.gd` 换装成功后**保持面板打开**、提示行显示 `swap.notice`（不再 `_close_inventory()` / `_after_player_action()`）；面板提示行改为「拖装备到槽位替换 · 背包内整理 / 安全箱存取 / 对话都不耗回合」；`test_gear_swap` 全部换装断言改「turn 不变且 phase 仍为 player」，删去 `_flush_enemy()`；规则书 §1 行动列表、§1.14、§3 回合表、§7 #15、§8 证据、版本记录与 README / EDITOR 同步；`TURN_COST` 保留为杠杆（改回 >0 即恢复 1 回合） | `core/commands/gear_swap_command.gd`、`scenes/battle.gd`、`scenes/ui/inventory_panel.tscn`、`tests/test_gear_swap.gd`、四份文档 |
| 初始配发件数更正 | 提案写「10 件」有误：`FieldKit.GEAR` 四槽各 3 件 = 12 件，`RigCommand` 配发穿 4 入 8；文中文案已更正 | `core/data/loot_catalog.gd`（注释）、rulebook / README / EDITOR / 本文档 §9.1 |
| 风险提示 | 免费换装 + 8/15/20% 掉率意味着「捡到即换」零成本；保底规则（护甲 `min` 不回血、主武器不改当前武器色、局内不允许卸下、换背包必须装得下）是仅剩的战力闸门；若试玩发现换装频率过高 / 战力曲线陡增，杠杆见规则书 §7 #15 | — |
