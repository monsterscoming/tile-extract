# 云岭当铺 · 标题像素字模

`wordmark.aseprite` 是唯一编辑源（312×54 RGBA，3 层），`wordmark.png` 是透明底导出图。文字为「春风若有怜花意」，字形按 1-bit 点阵设计，游戏内以 3× 最近邻放大显示（936×162）。

| 层 | 名称 | 颜色 | 用途 |
|---|---|---|---|
| 1 | `01 Ink outline` | `#12303e` 深墨青 | 1px 贴合描边（非硬阴影） |
| 2 | `02 Gold body` | `#ffda8a` 暖金 | 字身 |
| 3 | `03 Top glint` | `#fff0c6` 灯纸 | 每列顶部 1px 高光 |

字形源：Noto Sans SC Weight 900 34px → 阈值 110 二值化 → 1px 描边；点阵数据固化在 `tools/art/title_wordmark.lua`，仅在首次建源时使用，**不覆盖已有手改源**。

## 导出与核对

项目根目录运行（有源文件时只导出 PNG 并逐像素回读核对）：

```powershell
& 'D:/SoftWare/Aseprite/app/aseprite.exe' -b --script tools/art/title_wordmark.lua | Out-String
```

成功标志：`TITLE_WORDMARK_OK 3 layers 312x54`。要重制整张源时，先另存手改稿，再删除 `wordmark.aseprite` 后重跑。

## Godot 导入

`compress/mode = 0`（无损）、`mipmaps/generate = false`；显示节点 `texture_filter = TEXTURE_FILTER_NEAREST`，尺寸 `Vector2(936, 162)`，居中于 1280×720 基准画面。

设计规格与参考图见 `docs/design/ui/title_screen_spec.md`、`docs/design/ui/title_mockup_v6.png`。
