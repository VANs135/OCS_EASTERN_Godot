extends RefCounted

## OCS v4.3 §12.4 / §12.10g — 守方整堆盘上补给与部队储备混用。
## 两个 1 RE 守方：A 无可达补给、用储备；B 有 1T 盘上补给。

const Result := preload("res://scripts/core/result.gd")
const CombatSupply := preload("res://scripts/rules/series/combat_supply.gd")


class FakeLedger extends RefCounted:
	var rows_by_unit: Dictionary
	var spent := 0

	func _init(p_rows: Dictionary) -> void:
		rows_by_unit = p_rows

	func available(units: Array, _include_hq := true) -> Array:
		var out: Array = []
		for unit: Dictionary in units:
			for row: Dictionary in rows_by_unit.get(unit.get("id", ""), []):
				if not out.has(row):
					out.append(row)
		return out

	func can_use(_unit: Dictionary, _dump_id: String) -> bool:
		return true

	func spend(payments: Array, predicate: Callable) -> Dictionary:
		for row: Dictionary in payments:
			if not predicate.call(row):
				return Result.failure("supply_payment", "支付行不可用")
			spent += int(row.get("tokens", 0))
		return Result.success({})


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var state := {"units": {
		"a": {"id": "a", "side": "soviet", "combat": true, "printedRe": 1, "printedSteps": 1,
			"currentRe": 1, "stepsLost": 0, "internalStocks": "low", "hex": "x1"},
		"b": {"id": "b", "side": "soviet", "combat": true, "printedRe": 1, "printedSteps": 1,
			"currentRe": 1, "stepsLost": 0, "hex": "x1"},
	}}
	var mixed_ledger := FakeLedger.new({"a": [], "b": [{"dumpId": "d1", "tokens": 1}]})
	var mixed := CombatSupply.defend_with_supply(state, mixed_ledger, ["a", "b"],
		[{"dumpId": "d1", "tokens": 1}], ["a"])
	expect.call(mixed.ok, mixed.get("errorMessage", "1T + A 储备的混合守方付款应通过"))
	if mixed.ok:
		expect.call(mixed.value.units.a.internalStocks == "exhausted", "A 的储备降为 exhausted")
		expect.call(mixed.value.suppliedUnits == ["b", "a"], "实际有补给的算子为 B + A")
		expect.call(mixed.value.supplied == false, "混合付款不再冒充全堆盘上付款")
	expect.call(mixed_ledger.spent == 1, "只花 1T 盘上补给，不按整堆 2T 收")

	var short := CombatSupply.defend_with_supply(state, mixed_ledger, ["a", "b"],
		[{"dumpId": "d1", "tokens": 1}], [])
	expect.call(not short.ok and short.errorCode == "supply_defender_payment",
		"全外部 1T 仍不足以覆盖整堆 2 RE")

	var full_ledger := FakeLedger.new({"a": [], "b": [{"dumpId": "d1", "tokens": 2}]})
	var full := CombatSupply.defend_with_supply(state, full_ledger, ["a", "b"],
		[{"dumpId": "d1", "tokens": 2}], ["a"])
	expect.call(not full.ok and full.errorCode == "supply_defender_payment",
		"混合时按外部子堆 1T 收，不接受多付 2T")

	var options := CombatSupply.defense_options(state,
		FakeLedger.new({"a": [], "b": [{"dumpId": "d1", "tokens": 1}]}), ["a", "b"])
	var found_mixed := false
	for option: Dictionary in options:
		if option.get("internalUnitIds") == ["a"] and option.get("payments") == [
				{"dumpId": "d1", "tokens": 1}]:
			found_mixed = true
	expect.call(found_mixed, "defense_options 提供 A 储备 + B 付 1T 的合法混合方案")
	expect.call(not CombatSupply.defense_options(state,
		FakeLedger.new({"a": [], "b": [{"dumpId": "d1", "tokens": 1}]}), ["a", "b"]).is_empty(),
		"守方付款菜单非空")
