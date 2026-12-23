extends RefCounted

## OCS v4.3 §16.0b–§16.0c、§13.8a/§13.8d 通规动作规划器：环形工事修建 / 降低。
## 只读 context.state，不改任何状态；返回摘要 + patch。

const Result := preload("res://scripts/core/result.gd")
const Fortification := preload("res://scripts/rules/series/fortification.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")

## §12.1a：1 SP = 4 T。
const SP_TO_T := 4
const OPERATIONS := ["build", "reduce"]
const WALK_RADIUS := 2.0


## 目标格工事事实：印刷工事 + 运行期动态工事统一由作品层提供。
## 缺省支持 context.forts 字典（键 = 格号，值 = {level, permanent, side}）。
static func fort_at(context: Dictionary, hex: String) -> Dictionary:
	var callback: Variant = context.get("fortAt", null)
	if callback is Callable and (callback as Callable).is_valid():
		var value: Variant = (callback as Callable).call(hex)
		if value is Dictionary:
			return value
	var forts: Variant = context.get("forts", {})
	if forts is Dictionary:
		var row: Variant = (forts as Dictionary).get(hex, {})
		if row is Dictionary:
			return row
	return {}


## §13.8a：HQ/Engineer 须处于战斗模式（或 DG 但朝向战斗模式面；作品层 mode 即当前面）。
static func engineer_capable(unit: Dictionary) -> bool:
	if str(unit.get("mode", "")) != "combat":
		return false
	var ability: Variant = unit.get("ability", [])
	if ability is Array and (ability as Array).has("engineer"):
		return true
	var abilities: Variant = unit.get("abilities", [])
	if abilities is Array:
		if (abilities as Array).has("engineering") or (abilities as Array).has("engineering_when_combat"):
			return true
	return false


static func _re_of(unit: Dictionary) -> float:
	return maxf(0.0, float(unit.get("printedRe", 1.0)))


static func _moved(state: Dictionary, unit: Dictionary) -> bool:
	var spent: Variant = state.get("spent", {})
	return spent is Dictionary and (spent as Dictionary).has(str(unit.get("id", "")))


## §13.8d：工程能力作用半径为步行 MP 2 格，无视 ZOC。
static func walking_distance(context: Dictionary, from: String, to: String) -> float:
	if from == to:
		return 0.0
	var board := Support.board_of(context)
	var cost_cb: Variant = board.get("cost", null)
	if not (cost_cb is Callable and (cost_cb as Callable).is_valid()):
		var fallback := Support.distance_between(context, from, to)
		return float(fallback) if fallback <= int(WALK_RADIUS) else -1.0
	var best := {from: 0.0}
	var frontier: Array = [from]
	while not frontier.is_empty():
		var next_frontier: Array = []
		for raw_hex: Variant in frontier:
			var current := str(raw_hex)
			var spent := float(best.get(current, 0.0))
			for raw_next: Variant in Support.neighbors_of(context, current):
				var neighbor := str(raw_next)
				if not Support.area_has(context, neighbor):
					continue
				var raw_cost: Variant = Support.move_cost(context, current, neighbor, "leg")
				if raw_cost == null:
					continue
				var step := WALK_RADIUS if raw_cost is String else float(raw_cost)
				if step < 0.0:
					continue
				var total := spent + step
				if total > WALK_RADIUS + 0.0001:
					continue
				if best.has(neighbor) and float(best[neighbor]) <= total + 0.0001:
					continue
				best[neighbor] = total
				next_frontier.append(neighbor)
		frontier = next_frontier
	return float(best[to]) if best.has(to) else -1.0


## 16.0b/c 执行者：优先目标格内指定 1RE 战斗模式未移动小队；否则 2 格内工程单位。
static func select_builder(context: Dictionary, hex: String, side: String) -> Dictionary:
	var state := Support.state_of(context)
	var chosen: Array = []
	var total_re := 0.0
	for raw_unit: Variant in Support.units_at(state, hex):
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) != side or not unit.get("combat", false):
			continue
		if unit.get("reserve", false) or str(unit.get("mode", "")) != "combat" or _moved(state, unit):
			continue
		chosen.append(unit)
		total_re += _re_of(unit)
		if total_re >= 1.0 - 0.0001:
			break
	if total_re >= 1.0 - 0.0001:
		return {"kind": "inPlace", "units": chosen, "hex": hex}
	var best: Dictionary = {}
	var best_distance := 999.0
	var units: Variant = state.get("units", {})
	if not units is Dictionary:
		return {}
	for raw_unit: Variant in (units as Dictionary).values():
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) != side or not unit.get("combat", false) or unit.get("reserve", false):
			continue
		if not engineer_capable(unit) or _moved(state, unit):
			continue
		var unit_hex := Support.normalize_hex(context, str(unit.get("hex", "")))
		if unit_hex == "" or not Support.area_has(context, unit_hex):
			continue
		var distance := walking_distance(context, unit_hex, hex)
		if distance < 0.0 or distance > WALK_RADIUS + 0.0001:
			continue
		var unit_id := str(unit.get("id", ""))
		if distance < best_distance - 0.0001 or (absf(distance - best_distance) <= 0.0001 \
				and not best.is_empty() and unit_id < str(best.get("id", ""))):
			best = unit
			best_distance = distance
	if best.is_empty():
		return {}
	return {"kind": "engineer", "units": [best],
		"hex": Support.normalize_hex(context, str(best.get("hex", ""))), "distance": best_distance}


static func _pick_dump(context: Dictionary, side: String, builder_hex: String, need_tokens: int) -> Dictionary:
	var state := Support.state_of(context)
	var dumps: Variant = state.get("dumps", {})
	if not dumps is Dictionary:
		return {}
	var exact: Array = []
	var nearby: Array = []
	var ids: Array = (dumps as Dictionary).keys()
	ids.sort()
	var can_use: Variant = context.get("canUseSource", null)
	for raw_id: Variant in ids:
		var dump_id := str(raw_id)
		var raw_row: Variant = (dumps as Dictionary).get(raw_id, {})
		if not raw_row is Dictionary:
			continue
		var row: Dictionary = raw_row
		if str(row.get("side", "")) != side or str(row.get("location", "hex")) != "hex":
			continue
		var dump_hex := str(row.get("hex", ""))
		if dump_hex == "" or int(row.get("tokens", 0)) < need_tokens:
			continue
		if dump_hex == builder_hex:
			exact.append(dump_id)
		elif can_use is Callable and (can_use as Callable).is_valid() \
				and bool((can_use as Callable).call(side, builder_hex, dump_hex)):
			nearby.append(dump_id)
	var pick := ""
	if not exact.is_empty():
		pick = str(exact[0])
	elif not nearby.is_empty():
		pick = str(nearby[0])
	if pick == "":
		return {}
	var picked: Variant = (dumps as Dictionary).get(pick, {})
	if not picked is Dictionary:
		return {}
	return {"id": pick, "dump": (picked as Dictionary).duplicate(true)}


static func _fail(code: String, message: String) -> Dictionary:
	return {"ok": false, "code": code, "message": message}


static func _veto(context: Dictionary, hook: String, facts: Dictionary) -> Dictionary:
	var compiled: Variant = context.get("compiled", {})
	if not compiled is Dictionary or (compiled as Dictionary).is_empty():
		return {}
	var verdict := Compiled.veto(compiled, hook, facts)
	if not bool(verdict.get("ok", false)):
		return _fail("action:hedgehog-rule", str(verdict.get("errorMessage", "专规规则否决")))
	var value: Variant = verdict.get("value", null)
	if value is Dictionary:
		var row: Dictionary = value
		return _fail(str(row.get("code", "action:hedgehog-veto")), str(row.get("message", "专规规则否决")))
	return {}


static func _evaluate(context: Dictionary, raw_hex: String, side: String, operation: String) -> Dictionary:
	if not OPERATIONS.has(operation):
		return _fail("action:hedgehog-operation", "无法识别的环形工事操作")
	if not Support.movement_window(context, side):
		return _fail("action:hedgehog-phase", "环形工事施工只能在本方移动阶段")
	var hex := Support.normalize_hex(context, raw_hex)
	if not Support.area_has(context, hex):
		return _fail("action:hedgehog-hex", "目标格不在地图内")
	var state := Support.state_of(context)
	var fort := fort_at(context, hex)
	var level := int(fort.get("level", 0))
	var lock_cb: Variant = context.get("fortLocked", null)
	if lock_cb is Callable and (lock_cb as Callable).is_valid() \
			and bool((lock_cb as Callable).call(hex, fort)):
		return _fail("action:hedgehog-locked", "该格环形工事不可修建或降低")
	var permanent := bool(fort.get("permanent", false)) or bool(fort.get("cannotReduce", false))
	var owner := str(fort.get("side", ""))
	var date := str(context.get("date", ""))
	var ledger: Dictionary = {}
	var raw_ledger: Variant = state.get("hedgehogLedger", {})
	if raw_ledger is Dictionary:
		ledger = raw_ledger
	var ledger_key := "%d|%s" % [int(state.get("turn", 0)), hex]
	var ledger_row: Dictionary = {}
	var existing_row: Variant = ledger.get(ledger_key, {})
	if existing_row is Dictionary:
		ledger_row = existing_row
	var cost_sp := 0
	var next := level
	if operation == "reduce":
		var veto := _veto(context, "hedgehogReduce",
			{"side": side, "date": date, "printedPermanent": permanent})
		if not veto.is_empty():
			return veto
		if level < 1:
			return _fail("action:hedgehog-none", "该格没有环形工事")
		if owner != "" and owner != side:
			return _fail("action:hedgehog-enemy", "不能降低敌方环形工事")
		if int(ledger_row.get("reduced", 0)) >= Fortification.LEVELS_PER_TURN:
			return _fail("action:hedgehog-reduced", "该格本回合已降低过环形工事")
		next = Fortification.level_after_reduce(level)
	else:
		if level >= Fortification.MAX_LEVEL:
			return _fail("action:hedgehog-max", "环形工事已达最高等级")
		if owner != "" and owner != side:
			return _fail("action:hedgehog-enemy", "不能改进敌方环形工事")
		next = level + 1
		var veto := _veto(context, "hedgehogBuild", {"side": side, "date": date, "targetLevel": next})
		if not veto.is_empty():
			return veto
		if int(ledger_row.get("built", 0)) >= Fortification.LEVELS_PER_TURN:
			return _fail("action:hedgehog-built", "该格本回合已修建过环形工事")
		cost_sp = Fortification.BUILD_COST
	var builder := select_builder(context, hex, side)
	if builder.is_empty():
		return _fail("action:hedgehog-builder",
			"需要目标格内 1 RE 战斗模式未移动单位，或 2 格内具备工程能力的单位")
	var cost_tokens := cost_sp * SP_TO_T
	var payment: Dictionary = {}
	if cost_tokens > 0:
		payment = _pick_dump(context, side, str(builder.get("hex", "")), cost_tokens)
		if payment.is_empty():
			return _fail("action:hedgehog-supply",
				"施工者可动用的补给站不足 %dT（%d SP）" % [cost_tokens, cost_sp])
	return {"ok": true, "hex": hex, "operation": operation, "level": next, "costSp": cost_sp,
		"costTokens": cost_tokens, "builder": builder, "payment": payment}


static func options(context: Dictionary, raw_hex: String, side: String) -> Array:
	if not Support.movement_window(context, side):
		return []
	var hex := Support.normalize_hex(context, raw_hex)
	var out: Array = []
	for operation: String in OPERATIONS:
		if bool(_evaluate(context, hex, side, operation).get("ok", false)):
			out.append(operation)
	return out


static func plan_work(context: Dictionary, raw_hex: String, operation: String) -> Dictionary:
	var side := str(context.get("actor", ""))
	var evaluation := _evaluate(context, raw_hex, side, operation)
	if not bool(evaluation.get("ok", false)):
		return Result.failure(str(evaluation.get("code", "action:hedgehog-refused")),
			str(evaluation.get("message", "当前无法进行环形工事施工")))
	var state := Support.state_of(context)
	var hex := str(evaluation.hex)
	var op := str(evaluation.operation)
	var next := int(evaluation.level)
	var builder: Dictionary = evaluation.builder
	var patch := Support.base_patch()
	var tokens := int(evaluation.costTokens)
	if tokens > 0:
		var payment: Dictionary = evaluation.payment
		var dump_row: Dictionary = (payment.dump as Dictionary).duplicate(true)
		dump_row["tokens"] = int(dump_row.get("tokens", 0)) - tokens
		(patch.dumpUpserts as Dictionary)[str(payment.id)] = dump_row
	var hedgehogs: Dictionary = {}
	var raw_hedgehogs: Variant = state.get("hedgehogs", {})
	if raw_hedgehogs is Dictionary:
		hedgehogs = (raw_hedgehogs as Dictionary).duplicate(true)
	if next <= 0:
		hedgehogs.erase(hex)
	else:
		var kept: Dictionary = {}
		var current_row: Variant = hedgehogs.get(hex, {})
		if current_row is Dictionary:
			kept = (current_row as Dictionary).duplicate(true)
		kept["level"] = next
		kept["side"] = side
		hedgehogs[hex] = kept
	(patch.stateSets as Dictionary)["hedgehogs"] = hedgehogs
	var ledger: Dictionary = {}
	var raw_ledger: Variant = state.get("hedgehogLedger", {})
	if raw_ledger is Dictionary:
		ledger = (raw_ledger as Dictionary).duplicate(true)
	var ledger_key := "%d|%s" % [int(state.get("turn", 0)), hex]
	var ledger_row: Dictionary = {}
	var existing_row: Variant = ledger.get(ledger_key, {})
	if existing_row is Dictionary:
		ledger_row = (existing_row as Dictionary).duplicate(true)
	if not ledger_row.has("built"):
		ledger_row["built"] = 0
	if not ledger_row.has("reduced"):
		ledger_row["reduced"] = 0
	if op == "build":
		ledger_row["built"] = int(ledger_row.get("built", 0)) + 1
	else:
		ledger_row["reduced"] = int(ledger_row.get("reduced", 0)) + 1
	ledger[ledger_key] = ledger_row
	(patch.stateSets as Dictionary)["hedgehogLedger"] = ledger
	var spent: Dictionary = {}
	var raw_spent: Variant = state.get("spent", {})
	if raw_spent is Dictionary:
		spent = (raw_spent as Dictionary).duplicate(true)
	var builder_ids: Array = []
	for raw_unit: Variant in builder.get("units", []):
		var unit: Dictionary = raw_unit
		var unit_id := str(unit.get("id", ""))
		if unit_id == "":
			continue
		builder_ids.append(unit_id)
		spent[unit_id] = float(unit.get("allowance", 0.0))
	(patch.stateSets as Dictionary)["spent"] = spent
	var verb := "修建" if op == "build" else "降低"
	var suffix := "（移除）" if next <= 0 else ""
	var fee := ("%d SP / %dT" % [int(evaluation.costSp), tokens]) if tokens > 0 else "免费"
	(patch.logs as Array).append("%s %s环形工事 → %d 级%s（%s）" % [hex, verb, next, suffix, fee])
	return Result.success({"hex": hex, "operation": op, "level": next, "cost": int(evaluation.costSp),
		"costTokens": tokens, "builderKind": str(builder.get("kind", "")), "builderIds": builder_ids,
		"removed": next <= 0, "patch": patch})