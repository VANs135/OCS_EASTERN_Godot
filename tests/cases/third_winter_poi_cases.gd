extends RefCounted

## TTW 1.2b：地图上的 Point of Interest 格是卸货格。剧本 01 只有 B2.35 与 B9.9
## （印刷写作 B2.35 / B9.09）。B2.35 在数据里没有铁路边：它北侧格边是图边单轨，
## 靠专规点名格（地图包 board-rules.json 的 specialRailHexes）当铁路格与离图出入口用。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const CompiledRuleset := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignRailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")
const ExitZones := preload("res://works/third-winter/rules/exit_zones.gd")
const WorkRules := preload("res://works/third-winter/rules/work_rules.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "res://works/third-winter/data/packs/01-opening-data.json"
const POI_EDGE := "B2.35"
const POI_INLAND := "B9.9"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（POI 卸货格）"))
	if not bundle.ok:
		return
	var data: Dictionary = (bundle.value as Dictionary).duplicate(true)
	var graph: Dictionary = data["view"]["mapGraph"]
	var unload := CampaignSupply.detrainable_hexes(data)
	expect.call(bool(unload.get(POI_EDGE, false)), "B2.35 是卸货格（POI）")
	expect.call(bool(unload.get(POI_INLAND, false)), "B9.9 是卸货格（POI 兼铁路空地）")
	expect.call(bool(CampaignRailTransport._has_node(data, POI_EDGE)), "铁路卸货判定认 POI 格")
	expect.call(not bool(CampaignRailTransport._has_node(data, "B2.34")), "普通空地不是卸货格")

	# 数据事实：B2.35 没有任何铁路邻边（北侧单轨是图边，数据表达不了）。
	var rail_edges := 0
	for key: Variant in graph.get("edges", {}):
		var edge: Dictionary = graph["edges"][key]
		if edge.get("rail") == null:
			continue
		if str(key).split("|").has(POI_EDGE):
			rail_edges += 1
	expect.call(rail_edges == 0, "B2.35 无铁路邻边（专规点名格承担该性质）")

	# 专规点名格：B2.35 可作为离图出入口，且按轴心标准轨；B9.9 在内陆，不是出入图格。
	var axis_zones: Array = ExitZones.zones(data, "axis", {})
	var soviets_zones: Array = ExitZones.zones(data, "soviet", {})
	expect.call(_has_hex(axis_zones, POI_EDGE), "B2.35 是轴心离图出入口")
	expect.call(not _has_hex(soviets_zones, POI_EDGE), "B2.35 不是苏军离图格")
	expect.call(not _has_hex(axis_zones, POI_INLAND), "B9.9 在内陆，不是离图格")
	expect.call(CampaignRailTransport._on_rail({}, data, POI_EDGE, "axis"), "专规点名格按铁路格处理")
	expect.call(not CampaignRailTransport._on_rail({}, data, POI_EDGE, "soviet"), "专规点名格不属苏军轨距")
	expect.call(WorkRules.special_gauge(POI_EDGE, data) == "standard"
		and WorkRules.special_gauge(POI_INLAND, data) == "", "点名单轨格从地图包读出固定轨距")
	var dated: Array = WorkRules.dated_supply_sources(data)
	expect.call(dated.size() == 4 and str((dated[2] as Dictionary).get("hex")) == "A50.34",
		"按日期开放的补给源从地图包读出")
	_check_unload_command(expect, data)


static func _check_unload_command(expect: Callable, data: Dictionary) -> void:
	var series := CompiledRuleset.compile(CompiledRuleset.VERSION, [])
	var work := WorkRules.assemble()
	expect.call(series.ok and work.ok, "通规与第三冬作品规则均可编译")
	if not series.ok or not work.ok:
		return
	var ordinary := CompiledRuleset.constant(series.value, WorkRules.POI_UNLOAD)
	var exception := CompiledRuleset.constant(work.value, WorkRules.POI_UNLOAD)
	expect.call(ordinary.ok and ordinary.value == {"value": [], "layer": "series", "rule": "OCS v4.3 §13.3c"},
		"通规卸货出处为 §13.3c，无额外卸货格")
	expect.call(exception.ok and exception.value ==
		{"value": [POI_EDGE, POI_INLAND], "layer": "work", "rule": "TTW §1.2b"},
		"作品覆盖从地图取得两处 POI，出处为 TTW §1.2b")
	var gauge := CompiledRuleset.constant(work.value, WorkRules.SPECIAL_GAUGE)
	expect.call(gauge.ok and str(gauge.value.value.get(POI_EDGE, "")) == "standard"
		and not gauge.value.value.has(POI_INLAND), "点名单轨格进入编译裁定，内陆 POI 不入表")
	var dated := CompiledRuleset.constant(work.value, WorkRules.DATED_SOURCES)
	expect.call(dated.ok and (dated.value.value as Array).size() == 4,
		"按日期开放的补给源进入编译裁定")
	var base_data := data.duplicate()
	base_data[WorkRules.DATA_KEY] = series.value
	var work_data := data.duplicate()
	work_data[WorkRules.DATA_KEY] = work.value
	expect.call(not CampaignSupply.detrainable_hexes(base_data).has(POI_EDGE)
		and CampaignSupply.detrainable_hexes(work_data).has(POI_EDGE), "铁路补给追溯读取同一编译裁定")
	var record: Dictionary = Campaign.create_record(data.opening, 9.0, data).value
	record.state.cursor = {"phase": "movement", "phasing": "axis", "first": "axis"}
	var unit_id := "test:poi-rail"
	record.state.opening.units[unit_id] = {"side": "axis", "kind": "land", "hex": POI_EDGE}
	record.state.opening.hexControl[POI_EDGE] = "axis"
	record.state.railTransport = {"turn": 1, "side": "axis", "used": 0, "aboard": [unit_id]}
	var command := {"id": "poi-unload", "expectedRevision": 0, "action": {
		"type": CampaignRailTransport.TYPE_UNLOAD, "unitId": unit_id, "railPathToSourceClear": true}}
	var denied := Campaign.submit(record, "axis", command, base_data)
	expect.call(not denied.ok and denied.errorCode == "rail_unload_hex", "通规命令拒绝在 POI 卸货")
	var allowed := Campaign.submit(record, "axis", command, work_data)
	expect.call(allowed.ok and unit_id not in allowed.value.record.state.railTransport.aboard,
		"同一盘面应用第三冬专规后，铁路卸货命令成功落账")
	command.action.railPathToSourceClear = false
	var blocked := Campaign.submit(record, "axis", command, work_data)
	expect.call(not blocked.ok and blocked.errorCode == "rail_unload_trace",
		"专规 POI 仍须有通往补给源的路径")
	command.action.railPathToSourceClear = true
	record.state.opening.hexControl[POI_EDGE] = "soviet"
	blocked = Campaign.submit(record, "axis", command, work_data)
	expect.call(not blocked.ok and blocked.errorCode == "rail_unload_control",
		"专规 POI 仍须由卸货方控制")


static func _has_hex(zones: Array, hex: String) -> bool:
	for zone: Dictionary in zones:
		if str(zone.get("hex", "")) == hex:
			return true
	return false
