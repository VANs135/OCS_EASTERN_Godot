extends RefCounted

## OCS v4.3 §6.1d、§6.2 — 地形取费算法本体（通规层）。
## 表值不在这里：作品把 TEC 表当参数传进来（`tec`），通规只负责
## 「格内取最贵 → 格边加成 → 路线替代 → 不可通行」这套判定顺序。
## 印刷表在作品层（例如第三冬 TEC，Axis Player Booklet p.8），换作只换表。
##
## tec 形状：
##   {
##     "costs": {ground: {terrain: [track, wheel, leg]}},   # 格内取费，值可为数字/"all"/null
##     "mobilityIndex": {mobility: 0..2},
##     "hexside": {"minorDry": [..], "minorFreeze": [..],
##                 "majorDry": [..], "majorFreeze": [..]},  # 未列名格边按 0 计
##     "route": {"roadMudWheel": 2, "roadMud": 1, "roadDefault": 0.5,
##               "otherMudWheel": 4, "otherDefault": 1},
##   }

const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const GroundTerrain := preload("res://scripts/rules/series/ground_terrain.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")


static func _mobility_index(tec: Dictionary, mobility: String) -> int:
	var indexes: Dictionary = tec.get("mobilityIndex", {})
	var canonical := UnitModel.normalize_mobility(mobility)
	if indexes.has(canonical):
		return int(indexes[canonical])
	if indexes.has(mobility):
		return int(indexes[mobility])
	return -1


static func edge_key(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]


static func edge_between(graph: Dictionary, from: String, to: String) -> Variant:
	return graph.get("edges", {}).get(edge_key(from, to), null)


## §6.2 — 格内取费：任一不可通行即整格不可通行，"all" 优先于数字。
static func cell_cost(tec: Dictionary, terrains: Array, mobility: String, ground: String,
		data: Dictionary = {}) -> Variant:
	var index := _mobility_index(tec, mobility)
	if index < 0:
		return null
	var column: Array = []
	for terrain: String in terrains:
		column.append(tec.costs[ground].get(terrain)[index])
	var rules := SeriesRules.implementation(data, SeriesRules.GROUND_TERRAIN)
	return rules.most_expensive(column)


## §6.1d — 格边与路线：可用路线替代格内取费；否则格内 + 格边，被不可通行封顶。
## `edge_values` 是**印面逐格边消耗**（可选）：`{"roadCost": {weather: [三列]}, "riverAdd": {...}}`，
## 形状与 `GroundTerrain.chart_cost` 的印刷行一致（三列 = 履带/轮式/步行）。
## 印表把格边消耗逐条印出来，作品 TEC 的「小河/大河」两档只是它的缺省汇总；
## 故有印面值时以印面为准，缺省时才回落两档常数（不含任何作品字面量，未提供者行为不变）。
static func ordinary_cost(tec: Dictionary, terrains: Array, barrier: String, routes: Array,
		mobility: String, ground: String, data: Dictionary = {},
		edge_values: Dictionary = {}) -> Variant:
	var index := _mobility_index(tec, mobility)
	if index < 0:
		return null
	var canonical := UnitModel.normalize_mobility(mobility)
	var printed_river: Variant = edge_values.get("riverAdd", null)
	var printed_road: Variant = edge_values.get("roadCost", null)
	var hexside: Variant = 0
	if barrier == "blocked":
		hexside = null
	elif printed_river is Dictionary and barrier != "none" and barrier != "":
		# 河被降档/架桥后 `barrier` 已是 none，此时不得再叠印面 `+n`。
		hexside = GroundTerrain.chart_cost(printed_river, ground, mobility)
	elif barrier == "minor":
		hexside = (tec.hexside.minorFreeze if ground == "freeze" else tec.hexside.minorDry)[index]
	elif barrier == "major":
		hexside = (tec.hexside.majorFreeze if ground == "freeze" else tec.hexside.majorDry)[index]
	var route_costs: Array = []
	for route: String in routes:
		if printed_road is Dictionary and (route == "road" or route == "track"):
			# 路线替代（§6.1d）：用印表这条边印的 MP，而非作品 TEC 的两档常数。
			# 印面写 `P`/`All`（禁行）时不进候选：路线不可用，退回「格内 + 格边」，
			# 不能让 `GroundTerrain.select_cost` 的 `float(null)` 把它读成 0 MP 免费通行。
			var printed_cost: Variant = GroundTerrain.chart_cost(printed_road, ground, mobility)
			if printed_cost is float or printed_cost is int:
				route_costs.append(printed_cost)
		elif route == "road":
			if ground == "mud":
				route_costs.append(tec.route.roadMudWheel if canonical == "wheel" else tec.route.roadMud)
			else:
				route_costs.append(tec.route.roadDefault)
		else:
			route_costs.append(tec.route.otherMudWheel if ground == "mud" and canonical == "wheel"
				else tec.route.otherDefault)
	var rules := SeriesRules.implementation(data, SeriesRules.GROUND_TERRAIN)
	return rules.select_cost(cell_cost(tec, terrains, mobility, ground, data), hexside, route_costs)


## §6.1d/6.2 — 单步取费：出发格不可通行即不可达；路线可用则只算路线。
## overlay（运行期叠加，不写回地图）按 edge_key 给本步改判：
##   {"bridge": true, "route": "track"}  架桥/浮桥——按该路线过河（§13.8b、TTW §1.5）
##   {"river": "minor"|"none"}           格边降档（§13.8b 大河降小河、小河降无额外消耗）
static func step_cost(tec: Dictionary, graph: Dictionary, from: String, to: String, mobility: String,
		weather: String, use_routes: bool, data: Dictionary = {}, overlay: Dictionary = {}) -> Variant:
	var edge: Variant = edge_between(graph, from, to)
	if edge == null:
		return null
	var a: Variant = graph.get("terrains", {}).get(from, null)
	var b: Variant = graph.get("terrains", {}).get(to, null)
	if a == null or b == null:
		return null
	var river: Variant = edge.get("river")
	var bridged: bool = edge.get("bridge") == true
	var forced_route: Variant = null
	var patch: Variant = overlay.get(edge_key(from, to), null)
	if patch is Dictionary:
		if bool((patch as Dictionary).get("bridge", false)):
			bridged = true
			forced_route = str((patch as Dictionary).get("route", "track"))
		if (patch as Dictionary).has("river"):
			var downgraded := str((patch as Dictionary).get("river", "none"))
			river = null if downgraded == "none" or downgraded == "" else downgraded
	var route: Variant = null
	if use_routes and (river == null or bridged):
		route = edge.get("road")
		if route == null and edge.get("rail") != null:
			route = "rail"
	if route == null and forced_route != null:
		route = forced_route
	if route == null and cell_cost(tec, a, mobility, weather, data) == null:
		return null
	var routes: Array = [] if route == null else [route]
	var edge_values := {}
	if edge.get("riverAdd") is Dictionary:
		edge_values["riverAdd"] = edge.get("riverAdd")
	if edge.get("roadCost") is Dictionary:
		edge_values["roadCost"] = edge.get("roadCost")
	return ordinary_cost(tec, b, "none" if river == null else str(river), routes, mobility, weather,
		data, edge_values)


## §17 天气窗口 — 冰冻时格边取常温与冰冻两列中较优者。
static func trace_step_cost(tec: Dictionary, graph: Dictionary, from: String, to: String,
		mobility: String, weather: String, data: Dictionary = {}, overlay: Dictionary = {}) -> Variant:
	var normal: Variant = step_cost(tec, graph, from, to, mobility, "dry", true, data, overlay)
	if weather != "freeze":
		return normal
	var reduced: Variant = step_cost(tec, graph, from, to, mobility, "freeze", true, data, overlay)
	if not (reduced is float or reduced is int):
		return normal
	if normal is float or normal is int:
		return minf(float(normal), float(reduced))
	return reduced
