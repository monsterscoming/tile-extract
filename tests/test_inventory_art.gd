extends SceneTree
## --raw 只读 PNG 和绑定文本；默认还通过 Godot 导入器的现有缓存检查实际 Texture2D。
const ROOT := "res://assets/art/yunling/inventory/"
const FIELD := "res://assets/art/field.tres"
const NIGHT := "res://assets/art/yunling/field/night.png"
var failures := 0
var seen := {}


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("INVENTORY_ART FAIL: ", label)


func _image(key: String, path: String) -> void:
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK or image.get_size() != Vector2i(32, 32):
		_check(false, key + ": expected 32x32 PNG")
		return
	var colors := {}
	var pixels := 0
	var solid := true
	var margin := true
	var data := image.get_data()
	for other: String in seen:
		_check(data != seen[other], key + " duplicates " + other)
	seen[key] = data
	for y in range(32):
		for x in range(32):
			var px := image.get_pixel(x, y)
			if px.a == 0.0:
				continue
			pixels += 1
			solid = solid and px.a == 1.0
			margin = margin and x > 0 and y > 0 and x < 31 and y < 31
			colors[px.to_rgba32()] = true
	_check(solid and colors.size() >= 4, key + ": hard pixels and material shades")
	if key == "cell":
		_check(pixels == 1024 and image.get_pixel(16, 16).get_luminance() < 0.2, "dark opaque tray")
	else:
		_check(margin and pixels >= 90, key + ": full silhouette with transparent margin")


func _initialize() -> void:
	var raw := "--raw" in OS.get_cmdline_user_args()
	var text := FileAccess.get_file_as_string(FIELD)
	var lines := text.replace("\r", "").split("\n")
	_check(FileAccess.file_exists(ROOT + "inventory.aseprite"), "layered master")
	_check(not text.contains("assets/icons/items/") and not text.contains("sector32/cell.png"), "no legacy bindings")
	_check(text.contains('path="%s" id="night"' % NIGHT) and lines.has('night_sheet = ExtResource("night")'), "night atlas")
	var art: Resource = null
	if not raw:
		art = load(FIELD) as Resource
		_check(art != null, "imported FieldArt")
		if art != null:
			var night := art.get("night_sheet") as Texture2D
			_check(night != null and night.resource_path == NIGHT, "night sheet retained")
	var keys := LootCatalog.ITEMS.keys()
	keys.append_array(LootCatalog.gear_pool())
	keys.append("cell")
	var bound := 0
	for key: String in keys:
		var path := ROOT + key + ".png"
		_image(key, path)
		bound += 1
		var id := "tex_" + key
		_check(text.count('path="%s" id="%s"' % [path, id]) == 1, key + ": resource ID")
		_check(lines.has('%s = ExtResource("%s")' % [key, id]), key + ": exact slot")
		if art != null:
			var texture := art.get(key) as Texture2D
			_check(texture != null and texture.resource_path == path and texture.get_size() == Vector2(32, 32), key + ": texture")
	_check(seen.size() == 38 and bound == 38 and text.count(ROOT) == bound, "37 items + tray; 38 bindings")
	print("INVENTORY_ART_TEST: %d PNG, %d bindings, %s, %d failures" % [seen.size(), bound, "raw" if raw else "imported", failures])
	if failures == 0:
		print("INVENTORY_ART_TEST: all passed")
	quit(0 if failures == 0 else 1)
