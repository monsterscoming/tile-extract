# 据点大厅背景与人物精灵

## 文件

| 文件 | 用途 | 说明 |
|---|---|---|
| `safehouse.png` | 标题画面（`scenes/start.tscn`） | 最初生成的整图（场景 + 人物烘焙在一起，1672×941） |
| `safehouse_bg.png` | 大厅各页通用背景（`scenes/main.tscn → Root/Background`）+ 首页 `HubStage.backdrop` | 由 `safehouse.png` 去掉中央人物后重绘的**纯场景**（2709×1524，无人物） |
| `operator_full.png` | 人物立绘源图（透明底，1664×2496） | 单独生成的渡鸦全身立绘（透明背景），只作切图源保留 |
| `operator_idle.png` | 首页人物精灵图 `HubStage.operator_sheet` | 由 `operator_full.png` 裁 alpha 边界后做 6 帧呼吸（缩放锚在脚底），横向 spritesheet 2796×988（6 × 466×988） |

## 大厅首页三层分离（`scenes/ui/hub_stage.gd`）

1. **背景**：`backdrop` 纯场景图（`safehouse_bg.png`），`_draw` 铺满整块（`draw_texture_rect`）。
2. **氛围**：`HubStage._draw` 自绘动效（提灯暖光呼吸 + 灯芯微闪、控制台青色冷光、拱窗雨丝、缓慢上浮的暖色浮尘、地面薄雾带、上下暗角、人物脚下椭圆投影）+ 前景子层 `HubStageFront`（提灯附近暖色火星、极淡浮尘薄幕、底部暗角）。
3. **人物**：`Sprite2D` 子节点 `OperatorSprite`，`hframes = 6` 的 spritesheet，代码按 `_clock * operator_fps` 切帧（6 帧 × 5 fps ≈ 1.2s 一次呼吸），并以脚底为轴做 ±0.006 rad 的轻微摇摆；站位由 `operator_center_x`（0.485）/ `operator_feet_y`（0.925）/ `operator_height_ratio`（0.80）控制。

`HubPage` 的 UI 标签与卡片在 `HubStage` 之后绘制（节点顺序），始终压在舞台之上；其他页签（仓库 / 委托板 / 驻地工坊）复用 `Root/Background`（同一张纯背景 + `Shade` 0.86 压暗），不再出现人物。

## 生成提示

**`safehouse_bg.png`（以 `safehouse.png` 为参考图编辑）**

> Remove the hooded operator standing in the center of image 1 completely — his entire body, legs, boots, handheld tool, cast shadow and the reflection on the floor beneath him — and naturally inpaint the area behind him with the same underground relay station interior: worn concrete floor, distant radio consoles and monitors, cables, pipes, dim teal screens, volumetric haze and warm/cool lighting matching the surroundings. Keep everything else identical to image 1: same composition, camera angle, lighting, colors, all consoles, pipes, lamps, rain-streaked window on the right, and the same painterly chunky pixel-art style. No people, no characters, no silhouettes, no text, no logos, no UI, no borders. Wide 16:9 cinematic production background.

**`operator_full.png`（透明底，以 `safehouse.png` 为参考图）**

> Create a standalone full-body 2D game character sprite of the hooded scavenger operator from image 1, isolated on a transparent background. Same character design: hooded tattered olive-charcoal long coat, dark round-lens gas mask, backpack, utility belt with pouches, gloves, weathered boots, holding the compact salvaged tool in one hand. Relaxed standing idle pose, facing slightly toward viewer-left, full body from hood top to boot soles completely visible with margin around the figure, centered. Even clean studio lighting that matches the original palette (muted olive, charcoal, amber, teal), crisp readable silhouette, detailed painterly chunky pixel-art style consistent with image 1. A single character only — no environment, no ground, no cast shadow, no props besides the handheld tool, no text, no logos, no borders, no frame.

**`operator_idle.png`（脚本后处理）**：读 `operator_full.png`，按 alpha > 0.08 求人物包围盒（761×1892）→ 缩到 980px 高 → 生成 6 帧：`sy = 1 + 0.011·sin(2πi/6)`、`sx = 1 − 0.005·sin(2πi/6)`（缩放锚在脚底、底部留 8px）→ 横排拼成 spritesheet。
