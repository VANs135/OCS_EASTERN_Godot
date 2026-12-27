extends RefCounted

## 条款：§4.x、§7.0、§8.0、§9.0–§9.14、§10.0、§11.0（通规动作统一接线）。
## L1 动作调度：作品只注入上下文（盘面、定义、补给来源、轰炸表），
## 反应/战斗/进击/炮击/翻面/预备释放全部走已抽出的通规规划器，不在作品层复制规则。

const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const ReactionPhase := preload("res://scripts/rules/series/reaction_phase.gd")
const ExploitationPhase := preload("res://scripts/rules/series/exploitation_phase.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")
const ModeActions := preload("res://scripts/rules/series/actions/mode_actions.gd")
const CombatActions := preload("res://scripts/rules/series/actions/combat_actions.gd")
const BarrageActions := preload("res://scripts/rules/series/actions/barrage_actions.gd")
const OverrunActions := preload("res://scripts/rules/series/actions/overrun_actions.gd")
const AirRefitActions := preload("res://scripts/rules/series/actions/air_refit_actions.gd")
const AirbaseActions := preload("res://scripts/rules/series/actions/airbase_actions.gd")
const HedgehogActions := preload("res://scripts/rules/series/actions/hedgehog_actions.gd")
const DumpBlowActions := preload("res://scripts/rules/series/actions/dump_blow_actions.gd")
const AirMissionActions := preload("res://scripts/rules/series/actions/air_mission_actions.gd")
const FuelActions := preload("res://scripts/rules/series/actions/fuel_actions.gd")
const ConsolidationActions := preload("res://scripts/rules/series/actions/consolidation_actions.gd")
const TransportPointsActions := preload("res://scripts/rules/series/actions/transport_points_actions.gd")
const BreakdownActions := preload("res://scripts/rules/series/actions/breakdown_actions.gd")
const NavalActions := preload("res://scripts/rules/series/actions/naval_actions.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")


static func handles(action_type: String) -> bool:
	return action_type in [
		"flip-mode", "reserve-release", "combat-preview", "combat-choose-terrain",
		"combat-roll", "overrun-roll", "combat-settle", "combat-retreat", "combat-advance",
		"barrage-preview", "barrage-fire", "barrage-allocate", "barrage-losses",
		"air-refit", "airdrop-plan", "airdrop-cancel", "airdrop-delay",
		"airbase-work", "hedgehog-work", "dump-blow", "fuel-unit",
		"air-mission", "consolidate",
		"transport-load", "transport-unload", "transport-merge", "transport-split",
		"breakdown-create", "breakdown-absorb",
		"naval-sealift", "naval-amphibious", "naval-beach-assault",
		"naval-move", "naval-damage", "naval-cleanup", "naval-bombard",
		"landing-craft-load", "landing-craft-form", "landing-craft-lst-port",
		"landing-craft-split", "landing-craft-merge", "landing-craft-loss",
		"port-work", "port-hit", "port-capture",
	]


static func apply(state: Dictionary, side: String, action: Dictionary, context: Dictionary) -> Dictionary:
	var cmd := str(action.get("type", ""))
	var refusal := _phase_refusal(state, side, action)
	if not refusal.is_empty():
		return Result.failure("series:phase-action", refusal)
	if cmd == "air-mission":
		return _apply_air_mission(state, side, action, context)
	var retreat_unit_id := ""
	if cmd == "combat-retreat" and state.get("pending") is Dictionary:
		retreat_unit_id = str((state["pending"] as Dictionary).get("unitId", ""))
	var planned := _plan(state, side, cmd, action, context)
	if not planned.ok:
		return planned
	var value: Variant = planned.value
	if value is Dictionary and (value as Dictionary).get("patch") is Dictionary:
		var patch: Dictionary = (value as Dictionary)["patch"]
		_apply_patch_to_work(state, patch)
		_after_apply(state, cmd, value, patch, side, action, retreat_unit_id)
		return Result.success(state)
	if planned.ok and value is Dictionary:
		if cmd in ["combat-preview", "combat-choose-terrain"]:
			state["combatPreview"] = _combat_preview_snapshot(cmd, action, value, context)
		elif cmd == "barrage-preview":
			state["barragePreview"] = (value as Dictionary).duplicate(true)
		elif cmd in ["airdrop-plan", "airdrop-cancel", "airdrop-delay"]:
			if (value as Dictionary).has("airDropPlans"):
				state["airDropPlans"] = ((value as Dictionary)["airDropPlans"] as Dictionary).duplicate(true)
		return Result.success(state)
	return planned


## 通规 patch 写回：飞机在作品层单独存放（state.aircraft / airOffMap），其余经 ActionSupport。
static func _apply_patch_to_work(state: Dictionary, patch: Dictionary) -> void:
	var copy: Dictionary = patch.duplicate(true)
	var aircraft: Dictionary = state.get("aircraft", {}) if state.get("aircraft") is Dictionary else {}
	var off_map: Variant = state.get("airOffMap", null)
	var upserts: Variant = copy.get("unitUpserts", {})
	if upserts is Dictionary and not (upserts as Dictionary).is_empty():
		var rest := {}
		for raw_id: Variant in (upserts as Dictionary).keys():
			var id := str(raw_id)
			var row: Dictionary = (upserts as Dictionary)[raw_id]
			if aircraft.has(id) and aircraft[id] is Dictionary:
				(aircraft[id] as Dictionary).merge(row, true)
			elif off_map is Dictionary and (off_map as Dictionary).has(id) \
					and (off_map as Dictionary)[id] is Dictionary:
				((off_map as Dictionary)[id] as Dictionary).merge(row, true)
			elif off_map is Array and _off_map_piece(off_map as Array, id).get("id", "") == id:
				_off_map_piece(off_map as Array, id).merge(row, true)
			else:
				rest[raw_id] = row
		copy["unitUpserts"] = rest
	var removes: Variant = copy.get("unitRemoves", [])
	if removes is Array and not (removes as Array).is_empty():
		var left: Array = []
		for raw_id: Variant in (removes as Array):
			var id := str(raw_id)
			if aircraft.has(id):
				aircraft.erase(id)
			elif off_map is Dictionary and (off_map as Dictionary).has(id):
				(off_map as Dictionary).erase(id)
			elif off_map is Array and _off_map_piece(off_map as Array, id).get("id", "") == id:
				_off_map_remove(off_map as Array, id)
			else:
				left.append(raw_id)
		copy["unitRemoves"] = left
	Support.apply_patch_to_work(state, copy)


static func _off_map_piece(rows: Array, id: String) -> Dictionary:
	for piece: Variant in rows:
		if piece is Dictionary and str((piece as Dictionary).get("id", "")) == id:
			return piece
	return {}


static func _off_map_remove(rows: Array, id: String) -> void:
	for index in range(rows.size() - 1, -1, -1):
		var piece: Variant = rows[index]
		if piece is Dictionary and str((piece as Dictionary).get("id", "")) == id:
			rows.remove_at(index)


## 空军任务：先按 §14.2f 宣布校验，再按 §14.4 结算防空，最后以防空后幸存任务机执行任务；
## 防空击毁的飞机会立即改变任务编成，全部任务机被击毁时任务中止但保留防空结果。
static func _apply_air_mission(state: Dictionary, side: String, action: Dictionary,
		context: Dictionary) -> Dictionary:
	var ctx := _action_context(state, side, context)
	var kind := str(action.get("kind", action.get("mission", "")))
	var ids: Array = action.get("aircraftIds", action.get("ids", []))
	var target := _hex({"hex": str(action.get("target", action.get("hex", "")))}, context)
	var options: Dictionary = action.get("options", {}) if action.get("options") is Dictionary else {}
	for key: String in ["lossIndex", "cargo"]:
		if action.has(key) and not options.has(key):
			options[key] = action[key]
	var source_id := str(action.get("sourceId", action.get("source", "")))
	var declared := AirMissionActions.plan(ctx, kind, ids, target)
	if not declared.ok:
		return declared
	var flak := AirMissionActions.resolve_flak(ctx, kind, ids, target, options)
	if not flak.ok:
		return flak
	var flak_report: Dictionary = flak.value.get("report", {}) if flak.value.get("report") is Dictionary else {}
	var flak_patch: Dictionary = flak.value.get("patch", {}) if flak.value.get("patch") is Dictionary else {}
	if not flak_patch.is_empty():
		Support.apply_patch_to_work(ctx.state, flak_patch)
	var units: Dictionary = ctx.state.get("units", {}) if ctx.state.get("units") is Dictionary else {}
	var surviving: Array = []
	for raw_id: Variant in ids:
		var id := str(raw_id)
		var row: Variant = units.get(id, {})
		if row is Dictionary and str((row as Dictionary).get("kind", "")) == "aircraft" \
				and int((row as Dictionary).get("steps", 1)) > 0:
			surviving.append(id)
	if surviving.is_empty():
		if not flak_patch.is_empty():
			_apply_patch_to_work(state, flak_patch)
		return Result.success(state)
	var adjusted := options.duplicate(true)
	if bool(flak_report.get("applies", false)) and bool(flak_report.get("hit", false)):
		adjusted["afterFlak"] = true
	var executed := AirMissionActions.execute(ctx, kind, surviving, target, source_id, adjusted)
	if not executed.ok:
		## 任务未执行时防空结果也不落盘（调用方看到失败即原状态不变）。
		return executed
	var mission_patch: Dictionary = executed.value.get("patch", {})
	var combined := _merge_patches(flak_patch, mission_patch)
	_apply_patch_to_work(state, combined)
	return Result.success(state)


static func _action_context(state: Dictionary, side: String, context: Dictionary) -> Dictionary:
	var ctx := context.duplicate()
	ctx["actor"] = side
	if not (ctx.get("state") is Dictionary):
		ctx["state"] = state
	_ensure_common_context(ctx)
	return ctx


static func _merge_patches(first: Dictionary, second: Dictionary) -> Dictionary:
	var out: Dictionary = first.duplicate(true)
	for key: String in ["unitUpserts", "dumpUpserts"]:
		if second.get(key) is Dictionary and not (second.get(key) as Dictionary).is_empty():
			if not out.get(key) is Dictionary:
				out[key] = {}
			(out[key] as Dictionary).merge((second.get(key) as Dictionary).duplicate(true), true)
	for key: String in ["unitRemoves", "dumpRemoves"]:
		if second.get(key) is Array and not (second.get(key) as Array).is_empty():
			if not out.get(key) is Array:
				out[key] = []
			for entry: Variant in (second.get(key) as Array):
				if not (out[key] as Array).has(entry):
					(out[key] as Array).append(entry)
	if second.get("stateSets") is Dictionary and not (second.get("stateSets") as Dictionary).is_empty():
		if not out.get("stateSets") is Dictionary:
			out["stateSets"] = {}
		(out["stateSets"] as Dictionary).merge((second.get("stateSets") as Dictionary).duplicate(true), true)
	if second.get("logs") is Array:
		var logs: Array = out.get("logs", []) if out.get("logs") is Array else []
		logs.append_array((second.get("logs") as Array).duplicate(true))
		out["logs"] = logs
	return out


static func _combat_preview_snapshot(cmd: String, action: Dictionary, value: Dictionary,
		context: Dictionary) -> Dictionary:
	var preview := value.duplicate(true)
	preview["action"] = cmd
	preview["ids"] = action.get("ids", action.get("attackers", []))
	preview["hex"] = _hex(action, context)
	preview["defenseSupplied"] = bool(action.get("defenseSupplied", false))
	return preview


static func _phase_refusal(state: Dictionary, side: String, action: Dictionary) -> String:
	var phase := str(state.get("phase", state.get("cursor", {}).get("phase", "")))
	var phasing := str(state.get("phasing", state.get("cursor", {}).get("phasing", "")))
	var cmd := str(action.get("type", ""))
	if cmd == "complete-phase":
		return ""
	if phase == Phase.REACTION:
		var family := _family(cmd, action)
		if family == "":
			return ""
		var verdict := ReactionPhase.reaction_can_act({"side": side, "activeSide": phasing,
			"state": state, "action": family})
		if not bool(verdict.get("ok", false)):
			return str(verdict.get("reason", "反应阶段不能执行该行动"))
	elif phase == Phase.EXPLOITATION:
		var family2 := _family(cmd, action)
		if family2 == "":
			return ""
		var verdict2 := ExploitationPhase.exploitation_can_act({"side": side, "activeSide": phasing,
			"state": state, "action": family2})
		if not bool(verdict2.get("ok", false)):
			return str(verdict2.get("reason", "进击阶段不能执行该行动"))
	elif phase == Phase.MOVEMENT:
		if cmd == "flip-mode" or cmd == "reserve-release":
			return ""
		if cmd in ["combat-roll", "overrun-roll", "barrage-fire", "barrage-preview",
				"combat-settle", "combat-retreat", "combat-advance", "barrage-allocate", "barrage-losses"]:
			return "移动阶段只能执行移动、翻面、预备释放或突袭"
	return ""


static func _family(cmd: String, action: Dictionary) -> String:
	match cmd:
		"flip-mode", "combat-preview", "combat-choose-terrain", "barrage-preview":
			return ""
		"reserve-release":
			return "reserveRelease"
		"barrage-fire", "barrage-allocate":
			return "barrage"
		"overrun-roll":
			return "overrun"
		"combat-roll":
			if bool(action.get("overrun", false)):
				return "overrun"
			return "attack"
	return ""


static func _plan(state: Dictionary, side: String, cmd: String, action: Dictionary,
		context: Dictionary) -> Dictionary:
	var ctx := context.duplicate()
	ctx["actor"] = side
	if not (ctx.get("state") is Dictionary):
		ctx["state"] = state
	_ensure_common_context(ctx)
	match cmd:
		"flip-mode":
			return ModeActions.plan_flip(ctx, str(action.get("unitId", "")))
		"reserve-release":
			return ModeActions.plan_release_reserve(ctx, str(action.get("unitId", "")))
		"combat-preview":
			var ids: Array = action.get("ids", action.get("attackers", []))
			return CombatActions.preview(ctx, ids, _hex(action, context),
				bool(action.get("defenseSupplied", false)))
		"combat-choose-terrain":
			var ids2: Array = action.get("ids", action.get("attackers", []))
			var attacker_terrains: Variant = action.get("attackerTerrains", {})
			return CombatActions.choose_terrain(ctx, ids2, _hex(action, context),
				bool(action.get("defenseSupplied", false)), str(action.get("defenderTerrain", "")),
				attacker_terrains if attacker_terrains is Dictionary else {})
		"combat-roll", "overrun-roll":
			return _roll(ctx, cmd, action, context)
		"combat-settle":
			return CombatActions.settle(ctx, int(action.get("attackingLosses", 0)),
				int(action.get("defendingLosses", 0)), bool(action.get("chooseRetreat", false)))
		"combat-retreat":
			var path: Variant = action.get("path", [])
			return CombatActions.choose_retreat_path(ctx, path if path is Array else [])
		"combat-advance":
			var ids3: Array = action.get("ids", [])
			return CombatActions.advance_after_combat(ctx, ids3)
		"barrage-preview":
			var units: Array = action.get("unitIds", action.get("ids", []))
			var options: Dictionary = action.get("options", {}) if action.get("options") is Dictionary else {}
			return BarrageActions.preview(ctx, units, _hex(action, context), options)
		"barrage-fire":
			var units2: Array = action.get("unitIds", action.get("ids", []))
			var options2: Dictionary = action.get("options", {}) if action.get("options") is Dictionary else {}
			for key: String in ["losses", "deferLosses", "shells", "targetKind", "batteries", "shortRange"]:
				if action.has(key):
					options2[key] = action[key]
			return BarrageActions.fire(ctx, units2, _hex(action, context),
				str(action.get("sourceId", "")), options2)
		"barrage-allocate", "barrage-losses":
			var alloc: Variant = action.get("allocations", [])
			return BarrageActions.allocate_losses(ctx, alloc if alloc is Array else [], side)
		"air-refit":
			var ids: Array = action.get("aircraftIds", action.get("ids", []))
			if bool(action.get("box", false)):
				return AirRefitActions.plan_air_box(ctx, ids)
			return AirRefitActions.plan_base(ctx,
				str(action.get("baseHex", _hex(action, context))), ids, str(action.get("source", "")))
		"airdrop-plan":
			var st: Dictionary = ctx.state
			return AirMissionActions.plan_airdrop(st, side, str(action.get("unitId", "")),
				_hex(action, context), int(st.get("turn", 1)),
				int(action.get("turnsAdvance", 2)))
		"airdrop-cancel":
			return AirMissionActions.cancel_airdrop(ctx.state, side, str(action.get("unitId", "")))
		"airdrop-delay":
			return AirMissionActions.delay_airdrop(ctx.state, side, str(action.get("unitId", "")),
				int((ctx.state as Dictionary).get("turn", 1)))
		"airbase-work":
			return AirbaseActions.plan_work(ctx, _hex(action, context), str(action.get("operation", "")))
		"hedgehog-work":
			return HedgehogActions.plan_work(ctx, _hex(action, context), str(action.get("operation", "")))
		"dump-blow":
			var tokens := int(action.get("tokens", action.get("requestedTokens", -1)))
			var die := int(action.get("die", action.get("fixedDie", 0)))
			return DumpBlowActions.plan_blow(ctx, str(action.get("dumpId", action.get("id", ""))),
				tokens, die)
		"fuel-unit":
			return FuelActions.plan_fuel_unit(ctx, str(action.get("unitId", "")),
				str(action.get("source", "")))
		"consolidate":
			return ConsolidationActions.plan(ctx, str(action.get("keepId", action.get("unitId", ""))),
				str(action.get("removeId", "")), int(action.get("deadIndex", -1)))
		"transport-load":
			return TransportPointsActions.plan_load(ctx, str(action.get("unitId", "")))
		"transport-unload":
			return TransportPointsActions.plan_unload(ctx, str(action.get("unitId", "")))
		"transport-merge":
			return TransportPointsActions.plan_merge(ctx, str(action.get("unitId", "")))
		"transport-split":
			return TransportPointsActions.plan_split(ctx, str(action.get("unitId", "")))
		"breakdown-create":
			return _plan_breakdown_create(ctx, side, action)
		"breakdown-absorb":
			if not _breakdown_phase_end_open(ctx.state):
				return Result.failure("action:breakdown-timing", "20.0d：只有阶段结束时才能吸收拆分单位")
			return BreakdownActions.plan_absorb(ctx, str(action.get("parentId", action.get("unitId", ""))),
				str(action.get("breakdownId", "")), "segmentEnd")
		"naval-sealift":
			return NavalActions.plan_sealift(ctx, action)
		"naval-amphibious":
			return NavalActions.plan_amphibious_landing(ctx, action)
		"naval-beach-assault":
			return NavalActions.plan_beach_assault(ctx, action)
		"naval-move":
			return NavalActions.plan_naval_move(ctx, action)
		"naval-damage":
			return NavalActions.plan_naval_damage(ctx, action)
		"naval-cleanup":
			return NavalActions.plan_naval_cleanup(ctx, side)
		"naval-bombard":
			return NavalActions.plan_naval_bombard(ctx, action)
		"landing-craft-load":
			return NavalActions.plan_landing_craft_load(ctx, action)
		"landing-craft-form":
			return NavalActions.plan_landing_craft_form(ctx, action)
		"landing-craft-lst-port":
			return NavalActions.plan_lst_to_port(ctx, action)
		"landing-craft-split":
			return NavalActions.plan_landing_craft_split(ctx, action)
		"landing-craft-merge":
			return NavalActions.plan_landing_craft_merge(ctx, action)
		"landing-craft-loss":
			return NavalActions.plan_landing_craft_loss(ctx, action)
		"port-work":
			return NavalActions.plan_port_work(ctx, _hex(action, context),
				str(action.get("operation", "")), action)
		"port-hit":
			return NavalActions.plan_port_hit(ctx, _hex(action, context), int(action.get("hits", 1)))
		"port-capture":
			return NavalActions.plan_port_capture(ctx, _hex(action, context),
				str(action.get("control", action.get("side", ""))))
		"air-mission":
			return AirMissionActions.plan(ctx, str(action.get("kind", "")),
				action.get("aircraftIds", action.get("ids", [])), _hex(action, context))
	return Result.failure("series:action", "未识别的通规动作：%s" % cmd)


## 共享 UI 菜单数据：由 L1 规划器给出当前合法动作，共享 UI 只渲染不判规则。
static func options(state: Dictionary, side: String, context: Dictionary) -> Dictionary:
	var ctx := context.duplicate()
	ctx["actor"] = side
	if not (ctx.get("state") is Dictionary):
		ctx["state"] = state
	_ensure_common_context(ctx)
	var current: Dictionary = ctx.state
	var out := {"airRefit": [], "airdropPlans": [], "dumpBlows": [], "work": [], "fuelUnits": [],
		"airMissions": [], "consolidations": [], "transports": [], "breakdowns": [],
		"flips": [], "reserveReleases": [], "combats": [], "overruns": [], "barrages": []}
	var pending_now: Variant = current.get("pending", {})
	if pending_now is Dictionary and (pending_now as Dictionary).is_empty():
		out.flips = _flip_options(ctx, side)
		out.reserveReleases = _reserve_release_options(ctx, side)
		out.combats = _combat_options(ctx, side)
		out.overruns = _overrun_options(ctx, side)
		out.barrages = _barrage_options(ctx, side)
	if str(current.get("phase", "")) == "aircraft-refit":
		var bases: Variant = current.get("airBases", [])
		if bases is Array:
			for raw: Variant in bases:
				if not (raw is Dictionary):
					continue
				var row: Dictionary = raw
				var base_hex := str(row.get("hex", ""))
				if base_hex == "" or str(row.get("side", "")) != side:
					continue
				if AirRefitActions.block_reason(ctx, base_hex) != "":
					continue
				var picked: Array = []
				for unit: Dictionary in AirRefitActions.candidates(ctx, base_hex):
					picked.append(str(unit.get("id", "")))
				if picked.is_empty():
					continue
				out.airRefit.append({"box": false, "baseHex": base_hex, "aircraftIds": picked,
					"label": "%s  %d 架" % [base_hex, picked.size()]})
		var box_ids: Array = []
		for raw_unit: Variant in (current.get("units", {}) as Dictionary).values():
			if raw_unit is Dictionary and str((raw_unit as Dictionary).get("kind", "")) == "aircraft" \
					and str((raw_unit as Dictionary).get("side", "")) == side \
					and str((raw_unit as Dictionary).get("hex", "")) == "" \
					and (raw_unit as Dictionary).get("active", false) != true:
				box_ids.append(str((raw_unit as Dictionary).get("id", "")))
		if not box_ids.is_empty():
			out.airRefit.append({"box": true, "aircraftIds": box_ids,
				"label": "离图盒  %d 架" % box_ids.size()})
		var plans: Variant = current.get("airDropPlans", {})
		if plans is Dictionary and (plans as Dictionary).has(side) \
				and (plans as Dictionary)[side] is Array:
			for raw_plan: Variant in (plans as Dictionary)[side]:
				if raw_plan is Dictionary:
					out.airdropPlans.append((raw_plan as Dictionary).duplicate(true))
	if str(current.get("phase", "")) in ["movement", "reaction", "exploitation"]:
		out.dumpBlows = DumpBlowActions.options(ctx, side)
	if str(current.get("phase", "")) == "movement" and str(current.get("phasing", "")) == side:
		var eligible: Variant = ctx.get("canAct", null)
		for raw_unit: Variant in (current.get("units", {}) as Dictionary).values():
			if not (raw_unit is Dictionary):
				continue
			var unit: Dictionary = raw_unit
			if not Fuel.needs_fuel(unit, side, current):
				continue
			if eligible is Callable and (eligible as Callable).is_valid() \
					and not bool((eligible as Callable).call(unit)):
				continue
			var sources: Array = FuelActions.payment_sources(ctx, unit, 1, "fuel")
			if sources.is_empty():
				continue
			out.fuelUnits.append({"unitId": str(unit.get("id", "")),
				"label": "%s  %s" % [str(unit.get("hex", "")), str(unit.get("name", unit.get("id", "")))],
				"sources": sources})
		var neighbors: Dictionary = (Support.board_of(ctx).get("neighbors", {}) as Dictionary)
		var candidate_hexes := {}
		for raw_unit: Variant in (current.get("units", {}) as Dictionary).values():
			if not (raw_unit is Dictionary):
				continue
			var unit: Dictionary = raw_unit
			if str(unit.get("side", "")) != side or not HedgehogActions.engineer_capable(unit):
				continue
			if float((current.get("spent", {}) as Dictionary).get(str(unit.get("id", "")), 0.0)) > 0.0:
				continue
			var origin := str(unit.get("hex", ""))
			if origin == "":
				continue
			var frontier: Array = [origin]
			var seen := {origin: 0}
			while not frontier.is_empty():
				var hex := str(frontier.pop_front())
				var depth := int(seen[hex])
				candidate_hexes[hex] = true
				if depth >= 2:
					continue
				for raw_next: Variant in neighbors.get(hex, []):
					var nxt := str(raw_next)
					if not seen.has(nxt):
						seen[nxt] = depth + 1
						frontier.append(nxt)
		var hexes: Array = candidate_hexes.keys()
		hexes.sort()
		for hex: String in hexes:
			for operation: String in HedgehogActions.options(ctx, hex, side):
				out.work.append({"type": "hedgehog-work", "hex": hex, "operation": operation,
					"label": "%s %s" % [hex, "筑环形工事" if operation == "build" else "降环形工事"]})
			for operation: String in AirbaseActions.options(ctx, hex, side):
				out.work.append({"type": "airbase-work", "hex": hex, "operation": operation,
					"label": "%s %s" % [hex, "建空军基地" if operation == "build" else "降空军基地"]})
	if str(current.get("phase", "")) in ["movement", "reaction", "exploitation"]:
		out.airMissions = _air_mission_options(ctx, side)
	var consolidations: Array = ConsolidationActions.legal_options(ctx)
	for raw_row: Variant in consolidations:
		if raw_row is Dictionary:
			var row: Dictionary = (raw_row as Dictionary).duplicate(true)
			if str(row.get("label", "")) == "":
				row["label"] = _consolidation_label(row, ctx)
			out.consolidations.append(row)
	if str(current.get("phase", "")) == "movement" and str(current.get("phasing", "")) == side:
		out.transports = _transport_options(ctx, side)
	out.breakdowns = _breakdown_options(ctx, side)
	return out


## 通规翻面/预备释放候选：全部经规划器资格判定，共享 UI 只渲染。
static func _flip_options(ctx: Dictionary, side: String) -> Array:
	var state: Dictionary = ctx.state
	var phase := str(state.get("phase", ""))
	if phase != "movement" or str(state.get("phasing", "")) != side:
		return []
	var out: Array = []
	var ids: Array = (state.get("units", {}) as Dictionary).keys()
	ids.sort()
	for raw_id: Variant in ids:
		var unit_id := str(raw_id)
		var unit := Support.unit_by_id(state, unit_id)
		if unit.is_empty() or str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "" \
				or not bool(unit.get("combat", false)):
			continue
		if not ModeActions.plan_flip(ctx, unit_id).ok:
			continue
		out.append({"unitId": unit_id,
			"label": "%s · %s · %s面" % [str(unit.get("hex", "")), _unit_label(unit),
				"移动" if bool(unit.get("moveMode", false)) else "战斗"]})
	return out


static func _reserve_release_options(ctx: Dictionary, side: String) -> Array:
	var state: Dictionary = ctx.state
	var phase := str(state.get("phase", ""))
	if phase not in ["reaction", "exploitation"]:
		return []
	var out: Array = []
	var ids: Array = (state.get("units", {}) as Dictionary).keys()
	ids.sort()
	for raw_id: Variant in ids:
		var unit_id := str(raw_id)
		var unit := Support.unit_by_id(state, unit_id)
		if unit.is_empty() or str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "" \
				or not bool(unit.get("reserve", false)):
			continue
		if not ModeActions.plan_release_reserve(ctx, unit_id).ok:
			continue
		out.append({"unitId": unit_id,
			"label": "%s · %s" % [str(unit.get("hex", "")), _unit_label(unit)]})
	return out


## 地面战斗候选对：规划器 can_attack 判邻接/地形/补给/阶段，本阶段已攻击格剔除。
static func _combat_options(ctx: Dictionary, side: String) -> Array:
	var state: Dictionary = ctx.state
	var phase := str(state.get("phase", ""))
	if phase not in ["combat", "exploitation"]:
		return []
	var targets: Dictionary = _enemy_combat_hexes(state, side)
	var attacked: Dictionary = state.get("attacked", {}) if state.get("attacked", {}) is Dictionary else {}
	var out: Array = []
	var ids: Array = (state.get("units", {}) as Dictionary).keys()
	ids.sort()
	for raw_id: Variant in ids:
		var unit_id := str(raw_id)
		var unit := Support.unit_by_id(state, unit_id)
		if unit.is_empty() or str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "" \
				or not bool(unit.get("attackCapable", false)):
			continue
		var around: Array = Support.neighbors_of(ctx, str(unit.get("hex", "")))
		var adjacent: Array = []
		for cell: Variant in around:
			if targets.has(str(cell)):
				adjacent.append(str(cell))
		adjacent.sort()
		for target: String in adjacent:
			if attacked.has(phase + ":" + target):
				continue
			if not CombatActions.can_attack(ctx, unit, target):
				continue
			out.append({"ids": [unit_id], "target": target,
				"label": "%s @ %s → %s" % [_unit_label(unit), str(unit.get("hex", "")),
					_target_label(targets, target)]})
	return out


## 突袭候选：逐格调用 OverrunActions.options，列出每个可发起突袭的单位。
static func _overrun_options(ctx: Dictionary, side: String) -> Array:
	var state: Dictionary = ctx.state
	var phase := str(state.get("phase", ""))
	if phase not in ["movement", "reaction", "exploitation"]:
		return []
	var targets: Dictionary = _enemy_combat_hexes(state, side)
	var near := {}
	for raw_id2: Variant in (state.get("units", {}) as Dictionary).keys():
		var own: Dictionary = Support.unit_by_id(state, str(raw_id2))
		if own.is_empty() or str(own.get("side", "")) != side or str(own.get("hex", "")) == "":
			continue
		for cell: Variant in Support.neighbors_of(ctx, str(own.get("hex", ""))):
			if targets.has(str(cell)):
				near[str(cell)] = true
	var hexes: Array = near.keys()
	hexes.sort()
	var out: Array = []
	for target: String in hexes:
		var probe := OverrunActions.options(ctx, target)
		if not probe.ok:
			continue
		var by_origin: Variant = (probe.value as Dictionary).get("byOrigin", {})
		if not (by_origin is Dictionary):
			continue
		var origins: Array = (by_origin as Dictionary).keys()
		origins.sort()
		for origin: String in origins:
			var group: Variant = (by_origin as Dictionary).get(origin, [])
			if not (group is Array):
				continue
			for raw_unit: Variant in (group as Array):
				if not (raw_unit is Dictionary):
					continue
				var unit: Dictionary = raw_unit
				var unit_id := str(unit.get("id", ""))
				if unit_id == "":
					continue
				out.append({"ids": [unit_id], "attackerLead": unit_id, "target": target,
					"costMp": int((probe.value as Dictionary).get("costMp", 0)),
					"label": "%s @ %s → %s · 突袭" % [_unit_label(unit), origin,
						_target_label(targets, target)]})
	return out


## 炮击候选：规划器 preview 判射程、炮兵堆叠、轰炸值与补给来源，合法的 (炮兵, 目标格) 才列出。
static func _barrage_options(ctx: Dictionary, side: String) -> Array:
	var state: Dictionary = ctx.state
	var phase := str(state.get("phase", ""))
	if phase not in BarrageActions.BARRAGE_PHASES:
		return []
	var targets: Dictionary = _enemy_combat_hexes(state, side)
	var hexes: Array = targets.keys()
	hexes.sort()
	var spent: Dictionary = state.get("spent", {}) if state.get("spent", {}) is Dictionary else {}
	var stats_cb: Variant = ctx.get("unitStats", null)
	var ids: Array = (state.get("units", {}) as Dictionary).keys()
	ids.sort()
	var out: Array = []
	var by_target := {}
	for raw_id: Variant in ids:
		var unit_id := str(raw_id)
		var unit := Support.unit_by_id(state, unit_id)
		if unit.is_empty() or str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "" \
				or not bool(unit.get("combat", false)) or spent.has(unit_id):
			continue
		var stats: Dictionary = {}
		if stats_cb is Callable and (stats_cb as Callable).is_valid():
			var raw_stats: Variant = (stats_cb as Callable).call(unit)
			if raw_stats is Dictionary:
				stats = raw_stats
		if float(stats.get("barrage", 0.0)) <= 0.0:
			continue
		if stats.has("canBarrage") and stats.get("canBarrage", true) != true:
			continue
		var unit_range := int(stats.get("range", 0))
		if unit_range <= 0:
			continue
		for target: String in hexes:
			var distance := Support.distance_between(ctx, str(unit.get("hex", "")), target)
			if distance < 0 or distance > unit_range:
				continue
			var planned := BarrageActions.preview(ctx, [unit_id], target)
			if not planned.ok:
				continue
			var value: Dictionary = planned.value
			out.append({"unitId": unit_id, "unitIds": [unit_id], "target": target,
				"label": "%s @ %s → %s · 强度 %s · %dT" % [_unit_label(unit),
					str(unit.get("hex", "")), _target_label(targets, target),
					_show_amount(value.get("strength", 0)), int(value.get("cost", 0))]})
			if not by_target.has(target):
				by_target[target] = []
			(by_target[target] as Array).append(unit_id)
	for target: String in hexes:
		var battery_ids: Array = by_target.get(target, [])
		if battery_ids.size() < 2:
			continue
		var combined := BarrageActions.preview(ctx, battery_ids, target)
		if not combined.ok:
			continue
		var value: Dictionary = combined.value
		var combined_sources: Variant = value.get("sources", [])
		if int(value.get("cost", 0)) > 0 \
				and (not (combined_sources is Array) or (combined_sources as Array).is_empty()):
			continue
		out.append({"unitId": str(battery_ids[0]), "unitIds": battery_ids, "target": target,
			"label": "%d 门炮兵合击 → %s · 强度 %s · %dT" % [battery_ids.size(),
				_target_label(targets, target), _show_amount(value.get("strength", 0)),
				int(value.get("cost", 0))]})
	return out


static func _enemy_combat_hexes(state: Dictionary, side: String) -> Dictionary:
	var out := {}
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if not (raw_unit is Dictionary):
			continue
		var unit: Dictionary = raw_unit
		var hex := str(unit.get("hex", ""))
		if hex == "" or str(unit.get("side", "")) == side or not bool(unit.get("combat", false)):
			continue
		if not out.has(hex):
			out[hex] = []
		(out[hex] as Array).append(unit)
	return out


static func _target_label(targets: Dictionary, hex: String) -> String:
	var names: Array = []
	for raw_unit: Variant in targets.get(hex, []):
		if raw_unit is Dictionary:
			names.append(_unit_label(raw_unit))
	return "%s（%s）" % [hex, "、".join(names)] if not names.is_empty() else hex


static func _unit_label(unit: Dictionary) -> String:
	var fallback := str(unit.get("id", ""))
	var raw_ref := str(unit.get("ref", ""))
	return str(unit.get("name", raw_ref if raw_ref != "" else fallback))


static func _show_amount(value: Variant) -> String:
	if value is int or value is float:
		var number := float(value)
		if is_equal_approx(number, roundf(number)):
			return str(int(roundf(number)))
		return "%.1f" % number
	return str(value)


## 共享 UI 的拆分/吸收菜单（§20.0）：创建与吸收分开列出，只由 L1 规划器判定合法性。
static func _breakdown_options(ctx: Dictionary, side: String) -> Array:
	var current: Dictionary = ctx.state
	var out: Array = []
	var phase := str(current.get("phase", ""))
	var window: Dictionary = current.get("breakdownWindow", {}) \
		if current.get("breakdownWindow") is Dictionary else {}
	var window_phase := str(window.get("phase", phase))
	var phase_end := str(window.get("timing", "")) == "segmentEnd" and window_phase == phase
	var timing := ""
	var owner_side := side
	if not phase_end:
		if phase == "movement" and str(current.get("phasing", "")) == side:
			timing = "startMove"
		elif str(window.get("timing", "")) in ["advanceAfterCombat", "retreatAfterCombat"] \
				and window_phase == phase:
			timing = str(window.get("timing", ""))
			owner_side = str(window.get("side", side))
	if timing != "":
		var eligible: Array = window.get("eligible", []) if window.get("eligible") is Array else []
		var ids: Array = (current.get("units", {}) as Dictionary).keys()
		ids.sort()
		var spent: Dictionary = current.get("spent", {}) if current.get("spent") is Dictionary else {}
		for raw_id: Variant in ids:
			var unit_id := str(raw_id)
			var unit: Dictionary = (current.get("units", {}) as Dictionary)[raw_id]
			if str(unit.get("side", "")) != owner_side or str(unit.get("kind", "")) != "ground" \
					or not bool(unit.get("combat", true)) or str(unit.get("hex", "")) == "" \
					or int(unit.get("steps", 0)) < 2:
				continue
			if timing == "startMove" and (spent.has(unit_id) or float(spent.get(unit_id, 0.0)) > 0.0):
				continue
			if timing != "startMove" and not eligible.is_empty() and not eligible.has(unit_id):
				continue
			var probe := ctx.duplicate()
			probe["breakdownActor"] = owner_side
			var planned := BreakdownActions.plan_create(probe, unit_id, timing)
			if not planned.ok:
				continue
			var title := "开始移动拆分" if timing == "startMove" else (
				"战后推进拆分" if timing == "advanceAfterCombat" else "战后撤退拆分")
			out.append({"label": "%s · %s @ %s" % [title, str(unit.get("name", unit_id)),
				str(unit.get("hex", ""))], "action": {"type": "breakdown-create", "unitId": unit_id,
				"timing": timing}})
	if not phase_end:
		return out
	var due := BreakdownActions.absorb_due(ctx, "")
	var names := {}
	for raw_unit: Variant in (current.get("units", {}) as Dictionary).values():
		if raw_unit is Dictionary:
			names[str((raw_unit as Dictionary).get("id", ""))] = str(
				(raw_unit as Dictionary).get("name", (raw_unit as Dictionary).get("id", "")))
	for raw_due: Variant in due:
		if not raw_due is Dictionary:
			continue
		var row: Dictionary = raw_due
		var parent_id := str(row.get("parent", ""))
		var parent_hex := str((current.get("units", {}) as Dictionary).get(parent_id, {}).get("hex", ""))
		for raw_child: Variant in row.get("breakdowns", []):
			var child_id := str(raw_child)
			out.append({"label": "阶段末吸收 · %s @ %s ← %s" % [
				str(names.get(parent_id, parent_id)), parent_hex, str(names.get(child_id, child_id))],
				"action": {"type": "breakdown-absorb", "parentId": parent_id,
				"breakdownId": child_id, "timing": "segmentEnd"}})
	return out


## 阶段收口前必须处理的 20.0d 吸收清单（双方）；作品层在 complete-phase 前调用。
static func breakdown_absorb_due(state: Dictionary, side: String, context: Dictionary) -> Array:
	var ctx := _action_context(state, side, context)
	return BreakdownActions.absorb_due(ctx, "")


## 20.0d：尝试收口时若存在待吸收拆分单位，打开阶段末吸收窗口并返回清单。
## 未吸收前作品层拒绝 complete-phase；吸收完毕后再次收口会关闭窗口。
static func begin_breakdown_phase_end(state: Dictionary, side: String, context: Dictionary) -> Array:
	var due := breakdown_absorb_due(state, side, context)
	var phase := str(state.get("phase", state.get("cursor", {}).get("phase", "")))
	if due.is_empty():
		var raw: Variant = state.get("breakdownWindow", {})
		if raw is Dictionary and str((raw as Dictionary).get("timing", "")) == "segmentEnd":
			state.erase("breakdownWindow")
		return []
	state["breakdownWindow"] = {"timing": "segmentEnd", "side": side, "eligible": [], "phase": phase}
	return due


static func _breakdown_phase_end_open(state: Dictionary) -> bool:
	var raw: Variant = state.get("breakdownWindow", {})
	if not raw is Dictionary:
		return false
	var window: Dictionary = raw
	var phase := str(state.get("phase", state.get("cursor", {}).get("phase", "")))
	return str(window.get("timing", "")) == "segmentEnd" and str(window.get("phase", phase)) == phase


static func _plan_breakdown_create(ctx: Dictionary, side: String, action: Dictionary) -> Dictionary:
	var current: Dictionary = ctx.state
	var timing := str(action.get("timing", "startMove"))
	var unit_id := str(action.get("unitId", action.get("parentId", "")))
	var phase := str(current.get("phase", ""))
	if _breakdown_phase_end_open(current):
		return Result.failure("action:breakdown-phase-end", "20.0d：阶段收尾中只能吸收拆分单位")
	if timing == "startMove":
		if phase != "movement" or str(current.get("phasing", "")) != side:
			return Result.failure("action:breakdown-timing", "20.0a：开始移动时的拆分只能在移动阶段、本方开始移动前")
		var spent: Dictionary = current.get("spent", {}) if current.get("spent") is Dictionary else {}
		if spent.has(unit_id) or float(spent.get(unit_id, 0.0)) > 0.0:
			return Result.failure("action:breakdown-spent", "20.0a：单位已开始移动，不能再拆分")
	else:
		var window: Dictionary = current.get("breakdownWindow", {}) \
			if current.get("breakdownWindow") is Dictionary else {}
		if str(window.get("timing", "")) != timing:
			return Result.failure("action:breakdown-window", "20.0a：当前不在战后推进/撤退拆分窗口")
		if str(window.get("phase", phase)) != phase:
			return Result.failure("action:breakdown-window", "20.0a：战后拆分窗口不属于当前阶段")
		var eligible: Array = window.get("eligible", []) if window.get("eligible") is Array else []
		if not eligible.is_empty() and not eligible.has(unit_id):
			return Result.failure("action:breakdown-window", "20.0a：该单位不在当前拆分窗口")
		if phase not in ["combat", "exploitation"]:
			return Result.failure("action:breakdown-timing", "20.0a：战后拆分只能在战斗/进击阶段进行")
		var window_unit: Dictionary = (current.get("units", {}) as Dictionary).get(unit_id, {}) \
			if current.get("units", {}) is Dictionary else {}
		if str(window_unit.get("side", "")) != str(window.get("side", "")):
			return Result.failure("action:breakdown-window", "20.0a：该单位不属于当前拆分窗口")
	var probe := ctx.duplicate()
	var probe_actor := side
	if timing != "startMove":
		var window_raw: Variant = current.get("breakdownWindow", {})
		if window_raw is Dictionary:
			probe_actor = str((window_raw as Dictionary).get("side", side))
	probe["breakdownActor"] = probe_actor
	return BreakdownActions.plan_create(probe, unit_id, timing)


## 共享 UI 的运输点菜单（§13.2c/f）：只列 L1 规划器判定可执行的装载/卸载/合并/拆分。
static func _transport_options(ctx: Dictionary, side: String) -> Array:
	var current: Dictionary = ctx.state
	var out: Array = []
	var units: Dictionary = current.get("units", {}) if current.get("units", {}) is Dictionary else {}
	var ids: Array = units.keys()
	ids.sort()
	for raw_id: Variant in ids:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "":
			continue
		if str(unit.get("kind", "")) != "transport" or int(unit.get("transportPoints", 0)) <= 0:
			continue
		var name_text := str(unit.get("name", raw_id))
		var hex := str(unit.get("hex", ""))
		var rows := [
			["transport-load", TransportPointsActions.plan_load(ctx, str(raw_id))],
			["transport-unload", TransportPointsActions.plan_unload(ctx, str(raw_id))],
			["transport-merge", TransportPointsActions.plan_merge(ctx, str(raw_id))],
			["transport-split", TransportPointsActions.plan_split(ctx, str(raw_id))],
		]
		for entry: Array in rows:
			var action_type := str(entry[0])
			var planned: Dictionary = entry[1]
			if not planned.ok:
				continue
			var detail := str(planned.value.get("loaded", planned.value.get("unloaded",
				planned.value.get("points", ""))))
			var title_map := {"transport-load": "装载", "transport-unload": "卸载",
				"transport-merge": "合并", "transport-split": "拆分"}
			var title: String = str(title_map.get(action_type, action_type))
			out.append({"action": action_type, "unitId": str(raw_id),
				"label": "%s · %s @ %s  %s" % [str(title), name_text, hex, detail]})
	return out


const AIR_MISSION_LABELS := {"barrage": "轰炸", "hip-shoot": "低空扫射", "fighter-sweep": "战斗扫荡",
	"trainbusting": "破坏铁路", "interdiction": "封锁", "transport": "空运", "air-drop": "空投",
	"base-transfer": "转场"}


## 共享 UI 的空军任务菜单：只列通规规划器判定合法的（机型 × 航程内候选目标）；不判专规、不写作品名。
static func _air_mission_options(ctx: Dictionary, side: String) -> Array:
	var current: Dictionary = ctx.state
	var planes: Array = []
	var names := {}
	var enemy_ground := {}
	var enemy_planes := {}
	var friendly_hexes := {}
	var friendly_bases := {}
	var enemy_bases := {}
	for raw_unit: Variant in (current.get("units", {}) as Dictionary).values():
		if not (raw_unit is Dictionary):
			continue
		var unit: Dictionary = raw_unit
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		if str(unit.get("side", "")) == side:
			if str(unit.get("kind", "")) == "aircraft":
				if bool(unit.get("active", false)):
					planes.append(unit)
				names[str(unit.get("id", ""))] = str(unit.get("name", unit.get("id", "")))
			else:
				friendly_hexes[hex] = true
		else:
			if str(unit.get("kind", "")) == "aircraft":
				if bool(unit.get("active", false)):
					enemy_planes[hex] = true
			elif bool(unit.get("combat", false)):
				enemy_ground[hex] = true
	for raw_base: Variant in (current.get("airBases", []) if current.get("airBases", []) is Array else []):
		if not (raw_base is Dictionary):
			continue
		var base: Dictionary = raw_base
		var hex := str(base.get("hex", ""))
		if hex == "":
			continue
		if str(base.get("side", "")) == side:
			friendly_bases[hex] = true
		else:
			enemy_bases[hex] = true
	if planes.is_empty():
		return []
	var board: Dictionary = Support.board_of(ctx)
	var area: Dictionary = board.get("area", {}) if board.get("area") is Dictionary else {}
	var rail_hexes := {}
	for raw_hex: Variant in area.keys():
		var hex := str(raw_hex)
		for raw_nb: Variant in Support.neighbors_of(ctx, hex):
			if bool(Support.edge_between(ctx, hex, str(raw_nb)).get("rail", false)):
				rail_hexes[hex] = true
				break
	var out: Array = []
	var definitions: Dictionary = ctx.get("aircraftDefinitions", {}) if ctx.get("aircraftDefinitions") is Dictionary else {}
	var phase := str(current.get("phase", ""))
	var interdiction_targets: Array = []
	var targets_cb: Variant = ctx.get("airMissionTargets", null)
	if targets_cb is Callable and (targets_cb as Callable).is_valid():
		var listed: Variant = (targets_cb as Callable).call("interdiction", side)
		if listed is Array:
			interdiction_targets = (listed as Array).duplicate()
	var candidate_targets := {
		"barrage": _merge_keys(enemy_ground, enemy_bases),
		"hip-shoot": enemy_ground.keys(),
		"fighter-sweep": _merge_keys(enemy_planes, enemy_bases),
		"trainbusting": rail_hexes.keys(),
		"interdiction": interdiction_targets,
		"air-drop": _merge_keys(friendly_bases, friendly_hexes),
		"transport": friendly_bases.keys(),
		"base-transfer": friendly_bases.keys(),
	}
	var kinds := ["barrage", "hip-shoot", "fighter-sweep", "trainbusting", "interdiction",
		"air-drop", "transport", "base-transfer"]
	for kind: String in kinds:
		if kind == "hip-shoot" and phase != "movement":
			continue
		if kind == "fighter-sweep" and phase != "movement":
			continue
		var targets: Array = candidate_targets[kind]
		targets.sort()
		if targets.is_empty():
			continue
		var capable: Array = []
		for unit: Dictionary in planes:
			var def: Dictionary = definitions.get(str(unit.get("definitionId", "")), {})
			var abilities: Dictionary = def.get("airAbilities", {}) if def.get("airAbilities") is Dictionary else {}
			var need: String = str({"barrage": "canBarrage", "hip-shoot": "canHipShoot",
				"fighter-sweep": "canInitiateAirCombat", "trainbusting": "canBarrage",
				"interdiction": "canBarrage", "air-drop": "canAirDrop"}.get(kind, ""))
			if need != "" and not bool(abilities.get(need, false)):
				continue
			if kind in ["air-drop", "transport"] and float(_plane_capacity(unit, def)) <= 0.0:
				continue
			if int(def.get("rangeHexes", 0)) <= 0:
				continue
			capable.append(unit)
		if capable.is_empty():
			continue
		for target: String in targets:
			for unit: Dictionary in capable:
				var ids: Array = [str(unit.get("id", ""))]
				if AirMissionActions.plan(ctx, kind, ids, target).ok:
					out.append(_air_mission_row(kind, ids, target, names))
			if kind in ["fighter-sweep", "hip-shoot"] or capable.size() < 2:
				continue
			for i in range(capable.size()):
				for j in range(i + 1, capable.size()):
					var pair: Array = [str(capable[i].get("id", "")), str(capable[j].get("id", ""))]
					if AirMissionActions.plan(ctx, kind, pair, target).ok:
						out.append(_air_mission_row(kind, pair, target, names))
	return out


static func _plane_capacity(unit: Dictionary, definition: Dictionary) -> float:
	var raw: Variant = unit.get("transportCapacity", definition.get("transportCapacity", 0))
	if raw is int or raw is float:
		return float(raw)
	var text := str(raw)
	return text.to_float() if text.is_valid_float() else 0.0


static func _merge_keys(first: Dictionary, second: Variant) -> Array:
	var out := {}
	for key: Variant in first.keys():
		out[str(key)] = true
	if second is Dictionary:
		for key: Variant in (second as Dictionary).keys():
			out[str(key)] = true
	elif second is Array:
		for key: Variant in (second as Array):
			out[str(key)] = true
	return out.keys()


static func _air_mission_row(kind: String, ids: Array, target: String, names: Dictionary) -> Dictionary:
	var titles: Array = []
	for id: String in ids:
		titles.append(str(names.get(id, id)))
	return {"kind": kind, "aircraftIds": ids, "target": target,
		"label": "%s · %s → %s" % [str(AIR_MISSION_LABELS.get(kind, kind)), "/".join(titles), target]}


static func _consolidation_label(row: Dictionary, ctx: Dictionary) -> String:
	var keep := Support.unit_by_id(ctx.state, str(row.get("keepId", "")))
	var keep_name := str(keep.get("name", row.get("keepId", "")))
	var kind := str(row.get("kind", ""))
	if kind == "multi-step":
		var remove := Support.unit_by_id(ctx.state, str(row.get("removeId", "")))
		return "合并 · %s + %s" % [keep_name, str(remove.get("name", row.get("removeId", "")))]
	if kind == "aircraft":
		return "整编 · %s → %s" % [keep_name, str(row.get("replacementName", "同型整编"))]
	if kind in ["formation-exchange", "independent-into-formation"]:
		return "整编 · %s" % keep_name
	return "整编 · %s" % keep_name


## 通规上下文补齐：动态工事事实、规则表回调等通用缺省，不写作品名。
static func _ensure_common_context(ctx: Dictionary) -> void:
	var state: Dictionary = ctx.state
	if not ctx.has("fortAt") and not ctx.has("forts"):
		var forts := {}
		var raw: Variant = state.get("hedgehogs", {})
		if raw is Dictionary:
			for raw_hex: Variant in (raw as Dictionary).keys():
				var row: Variant = (raw as Dictionary)[raw_hex]
				if row is Dictionary:
					forts[str(raw_hex)] = row
				elif row is int or row is float:
					forts[str(raw_hex)] = {"level": int(row), "side": ""}
		ctx["forts"] = forts


static func _roll(ctx: Dictionary, cmd: String, action: Dictionary, context: Dictionary) -> Dictionary:
	var state: Dictionary = ctx.state
	var ids: Array = action.get("ids", action.get("attackers", []))
	var hex := _hex(action, context)
	var overrun := cmd == "overrun-roll" or bool(action.get("overrun", false))
	var attacker_lead := str(action.get("attackerLead", action.get("attackLead", "")))
	if attacker_lead.is_empty() and not ids.is_empty():
		attacker_lead = str(ids[0])
	var defender_lead := str(action.get("defenderLead", action.get("defenseLead", "")))
	if defender_lead.is_empty():
		for unit: Dictionary in Support.units_at(state, hex):
			if str(unit.get("side", "")) != str(ctx.actor) and unit.get("combat", false):
				defender_lead = str(unit.get("id", ""))
				break
	var defender_terrain := str(action.get("defenderTerrain", ""))
	var attacker_terrains: Variant = action.get("attackerTerrains", {})
	var attack_sp := str(action.get("attackSp", action.get("attackSource", "")))
	var defense_sp := str(action.get("defenseSp", action.get("defenseSource", "")))
	var attack_payments: Array = action.get("attackPayments", [])
	var defense_payments: Array = action.get("defensePayments", [])
	var attack_internal: Array = action.get("attackInternal", [])
	var defense_internal: Array = action.get("defenseInternal", [])
	var combat_options: Variant = action.get("options", {})
	var planned := CombatActions.roll(ctx, ids, hex, attack_sp, defense_sp, attacker_lead,
		defender_lead, attack_payments, attack_internal, defense_payments, defense_internal,
		overrun, defender_terrain, attacker_terrains if attacker_terrains is Dictionary else {},
		combat_options if combat_options is Dictionary else {})
	if planned.ok:
		var value: Dictionary = planned.value
		if value.get("patch") is Dictionary:
			var sets: Dictionary = (value.patch as Dictionary).get("stateSets", {})
			sets["combatPreview"] = {
				"hex": hex, "attackers": ids.duplicate(), "defenders": value.pending.get("defenders", []),
				"attackerLead": attacker_lead, "defenderLead": defender_lead, "overrun": overrun,
				"code": value.pending.get("code", ""), "attack": value.pending.get("attack", 0.0),
				"defense": value.pending.get("defense", 0.0), "category": value.pending.get("category", ""),
			}
			(value.patch as Dictionary)["stateSets"] = sets
	return planned


static func _after_apply(state: Dictionary, cmd: String, value: Dictionary, _patch: Dictionary,
		side: String = "", action: Dictionary = {}, retreat_unit_id: String = "") -> void:
	if cmd in ["flip-mode", "reserve-release"]:
		var unit_id := str(value.get("unitId", ""))
		if unit_id != "" and state.get("units", {}).has(unit_id):
			state.units[unit_id].erase("lastAttack")
	elif cmd == "combat-settle":
		state.erase("combatPreview")
	elif cmd == "barrage-allocate" or cmd == "barrage-losses":
		pass
	if cmd in ["breakdown-create", "breakdown-absorb"]:
		return
	if cmd == "combat-advance":
		var ids: Array = action.get("ids", []) if action.get("ids") is Array else []
		if not ids.is_empty():
			var current_phase := str(state.get("phase", state.get("cursor", {}).get("phase", "")))
			state["breakdownWindow"] = {"timing": "advanceAfterCombat", "side": side,
				"eligible": ids.duplicate(), "phase": current_phase}
		else:
			state.erase("breakdownWindow")
		return
	if cmd == "combat-retreat" and retreat_unit_id != "" \
			and (state.get("units", {}) as Dictionary).has(retreat_unit_id):
		var unit: Dictionary = state.units[retreat_unit_id]
		var owner := str(unit.get("side", side))
		var eligible: Array = []
		var previous: Variant = state.get("breakdownWindow", {})
		if previous is Dictionary and str((previous as Dictionary).get("timing", "")) == "retreatAfterCombat" \
				and str((previous as Dictionary).get("side", "")) == owner:
			eligible = ((previous as Dictionary).get("eligible", []) as Array).duplicate()
		if not eligible.has(retreat_unit_id):
			eligible.append(retreat_unit_id)
		var current_phase2 := str(state.get("phase", state.get("cursor", {}).get("phase", "")))
		state["breakdownWindow"] = {"timing": "retreatAfterCombat", "side": owner,
			"eligible": eligible, "phase": current_phase2}
		return
	state.erase("breakdownWindow")


static func _hex(action: Dictionary, context: Dictionary) -> String:
	var raw := str(action.get("hex", action.get("target", "")))
	var normalize: Variant = context.get("normalizeHex", null)
	if normalize is Callable and (normalize as Callable).is_valid():
		return str((normalize as Callable).call(raw))
	return raw