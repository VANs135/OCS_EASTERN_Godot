extends RefCounted

## §12.3 / §12.6 / §12.7 通规动作支持：把只读盘面事实装配成 SupplyNetwork 快照。
## 作品只负责收集补给源、控制格、HQ 与延补队事实，并注入盘面/可达性回调。

const SupplyNetwork := preload("res://scripts/rules/series/supply_network.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")


static func build(context: Dictionary) -> RefCounted:
	var state := Support.state_of(context)
	var side := str(context.get("side", ""))
	var board := Support.board_of(context)
	var neighbors: Dictionary = board.get("neighbors", {})
	var units: Dictionary = state.get("units", {})
	var raw_zoc: Array = Zoc.enemy_zoc(units, side, neighbors)
	var enemies := Support.combat_hexes(state, PhaseOrder.other_side(side))
	var board_contract := {
		"hasHex": context.get("hasHex", Callable()),
		"neighbors": context.get("neighborsOf", Callable()),
		"traceCost": context.get("traceCost", Callable()),
		"detrainable": context.get("detrainable", Callable()),
		"railCanTrace": context.get("railCanTrace", Callable()),
	}
	if context.has("roadCanTrace"):
		board_contract["roadCanTrace"] = context.get("roadCanTrace")
	if context.has("railNeighbors"):
		board_contract["railNeighbors"] = context.get("railNeighbors")
	return SupplyNetwork.new(board_contract, {
		"sources": context.get("sources", []),
		"controlled": context.get("controlled", []),
		"enemyCombat": enemies.keys(),
		"unnegatedEnemyZoc": Zoc.unnegated(raw_zoc, Support.combat_hexes(state, side)),
		"headquarters": context.get("headquarters", []),
		"extenders": context.get("extenders", []),
		"hqUnitAllowed": context.get("hqUnitAllowed", Callable()),
	})