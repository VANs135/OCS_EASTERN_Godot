extends RefCounted
## 条款：§1.2、§2.1a、§3.1a — 克里米亚苏军宽轨（broad）与轴心标准轨（standard）的分界。
## §1.2：铁路线依转换方为苏联轨距或德国轨距；轴心仅用德轨、苏军仅用苏轨。
## §3.1a：第 4 乌克兰方面军抵达激活 F36.35/F10.31 后「F36.35 至 F10.31(含)的铁路线转为苏联轨距
## （即使其绕经地图外 F31.35）」；06 手册「乌克兰铁路苏轨至 F13.29、F27.25」、07 手册
## 「F13.29、F27.25 以北的铁路为苏轨」；05 初设「F58.01 至南图边、F62.02 至东图边为苏轨」。
## 口径：苏军宽轨 = 自当前全部苏军铁路端头（Railhead）出发、不跨越「端头朝轴心铁路锚点
## F23.18（Dzhankoy）的第一条铁路边」沿铁路可达的格；其余有铁轨的格为德式标准轨。
## 端头随 05 第 4 乌克兰方面军到场（F10.31/F36.35）与第 30 回合前推（F13.29/F27.25）更新。

const MapData := preload("res://works/crimea/data/map_data.gd")
const AXIS_ANCHOR := "23.18"


## 剧本是否声明了苏军铁路端头（05/06/07）；其余剧本（01–04）仍按各自印刷口径。
static func meta_declares_railheads(meta: Dictionary) -> bool:
	return meta.get("soviet_railheads") is Array or meta.get("railheads") is Array


## 当前苏军端头：运行层 state.railheads 优先，缺省回落到剧本 meta 的 railheads / soviet_railheads。
static func heads_of(meta: Dictionary, state: Dictionary) -> Array:
	var raw: Variant = state.get("railheads", null)
	if not raw is Array:
		raw = meta.get("railheads", meta.get("soviet_railheads", []))
	return normalize_heads(raw)


static func normalize_heads(raw: Variant) -> Array:
	var out: Array = []
	if not raw is Array:
		return out
	for item: Variant in (raw as Array):
		var hex := MapData.normalize_hex(str(item))
		if not hex.is_empty() and not out.has(hex):
			out.append(hex)
	return out


## 铁路无向邻接（仅 rail_present 且两端均在图上）；挂在本次地图字典上缓存。
static func rail_adjacency(map: Dictionary) -> Dictionary:
	var cached: Variant = map.get("_railAdjacency", null)
	if cached is Dictionary:
		return cached
	var adj := {}
	var edges: Variant = map.get("edges", null)
	if edges is Dictionary:
		for raw_edge: Variant in (edges as Dictionary).values():
			if not raw_edge is Dictionary:
				continue
			var edge: Dictionary = raw_edge
			if not bool(edge.get("rail_present", false)):
				continue
			var a := MapData.normalize_hex(str(edge.get("hex_a", "")))
			var b := MapData.normalize_hex(str(edge.get("hex_b", "")))
			if a.is_empty() or b.is_empty():
				continue
			if not MapData.hex_at(map, a).get("on_map", false) \
					or not MapData.hex_at(map, b).get("on_map", false):
				continue
			if not adj.has(a):
				adj[a] = []
			if not adj.has(b):
				adj[b] = []
			if not (adj[a] as Array).has(b):
				(adj[a] as Array).append(b)
			if not (adj[b] as Array).has(a):
				(adj[b] as Array).append(a)
	map["_railAdjacency"] = adj
	return adj


## 自轴心铁路锚点出发的铁路最短路树（端头据此取朝锚点的第一条边）。
static func _anchor_parents(adj: Dictionary) -> Dictionary:
	var parent := {AXIS_ANCHOR: ""}
	var queue: Array = [AXIS_ANCHOR]
	while not queue.is_empty():
		var here := str(queue.pop_front())
		for raw_next: Variant in (adj.get(here, []) as Array):
			var next := str(raw_next)
			if parent.has(next):
				continue
			parent[next] = here
			queue.append(next)
	return parent


## 宽轨格集合：端头向锚点的第一条边为分界，自全部端头沿铁路不越界洪泛；Taman 端头不与锚点连通即无分界。
static func broad_hexes(map: Dictionary, heads: Array) -> Dictionary:
	var adj := rail_adjacency(map)
	var parent := _anchor_parents(adj)
	var cuts := {}
	for raw_head: Variant in normalize_heads(heads):
		var head := str(raw_head)
		if head == AXIS_ANCHOR or not parent.has(head):
			continue
		var toward := str(parent.get(head, ""))
		if not toward.is_empty():
			cuts[_edge_key(head, toward)] = true
	var broad := {}
	var queue: Array = []
	for raw_head: Variant in normalize_heads(heads):
		var head := str(raw_head)
		if broad.has(head) or not MapData.hex_at(map, head).get("on_map", false):
			continue
		broad[head] = true
		queue.append(head)
	## 防御性回退：地图锚点 F23.18 无铁路邻接（地图版本变更）时不做洪泛，宽轨仅限已落图的端头格。
	if (adj.get(AXIS_ANCHOR, []) as Array).is_empty():
		return broad
	while not queue.is_empty():
		var here := str(queue.pop_front())
		for raw_next: Variant in (adj.get(here, []) as Array):
			var next := str(raw_next)
			if broad.has(next) or cuts.has(_edge_key(here, next)):
				continue
			broad[next] = true
			queue.append(next)
	return broad


## 有铁轨格边的轨距：两端都在宽轨格集内为 broad（苏军可用），其余为 standard（轴心可用）。
static func edge_gauge(broad: Dictionary, from_hex: String, to_hex: String) -> String:
	if broad.has(MapData.normalize_hex(from_hex)) and broad.has(MapData.normalize_hex(to_hex)):
		return "broad"
	return "standard"


static func _edge_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a