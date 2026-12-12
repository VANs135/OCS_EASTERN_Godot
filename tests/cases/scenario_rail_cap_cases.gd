extends RefCounted

## TTW 各剧本 Set-Up Information「Rail Cap」落到运力（§13.3 只在移动阶段按回合记账）。
## 原文：02 p.11 苏 8 / 轴 p.17 10；03 p.22 苏 8.5 / 轴 p.27 10；04 p.33 苏 6 / 轴 p.35 6；
## 05 p.37 苏 4.5 / 轴 p.40 5；06 p.43 苏 4 / 轴 p.46 5；07 p.49 苏 None / 轴 p.51 None。
## 01 不登记 railCap，仍按 TTW_Soviet_OOA 的 6/24/58 回合台阶与轴心固定 10。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const RailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")

const PACKS := [
	{"file": "02-opening-data.json", "id": "02-gotterdammerung", "soviet": 8.0, "axis": 10.0},
	{"file": "03-opening-data.json", "id": "03-red-thunder", "soviet": 8.5, "axis": 10.0},
	{"file": "04-opening-data.json", "id": "04-mansteins-fire-brigade", "soviet": 6.0, "axis": 6.0},
	{"file": "05-opening-data.json", "id": "05-ii-ss-pz-corps-strike", "soviet": 4.5, "axis": 5.0},
	{"file": "06-opening-data.json", "id": "06-rumanian-finish", "soviet": 4.0, "axis": 5.0},
]
const PACK_REL := "works/third-winter/data/packs/%s"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for row: Dictionary in PACKS:
		var state := _state(str(row.file), str(row.id), expect)
		if state.is_empty():
			continue
		var label := str(row.id)
		expect.call(is_equal_approx(RailTransport.capacity("soviet", 1, state),
			float(row.soviet)), "%s 苏军铁路容量取剧本值" % label)
		expect.call(is_equal_approx(RailTransport.capacity("axis", 1, state),
			float(row.axis)), "%s 轴心铁路容量取剧本值" % label)
		expect.call(is_equal_approx(RailTransport.remaining(state, "soviet", 1),
			float(row.soviet)), "%s 首回合余量等于容量" % label)
	_test_none_rail(expect)
	_test_campaign_ramp(expect)


## 07「Rail Cap: None」：双方都返回 -1，余量同为 -1，铁路动作会被 rail_capacity_unavailable 拒。
static func _test_none_rail(expect: Callable) -> void:
	var state := _state("07-opening-data.json", "07-hubes-pocket", expect)
	if state.is_empty():
		return
	expect.call(RailTransport.capacity("soviet", 1, state) < 0.0, "07 苏军无铁路容量")
	expect.call(RailTransport.capacity("axis", 1, state) < 0.0, "07 轴心无铁路容量")
	expect.call(RailTransport.remaining(state, "axis", 1) < 0.0, "07 轴心余量为 -1")


## 01 不写 railCap：仍走 OOA 台阶，轴心固定 10。
static func _test_campaign_ramp(expect: Callable) -> void:
	var state := _state("01-opening-data.json", "01-dnepr-battles", expect)
	if state.is_empty():
		return
	expect.call(state.get("railCap") == null, "01 不登记剧本运力")
	expect.call(is_equal_approx(RailTransport.capacity("soviet", 1, state), 7.0),
		"01 第 1 回合苏军 7")
	expect.call(is_equal_approx(RailTransport.capacity("soviet", 6, state), 7.5),
		"01 第 6 回合苏军 7.5")
	expect.call(is_equal_approx(RailTransport.capacity("soviet", 24, state), 8.0),
		"01 第 24 回合苏军 8")
	expect.call(is_equal_approx(RailTransport.capacity("soviet", 58, state), 8.5),
		"01 第 58 回合苏军 8.5")
	expect.call(is_equal_approx(RailTransport.capacity("axis", 63, state), 10.0),
		"01 轴心全程 10")


static func _state(file: String, id: String, expect: Callable) -> Dictionary:
	var bundle := ScorpionData.read_for(PACK_REL % file, id)
	expect.call(bundle.ok, "%s 数据包可读" % id)
	if not bundle.ok:
		return {}
	var data: Dictionary = bundle.value
	var made := Campaign.create_record(data.opening, 9.0, data)
	expect.call(made.ok, "%s 可建盘" % id)
	if not made.ok:
		return {}
	var state: Dictionary = made.value.state
	return state