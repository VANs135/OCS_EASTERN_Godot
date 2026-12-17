extends RefCounted

## TTW 3.2b–3.2d：方面军空军集团军、任务格距离与编组限制。
## 3.2b 的“方面军边界内”由玩家在苏军增援阶段划定的运行时边界判定；
## 未划边界时该条件不启用，`fronts[].front/posture` 与 Air Army HQ 名称仍可用，
## 3.2c/3.2d 的距离、编组、Regrouping 限制可执行。

const RANGE_LIMIT := 15
const AIR_ARMY_HQ := "air-army-hq"
const CampaignPosture := preload("res://works/third-winter/rules/campaign_posture.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")


static func _definitions(data: Dictionary) -> Dictionary:
	return data.get("view", {}).get("catalog", {}).get("definitions", {})


static func _name(unit: Dictionary, definitions: Dictionary) -> String:
	var entry: Variant = definitions.get(str(unit.get("definition", "")))
	if entry is Dictionary:
		return str((entry as Dictionary).get("name", ""))
	return ""


## 从 “Sov IL.2 17th Air Army” 解析 17；无条纹返回 0。
static func army_number(unit: Dictionary, definitions: Dictionary) -> int:
	var regex := RegEx.new()
	regex.compile("(\\d+)(?:st|nd|rd|th)?\\s+Air\\s+Army")
	var found := regex.search(_name(unit, definitions))
	return int(found.get_string(1)) if found else 0


## 从 “Sov 3 Ukr Front - 17th Air Army” / “Sov HQ 1st Ukr Front” 解析方面军序号。
static func front_number(unit: Dictionary, definitions: Dictionary) -> int:
	var regex := RegEx.new()
	regex.compile("(\\d+)(?:st|nd|rd|th)?\\s+[A-Za-z]+\\s+Front")
	var found := regex.search(_name(unit, definitions))
	return int(found.get_string(1)) if found else 0


static func _units(state: Dictionary) -> Dictionary:
	var opening: Variant = state.get("opening")
	if opening is Dictionary:
		var nested: Variant = (opening as Dictionary).get("units")
		if nested is Dictionary:
			return nested
	var top: Variant = state.get("units")
	return top if top is Dictionary else {}


## 战役状态把飞机放在 state.opening.pieces；08 等旧状态仍可能在顶层。
static func _pieces(state: Dictionary) -> Array:
	var opening: Variant = state.get("opening")
	if opening is Dictionary:
		var nested: Variant = (opening as Dictionary).get("pieces")
		if nested is Array:
			return nested
	var top: Variant = state.get("pieces")
	return top if top is Array else []


static func air_army_hqs(state: Dictionary, side: String) -> Array:
	var result := []
	for unit: Dictionary in _units(state).values():
		if str(unit.get("side", "")) == side and str(unit.get("kind", "")) == AIR_ARMY_HQ:
			result.append(unit)
	return result


static func front_hqs(state: Dictionary, side: String) -> Array:
	var result := []
	for unit: Dictionary in _units(state).values():
		if str(unit.get("side", "")) == side and str(unit.get("hqKind", "")) == "front":
			result.append(unit)
	return result


## 某 Air Army 的军部与所属方面军 HQ（按名称里的方面军序号配对）。
static func own_hqs(state: Dictionary, data: Dictionary, side: String, army: int) -> Array:
	var definitions := _definitions(data)
	var result := []
	var front := 0
	for hq: Dictionary in air_army_hqs(state, side):
		if army_number(hq, definitions) == army:
			result.append(hq)
			front = front_number(hq, definitions)
	for hq: Dictionary in front_hqs(state, side):
		if front > 0 and front_number(hq, definitions) == front:
			result.append(hq)
	return result


static func _neighbors(data: Dictionary) -> Dictionary:
	return data.get("view", {}).get("mapGraph", {}).get("neighbors", {})


static func distance(data: Dictionary, from_hex: String, to_hex: String, limit: int = RANGE_LIMIT + 1) -> int:
	if from_hex == "" or to_hex == "":
		return 9999
	if from_hex == to_hex:
		return 0
	var neighbors := _neighbors(data)
	var frontier: Array = [from_hex]
	var seen := {from_hex: true}
	var depth := 0
	while not frontier.is_empty() and depth < limit:
		depth += 1
		var next: Array = []
		for hex: String in frontier:
			for raw: Variant in (neighbors.get(hex, []) as Array):
				var step := str(raw)
				if seen.has(step):
					continue
				if step == to_hex:
					return depth
				seen[step] = true
				next.append(step)
		frontier = next
	return 9999


static func _nearest_hq_distance(state: Dictionary, data: Dictionary, side: String,
		army: int, target: String) -> int:
	var pool := own_hqs(state, data, side, army) if army > 0 else []
	if pool.is_empty():
		pool = air_army_hqs(state, side) + front_hqs(state, side)
	var best := 9999
	for hq: Dictionary in pool:
		best = mini(best, distance(data, str(hq.get("hex", "")), target))
	return best


## 3.2c：任务格距允许的 HQ ≤15 格。
static func range_error(state: Dictionary, data: Dictionary, actor: String,
		target: String, aircraft_ids: Array) -> String:
	var definitions := _definitions(data)
	if air_army_hqs(state, actor).is_empty() and front_hqs(state, actor).is_empty():
		return ""
	var pieces := {}
	for piece: Dictionary in _pieces(state):
		pieces[str(piece.get("id", ""))] = piece
	for id: String in aircraft_ids:
		var piece: Dictionary = pieces.get(id, {})
		var army := army_number(piece, definitions)
		if _nearest_hq_distance(state, data, actor, army, target) > RANGE_LIMIT:
			return "air_mission_range"
	return ""


## 3.2d：不同 Air Army 的带条纹飞机不得同任务混编；独立飞机不限。
static func mix_error(state: Dictionary, data: Dictionary, aircraft_ids: Array) -> String:
	var definitions := _definitions(data)
	var pieces := {}
	for piece: Dictionary in _pieces(state):
		pieces[str(piece.get("id", ""))] = piece
	var armies := {}
	for id: String in aircraft_ids:
		var army := army_number(pieces.get(id, {}), definitions)
		if army > 0:
			armies[army] = true
	return "air_mission_mix" if armies.size() > 1 else ""


## 3.2d：Regrouping 方面军的飞机不得执行 Barrage 表任务（设施表不受限）。
## 本战役层只有 Barrage 表，因此一律拦截。
static func regrouping_error(state: Dictionary, data: Dictionary, aircraft_ids: Array) -> String:
	var definitions := _definitions(data)
	var pieces := {}
	for piece: Dictionary in _pieces(state):
		pieces[str(piece.get("id", ""))] = piece
	var postures := {}
	for front: Dictionary in (state.get("campaign", {}).get("fronts", []) as Array):
		postures[int(front.get("front", 0))] = str(front.get("posture", ""))
	for id: String in aircraft_ids:
		var piece: Dictionary = pieces.get(id, {})
		var army := army_number(piece, definitions)
		if army <= 0:
			continue
		var front := 0
		for hq: Dictionary in air_army_hqs(state, str(piece.get("side", ""))):
			if army_number(hq, definitions) == army:
				front = front_number(hq, definitions)
				break
		if front > 0 and str(postures.get(front, "")) == "regrouping":
			return "air_mission_regrouping"
	return ""


## 2.2c：轴心 Barrage/Fighter Sweep/Trainbusting 的任务格距 Luftflotte HQ ≤60 格。
static func axis_range_error(state: Dictionary, data: Dictionary, target: String) -> String:
	var pool := []
	for unit: Dictionary in _units(state).values():
		if str(unit.get("side", "")) == "axis" and str(unit.get("kind", "")) == "luftflotte-hq" \
				and str(unit.get("hex", "")) != "" and not bool(unit.get("deadPile", false)):
			pool.append(unit)
	if pool.is_empty():
		return ""
	for hq: Dictionary in pool:
		if distance(data, str(hq.get("hex", "")), target, 61) <= 60:
			return ""
	return "air_mission_luftflotte_range"


static func mission_error(state: Dictionary, data: Dictionary, actor: String, target: String,
		aircraft_ids: Array, hip_shoot: bool = false) -> String:
	# 3.2 整节只约束苏军方面军空军；轴心飞机不受 15 格与 Air Army 编组限制，
	# 但受 2.2c 的 Luftflotte HQ 60 格任务范围限制（2.2c 仅列 Barrage/Fighter Sweep/
	# Trainbusting，2.2f 将 Hip Shoot 单列，故低空扫射不受 60 格限制）。
	if actor != "soviet":
		if actor == "axis" and not hip_shoot:
			return axis_range_error(state, data, target)
		return ""
	if hip_shoot:
		return "air_mission_hip_shoot"
	var range := range_error(state, data, actor, target, aircraft_ids)
	if range != "":
		return range
	var mix := mix_error(state, data, aircraft_ids)
	if mix != "":
		return mix
	return regrouping_error(state, data, aircraft_ids)


## 3.2b：Air Army HQ 只能在本方移动阶段重新放置；落点须在本图、在该空军集团军
## 所属方面军边界内、无敌方战斗单位、距最近“有正常抽象补给的轴心战斗单位”≥5 格。
static func check_move(state: Dictionary, actor: String, unit_id: String, path: Array,
		data: Dictionary, reaction: bool = false) -> Dictionary:
	if reaction:
		return {"ok": false, "errorCode": "air_hq_phase", "message": "空军集团军 HQ 不能反应移动"}
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return {"ok": false, "errorCode": "air_hq_phase", "message": "空军集团军 HQ 只能在本方移动阶段移动"}
	var unit: Dictionary = _units(state).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor or str(unit.get("kind", "")) != AIR_ARMY_HQ:
		return {"ok": false, "errorCode": "air_hq_unit", "message": "请选择本方空军集团军 HQ"}
	if path.size() != 1:
		return {"ok": false, "errorCode": "air_hq_path", "message": "空军集团军 HQ 直接拾取放置，路径只能有一个格"}
	var target := str(path[0])
	if target == "" or not _neighbors(data).has(target):
		return {"ok": false, "errorCode": "air_hq_hex", "message": "空军集团军 HQ 只能放到本图格"}
	var definitions := _definitions(data)
	var front := front_number(unit, definitions)
	if front > 0 and not CampaignPosture.fronts(state).is_empty() \
			and not (state.get("campaign", {}).get("frontBoundaries", {}) as Dictionary).get("ownership", {}).is_empty():
		if CampaignPosture.front_of_hex(state, target) != front:
			return {"ok": false, "errorCode": "air_hq_front_boundary",
				"message": "空军集团军 HQ 只能放在所属方面军边界内"}
	var units := _units(state)
	var enemy_side := "axis" if actor == "soviet" else "soviet"
	for other_id: String in units:
		var other: Dictionary = units[other_id]
		if str(other.get("side", "")) != actor and other.get("combat") == true \
				and str(other.get("hex", "")) == target:
			return {"ok": false, "errorCode": "air_hq_enemy", "message": "目标格有敌方战斗单位"}
		if str(other.get("side", "")) != enemy_side or other.get("combat") != true:
			continue
		if not CampaignSupply.in_supply(state, other_id):
			continue
		if distance(data, str(other.get("hex", "")), target) < 5:
			return {"ok": false, "errorCode": "air_hq_axis_5", "message": "空军集团军 HQ 距轴心战斗单位不得少于 5 格"}
	return {"ok": true, "to": target, "moves": {}, "enemyCombat": {}, "ferryCharges": {},
		"khersonRe": 0.0, "bridgeheadRe": 0.0}


## 3.2b：轴心战斗单位进入 Air Army HQ 格，立即位移到最近的合法格。
static func displace_after_axis_entry(state: Dictionary, data: Dictionary) -> Dictionary:
	var units: Dictionary = _units(state)
	var axis_hexes := {}
	var axis_units := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) == "axis" and unit.get("combat") == true:
			axis_hexes[str(unit.get("hex", ""))] = true
			if CampaignSupply.in_supply(state, id):
				axis_units.append(unit)
	var moved := false
	for id: String in units:
		var hq: Dictionary = units[id]
		if str(hq.get("side", "")) != "soviet" or str(hq.get("kind", "")) != AIR_ARMY_HQ:
			continue
		if not axis_hexes.has(str(hq.get("hex", ""))):
			continue
		var target := _displacement_hex(state, data, hq, axis_units)
		if target != "":
			hq["hex"] = target
			moved = true
	return state if not moved else state


static func _displacement_hex(state: Dictionary, data: Dictionary, hq: Dictionary,
		axis_units: Array) -> String:
	var neighbors := _neighbors(data)
	var start := str(hq.get("hex", ""))
	if start == "":
		return ""
	var frontier: Array = [start]
	var seen := {start: true}
	var depth := 0
	while not frontier.is_empty() and depth < 12:
		depth += 1
		var next: Array = []
		for hex: String in frontier:
			for raw: Variant in (neighbors.get(hex, []) as Array):
				var step := str(raw)
				if seen.has(step):
					continue
				seen[step] = true
				next.append(step)
				var occupied := false
				for unit: Dictionary in _units(state).values():
					if str(unit.get("hex", "")) == step and unit.get("combat") == true:
						occupied = true
						break
				if occupied:
					continue
				if not _front_allows_hq(state, data, hq, step):
					continue
				var near_axis := false
				for unit: Dictionary in axis_units:
					if distance(data, str(unit.get("hex", "")), step) < 5:
						near_axis = true
						break
				if not near_axis:
					return step
		frontier = next
	return ""


## 3.2b：Air Army HQ 的方面军边界；未划边界/名称解析不出方面军时放行。
static func _front_allows_hq(state: Dictionary, data: Dictionary, hq: Dictionary, hex: String) -> bool:
	var front := front_number(hq, _definitions(data))
	if front <= 0 or CampaignPosture.fronts(state).is_empty():
		return true
	var ownership: Dictionary = state.get("campaign", {}).get("frontBoundaries", {}).get("ownership", {})
	if ownership.is_empty():
		return true
	return CampaignPosture.front_of_hex(state, hex) == front
