extends RefCounted

const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const PANZER_GROUPS := ["guderian", "hoth"]


## §3.3b：以 §5.0c 的控制权和通规 ZOC 为输入，返回本阶段应增删的治安标记。
static func security_changes(cities: Array, phase: String) -> Dictionary:
	var place: Array = []
	var remove: Array = []
	for city: Dictionary in cities:
		var covered: bool = city.attackCapable or city.axisZoc
		if city.control == "axis" and not covered and not city.hasSecurityMarker:
			place.append(city.hex)
		elif phase == Phase.CLEANUP and city.hasSecurityMarker and (
				city.control == "soviet" or (city.control == "axis" and covered)):
			remove.append(city.hex)
	return {"placeAt": place, "removeAt": remove}


## §3.3d：只禁止轴方多单位编队整编。其余组合仍由通规判定。
static func consolidation_refusal(facts: Dictionary) -> Variant:
	if facts.side == "axis" and facts.multiUnitFormation:
		return {"code": "smolensk:axis-formation-consolidation", "message": "轴方多单位编队不能使用编队整编"}
	return null


## §3.4a：在相位末调用。地图提供是否在 Orsha 以东和界线两侧的判定。
## adjacent 接受两个格号。每个符合任一条件的单位只投一次 DG。
static func panzer_disorganization(data: Dictionary, date: String, enabled: bool,
		units: Array, adjacent: Callable) -> Array:
	if not enabled or date >= data.panzerGroupEnd:
		return []
	var formations := {"guderian": [], "hoth": []}
	for unit: Dictionary in units:
		if unit.get("multiUnitFormation", false) and PANZER_GROUPS.has(unit.get("group")) and unit.get("hex", "") != "":
			formations[unit.group].append(unit)
	var obligations: Array = []
	for group: String in PANZER_GROUPS:
		var allowed_side := "south" if group == "guderian" else "north"
		var other_group := "hoth" if group == "guderian" else "guderian"
		for unit: Dictionary in formations[group]:
			var boundary_side: String = unit.boundarySide
			if unit.eastOfOrsha and boundary_side in ["north", "south"] and boundary_side != allowed_side:
				obligations.append(unit.id)
				continue
			for other: Dictionary in formations[other_group]:
				if unit.hex == other.hex or adjacent.call(unit.hex, other.hex):
					obligations.append(unit.id)
					break
	return obligations


## §3.4b：仅 Supply Table 到货要求平均分配，其它新到 SP 另行指定归属。
static func panzer_supply_split(data: Dictionary, date: String, enabled: bool, points: int) -> Variant:
	if not enabled or date >= data.panzerGroupEnd:
		return null
	var hoth := floori(float(points) / 2.0)
	return {"hoth": hoth, "guderian": points - hoth}


## 校验付款和新到 SP 的归属。受益者输入仅列出本次付款关联的多单位编队集群。
static func panzer_supply_refusal(facts: Dictionary, data: Dictionary, enabled: bool) -> Variant:
	if not enabled or facts.date >= data.panzerGroupEnd:
		return null
	if facts.get("newSupply", false) and not PANZER_GROUPS.has(facts.get("supplyGroup")):
		return {"code": "smolensk:panzer-supply-unassigned", "message": "新到轴方补给须立即分配给装甲集群"}
	if facts.get("purpose", "") in ["fuel", "combat", "barrage"]:
		for group: String in facts.formationGroups:
			if group != facts.get("supplyGroup"):
				return {"code": "smolensk:panzer-supply-group", "message": "该补给不属于受益编队的装甲集群"}
	return null


## §3.5：标记库存由剧本给出。设施格位和地形由通规检查，已用标记不可回库存。
static func construction_plan(facts: Dictionary) -> Dictionary:
	if facts.side != "axis" or facts.phase != Phase.MOVEMENT or not facts.beforeMovement:
		return Result.failure("smolensk:construction-timing", "只能在轴方移动阶段、任何单位移动前使用")
	if not facts.available or not facts.axisCombatUnit:
		return Result.failure("smolensk:construction-placement", "需要未使用的标记与格内的轴方战斗单位")
	if facts.kind not in ["bridge", "airstrip"]:
		return Result.failure("smolensk:construction-kind", "建造标记必须选择桥梁或简易机场")
	if facts.kind == "airstrip" and facts.get("airFacilityPresent", false):
		return Result.failure("smolensk:construction-air-facility", "格内已有航空设施")
	return Result.success({"facility": facts.kind, "costSp": 0, "consumeMarker": true, "mobile": false})


static func construction_destroyed(entering_side: String, entering_combat_unit: bool) -> bool:
	return entering_side == "soviet" and entering_combat_unit
