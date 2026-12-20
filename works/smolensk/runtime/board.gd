extends RefCounted

const MapData := preload("res://works/smolensk/data/map_data.gd")
const MapRules := preload("res://works/smolensk/rules/map_rules.gd")
const GroundTerrain := preload("res://scripts/rules/series/ground_terrain.gd")
const SupplyNetwork := preload("res://scripts/rules/series/supply_network.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")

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
	var candidates: Array = []
	if crossing.get("river") == null or crossing.get("bridge", false):
		match crossing.get("road", ""):
			"secondary": candidates.append(_mp("Secondary Road", mobility))
			"track": candidates.append(_mp("Track", mobility))
		if crossing.get("rail", false):
			candidates.append(_mp("Railroad", mobility))
	var ground: Array = []
	var terrain: Dictionary = cells[b]
	for name: String in terrain.terrainsPresent:
		if features[name].mp[mobility].kind != "otherTerrain":
			ground.append(_mp(name, mobility))
	var side_cost: Variant = 0
	if not crossing.get("bridge", false) and crossing.has("river"):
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
	var result := {}
	for unit: Dictionary in state.units.values():
		if unit.side == side and unit.get("combat", false) and unit.hex != "":
			result[unit.hex] = true
	return result


func supply_network(state: Dictionary, side: String) -> RefCounted:
	var raw_zoc := Zoc.enemy_zoc(state.units, side, neighbors)
	var enemies := combat_hexes(state, PhaseOrder.other_side(side))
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
	var sources: Array = []
	for raw: String in supply_sources.get(side + "Live", []):
		var hex := MapData.normalize_hex(raw)
		if is_source(hex, side):
			sources.append(hex)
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
	return SupplyNetwork.new({"hasHex": func(hex: String) -> bool: return cells.has(hex), "neighbors": neighbors_of, "traceCost": cost,
		"detrainable": func(hex: String) -> bool: return cells[hex].has("city"),
		"railCanTrace": func(a: String, b: String) -> bool:
			var edge := edge_of(a, b)
			if not edge.get("rail", false):
				return false
			var edge_gauge: String = str(edge.get("gauge", "broad"))
			if converted.has(MapData.edge_key(a, b)):
				edge_gauge = "standard"
			return edge_gauge == gauge},
		{"sources": sources, "controlled": controlled, "enemyCombat": enemies.keys(),
		 "unnegatedEnemyZoc": Zoc.unnegated(raw_zoc, combat_hexes(state, side)), "headquarters": hqs,
		 "extenders": extenders})


func distance(a: String, b: String) -> int:
	var first := MapData.normalize_hex(a).split(".")
	var last := MapData.normalize_hex(b).split(".")
	if first.size() != 2 or last.size() != 2:
		return 999
	var af := {"col": int(first[0]), "row": int(first[1])}
	var bf := {"col": int(last[0]), "row": int(last[1])}
	var q := int(af.col) - int(bf.col)
	var r := int(af.row) - floori(float(af.col - 1) / 2.0) - int(bf.row) + floori(float(bf.col - 1) / 2.0)
	return maxi(absi(q), maxi(absi(r), absi(q + r)))
