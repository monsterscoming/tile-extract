class_name TradeNeutralCommand
extends GxCommand
## 意图：站到和平中立者旁边（曼哈顿距离 <= 1）与它交易：固定花 1 回合 + 交出 1 件指定标签的背包物品，
## 换 1 件目标档位的物品（随机一件，直接塞进背包；背包放不下则整个拒绝、不扣物品不扣回合）。
## 每局限 `trade.stock` 次（货换完就拒绝）。交易对象不存在 / 已离开和平状态 / 不邻接 / 不在玩家回合 → 无效。
## 成功交易后与其它行动一样进入敌方阶段（存活敌人照常行动；滞重状态照常减 1）。
## 交易本身不激怒中立者（只有打到它 / 它的同类才激怒）。

var _neutral_id: int


func _init(neutral_id: int) -> void:
	_neutral_id = neutral_id


func _on_execute() -> void:
	var model := get_model(BattleModel) as BattleModel
	var backpack := get_model(BackpackModel) as BackpackModel
	var loot_model := get_model(LootModel) as LootModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if model == null or backpack == null or loot_model == null or inventory == null:
		return
	if model.phase != "player":
		return
	var neutral: Dictionary = model.neutral_by_id(_neutral_id)
	if neutral.is_empty():
		return
	var npos: Vector2i = neutral.get("pos", Vector2i.ZERO)
	if absi(npos.x - model.player_pos.x) + absi(npos.y - model.player_pos.y) > 1:
		return
	var def: Dictionary = NeutralCatalog.neutral(String(neutral.get("type", "")))
	var trade: Dictionary = def.get("trade", {})
	if trade.is_empty():
		return
	var nname: String = String(def.get("name", "中立者"))
	var stock: int = int(neutral.get("stock", 0))
	var traded: int = int(neutral.get("traded", 0))
	if traded >= stock:
		send_event(BattleLogEvent.create("%s 的货已经换完了。" % nname, "info"))
		return
	var want_tag: String = String(trade.get("tag", "消耗品"))
	var give_tier: String = String(trade.get("gives", "green"))
	var pool: Array[String] = LootCatalog.items_of_tier(give_tier)
	if pool.is_empty():
		return
	# 找背包里第一件符合标签的物品（交给中立者）
	var consumed: Dictionary = {}
	for item: Dictionary in backpack.get_items():
		var item_def: Dictionary = LootCatalog.item_def(String(item.get("def_id", "")))
		if String(item_def.get("tag", "")) == want_tag:
			consumed = item
			break
	if consumed.is_empty():
		send_event(BattleLogEvent.create("%s 只收%s（背包里没有）。" % [nname, want_tag], "info"))
		return
	var uid: int = int(consumed.get("uid", -1))
	var consumed_name: String = String(LootCatalog.item_def(String(consumed.get("def_id", ""))).get("name", "物品"))
	backpack.remove_by_uid(uid)
	var give_id: String = pool[loot_model.rng.randi_range(0, pool.size() - 1)]
	if not inventory.auto_place(backpack, {"uid": loot_model.new_uid(), "def_id": give_id}):
		# 放不下：退回原物品，整个交易不成立（不扣回合）
		backpack.add_item(consumed)
		send_event(BattleLogEvent.create("背包放不下换来的东西，%s 没有收你的%s。" % [nname, consumed_name], "info"))
		return
	model.remove_loadout_by_uid(uid)
	model.set_neutral_traded(_neutral_id, traded + 1)
	var give_name: String = String(LootCatalog.item_def(give_id).get("name", give_id))
	send_event(BattleLogEvent.create("交易：交出【%s】→ 换得【%s】（%s 还剩 %d 件货）" % [consumed_name, give_name, nname, stock - traded - 1], "trade"))
	if model.in_raid():
		send_command(AdvanceRaidCommand.new())
		return
	model.set_turn(model.turn + 1)
	model.tick_statuses()
	model.begin_enemy_phase()
	if model.enemy_count() == 0:
		model.set_phase("win")
		send_event(BattleLogEvent.create("胜利！所有敌人清空。", "win"))
