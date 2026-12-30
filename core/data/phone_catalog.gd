class_name PhoneCatalog
extends RefCounted
## 电话通讯录与来电剧本数据表（纯静态数据；不同步 Notion，本地维护）。
## 世界观：1993 年中国南方工矿小城「云岭」——云岭矿务局家属院、综合服务站、邮电支局、公用电话、BP 机与书信。
## 主角：陈默（街坊称「小陈」），综合服务站机电维修工。
## 主题：拯救 / 解忧。帮别人接住难处，但主角自己的遗憾全程不明说；只在极轻的动作停顿、旧号码、小调与旧物件里藏针，
##       直到终局也只让玩家隐约觉得「和某位亲人有关」，不给姓名、不给经过、不解决遗憾。
## 四拍字段：beat（起/承/转/合）+ value_shift（本拍细微价值变化）。全部电话动作 0 回合。

const TONE_SUPPLY := "supply"
const TONE_WORDS := "words"
const TONE_RELAY := "relay"
const TONE_PAY := "pay"
const TONE_DANGER := "danger"
const TONE_NORMAL := "normal"

const BEAT_OPEN := "起"
const BEAT_BUILD := "承"
const BEAT_TURN := "转"
const BEAT_CLOSE := "合"

const SCOPE_HUB := "hub"
const SCOPE_RAID := "raid"

const PHONE_KEY := KEY_C

## 终局来电与常驻问活伪剧本常量
const FINAL_CALL_ID := "final_unlisted_call"
const FINAL_CALL_MIN_COMPLETED := 3
const FOREMAN_CHECKIN_ID := "foreman_checkin"
## 电话交易员（信托商店）：动态交易伪剧本，不进 CALLS；通讯录常驻、可反复拨通。
const TRADER_CONTACT := "trader"
const TRADER_CALL_ID := "trader_trade"

## 主线派活电话（主要任务由大厅电话接取；与委托板撤离指标双轨）
const MAIN_CALL_ORDER := ["main_signal_call", "main_supply_call"]
const MAIN_TASK_FOR_CALL := {
	"main_signal_call": "signal",
	"main_supply_call": "supply_line",
}

const CORE_THEME := {
	"city": "云岭矿区",
	"year": "一九九三",
	"protagonist": "陈默",
	"principle": "别人的难处，能搭把手就搭把手。",
	"note": "遗憾不明说原则：任何人（包括旁白）都不正面解释陈默当年经历了什么、失去的是谁；只写可见的动作、停顿与旧物件。",
}

const CONTACT_ORDER := ["foreman", "mole", "sister_ash", "sparks", "harbor", "broker", "dispatch", "trader"]

## freq 字段存放号码与线路说明（PhoneLayer 原样显示，不加「频段」前缀）
const CONTACTS := {
	"foreman": {
		"name": "马站长",
		"role": "综合服务站站长 / 派活的老熟人",
		"glyph": "马",
		"color": Color(0.95, 0.76, 0.32),
		"freq": "号码 3127 · 服务站值班室",
		"note": "粗嗓门、急性子，嘴上只说派活心里惦记年轻人。主线工作主要经他的电话派下来。",
		"default_trust": 62,
	},
	"mole": {
		"name": "老鼹鼠·老许",
		"role": "防空洞收旧货的独居老头",
		"glyph": "许",
		"color": Color(0.52, 0.82, 0.76),
		"freq": "号码 2489 · 南巷公用电话",
		"note": "在旧防空洞和下水道边收废铜烂纸过了半辈子，儿子儿媳去广东打工，孙子留在乡下。怕黑、嘴碎、心善。",
		"default_trust": 55,
	},
	"sister_ash": {
		"name": "林护士·兰姐",
		"role": "矿区卫生院外科护士",
		"glyph": "兰",
		"color": Color(0.92, 0.52, 0.46),
		"freq": "号码 2091 · 矿区卫生院",
		"note": "手脚麻利、说话直，下夜班还在家里给看不起大医院的外乡人缝针换药。心硬嘴软。",
		"default_trust": 58,
	},
	"sparks": {
		"name": "家电铺·小芳",
		"role": "文化宫对面个体家电维修铺",
		"glyph": "芳",
		"color": Color(0.98, 0.84, 0.38),
		"freq": "号码 3642 · 维修铺座机",
		"note": "修彩电、录像机、收录机的一把好手，爱看《大众电视》，说话快、死要面子，攒钱想买台燕舞收录机。",
		"default_trust": 56,
	},
	"harbor": {
		"name": "老班长·陈伯",
		"role": "江边码头装卸队老工人",
		"glyph": "陈",
		"color": Color(0.56, 0.84, 0.56),
		"freq": "号码 2085 · 码头传达室",
		"note": "在矿上干了三十年又转到码头带装卸班，硬骨头讲义气，最见不得手下兄弟吃亏。",
		"default_trust": 52,
	},
	"broker": {
		"name": "皮包老白",
		"role": "跑买卖倒批文的中间人",
		"glyph": "白",
		"color": Color(0.80, 0.68, 0.95),
		"freq": "BP机转呼 · 汉显留 8814",
		"note": "夹人造革皮包、腰间别 BP 机的信息掮客，三句话离不开门路，可有些地方心还软着。",
		"default_trust": 40,
	},
	"dispatch": {
		"name": "邮电方姐",
		"role": "云岭邮电支局话务员",
		"glyph": "方",
		"color": Color(0.72, 0.88, 0.84),
		"freq": "号码 112 转 · 邮电总机",
		"note": "在总机绿灯罩台灯下接转长途线路十几年，声音稳、记性太好——有些话她知道，但从不多嘴。",
		"default_trust": 60,
	},
	# 电话交易员：回收物资、求购装备与常用物资、以物换物（动态交易伪剧本，不写 completed）
	"trader": {
		"name": "信托商店·老周",
		"role": "信托商店掌柜 / 回收旧货与换购装备",
		"glyph": "周",
		"color": Color(0.84, 0.72, 0.48),
		"freq": "号码 3386 · 矿区信托商店柜台",
		"note": "收旧货、卖旧装备的信托商店掌柜。带回来的闲货他按成色回收，柜台里的旧装备也能用信用或材料换。",
		"default_trust": 50,
	},
	# 终局一次性来电人（不进通讯录常驻列表）
	"stranger": {
		"name": "公用电话亭 · 陌生女人",
		"role": "外地长途 · 号码不详",
		"glyph": "外",
		"color": Color(0.88, 0.84, 0.74),
		"freq": "长途台转接 · 投币电话",
		"note": "只出现过一次的声音。",
		"default_trust": 50,
	},
}

## 大厅日常来电池（主线派活电话与终局由 PhoneSystem.pick_hub_call 优先处理）
const HUB_ORDER := [
	"hub_harbor_repay",
	"hub_mole_pump",
	"hub_ash_triage",
	"hub_sparks_tower",
	"hub_harbor_wage",
	"hub_broker_auction",
	"hub_dispatch_audit",
]

const TRIGGERS := {
	"hub": HUB_ORDER,
	"alert": ["raid_first_alert"],
	"sub_enter": ["raid_sub_signal"],
	"portal_link": ["raid_portal_open"],
	"device_hit": ["raid_device_shock"],
}

const BATTLE_LOG_TRIGGERS := {
	"alert": "alert",
	"sub_enter": "sub_enter",
	"portal_link": "portal_link",
}

const _CLOSE_END := {"id": "end", "text": "挂断电话", "tone": TONE_NORMAL, "action": "end"}

const CALLS := {
	# ---------------------------------------------------------------- 主线派活电话（主要任务由大厅电话接取）
	"main_signal_call": {
		"contact": "foreman",
		"scope": SCOPE_HUB,
		"title": "马站长派活 · 北岭的电话线",
		"teaser": "服务站值班室的电话打过来了。马站长的嗓门在电流声里震得嗡嗡响，说北岭老变电所的电话断了线。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "傍晚家属院的日常 → 一担子推不掉的公家活",
				"text": "小陈？我老马！北岭老变电所那条下井的磁石电话线断了，底下两个检修班跟地面说不上话，调度室急得直转。矿上让咱们服务站派人跑一趟把线接通——我想来想去，手脚利索又胆大心细的，就你最合适。这活儿你接不接？",
				"options": [
					{"id": "accept_direct", "tag": "接活", "tone": TONE_SUPPLY, "text": "「马站长，这活儿我接了。」（接取主线工作，追踪撤离目标）", "say": "马站长，这活儿我接了。你跟我说说要注意啥。", "action": "accept_task", "task": "signal", "goto": "accepted", "outcome": "success"},
					{"id": "ask_detail", "tag": "追问", "tone": TONE_WORDS, "text": "“那一片现在到底是个什么情况？”", "say": "马站长，别光顾着派活。北岭那片现在是什么情形，你先跟我说实话。", "goto": "brief_work"},
					{"id": "think_more", "text": "“让我先准备一下，回头给您回话。”（暂不挂断任务）", "say": "马站长，我先看看手头的工具齐不齐，一会儿再回您。", "goto": "defer_note"},
				],
			},
			"brief_work": {
				"beat": BEAT_BUILD, "value_shift": "以为是换个闸刀的小修 → 北岭老巷道年久失修的真实麻烦",
				"text": "麻烦就麻烦在路不好走：前阵子雨水倒灌，两条老巷道口子塌了一半，里头潮气重，碰着锈铁架子就得小心。线头就在变电所外间的木线轴上，接上总闸试出通话声就算成。带上手电筒和结实点的工具，别空着手进。",
				"options": [
					{"id": "continue_detail", "tag": "追问", "tone": TONE_WORDS, "text": "“那为什么非找我？站里没别人了？”", "say": "马站长，咱服务站也不是只剩我一个，怎么单单点我的将？", "goto": "why_others"},
					{"id": "accept_from_brief", "tag": "接活", "tone": TONE_SUPPLY, "text": "听明白了，直接接下这趟活", "say": "明白了。活儿我应下了，我这就整工具包。", "action": "accept_task", "task": "signal", "goto": "accepted", "outcome": "success"},
				],
			},
			"why_others": {
				"beat": BEAT_TURN, "value_shift": "公家的普通差事 → 别人不敢去，是因为废巷道里混着偷废铜的人",
				"text": "（马站长在电话那头干咳了一声，声音压低了些）实话跟你说，我先叫了小赵，小赵一听说是北岭老巷道，头摇得跟拨浪鼓似的。那地方塌归塌，可还是有人打着手电进去偷拆废电缆卖铜，黑灯瞎火碰上了谁都不讲理。我叫你去是信你不会跟人硬顶——能绕就绕，东西接不通都不要紧，人得囫囵个儿给我回来。",
				"options": [
					{"id": "accept_after_truth", "tag": "接活", "tone": TONE_SUPPLY, "text": "「我记住了，不跟人硬碰。这活儿我去。」（接取主线）", "say": "您这句话我记住了，能绕我就绕，绝不跟人硬碰。这活儿我去。", "action": "accept_task", "task": "signal", "goto": "accepted", "outcome": "success"},
					{"id": "back_think", "text": "“我再想想，过会儿回您。”", "say": "马站长，事关安全我再掂量一下，晚点回您话。", "goto": "defer_note"},
				],
			},
			"accepted": {
				"beat": BEAT_CLOSE, "value_shift": "接下公家的托付 → 目标清清楚楚，人也多了一份小心",
				"text": "好小子！我就知道你痛快！我已经把任务派到你名下了（委托板「主线」里能看到目标与追踪）。记住三件事：手电电池备足、带回来的东西装稳当、到了外面电话线一通就原路往回撤。忙完回家自己下碗热汤面，别对付！",
				"options": [{"id": "end", "text": "「行，等我消息。」（挂断电话）", "tone": TONE_NORMAL, "action": "end", "outcome": "success"}],
			},
			"defer_note": {
				"beat": BEAT_CLOSE, "value_shift": "没有立刻拍板 → 活儿还在桌上给你留着",
				"text": "成，不急你这一分钟。活儿我先给你在板上留着，你要想接了，打服务站值班室 3127 找我，或者等我有空再打给你。工具包该补的补，别省那几毛钱电池。",
				"options": [{"id": "end", "text": "挂断电话（主线仍可在通讯录找马站长接取）", "tone": TONE_NORMAL, "action": "close"}],
			},
		},
	},

	"main_supply_call": {
		"contact": "foreman",
		"scope": SCOPE_HUB,
		"title": "马站长派活 · 家属院的紧缺物资",
		"teaser": "马站长又打来电话。这一回他的声音不像派公差那么硬，末了还叹了一口气。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "线路修通的人情热乎 → 家属院实打实缺东西的难处",
				"text": "小陈，北岭的线一通，井下几个班组都把你夸上天了。可这刚挂完公家的电话，我这心里还有件事放不下：天说冷就冷了，家属院好几户困难职工家里缺煤炉管件、缺手电电池这些日杂，供销社又要票又要排队。北坡老库房那边还压着一批旧物资，你能不能去搜罗搜罗，凑五件能用的带回来？",
				"options": [
					{"id": "accept_direct", "tag": "接活", "tone": TONE_SUPPLY, "text": "「没问题，五件物资我去凑。」（接取主线工作）", "say": "马站长，五件物资我去凑，办完带回来给你过目。", "action": "accept_task", "task": "supply_line", "goto": "accepted", "outcome": "success"},
					{"id": "ask_detail", "tag": "追问", "tone": TONE_WORDS, "text": "“老库房里都有些什么？要凑哪类东西？”", "say": "那处老库房平时没人管吗？主要找哪些东西最急？", "goto": "brief_work"},
					{"id": "think_more", "text": "“我先把手头这单收了尾再说。”", "say": "马站长，我先把眼前这包东西整理好，晚点儿给您准信。", "goto": "defer_note"},
				],
			},
			"brief_work": {
				"beat": BEAT_BUILD, "value_shift": "觉得凑五件东西不难 → 库房里翻找费时又有险",
				"text": "老库房里积压的多是些废铜烂铁、旧线轴、纸箱零件，真正干净能用的得你自己一件件翻。那地方门面虽小，后头的棚子塌了半边，进去的人不少，有捡破烂的，也有专挑值钱铁件下手的。你不用非找齐什么固定牌子，只要带回五件新物资，我在板上照单收账！",
				"options": [
					{"id": "continue_detail", "tag": "追问", "tone": TONE_WORDS, "text": "“这是公家要的，还是给具体哪几户？”", "say": "这批东西是公家调拨，还是直接分给哪几户人家？", "goto": "why_others"},
					{"id": "accept_from_brief", "tag": "接活", "tone": TONE_SUPPLY, "text": "直接应下这差事", "say": "成，这事我接了，五件东西一件不会少。", "action": "accept_task", "task": "supply_line", "goto": "accepted", "outcome": "success"},
				],
			},
			"why_others": {
				"beat": BEAT_TURN, "value_shift": "以为是服务站走形式的统计 → 是马站长自己偷偷垫了人情想帮那几户人",
				"text": "（马站长沉默了一下，像是不太习惯把话说软）……后巷那三家，一家男人工伤躺床上半年了，一家女人下岗刚领着孩子回娘家住。公家的条子报上去得走两个月。我老马把站里攒的废纸板卖了先垫了一点，剩下的缺口得靠咱们自己跑。你别往外说，就当我让你帮我老马个人的忙。",
				"options": [
					{"id": "accept_after_truth", "tag": "接活", "tone": TONE_WORDS, "text": "「您都做到这份上了，这五件我给您背回来。」（接取主线）", "say": "您都把话说到这份上了，别说是五件，就是再沉点我也给您背回来。这活我接了。", "action": "accept_task", "task": "supply_line", "goto": "accepted", "outcome": "success"},
					{"id": "back_think", "text": "“我安排一下背包就过去，先回话给您。”", "say": "马站长，我回去把背包腾开就来接这活，您放心。", "goto": "defer_note"},
				],
			},
			"accepted": {
				"beat": BEAT_CLOSE, "value_shift": "帮忙跑一趟 → 那几户人家这个冬天多了一点热气",
				"text": "……唉，好，好。任务我派给你了，委托板主线那栏你追踪上。不用非挑多值钱的，只要完整、干净、人家用得上就行。凑够五件平安带回来，剩下的分发给谁我来跑——你这趟省了我的大难了，小陈。",
				"options": [{"id": "end", "text": "「马站长您放心。」（挂断电话）", "tone": TONE_NORMAL, "action": "end", "outcome": "success"}],
			},
			"defer_note": {
				"beat": BEAT_CLOSE, "value_shift": "暂缓接活 → 马站长把这份信任留在电话这头",
				"text": "行，你忙你的。想通了打 3127 找我就行，或者来站里当面跟我说。这几天降温快，你自己在库里跑也披件厚衣裳。",
				"options": [{"id": "end", "text": "挂断电话", "tone": TONE_NORMAL, "action": "close"}],
			},
		},
	},

	# ---------------------------------------------------------------- 终局来电（不明示亲人身份、不解决遗憾）
	"final_unlisted_call": {
		"contact": "stranger",
		"scope": SCOPE_HUB,
		"title": "没留号码的电话",
		"theme_note": "终局来电：把玩家的期待推到最高（以为旧号码会揭开往事），再用一次「打错了/硬币不够」挂断，保留彻底的留白。",
		"teaser": "夜里十点半，桌上的黑色电话响了。来电显示空着，像是从很远的地方绕了几道总机才接进来。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "一碗吃到一半的热汤面 → 一串不该再出现的旧号码",
				"text": "夜里十点半，楼道里的声控灯坏了，门外黑着。桌上那部黑色电话响起来的时候，你正端着半碗青菜面。接起来，对面先是有好几秒沙沙的电流声，然后是个女人的声音，很轻，带着外乡口音：「喂……请问，这里是……三六……四零二吗？」她念的那串号码，你很多年没听见别人念起过了。",
				"options": [
					{"id": "ask_who", "tag": "询问", "tone": TONE_WORDS, "text": "“大姐，您想找哪一位？”", "say": "……您好。大姐，您打这个电话，是想找哪一位？", "goto": "booth"},
					{"id": "tell_now", "tag": "说明", "tone": TONE_NORMAL, "text": "“您是不是打错了？”", "say": "大姐，这号码现在是我家装了好几年的，您是不是记错号了？", "goto": "booth"},
					{"id": "silent", "tag": "倾听", "tone": TONE_NORMAL, "text": "先不说话，只听电话那头的动静", "say": "……", "goto": "booth"},
				],
			},
			"booth": {
				"beat": BEAT_BUILD, "value_shift": "想从她嘴里多确认一点什么 → 电话亭投币器在旁边催命",
				"text": "（背景里传来公用电话亭的嘈杂：有人在喊「师傅再给我两分钟」，还有一个金属盒「哐」地弹了一声。）女人有点急，又像在自言自语：「我是照一本老通讯录抄的……本子都翻毛边了。我以为这个号还在，想再听听……看看有没有人接。」她顿了一下，没有说出名字，也没有提任何称呼。",
				"options": [
					{"id": "ask_city", "tag": "追问", "tone": TONE_WORDS, "text": "“您现在人在哪座城、哪个电话亭？”", "say": "大姐，您现在人在哪儿？哪个地方的公用电话？", "goto": "coin_out"},
					{"id": "keep_talk", "tag": "挽留", "tone": TONE_WORDS, "text": "“您慢慢说，我电话一直开着。”", "say": "您慢慢说，不着急，我这边电话一直给您开着。", "goto": "coin_out"},
				],
			},
			"coin_out": {
				"beat": BEAT_TURN, "value_shift": "以为多年不声不响的事终于要有一句回应 → 硬币用尽，线路先一步切断了",
				"text": "「嘀——」投币电话到了时限，听筒里响起一声又尖又长的提示音。女人慌了半秒，最后一句话说得又轻又快：「哎……没钱了。对不住啊，打搅了，你忙你的吧。」咔哒一声，她先挂了。线路里只剩空洞的忙音，一下，一下。你举着听筒在桌边坐了好一会儿——那个名字，那个称呼，今晚还是谁也没说出口。",
				"options": [
					{"id": "hang_face_it", "text": "把听筒轻轻放回去，把面热一热接着吃完", "say": "……（你把听筒放回原位，没有拨回去。）", "goto": "end_noodles", "outcome": "success"},
					{"id": "go_downstairs", "text": "披件外套下楼——楼下老许正好在喊人吃刚出锅的汤圆", "say": "（楼下传来老许扯着嗓门的喊声：「小陈！下来帮我尝尝这锅汤圆甜不甜！」）", "goto": "end_neighbor", "outcome": "success"},
					{"id": "call_friend", "text": "给帮过的老熟人拨个电话，随口问一句「睡了吗」", "say": "（你坐回桌边，手指下意识拨了记忆里最近常打的一个号，通了。）", "goto": "end_friend", "outcome": "success"},
				],
			},
			"end_noodles": {
				"beat": BEAT_CLOSE, "value_shift": "没有等到的答案 → 一碗面还得趁热吃完",
				"text": "你把电话听筒扣稳，站在原地又停了半分钟。窗外远处有火车的汽笛声，闷闷地穿过大半个矿区。你把灶上的火拧小，把面碗放进热水里温了温——面有点坨了，但汤还是热的。",
				"options": [_CLOSE_END],
			},
			"end_neighbor": {
				"beat": BEAT_CLOSE, "value_shift": "屋里解不开的静 → 楼道里一碗热汤圆的人情",
				"text": "你应了一声「来了」，抓上钥匙顺手关了灯。老许在楼门口就着路灯摆了个小煤炉，递给你一碗芝麻馅汤圆，烫得你直吸溜嘴。他絮絮叨叨骂孙子不写信，问你过年放几天假，你就听着，偶尔插一句。夜风吹过来，好像也没刚才那么冷了。",
				"options": [_CLOSE_END],
			},
			"end_friend": {
				"beat": BEAT_CLOSE, "value_shift": "刚被人挂断的电话 → 又被自己拨出去的一通平常问候接住了",
				"text": "电话响了两声就接通了。对面那人问你这么晚了咋还不睡，说自己刚收拾完躺床上。你没提刚才那通陌生来电，只随口问了句家里灯修好了没有、孩子咳嗽好点没。两个人东拉西扯说了十分钟家常，挂电话的时候，屋里的灯显得亮堂了一点。",
				"options": [_CLOSE_END],
			},
		},
	},

	# ---------------------------------------------------------------- 大厅日常解忧来电
	"hub_mole_pump": {
		"contact": "mole",
		"scope": SCOPE_HUB,
		"title": "泡了水的铁皮铅笔盒",
		"theme_note": "表面是防空洞被淹，「转」揭出老人在意的是给乡下孙子攒的小礼物；旁人关心主角家常也只被一笑岔开，不追问。",
		"teaser": "南巷公用电话亭打来的。老许在电话那头连喘带咳，说他呆的旧防空洞让雨水和爆管倒灌了。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "收废品的安稳傍晚 → 住了半辈子的防空洞进了水",
				"text": "小陈呐！听得见不？南巷后头防空洞上头一根老水管爆了，水哗哗往里灌！我收的那些报纸铜线还在里头，水泵抽一半就卡壳……我裤腿都湿透了，这水眼瞅着往膝盖上来了，你说咋整？",
				"options": [
					{"id": "fuse", "tag": "物资", "tone": TONE_SUPPLY, "text": "给他送一卷胶带缠水管接头防水（胶带 ×1）", "say": "老许你别站水里硬扛！我找卷宽胶带托跑腿的从巷口递给你，先把裂开的接头缠住。", "item": "tape", "count": 1, "goto": "pump_ready", "effects": {"trust": 4}},
					{"id": "valve", "tag": "指导", "tone": TONE_WORDS, "text": "“靠墙找红把手闸阀，逆时针拧。”", "say": "老许，别碰电器！你背靠西墙摸红色的铁闸阀，逆时针使悠劲拧三圈，先断了水再说话。", "goto": "valve_work"},
					{"id": "ref_sparks", "tag": "联系", "tone": TONE_RELAY, "text": "拉「家电铺·小芳」过来帮你看手摇抽子电路", "say": "你退到洞口的台阶上别挂电话，我把文化宫小芳叫来，她懂电机。", "goto": "sparks_link", "effects": {"trust": 3, "other_contact": "sparks", "other_trust": 2}},
					{"id": "swim", "tag": "催促", "tone": TONE_DANGER, "text": "“往里冲！先把堆门口的几袋铜线拖出来！”", "say": "铜线沉底下泡着也是废！你别磨蹭，蹚水进去把门口两袋拖出来！", "goto": "swim_bad", "effects": {"trust": -3}},
					{"id": "promise", "tag": "承诺", "tone": TONE_NORMAL, "text": "答应回头捎一枚保险丝给他修水泵（记入承诺，稍后回拨交付）", "say": "保险丝的事儿我应下了。你先站洞口高处，等我回身给你送过去。", "action": "promise", "promise": {"item": "fuse", "count": 1, "credits": 240, "note": "老许防空洞水泵烧坏时答应给他捎的保险丝。"}},
					{"id": "hang", "text": "“我这儿正煮面呢，你自己先收拾吧。”", "say": "老许我这儿锅里还煮着面走不开，你先自个儿把水挡挡。", "goto": "refused", "outcome": "failed", "effects": {"trust": -5}},
				],
			},
			"valve_work": {
				"beat": BEAT_BUILD, "value_shift": "照你说的去摸了总阀 → 阀门锈死，手被铁皮划破",
				"text": "摸着了……妈呀这阀跟焊死了一样！我一使劲掌心让毛刺划拉一下，疼死个人！小陈，它不动啊，水还在往里灌！",
				"options": [
					{"id": "turn_slow", "tag": "指导", "tone": TONE_WORDS, "text": "“撕袖子缠上，别猛使蛮劲。”", "say": "别使蛮劲！把衬衣袖子撕一条缠在阀柄上防滑，用肩膀抵着慢慢压，我帮你数着一二三。", "goto": "pump_ready", "effects": {"trust": 3}},
					{"id": "kick_hard", "tag": "怂恿", "tone": TONE_DANGER, "text": "直接上脚踹法兰盘", "say": "你上脚踹！把边上的法兰盘踹松它就能拧了！", "goto": "pump_ready", "effects": {"trust": -2}},
				],
			},
			"swim_bad": {
				"beat": BEAT_BUILD, "value_shift": "贪一袋铜线 → 人踩进暗沟摔进水里",
				"text": "（噗通一声，电话那头传来水花和哎哟声）……哎哟我的腰！暗沟口盖掀开着我没看见，一脚踏空栽进去了！货到是没抓着，手电也进水灭了……我现在抱着铁管子呢，小陈……",
				"options": [
					{"id": "pull_self", "tag": "安抚", "tone": TONE_WORDS, "text": "“钱先甭管，抓牢管子，顺我说的地方摸手柄。”", "say": "钱先甭提了，人安全要紧！抓牢铁管别松手，右手边墙上有个方形铁盒，你摸盒底下的扳把往上提。", "goto": "pump_ready", "effects": {"trust": 3}},
					{"id": "give_up", "text": "沉默一下：“我过不去，你让街坊帮你一把吧”", "say": "我这边一时过不去……你大声喊巷口小卖部的人搭把手吧。", "goto": "refused", "outcome": "failed", "effects": {"trust": -4}},
				],
			},
			"sparks_link": {
				"beat": BEAT_BUILD, "value_shift": "两个懂技术的人搭上话 → 水泵嗡嗡响起来了",
				"text": "小芳一进电话就数落他把湿手往电闸上伸，接着指挥老许把进线擦干再接铜线头——嗡的一声！水泵又喘起来了！水眼瞅着往下退，可老许忽然不吭气了，新换的手电光圈直直照在泵台底下的砖缝里。",
				"options": [{"id": "look_pump", "text": "“老许？水退了怎么还走神？”", "goto": "pump_ready"}],
			},
			"pump_ready": {
				"beat": BEAT_BUILD, "value_shift": "水退了该松口气 → 他从砖缝里抠出一只铁盒，忽然蹲那不动了",
				"text": "水退下去了，泵也转了……小陈，泵台底下那个砖缝里卡着我一只铁皮铅笔盒，刚冲出来了，盒盖都泡得鼓起来了。……你等我会儿，我打开看看，手有点抖。",
				"options": [{"id": "ask_box", "tag": "回应", "tone": TONE_WORDS, "text": "“我在听呢，慢慢开。”", "say": "你慢慢开，我不挂，听着呢。", "goto": "box_truth"}],
			},
			"box_truth": {
				"beat": BEAT_TURN, "value_shift": "以为他心疼废铜 → 盒子里是给乡下孙子攒了半年的蜡笔和小人书",
				"text": "……里头一盒蜡笔泡成了一坨颜色，几本小人书烂得翻不开了。老许吸了吸鼻子，声音突然像个做错事的孩子：「孙子今年七岁，跟他爸妈在乡下上学。我去年写信吹了牛，说爷爷在城里给他们攒了一书包最时兴的画片。眼瞅着过年他们要来了……我攒了半年，就攒下这么一盒泡烂纸。」",
				"options": [
					{"id": "stay", "tag": "安慰", "tone": TONE_WORDS, "text": "“画片泡了心意没泡。我帮你去书店配套新的。”", "say": "老许，画片泡坏了咱还能买，孩子大老远来，最想见的是你这个爷爷。我一会儿去书店帮你挑套新的小人书和蜡笔。", "goto": "end_box", "outcome": "success", "effects": {"trust": 10, "credits": 120, "set_flag": "gift_for_kid"}},
					{"id": "ref_harbor", "tag": "联系", "tone": TONE_RELAY, "text": "联系「马站长」：问服务站工会有没有现成的文具礼盒能调剂一套", "say": "先别愁，马站长那管着站里工会的劳保福利，过节剩下的文具礼盒也许还有。我这就给他拨个电话问问。", "goto": "end_box_harbor", "outcome": "success", "effects": {"trust": 8, "other_contact": "foreman", "other_trust": 4, "credits": 110, "set_flag": "gift_for_kid"}},
					{"id": "pay_arm", "tag": "垫付", "tone": TONE_PAY, "text": "替他出 60 块钱，托明早送菜班车捎一套新画书和画笔到南巷（花 60 信用）", "say": "明早四点送菜的面包车正好路过新华书店后库，我出六十块钱托司机捎一套新连环画和蜡笔给你放巷口，你只管煮饺子给娃吃。", "credits": 60, "goto": "end_box_drone", "outcome": "success", "effects": {"trust": 12, "credits": 30, "set_flag": "gift_for_kid"}},
					{"id": "leave_box", "text": "“几本书而已，大不了跟孩子说路上丢了。”", "say": "几本书值几个钱，跟孩子说路上丢了不就完了，至于这么难过吗？", "goto": "refused", "outcome": "failed", "effects": {"trust": -7}},
				],
			},
			"end_box": {
				"beat": BEAT_CLOSE, "value_shift": "老人觉得丢了做爷爷的面子 → 有人陪他把这个承诺圆回来",
				"text": "（老许在那头用袖子擦了擦脸，吸鼻子笑了一声）……你这话说得在理。书有盼头了！对了小陈，说起过年回家……你今年过年回你老家看看不？你屋里那部电话，可好些年没人从老家打过来喽。……哎呀，你看我多嘴！当我没说，快忙你的去吧，孩子的心意谢你！",
				"options": [_CLOSE_END],
			},
			"end_box_harbor": {
				"beat": BEAT_CLOSE, "value_shift": "怕人家笑话的窘迫 → 工会一盒正经文具把体面找回来了",
				"text": "马站长翻了半天库房门市部的柜子，真给他找出两套去年六一剩的文具礼盒，外头还扎着红绸子呢！老许抱着盒子在电话里直嘿嘿笑，说孙子见了准得蹦高。临挂电话老马在旁边补了一句：「小陈，你家那边电话我这儿可留着号呢，有事言语。」……两个人说完都有点不自然地哈哈一笑，就把话岔过去了。",
				"options": [_CLOSE_END],
			},
			"end_box_drone": {
				"beat": BEAT_CLOSE, "value_shift": "几十块钱 → 不用孩子看见爷爷为一堆烂纸掉眼泪",
				"text": "司机答应得痛快，还让你别操心油钱。老许把钱的事记在一个烟盒纸背面折好揣兜里，非说过年杀了猪给我送一副猪蹄来。说到一半他自己又停住：「……你一个人在这城里过年，也怪冷清的。」他赶紧咳嗽一声，岔开去说洞里的水总算排干了。",
				"options": [_CLOSE_END],
			},
			"refused": {
				"beat": BEAT_CLOSE, "value_shift": "想听几句宽心话 → 只听到一句轻描淡写",
				"text": "……也是，几本书是不值啥钱。人家娃儿半年就盼着这一回呢，丢了也就丢了。水我自己慢慢往外舀吧，不耽误你煮面了。",
				"options": [_CLOSE_END],
			},
		},
	},

	"hub_ash_triage": {
		"contact": "sister_ash",
		"scope": SCOPE_HUB,
		"title": "卫生院的那扇门",
		"theme_note": "九十年代矿区用工与工伤顶责的现实困境；玩家用物资、钱或关系替人挣一条活路。",
		"teaser": "矿区卫生院打来的。林兰的声音压得很低，背景里有两个人哼哼唧唧喊疼的声音。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "日常出诊 → 伤员和门外找茬的人同时到了",
				"text": "小陈，我问你个事，你身边有没有多余的急救包？卫生院急诊今晚送进来两个：一个是从小煤窑抬来的年轻工人，腿上划了个大口子；另一个是家属区的小孩，玩耍让碎玻璃把手扎了。止血包和针剂都不富裕。还有……门外头来了几个矿上保卫科的人，说要带走那个煤矿工人。",
				"options": [
					{"id": "medkit", "tag": "物资", "tone": TONE_SUPPLY, "text": "把仓库里一个急救包送过去（急救包 ×1）", "say": "急救包我有，立刻让服务站送货的三轮车给你捎过去，两个人都用上。", "item": "medkit", "count": 1, "goto": "medic_work", "effects": {"trust": 6}},
					{"id": "honest", "tag": "支持", "tone": TONE_WORDS, "text": "“先救伤重的，门外的人让他们在走廊等着。”", "say": "兰姐，里头该先救谁你先救谁。门外的人让他们在走廊里等，规矩也得讲个轻重缓急。", "goto": "triage_choice", "effects": {"trust": 5}},
					{"id": "pay", "tag": "垫付", "tone": TONE_PAY, "text": "先垫 220 块钱，请她去外面药店先买针剂垫上", "say": "缺针剂我先掏 220 块钱，你让跑腿的骑摩托去医药商店先买药买回来，单子算我的。", "credits": 220, "goto": "serum_run", "effects": {"trust": 6}},
					{"id": "money", "tag": "劝诫", "tone": TONE_DANGER, "text": "“保卫科要的人别硬留，小心惹祸。”", "say": "兰姐，保卫科要带走的人你可别硬拦，人家公家办事，你一个护士跟着掺和啥？", "goto": "money_push", "effects": {"trust": -6}},
					{"id": "refuse", "text": "“我在家呢，帮不上医院里的忙。”", "say": "我在家属院家里呢，医院里头的事我插不上手。", "goto": "end_fail", "outcome": "failed", "effects": {"trust": -3}},
				],
			},
			"medic_work": {
				"beat": BEAT_BUILD, "value_shift": "药包到了能救命 → 门外的人已经进走廊了",
				"text": "三轮车师傅把急救包搁我护士台上了！我刚给那小煤窑工人打上针——外头走廊靴子声就过来了。那工人一见人进来，死死拽着我白大褂下摆小声说：「姐，我不能跟他们走，医药费我自己掏，让我把给媳妇准备的住院钱先留出来……」",
				"options": [{"id": "open_door_decide", "text": "“先别让他们进处置室，问清楚到底是什么罪名。”", "goto": "knock_truth"}],
			},
			"triage_choice": {
				"beat": BEAT_BUILD, "value_shift": "坚持先救伤员 → 保卫科的人隔着门喊他的名字",
				"text": "我把小孩交给值班实习大夫处理，自己守着煤矿工人清创。门外的人开始喊名字，说「有人举报你井下私自放炮违章作业」，喊他签个字跟他们去队部「说说清楚」。那工人咬着毛巾摇头，一句话也不往外吐。",
				"options": [{"id": "calm_triage", "text": "“他为什么不吭声？这事有古怪。”", "goto": "knock_truth"}],
			},
			"serum_run": {
				"beat": BEAT_BUILD, "value_shift": "花钱买来了药 → 病人的话却引出比钱更麻烦的事",
				"text": "药买回来了，大夫也接上了手。可那工人听见保卫科在走廊里喊，突然急得脸通红。林兰在电话里小声跟我说：「小陈，我听着不对劲，这不像单纯的工伤事故。」",
				"options": [{"id": "watch_sergeant", "text": "“你让他说实话，我在电话这头一起听着。”", "goto": "knock_truth"}],
			},
			"money_push": {
				"beat": BEAT_BUILD, "value_shift": "明哲保身的劝告 → 戳了林兰做护士的心窝",
				"text": "（林兰沉默了两秒）……小陈，我在这卫生院干了十二年，见惯了谁有编制谁先治、谁没户口谁往后靠。门口躺着的这人连工伤保险都没有，我要是再把他推出门去，我这白大褂穿着还有什么意思？你说我这话是不是犯傻？",
				"options": [
					{"id": "take_back", "tag": "道歉", "tone": TONE_WORDS, "text": "“你不傻，是我怕事。咱一起帮他把理说清。”", "say": "你不傻，兰姐。刚才那句话是我怕事，收回。他伤在哪儿咱治哪儿，理也帮他说清楚。", "goto": "knock_truth", "effects": {"trust": 5}},
					{"id": "double_down", "text": "“胳膊拧不过大腿，你先顾好自己饭碗吧。”", "say": "饭碗要紧，胳膊拧不过大腿，你先顾住自己吧。", "goto": "end_fail", "outcome": "failed", "effects": {"trust": -6}},
				],
			},
			"knock_truth": {
				"beat": BEAT_TURN, "value_shift": "以为他是违规肇事的矿工 → 他替正式工师兄顶了罪名，只为保住师兄的工伤抚恤",
				"text": "（那工人终于开口，声音抖得厉害）放炮的不是我……是我大师兄！他家里刚生了二胎，媳妇还在县医院躺着，要是定他违章操作，工伤补助一分钱拿不到还要开除！我是外乡来的合同工，没正式工籍，顶多罚几个月工资。我跟师兄说好了我来认……可刚才听说矿上要扣我的押金，我媳妇年底来探亲还指望着这笔钱呢！",
				"options": [
					{"id": "ref_dispatch", "tag": "联系", "tone": TONE_RELAY, "text": "请「邮电方姐」把电话直接接给矿务局安全科值班干部，摆到明处说", "say": "方姐那有矿务局各科室的直线电话。我让方姐现在帮你接通安全科值班干部，把这事当着记录员的面说清楚——私底下的字谁敢逼着签？", "goto": "end_legal", "outcome": "success", "effects": {"trust": 10, "credits": 200, "set_flag": "triage_witness"}},
					{"id": "words_escape", "tag": "指导", "tone": TONE_WORDS, "text": "“没有现场勘察单和两人对证，谁让你签都别签。”", "say": "别硬闯也别瞎签字！让兰姐先把病历开好，告诉他们按规定工伤认定得两人对证和现场勘察单，人先躺在病床上观察，今天谁也签不了！", "goto": "end_escape", "outcome": "success", "effects": {"trust": 9, "credits": 160, "set_flag": "triage_witness"}},
					{"id": "gear_lock", "tag": "物资", "tone": TONE_SUPPLY, "text": "送一枚齿轮去修好卫生院侧门那把老弹簧锁，方便转院去县医院（齿轮 ×1）", "say": "卫生院侧门那把老锁不是一直坏着吗？我送一枚合适的齿轮过去修好它，今晚你把人转县医院急诊，避开这拨人。", "item": "gear", "count": 1, "goto": "end_gear", "outcome": "success", "effects": {"trust": 8, "credits": 170, "set_flag": "triage_witness"}},
					{"id": "push_out", "text": "“让他跟保卫科走吧，省得连累兰姐”", "say": "兰姐你别为难了，就让他跟保卫科走一趟吧，早晚都得说清楚。", "goto": "end_betray", "outcome": "failed", "effects": {"trust": -10}},
				],
			},
			"end_legal": {
				"beat": BEAT_CLOSE, "value_shift": "暗箱里签字顶责 → 摆到台面上反倒没人敢动他",
				"text": "方姐值夜班动作麻利得很，直接要通安全科值班电话，把情况当着值班记录员的面讲了一遍。那边听完只说了一句「工伤争议先看病，人到齐了再调查」。保卫科的人在走廊里抽了两根烟就撤了。那工人躺在床上哭得像个孩子。兰姐在电话那头轻轻笑了一声：「行，小陈，今晚这事你办得地道。这点钱你先收着，是我替卫生院值班室谢你的电话费。」",
				"options": [_CLOSE_END],
			},
			"end_escape": {
				"beat": BEAT_CLOSE, "value_shift": "一张嘴差点被拖走 → 几句占理的话硬是把人留在了病床上",
				"text": "你教的那几句规矩名词把保卫科的人问愣了——他们平时吓吓老实人惯了，真听见要勘察单和双方对证，语气立马软下来，留下一句「等出院再说」就走了。林兰长出了一口气，说给你留了一小瓶熬好的梨膏放在护士站，路过记得来拿。",
				"options": [_CLOSE_END],
			},
			"end_gear": {
				"beat": BEAT_CLOSE, "value_shift": "一把卡死的门锁 → 换成把人平安送出是非之地的路",
				"text": "齿轮换上，后巷门吱呀一声开了。卫生院救护车连夜把人送往县医院，林兰坐在副驾给我打了个回程电话：「人送进县医院骨伤科了，押金我先给他垫上。多亏你提醒我走这一步，不然今晚非得闹出个大窟窿不可。」",
				"options": [_CLOSE_END],
			},
			"end_betray": {
				"beat": BEAT_CLOSE, "value_shift": "少一桩麻烦 → 走廊里少了个人，从此见了兰姐觉得电话冷了半拍",
				"text": "……保卫科的人把他带走了。那工人的腿还在渗血，鞋掉了一只也没顾上捡。林兰在电话里半天没说话，最后只轻轻说了句「行，我知道了」。之后好几天，卫生院那盏灯还亮着，但你拨过去总觉得那边接得慢了半拍。",
				"options": [_CLOSE_END],
			},
			"end_fail": {
				"beat": BEAT_CLOSE, "value_shift": "选择不插手 → 电话里只剩翻页的病历声",
				"text": "成，那你忙家里的吧。我先把今天的病历抄完，药的事我自己去想办法。",
				"options": [_CLOSE_END],
			},
		},
	},

	"hub_sparks_tower": {
		"contact": "sparks",
		"scope": SCOPE_HUB,
		"title": "绞在录像机里的一盘带子",
		"theme_note": "磁带绞带是日常维修事故，「转」发现里面录着去世老人的生前影像——日常小故障变成无法重拍的告别。",
		"teaser": "文化宫对面的家电铺小芳打来电话，背景里是录像机卡壳的咔哒声，她的声音听着快急哭了又硬撑着。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "手艺人的好生意 → 一盘客户最金贵的录像带绞断了",
				"text": "小陈！你赶紧帮我出出主意！东街老刘家娶媳妇那盘录像带，托我翻录一份寄外地丈母娘，结果往我那台旧录像机里一塞——机子咔地一下把带子全绞肚子里了！我拿螺丝刀撬开盖子一看，带子断成了三截！人家后天一早就坐火车走，取带子的时候我拿啥给人家？！",
				"options": [
					{"id": "wire", "tag": "物资", "tone": TONE_SUPPLY, "text": "给她送一卷胶带先把断带接口稳住（胶带 ×1）", "say": "先别拿剪刀乱铰！我给你送一卷薄胶带过去，把断头对平别叠在一起。", "item": "tape", "count": 1, "goto": "drone_down", "effects": {"trust": 5}},
					{"id": "voice", "tag": "指导", "tone": TONE_WORDS, "text": "“别来回按快进快退，先手动把带轴倒出来。”", "say": "小芳你把手从按键上拿开！越按绞得越紧。先拔掉电源，拿铅笔插带轴慢慢往回收，别急。", "goto": "voice_down", "effects": {"trust": 7}},
					{"id": "mock", "tag": "挖苦", "tone": TONE_DANGER, "text": "“你不是号称修理铺一把手吗，这点事也慌？”", "say": "平时吹自己修电视跟绣花似的，一盘磁带就把你难倒了？", "goto": "mock_sulk", "effects": {"trust": -4}},
					{"id": "ref_harbor", "tag": "联系", "tone": TONE_RELAY, "text": "联系「老班长陈伯」借码头修柴油机用的细镊子", "say": "陈伯以前修柴油机那套细镊子最好使，我让他借给你夹碎带根。", "goto": "hook_down", "effects": {"trust": 4, "other_contact": "harbor", "other_trust": 2}},
				],
			},
			"mock_sulk": {
				"beat": BEAT_BUILD, "value_shift": "被一句话戳破强撑 → 她承认自己是真怕了",
				"text": "……对，我是慌了！我开店才半年，这是街坊第一回托我办这么要紧的事。刚才手一抖，我还把前头一截磁带揪掉在地上踩了一脚……小陈，我是不是把人家的喜事给毁了？",
				"options": [{"id": "soft_back", "tag": "安慰", "tone": TONE_WORDS, "text": "“谁都有失手的时候，先想想补救，我帮你一起弄。”", "say": "人哪能一辈子不失手。先别自责，你把灯拧亮点儿，我教你怎么把断带接起来。", "goto": "voice_down", "effects": {"trust": 5}}],
			},
			"drone_down": {
				"beat": BEAT_BUILD, "value_shift": "胶带把断带接上了 → 卷回去试放时发现前面有段没见过的内容",
				"text": "胶带我用刀片裁细条对好了，接这种磁带我手还不算笨……好了！带卷顺了！我开低速试着倒一下看看损没损画质——咦？小陈，前面这一段……不是结婚接亲的画面啊。",
				"options": [{"id": "play_cache", "text": "“前面是什么？接着放我听听声。”", "goto": "signal_file"}],
			},
			"voice_down": {
				"beat": BEAT_BUILD, "value_shift": "机芯松开了 → 绞断带子里露出一段更早录上去的旧画面",
				"text": "电源拔了，铅笔倒带真管用！我把绞在齿轮上的碎带一点点剔出来了，断的三处也找到了！我把开头试着放了一下——小陈，怪了，这带子开头录的根本不是今年正月的事，背景里的人穿着老棉袄呢。",
				"options": [{"id": "hear_date", "text": "“把声音放大点，你听听是谁在说话。”", "goto": "signal_file"}],
			},
			"hook_down": {
				"beat": BEAT_BUILD, "value_shift": "借来精细工具 → 带子接好了，却放出一段让人心里发紧的话",
				"text": "陈伯那镊子尖得很，一夹一个准！断带总算全接上了！我试着倒带检查接头……小陈，你等我一下，我电视机屏幕上放的这是什么？",
				"options": [{"id": "listen", "text": "“别快进，原样放。”", "goto": "signal_file"}],
			},
			"signal_file": {
				"beat": BEAT_TURN, "value_shift": "一盘着急交差的婚礼录像 → 前五分钟录着这家人已经去世的老爷爷",
				"text": "（电视里先是滋滋啦啦的雪花，然后出现一个老旧的土炕：一位白胡子老头坐在炕头，端着粗瓷碗冲镜头笑，含混不清地说着：「好，好，俺这孙媳妇俊……家里啥都不缺，你在外头好好干，别惦记家……」小芳在那头压低了声音：「老刘他爹去年腊月刚走。我刚才问过隔壁，老刘说过年翻录的时候只知道他爹录过像，可他自己都没完整看过前头这段……小陈，我刚才接带的时候剪掉了一小截开头，也不知道掉哪儿去了。」",
				"options": [
					{"id": "backup_hide", "tag": "提醒", "tone": TONE_WORDS, "text": "“剪下的那截小带子一定在地上或桌缝里，趴下慢慢找。”", "say": "先关机别再转带了！剪刀口齐的带子没坏。你趴下看桌子缝和机器底下，一小条肯定就在附近。找到了我们对准齿孔慢慢接。", "goto": "end_hide", "outcome": "success", "effects": {"set_flag": "tape_restored", "trust": 9, "credits": 140}},
					{"id": "expose_now", "tag": "取舍", "tone": TONE_DANGER, "text": "干脆掐掉开头，只交婚礼部分（省事但丢掉老人影像）", "say": "既然开头不是婚礼的，干脆剪掉接上后头喜庆的就得了，省得人家看着老人心里难受。", "goto": "end_expose", "outcome": "partial", "effects": {"set_flag": "tape_cut_short", "trust": 2, "credits": 80}},
					{"id": "ref_broker", "tag": "联系", "tone": TONE_RELAY, "text": "联系「邮电方姐」问县里电视差转台有没有人能接精细磁带", "say": "小芳，县里邮电局管电视差转台的人天天倒带子，手艺肯定比咱细。我让方姐帮你拨个电话问问。", "goto": "end_broker", "outcome": "success", "effects": {"set_flag": "tape_restored", "trust": 7, "other_contact": "dispatch", "other_trust": 3}},
					{"id": "delete_it", "text": "“干脆说你机器坏了赔他们一盘新的吧”", "say": "实在接不上就实话实说赔一盘新带子吧，别硬修再坏了。", "goto": "end_delete", "outcome": "failed", "effects": {"trust": -8}},
				],
			},
			"end_hide": {
				"beat": BEAT_CLOSE, "value_shift": "断了三截的带子 → 一截不少地接了回来，也把那句话接回来了",
				"text": "找到了！就在工作台底下的插座后头！（电话里传来小芳吸鼻子的声音）……我手一点不抖了，对齐齿孔只贴了一小条窄胶带，正好卡在「别惦记家」那一句后面！明天我还得跟老刘说清楚：带子前头有你爸给你留的一段话，你自己好好看看。……小陈，刚才电视放到「别惦记家」的时候，你怎么好半天没说话？",
				"options": [{"id": "end", "text": "「没什么，替你高兴。挂了啊。」（轻轻岔开）", "tone": TONE_NORMAL, "action": "end"}],
			},
			"end_expose": {
				"beat": BEAT_CLOSE, "value_shift": "交差是顺利了 → 一段再也录不回来的声音没了",
				"text": "……我按你说的把前头剪短了，直接接了婚宴那段。画面看着一点毛病没有，喜喜庆庆的。刚才老刘来试看的时候只看了三分钟拜堂就走了，拍着我肩膀说好手艺。就是我自己坐在满屋磁带盒中间，总觉得那台电视还停在半句没说完的话。",
				"options": [_CLOSE_END],
			},
			"end_broker": {
				"beat": BEAT_CLOSE, "value_shift": "一个人扛不住的手艺难关 → 多找人搭一把手就过去了",
				"text": "方姐直接给我拨到了县电视台播控组一位老师傅家，老师傅一听怎么接断带，隔着电话教了我一个土办法，比胶带薄多了！我把那截捡回来的一并接上，试放完完整整，连老头端碗笑那一下都清清楚楚。小芳在电话里高兴得直拍巴掌：「小陈，你这朋友我交定了！」",
				"options": [_CLOSE_END],
			},
			"end_delete": {
				"beat": BEAT_CLOSE, "value_shift": "赔一盘新带子容易 → 补上那几分钟再也做不到了",
				"text": "……我跟老刘说了，人家脸色当场就下来了。他虽然没让我多赔，可走的时候一句话也没说。我把他定金退了。哎，开店做生意，真是半点马虎不得。",
				"options": [_CLOSE_END],
			},
		},
	},

	"hub_harbor_wage": {
		"contact": "harbor",
		"scope": SCOPE_HUB,
		"title": "讨薪要砸的那扇门",
		"theme_note": "讨薪不是正邪对立：「转」翻出欠钱人家里出车祸的住院催款单，让陈伯和玩家一起重新定义怎么帮两边的人都渡过难关。",
		"teaser": "码头传达室打来的。老班长陈伯嗓门压得很低，但能听出他气得不轻。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "老实人干了活没拿到钱 → 两个月白干，家里快揭不开锅",
				"text": "小陈，你给叔说句公道话。年前港口那批煤是我们班组十几号兄弟没日没夜装完的，包工头说好了正月十五前结工钱，结果今天连个影儿都没有！家里老娘等着抓药，媳妇跟我摔盆子，我能怎么办？我这就带人上他家堵门去！",
				"options": [
					{"id": "reason", "tag": "劝诫", "tone": TONE_WORDS, "text": "“堵门解决不了账，先把欠条和工时写清楚。”", "say": "陈伯，你先消消气，门后那根铁棍子放回原处。十几号兄弟的账，得把工时单子先拢齐。", "goto": "ledger_photo"},
					{"id": "ref_dispatch", "tag": "联系", "tone": TONE_RELAY, "text": "请「马站长」出面走服务站和街道的调解渠道", "say": "马站长在街道工会说得上话，我让他出面替你们递个话、立个调解案子。", "goto": "ledger_photo", "effects": {"trust": 3, "other_contact": "foreman", "other_trust": 2}},
					{"id": "pay", "tag": "垫付", "tone": TONE_PAY, "text": "先借 200 块钱给他老娘抓药救急（记借款，后续他回电还）", "say": "陈伯，给大娘抓药要紧。我先借你二百块钱垫着药费，回头你宽裕了再还我。", "credits": 200, "condition": {"not_phone_flag": "harbor_loan"}, "goto": "ledger_photo", "effects": {"set_flag": "harbor_loan", "trust": 6}},
					{"id": "push", "tag": "鼓动", "tone": TONE_DANGER, "text": "“欠钱还有理了？今晚就去砸他家玻璃！”", "say": "欠钱还有理了？我支持你去砸他家玻璃，看他出不出来！", "goto": "anger_almost", "effects": {"trust": -4}},
				],
			},
			"anger_almost": {
				"beat": BEAT_BUILD, "value_shift": "热血上头 → 想到派出所和老伴一句话又犹豫了",
				"text": "我真是咽不下这口气！……（门外他老伴喊了一句「你要进派出所我可不给你送饭」）……她倒是提醒我了。真进去蹲两天，兄弟们的工钱谁替我跑？",
				"options": [
					{"id": "calm_down", "tag": "劝诫", "tone": TONE_WORDS, "text": "“嫂子说得对，先把证据拿稳，别把自己搭进去。”", "say": "嫂子这句话说到点子上了。把工时本和欠条收好，咱们先弄清他为什么躲着不见人。", "goto": "ledger_photo", "effects": {"trust": 3}},
					{"id": "abandon", "text": "“那你自己爱咋办咋办吧。”", "say": "那你自己拿主意吧，我先忙了。", "goto": "end_cold", "outcome": "failed", "effects": {"trust": -4}},
				],
			},
			"ledger_photo": {
				"beat": BEAT_BUILD, "value_shift": "准备去算账 → 他让人捎回来的一沓纸里掉出一张医院的单子",
				"text": "我让跟班的小李去包工头租住的那个平房里翻欠条了，他刚才跑回来给了我一沓纸，说房东不让进门，从门缝底下塞出来的。我借着灯泡看……上面怎么还有一张医院的纸？",
				"options": [{"id": "read_stamp", "text": "“念念那张医院的纸上写了什么。”", "goto": "black_ledger"}],
			},
			"black_ledger": {
				"beat": BEAT_TURN, "value_shift": "以为包工头卷钱享福赖账 → 他拉煤的车翻在山沟里，自己也躺在医院里",
				"text": "县人民医院住院催款通知单……姓名张有福，重型颅脑损伤，已交押金两千，尚欠手术及床位费四千八！日期就是五天前！欠条上面包工头他媳妇歪歪扭扭写着一行字：「有福他爹拉煤翻沟里了，矿上工程款结不下来，人现在昏迷着，欠你们的工钱一分不会赖，给我们娘俩十天凑……」。小陈……怪不得这两个月他媳妇在码头附近收废铁，我怎么没早点看出来……我刚才还叫着人去砸人家的锅！",
				"options": [
					{"id": "archive_now", "tag": "联系", "tone": TONE_SUPPLY, "text": "把住院单号抄清，找马站长查矿务局欠包工头的煤款先结一部分", "say": "陈伯，源头在矿上没给包工头结煤款！你把张有福的住院号报给我，我请马站长帮忙对接矿务局供销科的欠款名单，矿上把煤款结清，两边都能活。", "goto": "end_archive", "outcome": "success", "effects": {"trust": 9, "credits": 150, "set_flag": "harbor_ledger"}},
					{"id": "lend_now", "tag": "垫付", "tone": TONE_PAY, "text": "再出 200 块钱派小李送到医院救急（记借款，后续回电）", "say": "先把救命钱送过去最要紧。我再出二百块钱，让小李送到医院收费窗口，说是兄弟们凑的。", "credits": 200, "condition": {"not_phone_flag": "harbor_loan"}, "goto": "end_loan", "outcome": "promised", "effects": {"set_flags": ["harbor_loan", "harbor_ledger"], "trust": 6}},
					{"id": "words_protect", "tag": "支持", "tone": TONE_WORDS, "text": "“你能回头不砸那扇门，比讨回钱更叫兄弟服气。”", "say": "陈伯，今天你没踹那扇门，真比讨回多少钱都让人服气。带上两个老兄弟，拎点水果去医院看看他媳妇吧。", "goto": "end_words", "outcome": "success", "effects": {"set_flag": "harbor_ledger", "trust": 8, "credits": 110}},
					{"id": "burn_it", "tag": "强硬", "tone": TONE_DANGER, "text": "“他家出事也不能赖咱们工钱，该闹还得闹。”", "say": "他出事归出事，咱们的血汗钱也不能就这么算了吧？趁他病着更得抓紧要钱！", "goto": "end_burn", "outcome": "failed", "effects": {"trust": -10}},
				],
			},
			"end_archive": {
				"beat": BEAT_CLOSE, "value_shift": "一笔死账 → 因为往上追对了一层，两头都缓过来了",
				"text": "马站长真帮忙！他联系上供销科一个老同学，查出矿上确实压着张有福两万多的运费没结。今天早上矿上特批先付了一半应急款，医院那边的欠费单续上了，包工头媳妇拉着陈伯的手直掉眼泪。陈伯在电话里嗓门又恢复成那个粗老汉了：「小陈，这事办得比我抡棍子解气多了！」",
				"options": [_CLOSE_END],
			},
			"end_loan": {
				"beat": BEAT_CLOSE, "value_shift": "借出去几百块 → 换来两个家庭在难关里互相拉了一把",
				"text": "钱小李已经送到医院了。张有福媳妇在电话里哭得说不出整话。陈伯也专门打过来郑重地说：「这笔钱算我们班组借你的，等矿上运费一批下来，连本带利还你。我把家里那只老母鸡也宰了给你炖汤！」说到这儿他自己乐了，紧绷好几天的嗓子总算松开了。",
				"options": [_CLOSE_END],
			},
			"end_words": {
				"beat": BEAT_CLOSE, "value_shift": "一肚子窝囊火 → 化成病床边两斤苹果和一句宽心话",
				"text": "陈伯后来真拎着一网兜苹果去医院了。回来路过你家楼下喊了我一嗓子，说那婆娘一见他就哭，他差点也跟着抹眼泪。工人们那边他又把实情掰开揉碎说了，十几号兄弟商量好每人先缓一缓。你在电话里听他絮叨了半小时，最后他说：「跟着你这样的年轻人办事，我这把老骨头越活越明白。」",
				"options": [_CLOSE_END],
			},
			"end_burn": {
				"beat": BEAT_CLOSE, "value_shift": "寸步不让的硬气 → 讨回了零星欠款，大家心里却都沉甸甸的",
				"text": "……我们去闹了两回，包工头媳妇把娘家凑来治病的一千多块钱先挤了一千给我们几个最急的人分了。钱是分到一点，可陈伯回来一句话也不说，蹲在煤堆旁边抽了一晚上的旱烟。",
				"options": [_CLOSE_END],
			},
			"end_cold": {
				"beat": BEAT_CLOSE, "value_shift": "满腔火没人帮着熄 → 越烧越干",
				"text": "……行。我自己处理。",
				"options": [_CLOSE_END],
			},
		},
	},

	"hub_harbor_repay": {
		"contact": "harbor",
		"scope": SCOPE_HUB,
		"require_flag": "harbor_loan",
		"title": "陈伯还钱带来的草图",
		"theme_note": "借款跨场景回响：还钱闭环之外，附送老工人手绘的近道草图（实在的人情，不扯阴谋）。",
		"teaser": "陈伯乐呵呵地打来电话，说矿上的运费结清了，头一个想到的就是还钱。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "借出去的钱 → 连着热乎乎的情意一起回来了",
				"text": "小陈！大喜事！矿上把压的那笔运费全结清了，张有福今天也转到普通病房了！工人们都把工钱领齐了，你的那笔借款我今天非还不可——连本带利我给你三百块钱，还有我家老婆子炒的一大包花生，你下班顺路来拿或者我托人捎过去！",
				"options": [
					{"id": "accept", "tag": "应答", "tone": TONE_NORMAL, "text": "“行，这钱我收着，花生也馋了。”", "say": "陈伯痛快！钱我收下，伯娘炒的花生我可馋了好几天了。", "goto": "envelope"},
					{"id": "soft", "tag": "体谅", "tone": TONE_WORDS, "text": "“本钱收回就成，利钱给大娘买点补品。”", "say": "钱拿回来就行，多的那点给大娘买两罐麦乳精补补身子。", "goto": "envelope", "effects": {"trust": 3}},
				],
			},
			"envelope": {
				"beat": BEAT_BUILD, "value_shift": "清清爽爽的一笔账 → 包钱的报纸里还裹着一张手绘草图",
				"text": "钱我让会计打卡上了，你去邮局查就能看到。欸——包钱的旧报纸里我还夹了一张我用铅笔画的草图，你展开看看，画的是北坡那片老巷道的近道。",
				"options": [{"id": "look_roster", "text": "“画这条近道干什么？”", "goto": "roster"}],
			},
			"roster": {
				"beat": BEAT_TURN, "value_shift": "一张随手画的纸 → 里面标着他年轻时走过、地图上都不画的老近路",
				"text": "年轻人不是爱往老库里钻吗？那是我年轻时候跑货运摸出来的道儿：从机修厂后墙绕过去有一条干水沟，能从半边塌掉的棚子底下直接插到变电所后窗，省一半脚力还不沾大路泥！我标了两个排水口和一处背风的歇脚点。拿好了，以后下那边去比旁人快得多！",
				"options": [
					{"id": "take_full", "tag": "确认", "tone": TONE_NORMAL, "text": "收下三百块还款和草图（清借款标记）", "say": "钱和图我都收下了，陈伯。这条道儿太有用了！", "goto": "end_repay", "outcome": "success", "effects": {"credits": 300, "trust": 8, "set_flag": "roster_signature", "clear_flag": "harbor_loan"}},
					{"id": "give_back", "tag": "体谅", "tone": TONE_WORDS, "text": "只收两百本金，余下添菜；草图小心收好", "say": "本金两百我收，剩下那一百你留着给大娘买营养品。这张草图可比钱金贵。", "goto": "end_share", "outcome": "success", "effects": {"credits": 200, "trust": 12, "set_flag": "roster_signature", "clear_flag": "harbor_loan"}},
				],
			},
			"end_repay": {
				"beat": BEAT_CLOSE, "value_shift": "一笔债还清 → 多了一份随时愿意替你想办法的老交情",
				"text": "好嘞！图纸你揣包里别折坏了，铅笔画的。那处歇脚点旁边还有一截没拆的暖气管子，冬天摸上去都带一点温乎气。下回你要是再听说哪个角落里缺啥少啥，尽管来码头喊我一嗓子，咱们这一帮老兄弟别的没有，力气和门路还是有的！",
				"options": [_CLOSE_END],
			},
			"end_share": {
				"beat": BEAT_CLOSE, "value_shift": "少收一百块 → 交下了一个实心眼的老师傅",
				"text": "你这孩子就是仁义……行，听你的！花生给你留最大最饱满的那一包。还有啊小陈，你一个人在这边照应着点，逢年过节别老一个人窝屋里煮面条，来我家，伯娘给你包饺子！",
				"options": [_CLOSE_END],
			},
		},
	},

	"hub_broker_auction": {
		"contact": "broker",
		"scope": SCOPE_HUB,
		"title": "压在包底三年的那封信",
		"theme_note": "皮包老白精于算计，「转」翻出他包里一封收了三年一直没送出去的信——掮客心里也有一处不敢碰的软地方。",
		"teaser": "皮包老白在公用电话亭打来，语速很快，说有人在街口堵他，要借你的座机往外拨几个电话。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "一个精明的掮客向你求助 → 他为什么偏偏躲到你这儿来",
				"text": "小陈兄弟！江湖救急！我在南门口电话亭呢，后面有俩人跟我抢一单钢材指标，非说我中间吃了他们的回扣！你赶紧让我报几个号，你帮我打过去找人替我说句话！救完火我请你下馆子吃烧鸡！",
				"options": [
					{"id": "probe", "tag": "质问", "tone": TONE_WORDS, "text": "“你到底吃了人家多少？我不替不明不白的账打电话。”", "say": "先把话说明白：这指标到底怎么回事？我不替昧心账打电话。", "goto": "probe_answer"},
					{"id": "relay_sparks", "tag": "联系", "tone": TONE_RELAY, "text": "让「小芳」用维修铺的分机帮他转接（不暴露家里的号码）", "say": "家里座机不能给你露底。我让小芳铺子里的分机给你拨外线。", "goto": "clean_jump", "effects": {"trust": 3, "other_contact": "sparks", "other_trust": 2}},
					{"id": "battery", "tag": "物资", "tone": TONE_SUPPLY, "text": "给他送几节旧电池给他随身手电备用（旧电池 ×1）", "say": "外线我不替你乱拨，给你捎节旧电池，让你手电先别黑灯瞎火。", "item": "old_battery", "count": 1, "goto": "battery_help", "effects": {"trust": 4}},
					{"id": "agree_blind", "tag": "承诺", "tone": TONE_DANGER, "text": "不问青红皂白，答应替他打（冒信任风险）", "say": "行，号码报过来吧，我替你拨。", "goto": "blind_trap", "effects": {"trust": -4}},
				],
			},
			"probe_answer": {
				"beat": BEAT_BUILD, "value_shift": "老江湖嘴皮子 → 被问住后反而泄了气",
				"text": "（老白叹了口气）……我没吃他们的，是他们上家自己报价一天变三回。可现在满街都说是我吞了差价，我的皮包刚才差点让他们抢过去……兄弟，我这包别看里面都是合同纸，最值钱的一样东西跟钱一点关系都没有。",
				"options": [{"id": "press", "text": "“包里什么东西？”", "goto": "dead_coordinates"}],
			},
			"clean_jump": {
				"beat": BEAT_BUILD, "value_shift": "借了干净分机 → 小芳递纸时从他包底抖出一封旧信",
				"text": "小芳让他把号码写在纸上递分机打，刚把皮包往桌上一放，从夹层里滑出来一个信封掉在地上。小芳捡起来看信封角都磨白了，邮戳还是三年前的——上面连邮票都没贴！",
				"options": [{"id": "trace_back", "text": "在电话里问他：“老白，那封没贴邮票的信是怎么回事？”", "goto": "dead_coordinates"}],
			},
			"battery_help": {
				"beat": BEAT_BUILD, "value_shift": "几块电池解了急 → 人安全了，反而站在街头不想跑了",
				"text": "电池我收到了，手电又能亮了！我绕进一条小胡同甩掉了那俩人，这会儿坐在一堆废砖头上歇脚……小陈，你知道吗，刚才那人差点把包抢走的一瞬间，我第一反应不是怕合同丢了，是怕包夹层里那封信丢了。你说我是不是魔怔了？",
				"options": [{"id": "ask_box", "tag": "追问", "tone": TONE_WORDS, "text": "“什么信能让你命都不要？”", "say": "老白，什么信能让你命都不要？跟我说说。", "goto": "dead_coordinates"}],
			},
			"blind_trap": {
				"beat": BEAT_BUILD, "value_shift": "好心替他拨电话 → 差点把对方的债主引到自己家门上",
				"text": "（你刚替他拨过去，那边一听你的座机号立刻警觉起来：「你是他什么人？让他别躲，欠条今天不签谁也别想走！」电话没等你挂就被抢挂断了。）老白在那头连声说对不住，差点把你家号码搭进去。",
				"options": [{"id": "cut_link", "tag": "保护", "tone": TONE_NORMAL, "text": "先挂外线护住家里电话，再问他包里到底揣着什么要紧东西", "say": "我先挂了外线！老白你说实话，你包里揣的到底是什么要紧玩意儿？", "goto": "dead_coordinates"}],
			},
			"dead_coordinates": {
				"beat": BEAT_TURN, "value_shift": "以为掮客只认合同 → 他包里藏着一封受托三年却一直没送出去的家书",
				"text": "……是一封信。三年前我在广州跑买卖，一个同乡的老太太托我路过邻县时顺便给她闺女带封信——她闺女嫁去那边五年了，娘儿俩不识字，就托人带口信写信。结果那年我赶上了倒彩电的风口，满脑子都是赚钱，把信压箱底了……后来找到那地址，邻居说搬走了。我就一年一年带着这封信跑，总觉得哪天顺路就能递到，结果一拖就是三年。兄弟，你说人是不是总有笔账拖到最后不敢碰？",
				"options": [
					{"id": "buy_names", "tag": "垫付", "tone": TONE_PAY, "text": "花 120 块钱找邮电方姐查迁址并寄挂号信", "say": "这事我帮你办。我出 120 块钱托邮电方姐查那个片区的搬迁户籍登记，查到后走挂号信寄过去，信封上写清楚原委。", "credits": 120, "goto": "end_names", "outcome": "success", "effects": {"trust": 12, "set_flag": "letter_sent"}},
					{"id": "free_gift", "tag": "劝诫", "tone": TONE_WORDS, "text": "“别放在包里压第四年了，今夜就买票亲自送去。”（需老白交情 ≥ 45）", "say": "老白，别放在包里压第四年了。我劝你今夜就买汽车票亲手送过去，路费不够我先借你——让人家老太太的话当面落地。", "condition": {"trust_min": 45}, "goto": "end_free", "outcome": "success", "effects": {"trust": 8, "set_flag": "letter_sent"}},
					{"id": "words_shame", "tag": "劝诫", "tone": TONE_WORDS, "text": "“钱赚三年翻十倍，一封信三年还没出省。”", "say": "老白，你倒腾钢材三年翻了多少倍，一封家书在你包里躺了三年还没出这个省。", "goto": "end_half", "outcome": "partial", "effects": {"trust": 5, "set_flag": "letter_half", "credits": 60}},
					{"id": "launder", "tag": "逐利", "tone": TONE_DANGER, "text": "“信先放放，先把那笔指标买卖的钱赚到手。”", "say": "先别管一封旧信了，把眼前那笔钢材指标的钱挣到手才是正经。", "goto": "end_launder", "outcome": "partial", "effects": {"credits": 280, "trust": -6}},
					{"id": "ref_ash", "tag": "联系", "tone": TONE_RELAY, "text": "拉「林护士兰姐」一起劝劝这个钻钱眼的掮客（她最会见生死离别）", "say": "老白，我把卫生院的兰姐拉进来说一句——她天天看人床前尽孝和来不及尽孝，你听听她怎么说。", "goto": "end_ash_names", "outcome": "success", "effects": {"trust": 10, "other_contact": "sister_ash", "other_trust": 3, "credits": 110, "set_flag": "letter_sent"}},
				],
			},
			"end_names": {
				"beat": BEAT_CLOSE, "value_shift": "一封压了三年的信 → 终于有了确切的去处",
				"text": "方姐在邮电系统里查人就是内行！不到两小时就查到了闺女的新门牌号，我还托方姐在信封里另外夹了一张信纸，让她亲笔把没带到的话跟老人家写清楚。老白拿着挂号收据站在邮局门口看了半天，跟我说：「兄弟，这单子比我跑十趟广州签的合同都沉。」",
				"options": [_CLOSE_END],
			},
			"end_free": {
				"beat": BEAT_CLOSE, "value_shift": "借路费给他 → 他决定亲手把这趟迟到了三年的路跑完",
				"text": "……成，钱我先借你的，回来连本带利还。那老太太当年是摸黑打着手电走十里路来找我捎信的，这份托付得我自个儿送回去。我已经买了后天一早去邻县的长途汽车票了，回来我把车票根拿给你看——让我也给自己做一回不图钱的事。谢谢你，小陈。",
				"options": [_CLOSE_END],
			},
			"end_half": {
				"beat": BEAT_CLOSE, "value_shift": "脸红了半截 → 先把信塞进邮筒，人还是没敢亲自去",
				"text": "……别说了，脸都让你说红了。我这就去邮局把信寄了，就算地址搬了邮局投递员兴许有法子。信封里我塞五十块钱当耽误这三年的赔罪……另外给你六十块钱茶水钱，刚才借电话的人情我记下了。",
				"options": [_CLOSE_END],
			},
			"end_launder": {
				"beat": BEAT_CLOSE, "value_shift": "做成一笔买卖 → 老白照旧活得风光，只是那封信又回到了包底",
				"text": "痛快！今晚那笔指标真让我谈下来了，你的谢礼 280 块钱已经叫人捎过去！那封信？……嗨，来日方长嘛，等我过完这阵忙季，指定抽时间亲自跑一趟。来来，忙你的去吧，下回请我吃烧鸡。",
				"options": [_CLOSE_END],
			},
			"end_ash_names": {
				"beat": BEAT_CLOSE, "value_shift": "拿算盘打不动的人 → 被医院见惯了离别的人一句话点软",
				"text": "兰姐接过电话只慢慢说了一句：「我在医院见多了，最后一天站在床前的人，从来不是后悔少赚了多少钱的。」电话那头足足安静了一分钟。老白再开口时嗓音有点哑，说钱他一分不少付你谢礼，这封信他明天亲自坐班车送过去。",
				"options": [_CLOSE_END],
			},
		},
	},

	"hub_dispatch_audit": {
		"contact": "dispatch",
		"scope": SCOPE_HUB,
		"title": "凌晨两点的空号话费单",
		"theme_note": "全篇最克制的一根暗线：只给一张打给已注销空号的话费单、一个被折角的县名与方姐没说完的话。绝不点破主角遗憾与亲人身份。",
		"teaser": "邮电支局的方姐打来电话，说是核对长途话费，声音比平常更温和一些，也更慢一些。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "核对几块钱话费的日常小事 → 一笔凌晨打给空号的陌生记录",
				"text": "小陈，睡了没有？我是邮电局的方姐。这月长途话费汇总，你家座机名下有一笔 8 块 4 毛钱的外县长途没结清，单子寄到服务站让你核一下——凌晨两点十一分拨出去的，通话时长两分多钟。你半夜打过长途吗？",
				"options": [
					{"id": "truth", "tag": "说明", "tone": TONE_WORDS, "text": "“我没打过长途，请把被叫号码念给我听听。”", "say": "方姐，我那天不到十点就睡了，没打过长途。您把那个被叫的号码念给我听听。", "goto": "raw_check"},
					{"id": "lie", "tag": "敷衍", "tone": TONE_DANGER, "text": "“可能邻居串门借电话打的吧。”", "say": "哦……那可能是隔壁谁家孩子串门借了电话打出去玩吧，我回头问问。", "goto": "lie_caught", "effects": {"trust": -2}},
					{"id": "fuse", "tag": "物资", "tone": TONE_SUPPLY, "text": "送一枚保险丝给邮电总机换备用零件，顺便细查账单（保险丝 ×1）", "say": "上回听你说总机配电盒的保险丝不好买，我这儿正好有一枚合规格的，给您捎过去，顺便帮我细看那张单子。", "item": "fuse", "count": 1, "goto": "raw_check", "effects": {"trust": 4}},
					{"id": "ref_harbor", "tag": "联系", "tone": TONE_RELAY, "text": "请熟悉线路的老班长陈伯一起判断是不是老线串音", "say": "陈伯以前在矿机修懂电话线路，我把他拉进来说说老线串音的事。", "goto": "old_relay"},
				],
			},
			"raw_check": {
				"beat": BEAT_BUILD, "value_shift": "以为只是邻里误拨 → 方姐查到被叫号码时突然停顿",
				"text": "（纸页翻动声）被叫号码是外省的一个县局号段，开头几位是 314 打头……（方姐忽然停住，算盘珠子的声音也没了）……小陈，这个号码，我有点印象。不对，应该说是刚才查账的时候，我好像在去年的空白话单存根里也见过一串差不多的。",
				"options": [{"id": "hear_it", "text": "“什么号码？您接着说。”", "goto": "the_recording"}],
			},
			"lie_caught": {
				"beat": BEAT_BUILD, "value_shift": "随口遮掩 → 方姐清楚你家电话夜里谁在用",
				"text": "邻居串门？小陈，咱们家属院哪一家半夜两点能来借电话打到外省？你别急着给我编故事。那个被叫号码是……（她忽然又停住了，轻轻叹了口气）……算了，我先跟你说另一件事。",
				"options": [{"id": "confess", "text": "顺着她的语气问：“是不是哪里不对劲？”", "goto": "the_recording"}],
			},
			"old_relay": {
				"beat": BEAT_BUILD, "value_shift": "技术上是老线串音 → 陈伯听完后方姐的一句话却另有意味",
				"text": "陈伯一听就说老矿区的电话线穿在一条铸铁管里，下雨天常把以前留下的旧拨号串过来。方姐在那头嗯了一声，像是同意，又像是没听进去。过了一会儿她小声说：「串音解释得清话费，解释不清有些号为什么有人一直在查。」",
				"options": [{"id": "hear_file", "text": "“方姐，您这句话是什么意思？”", "goto": "the_recording"}],
			},
			"the_recording": {
				"beat": BEAT_TURN, "value_shift": "八块四毛钱的糊涂账 → 那个被拨的号码早已注销停机，而有人查过它不止一次",
				"text": "方姐把声音压得很低：「那个 314 开头的号码，前年就注销停机了，是个空号。凌晨两点打给一个空号，按理讲根本不该产生两分多钟的话费，除非——总机那边有人在人工接续的时候，把它接到了一个旧口子上。还有……小陈，去年冬天你也托我帮你留意过一个外省的老号码，是不是？刚才我翻去年的存根，才发现这两个号只差最后一位。」（电话那头安静了几秒。她没有问那个号码是谁家的。）",
				"options": [
					{"id": "take_tape", "tag": "请求", "tone": TONE_WORDS, "text": "“方姐，您把县名告诉我吧。详细门牌我自己留着查。”", "say": "……方姐，您把那个县名告诉我吧。后面的具体地址，我自己慢慢查。", "goto": "end_keep", "outcome": "success", "effects": {"set_flag": "kept_county_name", "trust": 10, "credits": 100}},
					{"id": "share_burden", "tag": "托付", "tone": TONE_WORDS, "text": "“别给别人看，也别现在问我为什么。”", "say": "方姐，这两张存根您能不能替我收在抽屉里？别给旁人看，也先别问我为什么。", "goto": "end_shared", "outcome": "success", "effects": {"set_flag": "kept_county_name", "trust": 13, "credits": 80}},
					{"id": "seal_it", "tag": "圆场", "tone": TONE_NORMAL, "text": "“可能真是串音吧，8 块 4 我明儿去交。”", "say": "嗨，可能真是线路串音搞出来的糊涂账。8 块 4 我明天下班顺路去邮电局交，辛苦方姐了。", "goto": "end_seal", "outcome": "partial", "effects": {"set_flag": "bill_paid_dropped", "trust": 5, "credits": 60}},
				],
			},
			"end_keep": {
				"beat": BEAT_CLOSE, "value_shift": "一个朦胧的县名 → 被写在挂历背面，最后却停笔没有描下去",
				"text": "方姐把县名和乡镇名轻轻念了一遍（她特意避开了街道门牌），然后说你这句「我自己查」她听见了。她没再问你要找谁，只叮嘱你电话机别受潮。挂电话前她说：「小陈，人有时候心里搁着一个人，日子久了不说不代表忘了。你忙吧。」（你撕下挂历背面一角把地名写下。写完，笔尖在纸角摩挲了很久，最后只把那一小块纸折了两道塞进兜里。）",
				"options": [_CLOSE_END],
			},
			"end_shared": {
				"beat": BEAT_CLOSE, "value_shift": "不敢当面拆开的旧纸 → 交给一个可信的人代为保管",
				"text": "方姐在那头轻轻「嗯」了一声，很干脆地答应了：「我找个牛皮纸信封装好，锁我办公桌最底下那格，不上交，不给别的人看。什么时候你想要了，来邮电局找我。」她顿了顿又补了一句：「你上回托我留意那号码的时候，声音就跟今天一样，轻得好像怕吓着谁。行了，夜深了，早点睡。」（你放下听筒，从抽屉里摸出那只旧铁皮小青蛙握在手心里，凉凉的。过了一会儿，你把它放回了原处。）",
				"options": [_CLOSE_END],
			},
			"end_seal": {
				"beat": BEAT_CLOSE, "value_shift": "话到嘴边又收回去 → 把那一页翻篇了，却没有撕掉",
				"text": "方姐在那头静了一下，随即顺着你给的台阶笑了笑：「也是，老设备了，串音常有。话费不用你交八块四，我给你按机器误差核销了，下月再看账单吧。」挂电话前她忽然又喊了你一声名字，你「欸」了一声，她却只是说：「没事，灯泡换瓦数大点的吧，屋里亮点儿好。」",
				"options": [_CLOSE_END],
			},
		},
	},

	# ---------------------------------------------------------------- 局内事件来电（全部 0 回合）
	"raid_first_alert": {
		"contact": "sister_ash",
		"scope": SCOPE_RAID,
		"title": "现场哼的半句小调",
		"theme_note": "包扎与支援是实利，「转」只是她听见主角紧张时哼的半句童谣——主角以「记不得名字」含糊带过，极轻暗示。",
		"teaser": "你在废弃库房那边被几拨人追得绕了巷，随身带的电话响了，是卫生院的林兰。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "惊险奔逃的心跳 → 电话那头有人替你盯着心跳节奏",
				"text": "小陈？你在电话那头喘得跟风箱似的，刚才我听见服务站的人说你那边动起手了！你现在找着地方躲稳当了没有？别硬逞强。",
				"options": [
					{"id": "calm", "tag": "配合", "tone": TONE_WORDS, "text": "“兰姐，你说怎么弄，我照着做。”", "say": "找着背风的墙根了。兰姐，你说怎么弄，我照着做。", "goto": "treat"},
					{"id": "tape", "tag": "物资", "tone": TONE_SUPPLY, "text": "用随身一卷胶带把敷料固定牢（胶带 ×1）", "say": "我身上有胶带，把袖口的纱布缠结实点儿。", "item": "tape", "count": 1, "goto": "treat", "effects": {"trust": 3}},
					{"id": "ref_sparks", "tag": "联系", "tone": TONE_RELAY, "text": "请她把懂机械的小芳也叫上，提醒你哪边巷口少人", "say": "你把家电铺小芳也叫上来说说，她白天从这片巷子过，知道哪条窄道能绕。", "goto": "cover_gap", "effects": {"energy": 2, "trust": 2}},
					{"id": "shut", "tag": "拒绝", "tone": TONE_DANGER, "text": "“忙着呢，别打过来添乱！”", "say": "我这正忙着呢，兰姐先挂了啊！", "goto": "end_rough", "outcome": "failed", "effects": {"trust": -6}},
				],
			},
			"treat": {
				"beat": BEAT_BUILD, "value_shift": "伤口火辣辣的 → 手慢慢稳下来，嘴里却漏出一点声音",
				"text": "对，纱布压住，胶带横着封两道……好了，血不往外渗了。你听我说话慢下来没有？……欸？你嘴里哼哼的这是什么调儿？",
				"options": [{"id": "notice_tap", "text": "愣了一下：“我哼歌了？”", "goto": "knock_code"}],
			},
			"cover_gap": {
				"beat": BEAT_BUILD, "value_shift": "险道被指点明白 → 紧绷的神经一松，下意识哼了半句",
				"text": "小芳告诉你走东边那条窄巷绕开人了，你瞧，喘匀气儿了吧。刚才等信号的时候我听见你对着话筒哼了半截曲子，轻轻的，跟哄小孩睡觉似的。",
				"options": [{"id": "notice_tap2", "text": "“哦……随口哼哼的。”", "goto": "knock_code"}],
			},
			"knock_code": {
				"beat": BEAT_TURN, "value_shift": "一段无意的老旋律 → 她多问了一句，被他轻飘飘地岔开了",
				"text": "「挺好听的，像小时候供销社门口喇叭里老放的那一类。」林兰在电话那头随口笑了笑，「谁教你的？我妈以前也哼过差不多的。」（你握着话筒的指节微微紧了一下，随即又松开。）",
				"options": [
					{"id": "oath", "tag": "应酬", "tone": TONE_WORDS, "text": "“记不清了，小时候街边听的。回头请兰姐吃凉粉。”", "say": "嗨，记不清谁教的了，小时候在街上瞎听的。等我回去请兰姐吃碗冰粉凉粉。", "goto": "end_oath", "outcome": "success", "effects": {"heal": 30, "trust": 6}},
					{"id": "quiet", "tag": "回避", "tone": TONE_NORMAL, "text": "“不记得名字，先不聊这个了。”", "say": "调子还记得个大概，名字早忘了。先不聊这个了，兰姐我接着往前赶。", "goto": "end_quiet", "outcome": "partial", "effects": {"heal": 22, "trust": 2}},
					{"id": "deny", "tag": "否认", "tone": TONE_DANGER, "text": "“你听错了，是风声。”", "say": "你听岔了吧，那是风吹巷子的声儿。我挂了。", "goto": "end_deny", "outcome": "failed", "effects": {"heal": 10}},
				],
			},
			"end_oath": {
				"beat": BEAT_CLOSE, "value_shift": "一丝没说出口的旧事 → 被一碗凉粉的话题轻轻盖住",
				"text": "「行，你说的啊，冰粉加红糖！」林兰在那头笑了，刚才那一瞬的安静像没发生过。她叮嘱你把伤口别沾生水，又告诉你服务站刚派了个修线路师傅从南面过来，你正好能搭个伴儿顺一段路。",
				"options": [_CLOSE_END],
			},
			"end_quiet": {
				"beat": BEAT_CLOSE, "value_shift": "不愿多谈 → 对方体贴地收住了话头",
				"text": "「好，正事要紧。」林兰没再多问，只说回去以后要是伤口红肿了别拖着，直接来卫生院找她。挂了电话，巷子里安静得只剩你自己的脚步声。",
				"options": [_CLOSE_END],
			},
			"end_deny": {
				"beat": BEAT_CLOSE, "value_shift": "一句否认 → 把别人的关心也挡在了门外",
				"text": "电话那头静了一下，林兰只说了句「随你吧，自己小心」，就先挂断了。风声确实还在巷子里吹着。",
				"options": [_CLOSE_END],
			},
			"end_rough": {
				"beat": BEAT_CLOSE, "value_shift": "一句急话 → 电话挂得快，关心却被 BP 机留了下来",
				"text": "嘟——电话已经挂了。过了两分钟，你的 BP 机震了一下，屏幕上是她呼台留的四个字：「小心、回来。」",
				"options": [_CLOSE_END],
			},
		},
	},

	"raid_sub_signal": {
		"contact": "sparks",
		"scope": SCOPE_RAID,
		"title": "井下电话串来的老广播",
		"theme_note": "修电话线时串进一段旧广播旋律；主角的反应只用「握着话筒没说话」呈现，不解释含义。",
		"teaser": "你下到独立限时的老泵房巷道里，带的磁石电话突然杂音大得像炒菜。家电铺小芳在那头扯着嗓子喊。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "进狭小旧巷道 → 电话一坏，地面就摸不到你的情况",
				"text": "喂？小陈你说话跟隔着水缸似的！那底下老泵房的电线都浸潮了，磁石电话摇半天摇不出总机！你自己在那儿黑灯瞎火的可得当心时间，我还等着给你家捎话呢！",
				"options": [
					{"id": "fuse", "tag": "物资", "tone": TONE_SUPPLY, "text": "换一枚好保险丝稳住话机供电（保险丝 ×1）", "say": "我包里正好有保险丝，换一个上去试试。", "item": "fuse", "count": 1, "goto": "tune_clean", "effects": {"trust": 3}},
					{"id": "tune", "tag": "请教", "tone": TONE_WORDS, "text": "“你教我先拧哪根。”", "say": "保险丝先留着，我用手套把接线柱擦干再拧线头，你教我先拧哪根。", "goto": "tune_manual"},
					{"id": "ref_dispatch", "tag": "联系", "tone": TONE_RELAY, "text": "让她请邮电方姐在总机上帮你摇振铃对线", "say": "你让邮电方姐从总机那头帮我摇一下铃，看看是不是外线断了。", "goto": "official_sync"},
					{"id": "self", "text": "“不用了，我自己盯着表就行。”", "say": "算了，我自己看着手表计时就行。", "goto": "end_no_help", "outcome": "failed"},
				],
			},
			"tune_manual": {
				"beat": BEAT_BUILD, "value_shift": "两根接线柱 → 手潮碰错一根就冒火花",
				"text": "接线盒里左边那个是进户线桩，右边那个细一点的是振铃线圈！你可看清楚漆皮颜色再下手，先拧哪一个？",
				"options": [
					{"id": "right_wire", "tag": "指导", "tone": TONE_WORDS, "text": "先擦干左边粗线桩再紧螺丝", "say": "先擦左边粗线桩，擦干了拿干布裹着拧紧。", "goto": "clock_lock", "effects": {"trust": 4}},
					{"id": "wrong_wire", "tag": "冒险", "tone": TONE_DANGER, "text": "直接拿手拧那根细线圈线头", "say": "直接拧那根细的就行吧！", "goto": "clock_lock", "effects": {"trust": -3, "turns": 2}},
				],
			},
			"tune_clean": {
				"beat": BEAT_BUILD, "value_shift": "保险丝换新 → 话机灯亮了，听筒里却多了一段不属于这边的声音",
				"text": "指示灯亮了！这回声音透亮多了——不对，小陈，我听你这头除了你的喘气声，怎么还有一段咿咿呀呀唱戏的声音？你屋里开收音机了？",
				"options": [{"id": "listen_2", "text": "把听筒凑近耳朵：“我这儿没开收音机……是串线了。”", "goto": "clock_lock"}],
			},
			"official_sync": {
				"beat": BEAT_BUILD, "value_shift": "总机帮忙摇铃接通 → 背景杂音里浮出一段模糊的旧广播声",
				"text": "方姐在总机上帮你摇通了，线路一下子清楚了。可她刚跟旁边人说了句「这条线串到南二路了」，背景里就漏出来一段唱歌片的调子，断断续续的。",
				"options": [{"id": "listen_3", "text": "“别挂，让它再放两句。”", "goto": "clock_lock"}],
			},
			"clock_lock": {
				"beat": BEAT_TURN, "value_shift": "一段莫名其妙的串音老歌 → 你听了几秒，手里的话筒忽然忘了放下",
				"text": "（听筒深处，是一段老广播唱片里放的歌，旋律慢，歌词咬字不太清，中间夹着一个女声含混地跟着哼了两个小节——随后线一抖，歌声断了。）小芳在那头奇怪地喊你：「小陈？小陈你咋不说话了？是不是信号又断了？串线这种事老矿区的线常有，你别往心里去啊。」",
				"options": [
					{"id": "record_and_go", "tag": "求助", "tone": TONE_WORDS, "text": "“没断，听着呢。趁线好帮我把时限信号稳住。”", "say": "没断，我听着呢。……小芳，趁这条线顺，帮我看能不能把话机剩余时间再多留一会儿。", "goto": "end_record", "outcome": "success", "effects": {"turns": 8, "trust": 5, "set_flag": "sub_beacon_log"}},
					{"id": "mute_and_run", "tag": "安排", "tone": TONE_NORMAL, "text": "“把杂音滤了，先帮我看清时限。”", "say": "把背景那点儿杂声给我滤掉吧，吵得人分心，先帮我把时限看清。", "goto": "end_mute", "outcome": "partial", "effects": {"turns": 4, "heal": 20}},
					{"id": "call_07", "tag": "联系", "tone": TONE_RELAY, "text": "让邮电方姐从总机查一下这条串音线接的是哪片区的线路（以线路维护为名）", "say": "请方姐顺手查一下刚才串过来的是哪一片区的线，只说线路维护要核对，别提别的。", "goto": "end_07_verify", "outcome": "success", "effects": {"turns": 6, "energy": 3, "set_flag": "sub_beacon_log"}},
				],
			},
			"end_record": {
				"beat": BEAT_CLOSE, "value_shift": "多出来的几拍余量 → 也能多一点时间在这条老巷道里弄明白一点事",
				"text": "小芳手脚麻利地把备用中继给你并上了，给你多抢出来八拍余量。她嘴快，叽叽喳喳又说了好几句维修铺里的趣事，把刚才那点奇怪的安静盖了过去。刚才那半首歌唱到了哪里，只有你自己还记得。",
				"options": [_CLOSE_END],
			},
			"end_mute": {
				"beat": BEAT_CLOSE, "value_shift": "滤掉了杂音 → 也顺手关上了一扇不知道通向哪儿的窗",
				"text": "「好嘞，我给你加了个滤波的电容，干净多了！」小芳说得轻松。听筒里只剩下沙沙的电流底声。刚才那段旋律像是做了一场很短的白日梦。时限给你抢回四拍，眼前的事还得先办好。",
				"options": [_CLOSE_END],
			},
			"end_07_verify": {
				"beat": BEAT_CLOSE, "value_shift": "一个片区名 → 方姐只说「那一片早拆了大半了」，其余没说",
				"text": "方姐在那头查了一会儿，声音很平淡地回了一句：「南二路那片旧家属平房，前年拆迁搬了大半了，剩下的线路早割接乱了，串到哪儿都有可能。」她没多解释。多出来的六拍时限和电量已经给你接上——可那首老歌，到底是哪个片区剩下的哪一户还在放呢？",
				"options": [_CLOSE_END],
			},
			"end_no_help": {
				"beat": BEAT_CLOSE, "value_shift": "独自硬撑 → 省了帮忙，也少了双替你看时间的眼睛",
				"text": "「行吧，那你自己盯紧点表啊！每隔一刻钟给我摇个电话报平安。」小芳在电话那头还是忍不住多嘱咐了一句才挂。",
				"options": [_CLOSE_END],
			},
		},
	},

	"raid_portal_open": {
		"contact": "broker",
		"scope": SCOPE_RAID,
		"title": "缠着红布条的旧电缆",
		"theme_note": "棋盘传送门连通在电话里被解释为老通风风门联动串响；「转」是红毛线记号的小细节，不给解释。",
		"teaser": "主图里两扇连通的老风门同时一开，井下压风管道呜呜地吹响了。皮包老白正巧在这时呼了你。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "巷道风门一开的怪动静 → 皮包老白闻到了铜电缆的买卖味",
				"text": "喂喂，小陈！我刚才呼你你怎么才回话？我听别人说你正往老矿区北头那边钻呢！那地方这几天有人收高价废电缆和旧电机铜线——你要是顺手能弄点儿出来，我包销路，咱爷俩五五分账！",
				"options": [
					{"id": "haggle", "tag": "谈判", "tone": TONE_WORDS, "text": "“五五分？那我下去替你担的风险算什么？”", "say": "老白，我下去担惊受怕，你站街上打个电话就要拿一半？", "goto": "price_talk"},
					{"id": "wire", "tag": "物资", "tone": TONE_SUPPLY, "text": "不白帮他跑，要点定金材料费（铜线 ×2）", "say": "想让我帮你多弄，你先拿点定金材料钱出来。", "item": "copper_wire", "count": 2, "goto": "filter_pay"},
					{"id": "ref_sparks", "tag": "联系", "tone": TONE_RELAY, "text": "拉小芳做中间见证人：“要有合同白纸黑字写清楚”", "say": "空口无凭我不信。拉小芳进来作个见证，怎么收怎么分白纸黑字写清楚。", "goto": "joint_read"},
				],
			},
			"price_talk": {
				"beat": BEAT_BUILD, "value_shift": "唇枪舌剑 → 老白让步到三七分，还不忘打听你周围的情况",
				"text": "行行行！三七！你七我三总行了吧！我这纯粹是看在老交情上给你让大头……对了小陈，我听着你那边背景风声不对啊，怎么跟吹哨子似的呜呜响？",
				"options": [{"id": "hear_narrow", "text": "“风门一开，旧压风管串风的声音，跟电话串线似的。”", "goto": "ripple_voice"}],
			},
			"filter_pay": {
				"beat": BEAT_BUILD, "value_shift": "收到定金材料 → 老白听出你那边风声里夹着人走动声",
				"text": "这还像句实在话！铜线钱我马上让跑腿的给你折算钱款发过去……欸，你别挂！你听没听见你那边管道里好像有金属在碰？是不是有别人跟你走一条道呢？",
				"options": [{"id": "play_old", "text": "屏住呼吸听了一下四周", "goto": "ripple_voice"}],
			},
			"joint_read": {
				"beat": BEAT_BUILD, "value_shift": "拉个中间人作保 → 小芳一句话岔开了老白的套话",
				"text": "小芳把分成比例一笔一笔记在本子上，说老白敢赖账她就把他送修的收音机全贴条不给他！三个人正说着笑，管道里的风声忽然把某种铁碰铁的声音送得很近。",
				"options": [{"id": "ask_why", "text": "把话筒往管道方向偏了偏", "goto": "ripple_voice"}],
			},
			"ripple_voice": {
				"beat": BEAT_TURN, "value_shift": "谈的是废铜生意 → 手电照到的一截红毛线让空气微微一顿",
				"text": "（风道旁边挂着一捆拆下来的旧矿用电缆，外皮烂了大半，头上却用一小截洗得发白的红毛线整整齐齐扎了个结——不像现在随便捆东西的粗绳）老白在那头听你半晌没说话，问：「你那边咋没动静了？看到啥了？」",
				"options": [
					{"id": "deal_truth", "tag": "谈判", "tone": TONE_SUPPLY, "text": "“看错了，就是个旧线头。分成按三七写死。”", "say": "风大看花了眼。把三七分成写死，货款结了再来找我谈下一笔。", "goto": "end_deal", "outcome": "success", "effects": {"credits": 150, "trust": 5, "set_flag": "buyer_alias"}},
					{"id": "demand_repay", "tag": "追问", "tone": TONE_WORDS, "text": "“老白，以前井下工人系红毛线，是干什么用的？”", "say": "老白，问你个老行当的事。以前井下干活的，为什么在东西上系红毛线？", "goto": "end_repay", "outcome": "success", "effects": {"credits": 60, "trust": 9, "set_flag": "buyer_alias"}},
					{"id": "just_power", "tag": "催款", "tone": TONE_DANGER, "text": "“别扯闲篇，先把货款打来。”", "say": "少说这些有的没的，把你答应的货款先打过来，我这儿忙着呢。", "goto": "end_power", "outcome": "partial", "effects": {"energy": 5, "trust": -4}},
				],
			},
			"end_deal": {
				"beat": BEAT_CLOSE, "value_shift": "谈成了一笔买卖 → 那截红毛线还在余光里留着",
				"text": "「好，爽快！150 块钱一分不少给你转过去，下回有货还找我！」老白乐呵呵地挂了电话。你把手电从那截红毛线上挪开，继续往前走。扎的手法很笨，像是不常做针线活的人一圈一圈慢慢绕上去的。",
				"options": [_CLOSE_END],
			},
			"end_repay": {
				"beat": BEAT_CLOSE, "value_shift": "一句随口问出的老习俗 → 老人把最朴实的念想说了出来",
				"text": "老白在电话那头「哟」了一声，居然没开玩笑：「以前下井黑灯瞎火的，家里媳妇怕自家男人上不来，就给矿灯、工具包上系根红毛线。图个啥？图个一身红冲冲邪气，人能找到回家的路呗。」他说完还感慨了一句现在年轻人都不讲究这些了。……你低下头看了看工具包上别着的手电，轻轻笑了一下，没告诉他你为什么问这个。",
				"options": [_CLOSE_END],
			},
			"end_power": {
				"beat": BEAT_CLOSE, "value_shift": "钱货两清 → 心里那点异样也被很快压下去",
				"text": "钱款很快到账，老白又推销了两句别的门路就挂了。巷道里重新安静，只剩风穿过旧管道。",
				"options": [_CLOSE_END],
			},
		},
	},

	"raid_device_shock": {
		"contact": "harbor",
		"scope": SCOPE_RAID,
		"title": "老水泵的节奏",
		"theme_note": "机关脉冲的间隙里，陈伯感慨的是自己年轻时的岁月；主角只用行动回应，不涉及自身往事。",
		"teaser": "场子里老联动水泵和机关刚走完一轮，码头老班长陈伯在电话里一下就听出了这动静。",
		"start": "root",
		"nodes": {
			"root": {
				"beat": BEAT_OPEN, "value_shift": "机关轰鸣的危险 → 一位老矿工的耳朵成了你的避雷针",
				"text": "小陈，刚才电话里「哐当」那一声是七十年代装的那种老联动泵阀吧？那东西爱卡半拍！你听着它的动静走，别硬闯，要不要叔给你念个节奏？",
				"options": [
					{"id": "rhythm", "tag": "配合", "tone": TONE_WORDS, "text": "听陈伯报节拍，卡它的空档走", "say": "陈伯您报，我踩着您的点儿走！", "goto": "beat_safe"},
					{"id": "ref_sparks", "tag": "联系", "tone": TONE_RELAY, "text": "请小芳在远端电话配电箱里帮你掐一下闸", "say": "我把小芳也叫上，让她试试能不能在地面电箱里帮您断它半拍。", "goto": "coil_lock"},
					{"id": "pay", "tag": "垫付", "tone": TONE_PAY, "text": "花 80 块钱托陈伯找地面机修工帮你拉一条临时旁路管", "say": "我出八十块钱，陈伯您找相熟的机修师傅在地表给那段支管加个旁通阀。", "credits": 80, "goto": "bypass_on"},
					{"id": "own", "text": "“不用，我自己能看准。”", "say": "我自己能看准时机，不用麻烦您。", "goto": "end_alone", "outcome": "failed"},
				],
			},
			"beat_safe": {
				"beat": BEAT_BUILD, "value_shift": "手忙脚乱 → 跟着老人的口令一步也没踩错",
				"text": "好嘞：哐、哐——停！就这时候迈腿！……漂亮！你听听，过去了吧？叔年轻那会儿在这号机器旁边闭着眼都能听出它还剩几分劲。",
				"options": [{"id": "ask_echo", "text": "“叔您跟这机器还真有感情。”", "goto": "shift_memory"}],
			},
			"coil_lock": {
				"beat": BEAT_BUILD, "value_shift": "电流被小芳从地面掐停 → 周围一下安静得能听见人的呼吸",
				"text": "小芳在那边噼里啪啦拨拉电闸，泵声一下小了一半。陈伯在电话里笑着夸她手快，笑着笑着叹了口气：「这种老机器声音一停，耳朵里倒显得空落落的。」",
				"options": [{"id": "ask_pipe", "text": "“怎么，听机器声听习惯了？”", "goto": "shift_memory"}],
			},
			"bypass_on": {
				"beat": BEAT_BUILD, "value_shift": "旁通阀拧开 → 压力缓了，陈伯的话也慢了下来",
				"text": "机修班的刘胖子已经帮我把旁通管给拧上了，你这会儿周围水气该小多了。这八十块钱回头让服务站想办法报……刚才拧阀门的时候我一看，这螺母还是当年我们车间自己车出来的。",
				"options": [{"id": "ask_door", "text": "“都用了快二十年了。”", "goto": "shift_memory"}],
			},
			"shift_memory": {
				"beat": BEAT_TURN, "value_shift": "机器还是那台老机器 → 用机器的人却都老了",
				"text": "可不是嘛，二十多年了。那阵子我才二十来岁，跟你现在差不多大，下了井一身使不完的劲儿，工友们在底下喊一嗓子，隔着两条巷子都能答应。总觉着日子长着呢，一碗酒能喝到月亮上来。现在机器还在转，当年一个班的人，有的退休了，有的去南方了，有的……早就不在这世上了。小陈，你说时间这东西，咋过得这么快呢？",
				"options": [
					{"id": "with_him", "tag": "安慰", "tone": TONE_WORDS, "text": "“人还在的老兄弟好好处，日子照样过得热乎。”", "say": "陈伯，走散的人咱记着，还在身边的更得好好处。今晚下班您别在传达室凑活了，我拎半斤猪头肉去找您喝一口。", "goto": "end_together", "outcome": "success", "effects": {"heal": 25, "turns": 5, "trust": 10}},
					{"id": "ref_ash", "tag": "联系", "tone": TONE_RELAY, "text": "把林护士也拉进来劝劝他，顺便帮你处理一下伤口", "say": "陈伯，我把卫生院的兰姐也喊上，她最会劝人，顺便让她看看我胳膊蹭破的地方。", "goto": "end_ash", "outcome": "success", "effects": {"heal": 30, "turns": 4, "other_contact": "sister_ash", "other_trust": 3}},
					{"id": "only_clock", "tag": "转题", "tone": TONE_NORMAL, "text": "“等回去喝，先给我报下一拍。”", "say": "酒先欠着，回去一定喝！先给我报下一拍空隙在哪儿。", "goto": "end_clock", "outcome": "partial", "effects": {"turns": 6}},
				],
			},
			"end_together": {
				"beat": BEAT_CLOSE, "value_shift": "老人怀旧的一丝惆怅 → 被一顿约好的酒冲得暖洋洋",
				"text": "「哎！好！这可是你说的，不许耍赖！」陈伯一下子又乐了，嗓门震得听筒嗡嗡响。他又精神抖擞地替你报完了后头三拍的空档，还额外叮嘱你把回程的时间预留足——「人上了岁数才知道，准点回家吃饭比啥都强。」",
				"options": [_CLOSE_END],
			},
			"end_ash": {
				"beat": BEAT_CLOSE, "value_shift": "一个人的感慨 → 变成电话线两头三个人的笑声",
				"text": "林兰一听陈伯感慨岁月，笑着怼了他一句：「陈师傅你上个月才给自己买了辆新摩托，天天擦得锃亮，这叫日子过不下去了？」陈伯被说得哈哈大笑。三个人聊了两句工夫，你的伤口也包好了，时间余量也宽裕了，挺暖和的一段插曲。",
				"options": [_CLOSE_END],
			},
			"end_clock": {
				"beat": BEAT_CLOSE, "value_shift": "点到为止 → 正事没耽误，下一顿酒接着约",
				"text": "「哈哈，也是，正事要紧！」陈伯爽快地答应，利落报完了接下来的节拍间隙。这趟算完，他还惦记着那顿酒呢。",
				"options": [_CLOSE_END],
			},
			"end_alone": {
				"beat": BEAT_CLOSE, "value_shift": "自信单干 → 省了一句啰嗦",
				"text": "「行，你自己机灵点！」陈伯笑骂一句就挂了，「回头身上有伤了可主动来卫生所报个到，别学年轻人硬撑！」",
				"options": [_CLOSE_END],
			},
		},
	},
}


static func contact(contact_id: String) -> Dictionary:
	var raw: Variant = CONTACTS.get(contact_id, null)
	if raw is Dictionary:
		return raw
	return {}


static func call_def(call_id: String) -> Dictionary:
	var raw: Variant = CALLS.get(call_id, null)
	if raw is Dictionary:
		return raw
	return {}


static func trigger_calls(trigger: String) -> Array[String]:
	var out: Array[String] = []
	var raw: Variant = TRIGGERS.get(trigger, null)
	if raw is Array:
		for entry: Variant in raw:
			out.append(String(entry))
	return out
