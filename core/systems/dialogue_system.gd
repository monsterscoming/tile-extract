class_name DialogueSystem
extends GxSystem
## 对话规则（v1.2）：开场节点选择、选项条件求值、选项列表构造（交付项置顶 + 颜色语义 tone）。
## 纯规则，不碰任何节点；状态读取走 BattleModel / OperationsModel / BackpackModel / VaultModel / DialogueModel。
## tone：new（金色 ◆：可交付 / 未读过的分支）/ read（灰色 ◇：已读分支）/ normal（白色 ·：直接动作）。

const TONE_NEW := "new"
const TONE_READ := "read"
const TONE_NORMAL := "normal"
const FALLBACK_OPTION := {"id": "leave", "text": "离开。", "action": "end"}


## 中立者类型 → 对话定义（没有对话表项返回 {}）。
func dialogue_for(neutral: Dictionary) -> Dictionary:
	return DialogueCatalog.dialogue(String(neutral.get("type", "")))


## 交易余货（无 trade 字段或已换完返回 0）。
func trade_left(neutral: Dictionary) -> int:
	var def: Dictionary = NeutralCatalog.neutral(String(neutral.get("type", "")))
	var trade: Dictionary = def.get("trade", {})
	if trade.is_empty():
		return 0
	return maxi(0, int(neutral.get("stock", 0)) - int(neutral.get("traded", 0)))


## 开场节点：配置了 empty_start 且交易余货为 0 时改用空货开场，否则 start。
func start_node(dialog_def: Dictionary, neutral: Dictionary) -> String:
	var empty := String(dialog_def.get("empty_start", ""))
	var nodes: Dictionary = dialog_def.get("nodes", {})
	if not empty.is_empty() and nodes.has(empty) and trade_left(neutral) <= 0:
		return empty
	return String(dialog_def.get("start", ""))


func node(dialog_def: Dictionary, node_id: String) -> Dictionary:
	var nodes: Dictionary = dialog_def.get("nodes", {})
	var raw: Variant = nodes.get(node_id, null)
	if raw is Dictionary:
		return raw
	return {}


func node_text(dialog_def: Dictionary, node_id: String) -> String:
	return String(node(dialog_def, node_id).get("text", ""))


## 持有道具件数：背包优先、安全箱其次（两处合计）。
func held_count(def_id: String) -> int:
	var count := 0
	var backpack := get_model(BackpackModel) as BackpackModel
	var vault := get_model(VaultModel) as VaultModel
	for grid: GridModel in [backpack as GridModel, vault as GridModel]:
		if grid == null:
			continue
		for item: Dictionary in grid.get_items():
			if String(item.get("def_id", "")) == def_id:
				count += 1
	return count


## 交付型委托是否可交付：委托状态 == 进行中 && metric == deliver && 道具匹配 && 持有 >= 1。
func deliver_ok(task_id: String, item: String) -> bool:
	var ops := get_model(OperationsModel) as OperationsModel
	if ops == null or task_id.is_empty() or item.is_empty():
		return false
	if ops.status(task_id) != "进行中":
		return false
	var def: Dictionary = OperationsCatalog.task(task_id)
	if String(def.get("metric", "")) != "deliver":
		return false
	if String(def.get("item", "")) != item:
		return false
	return held_count(item) >= 1


func _ops_status(task_id: String) -> String:
	var ops := get_model(OperationsModel) as OperationsModel
	return ops.status(task_id) if ops != null else "不存在"


## condition 字典求值（全部满足才 true）。read 条件需要 ctx 给出 dialog / node / option。
func conditions_ok(cond: Dictionary, neutral: Dictionary, ctx: Dictionary = {}) -> bool:
	if cond.is_empty():
		return true
	if cond.has("item") and held_count(String(cond["item"])) <= 0:
		return false
	if cond.has("task"):
		var task_id := String(cond["task"])
		var status := _ops_status(task_id)
		if cond.has("task_status"):
			if status != String(cond["task_status"]):
				return false
		elif status in ["不存在", "未解锁", "可接取"]:
			return false
	if cond.has("stock"):
		var left := trade_left(neutral)
		match String(cond["stock"]):
			"left":
				if left <= 0:
					return false
			"none":
				if left > 0:
					return false
	if cond.has("flag"):
		var battle := get_model(BattleModel) as BattleModel
		if battle == null or not battle.has_flag(String(cond["flag"])):
			return false
	if cond.has("read"):
		var dmodel := get_model(DialogueModel) as DialogueModel
		var want := bool(cond["read"])
		var got := dmodel.is_read(String(ctx.get("dialog", "")), String(ctx.get("node", "")), String(ctx.get("option", ""))) if dmodel != null else false
		if got != want:
			return false
	return true


## 单个选项此刻是否可用（condition + action 专属条件）。
func option_available(opt: Dictionary, dialog_id: String, node_id: String, neutral: Dictionary) -> bool:
	var ctx := {"dialog": dialog_id, "node": node_id, "option": String(opt.get("id", ""))}
	if not conditions_ok(opt.get("condition", {}), neutral, ctx):
		return false
	match String(opt.get("action", "")):
		"deliver":
			return deliver_ok(String(opt.get("task", "")), String(opt.get("item", "")))
		"trade":
			if trade_left(neutral) <= 0:
				return false
			var def: Dictionary = NeutralCatalog.neutral(String(neutral.get("type", "")))
			return not (def.get("trade", {}) as Dictionary).is_empty()
		"accept_task":
			return _ops_status(String(opt.get("task", ""))) == "可接取"
	return true


## 当前节点的可见选项列表（已过滤不可用项；交付项永远置顶；空列表补「离开」兜底）。
## 每项：{id, text, tone, action}；tone 见文件头。
func options_for(dialog_id: String, node_id: String, neutral: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dialog_def := DialogueCatalog.dialogue(dialog_id)
	var raw: Variant = node(dialog_def, node_id).get("options", [])
	if not (raw is Array):
		raw = []
	var dmodel := get_model(DialogueModel) as DialogueModel
	var deliver: Array[Dictionary] = []
	var others: Array[Dictionary] = []
	for entry: Variant in raw:
		if not (entry is Dictionary):
			continue
		var opt: Dictionary = entry
		if not option_available(opt, dialog_id, node_id, neutral):
			continue
		var action := String(opt.get("action", ""))
		var tone := TONE_NORMAL
		if action == "deliver":
			tone = TONE_NEW
		elif opt.has("goto"):
			var was_read := dmodel != null and dmodel.is_read(dialog_id, node_id, String(opt.get("id", "")))
			tone = TONE_READ if was_read else TONE_NEW
		var item := {"id": String(opt.get("id", "")), "text": String(opt.get("text", "")), "tone": tone, "action": action}
		if action == "deliver":
			deliver.append(item)
		else:
			others.append(item)
	out.append_array(deliver)
	out.append_array(others)
	if out.is_empty():
		out.append(FALLBACK_OPTION.duplicate())
	return out


## 在当前可见选项里找 option_id；找不到返回 {}（命令用它拒绝伪造 / 已失效的选项）。
func find_option(dialog_id: String, node_id: String, option_id: String, neutral: Dictionary) -> Dictionary:
	for opt: Dictionary in options_for(dialog_id, node_id, neutral):
		if String(opt.get("id", "")) == option_id:
			var dialog_def := DialogueCatalog.dialogue(dialog_id)
			var raw: Variant = node(dialog_def, node_id).get("options", [])
			if raw is Array:
				for entry: Variant in raw:
					if entry is Dictionary and String((entry as Dictionary).get("id", "")) == option_id:
						return entry as Dictionary
			return opt
	return {}
