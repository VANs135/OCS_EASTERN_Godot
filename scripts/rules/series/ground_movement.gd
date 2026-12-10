extends RefCounted

## OCS §4.5、§5.7、§6.1、§6.2、§12.5。一次命令提交一枚算子的完整普通移动。
## 作品提供有效格、格边价格、特殊限制及暂需单独结算的设施格。
const Activity := preload("res://scripts/rules/series/ground_activity.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Turn := preload("res://scripts/rules/series/turn_machine.gd")
const Trace := preload("res://scripts/rules/series/trace_path.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const Result := preload("res://scripts/core/result.gd")
const Stacking := preload("res://scripts/rules/series/stacking.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")


static func available(state: Dictionary, side: String, unit: Dictionary) -> bool:
	return state.get("kind") == "playing" and Turn.actor(state) == side and state.cursor.phase == Phase.MOVEMENT \
		and unit.get("side") == side and unit.get("movementSupported", true) and unit.get("combat", false) \
		and UnitModel.MOBILITIES.has(UnitModel.normalize_mobility(unit.get("mobility", ""))) \
		and Activity.can_move(unit, Phase.MOVEMENT) \
		and (not Modes.has_reserve_marker(unit) or unit.get("released", false)) \
		and Activity.allowance(unit, Phase.MOVEMENT) > 0.0 and not Activity.activity(state).spent.has(unit.id)


static func plan(state: Dictionary, side: String, id: String, board: Dictionary) -> Dictionary:
	var unit: Dictionary = state.units.get(id, {})
	if not available(state, side, unit):
		return Result.failure("move:unit", "该算子当前无法执行普通地面移动")
	if Activity.movement_segment_closed(state):
		return Result.failure("move:closed", "移动环节已经结束")
	if Fuel.needs_fuel(unit, side) and not state.get("movementFreeFuel", false):
		return Result.failure("move:fuel", "该机动单位须先供油")
	var from: String = unit.hex
	if not board.inPlay.call(from):
		return Result.failure("move:outside", "出发格超出剧本的地面行动范围")
	var blocked := {}
	var friends := {}
	for piece: Dictionary in state.units.values():
		if piece.side != side:
			blocked[piece.hex] = true
		elif piece.get("combat", false):
			friends[piece.hex] = true
	for site: Dictionary in state.dumps.values():
		if site.side != side and site.tokens > 0:
			blocked[site.hex] = true
	for hex: String in state.get("openingAirbases", {}):
		if state.openingAirbases[hex].side != side:
			blocked[hex] = true
	var stops := {}
	if UnitModel.normalize_mobility(unit.get("mobility", "")) == "wheel":
		for hex: String in Zoc.unnegated(Zoc.enemy_zoc(state.units, side, board.neighbors), friends):
			stops[hex] = true
	var limit := Activity.allowance(unit, Phase.MOVEMENT)
	var paths := {from: [from]}
	var best := {from: 0.0}
	var allowed := func(hex: String) -> bool:
		return hex == from or (not blocked.has(hex) and board.inPlay.call(hex))
	var neighbors := func(hex: String) -> Array: return board.neighbors.get(hex, [])
	var costs := Trace.bounded_reach([from], limit, allowed, neighbors,
		func(a: String, b: String, spent: float) -> Variant:
			if a != from and stops.has(a):
				return null
			var step: Variant = board.cost.call(state, unit, a, b)
			if step == null or board.cost.call(state, unit, b, a) == null:
				return null
			var consumes_all: bool = step is String
			var total := limit if consumes_all else spent + float(step)
			if consumes_all or total > limit + 0.000001:
				if not Activity.minimum_move_step(paths[a].size() - 1, false):
					return null
				total = limit
			total = minf(total, limit)
			if total < float(best.get(b, INF)):
				best[b] = total
				paths[b] = paths[a] + [b]
			return total)
	paths.erase(from)
	costs.erase(from)
	return Result.success({"from": from, "paths": paths, "costs": costs})


static func move(state: Dictionary, side: String, id: String, to: String, board: Dictionary) -> Dictionary:
	var reach := plan(state, side, id, board)
	if not reach.ok:
		return reach
	if not reach.value.paths.has(to):
		return Result.failure("move:destination", "当前无法移动到该格")
	var path: Array = reach.value.paths[to]
	var cost: float = reach.value.costs[to]
	var unit: Dictionary = state.units[id]
	unit.hex = to
	if unit.get("location") is Dictionary:
		unit.location = {"kind": "hex", "hex": to}
	if unit.get("attackCapable", false):
		var control: Dictionary = state.get("control", {})
		for hex: String in path.slice(1):
			if board.settlement.call(hex):
				control[hex] = side
		state["control"] = control
	var activity := Activity.activity_snapshot(state)
	activity.spent[id] = cost
	state["groundActivity"] = activity
	var history: Array = state.get("groundMoves", [])
	history.append({"unitId": id, "path": path, "cost": cost, "side": side, "turn": state.turn})
	state["groundMoves"] = history
	return Result.success(state)


static func finish(state: Dictionary, side: String) -> Dictionary:
	var stacking := Stacking.assert_phase_stacking(state, side)
	if not stacking.ok:
		return stacking
	var next := Turn.advance(state.cursor, side)
	if not next.ok:
		return next
	state.cursor = next.value.cursor
	state.erase("movementFreeFuel")
	return Result.success(state)
