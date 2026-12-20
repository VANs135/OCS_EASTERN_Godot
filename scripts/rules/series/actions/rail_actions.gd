extends RefCounted

## 13.3e / 13.3g 通规动作规划器：铁路线路、运输与工兵换轨。
## 只读 context.state，不改任何状态；返回摘要 + patch。

const Result := preload("res://scripts/core/result.gd")
const RailTransport := preload("res://scripts/rules/series/rail_transport.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")


static func edge_usable(context: Dictionary, a: String, b: String, side: String) -> bool:
	var edge := Support.edge_between(context, a, b)
	if not edge.get("rail", false):
		return false
	var state := Support.state_of(context)
	var converted: Variant = state.get("convertedRailEdges", {})
	var key := Support.edge_key(a, b)
	var gauge := "standard" if converted is Dictionary and (converted as Dictionary).has(key) \
		else str(edge.get("gauge", "broad"))
	return gauge == Support.rail_gauge(context, side)


static func blocked_hexes(context: Dictionary, side: String) -> Dictionary:
	var state := Support.state_of(context)
	var board := Support.board_of(context)
	var neighbors: Dictionary = board.get("neighbors", {})
	var units: Dictionary = state.get("units", {})
	var raw_zoc: Array = Zoc.enemy_zoc(units, side, neighbors)
	var other := PhaseOrder.other_side(side)
	var combat := {}
	var blocked := {}
	for id: Variant in units:
		var unit: Variant = units[id]
		if unit is Dictionary and str((unit as Dictionary).get("side", "")) == other \
				and (unit as Dictionary).get("combat", false) \
				and str((unit as Dictionary).get("hex", "")) != "":
			combat[str((unit as Dictionary).hex)] = true
	for cell: Variant in Zoc.unnegated(raw_zoc, combat):
		blocked[str(cell)] = true
	for id: Variant in units:
		var unit: Variant = units[id]
		if unit is Dictionary and str((unit as Dictionary).get("side", "")) != side \
				and str((unit as Dictionary).get("hex", "")) != "":
			blocked[str((unit as Dictionary).hex)] = true
	return blocked


static func plan_route(context: Dictionary, unit_id: String, dest_raw: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or str(unit.get("hex", "")) == "":
		return Result.failure("action:rail-unit", "请选择在盘面上的单位")
	var side := str(unit.get("side", ""))
	var start := str(unit.hex)
	var dest := Support.normalize_hex(context, dest_raw)
	if not Support.area_has(context, dest) or dest == start:
		return Result.failure("action:rail-dest", "无效铁路终点")
	if not Support.detrainable(context, start) or not Support.detrainable(context, dest):
		return Result.failure("action:rail-detrain", "登车/卸货须在可火车卸货格")
	var blocked := blocked_hexes(context, side)
	if blocked.has(start):
		return Result.failure("action:rail-enemy-zoc", "登车格处于敌方 ZOC 或被敌占据")
	if blocked.has(dest):
		return Result.failure("action:rail-dest-blocked", "卸货格处于敌方 ZOC 或被敌占据")
	var queue: Array = [start]
	var parent := {start: ""}
	while not queue.is_empty():
		var here := str(queue.pop_front())
		if here == dest:
			break
		for raw_next: Variant in Support.neighbors_of(context, here):
			var next := str(raw_next)
			if parent.has(next) or not edge_usable(context, here, next, side) or blocked.has(next):
				continue
			parent[next] = here
			queue.append(next)
	if not parent.has(dest):
		return Result.failure("action:rail-route", "没有可用轨距铁路路径")
	var path: Array = []
	var cursor := dest
	while cursor != "":
		path.push_front(cursor)
		cursor = str(parent.get(cursor, ""))
	return Result.success({"path": path})


static func route_cost(context: Dictionary, unit: Dictionary, path: Array) -> Dictionary:
	var state := Support.state_of(context)
	var multitrack := true
	var tb := false
	var markers: Variant = state.get("markers", [])
	for i in range(1, path.size()):
		var a := str(path[i - 1])
		var b := str(path[i])
		var edge := Support.edge_between(context, a, b)
		multitrack = multitrack and bool(edge.get("multiTrack", false))
		if markers is Array:
			for raw_marker: Variant in markers:
				if raw_marker is Dictionary:
					var marker: Dictionary = raw_marker
					if str(marker.get("kind", "")) == "trainbusting" and str(marker.get("hex", "")) == b:
						tb = true
	var cargo: Dictionary
	if Support.is_cargo_carrier(context, unit):
		cargo = {"kind": "transportPoint", "size": int(unit.get("transportPoints", 0))}
	else:
		var factors: Variant = Support.definition_of(context, unit).get("factors", {})
		var move_face: Dictionary = {}
		if factors is Dictionary:
			var raw_move: Variant = (factors as Dictionary).get("move", {})
			if raw_move is Dictionary:
				move_face = raw_move
		cargo = {"kind": "unit", "re": float(unit.get("printedRe", 0.0)),
			"mobility": str(unit.get("mobility", "leg")),
			"moveMa": float(move_face.get("ma", unit.get("allowance", 0)))}
	return RailTransport.capacity_cost([cargo], tb, multitrack)


static func targets(context: Dictionary, unit_id: String) -> Array:
	var state := Support.state_of(context)
	var out: Array = []
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or str(unit.get("hex", "")) == "":
		return out
	var side := str(unit.get("side", ""))
	if not Support.movement_window(context, side):
		return out
	if Support.is_extender(context, unit) or unit.get("disorganized", false):
		return out
	if unit.get("combat", false) and str(unit.get("mode", "")) != "move":
		return out
	var start := str(unit.hex)
	if not Support.detrainable(context, start):
		return out
	var blocked := blocked_hexes(context, side)
	if blocked.has(start):
		return out
	var seen := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var here := str(queue.pop_front())
		if here != start and Support.detrainable(context, here):
			out.append(here)
		for raw_next: Variant in Support.neighbors_of(context, here):
			var next := str(raw_next)
			if seen.has(next) or blocked.has(next) or not edge_usable(context, here, next, side):
				continue
			seen[next] = true
			queue.append(next)
	return out


static func plan_transport(context: Dictionary, unit_id: String, dest_raw: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or str(unit.get("hex", "")) == "":
		return Result.failure("action:rail-unit", "请选择在盘面上的单位")
	var side := str(unit.get("side", ""))
	if not Support.movement_window(context, side):
		return Result.failure("action:rail-phase", "铁路运输只能在本方移动阶段")
	if not Support.is_transport_point(context, unit) and Support.is_extender(context, unit):
		return Result.failure("action:rail-extender", "延补队不能铁路运输")
	if unit.get("disorganized", false):
		return Result.failure("action:rail-dg", "DG 单位不能铁路运输")
	if unit.get("combat", false) and str(unit.get("mode", "")) != "move":
		return Result.failure("action:rail-mode", "铁路运输须处于移动模式")
	var routed := plan_route(context, unit_id, dest_raw)
	if not routed.ok:
		return routed
	var path: Array = routed.value.path
	var cost_info := route_cost(context, unit, path)
	var cost := float(cost_info.cost)
	var cap: Dictionary = (state.get("railCapRemaining", {}) as Dictionary).duplicate(true)
	var remaining := float(cap.get(side, 0.0))
	if cost > remaining + 0.0001:
		return Result.failure("action:rail-cap", "铁路运力不足（需 %.1f，剩 %.1f）" % [cost, remaining])
	var new_remaining := remaining - cost
	cap[side] = new_remaining
	var start := str(unit.hex)
	var dest := Support.normalize_hex(context, dest_raw)
	var updated := unit.duplicate(true)
	updated["hex"] = dest
	updated["railMovedTurn"] = int(state.get("turn", 0))
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[str(unit.id)] = updated
	var spent: Dictionary = (state.get("spent", {}) as Dictionary).duplicate(true)
	spent[str(unit.id)] = float(unit.get("allowance", 0.0))
	(patch.stateSets as Dictionary)["spent"] = spent
	(patch.stateSets as Dictionary)["railCapRemaining"] = cap
	(patch.logs as Array).append("%s 铁路运输 %s → %s（%.1f 运力）" % [
		str(unit.get("name", "")), start, dest, cost])
	return Result.success({"unitId": str(unit.id), "from": start, "to": dest,
		"path": path, "cost": cost, "remaining": new_remaining, "patch": patch})


## 13.3g：铁路修理单位移动进入铁路格时自动换轨（每阶段 min(4, MA) 格）。
static func plan_repair_auto_convert(context: Dictionary, unit: Dictionary, hex: String) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(unit.get("side", ""))
	if not Support.movement_window(context, side):
		return Result.failure("action:rail-conv-phase", "只能在本方移动阶段换轨")
	var abilities: Variant = unit.get("ability", [])
	if not (abilities is Array and (abilities as Array).has("rail_repair")):
		return Result.failure("action:rail-conv-unit", "仅铁路修理单位可换轨")
	var has_rail := false
	for raw_next: Variant in Support.neighbors_of(context, hex):
		if Support.edge_between(context, hex, str(raw_next)).get("rail", false):
			has_rail = true
			break
	if not has_rail:
		return Result.failure("action:rail-conv-hex", "目标格没有铁路")
	var usable := Support.rail_gauge(context, side)
	var converted: Dictionary = (state.get("convertedRailEdges", {}) as Dictionary).duplicate(true)
	var pending: Array = []
	for raw_next: Variant in Support.neighbors_of(context, hex):
		var next := str(raw_next)
		if not Support.edge_between(context, hex, next).get("rail", false):
			continue
		var key := Support.edge_key(hex, next)
		var current := "standard" if converted.has(key) else "broad"
		if current != usable:
			pending.append(key)
	if pending.is_empty():
		return Result.failure("action:rail-conv-done", "该铁路已是本方轨距")
	var limit := int(RailTransport.rail_repair_conversions(float(unit.get("allowance", 0))))
	var phase_used: Dictionary = (state.get("railConvertedThisPhase", {}) as Dictionary).duplicate(true)
	var used := int(phase_used.get(side, 0))
	if used + pending.size() > limit:
		return Result.failure("action:rail-conv-limit", "本阶段换轨额度不足（需 %d，剩 %d）" % [
			pending.size(), limit - used])
	for key: Variant in pending:
		if usable == "standard":
			converted[str(key)] = true
		else:
			converted.erase(str(key))
	var new_used := used + pending.size()
	phase_used[side] = new_used
	var patch := Support.base_patch()
	(patch.stateSets as Dictionary)["convertedRailEdges"] = converted
	(patch.stateSets as Dictionary)["railConvertedThisPhase"] = phase_used
	(patch.logs as Array).append("换轨 %s：%d 条轨边" % [hex, pending.size()])
	return Result.success({"hex": hex, "edges": pending, "convertedThisPhase": new_used, "patch": patch})