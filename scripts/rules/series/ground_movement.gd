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


static func available(state: Dictionary, side: String, unit: Dictionary,
		phase: String = Phase.MOVEMENT) -> bool:
	return state.get("kind") == "playing" and Turn.actor(state) == side and state.cursor.phase == phase \
		and unit.get("side") == side and unit.get("movementSupported", true) and unit.get("combat", false) \
		and UnitModel.MOBILITIES.has(UnitModel.normalize_mobility(unit.get("mobility", ""))) \
		and Activity.can_move(unit, phase) \
		and (not Modes.has_reserve_marker(unit) or unit.get("released", false)) \
		and Activity.allowance(unit, phase) > 0.0 and not Activity.activity(state).spent.has(unit.id)


## 4.5b：账内格仍在敌方 ZOC 内时，最后一名友方战斗单位不能再消耗 MP（抵消要靠它顶着，
## 有别的友军接手就轮不到它）。中途调进并停下的友军同样算顶格的人。
static func negation_error(state: Dictionary, side: String, id: String, board: Dictionary) -> String:
	var raw := Zoc.enemy_zoc(state.units, side, board.get("neighbors", {}))
	if Zoc.negation_locked(Activity.zoc_negations(state), raw, state.units, side, id):
		return "该格仍在敌方控制区内，本阶段不能移走最后一个战斗单位"
	return ""


static func plan(state: Dictionary, side: String, id: String, board: Dictionary,
		phase: String = Phase.MOVEMENT) -> Dictionary:
	var unit: Dictionary = state.units.get(id, {})
	if not available(state, side, unit, phase):
		return Result.failure("move:unit", "该算子当前无法执行普通地面移动")
	var negation := negation_error(state, side, id, board)
	if negation != "":
		return Result.failure("move:zocNegation", negation)
	if Activity.movement_segment_closed(state):
		return Result.failure("move:closed", "移动环节已经结束")
	if Fuel.needs_fuel(unit, side, state) and not state.get("movementFreeFuel", false):
		return Result.failure("move:fuel", "该机动单位须先供油")
	var from: String = unit.hex
	if not board.inPlay.call(from):
		return Result.failure("move:outside", "出发格超出剧本的地面行动范围")
	var blocked := {}
	var friends := {}
	# §4.8c-A：只有可攻击单位能进入敌方非战斗单位/设施格并按 9.14 结算；
	# 敌方战斗单位始终阻挡普通移动。
	var can_enter_enemy_noncombat: bool = unit.get("attackCapable", false)
	for piece: Dictionary in state.units.values():
		if piece.side != side:
			if piece.get("combat", false) or not can_enter_enemy_noncombat:
				blocked[piece.hex] = true
		elif piece.get("combat", false):
			friends[piece.hex] = true
	for site: Dictionary in state.dumps.values():
		var site_hex := str(site.get("hex", ""))
		if site_hex == "" or str(site.get("location", "hex")) != "hex":
			continue
		if site.side != side and site.tokens > 0 and not can_enter_enemy_noncombat:
			blocked[site_hex] = true
	var airbase_sides := {}
	var opening_bases: Variant = state.get("openingAirbases", {})
	if opening_bases is Dictionary:
		for hex: Variant in (opening_bases as Dictionary):
			var raw_base: Variant = (opening_bases as Dictionary)[hex]
			if raw_base is Dictionary:
				airbase_sides[str(hex)] = str((raw_base as Dictionary).get("side", ""))
	var current_bases: Variant = state.get("airBases", [])
	if current_bases is Array:
		for raw_base: Variant in (current_bases as Array):
			if raw_base is Dictionary and airbase_sides.has(str((raw_base as Dictionary).get("hex", ""))):
				var base_hex := str((raw_base as Dictionary).get("hex", ""))
				airbase_sides[base_hex] = str((raw_base as Dictionary).get("side", airbase_sides[base_hex]))
	for hex: String in airbase_sides:
		if airbase_sides[hex] != side and not can_enter_enemy_noncombat:
			blocked[hex] = true
	var stops := {}
	if UnitModel.normalize_mobility(unit.get("mobility", "")) == "wheel":
		for hex: String in Zoc.unnegated(Zoc.enemy_zoc(state.units, side, board.neighbors), friends):
			stops[hex] = true
	# OCS 5.8a：战略模式不得进入敌方 ZOC，友方抵消不解除这条限制（4.5a 把战略移动列为
	# 不可抵消的动作）。入口按**原始** ZOC 判，而不是抵消后的集合。
	var strategic: bool = Modes.is_strategic(unit)
	var raw_zoc := {}
	if strategic:
		for hex: String in Zoc.enemy_zoc(state.units, side, board.neighbors):
			raw_zoc[str(hex)] = true
	var trace_supply: Variant = board.get("traceSupply")
	var limit := Activity.allowance(unit, phase)
	var paths := {from: [from]}
	var best := {from: 0.0}
	var entry_refusal: Variant = board.get("entryRefusal")
	var allowed := func(hex: String) -> bool:
		if hex == from:
			return true
		if not blocked.has(hex) and board.inPlay.call(hex):
			if entry_refusal is Callable and (entry_refusal as Callable).is_valid() \
					and bool((entry_refusal as Callable).call(state, unit, hex)):
				return false
			return true
		return false
	var neighbors := func(hex: String) -> Array: return board.neighbors.get(hex, [])
	var costs := Trace.bounded_reach([from], limit, allowed, neighbors,
		func(a: String, b: String, spent: float) -> Variant:
			if a != from and stops.has(a):
				return null
			# 5.8a：战略模式连进入敌方 ZOC 都不许，友军抵消不能解除。
			if strategic and raw_zoc.has(b):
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
	# 12.6e：战略模式的单位必须在有追溯补给的格内结束移动。没有补给网的作品不提供
	# `traceSupply`，这时只能判 5.8a 的 ZOC 部分。
	var blocked_reason := {}
	if strategic and trace_supply is Callable:
		for hex: String in paths.keys():
			if (trace_supply as Callable).call(hex, unit):
				continue
			blocked_reason[hex] = "move:stratTrace"
			paths.erase(hex)
			costs.erase(hex)
	return Result.success({"from": from, "paths": paths, "costs": costs,
		"blockedReason": blocked_reason, "strategic": strategic})


static func finish(state: Dictionary, side: String) -> Dictionary:
	var stacking := Stacking.assert_phase_stacking(state, side)
	if not stacking.ok:
		return stacking
	var next := Turn.advance(state.cursor, side)
	if not next.ok:
		return next
	state.cursor = next.value.cursor
	state.cursor["turn"] = int(state.get("turn", 1))
	state.erase("movementFreeFuel")
	Fuel.clear_expired_phase_fuel(state)
	return Result.success(state)
