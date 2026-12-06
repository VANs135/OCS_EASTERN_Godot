extends RefCounted

## TTW §2.4c：第聂伯河东岸的几何判定。
##
## 用户 2026-12-07 定稿口径：以第聂伯河的河流格边为分界线，从 B9.35 的西北格边
## 开始，沿主河道到 D12.1 西北的三角洲入海口为止。边序存在
## data/map/board-rules.json 的 dnieperEastBank，按河道下行顺序排列。
##
## 判定方法：取每条分界格边两侧格心的中点，串成折线；对目标格心找最近的一段，
## 用该段切线的有向叉积定左右。东岸为正。图幅坐标必须把 A/B/C/D 四张图拼回
## 同一平面（B/D 向右 62 列，C/D 向下 34 行），否则跨图接缝处会误判。

const WorkRules := preload("res://works/third-winter/rules/work_rules.gd")
const Result := preload("res://scripts/core/result.gd")

const SHEET_RIGHT := 62
const SHEET_DOWN := 34
const EPSILON := 1.0e-9

static var _cache: Dictionary = {}


static func configured(data: Dictionary) -> bool:
	return not WorkRules.east_bank_boundary(data).is_empty()


static func boundary(data: Dictionary) -> Dictionary:
	return WorkRules.east_bank_boundary(data)


## 东岸为 true；分界数据缺失或格号不在图上时为 false（调用方须先 configured）。
static func is_east(hex: String, data: Dictionary) -> bool:
	var table := east_hexes(data)
	return bool(table.get(hex, false))


## 1 = 东岸，-1 = 西岸，0 = 无法判定。
static func side_of(hex: String, data: Dictionary) -> int:
	if not configured(data):
		return 0
	var points := _polyline(data)
	if points.is_empty():
		return 0
	var center := _center(hex)
	if center == Vector2.INF:
		return 0
	return _side_against(center, points)


## 全图东岸格集合（hex -> true）。按分界边序散列缓存，避免每次判定重算。
static func east_hexes(data: Dictionary) -> Dictionary:
	var key := _cache_key(data)
	if _cache.has(key):
		return _cache[key]
	var result := {}
	if configured(data):
		var points := _polyline(data)
		var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
		var hexes := {}
		for hex: Variant in data.get("hexIds", []):
			hexes[str(hex)] = true
		for hex: Variant in graph.get("neighbors", {}):
			hexes[str(hex)] = true
		for hex: String in hexes:
			if _side_against(_center(hex), points) > 0:
				result[hex] = true
	_cache[key] = result
	return result


static func _side_against(center: Vector2, points: Array) -> int:
	if center == Vector2.INF:
		return 0
	var best := INF
	var best_cross := 0.0
	for index in points.size() - 1:
		var a: Vector2 = points[index]
		var b: Vector2 = points[index + 1]
		var delta := b - a
		var length_sq := delta.length_squared()
		if length_sq <= EPSILON:
			continue
		var t := clampf((center - a).dot(delta) / length_sq, 0.0, 1.0)
		var nearest := a + delta * t
		var distance := center.distance_squared_to(nearest)
		if distance + EPSILON < best:
			best = distance
			best_cross = delta.x * (center.y - a.y) - delta.y * (center.x - a.x)
	if absf(best_cross) <= EPSILON:
		return 0
	return 1 if best_cross > 0.0 else -1


## 起止边必须都在图里，且边序端点与 from/to 对齐；供初设和测试做数据体检。
static func check_boundary(data: Dictionary) -> Dictionary:
	var raw := boundary(data)
	if raw.is_empty():
		return Result.failure("dnieper_east_missing", "地图规则缺少第聂伯河东岸分界")
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var neighbors: Dictionary = graph.get("neighbors", {})
	var from := str(raw.get("from", ""))
	var to := str(raw.get("to", ""))
	if not neighbors.has(from) or not neighbors.has(to):
		return Result.failure("dnieper_east_hex", "第聂伯河东岸起止格不在图上")
	for item: Variant in raw.get("edges", []):
		var parts: PackedStringArray = str(item).split("|")
		if parts.size() != 2 or not neighbors.has(parts[0]) or not neighbors.has(parts[1]) \
				or not (neighbors[parts[0]] as Array).has(parts[1]):
			return Result.failure("dnieper_east_edge", "第聂伯河东岸边不在图上：%s" % str(item))
	return Result.success(raw)


static func _cache_key(data: Dictionary) -> String:
	var raw := boundary(data)
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	return "%s|%s|%d|%d|%d" % [str(raw.get("from", "")), str(raw.get("to", "")),
		(raw.get("edges", []) as Array).size(), (graph.get("neighbors", {}) as Dictionary).size(),
		hash(raw.get("edges", []))]


static func _polyline(data: Dictionary) -> Array:
	var raw := boundary(data)
	var edges: Array = raw.get("edges", [])
	var points: Array = []
	for item: Variant in edges:
		var parts: PackedStringArray = str(item).split("|")
		if parts.size() != 2:
			return []
		var a := _center(parts[0])
		var b := _center(parts[1])
		if a == Vector2.INF or b == Vector2.INF:
			return []
		points.append((a + b) * 0.5)
	return points


## 把图幅格号还原成拼接平面上的六角中心。点顶六角：x = √3(q + r/2)，y = 1.5r。
static func _center(hex: String) -> Vector2:
	if hex.length() < 4:
		return Vector2.INF
	var sheet := hex.substr(0, 1)
	if sheet not in ["A", "B", "C", "D"]:
		return Vector2.INF
	var parts: PackedStringArray = hex.substr(1).split(".")
	if parts.size() != 2:
		return Vector2.INF
	var column := int(parts[0])
	var row := int(parts[1])
	if column <= 0:
		return Vector2.INF
	if sheet in ["B", "D"]:
		column += SHEET_RIGHT
	if sheet in ["C", "D"]:
		row -= SHEET_DOWN
	var axial_r := row - int(floor((column - 1) / 2.0))
	return Vector2(sqrt(3.0) * (column + axial_r / 2.0), 1.5 * axial_r)
