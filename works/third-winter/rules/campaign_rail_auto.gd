extends RefCounted

## TTW 1.2 苏军清理阶段自动换轨（Scenario Book 1.2，Design Note: 苏军后方后勤不成建制）：
## 苏军清理阶段，距任一轴心战斗单位超过 20 格的铁路格，只要与苏军铁路网连通，整格自动
## 转宽轨。被 Kessel HQ 自给的单位不作为距离基准（原文 ignore units being supplied by
## a Kessel HQ），否则被围口袋会让身后整片铁路永远换不了轨。
##
## 换法沿用 13.3f-B 的“整格”口径：该格所有铁路边一起改，不留假端头。结果写进
## `state.railGauge`（`CampaignRail.ledger` 的覆盖层，随存档走）。

const CampaignRail := preload("res://works/third-winter/rules/campaign_rail.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")

const AUTO_DISTANCE := 20
const SIDE := "soviet"
const FAR := 99999


## 执行一次自动换轨，写回 state.railGauge 并返回被改写的格（按格号排序）。
static func settle(state: Dictionary, data: Dictionary) -> Array:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	# ledger 为空时 CampaignRail.ledger 直接返回印刷表本体，改它等于改数据包，故先复制。
	var ledger: Dictionary = CampaignRail.ledger(graph, state.get("railGauge", {})).duplicate()
	var distance := _distances(graph, _anchors(state, data))
	var rail_hexes := _rail_hexes(graph)
	var overlay: Dictionary = (state.get("railGauge", {}) as Dictionary).duplicate()
	var changed := []
	# 转到不动点：一轮换轨会把网推到新边界，边界外的格下一轮才满足“连通苏军网”。
	while true:
		var network := _soviet_network(graph, ledger, state)
		var grew := []
		for hex: String in rail_hexes:
			if not bool(network.get(hex, false)):
				continue
			if int(distance.get(hex, FAR)) <= AUTO_DISTANCE:
				continue
			var wrote := false
			for to: String in graph.get("neighbors", {}).get(hex, []):
				var found := CampaignRail.edge(graph, ledger, hex, to)
				if found.is_empty() or str(found.gauge) == "broad":
					continue
				var key := TerrainCost.edge_key(hex, to)
				overlay[key] = "broad"
				ledger[key] = "broad"
				wrote = true
			if wrote:
				grew.append(hex)
		if grew.is_empty():
			break
		changed.append_array(grew)
	if not changed.is_empty():
		state["railGauge"] = overlay
	changed.sort()
	return changed


## 距离基准：轴心战斗单位所在格，剔除只靠 Kessel HQ 自给的（堡垒团按战斗单位算）。
static func _anchors(state: Dictionary, data: Dictionary) -> Array:
	var excluded := {}
	# Kessel 自给认定要建补给网；包不完整（无 supplySources）时不作判定，只按盘面单位算。
	if data.get("view", {}).has("supplySources"):
		for id: String in CampaignSupply.kessel_only_units(state, "axis", data):
			excluded[id] = true
	var result := []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side")) != "axis":
			continue
		if excluded.has(id):
			continue
		if not _combat_unit(unit):
			continue
		var hex := str(unit.get("hex", ""))
		if hex != "":
			result.append(hex)
	return result


static func _combat_unit(unit: Dictionary) -> bool:
	if unit.get("combat") == true:
		return true
	for ability: Variant in unit.get("abilities", []):
		if str(ability) == "fortification":
			return true
	return false


## 逐格最短格距（无向邻接，含跨图边；Kherson 轮渡不计——1.4d 不产生铁路运输线）。
static func _distances(graph: Dictionary, starts: Array) -> Dictionary:
	var distance := {}
	var queue := []
	for hex: Variant in starts:
		var id := str(hex)
		if distance.has(id):
			continue
		distance[id] = 0
		queue.append(id)
	var index := 0
	while index < queue.size():
		var hex: String = queue[index]
		index += 1
		var next_distance := int(distance[hex]) + 1
		for to: String in graph.get("neighbors", {}).get(hex, []):
			if distance.has(to):
				continue
			distance[to] = next_distance
			queue.append(to)
	return distance


## 苏军铁路网：从印刷 railhead 起点沿苏军可用轨距的铁路边遍历。
static func _soviet_network(graph: Dictionary, ledger: Dictionary, state: Dictionary) -> Dictionary:
	var reached := {}
	var queue := []
	var enqueue := func(hex: String) -> void:
		if hex == "" or reached.has(hex):
			return
		reached[hex] = true
		queue.append(hex)
	for hex: Variant in CampaignSupply._railhead_hexes(state.get("opening", {}), SIDE):
		enqueue.call(str(hex))
	var index := 0
	while index < queue.size():
		var hex: String = queue[index]
		index += 1
		for to: String in graph.get("neighbors", {}).get(hex, []):
			if CampaignRail.can_trace(graph, ledger, hex, to, SIDE):
				enqueue.call(to)
	return reached


## 印刷铁路涉及的全部格（edges 里 rail 非空的两端）。
static func _rail_hexes(graph: Dictionary) -> Array:
	var result := {}
	for key: Variant in graph.get("edges", {}):
		var edge: Dictionary = graph.edges[key]
		if edge.get("rail") == null:
			continue
		var parts: PackedStringArray = str(key).split("|")
		if parts.size() != 2:
			continue
		result[parts[0]] = true
		result[parts[1]] = true
	var out := []
	for hex: String in result:
		out.append(hex)
	out.sort()
	return out
