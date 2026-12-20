extends RefCounted

## 斯摩棱斯克补给阶段薄封装：规则链在 L1 `supply_actions.gd`，这里只装配作品上下文并落补丁。

const Result := preload("res://scripts/core/result.gd")
const SupplyActions := preload("res://scripts/rules/series/actions/supply_actions.gd")


static func _context(game: RefCounted) -> Dictionary:
	return {
		"state": game.state,
		"actor": game.actor(),
		"definitions": game.catalog.groundUnits,
		"errorNamespace": "smolensk",
		"networkFor": func(side: String) -> Variant: return game.board.supply_network(game.state, side),
		"unitStats": Callable(game, "unit_stats"),
		"paymentSources": Callable(game, "payment_sources"),
	}


static func _apply(game: RefCounted, planned: Dictionary) -> Dictionary:
	if not planned.ok:
		return planned
	game._apply_action_patch(planned.value.patch)
	return Result.success(planned.value)


static func open(game: RefCounted) -> void:
	var planned := SupplyActions.plan_open(_context(game))
	if planned.ok:
		game._apply_action_patch(planned.value.patch)


static func forage_options(game: RefCounted) -> Array:
	return SupplyActions.forage_options(_context(game))


static func forage(game: RefCounted, hq_id: String) -> Dictionary:
	return _apply(game, SupplyActions.plan_forage(_context(game), hq_id))


static func groups(game: RefCounted) -> Array:
	return SupplyActions.groups(_context(game))


static func choose(game: RefCounted, hex: String, source: String) -> Dictionary:
	return _apply(game, SupplyActions.plan_choose(_context(game), hex, source))


static func assign(game: RefCounted, losses: Dictionary) -> Dictionary:
	return _apply(game, SupplyActions.plan_assign(_context(game), losses))


static func recovery_duties(game: RefCounted) -> Array:
	return SupplyActions.recovery_duties(_context(game))


## 吃地图累计等价物后的本批实付 T（与 L1 12.6c 一致）。
static func feeding_cost(fed_re: float, equivalents: float) -> int:
	return SupplyActions.feeding_cost_t(fed_re, equivalents)


static func recover(game: RefCounted) -> Dictionary:
	return _apply(game, SupplyActions.plan_recovery(_context(game)))


static func assess(game: RefCounted) -> Array:
	return SupplyActions.assess(_context(game))


static func eat(game: RefCounted, unit_ids: Array, source: String) -> Dictionary:
	return _apply(game, SupplyActions.plan_eat(_context(game), unit_ids, source))


static func close(game: RefCounted) -> Dictionary:
	return _apply(game, SupplyActions.plan_close(_context(game)))