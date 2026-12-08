extends RefCounted

## 剧本 01 开局补给 trace 原生用例。
## 对照 TS dnieperGroundMovementBoard.traceSupply：815 枚初设地面单位逐枚同布尔。
## 随机警戒营在开局由池抽取，不在只读包的固定单位表里。
## 只读初设包，不推进回合；覆盖边缘源、初设控制、HQ 投送、Kessel、可卸载格、
## Kherson 铁路轮渡与未抵消敌 ZOC。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"

const AXIS_SOURCES := 59
const SOVIET_SOURCES := 21
# 随源库验收基线：初设控制格随地图库改动同步更新，不是规则常量。
# 这里数的是 facts()["controlled"]：己方聚落 52 + 己方 Railhead 端头 6（1.2b/13.3c 卸车格资格），占领本身仍在 hexControl。
const AXIS_CONTROLLED := 159
const SOVIET_CONTROLLED := 58
const AXIS_HQ := 27
const SOVIET_HQ := 27
# 3.3a-B 后：原 64 个城市/POI/铁路端头 + B53.1、B35.17 两个方面军 HQ 格。
const DETRAINABLE := 66
const GROUND_UNITS := 815


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 补给数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_facts(expect, data)
	_check_trace(expect, data)


static func _check_facts(expect: Callable, data: Dictionary) -> void:
	var axis := CampaignSupply.facts(data, "axis")
	var soviet := CampaignSupply.facts(data, "soviet")
	var axis_sources: Array = axis.sources
	var soviet_sources: Array = soviet.sources
	var axis_controlled: Array = axis.controlled
	var soviet_controlled: Array = soviet.controlled
	var axis_hq: Array = axis.headquarters
	var soviet_hq: Array = soviet.headquarters
	var axis_combat: Array = axis.enemyCombat
	var axis_zoc: Array = axis.unnegatedEnemyZoc
	expect.call(axis_sources.size() == AXIS_SOURCES,
		"01 轴心边缘补给源 %d · 实 %d" % [AXIS_SOURCES, axis_sources.size()])
	expect.call(soviet_sources.size() == SOVIET_SOURCES,
		"01 苏军边缘补给源 %d · 实 %d" % [SOVIET_SOURCES, soviet_sources.size()])
	expect.call(axis_controlled.size() == AXIS_CONTROLLED,
		"01 轴心初设控制 %d 格 · 实 %d" % [AXIS_CONTROLLED, axis_controlled.size()])
	expect.call(soviet_controlled.size() == SOVIET_CONTROLLED,
		"01 苏军初设控制 %d 格 · 实 %d" % [SOVIET_CONTROLLED, soviet_controlled.size()])
	expect.call(axis_hq.size() == AXIS_HQ,
		"01 轴心可投送 HQ %d · 实 %d" % [AXIS_HQ, axis_hq.size()])
	expect.call(soviet_hq.size() == SOVIET_HQ,
		"01 苏军可投送 HQ %d · 实 %d" % [SOVIET_HQ, soviet_hq.size()])
	var unload := CampaignSupply.detrainable_hexes(data)
	expect.call(unload.size() == DETRAINABLE, "01 可卸载格 %d · 实 %d" % [DETRAINABLE, unload.size()])
	expect.call(unload.has("D55.5") and unload.has("D55.9"),
		"Village 上的书明 Railhead 仍是可卸载格")
	expect.call(unload.has("B53.1") and unload.has("B35.17"),
		"方面军 HQ 占据格动态成为可卸载格（3.3a-B）")
	expect.call(not unload.has("A10.16"), "普通 Village 不是可卸载格")

	var kessel := false
	for hq: Dictionary in axis.headquarters:
		if hq.get("kessel") == true:
			kessel = true
	expect.call(kessel, "轴心 Kessel HQ 作为 selfContained 源并入")
	var soviet_kessel := false
	for hq: Dictionary in soviet.headquarters:
		if hq.get("kessel") == true:
			soviet_kessel = true
	expect.call(not soviet_kessel, "苏军不并入 Kessel 源")
	expect.call(axis_combat.size() > 0 and axis_zoc.size() > 0,
		"01 轴心面对敌战斗格与未抵消 ZOC")


## 815 枚初设单位逐枚比对；随机警戒营由开局池抽取，不在这张只读表里。
static func _check_trace(expect: Callable, data: Dictionary) -> void:
	var expected: Dictionary = data.view.get("supply", {})
	var total := 0
	var missed := 0
	var dropped := {}
	for side: String in ["axis", "soviet"]:
		var want: Dictionary = expected.get(side, {})
		var net := CampaignSupply.network(data, side)
		var units: Dictionary = data.opening.units
		for id: String in want:
			var unit: Dictionary = units.get(id, {})
			var hex := str(unit.get("hex", ""))
			var mobility := str(unit.get("traceDrawMobility", unit.get("mobility", "leg")))
			var actual: bool = net.has_trace(hex, mobility)
			total += 1
			if actual and not bool(want[id]):
				# TS 把补给线当"5 MP 到源"，未实现 v4.3 §12.6a 的"沿公路/铁路不限长度"，
				# 逐格对照时这里是它少判的那批（应为有补给）。
				missed += 1
			elif (not actual) and bool(want[id]):
				dropped[hex] = true
	expect.call(total == GROUND_UNITS, "01 补给 trace 覆盖 %d 枚地面单位 · 实 %d" % [GROUND_UNITS, total])
	# TS 判有补给、按 v4.3 口径断掉的，只允许波尔塔瓦 B41.6（剧本明文：被围，连不上源）。
	expect.call(dropped.keys() == ["B41.6"], "01 按 §12.6a 断掉的格只有波尔塔瓦 B41.6 · 实 %s" % str(dropped.keys()))
	expect.call(missed > 0, "01 TS 少判的沿路补给单位已计入 · 实 %d" % missed)

	var summary := {}
	for side: String in ["axis", "soviet"]:
		var count := 0
		var inside: Dictionary = CampaignSupply.trace_units(data, side)
		for value: bool in inside.values():
			if value:
				count += 1
		summary[side] = [count, inside.size()]
	expect.call(summary.axis == [314, 325], "01 轴心开局在补给 314/325 · 实 %s" % str(summary.axis))
	expect.call(summary.soviet == [488, 490], "01 苏军开局在补给 488/490 · 实 %s" % str(summary.soviet))
