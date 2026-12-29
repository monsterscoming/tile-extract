# 云岭矿区 · 值班仪表

`shift.aseprite` 是 128×64 的 RGBA 图版，每格 16×16，按 8 列、4 行自左向右读取。每格有命名切片，边缘透明，在战斗界面按最近邻 2 倍绘制。`shift.png` 是第 1 帧可见层的原尺寸合成，不含字、数值、键名和底板。四层从下至上分别为黑铁压边、蓝灰搪瓷底、印泥和黄铜、左上反光。每个图形在格内预留一圈空白；雨线、雾带、日光、箭头等离散笔画为有意设计。

| 行 | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | clock | player | danger | extract | lock | task | check | map |
| 1 | bag | menu | search | talk | visit | collect | aim | parry |
| 2 | clear | rain | fog | heat | cold | drag | dodge | energy |
| 3 | blue | orange | purple | empty | return | wait | step | pin |

常规改图直接在 Aseprite 编辑对应图层，保持切片顺序及图版尺寸。保存源文件后在项目根目录用 PowerShell 重新导出：

```powershell
$dir = Join-Path $PWD 'assets/art/yunling/hud'
& 'D:/SoftWare/Aseprite/app/aseprite.exe' -b "$dir/shift.aseprite" --save-as "$dir/shift.png"
```

仅在需要从行稿重新生成时运行下式，会重建同名分层源并逐像素比对回读的 PNG；有手绘修订时改用其他输出目录。

```powershell
& 'D:/SoftWare/Aseprite/app/aseprite.exe' -b --script-param "out=$dir" --script tools/art/hud_icons.lua
```
