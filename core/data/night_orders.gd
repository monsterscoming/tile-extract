class_name NightOrders
extends RefCounted
## 1993 年秋。电话主线之外，夜班邮路的三张工作票。id 用于存档，不随标题修改。
const RELAY := "res://core/data/relay.tres"
const BASIN := "res://core/data/basin.tres"
const TIDAL := "res://core/data/tidal.tres"
const EXCHANGE := "res://core/data/night_exchange.tres"
const TASKS := [
	{"id":"night_mail", "kind":"支线", "department":"邮电支局", "title":"末班邮袋",
	"brief":"二十一点四十，末班车空着邮袋回了站。收发室的老邹不肯拉闸，说今天那张报平安的电报，得赶在换班前送到。",
	"objective":"找收发员问路，带回沾水的电报底联。", "metric":"stages", "target":2, "reward":850, "requires":"",
	"stages":[
		{"map":RELAY,"goal":"talk","objective":"到西南角问拾荒客老邹，再撤离", "x":2,"y":5,
		"line":"电报没丢。你看这半个蓝戳。明晚去旧井口，地刺底下有个装饭票的铁盒。",
		"ops":[{"x":2,"y":5,"kind":"scavenger","value":""}]},
		{"map":BASIN,"goal":"collect","objective":"从旧井口取回电报底联并撤离", "x":7,"y":21,
		"ops":[{"x":7,"y":21,"kind":"hide","value":""},{"x":7,"y":21,"kind":"item","value":"蓝戳电报底联"}]}
	]},
	{"id":"night_switch", "kind":"支线", "department":"邮电支局", "title":"零点转接",
	"brief":"底联背面写着一个停用的分机号。拆掉的线没有剪断，全被值班员盘进了楼下的旧总机房。老邹说，谁等过电话，谁就知道。",
	"objective":"回北岭找旧总机房，在船坞核对夜班记录。", "metric":"stages", "target":2, "reward":1150, "requires":"night_mail",
	"stages":[
		{"map":RELAY,"goal":"visit","objective":"下旧总机房，走返回口，再从北岭撤离", "x":4,"y":4,
		"ops":[{"x":4,"y":4,"kind":"hide","value":""},{"x":4,"y":4,"kind":"portal","value":EXCHANGE}]},
		{"map":TIDAL,"goal":"search","objective":"搜完沉船滩的蓝漆档案箱并撤离", "x":10,"y":27,
		"ops":[{"x":10,"y":27,"kind":"hide","value":""},{"x":10,"y":27,"kind":"blue","value":""}]}
	]},
	{"id":"night_reply", "kind":"委托", "department":"综合服务站", "title":"给早班留盏灯",
	"brief":"夜班簿上没有人名，只有一句“听见了，谢谢”。值班室的灯泡坏了。陈默从工具柜里摸出一只新灯泡，去北岭交班。",
	"objective":"去见老邹，把夜班交给早班。", "metric":"stages", "target":1, "reward":650, "requires":"night_switch",
	"stages":[
		{"map":RELAY,"goal":"talk","objective":"到北侧值班室交班，再撤离", "x":8,"y":1,
		"line":"灯我换。你把伞带走吧。天亮了，卖早点的也该支摊了。",
		"ops":[{"x":8,"y":1,"kind":"scavenger","value":""},{"x":9,"y":2,"kind":"hide","value":""},{"x":9,"y":2,"kind":"power","value":""}]}
	]}
]
