extends RefCounted

## L1 通规动作：补给阶段断补追溯、吃缓存、断补处置与损耗分配（OCS v4.3 §12）。
## 只读 context.state；补给网络、单位战斗值、付款来源与补给源由 context 回调提供。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Attrition := preload("res://scripts/rules/series/attrition.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")


static func trace_rows(context: Dictionary, side: String) -> Array:
	var state := Support.state_of(context)
	var network: Variant = _network(context, side)
	var result: Array = []
	if network == null:
		return result
	for hex: String in Support.combat_hexes(state, side):
		var trace: Array = network.trace(hex)
		result.append({"hex": hex, "trace": trace})
	return result


static func plan_open(context: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var actor := _actor(context)
	var patch := Support.base_patch()
	patch.stateSets = {"supplyDecisions": {}, "forageUnits": {}, "foragedHqs": {}}
	var network: Variant = _network(context, actor)
	if network == null:
		return Result.success({"patch": patch})
	var units: Dictionary = _dict(state.get("units", {}))
	var turn: Variant = state.get("turn", 0)
	for raw_unit: Variant in units.values():
		if not (raw_unit is Dictionary):
			continue
		var unit: Dictionary = raw_unit
		if not _is_hq(context, unit, actor):
			continue
		if network.has_trace(str(unit.get("hex", ""))):
			if unit.has("hqCutSince"):
				var cleared: Dictionary = unit.duplicate(true)
				cleared.erase("hqCutSince")
				patch.unitUpserts[str(unit.get("id", ""))] = cleared
		elif not unit.has("hqCutSince"):
			var marked: Dictionary = unit.duplicate(true)
			marked["hqCutSince"] = turn
			patch.unitUpserts[str(unit.get("id", ""))] = marked
	return Result.success({"patch": patch})


static func forage_options(context: Dictionary) -> Array:
	var state := Support.state_of(context)
	var actor := _actor(context)
	var choices: Array = []
	if str(state.get("phase", "")) != PhaseOrder.SUPPLY or not _pending_empty(state):
		return choices
	var caches: Dictionary = _dict(state.get("supplyCaches", {}))
	if int(caches.get(actor, 0)) < 1:
		return choices
	var network: Variant = _network(context, actor)
	if network == null:
		return choices
	var foraged_hqs: Dictionary = _dict(state.get("foragedHqs", {}))
	var decisions: Dictionary = _dict(state.get("supplyDecisions", {}))
	var forage_units: Dictionary = _dict(state.get("forageUnits", {}))
	var turn: Variant = state.get("turn", 0)
	var units: Dictionary = _dict(state.get("units", {}))
	for raw_hq: Variant in units.values():
		if not (raw_hq is Dictionary):
			continue
		var hq: Dictionary = raw_hq
		if not _is_hq(context, hq, actor):
			continue
		var hq_id := str(hq.get("id", ""))
		if hq.get("hqCutSince") != turn or hq.get("spearhead", false) or foraged_hqs.has(hq_id) \
				or hq.get("disorganized", false):
			continue
		if not network.in_throw_range(hq_id, str(hq.get("hex", ""))):
			continue
		var covered := [hq_id]
		for raw_unit: Variant in units.values():
			if not (raw_unit is Dictionary):
				continue
			var unit: Dictionary = raw_unit
			var unit_id := str(unit.get("id", ""))
			if unit_id != hq_id and str(unit.get("side", "")) == actor and unit.get("combat", false) \
					and str(unit.get("hex", "")) != "" and not unit.get("spearhead", false) \
					and not decisions.has(str(unit.get("hex", ""))) and not forage_units.has(unit_id) \
					and network.in_throw_range(hq_id, str(unit.get("hex", ""))):
				covered.append(unit_id)
		choices.append({"hqId": hq_id, "name": str(hq.get("name", hq_id)),
			"hex": str(hq.get("hex", "")), "unitIds": covered})
	return choices


static func plan_forage(context: Dictionary, hq_id: String) -> Dictionary:
	for raw_choice: Variant in forage_options(context):
		if not (raw_choice is Dictionary):
			continue
		var choice: Dictionary = raw_choice
		if str(choice.get("hqId", "")) != hq_id:
			continue
		var state := Support.state_of(context)
		var actor := _actor(context)
		var caches: Dictionary = _dict(state.get("supplyCaches", {})).duplicate(true)
		caches[actor] = int(caches.get(actor, 0)) - 1
		var foraged_hqs: Dictionary = _dict(state.get("foragedHqs", {})).duplicate(true)
		foraged_hqs[hq_id] = true
		var forage_units: Dictionary = _dict(state.get("forageUnits", {})).duplicate(true)
		for id: Variant in _array(choice.get("unitIds", [])):
			forage_units[str(id)] = true
		var patch := Support.base_patch()
		patch.stateSets = {"supplyCaches": caches, "foragedHqs": foraged_hqs, "forageUnits": forage_units}
		patch.logs = ["%s · 花 1 枚缓存，让 %d 个单位临时取得补给" % [
			str(choice.get("name", hq_id)), _array(choice.get("unitIds", [])).size()]]
		return Result.success({"patch": patch})
	return Result.failure(_code(context, "supply-cache-forage"), "仅可在补给阶段向首次断补且能投递的友方 HQ 花缓存")


static func groups(context: Dictionary) -> Array:
	var state := Support.state_of(context)
	var actor := _actor(context)
	var rows: Array = trace_rows(context, actor)
	var handled: Dictionary = _dict(state.get("supplyDecisions", {}))
	var covered: Dictionary = _dict(state.get("forageUnits", {}))
	var stats_cb := _callable(context, "unitStats")
	var sources_cb := _callable(context, "paymentSources")
	for raw_row: Variant in rows:
		if not (raw_row is Dictionary):
			continue
		var row: Dictionary = raw_row
		var hex := str(row.get("hex", ""))
		row["decision"] = str(handled.get(hex, ""))
		var trace: Array = _array(row.get("trace", []))
		if not trace.is_empty() or str(row.decision) != "":
			continue
		var stack: Array = _stack(state, actor, hex).filter(
			func(unit: Dictionary) -> bool: return not covered.has(str(unit.get("id", ""))))
		if stack.is_empty():
			row["decision"] = "forage"
			continue
		var equivalents := 0.0
		var steps := 0
		var rating := 0
		for unit: Dictionary in stack:
			equivalents += maxf(0.0, float(unit.get("printedRe", 0)) - float(unit.get("stepsLost", 0)))
			steps += int(unit.get("steps", 0))
			if stats_cb.is_valid():
				var stats: Variant = stats_cb.call(unit)
				if stats is Dictionary:
					rating = maxi(rating, int((stats as Dictionary).get("ar", 0)))
		var cost := maxi(1, ceili(equivalents / 2.0))
		var candidates: Array = []
		if sources_cb.is_valid():
			var first: Variant = sources_cb.call(stack[0], cost)
			candidates = first if first is Array else []
			for unit: Dictionary in stack.slice(1):
				var other: Variant = sources_cb.call(unit, cost)
				var ids: Array = []
				if other is Array:
					for item: Variant in other:
						if item is Dictionary:
							ids.append(str((item as Dictionary).get("id", "")))
				candidates = candidates.filter(func(item: Dictionary) -> bool: return ids.has(str(item.get("id", ""))))
		row.merge({"cost": cost, "payments": candidates, "steps": steps, "rating": rating,
			"unitIds": stack.map(func(unit: Dictionary) -> String: return str(unit.get("id", "")))}, true)
	return rows


static func plan_choose(context: Dictionary, hex: String, source: String) -> Dictionary:
	var state := Support.state_of(context)
	if str(state.get("phase", "")) != PhaseOrder.SUPPLY or not _pending_empty(state):
		return Result.failure(_code(context, "supply-phase"), "当前不能处理断补堆叠")
	for raw_row: Variant in groups(context):
		if not (raw_row is Dictionary):
			continue
		var row: Dictionary = raw_row
		if str(row.get("hex", "")) != hex or not row.has("unitIds"):
			continue
		if source == "":
			return _roll(context, row)
		for raw_payment: Variant in _array(row.get("payments", [])):
			if not (raw_payment is Dictionary):
				continue
			var payment: Dictionary = raw_payment
			if str(payment.get("id", "")) != source:
				continue
			var cost := int(row.get("cost", 0))
			var patch := Support.base_patch()
			var payment_id := str(payment.get("id", ""))
			var dumps: Dictionary = _dict(state.get("dumps", {}))
			if dumps.has(payment_id):
				var dump: Dictionary = _dict(dumps[payment_id]).duplicate(true)
				dump["tokens"] = int(dump.get("tokens", 0)) - cost
				patch.dumpUpserts[payment_id] = dump
			else:
				var unit: Dictionary = _dict(_dict(state.get("units", {})).get(payment_id, {})).duplicate(true)
				unit["cargo"] = int(unit.get("cargo", 0)) - cost
				patch.unitUpserts[payment_id] = unit
			var decisions: Dictionary = _dict(state.get("supplyDecisions", {})).duplicate(true)
			decisions[hex] = "fed"
			patch.stateSets = {"supplyDecisions": decisions}
			patch.logs = ["%s · 付 %dT 供养" % [hex, cost]]
			return Result.success({"patch": patch})
	return Result.failure(_code(context, "supply-source"), "该堆已经处理或补给源无效")


static func plan_assign(context: Dictionary, losses: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var pending: Dictionary = _dict(state.get("pending", {}))
	if str(pending.get("kind", "")) != "attrition":
		return Result.failure(_code(context, "attrition-window"), "没有待分配的断补损耗")
	var pending_units: Array = _array(pending.get("units", []))
	var units: Dictionary = _dict(state.get("units", {}))
	var total := 0
	for raw_id: Variant in losses:
		var id := str(raw_id)
		if not pending_units.has(id) or not units.has(id):
			return Result.failure(_code(context, "attrition-unit"), "请向该堆仍在场的单位分配")
		var amount := int(losses[raw_id])
		if amount < 0 or amount > int(_dict(units[id]).get("steps", 0)):
			return Result.failure(_code(context, "attrition-unit"), "请向该堆仍在场的单位分配")
		total += amount
	if total != int(pending.get("losses", 0)):
		return Result.failure(_code(context, "attrition-count"), "分配总数须等于 %s" % pending.get("losses", 0))
	var patch := Support.base_patch()
	var dead_pile: Array = _array(state.get("deadPile", [])).duplicate(true)
	for raw_id: Variant in losses:
		var id := str(raw_id)
		var amount := int(losses[raw_id])
		if amount == 0:
			continue
		var unit: Dictionary = _dict(units[id]).duplicate(true)
		unit["steps"] = int(unit.get("steps", 0)) - amount
		unit["stepsLost"] = int(unit.get("stepsLost", 0)) + amount
		if int(unit.steps) == 0:
			unit["destroyedByEnemy"] = false
			dead_pile.append(unit.duplicate(true))
			(patch.unitRemoves as Array).append(id)
		else:
			patch.unitUpserts[id] = unit
	if dead_pile.size() != _array(state.get("deadPile", [])).size():
		patch.stateSets["deadPile"] = dead_pile
	var decisions: Dictionary = _dict(state.get("supplyDecisions", {})).duplicate(true)
	decisions[str(pending.get("hex", ""))] = "cut"
	patch.stateSets["supplyDecisions"] = decisions
	patch.stateSets["pending"] = {}
	patch.logs = ["%s · 断补损耗已分配" % str(pending.get("hex", ""))]
	return Result.success({"patch": patch})


static func plan_close(context: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var actor := _actor(context)
	var rows := groups(context)
	for raw_row: Variant in rows:
		if raw_row is Dictionary and (raw_row as Dictionary).has("unitIds"):
			return Result.failure(_code(context, "supply-pending"),
				"请先处理 %s 的断补堆叠" % str((raw_row as Dictionary).get("hex", "")))
	var patch := Support.base_patch()
	var forage_units: Dictionary = _dict(state.get("forageUnits", {}))
	for raw_row: Variant in rows:
		if not (raw_row is Dictionary):
			continue
		var row: Dictionary = raw_row
		for unit: Dictionary in _stack(state, actor, str(row.get("hex", ""))):
			var unit_id := str(unit.get("id", ""))
			var out := _array(row.get("trace", [])).is_empty() and str(row.get("decision", "")) != "fed" \
				and not forage_units.has(unit_id)
			var updated: Dictionary = unit.duplicate(true)
			updated["outOfSupply"] = out
			patch.unitUpserts[unit_id] = updated
	return Result.success({"patch": patch})


static func _roll(context: Dictionary, row: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var draw := Rng.roll_2d6(_dict(state.get("rng", {})))
	if not draw.ok:
		return draw
	var dice: Array = _array(draw.value.get("value", {}).get("faces", []))
	var loss := Attrition.loss(int(row.get("steps", 0)), clampi(int(row.get("rating", 0)), 0, 5), dice)
	if loss < 0:
		return Result.failure(_code(context, "attrition"), "无法计算断补损耗")
	var patch := Support.base_patch()
	patch.stateSets["rng"] = draw.value.rng
	var hex := str(row.get("hex", ""))
	if loss == 0:
		var decisions: Dictionary = _dict(state.get("supplyDecisions", {})).duplicate(true)
		decisions[hex] = "cut"
		patch.stateSets["supplyDecisions"] = decisions
	else:
		patch.stateSets["pending"] = {"kind": "attrition", "hex": hex, "dice": dice,
			"losses": loss, "units": _array(row.get("unitIds", [])).duplicate()}
	patch.logs = ["%s · 断补骰 %s · %d 步损" % [hex, str(dice), loss]]
	return Result.success({"patch": patch, "dice": dice, "loss": loss})


static func _stack(state: Dictionary, actor: String, hex: String) -> Array:
	var result: Array = []
	for raw_unit: Variant in _dict(state.get("units", {})).values():
		if not (raw_unit is Dictionary):
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("hex", "")) == hex and str(unit.get("side", "")) == actor and unit.get("combat", false):
			result.append(unit)
	return result


static func _is_hq(context: Dictionary, unit: Dictionary, actor: String) -> bool:
	if str(unit.get("side", "")) != actor or str(unit.get("hex", "")) == "":
		return false
	return Support.definition_of(context, unit).has("throwRange")


static func _pending_empty(state: Dictionary) -> bool:
	var pending: Variant = state.get("pending", {})
	return pending is Dictionary and (pending as Dictionary).is_empty()


static func _actor(context: Dictionary) -> String:
	return str(context.get("actor", ""))


static func _network(context: Dictionary, side: String) -> Variant:
	var cb := _callable(context, "networkFor")
	if not cb.is_valid():
		return null
	return cb.call(side)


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