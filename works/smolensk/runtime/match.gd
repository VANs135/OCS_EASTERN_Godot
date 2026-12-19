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
	game.state["specialReplDone"] = {}
	game.state["specialReplResult"] = {}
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


func setup_move_unit(id: String, hex: String) -> Dictionary:
	if not is_setup_open() or actor() != "soviet" and actor() != "axis":
		return Result.failure("setup:closed", "初设已完成")
	var unit: Dictionary = state.units.get(id, {})
	if unit.is_empty() or unit.side != actor() or unit.hex == "":
		return Result.failure("setup:unit", "只能移动本方盘上单位")
	if not board.area.has(hex):
		return Result.failure("setup:area", "目的格不在初设范围内")
	var before: String = str(unit.get("hex", ""))
	unit.hex = hex
	_log("%s 初设移动 %s → %s" % [unit.get("name", id), before, hex])
	return Result.success(true)


func setup_flip_unit(id: String) -> Dictionary:
	if not is_setup_open():
		return Result.failure("setup:closed", "初设已完成")
	var unit: Dictionary = state.units.get(id, {})
	if unit.is_empty() or unit.side != actor() or unit.hex == "":
		return Result.failure("setup:unit", "只能翻动本方盘上单位")
	var def: Dictionary = catalog.groundUnits.get(unit.definitionId, {})
	var face := "combat" if unit.moveMode else "move"
	if not def.get("factors", {}).has(face):
		return Result.failure("smolensk:mode-face", "该算子没有此印刷面")
	unit.mode = face
	unit.moveMode = face == "move"
	unit.allowance = def.factors[face].get("ma", 0)
	unit.mobility = def.mobilityByFace.get(face, "leg")
	_log("%s 初设翻面为%s" % [unit.get("name", id), face])
	return Result.success(true)


func setup_toggle_reserve(id: String) -> Dictionary:
	if not is_setup_open():
		return Result.failure("setup:closed", "初设已完成")
	var unit: Dictionary = state.units.get(id, {})
	if unit.is_empty() or unit.side != actor() or unit.hex == "":
		return Result.failure("setup:unit", "只能调整本方盘上单位")
	unit["reserve"] = not bool(unit.get("reserve", false))
	_log("%s 初设%s预备" % [unit.get("name", id), "改为" if unit["reserve"] else "取消"])
	return Result.success(true)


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
	var dead_index := -1
	var dead_definition: Dictionary = {}
	for index in state.deadPile.size():
		var entry: Dictionary = state.deadPile[index]
		if not str(entry.get("name", "")).to_lower().contains("aufk"):
			continue
		var candidate: Dictionary = catalog.groundUnits.get(str(entry.get("unitId", "")), {})
		if candidate.is_empty():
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
		if not single_turn and not state.get("variableRepl", {}).has("%d|%s" % [int(state.turn), b_side]):
			return Result.failure("smolensk:variable-repl", "先掷可变增援表（1.6b）")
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
			_log("第 %d 回合开始（%s）" % [state.turn, board.date])
	else:
		state.phase = transition.value.cursor.phase
		state.phasing = transition.value.cursor.phasing
		state.spent = {}
		state["stopped"] = {}
	if state.phase == Phase.AIRCRAFT_REFIT:
		state["refittedBases"] = {}
		state["airMissions"] = {}
	if leaving_phase == Phase.REINFORCEMENT:
		var holdings: Dictionary = state.get("replHoldings", {}).get(leaving_actor, {})
		if not holdings.is_empty():
			holdings["ftr"] = 0
			holdings["tac"] = 0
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


func _pay_barrage(cost: int, target_hex: String) -> Dictionary:
	if cost <= 0:
		return Result.success(true)
	var actor_side: String = actor()
	var payer := {"id": "", "hex": target_hex, "side": actor_side, "formation": ""}
	var sources: Array = payment_sources(payer, cost).filter(func(entry: Dictionary): return entry.get("side", actor_side) == actor_side)
	if sources.is_empty():
		return Result.failure("smolensk:barrage-supply", "没有可支付轰炸费用的补给来源")
	spend(str(sources[0].id), cost)
	return Result.success(true)


func _apply_barrage_code(code: String, target: String, enemy: String) -> Dictionary:
	var report := {"code": code, "stepLosses": 0, "dg": false, "destroyed": []}
	if code == "" or code == "-":
		return report
	var half := code.contains("1/2")
	var dg := code.contains("DG")
	var fixed := 0
	if not half and not dg and code.is_valid_int():
		fixed = int(code)
	if dg:
		if not state.has("dg"):
			state["dg"] = {}
		state.dg[target] = enemy
		report.dg = true
	var steps := fixed
	if half:
		var die := _roll_dice(1)
		if not die.is_empty() and int(die[0]) % 2 == 1:
			steps = 1
	if steps > 0:
		var victims: Array = units_at(target).filter(func(unit: Dictionary): return unit.side == enemy and unit.get("combat", false))
		for victim: Dictionary in victims:
			if steps <= 0:
				break
			var current := int(victim.get("steps", 1))
			current -= 1
			steps -= 1
			report.stepLosses += 1
			if current <= 0:
				state.units.erase(victim.id)
				state.deadPile.append(victim.duplicate(true))
				report.destroyed.append(victim.id)
			else:
				victim["steps"] = current
				victim["reduced"] = true
	return report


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
		var report := _apply_barrage_code(outcome, target, Phase.other_side(side))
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
	state.airMissions[side] = {"kind": kind, "planes": plane_ids.duplicate(), "target": target}
	for id: String in plane_ids:
		if state.units.has(id):
			state.units[id]["active"] = false
	_log("空军任务 %s → %s" % [kind, target])
	return Result.success({"kind": kind, "target": target, "planes": plane_ids.duplicate()})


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


func artillery_barrage(unit_ids: Array, target: String) -> Dictionary:
	if not state.pending.is_empty() or state.outcome != "":
		return Result.failure("smolensk:barrage-window", "先完成当前结算")
	if not (state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.COMBAT, Phase.EXPLOITATION]):
		return Result.failure("smolensk:barrage-window", "当前阶段不可炮击")
	if unit_ids.is_empty() or not board.area.has(target):
		return Result.failure("smolensk:barrage-target", "请选择本方炮兵与目标格")
	var side: String = actor()
	var strength := 0.0
	for id: String in unit_ids:
		var unit: Dictionary = state.units.get(id, {})
		if unit.is_empty() or unit.get("side") != side or unit.get("combat", false) != true or unit.get("hex", "") == "":
			return Result.failure("smolensk:barrage-battery", "只能选择本方战斗单位炮兵")
		if state.spent.has(id):
			return Result.failure("smolensk:barrage-spent", "该炮兵本阶段已行动")
		var stats := unit_stats(unit)
		var distance: int = board.distance(unit.hex, target)
		if distance < 0 or distance > int(stats.get("range", 0)):
			return Result.failure("smolensk:barrage-range", "%s 超出射程" % unit.name)
		if not units_at(target).any(func(other: Dictionary): return other.side != side and other.get("combat", false)):
			return Result.failure("smolensk:barrage-target", "目标格没有敌方战斗单位")
		strength += float(stats.get("barrage", 0))
	if strength < 1.0:
		return Result.failure("smolensk:barrage-strength", "轰炸值不足 1")
	var table := barrage_table("barrage")
	var column := _barrage_column(table, strength)
	if table.is_empty() or column < 0:
		return Result.failure("smolensk:barrage-table", "轰炸表缺少对应列")
	var cell: Dictionary = board.cells.get(target, {})
	var density := BarrageResolution.density(units_at(target).filter(func(unit: Dictionary): return unit.side != side and unit.get("combat", false)).map(func(unit: Dictionary): return {"re": float(unit.get("re", 0.5)), "formation": str(unit.get("formation", ""))}))
	var shifts := BarrageResolution.shifts({"density": density, "terrain": str(cell.get("terrain", "Open")), "hedgehog": int(board.forts.get(target, {}).get("level", 0)), "spotter": true})
	column = clampi(column + BarrageResolution.shift_sum(shifts), 0, table.columns.size() - 1)
	var cost := int(table.get("cost", [])[_barrage_column(table, strength)])
	var payer_hex := str(state.units.get(unit_ids[0], {}).get("hex", target))
	var paid := _pay_barrage(cost, payer_hex)
	if not paid.ok:
		return paid
	var dice := _roll_dice(2)
	var outcome: String = str(table.grid[int(dice[0]) + int(dice[1]) - 2][column])
	var report := _apply_barrage_code(outcome, target, Phase.other_side(side))
	report["strength"] = strength
	report["column"] = column
	report["dice"] = dice
	report["cost"] = cost
	for id: String in unit_ids:
		state.spent[id] = true
	_log("炮击 %s：%s（%s）" % [target, outcome, str(dice)])
	return Result.success(report)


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
	state.replSupplyPending[side] = int(state.replSupplyPending.get(side, 0)) + int(value.get("sp", 0))
	var event: Variant = value.get("randomEvent")
	if event is Dictionary and not event.is_empty():
		if str(event.get("kind", "")) == "supply_train":
			state.replSupplyPending[side] = int(state.replSupplyPending.get(side, 0)) + int(event.get("sp", 2))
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
	if not state.dumps.has(dump_id):
		state.dumps[dump_id] = {"side": side, "location": "hex", "hex": hex, "tokens": 0}
	state.dumps[dump_id].tokens = int(state.dumps[dump_id].tokens) + 4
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
