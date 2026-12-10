extends RefCounted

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
	var side_first: String = scenario.manifest.setup.first
	for entry: Dictionary in scenario.setupEntries:
		var hex := MapData.normalize_hex(str(entry.get("location", "")))
		var side: String = entry.side
		if entry.kind != "aircraft" and (hex == "" or not scenario.playArea.has(hex)):
			return Result.failure("smolensk:opening-location", "此开局需要另行部署 %s" % entry.get("raw", ""))
		match entry.kind:
			"formation":
				for sub: Dictionary in entry.subordinates:
					var unit := _ground(catalog.groundUnits.get(sub.get("unitId"), {}), hex, entry, units.size())
					if unit.is_empty():
						return Result.failure("smolensk:opening-unit", "缺少编队单位 %s" % sub.get("name", ""))
					if sub.get("isOrganicTruck") and scenario.scenario.setup.organicTrucks.mode == "all_loaded":
						unit.cargo = int(unit.get("transportPoints", 0)) * 4
					units[unit.id] = unit
			"unit", "hq":
				for index: int in range(int(entry.count)):
					var unit := _ground(catalog.groundUnits.get(entry.get("unitId"), {}), hex, entry, units.size())
					if unit.is_empty():
						return Result.failure("smolensk:opening-unit", "缺少单位 %s" % entry.get("raw", ""))
					units[unit.id] = unit
			"aircraft":
				var definition: Dictionary = catalog.aircraft.get(entry.get("unitId"), {})
				if definition.is_empty():
					return Result.failure("smolensk:opening-aircraft", "缺少飞机 %s" % entry.get("raw", ""))
				for index: int in range(int(entry.count)):
					var id := "plane-%d" % units.size()
					units[id] = {"id": id, "definitionId": definition.aircraftId, "name": definition.name, "kind": "aircraft",
						"side": side, "hex": hex, "box": entry.get("location", ""), "active": true,
						"steps": SovietRules.aircraft_steps(side, definition.get("specialAbilities", []), int(definition.steps))}
			"airbase":
				airbases.append({"side": side, "kind": "hex", "hex": hex, "level": entry.count})
			"sp":
				var id := Board.dump_id(side, hex)
				if not dumps.has(id):
					dumps[id] = {"side": side, "location": "hex", "hex": hex, "tokens": 0}
				dumps[id].tokens += roundi(float(entry.count) * 4.0)
			"transport_point":
				var id := "transport-%d" % units.size()
				units[id] = {"id": id, "name": "%s TP" % entry.count, "kind": "transport", "side": side,
					"hex": hex, "transportPoints": entry.count, "cargo": 0, "allowance": 45.0,
					"mobility": "wheel", "combat": false, "fueled": true, "mode": "move"}
			_:
				return Result.failure("smolensk:opening-kind", "未处理的初设条目 %s" % entry.kind)
	var cities := {}
	for hex: String in catalog.map.cells:
		if catalog.map.cells[hex].has("city"):
			cities[hex] = true
	var controlling := {}
	for id: String in units:
		if units[id].get("attackCapable", false):
			controlling[id] = units[id]
	return Result.success({"units": units, "dumps": dumps, "airBases": airbases, "turn": 1,
		"phasing": side_first, "phase": PhaseOrder.AIRCRAFT_REFIT, "outcome": "",
		"control": HexControl.seed(catalog.map, controlling, cities.keys(), {}),
		"weather": scenario.manifest.setup.firstWeather.duplicate(), "rng": Rng.create_rng_state(seed),
		"spent": {}, "attacked": {}, "history": [], "pending": {}})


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
