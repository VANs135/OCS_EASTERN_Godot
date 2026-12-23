extends RefCounted

## 通规实现：本文件是 OCS 通规判定本体，作品差异走作品层包装或 ruleset 选项。

## 条款：§9.5a–§9.5b、§12.10h 战斗补给支付（src/match/scorpion-combat-supply.ts）。
## 攻方在宣告时按存活步数付 token；守方整堆只付一次（≤1 RE 付 1T，否则 2T），
## 或由参战单位自身内部库存消耗。本模块只做支付口径，不触碰状态机步骤。

const Result := preload("res://scripts/core/result.gd")
const StepLoss := preload("res://scripts/rules/series/step_loss.gd")
const InternalStocks := preload("res://scripts/rules/series/internal_stocks.gd")


## 攻方支付：每枚攻方单位要么付足存活步数的 token，要么走自身内部库存。
## ledger 为 sp_payment.gd 的账面实例；返回 Result.success({ units }) 或失败回执。
static func attack_with_supply(state: Dictionary, ledger: RefCounted, attackers: Array,
		payments: Array, internal: Array, free_ids: Dictionary = {}) -> Dictionary:
	var participants_check := _require_participants(attackers, internal)
	if not participants_check.ok:
		return participants_check
	var totals := {}
	var spend: Dictionary = ledger.spend(payments, func(payment: Dictionary) -> bool:
		var unit_id := str(payment.get("unitId", ""))
		if not attackers.has(unit_id) or internal.has(unit_id):
			return false
		var unit: Dictionary = state.get("units", {}).get(unit_id, {})
		return ledger.can_use(unit, str(payment.get("dumpId", ""))))
	if not spend.ok:
		return spend
	for row: Dictionary in payments:
		var unit_id := str(row.get("unitId", ""))
		totals[unit_id] = int(totals.get(unit_id, 0)) + int(row.get("tokens", 0))
	var units: Dictionary = state.get("units", {}).duplicate(true)
	var waste := {}
	for id: String in attackers:
		var unit: Dictionary = units.get(id, {})
		if unit.is_empty():
			return Result.failure("supply_attacker_unit", "攻方算子不在盘面：%s" % id)
		if free_ids.has(id) or bool(unit.get("combatSupplyFree", false)):
			continue
		var cost := attack_supply_cost(unit)
		if internal.has(id):
			var drawn := _draw_internal(unit, cost, ledger, waste)
			if not drawn.ok:
				return drawn
			units[id] = drawn.value
		elif int(totals.get(id, 0)) != cost:
			return Result.failure("supply_attacker_payment",
				"每枚攻方单位须按存活步数付 1 token，或使用自身内部库存")
	var waste_rows: Array = waste.values()
	var waste_spend: Dictionary = ledger.spend(waste_rows, func(_row: Dictionary) -> bool: return true)
	if not waste_spend.ok:
		return waste_spend
	return Result.success({"units": units})


## §12.4/§9.5a：每步 1T。盘面提供印刷步数时，步数与 RE 分别计算。
static func attack_supply_cost(unit: Dictionary) -> int:
	if bool(unit.get("combatSupplyFree", false)):
		return 0
	if unit.has("printedSteps"):
		return maxi(0, int(unit.printedSteps) - int(unit.get("stepsLost", 0)))
	return StepLoss.remaining(unit)


## §12.4、§12.10g：盘上补给只付一次，参战者可分别使用储备或放弃补给。
## supplied 保留旧调用的全堆盘上付款标记，suppliedUnits 列出实际有补给的算子。
static func defend_with_supply(state: Dictionary, ledger: RefCounted, defenders: Array,
		payments: Array, internal: Array) -> Dictionary:
	if not payments.all(func(row: Variant) -> bool: return row is Dictionary) \
			or not internal.all(func(id: Variant) -> bool: return id is String):
		return Result.failure("supply_defender_payment", "防御补给计划格式无效")
	var participants_check := _require_participants(defenders, internal)
	if not participants_check.ok:
		return participants_check
	var stack: Array = []
	var all_defenders := []
	var external := []
	for id: String in defenders:
		var unit: Dictionary = state.get("units", {}).get(id, {})
		if unit.is_empty():
			return Result.failure("supply_defender_unit", "守方算子不在盘面：%s" % id)
		all_defenders.append(unit)
		if id not in internal:
			stack.append(unit)
			external.append(id)
	var cost := defensive_supply_cost(all_defenders)
	## 12.4 的整堆 cost 是盘上补给的总额；混合 12.10g 时，
	## 只用外部单位这一子堆的 cost 作为盘上付款上限，内部单位另走储备。
	var external_cost := mini(cost, defensive_supply_cost(stack)) if not stack.is_empty() else 0
	if payments.size() > 0:
		if stack.is_empty() or _total_tokens(payments) != external_cost:
			return Result.failure("supply_defender_payment", "领用盘上补给的守方须按战斗一次付清")
		var coverage := {}
		var spend: Dictionary = ledger.spend(payments, func(payment: Dictionary) -> bool:
			var dump_id := str(payment.get("dumpId", ""))
			var reached: Array = []
			for unit: Dictionary in stack:
				if ledger.can_use(unit, dump_id):
					reached.append(unit)
			for unit: Dictionary in reached:
				coverage[unit] = int(coverage.get(unit, 0)) + int(payment.get("tokens", 0))
			return reached.size() > 0)
		if not spend.ok:
			return spend
		for unit: Dictionary in stack:
			var unit_cost: int = _defensive_cost([unit])
			if int(coverage.get(unit, 0)) < unit_cost:
				return Result.failure("supply_defender_coverage",
					"每枚守方单位须能领到其所需的盘上战斗补给")
	else:
		external.clear()
	var units: Dictionary = state.get("units", {}).duplicate(true)
	var waste := {}
	for id: String in internal:
		## 12.10a 按该单位自身所需盘上补给判断是否还能用储备，
		## 不能拿整堆 2T 去要求一个 1 RE 单位必须有 2T 才准用储备。
		var unit_cost: int = _defensive_cost([units[id]])
		var drawn := _draw_internal(units[id], unit_cost, ledger, waste)
		if not drawn.ok:
			return drawn
		units[id] = drawn.value
	var waste_rows: Array = waste.values()
	var waste_spend: Dictionary = ledger.spend(waste_rows, func(_row: Dictionary) -> bool: return true)
	if not waste_spend.ok:
		return waste_spend
	return Result.success({"units": units, "supplied": not payments.is_empty() and internal.is_empty(),
		"suppliedUnits": external + internal})


## OCS v4.3 §12.4 防御战斗补给：整堆 ≤1 RE 付 1T，否则 2T；每堆只付一次。
static func defensive_supply_cost(units: Array) -> int:
	var total_re := 0.0
	var any := false
	for unit: Dictionary in units:
		if bool(unit.get("combatSupplyFree", false)) or bool(unit.get("defenseSupplyFree", false)):
			continue
		any = true
		total_re += maxf(0.0, float(unit.get("currentRe", float(unit.get("printedRe", 0))
			- float(unit.get("stepsLost", 0)))))
	if not any:
		return 0
	return 1 if total_re <= 1 else 2


## 提供可执行的守方付款方案，调用者负责显示及记录玩家选择。
static func defense_options(state: Dictionary, ledger: RefCounted, defenders: Array) -> Array:
	var all_units: Dictionary = state.get("units", {})
	var stack := []
	var regular := []
	var internal := []
	var options := [{"payments": [], "internalUnitIds": []}]
	if defenders.all(func(id: String) -> bool:
			return bool(all_units.get(id, {}).get("combatSupplyFree", false))):
		return options
	for id: String in defenders:
		var unit: Dictionary = all_units.get(id, {})
		if unit.is_empty():
			return options
		stack.append(unit)
	var cost := defensive_supply_cost(stack)
	if cost == 0:
		return options
	for id: String in defenders:
		var unit: Dictionary = all_units[id]
		var unit_cost: int = _defensive_cost([unit])
		if _internal_refusal(unit, unit_cost, ledger.available([unit], false)).is_empty():
			internal.append(id)
			options.append({"payments": [], "internalUnitIds": [id]})
		else:
			regular.append(unit)
	var payment := _defense_payment(ledger, stack, cost)
	if not payment.is_empty():
		options.append({"payments": payment, "internalUnitIds": []})
	if internal.size() > 1:
		options.append({"payments": [], "internalUnitIds": internal})
	if not internal.is_empty() and not regular.is_empty():
		var external_cost := mini(cost, _defensive_cost(regular))
		payment = _defense_payment(ledger, regular, external_cost)
		if not payment.is_empty():
			options.append({"payments": payment, "internalUnitIds": internal})
	return options


static func _defense_payment(ledger: RefCounted, units: Array, cost: int) -> Array:
	if units.is_empty():
		return []
	var needed := cost
	var payments := []
	for source: Dictionary in ledger.available(units):
		var take := mini(int(source.tokens), needed)
		payments.append({"dumpId": source.dumpId, "tokens": take})
		needed -= take
		if needed == 0:
			return payments
	return []


static func total_tokens(payments: Array) -> int:
	return _total_tokens(payments)


static func _total_tokens(payments: Array) -> int:
	var total := 0
	for row: Dictionary in payments:
		total += int(row.get("tokens", 0))
	return total


static func _defensive_cost(units: Array) -> int:
	return defensive_supply_cost(units)


## 内部库存只属于参战者本人；名单不得重复。
static func _require_participants(participants: Array, internal: Array) -> Dictionary:
	var seen := {}
	for id: String in internal:
		if seen.has(id):
			return Result.failure("supply_internal_duplicate", "内部库存名单重复：%s" % id)
		seen[id] = true
		if not participants.has(id):
			return Result.failure("supply_internal_participant", "内部库存只能属于参战者本人：%s" % id)
	return Result.success({})


## 消耗内部库存：尚有盘上可取补给时不允许走库存；库存等级 low → exhausted，exhausted 不可再用。
static func _internal_refusal(unit: Dictionary, cost: int, available: Array) -> Dictionary:
	if _total_tokens(available) >= cost:
		return Result.failure("supply_internal_obtainable", "该单位可领到所需的盘上战斗补给")
	if InternalStocks.missing_levels(unit.get("internalStocks")) == 2:
		return Result.failure("internal_stocks_exhausted", "该单位内部库存已耗尽")
	return {}


static func _draw_internal(unit: Dictionary, cost: int, ledger: RefCounted, waste: Dictionary) -> Dictionary:
	var available: Array = ledger.available([unit], false)
	var refusal := _internal_refusal(unit, cost, available)
	if not refusal.is_empty():
		return refusal
	var level := InternalStocks.missing_levels(unit.get("internalStocks"))
	var next_level: String = "exhausted" if level == 1 else "low"
	if int(unit.get("printedSteps", unit.get("printedRe", 0))) > 1:
		for payment: Dictionary in available:
			waste[str(payment.get("dumpId", ""))] = payment
	var next: Dictionary = unit.duplicate(true)
	next["internalStocks"] = next_level
	return Result.success(next)
