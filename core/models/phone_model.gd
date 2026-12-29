class_name PhoneModel
extends GxModel
## 电话会话与通讯录状态（会话内保留，跨大厅 / 战斗场景不丢失；退出程序不持久化）。
## state：idle（无电话界面）/ ringing（左侧响铃卡，未接通）/ active（已接通文字通话，世界静止）/
##        directory（玩家主动打开的通讯录，可回拨待办来电与兑现承诺）。
## 本模型绝不读写 BattleModel.turn；电话系统的所有变更只能由 Phone 命令触发。

const STATE_IDLE := "idle"
const STATE_RINGING := "ringing"
const STATE_ACTIVE := "active"
const STATE_DIRECTORY := "directory"

const MAX_QUEUE := 4
const MAX_INBOX := 12
const MAX_HISTORY := 30

var state: String = STATE_IDLE
var call_id: String = ""
var contact_id: String = ""
var node_id: String = ""
## 上游分支写入的待定结局（success / partial / failed），到达「合」节点点结束时继承。
var pending_outcome: String = "success"
## 宏愿「让世界少一些遗憾」记录：以 success 办结的电话故事数（跨大厅与局内累计，会话内保留）。
var eased_regrets: int = 0
## 当前会话场景上下文："hub" / "raid"。
var origin: String = "hub"
## 当前通话的对话流：{speaker, text, side ("them"/"me"/"system")}。
var transcript: Array[Dictionary] = []

## 等待响铃的队列项：{call_id, context}。不同场景上下文只在本场景自动弹出（另一场景回来自动再响）。
var queue: Array[Dictionary] = []
## 未接 / 主动挂断留存的待办通讯：{call_id, contact_id, node_id, title}（可在通讯录里稍后回拨继续）。
var inbox: Array[Dictionary] = []
## 已办结通话记录：{call_id, contact_id, outcome, title}。
var history: Array[Dictionary] = []

## 各联系人信任度（0–100）；初始取 PhoneCatalog.default_trust。
var trust: Dictionary = {}
## 已办结剧情电话：call_id -> outcome（"promised" 表示已约好后续交付，源剧情不再随机重拨）。
var completed: Dictionary = {}
## 已执行过、带代价或收益的选项 key（"call:node:option"），防止反复刷奖励。
var used_options: Dictionary = {}
## 跨大厅与局内保留的剧情标记（如 "harbor_loan"）。
var flags: Dictionary = {}
## 各联系人待兑现的承诺：contact_id -> {item, count, credits, note, source_call}。
var promises: Dictionary = {}
## 本局内已经触发过的环境来电标签（每次进新局重置），避免同一事件反复插话。
var raid_triggers_fired: Dictionary = {}

var revision := GxBindableProperty.new(0)


func notify_changed() -> void:
	revision.set_value(int(revision.get_value()) + 1)


func in_conversation() -> bool:
	return state == STATE_ACTIVE


func has_session() -> bool:
	return state != STATE_IDLE


func trust_of(id: String) -> int:
	if trust.has(id):
		return int(trust[id])
	return int(PhoneCatalog.contact(id).get("default_trust", 50))


func unread_count() -> int:
	return inbox.size() + queue.size() + (1 if state == STATE_RINGING else 0)


func inbox_index_for_call(target_call_id: String) -> int:
	for i: int in range(inbox.size()):
		if String(inbox[i].get("call_id", "")) == target_call_id:
			return i
	return -1


func has_queue_call(target_call_id: String) -> bool:
	for entry: Dictionary in queue:
		if String(entry.get("call_id", "")) == target_call_id:
			return true
	return false


## 进入响铃态（未接通；不记开场正文到对话流，只展示 teaser）。由命令调用。
func begin_ringing(target_call_id: String, id_contact: String, start_node: String, context: String) -> void:
	state = STATE_RINGING
	call_id = target_call_id
	contact_id = id_contact
	node_id = start_node
	origin = context
	pending_outcome = "success"
	transcript.clear()


## 接通并进入指定节点：把节点正文追加进文字信道。resumed = true 时先补一条重连提示。
func connect_to_node(target_call_id: String, id_contact: String, target_node: String, speaker: String, text: String, context: String, resumed: bool = false) -> void:
	state = STATE_ACTIVE
	call_id = target_call_id
	contact_id = id_contact
	node_id = target_node
	origin = context
	pending_outcome = "success"
	if resumed:
		transcript.clear()
		add_transcript("信道", "信号已重新接通，继续刚才的话题。", "system")
	add_transcript(speaker, text, "them")


func append_player_choice(text: String) -> void:
	add_transcript("你", text, "me")


func advance_to_node(target_node: String, speaker: String, text: String) -> void:
	node_id = target_node
	add_transcript(speaker, text, "them")


func clear_session() -> void:
	state = STATE_IDLE
	call_id = ""
	contact_id = ""
	node_id = ""
	transcript.clear()


func add_trust(id: String, delta: int) -> void:
	if id.is_empty() or delta == 0:
		return
	trust[id] = clampi(trust_of(id) + delta, 0, 100)


func add_transcript(speaker: String, text: String, side: String) -> void:
	if text.is_empty():
		return
	transcript.append({"speaker": speaker, "text": text, "side": side})
	while transcript.size() > 40:
		transcript.pop_front()


func push_inbox(target_call_id: String, id_contact: String, saved_node: String, title: String) -> void:
	if target_call_id.begins_with("promise_"):
		return
	if inbox_index_for_call(target_call_id) >= 0:
		return
	inbox.insert(0, {
		"call_id": target_call_id,
		"contact_id": id_contact,
		"node_id": saved_node,
		"title": title,
	})
	while inbox.size() > MAX_INBOX:
		inbox.pop_back()


func push_history(target_call_id: String, id_contact: String, outcome: String, title: String) -> void:
	history.append({"call_id": target_call_id, "contact_id": id_contact, "outcome": outcome, "title": title})
	while history.size() > MAX_HISTORY:
		history.pop_front()


## 开新一局（SetupBattleCommand）：重置局内触发节流，并把局内残留队列清掉；
## 大厅待接队列保留，回大厅后再响。由命令层调用。
func reset_raid_session() -> void:
	raid_triggers_fired.clear()
	for i: int in range(queue.size() - 1, -1, -1):
		if String(queue[i].get("context", PhoneCatalog.SCOPE_HUB)) == PhoneCatalog.SCOPE_RAID:
			queue.remove_at(i)
