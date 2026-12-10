extends RefCounted

## 条款：§6.2a–§6.2c（地形效果与额外消耗）
## OCS 6.2a–d terrain/side selection (packages/series/src/ground-terrain.ts).
## Costs are Variant: a number, "all" (motorised may not enter at all) or null (impassable).

const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")


## Any impassable terrain makes the whole hex impassable; "all" wins over numbers.
static func most_expensive(costs: Array) -> Variant:
	if costs.is_empty():
		return null
	for value: Variant in costs:
		if value == null:
			return null
	for value: Variant in costs:
		if value is String:
			return "all"
	var best := -INF
	for value: Variant in costs:
		best = maxf(best, float(value))
	return best


## A usable route replaces the hex cost; otherwise hex plus hexside, capped by impassability.
static func select_cost(hex: Variant, hexside: Variant, routes: Array) -> Variant:
	if not routes.is_empty():
		var best := INF
		for value: Variant in routes:
			best = minf(best, float(value))
		return best
	if hex == null or hexside == null:
		return null
	if hex is String or hexside is String:
		return "all"
	return float(hex) + float(hexside)


## 印刷 TEC 的移动列顺序为履带、轮式、步行。空白沿用 Dry；P 禁行。
## 旧词 truck 在入口归一化为 wheel。
static func chart_cost(row: Dictionary, weather: String, mobility: String) -> Variant:
	var column := ["track", "wheel", "leg"].find(UnitModel.normalize_mobility(mobility))
	if column < 0:
		return null
	var dry: Array = row.get("dry", [])
	var values: Array = row.get(weather, [])
	var entry: Variant = values[column] if column < values.size() else null
	if entry == null or (entry is String and entry == "-"):
		entry = dry[column] if column < dry.size() else null
	if entry is int or entry is float:
		return float(entry)
	match str(entry).to_lower():
		"all": return "all"
		"½", "1/2": return 0.5
		"1/3": return 1.0 / 3.0
	var text := str(entry).trim_prefix("+")
	return float(text) if text.is_valid_float() else null
