extends RefCounted

## 贴图路径解析：包内 imageDirectory 优先，其次 local_assets/third-winter/images 等回退目录。
## 01–07/09 的算子扫描图不随仓库分发，放在 gitignore 的 local_assets 里；缺图时调用方自行占位。

static func directories(model: Dictionary) -> Array:
	var result: Array = []
	var candidates: Array = []
	if model.get("imageDirectories") is Array:
		candidates.append_array(model.imageDirectories)
	if not str(model.get("imageDirectory", "")).is_empty():
		candidates.append(str(model.imageDirectory))
	for raw: Variant in candidates:
		var directory := str(raw).replace("\\", "/").trim_suffix("/")
		if directory.is_empty() or directory in result:
			continue
		if DirAccess.dir_exists_absolute(directory):
			result.append(directory)
	return result


static func find_asset(asset: String, directories: Array) -> String:
	if asset.is_empty():
		return ""
	for raw: Variant in directories:
		var path := str(raw).path_join(asset)
		if FileAccess.file_exists(path):
			return path
	return ""


static func load_texture(asset: String, directories: Array, cache: Dictionary) -> Texture2D:
	if asset.is_empty():
		return null
	if cache.has(asset):
		return cache[asset]
	var path := find_asset(asset, directories)
	if path.is_empty():
		cache[asset] = null
		return null
	var image := Image.load_from_file(path)
	if image == null:
		cache[asset] = null
		return null
	var texture := ImageTexture.create_from_image(image)
	cache[asset] = texture
	return texture