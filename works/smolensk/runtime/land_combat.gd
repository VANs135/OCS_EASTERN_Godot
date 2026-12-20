extends RefCounted

const Result := preload("res://scripts/core/result.gd")
const Crt := preload("res://scripts/rules/series/crt.gd")
const Rolls := preload("res://scripts/rules/series/combat_rolls.gd")
const Outcome := preload("res://scripts/rules/series/combat_outcome.gd")
const CombatSupply := preload("res://scripts/rules/series/combat_supply.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const Retreat := preload("res://scripts/rules/series/retreat.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const CombatTerrain := preload("res://scripts/rules/series/combat_terrain.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const SovietRules := preload("res://works/smolensk/rules/soviet_rules.gd")
const CombatLedger := preload("res://works/smolensk/runtime/combat_ledger.gd")


static func declare(game: RefCounted, ids: Array, hex: String) -> Dictionary:
	var state: Dictionary = game.state
	if state.phase not in [Phase.COMBAT, Phase.EXPLOITATION] or not state.pending.is_empty():
		return Result.failure("smolensk:combat-window", "当前不可宣布地面战斗")
	if not game.board.area.has(hex) or state.attacked.has(state.phase + ":" + hex):
		return Result.failure("smolensk:combat-target", "该格在活动范围外或本阶段已被攻击")
	var attackers: Array = []
	var seen := {}
	for id: String in ids:
		var unit: Dictionary = state.units.get(id, {})
		if unit.is_empty() or seen.has(id) or not _can_attack(game, unit, hex):
			return Result.failure("smolensk:combat-attacker", "名单中含不可参战或重复单位")
		seen[id] = true
		attackers.append(unit)
	var defenders: Array = []
	for unit: Dictionary in game.units_at(hex):
		if unit.side != game.actor() and unit.get("combat", false):
			defenders.append(unit)
	if attackers.is_empty() or defenders.is_empty():
		return Result.failure("smolensk:combat-participants", "须选择邻接攻方和有守军的目标")
	var attack_cost := 0
	for unit: Dictionary in attackers:
		attack_cost += CombatSupply.attack_supply_cost(unit)
	var defense_cost := CombatSupply.defensive_supply_cost(defenders)
	return Result.success({"hex": hex, "attackers": attackers, "defenders": defenders,
		"attackCost": attack_cost, "defenseCost": defense_cost,
		"attackSources": _common_sources(game, attackers, attack_cost),
		"defenseSources": _common_sources(game, defenders, defense_cost)})


static func _common_sources(game: RefCounted, units: Array, tokens: int) -> Array:
	var common: Array = game.payment_sources(units[0], tokens, "combat")
	for unit: Dictionary in units.slice(1):
		var next: Array = game.payment_sources(unit, tokens, "combat")
		var ids: Array = next.map(func(row: Dictionary): return row.id)
		common = common.filter(func(row: Dictionary): return ids.has(row.id))
	return common


static func candidate(game: RefCounted, id: String, target: String) -> bool:
	var unit: Dictionary = game.state.units.get(id, {})
	return not unit.is_empty() and _can_attack(game, unit, target)


## 战斗面板宣布步的只读预览：不消耗补给、不掷骰，仅按当前参战与守方补给选择给出地形列和战力。
static func preview(game: RefCounted, ids: Array, hex: String, defense_supplied: bool) -> Dictionary:
	var plan := declare(game, ids, hex)
	if not plan.ok:
		return plan
	var computed := _strengths(game, plan.value, defense_supplied)
	return Result.success({"attack": computed.attack, "defense": computed.defense, "category": computed.category})


static func _can_attack(game: RefCounted, unit: Dictionary, target: String) -> bool:
	if unit.side != game.actor() or unit.hex == "" or not unit.get("attackCapable", false):
		return false
	if unit.get("lastAttack", "") == game.state.phase or not game.board.neighbors_of(unit.hex).has(target):
		return false
	if game.state.phase == Phase.EXPLOITATION and not unit.get("exploit", false) and not unit.get("released", false):
		return false
	return game.unit_stats(unit).canAttack and game.board.cost(unit.hex, target, unit.mobility) != null


static func roll(game: RefCounted, ids: Array, hex: String, attack_sp: String, defense_sp: String,
		attacker_lead: String, defender_lead: String,
		attack_payments: Array = [], attack_internal: Array = [],
		defense_payments: Array = [], defense_internal: Array = []) -> Dictionary:
	var plan := declare(game, ids, hex)
	if not plan.ok:
		return plan
	var setup: Dictionary = plan.value
	if attack_payments.is_empty() and attack_internal.is_empty():
		if not _has_id(setup.attackSources, attack_sp):
			return Result.failure("smolensk:combat-supply", "该战斗补给源不适用于所有参战单位")
	if defense_payments.is_empty() and defense_internal.is_empty() and defense_sp != "" \
			and not _has_id(setup.defenseSources, defense_sp):
		return Result.failure("smolensk:combat-supply", "该战斗补给源不适用于所有参战单位")
	if not _has_id(setup.attackers, attacker_lead) or not _has_id(setup.defenders, defender_lead):
		return Result.failure("smolensk:combat-ar", "行动值须由参战单位提供")
	var refusal: Variant = SovietRules.nkvd_ar_refusal({"defenders": setup.defenders, "chosenId": defender_lead})
	if refusal != null:
		return Result.failure(refusal.code, refusal.message)
	var table := Crt.load_table()
	if not table.ok:
		return table
	var defense_paid: bool = defense_sp != "" or not defense_payments.is_empty() or not defense_internal.is_empty()
	var computed := _strengths(game, setup, defense_paid)
	var modifier := int(game.unit_stats(game.state.units[attacker_lead]).ar) 		- int(game.unit_stats(game.state.units[defender_lead]).ar)
	var hedge := int(game.board.forts.get(hex, {}).get("level", 0))
	var rolls := Rolls.new(game.state.rng)
	var report := Outcome.roll_combat(table.value, computed.category, computed.attack, computed.defense, modifier, hedge, rolls)
	if not report.ok:
		return report
	# 通规 §9.5 / §12.4 / §12.10g：攻守补给统一走 combat_supply.gd 的账本与逐单位付款。
	var attack_rows: Array = attack_payments.duplicate(true)
	var paid_attack := {}
	for row: Variant in attack_rows:
		if row is Dictionary:
			paid_attack[str(row.get("unitId", ""))] = true
	if attack_sp != "":
		for unit: Dictionary in setup.attackers:
			if attack_internal.has(unit.id) or paid_attack.has(unit.id):
				continue
			var cost := CombatSupply.attack_supply_cost(unit)
			if cost > 0:
				attack_rows.append({"unitId": unit.id, "dumpId": attack_sp, "tokens": cost})
	var defense_rows: Array = defense_payments.duplicate(true)
	if defense_rows.is_empty() and defense_internal.is_empty() and defense_sp != "":
		defense_rows.append({"dumpId": defense_sp, "tokens": int(setup.defenseCost)})
	var ledger := CombatLedger.new(game)
	var attack_result := CombatSupply.attack_with_supply(game.state, ledger, ids, attack_rows, attack_internal)
	if not attack_result.ok:
		return attack_result
	var defender_ids: Array = setup.defenders.map(func(unit: Dictionary): return str(unit.id))
	var defense_result := CombatSupply.defend_with_supply(game.state, ledger, defender_ids, defense_rows, defense_internal)
	if not defense_result.ok:
		return defense_result
	for id: String in ids:
		if game.state.units.has(id) and attack_result.value.units.has(id):
			game.state.units[id] = attack_result.value.units[id]
	for id: String in defender_ids:
		if game.state.units.has(id) and defense_result.value.units.has(id):
			game.state.units[id] = defense_result.value.units[id]
	ledger.commit()
	game.state.rng = rolls.rng
	game.state.pending = report.value.merged(computed)
	game.state.pending.merge({"hex": hex, "attackers": ids.duplicate(),
		"defenders": defender_ids, "attackerLead": attacker_lead, "defenderLead": defender_lead})
	game._log("%s · 战果 %s" % [hex, report.value.code])
	return Result.success(game.state.pending)


static func _has_id(rows: Array, id: String) -> bool:
	return rows.any(func(row: Dictionary): return row.id == id)


static func _strengths(game: RefCounted, setup: Dictionary, defense_supplied: bool) -> Dictionary:
	var min_odds := INF
	var selected := {}
	for feature: String in game.board.cells[setup.hex].terrainsPresent:
		var category: String = game.board.features[feature].combatLine
		var attack := 0.0
		var defense := 0.0
		for unit: Dictionary in setup.attackers:
			attack += _strength(game, unit, feature, setup.hex, true, true)
		for unit: Dictionary in setup.defenders:
			defense += _strength(game, unit, feature, setup.hex, false, defense_supplied)
		var odds: float = attack / defense if defense > 0 else INF
		if selected.is_empty() or odds < min_odds or (odds == min_odds and
				["Open", "Close", "Very Close", "Extr Close"].find(category) >
				["Open", "Close", "Very Close", "Extr Close"].find(selected.category)):
			min_odds = odds
			selected = {"attack": attack, "defense": defense, "category": category}
	return selected


static func _strength(game: RefCounted, unit: Dictionary, feature: String, hex: String,
		attacking: bool, supplied: bool) -> float:
	var definition: Dictionary = game.catalog.groundUnits[unit.definitionId]
	var face: Dictionary = definition.factors.get(unit.mode, {})
	var effect := Modes.ground_mode_effect(game.mode_state(unit))
	var combat_class := str(definition.classes.get("combatClass", "other"))
	var row: Dictionary = game.board.features[feature].attack[combat_class]
	var terrain_mult := _multiplier(row, attacking)
	if attacking:
		var crossing: Dictionary = game.board.edge_of(unit.hex, hex)
		var river: String = crossing.get("river", "")
		if river != "":
			var river_name: String = {"minor": "Minor River", "major": "Major River", "lake": "Lake/Blocked"}[river]
			terrain_mult *= _multiplier(game.board.features[river_name].attack[combat_class], true)
	var printed := 0.0 if unit.bracketed else float(face.get("attack", 0))
	return CombatTerrain.strength({"attacking": attacking, "printedRe": unit.printedRe, "stepsLost": unit.stepsLost,
		"strength": printed, "attackFactor": effect.attackFactor, "defenseFactor": effect.defenseFactor,
		"supplied": supplied, "outOfSupply": unit.get("outOfSupply", false), "combatClass": combat_class},
		{}) * terrain_mult


static func _multiplier(row: Dictionary, attacking: bool) -> float:
	if row.kind != "multiplier" or (row.attackerOnly and not attacking):
		return 1.0
	return float(row.mult[0]) / float(row.mult[1])


## 结果窗提供吃损或按余下选项撤退。连队的第一步由行动值单位承担。
static func settle(game: RefCounted, attacking_losses: int, defending_losses: int,
		choose_retreat := false) -> Dictionary:
	var battle: Dictionary = game.state.pending
	if not battle.has("attacker") or not battle.has("defender"):
		return Result.failure("smolensk:combat-result", "没有待应用战果")
	var attackers := _survivors(game, battle.attackers)
	var defenders := _survivors(game, battle.defenders)
	var atk := Outcome.obligations(battle.attacker, _steps(attackers), {"optionLosses": attacking_losses})
	if not atk.ok:
		return atk
	var attacker_side: String = game.actor()
	var defender_side := Phase.other_side(attacker_side)
	var attacker_origins: Dictionary = game.board.combat_hexes(game.state, attacker_side)
	var defender_origins: Dictionary = game.board.combat_hexes(game.state, defender_side)
	var override: Variant = SovietRules.nkvd_option_override(defenders, battle.defenderLead, battle.defender.option)
	var has_attacker_retreat: bool = atk.value.retreatDistance > 0
	var ignore: bool = has_attacker_retreat and defending_losses == 0 and override == null
	if override != null:
		defending_losses = mini(int(override.losses), maxi(0, _steps(defenders) - int(battle.defender.loss)))
	var def := Outcome.obligations(battle.defender, _steps(defenders),
		{"optionLosses": defending_losses, "ignoreOption": ignore})
	if not def.ok:
		return def
	_take_steps(game, attackers, battle.attackerLead, int(atk.value.totalLosses))
	_take_steps(game, defenders, battle.defenderLead, int(def.value.totalLosses))
	var queues := []
	for side: Dictionary in [{"ids": battle.attackers, "count": atk.value.retreatDistance, "occupied": defender_origins},
			{"ids": battle.defenders, "count": def.value.retreatDistance, "occupied": attacker_origins}]:
		if side.count <= 0:
			continue
		for unit: Dictionary in _survivors(game, side.ids):
			queues.append({"id": unit.id, "count": side.count, "occupied": side.occupied})
	var resolution := {"battle": battle, "attackerRetreated": has_attacker_retreat,
		"unmetOptions": atk.value.unmetOptions, "queue": queues}
	return _next_retreat(game, resolution, choose_retreat)


static func _next_retreat(game: RefCounted, resolution: Dictionary, interactive: bool) -> Dictionary:
	while not resolution.queue.is_empty():
		var task: Dictionary = resolution.queue[0]
		var unit: Dictionary = game.state.units.get(task.id, {})
		if unit.is_empty():
			resolution.queue.pop_front()
			continue
		var routes: Array = []
		_retreat_paths(game, unit, unit.hex, [unit.hex], task.count, task.occupied, routes)
		if routes.is_empty():
			unit["destroyedByEnemy"] = true
			game.state.deadPile.append(unit.duplicate(true))
			game.state.units.erase(unit.id)
			resolution.queue.pop_front()
		elif interactive:
			game.state.pending = {"kind": "retreat", "hex": unit.hex, "unitId": unit.id,
				"routes": routes, "resolution": resolution}
			return Result.success(true)
		else:
			_apply_retreat(game, unit, routes[0])
			resolution.queue.pop_front()
	return _finish(game, resolution.battle, resolution.attackerRetreated, resolution.unmetOptions)


static func choose_retreat_path(game: RefCounted, path: Array) -> Dictionary:
	var pending: Dictionary = game.state.pending
	if pending.get("kind") != "retreat" or path not in pending.routes:
		return Result.failure("smolensk:retreat-path", "须从当前合法撤退路线中选择")
	var unit: Dictionary = game.state.units[pending.unitId]
	_apply_retreat(game, unit, path)
	var resolution: Dictionary = pending.resolution
	resolution.queue.pop_front()
	return _next_retreat(game, resolution, true)


static func _finish(game: RefCounted, battle: Dictionary, has_attacker_retreat: bool,
		unmet_options: int) -> Dictionary:
	var defender_side := Phase.other_side(game.actor())
	if battle.disorganize:
		Modes.disorganize_hex(game.state.units, battle.hex, Phase.other_side(game.actor()))
	var remaining := _survivors(game, battle.attackers)
	var origins: Array = []
	var exploit_candidates: Array = []
	for unit: Dictionary in remaining:
		unit.lastAttack = game.state.phase
		if not origins.has(unit.hex):
			origins.append(unit.hex)
		exploit_candidates.append({"id": unit.id, "rating": game.unit_stats(unit).ar,
			"disorganized": unit.get("disorganized", false)})
	for id: String in Outcome.exploit_eligibility({"threshold": battle.exploit,
			"combatPhase": game.state.phase == Phase.COMBAT, "unmetOptions": unmet_options,
			"origins": origins, "attackers": exploit_candidates},
			func(a: String, b: String) -> bool: return game.board.neighbors_of(a).has(b)):
		game.state.units[id]["exploit"] = true
	game.state.attacked[game.state.phase + ":" + battle.hex] = true
	var advance_ids: Array = []
	if Retreat.may_advance({"spentCombatSupply": true, "attackerChoseRetreat": has_attacker_retreat}) and (
			not game.board.combat_hexes(game.state, defender_side).has(battle.hex)
			and not game.board.is_source(battle.hex, defender_side)):
		for unit: Dictionary in _survivors(game, battle.attackers):
			if game.board.neighbors_of(unit.hex).has(battle.hex) and game.board.cost(unit.hex, battle.hex, unit.mobility) != null:
				advance_ids.append(unit.id)
	game.state.pending = {}
	if not advance_ids.is_empty():
		game.state.pending = {"advance": advance_ids, "hex": battle.hex}
	game._log("应用战果 %s" % battle.code)
	return Result.success(true)


static func advance_after_combat(game: RefCounted, ids: Array) -> Dictionary:
	var pending: Dictionary = game.state.pending
	if not pending.has("advance"):
		return Result.failure("smolensk:combat-advance", "当前无战后推进入口")
	for id: String in ids:
		if not pending.advance.has(id):
			return Result.failure("smolensk:combat-advance", "所选单位无推进资格")
	for id: String in ids:
		game.arrive(game.state.units[id], pending.hex)
	game.state.pending = {}
	game._log("结束战后推进")
	return Result.success(true)


static func _survivors(game: RefCounted, ids: Array) -> Array:
	var units: Array = []
	for id: String in ids:
		if game.state.units.has(id):
			units.append(game.state.units[id])
	return units


static func _steps(units: Array) -> int:
	var number := 0
	for unit: Dictionary in units:
		number += int(unit.steps)
	return number


static func _take_steps(game: RefCounted, units: Array, lead: String, count: int) -> void:
	var order := units.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary): return a.id == lead and b.id != lead)
	for unit: Dictionary in order:
		if count <= 0:
			break
		var lost := mini(int(unit.steps), count)
		unit.steps -= lost
		unit.stepsLost += lost
		count -= lost
		if unit.steps == 0:
			unit["destroyedByEnemy"] = true
			game.state.deadPile.append(unit.duplicate(true))
			game.state.units.erase(unit.id)


static func _apply_retreat(game: RefCounted, unit: Dictionary, route: Array) -> void:
	for index: int in range(1, route.size()):
		var to: String = route[index]
		var enemy_zoc := Zoc.enemy_zoc(game.state.units, unit.side, game.board.neighbors)
		game.arrive(unit, to)
		var enters: bool = enemy_zoc.has(to)
		if Retreat.ezoc_stack_loses_step(enters, unit.get("disorganized", false)):
			_take_steps(game, [unit], unit.id, 1)
		if Retreat.hex_takes_dg(enters, index - 1, true):
			Modes.disorganize_hex(game.state.units, to, unit.side)
		if not game.state.units.has(unit.id):
			break


static func _retreat_paths(game: RefCounted, unit: Dictionary, origin: String, path: Array,
		left: int, occupied: Dictionary, routes: Array) -> void:
	if left == 0:
		if game.board.distance(origin, path.back()) == path.size() - 1:
			routes.append(path)
		return
	var at: String = path.back()
	var enemy: String = Phase.other_side(unit.side)
	for to: String in game.board.neighbors_of(at):
		if not game.board.area.has(to) or path.has(to) or Retreat.entry_blocked(occupied.has(to)) or game.board.is_source(to, enemy):
			continue
		if game.board.cost(at, to, unit.mobility) != null:
			_retreat_paths(game, unit, origin, path + [to], left - 1, occupied, routes)
