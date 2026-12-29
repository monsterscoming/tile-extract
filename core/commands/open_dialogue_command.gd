class_name OpenDialogueCommand
extends GxCommand
## 意图：与相邻（曼哈顿 <= 1）的和平中立者开始对话。
## 前置：局内且无结算、玩家 / 胜利阶段、对话未打开、中立者仍处和平（在 _neutrals）、该类型有对话表项。
## 不耗回合（世界静止）；打开后由 ChooseDialogueCommand / CloseDialogueCommand 推进或关闭。
var neutral_id: int
var applied := false
var reason: String = ""


func _init(id: int) -> void:
	neutral_id = id


func _on_execute() -> void:
	var battle := get_model(BattleModel) as BattleModel
	var dmodel := get_model(DialogueModel) as DialogueModel
	var system := get_system(DialogueSystem) as DialogueSystem
	if battle == null or dmodel == null or system == null:
		return
	if dmodel.active:
		return
	if not battle.in_raid() or not battle.report.is_empty():
		return
	if battle.phase != "player" and battle.phase != "win":
		return
	var neutral: Dictionary = battle.neutral_by_id(neutral_id)
	if neutral.is_empty():
		reason = "对方已经不在场。"
		return
	var npos: Vector2i = neutral.get("pos", Vector2i.ZERO)
	if absi(npos.x - battle.player_pos.x) + absi(npos.y - battle.player_pos.y) > 1:
		reason = "请先靠近对方。"
		return
	var kind := String(neutral.get("type", ""))
	var dialog_def := DialogueCatalog.dialogue(kind)
	if dialog_def.is_empty():
		reason = "对方无意交谈。"
		return
	var start: String = system.start_node(dialog_def, neutral)
	if system.node(dialog_def, start).is_empty():
		return
	dmodel.active = true
	dmodel.npc_id = neutral_id
	dmodel.dialog_id = kind
	dmodel.node_id = start
	battle.record_order("talk", npos)
	applied = true
	dmodel.notify_changed()
