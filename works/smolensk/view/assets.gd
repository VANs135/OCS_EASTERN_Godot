extends RefCounted

## 读取原 Web 项目的扫描图和算子图片，沿用同一数据库的正反面文件名。
const MAP_PATH := "map/Smolensk-map-011717.png"
static var _textures := {}


static func map_texture() -> Texture2D:
	return _read(MAP_PATH)


static func counter_texture(unit: Dictionary, definition: Dictionary) -> Texture2D:
	var images: Dictionary = definition.get("images", {})
	var flipped: bool = unit.get("moveMode", false) == true
	if unit.get("kind") == "aircraft":
		flipped = int(unit.get("steps", 0)) < int(definition.get("steps", 0))
	var file: Variant = images.get("back") if flipped else images.get("front")
	if file == null:
		file = images.get("front")
	if not file is String or file.is_empty() or file.get_file() != file:
		return null
	return _read("counters/%s/%s" % [unit.side, file])


static func _read(relative: String) -> Texture2D:
	var root := OS.get_environment("OCS_SMOLENSK_ASSETS")
	if root.is_empty():
		root = ProjectSettings.globalize_path("res://../smolensk/public").simplify_path()
	var path := root.path_join(relative)
	if not _textures.has(path):
		var texture: Texture2D
		if FileAccess.file_exists(path):
			var raster := Image.load_from_file(path)
			if not raster.is_empty():
				texture = ImageTexture.create_from_image(raster)
		_textures[path] = texture
	return _textures[path]
