# 云岭矿区 · 1993 夜班随身物件

`inventory.aseprite` 是唯一分层主源，256×160 RGBA，单帧。38 个命名切片各自导出为同名 32×32 PNG。五个主层从底至顶为煤黑剪影、固有色、接缝与硬件、布标与印漆、雨光。所有形状与像素行在本项目库存脚本内原创绘制，不依赖外部素材。冷铁和靛蓝帆布在左上受光，黄铜和织标用琥珀色，朱砂漆区分警示。留出透明边，不画品质边框、物品名和数量；格底 `cell` 单独铺满。

## 切片表

左上为原点，每格 32 像素。第 4 行末两格保留透明，不输出文件。

| 行 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | gear | bolt | spring | drill_bit | fuse | copper_wire | tape | cloth |
| 2 | old_battery | ration | medkit | cryo_vial | ignite_vial | smoke_pod | molotov | ap_mag |
| 3 | scope_lens | tactical_grip | afterimage_chip | saw_disk | precision_disk | vault_ext | black_floppy | kings_crown |
| 4 | kit_blue | kit_orange | kit_purple | kit_plate | kit_coil | kit_dash | 留空 | 留空 |
| 5 | kit_resonance | kit_flow | kit_reverse | big_pack | kit_pack_light | kit_pack_std | kit_pack_heavy | cell |

`field.tres` 绑定 25 件战利品、12 件配发装备与格底。`big_pack` 是带铺盖卷的旧矿工大背包，`ration` 是搪瓷饭盒，`black_floppy` 是贴着 93 年标签的软盘阵列。三档背包对应 `kit_pack_light`、`kit_pack_std`、`kit_pack_heavy`。`ItemIcons.texture()` 优先读同一套切片，仅缺图时查旧目录。

## 手工修改与导出

直接编辑源文件，保留画布、单帧、切片名称与坐标。五个原有主层均需可见、100% 不透明；可加细节层。使用铅笔硬边，保存源文件后在项目根目录运行 PowerShell：

```powershell
$ase = 'D:/SoftWare/Aseprite/app/aseprite.exe'
& $ase -b --script-param mode=export --script tools/art/inventory.lua | Out-String
```

`export` 从磁盘打开源，先检查所有层和切片，检查通过后仅写 38 张 PNG，再逐像素回读。不会执行生成笔稿、覆盖分层源或更新资源绑定。只核对现有 PNG 与源是否一致时省略参数：

```powershell
& $ase -b --script tools/art/inventory.lua | Out-String
```

以控制台 `INVENTORY ... OK` 为成功标志。`mode=build` 仅用于从笔稿重建，默认拒绝覆盖已有源。只有已另存人工修订并明确要重置整张源时，才同时传 `--script-param mode=build --script-param replace=ORIGINAL`。库存专用色板及笔刷见 `tools/art/inventory_paint.lua`，零件、物资和装备分别在 `inventory_parts.lua`、`inventory_supplies.lua`、`inventory_equipment.lua`。

## 定向核验

项目已有 Godot 类缓存时，以下命令按战利品和装备数据表核验原始 PNG、格底、边距、重复图、35 个资源 ID 与属性对应及夜景引用，不需要导入新 PNG：

```powershell
godot --headless --path . --script res://tests/test_inventory_art.gd -- --raw
```

完成工程资源导入后，去掉 `-- --raw` 可额外检查实际加载的 `FieldArt` 和每个已绑定的 `Texture2D`。这两个模式均不运行全量门禁。
