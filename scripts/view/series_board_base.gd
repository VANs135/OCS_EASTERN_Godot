extends RefCounted

## 共享盘面底图取数（三作单作共用）：把整幅扫描底图裁到某剧本真正用得到的地图范围。
## 底图元数据 `{path, x0, y0, scale, width, height}` 的坐标口径与 `series_match_board.gd::base_rect`
## 一致：`贴图像素 = (center_px - (x0, y0)) * scale`。返回的副本多一个 `crop:{x,y,w,h}`（贴图像素），
## 盘面只画那块子图，取景框（`_with_base_bounds`）也跟着缩到子图对应的世界矩形。

## `hexes`：`[{x, y}]` 世界像素格心；`pad`：外扩的世界像素（一般给 2 个格半径，留出格线/地名边角）。
## 整幅都用得上时不给 `crop`；格集为空原样返回；底图文件不在盘上标 `missing:true`（盘面跳过底图）。
static func cropped(base: Dictionary, hexes: Array, pad: float) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	var path := str(out.get("path", ""))
	if path.is_empty() or not FileAccess.file_exists(path):
		out["missing"] = true
		return out
	var scale := maxf(float(out.get("scale", 1.0)), 0.0001)
	var width := float(out.get("width", 0.0))
	var height := float(out.get("height", 0.0))
	if hexes.is_empty() or width <= 0.0 or height <= 0.0:
		return out
	var min_x := INF
	var min_y := INF
	var max_x := -INF
	var max_y := -INF
	for raw: Variant in hexes:
		if not raw is Dictionary:
			continue
		var x := float((raw as Dictionary).get("x", 0.0))
		var y := float((raw as Dictionary).get("y", 0.0))
		min_x = minf(min_x, x)
		max_x = maxf(max_x, x)
		min_y = minf(min_y, y)
		max_y = maxf(max_y, y)
	if min_x == INF:
		return out
	var x0 := float(out.get("x0", 0.0))
	var y0 := float(out.get("y0", 0.0))
	var left := clampf((min_x - pad - x0) * scale, 0.0, width)
	var right := clampf((max_x + pad - x0) * scale, 0.0, width)
	var top := clampf((min_y - pad - y0) * scale, 0.0, height)
	var bottom := clampf((max_y + pad - y0) * scale, 0.0, height)
	if right - left < 1.0 or bottom - top < 1.0:
		return out
	if left <= 0.0 and top <= 0.0 and right >= width and bottom >= height:
		return out
	out["crop"] = {"x": floorf(left), "y": floorf(top),
		"w": ceilf(right) - floorf(left), "h": ceilf(bottom) - floorf(top)}
	return out


## 算子贴图目录（`imageDirectories` 的候选）：只留盘上真有的目录，顺序即查找优先级。
static func existing_dirs(candidates: Array) -> Array:
	var out: Array = []
	for raw: Variant in candidates:
		var dir := str(raw).trim_suffix("/")
		if dir.is_empty() or out.has(dir):
			continue
		if DirAccess.dir_exists_absolute(dir):
			out.append(dir)
	return out
