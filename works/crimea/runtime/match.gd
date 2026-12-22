extends RefCounted

## Crimea：把印刷初设与首个玩家的整备、增援窗口交给通规状态机。
const Opening := preload("res://works/crimea/runtime/opening.gd")
const Catalog := preload("res://works/crimea/data/catalog.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")
const Turn := preload("res://scripts/rules/series/turn_machine.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Setup := preload("res://scripts/rules/series/setup_placement.gd")
const Counter := preload("res://scripts/data/counter_movement.gd")
const Movement := preload("res://scripts/rules/series/ground_movement.gd")
const GroundMove := preload("res://scripts/rules/series/actions/ground_move_actions.gd")
const ActionSupport := preload("res://scripts/rules/series/actions/action_support.gd")
const Terrain := preload("res://works/crimea/rules/terrain.gd")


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
	return Result.success(game)


static func apply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	if Turn.actor(state) != side or side.is_empty():
		return Result.failure("turn:actor", "当前由另一方执行")
	match str(state.kind):
		"setup":
			return _setup(state, side, action, game)
		"opening-first":
			if action.type == "choose-opening-first":
				return Turn.choose_opening_first(state, side, str(action.get("choice", "")))
		"playing":
			if state.cursor.phase == Phase.MOVEMENT:
				if action.type == "move-ground":
					var planned := GroundMove.plan_move(state, side, str(action.get("unitId", "")),
						MapData.normalize_hex(str(action.get("target", ""))), _board(game))
					if not planned.ok:
						return planned
					ActionSupport.apply_patch_to_work(state, planned.value.patch)
					return Result.success(state)
				if action.type == "complete-phase":
					return Movement.finish(state, side)
			if action.type == "complete-phase":
				return _complete_phase(state, side, game)
	return Result.failure("crimea:command", "当前窗口不能执行该命令")


static func plan_movement(state: Dictionary, side: String, id: String, game: Dictionary) -> Dictionary:
	return Movement.plan(state, side, id, _board(game))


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
	if phase not in [Phase.AIRCRAFT_REFIT, Phase.REINFORCEMENT]:
		return Result.failure("crimea:phase-unwired", "该阶段的命令尚未装配")
	if phase == Phase.REINFORCEMENT and (not Catalog.arrivals_for(game.scenario, state.date, side).is_empty()
			or not game.scenario.setup.meta.get("no_additional_sp", false)
			or not game.scenario.setup.meta.get("no_replacements", false)):
		return Result.failure("crimea:arrivals-open", "须结算本方到达与补员")
	var next := Turn.advance(state.cursor, side)
	if not next.ok:
		return next
	state.cursor = next.value.cursor
	if state.cursor.phase == Phase.MOVEMENT:
		state.cursor["turn"] = state.turn
		state["movementFreeFuel"] = state.turn == 1 and side == "axis" and game.runtime.axisFreeMovementFuel
	return Result.success(state)
