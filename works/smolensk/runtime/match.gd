extends RefCounted

const Catalog := preload("res://works/smolensk/data/catalog.gd")
const Opening := preload("res://works/smolensk/runtime/opening.gd")
const Board := preload("res://works/smolensk/runtime/board.gd")
const Rules := preload("res://works/smolensk/rules/ruleset.gd")
const Supply := preload("res://works/smolensk/runtime/supply.gd")
const Victory := preload("res://works/smolensk/rules/victory.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const TurnMachine := preload("res://scripts/rules/series/turn_machine.gd")
const Activity := preload("res://scripts/rules/series/ground_activity.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Capture := preload("res://scripts/rules/series/capture.gd")
const BoardContract := preload("res://scripts/rules/series/contracts/board.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const Stacking := preload("res://scripts/rules/series/stacking.gd")
const TracePath := preload("res://scripts/rules/series/trace_path.gd")

var catalog: Dictionary
var scenario: Dictionary
var compiled: Dictionary
var board: RefCounted
var state: Dictionary
var _range_cache := {}


static func start(seed: int, scenario_id := "") -> Dictionary:
	var data := Catalog.load_catalog()
	if not data.ok:
		return data
	var intro_id := scenario_id
	if intro_id.is_empty():
		for row: Dictionary in data.value.registry:
			if data.value.manifests[row.scenarioId].data.victoryProfile == "intro":
				intro_id = row.scenarioId
				break
	var intro := Catalog.scenario_data(data.value, intro_id)
	if not intro.ok:
		return intro
	if not intro.value.scenario.get("singlePlayerTurn", false):
		return Result.failure("smolensk:turn-package", "此入口需要一个玩家回合的剧本包")
	var judges := Rules.compile({"panzerDividingLine": false})
	if not judges.ok:
		return judges
	var opening := Opening.create(data.value, intro.value, seed)
	if not opening.ok:
		return opening
	var game: RefCounted = (load("res://works/smolensk/runtime/match.gd") as GDScript).new()
	game.catalog = data.value
	game.scenario = intro.value
	game.compiled = judges.value
	game.board = Board.new(data.value, intro.value, game.rule_data())
	game.state = opening.value
	var initial_caches := int(intro.value.scenario.setup.get("supplyCache", game.rule_data().map.initialSupplyCaches))
	game.state["supplyCaches"] = {"axis": initial_caches, "soviet": initial_caches}
	return Result.success(game)


func rule_data() -> Dictionary:
	return compiled.provides["smolensk.ruleData"].value


func actor() -> String:
	return Phase.conducted_by(state.phase, state.phasing)


func units_at(hex: String) -> Array:
	if hex == "":
		return []
	var result: Array = []
	for unit: Dictionary in state.units.values():
		if unit.hex == hex:
			result.append(unit)
	return result


func unit_stats(unit: Dictionary) -> Dictionary:
	var definition: Dictionary = catalog.groundUnits.get(unit.get("definitionId"), {})
	var base: Dictionary = definition.get("factors", {}).get(unit.get("mode", "combat"), {})
	return Modes.resolve_mode_stats(base, mode_state(unit), state.phase)


func mode_state(unit: Dictionary) -> Dictionary:
	var marker: Variant = null
	if unit.get("disorganized", false):
		marker = "dg"
	elif unit.get("reserve", false):
		marker = "reserve"
	elif unit.get("exploit", false):
		marker = "exploit"
	return {"face": unit.get("mode", "combat"), "marker": marker, "released": unit.get("released", false)}


func move_budget(unit: Dictionary) -> float:
	return Activity.allowance(unit, state.phase)


func move_plan(id: String) -> Dictionary:
	var unit: Dictionary = state.units.get(id, {})
	if not _can_move(unit):
		return Result.failure("smolensk:move-phase", "该单位当前不可移动")
	if Fuel.needs_fuel(unit, actor()):
		return Result.failure("smolensk:fuel", "该机动战斗单位须先付燃料")
	var limit: float = maxf(0.0, move_budget(unit) - float(state.spent.get(id, 0)))
	if limit <= 0.0:
		return Result.failure("smolensk:no-mp", "单位已用尽移动力")
	if _range_cache.has(id):
		return _range_cache[id]
	var from: String = unit.hex
	var side: String = unit.side
	var enemy: String = Phase.other_side(side)
	var foes: Dictionary = board.combat_hexes(state, enemy)
	var stops: Array = Zoc.unnegated(Zoc.enemy_zoc(state.units, side, board.neighbors),
		board.combat_hexes(state, side)) if unit.mobility == "wheel" else []
	var paths := {from: [from]}
	var best := {from: 0.0}
	var allowed := func(hex: String) -> bool:
		if hex == from:
			return true
		if not board.area.has(hex) or foes.has(hex) or (not unit.get("attackCapable", false) and _enemy_facility_at(hex, enemy)):
			return false
		var verdict := Compiled.veto(compiled, "supplySourceEntry", {"side": side, "sourceSide": enemy,
			"operation": "ground-entry", "openEdgeSource": board.is_source(hex, enemy)})
		return verdict.ok and verdict.value == null
	var costs := TracePath.bounded_reach([from], limit, allowed, board.neighbors_of,
		func(a: String, b: String, spent: float) -> Variant:
			if a != from and stops.has(a):
				return null
			var raw: Variant = board.cost(a, b, unit.mobility)
			if raw == null:
				return null
			var full_move := raw is String
			var cost: float = spent if raw is String else spent + float(raw)
			if cost > limit:
				if Activity.minimum_move_step(paths[a].size() - 1, state.spent.has(id)):
					cost = limit
				else:
					return null
			cost = limit if full_move else cost
			if cost < float(best.get(b, INF)):
				best[b] = cost
				paths[b] = paths[a] + [b]
			return cost)
	costs.erase(from)
	paths.erase(from)
	var result := Result.success({"costs": costs, "paths": paths, "stops": stops})
	_range_cache[id] = result
	return result


func _can_move(unit: Dictionary) -> bool:
	return not unit.is_empty() and state.outcome == "" and state.pending.is_empty() 		and unit.side == actor() and unit.hex != "" and unit.kind != "aircraft" and Activity.can_move(unit, state.phase) \
		and not state.get("stopped", {}).has(unit.id)


func move_unit(id: String, target: String) -> Dictionary:
	var plan := move_plan(id)
	if not plan.ok:
		return plan
	if not plan.value.costs.has(target):
		return Result.failure("smolensk:move-unreachable", "目的格当前不可达")
	var unit: Dictionary = state.units[id]
	for hex: String in plan.value.paths[target].slice(1):
		arrive(unit, hex)
	state.spent[id] = float(state.spent.get(id, 0)) + float(plan.value.costs[target])
	if plan.value.stops.has(target):
		if not state.has("stopped"):
			state["stopped"] = {}
		state.stopped[id] = true
	_log("%s → %s · %s MP" % [unit.name, target, plan.value.costs[target]])
	return Result.success(true)


func _enemy_facility_at(hex: String, enemy: String) -> bool:
	for dump: Dictionary in state.dumps.values():
		if dump.hex == hex and dump.side == enemy:
			return true
	for base: Dictionary in state.airBases:
		if base.hex == hex and base.side == enemy:
			return true
	for unit: Dictionary in units_at(hex):
		if unit.side == enemy and not unit.get("combat", false):
			return true
	return false


func arrive(unit: Dictionary, hex: String) -> void:
	unit.hex = hex
	if not unit.get("attackCapable", false):
		return
	state.control[hex] = Victory.control_of(unit.side, str(state.control.get(hex, "")))
	for id: String in state.dumps.keys():
		var dump: Dictionary = state.dumps[id]
		if dump.hex != hex or dump.side == unit.side:
			continue
		var rolled := Rng.roll_die(state.rng)
		if not rolled.ok:
			continue
		state.rng = rolled.value.rng
		var captured := Capture.dump_taken(dump.tokens, rolled.value.value)
		state.dumps.erase(id)
		if captured > 0:
			var owned := BoardContract.dump_id(unit.side, hex)
			if not state.dumps.has(owned):
				state.dumps[owned] = {"side": unit.side, "location": "hex", "hex": hex, "tokens": 0}
			state.dumps[owned].tokens += captured
	for base: Dictionary in state.airBases:
		if base.hex == hex and base.side != unit.side:
			base.side = unit.side


## 同一条通规链提供燃料的直接拖取与司令部投送资格。用户指定支取来源。
func payment_sources(unit: Dictionary, amount: int) -> Array:
	var sources: Array = []
	var network: RefCounted = board.supply_network(state, unit.side)
	for id: String in state.dumps:
		var dump: Dictionary = state.dumps[id]
		if dump.side == unit.side and int(dump.tokens) >= amount and network.can_use_dump(unit.hex, dump.hex):
			sources.append({"id": id, "hex": dump.hex, "tokens": dump.tokens})
	for id: String in state.units:
		var wagon: Dictionary = state.units[id]
		if wagon.side == unit.side and int(wagon.get("cargo", 0)) >= amount and network.can_use_dump(unit.hex, wagon.hex):
			if wagon.get("formation", "") == "" or wagon.get("formation", "") == unit.get("formation", ""):
				sources.append({"id": id, "hex": wagon.hex, "tokens": wagon.cargo})
	return sources


func spend(id: String, amount: int) -> void:
	if state.dumps.has(id):
		state.dumps[id].tokens -= amount
	else:
		state.units[id].cargo -= amount


func fuel_unit(id: String, source: String) -> Dictionary:
	var unit: Dictionary = state.units.get(id, {})
	if not _can_move(unit) or not Fuel.needs_fuel(unit, actor()):
		return Result.failure("smolensk:fuel-window", "当前没有该单位单枚供油动作")
	for payment: Dictionary in payment_sources(unit, Fuel.single_unit_tokens()):
		if payment.id == source:
			spend(source, Fuel.single_unit_tokens())
			unit.fueled = true
			_log("%s 已加油（1T）" % unit.name)
			return Result.success(true)
	return Result.failure("smolensk:fuel-source", "该来源无法向所选单位供油")


func flip_unit(id: String) -> Dictionary:
	var unit: Dictionary = state.units.get(id, {})
	if not _can_move(unit) or not unit.combat or state.spent.has(id):
		return Result.failure("smolensk:mode-window", "翻面须在开拔前进行")
	var def: Dictionary = catalog.groundUnits[unit.definitionId]
	var face := "combat" if unit.moveMode else "move"
	if not def.factors.has(face):
		return Result.failure("smolensk:mode-face", "该算子没有此印刷面")
	var check := Modes.can_switch_mode({"phase": state.phase, "to": face, "orientation": face})
	if not check.ok or unit.get("reserve", false) or unit.get("disorganized", false):
		return Result.failure("smolensk:mode", "此阶段或标记状态下无法改变模式")
	unit.mode = face
	unit.moveMode = face == "move"
	unit.allowance = def.factors[face].get("ma", 0)
	unit.mobility = def.mobilityByFace.get(face, "leg")
	_log("%s 改为%s面" % [unit.name, "移动" if unit.moveMode else "战斗"])
	return Result.success(true)


func trace_rows(side: String) -> Array:
	var network: RefCounted = board.supply_network(state, side)
	var result: Array = []
	for hex: String in board.combat_hexes(state, side):
		var trace: Array = network.trace(hex)
		result.append({"hex": hex, "trace": trace})
	return result


func advance() -> Dictionary:
	if state.outcome != "" or not state.pending.is_empty():
		return Result.failure("smolensk:phase-pending", "先完成当前结算")
	if state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.COMBAT, Phase.EXPLOITATION]:
		var totals := {}
		for unit: Dictionary in state.units.values():
			if unit.side == actor() and unit.get("combat", false) and unit.hex != "":
				totals[unit.hex] = float(totals.get(unit.hex, 0)) + maxf(0, float(unit.printedRe) - float(unit.stepsLost))
				if totals[unit.hex] > Stacking.limit():
					return Result.failure("smolensk:stacking", "%s 超过通规堆叠上限" % unit.hex)
	if state.phase == Phase.SUPPLY:
		var supply := Supply.close(self)
		if not supply.ok:
			return supply
	var cursor := {"phase": state.phase, "phasing": state.phasing, "first": scenario.manifest.setup.first}
	var transition := TurnMachine.advance(cursor, actor(), true, true)
	if not transition.ok:
		return transition
	if transition.value.kind == "turn-end":
		var trace: RefCounted = board.supply_network(state, "soviet")
		var outcome := Victory.assess(rule_data().victory, "intro", "turn-end", board.date, true,
			state.control, func(hex: String, _side: String) -> bool: return trace.has_trace(hex))
		state.outcome = outcome.value.get("grade", outcome.value.outcome)
		_log("维捷布斯克结算完成")
	else:
		state.phase = transition.value.cursor.phase
		state.phasing = transition.value.cursor.phasing
		state.spent = {}
		state["stopped"] = {}
		if state.phase == Phase.SUPPLY:
			Supply.open(self)
		_log("进入 %s" % state.phase)
	return Result.success(true)


func _log(message: String) -> void:
	_range_cache.clear()
	state.history.append(message)
