# 数值表与 Notion 双向同步

> Notion 项目页：<https://app.notion.com/p/4447db3aad2981e3abefd2fd6e12d5b4>（TileExtract · 回合制搜打撤）
> 数值是**单一入口在 Notion、运行时事实在项目源码**：在 Notion 改值 → 同步回项目 → 跑门禁。

## 1. Notion 里有什么

| 表 | 内容 | 对应源码 |
|---|---|---|
| 全局数值（24 行） | 散落常量：能量上限、连击上限、引力墙范围、四消阈值、补给槽、交锋窗口、弹反耗能、闪避增伤、格子/核心特效、格子尺寸、搜索节拍、默认行动限、特勤处（初始信用/撤离发放/设施等级上限） | 各 `.gd` / `.tscn`（见「来源」列，精确正则回写） |
| 武器表（3 行） | 蓝/橙/紫 的耗能、伤害、形态；DPT（m=4）为派生列 | `core/data/battle_catalog.gd` → `WEAPONS` |
| 敌人表（3 行） | 守望者/近战兵/弩手 的生命、伤害、形态、周期、触发范围、死亡宝箱档位 | `core/data/battle_catalog.gd` → `ENEMIES` |
| 整备装备表（9 行） | 主武器/护具/核心 名字；护具的生命与初始能量 | `core/data/field_kit.gd` → `GEAR` / `HP` / `ENERGY` |
| 物品表（21 行） | 品质、宽高、标签、价值；单格价值为派生列 | `core/data/loot_catalog.gd` → `ITEMS` |
| 容器表（6 行） | 搜索回合、件数区间、掉落权重；期望价值/每回合为派生列 | `core/data/loot_catalog.gd` → `CONTAINERS` |
| 消耗品效果表（4 行） | 军粮/胶带/破甲弹/燃烧瓶 的回复与范围伤害 | `core/commands/use_consumable_command.gd` → `EFFECTS` |
| 机关装置表（3 行） | 升降地刺/蒸汽阀/放电线圈 的触发周期、单次伤害；作用范围与平均每回合伤害为派生列 | `core/data/turn_devices.gd` → `RULES` |
| 关卡表（3 行） | 关名、行动限、撤离回合、缓存箱档位；宽高/敌人/容器/设施格/机关数量、敌人构成、机关构成、每回合威胁为只读统计 | `core/data/{relay,basin,tidal}.tres` |
| 特勤处任务表（6 行） | 类型（主线/支线/委托）、部门、目标说明、统计指标（extract/items/search/value）、目标数量、奖励信用、前置任务、简报；指标含义为派生列 | `core/data/operations_catalog.gd` → `TASKS` |
| 特勤处设施表（3 行） | 仓储中心/训练中心/能源工作台 的升级基础费用；等级上限、满级累计费用、每级效果为派生列 | `core/data/operations_catalog.gd` → `FACILITIES` |

**机关说明**：作用范围是代码固定形状（`TurnDevices.cells()`：teeth 仅中心 1 格；vent 中心 + 上下左右各 1 格共 5 格；arc 中心 + 左右各 2 格共 5 格；均被墙/宝箱截断），表里只做展示；可改的是名字、周期、单次伤害。平均每回合伤害 = 单次伤害 ÷ 周期。
**每回合威胁** = Σ 敌人数 × 伤害 ÷ 周期 + Σ 机关数 × 伤害 ÷ 周期（全激活、全部命中玩家时的持续伤害上限，用来横向比较三张图的压力）。
**特勤处**：任务目标只统计**接取后**的成功撤离；「前置任务」填前置任务的 Key（留空或填 `—`/`无` = 无前置），自指、循环、指向不存在任务都会被校验拦下；`signal` 是初始任务（`OperationsModel` 默认已接取并追踪），不能从表里删。设施升级费用 = 基础费用 × 当前等级（1→2 付 1 倍、2→3 付 2 倍…），满级累计费用 = 基础费用 × (1+2+…+(上限−1))；每级效果按 `effect()` 与仓储高度公式推算（只读）。`storage/training/power` 三个设施固定存在，新增其他设施需同时改 `OperationsModel.levels` 与 `OperationsCatalog.effect()`。

**不在表内（不同步）**：地图字符画 `terrain`、点位 `points`、配色 `Color`、UI 动画/缓动/音效等表现参数，以及逻辑结构（攻击形态的格数由 `BattleSystem` 的 `pattern` 实现决定）。这些仍直接改代码/编辑器。

## 2. 怎么改

1. 在 Notion 里只改**数值列**（数字、下拉），**不要改 Key 列**——脚本靠 Key 匹配。
2. 派生列（DPT、单格价值、期望价值、效果说明、地图统计）是给你评估看的，改了不会回写；下次 push 会用项目重新算。
3. 「评估备注」只留在 Notion：不回写项目，push 也不会覆盖。
4. 在 Notion 新增一行 → 追加进项目数据表（物品/容器/武器/敌人/消耗品/核心/主武器/机关/任务支持；**护具不支持新增**，因为 HP/ENERGY 数组按护具顺序对齐；**设施只维护已有 3 个**，见上）。
5. 在 Notion 删行 → **不会**删除项目数据（防误删）。要删数据请直接改代码。

## 3. 同步回项目

脚本：`tools/notion_sync/notion_tuning.py`（Python 3 标准库，无第三方依赖）。

### 方式 A：WorkBuddy 中转（零配置，推荐临时调参用）

在对话里说「从 Notion 同步数值」。AI 通过 Notion 连接器查表，把变动行写成 `docs/tuning/notion_rows.override.json`（英文键、只写变动字段即可）：

```json
{
  "global": [{"key": "window_time", "value": 0.8}],
  "weapons": [{"key": "blue", "damage": 40}],
  "devices": [{"key": "teeth", "damage": 22}],
  "items": [{"key": "gear", "value": 11}]
}
```

然后执行：

```bash
python tools/notion_sync/notion_tuning.py apply --rows docs/tuning/notion_rows.override.json --dry-run
python tools/notion_sync/notion_tuning.py apply --rows docs/tuning/notion_rows.override.json
bash scripts/verify.sh
```

### 方式 B：本机直连 Notion API（配一次 token，之后一条命令）

1. 在 Notion 创建 internal integration，把项目页（及其 11 个数据库）授权给它，拿 secret。
2. 设置环境变量 `NOTION_TOKEN`（PowerShell：`$env:NOTION_TOKEN = 'secret_xxx'`）。
3. 日常命令：

```bash
python tools/notion_sync/notion_tuning.py check   # 只看差异，不写文件
python tools/notion_sync/notion_tuning.py pull    # 拉取并回写项目
bash scripts/verify.sh
```

> 直连模式用 Notion API `2025-09-03` 的 data source 端点（`/v1/data_sources/{id}/query`）。
> 本机未配置 token，因此该路径**未实测**；首次使用时先跑 `check` 看差异再 `pull`。

### 方式 C：离线 JSON

`export` 产出的 `docs/tuning/notion_rows.json` 就是完整 rows 快照；改完（或从 Notion 导出整理）后 `apply --rows` 即可。

### 反向：项目 → Notion

```bash
python tools/notion_sync/notion_tuning.py export            # 写出 docs/tuning/notion_rows.json（不需要 token）
python tools/notion_sync/notion_tuning.py push              # 推到 Notion（需要 NOTION_TOKEN；不覆盖评估备注）
```

## 4. 校验与安全

- `validate`：全局参数区间、武器/敌人形态枚举、物品占格与品质、容器权重与引用、装备槽位数量、机关周期/伤害、关卡字段范围、任务类型/指标/目标/奖励/前置引用与循环、设施费用与固定 3 设施完整性。
- `apply` / `pull` 先校验再写；任一不合法整批不写入。
- 全局参数用**精确正则**逐条替换，每条必须恰好匹配 1 次，否则报错中止（代码结构改动后不会静默改错位置）。
- 数据表按 `# >>> NOTION TUNING:XXX >>>` / `# <<< NOTION TUNING:XXX <<<` 区块整体重生成；标记外的手写代码不动。
- 回写幂等：Notion 行与项目一致时 `apply` 报 0 个改动文件。
- 支持 `--dry-run` 预演；改完跑 `bash scripts/verify.sh`（Godot 门禁：解析、泄漏、全部测试套件）。

> 同步机制未新增运行时类或架构层：游戏代码只多了区块标记注释；常量仍留在原文件，由脚本原位改值。
> 以后改代码结构若让某条全局规则失效，`validate` / `apply` 会直接报「匹配 N 次」，按提示更新 `GLOBAL_SPECS`。

## 5. 加一个新数值

1. **数据表类**：在 Notion 对应表加一行，Key 填稳定 id，再把它加入项目数据表（或 `apply` 会用 Notion 新行追加）。区块标记已覆盖整张表，无需改脚本。
2. **散落常量类**：在 `tools/notion_sync/notion_tuning.py` 的 `GLOBAL_SPECS` 加一条（key、文件、精确正则、区间、说明），在 Notion「全局数值」加对应行，`validate` 通过后即可双向同步。
3. **新关卡**：新建 `.tres` 后在脚本 `LEVEL_FILES` 加一条，并在 Notion「关卡表」加一行（Key = 文件名去掉 `.tres`）。

## 6. 当前数值评估速览（派生列会随改动自动重算）

| 口径 | 当前结果 | 读法 |
|---|---|---|
| 武器 DPT（m=4） | 阔剑 20.0 / 战锤 22.5 / 连弩 13.3 | 连弩靠直线 3 格多段找补；战锤高伤低出手率 |
| 交锋窗口 / 弹反成本 | 0.7 秒（反应披风 0.95）；空格弹反 1 点能量 | 弹反需站在红区内且能量 ≥ 1，反弹 100% 伤害 + 硬直，不占借步额度；武器耗能 2/3/4，弹反是最便宜的能量出口 |
| 容器期望价值 | 白 16.7 / 绿 47.0 / 蓝 102.6 / 紫 269.0 / 金 910.0 / 死亡宝箱 41.5 | 搜索回合 2/4/6/8/10/2 |
| 容器期望价值每回合 | 白 8.3 / 绿 11.8 / 蓝 17.1 / 紫 33.6 / 金 91.0 / 死亡宝箱 20.8 | 死亡宝箱 2 回合 41.5，性价比高于绿/蓝箱；金箱是断档收益 |
| 单格价值最高物品 | 保险箱扩容 130、疯王王冠 125、黑色软盘 116.7、破甲弹 110 | 占格与价值的兑换比 |
| 物品价值最低 | 布片 8、齿轮 10、螺栓 8/格 | 白档填充物 |
| 机关平均每回合伤害 | 地刺 6.0 / 蒸汽阀 3.0 / 放电线圈 5.0 | 周期 3/4/2，单次 18/12/10；地刺单格最痛、线圈每两回合一次最烦 |
| 特勤处经济 | 初始 1200 信用、成功撤离 +150、6 条任务报酬合计 4900；三设施满级累计 3600 / 4800 / 3000（共 11400） | 初始 + 全部任务 = 6100，还差 5300 ≈ 36 次成功撤离才能点满三设施；训练中心满级 +30 生命、能源工作台满级 +3 初始能量、仓储满级 24→60 格 |
| 关卡每回合威胁（全激活） | 北岭 17.5 / 沉雾 98.2 / 潮汐 148.3 | 北岭纯敌人；沉雾=敌人 61.2 + 机关 37.0；潮汐=敌人 97.3 + 机关 51.0（机关约占 37%/34%） |

调参时对照规则书 §6 的红灯：小兵战 >6 回合、攻击回合占比 <25% 或 >55%、单局回合消耗中位 <70 或 >115、敌人攻击被窗口化解 <20%、弹反占总输出 >50%。当前全部数值仍是 `[PLACEHOLDER]`，未经试玩验证。
