extends RefCounted

## Smolensk §2.3d、§1.7；复用通规轰炸表、列位和 RE 计算。
const Result := preload("res://scripts/core/result.gd")
const Barrage := preload("res://scripts/rules/series/barrage.gd")
const Resolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Cache := preload("res://works/smolensk/rules/supply_cache.gd")


static func artillery_plan(compiled: Dictionary, table: Dictionary, facts: Dictionary, batteries: Array) -> Dictionary:
	var stack := Compiled.veto(compiled, "barrageStack", facts)
	if not stack.ok:
		return stack
	if stack.value != null:
		return Result.failure(stack.value.code, stack.value.message)
	var volley := Resolution.volley_strength(batteries)
	if not volley.ok:
		return volley
	var eligibility := facts.merged({"kind": "artillery", "total_value": volley.value.strength}, true)
	var check := Barrage.can_barrage(eligibility)
	if not check.ok:
		return Result.failure("smolensk:barrage-window", check.reason)
	var payment := Cache.shells(table, volley.value.strength, int(facts.get("markers", 0)),
		int(facts.get("heldMarkers", 0)), int(facts.get("availableT", 0)), int(facts.get("shellsPerMarkerT", 0)),
		facts.get("usesHqThrow") == true)
	if not payment.ok:
		return payment
	var shift := Resolution.shift_sum(Resolution.shifts(facts))
	var column := clampi(int(payment.value.affordableColumn) + shift, 0, table.columns.size() - 1)
	return Result.success({"batteries": volley.value.batteries, "payment": payment.value,
		"baseStrength": volley.value.strength, "finalColumn": column, "label": table.columns[column]})


static func artillery_outcome(table: Dictionary, plan: Dictionary, dice: Array) -> Dictionary:
	if dice.size() != 2 or not dice.all(func(die: Variant) -> bool: return die is int and die >= 1 and die <= 6):
		return Result.failure("smolensk:barrage-dice", "轰炸表须使用两枚 1D6")
	var row := int(dice[0]) + int(dice[1]) - 2
	var col := int(plan.get("finalColumn", -1))
	if row < 0 or row >= table.matrix.size() or col < 0 or col >= table.matrix[row].size():
		return Result.failure("smolensk:barrage-cell", "轰炸表没有对应行列")
	return Result.success({"code": table.matrix[row][col], "dice": dice.duplicate(), "column": col})
