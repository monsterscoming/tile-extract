@tool
class_name ItemIcons
extends RefCounted
## 约定 32×32 切片见 assets/art/yunling/inventory/README.md。
## 兼容仅提供旧贴图的扩展物件。若仍缺图，由 ItemDraw 显示品质色底。


static func texture(def_id: String) -> Texture2D:
	if not def_id.is_valid_identifier():
		return null
	var path := LootCatalog.icon_path(def_id)
	if not ResourceLoader.exists(path):
		path = "res://assets/icons/items/%s.png" % def_id
	return load(path) as Texture2D if ResourceLoader.exists(path) else null
