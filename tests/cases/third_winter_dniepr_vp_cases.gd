extends RefCounted

## TTW SR §5.0a dniepr_line 定时 VP：1944-02-01 苏军清整，轴心战斗单位与
## Kiev B4.24–Dnepropetrovsk D44.24 之间的河段相邻即 −1。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignVictory := preload("res://works/third-winter/rules/campaign_victory.gd")
const DnieperRiver := preload("res://works/third-winter/rules/dnieper_river.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（dniepr_line）"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_line_off(expect, data)
	_check_line_on(expect, data)
	_check_geometry(expect, data)
	_check_nikopol(expect, data)


## 轴心战斗单位离河 → 不记分；非战斗单位贴近河也不算。
static func _check_line_off(expect: Callable, data: Dictionary) -> void:
	var state := _state(data)
	# 初设德军本就贴着第聂伯河，负例先把既有轴心单位降为非战斗，再放一个远离河段的战斗单位。
	for key: Variant in state.opening.units.keys():
		var unit: Dictionary = state.opening.units[key]
		if unit.get("side") == "axis":
			unit["combat"] = false
	state.opening.units["test:far"] = {"side": "axis", "combat": true, "hex": "A10.10"}
	CampaignVictory.settle_cleanup(state, "soviet", data)
	var vp: Dictionary = state.campaign.vp
	expect.call(vp.score == 0 and vp.ledger.is_empty(), "不在河段旁、或非战斗单位都不记 dniepr_line")


## 轴心战斗单位邻河段区间 → −1；同一窗口重复清整只记一次。
static func _check_line_on(expect: Callable, data: Dictionary) -> void:
	var state := _state(data)
	state.opening.units["test:line"] = {"side": "axis", "combat": true, "hex": "B4.23"}
	CampaignVictory.settle_cleanup(state, "soviet", data)
	var vp: Dictionary = state.campaign.vp
	expect.call(vp.score == -1 and vp.ledger.size() == 1
		and str(vp.ledger[0].source) == "dniepr_line_timed", "邻河段记 dniepr_line −1")
	CampaignVictory.settle_cleanup(state, "soviet", data)
	expect.call(state.campaign.vp.score == -1 and state.campaign.vp.ledger.size() == 1,
		"同一日期重复清整不重复记分")


## 区间端点在河上且路径连通；尼科波尔在河上，故"河以南"须靠邻格行号判定。
static func _check_geometry(expect: Callable, data: Dictionary) -> void:
	var span := DnieperRiver.span(data, "B4.24", "D44.24")
	expect.call(span.size() > 50 and span.has("B4.24") and span.has("D44.24"),
		"河段区间从基辅连通到第聂伯罗彼得罗夫斯克")
	expect.call(DnieperRiver.is_on("D35.13", data), "尼科波尔格在河段上")
	expect.call(DnieperRiver.distance(data, "D35.11", "D35.13", 5) == 2, "尼科波尔南邻距 2")
	expect.call(DnieperRiver.south_of("D35.11", data), "D35.11 判为河以南")
	expect.call(not DnieperRiver.south_of("D35.20", data), "D35.20 判为河以北")


## 5.0a nikopol：占 D35.13 + 另有 10 个"河以南、5 格内"的轴心战斗单位格记 −1；差一格不记。
static func _check_nikopol(expect: Callable, data: Dictionary) -> void:
	var ring := ["D35.11", "D34.10", "D34.9", "D33.10", "D35.10", "D36.10",
		"D37.10", "D35.9", "D36.9", "D34.8"]
	var state := _state(data)
	_demote_axis(state)
	state.opening.units["test:nikopol"] = {"side": "axis", "combat": true, "hex": "D35.13"}
	for index in ring.size():
		state.opening.units["test:nikopol-%d" % index] = {"side": "axis", "combat": true,
			"hex": ring[index]}
	CampaignVictory.settle_cleanup(state, "soviet", data)
	var vp: Dictionary = state.campaign.vp
	expect.call(vp.score == -1 and vp.ledger.size() == 1
		and str(vp.ledger[0].source) == "nikopol_timed", "占尼科波尔 + 10 个南岸格记 −1")
	var thin := _state(data)
	_demote_axis(thin)
	thin.opening.units["test:nikopol"] = {"side": "axis", "combat": true, "hex": "D35.13"}
	for index in range(ring.size() - 1):
		thin.opening.units["test:nikopol-%d" % index] = {"side": "axis", "combat": true,
			"hex": ring[index]}
	CampaignVictory.settle_cleanup(thin, "soviet", data)
	expect.call(thin.campaign.vp.score == 0 and thin.campaign.vp.ledger.is_empty(),
		"只有 9 个南岸格不记尼科波尔")


static func _demote_axis(state: Dictionary) -> void:
	for key: Variant in state.opening.units.keys():
		var unit: Dictionary = state.opening.units[key]
		if unit.get("side") == "axis":
			unit["combat"] = false


static func _state(data: Dictionary) -> Dictionary:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var record: Dictionary = created.value
	var state: Dictionary = record.state
	state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "cleanup"}
	state.turn = 26
	state["when"] = {"date": "1944-02-01"}
	state.opening.units.erase("test:far")
	state.opening.units.erase("test:line")
	state.opening.units.erase("test:support")
	return state
