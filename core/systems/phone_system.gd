class_name PhoneSystem
extends GxSystem
## 电话规则与只读判定：剧本节点解析、承诺伪剧本、选项条件/代价/奖励空间校验、大厅与事件选号。
## 不碰节点树、不发送 Command；写入一律由 core/commands/ 下的电话命令执行。
## 纯视图（PhoneLayer）经 Controller 调这里的只读接口获取选项列表。

const PROMISE_PREFIX := "promise_"


func contact_def(contact_id: String) -> Dictionary:
	return PhoneCatalog.contact(contact_id)


## 统一取剧本文本：普通剧情查 PhoneCatalog；promise_<contact_id> 从 PhoneModel.promises 合成；
## foreman_checkin 与 trader_trade 是按当前库存/信用现算的常驻伪剧本。
func call_def(call_id: String) -> Dictionary:
	if call_id.begins_with(PROMISE_PREFIX):
		return _promise_def(call_id.substr(PROMISE_PREFIX.length()))
	if call_id == PhoneCatalog.FOREMAN_CHECKIN_ID:
		return _foreman_checkin_def()
	if call_id == PhoneCatalog.TRADER_CALL_ID:
		return _trader_def()
	return PhoneCatalog.call_def(call_id)


## 电话交易员「信托商店·老周」动态伪剧本：每次取用都按当前背包/仓库/保险箱与信用现算回收清单与货架。
## 交易选项走 action = "trade"：即时结清、可重复，不写 used_options / completed，也不计帮人次数。
func _trader_def() -> Dictionary:
	var credits := credits_now()
	var sell_ids := _trade_sell_ids()
	var nodes := {
		"root": {
			"beat": PhoneCatalog.BEAT_OPEN, "value_shift": "清点手里剩下的家当 → 换成还能再出发的本钱",
			"text": "信托商店，我老周。是服务站的小陈吧？电话里就能说——你用不上的旧货我按成色收，柜台里的装备和常用物资明码标价，材料凑得齐也能直接换件家伙。你现在手头有 %d 信用，慢慢挑。" % credits,
			"options": [
				{"id": "to_sell", "tag": "回收", "tone": PhoneCatalog.TONE_PAY,
					"text": "出清物资 · 回收换信用（现有 %d 种可回收）" % sell_ids.size(),
					"say": "老周，我这儿有几样东西想出手，你给报个价。", "goto": "sell"},
				{"id": "to_gear", "tag": "求购", "tone": PhoneCatalog.TONE_SUPPLY,
					"text": "求购装备 · 主武器 / 护具 / 核心 / 背包（用信用换）",
					"say": "老周，柜台上有什么能用的装备，我挑挑。", "goto": "gear_menu"},
				{"id": "to_stock", "tag": "求购", "tone": PhoneCatalog.TONE_SUPPLY,
					"text": "求购常用物资 · 胶带、保险丝、军粮等（用信用换）",
					"say": "日常用的消耗品和材料还有货吗？", "goto": "stock"},
				{"id": "to_barter", "tag": "换物", "tone": PhoneCatalog.TONE_RELAY,
					"text": "以物换物 · 拿材料直接换装备（不花信用）",
					"say": "我手里攒了些材料，能不能直接换件装备？", "goto": "barter"},
				{"id": "end", "tone": PhoneCatalog.TONE_NORMAL,
					"text": "挂了，回头再联系", "say": "成，老周，有需要我再打给你。", "action": "end", "outcome": "success"},
			],
		},
		"sell": _trader_sell_node(sell_ids),
		"gear_menu": {
			"beat": PhoneCatalog.BEAT_BUILD, "value_shift": "不知道该补哪一件 → 一槽一槽挑回能穿上的家伙",
			"text": "柜台上就这几样老货：主武器、护具、核心、背包，都是矿区里收来的正经家伙，性能不掺假。你想先看哪一槽？",
			"options": [
				{"id": "gear_weapon", "tag": "主武器", "tone": PhoneCatalog.TONE_SUPPLY, "text": "看主武器", "say": "先看看主武器。", "goto": "gear_weapon"},
				{"id": "gear_armor", "tag": "护具", "tone": PhoneCatalog.TONE_SUPPLY, "text": "看护具", "say": "护具还有什么好的？", "goto": "gear_armor"},
				{"id": "gear_core", "tag": "核心", "tone": PhoneCatalog.TONE_SUPPLY, "text": "看核心", "say": "核心也拿出来看看。", "goto": "gear_core"},
				{"id": "gear_pack", "tag": "背包", "tone": PhoneCatalog.TONE_SUPPLY, "text": "看背包", "say": "背包装备呢？", "goto": "gear_pack"},
				{"id": "back", "tone": PhoneCatalog.TONE_NORMAL, "text": "回到柜台", "say": "先回柜台看看别的。", "goto": "root"},
			],
		},
		"gear_weapon": _trader_gear_node(0, "主武器"),
		"gear_armor": _trader_gear_node(1, "护具"),
		"gear_core": _trader_gear_node(2, "核心"),
		"gear_pack": _trader_gear_node(3, "背包"),
		"stock": _trader_stock_node(credits),
		"barter": _trader_barter_node(),
	}
	return {"contact": PhoneCatalog.TRADER_CONTACT, "scope": PhoneCatalog.SCOPE_HUB,
		"title": "信托商店 · 回收与换购",
		"teaser": "你拨通信托商店柜台的号码，算盘声停了，老周在那头接起。",
		"start": "root", "nodes": nodes}


func _trade_sell_ids() -> Array[String]:
	var seen := {}
	for grid: GridModel in item_sources(PhoneCatalog.SCOPE_HUB):
		for item: Dictionary in grid.get_items():
			var def_id := String(item.get("def_id", ""))
			if not def_id.is_empty() and not seen.has(def_id) and TraderCatalog.sell_price(def_id) > 0:
				seen[def_id] = true
	var ids: Array[String] = []
	for def_id: String in seen:
		ids.append(def_id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		var pa := TraderCatalog.sell_price(a)
		var pb := TraderCatalog.sell_price(b)
		return pa > pb if pa != pb else a < b)
	return ids


func _trader_sell_node(ids: Array[String]) -> Dictionary:
	var opts: Array = []
	for def_id: String in ids:
		var item_name := String(LootCatalog.item_def(def_id).get("name", def_id))
		var price := TraderCatalog.sell_price(def_id)
		opts.append({"id": "sell_" + def_id, "tag": "回收", "tone": PhoneCatalog.TONE_PAY,
			"text": "回收 %s ×1（+%d 信用 · 持有 %d）" % [item_name, price, held_count(def_id, PhoneCatalog.SCOPE_HUB)],
			"say": "%s 出一件，你按成色给个价。" % item_name,
			"item": def_id, "count": 1, "action": "trade", "effects": {"credits": price}})
	opts.append({"id": "back", "tone": PhoneCatalog.TONE_NORMAL, "text": "回到柜台", "say": "先不卖了，再看看别的。", "goto": "root"})
	var text := "行，东西你一件件报。旧货按成色收，价就写在下头，卖一件结一件，现钱现结。" if not ids.is_empty() else "柜台这边这会儿没瞧见什么可收的——背包、仓库、保险箱都是空的，先去弄点货再来。"
	return {"beat": PhoneCatalog.BEAT_BUILD, "value_shift": "清点能换钱的家当 → 一件件换成现钱", "text": text, "options": opts}


func _trader_gear_node(slot: int, label: String) -> Dictionary:
	var opts: Array = []
	for j: int in range(FieldKit.GEAR[slot].size()):
		var def_id := FieldKit.item_id(slot, j)
		var def := LootCatalog.item_def(def_id)
		var item_name := String(def.get("name", def_id))
		var price := TraderCatalog.buy_price(def_id)
		opts.append({"id": "buy_" + def_id, "tag": label, "tone": PhoneCatalog.TONE_SUPPLY,
			"text": "换 %s  -%d 信用（%s）" % [item_name, price, String(def.get("desc", ""))],
			"say": "老周，%s 给我留着，钱我付。" % item_name,
			"credits": price, "action": "trade", "effects": {"give": def_id}})
	opts.append({"id": "back", "tone": PhoneCatalog.TONE_NORMAL, "text": "回到柜台", "say": "看看别的东西。", "goto": "gear_menu"})
	return {"beat": PhoneCatalog.BEAT_BUILD, "value_shift": "挑一件合用的旧家伙 → 钱货两清",
		"text": "柜台上的%s就这几件，标价都是信用价，看中哪件直接说。" % label, "options": opts}


func _trader_stock_node(credits: int) -> Dictionary:
	var opts: Array = []
	for def_id: String in TraderCatalog.STOCK:
		var def := LootCatalog.item_def(def_id)
		var item_name := String(def.get("name", def_id))
		var price := TraderCatalog.buy_price(def_id)
		opts.append({"id": "stock_" + def_id, "tag": "物资", "tone": PhoneCatalog.TONE_SUPPLY,
			"text": "买 %s ×1  -%d 信用（%s）" % [item_name, price, String(def.get("tag", "物资"))],
			"say": "老周，%s 来一份。" % item_name,
			"credits": price, "action": "trade", "effects": {"give": def_id}})
	opts.append({"id": "back", "tone": PhoneCatalog.TONE_NORMAL, "text": "回到柜台", "say": "再看看别的。", "goto": "root"})
	return {"beat": PhoneCatalog.BEAT_BUILD, "value_shift": "补齐手头缺的消耗品 → 下次出门心里有底",
		"text": "常用物资柜台上有这几样现货，信用价写在标牌上。你现在有 %d 信用，看要哪样？" % credits, "options": opts}


func _trader_barter_node() -> Dictionary:
	var opts: Array = []
	for offer: Dictionary in TraderCatalog.BARTER:
		var give_id := String(offer.get("give", ""))
		var give_name := String(LootCatalog.item_def(give_id).get("name", give_id))
		var need: Dictionary = {}
		var parts: PackedStringArray = []
		var raw_items: Variant = offer.get("items", {})
		if raw_items is Dictionary:
			for iid: Variant in raw_items:
				var iid_s := String(iid)
				need[iid_s] = maxi(1, int(raw_items[iid]))
				parts.append("%s×%d" % [String(LootCatalog.item_def(iid_s).get("name", iid_s)), maxi(1, int(raw_items[iid]))])
		opts.append({"id": "barter_" + give_id, "tag": "换物", "tone": PhoneCatalog.TONE_RELAY,
			"text": "换 %s：交 %s" % [give_name, " + ".join(parts)],
			"say": "老周，这些材料你点点，换那件 %s。" % give_name,
			"items": need, "action": "trade", "effects": {"give": give_id}})
	opts.append({"id": "back", "tone": PhoneCatalog.TONE_NORMAL, "text": "回到柜台", "say": "先不换了，再看看。", "goto": "root"})
	return {"beat": PhoneCatalog.BEAT_BUILD, "value_shift": "手头的零碎材料 → 换成一件能穿上的装备",
		"text": "行，材料换装备，我这儿有几样现成的换法：交齐东西就直接给你拿货，不花信用。缺什么下头会写着。", "options": opts}


## 马站长常驻「问活 / 汇报进度」伪剧本：没新主线可接时也能在通讯录里问他当前进展（不写 completed 防刷）。
func _foreman_checkin_def() -> Dictionary:
	var ops := get_model(OperationsModel) as OperationsModel
	var phone := get_model(PhoneModel) as PhoneModel
	var s1 := ops.status("signal") if ops != null else "可接取"
	var s2 := ops.status("supply_line") if ops != null else "可接取"
	var line1 := _status_phrase("北岭老变电所电话线那趟活", s1)
	var line2 := _status_phrase("给家属院凑物资那件事", s2)
	var opts: Array = []
	if phone != null and is_call_open("main_signal_call") and s1 == "可接取":
		opts.append({"id": "to_signal", "tag": "主线", "tone": PhoneCatalog.TONE_SUPPLY,
			"text": "接下「去北岭修电话线」那趟活", "say": "马站长，北岭修电话线那活儿我接了，你细说说。", "action": "open_call", "target_call": "main_signal_call"})
	if phone != null and is_call_open("main_supply_call") and s2 == "可接取":
		opts.append({"id": "to_supply", "tag": "主线", "tone": PhoneCatalog.TONE_SUPPLY,
			"text": "接下「帮家属院凑物资」那趟活", "say": "家属院缺东西的事包我身上，马站长你说说具体要求。", "action": "open_call", "target_call": "main_supply_call"})
	opts.append({"id": "ok", "text": "「行，我心里有数了。」（挂断）", "say": "行，马站长，我心里有数了。", "action": "end", "outcome": "partial"})
	return {
		"contact": "foreman",
		"scope": PhoneCatalog.SCOPE_HUB,
		"title": "问马站长近况与活计",
		"teaser": "你拨通服务站值班室的号码，马站长的粗嗓门在那头接了起来。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": PhoneCatalog.BEAT_CLOSE, "value_shift": "确认手里的活计有着落",
				"text": "喂，小陈啊？我这会儿还在值班室填单子呢。你问活儿的事——%s；%s。有什么我能帮衬的你言语一声。" % [line1, line2],
				"options": opts,
			},
		},
	}


func _status_phrase(label_text: String, status: String) -> String:
	match status:
		"可接取":
			return "%s还压着没人接，正想找你" % label_text
		"进行中", "可领取":
			return "%s你已经应下了，跑完回来一趟就算交代" % label_text
		"已完成":
			return "%s已经办利索了，大家伙都念你的好" % label_text
	return "%s暂时轮不上" % label_text


func _promise_def(contact_id: String) -> Dictionary:
	var phone := get_model(PhoneModel) as PhoneModel
	if phone == null or not phone.promises.has(contact_id):
		return {}
	var p: Dictionary = phone.promises[contact_id]
	var item_id := String(p.get("item", "fuse"))
	var count: int = maxi(1, int(p.get("count", 1)))
	var item_name := String(LootCatalog.item_def(item_id).get("name", item_id))
	var credits: int = maxi(0, int(p.get("credits", 0)))
	return {
		"contact": contact_id,
		"scope": "any",
		"title": "兑现承诺 · %s" % item_name,
		"teaser": "你回拨电话，准备把答应好的东西交给对方。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": PhoneCatalog.BEAT_CLOSE, "value_shift": "承诺兑现",
				"text": "你还记着这茬呢？%s……说真的，当时那种情况下我也没想到你能办成。东西现在方便给我吗？" % String(p.get("note", "答应我的那批物资")),
				"options": [
					{"id": "fulfill", "tag": "交付", "tone": PhoneCatalog.TONE_SUPPLY,
						"text": "交付 %s ×%d（完成后 +%d 信用）" % [item_name, count, credits],
						"say": "答应你的 %s，我给你送过去，收好。" % item_name,
						"item": item_id, "count": count, "action": "end", "outcome": "success",
						"effects": {"credits": credits, "trust": 9}},
					{"id": "later", "tone": PhoneCatalog.TONE_NORMAL,
						"text": "东西还没凑齐，再宽限我几天（承诺继续保留）",
						"say": "东西还差一点儿，你再等我两天，凑齐了我第一时间打给你。",
						"action": "end", "outcome": "promised"},
				],
			},
		},
	}


func is_promise_call(call_id: String) -> bool:
	return call_id.begins_with(PROMISE_PREFIX)


## 剧本是否仍可接 / 回拨（已办结剧情电话不重复接；承诺未交付则可接）。
func is_call_open(call_id: String) -> bool:
	var phone := get_model(PhoneModel) as PhoneModel
	var def := call_def(call_id)
	if phone == null or def.is_empty():
		return false
	if is_promise_call(call_id):
		return phone.promises.has(call_id.substr(PROMISE_PREFIX.length()))
	if call_id == PhoneCatalog.FOREMAN_CHECKIN_ID or call_id == PhoneCatalog.TRADER_CALL_ID:
		return true
	return not phone.completed.has(call_id)


func start_node_for(def: Dictionary) -> String:
	return String(def.get("start", "root"))


func node_def(call_id: String, node_id: String) -> Dictionary:
	var def := call_def(call_id)
	var nodes: Variant = def.get("nodes", {})
	if not (nodes is Dictionary):
		return {}
	var raw: Variant = (nodes as Dictionary).get(node_id, null)
	if raw is Dictionary:
		return raw
	return {}


func node_text(call_id: String, node_id: String) -> String:
	return String(node_def(call_id, node_id).get("text", ""))


## 当前可用于电话求助 / 交易的物品来源：大厅 = 背包 + 仓库 + 货架 + 保险箱；局内 = 背包 + 保险箱。
## 顺序固定为 背包 → 仓库 → 货架 → 保险箱：扣物时先动背包，其次仓库与货架，最后才动保险箱里的保底物资。
func item_sources(context: String) -> Array[GridModel]:
	var out: Array[GridModel] = []
	var bag := get_model(BackpackModel) as BackpackModel
	var vault := get_model(VaultModel) as VaultModel
	var stash := get_model(StashModel) as StashModel
	var shelf := get_model(ShelfModel) as ShelfModel
	if bag != null:
		out.append(bag as GridModel)
	if context == PhoneCatalog.SCOPE_HUB and stash != null:
		out.append(stash as GridModel)
	if context == PhoneCatalog.SCOPE_HUB and shelf != null:
		out.append(shelf as GridModel)
	if vault != null:
		out.append(vault as GridModel)
	return out


func held_count(item_id: String, context: String = PhoneCatalog.SCOPE_HUB) -> int:
	var count := 0
	for grid: GridModel in item_sources(context):
		for item: Dictionary in grid.get_items():
			if String(item.get("def_id", "")) == item_id:
				count += 1
	return count


func credits_now() -> int:
	var ops := get_model(OperationsModel) as OperationsModel
	return ops.credits if ops != null else 0


func used_key(call_id: String, node_id: String, opt_id: String) -> String:
	return "%s:%s:%s" % [call_id, node_id, opt_id]


func _has_payload(opt: Dictionary) -> bool:
	var extra_items: Variant = opt.get("items", {})
	return (not (opt.get("effects", {}) as Dictionary).is_empty()) or int(opt.get("credits", 0)) > 0 \
		or String(opt.get("item", "")) != "" or (extra_items is Dictionary and not (extra_items as Dictionary).is_empty()) \
		or String(opt.get("action", "")) == "promise"


func can_place_reward(def_id: String, context: String) -> bool:
	if def_id.is_empty() or LootCatalog.item_def(def_id).is_empty():
		return false
	var inventory := get_system(InventorySystem) as InventorySystem
	var bag := get_model(BackpackModel) as BackpackModel
	if inventory == null or bag == null:
		return false
	if _spot_on(inventory, bag, def_id):
		return true
	if context == PhoneCatalog.SCOPE_HUB:
		var stash := get_model(StashModel) as StashModel
		if stash != null and _spot_on(inventory, stash, def_id):
			return true
	return false


func _spot_on(inventory: InventorySystem, grid: GridModel, def_id: String) -> bool:
	if inventory.find_free_spot(grid, def_id).x >= 0:
		return true
	return inventory.find_free_spot(grid, def_id, -1, true).x >= 0


## 检查选项此刻是否可选；不可选返回玩家可读原因（UI 把该项显示为灰置 + 原因，不隐藏，方便玩家知道能怎么帮）。
func unavailable_reason(call_id: String, node_id: String, opt: Dictionary, context: String) -> String:
	var phone := get_model(PhoneModel) as PhoneModel
	if phone == null:
		return "通讯模块不可用"
	var opt_id := String(opt.get("id", ""))
	if phone.used_options.has(used_key(call_id, node_id, opt_id)) and _has_payload(opt):
		return "该处理方式已执行过"
	var cond: Variant = opt.get("condition", {})
	if cond is Dictionary and not (cond as Dictionary).is_empty():
		var c: Dictionary = cond
		if c.has("phone_flag") and not phone.flags.has(String(c["phone_flag"])):
			return "缺少前置线索"
		if c.has("not_phone_flag") and phone.flags.has(String(c["not_phone_flag"])):
			return "该项已经处理过"
		if c.has("trust_min") and phone.trust_of(phone.contact_id) < int(c["trust_min"]):
			return "交情不足（需 %d）" % int(c["trust_min"])
		if c.has("task_done"):
			var ops := get_model(OperationsModel) as OperationsModel
			var tstatus := ops.status(String(c["task_done"])) if ops != null else "不存在"
			if not (tstatus in ["可领取", "已完成"]):
				return "前置工作尚未完成"
	var item_id := String(opt.get("item", ""))
	var count: int = maxi(1, int(opt.get("count", 1)))
	if not item_id.is_empty():
		if LootCatalog.item_def(item_id).is_empty():
			return "未知物资编号"
		var have := held_count(item_id, context)
		if have < count:
			return "缺少 %s（%d/%d）" % [String(LootCatalog.item_def(item_id).get("name", item_id)), have, count]
	var extra_cost: Variant = opt.get("items", {})
	if extra_cost is Dictionary:
		for iid: Variant in extra_cost:
			var need_id := String(iid)
			var need_count: int = maxi(1, int(extra_cost[iid]))
			if LootCatalog.item_def(need_id).is_empty():
				return "未知物资编号"
			var have_extra := held_count(need_id, context)
			if have_extra < need_count:
				return "缺少 %s（%d/%d）" % [String(LootCatalog.item_def(need_id).get("name", need_id)), have_extra, need_count]
	var credit_cost: int = maxi(0, int(opt.get("credits", 0)))
	if credit_cost > credits_now():
		return "信用不足（需 %d）" % credit_cost
	var effects: Dictionary = {}
	var raw_effects: Variant = opt.get("effects", {})
	if raw_effects is Dictionary:
		effects = raw_effects
	var give_id := String(effects.get("give", ""))
	if not give_id.is_empty() and not can_place_reward(give_id, context):
		return "背包空间不足，无法接收 %s" % String(LootCatalog.item_def(give_id).get("name", give_id))
	if String(opt.get("action", "")) == "promise":
		var p: Variant = opt.get("promise", {})
		if not (p is Dictionary) or String((p as Dictionary).get("item", "")).is_empty():
			return "承诺配置有误"
		if phone.promises.has(phone.contact_id):
			return "此联系人已有一笔待兑现承诺"
	var action_now := String(opt.get("action", ""))
	if action_now == "accept_task":
		var ops_a := get_model(OperationsModel) as OperationsModel
		var task_id := String(opt.get("task", ""))
		if ops_a == null or task_id.is_empty() or ops_a.status(task_id) != "可接取":
			return "工作已接取或尚未到接的时候"
	if action_now == "open_call" and not is_call_open(String(opt.get("target_call", ""))):
		return "这趟活现在接不了"
	return ""


## 当前节点的完整选项数组（含不可选项，字段附带 disabled / reason / action / option_id）。
func options_for(call_id: String, node_id: String, context: String = "") -> Array[Dictionary]:
	var phone := get_model(PhoneModel) as PhoneModel
	var ctx := context if not context.is_empty() else (phone.origin if phone != null else PhoneCatalog.SCOPE_HUB)
	var out: Array[Dictionary] = []
	var raw: Variant = node_def(call_id, node_id).get("options", [])
	if not (raw is Array):
		return out
	for entry: Variant in raw:
		if not (entry is Dictionary):
			continue
		var opt: Dictionary = (entry as Dictionary).duplicate(true)
		var opt_id := String(opt.get("id", ""))
		var action := String(opt.get("action", ""))
		if action.is_empty():
			action = "goto" if opt.has("goto") else "end"
		var reason := unavailable_reason(call_id, node_id, opt, ctx)
		opt["option_id"] = opt_id
		opt["action"] = action
		opt["disabled"] = not reason.is_empty()
		opt["reason"] = reason
		opt["tag"] = String(opt.get("tag", ""))
		opt["tone"] = String(opt.get("tone", PhoneCatalog.TONE_NORMAL))
		out.append(opt)
	return out


func find_option(call_id: String, node_id: String, option_id: String, context: String = "") -> Dictionary:
	for opt: Dictionary in options_for(call_id, node_id, context):
		if String(opt.get("option_id", "")) == option_id and not bool(opt.get("disabled", false)):
			return opt
	return {}


## 大厅随机 / 自动来电选号：跳过已办结、已在响铃 / 队列 / 未接箱、前置 flag 不满足的剧本。
func pick_hub_call() -> String:
	var phone := get_model(PhoneModel) as PhoneModel
	var ops := get_model(OperationsModel) as OperationsModel
	if phone == null:
		return ""
	# 1) 终局来电：已有一定数量办结记录（帮助别人的人生痕迹）且尚未接过终局电话
	if is_call_open(PhoneCatalog.FINAL_CALL_ID) and phone.completed.size() >= PhoneCatalog.FINAL_CALL_MIN_COMPLETED:
		if not _pending_elsewhere(phone, PhoneCatalog.FINAL_CALL_ID):
			return PhoneCatalog.FINAL_CALL_ID
	# 2) 主要任务优先由大厅电话接取：有可接主线时优先派马站长来电
	if ops != null:
		for main_id: String in PhoneCatalog.MAIN_CALL_ORDER:
			var task_id := String(PhoneCatalog.MAIN_TASK_FOR_CALL.get(main_id, ""))
			if task_id.is_empty() or ops.status(task_id) != "可接取" or not is_call_open(main_id):
				continue
			if not _pending_elsewhere(phone, main_id):
				return main_id
	# 3) 借款回访等带 flag 的回访与日常解忧来电
	for call_id: String in PhoneCatalog.HUB_ORDER:
		var def := call_def(call_id)
		if def.is_empty() or not is_call_open(call_id):
			continue
		var flag := String(def.get("require_flag", ""))
		if not flag.is_empty() and not phone.flags.has(flag):
			continue
		if _pending_elsewhere(phone, call_id):
			continue
		return call_id
	return ""


func _pending_elsewhere(phone: PhoneModel, target_call: String) -> bool:
	return phone.call_id == target_call or phone.has_queue_call(target_call) or phone.inbox_index_for_call(target_call) >= 0


## 事件触发选号：trigger 为 "hub" 走大厅池，否则查 PhoneCatalog.TRIGGERS。
func pick_trigger_call(trigger: String) -> String:
	if trigger == "hub":
		return pick_hub_call()
	var phone := get_model(PhoneModel) as PhoneModel
	if phone == null:
		return ""
	for call_id: String in PhoneCatalog.trigger_calls(trigger):
		if not is_call_open(call_id):
			continue
		if phone.call_id == call_id or phone.has_queue_call(call_id) or phone.inbox_index_for_call(call_id) >= 0:
			continue
		return call_id
	return ""


## 从队列取下一个适合当前 context 且仍可接的 call_id（纯查询，不移除，由命令移除）。
func peek_queued_call(context: String) -> String:
	var phone := get_model(PhoneModel) as PhoneModel
	if phone == null:
		return ""
	for entry: Dictionary in phone.queue:
		if String(entry.get("context", PhoneCatalog.SCOPE_HUB)) != context:
			continue
		var call_id := String(entry.get("call_id", ""))
		if is_call_open(call_id):
			return call_id
	return ""


## 通讯录里点某位联系人时，找到此刻可与之通话的剧本（承诺 > 未接箱 > 队列 > 大厅未办结事件）。
func actionable_call_for_contact(contact_id: String, context: String) -> String:
	var phone := get_model(PhoneModel) as PhoneModel
	if phone == null or PhoneCatalog.contact(contact_id).is_empty():
		return ""
	if phone.promises.has(contact_id):
		return PROMISE_PREFIX + contact_id
	for entry: Dictionary in phone.inbox:
		if String(entry.get("contact_id", "")) == contact_id and is_call_open(String(entry.get("call_id", ""))):
			return String(entry.get("call_id", ""))
	for entry: Dictionary in phone.queue:
		var qid := String(entry.get("call_id", ""))
		if String(call_def(qid).get("contact", "")) == contact_id and is_call_open(qid):
			return qid
	if context == PhoneCatalog.SCOPE_HUB:
		for main_id: String in PhoneCatalog.MAIN_CALL_ORDER:
			var mdef := call_def(main_id)
			if String(mdef.get("contact", "")) != contact_id or not is_call_open(main_id):
				continue
			if actionable_main_status(main_id):
				return main_id
		for call_id: String in PhoneCatalog.HUB_ORDER:
			var def := call_def(call_id)
			if String(def.get("contact", "")) != contact_id or not is_call_open(call_id):
				continue
			var flag := String(def.get("require_flag", ""))
			if flag.is_empty() or phone.flags.has(flag):
				return call_id
		if contact_id == "foreman":
			return PhoneCatalog.FOREMAN_CHECKIN_ID
		if contact_id == PhoneCatalog.TRADER_CONTACT:
			return PhoneCatalog.TRADER_CALL_ID
	return ""


func actionable_main_status(call_id: String) -> bool:
	var task_id := String(PhoneCatalog.MAIN_TASK_FOR_CALL.get(call_id, ""))
	if task_id.is_empty():
		return false
	var ops := get_model(OperationsModel) as OperationsModel
	return ops != null and ops.status(task_id) == "可接取"


func context_of_call(call_id: String, fallback: String) -> String:
	if is_promise_call(call_id):
		return fallback
	var scope := String(call_def(call_id).get("scope", fallback))
	return PhoneCatalog.SCOPE_RAID if scope == PhoneCatalog.SCOPE_RAID else PhoneCatalog.SCOPE_HUB
