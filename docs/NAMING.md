# NAMING.md — TileExtract 命名规范

> **本文是项目命名的唯一权威正文。** 通用层的 Godot 官方规范（文件/类/变量/信号/枚举的基础大小写规则）见
> [`addons/gd-common/agent.md`](../addons/gd-common/agent.md) 2.2 节，本文不复制，只写**项目级特化**：
> 各层类的后缀约定、数据 ID、存档键、场景节点、美术/音频/文档/测试与工具的命名规则。
> 两边冲突时：基础大小写规则以 gd-common 为准，项目层级与后缀约定以本文为准。
>
> 改动本文的流程同 `ARCHITECTURE.md` 第 4 节：改正文 → 更新文档地图索引 → 需要时补断言 → 跑 `bash scripts/verify.sh`。

---

## 0. 一页速查

| 对象 | 规则 | 示例 |
|---|---|---|
| 文件 / 目录 | `snake_case`，纯小写 ASCII | `battle_model.gd`、`yunling/` |
| 全局类（`class_name`） | `PascalCase`，与文件名一一对应 | `BattleModel` ↔ `battle_model.gd` |
| 架构层类 | 基类名 + 职责后缀 | `XxxModel` / `XxxSystem` / `XxxCommand` / `XxxQuery` / `XxxEvent` |
| 数据表 | `XxxCatalog` / `XxxLibrary`，不叫 Manager | `LootCatalog`、`RoomLibrary` |
| 场景节点 | `PascalCase` | `InventoryPanel`、`ExtractTimer` |
| 函数 / 变量 | `snake_case`，布尔用 `is_ / has_ / can_ / should_` | `is_free_cell`、`has_flag`、`can_place`、`should_enter_play` |
| 私有成员 / 虚方法 / 回调 | 前置 `_`，事件回调 `_on_<事件>` | `_draw`、`_on_extract_tick`、`_on_game_loaded` |
| 信号 | 过去式 | `slot_clicked`、`value_changed` |
| 常量 / 枚举成员 | `CONSTANT_CASE` | `MAX_HISTORY`、`LOADOUT_SLOTS` |
| 枚举名 | `PascalCase` 单数 | `enum Element` |
| 内容 ID（物品/地形/地图…） | 小写 `snake_case` ASCII，写进存档后不改名 | `cryo_vial`、`sunk_hold`、`weather_watch` |
| 任务（工单）编号 | 章节 `c1` → 任务 `c1mq01`（主线）/ `c1sq01`（支线）/ `c1kq01`（委托）→ 子流程 `c1mq01_01`（见 §2.4） | `c1mq01`、`c1mq01_01` |
| 存档 key / 设置键 | `snake_case`；设置键是面向玩家的中文词，例外 | `"volume"`、`"交互"` |
| 测试套件 | `tests/test_<feature>.gd`，`extends SceneTree`，不写 `class_name` | `tests/test_phone.gd` |
| 文档 | 根目录大写，`docs/` 下小写 `snake_case` | `ARCHITECTURE.md`、`docs/NAMING.md` |
| 美术 / 音频资源 | `snake_case`，音频 `sfx_` / `bgm_` 前缀 | `operator_idle.png`、`sfx_ui_click.wav` |

**两条底线**

1. **全项目运行时资源文件名纯小写 ASCII**（无空格、无中文、无大写）。Windows/macOS 大小写不敏感、导出的 PCK 大小写敏感 —— 大小写混用会导致**只在导出版本上**资源丢失。
2. **ID 一旦写进存档 / 统计键，就冻结**。改显示名可以，改 ID 必须走 `_migrate()` + 版本加一（见 `agent.md` 4.3）或保留旧 ID 别名。

---

## 1. 代码文件与类

### 1.1 文件与 `class_name` 一一对应

```text
class_name BattleModel        →  battle_model.gd        ✅
class_name GridGridView       →  grid_view.gd           ❌（类名多一层 Grid）
class_name SearchRingView     →  search_ring.gd         ❌
```

- 一个 `.gd` 文件至多一个 `class_name`；**场景脚本（`scenes/*.gd`）默认不写 `class_name`**，除非其他脚本需要以类名引用（如 `scenes/ui/inventory_panel.gd` 的 `InventoryPanel`）。
- 项目类**不加前缀**（`Gx` 前缀留给 `addons/gd-common`）；**不新增 `XxxManager` 类**，autoload 仅限 `agent.md` 4.2 列出的五个。
- 场景文件与脚本同名同目录：`scenes/battle.tscn` + `scenes/battle.gd`。

### 1.2 架构层的后缀即职责

| 目录 | 后缀 / 形式 | 命名要求 | 示例 |
|---|---|---|---|
| `core/models/` | `XxxModel` | 名词，单数，状态容器 | `BattleModel`、`VaultModel`、`BackpackModel` |
| `core/systems/` | `XxxSystem` | 名词或动名词，跨场景规则 | `BattleSystem`、`DialogueSystem` |
| `core/commands/` | `XxxCommand` | **动词开头**，`_on_execute()` 是写入路径 | `MovePlayerCommand`、`TradeNeutralCommand` |
| `core/queries/` | `XxxQuery` | 描述问题本身：名词性 `XxxSummaryQuery` 或判定式 `CanPlaceQuery` | `LoadoutQuery`、`CanPlaceQuery` |
| `core/events/` | `XxxEvent` | **过去式**，已发生的事实 | `RaidFinishedEvent`、`PhoneCallStartedEvent` |
| `core/data/` | `XxxCatalog` / `XxxLibrary` | 静态数据表 / 可查表，`extends RefCounted`，`@tool` 可选 | `LootCatalog`、`TerrainCatalog`、`QuestLibrary` |
| `core/data/*.tres` | 关卡名 `snake_case` | 资源类 `RaidRoom`；`.tres` 名 = 关卡语义名，不叫 `level_1` | `basin.tres`、`sunk_hold.tres` |
| `core/utilities/` | `XxxUtility` 仅用于封装引擎/系统 API；其余按职责取名 | `Schema`（校验）/ `Store`（持久化）/ `Library`（查表）/ `Pack`（数据包） | `AudioBusUtility`、`ProfileStore`、`NarrativePack` |

判断口诀：**Model 存状态、System 算规则、Command 改状态、Query 只读、Event 说事实、Catalog/Library 供数据**。

### 1.3 函数与成员

| 对象 | 规则 | 示例 |
|---|---|---|
| 公共函数 | `snake_case`，动词优先 | `apply_element`、`exit_is_open`、`build_tiles` |
| 布尔判定 | `is_ / has_ / can_ / should_` | `is_water`、`has_flag`、`can_place`、`should_enter_play` |
| 信号处理 | `_on_<源><事件>` | `_on_extract_tick`、`_on_game_loaded`、`_on_quick_slot_clicked` |
| 内部辅助 | `_` 前缀 | `_paint_terrain`、`_intent_for`、`_try_quickbar_drop` |
| 虚方法覆写 | 保留基类名 | `_on_init`、`_on_execute`、`_draw` |
| 私有状态 | `_` 前缀 | `_neutrals`、`_terrain_turns`、`_targeting` |
| 数据常量 | `CONSTANT_CASE`；表结构用全大写复数 | `ITEMS`、`TERRAINS`、`WEATHERS`、`TASKS`、`DIALOGUES`、`LOADOUT_SLOTS` |
| 枚举 | 单数 `PascalCase`，成员 `CONSTANT_CASE` | `enum Element { EARTH, WATER }` |
| 信号 | 过去式；发声按钮带 `_clicked` | `slot_clicked`、`value_changed` |

单位约定（不变量名里带单位简写）：拍数 `_turns`、格坐标 `Vector2i` 参数名 `cell`/`pos`、像素尺寸不缩写；接口参数用 `xxx_uid` 而非 `id`（存档 UID 与内容 ID 是两类东西，见 §2）。

---

## 2. 内容 ID 与数据键（契约层）

> 这一层的命名**优先级最高**：改一个字母就是破坏存档。

### 2.1 内容 ID

- 形式：小写 `snake_case` ASCII，`[a-z][a-z0-9_]*`；**ID ≠ 显示名**（显示名在 `name`/`title` 字段里，中文随意）。
- 覆盖范围：物品 `LootCatalog.ITEMS`、地形 `TerrainCatalog`、天气 `WeatherCatalog.IDS`、新增内容表 `PICKUPS`/`VARIES`、联系人 `DIALOGUES`/`PhoneCatalog`、地图 `RaidRoom` 的 `.tres` 文件名、电话剧本 id。（**任务/工单编号另有一套层级编号规则，见 §2.4**。）
- 示例：`cryo_vial`、`ignite_vial`、`smoke_pod`、`medkit`、`weather_watch`、`sunk_hold`、`scavenger`。
- 约束：
  - 新增内容**只能新增 ID**，不能改名或复用旧 ID；废弃 ID 保留占位并注明「已废弃」，不复用。
  - 同一 ID 在数据表、图标、存档、统计键中**必须一致**（例：物品 `cryo_vial` ↔ `assets/icons/items/cryo_vial.png`）。
  - 统计 `metric` 键只能用 `[a-z0-9_]`；标题与叙述不得充当 ID（见 `docs/DEVELOPMENT.md`「任务与副本」）；任务/工单编号按 §2.4。

### 2.2 特殊字符键（不适用 snake_case 的三处例外）

| 例外 | 实际形式 | 规则 |
|---|---|---|
| 地形 glyph（`BattleSystem.build_tiles`） | 单字符：`#`（墙）、`~`（水）、`%`（沼泽）、`L`（岩浆）等 | 单 ASCII 字符，只在数据表与解析函数里出现；语义名走 `TerrainCatalog` 的 `snake_case` 键 |
| 设置键 `SettingsModel.KEYS` | 中文玩家词：`"交互"`、`"背包"`、`"补给一"` | 面向玩家的键位名，设置面板直接显示，**保持中文不改**；新增键名沿用中文 |
| 存档 / 设置 JSON key | `snake_case` ASCII：`volume`、`controls`、`master_volume` | 遵循 `agent.md` 4.3：改名即破坏存档，必须迁移 |

### 2.3 存档相关

- 键名 `snake_case`，与字段语义一致；资源 UID 类字段用 `xxx_uid` 后缀，内容引用用 `xxx_id` 后缀，二者不混。
- 任何键改名/删除 → `SaveUtility._migrate()` 补默认值 + `SaveSystem.set_version()` 加一（`agent.md` 4.3）。

### 2.4 任务编号与事件树

**只编三层：章节 → 任务 → 子流程。** 本项目暂不处理 ActionBlock。

| 层级 | 写法 | 第一章示例 |
|---|---|---|
| 章节 | `c` + 一位章号（1–9） | `c1` |
| 任务 | 章号 + 类型 + 两位序号 | 主线 `c1mq01`、支线 `c1sq01`、委托 `c1kq01` |
| 子流程 | 完整任务号 + `_` + 两位序号 | `c1sq01_01`、`c1sq01_02` |

全小写。每章的主线、支线、委托分别从 `01` 排起；每个任务的子流程也从 `01` 排起。**正式编号不回收，不因调序或改标题而重编。**

#### 事件树怎么读

1. **看章节**：多章稿默认收起，章节卡显示章内路线缩略图，章间连线保留。单章稿直接展开。
2. **看任务**：点击章节展开任务，点击章标题收起。灰实线表示顺序，蓝实线表示并行或汇合，红虚线表示互斥。连线依据任务前置；未填前置时沿用任务列表顺序。
3. **看子流程**：点任务，右栏按事件先后列出编号、标题、行动和类型。点事件编辑，点返回回到序列。没有有效关联事件时，右栏才按游戏出击阶段展示，并标注来源。未挂到任务的事件从「未归属」进入。

以「夜班邮路」副本为例：

```text
c1  秋雨值班簿
├─ c1sq01  末班邮袋
│  ├─ c1sq01_01  末班车回站
│  └─ c1sq01_02  收发室不肯拉闸
├─ c1sq02  零点转接       3 个关联事件
└─ c1kq01  给早班留盏灯   2 个关联事件
```

#### 哪些编号不能改

- **画布显示号**：已有符合规则的游戏编号或任务 ID 时优先沿用。旧稿缺少规范号时按章节、类型和顺序生成阅读用编号，调序后可能变化。子流程序号表示当前列表顺序，不是存档键。
- **原稿引用**：`M01`、`N01` 等内部 ID 仍供角色、变量和事件跳转使用。事件的下一节点不等于任务的解锁条件。
- **游戏工单号**：网站 `tile.key` 导出为游戏 `id`。保留旧 11 张内置工单和示范包的 `post_` 编号，不用显示号覆盖。游戏包只支持支线、委托；主线可在图中设计，不会自动变成电话任务。

新游戏工单号限 1–48 位小写字母、数字和下划线，禁用 `con`、`prn`、`aux`、`nul`。不能与内置或本地工单冲突。已接取或已完成的任务改版须另取编号，并检查下游前置引用。详见[叙事互通](design/narrative_bridge.md)。

---

## 3. 场景与节点

- 场景文件 `snake_case`（`battle.tscn`、`phone_layer.tscn`、`inventory_panel.tscn`）。
- 根节点名 = 脚本类名（去后缀）：`InventoryPanel`、`PhoneLayer`、`DialogueLayer`、`PausePanel`。
- 子节点 `PascalCase`，按功能块取完整名词：`Header`、`Card`、`Padding`、`InvWeaponSocket`、`ExtractTimer`。
- **界面唯一引用的节点**：勾选 `unique_name_in_owner`，代码里用 `%NodeName` 取（`%VaultGrid`、`%VaultSummary`、`%InvWeaponSocket`）；同一节点被多处使用时才走 `@onready var` + 路径。
- 短前缀仅在**节点集合很强**时使用（如 `Inv*` 表示背包面板内控件），前缀保持一致；不发明通用缩写（`Btn`→`Button`、`Lbl`→`Label` 不缩写）。
- 定时器节点按用途命名（`ExtractTimer`、`SearchTimer`），不叫 `Timer2`。

---

## 4. 资源命名

### 4.1 美术（`assets/art/`、`assets/icons/`）

```text
assets/art/yunling/<模块>/...      题材资源：enamel / field / hud / inventory / stage
assets/art/lobby/safehouse_bg.png  大厅背景；operator_idle.png / operator_full.png 角色图
assets/icons/items/<item_id>.png   物品图标 = 物品 ID 同名
assets/icons/containers/<tier>.png 容器图标 = 品质 key 同名（white / green / blue / purple / gold / red）
assets/art/ui/btn_<state>.png      UI 皮肤：btn_normal / btn_hover / btn_pressed / btn_disabled
assets/art/ui/panel_window.png     面板底图 panel_<名>
```

- 状态帧用 `<名>_<状态>.png`（`btn_hover`、`operator_idle`）；`_bg` / `_full` / `_idle` 为后缀语义。
- `.aseprite` 源文件与导出 PNG **同名**，同目录并存；`.import`、`.uid` 与资源同名并提交。
- 新增美术目录放 `assets/art/yunling/<模块>/`，并在该目录留下 `README.md` 说明分层与导出方式（`docs/DEVELOPMENT.md` 要求）。

### 4.2 音频（`assets/audio/`）

- 新增音效统一 `sfx_<动作或对象>.wav`（`sfx_ui_click.wav`、`sfx_match.wav`、`sfx_phone_ring.wav`）；BGM 用 `bgm_<名>`。
- 映射集中在 `core/utilities/audio_library.gd`（`agent.md` 4.5），不散落路径字符串。
- 历史遗留无前缀文件（`match.wav`、`strike.wav`、`warn.wav` 等）不强制批量改名，见 §7。

### 4.3 视觉风格（`visual/`）

- 风格目录 `visual/styles/<style>/`，材质 `materials/<name>.tres` + `textures/<name>_<通道>.png`（`albedo` / `roughness`），着色器 `shaders/<name>.gdshader`。
- 规则沿用 `visual/README.md`，本文不重复。

---

## 5. 测试、工具与文档

| 对象 | 规则 | 示例 |
|---|---|---|
| 项目测试 | `tests/test_<主题>.gd`，一个主题一个套件，`extends SceneTree`，不写 `class_name` | `tests/test_phone.gd`、`tests/test_elements_weather.gd` |
| 共享库测试 | `addons/gd-common/tests/test_*.gd`，由共享库维护 | — |
| 测试夹具 | `tests/fixtures/`，文件名 `snake_case` | — |
| 工具脚本 | `tools/<域>/<动作>.{gd,py,lua}`，`snake_case`，动作开头 | `tools/art/stage_export.lua`、`tools/export_narrative.gd` |
| 根目录文档 | 大写文件名（既有约定，不更名） | `ARCHITECTURE.md`、`README.md`、`agent.md` |
| `docs/` 文档 | 小写 `snake_case` | `docs/NAMING.md`、`docs/DEVELOPMENT.md` |
| 设计文档 | `docs/design/<topic>_design.md` | `docs/design/v1_3_elements_weather_design.md` |
| 调参素材 | `docs/tuning/` | `docs/tuning/README.md`、`notion_rows.json` |
| 文本/注释 | 中文；代码标识符英文；固定术语用词统一 | 「残留」不写「遗留」、「代币」不写「金币」 |

文档落点规则（防漂移）：一份规则只写一处权威正文，其他位置只放链接；新权威文档必须同时补进 `ARCHITECTURE.md` 第 5 节文档地图。

---

## 6. 禁止清单

| # | 禁止 | 理由 / 检测 |
|---|---|---|
| N1 | 运行时资源文件名含大写、空格、中文、连字符 | 导出 PCK 大小写敏感，丢资源；`docs/DEVELOPMENT.md` 已定 |
| N2 | `class_name` 与文件名不对应 | 类索引与场景 `%` 引用混乱；见 §1.1 |
| N3 | 改内容 ID / 存档键却不迁移 | 破坏玩家存档与统计键（红线 R7） |
| N4 | 新增 `XxxManager` 类或第 6 个 autoload | 红线 R2，`agent.md` 4.2 |
| N5 | 项目类加 `Gx` 前缀、或往 gd-common 写项目名 | Gx 是共享库命名空间（`agent.md` 5） |
| N6 | 信号用过去式之外的形式（`do_score`）、事件类不写 `Event`、命令类不写 `Command` | 与基类契约和 `_on_*` 回调约定脱节 |
| N7 | 布尔变量不用 `is_/has_/can_/should_` 前缀 | 判定条件可读性；评审直接指出 |
| N8 | 图标文件名与物品 ID 不一致 | 图标查找按 ID 取名，`assets/icons/items/` 已按此约定 |
| N9 | 为「更顺眼」批量重命名既有 ID / 工单编号 / 存档键 / 关卡 `.tres` | 视为破坏性变更，须走迁移流程 |

---

## 7. 现状偏差与待同步（已知，不强制一次性清理）

以下是与本文不一致的既有命名，或本文新规则尚未落到代码的同步点。**不要单独为它们开重命名提交**（大 diff 且会打散引用），在**改到该文件 / 该功能时顺手对齐**即可；对齐时同步更新引用与测试。

| 位置 | 现状 | 应为 |
|---|---|---|
| `scenes/ui/grid_view.gd` | `class_name GridGridView` | `GridGridView` ↔ `grid_grid_view.gd`，或类名改为 `GridView` |
| `scenes/ui/search_ring.gd` | `class_name SearchRingView` | 同上（类名 `SearchRingView` ↔ `search_ring_view.gd`） |
| `assets/audio/` | `match.wav`、`strike.wav`、`extract.wav`、`fail.wav`、`warn.wav`、`dynamo.wav`、`phone_blip.wav`、`phone_ring.wav`、`search.wav` 无 `sfx_` 前缀 | 新音频一律 `sfx_*`；旧的保持不动 |
| 内置任务编号（旧格式） | 11 张内置/夜班任务仍用语义旧编号（`signal`、`night_mail` 等） | 冻结不重编；新内容用 §2.4 的 `c1mq01` 系列 |

自检命令（改动命名后跑，输出为空即通过）：

```bash
# 类名 PascalCase 反推的 snake_case 应与文件名一致
for f in $(find core scenes visual -name "*.gd" | grep -v addons); do
  cn=$(grep -m1 -oP '^class_name\s+\K\w+' "$f"); [ -z "$cn" ] && continue
  base=$(basename "$f" .gd)
  expect=$(echo "$cn" | sed -E 's/([a-z0-9])([A-Z])/\1_\2/g; s/([A-Z]+)([A-Z][a-z])/\1_\2/g' | tr 'A-Z' 'a-z')
  [ "$base" != "$expect" ] && echo "MISMATCH: $f -> $cn"
done

# 运行时资源不允许非 snake_case
find assets visual -type f \( -name "*.png" -o -name "*.wav" -o -name "*.svg" -o -name "*.tres" \) \
  | grep -v -E '/[a-z0-9_]+\.(png|wav|svg|tres)$'
```

---

## 8. 与其他文档的关系

| 文档 | 管什么 |
|---|---|
| `ARCHITECTURE.md` | 架构组织、需求落点、红线、文档地图（命名新规矩要在它的文档地图登记） |
| `agent.md` | 项目层约定（目录放置、专属条款、提交信息） |
| `docs/DEVELOPMENT.md` | 玩法/工单/视觉/验收约束（工单 ID、素材名的业务要求原文） |
| `addons/gd-common/agent.md` 2.2 | 通用层基础大小写规则与 `Gx` 前缀约定（本文不重复） |
| **本文** | 项目级命名规则：类后缀、ID、键、节点、资源、测试、文档与禁止清单 |
