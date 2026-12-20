extends RefCounted

const Attrition := preload("res://scripts/rules/series/attrition.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")


static func open(game: RefCounted) -> void:
	game.state["supplyDecisions"] = {}
	game.state["forageUnits"] = {}
	game.state["foragedHqs"] = {}
	var network: RefCounted = game.board.supply_network(game.state, game.actor())
	for unit: Dictionary in game.state.units.values():
		if not _is_hq(game, unit):
			continue
		if network.has_trace(unit.hex):
			unit.erase("hqCutSince")
		elif not unit.has("hqCutSince"):
			unit["hqCutSince"] = game.state.turn


static func _is_hq(game: RefCounted, unit: Dictionary) -> bool:
	var definition: Dictionary = game.catalog.groundUnits.get(unit.get("definitionId"), {})
	return unit.side == game.actor() and not unit.hex.is_empty() and definition.has("throwRange")


static func forage_options(game: RefCounted) -> Array:
	var actor: String = game.actor()
	if game.state.phase != Phase.SUPPLY or not game.state.pending.is_empty() or game.state.supplyCaches[actor] < 1:
		return []
	var network: RefCounted = game.board.supply_network(game.state, actor)
	var choices := []
	for hq: Dictionary in game.state.units.values():
		if not _is_hq(game, hq) or hq.get("hqCutSince") != game.state.turn or hq.get("spearhead", false) \
				or game.state.foragedHqs.has(hq.id) or hq.get("disorganized", false):
			continue
		if not network.in_throw_range(hq.id, hq.hex):
			continue
		var covered := [hq.id]
		for unit: Dictionary in game.state.units.values():
			if unit.id != hq.id and unit.side == actor and unit.get("combat", false) and not unit.hex.is_empty() \
					and not unit.get("spearhead", false) and not game.state.supplyDecisions.has(unit.hex) \
					and not game.state.forageUnits.has(unit.id) and network.in_throw_range(hq.id, unit.hex):
				covered.append(unit.id)
		choices.append({"hqId": hq.id, "name": hq.name, "hex": hq.hex, "unitIds": covered})
	return choices


static func forage(game: RefCounted, hq_id: String) -> Dictionary:
	for choice: Dictionary in forage_options(game):
		if choice.hqId != hq_id:
			continue
		game.state.supplyCaches[game.actor()] -= 1
		game.state.foragedHqs[hq_id] = true
		for id: String in choice.unitIds:
			game.state.forageUnits[id] = true
		game._log("%s · 花 1 枚缓存，让 %d 个单位临时取得补给" % [choice.name, choice.unitIds.size()])
		return Result.success(true)
	return Result.failure("smolensk:supply-cache-forage", "仅可在补给阶段向首次断补且能投递的友方 HQ 花缓存")


static func groups(game: RefCounted) -> Array:
	var rows: Array = game.trace_rows(game.actor())
	var handled: Dictionary = game.state.get("supplyDecisions", {})
	for row: Dictionary in rows:
		row["decision"] = handled.get(row.hex, "")
		if not row.trace.is_empty() or not row.decision.is_empty():
			continue
		var covered: Dictionary = game.state.get("forageUnits", {})
		var stack := _stack(game, row.hex).filter(func(unit: Dictionary) -> bool: return not covered.has(unit.id))
		if stack.is_empty():
			row["decision"] = "forage"
			continue
		var equivalents := 0.0
		var steps := 0
		var rating := 0
		for unit: Dictionary in stack:
			equivalents += maxf(0, float(unit.printedRe) - float(unit.stepsLost))
			steps += int(unit.steps)
			rating = maxi(rating, int(game.unit_stats(unit).ar))
		var cost := maxi(1, ceili(equivalents / 2.0))
		var candidates: Array = game.payment_sources(stack[0], cost)
		for unit: Dictionary in stack.slice(1):
			var other: Array = game.payment_sources(unit, cost)
			var ids: Array = other.map(func(item: Dictionary): return item.id)
			candidates = candidates.filter(func(item: Dictionary): return ids.has(item.id))
		row.merge({"cost": cost, "payments": candidates, "steps": steps, "rating": rating,
			"unitIds": stack.map(func(unit: Dictionary): return unit.id)})
	return rows


static func _stack(game: RefCounted, hex: String) -> Array:
	return game.units_at(hex).filter(func(unit: Dictionary):
		return unit.side == game.actor() and unit.get("combat", false))


static func choose(game: RefCounted, hex: String, source: String) -> Dictionary:
	if game.state.phase != Phase.SUPPLY or not game.state.pending.is_empty():
		return Result.failure("smolensk:supply-phase", "当前不能处理断补堆叠")
	for row: Dictionary in groups(game):
		if row.hex != hex or not row.has("unitIds"):
			continue
		if source == "":
			return _roll(game, row)
		for payment: Dictionary in row.payments:
			if payment.id == source:
				game.spend(payment.id, row.cost)
				game.state.supplyDecisions[hex] = "fed"
				game._log("%s · 付 %dT 供养" % [hex, row.cost])
				return Result.success(true)
	return Result.failure("smolensk:supply-source", "该堆已经处理或补给源无效")


static func _roll(game: RefCounted, row: Dictionary) -> Dictionary:
	var draw := Rng.roll_2d6(game.state.rng)
	if not draw.ok:
		return draw
	var dice: Array = draw.value.value.faces
	var loss := Attrition.loss(row.steps, clampi(row.rating, 0, 5), dice)
	if loss < 0:
		return Result.failure("smolensk:attrition", "无法计算断补损耗")
	game.state.rng = draw.value.rng
	if loss == 0:
		game.state.supplyDecisions[row.hex] = "cut"
	else:
		game.state.pending = {"kind": "attrition", "hex": row.hex, "dice": dice, "losses": loss, "units": row.unitIds}
	game._log("%s · 断补骰 %s · %d 步损" % [row.hex, str(dice), loss])
	return Result.success(true)


static func assign(game: RefCounted, losses: Dictionary) -> Dictionary:
	var pending: Dictionary = game.state.pending
	if pending.get("kind") != "attrition":
		return Result.failure("smolensk:attrition-window", "没有待分配的断补损耗")
	var total := 0
	for id: String in losses:
		if not pending.units.has(id) or int(losses[id]) < 0 or int(losses[id]) > int(game.state.units[id].steps):
			return Result.failure("smolensk:attrition-unit", "请向该堆仍在场的单位分配")
		total += int(losses[id])
	if total != int(pending.losses):
		return Result.failure("smolensk:attrition-count", "分配总数须等于 %s" % pending.losses)
	for id: String in losses:
		var unit: Dictionary = game.state.units[id]
		unit.steps -= int(losses[id])
		unit.stepsLost += int(losses[id])
		if unit.steps == 0:
			unit["destroyedByEnemy"] = false
			game.state.deadPile.append(unit.duplicate(true))
			game.state.units.erase(id)
	game.state.supplyDecisions[pending.hex] = "cut"
	game.state.pending = {}
	game._log("%s · 断补损耗已分配" % pending.hex)
	return Result.success(true)


static func close(game: RefCounted) -> Dictionary:
	var rows := groups(game)
	for row: Dictionary in rows:
		if row.has("unitIds"):
			return Result.failure("smolensk:supply-pending", "请先处理 %s 的断补堆叠" % row.hex)
	for row: Dictionary in rows:
		for unit: Dictionary in _stack(game, row.hex):
			unit.outOfSupply = row.trace.is_empty() and row.decision != "fed" \
				and not game.state.get("forageUnits", {}).has(unit.id)
	return Result.success(true)
