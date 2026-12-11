extends RefCounted

## TTW 1.2a / 2.5b：地面单位经离图虚拟框 `off:<hex>` 离开地图。
## 只测动作层：终点校验、离图落点、往 `offMapExits` 记账；2.5b 的 3 RE 计数另做。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const ExitZones := preload("res://works/third-winter/rules/exit_zones.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（离图）"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_exit(expect, data)
	_check_refusals(expect, data)


## 走一步到邻接的离图框：单位离盘、box 记账、hex 清空。
static func _check_exit(expect: Callable, data: Dictionary) -> void:
	var probe := _probe(data, "axis")
	expect.call(not probe.is_empty(), "找得到轴心可出图格与邻格")
	if probe.is_empty():
		return
	var created := Campaign.create_record(data.opening, 9.0, data)
	var record: Dictionary = created.value
	var state: Dictionary = record.state
	var unit_id := _first_axis_leg(state, data)
	expect.call(unit_id != "", "初设里有轴心步行单位")
	if unit_id == "":
		return
	state.cursor = {"first": "axis", "phasing": "axis", "phase": "movement"}
	state.movementSegment = "movement"
	state.weather = {"ground": "dry"}
	state.opening.units[unit_id]["hex"] = str(probe.near)
	state.opening.units[unit_id]["fueled"] = true
	var action := {"type": CampaignMovement.TYPE_MOVE, "unitId": unit_id,
		"path": ["off:" + str(probe.host)]}
	var done := CampaignMovement.apply(state, "axis", action, data)
	expect.call(done.ok, done.get("errorMessage", "离图移动被接受"))
	if not done.ok:
		return
	var after: Dictionary = done.value
	var unit: Dictionary = after.opening.units[unit_id]
	expect.call(str(unit.get("hex", "")) == "" and unit.get("offMap") == true,
		"离图后单位离开盘面并标记 offMap")
	var exits: Array = after.get("offMapExits", [])
	expect.call(exits.size() == 1 and str(exits[0].hex) == str(probe.host)
		and str(exits[0].side) == "axis" and float(exits[0].re) > 0.0,
		"离图记入 offMapExits（格、方、RE）")


## 离图框只能在路线终点；宿主格必须真的是本方可出图的铁路端。
static func _check_refusals(expect: Callable, data: Dictionary) -> void:
	var probe := _probe(data, "axis")
	if probe.is_empty():
		return
	var created := Campaign.create_record(data.opening, 9.0, data)
	var record: Dictionary = created.value
	var state: Dictionary = record.state
	var unit_id := _first_axis_leg(state, data)
	if unit_id == "":
		return
	state.cursor = {"first": "axis", "phasing": "axis", "phase": "movement"}
	state.movementSegment = "movement"
	state.weather = {"ground": "dry"}
	state.opening.units[unit_id]["hex"] = str(probe.near)
	state.opening.units[unit_id]["fueled"] = true
	var mid := CampaignMovement.apply(state, "axis",
		{"type": CampaignMovement.TYPE_MOVE, "unitId": unit_id,
			"path": ["off:" + str(probe.host), str(probe.host)]}, data)
	expect.call(not mid.ok and mid.errorCode == "movement_exit", "离图框只能作为终点")
	var bogus := CampaignMovement.apply(state, "axis",
		{"type": CampaignMovement.TYPE_MOVE, "unitId": unit_id,
			"path": ["off:D99.99"]}, data)
	expect.call(not bogus.ok and bogus.errorCode == "movement_exit", "非可出图格不能当离图框")


## 找一个轴心可出图格，及其一个能走进去的邻格。
static func _probe(data: Dictionary, side: String) -> Dictionary:
	var graph: Dictionary = data.view.mapGraph
	var neighbors: Dictionary = graph.get("neighbors", {})
	for zone: Dictionary in ExitZones.zones(data, side):
		var host := str(zone.get("hex"))
		for near: Variant in neighbors.get(host, []):
			var step: Variant = TerrainCost.step_cost(graph, str(near), host, "leg", "dry", true, data)
			if step != null and not (step is String):
				return {"host": host, "near": str(near)}
	return {}


static func _first_axis_leg(state: Dictionary, data: Dictionary) -> String:
	var definitions: Dictionary = data.view.catalog.definitions
	for id: Variant in state.opening.units:
		var unit: Dictionary = state.opening.units[id]
		if unit.get("side") == "axis" and unit.get("combat") == true \
				and str(unit.get("mobility", "")) == "leg":
			var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
			if str(definition.get("name", "")).begins_with("Rum"):
				continue
			return str(id)
	return ""
