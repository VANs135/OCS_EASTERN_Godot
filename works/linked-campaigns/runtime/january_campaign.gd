extends RefCounted

## L3（第三冬—克里米亚 1 月联动层）：06「达摩克利斯之剑」联动开局与回合机。
## 只负责 06 的合并初设状态、回合/到达时序与专属事件；通用天气与各作战斗结算由既有层负责。
const Result := preload("res://scripts/core/result.gd")
const Map := preload("res://works/linked-campaigns/data/board.gd")
const Sword := preload("res://works/linked-campaigns/rules/sword_of_damocles.gd")
const JanuaryVictory := preload("res://works/linked-campaigns/rules/january_victory.gd")

const CAMPAIGN_ID := "ttw-crimea/january"


## 在 Linked.prepare("ttw-crimea", "january", seed) 的结果上装配 06 联动回合状态。
static func build(prepared: Dictionary) -> Dictionary:
	if str(prepared.get("mapId", "")) != "ttw-crimea" \
			or str(prepared.get("opening", {}).get("id", "")) != "january" \
			or not prepared.get("openingData") is Dictionary:
		return Result.failure("link:06-opening", "06 须由第三冬—克里米亚 1 月联动设置装配")
	var opening: Dictionary = prepared.opening
	var od: Dictionary = prepared.openingData
	if not od.get("setup") is Dictionary or not od.get("objectives") is Dictionary \
			or not od.get("turnDates") is Array or od.turnDates.size() != int(opening.get("turns", 0)):
		return Result.failure("link:06-opening-data", "06 合并初设或回合日期不完整")
	var scenario_id := str(opening.get("scenarioId", ""))
	if scenario_id == "":
		return Result.failure("link:06-opening", "06 联动设置缺少剧本号")
	var game := prepared.duplicate(false)
	game["campaignId"] = CAMPAIGN_ID
	game["scenarioId"] = scenario_id
	var first := str(opening.get("firstSide", "soviet"))
	game["firstSide"] = first
	game["secondSide"] = "axis" if first == "soviet" else "soviet"
	game["activeSide"] = first
	game["turnDates"] = od.turnDates.duplicate(true)
	game["objectives"] = od.objectives
	game["over"] = false
	game["outcome"] = {}
	game["historyLog"] = []
	var setup: Dictionary = od.setup
	var definitions: Dictionary = od.get("unitDefinitions", {}) if od.get("unitDefinitions") is Dictionary else {}
	game["openingUnitDefinitions"] = definitions
	var built_units := _build_units(setup.get("units", []), definitions)
	game["units"] = built_units.units
	game["unitsByRef"] = built_units.by_ref
	var built_air := _build_air(setup.get("air", []), definitions, game.board)
	game["aircraft"] = built_air.placed
	game["airPool"] = built_air.pool
	var built_markers := _build_markers(setup.get("markers", []))
	game["markers"] = built_markers.on_map
	game["markerPool"] = built_markers.off_map
	game["airBases"] = built_markers.airBases
	game["hedgehogs"] = built_markers.hedgehogs
	game["railheads"] = _effective_railheads(built_markers.railheads, game.board)
	game["railheadMarkers"] = built_markers.railheads
	game["supplyPoints"] = built_markers.supplyPoints
	game["reserveMarkers"] = built_markers.reserveMarkers
	game["markerHoldings"] = built_markers.holdings
	game["deadPile"] = setup.get("dead_pile", []).duplicate(true) if setup.get("dead_pile") is Array else []
	game["pools"] = setup.get("pools", {}).duplicate(true) if setup.get("pools") is Dictionary else {}
	game["randomDraws"] = setup.get("random_draws", []).duplicate(true) if setup.get("random_draws") is Array else []
	game["transfers"] = od.get("transfers", []).duplicate(true) if od.get("transfers") is Array else []
	game["arrivalsByDate"] = od.arrivalsByDate
	game["weatherByGroup"] = prepared.get("weatherByGroup", {}).duplicate(true)
	game["history"] = prepared.get("history", {}).duplicate(true)
	game["weatherEffects"] = prepared.get("weatherEffects", {}).duplicate(true)
	game["weatherRolls"] = prepared.get("weatherRolls", []).duplicate(true)
	game["rng"] = prepared.get("rng", {}).duplicate(true)
	game["caps"] = _initial_caps()
	game["railCapRemaining"] = {"crimeaT": float(Sword.SOVIET_SETUP.crimeaRailCapT),
		"tamanSP": float(Sword.SOVIET_SETUP.tamanRailCapSP), "axisSP": float(Sword.AXIS_SETUP.railCapSP)}
	game["seaCapRemaining"] = {"soviet": float(Sword.SOVIET_SETUP.seaCapSP),
		"axis": float(Sword.AXIS_SETUP.seaCapSP)}
	game["fronts"] = {
		"fourthUkrainian": {"posture": str(Sword.SOVIET_SETUP.fourthUkrainianPosture), "postureTurns": 0},
		"coastal": {"posture": str(Sword.SOVIET_SETUP.coastalFrontPosture), "postureTurns": 0,
			"offensiveTurn": int(Sword.SOVIET_SETUP.coastalFrontOffensiveTurn)},
	}
	game["holdings"] = {"amphibiousAssault": str(Sword.SOVIET_SETUP.amphibiousAssaultMarker),
		"barrageMarker": str(Sword.SOVIET_SETUP.barrageMarker),
		"beachhead": str(Sword.SOVIET_SETUP.beachheadMarker)}
	var ur := _initial_ur_stacks(game)
	if not ur.ok:
		return ur
	game["urStacks"] = ur.value
	game["scheduledReturns"] = {}
	game["dueReturns"] = []
	game["pendingReturns"] = []
	game["turnArrivals"] = {}
	var scoring: Dictionary = od.get("ttwScoring", {}) if od.get("ttwScoring") is Dictionary else {}
	if scoring.is_empty():
		return Result.failure("link:06-scoring", "06 缺少第三冬 5.0a 计分配置")
	game["ttwScoring"] = scoring.duplicate(true)
	if not od.get("initialHexControl") is Dictionary or (od.initialHexControl as Dictionary).is_empty():
		return Result.failure("link:06-control", "06 缺少第三冬初始控制格")
	game["hexControl"] = (od.initialHexControl as Dictionary).duplicate(true)
	var ledger := JanuaryVictory.initial(od.objectives, game["ttwScoring"])
	game["vpLedger"] = ledger
	var start_vp := int(ledger.get("score", 0))
	game["victoryInputs"] = {"thirdWinterVp": start_vp, "sevastopolHexes": 0}
	game["victory"] = {"vp": start_vp, "sevastopolVP": 0, "winner": "", "reason": "pending"}
	_begin_game_turn(game)
	return Result.success(game)


## Playbook p11 的苏军铁路端点在合并初设标记中不一定逐项落盘；按封版格号补足且不重复记。
static func _effective_railheads(markers: Array, board: Dictionary) -> Array:
	var out: Array = markers.duplicate(true)
	var seen := {}
	for raw: Variant in out:
		seen[str((raw as Dictionary).hex)] = true
	for printed: String in Sword.SOVIET_SETUP.railheads:
		var work := "crimea" if printed.begins_with("F") else "third-winter"
		var hex := Map.to_world(board, work, printed)
		if hex == "" or seen.has(hex):
			continue
		seen[hex] = true
		out.append({"hex": hex, "printed": printed, "side": "soviet", "source": "CRM 06 p11"})
	return out


static func _initial_caps() -> Dictionary:
	return {
		"crimeaRailCapT": float(Sword.SOVIET_SETUP.crimeaRailCapT),
		"tamanRailCapSP": float(Sword.SOVIET_SETUP.tamanRailCapSP),
		"sovietSeaCapSP": float(Sword.SOVIET_SETUP.seaCapSP),
		"axisRailCapSP": float(Sword.AXIS_SETUP.railCapSP),
		"axisSeaCapSP": float(Sword.AXIS_SETUP.seaCapSP),
		"sevastopolPortDamage": int(Sword.AXIS_SETUP.sevastopolPortDamage),
	}


static func _side_of(row: Dictionary) -> String:
	if row.has("side") and str(row.side) != "":
		return str(row.side)
	return "soviet" if str(row.get("ref", "")).begins_with("Sov ") else "axis"


static func _printed_at(row: Dictionary) -> String:
	var at: Variant = row.get("at")
	if at is Dictionary and at.has("map") and at.has("col") and at.has("row"):
		return "%s%d.%02d" % [str(at.map), int(at.col), int(at.row)]
	return str(row.get("hex", ""))


static func _formation_from_note(row: Dictionary) -> String:
	var note := str(row.get("note", ""))
	var marker := "编队:"
	var at := note.find(marker)
	if at < 0:
		return ""
	var value := note.substr(at + marker.length()).strip_edges()
	var stop := value.find("；")
	if stop >= 0:
		value = value.substr(0, stop).strip_edges()
	return value


## 初设行没有「编队:」时，从 `Sov <军号>.Tk 3 Tk Bde` / `Sov 5 Gd Tk 20 Gd Tk Bde`
## 这类带下属分队号的 ref 前缀补出军级编队；独立旅/团（Tk Bde、Tk Bn 后无分队号）不算军。
static func _formation_from_ref(ref: String) -> String:
	var parts := ref.split(" ", false)
	if parts.size() < 3 or parts[0] != "Sov":
		return ""
	var number := ""
	var guards := false
	var kind := ""
	var index := 1
	var first := parts[1]
	var dot := first.find(".")
	if dot > 0:
		number = first.substr(0, dot)
		var tail := first.substr(dot + 1).to_lower()
		if tail == "gd":
			guards = true
			if index + 1 >= parts.size():
				return ""
			index += 1
			kind = parts[index].to_lower()
		else:
			kind = tail
	else:
		if not first.is_valid_int():
			return ""
		number = first
		index += 1
		if index < parts.size() and parts[index].to_lower() == "gd":
			guards = true
			index += 1
		if index >= parts.size():
			return ""
		kind = parts[index].to_lower()
	if number == "" or kind not in ["tk", "tank", "mech"]:
		return ""
	if index + 1 >= parts.size():
		return ""
	var next := parts[index + 1]
	if not next.is_valid_int() and next.to_lower() != "corps":
		return ""
	var label := "Tk" if kind in ["tk", "tank"] else "Mech"
	return "%s.Gd %s" % [number, label] if guards else "%s.%s" % [number, label]


static func _build_units(rows: Array, definitions: Dictionary) -> Dictionary:
	var units := {}
	var by_ref := {}
	for index in rows.size():
		var row: Dictionary = rows[index]
		var ref := str(row.get("ref", ""))
		var id := "jan:u:%d" % (index + 1)
		var unit_id := str(row.get("unitId", ""))
		var definition: Dictionary = definitions.get(unit_id, {}) if definitions.get(unit_id) is Dictionary else {}
		var piece := row.duplicate(true)
		var current_re := float(definition.get("re", 0.0))
		var formation := _formation_from_note(row)
		if formation == "":
			formation = _formation_from_ref(str(row.get("ref", "")))
		piece.merge({"id": id, "unitId": unit_id, "definitionId": unit_id, "ref": ref,
			"side": _side_of(row), "hex": str(row.get("worldHex", row.get("worldAnchor", ""))),
			"group": "units", "hasProfile": definition.get("profile") is Dictionary,
			"combat": bool(definition.get("combat", false)),
			"formation": formation,
			"currentRe": current_re, "printedRe": float(row.get("printedRe", current_re))}, true)
		units[id] = piece
		if not by_ref.has(ref):
			by_ref[ref] = []
		(by_ref[ref] as Array).append(id)
	return {"units": units, "by_ref": by_ref}


static func _build_air(rows: Array, definitions: Dictionary, board: Dictionary) -> Dictionary:
	var placed := {}
	var pool := []
	for index in rows.size():
		var row: Dictionary = rows[index]
		var ref := str(row.get("ref", ""))
		var id := "jan:a:%d" % (index + 1)
		var unit_id := str(row.get("unitId", ""))
		var definition: Dictionary = definitions.get(unit_id, {}) if definitions.get(unit_id) is Dictionary else {}
		var hex := str(row.get("worldHex", ""))
		var entry := str(row.get("entry", ""))
		var placement := "hex" if hex != "" else "pool"
		if hex == "" and entry == "any_airbase":
			placement = "any_airbase"
		elif hex == "" and entry.contains("."):
			var work := "crimea" if entry.begins_with("F") else "third-winter"
			hex = Map.to_world(board, work, entry)
			if hex != "":
				placement = "hex"
		var piece := row.duplicate(true)
		piece.merge({"id": id, "unitId": unit_id, "definitionId": unit_id, "ref": ref,
			"side": _side_of(row), "hex": hex, "group": "air", "placement": placement,
			"hasProfile": definition.get("profile") is Dictionary}, true)
		if hex != "":
			placed[id] = piece
		else:
			pool.append(piece)
	return {"placed": placed, "pool": pool}


static func _build_markers(rows: Array) -> Dictionary:
	var on_map := []
	var off_map := []
	var air_bases := {}
	var hedgehogs := {}
	var railheads := []
	var supply_points := []
	var reserve := {"soviet": 0, "axis": 0}
	var holdings := {}
	for index in rows.size():
		var row: Dictionary = rows[index]
		var ref := str(row.get("ref", ""))
		var side := _side_of(row)
		var id := "jan:m:%d" % (index + 1)
		var count := int(row.get("count", 1))
		var tile := row.duplicate(true)
		tile.merge({"id": id, "ref": ref, "side": side, "count": count,
			"hex": str(row.get("worldHex", row.get("worldAnchor", ""))),
			"printed": _printed_at(row)}, true)
		var hex := str(tile.hex)
		if hex == "":
			off_map.append(tile)
			if ref == "Sov Reserve":
				reserve["soviet"] = int(reserve["soviet"]) + count
			elif ref == "Axis Reserve":
				reserve["axis"] = int(reserve["axis"]) + count
			else:
				holdings[ref] = {"side": side, "count": count, "note": str(row.get("note", ""))}
			continue
		on_map.append(tile)
		if ref.begins_with("Airbase Strength "):
			var level := int(ref.get_slice(" ", 2))
			if not air_bases.has(hex) or int(air_bases[hex].level) < level:
				air_bases[hex] = {"side": side, "level": level}
		elif ref.begins_with("Hedgehog "):
			var hog := int(ref.get_slice(" ", 1))
			if hog > int(hedgehogs.get(hex, 0)):
				hedgehogs[hex] = hog
		elif ref == "Railhead":
			railheads.append({"hex": hex, "printed": str(tile.printed), "side": side})
		elif ref == "Supply Point":
			supply_points.append({"hex": hex, "side": side, "count": count})
		if ref.contains("Beachead") or ref.contains("Beachhead"):
			holdings["beachheadMarker"] = {"side": side, "count": count, "hex": hex}
	return {"on_map": on_map, "off_map": off_map, "airBases": air_bases, "hedgehogs": hedgehogs,
		"railheads": railheads, "supplyPoints": supply_points, "reserveMarkers": reserve,
		"holdings": holdings}


static func _initial_ur_stacks(game: Dictionary) -> Dictionary:
	var by_ref: Dictionary = game.unitsByRef
	var stacks := {}
	for raw_ref: Variant in Sword.UR_STACKS:
		var ur_ref := str(raw_ref)
		var names: Dictionary = Sword.UR_STACKS[ur_ref]
		var ur_ids: Array = by_ref.get(ur_ref, [])
		var fort_ids: Array = by_ref.get(str(names.fort), [])
		var mg_ids: Array = by_ref.get(str(names.mg), [])
		if ur_ids.size() != 1 or fort_ids.size() != 1 or mg_ids.size() != 1:
			return Result.failure("link:06-ur-stack", "06 初设缺少 UR 旅或其随行旅：%s" % ur_ref)
		var placed := true
		for id: String in [str(ur_ids[0]), str(fort_ids[0]), str(mg_ids[0])]:
			if str((game.units[id] as Dictionary).get("hex", "")) == "":
				placed = false
		stacks[ur_ref] = {"ur": ur_ref, "urUnitId": str(ur_ids[0]),
			"fort": str(names.fort), "mg": str(names.mg),
			"aux": [str(names.fort), str(names.mg)],
			"auxUnitIds": [str(fort_ids[0]), str(mg_ids[0])],
			"placed": placed, "movedThisTurn": false, "stationaryTurns": 0,
			"inBoundary": true, "destroyed": false}
	return Result.success(stacks)


static func _begin_game_turn(game: Dictionary) -> void:
	game["activeSide"] = str(game.get("firstSide", "soviet"))
	var stacks: Dictionary = game.get("urStacks", {}) if game.get("urStacks") is Dictionary else {}
	for raw: Variant in stacks:
		var entry: Dictionary = stacks[raw]
		entry["movedThisTurn"] = false
	var date := str(game.get("date", ""))
	var blocks: Array = []
	if game.get("arrivalsByDate") is Dictionary:
		var raw_blocks: Variant = (game.arrivalsByDate as Dictionary).get(date, [])
		if raw_blocks is Array:
			blocks = (raw_blocks as Array).duplicate(true)
	var entries := 0
	for raw_block: Variant in blocks:
		if raw_block is Dictionary:
			entries += ((raw_block as Dictionary).get("entries", []) as Array).size()
	game["turnArrivals"] = {"date": date, "turn": int(game.get("turn", 1)), "blocks": blocks, "entries": entries}
	var due: Array = []
	var scheduled: Dictionary = game.get("scheduledReturns", {}) if game.get("scheduledReturns") is Dictionary else {}
	if scheduled.has(int(game.get("turn", 1))):
		due = (scheduled[int(game.get("turn", 1))] as Array).duplicate(true)
	game["dueReturns"] = due
	if not due.is_empty():
		var pending: Array = game.get("pendingReturns", []) if game.get("pendingReturns") is Array else []
		for row: Variant in due:
			pending.append(row)
		game["pendingReturns"] = pending
	_log(game, "turn-begin", {"turn": int(game.get("turn", 1)), "date": date,
		"arrivals": entries, "dueReturns": due.size()})


static func _log(game: Dictionary, event: String, data: Dictionary = {}) -> void:
	if not game.get("historyLog") is Array:
		game["historyLog"] = []
	(game.historyLog as Array).append({"turn": int(game.get("turn", 1)), "event": event,
		"data": data})


## 06 首回合禁止双方掷补给/补员表；后续回合放行。
static func roll_allowed(game: Dictionary, kind: String) -> bool:
	return Sword.first_turn_roll_allowed(int(game.get("turn", 1)), kind)


static func move_ur_brigade(game: Dictionary, ur_ref: String, in_boundary: bool = true) -> Dictionary:
	var stacks: Dictionary = game.get("urStacks", {}) if game.get("urStacks") is Dictionary else {}
	if not stacks.has(ur_ref):
		return Result.failure("link:06-ur-stack", "未登记的 UR 旅：%s" % ur_ref)
	var entry: Dictionary = stacks[ur_ref]
	if bool(entry.get("destroyed", false)):
		return Result.failure("link:06-ur-destroyed", "该 UR 旅已被消灭")
	entry["movedThisTurn"] = true
	entry["inBoundary"] = in_boundary
	var removed: Array = []
	if bool(entry.get("placed", false)):
		_remove_aux(game, entry, "ur-moved")
		removed = (entry.aux as Array).duplicate(true)
	return Result.success({"removed": removed, "placed": bool(entry.get("placed", false))})


static func set_fourth_ukrainian_posture(game: Dictionary, posture: String) -> Dictionary:
	if posture not in ["regrouping", "offensive"]:
		return Result.failure("link:06-front-posture", "方面军姿态只能是 regrouping 或 offensive")
	if not game.get("fronts") is Dictionary:
		return Result.failure("link:06-front-missing", "缺少方面军状态")
	var fronts: Dictionary = game.fronts
	if not fronts.get("fourthUkrainian") is Dictionary:
		return Result.failure("link:06-front-missing", "缺少第四乌克兰方面军状态")
	var front: Dictionary = fronts["fourthUkrainian"]
	var changed := str(front.get("posture", "")) != posture
	if changed:
		front["postureTurns"] = 0
		var stacks: Dictionary = game.get("urStacks", {}) if game.get("urStacks") is Dictionary else {}
		for raw: Variant in stacks:
			(stacks[raw] as Dictionary)["stationaryTurns"] = 0
	front["posture"] = posture
	var removed: Array = []
	if posture == "offensive":
		var stacks: Dictionary = game.get("urStacks", {}) if game.get("urStacks") is Dictionary else {}
		for raw: Variant in stacks:
			var entry: Dictionary = stacks[raw]
			if bool(entry.get("placed", false)) and not bool(entry.get("destroyed", false)):
				_remove_aux(game, entry, "front-offensive")
				for ref: Variant in entry.aux:
					removed.append(str(ref))
	return Result.success({"posture": posture, "removed": removed})


static func _remove_aux(game: Dictionary, entry: Dictionary, reason: String) -> void:
	entry["placed"] = false
	_set_aux_units(game, entry, "removed", "")
	_log(game, "ur-aux-remove", {"ur": str(entry.ur), "reason": reason})


static func _place_aux(game: Dictionary, entry: Dictionary) -> void:
	entry["placed"] = true
	var ur_unit: Dictionary = game.units.get(str(entry.urUnitId), {}) if game.units is Dictionary else {}
	var hex := str(ur_unit.get("hex", ""))
	_set_aux_units(game, entry, "placed", hex)
	_log(game, "ur-aux-place", {"ur": str(entry.ur), "hex": hex})


static func _set_aux_units(game: Dictionary, entry: Dictionary, status: String, hex: String) -> void:
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	for raw_id: Variant in entry.get("auxUnitIds", []):
		var id := str(raw_id)
		if not units.has(id):
			continue
		var unit: Dictionary = units[id]
		unit["status"] = status
		unit["hex"] = hex


static func refresh_ur_support(game: Dictionary) -> Dictionary:
	var stacks: Dictionary = game.get("urStacks", {}) if game.get("urStacks") is Dictionary else {}
	var posture := "regrouping"
	if game.get("fronts") is Dictionary and game.fronts.get("fourthUkrainian") is Dictionary:
		posture = str(game.fronts["fourthUkrainian"].get("posture", "regrouping"))
	var placed: Array = []
	var removed: Array = []
	for raw: Variant in stacks:
		var entry: Dictionary = stacks[raw]
		if bool(entry.get("destroyed", false)):
			continue
		if bool(entry.get("movedThisTurn", false)):
			entry["stationaryTurns"] = 0
		else:
			entry["stationaryTurns"] = int(entry.get("stationaryTurns", 0)) + 1
		var change := Sword.auxiliary_support({
			"frontPosture": posture, "inFrontBoundary": entry.get("inBoundary", true),
			"stationaryTurns": int(entry.get("stationaryTurns", 0)),
			"alreadyPlaced": entry.get("placed", false),
			"movedThisTurn": entry.get("movedThisTurn", false),
		})
		if bool(change.remove) and bool(entry.get("placed", false)):
			_remove_aux(game, entry, "refresh-remove")
			removed.append(str(entry.ur))
		elif bool(change.place) and not bool(entry.get("placed", false)):
			_place_aux(game, entry)
			placed.append(str(entry.ur))
	return {"placed": placed, "removed": removed}


static func ur_stack_defense(game: Dictionary, ur_ref: String, facts: Dictionary) -> Dictionary:
	var stacks: Dictionary = game.get("urStacks", {}) if game.get("urStacks") is Dictionary else {}
	if not stacks.has(ur_ref):
		return Result.failure("link:06-ur-stack", "未登记的 UR 旅：%s" % ur_ref)
	var entry: Dictionary = stacks[ur_ref]
	if bool(entry.get("destroyed", false)):
		return Result.failure("link:06-ur-destroyed", "该 UR 旅已被消灭")
	var posture := "regrouping"
	if game.get("fronts") is Dictionary and game.fronts.get("fourthUkrainian") is Dictionary:
		posture = str(game.fronts["fourthUkrainian"].get("posture", "regrouping"))
	var merged := facts.duplicate(true)
	merged["posture"] = posture
	merged["hasAccompanying"] = bool(entry.get("placed", false))
	return Result.success(Sword.stack_defense(merged))


static func destroy_ur_stack(game: Dictionary, ur_ref: String, rolls: Array) -> Dictionary:
	var stacks: Dictionary = game.get("urStacks", {}) if game.get("urStacks") is Dictionary else {}
	if not stacks.has(ur_ref):
		return Result.failure("link:06-ur-stack", "未登记的 UR 旅：%s" % ur_ref)
	var entry: Dictionary = stacks[ur_ref]
	if bool(entry.get("destroyed", false)):
		return Result.failure("link:06-ur-destroyed", "该 UR 旅已被消灭")
	var returned := Sword.breakout_returns(int(game.get("turn", 1)), entry.aux, rolls)
	if not returned.ok:
		return returned
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	for raw_id: Variant in [entry.urUnitId] + (entry.auxUnitIds as Array):
		var id := str(raw_id)
		if units.has(id):
			var unit: Dictionary = units[id]
			unit["hex"] = ""
			unit["status"] = "eliminated" if id == str(entry.urUnitId) else "scheduled-return"
	if units.has(str(entry.urUnitId)):
		(units[str(entry.urUnitId)] as Dictionary)["eliminated"] = true
	entry["destroyed"] = true
	entry["placed"] = false
	var scheduled: Dictionary = game.get("scheduledReturns", {}) if game.get("scheduledReturns") is Dictionary else {}
	for raw_row: Variant in returned.value.returns:
		var row: Dictionary = raw_row
		var due_turn := int(row.turn)
		if not scheduled.has(due_turn):
			scheduled[due_turn] = []
		(scheduled[due_turn] as Array).append({"ref": str(row.ref), "ur": ur_ref,
			"dueTurn": due_turn, "die": int(row.die)})
	game["scheduledReturns"] = scheduled
	_log(game, "ur-destroyed", {"ur": ur_ref, "returns": returned.value.returns})
	return Result.success({"returns": returned.value.returns, "scheduled": scheduled})


## 更新一格控制权（最后经过/占据该格的战斗单位方）；终局五城判定读取 game.hexControl。
static func set_hex_control(game: Dictionary, world_hex: String, side: String) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	if side not in ["soviet", "axis"]:
		return Result.failure("link:06-control", "控制方只能是 soviet 或 axis")
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	if world_hex == "" or not hexes.has(world_hex):
		return Result.failure("link:06-control", "控制格不在 06 合并地图上：%s" % world_hex)
	var control: Dictionary = game.get("hexControl", {}) if game.get("hexControl") is Dictionary else {}
	if str(control.get(world_hex, "")) == side:
		return Result.success({"hex": world_hex, "side": side, "changed": false})
	control[world_hex] = side
	game["hexControl"] = control
	_log(game, "hex-control", {"hex": world_hex, "side": side})
	return Result.success({"hex": world_hex, "side": side, "changed": true})


static func set_hex_control_printed(game: Dictionary, work: String, printed_hex: String, side: String) -> Dictionary:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var world := Map.to_world(board, work, printed_hex)
	if world == "":
		return Result.failure("link:06-control", "印刷格号不在 06 合并地图上：%s %s" % [work, printed_hex])
	return set_hex_control(game, world, side)


## 苏军玩家回合末的清整阶段记账；由 end_player_turn 在苏方回合结束时自动调用。
static func settle_soviet_cleanup(game: Dictionary) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	JanuaryVictory.settle_cleanup(game)
	_after_ledger(game)
	var ledger: Dictionary = game.get("vpLedger", {}) if game.get("vpLedger") is Dictionary else {}
	return Result.success({"score": int(ledger.get("score", 0)),
		"sevastopolHexes": int(ledger.get("sevastopolHexes", 0)),
		"entries": (ledger.get("entries", []) as Array).size()})


## 5.0a 可多次计分的 HQ 歼灭：kind 为 hq_eliminated（每个轴心集团军 HQ +1）或 ag_south_hq_destroyed（每个 +2）。
static func record_hq_loss(game: Dictionary, kind: String, reference: String = "") -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	if kind not in ["hq_eliminated", "ag_south_hq_destroyed"]:
		return Result.failure("link:06-vp-source", "不支持的 HQ 计分来源：%s" % kind)
	var result := JanuaryVictory.credit(game, kind, reference)
	_after_ledger(game)
	return Result.success(result)


static func record_rumania_surrender(game: Dictionary, reference: String = "") -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	var result := JanuaryVictory.credit(game, "rumania_surrender", reference)
	_after_ledger(game)
	return Result.success(result)


## 5.0a 可选第 58 装甲军平衡补偿：部署可选军时苏军 +2（单次）。
static func record_optional_deployment(game: Dictionary, source_type: String = "") -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	if not JanuaryVictory.has_source(game, source_type):
		return Result.failure("link:06-vp-source", "06 剧本没有该可选部署 VP 来源：%s" % source_type)
	var result := JanuaryVictory.credit(game, source_type, "")
	_after_ledger(game)
	return Result.success(result)


static func _after_ledger(game: Dictionary) -> void:
	var inputs: Dictionary = game.get("victoryInputs", {}) if game.get("victoryInputs") is Dictionary else {}
	if bool(inputs.get("manual", false)):
		return
	var auto := _score(game, true)
	game["victory"] = auto
	if str(auto.get("winner", "")) != "":
		_apply_outcome(game, auto)


## 设置胜负输入（旧接口/人工覆盖）：third_winter_vp 为第三冬战役净分（含 5.0 start），
## sevastopolHexes 为苏军控制的塞瓦斯托波尔城市格数。设置后进入 manual 模式，不再被台账自动覆盖。
static func set_victory_inputs(game: Dictionary, third_winter_vp: int, sevastopol_hexes: int) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	if sevastopol_hexes < 0 or sevastopol_hexes > 2:
		return Result.failure("link:06-victory-input", "塞瓦斯托波尔控制格数须为 0 至 2")
	game["victoryInputs"] = {"thirdWinterVp": third_winter_vp, "sevastopolHexes": sevastopol_hexes, "manual": true}
	var outcome := _score(game, true)
	game["victory"] = outcome
	if str(outcome.get("winner", "")) != "":
		_apply_outcome(game, outcome)
	return Result.success(outcome)


static func finalize_victory(game: Dictionary) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	var inputs: Dictionary = game.get("victoryInputs", {}) if game.get("victoryInputs") is Dictionary else {}
	if not bool(inputs.get("manual", false)):
		var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
		var sevastopol_world: Array = []
		for printed: String in Sword.SEVASTOPOL_HEXES:
			var world := Map.to_world(board, "crimea", printed)
			if world != "":
				sevastopol_world.append(world)
		JanuaryVictory.settle_end(game, sevastopol_world)
	var outcome := _score(game, false)
	game["victory"] = outcome
	if str(outcome.get("winner", "")) != "":
		_apply_outcome(game, outcome)
	return outcome


static func _score(game: Dictionary, auto_only: bool) -> Dictionary:
	var inputs: Dictionary = game.get("victoryInputs", {}) if game.get("victoryInputs") is Dictionary else {}
	var terminal: Dictionary = game.objectives.get("terminal", {}) if game.get("objectives") is Dictionary else {}
	return Sword.victory_outcome(int(inputs.get("thirdWinterVp", 0)),
		int(inputs.get("sevastopolHexes", 0)), terminal, int(game.get("turn", 1)), auto_only)


static func _apply_outcome(game: Dictionary, outcome: Dictionary) -> void:
	var applied := outcome.duplicate(true)
	applied["turn"] = int(game.get("turn", 1))
	game["outcome"] = applied
	game["over"] = true
	_log(game, "game-over", applied)


static func sevastopol_control_count(game: Dictionary, control: Dictionary) -> int:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var count := 0
	for printed: String in Sword.SEVASTOPOL_HEXES:
		var world := Map.to_world(board, "crimea", printed)
		if world != "" and str(control.get(world, "")) == "soviet":
			count += 1
	return count


## 结束当前玩家回合：先手结束后轮到后手；后手结束后结束整回合，必要时调用天气回调并进入下一回合。
## 回调签名 fun(state, next_date) -> Result，返回 Linked.next_weather 的结果。
static func end_player_turn(game: Dictionary, next_weather: Callable = Callable()) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	var first := str(game.get("firstSide", "soviet"))
	var second := str(game.get("secondSide", "axis"))
	var active := str(game.get("activeSide", first))
	if active == first:
		if first == "soviet":
			var settled := settle_soviet_cleanup(game)
			if not settled.ok:
				return settled
			if bool(game.get("over", false)):
				return Result.success(game)
		game["activeSide"] = second
		_log(game, "side-end", {"side": first, "next": second})
		return Result.success(game)
	if active != second:
		return Result.failure("link:06-side", "当前行动方无效：%s" % active)
	var turn := int(game.get("turn", 1))
	var terminal_turn := int(game.objectives.get("terminal", {}).get("turn", 0)) \
		if game.get("objectives") is Dictionary else 0
	if terminal_turn <= 0:
		terminal_turn = (game.get("turnDates", []) as Array).size()
	var dates: Array = game.get("turnDates", []) if game.get("turnDates") is Array else []
	var advanced_pre: Dictionary = {}
	if turn < terminal_turn:
		if next_weather.is_null() or not next_weather.is_valid():
			return Result.failure("link:06-weather-callback", "进入下一回合须提供天气推进回调")
		if turn >= dates.size():
			return Result.failure("link:06-turn-dates", "回合日期已用尽")
		var next_date := str(dates[turn])
		var advanced: Variant = next_weather.call(game, next_date)
		if not advanced is Dictionary:
			return Result.failure("link:06-weather", "天气推进未返回结果")
		if not bool(advanced.get("ok", false)):
			return advanced
		advanced_pre = advanced.value
	_log(game, "side-end", {"side": second, "next": first})
	refresh_ur_support(game)
	var auto := _score(game, true)
	game["victory"] = auto
	if str(auto.get("winner", "")) != "":
		_apply_outcome(game, auto)
		return Result.success(game)
	if turn >= terminal_turn:
		finalize_victory(game)
		return Result.success(game)
	_begin_game_turn(advanced_pre)
	return Result.success(advanced_pre)