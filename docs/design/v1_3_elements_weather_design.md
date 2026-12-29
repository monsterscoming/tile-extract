# v1.3 现场扩展设计：元素（冰 / 火）、天气、可带进局内的消耗品

> 状态：**已落地（2026-12-29，P1 → P2 → P3 全部完成；Q1–Q11 全部按默认）**　｜　落地记录与偏差见 §11
> 日期：2026-12-29　｜　基线：v1.2 已落地（门禁 29 套件全绿）
> 需求原文：「还要一些消耗道具可以带进局内使用。中后期规划在快捷栏加入冰元素和火元素，应对天气或地形——水按理来说过不去，冻成冰后可以过去，水蒸气也能被变成水然后冻成冰；元素使用希望是远程指定格子。地图中加入天气因素，在任务中用得到。」

---

## 0. 一句话与设计支柱

**Fun hypothesis**：玩家站在一堵「水墙」前，手里有一瓶冷凝罐和一罐燃素——火把水烧成蒸汽（还是过不去）、冰把蒸汽凝回水、再一瓶冰把水冻成桥；每发元素花 1 回合、1 个背包格、1 个快捷栏位，而**天气**（雨 / 雾 / 高温 / 严寒）从开局就在改这三样东西的价目表。最爽的瞬间是：你为了省一瓶冷凝剂，绕远路还是硬冻——而账能算清。

| # | 设计支柱 | 不可妥协的检验标准 |
|---|---|---|
| E1 | **元素是消耗品，不是技能** | 每个元素道具占背包格、占快捷栏位（4 格）、用掉 1 回合、有限数量；不存在"可重复施放"的元素键 |
| E2 | **三态闭环、可逆、可算** | 水 ⇄ 冰 ⇄ 蒸汽 的每次转换有明确入口与剩余拍数（棋盘 / HUD 可见），没有"随机变地形" |
| E3 | **一格一价不变** | 元素只改「这格能不能走 / 这格站上去扣什么」，不改四消、能量、武器循环与敌方阶段 |
| E4 | **天气改价不改盘** | 天气整局固定、开局可见，只改**数值**（持续拍数 / 元素射程 / 视野半径），不随机生成/销毁地形或敌人 |

---

## 1. 事实核查（已读代码，写提案前先对账）

| 事实 | 现状（v1.2 代码） | 与本提案的关系 |
|---|---|---|
| 消耗品表 | `LootCatalog.ITEMS` 里 `tag:"消耗品"` 共 4 件：`tape` 胶带（绿，+15 HP）、`ration` 军粮（蓝，+30 HP）、`ap_mag` 破甲弹（紫，+4 能量）、`molotov` 燃烧瓶（蓝，5 格内全体敌人 20 伤害） | 扩充的基线 |
| 效果表 | `UseConsumableCommand.EFFECTS` 仅 4 条（heal / energy / aoe_damage），无「选格」参数 | 需要加 `target` 与选格模式 |
| 快捷栏 | `SetupBattleCommand.MAX_LOADOUT = 4`；`LoadoutQuery` 按**背包加入顺序**取前 4 件 `tag=="消耗品"`；`1–4` 键（`SettingsModel.SUPPLY_ACTIONS`）触发 `UseConsumableCommand(slot)` | 元素要占这 4 格之一，与恢复品竞争 |
| 掉落池 | `LootSystem.roll_def_ids` 按 tier 从 `LootCatalog.items_of_tier(tier)` 随机抽 | 新物品进 `ITEMS` 即自动进对应档容器掉落，无需改掉落表 |
| 水域现状 | `TerrainCatalog.TERRAINS.water`：`~` 水域**可走**，踏入 +1 回合（`terrain_move_tax`）；`swamp` `%` 挂滞重；`lava` `L` 登记为墙 | **与需求「水按理来说过不去」冲突**（见 Q1） |
| 地形存储 | `BattleModel._terrain: {Vector2i: id}`，进主图快照（`capture_raid_snapshot / restore`）；`BattleSystem.build_tiles` 按 `TerrainCatalog.by_glyph` 铺 | 动态地形用同一字典 + 新计时字典即可随快照冻结 / 恢复 |
| 视野 | `BattleModel.reveal_radius = 9`（大图 >16×10）否则 0；`_reveal()` 按半径圆探索 | 天气「雾」可改这一项 |
| 射程 / 阻挡 | `BattleSystem.is_blocked_cell` = 墙或死亡宝箱；`weapon_cells` 连弩直线截断沿用；`is_free_cell` / `is_free_for_enemy` 目前**不看地形**（岩浆靠登记为墙生效） | 水/蒸汽/火要挡步但不该登记为墙（否则挡射线与四消）→ 需要新的 `blocks_walk` 判定 |
| 地图主路线 | 已用 BFS 核验：把 `~` 当不可走，四张图的 spawn→exit 最短路长度**完全不变**（relay 14、basin 50、tidal 70、sunk_hold 18） | 把水改成不可走不会切断内置图主路线 |
| 任务统计 | `OperationsSystem._finished` 只读 `event.metrics[def.metric]`（`extract/items/value/search` + `deliver` 单独在对话命令里结算）；`FinishRaidCommand` 构造 `metrics = {extract, items, value, search}` | 天气任务需要把 `weather` 写进 `metrics` 并特判 |
| 关卡字段 | `RaidRoom` 已有 `turn_pickups / exit_conditions / sub_portals / region_biomes`；`RoomLibrary` 读写可选字段；`problem()` 校验 | 天气走同一套：`weather` 字段 + 校验 + 存取 |
| 棋盘输入 | `BattleBoardView` 是 `Control`，`mouse_filter = 2`（不接鼠标）；战斗操作全在 `battle.gd::_input` 键盘分流 | 远程选格需要新增「选格模式」输入与棋盘光标绘制，鼠标点选要新接 `_gui_input` |

---

## 2. 系统一：可带进局内的消耗品扩充（新增 4 件，共 8 件）

**目的**：给「带什么进局」更多互斥选项（栏位只有 4 格），并把元素做成**可消耗的道具**而不是技能。

| id | 名称 | 品级 | 占格 | 类型 | 效果（`[PLACEHOLDER]`） | 设计意图 |
|---|---|---|---|---:|---|---|
| `cryo_vial` | 冷凝罐 | 紫 | 1×1 | **选格·冰** | 远程指定 1 格（射程 6）：水 → **冰**；蒸汽 → **水**；火 → 熄灭（变空地）；其余格无效 | 造路 / 灭火；**只有紫箱以上掉** → 天然中期才有 |
| `ignite_vial` | 燃素罐 | 蓝 | 1×1 | **选格·火** | 远程指定 1 格（射程 6）：水 → **蒸汽**；冰 → **水**；普通空地 → **火**；蒸汽 / 火 / 岩浆无效 | 拆路 / 融冰 / 封锁走廊；蓝箱即可见 |
| `smoke_pod` | 烟雾弹 | 绿 | 1×1 | 自身周围 | 以玩家为中心 3×3 内敌人进入**休眠** 2 回合（不发现、不行动；被打立刻醒） | 脱战 / 绕后；与三态机（休眠 / 警觉）复用 |
| `medkit` | 急救包 | 紫 | 1×1 | 立即 | 回复 **50** 生命 | 紫品恢复位的上位（军粮 30 / 胶带 15） |

- **原有 4 件不改**：`tape` +15 HP、`ration` +30 HP、`ap_mag` +4 能量、`molotov` 5 格内全体 20 伤害（立即型，保持现状）。
- **掉落**：只加 `LootCatalog.ITEMS` 行（`tag: "消耗品"`）即自动进对应档掉落（绿 / 蓝 / 紫），**不改 `CONTAINERS`**。`gear_chance` 装备掉率与消耗品互不干扰。
- **交易**：拾荒客收「tag=消耗品」的物品 → 新 4 件也会被它收走（规则不用改，但意味着唯一元素来源可能被换掉——这是玩家自己的取舍）。
- **栏位**：仍 4 格（Q10）；带 1 瓶冰 + 1 瓶火 + 1 军粮 + 1 燃烧瓶是典型配置，不是硬编。
- **选格类 vs 立即类**：`UseConsumableCommand` 不传 `target` 时，选格类直接拒绝（不扣物品、不耗回合）；立即类不受影响。

**每件道具必须有**：

| 项 | 选格类（冷凝罐 / 燃素罐） |
|---|---|
| 输入 | 快捷栏槽位 + `target: Vector2i` |
| 输出 | 目标格地形变化（写 `_terrain` / `_terrain_turns`）、`BattleLogEvent(kind="element")`、棋盘刷新 |
| 回合 | 确认即 1 回合（`AdvanceRaidCommand`，敌方阶段照常）；选格中移动光标 / 取消 0 回合、世界静止 |
| 边界 | 射程曼哈顿 ≤ 6；投掷线被墙 / 岩浆 / 死亡宝箱截断；目标超出射程 / 被挡 / 无有效转换 → 拒绝并提示，不扣物品不扣回合 |
| 失败信号 | 见 §5 |

---

## 3. 系统二：元素与地形状态机（水 / 冰 / 蒸汽 / 火）

### 3.1 地形表（`TerrainCatalog` 扩展）

| id | 名称 | 关卡初始字符 | 可步行 | 持续时间（拍） | 来源 / 消失 | 备注 |
|---|---|---|---:|---:|---|---|
| `water` | 水 | `~` | **否**（v1.3 改，见 Q1） | 永久 | 关卡自带；冰融化后回来 | **不再有涉水税**（原 +1 回合规则移除） |
| `ice` | 冰面 | 无（动态） | **是**（玩家 + 敌人） | `ICE_TURNS = 4` | 冷凝罐 × 水；4 拍后融回水 | 无涉水税、不挂滞重；敌人也能踩 → 结冰是双刃 |
| `steam` | 蒸汽 | 无（动态） | **否** | `STEAM_TURNS = 3` | 燃素罐 × 水；3 拍后凝回水；冷凝罐 → 水（**立刻**） | 不可走；不能直接过河，必须先凝回水再冻 |
| `fire` | 着火 | 无（动态） | **否** | `FIRE_TURNS = 2` | 燃素罐 × 普通空地；2 拍后熄灭成空地；冷凝罐 → 空地 | 每拍对格上敌人 `FIRE_DAMAGE = 15`（敌人若被生成/被推上去；玩家踩不进） |
| `swamp` | 沼泽 | `%` | 是 | 永久 | 不变（挂滞重 2） | 元素**不作用**（控制状态数） |
| `lava` | 岩浆 | `L` | 否（墙） | 永久 | 不变 | 元素不作用（冰化岩浆列未来） |

**转换表（元素 × 地形，全部即时、1 拍内生效）**

| 目标格 ↓ \ 道具 → | 冷凝罐（冰） | 燃素罐（火） |
|---|---|---|
| 水 `water` | → **冰**（`ICE_TURNS`，受天气修正） | → **蒸汽**（`STEAM_TURNS`，受天气修正） |
| 冰 `ice` | 无效（拒绝） | → **水** |
| 蒸汽 `steam` | → **水** | 无效（拒绝） |
| 火 `fire` | → **空地**（灭火） | 无效（拒绝） |
| 普通空地 | 无效（拒绝） | → **火**（`FIRE_TURNS`，受天气修正） |
| 沼泽 / 岩浆 / 墙 / 宝箱 / 界外 | 无效（拒绝） | 无效（拒绝） |

**闭环示意**

```
           燃素罐(火)                自然 3 拍 / 冷凝罐(冰)
  水 ──────────────▶ 蒸汽 ──────────────────────▶ 水
  │  ▲                                            │
  │  └──────────── 自然 4 拍 / 燃素罐(火) ── 冰 ◀──┘ 冷凝罐(冰)
  │
  └─ 燃素罐(火) ─▶ 蒸汽（同上），所以「水 → 火 → 冰 → 过河」= 3 瓶 + 3 回合（或等 3 拍 + 1 瓶）

  空地 ──燃素罐──▶ 火 ──自然 2 拍 / 冷凝罐──▶ 空地
```

**为什么蒸汽要「不可走」**：若蒸汽可走，水→蒸汽 一条命令就能过河，冰就没用了。蒸汽不可走 + 冷凝罐「立刻凝回水」→ 用户设想的「水蒸气也能被变成水然后冻成冰」成为最短 2 步（火 → 冰）的桥，但火本身「烧不开」路，必须再补一瓶冰——两瓶换一格通路，价格透明。

### 3.2 计时与结算顺序

- 每次**有效玩家行动**结算后（`AdvanceRaidCommand` 尾部，紧跟 `tick_statuses()` 之后）调用 `BattleSystem.tick_terrain(model)`：所有带计时的动态格 `_terrain_turns[id] -= 1`，归零时按「消失去向」变回（冰→水、蒸汽→水、火→空地）；变化写 `BattleLogEvent(kind="terrain")` 并刷新棋盘。
- **敌方阶段不额外递减**（同步回合制：你动世界动）；`win` 阶段不耗回合也不递减（与滞重同口径）。
- 火每拍（含触发那拍？**不含**，与滞重「触发当拍不扣」一致）对**站在火格上的敌人**结算 `FIRE_DAMAGE`；玩家踩不进火格，不存在玩家被火伤。
- 地形变化进主图快照：`_terrain` 已在快照内，新增 `_terrain_turns` 一并进 `capture_raid_snapshot / restore`；进副本后子关卡从自己的地形开始（现有副本快照已隔离）。
- **判定入口改动**：`BattleSystem.is_free_cell / is_free_for_enemy` 增加 `TerrainCatalog.blocks_walk(id)` 判定（`water/steam/fire` 为 true；`ice/swamp` 为 false）；`terrain_move_tax` 归零 / 删除；`MovePlayerCommand` 删 `stepped_water` 分支；撞水 / 蒸汽 / 火 → 与撞墙同待遇：**原地转向**不耗回合、弹「按冷凝罐/燃素罐…」类提示不强制。

### 3.3 选格模式（远程指定格）

| 项 | 规则（默认，Q4） |
|---|---|
| 进入 | 玩家回合按快捷栏键 `1–4`，该槽是选格类道具 → **不立即使用**，进入选格模式（`_targeting_slot`）；世界静止、不耗回合 |
| 光标 | 棋盘出现选格光标，初始位置 = 玩家面朝方向第 1 格（不合法则向下/向上搜索最近合法格，再不行停玩家脚下）；`WASD / 方向键` 每次移 1 格（可循环，不耗回合、不推敌方） |
| 合法格 | 射程（曼哈顿 ≤ `ELEMENT_RANGE = 6`）内、投掷线不被墙 / 岩浆 / 死亡宝箱截断、且按转换表**该道具对这一格有有效转换**（无效格不亮、不可确认） |
| 确认 | `F`（交互键）/ `Enter` / 鼠标左键点该格 → `UseConsumableCommand.new(slot, target_cell)`：扣 1 件、耗 1 回合、触发敌方阶段 |
| 取消 | `Esc` / 鼠标右键 → 退出选格模式，0 回合、不扣物品 |
| 屏蔽 | 选格模式期间与 `_inventory_open / _dialogue_open / _chest_open / _atlas / _pause_open` 同级互斥；`Tab / M / Esc(暂停) / 移动` 全部屏蔽；交锋窗口与 `_busy` 不开选格 |
| 表现 | 射程内有效格描边呼吸（冷凝罐蓝白 / 燃素罐橙红）；光标格高亮框；HUD 提示「冷凝罐 · 选目标格（射程 6）· WASD 移动 · F 确认 · Esc 取消」；确认后：冰 = 蓝白冻结扩散、蒸汽 = 白烟升腾、火 = 橙红点燃、水 = 涟漪 |
| 鼠标 | 棋盘 `_gui_input` 新增：鼠标悬停 → 高亮该格（合法才亮），左键 → 确认；右键 → 取消（与键盘并存） |

**射程 / 视线 rationale**：6 格 ≈ 半屏（960×540 可见 30×16 格）内，能跨过一条水沟但够不到地图另一端；墙 / 岩浆 / 宝箱挡投掷线与连弩同一套`is_blocked_cell` 口径，玩家不用学第二套遮挡规则。`[PLACEHOLDER]`

---

## 4. 系统三：天气（`WeatherCatalog`）

**目的**：给每张图一个**开局可见的全局修正**，改元素与地形的价目表，并作为任务条件。**不**做随机天气流转（P2 全可见可计算，也避免"等天气"这种废回合）。

### 4.1 天气表（整局固定，来自 `RaidRoom.weather`）

| id | 名称 | 图标 / 色调 | 数值修正（`[PLACEHOLDER]`） | HUD 一句话 |
|---|---|---|---|---|
| `clear` | 晴朗 | 无 | 无 | 「天气：晴朗」 |
| `rain` | 酸雨 | 蓝灰雨丝 | **火 `FIRE_TURNS` −1（2→1）**；**蒸汽 `STEAM_TURNS` +1（3→4）** | 「雨：火熄得更快，蒸汽散得更慢」 |
| `fog` | 浓雾 | 灰白雾层 | **`reveal_radius` −3（大图 9→6）**；**元素射程 −2（6→4）** | 「雾：看不了太远，元素投得更近」（注：`reveal_radius` 同时决定探索视野与远端敌人是否算意图，雾天二者一起缩：敌人 6 格外不算意图、不行动） |
| `heat` | 高温 | 暖橙热浪 | **冰 `ICE_TURNS` −1（4→3）**；**火 `FIRE_TURNS` +1（2→3）** | 「高温：冰化得快，火撑得久」 |
| `cold` | 严寒 | 冷青薄霜 | **冰 `ICE_TURNS` +2（4→6）**；**火 `FIRE_TURNS` −1（2→1）** | 「严寒：冰更耐用，火熄得更快」 |

- **每种天气只动 2 个数字**（时长 / 射程 / 视野半径），全部可在 `WeatherCatalog` 一处调；**不改敌人 AI、不随机生成地形、不伤害玩家**（守住 E4 与 E3）。
- 时长下限 1 拍（`max(1, base + delta)`），保证任何天气下冰/火/蒸汽都至少撑 1 拍，不会"点下去即没"。
- 天气只影响**本局**；不写进跨局状态；`BattleModel.weather` 进主图快照，副本用子关卡自己的 `weather`（`sunk_hold` 默认 `clear`，不继承主图）。

### 4.2 落地位置

| 层 | 落点 |
|---|---|
| 数据 | `core/data/weather_catalog.gd`（新）：`WEATHERS` 表（`{id: {name, glyph, desc, effects}}`）、`has/name_of/desc_of/color_of`、`duration_mod(weather, terrain)`、`range_mod(weather)`、`sight_mod(weather)`；`IDS` 全集 |
| 关卡 | `RaidRoom.weather: String = "clear"`（`@export_enum` 下拉），`problem()` 校验非法 id、`RoomLibrary` 读写可选字段（旧档缺省 `"clear"`）；工作台工具栏可选下拉（P3 小项，默认检查器改即可） |
| 模型 | `BattleModel.weather: String`（`configure_raid` 从 `room.weather` 读；`begin_level` 清 `"clear"`；`configure_sub_room` 从子关卡读）；进 `capture_raid_snapshot/restore`；`reveal_radius` 在 `configure_raid` 里叠 `WeatherCatalog.sight_mod(weather)` |
| 系统 | `BattleSystem.weather_duration(model, terrain_id)` = `max(1, base + mod)`；`element_range(model)` = `ELEMENT_RANGE + range_mod`；`tick_terrain` 调用处不变 |
| 表现 | `battle.gd` HUD 区域行追加「天气名 · 一句话」；`battle_board_view` 叠层：雨（斜线粒子）/ 雾（边缘压暗 + 低对比）/ 高温（暖色 overlay + 轻微扭曲）/ 严寒（冷色 overlay + 霜点）；只画，不读写状态 |
| 任务 | `FinishRaidCommand` 成功时 `metrics["weather"] = weather_id`；`OperationsSystem._finished` 对 `metric == "weather"` 的任务要求 `event.metrics.get("weather","") == def.weather` 才累加（见 §4.3） |

### 4.3 天气如何进任务

- **新 metric `weather`**（推荐，Q8）：任务定义加 `"weather": "fog"`；`OperationsSystem._finished` 一行特判：

```gdscript
var amount := int(event.metrics.get(String(def.metric), 0))
if def.metric == "weather":
    amount = 1 if event.metrics.get("weather", "") == String(def.get("weather", "")) else 0
```

- **新增 1 条委托**（`OperationsCatalog.TASKS`）：

| 字段 | 值 |
|---|---|
| id / kind / department | `weather_watch` / 支线 / 勘探组 |
| title | 「看天吃饭」 |
| brief | 「沉雾矿谷终年起雾。趁雾里看不清的时候进去、活着回来——勘探组要知道雾天是不是该停飞。」 |
| objective | 「在**浓雾**天气下成功撤离 1 次」 |
| metric / weather / target / reward / requires | `weather` / `fog` / `1` / `900` / `signal` |
| 状态 | `[PLACEHOLDER]` 数值；接取 / 追踪 / 结算全走现有流程，无需改委托板 UI |

- **可选第二条（留 P4）**：元素/地形任务（如「用冰封住 3 格水面并撤离」）需要新统计 `metrics["terrain_ice"] = 本局生成的冰格数`（`BattleModel` 记 `terrain_created`），本期不做，列在 §8。

**内置图天气分配（`[PLACEHOLDER]`，Q7）**

| 地图 | 天气 | 理由 |
|---|---|---|
| 北岭中继站（12×8 教学） | `clear` | 教学图只教既有系统，不引入天气变量 |
| 沉雾矿谷（44×28） | `fog` | 图名即「沉雾」，雾天缩视野 + 短射程，逼玩家贴近主路线并更依赖近战 / 燃烧瓶 |
| 潮汐船坞（60×36） | `rain` | 水乡：雨让火更快熄、蒸汽更久，水/沼泽众多 → 冰罐更值 |
| 沉降货舱（子关卡，14×10） | `clear` | 副本内四种地形齐全但尺寸小，不叠天气 |

---

## 5. 跨系统交互矩阵

| 交互对 | 定性 | 说明 |
|---|---|---|
| 水（不可走）× 射线 / 红区 / 四消 / 引力 | intended | 水 / 冰 / 蒸汽 / 火**不进** `is_blocked_cell`：只挡步行，不挡连弩射线、敌人红区、四消连线与引力滑落（只有墙、岩浆、死亡宝箱挡）→ 不改变现有四消节奏 |
| 水 / 蒸汽 / 火 × 移动（玩家） | intended | 撞上 → 原地转向、不耗回合（与撞墙同待遇）；`terrain_move_tax` 删除，**没有涉水税** |
| 水 / 蒸汽 / 火 × 移动（敌人） | intended | 敌人同样不能踏进；冰与沼泽可踏（敌人踩冰无减速）→ 结冰可能把敌人也引过来 |
| 冰 × 敌人 | intended | 敌人可走冰面，不额外耗时；冰融化时若有单位站在上面？不允许融化在单位脚下：`tick_terrain` 若目标格有玩家/敌人/中立者则**本轮不融**（顺延 1 拍） |
| 火 × 敌人 | intended | 火格不可走；每拍对站在上面的敌人 15 伤；被打死照常留死亡宝箱（`sync_death_chests`） |
| 蒸汽 × 敌人 | acceptable | 敌人不可走蒸汽；不做"蒸汽遮挡敌人视线"（控制改动面） |
| 元素 × 四消 / 能量 | intended | 元素道具是消耗品行动（1 回合），不产能量、不触发四消、不改武器 |
| 元素 × 滞重 | intended | 用元素 1 回合，滞重招致的是**移动**加价，不额外加价（与攻击 / 补给同口径） |
| 元素 × 快捷栏（4 格） | intended | 元素与恢复品争 4 格；选格类在用前不扣物品，取消不扣 |
| 元素 × 普通消耗品 | intended | 立即型（军粮 / 胶带 / 破甲弹 / 燃烧瓶 / 急救包 / 烟雾弹）按原键立即生效，不走选格 |
| 元素 × 祭坛 / 传送门 / 点位 | intended | 元素只改 `_terrain`；传送门色块是格子的独立层（`_portal`），不受影响；延时罐候选格排除特殊地形 → 新生成的水/冰等不在此列（延时罐是开局摆的，无交互） |
| 元素 × 副本快照 | intended | `_terrain` + `_terrain_turns` 一并进主图快照；进副本冻结、回主图恢复 |
| 天气 × 元素 / 地形 | intended | 只改时长（表 §4.1）与射程（雾）；`max(1, …)` 兜底 |
| 天气 × 视野 | intended | 雾：大图 `reveal_radius` 9→6 → 已探明视野更小、且 `BattleSystem._intent_for` 的 9 格 / 4 格判定里"是否在 9 格内"同步变严（6 格外的敌人不算意图、不行动）；小图 `reveal_radius` 本来就是 0，不受影响。此联动是 `reveal_radius` 既有语义的自然结果，**不是新逻辑** |
| 天气 × 敌人 AI / 死亡宝箱 / 任务 / 交易 | acceptable | 敌人行为不变；天气只作为 `metrics["weather"]` 与 HUD 文字 |
| 天气 × 副本 | intended | 子关卡用自身 `weather`；主图天气随主图快照冻结 / 恢复 |
| 天气 × 关卡校验 / 存档 | intended | `RaidRoom.problem()` 拒绝未知 id；`RoomLibrary` 可选读写（旧档 `"clear"`） |
| 天气 × `exit_conditions` | 无交互 | 不做"等天气变化"类条件（天气整局固定） |
| 新消耗品 × 现有 `test_*` | acceptable | `test_loot_inventory` / `test_battle_logic` 等若断言「消耗品种类 / 掉落池」需同步；`test_terrain` 涉水用例改写为「水不可走 + 冰可走 + 无税」 |

---

## 6. 失败信号（试玩前写死，`[PLACEHOLDER]`）

| 观测量 | 红灯 | 说明 |
|---|---|---|
| 带元素进局的对局里，元素实际使用率（用掉 ÷ 带进） | < 30% | 玩家带了不用：射程 / 选格流程太麻烦，或没遇到值得改的地形 |
| 遇到水墙的对局里，用「火→冰」或「冰」造桥过水的比例 | < 15% | 元素解地形价值不成立（水太少 / 三瓶太贵 / 绕路更便宜） |
| 冰面被敌人追上来踩过的对局比例（有冰面的局中） | > 40% | 冰的双刃性变成纯负体验（玩家觉得冻桥害自己） |
| 单局元素使用次数中位 | > 4 次 | 元素太便宜 / 掉率太高，变成万能钥匙，四消走位失去主角位 |
| 选格模式单次操作耗时（进入→确认）中位 | > 4 秒 | 光标移得慢 / 射程无提示 / 合法格不明确 |
| 雾天局中「玩家走进敌人 4 格内才首次发现」的占比 | > 50% | 雾只是变暗，没有真的改变信息；或缩视野过头导致挫败（< 10% 则雾无感） |
| 带天气任务的完成率 vs 普通委托 | < 50% | 玩家看不懂「浓雾天气」去哪找（HUD / 委托板没写清哪张图有雾） |
| 能说对「水过不去、冻成冰能过、蒸汽要凝回水再冻」的玩家比例 | < 60% | 三态教学失败（E2 可算性失败） |

---

## 7. Tuning levers

| 想调什么 | 位置 |
|---|---|
| 元素持续拍数 | `core/data/terrain_catalog.gd` 的 `ICE_TURNS / STEAM_TURNS / FIRE_TURNS`（或 `TerrainCatalog.TURNS`） |
| 元素射程 / 投掷遮挡 | `UseConsumableCommand.ELEMENT_RANGE`（6）与 `BattleSystem.is_blocked_cell` 口径 |
| 火伤害 | `TerrainCatalog.FIRE_DAMAGE`（15） |
| 天气修正 | `core/data/weather_catalog.gd` 的 `WEATHERS[*].effects`（`ice_turns / steam_turns / fire_turns / range / sight`） |
| 新消耗品数值 / 品级 | `LootCatalog.ITEMS` 对应行；效果在 `UseConsumableCommand.EFFECTS` |
| 天气任务阈值 / 奖励 | `OperationsCatalog.TASKS.weather_watch`（`weather / target / reward / requires`） |
| 内置图天气 | 各 `core/data/*.tres` 的 `weather` 字段 |
| 栏位数量 | `SetupBattleCommand.MAX_LOADOUT`（默认 4，Q10） |

---

## 8. 分期落地（确认后一次一期，每期独立跑门禁）

| 期 | 内容 | 改动面 | 备注 |
|---|---|---|---|
| **P1 · 消耗品扩充 + 选格框架** | `ITEMS` 加 4 行 + `EFFECTS` 扩展 + `UseConsumableCommand(slot, target)` + 选格模式（键盘光标 + 键盘确认 / 取消；鼠标点选）+ 棋盘光标绘制 + `test_elements_weather` 第一段 | 中：`battle.gd` 输入分流 + 棋盘视图 + 命令 | 元素效果先按「对普通格 / 水」的最小转换落地；水暂保留可走或在 P2 一起改 |
| **P2 · 地形状态机** | 水改不可走（`blocks_walk`）+ 冰 / 蒸汽 / 火三态 + `tick_terrain` + `_terrain_turns` 进快照 + 表现（冰面 / 蒸汽 / 火绘制）+ 删涉水税与改 `test_terrain` + 转换表全量 | **最大**：`is_free_cell/is_free_for_enemy`、`MovePlayerCommand`、`AdvanceRaidCommand`、快照、三态绘制 | 先改规则测试再改表现；BFS 已证主路线不断 |
| **P3 · 天气 + 任务** | `WeatherCatalog` + `RaidRoom.weather`（校验 / 存取 / 内置图赋值）+ `BattleModel.weather`（快照 / 视野 / 时长 / 射程修正）+ HUD & 棋盘天气叠层 + `metrics["weather"]` + `OperationsSystem` 特判 + `weather_watch` 委托 + `test_weather` | 中 | 天气只改数字；引入新套件后 `run_all.sh` 与门禁套件数同步 |

**为什么这个顺序**：P1 的选格框架是元素与未来一切"指定格道具"的公共入口，先单独跑通不碰地形规则；P2 改的是全游戏都依赖的"能不能走"，影响面最大，放在选格（有测试保护）之后；P3 天气只改数值与任务统计，依赖 P2 的时长表落地。

---

## 9. 待确认（只留真正会改方向的，附默认）

| # | 问题 | 我的默认（推荐） | 备选 | 影响面 |
|---|---|---|---|---|
| Q1 | 「水按理说过不去」是否把现有 `~` 水域改成**不可走**？ | **A：改**。`~` 水不可步行，删除涉水 +1 回合；冻成冰后可走。已 BFS 核验四张图主路线长度不变 | B. 另加新字符「深水」保留旧水；C. 旧水保持可走+涉水税，只给新地形做三态 | 改规则书 §1.9、`test_terrain`、三图铺位说明（不动地图） |
| Q2 | 水 / 蒸汽 / 火是否挡射线与四消连线？ | **不挡**（只挡步行；只有墙 / 岩浆 / 宝箱挡射线与四消） | B. 水/蒸汽挡红区与射线 | 四消节奏与红区可读性 |
| Q3 | 元素射程与投掷遮挡 | **6 格；墙 / 岩浆 / 死亡宝箱挡投掷线** | B. 无射程限制 / 不遮挡 | 选格合法集、平衡 |
| Q4 | 选格操作方式 | **按快捷栏键进入选格 → WASD 移光标 → `F`/Enter 确认 → Esc 取消；鼠标悬停 + 左键也可** | B. 纯键盘（不做鼠标）；C. 纯鼠标 | `battle.gd` 输入、棋盘 `_gui_input`、测试 |
| Q5 | 新增哪些消耗品 | **4 件：冷凝罐（紫·冰）、燃素罐（蓝·火）、烟雾弹（绿·3×3 敌人休眠 2 拍）、急救包（紫·+50 HP）；仍 4 格快捷栏** | B. 只加 2 件元素；C. 再加信号弹 / 兴奋剂等 | `ITEMS` / `EFFECTS` / 掉落池 / 快捷栏 |
| Q6 | 天气种类与是否流转 | **4 种非晴朗（雨 / 雾 / 高温 / 严寒）+ 晴朗；整局固定、只改数值、不影响敌人 AI** | B. 天气逐回合随机切换；C. 天气影响敌人（如雨天远程命中降） | `WeatherCatalog`、模型、任务 |
| Q7 | 内置图天气分配 | **北岭 clear / 沉雾矿谷 fog / 潮汐船坞 rain / 沉降货舱 clear** | B. 全部 clear，只在任务图放天气 | 三图资源、试玩基线 |
| Q8 | 天气如何进任务 | **新 metric `weather` + 1 条委托「看天吃饭」（浓雾天气成功撤离 1 次，+900，前置 signal）** | B. 给现有 `extract` 加可选 `weather` 过滤不新增 task；C. 不加任务只做环境 | `OperationsCatalog` / `OperationsSystem` / `FinishRaidCommand` |
| Q9 | 冰 / 蒸汽 / 火 默认拍数与火伤害 | **冰 4 / 蒸汽 3 / 火 2 拍，火每拍 15 伤**（`[PLACEHOLDER]`） | 试玩后调 `TerrainCatalog.TURNS` | 三态价格与「两瓶换一格路」的时长 |
| Q10 | 快捷栏是否扩容 | **保持 4 格**（元素与恢复品竞争栏位） | B. 扩到 6 格（`MAX_LOADOUT` / `SUPPLY_ACTIONS` / 设置键位与 UI 全改） | 快捷栏 UI、设置键位、测试 |
| Q11 | 元素/天气是否要求「中后期解锁」 | **不做解锁门**：冷凝罐紫品 / 燃素罐蓝品，靠品级掉率自然形成中期供给 | B. 工坊新增设施或委托奖励解锁 | 工坊 / 委托 |

---

## 10. 证据与边界

- 现状依据（已读）：`core/data/{loot_catalog,terrain_catalog,operations_catalog,raid_room}.gd`、`core/commands/{use_consumable_command,move_player_command,setup_battle_command,finish_raid_command}.gd`、`core/queries/loadout_query.gd`、`core/systems/{battle_system,operations_system}.gd`、`core/models/battle_model.gd`、`scenes/{battle.gd,battle.tscn}`、`scenes/ui/battle_board_view.gd`、`docs/design/rulebook.md`（§1.9 特殊地形、§1.14 快捷补给、§4 搜刮）、`docs/design/v1_2_field_design.md`。
- 主路线核验：对 `relay / basin / tidal / sunk_hold` 四个 `.tres` 的 `terrain` 做了 BFS（只把墙 `#v^<>L` 挡路 vs 再把 `~` 也挡路），spawn→exit 最短路长度均不变（14 / 50 / 70 / 18）——把水改成不可走不影响内置图主路可达性，但不排除某些支线 / 宝箱路线变长（未逐一核验，落地 P2 时补一条遍历全部点位的连通性断言）。
- 全部数值 `[PLACEHOLDER]`：元素持续 4/3/2 拍、火 15 伤、射程 6、天气修正 ±1/±2/±3、4 件新消耗品数值、委托奖励 900——**未经任何试玩**；每个都给了杠杆与失败信号。
- 本提案未改任何代码与规则书；落地顺序与偏差会按 v1.2 的做法在本文补「§11 落地记录」。

---

## 11. 落地记录（2026-12-29，P1 → P2 → P3 全部完成，Q1–Q11 全部按默认）

门禁：`scripts/verify.sh` → `GATE: PASSED (31 suites, clean startup)`（12 gd-common + 19 项目层）；`--import` 无 SCRIPT ERROR / Parse Error。**无真人试玩**。

### 11.1 各期落地文件

| 期 | 新增 | 改动 |
|---|---|---|
| **P1 消耗品 + 选格** | `tests/test_elements_weather.gd`；4 个 32×32 占位图标 `assets/icons/items/{cryo_vial,ignite_vial,smoke_pod,medkit}.png` | `core/data/loot_catalog.gd`（`ITEMS` +4 行：`smoke_pod` 绿 / `ignite_vial` 蓝 / `cryo_vial` 紫 / `medkit` 紫）；`core/commands/use_consumable_command.gd`（`EFFECTS` +4、`_init(slot, target)`、`_apply_effect -> bool`、`_apply_element`、`_apply_smoke`、`SMOKE_RADIUS = 1`）；`scenes/ui/field_art.gd` + `assets/art/field.tres`（4 个图标字段，`test_raid` 枚举 `ITEMS` 校验） |
| **P2 地形状态机 + 选格表现** | （无新文件） | `core/data/terrain_catalog.gd`（重写：`TERRAINS` 加 `ice / steam / fire` + `walk / turns / expire`、`blocks_walk / turns_of / expire_of / transform / is_element_tool`、`ICE_TURNS / STEAM_TURNS / FIRE_TURNS`、`FIRE_DAMAGE`、`ELEMENT_RANGE`、`TRANSFORMS`）；`core/models/battle_model.gd`（`weather`、`_terrain_turns`、`_fresh_terrain`、`set_terrain(pos, kind, turns, clear_color, fresh)`、`terrain_turns_at`、`get_terrain_turns`、`consume_fresh_terrain`、快照加 `terrain_turns / weather`、`damage_enemy` 清 `sleep`）；`core/systems/battle_system.gd`（`is_free_cell / is_free_for_enemy` 加 `blocks_walk`；删 `terrain_move_tax`；`_intent_for` 认 `sleep`；新增元素与地形节：`element_range / element_turns / _line_blocked / element_valid / element_targets / apply_element / _occupied / tick_terrain`）；`core/commands/move_player_command.gd`（删涉水分支）；`core/commands/advance_raid_command.gd`（`tick_statuses` 后 `_apply_terrain_tick`）；`core/commands/resolve_enemy_action_command.gd`（`sleep` 递减）；`scenes/battle.gd`（`_targeting / _begin_targeting / _initial_target_cursor / _move_target_cursor / _confirm_targeting / _cancel_targeting / _sync_targeting_board / _targeting_hint / _handle_target_mouse / _mouse_cell / _use_slot`；`_input` 0.4 鼠标 / 0.7 选格屏蔽；互斥守卫加 `_targeting`）；`scenes/ui/battle_board_view.gd`（`set_targeting`、`_draw_targeting`、`_paint_terrain` 加冰 / 蒸汽 / 火 + 剩余拍数数字、`_process` 动态重绘）；`tests/test_terrain.gd`（水域断言改写） |
| **P3 天气 + 委托** | `core/data/weather_catalog.gd`、`tests/test_weather.gd` | `core/data/raid_room.gd`（`@export_enum weather` + `problem()` 校验）；`core/utilities/room_library.gd`（读写可选 `weather`，旧档 / 非法值回落 clear）；`core/data/basin.tres`（`weather = "fog"`）、`core/data/tidal.tres`（`weather = "rain"`）；`core/models/battle_model.gd`（`weather` 快照、`_refresh_weather_sight`）；`core/data/operations_catalog.gd`（`TASKS.weather_watch`）；`core/commands/finish_raid_command.gd`（`metrics["weather"]`）；`core/systems/operations_system.gd`（`metric == "weather"` 特判）；`scenes/battle.gd`（HUD 区域行天气名 / 开局横幅天气一句话）；`scenes/ui/battle_board_view.gd`（`_draw_weather`）；`tests/run_all.sh`（+2 套件） |

### 11.2 与提案的偏差（以落地代码为准）

| # | 提案 | 落地 | 原因 |
|---|---|---|---|
| 1 | 水不可走 | 用 `TerrainCatalog.blocks_walk`（`walk: false`）+ `BattleSystem.is_free_cell / is_free_for_enemy` 判定，**不登记为墙**；`terrain_move_tax` 删除、`MovePlayerCommand` 涉水分支删除 | 登记为墙会连带挡住射线 / 红区 / 四消连线 / 引力滑落，破坏 Q2「只挡步行」约定 |
| 2 | 冰 4 / 蒸汽 3 / 火 2 拍 | 新增 `_fresh_terrain`（与「滞重」触发当拍不扣同口径）：**本拍刚生成的地形既不在当拍灼烧也不递减**——刚冻出显示 4 拍、第 4 次有效行动后才融回水；冰到期时格上有玩家 / 敌人 / 中立者则顺延 1 拍 | 否则「用冷凝罐」这一拍自己就扣掉 1 拍，玩家看到 3 拍却只能走 3 步，与「4 拍」文案不一致 |
| 3 | 燃素罐 × 普通格 → 火 | 普通格 = `terrain_at == ""`；点燃时**清掉该格色块**（`set_terrain(..., clear_color=true)`，火熄后留空格）；不可作用于污染 / 传送门色块、撤离点、副本入口；**可以点站着敌人的格**（敌人当拍不烧、下拍起每拍 15 伤） | 不烧污染 / 传送门是为防破坏惩罚标记与门配对；烧色块让火在满是色块的地图上真能点出格子 |
| 4 | 选格光标 / 确认 | 光标可移到**任意界内格**（不只合法格），只有合法格能确认（无效确认弹「无效目标」且不扣物品不耗回合）；逻辑层缺 `target` / 非法 `target` 同样拒绝并写 `info` 日志 | 允许玩家"探"无效格看射程与遮挡，比只能跳合法格更可读 |
| 5 | 鼠标点选 | 不做棋盘 `_gui_input`：保持 `BattleBoardView.mouse_filter = 2`，在 `battle.gd::_input` 里接 `InputEventMouseMotion/Button`，用 `_board.camera_origin()` 与 `tile_size` 反算格 | 棋盘全图自绘，鼠标事件在战斗根节点统一分流，不影响现有拖拽（拖拽优先级更高） |
| 6 | 烟雾弹 3×3 敌人休眠 2 回合 | 敌人字典新增 `sleep` 字段：当拍立刻 `intent = {"kind": "wait"}`；`_intent_for` 见 `sleep > 0` 只 wait；`ResolveEnemyActionCommand` 在 wait 分支递减；`damage_enemy` 清 `sleep`（打醒） | 不重用 `alerted`（一旦警觉永久警觉）；`sleep` 独立计数、可被打醒 |
| 7 | 天气只改数值 | `RaidRoom.weather` 用 `@export_enum("clear","rain","fog","heat","cold")`；`BattleModel._refresh_weather_sight()` 仅对原本有视野半径的大图（>16×10）吃雾的 −3（下限 2），小图 `reveal_radius` 恒 0；副本用子关卡自己的 `weather`；`WeatherCatalog` 标 `@tool`（`RaidRoom.problem()` 在编辑器里也能调） | 小图本来无探索迷雾，不强行给雾加迷雾；雾经 `reveal_radius` 同步截断 6 格外敌人意图是既有语义的自然结果（写进规则书 §1.18 交互矩阵） |
| 8 | 天气进任务 | `weather_watch` 为**支线**（勘探组，`requires: "signal"`，`target: 1`，`reward: 900`）；`FinishRaidCommand` 在成功 / 失败都写 `metrics["weather"]`（失败不计进度）；`OperationsSystem._finished` 对 `metric == "weather"` 特判匹配；测试在独立 `GameArchitecture` 实例里接取（`OperationsCommand` 在 action 中拒绝改任务） | 结算时若在副本内失败，`m.weather` 已随主图快照恢复为主图天气 |
| 9 | 图标 | 4 个新图标为程序化生成的 32×32 RGBA PNG 占位图（`assets/icons/items/`）；登记 `FieldArt` 字段 + `field.tres`（`test_raid` 遍历 `LootCatalog.ITEMS` 要求每件有美术） | 项目没有现成图标素材；程序化占位保证门禁与可读性，后续可替换同名 PNG |
| 10 | 其他 | `test_terrain` 的涉水用例改写为「撞水原地转向不耗回合 / 冰可走无税 / 滞重仍加价」；`test_elements_weather` 另加真实 `battle.tscn` 场景按键（按 1 → 选格 → 屏蔽 M/Tab/移动 → 光标移动 → 无效确认 → Esc 取消 → 再按 1 → F 确认）；`test_weather` 覆盖 `weather_watch` 晴天不推进 / 雾天推进；`tests/run_all.sh` 19 个套件（+`test_elements_weather` / `test_weather`） | 规则变了改锁的对象，不是放宽门禁；真实输入走通一条核心循环 |

### 11.3 未落地 / 待后续

- 元素 / 地形计数类委托（如「用冰封 3 格水面并撤离」）——需在 `BattleModel` 记 `terrain_created` 并进 `metrics`；留后续。
- 天气随机流转 / 逐回合切换（当前整局固定）；天气影响敌人 AI（除雾的视野截断外）。
- 元素 / 天气的中后期解锁门（工坊设施或委托奖励解锁冷凝罐 / 燃素罐）——当前靠紫 / 蓝品掉率自然形成中期供给。
- 金 / 红品高阶元素、更多元素种类（如电 / 风）、武器与元素联动。
- 全部数值与失败信号阈值仍为 `[PLACEHOLDER]`，未经试玩校准。

### 11.4 后续修订：UI / 视觉（2026-12-29 用户反馈，落地后当日）

| # | 反馈 | 改动 | 涉及文件 / 测试 |
|---|---|---|---|
| 1 | **雾气表现不对**：应像《卡片魔王：只剩个头！》那样可见度变低、只有周围一圈可见 | 雾从「大图 `reveal_radius` 9→6 + 低透明雾带」改为**强制可见半径 4 格**（`BattleModel.sight_radius = 4`，小图大图都生效）：`known(cell)` 只对玩家周围 4 格（圆形）返回可见，**圈外连已探明格也不可见**（不保留探索记忆）；`BattleSystem._intent_for` 对圈外敌人直接 `wait`（看不见你 → 不算意图不行动）；棋盘 `_draw` 在圈外整片罩近黑雾幕（圈边 1 格柔和渐变 + 淡雾环）；`_draw_weather` 的 fog 分支只留极淡底层雾色；`sight_radius` 进主图快照。`WeatherCatalog` 的 `fog.effects` 从 `sight: -3` 改为 `sight: 4`，新增 `sight_radius()`、删 `sight_mod()`；天气描述去掉重复前缀（「只看得清身边一圈，元素投得更近」） | `weather_catalog.gd`、`battle_model.gd`、`battle_system.gd`、`battle_board_view.gd`、`tests/test_weather.gd`（视野断言重写 + 新增 `_test_fog_visibility`：4 格边界 / 撤离点不可见 / 圈外敌人 wait / 晴天对照）、`tests/test_exploration.gd`（探索记忆改用晴朗副本，规则变了改锁对象）；规则书 §1.18 / README / EDITOR / ARCHITECTURE 同步；§11.2 #7 的「9→6」口径作废 |
| 2 | **地面和墙体区分不明显** | 墙：冷色抬高石砖——深底 + 冷灰砖面（`wall.png` 冷色调叠加 `Color(0.40, 0.47, 0.64, 0.88)`）+ 砖缝 + 顶 / 左亮边（`0.62–0.72` 蓝白）+ 底 / 右黑投影 + 近黑硬描边；`_paint_gravity_wall` 复用 `_paint_wall` 再叠青色浮雕框。地面：`floor_*` 贴图压暗（`Color(0.56, 0.58, 0.66)`）+ 每格深色格缝 + 武器符号缩到格子的 ~70% 且更淡 → 色相（冷灰 vs 暖色/彩）、明度、立体感三重区分 | `scenes/ui/battle_board_view.gd`（`_paint_wall` / `_draw_color_tile` / `_paint_gravity_wall`）；编辑器预览共用 `_paint_wall` 自动受益 |
| 3 | **保险箱 UI**：把「开始行动」放在保险箱面板里了 | 仓库页删掉 `PackNotice`（「出击前检查」说明 + `BackToDeploy`「返回行动部署」按钮）；保险箱改成独立 `VaultWindow` 面板（与随身背包 / 安全仓库同款 `PanelContainer`：`VaultTitle`「保险箱」+ `VaultSummary`「x / y · 阶名」+ `VaultGrid`（40px 格）+ `VaultHint`「倒下也保留箱内物资 · 双击取回」）；`main.gd` 删 `%BackToDeploy` 连接、摘要改用 `OperationsCatalog.rank_name`（不再重复「2 格」）；返回部署走顶栏「开始游戏」页签 | `scenes/main.tscn`、`scenes/main.gd`；`tests/test_vault.gd`（`%VaultGrid` 导航断言）与 `tests/test_operations.gd` 仍通过 |
| 4 | **无意义的说明文字太多** | 精简：`battle.tscn` 的 `MapKeys`（去掉「踩上开放信标自动撤离 / 数字 1 的机关…」）、`Legend`、`FieldTaskObjective` 默认值、宝箱背包标题；`battle.gd` 的交谈提示「F 交谈 X（余 N）」、选格提示「X · 射程 6 · WASD 选格 · F 确认 · Esc 取消」、副本 / 撤离 HUD 短句（「F 返回主图」「副本剩 N 回合」「自动撤离中 x / y」「副本入口：名」）、宝箱状态与背包 / 保险箱提示（「放不下 X」「只能替换，不能卸下」）、暂停提示、报告首行；`SetupBattleCommand` 开场日志只留「进入战斗：W×H，N 个敌人」；`inventory_panel.tscn` 提示行「拖到槽位穿戴 · R 旋转 · 双击穿戴 / 入箱」；`pause_panel.tscn` 默认提示；`settings_panel.gd` 各页说明改短句；`main.gd` toast / 页签底部提示、`main.tscn` 的 `HubSubtitle` / `MapBrief` / `LogLabel` 默认值；`operations_panel.gd` 删任务/工坊副标题与「行动规则」三行说明、删设施卡 `brief` 段、报酬改「报酬 N 信用」 | `battle.tscn`、`battle.gd`、`inventory_panel.tscn`、`pause_panel.tscn`、`settings_panel.gd`、`main.gd`、`main.tscn`、`operations_panel.gd`、`core/commands/setup_battle_command.gd` |

验证方式：除逻辑测试外，用**非 headless 渲染**（`godot --path . --rendering-driver opengl3 --script <临时探针>`，抓 `get_viewport().get_texture().get_image()`）截取仓库页 / 晴天战斗 / 雾天战斗三张图逐项目检：保险箱独立面板、墙与地面区分、雾天仅玩家周围一圈可见、HUD 文案精简；门禁 `GATE: PASSED (31 suites, clean startup)`。临时探针与截图已删，不留在仓库内。

### 11.5 后续修订：对话布局与雾天柔边（2026-12-29 用户第二批反馈，同日）

| # | 反馈 | 改动 | 涉及文件 / 测试 |
|---|---|---|---|
| 5 | **雾气太僵硬、不要显示圆**：只要一个减淡的圆形视野范围 | 删掉 `draw_arc` 淡雾环与按格方罩；改为 `BattleBoardView._draw_fog_veil`：以玩家为中心的 `GradientTexture2D`（512×512 径向渐变）盖住整个棋盘区域——`sight_radius`（4 格）内全透明，向外 2.6 格平滑减淡到深雾（0.96），**无硬边圆环、无地图矩形边界**；`_draw_cell_visible()` 在规则 `known()` 半径外多渲染 2 格半可见格，由遮罩逐渐压暗（规则仍严格 4 格，`test_weather` 不变）；`_draw_weather` 的 fog 分支清空（雾天只由遮罩表现） | `scenes/ui/battle_board_view.gd`（`_fog_tex / _fog_key`、`_draw_fog_veil`、`_draw_cell_visible`、`_draw` 6.55 调用） |
| 6 | **对话框太大**：只要简单的对话语句在下部分黑屏显示，选项在屏幕右下侧类似巫师三 | `DialogueLayer` 重做布局：删 `DlgPanel` / `DlgPortrait` / `DlgRule` / `DlgPortraitGlyph`；新增 `DlgContent`（淡入淡出容器）→ `DlgLine`（VBox，锚在底部黑条内：`DlgSpeaker` 金 14px + `DlgText` 19px 正文，打字机不变）+ `DlgOptions`（右下侧、黑条上沿之上 22px：右对齐自动向上撑开，半透明深底行、无边框；悬停 / 选中行左 3px 金条 + 金色底 0.16；高亮行不透明 / 其余 0.58）+ `DlgHint` 右下角小字；`present()` 忽略 `glyph`；黑边比例 / Tween / 打字机 / 键盘 / 鼠标 / 选项语义 API 全部保留 | `scenes/ui/dialogue_layer.tscn`、`scenes/ui/dialogue_layer.gd`；`tests/test_dialogue.gd` 新增 3 条布局断言（语句在底部黑条内、选项列在屏幕右侧、选项列在黑条上沿之上）；真实截图核对（黑条内语句 + 右下选项列） |

验证：`tests/test_dialogue` / `test_weather` / `test_elements_weather` 单跑通过；非 headless 截图核对新对话层与雾天柔边视野；临时探针与截图已删；门禁 `GATE: PASSED (31 suites, clean startup)`。

### 11.6 对话行排版微调（2026-12-29 用户第三批反馈，同日）

- 反馈：「对话文字居中，名字在左边，不是上面。比如 拾荒客：巴拉巴拉…」
- 改动：`DialogueLayer` 的 `DlgLine` 从竖排两行（名字上方、正文下方左对齐）改为**单行横向居中**：`HBoxContainer`（`alignment = CENTER`，锚在下黑条内垂直居中）+ `DlgSpeaker`（金 18px）+ 新增 `DlgColon`（「：」）+ `DlgText`（19px，去掉 autowrap，打字机仍作用在正文 Label 的 `visible_characters`）；选项列 / 提示 / 黑边不变。
- 测试：`tests/test_dialogue.gd` 的布局断言改为「名字在正文左边」「名字与正文同一行」「`line_box.alignment == CENTER`」；截图核对单行居中「拾荒客： 别站在风口…」。文档：rulebook §1.15 对话行、README、EDITOR。

### 11.7 大厅首页三层分离：背景 / 氛围 / 人物精灵（2026-12-29 用户反馈，同日）

- 反馈：「大厅希望人物、背景、氛围分离，人物是有动效的精灵图形式，氛围也需要有符合的动效」。
- 素材（ImageGen 生成 2 张，已入 `assets/art/lobby/`，提示词见该目录 `README.md`）：
  - `safehouse_bg.png`（2709×1524，以原 `safehouse.png` 为参考编辑掉中央人物并重绘场景）：**纯背景**；`main.tscn → Root/Background` 改用这张（仓库 / 委托板 / 工坊页经 `Shade` 压暗，不再出现人物）。
  - `operator_full.png`（1664×2496，透明底）→ 按 alpha>0.08 裁包围盒（761×1892）→ 缩到 980px 高 → 6 帧呼吸（`sy=1+0.011·sin`、`sx=1−0.005·sin`，缩放锚脚底、底部留 8px）→ 横向 spritesheet `operator_idle.png`（2796×988，6 × 466×988）。
- 表现层 `scenes/ui/hub_stage.gd`（`class_name HubStage extends Control`，纯视图，无架构写入）挂在 `HubPage/HubStage`（首个子节点，压在 UI 之下）：
  - **背景**：`_draw` 铺 `backdrop`；顶部 / 底部暗角条。
  - **氛围**：`_draw` 画提灯暖光呼吸（`LAMP_POS`，含灯芯微闪）、控制台冷光（`CONSOLE_POS`）、拱窗雨丝（`WINDOW_RECT`，38 条斜线循环下落并裁在窗内）、地面薄雾（两条水平漂移带）、人物脚下椭圆投影、背景浮尘（30 颗暖色小点上浮 + 闪烁）；前景子层 `HubStageFront`（`draw` 信号回调用 canvas 绘制）画提灯旁 10 颗上升火星、极淡浮尘薄幕与底部暗角。
  - **人物**：`Sprite2D` 子节点 `OperatorSprite`（`texture = operator_sheet`、`hframes = 6`），`_process` 按 `_clock * operator_fps`（5 fps）切帧、`rotation = sin(_clock*0.85)*0.006`（脚底为轴微摆）；站位 `operator_center_x 0.485 / operator_feet_y 0.925 / operator_height_ratio 0.80`，`resized` 时重算缩放与脚底偏移；页面隐藏（`is_visible_in_tree()` 为假）时停止更新。
- 未改 `scenes/start.tscn`（标题画面仍用原含人物整图 `safehouse.png`）。
- 验证：非 headless 截图核对新首页（分层人物 + 新纯背景 + 提灯/雨窗/浮尘 + UI 层次）与仓库页（纯背景压暗、保险箱独立面板不受影响）；临时探针与截图已删；门禁 `GATE: PASSED (31 suites, clean startup)`。
- **修复顶栏被舞台盖住**（用户反馈「上面一栏内容不见了」）：`HubStage` 是 `HubPage` 的全屏不透明子节点，而 `Root/Content` 里顶栏节点（`Header / Brand / Terminal / HomeTab / StashTab / TasksTab / BaseTab / TasksDot / Credits / MenuButton`）原本排在 `HubPage` 之前 → 被舞台背景盖住。修正：把这组顶栏节点整体移到页面节点（`HubPage / WarehousePage / TasksPage / FacilitiesPage`）之后、`LogLabel / EditorButton` 之前绘制（`scenes/main.tscn` 节点顺序调整，不改任何脚本）；`tests/test_operations.gd` 增加回归断言：首页挂载 `HubStage`（含 backdrop + operator_sheet 贴图）且 `%HomeTab` 在节点顺序上晚于 `%HubPage`（顶栏画在舞台之上）。

### 11.8 局内背包面板补 4 格快捷栏（2026-12-29 用户反馈，同日）

- 反馈：「打开背包界面也要有四个快捷栏」——`Tab` 面板原来只有一行文字「快捷补给：未携带 / 补给 1.xx 2.xx」。
- 改动：`inventory_panel.tscn` 的 `InvQuick` Label 换成 `QuickRow`（HBox：`QuickTitle`「快捷补给」+ `%InvQuickBar`，脚本 `quick_bar.gd`、`art = field.tres`），复用与 HUD 底部快捷栏同一个 `QuickBar`（4 格、格底图 + 物品图标 + 左上按键角标 1–4、悬停 tooltip）；`inventory_panel.gd` 的 `refresh(...)` 参数 `quick: String` → `quick_items: Array, quick_keys: PackedStringArray` 并调 `quick_bar.set_loadout(...)`；`battle.gd` 抽出 `_quickbar_items()` / `_quickbar_keys()` 给 HUD 快捷栏与背包面板共用（背包里已不存在的条目自动不显示；空 loadout 也画 4 个空槽）。
- 测试：`tests/test_elements_weather.gd` 的真实场景用例新增：进入战斗后按 `Tab` 打开背包 → `%InvQuickBar` 存在、`QuickBar.SLOT_COUNT == 4`、`_items.size() == 1`、`_keys.size() == 4`、最小宽度容纳 4 格 → 再按 `Tab` 关闭；截图核对 4 格图标 + 角标 1–4。

### 11.9 快捷补给栏可装卸（2026-12-29 用户反馈「不能装备到快捷栏」，同日）

- 反馈：局内拾取的消耗品进不了快捷栏（`loadout` 只在进局时从背包挑前 4 件，之后固定不动），背包面板里的 4 格只是只读展示。
- 规则/模型：`BattleModel` 的 `loadout` 改为**固定 4 槽**（`LOADOUT_SLOTS = 4`，下标 = 槽位，空槽 `{}`；新增 `loadout_slots()`、`assign_loadout_slot(slot, entry)`、`clear_loadout_slot(slot)`）；`get_loadout()` 仍返回紧凑列表（兼容旧断言）；`remove_loadout_slot` / `remove_loadout_by_uid` / `prune_loadout` 只清对应槽，**不再左移**（用掉 1 号位后，2 号位仍按键盘 2 使用）；快照往返补齐 4 槽。
- 新命令 `core/commands/set_loadout_slot_command.gd`（`SetLoadoutSlotCommand(slot, uid)`，`uid = -1` 清空）：只接受 `tag == "消耗品"` 且在背包里的物品；同一 uid 已在别格时先从原格挪走；目标格原物品只解除绑定（仍留背包）；0 回合、仅局内未结算时生效；返回 `applied / reason / notice / replaced`。
- UI（`QuickBar` + `InventoryPanel` + `battle.gd`）：
  - 把背包里的消耗品**拖到快捷栏某格**松手 → 装到该格（`battle.gd::_try_quickbar_drop` 在拖拽分支优先拦截左键松开；拖拽中悬停格金框高亮 `set_drop_hover`；非消耗品拒绝并提示「只有消耗品能放进快捷栏」）；
  - **点击已占用快捷栏格** → 清空该格（`QuickBar.slot_clicked` → `_on_quick_slot_clicked`）；
  - **双击背包里的消耗品**（`Tab` 面板）→ 未装则装到第一个空槽，已装则移出，满则提示「快捷栏已满，拖到指定格替换」（`_quick_equip_or_remove`）；非消耗品双击仍入保险箱；
  - HUD 底部快捷栏与背包面板共用 `_quickbar_items()`（按槽位返回 4 项、过滤背包里已不存在的条目）；`QuickBar` 支持空槽占位与按槽位绘制。
- 测试：`tests/test_elements_weather.gd` 新增 `_test_loadout_slot_command`（装到槽 0 替换旧件、挪到槽 2 原槽清空、清空、非消耗品 / 越界 / 不存在 uid / 空槽清空拒绝、用掉槽 0 不清槽 1、快照往返）；真实场景用例追加：打开 `Tab` 面板 → 快捷栏按槽位显示（槽 0 冷凝罐 / 槽 1 空）→ `slot_clicked.emit(0)` 移出（物品仍背包）→ 双击背包冷凝罐装回 1 号位；截图核对 3 件消耗品摆到槽 0/2/3 时面板与 HUD 快捷栏同步（1 冷凝罐 / 2 空 / 3 烟雾弹 / 4 军粮）。同步更新 `tests/test_elements_weather.gd::_test_chain` 与 `tests/test_weather.gd` 里依赖「用掉后左移」的槽位索引。门禁 `GATE: PASSED (31 suites, clean startup)`。

### 11.10 交锋窗口倒计时改为细亮进度条（2026-12-29 用户反馈，同日）

- 反馈：「弹反的窗口时间不要现在这个显示，弄成很细但是比较亮眼的进度条倒计时，像蓝笔画的那个一样，有弹反的窗口就显示，其他时间不显示」。
- 改动（`scenes/ui/battle_board_view.gd`）：
  - 删除交锋窗口顶部的文字提示条（`draw_rect` 暗条 + 「Space 弹反 · 方向键闪避  0.23 s」文字）；
  - 新增 `_window_total`（`set_window` 记下总时长）与 `_draw_window_bar(origin)`：在**玩家 token 头顶**画一条很细的亮色倒计时进度条——暗底轨道 + 外发光（随剩余时间脉动）+ 高亮芯 + 顶部白色高光 + 右端白色前沿亮点；剩余时间从满格向左收缩（`frac = remaining / total`）；待选时青蓝（`Color(0.76, 0.97, 1.0)`），**已选弹反 / 借步后转金色定格**；
  - 只在 `_window_active` 为真（交锋窗口激活）时绘制，其它时间不显示；红区高亮与键盘操作不变。
- 验证：非 headless 截图核对（窗口剩余 0.42/0.70 的青蓝细条 / 已选弹反的金色定格条都位于玩家 token 头顶、不与血条重叠）；临时探针与截图已删；门禁 `GATE: PASSED (31 suites, clean startup)`。
- **修复「没看到进度条」**（用户反馈）：首版进度条画在 `cell_top - 0.17×tile`，正好落在玩家血条牌（`_draw_player_status` 在格子顶 −8 unit 起画血条）的覆盖范围内，且绘制顺序在玩家 token / 状态牌之前 → 被血条整条盖住。修正：① 位置改为「血条上沿（`cell_top − 8×unit`）再上抬 `max(6, 4×unit)` + 条高」；② 绘制调用从第 4 段移到第 6.56 段（`_draw_fog_veil` 之后、`_draw_targeting` 之前），位于所有 token / 状态牌 / 特效之上；③ `_draw_window_bar` 内自检 `_window_active`。真实 `_open_window` 流程截图核对：青蓝细条清晰显示在玩家血条上方，不再被遮挡。

### 11.11 受击假血机制（2026-12-29 用户反馈，同日）

- 反馈：「任何东西受到伤害后，血条有一个假血机制」。
- 范围：所有有血条的单位——主角（血条像素牌）、敌人 / 被激怒的中立者、和平中立者。纯表现层，不改任何模型血量与回合规则。
- 规则（常量在 `BattleBoardView`）：`GHOST_HOLD = 0.35s`（受伤后旧血量以亮色滞留块保留的等待时间）、`GHOST_DRAIN_TIME = 0.9s`（满条从旧血量排空到真实血量的速度 = `max_hp / 0.9` 每秒）；新受伤会重置等待并从上一拍血量续上滞留块；回血 / 重开 / 换关立即贴合真实血量；单位离场即清除对应条目；`set_state` 换模型时清空 `_hp_fx`。
- 实现：
  - `BattleBoardView`：新增 `_hp_fx`（key = `"player"` / 敌人 int id / `"n%d"` 中立者 id → `{value, last, delay}`）、`_update_hp_ghosts(delta)`（在 `_process` 里调用，返回是否仍在滞留 / 排空并触发重绘）、`_track_hp_ghost(...)`、`_ghost_of(key, hp, max_hp)`；敌人 / 中立血条与主角状态牌分别把自己的假血值传给 `PixelUI.draw_enemy_plate / draw_player_plate`；
  - `PixelUI.draw_enemy_plate(..., dim, ghost_hp = -1)` 与 `draw_player_plate(..., blink_phase, ghost_value = -1)`：在真实血量填充右侧画出亮色滞留段（`Color8(255, 238, 186~198, 238)` + 顶行白色高光；休眠 / 压暗时同步压暗），真实血量填充与居中数字不变（数字仍显示真实当前生命）。
- 测试：`tests/test_exploration.gd` 新增断言——受伤后 1 帧内 `_ghost_of("player")` 仍为旧血量（滞留）、经过 1.5s 的 `_process` 后回落到真实血量（排空）、回血后立即贴合真实血量。截图核对：玩家 55/100 与敌人 35/80 时血条上真实填充右侧有亮色滞留块，1.3s 后滞留块消失。

### 11.12 局内提示改为顶部 Toast 浮层（2026-12-29 用户反馈，同日）

- 反馈：「框住的这种提示话语不要这样破坏整体UI，单独开一个提示的弹窗显示，在屏幕中上方，和其他游戏一样」——原 `InventoryPanel` 里的 `%InvNotice` 行（如「已装到快捷栏 1 号位：烟雾弹」）内联在面板正文里，出现时会撑高卡片、顶乱排版。
- 新增 `scenes/ui/battle_toast.gd`（`class_name BattleToast extends Control`，纯视图，满屏 `mouse_filter = IGNORE`）：屏幕中上方（顶部 HUD 下方 `TOP_Y = 102`，水平居中）纵向堆叠提示——暗底 `Color(0.045, 0.052, 0.068, 0.94)` + 金描边 `Color(0.90, 0.76, 0.46, 0.85)`、圆角 4px、`FONT_SIZE = 16`、高 36；`FADE_IN 0.12s`（上浮 8px）/ `HOLD 1.6s` / `FADE_OUT 0.32s`；同屏最多 3 条；相同文本只刷新计时不叠加；`show_message / clear_messages / active_texts`。
- `scenes/battle.gd`：`_on_controller_ready` 在 `_inv_panel` 之后把 `_toast = BattleToast.new()` 挂到 `_root`（最后挂载，保证压在背包 / 对话面板之上）；`_inv_notice` 改成属性 setter——任何非空赋值都转发 `_show_battle_toast(value)`，不再进面板；`_start_raid` 清空消息；`_refresh_inventory_ui` 调 `refresh(...)` 时去掉 notice 参数。
- `scenes/ui/inventory_panel.tscn / .gd`：删除 `%InvNotice` Label 节点、`notice_label` 与 `refresh` 的 `notice` 参数（面板不再有内联提示行；宝箱面板的 `_chest_status` 上下文状态行保留）。
- 测试：`tests/test_elements_weather.gd` 场景用例新增——战斗场景挂载 `BattleToast`、背包面板无 `%InvNotice`、点击快捷栏格后 `active_texts()` 含「已移出快捷栏：冷凝罐」、双击装回后含「已装到快捷栏 1 号位：冷凝罐」。截图核对：提示以金边小条浮在屏幕中上方（打开背包面板时压在卡片上沿），面板卡片高度不再变化。
