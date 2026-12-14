extends RefCounted

## OCS 12.7d–f / TTW 3.6 — 延补队崩溃：玩家选落点、翻回普通运输队、清空载货并记已行动；
## 被夺取时按 TS scorpion-capture 同序先算落点，有落点的挂夺取窗口，无落点的原地翻回。

const JsonFile := preload("res://scripts/data/json_file.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Extender := preload("res://works/third-winter/rules/extender.gd")
const Capture := preload("res://works/third-winter/rules/capture.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")

const BUNDLE_REL := "works/third-winter/data/packs/08-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle: Dictionary = _read_json(BUNDLE_REL)
	if bundle.is_empty():
		expect.call(false, "08 初设数据包可读")
		return
	var state: Dictionary = _base_state(bundle)
	var extender_id := "test:extender:1"
	state.units[extender_id] = {
		"id": extender_id, "side": "axis", "definition": "test:extender", "hex": "s13.11",
		"combat": false, "mobility": "wheel", "allowance": 10, "stepsLost": 0,
		"transportCargoTokens": 2, "extender": {"range": 20, "asset": "test"},
	}
	var plan: Dictionary = Extender.displacements(state, "axis", [extender_id], bundle)[0]
	expect.call((plan.get("destinations", []) as Array).size() > 0, "延补队在投递距离内找到有补给的崩溃落点")
	if (plan.get("destinations", []) as Array).is_empty():
		return
	var destination: String = plan.destinations[0]

	var collapsed: Dictionary = Extender.collapse(state, "axis",
		{"unitId": extender_id, "destination": destination}, bundle)
	expect.call(collapsed.ok, "延补队可崩溃到投递距离内有补给的格 · " + str(collapsed.get("errorCode", "")))
	if not collapsed.ok:
		return
	var unit: Dictionary = collapsed.value.units[extender_id]
	expect.call(str(unit.get("hex", "")) == destination, "崩溃后延补队落到选择格")
	expect.call(unit.get("extender") == null, "崩溃后清除延补标记")
	expect.call(int(unit.get("transportCargoTokens", -1)) == 0, "崩溃后清空运输载货")
	expect.call((collapsed.value.moved as Array).has(extender_id), "崩溃记入本阶段已行动")
	expect.call(Extender.collapse(state, "soviet",
		{"unitId": extender_id, "destination": destination}, bundle).get("errorCode") == "extender_window",
		"敌方不能崩溃本方延补队")
	var wrong_phase: Dictionary = state.duplicate(true)
	wrong_phase.cursor.phase = "combat"
	expect.call(Extender.collapse(wrong_phase, "axis",
		{"unitId": extender_id, "destination": destination}, bundle).get("errorCode") == "extender_window",
		"非移动阶段拒绝崩溃")
	expect.call(Extender.collapse(state, "axis",
		{"unitId": extender_id, "destination": "s99.99"}, bundle).get("errorCode") == "extender_destination",
		"投递距离外或没有补给的落点拒绝崩溃")
	expect.call(Extender.collapse(collapsed.value, "axis",
		{"unitId": extender_id, "destination": destination}, bundle).get("errorCode") == "extender_unit",
		"已翻回运输队的算子不再是延补队")

	# 夺取：敌方延补队在本方进格时先算崩溃落点，挂成待选窗口。
	var capture_state: Dictionary = _base_state(bundle)
	capture_state.units[extender_id] = {
		"id": extender_id, "side": "axis", "definition": "test:extender", "hex": "s1.10",
		"combat": false, "mobility": "wheel", "allowance": 10, "stepsLost": 0,
		"transportCargoTokens": 2, "extender": {"range": 20, "asset": "test"},
	}
	var captured: Dictionary = Capture.resolve_entry(capture_state, "soviet", "s1.10",
		["setup:land:id:2073:1"], bundle)
	expect.call(captured.ok, "进格夺取接住敌方延补队 · " + str(captured.get("errorCode", "")))
	if not captured.ok:
		return
	var pending: Variant = captured.value.get("capture")
	expect.call(pending is Dictionary and not (pending.get("extenders", []) as Array).is_empty(),
		"有落点的延补队进入夺取窗口")
	if not (pending is Dictionary) or (pending.get("extenders", []) as Array).is_empty():
		return
	expect.call(Capture.needs_choice(pending), "延补队夺取需要玩家选崩溃落点")
	var offered: Array = pending.extenders[0].destinations
	var chosen: String = offered[0]
	var menu: Array = ScorpionView.menu_entries(captured.value, "axis", {}, bundle)
	var offered_row := false
	for row: Dictionary in menu:
		var actions: Array = row.get("actions", [])
		if not str(row.get("label", "")).contains("延补队") or actions.is_empty():
			continue
		var action: Dictionary = actions[0]
		if action.get("type") == "settle-capture" and not (action.get("extenders", []) as Array).is_empty():
			offered_row = true
			break
	expect.call(offered_row, "夺取侧栏把延补队落点写进结算载荷")
	var settled: Dictionary = Capture.settle(captured.value, "axis",
		{"extenders": [{"id": extender_id, "destination": chosen}]}, bundle)
	expect.call(settled.ok, "延补队夺取可按落点结算 · " + str(settled.get("errorCode", "")))
	if not settled.ok:
		return
	var after: Dictionary = settled.value.units[extender_id]
	expect.call(str(after.get("hex", "")) == chosen, "夺取后延补队崩溃到选择格")
	expect.call(after.get("extender") == null, "夺取后翻回普通运输队")
	expect.call(settled.value.get("capture") == null, "延补队结算后关闭夺取窗口")
	var latest: Dictionary = (settled.value.captureHistory as Array)[-1]
	expect.call(not (latest.get("extenders", []) as Array).is_empty()
		and str(latest.extenders[0].get("displacedTo", "")) == chosen, "夺取历史记录延补队崩溃落点")
	expect.call(Capture.settle(captured.value, "axis",
		{"extenders": [{"id": extender_id, "destination": "s99.99"}]}, bundle).get("errorCode") == "capture_settle_extender",
		"夺取窗口拒绝窗口外的崩溃落点")

	# 9.14d 末段：投递距离内除原格外没有任何有追溯补给的格 —— 原格不动、翻面、按 9.14c 掷夺取。
	# 08 的 Kessel HQ 是自成一体的补给源（TTW 2.3），要连 HQ 一起摘掉才真的没有 trace。
	var starved: Dictionary = bundle.duplicate(true)
	starved["view"]["supplySources"] = {"axis": [], "soviet": []}
	var stranded_state: Dictionary = _base_state(starved)
	for unit_id: String in stranded_state.units:
		(stranded_state.units[unit_id] as Dictionary).erase("headquarters")
	stranded_state["rng"] = Rng.create_rng_state(19440126)
	var stranded_id := "test:extender:2"
	stranded_state.units[stranded_id] = {
		"id": stranded_id, "side": "axis", "definition": "land:id:1795", "hex": "s1.10",
		"combat": false, "mobility": "wheel", "allowance": 45, "stepsLost": 0,
		"transportCargoTokens": 1, "extender": {"range": 20, "asset": "test"},
	}
	var stranded_plans: Array = Extender.displacements(stranded_state, "axis", [stranded_id], starved)
	expect.call(stranded_plans.size() == 1 \
		and (stranded_plans[0].get("destinations", []) as Array).is_empty(),
		"9.14d 没有追溯补给时崩溃不存在合法落点（原格不算）")
	var stranded_capture: Dictionary = Capture.resolve_entry(stranded_state, "soviet", "s1.10",
		["setup:land:id:2073:1"], starved)
	expect.call(stranded_capture.ok, "无合法落点的延补队照常进格结算 · "
		+ str(stranded_capture.get("errorCode", "")))
	if stranded_capture.ok:
		var kept: Dictionary = stranded_capture.value.units[stranded_id]
		expect.call(str(kept.get("hex", "")) == "s1.10", "无合法落点的延补队留在原格")
		expect.call(kept.get("extender") == null, "无合法落点的延补队翻回普通运输队面")
		var window: Variant = stranded_capture.value.get("capture")
		var listed := false
		if window is Dictionary:
			for group: Dictionary in (window.get("transports", []) as Array):
				for member: Dictionary in group.get("members", []):
					if str(member.get("id", "")) == stranded_id:
						listed = true
		expect.call(listed, "翻回后的运输队按 9.14c 进入夺取骰")


static func _base_state(bundle: Dictionary) -> Dictionary:
	return {
		"kind": "playing",
		"turn": {"number": 1, "weather": {"ground": "freeze"},
			"step": {"kind": "player-turn", "first": "soviet", "retention": "soviet"}},
		"cursor": {"turn": 1, "first": "soviet", "phasing": "axis", "phase": "movement",
			"retention": "soviet"},
		"units": bundle.get("opening", {}).get("units", {}).duplicate(true),
		"dumps": bundle.get("opening", {}).get("dumps", {}).duplicate(true),
		"pieces": bundle.get("opening", {}).get("pieces", []).duplicate(true),
		"railControl": bundle.get("opening", {}).get("railControl", {}).duplicate(true),
		"moved": [], "combat": null, "combatTargets": [], "barrage": null,
		"captureHistory": [],
	}


static func _read_json(relative: String) -> Dictionary:
	var read: Dictionary = JsonFile.read(relative)
	return read.value.document if read.ok else {}
