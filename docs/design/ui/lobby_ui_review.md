# 大厅 / 菜单 UI 评审与统一方案（v2 复古铆钉宝石风）

> **状态**：**历史评审 · 已被取代**（S1–S4 于 2026-12-29 落地；2026-12-31 起由云岭 1993 搪瓷面板 `assets/art/yunling/enamel/` 取代）。现行视觉基准见 [`ui_consistency_audit.md`](ui_consistency_audit.md)；本文的 `assets/art/ui/*.png` 与 v2 金切面色板不再作为落地依据。实际落点与偏差见文末 §10；实机截图见 `_shots/`（`tools/capture_ui.gd` 可重拍）。
> **承接**：[`battle_hud_review.md`](battle_hud_review.md)（战斗棋盘已按 v2 落地：`scenes/ui/pixel_ui.gd` + `battle_board_view.gd`）。
> **评审对象**：大厅首页与其余菜单界面——`scenes/main.tscn`（第六区 / 指挥终端）、`scenes/start.tscn`（标题）、`scenes/ui/decision_panel` / `pause_panel` / `settings_panel` / `level_workshop`、`scenes/battle.tscn` 的 HUD，以及它们共用的 `assets/art/field_theme.tres`。
> **配图**（同目录，`python docs/design/ui/generate_lobby_mockup.py` 可重新生成）：
> - `lobby_mockup_v2.png` — 大厅首页 1280×720 的 v2 风格复刻（同 `safehouse.png` 背景，用于对照现截图）
> - `lobby_controls_spec.png` — 控件状态规格：普通按钮 5 态 / 主行动按钮 4 态 / 标签页 3 态 / 窗框 / 下拉 / 进度条 / 像素数字与指向标

---

## 0. 结论摘要

战斗棋盘改造完成后，**大厅与菜单仍停在另一套视觉语言里**，于是同一个游戏出现了两套界面系统：

| | 战斗棋盘 v2（已落地） | 大厅 / 菜单（现状） |
|---|---|---|
| 底色 | 暖黑 `#12110e` / 深棕 `#0c0c09` | 青黑 `#091111` / `#142424` |
| 强调色 | 金 `#e3b256`（+金属明暗阶） | 薄荷绿 `#52c79e` |
| 边框语法 | 1px 黑描边 → 双线浮雕 → 内凹黑线 → 四角铆钉 | 1px 单色细线 + 柔和投影 |
| 按钮 | 宝石切面 + 按下反向浮雕 | 平涂换底色，`pressed == hover` |
| 数字 | 3×5 像素数字 | 微软雅黑矢量字 |
| 图标 / 方向 | 像素位图（箭头族） | Unicode 字符：`◈` `●` `→` `↓` |

**方案一句话**：把 `assets/art/field_theme.tres` 从"青绿终端风"整体重写为 v2「复古铆钉宝石风」，使其与 `pixel_ui.gd` 共用同一套令牌（`#0a0907` 描边 / `#12110e` 牌面 / 金四阶 `#ffffee→#ffeba0→#e3b256→#825c2a` / 米白 `#f0e6d2`），用 **9-slice 像素窗框 PNG + `StyleBoxTexture`** 实现 Godot 单色 `StyleBoxFlat` 做不到的上亮下暗双线浮雕与四角铆钉；同时把交互逻辑收成一张统一的状态机（默认 / 悬停 / 按下 / 选中 / 焦点 / 禁用 + 主行动变体）和四层导航规则（弹窗 → 子页 → 大厅 → 暂停），清理 **136 处**写死在 `.tscn` 里的旧色 override 与 60 处脚本硬编码颜色——**它们才是"主题改了却看不出变化"的根因**。

**风险**：中低。全部是表现层：1 个主题资源 + 16 张左右小 PNG（9-slice，脚本生成）+ 场景/脚本里的颜色与样式覆盖清理 + 若干输入焦点逻辑；不碰 Model / System / Command / 数值规则。`verify.sh` 的 21 个测试套件不锁主题（已 grep 确认）。

---

## 1. 评审依据与范围

- **依据**：你提供的实机截图（第六区 / 指挥终端首页）；`assets/art/field_theme.tres`（全局主题全文 89 行）；`scenes/main.tscn`（916 行，含 60 处 `theme_override_*`）；`scenes/main.gd`；`scenes/ui/operations_panel.gd`；`scenes/start.tscn`、`scenes/battle.tscn`（53 处 override）、`scenes/ui/*.tscn`；`scenes/ui/pixel_ui.gd`（v2 令牌来源）。
- **本次范围**：标题画面 / 大厅四页（开始游戏·仓库·部门·特勤处）/ 暂停·设置·决策弹窗 / 战斗 HUD 的**主题统一与交互一致性**。
- **不在范围**：任何玩法数值与规则；`visual/` 3D 后处理风格包；`docs/design/ui/battle_hud_review.md` 已列的战斗棋盘内浮层（已经实施）。

---

## 2. 现状拆解

### 2.1 风格：一套青绿终端主题，被 140+ 处 override 撕开

| 层 | 现状 | 位置 |
|---|---|---|
| 字体 | `SystemFont` 微软雅黑 UI，默认 15px | `field_theme.tres:3-4` |
| 面板底 | `bg #091011 @ 94%` + 1px 边 `#33544a` + 软投影 `size 6 / offset (0,5)` | `field_theme.tres` `Panel` |
| 普通按钮 | `normal #142424` / `hover #24473d` / `pressed = hover`（同色，无按压反馈） | `Normal` / `Hover` |
| 主行动按钮 `Action` | 纯色填 `#52c79e`；hover `#7ae8bf`；pressed 同 hover；无边框、无高光 | `Action` / `Hot` |
| 导航标签 `Nav` | 选中 = 底 `#1f3d33` + **3px 绿底线** | `NavSelected` |
| 焦点框 `Focus` | 1px `#94e6b8` 绿线 | `Focus` |
| 进度条 | 绿 `#52c79e` / 底 `#1a2e29` | `Progress` |
| 标题/说明 | `Section` 金 `#f5b863` / `Caption` 米 `#c9bd9e` | `Section` / `Caption` |
| **override** | `main.tscn` **60 处**、`battle.tscn` **53 处**、弹窗/标题 23 处写死字号与颜色（如 `Color(0.83,0.89,0.86)`、`Color(0.45,0.77,0.65)`、`Color(0.97,0.72,0.37)`） | 各 `.tscn` |
| **脚本硬编码色** | `operations_panel.gd` **27 处**、`battle.gd` 13 处、`field_chart.gd` 6 处、`quick_bar.gd` 4 处、`level_workshop.gd` 4 处、`main.gd` 3 处、`grid_view.gd` 3 处 | 各 `.gd` |
| 死代码 | `scenes/ui/theme_factory.gd`（`make_default/make_full`）已无任何场景/脚本引用 | grep 确认 |

> 这解释了为什么"只改主题颜色"不会统一：**大部分文字颜色和字号根本没走主题**，它们写死在场景与脚本里，改主题后仍是旧色。

### 2.2 交互逻辑：各页面"各说各话"

| 行为 | 现状 | 证据 |
|---|---|---|
| 按下反馈 | `pressed` 样式 = `hover` 样式 → 按下与悬停没有视觉差别 | `field_theme.tres` `Button/styles/pressed = Hover`、`Action/styles/pressed = Hot` |
| 按钮被点击后 | 任务卡每次点击都 `_rebuild()` 重造整棵树 → 焦点丢失、滚动位置重置 | `operations_panel.gd:18-30, 158-160` |
| 任务卡选中/悬停 | 自写 `StyleBoxFlat`，hover 与 pressed 同一样式，选中仅换 1px 边色 | `operations_panel.gd:93-102` |
| 打开弹窗时的焦点 | 仅 `DecisionPanel` 会 `grab_focus()`；`PausePanel` / `SettingsPanel` 不设焦点 | `decision_panel.gd:16-20`；`pause_panel.gd:27-31`；`settings_panel.gd:21-47` |
| 关闭弹窗后的焦点 | 不还给触发它的按钮 | 三处 `UIManager.pop_panel()` 调用方 |
| 标签页键盘切换 | 不支持（只有鼠标 `pressed`）；`SettingsPanel` 的 `active` 变量声明后从未使用 | `main.gd:38-40`；`settings_panel.gd:12` |
| 页面切换 | `visible = i == index` 硬切，无过渡；焦点不移动 | `main.gd:73-89` |
| 底部提示 `%LogLabel` | 同一 Label 既是"页面静态提示"又是"操作结果"（"已入库 3 件" 等），无颜色/时效区分 | `main.gd:89, 181, 192, 201, 208, 215` |
| 提醒圆点 | `%TasksTab.text = "部门" + "  ●"` —— 拼接 Unicode 字符当红点 | `main.gd:100` |
| 信用 | `"◈  %s"` —— Unicode 菱形字符 | `main.gd:93` |
| 地图信息 | `"44×28  ·  6 区域  ·  136 回合"` —— Unicode 乘号/中点；错误分支后未重置 `MapInfo.modulate` | `main.gd:242-244` |
| 禁用按钮 | `disabled = true`，没有"为什么不能点"的提示 | `main.gd:227-228`、`operations_panel.gd:191-197` |

---

## 3. 问题清单（按严重度）

| # | 问题 | 证据 | 为什么违和 | 级别 |
|---|---|---|---|---|
| 1 | **两套色相体系**：青绿终端 vs 暖金复古 | 见 §0 表、§2.1 | 从战斗回大厅像换了一个游戏；青＋金同屏还会互相抢注意力 | **P0** |
| 2 | **主题被 override 架空**：改主题不生效 | 60+53+23 处场景 override，60+ 处脚本硬编码色 | 不是"统一一个文件"能解决的，必须逐处清理 | **P0** |
| 3 | **面板/按钮没有"厚度"**：单色 1px 线 + 平涂 | `field_theme.tres` 全部 `StyleBoxFlat` | 全屏扁平矢量块与战斗里被 v2 改造过的宝石切面/铆钉完全不是一个语言 | **P0** |
| 4 | **按下 = 悬停**：没有按压反馈 | `Button/styles/pressed = Hover` | 点击像"没有按下去"，手感直接丢失（这是"交互逻辑"里最体感的一条） | **P0** |
| 5 | **Unicode 字符当图标**：`◈ ● → × ·` | `main.gd:93,100,242`、`operations_panel.gd` 多处 `→` | 字体回退不可控、跨平台字形不一致，也打破了"像素图标"语法 | P1 |
| 6 | **键盘焦点链断裂**：弹窗不设焦点、切页不动焦点、卡片重建丢焦点、无键盘切 tab | §2.2 | 键盘/手柄用户进不去流程；鼠标用户也受"重建丢焦点"影响 | P1 |
| 7 | **提示与结果混用**：LogLabel 既提示又报错 | `main.gd:89 / 192 / 208` | 玩家分不清"现在该干嘛"和"刚才做了什么" | P1 |
| 8 | **标题/战斗 HUD 另起炉灶**：`battle.tscn` 自带 `HudPanel/HealthBarFill/...` 的绿色 `StyleBoxFlat` | `battle.tscn:26-50` | 战斗内 HUD 还是青绿扁平，与刚改完的棋盘像素牌不一致 | P1 |
| 9 | **废弃代码**：`theme_factory.gd` 无人引用 | grep 确认 | 两套"主题工厂"并存，未来必然有人改错文件 | P2 |
| 10 | **字体系统字**：雅黑矢量字压在所有控件上 | `field_theme.tres:3` | 见决策 D2（中文字体是小字号像素风的硬约束） | 待定 |

---

## 4. 统一令牌（v2 大厅映射）

**原则**：不新造色板。大厅只做"引用"——所有颜色来自 `pixel_ui.gd` / 战斗 v2 已有令牌（见 `battle_hud_review.md §4.1`），个别 UI 专用色（文字三阶）补在下面。

### 4.1 色板（旧 → 新）

| 语义 | 旧（`field_theme.tres` / 场景 override） | 新（v2） | 说明 |
|---|---|---|---|
| 外描边 | — | `#0a0907` `OUTLINE` | 一切矩形 1px 硬描边 |
| 牌面底 | `#091111` @94% | `#12110e` `PANEL_BG` | 不透明（不再半透明叠色发灰） |
| 深底 / 空槽 | `#1a2e29` / `#121717` | `#0c0c09` `DARKER` / `#1e1e18` `SOCKET` | 血槽、进度槽 |
| 金：最亮 / 高光 / 主 / 暗 / 深暗 | `#52c79e` 绿（Action） | `#ffffee` / `#ffeba0` / `#e3b256` / `#825c2a` / `#4a3418` | 窗框浮雕、主行动按钮、选中态、焦点框 |
| 主文字 | `Color(0.86,0.91,0.87)` 青白 | `#f0e6d2` | 米白（暖） |
| 次级文字 | `#c9bd9e`（Caption） | `#b8a98c` | 说明、副标题 |
| 弱文字 | `#6e8578` 青灰 | `#7d7159` | 底部日志、禁用字 |
| 强调标签 | `#f5b863`（Section） | `#ffeba0` | 面板标题 / 眉标 |
| 按钮底 normal / hover / pressed | `#142424` / `#24473d` / 同 hover | `#1a1813` / `#28241c` / `#0e0d0a` | 按下比 normal 更暗（挖下去） |
| 主行动 `Action` | `#52c79e` 绿 → hover `#7ae8bf` | `#e3b256` 金切面 → hover `#f7d07a` | 语义：金=玩家/当前操作（与棋盘一致） |
| 选中（Tab / 列表卡） | 底 `#1f3d33` + 3px 绿底线 | 底 `#201c16` + 3px `#e3b256` 金底条 + 四角 `#ffffee` | |
| 焦点框 | 1px `#94e6b8` 绿 | 1px `#e3b256` 金外框 + 四角 `#ffffee` | 与 hover 可区分 |
| 进度条 | 绿 `#52c79e` / 底 `#1a2e29` | 青切面 `#bef5f4/#65c9d4/#297580` / 底 `#1e1e18` | 青=信息/进度，与战斗引力墙同色系 |
| 禁用 | `#121717`，字 `#6e8578` | `#151411`，字 `#7d7159` | |

### 4.2 字体与字号阶（沿用雅黑，先收字号；像素字体见 D2）

| 角色 | 字号 | 字重 | 颜色 |
|---|---|---|---|
| 品牌 / 大标题 | 44 → 34（两档） | Bold | `TEXT` |
| 页面标题（仓库/部门/特勤处） | 30 | Bold | `TEXT` |
| 卡片标题 | 21–23 | Bold | `TEXT` |
| 正文 | 15 | Regular | `TEXT` |
| 次级说明 | 13–14 | Regular | `TEXT_SUB` |
| 眉标 / 微标签 | 12–13 | Bold | `#ffeba0`（金） |
| 弱提示 / 日志 | 11–12 | Regular | `TEXT_MUTE` |

### 4.3 间距

4 的倍数阶梯：4 / 8 / 12 / 16 / 24 / 32（面板内边距 20–24，控件间距 12–16，卡片间距 12）。**不使用圆角（0）与模糊阴影**；投影统一为 `drop_shadow`：右下 offset 3px、`#040403` @ 50%。

---

## 5. 组件规范（对照 `lobby_controls_spec.png`）

### 5.1 面板窗框 `Panel` / `PanelContainer`

- 结构（由外到内）：1px `#0a0907` → 2px 浮雕内沿（上/左 `#ffeba0` → `#e3b256`；下/右 `#825c2a` → `#4a3418`）→ 1px 内凹 `#0a0907` → 内容区（从边 +4px 起）→ 四角铆钉：`#ffffee` 高光点 + 内侧 `#825c2a` 暗点；整体右下 3px 硬投影。
- Godot 实现：**`StyleBoxTexture` 引用 9-slice PNG**（`assets/art/ui/panel_window.png`，32×32，`texture_margin` 四边 6px）。`StyleBoxFlat` 不能上下左右分色，做不出这个结构（这就是要用贴图的原因）。
- 节点设置：`texture_filter = TEXTURE_FILTER_NEAREST`（当前 `main.tscn` 的 `Root` 是 `2 = LINEAR`，改 `1`）。

### 5.2 按钮 `Button`（6 态）+ 主行动 `Action`（4 态）

| 状态 | 底 | 上沿 / 左沿 | 下沿 / 右沿 | 文字 | 额外 |
|---|---|---|---|---|---|
| normal | `#1a1813` | `#825c2a` | `#4a3418` | `TEXT` | 四角 `#ffffee` 铆钉 1px |
| hover | `#28241c` | `#ffeba0` | `#4a3418` | `#ffeba0` | 同上 |
| pressed | `#0e0d0a` | `#4a3418`（反向） | `#825c2a`（反向） | `#e3b256` | 文字/内容下沉 1px |
| focus | 同 normal | 同 normal | 同 normal | 同 normal | **外扩 1px 金色描边** `#e3b256` + 四角 `#ffffee` |
| disabled | `#151411` | `#302b22` | `#302b22` | `#7d7159` | 无铆钉、无 hover |
| action normal | `#e3b256` | `#ffeba0` | `#825c2a` | `#1c150a` Bold | 四角 `#ffffee` 铆钉 |
| action hover | `#f7d07a` | `#ffffee` | `#e3b256` | `#1c150a` Bold | |
| action pressed | `#825c2a` | `#4a3418` | `#ffeba0` | `#ffeba0` Bold | 内容下沉 1px |
| action disabled | `#151411` | `#302b22` | `#302b22` | `#7d7159` | 同普通 disabled |

- **"一枚界面只放一个 Action"**：确认出击 / 行动准备 / 进入据点 / 接取任务 / 应用并保存（仓库页 `StoreAllButton` 与 Mission 的 `BattleButton` 同屏，则 `StoreAllButton` 用普通按钮）。现状已基本遵守（`operation_panel`、`settings_panel`、`decision_panel`、`level_workshop` 的选中项）。
- 实现：5 张 9-slice `StyleBoxTexture`（normal / hover / pressed / disabled / focus）+ 4 张 Action 的 9-slice。尺寸 24×24，`margin 5`，文字用 `content_margin` 撑开。

### 5.3 导航标签 `Nav`

- normal：透明底 + 1px 底分隔线 `#3a3225`，文字 `TEXT_SUB`；
- hover：底 `#1e1c16` + 1px 边 `#3c3426`，文字 `TEXT`；
- selected：底 `#201c16` + 1px `#0a0907` 外描边 + **底部 3px 金条**（上 1px `#ffeba0`、下 1px `#0a0907`）+ 四角 `#ffffee` 铆钉，文字 `#ffeba0` 粗体；
- 选中态与 hover 态同时存在时以 selected 为准（`hover_pressed` 用同一张贴图）。

### 5.4 下拉框 / 输入 / 进度条 / 滑块

- `OptionButton`：复用按钮 normal/hover/pressed 的 9-slice；右侧箭头由 `OptionButton/icons/arrow` 换为 7×9 像素下三角 PNG（`assets/art/ui/arrow_down.png`）。
- `PopupMenu`：`panel` 用窗框 9-slice，项 hover 用 `#28241c` 平底 + 文字 `#ffeba0`。
- `ProgressBar`：底 `SOCKET #1e1e18` + 1px `#0a0907`；填充青切面（上 1px `#bef5f4`、主 `#65c9d4`、下 1px `#297580`）。用于部门任务进度 / 特勤处等。
- 待补：`LineEdit`（设置/工坊内如有）用按钮同套 normal/focus。

### 5.5 像素数字与图标

- 3×5 像素数字（`PixelUI.DIGIT_GLYPHS`，与棋盘敌人血量同一套）用 `PixelUI.draw_pixel_digits()` 自绘到小 `Control`：**信用 `1200`、地图 `44×28 / 6 / 136`**（至少这两处；其余纯文字行可先保留雅黑）。
- 信用前导图标：像素菱形宝石（切面：`GOLD_SPEC/GOLD_HI/GOLD/GOLD_SH`），替代 `◈`。
- `●` / `→` / `★`：换成 7×7 像素字形图集或 `PixelUI` 已实现的箭头族（`draw_facing_arrow` 11×11 也已在规格图中展示）。
- `field_chart.gd` 的撤离点/出生点由 `draw_circle` 改 4×4 像素块。

---

## 6. 交互逻辑统一规范

### 6.1 控件状态机（一张表跨场景生效）

```
默认 ──悬停──▶ hover ──按下──▶ pressed ──松开──▶ 动作
  ▲                                   │
  └────鼠标移出──── cancel ◀───────────┘
键盘：Tab/方向键 移动 focus；Enter/Space 等同"按下"；选中 toggle 保持 selected
```

1. **任何**可点控件（Button / 标签 / 卡片 / 列表项）都必须区分 hover 与 pressed（按下 = 反向浮雕 + 下沉 1px）。
2. `disabled` 不可聚焦、不可点击，且**必须**带 `tooltip_text` 说明原因（例："装备未齐全，请先进入仓库整备"、"信用不足：需要 240，当前 120"）。
3. `focus` 只在键盘导航时出现（鼠标点击不显示 focus，可用 `focus_mode = FOCUS_NONE` + 自定义或保留 Godot 默认 focus 行为，视觉统一为金色外框）。
4. 所有 `Button` 的 `mouse_default_cursor_shape = CURSOR_POINTING_HAND`（可在主题里统一设或逐控件设）。

### 6.2 层级与 Esc（"退一层"原则，全游戏一致）

| 层 | Esc 行为 | 现状 | 统一后 |
|---|---|---|---|
| 弹窗（设置 / 决策 / 暂停 / 工坊） | 关闭或取消 | 各面板在 `_input` 里自判 `UIManager.get_top() == self`（`decision_panel.gd:23`、`settings_panel.gd:163`、`level_workshop.gd:246`、`battle.gd:403`） | 保留分散实现（都正确），但**要求每个可入栈面板必须处理 Esc**；`PausePanel` 补"Esc = 继续" |
| 子页（仓库 / 部门 / 特勤处） | 回大厅首页 | `main.gd:322-324` | 保持；补"焦点落到当前选中 Tab" |
| 大厅首页 | 打开暂停菜单 | `main.gd:325` | 保持 |
| 局内 | 打开暂停菜单 | `battle.gd:401-404` 等 | 保持 |

### 6.3 焦点管理（补齐缺口）

| 时机 | 规则 | 现状 |
|---|---|---|
| 面板入栈 | 聚焦其主按钮（`DecisionPanel` 已做：确认→取消优先） | PausePanel / SettingsPanel 缺 |
| 面板出栈 | 焦点还给打开它的按钮 | 全部缺失 |
| 切换大厅页 | 焦点移到该页第一个控件（仓库=背包首格；部门=第一个分类；特勤处=第一张卡） | 缺失 |
| 页面内 Tab/方向键 | 自然移动；列表（任务卡/设施卡）上下切换不用重建树 | `operations_panel._rebuild()` 破坏 |
| 选中变化 | 只更新样式/子内容，不 `remove_child` 整棵 `_body` | `operations_panel.gd:18-30` 重写 |

### 6.4 反馈与提示分离

- `%LogLabel` 拆成两个职责：
  - **hint**（页面静态说明）：切页时写入，颜色 `TEXT_MUTE`、11px，常驻；
  - **toast**（操作结果）：显示 2 秒后自动回落到 hint；成功 `#ffeba0`、警告/失败 `#f86c50`（与 v2 语义一致）。
- 现状所有 `%LogLabel.text = "..."` 调用（`main.gd:89,181,192,201,208,215`）按用途归类到 hint / toast。
- 需要在 `main.gd` 加 1 个 `_toast(text, kind)` 与 Timer 回落，无架构影响。

### 6.5 提醒与数字

- 部门 Tab 的 `●` 待领取提醒 → 在 Tab 标题右上角画 5×5 像素菱点（`#e3b256` + 1px `#0a0907`），不改 `text`（避免影响按钮尺寸计算）。
- 信用、回合数等用像素数字（§5.5）。

---

## 7. 实施落点

### 7.1 新增资源（脚本生成，不入库手画）

| 路径 | 内容 | 规格 |
|---|---|---|
| `assets/art/ui/panel_window.png` | 窗框 9-slice | 32×32，`texture_margin` 6 |
| `assets/art/ui/btn_normal.png` / `btn_hover.png` / `btn_pressed.png` / `btn_disabled.png` / `btn_focus.png` | 普通按钮 9-slice | 24×24，margin 5 |
| `assets/art/ui/btn_action_normal.png` / `_hover.png` / `_pressed.png` / `_disabled.png` | 主行动按钮 9-slice | 24×24，margin 5 |
| `assets/art/ui/tab_selected.png` / `tab_hover.png` | 标签页 | 24×24，margin 5 |
| `assets/art/ui/arrow_down.png` | 下拉箭头 | 7×9 |
| `assets/art/ui/progress_bg.png` / `progress_fill.png` | 进度条 | 8×8，margin 2 |
| `docs/design/ui/generate_ui_skin.py`（或 `tools/`） | 上述 PNG 的生成脚本（Pillow，最近邻） | — |

> 所有 PNG 导入参数：`compress/mode = 0`（无损）、`mipmaps/generate = false`；节点 `texture_filter = NEAREST`。

### 7.2 修改清单（按文件）

| 文件 | 改动 | 风险 |
|---|---|---|
| `assets/art/field_theme.tres` | **整体重写**：`Panel/PanelContainer` 窗框 9-slice；`Button` 5 态 + `Action` 4 态；`Nav` 3 态；`OptionButton` / `PopupMenu` / `ProgressBar` / `TooltipPanel`；`Label` 主色 `#f0e6d2`；`Section` `#ffeba0`；`Caption` `#b8a98c`；`LineEdit` 等。`default_font_size` 保持 15 | **中**（影响全部场景，靠 `verify.sh` + F5 看） |
| `scenes/main.tscn` | 清理 60 处 `theme_override_*`：颜色/字号归主题（`Section/Caption` 变体）；`Root.texture_filter` 2→1；`LogLabel` 拆成 hint+toast 两个节点 | 中 |
| `scenes/main.gd` | ① `_toast()` 与回落；② `_show_page` 后聚焦；③ Unicode 字符 `◈/●/→/×·` 改像素图标/字形；④ `MapInfo.modulate` 复位；⑤ 禁用按钮补 tooltip | 低 |
| `scenes/ui/operations_panel.gd` | ① 27 处硬编码色改 Token 常量（新增 `scenes/ui/ui_tokens.gd` 或复用 `PixelUI` 常量）；② `_rebuild()` 改为"构建一次 + 更新选中态"；③ 任务卡 hover/pressed 用主题 9-slice 而非自写 `StyleBoxFlat` | 中 |
| `scenes/ui/pause_panel.gd` / `settings_panel.gd` | 入栈 `grab_focus()`；Esc 统一；`active` 接入键盘左右切 tab | 低 |
| `scenes/battle.tscn` + `battle.gd` | 53 处 override 中，HUD 左下 `HealthBar/EnergyBar` 的 `StyleBoxFlat` 换 v2 进度条 9-slice；HUD 面板换窗框；其余字色归主题 | 中 |
| `scenes/start.tscn` | 3 处 override 归主题；主按钮自动变金切面 | 低 |
| `scenes/ui/decision_panel.tscn` / `settings_panel.tscn` / `pause_panel.tscn` | override 清理 | 低 |
| `scenes/ui/field_chart.gd` | 撤离/出生点改像素块；墙/地色已接近 v2（`#262720` / `#837145`）保留 | 低 |
| `scenes/ui/theme_factory.gd` | **删除**（无引用）或保留但标注废弃 | 低 |

### 7.3 分期

| 阶段 | 内容 | 可验收物 |
|---|---|---|
| S1 | 生成 9-slice 资源 + 重写 `field_theme.tres` | 只换主题就跑一次：大厅/标题/弹窗/战斗整体换色换框（override 未清处仍是旧色，作为 S2 清单） |
| S2 | 清理 `main.tscn` / `battle.tscn` / 弹窗 tscn / `operations_panel.gd` 的颜色字号 override | §3 的 #2 消除，全部界面 100% 走主题 |
| S3 | 交互统一：pressed 反馈、焦点补齐、Esc、hint/toast、禁用 tooltip、卡片不重建 | §6 全表 |
| S4 | 像素数字与图标（信用 / 地图信息 / Tab 提醒点 / `field_chart` 点） | 截图与 `lobby_mockup_v2.png` 对齐 |

---

## 8. 待拍板决策

| # | 决策点 | 选项 | 推荐 |
|---|---|---|---|
| D1 | 主行动按钮（Action）色 | **A 金切面 `#e3b256`**（与棋盘"金=玩家/当前操作"一致）；B 保留薄荷绿切面；C 青切面 | **A**（配图即 A；若想保留"绿色=行动"的记忆，选 B 也可，但需同步把棋盘里"绿=安全/移动"避开） |
| D2 | 中文字体 | **A 保留雅黑系统字**（零资源、清晰）；B 引入像素中文字体（需额外字体文件与授权）；C 仅数字/英文用像素字形、中文仍雅黑 | **A 或 C**（C = 本方案现状：中文雅黑 + 数字用 3×5 像素点阵） |
| D3 | 落地范围 | **A 全量（大厅 + 标题 + 弹窗 + 战斗 HUD，§7.3 S1–S4）**；B 只做大厅四页；C 只做 S1 主题（不动交互） | **A**（同一主题文件影响全部场景，只改大厅会留下战斗 HUD 割裂） |
| D4 | 下拉/进度条等控件 | A 全部 9-slice（新增 6–8 张 PNG）；B 仅按钮/面板/标签页用 9-slice，其余用 `StyleBoxFlat` 近似平涂 | **A**（控件不多，一次到位） |
| D5 | `theme_factory.gd` | A 删除；B 保留 | **A**（无引用） |
| D6 | 像素数字覆盖范围 | **A 仅信用 + 地图信息 + Tab 提醒点**；B 全站所有数字（工作量翻倍） | **A** |

---

## 9. 验收清单（DoD）

- [ ] `bash scripts/verify.sh` → `GATE: PASSED`（0 ERROR / 0 泄漏 / 21 套件全过）
- [ ] 大厅首页 / 仓库 / 部门 / 特勤处 / 标题 / 暂停 / 设置 / 决策弹窗：**无一处仍显示旧青绿色**（grep `#52c79e`、`Color(0.32, 0.78, 0.62)`、`Color(0.45,0.77,0.65)` 等 0 命中，除文档）
- [ ] 按钮：hover 与 pressed 肉眼可区分；pressed 有下沉；focus 有金外框；disabled 无 hover
- [ ] 键盘：Tab/方向键可完成"进入据点 → 切页 → 选图 → 行动准备 → 确认出击"全流程；Esc 每一层都退一层
- [ ] 卡片选中不重建节点树（可用 `get_child_count()` 或焦点保持验证）
- [ ] 提示：操作结果 2 秒后回落为页面 hint；成功金 / 失败红
- [ ] 9-slice 在 1280×720 / 1600×900 / 1920×1080 三档不出现模糊边（`texture_filter = NEAREST` 生效）
- [ ] 战斗 HUD 与棋盘像素牌同色同框（截图对照）

---

## 10. 附录

- 配图脚本：`docs/design/ui/generate_lobby_mockup.py`（复用 `generate_mockups.py` 的 `OUTLINE / GOLD* / drop_shadow / build_face_right`，与战斗评审图同源）。
- mockup 为 1280×720 基准，背景 `assets/art/lobby/safehouse.png` 直接铺满（与 `main.tscn` 的 `Background` 一致）。
- "压暗"：mockup 在背景上叠 `#0a0907 @ 25%`；实机若保留 `Shade` 节点，建议 首页 α 0.10（现状）不变，子页 0.86 不变。
- 现行主题全部 token 见 `assets/art/field_theme.tres`（89 行）；v2 目标 token 见 `scenes/ui/pixel_ui.gd:17-58`。

---

## 10. 落地记录（2026-12-29，S1–S4）

### 10.1 新增文件

| 文件 | 作用 |
|---|---|
| `tools/gen_ui_skin.py` | 生成 15 张 9-slice 皮肤 PNG（`assets/art/ui/*.png`），色板与 `pixel_ui.gd` / `generate_mockups.py` 同源；重跑即刷新皮肤 |
| `scenes/ui/pixel_label.gd`（`PixelLabel`） | 像素数字标签：数字/`/`/`+`/`-`/空格走 3×5 点阵（放大 `unit` 倍），中文等回退主题字体；可选前缀像素菱形宝石（信用） |
| `scenes/ui/vital_bar.gd`（`VitalBar`） | HUD 生命 / 能量条自绘控件：黑描边 + 深槽 + 分段宝石切面；生命按 `PixelUI.hp_palette(ratio)` 绿→琥珀→红三阶，能量取 `PixelUI.energy_palette(weapon_color)` |
| `scenes/ui/ui_cursor.gd`（`UICursor`） | ① `apply_hand_cursor()` 递归把 `BaseButton` 设为手指光标；② `restore_focus_on_exit(panel, target)` 弹窗关闭还焦点（用 InstanceID 捕获，避免目标随场景销毁时报 `Lambda capture was freed`） |
| `tools/capture_ui.gd` | 临时截图脚本：跑标题/大厅四页/暂停/战斗 HUD/局内地图，输出到 `docs/design/ui/_shots/` |
| `docs/design/ui/_shots/*.png` | 实机截图 7 张（01_start / 02_lobby_page0–3 / 03_pause / 04_battle / 05_battle_map） |

### 10.2 改动的文件

- `assets/art/field_theme.tres`：整体重写为 v2（15 个 `StyleBoxTexture` + 变体体系 + `SystemFont UIBold`）；`ProgressBar` 默认走青切面 `ProgBg/ProgFill`。
- `scenes/ui/pixel_ui.gd`：新增大厅令牌（`TEXT/TEXT_SUB/TEXT_MUTE/PANEL_TOP/HOVER/PRESS/DISABLED_BG/DISABLED_LINE`）与 `GOLD_DEEP`。
- `scenes/main.tscn`：删 54 处 `font_size`/`font_color` override，加 28 处 `theme_type_variation`；`Root.texture_filter = 1`（背景插画保持 2 平滑）；`Credits`/`MapInfo` 由 `Label` 改 `PixelLabel`；新增 `TasksDot` 提醒点；`Portrait` 微调让出窗框内缘；`● / →` 装饰符删除。
- `scenes/main.gd`：hint / toast 分离（同一个 `%LogLabel`，`_log_hint` + `_toast` 2 秒回落 + `_toast_seq` 防过期）；禁用主按钮补 `tooltip_text`；`_push_panel` 包焦点还原；`_show_page` 末尾 `_tabs[index].grab_focus()`。
- `scenes/ui/operations_panel.gd`：颜色全换 `PixelUI.*`；卡片 hover/pressed 分色；`_task_buttons`/`_category_buttons` 重建后回焦；禁用按钮补 tooltip；`◈ / ● / →` 文案清理（信用改「%d 信用」）。
- `scenes/ui/settings_panel.gd`：初始焦点、左右方向键切页；`scenes/ui/pause_panel.gd`：初始焦点；`scenes/ui/decision_panel.gd`：还焦点。
- `scenes/battle.tscn`：`HudPanel` 换 9-slice 窗框子资源（`panel_window.png`，margin 14/8）；`HealthBar`/`EnergyBar` 由 `ProgressBar` 改 `VitalBar`（5 段 / 10 段，高 8px）；清 53 处 override 改为 `PanelTitle/Caption/Title/Accent/Muted/Display` 变体；`Atlas` 遮罩改暖黑且不透明；`HudTurnPanel` 高度 88→96 容纳 22px 标题。
- `scenes/battle.gd`：HUD 条写 `max_value/value/energy_color`（删 `modulate` 低血染色，改由 `hp_palette` 表达）；任务追踪标题去掉 `◇`；`spawn_popup` 飘字颜色未动（P2 未做）。
- `scenes/start.tscn` / `start.gd`：`Subtitle` 换 `Eyebrow`、金色饰条、遮罩暖黑；初始焦点落「进入据点」，设置弹窗关闭还焦点。
- `scenes/ui/decision_panel.tscn` / `pause_panel.tscn` / `settings_panel.tscn`：删伪双层内边距（`MarginContainer` margin 归零，只留主题窗框的 18/16）；`Dim` 改暖黑；暂停「已暂停」换 `Section`、`PauseHint` 换 `Muted`。
- `scenes/ui/grid_view.gd` / `quick_bar.gd` / `field_chart.gd` / `level_workshop.gd`：硬编码色换 `PixelUI.*`；`level_workshop.gd` 引力墙箭头改 `PixelUI.draw_gravity_arrow`（工具名「引力↓/↑/←/→」改「引力下/上/左/右」）；`status.modulate` 改 `GOLD_HI / HP_CRIT_BASE`。
- `scenes/ui/theme_factory.gd`（+ `.uid`）：已删除；`README.md` 对应段落改写。

### 10.3 与提案的偏差

| 提案 | 实际 | 原因 |
|---|---|---|
| `LogLabel` 拆成 hint + toast 两个节点 | 保留单节点，脚本层 `_log_hint` / `_toast` 分离 | 少改一处 `unique_name_in_owner`，行为等价 |
| 新增 `scenes/ui/ui_tokens.gd` | 令牌并入 `PixelUI` 常量 | 避免第二套色板来源 |
| 任务卡 hover/pressed 用主题 9-slice | 仍用 `StyleBoxFlat`（透明底 + 金描边 + 金色半透明叠层） | 卡片本体是透明叠加的整块热区，9-slice 窗框会重复描边 |
| HUD 生命/能量条换进度条 9-slice | 新写自绘 `VitalBar` 分段宝石条 | 9-slice 渐变条做不出"5 格 / 10 格"的分段与低血三阶变化
| `field_chart` 撤离/出生点改像素块 | 仅换色（撤离=绿 `HP_NORMAL_BASE`，医疗=`CYAN_HI`，蓄能=`CYAN`，陷阱=`HP_CRIT_BASE`） | 圆点在小地图尺寸下辨识度更高 |
| 战斗飘字 / 窗口借步提示像素字形 | 未做（P2） | 属 `battle_board_view.gd` 飘字层，不在本轮 UI 主题范围 |
