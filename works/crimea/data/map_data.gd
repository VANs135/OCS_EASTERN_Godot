extends RefCounted

## Crimea v1.1 §1.1：Map F 的印刷格号、实有格和无向格边。
const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")
const PATH := "res://works/crimea/data/map/"
const HEADS := ["map_hexes.json", "map_edges.json", "tec_crimea.json"]
const HEX_COUNT := 2304
const EDGE_COUNT := 6547


static func load_map() -> Dictionary:
	var docs := []
	for file: String in HEADS:
		var loaded := JsonFile.read(PATH + file)
		if not loaded.ok:
			return loaded
		if not loaded.value.document is Dictionary:
			return Result.failure("crimea:map-format", "地图文件 %s 的根不是对象" % file)
		docs.append(loaded.value.document)
	var raw_hexes: Variant = docs[0].get("items")
	var raw_edges: Variant = docs[1].get("items")
	var raw_terrain: Variant = docs[2].get("rows")
	if not raw_hexes is Array or raw_hexes.size() != HEX_COUNT \
			or not raw_edges is Array or raw_edges.size() != EDGE_COUNT or not raw_terrain is Array:
		return Result.failure("crimea:map-format", "地图记录数量与已核对的 Map F 快照不符")
	var hexes := {}
	var edges := {}
	var neighbors := {}
	var terrain := {}
	for row: Variant in raw_hexes:
		if not row is Dictionary:
			return Result.failure("crimea:map-format", "格记录必须是对象")
		var id := str(row.get("hex_id", ""))
		if id.is_empty() or normalize_hex(id) != id or hexes.has(id) or not row.get("on_map") is bool:
			return Result.failure("crimea:map-hex", "地图格无效或重复 %s" % id)
		hexes[id] = row
		neighbors[id] = []
	for row: Variant in raw_edges:
		if not row is Dictionary:
			return Result.failure("crimea:map-format", "边记录必须是对象")
		var a := str(row.get("hex_a", ""))
		var b := str(row.get("hex_b", ""))
		var key := _edge_key(a, b)
		var source_key: Variant = row.get("edge_key")
		if a == b or not hexes.has(a) or not hexes.has(b) or edges.has(key) \
				or source_key not in [a + "|" + b, b + "|" + a]:
			return Result.failure("crimea:map-edge", "地图边无效或重复 %s" % key)
		edges[key] = row
		if hexes[a].on_map and hexes[b].on_map:
			neighbors[a].append(b)
			neighbors[b].append(a)
	for row: Variant in raw_terrain:
		if not row is Dictionary or not row.get("key") is String or terrain.has(row.key):
			return Result.failure("crimea:map-terrain", "地形表有无效或重复的项目")
		terrain[row.key] = row
	return Result.success({"hexes": hexes, "edges": edges, "neighbors": neighbors, "terrain": terrain})


## 数据库列号不补零，行号补至两位。拒绝联动图或别作的地图前缀。
static func normalize_hex(value: String) -> String:
	var id := value.strip_edges().to_upper()
	if id.begins_with("F"):
		id = id.substr(1)
	var parts := id.split(".")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return ""
	if parts[0].length() > 2 or parts[1].length() > 2 \
			or not "0123456789".contains(parts[0].left(1)) \
			or not "0123456789".contains(parts[1].left(1)):
		return ""
	return "%d.%02d" % [int(parts[0]), int(parts[1])]


static func hex_at(map: Dictionary, hex: String) -> Dictionary:
	return map.hexes.get(normalize_hex(hex), {})


static func edge_at(map: Dictionary, from_hex: String, to_hex: String) -> Dictionary:
	return map.edges.get(_edge_key(normalize_hex(from_hex), normalize_hex(to_hex)), {})


## 几何邻接包含封锁边与水格，供各行动分别判定。
static func neighbors_at(map: Dictionary, hex: String) -> Array:
	var rows: Array = map.neighbors.get(normalize_hex(hex), [])
	return rows.duplicate()


static func _edge_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a
