# 任务工坊

工坊是一张可撤销的工单草稿，不是关卡编辑器，也不是接取或结算入口。每个阶段只引用一张主图和一个目标。地图改动只保存在该阶段的 `ops`，不写回 `RaidRoom`。完成目标并成功撤离才计一次，每次最多推进一个阶段；实际推进由玩法层实现。

## 大厅接入

主控 `scenes/ui/quest_workshop.gd` 声明 `class_name QuestWorkshop`，继承 `Control`，不需要额外场景。下例中的 `locked_ids` 为大厅收集的已接取或已完成任务 ID 数组，`on_saved` 为接收 `String` 的大厅回调。

```gdscript
func open_quest_workshop(locked_ids: Array, on_saved: Callable) -> void:
	if _drag.is_dragging() or UIManager.stack_size() > 0:
		return
	var panel := QuestWorkshop.new()
	panel.setup(maps, _room, locked_ids)
	panel.saved.connect(on_saved)
	_push_panel(panel)
```

- `setup(rooms: Array[RaidRoom], current: RaidRoom, locked: Array)` 在入树前调用。传大厅可选的全部主图（含自制图）；当前图按键匹配，找不到时用首张。没有可选图时不允许保存。锁定列表是本次打开的快照。
- 沿用大厅现有 `_push_panel`，由大厅负责 `UIManager.push_panel_node` 与退出后恢复焦点。工坊仅在栈顶响应快捷键。保存成功先发 `saved(id: String)`，再在自己仍为栈顶时 `UIManager.pop_panel()`。回调中刷新目录即可，不要再次弹栈。取消、校验失败或写入失败均不发信号。
- `scenes/ui/quest_sheet.gd` 负责 1280×720 中文表单、调序按钮和工具栏，随面板等比缩放居中；`scenes/ui/quest_board.gd` 负责地图坐标、底图与差量预览、点位匹配。工坊不持有模型、不发玩法命令，不接入音频。

## 新建或修改

1. 新建默认使用当前主图和一个撤离阶段。填写编号、名称、支线或委托、发布部门、单个前置任务、信用报酬、叙述和总目标。编号可用小写英文字母、数字及下划线；新单默认寻找未占用的 `work_001` 等编号。
2. 顶部目录只选择来源，不替换草稿。「载入」只编辑未锁定的自制任务，编号固定。「复制模板」分配新编号，原版和锁定任务也可复制。自制模板深复制全部阶段；旧版非阶段模板只沿用文案、前置和报酬，主线转支线，默认一个撤离阶段。请按新条件核对原总目标和叙述，旧累计、天气、交付等统计规则不会自动转换。
3. 中栏切换当前阶段、主图、目标类型并填写阶段说明。新增插在当前阶段后，沿用地图但不复制点位；删除至少保留一段。上移、下移连同点位和目标一起移动。切换目标类型清空旧坐标；有改动或标记时，换图需确认，清空的点位与坐标可以撤销。
4. 用右侧画笔左键点普通色块布置。任务道具先输入中文名；副本门先选目标副本。要替换底图上的点位，先点「屏蔽原物」，再在同格加一个新点。金框是目标，青框是新增，红线是屏蔽。右键或「复原此格」逐层移除新增、撤销屏蔽；命中目标格也清除其标记。不会擦除底图资源。
5. 除成功撤离外，选「标记目标」再点有效物件。位置从左上角 `(0, 0)` 起算，悬停查看坐标、点位、道具名或副本和区域。小图居中，大图用缩放条及滚动条浏览，「全图」重新适配。
6. 「校验」不保存；「保存工单」或 `Ctrl+S` 先校验再写入。底栏显示错误，悬停可看完整提示。`Ctrl+Z` 撤销，`Ctrl+Y` 或 `Ctrl+Shift+Z` 重做；文本框有焦点时保留原生文字撤销。工单按钮最多保留 60 步，连续编辑同一文本框合成一步。未保存时，返回、`Esc`、新建、载入或复制都会要求确认；换单后不跨工单撤销。

示例：第一阶段选「与拾荒客交谈」，选「拾荒客」画笔放在普通格，再用「标记目标」点该格。新增第二阶段，选「拾取任务道具」，填入「旧工牌」，用「任务道具」画笔放置并标记。两段可以用同一张底图，但各自有独立点位，需要分别成功撤离。

## 数据契约

数据层提供 `class_name QuestLibrary` 的五个静态方法。工坊按 Godot 全局类目录解析脚本，不约定其文件路径；未注册时显示缺库提示，仅允许返回。新增全局类后需要由项目正常导入刷新类缓存。

| 接口 | 用途 |
| --- | --- |
| `all_tasks() -> Array` | 原版和自制目录、前置选项、新编号防覆盖。按 `metric == "stages"` 识别自制来源。 |
| `room_key(room: RaidRoom) -> String` | 取得主图稳定键。内置为资源路径，自制为 `user://sectors/*.cfg`，不按标题拼路径。 |
| `room(key: String) -> RaidRoom` | 解析内置副本 `res://core/data/sunk_hold.tres`。另从传入主图取无子门自制关，排除本图及同名图，不扫描玩家目录。 |
| `validate(task: Dictionary) -> String` | 校验完整工单；空串表示通过，非空原文显示。前置链、地图可用性、报酬范围及最终业务合法性由库裁决。 |
| `save_task(task: Dictionary) -> String` | 校验通过才调用；空串表示成功。失败保留草稿和历史，不替代库写文件。 |

```gdscript
var task := {
	"id": "work_001", "kind": "委托", "title": "遗落的工牌", "department": "补给组",
	"brief": "老库房里还留着一枚工牌。", "objective": "带回旧工牌", "requires": "",
	"metric": "stages", "reward": 500, "target": 1,
	"stages": [{
		"map": "res://core/data/relay.tres", "objective": "拾取旧工牌并撤离",
		"goal": "collect", "x": 4, "y": 4,
		"ops": [
			{"x": 4, "y": 4, "kind": "hide", "value": ""},
			{"x": 4, "y": 4, "kind": "item", "value": "旧工牌"},
		],
	}],
}
```

`reward` 提交为整数，`target` 始终等于阶段数。`requires` 为空串或前置 ID。点位以 `RaidRoom.features()` 和 `sub_portals` 为底，兼容旧版固定箱和敌人。出生与撤离点受保护；墙、特殊地形、污染与传送色块不可放置。新增类型覆盖 `RaidRoom.EXTRAS`（含 `scavenger`）、`item` 和 `portal`；屏蔽用 `hide`。只有 `item`、`portal` 分别携带道具名、目标地图键，其他 `value` 均为空串。

| `goal` | 选择的格子 |
| --- | --- |
| `extract` | 无需点格，默认 `(-1, -1)`，运行时忽略坐标。 |
| `talk` | 拾荒客。 |
| `collect` | 有名字的剧情道具，不是普通战利品。 |
| `visit` | 主图上要进入的副本门，不是子图内的格子。 |
| `search` | 白、绿、蓝、紫、金任一物资箱，要求搜完。 |

## 验证与边界

在已导入项目根目录执行：

```powershell
& 'D:/SoftWare/Godot/Godot_v4.7-stable_win64_console.exe' --headless --path . --script res://tests/test_quest_workshop.gd
```

`tests/test_quest_workshop.gd` 使用真实 `UIManager`、主题、内置地图和视口输入。五接口内存替身接收所有测试写入，不创建或删除玩家任务。另有一次不注入替身的打开测试：已注册库时只读检查当前图和沉降货舱，未注册时检查禁用与退出。以 `QUEST_WORKSHOP_TEST: all passed` 且无脚本错误、退出泄漏为准。

这套测试不证明实际文件往返、接取时的锁定刷新、战斗覆盖层应用、目标事件或撤离结算正确。联调时应由大厅接入者在隔离存档中验证保存重开、接取后只能复制、失败不推进和成功只推进一次。工坊不改大厅、原版目录、底图或战斗逻辑。
