extends RefCounted

## TTW/OCS supply position (src/match/scorpion-supply-position.ts). Produces the facts the supply
## trace consumes: sources, controlled hexes, enemy combat hexes, unnegated enemy ZOC, detrainable
## facilities, headquarters, extenders and the printed rail gauge.
## The trace itself (packages/series/supply-network) is not ported yet.
## ZOC 判定属于通规（scripts/rules/series/zoc.gd），本文件只把盘面事实接过去。

const Modes := preload("res://scripts/rules/series/modes.gd")
const SeriesZoc := preload("res://scripts/rules/series/zoc.gd")
const SupplyTrace := preload("res://works/third-winter/rules/supply_trace.gd")


## OCS v4.3 §4.5a — 委托通规 ZOC 投射判定。
static func projects_zoc(unit: Dictionary) -> bool:
	return SeriesZoc.projects_zoc(unit)


static func enemy_zoc(units: Dictionary, side: String, data: Dictionary) -> Array:
	return SeriesZoc.enemy_zoc(units, side, data.view.mapGraph.neighbors)


## Mirrors scorpionSupplyPosition; returns sets as sorted arrays so the oracle diff is order-free.
static func position(units: Dictionary, rail_control: Dictionary, side: String, data: Dictionary) -> Dictionary:
	var friendly := []
	var enemy_combat := {}
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if unit.get("combat") != true:
			continue
		# TTW 3.5：开局在 RVGK 盒里的单位没有格号，不落在盘面上，也不投射 ZOC。
		if str(unit.get("hex", "")) == "":
			continue
		if unit.get("side") == side:
			friendly.append({"id": unit_id, "unit": unit})
		else:
			enemy_combat[unit.hex] = true
	var anchors := {}
	for row: Dictionary in friendly:
		anchors[row.unit.hex] = true
	var raw_zoc := enemy_zoc(units, side, data)
	# §4.5a-B/D — 轮式和铁路 trace 会被友方战斗单位所在格切断。
	var unnegated := SeriesZoc.unnegated(raw_zoc, anchors)
	var headquarters := []
	for row: Dictionary in friendly:
		var hq: Variant = row.unit.get("headquarters")
		if hq is Dictionary:
			# The trace needs the printed throw profile, so the whole counter block is carried
			# through with the id and hex, exactly like `{ id, hex, ...unit.headquarters }`.
			var facts: Dictionary = hq.duplicate()
			facts["id"] = row.id
			facts["hex"] = row.unit.hex
			facts["kessel"] = hq.get("kessel") == true
			headquarters.append(facts)
	var extenders := []
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if unit.get("side") != side or unit.get("extender") == null:
			continue
		if str(unit.get("hex", "")) == "":
			continue
		extenders.append({"hex": unit.hex, "range": unit.extender.range, "mobility": unit.get("mobility")})
	var detrainable := {}
	for row: Dictionary in friendly:
		var hq: Variant = row.unit.get("headquarters")
		if not hq is Dictionary or hq.get("kessel") == true:
			continue
		if row.unit.get("moveMode") == true or Modes.has_reserve_marker(row.unit):
			continue
		for near: String in data.view.mapGraph.neighbors.get(row.unit.hex, []):
			var edge: Dictionary = data.view.mapGraph.edges.get(_edge_key(row.unit.hex, near), {})
			if edge.get("rail") != null:
				detrainable[row.unit.hex] = true
				break
	var sites := {}
	for hex: String in data.deployment.controlSites:
		sites[hex] = true
	var occupied := {}
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if unit.get("combat") != true:
			continue
		if str(unit.get("hex", "")) == "":
			continue
		occupied[unit.hex] = unit.side
	var controlled := {}
	var sources := {}
	for hex: String in data.view.mapGraph.neighbors:
		if enemy_combat.has(hex):
			continue
		if _controller(hex, sites, rail_control, occupied, data.deployment.frontControl) != side:
			continue
		controlled[hex] = true
	for hex: String in detrainable:
		if not enemy_combat.has(hex):
			controlled[hex] = true
	var listed: Array = data.view.supplySources.get(side, [])
	var source_order := []
	for hex: String in listed:
		if controlled.has(hex) and not sources.has(hex):
			sources[hex] = true
			source_order.append(hex)
	# Sources keep the printed order: the trace lists options by source insertion order.
	return {"sources": source_order, "controlled": _sorted(controlled),
		"enemyCombat": _sorted(enemy_combat), "enemyZoc": raw_zoc, "unnegatedEnemyZoc": unnegated,
		"detrainableFacilities": _sorted(detrainable), "headquarters": headquarters,
		"extenders": extenders, "weather": str(data.view.firstTurn.ground)}


## OCS 12.6 / TTW 1.2 —— 08 对局与战役层共用同一条 trace 网络（战役层经 campaign_supply.network_for）。
static func trace_network(state: Dictionary, side: String, data: Dictionary) -> RefCounted:
	var board := position(state.get("units", {}), state.get("railControl", {}), side, data)
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var weather := str(board.get("weather", "dry"))
	# 当前盘面天气优先于印刷的首回合天气。
	var turn_weather: Variant = state.get("turn", {}).get("weather", {})
	if turn_weather is Dictionary:
		weather = str((turn_weather as Dictionary).get("ground", weather))
	return SupplyTrace.network_for(data, graph, board, side, weather)


## Only printed control sites carry a controller: rail control, then the occupying combat counter,
## then the opening front (src/match/scorpion-hex-control.ts).
static func _controller(hex: String, sites: Dictionary, rail_control: Dictionary, occupied: Dictionary,
		front: Dictionary) -> String:
	if not sites.has(hex):
		return ""
	if rail_control.has(hex):
		return str(rail_control[hex])
	if occupied.has(hex):
		return str(occupied[hex])
	return str(front.get(hex, ""))


static func _edge_key(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]


static func _sorted(dictionary: Dictionary) -> Array:
	var keys: Array = dictionary.keys()
	keys.sort()
	return keys


## OCS v4.3 §4.5a — 委托通规 ZOC 阻断策略。
static func zoc_affects(action: String, raw: bool, negated: bool) -> bool:
	return SeriesZoc.zoc_affects(action, raw, negated)
