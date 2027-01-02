extends RefCounted

## L1 通规动作：地面战斗宣布、候选判定与战力预览（OCS v4.3 §9.3–§9.5、§9.11d）。
## 只读 context.state；单位定义、模式状态、盘面地形与战斗补给来源由 context 提供。

const Result := preload("res://scripts/core/result.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const CombatSupply := preload("res://scripts/rules/series/combat_supply.gd")
const CombatTerrain := preload("res://scripts/rules/series/combat_terrain.gd")
const Crt := preload("res://scripts/rules/series/crt.gd")
const Rolls := preload("res://scripts/rules/series/combat_rolls.gd")
const Outcome := preload("res://scripts/rules/series/combat_outcome.gd")
const MovementActions := preload("res://scripts/rules/series/actions/movement_actions.gd")
const Retreat := preload("res://scripts/rules/series/retreat.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")
const CombatSteps := preload("res://scripts/rules/series/combat_steps.gd")
const Overrun := preload("res://scripts/rules/series/overrun.gd")

const COMBAT_LINE_ORDER := ["Open", "Close", "Very Close", "Extr Close"]
const RESOLUTION_STATE_KEYS := ["pending", "attacked", "deadPile", "control", "dumps", "rng", "airBases", "hedgehogs"]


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


static func declare(context: Dictionary, ids: Array, hex: String, overrun := false) -> Dictionary:
	var state := Support.state_of(context)
	var phase := str(state.get("phase", ""))
	var pending: Variant = state.get("pending", {})
	var pending_empty: bool = pending is Dictionary and (pending as Dictionary).is_empty()
	var allowed: Array = [PhaseOrder.MOVEMENT, PhaseOrder.REACTION, PhaseOrder.EXPLOITATION] if overrun else [PhaseOrder.COMBAT, PhaseOrder.EXPLOITATION]
	if phase not in allowed or not pending_empty:
		return Result.failure(_code(context, "combat-window"), "当前不可宣布地面战斗")
	var attacked: Dictionary = _dict(state.get("attacked", {}))
	var mobile_overrun: bool = overrun and context.get("mobileOverrun", false)
	if not Support.area_has(context, hex) or (not mobile_overrun and attacked.has(phase + ":" + hex)):
		return Result.failure(_code(context, "combat-target"), "该格在活动范围外或本阶段已被攻击")
	var actor := _actor(context)
	var units: Dictionary = _dict(state.get("units", {}))
	var attackers: Array = []
	var seen := {}
	var overrun_cost := Overrun.cost_mp()
	var overrun_origin := ""
	var overrun_first_id := ""
	var origins_raw: Variant = context.get("phaseStartOrigins", state.get("phaseStartOrigins", {}))
	var origins: Dictionary = origins_raw if origins_raw is Dictionary else {}
	var overrun_forbid := _callable(context, "overrunRefusal")
	if overrun:
		var weather: Dictionary = _dict(state.get("weather", {}))
		if Overrun.weather_refusal(str(weather.get("ground", ""))) != "":
			return Result.failure(_code(context, "combat-overrun-weather"), "解冻天气禁止突袭")
	for raw_id: Variant in ids:
		var id := str(raw_id)
		var unit: Dictionary = _dict(units.get(id, {}))
		if overrun:
			if unit.is_empty() or seen.has(id) or Overrun.attacker_refusal(unit, actor) != "" \
					or Overrun.on_map_refusal(unit) != "" or Overrun.disorganized_refusal(unit) != "" \
					or Overrun.mode_refusal(unit) != "" or Overrun.reserve_refusal(unit) != "" \
					or Overrun.fuel_refusal(unit) != "" \
					or (phase == PhaseOrder.REACTION and Overrun.reaction_refusal(unit) != "") \
					or (phase == PhaseOrder.EXPLOITATION and Overrun.exploitation_refusal(unit) != ""):
				return Result.failure(_code(context, "combat-attacker"), "名单中含不可突袭的单位")
			if overrun_forbid.is_valid() and bool(overrun_forbid.call(unit, hex)):
				return Result.failure(_code(context, "combat-attacker"), "名单中含不可突袭的单位")
			var origin := str(unit.get("hex", ""))
			if overrun_first_id == "":
				overrun_first_id = id
			if Overrun.origins_missing(origins, id) or (not mobile_overrun and str(origins.get(id, "")) != origin) \
					or Overrun.stack_start_refusal(origins, id, overrun_first_id) != "":
				return Result.failure(_code(context, "combat-overrun-stack"),
					"8.1：一起突袭的攻方须本阶段开始时就同堆")
			if overrun_origin != "" and origin != overrun_origin:
				return Result.failure(_code(context, "combat-attacker"), "突袭单位须从同一格出发")
			if not Support.neighbors_of(context, hex).has(origin):
				return Result.failure(_code(context, "combat-attacker"), "突袭单位须与目标格相邻")
			var step: Variant = _move_cost(context, origin, hex, str(unit.get("mobility", "")))
			if Overrun.entry_refusal(step) != "":
				return Result.failure(_code(context, "combat-attacker"), "突袭进格成本须为数值且不超过 3 MP")
			if Overrun.remaining_refusal(Support.remaining_mp(state, unit), overrun_cost):
				return Result.failure(_code(context, "combat-attacker"), "突袭须有足够余量支付 3 MP")
			overrun_origin = origin
		elif unit.is_empty() or seen.has(id) or not can_attack(context, unit, hex):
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
	var attack_plan: Array = []
	var cost_cb := _callable(context, "attackSupplyFree")
	for unit: Dictionary in attackers:
		var cost := CombatSupply.attack_supply_cost(unit)
		if cost_cb.is_valid() and bool(cost_cb.call(unit, defenders)):
			cost = 0
		attack_cost += cost
		attack_plan.append({"unitId": str(unit.get("id", "")), "cost": cost})
	var defense_cost := CombatSupply.defensive_supply_cost(defenders)
	var defender_ids: Array = []
	for unit: Dictionary in defenders:
		defender_ids.append(str(unit.get("id", "")))
	# §9.5a / §12.10g：守方付款方案由 L1 账本枚举（不付补给 / 盘上整堆付款 / 逐单位内部库存 / 混合）。
	var ledger := CombatLedger.new(context)
	var defense_options := CombatSupply.defense_options(state, ledger, defender_ids)
	return Result.success({"hex": hex, "attackers": attackers, "defenders": defenders,
		"overrun": overrun, "overrunCost": overrun_cost if overrun else 0,
		"overrunOrigin": overrun_origin, "attackCost": attack_cost, "defenseCost": defense_cost,
		"attackPlan": attack_plan, "defenseOptions": defense_options,
		"flow": CombatSteps.flow_initial(), "steps": CombatSteps.NINE_STEPS.duplicate(),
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
	var supplied := defense_supplied or int(plan.value.defenseCost) == 0
	var computed := strengths(context, plan.value, supplied)
	return Result.success({"attack": computed.attack, "defense": computed.defense, "category": computed.category,
		"attackCost": int(plan.value.attackCost), "defenseCost": int(plan.value.defenseCost),
		"attackPlan": plan.value.attackPlan, "defenseOptions": plan.value.defenseOptions,
		"defenseSupplied": supplied,
		"defenseSupplyFactor": 1.0 if supplied else 0.5,
		"flow": plan.value.flow})


## §9.4b/§9.4c：守方为整场战斗选一种格内地形（决定 CRT 地形线），并为每条攻方来向选格内地形或格边地形。
## defense_terrain 为空时保留旧行为（按守方最优地形自动求最小 odds）。只读，返回选定后的战力预览。
static func choose_terrain(context: Dictionary, ids: Array, hex: String, defense_supplied: bool,
		defender_terrain: String, attacker_terrains: Dictionary = {}) -> Dictionary:
	var plan := declare(context, ids, hex)
	if not plan.ok:
		return plan
	var setup: Dictionary = plan.value
	var board := Support.board_of(context)
	var cell := _dict(_dict(board.get("cells", {})).get(hex, {}))
	var terrains: Array = _array(cell.get("terrainsPresent", []))
	if not terrains.has(defender_terrain):
		return Result.failure(_code(context, "combat-terrain"), "守方地形须为防御格内地形")
	var attacker_choices := _dict(attacker_terrains)
	var origins := _attacker_origins(setup)
	for origin: String in origins:
		var choice := str(attacker_choices.get(origin, ""))
		if choice == "" or (not terrains.has(choice) and _river_key(context, origin, hex, choice) == ""):
			return Result.failure(_code(context, "combat-terrain"), "每支攻方来向都须在格内地形与所跨格边河流中二选一（9.4b）")
	var supplied := defense_supplied or int(setup.get("defenseCost", 0)) == 0
	var computed := strengths(context, setup, supplied,
		{"defender": defender_terrain, "attackers": attacker_choices})
	if computed.has("error"):
		return Result.failure(_code(context, "combat-terrain"), "无效的战斗地形选择")
	return Result.success({"attack": computed.attack, "defense": computed.defense,
		"category": computed.category, "terrain": defender_terrain,
		"attackerTerrains": attacker_terrains.duplicate(true),
		"attackCost": int(setup.attackCost), "defenseCost": int(setup.defenseCost),
		"defenseSupplied": supplied, "defenseSupplyFactor": 1.0 if supplied else 0.5,
		"defenseOptions": setup.defenseOptions})


## 掷骰与战斗补给付款：只读 context.state，结果以 patch 返回（rng/pending/dump/unit）。
static func roll(context: Dictionary, ids: Array, hex: String, attack_sp: String, defense_sp: String,
		attacker_lead: String, defender_lead: String,
		attack_payments: Array = [], attack_internal: Array = [],
		defense_payments: Array = [], defense_internal: Array = [],
		overrun := false, defender_terrain := "", attacker_terrains: Dictionary = {},
		options: Dictionary = {}) -> Dictionary:
	var state := Support.state_of(context)
	var plan := declare(context, ids, hex, overrun)
	if not plan.ok:
		return plan
	var setup: Dictionary = plan.value
	## 专规可选声明（如一次性 DRM）：原样附在 setup.options，由作品层上下文回调决定是否采纳。
	setup["options"] = options.duplicate(true)
	if int(setup.get("attackCost", 0)) > 0 and attack_payments.is_empty() and attack_internal.is_empty():
		if not _has_id(setup.attackSources, attack_sp):
			return Result.failure(_code(context, "combat-supply"), "该战斗补给源不适用于所有参战单位")
	if defense_payments.is_empty() and defense_internal.is_empty() and defense_sp != "" \
			and not _has_id(setup.defenseSources, defense_sp):
		return Result.failure(_code(context, "combat-supply"), "该战斗补给源不适用于所有参战单位")
	if not _has_id(setup.attackers, attacker_lead) or not _has_id(setup.defenders, defender_lead):
		return Result.failure(_code(context, "combat-ar"), "行动值须由参战单位提供")
	var refusal_cb := _callable(context, "combatArRefusal")
	if refusal_cb.is_valid():
		var refusal: Variant = refusal_cb.call({"defenders": setup.defenders, "chosenId": defender_lead})
		if refusal != null:
			var refusal_row: Dictionary = _dict(refusal)
			return Result.failure(str(refusal_row.get("code", _code(context, "combat-ar"))),
				str(refusal_row.get("message", "行动值单位不合法")))
	var table := Crt.load_table()
	if not table.ok:
		return table
	var defense_paid: bool = defense_sp != "" or not defense_payments.is_empty() or not defense_internal.is_empty() \
		or int(setup.get("defenseCost", 0)) == 0
	var choices := {"defender": defender_terrain, "attackers": attacker_terrains}
	if not attacker_terrains.is_empty():
		var board := Support.board_of(context)
		var cell := _dict(_dict(board.get("cells", {})).get(hex, {}))
		var terrains: Array = _array(cell.get("terrainsPresent", []))
		for origin: String in _attacker_origins(setup):
			var choice := str(attacker_terrains.get(origin, ""))
			if choice == "" or (not terrains.has(choice) and _river_key(context, origin, hex, choice) == ""):
				return Result.failure(_code(context, "combat-terrain"), "每支攻方来向都须在格内地形与所跨格边河流中二选一（9.4b）")
	var computed := strengths(context, setup, defense_paid, choices)
	if computed.has("error"):
		return Result.failure(_code(context, "combat-terrain"), "无效的战斗地形选择")
	var units: Dictionary = _dict(state.get("units", {}))
	var modifier := int(_unit_stats(context, _dict(units.get(attacker_lead, {}))).get("ar", 0)) \
		- int(_unit_stats(context, _dict(units.get(defender_lead, {}))).get("ar", 0))
	var modifier_state := {}
	var combat_row_drm := 0
	var extra_cb := _callable(context, "combatModifier")
	if extra_cb.is_valid():
		## 通规通用：把双方主位传给专规修正回调，回调无需自行猜测主位。
		var modifier_setup := setup.duplicate(false)
		modifier_setup["attackerLead"] = attacker_lead
		modifier_setup["defenderLead"] = defender_lead
		var extra: Variant = extra_cb.call(modifier_setup)
		if extra is Dictionary:
			var extra_row: Dictionary = extra
			if extra_row.has("error"):
				var err: Dictionary = _dict(extra_row.get("error", {}))
				return Result.failure(str(err.get("code", _code(context, "combat-modifier"))),
					str(err.get("message", "专规战斗修正不可用")))
			modifier += int(extra_row.get("drm", 0))
			combat_row_drm += int(extra_row.get("combatDrm", 0))
			if extra_row.get("stateSets") is Dictionary:
				modifier_state = (extra_row["stateSets"] as Dictionary).duplicate(true)
		else:
			modifier += int(extra)
	var hedge := 0
	var fort_cb := _callable(context, "fortLevel")
	if fort_cb.is_valid():
		hedge = int(fort_cb.call(hex))
	var rolls := Rolls.new(_dict(state.get("rng", {})))
	var report := Outcome.roll_combat(table.value, computed.category, computed.attack, computed.defense,
		modifier, hedge, rolls, bool(setup.get("overrun", overrun)), combat_row_drm)
	if not report.ok:
		return report
	# 通规 §9.5 / §12.4 / §12.10g：攻守补给统一走 combat_supply.gd 的账本与逐单位付款。
	var attack_rows: Array = attack_payments.duplicate(true)
	var paid_attack := {}
	for row: Variant in attack_rows:
		if row is Dictionary:
			paid_attack[str((row as Dictionary).get("unitId", ""))] = true
	var plan_costs := {}
	var free_attack := {}
	for row: Variant in _array(setup.get("attackPlan", [])):
		if row is Dictionary:
			var row_id := str((row as Dictionary).get("unitId", ""))
			plan_costs[row_id] = int((row as Dictionary).get("cost", 0))
			if int((row as Dictionary).get("cost", 0)) <= 0:
				free_attack[row_id] = true
	if attack_sp != "":
		for unit: Dictionary in _array(setup.get("attackers", [])):
			var unit_id := str(unit.get("id", ""))
			if attack_internal.has(unit_id) or paid_attack.has(unit_id) or free_attack.has(unit_id):
				continue
			var cost := int(plan_costs.get(unit_id, CombatSupply.attack_supply_cost(unit)))
			if cost > 0:
				attack_rows.append({"unitId": unit_id, "dumpId": attack_sp, "tokens": cost})
	var defense_rows: Array = defense_payments.duplicate(true)
	if defense_rows.is_empty() and defense_internal.is_empty() and defense_sp != "" \
			and int(setup.get("defenseCost", 0)) > 0:
		defense_rows.append({"dumpId": defense_sp, "tokens": int(setup.get("defenseCost", 0))})
	var ledger := CombatLedger.new(context)
	var attack_result := CombatSupply.attack_with_supply(state, ledger, ids, attack_rows, attack_internal, free_attack)
	if not attack_result.ok:
		return attack_result
	var defender_ids: Array = []
	for unit: Dictionary in _array(setup.get("defenders", [])):
		defender_ids.append(str(unit.get("id", "")))
	var defense_result := CombatSupply.defend_with_supply(state, ledger, defender_ids, defense_rows, defense_internal)
	if not defense_result.ok:
		return defense_result
	var unit_rows := {}
	var attack_units: Dictionary = _dict(_dict(attack_result.value).get("units", {}))
	var defense_units: Dictionary = _dict(_dict(defense_result.value).get("units", {}))
	for raw_id: Variant in ids:
		var id := str(raw_id)
		if units.has(id) and attack_units.has(id):
			unit_rows[id] = (attack_units[id] as Dictionary).duplicate(true)
	for raw_id: Variant in defender_ids:
		var id := str(raw_id)
		if units.has(id) and defense_units.has(id):
			unit_rows[id] = (defense_units[id] as Dictionary).duplicate(true)
	var patch := Support.base_patch()
	ledger.write_patch(patch, unit_rows)
	for id: Variant in unit_rows:
		patch.unitUpserts[str(id)] = unit_rows[id]
	var pending: Dictionary = (report.value as Dictionary).merged(computed)
	# 专规注入的守方选项覆盖（§9.10）：在掷骰结果上直接消费，不把非法选项留给结算步。
	var option_override_cb := _callable(context, "combatOptionOverride")
	if option_override_cb.is_valid():
		var base_defender: Dictionary = _dict(pending.get("defender", {})).duplicate(true)
		var option_override: Variant = option_override_cb.call(setup.defenders, defender_lead,
			int(base_defender.get("option", 0)))
		if option_override != null:
			var override_row: Dictionary = _dict(option_override)
			var forced := maxi(0, int(override_row.get("losses", 0)))
			base_defender["option"] = forced
			base_defender["retreat"] = 0
			pending["defender"] = base_defender
			pending["defenderOptionForced"] = forced
	pending.merge({"hex": hex, "attackers": ids.duplicate(),
		"defenders": defender_ids, "attackerLead": attacker_lead, "defenderLead": defender_lead,
		"defenderTerrain": defender_terrain, "attackerTerrains": attacker_terrains.duplicate(true)})
	patch.stateSets = {"rng": rolls.rng, "pending": pending}
	if not modifier_state.is_empty():
		(patch.stateSets as Dictionary).merge(modifier_state, true)
	if bool(setup.get("overrun", false)):
		var spent: Dictionary = _dict(state.get("spent", {})).duplicate(true)
		var cost_mp := int(setup.get("overrunCost", Overrun.cost_mp()))
		for unit: Dictionary in _array(setup.get("attackers", [])):
			var uid := str(unit.get("id", ""))
			spent[uid] = float(spent.get(uid, 0.0)) + float(cost_mp)
		(patch.stateSets as Dictionary)["spent"] = spent
	pending["overrun"] = bool(setup.get("overrun", overrun))
	patch.logs = ["%s · %s %s" % [hex, "突袭战果" if pending["overrun"] else "战果", report.value.code]]
	return Result.success({"patch": patch, "pending": pending})


## 战果结算：吃损/撤退/进击/推进入口。在工作副本上结算，最终以 patch 返回。
static func settle(context: Dictionary, attacking_losses: int, defending_losses: int,
		choose_retreat := false) -> Dictionary:
	var state := Support.state_of(context)
	var battle: Dictionary = _dict(state.get("pending", {})).duplicate(true)
	if not battle.has("attacker") or not battle.has("defender"):
		return Result.failure(_code(context, "combat-result"), "没有待应用战果")
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	var attackers: Array = _survivors(work, battle.get("attackers", []))
	var defenders: Array = _survivors(work, battle.get("defenders", []))
	var atk := Outcome.obligations(_dict(battle.get("attacker", {})), _steps(attackers),
		{"optionLosses": attacking_losses})
	if not atk.ok:
		return atk
	var attacker_side := _actor(context)
	var defender_side := PhaseOrder.other_side(attacker_side)
	var attacker_origins: Dictionary = Support.combat_hexes(work, attacker_side)
	var defender_origins: Dictionary = Support.combat_hexes(work, defender_side)
	var override: Variant = null
	var override_cb := _callable(context, "combatOptionOverride")
	if override_cb.is_valid():
		override = override_cb.call(defenders, str(battle.get("defenderLead", "")),
			int(_dict(battle.get("defender", {})).get("option", 0)))
	var has_attacker_retreat: bool = int(_dict(atk.value).get("retreatDistance", 0)) > 0
	var ignore: bool = has_attacker_retreat and defending_losses == 0 and override == null
	if override != null:
		var override_row: Dictionary = _dict(override)
		defending_losses = mini(int(override_row.get("losses", 0)),
			maxi(0, _steps(defenders) - int(_dict(battle.get("defender", {})).get("loss", 0))))
	var def := Outcome.obligations(_dict(battle.get("defender", {})), _steps(defenders),
		{"optionLosses": defending_losses, "ignoreOption": ignore})
	if not def.ok:
		return def
	_take_steps_work(work, attackers, str(battle.get("attackerLead", "")),
		int(_dict(atk.value).get("totalLosses", 0)), touched)
	_take_steps_work(work, defenders, str(battle.get("defenderLead", "")),
		int(_dict(def.value).get("totalLosses", 0)), touched)
	var queues: Array = []
	var sides: Array = [
		{"ids": battle.get("attackers", []), "count": int(_dict(atk.value).get("retreatDistance", 0)),
			"occupied": defender_origins},
		{"ids": battle.get("defenders", []), "count": int(_dict(def.value).get("retreatDistance", 0)),
			"occupied": attacker_origins}]
	for side: Dictionary in sides:
		if int(side.count) <= 0:
			continue
		for unit: Dictionary in _survivors(work, side.ids):
			queues.append({"id": str(unit.get("id", "")), "count": int(side.count),
				"occupied": side.occupied})
	var resolution := {"battle": battle, "attackerRetreated": has_attacker_retreat,
		"unmetOptions": _dict(atk.value).get("unmetOptions", 0), "queue": queues}
	var logs: Array = []
	var entry_events: Array = []
	var applied := _next_retreat_work(context, work, resolution, choose_retreat, touched, logs, entry_events)
	if not applied.ok:
		return applied
	var patch := Support.patch_from_work(state, work, touched, RESOLUTION_STATE_KEYS)
	patch.logs = logs
	return Result.success({"patch": patch, "entryEvents": entry_events})


static func choose_retreat_path(context: Dictionary, path: Array) -> Dictionary:
	var state := Support.state_of(context)
	var pending: Dictionary = _dict(state.get("pending", {}))
	if str(pending.get("kind", "")) != "retreat" or not _array(pending.get("routes", [])).has(path):
		return Result.failure(_code(context, "retreat-path"), "须从当前合法撤退路线中选择")
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	var work_pending: Dictionary = _dict(work.get("pending", {}))
	var resolution: Dictionary = _dict(work_pending.get("resolution", {})).duplicate(true)
	var unit_id := str(work_pending.get("unitId", ""))
	var entry_events: Array = []
	var applied := _apply_retreat_work(context, work, unit_id, path, touched, entry_events)
	if not applied.ok:
		return applied
	var queue: Array = _array(resolution.get("queue", [])).duplicate(true)
	if not queue.is_empty():
		queue.pop_front()
	resolution["queue"] = queue
	var logs: Array = []
	var next := _next_retreat_work(context, work, resolution, true, touched, logs, entry_events)
	if not next.ok:
		return next
	var patch := Support.patch_from_work(state, work, touched, RESOLUTION_STATE_KEYS)
	patch.logs = logs
	return Result.success({"patch": patch, "entryEvents": entry_events})


## 9.12 撤退整方预演：返回当前待撤方每个单位的起点、合法落点与逐落点引擎后果。
## 只读：不写状态、不推进队列；地图高亮、面板提示与按方确认共用这一份。
## 另列 9.12d 可跟随候选（未参战战斗单位 / 编内卡车，与可走的主撤退单位同格）。
static func retreat_plan(context: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var pending: Dictionary = _dict(state.get("pending", {}))
	if str(pending.get("kind", "")) != "retreat":
		return Result.failure(_code(context, "retreat-plan"), "当前没有待撤退单位")
	var work: Dictionary = state.duplicate(true)
	var work_pending: Dictionary = _dict(work.get("pending", {}))
	var staged := _retreat_stage(context, work, work_pending, {}, [], false)
	if not staged.ok:
		return staged
	var info: Dictionary = staged.value if staged.value is Dictionary else {}
	var tasks: Array = _array(info.get("tasks", []))
	var units: Dictionary = _dict(work.get("units", {}))
	var participant_rows: Array = []
	for raw_row: Variant in _array(info.get("rows", [])):
		var row: Dictionary = _dict(raw_row)
		if bool(row.get("participant", false)):
			participant_rows.append(row)
	var plans: Array = []
	var distance := 0
	for raw_task: Variant in tasks:
		distance = maxi(distance, int(_dict(raw_task).get("count", 0)))
	for raw_row: Variant in participant_rows:
		var row: Dictionary = _dict(raw_row)
		var unit_id := str(row.get("id", ""))
		var origin := str(row.get("from", ""))
		var routes: Array = _array(row.get("routes", []))
		var destinations := _retreat_destinations(context, work, unit_id, origin, routes)
		plans.append({"id": unit_id, "from": origin, "destinations": destinations,
			"noLanding": destinations.is_empty()})
	var side := str(info.get("side", ""))
	var follower_entries := _retreat_follower_entries(context, work, side, tasks)
	var followers: Array = []
	for raw_entry: Variant in follower_entries:
		var entry: Dictionary = _dict(raw_entry)
		followers.append({"id": str(entry.get("id", "")), "from": str(entry.get("from", "")),
			"joinable": bool(entry.get("joinable", false)),
			"destinations": _array(entry.get("destinations", [])).duplicate(true)})
	var lead := _dict(units.get(str(work_pending.get("unitId", "")), {}))
	return Result.success({"key": _retreat_plan_key(work_pending, side, tasks, followers),
		"side": side, "distance": distance,
		"hex": str(lead.get("hex", pending.get("hex", ""))),
		"units": plans, "followers": followers})


## 9.12e 额外损失预演：按当前暂选路径计算哪些起始堆触发、每堆哪些撤退中的 DG 单位可承受。
## 只读；不隐式选承受者。返回 groups 按堆叠起始格区分（空格则无触发，界面跳过）。
static func retreat_extra_loss(context: Dictionary, paths: Dictionary, tagalongs: Array = []) -> Dictionary:
	var state := Support.state_of(context)
	var pending: Dictionary = _dict(state.get("pending", {}))
	if str(pending.get("kind", "")) != "retreat":
		return Result.failure(_code(context, "retreat-plan"), "当前没有待撤退单位")
	var work: Dictionary = state.duplicate(true)
	var work_pending: Dictionary = _dict(work.get("pending", {}))
	var staged := _retreat_stage(context, work, work_pending, paths, tagalongs, false)
	if not staged.ok:
		return staged
	var info: Dictionary = staged.value if staged.value is Dictionary else {}
	var groups: Array = _array(info.get("groups", [])).duplicate(true)
	return Result.success({"points": groups.size(), "groups": groups})


## 9.12 按方提交撤退：整方待撤单位（含 9.12d 加入的跟随者）先一次校验；
## 任一未选齐、路线/跟随失效或 9.12e 额外损失未在触发堆叠选定额外承受者，整方都不落盘。
## 校验通过后逐枚落位；每堆额外损失只扣 1 步且只扣到拥有方明确选定的承受者。
static func retreat_commit(context: Dictionary, paths: Dictionary, tagalongs: Array = [],
		extra_loss_takers: Dictionary = {}) -> Dictionary:
	var state := Support.state_of(context)
	var pending: Dictionary = _dict(state.get("pending", {}))
	if str(pending.get("kind", "")) != "retreat":
		return Result.failure(_code(context, "retreat-commit"), "当前没有待撤退单位")
	var work: Dictionary = state.duplicate(true)
	var work_pending: Dictionary = _dict(work.get("pending", {}))
	var staged := _retreat_stage(context, work, work_pending, paths, tagalongs, true)
	if not staged.ok:
		return staged
	var info: Dictionary = staged.value if staged.value is Dictionary else {}
	var resolution: Dictionary = _dict(info.get("resolution", {})).duplicate(true)
	var queue: Array = _array(info.get("queue", [])).duplicate(true)
	var fallback: bool = bool(info.get("fallback", false))
	var rows: Array = _array(info.get("rows", []))
	var row_paths: Dictionary = _dict(info.get("row_paths", {}))
	var groups: Array = _array(info.get("groups", []))
	var normalized_takers := {}
	for raw_key: Variant in extra_loss_takers.keys():
		normalized_takers[str(raw_key)] = extra_loss_takers[raw_key]
	var chosen_takers := {}
	var missing_groups := 0
	for raw_group: Variant in groups:
		var group: Dictionary = _dict(raw_group)
		var hex := str(group.get("hex", ""))
		var ids: Array = _array(group.get("unitIds", []))
		if not normalized_takers.has(hex):
			missing_groups += 1
			continue
		var pick: Variant = normalized_takers[hex]
		if not pick is String or str(pick) == "":
			missing_groups += 1
			continue
		if not ids.has(str(pick)):
			return Result.failure(_code(context, "retreat-extra-loss"),
				"额外损失承受者须从该堆叠撤退中的 DG 单位中选择")
		chosen_takers[hex] = str(pick)
	if missing_groups > 0:
		return Result.failure(_code(context, "retreat-extra-loss"),
			"9.12e：还有 %d 个撤退堆叠未选择额外损失承受者" % missing_groups)
	var touched := {}
	var logs: Array = []
	var entry_events: Array = []
	var work_units: Dictionary = _dict(work.get("units", {}))
	for raw_row: Variant in rows:
		var row: Dictionary = _dict(raw_row)
		var unit_id := str(row.get("id", ""))
		var participant: bool = bool(row.get("participant", false))
		var tagalong: bool = bool(row.get("tagalong", false))
		var routes: Array = _array(row.get("routes", []))
		var unit: Dictionary = _dict(work_units.get(unit_id, {}))
		if unit.is_empty():
			if participant and not fallback:
				queue.pop_front()
			continue
		if row_paths.has(unit_id):
			var path: Array = _array(row_paths[unit_id])
			var applied := _apply_retreat_work(context, work, unit_id, path, touched, entry_events, {}, true)
			if not applied.ok:
				return applied
			if participant and not fallback:
				queue.pop_front()
			logs.append("%s%s至 %s" % [str(unit.get("name", unit_id)),
				"跟随撤退" if tagalong else "撤退", str(path.back())])
		elif participant and routes.is_empty():
			unit["destroyedByEnemy"] = true
			_append_dead(work, unit)
			work_units.erase(unit_id)
			touched[unit_id] = true
			if not fallback:
				queue.pop_front()
			logs.append("%s 无合法撤退落点，被消灭" % str(unit.get("name", unit_id)))
		elif participant and not fallback:
			queue.pop_front()
	for raw_group: Variant in groups:
		var group: Dictionary = _dict(raw_group)
		var hex := str(group.get("hex", ""))
		var taker_id := str(chosen_takers.get(hex, ""))
		var taker: Dictionary = _dict(_dict(work.get("units", {})).get(taker_id, {}))
		if taker.is_empty():
			continue
		_take_steps_work(work, [taker], taker_id, 1, touched)
		logs.append("%s 额外损失 1 步（9.12e · 堆叠 %s）" % [str(taker.get("name", taker_id)), hex])
	resolution["queue"] = queue
	var next := _next_retreat_work(context, work, resolution, true, touched, logs, entry_events)
	if not next.ok:
		return next
	var patch := Support.patch_from_work(state, work, touched, RESOLUTION_STATE_KEYS)
	patch.logs = logs
	return Result.success({"patch": patch, "entryEvents": entry_events})


## 内部整方输入校验：生成当前方参战行 + 已加入跟随者行、路线校验与 9.12e 触发组。
## require_complete 为真时，所有需选路线的单位必须给出合法路径且路径在合法路线内。
static func _retreat_stage(context: Dictionary, work: Dictionary, work_pending: Dictionary,
		paths: Dictionary, tagalongs: Array, require_complete: bool) -> Dictionary:
	var resolution: Dictionary = _dict(work_pending.get("resolution", {})).duplicate(true)
	var queue: Array = _array(resolution.get("queue", [])).duplicate(true)
	var lead_id := str(work_pending.get("unitId", ""))
	var units: Dictionary = _dict(work.get("units", {}))
	var lead: Dictionary = _dict(units.get(lead_id, {}))
	var side := str(lead.get("side", ""))
	var tasks: Array = _retreat_side_tasks(work, queue, side)
	var fallback := false
	if tasks.is_empty() and not lead.is_empty():
		fallback = true
		tasks = [_fallback_retreat_task(work_pending, lead_id)]
	var rows: Array = []
	var participant_ids := {}
	for raw_task: Variant in tasks:
		var task: Dictionary = _dict(raw_task)
		var unit_id := str(task.get("id", ""))
		var unit: Dictionary = _dict(units.get(unit_id, {}))
		if unit.is_empty():
			continue
		participant_ids[unit_id] = true
		var origin := str(unit.get("hex", ""))
		rows.append({"id": unit_id, "from": origin,
			"routes": _retreat_task_routes(context, unit, origin, task),
			"participant": true, "tagalong": false})
	var joined: Array = []
	for raw_id: Variant in tagalongs:
		var id := str(raw_id)
		if id != "" and not joined.has(id):
			joined.append(id)
	if not joined.is_empty():
		var follower_map := {}
		for raw_entry: Variant in _retreat_follower_entries(context, work, side, tasks):
			var entry: Dictionary = _dict(raw_entry)
			follower_map[str(entry.get("id", ""))] = entry
		for id: String in joined:
			if participant_ids.has(id) or not follower_map.has(id):
				return Result.failure(_code(context, "retreat-follower"),
					"该单位不能跟随撤退（9.12d：仅未参战战斗单位与编内卡车可加入）")
			var entry: Dictionary = _dict(follower_map[id])
			if not bool(entry.get("joinable", false)):
				return Result.failure(_code(context, "retreat-follower"),
					"跟随单位无合法撤退落点，不能加入")
			rows.append({"id": id, "from": str(entry.get("from", "")),
				"routes": _array(entry.get("routes", [])),
				"participant": false, "tagalong": true})
	var chosen_paths := {}
	for raw_key: Variant in paths.keys():
		chosen_paths[str(raw_key)] = paths[raw_key]
	var rows_by_id := {}
	for raw_row: Variant in rows:
		rows_by_id[str(_dict(raw_row).get("id", ""))] = _dict(raw_row)
	for raw_key: Variant in chosen_paths.keys():
		if not rows_by_id.has(str(raw_key)):
			return Result.failure(_code(context, "retreat-path"), "该单位不在当前撤退名单")
	var row_paths := {}
	var outcomes := {}
	var missing: Array = []
	for raw_row: Variant in rows:
		var row: Dictionary = _dict(raw_row)
		var unit_id := str(row.get("id", ""))
		var routes: Array = _array(row.get("routes", []))
		if chosen_paths.has(unit_id):
			var chosen: Variant = chosen_paths[unit_id]
			if not chosen is Array or not routes.has(chosen):
				return Result.failure(_code(context, "retreat-path"), "须从当前合法撤退路线中选择")
			row_paths[unit_id] = chosen
			outcomes[unit_id] = _retreat_route_outcome(context, work, unit_id, chosen)
		elif require_complete:
			if bool(row.get("tagalong", false)) or not routes.is_empty():
				missing.append(unit_id)
	if require_complete and not missing.is_empty():
		return Result.failure(_code(context, "retreat-incomplete"),
			"还有 %d 枚单位未选撤退落点" % missing.size())
	var origin_order: Array = []
	var rows_by_origin := {}
	for raw_row: Variant in rows:
		var row: Dictionary = _dict(raw_row)
		var origin := str(row.get("from", ""))
		if not rows_by_origin.has(origin):
			rows_by_origin[origin] = []
			origin_order.append(origin)
		(rows_by_origin[origin] as Array).append(row)
	var groups: Array = []
	for origin: String in origin_order:
		var trigger := false
		for raw_row: Variant in rows_by_origin[origin]:
			var id := str(_dict(raw_row).get("id", ""))
			if outcomes.has(id) and bool(_dict(outcomes[id]).get("extraLoss", false)):
				trigger = true
				break
		if not trigger:
			continue
		var takers: Array = []
		for raw_row: Variant in rows_by_origin[origin]:
			var id := str(_dict(raw_row).get("id", ""))
			if not outcomes.has(id):
				continue
			var outcome: Dictionary = _dict(outcomes[id])
			if not bool(outcome.get("destroyed", false)) and bool(outcome.get("dg", false)):
				takers.append(id)
		if not takers.is_empty():
			groups.append({"hex": origin, "unitIds": takers})
	return Result.success({"side": side, "tasks": tasks, "fallback": fallback, "queue": queue,
		"resolution": resolution, "rows": rows, "row_paths": row_paths, "outcomes": outcomes,
		"groups": groups, "joined": joined})


## 9.12d 可跟随候选：未参战战斗单位 / 编内卡车，与某一仍能走路的参战撤退单位同格。
## 跟随者按同堆主撤退单位的满撤退距离与禁入判据算自己的合法落点。
static func _retreat_follower_entries(context: Dictionary, work: Dictionary, side: String,
		tasks: Array) -> Array:
	var units: Dictionary = _dict(work.get("units", {}))
	var participant_ids := {}
	var host_by_origin := {}
	for raw_task: Variant in tasks:
		var task: Dictionary = _dict(raw_task)
		var unit_id := str(task.get("id", ""))
		var unit: Dictionary = _dict(units.get(unit_id, {}))
		if unit.is_empty():
			continue
		participant_ids[unit_id] = true
		var origin := str(unit.get("hex", ""))
		if origin == "" or host_by_origin.has(origin):
			continue
		if not _retreat_task_routes(context, unit, origin, task).is_empty():
			host_by_origin[origin] = task
	var entries: Array = []
	var ids: Array = units.keys()
	ids.sort()
	for raw_id: Variant in ids:
		var unit_id := str(raw_id)
		if participant_ids.has(unit_id) or not units[raw_id] is Dictionary:
			continue
		var unit: Dictionary = _dict(units[raw_id])
		if str(unit.get("side", "")) != side or str(unit.get("kind", "")) == "aircraft":
			continue
		if int(unit.get("steps", 1)) <= 0:
			continue
		var origin := str(unit.get("hex", ""))
		if origin == "" or not host_by_origin.has(origin):
			continue
		var organic: bool = Support.is_organic_truck(context, unit)
		if not Retreat.may_follow({"participated": false, "combat": bool(unit.get("combat", false)),
				"isOrganicTruck": organic}):
			continue
		if organic:
			var has_combat := false
			for raw_other: Variant in units:
				var other: Dictionary = _dict(units[raw_other])
				if str(other.get("side", "")) == side and str(other.get("hex", "")) == origin \
						and bool(other.get("combat", false)) and int(other.get("steps", 1)) > 0:
					has_combat = true
					break
			if Retreat.truck_alone_illegal(true, has_combat):
				continue
		var host_task: Dictionary = _dict(host_by_origin[origin])
		var routes := _retreat_task_routes(context, unit, origin, host_task)
		var destinations := _retreat_destinations(context, work, unit_id, origin, routes)
		entries.append({"id": unit_id, "from": origin, "joinable": not destinations.is_empty(),
			"destinations": destinations, "routes": routes})
	return entries


static func _retreat_destinations(context: Dictionary, work: Dictionary, unit_id: String,
		origin: String, routes: Array) -> Array:
	var best := {}
	var order: Array = []
	for raw_route: Variant in routes:
		var route: Array = _array(raw_route)
		if route.size() < 2:
			continue
		var dest_hex := str(route.back())
		var outcome := _retreat_route_outcome(context, work, unit_id, route)
		if not best.has(dest_hex):
			order.append(dest_hex)
			best[dest_hex] = {"hex": dest_hex, "path": route.duplicate(), "outcome": outcome}
		elif _retreat_outcome_rank(outcome) < _retreat_outcome_rank(_dict(best[dest_hex].get("outcome", {}))):
			best[dest_hex] = {"hex": dest_hex, "path": route.duplicate(), "outcome": outcome}
	var out: Array = []
	for hex: String in order:
		out.append(best[hex])
	return out


static func _retreat_side_tasks(work: Dictionary, queue: Array, side: String) -> Array:
	var out: Array = []
	var units: Dictionary = _dict(work.get("units", {}))
	for raw: Variant in queue:
		var task: Dictionary = _dict(raw)
		var id := str(task.get("id", ""))
		if not units.has(id) or not units[id] is Dictionary:
			break
		if str((units[id] as Dictionary).get("side", "")) != side:
			break
		out.append(task)
	return out


static func _fallback_retreat_task(pending: Dictionary, unit_id: String) -> Dictionary:
	var routes: Array = _array(pending.get("routes", []))
	var count := 0
	if not routes.is_empty():
		count = _array(routes[0]).size() - 1
	return {"id": unit_id, "count": maxi(0, count), "occupied": {}, "routes": routes}


static func _retreat_task_routes(context: Dictionary, unit: Dictionary, origin: String, task: Dictionary) -> Array:
	if task.has("routes"):
		return _array(task.get("routes", []))
	var routes: Array = []
	_retreat_paths(context, unit, origin, [origin], int(task.get("count", 0)),
		_dict(task.get("occupied", {})), routes)
	return routes


## 逐个候选路径在状态副本上按同一条撤退结算链试走（延后额外损失，由堆叠选择承受者），
## 得到引擎口径的后果：destroyed / dg（结束时 DG）/ dgGained / extraLoss（本路径触发 9.12e）/
## stepsLost / zocEntries。
static func _retreat_route_outcome(context: Dictionary, work: Dictionary, unit_id: String, route: Array) -> Dictionary:
	var trial: Dictionary = work.duplicate(true)
	var touched := {}
	var stats := {}
	var before: Dictionary = _dict(_dict(trial.get("units", {})).get(unit_id, {}))
	var applied := _apply_retreat_work(context, trial, unit_id, route, touched, [], stats, true)
	if not applied.ok:
		return {"destroyed": true, "dg": false, "dgGained": false, "extraLoss": false,
			"stepsLost": 0, "zocEntries": 0}
	var after: Dictionary = _dict(_dict(trial.get("units", {})).get(unit_id, {}))
	var destroyed: bool = after.is_empty() or int(after.get("steps", 0)) <= 0
	var lost: int = maxi(0, int(before.get("steps", 0)) - int(after.get("steps", 0)))
	var dg_gained: bool = not destroyed and bool(after.get("disorganized", false)) \
		and not bool(before.get("disorganized", false))
	return {"destroyed": destroyed, "dg": bool(after.get("disorganized", false)),
		"dgGained": dg_gained, "extraLoss": bool(stats.get("extraLossTrigger", false)),
		"stepsLost": lost, "zocEntries": int(stats.get("zocEntries", 0))}


static func _retreat_outcome_rank(outcome: Dictionary) -> int:
	return (10000 if bool(outcome.get("destroyed", false)) else 0) \
		+ (1000 if bool(outcome.get("extraLoss", false)) else 0) \
		+ int(outcome.get("stepsLost", 0)) * 500 \
		+ (100 if bool(outcome.get("dgGained", false)) else 0) \
		+ int(outcome.get("zocEntries", 0))


static func _retreat_plan_key(pending: Dictionary, side: String, tasks: Array, followers: Array = []) -> String:
	var ids: Array = []
	for raw: Variant in tasks:
		var task: Dictionary = raw if raw is Dictionary else {}
		ids.append(str(task.get("id", "")))
	var routes: Array = _array(pending.get("routes", []))
	var route_texts: Array = []
	for raw: Variant in routes:
		route_texts.append(",".join(_array(raw)))
	var follower_parts: Array = []
	for raw_follower: Variant in followers:
		var follower: Dictionary = _dict(raw_follower)
		var dests: Array = []
		for raw_dest: Variant in _array(follower.get("destinations", [])):
			var dest: Dictionary = _dict(raw_dest)
			var outcome: Dictionary = _dict(dest.get("outcome", {}))
			dests.append("%s:%s:%s" % [str(dest.get("hex", "")),
				"1" if bool(outcome.get("extraLoss", false)) else "0",
				"1" if bool(outcome.get("destroyed", false)) else "0"])
		follower_parts.append("%s@%s:%s:%s" % [str(follower.get("id", "")),
			str(follower.get("from", "")), "1" if bool(follower.get("joinable", false)) else "0",
			",".join(dests)])
	return "%s|%s|%s|%s" % [side, ">".join(ids), "|".join(route_texts), ";".join(follower_parts)]


static func advance_after_combat(context: Dictionary, ids: Array) -> Dictionary:
	var state := Support.state_of(context)
	var pending: Dictionary = _dict(state.get("pending", {}))
	if not pending.has("advance"):
		return Result.failure(_code(context, "combat-advance"), "当前无战后推进入口")
	var advance: Array = _array(pending.get("advance", []))
	var normalized: Array = []
	for raw_id: Variant in ids:
		var id := str(raw_id)
		if not advance.has(id):
			return Result.failure(_code(context, "combat-advance"), "所选单位无推进资格")
		normalized.append(id)
	if normalized.is_empty() and bool(pending.get("advanceRequired", false)):
		return Result.failure(_code(context, "combat-advance"), "当前战斗结果必须推进")
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	for id: String in normalized:
		if Support.unit_by_id(work, id).is_empty():
			return Result.failure(_code(context, "combat-advance"), "所选单位无推进资格")
		var arrived := _arrive_work(context, work, id, str(pending.get("hex", "")), touched, "advance")
		if not arrived.ok:
			return arrived
	work["pending"] = {}
	var patch := Support.patch_from_work(state, work, touched, RESOLUTION_STATE_KEYS)
	patch.logs = ["结束战后推进"]
	return Result.success({"patch": patch})


static func _next_retreat_work(context: Dictionary, work: Dictionary, resolution: Dictionary,
		interactive: bool, touched: Dictionary, logs: Array, entry_events: Array = []) -> Dictionary:
	var queue: Array = _array(resolution.get("queue", []))
	while not queue.is_empty():
		var task: Dictionary = _dict(queue[0])
		var unit_id := str(task.get("id", ""))
		var units: Dictionary = _dict(work.get("units", {}))
		if not units.has(unit_id) or not units[unit_id] is Dictionary:
			queue.pop_front()
			continue
		var unit: Dictionary = units[unit_id]
		var origin := str(unit.get("hex", ""))
		var routes: Array = []
		_retreat_paths(context, unit, origin, [origin], int(task.get("count", 0)),
			_dict(task.get("occupied", {})), routes)
		if routes.is_empty():
			unit["destroyedByEnemy"] = true
			_append_dead(work, unit)
			units.erase(unit_id)
			touched[unit_id] = true
			queue.pop_front()
		elif interactive:
			work["pending"] = {"kind": "retreat", "hex": origin, "unitId": unit_id,
				"routes": routes, "resolution": resolution}
			return Result.success({})
		else:
			var applied := _apply_retreat_work(context, work, unit_id, routes[0], touched, entry_events)
			if not applied.ok:
				return applied
			queue.pop_front()
	return _finish_work(context, work, _dict(resolution.get("battle", {})),
		bool(resolution.get("attackerRetreated", false)),
		int(resolution.get("unmetOptions", 0)), touched, logs)


static func _finish_work(context: Dictionary, work: Dictionary, battle: Dictionary,
		has_attacker_retreat: bool, unmet_options: int, touched: Dictionary, logs: Array) -> Dictionary:
	var attacker_side := _actor(context)
	var defender_side := PhaseOrder.other_side(attacker_side)
	var battle_hex := str(battle.get("hex", ""))
	if battle.get("disorganize", false):
		_disorganize_work(work, battle_hex, defender_side, touched)
	var remaining: Array = _survivors(work, battle.get("attackers", []))
	var origins: Array = []
	var exploit_candidates: Array = []
	var phase := str(work.get("phase", ""))
	var mobile_overrun: bool = battle.get("overrun", false) and context.get("mobileOverrun", false)
	for unit: Dictionary in remaining:
		if not mobile_overrun:
			unit["lastAttack"] = phase
		touched[str(unit.get("id", ""))] = true
		if not origins.has(unit.get("hex", "")):
			origins.append(unit.get("hex", ""))
		exploit_candidates.append({"id": str(unit.get("id", "")),
			"rating": int(_unit_stats(context, unit).get("ar", 0)),
			"disorganized": unit.get("disorganized", false)})
	var adjacent := func(a: String, b: String) -> bool:
		return Support.neighbors_of(context, a).has(b)
	for raw_id: Variant in Outcome.exploit_eligibility({"threshold": battle.get("exploit"),
			"combatPhase": phase == PhaseOrder.COMBAT, "unmetOptions": unmet_options,
			"origins": origins, "attackers": exploit_candidates}, adjacent):
		var id := str(raw_id)
		var units: Dictionary = _dict(work.get("units", {}))
		if units.has(id) and units[id] is Dictionary:
			(units[id] as Dictionary)["exploit"] = true
			touched[id] = true
	var attacked: Dictionary = _dict(work.get("attacked", {})).duplicate(true)
	if not mobile_overrun:
		attacked[phase + ":" + battle_hex] = true
	work["attacked"] = attacked
	var advance_ids: Array = []
	var overrun_battle := bool(battle.get("overrun", false))
	var can_advance := overrun_battle or Retreat.may_advance({"spentCombatSupply": true, "attackerChoseRetreat": has_attacker_retreat})
	if can_advance and not (mobile_overrun and has_attacker_retreat) and not Support.combat_hexes(work, defender_side).has(battle_hex) \
			and not Support.is_source(context, battle_hex, defender_side):
		for unit: Dictionary in _survivors(work, battle.get("attackers", [])):
			var from := str(unit.get("hex", ""))
			if Support.neighbors_of(context, from).has(battle_hex) \
					and Support.move_cost(context, from, battle_hex, str(unit.get("mobility", ""))) != null:
				advance_ids.append(str(unit.get("id", "")))
	work["pending"] = {}
	if not advance_ids.is_empty():
		work["pending"] = {"advance": advance_ids, "hex": battle_hex,
			"advanceRequired": Retreat.advance_required(overrun_battle)}
	logs.append("应用战果 %s" % str(battle.get("code", "")))
	return Result.success({})


static func _take_steps_work(work: Dictionary, units: Array, lead: String, count: int,
		touched: Dictionary) -> void:
	var order: Array = units.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("id", "")) == lead and str(b.get("id", "")) != lead)
	var work_units: Dictionary = _dict(work.get("units", {}))
	for unit: Dictionary in order:
		if count <= 0:
			break
		var id := str(unit.get("id", ""))
		if not work_units.has(id) or not work_units[id] is Dictionary:
			continue
		var live: Dictionary = work_units[id]
		var lost := mini(int(live.get("steps", 0)), count)
		live["steps"] = int(live.get("steps", 0)) - lost
		live["stepsLost"] = int(live.get("stepsLost", 0)) + lost
		touched[id] = true
		count -= lost
		if int(live.get("steps", 0)) == 0:
			live["destroyedByEnemy"] = true
			_append_dead(work, live)
			work_units.erase(id)


static func _append_dead(work: Dictionary, unit: Dictionary) -> void:
	var dead: Variant = work.get("deadPile", [])
	if not dead is Array:
		dead = []
		work["deadPile"] = dead
	(dead as Array).append(unit.duplicate(true))


static func _disorganize_work(work: Dictionary, hex: String, side: String, touched: Dictionary) -> void:
	var units: Dictionary = _dict(work.get("units", {}))
	for raw_id: Variant in units.keys():
		var id := str(raw_id)
		var row: Variant = units[raw_id]
		if row is Dictionary and str((row as Dictionary).get("side", "")) == side \
				and str((row as Dictionary).get("hex", "")) == hex:
			touched[id] = true
	Modes.disorganize_hex(units, hex, side)


static func _arrive_work(context: Dictionary, work: Dictionary, unit_id: String, hex: String,
		touched: Dictionary, arrival_kind := "move") -> Dictionary:
	var work_context: Dictionary = context.duplicate()
	work_context["state"] = work
	var planned := MovementActions.plan_arrive(work_context, unit_id, hex, arrival_kind)
	if planned.ok:
		Support.apply_patch_to_work(work, planned.value.patch)
		touched[unit_id] = true
		return Result.success({})
	var unit := Support.unit_by_id(work, unit_id)
	if not unit.is_empty():
		unit["hex"] = hex
		touched[unit_id] = true
	return Result.success({})


static func _apply_retreat_work(context: Dictionary, work: Dictionary, unit_id: String, route: Array,
		touched: Dictionary, entry_events: Array = [], stats: Dictionary = {},
		defer_extra_loss := false) -> Dictionary:
	var neighbors: Dictionary = _dict(Support.board_of(context).get("neighbors", {}))
	for index: int in range(1, route.size()):
		var to := str(route[index])
		var unit := Support.unit_by_id(work, unit_id)
		if unit.is_empty():
			break
		var entered_side := str(unit.get("side", ""))
		var entered_combat := bool(unit.get("combat", false))
		var enemy_zoc := Zoc.enemy_zoc(_dict(work.get("units", {})), entered_side, neighbors)
		var arrived := _arrive_work(context, work, unit_id, to, touched, "retreat")
		if not arrived.ok:
			return arrived
		entry_events.append({"unitId": unit_id, "hex": to, "side": entered_side, "combat": entered_combat})
		unit = Support.unit_by_id(work, unit_id)
		if unit.is_empty():
			break
		var enters: bool = enemy_zoc.has(to)
		var pre_dg: bool = bool(unit.get("disorganized", false))
		if stats != null:
			stats["zocEntries"] = int(stats.get("zocEntries", 0)) + (1 if enters else 0)
			if enters and pre_dg:
				stats["extraLossTrigger"] = true
		if Retreat.ezoc_stack_loses_step(enters, pre_dg) and not defer_extra_loss:
			_take_steps_work(work, [unit], unit_id, 1, touched)
		if Retreat.hex_takes_dg(enters, index - 1, true):
			_disorganize_work(work, to, str(unit.get("side", "")), touched)
		if not _dict(work.get("units", {})).has(unit_id):
			break
	return Result.success({})


static func _retreat_paths(context: Dictionary, unit: Dictionary, origin: String, path: Array,
		left: int, occupied: Dictionary, routes: Array) -> void:
	if left == 0:
		if Support.distance_between(context, origin, str(path.back())) == path.size() - 1:
			routes.append(path)
		return
	var at := str(path.back())
	var enemy := PhaseOrder.other_side(str(unit.get("side", "")))
	for raw_to: Variant in Support.neighbors_of(context, at):
		var to := str(raw_to)
		if not Support.area_has(context, to) or path.has(to) or Retreat.entry_blocked(occupied.has(to)) \
				or Support.is_source(context, to, enemy):
			continue
		if Support.move_cost(context, at, to, str(unit.get("mobility", ""))) != null:
			_retreat_paths(context, unit, origin, path + [to], left - 1, occupied, routes)


static func _survivors(work: Dictionary, raw_ids: Variant) -> Array:
	var units: Array = []
	var table: Dictionary = _dict(work.get("units", {}))
	for raw_id: Variant in _array(raw_ids):
		var id := str(raw_id)
		if table.has(id) and table[id] is Dictionary:
			units.append(table[id])
	return units


static func _steps(units: Array) -> int:
	var number := 0
	for unit: Dictionary in units:
		number += int(unit.get("steps", 0))
	return number


static func strengths(context: Dictionary, setup: Dictionary, defense_supplied: bool,
		choices: Dictionary = {}) -> Dictionary:
	var board := Support.board_of(context)
	var cells: Dictionary = _dict(board.get("cells", {}))
	var hex := str(setup.get("hex", ""))
	var cell: Dictionary = _dict(cells.get(hex, {}))
	var terrains: Array = _array(cell.get("terrainsPresent", []))
	var fixed_defender := str(choices.get("defender", ""))
	if fixed_defender != "" and not terrains.has(fixed_defender):
		return {"error": "terrain-choice", "attack": 0.0, "defense": 0.0, "category": ""}
	var defender_at := 0
	for unit: Dictionary in _array(setup.get("defenders", [])):
		defender_at = maxi(defender_at, _anti_tank(context, unit))
	var attacker_choices: Dictionary = _dict(choices.get("attackers", {}))
	var min_odds := INF
	var selected := {}
	var candidates: Array = [fixed_defender] if fixed_defender != "" \
		else (terrains if not terrains.is_empty() else [""])
	for feature: String in candidates:
		var category := str(_dict(_dict(board.get("features", {})).get(feature, {})).get("combatLine", ""))
		var attack := 0.0
		var defense := 0.0
		for unit: Dictionary in _array(setup.get("attackers", [])):
			var origin := str(unit.get("hex", ""))
			var chosen := str(attacker_choices.get(origin, ""))
			if chosen != "" and not terrains.has(chosen) and chosen != feature \
					and _river_key(context, origin, hex, chosen) == "":
				return {"error": "terrain-choice", "attack": 0.0, "defense": 0.0, "category": ""}
			attack += _strength(context, unit, feature, hex, true, true, defender_at, chosen)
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
		attacking: bool, supplied: bool, defender_at := 0, terrain_choice := "") -> float:
	var definitions: Dictionary = _dict(context.get("definitions", {}))
	var definition: Dictionary = _dict(definitions.get(str(unit.get("definitionId", ""))))
	var factors: Dictionary = _dict(definition.get("factors", {}))
	var face: Dictionary = _dict(factors.get(str(unit.get("mode", "combat")), {}))
	var effect := Modes.ground_mode_effect(_mode_state(context, unit))
	var classes: Dictionary = _dict(definition.get("classes", {}))
	var combat_class := str(classes.get("combatClass", "other"))
	var board := Support.board_of(context)
	var features: Dictionary = _dict(board.get("features", {}))
	var terrain_mult := 1.0
	if attacking and terrain_choice != "":
		var river := _river_key(context, str(unit.get("hex", "")), hex, terrain_choice)
		if river != "":
			terrain_mult = _river_multiplier(context, combat_class, river)
		else:
			terrain_mult = _multiplier(_dict(_dict(_dict(
				_dict(features.get(terrain_choice, {})).get("attack", {})).get(combat_class, {}))), true)
	else:
		# §9.4b：未提供来向选择时只取防御格格内地形，绝不与格边河流倍率累计。
		# §9.4d：守方读 Defense 列，表里没有 defense 列就是 ×1（单列印面的作品即此形）。
		var feature_row: Dictionary = _dict(features.get(feature, {}))
		var attack_table: Dictionary = _dict(feature_row.get("attack", {}))
		var defense_table: Dictionary = _dict(feature_row.get("defense", {}))
		var column: Dictionary = attack_table
		if not attacking and not defense_table.is_empty():
			column = defense_table
		var row: Dictionary = _dict(column.get(combat_class, {}))
		terrain_mult = _multiplier(row, attacking)
	if attacking:
		terrain_mult = CombatTerrain.anti_tank_factor(terrain_mult, _anti_tank(context, unit), defender_at)
	var printed := 0.0 if unit.get("bracketed", false) else float(face.get("attack", 0))
	return CombatTerrain.strength({"attacking": attacking, "printedRe": unit.get("printedRe", 0),
		"stepsLost": unit.get("stepsLost", 0), "strength": printed,
		"attackFactor": effect.attackFactor, "defenseFactor": effect.defenseFactor,
		"supplied": supplied, "outOfSupply": unit.get("outOfSupply", false),
		"combatClass": combat_class}, {}) * terrain_mult


## 攻方来向格边地形键（minor / major / lake）；没有或 choice 不是对应河岸键时返回空串。
static func _river_key(context: Dictionary, origin: String, hex: String, choice: String) -> String:
	var crossing := Support.edge_between(context, origin, hex)
	var river := str(crossing.get("river", "")) if crossing is Dictionary else ""
	if river == "":
		return ""
	var key := "%s-river" % river
	if choice == "":
		return river
	return river if choice == key or choice == river else ""


static func _river_multiplier(context: Dictionary, combat_class: String, river: String) -> float:
	var board := Support.board_of(context)
	var name := str({"minor": "Minor River", "major": "Major River", "lake": "Lake/Blocked"}.get(river, ""))
	var attack := _dict(_dict(_dict(board.get("features", {})).get(name, {})).get("attack", {}))
	return _multiplier(_dict(attack.get(combat_class, {})), true)


static func _attacker_origins(setup: Dictionary) -> Array:
	var origins: Array = []
	for unit: Dictionary in _array(setup.get("attackers", [])):
		var origin := str(unit.get("hex", ""))
		if origin != "" and not origins.has(origin):
			origins.append(origin)
	return origins


## §9.4e：单位反坦克等级 0/1/2（none/light/heavy）；作品可经 context.antiTankLevel 回调注入。
static func _anti_tank(context: Dictionary, unit: Dictionary) -> int:
	var raw: Variant = unit.get("antiTank", unit.get("antiTankLevel", null))
	if raw == null:
		var definitions: Dictionary = _dict(context.get("definitions", {}))
		var definition: Dictionary = _dict(definitions.get(str(unit.get("definitionId", ""))))
		raw = definition.get("antiTank", definition.get("antiTankLevel", 0))
	if raw is String:
		return int({"none": 0, "light": 1, "heavy": 2}.get(raw, 0))
	return int(raw) if raw is int or raw is float else 0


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


static func _has_id(rows: Array, id: String) -> bool:
	for row: Variant in rows:
		if row is Dictionary and str((row as Dictionary).get("id", "")) == id:
			return true
	return false


## 战斗补给账本：把盘上补给站与运输车货载按可达性提供给 combat_supply.gd；
## 扣款先记在本地副本，全部成功后才由 write_patch 写进 patch。
class CombatLedger extends RefCounted:
	const Res := preload("res://scripts/core/result.gd")
	var state: Dictionary
	var payment_sources: Callable
	var dumps: Dictionary
	var cargo: Dictionary = {}
	var dirty_dumps: Dictionary = {}

	func _init(context: Dictionary) -> void:
		var raw_state: Variant = context.get("state", {})
		state = raw_state if raw_state is Dictionary else {}
		var cb: Variant = context.get("paymentSources", null)
		payment_sources = cb if cb is Callable else Callable()
		var raw_dumps: Variant = state.get("dumps", {})
		dumps = (raw_dumps as Dictionary).duplicate(true) if raw_dumps is Dictionary else {}

	func _source(id: String) -> Dictionary:
		if dumps.has(id):
			var dump: Dictionary = dumps[id]
			if int(dump.get("tokens", 0)) <= 0:
				return {}
			return {"id": id, "tokens": int(dump.tokens), "wagon": false, "side": str(dump.get("side", ""))}
		var units: Dictionary = state.get("units", {})
		var unit: Dictionary = units.get(id, {})
		if unit.is_empty() or unit.get("cargo") == null:
			return {}
		var tokens := int(cargo.get(id, int(unit.get("cargo", 0))))
		if tokens <= 0:
			return {}
		return {"id": id, "tokens": tokens, "wagon": true, "side": str(unit.get("side", ""))}

	func can_use(unit: Dictionary, id: String) -> bool:
		if _source(id).is_empty():
			return false
		if not payment_sources.is_valid():
			return false
		var rows: Variant = payment_sources.call(unit, 1, "combat")
		if not rows is Array:
			return false
		for row: Variant in rows:
			if row is Dictionary and str((row as Dictionary).get("id", "")) == id:
				return true
		return false

	func available(units: Array, _include_organic: bool = true) -> Array:
		if units.is_empty() or not payment_sources.is_valid():
			return []
		var first: Variant = payment_sources.call(units[0], 1, "combat")
		var result: Array = []
		if not first is Array:
			return result
		for candidate: Variant in first:
			if not candidate is Dictionary:
				continue
			var id := str((candidate as Dictionary).get("id", ""))
			var reachable := true
			for unit: Dictionary in units:
				if not can_use(unit, id):
					reachable = false
					break
			if not reachable:
				continue
			var source := _source(id)
			if source.is_empty():
				continue
			result.append({"dumpId": id, "tokens": int(source.tokens)})
		return result

	func spend(payments: Array, permitted: Callable) -> Dictionary:
		var debits: Dictionary = {}
		var totals: Dictionary = {}
		for entry: Variant in payments:
			if not entry is Dictionary:
				return Res.failure("supply_payment", "无法识别所选补给付款")
			var row: Dictionary = entry
			var id := str(row.get("dumpId", ""))
			var tokens := int(row.get("tokens", 0))
			if tokens <= 0:
				return Res.failure("supply_payment", "补给付款须为正整数 T")
			if not bool(permitted.call(row)):
				return Res.failure("supply_payment", "这枚单位无法使用该补给来源")
			var source := _source(id)
			if source.is_empty() or tokens > int(source.tokens) - int(totals.get(id, 0)):
				return Res.failure("supply_payment", "补给须来自可追溯的本方补给站或运输车，且 T 数足够")
			totals[id] = int(totals.get(id, 0)) + tokens
			debits[id] = int(totals[id])
		var units: Dictionary = state.get("units", {})
		for id: String in debits:
			if dumps.has(id):
				dumps[id].tokens = int(dumps[id].tokens) - int(debits[id])
				dirty_dumps[id] = true
			else:
				var unit: Dictionary = units.get(id, {})
				cargo[id] = int(cargo.get(id, int(unit.get("cargo", 0)))) - int(debits[id])
		return Res.success({})

	func write_patch(patch: Dictionary, unit_rows: Dictionary) -> void:
		var units: Dictionary = state.get("units", {})
		for id: String in cargo:
			if not units.has(id):
				continue
			var row: Dictionary = unit_rows.get(id, (units[id] as Dictionary).duplicate(true))
			row["cargo"] = int(cargo[id])
			unit_rows[id] = row
		for id: String in dirty_dumps:
			if dumps.has(id):
				(patch.dumpUpserts as Dictionary)[id] = (dumps[id] as Dictionary).duplicate(true)
