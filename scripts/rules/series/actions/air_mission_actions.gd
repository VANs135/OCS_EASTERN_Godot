extends RefCounted

## L1 通规动作：空军任务宣布计划（OCS v4.3 §10、§14；任务时段与数量以通规表为准）。
## 只读 context.state；作品专规拒绝、地图外空军盒航程与飞机定义由 context 提供。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Aircraft := preload("res://scripts/rules/series/aircraft.gd")
const AirCombat := preload("res://scripts/rules/series/air.gd")
const Missions := preload("res://scripts/rules/series/air_mission.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const BarrageActions := preload("res://scripts/rules/series/actions/barrage_actions.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")

const CAPABILITY := {"barrage": "canBarrage", "hip-shoot": "canHipShoot", "fighter-sweep": "canInitiateAirCombat",
	"trainbusting": "canBarrage", "interdiction": "canBarrage", "air-drop": "canAirDrop"}


static func plan(context: Dictionary, kind: String, plane_ids: Array, target: String) -> Dictionary:
	var state := Support.state_of(context)
	var segment := Missions.mission_segment(kind)
	var side := str(context.get("actor", state.get("phasing", "")))
	var phase := str(state.get("phase", ""))
	var pending: Variant = state.get("pending", {})
	var pending_empty: bool = pending is Dictionary and (pending as Dictionary).is_empty()
	if kind == "hip-shoot" and phase != Phase.MOVEMENT:
		return Result.failure(_code(context, "air-phase"), "14.7d：低空扫射只在移动阶段执行")
	if not Aircraft.mission_phase_ok(phase) or segment.is_empty() or kind in ["interception", "strafing"] \
			or not pending_empty:
		return Result.failure(_code(context, "air-window"), "当前不可宣布该类空军任务")
	if plane_ids.is_empty() or plane_ids.size() > Missions.mission_aircraft_limit() \
			or (kind in ["fighter-sweep", "hip-shoot"] and plane_ids.size() != 1):
		return Result.failure(_code(context, "air-roster"), "请选择符合任务数量限制的飞机")
	var weather: Dictionary = _dict(state.get("weather", {}))
	var details := {"side": side, "phase": phase, "kind": kind.replace("-", "_"),
		"airWeather": str(weather.get("air", weather.get("flight", ""))),
		"aircraftIds": plane_ids.duplicate(), "target": target}
	var veto := _veto(context, details)
	if not veto.ok:
		return veto
	if veto.value != null:
		return Result.failure(str(veto.value.get("code", _code(context, "air-mission"))),
			str(veto.value.get("message", "本次空军任务被规则拒绝")))
	var refusal: Variant = _mission_refusal(context, details)
	if refusal != null:
		if refusal is Dictionary:
			return Result.failure(str((refusal as Dictionary).get("code", _code(context, "air-mission"))),
				str((refusal as Dictionary).get("message", "本次空军任务被专规拒绝")))
		return Result.failure(_code(context, "air-mission"), "本次空军任务被规则拒绝")
	if str(details.airWeather) == "none" or not _target_allowed(context, side, kind, target):
		return Result.failure(_code(context, "air-target"), "当前飞行天气或任务对象不允许本次行动")
	if kind == "hip-shoot" and not _has_correct_spotter(context, side, target):
		return Result.failure(_code(context, "air-spotter"),
			"14.7d：低空扫射须有与目标相邻的友方战斗单位担任观察员")
	var definitions: Dictionary = _dict(context.get("aircraftDefinitions", {}))
	var units: Dictionary = _dict(state.get("units", {}))
	var legs := {}
	var transfer_active := 0
	var to_box := _box_target(context, target)
	for raw_id: Variant in plane_ids:
		var id := str(raw_id)
		var unit: Dictionary = _dict(units.get(id, {}))
		if str(unit.get("kind", "")) != "aircraft" or str(unit.get("side", "")) != side \
				or unit.get("active", false) != true or int(unit.get("steps", 0)) < 1 or legs.has(id):
			return Result.failure(_code(context, "air-roster"), "仅可选择不同的本方激活飞机")
		var definition: Dictionary = _dict(definitions.get(str(unit.get("definitionId", "")), {}))
		var capability := str(CAPABILITY.get(kind, ""))
		var heavy_cargo := kind in ["air-drop", "transport"]
		var capacity := _plane_capacity(unit, definition)
		if (not capability.is_empty() and _dict(definition.get("airAbilities", {})).get(capability, false) != true) \
				or (heavy_cargo and capacity <= 0) \
				or (kind == "fighter-sweep" and phase != Phase.MOVEMENT) \
				or not _phase_ability_ok(definition, phase):
			return Result.failure(_code(context, "air-capability"), "所选机型或阶段不支持本任务")
		var normal := int(definition.get("rangeHexes", 0))
		var used := _distance(context, unit, target)
		var maximum := Aircraft.transfer_range(normal) if kind == "base-transfer" else normal
		if used < 0 or used > maximum:
			return Result.failure(_code(context, "air-range"),
				"%s 超出航程（%d / %d）" % [str(unit.get("name", id)), used, maximum])
		legs[id] = {"distance": used, "maximum": maximum}
		if kind == "base-transfer":
			var fighter := str(definition.get("aircraftType", "")).contains("F")
			var active := Aircraft.transfer_keeps_active(fighter, used <= normal)
			legs[id]["activeOnArrival"] = active
			if active and str(unit.get("hex", "")) != target:
				transfer_active += 1
	# 14.2a / 14.11：按整批到达后的状态检查，在防空掷骰和修改飞机之前拒绝超限。
	var landing := _callable(context, "transferLanding")
	if kind == "base-transfer" and not to_box and landing.is_valid():
		var verified: Dictionary = landing.call(side, target, transfer_active)
		if not verified.ok:
			return verified
	return Result.success({"aircraft": legs, "target": target, "kind": kind, "segment": segment})


## 执行一次已通过宣布校验的空军任务：轰炸走轰炸表/付款/结果码落盘，其余任务记录任务并置飞机非激活；
## 运输破坏额外在目标格放置本方标记。全部写入都在 state.duplicate(true) 工作副本上完成，以 patch 返回。
static func execute(context: Dictionary, kind: String, plane_ids: Array, target: String,
		source_id := "", options: Dictionary = {}) -> Dictionary:
	var planned := plan(context, kind, plane_ids, target)
	if not planned.ok:
		return planned
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var cargo := _array(options.get("cargo", [])).duplicate(true)
	if not cargo.is_empty() and not (kind in ["transport", "air-drop"]):
		return Result.failure(_code(context, "air-cargo"), "只有空运或空投任务可携带货物")
	var cargo_check := _inspect_cargo(context, kind, plane_ids, target, cargo, options)
	if not cargo_check.ok:
		return cargo_check
	cargo = _array(cargo_check.value.get("cargo", cargo))
	var cargo_losses := _array(cargo_check.value.get("destroyed", []))
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	if not cargo_losses.is_empty():
		_destroy_cargo_in_work(work, cargo_losses, side, touched)
	if kind in ["barrage", "hip-shoot"]:
		var strength := 0.0
		var definitions := _dict(context.get("aircraftDefinitions", {}))
		for raw_id: Variant in plane_ids:
			var id := str(raw_id)
			var unit: Dictionary = Support.unit_by_id(state, id)
			var definition: Dictionary = _dict(definitions.get(str(unit.get("definitionId", "")), {}))
			strength += float(definition.get("barrageStrengthBack", 0) if unit.get("reduced", false) \
				else definition.get("barrageStrength", 0))
		var table := _barrage_table(context)
		var columns: Array = _array(table.get("columns", []))
		var column := BarrageResolution.match_row_index(columns, int(roundi(strength)))
		if table.is_empty() or column < 0 or column >= columns.size():
			return Result.failure(_code(context, "barrage-table"), "轰炸表缺少对应列")
		var cost := 0
		if not context.get("freeAirMissions", false):
			var costs: Array = _array(table.get("cost", []))
			if column >= costs.size():
				return Result.failure(_code(context, "barrage-table"), "轰炸表缺少对应列")
			cost = int(costs[column]) + Missions.bombing_supply_cost()
			var payer_hex := str(Support.unit_by_id(state, str(plane_ids[0])).get("hex", target))
			var paid := BarrageActions.pay_work(context, work, cost, payer_hex, "", source_id, touched)
			if not paid.ok:
				return paid
		var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 2)
		if not rolled.ok:
			return Result.failure(_code(context, "barrage-dice"), "无法掷骰")
		var dice: Array = _array(_dict(rolled.value.get("value", {})).get("faces", []))
		if dice.size() < 2:
			return Result.failure(_code(context, "barrage-dice"), "无法掷骰")
		work["rng"] = rolled.value.get("rng", work.get("rng", {}))
		var grid: Array = _array(table.get("grid", []))
		var row_index := int(dice[0]) + int(dice[1]) - 2
		if row_index < 0 or row_index >= grid.size() or column >= _array(grid[row_index]).size():
			return Result.failure(_code(context, "barrage-table"), "轰炸表缺少对应结果")
		var outcome := str(_array(grid[row_index])[column])
		var hedgehog := 0
		var fort_cb := _callable(context, "fortLevel")
		if fort_cb.is_valid():
			hedgehog = int(fort_cb.call(target))
		var applied := BarrageActions.apply_code_to_work(work, outcome, target,
			Phase.other_side(side), "air", hedgehog, true, touched)
		if not applied.ok:
			return applied
		var report: Dictionary = applied.value
		report["strength"] = strength
		report["column"] = column
		report["dice"] = dice
		report["cost"] = cost
		report["kind"] = kind
		_set_mission(work, side, kind, plane_ids, target, report)
		_deactivate_planes(work, plane_ids, touched)
		var patch := Support.patch_from_work(state, work, touched, ["rng", "deadPile", "airMissions"])
		patch.logs = ["空军轰炸 %s：%s（%s）" % [target, outcome, str(dice)]]
		return Result.success({"patch": patch, "result": report})
	var outcome_obj: Variant = {}
	var state_keys := ["airMissions"]
	if kind == "interdiction":
		var strength := 0.0
		var definitions := _dict(context.get("aircraftDefinitions", {}))
		for raw_id: Variant in plane_ids:
			var id := str(raw_id)
			var unit: Dictionary = Support.unit_by_id(state, id)
			var definition: Dictionary = _dict(definitions.get(str(unit.get("definitionId", "")), {}))
			strength += float(definition.get("barrageStrengthBack", 0) if unit.get("reduced", false) \
				else definition.get("barrageStrength", 0))
		var table := _facility_table(context)
		var columns: Array = _array(table.get("columns", []))
		var column := BarrageResolution.match_row_index(columns, int(roundi(strength)))
		if table.is_empty() or column < 0 or column >= columns.size():
			return Result.failure(_code(context, "barrage-table"), "设施轰炸表缺少对应列")
		var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 1)
		if not rolled.ok:
			return Result.failure(_code(context, "barrage-dice"), "无法掷骰")
		var dice: Array = _array(_dict(rolled.value.get("value", {})).get("faces", []))
		if dice.is_empty():
			return Result.failure(_code(context, "barrage-dice"), "无法掷骰")
		work["rng"] = rolled.value.get("rng", work.get("rng", {}))
		var grid: Array = _array(table.get("grid", []))
		var row_index := int(dice[0]) - 1
		if row_index < 0 or row_index >= grid.size() or column >= _array(grid[row_index]).size():
			return Result.failure(_code(context, "barrage-table"), "设施轰炸表缺少对应结果")
		var code := str(_array(grid[row_index])[column]).strip_edges()
		var succeeded := false
		if code != "-":
			var parsed := BarrageResolution.facility_code(code)
			if not parsed.ok:
				return parsed
			succeeded = bool(parsed.value.get("trainbusting", false))
		var report := {"code": code, "success": succeeded, "dice": dice, "column": column,
			"strength": strength, "kind": kind}
		state_keys.append("rng")
		if succeeded:
			var placed: Dictionary = {}
			for raw_marker: Variant in _array(work.get("markers", [])):
				if raw_marker is Dictionary and str((raw_marker as Dictionary).get("kind", "")) == "interdiction" \
						and str((raw_marker as Dictionary).get("hex", "")) == target \
						and str((raw_marker as Dictionary).get("side", "")) == side:
					placed = raw_marker
					break
			if placed.is_empty():
				var marker := {"id": "interdiction:%s:air" % target, "kind": "interdiction",
					"hex": target, "side": side, "cause": "airMission"}
				var markers: Array = _array(work.get("markers", [])).duplicate(true)
				markers.append(marker)
				work["markers"] = markers
				state_keys.append("markers")
				report["marker"] = str(marker.id)
			else:
				report["marker"] = str(placed.get("id", ""))
		outcome_obj = report
	if kind == "trainbusting":
		if not Support.area_has(context, target):
			return Result.failure(_code(context, "trainbusting-hex"), "无效目标格")
		var existing: Dictionary = {}
		for raw_marker: Variant in _array(work.get("markers", [])):
			if raw_marker is Dictionary and str(raw_marker.get("kind", "")) == "trainbusting" \
					and str(raw_marker.get("hex", "")) == target:
				existing = raw_marker
				break
		if existing.is_empty():
			var marker := {"id": "trainbusting:%s:air" % target, "kind": "trainbusting",
				"hex": target, "side": side, "cause": "airMission"}
			var markers: Array = _array(work.get("markers", [])).duplicate(true)
			markers.append(marker)
			work["markers"] = markers
			outcome_obj = marker
			state_keys.append("markers")
		else:
			outcome_obj = existing.duplicate(true)
	if kind == "fighter-sweep":
		var defender: Dictionary = {}
		var defender_hex := ""
		for raw_id: Variant in _dict(work.get("units", {})).keys():
			var candidate: Dictionary = _dict(_dict(work.get("units", {})).get(raw_id, {}))
			if str(candidate.get("side", "")) == side or str(candidate.get("kind", "")) != "aircraft" \
					or not bool(candidate.get("active", false)) or str(candidate.get("hex", "")) != target:
				continue
			if defender.is_empty() or _air_combat_value(context, candidate) > _air_combat_value(context, defender):
				defender = candidate
				defender_hex = str(raw_id)
		if defender.is_empty():
			return Result.failure(_code(context, "air-sweep"), "目标格没有可交战的敌方激活飞机")
		var attacker: Dictionary = Support.unit_by_id(work, str(plane_ids[0]))
		var attack_value := _air_combat_value(context, attacker)
		var defense_value := _air_combat_value(context, defender)
		if attack_value <= 0:
			return Result.failure(_code(context, "air-sweep"), "带括号空战值的飞机不能发起空战")
		var combat_dice := _roll_three(work)
		if combat_dice.size() < 3:
			return Result.failure(_code(context, "air-dice"), "无法掷骰")
		var combat := AirCombat.air_combat_result([combat_dice[0], combat_dice[1]], int(combat_dice[2]),
			attack_value, defense_value)
		if bool(combat.get("stepLoss", false)):
			if bool(combat.get("defenderAborts", false)):
				_step_loss_plane(work, defender_hex, side, touched)
			elif bool(combat.get("attackerAborts", false)):
				_step_loss_plane(work, str(plane_ids[0]), side, touched)
		if bool(combat.get("defenderAborts", false)):
			var hit: Dictionary = Support.unit_by_id(work, defender_hex)
			if not hit.is_empty():
				hit["active"] = false
				touched[defender_hex] = true
		outcome_obj = combat
		state_keys.append("deadPile")
	elif kind in ["base-transfer", "transport"]:
		var to_box := _box_target(context, target)
		for raw_id: Variant in plane_ids:
			var id := str(raw_id)
			var unit: Dictionary = Support.unit_by_id(work, id)
			var leg: Dictionary = planned.value.aircraft[id]
			unit["hex"] = "" if to_box else target
			unit["box"] = "air" if to_box else ""
			touched[id] = true
			if kind == "base-transfer":
				unit["active"] = leg.activeOnArrival
			outcome_obj = {"movedTo": target, "distance": leg.distance}
		if kind == "transport":
			if not cargo.is_empty():
				var carried := _deploy_cargo(context, work, cargo, target, side, touched, options, true)
				carried["movedTo"] = target
				if not cargo_losses.is_empty():
					carried["cargoLosses"] = cargo_losses.duplicate(true)
				outcome_obj = carried
				state_keys.append("dumps")
			elif not cargo_losses.is_empty():
				outcome_obj["cargoLosses"] = cargo_losses.duplicate(true)
			if not cargo.is_empty() or not cargo_losses.is_empty():
				state_keys.append("deadPile")
	elif kind == "air-drop":
		var dropped: Array = []
		for raw_id: Variant in plane_ids:
			var id := str(raw_id)
			var unit: Dictionary = Support.unit_by_id(work, id)
			var definition: Dictionary = _dict(_dict(context.get("aircraftDefinitions", {})).get(
				str(unit.get("definitionId", "")), {}))
			var capacity := _plane_capacity(unit, definition)
			if capacity > 0:
				dropped.append({"plane": id, "capacity": capacity})
		outcome_obj = {"target": target, "dropped": dropped}
		if not cargo_losses.is_empty():
			outcome_obj["cargoLosses"] = cargo_losses.duplicate(true)
		if not cargo.is_empty():
			outcome_obj["cargo"] = _deploy_cargo(context, work, cargo, target, side, touched, options, false)
			state_keys.append("dumps")
		if not cargo.is_empty() or not cargo_losses.is_empty():
			state_keys.append("deadPile")
		_consume_drop_plans(work, side, cargo, cargo_losses)
		state_keys.append("airDropPlans")
	if not (kind in ["barrage", "hip-shoot", "base-transfer"]):
		_deactivate_planes(work, plane_ids, touched)
	_set_mission(work, side, kind, plane_ids, target, outcome_obj)
	var other_patch := Support.patch_from_work(state, work, touched, state_keys)
	other_patch.logs = ["空军任务 %s → %s" % [kind, target]]
	return Result.success({"patch": other_patch, "result": {
		"kind": kind, "target": target, "planes": plane_ids.duplicate(), "outcome": outcome_obj}})


## §14.4 — 防空结算（任务执行前掷 2d6，修正后 ≥11 命中；再掷 1 骰查任务损失表）。
## 上下文可注入 flakContext(kind, plane_ids, target) 返回：
##   inEnemyPatrolZone / targetHasHQ / airBaseLevel / baseIsAirstrip / printedFlakValue / missionHasFighter
## 或直接在 options 中给出同名字段；未受影响的任务原样返回（不掷骰、不改状态）。
static func resolve_flak(context: Dictionary, kind: String, plane_ids: Array, target: String,
		options: Dictionary = {}) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var facts := options.duplicate(true)
	var cb := _callable(context, "flakContext")
	if cb.is_valid():
		var supplied: Variant = cb.call(kind, plane_ids, target)
		if supplied is Dictionary:
			var merged: Dictionary = (supplied as Dictionary).duplicate(true)
			merged.merge(facts, true)
			facts = merged
	var in_patrol := bool(facts.get("inEnemyPatrolZone", facts.get("inPatrolZone", false)))
	if not Missions.flak_affects(kind, in_patrol):
		return Result.success({"patch": {}, "report": {"applies": false, "mission": kind, "target": target}})
	var definitions := _dict(context.get("aircraftDefinitions", {}))
	var ratings: Array = []
	var mission_has_fighter := bool(facts.get("missionHasFighter", false))
	for raw_id: Variant in plane_ids:
		var id := str(raw_id)
		var unit := Support.unit_by_id(state, id)
		var definition: Dictionary = _dict(definitions.get(str(unit.get("definitionId", "")), {}))
		var fighter: bool = str(definition.get("aircraftType", "")).contains("F")
		mission_has_fighter = mission_has_fighter or fighter
		var strength := float(definition.get("barrageStrengthBack", 0) if bool(unit.get("reduced", false)) \
			else definition.get("barrageStrength", 0))
		ratings.append(strength)
	var drm_input := {
		"aircraftCount": plane_ids.size(),
		"targetHasHQ": bool(facts.get("targetHasHQ", false)),
		"airBaseLevel": int(facts.get("airBaseLevel", 0)),
		"baseIsAirstrip": bool(facts.get("baseIsAirstrip", false)),
		"printedFlakValue": int(facts.get("printedFlakValue", 0)),
		"inEnemyPatrolZone": in_patrol,
		"missionHasFighter": mission_has_fighter,
		"trainbustingInPatrolZone": bool(facts.get("trainbustingInPatrolZone", false)),
	}
	var drm := Missions.flak_drm(drm_input)
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 2)
	if not rolled.ok:
		return Result.failure(_code(context, "air-flak-dice"), "无法掷骰")
	var dice: Array = _array(_dict(rolled.value.get("value", {})).get("faces", []))
	if dice.size() < 2:
		return Result.failure(_code(context, "air-flak-dice"), "无法掷骰")
	work["rng"] = rolled.value.get("rng", work.get("rng", {}))
	var hit := Missions.flak_hits(dice, drm)
	var report := {"applies": true, "mission": kind, "target": target, "drm": drm, "drmInput": drm_input,
		"dice": dice, "hit": hit, "lossAircraftId": "", "lossDie": 0, "candidates": []}
	var keys := ["rng"]
	if hit:
		var loss_roll := Rng.roll_dice(_dict(work.get("rng", {})), 1)
		var loss_faces: Array = _array(_dict(_dict(loss_roll.value).get("value", {})).get("faces", []))
		if not loss_roll.ok or loss_faces.is_empty():
			return Result.failure(_code(context, "air-flak-dice"), "无法掷骰")
		work["rng"] = loss_roll.value.get("rng", work.get("rng", {}))
		var loss_die := int(loss_faces[0])
		var candidates: Array = AirCombat.flak_loss_candidates(ratings, loss_die)
		if candidates.is_empty():
			candidates = [0]
		var chosen := int(options.get("lossIndex", candidates[0]))
		if not candidates.has(chosen):
			chosen = int(candidates[0])
		var victim_id := str(plane_ids[chosen])
		report["lossDie"] = loss_die
		report["candidates"] = candidates
		report["lossAircraftId"] = victim_id
		_step_loss_plane(work, victim_id, side, touched)
		keys.append("deadPile")
	var flak_log: Dictionary = _dict(work.get("airFlak", {})).duplicate(true)
	flak_log[side] = report.duplicate(true)
	work["airFlak"] = flak_log
	keys.append("airFlak")
	var patch := Support.patch_from_work(state, work, touched, keys)
	patch.logs = ["防空 %s：%s（2d6 %s %+d）" % [target, "命中" if hit else "未命中", str(dice), drm]]
	return Result.success({"patch": patch, "report": report})


## §14.10b：空投战斗单位须在 Air Aircraft Refit Phase 登记，绑定具体单位、目标格和指定回合；
## 须提前至少两回合，且同一单位同一时间只能属于一个 Drop Plan。
static func plan_airdrop(state: Dictionary, side: String, unit_id: String, target: String, turn: int,
		turns_advance := 2) -> Dictionary:
	if str(state.get("phase", "")) != Phase.AIRCRAFT_REFIT:
		return Result.failure("series:airdrop-phase", "空投计划只能在飞机整备阶段登记（14.10b）")
	if side == "" or unit_id == "" or target == "":
		return Result.failure("series:airdrop-plan", "空投计划须指定方、空投单位与目标格")
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or str(unit.get("side", "")) != side or str(unit.get("kind", "")) != "ground" \
			or not bool(unit.get("combat", true)):
		return Result.failure("series:airdrop-plan", "只能为本方地面战斗单位登记空投计划")
	var plans := _plans_copy(state)
	for raw_side: Variant in plans.keys():
		var raw_rows: Variant = plans[raw_side]
		if not (raw_rows is Array):
			continue
		for row: Variant in (raw_rows as Array):
			if row is Dictionary and str((row as Dictionary).get("unitId", "")) == unit_id:
				return Result.failure("series:airdrop-plan-exists",
					"14.10b：同一单位同一时间只能属于一个空投计划")
	var rows: Array = []
	if plans.get(side, []) is Array:
		rows = (plans.get(side, []) as Array).duplicate(true)
	var ready_turn := turn + maxi(2, turns_advance)
	var row := {"unitId": unit_id, "target": target, "readyTurn": ready_turn}
	rows.append(row)
	plans[side] = rows
	return Result.success({"airDropPlans": plans, "readyTurn": ready_turn, "row": row.duplicate(true)})


## §14.10c：整备阶段可取消本回合全部或部分空投计划；取消后计划消失，重画须从零起算。
static func cancel_airdrop(state: Dictionary, side: String, unit_id: String) -> Dictionary:
	if str(state.get("phase", "")) != Phase.AIRCRAFT_REFIT:
		return Result.failure("series:airdrop-phase", "空投计划只能在飞机整备阶段取消（14.10c）")
	var plans := _plans_copy(state)
	var rows: Array = (plans.get(side, []) as Array).duplicate(true) if plans.get(side, []) is Array else []
	var kept: Array = []
	var removed: Array = []
	for row: Variant in rows:
		if row is Dictionary and (unit_id == "" or str((row as Dictionary).get("unitId", "")) == unit_id):
			removed.append(row)
		else:
			kept.append(row)
	if removed.is_empty():
		return Result.failure("series:airdrop-plan", "没有可取消的空投计划")
	if kept.is_empty():
		plans.erase(side)
	else:
		plans[side] = kept
	return Result.success({"airDropPlans": plans, "removed": removed})


## §14.10c：整备阶段可将全部或部分空投计划推迟到下一回合，仍保持同一单位与同一目标格。
static func delay_airdrop(state: Dictionary, side: String, unit_id: String, turn: int) -> Dictionary:
	if str(state.get("phase", "")) != Phase.AIRCRAFT_REFIT:
		return Result.failure("series:airdrop-phase", "空投计划只能在飞机整备阶段推迟（14.10c）")
	var plans := _plans_copy(state)
	if not (plans.get(side, []) is Array):
		return Result.failure("series:airdrop-plan", "没有可推迟的空投计划")
	var rows: Array = (plans.get(side, []) as Array).duplicate(true)
	var changed := false
	for row: Variant in rows:
		if row is Dictionary and (unit_id == "" or str((row as Dictionary).get("unitId", "")) == unit_id):
			(row as Dictionary)["readyTurn"] = maxi(int((row as Dictionary).get("readyTurn", 0)), turn) + 1
			changed = true
	if not changed:
		return Result.failure("series:airdrop-plan", "没有可推迟的空投计划")
	plans[side] = rows
	return Result.success({"airDropPlans": plans, "rows": rows})


static func airdrop_ready(state: Dictionary, side: String, target: String, unit_id: String, turn: int) -> bool:
	var raw_plans: Variant = state.get("airDropPlans", {})
	if not (raw_plans is Dictionary):
		return false
	var raw_rows: Variant = (raw_plans as Dictionary).get(side, [])
	if not (raw_rows is Array):
		return false
	for row: Variant in raw_rows:
		if row is Dictionary and str((row as Dictionary).get("unitId", "")) == unit_id \
				and str((row as Dictionary).get("target", "")) == target \
				and int((row as Dictionary).get("readyTurn", 0)) <= turn:
			return true
	return false


static func _plans_copy(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get("airDropPlans", {})
	return (raw as Dictionary).duplicate(true) if raw is Dictionary else {}


static func _plane_capacity(unit: Dictionary, definition: Dictionary) -> float:
	if bool(unit.get("reduced", false)):
		var back: Variant = definition.get("transportCapacityBack", null)
		if back == null:
			back = definition.get("transportCapacity", null)
		return maxf(0.0, _to_float(back))
	return maxf(0.0, _to_float(definition.get("transportCapacity", null)))


static func _to_float(value: Variant) -> float:
	if value == null:
		return 0.0
	if value is float or value is int:
		return float(value)
	if value is String and (value as String).is_valid_float():
		return float(value)
	return 0.0


static func _cargo_item_load(state: Dictionary, item: Dictionary) -> float:
	if item.has("tokens"):
		return maxf(0.0, float(int(item.get("tokens", 0))))
	var unit := Support.unit_by_id(state, str(item.get("unitId", "")))
	if unit.is_empty():
		return 0.0
	return maxf(1.0, _to_float(unit.get("printedRe", 1.0)))


## 校验并整理货物：按当前（可能已受防空减员）飞机容量重算；§14.4g 容量下降时
## 优先按玩家选择销毁超量部分（options.cargoLosses），未给选择则仅销毁最小必要量。
static func _inspect_cargo(context: Dictionary, kind: String, plane_ids: Array, target: String,
		cargo: Array, options: Dictionary = {}) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	if cargo.is_empty():
		return Result.success({"capacity": 0.0, "load": 0.0, "cargo": [], "destroyed": []})
	var definitions := _dict(context.get("aircraftDefinitions", {}))
	var capacity := 0.0
	var origins: Array = []
	for raw_id: Variant in plane_ids:
		var plane := Support.unit_by_id(state, str(raw_id))
		var definition: Dictionary = _dict(definitions.get(str(plane.get("definitionId", "")), {}))
		var cap := _plane_capacity(plane, definition)
		if cap > 0:
			capacity += cap
			var origin := str(plane.get("hex", ""))
			if origin != "" and not origins.has(origin):
				origins.append(origin)
	var load := 0.0
	for raw_item: Variant in cargo:
		if not (raw_item is Dictionary):
			return Result.failure(_code(context, "air-cargo"), "货物格式无效")
		var item: Dictionary = raw_item
		if item.has("tokens"):
			var tokens := int(item.get("tokens", 0))
			if tokens <= 0:
				return Result.failure(_code(context, "air-cargo"), "补给吨数必须为正")
			load += float(tokens)
			continue
		var unit_id := str(item.get("unitId", ""))
		var unit := Support.unit_by_id(state, unit_id)
		if unit.is_empty() or str(unit.get("side", "")) != side or str(unit.get("kind", "")) != "ground" \
				or not bool(unit.get("combat", true)):
			return Result.failure(_code(context, "air-cargo"), "只能装载本方地面战斗单位或补给")
		if not origins.has(str(unit.get("hex", ""))):
			return Result.failure(_code(context, "air-cargo"), "货物须与运输机位于同一出发格")
		load += maxf(1.0, _to_float(unit.get("printedRe", 1.0)))
	var after_flak := bool(options.get("afterFlak", false))
	var limit := capacity
	if after_flak:
		# §14.4g：取整有利于货物存活（1T 降到 1/2T 时 1T 仍可存活）。
		limit = float(int(ceil(capacity - 0.000001)))
	var destroyed: Array = []
	var kept: Array = cargo.duplicate(true)
	if capacity <= 0 or load > limit + 0.001:
		if not after_flak:
			return Result.failure(_code(context, "air-cargo"), "货物超过运输机容量（%.2f / %.2f）" % [load, capacity])
		var reduced := _apply_flak_cargo_losses(state, kept, load, limit, options)
		if not reduced.ok:
			return reduced
		kept = _array(reduced.value.get("cargo", []))
		destroyed = _array(reduced.value.get("destroyed", []))
		load = float(reduced.value.get("load", 0.0))
	var has_combat_cargo := false
	for raw_item: Variant in kept:
		if raw_item is Dictionary and (raw_item as Dictionary).has("unitId"):
			has_combat_cargo = true
	if kind == "air-drop" and has_combat_cargo:
		if str(state.get("phase", "")) != Phase.MOVEMENT:
			return Result.failure(_code(context, "air-phase"), "14.10b：战斗单位空投只能在移动阶段执行")
		var turn := int(context.get("turn", state.get("turn", 1)))
		for raw_item: Variant in kept:
			if not (raw_item is Dictionary) or not (raw_item as Dictionary).has("unitId"):
				continue
			var uid := str((raw_item as Dictionary).get("unitId", ""))
			if not airdrop_ready(state, side, target, uid, turn):
				return Result.failure(_code(context, "airdrop-plan"),
					"空投战斗单位须提前两回合在整备阶段登记对应单位与目标格的投放计划（14.10b）")
	return Result.success({"capacity": capacity, "limit": limit, "load": load,
		"cargo": kept, "destroyed": destroyed})


static func _apply_flak_cargo_losses(state: Dictionary, cargo: Array, load: float, limit: float,
		options: Dictionary) -> Dictionary:
	var kept: Array = cargo.duplicate(true)
	var destroyed: Array = []
	var requested := _array(options.get("cargoLosses", []))
	if not requested.is_empty():
		for raw_req: Variant in requested:
			var req: Dictionary = raw_req if raw_req is Dictionary else {}
			var uid := str(req.get("unitId", raw_req if raw_req is String else ""))
			if uid != "":
				for index in range(kept.size() - 1, -1, -1):
					var row: Dictionary = kept[index]
					if str(row.get("unitId", "")) == uid:
						destroyed.append(row.duplicate(true))
						kept.remove_at(index)
			elif req.has("tokens"):
				var want := int(req.get("tokens", 0))
				var left := maxi(0, want)
				for index in range(kept.size() - 1, -1, -1):
					if left <= 0:
						break
					var row: Dictionary = kept[index]
					if not row.has("tokens"):
						continue
					var have := int(row.get("tokens", 0))
					var take := mini(have, left)
					if take <= 0:
						continue
					destroyed.append({"tokens": take})
					left -= take
					if have - take > 0:
						row["tokens"] = have - take
					else:
						kept.remove_at(index)
		var remaining := 0.0
		for row: Dictionary in kept:
			remaining += _cargo_item_load(state, row)
		if remaining > limit + 0.001:
			return Result.failure("series:air-cargo",
				"14.4g：防空后货载仍超过容量（%.2f / %.2f），须选择销毁超量货物" % [remaining, limit])
		return Result.success({"cargo": kept, "destroyed": destroyed, "load": remaining})
	var excess := load - limit
	for index in range(kept.size() - 1, -1, -1):
		if excess <= 0.001:
			break
		var row: Dictionary = kept[index]
		if row.has("tokens"):
			var have := int(row.get("tokens", 0))
			var take := mini(have, int(ceil(excess - 0.000001)))
			if take <= 0:
				continue
			destroyed.append({"tokens": take})
			excess -= float(take)
			if have - take > 0:
				row["tokens"] = have - take
			else:
				kept.remove_at(index)
		else:
			destroyed.append(row.duplicate(true))
			excess -= _cargo_item_load(state, row)
			kept.remove_at(index)
	if excess > 0.001:
		return Result.failure("series:air-cargo", "14.4g：防空后货载超过容量且无法销毁")
	var remaining := 0.0
	for row: Dictionary in kept:
		remaining += _cargo_item_load(state, row)
	return Result.success({"cargo": kept, "destroyed": destroyed, "load": remaining})


static func _destroy_cargo_in_work(work: Dictionary, losses: Array, side: String, touched: Dictionary) -> void:
	var units: Dictionary = _dict(work.get("units", {}))
	var pile: Array = _array(work.get("deadPile", [])).duplicate(true)
	for raw: Variant in losses:
		if not (raw is Dictionary):
			continue
		var item: Dictionary = raw
		var uid := str(item.get("unitId", ""))
		if uid == "" or not units.has(uid) or not (units.get(uid) is Dictionary):
			continue
		var unit: Dictionary = units[uid]
		pile.append(unit.duplicate(true))
		units.erase(uid)
		touched[uid] = true
	work["units"] = units
	work["deadPile"] = pile


static func _consume_drop_plans(work: Dictionary, side: String, cargo: Array, cargo_losses: Array) -> void:
	var units_used: Array = []
	for raw: Variant in cargo:
		if raw is Dictionary and str((raw as Dictionary).get("unitId", "")) != "":
			units_used.append(str((raw as Dictionary).get("unitId", "")))
	for raw: Variant in cargo_losses:
		if raw is Dictionary and str((raw as Dictionary).get("unitId", "")) != "":
			units_used.append(str((raw as Dictionary).get("unitId", "")))
	if units_used.is_empty():
		return
	var plans := _plans_copy(work)
	if not (plans.get(side, []) is Array):
		return
	var kept: Array = []
	for row: Variant in (plans.get(side, []) as Array):
		if row is Dictionary and units_used.has(str((row as Dictionary).get("unitId", ""))):
			continue
		kept.append(row)
	if kept.is_empty():
		plans.erase(side)
	else:
		plans[side] = kept
	work["airDropPlans"] = plans


static func _deploy_cargo(context: Dictionary, work: Dictionary, cargo: Array, target: String, side: String,
		touched: Dictionary, options: Dictionary, unconditional: bool) -> Dictionary:
	var deployed: Array = []
	var destroyed: Array = []
	var results: Array = []
	var tokens_ok := 0
	var friendly := bool(options.get("friendly", _friendly_ground_at(work, target, side)))
	var closed := bool(options.get("closed", false))
	var glider := bool(options.get("glider", false))
	var terrain_drm := int(options.get("optionalTerrainDrm", 0))
	var side_drm := 0
	var side_cb := _callable(context, "airdropSideDrm")
	if side_cb.is_valid():
		side_drm = int(side_cb.call(side))
	for raw_item: Variant in cargo:
		if not (raw_item is Dictionary):
			continue
		var item: Dictionary = raw_item
		var success := true
		var row := {"item": item.duplicate(true)}
		if not unconditional:
			var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 2)
			if not rolled.ok:
				success = false
				row["success"] = false
			else:
				var faces: Array = _array(_dict(rolled.value.get("value", {})).get("faces", []))
				if faces.size() < 2:
					success = false
					row["success"] = false
				else:
					work["rng"] = rolled.value.get("rng", work.get("rng", {}))
					var total := int(faces[0]) + int(faces[1])
					var threshold := Missions.air_transport_threshold(friendly, closed)
					var checked := Missions.air_transport_success(total, friendly, closed,
						side_drm, glider, terrain_drm)
					success = bool(checked.success)
					row["dice"] = faces
					row["threshold"] = threshold
					row["modified"] = checked.modified
					row["success"] = success
		if item.has("tokens"):
			var tokens := int(item.get("tokens", 0))
			if success:
				tokens_ok += tokens
				var dumps: Dictionary = _dict(work.get("dumps", {})).duplicate(true)
				var key := "air:%s:%s" % [side, target]
				var dump: Dictionary = _dict(dumps.get(key, {"side": side, "hex": target, "tokens": 0})).duplicate(true)
				dump["tokens"] = int(dump.get("tokens", 0)) + tokens
				dumps[key] = dump
				work["dumps"] = dumps
			results.append(row)
			continue
		var unit_id := str(item.get("unitId", ""))
		var units: Dictionary = _dict(work.get("units", {})).duplicate(true)
		var unit: Dictionary = _dict(units.get(unit_id, {})).duplicate(true)
		if unit.is_empty():
			results.append(row)
			continue
		if success:
			unit["hex"] = target
			unit["active"] = false
			units[unit_id] = unit
			work["units"] = units
			touched[unit_id] = true
			deployed.append(unit_id)
		else:
			var pile: Array = _array(work.get("deadPile", [])).duplicate(true)
			pile.append(unit.duplicate(true))
			work["deadPile"] = pile
			units.erase(unit_id)
			work["units"] = units
			touched[unit_id] = true
			destroyed.append(unit_id)
		results.append(row)
	return {"deployed": deployed, "destroyed": destroyed, "tokens": tokens_ok, "results": results}


static func _friendly_ground_at(work: Dictionary, target: String, side: String) -> bool:
	for unit: Dictionary in Support.units_at(work, target):
		if str(unit.get("side", "")) == side and str(unit.get("kind", "")) == "ground":
			return true
	return false


static func _air_combat_value(context: Dictionary, unit: Dictionary) -> int:
	var definition: Dictionary = _dict(_dict(context.get("aircraftDefinitions", {})).get(
		str(unit.get("definitionId", "")), {}))
	if bool(unit.get("reduced", false)):
		return int(definition.get("airCombatRatingBack", 0))
	return int(definition.get("airCombatRating", 0))


static func _roll_three(work: Dictionary) -> Array:
	var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 3)
	if not rolled.ok:
		return []
	var faces: Array = _array(_dict(rolled.value.get("value", {})).get("faces", []))
	work["rng"] = rolled.value.get("rng", work.get("rng", {}))
	return faces


static func _step_loss_plane(work: Dictionary, id: String, side: String, touched: Dictionary) -> void:
	var units: Dictionary = _dict(work.get("units", {}))
	var unit: Dictionary = _dict(units.get(id, {}))
	if unit.is_empty():
		return
	var steps := int(unit.get("steps", 1))
	if bool(unit.get("reduced", false)) or steps <= 1:
		var pile: Array = _array(work.get("deadPile", [])).duplicate(true)
		pile.append(unit.duplicate(true))
		work["deadPile"] = pile
		units.erase(id)
		touched[id] = true
		return
	unit["steps"] = steps - 1
	unit["reduced"] = true
	units[id] = unit
	touched[id] = true


static func _set_mission(work: Dictionary, side: String, kind: String, plane_ids: Array,
		target: String, outcome: Variant) -> void:
	var missions: Dictionary = _dict(work.get("airMissions", {})).duplicate(true)
	missions[side] = {"kind": kind, "planes": plane_ids.duplicate(), "target": target, "outcome": outcome}
	work["airMissions"] = missions


static func _deactivate_planes(work: Dictionary, plane_ids: Array, touched: Dictionary) -> void:
	for raw_id: Variant in plane_ids:
		var id := str(raw_id)
		var unit: Dictionary = Support.unit_by_id(work, id)
		if not unit.is_empty():
			unit["active"] = false
			touched[id] = true


static func _barrage_table(context: Dictionary) -> Dictionary:
	var cb := _callable(context, "barrageTable")
	if not cb.is_valid():
		return {}
	var table: Variant = cb.call("barrage")
	return table if table is Dictionary else {}


## §14.8a — 设施轰炸表（封锁/运输破坏等对设施任务共用）；无表返回空字典。
static func _facility_table(context: Dictionary) -> Dictionary:
	var cb := _callable(context, "barrageTable")
	if not cb.is_valid():
		return {}
	var table: Variant = cb.call("facility")
	return table if table is Dictionary else {}


static func _box_target(context: Dictionary, target: String) -> bool:
	return target != "" and target == str(context.get("airBoxTarget", ""))


static func _distance(context: Dictionary, unit: Dictionary, target: String) -> int:
	var hex := str(unit.get("hex", ""))
	if _box_target(context, target):
		var to_box := _callable(context, "airBoxDistance")
		return int(to_box.call(unit, hex)) if hex != "" and to_box.is_valid() else -1
	if hex != "":
		return Support.distance_between(context, hex, target)
	if str(unit.get("box", "")) == "":
		return -1
	var cb := _callable(context, "airBoxDistance")
	if not cb.is_valid():
		return -1
	return int(cb.call(unit, target))


static func _phase_ability_ok(definition: Dictionary, phase: String) -> bool:
	var abilities := _dict(definition.get("airAbilities", {}))
	var special := _array(definition.get("specialAbilities", []))
	if phase == Phase.REACTION:
		if abilities.has("missionInReactionPhase") and not bool(abilities.get("missionInReactionPhase", true)):
			return false
		if special.has("noReactionPhaseMission"):
			return false
	elif phase == Phase.EXPLOITATION:
		if abilities.has("missionInExploitationPhase") and not bool(abilities.get("missionInExploitationPhase", true)):
			return false
		if special.has("noExploitationPhaseMission"):
			return false
	return true


static func _has_correct_spotter(context: Dictionary, side: String, target: String) -> bool:
	var state := Support.state_of(context)
	for raw_neighbor: Variant in Support.neighbors_of(context, target):
		var neighbor := str(raw_neighbor)
		for unit: Dictionary in Support.units_at(state, neighbor):
			if str(unit.get("side", "")) != side or not bool(unit.get("combat", false)):
				continue
			var kind := str(unit.get("kind", ""))
			if kind in ["landingCraft", "landing-craft", "landing_craft"] \
					or bool(unit.get("onLandingCraft", false)) \
					or bool(unit.get("loadedOnLandingCraft", false)) \
					or bool(unit.get("inLandingCraft", false)):
				continue
			return true
	return false


static func _target_allowed(context: Dictionary, side: String, kind: String, target: String) -> bool:
	if _box_target(context, target):
		return kind == "base-transfer"
	if kind == "interdiction":
		var hook := _callable(context, "airMissionTargetAllowed")
		return hook.is_valid() and bool(hook.call(side, kind, target))
	if not Support.area_has(context, target):
		return false
	var state := Support.state_of(context)
	var friendly_base := false
	var enemy_base := false
	for raw_base: Variant in _array(state.get("airBases", [])):
		if not (raw_base is Dictionary):
			continue
		var base: Dictionary = raw_base
		if str(base.get("hex", "")) == target:
			friendly_base = friendly_base or str(base.get("side", "")) == side
			enemy_base = enemy_base or str(base.get("side", "")) != side
	var enemy_ground := false
	var enemy_active_plane := false
	for unit: Dictionary in Support.units_at(state, target):
		if str(unit.get("side", "")) == side:
			continue
		enemy_ground = enemy_ground or bool(unit.get("combat", false))
		enemy_active_plane = enemy_active_plane or (str(unit.get("kind", "")) == "aircraft" and bool(unit.get("active", false)))
	match kind:
		"transport", "base-transfer":
			return friendly_base
		"barrage":
			return enemy_ground or enemy_base
		"hip-shoot":
			return enemy_ground
		"air-drop":
			return not enemy_ground
		"fighter-sweep":
			return enemy_base and enemy_active_plane
		"trainbusting":
			for raw_neighbor: Variant in Support.neighbors_of(context, target):
				var neighbor := str(raw_neighbor)
				if Support.edge_between(context, target, neighbor).get("rail", false) == true:
					return true
	return false


static func _code(context: Dictionary, key: String) -> String:
	return "%s:%s" % [str(context.get("errorNamespace", "series")), key]


static func _callable(context: Dictionary, key: String) -> Callable:
	var value: Variant = context.get(key, null)
	if value is Callable and (value as Callable).is_valid():
		return value
	return Callable()


static func _mission_refusal(context: Dictionary, details: Dictionary) -> Variant:
	var cb := _callable(context, "missionRefusal")
	if not cb.is_valid():
		return null
	return cb.call(details)


static func _veto(context: Dictionary, details: Dictionary) -> Dictionary:
	var compiled: Variant = context.get("compiled", {})
	if compiled is Dictionary and not (compiled as Dictionary).is_empty():
		return Compiled.veto(compiled, "airMission", details)
	return Result.success(null)


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []
