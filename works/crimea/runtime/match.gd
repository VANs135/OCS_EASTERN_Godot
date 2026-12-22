extends RefCounted

## Crimea：把印刷初设与首个玩家的整备、增援窗口交给通规状态机。
const Opening := preload("res://works/crimea/runtime/opening.gd")
const Catalog := preload("res://works/crimea/data/catalog.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Result := preload("res://scripts/core/result.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")
const Turn := preload("res://scripts/rules/series/turn_machine.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Setup := preload("res://scripts/rules/series/setup_placement.gd")
const Counter := preload("res://scripts/data/counter_movement.gd")
const Movement := preload("res://scripts/rules/series/ground_movement.gd")
const GroundMove := preload("res://scripts/rules/series/actions/ground_move_actions.gd")
const ActionSupport := preload("res://scripts/rules/series/actions/action_support.gd")
const SupplyPhase := preload("res://scripts/rules/series/supply_phase_state.gd")
const SupplyNetworkActions := preload("res://scripts/rules/series/actions/supply_network_actions.gd")
const Terrain := preload("res://works/crimea/rules/terrain.gd")
const Weather := preload("res://works/crimea/rules/weather.gd")
const StandardPhaseState := preload("res://scripts/rules/series/standard_phase_state.gd")
const StandardPhaseActions := preload("res://scripts/rules/series/standard_phase_actions.gd")
const StandardContext := preload("res://scripts/rules/series/standard_context.gd")
const StandardProfiles := preload("res://scripts/rules/series/standard_profiles.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")


static func open(scenario_id: String, seed: int, series_options: Dictionary = {}) -> Dictionary:
	var opened := Opening.prepare(scenario_id, seed, series_options)
	if not opened.ok:
		return opened
	var config := JsonFile.read(Catalog.ROOT + "scenarios/%s/runtime.json" % scenario_id)
	if not config.ok:
		return Result.failure("crimea:runtime-scenario", "该剧本的回合入口尚未装配")
	var game: Dictionary = opened.value
	game["runtime"] = config.value.document
	var state: Dictionary = game.record.state
	state["firstChooser"] = game.runtime.firstChooser
	state["openingAirbases"] = {}
	state["dumps"] = {}
	state["openingSupply"] = {}
	for piece: Dictionary in state.markers:
		var ref := str(piece.ref)
		if ref.begins_with("Airbase Strength "):
			state.openingAirbases[piece.hex] = {"side": piece.side, "level": int(ref.get_slice(" ", 2))}
	for row: Dictionary in game.scenario.setup.pools.get("supply", []):
		state.openingSupply[row.side] = int(row.sp)
	for id: String in state.units:
		var piece: Dictionary = state.units[id]
		state.units[id] = Counter.ground(piece, game.unitDefinitions[piece.unitId].profile)
	var breakdown := _initial_breakdown(game)
	state["breakdownPool"] = breakdown.pool
	state["breakdownTemplates"] = breakdown.templates
	state["breakdownSerial"] = {}
	return Result.success(game)


static func standard_options(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	if str(state.get("outcome", "")) != "":
		return {}
	var ctx := _standard_context(state, side, game)
	return StandardPhaseActions.options(ctx.state, side, ctx)


static func apply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	if Turn.actor(state) != side or side.is_empty():
		return Result.failure("turn:actor", "当前由另一方执行")
	if str(state.get("outcome", "")) != "":
		return Result.failure("crimea:finished", "对局已结束")
	if str(state.kind) == "setup":
		return _setup(state, side, action, game)
	if str(state.kind) == "opening-first":
		if action.type == "choose-opening-first":
			return Turn.choose_opening_first(state, side, str(action.get("choice", "")))
		return Result.failure("crimea:command", "当前窗口不能执行该命令")
	if str(state.kind) != "playing":
		return Result.failure("crimea:command", "当前窗口不能执行该命令")
	StandardPhaseState.sync_cursor(state)
	var phase: String = state.cursor.phase
	if action.type == "complete-phase":
		var due := StandardPhaseActions.begin_breakdown_phase_end(state, side, _standard_context(state, side, game))
		if not due.is_empty():
			return Result.failure("crimea:breakdown-absorb", "20.0d：阶段结束前须先吸收同格拆分单位")
	if phase == Phase.SUPPLY:
		return _apply_supply(state, side, action, game)
	if action.type == "move-ground":
		var planned := GroundMove.plan_move(state, side, str(action.get("unitId", "")),
			MapData.normalize_hex(str(action.get("target", ""))), _board(game), phase,
			_standard_context(state, side, game))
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
	return Result.failure("crimea:command", "当前窗口不能执行该命令")


static func plan_movement(state: Dictionary, side: String, id: String, game: Dictionary) -> Dictionary:
	return Movement.plan(state, side, id, _board(game))


static func _on_turn_end(state: Dictionary, game: Dictionary) -> Dictionary:
	var total := int(game.scenario.manifest.setup.turns)
	var turn := int(state.get("turn", 1))
	if turn > total:
		state["turn"] = total
		return _settle_terminal(state, game)
	var dates: Array = game.scenario.turnDates
	if turn - 1 < 0 or turn - 1 >= dates.size():
		return Result.failure("crimea:turn-date", "缺少第 %d 回合的剧本日期" % turn)
	var date := str(dates[turn - 1])
	var ground_die := Rng.roll_die(state.rng)
	if not ground_die.ok:
		return ground_die
	var flight_die := Rng.roll_die(ground_die.value.rng)
	if not flight_die.ok:
		return flight_die
	var rolled := Weather.weather_for_turn(date, {}, int(ground_die.value.value), int(flight_die.value.value))
	if not rolled.ok:
		return rolled
	var ice := Weather.advance_ice(state.get("ice", {}), turn, rolled.value)
	if not ice.ok:
		return ice
	state.rng = flight_die.value.rng
	state["date"] = date
	state["weather"] = rolled.value
	state["ice"] = ice.value
	return Result.success(null)


## 剧本 03 终局（Playbook p5）：半岛＝34.xx 以东且 xx.15 以南的图上格。
static func _settle_terminal(state: Dictionary, game: Dictionary) -> Dictionary:
	var kerch := MapData.normalize_hex("F45.10")
	var peninsula: Array = []
	for raw_id: Variant in state.units:
		var piece: Variant = state.units[raw_id]
		if not piece is Dictionary or str((piece as Dictionary).get("side", "")) != "soviet":
			continue
		var unit: Dictionary = piece
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if hex.is_empty():
			continue
		var cell := MapData.hex_at(game.map, hex)
		if not cell.get("on_map", false) or int(cell.get("col", 0)) <= 34 \
				or int(cell.get("print_row", 0)) > 15:
			continue
		peninsula.append({"id": str(raw_id), "hex": hex})
	if peninsula.is_empty():
		return _finish(state, "axis", "decisive", "克里米亚 34.xx 以东的刻赤半岛上已无苏军单位")
	var network: Variant = null
	for row: Dictionary in peninsula:
		var hex := str(row.hex)
		if hex == kerch:
			continue
		if network == null:
			network = _supply_network(state, "soviet", game, [kerch])
		if network.can_use_dump(hex, kerch, "wheel", str(row.id)):
			return _finish(state, "soviet", "victory", "半岛上仍有苏军能向刻赤追溯补给")
	return _finish(state, "axis", "substantial", "除 F45.10 内单位外，半岛上无苏军能向刻赤追溯补给")


static func _finish(state: Dictionary, winner: String, level: String, reason: String) -> Dictionary:
	state["outcome"] = winner
	state["victory"] = {"winner": winner, "level": level, "reason": reason}
	return Result.success(null)


static func _board(game: Dictionary) -> Dictionary:
	var bounds: Dictionary = game.runtime.groundBounds
	return {"neighbors": game.map.neighbors,
		"inPlay": func(hex: String) -> bool:
			var cell := MapData.hex_at(game.map, hex)
			return cell.get("on_map", false) and cell.col >= bounds.minCol and cell.print_row <= bounds.maxRow \
				and cell.terrain not in ["Blocked", "Kerch Strait"],
		"settlement": func(hex: String) -> bool:
			return MapData.hex_at(game.map, hex).get("city_level") in ["Village", "Minor City", "Major City"],
		"cost": func(_state: Dictionary, unit: Dictionary, from: String, to: String) -> Variant:
			return Terrain.dry_movement_cost(game.map, from, to, unit.mobility)}


static func _setup(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	match str(action.type):
		"base-opening-aircraft":
			var id := str(action.get("unitId", ""))
			var piece: Dictionary = state.pendingPlacements.get(id, {})
			if piece.get("group") != "air" or piece.get("location", {}).get("kind") != "airbase-choice":
				return Result.failure("setup:aircraft", "请选择本方待部署的飞机")
			var target := MapData.normalize_hex(str(action.get("hex", "")))
			var based := Setup.base_aircraft(side, piece, state.openingAirbases, state.aircraft, target)
			if not based.ok:
				return based
			state.pendingPlacements.erase(id)
			state.aircraft[id] = based.value
			return Result.success(state)
		"place-opening-supply":
			return _place_supply(state, side, action, game)
		"confirm-setup":
			var pending: Dictionary = state.pendingPlacements
			var missing := int(state.openingSupply.get(side, 0)) > 0 or pending.values().any(
				func(piece: Dictionary) -> bool: return piece.side == side)
			return Turn.confirm_setup(state, side, missing)
	return Result.failure("crimea:setup-action", "当前初设不支持该操作")


static func _place_supply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var amount: Variant = action.get("sp")
	var left := int(state.openingSupply.get(side, 0))
	if not (amount is int or amount is float) or amount < 1 or amount > left or amount != floor(amount):
		return Result.failure("crimea:opening-sp", "请在本方初设余额内按整 SP 放置")
	var target := MapData.normalize_hex(str(action.get("hex", "")))
	var site := MapData.hex_at(game.map, target)
	if not site.get("on_map", false) or site.terrain in ["Blocked", "Kerch Strait"]:
		return Result.failure("crimea:opening-sp-hex", "初设补给必须放在可占据的图上格")
	if game.runtime.initialSupplyPlacement[side] == "friendly" and not _friendly_setup(state, side, target):
		return Result.failure("crimea:opening-sp-control", "请选择有本方已核对初设的友方格")
	var key := Board.dump_id(side, target)
	var dump: Dictionary = state.dumps.get(key, {"side": side, "location": "hex", "hex": target, "tokens": 0})
	dump.tokens += int(amount) * 4
	state.dumps[key] = dump
	state.openingSupply[side] = left - int(amount)
	return Result.success(state)


static func _friendly_setup(state: Dictionary, side: String, hex: String) -> bool:
	return state.openingAirbases.get(hex, {}).get("side") == side or state.units.values().any(
		func(piece: Dictionary) -> bool: return piece.side == side and piece.hex == hex)


static func _complete_phase(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var phase: String = state.cursor.phase
	if phase == Phase.REINFORCEMENT and (not Catalog.arrivals_for(game.scenario, state.date, side).is_empty()
			or not game.scenario.setup.meta.get("no_additional_sp", false)
			or not game.scenario.setup.meta.get("no_replacements", false)):
		return Result.failure("crimea:arrivals-open", "须结算本方到达与补员")
	if phase not in [Phase.AIRCRAFT_REFIT, Phase.REINFORCEMENT, Phase.REACTION,
			Phase.COMBAT, Phase.EXPLOITATION, Phase.CLEANUP]:
		return Result.failure("crimea:phase", "当前阶段不能收口")
	var finished := StandardPhaseState.finish_phase(state, side, {
		"onTurnEnd": func(s: Dictionary) -> Dictionary: return _on_turn_end(s, game),
		"onPhase": func(s: Dictionary, _previous: String) -> Dictionary:
			if str(s.cursor.get("phase", "")) == Phase.MOVEMENT:
				s["movementFreeFuel"] = int(s.get("turn", 1)) == 1 \
					and str(s.cursor.get("phasing", "")) == "axis" and game.runtime.axisFreeMovementFuel
			return Result.success(null),
	})
	if not finished.ok:
		return finished
	return Result.success(state)


## 通规动作上下文：只注入作品盘面/单位定义/补给来源；动作判定全部走 L1。
static func _standard_context(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var definitions := _standard_definitions(game)
	var bounds: Dictionary = game.runtime.groundBounds
	var area: Array = []
	var cells := {}
	for raw_hex: Variant in game.map.hexes:
		var hex := str(raw_hex)
		var cell: Dictionary = game.map.hexes[raw_hex]
		if not cell.get("on_map", false) or int(cell.get("col", 0)) < int(bounds.minCol) \
				or int(cell.get("print_row", 0)) > int(bounds.maxRow) \
				or str(cell.get("terrain", "")) in ["Blocked", "Kerch Strait"]:
			continue
		area.append(hex)
		var terrains: Array = cell.get("terrains_present", [])
		if terrains.is_empty():
			terrains = [str(cell.get("terrain", "Open"))]
		cells[hex] = {"terrainsPresent": terrains, "terrain": str(cell.get("terrain", "Open"))}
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
	var board_ctx := StandardContext.build_board(area, cells, game.map.neighbors,
		StandardProfiles.features(),
		func(from: String, to: String) -> Dictionary:
			var edge := MapData.edge_at(game.map, from, to)
			if edge.is_empty():
				return {}
			var out := {}
			if edge.get("lake_edge", false):
				out = {"river": "lake"}
			elif str(edge.get("edge_terrain", "none")) in ["river", "blocked"]:
				if edge.get("blocked_kind", "") == "lake" or edge.get("lake_edge", false):
					out = {"river": "lake"}
				elif edge.get("edge_terrain", "none") == "river":
					out = {"river": "major" if str(edge.get("river_class", "")) == "major" else "minor"}
			if bool(edge.get("rail_present", false)):
				out["rail"] = true
				out["gauge"] = _initial_rail_gauge(from, to)
			return out,
		func(from: String, to: String, mobility: String) -> Variant:
			var value: Variant = Terrain.dry_movement_cost(game.map, from, to, mobility)
			if value == null or str(value) == "P":
				return null
			if str(value) == "all":
				return 999.0
			return float(value) if value is int or value is float or str(value).is_valid_float() else 1.0,
		func(a: String, b: String) -> int: return _hex_distance(game.map, a, b),
		func(hex: String, owner: String) -> bool: return _supply_sources(game, owner).has(hex))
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
		"railGaugeBySide": {"axis": "standard", "soviet": "broad"},
		"barrageTable": func(id: String) -> Dictionary: return StandardContext.shared_barrage_table(id),
		"fortLevel": func(_hex: String) -> int:
			var hh: Dictionary = state.get("hedgehogs", {}) if state.get("hedgehogs") is Dictionary else {}
			var row: Variant = hh.get(_hex, 0)
			return int((row as Dictionary).get("level", 0)) if row is Dictionary else int(row),
		"normalizeHex": func(raw: String) -> String: return MapData.normalize_hex(raw),
		"canAct": func(unit: Dictionary) -> bool:
			return state.cursor.phase == Phase.MOVEMENT and not state.get("spent", {}).has(
				str(unit.get("id", ""))) and str(unit.get("hex", "")) != "",
		"breakdownTemplate": func(parent: Dictionary, ar: int) -> Dictionary:
			return _breakdown_template_for(state_for_actions, game, parent, ar),
	}


static func _standard_definitions(game: Dictionary) -> Dictionary:
	if game.has("_standardDefinitions"):
		return game["_standardDefinitions"]
	var definitions := {}
	for raw_id: Variant in game.unitDefinitions:
		var wrapper: Dictionary = game.unitDefinitions[raw_id]
		var profile: Dictionary = wrapper.get("profile", {}) if wrapper.get("profile") is Dictionary else {}
		if profile.is_empty():
			continue
		definitions[str(raw_id)] = StandardProfiles.definition(profile, {"id": str(raw_id),
			"category": str(profile.get("combat_category", wrapper.get("category", "")))})
	game["_standardDefinitions"] = definitions
	return definitions


static func _hex_distance(map: Dictionary, a: String, b: String) -> int:
	var first := MapData.hex_at(map, a)
	var second := MapData.hex_at(map, b)
	if first.is_empty() or second.is_empty():
		return 999
	var aq := int(first.get("col", 0))
	var ar := int(first.get("print_row", first.get("row", 0))) - int(floor(float(aq - 1) / 2.0))
	var bq := int(second.get("col", 0))
	var br := int(second.get("print_row", second.get("row", 0))) - int(floor(float(bq - 1) / 2.0))
	var q := aq - bq
	var r := ar - br
	return maxi(maxi(absi(q), absi(r)), absi(q + r))


static func _apply_supply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var options := _supply_options(state, side, game)
	match str(action.type):
		"supply-choose":
			return SupplyPhase.choose(state, side, MapData.normalize_hex(str(action.get("hex", ""))),
				str(action.get("source", "")), options)
		"supply-assign":
			var raw_losses: Variant = action.get("losses", {})
			if not raw_losses is Dictionary:
				return Result.failure("crimea:supply-assign", "步损分配格式无效")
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
	return Result.failure("crimea:supply-command", "当前补给窗口不能执行该命令")


static func _supply_options(state: Dictionary, _side: String, game: Dictionary) -> Dictionary:
	var cache := {}
	var definitions := _supply_definitions(game)
	return {
		"errorNamespace": "crimea",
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
	for raw_id: Variant in game.unitDefinitions:
		var wrapper: Dictionary = game.unitDefinitions[raw_id]
		if not wrapper.get("profile") is Dictionary:
			continue
		var profile: Dictionary = (wrapper["profile"] as Dictionary).duplicate(true)
		var range := _hq_throw_range(profile, "combat")
		if range > 0:
			profile["throwRange"] = range
		definitions[str(raw_id)] = profile
	return definitions


static func _supply_unit(game: Dictionary, id: String, piece: Dictionary) -> Dictionary:
	var unit: Dictionary = piece.duplicate(true)
	unit["id"] = id
	var def_id := str(unit.get("definitionId", unit.get("unitId", "")))
	unit["definitionId"] = def_id
	var profile := _unit_profile(game, unit)
	var printed_re := float(unit.get("printedRe", 0.0))
	if printed_re <= 0.0:
		var raw_re := str(profile.get("RE", ""))
		printed_re = float(raw_re) if raw_re.is_valid_float() else 1.0
	var printed_steps := maxi(1, int(ceili(printed_re)))
	unit["printedRe"] = printed_re
	unit["printedSteps"] = printed_steps
	unit["steps"] = maxi(0, printed_steps - int(unit.get("stepsLost", 0)))
	var reduced := bool(unit.get("reduced", false))
	var mode := "move" if str(unit.get("mode", "combat")) == "move" or reduced else "combat"
	if not unit.has("name"):
		unit["name"] = str(profile.get("name", def_id))
	unit["actionRating"] = 0 if _is_hq_profile(profile) else _action_rating(profile, mode)
	return unit


static func _is_hq_profile(profile: Dictionary) -> bool:
	if str(profile.get("type", "")) in ["HQ", "Army", "Corps", "Front", "Pz Corps", "Reserve Corps",
			"Corps HQ", "Pz Army", "Army Group HQ"]:
		return true
	var radius: Variant = profile.get("command_radius", null)
	return (radius is int or radius is float) and int(radius) > 0


static func _action_rating(profile: Dictionary, mode: String) -> int:
	var front: Dictionary = profile.get("front", {}) if profile.get("front") is Dictionary else {}
	var back: Dictionary = profile.get("back", {}) if profile.get("back") is Dictionary else {}
	var face := back if mode == "move" else front
	var raw := str(face.get("AR", ""))
	return int(raw) if raw.is_valid_int() else 0


static func _hq_throw_range(profile: Dictionary, mode: String) -> int:
	var kind := str(profile.get("type", ""))
	if kind == "Front":
		return 0
	var front: Dictionary = profile.get("front", {}) if profile.get("front") is Dictionary else {}
	var back: Dictionary = profile.get("back", {}) if profile.get("back") is Dictionary else {}
	var face := back if mode == "move" else front
	var raw := str(face.get("hq_range", ""))
	if raw.is_valid_int():
		return int(raw)
	if raw.contains("-") and raw.get_slice("-", 0).is_valid_int():
		return int(raw.get_slice("-", 0))
	var radius: Variant = profile.get("command_radius", 0)
	if _is_hq_profile(profile) and (radius is int or radius is float):
		return int(radius)
	return 0


static func _supply_sources(game: Dictionary, side: String) -> Array:
	var meta: Dictionary = game.scenario.setup.get("meta", {}) if game.scenario.setup.get("meta") is Dictionary else {}
	var sources: Array = []
	if side == "axis":
		var printed := str(meta.get("supply_source", ""))
		if not printed.is_empty():
			sources.append(MapData.normalize_hex(printed))
		else:
			sources.append_array(["36.35", "7.34"])
	else:
		sources.append_array(["59.01", "62.02"])
		## 03：图上苏方以刻赤港 F45.10 为追溯锚点（海运容量与港口修复归 P4）。
		if int(meta.get("scenario", 0)) == 3:
			sources.append(MapData.normalize_hex("F45.10"))
	var result: Array = []
	for raw_hex: Variant in sources:
		var hex := MapData.normalize_hex(str(raw_hex))
		if not hex.is_empty() and not result.has(hex):
			result.append(hex)
	return result


static func _supply_network(state: Dictionary, side: String, game: Dictionary,
		sources_override: Array = []) -> RefCounted:
	var map: Dictionary = game.map
	var sources: Array = sources_override if not sources_override.is_empty() else _supply_sources(game, side)
	var hqs: Array = []
	for raw_piece: Variant in state.units.values():
		if not raw_piece is Dictionary:
			continue
		var unit: Dictionary = raw_piece
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if str(unit.get("side", "")) != side or hex.is_empty() \
				or not MapData.hex_at(map, hex).get("on_map", false) or unit.get("disorganized", false):
			continue
		var profile := _unit_profile(game, unit)
		var range := _hq_throw_range(profile, str(unit.get("mode", "combat")))
		if range > 0:
			hqs.append({"id": str(unit.get("id", "")), "hex": hex,
				"throwRange": range, "mobility": "wheel"})
	## 尚未建立控制权模型：全部在盘格作为本方控制，先保证卸车节点判定可用（P4 补控制权）。
	var controlled: Array = []
	for hex: String in map.hexes:
		if map.hexes[hex].get("on_map", false):
			controlled.append(hex)
	var context := {
		"state": state,
		"side": side,
		"board": {"neighbors": map.neighbors},
		"hasHex": func(hex: String) -> bool:
			return MapData.hex_at(map, hex).get("on_map", false),
		"neighborsOf": func(hex: String) -> Array:
			return MapData.neighbors_at(map, hex),
		"traceCost": func(from: String, to: String, mobility: String) -> Variant:
			return Terrain.dry_movement_cost(map, from, to, mobility),
		"detrainable": func(hex: String) -> bool:
			var cell := MapData.hex_at(map, hex)
			return str(cell.get("city_level", "")) in ["Village", "Minor City", "Major City"] \
				or Terrain.kherson_detrainable(hex),
		"roadCanTrace": func(from: String, to: String) -> bool:
			return _edge_line_open(map, side, from, to, false),
		"railCanTrace": func(from: String, to: String) -> bool:
			return _edge_line_open(map, side, from, to, true),
		"sources": sources,
		"controlled": controlled,
		"headquarters": hqs,
		"extenders": [],
	}
	return SupplyNetworkActions.build(context)


## 剧本 03 专规：F34.09 及其以东（含 Taman）为苏军轨距，以西为轴心标准轨。
static func _initial_rail_gauge(from: String, to: String) -> String:
	var col_a := int(MapData.normalize_hex(from).get_slice(".", 0))
	var col_b := int(MapData.normalize_hex(to).get_slice(".", 0))
	return "standard" if col_a < 34 and col_b < 34 else "broad"


static func _edge_line_open(map: Dictionary, side: String, from: String, to: String, rail: bool) -> bool:
	var edge := MapData.edge_at(map, from, to)
	if edge.is_empty() or Terrain.edge_blocks_movement(edge, false):
		return false
	if str(edge.get("edge_terrain", "none")) in ["blocked", "lake"]:
		return false
	if str(edge.get("edge_terrain", "none")) == "river" and not edge.get("bridge", false):
		return false
	if not rail:
		return bool(edge.get("road_present", false))
	if not bool(edge.get("rail_present", false)):
		return false
	var col_a := int(MapData.normalize_hex(from).get_slice(".", 0))
	var col_b := int(MapData.normalize_hex(to).get_slice(".", 0))
	var axis_gauge := col_a < 34 and col_b < 34
	var soviet_gauge := col_a >= 34 and col_b >= 34
	return axis_gauge if side == "axis" else soviet_gauge


## Crimea 1.9f / OCS §20.0：拆分池按 1.9f 的类型族（苏近卫/苏普通/德猎兵/德军/罗军）取用与归还。
static func _initial_breakdown(game: Dictionary) -> Dictionary:
	var pools := {}
	var templates := {}
	var setup_pools: Variant = game.scenario.setup.get("pools", {})
	var breakdown: Variant = setup_pools.get("breakdown", {}) if setup_pools is Dictionary else {}
	for side: String in ["axis", "soviet"]:
		var counts := {}
		var rows: Variant = breakdown.get(side, []) if breakdown is Dictionary else []
		if rows is Array:
			for raw: Variant in (rows as Array):
				if not raw is Dictionary:
					continue
				var row: Dictionary = raw
				var def_id := str(row.get("unitId", ""))
				if def_id.is_empty():
					var ref_name := str(row.get("ref", ""))
					def_id = _unit_id_by_name(game, ref_name)
				if def_id.is_empty():
					continue
				var profile := _unit_profile_by_id(game, def_id)
				if profile.is_empty():
					continue
				var amount := int(row.get("count", row.get("qty", 0)))
				if amount <= 0:
					continue
				counts[def_id] = int(counts.get(def_id, 0)) + amount
				templates[def_id] = {
					"definitionId": def_id,
					"poolKey": def_id,
					"name": str(profile.get("name", def_id)),
					"ar": int((profile.get("front", {}) as Dictionary).get("AR", 0)),
					"classKind": "other",
					"printedRe": 1.0,
					"breakdownFamily": _breakdown_family(profile),
				}
		pools[side] = counts
	return {"pool": pools, "templates": templates}


static func _unit_id_by_name(game: Dictionary, printed: String) -> String:
	for raw_id: Variant in game.unitDefinitions.keys():
		var wrapper: Variant = game.unitDefinitions[raw_id]
		if not wrapper is Dictionary or not (wrapper as Dictionary).get("profile") is Dictionary:
			continue
		var profile: Dictionary = (wrapper as Dictionary)["profile"]
		if str(profile.get("name", "")) == printed:
			return str(raw_id)
	return ""


static func _unit_profile_by_id(game: Dictionary, def_id: String) -> Dictionary:
	var wrapper: Variant = game.unitDefinitions.get(def_id, {})
	if wrapper is Dictionary and (wrapper as Dictionary).get("profile") is Dictionary:
		return (wrapper as Dictionary)["profile"]
	return {}


static func _breakdown_family(profile: Dictionary) -> String:
	var nation := str(profile.get("nation", ""))
	var name_text := str(profile.get("name", ""))
	var group := str(profile.get("army_group", ""))
	var color := str(profile.get("base_color", ""))
	var category: Variant = profile.get("indep_category", {})
	var code := str((category as Dictionary).get("code", "")) if category is Dictionary else ""
	if nation == "Sov" or group == "soviet":
		var guards := color == "guards" or code.contains("guard") \
			or name_text.contains(" Gd ") or name_text.begins_with("Sov Gd")
		return "Sov:guards" if guards else "Sov:regular"
	if nation == "Rum" or color == "rum" or group == "rum":
		return "Rum:regular"
	if nation == "Ge" or color == "heer" or group == "heer":
		if code == "jaeger_inf" or str(profile.get("type", "")).contains("Jager") \
				or name_text.contains("Jager"):
			return "Ge:jager"
		return "Ge:regular"
	return "%s:regular" % (nation if nation != "" else "axis")


static func _breakdown_template_for(state: Dictionary, game: Dictionary, parent: Dictionary, ar: int) -> Dictionary:
	var parent_profile := _unit_profile(game, parent)
	if parent_profile.is_empty():
		return {}
	var family := _breakdown_family(parent_profile)
	var pools: Variant = state.get("breakdownPool", {})
	var templates: Variant = state.get("breakdownTemplates", {})
	if not pools is Dictionary or not templates is Dictionary:
		return {}
	var side := str(parent.get("side", ""))
	var side_pool: Variant = (pools as Dictionary).get(side, {})
	if not side_pool is Dictionary:
		return {}
	var best: Dictionary = {}
	var best_ar := -1
	var best_key := ""
	var keys: Array = (side_pool as Dictionary).keys()
	keys.sort()
	for raw_key: Variant in keys:
		var key := str(raw_key)
		if int((side_pool as Dictionary)[raw_key]) <= 0:
			continue
		var raw_template: Variant = (templates as Dictionary).get(key, {})
		if not raw_template is Dictionary:
			continue
		var template: Dictionary = raw_template
		if str(template.get("breakdownFamily", "")) != family:
			continue
		var template_ar := int(template.get("ar", 0))
		if template_ar > ar:
			continue
		if template_ar > best_ar or (template_ar == best_ar and key < best_key):
			best = template.duplicate(true)
			best_ar = template_ar
			best_key = key
	if best.is_empty():
		return {}
	best["poolKey"] = best_key
	best["mobility"] = str(parent.get("mobility", "leg"))
	best["mode"] = str(parent.get("mode", "combat"))
	best["reserve"] = bool(parent.get("reserve", false))
	best["dg"] = bool(parent.get("dg", false)) or bool(parent.get("disorganized", false))
	best["internalStocks"] = parent.get("internalStocks", null)
	return best


static func _unit_profile(game: Dictionary, unit: Dictionary) -> Dictionary:
	var def_id := str(unit.get("definitionId", unit.get("unitId", "")))
	var wrapper: Variant = game.unitDefinitions.get(def_id, {})
	if wrapper is Dictionary and (wrapper as Dictionary).get("profile") is Dictionary:
		return (wrapper as Dictionary)["profile"]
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
