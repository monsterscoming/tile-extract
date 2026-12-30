class_name TraderCatalog
extends RefCounted
## 电话交易员「信托商店·老周」的回收与换购数据（纯静态数据，本地维护，不同步 Notion）。
## 规则：回收按物品价值的 SELL_RATIO 折价换信用；柜台装备/物资用信用购买；「以物换物」用材料直接换装备。
## 下列价格与换购配方均为占位数值，后续再统一调。

## 回收折价：物品价值 × 该比例（向下取整，至少 1 信用）；装备按柜台价的同比例回收。
const SELL_RATIO := 0.6

## 装备柜台价（信用）：主武器 / 护具 / 核心 / 背包，共 12 件（与 FieldKit.GEAR 对齐）。
const GEAR_PRICES := {
	"kit_blue": 300, "kit_orange": 380, "kit_purple": 320,
	"kit_plate": 300, "kit_coil": 320, "kit_dash": 300,
	"kit_resonance": 280, "kit_flow": 260, "kit_reverse": 280,
	"kit_pack_light": 160, "kit_pack_std": 240, "kit_pack_heavy": 340,
}

## 柜台常备物资（信用价 = LootCatalog 价值的 STOCK_MARKUP 倍）。
const STOCK := ["tape", "fuse", "smoke_pod", "ration", "medkit"]
const STOCK_MARKUP := 2

## 以物换物：交齐材料直接换一件装备（不花信用）。
const BARTER := [
	{"give": "kit_blue", "items": {"bolt": 2, "spring": 2}},
	{"give": "kit_plate", "items": {"cloth": 4, "gear": 3, "old_battery": 2}},
	{"give": "kit_resonance", "items": {"fuse": 2, "copper_wire": 2}},
	{"give": "kit_pack_light", "items": {"cloth": 3, "tape": 1}},
]


static func sell_price(def_id: String) -> int:
	var base := int(GEAR_PRICES.get(def_id, 0))
	if base <= 0:
		base = int(LootCatalog.item_def(def_id).get("value", 0))
	if base <= 0:
		return 0
	return maxi(1, int(floor(float(base) * SELL_RATIO)))


static func stock_price(def_id: String) -> int:
	var value := int(LootCatalog.item_def(def_id).get("value", 0))
	return maxi(1, value * STOCK_MARKUP)


static func buy_price(def_id: String) -> int:
	if GEAR_PRICES.has(def_id):
		return int(GEAR_PRICES[def_id])
	return stock_price(def_id)
