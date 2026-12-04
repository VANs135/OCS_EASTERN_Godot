extends RefCounted

## 两套联动板与 TFB 单板的只读拓扑。每套地图的世界格号在本包内有效。
const Topology := preload("res://scripts/data/board_topology.gd")
const Result := preload("res://scripts/core/result.gd")
const MAPS := {
	"tfb": "res://works/tfb/data/map.json",
	"tfb-ttw": "res://works/linked-campaigns/data/tfb-ttw-map.json",
	"ttw-crimea": "res://works/linked-campaigns/data/ttw-crimea-map.json",
}


static func load_map(id: String) -> Dictionary:
	if not MAPS.has(id):
		return Result.failure("link:map-id", "未知地图包 %s" % id)
	return Topology.load_snapshot(MAPS[id], id)


static func to_world(board: Dictionary, work: String, printed_hex: String) -> String:
	return Topology.to_world(board, work, printed_hex)


static func source_addresses(board: Dictionary, hex: String) -> Array:
	return Topology.source_addresses(board, hex)


static func edge(board: Dictionary, from: String, to: String) -> Dictionary:
	return Topology.edge(board, from, to)


static func edge_key(from: String, to: String) -> String:
	return Topology.edge_key(from, to)
