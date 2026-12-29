class_name CloseDialogueCommand
extends GxCommand
## 意图：关闭当前对话（Esc / 离开）。0 回合、世界静止；不改任何物品或委托状态。
var applied := false


func _on_execute() -> void:
	var dmodel := get_model(DialogueModel) as DialogueModel
	if dmodel == null or not dmodel.active:
		return
	dmodel.active = false
	dmodel.npc_id = -1
	dmodel.node_id = ""
	applied = true
	dmodel.notify_changed()
