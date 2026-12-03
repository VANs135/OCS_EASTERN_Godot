extends RefCounted

## TTW 1.2b：地图上的 Point of Interest 格是卸货格。剧本 01 只有 D9.9（印刷 D9.09）
## 与 B2.35 两格。B2.35 在数据里没有铁路边，属性上成立但铁路实际到不了。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignRailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "res://works/third-winter/data/packs/01-opening-data.json"
const POI_OPEN := "B2.35"
const POI_CITY := "D9.9"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（POI 卸货格）"))
	if not bundle.ok:
		return
	var data: Dictionary = (bundle.value as Dictionary).duplicate(true)
	var graph: Dictionary = data["view"]["mapGraph"]
	var unload := CampaignSupply.detrainable_hexes(data)
	expect.call(bool(unload.get(POI_OPEN, false)), "B2.35 是卸货格（POI）")
	expect.call(bool(unload.get(POI_CITY, false)), "D9.9 是卸货格（POI 兼小城）")
	expect.call(bool(CampaignRailTransport._has_node(data, POI_OPEN)), "铁路卸货判定认 POI 格")
	expect.call(not bool(CampaignRailTransport._has_node(data, "B2.34")), "普通空地不是卸货格")

	# 数据事实：B2.35 没有任何铁路边，所以这个 POI 实际卸不了铁路货。
	var rail_edges := 0
	for key: Variant in graph.get("edges", {}):
		var edge: Dictionary = graph["edges"][key]
		if edge.get("rail") == null:
			continue
		if str(key).split("|").has(POI_OPEN):
			rail_edges += 1
	expect.call(rail_edges == 0, "B2.35 无铁路边（数据现状，未替它补线）")
