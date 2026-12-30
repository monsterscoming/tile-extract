# ARCHITECTURE.md — 架构与开发入口

> **开工前先读这份，人和 AI 都一样。** 它回答三件事：系统怎么组织、我的需求落在哪、什么绝对不能做。
>
> 本文是**索引 + 决策 + 红线**，不复制规则细节。规则的权威正文在下面「文档地图」列出的文件里；
> 如果本文与权威正文冲突，**以权威正文为准，并回来修正本文的索引**。

---

## 0. 三分钟看懂

```text
                    ┌──────────── 表现层（场景脚本）────────────┐
   输入 / UI 事件 ──▶│ GxControllerNode / GxController           │
                    │ 只能：get_model·get_system / bind /         │
                    │       register_event / send_command·query   │
                    └──────┬──────────────────────────┬──────────┘
                           │ send_command              │ send_query
                           ▼                          ▼
                    ┌─────────────┐            ┌─────────────┐
                    │  GxCommand  │            │  GxQuery    │
                    │ 唯一写入路径 │            │ 只读，算答案 │
                    └──────┬──────┘            └─────────────┘
                           │ 改状态 / send_event
          ┌────────────────┼─────────────────┐
          ▼                ▼                 ▼
   ┌───────────┐    ┌────────────┐   ┌──────────────┐
   │ GxModel   │    │ GxSystem   │   │ GxUtility    │
   │ 状态唯一源 │    │ 跨场景规则 │   │ 文件/SDK 封装│
   │ Bindable  │    │ 订阅事件   │   │ 不碰架构成员 │
   └─────┬─────┘    └────────────┘   └──────────────┘
         │ value_changed / 类型化架构 Event
         └──────────────▶ bind 的 UI、订阅的 System 同步收到
```

**三条铁律**（后面所有规则都是它们的展开）：

1. **状态只有一个来源**：`GxModel`；改状态只有一条路径：`send_command()`。
2. **业务状态变化走类型化架构 Event**；`EventBus` 只用于跨 autoload 的轻量通知。
3. **架构不是 autoload**：`GameArchitecture.get_instance()` 是静态单例，表现层只能经
   `GxController` / `GxControllerNode` 接触它。

**关键对象**

| 对象 | 位置 | 职责 |
|---|---|---|
| `GameArchitecture` | `core/game_architecture.gd` | 唯一实例；`_on_register()` 注册本项目 Model / System / Utility |
| `GxArchitecture` | `addons/gd-common/architecture/` | 分层基类、IOC 容器、写入作用域、类型化事件系统 |
| `GameFlow` | `core/game_flow.gd` | 唯一项目 autoload；流程状态机、换场景、阶段判定 |
| 4 个基础设施 autoload | `project.godot` | `EventBus` `SaveSystem` `AudioManager` `UIManager`（来自 gd-common） |
| `GxWriteGuard` | 共享库 | debug 期报告越权写入；只报告、不阻断，release 跳过 |

---

## 1. 需求 → 落点决策表

**先在这张表里找到你的需求类型，再去对应的权威文档看细节。** 找不到时看第 4 节，不要自行发明。

| 你的需求 | 落点 | 基类 / 关键 API | 必须补的验证 |
|---|---|---|---|
| 加一个状态字段（血量、金币、解锁标记） | `core/models/` | `GxModel` + `GxBindableProperty` | 项目层：字段读写 + `to_save_data()` |
| 拆新 Model 还是给现有 Model 加字段 | **规则未覆盖 → 走第 4 节** | — | — |
| 加一条跨场景规则（计分、成就、商店、昼夜） | `core/systems/` | `GxSystem`，订阅事件 | 项目层：规则输入/边界 |
| 加一类生物群落 / 中立者（数据表） | `core/data/biome_catalog.gd`、`core/data/neutral_catalog.gd` | `@tool class_name` 静态数据表 + 查询函数 | 项目层：`tests/test_biome_npc.gd` |
| 中立者的状态与规则（交易 / 激怒呼援 / 冷静 / 逃跑） | `core/models/battle_model.gd`（`_neutrals` 读写 API）、`core/systems/battle_system.gd`（`provoke_pack` / `tick_neutral_tempers` / `check_neutral_flee`）、`core/commands/trade_neutral_command.gd` | `BattleModel` 中立者 API + `BattleSystem` 规则 + `GxCommand` | 项目层：`tests/test_biome_npc.gd` |
| 关卡要摆群落绑定或中立者点位 | `core/data/*.tres` 的 `region_biomes` / `points`；`RaidRoom.problem()` 校验；关卡编辑器「拾荒客」画笔 | `RaidRoom.biome_at()` / `RaidRoom.definition()["neutrals"]` / `RoomLibrary` 可选读写 | 项目层：三图校验断言（`test_biome_npc.gd`） |
| 加一种场上回合道具 / 改加时数值（v0.9 延时罐） | `core/data/pickup_catalog.gd`（`PICKUPS` 数据表）；摆放与拾取在 `core/models/battle_model.gd`（`pickups` / `pickup_rng` / `configure_raid._place_turn_pickups` / `set_player_pos` 踩格即拾取）；日志在 `move_player_command.gd` 与 `resolve_enemy_action_command.gd`（借步） | `PickupCatalog.pickup/turns_of/pickup_text`、`BattleModel.pickup_at/has_pickup_at/pickup_count/get_pickups` | 项目层：`tests/test_turn_pickup.gd` |
| 关卡要配随机回合道具数量 / 候选空地规则 | `RaidRoom.turn_pickups`（0–12）+ `RaidRoom.pickup_candidates()` + `problem()` 校验；工作台工具栏「延时罐」；`RoomLibrary` 可选读写该字段 | `RaidRoom.pickup_candidates()`、`RoomLibrary.read/store` | 项目层：`tests/test_turn_pickup.gd`（候选格排除 / 数量边界 / 存档往返） |
| 撞障碍物（墙 / 死亡宝箱 / 中立者 / 界外）时原地转向 | `core/commands/move_player_command.gd`（`not is_free_cell` 分支只 `set_facing(_dir)`，不耗回合）；`ATTACK` 撞敌转向在 `attack_command.gd` | `MovePlayerCommand` | 项目层：`tests/test_battle_logic.gd`（撞墙 / 宝箱 / 界外）+ `tests/test_biome_npc.gd`（朝中立者转向） |
| 加一种特殊地形 / 改地形效果（v1.0 水域 `~` / 沼泽 `%` / 岩浆 `L`；v1.3 水改不可走 + 冰 `ice` / 蒸汽 `steam` / 着火 `fire`） | `core/data/terrain_catalog.gd`（`TERRAINS` 数据表 + `blocks_walk / turns_of / expire_of / transform / is_element_tool` + `ELEMENT_RANGE / ICE_TURNS / STEAM_TURNS / FIRE_TURNS / FIRE_DAMAGE`）；地形字符解析在 `BattleSystem.build_tiles`；规则在 `BattleModel.add_terrain / set_terrain / terrain_turns_at / consume_fresh_terrain`（岩浆登记墙；动态地形记 `_terrain_turns` / `_fresh_terrain`，进主图快照）、`BattleSystem.is_free_cell / is_free_for_enemy`（`blocks_walk`）、`BattleModel.set_player_pos`（沼泽挂滞重）、`settle_gravity`（滑落跳过地形）、`BattleSystem.tick_terrain`（挂在 `AdvanceRaidCommand` 的 `tick_statuses()` 之后：着火灼烧 / 计时递减 / 到期转换） | `TerrainCatalog.by_glyph/blocks/blocks_walk/transform/turns_of`、`BattleModel.terrain_at/is_water/is_swamp/is_lava/get_terrain_cells/get_terrain_turns`、`BattleSystem.tick_terrain` | 项目层：`tests/test_terrain.gd` + `tests/test_elements_weather.gd` |
| 元素道具 / 远程选格施放（v1.3 冷凝罐 / 燃素罐） | 数据 `LootCatalog.ITEMS`（`cryo_vial` / `ignite_vial` / `smoke_pod` / `medkit`）+ `UseConsumableCommand.EFFECTS`（`element` / `smoke` / `heal`）+ `UseConsumableCommand(slot, target)`（选格类缺 target / 非法目标 → 不扣物品不耗回合；`smoke` 3×3 敌人 `sleep` 2 回合，`_intent_for` 见 sleep 只 wait、`ResolveEnemyActionCommand` 递减、`damage_enemy` 打醒）；规则 `BattleSystem.element_range / element_valid / element_targets / apply_element`（射程 6、Bresenham 投掷线被墙 / 岩浆 / 宝箱挡、`TerrainCatalog.transform`、不烧污染 / 传送门 / 撤离点 / 副本入口）；表现 `scenes/battle.gd`（`_targeting / _begin_targeting / _move_target_cursor / _confirm_targeting / _cancel_targeting / _use_slot / _handle_target_mouse / _mouse_cell`，`_input` 选格屏蔽一切其它输入）+ `scenes/ui/battle_board_view.gd`（`set_targeting` / `_draw_targeting` / 冰汽火 `_paint_terrain` + 剩余拍数数字） | `UseConsumableCommand.EFFECTS`、`BattleSystem.element_valid`、`BattleSystem.apply_element`、`BattleBoardView.set_targeting` | 项目层：`tests/test_elements_weather.gd`（含真实 `battle.tscn` 选格按键与取消） |
| 天气（v1.3 整局固定、只改数值） | 数据 `core/data/weather_catalog.gd`（`WEATHERS` / `duration_mod / range_mod / sight_radius / sanitize`）；关卡 `RaidRoom.weather`（`@export_enum` + `problem()` 校验）+ `RoomLibrary` 可选读写（旧档缺省 clear）；模型 `BattleModel.weather`（`configure_raid / configure_sub_room` 读取、`_refresh_weather_sight()` 设 `sight_radius`（雾 4）/ `reveal_radius` 仍 9、`known()` 雾天只可见周围一圈、进主图快照）；系统 `BattleSystem.element_turns / element_range` 叠天气修正 + `_intent_for` 雾天圈外敌人 wait；表现 `battle.gd`（HUD 区域行天气名 / 开局横幅一句话）+ `battle_board_view.gd`（`_draw` 雾天圈外雾幕 + `_draw_weather` 雨 / 高温 / 严寒叠层）；任务 `FinishRaidCommand` `metrics["weather"]` + `OperationsSystem._finished` 对 `metric=="weather"` 匹配 → `OperationsCatalog.TASKS.weather_watch` | `WeatherCatalog.IDS / duration_mod / range_mod / sight_radius`、`BattleModel.weather / sight_radius` | 项目层：`tests/test_weather.gd`（内置图 basin fog / tidal rain 与可见半径、雾天 `known()` 边界与圈外意图 wait、拍数 / 射程修正、`weather_watch` 晴天不推进 / 雾天推进）+ `tests/test_exploration.gd`（探索记忆用晴朗副本） |
| 加嵌套副本入口 / 子关卡（v1.0 独立限时副本） | `RaidRoom.sub_portals` + `problem()` 校验 + `RoomLibrary.load_path`；进出命令 `core/commands/enter_sub_room_command.gd` / `exit_sub_room_command.gd`；主图快照 `BattleModel.capture_raid_snapshot/restore_raid_snapshot` + `configure_sub_room` + `carry_player_state/prune_loadout`；容器快照 `LootModel.capture/restore_raid_snapshot`；子关卡资源 `core/data/sunk_hold.tres` | `BattleModel.sub_portal_target/in_sub_room/sub_return_state`、`EnterSubRoomCommand`、`ExitSubRoomCommand` | 项目层：`tests/test_subroom.gd` |
| 改设施等级显示 / 任务与设施命名（v1.0 颜色等级 + 去三角洲化） | `core/data/operations_catalog.gd`（`TASKS.department`、`FACILITIES.title/code`、`RANKS` + `rank_key/rank_name/rank_color`）；视图 `scenes/ui/operations_panel.gd`、`scenes/main.gd`、`scenes/main.tscn` | `OperationsCatalog.rank_name(level)` / `rank_color(level)` | 项目层：`tests/test_operations.gd`（含真实鼠标点击页签回归） |
| 改主角血条 / 能量条样式（v1.0 与小兵同款数字像素牌） | `scenes/ui/pixel_ui.gd`（`draw_player_plate`；旧的 `draw_hp_plate/draw_energy_plate/VitalBar` 已删）；绘制入口 `scenes/ui/battle_board_view.gd::_draw_player_status` | `PixelUI.draw_player_plate(canvas, origin, unit, x, y, value, max_value, pal, text, blink_phase)` | 手动 F5 + 项目层 `test_visual_style` |
| 撤离自动读条 / 特殊撤离点条件（v1.1） | 表现层计时器 `scenes/battle.gd`（`_on_extract_tick` / `_sync_extract_timer`，节点 `battle.tscn::ExtractTimer` 0.45s，同宝箱搜索）；条件数据 `core/data/exit_catalog.gd`、`RaidRoom.exit_conditions` + `problem()` 校验 + `RoomLibrary` 读写；模型 `BattleModel.exit_conditions` / `flags`（`set_flag/has_flag`，进快照）；规则 `BattleSystem.exit_unmet/exit_is_open/pay_exit_cost`；门禁在 `AdvanceRaidCommand`（extract 需 `exit_is_open`）与 `FinishRaidCommand`（成功需开放并扣信用）；HUD/棋盘锁标记在 `battle.gd::_refresh_hud_extract` / `battle_board_view.exit_blocked` | `ExitCatalog`、`BattleModel.set_flag`、`BattleSystem.exit_is_open` | 项目层：`tests/test_exit.gd` + `tests/test_field_flow.gd`（真实场景自动读条撤离） |
| 保险箱（v1.2，2/4/6/9 格、死亡保留、工坊「保险库」升级） | 数据 `core/data/vault_catalog.gd`（`SIZES` / `size_of` / `cells_of` / `name_of`）；模型 `core/models/vault_model.gd`（`extends GridModel`，`apply_level` 改尺寸并 bump；已在 `GameArchitecture` 注册）；命令 `core/commands/vault_move_command.gd`（背包 / 仓库 ↔ 保险箱，复用 `InventorySystem.plan_drop_between`）；设施 `OperationsCatalog.FACILITIES["vault"]` + `OperationsCommand` 升级同步 `VaultModel.apply_level`；结算 `FinishRaidCommand` 报告 `vault_names` / `vault_value`（失败清理只遍历背包）；大厅仓库页 `%VaultGrid` / `%VaultSummary`（`scenes/main.gd`）；局内网格在 `InventoryPanel` | `VaultCatalog`、`VaultModel.apply_level`、`VaultMoveCommand`、`OperationsCatalog.effect("vault", level)` | 项目层：`tests/test_vault.gd` |
| 局内背包（Tab）与换装（v1.2） | 装备四槽 `FieldKit.SLOTS` / `PACK_SIZES` / `DEFAULT_PACK` / `GEAR[3]`；`RigModel.PORTS` + `PACK_PORT` + `current_pack()`；`BackpackModel.apply_pack`；`BattleModel.set_kit_slot`（`kit` 仍 `Vector3i`）；`core/commands/gear_swap_command.gd`（局内换装：1 回合 / win 阶段 0 回合 / 换背包先 `plan_repack` / 不允许卸下）；`core/commands/rig_command.gd`（初始配发 10 件、大厅换背包旧背架回来源格）；`core/systems/inventory_system.gd`（`repack_all` 返回 `{ok, placements}`、`plan_repack`）；装备掉率 `LootCatalog.CONTAINERS.gear_chance` + `LootCatalog.gear_pool()` + `LootSystem.roll_def_ids` 替换一件；表现 `scenes/ui/inventory_panel.gd/.tscn` + `scenes/battle.gd`（`Tab` 开关、与宝箱 / 地图 / 暂停 / 对话互斥、停表）；设置 `SettingsModel.KEYS["背包"] = KEY_TAB`、`allowed()` 扩 `KEY_TAB` | `GearSwapCommand`、`RigCommand`、`BackpackModel.apply_pack`、`FieldKit.pack_size` | 项目层：`tests/test_gear_swap.gd` + `tests/test_loot_inventory.gd`（标准背囊 6×4 锁死 + 6×3 / 6×5 断言） |
| 电影化对话与交付型委托（v1.2） | 数据 `core/data/dialogue_catalog.gd`（`DIALOGUES["scavenger"]`：条件 `item/task/task_status/flag/stock/read`，动作 `goto/end/trade/deliver/accept_task/set_flag/give`）；模型 `core/models/dialogue_model.gd`（`active/npc_id/dialog_id/node_id/read/revision`，已注册）；系统 `core/systems/dialogue_system.gd`（`dialogue_for/trade_left/start_node/node_text/conditions_ok/option_available/options_for/find_option`，`TONE_NEW/READ/NORMAL`）；命令 `open_dialogue_command.gd` / `choose_dialogue_command.gd` / `close_dialogue_command.gd`（`deliver` 扣 1 件、完成委托、发奖励；`trade` 关对话后发 `TradeNeutralCommand`）；交付型委托 `OperationsCatalog.TASKS.archive`（`metric: "deliver"`，`OperationsSystem._finished` 天然不累加）；表现 `scenes/ui/dialogue_layer.gd/.tscn`（`BAR_RATIO=0.10` 黑边、`TWEEN_IN/OUT`、`TYPE_SPEED`、`LOCK_TIME`、打字机 / 选项 / `handle_key` / `click_option`）+ `scenes/battle.gd`（`F` 打开对话、`_dialogue_open` 互斥与停表、`_refresh_dialogue_ui`） | `DialogueCatalog`、`DialogueSystem`、`OpenDialogueCommand` / `ChooseDialogueCommand` / `CloseDialogueCommand`、`DialogueLayer` | 项目层：`tests/test_dialogue.gd`（含真实 `battle.tscn` 场景按键） |
| 1993 中国矿区电话系统 / 解忧留白叙事 / 电话接主线与开放式过场（v1.5） | 世界观 1993 云岭矿区、主角陈默；15 张数值表已同步 Notion v1.5，电话剧本本地维护；数据 `core/data/phone_catalog.gd`（7 常驻联系人 + 14 个四拍剧本含 `beat`/`value_shift`、主线 `MAIN_CALL_ORDER`、终局 `FINAL_CALL_ID`）；模型 `core/models/phone_model.gd`（已注册，`eased_regrets`）；规则 `core/systems/phone_system.gd`（条件代价、`accept_task`/`open_call` 校验、马站长 `foreman_checkin` 伪剧本、终局→主线→日常选号）；命令 `Trigger / Answer / OpenPhoneDirectory / ChoosePhoneOption / ClosePhone`（**全部 0 回合**，动作 `accept_task` 调原 `OperationsCommand` 走电话接主线，`close` 暂缓不锁死）；视图 `scenes/ui/phone_layer.tscn` + `.gd`（左侧滑入邮电话务台风、Space 只展开全文）+ `phone_portrait.gd` + **开放式过场** `scenes/ui/ending_overlay.tscn` + `.gd` 与 `core/events/open_ending_requested_event.gd`（挂断终局→镜头字幕→「日子接着过」回大厅，不解决主角遗憾、不弹通关结算）；大厅 `PawnshopView` 转盘电话物件（顶栏不放按钮）+ 委托板主线「由大厅电话接取」（与撤离指标双轨）；叙事规范见 `docs/design/salvation_narrative_design.md` | `PhoneCatalog`、`PhoneSystem`、`PhoneModel`、5 个电话命令、`PhoneLayer`、`EndingOverlay` | 项目层：`tests/test_phone.gd`（四拍 + 留白/年代禁词 + 电话接主线双轨 + 终局过场 + 0 回合双场景） |
| 局内顶部 Toast 提示（v1.3） | `scenes/ui/battle_toast.gd`（`class_name BattleToast extends Control`，纯视图：`show_message(text, color)` / `clear_messages()` / `active_texts()`，屏幕中上方堆叠绘制 + 自动淡入淡出）+ `scenes/battle.gd`（`_toast` 实例挂 `Root` 最上层；`_inv_notice` 属性 setter 把任何非空赋值转发 `_show_battle_toast`；`_start_raid` 清空；`InventoryPanel.refresh` 去掉内联 `notice` 参数与 `%InvNotice` 节点） | `BattleToast.show_message`、`BattleToast.active_texts` | 项目层：`tests/test_elements_weather.gd`（场景用例断言顶部 Toast 文本与面板无 `%InvNotice`） |
| 局内快捷补给栏装卸（v1.3） | 模型 `core/models/battle_model.gd`：`LOADOUT_SLOTS = 4`（固定槽位，空槽 `{}`）、`loadout_slots() / get_loadout()`（紧凑）、`assign_loadout_slot / clear_loadout_slot / remove_loadout_slot`（只清该槽不左移）/ `remove_loadout_by_uid / prune_loadout`；命令 `core/commands/set_loadout_slot_command.gd`（`slot, uid`；`uid = -1` 清空；仅接受 `tag == "消耗品"`；0 回合）；表现 `scenes/ui/quick_bar.gd`（`slot_clicked` 信号、`slot_at`、`set_drop_hover` 拖拽悬停金框、空槽占位）+ `scenes/inventory_panel`/`battle.gd`（`_try_quickbar_drop` 拖放落点、`_on_quick_slot_clicked` 点击移出、`_quick_equip_or_remove` 双击装卸、`_quickbar_slot_at`、`_quickbar_items` 按槽位过滤） | `SetLoadoutSlotCommand`、`BattleModel.loadout_slots / assign_loadout_slot / clear_loadout_slot`、`QuickBar.slot_at / set_drop_hover` | 项目层：`tests/test_elements_weather.gd`（`_test_loadout_slot_command` + 真实场景 Tab 面板点击移出 / 双击装回） |
| 世界内交互统一为 `F` / `Tab` 只开背包（v1.2） | `core/models/settings_model.gd`（`KEYS["交互"] = KEY_F` 原「搜索」改名、`KEYS["背包"] = KEY_TAB`、`allowed()` 含 `KEY_TAB`）；`scenes/battle.gd` 输入分流（`F`：宝箱开关 / 切相邻箱 / 副本入口与返回 / 对话；`Tab`：局内背包面板）；`scenes/ui/settings_panel.gd` 键位表随 `KEYS` 自动生成；表现文案 `NextBox` →「F 切换箱子」、HUD `_neutral_prompt` →「F 交谈」 | `SettingsModel.KEYS` / `key_name("交互")` / `key_name("背包")` | 项目层：`tests/test_menu_flow.gd`（键位表断言）+ `tests/test_field_flow.gd` / `tests/test_dialogue.gd`（真实按键） |
| 玩家操作要改状态（`+分`、购买、拾取） | `core/commands/` | `GxCommand._on_execute()` | 项目层：状态确实变了 |
| 只要一个答案（够不够钱、汇总、排行） | `core/queries/` | `GxQuery`，只读 | 项目层：算得对、无副作用 |
| 状态变了要通知别人 | `core/events/` | `GxEvent` 子类，字段承载载荷 | 项目层：生产者/消费者对得上 |
| 界面跟着状态变 | `scenes/` 同目录脚本 | `GxControllerNode` + `bind()` | 手动 F5 + 项目层断言 |
| 读档后重建界面 | 表现层订阅 `GameLoadedEvent` | `PlayerModel.notify_all()` | 项目层：不漏显示 |
| 改存档字段 | `core/models/` + `SaveUtility._migrate()` | key 是契约，version 加一 | 项目层：旧档能读、默认值生效 |
| 加音效 / BGM | `core/utilities/` 新建映射（骨架未内置） | `AudioManager` 收 `AudioStream`，见 `agent.md` 4.5 | 手动听 |
| 改当铺大厅与标题画面 | `scenes/main.tscn`、`pawnshop_view.gd`、`shop_hotspot.gd`、`start.tscn`、`title_stage.gd`；规则 `docs/design/pawnshop_lobby.md` | 纯视图读数据、发意图；固定柜台坐标与物件命中 | `test_pawnshop`、`test_operations`、`test_phone`、`test_field_flow`；`capture_pawnshop.gd` 图形检查 |
| 柜台双向交易与台面摆货 | `CustomerCatalog`、`CounterModel`、`CounterSystem`、`CounterTradeCommand`、`ServeCustomerCommand`；注册在 `GameArchitecture`；规则 `docs/design/pawnshop_lobby.md` | 台面 / 货架 / 仓库 / 背包 / 保险箱复用网格规则；大厅柜台只展示独立货架；货柜打开后仓库竖栏可与货架互搬；交易草稿隔离、确认后原子提交、旧票拒绝 | `tests/test_counter_trade.gd`、`tests/test_pawnshop.gd` |
| 货架（独立于仓库的额外储存） | 模型 `core/models/shelf_model.gd`（`extends GridModel`，固定 16×5；已在 `GameArchitecture` 注册）；命令 `core/commands/shelf_move_command.gd`（货架 ↔ 仓库 / 背包 / 保险箱）；大厅 `PawnshopView` 只摆货架；货柜 B 右侧滑出 `%CabinetStashGrid`；完整仓库页从行动准备进入，不叠货架；存档键 `shelf`，v1 缺键迁移为空架 | `ShelfModel`、`ShelfMoveCommand` | 项目层：`tests/test_shelf.gd`、`tests/test_profile.gd` |
| 加 UI 面板 / 层级 | `scenes/ui/` | `UIManager.push_panel()` / `set_layer()` | 共享库 `test_ui_manager` |
| 加画面风格 / 后处理 | `visual/`（管线 `core/` + 风格 `styles/`） | 换 `style_profile.gd` 的 Profile 资源，组件不写死风格 | 项目层 `test_visual_style` |
| 加流程阶段、换场景、改解锁阈值 | `core/game_flow.gd` | `PHASE_SCENES` `PLAY_UNLOCK_SCORE` `should_enter_play()` | 项目层：纯函数 + 读档判定 |
| 跨 autoload 打招呼（过场、调试开关） | `EventBus` | `StringName` 键 | — |
| 包文件、网络、平台 SDK | `core/utilities/` | `GxUtility`，只做自己的事 | 项目层：Fake 替身 |
| 复用对象池 / 数值工具 | 共享库现成组件 | `GxObjectPool` / `GxMath`，见共享库 `README.md` | 共享库已有套件 |
| 通用能力想上移共享库 | 先满足三次法则 | 见 `agent.md` 第 5 节 | 共享库对应套件 |
| 多槽位存档 / 配置表 / 性能预算 | **规则未覆盖 → 走第 4 节** | — | — |
| 两个规则冲突、谁先执行 | **规则未覆盖 → 走第 4 节** | — | — |

> 注：表中 `PlayerModel` / `ScoreChangedEvent` / `GameLoadedEvent` 等为模板示例名，本项目已删除示例，规则本身不变。

**每一步都别忘了注册**：新增 Model / System / Utility 必须在
`GameArchitecture._on_register()` 加一行，否则 `get_model()` 返回 `null`。这是最常漏的一步。

分层权限的完整表（哪层能调什么）在 `addons/gd-common/agent.md` 3.2，
写任何一层之前先确认自己没越权。

---

## 2. 红线：以下行为一律视为错误

这些是**不可协商**的约束。AI 助手不得以「更简洁」「更方便」「先跑通」为由绕过。

| # | 禁止 | 理由 / 检测 |
|---|---|---|
| R1 | 表现层直接 `set_value()` / `set_value_silent()` 改 Model | `GxWriteGuard` debug 期报告；状态变更走 Command |
| R2 | 新增第 6 个 autoload | `agent.md` 4.2；能用 Model / System 解决就不做 autoload |
| R3 | 把玩法逻辑、关卡、角色、资源路径写进 `addons/gd-common/` | 该项目层，共享层不假设项目结构 |
| R4 | 在 `Model / System / Command / Query` 里用 `EventBus` | `agent.md` 4.6；架构层不该知道 autoload |
| R5 | 把流程规则塞进场景脚本（`GameFlow.go()` / `current_phase()`） | `tests/test_project_core.gd` 有文本断言盯着 |
| R6 | 读档时发增量事件（模板示例叫 `ScoreChangedEvent`） | 会触发自动写回，读档只发 `GameLoadedEvent` 这类"读档完成"事实 |
| R7 | 改存档 key 却不补 `_migrate()` 默认值、不把 version 加一 | 破坏旧存档 |
| R8 | 放宽 `test_architecture.gd` 的 `has_method()` 断言表 | 它是分层权限的唯一硬锁 |
| R9 | 为了让测试变绿而关掉写守卫、删断言、放宽门禁脚本 | 门禁是最后一道防线 |
| R10 | 跳过 `--import` 直接跑 `--quit` | 全新 clone 无类缓存，必报 `Could not find base class` |
| R11 | 使用 4.5+ 语法 / 手改 `config/features` | 版本下限 4.4，见 `agent.md` 6 |
| R12 | 给 `GxSystem` 加节点引用、`get_tree()`、`Control` | 碰了它就是表现层 |
| R13 | 给 `GxQuery` 加写状态或发事件 | Query 只读 |
| R14 | 未经第 4 节流程，自行新增层级 / 机制 / 抽象 / 设计模式 | **AI 发散的主要来源** |

**已知护栏边界**（不是许可，是如实说明）：`send_event()` 统一同步派发，System 与表现层回调
共用同一写入作用域，因此表现层在事件回调里写 Model **不会**被写守卫报告；release 构建完全
跳过检查。别把「没收到 warning」当成「这样做没问题」。

---

## 3. 标准开发流程

```text
1. 读本文第 1 节，确定需求落点 ── 找不到 → 走第 4 节，不要开始写代码
2. 读对应权威文档（见第 5 节文档地图）与「加一个新功能」示例（README.md）
3. 按层实现；表现层只用四件事（见本文 0 节）
4. 在第 1 节表格的「必须补的验证」列对应位置补断言
5. 跑门禁：bash scripts/verify.sh（Godot 不在 PATH 时设 GODOT；Windows 见 README 验证章节）
6. CI 会在 main 分支 push / PR / 手动触发时复验同一脚本
```

门禁把通过标准固化为可执行检查：`--import` → `--quit`（0 ERROR / 0 泄漏）→
所有 `test_*.gd` 套件打印 `all passed`（项目层套件另需 0 泄漏）。
**套件从磁盘自动发现**，新增测试自动纳入门禁。

提交前手动跑到全绿，不要把「CI 会跑」当成本地不跑的理由。

---

## 4. 规则没覆盖时怎么办（防发散升级路径）

这是本文最重要的一节。遇到第 1 节表里没有的需求、或表内两条规则冲突时：

1. **停下来，不要自行发挥。** 不新增层级、不新增机制、不引入新抽象、不「临时」破例。
2. 按**最接近**的落点归类，写出你准备怎么做、依据是哪条现有规则。
3. **向项目维护者确认**（或在 PR 描述里明确提出「需要新增一条规则」）。
4. 确认后按顺序落地，缺一不可：
   - 在对应的**权威文档**补规则正文；
   - 回到本文第 1 节补一行决策（本文只加索引，不复制正文）；
   - 补一条能锁死该行为的断言 / 测试；
   - 跑 `bash scripts/verify.sh` 全绿。
5. 只在一个项目里出现过的能力**不要**顺手上移共享库（三次法则：`agent.md` 5）。

> **给 AI 助手**：不确定就问，不要为了让代码「看起来合理」而扩展架构。
> 改测试去迁就实现、重构分层、绕过红线，都比留下一个待确认的问题更糟。

---

## 5. 文档地图（改规则去哪一份）

**只有一份是权威正文，别在四处重复写同一条规则。**

| 文件 | 权威范围 | 什么时候读 |
|---|---|---|
| **`ARCHITECTURE.md`（本文）** | 架构组织、需求落点索引、红线、开发流程 | **每次开工，第一个读** |
| `agent.md` | 项目层约定：目录放置、标准动作、4.1–4.9 专属条款、提交纪律 | 写代码前 |
| `docs/NAMING.md` | 项目级命名规范：各层类后缀、内容 ID / 存档键契约、场景节点、美术音频资源、测试与文档命名、禁止清单与现状偏差 | 起新文件 / 加新内容 ID / 改存档字段 / 新增资源时 |
| `addons/gd-common/agent.md` | 通用规则：Godot 官方规范、分层权限表 3.2、命名、通信方式、三次法则、测试与版本基线 | 写共享库或查权限时 |
| `README.md` | 怎么跑起来、目录树、「加一个新功能」7 步示例、验证命令 | 首次 clone / 找示例时 |
| `docs/design/salvation_narrative_design.md` | 1993 中国矿区「拯救 / 解忧」权威叙事总纲：已拍板铁律（遗憾不明写只暗示亲人、开放结局生活继续、双轨与电话接主线、数值表已同步 Notion v1.5）、起承转合 / Beat、14 个剧本总表与过场分镜 | 写电话剧本、改主线叙事、调大厅/通话/过场界面时 |
| `visual/README.md` | 画面风格模块用法、两种接法、新增风格步骤、演示与预览 | 加/换画面风格时 |
| `addons/gd-common/README.md` | 共享库对外 API 清单（含 `GxWriteGuard`） | 查共享库接口时 |

改规则时：改权威正文 + 更新本文索引 + 补断言 + 跑门禁。
**不要**把同一段说明复制到多份文档里——一处改、其余没跟上是规则漂移的主要来源。

---

## 6. 现状与已知边界

- 验证基线：**Godot 4.7 stable** 实跑通过；4.4 / 4.5 / 4.6 矩阵复测未完成。
- 门禁：`scripts/verify.sh` + `.github/workflows/verify.yml`（main 分支 push / PR / 手动触发）。
- 已知例外（不是回归）：`test_audio_manager` 的 headless dummy 音频驱动泄漏、
  `test_architecture` 故意触发的两条写守卫 warning、测试故意走错误分支产生的 `ERROR:` 行。
- 一致性强度：**强约定 + 弱强制**。护栏只报告不阻断，release 不检查，规则靠本文、
  权威文档与门禁共同约束；不是编译期强制。
