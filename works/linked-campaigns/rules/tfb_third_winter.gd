extends RefCounted

## TFB §4.1：独立地图组、轴军战略铁路与苏方 RVGK 盒之间的移防。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const Map := preload("res://works/linked-campaigns/data/board.gd")
const RESTRICTED_ROLES := ["front-hq", "army-hq", "army-group-hq", "luftflotte",
	"air-army", "heavy-construction", "ste", "breakdown", "axis-ally", "kampfgruppe", "rvgk"]
const STRATEGIC_CITIES := {"minsk": 2, "vinnitsa": 1, "uman": 1, "ternopol": 1,
	"odessa": 1, "nikolaev": 1}
const EDGE_DIRECTIONS := {"west": ["5", "6"], "east": ["2", "3"], "north": ["1"]}
const RECOMMENDED := ["auto-rail-10", "hq-fighter-base", "kessel-time-limit"]


static func transfer_refusal(facts: Dictionary) -> Variant:
	var action: Variant = facts.get("action")
	var target: Variant = facts.get("toGroup")
	if action in ["reinforce", "place-replacement", "place-supply"] \
		and facts.get("allocatedGroup") != target:
		return {"code": "link:tfb-allocation", "message": "增援、补员和 SP 须落在分配的地图组"}
	if facts.get("originGroup") != target and facts.get("role") in RESTRICTED_ROLES:
		return {"code": "link:tfb-origin-group", "message": "该计数器必须留在所属地图组"}
	return null


static func edge_supply(board: Dictionary, side: String, printed_hex: String, edge_name: String,
		marker_column: int, standalone_edge_rule: Callable) -> bool:
	var world := Map.to_world(board, "tfb", printed_hex)
	var row: Dictionary = board.hexes.get(world, {})
	if row.get("on_map") != true or edge_name == "south" or not board.exterior.has(world):
		return false
	for boundary: Dictionary in board.exterior[world]:
		if boundary.get("rail_present") == true and boundary.get("dir_a") in EDGE_DIRECTIONS.get(edge_name, []):
			return bool(standalone_edge_rule.call(side, printed_hex[0].to_upper(), edge_name, int(row.get("col", 0)),
				marker_column, true))
	return false


static func air_command_in_range(facts: Dictionary) -> bool:
	var assignment: Variant = facts.get("assignedLuftflotte")
	for hq: Dictionary in facts.get("luftflotte", []):
		if (assignment == null or hq.get("id") == assignment) and float(hq.get("distance", INF)) <= 60:
			return true
	return false


static func rvgk_transfer(facts: Dictionary) -> Dictionary:
	if facts.get("side") != "soviet" or facts.get("fromState") != "ready" \
		or facts.get("toState") != "ready" or facts.get("strategicConnection") != true \
		or facts.get("fromBox", "") == facts.get("toBox", "") or int(facts.get("turn", 0)) < 1:
		return Result.failure("link:rvgk-transfer", "只有战略铁路网相连的不同 RVGK Ready 盒可以移防")
	return Result.success({"railCost": 0, "deployFromTurn": int(facts.turn) + 1})


## ledger 形如 {turn, usedRE, units}；同一计数器在一个增援阶段只可转运一次。
static func axis_strategic(facts: Dictionary, ledger: Dictionary) -> Dictionary:
	var source := str(facts.get("fromCity", "")).to_lower()
	var target := str(facts.get("toCity", "")).to_lower()
	var control: Dictionary = facts.get("control", {})
	var turn := int(facts.get("turn", 0))
	if turn < 1 or facts.get("side") != "axis" or facts.get("phase") != Phase.REINFORCEMENT \
		or source == target or not STRATEGIC_CITIES.has(source) or not STRATEGIC_CITIES.has(target) \
		or control.get(source) != "axis" or control.get(target) != "axis" \
		or float(facts.get("fromDistance", INF)) > 1 or float(facts.get("toDistance", INF)) > 1:
		return Result.failure("link:strategic-route", "战略铁路须在轴军增援段连接两个轴控指定城市")
	var capacity := 10.0
	for city: String in STRATEGIC_CITIES:
		if control.get(city) not in ["axis", "soviet"]:
			return Result.failure("link:strategic-control", "须提供六城当前控制权")
		if control[city] == "soviet":
			capacity -= STRATEGIC_CITIES[city]
	if int(ledger.get("turn", 0)) > turn:
		return Result.failure("link:strategic-turn", "战略铁路记录不能回退")
	var active := ledger if int(ledger.get("turn", 0)) == turn else {}
	var units: Array = active.get("units", []).duplicate()
	var id := str(facts.get("unitId", ""))
	var cost := 5.0 if facts.get("panzerDivision") == true else float(facts.get("re", 0))
	var used := float(active.get("usedRE", 0))
	if id.is_empty() or id in units or not is_finite(cost) or cost <= 0 or used + cost > capacity:
		return Result.failure("link:strategic-capacity", "单位已转运或战略铁路 RE 运力不足")
	var refuse: Variant = transfer_refusal(facts.merged({"action": "rail"}, true))
	if refuse != null:
		return Result.failure(refuse.code, refuse.message)
	units.append(id)
	return Result.success({"ledger": {"turn": turn, "usedRE": used + cost, "units": units},
		"costRE": cost, "capacityRE": capacity, "fuelCostT": 0, "railCost": 0, "allowOrdinaryMove": true})


static func front_spacing_required(first_group: String, second_group: String) -> bool:
	return first_group == second_group


static func victory(tfb_result: String, third_winter_result: String) -> Dictionary:
	return {"tfb": tfb_result, "third-winter": third_winter_result}
