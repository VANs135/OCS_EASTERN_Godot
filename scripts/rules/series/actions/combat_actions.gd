extends RefCounted

## L1 通规动作：地面战斗宣布、候选判定与战力预览（OCS v4.3 §9.3–§9.5、§9.11d）。
## 只读 context.state；单位定义、模式状态、盘面地形与战斗补给来源由 context 提供。

const Result := preload("res://scripts/core/result.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const CombatSupply := preload("res://scripts/rules/series/combat_supply.gd")
const CombatTerrain := preload("res://scripts/rules/series/combat_terrain.gd")
const Crt := preload("res://scripts/rules/series/crt.gd")
const Rolls := preload("res://scripts/rules/series/combat_rolls.gd")
const Outcome := preload("res://scripts/rules/series/combat_outcome.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")

const COMBAT_LINE_ORDER := ["Open", "Close", "Very Close", "Extr Close"]


static func can_attack(context: Dictionary, unit: Dictionary, target: String) -> bool:
	var state := Support.state_of(context)
	var actor := _actor(context)
	if unit.is_empty() or str(unit.get("side", "")) != actor or str(unit.get("hex", "")) == "" \
			or not unit.get("attackCapable", false):
		return false
	if str(unit.get("lastAttack", "")) == str(state.get("phase", "")):
		return false
	if not Support.neighbors_of(context, str(unit.hex)).has(target):
		return false
	if str(state.get("phase", "")) == PhaseOrder.EXPLOITATION \
			and not unit.get("exploit", false) and not unit.get("released", false):
		return false
	if not bool(_unit_stats(context, unit).get("canAttack", false)):
		return false
	return _move_cost(context, str(unit.hex), target, str(unit.get("mobility", ""))) != null


static func candidate(context: Dictionary, id: String, target: String) -> bool:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, id)
	return not unit.is_empty() and can_attack(context, unit, target)


static func declare(context: Dictionary, ids: Array, hex: String) -> Dictionary:
	var state := Support.state_of(context)
	var phase := str(state.get("phase", ""))
	var pending: Variant = state.get("pending", {})
	var pending_empty: bool = pending is Dictionary and (pending as Dictionary).is_empty()
	if phase not in [PhaseOrder.COMBAT, PhaseOrder.EXPLOITATION] or not pending_empty:
		return Result.failure(_code(context, "combat-window"), "当前不可宣布地面战斗")
	var attacked: Dictionary = _dict(state.get("attacked", {}))
	if not Support.area_has(context, hex) or attacked.has(phase + ":" + hex):
		return Result.failure(_code(context, "combat-target"), "该格在活动范围外或本阶段已被攻击")
	var actor := _actor(context)
	var units: Dictionary = _dict(state.get("units", {}))
	var attackers: Array = []
	var seen := {}
	for raw_id: Variant in ids:
		var id := str(raw_id)
		var unit: Dictionary = _dict(units.get(id, {}))
		if unit.is_empty() or seen.has(id) or not can_attack(context, unit, hex):
			return Result.failure(_code(context, "combat-attacker"), "名单中含不可参战或重复单位")
		seen[id] = true
		attackers.append(unit)
	var defenders: Array = []
	for unit: Dictionary in Support.units_at(state, hex):
		if str(unit.get("side", "")) != actor and unit.get("combat", false):
			defenders.append(unit)
	if attackers.is_empty() or defenders.is_empty():
		return Result.failure(_code(context, "combat-participants"), "须选择邻接攻方和有守军的目标")
	var attack_cost := 0
	for unit: Dictionary in attackers:
		attack_cost += CombatSupply.attack_supply_cost(unit)
	var defense_cost := CombatSupply.defensive_supply_cost(defenders)
	return Result.success({"hex": hex, "attackers": attackers, "defenders": defenders,
		"attackCost": attack_cost, "defenseCost": defense_cost,
		"attackSources": common_sources(context, attackers, attack_cost),
		"defenseSources": common_sources(context, defenders, defense_cost)})


static func common_sources(context: Dictionary, units: Array, tokens: int) -> Array:
	if units.is_empty():
		return []
	var cb := _callable(context, "paymentSources")
	if not cb.is_valid():
		return []
	var first: Variant = cb.call(units[0], tokens, "combat")
	var common: Array = first if first is Array else []
	for unit: Dictionary in units.slice(1):
		var next_raw: Variant = cb.call(unit, tokens, "combat")
		var ids: Array = []
		if next_raw is Array:
			for row: Variant in next_raw:
				if row is Dictionary:
					ids.append(str((row as Dictionary).get("id", "")))
		common = common.filter(func(row: Variant) -> bool:
			return row is Dictionary and ids.has(str((row as Dictionary).get("id", ""))))
	return common


## 战斗面板宣布步的只读预览：不消耗补给、不掷骰，仅按当前参战与守方补给选择给出地形列和战力。
static func preview(context: Dictionary, ids: Array, hex: String, defense_supplied: bool) -> Dictionary:
	var plan := declare(context, ids, hex)
	if not plan.ok:
		return plan
	var computed := strengths(context, plan.value, defense_supplied)
	return Result.success({"attack": computed.attack, "defense": computed.defense, "category": computed.category})


## 掷骰与战斗补给付款：只读 context.state，结果以 patch 返回（rng/pending/dump/unit）。
static func roll(context: Dictionary, ids: Array, hex: String, attack_sp: String, defense_sp: String,
		attacker_lead: String, defender_lead: String,
		attack_payments: Array = [], attack_internal: Array = [],
		defense_payments: Array = [], defense_internal: Array = []) -> Dictionary:
	var state := Support.state_of(context)
	var plan := declare(context, ids, hex)
	if not plan.ok:
		return plan
	var setup: Dictionary = plan.value
	if attack_payments.is_empty() and attack_internal.is_empty():
		if not _has_id(setup.attackSources, attack_sp):
			return Result.failure(_code(context, "combat-supply"), "该战斗补给源不适用于所有参战单位")
	if defense_payments.is_empty() and defense_internal.is_empty() and defense_sp != "" \
			and not _has_id(setup.defenseSources, defense_sp):
		return Result.failure(_code(context, "combat-supply"), "该战斗补给源不适用于所有参战单位")
	if not _has_id(setup.attackers, attacker_lead) or not _has_id(setup.defenders, defender_lead):
		return Result.failure(_code(context, "combat-ar"), "行动值须由参战单位提供")
	var refusal_cb := _callable(context, "combatArRefusal")
	if refusal_cb.is_valid():
		var refusal: Variant = refusal_cb.call({"defenders": setup.defenders, "chosenId": defender_lead})
		if refusal != null:
			var refusal_row: Dictionary = _dict(refusal)
			return Result.failure(str(refusal_row.get("code", _code(context, "combat-ar"))),
				str(refusal_row.get("message", "行动值单位不合法")))
	var table := Crt.load_table()
	if not table.ok:
		return table
	var defense_paid: bool = defense_sp != "" or not defense_payments.is_empty() or not defense_internal.is_empty()
	var computed := strengths(context, setup, defense_paid)
	var units: Dictionary = _dict(state.get("units", {}))
	var modifier := int(_unit_stats(context, _dict(units.get(attacker_lead, {}))).get("ar", 0)) \
		- int(_unit_stats(context, _dict(units.get(defender_lead, {}))).get("ar", 0))
	var hedge := 0
	var fort_cb := _callable(context, "fortLevel")
	if fort_cb.is_valid():
		hedge = int(fort_cb.call(hex))
	var rolls := Rolls.new(_dict(state.get("rng", {})))
	var report := Outcome.roll_combat(table.value, computed.category, computed.attack, computed.defense,
		modifier, hedge, rolls)
	if not report.ok:
		return report
	# 通规 §9.5 / §12.4 / §12.10g：攻守补给统一走 combat_supply.gd 的账本与逐单位付款。
	var attack_rows: Array = attack_payments.duplicate(true)
	var paid_attack := {}
	for row: Variant in attack_rows:
		if row is Dictionary:
			paid_attack[str((row as Dictionary).get("unitId", ""))] = true
	if attack_sp != "":
		for unit: Dictionary in _array(setup.get("attackers", [])):
			var unit_id := str(unit.get("id", ""))
			if attack_internal.has(unit_id) or paid_attack.has(unit_id):
				continue
			var cost := CombatSupply.attack_supply_cost(unit)
			if cost > 0:
				attack_rows.append({"unitId": unit_id, "dumpId": attack_sp, "tokens": cost})
	var defense_rows: Array = defense_payments.duplicate(true)
	if defense_rows.is_empty() and defense_internal.is_empty() and defense_sp != "":
		defense_rows.append({"dumpId": defense_sp, "tokens": int(setup.get("defenseCost", 0))})
	var ledger := CombatLedger.new(context)
	var attack_result := CombatSupply.attack_with_supply(state, ledger, ids, attack_rows, attack_internal)
	if not attack_result.ok:
		return attack_result
	var defender_ids: Array = []
	for unit: Dictionary in _array(setup.get("defenders", [])):
		defender_ids.append(str(unit.get("id", "")))
	var defense_result := CombatSupply.defend_with_supply(state, ledger, defender_ids, defense_rows, defense_internal)
	if not defense_result.ok:
		return defense_result
	var unit_rows := {}
	var attack_units: Dictionary = _dict(_dict(attack_result.value).get("units", {}))
	var defense_units: Dictionary = _dict(_dict(defense_result.value).get("units", {}))
	for raw_id: Variant in ids:
		var id := str(raw_id)
		if units.has(id) and attack_units.has(id):
			unit_rows[id] = (attack_units[id] as Dictionary).duplicate(true)
	for raw_id: Variant in defender_ids:
		var id := str(raw_id)
		if units.has(id) and defense_units.has(id):
			unit_rows[id] = (defense_units[id] as Dictionary).duplicate(true)
	var patch := Support.base_patch()
	ledger.write_patch(patch, unit_rows)
	for id: Variant in unit_rows:
		patch.unitUpserts[str(id)] = unit_rows[id]
	var pending: Dictionary = (report.value as Dictionary).merged(computed)
	pending.merge({"hex": hex, "attackers": ids.duplicate(),
		"defenders": defender_ids, "attackerLead": attacker_lead, "defenderLead": defender_lead})
	patch.stateSets = {"rng": rolls.rng, "pending": pending}
	patch.logs = ["%s · 战果 %s" % [hex, report.value.code]]
	return Result.success({"patch": patch, "pending": pending})


static func strengths(context: Dictionary, setup: Dictionary, defense_supplied: bool) -> Dictionary:
	var board := Support.board_of(context)
	var cells: Dictionary = _dict(board.get("cells", {}))
	var hex := str(setup.get("hex", ""))
	var cell: Dictionary = _dict(cells.get(hex, {}))
	var min_odds := INF
	var selected := {}
	for raw_feature: Variant in _array(cell.get("terrainsPresent", [])):
		var feature := str(raw_feature)
		var category := str(_dict(_dict(board.get("features", {})).get(feature, {})).get("combatLine", ""))
		var attack := 0.0
		var defense := 0.0
		for unit: Dictionary in _array(setup.get("attackers", [])):
			attack += _strength(context, unit, feature, hex, true, true)
		for unit: Dictionary in _array(setup.get("defenders", [])):
			defense += _strength(context, unit, feature, hex, false, defense_supplied)
		var odds: float = attack / defense if defense > 0 else INF
		if selected.is_empty() or odds < min_odds or (odds == min_odds and
				COMBAT_LINE_ORDER.find(category) > COMBAT_LINE_ORDER.find(str(selected.category))):
			min_odds = odds
			selected = {"attack": attack, "defense": defense, "category": category}
	if selected.is_empty():
		selected = {"attack": 0.0, "defense": 0.0, "category": ""}
	return selected


static func _strength(context: Dictionary, unit: Dictionary, feature: String, hex: String,
		attacking: bool, supplied: bool) -> float:
	var definitions: Dictionary = _dict(context.get("definitions", {}))
	var definition: Dictionary = _dict(definitions.get(str(unit.get("definitionId", "")), {}))
	var factors: Dictionary = _dict(definition.get("factors", {}))
	var face: Dictionary = _dict(factors.get(str(unit.get("mode", "combat")), {}))
	var effect := Modes.ground_mode_effect(_mode_state(context, unit))
	var classes: Dictionary = _dict(definition.get("classes", {}))
	var combat_class := str(classes.get("combatClass", "other"))
	var feature_row: Dictionary = _dict(_dict(Support.board_of(context).get("features", {})).get(feature, {}))
	var attack_table: Dictionary = _dict(feature_row.get("attack", {}))
	var row: Dictionary = _dict(attack_table.get(combat_class, {}))
	var terrain_mult := _multiplier(row, attacking)
	if attacking:
		var crossing := Support.edge_between(context, str(unit.get("hex", "")), hex)
		var river := str(crossing.get("river", ""))
		if river != "":
			var river_name := str({"minor": "Minor River", "major": "Major River",
				"lake": "Lake/Blocked"}.get(river, ""))
			var river_row: Dictionary = _dict(_dict(_dict(
				Support.board_of(context).get("features", {})).get(river_name, {})).get("attack", {}))
			terrain_mult *= _multiplier(_dict(river_row.get(combat_class, {})), true)
	var printed := 0.0 if unit.get("bracketed", false) else float(face.get("attack", 0))
	return CombatTerrain.strength({"attacking": attacking, "printedRe": unit.get("printedRe", 0),
		"stepsLost": unit.get("stepsLost", 0), "strength": printed,
		"attackFactor": effect.attackFactor, "defenseFactor": effect.defenseFactor,
		"supplied": supplied, "outOfSupply": unit.get("outOfSupply", false),
		"combatClass": combat_class}, {}) * terrain_mult


static func _multiplier(row: Dictionary, attacking: bool) -> float:
	if str(row.get("kind", "")) != "multiplier" or (row.get("attackerOnly", false) and not attacking):
		return 1.0
	var mult: Array = _array(row.get("mult", [1, 1]))
	if mult.size() < 2:
		return 1.0
	return float(mult[0]) / float(mult[1])


static func _actor(context: Dictionary) -> String:
	var state := Support.state_of(context)
	return str(context.get("actor", state.get("phasing", "")))


static func _unit_stats(context: Dictionary, unit: Dictionary) -> Dictionary:
	var cb := _callable(context, "unitStats")
	if cb.is_valid():
		var value: Variant = cb.call(unit)
		return value if value is Dictionary else {}
	return Modes.ground_mode_effect(_mode_state(context, unit))


static func _mode_state(context: Dictionary, unit: Dictionary) -> Dictionary:
	var cb := _callable(context, "modeState")
	if cb.is_valid():
		var value: Variant = cb.call(unit)
		if value is Dictionary:
			return value
	var marker: Variant = null
	if unit.get("disorganized", false):
		marker = "dg"
	elif unit.get("reserve", false):
		marker = "reserve"
	elif unit.get("exploit", false):
		marker = "exploit"
	return {"face": str(unit.get("mode", "combat")), "marker": marker,
		"released": bool(unit.get("released", false))}


static func _move_cost(context: Dictionary, a: String, b: String, mobility: String) -> Variant:
	var board := Support.board_of(context)
	var cb: Variant = board.get("cost", null)
	if cb is Callable and (cb as Callable).is_valid():
		return (cb as Callable).call(a, b, mobility)
	return null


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


static func _has_id(rows: Array, id: String) -> bool:
	for row: Variant in rows:
		if row is Dictionary and str((row as Dictionary).get("id", "")) == id:
			return true
	return false


## 战斗补给账本：把盘上补给站与运输车货载按可达性提供给 combat_supply.gd；
## 扣款先记在本地副本，全部成功后才由 write_patch 写进 patch。
class CombatLedger extends RefCounted:
	const Res := preload("res://scripts/core/result.gd")
	var state: Dictionary
	var payment_sources: Callable
	var dumps: Dictionary
	var cargo: Dictionary = {}
	var dirty_dumps: Dictionary = {}

	func _init(context: Dictionary) -> void:
		var raw_state: Variant = context.get("state", {})
		state = raw_state if raw_state is Dictionary else {}
		var cb: Variant = context.get("paymentSources", null)
		payment_sources = cb if cb is Callable else Callable()
		var raw_dumps: Variant = state.get("dumps", {})
		dumps = (raw_dumps as Dictionary).duplicate(true) if raw_dumps is Dictionary else {}

	func _source(id: String) -> Dictionary:
		if dumps.has(id):
			var dump: Dictionary = dumps[id]
			if int(dump.get("tokens", 0)) <= 0:
				return {}
			return {"id": id, "tokens": int(dump.tokens), "wagon": false, "side": str(dump.get("side", ""))}
		var units: Dictionary = state.get("units", {})
		var unit: Dictionary = units.get(id, {})
		if unit.is_empty() or unit.get("cargo") == null:
			return {}
		var tokens := int(cargo.get(id, int(unit.get("cargo", 0))))
		if tokens <= 0:
			return {}
		return {"id": id, "tokens": tokens, "wagon": true, "side": str(unit.get("side", ""))}

	func can_use(unit: Dictionary, id: String) -> bool:
		if _source(id).is_empty():
			return false
		if not payment_sources.is_valid():
			return false
		var rows: Variant = payment_sources.call(unit, 1, "combat")
		if not rows is Array:
			return false
		for row: Variant in rows:
			if row is Dictionary and str((row as Dictionary).get("id", "")) == id:
				return true
		return false

	func available(units: Array, _include_organic: bool = true) -> Array:
		if units.is_empty() or not payment_sources.is_valid():
			return []
		var first: Variant = payment_sources.call(units[0], 1, "combat")
		var result: Array = []
		if not first is Array:
			return result
		for candidate: Variant in first:
			if not candidate is Dictionary:
				continue
			var id := str((candidate as Dictionary).get("id", ""))
			var reachable := true
			for unit: Dictionary in units:
				if not can_use(unit, id):
					reachable = false
					break
			if not reachable:
				continue
			var source := _source(id)
			if source.is_empty():
				continue
			result.append({"dumpId": id, "tokens": int(source.tokens)})
		return result

	func spend(payments: Array, permitted: Callable) -> Dictionary:
		var debits: Dictionary = {}
		var totals: Dictionary = {}
		for entry: Variant in payments:
			if not entry is Dictionary:
				return Res.failure("supply_payment", "无法识别所选补给付款")
			var row: Dictionary = entry
			var id := str(row.get("dumpId", ""))
			var tokens := int(row.get("tokens", 0))
			if tokens <= 0:
				return Res.failure("supply_payment", "补给付款须为正整数 T")
			if not bool(permitted.call(row)):
				return Res.failure("supply_payment", "这枚单位无法使用该补给来源")
			var source := _source(id)
			if source.is_empty() or tokens > int(source.tokens) - int(totals.get(id, 0)):
				return Res.failure("supply_payment", "补给须来自可追溯的本方补给站或运输车，且 T 数足够")
			totals[id] = int(totals.get(id, 0)) + tokens
			debits[id] = int(totals[id])
		var units: Dictionary = state.get("units", {})
		for id: String in debits:
			if dumps.has(id):
				dumps[id].tokens = int(dumps[id].tokens) - int(debits[id])
				dirty_dumps[id] = true
			else:
				var unit: Dictionary = units.get(id, {})
				cargo[id] = int(cargo.get(id, int(unit.get("cargo", 0)))) - int(debits[id])
		return Res.success({})

	func write_patch(patch: Dictionary, unit_rows: Dictionary) -> void:
		var units: Dictionary = state.get("units", {})
		for id: String in cargo:
			if not units.has(id):
				continue
			var row: Dictionary = unit_rows.get(id, (units[id] as Dictionary).duplicate(true))
			row["cargo"] = int(cargo[id])
			unit_rows[id] = row
		for id: String in dirty_dumps:
			if dumps.has(id):
				(patch.dumpUpserts as Dictionary)[id] = (dumps[id] as Dictionary).duplicate(true)