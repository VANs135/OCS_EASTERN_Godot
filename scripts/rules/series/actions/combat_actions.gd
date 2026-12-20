extends RefCounted

## L1 通规动作：地面战斗宣布、候选判定与战力预览（OCS v4.3 §9.3–§9.5、§9.11d）。
## 只读 context.state；单位定义、模式状态、盘面地形与战斗补给来源由 context 提供。

const Result := preload("res://scripts/core/result.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const CombatSupply := preload("res://scripts/rules/series/combat_supply.gd")
const CombatTerrain := preload("res://scripts/rules/series/combat_terrain.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")

const COMBAT_LINE_ORDER := ["Open", "Close", "Very Close", "Extr Close"]


static func can_attack(context: Dictionary, unit: Dictionary, target: String) -> bool:
	var state := Support.state_of(context)
	var actor := _actor(context)
	if unit.is_empty() or str(unit.get("side", "")) != actor or str(unit.get("hex", "")) == "" \
			or not unit.get("attackCapable", false):
		return false
	if str(unit.get("lastAttack", "")) == str(state.get("phase", "")):
		return false
	if not Support.neighbors_of(context, str(unit.hex)).has(target):
		return false
	if str(state.get("phase", "")) == PhaseOrder.EXPLOITATION \
			and not unit.get("exploit", false) and not unit.get("released", false):
		return false
	if not bool(_unit_stats(context, unit).get("canAttack", false)):
		return false
	return _move_cost(context, str(unit.hex), target, str(unit.get("mobility", ""))) != null


static func candidate(context: Dictionary, id: String, target: String) -> bool:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, id)
	return not unit.is_empty() and can_attack(context, unit, target)


static func declare(context: Dictionary, ids: Array, hex: String) -> Dictionary:
	var state := Support.state_of(context)
	var phase := str(state.get("phase", ""))
	var pending: Variant = state.get("pending", {})
	var pending_empty: bool = pending is Dictionary and (pending as Dictionary).is_empty()
	if phase not in [PhaseOrder.COMBAT, PhaseOrder.EXPLOITATION] or not pending_empty:
		return Result.failure(_code(context, "combat-window"), "当前不可宣布地面战斗")
	var attacked: Dictionary = _dict(state.get("attacked", {}))
	if not Support.area_has(context, hex) or attacked.has(phase + ":" + hex):
		return Result.failure(_code(context, "combat-target"), "该格在活动范围外或本阶段已被攻击")
	var actor := _actor(context)
	var units: Dictionary = _dict(state.get("units", {}))
	var attackers: Array = []
	var seen := {}
	for raw_id: Variant in ids:
		var id := str(raw_id)
		var unit: Dictionary = _dict(units.get(id, {}))
		if unit.is_empty() or seen.has(id) or not can_attack(context, unit, hex):
			return Result.failure(_code(context, "combat-attacker"), "名单中含不可参战或重复单位")
		seen[id] = true
		attackers.append(unit)
	var defenders: Array = []
	for unit: Dictionary in Support.units_at(state, hex):
		if str(unit.get("side", "")) != actor and unit.get("combat", false):
			defenders.append(unit)
	if attackers.is_empty() or defenders.is_empty():
		return Result.failure(_code(context, "combat-participants"), "须选择邻接攻方和有守军的目标")
	var attack_cost := 0
	for unit: Dictionary in attackers:
		attack_cost += CombatSupply.attack_supply_cost(unit)
	var defense_cost := CombatSupply.defensive_supply_cost(defenders)
	return Result.success({"hex": hex, "attackers": attackers, "defenders": defenders,
		"attackCost": attack_cost, "defenseCost": defense_cost,
		"attackSources": common_sources(context, attackers, attack_cost),
		"defenseSources": common_sources(context, defenders, defense_cost)})


static func common_sources(context: Dictionary, units: Array, tokens: int) -> Array:
	if units.is_empty():
		return []
	var cb := _callable(context, "paymentSources")
	if not cb.is_valid():
		return []
	var first: Variant = cb.call(units[0], tokens, "combat")
	var common: Array = first if first is Array else []
	for unit: Dictionary in units.slice(1):
		var next_raw: Variant = cb.call(unit, tokens, "combat")
		var ids: Array = []
		if next_raw is Array:
			for row: Variant in next_raw:
				if row is Dictionary:
					ids.append(str((row as Dictionary).get("id", "")))
		common = common.filter(func(row: Variant) -> bool:
			return row is Dictionary and ids.has(str((row as Dictionary).get("id", ""))))
	return common


## 战斗面板宣布步的只读预览：不消耗补给、不掷骰，仅按当前参战与守方补给选择给出地形列和战力。
static func preview(context: Dictionary, ids: Array, hex: String, defense_supplied: bool) -> Dictionary:
	var plan := declare(context, ids, hex)
	if not plan.ok:
		return plan
	var computed := strengths(context, plan.value, defense_supplied)
	return Result.success({"attack": computed.attack, "defense": computed.defense, "category": computed.category})


static func strengths(context: Dictionary, setup: Dictionary, defense_supplied: bool) -> Dictionary:
	var board := Support.board_of(context)
	var cells: Dictionary = _dict(board.get("cells", {}))
	var hex := str(setup.get("hex", ""))
	var cell: Dictionary = _dict(cells.get(hex, {}))
	var min_odds := INF
	var selected := {}
	for raw_feature: Variant in _array(cell.get("terrainsPresent", [])):
		var feature := str(raw_feature)
		var category := str(_dict(_dict(board.get("features", {})).get(feature, {})).get("combatLine", ""))
		var attack := 0.0
		var defense := 0.0
		for unit: Dictionary in _array(setup.get("attackers", [])):
			attack += _strength(context, unit, feature, hex, true, true)
		for unit: Dictionary in _array(setup.get("defenders", [])):
			defense += _strength(context, unit, feature, hex, false, defense_supplied)
		var odds: float = attack / defense if defense > 0 else INF
		if selected.is_empty() or odds < min_odds or (odds == min_odds and
				COMBAT_LINE_ORDER.find(category) > COMBAT_LINE_ORDER.find(str(selected.category))):
			min_odds = odds
			selected = {"attack": attack, "defense": defense, "category": category}
	if selected.is_empty():
		selected = {"attack": 0.0, "defense": 0.0, "category": ""}
	return selected


static func _strength(context: Dictionary, unit: Dictionary, feature: String, hex: String,
		attacking: bool, supplied: bool) -> float:
	var definitions: Dictionary = _dict(context.get("definitions", {}))
	var definition: Dictionary = _dict(definitions.get(str(unit.get("definitionId", "")), {}))
	var factors: Dictionary = _dict(definition.get("factors", {}))
	var face: Dictionary = _dict(factors.get(str(unit.get("mode", "combat")), {}))
	var effect := Modes.ground_mode_effect(_mode_state(context, unit))
	var classes: Dictionary = _dict(definition.get("classes", {}))
	var combat_class := str(classes.get("combatClass", "other"))
	var feature_row: Dictionary = _dict(_dict(Support.board_of(context).get("features", {})).get(feature, {}))
	var attack_table: Dictionary = _dict(feature_row.get("attack", {}))
	var row: Dictionary = _dict(attack_table.get(combat_class, {}))
	var terrain_mult := _multiplier(row, attacking)
	if attacking:
		var crossing := Support.edge_between(context, str(unit.get("hex", "")), hex)
		var river := str(crossing.get("river", ""))
		if river != "":
			var river_name := str({"minor": "Minor River", "major": "Major River",
				"lake": "Lake/Blocked"}.get(river, ""))
			var river_row: Dictionary = _dict(_dict(_dict(
				Support.board_of(context).get("features", {})).get(river_name, {})).get("attack", {}))
			terrain_mult *= _multiplier(_dict(river_row.get(combat_class, {})), true)
	var printed := 0.0 if unit.get("bracketed", false) else float(face.get("attack", 0))
	return CombatTerrain.strength({"attacking": attacking, "printedRe": unit.get("printedRe", 0),
		"stepsLost": unit.get("stepsLost", 0), "strength": printed,
		"attackFactor": effect.attackFactor, "defenseFactor": effect.defenseFactor,
		"supplied": supplied, "outOfSupply": unit.get("outOfSupply", false),
		"combatClass": combat_class}, {}) * terrain_mult


static func _multiplier(row: Dictionary, attacking: bool) -> float:
	if str(row.get("kind", "")) != "multiplier" or (row.get("attackerOnly", false) and not attacking):
		return 1.0
	var mult: Array = _array(row.get("mult", [1, 1]))
	if mult.size() < 2:
		return 1.0
	return float(mult[0]) / float(mult[1])


static func _actor(context: Dictionary) -> String:
	var state := Support.state_of(context)
	return str(context.get("actor", state.get("phasing", "")))


static func _unit_stats(context: Dictionary, unit: Dictionary) -> Dictionary:
	var cb := _callable(context, "unitStats")
	if cb.is_valid():
		var value: Variant = cb.call(unit)
		return value if value is Dictionary else {}
	return Modes.ground_mode_effect(_mode_state(context, unit))


static func _mode_state(context: Dictionary, unit: Dictionary) -> Dictionary:
	var cb := _callable(context, "modeState")
	if cb.is_valid():
		var value: Variant = cb.call(unit)
		if value is Dictionary:
			return value
	var marker: Variant = null
	if unit.get("disorganized", false):
		marker = "dg"
	elif unit.get("reserve", false):
		marker = "reserve"
	elif unit.get("exploit", false):
		marker = "exploit"
	return {"face": str(unit.get("mode", "combat")), "marker": marker,
		"released": bool(unit.get("released", false))}


static func _move_cost(context: Dictionary, a: String, b: String, mobility: String) -> Variant:
	var board := Support.board_of(context)
	var cb: Variant = board.get("cost", null)
	if cb is Callable and (cb as Callable).is_valid():
		return (cb as Callable).call(a, b, mobility)
	return null


static func _code(context: Dictionary, key: String) -> String:
	return "%s:%s" % [str(context.get("errorNamespace", "series")), key]


static func _callable(context: Dictionary, key: String) -> Callable:
	var value: Variant = context.get(key, null)
	if value is Callable and (value as Callable).is_valid():
		return value
	return Callable()


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []