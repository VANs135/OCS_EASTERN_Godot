extends RefCounted

## L3（联动层）：合并盘面的地形消耗（TEC）取费 —— 按印面归属取表。
##
## 三作的表都不住在这一层：第三冬是 `works/third-winter/rules/terrain_cost.gd::TEC` 常量、
## TFB 是 `works/tfb/data/movement-tec.json` 的印刷行、克里米亚是
## `works/crimea/data/map/tec_crimea.json` 的印刷行。作品之间不得互相 preload
## （`tools/check-scenarios.ps1` R8），因此由会话层（X）读表并随 `prepare` 注入
## `mergedTec`，本层只做三件事：
##   1. 把三份表方言归一成通规 `Ground.chart_cost` 认的形状（`{行: {weather: [履带, 轮式, 步行]}}`）；
##   2. 按格的 `sources` / `merge_weak_src` 判「这一格用哪一作的表」；
##   3. 用通规 `most_expensive`/`select_cost`/`chart_cost` 算单步与追溯取费。
## 本层不写任何 TEC 数字、不做规则新解：表值全部来自注入包本身。

const Ground := preload("res://scripts/rules/series/ground_terrain.gd")
const Board := preload("res://works/linked-campaigns/data/board.gd")

## `sources[].work`（母库用语）与 `merge_weak_src`（印面标签）归到同一套表键。
const WORK_KEYS := {"tfb": "tfb", "third-winter": "third-winter", "crimea": "crimea"}
const WEAK_LABELS := {"TFB": "tfb", "TTW": "third-winter", "Crimea": "crimea"}
const TABLE_KEYS := ["tfb", "third-winter", "crimea"]
const COLUMNS := ["track", "wheel", "leg"]

## 各作表的方言差异（照各作自己的消费代码与印表注记，不是重新解释规则）：
##   skip    — 该作把这类格名从格内取费里剔除（TFB `rules/terrain.gd` 跳过 Village；
##             克里米亚 `rules/terrain.gd` 跳过 Village/Spit，Spit 另按沿海陆地计价）
##   rename  — 表行名 ← 合并封版库里的格名（封版库统一用 TFB 的 Light/Heavy Woods，
##             第三冬表印的是 Woods/Forest，两行的三列值相同）
##   cityRow — 该作按另一行计价（克里米亚 §1.1b：表中无 Major City，大城市同中小城市）
##   blocked — 该作印面里直接禁入的格名
const PROFILES := {
	"tfb": {"skip": ["Village"], "rename": {}, "cityRow": {}, "blocked": []},
	"third-winter": {"skip": [], "rename": {"Light Woods": "Woods", "Heavy Woods": "Forest"},
		"cityRow": {}, "blocked": []},
	"crimea": {"skip": ["Village", "Spit"], "rename": {},
		"cityRow": {"Major City": "Minor City"}, "blocked": ["Blocked", "Kerch Strait"]},
}


## 注入包 → `{rows: {work: 行表}, issues: [...]}`。注入包形如
## `{"tfb": <movement-tec.json 的 rows 字典>, "crimea": <tec_crimea.json 的 rows 数组>,
##   "third-winter": <TEC 常量>}`；`sources` 之类的说明键忽略。
static func charts(injected: Dictionary) -> Dictionary:
	var out := {"rows": {}, "issues": []}
	for work: String in TABLE_KEYS:
		if not injected.has(work):
			(out.issues as Array).append({"kind": "tec-table-missing", "work": work})
			continue
		var raw: Variant = injected[work]
		var rows := {}
		if work == "third-winter":
			rows = series_rows(raw)
		elif raw is Array:
			rows = printed_rows(raw, true)
		elif raw is Dictionary:
			var inner: Variant = raw
			if (inner as Dictionary).has("rows"):
				inner = (inner as Dictionary).rows
			rows = printed_rows(inner, false)
		if rows.is_empty():
			(out.issues as Array).append({"kind": "tec-table-empty", "work": work})
			continue
		out.rows[work] = rows
	return out


## 印刷行表归一成 `{行: {weather: [3]}}`。
##   `as_list=false`：`{行名: {weather: [track, wheel, leg]}}`（TFB `rows`）；
##   `as_list=true` ：`[{key, kind, move: {weather: [...]}}]`（克里米亚 `rows`，`kind=fort` 略过）。
## 单元格值保持原样：数字、`P`/`All`、`½`/`1/3`、`+3`、`ot` 都交给 `Ground.chart_cost` 判。
static func printed_rows(raw: Variant, as_list: bool) -> Dictionary:
	var rows := {}
	if as_list and raw is Array:
		for item: Variant in raw:
			if not item is Dictionary:
				continue
			var row: Dictionary = item
			var key := str(row.get("key", ""))
			if key == "" or str(row.get("kind", "")) == "fort":
				continue
			var move: Variant = row.get("move", {})
			if move is Dictionary:
				rows[key] = (move as Dictionary).duplicate(true)
		return rows
	if raw is Dictionary:
		for raw_key: Variant in (raw as Dictionary).keys():
			var value: Variant = (raw as Dictionary)[raw_key]
			if value is Dictionary:
				rows[str(raw_key)] = (value as Dictionary).duplicate(true)
	return rows


## 第三冬的 `TEC` 常量（`costs`/`hexside`/`route` 三段）反装成同一套行表。
## 它本来就是通规形状，只是把「格内列数组」+「格边三项」+「五个路线标量」摊回行：
## 格边��按行加在格内之上（`Ground.select_cost` 的 hexside 位），与印表 `+n` 同义。
static func series_rows(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var tec: Dictionary = raw
	var rows := {}
	var costs: Variant = tec.get("costs", {})
	if not costs is Dictionary:
		return {}
	for weather: String in (costs as Dictionary).keys():
		var table: Variant = (costs as Dictionary)[weather]
		if not table is Dictionary:
			continue
		for raw_name: Variant in (table as Dictionary).keys():
			var name := str(raw_name)
			if not rows.has(name):
				rows[name] = {}
			var column: Variant = (table as Dictionary)[raw_name]
			rows[name][weather] = (column as Array).duplicate() if column is Array else []
	var hexside: Variant = tec.get("hexside", {})
	if not hexside is Dictionary:
		return {}
	for pair: Array in [["Minor River", "minorDry", "minorFreeze"], ["Major River", "majorDry", "majorFreeze"]]:
		var dry: Variant = (hexside as Dictionary).get(pair[1], null)
		var freeze: Variant = (hexside as Dictionary).get(pair[2], null)
		if not dry is Array:
			continue
		var row := {"dry": (dry as Array).duplicate()}
		if freeze is Array:
			row["freeze"] = (freeze as Array).duplicate()
		rows[str(pair[0])] = row
	var route: Variant = tec.get("route", {})
	if not route is Dictionary:
		return rows
	var road_default: Variant = (route as Dictionary).get("roadDefault", null)
	var other_default: Variant = (route as Dictionary).get("otherDefault", null)
	if road_default == null or other_default == null:
		return rows
	var road := float(road_default)
	var other := float(other_default)
	var road_mud: Variant = (route as Dictionary).get("roadMud", road_default)
	var road_mud_wheel: Variant = (route as Dictionary).get("roadMudWheel", road_default)
	var other_mud_wheel: Variant = (route as Dictionary).get("otherMudWheel", other_default)
	rows["Road"] = {"dry": [road, road, road], "mud": [float(road_mud), float(road_mud_wheel), float(road_mud)]}
	rows["RR/Track"] = {"dry": [other, other, other], "mud": [other, float(other_mud_wheel), other]}
	return rows


## 这一格用哪一作的表：单作格直接归该作；跨作重合格按 `merge_weak_src` 的弱方；
## 弱方为空（两作印面一致、无冲突）取 `sources` 里排序后的第一个（这类格的地形名在两表
## 里逐列同值，见 `audit` 的零缺口与用例的跨作对照）。
static func work_of(hex_row: Dictionary) -> String:
	var works: Array = []
	var sources: Variant = hex_row.get("sources", [])
	if sources is Array:
		for raw: Variant in sources:
			if not raw is Dictionary:
				continue
			var key := str(WORK_KEYS.get(str((raw as Dictionary).get("work", "")), ""))
			if key != "" and not works.has(key):
				works.append(key)
	if works.size() == 1:
		return str(works[0])
	if works.is_empty():
		return ""
	var weak: Variant = hex_row.get("merge_weak_src", [])
	if weak is Array:
		for raw: Variant in weak:
			var key := str(WEAK_LABELS.get(str(raw), ""))
			if key != "" and works.has(key):
				return key
	works.sort()
	return str(works[0])


## 该作把这条格边当哪几行路线读：通规取最便宜的一条（`Ground.select_cost` 取 min）。
## 三作印刷表的路线行名不同，这里只做行名对位，归类照各作自己的消费代码：
##   TFB（`works/tfb/rules/terrain.gd`）：Primary/Secondary Road 两行分开印，Track 与铁路都读
##   `Track` 行；
##   克里米亚（`works/crimea/rules/terrain.gd`）：非 Track 的道路读 `Road`，车道与铁路读
##   `RR/Track`；
##   第三冬（`works/third-winter/data/map/地图数据库/map_edges.json` 的 `road_rule`：印面只有
##   Secondary Road 与 Track 两型；取费走通规 `route.roadDefault/otherDefault`）：Secondary Road
##   读 `Road`（½），**Track 与铁路读 `RR/Track`（1）**——不能把 TTW 的 Track 当道路给半价。
static func route_rows(work: String, edge: Dictionary) -> Array:
	var rows: Array = []
	var road_present := bool(edge.get("road_present", false))
	var subclass := str(edge.get("road_subclass", ""))
	var rail := bool(edge.get("rail_present", false))
	match work:
		"tfb":
			if road_present:
				match subclass:
					"Primary Road", "Secondary Road":
						rows.append(subclass)
					"Track":
						rows.append("Track")
			if rail:
				rows.append("Track")
		"crimea":
			if road_present and subclass != "Track":
				rows.append("Road")
			if subclass == "Track" or rail:
				rows.append("RR/Track")
		_:
			if road_present and subclass != "Track":
				rows.append("Road")
			if subclass == "Track" or rail:
				rows.append("RR/Track")
	return rows


## overlay 里强制路线（开桥/浮桥）在本作表里的行名。
static func forced_row(work: String, route: String) -> String:
	match work:
		"tfb":
			return "Track"
		_:
			return "RR/Track" if route == "track" else "Road"


## 某一格的格内取费（§6.2）：按该格印面归属的表算「格内取最贵」，任一不可通行即整格 null。
## 与通规 `TerrainCost.cell_cost` 同义，只是表按格归属换作；格边加成与路线替代不在这里。
static func cell_cost(tables: Dictionary, cell: Dictionary, mobility: String, weather: String) -> Variant:
	var work := work_of(cell)
	if work == "":
		return null
	var rows_all: Dictionary = tables.get("rows", {}) if tables.get("rows") is Dictionary else {}
	if not rows_all.has(work):
		return null
	var rows: Dictionary = rows_all[work]
	var profile: Dictionary = PROFILES.get(work, PROFILES["tfb"])
	var weights: Array = []
	for name: String in hex_names(cell):
		if (profile.skip as Array).has(name):
			continue
		if (profile.blocked as Array).has(name):
			return null
		var row_name: String = str((profile.rename as Dictionary).get(name, name))
		row_name = str((profile.cityRow as Dictionary).get(row_name, row_name))
		if not rows.has(row_name):
			# 盘面有此格名而该作表里没有这一行：判读缺口，失败关闭（`audit` 会列出来）。
			return null
		weights.append(Ground.chart_cost(rows[row_name], weather, mobility))
	if weights.is_empty():
		if not rows.has("Open"):
			return null
		weights.append(Ground.chart_cost(rows["Open"], weather, mobility))
	return Ground.most_expensive(weights)


## 格内印面地形名（判读缺口时回落主地形）。
static func hex_names(cell: Dictionary) -> Array:
	var names: Array = []
	var present: Variant = cell.get("terrains_present", [])
	if present is Array:
		for raw: Variant in present:
			var name := str(raw)
			if name != "" and not names.has(name):
				names.append(name)
	if names.is_empty():
		var single := str(cell.get("movement_terrain", ""))
		if single != "":
			names.append(single)
	return names


## 该格是否有印面禁入格名（克里米亚 `Blocked`/`Kerch Strait`）：有则整格不得进入，
## 与路线是否可用无关（`works/crimea/rules/terrain.gd` 在算路线之前就返回 null）。
static func blocked_hex(work: String, cell: Dictionary) -> bool:
	var profile: Dictionary = PROFILES.get(work, PROFILES["tfb"])
	for name: String in hex_names(cell):
		if (profile.blocked as Array).has(name):
			return true
	return false


## 单步取费（§6.1d/§6.2）：进入 `to` 格，用该格印面归属作品的表。
## 判定顺序照通规 `TerrainCost.step_cost`：格边障碍 → 路线（§6.1d 替代）→ 出发格门 → 格内
## 取最贵 + 格边加成。出发格那道门只在**没有路线可用**时才拦（`TerrainCost.step_cost` 的
## `if route == null and cell_cost(a) == null`），有路线的格边即使出发格对本题移动方式不可通行
## 也照样按路线过——不能提前无条件拦掉，否则沿路穿过山口/沼泽整段失效。
## 表里没有这一行、或印面禁入，一律按不可通行（null）返回，不猜值；
## `overlay` 与通规同形：`{edge_key: {"bridge": true, "route": "track"|"road"}}`（架桥/浮桥）。
##
## §6.1d 的取费值有两处来源，**逐边印面值优先**：
##   路线替代 — 这条边印的 `road_mp`（`data/board.gd::edge_costs().roadCost`）就是沿路走的 MP，
##              比按 `road_subclass` 去表里找行更准（Primary Road 印 `1/3`、表里两档常数表达不出）；
##   格边加成 — 这条边印的 `river_mp`（`riverAdd`）是过河 `+n` 本身，取代表里 minor/major 两档。
## 两者缺一才回落作品表（克里米亚单图库无此字段，行为与接入前一致）。
## 印面值与归属必须自洽才采信：路线值要求 `road_present` 为真（与 `route_of` 同一判据），
## 河加成要求 `edge_terrain == "river"`；不自洽的边（印面录了值、归属没录）按「不猜」跳过印面值，
## 由 `printed_edge_audit` 的 `issues` 报给源库补录，不在取费层替数据做主。
static func step_cost(board: Dictionary, tables: Dictionary, from: String, to: String,
		mobility: String, weather: String, overlay: Dictionary = {}) -> Variant:
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var cell: Variant = hexes.get(to, null)
	if not cell is Dictionary:
		return null
	var work := work_of(cell)
	if work == "":
		return null
	var rows_all: Dictionary = tables.get("rows", {}) if tables.get("rows") is Dictionary else {}
	if not rows_all.has(work):
		return null
	var rows: Dictionary = rows_all[work]
	var edge := Board.edge(board, from, to)
	if edge.is_empty():
		return null
	if blocked_hex(work, cell):
		return null
	var printed := Board.edge_costs(edge)
	var printed_road: Variant = printed.get("roadCost", null)
	var printed_river: Variant = printed.get("riverAdd", null)
	var bridged := bool(edge.get("bridge", false))
	var forced: Variant = null
	var patch: Variant = overlay.get(str(edge.get("edge_key", "")), null)
	if patch is Dictionary:
		if bool((patch as Dictionary).get("bridge", false)):
			bridged = true
			forced = str((patch as Dictionary).get("route", "track"))
	var terrain := str(edge.get("edge_terrain", "none"))
	if terrain == "blocked":
		return null
	if terrain == "lake" and not bridged:
		return null
	var crossing_row := ""
	if terrain == "river" and not bridged:
		match str(edge.get("river_class", "")):
			"minor":
				crossing_row = "Minor River"
			"major":
				crossing_row = "Major River"
			_:
				# `dnieper` 印表标 SPECIAL(dnieper)、缺 `river_class` 是判读缺口：两者都失败关闭，
				# 开桥/渡口只能靠 overlay 显式放行（与 #198 的 special 口径一致）。
				return null
	var costs: Array = []
	if terrain != "river" or bridged:
		if printed_road is Dictionary and bool(edge.get("road_present", false)):
			# 路线替代：印面给出的就是这条边沿路走的 MP，不再去表里按行名找（§6.1d）。
			# 必须与 `route_of` 同一判据（`road_present` 为真才算有路），否则「印面录了
			# `road_mp` 而 `road_present` 未录」的边会在取费层凭空多出一条路。
			var printed_cost: Variant = Ground.chart_cost(printed_road, weather, mobility)
			if printed_cost is float or printed_cost is int:
				costs.append(float(printed_cost))
		else:
			for row_name: String in route_rows(work, edge):
				if not rows.has(row_name):
					continue
				var cost: Variant = Ground.chart_cost(rows[row_name], weather, mobility)
				if cost is float or cost is int:
					costs.append(float(cost))
	if costs.is_empty() and forced != null:
		var forced_name := forced_row(work, str(forced))
		if rows.has(forced_name):
			var forced_cost: Variant = Ground.chart_cost(rows[forced_name], weather, mobility)
			if forced_cost is float or forced_cost is int:
				costs.append(float(forced_cost))
	if costs.is_empty():
		var source: Variant = hexes.get(from, null)
		if source is Dictionary and cell_cost(tables, source, mobility, weather) == null:
			return null
	var crossing: Variant = 0
	if crossing_row != "":
		if printed_river is Dictionary:
			# 格边加成：印面 `+n`（`P`/`All` 由 `chart_cost` 落成禁行），取代 minor/major 两档。
			crossing = Ground.chart_cost(printed_river, weather, mobility)
		elif not rows.has(crossing_row):
			return null
		else:
			crossing = Ground.chart_cost(rows[crossing_row], weather, mobility)
	return Ground.select_cost(cell_cost(tables, cell, mobility, weather), crossing, costs)


## 追溯取费（§17）：冰冻天气取常温/冰冻两列较优者，其余天气就是单步取费。
static func trace_step_cost(board: Dictionary, tables: Dictionary, from: String, to: String,
		mobility: String, weather: String, overlay: Dictionary = {}) -> Variant:
	var normal: Variant = step_cost(board, tables, from, to, mobility, "dry", overlay)
	if weather != "freeze":
		return normal
	var reduced: Variant = step_cost(board, tables, from, to, mobility, "freeze", overlay)
	if not (reduced is float or reduced is int):
		return normal
	if normal is float or normal is int:
		return minf(float(normal), float(reduced))
	return reduced


## 只读体检：列出「盘面上有、注入表里没有」的行缺口（格名/格边路线行/格边河行）。
## 返回 `[{kind, hex|edge_key, work, name}]`；用例与门禁据此钉死 0 缺口，不猜兜底值。
static func audit(board: Dictionary, tables: Dictionary) -> Array:
	var issues: Array = []
	var rows_all: Dictionary = tables.get("rows", {}) if tables.get("rows") is Dictionary else {}
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	for raw_hex: Variant in hexes.keys():
		var hex := str(raw_hex)
		var cell: Dictionary = hexes[raw_hex]
		var work := work_of(cell)
		if work == "" or not rows_all.has(work):
			issues.append({"kind": "hex-work", "hex": hex, "work": work, "name": ""})
			continue
		var rows: Dictionary = rows_all[work]
		var profile: Dictionary = PROFILES.get(work, PROFILES["tfb"])
		var present: Variant = cell.get("terrains_present", [])
		if present is Array:
			for raw: Variant in present:
				var name := str(raw)
				if (profile.skip as Array).has(name):
					continue
				var row_name: String = str((profile.rename as Dictionary).get(name, name))
				row_name = str((profile.cityRow as Dictionary).get(row_name, row_name))
				if not rows.has(row_name):
					issues.append({"kind": "hex-row", "hex": hex, "work": work, "name": name})
	var edges: Dictionary = board.get("edges", {}) if board.get("edges") is Dictionary else {}
	for raw_key: Variant in edges.keys():
		var edge: Dictionary = edges[raw_key]
		if str(edge.get("hex_b", "")) == "":
			continue
		var works: Array = []
		for hex: String in [str(edge.get("hex_a", "")), str(edge.get("hex_b", ""))]:
			var cell: Variant = hexes.get(hex, null)
			if not cell is Dictionary:
				continue
			var work := work_of(cell)
			if work != "" and not works.has(work):
				works.append(work)
		for work: String in works:
			if not rows_all.has(work):
				continue
			var rows: Dictionary = rows_all[work]
			if str(edge.get("edge_terrain", "none")) == "river":
				var cls := str(edge.get("river_class", ""))
				if cls == "minor" and not rows.has("Minor River"):
					issues.append({"kind": "edge-river-row", "edge_key": str(raw_key), "work": work,
						"name": "Minor River"})
				if cls == "major" and not rows.has("Major River"):
					issues.append({"kind": "edge-river-row", "edge_key": str(raw_key), "work": work,
						"name": "Major River"})
			for row_name: String in route_rows(work, edge):
				if not rows.has(row_name):
					issues.append({"kind": "edge-route-row", "edge_key": str(raw_key), "work": work,
						"name": row_name})
	return issues


## 只读体检：**印面逐格边值**（`road_mp`/`river_mp`）与**作品表值**是否同一读数。
## `step_cost` 已改成「印面优先、表为缺省」，所以两者不一致时结果跟印面走；这里把不一致
## 逐条列出来，用例据此钉死当前为零——地图重导或某作改表后不再一致会立刻显形，
## 而不是静默换口径。只比真正会被消费的组合（路线值只在不沿河或已架桥时读，河加成只在
## 未架桥过河时读）。表里没这一行时不算差异（那是 `audit` 的 `edge-river-row`/`edge-route-row`）。
## 返回 `{checked, mismatch: [{edge_key, work, kind, weather, mobility, printed, table}], issues}`。
## `issues` 收「引线自相矛盾」的边：印面录了消耗值、而障碍/路线归属没录（或反之）——
## 这类不是取费口径差，是数据判读缺口，取费层按「不猜」跳过印面值（与 `route_of`/`barrier_of`
## 同一判据），缺口交源库补录。
static func printed_edge_audit(board: Dictionary, tables: Dictionary) -> Dictionary:
	var mismatch: Array = []
	var issues: Array = []
	var checked := 0
	var rows_all: Dictionary = tables.get("rows", {}) if tables.get("rows") is Dictionary else {}
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var edges: Dictionary = board.get("edges", {}) if board.get("edges") is Dictionary else {}
	for raw_key: Variant in edges.keys():
		var edge: Dictionary = edges[raw_key]
		if str(edge.get("hex_b", "")) == "":
			continue
		var printed := Board.edge_costs(edge)
		if printed.is_empty():
			continue
		checked += 1
		var terrain := str(edge.get("edge_terrain", "none"))
		var road_present := bool(edge.get("road_present", false))
		if printed.has("roadCost") and not road_present:
			issues.append({"kind": "edge-road-presence", "edge_key": str(raw_key),
				"road_subclass": str(edge.get("road_subclass", ""))})
		if printed.has("riverAdd") and terrain != "river":
			issues.append({"kind": "edge-river-presence", "edge_key": str(raw_key),
				"edge_terrain": terrain})
		var works: Array = []
		for hex: String in [str(edge.get("hex_a", "")), str(edge.get("hex_b", ""))]:
			var cell: Variant = hexes.get(hex, null)
			if not cell is Dictionary:
				continue
			var key := work_of(cell)
			if key != "" and not works.has(key):
				works.append(key)
		var bridged := bool(edge.get("bridge", false))
		var cls := str(edge.get("river_class", ""))
		var river_row := ""
		if terrain == "river" and not bridged and cls in ["minor", "major"]:
			river_row = "Minor River" if cls == "minor" else "Major River"
		for work: String in works:
			if not rows_all.has(work):
				continue
			var rows: Dictionary = rows_all[work]
			for weather: String in ["dry", "freeze", "mud"]:
				for mobility: String in COLUMNS:
					if printed.has("roadCost") and road_present and (terrain != "river" or bridged):
						var table_road: Variant = _cheapest_row(rows, route_rows(work, edge), weather, mobility)
						var printed_road: Variant = Ground.chart_cost(printed["roadCost"], weather, mobility)
						# 表禁行（`null`/`all`）与印面通行也是差异，不能用 `!= null` 前置跳过，
						# 否则这类不一致永远进不了 `mismatch`，护栏会静默失效。
						if _label(table_road) != _label(printed_road):
							mismatch.append({"edge_key": str(raw_key), "work": work, "kind": "road",
								"weather": weather, "mobility": mobility,
								"printed": _label(printed_road), "table": _label(table_road)})
					if printed.has("riverAdd") and river_row != "":
						if not rows.has(river_row):
							continue
						var table_river: Variant = Ground.chart_cost(rows[river_row], weather, mobility)
						var printed_river: Variant = Ground.chart_cost(printed["riverAdd"], weather, mobility)
						if _label(table_river) != _label(printed_river):
							mismatch.append({"edge_key": str(raw_key), "work": work, "kind": "river",
								"weather": weather, "mobility": mobility,
								"printed": _label(printed_river), "table": _label(table_river)})
	if not (board.get("edges") is Dictionary):
		issues.append({"kind": "board-edges-missing"})
	return {"checked": checked, "mismatch": mismatch, "issues": issues}


## 一组路线行里取最便宜的一条（§6.1d 通规 `select_cost` 取 min），全不可行则禁行。
static func _cheapest_row(rows: Dictionary, names: Array, weather: String, mobility: String) -> Variant:
	var best: Variant = null
	for row_name: String in names:
		if not rows.has(row_name):
			continue
		var cost: Variant = Ground.chart_cost(rows[row_name], weather, mobility)
		if cost is float or cost is int:
			if not (best is float or best is int) or float(cost) < float(best):
				best = cost
	return best


## 取费读数的归一标签：`null`（印面 `P`）与 `"all"` 都表示禁行，数值按三位小数比。
static func _label(value: Variant) -> String:
	if value == null:
		return "blocked"
	if value is String:
		return "blocked" if str(value) == "all" else str(value)
	if value is float or value is int:
		return "%.3f" % float(value)
	return str(value)
