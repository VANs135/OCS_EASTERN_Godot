extends RefCounted

## L1 通规动作：地面炮击（OCS v4.3 §10.0–§10.1b；结果码按 §10.0a，设施表按 §10.0c）。
## 只读 context.state；轰炸表、炮兵堆叠专规拒绝与补给来源由 context 注入。
## 执行在 state.duplicate(true) 工作副本上完成，以 patch 返回扣款、掷骰、步损、DG、设施与占额。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")

const BARRAGE_PHASES := [Phase.REACTION, Phase.COMBAT, Phase.EXPLOITATION]
const TARGET_COMBAT := "combat-units"
const TARGET_AIRBASE := "airbase"
const TARGET_PORT := "port"
const TARGET_TRAINBUSTING := "trainbusting"
const SHELLS_T_PER_MARKER := 2


static func hex_key(state: Dictionary, target: String) -> String:
	return "%d:%s:%s:%s" % [int(state.get("turn", 1)), str(state.get("phasing", "")),
		str(state.get("phase", "")), target]


## options：targetKind（combat-units/airbase/port/trainbusting）、batteries（逐炮兵发射计划
## {id, firingRe, firingFactors}）、artilleryFactors（HR-7 开关，也可由 context.artilleryFactors 注入）。
static func preview(context: Dictionary, unit_ids: Array, target: String, options: Dictionary = {}) -> Dictionary:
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
	var target_kind := str(options.get("targetKind", TARGET_COMBAT))
	if not (target_kind in [TARGET_COMBAT, TARGET_AIRBASE, TARGET_PORT, TARGET_TRAINBUSTING]):
		return Result.failure(_code(context, "barrage-target"), "未知轰炸目标类别")
	var battery_plan := _battery_plan(context, unit_ids, target, side, options)
	if not battery_plan.ok:
		return battery_plan
	var strength := float(battery_plan.value.get("strength", 0.0))
	if strength < 1.0:
		return Result.failure(_code(context, "barrage-strength"), "轰炸值不足 1")
	var facility := target_kind != TARGET_COMBAT
	if facility:
		var facility_error := _facility_target_error(context, state, side, target, target_kind)
		if facility_error != "":
			return Result.failure(_code(context, "barrage-target"), facility_error)
		var ftable := _facility_table(context)
		if ftable.is_empty():
			return Result.failure(_code(context, "barrage-table"), "缺少设施轰炸表")
		var fcol := BarrageResolution.match_row_index(_array(ftable.get("columns", [])), int(roundi(strength)))
		if fcol < 0:
			return Result.failure(_code(context, "barrage-table"), "设施轰炸表缺少对应列")
		var fcosts: Array = _array(ftable.get("cost", []))
		var fcost := int(fcosts[fcol]) if fcol < fcosts.size() else 0
		var fcost_adj := _adjust_cost(context, side, target_kind, fcost, target)
		var fcost_final := int(fcost_adj.cost)
		var sources := _common_sources(context, state, unit_ids, fcost_final, side)
		return Result.success({
			"target": target, "targetKind": target_kind, "batteries": unit_ids.duplicate(),
			"batteryPlan": battery_plan.value.get("batteries", []), "strength": strength,
			"initialColumn": fcol, "column": fcol, "density": 0.0, "shifts": {},
			"shiftSum": 0, "cost": fcost_final, "baseCost": fcost,
			"costDiscount": fcost - fcost_final, "sources": sources, "hasSpotter": false,
			"strategicTarget": false, "facility": true,
			"airbase": _enemy_airbase(state, side, target).duplicate(true) if target_kind == TARGET_AIRBASE else {}})
	var enemies := _enemy_units(state, side, target)
	if enemies.is_empty():
		return Result.failure(_code(context, "barrage-target"), "目标格没有敌方战斗单位")
	var stack_cb := _callable(context, "barrageStackRefusal")
	if stack_cb.is_valid():
		var refusal: Variant = stack_cb.call({"side": side,
			"artilleryHexes": battery_plan.value.get("artilleryHexes", [])})
		if refusal != null:
			var row: Dictionary = _dict(refusal)
			return Result.failure(str(row.get("code", _code(context, "barrage-battery"))),
				str(row.get("message", "炮兵堆叠不合法")))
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
		"hedgehog": hedgehog, "spotter": has_spotter, "strategicTarget": strategic_target,
		"air": {"shortRange": options.get("shortRange", false) == true}})
	var column := clampi(initial_column + BarrageResolution.shift_sum(shifts), 0,
		_array(table.get("columns", [])).size() - 1)
	var costs: Array = _array(table.get("cost", []))
	var base_cost := int(costs[initial_column]) if initial_column < costs.size() else 0
	var cost_adj := _adjust_cost(context, side, target_kind, base_cost, target)
	var cost := int(cost_adj.cost)
	var sources := _common_sources(context, state, unit_ids, cost, side)
	return Result.success({
		"target": target, "targetKind": target_kind, "batteries": unit_ids.duplicate(),
		"batteryPlan": battery_plan.value.get("batteries", []), "strength": strength,
		"initialColumn": initial_column, "column": column, "density": density,
		"shifts": shifts, "shiftSum": BarrageResolution.shift_sum(shifts),
		"cost": cost, "baseCost": base_cost, "costDiscount": base_cost - cost,
		"sources": sources, "hasSpotter": has_spotter,
		"strategicTarget": strategic_target, "facility": false})


## 目标格内敌方战斗单位当前可承受的总步数（§10.0a：可用步数用尽即止，不要求超出总步数）。
static func available_target_steps(state: Dictionary, target: String, enemy: String) -> int:
	var total := 0
	for unit: Dictionary in Support.units_at(state, target):
		if str(unit.get("side", "")) == enemy and unit.get("combat", false) == true:
			total += maxi(0, int(unit.get("steps", 0)))
	return total


## 目标方分配损失（§10.0a）校验：合计须等于所需步损，单位须为目标格敌方战斗单位且不超出可用步数。
static func validate_losses(state: Dictionary, target: String, enemy: String, required: int,
		allocations: Array) -> Dictionary:
	var total := 0
	var used := {}
	for raw: Variant in allocations:
		if not (raw is Dictionary):
			return Result.failure("series:barrage-loss", "损失分配格式无效")
		var row: Dictionary = raw
		var unit_id := str(row.get("unitId", ""))
		var steps := int(row.get("steps", 0))
		if steps <= 0:
			return Result.failure("series:barrage-loss", "分配步数必须为正")
		var unit := Support.unit_by_id(state, unit_id)
		if unit.is_empty() or str(unit.get("hex", "")) != target \
				or str(unit.get("side", "")) != enemy or unit.get("combat", false) != true:
			return Result.failure("series:barrage-loss", "只能把损失分配给目标格敌方战斗单位")
		var available := int(unit.get("steps", 0))
		var already := int(used.get(unit_id, 0))
		if already + steps > available:
			return Result.failure("series:barrage-loss", "分配超过该单位可用军力")
		used[unit_id] = already + steps
		total += steps
	if total != required:
		return Result.failure("series:barrage-loss", "损失分配合计与结果不符")
	return Result.success({"total": total})


## 结算挂起的炮击步损分配（目标方窗口）。仅 target 方可提交，成功后清空 pending。
static func allocate_losses(context: Dictionary, allocations: Array, acting_side := "") -> Dictionary:
	var state := Support.state_of(context)
	var pending: Dictionary = _dict(state.get("pending", {}))
	if str(pending.get("kind", "")) != "barrage-losses":
		return Result.failure(_code(context, "barrage-loss"), "没有待分配的炮击损失")
	var actor := acting_side if acting_side != "" else str(context.get("actor", state.get("phasing", "")))
	var owner := str(pending.get("side", ""))
	if actor != owner:
		return Result.failure(_code(context, "barrage-loss"), "只有目标方可以分配损失")
	var target := str(pending.get("target", ""))
	var enemy := str(pending.get("enemy", owner))
	var required := mini(int(pending.get("required", 0)), available_target_steps(state, target, enemy))
	var checked := validate_losses(state, target, enemy, required, allocations)
	if not checked.ok:
		return Result.failure(_code(context, "barrage-loss"), str(checked.errorMessage))
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	var report := _apply_allocations(work, enemy, target, allocations, touched)
	work["pending"] = {}
	var patch := Support.patch_from_work(state, work, touched, ["deadPile", "pending"])
	patch.logs = ["炮击损失分配 %s：%s" % [target, str(allocations)]]
	return Result.success({"patch": patch, "report": report})


## 开火。options 同 preview，另含：
##   losses（目标方预先给出的损失分配）、deferLosses（true 时把步损挂起到 pending 交给目标方窗口）、
##   shells（花掉的补给缓存枚数，每枚抵 2T，不找零）。
static func fire(context: Dictionary, unit_ids: Array, target: String, source_id := "",
		options: Dictionary = {}) -> Dictionary:
	var state := Support.state_of(context)
	var planned := preview(context, unit_ids, target, options)
	if not planned.ok:
		return planned
	var plan: Dictionary = planned.value
	var side := str(context.get("actor", state.get("phasing", "")))
	var target_kind := str(plan.get("targetKind", TARGET_COMBAT))
	var cost := int(plan.get("cost", 0))
	var shells := int(options.get("shells", 0))
	if shells < 0:
		return Result.failure(_code(context, "barrage-supply"), "补给缓存枚数无效")
	if shells > 0:
		if cost <= 0:
			return Result.failure(_code(context, "barrage-supply"), "本次轰炸无需补给缓存")
		var held := int(_dict(state.get("supplyCaches", {})).get(side, 0))
		if held < shells:
			return Result.failure(_code(context, "barrage-supply"), "补给缓存不足（专规 1.7 / 21.10）")
		if not _has_friendly_hq(state, side):
			return Result.failure(_code(context, "barrage-supply"), "补给缓存须在友方 HQ 处花用")
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	var shells_t: int = mini(shells * SHELLS_T_PER_MARKER, cost)
	var remaining_cost: int = maxi(0, cost - shells_t)
	if shells > 0:
		var caches: Dictionary = _dict(work.get("supplyCaches", {})).duplicate(true)
		caches[side] = int(caches.get(side, 0)) - shells
		work["supplyCaches"] = caches
	var paid: Variant = Result.success("")
	if remaining_cost > 0:
		paid = pay_work(context, work, remaining_cost, target, str(unit_ids[0]), source_id,
			touched, unit_ids)
		if not paid.ok:
			return paid
	var paid_summary := {
		"source": str(paid.value) if remaining_cost > 0 else "",
		"cost": cost, "shells": shells, "shellsT": shells_t,
		"wasteT": max(0, shells * SHELLS_T_PER_MARKER - cost)}
	if target_kind != TARGET_COMBAT:
		var ftable := _facility_table(context)
		var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 1)
		var faces: Array = _array(_dict(rolled.value).get("value", {}).get("faces", []))
		if not rolled.ok or faces.is_empty():
			return Result.failure(_code(context, "barrage-dice"), "无法掷骰")
		work["rng"] = rolled.value.get("rng", work.get("rng", {}))
		var grid: Array = _array(ftable.get("grid", []))
		var row_index := int(faces[0]) - 1
		var column := int(plan.get("initialColumn", 0))
		if row_index < 0 or row_index >= grid.size() or column < 0 \
				or column >= _array(grid[row_index]).size():
			return Result.failure(_code(context, "barrage-table"), "设施轰炸表缺少对应结果")
		var fcode := str(_array(grid[row_index])[column])
		var fapplied := _apply_facility_to_work(work, fcode, target, target_kind, side, touched)
		if not fapplied.ok:
			return fapplied
		var freport: Dictionary = fapplied.value
		freport["strength"] = plan.get("strength", 0.0)
		freport["initialColumn"] = plan.get("initialColumn", 0)
		freport["column"] = column
		freport["dice"] = faces
		freport["cost"] = cost
		freport["source"] = str(paid.value) if remaining_cost > 0 else ""
		freport["payment"] = paid_summary
		freport["targetKind"] = target_kind
		freport["batteryPlan"] = plan.get("batteryPlan", [])
		_mark_used(work, state, target, unit_ids)
		var fkeys := ["rng", "barraged", "spent", "deadPile", "airBases", "markers",
			"portDamage", "supplyCaches"]
		var fpatch := Support.patch_from_work(state, work, touched, fkeys)
		fpatch.logs = ["设施轰炸 %s（%s）：%s" % [target, target_kind, fcode]]
		_merge_cost_consume(context, fpatch, side, target_kind, plan, target)
		return Result.success({"patch": fpatch, "report": freport})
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
	var facts := {"kind": "artillery", "hedgehogLevel": hedgehog,
		"hasSpotter": bool(plan.get("hasSpotter", true))}
	var parsed := BarrageResolution.outcome_code(outcome, facts)
	if parsed.ok and bool(parsed.value.get("needsHalfDie", false)):
		var half := Rng.roll_dice(_dict(work.get("rng", {})), 1)
		var hfaces: Array = _array(_dict(half.value).get("value", {}).get("faces", []))
		if half.ok:
			work["rng"] = half.value.get("rng", work.get("rng", {}))
		facts["halfDie"] = int(hfaces[0]) if half.ok and not hfaces.is_empty() else 1
		parsed = BarrageResolution.outcome_code(outcome, facts)
	if not parsed.ok:
		return parsed
	var outcome_value: Dictionary = parsed.value
	var dg := bool(outcome_value.get("dg", false))
	if dg:
		var units_map: Variant = work.get("units", {})
		if units_map is Dictionary:
			Modes.disorganize_hex(units_map, target, Phase.other_side(side))
			for unit: Dictionary in Support.units_at(work, target):
				if str(unit.get("side", "")) == Phase.other_side(side) and unit.get("combat", false) == true:
					touched[str(unit.get("id", ""))] = true
	var outcome_losses := int(outcome_value.get("stepLosses", 0))
	var required := mini(outcome_losses, available_target_steps(work, target, Phase.other_side(side)))
	var allocations: Array = _array(options.get("losses", []))
	var defer := bool(options.get("deferLosses", false)) and allocations.is_empty() and required > 0
	var report := {"code": outcome, "dg": dg, "stepLosses": 0, "allocations": [],
		"destroyed": [], "halfDie": facts.get("halfDie", null), "outcome": outcome_value,
		"awaitingAllocation": defer, "lossRequired": required, "outcomeStepLosses": outcome_losses}
	if required > 0 and not defer:
		if not allocations.is_empty():
			var checked := validate_losses(state, target, Phase.other_side(side), required, allocations)
			if not checked.ok:
				return Result.failure(_code(context, "barrage-loss"), str(checked.errorMessage))
			var applied := _apply_allocations(work, Phase.other_side(side), target, allocations, touched)
			report.merge(applied, true)
			report["lossRequired"] = required
		else:
			# 兼容旧调用：无目标方分配窗口时轮流扣步。
			var auto := _auto_allocate(work, target, Phase.other_side(side), required, touched)
			report.merge(auto, true)
			report["lossRequired"] = required
	if defer:
		work["pending"] = {"kind": "barrage-losses", "side": Phase.other_side(side),
			"target": target, "enemy": Phase.other_side(side), "required": required,
			"code": outcome, "dg": dg, "hexKey": hex_key(state, target)}
	report["strength"] = plan.get("strength", 0.0)
	report["initialColumn"] = plan.get("initialColumn", 0)
	report["column"] = column
	report["shifts"] = plan.get("shifts", {})
	report["hasSpotter"] = plan.get("hasSpotter", true)
	report["dice"] = dice
	report["cost"] = cost
	report["source"] = str(paid.value) if remaining_cost > 0 else ""
	report["payment"] = paid_summary
	report["targetKind"] = target_kind
	report["batteryPlan"] = plan.get("batteryPlan", [])
	_mark_used(work, state, target, unit_ids)
	var patch := Support.patch_from_work(state, work, touched,
		["rng", "barraged", "spent", "deadPile", "pending", "supplyCaches"])
	patch.logs = ["炮击 %s：%s（%s）" % [target, outcome, str(dice)]]
	_merge_cost_consume(context, patch, side, target_kind, plan, target)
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
		touched: Dictionary, defer_losses := false) -> Dictionary:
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
		if defer_losses:
			var required := mini(remaining, available_target_steps(work, target, enemy))
			report["awaitingAllocation"] = required > 0
			report["lossRequired"] = required
		else:
			var auto := _auto_allocate(work, target, enemy, remaining, touched)
			report.merge(auto, true)
	if bool(outcome.get("dg", false)):
		var units_map: Variant = work.get("units", {})
		if units_map is Dictionary:
			Modes.disorganize_hex(units_map, target, enemy)
			report["dg"] = true
			for unit: Dictionary in Support.units_at(work, target):
				if str(unit.get("side", "")) == enemy and bool(unit.get("combat", false)):
					touched[str(unit.get("id", ""))] = true
	return Result.success(report)


## 设施表结果落盘（§10.0c）：机场降级/港口累计伤害/运输破坏标记/逐机掷骰。
static func _apply_facility_to_work(work: Dictionary, code: String, target: String,
		target_kind: String, actor_side: String, touched: Dictionary) -> Dictionary:
	var trimmed := code.strip_edges()
	var report := {"code": trimmed, "damage": 0, "trainbusting": false, "aircraftLossAt": 0,
		"aircraftLost": [], "aircraftDice": {}, "baseLevelAfter": null, "portDamage": null}
	if trimmed == "-":
		return Result.success(report)
	var parsed := BarrageResolution.facility_code(trimmed)
	if not parsed.ok:
		return parsed
	var value: Dictionary = parsed.value
	var damage := int(value.get("damage", 0))
	report["damage"] = damage
	report["trainbusting"] = target_kind == TARGET_TRAINBUSTING and value.get("trainbusting", false) == true
	report["aircraftLossAt"] = int(value.get("aircraftLossAt", 0)) if target_kind == TARGET_AIRBASE else 0
	if target_kind == TARGET_AIRBASE:
		var bases: Array = _array(work.get("airBases", [])).duplicate(true)
		for index: int in bases.size():
			var base: Variant = bases[index]
			if not (base is Dictionary):
				continue
			var row: Dictionary = base
			if str(row.get("hex", "")) != target or str(row.get("side", "")) == actor_side:
				continue
			var airstrip: bool = str(row.get("kind", "")) == "airstrip" \
				or str(row.get("kind", "")) == "air-strip" or bool(row.get("airstrip", false))
			if not airstrip and damage > 0:
				var before := int(row.get("level", 1))
				var after := maxi(1, before - damage)
				row["level"] = after
				report["baseLevelAfter"] = after
				bases[index] = row
			break
		work["airBases"] = bases
		var threshold := int(value.get("aircraftLossAt", 0))
		if threshold > 0:
			var units: Dictionary = _dict(work.get("units", {}))
			var lost: Array = []
			var dice_map := {}
			for raw_id: Variant in units.keys():
				var unit: Variant = units[raw_id]
				if not (unit is Dictionary):
					continue
				var plane: Dictionary = unit
				if str(plane.get("kind", "")) != "aircraft" or str(plane.get("side", "")) == actor_side:
					continue
				if str(plane.get("hex", "")) != target:
					continue
				var id := str(raw_id)
				var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 1)
				var faces: Array = _array(_dict(_dict(rolled.value).get("value", {})).get("faces", []))
				if rolled.ok:
					work["rng"] = rolled.value.get("rng", work.get("rng", {}))
				var face := int(faces[0]) if not faces.is_empty() else 1
				dice_map[id] = face
				if face < threshold:
					continue
				var steps := int(plane.get("steps", 0))
				plane["steps"] = steps - 1
				plane["stepsLost"] = int(plane.get("stepsLost", 0)) + 1
				touched[id] = true
				lost.append(id)
				if int(plane.get("steps", 0)) <= 0:
					plane["destroyedByEnemy"] = true
					units.erase(id)
					var dead: Array = _array(work.get("deadPile", []))
					dead.append(plane.duplicate(true))
					work["deadPile"] = dead
				else:
					plane["reduced"] = true
			report["aircraftLost"] = lost
			report["aircraftDice"] = dice_map
	elif target_kind == TARGET_PORT:
		var port_damage: Dictionary = _dict(work.get("portDamage", {})).duplicate(true)
		var after_port := mini(4, int(port_damage.get(target, 0)) + damage)
		port_damage[target] = after_port
		work["portDamage"] = port_damage
		report["portDamage"] = after_port
	if target_kind == TARGET_TRAINBUSTING and bool(report.get("trainbusting", false)):
		var markers: Array = _array(work.get("markers", [])).duplicate(true)
		var marker_id := "trainbusting:%s:artillery" % target
		var exists := markers.any(func(marker: Variant) -> bool:
			return marker is Dictionary and str((marker as Dictionary).get("id", "")) == marker_id)
		if not exists:
			markers.append({"id": marker_id, "kind": "trainbusting", "hex": target,
				"side": actor_side, "cause": "barrage"})
			work["markers"] = markers
	return Result.success(report)


static func _auto_allocate(work: Dictionary, target: String, enemy: String, remaining: int,
		touched: Dictionary) -> Dictionary:
	var report := {"stepLosses": 0, "allocations": [], "destroyed": []}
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
			_apply_step_loss(work, victim, id, touched, report)
			remaining -= 1
			took = true
		if not took:
			break
	return report


static func _apply_allocations(work: Dictionary, enemy: String, target: String,
		allocations: Array, touched: Dictionary) -> Dictionary:
	var report := {"stepLosses": 0, "allocations": [], "destroyed": []}
	for raw: Variant in allocations:
		if not (raw is Dictionary):
			continue
		var row: Dictionary = raw
		var id := str(row.get("unitId", ""))
		var steps := int(row.get("steps", 0))
		for _i: int in steps:
			var units: Dictionary = _dict(work.get("units", {}))
			if not units.has(id):
				break
			var victim: Dictionary = units[id]
			if str(victim.get("side", "")) != enemy or str(victim.get("hex", "")) != target:
				break
			if int(victim.get("steps", 0)) <= 0:
				break
			_apply_step_loss(work, victim, id, touched, report)
			var rows: Array = _array(report.get("allocations", []))
			rows.append({"unitId": id, "steps": 1})
			report["allocations"] = rows
	return report


static func _apply_step_loss(work: Dictionary, victim: Dictionary, id: String,
		touched: Dictionary, report: Dictionary) -> void:
	var units: Dictionary = _dict(work.get("units", {}))
	var current := int(victim.get("steps", 0))
	victim["steps"] = current - 1
	victim["stepsLost"] = int(victim.get("stepsLost", 0)) + 1
	report["stepLosses"] = int(report.get("stepLosses", 0)) + 1
	touched[id] = true
	if int(victim.get("steps", 0)) <= 0:
		victim["destroyedByEnemy"] = true
		units.erase(id)
		var dead: Array = _array(work.get("deadPile", []))
		dead.append(victim.duplicate(true))
		work["deadPile"] = dead
		(report["destroyed"] as Array).append(id)
	else:
		victim["reduced"] = true


static func _mark_used(work: Dictionary, state: Dictionary, target: String, unit_ids: Array) -> void:
	var barraged: Dictionary = _dict(work.get("barraged", {})).duplicate(true)
	barraged[hex_key(state, target)] = true
	work["barraged"] = barraged
	var spent: Dictionary = _dict(work.get("spent", {})).duplicate(true)
	for raw_id: Variant in unit_ids:
		spent[str(raw_id)] = true
	work["spent"] = spent


static func _battery_plan(context: Dictionary, unit_ids: Array, target: String, side: String,
		options: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var by_id := {}
	for raw: Variant in _array(options.get("batteries", [])):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) != "":
			by_id[str((raw as Dictionary).get("id", ""))] = raw
	var allow_factors := bool(options.get("artilleryFactors", context.get("artilleryFactors", false)))
	var batteries: Array = []
	var hexes: Array = []
	var seen_ids := {}
	for raw_id: Variant in unit_ids:
		var id := str(raw_id)
		if seen_ids.has(id):
			return Result.failure(_code(context, "barrage-battery"), "参炸单位重复")
		seen_ids[id] = true
		var unit := Support.unit_by_id(state, id)
		if unit.is_empty() or str(unit.get("side", "")) != side or unit.get("combat", false) != true \
				or str(unit.get("hex", "")) == "":
			return Result.failure(_code(context, "barrage-battery"), "只能选择本方战斗单位炮兵")
		if _dict(state.get("spent", {})).has(id):
			return Result.failure(_code(context, "barrage-spent"), "该炮兵本阶段已行动")
		hexes.append(str(unit.get("hex", "")))
		var stats := _unit_stats(context, unit)
		var distance := int(Support.distance_between(context, str(unit.get("hex", "")), target))
		if distance < 0 or distance > int(stats.get("range", 0)):
			return Result.failure(_code(context, "barrage-range"), "%s 超出射程" % str(unit.get("name", id)))
		var printed := float(stats.get("barrage", 0))
		if printed <= 0:
			return Result.failure(_code(context, "barrage-strength"), "所选单位没有轰炸值")
		if stats.has("canBarrage") and stats.get("canBarrage", true) != true:
			return Result.failure(_code(context, "barrage-battery"), "该单位当前模式不可炮击")
		var independent: bool = unit.get("independentRe", false) == true \
			or stats.get("independentRe", false) == true
		var printed_re := int(unit.get("printedRe", stats.get("printedRe", 1)))
		if independent and printed_re < 1:
			printed_re = 1
		var remaining := int(unit.get("steps", stats.get("remainingSteps", unit.get("printedSteps", 1)))) \
			if independent else 1
		var battery := {
			"id": id, "strength": printed, "printedRe": printed_re,
			"remainingSteps": remaining, "usedRe": int(unit.get("usedRe", 0)),
			"independentRe": independent,
			"barrageFactor": float(stats.get("barrageFactor", unit.get("barrageFactor", 1.0))),
		}
		var chosen: Dictionary = _dict(by_id.get(id, {}))
		if chosen.has("firingRe"):
			battery["firingRe"] = int(chosen.firingRe)
		if chosen.has("firingFactors"):
			battery["firingFactors"] = int(chosen.firingFactors)
		batteries.append(battery)
	var volley := BarrageResolution.volley_strength(batteries, {"artilleryFactors": allow_factors})
	if not volley.ok:
		return Result.failure(_code(context, "barrage-battery"),
			str(volley.errorMessage))
	return Result.success({"strength": float(volley.value.get("strength", 0.0)),
		"batteries": volley.value.get("batteries", []), "artilleryHexes": hexes})


static func _facility_target_error(context: Dictionary, state: Dictionary, side: String,
		target: String, target_kind: String) -> String:
	match target_kind:
		TARGET_AIRBASE:
			if _enemy_airbase(state, side, target).is_empty():
				return "目标格没有敌方空军基地"
		TARGET_PORT:
			var port_cb := _callable(context, "facilityTargetError")
			if not port_cb.is_valid():
				return "目标格缺少港口判定"
			return _facility_refusal(port_cb.call(target_kind, target, side))
		TARGET_TRAINBUSTING:
			var rail := false
			for neighbor: Variant in Support.neighbors_of(context, target):
				if bool(Support.edge_between(context, target, str(neighbor)).get("rail", false)):
					rail = true
					break
			if not rail:
				return "目标格没有铁路"
	var cb := _callable(context, "facilityTargetError")
	if cb.is_valid():
		return _facility_refusal(cb.call(target_kind, target, side))
	return ""


## 回调可以返回 null / false（放行）、字符串（拒绝理由）或 `{ok:false, message}` 字典（#211 港口判定）。
## 这里先按类型分流：字典与 bool 直接比较会抛运行时错误，导致拒绝理由被吞成放行。
static func _facility_refusal(value: Variant) -> String:
	if value == null:
		return ""
	if value is bool:
		return "" if not (value as bool) else "true"
	if value is Dictionary:
		return str((value as Dictionary).get("message", "")) if not bool((value as Dictionary).get("ok", false)) else ""
	return str(value)


## 专规可经上下文调整一次炮击的补给成本；只读 state，扣额由 _merge_cost_consume 落盘。
static func _adjust_cost(context: Dictionary, side: String, target_kind: String,
		base_cost: int, target: String) -> Dictionary:
	var cb := _callable(context, "barrageCostAdjust")
	if cb.is_valid():
		var raw: Variant = cb.call({"side": side, "targetKind": target_kind,
			"baseCost": base_cost, "target": target})
		if raw is Dictionary:
			var adjusted := int((raw as Dictionary).get("cost", base_cost))
			return {"cost": clampi(adjusted, 0, base_cost), "discount": base_cost - clampi(adjusted, 0, base_cost)}
	return {"cost": base_cost, "discount": 0}


static func _merge_cost_consume(context: Dictionary, patch: Dictionary, side: String,
		target_kind: String, plan: Dictionary, target: String) -> void:
	if int(plan.get("costDiscount", 0)) <= 0:
		return
	var cb := _callable(context, "barrageCostConsume")
	if not cb.is_valid():
		return
	var raw: Variant = cb.call({"side": side, "targetKind": target_kind, "target": target,
		"baseCost": int(plan.get("baseCost", 0)), "cost": int(plan.get("cost", 0)),
		"discount": int(plan.get("costDiscount", 0))})
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return
	var sets: Variant = patch.get("stateSets", {})
	if not sets is Dictionary:
		sets = {}
	(sets as Dictionary).merge((raw as Dictionary).duplicate(true), true)
	patch["stateSets"] = sets


static func _enemy_airbase(state: Dictionary, side: String, target: String) -> Dictionary:
	for raw: Variant in _array(state.get("airBases", [])):
		if not (raw is Dictionary):
			continue
		var base: Dictionary = raw
		if str(base.get("hex", "")) == target and str(base.get("side", "")) != side \
				and int(base.get("level", 0)) > 0:
			return base
	return {}


static func _has_friendly_hq(state: Dictionary, side: String) -> bool:
	var units: Dictionary = _dict(state.get("units", {}))
	for raw: Variant in units.values():
		if not (raw is Dictionary):
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "":
			continue
		if str(unit.get("kind", "")) == "hq" or str(unit.get("unitType", "")) == "hq" \
				or str(unit.get("symbol", "")) == "hq" or unit.get("hq", false) == true:
			return true
	return false


static func pay_work(context: Dictionary, work: Dictionary, cost: int, target_hex: String,
		firing_unit_id: String, source_id: String, touched: Dictionary,
		unit_ids: Array = []) -> Dictionary:
	if cost <= 0:
		return Result.success("")
	var actor_side := str(context.get("actor", work.get("phasing", "")))
	var units: Dictionary = _dict(work.get("units", {}))
	var sources: Array = []
	if not unit_ids.is_empty():
		sources = _common_sources(context, work, unit_ids, cost, actor_side)
	else:
		var payer := {"id": "", "hex": target_hex, "side": actor_side, "formation": ""}
		if firing_unit_id != "" and units.has(firing_unit_id) and units[firing_unit_id] is Dictionary:
			payer = units[firing_unit_id]
		sources = _payment_sources(context, payer, cost).filter(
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


static func _facility_table(context: Dictionary) -> Dictionary:
	var cb := _callable(context, "barrageTable")
	if not cb.is_valid():
		return {}
	for id: String in ["barrage-vs-facility", "facility"]:
		var table: Variant = cb.call(id)
		if table is Dictionary and not (table as Dictionary).is_empty():
			return table
	return {}


## 供 UI 投影使用：参炸单位共同可达且足额的来源（只读，不扣款）。
static func payment_sources_for(context: Dictionary, unit_ids: Array, amount: int) -> Array:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	return _common_sources(context, state, unit_ids, amount, side).duplicate(true)


## 供 UI 投影使用：当前阵营地图上是否有可用作 21.10 弹药消费的友方指挥部。
static func has_friendly_hq(context: Dictionary, side: String) -> bool:
	return _has_friendly_hq(Support.state_of(context), side)


## 供 UI 投影使用的成本修正（§10 专规；只读）。
static func adjusted_cost(context: Dictionary, side: String, target_kind: String,
		base_cost: int, target: String) -> int:
	return int(_adjust_cost(context, side, target_kind, base_cost, target).get("cost", base_cost))


static func _payment_sources(context: Dictionary, unit: Dictionary, amount: int) -> Array:
	var cb := _callable(context, "paymentSources")
	if not cb.is_valid():
		return []
	var rows: Variant = cb.call(unit, amount, "barrage")
	return rows if rows is Array else []


## §10.1b A：多门炮兵合击的补给须来自同一 HQ，或无 HQ 时同一补给站；取所有参战炮兵可用来源的交集。
static func _common_sources(context: Dictionary, state: Dictionary, unit_ids: Array, cost: int,
		side: String) -> Array:
	var common: Array = []
	for index: int in range(unit_ids.size()):
		var unit := Support.unit_by_id(state, str(unit_ids[index]))
		if unit.is_empty():
			return []
		var rows: Array = _payment_sources(context, unit, cost).filter(
			func(entry: Variant) -> bool:
				return entry is Dictionary and str((entry as Dictionary).get("side", side)) == side)
		if index == 0:
			common = rows
		else:
			var allowed := {}
			for entry: Dictionary in rows:
				allowed[str(entry.get("id", ""))] = true
			common = common.filter(func(entry: Variant) -> bool:
				return entry is Dictionary and allowed.has(str((entry as Dictionary).get("id", ""))))
		if common.is_empty():
			return []
	return common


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