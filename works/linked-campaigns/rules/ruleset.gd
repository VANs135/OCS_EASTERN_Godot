extends RefCounted

## 联动 §4.1 的共同盘面规则。各作天气等服务由会话装配层组合。
const Result := preload("res://scripts/core/result.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Rail := preload("res://scripts/rules/series/rail_transport.gd")
const Map := preload("res://works/linked-campaigns/data/board.gd")


## 同一世界格可有两个印刷来源。动作须显式给出起止地图组，并经盘面验证。
static func rail_plan(compiled: Dictionary, board: Dictionary, facts: Dictionary) -> Dictionary:
	var groups: Array = compiled.provides["link.mapGroups"].value
	var source := str(facts.get("fromGroup", ""))
	var target := str(facts.get("toGroup", ""))
	if board.snapshot.id != compiled.workId or source not in groups or target not in groups \
		or source not in board.regions.get(facts.get("from", ""), []) \
		or target not in board.regions.get(facts.get("to", ""), []):
		return Result.failure("link:rail-region", "铁路装卸地点须属于声明的地图组")
	if facts.get("routeValidated") != true:
		return Result.failure("link:rail-route", "先按通规校验铁路线路")
	if facts.get("strategicTransferredThisTurn") == true:
		return Result.failure("link:strategic-rail", "战略转运当回合不可再乘普通铁路")
	var cargo: Array = facts.get("cargo", [])
	if cargo.is_empty():
		return Result.failure("link:rail-cargo", "铁路计划须包含货物")
	for item: Dictionary in cargo:
		var query := facts.merged(item, true)
		query["action"] = "rail"
		var check := Compiled.veto(compiled, "linkTransfer", query)
		if not check.ok:
			return check
		if check.value != null:
			return Result.failure(check.value.code, check.value.message)
	var cost := Rail.capacity_cost(cargo, facts.get("trainbusting", false), facts.get("entirePathMultitrack", false))
	return Result.success({"chargedGroup": target, "cost": cost})


static func is_crossing(board: Dictionary, from: String, to: String,
		from_group: String, to_group: String) -> bool:
	if from_group == to_group or from_group not in board.regions.get(from, []) \
			or to_group not in board.regions.get(to, []) or to not in board.neighbors.get(from, []):
		return false
	var edge := Map.edge(board, from, to)
	return not edge.is_empty() and edge.get("edge_terrain") != "blocked" and str(edge.get("blocked_kind", "")) in ["", "none"]
