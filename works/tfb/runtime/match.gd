extends RefCounted

## TFB 剧本提供初设、天气和专用到达。布设与阶段交接走通规。
const Opening := preload("res://works/tfb/runtime/opening.gd")
const Weather := preload("res://works/tfb/rules/weather.gd")
const Operations := preload("res://works/tfb/rules/operations.gd")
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


static func standard_options(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var ctx := _standard_context(state, side, game)
	return StandardPhaseActions.options(ctx.state, side, ctx)


static func apply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	if Turn.actor(state) != side or side.is_empty():
		return Result.failure("turn:actor", "当前由另一方执行")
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
			_hex(game, str(action.get("target", ""))), _board(game), phase)
		if not planned.ok:
			return planned
		ActionSupport.apply_patch_to_work(state, planned.value.patch)
		return Result.success(state)
	if StandardPhaseActions.handles(str(action.type)):
		return StandardPhaseActions.apply(state, side, action, _standard_context(state, side, game))
	if action.type == "complete-phase":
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
	if phase not in [Phase.AIRCRAFT_REFIT, Phase.REINFORCEMENT, Phase.REACTION,
			Phase.COMBAT, Phase.EXPLOITATION, Phase.CLEANUP]:
		return Result.failure("tfb:phase", "当前阶段不能收口")
	var finished := StandardPhaseState.finish_phase(state, side, {"onTurnEnd": func(_s: Dictionary) -> Dictionary:
		return Result.success(null)})
	if not finished.ok:
		return finished
	return Result.success(state)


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
		var can_attack := bool(unit.get("attackCapable", false)) and float(face.get("attack", 0.0)) > 0.0
		return {"ar": int(round(float(face.get("ar", 0.0)) * float(effect.get("actionRatingFactor", 1.0))
			+ float(effect.get("actionRatingModifier", 0.0)))), "canAttack": can_attack}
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
		definitions[ref] = StandardProfiles.definition(profile, {"id": ref,
			"category": str(profile.get("combat_category", ""))})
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
