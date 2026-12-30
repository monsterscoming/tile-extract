class_name OperationsCommand
extends GxCommand
## 接取、追踪、交付和设施升级均重新校验，拒绝行动中修改和重复领取。
var _action: String
var _id: String


func _init(action: String, id: String) -> void:
	_action = action
	_id = id


func _on_execute() -> void:
	var base := get_model(OperationsModel) as OperationsModel
	var battle := get_model(BattleModel) as BattleModel
	if battle.in_raid() and battle.report.is_empty():
		return
	match _action:
		"accept":
			if base.status(_id) != "可接取":
				return
			var order := OperationsCatalog.task(_id)
			if order.get("metric") == "stages" and not QuestLibrary.validate(order).is_empty():
				return
			base.accepted.append(_id)
			base.tracked = _id
		"track":
			if not base.status(_id) in ["进行中", "可领取"]:
				return
			base.tracked = "" if base.tracked == _id else _id
		"claim":
			if base.status(_id) != "可领取":
				return
			base.claimed.append(_id)
			base.credits += int(OperationsCatalog.task(_id).reward)
			if base.tracked == _id:
				base.tracked = ""
		"upgrade":
			if not base.levels.has(_id):
				return
			var level := int(base.levels[_id])
			var cost := base.upgrade_cost(_id)
			if level >= OperationsCatalog.MAX_LEVEL or base.credits < cost:
				return
			base.credits -= cost
			base.levels[_id] = level + 1
			if _id == "storage":
				var stash := get_model(StashModel) as StashModel
				var stash_size := StashModel.size_for_level(level + 1)
				stash.width = stash_size.x
				stash.height = stash_size.y
				stash.revision.set_value(int(stash.revision.get_value()) + 1)
			elif _id == "vault":
				var vault := get_model(VaultModel) as VaultModel
				vault.apply_level(level + 1)
		_:
			return
	base.notify_changed()
