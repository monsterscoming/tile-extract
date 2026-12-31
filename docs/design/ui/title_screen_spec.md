# 标题页 UI 规格（1993 云岭当铺 · Aseprite 像素字模）

> **状态**：**已回退（2026-12-31，用户否决落地效果「太丑」）** —— `scenes/start.tscn` 与 `scenes/ui/title_stage.gd` 已恢复到落地前版本（保留「八十年代」删除与 D2=B 暖色温）。`assets/art/yunling/title/` 字模源文件与 `tools/art/title_wordmark.lua` 保留备用；下文规格仅作历史记录，**不是现行实现**。
> **基准图**：[`title_mockup_v6.png`](title_mockup_v6.png)（1280×720）；实机截图 `builds/pawnshop/01_title.png`
> **落地文件**：`scenes/start.tscn`、`scenes/ui/title_stage.gd`、`assets/art/yunling/title/wordmark.aseprite`（+ `wordmark.png` + `README.md`）、`tools/art/title_wordmark.lua`
> **版权边界**：不复制《潜水员戴夫》的角色、Logo、具体 UI 版式与素材；只提炼「巨大粗主标题压场 + 大号粗体居中菜单 + 饱满景深氛围」的通用构成，全部资产为云岭当铺原创。

---

## 0. 结论摘要

**标题页要的不是加框，而是字重与氛围**：巨大粗像素主标题压在雨夜留白上，配大号粗体居中菜单与饱满景深，UI 直接嵌进画面，不额外加木牌或底板。主标题由 Aseprite 分层字模提供，可在 Aseprite 内逐像素手修并保留源文件。

---

## 1. 版式规格（1280×720 基准）

| 元素 | 节点 / 位置 `Rect2(x, y, w, h)` | 尺寸依据 | 字体 / 字号 | 色值 |
|---|---|---|---|---|
| 主标题 | `Wordmark` TextureRect `(172, 60, 936, 162)` | 312×54 字模 ×3 最近邻；占画面宽 73% | Aseprite 像素字模 | 字 `#ffda8a` + 1 源像素 `#12303e` 描边 + 顶边 `#fff0c6` 高光；无硬阴影 |
| 副标题 | `Subtitle` `(340, 212, 600, 32)` | 主标题下方 28px 呼吸 | `eyebrow_face`（`spacing_glyph = 8`），18px | `#e8dabe` |
| 朱砂方印 | `Seal` `(488, 250, 8, 8)` | 副标题下方居中 | — | `#b0422e` |
| 菜单 | `Menu` VBoxContainer `(440, 438, 400, 176)`，项 `400×44`，间距 14 | 3 项 ×44 + 2×14 = 160，余 16 | `menu_face`（Noto Sans SC Bold，`spacing_glyph = 8`），28px | 常态 `#e8dabe`，焦点/hover `#ffda8a`；1px `#12303e` 描边；无底板 |
| 页脚 | `Footer` `(340, 668, 600, 26)` / `Version` `(1160, 676, 100, 24)` | 避让雨伞与台阶 | 14px | `#ced6d8` / `#b0bfc6` |

「八十年代」眉标已删除；页脚不含年代字样。`StartButton` / `SettingsButton` / `QuitButton` 节点名与信号保持不变（`tests/test_pawnshop.gd:349-350`、`test_field_flow.gd:52`、`test_profile.gd:67` 引用）。

---

## 2. 字模资产规格

| 文件 | 规格 |
|---|---|
| `assets/art/yunling/title/wordmark.aseprite` | 唯一编辑源，312×54 RGBA，3 层，含「春风若有怜花意」 |
| 层 1 `01 Ink outline` | `#12303e` 深墨青 1px 贴合描边 |
| 层 2 `02 Gold body` | `#ffda8a` 暖金字身 |
| 层 3 `03 Top glint` | `#fff0c6` 每列顶部 1px 高光（225 px） |
| `assets/art/yunling/title/wordmark.png` | 透明底导出；Godot 导入 `compress/mode = 0`、`mipmaps/generate = false`；`TextureRect` `texture_filter = NEAREST`、`expand_mode = 1`、`stretch_mode = 0`（整数 3×） |

字形源：Noto Sans SC Weight 900 34px → 阈值 110 做 1-bit 二值化（去抗锯齿灰边）→ `MaxFilter(3)` 生成 1 源像素描边。点阵固化在 `tools/art/title_wordmark.lua`，**已有源时只导出 PNG 并逐像素回读，不覆盖手改**。详细导出方式见 `assets/art/yunling/title/README.md`。

---

## 3. 菜单状态矩阵

| 状态 | 底板 | 字色 | 描边 |
|---|---|---|---|
| normal | `StyleBoxEmpty` | `#e8dabe` | `#12303e` 1px |
| hover / focus | `StyleBoxEmpty` | `#ffda8a` | `#12303e` 1px |
| pressed | `StyleBoxEmpty` | `#ffda8a` | `#12303e` 1px |

菜单文案与功能不变：开始游戏 / 设置 / 退出游戏；初始焦点落「开始游戏」。

---

## 4. 氛围层（`scenes/ui/title_stage.gd`）

保留 `title.png` 雨夜远景，纯代码自绘、不引入新素材：

1. 当铺窗斜射暖光束：9 块 36×36 像素阶梯，`LAMP #ffd684` alpha 0.02–0.05 × 3.2s 正弦呼吸
2. 28 条雨线、22 个灯下浮尘光点（缓慢上浮）、10 处湿路水洼暖光反光
3. 全屏轻压暗 + 底部 12 层渐暗 + 左右各 6 层前景暗角（低 alpha，无生硬阶梯）

---

## 5. 迭代决策记录

| 版本 | 方向 | 结论 |
|---|---|---|
| v1 | 冷灰搪瓷招牌 + 左下角木牌菜单 | 否决「太丑」 |
| v2 | 原构图 + 宋体像素字 | 否决「没有戴夫 UI 的味道」「字体不太行」 |
| v3 | 暖木挂牌 + 米黄纸签 + 独立木牌菜单 | 否决，仍缺大标题压场气势 |
| v4 / v5 | 巨大粗主标题压场 + 大号粗体居中菜单；v5 换无衬线超粗黑体 + 1-bit 二值化 | 字形确认，改为 Aseprite 分层字模 |
| **v6（落地）** | Aseprite `wordmark.aseprite` 导出接入 `start.tscn` | 通过 |

---

## 6. 验收（DoD）

- [x] `bash scripts/verify.sh` → `GATE: PASSED (44 suites, clean startup)`
- [x] 标题页无「八十年代」字样
- [x] `StartButton` / `SettingsButton` / `QuitButton` 节点名与 `pressed` 信号不变，键鼠流程可进入大厅
- [x] 主标题来自 `wordmark.aseprite` 分层源，3× 最近邻无模糊
- [x] 复拍 `builds/pawnshop/01_title.png` 与 `title_mockup_v6.png` 一致
- [ ] 960×540 / 1680×720 两档下字模与菜单不越安全区（待人工复查）

---

## 7. 来源与版本

- 背景：`assets/art/yunling/pawnshop/title.png`；舞台：`scenes/ui/title_stage.gd`
- 字模：`assets/art/yunling/title/wordmark.aseprite`、`tools/art/title_wordmark.lua`、`assets/art/yunling/title/README.md`
- 主题与基准审计：`assets/art/field_theme.tres`、[`ui_consistency_audit.md`](ui_consistency_audit.md) §1
