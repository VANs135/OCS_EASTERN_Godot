extends RefCounted

const MapData := preload("res://works/smolensk/data/map_data.gd")
const MapRules := preload("res://works/smolensk/rules/map_rules.gd")
const GroundTerrain := preload("res://scripts/rules/series/ground_terrain.gd")
const ActionSupport := preload("res://scripts/rules/series/actions/action_support.gd")
const SupplyNetworkActions := preload("res://scripts/rules/series/actions/supply_network_actions.gd")
const BoardContract := preload("res://scripts/rules/series/contracts/board.gd")

var cells: Dictionary
var neighbors: Dictionary
var edges: Dictionary
var forts: Dictionary
var area := {}
var features := {}
var supply_sources: Dictionary
var date: String
var rules: Dictionary
var definitions: Dictionary
var construction_bridges := {}


func _init(catalog: Dictionary, scenario: Dictionary, rules_data: Dictionary) -> void:
	cells = catalog.map.cells
	neighbors = catalog.map.neighbors
	edges = catalog.map.printedEdges
	forts = catalog.map.printedHedgehogs
	definitions = catalog.groundUnits
	for hex: String in scenario.playArea:
		area[hex] = true
	for row: Dictionary in catalog.documents.terrainChart.tec.features:
		features[row.feature] = row
	supply_sources = scenario.scenario.supplySources
	date = scenario.turnDates[0]
	rules = rules_data


func edge_of(a: String, b: String) -> Dictionary:
	return edges.get(MapData.edge_key(a, b), {})


func cost(a: String, b: String, mobility: String) -> Variant:
	var crossing := edge_of(a, b)
	var marker_bridge: bool = crossing.has("river") \
		and (construction_bridges.has(a) or construction_bridges.has(b))
	var bridged: bool = crossing.get("bridge", false) == true or marker_bridge
	var candidates: Array = []
	if crossing.get("river") == null or bridged:
		match crossing.get("road", ""):
			"secondary": candidates.append(_mp("Secondary Road", mobility))
			"track": candidates.append(_mp("Track", mobility))
		if crossing.get("rail", false):
			candidates.append(_mp("Railroad", mobility))
	if marker_bridge and candidates.is_empty():
		candidates.append(_mp("Track", mobility))
	var ground: Array = []
	var terrain: Dictionary = cells[b]
	for name: String in terrain.terrainsPresent:
		if features[name].mp[mobility].kind != "otherTerrain":
			ground.append(_mp(name, mobility))
	var side_cost: Variant = 0
	if not bridged and crossing.has("river"):
		var names := {"minor": "Minor River", "major": "Major River", "lake": "Lake/Blocked"}
		side_cost = _mp(names[crossing.river], mobility)
	return GroundTerrain.select_cost(GroundTerrain.most_expensive(ground), side_cost, candidates)


func _mp(feature: String, mobility: String) -> Variant:
	var value: Dictionary = features[feature].mp[mobility]
	match value.kind:
		"fixed", "delta": return value.value
		"all": return "all"
	return null


func neighbors_of(hex: String) -> Array:
	return neighbors.get(hex, [])


func source_hexes(side: String) -> Array:
	var sources: Array = []
	for raw: String in supply_sources.get(side + "Live", []):
		var hex := MapData.normalize_hex(raw)
		if is_source(hex, side):
			sources.append(hex)
	return sources


func active_source_hexes(state: Dictionary, side: String) -> Array:
	var network := supply_network(state, side)
	return source_hexes(side).filter(func(hex: String) -> bool:
		return area.has(hex) and network.has_connected_rail(hex))


func is_source(hex: String, side: String) -> bool:
	var raw: Array = supply_sources.get(side + "Live", [])
	var cell: Dictionary = cells.get(hex, {})
	if cell.is_empty():
		return false
	for source: String in raw:
		if MapData.normalize_hex(source) == hex:
			return MapRules.source_open(rules.map, side, date, {"hex": hex, "column": cell.col,
				"southEdge": not cells.has("%02d.%02d" % [cell.col, cell.row - 1])})
	return false


func combat_hexes(state: Dictionary, side: String) -> Dictionary:
	return ActionSupport.combat_hexes(state, side)


func supply_network(state: Dictionary, side: String) -> RefCounted:
	var hqs: Array = []
	for unit: Dictionary in state.units.values():
		if unit.side != side or unit.hex == "" or unit.get("disorganized", false):
			continue
		var definition: Dictionary = definitions.get(unit.get("definitionId"), {})
		if definition.has("throwRange"):
			var key := "moveFace" if unit.get("moveMode") else "combatFace"
			hqs.append({"id": unit.id, "hex": unit.hex, "throwRange": definition.throwRange[key],
				"mobility": "wheel"})
	var controlled: Array = []
	for hex: String in state.control:
		if state.control[hex] == side:
			controlled.append(hex)
	var sources := source_hexes(side)
	var extenders: Array = []
	var converted: Dictionary = state.get("convertedRailEdges", {})
	for unit: Dictionary in state.units.values():
		if unit.side != side or unit.hex == "" or unit.get("disorganized", false):
			continue
		var definition: Dictionary = definitions.get(unit.get("definitionId"), {})
		if str(definition.get("noncombatKind", "")) == "supply_extender":
			extenders.append({"hex": unit.hex, "range": float(unit.get("allowance", 0)),
				"mobility": unit.get("mobility", "wheel"), "unitId": unit.id})
	for link: Dictionary in state.get("extenders", []):
		if str(link.get("side", "")) in ["", side]:
			extenders.append(link)
	var gauge: String = MapRules.rail_policy(rules.map, side, date).usableGauge
	return SupplyNetworkActions.build({
		"state": state, "side": side, "board": {"neighbors": neighbors},
		"sources": sources, "controlled": controlled, "headquarters": hqs, "extenders": extenders,
		"hasHex": func(hex: String) -> bool: return cells.has(hex),
		"neighborsOf": Callable(self, "neighbors_of"),
		"traceCost": Callable(self, "cost"),
		"detrainable": func(hex: String) -> bool: return cells[hex].has("city"),
		"railCanTrace": func(a: String, b: String) -> bool:
			var edge := edge_of(a, b)
			if not edge.get("rail", false):
				return false
			var edge_gauge: String = str(edge.get("gauge", "broad"))
			if converted.has(MapData.edge_key(a, b)):
				edge_gauge = "standard"
			return edge_gauge == gauge,
	})


func distance(a: String, b: String) -> int:
	return BoardContract.distance(MapData.normalize_hex(a), MapData.normalize_hex(b))
