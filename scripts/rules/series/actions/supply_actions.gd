extends RefCounted

## L1 通规动作：补给阶段断补追溯、吃缓存、断补处置与损耗分配（OCS v4.3 §12）。
## 只读 context.state；补给网络、单位战斗值、付款来源与补给源由 context 回调提供。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Attrition := preload("res://scripts/rules/series/attrition.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const InternalStocks := preload("res://scripts/rules/series/internal_stocks.gd")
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
	patch.stateSets = {"supplyDecisions": {}, "forageUnits": {}, "foragedHqs": {},
		"supplyRecoveryDone": recovery_duties(context).is_empty(), "supplyRecovery": {},
		"supplyFedUnits": {}, "supplyFedReBySource": {}}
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
		if network.has_trace(str(unit.get("hex", "")), "wheel", unit):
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
	if not _recovery_settled(context):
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
		if not network.in_throw_range(hq_id, str(hq.get("hex", "")), hq):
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
					and network.in_throw_range(hq_id, str(unit.get("hex", "")), unit):
				covered.append(unit_id)
		choices.append({"hqId": hq_id, "name": str(hq.get("name", hq_id)),
			"hex": str(hq.get("hex", "")), "unitIds": covered})
	return choices


static func plan_forage(context: Dictionary, hq_id: String) -> Dictionary:
	if str(Support.state_of(context).get("phase", "")) == PhaseOrder.SUPPLY and not _recovery_settled(context):
		return Result.failure(_code(context, "supply-recovery"), "须先结算部队储备恢复（12.10e）")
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


## §12.10e：需要恢复内部储备的部队（仅执行方战斗单位，Low / Exhausted）。
static func recovery_duties(context: Dictionary) -> Array:
	var state := Support.state_of(context)
	var actor := _actor(context)
	var rows: Array = []
	if str(state.get("phase", "")) != PhaseOrder.SUPPLY:
		return rows
	var sources_cb := _callable(context, "paymentSources")
	for raw_unit: Variant in _dict(state.get("units", {})).values():
		if not (raw_unit is Dictionary):
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) != actor or not bool(unit.get("combat", false)) \
				or str(unit.get("hex", "")) == "" or int(unit.get("steps", 0)) <= 0:
			continue
		var levels := InternalStocks.missing_levels(unit.get("internalStocks", ""))
		if levels <= 0:
			continue
		var marker := "exhausted" if levels == 2 else "low"
		var re := _unit_current_re(unit)
		var multi := _multi_step(unit)
		var sources: Array = []
		if sources_cb.is_valid():
			var found: Variant = sources_cb.call(unit, 1)
			if found is Array:
				sources = (found as Array).duplicate(true)
		rows.append({"unitId": str(unit.get("id", "")), "name": str(unit.get("name", unit.get("id", ""))),
			"hex": str(unit.get("hex", "")), "level": marker, "currentRe": re, "multiStep": multi,
			"lowCost": InternalStocks.recovery_cost("low", re, multi),
			"fullCost": InternalStocks.recovery_cost(marker, re, multi),
			"canDraw": not sources.is_empty(), "sources": sources})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a.hex) != str(b.hex):
			return str(a.hex) < str(b.hex)
		return str(a.unitId) < str(b.unitId))
	return rows


## §12.10e：整批结算内部储备恢复。恢复优先于吃图上补给（12.10e-A）；
## 不足全额时耗尽现有全部 T，能升则升 / Exhausted 够 Low 先降 Low，其余记 unmet。
static func plan_recovery(context: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	if str(state.get("phase", "")) != PhaseOrder.SUPPLY or not _pending_empty(state):
		return Result.failure(_code(context, "supply-phase"), "当前不能结算储备恢复")
	if bool(state.get("supplyRecoveryDone", false)):
		return Result.failure(_code(context, "supply-recovery-done"), "本阶段已结算部队储备恢复")
	var duties := recovery_duties(context)
	if duties.is_empty():
		return Result.failure(_code(context, "supply-recovery-none"), "没有需要恢复内部储备的战斗单位")
	var pool_ids: Array = []
	var seen: Dictionary = {}
	for raw_duty: Variant in duties:
		for raw_source: Variant in _array((raw_duty as Dictionary).get("sources", [])):
			if raw_source is Dictionary:
				var sid := str((raw_source as Dictionary).get("id", ""))
				if sid != "" and not seen.has(sid):
					seen[sid] = true
					pool_ids.append(sid)
	pool_ids.sort()
	var pool := 0
	for raw_id: Variant in pool_ids:
		pool += _source_tokens(state, str(raw_id))
	var rows: Array = []
	for raw_duty: Variant in duties:
		var duty: Dictionary = raw_duty
		rows.append({"id": str(duty.unitId), "marker": str(duty.level), "currentRe": float(duty.currentRe),
			"multiStep": bool(duty.multiStep), "canDraw": bool(duty.canDraw)})
	var planned := InternalStocks.plan_recovery(rows, pool)
	var ledger: Dictionary = {}
	var recoveries: Array = []
	var unmet: Array = []
	var applied := 0
	for raw_rec: Variant in _array(planned.get("recoveries", [])):
		var rec: Dictionary = raw_rec
		var duty: Dictionary = {}
		for raw_duty: Variant in duties:
			if str((raw_duty as Dictionary).unitId) == str(rec.id):
				duty = raw_duty
				break
		var cost := int(rec.get("costT", 0))
		var preferred: Array = []
		for raw_source: Variant in _array(duty.get("sources", [])):
			if raw_source is Dictionary:
				preferred.append(str((raw_source as Dictionary).get("id", "")))
		var snapshot := ledger.duplicate(true)
		var paid_from := _pay_from_pool(state, ledger, preferred, pool_ids, cost)
		if paid_from == "" and cost > 0:
			ledger = snapshot
		if paid_from == "" and cost > 0:
			unmet.append({"unitId": str(rec.id), "level": str(rec.get("from", "")), "needT": 0})
			continue
		recoveries.append({"unitId": str(rec.id), "from": str(rec.get("from", "")),
			"to": str(rec.get("to", "")), "costT": cost, "source": paid_from})
		applied += cost
	for raw_u: Variant in _array(planned.get("unmet", [])):
		var row: Dictionary = raw_u
		var uid := str(row.get("id", row.get("unitId", "")))
		if uid == "" or _has_unit_row(unmet, uid):
			continue
		var need := 0
		for raw_duty: Variant in duties:
			if str((raw_duty as Dictionary).unitId) == uid:
				need = int((raw_duty as Dictionary).fullCost)
				break
		unmet.append({"unitId": uid, "level": str(row.get("marker", row.get("level", ""))),
			"needT": need})
	## 不足全额且有可恢复单位：耗尽现有全部 T，余下记浪费（12.10e）。
	var wasted := 0
	var waste_left := int(planned.get("wastedT", 0))
	for raw_id: Variant in pool_ids:
		if waste_left <= 0:
			break
		var sid := str(raw_id)
		var avail := _source_tokens(state, sid) - int(ledger.get(sid, 0))
		var take := mini(avail, waste_left)
		if take > 0:
			ledger[sid] = int(ledger.get(sid, 0)) + take
			waste_left -= take
			wasted += take
	## 落盘：补给来源扣 T 与单位储备档位。
	var patch := Support.base_patch()
	var units: Dictionary = _dict(state.get("units", {}))
	var dumps: Dictionary = _dict(state.get("dumps", {}))
	var touched_units: Dictionary = {}
	var touched_dumps: Dictionary = {}
	for raw_sid: Variant in ledger:
		var sid := str(raw_sid)
		var amount := int(ledger[raw_sid])
		if amount <= 0:
			continue
		if dumps.has(sid):
			var dump: Dictionary = _dict(dumps[sid]).duplicate(true)
			dump["tokens"] = int(dump.get("tokens", 0)) - amount
			(patch.dumpUpserts as Dictionary)[sid] = dump
			touched_dumps[sid] = true
		elif units.has(sid):
			var carrier: Dictionary = _dict(units[sid]).duplicate(true)
			carrier["cargo"] = int(carrier.get("cargo", 0)) - amount
			(patch.unitUpserts as Dictionary)[sid] = carrier
			touched_units[sid] = true
	for raw_rec: Variant in recoveries:
		var rec: Dictionary = raw_rec
		var id := str(rec.unitId)
		var unit: Dictionary = _dict(units.get(id, {})).duplicate(true)
		if unit.is_empty():
			continue
		if str(rec.to) == "ready":
			unit.erase("internalStocks")
		else:
			unit["internalStocks"] = str(rec.to)
		(patch.unitUpserts as Dictionary)[id] = unit
		touched_units[id] = true
	patch.stateSets = {"supplyRecoveryDone": true,
		"supplyRecovery": {"spentT": applied, "wastedT": wasted, "recoveries": recoveries,
			"unmet": unmet}}
	if applied > 0 or wasted > 0 or not recoveries.is_empty():
		(patch.logs as Array).append("补给阶段 · 储备恢复：%d 个单位，耗 %dT，浪费 %dT" % [
			recoveries.size(), applied, wasted])
	return Result.success({"patch": patch, "spentT": applied, "wastedT": wasted,
		"recoveries": recoveries, "unmet": unmet})


## §12：逐单位补给评估（inSupply / canEatOffTheMap / outOfSupply）。
static func assess(context: Dictionary) -> Array:
	var state := Support.state_of(context)
	var actor := _actor(context)
	var rows: Array = []
	var network: Variant = _network(context, actor)
	if network == null:
		return rows
	var decisions: Dictionary = _dict(state.get("supplyDecisions", {}))
	var forage_units: Dictionary = _dict(state.get("forageUnits", {}))
	var fed_units: Dictionary = _dict(state.get("supplyFedUnits", {}))
	var sources_cb := _callable(context, "paymentSources")
	var always_cb := _callable(context, "alwaysInTrace")
	for raw_unit: Variant in _dict(state.get("units", {})).values():
		if not (raw_unit is Dictionary):
			continue
		var unit: Dictionary = raw_unit
		var hex := str(unit.get("hex", ""))
		if str(unit.get("side", "")) != actor or not bool(unit.get("combat", false)) \
				or hex == "" or int(unit.get("steps", 0)) <= 0:
			continue
		var id := str(unit.get("id", ""))
		var trace: Array = network.trace(hex, "wheel", unit)
		var source_ids: Array = []
		if sources_cb.is_valid():
			var found: Variant = sources_cb.call(unit, 1)
			if found is Array:
				for item: Variant in found:
					if item is Dictionary:
						source_ids.append(str((item as Dictionary).get("id", "")))
		var fed := forage_units.has(id) or fed_units.has(id) or str(decisions.get(hex, "")) == "fed"
		var always := always_cb.is_valid() and bool(always_cb.call(unit))
		var status := "outOfSupply"
		if not trace.is_empty() or fed or always:
			status = "inSupply"
		elif str(decisions.get(hex, "")) != "cut" and not source_ids.is_empty():
			status = "canEatOffTheMap"
		rows.append({"unitId": id, "name": str(unit.get("name", id)), "hex": hex,
			"re": _unit_current_re(unit), "steps": int(unit.get("steps", 0)),
			"trace": not trace.is_empty() or always, "foraged": forage_units.has(id),
			"fedBy": str(fed_units.get(id, "")), "level": _marker_of(unit.get("internalStocks", "")),
			"sources": source_ids, "status": status})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a.hex) != str(b.hex):
			return str(a.hex) < str(b.hex)
		return str(a.unitId) < str(b.unitId))
	return rows


## §12.6c：同一付款补给站组已供养 fed_re 后，再喂 batch_re 所需的增量 T（不足 1T 的零头累计）。
static func feeding_cost_t(fed_re: float, batch_re: float) -> int:
	var before := int(ceili(maxf(0.0, fed_re) / 2.0))
	var after := int(ceili((maxf(0.0, fed_re) + maxf(0.0, batch_re)) / 2.0))
	return maxi(0, after - before)


## §12.6c：可同时向所选单位供养的补给来源（须对每个单位都可达）。
static func eat_sources(context: Dictionary, unit_ids: Array) -> Array:
	var state := Support.state_of(context)
	var actor := _actor(context)
	var sources_cb := _callable(context, "paymentSources")
	if not sources_cb.is_valid() or unit_ids.is_empty():
		return []
	var units: Array = []
	for raw_id: Variant in unit_ids:
		var unit := Support.unit_by_id(state, str(raw_id))
		if unit.is_empty() or str(unit.get("side", "")) != actor or not bool(unit.get("combat", false)):
			return []
		units.append(unit)
	var first: Variant = sources_cb.call(units[0], 1)
	var common: Array = (first as Array).duplicate(true) if first is Array else []
	for raw_unit: Variant in units.slice(1):
		var other: Variant = sources_cb.call(raw_unit, 1)
		var ids: Array = []
		if other is Array:
			for item: Variant in other:
				if item is Dictionary:
					ids.append(str((item as Dictionary).get("id", "")))
		common = common.filter(func(item: Dictionary) -> bool:
			return ids.has(str(item.get("id", ""))))
	return common


## §12.6c：从指定补给来源组供养所选单位（每 1T 喂 ≤2 RE，同来源组增量向上取整）。
static func plan_eat(context: Dictionary, unit_ids: Array, source: String) -> Dictionary:
	var state := Support.state_of(context)
	var actor := _actor(context)
	if str(state.get("phase", "")) != PhaseOrder.SUPPLY or not _pending_empty(state):
		return Result.failure(_code(context, "supply-phase"), "当前不能吃地图供养")
	if not _recovery_settled(context):
		return Result.failure(_code(context, "supply-recovery"), "须先结算部队储备恢复（12.10e）")
	if unit_ids.is_empty():
		return Result.failure(_code(context, "supply-eat-unit"), "请选择要供养的单位")
	var network: Variant = _network(context, actor)
	var always_cb := _callable(context, "alwaysInTrace")
	var decisions: Dictionary = _dict(state.get("supplyDecisions", {}))
	var forage_units: Dictionary = _dict(state.get("forageUnits", {}))
	var fed_units: Dictionary = _dict(state.get("supplyFedUnits", {})).duplicate(true)
	var batch_re := 0.0
	var hexes: Dictionary = {}
	var resolved: Array = []
	for raw_id: Variant in unit_ids:
		var id := str(raw_id)
		var unit := Support.unit_by_id(state, id)
		if unit.is_empty() or str(unit.get("side", "")) != actor or not bool(unit.get("combat", false)) \
				or str(unit.get("hex", "")) == "" or int(unit.get("steps", 0)) <= 0:
			return Result.failure(_code(context, "supply-eat-unit"), "只能选择在场上且未断损的战斗单位")
		var hex := str(unit.get("hex", ""))
		if str(decisions.get(hex, "")) == "cut" or str(decisions.get(hex, "")) == "fed" \
				or forage_units.has(id) or fed_units.has(id):
			return Result.failure(_code(context, "supply-eat-unit"), "该单位已处理过补给")
		if network != null and not (network.trace(hex, "wheel", unit) as Array).is_empty():
			return Result.failure(_code(context, "supply-eat-trace"), "该单位已有补给线，无须吃地图")
		if always_cb.is_valid() and bool(always_cb.call(unit)):
			return Result.failure(_code(context, "supply-eat-trace"), "该单位已有补给线，无须吃地图")
		batch_re += _unit_current_re(unit)
		hexes[hex] = true
		resolved.append(unit)
	var matched: Dictionary = {}
	for raw_source: Variant in eat_sources(context, unit_ids):
		if raw_source is Dictionary and str((raw_source as Dictionary).get("id", "")) == source:
			matched = raw_source
	if matched.is_empty():
		return Result.failure(_code(context, "supply-source"), "该补给源无法向所选单位供养")
	var fed_map: Dictionary = _dict(state.get("supplyFedReBySource", {})).duplicate(true)
	var fed_re := float(fed_map.get(source, 0.0))
	var cost := feeding_cost_t(fed_re, batch_re)
	var available := _source_tokens(state, source)
	if cost > available:
		return Result.failure(_code(context, "supply-source"), "该补给源剩余 T 不足")
	var patch := Support.base_patch()
	var dumps: Dictionary = _dict(state.get("dumps", {}))
	var units: Dictionary = _dict(state.get("units", {}))
	if dumps.has(source):
		var dump: Dictionary = _dict(dumps[source]).duplicate(true)
		dump["tokens"] = int(dump.get("tokens", 0)) - cost
		(patch.dumpUpserts as Dictionary)[source] = dump
	elif units.has(source):
		var carrier: Dictionary = _dict(units[source]).duplicate(true)
		carrier["cargo"] = int(carrier.get("cargo", 0)) - cost
		(patch.unitUpserts as Dictionary)[source] = carrier
	fed_map[source] = fed_re + batch_re
	for raw_unit: Variant in resolved:
		var unit: Dictionary = raw_unit
		fed_units[str(unit.get("id", ""))] = source
	var next_decisions: Dictionary = decisions.duplicate(true)
	for raw_hex: Variant in hexes:
		var hex := str(raw_hex)
		var all_fed := true
		for raw_unit: Variant in _stack(state, actor, hex):
			var other: Dictionary = raw_unit
			var unit_id := str(other.get("id", ""))
			if fed_units.has(unit_id) or forage_units.has(unit_id):
				continue
			if always_cb.is_valid() and bool(always_cb.call(other)):
				continue
			if network != null and not (network.trace(hex, "wheel", other) as Array).is_empty():
				continue
			all_fed = false
			break
		if all_fed:
			next_decisions[hex] = "fed"
	patch.stateSets = {"supplyFedUnits": fed_units, "supplyFedReBySource": fed_map,
		"supplyDecisions": next_decisions}
	(patch.logs as Array).append("%s · 付 %dT 吃地图供养 %d 单位" % [source, cost, resolved.size()])
	return Result.success({"patch": patch, "costT": cost, "fedRe": batch_re, "unitIds": unit_ids,
		"source": source})


static func groups(context: Dictionary) -> Array:
	var state := Support.state_of(context)
	var actor := _actor(context)
	var rows: Array = trace_rows(context, actor)
	var handled: Dictionary = _dict(state.get("supplyDecisions", {}))
	var covered: Dictionary = _dict(state.get("forageUnits", {}))
	var fed_units: Dictionary = _dict(state.get("supplyFedUnits", {}))
	var fed_map: Dictionary = _dict(state.get("supplyFedReBySource", {}))
	var stats_cb := _callable(context, "unitStats")
	var sources_cb := _callable(context, "paymentSources")
	var always_cb := _callable(context, "alwaysInTrace")
	var network: Variant = _network(context, actor)
	for raw_row: Variant in rows:
		if not (raw_row is Dictionary):
			continue
		var row: Dictionary = raw_row
		var hex := str(row.get("hex", ""))
		row["decision"] = str(handled.get(hex, ""))
		if str(row.decision) != "":
			continue
		var full_stack: Array = _stack(state, actor, hex).filter(
			func(unit: Dictionary) -> bool:
				var uid := str(unit.get("id", ""))
				return not covered.has(uid) and not fed_units.has(uid))
		if full_stack.is_empty():
			row["decision"] = "forage"
			continue
		var stack: Array = []
		var traced_units := 0
		var always_units := 0
		for raw_unit: Variant in full_stack:
			var unit: Dictionary = raw_unit
			var traced := false
			if network != null:
				traced = not (network.trace(hex, "wheel", unit) as Array).is_empty()
			if traced:
				traced_units += 1
				continue
			if always_cb.is_valid() and bool(always_cb.call(unit)):
				always_units += 1
				continue
			stack.append(unit)
		if stack.is_empty():
			if traced_units == 0 and always_units > 0:
				row["trace"] = ["always"]
				row["alwaysInTrace"] = true
			row["needsSupply"] = false
			continue
		var equivalents := 0.0
		var steps := 0
		var rating := 0
		for raw_unit: Variant in stack:
			var unit: Dictionary = raw_unit
			equivalents += _unit_current_re(unit)
			steps += int(unit.get("steps", 0))
			if stats_cb.is_valid():
				var stats: Variant = stats_cb.call(unit)
				if stats is Dictionary:
					rating = maxi(rating, int((stats as Dictionary).get("ar", 0)))
		var cost := maxi(1, ceili(equivalents / 2.0))
		var candidates: Array = []
		if sources_cb.is_valid():
			var first: Variant = sources_cb.call(stack[0], 1)
			candidates = first if first is Array else []
			for unit: Dictionary in stack.slice(1):
				var other: Variant = sources_cb.call(unit, 1)
				var ids: Array = []
				if other is Array:
					for item: Variant in other:
						if item is Dictionary:
							ids.append(str((item as Dictionary).get("id", "")))
				candidates = candidates.filter(func(item: Dictionary) -> bool: return ids.has(str(item.get("id", ""))))
		var affordable: Array = []
		for raw_payment: Variant in candidates:
			if not (raw_payment is Dictionary):
				continue
			var payment: Dictionary = (raw_payment as Dictionary).duplicate(true)
			var pay_cost := feeding_cost_t(float(fed_map.get(str(payment.get("id", "")), 0.0)), equivalents)
			if _source_tokens(state, str(payment.get("id", ""))) < pay_cost:
				continue
			payment["cost"] = pay_cost
			affordable.append(payment)
		row.merge({"cost": cost, "equivalents": equivalents, "payments": affordable, "steps": steps,
			"rating": rating,
			"unitIds": stack.map(func(unit: Dictionary) -> String: return str(unit.get("id", "")))}, true)
	return rows


static func plan_choose(context: Dictionary, hex: String, source: String) -> Dictionary:
	var state := Support.state_of(context)
	if str(state.get("phase", "")) != PhaseOrder.SUPPLY or not _pending_empty(state):
		return Result.failure(_code(context, "supply-phase"), "当前不能处理断补堆叠")
	if not _recovery_settled(context):
		return Result.failure(_code(context, "supply-recovery"), "须先结算部队储备恢复（12.10e）")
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
			var equivalents := float(row.get("equivalents", 0.0))
			var fed_map: Dictionary = _dict(state.get("supplyFedReBySource", {})).duplicate(true)
			var pay_cost := feeding_cost_t(float(fed_map.get(source, 0.0)), equivalents)
			if pay_cost > _source_tokens(state, source):
				return Result.failure(_code(context, "supply-source"), "该补给源剩余 T 不足")
			var patch := Support.base_patch()
			var payment_id := str(payment.get("id", ""))
			var dumps: Dictionary = _dict(state.get("dumps", {}))
			if dumps.has(payment_id):
				var dump: Dictionary = _dict(dumps[payment_id]).duplicate(true)
				dump["tokens"] = int(dump.get("tokens", 0)) - pay_cost
				patch.dumpUpserts[payment_id] = dump
			else:
				var unit: Dictionary = _dict(_dict(state.get("units", {})).get(payment_id, {})).duplicate(true)
				unit["cargo"] = int(unit.get("cargo", 0)) - pay_cost
				patch.unitUpserts[payment_id] = unit
			var decisions: Dictionary = _dict(state.get("supplyDecisions", {})).duplicate(true)
			decisions[hex] = "fed"
			var fed_units: Dictionary = _dict(state.get("supplyFedUnits", {})).duplicate(true)
			for raw_id: Variant in _array(row.get("unitIds", [])):
				fed_units[str(raw_id)] = source
			fed_map[source] = float(fed_map.get(source, 0.0)) + equivalents
			patch.stateSets = {"supplyDecisions": decisions, "supplyFedUnits": fed_units,
				"supplyFedReBySource": fed_map}
			patch.logs = ["%s · 付 %dT 供养" % [hex, pay_cost]]
			return Result.success({"patch": patch, "costT": pay_cost})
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
	if str(state.get("phase", "")) == PhaseOrder.SUPPLY and not _recovery_settled(context):
		return Result.failure(_code(context, "supply-recovery"), "须先结算部队储备恢复（12.10e）")
	var rows := groups(context)
	for raw_row: Variant in rows:
		if raw_row is Dictionary and (raw_row as Dictionary).has("unitIds"):
			return Result.failure(_code(context, "supply-pending"),
				"请先处理 %s 的断补堆叠" % str((raw_row as Dictionary).get("hex", "")))
	var patch := Support.base_patch()
	var network: Variant = _network(context, actor)
	var always_cb := _callable(context, "alwaysInTrace")
	var forage_units: Dictionary = _dict(state.get("forageUnits", {}))
	var fed_units: Dictionary = _dict(state.get("supplyFedUnits", {}))
	for raw_row: Variant in rows:
		if not (raw_row is Dictionary):
			continue
		var row: Dictionary = raw_row
		var hex := str(row.get("hex", ""))
		var decision := str(row.get("decision", ""))
		var row_always := _array(row.get("trace", [])).has("always")
		for raw_unit: Variant in _stack(state, actor, hex):
			var unit: Dictionary = raw_unit
			var unit_id := str(unit.get("id", ""))
			var traced := row_always or bool(row.get("alwaysInTrace", false))
			if not traced and always_cb.is_valid() and bool(always_cb.call(unit)):
				traced = true
			if not traced and network != null:
				traced = not (network.trace(hex, "wheel", unit) as Array).is_empty()
			var out := not traced and decision != "fed" \
				and not forage_units.has(unit_id) and not fed_units.has(unit_id)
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


static func _unit_current_re(unit: Dictionary) -> float:
	return maxf(0.0, float(unit.get("printedRe", 0.0)) - float(unit.get("stepsLost", 0)))


static func _multi_step(unit: Dictionary) -> bool:
	return int(unit.get("printedSteps", unit.get("steps", 1))) > 1


static func _marker_of(marker: Variant) -> String:
	match InternalStocks.missing_levels(marker):
		1: return "low"
		2: return "exhausted"
		_: return "ready"


static func _recovery_settled(context: Dictionary) -> bool:
	var state := Support.state_of(context)
	if bool(state.get("supplyRecoveryDone", false)):
		return true
	return recovery_duties(context).is_empty()


static func source_tokens(state: Dictionary, source: String) -> int:
	var dumps: Dictionary = _dict(state.get("dumps", {}))
	if dumps.has(source):
		return int(_dict(dumps[source]).get("tokens", 0))
	var units: Dictionary = _dict(state.get("units", {}))
	if units.has(source):
		return int(_dict(units[source]).get("cargo", 0))
	return 0


static func _source_tokens(state: Dictionary, source: String) -> int:
	return source_tokens(state, source)


## 按来源顺序从可用池扣 cost（先在首选来源找单源足额的，否则跨源拆分）；返回主付款来源 id，失败返回 ""。
static func _pay_from_pool(state: Dictionary, ledger: Dictionary, preferred: Array,
		pool_ids: Array, cost: int) -> String:
	if cost <= 0:
		return str(preferred[0]) if not preferred.is_empty() else (str(pool_ids[0]) if not pool_ids.is_empty() else "—")
	for raw_id: Variant in preferred:
		var sid := str(raw_id)
		if _source_tokens(state, sid) - int(ledger.get(sid, 0)) >= cost:
			ledger[sid] = int(ledger.get(sid, 0)) + cost
			return sid
	var remaining := cost
	var used: Array = []
	for raw_id: Variant in preferred:
		if remaining <= 0:
			break
		var sid := str(raw_id)
		var avail := _source_tokens(state, sid) - int(ledger.get(sid, 0))
		if avail <= 0:
			continue
		var take := mini(avail, remaining)
		ledger[sid] = int(ledger.get(sid, 0)) + take
		used.append(sid)
		remaining -= take
	for raw_id: Variant in pool_ids:
		if remaining <= 0:
			break
		var sid := str(raw_id)
		if used.has(sid):
			continue
		var avail := _source_tokens(state, sid) - int(ledger.get(sid, 0))
		if avail <= 0:
			continue
		var take := mini(avail, remaining)
		ledger[sid] = int(ledger.get(sid, 0)) + take
		used.append(sid)
		remaining -= take
	if remaining > 0:
		return ""
	return str(used[0]) if not used.is_empty() else ""


static func _has_unit_row(rows: Array, unit_id: String) -> bool:
	for raw: Variant in rows:
		if raw is Dictionary and str((raw as Dictionary).get("unitId", "")) == unit_id:
			return true
	return false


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