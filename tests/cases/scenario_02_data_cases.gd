extends RefCounted

## TTW 02「诸神黄昏」p.11 的三处数据事实：
## 4 号乌克兰方面军 HQ（D44.01，守势，>3 回合）与第 4 套方面军炮兵标记；
## 伏尔加桥初始桥况（D35.13 完好、D25.04 被毁、其余已由苏军修复）；
## 铁路容量 8 / 10。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Volga := preload("res://works/third-winter/rules/campaign_volga.gd")

const PACK := "works/third-winter/data/packs/02-opening-data.json"
const SCENARIO := "02-gotterdammerung"

const INTACT_EDGE := "D35.12|D35.13"
const DESTROYED_EDGE := "D24.4|D25.4"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(PACK, SCENARIO)
	expect.call(bundle.ok, "02 数据包可读")
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var made := Campaign.create_record(data.opening, 11.0, data)
	expect.call(made.ok, "02 可建盘")
	if not made.ok:
		return
	var state: Dictionary = made.value.state
	_test_fourth_front(state, expect)
	_test_bridges(state, data, expect)
	_test_rail_cap(state, expect)


static func _test_fourth_front(state: Dictionary, expect: Callable) -> void:
	var fronts: Array = state.get("campaign", {}).get("fronts", [])
	expect.call(fronts.size() == 4, "02 四个方面军")
	var fourth := {}
	for front: Dictionary in fronts:
		if int(front.get("front", 0)) == 4:
			fourth = front
	expect.call(not fourth.is_empty(), "02 有第 4 方面军条目")
	if fourth.is_empty():
		return
	expect.call(str(fourth.get("posture", "")) == "regrouping", "第 4 方面军守势")
	expect.call(int(fourth.get("turnsInPosture", 0)) >= 4, "第 4 方面军已守势 3 回合以上")
	var hq_id := str(fourth.get("hqId", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	expect.call(units.has(hq_id), "第 4 方面军 HQ 在盘上")
	if not units.has(hq_id):
		return
	var hq: Dictionary = units[hq_id]
	expect.call(str(hq.get("definition", "")) == "hq:id:4547", "HQ 是 4th Ukr Front")
	expect.call(str(hq.get("hex", "")) == "D44.1", "HQ 在 D44.01")
	expect.call(str(hq.get("hqKind", "")) == "front", "HQ 记为方面军级")
	var markers: Array = state.get("campaign", {}).get("barrageMarkers", [])
	var marker_four := {}
	for marker: Dictionary in markers:
		if int(marker.get("front", 0)) == 4:
			marker_four = marker
	expect.call(not marker_four.is_empty(), "第 4 套弹幕标记存在")
	if not marker_four.is_empty():
		expect.call(str(marker_four.get("state", "")) == "track", "第 4 弹幕标记在 1 号轨格")
		expect.call(str(marker_four.get("frontHqId", "")) == hq_id, "弹幕标记挂在该 HQ")
	# p.11：第 1、第 2 乌克兰进攻，第 3、第 4 守势。
	var postures := {}
	for front: Dictionary in fronts:
		postures[int(front.get("front", 0))] = str(front.get("posture", ""))
	expect.call(postures.get(1, "") == "offensive" and postures.get(2, "") == "offensive",
		"第 1、第 2 方面军进攻")
	expect.call(postures.get(3, "") == "regrouping", "第 3 方面军守势")


static func _test_bridges(state: Dictionary, data: Dictionary, expect: Callable) -> void:
	var records: Dictionary = state.get("volgaBridges", {})
	expect.call(records.size() == 9, "02 逐边登记 9 座伏尔加桥")
	expect.call(str(records.get(INTACT_EDGE, {}).get("condition", "")) == "intact",
		"D35.13 的桥完好")
	expect.call(str(records.get(DESTROYED_EDGE, {}).get("condition", "")) == "destroyed",
		"D25.04 的桥开局被毁")
	expect.call(str(records.get("D39.26|D40.26", {}).get("condition", "")) == "repaired",
		"其余桥已由苏军修复")
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	expect.call(Volga.condition(state, graph, "D35.12", "D35.13") == "intact", "完好桥取 intact")
	expect.call(Volga.condition(state, graph, "D24.4", "D25.4") == "destroyed", "被毁桥取 destroyed")
	var mover := {"side": "soviet", "combat": true}
	var at_fourth := Volga.decisions_at(state, graph, mover, "D44.15")
	expect.call(at_fourth.has("D43.15|D44.15"), "修复桥在首次接近时仍可炸（1.4a）")
	expect.call(at_fourth.has("D43.16|D44.15"), "同格另一端也提出炸桥")
	var at_destroyed := Volga.decisions_at(state, graph, mover, "D25.4")
	expect.call(not at_destroyed.has(DESTROYED_EDGE), "已毁桥不再提炸桥")
	var axis_mover := {"side": "axis", "combat": true}
	expect.call(Volga.decisions_at(state, graph, axis_mover, "D44.15").is_empty(),
		"只有苏军推进才触发炸桥")


static func _test_rail_cap(state: Dictionary, expect: Callable) -> void:
	var cap: Dictionary = state.get("railCap", {})
	expect.call(float(cap.get("soviet", 0)) == 8.0, "02 苏军铁路容量 8")
	expect.call(float(cap.get("axis", 0)) == 10.0, "02 轴心铁路容量 10")