extends RefCounted

## TTW 3.4a/b — 方面军炮兵弹幕标记（08 原生对局）。
## 3.4a：标记在空军/海军轰炸环节放进目标格（须邻苏军战斗单位、在司令部投送距离内），
##       同格或相连格的战斗面炮兵免费轰炸该格与至多两个相邻格，每门只炸一格（1.6d 可拆 RE）。
## 3.4b：免费齐射结束后翻面并前推 9 回合，在该回合苏军增援阶段转回 Ready。
## 08 p.53：不用 Front HQ；两枚标记仅第 1 回合可用；本剧本没有方面军 HQ 可画边界，
## 3.4a「对应方面军」的分界沿用空军集团军列号分区，只约束标记放置格：第 1 乌克兰（2 空军军）
## ≤ s8.xx 列（含），第 2 乌克兰（5 空军军）≥ s9.01 列（含）；免费齐射仍按「标记格 + 相邻格」。

const JsonFile := preload("res://scripts/data/json_file.gd")
const FrontBarrage := preload("res://works/third-winter/rules/front_barrage_markers.gd")
const SupplyPhase := preload("res://works/third-winter/rules/supply_phase.gd")
const Barrage := preload("res://works/third-winter/rules/barrage.gd")
const CampaignScenarioRules := preload("res://works/third-winter/rules/campaign_scenario_rules.gd")
const SeriesBarrage := preload("res://scripts/rules/series/barrage.gd")

const PACK := "works/third-winter/data/packs/08-barrage.json"
## 夹具里 s19.05 的两门 84 因子炮兵（射程 3），可覆盖 s17.02 的标记区。
const BATTERY_A := "setup:land:id:2478:1"
const BATTERY_B := "setup:land:id:2477:1"
## 相邻两格炮兵（s2.14 与 s2.16 不相连），用于炮组连通性判定。
const BATTERY_FAR := "setup:land:id:2457:1"
## 第 2 方面军（5 空军军，s9.xx 以东）的标记格与靶格。
const MARKER_CENTER := "s17.02"
const TARGET_ONE := "s17.03"
## 第 1 方面军（2 空军军，s8.xx 以西）的标记格：s1.10 可放；s8.14 紧贴分界，邻格含 s9.xx。
const FRONT1_HEX := "s1.10"
const FRONT1_EDGE_CENTER := "s8.14"
const FRONT1_EDGE_CROSS := "s9.14"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := _bundle()
	if bundle.is_empty():
		expect.call(false, "08 方面军弹幕 · 夹具可读")
		return
	_test_segment_close(expect, bundle)
	_test_placement(expect, bundle)
	_test_volley(expect, bundle)
	_test_rotation(expect, bundle)


## OCS 4.3 §2.2：移动阶段收口先关移动环节、进入空军/海军轰炸环节，第二次收口才进补给阶段。
static func _test_segment_close(expect: Callable, bundle: Dictionary) -> void:
	var state := _base(bundle)
	state["movementSegment"] = ""
	var first := SupplyPhase.complete_movement(state, "soviet", bundle.data)
	expect.call(first.ok, "08 方面军弹幕 · 第一次结束移动放行")
	if not first.ok:
		return
	expect.call(str(first.value.get("movementSegment", "")) == "barrage",
		"08 方面军弹幕 · 第一次收口进入空军/海军轰炸环节")
	expect.call(str(first.value.cursor.get("phase", "")) == "movement",
		"08 方面军弹幕 · 轰炸环节仍属移动阶段")
	var second := SupplyPhase.complete_movement(first.value, "soviet", bundle.data)
	expect.call(second.ok, "08 方面军弹幕 · 第二次收口放行")
	if second.ok:
		expect.call(str(second.value.cursor.get("phase", "")) == "supply",
			"08 方面军弹幕 · 第二次收口才进补给阶段")
		expect.call(str(second.value.get("movementSegment", "")) == "",
			"08 方面军弹幕 · 进补给后清掉环节标记")
		expect.call(second.value.get("supply") != null, "08 方面军弹幕 · 补给窗口已开")


static func _test_placement(expect: Callable, bundle: Dictionary) -> void:
	# 08 p.53 的空军集团军列号分界：第 1 乌克兰＝2 空军军 ≤ s8.xx；第 2 乌克兰＝5 空军军 ≥ s9.xx。
	var rules_data: Dictionary = {"view": {"scenario": {"id": "08-korsun-pocket"}}}
	expect.call(CampaignScenarioRules.front_air_armies(rules_data) == {"1": "2", "2": "5"},
		"08 方面军弹幕 · 方面军↔空军集团军配对来自剧本数据")
	expect.call(CampaignScenarioRules.front_column_refusal(rules_data, 1, "s8.01") == "",
		"08 方面军弹幕 · 第 1 方面军可到 s8.xx 列（含）")
	expect.call(CampaignScenarioRules.front_column_refusal(rules_data, 1, "s9.01") == "ttw:air-army-column",
		"08 方面军弹幕 · 第 1 方面军不得过 s9.xx 列")
	expect.call(CampaignScenarioRules.front_column_refusal(rules_data, 2, "s9.01") == "",
		"08 方面军弹幕 · 第 2 方面军可到 s9.01 列（含）")
	expect.call(CampaignScenarioRules.front_column_refusal(rules_data, 2, "s8.01") == "ttw:air-army-column",
		"08 方面军弹幕 · 第 2 方面军不得过 s8.xx 列")
	expect.call(CampaignScenarioRules.front_column_refusal(
		{"view": {"scenario": {"id": "01-dnepr-battles"}}}, 1, "s9.01") == "",
		"08 方面军弹幕 · 未登记分区的剧本不套用列号分界")
	var state := _base(bundle)
	var placed := FrontBarrage.apply(state, "soviet",
		{"type": "declare-front-barrage", "front": 1, "target": FRONT1_HEX}, bundle.data)
	expect.call(placed.ok, "08 方面军弹幕 · 第 1 方面军标记可放进其分区内邻接苏军战斗单位的格")
	if not placed.ok:
		return
	expect.call(str(placed.value.get("frontBarrage", {}).get("center", "")) == FRONT1_HEX,
		"08 方面军弹幕 · 标记格落到盘面")
	expect.call(str(placed.value.get("frontBarrage", {}).get("hqId", "")) != "",
		"08 方面军弹幕 · 记录投送的司令部")
	var again := FrontBarrage.apply(placed.value, "soviet",
		{"type": "declare-front-barrage", "front": 2, "target": MARKER_CENTER}, bundle.data)
	expect.call(_code(again) == "front_barrage_open", "08 方面军弹幕 · 同一环节只能进行一枚标记")
	## 分界：两枚标记各守自己空军集团军的那一侧。
	var west_to_east := FrontBarrage.apply(state, "soviet",
		{"type": "declare-front-barrage", "front": 1, "target": MARKER_CENTER}, bundle.data)
	expect.call(_code(west_to_east) == "front_barrage_column",
		"08 方面军弹幕 · 第 1 方面军标记不得放进 5 空军军分区")
	var east := FrontBarrage.apply(state, "soviet",
		{"type": "declare-front-barrage", "front": 2, "target": MARKER_CENTER}, bundle.data)
	expect.call(east.ok, "08 方面军弹幕 · 第 2 方面军标记可放进 5 空军军分区")
	if east.ok:
		expect.call(int(east.value.get("frontBarrage", {}).get("front", 0)) == 2,
			"08 方面军弹幕 · 在用的标记记下方面军号")
	var east_to_west := FrontBarrage.apply(state, "soviet",
		{"type": "declare-front-barrage", "front": 2, "target": FRONT1_HEX}, bundle.data)
	expect.call(_code(east_to_west) == "front_barrage_column",
		"08 方面军弹幕 · 第 2 方面军标记不得放进 2 空军军分区")
	var far := FrontBarrage.apply(state, "soviet",
		{"type": "declare-front-barrage", "front": 2, "target": "s13.11"}, bundle.data)
	expect.call(_code(far) == "front_barrage_target", "08 方面军弹幕 · 标记格须邻接苏军战斗单位")
	var late := _base(bundle)
	late["turn"]["number"] = 2
	late["cursor"]["turn"] = 2
	var refused := FrontBarrage.apply(late, "soviet",
		{"type": "declare-front-barrage", "front": 2, "target": MARKER_CENTER}, bundle.data)
	expect.call(_code(refused) == "front_barrage_turn", "08 方面军弹幕 · 标记仅第 1 回合可用（p.53）")
	var supplied := _base(bundle)
	supplied["cursor"]["phase"] = "supply"
	expect.call(_code(FrontBarrage.apply(supplied, "soviet",
		{"type": "declare-front-barrage", "front": 1, "target": FRONT1_HEX}, bundle.data)) == "front_barrage_window",
		"08 方面军弹幕 · 非轰炸环节不得花用标记")


static func _test_volley(expect: Callable, bundle: Dictionary) -> void:
	var state := _with_marker(_base(bundle))
	var fired := FrontBarrage.apply(state, "soviet",
		{"type": "front-barrage-volley", "target": TARGET_ONE,
			"batteries": [{"unitId": BATTERY_A}]}, bundle.data)
	expect.call(fired.ok, "08 方面军弹幕 · 标记区内的炮兵可免费齐射")
	if fired.ok:
		var barrage: Dictionary = fired.value.get("barrage", {})
		expect.call(int(barrage.get("cost", -1)) == 0, "08 方面军弹幕 · 免费齐射不计补给费")
		expect.call(barrage.get("free") == true, "08 方面军弹幕 · 记下这是免费齐射")
		expect.call(int(barrage.get("front", 0)) == 2, "08 方面军弹幕 · 齐射归属第 2 方面军标记")
		expect.call(float(barrage.get("strength", 0)) > 0, "08 方面军弹幕 · 免费齐射仍按强度列结算")
		var pending := FrontBarrage.apply(fired.value, "soviet",
			{"type": "front-barrage-volley", "target": "s17.04", "batteries": [{"unitId": BATTERY_B}]},
			bundle.data)
		expect.call(_code(pending) == "front_barrage_pending", "08 方面军弹幕 · 先结算上一发")
	var outside := FrontBarrage.apply(state, "soviet",
		{"type": "front-barrage-volley", "target": "s15.01", "batteries": [{"unitId": BATTERY_A}]}, bundle.data)
	expect.call(_code(outside) == "front_barrage_scope", "08 方面军弹幕 · 只能炸标记格与两个相邻格")
	var infantry := FrontBarrage.apply(state, "soviet",
		{"type": "front-barrage-volley", "target": TARGET_ONE,
			"batteries": [{"unitId": "setup:land:id:2073:1"}]}, bundle.data)
	expect.call(_code(infantry) == "front_barrage_battery", "08 方面军弹幕 · 只有炮兵能打")
	var moving := state.duplicate(true)
	moving.units[BATTERY_A]["moveMode"] = true
	expect.call(_code(FrontBarrage.apply(moving, "soviet",
		{"type": "front-barrage-volley", "target": TARGET_ONE, "batteries": [{"unitId": BATTERY_A}]},
		bundle.data)) == "front_barrage_battery", "08 方面军弹幕 · 移动面炮兵不得开火")
	var split := FrontBarrage.apply(state, "soviet",
		{"type": "front-barrage-volley", "target": TARGET_ONE,
			"batteries": [{"unitId": BATTERY_A}, {"unitId": BATTERY_FAR}]}, bundle.data)
	expect.call(_code(split) == "front_barrage_battery", "08 方面军弹幕 · 炮组须在同格或相连格")
	var capped := state.duplicate(true)
	var history: Array = []
	for hex in ["s17.01", "s17.02", "s17.03"]:
		history.append({"turn": 1, "phasing": "soviet", "phase": "movement", "target": hex,
			"front": 2, "batteries": []})
	capped["barrageHistory"] = history
	expect.call(_code(FrontBarrage.apply(capped, "soviet",
		{"type": "front-barrage-volley", "target": "s17.04", "batteries": [{"unitId": BATTERY_A}]},
		bundle.data)) == "front_barrage_scope", "08 方面军弹幕 · 一轮至多三格")
	expect.call(_code(FrontBarrage.apply(capped, "soviet",
		{"type": "front-barrage-volley", "target": "s17.03", "batteries": [{"unitId": BATTERY_A}]},
		bundle.data)) == "front_barrage_scope", "08 方面军弹幕 · 同格一轮只炸一次")
	## 通规 10.0e-D 只被 3.4a 的免费齐射豁免，普通火炮在移动阶段仍不得开火。
	var plain := Barrage.apply(state, "soviet",
		{"type": "declare-artillery-barrage", "target": TARGET_ONE,
			"batteries": [{"unitId": BATTERY_A}], "supply": {"kind": "direct", "payments": []}}, bundle.data)
	expect.call(not plain.ok, "08 方面军弹幕 · 普通火炮在移动阶段仍不得开火")
	expect.call(SeriesBarrage.can_barrage({"kind": "artillery", "phase": "movement", "total_value": 10,
		"kinds": ["artillery"], "phase_exempt": true}).ok,
		"通规 10.0e-D 允许作品层显式豁免阶段窗口")
	## 分界只约束标记放置格：第 1 方面军的标记放在 s8.14 后，相邻的 s9.14 仍可作免费齐射靶格（不再被分界拒）。
	var edge := _with_marker(_base(bundle), 1, FRONT1_EDGE_CENTER)
	var cross := FrontBarrage.apply(edge, "soviet",
		{"type": "front-barrage-volley", "target": FRONT1_EDGE_CROSS,
			"batteries": [{"unitId": BATTERY_A}]}, bundle.data)
	expect.call(_code(cross) != "front_barrage_column", "08 方面军弹幕 · 免费齐射靶格不套标记放置格的分界")
	var reachable: Dictionary = edge.duplicate(true)
	reachable.units[BATTERY_A]["hex"] = "s9.15"
	var crossed := FrontBarrage.apply(reachable, "soviet",
		{"type": "front-barrage-volley", "target": FRONT1_EDGE_CROSS,
			"batteries": [{"unitId": BATTERY_A}]}, bundle.data)
	expect.call(crossed.ok and int(crossed.value.get("barrage", {}).get("front", 0)) == 1,
		"08 方面军弹幕 · 分界另一侧的相邻格可被第 1 方面军免费齐射")
	var own_side := FrontBarrage.apply(edge, "soviet",
		{"type": "front-barrage-volley", "target": "s8.15", "batteries": [{"unitId": BATTERY_A}]}, bundle.data)
	expect.call(_code(own_side) != "front_barrage_column", "08 方面军弹幕 · 分界内相邻格只受通规门槛约束")


static func _test_rotation(expect: Callable, bundle: Dictionary) -> void:
	var state := _with_marker(_base(bundle), 1, FRONT1_HEX)
	var idle := FrontBarrage.apply(state, "soviet", {"type": "close-front-barrage"}, bundle.data)
	expect.call(idle.ok, "08 方面军弹幕 · 未开火也能结束")
	if idle.ok:
		expect.call(str(FrontBarrage.marker(idle.value, 1).get("state", "")) == "ready",
			"08 方面军弹幕 · 未开火不翻面")
	var fired: Dictionary = state.duplicate(true)
	fired["barrageHistory"] = [{"turn": 1, "phasing": "soviet", "phase": "movement",
		"target": TARGET_ONE, "front": 1, "batteries": []}]
	var closed := FrontBarrage.apply(fired, "soviet", {"type": "close-front-barrage"}, bundle.data)
	expect.call(closed.ok, "08 方面军弹幕 · 开火后可结束")
	if not closed.ok:
		return
	expect.call(str(FrontBarrage.marker(closed.value, 1).get("state", "")) == "track",
		"08 方面军弹幕 · 开过火即翻面")
	expect.call(int(FrontBarrage.marker(closed.value, 1).get("readyTurn", 0)) == 1 + 9,
		"08 方面军弹幕 · 翻面前推 9 回合")
	expect.call(str(FrontBarrage.marker(closed.value, 2).get("state", "")) == "ready",
		"08 方面军弹幕 · 只翻用掉的那一枚")
	expect.call(closed.value.get("frontBarrage") == null, "08 方面军弹幕 · 收口清掉在用的标记格")
	var later: Dictionary = closed.value.duplicate(true)
	later["cursor"]["turn"] = 9
	FrontBarrage.recover(later, "soviet")
	expect.call(str(FrontBarrage.marker(later, 1).get("state", "")) == "track",
		"08 方面军弹幕 · 未到点不转回 Ready")
	later["cursor"]["turn"] = 10
	FrontBarrage.recover(later, "soviet")
	expect.call(str(FrontBarrage.marker(later, 1).get("state", "")) == "ready",
		"08 方面军弹幕 · 到该回合苏军增援阶段转回 Ready")


static func _bundle() -> Dictionary:
	var read: Dictionary = JsonFile.read("res://" + PACK)
	if not read.get("ok", false):
		return {}
	var doc: Dictionary = read.value.document
	var data: Dictionary = (doc.get("data", {}) as Dictionary).duplicate(true)
	data["barrageTable"] = doc.get("barrageTable")
	# 生成会话的数据包在顶层带 scenarioId（08-opening-data.json 同形），剧本专规表按它取条目。
	data["scenarioId"] = "08-korsun-pocket"
	var cases: Array = doc.get("cases", [])
	if cases.is_empty():
		return {}
	return {"data": data, "state": (cases[0].get("state", {}) as Dictionary).duplicate(true)}


## 轰炸环节里的苏军移动阶段：标记两枚就绪、无在飞轰炸、第 1 回合。
static func _base(bundle: Dictionary) -> Dictionary:
	var state: Dictionary = (bundle.state as Dictionary).duplicate(true)
	state["cursor"]["phase"] = "movement"
	state["cursor"]["phasing"] = "soviet"
	state["turn"]["number"] = 1
	state["movementSegment"] = "barrage"
	state["barrage"] = null
	state["barrageHistory"] = []
	state["frontBarrage"] = null
	state["frontBarrageMarkers"] = []
	state["supply"] = null
	return state


static func _with_marker(state: Dictionary, front: int = 2, center: String = MARKER_CENTER) -> Dictionary:
	state["frontBarrage"] = {"front": front, "center": center, "hqId": "setup:hq:id:3383:1"}
	state["frontBarrageMarkers"] = [{"front": 1, "state": "ready", "readyTurn": 0},
		{"front": 2, "state": "ready", "readyTurn": 0}]
	return state


static func _code(result: Variant) -> String:
	if result is Dictionary:
		return str(result.get("errorCode", ""))
	return ""