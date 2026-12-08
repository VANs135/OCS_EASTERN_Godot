extends RefCounted

## TTW 1.6c：1890 喷火坦克营与突击工兵旅的 AR 加成边界。
## 01 盘面已有这些算子，本用例直接用库内单位验证，不再造合成算子。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const SpecialRules := preload("res://works/third-winter/rules/campaign_special_rules.gd")
const CampaignVolga := preload("res://works/third-winter/rules/campaign_volga.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（1.6c）"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var definitions: Dictionary = data.view.catalog.definitions
	var units: Dictionary = data.opening.units
	_check_units_present(expect, definitions, units)
	var flm: Dictionary = units["campaign-setup:134"]
	var assault: Dictionary = units["campaign-setup:324"]
	var guard_flm: Dictionary = units["campaign-setup:146"]
	_check_penalties(expect, definitions, flm, assault, guard_flm)
	_check_river_edges(expect, data)


static func _check_units_present(expect: Callable, definitions: Dictionary,
		units: Dictionary) -> void:
	var assault_count := 0
	var has_1890 := false
	for id: String in units:
		var unit: Dictionary = units[id]
		if SpecialRules.is_assault_unit(unit, definitions):
			assault_count += 1
		if SpecialRules.is_flamethrower_1890(unit, definitions):
			has_1890 = true
	expect.call(has_1890, "1.6c：01 盘面有 1890 喷火坦克营")
	expect.call(assault_count == 19, "1.6c：01 盘面 18 个突击旅 + 1890 共 19 枚")
	expect.call(not SpecialRules.is_assault_unit(units["campaign-setup:146"], definitions),
		"1.6c：31 Gd Flm Tk Bde 不是规则里的突击单位")


static func _check_penalties(expect: Callable, definitions: Dictionary, flm: Dictionary,
		assault: Dictionary, guard_flm: Dictionary) -> void:
	expect.call(SpecialRules.assault_ar_penalty(flm, definitions, true, "", true,
		false, false, false) == 0, "1.6c：1890 攻城市保留印刷 AR")
	expect.call(SpecialRules.assault_ar_penalty(flm, definitions, true, "", false,
		false, false, false) == -1, "1.6c：1890 攻普通格 AR-1")
	expect.call(SpecialRules.assault_ar_penalty(flm, definitions, true, "", false,
		false, false, true) == -1, "1.6c：1890 跨河 AR-1")
	expect.call(SpecialRules.assault_ar_penalty(flm, definitions, true, "", true,
		false, false, true) == -1, "1.6c：1890 跨河攻城市也不吃加成")
	expect.call(SpecialRules.assault_ar_penalty(assault, definitions, true, "", false,
		false, false, true) == 0, "1.6c：突击旅跨河保留印刷 AR")
	expect.call(SpecialRules.assault_ar_penalty(assault, definitions, true, "", false,
		false, false, false) == -1, "1.6c：突击旅攻普通格 AR-1")
	expect.call(SpecialRules.assault_ar_penalty(assault, definitions, false, "", true,
		false, false, false) == -1, "1.6c：突击旅防御 AR-1")
	expect.call(SpecialRules.assault_ar_penalty(guard_flm, definitions, true, "", true,
		false, false, false) == 0, "1.6c：非 1.6c 单位不套用该惩罚")


static func _check_river_edges(expect: Callable, data: Dictionary) -> void:
	var graph: Dictionary = data.view.mapGraph
	var seen := {}
	for key: String in graph.get("edges", {}):
		var edge: Variant = graph.edges[key]
		if not edge is Dictionary:
			continue
		var river := str((edge as Dictionary).get("river", ""))
		if river in ["volga", "major", "minor"]:
			seen[river] = true
		if seen.size() == 3:
			break
	expect.call(seen.has("volga") and seen.has("major") and seen.has("minor"),
		"1.6c：地图数据含 volga/major/minor 三种河")
	for key: String in graph.get("edges", {}):
		var edge: Variant = graph.edges[key]
		if not edge is Dictionary:
			continue
		var river := str((edge as Dictionary).get("river", ""))
		var parts: Array = key.split("|")
		if parts.size() != 2:
			continue
		if river in ["volga", "major", "minor"]:
			expect.call(CampaignVolga.is_river(graph, parts[0], parts[1]),
				"1.6c：%s 河格边算跨河" % river)
			return
