extends RefCounted

## L1 通规动作：地面移动规划与进格结算（OCS v4.3 §6、§9.14b–§9.14c）。
## 只读 context.state；盘面取价、敌情设施、运输破坏、动员锁与燃油门禁由 context 回调提供。

const Result := preload("res://scripts/core/result.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const Activity := preload("res://scripts/rules/series/ground_activity.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const TracePath := preload("res://scripts/rules/series/trace_path.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Capture := preload("res://scripts/rules/series/capture.gd")
const BoardContract := preload("res://scripts/rules/series/contracts/board.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")
const RailActions := preload("res://scripts/rules/series/actions/rail_actions.gd")


static func plan_move(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty():
		return Result.failure(_code(context, "move-phase"), "该单位当前不可移动")
	if unit.get("locked", false):
		return Result.failure(_code(context, "mobilization-locked"), "尚未动员的师不能移动或拆分")
	if not _can_act(context, unit):
		return Result.failure(_code(context, "move-phase"), "该单位当前不可移动")
	if _needs_fuel(context, unit, str(unit.get("side", ""))):
		return Result.failure(_code(context, "fuel"), "该机动战斗单位须先付燃料")
	var spent_map: Dictionary = _dict(state.get("spent", {}))
	var limit: float = maxf(0.0, _move_budget(context, unit) - float(spent_map.get(unit_id, 0.0)))
	if limit <= 0.0:
		return Result.failure(_code(context, "no-mp"), "单位已用尽移动力")
	var from := str(unit.get("hex", ""))
	var side := str(unit.get("side", ""))
	var enemy := PhaseOrder.other_side(side)
	var foes := Support.combat_hexes(state, enemy)
	var raw_neighbors: Variant = Support.board_of(context).get("neighbors", {})
	var neighbors: Dictionary = raw_neighbors if raw_neighbors is Dictionary else {}
	var mobility := str(unit.get("mobility", ""))
	var stops: Array = []
	if mobility == "wheel":
		stops = Zoc.unnegated(Zoc.enemy_zoc(state.get("units", {}), side, neighbors),
			Support.combat_hexes(state, side))
	var paths := {from: [from]}
	var best := {from: 0.0}
	var attack_capable: bool = bool(unit.get("attackCapable", false))
	var has_spent: bool = spent_map.has(unit_id)
	var allowed := func(hex: String) -> bool:
		if hex == from:
			return true
		if not Support.area_has(context, hex) or foes.has(hex) \
				or (not attack_capable and Support.enemy_facility_at(state, hex, enemy)):
			return false
		var verdict := _veto(context, {"side": side, "sourceSide": enemy,
			"operation": "ground-entry", "openEdgeSource": _is_source(context, hex, enemy)})
		return verdict.ok and verdict.value == null
	var neighbors_fn := func(hex: String) -> Array: return Support.neighbors_of(context, hex)
	var step_fn := func(a: String, b: String, spent: float) -> Variant:
		if a != from and stops.has(a):
			return null
		var raw: Variant = _move_cost(context, a, b, mobility)
		if raw == null:
			return null
		var full_move: bool = raw is String
		var cost: float = spent if full_move else spent + float(raw) + _surcharge(context, side, mobility, b)
		if cost > limit:
			if Activity.minimum_move_step(paths[a].size() - 1, has_spent):
				cost = limit
			else:
				return null
		cost = limit if full_move else cost
		if cost < float(best.get(b, INF)):
			best[b] = cost
			paths[b] = paths[a] + [b]
		return cost
	var costs: Dictionary = TracePath.bounded_reach([from], limit, allowed, neighbors_fn, step_fn)
	costs.erase(from)
	paths.erase(from)
	return Result.success({"costs": costs, "paths": paths, "stops": stops})


static func plan_move_unit(context: Dictionary, unit_id: String, target: String) -> Dictionary:
	var plan := plan_move(context, unit_id)
	if not plan.ok:
		return plan
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	var costs: Dictionary = _dict(plan.value.get("costs", {}))
	if not costs.has(target):
		return Result.failure(_code(context, "move-unreachable"), "目的格当前不可达")
	var path: Array = _array(plan.value.get("paths", {}).get(target, []))
	var work_unit: Dictionary = unit.duplicate(true)
	var work := _work(state)
	for raw_hex: Variant in path.slice(1):
		_arrive_in_work(work, work_unit, str(raw_hex))
	var patch := _arrival_patch(work, work_unit, unit_id)
	var sets: Dictionary = patch.stateSets
	var spent: Dictionary = _dict(state.get("spent", {})).duplicate(true)
	var cost := float(costs[target])
	spent[unit_id] = float(spent.get(unit_id, 0.0)) + cost
	sets["spent"] = spent
	var stops: Array = _array(plan.value.get("stops", []))
	if stops.has(target):
		var stopped: Dictionary = _dict(state.get("stopped", {})).duplicate(true)
		stopped[unit_id] = true
		sets["stopped"] = stopped
	var logs: Array = ["%s → %s · %s MP" % [str(work_unit.get("name", unit_id)), target, cost]]
	## 13.3f-B / 13.3g：铁路修理单位普通移动“走过即换轨”，每进入一个铁路格免费转换该格轨距。
	if RailActions.is_repair_unit(unit) and path.size() > 1:
		var converted := RailActions.plan_entered_conversions(context, unit, path.slice(1))
		if converted.ok:
			var conv_sets: Dictionary = converted.value.get("sets", {})
			for key: Variant in conv_sets:
				sets[str(key)] = conv_sets[key]
			for entry: Variant in _array(converted.value.get("logs", [])):
				logs.append(str(entry))
	patch.stateSets = sets
	patch.logs = logs
	return Result.success({"patch": patch, "target": target, "cost": cost, "path": path})


static func plan_arrive(context: Dictionary, unit_id: String, hex: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty():
		return Result.failure(_code(context, "move-phase"), "该单位当前不可移动")
	var work_unit: Dictionary = unit.duplicate(true)
	var work := _work(state)
	_arrive_in_work(work, work_unit, hex)
	return Result.success({"patch": _arrival_patch(work, work_unit, unit_id), "hex": hex})


static func _arrival_patch(work: Dictionary, work_unit: Dictionary, unit_id: String) -> Dictionary:
	var patch := Support.base_patch()
	patch.unitUpserts = {unit_id: work_unit}
	var dirty: Dictionary = work.dirty
	var removes: Array = dirty.removed
	if not removes.is_empty():
		patch.dumpRemoves = removes.duplicate()
	var upserts: Dictionary = dirty.upserts
	if not upserts.is_empty():
		patch.dumpUpserts = upserts.duplicate(true)
	var sets := {}
	if dirty.control:
		sets["control"] = (work.control as Dictionary).duplicate(true)
	if dirty.rng:
		sets["rng"] = (work.rng as Dictionary).duplicate(true)
	if dirty.airBases:
		sets["airBases"] = (work.airBases as Array).duplicate(true)
	patch.stateSets = sets
	return patch


static func _work(state: Dictionary) -> Dictionary:
	return {
		"control": _dict(state.get("control", {})).duplicate(true),
		"dumps": _dict(state.get("dumps", {})).duplicate(true),
		"rng": _dict(state.get("rng", {})).duplicate(true),
		"airBases": _array(state.get("airBases", [])).duplicate(true),
		"dirty": {"control": false, "rng": false, "airBases": false,
			"removed": [], "upserts": {}},
	}


static func _arrive_in_work(work: Dictionary, unit: Dictionary, hex: String) -> void:
	unit["hex"] = hex
	if not unit.get("attackCapable", false):
		return
	var side := str(unit.get("side", ""))
	var dirty: Dictionary = work.dirty
	var control: Dictionary = work.control
	if side != "" and str(control.get(hex, "")) != side:
		control[hex] = side
		dirty.control = true
	var dumps: Dictionary = work.dumps
	var keys: Array = dumps.keys()
	for raw_id: Variant in keys:
		var id := str(raw_id)
		var raw_dump: Variant = dumps.get(id, null)
		if not (raw_dump is Dictionary):
			continue
		var dump: Dictionary = raw_dump
		if str(dump.get("hex", "")) != hex or str(dump.get("side", "")) == side:
			continue
		var rolled := Rng.roll_die(work.rng)
		if not rolled.ok:
			continue
		work.rng = rolled.value.rng
		dirty.rng = true
		var captured := Capture.dump_taken(int(dump.get("tokens", 0)), int(rolled.value.value))
		dumps.erase(id)
		if not (dirty.removed as Array).has(id):
			(dirty.removed as Array).append(id)
		if captured > 0:
			var owned: String = BoardContract.dump_id(side, hex)
			if not dumps.has(owned):
				dumps[owned] = {"side": side, "location": "hex", "hex": hex, "tokens": 0}
			dumps[owned]["tokens"] = int(dumps[owned].get("tokens", 0)) + captured
			dirty.upserts[owned] = dumps[owned]
	var air_bases: Array = work.airBases
	var base_changed := false
	for raw_base: Variant in air_bases:
		if not (raw_base is Dictionary):
			continue
		var base: Dictionary = raw_base
		if str(base.get("hex", "")) == hex and str(base.get("side", "")) != side:
			base["side"] = side
			base_changed = true
	if base_changed:
		dirty.airBases = true


static func _code(context: Dictionary, key: String) -> String:
	return "%s:%s" % [str(context.get("errorNamespace", "series")), key]


static func _callable(context: Dictionary, key: String) -> Callable:
	var value: Variant = context.get(key, null)
	if value is Callable and (value as Callable).is_valid():
		return value
	return Callable()


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []


static func _can_act(context: Dictionary, unit: Dictionary) -> bool:
	var cb := _callable(context, "canAct")
	if cb.is_valid():
		return bool(cb.call(unit))
	var state := Support.state_of(context)
	if str(state.get("outcome", "")) != "":
		return false
	var pending: Variant = state.get("pending", {})
	if not (pending is Dictionary and (pending as Dictionary).is_empty()):
		return false
	var side := str(unit.get("side", ""))
	var actor := str(context.get("actor", state.get("phasing", "")))
	if side != "" and actor != "" and side != actor:
		return false
	if str(unit.get("hex", "")) == "" or str(unit.get("kind", "")) == "aircraft":
		return false
	if not Activity.can_move(unit, str(state.get("phase", ""))):
		return false
	var stopped: Variant = state.get("stopped", {})
	return not (stopped is Dictionary and (stopped as Dictionary).has(str(unit.get("id", ""))))


static func _needs_fuel(context: Dictionary, unit: Dictionary, side: String) -> bool:
	var cb := _callable(context, "needsFuel")
	return bool(cb.call(unit, side)) if cb.is_valid() else false


static func _move_budget(context: Dictionary, unit: Dictionary) -> float:
	var cb := _callable(context, "moveBudget")
	if cb.is_valid():
		return float(cb.call(unit))
	return float(Activity.allowance(unit, str(Support.state_of(context).get("phase", ""))))


static func _move_cost(context: Dictionary, a: String, b: String, mobility: String) -> Variant:
	var board := Support.board_of(context)
	var cb: Variant = board.get("cost", null)
	if not (cb is Callable and (cb as Callable).is_valid()):
		cb = context.get("moveCost", null)
	if cb is Callable and (cb as Callable).is_valid():
		return (cb as Callable).call(a, b, mobility)
	return null


static func _is_source(context: Dictionary, hex: String, side: String) -> bool:
	var board := Support.board_of(context)
	var cb: Variant = board.get("isSource", null)
	if cb is Callable and (cb as Callable).is_valid():
		return bool((cb as Callable).call(hex, side))
	return false


static func _surcharge(context: Dictionary, side: String, mobility: String, to_hex: String) -> float:
	var cb := _callable(context, "movementSurcharge")
	return float(cb.call(side, mobility, to_hex)) if cb.is_valid() else 0.0


static func _veto(context: Dictionary, params: Dictionary) -> Dictionary:
	var compiled: Variant = context.get("compiled", {})
	if compiled is Dictionary and not (compiled as Dictionary).is_empty():
		return Compiled.veto(compiled, "supplySourceEntry", params)
	return Result.success(null)