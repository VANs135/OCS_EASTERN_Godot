extends RefCounted

## 初设条件随具体算子保存。候选格和命令校验复用同一组规则。
const Result := preload("res://scripts/core/result.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")
const Stacking := preload("res://scripts/rules/series/stacking.gd")


static func piece(game: RefCounted, id: String) -> Dictionary:
	return game.state.units.get(id, game.state.get("setupSp", {}).get(id, {}))


static func items(game: RefCounted, side: String) -> Array:
	var result: Array = []
	for unit: Dictionary in game.state.units.values() + game.state.get("setupSp", {}).values():
		if unit.side == side and unit.has("setupRule"):
			result.append(unit)
	return result


static func pending(game: RefCounted, side: String) -> int:
	var count := 0
	for unit: Dictionary in items(game, side):
		if unit.hex == "":
			count += 1
	return count


static func _size(unit: Dictionary) -> float:
	if not unit.get("combat", false):
		return 0.0
	return maxf(0, float(unit.printedRe) - float(unit.stepsLost))


static func _reason(game: RefCounted, unit: Dictionary, hex: String) -> String:
	if not game.board.area.has(hex):
		return "目的格不在剧本范围内"
	var rule: Dictionary = unit.setupRule
	var allowed := false
	var total := _size(unit)
	for other: Dictionary in game.units_at(hex):
		if other.side != unit.side:
			return "不能与敌方单位同格"
		if other.id != unit.id:
			total += _size(other)
			if rule.type == "any_hq" and other.get("hq", false):
				allowed = true
	if rule.type != "any_hq":
		for anchor: String in rule.anchors:
			if game.board.distance(anchor, hex) <= rule.radius:
				allowed = true
	if not allowed:
		return rule.label
	if total > Stacking.limit():
		return "%s 超过堆叠上限，请先散开" % hex
	return ""


static func candidates(game: RefCounted, unit: Dictionary) -> Dictionary:
	var possible := {}
	var rule: Dictionary = unit.get("setupRule", {})
	if rule.is_empty():
		return {}
	if rule.type == "any_hq":
		for hq: Dictionary in game.state.units.values():
			if hq.side == unit.side and hq.get("hq", false) and hq.hex != "":
				possible[hq.hex] = true
	else:
		for anchor: String in rule.anchors:
			possible[anchor] = true
		for step in range(rule.radius):
			for hex: String in possible.keys():
				for neighbor: String in game.board.neighbors_of(hex):
					possible[neighbor] = true
	for hex: String in possible.keys():
		if _reason(game, unit, hex) != "":
			possible.erase(hex)
	return possible


static func common_candidates(game: RefCounted, ids: Array) -> Dictionary:
	if ids.is_empty():
		return {}
	var legal := candidates(game, piece(game, ids[0]))
	for hex: String in legal.keys():
		var total := 0.0
		for other: Dictionary in game.units_at(hex):
			if not ids.has(other.id):
				total += _size(other)
		for id: String in ids:
			var unit := piece(game, id)
			total += _size(unit)
			if total > Stacking.limit() or _reason(game, unit, hex) != "":
				legal.erase(hex)
				break
	return legal


static func move(game: RefCounted, id: String, target: String) -> Dictionary:
	var unit := piece(game, id)
	if not game.is_setup_open() or not unit.has("setupRule") or unit.side != game.actor():
		return Result.failure("setup:fixed", "只能调整剧本指定的本方可变初设")
	var reason := _reason(game, unit, target)
	if reason != "":
		return Result.failure("setup:target", reason)
	if unit.kind == "sp" and unit.hex != target:
		var dumps: Dictionary = game.state.dumps
		if unit.hex != "":
			var previous := Board.dump_id(unit.side, unit.hex)
			if int(dumps.get(previous, {}).get("tokens", 0)) < int(unit.tokens):
				return Result.failure("setup:stock", "原格补给不足")
			dumps[previous].tokens -= unit.tokens
			if dumps[previous].tokens == 0:
				dumps.erase(previous)
		var key := Board.dump_id(unit.side, target)
		if not dumps.has(key):
			dumps[key] = {"side": unit.side, "location": "hex", "hex": target, "tokens": 0}
		dumps[key].tokens += unit.tokens
	unit.hex = target
	game._log("初设 %s → %s" % [unit.name, target])
	return Result.success(true)


static func validate(game: RefCounted, side: String) -> Dictionary:
	var count := pending(game, side)
	if count > 0:
		return Result.failure("setup:pending", "还有 %d 项未部署，请检查单位和补给栏" % count)
	# 移动指挥部后重新核对所有必须与它同格的条目。
	for unit: Dictionary in items(game, side):
		var reason := _reason(game, unit, unit.hex)
		if reason != "":
			return Result.failure("setup:invalid", "%s %s · %s" % [unit.hex, unit.name, reason])
	return Result.success(true)
