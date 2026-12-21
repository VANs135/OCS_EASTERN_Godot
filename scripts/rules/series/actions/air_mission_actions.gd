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
	"trainbusting": "canBarrage", "air-drop": "canAirDrop"}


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
		"airWeather": str(weather.get("air", ""))}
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
	for raw_id: Variant in plane_ids:
		var id := str(raw_id)
		var unit: Dictionary = _dict(units.get(id, {}))
		if str(unit.get("kind", "")) != "aircraft" or str(unit.get("side", "")) != side \
				or unit.get("active", false) != true or int(unit.get("steps", 0)) < 1 or legs.has(id):
			return Result.failure(_code(context, "air-roster"), "仅可选择不同的本方激活飞机")
		var definition: Dictionary = _dict(definitions.get(str(unit.get("definitionId", "")), {}))
		var capability := str(CAPABILITY.get(kind, ""))
		var heavy_cargo := kind in ["air-drop", "transport"]
		var capacity: Variant = definition.get("transportCapacity", null)
		if (not capability.is_empty() and _dict(definition.get("airAbilities", {})).get(capability, false) != true) \
				or (heavy_cargo and (capacity == null or float(capacity) <= 0)) \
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
	var cargo := _array(options.get("cargo", []))
	if not cargo.is_empty() and not (kind in ["transport", "air-drop"]):
		return Result.failure(_code(context, "air-cargo"), "只有空运或空投任务可携带货物")
	var cargo_check := _validate_cargo(context, kind, plane_ids, target, cargo)
	if not cargo_check.ok:
		return cargo_check
	var work: Dictionary = state.duplicate(true)
	var touched := {}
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
		var costs: Array = _array(table.get("cost", []))
		if column >= costs.size():
			return Result.failure(_code(context, "barrage-table"), "轰炸表缺少对应列")
		var cost := int(costs[column]) + Missions.bombing_supply_cost()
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
		var definitions := _dict(context.get("aircraftDefinitions", {}))
		for raw_id: Variant in plane_ids:
			var id := str(raw_id)
			var unit: Dictionary = Support.unit_by_id(work, id)
			var definition: Dictionary = _dict(definitions.get(str(unit.get("definitionId", "")), {}))
			var distance := int(Support.distance_between(context, str(unit.get("hex", "")), target))
			var normal := int(definition.get("rangeHexes", 0))
			unit["hex"] = target
			unit["box"] = ""
			touched[id] = true
			if kind == "base-transfer":
				var fighter: bool = str(definition.get("aircraftType", "")).contains("F")
				unit["active"] = Aircraft.transfer_keeps_active(fighter, distance <= normal)
			outcome_obj = {"movedTo": target, "distance": distance}
		if kind == "transport" and not cargo.is_empty():
			var carried := _deploy_cargo(work, cargo, target, side, touched, options, true)
			carried["movedTo"] = target
			outcome_obj = carried
			state_keys.append("dumps")
	elif kind == "air-drop":
		var dropped: Array = []
		for raw_id: Variant in plane_ids:
			var id := str(raw_id)
			var unit: Dictionary = Support.unit_by_id(work, id)
			var definition: Dictionary = _dict(_dict(context.get("aircraftDefinitions", {})).get(
				str(unit.get("definitionId", "")), {}))
			var capacity := float(definition.get("transportCapacity", 0))
			if capacity > 0:
				dropped.append({"plane": id, "capacity": capacity})
		outcome_obj = {"target": target, "dropped": dropped}
		if not cargo.is_empty():
			outcome_obj["cargo"] = _deploy_cargo(work, cargo, target, side, touched, options, false)
			state_keys.append("deadPile")
			state_keys.append("dumps")
	if not (kind in ["barrage", "hip-shoot", "base-transfer"]):
		_deactivate_planes(work, plane_ids, touched)
	_set_mission(work, side, kind, plane_ids, target, outcome_obj)
	var other_patch := Support.patch_from_work(state, work, touched, state_keys)
	other_patch.logs = ["空军任务 %s → %s" % [kind, target]]
	return Result.success({"patch": other_patch, "result": {
		"kind": kind, "target": target, "planes": plane_ids.duplicate(), "outcome": outcome_obj}})


## §14.4 — 防空结算（任务执行后掷 2d6，修正后 ≥11 命中；再掷 1 骰查任务损失表）。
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
		keys.append("units")
	var flak_log: Dictionary = _dict(work.get("airFlak", {})).duplicate(true)
	flak_log[side] = report.duplicate(true)
	work["airFlak"] = flak_log
	keys.append("airFlak")
	var patch := Support.patch_from_work(state, work, touched, keys)
	patch.logs = ["防空 %s：%s（2d6 %s %+d）" % [target, "命中" if hit else "未命中", str(dice), drm]]
	return Result.success({"patch": patch, "report": report})


## §14.10b：空投战斗单位须提前两回合登记投放计划；只读 state，返回新 airDropPlans 表。
static func plan_airdrop(state: Dictionary, side: String, target: String, turn: int,
		turns_advance := 2) -> Dictionary:
	if side == "" or target == "":
		return Result.failure("series:airdrop-plan", "空投计划须指定方与目标格")
	var plans: Dictionary = {}
	var raw_plans: Variant = state.get("airDropPlans", {})
	if raw_plans is Dictionary:
		plans = (raw_plans as Dictionary).duplicate(true)
	var rows: Array = []
	var raw_rows: Variant = plans.get(side, [])
	if raw_rows is Array:
		rows = (raw_rows as Array).duplicate(true)
	var ready_turn := turn + maxi(1, turns_advance)
	var replaced := false
	for row: Variant in rows:
		if row is Dictionary and str((row as Dictionary).get("target", "")) == target \
				and int((row as Dictionary).get("readyTurn", 0)) >= turn:
			(row as Dictionary)["readyTurn"] = mini(int((row as Dictionary).get("readyTurn", ready_turn)), ready_turn)
			replaced = true
			break
	if not replaced:
		rows.append({"target": target, "readyTurn": ready_turn})
	plans[side] = rows
	return Result.success({"airDropPlans": plans, "readyTurn": ready_turn})


static func airdrop_ready(state: Dictionary, side: String, target: String, turn: int) -> bool:
	var raw_plans: Variant = state.get("airDropPlans", {})
	if not (raw_plans is Dictionary):
		return false
	var raw_rows: Variant = (raw_plans as Dictionary).get(side, [])
	if not (raw_rows is Array):
		return false
	for row: Variant in raw_rows:
		if row is Dictionary and str((row as Dictionary).get("target", "")) == target \
				and int((row as Dictionary).get("readyTurn", 0)) <= turn:
			return true
	return false


static func _validate_cargo(context: Dictionary, kind: String, plane_ids: Array, target: String,
		cargo: Array) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	if cargo.is_empty():
		return Result.success({"capacity": 0.0, "load": 0.0})
	var definitions := _dict(context.get("aircraftDefinitions", {}))
	var capacity := 0.0
	var origins: Array = []
	for raw_id: Variant in plane_ids:
		var plane := Support.unit_by_id(state, str(raw_id))
		var definition: Dictionary = _dict(definitions.get(str(plane.get("definitionId", "")), {}))
		var cap := float(definition.get("transportCapacity", 0))
		if cap > 0:
			capacity += cap
			var origin := str(plane.get("hex", ""))
			if origin != "" and not origins.has(origin):
				origins.append(origin)
	var load := 0.0
	var has_combat_cargo := false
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
		has_combat_cargo = true
		load += maxf(1.0, float(unit.get("printedRe", 1.0)))
	if capacity <= 0 or load > capacity + 0.001:
		return Result.failure(_code(context, "air-cargo"), "货物超过运输机容量（%.2f / %.2f）" % [load, capacity])
	if kind == "air-drop" and has_combat_cargo:
		var turn := int(context.get("turn", state.get("turn", 1)))
		if not airdrop_ready(state, side, target, turn):
			return Result.failure(_code(context, "airdrop-plan"), "空投战斗单位须提前两回合登记投放计划（14.10b）")
	return Result.success({"capacity": capacity, "load": load})


static func _deploy_cargo(work: Dictionary, cargo: Array, target: String, side: String,
		touched: Dictionary, options: Dictionary, unconditional: bool) -> Dictionary:
	var deployed: Array = []
	var destroyed: Array = []
	var results: Array = []
	var tokens_ok := 0
	var friendly := bool(options.get("friendly", _friendly_ground_at(work, target, side)))
	var closed := bool(options.get("closed", false))
	var glider := bool(options.get("glider", false))
	var terrain_drm := int(options.get("optionalTerrainDrm", 0))
	for raw_item: Variant in cargo:
		if not (raw_item is Dictionary):
			continue
		var item: Dictionary = raw_item
		var success := true
		var row := {"item": item.duplicate(true)}
		if not unconditional:
			var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 2)
			var faces: Array = _array(_dict(_dict(rolled.value).get("value", {})).get("faces", []))
			if not rolled.ok or faces.size() < 2:
				success = false
				row["success"] = false
			else:
				work["rng"] = rolled.value.get("rng", work.get("rng", {}))
				var total := int(faces[0]) + int(faces[1])
				var threshold := Missions.air_transport_threshold(friendly, closed)
				var checked := Missions.air_transport_success(total, friendly, closed,
					side == "soviet", glider, terrain_drm)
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


static func _distance(context: Dictionary, unit: Dictionary, target: String) -> int:
	var hex := str(unit.get("hex", ""))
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