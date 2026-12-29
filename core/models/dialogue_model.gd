class_name DialogueModel
extends GxModel
## 对话会话状态（v1.2）：当前是否在对话中、对着哪个中立者、停在哪个节点、哪些选项已读过。
## 会话内有效、不随主图快照保存（进副本前必须关闭对话；对话期间不能进副本）。

var active := false
var npc_id := -1
var dialog_id := ""
var node_id := ""
## 已读选项集合：key = "<dialog>:<node>:<option>" → true
var read: Dictionary = {}
var revision := GxBindableProperty.new(0)


func read_key(dialog: String, node: String, option: String) -> String:
	return "%s:%s:%s" % [dialog, node, option]


func is_read(dialog: String, node: String, option: String) -> bool:
	return read.has(read_key(dialog, node, option))


func notify_changed() -> void:
	revision.set_value(int(revision.get_value()) + 1)
