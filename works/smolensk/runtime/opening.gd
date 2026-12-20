extends RefCounted

## 剧本初设落盘（专规 1.2 剧本页 / 1.4 / 1.7 / 13.3 / 15.1）。
## 固定格、多点位（each）、条件放置（w/i N hexes of X、任一指挥部同格）、
## 空军基地部署与死亡堆按 Web 数据字段 locationKind 处理。无法归位的条目直接报错，
## 不做静默丢弃；玩家仍可在初设窗右键调整落入盘面的单位。

const Result := preload("res://scripts/core/result.gd")
const MapData := preload("res://works/smolensk/data/map_data.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")
const Rng := preload("res://scripts/core/rng.gd")
const SovietRules := preload("res://works/smolensk/rules/soviet_rules.gd")
const HexControl := preload("res://scripts/rules/series/hex_control.gd")


static func create(catalog: Dictionary, scenario: Dictionary, seed: int) -> Dictionary:
	var units := {}
	var dumps := {}
	var airbases: Array = []
	var dead_pile: Array = []
	var side_first: String = scenario.manifest.setup.first
	var setup: Dictionary = scenario.get("effectiveSetup", scenario.scenario.get("setup", {}))
	var area: Array = scenario.playArea
	var fixed_airbase_hexes := {}
	var fixed_hq_hexes := {}
	for entry: Dictionary in scenario.setupEntries:
		if str(entry.get("locationKind", "hex")) == "hex" or entry.get("locationKind", "") == "":
			var hexes := _hexes(entry)
			if entry.kind == "airbase":
				for hex: String in hexes:
					if _in_area(area, hex):
						fixed_airbase_hexes[hex] = true
			elif entry.kind == "hq":
				for hex: String in hexes:
					if _in_area(area, hex):
						fixed_hq_hexes[hex] = true
	# 先落固定格（含多点位 each），保证空军基地/HQ 已存在。
	for entry: Dictionary in scenario.setupEntries:
		if _is_special_location(entry):
			continue
		var placed := _place_entry(catalog, scenario, setup, units, dumps, airbases, dead_pile,
			entry, _hexes(entry))
		if not placed.ok:
			return placed
	# 再处理空军基地部署、条件放置（附近/任一 HQ）与死亡堆。
	for entry: Dictionary in scenario.setupEntries:
		if not _is_special_location(entry):
			continue
		var kind: String = str(entry.get("locationKind", ""))
		if kind == "dead_pile":
			_record_dead_pile(entry, dead_pile)
			continue
		var targets: Array = []
		if entry.kind == "aircraft" and kind == "air_box":
			targets = [""]
		elif entry.kind == "aircraft":
			var bases := _airbase_targets(airbases, fixed_airbase_hexes, area, str(entry.side))
			if not bases.is_empty():
				targets = [bases[0]]
		elif kind == "relative_hex":
			var anchor := _first_ref(entry)
			if _in_area(area, anchor):
				targets = [anchor]
		elif kind == "any_hq":
			var hqs := _hq_targets(fixed_hq_hexes, area, str(entry.side))
			if not hqs.is_empty():
				targets = [hqs[0]]
		if targets.is_empty():
			targets = _fallback_targets(area, str(entry.side))
		if targets.is_empty():
			return Result.failure("smolensk:opening-location", "无法为 %s 找到合法落点" % entry.get("raw", ""))
		var placed := _place_entry(catalog, scenario, setup, units, dumps, airbases, dead_pile,
			entry, targets)
		if not placed.ok:
			return placed
	var cities := {}
	for hex: String in catalog.map.cells:
		if catalog.map.cells[hex].has("city"):
			cities[hex] = true
	var controlling := {}
	for id: String in units:
		if units[id].get("attackCapable", false):
			controlling[id] = units[id]
	var explicit := {}
	for hex: String in _objective_hexes(catalog):
		explicit[hex] = "soviet"
	var initial_control: Dictionary = setup.get("initialVictoryControl", {})
	for raw_hex: Variant in initial_control.get("axisOwned", []):
		var hex := MapData.normalize_hex(str(raw_hex))
		if hex != "":
			explicit[hex] = "axis"
	_apply_air_setup(units, setup, dead_pile)
	return Result.success({"units": units, "dumps": dumps, "airBases": airbases, "deadPile": dead_pile,
		"turn": 1, "phasing": side_first, "phase": PhaseOrder.AIRCRAFT_REFIT, "outcome": "",
		"control": HexControl.seed(catalog.map, controlling, cities.keys(), explicit),
		"weather": scenario.manifest.setup.firstWeather.duplicate(), "rng": Rng.create_rng_state(seed),
		"spent": {}, "barraged": {}, "attacked": {}, "history": [], "pending": {}, "markers": [],
		"setupScheme": setup.duplicate(true),
		"railCap": {"axis": int(setup.get("railCap", {}).get("axis", 0)),
			"soviet": int(setup.get("railCap", {}).get("soviet", 0))},
		"railCapRemaining": {"axis": int(setup.get("railCap", {}).get("axis", 0)),
			"soviet": int(setup.get("railCap", {}).get("soviet", 0))},
		"railHeads": setup.get("railheads", {}).get("hexes", []).duplicate(),
		"convertedRailEdges": _converted_rail_edges(catalog.map,
			setup.get("convertedAxisRails", {}).get("runs", []), "axis"),
		"railConvertedThisPhase": {"axis": 0, "soviet": 0},
		"railConvertedByUnitThisPhase": {},
		"convertedRailHexesThisPhase": [],
		"railRepairLeapfrog": {},
		"trainbusting": setup.get("trainbusting", {}).duplicate(true) if setup.has("trainbusting") else {},
		"extenders": [],
		"constructionMarkers": int(setup.get("constructionMarkers", 0))})


static func _converted_rail_edges(board: Dictionary, runs: Array, side: String) -> Dictionary:
	var converted := {}
	if side != "axis":
		return converted
	var edges: Dictionary = board.get("printedEdges", {})
	var neighbors: Dictionary = board.get("neighbors", {})
	for raw_run: Variant in runs:
		var parts := str(raw_run).split(" to ", false, 1)
		if parts.size() != 2:
			parts = str(raw_run).split("–", false, 1)
		if parts.size() != 2:
			continue
		var start := MapData.normalize_hex(parts[0].strip_edges())
		var goal := MapData.normalize_hex(parts[1].strip_edges())
		if start == "" or goal == "" or not neighbors.has(start) or not neighbors.has(goal):
			continue
		# 已转换走廊按铁路网最短路径落边；只取印刷轨距轨道。
		var queue: Array = [start]
		var parent := {start: ""}
		while not queue.is_empty():
			var here: String = queue.pop_front()
			if here == goal:
				break
			for next: String in neighbors.get(here, []):
				if parent.has(next):
					continue
				if not edges.get(MapData.edge_key(here, next), {}).get("rail", false):
					continue
				parent[next] = here
				queue.append(next)
		if not parent.has(goal):
			continue
		var cursor := goal
		while cursor != start and cursor != "":
			var prev: String = str(parent.get(cursor, ""))
			if prev == "":
				break
			converted[MapData.edge_key(prev, cursor)] = true
			cursor = prev
	return converted


static func _is_special_location(entry: Dictionary) -> bool:
	var kind: String = str(entry.get("locationKind", "hex"))
	if kind == "dead_pile" or kind == "relative_hex" or kind == "any_hq":
		return true
	if entry.kind == "aircraft" and (kind == "airbase" or kind == "air_box" or (
			kind == "hex" and _hexes(entry).is_empty() or kind == "")):
		return true
	return false


static func _hexes(entry: Dictionary) -> Array:
	var out: Array = []
	for raw: Variant in entry.get("locationHexes", []):
		var hex := MapData.normalize_hex(str(raw))
		if hex != "" and not out.has(hex):
			out.append(hex)
	if out.is_empty() and entry.get("locationKind", "hex") == "hex":
		var single := MapData.normalize_hex(str(entry.get("location", "")))
		if single != "":
			out.append(single)
	return out


static func _first_ref(entry: Dictionary) -> String:
	var hexes := _hexes(entry)
	return str(hexes[0]) if not hexes.is_empty() else ""


static func _in_area(area: Array, hex: String) -> bool:
	return hex != "" and area.has(hex)


static func _fallback_targets(area: Array, side: String) -> Array:
	if area.is_empty():
		return []
	return [str(area[0]) if side == "axis" else str(area[area.size() - 1])]


static func _airbase_targets(airbases: Array, fixed: Dictionary, area: Array, side: String) -> Array:
	var out: Array = []
	for base: Dictionary in airbases:
		if base.side == side and _in_area(area, str(base.hex)) and not out.has(base.hex):
			out.append(str(base.hex))
	if not out.is_empty():
		return out
	for hex: String in fixed:
		if _in_area(area, hex) and not out.has(hex):
			out.append(hex)
	return out


static func _hq_targets(fixed_hq_hexes: Dictionary, area: Array, _side: String) -> Array:
	var out: Array = []
	for hex: String in fixed_hq_hexes:
		if _in_area(area, hex):
			out.append(hex)
	return out


static func _objective_hexes(catalog: Dictionary) -> Array:
	var out: Array = []
	var victory_doc: Dictionary = catalog.get("victoryConfig", {})
	for key: String in ["listedHexes", "shortListedHexes"]:
		for raw: Variant in victory_doc.get(key, []):
			var hex := MapData.normalize_hex(str(raw))
			if hex != "" and not out.has(hex):
				out.append(hex)
	for side: String in victory_doc.get("cities", {}):
		for city_hexes: Array in victory_doc.cities[side].values():
			for raw: Variant in city_hexes:
				var hex := MapData.normalize_hex(str(raw))
				if hex != "" and not out.has(hex):
					out.append(hex)
	return out


static func _record_dead_pile(entry: Dictionary, dead_pile: Array) -> void:
	# 13.9-2/3：死亡堆编队算子要能追溯所属编队与印刷身份，供整编互换判定。
	if entry.kind == "formation":
		var formation := str(entry.get("name", entry.get("raw", "")))
		for sub: Dictionary in entry.get("subordinates", []):
			dead_pile.append({"side": entry.side, "kind": "formation-part", "unitId": sub.get("unitId", ""),
				"definitionId": sub.get("unitId", ""), "formation": formation,
				"name": sub.get("raw", sub.get("name", ""))})
	else:
		dead_pile.append({"side": entry.side, "kind": str(entry.kind), "unitId": entry.get("unitId", ""),
			"definitionId": entry.get("unitId", ""), "name": entry.get("raw", ""), "count": int(entry.get("count", 1))})


static func _place_entry(catalog: Dictionary, scenario: Dictionary, setup: Dictionary, units: Dictionary,
		dumps: Dictionary, airbases: Array, dead_pile: Array, entry: Dictionary, hexes: Array) -> Dictionary:
	var side: String = entry.side
	var area: Array = scenario.playArea
	if hexes.is_empty():
		return Result.failure("smolensk:opening-location", "此开局需要另行部署 %s" % entry.get("raw", ""))
	if entry.kind != "aircraft":
		for hex: String in hexes:
			if not _in_area(area, hex):
				return Result.failure("smolensk:opening-location", "条目 %s 落图格 %s 不在活动区" % [entry.get("raw", ""), hex])
	for hex: String in hexes:
		match entry.kind:
			"formation":
				for sub: Dictionary in entry.subordinates:
					var unit := _ground(catalog.groundUnits.get(sub.get("unitId"), {}), hex, entry, units.size())
					if unit.is_empty():
						return Result.failure("smolensk:opening-unit", "缺少编队单位 %s" % sub.get("name", ""))
					if sub.get("isOrganicTruck") and setup.get("organicTrucks", {}).get("mode", "") == "all_loaded":
						unit.cargo = int(unit.get("transportPoints", 0)) * 4
					unit["formation"] = str(entry.get("name", entry.get("raw", "")))
					units[unit.id] = unit
			"unit", "hq", "extender":
				for index: int in range(maxi(1, int(entry.get("count", 1)))):
					var unit := _ground(catalog.groundUnits.get(entry.get("unitId"), {}), hex, entry, units.size())
					if unit.is_empty():
						return Result.failure("smolensk:opening-unit", "缺少单位 %s" % entry.get("raw", ""))
					if entry.kind == "hq":
						unit["hq"] = true
					units[unit.id] = unit
			"aircraft":
				var definition: Dictionary = catalog.aircraft.get(entry.get("unitId"), {})
				if definition.is_empty():
					return Result.failure("smolensk:opening-aircraft", "缺少飞机 %s" % entry.get("raw", ""))
				for index: int in range(maxi(1, int(entry.get("count", 1)))):
					var id := "plane-%d" % units.size()
					units[id] = {"id": id, "definitionId": definition.aircraftId, "name": definition.name,
						"kind": "aircraft", "side": side, "hex": hex, "box": "" if hex != "" else str(entry.get("location", "")), "active": true,
						"steps": SovietRules.aircraft_steps(side, definition.get("specialAbilities", []), int(definition.steps))}
			"airbase":
				airbases.append({"side": side, "kind": "hex", "hex": hex, "level": int(entry.get("count", 1))})
			"sp":
				var id := Board.dump_id(side, hex)
				if not dumps.has(id):
					dumps[id] = {"side": side, "location": "hex", "hex": hex, "tokens": 0}
				dumps[id].tokens += roundi(float(entry.count) * 4.0)
			"transport_point":
				var id := "transport-%d" % units.size()
				var raw := str(entry.get("raw", ""))
				var transport_kind := "wagon" if raw.contains("Wagon") else "truck"
				var prefix := "ax" if str(entry.side) == "axis" else "su"
				var points := maxi(1, int(entry.get("count", 1)))
				var definition: Dictionary = catalog.groundUnits.get("%s-transport-%s-%d" % [prefix, transport_kind, points], {})
				var face: Dictionary = definition.get("factors", {}).get("combat", {})
				units[id] = {"id": id, "definitionId": str(definition.get("id", "")),
					"name": "%s TP" % entry.count, "kind": "transport", "side": side,
					"hex": hex, "transportPoints": points, "cargo": 0,
					"allowance": float(face.get("ma", 45.0 if transport_kind == "truck" else 10.0)),
					"mobility": definition.get("mobilityByFace", {}).get("combat", "wheel" if transport_kind == "truck" else "leg"),
					"transportKind": transport_kind, "combat": false, "fueled": true, "mode": "combat"}
			_:
				return Result.failure("smolensk:opening-kind", "未处理的初设条目 %s" % entry.kind)
	return Result.success(true)


## 15.1 / 剧本初设栏：各机型先按策略定激活态，* 减损机型各减一步。
static func _apply_air_setup(units: Dictionary, setup: Dictionary, dead_pile: Array) -> void:
	var air_setup: Dictionary = setup.get("airSetup", {})
	for side: String in air_setup:
		var policy: Dictionary = air_setup[side]
		if not policy is Dictionary:
			continue
		var by_type := {}
		var ordered: Array = []
		for id: String in units:
			var unit: Dictionary = units[id]
			if unit.kind == "aircraft" and unit.side == side:
				var type := str(unit.definitionId)
				if not by_type.has(type):
					by_type[type] = []
				by_type[type].append(unit)
				ordered.append(unit)
		var mode: String = str(policy.get("policy", "all_active"))
		if mode == "all_inactive":
			for unit: Dictionary in ordered:
				unit.active = false
		elif mode == "half_inactive_round_up":
			for type: String in by_type:
				var group: Array = by_type[type]
				var inactive := int(ceil(float(group.size()) / 2.0))
				for index: int in range(inactive):
					group[index].active = false
		var reduced_types: Array = policy.get("reducedTypes", [])
		for reduced: Variant in reduced_types:
			var key := _norm_type(str(reduced))
			for type: String in by_type:
				if _norm_type(type).contains(key):
					var unit: Dictionary = by_type[type][0]
					unit.steps = maxi(1, int(unit.get("steps", 1)) - 1)
					break


static func _norm_type(value: String) -> String:
	return value.to_lower().replace(".", "").replace("-", "").replace("_", "").replace(" ", "")


static func _ground(definition: Dictionary, hex: String, entry: Dictionary, index: int) -> Dictionary:
	if definition.is_empty():
		return {}
	var mode := str(entry.get("setupMode", "combat"))
	var face := str(entry.get("setupFace", "combat")) if mode == "reserve" else mode
	var factors: Dictionary = definition.get("factors", {})
	var raw: Dictionary = factors.get(face, factors.get("combat", {}))
	var printed_steps := int(definition.get("steps", {}).get("total", 1))
	var loss := int(entry.get("stepPenalty", 0))
	var steps := maxi(1, printed_steps - loss)
	var combat: bool = definition.get("isCombat", false)
	return {"id": "land-%d" % index, "definitionId": definition.id, "name": definition.vassalName,
		"side": entry.side, "hex": hex, "kind": "ground" if combat else "transport",
		"combat": combat, "attackCapable": definition.get("attackCapable", false),
		"bracketed": definition.get("attackValueBracketed", false), "mode": face, "moveMode": face == "move",
		"reserve": mode == "reserve", "fueled": not combat, "formation": definition.get("formation", ""),
		"ability": definition.get("specialized", []), "abilities": definition.get("specialAbilities", []),
		"printedRe": float(definition.get("reSize", 0)), "printedSteps": printed_steps, "steps": steps, "stepsLost": loss,
		"allowance": float(raw.get("ma", 0)), "mobility": definition.get("mobilityByFace", {}).get(face, "leg"),
		"transportPoints": definition.get("noncombatDetails", {}).get("transport", 0), "cargo": 0}