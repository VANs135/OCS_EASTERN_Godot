extends RefCounted

## TFB 剧本提供初设、天气和专用到达。布设与阶段交接走通规。
const Opening := preload("res://works/tfb/runtime/opening.gd")
const Weather := preload("res://works/tfb/rules/weather.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Topology := preload("res://scripts/data/board_topology.gd")
const Result := preload("res://scripts/core/result.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")
const Turn := preload("res://scripts/rules/series/turn_machine.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const PoolDraw := preload("res://scripts/rules/series/pool_draw.gd")
const Setup := preload("res://scripts/rules/series/setup_placement.gd")
const Counter := preload("res://scripts/data/counter_movement.gd")
const Movement := preload("res://scripts/rules/series/ground_movement.gd")
const GroundMove := preload("res://scripts/rules/series/actions/ground_move_actions.gd")
const ActionSupport := preload("res://scripts/rules/series/actions/action_support.gd")
const Terrain := preload("res://works/tfb/rules/terrain.gd")


static func open(scenario_id: String, seed: int, series_options: Dictionary = {}) -> Dictionary:
	var config := JsonFile.read(Opening.ROOT + "scenarios/%s/runtime.json" % scenario_id)
	if not config.ok:
		return Result.failure("tfb:runtime-scenario", "该剧本的回合入口尚未装配")
	var opened := Opening.create(scenario_id, seed, {}, series_options)
	if not opened.ok:
		return opened
	var game: Dictionary = opened.value
	game["runtime"] = config.value.document
	var chart := JsonFile.read(Opening.ROOT + "data/movement-tec.json")
	if not chart.ok:
		return chart
	game["movementTec"] = chart.value.document.rows
	var mobility := JsonFile.read(Opening.ROOT + "data/mobility-overrides.json")
	if not mobility.ok:
		return mobility
	var front_mobility: Dictionary = mobility.value.document.front
	var state: Dictionary = game.record.state
	var date: String = state.date
	var preset: Dictionary = game.runtime.weather
	var weather := Weather.resolve({"month": int(date.get_slice("-", 1)), "day": int(date.get_slice("-", 2))},
		Weather.initial_history(preset.ice), Callable(), preset)
	if not weather.ok:
		return weather
	state["weather"] = weather.value.weather
	state["weatherHistory"] = weather.value.state
	state["openingAlerts"] = game.data.setup.get("random_alerts", []).duplicate(true)
	state["openingAlertDraws"] = []
	var alerts := _pg_ag_candidates(game.data.counters, state.units.values())
	if not alerts.ok:
		return alerts
	state["alertCandidates"] = alerts.value
	var fixed_alerts := _draw_fixed_alerts(state, game)
	if not fixed_alerts.ok:
		return fixed_alerts
	state["partisanTracks"] = {}
	state["trackTargets"] = {}
	state["dumps"] = {}
	state["replacements"] = {"soviet": {"pax": 0}}
	for track: Dictionary in game.data.setup.features.get("partisan_tracks", []):
		var from := _hex(game, track.hex)
		state.partisanTracks[from] = _hex(game, str(track.get("points_to", "")))
		var targets: Array = game.data.board.neighbors.get(from, [])
		state.trackTargets[from] = targets.filter(
			func(to: String) -> bool: return _valid_track_edge(game, from, to))
	for side: String in game.data.setup.supply.on_map_sp:
		for supply: Dictionary in game.data.setup.supply.on_map_sp[side]:
			_deposit(state, side, _hex(game, supply.hex), int(supply.sp) * 4)
	for supply: Dictionary in game.runtime.initialTokens:
		_deposit(state, supply.side, _hex(game, supply.hex), int(supply.tokens))
	var based := _base_fixed_aircraft(game, state)
	if not based.ok:
		return based
	for id: String in state.units:
		var unit: Dictionary = state.units[id]
		var profile: Dictionary = game.data.counters[unit.ref].definition
		unit = Counter.ground(unit, profile)
		if unit.mode == "combat" and not unit.reduced and front_mobility.has(unit.ref):
			unit.mobility = front_mobility[unit.ref]
		if unit.ref.contains(" Partisan ") or profile.type == "Garrison":
			unit["movementSupported"] = false
		if unit.ref == game.runtime.frontHq:
			unit["posture"] = game.runtime.frontPosture
		state.units[id] = unit
	return Result.success(game)


static func _base_fixed_aircraft(game: Dictionary, state: Dictionary) -> Dictionary:
	var facilities: Dictionary = game.data.setup.features
	var bases := {}
	for level: int in [1, 2]:
		for side: String in ["axis", "soviet"]:
			var key := ("axis_" if side == "axis" else "") + "level%d_air_bases" % level
			for printed: String in facilities.get(key, []):
				bases[_hex(game, printed)] = {"side": side, "level": level}
	var aircraft := {}
	for plane: Dictionary in state.aircraft.values():
		var based := Setup.base_aircraft(plane.side, plane, bases, aircraft, plane.hex)
		if not based.ok:
			return based
		aircraft[plane.id] = based.value
	state.aircraft = aircraft
	state["openingAirbases"] = bases
	return Result.success(null)


static func apply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	if Turn.actor(state) != side or side.is_empty():
		return Result.failure("turn:actor", "当前由另一方执行")
	if state.kind == "setup":
		return _setup(state, side, action, game)
	if state.kind == "playing" and state.cursor.phase == Phase.MOVEMENT:
		if action.type == "move-ground":
			var planned := GroundMove.plan_move(state, side, str(action.get("unitId", "")),
				_hex(game, str(action.get("target", ""))), _board(game))
			if not planned.ok:
				return planned
			ActionSupport.apply_patch_to_work(state, planned.value.patch)
			return Result.success(state)
		if action.type == "complete-phase":
			return Movement.finish(state, side)
	if state.kind == "playing" and action.type == "complete-phase":
		return _complete_phase(state, side, game)
	return Result.failure("tfb:command", "当前窗口不能执行该命令")


static func plan_movement(state: Dictionary, side: String, id: String, game: Dictionary) -> Dictionary:
	return Movement.plan(state, side, id, _board(game))


static func _board(game: Dictionary) -> Dictionary:
	return {"neighbors": game.data.board.neighbors, "inPlay": func(hex: String) -> bool: return _in_play(game, hex),
		"settlement": func(hex: String) -> bool:
			return game.data.board.hexes[hex].get("city_level") in ["Village", "Minor City", "Major City"],
		"cost": func(state: Dictionary, unit: Dictionary, from: String, to: String) -> Variant:
			var tracks: Dictionary = state.partisanTracks
			var has_track: bool = unit.side == "soviet" and (tracks.get(from) == to or tracks.get(to) == from)
			return Terrain.movement_cost(game.movementTec, game.data.board.hexes[to],
				Topology.edge(game.data.board, from, to), state.weather, unit.mobility, has_track)}


static func _setup(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	match str(action.type):
		"orient-partisan-track":
			return _set_track(state, side, action, game)
		"confirm-setup":
			var reports: Array = state.openingAlerts
			var missing := reports.any(func(row: Dictionary) -> bool: return row.side == side)
			missing = missing or (side == "soviet" and "" in state.partisanTracks.values())
			missing = missing or not state.unresolved.is_empty() or not state.airUnresolved.is_empty() \
				or state.airPending.any(func(row: Dictionary) -> bool: return row.side == side)
			return Turn.confirm_setup(state, side, missing)
	return Result.failure("tfb:setup-action", "当前初设不支持该操作")


## TFB §2.4c；剧本点名固定格的初设预警在开局自动抽取并落位，不交给玩家手动放置。
static func _draw_fixed_alerts(state: Dictionary, game: Dictionary) -> Dictionary:
	var pending: Array = state.openingAlerts
	var index := 0
	while index < pending.size():
		var row: Dictionary = pending[index]
		var printed := str(row.get("hex", ""))
		if printed.is_empty() or str(row.get("kind", "")) != "pg_ag":
			index += 1
			continue
		var side := str(row.get("side", "axis"))
		var site := _hex(game, printed)
		if not _in_play(game, site):
			return Result.failure("tfb:opening-alert-hex", "初设预警单位位置不在剧本范围内")
		if state.alertCandidates.is_empty():
			return Result.failure("tfb:opening-alert", "本方没有可抽取的初设预警单位")
		var drawn := PoolDraw.draw_without_replacement(state.rng, state.alertCandidates, 1)
		if not drawn.ok:
			return drawn
		var entry: Dictionary = drawn.value.draws[0]
		var ref: String = entry.item
		var counter: Dictionary = game.data.counters[ref]
		var id := "%s:opening-alert:%d" % [state.scenarioId, state.openingAlertDraws.size() + 1]
		state.units[id] = Counter.ground({"id": id, "ref": ref, "definition": counter.definition.id,
			"sourceWork": counter.sourceWork, "side": side, "hex": site, "mapGroup": "tfb",
			"reduced": false, "organic": false}, counter.definition)
		entry["hex"] = site
		entry["unitId"] = id
		state.rng = drawn.value.rng
		state.alertCandidates = drawn.value.remaining
		state.openingAlertDraws.append(entry)
		pending.remove_at(index)
	return Result.success(null)


## TFB §3.7c；该剧本只印了标记格，朝向由苏军指定实际可用的格边。
static func _set_track(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var from := _hex(game, str(action.get("hex", "")))
	var to := _hex(game, str(action.get("target", "")))
	if side != "soviet" or not state.partisanTracks.has(from):
		return Result.failure("tfb:track-marker", "请选择本方初设的游击队小径标记")
	if to not in state.trackTargets[from]:
		return Result.failure("tfb:track-edge", "请朝向剧本范围内相邻且可架设小径的格边")
	state.partisanTracks[from] = to
	return Result.success(state)


static func _valid_track_edge(game: Dictionary, from: String, to: String) -> bool:
	var edge := Topology.edge(game.data.board, from, to)
	return _in_play(game, to) and not edge.is_empty() and edge.edge_terrain not in ["blocked", "lake"] \
		and edge.get("river_class", "") != "major"


static func _complete_phase(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var phase: String = state.cursor.phase
	if phase not in [Phase.AIRCRAFT_REFIT, Phase.REINFORCEMENT]:
		return Result.failure("tfb:phase-unwired", "该阶段的命令尚未装配")
	if phase == Phase.REINFORCEMENT:
		if side != "soviet" or not Opening.arrivals_on(game.data, state.date, side).is_empty():
			return Result.failure("tfb:arrivals-open", "须结算本方到达与补员")
		var hex := ""
		for unit: Dictionary in state.units.values():
			if unit.side == side and unit.ref == game.runtime.frontHq:
				hex = unit.hex
				break
		if not _in_play(game, hex):
			return Result.failure("tfb:front-hq", "无法确定剧本规定的方面军司令部位置")
		var arrival: Dictionary = game.runtime.sovietArrival
		_deposit(state, side, hex, int(arrival.sp) * 4)
		state.replacements.soviet.pax += int(arrival.pax)
		state.replacements.soviet["hex"] = hex
	var next := Turn.advance(state.cursor, side)
	if not next.ok:
		return next
	state.cursor = next.value.cursor
	state.cursor["turn"] = state.turn
	return Result.success(state)


static func _pg_ag_candidates(counters: Dictionary, placed: Array) -> Dictionary:
	var pool := JsonFile.read(Opening.ROOT + "data/pg-ag-alert-pool.json")
	if not pool.ok:
		return pool
	var counts: Dictionary = pool.value.document.counts.duplicate()
	for unit: Dictionary in placed:
		if counts.has(unit.ref):
			counts[unit.ref] -= 1
	var candidates := []
	var refs := counts.keys()
	refs.sort()
	for ref: String in refs:
		var definition: Dictionary = counters.get(ref, {}).get("definition", {})
		if not definition.get("alert_pool", false) or counts[ref] < 0 or counts[ref] != int(counts[ref]):
			return Result.failure("tfb:alert-pool", "预警算子池与算子库或初设不符：%s" % ref)
		for _copy in int(counts[ref]):
			candidates.append(ref)
	return Result.success(candidates)


static func _hex(game: Dictionary, printed: String) -> String:
	return Topology.to_world(game.data.board, "tfb", printed)


static func _in_play(game: Dictionary, hex: String) -> bool:
	var cell: Dictionary = game.data.board.hexes.get(hex, {})
	var bounds: Dictionary = game.runtime.bounds
	return cell.get("on_map", false) and cell.panel == bounds.panel \
		and cell.col >= bounds.minCol and cell.col <= bounds.maxCol \
		and cell.row >= bounds.minRow and cell.row <= bounds.maxRow


static func _deposit(state: Dictionary, side: String, hex: String, tokens: int) -> void:
	var id := Board.dump_id(side, hex)
	var dump: Dictionary = state.dumps.get(id, {"side": side, "location": "hex", "hex": hex, "tokens": 0})
	dump.tokens += tokens
	state.dumps[id] = dump
