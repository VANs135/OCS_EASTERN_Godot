extends RefCounted

## 条款：§14.2b、§14.3d（空战前主动返航）、§14.5（拦截）、§14.6（战机扫荡）。
## 只给判定；候选枚举要读盘面（基地、激活机、任务格），由作品层按 Board 契约供数。

const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")

const AirMission := preload("res://scripts/rules/series/air_mission.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")
const AirMissionActions := preload("res://scripts/rules/series/actions/air_mission_actions.gd")


## §14.5 — 只有"会受防空影响"的任务才能被拦截，且任务格必须落在巡逻区内。
## 巡逻区是否覆盖由调用方用 §14.4c 的 `in_patrol_zone` 判好再传进来。
static func interceptable(kind: String, target_in_patrol_zone: bool) -> bool:
	if not AirMission.flak_affects(kind, true):
		return false
	return target_in_patrol_zone


## §14.5 — 一个任务只能被拦截一次。
static func may_intercept_again(already_intercepted: bool) -> bool:
	return not already_intercepted


## §14.5 — 拦截由单独一架战斗机执行，且不强制。
static func interceptor_count() -> int:
	return 1


## §14.5 — 拦截永远不会因天气规则或阶段限制被禁止。
static func interception_never_banned() -> bool:
	return true


## §14.5 — 拦截失败：回起飞的基地并变非激活。
static func interceptor_keeps_active(won: bool) -> bool:
	return won


## §14.5 — 拦截获胜的飞机不算"执行过任务"，同一阶段可再拦截别的任务。
static func interceptor_counts_as_mission() -> bool:
	return false


## §14.2b/§14.3d — 空战开始前可让某些飞机主动返航以避免空战，但至少留一架保持激活应战。
static func voluntary_return_ok(remaining_active: int) -> bool:
	return remaining_active >= 1


## §14.6 — 战机扫荡在移动环节进行。
static func sweep_segment() -> String:
	return PhaseNames.MOVEMENT


## §14.6 — 目标格必须有激活的敌方飞机。
static func sweep_target_ok(enemy_active_aircraft: int) -> bool:
	return enemy_active_aircraft > 0


## §14.6 — 同一环节内同一格可以被任意次扫荡。
static func sweep_hex_reusable() -> bool:
	return true


## §14.6 — 无论胜负，扫荡机在空战轮结束后返航，按 §14.1c 变非激活。
static func sweep_returns_inactive() -> bool:
	return true


## §14.6 — 因此每次扫荡用一架战斗机就够，多派无收益。
static func sweep_aircraft_per_mission() -> int:
	return 1


const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const AirCombat := preload("res://scripts/rules/series/air.gd")


## §14.4c — 某方巡逻区覆盖的所有格：拥有激活战斗机的空军基地（或飞机所在格）向外 10 格。
static func patrol_zone_hexes(context: Dictionary, side: String) -> Array:
	var state: Dictionary = context.get("state", {}) if context.get("state", {}) is Dictionary else {}
	var definitions: Dictionary = context.get("aircraftDefinitions", {}) if context.get("aircraftDefinitions", {}) is Dictionary else {}
	var units: Dictionary = state.get("units", {}) if state.get("units", {}) is Dictionary else {}
	var bases: Dictionary = {}
	for raw_base: Variant in (state.get("airBases", []) as Array if state.get("airBases", []) is Array else []):
		if raw_base is Dictionary and str((raw_base as Dictionary).get("side", "")) == side \
				and int((raw_base as Dictionary).get("level", 0)) > 0:
			bases[str((raw_base as Dictionary).get("hex", ""))] = true
	var sources: Array = []
	for raw_id: Variant in units.keys():
		var unit: Dictionary = units[raw_id] if units[raw_id] is Dictionary else {}
		if str(unit.get("kind", "")) != "aircraft" or str(unit.get("side", "")) != side \
				or not bool(unit.get("active", false)):
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definitionId", "")), {})
		if str(definition.get("aircraftType", "")) != "F":
			continue
		var hex := str(unit.get("hex", ""))
		if hex != "" and not sources.has(hex):
			sources.append(hex)
	# 只有“基地内驻有激活战斗机”的基地才建立巡逻区；无基地时退化为飞机所在格。
	var origins: Array = []
	for hex: String in sources:
		if bases.has(hex):
			origins.append(hex)
	if origins.is_empty():
		for raw_base: Variant in (state.get("airBases", []) as Array if state.get("airBases", []) is Array else []):
			if raw_base is Dictionary and str((raw_base as Dictionary).get("side", "")) == side \
					and int((raw_base as Dictionary).get("level", 0)) > 0:
				var base_hex := str((raw_base as Dictionary).get("hex", ""))
				for unit: Variant in units.values():
					if unit is Dictionary and str((unit as Dictionary).get("kind", "")) == "aircraft" \
							and str((unit as Dictionary).get("side", "")) == side \
							and bool((unit as Dictionary).get("active", false)) \
							and str((unit as Dictionary).get("hex", "")) == base_hex:
						var def: Dictionary = definitions.get(str((unit as Dictionary).get("definitionId", "")), {})
						if str(def.get("aircraftType", "")) == "F" or str(def.get("aircraftType", "")).contains("F"):
							origins.append(base_hex)
							break
	var out: Array = []
	var board: Dictionary = context.get("board", {}) if context.get("board", {}) is Dictionary else {}
	var raw_area: Variant = board.get("area", [])
	var area: Array = []
	if raw_area is Array:
		area = raw_area
	elif raw_area is Dictionary:
		area = (raw_area as Dictionary).keys()
	for raw_hex: Variant in area:
		var hex := str(raw_hex)
		for origin: String in origins:
			var d := _distance(context, origin, hex)
			if AirMission.in_patrol_zone(d, true):
				out.append(hex)
				break
	out.sort()
	return out


## §14.5 — 可拦截本次任务的敌方战斗机清单（每方一架；不强制）。
static func interceptor_options(context: Dictionary, side: String, kind: String, target: String) -> Array:
	var zone := patrol_zone_hexes(context, side)
	var inside := zone.has(target)
	if not interceptable(kind, inside):
		return []
	var state: Dictionary = context.get("state", {}) if context.get("state", {}) is Dictionary else {}
	var definitions: Dictionary = context.get("aircraftDefinitions", {}) if context.get("aircraftDefinitions", {}) is Dictionary else {}
	var units: Dictionary = state.get("units", {}) if state.get("units", {}) is Dictionary else {}
	var out: Array = []
	for raw_id: Variant in units.keys():
		var unit: Dictionary = units[raw_id] if units[raw_id] is Dictionary else {}
		if str(unit.get("kind", "")) != "aircraft" or str(unit.get("side", "")) != side \
				or not bool(unit.get("active", false)) or int(unit.get("steps", 1)) < 1:
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definitionId", "")), {})
		if str(definition.get("aircraftType", "")) != "F":
			continue
		var rating := _air_combat_value(unit, definition)
		if rating <= 0 or not zone.has(str(unit.get("hex", ""))):
			continue
		out.append({"id": str(raw_id), "hex": str(unit.get("hex", "")), "airCombatRating": rating,
			"name": str(unit.get("name", raw_id))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return out


## §14.5 — 拦截空战规划：拦截机为攻击方，任务机由防守方选择一架应战（默认最高空战值）；
## 拦截机获胜保持激活，失败回基地转非激活；任务机返航则整个任务中止。
static func plan_interception(context: Dictionary, interceptor_id: String, defender_id: String,
		mission_side: String, kind: String, plane_ids: Array, target: String) -> Dictionary:
	var state: Dictionary = context.get("state", {}) if context.get("state", {}) is Dictionary else {}
	var side := str(context.get("actor", ""))
	if mission_side == "" or mission_side == side:
		return Result.failure("action:intercept-mission", "拦截方须为任务方的对方")
	var zone := patrol_zone_hexes(context, side)
	if not interceptable(kind, zone.has(target)):
		return Result.failure("action:intercept-not-allowed", "该任务不在巡逻区内或不受防空影响，不能拦截")
	var mission_ctx: Dictionary = context.duplicate()
	mission_ctx["actor"] = mission_side
	var mission_plan := AirMissionActions.plan(mission_ctx, kind, plane_ids, target)
	if not mission_plan.ok:
		return Result.failure("action:intercept-mission",
			"14.5：只能拦截当前合法的空军任务（%s）" % str(mission_plan.errorMessage))
	var used: Dictionary = state.get("airInterceptions", {}) if state.get("airInterceptions", {}) is Dictionary else {}
	var mission_planes: Array = []
	for raw_plane: Variant in plane_ids:
		mission_planes.append(str(raw_plane))
	mission_planes.sort()
	var key := "%d:%s:%s:%s:%s:%s" % [int(state.get("turn", 1)), str(state.get("phase", "")),
		target, str(mission_side), kind, "|".join(mission_planes)]
	if not may_intercept_again(used.has(key)):
		return Result.failure("action:intercept-once", "14.5：一个任务只能被拦截一次")
	var allowed := false
	for row: Dictionary in interceptor_options(context, side, kind, target):
		if str(row.get("id", "")) == interceptor_id:
			allowed = true
			break
	if not allowed:
		return Result.failure("action:intercept-plane", "只能选择巡逻区内的本方激活战斗机")
	var definitions: Dictionary = context.get("aircraftDefinitions", {}) if context.get("aircraftDefinitions", {}) is Dictionary else {}
	var units: Dictionary = state.get("units", {})
	var defender: Dictionary = units.get(defender_id, {}) if units.get(defender_id, {}) is Dictionary else {}
	if defender.is_empty() or str(defender.get("side", "")) != mission_side or not plane_ids.has(defender_id):
		return Result.failure("action:intercept-defender", "14.3e-B：请选择任务飞机中一架应战")
	var interceptor: Dictionary = units.get(interceptor_id, {}) if units.get(interceptor_id, {}) is Dictionary else {}
	var attacker_rating := _air_combat_value(interceptor, definitions.get(str(interceptor.get("definitionId", "")), {}))
	var defender_rating := _air_combat_value(defender, definitions.get(str(defender.get("definitionId", "")), {}))
	if defender_rating <= 0:
		return Result.failure("action:intercept-defender", "带括号空战值的飞机不能应战")
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 3)
	if not rolled.ok:
		return Result.failure("action:intercept-dice", "无法掷骰")
	var faces: Array = _dict(_dict(rolled.value).get("value", {})).get("faces", [])
	if faces.size() < 3:
		return Result.failure("action:intercept-dice", "无法掷骰")
	work["rng"] = rolled.value.get("rng", work.get("rng", {}))
	var combat := AirCombat.air_combat_result([faces[0], faces[1]], int(faces[2]), attacker_rating, defender_rating)
	var attacker_aborts := bool(combat.get("attackerAborts", false))
	var defender_aborts := bool(combat.get("defenderAborts", false))
	var interceptor_won := defender_aborts and not attacker_aborts
	var step_loss_ids: Array = []
	if bool(combat.get("stepLoss", false)):
		if attacker_aborts:
			step_loss_ids.append(interceptor_id)
		if defender_aborts:
			step_loss_ids.append(defender_id)
		for id: String in step_loss_ids:
			_step_loss(work, id, touched)
	var interceptor_row: Dictionary = {}
	for row: Dictionary in interceptor_options(context, side, kind, target):
		if str(row.get("id", "")) == interceptor_id:
			interceptor_row = row
			break
	var hit_interceptor: Dictionary = _unit(work, interceptor_id)
	if not hit_interceptor.is_empty():
		hit_interceptor["active"] = interceptor_keeps_active(interceptor_won and not attacker_aborts)
		if not attacker_aborts or not interceptor_won:
			if not bool(hit_interceptor.get("active", false)) and str(interceptor_row.get("hex", "")) != "":
				hit_interceptor["hex"] = str(interceptor_row.get("hex", ""))
		touched[interceptor_id] = true
	if defender_aborts:
		for raw_id: Variant in plane_ids:
			var id := str(raw_id)
			var plane: Dictionary = _unit(work, id)
			if plane.is_empty():
				continue
			plane["active"] = false
			touched[id] = true
	var missions: Dictionary = _dict(work.get("airMissions", {})).duplicate(true)
	if missions.has(mission_side):
		var mission: Dictionary = _dict(missions[mission_side]).duplicate(true)
		mission["aborted"] = defender_aborts
		mission["interceptedBy"] = interceptor_id
		missions[mission_side] = mission
		work["airMissions"] = missions
	used[key] = {"interceptor": interceptor_id, "defender": defender_id, "won": interceptor_won}
	work["airInterceptions"] = used
	var report := {"interceptor": interceptor_id, "defender": defender_id, "dice": faces,
		"attackValue": attacker_rating, "defenseValue": defender_rating, "combat": combat,
		"interceptorWon": interceptor_won, "interceptorActive": bool(hit_interceptor.get("active", false)),
		"missionAborted": defender_aborts, "stepLossIds": step_loss_ids,
		"interceptorCountsAsMission": interceptor_counts_as_mission()}
	var keys := ["rng", "units", "deadPile", "airMissions", "airInterceptions"]
	var patch := Support.patch_from_work(state, work, touched, keys)
	patch.logs = ["拦截 %s：%s" % [target, "拦截机胜" if interceptor_won else "拦截机返航"]]
	return Result.success({"patch": patch, "report": report})


static func _air_combat_value(unit: Dictionary, definition: Variant) -> int:
	var def: Dictionary = definition if definition is Dictionary else {}
	if bool(unit.get("reduced", false)):
		return int(def.get("airCombatRatingBack", 0))
	return int(def.get("airCombatRating", 0))


static func _step_loss(work: Dictionary, id: String, touched: Dictionary) -> void:
	var units: Dictionary = _dict(work.get("units", {}))
	var unit: Dictionary = units.get(id, {}) if units.get(id, {}) is Dictionary else {}
	if unit.is_empty():
		return
	var steps := int(unit.get("steps", 1))
	if bool(unit.get("reduced", false)) or steps <= 1:
		var pile: Array = _array(work.get("deadPile", [])).duplicate(true)
		pile.append(unit.duplicate(true))
		work["deadPile"] = pile
		units.erase(id)
		work["units"] = units
		touched[id] = true
		return
	unit["steps"] = steps - 1
	unit["reduced"] = true
	units[id] = unit
	work["units"] = units
	touched[id] = true


static func _unit(work: Dictionary, id: String) -> Dictionary:
	var units: Dictionary = _dict(work.get("units", {}))
	return units[id] if units.get(id, {}) is Dictionary else {}


static func _distance(context: Dictionary, a: String, b: String) -> int:
	var board: Dictionary = context.get("board", {}) if context.get("board", {}) is Dictionary else {}
	if board.get("distance") is Callable:
		return int((board["distance"] as Callable).call(a, b))
	if board.has("distance"):
		var cb: Variant = board["distance"]
		if cb is Callable:
			return int((cb as Callable).call(a, b))
	return 0 if a == b else -1


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []
