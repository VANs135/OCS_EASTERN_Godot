extends RefCounted

## TFB §§1.1b、1.2–1.5、2.1a、2.3e、3.1a、3.6、4.2、4.4。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const Fort := preload("res://scripts/rules/series/fortification.gd")


static func hedgehog_refusal(facts: Dictionary) -> Variant:
	var cap := 1 if facts.get("garrisonHedgehog") == true else 2
	if int(facts.get("targetLevel", int(facts.get("level", 0)) + 1)) > cap:
		return {"code": "tfb:hedgehog-cap", "message": "本格环形工事已达建造上限"}
	return null


static func hedgehog_after_capture(level: int) -> int:
	return Fort.level_after_reduce(level)


## 苏方清理。距离由实际盘面给出，必须排除仅靠 Kessel HQ 取得抽象补给的轴心单位。
static func auto_convert(facts: Dictionary) -> bool:
	if facts.get("phase") != Phase.CLEANUP or facts.get("side") != "soviet" \
			or facts.get("rail") != true or facts.get("joinedToSovietRail") != true \
			or facts.get("gauge") in ["broad", "soviet"]:
		return false
	for unit: Dictionary in facts.get("axisUnits", []):
		if unit.get("combat") == true and unit.get("inTrace") == true and unit.get("kesselTrace") != true \
				and int(unit.get("distance", 0)) <= 10:
			return false
	return true


## zone/edge 来自盘面定位。已被接缝覆盖的原图缘不再开放图外操作。
static func edge_supply(side: String, panel: String, edge: String, column: int,
		marker_column: int, rail: bool, exterior := true) -> bool:
	if not rail or not exterior or side not in ["axis", "soviet"]:
		return false
	if edge == "west":
		return side == "axis" and panel in ["A", "C"]
	if edge == "east":
		return side == "soviet" and panel in ["B", "D"]
	if marker_column < 1 or not ((edge == "north" and panel in ["A", "B"])
			or (edge == "south" and panel in ["C", "D"])):
		return false
	return column < marker_column if side == "axis" else column >= marker_column


static func air_refit_cost(facts: Dictionary) -> int:
	return 0 if facts.get("inTrace") == true \
		and not (facts.get("side") == "axis" and facts.get("kesselOnly") == true) else 1


static func fighter_base_at_hq(facts: Dictionary) -> Dictionary:
	var active: bool = facts.get("hq") == true and facts.get("mode") == "combat" \
		and facts.get("kessel") != true and facts.get("printedBase") != true
	return {"fighterSlots": 1 if active else 0, "unload": false, "upgradable": false,
		"captureTable": facts.get("wasIntrinsicBase") == true and facts.get("changedToMove") == true}


static func pontoon_edges(facts: Dictionary) -> Array:
	var result := []
	if facts.get("mode") != "combat" or facts.get("pontoon") != true:
		return result
	for edge: Dictionary in facts.get("adjacentEdges", []):
		if edge.get("edge_terrain") == "river" and edge.get("river_class") in ["minor", "major"]:
			result.append(edge.edge_key)
	return result


static func hq_may_supply(hq_nation: String, unit_nation: String) -> bool:
	var hq := hq_nation.strip_edges().to_lower()
	var unit := unit_nation.strip_edges().to_lower()
	if hq in ["hungarian", "hun"]:
		return unit in ["hungarian", "hun"]
	return true


static func ste_deployment(facts: Dictionary) -> bool:
	return facts.get("phase") == Phase.MOVEMENT and facts.get("side") == "soviet" \
		and facts.get("box") == "ready" and facts.get("truckPath") == true \
		and float(facts.get("hexDistance", INF)) <= 15.0 and float(facts.get("truckMp", INF)) <= 22.5 \
		and facts.get("viaSte") != true


static func jansen_fuel(facts: Dictionary) -> Dictionary:
	if facts.get("enabled") != true or facts.get("phase") != Phase.MOVEMENT \
			or facts.get("mode") != "combat" or facts.get("formation") != true \
			or facts.get("pathAdjacentEnemy") != false:
		return Result.failure("tfb:jansen-fuel", "不满足编队 1T 加油的移动与邻敌限制")
	return Result.success({"costT": 1, "minimumRoadMp": 1.0})


static func trace_exit_refusal(facts: Dictionary) -> Variant:
	if facts.get("stayInTrace") == true and facts.get("voluntary") == true \
			and facts.get("endInTrace") != true:
		return {"code": "tfb:stay-in-trace", "message": "可选规则要求自愿移动后仍可追溯补给"}
	return null
