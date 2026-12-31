# TileExtract UI 一致性审计与统一规格（以云岭当铺大厅为基准）

> **状态**：**S0–S3 已落地（2026-12-31，用户拍板 D1=A / D2=B / D3=A / D4=A）**；S4 战斗浮层留待下一轮，详见 §8。
> **基线**：提交 `1a700af`（2026-12-31，v1.5 当铺大厅）· 审计日期 2026-12-31
> **基准认定**：用户所说「大厅那套」= **当前运行的云岭当铺大厅视觉体系**（1993 云岭 · 搪瓷面板 `assets/art/yunling/enamel/` + 当铺内景 `interior.png` + 铜金灯纸 / 蓝灰铁壳）。12-29 的 v2「复古铆钉宝石风」大厅已被它取代，属于待清理的旧套。若此认定有误，请在 §5 D1 纠正后再推进。
> **文档定位**：本文是 UI 视觉一致性的唯一审计与令牌权威；历史评审 [`lobby_ui_review.md`](lobby_ui_review.md)、[`battle_hud_review.md`](battle_hud_review.md) 仅作历史依据，不再作为现行规格来源。

---

## 0. 结论摘要

**当前共有 4 套 UI 语言同时使用；主题文件已经换成大厅的搪瓷套，但场景、脚本与文档里仍留着另外三套，所以「改了主题却到处是别的颜色」。**

| 关键指标 | 实测值 | 说明 |
|---|---|---|
| 脚本硬编码色 | **195 处 / 154 个不同色值**（`scenes/**/*.gd`） | 离不开主题，改主题不生效的根因 |
| 场景内主题 override | **94 处**（`start.tscn` 49、其余 45） | 其中 8 处是字色 override，其余为间距 |
| 已退役但仍入库的皮肤 | **15 张 PNG**（`assets/art/ui/`）+ 8.1 MB `assets/art/lobby/` | 运行时 0 引用，但 `README.md` / `docs/NAMING.md` 仍在指路 |
| 主题测试锁定 | **0 处** | 44 个测试套件不锁颜色/主题，视觉统一不触碰门禁 |
| 死资源引用 | `scenes/main.tscn:11` `artbg`（`sector32/station.png`） | 未被任何节点使用 |

**一句话方案**：以 `enamel.lua` 的 16 色板 + `field_theme.tres` 的 15 张 9-slice 为唯一权威，先把 `PixelUI` 令牌收成大厅一套，再按「遮罩 → 场景 override → 电话/对话 → 战斗浮层 → 死资源与文档」五批清掉硬编码色与旧套残留；**不动 Model / System / Command / 玩法数值**。

---

## 1. 基准：「大厅那套」权威规格（已确认，不得擅改）

### 1.1 权威源

| 层 | 文件 | 作用 |
|---|---|---|
| 美术主源 | `assets/art/yunling/enamel/porcelain.aseprite`（120×72，4 层，15 切片） | 唯一编辑源；`tools/art/enamel.lua` 只导出并逐像素回读 |
| 主题绑定 | `assets/art/field_theme.tres`（283 行） | 15 个 `StyleBoxTexture` + 字体/字号/变体 |
| 令牌 | `scenes/ui/pixel_ui.gd:13-67`（「云岭夜班」段） | 自绘控件只许引用这里的常量 |
| 大厅自绘 | `scenes/ui/pawnshop_view.gd`、`shop_hotspot.gd` | 1280×720 柜台内景、物件命中与标签 |
| 局内仪表 | `scenes/ui/raid_hud.gd` + `assets/art/yunling/hud/shift.png` | 128×64 切片图版，最近邻 2× |
| 图标 / 棋盘 | `assets/art/yunling/inventory/*.png`、`assets/art/yunling/field/night.png` | 32×32 位图，最近邻、无 mipmap |

### 1.2 色板（16 色，出自 `tools/art/enamel.lua:8-10`）

| 具名 | Hex | 大厅语义 | 只用在哪 |
|---|---|---|---|
| `ink` | `#080f17` | 铁壳最外描边 | 一切矩形 1px 外框 |
| `deep` | `#111b21` | 铁壳底 | 窗框底层 / 空槽 |
| `iron` | `#202f3a` | 搪瓷暗面 | 按钮常态底 / 面板底 |
| `steel` | `#324151` | 搪瓷主色 | 进度槽 / 页签 hover |
| `edge` | `#465366` | 折边 | 浮雕暗边 |
| `tin` | `#889ca9` | 锡光 | 浮雕高光边 |
| `amber` | `#f0bb70` | 琥珀主动作 | **唯一**主动作 / 焦点 |
| `paper` | `#ffe0a3` | 灯纸 | 高光 / 眉标 / 选中字 |
| `copper` | `#c37a34` | 铜 | 主动作暗面 / 印记 |
| `rust` | `#8f462a` | 锈 | 按下态底 / 阴影边 |
| `seal` | `#a34834` | 朱砂印记 | 主动作左印 / 危险点缀 |
| `dawn` | `#e0b7a7` | 晨光 | 高光过渡 |
| `glint` | `#fff0c6` | 最亮高光 | 铆钉 / 宝石切面角 |
| `rain` | `#b8dbe1` | 雨光 | 信息 / 进度填充 |
| `ash` | `#647786` | 灰烬 | 次级文字 |
| `black` | `#0b121b` | 黑铁 | 内凹黑线 |

**大厅自绘派生**（`pawnshop_view.gd` / `shop_hotspot.gd`，与上面同一光照体系）：文字 `#f1dfbc` / `#f4cf8e` / `#f2cd8d`、标签底 `#302820`、线索点 `#e5ad64`、阴影 `#111b1e`。

> **语义唯一性**：琥珀 `#f0bb70` = 玩家当前操作；朱砂 `#a34834` = 危险/印记；雨光 `#b8dbe1` = 信息/进度；绿 `#94d590` = 生命/撤离。**不再出现**薄荷绿 `#70dbb3` 作主色、旧金 `#e3b256` 作按钮底、荧光青 `#8cebff` 作高亮。

### 1.3 九宫格参数（具名四值，Godot 映射）

| 资源 | 源尺寸 | `texture_margin`（左/上/右/下） | `content_margin`（左/上/右/下） | 用途 |
|---|---|---|---|---|
| `panel_window.png` | 24×24 | 6 / 6 / 6 / 6 | 18 / 16 / 18 / 16 | 窗框、弹窗、Tooltip |
| `btn_normal/hover/pressed/disabled.png` | 24×24 | 5 / 5 / 5 / 5 | 16 / 8 / 16 / 8 | 普通按钮（pressed 上 9 / 下 7） |
| `btn_focus.png` | 24×24 | 5 / 5 / 5 / 5 | 0 / 0 / 0 / 0 | 焦点叠加外框 |
| `btn_action_normal/hover/pressed/disabled.png` | 24×24 | 5 / 5 / 5 / 5 | 20 / 9 / 20 / 9 | 主行动（pressed 上 10 / 下 8） |
| `tab_hover.png` / `tab_selected.png` | 24×24 | 5 / 5 / 5 / 5 | 16 / 8 / 16 / 8 | 导航页签 |
| `progress_bg.png` / `progress_fill.png` | 10×8 | 2 / 2 / 2 / 2 | 0 / 0 / 0 / 0 | 进度条 |

导入参数：`compress/mode = 0`（无损）、`mipmaps/generate = false`；节点 `texture_filter = TEXTURE_FILTER_NEAREST`。

### 1.4 字体与字号阶梯（`field_theme.tres` 现状，已确认）

字体：`SystemFont` = Microsoft YaHei UI → Microsoft YaHei → Noto Sans CJK SC → SimHei → Arial（`UIBold` 为 700 字重）。**中文不使用小字号像素中文字体**（无授权字体文件，见历史 D2 决策）。

| 变体 | 字号 | 字重 | 色值 | 用途 |
|---|---|---|---|---|
| `Hero` | 35 | Bold | `#f0e6d2` | 大标题 |
| `Display` | 30 | Bold | `#f0e6d2` | 数字展示 |
| `BrandTitle` | 24 | Bold | `#f0e6d2` | 品牌标题 |
| `Title` | 22 | Bold | `#f0e6d2` | 面板主标题 |
| `Section` | 20 | Bold | `#ffeba0` | 分区标题 |
| `PanelTitle` | 18 | Bold | `#ffeba0` | 弹窗标题 |
| `Nav` | 17 | Regular | `#b8a98c` / 选中 `#ffeba0` | 页签 |
| 默认 / `Button` | 15 | Regular | `#f0e6d2` | 正文 |
| `Accent` / `Caption` | 14 | Regular | `#ffeba0` / `#b8c9d1` | 强调 / 次级 |
| `Eyebrow` / `Muted` | 13 | Bold / Regular | `#ffeba0` / `#94a6b0` | 眉标 / 弱提示 |
| 禁用字 | 15 | Regular | `#7d7159` | 不可点 |

间距阶梯：4 / 8 / 12 / 16 / 24 / 32。**无圆角（0）、无模糊阴影、无半透明渐变叠层**。

### 1.5 控件状态矩阵（以主题为准）

| 控件 | 常态 | 悬停 | 按下 | 焦点 | 禁用 |
|---|---|---|---|---|---|
| 普通 `Button` | `BtnNormal` `#202f3a` 底 | `BtnHover` `#324151` + 琥珀边 | `BtnPressed` `#111b21` 反向浮雕 | `BtnFocus` 灯纸四角外框 | `BtnDisabled`，字 `#7d7159` |
| 主行动 `Action` | `ActionNormal` 琥珀底 + 朱砂左印，字 `#1c150a` | `ActionHover` 灯纸底 | `ActionPressed` 锈底 + 灯纸字 | 同 `BtnFocus` | `ActionDisabled` |
| 导航 `Nav` | `StyleBoxEmpty`（1px 底分隔） | `TabHover` | `TabSelected`（朱砂印 + 琥珀底线） | 字色提亮 `#f0e6d2` | — |
| 物件热区 `ShopHotspot` | 无底板、无字 | `#302820` 标签 + `#f6ce86` 字 + 直角 L 角标（12px 臂长、2px 线宽） | 同 hover | 同 hover | 不绘制 |
| 快捷栏 `QuickBar` | `ENAMEL_BLACK` @85% 底 + `ENAMEL_EDGE` 1px 边 | — | — | `ENAMEL_AMBER` 2px 边 + 顶部 `ENAMEL_COPPER` 2px 条 | — |

**每屏最多一个 `Action` 变体按钮**；禁用按钮必须带 `tooltip_text` 说明原因。

### 1.6 双层分辨率规范（已确认 · 2026-12-31 用户拍板；本轮只定规范，不改代码）

> **结论**：内部（世界）分辨率锁 **640×360**、单格 **32×32**；菜单与 UI 文字走 **1280×720 高清层**；像素字只承担主要内容。取证依据见 [`tile-extract-resolution-research.html`](tile-extract-resolution-research.html)，与 Godot 官方像素风基准、Celeste / 星露谷 / 潜水员戴夫的分层策略一致。

**已确认（不得擅改）**

| 层 | 分辨率 / 单位 | 承载内容 | 字体与过滤 |
|---|---|---|---|
| **像素世界层** | **640×360 内部**，32×32 源图块 **1:1**（单屏 20×11.25 格） | 战场棋盘、地块、角色/敌人、道具图标、场内状态徽记 | `NEAREST`、无 mipmap；像素字仅主要内容 |
| **高清 UI 层** | **1280×720**（根视口 `canvas_items` + `expand`） | 大厅柜台内景、导航、电话/对话、仓库、工单、设置、暂停等菜单与全部 UI 文案 | 沿用 §1.4 字号阶梯（13–35px）与 §1.3 的 15 张 9-slice |
| **像素字范围** | 整数倍最近邻 | 主标题字模 `assets/art/yunling/title/wordmark.png`（312×54，现为备用源）；其余「主要内容」清单见下方待定 | 不进高清层正文与多语言对话 |

**整数缩放契约**：像素层 640×360 按整数倍输出——×2 = 1280×720、×3 = 1920×1080，每个源像素恒对应 2 / 3 个屏幕像素；根视口保留高清 UI 层的 `canvas_items` + `expand`，不在根层对 1px 9-slice 描边做 fractional 拉伸。理论上由 640×360 `SubViewport` 实现，显示容器按 `k = floori(min(size.x/640, size.y/360))` 整数居中。

**与现有规格的关系**：§1.1–§1.5 的色板、9-slice、字号阶梯、状态矩阵全部继续有效且归属高清层；`scenes/ui/pixel_ui.gd:8-11` 的「1 vpx = tile_size / 32，unit 恒为整数」约定与内部 32 px/格天然对齐，无需重写绘制原语。

**待定（需明确拍板后才能实施）**

| # | 决策点 | 选项与约束 |
|---|---|---|
| U1 | 非 16:9 屏幕的像素层边缘 | A **整数居中 + 高清层承托**（推荐，严格像素完美，超宽屏两侧由搪瓷底板/HUD 延展）；B 像素层也 `expand` 铺满（放弃严格整数）。与当前「无黑边铺满」不可兼得 |
| U2 | 像素字覆盖范围 | A 仅主标题 + 局内核心数值/状态（改动小、中文可读性好）；B 另含大厅招牌与物件标签（需新增中文字模资产） |
| U3 | `zoom` 设置项语义 | A 由「格宽 1×/2×/3×」改定义为「像素层输出倍率」（更干净）；B 保留原语义，内部改由容器倍率控制 |

**边界**：本轮仅固化以上规范，**不改任何代码、资源、主题或测试**；战场棋盘迁入 `SubViewport` 属后续实施轮次，按 U1–U3 拍板后再排期与回归。

---

## 2. 混用盘点：4 套并存谱系

| # | 套系 | 视觉特征 | 当前状态 | 残留位置 |
|---|---|---|---|---|
| **基准** | **云岭当铺搪瓷（大厅）** | 蓝灰铁壳 `#080f17–#889ca9` + 琥珀 `#f0bb70` / 灯纸 `#ffe0a3` / 朱砂 `#a34834`，9-slice 无圆角 | **已绑定主题、大厅与仪表在用** | `enamel/`、`field_theme.tres`、`pawnshop_view.gd`、`raid_hud.gd`、`pixel_ui.gd:13-67` |
| **A** | v2 复古铆钉宝石风（旧大厅） | 暖黑 `#12110e` + 金 `#e3b256 / #ffeba0 / #825c2a`，铆钉金框 | **皮肤已退役，色值与文档活体残留** | `assets/art/ui/*.png`（15 张死图）、`tools/gen_ui_skin.py`、`operations_panel.gd`、`quick_bar.gd:142-153`、5 处暖黑遮罩、`README.md:134`、`docs/NAMING.md:173` |
| **B** | 青绿终端 / 电话风 | 青黑 `#061113` + 薄荷绿 `#70dbb3` + 荧光青 + 紫，8px 圆角 `StyleBoxFlat` | **电话与对话在用（大厅核心交互）** | `phone_layer.gd`（29 处）、`phone_portrait.gd`（28 处）、`dialogue_layer.gd/.tscn`、`container_slot.tscn`、`start.tscn`（49 处 override）、`battle.tscn:197` |
| **C** | 高饱和霓虹战斗特效 | `#8cebff / #6bd6ff / #ffdb59 / #ffcc4c / #66ff8c / #ff5959` + 抗锯齿 `draw_arc` / 半透明叠色 | **战斗棋盘在用** | `battle_board_view.gd`（74 处）、`battle.gd`（16 处） |

> 另外 `assets/art/lobby/`（8.1 MB，旧 safehouse 指挥终端与渡鸦立绘）、`assets/icons/`（215 KB，旧物品图标）、`assets/art/sector32/station.png` 均为历史资源；`ItemIcons.texture()` 已优先读云岭 inventory，仅缺图回退 `assets/icons/`。

---

## 3. 冲突清单（按严重度，逐文件定位）

### P0 · 同屏直接割裂，必须先修

| # | 位置 | 现状（实际值） | 应统一到 | 为什么刺眼 |
|---|---|---|---|---|
| P0-1 | `scenes/ui/phone_layer.gd:24-35,112-144,291-303,940-941` | BG `#061113`、CYAN `#70dbb3`、TONE 紫 `#cc99ff`、圆角 `8.0` 的 `StyleBoxFlat` | 云岭搪瓷 9-slice + 琥珀/雨光/朱砂，圆角 0 | 电话是大厅按 `C` 直接滑出的核心面板，与搪瓷柜台同屏，青绿圆角与蓝灰直角冲突最强 |
| P0-2 | `scenes/ui/phone_portrait.gd:6,33-138` | `accent = #5cdbeb` 荧光青，28 处青黑/紫Ray色值 | `#b8dbe1` 雨光 / `#f0bb70` 琥珀 / `#111b21` 铁壳 | 与 `interior.png` 的暖灯电话物件不是同一光源 |
| P0-3 | 遮罩色分裂：`main.tscn:65,793`、`main.gd:167`、`decision_panel.tscn:18`、`pause_panel.tscn:24`、`settings_panel.tscn:24`、`inventory_panel.tscn:28` = 暖黑 `Color(0.039,0.035,0.027)`；`dialogue_layer.tscn:25,38` = 冷黑 `Color(0.043,0.051,0.063)`；`main.tscn:42` / `main.tscn:793` = 蓝黑 `Color(0.025,0.04,0.045)` | 3 套遮罩色并存 | 单一 `DIM := Color8(8, 15, 23)`，按层级只变 alpha（弹窗 0.86 / 子页 0.86 / 首页 Shade 0.10 / 对话黑边不透明） | 从大厅打开任意弹窗或对话，整屏底色色温会跳变 |
| P0-4 | `scenes/ui/quick_bar.gd:116-129` vs `142-153` | 同文件上半用云岭色 `#ffcf75 / #0b121a / #415567`，下半用旧 v2 `PixelUI.PANEL_TOP / GOLD_SH / GOLD_HI` 与暖黑 `0.039,0.035,0.027` | 全文件只用云岭令牌 | 同一个快捷栏两套配色，切换武器/拖拽时视觉闪变 |
| P0-5 | `scenes/start.tscn:72-172` | 49 处 override：青白 `Color(0.86,0.9,0.86)`、青灰 `Color(0.72,0.78,0.78)`、全透明 `menu_idle`（normal/hover/pressed/focus 同一张） | 文字用主题 `#f0e6d2` / `#ffeba0`；菜单按钮给 `BtnNormal/BtnHover/BtnPressed` 或明确「标题特例」白纸黑字规范 | 标题页是大厅入口，第一屏就与大厅用不同色温且按钮无按下反馈 |

### P1 · 可辨识但明显不同家族

| # | 位置 | 现状 | 应统一到 |
|---|---|---|---|
| P1-1 | `scenes/ui/container_slot.tscn:4-11` | `StyleBoxFlat` 圆角 `5` + 青灰 `Color(0.105,0.18,0.215)` | 无圆角 `StyleBoxTexture` 或纯 `PanelWindow` 9-slice，`#202f3a` |
| P1-2 | `scenes/ui/dialogue_layer.tscn:72,80,88` + `dialogue_layer.gd:18-26,254-270` | 旧金 `Color(0.98,0.85,0.55)`、冷白 `Color(0.95,0.94,0.9)`、自绘 `StyleBoxFlat` 圆角/描边选项 | 灯纸 `#ffe0a3` / 纸白 `#f0e6d2`；选项走主题 9-slice；`TONE_NEW` 走琥珀 `#f0bb70` |
| P1-3 | `scenes/ui/operations_panel.gd:112-126,273-277` | `PixelUI.GOLD` + `Color(1,0.922,0.627,0.07)` 暖金半透明叠层 + `Color(0.51,0.36,0.16,0.22)` 暖棕网格 | 琥珀 `#f0bb70` + 蓝灰 `#465366`，网格线用 `#324151` |
| P1-4 | `scenes/ui/pawnshop_view.gd:46,48,56,67,145,153,367-369` | 大厅自绘内部也有微漂移：`#f1dfbc / #f4cf8e / #f2cd8d / #c7c3b4` vs 主题 `#f0e6d2 / #ffeba0 / #b8c9d1`；顶部压暗 `Color(0.02,0.04,0.05,0.36)` | 收敛成 3 档：标题 `#f0e6d2`、强调 `#ffe0a3`、次级 `#b8c9d1`；压暗走统一 `DIM` |
| P1-5 | `scenes/ui/shop_hotspot.gd:32-50` | 暖棕标签 `#302820` + 金 `#f6ce86` + `draw_circle` 待办光点 | 保留直角 L 角标语法（这是大厅原创语言），仅把色值对齐灯纸/铁壳；光点改 `draw_rect` 3×3 像素点，去掉 `draw_circle` |
| P1-6 | `scenes/battle.tscn:197` | 字色 `Color(0.73,0.83,0.89)` 青灰 | 改用 `Caption` / `Muted` 变体 |

### P2 · 战斗表现层残留，分批处理

| # | 位置 | 现状 | 处理 |
|---|---|---|---|
| P2-1 | `scenes/ui/battle_board_view.gd`（74 处） | 荧光色 `#8cebff / #6bd6ff / #ffdb59 / #ffcc4c / #66ff8c / #ff5959`、抗锯齿 `draw_arc`、半透明填充 `Color(col, 0.13)` | 主色改取 `PixelUI` 云岭宝石三阶；`draw_arc` 光环保留动效但降饱和；字符串飘字与横幅保持雅黑 + 1px 硬阴影 |
| P2-2 | `scenes/battle.gd`（16 处） | 飘字 `#66ff8c / #73ff99 / #ff945c / #ff5959`、`dbe6fa` | 改取 `PixelUI.hp_palette()` / `INTENT_*` / `TEXT` |
| P2-3 | `assets/art/ui/*.png`（15 张）+ `tools/gen_ui_skin.py` | 运行时 0 引用 | **冻结或删除**；`enamel/README.md` 已警告不得再用旧脚本覆盖 |
| P2-4 | `README.md:134-135`、`docs/NAMING.md:173-174`、`docs/design/ui/lobby_ui_review.md` | 仍写 `assets/art/ui/*.png` + v2 铆钉宝石风 | 改指 `assets/art/yunling/enamel/` + `tools/art/enamel.lua`；历史评审标注「已由搪瓷套取代」 |
| P2-5 | `scenes/main.tscn:11` `artbg` | 未使用的 `sector32/station.png` ext_resource | 删除该行 |
| P2-6 | `scenes/ui/hub_stage.gd:43-45` | 仅用于识别旧版大厅绑定的路径兼容判断 | 确认旧存档/旧场景不再出现后可删 |

---

## 4. 统一方案（五批，风险从低到高）

| 批次 | 内容 | 可验收物 | 风险 |
|---|---|---|---|
| **S0 · 清路** | 改 `README.md`、`docs/NAMING.md` 指向；在两份历史评审加「已被搪瓷套取代」抬头；冻结 `tools/gen_ui_skin.py` 与 `assets/art/ui/`；删 `main.tscn:11` 死引用 | `grep 'assets/art/ui'` 只在历史文档命中；`bash scripts/verify.sh` 通过 | 无 |
| **S1 · 令牌收口** | 在 `PixelUI` 补齐 `enamel.lua` 16 色（具名 `INK/DEEP/IRON/STEEL/EDGE/TIN/AMBER/PAPER/COPPER/RUST/SEAL/DAWN/GLINT/RAIN/ASH/BLACK`）+ `DIM`；把 `operations_panel.gd`、`quick_bar.gd`、`pawnshop_view.gd`、`shop_hotspot.gd` 的裸色值换成常量 | 上述 4 个文件 `grep Color(` 为 0 命中 | 低 |
| **S2 · 场景与遮罩** | 94 处 override 中 8 处字色归主题变体，间距 override 保留（属布局非配色）；5 处暖黑 + 2 处冷黑遮罩统一为 `DIM`；`container_slot.tscn` 圆角去 5；`start.tscn` 49 处按 D2 决策处理 | 全项目遮罩只有 1 个色值、不同 alpha | 中 |
| **S3 · 电话与对话** | `phone_layer.gd` / `phone_portrait.gd` 改走 9-slice + 云岭色板，保留 1993 转盘电话的「纸带 + 印泥 + 黄铜」造型但去掉青绿荧光与圆角；`dialogue_layer` 上下黑边与选项归主题 | 大厅按 `C` 滑出电话面板时无青绿色、无圆角 | 中（代码集中，需回归 `tests/test_phone.gd`） |
| **S4 · 战斗浮层** | `battle_board_view.gd` / `battle.gd` 的 90 处色值收敛到 `PixelUI` 云岭三阶；动效去高饱和 | `battle_hud_review.md §8.3` 三档 zoom 截图复核 | 中 |

> **不改项**：`field_theme.tres` 的 15 张 9-slice 与 margin、`enamel.lua` 色板、`pixel_ui.gd:13-67` 已确认令牌、`raid_hud.gd` / `shift.png`、`field.tres` 图标绑定、任何 Model / System / Command / 数值。

---

## 5. 待拍板决策

| # | 决策点 | 选项 | 建议 |
|---|---|---|---|
| **D1** | 基准确认 | **A 云岭当铺大厅（搪瓷 + 铜金），即当前 `field_theme.tres`**；B 12-29 的 v2 铆钉宝石风旧大厅 | **A**；若选 B 需先把 `enamel/` 换回 `assets/art/ui/`，方向相反 |
| **D2** | 标题页 `start.tscn` 49 处 override | **A 归入大厅主题**（按钮用搪瓷 9-slice，字用 `#f0e6d2/#ffe0a3`）；B 保留「透明菜单浮在远景上」特例，只把青白字换成暖米白、补按下反馈 | **B**（远景构图需要透明按钮，但色温必须统一，且 pressed ≠ hover） |
| **D3** | 本轮范围 | **A S0–S3（大厅 + 全部弹窗 + 电话/对话 + 文档清理，不碰战斗浮层）**；B S0–S4 全量；C 只做 S0–S2 | **A**（先把玩家在主界面看到的部分一次性收干净，战斗霓虹留下一轮专项） |
| **D4** | 旧资源处置 | **A 冻结保留**（不删，仅从文档摘除指向，留回滚余地）；B 直接删除 `assets/art/ui/` 与 `tools/gen_ui_skin.py` | **A**（8.1 MB 旧大厅素材一并保留，成本低于误删回滚） |

---

## 6. 验收清单（DoD）

- [ ] `bash scripts/verify.sh` → `GATE: PASSED`（44 套件，0 ERROR / 0 泄漏）
- [ ] 大厅 → 电话（`C`）→ 对话（`V`）→ 仓库 → 暂停 → 设置 → 标题，全程无薄荷绿 `#70dbb3`、旧金 `#e3b256`、荧光青 `#8cebff`
- [ ] 全项目 `Color` 遮罩只有 1 个色值，仅 alpha 随层级变化
- [ ] 所有 `Button` hover 与 pressed 肉眼可区分，pressed 为反向浮雕下沉，无圆角风格混入
- [ ] `enamel/` 与 `field_theme.tres` 的 15 张 9-slice 在 1280×720 / 960×540 / 1680×720 三档无模糊边（`NEAREST` 生效；尺寸档位见 `tools/capture_pawnshop.gd`）
- [ ] `grep -rn 'assets/art/ui/' --include='*.gd' --include='*.tscn' --include='*.tres' --include='*.md' .` 仅命中历史评审与本文
- [ ] 截图复拍覆盖：`tools/capture_pawnshop.gd` 输出到 `builds/pawnshop/`，与 `interior.png` 铜金/蓝灰主色调一致

---

## 7. 来源与版本

- 色板：`tools/art/enamel.lua:8-10`（`porcelain.aseprite` 4 层 15 切片，2026-12-29）
- 主题：`assets/art/field_theme.tres`（283 行，当前绑定 `yunling/enamel/`）
- 令牌：`scenes/ui/pixel_ui.gd:13-67`（「云岭夜班」段）
- 规格依据：`assets/art/yunling/enamel/README.md`、`assets/art/yunling/pawnshop/README.md`、`assets/art/yunling/hud/README.md`、`docs/design/pawnshop_lobby.md`
- 本文统计方法：对 `scenes/**/*.gd` 的 `Color8()` / `Color()` 调用与 `scenes/**/*.tscn` 的 `theme_override_*` 逐行计数，基线提交 `1a700af`

---

## 8. 落地记录（2026-12-31，S0–S3）

### 8.1 已改文件（23 个）

| 批次 | 文件 | 改动 |
|---|---|---|
| S0 | `README.md`、`docs/NAMING.md` | 主题与皮肤路径改指 `assets/art/yunling/enamel/` + `tools/art/enamel.lua` |
| S0 | `docs/design/ui/lobby_ui_review.md`、`battle_hud_review.md` | 顶部加「历史评审 · 已被取代」标注 |
| S0 | `scenes/main.tscn` | 删除未使用的 `artbg`（`sector32/station.png`）死引用 |
| S1 | `scenes/ui/pixel_ui.gd` | 补齐 `ENAMEL_*` 16 色具名常量 + `DIM` + `with_alpha()`；既有常量值未改 |
| S1 | `scenes/ui/quick_bar.gd` | 上下半段统一走云岭令牌，消除同文件两套配色 |
| S1 | `scenes/ui/operations_panel.gd`、`pawnshop_view.gd`、`shop_hotspot.gd` | 裸色值换 `PixelUI.*`；`shop_hotspot` 待办光点由 `draw_circle` 改 3×3 像素方块 |
| S2 | 12 处场景/脚本遮罩 | 全部统一为 `DIM` 色值 `Color(0.031, 0.059, 0.090)`，仅 alpha 按层级变化 |
| S2 | `scenes/start.tscn` | D2=B：保留透明菜单与远景构图，49 处青白 override 全改暖米白/灯纸；新增 `menu_pressed` 让 pressed ≠ hover |
| S2 | `scenes/ui/dialogue_layer.tscn`、`battle.tscn` | 旧金/冷白/青灰字色归灯纸/纸白/`Caption` 变体 |
| S2 | `scenes/ui/container_slot.tscn` | 去圆角 5，改无圆角搪瓷暗面 `#202f3a` + 1px 折边 `#465366` |
| S3 | `scenes/ui/phone_layer.gd` | 常量、TONE_COLORS、样式与关闭按钮全换云岭搪瓷色；保留 1993 话务台切角与左滑构图 |
| S3 | `scenes/ui/phone_portrait.gd` | `accent` 由荧光青改雨光 `#b8dbe1`，边框/扫描底改黑铁蓝灰；人物像素立绘配色保留 |
| S3 | `scenes/ui/dialogue_layer.gd` | `TONE_*`、`BAR_COLOR`、选项样式换云岭令牌 |

### 8.2 实测复核

| 项 | 审计前 | 落地后 |
|---|---|---|
| P0/P1 列出的旧色串 grep | 多处命中 | **0 命中** |
| 遮罩色值种类 | 3 套 | **1 套**（12 处统一，仅 alpha 不同） |
| `quick_bar.gd` / `shop_hotspot.gd` 裸色 | 多处 | **0 处** |
| 场景主题 override | 94 处 | 布局间距保留，8 处字色 override 已归主题/令牌 |
| 全量门禁 | — | `bash scripts/verify.sh` → `GATE: PASSED (44 suites, clean startup)` |

### 8.3 未做项与边界

- **S4 战斗浮层（D3=A 明确不进本轮）**：`battle_board_view.gd` 74 处、`battle.gd` 16 处高饱和荧光色与抗锯齿弧线保留，下一轮专项处理。
- **人物像素插画色未动**：`pawnshop_view.gd` 的临时来客半身像（18 处）、`phone_portrait.gd` 的人物轮廓与服饰色属插画范畴，不在 UI 皮肤统一范围。
- **旧资源按 D4=A 冻结保留**：`assets/art/ui/`（15 张）、`tools/gen_ui_skin.py`、`assets/art/lobby/`（8.1 MB）均未删除；仅从现行文档摘除指向。
- **截图验证**：`tools/capture_pawnshop.gd` 需在图形环境复拍，本轮仅完成门禁与静态色值核对。

### 8.4 追加：驻地工坊方案 A 收口（2026-12-31，用户拍板 A）

按用户提供的驻地工坊实机截图，单独收口 `scenes/ui/operations_panel.gd` 一处：

| 项 | 改动 |
|---|---|
| 示意图 | `FacilitySchematic._draw()` 由亮青 `#bef5f4` 1.5/2px 蓝图线框 + 16px 实线网格，改为 `ENAMEL_TIN #889ca9` 1px 整数浮雕框（`_frame()`：暗面外沿 + 锡光内沿 + 左上灯纸高光）+ 16px 间距 1×1 点阵 + 左上角 8×8 朱砂方印 |
| 供能台电量格 | `OperationsCatalog.rank_color()` 荧光绿 → `PixelUI.bevel_fill()` 雨光 `#b8dbe1` 宝石切面（雨光=信息/进度） |
| 等级色呈现 | 新增 `WORKSHOP_RANK_INK` 呈现层四阶 `#889ca9 → #b8dbe1 → #f0bb70 → #ffe0a3`；等级文字仍「绿阶/蓝阶/紫阶/金阶」 |
| 升级按钮 | 去掉 `_button(..., available)` 的 `primary` 传参，4 张卡全用普通搪瓷按钮，可升级项字色 `ENAMEL_AMBER` |
| 排版 | 眉标去 `def.code` 的英文代号，改中文名 + 右上角两位铜印序号；26→22px 标题、20→14px 等级、16→15px 效果、14→13px 次级 |

**未改数据层的两处硬约束**：
1. `OperationsCatalog.rank_color()` / `rank_name()` 被 `tests/test_operations.gd:44-49` 锁死，品质色契约不动。
2. `OperationsCatalog.FACILITIES[*].code` 是 `tools/notion_sync/notion_tuning.py` 的可编辑同步列，改本地会造成与 Notion 数值表漂移，故只在呈现层停用其显示。

验证：`bash scripts/verify.sh` → `GATE: PASSED (44 suites, clean startup)`；图形模式复拍 `builds/pawnshop/07_upgrades.png`。

### 8.5 追加：仓库页与委托板页收口（2026-12-31，用户选「两页整体收口」）

沿用方案 A 的同一套搪瓷规则，不动顶部导航标签（`tab_selected.png` 的锈底属于已确认基准皮肤）。

| 页 | 文件 | 改动 |
|---|---|---|
| 仓库 | `scenes/ui/item_draw.gd` | 新增 `TIER_INK` / `tier_ink()`，把 `LootCatalog.TIER_COLORS` 高饱和品质色映射到搪瓷七阶（白 `#465366` → 绿 `#889ca9` → 蓝 `#b8dbe1` → 紫 `#e0b7a7` → 金 `#f0bb70` → 红 `#a34834` → 尸 `#c37a34`）；物品描边 1.5/3px → 整数 1/2px；鉴定遮罩与转圈裸色换令牌 |
| 仓库 | `scenes/ui/grid_view.gd` | 格底 `PANEL_TOP`→`ENAMEL_DEEP`、格线 `GOLD_SH`→`ENAMEL_EDGE` 1px；拖放预览绿/红→雨光/朱砂 2px |
| 仓库 | `scenes/ui/container_slot.gd` | 容器名品质色改 `ItemDraw.tier_ink()` |
| 委托板 | `scenes/ui/operations_panel.gd` | 新增 `_enamel_box()` / `_style_category_button()`：分类按钮去琥珀 Action 大块，改普通搪瓷按钮 + 选中左 3px 琥珀压印；任务卡换同一套浮雕框；字阶收进 13/15/22，字色归 `ENAMEL_AMBER` / `ENAMEL_PAPER`；详情「取消追踪」保留为唯一 Action |

**未改的数据契约**：`LootCatalog.TIER_COLORS` 由 `OperationsCatalog.rank_color` 与 `tests/test_operations.gd:47-48` 间接锁定，且 `search_ring.gd` / `quest_board.gd` / `level_workshop.gd` 共用，故只在 `ItemDraw` 呈现层映射。

验证：`bash scripts/verify.sh` → `GATE: PASSED (44 suites, clean startup)`；复拍 `builds/pawnshop/05_warehouse.png`、`06_tasks.png` 核对通过。

### 8.6 追加：柜台来客框选与铭牌修正（2026-12-31）

用户反馈「来客名字和需求被挡住、框选范围下沿超过窗口」，只改 `scenes/ui/pawnshop_view.gd`：

| 项 | 改前 | 改后 | 依据 |
|---|---|---|---|
| `customer` 热区 | `Rect2(510, 176, 260, 282)`，底边 y=458 | `Rect2(516, 184, 248, 200)`，底边 y=384 | 营业窗口下沿 y≈389（`interior.png` y=54%）；人物本体 x 540–740 / y 202–394，新框稳包人物且不越窗台、不压交易格 |
| 交易格 | `tray.position = (457, 398)` | `(457, 392)` | 贴窗台上沿，给下方铭牌让出 8px |
| 名字 / 需求 | 仅 `_deal_label` 裸字在 `Rect2(459, 464, 366, 24)`，紧贴图下沿；人名只在对话黑条 | 新增 `_name_label` `Rect2(466, 464, 142, 24)` 与 `_deal_label` `Rect2(612, 464, 204, 24)` 并排，14px；`_draw()` 加 `Rect2(457, 460, 366, 30)` 搪瓷铭牌底板（`ENAMEL_DEEP @ 0.88` + 1px `ENAMEL_EDGE` + 左上灯纸高光） | 名字与需求同屏可见，不再被交易格压住或混入木纹；铭牌语法与大厅窗框一致 |

验证：`bash scripts/verify.sh` → `GATE: PASSED (44 suites, clean startup)`；复拍 `builds/pawnshop/02_counter.png`、`03_customer.png` 核对通过。

