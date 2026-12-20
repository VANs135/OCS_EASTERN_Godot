extends RefCounted

## L1 通规动作：地面炮击（OCS v4.3 §10.0–§10.1b；结果码按 §10.0a 解析）。
## 只读 context.state；轰炸表、炮兵堆叠专规拒绝与补给来源由 context 注入。
## 执行在 state.duplicate(true) 工作副本上完成，以 patch 返回扣款、掷骰、步损、DG 与占额。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")

const BARRAGE_PHASES := [Phase.REACTION, Phase.COMBAT, Phase.EXPLOITATION]


static func hex_key(state: Dictionary, target: String) -> String:
	return "%d:%s:%s:%s" % [int(state.get("turn", 1)), str(state.get("phasing", "")),
		str(state.get("phase", "")), target]


static func preview(context: Dictionary, unit_ids: Array, target: String) -> Dictionary:
	var state := Support.state_of(context)
	var pending: Variant = state.get("pending", {})
	if not (pending is Dictionary and (pending as Dictionary).is_empty()) or str(state.get("outcome", "")) != "":
		return Result.failure(_code(context, "barrage-window"), "先完成当前结算")
	if not (str(state.get("phase", "")) in BARRAGE_PHASES):
		return Result.failure(_code(context, "barrage-window"), "当前阶段不可炮击")
	if unit_ids.is_empty() or not Support.area_has(context, target):
		return Result.failure(_code(context, "barrage-target"), "请选择本方炮兵与目标格")
	if _dict(state.get("barraged", {})).has(hex_key(state, target)):
		return Result.failure(_code(context, "barrage-hex"), "本阶段该格已轰炸")
	var side := str(context.get("actor", state.get("phasing", "")))
	var strength := 0.0
	var artillery_hexes: Array = []
	for raw_id: Variant in unit_ids:
		var id := str(raw_id)
		var unit: Dictionary = Support.unit_by_id(state, id)
		if unit.is_empty() or str(unit.get("side", "")) != side or unit.get("combat", false) != true \
				or str(unit.get("hex", "")) == "":
			return Result.failure(_code(context, "barrage-battery"), "只能选择本方战斗单位炮兵")
		if _dict(state.get("spent", {})).has(id):
			return Result.failure(_code(context, "barrage-spent"), "该炮兵本阶段已行动")
		artillery_hexes.append(str(unit.get("hex", "")))
		var stats := _unit_stats(context, unit)
		var distance := int(Support.distance_between(context, str(unit.get("hex", "")), target))
		if distance < 0 or distance > int(stats.get("range", 0)):
			return Result.failure(_code(context, "barrage-range"), "%s 超出射程" % str(unit.get("name", id)))
		strength += float(stats.get("barrage", 0))
	var enemies := _enemy_units(state, side, target)
	if enemies.is_empty():
		return Result.failure(_code(context, "barrage-target"), "目标格没有敌方战斗单位")
	var stack_cb := _callable(context, "barrageStackRefusal")
	if stack_cb.is_valid():
		var refusal: Variant = stack_cb.call({"side": side, "artilleryHexes": artillery_hexes})
		if refusal != null:
			var row: Dictionary = _dict(refusal)
			return Result.failure(str(row.get("code", _code(context, "barrage-battery"))),
				str(row.get("message", "炮兵堆叠不合法")))
	if strength < 1.0:
		return Result.failure(_code(context, "barrage-strength"), "轰炸值不足 1")
	var table := _barrage_table(context)
	var initial_column := BarrageResolution.match_row_index(_array(table.get("columns", [])), int(roundi(strength)))
	if table.is_empty() or initial_column < 0:
		return Result.failure(_code(context, "barrage-table"), "轰炸表缺少对应列")
	var density_entries: Array = []
	for unit: Dictionary in enemies:
		density_entries.append({
			"re": maxf(0.0, float(unit.get("printedRe", 0.0)) - float(unit.get("stepsLost", 0))),
			"formation": str(unit.get("formation", "")),
			"multiStep": int(unit.get("printedSteps", 1)) > 1,
		})
	var density := BarrageResolution.density(density_entries)
	var has_spotter := _has_spotter(context, side, target)
	var strategic_target := enemies.any(func(unit: Dictionary) -> bool: return Modes.is_strategic(unit))
	var cell: Dictionary = _dict(_dict(context.get("board", {})).get("cells", {})).get(target, {})
	var hedgehog := 0
	var fort_cb := _callable(context, "fortLevel")
	if fort_cb.is_valid():
		hedgehog = int(fort_cb.call(target))
	var shifts := BarrageResolution.shifts({
		"density": density, "terrain": str(cell.get("terrain", "Open")),
		"hedgehog": hedgehog, "spotter": has_spotter, "strategicTarget": strategic_target})
	var column := clampi(initial_column + BarrageResolution.shift_sum(shifts), 0,
		_array(table.get("columns", [])).size() - 1)
	var costs: Array = _array(table.get("cost", []))
	var cost := int(costs[initial_column]) if initial_column < costs.size() else 0
	var firing: Dictionary = Support.unit_by_id(state, str(unit_ids[0]))
	var sources := _payment_sources(context, firing, cost).filter(
		func(entry: Variant) -> bool: return entry is Dictionary and str(entry.get("side", side)) == side)
	return Result.success({
		"target": target, "batteries": unit_ids.duplicate(), "strength": strength,
		"initialColumn": initial_column, "column": column, "density": density,
		"shifts": shifts, "shiftSum": BarrageResolution.shift_sum(shifts),
		"cost": cost, "sources": sources, "hasSpotter": has_spotter,
		"strategicTarget": strategic_target})


static func fire(context: Dictionary, unit_ids: Array, target: String, source_id := "") -> Dictionary:
	var state := Support.state_of(context)
	var planned := preview(context, unit_ids, target)
	if not planned.ok:
		return planned
	var plan: Dictionary = planned.value
	var side := str(context.get("actor", state.get("phasing", "")))
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	var paid := pay_work(context, work, int(plan.get("cost", 0)), target, str(unit_ids[0]), source_id, touched)
	if not paid.ok:
		return paid
	var table := _barrage_table(context)
	var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 2)
	if not rolled.ok:
		return Result.failure(_code(context, "barrage-dice"), "无法掷骰")
	var dice: Array = _array(_dict(rolled.value.get("value", {})).get("faces", []))
	work["rng"] = rolled.value.get("rng", work.get("rng", {}))
	if dice.size() < 2:
		return Result.failure(_code(context, "barrage-dice"), "无法掷骰")
	var column := int(plan.get("column", 0))
	var grid: Array = _array(table.get("grid", []))
	var row_index := int(dice[0]) + int(dice[1]) - 2
	if row_index < 0 or row_index >= grid.size() or column < 0 or column >= _array(grid[row_index]).size():
		return Result.failure(_code(context, "barrage-table"), "轰炸表缺少对应结果")
	var outcome := str(_array(grid[row_index])[column])
	var hedgehog := 0
	var fort_cb := _callable(context, "fortLevel")
	if fort_cb.is_valid():
		hedgehog = int(fort_cb.call(target))
	var applied := apply_code_to_work(work, outcome, target, Phase.other_side(side), "artillery",
		hedgehog, bool(plan.get("hasSpotter", true)), touched)
	if not applied.ok:
		return applied
	var report: Dictionary = applied.value
	report["strength"] = plan.get("strength", 0.0)
	report["initialColumn"] = plan.get("initialColumn", 0)
	report["column"] = column
	report["shifts"] = plan.get("shifts", {})
	report["hasSpotter"] = plan.get("hasSpotter", true)
	report["dice"] = dice
	report["cost"] = plan.get("cost", 0)
	report["source"] = paid.value
	var barraged: Dictionary = _dict(work.get("barraged", {})).duplicate(true)
	barraged[hex_key(state, target)] = true
	work["barraged"] = barraged
	var spent: Dictionary = _dict(work.get("spent", {})).duplicate(true)
	for raw_id: Variant in unit_ids:
		spent[str(raw_id)] = true
	work["spent"] = spent
	var patch := Support.patch_from_work(state, work, touched, ["rng", "barraged", "spent", "deadPile"])
	patch.logs = ["炮击 %s：%s（%s）" % [target, outcome, str(dice)]]
	return Result.success({"patch": patch, "report": report})


## 把轰炸表结果码落到工作副本：半骰取整、逐战斗单位减步、消灭入 deadPile、DG 覆盖全格。
static func apply_code(context: Dictionary, code: String, target: String, enemy: String,
		kind := "artillery", hedgehog_level := 0, has_spotter := true) -> Dictionary:
	var state := Support.state_of(context)
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	var applied := apply_code_to_work(work, code, target, enemy, kind, hedgehog_level,
		has_spotter, touched)
	if not applied.ok:
		return applied
	var patch := Support.patch_from_work(state, work, touched, ["rng", "deadPile"])
	return Result.success({"patch": patch, "report": applied.value})


## 把轰炸表结果码落到工作副本：半骰取整、逐战斗单位减步、消灭入 deadPile、DG 覆盖全格。
## 供炮击与空军轰炸共用；touched 收集被改动的单位 id。
static func apply_code_to_work(work: Dictionary, code: String, target: String,
		enemy: String, kind: String, hedgehog_level: int, has_spotter: bool,
		touched: Dictionary) -> Dictionary:
	var facts := {"kind": kind, "hedgehogLevel": hedgehog_level, "hasSpotter": has_spotter}
	var parsed := BarrageResolution.outcome_code(code, facts)
	if parsed.ok and bool(parsed.value.needsHalfDie):
		var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 1)
		if rolled.ok:
			work["rng"] = rolled.value.get("rng", work.get("rng", {}))
		var faces: Array = _array(_dict(_dict(rolled.value).get("value", {})).get("faces", []))
		facts["halfDie"] = int(faces[0]) if rolled.ok and not faces.is_empty() else 1
		parsed = BarrageResolution.outcome_code(code, facts)
	if not parsed.ok:
		return parsed
	var outcome: Dictionary = parsed.value
	var report: Dictionary = {"code": code, "stepLosses": 0, "dg": false, "destroyed": [], "outcome": outcome}
	var remaining := int(outcome.get("stepLosses", 0))
	if remaining > 0:
		var ids: Array = Support.units_at(work, target).filter(func(unit: Dictionary) -> bool:
			return str(unit.get("side", "")) == enemy and bool(unit.get("combat", false))).map(
			func(unit: Dictionary) -> String: return str(unit.get("id", "")))
		while remaining > 0:
			var took := false
			for id: String in ids:
				if remaining <= 0:
					break
				var units: Dictionary = _dict(work.get("units", {}))
				if not units.has(id):
					continue
				var victim: Dictionary = units[id]
				var current := int(victim.get("steps", 0))
				if current <= 0:
					continue
				victim["steps"] = current - 1
				victim["stepsLost"] = int(victim.get("stepsLost", 0)) + 1
				remaining -= 1
				report["stepLosses"] = int(report.get("stepLosses", 0)) + 1
				took = true
				touched[id] = true
				if int(victim.get("steps", 0)) <= 0:
					victim["destroyedByEnemy"] = true
					units.erase(id)
					var dead: Array = _array(work.get("deadPile", []))
					dead.append(victim.duplicate(true))
					work["deadPile"] = dead
					(report.destroyed as Array).append(id)
				else:
					victim["reduced"] = true
			if not took:
				break
	# 通规 5.10a：DG 落到该格全部敌方战斗单位，而不是只记一个格级标记。
	if bool(outcome.get("dg", false)):
		var units_map: Variant = work.get("units", {})
		if units_map is Dictionary:
			Modes.disorganize_hex(units_map, target, enemy)
			report["dg"] = true
			for unit: Dictionary in Support.units_at(work, target):
				if str(unit.get("side", "")) == enemy and bool(unit.get("combat", false)):
					touched[str(unit.get("id", ""))] = true
	return Result.success(report)


static func pay_work(context: Dictionary, work: Dictionary, cost: int, target_hex: String,
		firing_unit_id: String, source_id: String, touched: Dictionary) -> Dictionary:
	if cost <= 0:
		return Result.success("")
	var actor_side := str(context.get("actor", work.get("phasing", "")))
	var payer := {"id": "", "hex": target_hex, "side": actor_side, "formation": ""}
	var units: Dictionary = _dict(work.get("units", {}))
	if firing_unit_id != "" and units.has(firing_unit_id) and units[firing_unit_id] is Dictionary:
		payer = units[firing_unit_id]
	var sources := _payment_sources(context, payer, cost).filter(
		func(entry: Variant) -> bool: return entry is Dictionary and str(entry.get("side", actor_side)) == actor_side)
	if sources.is_empty():
		return Result.failure(_code(context, "barrage-supply"), "没有可支付轰炸费用的补给来源")
	var chosen := ""
	if source_id != "":
		for entry: Dictionary in sources:
			if str(entry.get("id", "")) == source_id:
				chosen = source_id
				break
		if chosen == "":
			return Result.failure(_code(context, "barrage-supply"), "所选来源无法支付本次轰炸")
	else:
		chosen = str(sources[0].get("id", ""))
	var dumps: Dictionary = _dict(work.get("dumps", {}))
	if dumps.has(chosen) and dumps[chosen] is Dictionary:
		var dump: Dictionary = dumps[chosen]
		dump["tokens"] = int(dump.get("tokens", 0)) - cost
	else:
		var source_unit: Dictionary = units.get(chosen, {})
		if source_unit.is_empty():
			return Result.failure(_code(context, "barrage-supply"), "所选来源无法支付本次轰炸")
		source_unit["cargo"] = int(source_unit.get("cargo", 0)) - cost
		touched[chosen] = true
	return Result.success(chosen)


static func _has_spotter(context: Dictionary, side: String, target: String) -> bool:
	var state := Support.state_of(context)
	for raw_neighbor: Variant in Support.neighbors_of(context, target):
		for unit: Dictionary in Support.units_at(state, str(raw_neighbor)):
			if str(unit.get("side", "")) == side and unit.get("combat", false) == true \
					and str(unit.get("hex", "")) != "":
				return true
	return false


static func _enemy_units(state: Dictionary, side: String, target: String) -> Array:
	return Support.units_at(state, target).filter(func(unit: Dictionary) -> bool:
		return str(unit.get("side", "")) != side and unit.get("combat", false) == true)


static func _unit_stats(context: Dictionary, unit: Dictionary) -> Dictionary:
	var cb := _callable(context, "unitStats")
	if cb.is_valid():
		var stats: Variant = cb.call(unit)
		if stats is Dictionary:
			return stats
	return {}


static func _barrage_table(context: Dictionary) -> Dictionary:
	var cb := _callable(context, "barrageTable")
	if not cb.is_valid():
		return {}
	var table: Variant = cb.call("barrage")
	return table if table is Dictionary else {}


static func _payment_sources(context: Dictionary, unit: Dictionary, amount: int) -> Array:
	var cb := _callable(context, "paymentSources")
	if not cb.is_valid():
		return []
	var rows: Variant = cb.call(unit, amount, "barrage")
	return rows if rows is Array else []


static func _callable(context: Dictionary, key: String) -> Callable:
	var value: Variant = context.get(key, null)
	if value is Callable and (value as Callable).is_valid():
		return value
	return Callable()


static func _code(context: Dictionary, key: String) -> String:
	return "%s:%s" % [str(context.get("errorNamespace", "series")), key]


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []