extends RefCounted

## 专规 1.2a / 2.5b：规则层离图虚拟框（接在可出图格外侧）。
## 边缘判定：合版矩形里边缘格的六角邻格少于 6；再要求有一条铁路边（1.2a）。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const ExitZones := preload("res://works/third-winter/rules/exit_zones.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 地图数据可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value

	var edge := ExitZones.edge_hexes(data)
	expect.call(edge.size() >= 380 and edge.size() <= 390,
		"1.2a 几何边缘格 %d 个（邻格少于 6）" % edge.size())
	expect.call(edge.has("C13.0") and not edge.has("C13.1"),
		"1.2a C13.0 是边缘格、C13.1 是内部格")

	var zones := ExitZones.zones(data, "axis")
	expect.call(zones.size() >= 55 and zones.size() <= 65,
		"1.2a 带铁路的边缘格 %d 个" % zones.size())
	var all_boxes := true
	for zone: Dictionary in zones:
		all_boxes = all_boxes and str(zone.get("box")) == "off:" + str(zone.get("hex"))
	expect.call(all_boxes, "1.2a 虚拟框 id 一律 off:<hex>")
	expect.call(zones[0].has("gauge"), "1.2a 可出图格带轨距字段（未标定时为空串）")
	expect.call(ExitZones.is_exit("A1.11", data, "axis"), "1.2a is_exit 与 zones 一致")
	expect.call(not ExitZones.is_exit("C13.1", data, "axis"), "1.2a 内部格不出图")
