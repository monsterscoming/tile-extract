# 云岭煤矿 · 一九九三年秋雨

街口望向综合服务站，进据点后从檐下反看井架。陈默的脸朝左侧灯光与转盘电话，门外冷光压住背后的工具包。两机位共用一幅矿区远景，但檐下使用独立近景与门洞遮罩。画面没有烘焙人物或雨幕。参考图仅用于观察光影、景深及雨中反射，未作为生成输入或像素来源。

## 源与运行贴图

| 编辑源 | 规格 | 导出内容 |
| --- | --- | --- |
| `title.aseprite` | 640 × 360，16 层 | `title.png`。远山、楼群、井架、老街、飞线、木窗与单车、搪瓷底板和字分开。 |
| `hub.aseprite` | 640 × 360，16 层 | `hub.png`。含独立的转盘电话、柜台、灯罩、折门与工具箱等层。 |
| `wordmark.aseprite` | 184 × 52，2 层 | `wordmark.png`。旧铅字与压印，标题菜单按两倍显示。 |
| `chen_mo.aseprite` | 96 × 232，7 层，6 帧 `idle` | `chen_mo_idle.png` 横排 576 × 232；`chen_mo_full.png` 是首帧透明全身像。 |
| `rain.aseprite` | 640 × 360，4 层，16 帧 `shower` | `rain_street.png` 供街口；`rain_window.png` 供檐下。两图集均为 4 列 × 4 行，按行前进，每帧 65 ms。 |

保留 `.png.import` 的无损、无 mipmap 设置。Godot 只加载导出的图，使用最近邻采样。`.plates/` 是制作输入与图形模式核对图，不参与导入。底稿为本次原创生成后再做像素网格归一化、色键剔除、局部重绘、分件与限色处理的中间素材，并非第三方截图。`title_check.png` 和 `hub_check.png` 是对接时游戏画面快照，不是导出源，主页 UI 后续变化以项目实际场景为准。

## 主页绑定

标题已在 `res://scenes/start.tscn` 挂同一个 `HubStage`，`exterior = true`。原开始、设置和退出逻辑未改。主页维护者在 `res://scenes/main.tscn` 保留资源 ID，仅替换下表路径。首页脚本运行时会识别旧版大厅绑定；正式替换后其余页也使用新图，不再加载旧贴图。

| ID | 新路径 | 设置 |
| --- | --- | --- |
| `safehouse` | `res://assets/art/yunling/stage/hub.png` | 同时供 `Root/Background` 与 `HubStage.backdrop`；将 `Root/Background.texture_filter` 从 `2` 改为 `1`。 |
| `operator_idle` | `res://assets/art/yunling/stage/chen_mo_idle.png` | `HubStage.operator_sheet`，6 帧。无需另加人物、雨幕或滤镜节点。 |
| `portrait` | `res://assets/art/yunling/stage/chen_mo_full.png` | 仓库 `Portrait`：`expand_mode = 1`、`stretch_mode = 5`（保持比例居中，避免裁头脚）、`texture_filter = 1`。 |

大厅以 1280 × 720 为基准。人物水平中心 620，鞋底 580；预留现有姓名与身份区。相对站位通过 `operator_center_x`、`operator_feet_y`、`operator_height_ratio` 微调。原画中街口灯位 (401,171)，檐下灯位 (194,68)，井架信号灯分别为 (274,77)、(375,77)。移动灯具时同步修改 `res://scenes/ui/hub_stage.gd` 中的光晕坐标。人物各帧时长 360、320、340、400、320、120 ms；改时长须同步 `BREATH_END` 和 `operator_fps`。鞋底最后不透明行 y=228，从 0 起计。

## 常规修图与导出

在 Aseprite 中编辑并保存源。大厅从以 `IN_` 开头的图层起，向上所有可见层的合成不透明度达到 128 即挡雨；室外层放在它之下。调整门洞、电话或台面后务必再导出，以更新遮罩。导出会重开源文件、按层合成、检查脚底及遮挡并逐像素比对 PNG，不写回源。若有意移动电话或重定鞋底，需要一并更新检查坐标。

项目根目录 PowerShell：

```powershell
$ase = 'D:/SoftWare/Aseprite/app/aseprite.exe'
& $ase -b --script tools/art/stage_export.lua | Out-String
& $ase -b --script-param check=1 --script tools/art/stage_export.lua | Out-String
```

第二条调用只读核验，成功均打印 `STAGE_EXPORT_OK`。不需要 Python、字体或联网。

## 从底稿重制

**不同于导出：重制会覆盖所选的分层源。** 先另存手改稿。使用 Python 3、Pillow、NumPy、OpenCV 及本机黑体、宋体。`stage_plates.py` 构造各景深遮罩、标牌透视与人物分件，`stage_build.lua` 在 Aseprite 中创建图层和 cel，补绘灯光、线缆、人物五官与动作；`stage_rain.py` 直接写 RGBA 压缩 cel，用同一个 Aseprite 导出脚本回读。`--only plates` 仅重制两景、题字和人物，`--only rain` 仅重制雨幕，省略参数即全部重制。

```powershell
python -B tools/art/stage_plates.py --build
& 'D:/SoftWare/Aseprite/app/aseprite.exe' -b --script tools/art/stage_export.lua | Out-String
```

## 场景核验

```powershell
$gd = 'D:/SoftWare/Godot/Godot_v4.7-stable_win64_console.exe'
& $gd --headless --path . --import
& $gd --headless --path . --quit
& $gd --headless --path . --script res://tools/art/stage_check.gd
& $gd --path . --audio-driver Dummy --rendering-method gl_compatibility --script res://tools/art/stage_check.gd -- --shots
```

核验脚本用真实开始按钮进入据点、检查雨幕前后顺序与角色脚底位置、切仓库再回首页。带 `--shots` 会覆盖 `.plates/` 中的两张核对图。图形模式走项目原有关停流程；脚本模式不启用正式档案。成功标志为 `STAGE_CHECK_OK`。