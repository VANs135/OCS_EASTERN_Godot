extends RefCounted

## TTW 1.2b：地图上的 Point of Interest 格是卸货格。剧本 01 只有 B2.35 与 B9.9
## （印刷写作 B2.35 / B9.09）。B2.35 在数据里没有铁路边：它北侧格边是图边单轨，
## 靠专规点名格（ExitZones.SPECIAL_RAIL_HEXES）当铁路格与离图出入口用。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignRailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")
const ExitZones := preload("res://works/third-winter/rules/exit_zones.gd")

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


static func _has_hex(zones: Array, hex: String) -> bool:
	for zone: Dictionary in zones:
		if str(zone.get("hex", "")) == hex:
			return true
	return false
