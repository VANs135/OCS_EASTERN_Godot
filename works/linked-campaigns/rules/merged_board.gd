extends RefCounted

## L3（联动层）：把合并封版盘面装成通规取费/补给要的 `graph`（`scripts/rules/series/terrain_cost.gd`
## 的输入），以及把取费入口透出来。这里只做「印面判读字段 → 通规用语」的名称对位，
## 不改任何判读结果、不写表值（TEC 仍由调用方按印面归属传入）。
##
## 合并库的印面字段（`works/linked-campaigns/data/import_maps.py::EDGE_FIELDS` 原样导出）：
##   hex : `terrains_present`（格内地形名，按印面）、`movement_terrain`（主地形）
##   edge: `edge_terrain`（none/river/lake/blocked）、`river_class`（minor/major/dnieper）、
##         `road_subclass`（Primary Road / Secondary Road / Track）、`road_present`、
##         `rail_class`（single/double）、`rail_present`、`bridge`
##
## 通规那份 `graph` 只认：
##   `terrains[hex]` = 地形名数组；`edges[edge_key]` = {river: null/minor/major/blocked,
##   bridge: bool, road: road/track/null, rail: rail/null}
## `river` 的「无河」必须写 `null` 而不是字符串 `none`：通规 `step_cost` 的门是
## `use_routes and (river == null or bridged)`，写成 `"none"` 会被当成有河，道路/铁路
## 的路线替代（§6.1d）整段失效，非河格边的道路移动静默按格内取费记。
## 其中格边消耗（`+n`）与格内取费分开记：通规把格边值**叠加**在格内取费之上
## （`TerrainCost.ordinary_cost`：格内取最贵 → 格边加成 → 路线替代），与印表 `+n` 同义。
##
## `special` 字段是本层附加的专规标记，通规不读：
##   `dnieper` — 印表标 `SPECIAL(dnieper)`：第聂伯河无桥/无渡不得越过，故按 `blocked` 交给
##               作品专规用 overlay 开桥（`{"bridge": true, "route": "track"}`）。
##   `lake`    — 湖岸格边：非封冻不可越过（§13.8b 的 ice 例外由专规/oracle overlay 处理）。
##   `unknown` — 河段缺 `river_class`：按 blocked 兜底并记进 `issues`，不静默放行。

## 印面逐格边消耗的解析住在数据层（`data/board.gd::edge_costs`），这里只把它挂到通规 edge 上。
const Board := preload("res://works/linked-campaigns/data/board.gd")
const TerrainCost := preload("res://scripts/rules/series/terrain_cost.gd")

const ROUTE_ROAD := "road"
const ROUTE_TRACK := "track"
const ROUTE_RAIL := "rail"
const BARRIER_NONE := "none"


## 装配盘面：`board` 取 `data/board.gd::load_map` 的成功值（`hexes`/`edges` 已是字典）。
## 返回 {terrains, edges, issues}；`issues` 非空表示印面判读有缺口，调用方应如实上抛。
static func graph(board: Dictionary) -> Dictionary:
	var terrains := {}
	var issues: Array = []
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	for raw_hex: Variant in hexes.keys():
		var hex := str(raw_hex)
		var row: Dictionary = hexes[raw_hex]
		if not bool(row.get("on_map", false)):
			continue
		var names: Array = []
		var present: Variant = row.get("terrains_present", [])
		if present is Array:
			for raw_name: Variant in present:
				var name := str(raw_name)
				if name != "" and not names.has(name):
					names.append(name)
		if names.is_empty():
			var single := str(row.get("movement_terrain", ""))
			if single != "":
				names.append(single)
			issues.append({"kind": "hex-terrain", "hex": hex})
		terrains[hex] = names
	var edges := {}
	var rows: Dictionary = board.get("edges", {}) if board.get("edges") is Dictionary else {}
	for raw_key: Variant in rows.keys():
		var key := str(raw_key)
		var row: Dictionary = rows[raw_key]
		var barrier := barrier_of(row, issues)
		var barrier_name := str(barrier.get("barrier", BARRIER_NONE))
		var item := {
			"river": null if barrier_name == BARRIER_NONE else barrier_name,
			"bridge": bool(row.get("bridge", false)),
			"road": route_of(row, issues),
			"rail": ROUTE_RAIL if bool(row.get("rail_present", false)) else null,
			"special": str(barrier.get("special", "")),
		}
		var costs := edge_costs(row)
		if costs.has("roadCost"):
			item["roadCost"] = costs["roadCost"]
		if costs.has("riverAdd"):
			item["riverAdd"] = costs["riverAdd"]
		edges[key] = item
	return {"terrains": terrains, "edges": edges, "issues": issues}


## 印面逐格边消耗（`road_mp` / `river_mp`）：语义见 `data/board.gd::edge_costs`。
## 通规不认这两个键，故选装时才挂上去——**有印面值的边以印面为准**，没有的（如克里米亚
## 单图无此字段）回落作品 TEC 的两档常数，未提供者行为完全不变。
static func edge_costs(row: Dictionary) -> Dictionary:
	return Board.edge_costs(row)


## 格边障碍档：通规只认 none/minor/major/blocked（`ordinary_cost` 的 hexside 表）；
## 本函数返回的 `none` 在 `graph()` 里落成 `null`（见上，通规按 null 判「无河」），
## 其它印面档（dnieper/lake）按 blocked 兜底并带 `special` 交给专规。
static func barrier_of(row: Dictionary, issues: Array) -> Dictionary:
	var terrain := str(row.get("edge_terrain", "none"))
	match terrain:
		"river":
			match str(row.get("river_class", "")):
				"major":
					return {"barrier": "major", "special": ""}
				"minor":
					return {"barrier": "minor", "special": ""}
				"dnieper":
					return {"barrier": "blocked", "special": "dnieper"}
			issues.append({"kind": "edge-river-class", "edge_key": str(row.get("edge_key", "")),
				"value": str(row.get("river_class", ""))})
			return {"barrier": "blocked", "special": "unknown"}
		"lake":
			return {"barrier": "blocked", "special": "lake"}
		"blocked":
			return {"barrier": "blocked", "special": ""}
		"none", "":
			return {"barrier": BARRIER_NONE, "special": ""}
	issues.append({"kind": "edge-terrain", "edge_key": str(row.get("edge_key", "")),
		"value": terrain})
	return {"barrier": BARRIER_NONE, "special": ""}


## 路线档：通规按 `road`（道路 0.5／泥地 1）与其它档（轨/铁路 1）分两套，
## 印面的 Primary/Secondary Road 都归 `road`，Track 归 `track`，铁路另有 `rail`。
static func route_of(row: Dictionary, issues: Array) -> Variant:
	if not bool(row.get("road_present", false)):
		return null
	match str(row.get("road_subclass", "")):
		"Primary Road", "Secondary Road":
			return ROUTE_ROAD
		"Track":
			return ROUTE_TRACK
	issues.append({"kind": "edge-road-class", "edge_key": str(row.get("edge_key", "")),
		"value": str(row.get("road_subclass", ""))})
	return ROUTE_ROAD


## 单步取费：转交通规（表值 `tec` 由调用方按印面归属传入）。
static func step_cost(tec: Dictionary, graph_data: Dictionary, from: String, to: String,
		mobility: String, weather: String, use_routes := true, data: Dictionary = {},
		overlay: Dictionary = {}) -> Variant:
	return TerrainCost.step_cost(tec, graph_data, from, to, mobility, weather, use_routes, data, overlay)


## 追溯取费：冰冻天气取常温/冰冻两列较优者（§17），转交通规。
static func trace_step_cost(tec: Dictionary, graph_data: Dictionary, from: String, to: String,
		mobility: String, weather: String, data: Dictionary = {}, overlay: Dictionary = {}) -> Variant:
	return TerrainCost.trace_step_cost(tec, graph_data, from, to, mobility, weather, data, overlay)
