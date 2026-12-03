extends RefCounted

## 两套联动板与 TFB 单板的只读拓扑。每套地图的世界格号在本包内有效。
const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")
const MAPS := {
	"tfb": "res://works/tfb/data/map.json",
	"tfb-ttw": "res://works/linked-campaigns/data/tfb-ttw-map.json",
	"ttw-crimea": "res://works/linked-campaigns/data/ttw-crimea-map.json",
}


static func load_map(id: String) -> Dictionary:
	if not MAPS.has(id):
		return Result.failure("link:map-id", "未知地图包 %s" % id)
	var response := JsonFile.read(MAPS[id])
	if not response.ok:
		return response
	var data: Variant = response.value.document
	if not data is Dictionary or not data.get("snapshot") is Dictionary \
			or not data.get("hexes") is Array or not data.get("edges") is Array:
		return Result.failure("link:map-format", "地图封版缺少拓扑")
	var snapshot: Dictionary = data.snapshot
	if snapshot.get("id") != id or snapshot.get("hexCount") != data.hexes.size() \
			or snapshot.get("edgeCount") != data.edges.size():
		return Result.failure("link:map-snapshot", "地图记录与封版索引不符")

	var hexes := {}
	var aliases := {}
	var neighbors := {}
	var regions := {}
	var exterior := {}
	for row: Dictionary in data.hexes:
		var hex: String = row.hex_id
		if hexes.has(hex):
			return Result.failure("link:map-hex", "重复世界格 %s" % hex)
		hexes[hex] = row
		neighbors[hex] = []
		regions[hex] = []
		var addresses: Array = row.get("sources", [{"work": id, "hex": hex}])
		for address: Dictionary in addresses:
			var key := _alias_key(address.work, address.hex)
			if key.is_empty() or (aliases.has(key) and aliases[key] != hex):
				return Result.failure("link:map-alias", "不唯一的原版格号 %s" % key)
			aliases[key] = hex
			if address.work not in regions[hex]:
				regions[hex].append(address.work)

	var edges := {}
	for row: Dictionary in data.edges:
		var from: String = row.hex_a
		var to := str(row.get("hex_b", ""))
		if not hexes.has(from) or (not to.is_empty() and not hexes.has(to)):
			return Result.failure("link:map-edge", "缺少格边端点 %s" % row.edge_key)
		if to.is_empty():
			if not exterior.has(from):
				exterior[from] = []
			exterior[from].append(row)
			continue
		var key := edge_key(from, to)
		if edges.has(key):
			return Result.failure("link:map-edge", "重复实边 %s" % key)
		edges[key] = row
		if hexes[from].on_map and hexes[to].on_map:
			neighbors[from].append(to)
			neighbors[to].append(from)
	return Result.success({"snapshot": snapshot, "hexes": hexes, "aliases": aliases,
		"regions": regions, "edges": edges, "exterior": exterior, "neighbors": neighbors})


static func to_world(board: Dictionary, work: String, printed_hex: String) -> String:
	return str(board.aliases.get(_alias_key(work, printed_hex), ""))


static func source_addresses(board: Dictionary, hex: String) -> Array:
	var row: Dictionary = board.hexes.get(hex, {})
	return row.get("sources", []).duplicate(true)


static func edge(board: Dictionary, from: String, to: String) -> Dictionary:
	return board.edges.get(edge_key(from, to), {})


static func edge_key(from: String, to: String) -> String:
	return from + "|" + to if from < to else to + "|" + from


static func _alias_key(work: String, value: String) -> String:
	var address := value.strip_edges().to_upper()
	if address.is_empty():
		return ""
	var panel := ""
	if address[0] in ["A", "B", "C", "D", "F"]:
		panel = address[0]
		address = address.substr(1)
	var fields := address.split(".")
	if fields.size() != 2 or not fields[0].is_valid_int() or not fields[1].is_valid_int():
		return ""
	if work == "crimea":
		if not panel.is_empty() and panel != "F":
			return ""
		panel = "F"
	return "%s:%s%d.%d" % [work, panel, int(fields[0]), int(fields[1])]
