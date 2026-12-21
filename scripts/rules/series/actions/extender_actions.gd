extends RefCounted

## §12.7d / §12.7f 通规动作规划器：运输点数组成延补队、延补队翻回运输点数。
## 只读 context.state，不改任何状态；返回摘要 + patch。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Capture := preload("res://scripts/rules/series/capture.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const SpecialCombat := preload("res://scripts/rules/series/special_combat.gd")
const SupplyExtenders := preload("res://scripts/rules/series/supply_extenders.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")


## 12.7d：同格同类正好 5 点、空载且各有足够 MP 的运输点数组成 1 枚延补队。
static func plan_group(context: Dictionary, seed_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var seed := Support.unit_by_id(state, seed_id)
	if seed.is_empty() or not Support.is_transport_point(context, seed):
		return Result.failure("action:extender-unit", "请选择运输点数算子")
	var kind := Support.transport_kind_of(seed)
	var rows: Array = []
	for raw: Variant in Support.units_at(state, str(seed.get("hex", ""))):
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != str(seed.get("side", "")) \
				or not Support.is_transport_point(context, unit) \
				or Support.transport_kind_of(unit) != kind:
			continue
		if int(unit.get("cargo", 0)) > 0 or Support.is_organic_truck(context, unit):
			continue
		var printed := float(unit.get("allowance", 0))
		var spent := float((state.get("spent", {}) as Dictionary).get(str(unit.get("id", "")), 0.0))
		if Support.remaining_mp(state, unit) < SupplyExtenders.flip_cost(printed) or spent > 0.0:
			continue
		rows.append({"id": str(unit.id), "hex": str(unit.hex), "transportType": kind,
			"organic": false, "cargo": int(unit.get("cargo", 0)),
			"points": int(unit.get("transportPoints", 0)), "stopped": false,
			"remainingMp": Support.remaining_mp(state, unit), "printedMa": printed})
	if rows.is_empty():
		return Result.failure("action:extender-none", "没有可组成延补队的空载运输点数")
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.points) != int(b.points):
			return int(a.points) > int(b.points)
		return str(a.id) < str(b.id))
	var selected := _subset_five(rows, 0, SupplyExtenders.REQUIRED_POINTS, [])
	if selected.is_empty():
		return Result.failure("action:extender-points", "同格空载同类运输点数合计不足 5 点")
	var check := SupplyExtenders.formation(selected)
	if not check.ok:
		return check
	return Result.success({"ids": selected.map(func(row: Dictionary) -> String: return str(row.id)),
		"kind": kind, "hex": str(seed.hex)})


## 12.7d：把指定运输点数转换为 1 枚延补队（须连到追溯补给来源，12.7d 连通性）。
static func plan_convert(context: Dictionary, unit_ids: Array) -> Dictionary:
	var state := Support.state_of(context)
	var units: Array = []
	for raw: Variant in unit_ids:
		var unit := Support.unit_by_id(state, str(raw))
		if unit.is_empty() or not Support.is_transport_point(context, unit):
			return Result.failure("action:extender-unit", "只能选择运输点数算子")
		units.append(unit)
	if units.is_empty():
		return Result.failure("action:extender-unit", "请选择运输点数算子")
	var side := str((units[0] as Dictionary).get("side", ""))
	if not Support.movement_window(context, side):
		return Result.failure("action:extender-phase", "只能在本方移动阶段转为延补队")
	var first := Support.transport_kind_of(units[0])
	var rows: Array = []
	for raw: Variant in units:
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != side:
			return Result.failure("action:extender-side", "须为同一方运输点数")
		var printed := float(unit.get("allowance", 0))
		rows.append({"id": str(unit.id), "hex": str(unit.hex),
			"transportType": Support.transport_kind_of(unit),
			"organic": Support.is_organic_truck(context, unit), "cargo": int(unit.get("cargo", 0)),
			"points": int(unit.get("transportPoints", 0)), "stopped": false,
			"remainingMp": Support.remaining_mp(state, unit), "printedMa": printed})
	var formed := SupplyExtenders.formation(rows)
	if not formed.ok:
		return formed
	var hex := str((units[0] as Dictionary).get("hex", ""))
	var new_id := Support.next_id(context, "extender")
	var extender := Support.make_extender(context, side, first, hex, new_id,
		rows.map(func(row: Dictionary) -> int: return int(row.points)))
	if extender.is_empty():
		return Result.failure("action:extender-def", "算子库缺少延补队算子")
	var network_cb := _callable(context, "networkFor")
	if network_cb.is_valid():
		var network: Variant = network_cb.call(side)
		if network != null and not bool(network.can_connect_extender({
				"hex": hex, "range": float(extender.get("allowance", 0.0)),
				"mobility": str(extender.get("mobility", ""))})):
			return Result.failure("action:extender-trace", "该格须连到追溯补给来源才能组成延补队")
	var patch := Support.base_patch()
	var spent: Dictionary = (state.get("spent", {}) as Dictionary).duplicate(true)
	var for_new := -1.0
	for raw: Variant in units:
		var unit: Dictionary = raw
		for_new = maxf(for_new, float(spent.get(str(unit.id), 0.0)))
		spent.erase(str(unit.id))
		(patch.unitRemoves as Array).append(str(unit.id))
	spent[new_id] = for_new + SupplyExtenders.flip_cost(float(extender.get("allowance", 0)))
	(patch.unitUpserts as Dictionary)[new_id] = extender
	(patch.stateSets as Dictionary)["spent"] = spent
	(patch.logs as Array).append("%s 组成延补队" % hex)
	return Result.success({"unitId": new_id, "hex": hex, "spent": float(spent[new_id]), "patch": patch})


## 9.14d：延补队崩溃落点判定。合法格＝特殊拖取距离（战斗面 MA）内且当前拥有追溯补给的格（剔除原格）。
## target 非空时须在合法格列表中；无合法格时 target 为空且 captureCheckRequired=true。
static func collapse_outcome(context: Dictionary, extender: Dictionary, target := "") -> Dictionary:
	var side := str(extender.get("side", ""))
	var from_hex := str(extender.get("hex", ""))
	var board := Support.board_of(context)
	var raw_cells: Variant = board.get("cells", {})
	var hexes: Array = []
	if raw_cells is Dictionary:
		hexes = (raw_cells as Dictionary).keys()
	elif raw_cells is Array:
		hexes = (raw_cells as Array).duplicate()
	var range_mp := int(float(extender.get("allowance", 0.0)))
	var raw_distance: Variant = board.get("distance", Callable())
	var distance_cb: Callable = raw_distance if raw_distance is Callable and (raw_distance as Callable).is_valid() else Callable()
	var candidates: Array = SpecialCombat.extender_displacement_candidates(from_hex, range_mp, hexes, distance_cb)
	var network_cb := _callable(context, "networkFor")
	var network: Variant = network_cb.call(side) if network_cb.is_valid() else null
	var has_trace := func(hex: String, _side: String) -> bool:
		return true if not network_cb.is_valid() else (network != null and bool(network.has_trace(hex)))
	var collapse := SpecialCombat.resolve_extender_collapse({"extender": {
		"id": str(extender.get("id", "")), "hex": from_hex, "side": side},
		"candidates": candidates, "hasTraceSupplyAt": has_trace, "distanceFn": distance_cb})
	var legal: Array = collapse.get("legalHexes", []) if collapse.get("legalHexes", []) is Array else []
	var chosen := str(collapse.get("hex")) if collapse.get("hex") != null else ""
	if target != "":
		if not legal.has(target):
			return {"ok": false, "legalHexes": legal, "target": "", "flip": true,
				"captureCheckRequired": legal.is_empty()}
		chosen = target
	return {"ok": true, "legalHexes": legal, "target": chosen, "flip": true,
		"captureCheckRequired": chosen == ""}


## 9.14d（主动/补录崩溃）：翻回运输点数并位移到合法落点；无合法落点时原地翻面按 9.14c 掷夺取表。
## 崩溃翻面零 MP 代价（区别于 12.7f 主动翻回付半额 MA）。夺取方取 context.enteringSide，缺省为对手方。
static func plan_collapse(context: Dictionary, unit_id: String, target := "") -> Dictionary:
	var state := Support.state_of(context)
	if not _pending_empty(state) or str(state.get("outcome", "")) != "":
		return Result.failure("action:extender-phase", "当前不能结算延补队崩溃")
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or not Support.is_extender(context, unit):
		return Result.failure("action:extender-unit", "请选择延补队算子")
	var side := str(unit.get("side", ""))
	var from_hex := str(unit.get("hex", ""))
	var kind := _kind_of(unit)
	var outcome := collapse_outcome(context, unit, target)
	if not bool(outcome.get("ok", false)):
		return Result.failure("action:extender-collapse-target", "合法落点须在崩溃位移候选且有追溯补给的格中")
	var patch := Support.base_patch()
	(patch.unitRemoves as Array).append(unit_id)
	var spent: Dictionary = _dict(state.get("spent", {})).duplicate(true)
	spent.erase(unit_id)
	var reserved := {}
	var created: Array = []
	var dest := str(outcome.get("target", ""))
	if not bool(outcome.get("captureCheckRequired", false)):
		created = _make_transport_units(context, patch, spent, reserved, side, kind, from_hex, dest,
			_split_sizes(context, side, kind, from_hex, unit), 0.0)
	else:
		var draw := Rng.roll_die(_dict(state.get("rng", {})))
		if not draw.ok:
			return draw
		var die := int(draw.value.value)
		var entering := str(context.get("enteringSide", PhaseOrder.other_side(side)))
		var cls := Capture.transport_class(float(unit.get("allowance", 0.0)))
		var captured := Capture.transport_taken(SupplyExtenders.REQUIRED_POINTS, cls, die)
		var remain := SupplyExtenders.REQUIRED_POINTS - captured
		var stopped: Dictionary = _dict(state.get("stopped", {})).duplicate(true)
		if remain > 0:
			created.append_array(_make_transport_units(context, patch, spent, reserved, side, kind,
				from_hex, from_hex, [remain], 0.0))
		var taken_ids: Array = _make_transport_units(context, patch, spent, reserved, entering, kind,
			from_hex, from_hex, [captured] if captured > 0 else [], 0.0)
		for raw_id: Variant in taken_ids:
			stopped[str(raw_id)] = true
		created.append_array(taken_ids)
		patch.stateSets["rng"] = draw.value.rng
		patch.stateSets["stopped"] = stopped
		patch.stateSets["extenderCollapse"] = {"unitId": unit_id, "hex": from_hex, "dice": die,
			"capturedPoints": captured, "capturingSide": entering}
		(patch.logs as Array).append("%s 延补队崩溃 · 原地翻面 · 9.14c 骰 %d → 夺取 %d 点" % [
			from_hex, die, captured])
	dest = str(outcome.get("target", "")) if dest != "" else from_hex
	patch.stateSets["spent"] = spent
	if not bool(outcome.get("captureCheckRequired", false)):
		(patch.logs as Array).append("%s 延补队崩溃 → %s 翻回运输点数" % [from_hex, dest])
	return Result.success({"hex": dest, "unitIds": created, "legalHexes": outcome.get("legalHexes", []),
		"captureCheckRequired": bool(outcome.get("captureCheckRequired", false)),
		"capturedPoints": int(_dict(patch.stateSets.get("extenderCollapse", {})).get("capturedPoints", 0)),
		"patch": patch})


static func _subset_five(rows: Array, start: int, remaining: int, picked: Array) -> Array:
	if remaining == 0:
		return picked.duplicate()
	if start >= rows.size() or remaining < 0:
		return []
	for index: int in range(start, rows.size()):
		var points := int((rows[index] as Dictionary).get("points", 0))
		if points <= 0 or points > remaining:
			continue
		picked.append(rows[index])
		var found := _subset_five(rows, index + 1, remaining - points, picked)
		picked.pop_back()
		if not found.is_empty():
			return found
	return []


static func _split_sizes(context: Dictionary, side: String, kind: String, hex: String,
		unit: Dictionary) -> Array:
	var raw_sizes: Variant = unit.get("splitPoints", [SupplyExtenders.REQUIRED_POINTS])
	var sizes: Array = raw_sizes if raw_sizes is Array else [SupplyExtenders.REQUIRED_POINTS]
	var total := 0
	for raw_size: Variant in sizes:
		var size := maxi(1, int(raw_size))
		if not Support.make_transport_point(context, side, kind, size, hex, "probe").is_empty():
			total += size
	if total != SupplyExtenders.REQUIRED_POINTS:
		return [SupplyExtenders.REQUIRED_POINTS]
	return sizes


static func _make_transport_units(context: Dictionary, patch: Dictionary, spent: Dictionary,
		reserved: Dictionary, side: String, kind: String, from_hex: String, dest: String,
		sizes: Array, spent_each: float) -> Array:
	var created: Array = []
	for raw_size: Variant in sizes:
		var size := maxi(1, int(raw_size))
		var id := Support.next_id(context, "transport", reserved)
		reserved[id] = true
		var made := Support.make_transport_point(context, side, kind, size, dest, id)
		if made.is_empty():
			continue
		made["cargo"] = 0
		(patch.unitUpserts as Dictionary)[id] = made
		if spent_each > 0.0:
			spent[id] = spent_each
		created.append(id)
	return created


static func _pending_empty(state: Dictionary) -> bool:
	var pending: Variant = state.get("pending", {})
	return pending is Dictionary and (pending as Dictionary).is_empty()


static func _kind_of(unit: Dictionary) -> String:
	var kind := str(unit.get("transportKind", "truck"))
	if kind != "wagon" and kind != "truck":
		kind = "truck" if str(unit.get("mobility", "wheel")) == "wheel" else "wagon"
	return kind


static func _callable(context: Dictionary, key: String) -> Callable:
	var value: Variant = context.get(key, null)
	if value is Callable and (value as Callable).is_valid():
		return value
	return Callable()


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


## 12.7f：延补队翻回运输点数（本阶段已花半额 MA 的延补队付半额翻面）。
static func plan_split(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or not Support.is_extender(context, unit):
		return Result.failure("action:extender-unit", "请选择延补队算子")
	var side := str(unit.get("side", ""))
	if not Support.movement_window(context, side):
		return Result.failure("action:extender-phase", "只能在本方移动阶段翻回运输点数")
	var kind := str(unit.get("transportKind", "truck"))
	if kind != "wagon" and kind != "truck":
		kind = "truck" if str(unit.get("mobility", "wheel")) == "wheel" else "wagon"
	var hex := str(unit.get("hex", ""))
	var half_spent := SupplyExtenders.flip_cost(float(unit.get("allowance", 0)))
	var raw_sizes: Variant = unit.get("splitPoints", [5])
	var sizes: Array = raw_sizes if raw_sizes is Array else [5]
	var total := 0
	for raw_size: Variant in sizes:
		var size := maxi(1, int(raw_size))
		if _can_make(context, side, kind, size, hex):
			total += size
	if total != SupplyExtenders.REQUIRED_POINTS:
		sizes = [SupplyExtenders.REQUIRED_POINTS]
	var patch := Support.base_patch()
	(patch.unitRemoves as Array).append(str(unit.id))
	var spent: Dictionary = (state.get("spent", {}) as Dictionary).duplicate(true)
	spent.erase(str(unit.id))
	var created: Array = []
	var reserved := {}
	for raw_size: Variant in sizes:
		var size := maxi(1, int(raw_size))
		var id := Support.next_id(context, "transport", reserved)
		reserved[id] = true
		var made := Support.make_transport_point(context, side, kind, size, hex, id)
		if made.is_empty():
			continue
		made["cargo"] = 0
		(patch.unitUpserts as Dictionary)[id] = made
		spent[id] = half_spent
		created.append(id)
	if created.is_empty():
		return Result.failure("action:extender-def", "算子库缺少运输点数算子")
	(patch.stateSets as Dictionary)["spent"] = spent
	(patch.logs as Array).append("%s 翻回运输点数" % hex)
	return Result.success({"hex": hex, "unitIds": created, "patch": patch})


static func _can_make(context: Dictionary, side: String, kind: String, size: int, hex: String) -> bool:
	return not Support.make_transport_point(context, side, kind, size, hex, "probe").is_empty()