class_name LootSystem
extends GxSystem
## 搜刮规则：容器要搜几回合、搜满掉什么（按容器档位的权重表抽品质，再在品质内随机取物品）。


func container_turns(tier: String) -> int:
	var container: Dictionary = LootCatalog.container_def(tier)
	return int(container.get("turns", 0))


## 抽一次该容器档位的战利品，返回物品定义 id 列表（不含 uid，uid 由调用方分配）。
func roll_def_ids(tier: String, rng: RandomNumberGenerator) -> Array[String]:
	var out: Array[String] = []
	var container: Dictionary = LootCatalog.container_def(tier)
	if container.is_empty() or rng == null:
		return out
	var count_range: Array = container.get("count", [1, 1])
	var low: int = int(count_range[0])
	var high: int = int(count_range[1])
	var count: int = rng.randi_range(low, high)
	var drops: Array = container.get("drops", [])
	for _i: int in range(count):
		var drop_tier: String = _roll_tier(drops, rng)
		var pool: Array[String] = LootCatalog.items_of_tier(drop_tier)
		if pool.is_empty():
			continue
		out.append(pool[rng.randi_range(0, pool.size() - 1)])
	return out


func _roll_tier(drops: Array, rng: RandomNumberGenerator) -> String:
	var total: float = 0.0
	for drop: Dictionary in drops:
		total += float(drop.get("weight", 0))
	if total <= 0.0:
		return ""
	var roll: float = rng.randf() * total
	var acc: float = 0.0
	for drop: Dictionary in drops:
		acc += float(drop.get("weight", 0))
		if roll < acc:
			return String(drop.get("tier", ""))
	if drops.is_empty():
		return ""
	var last: Dictionary = drops[drops.size() - 1]
	return String(last.get("tier", ""))
