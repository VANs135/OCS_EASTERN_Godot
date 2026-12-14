extends RefCounted

## TTW 专规 1.3 罗马尼亚空军盒：容量 4、只能飞罗马尼亚境内、免费整修、只轴心可用、
## 任务结束必须回盒。境内集合来自 `campaign.borders.rumania` 的洪泛（1.3 引 2.5a）。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const RumaniaAirBox := preload("res://works/third-winter/rules/rumania_air_box.gd")
const AirBases := preload("res://works/third-winter/rules/air_bases.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Capture := preload("res://works/third-winter/rules/capture.gd")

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
	expect.call(RumaniaAirBox.configured(data), "1.3：专规集配了 borders.rumania，盒起飞限制生效")
	expect.call(not RumaniaAirBox.configured({}), "1.3：没配边界的剧本不启用盒起飞限制")
	var pieces: Array = []
	for i in 5:
		pieces.append({"id": "a%d" % i, "side": "axis", "kind": "aircraft", "active": true,
			"location": {"kind": "off-map-air"}})
	var five := {"pieces": pieces}
	expect.call(RumaniaAirBox.overflow(five, "axis") == 1, "1.3：盒内五架飞机记超额 1 架")
	(pieces[0] as Dictionary)["active"] = false
	expect.call(RumaniaAirBox.overflow(five, "axis") == 1,
		"1.3：四架 Active + 一架 Inactive 仍按总数记超额")
	pieces.pop_back()
	expect.call(RumaniaAirBox.overflow(five, "axis") == 0, "1.3：盒内四架不超额")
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
	_check_displacement(expect)
	_check_campaign_launch(expect)


## 9.14f：跑道易手后幸存飞机去「2 倍印刷航程内的任意友方空军基地」。
## 盒也是空军基地，但盒有归属：轴心＝罗马尼亚盒（1.3，C 图西缘外 10 格），
## 苏军只有剧本配了 `offMapAir` 的离图基地（06 p.43，东缘外 10 格）；超距不给盒。
static func _check_displacement(expect: Callable) -> void:
	var data := {
		"view": {
			"mapGraph": {"neighbors": {"C1.5": ["C2.5"], "C2.5": ["C1.5"]}, "edges": {}},
			"catalog": {"definitions": {"air1": {"kind": "aircraft", "range": 5, "rangeMove": 5}}},
			"scenario": {"offMapAir": {"bases": 2, "level": 3}},
		},
	}
	var axis_near := Capture.air_destinations({"id": "a1", "side": "axis", "definition": "air1"},
		false, "C1.5", [], data)
	expect.call(axis_near.has({"kind": "off-map-air", "box": RumaniaAirBox.NAME}),
		"9.14f：轴心飞机在盒距 10、2 倍航程 10 内可取罗马尼亚盒")
	var axis_far := Capture.air_destinations({"id": "a1", "side": "axis", "definition": "air1"},
		false, "C2.5", [], data)
	expect.call(not axis_far.has({"kind": "off-map-air", "box": RumaniaAirBox.NAME}),
		"9.14f：盒距 11 超出 2 倍航程 10，轴心飞机不能取盒")
	var soviet_boxed := Capture.air_destinations(
		{"id": "s1", "side": "soviet", "definition": "air1"}, false, "C2.5", [], data)
	expect.call(soviet_boxed.has({"kind": "off-map-air", "box": "east"}),
		"9.14f：苏军在配了 offMapAir 的剧本里取东侧离图基地")
	var no_box := data.duplicate(true)
	(no_box.view.scenario as Dictionary).erase("offMapAir")
	var soviet_plain := Capture.air_destinations(
		{"id": "s1", "side": "soviet", "definition": "air1"}, false, "C2.5", [], no_box)
	expect.call(soviet_plain.is_empty(), "9.14f：没配离图基地的剧本苏军无盒可取（超出即摧毁）")


## 1.3 战役入口：盒起飞限制必须挂在 `campaign_combat._declare_air_barrage` 上，
## 而不是只留在 08 的 `air_operations._launch`。用最小状态走真实公开入口。
static func _check_campaign_launch(expect: Callable) -> void:
	var data := _box_data()
	var state := _box_state()
	var declared := CampaignCombat.apply(state, "axis", {"type": "declare-campaign-barrage",
		"target": "C1.5", "aircraft": ["box1"]}, data)
	expect.call(declared.ok, declared.get("errorMessage", "1.3：盒内飞机可起飞"))
	if declared.ok:
		var short_range := true
		if declared.value.get("barrage") is Dictionary:
			short_range = declared.value.barrage.get("shortRange") == true
		elif declared.value.get("airFlak") is Dictionary:
			short_range = declared.value.airFlak.get("shortRange") == true
		expect.call(short_range, "1.3：盒到西缘 10 格按短程任务")
		var boxed := true
		for piece: Dictionary in (declared.value.opening.pieces as Array):
			if str(piece.get("id", "")) == "box1":
				boxed = str((piece.get("location", {}) as Dictionary).get("kind", "")) == "off-map-air"
		expect.call(boxed, "1.3：任务后飞机仍驻罗马尼亚盒")
	var outside := CampaignCombat.apply(state, "axis", {"type": "declare-campaign-barrage",
		"target": "C2.5", "aircraft": ["box1"]}, data)
	expect.call(not outside.ok and outside.errorCode == "rumania_air_box_bounds",
		"1.3：盒起飞不能打罗马尼亚境外")
	var short_data := data.duplicate(true)
	short_data.view.catalog.definitions.air1.combatStats.range = 9
	var too_far := CampaignCombat.apply(state, "axis", {"type": "declare-campaign-barrage",
		"target": "C1.5", "aircraft": ["box1"]}, short_data)
	expect.call(not too_far.ok and too_far.errorCode == "barrage_range",
		"1.3：盒到西缘按 10 格计航程")
	var over := state.duplicate(true)
	for index in 4:
		(over.opening.pieces as Array).append({"id": "extra%d" % index, "kind": "aircraft",
			"side": "axis", "definition": "air1", "location": {"kind": "off-map-air"},
			"reduced": false, "active": true})
	var overfull := CampaignCombat.apply(over, "axis", {"type": "declare-campaign-barrage",
		"target": "C1.5", "aircraft": ["box1"]}, data)
	expect.call(not overfull.ok and overfull.errorCode == "rumania_air_box_limit",
		"1.3：盒内五架现役时拒绝继续起飞")


static func _box_data() -> Dictionary:
	return {
		"campaign": {"borders": {"rumania": {"inside": ["C1.5"], "edge": ["C2.5"]}}},
		"view": {
			"mapGraph": {
				"neighbors": {"C1.5": ["C2.5"], "C2.5": ["C1.5"]},
				"terrains": {"C1.5": ["Open"], "C2.5": ["Open"]},
				"edges": {},
			},
			"catalog": {"definitions": {"air1": {"kind": "aircraft", "side": "axis",
				"combatStats": {"bombing": 3, "range": 10}}}},
		},
	}


static func _box_state() -> Dictionary:
	return {
		"opening": {
			"units": {"d1": {"side": "soviet", "combat": true, "hex": "C1.5",
				"printedRe": 2, "currentRe": 2, "stepsLost": 0, "printedSteps": 2,
				"actionRating": 2, "kind": "land"},
				"d2": {"side": "soviet", "combat": true, "hex": "C2.5",
					"printedRe": 2, "currentRe": 2, "stepsLost": 0, "printedSteps": 2,
					"actionRating": 2, "kind": "land"}},
			"pieces": [{"id": "box1", "kind": "aircraft", "side": "axis", "definition": "air1",
				"location": {"kind": "off-map-air"}, "reduced": false, "active": true}],
			"hexControl": {},
		},
		"cursor": {"phase": "reaction", "phasing": "soviet", "first": "soviet"},
		"lateTurnSegment": "shooting",
		"weather": {"ground": "dry", "flight": "normal"},
		"rng": Rng.create_rng_state(11.0),
		"supplyDumps": {"soviet": {}, "axis": {}},
		"turn": 1,
	}
