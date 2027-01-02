extends RefCounted

## 12.5c A / B。编队共享同一取油点或同一个投送 HQ，HQ 法只覆盖独立单位。
const Result := preload("res://scripts/core/result.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const COST := 4


static func method_for(game: RefCounted, unit: Dictionary) -> String:
	var state: Dictionary = game.state
	if game.is_setup_open() or state.outcome != "" or not state.pending.is_empty() \
			or unit.is_empty() or unit.hex == "" or unit.side != game.actor() \
			or state.spent.has(unit.id) or state.get("stopped", {}).has(unit.id):
		return ""
	if not Fuel.bulk_window_open("playing", "player-turn", state.phasing, state.phase, unit.side,
			false, false, str(state.weather.get("ground", "")), 0):
		return ""
	var definition: Dictionary = game.catalog.groundUnits.get(unit.get("definitionId", ""), {})
	if unit.get("hq", false) or definition.has("throwRange"):
		if unit.get("disorganized", false) or unit.get("mode") == "strategic":
			return ""
		return "" if unit.get("hqFuelPaid", false) else "hq"
	var formation := str(unit.get("formation", ""))
	if formation != "" and (unit.get("combat", false) or unit.get("transportPoints", 0) > 0):
		# 12.5c-A：一次编队法覆盖整个编队；已有编内单位获得编队油后，
		# 其余单位只能走单独单位法（不得再用另一来源重复支付编队法）。
		var has_mate := false
		for other: Dictionary in state.units.values():
			if other.side != unit.side or other.get("formation") != formation \
					or not other.get("combat", false) or other.hex == "":
				continue
			if other.has("bulkFuel"):
				return ""
			if str(other.id) != str(unit.id):
				has_mate = true
		if has_mate:
			return "formation"
	return ""


static func coverage(game: RefCounted, unit: Dictionary, method: String, source_hex: String) -> Array:
	var net: RefCounted = game.board.supply_network(game.state, unit.side)
	var via := ""
	if method == "formation" and not net.can_draw_dump(unit.hex, source_hex):
		for hq: Dictionary in net.headquarters_in_range(unit.hex):
			if net.can_use_dump_via(hq.id, unit.hex, source_hex, unit):
				via = hq.id
				break
		if via == "":
			return []
	var covered: Array = []
	for other: Dictionary in game.state.units.values():
		if other.side != unit.side or other.hex == "" or not other.get("combat", false):
			continue
		if method == "hq":
			if other.id == unit.id or (Fuel.is_independent(other) and net.in_throw_range(unit.id, other.hex, other)):
				covered.append(other.id)
		elif other.get("formation") == unit.formation and not other.has("bulkFuel"):
			var reached: bool = net.can_draw_dump(other.hex, source_hex) if via == "" \
				else net.can_use_dump_via(via, other.hex, source_hex, other)
			if reached:
				covered.append(other.id)
	return covered


static func pay(game: RefCounted, id: String, source: String, method: String) -> Dictionary:
	var unit: Dictionary = game.state.units.get(id, {})
	if method not in ["formation", "hq"] or method != method_for(game, unit):
		return Result.failure("fuel:method", "当前不能执行这项加油操作")
	for stock: Dictionary in game.payment_sources(unit, COST, "fuel"):
		if stock.id != source:
			continue
		var targets := coverage(game, unit, method, stock.hex)
		if targets.is_empty():
			return Result.failure("fuel:empty", "此来源未覆盖需要加油的编队单位")
		if game.state.dumps.has(source):
			game.state.dumps[source].tokens -= COST
		else:
			game.state.units[source].cargo -= COST
		if method == "hq":
			unit["hqFuelPaid"] = true
		for target: String in targets:
			var member: Dictionary = game.state.units[target]
			member["fueled"] = true
			member["bulkFuel"] = method
			member.erase("fueledPhase")
		game.clear_caches()
		game._log("%s · %s加油 1 SP，覆盖 %d 枚" % [unit.name, "指挥部" if method == "hq" else "编队", targets.size()])
		return Result.success(true)
	return Result.failure("fuel:source", "请选择可达且至少有 1 SP 的补给来源")


static func expire(state: Dictionary, cleanup_side: String) -> void:
	for unit: Dictionary in state.units.values():
		if unit.has("fueledPhase"):
			unit.erase("fueledPhase")
			unit["fueled"] = false
		if unit.side == cleanup_side and unit.has("bulkFuel"):
			unit.erase("bulkFuel")
			unit.erase("hqFuelPaid")
			unit["fueled"] = false
