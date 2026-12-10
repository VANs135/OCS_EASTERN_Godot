extends RefCounted

## 战役增援到达格的通用判定：固定格、方面军 HQ、轴心集团军/集团军群 HQ、空军基地。
## 对照 src/ttw/campaign/arrival-sites.ts。地图与 trace 事实由调用方投射成 sites，
## 本模块只做“阵营 + 通道 + 敌占 + 空军基地容量”的纯判定，便于其他剧本复用。

const INF := 999999

const CHANNELS := ["fixed-hex", "city", "front-hq", "army-or-army-group-hq", "airbase",
	"lvov-west-edge", "east-edge-row", "rvgk", "dead-pile", "variable", "army-hq", "quantity"]

## 不落在地图上的两种入场：进 RVGK 盒（TTW 3.5c）与直接进死人堆。
const OFF_MAP := ["rvgk", "dead-pile"]

## TTW 日程表把“直接进死人堆”写成 operation.kind，而不是到达通道。
const DEAD_PILE := "dead-pile"

const WITHDRAW := "withdraw"

## TTW 4.1 的点名城市；地图数据按名字给格号，规则按名字指城市，hex 不进代码。
const LVOV_ALIASES := ["lvov", "lviv", "lwow", "lwów", "l’vov"]


## 撤编令与到达令共用同一张日程表，但没有“到达格”这一步：结算即把该编成从地图上撤走。
static func withdraws(order: Dictionary) -> bool:
	return str(order.get("operation", {}).get("kind", "")) == WITHDRAW


static func supports(order: Dictionary) -> bool:
	var operation: Dictionary = order.get("operation", {})
	var op_kind := str(operation.get("kind", ""))
	if op_kind == DEAD_PILE:
		return true
	if op_kind != "arrival":
		return false
	var channel: Dictionary = operation.get("channel", {})
	var kind := str(channel.get("kind", ""))
	if not CHANNELS.has(kind):
		return false
	return true


## 到达令若本身就是离图落位（进 RVGK 盒、进死人堆），返回通道名；否则空串。
static func off_map_kind(order: Dictionary) -> String:
	var operation: Dictionary = order.get("operation", {})
	var op_kind := str(operation.get("kind", ""))
	if op_kind == DEAD_PILE:
		return DEAD_PILE
	if op_kind != "arrival":
		return ""
	var kind := str(operation.get("channel", {}).get("kind", ""))
	return kind if OFF_MAP.has(kind) else ""


## 掷骰到达的骰子区间；不是这类订单时返回空表。落在区间内才来，区间外本回合不到。
static func variable_roll(order: Dictionary) -> Dictionary:
	var operation: Dictionary = order.get("operation", {})
	if str(operation.get("kind", "")) != "arrival":
		return {}
	var channel: Dictionary = operation.get("channel", {})
	if str(channel.get("kind", "")) != "variable":
		return {}
	var roll: Variant = channel.get("roll", {})
	return roll if roll is Dictionary else {}


## 掷骰定额到达的参数：die（掷几颗）、subtract（减几）、counter（入册的算子定义）。
static func quantity_spec(order: Dictionary) -> Dictionary:
	var operation: Dictionary = order.get("operation", {})
	if str(operation.get("kind", "")) != "arrival":
		return {}
	var channel: Dictionary = operation.get("channel", {})
	if str(channel.get("kind", "")) != "quantity":
		return {}
	return channel


## 返回 格 → 本单可放入的数量。固定格与 HQ 用 INF；空军基地用剩余活跃容量。
## sites 元素：{kind, side, hex, level?, inTrace?, detrainable?}
## graph 只在 4.1 这类点名地形通道里用（找山城格号、判西侧地图边缘）。
## 掷骰到达的内层通道要按“完整到达令”递归：保留算子类型，空军基地/定额判定才认得出来。
static func _arrival_order(order: Dictionary, inner: Variant) -> Dictionary:
	var wrapped := {"operation": {"kind": "arrival", "channel": inner}}
	for key: String in ["counterKind", "definition", "ref", "side"]:
		if order.has(key):
			wrapped[key] = order[key]
	return wrapped


static func candidates(order: Dictionary, side: String, sites: Array, enemy_hexes: Dictionary,
		active_at: Dictionary, available: Dictionary, graph: Dictionary = {}) -> Dictionary:
	var result := {}
	if not supports(order):
		return result
	var operation: Dictionary = order.get("operation", {})
	var channel: Dictionary = operation.get("channel", {})
	var channel_kind := str(channel.get("kind", ""))
	if channel_kind == "lvov-west-edge":
		return _west_edge_candidates(channel, enemy_hexes, available, graph)
	if channel_kind == "east-edge-row":
		return _east_edge_row_candidates(channel, enemy_hexes, available, graph)
	## 掷骰到达：掷骰只决定“来没来”，落点按内层通道判（TTW 轴心到达表 Variable 行）。
	## 掷骰到达：掷骰只决定“来没来”，落点按内层通道判（TTW 轴心到达表 Variable 行）。
	## 递归时要还原成完整的到达令形状（operation.kind + operation.channel），否则 supports 认不出通道。
	if channel_kind == "variable":
		var inner: Variant = channel.get("channel", {})
		if inner is Dictionary and not (inner as Dictionary).is_empty():
			return candidates(_arrival_order(order, inner), side, sites, enemy_hexes,
				active_at, available, graph)
		return result
	## 掷骰定额到达（如 “roll one die and subtract one” 的装备标记）：落点同样看内层通道。
	if channel_kind == "quantity":
		var inner_qty: Variant = channel.get("channel", {})
		if inner_qty is Dictionary and not (inner_qty as Dictionary).is_empty():
			return candidates(_arrival_order(order, inner_qty), side, sites, enemy_hexes,
				active_at, available, graph)
		return result
	if channel_kind == "fixed-hex" or channel_kind == "city":
		return _hex_list_candidates(channel, enemy_hexes, available, graph)
	var panels := _panels(channel)
	var aircraft := str(order.get("counterKind", "")) == "aircraft"
	if channel_kind == "airbase" and aircraft:
		for raw: Variant in sites:
			if not raw is Dictionary:
				continue
			var site: Dictionary = raw
			var hex := str(site.get("hex", ""))
			if str(site.get("side", "")) != side or str(site.get("kind", "")) != "airbase":
				continue
			if not available.is_empty() and not available.has(hex):
				continue
			if enemy_hexes.has(hex) or site.get("inTrace") != true:
				continue
			var level := int(site.get("level", 0))
			if level < 0 or level > 3:
				continue
			var limit := 4 + level - int(active_at.get(hex, 0))
			if limit > 0:
				result[hex] = limit
		return result
	if aircraft:
		return result
	for raw: Variant in sites:
		if not raw is Dictionary:
			continue
		var site: Dictionary = raw
		var hex := str(site.get("hex", ""))
		if str(site.get("side", "")) != side or (not available.is_empty() and not available.has(hex)):
			continue
		if enemy_hexes.has(hex) or not _panel_ok(panels, hex):
			continue
		var kind := str(site.get("kind", ""))
		if channel_kind == "front-hq" and side == "soviet" and kind == "front-hq":
			result[hex] = INF
		elif channel_kind == "army-or-army-group-hq" and side == "axis" \
				and (kind == "army-hq" or kind == "army-group-hq") and site.get("detrainable") == true:
			result[hex] = INF
		elif channel_kind == "army-hq" and side == "axis" \
				and kind == "army-hq" and site.get("detrainable") == true:
			result[hex] = INF
	return result


## 剧本表把“匈牙利单位在 A/B 图”这类限定写在到达通道上；panels 是允许的图字母集合。
static func _panels(channel: Dictionary) -> Array:
	var raw: Variant = channel.get("panels", "")
	if raw is Array:
		return raw
	var letters := []
	for index in range(str(raw).length()):
		letters.append(str(raw)[index])
	return letters


static func _panel_ok(panels: Array, hex: String) -> bool:
	if panels.is_empty():
		return true
	var parts := hex.split(".")
	return parts.size() == 2 and panels.has(_map_of(parts[0]))


## 指定格（可给一格或一列）与点名城市（一座城可以有多个格）。
static func _hex_list_candidates(channel: Dictionary, enemy_hexes: Dictionary, available: Dictionary,
		graph: Dictionary) -> Dictionary:
	var result := {}
	for hex: String in _channel_hexes(channel, graph):
		if hex == "" or enemy_hexes.has(hex) or (not available.is_empty() and not available.has(hex)):
			continue
		result[hex] = INF
	return result


static func _channel_hexes(channel: Dictionary, graph: Dictionary) -> Array:
	if str(channel.get("kind", "")) == "city":
		var name := str(channel.get("name", channel.get("city", ""))).to_lower()
		var city_hexes := []
		for hex: String in graph.get("cities", {}):
			var city: Variant = graph.cities[hex]
			if city is Dictionary and str((city as Dictionary).get("name", "")).to_lower() == name:
				city_hexes.append(hex)
		return city_hexes
	var hexes: Variant = channel.get("hexes", [])
	if hexes is Array and not (hexes as Array).is_empty():
		return hexes
	var single := str(channel.get("hex", ""))
	return [single] if single != "" else []


## §13.6b：有一作的苏军进场口写作"A 图东缘的道路或铁路格，或 xx.25 行在战线以东"。
## 道路/铁路取图上的边属性（road/rail）；"前线以东"不再另做判定——13.6b 本来允许在敌方
## ZOC 内进场，通行与补给都由 ZOC 与轨距自行判定，不需要额外的"控制"概念。
## 通道参数：row（默认 25）/ rows（多行）。
static func _east_edge_row_candidates(channel: Dictionary, enemy_hexes: Dictionary, available: Dictionary,
		graph: Dictionary) -> Dictionary:
	var result := {}
	var panels := _panels(channel)
	var rail_or_road := _road_rail_hexes(graph.get("edges", {}))
	if rail_or_road.is_empty():
		return result
	var rows := _channel_rows(channel)
	var east := _east_edge(graph.get("neighbors", {}))
	var pool := east.duplicate()
	for hex: String in graph.get("neighbors", {}):
		var parts := hex.split(".")
		if parts.size() != 2 or not rows.has(int(parts[1])):
			continue
		pool.append(hex)
	for raw: Variant in pool:
		var hex := str(raw)
		if not rail_or_road.has(hex):
			continue
		if enemy_hexes.has(hex) or (not available.is_empty() and not available.has(hex)):
			continue
		if not _panel_ok(panels, hex):
			continue
		result[hex] = INF
	return result


static func _channel_rows(channel: Dictionary) -> Dictionary:
	var rows := {}
	var many: Variant = channel.get("rows", null)
	if many is Array:
		for raw: Variant in many:
			rows[int(raw)] = true
	var single: Variant = channel.get("row", null)
	if single != null:
		rows[int(single)] = true
	if rows.is_empty():
		rows[25] = true
	return rows


## 东侧地图边缘：该图最东一列（同图没有东邻）。
static func _east_edge(neighbors: Dictionary) -> Array:
	var edges := []
	for hex: String in neighbors:
		var parts := hex.split(".")
		if parts.size() != 2:
			continue
		var col := _column(parts[0])
		var row := int(parts[1])
		var east := "%s%d.%d" % [_map_of(parts[0]), col + 1, row]
		if not neighbors.has(east):
			edges.append(hex)
	return edges


## 带道路或铁路的格：边上只要有 road / rail 属性，两端都算。
static func _road_rail_hexes(edges: Dictionary) -> Dictionary:
	var result := {}
	for key: String in edges:
		var value: Variant = edges[key]
		if not value is Dictionary:
			continue
		var edge: Dictionary = value
		if not (edge.has("road") or edge.has("rail")):
			continue
		for part: Variant in key.split("|"):
			var hex := str(part)
			if hex != "":
				result[hex] = true
	return result


## TTW 4.1：58 装甲军一行“在 Lvov 或在 Lvov 以西地图边缘 10 格内进场”。
## 城市按名字认格号；西侧边缘不靠约定列号，取“该图最西一列”（无同图西邻）。
static func _west_edge_candidates(channel: Dictionary, enemy_hexes: Dictionary, available: Dictionary,
		graph: Dictionary) -> Dictionary:
	var result := {}
	var radius := int(channel.get("radius", 10))
	var anchor := _named_hex(graph, LVOV_ALIASES)
	if anchor == "":
		return result
	var neighbor := {}
	for hex: String in graph.get("neighbors", {}):
		neighbor[hex] = true
	if not neighbor.has(anchor):
		return result
	var edges := _west_edge(graph.get("neighbors", {}))
	for hex: String in edges:
		if enemy_hexes.has(hex) or (not available.is_empty() and not available.has(hex)):
			continue
		if _distance(graph.get("neighbors", {}), anchor, hex) <= radius:
			result[hex] = INF
	return result


## 城市表按名字找格号；名字大小写与重音写法都算命中。
static func _named_hex(graph: Dictionary, aliases: Array) -> String:
	var cities: Dictionary = graph.get("cities", {})
	for hex: String in cities:
		var city: Variant = cities[hex]
		if not city is Dictionary:
			continue
		var name := str((city as Dictionary).get("name", "")).to_lower()
		if aliases.has(name):
			return hex
	return ""


static func _west_edge(neighbors: Dictionary) -> Array:
	var edges := []
	for hex: String in neighbors:
		var parts := hex.split(".")
		if parts.size() != 2:
			continue
		var col := _column(parts[0])
		var row := int(parts[1])
		var west := "%s%d.%d" % [_map_of(parts[0]), col - 1, row]
		if col > 0 and not neighbors.has(west):
			edges.append(hex)
	return edges


## 格号形如 A1.30 / A62.19：点号前是“图字母 + 列号”，点号后是行号。
static func _map_of(column_token: String) -> String:
	var index := 0
	while index < column_token.length() and not column_token[index].is_valid_int():
		index += 1
	return column_token.substr(0, index)


static func _column(column_token: String) -> int:
	var prefix := _map_of(column_token)
	return int(column_token.substr(prefix.length()))


## 六角距离用图上的最短路；同一张图内用邻居广度优先即可（边数上限由半径截断）。
static func _distance(neighbors: Dictionary, from_hex: String, to_hex: String) -> int:
	if from_hex == to_hex:
		return 0
	var seen := {from_hex: 0}
	var frontier := [from_hex]
	var depth := 0
	while not frontier.is_empty() and depth < 64:
		depth += 1
		var next := []
		for hex: String in frontier:
			for raw: Variant in (neighbors.get(hex, []) as Array):
				var neighbor_hex := str(raw)
				if seen.has(neighbor_hex):
					continue
				if neighbor_hex == to_hex:
					return depth
				seen[neighbor_hex] = depth
				next.append(neighbor_hex)
		frontier = next
	return 64
