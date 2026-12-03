extends RefCounted

## 专规 1.4 / 地图标定：第聂伯河的权威范围。
## 口径（用户 2026-12-03 定）：从 B8.35 的大河往南，到伏尔加级河段为止，全部属于第聂伯河。
## 数据侧：major 边是若干互不相连的大河分量（01 包有 8 个分量，最大 184 格是 A 图另一条大河），
## 所以不能拿"任意 major 边"当第聂伯河；下游伏尔加级段是 river=volga 且 riverName=dnieper。
## 本模块从 riverFrom 出发沿 major / riverName=dnieper 边做一次连通遍历，天然只纳入第聂伯河那一条。

const DEFAULT_FROM := "B8.35"
const DNEPR_RIVER_NAME := "dnieper"


## 第聂伯河格集合：hex -> true。riverFrom 缺省 B8.35；不在图上时退回只收伏尔加级段。
static func hexes(data: Dictionary) -> Dictionary:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var edges: Dictionary = graph.get("edges", {})
	var rules: Dictionary = data.get("campaign", {}).get("dnieperRules", {})
	var from := str(rules.get("riverFrom", DEFAULT_FROM))
	var adj := {}
	for key: Variant in edges:
		var edge: Dictionary = edges[key]
		var parts: PackedStringArray = str(key).split("|")
		if parts.size() != 2:
			continue
		var named := str(edge.get("riverName", "")).to_lower() == DNEPR_RIVER_NAME
		if str(edge.get("river", "")) != "major" and not named:
			continue
		_link(adj, parts[0], parts[1])
		_link(adj, parts[1], parts[0])
	var reach := {}
	if adj.has(from):
		_walk(adj, from, reach)
	# 伏尔加级段即使与上游不接，也按专规整段归属第聂伯河。
	for key: Variant in edges:
		var edge: Dictionary = edges[key]
		if str(edge.get("riverName", "")).to_lower() != DNEPR_RIVER_NAME:
			continue
		var parts: PackedStringArray = str(key).split("|")
		if parts.size() == 2:
			reach[parts[0]] = true
			reach[parts[1]] = true
	return reach


## 该格是否算"在第聂伯河上"（1.4 / 5.0a / 2.4c 共用）。
static func is_on(hex: String, data: Dictionary) -> bool:
	return bool(hexes(data).get(hex, false))


## 河段内 from→to 的连通区间（BFS 只走河段格），返回 hex->true。任一端不在河上则空。
## 5.0a 的"Kiev (B04.24) 与 Dnepropetrovsk (D44.24) 之间"用这个区间，不再靠列号或手工格表。
static func span(data: Dictionary, from_hex: String, to_hex: String) -> Dictionary:
	var reach := hexes(data)
	if not reach.has(from_hex) or not reach.has(to_hex):
		return {}
	var adj := _river_adjacency(data, reach)
	var prev := {from_hex: ""}
	var queue: Array = [from_hex]
	var head := 0
	while head < queue.size():
		var cur := str(queue[head])
		head += 1
		if cur == to_hex:
			break
		for near: Variant in adj.get(cur, []):
			var next := str(near)
			if prev.has(next):
				continue
			prev[next] = cur
			queue.append(next)
	var out := {}
	if not prev.has(to_hex):
		return out
	var node := to_hex
	while true:
		out[node] = true
		var back: Variant = prev.get(node, "")
		if back == null or str(back) == "":
			break
		node = str(back)
	return out


## 六角距离（邻格 BFS）。超出 max_steps 返回 -1。
static func distance(data: Dictionary, from_hex: String, to_hex: String, max_steps := 99) -> int:
	if from_hex == to_hex:
		return 0
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var seen := {from_hex: 0}
	var queue: Array = [from_hex]
	var head := 0
	while head < queue.size():
		var cur := str(queue[head])
		head += 1
		var step := int(seen[cur])
		if step >= max_steps:
			continue
		for near: Variant in neighbors.get(cur, []):
			var next := str(near)
			if seen.has(next):
				continue
			seen[next] = step + 1
			if next == to_hex:
				return step + 1
			queue.append(next)
	return -1


## 该格是否在第聂伯河以南：到最近河段格的距离向量上，本格行号更小（row 0 在南、行号增大向北）。
## 只看最近距离那一圈的河段格，取其中最大行号（同距多格时不让单格把判向带偏）。
static func south_of(hex: String, data: Dictionary) -> bool:
	var reach := hexes(data)
	if reach.has(hex):
		return false
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var own := _row(hex)
	if own < 0:
		return false
	var seen := {hex: 0}
	var queue: Array = [hex]
	var head := 0
	var best := 99
	var best_max := -1
	while head < queue.size():
		var cur := str(queue[head])
		head += 1
		var step := int(seen[cur])
		if step >= 6:
			continue
		for near: Variant in neighbors.get(cur, []):
			var next := str(near)
			if seen.has(next):
				continue
			seen[next] = step + 1
			if reach.has(next):
				var other := _row(next)
				if step + 1 < best:
					best = step + 1
					best_max = other
				elif step + 1 == best:
					best_max = maxi(best_max, other)
				continue
			queue.append(next)
	if best == 99:
		return false
	return own < best_max


static func _row(hex: String) -> int:
	var parts: PackedStringArray = hex.split(".")
	return int(parts[1]) if parts.size() == 2 else -1


static func _river_adjacency(data: Dictionary, reach: Dictionary) -> Dictionary:
	var edges: Dictionary = data.get("view", {}).get("mapGraph", {}).get("edges", {})
	var adj := {}
	for key: Variant in edges:
		var parts: PackedStringArray = str(key).split("|")
		if parts.size() != 2:
			continue
		if not reach.has(parts[0]) or not reach.has(parts[1]):
			continue
		_link(adj, parts[0], parts[1])
		_link(adj, parts[1], parts[0])
	return adj


static func _link(adj: Dictionary, from: String, to: String) -> void:
	var bucket: Array = adj.get(from, [])
	bucket.append(to)
	adj[from] = bucket


static func _walk(adj: Dictionary, start: String, reach: Dictionary) -> void:
	var queue: Array = [start]
	reach[start] = true
	var head := 0
	while head < queue.size():
		var cur := str(queue[head])
		head += 1
		for near: Variant in adj.get(cur, []):
			var next := str(near)
			if reach.has(next):
				continue
			reach[next] = true
			queue.append(next)
