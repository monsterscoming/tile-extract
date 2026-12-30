# 局外单档（v2）

正常入口仍是标题 → 大厅 → 行动 → 结算 → 大厅或标题。标题上的「开始」打开本机唯一的档案；没有新游戏覆盖按钮，也没有局内续战。仅打开标题或直接调试单个场景不会创建档案。

## 接口与职责

| 入口 | 职责 |
| --- | --- |
| `core/game_flow.gd` | 仅在正常游戏的 `_resolve_architecture()` 通过现有 `GxArchitecture.register_utility()` 延迟注册。首次从实际标题开始时 `_open_profile()`；绑定 revision、调度安全点、重播视图、显示提示。没有新 autoload，也没有第二份游戏状态。 |
| `core/commands/profile_command.gd` | `ProfileCommand.new(ProfileCommand.Action.OPEN)` / `ProfileCommand.new(ProfileCommand.Action.SAVE)` 均经 `send_command`。负责快照、用 `InventorySystem.fits()` 和临时网格预检、一次性恢复。两种命令都拒绝未结算的行动。 |
| `ProfileCommand.Loaded` | 内嵌 `GxEvent`，字段 `restored`、`writable`、`notice`。新玩家为 `false, true`；正常读档或回退为 `true, true`；不可安全覆盖为 `false, false`。加载不派发任何奖励、任务、来电或结算增量事件。GameFlow 先重播各 Model 的 revision，再接入自动保存。 |
| `ProfileCommand.Saved` | 内嵌 `GxEvent`，`error` 为空代表已保存或与上次完全一致；非空为玩家可读错误。未配发或尚未结算的请求直接忽略，不冒充保存成功。 |
| `core/utilities/profile_store.gd` | `GxUtility`。`read_candidate(backup)` 只读；候选通过业务校验或确认主备均不存在，命令才调用 `allow_writes()`；`save(data)` 返回错误文本。只持有磁盘路径、读写许可和比对摘要，不持有 Model 引用。 |
| `core/utilities/profile_schema.gd` | 静态纯数据检查，按当前任务、设施、电话和物品目录验证。无文件访问，无架构注册需求。 |

新脚本用固定 `preload` 引用，不依赖新增全局类。仓库的共享 `SaveSystem` 用 `ConfigFile` 存取 Variant；档案要求只接受 JSON 普通值和可校验的备份轮换，所以没有借用其配置槽、修改全局版本或替换已有偏好流程。当前 Model 没有网格静默批量替换或 UID 高水位设置 API，因此只在命令内适配 `GridModel._items` 和 `LootModel._next_uid`。若模型将来提供等价公开 API，应在这个边界替换。

## 时点与中断

1. 首次 `StartGameRequestedEvent` 在主场景配发前读档一次。无档时沿用 `RigCommand` 发放，成功读档时恢复 `issued`，即使装备已卸下也不重复配发。回标题再开始不会重读、刷装备或重复发奖。
2. 大厅监听物品、穿戴、运营、电话、对话和选图相关 revision。一次或多次同步调用只排一个延迟保存，避免写入「物品已移出但未放入」「已扣款但尚未发奖」的中间态。未改变内容不轮换备份。
3. 大厅出击、返回标题、正常关闭窗口时同步刷新。局内即使背包、保险箱、电话、信用或任务发生改变，也不提交。未结算时拒绝绕过结算直接返回大厅或标题。强关或崩溃后以最后成功的完整安全点为准：新战利品、保险箱变更和本局消耗一起回滚，不把两次状态合并。这不是防止玩家手动复制或回滚本地文件的反作弊系统。
4. 成功、死亡、超时、明确放弃都由原 `FinishRaidCommand` 结算。`OperationsSystem` 在架构初始化时先订阅 `RaidFinishedEvent`；GameFlow 在其之后同步提交最终结果，故结算面板直接重开也不会丢上一局。失败时保留什么完全遵守现有结算，不把强制退出当成功撤离，不再发一次奖励。
5. 失败提示由 GameFlow 在面板上方显示，不拦截输入；保存成功后清除持续告警。若首次在关窗时才发现失败，当次不退出，给玩家机会查看提示、处理权限或空间；再次请求关闭仍失败可退出，未写入的变化会丢失。

## 数据契约

主档 `user://profile.json`，上一个有效快照 `user://profile.json.bak`，同目录暂存 `user://profile.json.<进程号>.tmp`。标准 Windows 桌面版通常位于 `%APPDATA%\Godot\app_userdata\TileExtract\`，实际以 `ProjectSettings.globalize_path("user://")` 为准。备份只用于故障恢复，不是第二个可选槽位。

外层 `{version: 2, data: Dictionary, sha256: String}`。摘要为 `str(version) + "\n" + JSON.stringify(data)` 的 UTF-8 SHA-256；对象键排序，数组顺序保留，JSON 数字在核对摘要前还原为非负整数。这只检测意外损坏，不是签名或加密。上限 256 KiB、嵌套深度 8、单集合 2048 项，拒绝分数、非有限数、溢出、null 与超长字符串。v1 为首版；v2 增加独立货架键 `shelf`，读 v1 时按原版本校验摘要，再在 `_migrate()` 补上空货架。未来变更须同步提升 `VERSION`、放行明确支持的旧版本、按原版本校验摘要，再迁移，最后通过当版完整业务校验及旧档测试。

| `data` 中的键 | 内容和约束 |
| --- | --- |
| `stash`、`backpack`、`vault`、`shelf`、`sockets` | 有序网格，单件只含 `uid, def_id, x, y, rotated`。四槽为 `weapon, armor, core, pack`，允许空槽。货架固定 16×5，独立于仓库。所有容器联合校验 UID 正数唯一、目录存在、旋转占格、边界、重叠和装备槽类型。 |
| `issued`、`next_uid`、`pack_size` | 首次配发标记、严格大于所有在库 UID 的分配器高水位、背包规格索引。优先按穿戴件确定容量，卸下时保留卸下前尺寸。库房和保险箱按设施等级推导，非法布局整档拒绝，不裁物品。 |
| `operations` | `credits, levels, accepted, claimed, progress, tracked, extractions`。不序列化任务定义、阶段数组或阶段游标；阶段就是 `progress[id]`，仍按现有目录 `target` 检查，不把已领变回可领取。任务 ID 需可由 `OperationsCatalog.task(id)` 解析；若增删目录导致不再兼容，需在迁移时显式处理，不静默丢记录。 |
| `phone` | `queue, inbox, history, trust, completed, used_options, flags, promises, eased_regrets, resume`。承诺核对来源、物品、数量和报酬。未完剧情只保存来电 ID、联系人、节点、响铃标志和待定结局，回大厅时从可信目录重建当前节点，不重放选项、代价或收益。承诺伪通话通过通讯录回拨。 |
| `dialogue_read`、`room` | 已读选项；内置选图仅存 `basin`、`tidal`、`relay` 或空。自制关卡不从档案恢复路径。 |

不保存战斗地图对象、敌人、容器、回合、随机状态、局内标记、探索、子图快照、结算面板、快捷栏临时槽、电话逐局节流、完整对话记录或显示音频偏好。加载只解析 JSON，不反序列化对象，不调用档案指定的脚本、资源或路径。地图与其他本机配置仍由原有独立入口管理。

## 异常与恢复

先完整验证主档，失败或缺失时再验证备份。只有全部校验通过才静默改模型，不合并两个候选。无法打开文件、版本不兼容或有残档却无有效快照时，本次只在内存中游玩并提示，绝不使用默认值覆盖磁盘。主备均不存在才按新玩家处理。

写入先暂存、flush、关闭、读回核对原文及摘要，再对比当前磁盘指纹。仅将已确认有效的主档改名为备份，最后把临时文件改名为主档。两步改名之间中断可从备份恢复；从备份恢复后的首次写入不会轮换坏主档。未提交的临时文件永不作为读档来源。首次成功落盘前没有旧档可回退。乐观冲突检测可拒绝已观察到的外部变更，不是跨进程排他锁，不支持两份游戏同时写同一存档，也不承诺断电时文件系统级持久性。

## 自动化隔离与复验

无头、编辑器提示环境、脚本主循环（含图形抓图）、测试/导入/录制启动参数、`CI` 和 `TILEEXTRACT_NO_PROFILE` 环境变量存在时禁用正式档案。命令行 `-- --no-profile` 也可显式禁用。自定义图形自动化若看起来和正常玩家启动完全一样，应显式禁用。没有通过命令行指定真实档案文件或强制开启的选项。

测试显式构造 `Store.new(test_id)`，仅接受标识符并固定在 `user://profile_tests/<test_id>/profile.json`，不接收文件路径。流程测试只在确认真实档案关闭后才注入这个替身。使用已有导入缓存时可分别运行：

```powershell
$g = 'D:\SoftWare\Godot\Godot_v4.7-stable_win64_console.exe'
& $g --headless --path . --script res://tests/test_profile.gd
& $g --headless --path . --script res://tests/test_profile_flow.gd
```

前者启动独立 Godot 子进程复核磁盘往返，并测试版本、校验、跨容器 UID、尺寸、空槽、承诺、坏档、写入冲突及改名中断。后者走标题、大厅、战斗、放弃、重开、成功撤离、重返标题及磁盘失败路径。最后一项刻意阻塞沙盒临时文件，会出现一次预期的保存失败 warning。两套均由现有门禁按文件名自动发现。全新副本依项目规范先导入，完整门禁包括资源导入，不应在限制写入其它资源的并行工作区强行执行。
