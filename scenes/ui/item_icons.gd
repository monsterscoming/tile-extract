@tool
class_name ItemIcons
extends RefCounted
## 物品图标入口：约定路径 LootCatalog.icon_path(def_id)（32×32 PNG）。
## 缺图返回 null，由 ItemDraw 回落为品质色方块；换图标只要替换 assets/icons/items/ 下的 PNG。


static func texture(def_id: String) -> Texture2D:
	var path: String = LootCatalog.icon_path(def_id)
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null
