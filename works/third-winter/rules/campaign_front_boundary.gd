extends RefCounted

## TTW 3.3b：方面军边界、Army HQ 隶属与每 Front 最低编成。
##
## 边界由玩家在苏军增援阶段用直尺/标记牌划定，直线在战线前后各延伸 10 格。
## 盘面实现接受一张完整的“格→方面军”归属表（四条边界一次提交），
## 以保证没有歧义格；边界固定到下一次苏军增援阶段。
##
## 最低编成（3.3b-C）：
##   - 每个 Front 至少 4 个 Army HQ 已 Assigned 且 HQ 格在边界内；
##   - 每个 Front 还要有 1 个坦克军、1 个机械化/骑兵军、1 个炮兵/喀秋莎师，
##     三者都在某个 Assigned Army HQ 的投送范围内，且该 Army HQ 在 Front HQ
##     指挥半径内。
## 这些条件在增援阶段结束前校验；未划边界时保持旧剧本行为不启用。

const Result := preload("res://scripts/core/result.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")

const TYPE_SET := "set-campaign-front-boundaries"
const MIN_ARMY_HQ := 4
const REQUIRED_ROLES := ["tank", "mech_or_cav", "artillery"]


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if actor != "soviet":
		return Result.failure("front_boundary_side", "只有苏军可以划定方面军边界")
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement" or str(cursor.get("phasing", "")) != "soviet":
		return Result.failure("front_boundary_phase", "方面军边界只在苏军增援阶段划定")
	var raw: Variant = action.get("boundaries", {})
	if not raw is Dictionary:
		return Result.failure("front_boundary_shape", "请提交四个方面军的完整格归属")
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var ownership := {}
	var declared := {}
	for front: Dictionary in FrontBarrage.fronts(state, data):
		var number := int(front.get("front", 0))
		var key := str(number)
		if not (raw as Dictionary).has(key):
			return Result.failure("front_boundary_shape", "缺少第 %d 方面军的边界格" % number)
		var hexes: Variant = (raw as Dictionary)[key]
		if not hexes is Array or (hexes as Array).is_empty():
			return Result.failure("front_boundary_shape", "第 %d 方面军的边界格为空" % number)
		var kept := []
		for value: Variant in hexes:
			var hex := str(value)
			if hex == "" or not graph.get("neighbors", {}).has(hex):
				return Result.failure("front_boundary_hex", "边界格不存在：%s" % hex)
			if ownership.has(hex):
				return Result.failure("front_boundary_overlap", "边界格重复归属：%s" % hex)
			ownership[hex] = number
			kept.append(hex)
		declared[number] = kept
	for front: Dictionary in FrontBarrage.fronts(state, data):
		var number := int(front.get("front", 0))
		var hq: Dictionary = state.get("opening", {}).get("units", {}).get(str(front.get("hqId", "")), {})
		var hq_hex := str(hq.get("hex", ""))
		if hq_hex != "" and int(ownership.get(hq_hex, 0)) != number:
			return Result.failure("front_boundary_hq", "第 %d 方面军 HQ 不在自己的边界内" % number)
	var next: Dictionary = state.duplicate(true)
	var campaign: Dictionary = next.get("campaign", {})
	campaign["frontBoundaries"] = {"turn": int(state.get("turn", 1)), "ownership": ownership,
		"hexes": declared}
	next["campaign"] = campaign
	return Result.success(next)


static func configured(state: Dictionary) -> bool:
	return not (state.get("campaign", {}).get("frontBoundaries", {}) as Dictionary).get("ownership", {}).is_empty()


static func front_of_hex(state: Dictionary, hex: String) -> int:
	return int((state.get("campaign", {}).get("frontBoundaries", {}).get("ownership", {}) as Dictionary).get(hex, 0))


static func validate_minimum(state: Dictionary, data: Dictionary) -> Dictionary:
	if not configured(state):
		return Result.success({})
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var assignments: Dictionary = state.get("campaign", {}).get("frontAssignments", {})
	var network := CampaignSupply.network_for(state, data, "soviet")
	for front: Dictionary in FrontBarrage.fronts(state, data):
		var number := int(front.get("front", 0))
		var army_ids := []
		for army_id: String in assignments:
			if int(assignments[army_id]) != number:
				continue
			var army: Dictionary = units.get(army_id, {})
			if army.is_empty() or str(army.get("hex", "")) == "":
				continue
			if front_of_hex(state, str(army.get("hex", ""))) != number:
				continue
			if FrontBarrage.is_army_hq(army):
				army_ids.append(army_id)
		if army_ids.size() < MIN_ARMY_HQ:
			return Result.failure("front_boundary_army_hq",
				"第 %d 方面军边界内只有 %d 个 Assigned Army HQ，至少需要 %d 个"
				% [number, army_ids.size(), MIN_ARMY_HQ])
		var eligible_hqs := {}
		var front_hq: Dictionary = units.get(str(front.get("hqId", "")), {})
		var command := {}
		if str(front_hq.get("hex", "")) != "":
			command = FrontBarrage.command_hexes(state, data, str(front_hq.get("hex", "")))
		for army_id: String in army_ids:
			if command.has(str(units[army_id].get("hex", ""))):
				eligible_hqs[army_id] = true
		var satisfied := {}
		for unit_id: String in units:
			var unit: Dictionary = units[unit_id]
			if str(unit.get("side", "")) != "soviet" or unit.get("combat") != true:
				continue
			var role := _role(unit, data)
			if role == "" or satisfied.has(role):
				continue
			var unit_hex := str(unit.get("hex", ""))
			if unit_hex == "":
				continue
			for army_id: String in eligible_hqs:
				if network.in_throw_range(army_id, unit_hex):
					satisfied[role] = unit_id
					break
		for role: String in REQUIRED_ROLES:
			if not satisfied.has(role):
				return Result.failure("front_boundary_formation",
					"第 %d 方面军缺最低编成：%s" % [number, _role_label(role)])
	return Result.success({})


static func _role(unit: Dictionary, data: Dictionary) -> String:
	var name := _name(unit, data)
	if name.contains("Tk Corps") or name.contains("Tank Corps"):
		return "tank"
	if name.contains("Mech Corps") or name.contains("Cav Corps"):
		return "mech_or_cav"
	if name.contains("Arty Div") or name.contains("Katy Div"):
		return "artillery"
	return ""


static func _role_label(role: String) -> String:
	match role:
		"tank": return "坦克军"
		"mech_or_cav": return "机械化/骑兵军"
		"artillery": return "炮兵/喀秋莎师"
	return role


static func _name(unit: Dictionary, data: Dictionary) -> String:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var definition: Variant = definitions.get(str(unit.get("definition", "")), {})
	return str((definition as Dictionary).get("name", "")) if definition is Dictionary else ""
