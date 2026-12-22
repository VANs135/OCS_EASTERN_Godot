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
const AirRefitActions := preload("res://scripts/rules/series/actions/air_refit_actions.gd")
const AirbaseActions := preload("res://scripts/rules/series/actions/airbase_actions.gd")
const HedgehogActions := preload("res://scripts/rules/series/actions/hedgehog_actions.gd")
const DumpBlowActions := preload("res://scripts/rules/series/actions/dump_blow_actions.gd")
const AirMissionActions := preload("res://scripts/rules/series/actions/air_mission_actions.gd")
const FuelActions := preload("res://scripts/rules/series/actions/fuel_actions.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")


static func handles(action_type: String) -> bool:
	return action_type in [
		"flip-mode", "reserve-release", "combat-preview", "combat-choose-terrain",
		"combat-roll", "overrun-roll", "combat-settle", "combat-retreat", "combat-advance",
		"barrage-preview", "barrage-fire", "barrage-allocate", "barrage-losses",
		"air-refit", "airdrop-plan", "airdrop-cancel", "airdrop-delay",
		"airbase-work", "hedgehog-work", "dump-blow", "fuel-unit",
	]


static func apply(state: Dictionary, side: String, action: Dictionary, context: Dictionary) -> Dictionary:
	var cmd := str(action.get("type", ""))
	var refusal := _phase_refusal(state, side, action)
	if not refusal.is_empty():
		return Result.failure("series:phase-action", refusal)
	var planned := _plan(state, side, cmd, action, context)
	if not planned.ok:
		return planned
	var value: Variant = planned.value
	if value is Dictionary and (value as Dictionary).get("patch") is Dictionary:
		var patch: Dictionary = (value as Dictionary)["patch"]
		_apply_patch_to_work(state, patch)
		_after_apply(state, cmd, value, patch)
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
	var upserts: Dictionary = patch.get("unitUpserts", {}) if patch.get("unitUpserts") is Dictionary else {}
	if not upserts.is_empty():
		var aircraft: Dictionary = state.get("aircraft", {}) if state.get("aircraft") is Dictionary else {}
		var off_map: Variant = state.get("airOffMap", null)
		var moved := {}
		for raw_id: Variant in upserts.keys():
			var id := str(raw_id)
			var row: Dictionary = upserts[raw_id]
			if aircraft.has(id) and aircraft[id] is Dictionary:
				(aircraft[id] as Dictionary).merge(row, true)
				moved[raw_id] = true
			elif off_map is Dictionary and (off_map as Dictionary).has(id) \
					and (off_map as Dictionary)[id] is Dictionary:
				((off_map as Dictionary)[id] as Dictionary).merge(row, true)
				moved[raw_id] = true
			elif off_map is Array:
				for piece: Variant in off_map:
					if piece is Dictionary and str((piece as Dictionary).get("id", "")) == id:
						(piece as Dictionary).merge(row, true)
						moved[raw_id] = true
						break
		if not moved.is_empty():
			var rest := upserts.duplicate(true)
			for raw_id: Variant in moved.keys():
				rest.erase(raw_id)
			var copy: Dictionary = patch.duplicate(true)
			copy["unitUpserts"] = rest
			Support.apply_patch_to_work(state, copy)
			return
	Support.apply_patch_to_work(state, patch)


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
	return Result.failure("series:action", "未识别的通规动作：%s" % cmd)


## 共享 UI 菜单数据：由 L1 规划器给出当前合法动作，共享 UI 只渲染不判规则。
static func options(state: Dictionary, side: String, context: Dictionary) -> Dictionary:
	var ctx := context.duplicate()
	ctx["actor"] = side
	if not (ctx.get("state") is Dictionary):
		ctx["state"] = state
	_ensure_common_context(ctx)
	var current: Dictionary = ctx.state
	var out := {"airRefit": [], "airdropPlans": [], "dumpBlows": [], "work": [], "fuelUnits": []}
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
			if not Fuel.needs_fuel(unit, side):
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
	return out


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
	var planned := CombatActions.roll(ctx, ids, hex, attack_sp, defense_sp, attacker_lead,
		defender_lead, attack_payments, attack_internal, defense_payments, defense_internal,
		overrun, defender_terrain, attacker_terrains if attacker_terrains is Dictionary else {})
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


static func _after_apply(state: Dictionary, cmd: String, value: Dictionary, _patch: Dictionary) -> void:
	if cmd in ["flip-mode", "reserve-release"]:
		var unit_id := str(value.get("unitId", ""))
		if unit_id != "" and state.get("units", {}).has(unit_id):
			state.units[unit_id].erase("lastAttack")
	elif cmd == "combat-settle":
		state.erase("combatPreview")
	elif cmd == "barrage-allocate" or cmd == "barrage-losses":
		pass


static func _hex(action: Dictionary, context: Dictionary) -> String:
	var raw := str(action.get("hex", action.get("target", "")))
	var normalize: Variant = context.get("normalizeHex", null)
	if normalize is Callable and (normalize as Callable).is_valid():
		return str((normalize as Callable).call(raw))
	return raw