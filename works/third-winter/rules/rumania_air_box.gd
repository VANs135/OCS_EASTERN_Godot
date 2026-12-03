extends RefCounted

## TTW 专规 1.3（Rumania Air Box，专规 p.1）：
## 轴心在罗马尼亚有一个盒外空军基地，常驻上限四架轴心飞机；盒内不许战斗与弹幕；
## 驻盒飞机免费整修；只能飞罗马尼亚境内任务（1.3 引 2.5a）；任务结束必须回盒（"去罗马尼亚即永久"）；
## 该盒对 C 图西缘任意格计 10 格。

const Borders := preload("res://works/third-winter/rules/borders.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")

const NAME := "rumania"
const LIMIT := 4
const WEST_EDGE_DISTANCE := 10

## 多源 BFS 结果按数据包指纹缓存：同一剧本的航程校验/UI 预览会反复取盒距离。
static var _table_key := ""
static var _table: Dictionary = {}


static func is_box(base: Variant) -> bool:
	return base is Dictionary and str((base as Dictionary).get("kind", "")) == "off-map-air"


## 1.3：盒内最多四架轴心飞机（按 Active 计数，与 14.2a 的机场容量同口径）。
static func overflow(state: Dictionary, side: String) -> int:
	var base := {"kind": "off-map-air"}
	var active := 0
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("side", "")) != side or str(piece.get("kind", "")) != "aircraft":
			continue
		if piece.get("active") != true:
			continue
		var location: Variant = piece.get("location")
		if is_box(location):
			active += 1
	return max(0, active - LIMIT)


## 1.3：从盒起飞只能打罗马尼亚境内格。`data` 里 `borders.rumania` 的境内集合由 Borders 洪泛得出。
static func configured(data: Dictionary) -> bool:
	return not Borders.spec(NAME, data).is_empty()


static func target_in_rumania(hex: String, data: Dictionary) -> bool:
	if hex == "":
		return false
	return Borders.is_inside(NAME, hex, data)


## 1.3：驻盒飞机免费整修，不消耗补给点。
static func refit_free() -> bool:
	return true


## 1.3：只有轴心能使用该盒。
static func usable_by(side: String) -> bool:
	return side == "axis"


## 1.3：盒对 C 图西缘任意格恰 10 格；到其他格按「10 + 到最近 C 图西缘格的最短格距」。
## 西缘取每行最西的 C 图格（C 图行自 0 起，缺格时按该行实际最西格）。跨图邻接计入，
## 因此 A/B/D 图上的罗马尼亚目标也有确定距离，不再一律「涉及图外按正常航程放行」。
static func distance_to(hex: String, data: Dictionary) -> int:
	var normalized := HexGrid.hex_id(hex)
	if normalized == "":
		return 999
	var steps: Variant = _west_table(data).get(normalized, null)
	if steps == null:
		return 999
	return WEST_EDGE_DISTANCE + int(steps)


## 从 C 图西缘多源 BFS 得到全图的「距西缘格数」表。
static func _west_table(data: Dictionary) -> Dictionary:
	var key := str(data.get("fingerprint", ""))
	if key != "" and key == _table_key:
		return _table
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	_table = west_edge_distances(graph)
	_table_key = key
	return _table


static func west_edge_distances(graph: Dictionary) -> Dictionary:
	var neighbors: Dictionary = graph.get("neighbors", {})
	var min_col := {}
	for hex: String in neighbors:
		if not hex.begins_with("C") or HexGrid.hex_id(hex) == "":
			continue
		var row := HexGrid.row(hex)
		var col := HexGrid.column(hex)
		if row < 0 or col < 0:
			continue
		if not min_col.has(row) or col < int(min_col[row]):
			min_col[row] = col
	var distances := {}
	var queue := []
	var enqueue := func(hex: String, steps: int) -> void:
		if hex == "" or distances.has(hex):
			return
		distances[hex] = steps
		queue.append(hex)
	for row_key: Variant in min_col:
		enqueue.call("C%d.%d" % [int(min_col[row_key]), int(row_key)], 0)
	var index := 0
	while index < queue.size():
		var hex: String = queue[index]
		index += 1
		var steps := int(distances[hex])
		for raw: Variant in neighbors.get(hex, []):
			enqueue.call(str(raw), steps + 1)
	return distances
