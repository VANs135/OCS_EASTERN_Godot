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
