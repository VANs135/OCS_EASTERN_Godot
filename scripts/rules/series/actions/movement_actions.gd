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
const ExtenderActions := preload("res://scripts/rules/series/actions/extender_actions.gd")
const SpecialCombat := preload("res://scripts/rules/series/special_combat.gd")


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


## 单枚停车/运输点暂停：把该枚记入本阶段 stopped，其它同组单位仍可继续移动或突袭。
## 不消耗 MP、不改位置；已停车再点按幂等成功返回，供界面重复点击不报错。
static func plan_stop(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty():
		return Result.failure(_code(context, "stop-unit"), "请选择要停车的单位")
	var actor := str(context.get("actor", state.get("phasing", "")))
	if str(unit.get("side", "")) != actor:
		return Result.failure(_code(context, "stop-owner"), "只能让本方单位停车")
	if str(state.get("outcome", "")) != "":
		return Result.failure(_code(context, "stop-outcome"), "对局已结束")
	var pending: Variant = state.get("pending", {})
	if pending is Dictionary and not (pending as Dictionary).is_empty():
		return Result.failure(_code(context, "stop-pending"), "先完成当前结算")
	var phase := str(state.get("phase", ""))
	if phase not in [PhaseOrder.MOVEMENT, PhaseOrder.REACTION, PhaseOrder.EXPLOITATION]:
		return Result.failure(_code(context, "stop-phase"), "当前阶段不能停车")
	if str(unit.get("hex", "")) == "":
		return Result.failure(_code(context, "stop-hex"), "不在盘面上的单位不能停车")
	var stopped: Dictionary = _dict(state.get("stopped", {})).duplicate(true)
	if bool(stopped.get(unit_id, false)):
		return Result.success({"patch": Support.base_patch(), "unitId": unit_id, "stopped": true,
			"alreadyStopped": true})
	stopped[unit_id] = true
	var patch := Support.base_patch()
	patch.stateSets = {"stopped": stopped}
	patch.logs = ["%s 停车" % str(unit.get("name", unit_id))]
	return Result.success({"patch": patch, "unitId": unit_id, "stopped": true,
		"alreadyStopped": false})


static func plan_move_unit(context: Dictionary, unit_id: String, target: String) -> Dictionary:
	var plan := plan_move(context, unit_id)
	if not plan.ok:
		return plan
	return apply_move_plan(context, unit_id, target, plan.value)


## 输入来自单枚或整堆寻路器的已验证路径，不从客户端读取路径或耗点。
static func apply_move_plan(context: Dictionary, unit_id: String, target: String, plan: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	var costs: Dictionary = _dict(plan.get("costs", {}))
	if not costs.has(target):
		return Result.failure(_code(context, "move-unreachable"), "目的格当前不可达")
	var path: Array = _array(plan.get("paths", {}).get(target, []))
	var work_unit: Dictionary = unit.duplicate(true)
	var work := _work(state)
	for raw_hex: Variant in path.slice(1):
		_arrive_in_work(context, work, work_unit, str(raw_hex))
	var patch := _arrival_patch(work, work_unit, unit_id)
	var sets: Dictionary = patch.stateSets
	var spent: Dictionary = _dict(state.get("spent", {})).duplicate(true)
	var cost := float(costs[target])
	spent[unit_id] = float(spent.get(unit_id, 0.0)) + cost
	sets["spent"] = spent
	var stops: Array = _array(plan.get("stops", []))
	var stopped: Dictionary = _dict(work.get("stopped", state.get("stopped", {}))).duplicate(true)
	var stopped_changed: bool = bool(work.get("stoppedDirty", false))
	if stops.has(target):
		stopped[unit_id] = true
		stopped_changed = true
	if stopped_changed:
		sets["stopped"] = stopped
	var logs: Array = _array(patch.logs)
	logs.append("%s → %s · %s MP" % [str(work_unit.get("name", unit_id)), target, cost])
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


## arrival_kind：move=普通移动、advance=战后推进、retreat=战斗撤退（§9.12f/§9.14f）。
static func plan_arrive(context: Dictionary, unit_id: String, hex: String, arrival_kind := "move") -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty():
		return Result.failure(_code(context, "move-phase"), "该单位当前不可移动")
	var work_unit: Dictionary = unit.duplicate(true)
	var work := _work(state)
	_arrive_in_work(context, work, work_unit, hex, arrival_kind)
	return Result.success({"patch": _arrival_patch(work, work_unit, unit_id), "hex": hex})


static func _arrival_patch(work: Dictionary, work_unit: Dictionary, unit_id: String) -> Dictionary:
	var patch := Support.base_patch()
	patch.unitUpserts = _dict(work.get("unitUpserts", {})).duplicate(true)
	patch.unitUpserts[unit_id] = work_unit
	var removes: Array = _array(work.get("unitRemoves", [])).duplicate()
	if not removes.is_empty():
		patch.unitRemoves = removes
	var dirty: Dictionary = work.dirty
	var dump_removes: Array = dirty.removed
	if not dump_removes.is_empty():
		patch.dumpRemoves = dump_removes.duplicate()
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
	if dirty.get("hedgehogs", false):
		sets["hedgehogs"] = (work.hedgehogs as Dictionary).duplicate(true)
	if dirty.get("deadPile", false):
		sets["deadPile"] = (work.deadPile as Array).duplicate(true)
	patch.stateSets = sets
	patch.logs = _array(work.get("logs", [])).duplicate()
	return patch


static func _work(state: Dictionary) -> Dictionary:
	return {
		"control": _dict(state.get("control", {})).duplicate(true),
		"dumps": _dict(state.get("dumps", {})).duplicate(true),
		"units": _dict(state.get("units", {})).duplicate(true),
		"stopped": _dict(state.get("stopped", {})).duplicate(true),
		"stoppedDirty": false,
		"unitUpserts": {},
		"unitRemoves": [],
		"reserved": {},
		"logs": [],
		"rng": _dict(state.get("rng", {})).duplicate(true),
		"airBases": _array(state.get("airBases", [])).duplicate(true),
		"hedgehogs": _dict(state.get("hedgehogs", {})).duplicate(true),
		"deadPile": _array(state.get("deadPile", [])).duplicate(true),
		"dirty": {"control": false, "rng": false, "airBases": false, "hedgehogs": false,
			"deadPile": false, "removed": [], "upserts": {}},
	}


static func _arrive_in_work(context: Dictionary, work: Dictionary, unit: Dictionary, hex: String,
		arrival_kind := "move") -> void:
	unit["hex"] = hex
	var side := str(unit.get("side", ""))
	var dirty: Dictionary = work.dirty
	var control: Dictionary = work.control
	## §13.3h：进入可卸车格换手的是地面战斗单位（§3.2，含 HQ 与炮兵），非战斗单位不触发。
	if bool(unit.get("combat", unit.get("attackCapable", false))) and side != "" \
			and str(control.get(hex, "")) != side:
		control[hex] = side
		dirty.control = true
	if not unit.get("attackCapable", false):
		return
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
	## 9.14e/f：敌方环形工事夺降、被夺空军基地内飞机掷表与转移。
	## 必须在基地归属翻面之前执行，才能识别被夺的是敌方基地并枚举格内敌机。
	_resolve_entry_special_in_work(context, work, side, hex, arrival_kind)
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
	## 9.14d：进格遇敌延补队——能位移到有追溯补给的合法格则零代价翻面移走，否则原地翻面按 9.14c 掷夺取表。
	for raw_id: Variant in (work.units as Dictionary).keys():
		var other_id := str(raw_id)
		if _array(work.unitRemoves).has(other_id):
			continue
		var raw_other: Variant = work.units[other_id]
		if not (raw_other is Dictionary):
			continue
		var other: Dictionary = raw_other
		if str(other.get("hex", "")) != hex or str(other.get("side", "")) == side:
			continue
		if not Support.is_extender(context, other):
			continue
		_collapse_extender_in_work(context, work, side, other)


static func _resolve_entry_special_in_work(context: Dictionary, work: Dictionary, entering_side: String,
		hex: String, arrival_kind := "move") -> void:
	var objects: Array = []
	var enemy_base := false
	for raw_base: Variant in work.airBases:
		if not (raw_base is Dictionary):
			continue
		var base: Dictionary = raw_base
		if str(base.get("hex", "")) != hex:
			continue
		var owner := str(base.get("side", ""))
		if owner == entering_side:
			continue
		enemy_base = true
		objects.append({"kind": "airBase", "id": "airbase:%s:%s" % [hex, owner], "hex": hex, "owner": owner})
	var fort: Dictionary = _fort_fact(context, hex)
	var fort_level := int(fort.get("level", 0))
	var original_control := str(_dict(Support.state_of(context).get("control", {})).get(hex, ""))
	var fort_owner := str(fort.get("side", original_control))
	if fort_level > 0 and fort_owner != entering_side:
		objects.append({"kind": "hedgehog", "id": "hedgehog:%s" % hex, "hex": hex, "owner": fort_owner,
			"hedgehogLevel": fort_level, "permanent": bool(fort.get("permanent", false))})
	var aircraft_input: Array = []
	var planes_on_hex: Array = []
	if enemy_base:
		for raw_id: Variant in (work.units as Dictionary).keys():
			var plane: Variant = (work.units as Dictionary).get(raw_id, null)
			if not (plane is Dictionary):
				continue
			var row: Dictionary = plane
			if str(row.get("kind", "")) != "aircraft" or str(row.get("hex", "")) != hex \
					or str(row.get("side", "")) == entering_side:
				continue
			if (work.unitRemoves as Array).has(str(row.get("id", ""))):
				continue
			var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 2)
			if not rolled.ok:
				continue
			var faces: Array = _array(_dict(_dict(rolled.value).get("value", {})).get("faces", []))
			if faces.size() < 2:
				continue
			work["rng"] = rolled.value.get("rng", work.get("rng", {}))
			(work.dirty as Dictionary)["rng"] = true
			planes_on_hex.append(row)
			aircraft_input.append({"id": str(row.get("id", "")), "hex": hex,
				"active": bool(row.get("active", false)), "roll2d6": int(faces[0]) + int(faces[1])})
	if objects.is_empty() and aircraft_input.is_empty():
		return
	var escape := {
		"friendlyBases": func(side: String) -> Array:
			var out: Array = []
			for raw_base: Variant in (work.airBases as Array):
				if raw_base is Dictionary and str((raw_base as Dictionary).get("side", "")) == side \
						and str((raw_base as Dictionary).get("kind", "hex")) == "hex" \
						and str((raw_base as Dictionary).get("hex", "")) != "":
					out.append(str((raw_base as Dictionary).get("hex", "")))
			return out,
		"canTransferTo": func(aircraft_id: String, target_hex: String) -> bool:
			var plane: Dictionary = _dict((work.units as Dictionary).get(aircraft_id, {}))
			var definitions: Dictionary = _dict(context.get("aircraftDefinitions", {}))
			var definition: Dictionary = _dict(definitions.get(str(plane.get("definitionId", "")), {}))
			var distance := 0.0
			var board := Support.board_of(context)
			var distance_cb: Variant = board.get("distance", null)
			if distance_cb is Callable and (distance_cb as Callable).is_valid():
				distance = float((distance_cb as Callable).call(hex, target_hex))
			return SpecialCombat.aircraft_can_displace_to({
				"sameHex": target_hex == hex, "friendlyBase": true,
				"distance": distance, "printedRange": float(definition.get("rangeHexes", 0))}),
		"offMapBox": func(aircraft_id: String) -> Variant:
			var box_cb := _callable(context, "offMapBox")
			if not box_cb.is_valid():
				return null
			return box_cb.call(aircraft_id, hex),
	}
	var resolved := SpecialCombat.resolve_special_combat({
		"hex": hex, "enteringSide": entering_side, "attackCapableUnitEnters": true,
		"objects": objects, "dice": {}, "aircraft": aircraft_input, "aircraftEscape": escape,
		"arrivalKind": arrival_kind,
		"capturedByAdvanceAfterCombat": arrival_kind == "advance",
		"enemySide": SpecialCombat.enemy_of(entering_side, context),
	})
	if not resolved.ok:
		(work.logs as Array).append("9.14 特殊战斗未结算：%s" % str(resolved.errorMessage))
		return
	var outcome: Dictionary = resolved.value
	for raw_row: Variant in outcome.get("objects", []):
		if not (raw_row is Dictionary):
			continue
		var row: Dictionary = raw_row
		if str(row.get("kind", "")) != "hedgehog" or str(row.get("result", "")) != "captured":
			continue
		var after := int(row.get("hedgehogLevelAfter", 0))
		if after <= 0:
			(work.hedgehogs as Dictionary).erase(hex)
		else:
			(work.hedgehogs as Dictionary)[hex] = {"level": after, "side": entering_side}
		(work.dirty as Dictionary)["hedgehogs"] = true
		(work.logs as Array).append("9.14e 环形工事被夺取：%s 等级 → %d" % [hex, after])
	for raw_row: Variant in outcome.get("aircraft", []):
		if not (raw_row is Dictionary):
			continue
		var row: Dictionary = raw_row
		var plane_id := str(row.get("id", ""))
		var plane: Dictionary = _dict((work.units as Dictionary).get(plane_id, {}))
		if plane.is_empty():
			continue
		if bool(row.get("stepLoss", false)):
			plane["steps"] = maxi(0, int(plane.get("steps", 1)) - 1)
			plane["stepsLost"] = int(plane.get("stepsLost", 0)) + 1
			if int(plane.get("steps", 0)) > 0:
				plane["reduced"] = true
		if str(row.get("fate", "")) == "destroyed" or int(plane.get("steps", 0)) <= 0:
			_remove_unit_from_work(work, plane_id, work.units)
			var def_id := str(plane.get("definitionId", ""))
			var dead: bool = false
			for entry: Variant in (work.deadPile as Array):
				if not (entry is Dictionary):
					continue
				var pile_row: Dictionary = entry
				if str(pile_row.get("unitId", "")) == def_id or str(pile_row.get("definitionId", "")) == def_id:
					dead = true
					break
			if not dead:
				(work.deadPile as Array).append({"side": str(plane.get("side", "")),
					"unitId": def_id, "definitionId": def_id, "name": str(plane.get("name", ""))})
			(work.dirty as Dictionary)["deadPile"] = true
			(work.logs as Array).append("9.14f 基地被夺：%s 被摧毁" % str(plane.get("name", plane_id)))
			continue
		plane["active"] = false
		if bool(row.get("toOffMapBox", false)):
			plane["hex"] = ""
			plane["box"] = str(row.get("hex", ""))
		else:
			plane["hex"] = str(row.get("hex", ""))
			plane["box"] = ""
		(work.units as Dictionary)[plane_id] = plane
		(work.unitUpserts as Dictionary)[plane_id] = plane
		(work.logs as Array).append("9.14f 基地被夺：%s 转移到 %s 并转为非激活" % [
			str(plane.get("name", plane_id)), str(row.get("hex", ""))])


static func _fort_fact(context: Dictionary, hex: String) -> Dictionary:
	var cb := _callable(context, "fortAt")
	if cb.is_valid():
		var value: Variant = cb.call(hex)
		if value is Dictionary:
			return value
	var forts: Variant = context.get("forts", {})
	if forts is Dictionary:
		var row: Variant = (forts as Dictionary).get(hex, {})
		if row is Dictionary:
			return row
	return {}


static func _collapse_extender_in_work(context: Dictionary, work: Dictionary, mover_side: String,
		extender: Dictionary) -> void:
	var ext_id := str(extender.get("id", ""))
	var from_hex := str(extender.get("hex", ""))
	var ext_side := str(extender.get("side", ""))
	var kind := _extender_kind(extender)
	var allowance := float(extender.get("allowance", 0.0))
	var units: Dictionary = work.units
	var outcome := ExtenderActions.collapse_outcome(context, extender)
	var dest: Variant = null
	if not bool(outcome.get("captureCheckRequired", false)) \
			and str(outcome.get("target", "")) != "":
		dest = str(outcome.get("target", ""))
	var dirty: Dictionary = work.dirty
	_remove_unit_from_work(work, ext_id, units)
	if dest != null:
		var target := str(dest)
		for size: Variant in _extender_split_sizes(context, ext_side, kind, from_hex, extender):
			var id := _new_transport(work, context, ext_side, kind, int(size), target)
			if id != "":
				work.logs.append("%s 延补队崩溃 → %s 翻回运输点数" % [from_hex, target])
		return
	var rolled := Rng.roll_die(work.rng)
	if not rolled.ok:
		return
	work.rng = rolled.value.rng
	dirty.rng = true
	var die := int(rolled.value.value)
	var captured := Capture.transport_taken(5, Capture.transport_class(allowance), die)
	var remain := 5 - captured
	if remain > 0:
		_new_transport(work, context, ext_side, kind, remain, from_hex)
	if captured > 0:
		var taken_id := _new_transport(work, context, mover_side, kind, captured, from_hex)
		if taken_id != "":
			(work.stopped as Dictionary)[taken_id] = true
			work.stoppedDirty = true
	work.logs.append("%s 延补队崩溃 · 原地翻面 · 9.14c 骰 %d → 夺取 %d 点" % [from_hex, die, captured])


static func _remove_unit_from_work(work: Dictionary, unit_id: String, units: Dictionary) -> void:
	units.erase(unit_id)
	(work.unitUpserts as Dictionary).erase(unit_id)
	if not (work.unitRemoves as Array).has(unit_id):
		(work.unitRemoves as Array).append(unit_id)


static func _new_transport(work: Dictionary, context: Dictionary, side: String, kind: String,
		points: int, hex: String) -> String:
	if points <= 0:
		return ""
	var reserved: Dictionary = work.reserved
	var id := Support.next_id(context, "transport", reserved)
	reserved[id] = true
	var made := Support.make_transport_point(context, side, kind, points, hex, id)
	if made.is_empty():
		return ""
	made["cargo"] = 0
	if str(made.get("hex", "")) == "":
		made["hex"] = hex
	(work.units as Dictionary)[id] = made
	(work.unitUpserts as Dictionary)[id] = made
	return id


static func _extender_kind(unit: Dictionary) -> String:
	var kind := str(unit.get("transportKind", "truck"))
	if kind != "wagon" and kind != "truck":
		kind = "truck" if str(unit.get("mobility", "wheel")) == "wheel" else "wagon"
	return kind


static func _extender_split_sizes(context: Dictionary, side: String, kind: String, hex: String,
		extender: Dictionary) -> Array:
	var raw_sizes: Variant = extender.get("splitPoints", [5])
	var sizes: Array = raw_sizes if raw_sizes is Array else [5]
	var total := 0
	for raw_size: Variant in sizes:
		var size := maxi(1, int(raw_size))
		if not Support.make_transport_point(context, side, kind, size, hex, "probe").is_empty():
			total += size
	if total != 5:
		return [5]
	return sizes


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
