extends RefCounted

## 战役账簿适配：向现有 SP 付款判定提供盘面事实，再维护战役账和地图投影。
const Board := preload("res://scripts/rules/series/contracts/board.gd")
const Supply := preload("res://works/third-winter/rules/campaign_supply.gd")
const SpPayment := preload("res://works/third-winter/rules/sp_payment.gd")
const CombatSupply := preload("res://scripts/rules/series/combat_supply.gd")
const InternalStocks := preload("res://scripts/rules/series/internal_stocks.gd")


static func open(state: Dictionary, data: Dictionary, side: String, network: RefCounted = null) -> Dictionary:
	var board := {"units": state.get("opening", {}).get("units", {}), "dumps": {}, "cursor": state.get("cursor", {})}
	var by_hex: Dictionary = state.get("supplyDumps", {}).get(side, {})
	for hex: String in by_hex:
		if int(by_hex[hex]) > 0:
			board.dumps[Board.dump_id(side, hex)] = {"side": side, "hex": hex,
				"location": Board.DUMP_LOCATION_ON_MAP, "tokens": int(by_hex[hex])}
	var graph := network if network != null else Supply.network_for(state, data, side)
	return {"board": board, "ledger": SpPayment.new(board, side, data, graph)}


static func commit(state: Dictionary, side: String, settled: Dictionary) -> void:
	for id: String in settled.units:
		var unit: Dictionary = settled.units[id]
		if unit.get("side") == side:
			state.opening.units[id] = unit
	var by_hex: Dictionary = state.get("supplyDumps", {}).get(side, {})
	for hex: String in by_hex.keys():
		var prior: int = int(by_hex[hex])
		var key := Board.dump_id(side, hex)
		var left: int = int(settled.dumps.get(key, {}).get("tokens", 0))
		if prior > left:
			Supply.debit_dump(state, side, hex, prior - left)


## 预览分配一个目标所需的整 T。返回空数组表示库存不足。
static func allocate(sources: Array, needed: int) -> Array:
	var result := []
	var remaining := needed
	for source: Dictionary in sources:
		var take := mini(int(source.tokens), remaining)
		if take > 0:
			result.append({"dumpId": source.dumpId, "tokens": take})
			remaining -= take
		if remaining == 0:
			return result
	return []


## 给菜单生成一种合法的战斗付款组合。当前库存已耗尽的算子优先占用盘上补给。
static func attack_option(state: Dictionary, data: Dictionary, side: String, ids: Array,
		network: RefCounted) -> Dictionary:
	var preview := open(state, data, side, network)
	var units: Dictionary = preview.board.units
	var order := ids.duplicate()
	order.sort_custom(func(left: String, right: String) -> bool:
		return InternalStocks.missing_levels(units[left].get("internalStocks")) \
			> InternalStocks.missing_levels(units[right].get("internalStocks")))
	var internal := []
	var payments := []
	for id: String in order:
		var unit: Dictionary = units[id]
		var exhausted := InternalStocks.missing_levels(unit.get("internalStocks")) == 2
		var rows := allocate(preview.ledger.available([unit], exhausted), CombatSupply.attack_supply_cost(unit))
		if rows.is_empty():
			if exhausted:
				return {}
			internal.append(id)
			continue
		for row: Dictionary in rows:
			row["unitId"] = id
		payments.append_array(rows)
		if not preview.ledger.spend(rows, func(_row: Dictionary) -> bool: return true).ok:
			return {}
	var verified := open(state, data, side, network)
	var result := CombatSupply.attack_with_supply(verified.board, verified.ledger, ids, payments, internal)
	return {"payments": payments, "internal": internal} if result.ok else {}
