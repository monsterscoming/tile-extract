# 云岭 · 搪瓷面板

`porcelain.aseprite` 是唯一编辑源。120×72，按 24×24 分成五列三行；从底至顶为铁壳、搪瓷、折边、印记与高光。保存切片名不变，面板边距 6 px、按钮与页签边距 5 px、进度条边距 2 px；不要让磨损、铆钉跨过拉伸线。琥珀仅用于主动作和焦点，朱砂只作辅助印记。菜单颜色令牌在 `scenes/ui/pixel_ui.gd`，主题在 `assets/art/field_theme.tres`。

在根目录运行 `& 'D:/SoftWare/Aseprite/app/aseprite.exe' -b --script tools/art/enamel.lua`。源已存在时只导出 15 个切片并逐像素复读；仅对没有源文件的新目录进行建源。不要对本套素材执行旧 UI 皮肤生成脚本。
