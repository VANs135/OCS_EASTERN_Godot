extends RefCounted

## L1 通规动作：空军任务 14.2f 分步流程（空战 → 拦截 → 防空 → 任务结算 → 返航）。
## 任务种类按 14.2e / 10.0 的当前环节过滤；航程、资格、防空与任务效果仍由
## `air_mission_actions.gd` 的 plan / resolve_flak / execute 提供，本文件只编排决策点。
## 所有写入都在 state 副本上完成，以 patch 返回；不读界面，不写作品或会话状态。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const AirCombat := preload("res://scripts/rules/series/air.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")

const SEGMENT_MOVEMENT := "movement"
const SEGMENT_BARRAGE := "barrage"
## §14.2e / §10.0：移动环节只列移动类任务；轰炸环节只列轰炸类任务。
const MOVEMENT_KINDS := ["hip-shoot", "transport", "air-drop", "fighter-sweep"]
const BARRAGE_KINDS := ["barrage", "trainbusting"]
const MAIN_KINDS := ["hip-shoot", "transport", "air-drop", "fighter-sweep", "barrage", "trainbusting"]

const STEP_ORDER := ["airCombat", "interception", "resolveMission", "returnToBase"]
const STEP_LABELS := {"airCombat": "空战", "interception": "拦截应答",
	"resolveMission": "任务结算", "returnToBase": "返航"}

const MAX_AIRCRAFT := 4
const SINGLE_AIRCRAFT_KINDS := ["hip-shoot", "fighter-sweep"]


## 当前是否在某环节内；移动/反应/进击阶段未设时按移动环节处理。
static func segment_of(state: Dictionary) -> String:
	var phase := str(state.get("phase", ""))
	if not phase in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]:
		return ""
	return SEGMENT_BARRAGE if str(state.get("airSegment", "")) == SEGMENT_BARRAGE else SEGMENT_MOVEMENT


static func kinds_for_segment(segment: String) -> Array:
	if segment == SEGMENT_MOVEMENT:
		return MOVEMENT_KINDS.duplicate()
	if segment == SEGMENT_BARRAGE:
		return BARRAGE_KINDS.duplicate()
	return []


static func kind_allowed(kind: String, segment: String) -> bool:
	return kinds_for_segment(segment).has(kind)


static func main_kinds() -> Array:
	return MAIN_KINDS.duplicate()


static func plane_limit(kind: String) -> int:
	return 1 if kind in SINGLE_AIRCRAFT_KINDS else MAX_AIRCRAFT


static func step_index(step: String) -> int:
	var order := ["declare", "airCombat", "interception", "flak", "resolveMission", "returnToBase"]
	return maxi(0, order.find(step))


static func combat_rating(context: Dictionary, unit: Dictionary) -> int:
	var definitions: Dictionary = _dict(context.get("aircraftDefinitions", {}))
	var definition: Dictionary = _dict(definitions.get(str(unit.get("definitionId", "")), {}))
	if bool(unit.get("reduced", false)):
		return int(definition.get("airCombatRatingBack", definition.get("airCombatRating", 0)))
	return int(definition.get("airCombatRating", 0))


## §14.3：任务格内有敌方空军基地且双方都有激活机才会发生空战；14.3c 定攻守。
static func combat_preview(context: Dictionary, side: String, plane_ids: Array, target: String) -> Dictionary:
	var state := Support.state_of(context)
	var enemy := Phase.other_side(side)
	var enemy_base := false
	for raw_base: Variant in _array(state.get("airBases", [])):
		if raw_base is Dictionary and str((raw_base as Dictionary).get("hex", "")) == target \
				and str((raw_base as Dictionary).get("side", "")) != side:
			enemy_base = true
			break
	var friendly: Array = []
	for raw_id: Variant in plane_ids:
		var unit := Support.unit_by_id(state, str(raw_id))
		if not unit.is_empty() and str(unit.get("kind", "")) == "aircraft" \
				and str(unit.get("side", "")) == side and bool(unit.get("active", false)) \
				and int(unit.get("steps", 0)) > 0:
			friendly.append(unit)
	var enemy_planes: Array = []
	for unit: Dictionary in Support.units_at(state, target):
		if str(unit.get("side", "")) != enemy or str(unit.get("kind", "")) != "aircraft":
			continue
		if bool(unit.get("active", false)) and int(unit.get("steps", 0)) > 0:
			enemy_planes.append(unit)
	var friendly_can := false
	for unit: Dictionary in friendly:
		if combat_rating(context, unit) > 0:
			friendly_can = true
			break
	var enemy_can := false
	for unit: Dictionary in enemy_planes:
		if combat_rating(context, unit) > 0:
			enemy_can = true
			break
	var possible := enemy_base and not friendly.is_empty() and not enemy_planes.is_empty() \
		and AirCombat.combat_possible(1 if friendly_can else 0, 1 if enemy_can else 0)
	var attacker := ""
	var defender := ""
	if possible:
		var swapped := AirCombat.roles_swap(1 if friendly_can else 0)
		attacker = enemy if swapped else side
		defender = side if swapped else enemy
	var detail := "目标格无敌方空军基地，不发生空战"
	if not possible:
		if not enemy_base:
			detail = "目标格无敌方空军基地，不发生空战"
		elif friendly.is_empty() or enemy_planes.is_empty():
			detail = "任一方无激活飞机，不发生空战"
		else:
			detail = "双方均为带括号空战值，不发生空战"
	else:
		detail = "发生空战：%s为攻方，%s为守方" % [
			"任务方" if attacker == side else "敌方", "敌方" if defender == enemy else "任务方"]
	return {
		"occurs": possible, "attackerSide": attacker, "defenderSide": defender,
		"enemyAirBase": enemy_base, "friendlyActiveCount": friendly.size(),
		"enemyActiveCount": enemy_planes.size(), "friendlyCanInitiate": friendly_can,
		"enemyCanInitiate": enemy_can, "detail": detail,
	}


static func new_flow(context: Dictionary, kind: String, plane_ids: Array, target: String,
		options := {}) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", state.get("phasing", "")))
	var origins := {}
	var flying: Array = []
	for raw_id: Variant in plane_ids:
		var id := str(raw_id)
		var unit := Support.unit_by_id(state, id)
		if unit.is_empty():
			continue
		origins[id] = str(unit.get("hex", ""))
		flying.append(id)
	var preview := combat_preview(context, side, flying, target)
	var flow := {
		"step": "airCombat" if bool(preview.get("occurs", false)) else "interception",
		"side": side, "phase": str(state.get("phase", "")), "kind": kind, "target": target,
		"planes": flying.duplicate(), "flying": flying.duplicate(), "origins": origins,
		"combat": preview, "airCombat": {}, "interception": {},
		"flak": {}, "outcome": {}, "options": _dict(options).duplicate(true),
		"aborted": false, "returning": [], "missionNote": "",
	}
	return Result.success(flow)


## §14.3e：空战逐轮结算（每对一轮：2 骰 + 空战值差，损失骰 5–6 追加一步）。
## 攻守双方按角色取该格内仍激活的飞机；默认各取 ACV 最高者。
static func resolve_air_combat(context: Dictionary, flow: Dictionary) -> Dictionary:
	if str(flow.get("step", "")) != "airCombat":
		return Result.failure("%s:air-step" % str(context.get("errorNamespace", "series")),
			"当前不在空战决策点")
	var state := Support.state_of(context)
	var side := str(flow.get("side", ""))
	var target := str(flow.get("target", ""))
	var enemy := Phase.other_side(side)
	var preview: Dictionary = _dict(flow.get("combat", {}))
	if not bool(preview.get("occurs", false)):
		return Result.failure("%s:air-combat" % str(context.get("errorNamespace", "series")),
			"本任务不发生空战")
	var attacker_side := str(preview.get("attackerSide", side))
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	var flow_work: Dictionary = flow.duplicate(true)
	var mission_ids: Array = []
	for raw_id: Variant in _array(flow.get("flying", [])):
		mission_ids.append(str(raw_id))
	var enemy_ids: Array = []
	var units: Dictionary = _dict(work.get("units", {}))
	for raw_id: Variant in units.keys():
		var row: Variant = units[raw_id]
		if not row is Dictionary:
			continue
		var unit: Dictionary = row
		if str(unit.get("side", "")) == enemy and str(unit.get("kind", "")) == "aircraft" \
				and str(unit.get("hex", "")) == target and bool(unit.get("active", false)) \
				and int(unit.get("steps", 0)) > 0:
			enemy_ids.append(str(raw_id))
	enemy_ids.sort()
	var attacker_is_mission := attacker_side == side
	var attacker_ids: Array = mission_ids.duplicate() if attacker_is_mission else enemy_ids.duplicate()
	var defender_ids: Array = enemy_ids.duplicate() if attacker_is_mission else mission_ids.duplicate()
	var rounds: Array = []
	var stop_reason := "oneSideOnly"
	var guard := 0
	while guard < 32:
		guard += 1
		var alive := _alive(work, attacker_ids)
		attacker_ids = alive
		var alive_def := _alive(work, defender_ids)
		defender_ids = alive_def
		if attacker_ids.is_empty() or defender_ids.is_empty():
			stop_reason = "oneSideOnly"
			break
		var capable: Array = []
		for raw_id: Variant in attacker_ids:
			if combat_rating(context, _unit(work, str(raw_id))) > 0:
				capable.append(str(raw_id))
		if capable.is_empty():
			stop_reason = "noCombatCapability"
			break
		var attacker_id := _highest_acv(context, work, capable)
		var defender_id := _highest_acv(context, work, defender_ids)
		var attacker_rating := combat_rating(context, _unit(work, attacker_id))
		var defender_rating := combat_rating(context, _unit(work, defender_id))
		var rolled := Rng.roll_dice(_dict(work.get("rng", {})), 3)
		if not rolled.ok:
			return Result.failure("%s:air-dice" % str(context.get("errorNamespace", "series")),
				"无法掷骰")
		var faces: Array = _faces(rolled)
		work["rng"] = rolled.value.get("rng", work.get("rng", {}))
		if faces.size() < 3:
			return Result.failure("%s:air-dice" % str(context.get("errorNamespace", "series")),
				"无法掷骰")
		var combat := AirCombat.air_combat_result([int(faces[0]), int(faces[1])],
			int(faces[2]), attacker_rating, defender_rating)
		var attacker_aborts := bool(combat.get("attackerAborts", false))
		var defender_aborts := bool(combat.get("defenderAborts", false))
		var returned_attacker: Array = []
		var returned_defender: Array = []
		if attacker_aborts:
			returned_attacker.append(attacker_id)
		if defender_aborts:
			returned_defender.append(defender_id)
		var step_loss_ids: Array = []
		if bool(combat.get("stepLoss", false)):
			for id: String in returned_attacker + returned_defender:
				step_loss_ids.append(id)
				_step_loss_plane(work, id, touched)
		for id: Variant in returned_attacker + returned_defender:
			var unit_id := str(id)
			var unit := _unit(work, unit_id)
			if unit.is_empty():
				continue
			unit["active"] = false
			units = _dict(work.get("units", {}))
			units[unit_id] = unit
			work["units"] = units
			touched[unit_id] = true
		# 返航者退出本场空战（已转非激活）；被摧毁者亦不再在场。
		for id: Variant in returned_attacker:
			attacker_ids.erase(str(id))
		for id: Variant in returned_defender:
			defender_ids.erase(str(id))
		var abort_side := "both"
		if attacker_aborts and not defender_aborts:
			abort_side = "attacker"
		elif defender_aborts and not attacker_aborts:
			abort_side = "defender"
		var loss_text := "损失骰 %d ⇒ 损失军力（%s）" % [int(faces[2]), "、".join(
			PackedStringArray(step_loss_ids))] if not step_loss_ids.is_empty() else "无损失"
		var round_row := {
			"round": rounds.size() + 1, "attackerAircraftId": attacker_id,
			"defenderAircraftId": defender_id, "attackerSide": attacker_side,
			"defenderSide": enemy if attacker_is_mission else side,
			"modifiedRoll": int(combat.get("total", 0)), "abortSide": abort_side,
			"returnedAttackerIds": returned_attacker.duplicate(),
			"returnedDefenderIds": returned_defender.duplicate(),
			"lossRoll": int(faces[2]), "stepLossIds": step_loss_ids.duplicate(),
			"detail": "第 %d 轮：%s 对 %s ⇒ 修正骰 %d ⇒ %s；%s" % [
				rounds.size() + 1, attacker_id, defender_id, int(combat.get("total", 0)),
				_abort_text(abort_side), loss_text],
		}
		rounds.append(round_row)
	var surviving_attacker: Array = _alive(work, attacker_ids)
	var surviving_defender: Array = _alive(work, defender_ids)
	var result := {
		"attackerSide": attacker_side, "rounds": rounds.duplicate(true),
		"survivingAttackerIds": surviving_attacker, "survivingDefenderIds": surviving_defender,
		"stopReason": stop_reason,
		"detail": "空战 %d 轮；%s" % [rounds.size(), _stop_text(stop_reason, surviving_attacker.size(),
			surviving_defender.size())],
	}
	# 任务方活着的参战机留在任务里；返航/被击毁的移出 flowing。
	var still_flying: Array = []
	for raw_id: Variant in mission_ids:
		var unit := _unit(work, str(raw_id))
		if not unit.is_empty() and int(unit.get("steps", 0)) > 0 and bool(unit.get("active", true)):
			still_flying.append(str(raw_id))
	flow_work["airCombat"] = result
	flow_work["flying"] = still_flying
	if still_flying.is_empty():
		flow_work["aborted"] = true
	# 拦截判定在后续步骤做；这里只把空战结果写回流程。
	work["airMissionFlow"] = flow_work
	var patch := Support.patch_from_work(state, work, touched, ["rng", "deadPile", "airMissionFlow"])
	var log_lines: Array = []
	for round_row: Dictionary in rounds:
		log_lines.append(str(round_row.get("detail", "")))
	log_lines.append(str(result.get("detail", "")))
	patch["logs"] = log_lines
	return Result.success({"patch": patch, "flow": flow_work, "report": result})


static func _alive(work: Dictionary, ids: Array) -> Array:
	var out: Array = []
	for raw_id: Variant in ids:
		var id := str(raw_id)
		var unit := _unit(work, id)
		if not unit.is_empty() and int(unit.get("steps", 0)) > 0 and bool(unit.get("active", false)):
			if not out.has(id):
				out.append(id)
	return out


static func _highest_acv(context: Dictionary, work: Dictionary, ids: Array) -> String:
	var best_id := ""
	var best_rating := -1
	for raw_id: Variant in ids:
		var id := str(raw_id)
		var rating := combat_rating(context, _unit(work, id))
		if rating > best_rating:
			best_rating = rating
			best_id = id
	return best_id


static func _step_loss_plane(work: Dictionary, id: String, touched: Dictionary) -> void:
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
		work["units"] = units
		touched[id] = true
		return
	unit["steps"] = steps - 1
	unit["reduced"] = true
	units[id] = unit
	work["units"] = units
	touched[id] = true


static func _abort_text(side: String) -> String:
	if side == "attacker":
		return "攻方返航"
	if side == "defender":
		return "守方返航"
	return "双方返航"


static func _stop_text(reason: String, attackers: int, defenders: int) -> String:
	var why := "一方成为该格唯一一方"
	if reason == "noCombatCapability":
		why = "双方均无可发起空战的飞机"
	elif reason == "diceExhausted":
		why = "骰面用尽"
	return "%s；存活：攻方 %d 架 / 守方 %d 架" % [why, attackers, defenders]


static func _unit(work: Dictionary, id: String) -> Dictionary:
	var units: Dictionary = _dict(work.get("units", {}))
	return _dict(units.get(id, {}))


static func _faces(rolled: Dictionary) -> Array:
	var outer := _dict(rolled.get("value", {}))
	var inner := _dict(outer.get("value", outer))
	var value: Variant = inner.get("faces", [])
	return value if value is Array else []


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []
