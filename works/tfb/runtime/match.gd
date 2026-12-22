extends RefCounted

## TFB 剧本提供初设、天气和专用到达。布设与阶段交接走通规。
const Opening := preload("res://works/tfb/runtime/opening.gd")
const Weather := preload("res://works/tfb/rules/weather.gd")
const Operations := preload("res://works/tfb/rules/operations.gd")
const Victory := preload("res://works/tfb/rules/victory.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Rng := preload("res://scripts/core/rng.gd")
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
const SupplyPhase := preload("res://scripts/rules/series/supply_phase_state.gd")
const SupplyNetworkActions := preload("res://scripts/rules/series/actions/supply_network_actions.gd")
const Terrain := preload("res://works/tfb/rules/terrain.gd")
const StandardPhaseState := preload("res://scripts/rules/series/standard_phase_state.gd")
const StandardPhaseActions := preload("res://scripts/rules/series/standard_phase_actions.gd")
const StandardContext := preload("res://scripts/rules/series/standard_context.gd")
const StandardProfiles := preload("res://scripts/rules/series/standard_profiles.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")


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
	var alerts := _alert_pool_counts(game.data.counters, state.units.values())
	if not alerts.ok:
		return alerts
	state["alertPools"] = alerts.value.pools
	state["alertDiePools"] = alerts.value.diePools
	state["alertCandidates"] = _pool_candidates(alerts.value.pools.get("pg_ag", {}))
	state["alertDraws"] = []
	state["alertDeadSeen"] = _dead_alert_ids(state)
	state["alertReturned"] = 0
	state["axisReinforcementConfig"] = game.runtime.get("axisReinforcement", {})
	state["axisReinforcement"] = {"turn": -1, "sp": 0, "alerts": 0, "draws": []}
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
	state["axisReinforcementHqs"] = _legal_reinforcement_hqs(state, "axis", game)
	state["vpBaseline"] = _vp_baseline(game, state)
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


static func standard_options(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	if bool(state.get("ended", false)) or str(state.get("outcome", "")) != "":
		return {}
	var ctx := _standard_context(state, side, game)
	return StandardPhaseActions.options(ctx.state, side, ctx)


static func apply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	if not state.has("alertDeadSeen"):
		state["alertDeadSeen"] = _dead_alert_ids(state)
	var result := _apply_command(state, side, action, game)
	if result.ok:
		_return_destroyed_alert_units(state, game, str(action.get("type", "")))
	return result


## TFB §2.4c：Alert 单位被消灭后回到原算子池，可供后续抽取。
static func _dead_alert_ids(state: Dictionary) -> Dictionary:
	var ids := {}
	var raw_pile: Variant = state.get("deadPile", [])
	if raw_pile is Array:
		for raw: Variant in (raw_pile as Array):
			if raw is Dictionary:
				var id := str((raw as Dictionary).get("id", ""))
				if id != "":
					ids[id] = true
	return ids


static func _return_destroyed_alert_units(state: Dictionary, _game: Dictionary, action_type: String) -> void:
	var raw_pile: Variant = state.get("deadPile", [])
	if not raw_pile is Array:
		return
	var seen: Dictionary = state.get("alertDeadSeen", {}) if state.get("alertDeadSeen") is Dictionary else {}
	var pools: Dictionary = state.get("alertPools", {}) if state.get("alertPools") is Dictionary else {}
	for raw: Variant in (raw_pile as Array):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var id := str(entry.get("id", ""))
		if id != "" and seen.has(id):
			continue
		if id != "":
			seen[id] = true
		if action_type == "consolidate":
			continue
		var ref := str(entry.get("ref", ""))
		if ref == "":
			continue
		for raw_pool: Variant in pools.keys():
			var pool_name := str(raw_pool)
			var counts: Variant = pools[raw_pool]
			if counts is Dictionary and (counts as Dictionary).has(ref):
				(counts as Dictionary)[ref] = int((counts as Dictionary)[ref]) + 1
				if pool_name == "pg_ag":
					state["alertCandidates"] = _pool_candidates(counts)
				state["alertReturned"] = int(state.get("alertReturned", 0)) + 1
				break
	state["alertDeadSeen"] = seen


static func _apply_command(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	if Turn.actor(state) != side or side.is_empty():
		return Result.failure("turn:actor", "当前由另一方执行")
	if bool(state.get("ended", false)) or str(state.get("outcome", "")) != "":
		return Result.failure("tfb:finished", "剧本已结束")
	if state.kind == "setup":
		return _setup(state, side, action, game)
	if state.kind != "playing":
		return Result.failure("tfb:command", "当前窗口不能执行该命令")
	StandardPhaseState.sync_cursor(state)
	var phase: String = state.cursor.phase
	if phase == Phase.SUPPLY:
		return _apply_supply(state, side, action, game)
	if action.type == "move-ground":
		var planned := GroundMove.plan_move(state, side, str(action.get("unitId", "")),
			_hex(game, str(action.get("target", ""))), _board(game), phase,
			_standard_context(state, side, game))
		if not planned.ok:
			return planned
		ActionSupport.apply_patch_to_work(state, planned.value.patch)
		return Result.success(state)
	if str(action.type) in ["tfb-reinforce-sp", "tfb-reinforce-alert"]:
		return _apply_axis_reinforcement(state, side, action, game)
	if StandardPhaseActions.handles(str(action.type)):
		return StandardPhaseActions.apply(state, side, action, _standard_context(state, side, game))
	if action.type == "complete-phase":
		var breakdown_due := StandardPhaseActions.begin_breakdown_phase_end(state, side,
			_standard_context(state, side, game))
		if not breakdown_due.is_empty():
			return Result.failure("tfb:breakdown-absorb", "20.0d：阶段结束前须先吸收同格拆分单位")
		if phase == Phase.MOVEMENT:
			var finished := Movement.finish(state, side)
			if not finished.ok:
				return finished
			if state.cursor.phase == Phase.SUPPLY:
				return SupplyPhase.open(state, side, _supply_options(state, side, game))
			return Result.success(state)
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
		state.alertPools["pg_ag"][ref] = int(state.alertPools["pg_ag"][ref]) - 1
		state.alertCandidates = _pool_candidates(state.alertPools["pg_ag"])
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
	if phase == Phase.REINFORCEMENT:
		if side == "soviet":
			if not Opening.arrivals_on(game.data, state.date, side).is_empty():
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
		elif side == "axis" and not (state.get("axisReinforcementConfig", {}) as Dictionary).is_empty():
			var config: Dictionary = state.axisReinforcementConfig
			var status := _axis_reinforcement_status(state)
			if int(status.sp) < int(config.get("sp", 0)) \
					or int(status.alerts) < int(config.get("alertDraws", 0)):
				return Result.failure("tfb:reinforcements-open", "须放置本回合增援 SP 并抽取 Alert 单位")
		else:
			return Result.failure("tfb:arrivals-open", "须结算本方到达与补员")
	if phase not in [Phase.AIRCRAFT_REFIT, Phase.REINFORCEMENT, Phase.REACTION,
			Phase.COMBAT, Phase.EXPLOITATION, Phase.CLEANUP]:
		return Result.failure("tfb:phase", "当前阶段不能收口")
	var finished := StandardPhaseState.finish_phase(state, side, {"onTurnEnd": func(s: Dictionary) -> Dictionary:
		return _on_turn_end(s, game)})
	if not finished.ok:
		return finished
	if state.kind == "playing" and str(state.cursor.get("phase", "")) == Phase.REINFORCEMENT \
			and Turn.actor(state) == "axis":
		state["axisReinforcementHqs"] = _legal_reinforcement_hqs(state, "axis", game)
	return Result.success(state)


## TFB §1.8 / 剧本 5：回合结束推进固定天气下的回合日期；最后一回合结束后按剧本目标计分。
static func _on_turn_end(state: Dictionary, game: Dictionary) -> Dictionary:
	var total := int(game.data.meta.turns)
	var turn := int(state.get("turn", 1))
	if turn > total:
		state["turn"] = total
		state["ended"] = true
		return _settle_terminal(state, game)
	var dates: Array = game.runtime.get("turnDates", []) if game.runtime.get("turnDates") is Array else []
	if turn - 1 < 0 or turn - 1 >= dates.size():
		return Result.failure("tfb:turn-date", "缺少第 %d 回合的剧本日期" % turn)
	var date := str(dates[turn - 1])
	var preset: Dictionary = game.runtime.weather
	var resolved := Weather.resolve({"month": int(date.get_slice("-", 1)), "day": int(date.get_slice("-", 2))},
		state.get("weatherHistory", {}), Callable(), preset)
	if not resolved.ok:
		return resolved
	state["date"] = date
	state["weather"] = resolved.value.weather
	state["weatherHistory"] = resolved.value.state
	return Result.success(null)


## 剧本 5 终局：损失按开局基线对比当前盘面/飞机/死亡堆，Gorodok 控制与 trace supply 走本作补给网络。
static func _settle_terminal(state: Dictionary, game: Dictionary) -> Dictionary:
	if not state.get("vpBaseline") is Dictionary:
		return Result.failure("tfb:victory-baseline", "缺少剧本计分基线")
	var facts := _victory_facts(state, game)
	var scored := Victory.partisan_army(game.data.objectives, facts)
	if not scored.ok:
		return scored
	state["outcome"] = str(scored.value.winner)
	state["victory"] = scored.value.duplicate(true)
	return Result.success(null)


static func _vp_baseline(game: Dictionary, state: Dictionary) -> Dictionary:
	var baseline := {"germanRegiments": [], "partisans": [], "cavalryDivisions": [], "germanAircraft": []}
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_id: Variant in units:
		if not units[raw_id] is Dictionary:
			continue
		var id := str(raw_id)
		var unit: Dictionary = units[raw_id]
		var profile := _unit_profile(game, unit)
		if _is_german_regiment(unit, profile):
			var counts := _ground_step_counts(unit, profile)
			baseline.germanRegiments.append({"id": id, "printedSteps": int(counts.printedSteps),
				"initialSteps": int(counts.steps)})
		if _is_partisan(unit, profile):
			baseline.partisans.append(id)
		if str(unit.get("side", "")) == "soviet" and str(profile.get("type", "")) == "Cav Div":
			baseline.cavalryDivisions.append(id)
	var aircraft: Dictionary = state.get("aircraft", {}) if state.get("aircraft") is Dictionary else {}
	for raw_id: Variant in aircraft:
		if not aircraft[raw_id] is Dictionary:
			continue
		var plane: Dictionary = aircraft[raw_id]
		if str(plane.get("side", "")) != "axis":
			continue
		var profile := _unit_profile(game, plane)
		if str(profile.get("nation", "")) != "Ge":
			continue
		baseline.germanAircraft.append({"id": str(raw_id), "initialSteps": _air_steps(plane)})
	return baseline


static func _victory_facts(state: Dictionary, game: Dictionary) -> Dictionary:
	var baseline: Dictionary = state.get("vpBaseline", {}) if state.get("vpBaseline") is Dictionary else {}
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var dead_ids := {}
	var dead: Variant = state.get("deadPile", [])
	if dead is Array:
		for raw: Variant in (dead as Array):
			if raw is Dictionary and str((raw as Dictionary).get("id", "")) != "":
				dead_ids[str((raw as Dictionary).id)] = true

	var air_initial := 0
	var air_live := 0
	var raw_aircraft: Variant = baseline.get("germanAircraft", [])
	if raw_aircraft is Array:
		for raw: Variant in (raw_aircraft as Array):
			if not raw is Dictionary:
				continue
			var entry: Dictionary = raw
			air_initial += int(entry.get("initialSteps", 0))
			var plane: Variant = _live_aircraft(state, str(entry.get("id", "")))
			if plane is Dictionary:
				air_live += _air_steps(plane)
	var air_lost := maxi(0, air_initial - air_live)

	var regiment_initial := 0
	var regiment_live := 0
	var raw_regiments: Variant = baseline.get("germanRegiments", [])
	if raw_regiments is Array:
		for raw: Variant in (raw_regiments as Array):
			if not raw is Dictionary:
				continue
			var entry: Dictionary = raw
			regiment_initial += int(entry.get("initialSteps", 0))
			var id := str(entry.get("id", ""))
			if units.has(id) and units[id] is Dictionary:
				regiment_live += _live_ground_steps(units[id], entry)
	var regiment_lost := maxi(0, regiment_initial - regiment_live)

	var partisans_destroyed := 0
	var raw_partisans: Variant = baseline.get("partisans", [])
	if raw_partisans is Array:
		for raw: Variant in (raw_partisans as Array):
			if dead_ids.has(str(raw)):
				partisans_destroyed += 1
	var cavalry_destroyed := 0
	var raw_cavalry: Variant = baseline.get("cavalryDivisions", [])
	if raw_cavalry is Array:
		for raw: Variant in (raw_cavalry as Array):
			if dead_ids.has(str(raw)):
				cavalry_destroyed += 1

	var config: Dictionary = game.runtime.get("objectiveHexes", {}) \
		if game.runtime.get("objectiveHexes") is Dictionary else {}
	var gorodok := _hex(game, str(config.get("gorodok", "C41.17")))
	var control: Dictionary = state.get("control", {}) if state.get("control") is Dictionary else {}
	var holder := str(control.get(gorodok, "axis"))
	var axis_at := false
	var soviet_at := false
	for raw_unit: Variant in units.values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("hex", "")) != gorodok:
			continue
		if str(unit.get("side", "")) == "axis":
			axis_at = true
		elif str(unit.get("side", "")) == "soviet":
			soviet_at = true
	if soviet_at and not axis_at:
		holder = "soviet"
	elif axis_at and not soviet_at:
		holder = "axis"
	var soviet_controls_gorodok := holder == "soviet"
	var gorodok_trace := false
	if not soviet_controls_gorodok:
		gorodok_trace = _supply_network(state, "axis", game).has_trace(gorodok, "wheel")
	return {
		"germanAirStepsLost": air_lost,
		"germanRegimentStepsLost": regiment_lost,
		"partisansDestroyed": partisans_destroyed,
		"cavalryDivisionsDestroyed": cavalry_destroyed,
		"gorodokSovietControlled": soviet_controls_gorodok,
		"gorodokAxisTrace": gorodok_trace,
	}


static func _is_german_regiment(unit: Dictionary, profile: Dictionary) -> bool:
	if str(unit.get("side", "")) != "axis" or str(profile.get("nation", "")) != "Ge":
		return false
	var text := "%s %s %s" % [str(profile.get("type", "")), str(unit.get("ref", "")),
		str(unit.get("src", ""))]
	text = text.to_lower()
	return text.contains("rgt") or text.contains("regiment")


static func _is_partisan(unit: Dictionary, profile: Dictionary) -> bool:
	var text := ("%s %s" % [str(unit.get("ref", "")), str(profile.get("type", ""))]).to_lower()
	return text.contains("partisan")


static func _ground_step_counts(unit: Dictionary, profile: Dictionary) -> Dictionary:
	var printed_re := float(unit.get("printedRe", 0.0))
	if printed_re <= 0.0:
		var raw_re := str(profile.get("RE", ""))
		printed_re = float(raw_re) if raw_re.is_valid_float() else 1.0
	if printed_re <= 0.0:
		printed_re = 1.0
	var printed_steps := maxi(1, int(ceili(printed_re)))
	return {"printedSteps": printed_steps,
		"steps": maxi(0, printed_steps - int(unit.get("stepsLost", 0)))}


static func _live_ground_steps(unit: Dictionary, entry: Dictionary) -> int:
	if unit.has("steps") and str(unit.get("steps", "")) != "":
		return maxi(0, int(unit.steps))
	var printed := int(entry.get("printedSteps", 0))
	if printed <= 0:
		return int(entry.get("initialSteps", 0))
	return maxi(0, printed - int(unit.get("stepsLost", 0)))


static func _air_steps(plane: Dictionary) -> int:
	if plane.has("steps") and str(plane.get("steps", "")) != "":
		return maxi(0, int(plane.steps))
	var lost := int(plane.get("stepsLost", 0))
	if not plane.has("stepsLost") and bool(plane.get("reduced", false)):
		lost = 1
	return maxi(0, 2 - lost)


static func _live_aircraft(state: Dictionary, id: String) -> Variant:
	var aircraft: Dictionary = state.get("aircraft", {}) if state.get("aircraft") is Dictionary else {}
	if aircraft.has(id) and aircraft[id] is Dictionary:
		return aircraft[id]
	var off_map: Variant = state.get("airOffMap", [])
	if off_map is Array:
		for raw: Variant in (off_map as Array):
			if raw is Dictionary and str((raw as Dictionary).get("id", "")) == id:
				return raw
	elif off_map is Dictionary and (off_map as Dictionary).has(id):
		return (off_map as Dictionary)[id]
	return null


## TFB §2.4c + 剧本 5：轴心每回合 2 SP 放到任意处于追溯补给的 HQ，并掷 1D6 抽 1 个 Alert 单位。
static func _apply_axis_reinforcement(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if side != "axis" or str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("tfb:reinforcement-window", "只能在轴心增援阶段执行")
	var config: Dictionary = state.get("axisReinforcementConfig", {}) if state.get("axisReinforcementConfig") is Dictionary else {}
	if config.is_empty():
		return Result.failure("tfb:reinforcement-config", "本剧本没有轴心增援配额")
	var status := _axis_reinforcement_status(state)
	var raw_hex := str(action.get("hex", ""))
	var hex := raw_hex if _in_play(game, raw_hex) else _hex(game, raw_hex)
	var legal: Array = state.get("axisReinforcementHqs", []) if state.get("axisReinforcementHqs") is Array else []
	if not legal.has(hex):
		return Result.failure("tfb:reinforcement-hq", "只能放在处于追溯补给中的 HQ")
	match str(action.type):
		"tfb-reinforce-sp":
			var total := int(config.get("sp", 0))
			var amount := int(action.get("sp", 1))
			var remaining := maxi(0, total - int(status.sp))
			if amount < 1 or amount > remaining:
				return Result.failure("tfb:reinforcement-sp", "本回合可放置的 SP 不足")
			_deposit(state, "axis", hex, amount * 4)
			status.sp = int(status.sp) + amount
			return Result.success(state)
		"tfb-reinforce-alert":
			if int(status.alerts) >= int(config.get("alertDraws", 0)):
				return Result.failure("tfb:reinforcement-alert", "本回合 Alert 单位已抽取")
			var rolled := Rng.roll_die(state.rng)
			if not rolled.ok:
				return rolled
			var die := int(rolled.value.value)
			var die_pools: Dictionary = state.get("alertDiePools", {}) if state.get("alertDiePools") is Dictionary else {}
			var pool_name := str(die_pools.get(str(die), ""))
			var active_pools: Dictionary = state.get("alertPools", {}) if state.get("alertPools") is Dictionary else {}
			if pool_name.is_empty() or not active_pools.get(pool_name) is Dictionary:
				return Result.failure("tfb:reinforcement-alert-pool", "Alert 掷骰结果没有对应算子池")
			var counts: Dictionary = active_pools[pool_name]
			var candidates := _pool_candidates(counts)
			if candidates.is_empty():
				return Result.failure("tfb:reinforcement-alert-pool", "对应 Alert 算子池已空")
			var drawn := PoolDraw.draw_without_replacement(rolled.value.rng, candidates, 1)
			if not drawn.ok:
				return drawn
			var entry: Dictionary = drawn.value.draws[0]
			var ref: String = str(entry.item)
			if not game.data.counters.has(ref) or not (game.data.counters[ref] as Dictionary).get("definition") is Dictionary:
				return Result.failure("tfb:reinforcement-alert-pool", "Alert 算子池引用了不存在的算子：%s" % ref)
			var counter: Dictionary = game.data.counters[ref]
			var id := "%s:alert:%d" % [str(state.scenarioId), (state.alertDraws as Array).size() + 1]
			state.units[id] = Counter.ground({"id": id, "ref": ref, "definition": counter.definition.id,
				"sourceWork": counter.sourceWork, "side": "axis", "hex": hex, "mapGroup": "tfb",
				"reduced": false, "organic": false}, counter.definition)
			counts[ref] = int(counts[ref]) - 1
			active_pools[pool_name] = counts
			state.alertPools = active_pools
			if pool_name == "pg_ag":
				state.alertCandidates = _pool_candidates(counts)
			state.rng = drawn.value.rng
			var record := {"die": die, "pool": pool_name, "item": ref, "hex": hex, "unitId": id}
			state.alertDraws.append(record)
			status.alerts = int(status.alerts) + 1
			status.draws.append(record.duplicate(true))
			return Result.success(state)
	return Result.failure("tfb:reinforcement", "无法识别轴心增援动作")


static func _axis_reinforcement_status(state: Dictionary) -> Dictionary:
	var config: Dictionary = state.get("axisReinforcementConfig", {}) if state.get("axisReinforcementConfig") is Dictionary else {}
	if config.is_empty():
		return {}
	var turn := int(state.get("turn", 1))
	var current: Variant = state.get("axisReinforcement", {})
	if not current is Dictionary or int((current as Dictionary).get("turn", -1)) != turn:
		current = {"turn": turn, "sp": 0, "alerts": 0, "draws": []}
		state["axisReinforcement"] = current
	return current


## 处于追溯补给中的轴心 HQ 格；剧本 5 作为 SP 与 Alert 单位的合法放置格。
static func _legal_reinforcement_hqs(state: Dictionary, side: String, game: Dictionary) -> Array:
	## 13.1a：DG 不影响 HQ 特殊功能，处于 DG 的 HQ 仍可在追溯补给中接收增援。
	## 补给网络现行实现对 DG 单位统一跳过，这里只对 HQ 做去 DG 的临时口径。
	var probe := state
	var has_dg_hq := false
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if raw_unit is Dictionary and str((raw_unit as Dictionary).get("side", "")) == side \
				and bool((raw_unit as Dictionary).get("disorganized", false)) \
				and _is_hq_profile(_unit_profile(game, raw_unit)):
			has_dg_hq = true
			break
	if has_dg_hq:
		probe = state.duplicate(true)
		for raw_unit: Variant in (probe.get("units", {}) as Dictionary).values():
			if raw_unit is Dictionary and _is_hq_profile(_unit_profile(game, raw_unit)):
				(raw_unit as Dictionary)["disorganized"] = false
	var network := _supply_network(probe, side, game)
	var seen := {}
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		var hex := str(unit.get("hex", ""))
		if str(unit.get("side", "")) != side or hex.is_empty():
			continue
		if not _is_hq_profile(_unit_profile(game, unit)) or not _in_play(game, hex):
			continue
		if network.has_trace(hex, "wheel"):
			seen[hex] = true
	var out := seen.keys()
	out.sort()
	return out


## 通规动作上下文：只注入作品盘面/单位定义/补给来源；动作判定全部走 L1。
static func _standard_context(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var definitions := _standard_definitions(game)
	var board: Dictionary = game.data.board
	var in_play: Array = []
	var cells := {}
	for raw_hex: Variant in board.hexes:
		var hex := str(raw_hex)
		if not _in_play(game, hex):
			continue
		var row: Dictionary = board.hexes[raw_hex]
		in_play.append(hex)
		var terrains: Array = row.get("terrains_present", [])
		if terrains.is_empty():
			terrains = [str(row.get("terrain", "Open"))]
		cells[hex] = {"terrainsPresent": terrains, "terrain": str(row.get("terrain", "Open"))}
	var normalize := func(id: String, piece: Dictionary) -> Dictionary:
		var unit := _supply_unit(game, id, piece)
		var def: Dictionary = definitions.get(str(unit.get("definitionId", "")), {})
		return StandardProfiles.unit(unit, def)
	var state_for_actions := StandardContext.combat_state(state, normalize)
	var network_cache := {}
	var payment_sources := func(unit: Dictionary, _amount: int = 1, _purpose: String = "combat") -> Array:
		var who := str(unit.get("side", ""))
		if not network_cache.has(who):
			network_cache[who] = _supply_network(state_for_actions, who, game)
		return _payment_sources(state_for_actions, unit, network_cache[who])
	var board_ctx := StandardContext.build_board(in_play, cells, board.neighbors,
		StandardProfiles.features(),
		func(from: String, to: String) -> Dictionary:
			var edge := Topology.edge(board, from, to)
			var terrain := str(edge.get("edge_terrain", "none"))
			var out := {}
			if terrain == "lake":
				out = {"river": "lake"}
			elif terrain == "river":
				out = {"river": "major" if str(edge.get("river_class", "")) == "major" else "minor"}
			if bool(edge.get("rail_present", false)):
				out["rail"] = true
				out["gauge"] = "broad"
			return out,
		func(from: String, to: String, mobility: String) -> Variant:
			var value: Variant = Terrain.movement_cost(game.movementTec, board.hexes.get(to, {}),
				Topology.edge(board, from, to), state.get("weather", {}), mobility, false)
			if value == null or str(value) == "P":
				return null
			if str(value) == "all":
				return 999.0
			return float(value) if value is int or value is float or str(value).is_valid_float() else 1.0,
		func(a: String, b: String) -> int: return HexGrid.distance(a, b),
		func(hex: String, owner: String) -> bool: return _source_hexes(game, owner).has(hex))
	var unit_stats := func(unit: Dictionary) -> Dictionary:
		var def: Dictionary = definitions.get(str(unit.get("definitionId", "")), {})
		var face: Dictionary = (def.get("factors", {}) as Dictionary).get(
			str(unit.get("mode", "combat")), {})
		var effect := Modes.ground_mode_effect(StandardContext.mode_state(unit))
		var can_attack := bool(unit.get("attackCapable", false)) and float(face.get("attack", 0.0)) > 0.0 \
			and bool(effect.get("canAttack", true))
		return {"ar": int(round(float(face.get("ar", 0.0)) * float(effect.get("actionRatingFactor", 1.0))
			+ float(effect.get("actionRatingModifier", 0.0)))), "canAttack": can_attack,
			"canBarrage": bool(effect.get("canBarrage", true)),
			"barrage": float(face.get("barrage", 0.0)), "range": int(face.get("range", 0.0)),
			"printedRe": float(unit.get("printedRe", 1.0)),
			"remainingSteps": int(unit.get("steps", maxi(1, int(unit.get("printedSteps", 1))))),
			"usedRe": int(unit.get("usedRe", 0)),
			"independentRe": unit.get("independentRe", def.get("independentRe", false)) == true,
			"barrageFactor": float(effect.get("barrageFactor", 1.0))}
	return {
		"state": state_for_actions,
		"actor": side,
		"definitions": definitions,
		"aircraftDefinitions": definitions,
		"board": board_ctx,
		"unitStats": unit_stats,
		"modeState": func(unit: Dictionary) -> Dictionary: return StandardContext.mode_state(unit),
		"paymentSources": payment_sources,
		"canUseSource": func(who: String, unit_hex: String, source_hex: String) -> bool:
			if not network_cache.has(who):
				network_cache[who] = _supply_network(state_for_actions, who, game)
			return network_cache[who].can_use_dump(unit_hex, source_hex, "wheel", ""),
		"missionRefusal": func(details: Dictionary) -> Variant:
			var facts: Dictionary = details.duplicate(true)
			var weather_now: Dictionary = state.get("weather", {}) if state.get("weather") is Dictionary else {}
			facts["airWeather"] = str(weather_now.get("flight", facts.get("airWeather", "")))
			facts["phasing"] = str(state_for_actions.get("phasing", ""))
			var types: Array = []
			for raw_id: Variant in details.get("aircraftIds", []):
				var plane: Dictionary = (state_for_actions.get("units", {}) as Dictionary).get(
					str(raw_id), {})
				var def: Dictionary = definitions.get(str(plane.get("definitionId", "")), {})
				types.append(_aircraft_model(def))
			facts["aircraftType"] = types[0] if types.size() == 1 else (""
				if types.is_empty() else "__mixed__")
			return Operations.air_refusal(facts),
		"railGaugeBySide": {"axis": "standard", "soviet": "broad"},
		"barrageTable": func(id: String) -> Dictionary: return StandardContext.shared_barrage_table(id),
		"fortLevel": func(_hex: String) -> int:
			var hh: Dictionary = state.get("hedgehogs", {}) if state.get("hedgehogs") is Dictionary else {}
			var row: Variant = hh.get(_hex, 0)
			return int((row as Dictionary).get("level", 0)) if row is Dictionary else int(row),
		"normalizeHex": func(raw: String) -> String:
			return raw if board.hexes.has(raw) else _hex(game, raw),
		"canAct": func(unit: Dictionary) -> bool:
			return state.cursor.phase == Phase.MOVEMENT and not state.get("spent", {}).has(
				str(unit.get("id", ""))) and str(unit.get("hex", "")) != "",
	}


## TFB 专规按型号（Ju.87D / Hs.129）判低空扫射；档案 number 形如 "Ju.87D (Lf6)"，
## 与通规内部 air_type（F/T/Tpt）分开取用，避免把 F/T 误当型号。
static func _aircraft_model(definition: Dictionary) -> String:
	var raw := str(definition.get("number", "")).strip_edges()
	if raw == "":
		raw = str(definition.get("name", definition.get("aircraftType", ""))).strip_edges()
	var cut := raw.find(" (")
	if cut > 0:
		raw = raw.substr(0, cut).strip_edges()
	return raw


static func _standard_definitions(game: Dictionary) -> Dictionary:
	if game.has("_standardDefinitions"):
		return game["_standardDefinitions"]
	var definitions := {}
	for raw_ref: Variant in game.data.counters:
		var ref := str(raw_ref)
		var wrapper: Dictionary = game.data.counters[raw_ref]
		var profile: Dictionary = wrapper.get("definition", {}) if wrapper.get("definition") is Dictionary else {}
		if profile.is_empty():
			continue
		var standardized := StandardProfiles.definition(profile, {"id": ref,
			"category": str(profile.get("combat_category", ""))})
		if ref.to_lower().contains("rail repair"):
			for key: String in ["abilities", "ability"]:
				var list: Array = standardized.get(key, []) if standardized.get(key) is Array else []
				if not list.has("rail_repair"):
					list.append("rail_repair")
				standardized[key] = list
		definitions[ref] = standardized
	game["_standardDefinitions"] = definitions
	return definitions


static func _source_hexes(game: Dictionary, side: String) -> Array:
	var result: Array = []
	var supply: Dictionary = game.data.setup.get("supply", {}) if game.data.setup.get("supply") is Dictionary else {}
	for raw_printed: Variant in supply.get("%s_supply_sources" % side, []):
		var hex := _hex(game, str(raw_printed))
		if _in_play(game, hex) and not result.has(hex):
			result.append(hex)
	return result


static func _apply_supply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var options := _supply_options(state, side, game)
	match str(action.type):
		"supply-choose":
			return SupplyPhase.choose(state, side, str(action.get("hex", "")),
				str(action.get("source", "")), options)
		"supply-assign":
			var raw_losses: Variant = action.get("losses", {})
			if not raw_losses is Dictionary:
				return Result.failure("tfb:supply-assign", "步损分配格式无效")
			var losses := {}
			for raw_id: Variant in raw_losses:
				losses[str(raw_id)] = int((raw_losses as Dictionary)[raw_id])
			return SupplyPhase.assign(state, side, losses, options)
		"supply-recover":
			return SupplyPhase.recover(state, side, options)
		"supply-forage":
			return SupplyPhase.forage(state, side, str(action.get("hqId", "")), options)
		"complete-phase":
			return SupplyPhase.finish(state, side, options)
	return Result.failure("tfb:supply-command", "当前补给窗口不能执行该命令")


static func _supply_options(state: Dictionary, _side: String, game: Dictionary) -> Dictionary:
	var cache := {}
	var definitions := _supply_definitions(game)
	return {
		"errorNamespace": "tfb",
		"definitions": definitions,
		"cache": cache,
		"normalizeUnit": func(id: String, piece: Dictionary) -> Dictionary:
			return _supply_unit(game, id, piece),
		"networkFor": func(who: String) -> Variant:
			if not cache.has(who):
				cache[who] = _supply_network(state, who, game)
			return cache[who],
		"paymentSources": func(unit: Dictionary, _amount: int = 0) -> Array:
			var who := str(unit.get("side", ""))
			if not cache.has(who):
				cache[who] = _supply_network(state, who, game)
			return _payment_sources(state, unit, cache[who]),
		"unitStats": func(unit: Dictionary) -> Dictionary:
			return {"ar": int(unit.get("actionRating", 0))},
	}


static func _supply_definitions(game: Dictionary) -> Dictionary:
	var definitions := {}
	for raw_ref: Variant in game.data.counters:
		var ref := str(raw_ref)
		var wrapper: Dictionary = game.data.counters[raw_ref]
		var profile: Dictionary = (wrapper.get("definition", {}) as Dictionary).duplicate(true)
		var range := _hq_throw_range(profile, "combat")
		if range > 0:
			profile["throwRange"] = range
		definitions[ref] = profile
	return definitions


static func _supply_unit(game: Dictionary, id: String, piece: Dictionary) -> Dictionary:
	var unit: Dictionary = piece.duplicate(true)
	unit["id"] = id
	var ref := str(unit.get("ref", ""))
	var wrapper: Dictionary = game.data.counters.get(ref, {})
	var profile: Dictionary = wrapper.get("definition", {}) if wrapper.get("definition") is Dictionary else {}
	unit["definitionId"] = ref
	unit["name"] = str(profile.get("name", unit.get("name", ref)))
	var printed_re := float(unit.get("printedRe", 0.0))
	if printed_re <= 0.0:
		var raw_re := str(profile.get("RE", ""))
		printed_re = float(raw_re) if raw_re.is_valid_float() else 1.0
	var printed_steps := maxi(1, int(ceili(printed_re)))
	unit["printedRe"] = printed_re
	unit["printedSteps"] = printed_steps
	unit["steps"] = maxi(0, printed_steps - int(unit.get("stepsLost", 0)))
	## 3.3a：方面军 HQ 是不可消灭的轨道标记，不按普通战斗单位参加补给评估与断补损耗。
	if str(profile.get("type", "")) == "Front":
		unit["combat"] = false
	unit["actionRating"] = 0 if _is_hq_profile(profile) else _action_rating(profile, str(unit.get("mode", "combat")))
	return unit


static func _action_rating(profile: Dictionary, mode: String) -> int:
	var front: Dictionary = profile.get("front", {}) if profile.get("front") is Dictionary else {}
	var back: Dictionary = profile.get("back", {}) if profile.get("back") is Dictionary else {}
	var face := back if mode == "move" else front
	var raw := str(face.get("AR", ""))
	return int(raw) if raw.is_valid_int() else 0


static func _is_hq_profile(profile: Dictionary) -> bool:
	if str(profile.get("type", "")) in ["HQ", "Army", "Corps", "Front", "Pz Corps", "Reserve Corps",
			"Corps HQ", "Pz Army", "Army Group HQ"]:
		return true
	var radius: Variant = profile.get("command_radius", null)
	return (radius is int or radius is float) and int(radius) > 0


static func _hq_throw_range(profile: Dictionary, mode: String) -> int:
	var kind := str(profile.get("type", ""))
	## 3.3a：方面军 HQ 只有 10 格指挥半径（data.command_radius），它不是普通投送范围。
	if kind == "Front":
		return 0
	if not _is_hq_profile(profile):
		return 0
	var front: Dictionary = profile.get("front", {}) if profile.get("front") is Dictionary else {}
	var back: Dictionary = profile.get("back", {}) if profile.get("back") is Dictionary else {}
	var face := back if mode == "move" else front
	var raw := str(face.get("hq_range", ""))
	if raw.is_valid_int():
		return int(raw)
	if raw.contains("-") and raw.get_slice("-", 0).is_valid_int():
		return int(raw.get_slice("-", 0))
	## 数据把普通 HQ 正面印值（如 8-0 的投送范围 8）记在 command_radius；
	## 移动面印值只在 back.note 保留（如“背面 5-10”），供移动面读取。
	if mode == "move":
		var note := str(face.get("note", ""))
		var marker := note.find("背面")
		if marker >= 0:
			var head := note.substr(marker + 2).strip_edges().get_slice("-", 0).strip_edges()
			if head.is_valid_int():
				return int(head)
	var radius: Variant = profile.get("command_radius", 0)
	if radius is int or radius is float:
		return int(radius)
	return 0


static func _supply_network(state: Dictionary, side: String, game: Dictionary) -> RefCounted:
	var board: Dictionary = game.data.board
	var sources: Array = []
	var supply: Dictionary = game.data.setup.get("supply", {}) if game.data.setup.get("supply") is Dictionary else {}
	for raw_printed: Variant in supply.get("%s_supply_sources" % side, []):
		var hex := _hex(game, str(raw_printed))
		if _in_play(game, hex):
			sources.append(hex)
	var hqs: Array = []
	var fronts: Array = []
	for raw_piece: Variant in state.units.values():
		if not raw_piece is Dictionary:
			continue
		var unit: Dictionary = raw_piece
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "" \
				or not _in_play(game, str(unit.get("hex", ""))) or unit.get("disorganized", false):
			continue
		var profile: Dictionary = _unit_profile(game, unit)
		var kind := str(profile.get("type", ""))
		if kind == "Front":
			var radius := int(profile.get("command_radius", 0))
			if radius > 0:
				fronts.append({"id": str(unit.get("id", "")), "hex": str(unit.get("hex", "")),
					"radius": radius})
			continue
		var range := _hq_throw_range(profile, str(unit.get("mode", "combat")))
		if range > 0:
			hqs.append({"id": str(unit.get("id", "")), "hex": str(unit.get("hex", "")),
				"throwRange": range, "mobility": "wheel", "army": kind == "Army"})
	## 尚未建立控制权模型：全部在盘格作为本方控制，先保证 3.3a 外无敌人格的卸车判定可用（P4 补控制权）。
	var controlled: Array = []
	for hex: String in board.hexes:
		if _in_play(game, hex):
			controlled.append(hex)
	## 3.3a-E：在连通苏轨的方面军 HQ 10 格指挥半径内的集团军 HQ，可从方面军 HQ 格取补给。
	if not fronts.is_empty():
		var rail_hexes := _rail_reachable(game, board, sources)
		var valid_fronts := fronts.filter(func(row: Dictionary) -> bool: return rail_hexes.has(str(row.hex)))
		if not valid_fronts.is_empty():
			var base := SupplyNetworkActions.build(_supply_context(state, side, game, board, sources, controlled, []))
			var covered := {}
			for front: Dictionary in valid_fronts:
				var front_hex := str(front.hex)
				if not base.eligible(front_hex):
					continue
				for reached: String in _command_radius_hexes(state, game, board, base, front_hex, int(front.radius)):
					covered[reached] = true
			for hq: Dictionary in hqs:
				if bool(hq.get("army", false)) and covered.has(str(hq.hex)):
					hq["selfContained"] = true
	for hq: Dictionary in hqs:
		hq.erase("army")
	return SupplyNetworkActions.build(_supply_context(state, side, game, board, sources, controlled, hqs))


static func _supply_context(state: Dictionary, side: String, game: Dictionary, board: Dictionary,
		sources: Array, controlled: Array, hqs: Array) -> Dictionary:
	return {
		"state": state,
		"side": side,
		"board": {"neighbors": board.neighbors},
		"hasHex": func(hex: String) -> bool: return _in_play(game, hex),
		"neighborsOf": func(hex: String) -> Array: return board.neighbors.get(hex, []),
		"traceCost": func(from: String, to: String, mobility: String) -> Variant:
			return Terrain.movement_cost(game.movementTec, board.hexes.get(to, {}),
				Topology.edge(board, from, to), state.get("weather", {}), mobility, false),
		"detrainable": func(hex: String) -> bool:
			return str(board.hexes.get(hex, {}).get("city_level", "")) in ["Village", "Minor City", "Major City"],
		"roadCanTrace": func(from: String, to: String) -> bool: return _edge_line_open(board, from, to, "road_present"),
		"railCanTrace": func(from: String, to: String) -> bool: return _edge_line_open(board, from, to, "rail_present"),
		"sources": sources,
		"controlled": controlled,
		"headquarters": hqs,
		"extenders": [],
	}


## 方面军 HQ 3.3a-A：沿苏轨连通回本方补给源的格集合（10 格自动换轨等细节归 P4）。
static func _rail_reachable(game: Dictionary, board: Dictionary, sources: Array) -> Dictionary:
	var seen := {}
	var queue: Array = []
	for source: String in sources:
		if not seen.has(source):
			seen[source] = true
			queue.append(source)
	var index := 0
	while index < queue.size():
		var current := str(queue[index])
		index += 1
		for raw_next: Variant in board.neighbors.get(current, []):
			var next := str(raw_next)
			if seen.has(next) or not _in_play(game, next):
				continue
			if not _edge_line_open(board, current, next, "rail_present"):
				continue
			seen[next] = true
			queue.append(next)
	return seen


## 方面军 HQ 3.3a-E：10 格指挥半径按格数延伸，不入敌战斗格/未抵消 EZOC/轮式不可入格。
static func _command_radius_hexes(state: Dictionary, game: Dictionary, board: Dictionary,
		base: Variant, origin: String, radius: int) -> Dictionary:
	var seen := {origin: 0}
	var queue: Array = [origin]
	var index := 0
	while index < queue.size():
		var current := str(queue[index])
		index += 1
		var depth := int(seen[current])
		if depth >= radius:
			continue
		for raw_next: Variant in board.neighbors.get(current, []):
			var next := str(raw_next)
			if seen.has(next) or not base.allows(next, "wheel"):
				continue
			var cost: Variant = Terrain.movement_cost(game.movementTec, board.hexes.get(next, {}),
				Topology.edge(board, current, next), state.get("weather", {}), "wheel", false)
			if cost == null:
				continue
			seen[next] = depth + 1
			queue.append(next)
	return seen


static func _edge_line_open(board: Dictionary, from: String, to: String, key: String) -> bool:
	var edge := Topology.edge(board, from, to)
	if edge.is_empty() or not edge.get(key, false):
		return false
	if edge.get("edge_terrain", "none") in ["blocked", "lake"]:
		return false
	return edge.get("edge_terrain", "none") != "river" or edge.get("bridge", false)


static func _unit_profile(game: Dictionary, unit: Dictionary) -> Dictionary:
	var wrapper: Variant = game.data.counters.get(str(unit.get("ref", "")), {})
	if wrapper is Dictionary and (wrapper as Dictionary).get("definition") is Dictionary:
		return (wrapper as Dictionary)["definition"]
	return {}


static func _payment_sources(state: Dictionary, unit: Dictionary, network: Variant) -> Array:
	var rows: Array = []
	if network == null or str(unit.get("hex", "")) == "":
		return rows
	var side := str(unit.get("side", ""))
	var unit_id := str(unit.get("id", ""))
	var hex := str(unit.get("hex", ""))
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	for raw_id: Variant in dumps:
		if not dumps[raw_id] is Dictionary:
			continue
		var dump: Dictionary = dumps[raw_id]
		if str(dump.get("side", "")) != side or int(dump.get("tokens", 0)) <= 0:
			continue
		if network.can_use_dump(hex, str(dump.get("hex", "")), "wheel", unit_id):
			rows.append({"id": str(raw_id), "hex": str(dump.get("hex", "")),
				"tokens": int(dump.get("tokens", 0))})
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_id: Variant in units:
		if not units[raw_id] is Dictionary:
			continue
		var carrier: Dictionary = units[raw_id]
		if str(carrier.get("side", "")) != side or str(raw_id) == unit_id \
				or int(carrier.get("cargo", 0)) <= 0:
			continue
		if network.can_use_dump(hex, str(carrier.get("hex", "")), "wheel", unit_id):
			rows.append({"id": str(raw_id), "hex": str(carrier.get("hex", "")),
				"tokens": int(carrier.get("cargo", 0))})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return rows


static func _alert_pool_counts(counters: Dictionary, placed: Array) -> Dictionary:
	var parsed := JsonFile.read(Opening.ROOT + "data/alert-pools.json")
	if not parsed.ok:
		return parsed
	var doc: Dictionary = parsed.value.document
	var raw_pools: Variant = doc.get("pools", {})
	if not raw_pools is Dictionary:
		return Result.failure("tfb:alert-pool", "预警算子池数据无效")
	var pools := {}
	for raw_name: Variant in (raw_pools as Dictionary).keys():
		var name := str(raw_name)
		var raw_counts: Variant = (raw_pools as Dictionary)[raw_name].get("counts", {}) \
			if (raw_pools as Dictionary)[raw_name] is Dictionary else {}
		if not raw_counts is Dictionary:
			return Result.failure("tfb:alert-pool", "预警算子池缺少 counts：%s" % name)
		var checked := {}
		for raw_ref: Variant in (raw_counts as Dictionary).keys():
			var ref := str(raw_ref)
			var count: Variant = (raw_counts as Dictionary)[raw_ref]
			var definition: Dictionary = counters.get(ref, {}).get("definition", {})
			if not definition.get("alert_pool", false) or int(count) < 0 or count != int(count):
				return Result.failure("tfb:alert-pool", "预警算子池与算子库或初设不符：%s" % ref)
			checked[ref] = int(count)
		pools[name] = checked
	for raw_unit: Variant in placed:
		if not raw_unit is Dictionary:
			continue
		var ref := str((raw_unit as Dictionary).get("ref", ""))
		for pool_name: Variant in pools.keys():
			var counts: Dictionary = pools[pool_name]
			if counts.has(ref):
				counts[ref] = int(counts[ref]) - 1
				if int(counts[ref]) < 0:
					return Result.failure("tfb:alert-pool", "初设预警算子超出算子池：%s" % ref)
	var die_pools := {}
	var raw_die: Variant = doc.get("diePools", {})
	if not raw_die is Dictionary:
		return Result.failure("tfb:alert-pool", "预警算子池缺少 diePools")
	for raw_face: Variant in (raw_die as Dictionary).keys():
		var pool_name := str((raw_die as Dictionary)[raw_face])
		if not pools.has(pool_name):
			return Result.failure("tfb:alert-pool", "预警掷骰表引用未知算子池：%s" % pool_name)
		die_pools[str(raw_face)] = pool_name
	return Result.success({"pools": pools, "diePools": die_pools})


static func _pool_candidates(counts: Dictionary) -> Array:
	var candidates := []
	var refs := counts.keys()
	refs.sort()
	for raw_ref: Variant in refs:
		var ref := str(raw_ref)
		for _copy in int(counts[raw_ref]):
			candidates.append(ref)
	return candidates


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
