extends RefCounted

## L1 通规动作：空军任务宣布计划（OCS v4.3 §10、§14；任务时段与数量以通规表为准）。
## 只读 context.state；作品专规拒绝、地图外空军盒航程与飞机定义由 context 提供。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Aircraft := preload("res://scripts/rules/series/aircraft.gd")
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
				or (kind == "fighter-sweep" and phase != Phase.MOVEMENT):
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
		source_id := "") -> Dictionary:
	var planned := plan(context, kind, plane_ids, target)
	if not planned.ok:
		return planned
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	if kind == "barrage":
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
	_set_mission(work, side, kind, plane_ids, target, outcome_obj)
	_deactivate_planes(work, plane_ids, touched)
	var other_patch := Support.patch_from_work(state, work, touched, state_keys)
	other_patch.logs = ["空军任务 %s → %s" % [kind, target]]
	return Result.success({"patch": other_patch, "result": {
		"kind": kind, "target": target, "planes": plane_ids.duplicate(), "outcome": outcome_obj}})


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