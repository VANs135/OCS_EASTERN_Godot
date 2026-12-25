extends RefCounted

## §13.3e / §13.3g 通规动作规划器：铁路线路、运输与工兵换轨。
## 只读 context.state，不改任何状态；返回摘要 + patch。

const Result := preload("res://scripts/core/result.gd")
const RailTransport := preload("res://scripts/rules/series/rail_transport.gd")
const RailConversion := preload("res://scripts/rules/series/rail_conversion.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")


static func is_repair_unit(unit: Dictionary) -> bool:
	return RailConversion.is_repair_unit(unit)


## 任意铁路格（13.3g-C：铁路修理单位可在任何铁路格登车/卸货，不限火车卸货格）。
static func has_rail(context: Dictionary, hex: String) -> bool:
	for raw_next: Variant in Support.neighbors_of(context, hex):
		if Support.edge_between(context, hex, str(raw_next)).get("rail", false):
			return true
	return false


static func _mode_state(context: Dictionary, unit: Dictionary) -> Dictionary:
	var cb: Variant = context.get("modeState", null)
	if cb is Callable and (cb as Callable).is_valid():
		var value: Variant = (cb as Callable).call(unit)
		if value is Dictionary:
			return value
	var marker: Variant = null
	if unit.get("disorganized", false):
		marker = "dg"
	elif unit.get("reserve", false):
		marker = "reserve"
	elif unit.get("exploit", false):
		marker = "exploit"
	return {"face": str(unit.get("mode", "combat")), "marker": marker}


static func _raw_enemy_zoc(context: Dictionary, state: Dictionary, side: String) -> Array:
	var neighbors: Variant = Support.board_of(context).get("neighbors", {})
	return Zoc.enemy_zoc(_dict(state.get("units", {})), side, _dict(neighbors))


static func _current_ma(context: Dictionary, unit: Dictionary) -> float:
	var cb: Variant = context.get("moveBudget", null)
	if cb is Callable and (cb as Callable).is_valid():
		return float((cb as Callable).call(unit))
	return float(unit.get("allowance", 0.0))


static func _unit_can_rail(unit: Dictionary, repair: bool) -> bool:
	if unit.get("disorganized", false) or unit.get("reserve", false) or unit.get("exploit", false):
		return false
	if not unit.get("combat", false):
		return true
	var mode := str(unit.get("mode", "combat"))
	if mode == "move":
		return true
	## 13.3g-B：铁路修理单位可在战斗模式下使用铁路移动。
	return repair and mode == "combat"


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []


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
	var combat := Support.combat_hexes(state, other)
	var blocked := {}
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
	var repair := is_repair_unit(unit)
	if not Support.area_has(context, dest) or dest == start:
		return Result.failure("action:rail-dest", "无效铁路终点")
	var start_ok := has_rail(context, start) if repair else Support.detrainable(context, start)
	var dest_ok := has_rail(context, dest) if repair else Support.detrainable(context, dest)
	if not start_ok:
		return Result.failure("action:rail-detrain", "登车/卸货须在可火车卸货格")
	if not dest_ok:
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
	var zone_cb: Variant = context.get("trainbustingInZone", null)
	var has_zone_cb: bool = zone_cb is Callable and (zone_cb as Callable).is_valid()
	for i in range(1, path.size()):
		var a := str(path[i - 1])
		var b := str(path[i])
		var edge := Support.edge_between(context, a, b)
		multitrack = multitrack and bool(edge.get("multiTrack", false))
		if not tb and has_zone_cb:
			tb = bool((zone_cb as Callable).call(str(unit.get("side", "")), b, "rail"))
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
	var repair := is_repair_unit(unit)
	if not _unit_can_rail(unit, repair):
		return out
	var start := str(unit.hex)
	var start_ok := has_rail(context, start) if repair else Support.detrainable(context, start)
	if not start_ok:
		return out
	var blocked := blocked_hexes(context, side)
	if blocked.has(start):
		return out
	var seen := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var here := str(queue.pop_front())
		if here != start and (has_rail(context, here) if repair else Support.detrainable(context, here)):
			out.append(here)
		for raw_next: Variant in Support.neighbors_of(context, here):
			var next := str(raw_next)
			if seen.has(next) or blocked.has(next) or not edge_usable(context, here, next, side):
				continue
			seen[next] = true
			queue.append(next)
	return out


static func cap_key(context: Dictionary, unit: Dictionary, state: Dictionary, side: String) -> String:
	var callback: Variant = context.get("railCapKey", null)
	if callback is Callable and (callback as Callable).is_valid():
		var key := str((callback as Callable).call(unit, state))
		if key != "":
			return key
	return side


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
	var repair := is_repair_unit(unit)
	if not _unit_can_rail(unit, repair):
		return Result.failure("action:rail-mode", "铁路运输须处于移动模式")
	var spent_map: Dictionary = (state.get("spent", {}) as Dictionary).duplicate(true)
	var pre_load := float(spent_map.get(unit_id, 0.0))
	var budget := _current_ma(context, unit)
	if pre_load > budget * 0.5 + 0.0001:
		return Result.failure("action:rail-preload", "铁路运输登车前最多消耗一半 MA")
	var routed := plan_route(context, unit_id, dest_raw)
	if not routed.ok:
		return routed
	var path: Array = routed.value.path
	var cost_info := route_cost(context, unit, path)
	var cost := float(cost_info.cost)
	var cap_key_name := cap_key(context, unit, state, side)
	var cap: Dictionary = (state.get("railCapRemaining", {}) as Dictionary).duplicate(true)
	var remaining := float(cap.get(cap_key_name, 0.0))
	if cost > remaining + 0.0001:
		return Result.failure("action:rail-cap", "铁路运力不足（需 %.1f，剩 %.1f）" % [cost, remaining])
	var new_remaining := remaining - cost
	cap[cap_key_name] = new_remaining
	var start := str(unit.hex)
	var dest := Support.normalize_hex(context, dest_raw)
	var updated := unit.duplicate(true)
	updated["hex"] = dest
	updated["railMovedTurn"] = int(state.get("turn", 0))
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[str(unit.id)] = updated
	var spent: Dictionary = spent_map
	if repair:
		## 13.3g-B：铁路修理单位卸货后可用“完整 MA − 登车前移动”继续移动，铁路段不扣剩余 MA。
		var converted_hexes: Array = _array(state.get("convertedRailHexesThisPhase", []))
		var crossed := false
		for raw_hex: Variant in path:
			if converted_hexes.has(str(raw_hex)):
				crossed = true
				break
		if crossed:
			var leapfrog: Dictionary = _dict(state.get("railRepairLeapfrog", {})).duplicate(true)
			leapfrog[str(unit.id)] = true
			(patch.stateSets as Dictionary)["railRepairLeapfrog"] = leapfrog
	else:
		spent[str(unit.id)] = float(unit.get("allowance", 0.0))
	(patch.stateSets as Dictionary)["spent"] = spent
	(patch.stateSets as Dictionary)["railCapRemaining"] = cap
	(patch.logs as Array).append("%s 铁路运输 %s → %s（%.1f 运力）" % [
		str(unit.get("name", "")), start, dest, cost])
	return Result.success({"unitId": str(unit.id), "from": start, "to": dest,
		"path": path, "cost": cost, "remaining": new_remaining, "patch": patch})


## 13.3f-B / 13.3g：移动进入铁路格即转换该格轨距（不耗 SP、不耗额外 MP）。
## 供普通移动路径逐格自动调用；只读 state，返回可并入移动 patch 的 sets。
static func plan_entered_conversions(context: Dictionary, unit: Dictionary, hexes: Array) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(unit.get("side", ""))
	if not Support.movement_window(context, side):
		return Result.failure("action:rail-conv-phase", "只能在本方移动阶段换轨")
	if not is_repair_unit(unit):
		return Result.failure("action:rail-conv-unit", "仅铁路修理单位可换轨")
	var unit_id := str(unit.get("id", ""))
	var mode := _mode_state(context, unit)
	var current_ma := _current_ma(context, unit)
	var raw_zoc := {}
	for raw: Variant in _raw_enemy_zoc(context, state, side):
		raw_zoc[str(raw)] = true
	var used_newly: bool = bool(_dict(state.get("railRepairLeapfrog", {})).get(unit_id, false))
	var converted: Dictionary = _dict(state.get("convertedRailEdges", {})).duplicate(true)
	var side_counts: Dictionary = _dict(state.get("railConvertedThisPhase", {})).duplicate(true)
	var unit_counts: Dictionary = _dict(state.get("railConvertedByUnitThisPhase", {})).duplicate(true)
	var converted_hexes: Array = _array(state.get("convertedRailHexesThisPhase", [])).duplicate()
	var side_count := int(side_counts.get(side, 0))
	var unit_count := int(unit_counts.get(unit_id, 0))
	var usable := Support.rail_gauge(context, side)
	var changed := false
	var converted_now: Array = []
	var failure_reason := ""
	for raw_hex: Variant in hexes:
		var hex := str(raw_hex)
		if hex == "" or not has_rail(context, hex):
			continue
		var pending: Array = []
		for raw_next: Variant in Support.neighbors_of(context, hex):
			var next := str(raw_next)
			var edge := Support.edge_between(context, hex, next)
			if not edge.get("rail", false):
				continue
			var key := Support.edge_key(hex, next)
			var current := "standard" if converted.has(key) else str(edge.get("gauge", "broad"))
			if current != usable:
				pending.append(key)
		if pending.is_empty():
			continue
		## 13.3f-A：敌方 ZOC 内不可转换且不可抵消；13.3g-D / 5.10e 模式与上限；13.3g-A 不得接力。
		var refusal := RailConversion.refusal(mode, current_ma, unit_count, raw_zoc.has(hex), used_newly)
		if refusal != "":
			if failure_reason == "":
				failure_reason = refusal
			continue
		for key: Variant in pending:
			if usable == "standard":
				converted[str(key)] = true
			else:
				converted.erase(str(key))
		unit_count += 1
		side_count += 1
		if not converted_hexes.has(hex):
			converted_hexes.append(hex)
		if not converted_now.has(hex):
			converted_now.append(hex)
		changed = true
	if not changed:
		return Result.failure("action:rail-conv-none",
			failure_reason if failure_reason != "" else "该铁路已是本方轨距")
	var sets := {}
	sets["convertedRailEdges"] = converted
	side_counts[side] = side_count
	unit_counts[unit_id] = unit_count
	sets["railConvertedThisPhase"] = side_counts
	sets["railConvertedByUnitThisPhase"] = unit_counts
	sets["convertedRailHexesThisPhase"] = converted_hexes
	var logs: Array = []
	for hex: String in converted_now:
		logs.append("走过即换轨：移动进入 %s 自动转换轨距" % hex)
	return Result.success({"sets": sets, "convertedHexes": converted_now, "logs": logs})


## 13.3c / 13.3f：由已换轨网络与可追溯补给源推导铁路端头（Railhead）格。
## 只读 context；返回排序后的端头格清单，不直接写 state。
static func derive_rail_heads(context: Dictionary, side: String) -> Array:
	var state := Support.state_of(context)
	var converted := _dict(state.get("convertedRailEdges", {}))
	var usable := Support.rail_gauge(context, side)
	var board := Support.board_of(context)
	var area: Dictionary = _dict(board.get("area", {}))
	var rail_neighbors := {}
	var own_neighbors := {}
	for raw_hex: Variant in area:
		var hex := str(raw_hex)
		if not Support.area_has(context, hex):
			continue
		for raw_next: Variant in Support.neighbors_of(context, hex):
			var next := str(raw_next)
			if not Support.area_has(context, next):
				continue
			var edge := Support.edge_between(context, hex, next)
			if not edge.get("rail", false):
				continue
			if not rail_neighbors.has(hex):
				rail_neighbors[hex] = []
			if not (rail_neighbors[hex] as Array).has(next):
				(rail_neighbors[hex] as Array).append(next)
			if not rail_neighbors.has(next):
				rail_neighbors[next] = []
			if not (rail_neighbors[next] as Array).has(hex):
				(rail_neighbors[next] as Array).append(hex)
			var key := Support.edge_key(hex, next)
			var gauge := "standard" if converted.has(key) else str(edge.get("gauge", "broad"))
			if gauge == usable:
				if not own_neighbors.has(hex):
					own_neighbors[hex] = []
				if not (own_neighbors[hex] as Array).has(next):
					(own_neighbors[hex] as Array).append(next)
	var is_source: Variant = board.get("isSource", null)
	if not (is_source is Callable and (is_source as Callable).is_valid()):
		return []
	var reachable := {}
	var queue: Array = []
	for raw_hex: Variant in rail_neighbors:
		var hex := str(raw_hex)
		if not own_neighbors.has(hex):
			continue
		if bool((is_source as Callable).call(hex, side)):
			reachable[hex] = true
			queue.append(hex)
	while not queue.is_empty():
		var here := str(queue.pop_front())
		for raw_next: Variant in own_neighbors.get(here, []):
			var next := str(raw_next)
			if not reachable.has(next):
				reachable[next] = true
				queue.append(next)
	var pins: Dictionary = {}
	for raw_pin: Variant in _array(state.get("_railHeadPins", [])):
		pins[str(raw_pin)] = true
	var heads: Array = []
	for raw_hex: Variant in reachable:
		var hex := str(raw_hex)
		var own_count := (own_neighbors.get(hex, []) as Array).size()
		var open_count := 0
		for raw_next: Variant in rail_neighbors.get(hex, []):
			if not (own_neighbors.get(hex, []) as Array).has(str(raw_next)):
				open_count += 1
		if open_count < 1:
			continue
		if own_count <= 1 or pins.has(hex):
			heads.append(hex)
	heads.sort()
	return heads


## 13.3f-B：单独补录一个刚进入的铁路格（裁判入口/命令入口）；规则本体与普通移动共用同一核心。
static func plan_repair_auto_convert(context: Dictionary, unit: Dictionary, hex: String) -> Dictionary:
	var current_hex := str(unit.get("hex", ""))
	if current_hex != "" and current_hex != hex:
		return Result.failure("action:rail-conv-enter", "换轨须由移动进入该铁路格（13.3f-B）")
	var converted := plan_entered_conversions(context, unit, [hex])
	if not converted.ok:
		return converted
	var patch := Support.base_patch()
	patch["stateSets"] = (converted.value.sets as Dictionary).duplicate(true)
	patch["logs"] = (converted.value.logs as Array).duplicate()
	return Result.success({"hex": hex, "converted": converted.value.convertedHexes, "patch": patch})

## 13.3b：每回合开始时铁路运力回满（不可跨回合储存）。
## cap_by_side 由作品层按日期/剧本给定；本函数只产出回满 patch。
static func plan_turn_reset(state: Dictionary, cap_by_side: Dictionary) -> Dictionary:
	var existing: Variant = state.get("railCap", {})
	var existing_map: Dictionary = existing if existing is Dictionary else {}
	var sides := {}
	for raw_side: Variant in cap_by_side.keys():
		sides[str(raw_side)] = true
	for raw_side: Variant in existing_map.keys():
		sides[str(raw_side)] = true
	var full: Dictionary = {}
	for side: String in sides:
		full[side] = float(cap_by_side.get(side, existing_map.get(side, 0)))
	var patch := Support.base_patch()
	(patch.stateSets as Dictionary)["railCap"] = full.duplicate(true)
	(patch.stateSets as Dictionary)["railCapRemaining"] = full.duplicate(true)
	return Result.success({"railCap": full, "patch": patch})


## 13.3b / 13.3e：增援补给到达的免费铁路落点（机制通用；候选由作品层按 13.3c 注入）。
## 每个可卸货城市格最多 1 SP、不扣 railCapRemaining；余额只能落图边补给源格（可同格累加）。
## detrainable 为 13.3c 可卸货格全集（用于候选守卫）；无候选为空时纯图边落点，返回 railCapUsed = 0。
static func plan_free_rail_arrivals(sp: int, picked: Array, edge_placements: Array,
		candidates: Array, edge_sources: Array, detrainable: Array = []) -> Dictionary:
	if sp < 0:
		return Result.failure("action:free-rail-sp", "到达 SP 不能为负")
	var placements: Array = []
	var seen := {}
	if not detrainable.is_empty():
		for raw: Variant in candidates:
			if not detrainable.has(str(raw)):
				return Result.failure("action:free-rail-candidate", "免费铁运候选格必须是可卸货格（%s）" % str(raw))
	for raw: Variant in picked:
		var hex := str(raw)
		if seen.has(hex):
			return Result.failure("action:free-rail-dup", "同一可卸货城市格每回合只能免费放 1 SP（%s）" % hex)
		seen[hex] = true
		if not candidates.has(hex):
			return Result.failure("action:free-rail-city", "免费铁路落点必须是本方可用的可卸货城市格（%s）" % hex)
		placements.append({"hex": hex, "sp": 1, "reason": "freeRail"})
	if placements.size() > sp:
		return Result.failure("action:free-rail-exceed", "免费铁运 SP 不能超过到达 SP")
	var free_sp := placements.size()
	var edge_sp := sp - free_sp
	var merged := {}
	var order: Array = []
	var total := 0
	for raw: Variant in edge_placements:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var hex := str(row.get("hex", ""))
		var amount := int(row.get("sp", 0))
		if hex == "" or amount <= 0:
			return Result.failure("action:free-rail-edge-amount", "图边落点 SP 须为正整数")
		if not edge_sources.has(hex):
			return Result.failure("action:free-rail-edge", "余量只能落图边补给源格（%s）" % hex)
		if not merged.has(hex):
			merged[hex] = amount
			order.append(hex)
		else:
			merged[hex] = int(merged[hex]) + amount
		total += amount
	if total != edge_sp:
		return Result.failure("action:free-rail-remainder", "图边落点合计 %d SP 与余量 %d SP 不符" % [total, edge_sp])
	for hex: String in order:
		placements.append({"hex": hex, "sp": int(merged[hex]), "reason": "edgeSource"})
	return Result.success({"placements": placements, "freeSp": free_sp, "edgeSp": edge_sp,
		"railCapUsed": 0})
