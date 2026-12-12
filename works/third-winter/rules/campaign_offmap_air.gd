extends RefCounted

## TTW 06「罗马尼亚终局」p.43（Soviet Set-Up Information）：
## 苏军可把飞机驻在两个离图空军基地。每个基地按 3 级算，距 C 图东缘 10 格；
## 驻这两处免费整补（不扣 SP），到达的补给点可以放在离图盒里再空运上地图；
## 两处不设巡逻区，也不受轴心空军攻击。
##
## 本模块只做三件事：认盒、算航程、判免费整补。巡逻区与空袭免疫在本作战役里没有
## 拦截/空袭模型（见 campaign_combat 的轰炸声明），因此按「不参与」自然成立。

const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")

const EAST_EDGE_DISTANCE := 10
const SIDE := "soviet"

static var _table_key := ""
static var _table: Dictionary = {}


static func spec(data: Dictionary) -> Dictionary:
	var scenario: Variant = data.get("view", {}).get("scenario", {})
	if not scenario is Dictionary:
		return {}
	var cfg: Variant = (scenario as Dictionary).get("offMapAir")
	return cfg if cfg is Dictionary else {}


static func configured(data: Dictionary) -> bool:
	return int(spec(data).get("bases", 0)) > 0


static func base_count(data: Dictionary) -> int:
	return int(spec(data).get("bases", 0))


## p.43：两处基地只给苏军使用。
static func usable(location: Variant, side: String, data: Dictionary) -> bool:
	if side != SIDE or not configured(data):
		return false
	return is_box(location)


static func is_box(location: Variant) -> bool:
	return location is Dictionary \
		and str((location as Dictionary).get("kind", "")) == "off-map-air" \
		and str((location as Dictionary).get("box", "")) == "east"


## p.43：两处基地都按 3 级算。
static func level(data: Dictionary) -> int:
	return maxi(1, int(spec(data).get("level", 3)))


## 15.0bA：整备名额按等级×2，与图上基地同算法。
static func refit_capacity(data: Dictionary) -> int:
	return 2 * level(data)


static func free_refit(data: Dictionary) -> bool:
	return bool(spec(data).get("freeRefit", false))


## p.43：到达的补给点可以放进离图盒，之后再空运上地图。
static func accepts_supply(data: Dictionary) -> bool:
	return bool(spec(data).get("canReceiveSP", false))


static func has_patrol_zone(data: Dictionary) -> bool:
	return bool(spec(data).get("patrolZone", true))


## 航程：盒对 C 图东缘恰 10 格，其他格按「10 + 到最近 C 图东缘格的最短格距」。
## 与罗马尼亚盒（1.3）的算法对称，只是起点换成东缘。
static func distance_to(hex: String, data: Dictionary) -> int:
	var normalized := HexGrid.hex_id(hex)
	if normalized == "":
		return 999
	var steps: Variant = _edge_table(data).get(normalized, null)
	if steps == null:
		return 999
	return EAST_EDGE_DISTANCE + int(steps)


static func short_range(target: String, data: Dictionary) -> bool:
	return distance_to(target, data) <= EAST_EDGE_DISTANCE


## 返回空字符串表示放行。
static func range_error(target: String, range_value: int, data: Dictionary) -> String:
	if distance_to(target, data) > range_value:
		return "barrage_range"
	return ""


static func _edge_table(data: Dictionary) -> Dictionary:
	var key := str(data.get("fingerprint", ""))
	if key != "" and key == _table_key:
		return _table
	_table = east_edge_distances(data.get("view", {}).get("mapGraph", {}))
	_table_key = key
	return _table


## 每行最东的 C 图格作为起点，多源 BFS 覆盖全图（跨图邻接一并计入）。
static func east_edge_distances(graph: Dictionary) -> Dictionary:
	var neighbors: Dictionary = graph.get("neighbors", {})
	var max_col := {}
	for hex: String in neighbors:
		if not hex.begins_with("C") or HexGrid.hex_id(hex) == "":
			continue
		var row := HexGrid.row(hex)
		var col := HexGrid.column(hex)
		if row < 0 or col < 0:
			continue
		if not max_col.has(row) or col > int(max_col[row]):
			max_col[row] = col
	var distances := {}
	var queue := []
	for row_key: Variant in max_col:
		var start := "C%d.%d" % [int(max_col[row_key]), int(row_key)]
		if neighbors.has(start) and not distances.has(start):
			distances[start] = 0
			queue.append(start)
	var index := 0
	while index < queue.size():
		var hex: String = queue[index]
		index += 1
		var steps := int(distances[hex])
		for raw: Variant in neighbors.get(hex, []):
			var next := str(raw)
			if next == "" or distances.has(next):
				continue
			distances[next] = steps + 1
			queue.append(next)
	return distances