class_name DialogueCatalog
extends RefCounted
## 对话表（v1.2）：以中立者 kind 为 key（与 NeutralCatalog 对齐）。
## 节点：{text, options: [{id, text, goto?, action?, item?, task?, condition?, tone?}]}
## 条件（condition 字典，全部满足才显示选项 / 才回落到该开场）：
##   item: 持有道具 def_id（背包或保险箱）      task: 委托 id（已接取）
##   task_status: 配合 task，要求委托状态等于该值   flag: BattleModel.has_flag(name)
##   stock: "left" 交易余货 > 0（"none" 余货 == 0） read: false 仅未读时显示 / true 仅已读时显示
## 动作（action）：
##   goto 跳节点 | end 结束 | trade 交易（关闭对话后执行 TradeNeutralCommand）
##   deliver 交付任务道具（扣 1 件 + 完成委托 + 发奖励）| accept_task 接取委托（task）
##   set_flag 写世界标记（flag）| give 给道具（item；背包放不下则整笔拒绝）
## 开场节点：dialog.start 默认；配置了 empty_start 且该中立者交易余货为 0 时改用 empty_start。

# >>> NOTION TUNING:DIALOGUES >>>
const DIALOGUES := {
	"scavenger": {
		"speaker": "拾荒客",
		"glyph": "拾",
		"start": "root",
		"empty_start": "root_empty",
		"nodes": {
			"root": {
				"text": "别站在风口。你身上有我要的东西吗？没有的话，看看货也行。",
				"options": [
					{"id": "deliver_floppy", "text": "交付：黑色软盘阵列。", "action": "deliver",
						"item": "black_floppy", "task": "archive", "goto": "deliver_ok"},
					{"id": "trade", "text": "看看你的货。", "action": "trade",
						"condition": {"stock": "left"}},
					{"id": "rumor", "text": "这一带有什么值得跑的？", "goto": "rumor"},
					{"id": "leave", "text": "走了。", "action": "end"},
				],
			},
			"root_empty": {
				"text": "货已经换完了，别盯着我的摊子看。还有事？",
				"options": [
					{"id": "deliver_floppy", "text": "交付：黑色软盘阵列。", "action": "deliver",
						"item": "black_floppy", "task": "archive", "goto": "deliver_ok"},
					{"id": "rumor", "text": "这一带有什么值得跑的？", "goto": "rumor"},
					{"id": "leave", "text": "走了。", "action": "end"},
				],
			},
			"rumor": {
				"text": "旧井口往下是沉降货舱，限时。带够回合再下去，别贪。",
				"options": [{"id": "back", "text": "明白了。", "goto": "root"}],
			},
			"deliver_ok": {
				"text": "……货真价实。答应你的东西拿好。",
				"options": [{"id": "ok", "text": "成交。", "action": "end"}],
			},
		},
	},
}
# <<< NOTION TUNING:DIALOGUES <<<


static func dialogue(kind: String) -> Dictionary:
	var def: Variant = DIALOGUES.get(kind, null)
	if def is Dictionary:
		return def
	return {}


static func has_dialogue(kind: String) -> bool:
	return DIALOGUES.has(kind)
