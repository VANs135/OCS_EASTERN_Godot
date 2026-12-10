extends RefCounted

## TTW 3.3b：方面军边界、Army HQ 隶属与每 Front 最低编成。
##
## 边界由玩家在苏军增援阶段用两个六角格中心点连线指定，逐格归属由
## `campaign_front_geometry.gd` 按线段半平面生成；也保留旧的完整归属表入口。
## 压线格显式归低编号一侧，不产生模糊格；边界固定到下一次苏军增援阶段。
##
## 最低编成（3.3b-C）：
##   - 每个 Front 至少 4 个 Army HQ 已 Assigned 且 HQ 格在边界内；
##   - 每个 Front 还要有 1 个坦克军、1 个机械化/骑兵军、1 个炮兵/喀秋莎师，
##     三者都在某个 Assigned Army HQ 的投递距离内，且该 Army HQ 在 Front HQ
##     指挥半径内。
## 这些条件在增援阶段结束前校验；剧本无强制边界时保持旧行为，07 则必须先划界。

const Result := preload("res://scripts/core/result.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")
const FrontGeometry := preload("res://works/third-winter/rules/campaign_front_geometry.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignFormationBounds := preload("res://works/third-winter/rules/campaign_formation_bounds.gd")

const TYPE_SET := "set-campaign-front-boundaries"
const MIN_ARMY_HQ := 4
const REQUIRED_ROLES := ["tank", "mech_or_cav", "artillery"]


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if actor != "soviet":
		return Result.failure("front_boundary_side", "只有苏军可以划定方面军边界")
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement" or str(cursor.get("phasing", "")) != "soviet":
		return Result.failure("front_boundary_phase", "方面军边界只在苏军增援阶段划定")
	var raw: Variant = action.get("boundaries", action.get("lines", {}))
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var ownership := {}
	var declared := {}
	var lines := []
	if raw is Array:
		# Q07：两个格心一条线；四条方面军需要 1|2、2|3、3|4 三条。
		var built := FrontGeometry.from_lines(state, data, raw)
		if not built.ok:
			return built
		ownership = built.value.ownership
		declared = built.value.hexes
		lines = built.value.lines
	elif raw is Dictionary:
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
	else:
		return Result.failure("front_boundary_shape", "请提交格归属表或两个格心的边界线")
	for front: Dictionary in FrontBarrage.fronts(state, data):
		var number := int(front.get("front", 0))
		var hq: Dictionary = state.get("opening", {}).get("units", {}).get(str(front.get("hqId", "")), {})
		var hq_hex := str(hq.get("hex", ""))
		if hq_hex != "" and int(ownership.get(hq_hex, 0)) != number:
			return Result.failure("front_boundary_hq", "第 %d 方面军 HQ 不在自己的边界内" % number)
	var next: Dictionary = state.duplicate(true)
	var campaign: Dictionary = next.get("campaign", {})
	campaign["frontBoundaries"] = {"turn": int(state.get("turn", 1)), "ownership": ownership,
		"hexes": declared, "lines": lines}
	# Q07 / 3.3b-B：边界落定后按格归属自动编入在图 Army HQ；玩家仍可在
	# assign-campaign-army-hq 里逐枚改。界外 HQ 不保留旧编属，交给最低编成校验提示。
	var units: Dictionary = next.get("opening", {}).get("units", {})
	var assignments: Dictionary = campaign.get("frontAssignments", {})
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		var hex := str(unit.get("hex", ""))
		if not FrontBarrage.is_army_hq_for(data, unit) or unit.get("deadPile") == true \
				or not graph.get("neighbors", {}).has(hex):
			continue
		var front := int(ownership.get(hex, 0))
		if front > 0:
			assignments[unit_id] = front
		else:
			assignments.erase(unit_id)
	campaign["frontAssignments"] = assignments
	next["campaign"] = campaign
	var formation_error := CampaignFormationBounds.boundary_error(next, data)
	if formation_error != "":
		return Result.failure("front_boundary_formation_position", formation_error)
	return Result.success(next)


static func configured(state: Dictionary) -> bool:
	return not (state.get("campaign", {}).get("frontBoundaries", {}) as Dictionary).get("ownership", {}).is_empty()


## 拉线过程中的只读预演：生成归属并统计每个 Front 内的在图 Army HQ，不写 state。
static func preview(state: Dictionary, data: Dictionary, raw_lines: Array) -> Dictionary:
	var built := FrontGeometry.from_lines(state, data, raw_lines)
	if not built.ok:
		return built
	return Result.success({
		"ownership": built.value.ownership,
		"hexes": built.value.hexes,
		"lines": built.value.lines,
		"counts": army_hq_counts(state, data, built.value.ownership),
	})


## 3.3b-C 的第一层数量检查：按格归属统计在图 Army HQ；编属后的最低编成仍由
## validate_minimum 在增援阶段结束时检查。
static func army_hq_counts(state: Dictionary, data: Dictionary, ownership: Dictionary) -> Dictionary:
	var counts := {}
	for front: Dictionary in FrontBarrage.fronts(state, data):
		counts[int(front.get("front", 0))] = 0
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		var hex := str(unit.get("hex", ""))
		if not FrontBarrage.is_army_hq_for(data, unit) or unit.get("deadPile") == true \
				or not graph.get("neighbors", {}).has(hex):
			continue
		var front := int(ownership.get(hex, 0))
		if counts.has(front):
			counts[front] = int(counts[front]) + 1
	return counts


## 边界固定到下一次苏军增援阶段：本回合已划定的不可重画，跨回合才重新开放。
static func editable(state: Dictionary) -> bool:
	var boundary: Dictionary = state.get("campaign", {}).get("frontBoundaries", {})
	if boundary.get("ownership", {}).is_empty():
		return true
	return int(boundary.get("turn", 0)) < int(state.get("turn", 1))


static func front_of_hex(state: Dictionary, hex: String) -> int:
	return int((state.get("campaign", {}).get("frontBoundaries", {}).get("ownership", {}) as Dictionary).get(hex, 0))


static func validate_minimum(state: Dictionary, data: Dictionary) -> Dictionary:
	var required := CampaignFormationBounds.boundary_required(state, data)
	if required != "" and not configured(state):
		return Result.failure("front_boundary_required", required)
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var assignments: Dictionary = state.get("campaign", {}).get("frontAssignments", {})
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var fronts: Array = FrontBarrage.fronts(state, data)
	var front_numbers := {}
	for front: Dictionary in fronts:
		front_numbers[int(front.get("front", 0))] = true
	# 07 等剧本的编成位置收口：玩家划的线不能把某个多单位编成开局位置切到另一侧。
	var formation_error := CampaignFormationBounds.boundary_error(state, data)
	if formation_error != "":
		return Result.failure("front_boundary_formation_position", formation_error)
	# 3.3b-B：地图上的所有集团军 HQ 必须编入一个现存的方面军，不能只满足每方面军 4 个。
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		var hex := str(unit.get("hex", ""))
		if not FrontBarrage.is_army_hq_for(data, unit) or unit.get("deadPile") == true \
				or not graph.get("neighbors", {}).has(hex):
			continue
		var assigned := int(assignments.get(unit_id, 0))
		if assigned <= 0 or not front_numbers.has(assigned):
			return Result.failure("front_boundary_unassigned",
				"地图上的集团军 HQ %s 尚未编入有效方面军" % unit_id)
	# 3.3b-B 不依赖边界是否已经划定；未划边界只跳过 3.3b-C 的“界内 4 个”检查。
	if not configured(state):
		return Result.success({})
	var network := CampaignSupply.network_for(state, data, "soviet")
	# 可行性口径（07 专规）：不要求每个方面军平均摊到最低编成，只要有一个
	# 方面军达到“当前盘面能支撑的最低编成”即可。数量不足时保重点，避免
	# 南线缺编、北线又因距离一回合赶不到而把整个苏军增援阶段卡死。
	# Army HQ 的需求随盘面总数下降：总数不足 4 个时，能凑几个算几个；
	# 某类编成在盘面完全不存在时，该项豁免。
	var army_need := mini(MIN_ARMY_HQ, _on_map_army_hqs(state, data).size())
	var role_need := {}
	for role: String in REQUIRED_ROLES:
		role_need[role] = _on_map_role_count(state, data, role) > 0
	var first_failure := {}
	for front: Dictionary in fronts:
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
			if FrontBarrage.is_army_hq_for(data, army):
				army_ids.append(army_id)
		if army_ids.size() < army_need:
			if first_failure.is_empty():
				first_failure = Result.failure("front_boundary_army_hq",
					"第 %d 方面军边界内只有 %d 个 Assigned Army HQ，至少需要 %d 个"
					% [number, army_ids.size(), army_need])
			continue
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
		var front_ok := true
		for role: String in REQUIRED_ROLES:
			if bool(role_need.get(role, false)) and not satisfied.has(role):
				front_ok = false
				if first_failure.is_empty():
					first_failure = Result.failure("front_boundary_formation",
						"第 %d 方面军缺最低编成：%s" % [number, _role_label(role)])
		if front_ok:
			return Result.success({})
	return first_failure if not first_failure.is_empty() else Result.success({})


static func _on_map_army_hqs(state: Dictionary, data: Dictionary) -> Array:
	var result := []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		var hex := str(unit.get("hex", ""))
		if hex == "" or unit.get("deadPile") == true or not graph.get("neighbors", {}).has(hex):
			continue
		if FrontBarrage.is_army_hq_for(data, unit):
			result.append(unit_id)
	return result


static func _on_map_role_count(state: Dictionary, data: Dictionary, role: String) -> int:
	var count := 0
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if str(unit.get("side", "")) != "soviet" or unit.get("combat") != true:
			continue
		if str(unit.get("hex", "")) == "" or unit.get("deadPile") == true:
			continue
		if _role(unit, data) == role:
			count += 1
	return count


static func _role(unit: Dictionary, data: Dictionary) -> String:
	# 01 等剧本的军级算子直接以 “Tk Corps / Mech Corps / Arty Div” 命名；
	# 07 的军被拆成旅，`formation` 才是军级编成（如 “6.Gd Tk”“5.Gd Mech”）。
	# 两者都要认，否则 07 划界后永远缺“坦克军”。
	var formation := str(unit.get("formation", ""))
	var name := _name(unit, data)
	var label := formation if formation != "" else name
	if label.contains("Tk") or label.contains("Tank"):
		return "tank"
	if label.contains("Mech") or label.contains("Cav"):
		return "mech_or_cav"
	if label.contains("Arty") or label.contains("Katy"):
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
