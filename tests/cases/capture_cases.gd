extends RefCounted

## 08 进格夺取规则对照用例。期望值来自 dist/godot/08-capture.json
## （scripts/godot-capture.mjs 用 TS 引擎在同一份伪造局面上跑 resolveScorpionEntry /
## settleScorpionCapture：补给站夺取骰、环形工事降级、空军基地翻面、停机飞机位移、运输队窗口与
## 明确的配属结算、预备单位夺取拒绝）。
## 入口契约：static func run(ctx: Dictionary) -> void；ctx 提供 expect / compare / reject / state_slice / args。

const JsonFile := preload("res://scripts/data/json_file.gd")
const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Capture := preload("res://works/third-winter/rules/capture.gd")
const ScorpionMatch := preload("res://works/third-winter/scenarios/08-korsun-pocket/scorpion_match.gd")

const FIXTURE_REL := "works/third-winter/data/packs/08-capture.json"
const BUNDLE_REL := "works/third-winter/data/packs/08-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var fixture: Dictionary = _read_json(FIXTURE_REL)
	var bundle: Dictionary = _read_json(BUNDLE_REL)
	if fixture.is_empty() or bundle.is_empty():
		ctx.expect.call(false, "08 进格夺取对照夹具与初设数据包可读")
		return
	for scenario: Dictionary in fixture.get("scenarios", []):
		_compare_scenario(ctx, scenario, bundle)
	_unit_tables(ctx)
	_transport_face(ctx)
	_pack_captured_aliases(ctx)
	_settle_rejections(ctx, fixture, bundle)
	_session_guard(ctx, fixture, bundle)


## 逐场景回放：entry 一步（无窗口则等于终局），有 settle 步再回放配属结算。
static func _compare_scenario(ctx: Dictionary, scenario: Dictionary, bundle: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var label := str(scenario.get("name", ""))
	var steps: Array = scenario.get("steps", [])
	var state: Dictionary = scenario.get("base", {}).duplicate(true)
	var entrants: Array = scenario.get("entrants", [])
	var side := str(scenario.get("side", ""))
	if side == "":
		side = str(scenario.get("outcome", {}).get("captorSide", ""))
	var res: Dictionary = Capture.resolve_entry(state, side, str(scenario.get("hex", "")), entrants,
		bundle, false, [], str(scenario.get("policy", "manual")))
	if steps.is_empty():
		expect.call(not res.ok and res.get("errorCode") == "capture_attack_capable",
			"%s 预备单位独自进格被拒绝" % label)
		return
	expect.call(res.ok, "进格夺取 · " + label + ("" if res.ok else " · " + str(res.get("errorMessage", ""))))
	if not res.ok:
		return
	state = res.value
	_compare_state(ctx, state, steps[0].get("state", {}), label + " entry")
	var settle: Dictionary = _step(steps, "settle")
	if settle.is_empty():
		return
	var owner := str((state.get("capture", {}) as Dictionary).get("owner", side))
	var settled: Dictionary = Capture.settle(state, owner, settle.get("action", {}), bundle)
	expect.call(settled.ok, "夺取结算 · " + label + ("" if settled.ok else " · " + str(settled.get("errorMessage", ""))))
	if not settled.ok:
		return
	_compare_state(ctx, settled.value, settle.get("state", {}), label + " settle")


## 状态切片：算子（含夺得算子）、补给站、空军基地、环形工事、飞机、控制、窗口与历史逐项对照。
static func _compare_state(ctx: Dictionary, state: Dictionary, expected: Dictionary, label: String) -> void:
	var expect: Callable = ctx.expect
	# 夹具只切出相关算子（进格单位、被夺取运输队与夺得算子），盘面其余算子不参与对照。
	var units: Dictionary = state.get("units", {})
	var unit_ok := true
	for key: Variant in expected.get("units", {}):
		if not units.has(key) or not _same(units[key], expected.units[key]):
			unit_ok = false
			break
	expect.call(unit_ok, label + " 算子切片")
	expect.call(_same(state.get("dumps", {}), expected.get("dumps", {})), label + " 补给站")
	expect.call(_same(state.get("airBases", []), expected.get("airBases", [])), label + " 空军基地")
	expect.call(_same(state.get("hedgehogs", {}), expected.get("hedgehogs", {})), label + " 环形工事")
	expect.call(_same(state.get("pieces", []), expected.get("pieces", [])), label + " 飞机与死人堆")
	expect.call(_same(state.get("railControl", {}), expected.get("railControl", {})), label + " 地面控制")
	expect.call(_same(state.get("capture"), expected.get("capture")), label + " 夺取窗口")
	expect.call(_same(state.get("captureHistory", []), expected.get("captureHistory", [])),
		label + " 夺取历史")
	expect.call(_same(state.get("rng", {}), expected.get("rng", {})), label + " 掷骰进度")
	expect.call(_same(state.get("moved", []), expected.get("moved", [])), label + " 已动算子")


## 纯表口径：夺取百分比（含四舍五入）、空军基地损失判定、运输队位移投递距离。
static func _unit_tables(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	expect.call(Capture.captured_amount(6, "dump", 2) == 2, "补给站夺取 25% 取整")
	expect.call(Capture.captured_amount(6, "dump", 3) == 2, "补给站夺取 25% 半值向上取整")
	expect.call(Capture.captured_amount(6, "dump", 6) == 5, "补给站夺取 75% 取整")
	expect.call(Capture.captured_amount(4, "trucks", 1) == 0, "卡车骰面 1 不夺取")
	expect.call(Capture.captured_amount(4, "wagons", 6) == 4, "车队骰面 6 全夺")
	expect.call(Capture.captured_amount(3, "wagons", 4) == 2, "车队 50% 半值向上取整")
	expect.call(Capture.air_base_capture_loss(2, false, false), "空军基地损失骰 2 ≤ 6 即损失")
	expect.call(not Capture.air_base_capture_loss(7, false, false), "空军基地损失骰 7 不损失")
	expect.call(Capture.air_base_capture_loss(3, true, false), "在场飞机 +2 后仍损失")
	expect.call(not Capture.air_base_capture_loss(4, true, true), "在场且战后 +4 的骰面 4 不损失")


## 结算拒绝：非原属方、缺分配、越界点数、非法位移格。
static func _settle_rejections(ctx: Dictionary, fixture: Dictionary, bundle: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var scenario: Dictionary = _scenario_by_name(fixture, "transports")
	if scenario.is_empty():
		expect.call(false, "拒绝路径缺少运输队对照局面")
		return
	var entrants: Array = scenario.get("entrants", [])
	var entry: Dictionary = Capture.resolve_entry(scenario.get("base", {}).duplicate(true), "axis",
		str(scenario.get("hex", "")), entrants, bundle, false, [], "manual")
	expect.call(entry.ok and entry.value.get("capture") != null, "运输队窗口按手动策略挂起")
	if not entry.ok or entry.value.get("capture") == null:
		return
	var state: Dictionary = entry.value
	var capture: Dictionary = state.capture
	var member: Dictionary = (capture.transports[0] as Dictionary).members[0]
	# 非原属方提交。
	var wrong: Dictionary = Capture.settle(state, "axis", {"aircraft": [], "transports": []}, bundle)
	expect.call(not wrong.ok and wrong.get("errorCode") == "capture_settle_owner",
		"非原属方不能分配夺取对象")
	# 缺分配。
	var missing: Dictionary = Capture.settle(state, "soviet", {"aircraft": [], "transports": []}, bundle)
	expect.call(not missing.ok and missing.get("errorCode") == "capture_settle_choice",
		"缺少运输队分配时拒绝")
	# 越界点数。
	var overflow: Dictionary = Capture.settle(state, "soviet",
		{"aircraft": [], "transports": [{"id": str(member.get("id", "")),
			"takenPoints": int(member.get("points", 0)) + 1,
			"takenTokens": int(capture.transports[0].get("tokens", 0))}]}, bundle)
	expect.call(not overflow.ok and overflow.get("errorCode") == "capture_settle_choice",
		"夺取点数超出印刷运力时拒绝")
	# 非法位移格：余量存在却给本格或投递距离外。
	var group_points := int(capture.transports[0].get("points", 0))
	var group_tokens := int(capture.transports[0].get("tokens", 0))
	if group_points < int(member.get("points", 0)) or group_tokens < int(member.get("tokens", 0)):
		var same_hex: Dictionary = Capture.settle(state, "soviet",
			{"aircraft": [], "transports": [{"id": str(member.get("id", "")),
				"takenPoints": group_points, "takenTokens": group_tokens,
				"displacedTo": str(capture.get("hex", ""))}]}, bundle)
		expect.call(not same_hex.ok and same_hex.get("errorCode") == "capture_settle_displacement",
			"剩余运输队不能留在原格")
		var too_far: Dictionary = Capture.settle(state, "soviet",
			{"aircraft": [], "transports": [{"id": str(member.get("id", "")),
				"takenPoints": group_points, "takenTokens": group_tokens,
				"displacedTo": "s21.10"}]}, bundle)
		expect.call(not too_far.ok and too_far.get("errorCode") in ["capture_settle_displacement"],
			"剩余运输队不能位移到投递距离外")
	# 战役层会把多条夺取排队结算：战报必须按捕获项索引回写，不能写到"最后一条"上。
	var order: Dictionary = Capture.automatic_order(capture, state, bundle)
	if order.has("error"):
		expect.call(false, "排队结算用例前置：自动排序可给出候选")
		return
	var queued: Dictionary = state.duplicate(true)
	(queued.captureHistory as Array).append({"hex": "sentinel"})
	var settled: Dictionary = Capture.settle(queued, "soviet",
		{"aircraft": order.get("aircraft", []), "transports": order.get("transports", []),
			"extenders": order.get("extenders", [])}, bundle, 0)
	expect.call(settled.ok, "按捕获项索引结算成功")
	if not settled.ok:
		return
	var history: Array = settled.value.get("captureHistory", [])
	expect.call(history.size() == 2 \
			and (history[0] as Dictionary).has("transportAllocation") \
			and not (history[1] as Dictionary).has("transportAllocation"),
		"战报回写到本次夺取的条目，不改后一条")


## 会话守卫：夺取窗口未结算时其它命令一律被拒，settle-capture 交给规则层。
static func _session_guard(ctx: Dictionary, fixture: Dictionary, bundle: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var scenario: Dictionary = _scenario_by_name(fixture, "transports")
	if scenario.is_empty():
		return
	var state: Dictionary = scenario.get("base", {}).duplicate(true)
	var entry: Dictionary = Capture.resolve_entry(state, "axis", str(scenario.get("hex", "")),
		scenario.get("entrants", []), bundle, false, [], "manual")
	if not entry.ok:
		expect.call(false, "守卫用例前置夺取窗口可建立")
		return
	var pending: Dictionary = entry.value
	var blocked: Dictionary = _submit(pending, "axis", {"type": "end-phase"}, bundle)
	expect.call(not blocked.ok and blocked.get("errorCode") == "capture_pending",
		"夺取窗口待决时拒绝其它命令")
	var settle_wrong_seat: Dictionary = _submit(pending, "axis",
		{"type": "settle-capture", "aircraft": [], "transports": []}, bundle)
	expect.call(not settle_wrong_seat.ok and settle_wrong_seat.get("errorCode") == "capture_settle_owner",
		"settle-capture 分派到规则层并校验原属方")
	var no_window: Dictionary = pending.duplicate(true)
	no_window.erase("capture")
	var idle: Dictionary = _submit(no_window, "soviet",
		{"type": "settle-capture", "aircraft": [], "transports": []}, bundle)
	expect.call(not idle.ok and idle.get("errorCode") == "capture_missing",
		"无窗口时 settle-capture 明确失败")


## 运输点数按点发行（同型点数可再按 13.2c 拆分合并）：落点模板必须是印值 1 点的面，
## 大面额模板不得按点复制，否则 N 点会发成 N 倍点数。
static func _transport_face(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := {
		"view": {"catalog": {
			"definitions": {
				"t1": {"kind": "transport", "side": "soviet", "transport": 1,
					"moveProfile": {"allowance": 45, "mobility": "wheel"}},
				"t2": {"kind": "transport", "side": "soviet", "transport": 2,
					"moveProfile": {"allowance": 45, "mobility": "wheel"}},
			},
			"capturedTransports": {
				"Sov Truck": {"side": "soviet", "kind": "transport", "combat": false,
					"attackCapable": false, "definition": "t1", "allowance": 45,
					"mobility": "wheel", "mode": "move"},
			},
		}},
	}
	var member := {"id": "m1", "points": 2}
	var pending := {"units": {}, "dumps": {}, "moved": []}
	var placed: Dictionary = Capture._place_capacity(pending, data, {}, member, "trucks",
		"soviet", "soviet", "axis", "A1.01", 2, 0, 0, "movement")
	expect.call(placed.ok and pending.units.size() == 2,
		"运输点按点发算子：2 点发 2 枚")
	var all_one_point := true
	var definitions: Dictionary = data.view.catalog.definitions
	for id: String in pending.units:
		var unit: Dictionary = pending.units[id]
		if str(unit.get("definition", "")) != "t1" \
				or int((definitions.get(str(unit.definition), {}) as Dictionary).get("transport", 0)) != 1:
			all_one_point = false
	expect.call(all_one_point, "发出的每一枚都是 1 点面额")
	data.view.catalog.capturedTransports["Sov Truck"]["definition"] = "t2"
	var bad_pending := {"units": {}, "dumps": {}, "moved": []}
	var bad: Dictionary = Capture._place_capacity(bad_pending, data, {}, member, "trucks",
		"soviet", "soviet", "axis", "A1.01", 2, 0, 0, "movement")
	expect.call(not bad.ok and bad.get("errorCode") == "capture_transport_counter" \
			and bad_pending.units.is_empty(),
		"2 点面额模板不得按点发行，须明确失败")


## 9.14c 落点模板：08 包四个别名齐全（Ge/Sov × Truck/Wagon），对应共享运输库的 1 点面额。
## 轴心马车（如 5 点被夺 2 点后余 3 点）整编留下时按 "Ge Wagon" 别名发新算子；缺别名会报
## capture_transport_counter。
static func _pack_captured_aliases(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var read: Dictionary = ScorpionData.read((base + "/" + BUNDLE_REL).simplify_path())
	expect.call(read.ok, "08 初设数据可按运行时共享库装订读取")
	if not read.ok:
		return
	var data: Dictionary = read.value
	var catalog: Dictionary = data.view.catalog
	var templates: Dictionary = catalog.get("capturedTransports", {})
	var definitions: Dictionary = catalog.get("definitions", {})
	var expected := {
		"Ge Truck": {"definition": "transport:id:tp_003", "side": "axis", "allowance": 45, "mobility": "wheel"},
		"Ge Wagon": {"definition": "transport:id:tp_001", "side": "axis", "allowance": 10, "mobility": "leg"},
		"Sov Truck": {"definition": "transport:id:tp_013", "side": "soviet", "allowance": 45, "mobility": "wheel"},
		"Sov Wagon": {"definition": "transport:id:tp_011", "side": "soviet", "allowance": 10, "mobility": "leg"},
	}
	for alias: String in expected:
		var want: Dictionary = expected[alias]
		var tpl: Variant = templates.get(alias)
		var defined: Variant = definitions.get(str(want.definition))
		expect.call(tpl is Dictionary and defined is Dictionary \
				and str((tpl as Dictionary).get("definition", "")) == want.definition \
				and str((tpl as Dictionary).get("side", "")) == want.side \
				and int((tpl as Dictionary).get("allowance", 0)) == int(want.allowance) \
				and str((tpl as Dictionary).get("mobility", "")) == want.mobility \
				and int((defined as Dictionary).get("transport", 0)) == 1,
			"08 夺得模板 %s → %s（1 点面额）" % [alias, want.definition])
	var pending := {"units": {}, "dumps": {}, "moved": []}
	var placed: Dictionary = Capture._place_capacity(pending, data, {"id": "w1"},
		{"id": "w1", "points": 5}, "wagons", "axis", "soviet", "axis", "s1.11", 3, 0, 0, "movement")
	var placed_units: Array = pending.units.values()
	expect.call(placed.ok and placed_units.size() == 3 \
			and str((placed_units[0] as Dictionary).get("definition", "")) == "transport:id:tp_001" \
			and str((placed_units[0] as Dictionary).get("side", "")) == "axis",
		"08 轴心马车被夺后余 3 点按 Ge Wagon 模板发 3 枚")


static func _submit(state: Dictionary, seat: String, action: Dictionary, bundle: Dictionary) -> Dictionary:
	var record := {"state": state.duplicate(true), "revision": 0, "receipts": []}
	return ScorpionMatch.submit(record, seat,
		{"id": "capture:" + str(action.get("type", "")), "expectedRevision": 0, "action": action}, bundle)


static func _scenario_by_name(fixture: Dictionary, name: String) -> Dictionary:
	for scenario: Dictionary in fixture.get("scenarios", []):
		if str(scenario.get("name", "")) == name:
			return scenario
	return {}


static func _step(steps: Array, name: String) -> Dictionary:
	for step: Dictionary in steps:
		if str(step.get("step", "")) == name:
			return step
	return {}


static func _read_json(relative: String) -> Dictionary:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var path: String = (base + "/" + relative).simplify_path()
	var read: Dictionary = JsonFile.read(path)
	if not read.get("ok", false):
		return {}
	return read.value.document


static func _same(actual: Variant, expected: Variant) -> bool:
	if expected == null:
		return actual == null
	if actual is bool or expected is bool:
		return actual is bool and expected is bool and actual == expected
	if actual is int or actual is float or expected is int or expected is float:
		if not (actual is int or actual is float) or not (expected is int or expected is float):
			return false
		return absf(float(actual) - float(expected)) <= 1e-9
	if actual is String or expected is String:
		return actual is String and expected is String and actual == expected
	if actual is Array and expected is Array:
		if actual.size() != expected.size():
			return false
		for index: int in actual.size():
			if not _same(actual[index], expected[index]):
				return false
		return true
	if actual is Dictionary and expected is Dictionary:
		if actual.size() != expected.size():
			return false
		for key: Variant in expected:
			if not actual.has(key) or not _same(actual[key], expected[key]):
				return false
		return true
	return actual == expected
