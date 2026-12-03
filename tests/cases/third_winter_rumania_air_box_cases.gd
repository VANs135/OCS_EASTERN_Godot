extends RefCounted

## TTW 专规 1.3 罗马尼亚空军盒：容量 4、只能飞罗马尼亚境内、免费整修、只轴心可用、
## 任务结束必须回盒。境内集合来自 `campaign.borders.rumania` 的洪泛（1.3 引 2.5a）。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const RumaniaAirBox := preload("res://works/third-winter/rules/rumania_air_box.gd")
const AirBases := preload("res://works/third-winter/rules/air_bases.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（罗马尼亚空军盒）"))
	if not bundle.ok:
		return
	var data: Dictionary = (bundle.value as Dictionary).duplicate(true)
	expect.call(RumaniaAirBox.is_box({"kind": "off-map-air"})
		and not RumaniaAirBox.is_box({"kind": "hex", "hex": "C38.15"}), "盒外基地只认 off-map-air")
	expect.call(RumaniaAirBox.refit_free(), "1.3：驻盒飞机免费整修")
	expect.call(RumaniaAirBox.usable_by("axis") and not RumaniaAirBox.usable_by("soviet"), "1.3：只有轴心能用该盒")
	# 境内判定：Kishinev 在内，Kiev / A12.10 在外（与边界用例同一口径）。
	expect.call(RumaniaAirBox.target_in_rumania("C38.15", data), "1.3：罗马尼亚境内格（Kishinev C38.15）可作目标")
	expect.call(not RumaniaAirBox.target_in_rumania("B3.24", data)
		and not RumaniaAirBox.target_in_rumania("A12.10", data), "1.3：罗马尼亚境外格不能作盒起飞目标")
	expect.call(RumaniaAirBox.configured(data), "1.3：01 包配了 borders.rumania，盒起飞限制生效")
	expect.call(not RumaniaAirBox.configured({}), "1.3：没配边界的剧本不启用盒起飞限制")
	var pieces: Array = []
	for i in 5:
		pieces.append({"id": "a%d" % i, "side": "axis", "kind": "aircraft", "active": true,
			"location": {"kind": "off-map-air"}})
	var five := {"pieces": pieces}
	expect.call(RumaniaAirBox.overflow(five, "axis") == 1, "1.3：盒内五架 Active 记超额 1 架")
	(pieces[0] as Dictionary)["active"] = false
	expect.call(RumaniaAirBox.overflow(five, "axis") == 0, "1.3：四架 Active 不超额")
	expect.call(RumaniaAirBox.overflow({"pieces": []}, "axis") == 0, "1.3：空盒不超额")

	# 1.3 十格：盒对 C 图西缘任意格恰 10 格；C 图内部与跨图目标按「10 + 到西缘最短格距」。
	expect.call(RumaniaAirBox.distance_to("C1.5", data) == 10,
		"1.3：盒到 C 图西缘格 C1.5 恰 10 格")
	expect.call(RumaniaAirBox.distance_to("C5.3", data) == 14,
		"1.3：盒到 C5.3 = 10 + 西缘距离 4")
	expect.call(RumaniaAirBox.distance_to("A1.0", data) == 11,
		"1.3：跨图目标计入跨图邻接（A1.0 邻 C1.33）")
	expect.call(RumaniaAirBox.distance_to("D55.5", data) > 10, "1.3：D 图目标 = 10 + 跨图步数")
	expect.call(RumaniaAirBox.distance_to("nosuch.1", data) == 999, "1.3：非法格号返回 999")
	var box := {"kind": "off-map-air"}
	var near := {"kind": "hex", "hex": "C1.5"}
	var far := {"kind": "hex", "hex": "C5.3"}
	expect.call(AirBases.in_range(box, near, 10, data) and not AirBases.in_range(box, far, 10, data),
		"1.3：航程 10 的飞机能从盒飞到西缘，飞不到 C5.3")
	expect.call(AirBases.in_range(box, far, 10), "未配边界的剧本盒起飞仍按正常航程放行")
