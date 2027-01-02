extends RefCounted

const Result := preload("res://scripts/core/result.gd")


static func hex_key(cell: Dictionary) -> String:
	return "%02d.%02d" % [cell.col, cell.row]


static func edge_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


## 只使用图集实际收录的格边。单板和双板裁切后仍沿用合图的全局格号。
static func build_index(config: Dictionary, layers: Dictionary, layout_id: String = "layout-2") -> Dictionary:
	var boards: Array = []
	for layout: Dictionary in config.layouts:
		if layout.id == layout_id:
			boards = layout.boards
	if boards.is_empty() or config.orientation != "flat" or config.offset != "even-q":
		return Result.failure("gb2cb:grid", "未知布局或网格格式错误 " + layout_id)
	var overrides: Dictionary = layers.layoutOverrides.get(layout_id, {})
	var seam_cells: Dictionary = overrides.get("cells", {})
	var cells := {}
	var by_print := {}
	var neighbors := {}
	for source: Dictionary in layers.hexes:
		var row := source
		if not boards.has(row.board):
			if row.board != "@seam":
				continue
			if layout_id != config.defaultLayout:
				var seam_id: String = "@seam/" + row.printedHex
				if not seam_cells.has(seam_id):
					continue
				row = source.duplicate()
				row.at = seam_cells[seam_id].at
		var key := hex_key(row)
		if cells.has(key) or by_print.has(row.printedHex):
			return Result.failure("gb2cb:duplicate", "重复格号 " + key)
		cells[key] = row
		by_print[row.printedHex] = key
		neighbors[key] = []

	for alias: String in config.get("printedHexAliases", {}):
		var canonical: String = config.printedHexAliases[alias]
		if by_print.has(canonical):
			if by_print.has(alias):
				return Result.failure("gb2cb:duplicate", "重叠区格号冲突 " + alias)
			by_print[alias] = by_print[canonical]

	var edges := {}
	var printed := {}
	var changed := {}
	for row: Dictionary in overrides.get("edges", []):
		changed[edge_key(hex_key(row.a), hex_key(row.b))] = row
	for source: Dictionary in layers.edges:
		var a := hex_key(source.a)
		var b := hex_key(source.b)
		if not cells.has(a) or not cells.has(b):
			if layout_id == config.defaultLayout:
				return Result.failure("gb2cb:edge", "格边端点缺失 " + a + " " + b)
			continue
		var id := edge_key(a, b)
		if edges.has(id) or a == b:
			return Result.failure("gb2cb:edge", "重复或自环格边 " + id)
		var edge: Dictionary = changed.get(id, source)
		neighbors[a].append(b)
		neighbors[b].append(a)
		edges[id] = edge
		for half in edge.lines:
			if half is Array and not half.is_empty():
				printed[id] = edge
				break
	var hogs := {}
	for row: Dictionary in layers.printedHedgehogs:
		var id := hex_key(row)
		if cells.has(id):
			hogs[id] = row
	return Result.success({"cells": cells, "neighbors": neighbors, "printedEdges": printed,
		"edges": edges, "printedHedgehogs": hogs, "offMapStubs": [], "byPrintedHex": by_print,
		"layoutId": layout_id})


## 返回数字、"all"、"blocked" 或 null。未知费用不能按零处理。
static func movement_cost(board: Dictionary, a: String, b: String, mode: String) -> Variant:
	var edge: Dictionary = board.edges.get(edge_key(a, b), {})
	if edge.is_empty():
		return null
	return (edge.ab if hex_key(edge.a) == a else edge.ba).get(mode)
