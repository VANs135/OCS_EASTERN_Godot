extends RefCounted

const Result := preload("res://scripts/core/result.gd")


## 兼容旧库的 3.25 与作品层的 03.25，保留地图边缘的 .00。
static func normalize_hex(hex: String) -> String:
	var parts := hex.split(".")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return ""
	return _hex(int(parts[0]), int(parts[1]))


## 格集来自原始地图。实有格的邻接包括没有道路或河流记录的普通边。
## printedEdges 保存有要素的图内格边。offMapStubs 仅供读图与入场判定。
static func build_index(config: Dictionary, layers: Dictionary) -> Dictionary:
	if config.orientation != "flat" or config.offset != "even-q":
		return Result.failure("smolensk:grid", "斯摩棱斯克地图使用 flat / even-q 网格")
	var cells := {}
	for row: Dictionary in layers.hexes:
		cells[_hex(row.col, row.row)] = row
	var neighbors := {}
	for id: String in cells:
		var cell: Dictionary = cells[id]
		var col: int = cell.col
		var row: int = cell.row
		var north := row + (1 if col % 2 == 0 else 0)
		var adjacent: Array = []
		for target: String in [_hex(col, row + 1), _hex(col + 1, north), _hex(col + 1, north - 1),
				_hex(col, row - 1), _hex(col - 1, north - 1), _hex(col - 1, north)]:
			if cells.has(target):
				adjacent.append(target)
		neighbors[id] = adjacent

	var edges := {}
	var stubs: Array = []
	for row: Dictionary in layers.edges:
		var a := _hex(row.a.col, row.a.row)
		var b := _hex(row.b.col, row.b.row)
		if bool(row.get("offMapStub", false)):
			stubs.append(row)
		elif not neighbors.has(a) or not neighbors[a].has(b):
			return Result.failure("smolensk:map-edge", "格边 %s–%s 的端点不是图内邻格" % [a, b])
		else:
			edges[edge_key(a, b)] = row

	var hedgehogs := {}
	for row: Dictionary in layers.printedHedgehogs:
		var id := _hex(row.col, row.row)
		if not cells.has(id):
			return Result.failure("smolensk:printed-hedgehog", "永久环形工事 %s 不在地图内" % id)
		hedgehogs[id] = row
	return Result.success({"cells": cells, "neighbors": neighbors, "printedEdges": edges,
		"offMapStubs": stubs, "printedHedgehogs": hedgehogs})


## printedEdges 与这一键同序，调用方可按任意方向查格边。
static func edge_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


static func _hex(col: int, row: int) -> String:
	return "%02d.%02d" % [col, row]
