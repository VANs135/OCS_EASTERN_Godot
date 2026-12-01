extends RefCounted

## 作品层包装：TTW 的地形效果表（Axis Player Booklet p.8）与 01 战役层的取费变体。
## 算法本体在 `scripts/rules/series/terrain_cost.gd`（通规 §6.1d/§6.2），这里只负责
## 把表值装成 `TEC` 传进去，并保留 01 剧本的两条特殊口径。

const Series := preload("res://scripts/rules/series/terrain_cost.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const SeriesEngineering := preload("res://scripts/rules/series/engineering.gd")

const MOBILITY_INDEX := {"track": 0, "truck": 1, "leg": 2}

const DRY := {
	"Open": [1, 1, 1], "Hills": [1, 2, 1], "Woods": [2, 3, 1], "Forest": [3, 4, 2],
	"Rough": [3, 5, 2], "Mountain": [null, null, "all"], "Swamp": [null, null, 3],
	"Village": [0, 0, 0], "Minor City": [1, 1, 1], "Major City": [1, 1, 1],
}
const FREEZE := {
	"Open": [1, 1, 1], "Hills": [1, 2, 1], "Woods": [2, 3, 1], "Forest": [3, 4, 2],
	"Rough": [3, 5, 2], "Mountain": [null, null, "all"], "Swamp": [5, 6, 3],
	"Village": [0, 0, 0], "Minor City": [1, 1, 1], "Major City": [1, 1, 1],
}
const MUD := {
	"Open": [3, 8, 2], "Hills": [2, 6, 1], "Woods": [6, "all", 2], "Forest": ["all", "all", 2],
	"Rough": [4, 6, 2], "Mountain": [null, null, "all"], "Swamp": [null, null, 4],
	"Village": [0, 0, 0], "Minor City": [1, 1, 1], "Major City": [1, 1, 1],
}
const GROUND_COSTS := {"dry": DRY, "freeze": FREEZE, "mud": MUD}

const MINOR_DRY := [3, 5, 1]
const MINOR_FREEZE := [2, 3, 0]
const MAJOR_DRY := [null, null, "all"]
const MAJOR_FREEZE := [4, 6, 2]

## 表值装配：换作只改这一块。
const TEC := {
	"costs": GROUND_COSTS,
	"mobilityIndex": MOBILITY_INDEX,
	"hexside": {"minorDry": MINOR_DRY, "minorFreeze": MINOR_FREEZE,
		"majorDry": MAJOR_DRY, "majorFreeze": MAJOR_FREEZE},
	"route": {"roadMudTruck": 2, "roadMud": 1, "roadDefault": 0.5,
		"otherMudTruck": 4, "otherDefault": 1},
}


## TTW 1.5 — 浮桥轨道跨普通河（架桥资格走通规）。
static func admits_pontoon_track_bridge(barrier: String, routes: Array) -> bool:
	return SeriesEngineering.admits_bridge(barrier, routes)


static func ground_cell_cost(terrains: Array, mobility: String, ground: String, data: Dictionary = {}) -> Variant:
	return Series.cell_cost(TEC, terrains, mobility, ground, data)


static func ordinary_terrain_cost(terrains: Array, barrier: String, routes: Array,
		mobility: String, ground: String, data: Dictionary = {}) -> Variant:
	return Series.ordinary_cost(TEC, terrains, barrier, routes, mobility, ground, data)


static func edge_key(a: String, b: String) -> String:
	return Series.edge_key(a, b)


## 公开边表查询（战斗地形校验用）。
static func edge_between(graph: Dictionary, from: String, to: String) -> Variant:
	return Series.edge_between(graph, from, to)


## OCS 6.1d / 6.2 — 08 口径的单步取费（出发格也不可通行即不可达）。
static func step_cost(graph: Dictionary, from: String, to: String, mobility: String, weather: String,
		use_routes := true, data: Dictionary = {}) -> Variant:
	return Series.step_cost(TEC, graph, from, to, mobility, weather, use_routes, data)


## 01 战役层的普通地形取费：只结算目的格（Village 不另计费）与格边通行事实；
## 出发格不设门槛。伏尔加格边由 volga 专规单独处理，不在此列。
static func campaign_ordinary_step_cost(graph: Dictionary, from: String, to: String, mobility: String,
		weather: String, data: Dictionary = {}) -> Variant:
	if not GROUND_COSTS.has(weather):
		return null
	var edge: Variant = Series.edge_between(graph, from, to)
	if edge == null:
		return null
	var terrains: Variant = graph.get("terrains", {}).get(to, null)
	if terrains == null:
		return null
	var cell := []
	for terrain: String in terrains:
		if terrain != "Village":
			cell.append(terrain)
	var river: Variant = edge.get("river")
	var route: Variant = null
	if river == null or edge.get("bridge") == true:
		route = edge.get("road")
		if route == null and edge.get("rail") != null:
			route = "rail"
	var routes := [] if route == null else [route]
	return Series.ordinary_cost(TEC, cell, "none" if river == null else str(river), routes,
		mobility, weather, data)


## 01 补给 trace 的逐边取费：与普通移动同表，但只接受 dry/freeze/mud，伏尔加格边另行处理。
static func campaign_trace_step_cost(graph: Dictionary, from: String, to: String, mobility: String,
		weather: String, data: Dictionary = {}) -> Variant:
	if weather != "dry" and weather != "freeze" and weather != "mud":
		return null
	var edge: Variant = Series.edge_between(graph, from, to)
	if edge == null:
		return null
	if str(edge.get("river", "")) == "volga":
		return null
	return campaign_ordinary_step_cost(graph, from, to, mobility, weather, data)


## §17 — 冰冻时取常温与冰冻两列中较优者。
static func trace_step_cost(graph: Dictionary, from: String, to: String, mobility: String,
		weather: String, data: Dictionary = {}) -> Variant:
	return Series.trace_step_cost(TEC, graph, from, to, mobility, weather, data)