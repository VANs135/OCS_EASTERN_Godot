extends RefCounted

## 条款：§18.1–§18.6、§19.0（L1 通用海军/两栖/登陆艇/港口动作接线）。
## 只读 context/context.state；所有判据复用 scripts/rules/series/naval/*.gd，
## 写操作返回 Result + Support patch；不识别任何作品名。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")
const BarrageActions := preload("res://scripts/rules/series/actions/barrage_actions.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const HedgehogActions := preload("res://scripts/rules/series/actions/hedgehog_actions.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")
const Verdict := preload("res://scripts/rules/series/naval_verdict.gd")
const NavalBlanks := preload("res://scripts/rules/series/naval_blanks.gd")
const Sealift := preload("res://scripts/rules/series/naval/sealift.gd")
const Amphibious := preload("res://scripts/rules/series/naval/amphibious.gd")
const BeachAssault := preload("res://scripts/rules/series/naval/beach_assault.gd")
const LandingCraft := preload("res://scripts/rules/series/naval/landing_craft.gd")
const Ships := preload("res://scripts/rules/series/naval/ships.gd")
const Ports := preload("res://scripts/rules/series/naval/ports.gd")
const NavalCombat := preload("res://scripts/rules/series/naval/combat.gd")

const NAVAL_KINDS := ["ship", "carrier", "landingCraft", "dukw", "lst"]
const LANDING_KINDS := ["landingCraft", "dukw", "lst"]


## 海运（19.0f）：容量、两港条件、货物移动与港口容量台账一次落盘。
static func plan_sealift(context: Dictionary, action: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var phase := str(state.get("phase", ""))
	var raw_units: Variant = action.get("unitIds", action.get("ids", []))
	var unit_ids: Array = raw_units if raw_units is Array else []
	if unit_ids.is_empty() and str(action.get("unitId", "")) != "":
		unit_ids = [str(action.get("unitId", ""))]
	if unit_ids.is_empty():
		return Result.failure("naval:sealift", "没有选择海运单位")
	var first := Support.unit_by_id(state, str(unit_ids[0]))
	if first.is_empty():
		return Result.failure("naval:sealift", "海运单位不存在")
	var origin := Support.normalize_hex(context,
		str(action.get("origin", first.get("hex", ""))))
	var destination := Support.normalize_hex(context,
		str(action.get("destination", action.get("to", action.get("target", "")))))
	if origin == "" or destination == "":
		return Result.failure("naval:sealift", "海运需要出发港与到达港")
	if origin == destination:
		return Result.failure("naval:sealift", "出发港与到达港不能相同")
	var origin_port := _port_at(context, origin)
	var dest_port := _port_at(context, destination)
	if origin_port.is_empty() or dest_port.is_empty():
		return Result.failure("naval:sealift", "出发格与到达格都必须是港口")
	if not _port_friendly(origin_port, side) or not _port_friendly(dest_port, side):
		return Result.failure("naval:sealift", "出发港与到达港都必须是友方港口")
	var cargo: Array = []
	var cargo_units: Array = []
	var mode := ""
	for raw_id: Variant in unit_ids:
		var unit_id := str(raw_id)
		var unit := Support.unit_by_id(state, unit_id)
		if unit.is_empty() or str(unit.get("side", "")) != side:
			return Result.failure("naval:sealift", "海运单位不存在或不属于本方")
		if str(unit.get("hex", "")) != origin:
			return Result.failure("naval:sealift", "海运单位必须在出发港")
		if _ship_kind(unit) != "" and not Ships.ship_needs_supply(_ship_kind(unit)):
			return Result.failure("naval:sealift", "舰船与登陆艇不使用海运（18.1a）")
		var unit_mode := str(unit.get("mode", "move"))
		if mode == "":
			mode = unit_mode
		elif mode != unit_mode:
			return Result.failure("naval:sealift", "同一批海运单位模式必须一致")
		if _is_moved(state, unit):
			return Result.failure("naval:sealift", "海运前后均不能移动（19.0f-C）")
		cargo.append(_cargo_item(context, unit))
		cargo_units.append(unit_id)
	var cost := Sealift.sealift_cost(cargo)
	if cost <= 0.0:
		return Result.failure("naval:sealift", "海运货载当量无效")
	var ratios: Array = action.get("ratios", Ports.PORT_CAPACITY_RATIO)
	var origin_check := _port_capacity_check(context, side, origin, origin_port,
		"sealift", "load", cost, unit_ids.size() == 1, true, ratios, action)
	if not bool(origin_check.get("ok", false)):
		return origin_check.get("result")
	var dest_check := _port_capacity_check(context, side, destination, dest_port,
		"sealift", "unload", cost, unit_ids.size() == 1, true, ratios, action)
	if not bool(dest_check.get("ok", false)):
		return dest_check.get("result")
	var work := _work_of(state)
	var key := _phase_key(state, side)
	var used := float(_dict(state.get("sealiftUsed", {})).get(key, 0.0))
	var sea_cap := _sea_cap(context, side)
	var verdict := Sealift.can_sealift({
		"seaCap": sea_cap, "seaCapUsed": used, "phase": phase, "mode": mode,
		"movedBefore": false, "movedAfter": false,
		"origin": _sealift_port_facts(origin_port, cost, float(origin_check.get("capacityT", 0.0))),
		"destination": _sealift_port_facts(dest_port, cost, float(dest_check.get("capacityT", 0.0))),
		"cargo": cargo,
	})
	if not bool(verdict.get("ok", false)):
		return Verdict.to_result(verdict)
	var used_after := Sealift.sealift_used_after(used, cost)
	var sealift_used: Dictionary = _dict(work.get("sealiftUsed", {})).duplicate(true)
	sealift_used[key] = used_after
	work["sealiftUsed"] = sealift_used
	var ledgers: Dictionary = _dict(work.get("portLedgers", {})).duplicate(true)
	ledgers[_ledger_key(state, origin)] = origin_check.get("ledger", {})
	ledgers[_ledger_key(state, destination)] = dest_check.get("ledger", {})
	work["portLedgers"] = ledgers
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var touched := {}
	for raw_id: Variant in unit_ids:
		var unit_id := str(raw_id)
		var unit: Dictionary = _unit_ref(units, unit_id)
		if unit.is_empty():
			continue
		unit["hex"] = destination
		unit["navalMovedPhase"] = key
		unit["sealifted"] = true
		var spent: Dictionary = _dict(work.get("spent", {})).duplicate(true)
		spent[unit_id] = maxf(_spent_value(state, unit_id, unit), float(unit.get("allowance", 0.0)))
		work["spent"] = spent
		units[unit_id] = unit
		touched[unit_id] = true
	work["units"] = units
	var patch := Support.patch_from_work(state, work, touched,
		["sealiftUsed", "portLedgers", "spent"])
	patch.logs = ["海运 %s → %s：%s（%s）" % [origin, destination, ", ".join(unit_ids), str(cost)]]
	return Result.success({"patch": patch, "report": {
		"cost": cost, "used": used_after, "seaCap": sea_cap,
		"origin": origin, "destination": destination, "units": cargo_units,
		"originCapacityT": origin_check.get("capacityT", 0.0),
		"destinationCapacityT": dest_check.get("capacityT", 0.0),
		"originException": bool(origin_check.get("singleUnitException", false)),
		"destinationException": bool(dest_check.get("singleUnitException", false)),
	}})


## 两栖登陆（18.5）：港口容量卸载免 ALT；未设防沿海格按 ALT 掷骰并兑现登陆后移动/免费燃料。
static func plan_amphibious_landing(context: Dictionary, action: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var phase := str(state.get("phase", ""))
	var craft_id := str(action.get("craftId", action.get("unitId", "")))
	if craft_id == "":
		return Result.failure("naval:amphibious", "没有指定登陆艇")
	var craft := Support.unit_by_id(state, craft_id)
	if craft.is_empty() or str(craft.get("side", "")) != side:
		return Result.failure("naval:amphibious", "登陆艇不存在或不属于本方")
	if _kind_of(craft) not in LANDING_KINDS:
		return Result.failure("naval:amphibious", "该单位不是登陆艇")
	var target := _action_hex(action, context, str(craft.get("hex", "")))
	if target == "":
		return Result.failure("naval:amphibious", "没有指定登陆格")
	var method := str(action.get("method", "alt"))
	var via_port := method == "port"
	if not via_port and target != str(craft.get("hex", "")) \
			and not Support.neighbors_of(context, str(craft.get("hex", ""))).has(target):
		return Result.failure("naval:amphibious", "登陆目标必须在登陆艇所在格或相邻格")
	var cargo_ids := _cargo_ids_for(state, craft, action)
	var sp_unload := 0.0
	if via_port:
		var sp_on_craft := maxf(0.0, float(craft.get("sp", 0.0)))
		var requested_sp := float(action.get("unloadSp",
			sp_on_craft if cargo_ids.is_empty() else 0.0))
		sp_unload = clampf(requested_sp, 0.0, sp_on_craft)
	if cargo_ids.is_empty() and sp_unload <= 0.0:
		return Result.failure("naval:amphibious", "登陆艇没有可卸载的单位或 SP")
	var cargo: Array = []
	var cargo_units: Array = []
	for raw_id: Variant in cargo_ids:
		var unit_id := str(raw_id)
		var unit := Support.unit_by_id(state, unit_id)
		if unit.is_empty() or str(unit.get("side", "")) != side:
			return Result.failure("naval:amphibious", "载货单位不存在或不属于本方")
		if str(unit.get("carriedBy", "")) != craft_id:
			return Result.failure("naval:amphibious", "该单位不在登陆艇上")
		cargo.append(_cargo_item(context, unit))
		cargo_units.append(unit_id)
	var total_re := 0.0
	for item: Dictionary in cargo:
		total_re += float(item.get("re", 0.0))
	var facts := _sea_facts(context, target)
	## 18.5d：免 ALT 的港口登陆也可在反应／进击阶段；ALT 只在移动阶段。
	var movement_verdict := Amphibious.alt_requires_movement_phase({
		"phase": phase, "viaFriendlyPortCapacity": via_port,
	})
	if not bool(movement_verdict.get("ok", false)):
		return Verdict.to_result(movement_verdict)
	if via_port:
		if phase != PhaseNames.REACTION and phase != PhaseNames.EXPLOITATION \
				and str(state.get("phasing", side)) != side:
			return Result.failure("naval:amphibious", "只有阶段方能在移动阶段执行港口登陆")
		if phase == PhaseNames.REACTION and side == str(state.get("phasing", "")):
			return Result.failure("naval:amphibious", "反应阶段只能由非阶段方行动")
		if target != str(craft.get("hex", "")):
			return Result.failure("naval:amphibious", "港口登陆要求登陆艇位于港口格")
		var port := _port_at(context, target)
		if port.is_empty() or not _port_friendly(port, side):
			return Result.failure("naval:amphibious", "港口登陆需要友方港口")
		var port_cargo: Array = cargo.duplicate(true)
		if sp_unload > 0.0:
			port_cargo.append({"kind": "sp", "amount": sp_unload})
		var cost := Sealift.sealift_cost(port_cargo)
		if cost <= 0.0:
			return Result.failure("naval:amphibious", "港口卸载货载当量无效")
		var single_combat := false
		if cargo_units.size() == 1 and sp_unload <= 0.0:
			var only := Support.unit_by_id(state, cargo_units[0])
			single_combat = not Support.is_transport_point(context, only) \
				and only.get("combat", true) != false
		var ratios: Array = action.get("ratios", Ports.PORT_CAPACITY_RATIO)
		var check := _port_capacity_check(context, side, target, port,
			"sealift", "unload", cost, single_combat, false, ratios, action)
		if not bool(check.get("ok", false)):
			return check.get("result")
		var port_work := _work_of(state)
		var port_ledgers: Dictionary = _dict(port_work.get("portLedgers", {})).duplicate(true)
		port_ledgers[_ledger_key(state, target)] = check.get("ledger", {})
		port_work["portLedgers"] = port_ledgers
		var port_units: Dictionary = _dict(port_work.get("units", {})).duplicate(true)
		var port_touched := {craft_id: true}
		var port_craft_row: Dictionary = port_units[craft_id]
		var port_remaining_cargo: Array = _array(port_craft_row.get("cargoIds", []))
		var port_mode := str(action.get("postLandingMode", "combat"))
		for port_unit_id: String in cargo_units:
			var port_unit: Dictionary = _unit_ref(port_units, port_unit_id)
			port_unit["hex"] = target
			port_unit["location"] = "hex"
			port_unit.erase("carriedBy")
			port_unit["mode"] = port_mode
			port_unit["altPerformed"] = false
			port_unit["postLandingMovement"] = 0.0
			port_unit["postLandingFreeFuel"] = false
			port_unit["navalMovedPhase"] = _phase_key(state, side)
			port_remaining_cargo.erase(port_unit_id)
			port_units[port_unit_id] = port_unit
			port_touched[port_unit_id] = true
			var port_spent: Dictionary = _dict(port_work.get("spent", {})).duplicate(true)
			port_spent[port_unit_id] = maxf(_spent_value(state, port_unit_id, port_unit),
				float(port_unit.get("allowance", 0.0)))
			port_work["spent"] = port_spent
		var port_patch_keys: Array = ["portLedgers", "spent"]
		if sp_unload > 0.0:
			port_craft_row["sp"] = maxf(0.0, float(port_craft_row.get("sp", 0.0)) - sp_unload)
			var port_dumps: Dictionary = _dict(port_work.get("dumps", {})).duplicate(true)
			var dump_key := ""
			for raw_key: Variant in port_dumps.keys():
				var candidate: Variant = port_dumps[raw_key]
				if candidate is Dictionary and str((candidate as Dictionary).get("side", "")) == side \
						and str((candidate as Dictionary).get("hex", "")) == target:
					dump_key = str(raw_key)
					break
			if dump_key == "":
				dump_key = "port:%s:%s" % [side, target]
			var dump_row: Dictionary = _dict(port_dumps.get(dump_key, {
				"side": side, "hex": target, "tokens": 0,
			})).duplicate(true)
			dump_row["tokens"] = float(dump_row.get("tokens", 0.0)) + sp_unload * 4.0
			port_dumps[dump_key] = dump_row
			port_work["dumps"] = port_dumps
			port_patch_keys.append("dumps")
		port_craft_row["cargoIds"] = port_remaining_cargo
		port_units[craft_id] = port_craft_row
		port_work["units"] = port_units
		var port_patch := Support.patch_from_work(state, port_work, port_touched, port_patch_keys)
		var unloaded_label: Array = cargo_units.duplicate()
		if sp_unload > 0.0:
			unloaded_label.append("%sSP" % str(sp_unload))
		port_patch.logs = ["港口登陆 %s：%s（%s）" % [target, ", ".join(unloaded_label), str(cost)]]
		return Result.success({"patch": port_patch, "report": {
			"method": "port", "altPerformed": false, "units": cargo_units,
			"sp": sp_unload, "cost": cost, "capacityT": check.get("capacityT", 0.0),
			"postLandingMovementFactor": Amphibious.post_landing_movement_factor({"altPerformed": false}),
			"postLandingFreeFuel": Amphibious.post_landing_free_fuel({"altPerformed": false}),
		}})
	var defended := _has_enemy_combat_unit(state, target, side, context)
	var ended: bool = _is_spent(state, craft) \
		or float(_remaining_ma(state, craft)) <= 0.0 \
		or str(craft.get("navalEndedMovementPhase", "")) == _phase_key(state, side) \
		or action.get("endMovement", true) != false \
		or action.get("stop", false) == true \
		or action.get("craftEndedMovement", false) == true
	var verdict := Amphibious.can_amphibious_land({
		"phase": phase, "coastalHex": bool(facts.get("coastal", false)), "defended": defended,
		"cargoKind": "unit", "craftEndedMovement": ended,
		"postLandingMode": str(action.get("postLandingMode", "combat")),
	})
	if not bool(verdict.get("ok", false)):
		return Verdict.to_result(verdict)
	if not Amphibious.landing_requires_alt({"viaFriendlyPortCapacity": false}):
		return Result.failure("naval:amphibious", "当前登陆方式不需 ALT")
	var groups := maxi(1, int(ceil(total_re / 3.0)))
	var dice_count := int(Amphibious.alt_dice_count({"landingHexes": 1, "groupsPerHex": groups}))
	var rank: Variant = context.get("altTerrainRank", action.get("altTerrainRank", Callable()))
	var rank_callable: Callable = rank if rank is Callable else Callable()
	var terrain_verdict := Amphibious.alt_terrain(_array(facts.get("terrains", [])), rank_callable)
	if not bool(terrain_verdict.get("ok", false)):
		return Verdict.to_result(terrain_verdict)
	var table: Variant = context.get("altTable", action.get("altTable", Callable()))
	var table_callable: Callable = table if table is Callable else Callable()
	if not table_callable.is_valid():
		var no_table := Amphibious.resolve_alt({"roll": 2, "modifiers": 0})
		if not bool(no_table.get("ok", false)):
			return Verdict.to_result(no_table)
	var work := _work_of(state)
	var dice := _alt_dice(work, action, dice_count)
	if dice.is_empty():
		return Result.failure("naval:amphibious", "ALT 掷骰数量无效")
	var modifiers := int(action.get("modifiers", context.get("altModifiers", 0)))
	var results: Array = []
	var all_ok := true
	for group_index: int in range(groups):
		var roll_total := 0
		for die_index: int in range(2):
			var at := group_index * 2 + die_index
			if at < dice.size():
				roll_total += int(dice[at])
		var resolved := Amphibious.resolve_alt({
			"roll": roll_total, "modifiers": modifiers,
			"table": table_callable,
		})
		if resolved.get("ok") == false:
			return Verdict.to_result(resolved)
		var result: Variant = resolved.get("result", null)
		var group_ok := true
		if result is bool:
			group_ok = result
		elif result is Dictionary:
			if (result as Dictionary).has("ok"):
				group_ok = bool((result as Dictionary).get("ok", false))
			elif (result as Dictionary).has("success"):
				group_ok = bool((result as Dictionary).get("success", false))
		all_ok = all_ok and group_ok
		results.append({"roll": roll_total, "adjusted": int(resolved.get("adjusted", roll_total)),
			"ok": group_ok, "result": result})
	var alt_performed := all_ok
	var factor := Amphibious.post_landing_movement_factor({"altPerformed": alt_performed})
	var free_fuel := Amphibious.post_landing_free_fuel({"altPerformed": alt_performed})
	var report := {
		"method": "alt", "altPerformed": alt_performed, "dice": dice, "groups": groups,
		"terrain": terrain_verdict.get("terrain", ""), "results": results,
		"postLandingMovementFactor": factor, "postLandingFreeFuel": free_fuel,
		"units": cargo_units,
	}
	if not alt_performed:
		var patch_failed := Support.patch_from_work(state, work, {}, ["rng"])
		patch_failed.logs = ["ALT 未通过 %s：%s" % [target, str(dice)]]
		return Result.success({"patch": patch_failed, "report": report})
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var touched := {craft_id: true}
	var craft_row: Dictionary = units[craft_id]
	var remaining_cargo: Array = _array(craft_row.get("cargoIds", []))
	var post_mode := str(action.get("postLandingMode", "combat"))
	for unit_id: String in cargo_units:
		var unit: Dictionary = _unit_ref(units, unit_id)
		unit["hex"] = target
		unit["location"] = "hex"
		unit.erase("carriedBy")
		unit["mode"] = post_mode
		unit["altPerformed"] = true
		unit["postLandingMovement"] = factor
		unit["postLandingFreeFuel"] = free_fuel
		unit["navalMovedPhase"] = _phase_key(state, side)
		remaining_cargo.erase(unit_id)
		units[unit_id] = unit
		touched[unit_id] = true
		var allowance := float(unit.get("allowance", 0.0))
		var spent: Dictionary = _dict(work.get("spent", {})).duplicate(true)
		spent[unit_id] = maxf(_spent_value(state, unit_id, unit), allowance * (1.0 - factor))
		work["spent"] = spent
	craft_row["cargoIds"] = remaining_cargo
	craft_row["navalEndedMovementPhase"] = _phase_key(state, side)
	units[craft_id] = craft_row
	work["units"] = units
	report["units"] = cargo_units
	var patch := Support.patch_from_work(state, work, touched, ["rng", "spent"])
	patch.logs = ["ALT 登陆 %s：%s（%s）" % [target, ", ".join(cargo_units), str(dice)]]
	return Result.success({"patch": patch, "report": report})


## 滩头突击（18.6）：战斗阶段 ≤3RE、战斗模式；失败摧毁攻方与登陆艇，成功可保留进击资格；
## 防御方在掷骰前改选 ALT 时防御者全灭、攻方推进且无登陆后移动。
static func plan_beach_assault(context: Dictionary, action: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var target := _action_hex(action, context, "")
	if target == "":
		return Result.failure("naval:beach-assault", "没有指定滩头突击目标格")
	var raw_attackers: Variant = action.get("attackerIds", action.get("ids", []))
	var attacker_ids: Array = raw_attackers if raw_attackers is Array else []
	if attacker_ids.is_empty():
		return Result.failure("naval:beach-assault", "没有攻击单位")
	var attacker_facts: Array = []
	var craft_ids: Array = []
	for raw_id: Variant in attacker_ids:
		var unit_id := str(raw_id)
		var unit := Support.unit_by_id(state, unit_id)
		if unit.is_empty() or str(unit.get("side", "")) != side:
			return Result.failure("naval:beach-assault", "攻击单位不存在或不属于本方")
		var carried := str(unit.get("carriedBy", ""))
		if carried != "":
			var carrier := Support.unit_by_id(state, carried)
			if carrier.is_empty() or _kind_of(carrier) not in LANDING_KINDS \
					or str(carrier.get("hex", "")) != target:
				return Result.failure("naval:beach-assault", "搭乘登陆艇的攻击单位必须随艇位于目标格")
			if not craft_ids.has(carried):
				craft_ids.append(carried)
		elif str(unit.get("hex", "")) != target:
			return Result.failure("naval:beach-assault", "攻击单位必须在目标格或目标格登陆艇上")
		attacker_facts.append({
			"id": unit_id, "hex": target, "mode": str(unit.get("mode", "")),
			"re": _unit_re(unit), "combat": _is_combat_unit(context, unit),
		})
	var assault_verdict := BeachAssault.can_beach_assault({
		"phase": str(state.get("phase", "")), "attackers": attacker_facts,
	})
	if not bool(assault_verdict.get("ok", false)):
		return Verdict.to_result(assault_verdict)
	var defender_alt: bool = action.get("defenderAlt", false) == true
	if defender_alt:
		var alt_verdict := BeachAssault.can_defender_choose_alt({
			"phase": str(state.get("phase", "")),
			"beforeDice": action.get("beforeDice", false) == true,
			"beforeUnitDisplay": action.get("beforeUnitDisplay", false) == true,
			"beforeSupplyPayment": action.get("beforeSupplyPayment", false) == true,
		})
		if not bool(alt_verdict.get("ok", false)):
			return Verdict.to_result(alt_verdict)
		var alt_outcome := BeachAssault.defender_alt_outcome()
		var def_work := _work_of(state)
		var def_units: Dictionary = _dict(def_work.get("units", {})).duplicate(true)
		var def_dead: Array = _array(def_work.get("deadPile", [])).duplicate(true)
		var def_touched := {}
		var defenders_destroyed: Array = []
		for raw_id: Variant in def_units.keys():
			var defender_id := str(raw_id)
			var defender: Variant = def_units[raw_id]
			if defender is Dictionary and str((defender as Dictionary).get("side", "")) == PhaseOrder.other_side(side) \
					and str((defender as Dictionary).get("hex", "")) == target \
					and _is_ground_unit(context, defender):
				defenders_destroyed.append(defender_id)
				def_dead.append((defender as Dictionary).duplicate(true))
				def_units.erase(raw_id)
				def_touched[defender_id] = true
		_land_attackers(def_units, attacker_ids, target, def_touched,
			float(action.get("remainingMa", 0.0)), _phase_key(state, side))
		def_work["units"] = def_units
		def_work["deadPile"] = def_dead
		var def_patch := Support.patch_from_work(state, def_work, def_touched, ["deadPile"])
		def_patch.logs = ["滩头突击改按 ALT（18.6b）%s：守军 %s 被摧毁" % [target, ", ".join(defenders_destroyed)]]
		return Result.success({"patch": def_patch, "report": {
			"path": "defender-alt", "outcome": alt_outcome,
			"defendersDestroyed": defenders_destroyed, "attackersAdvanced": attacker_ids,
		}})
	var sp_ctx := _craft_supply_context(context, state, target, action)
	var supply_verdict := BeachAssault.beach_assault_supply_allowed(sp_ctx)
	if not bool(supply_verdict.get("ok", false)):
		return Verdict.to_result(supply_verdict)
	var terrain := BeachAssault.beach_assault_terrain({
		"defenderChoice": str(action.get("defenderChoice", "virtual")),
		"inHexTerrainFactor": float(action.get("inHexTerrainFactor", 1.0)),
	})
	var attacker_option := BeachAssault.beach_assault_attacker_option()
	var cleared: bool = action.get("defendersCleared", false) == true
	var bombed_alt := {}
	if bool(action.get("allDefendersBombed", false)):
		bombed_alt = BeachAssault.all_defenders_bombed_alt()
		cleared = true
	var outcome := BeachAssault.beach_assault_outcome({"defendersCleared": cleared})
	var work := _work_of(state)
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var dead: Array = _array(work.get("deadPile", [])).duplicate(true)
	var touched := {}
	var report := {
		"path": "assault", "cleared": cleared, "outcome": outcome,
		"terrain": terrain, "attackerOption": attacker_option,
		"supplyAvailable": int(supply_verdict.get("spAvailable", 0)),
		"countsForStacking": LandingCraft.landing_craft_counts_for_stacking(),
		"bombedAlt": bombed_alt,
	}
	if not cleared:
		var destroyed: Array = []
		for raw_id: Variant in attacker_ids:
			var attacker_id := str(raw_id)
			if units.has(attacker_id) and units[attacker_id] is Dictionary:
				destroyed.append(attacker_id)
				dead.append((units[attacker_id] as Dictionary).duplicate(true))
				units.erase(attacker_id)
				touched[attacker_id] = true
		for craft_id: Variant in craft_ids:
			var cid := str(craft_id)
			if units.has(cid) and units[cid] is Dictionary:
				dead.append((units[cid] as Dictionary).duplicate(true))
				for cargo_id: Variant in _array((units[cid] as Dictionary).get("cargoIds", [])):
					var cargo_key := str(cargo_id)
					if units.has(cargo_key) and units[cargo_key] is Dictionary:
						dead.append((units[cargo_key] as Dictionary).duplicate(true))
						units.erase(cargo_key)
						touched[cargo_key] = true
				units.erase(cid)
				touched[cid] = true
		report["destroyed"] = destroyed
		work["units"] = units
		work["deadPile"] = dead
		var fail_patch := Support.patch_from_work(state, work, touched, ["deadPile"])
		fail_patch.logs = ["滩头突击失败 %s：攻方与登陆艇全灭" % target]
		return Result.success({"patch": fail_patch, "report": report})
	_land_attackers(units, attacker_ids, target, touched,
		float(action.get("remainingMa", 0.0)), _phase_key(state, side))
	for raw_id: Variant in attacker_ids:
		var landed_id := str(raw_id)
		if units.has(landed_id) and units[landed_id] is Dictionary:
			(units[landed_id] as Dictionary)["exploitEligible"] = bool(outcome.get("attackersMayKeepExploit", false))
	work["units"] = units
	report["mayCombineWithLandedUnits"] = bool(outcome.get("mayCombineWithLandedUnits", false))
	var patch := Support.patch_from_work(state, work, touched, [])
	patch.logs = ["滩头突击成功 %s：%s 占据目标格" % [target, ", ".join(attacker_ids)]]
	return Result.success({"patch": patch, "report": report})


## 登陆艇装载（18.4c）：港口格、货物未移动、容量与 DUKW 运输点限制。
static func plan_landing_craft_load(context: Dictionary, action: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var craft_id := str(action.get("craftId", action.get("unitId", "")))
	var craft := Support.unit_by_id(state, craft_id)
	if craft.is_empty() or str(craft.get("side", "")) != side:
		return Result.failure("naval:landing-load", "登陆艇不存在或不属于本方")
	if _kind_of(craft) not in LANDING_KINDS and not _dukw_transport_point(craft):
		return Result.failure("naval:landing-load", "该单位不是登陆艇")
	var hex := str(craft.get("hex", ""))
	var port := _port_at(context, hex)
	if port.is_empty():
		return Result.failure("naval:landing-load", "只能在港口格装载（18.4c）")
	var cargo_id := str(action.get("cargoId", action.get("unitId", "")))
	var amount := float(action.get("amount", action.get("sp", 0.0)))
	var cargo_kind := str(action.get("cargoKind", "unit"))
	var cargo_t := 0.0
	var cargo_form_allowed: bool = action.get("cargoFormAllowed", true) != false
	var cargo_item := {}
	if cargo_kind == "sp":
		if amount <= 0.0:
			return Result.failure("naval:landing-load", "SP 装载数量无效")
		cargo_t = amount
		cargo_item = {"kind": "sp", "amount": amount}
	else:
		var cargo := Support.unit_by_id(state, cargo_id)
		if cargo.is_empty() or str(cargo.get("side", "")) != side:
			return Result.failure("naval:landing-load", "装载单位不存在或不属于本方")
		if str(cargo.get("carriedBy", "")) != "":
			return Result.failure("naval:landing-load", "该单位已装载")
		if str(cargo.get("hex", "")) != hex:
			return Result.failure("naval:landing-load", "装载单位必须在登陆艇所在港口格")
		if _is_moved(state, cargo):
			return Result.failure("naval:landing-load", "货物装载前不能移动过（18.4c）")
		if Support.is_transport_point(context, cargo):
			cargo_kind = "transportPoint"
			cargo_t = float(cargo.get("transportPoints", 0))
			cargo_item = {"kind": "transportPoint", "size": cargo_t}
		else:
			cargo_item = _cargo_item(context, cargo)
			cargo_t = Sealift.sealift_cost([cargo_item])
		if cargo_t <= 0.0:
			return Result.failure("naval:landing-load", "货物当量无效")
	var remaining_capacity := _landing_craft_capacity_left(state, context, craft)
	var craft_facts: Dictionary = craft.duplicate(true)
	craft_facts["points"] = remaining_capacity
	var verdict := LandingCraft.can_load_landing_craft({
		"craft": craft_facts, "inPortHex": true,
		"cargoMoved": cargo_kind != "sp" and _is_moved(state, Support.unit_by_id(state, cargo_id)),
		"cargoKind": cargo_kind, "cargoFormAllowed": cargo_form_allowed, "cargoT": cargo_t,
	})
	if not bool(verdict.get("ok", false)):
		return Verdict.to_result(verdict)
	var ratios: Array = action.get("ratios", Ports.PORT_CAPACITY_RATIO)
	var single_combat := false
	if cargo_kind == "unit" and cargo_id != "":
		single_combat = _is_combat_unit(context, Support.unit_by_id(state, cargo_id))
	var capacity_check := _port_capacity_check(context, side, hex, port,
		"sealift", "load", cargo_t, single_combat, false, ratios, action)
	if not bool(capacity_check.get("ok", false)):
		return capacity_check.get("result")
	var work := _work_of(state)
	var ledgers: Dictionary = _dict(work.get("portLedgers", {})).duplicate(true)
	ledgers[_ledger_key(state, hex)] = capacity_check.get("ledger", {})
	work["portLedgers"] = ledgers
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var craft_row: Dictionary = units[craft_id]
	var touched := {craft_id: true}
	var remaining := remaining_capacity - cargo_t
	var patch_keys: Array = ["portLedgers"]
	var sp_dump_id := ""
	var sp_tokens_spent := 0
	if cargo_kind == "sp":
		var tokens_exact := amount * 4.0
		if absf(tokens_exact - roundf(tokens_exact)) > 0.0001:
			return Result.failure("naval:landing-load", "SP 装载须按 1/4 SP（1T）整数倍")
		var needed_tokens := int(roundf(tokens_exact))
		var dumps: Dictionary = _dict(work.get("dumps", {})).duplicate(true)
		sp_dump_id = _pick_sp_dump(dumps, side, hex,
			str(action.get("dumpId", action.get("sourceDumpId", ""))), needed_tokens)
		if sp_dump_id == "":
			return Result.failure("naval:landing-load", "登陆艇装载 SP 需要同格可用补给堆（4T=1SP）")
		var dump_row: Dictionary = (dumps[sp_dump_id] as Dictionary).duplicate(true)
		dump_row["tokens"] = float(dump_row.get("tokens", 0.0)) - float(needed_tokens)
		dumps[sp_dump_id] = dump_row
		work["dumps"] = dumps
		sp_tokens_spent = needed_tokens
		patch_keys.append("dumps")
		craft_row["sp"] = float(craft_row.get("sp", 0.0)) + amount
	else:
		var cargo_ids: Array = _array(craft_row.get("cargoIds", [])).duplicate()
		cargo_ids.append(cargo_id)
		craft_row["cargoIds"] = cargo_ids
		var cargo_row: Dictionary = units[cargo_id]
		cargo_row["carriedBy"] = craft_id
		cargo_row["location"] = "craft"
		cargo_row["hex"] = ""
		units[cargo_id] = cargo_row
		touched[cargo_id] = true
	units[craft_id] = craft_row
	work["units"] = units
	var patch := Support.patch_from_work(state, work, touched, patch_keys)
	patch.logs = ["登陆艇 %s 装载 %s（%s）" % [craft_id,
		cargo_id if cargo_kind != "sp" else str(amount), str(cargo_t)]]
	return Result.success({"patch": patch, "report": {
		"craftId": craft_id, "cargoId": cargo_id, "cargoKind": cargo_kind,
		"cargoT": cargo_t, "remainingCapacity": maxf(0.0, remaining),
		"dumpId": sp_dump_id, "tokensSpent": sp_tokens_spent,
	}})


## DUKW 形态切换（18.4e）：转运输点需 ALT 并结束移动、剩余 MA×3；转回 MA÷3。
static func plan_landing_craft_form(context: Dictionary, action: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var craft_id := str(action.get("craftId", action.get("unitId", "")))
	var craft := Support.unit_by_id(state, craft_id)
	if craft.is_empty() or str(craft.get("side", "")) != side:
		return Result.failure("naval:landing-form", "登陆艇不存在或不属于本方")
	if _ship_kind(craft) != "dukw":
		return Result.failure("naval:landing-form", "只有 DUKW 可以切换形态")
	var to := str(action.get("to", "transportPoint"))
	if not to in ["transportPoint", "landingCraft"]:
		return Result.failure("naval:landing-form", "未知 DUKW 形态：%s" % to)
	var current_form := "transportPoint" if _dukw_transport_point(craft) else "landingCraft"
	if to == current_form:
		return Result.failure("naval:landing-form", "DUKW 已处于该形态")
	var remaining := maxf(0.0, _remaining_ma(state, craft))
	var switched := LandingCraft.dukw_form_switch({"remainingMa": remaining, "to": to})
	if switched.has("blank"):
		return Verdict.to_result(NavalBlanks.blank_verdict(str(switched.get("blank", "")), "18.4e"))
	if switched.get("requiresAlt", false) == true and action.get("altPassed", false) != true:
		return Result.failure("naval:landing-form", "DUKW 转运输点必须投 ALT（18.4e）")
	var next_ma := float(switched.get("remainingMa", remaining))
	var work := _work_of(state)
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var craft_row: Dictionary = units[craft_id]
	var ends: bool = switched.get("endsMovement", false) == true
	var printed_ma := float(LandingCraft.dukw_form_printed_ma(to))
	var spent_after := clampf(printed_ma - next_ma, 0.0, printed_ma)
	craft_row["transportForm"] = to
	craft_row["allowance"] = printed_ma
	craft_row["formSwitchedFrom"] = str(craft.get("transportForm", "landingCraft"))
	if ends:
		craft_row["navalEndedMovementPhase"] = _phase_key(state, side)
	units[craft_id] = craft_row
	work["units"] = units
	var spent: Dictionary = _dict(work.get("spent", {})).duplicate(true)
	spent[craft_id] = spent_after
	work["spent"] = spent
	var patch := Support.patch_from_work(state, work, {craft_id: true}, ["spent"])
	patch.logs = ["DUKW %s 切换为 %s，剩余 MA %s" % [craft_id, to, str(next_ma)]]
	return Result.success({"patch": patch, "report": {
		"craftId": craft_id, "to": to, "requiresAlt": bool(switched.get("requiresAlt", false)),
		"endsMovement": ends, "remainingMa": next_ma, "spent": spent_after,
		"allowance": printed_ma,
	}})


## LST 转港口（18.4f）：沿海/河口格、同格无另一港口、须已完成 ALT。
static func plan_lst_to_port(context: Dictionary, action: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var craft_id := str(action.get("craftId", action.get("unitId", "")))
	var craft := Support.unit_by_id(state, craft_id)
	if craft.is_empty() or str(craft.get("side", "")) != side:
		return Result.failure("naval:lst-port", "LST 不存在或不属于本方")
	if _kind_of(craft) != "lst":
		return Result.failure("naval:lst-port", "只有 LST 可以转换为港口")
	if action.get("altPassed", false) != true:
		return Result.failure("naval:lst-port", "LST 转港口须先完成 ALT（18.4f）")
	var hex := str(craft.get("hex", ""))
	if hex == "":
		return Result.failure("naval:lst-port", "LST 不在图内格")
	var facts := _sea_facts(context, hex)
	var terrain := "other"
	if bool(facts.get("coastal", false)):
		terrain = "coastal"
	elif bool(facts.get("riverMouth", false)):
		terrain = "riverMouth"
	var another := not _port_at(context, hex).is_empty()
	var verdict := LandingCraft.can_convert_lst_to_port({
		"kind": "lst", "terrain": terrain, "anotherPortInHex": another,
	})
	if not bool(verdict.get("ok", false)):
		return Verdict.to_result(verdict)
	var profile := LandingCraft.lst_port_profile()
	var next_port := {
		"hex": hex, "control": side, "hits": 0,
		"printedCapacitySp": int(profile.get("printedCapacitySp", 1)),
		"isSupplySource": bool(profile.get("isSupplySource", true)),
		"bombardable": bool(profile.get("bombardable", false)),
		"destroyOnEnemyEntry": bool(profile.get("destroyOnEnemyEntry", true)),
		"movable": bool(profile.get("movable", false)),
		"convertibleBack": bool(profile.get("convertibleBack", false)),
		"activeInDeploymentPhase": bool(profile.get("activeInDeploymentPhase", false)),
		"lstPort": true, "sourceCraft": craft_id,
	}
	var work := _work_of(state)
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var touched := {craft_id: true}
	var craft_row: Dictionary = units.get(craft_id, {})
	for raw_id: Variant in _array(craft_row.get("cargoIds", [])):
		var cargo_id := str(raw_id)
		if units.has(cargo_id) and units[cargo_id] is Dictionary:
			var cargo_row: Dictionary = units[cargo_id]
			cargo_row.erase("carriedBy")
			cargo_row["location"] = "hex"
			cargo_row["hex"] = hex
			units[cargo_id] = cargo_row
			touched[cargo_id] = true
	units.erase(craft_id)
	work["units"] = units
	var ports := _ports_work(work)
	ports[hex] = next_port
	work["ports"] = ports
	var patch := Support.patch_from_work(state, work, touched, ["ports"])
	patch.logs = ["LST %s 在 %s 转为 1SP 港口" % [craft_id, hex]]
	return Result.success({"patch": patch, "report": {
		"hex": hex, "craftId": craft_id, "profile": profile,
		"capacityT": Ports.port_capacity_t(next_port, Ports.PORT_CAPACITY_RATIO),
	}})


## 登陆艇拆分（18.4d）：按点数拆出另一枚登陆艇（同格同型）。
static func plan_landing_craft_split(context: Dictionary, action: Dictionary) -> Dictionary:
	if not LandingCraft.can_split_points():
		return Result.failure("naval:landing-split", "当前登陆艇不可拆分")
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var craft_id := str(action.get("craftId", action.get("unitId", "")))
	var craft := Support.unit_by_id(state, craft_id)
	if craft.is_empty() or str(craft.get("side", "")) != side:
		return Result.failure("naval:landing-split", "登陆艇不存在或不属于本方")
	if _kind_of(craft) not in LANDING_KINDS:
		return Result.failure("naval:landing-split", "该单位不是登陆艇")
	var points := int(craft.get("points", 0))
	var take := int(action.get("take", action.get("points", 0)))
	if take <= 0 or take >= points:
		return Result.failure("naval:landing-split", "拆出点数必须在 1 与原点数-1 之间")
	var split := LandingCraft.split_points(points, take)
	var kept_points := int(split.get("kept", 0))
	var loaded_points := float(craft.get("points", 0)) - _landing_craft_capacity_left(state, context, craft)
	if float(kept_points) + 0.0001 < loaded_points:
		return Result.failure("naval:landing-split", "拆分后保留艇容量 %d 不足以承载现有货物 %s" % [
			kept_points, str(loaded_points)])
	var new_id := str(action.get("newId", Support.next_id(context, "craft")))
	if new_id == "" or Support.unit_by_id(state, new_id) != {}:
		return Result.failure("naval:landing-split", "拆出单位编号无效或已存在")
	var work := _work_of(state)
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var craft_row: Dictionary = units[craft_id]
	craft_row["points"] = kept_points
	var new_craft: Dictionary = craft_row.duplicate(true)
	new_craft["id"] = new_id
	new_craft["points"] = int(split.get("taken", 0))
	new_craft["cargoIds"] = []
	new_craft["sp"] = 0.0
	units[craft_id] = craft_row
	units[new_id] = new_craft
	work["units"] = units
	var spent: Dictionary = _dict(work.get("spent", {})).duplicate(true)
	if spent.has(craft_id):
		spent[new_id] = spent[craft_id]
		work["spent"] = spent
	var patch := Support.patch_from_work(state, work, {craft_id: true, new_id: true}, ["spent"])
	patch.logs = ["登陆艇 %s 拆出 %s（%d 点）" % [craft_id, new_id, take]]
	return Result.success({"patch": patch, "report": {
		"craftId": craft_id, "newId": new_id, "kept": int(split.get("kept", 0)),
		"taken": int(split.get("taken", 0)),
	}})


## 登陆艇合并（18.4d）：同格同型登陆艇点数合并，保留主体并移除其他。
static func plan_landing_craft_merge(context: Dictionary, action: Dictionary) -> Dictionary:
	if not LandingCraft.can_merge_points():
		return Result.failure("naval:landing-merge", "当前登陆艇不可合并")
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var craft_id := str(action.get("craftId", action.get("unitId", "")))
	var craft := Support.unit_by_id(state, craft_id)
	if craft.is_empty() or str(craft.get("side", "")) != side:
		return Result.failure("naval:landing-merge", "登陆艇不存在或不属于本方")
	if _kind_of(craft) not in LANDING_KINDS:
		return Result.failure("naval:landing-merge", "该单位不是登陆艇")
	var raw_merge: Variant = action.get("mergeIds", action.get("ids", []))
	var merge_ids: Array = raw_merge if raw_merge is Array else []
	if merge_ids.is_empty():
		return Result.failure("naval:landing-merge", "没有选择要合并的登陆艇")
	var parts: Array = [int(craft.get("points", 0))]
	var work := _work_of(state)
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var cargo_ids: Array = _array(craft.get("cargoIds", [])).duplicate()
	var sp := float(craft.get("sp", 0.0))
	var touched := {craft_id: true}
	var seen_merge: Dictionary = {}
	for raw_id: Variant in merge_ids:
		var other_id := str(raw_id)
		if other_id == "" or other_id == craft_id:
			return Result.failure("naval:landing-merge", "不能与自身合并")
		if seen_merge.has(other_id):
			return Result.failure("naval:landing-merge", "不能重复合并同一登陆艇")
		seen_merge[other_id] = true
		var other := Support.unit_by_id(state, other_id)
		if other.is_empty() or str(other.get("side", "")) != side:
			return Result.failure("naval:landing-merge", "被合并登陆艇不存在或不属于本方")
		if _kind_of(other) not in LANDING_KINDS or _kind_of(other) != _kind_of(craft) \
				or str(other.get("hex", "")) != str(craft.get("hex", "")):
			return Result.failure("naval:landing-merge", "只能合并同格同型登陆艇")
		parts.append(int(other.get("points", 0)))
		for raw_cargo: Variant in _array(other.get("cargoIds", [])):
			var cargo_id := str(raw_cargo)
			if not cargo_ids.has(cargo_id):
				cargo_ids.append(cargo_id)
			var cargo_row: Dictionary = _unit_ref(units, cargo_id)
			if not cargo_row.is_empty() and str(cargo_row.get("carriedBy", "")) == other_id:
				cargo_row["carriedBy"] = craft_id
				units[cargo_id] = cargo_row
				touched[cargo_id] = true
		sp += float(other.get("sp", 0.0))
		units.erase(other_id)
		touched[other_id] = true
	var merged := LandingCraft.merge_points(parts)
	var craft_row: Dictionary = units[craft_id]
	craft_row["points"] = merged
	craft_row["cargoIds"] = cargo_ids
	craft_row["sp"] = sp
	units[craft_id] = craft_row
	work["units"] = units
	var patch := Support.patch_from_work(state, work, touched, [])
	patch.logs = ["登陆艇合并到 %s：%d 点" % [craft_id, merged]]
	return Result.success({"patch": patch, "report": {
		"craftId": craft_id, "mergedPoints": merged, "parts": parts,
	}})


## 登陆艇损失（18.3d-B）：每次命中减 1 点，LST 转减点登陆艇，同格其他登陆艇同时 DG。
static func plan_landing_craft_loss(context: Dictionary, action: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var craft_id := str(action.get("craftId", action.get("unitId", "")))
	var craft := Support.unit_by_id(state, craft_id)
	if craft.is_empty():
		return Result.failure("naval:landing-loss", "登陆艇不存在")
	if _kind_of(craft) not in LANDING_KINDS:
		return Result.failure("naval:landing-loss", "该单位不是登陆艇")
	var hits := int(action.get("hits", 1))
	if hits <= 0:
		return Result.failure("naval:landing-loss", "命中次数必须大于 0")
	var work := _work_of(state)
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var dead: Array = _array(work.get("deadPile", [])).duplicate(true)
	var touched := {}
	var converted := {}
	var report := _apply_landing_craft_hit_in_units(units, craft_id, hits,
		converted, touched, dead)
	report["craftId"] = craft_id
	report["hits"] = hits
	work["units"] = units
	work["deadPile"] = dead
	var patch := Support.patch_from_work(state, work, touched, ["deadPile"])
	patch.logs = ["登陆艇 %s 损失 %d 点%s" % [craft_id, hits,
		"（摧毁）" if bool(report.get("destroyed", false)) else ""]]
	return Result.success({"patch": patch, "report": report})


## 舰船/登陆艇移动（18.1e/18.4b）：逐格邻接、地形、堆叠与阶段移动力预算。
static func plan_naval_move(context: Dictionary, action: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var phase := str(state.get("phase", ""))
	var unit_id := str(action.get("unitId", ""))
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or str(unit.get("side", "")) != side:
		return Result.failure("naval:move", "海军单位不存在或不属于本方")
	var kind := _kind_of(unit)
	if kind == "":
		return Result.failure("naval:move", "该单位不是舰船或登陆艇")
	if str(unit.get("navalEndedMovementPhase", "")) == _phase_key(state, side):
		return Result.failure("naval:move", "该单位本阶段已结束移动")
	if kind in LANDING_KINDS \
			and not LandingCraft.landing_craft_move_phases().has(phase):
		return Result.failure("naval:move", "登陆艇只在移动／反应／进击阶段移动（18.4b）")
	var phase_verdict := Ships.can_naval_move_in_phase({
		"phase": phase, "side": side, "actingSide": str(state.get("phasing", "")),
	})
	if not bool(phase_verdict.get("ok", false)):
		return Verdict.to_result(phase_verdict)
	var budget := LandingCraft.landing_craft_movement_budget(kind) if kind in LANDING_KINDS \
		else Ships.ship_movement_budget({
			"speedClass": str(unit.get("speedClass", "slow")),
			"damage": str(unit.get("damage", "none")),
			"multiShip": unit.get("multiShip", false) == true,
		})
	## 专规可对特型单位给出印刷航速（如海军运输视同登陆艇但航速 20 格）。
	if float(unit.get("navalSpeed", 0.0)) > 0.0:
		budget = int(round(float(unit.get("navalSpeed", 0.0))))
	if budget <= 0:
		return Result.failure("naval:move", "该舰船已沉没或没有移动力")
	var raw_path: Variant = action.get("path", action.get("hexes", []))
	var path: Array = raw_path if raw_path is Array else []
	if path.is_empty():
		var target := _action_hex(action, context, "")
		if target != "":
			path = [target]
	if path.is_empty():
		return Result.failure("naval:move", "没有移动路径")
	var start := str(unit.get("hex", ""))
	var step_cost := float(Ships.ship_step_cost())
	var spent_before := _spent_value(state, unit_id, unit)
	var total_cost := 0.0
	var current := start
	for raw_hex: Variant in path:
		var dest := Support.normalize_hex(context, str(raw_hex))
		if dest == "":
			return Result.failure("naval:move", "路径包含空六角格")
		if dest != current and not Support.neighbors_of(context, current).has(dest):
			return Result.failure("naval:move", "路径必须逐格相邻：%s → %s" % [current, dest])
		var facts := _sea_facts(context, dest)
		var terrain_verdict := Ships.ship_terrain_allowed({
			"kind": kind, "isAllSeaHex": bool(facts.get("allSea", false)),
			"isCoastalHex": bool(facts.get("coastal", false)),
			"isRiverMouthAdjacent": bool(facts.get("riverMouthAdjacent", false)),
		})
		if not bool(terrain_verdict.get("ok", false)):
			return Verdict.to_result(terrain_verdict)
		var enemy_side := PhaseOrder.other_side(side)
		var stacking := Ships.ship_stacking_verdict({
			"enemyShips": _has_enemy_ship(state, dest, enemy_side),
			"enemyCombatUnits": _has_enemy_combat_unit(state, dest, side, context),
		})
		if not bool(stacking.get("ok", false)):
			return Verdict.to_result(stacking)
		if dest != current:
			total_cost += step_cost
		current = dest
	if spent_before + total_cost > float(budget) + 0.0001:
		return Result.failure("naval:move", "超过本阶段舰船移动力 %d 格（18.1f）" % budget)
	var work := _work_of(state)
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var row: Dictionary = units[unit_id]
	var end_move: bool = action.get("endMovement", false) == true or action.get("stop", false) == true
	row["hex"] = current
	row["navalMovedPhase"] = _phase_key(state, side)
	if end_move:
		row["navalEndedMovementPhase"] = _phase_key(state, side)
	units[unit_id] = row
	work["units"] = units
	var spent: Dictionary = _dict(work.get("spent", {})).duplicate(true)
	spent[unit_id] = spent_before + total_cost
	work["spent"] = spent
	var patch := Support.patch_from_work(state, work, {unit_id: true}, ["spent"])
	patch.logs = ["%s 移动 %s → %s（%s 格）" % [unit_id, start, current, str(total_cost)]]
	return Result.success({"patch": patch, "report": {
		"unitId": unit_id, "from": start, "hex": current,
		"cost": total_cost, "budget": budget, "spent": spent_before + total_cost,
		"endedMovement": end_move,
	}})


## 海军伤害（18.3d）：舰船两次命中沉没并带 DG；DG 二次转命中；登陆艇按点数损失。
static func plan_naval_damage(context: Dictionary, action: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var unit_id := str(action.get("unitId", ""))
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty():
		return Result.failure("naval:damage", "海军单位不存在")
	var kind := _kind_of(unit)
	if kind == "":
		return Result.failure("naval:damage", "该单位不是舰船或登陆艇")
	var mode := str(action.get("mode", "hit"))
	var hits := int(action.get("hits", 1))
	if hits <= 0:
		return Result.failure("naval:damage", "命中次数必须大于 0")
	if mode == "dg":
		if kind in LANDING_KINDS:
			return _landing_craft_dg(state, unit_id, unit)
		return _ship_dg(state, unit_id, unit)
	if mode != "hit":
		return Result.failure("naval:damage", "未知伤害方式：%s" % mode)
	if kind in LANDING_KINDS:
		if hits == 1:
			return _landing_craft_hit_single(state, unit_id, unit)
		return plan_landing_craft_loss(context, {"craftId": unit_id, "hits": hits})
	var work := _work_of(state)
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var touched := {unit_id: true}
	var current: Dictionary = unit.duplicate(true)
	var sunk := false
	for _index: int in range(hits):
		var settled := Ships.ship_after_hit(current)
		current = settled.get("ship", current)
		if bool(settled.get("sunk", false)) or str(current.get("damage", "")) == "sunk":
			sunk = true
			break
	if not sunk:
		current["repairable"] = Ships.ship_repairable()
		units[unit_id] = current
	else:
		var dead: Array = _array(work.get("deadPile", [])).duplicate(true)
		dead.append(current.duplicate(true))
		work["deadPile"] = dead
		units.erase(unit_id)
		# 沉没时带走搭载的载货标记，避免悬空引用。
		for raw_id: Variant in _array(current.get("cargoIds", [])):
			var cargo_id := str(raw_id)
			if units.has(cargo_id) and units[cargo_id] is Dictionary:
				var cargo_row: Dictionary = units[cargo_id]
				cargo_row["pendingCargoLoss"] = true
				cargo_row.erase("carriedBy")
				units[cargo_id] = cargo_row
				touched[cargo_id] = true
	work["units"] = units
	var keys: Array = ["deadPile"] if sunk else []
	var patch := Support.patch_from_work(state, work, touched, keys)
	patch.logs = ["舰船 %s 命中 %d 次：%s" % [unit_id, hits,
		"沉没" if sunk else str(current.get("damage", ""))]]
	return Result.success({"patch": patch, "report": {
		"unitId": unit_id, "mode": "hit", "hits": hits, "sunk": sunk,
		"damage": str(current.get("damage", "none")), "dg": bool(current.get("dg", false)),
		"repairable": bool(current.get("repairable", false)),
	}})


## 舰船 DG 清理（18.1d）：仅拥有者在清理阶段清除 DG。
static func plan_naval_cleanup(context: Dictionary, _side: String) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var phase := str(state.get("phase", ""))
	if phase == PhaseNames.CLEANUP and str(state.get("phasing", "")) != "" \
			and str(state.get("phasing", "")) != side:
		return Result.failure("naval:cleanup", "只有当前阶段方才清理 DG")
	if phase != PhaseNames.CLEANUP:
		return Result.failure("naval:cleanup", "舰船 DG 只在清理阶段清除（18.1d）")
	var units: Dictionary = _dict(state.get("units", {}))
	var cleared: Array = []
	for raw_id: Variant in units.keys():
		var unit_id := str(raw_id)
		var unit: Variant = units[raw_id]
		if not (unit is Dictionary) or str((unit as Dictionary).get("side", "")) != side:
			continue
		if _ship_kind(unit as Dictionary) == "" and _kind_of(unit as Dictionary) not in LANDING_KINDS:
			continue
		if Ships.clear_ship_dg_in_cleanup({"phase": phase, "dg": (unit as Dictionary).get("dg", false) == true}):
			cleared.append(unit_id)
	if cleared.is_empty():
		var patch_empty := Support.patch_from_work(state, state, {}, [])
		return Result.success({"patch": patch_empty, "report": {"cleared": []}})
	var work := _work_of(state)
	var work_units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var touched := {}
	for raw_id: Variant in cleared:
		var unit_id := str(raw_id)
		if not work_units.has(unit_id) or not (work_units[unit_id] is Dictionary):
			continue
		var row: Dictionary = work_units[unit_id]
		row["dg"] = false
		work_units[unit_id] = row
		touched[unit_id] = true
	work["units"] = work_units
	var patch := Support.patch_from_work(state, work, touched, [])
	patch.logs = ["清理舰船 DG：%s" % ", ".join(cleared)]
	return Result.success({"patch": patch, "report": {"cleared": cleared}})


## 海军轰炸（18.3/10.0e）：阶段与每回合次数、目标限制、对地减损结果落盘。
static func plan_naval_bombard(context: Dictionary, action: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var phase := str(state.get("phase", ""))
	var unit_id := str(action.get("unitId", action.get("sourceId", "")))
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or str(unit.get("side", "")) != side:
		return Result.failure("naval:bombard", "轰炸单位不存在或不属于本方")
	var target := _action_hex(action, context, "")
	if target == "":
		return Result.failure("naval:bombard", "没有指定轰炸目标格")
	var target_kind := str(action.get("targetKind", "groundUnit"))
	if not target_kind in ["groundUnit", "facility", "ship"]:
		return Result.failure("naval:bombard", "未知目标类型：%s" % target_kind)
	if phase == PhaseNames.REACTION and side == str(state.get("phasing", "")):
		return Result.failure("naval:bombard", "反应阶段只能由非阶段方轰炸")
	if phase == PhaseNames.EXPLOITATION and str(state.get("phasing", "")) != "" \
			and side != str(state.get("phasing", "")):
		return Result.failure("naval:bombard", "进击阶段只能由阶段方轰炸")
	var source := "ship"
	if _is_coastal_artillery(unit):
		source = "coastalArtillery"
	elif _ship_kind(unit) not in ["ship", "carrier"]:
		return Result.failure("naval:bombard", "只有舰船、航母、飞机或岸防火炮可以执行海军轰炸（18.3c/18.3g）")
	var facility_kind := str(action.get("facilityKind", "port"))
	var key := _phase_key(state, side)
	var turn := str(state.get("turn", ""))
	var used_phase: bool = str(unit.get("navalBarragedPhase", "")) == key
	var verdict := NavalCombat.can_naval_bombard({
		"usedBarrageThisPhase": used_phase, "phase": phase, "source": source,
		"target": target_kind,
		"usedGroundBarrageThisTurn": str(unit.get("navalGroundBarrageTurn", "")) == turn and turn != "",
		"usedAgainstShipsThisPhase": str(unit.get("navalAntiShipPhase", "")) == key,
	})
	if not bool(verdict.get("ok", false)):
		return Verdict.to_result(verdict)
	var work := _work_of(state)
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var touched := {unit_id: true}
	var report := {
		"unitId": unit_id, "target": target, "targetKind": target_kind,
		"source": source, "phase": phase, "blank": str(verdict.get("blank", "")),
	}
	if source == "coastalArtillery" and target_kind != "ship":
		var preview_kind := "combat-units"
		if target_kind == "facility":
			preview_kind = "airbase" if facility_kind == "airbase" else \
				("trainbusting" if facility_kind in ["train", "trainbusting"] else "port")
		var preview := BarrageActions.preview(context, [unit_id], target, {
			"targetKind": preview_kind,
		})
		if not preview.ok:
			return preview
		var supply_cost := int(preview.value.get("cost", 0))
		var source_choice := str(action.get("supplySourceId", ""))
		var paid := BarrageActions.pay_work(context, work, supply_cost, target, unit_id,
			source_choice, touched, [unit_id])
		if not paid.ok:
			return paid
		report["payment"] = {"source": str(paid.value), "cost": supply_cost}
	if target_kind == "ship":
		var target_ship_id := str(action.get("targetUnitId", ""))
		var target_ship := _find_enemy_ship(state, target, PhaseOrder.other_side(side), target_ship_id)
		if target_ship.is_empty():
			return Result.failure("naval:bombard", "目标格没有敌方舰船")
		var target_id := str(target_ship.get("id", ""))
		var ship_target_verdict := NavalCombat.can_target_ship_this_phase({
			"targetedThisPhase": str(target_ship.get("targetedBombardPhase", "")) == key,
		})
		if not bool(ship_target_verdict.get("ok", false)):
			return Verdict.to_result(ship_target_verdict)
		var rule := NavalCombat.anti_ship_target_rule({"kind": _ship_kind(target_ship)})
		var attack_facts: Variant = action.get("attackers", [])
		var attackers: Array = attack_facts if attack_facts is Array else []
		var strength := NavalCombat.anti_ship_volley_strength(attackers,
			float(target_ship.get("protection", 1.0)))
		var target_is_coastal: bool = str(target_ship.get("kind", "")) == "coastalArtillery" \
			or target_ship.get("coastalArtillery", false) == true
		var coastal := {}
		if target_is_coastal:
			coastal = NavalCombat.resolve_ship_bombard_vs_coastal_artillery({
				"stepLoss": int(action.get("stepLoss", 0)), "dg": action.get("dg", false) == true,
			})
		report["targetRule"] = rule
		report["volleyStrength"] = strength
		report["coastalArtillery"] = coastal
		if target_is_coastal and bool(coastal.get("destroyed", false)):
			var target_units: Dictionary = _dict(work.get("units", {})).duplicate(true)
			if target_units.has(target_id) and target_units[target_id] is Dictionary:
				var dead: Array = _array(work.get("deadPile", [])).duplicate(true)
				dead.append((target_units[target_id] as Dictionary).duplicate(true))
				target_units.erase(target_id)
				work["deadPile"] = dead
				work["units"] = target_units
				units = target_units
				touched[target_id] = true
		elif not target_is_coastal:
			var hit_count := int(action.get("antiShipHits", action.get("stepLoss", 0)))
			if hit_count > 0:
				_apply_naval_hit_in_work(work, target_id, hit_count, touched)
				units = _dict(work.get("units", {}))
			if action.get("dg", false) == true and units.has(target_id):
				_apply_ship_dg_in_work(work, target_id, touched)
				units = _dict(work.get("units", {}))
		var target_row := _unit_ref(units, target_id)
		if not target_row.is_empty():
			target_row["targetedBombardPhase"] = key
			units[target_id] = target_row
			touched[target_id] = true
		var source_row: Dictionary = units[unit_id]
		source_row["navalBarragedPhase"] = key
		if source == "coastalArtillery":
			source_row["navalAntiShipPhase"] = key
		units[unit_id] = source_row
		work["units"] = units
		var patch_ship := Support.patch_from_work(state, work, touched, ["deadPile"])
		patch_ship.logs = ["%s 对舰轰炸 %s" % [unit_id, target_id]]
		return Result.success({"patch": patch_ship, "report": report})
	var code := str(action.get("resultCode", ""))
	var dice: Array = []
	if code == "":
		var table: Variant = context.get("navalBarrageTable", context.get("barrageTable", {}))
		var grid: Array = _array(_dict(table).get("grid", []))
		if grid.is_empty():
			return Result.failure("naval:bombard", "缺少轰炸表，无法确定结果码")
		if action.get("dice", null) is Array:
			dice = _array(action.get("dice", []))
		else:
			var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 2)
			if not rolled.ok:
				return Result.failure("naval:bombard", "无法掷骰")
			work["rng"] = rolled.value.get("rng", work.get("rng", {}))
			dice = _array(_dict(_dict(rolled.value).get("value", {})).get("faces", []))
		if dice.size() < 2:
			return Result.failure("naval:bombard", "轰炸骰数量无效")
		var row_index := int(dice[0]) + int(dice[1]) - 2
		var column := int(action.get("column", 0))
		if row_index < 0 or row_index >= grid.size() \
				or column < 0 or column >= _array(grid[row_index]).size():
			return Result.failure("naval:bombard", "轰炸表缺少对应列结果")
		code = str(_array(grid[row_index])[column])
	report["dice"] = dice
	report["originalCode"] = code
	if target_kind == "groundUnit":
		var converted := NavalCombat.naval_ground_barrage_result(code, target_kind)
		var final_code := str(converted.get("code", code))
		report["converted"] = bool(converted.get("converted", false))
		report["code"] = final_code
		if not _has_enemy_combat_unit(state, target, side, context):
			return Result.failure("naval:bombard", "目标格没有敌方地面战斗单位")
		var applied := BarrageActions.apply_code_to_work(work, final_code, target,
			PhaseOrder.other_side(side), "artillery", int(action.get("hedgehogLevel", 0)),
			action.get("hasSpotter", context.get("navalBombardHasSpotter", true)) != false, touched)
		if not applied.ok:
			return applied
		report["applied"] = applied.value
		units = _dict(work.get("units", {})).duplicate(true)
		touched[unit_id] = true
	else:
		var converted_facility := NavalCombat.naval_ground_barrage_result(code, target_kind)
		var facility_code := str(converted_facility.get("code", code))
		report["code"] = facility_code
		var applied_facility := _apply_naval_facility_to_work(work, state, context, facility_code,
			target, facility_kind, side, touched)
		report["applied"] = applied_facility
		if not bool(applied_facility.get("applied", false)) and applied_facility.has("reason"):
			return Result.failure("naval:bombard", str(applied_facility.reason))
		units = _dict(work.get("units", {})).duplicate(true)
		touched[unit_id] = true
	var source_unit: Dictionary = _unit_ref(units, unit_id)
	source_unit["navalBarragedPhase"] = key
	if source == "ship":
		if target_kind in ["groundUnit", "facility"]:
			source_unit["navalGroundBarrageTurn"] = turn
	else:
		if target_kind == "ship":
			source_unit["navalAntiShipPhase"] = key
		else:
			source_unit["navalGroundBarrageTurn"] = turn
	touched[unit_id] = true
	units[unit_id] = source_unit
	work["units"] = units
	var barraged: Dictionary = _dict(work.get("barraged", {})).duplicate(true)
	barraged[BarrageActions.hex_key(state, target)] = true
	work["barraged"] = barraged
	var patch := Support.patch_from_work(state, work, touched,
		["rng", "deadPile", "barraged", "ports", "portDamage", "airBases", "markers"])
	patch.logs = ["%s 对地轰炸 %s：%s" % [unit_id, target, str(report.get("code", code))]]
	return Result.success({"patch": patch, "report": report})


## 港口降容/修理（19.0c/19.0d）：降容需未移动的 1RE+ 战斗单位或工兵；修理需工兵与 1SP。
static func plan_port_work(context: Dictionary, hex_input: String, operation: String,
		action: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var hex := Support.normalize_hex(context, hex_input)
	var port := _port_at(context, hex)
	if port.is_empty():
		return Result.failure("naval:port-work", "该格没有港口")
	var turn := str(state.get("turn", ""))
	var phase := str(state.get("phase", ""))
	var unit_id := str(action.get("unitId", ""))
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or str(unit.get("side", "")) != side:
		return Result.failure("naval:port-work", "执行单位必须属于本方")
	var unit_hex := Support.normalize_hex(context, str(unit.get("hex", "")))
	var definition := Support.definition_of(context, unit)
	var engineer := _engineer_capable(context, unit, definition)
	if unit_hex != hex:
		if not engineer:
			return Result.failure("naval:port-work", "非工程兵执行港口作业须位于港口格")
		if HedgehogActions.walking_distance(context, unit_hex, hex) < 0.0:
			return Result.failure("naval:port-work", "工程兵须位于港口两格步行 MP 内（13.8d）")
	if _is_moved(state, unit):
		return Result.failure("naval:port-work", "执行港口作业的单位本阶段不能移动（13.8d）")
	var work := _work_of(state)
	var ports: Dictionary = _dict(work.get("ports", {})).duplicate(true)
	var next_port: Dictionary = port.duplicate(true)
	var ratios: Array = action.get("ratios", Ports.PORT_CAPACITY_RATIO)
	if operation == "reduce":
		var reduced := str(port.get("reducedTurn", "")) == turn and turn != ""
		var verdict := Ports.can_reduce_port({
			"phase": phase, "reducedThisTurn": reduced,
			"unit": {"moved": _is_moved(state, unit), "engineer": engineer,
				"re": _unit_re(unit), "mode": str(unit.get("mode", ""))},
		})
		if not bool(verdict.get("ok", false)):
			return Verdict.to_result(verdict)
		next_port = Ports.port_after_hits(port, 1)
		next_port["reducedTurn"] = turn
		ports[hex] = next_port
		work["ports"] = ports
		var patch := Support.patch_from_work(state, work, {}, ["ports"])
		patch.logs = ["港口 %s 降容：命中 %d/%d" % [hex, int(next_port.get("hits", 0)),
			Ports.port_max_hits()]]
		return Result.success({"patch": patch, "report": {
			"hex": hex, "operation": "reduce", "hits": int(next_port.get("hits", 0)),
			"capacityT": Ports.port_capacity_t(next_port, ratios),
			"capacitySp": Ports.port_capacity_sp(next_port, ratios),
		}})
	if operation != "repair":
		return Result.failure("naval:port-work", "未知港口作业：%s" % operation)
	if int(port.get("hits", 0)) <= 0:
		return Result.failure("naval:port-work", "港口无损伤可修理")
	var repaired := str(port.get("repairedTurn", "")) == turn and turn != ""
	var dump_id := str(action.get("dumpId", ""))
	var dumps: Dictionary = _dict(work.get("dumps", {})).duplicate(true)
	var dump: Variant = dumps.get(dump_id, {})
	var cost_t := float(port.get("repairCostT", 4.0))
	if cost_t <= 0.0:
		cost_t = 4.0
	var tokens_available := float((dump as Dictionary).get("tokens", 0.0)) if dump is Dictionary else 0.0
	if dump_id == "" or not (dump is Dictionary) \
			or str((dump as Dictionary).get("side", "")) != side \
			or tokens_available < cost_t:
		return Result.failure("naval:port-work", "修理港口需要 %sT 可用补给堆（指定可用补给堆）" % Ports._trim_number(cost_t))
	var sp_available := int(floor(tokens_available / 4.0))
	var repair_verdict := Ports.can_repair_port({
		"phase": phase, "engineer": engineer, "repairedThisTurn": repaired,
		"spAvailable": sp_available, "costT": cost_t, "tokensAvailable": tokens_available,
	})
	if not bool(repair_verdict.get("ok", false)):
		return Verdict.to_result(repair_verdict)
	var repaired_port := Ports.port_after_repair(port, {"spCost": 1, "costT": cost_t})
	next_port = repaired_port.get("port", port)
	next_port["repairedTurn"] = turn
	ports[hex] = next_port
	work["ports"] = ports
	var dump_row: Dictionary = dump
	dump_row["tokens"] = maxf(0.0, tokens_available - cost_t)
	dumps[dump_id] = dump_row
	work["dumps"] = dumps
	var patch := Support.patch_from_work(state, work, {}, ["ports", "dumps"])
	patch.logs = ["工兵 %s 修理港口 %s：耗 %sT" % [unit_id, hex, Ports._trim_number(cost_t)]]
	return Result.success({"patch": patch, "report": {
		"hex": hex, "operation": "repair", "hits": int(next_port.get("hits", 0)),
		"spSpent": int(repaired_port.get("spSpent", 1)),
		"tokensSpent": float(repaired_port.get("tokensSpent", cost_t)),
		"capacityT": Ports.port_capacity_t(next_port, ratios),
		"capacitySp": Ports.port_capacity_sp(next_port, ratios),
	}})


## 港口命中（19.0b/18.4f）：LST 港口不可被轰炸；命中累计至上限 4。
static func plan_port_hit(context: Dictionary, hex_input: String, hits: int) -> Dictionary:
	var state := Support.state_of(context)
	var hex := Support.normalize_hex(context, hex_input)
	var port := _port_at(context, hex)
	if port.is_empty():
		return Result.failure("naval:port-hit", "该格没有港口")
	if not Ports.port_is_bombardable(port):
		return Result.failure("naval:port-hit", "LST 港口不可被轰炸（18.4f）")
	if hits < 1:
		return Result.failure("naval:port-hit", "命中次数必须为正")
	var next_port := Ports.port_after_hits(port, hits)
	var work := _work_of(state)
	var ports: Dictionary = _dict(work.get("ports", {})).duplicate(true)
	ports[hex] = next_port
	work["ports"] = ports
	var patch := Support.patch_from_work(state, work, {}, ["ports"])
	patch.logs = ["港口 %s 命中 %+d：%d/%d" % [hex, hits, int(next_port.get("hits", 0)),
		Ports.port_max_hits()]]
	return Result.success({"patch": patch, "report": {
		"hex": hex, "hitsBefore": int(port.get("hits", 0)),
		"hitsAfter": int(next_port.get("hits", 0)),
		"capacityT": Ports.port_capacity_t(next_port, Ports.PORT_CAPACITY_RATIO),
	}})


## 港口夺取（9.14h/19.0e）：只改控制方并保留原值；LST 港口被敌方进入即毁。
static func plan_port_capture(context: Dictionary, hex_input: String, control: String) -> Dictionary:
	var state := Support.state_of(context)
	var hex := Support.normalize_hex(context, hex_input)
	var port := _port_at(context, hex)
	if port.is_empty():
		return Result.failure("naval:port-capture", "该格没有港口")
	if control == "":
		return Result.failure("naval:port-capture", "缺少新控制方")
	var work := _work_of(state)
	var ports: Dictionary = _dict(work.get("ports", {})).duplicate(true)
	var old_control := str(port.get("control", ""))
	var report := {"hex": hex, "oldControl": old_control, "control": control}
	var blank := ""
	var patch_keys: Array = ["ports"]
	if old_control != control and Ports.lst_port_destroyed_on_enemy_entry(port):
		ports.erase(hex)
		report["destroyed"] = true
	else:
		var captured := Ports.port_after_capture(port, control)
		var next_port: Dictionary = captured.get("port", port)
		blank = str(captured.get("blank", ""))
		ports[hex] = next_port
		report["destroyed"] = false
		report["blank"] = blank
		report["capacityT"] = Ports.port_capacity_t(next_port, Ports.PORT_CAPACITY_RATIO)
	work["ports"] = ports
	var patch := Support.patch_from_work(state, work, {}, patch_keys)
	patch.logs = ["港口 %s 控制权 %s → %s%s" % [hex, old_control, control,
		"（LST 港口被毁）" if bool(report.get("destroyed", false)) else ""]]
	report["supplySources"] = supply_source_hexes(work, context, control, ports)
	return Result.success({"patch": patch, "report": report})


## 19.0e：健康（≥1SP）且未被 ZOC 关闭的港口补给源格列表。
static func supply_source_hexes(state: Dictionary, context: Dictionary, side: String,
		ports_override: Dictionary = {}) -> Array:
	var ports_map: Dictionary = ports_override if not ports_override.is_empty() \
		else _dict(state.get("ports", {}))
	var ports: Array = []
	for raw_hex: Variant in ports_map.keys():
		var port: Variant = ports_map[raw_hex]
		if not (port is Dictionary):
			continue
		var row: Dictionary = (port as Dictionary).duplicate(true)
		if str(row.get("hex", "")) == "":
			row["hex"] = str(raw_hex)
		if row.has("control") and str(row.get("control", "")) != "" and str(row.get("control", "")) != side:
			continue
		ports.append(row)
	var enemy_zoc_at: Callable = func(port: Dictionary) -> bool:
		return _enemy_zoc(context, str(port.get("hex", "")), side, port)
	var negated_at: Callable = func(port: Dictionary) -> bool:
		return _zoc_negated(context, str(port.get("hex", "")), side, port)
	return Ports.port_supply_source_hexes(ports, {
		"ratios": Ports.PORT_CAPACITY_RATIO,
		"enemyZocAt": enemy_zoc_at, "negatedAt": negated_at,
	})


## ---------- 内部辅助 ----------

static func _engineer_capable(context: Dictionary, unit: Dictionary, definition: Dictionary) -> bool:
	if bool(unit.get("engineer", false)) or bool(definition.get("engineer", false)):
		return true
	if Support.noncombat_kind(context, unit) == "engineer" or str(unit.get("kind", "")) == "engineer":
		return true
	for source: Variant in [unit, definition]:
		if not (source is Dictionary):
			continue
		for key: String in ["ability", "abilities"]:
			var values: Variant = (source as Dictionary).get(key, [])
			if values is Array and ((values as Array).has("engineer")
					or (values as Array).has("engineering")
					or (values as Array).has("engineering_when_combat")):
				return true
	return false


static func _work_of(state: Dictionary) -> Dictionary:
	return state.duplicate(true)


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []


static func _unit_ref(units: Dictionary, unit_id: String) -> Dictionary:
	var row: Variant = units.get(unit_id, {})
	return row if row is Dictionary else {}


static func _phase_key(state: Dictionary, side: String) -> String:
	return "%s|%s|%s" % [str(state.get("turn", "")), str(state.get("phase", "")), side]


static func _ledger_key(state: Dictionary, hex: String) -> String:
	return "%s|%s|%s" % [str(state.get("turn", "")), str(state.get("phase", "")), hex]


static func _ship_kind(unit: Dictionary) -> String:
	var explicit := str(unit.get("navalKind", ""))
	if explicit in NAVAL_KINDS:
		return explicit
	var kind := str(unit.get("kind", ""))
	if kind in NAVAL_KINDS:
		return kind
	if kind == "naval" and unit.get("navalKind", "") == "":
		return "ship"
	return ""


static func _dukw_transport_point(unit: Dictionary) -> bool:
	return str(unit.get("kind", "")) == "dukw" \
		and str(unit.get("transportForm", "")) == "transportPoint"


static func _is_coastal_artillery(unit: Dictionary) -> bool:
	return str(unit.get("navalKind", "")) == "coastalArtillery" \
		or str(unit.get("kind", "")) == "coastalArtillery" \
		or unit.get("coastalArtillery", false) == true


static func _kind_of(unit: Dictionary) -> String:
	if _dukw_transport_point(unit):
		return ""
	var kind := _ship_kind(unit)
	if kind != "":
		return kind
	if unit.get("transportForm", "") == "landingCraft":
		return "landingCraft"
	return ""


static func _unit_re(unit: Dictionary) -> float:
	var direct := float(unit.get("re", 0.0))
	if direct > 0.0:
		return direct
	var printed_re := float(unit.get("printedRe", 0.0))
	if printed_re <= 0.0:
		return 0.0
	var printed_steps := maxi(1, int(unit.get("printedSteps", 1)))
	var steps := int(unit.get("steps", printed_steps))
	var lost := int(unit.get("stepsLost", 0))
	if steps <= 0 and lost > 0:
		steps = maxi(0, printed_steps - lost)
	if unit.has("stepsLost") and not unit.has("steps"):
		steps = maxi(0, printed_steps - lost)
	return printed_re * float(steps) / float(printed_steps)


static func _cargo_item(context: Dictionary, unit: Dictionary) -> Dictionary:
	if Support.is_transport_point(context, unit):
		return {"kind": "transportPoint", "id": str(unit.get("id", "")),
			"size": float(unit.get("transportPoints", 0))}
	var definition := Support.definition_of(context, unit)
	var mobility := str(unit.get("mobility", definition.get("mobility", "leg")))
	var move_ma := float(unit.get("allowance", definition.get("ma", 0.0)))
	return {"kind": "unit", "id": str(unit.get("id", "")), "re": _unit_re(unit),
		"mobility": mobility, "moveMa": move_ma}


static func _spent_value(state: Dictionary, unit_id: String, unit: Dictionary) -> float:
	var raw: Variant = _dict(state.get("spent", {})).get(unit_id, 0.0)
	if raw is bool:
		return float(unit.get("allowance", 0.0)) if bool(raw) else 0.0
	if raw is float or raw is int:
		return float(raw)
	return 0.0


static func _is_spent(state: Dictionary, unit: Dictionary) -> bool:
	var unit_id := str(unit.get("id", ""))
	var raw: Variant = _dict(state.get("spent", {})).get(unit_id, 0.0)
	if raw is bool:
		return bool(raw)
	var spent := _spent_value(state, unit_id, unit)
	return spent >= float(unit.get("allowance", 0.0)) and float(unit.get("allowance", 0.0)) > 0.0


static func _is_moved(state: Dictionary, unit: Dictionary) -> bool:
	if unit.is_empty():
		return false
	var side := str(unit.get("side", state.get("phasing", "")))
	return str(unit.get("navalMovedPhase", "")) == _phase_key(state, side) or _is_spent(state, unit)


static func _pick_sp_dump(dumps: Dictionary, side: String, hex: String,
		requested_id: String, needed_tokens: int) -> String:
	var candidates: Array = []
	if requested_id != "":
		candidates = [requested_id]
	else:
		for raw_key: Variant in dumps.keys():
			candidates.append(str(raw_key))
	for raw_id: Variant in candidates:
		var dump_id := str(raw_id)
		var raw: Variant = dumps.get(dump_id, null)
		if not (raw is Dictionary):
			continue
		var row: Dictionary = raw
		if side != "" and str(row.get("side", "")) != side:
			continue
		if hex != "" and str(row.get("hex", "")) != hex:
			continue
		if float(row.get("tokens", 0.0)) < float(needed_tokens):
			continue
		return dump_id
	return ""


static func _remaining_ma(state: Dictionary, unit: Dictionary) -> float:
	return float(unit.get("allowance", 0.0)) - _spent_value(state, str(unit.get("id", "")), unit)


static func _action_hex(action: Dictionary, context: Dictionary, fallback := "") -> String:
	var raw := str(action.get("hex", action.get("target", action.get("location", fallback))))
	if raw == "":
		return ""
	return Support.normalize_hex(context, raw)


static func _port_at(context: Dictionary, hex: String) -> Dictionary:
	var state := Support.state_of(context)
	var ports: Variant = state.get("ports", {})
	if ports is Dictionary and (ports as Dictionary).get(hex) is Dictionary:
		var row: Dictionary = (ports as Dictionary)[hex]
		var copy: Dictionary = row.duplicate(true)
		if str(copy.get("hex", "")) == "":
			copy["hex"] = hex
		return copy
	var callback: Variant = context.get("portAt", null)
	if callback is Callable and (callback as Callable).is_valid():
		var value: Variant = (callback as Callable).call(hex)
		if value is Dictionary and not (value as Dictionary).is_empty():
			var copy_cb: Dictionary = (value as Dictionary).duplicate(true)
			if str(copy_cb.get("hex", "")) == "":
				copy_cb["hex"] = hex
			return copy_cb
	return {}


static func _ports_work(work: Dictionary) -> Dictionary:
	var ports: Variant = work.get("ports", {})
	if ports is Dictionary:
		return ports
	ports = {}
	work["ports"] = ports
	return ports


static func _port_friendly(port: Dictionary, side: String) -> bool:
	if port.has("friendly"):
		return port.get("friendly", false) == true
	var control := str(port.get("control", port.get("side", "")))
	return control != "" and control == side


static func _enemy_zoc(context: Dictionary, hex: String, side: String,
		port: Dictionary = {}) -> bool:
	if port.has("enemyZoc"):
		return port.get("enemyZoc", false) == true
	var callback: Variant = context.get("enemyZocAt", context.get("portEnemyZocAt", null))
	if callback is Callable and (callback as Callable).is_valid():
		return bool((callback as Callable).call(hex, side))
	return false


static func _zoc_negated(context: Dictionary, hex: String, side: String,
		port: Dictionary = {}) -> bool:
	if port.has("zocNegatedByFriendly"):
		return port.get("zocNegatedByFriendly", false) == true
	var callback: Variant = context.get("zocNegatedAt", null)
	if callback is Callable and (callback as Callable).is_valid():
		return bool((callback as Callable).call(hex, side))
	return false


static func _sea_cap(context: Dictionary, side: String) -> float:
	var raw: Variant = context.get("seaCap", Support.state_of(context).get("seaCap", 0.0))
	if raw is Dictionary:
		return float((raw as Dictionary).get(side, 0.0))
	return float(raw)


static func _sealift_port_facts(_port: Dictionary, _cost: float, capacity_t: float) -> Dictionary:
	## 调用前已通过友方港口与 ZOC/容量校验；这里只回填 can_sealift 需要的已核实事实。
	return {
		"friendly": true,
		"enemyZoc": false,
		"capacityT": capacity_t,
	}


## 校验港口容量与阶段台账；success 返回 {ok:true, capacityT, singleUnitException, ledger}，
## 失败返回 {ok:false, result: Result.failure("naval:..." )}。
static func _port_capacity_check(context: Dictionary, _side: String, hex: String, port: Dictionary,
		action_name: String, direction: String, cargo_t: float, single_combat: bool,
		sealift_direction: bool, ratios: Array, action: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var phase := str(state.get("phase", ""))
	var enemy_zoc := _enemy_zoc(context, hex, _side, port)
	var negated := _zoc_negated(context, hex, _side, port)
	var shutdown := Ports.port_shutdown({"enemyZoc": enemy_zoc})
	var capacity_t := Ports.port_capacity_for_action({
		"port": port, "enemyZoc": enemy_zoc, "zocNegatedByFriendly": negated,
		"action": action_name, "ratios": ratios,
	})
	if capacity_t <= 0.0:
		var stopped := Verdict.reject("19.0a", "港口停运或容量为零")
		return {"ok": false, "result": Verdict.to_result(stopped), "capacityT": capacity_t}
	var ledgers: Dictionary = _dict(state.get("portLedgers", {}))
	var ledger_key := _ledger_key(state, hex)
	var ledger: Dictionary = ledgers.get(ledger_key, Ports.empty_port_ledger())
	if not (ledger is Dictionary):
		ledger = Ports.empty_port_ledger()
	## 抵消后的 ZOC 对港口补给不关闭，但海运仍按 port_capacity_for_action 结果归零。
	var can_use_verdict := Ports.can_use_port_capacity({
		"port": port, "ledger": ledger, "cargoT": cargo_t,
		"direction": direction, "action": action_name,
		"enemyZoc": false if (negated and not sealift_direction and not shutdown) else enemy_zoc,
		"cargoIsSingleCombatUnit": single_combat, "ratios": ratios,
	})
	if not bool(can_use_verdict.get("ok", false)):
		return {"ok": false, "result": Verdict.to_result(can_use_verdict),
			"capacityT": capacity_t}
	var next_ledger := Ports.port_ledger_after_usage(ledger, {
		"direction": direction, "cargoT": cargo_t,
		"singleUnitException": can_use_verdict.get("singleUnitException", false) == true,
	})
	return {"ok": true, "capacityT": capacity_t,
		"singleUnitException": can_use_verdict.get("singleUnitException", false) == true,
		"ledger": next_ledger}


static func _sea_facts(context: Dictionary, hex: String) -> Dictionary:
	var facts: Dictionary = {}
	var callback: Variant = context.get("seaFactsAt", null)
	if callback is Callable and (callback as Callable).is_valid():
		var raw: Variant = (callback as Callable).call(hex)
		if raw is Dictionary:
			facts = (raw as Dictionary).duplicate(true)
	if facts.is_empty():
		var board := Support.board_of(context)
		var cells: Variant = board.get("cells", {})
		if cells is Dictionary and (cells as Dictionary).get(hex) is Dictionary:
			facts = (cells as Dictionary)[hex].duplicate(true)
	var terrain := str(facts.get("terrain", ""))
	var coastal_cb: Variant = context.get("coastalHexAt", null)
	var coastal := bool(facts.get("isCoastalHex", facts.get("coastal",
		terrain.to_lower() in ["coastal", "coast", "beach", "beachhead"])))
	if coastal_cb is Callable and (coastal_cb as Callable).is_valid():
		coastal = coastal or bool((coastal_cb as Callable).call(hex))
	var river_mouth := bool(facts.get("riverMouth", terrain.to_lower() in ["river mouth", "rivermouth"]))
	var river_adjacent := bool(facts.get("isRiverMouthAdjacent", facts.get("riverMouthAdjacent", false)))
	var all_sea := bool(facts.get("isAllSeaHex", facts.get("allSea",
		terrain.to_lower() in ["sea", "all sea", "allsea"])))
	var terrains: Array = []
	if facts.get("terrainsPresent") is Array:
		terrains = _array(facts.get("terrainsPresent", []))
	elif terrain != "":
		terrains = [terrain]
	return {"allSea": all_sea, "coastal": coastal, "riverMouth": river_mouth,
		"riverMouthAdjacent": river_adjacent, "terrains": terrains, "terrain": terrain}


static func _is_combat_unit(context: Dictionary, unit: Dictionary) -> bool:
	if unit.has("combat"):
		return bool(unit.get("combat", false))
	var definition := Support.definition_of(context, unit)
	if definition.has("combat"):
		return bool(definition.get("combat", false))
	if Support.noncombat_kind(context, unit) != "" or Support.is_transport_point(context, unit):
		return false
	return _kind_of(unit) == ""


static func _is_ground_unit(context: Dictionary, unit: Dictionary) -> bool:
	if _kind_of(unit) != "":
		return false
	var kind := str(unit.get("kind", unit.get("unitKind", "")))
	if kind == "aircraft" or kind == "plane" or unit.get("aircraft", false) == true:
		return false
	var definition := Support.definition_of(context, unit)
	var def_kind := str(definition.get("kind", definition.get("unitKind", "")))
	return def_kind != "aircraft" and def_kind != "plane"


static func _has_enemy_combat_unit(state: Dictionary, hex: String, side: String,
		context: Dictionary = {}) -> bool:
	var enemy := PhaseOrder.other_side(side)
	for unit: Dictionary in Support.units_at(state, hex):
		if str(unit.get("side", "")) == enemy and _is_combat_unit(context, unit):
			return true
	return false


static func _has_enemy_ship(state: Dictionary, hex: String, enemy_side: String) -> bool:
	for unit: Dictionary in Support.units_at(state, hex):
		if str(unit.get("side", "")) == enemy_side and _ship_kind(unit) != "":
			return true
		if str(unit.get("side", "")) == enemy_side and _kind_of(unit) in LANDING_KINDS:
			return true
	return false


static func _find_enemy_ship(state: Dictionary, hex: String, enemy_side: String,
		target_id: String) -> Dictionary:
	for unit: Dictionary in Support.units_at(state, hex):
		if str(unit.get("side", "")) != enemy_side:
			continue
		if target_id != "" and str(unit.get("id", "")) != target_id:
			continue
		if _ship_kind(unit) != "" or _kind_of(unit) in LANDING_KINDS:
			return unit
	return {}


static func _cargo_ids_for(state: Dictionary, craft: Dictionary, action: Dictionary) -> Array:
	var explicit: Variant = action.get("cargoIds", null)
	if explicit is Array and not (explicit as Array).is_empty():
		return _array(explicit)
	var explicit_unit := str(action.get("cargoId", ""))
	if explicit_unit != "":
		return [explicit_unit]
	var claimed: Array = []
	for raw_id: Variant in state.get("units", {}):
		var unit: Variant = state.units[raw_id]
		if unit is Dictionary and str((unit as Dictionary).get("carriedBy", "")) == str(craft.get("id", "")):
			claimed.append(str(raw_id))
	if claimed.is_empty():
		claimed = _array(craft.get("cargoIds", [])).duplicate()
	claimed.sort()
	return claimed


static func _craft_supply_context(context: Dictionary, state: Dictionary, target: String,
		action: Dictionary) -> Dictionary:
	var in_hex_sp := float(action.get("craftInHexSp", 0.0))
	var adjacent_sp := float(action.get("craftAdjacentSp", 0.0))
	var neighbors := Support.neighbors_of(context, target)
	for raw_id: Variant in state.get("units", {}):
		var unit: Variant = state.units[raw_id]
		if not (unit is Dictionary):
			continue
		var craft: Dictionary = unit
		if _kind_of(craft) not in LANDING_KINDS:
			continue
		var sp := float(craft.get("sp", craft.get("cargoSp", 0.0)))
		if sp <= 0.0:
			continue
		var hex := str(craft.get("hex", ""))
		if hex == target:
			in_hex_sp += sp
		elif neighbors.has(hex):
			adjacent_sp += sp
	return {"craftInHexSp": in_hex_sp, "craftAdjacentSp": adjacent_sp}


static func _land_attackers(units: Dictionary, attacker_ids: Array, target: String,
		touched: Dictionary, remaining_ma: float, moved_key: String) -> void:
	for raw_id: Variant in attacker_ids:
		var unit_id := str(raw_id)
		if not units.has(unit_id) or not (units[unit_id] is Dictionary):
			continue
		var row: Dictionary = units[unit_id]
		var carrier := str(row.get("carriedBy", ""))
		if carrier != "" and units.has(carrier) and units[carrier] is Dictionary:
			var craft_row: Dictionary = units[carrier]
			var cargo_ids: Array = _array(craft_row.get("cargoIds", [])).duplicate()
			cargo_ids.erase(unit_id)
			craft_row["cargoIds"] = cargo_ids
			units[carrier] = craft_row
			touched[carrier] = true
			row.erase("carriedBy")
		row["hex"] = target
		row["location"] = "hex"
		if moved_key != "":
			row["navalMovedPhase"] = moved_key
		row["postLandingMovement"] = 0.0
		if remaining_ma > 0.0:
			row["remainingMa"] = remaining_ma
		units[unit_id] = row
		touched[unit_id] = true


static func _alt_dice(work: Dictionary, action: Dictionary, count: int) -> Array:
	if count <= 0:
		return []
	if action.get("dice", null) is Array:
		var given := _array(action.get("dice", []))
		if given.size() != count * 2:
			return []
		var out: Array = []
		for raw: Variant in given:
			var value := int(raw)
			if value < 1 or value > 6:
				return []
			out.append(value)
		return out
	var rolled := Rng.roll_dice(_dict(work.get("rng", {})), count * 2)
	if not rolled.ok:
		return []
	work["rng"] = rolled.value.get("rng", work.get("rng", {}))
	var faces := _array(_dict(_dict(rolled.value).get("value", {})).get("faces", []))
	return faces if faces.size() == count * 2 else []


static func _landing_craft_capacity_left(state: Dictionary, context: Dictionary,
		craft: Dictionary) -> float:
	var total := float(craft.get("points", 0))
	var loaded := float(craft.get("sp", 0.0))
	for raw_id: Variant in _array(craft.get("cargoIds", [])):
		var unit := Support.unit_by_id(state, str(raw_id))
		if unit.is_empty():
			continue
		loaded += Sealift.sealift_cost([_cargo_item(context, unit)])
	return maxf(0.0, total - loaded)


static func _landing_craft_ids_in_hex(units: Dictionary, hex: String, side: String) -> Array:
	var ids: Array = []
	for raw_id: Variant in units.keys():
		if not (units[raw_id] is Dictionary):
			continue
		var row: Dictionary = units[raw_id]
		if str(row.get("hex", "")) != hex or str(row.get("side", "")) != side:
			continue
		if _kind_of(row) not in LANDING_KINDS:
			continue
		ids.append(str(raw_id))
	return ids


## 18.3d-B/C：命中减点并让同格登陆艇承受 DG；已有 DG 的登陆艇再受 DG 清标记并转一次命中。
static func _apply_landing_craft_hit_in_units(units: Dictionary, unit_id: String, hits: int,
		converted: Dictionary, touched: Dictionary, dead: Array) -> Dictionary:
	if not units.has(unit_id) or not (units[unit_id] is Dictionary):
		return {"craftId": unit_id, "mode": "hit", "hits": hits, "destroyed": false,
			"points": 0, "convertedFromLst": false, "dgAppliedTo": []}
	var craft: Dictionary = units[unit_id]
	var settled := LandingCraft.after_loss(craft, hits) if hits > 1 \
		else LandingCraft.landing_craft_after_hit(craft)
	var destroyed := bool(settled.get("destroyed", false))
	var next_craft: Dictionary = settled.get("craft", craft)
	var hex := str(craft.get("hex", ""))
	var side := str(craft.get("side", ""))
	var cargo_ids: Array = _array(craft.get("cargoIds", []))
	var report := {
		"craftId": unit_id, "mode": "hit", "hits": hits,
		"convertedFromLst": bool(settled.get("convertedFromLst", false)),
		"destroyed": destroyed, "points": int(next_craft.get("points", 0)),
	}
	if destroyed:
		var dead_row: Dictionary = next_craft.duplicate(true)
		dead_row["cargoIds"] = cargo_ids.duplicate()
		dead.append(dead_row)
		units.erase(unit_id)
		touched[unit_id] = true
		for raw_id: Variant in cargo_ids:
			var cargo_id := str(raw_id)
			if units.has(cargo_id) and units[cargo_id] is Dictionary:
				var cargo_row: Dictionary = units[cargo_id]
				cargo_row["pendingCargoLoss"] = true
				cargo_row.erase("carriedBy")
				units[cargo_id] = cargo_row
				touched[cargo_id] = true
		report["cargoPendingLoss"] = cargo_ids
	else:
		units[unit_id] = next_craft
		touched[unit_id] = true
	report["dgAppliedTo"] = _apply_dg_wave_to_landing_crafts(units, hex, side, converted,
		touched, dead)
	return report


static func _apply_dg_wave_to_landing_crafts(units: Dictionary, hex: String, side: String,
		converted: Dictionary, touched: Dictionary, dead: Array) -> Array:
	var ids: Array = []
	var candidates := _landing_craft_ids_in_hex(units, hex, side)
	for raw_id: Variant in candidates:
		var craft_id := str(raw_id)
		if not units.has(craft_id) or not (units[craft_id] is Dictionary):
			continue
		var row: Dictionary = units[craft_id]
		if converted.has(craft_id):
			## 同一次 DG 链中已处理过：只确保最终有 DG 标记，不再次触发“二 DG 转命中”。
			if row.get("dg", false) != true:
				row["dg"] = true
				units[craft_id] = row
				touched[craft_id] = true
		elif row.get("dg", false) == true:
			converted[craft_id] = true
			row["dg"] = false
			units[craft_id] = row
			touched[craft_id] = true
			_apply_landing_craft_hit_in_units(units, craft_id, 1, converted, touched, dead)
		else:
			converted[craft_id] = true
			row["dg"] = true
			units[craft_id] = row
			touched[craft_id] = true
		ids.append(craft_id)
	return ids


static func _landing_craft_hit_single(state: Dictionary, unit_id: String,
		_craft: Dictionary) -> Dictionary:
	var work := _work_of(state)
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var dead: Array = _array(work.get("deadPile", [])).duplicate(true)
	var touched := {}
	var converted := {}
	var report := _apply_landing_craft_hit_in_units(units, unit_id, 1, converted, touched, dead)
	report["mode"] = "hit"
	work["units"] = units
	work["deadPile"] = dead
	var patch := Support.patch_from_work(state, work, touched, ["deadPile"])
	patch.logs = ["登陆艇 %s 命中：%s" % [unit_id,
		"摧毁" if bool(report.get("destroyed", false)) else str(int(report.get("points", 0))) + " 点"]]
	return Result.success({"patch": patch, "report": report})


static func _landing_craft_dg(state: Dictionary, unit_id: String, craft: Dictionary) -> Dictionary:
	var was_dg: bool = craft.get("dg", false) == true
	if not was_dg:
		var work := _work_of(state)
		var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
		var row: Dictionary = units[unit_id]
		row["dg"] = true
		units[unit_id] = row
		work["units"] = units
		var patch := Support.patch_from_work(state, work, {unit_id: true}, [])
		patch.logs = ["登陆艇 %s 放置 DG" % unit_id]
		return Result.success({"patch": patch, "report": {
			"unitId": unit_id, "mode": "dg", "convertedToHit": false, "destroyed": false,
		}})
	## 已有 DG：清除 DG 并转一次命中（该命中仍按 18.3d-B 对同格登陆艇施加 DG）。
	var work := _work_of(state)
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var dead: Array = _array(work.get("deadPile", [])).duplicate(true)
	var row: Dictionary = units[unit_id]
	row["dg"] = false
	units[unit_id] = row
	var touched := {unit_id: true}
	var converted := {unit_id: true}
	var report := _apply_landing_craft_hit_in_units(units, unit_id, 1, converted, touched, dead)
	report["unitId"] = unit_id
	report["mode"] = "dg"
	report["convertedToHit"] = true
	work["units"] = units
	work["deadPile"] = dead
	var patch := Support.patch_from_work(state, work, touched, ["deadPile"])
	patch.logs = ["登陆艇 %s DG 转命中" % unit_id]
	return Result.success({"patch": patch, "report": report})


static func _ship_dg(state: Dictionary, unit_id: String, ship: Dictionary) -> Dictionary:
	var settled := Ships.ship_after_dg(ship)
	var work := _work_of(state)
	var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
	var touched := {unit_id: true}
	var next_ship: Dictionary = settled.get("ship", ship)
	var sunk := str(next_ship.get("damage", "")) == "sunk"
	if sunk:
		var dead: Array = _array(work.get("deadPile", [])).duplicate(true)
		dead.append(next_ship.duplicate(true))
		work["deadPile"] = dead
		units.erase(unit_id)
	else:
		units[unit_id] = next_ship
	work["units"] = units
	var patch := Support.patch_from_work(state, work, touched, ["deadPile"] if sunk else [])
	patch.logs = ["舰船 %s DG：%s" % [unit_id, "转命中并沉没" if sunk else
		("转命中" if bool(settled.get("convertedToHit", false)) else "放置 DG")]]
	return Result.success({"patch": patch, "report": {
		"unitId": unit_id, "mode": "dg",
		"convertedToHit": bool(settled.get("convertedToHit", false)),
		"sunk": sunk, "damage": str(next_ship.get("damage", "none")),
		"dg": bool(next_ship.get("dg", false)),
	}})


static func _apply_naval_facility_to_work(work: Dictionary, state: Dictionary,
		context: Dictionary, code: String, target: String, facility_kind: String,
		side: String, touched: Dictionary) -> Dictionary:
	if facility_kind == "" or facility_kind == "none":
		return {"applied": false}
	if facility_kind == "port":
		var port := _port_at(context, target)
		if port.is_empty():
			return {"applied": false, "reason": "目标格没有港口"}
		if not Ports.port_is_bombardable(port):
			return {"applied": false, "reason": "LST 港口不可被轰炸（18.4f）"}
		var parsed := BarrageResolution.facility_code(code)
		if not parsed.ok:
			return {"applied": false, "reason": "设施轰炸结果码无效：%s" % code}
		var damage := int(parsed.value.get("damage", 0))
		if damage <= 0:
			return {"applied": true, "facilityKind": "port", "code": code, "damage": 0}
		var next_port := Ports.port_after_hits(port, damage)
		var ports: Dictionary = _dict(work.get("ports", {})).duplicate(true)
		ports[target] = next_port
		work["ports"] = ports
		return {"applied": true, "facilityKind": "port", "code": code, "damage": damage,
			"hits": int(next_port.get("hits", 0)), "hex": target}
	var applied := BarrageActions._apply_facility_to_work(work, code, target, facility_kind, side, touched)
	if not applied.ok:
		return {"applied": false, "reason": str(applied.get("error", "设施结果无法落盘"))}
	var report: Dictionary = applied.value
	report["applied"] = true
	report["facilityKind"] = facility_kind
	return report


static func _mark_cargo_pending_loss(units: Dictionary, craft: Dictionary,
		touched: Dictionary) -> void:
	for raw_id: Variant in _array(craft.get("cargoIds", [])):
		var cargo_id := str(raw_id)
		if units.has(cargo_id) and units[cargo_id] is Dictionary:
			var cargo_row: Dictionary = units[cargo_id]
			cargo_row["pendingCargoLoss"] = true
			cargo_row.erase("carriedBy")
			units[cargo_id] = cargo_row
			touched[cargo_id] = true


static func _apply_ship_dg_in_work(work: Dictionary, unit_id: String,
		touched: Dictionary) -> void:
	var units: Dictionary = _dict(work.get("units", {}))
	var row: Variant = units.get(unit_id, {})
	if not (row is Dictionary):
		return
	var ship: Dictionary = row
	var settled := Ships.ship_after_dg(ship)
	if bool(settled.get("convertedToHit", false)):
		_apply_naval_hit_in_work(work, unit_id, 1, touched)
		return
	var next_ship: Dictionary = settled.get("ship", ship)
	touched[unit_id] = true
	if str(next_ship.get("damage", "")) == "sunk":
		var dead: Array = _array(work.get("deadPile", [])).duplicate(true)
		dead.append(next_ship.duplicate(true))
		work["deadPile"] = dead
		units.erase(unit_id)
	else:
		units[unit_id] = next_ship
	work["units"] = units


static func _apply_naval_hit_in_work(work: Dictionary, unit_id: String, hits: int,
		touched: Dictionary) -> void:
	var units: Dictionary = _dict(work.get("units", {}))
	var row: Variant = units.get(unit_id, {})
	if not (row is Dictionary):
		return
	var unit: Dictionary = row
	touched[unit_id] = true
	if _kind_of(unit) in LANDING_KINDS:
		var dead: Array = _array(work.get("deadPile", [])).duplicate(true)
		var hit_report := _apply_landing_craft_hit_in_units(units, unit_id, hits, {}, touched, dead)
		work["units"] = units
		work["deadPile"] = dead
		work["dgAppliedTo"] = _array(hit_report.get("dgAppliedTo", []))
		return
	var current: Dictionary = unit.duplicate(true)
	var sunk := false
	for _index: int in range(hits):
		var settled_ship := Ships.ship_after_hit(current)
		current = settled_ship.get("ship", current)
		if bool(settled_ship.get("sunk", false)) or str(current.get("damage", "")) == "sunk":
			sunk = true
			break
	if sunk:
		var dead: Array = _array(work.get("deadPile", [])).duplicate(true)
		dead.append(current.duplicate(true))
		work["deadPile"] = dead
		units.erase(unit_id)
	else:
		current["repairable"] = Ships.ship_repairable()
		units[unit_id] = current
	work["units"] = units