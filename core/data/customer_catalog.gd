class_name CustomerCatalog
extends RefCounted
## 柜台短单，不扩写主线人物关系。每次安全撤离后轮换一批。

const VISITORS := [
	{"name": "住在后街的阿婆", "item": "cloth", "portrait": "granny",
		"line": "小陈，有结实点的布吗？家里的窗帘又让风扯破了。",
		"sold_line": "就是这样的。回去把窗帘补好，夜里就不漏风了。谢了，小陈。",
		"leave_line": "没事，不急。我再去街上转转。"},
	{"name": "刚下班的矿工", "item": "fuse", "portrait": "miner",
		"line": "刚下工，家里灯又不亮了。你这儿还有保险丝吗？",
		"sold_line": "行，拿回去试试。总不能摸黑吃晚饭。钱搁这儿了。",
		"leave_line": "成，那我去隔壁问问。你忙。"},
	{"name": "来赶集的村民", "item": "tape", "portrait": "villager", "kind": "sell",
		"line": "家里多出一卷胶带，还没拆。搁这儿了，你看看收不收？",
		"sold_line": "行，就这个价。东西留下，钱我收好了。回见。",
		"leave_line": "那我先带回去，改天再说。"},
]


static func visitor(extractions: int, index: int) -> Dictionary:
	if index < 0 or index >= VISITORS.size():
		return {}
	var result: Dictionary = VISITORS[(extractions + index) % VISITORS.size()].duplicate()
	result["token"] = "%d:%d" % [extractions, index]
	result["price"] = maxi(1, int(LootCatalog.item_def(result.item).get("value", 1)))
	return result
