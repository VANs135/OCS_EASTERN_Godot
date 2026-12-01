extends RefCounted

## 通规判定在 `scripts/rules/series/combat_supply.gd`；本文件只把作品层调用转发过去。
const Series := preload("res://scripts/rules/series/combat_supply.gd")

static func attack_with_supply(state: Dictionary, ledger: RefCounted, attackers: Array,
		payments: Array, internal: Array) -> Dictionary :
	return Series.attack_with_supply(state, ledger, attackers, payments, internal)

static func defend_with_supply(state: Dictionary, ledger: RefCounted, defenders: Array,
		payments: Array, internal: Array) -> Dictionary :
	return Series.defend_with_supply(state, ledger, defenders, payments, internal)

static func defensive_supply_cost(units: Array) -> int :
	return Series.defensive_supply_cost(units)

static func total_tokens(payments: Array) -> int :
	return Series.total_tokens(payments)

static func _total_tokens(payments: Array) -> int :
	return Series._total_tokens(payments)

static func _defensive_cost(units: Array) -> int :
	return Series._defensive_cost(units)

static func _require_participants(participants: Array, internal: Array) -> Dictionary :
	return Series._require_participants(participants, internal)

static func _draw_internal(unit: Dictionary, cost: int, ledger: RefCounted, waste: Dictionary) -> Dictionary :
	return Series._draw_internal(unit, cost, ledger, waste)

