class_name SetLoadoutSlotCommand
extends GxCommand
## 局内快捷补给栏装卸（v1.3）：把背包里的一件消耗品装到第 `slot` 格（0..3），或 `uid = -1` 清空该格。
## 0 回合、面板内操作（与装备整理 / 换装 / 安全箱同口径：不推进回合、不进敌方阶段、世界静止）。
## 规则：
##   · 只有 tag = "消耗品" 的物品能装进快捷栏；不在背包里 / 槽位越界 → 拒绝；
##   · 该 uid 已在别的格 → 从原格挪到目标格（快捷栏里同一件不会出现两次）；
##   · 目标格原有物品只是解除绑定（仍留在背包里，不丢、不移动）；
##   · uid = -1 清空格子：物品仍在背包里；
##   · 只有 0 回合：仅在局内（in_raid 且未结算）生效；已结算 / 未开局拒绝。

var slot: int
var uid: int
var applied := false
var reason: String = ""
var notice: String = ""
var replaced: Dictionary = {}


func _init(target_slot: int, item_uid: int = -1) -> void:
	slot = target_slot
	uid = item_uid


func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var backpack := get_model(BackpackModel) as BackpackModel
	if model == null or backpack == null:
		return
	if not model.in_raid() or not model.report.is_empty():
		return
	if slot < 0 or slot >= BattleModel.LOADOUT_SLOTS:
		reason = "无效的快捷栏位置。"
		return
	# 清空该格（点击已占用的快捷栏格子）
	if uid < 0:
		var removed: Dictionary = model.clear_loadout_slot(slot)
		if removed.is_empty():
			return
		applied = true
		var rdef: Dictionary = LootCatalog.item_def(String(removed.get("def_id", "")))
		notice = "已移出快捷栏：%s" % String(rdef.get("name", "物品"))
		send_event(BattleLogEvent.create(notice, "item"))
		return
	# 装入 / 换位
	var item: Dictionary = backpack.item_by_uid(uid)
	if item.is_empty():
		reason = "背包里找不到这件物品。"
		return
	var def_id: String = String(item.get("def_id", ""))
	var def: Dictionary = LootCatalog.item_def(def_id)
	if String(def.get("tag", "")) != "消耗品":
		reason = "只有消耗品能放进快捷栏。"
		return
	var current: Dictionary = model.loadout_item(slot)
	if not current.is_empty() and int(current.get("uid", -1)) == uid:
		reason = "已经在这个快捷栏位置。"
		return
	replaced = current
	model.assign_loadout_slot(slot, {"uid": uid, "def_id": def_id})
	applied = true
	notice = "已装到快捷栏 %d 号位：%s" % [slot + 1, String(def.get("name", "物品"))]
	send_event(BattleLogEvent.create(notice, "item"))
