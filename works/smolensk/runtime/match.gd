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
const AirPlanning := preload("res://works/smolensk/runtime/air_planning.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const AirMission := preload("res://scripts/rules/series/air_mission.gd")
const Arrivals := preload("res://works/smolensk/runtime/arrivals.gd")
const VariableReinforcement := preload("res://works/smolensk/runtime/variable_reinforcement.gd")
const SpecialRepl := preload("res://works/smolensk/runtime/special_repl.gd")
const Rebuild := preload("res://works/smolensk/runtime/rebuild.gd")
const SovietRules := preload("res://works/smolensk/rules/soviet_rules.gd")
const AxisRules := preload("res://works/smolensk/rules/axis_rules.gd")
const MapData := preload("res://works/smolensk/data/map_data.gd")
const MapRules := preload("res://works/smolensk/rules/map_rules.gd")
const ActionSupport := preload("res://scripts/rules/series/actions/action_support.gd")
const TransportActions := preload("res://scripts/rules/series/actions/transport_points_actions.gd")
const ExtenderActions := preload("res://scripts/rules/series/actions/extender_actions.gd")
const RailActions := preload("res://scripts/rules/series/actions/rail_actions.gd")
const AirbaseActions := preload("res://scripts/rules/series/actions/airbase_actions.gd")
const ModeActions := preload("res://scripts/rules/series/actions/mode_actions.gd")

var catalog: Dictionary
var scenario: Dictionary
var compiled: Dictionary
var board: RefCounted
var state: Dictionary
var _range_cache := {}
var _panzer_path: Array = []


static func start(seed: int, scenario_id := "", options := {}) -> Dictionary:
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
	var setup: Dictionary = intro.value.get("effectiveSetup", intro.value.scenario.get("setup", {}))
	var initial_caches := int(setup.get("supplyCache", game.rule_data().map.initialSupplyCaches))
	game.state["supplyCaches"] = {"axis": initial_caches, "soviet": initial_caches}
	var campaign: bool = not bool(intro.value.scenario.get("singlePlayerTurn", false))
	game.state["setupFinished"] = not campaign
	game.state["setupConfirmed"] = []
	game.state["setupSide"] = str(intro.value.manifest.setup.get("first", intro.value.scenario.get("setupFirst", "soviet"))) if campaign else ""
	if not campaign:
		game.state["setupEffectsApplied"] = true
	game.state["refittedBases"] = {}
	game.state["airMissions"] = {}
	game.state["replHoldings"] = {
		"axis": {"ftr": 0, "tac": 0, "pax": 0, "eq": 0},
		"soviet": {"ftr": 0, "tac": 0, "pax": 0, "eq": 0},
	}
	game.state["variableRepl"] = {}
	game.state["variableExitResolved"] = false
	game.state["replSupplyPending"] = {"axis": 0, "soviet": 0}
	game.state["supplyGroupPending"] = {"guderian": 0, "hoth": 0}
	game.state["specialReplDone"] = {}
	game.state["specialReplResult"] = {}
	game.state["specialReplChoice"] = {}
	game.state["specialReplPending"] = {"axis": [], "soviet": []}
	game.state["options"] = options.duplicate(true) if options is Dictionary else {}
	game.state["panzerDgResolved"] = {}
	game.state["mobilizationUnlocked"] = {}
	return Result.success(game)


func is_setup_open() -> bool:
	return not bool(state.get("setupFinished", true))


func rule_data() -> Dictionary:
	return compiled.provides["smolensk.ruleData"].value


func actor() -> String:
	if is_setup_open():
		return str(state.get("setupSide", ""))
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
	var stats: Dictionary = Modes.resolve_mode_stats(base, mode_state(unit), state.phase)
	stats["range"] = int(base.get("range", 0))
	return stats


func mode_state(unit: Dictionary) -> Dictionary:
	var marker: Variant = null
	if unit.get("disorganized", false):
		marker = "dg"
	elif unit.get("reserve", false):
		marker = "reserve"
	elif unit.get("exploit", false):
		marker = "exploit"
	return {"face": unit.get("mode", "combat"), "marker": marker, "released": unit.get("released", false)}


func clear_caches() -> void:
	_range_cache.clear()


func move_budget(unit: Dictionary) -> float:
	return Activity.allowance(unit, state.phase)


func move_plan(id: String) -> Dictionary:
	var unit: Dictionary = state.units.get(id, {})
	if unit.get("locked", false):
		return Result.failure("smolensk:mobilization-locked", "尚未动员的师不能移动或拆分")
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
			var cost: float = spent if raw is String else spent + float(raw) + _trainbusting_surcharge(side, str(unit.mobility), b)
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
func payment_sources(unit: Dictionary, amount: int, purpose := "other") -> Array:
	var sources: Array = []
	var network: RefCounted = board.supply_network(state, unit.side)
	for id: String in state.dumps:
		var dump: Dictionary = state.dumps[id]
		if dump.side == unit.side and int(dump.tokens) >= amount and network.can_use_dump(unit.hex, dump.hex):
			# 专规 3.4b（可选）：多单位编队的燃油/战斗/轰炸不能用另一装甲集群或未归属的 SP。
			if not _panzer_dump_allowed(dump, unit, purpose):
				continue
			sources.append({"id": id, "side": dump.side, "hex": dump.hex, "tokens": dump.tokens})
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
	for payment: Dictionary in payment_sources(unit, Fuel.single_unit_tokens(), "fuel"):
		if payment.id == source:
			spend(source, Fuel.single_unit_tokens())
			unit.fueled = true
			_log("%s 已加油（1T）" % unit.name)
			return Result.success(true)
	return Result.failure("smolensk:fuel-source", "该来源无法向所选单位供油")


## §15.1：在飞机整备阶段让某基地的非激活飞机转为激活。
## 每基地每整备阶段一次、费用 1T、容量为等级×2 且不得超出 14.2a 激活堆叠上限。
func refit_candidates(base_hex: String) -> Array:
	var side := actor()
	var result: Array = []
	for unit: Dictionary in state.units.values():
		if unit.kind == "aircraft" and unit.side == side and unit.hex == base_hex and unit.get("active", false) != true:
			result.append(unit)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
	return result


func refit_block_reason(base_hex: String) -> String:
	if state.phase != Phase.AIRCRAFT_REFIT:
		return "整备只在飞机整备阶段进行（15.1A）"
	var side := actor()
	var base: Dictionary = {}
	for item: Dictionary in state.airBases:
		if item.get("hex") == base_hex:
			base = item
			break
	if base.is_empty() or base.get("side") != side:
		return "只能在本方空军基地整备（15.1）"
	if state.get("refittedBases", {}).has(base_hex):
		return "该基地本阶段已整备（15.1A）"
	var raw: Array = Zoc.enemy_zoc(state.units, side, board.neighbors)
	var unnegated: Array = Zoc.unnegated(raw, board.combat_hexes(state, side))
	if unnegated.has(base_hex):
		return "基地处于未抵消的敌方 ZOC 内（15.1C）"
	if refit_candidates(base_hex).is_empty():
		return "基地内没有非激活飞机"
	if refit_capacity(base_hex) <= 0:
		return "基地容量或激活堆叠已满"
	return ""


func refit_capacity(base_hex: String) -> int:
	var level := 1
	for base: Dictionary in state.airBases:
		if base.get("hex") == base_hex:
			level = maxi(1, int(base.get("level", 1)))
			break
	var active := 0
	for unit: Dictionary in state.units.values():
		if unit.kind == "aircraft" and unit.hex == base_hex and unit.get("active", false) == true:
			active += 1
	return maxi(0, mini(level * 2, 4 + level - active))


func refit_payment_sources(base_hex: String) -> Array:
	var side := actor()
	return payment_sources({"id": "", "hex": base_hex, "side": side, "formation": ""}, 1)


func refit_base(base_hex: String, aircraft_ids: Array = [], source: String = "") -> Dictionary:
	var blocked := refit_block_reason(base_hex)
	if blocked != "":
		return Result.failure("smolensk:refit", blocked)
	var candidates := refit_candidates(base_hex)
	var picked: Array = []
	for unit: Dictionary in candidates:
		if aircraft_ids.is_empty() or unit.id in aircraft_ids:
			picked.append(unit)
	if picked.is_empty():
		return Result.failure("smolensk:refit-roster", "请选择基地内待整备的非激活飞机")
	if aircraft_ids.size() > 0:
		for id: String in aircraft_ids:
			var found := false
			for unit: Dictionary in candidates:
				found = found or unit.id == id
			if not found:
				return Result.failure("smolensk:refit-roster", "所选飞机不在此基地待整备名单内")
	if picked.size() > refit_capacity(base_hex):
		return Result.failure("smolensk:refit-limit", "超出本阶段整备容量或激活堆叠上限（15.1B）")
	var sources := refit_payment_sources(base_hex)
	var pay_id := source
	if pay_id == "" and not sources.is_empty():
		pay_id = str(sources[0].id)
	var valid := sources.any(func(entry: Dictionary) -> bool: return str(entry.id) == pay_id)
	if pay_id == "" or not valid:
		return Result.failure("smolensk:refit-supply", "基地可拖取的补给中须有 1T 支付整备（15.1B）")
	spend(pay_id, 1)
	for unit: Dictionary in picked:
		unit["active"] = true
	if not state.has("refittedBases"):
		state["refittedBases"] = {}
	state.refittedBases[base_hex] = true
	_log("%s 整备 %d 架（1T）" % [base_hex, picked.size()])
	return Result.success({"baseHex": base_hex, "refitIds": picked.map(func(unit: Dictionary) -> String: return unit.id)})


## §1.4a：地图外空军盒可免费整备任意架数，不占基地整备额度。
func refit_air_box(aircraft_ids: Array = []) -> Dictionary:
	if state.phase != Phase.AIRCRAFT_REFIT:
		return Result.failure("smolensk:refit-phase", "整备只在飞机整备阶段进行（15.1A）")
	var side := actor()
	var candidates: Array = []
	for unit: Dictionary in state.units.values():
		if unit.kind == "aircraft" and unit.side == side and unit.hex == "" and unit.get("active", false) != true:
			candidates.append(unit)
	if candidates.is_empty():
		return Result.failure("smolensk:refit-roster", "地图外空军盒没有非激活飞机")
	var picked: Array = []
	for unit: Dictionary in candidates:
		if aircraft_ids.is_empty() or unit.id in aircraft_ids:
			picked.append(unit)
	if picked.is_empty():
		return Result.failure("smolensk:refit-roster", "请选择要整备的飞机")
	for unit: Dictionary in picked:
		unit["active"] = true
	_log("地图外空军盒整备 %d 架（免费）" % picked.size())
	return Result.success({"refitIds": picked.map(func(unit: Dictionary) -> String: return unit.id)})


func flip_unit(id: String) -> Dictionary:
	return _run_action_bool(ModeActions.plan_flip(_action_context(), id))


func setup_move_unit(id: String, hex: String) -> Dictionary:
	return _run_action_bool(ModeActions.plan_setup_move(_action_context(), id, hex))


func setup_flip_unit(id: String) -> Dictionary:
	return _run_action_bool(ModeActions.plan_setup_flip(_action_context(), id))


func setup_toggle_reserve(id: String) -> Dictionary:
	return _run_action_bool(ModeActions.plan_setup_toggle_reserve(_action_context(), id))


func trace_rows(side: String) -> Array:
	var network: RefCounted = board.supply_network(state, side)
	var result: Array = []
	for hex: String in board.combat_hexes(state, side):
		var trace: Array = network.trace(hex)
		result.append({"hex": hex, "trace": trace})
	return result


func confirm_setup() -> Dictionary:
	if not is_setup_open():
		return Result.failure("setup:closed", "初设已完成")
	var side := actor()
	var confirmed: Array = state.get("setupConfirmed", [])
	if side in confirmed:
		return Result.failure("setup:actor", "本方已确认初设")
	confirmed.append(side)
	state["setupConfirmed"] = confirmed
	var other := Phase.other_side(side)
	if not other in confirmed:
		state["setupSide"] = other
		_log("%s 初设完成，等待 %s" % [side, other])
		return Result.success(true)
	state["setupFinished"] = true
	state["setupSide"] = ""
	_apply_setup_effects()
	var first := str(scenario.manifest.setup.first)
	state["phase"] = Phase.AIRCRAFT_REFIT
	state["phasing"] = first
	state["first"] = first
	state["spent"] = {}
	state["stopped"] = {}
	state["refittedBases"] = {}
	state["airMissions"] = {}
	_log("初设完成，进入 %s" % first)
	return Result.success(true)


func _apply_setup_effects() -> void:
	if bool(state.get("setupEffectsApplied", false)):
		return
	state["setupEffectsApplied"] = true
	var setup: Dictionary = scenario.get("effectiveSetup", scenario.scenario.get("setup", {}))
	for effect: Dictionary in setup.get("effects", []):
		if str(effect.get("kind", "")) != "formationDraw":
			continue
		var pool: Array = effect.get("poolFormations", []).duplicate()
		var rng: Dictionary = state.rng
		var selected: Array = []
		for group: Dictionary in effect.get("groups", []):
			var names: Array = []
			for index in mini(int(group.get("count", 0)), pool.size()):
				var draw := Rng.pick_index(rng, pool.size())
				if not draw.ok:
					break
				rng = draw.value.rng
				var picked: String = pool[draw.value.value]
				pool.remove_at(draw.value.value)
				if not picked.is_empty():
					names.append(picked)
			selected.append({"group": group, "formations": names})
		state.rng = rng
		for item: Dictionary in selected:
			var group: Dictionary = item.group
			for formation: String in item.formations:
				var group_kind := str(group.get("kind", ""))
				if int(group.get("shiftHexes", 0)) > 0 or group_kind == "shiftWest":
					var count := int(group.get("shiftHexes", 0))
					if count < 1:
						count = 3
					_shift_formation_west(formation, count)
				if group_kind == "mtrAufkSwap":
					_swap_formation_aufk(formation)
		state["formationDraw"] = selected


func _formation_units(formation: String) -> Array:
	var result: Array = []
	for unit: Dictionary in state.units.values():
		if str(unit.get("formation", "")) == formation and unit.hex != "":
			result.append(unit)
	return result


func _shift_formation_west(formation: String, hexes: int) -> void:
	for unit: Dictionary in _formation_units(formation):
		var current: String = unit.hex
		for step in hexes:
			var best := ""
			var best_col := int(board.cells.get(current, {}).get("col", 99))
			for neighbor: String in board.neighbors_of(current):
				var edge: Dictionary = board.edge_of(current, neighbor)
				if not edge.has("road"):
					continue
				if not board.area.has(neighbor):
					continue
				var col := int(board.cells.get(neighbor, {}).get("col", 99))
				if col < best_col:
					best_col = col
					best = neighbor
			if best == "":
				break
			current = best
		unit.hex = current


func _swap_formation_aufk(formation: String) -> void:
	var host_code := ""
	for unit: Dictionary in _formation_units(formation):
		var host_definition: Dictionary = catalog.groundUnits.get(str(unit.get("definitionId", "")), {})
		if str(host_definition.get("formation", "")) != "":
			host_code = str(host_definition.get("formation", ""))
			break
	var dead_index := -1
	var dead_definition: Dictionary = {}
	for index in state.deadPile.size():
		var entry: Dictionary = state.deadPile[index]
		if not str(entry.get("name", "")).to_lower().contains("aufk") \
				and not str(entry.get("unitId", "")).to_lower().contains("arm-rec"):
			continue
		var candidate: Dictionary = catalog.groundUnits.get(str(entry.get("unitId", "")), {})
		if candidate.is_empty():
			continue
		# 互换必须是该编队自己在死亡堆中的侦察营，不能拿别师/别装甲集群的算子顶替。
		if host_code != "" and str(candidate.get("formation", "")) != host_code:
			continue
		dead_index = index
		dead_definition = candidate
		break
	if dead_index < 0:
		return
	var units := _formation_units(formation)
	var victim: Dictionary = {}
	for unit: Dictionary in units:
		if not str(unit.get("definitionId", "")).ends_with("-mot-inf"):
			continue
		victim = unit
		break
	if victim.is_empty():
		return
	var dead: Dictionary = state.deadPile[dead_index]
	var definition: Dictionary = dead_definition
	var hex: String = victim.hex
	state.deadPile.remove_at(dead_index)
	state.units.erase(victim.id)
	state.deadPile.append({"name": victim.name, "unitId": victim.definitionId, "side": victim.side})
	var id := "%s-reinstate-%d" % [dead.unitId, state.units.size()]
	var face: String = "combat" if definition.get("factors", {}).has("combat") else "move"
	var combat: bool = definition.has("attackCapable") or definition.has("attack")
	var movement: Dictionary = definition.get("factors", {}).get(face, {})
	var total_steps := int(definition.get("steps", {}).get("total", 1))
	state.units[id] = {"id": id, "definitionId": dead.unitId, "name": dead.name, "kind": "ground",
		"side": dead.get("side", victim.side), "hex": hex, "steps": total_steps,
		"stepsLost": 0, "moveMode": face == "move", "mode": face, "isOrganic": false, "formation": formation,
		"combat": combat, "attackCapable": definition.get("attackCapable", false),
		"bracketed": definition.get("attackValueBracketed", false), "reserve": false, "fueled": not combat,
		"ability": definition.get("specialized", []), "abilities": definition.get("specialAbilities", []),
		"printedRe": float(definition.get("reSize", 0)), "printedSteps": total_steps,
		"allowance": float(movement.get("ma", 0)),
		"mobility": definition.get("mobilityByFace", {}).get(face, "leg"),
		"moveOnly": false}


func advance() -> Dictionary:
	if is_setup_open():
		return confirm_setup()
	if state.outcome != "" or not state.pending.is_empty():
		return Result.failure("smolensk:phase-pending", "先完成当前结算")
	var single_turn := bool(scenario.scenario.get("singlePlayerTurn", false))
	var leaving_phase: String = state.phase
	var leaving_actor: String = actor()
	if state.phase == Phase.REINFORCEMENT:
		var b_side: String = actor()
		if int(state.get("replSupplyPending", {}).get(b_side, 0)) > 0:
			return Result.failure("smolensk:supply-pending", "先放置可变增援所得的 SP")
		if not SpecialRepl.pending_returns(self, b_side).is_empty():
			return Result.failure("smolensk:special-repl-place", "先放置 1.6c 返场单位")
		if not single_turn and not state.get("variableRepl", {}).has("%d|%s" % [int(state.turn), b_side]):
			return Result.failure("smolensk:variable-repl", "先掷可变增援表（1.6b）")
		if not single_turn:
			if not SpecialRepl.pending_choice(self, b_side).is_empty():
				return Result.failure("smolensk:special-repl-choice", "先选定特殊补员第二项（1.6c）")
			if not SpecialRepl.stopped(self, b_side) and not SpecialRepl.done(self, b_side):
				return Result.failure("smolensk:special-repl", "先掷特殊补员表（1.6c）")
	if state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.COMBAT, Phase.EXPLOITATION]:
		var totals := {}
		for unit: Dictionary in state.units.values():
			if unit.side == actor() and unit.get("combat", false) and unit.hex != "":
				totals[unit.hex] = float(totals.get(unit.hex, 0)) + maxf(0, float(unit.printedRe) - float(unit.stepsLost))
				if totals[unit.hex] > Stacking.limit():
					return Result.failure("smolensk:stacking", "%s 超过通规堆叠上限" % unit.hex)
	if actor() == "axis" and not panzer_dg_obligations().is_empty():
		return Result.failure("smolensk:panzer-dg", "先对 3.4a 命中的装甲集群单位投 DG")
	if state.phase == Phase.SUPPLY:
		var supply := Supply.close(self)
		if not supply.ok:
			return supply
	var single := bool(scenario.scenario.get("singlePlayerTurn", false))
	var first := str(scenario.manifest.setup.get("first", "axis"))
	var cursor := {"phase": state.phase, "phasing": state.phasing, "first": first}
	var transition := TurnMachine.advance(cursor, actor(), single, single)
	if not transition.ok:
		return transition
	if transition.value.kind == "turn-end":
		state.turn = int(state.get("turn", 1)) + 1
		var total_turns := int(scenario.manifest.data.get("turns", scenario.turnDates.size()))
		if single or state.turn > total_turns:
			var profile := str(scenario.manifest.data.get("victoryProfile", "intro"))
			var trace: RefCounted = board.supply_network(state, "soviet")
			var outcome := Victory.assess(rule_data().victory, profile, "turn-end", board.date, true,
				state.control, func(hex: String, _side: String) -> bool: return trace.has_trace(hex))
			state.outcome = outcome.value.get("grade", outcome.value.get("outcome", outcome.value))
			_log("%s 结算完成" % scenario.manifest.data.get("title", scenario.scenario.get("title", "对局")))
			state["victoryDetail"] = outcome.value
		else:
			var dates: Array = scenario.turnDates
			if state.turn - 1 < dates.size():
				board.date = str(dates[state.turn - 1])
				state.date = board.date
			var next_first := first
			state.phase = Phase.AIRCRAFT_REFIT
			state.phasing = next_first
			state.first = next_first
			state.spent = {}
			state["stopped"] = {}
			# 专规 1.5 / 通规 17.0：新回合掷 1 骰，1 = 受限飞行，2–6 = 正常飞行。
			var weather_constants: Dictionary = catalog.documents.rulesConstants.get("smolensk", {}).get("weather", {})
			var weather_dice := _roll_dice(1)
			var weather_die := int(weather_dice[0]) if not weather_dice.is_empty() else 6
			var limited := weather_die <= int(weather_constants.get("limitedFlightMaxDice", 1))
			state["weather"] = {"ground": "good", "air": "limited" if limited else "normal",
				"die": weather_die}
			_log("第 %d 回合开始（%s）" % [state.turn, board.date])
			_log("天气：空中 %s（1 骰 %d）" % ["受限飞行" if limited else "正常飞行", weather_die])
	else:
		state.phase = transition.value.cursor.phase
		state.phasing = transition.value.cursor.phasing
		state.spent = {}
		state["stopped"] = {}
	if state.phase == Phase.AIRCRAFT_REFIT:
		state["refittedBases"] = {}
		state["airMissions"] = {}
	state["panzerDgResolved"] = {}
	if leaving_phase == Phase.REINFORCEMENT:
		var holdings: Dictionary = state.get("replHoldings", {}).get(leaving_actor, {})
		if not holdings.is_empty():
			holdings["ftr"] = 0
			holdings["tac"] = 0
	# 通规 14.8c：敌方空军任务放置的运输破坏标记，在下一敌方清理阶段移除。
	if state.phase == Phase.CLEANUP:
		var kept: Array = []
		for marker: Dictionary in state.get("markers", []):
			if marker.get("kind", "") == "trainbusting" and marker.get("cause", "") == "airMission" \
					and marker.get("side", "") != actor():
				continue
			kept.append(marker)
		state["markers"] = kept
	if state.phase == Phase.SUPPLY:
		Supply.open(self)
	_log("进入 %s" % state.phase)
	return Result.success(true)


func _log(message: String) -> void:
	_range_cache.clear()
	state.history.append(message)
## ── 空军任务与炮兵轰炸（Smolensk §§2.2/2.3d；OCS 10.0）──

func air_mission_plan(kind: String, plane_ids: Array, target: String) -> Dictionary:
	return AirPlanning.plan(self, kind, plane_ids, target)


func barrage_table(id := "barrage") -> Dictionary:
	var tables: Array = catalog.documents.chartsTables.tables
	for table: Dictionary in tables:
		if table.get("id", "") == id:
			return table
	return {}


func _roll_dice(count: int) -> Array:
	var result := Rng.roll_dice(state.rng, count)
	if not result.ok:
		return []
	state.rng = result.value.rng
	return result.value.value.faces


func _barrage_column(table: Dictionary, strength: float) -> int:
	return BarrageResolution.match_row_index(table.get("columns", []), int(roundi(strength)))


func _pay_barrage(cost: int, target_hex: String, firing_unit_id := "", source_id := "") -> Dictionary:
	if cost <= 0:
		return Result.success("")
	var actor_side: String = actor()
	var payer := {"id": "", "hex": target_hex, "side": actor_side, "formation": ""}
	if firing_unit_id != "" and state.units.has(firing_unit_id):
		payer = state.units[firing_unit_id]
	var sources: Array = payment_sources(payer, cost, "barrage").filter(func(entry: Dictionary): return entry.get("side", actor_side) == actor_side)
	if sources.is_empty():
		return Result.failure("smolensk:barrage-supply", "没有可支付轰炸费用的补给来源")
	var chosen := ""
	if source_id != "":
		for entry: Dictionary in sources:
			if str(entry.get("id", "")) == source_id:
				chosen = source_id
				break
		if chosen == "":
			return Result.failure("smolensk:barrage-supply", "所选来源无法支付本次轰炸")
	else:
		chosen = str(sources[0].get("id", ""))
	spend(chosen, cost)
	return Result.success(chosen)


func _apply_barrage_code(code: String, target: String, enemy: String, kind := "artillery",
		hedgehog_level := 0, has_spotter := true) -> Dictionary:
	var facts := {"kind": kind, "hedgehogLevel": hedgehog_level, "hasSpotter": has_spotter}
	var parsed := BarrageResolution.outcome_code(code, facts)
	if parsed.ok and bool(parsed.value.needsHalfDie):
		var die := _roll_dice(1)
		facts["halfDie"] = int(die[0]) if not die.is_empty() else 1
		parsed = BarrageResolution.outcome_code(code, facts)
	if not parsed.ok:
		return parsed
	var outcome: Dictionary = parsed.value
	var report: Dictionary = {"code": code, "stepLosses": 0, "dg": false, "destroyed": [], "outcome": outcome}
	var remaining := int(outcome.stepLosses)
	if remaining > 0:
		var ids: Array = units_at(target).filter(func(unit: Dictionary):
			return unit.side == enemy and unit.get("combat", false)).map(func(unit: Dictionary):
			return str(unit.id))
		while remaining > 0:
			var took := false
			for id: String in ids:
				if remaining <= 0:
					break
				if not state.units.has(id):
					continue
				var victim: Dictionary = state.units[id]
				var current := int(victim.get("steps", 0))
				if current <= 0:
					continue
				victim["steps"] = current - 1
				victim["stepsLost"] = int(victim.get("stepsLost", 0)) + 1
				remaining -= 1
				report.stepLosses += 1
				took = true
				if int(victim.steps) <= 0:
					victim["destroyedByEnemy"] = true
					state.units.erase(id)
					state.deadPile.append(victim.duplicate(true))
					report.destroyed.append(id)
				else:
					victim["reduced"] = true
			if not took:
				break
	# 通规 5.10a：DG 落到该格全部敌方战斗单位，而不是只记一个格级标记。
	if bool(outcome.dg):
		Modes.disorganize_hex(state.units, target, enemy)
		report.dg = true
	return Result.success(report)


func execute_air_mission(kind: String, plane_ids: Array, target: String) -> Dictionary:
	var planned := AirPlanning.plan(self, kind, plane_ids, target)
	if not planned.ok:
		return planned
	var side: String = actor()
	if kind == "barrage":
		var strength := 0.0
		for id: String in plane_ids:
			var unit: Dictionary = state.units.get(id, {})
			var definition: Dictionary = catalog.aircraft.get(unit.definitionId, {})
			strength += float(definition.get("barrageStrengthBack", 0) if unit.get("reduced", false) else definition.get("barrageStrength", 0))
		var table := barrage_table("barrage")
		var column := _barrage_column(table, strength)
		if table.is_empty() or column < 0:
			return Result.failure("smolensk:barrage-table", "轰炸表缺少对应列")
		var cost := int(table.get("cost", [])[column]) + AirMission.bombing_supply_cost()
		var payer_hex := str(state.units.get(plane_ids[0], {}).get("hex", target))
		var paid := _pay_barrage(cost, payer_hex)
		if not paid.ok:
			return paid
		var dice := _roll_dice(2)
		if dice.is_empty():
			return Result.failure("smolensk:barrage-dice", "无法掷骰")
		var outcome: String = str(table.grid[int(dice[0]) + int(dice[1]) - 2][column])
		var applied := _apply_barrage_code(outcome, target, Phase.other_side(side), "air",
			int(board.forts.get(target, {}).get("level", 0)), true)
		if not applied.ok:
			return applied
		var report: Dictionary = applied.value
		report["strength"] = strength
		report["column"] = column
		report["dice"] = dice
		report["cost"] = cost
		state.airMissions[side] = {"kind": kind, "planes": plane_ids.duplicate(), "target": target, "outcome": report}
		for id: String in plane_ids:
			if state.units.has(id):
				state.units[id]["active"] = false
		_log("空军轰炸 %s：%s（%s）" % [target, outcome, str(dice)])
		return Result.success(report)
	var outcome := {}
	if kind == "trainbusting":
		var placed := place_air_trainbusting(target, side)
		if not placed.ok:
			return placed
		outcome = placed.value
	state.airMissions[side] = {"kind": kind, "planes": plane_ids.duplicate(), "target": target, "outcome": outcome}
	for id: String in plane_ids:
		if state.units.has(id):
			state.units[id]["active"] = false
	_log("空军任务 %s → %s" % [kind, target])
	return Result.success({"kind": kind, "target": target, "planes": plane_ids.duplicate(), "outcome": outcome})


func artillery_candidates() -> Array:
	var side: String = actor()
	var rows: Array = []
	for unit: Dictionary in state.units.values():
		if unit.get("side") != side or unit.get("combat", false) != true or unit.get("hex", "") == "":
			continue
		var stats := unit_stats(unit)
		if float(stats.get("barrage", 0)) >= 1.0 and float(stats.get("range", 0)) >= 1.0:
			rows.append(unit)
	return rows


func _barrage_hex_key(target: String) -> String:
	return "%d:%s:%s:%s" % [int(state.get("turn", 1)), str(state.get("phasing", "")), str(state.phase), target]


## §10.0b：与目标格相邻的友方战斗单位可作为合法观察员。
func _has_barrage_spotter(side: String, target: String) -> bool:
	for neighbor: String in board.neighbors_of(target):
		for unit: Dictionary in units_at(neighbor):
			if unit.get("side") == side and unit.get("combat", false) == true and unit.get("hex", "") != "":
				return true
	return false


func _barrage_enemy_units(side: String, target: String) -> Array:
	return units_at(target).filter(func(unit: Dictionary): return unit.get("side") != side and unit.get("combat", false) == true)


## §10.0–10.1b：炮兵炮击宣告前的完整校验与预览；付款按移位前初始列计费。
func artillery_barrage_preview(unit_ids: Array, target: String) -> Dictionary:
	if not state.pending.is_empty() or state.outcome != "":
		return Result.failure("smolensk:barrage-window", "先完成当前结算")
	if not (state.phase in [Phase.REACTION, Phase.COMBAT, Phase.EXPLOITATION]):
		return Result.failure("smolensk:barrage-window", "当前阶段不可炮击")
	if unit_ids.is_empty() or not board.area.has(target):
		return Result.failure("smolensk:barrage-target", "请选择本方炮兵与目标格")
	if state.get("barraged", {}).has(_barrage_hex_key(target)):
		return Result.failure("smolensk:barrage-hex", "本阶段该格已轰炸")
	var side: String = actor()
	var strength := 0.0
	var artillery_hexes: Array = []
	for id: String in unit_ids:
		var unit: Dictionary = state.units.get(id, {})
		if unit.is_empty() or unit.get("side") != side or unit.get("combat", false) != true or unit.get("hex", "") == "":
			return Result.failure("smolensk:barrage-battery", "只能选择本方战斗单位炮兵")
		if state.spent.has(id):
			return Result.failure("smolensk:barrage-spent", "该炮兵本阶段已行动")
		artillery_hexes.append(str(unit.hex))
		var stats := unit_stats(unit)
		var distance: int = board.distance(unit.hex, target)
		if distance < 0 or distance > int(stats.get("range", 0)):
			return Result.failure("smolensk:barrage-range", "%s 超出射程" % unit.name)
		strength += float(stats.get("barrage", 0))
	if _barrage_enemy_units(side, target).is_empty():
		return Result.failure("smolensk:barrage-target", "目标格没有敌方战斗单位")
	# 专规 2.3d：苏军合并地面轰炸时所有炮兵必须同格。
	var stack_refusal: Variant = SovietRules.barrage_stack_refusal({"side": side, "artilleryHexes": artillery_hexes})
	if stack_refusal != null:
		return Result.failure(stack_refusal.code, stack_refusal.message)
	if strength < 1.0:
		return Result.failure("smolensk:barrage-strength", "轰炸值不足 1")
	var table := barrage_table("barrage")
	var initial_column := _barrage_column(table, strength)
	if table.is_empty() or initial_column < 0:
		return Result.failure("smolensk:barrage-table", "轰炸表缺少对应列")
	var enemies := _barrage_enemy_units(side, target)
	var density_entries: Array = []
	for unit: Dictionary in enemies:
		density_entries.append({
			"re": maxf(0.0, float(unit.get("printedRe", 0.0)) - float(unit.get("stepsLost", 0))),
			"formation": str(unit.get("formation", "")),
			"multiStep": int(unit.get("printedSteps", 1)) > 1,
		})
	var density := BarrageResolution.density(density_entries)
	var has_spotter := _has_barrage_spotter(side, target)
	var strategic_target := enemies.any(func(unit: Dictionary): return Modes.is_strategic(unit))
	var cell: Dictionary = board.cells.get(target, {})
	var shifts := BarrageResolution.shifts({
		"density": density, "terrain": str(cell.get("terrain", "Open")),
		"hedgehog": int(board.forts.get(target, {}).get("level", 0)),
		"spotter": has_spotter, "strategicTarget": strategic_target})
	var column := clampi(initial_column + BarrageResolution.shift_sum(shifts), 0, table.columns.size() - 1)
	var costs: Array = table.get("cost", [])
	var cost := int(costs[initial_column]) if initial_column < costs.size() else 0
	var firing: Dictionary = state.units.get(str(unit_ids[0]), {})
	var sources: Array = payment_sources(firing, cost, "barrage").filter(
		func(entry: Dictionary): return entry.get("side", side) == side)
	return Result.success({
		"target": target, "batteries": unit_ids.duplicate(), "strength": strength,
		"initialColumn": initial_column, "column": column, "density": density,
		"shifts": shifts, "shiftSum": BarrageResolution.shift_sum(shifts),
		"cost": cost, "sources": sources, "hasSpotter": has_spotter,
		"strategicTarget": strategic_target})


func artillery_barrage(unit_ids: Array, target: String, source_id := "") -> Dictionary:
	var preview := artillery_barrage_preview(unit_ids, target)
	if not preview.ok:
		return preview
	var plan: Dictionary = preview.value
	var side: String = actor()
	var paid := _pay_barrage(int(plan.cost), target, str(unit_ids[0]), source_id)
	if not paid.ok:
		return paid
	var table := barrage_table("barrage")
	var dice := _roll_dice(2)
	if dice.is_empty():
		return Result.failure("smolensk:barrage-dice", "无法掷骰")
	var column := int(plan.column)
	var outcome := str(table.grid[int(dice[0]) + int(dice[1]) - 2][column])
	var applied := _apply_barrage_code(outcome, target, Phase.other_side(side), "artillery",
		int(board.forts.get(target, {}).get("level", 0)), bool(plan.hasSpotter))
	if not applied.ok:
		return applied
	var report: Dictionary = applied.value
	report["strength"] = plan.strength
	report["initialColumn"] = plan.initialColumn
	report["column"] = column
	report["shifts"] = plan.shifts
	report["hasSpotter"] = plan.hasSpotter
	report["dice"] = dice
	report["cost"] = plan.cost
	report["source"] = paid.value
	if not state.has("barraged"):
		state["barraged"] = {}
	state["barraged"][_barrage_hex_key(target)] = true
	for id: String in unit_ids:
		state.spent[id] = true
	_log("炮击 %s：%s（%s）" % [target, outcome, str(dice)])
	return Result.success(report)


## ── 专规 3.3b 治安需求 / 通规 14.8 运输破坏标记 ──
func trainbusting_markers() -> Array:
	var result: Array = []
	for marker: Dictionary in state.get("markers", []):
		if marker.get("kind", "") == "trainbusting":
			result.append(marker)
	return result


## 进入敌方运输破坏区：标记格 +1 MP；相邻格对非步行单位 +1 MP（14.8b/c，重叠不叠加）。
func _trainbusting_surcharge(side: String, mobility: String, to_hex: String) -> float:
	for marker: Dictionary in state.get("markers", []):
		if marker.get("kind", "") != "trainbusting" or marker.get("side", "") == side:
			continue
		if marker.get("hex", "") == to_hex:
			return 1.0
		if mobility != "leg" and board.neighbors_of(str(marker.get("hex", ""))).has(to_hex):
			return 1.0
	return 0.0


func security_cities() -> Array:
	var rows: Array = []
	var axis_combat: Dictionary = board.combat_hexes(state, "axis")
	for hex: String in board.cells:
		var cell: Dictionary = board.cells[hex]
		if not cell.has("city"):
			continue
		var occupied := false
		for unit: Dictionary in units_at(hex):
			if unit.get("side", "") == "axis" and unit.get("attackCapable", false):
				occupied = true
				break
		var covered := false
		for neighbor: String in board.neighbors_of(hex):
			if axis_combat.has(neighbor):
				covered = true
				break
		var has_marker := false
		for marker: Dictionary in state.get("markers", []):
			if marker.get("kind", "") == "trainbusting" and marker.get("hex", "") == hex \
					and marker.get("cause", "") == "securityNeeds":
				has_marker = true
				break
		var city: Dictionary = cell.city
		rows.append({"hex": hex, "name": str(city.get("name", "")),
			"control": str(state.control.get(hex, "")), "attackCapable": occupied,
			"axisZoc": covered, "hasSecurityMarker": has_marker})
	return rows


func security_review() -> Dictionary:
	var changes: Dictionary = AxisRules.security_changes(security_cities(), state.phase)
	changes["markers"] = trainbusting_markers()
	return changes


## 专规 3.3b：任意阶段可补放治安标记，只能放在检查结果所列的城市格。
func place_security_marker(hex: String) -> Dictionary:
	if state.outcome != "" or not board.area.has(hex):
		return Result.failure("smolensk:security-hex", "无效城市格")
	var review := security_review()
	if not review.get("placeAt", []).has(hex):
		return Result.failure("smolensk:security-not-needed", "该城当前不需要治安标记")
	state.markers.append({"id": "trainbusting:%s:security" % hex, "kind": "trainbusting",
		"hex": hex, "side": "soviet", "cause": "securityNeeds"})
	_log("治安标记 → %s（3.3b）" % hex)
	return Result.success(true)


## 专规 3.3b：仅清理阶段可移除满足条件或已转苏控城市的治安标记。
func remove_security_marker(hex: String) -> Dictionary:
	if state.outcome != "" or state.phase != Phase.CLEANUP:
		return Result.failure("smolensk:security-phase", "仅清理阶段可移除治安标记")
	var review := security_review()
	if not review.get("removeAt", []).has(hex):
		return Result.failure("smolensk:security-still-needed", "该城治安需求尚未满足")
	var kept: Array = []
	for marker: Dictionary in state.get("markers", []):
		if marker.get("kind", "") == "trainbusting" and marker.get("hex", "") == hex \
				and marker.get("cause", "") == "securityNeeds":
			continue
		kept.append(marker)
	if kept.size() == state.markers.size():
		return Result.failure("smolensk:security-marker", "该城没有治安标记")
	state["markers"] = kept
	_log("移除治安标记 %s（3.3b）" % hex)
	return Result.success(true)


## ── 专规 3.4 / 3.4a 装甲集群分界线 ──
func _hex_cr(hex: String) -> Array:
	var parts := hex.split(".")
	if parts.size() != 2:
		return [0, 0]
	return [int(parts[0]), int(parts[1])]


func _panzer_boundary_path() -> Array:
	if not _panzer_path.is_empty():
		return _panzer_path
	var raw: Variant = catalog.documents.mapConfig.get("panzerGroupBoundary", [])
	if not (raw is Array) or raw.is_empty():
		return []
	var pair: Array = raw[0] if raw[0] is Array else raw
	if pair.size() < 2:
		return []
	var first: Dictionary = pair[0]
	var last: Dictionary = pair[pair.size() - 1]
	var start := "%02d.%02d" % [int(first.col), int(first.row)]
	var end := "%02d.%02d" % [int(last.col), int(last.row)]
	var previous := {start: null}
	var queue: Array = [start]
	while not queue.is_empty():
		var current: String = queue.pop_front()
		if current == end:
			break
		for next: String in board.neighbors_of(current):
			if previous.has(next):
				continue
			var edge: Dictionary = board.edge_of(current, next)
			if edge.get("multiTrack", false) != true:
				continue
			previous[next] = current
			queue.append(next)
	if not previous.has(end):
		return []
	var path: Array = []
	var node: Variant = end
	while node != null:
		path.append(str(node))
		node = previous.get(node, null)
	path.reverse()
	_panzer_path = path
	return _panzer_path


func _panzer_boundary_side(hex: String) -> String:
	var path := _panzer_boundary_path()
	if path.is_empty():
		return "onLine"
	var cr := _hex_cr(hex)
	var col: int = cr[0]
	var row: int = cr[1]
	var rows: Array = []
	var western: Array = []
	var eastern: Array = []
	for phex: String in path:
		var p := _hex_cr(phex)
		if int(p[0]) == col:
			rows.append(int(p[1]))
		elif int(p[0]) < col:
			western.append(p)
		elif eastern.is_empty():
			eastern.append(p)
	if not rows.is_empty():
		var low: int = rows.min()
		var high: int = rows.max()
		if row > high:
			return "north"
		if row < low:
			return "south"
		return "onLine"
	var west: Array = western.back() if not western.is_empty() else _hex_cr(str(path[0]))
	var east: Array = eastern[0] if not eastern.is_empty() else _hex_cr(str(path[path.size() - 1]))
	var span: float = float(int(east[0]) - int(west[0]))
	if is_zero_approx(span):
		if row > int(west[1]):
			return "north"
		if row < int(west[1]):
			return "south"
		return "onLine"
	var line_row: float = float(int(west[1])) + (float(col - int(west[0])) / span) * float(int(east[1]) - int(west[1]))
	var delta: float = float(row) - line_row
	if absf(delta) < 0.5:
		return "onLine"
	return "north" if delta > 0.0 else "south"


func _orsha_hex() -> String:
	for hex: String in board.cells:
		var cell: Dictionary = board.cells[hex]
		if cell.has("city") and str(cell.city.get("name", "")) == "Orsha":
			return hex
	return "18.18"


func _panzer_option_ignored() -> bool:
	var options: Dictionary = state.get("options", {})
	for item: Variant in options.get("agreedOptions", []):
		var text := str(item)
		if text.contains("4.1a") and text.contains("3.4"):
			return true
	return false


func _panzer_raw_obligations() -> Array:
	var rules: Dictionary = catalog.documents.rulesConstants.get("smolensk", {})
	var end_date := str(rules.get("panzerGroupConstraintEnd", "1941-08-19"))
	var date := str(state.get("date", board.date))
	if date >= end_date or _panzer_option_ignored():
		return []
	var groups := {"guderian": [], "hoth": []}
	for unit: Dictionary in state.units.values():
		if unit.get("side", "") != "axis" or str(unit.get("hex", "")) == "" or unit.get("kind", "") == "aircraft":
			continue
		var definition: Dictionary = catalog.groundUnits.get(str(unit.get("definitionId", "")), {})
		var group := str(definition.get("panzerGroup", ""))
		if groups.has(group):
			groups[group].append(unit)
	var orsha := _orsha_hex()
	var orsha_cr := _hex_cr(orsha)
	var west_cr := _hex_cr(str(_panzer_boundary_path()[0])) if not _panzer_boundary_path().is_empty() else [19, 19]
	var obligations: Array = []
	for group: String in ["guderian", "hoth"]:
		var members: Array = groups[group]
		if members.is_empty():
			continue
		var other_group := "hoth" if group == "guderian" else "guderian"
		var others: Array = groups[other_group]
		var cross: Array = []
		for unit: Dictionary in members:
			for other: Dictionary in others:
				if unit.hex == other.hex or board.neighbors_of(str(unit.hex)).has(str(other.hex)):
					cross.append(str(unit.id))
					break
		if not cross.is_empty():
			obligations.append({"group": group, "unitIds": cross, "reason": "crossGroupStackedOrAdjacent"})
			continue
		var allowed := "south" if group == "guderian" else "north"
		var wrong: Array = []
		for unit: Dictionary in members:
			var cr := _hex_cr(str(unit.hex))
			var in_scope: bool = int(cr[0]) >= int(west_cr[0]) and int(cr[0]) > int(orsha_cr[0])
			if not in_scope:
				continue
			var side := _panzer_boundary_side(str(unit.hex))
			if side != "onLine" and side != allowed:
				wrong.append(str(unit.id))
		if not wrong.is_empty():
			obligations.append({"group": group, "unitIds": wrong, "reason": "wrongSideOfLineEastOfOrsha"})
	return obligations


func panzer_dg_obligations() -> Array:
	var resolved: Dictionary = state.get("panzerDgResolved", {})
	return _panzer_raw_obligations().filter(func(item: Dictionary): return not resolved.has(str(item.group)))


func apply_panzer_dg(unit_id: String) -> Dictionary:
	if state.outcome != "":
		return Result.failure("smolensk:outcome", "对局已结束")
	for obligation: Dictionary in panzer_dg_obligations():
		if obligation.unitIds.has(unit_id):
			if not state.units.has(unit_id):
				return Result.failure("smolensk:panzer-unit", "单位不在场")
			state.units[unit_id]["disorganized"] = true
			state.panzerDgResolved[str(obligation.group)] = unit_id
			_log("%s 投 DG：%s（3.4a %s）" % [str(obligation.group), state.units[unit_id].get("name", unit_id), obligation.reason])
			return Result.success(true)
	return Result.failure("smolensk:panzer-dg", "该单位当前不属于 3.4a 命中单位")


func _panzer_option_enabled(token: String) -> bool:
	for item: Variant in state.get("options", {}).get("agreedOptions", []):
		if str(item).contains(token):
			return true
	return false


func _panzer_rules_active() -> bool:
	if not _panzer_option_enabled("3.4b"):
		return false
	var end := str(catalog.documents.rulesConstants.get("smolensk", {}).get("panzerGroupConstraintEnd", "1941-08-19"))
	return str(state.get("date", "")) < end


func _panzer_dump_allowed(dump: Dictionary, unit: Dictionary, purpose: String) -> bool:
	if not _panzer_rules_active() or str(dump.get("side", "")) != "axis" or str(unit.get("side", "")) != "axis":
		return true
	if purpose not in ["fuel", "combat", "barrage"]:
		return true
	var definition: Dictionary = catalog.groundUnits.get(str(unit.get("definitionId", "")), {})
	var formation_group := str(definition.get("panzerGroup", ""))
	if formation_group == "":
		return true
	var dump_group := str(dump.get("panzerGroup", ""))
	return dump_group != "" and dump_group == formation_group


## 专规 3.4b（可选）：玩家给地图上轴方 SP 补给堆指定装甲集群归属。
func assign_dump_panzer_group(dump_id: String, group: String) -> Dictionary:
	if not _panzer_rules_active():
		return Result.failure("smolensk:panzer-group-option", "未启用 3.4b 或装甲集群分界约束已到期")
	if group not in ["guderian", "hoth"]:
		return Result.failure("smolensk:panzer-group-name", "装甲集群须为 Guderian 或 Hoth")
	if not state.dumps.has(dump_id):
		return Result.failure("smolensk:panzer-dump", "补给堆不在场")
	var dump: Dictionary = state.dumps[dump_id]
	if str(dump.get("side", "")) != "axis" or int(dump.get("tokens", 0)) <= 0:
		return Result.failure("smolensk:panzer-dump", "这里没有轴方 SP 补给堆")
	dump["panzerGroup"] = group
	_log("补给堆 %s 归属 %s（3.4b）" % [str(dump.get("hex", dump_id)), group])
	return Result.success({"dumpId": dump_id, "panzerGroup": group})


func _add_repl_supply(side: String, points: int) -> void:
	if points <= 0:
		return
	state.replSupplyPending[side] = int(state.replSupplyPending.get(side, 0)) + points
	if side != "axis" or not _panzer_rules_active():
		return
	if not state.has("supplyGroupPending"):
		state["supplyGroupPending"] = {"guderian": 0, "hoth": 0}
	# Supply Table 到货均分，奇数点归 Guderian。
	var guderian := int(ceil(points / 2.0))
	state.supplyGroupPending["guderian"] = int(state.supplyGroupPending.get("guderian", 0)) + guderian
	state.supplyGroupPending["hoth"] = int(state.supplyGroupPending.get("hoth", 0)) + (points - guderian)


## 专规 2.4：慢动员。被锁师在苏军增援阶段按当回合集团军配额解锁。
func _mobilization_rows() -> Array:
	var smol: Dictionary = catalog.documents.rulesConstants.get("smolensk", {})
	var slow: Variant = smol.get("slowMobilization", {})
	if slow is Dictionary and slow.has("table"):
		return slow.get("table", [])
	return smol.get("mobilization", [])


func _mobilization_key(army: String) -> String:
	return "%d|%s" % [int(state.get("turn", 0)), army]


func _mobilization_unlocked_this_turn(army: String) -> int:
	return int(state.get("mobilizationUnlocked", {}).get(_mobilization_key(army), 0))


func mobilization_quota_for(army: String) -> int:
	var date := str(state.get("date", board.date))
	var total := 0
	for row: Dictionary in _mobilization_rows():
		if str(row.get("date", "")) == date and str(row.get("army", "")) == army:
			total += int(row.get("unlockDivisions", 0))
	return total


func mobilization_status(side := "soviet") -> Dictionary:
	var date := str(state.get("date", board.date))
	var armies := {}
	for row: Dictionary in _mobilization_rows():
		if str(row.get("date", "")) != date:
			continue
		var army := str(row.get("army", ""))
		armies[army] = int(armies.get(army, 0)) + int(row.get("unlockDivisions", 0))
	var result := {}
	for army: String in armies:
		var quota := int(armies[army])
		var used := _mobilization_unlocked_this_turn(army)
		var locked_ids: Array = []
		for id: String in state.units:
			var unit: Dictionary = state.units[id]
			if unit.get("side", "") == side and unit.get("locked", false) and str(unit.get("slowMobilizationArmy", "")) == army:
				locked_ids.append(id)
		var remaining := maxi(0, quota - used)
		result[army] = {"quota": quota, "unlocked": used, "remaining": remaining,
			"required": mini(remaining, locked_ids.size()), "lockedIds": locked_ids}
	return result


func _mobilization_unlock_refusal(unit_id: String) -> String:
	if state.outcome != "":
		return "对局已结束"
	if state.phase != Phase.REINFORCEMENT:
		return "慢动员解锁只在增援阶段进行（2.4）"
	if actor() != "soviet":
		return "只有苏军可解锁慢动员师（2.4）"
	var unit: Dictionary = state.units.get(unit_id, {})
	if unit.is_empty() or unit.get("side", "") != "soviet":
		return "只能解锁苏军单位"
	if not unit.get("locked", false):
		return "该单位未被锁定"
	var army := str(unit.get("slowMobilizationArmy", ""))
	if army == "":
		return "该单位没有慢动员集团军归属"
	if mobilization_quota_for(army) <= 0:
		return "今日该集团军没有解锁配额（2.4）"
	if _mobilization_unlocked_this_turn(army) >= mobilization_quota_for(army):
		return "该集团军本回合解锁配额已用完（2.4）"
	return ""


func can_unlock_mobilization(unit_id: String) -> bool:
	return _mobilization_unlock_refusal(unit_id) == ""


func unlock_mobilization_unit(unit_id: String) -> Dictionary:
	var refusal := _mobilization_unlock_refusal(unit_id)
	if refusal != "":
		return Result.failure("smolensk:mobilization-unlock", refusal)
	var unit: Dictionary = state.units[unit_id]
	var army := str(unit.get("slowMobilizationArmy", ""))
	unit["locked"] = false
	if not state.has("mobilizationUnlocked"):
		state["mobilizationUnlocked"] = {}
	var key := _mobilization_key(army)
	state.mobilizationUnlocked[key] = _mobilization_unlocked_this_turn(army) + 1
	_log("%s 集团军 %s 解锁（2.4，剩余 %d）" % [army, unit.get("name", unit_id),
		maxi(0, mobilization_quota_for(army) - _mobilization_unlocked_this_turn(army))])
	return Result.success({"unitId": unit_id, "army": army,
		"remaining": maxi(0, mobilization_quota_for(army) - _mobilization_unlocked_this_turn(army))})


## 与 Web 版 2.4 面板一致：按集团军整批提交，选中数必须等于本回合应解锁数。
func unlock_mobilization_batch(army: String, ids: Array) -> Dictionary:
	var status: Dictionary = mobilization_status("soviet")
	if not status.has(army):
		return Result.failure("smolensk:mobilization-army", "今日该集团军没有解锁配额（2.4）")
	var group: Dictionary = status[army]
	var required := int(group.get("required", 0))
	if required <= 0:
		return Result.failure("smolensk:mobilization-none", "该集团军本回合没有待解锁的师")
	var seen := {}
	for raw: Variant in ids:
		var unit_id := str(raw)
		if seen.has(unit_id) or not group.get("lockedIds", []).has(unit_id):
			return Result.failure("smolensk:mobilization-unit", "只能选择该集团军仍锁定的不同师")
		seen[unit_id] = true
	if ids.size() != required:
		return Result.failure("smolensk:mobilization-fill", "须等额选择 %d 个师" % required)
	var unlocked: Array = []
	for raw: Variant in ids:
		var unit_id := str(raw)
		var result := unlock_mobilization_unit(unit_id)
		if not result.ok:
			return result
		unlocked.append(unit_id)
	return Result.success({"army": army, "unlockedIds": unlocked, "required": required})


## 通规 10.0c / 14.8c：空军运输破坏任务成功后在目标格放本方的运输破坏标记。
func place_air_trainbusting(target: String, side: String) -> Dictionary:
	if not board.area.has(target):
		return Result.failure("smolensk:trainbusting-hex", "无效目标格")
	for marker: Dictionary in state.get("markers", []):
		if marker.get("kind", "") == "trainbusting" and marker.get("hex", "") == target:
			return Result.success(marker)
	var marker := {"id": "trainbusting:%s:air" % target, "kind": "trainbusting",
		"hex": target, "side": side, "cause": "airMission"}
	state.markers.append(marker)
	return Result.success(marker)


## ── B 阶段增援到达链（OCS 13.6 / 专规 1.6a、2.1、2.4）──

func arrival_plan(side := "", date := "") -> Dictionary:
	return Arrivals.plan(self, side, date)


func arrival_place(index: int, hex: String, record_id := "", in_air_box := false) -> Dictionary:
	var placed := Arrivals.place(self, index, hex, record_id, in_air_box)
	if placed.ok:
		_log("增援落位 %s → %s" % [hex if hex != "" else "盒", str(placed.value.get("units", []))])
	return placed


func arrival_remove(index: int) -> Dictionary:
	return Arrivals.apply_removal(self, index)


func arrival_library(side: String, filter := "") -> Array:
	return Arrivals.library_records(self, side, filter)


func arrival_aircraft_library(side: String) -> Array:
	return Arrivals.aircraft_records(self, side)

## ── 可变增援、特殊补员与重建（专规 §1.6b/1.6c、§3.3c、§3.6）──

func variable_reinforcement_record(side := "") -> Dictionary:
	var key := "%d|%s" % [int(state.get("turn", 1)), side if side != "" else actor()]
	return state.get("variableRepl", {}).get(key, {})


func roll_variable_reinforcement() -> Dictionary:
	if state.phase != Phase.REINFORCEMENT or is_setup_open() or state.outcome != "" or not state.pending.is_empty():
		return Result.failure("smolensk:variable-repl-phase", "只能在增援阶段掷可变增援表")
	var side: String = actor()
	var key := "%d|%s" % [int(state.get("turn", 1)), side]
	if state.get("variableRepl", {}).has(key):
		return Result.failure("smolensk:variable-repl-done", "本回合该方的可变增援已掷")
	var date: String = str(board.date)
	var rolls := {}
	var supply_faces := _roll_dice(2)
	var repl_faces := _roll_dice(2)
	if supply_faces.size() < 2 or repl_faces.size() < 2:
		return Result.failure("smolensk:variable-repl-dice", "掷骰失败")
	rolls["supply"] = int(supply_faces[0]) + int(supply_faces[1])
	rolls["repl"] = int(repl_faces[0]) + int(repl_faces[1])
	var constants: Dictionary = catalog.documents.rulesConstants.get("smolensk", {})
	if side == "axis" and date >= str(constants.get("variableExitStart", "1941-08-19")) and not bool(state.get("variableExitResolved", false)):
		var exit_faces := _roll_dice(1)
		if exit_faces.size() == 1:
			rolls["exit"] = int(exit_faces[0])
	if side == "axis" and date >= str(constants.get("randomEventFrom", "1941-07-19")) and date <= str(constants.get("randomEventTo", "1941-08-15")):
		var event_faces := _roll_dice(2)
		if event_faces.size() == 2:
			rolls["random"] = int(event_faces[0]) + int(event_faces[1])
	var planned := VariableReinforcement.plan(self, side, date, rolls)
	if not planned.ok:
		return planned
	var value: Dictionary = planned.value
	value["rolls"] = rolls
	state.variableRepl[key] = value.duplicate(true)
	var repl: Dictionary = value.get("replacements", {})
	var holdings: Dictionary = state.replHoldings[side]
	for kind: String in ["ftr", "tac", "pax", "eq"]:
		holdings[kind] = int(holdings.get(kind, 0)) + int(repl.get(kind, 0))
	_add_repl_supply(side, int(value.get("sp", 0)))
	var event: Variant = value.get("randomEvent")
	if event is Dictionary and not event.is_empty():
		if str(event.get("kind", "")) == "supply_train":
			_add_repl_supply(side, int(event.get("sp", 2)))
		elif str(event.get("kind", "")) == "aircraft":
			_deactivate_event_aircraft(side, str(event.get("aircraft", "")))
	var exit: Variant = value.get("variableExit")
	if exit is Dictionary and bool(exit.get("resolved", false)):
		state["variableExitResolved"] = true
		_remove_formation_everywhere(str(exit.get("formation", "")))
	_log(str(value.get("detail", "可变增援")))
	return Result.success(value)


func variable_supply_candidates() -> Array:
	if state.phase != Phase.REINFORCEMENT or is_setup_open():
		return []
	var side: String = actor()
	if int(state.get("replSupplyPending", {}).get(side, 0)) <= 0:
		return []
	return Arrivals.edge_source_candidates(self, side, str(board.date))


func place_variable_supply(hex: String) -> Dictionary:
	if state.phase != Phase.REINFORCEMENT or is_setup_open():
		return Result.failure("smolensk:variable-supply-phase", "当前不在增援阶段")
	var side: String = actor()
	if int(state.get("replSupplyPending", {}).get(side, 0)) <= 0:
		return Result.failure("smolensk:variable-supply-empty", "没有待放置的 SP")
	if not variable_supply_candidates().has(hex):
		return Result.failure("smolensk:variable-supply-hex", "SP 只能落到本国开放的边缘补给源")
	var dump_id: String = "%s:hex:%s" % [side, hex]
	var existing: Dictionary = state.dumps.get(dump_id, {})
	var group := ""
	if side == "axis" and _panzer_rules_active():
		if not state.has("supplyGroupPending"):
			state["supplyGroupPending"] = {"guderian": 0, "hoth": 0}
		var quotas: Dictionary = state.supplyGroupPending
		for choice: String in ["guderian", "hoth"]:
			if int(quotas.get(choice, 0)) > 0 and (existing.is_empty() or str(existing.get("panzerGroup", "")) == choice):
				group = choice
				break
		if group == "":
			return Result.failure("smolensk:panzer-supply-group", "该格已有其他装甲集群的补给堆，或本批新 SP 的集群配额已分配完")
	if existing.is_empty():
		state.dumps[dump_id] = {"side": side, "location": "hex", "hex": hex, "tokens": 0}
		if group != "":
			state.dumps[dump_id]["panzerGroup"] = group
	elif str(existing.get("panzerGroup", "")) != "" and group != "" and str(existing.get("panzerGroup", "")) != group:
		return Result.failure("smolensk:panzer-supply-group", "该格补给堆已属另一装甲集群")
	state.dumps[dump_id].tokens = int(state.dumps[dump_id].tokens) + 4
	if group != "":
		state.supplyGroupPending[group] = int(state.supplyGroupPending.get(group, 0)) - 1
	state.replSupplyPending[side] = int(state.replSupplyPending[side]) - 1
	_log("可变增援 SP 落到 %s" % hex)
	return Result.success({"hex": hex, "remaining": int(state.replSupplyPending[side])})


func _deactivate_event_aircraft(side: String, model: String) -> void:
	var target := _model_key(model)
	if target.is_empty():
		return
	for unit: Dictionary in state.units.values():
		if unit.get("side") != side or unit.get("kind") != "aircraft":
			continue
		var key := _model_key(str(unit.get("name", unit.get("definitionId", ""))))
		if key == target or key.ends_with(target):
			unit["active"] = false


func _model_key(text: String) -> String:
	var out := ""
	for ch in text.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out


## ── 专规 1.6c：特殊补员；通规 13.5：重建 ──

func special_replacement_due(side := "") -> bool:
	return SpecialRepl.due(self, side if side != "" else actor())


func special_replacement_status(side := "") -> Dictionary:
	var who := side if side != "" else actor()
	return {"due": SpecialRepl.due(self, who), "stopped": SpecialRepl.stopped(self, who),
		"done": SpecialRepl.done(self, who), "choice": SpecialRepl.pending_choice(self, who),
		"returns": SpecialRepl.pending_returns(self, who),
		"result": state.get("specialReplResult", {}).get(SpecialRepl.key(self, who), {})}


func roll_special_replacement(fixed_die := 0) -> Dictionary:
	return SpecialRepl.roll(self, fixed_die)


func confirm_special_replacement(unit_id: String) -> Dictionary:
	return SpecialRepl.confirm(self, unit_id)


func special_replacement_candidates(kind: String) -> Array:
	if kind == "division":
		return SpecialRepl._candidate_view(self, SpecialRepl.division_candidates(self))
	if kind == "recon":
		return SpecialRepl._candidate_view(self, SpecialRepl.recon_candidates(self))
	if kind == "alarm":
		return SpecialRepl._candidate_view(self, SpecialRepl.alarm_candidates(self))
	return []


func special_return_candidates(side := "") -> Array:
	return SpecialRepl.hand_candidates(self, side if side != "" else actor())


func place_special_return(unit_id: String, hex: String) -> Dictionary:
	return SpecialRepl.place_return(self, actor(), unit_id, hex)


func rebuild_candidates(side := "") -> Array:
	return Rebuild.candidates(self, side if side != "" else actor())


func rebuild_hexes(key: String, side := "") -> Array:
	return Rebuild.hexes(self, side if side != "" else actor(), key)


func rebuild_table_rows(side := "") -> Array:
	return Rebuild.rows(self, side if side != "" else actor())


func rebuild_plan(key: String, hex: String, steps_to_restore := 0, rebuild_type := "", mode := "combat") -> Dictionary:
	return Rebuild.plan(self, actor(), key, hex, steps_to_restore, rebuild_type, mode)


func rebuild_unit(key: String, hex: String, steps_to_restore := 0, rebuild_type := "", mode := "combat") -> Dictionary:
	return Rebuild.commit(self, actor(), key, hex, steps_to_restore, rebuild_type, mode)


## ── 运输点数 / 延补队 / 铁路（通规 12.7、13.2、13.3）──

func _unit_definition(unit: Dictionary) -> Dictionary:
	return catalog.groundUnits.get(unit.get("definitionId", ""), {})


func _action_context(extra: Dictionary = {}) -> Dictionary:
	var ctx := {
		"state": state,
		"actor": actor(),
		"setupOpen": is_setup_open(),
		"date": str(board.date),
		"canAct": Callable(self, "_can_move"),
		"definitions": catalog.groundUnits,
		"board": {
			"area": board.area,
			"cells": board.cells,
			"neighbors": board.neighbors,
			"edgeOf": Callable(board, "edge_of"),
			"distance": Callable(board, "distance"),
		},
		"railGauge": Callable(self, "_action_rail_gauge"),
		"normalizeHex": Callable(self, "_action_normalize_hex"),
		"makeTransportPoint": Callable(self, "_action_make_transport_point"),
		"makeExtender": Callable(self, "_action_make_extender"),
		"resizeTransportPoint": Callable(self, "_action_resize_transport_point"),
		"nextUnitId": Callable(self, "_action_next_id"),
	}
	ctx.merge(extra, true)
	return ctx


func _action_rail_gauge(side: String) -> String:
	return str(MapRules.rail_policy(rule_data().map, side, str(board.date)).usableGauge)


func _action_normalize_hex(raw: String) -> String:
	return MapData.normalize_hex(raw)


func _action_make_transport_point(side: String, kind: String, points: int, hex: String,
		id: String) -> Dictionary:
	var prefix := "ax" if side == "axis" else "su"
	var definition: Dictionary = catalog.groundUnits.get(
		"%s-transport-%s-%d" % [prefix, kind, points], {})
	if definition.is_empty():
		return {}
	var face: Dictionary = definition.get("factors", {}).get("combat", {})
	return {"id": id, "definitionId": str(definition.id), "name": "%d TP" % points,
		"kind": "transport", "side": side, "hex": hex, "transportPoints": points, "cargo": 0,
		"allowance": float(face.get("ma", 45.0 if kind == "truck" else 10.0)),
		"mobility": definition.get("mobilityByFace", {}).get("combat",
			"wheel" if kind == "truck" else "leg"),
		"transportKind": kind, "combat": false, "fueled": true, "mode": "combat"}


func _action_make_extender(side: String, kind: String, hex: String, id: String,
		split_points: Array) -> Dictionary:
	var prefix := "ax" if side == "axis" else "su"
	var definition: Dictionary = catalog.groundUnits.get("%s-extender-%s" % [prefix, kind], {})
	if definition.is_empty():
		return {}
	var face: Dictionary = definition.get("factors", {}).get("combat", {})
	return {"id": id, "definitionId": str(definition.id),
		"name": definition.get("vassalName", "Extender"),
		"side": side, "hex": hex, "kind": "transport", "combat": false, "attackCapable": false,
		"mode": "combat", "moveMode": false, "fueled": true,
		"formation": definition.get("formation", ""),
		"ability": definition.get("specialized", []),
		"abilities": definition.get("specialAbilities", []),
		"printedRe": 0.0, "printedSteps": 1, "steps": 1, "stepsLost": 0,
		"allowance": float(face.get("ma", 20.0 if kind == "truck" else 10.0)),
		"mobility": definition.get("mobilityByFace", {}).get("combat",
			"wheel" if kind == "truck" else "leg"),
		"transportPoints": 0, "cargo": 0, "transportKind": kind,
		"splitPoints": split_points.duplicate()}


func _action_resize_transport_point(unit: Dictionary, points: int) -> Dictionary:
	var updated := unit.duplicate(true)
	updated["transportPoints"] = points
	var side := str(updated.get("side", ""))
	var prefix := "ax" if side == "axis" else "su"
	var kind := ActionSupport.transport_kind_of(updated)
	var definition: Dictionary = catalog.groundUnits.get(
		"%s-transport-%s-%d" % [prefix, kind, points], {})
	if not definition.is_empty():
		updated["definitionId"] = str(definition.id)
		updated["allowance"] = float(definition.factors.combat.ma)
	return updated


func _action_next_id(prefix: String, reserved: Dictionary = {}) -> String:
	var index := _next_land_index()
	var id := "%s-%d" % [prefix, index]
	while reserved.has(id) or state.units.has(id):
		index += 1
		id = "%s-%d" % [prefix, index]
	return id


func _apply_action_patch(patch: Dictionary) -> void:
	var state_sets: Variant = patch.get("stateSets", {})
	if state_sets is Dictionary:
		for key: Variant in state_sets:
			state[str(key)] = (state_sets as Dictionary)[key]
	var upserts: Variant = patch.get("unitUpserts", {})
	if upserts is Dictionary:
		for id: Variant in upserts:
			var row: Dictionary = (upserts as Dictionary)[id]
			if state.units.has(str(id)) and state.units[str(id)] is Dictionary:
				var existing: Dictionary = state.units[str(id)]
				existing.clear()
				existing.merge(row, true)
			else:
				state.units[str(id)] = row
	var removes: Variant = patch.get("unitRemoves", [])
	if removes is Array:
		for id: Variant in removes:
			state.units.erase(str(id))
	var dump_upserts: Variant = patch.get("dumpUpserts", {})
	if dump_upserts is Dictionary:
		for id: Variant in dump_upserts:
			var dump_row: Dictionary = (dump_upserts as Dictionary)[id]
			if state.dumps.has(str(id)) and state.dumps[str(id)] is Dictionary:
				var existing_dump: Dictionary = state.dumps[str(id)]
				existing_dump.clear()
				existing_dump.merge(dump_row, true)
			else:
				state.dumps[str(id)] = dump_row
	var dump_removes: Variant = patch.get("dumpRemoves", [])
	if dump_removes is Array:
		for id: Variant in dump_removes:
			state.dumps.erase(str(id))
	var logs: Variant = patch.get("logs", [])
	if logs is Array:
		for line: Variant in logs:
			_log(str(line))


func _run_action(planned: Dictionary) -> Dictionary:
	if planned.get("ok", false):
		var value: Variant = planned.get("value", {})
		if value is Dictionary:
			var patch: Variant = (value as Dictionary).get("patch", null)
			if patch is Dictionary:
				_apply_action_patch(patch)
	return planned


func _run_action_bool(planned: Dictionary) -> Dictionary:
	if not planned.get("ok", false):
		return planned
	var value: Variant = planned.get("value", {})
	if value is Dictionary:
		var patch: Variant = (value as Dictionary).get("patch", null)
		if patch is Dictionary:
			_apply_action_patch(patch)
	return Result.success(true)


func is_transport_point(unit: Dictionary) -> bool:
	return ActionSupport.is_transport_point(_action_context(), unit)


func is_organic_truck(unit: Dictionary) -> bool:
	return ActionSupport.is_organic_truck(_action_context(), unit)


func is_cargo_carrier(unit: Dictionary) -> bool:
	return ActionSupport.is_cargo_carrier(_action_context(), unit)


func transport_kind_of(unit: Dictionary) -> String:
	return ActionSupport.transport_kind_of(unit)


func is_extender(unit: Dictionary) -> bool:
	return ActionSupport.is_extender(_action_context(), unit)


func _movement_window_for(side: String) -> bool:
	return not is_setup_open() and state.outcome == "" and state.phase == Phase.MOVEMENT \
		and state.phasing == side and state.pending.is_empty()


func _remaining_mp(unit: Dictionary) -> float:
	return ActionSupport.remaining_mp(state, unit)


func _dumps_at(hex: String, side: String) -> Array:
	return ActionSupport.dumps_at(state, hex, side)


func transport_capacity(unit: Dictionary) -> int:
	return ActionSupport.transport_capacity(unit)


## 13.2f：同格补给站装载；印值 MA 的 10% 取整。
func transport_load(unit_id: String) -> Dictionary:
	return _run_action(TransportActions.plan_load(_action_context(), unit_id))


## 13.2f：卸载到含友军战斗单位/空军基地/已有补给站的格。
func transport_unload(unit_id: String) -> Dictionary:
	return _run_action(TransportActions.plan_unload(_action_context(), unit_id))


## 13.2c：同格同型同印值运输点数合并（0 MP）。
func transport_merge(unit_id: String) -> Dictionary:
	return _run_action(TransportActions.plan_merge(_action_context(), unit_id))


## 13.2c：拆出 1 点（0 MP），总点数与货载守恒。
func transport_split(unit_id: String) -> Dictionary:
	return _run_action(TransportActions.plan_split(_action_context(), unit_id))


func _next_land_index() -> int:
	var index: int = int(state.units.size()) + 1
	while state.units.has("land-%d" % index) or state.units.has("transport-%d" % index) \
			or state.units.has("extender-%d" % index):
		index += 1
	return index


## 12.7d：同格同类正好 5 点、空载且各有足够 MP 的运输点数组成 1 枚延补队。
func extender_group(seed_id: String) -> Dictionary:
	return ExtenderActions.plan_group(_action_context(), seed_id)


func convert_extenders(unit_ids: Array) -> Dictionary:
	return _run_action(ExtenderActions.plan_convert(_action_context(), unit_ids))


## 12.7f：延补队翻回 5 点运输点数（本阶段已花半额 MA 的延补队付半额翻面）。
func split_extender(unit_id: String) -> Dictionary:
	return _run_action(ExtenderActions.plan_split(_action_context(), unit_id))


## 13.3e：可用铁路线；边须为本方可用轨距。
func rail_edge_usable(a: String, b: String, side: String) -> bool:
	return RailActions.edge_usable(_action_context(), a, b, side)


func _detrainable(hex: String) -> bool:
	return ActionSupport.detrainable(_action_context(), hex)


func rail_route(unit_id: String, dest: String) -> Dictionary:
	return RailActions.plan_route(_action_context(), unit_id, dest)


func rail_route_cost(unit: Dictionary, path: Array) -> Dictionary:
	return RailActions.route_cost(_action_context(), unit, path)


func rail_targets(unit_id: String) -> Array:
	return RailActions.targets(_action_context(), unit_id)


func rail_transport(unit_id: String, dest: String) -> Dictionary:
	return _run_action(RailActions.plan_transport(_action_context(), unit_id, dest))


func _base_at_state(hex: String) -> Dictionary:
	return AirbaseActions.base_at(state, hex)


## 15.2–15.4：空军基地修建/降低；工兵须在 2 格内且未移动，修建扣 4T（跑道上升级 3T）。
func airbase_options(hex: String, side: String) -> Array:
	return AirbaseActions.options(_action_context(), hex, side)


func airbase_work(hex: String, operation: String) -> Dictionary:
	return _run_action(AirbaseActions.plan_work(_action_context(), hex, operation))


## 13.3g：铁路修理单位移动进入铁路格时自动换轨（每阶段 min(4, MA) 格）。
func rail_repair_auto_convert(unit: Dictionary, hex: String) -> Dictionary:
	return _run_action(RailActions.plan_repair_auto_convert(_action_context(), unit, hex))


func _remove_formation_everywhere(formation: String) -> void:
	if formation.is_empty():
		return
	var needle := _model_key(formation)
	for id: String in state.units.keys().duplicate():
		var unit: Dictionary = state.units[id]
		var text := _model_key(str(unit.get("formation", "")) + " " + str(unit.get("name", "")) + " " + str(unit.get("definitionId", "")))
		if text.find(needle) >= 0:
			state.units.erase(id)
	for i in range(state.deadPile.size() - 1, -1, -1):
		var entry: Variant = state.deadPile[i]
		var dump := JSON.stringify(entry)
		if _model_key(dump).find(needle) >= 0:
			state.deadPile.remove_at(i)
