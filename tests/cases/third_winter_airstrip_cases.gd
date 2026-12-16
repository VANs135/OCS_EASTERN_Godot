extends RefCounted

## TTW 2.2h Air Strips（OCS 15.2）：共享跑道库注入、战役态施工、扣款、
## 标记回池与 6 枚上限。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignAirfieldWork := preload("res://works/third-winter/rules/campaign_airfield_work.gd")
const Hedgehogs := preload("res://works/third-winter/rules/hedgehogs.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const CampaignCapture := preload("res://works/third-winter/rules/campaign_capture.gd")
const CampaignAirRefit := preload("res://works/third-winter/rules/campaign_air_refit.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const ENGINEER := "campaign-setup:621"
const TARGET := "B21.5"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, "01 数据包可读（2.2h 简易跑道）")
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var strips: Array = data.get("view", {}).get("airstrips", [])
	expect.call(strips.size() == 6, "01 数据包注入共享库六枚简易跑道")
	expect.call(str((strips[0] as Dictionary).get("definition", "")) == "marker:id:4409",
		"共享库第一枚跑道为 marker:id:4409")
	var state := _state(data)
	var initial_payment := [{"dumpId": "axis:hex:" + TARGET, "tokens": 1}]
	var check := CampaignAirfieldWork.check(state, "axis", _action("build-strip", initial_payment), data)
	expect.call(check.ok, "工程兵本格可修建简易跑道：" + str(check.get("errorMessage", "")))
	expect.call(int(check.get("cost", -1)) == 1, "修建简易跑道需付 1T")
	expect.call((check.get("pool", []) as Array).size() == 6, "初始跑道标记池有 6 枚")
	var paid := CampaignAirfieldWork.auto_payment(state, data, "axis",
		state.opening.units[ENGINEER], 1)
	expect.call(not paid.is_empty(), "能在同格补给堆找到 1T 付款")
	if not paid.is_empty():
		expect.call(str(paid[0].get("dumpId", "")) == "axis:hex:" + TARGET,
			"1T 由同格补给堆支付")
	var built := CampaignAirfieldWork.apply(state, "axis", _action("build-strip", paid), data)
	expect.call(built.ok, "施工成功：" + str(built.get("errorMessage", "")))
	if built.ok:
		var next: Dictionary = built.value
		expect.call(int(next.supplyDumps.axis[TARGET]) == 9, "施工后补给堆 10T → 9T")
		var base: Variant = CampaignAirfieldWork.current_base(next, TARGET)
		expect.call(base is Dictionary and int((base as Dictionary).get("level", -1)) == 0
			and str((base as Dictionary).get("strip", "")) == "marker:id:4409",
			"目标格写入 0 级基地并占用第一枚跑道标记")
		expect.call((next.groundMovement.moved as Array).has(ENGINEER),
			"施工工程兵记入本阶段已移动")
		var refit_bases: Array = CampaignAirRefit.bases(next, "axis", data)
		var strip_base: Dictionary = {}
		for entry: Dictionary in refit_bases:
			if str(entry.get("key", "")) == TARGET:
				strip_base = entry
		expect.call(int(strip_base.get("capacity", 0)) == 1,
			"15.2B：简易机场整备名额为 1 架")
		expect.call(Hedgehogs.can_engineer_at(next, "axis", ENGINEER, TARGET,
			data.view.mapGraph) == false, "施工后的工程兵不能再施工")
	var used_state := _state(data)
	used_state.opening.airBases = []
	for index in 6:
		used_state.opening.airBases.append({"hex": "Z%d.1" % index, "side": "axis",
			"level": 0, "strip": str((strips[index] as Dictionary).get("definition", ""))})
	var empty := CampaignAirfieldWork.check(used_state, "axis", _action("build-strip", []), data)
	expect.call(not empty.ok and str(empty.get("errorCode", "")) == "airfield-strip-pool-empty",
		"六枚跑道标记全在盘上时拒绝再修简易跑道")
	var occupied := _state(data)
	occupied.opening.airBases = [{"hex": TARGET, "side": "axis", "level": 1}]
	var on_base := CampaignAirfieldWork.check(occupied, "axis", _action("build-strip", []), data)
	expect.call(not on_base.ok
		and str(on_base.get("errorCode", "")) == "airfield-strip-needs-empty-hex",
		"已有空军基地的格不能再修简易跑道")
	var wrong_phase := _state(data)
	wrong_phase.cursor.phase = "supply"
	var phase_check := CampaignAirfieldWork.check(wrong_phase, "axis",
		_action("build-strip", []), data)
	expect.call(not phase_check.ok and str(phase_check.get("errorCode", "")) == "airfield_phase",
		"非移动阶段拒绝修简易跑道")
	var enemy_state := _state(data)
	enemy_state.opening.units["enemy"] = {"side": "soviet", "combat": true, "kind": "land",
		"hex": TARGET, "combatClass": "other", "printedRe": 1}
	var enemy_check := CampaignAirfieldWork.check(enemy_state, "axis",
		_action("build-strip", []), data)
	expect.call(not enemy_check.ok
		and str(enemy_check.get("errorCode", "")) == "airfield-enemy-in-hex",
		"敌方单位所在格不能修简易跑道")
	var no_engineer := _state(data)
	no_engineer.opening.units[ENGINEER]["abilities"] = []
	var engineer_check := CampaignAirfieldWork.check(no_engineer, "axis",
		_action("build-strip", []), data)
	expect.call(not engineer_check.ok
		and str(engineer_check.get("errorCode", "")) == "airfield-engineer-required",
		"无工程能力单位不能修简易跑道")
	var ui_rows := DnieperView._airfield_work_rows(state, data,
		{"unitId": ENGINEER}, 1, "axis")
	var strip_row: Dictionary = {}
	for row: Dictionary in ui_rows:
		var acts: Array = row.get("actions", [])
		if not acts.is_empty() and str((acts[0] as Dictionary).get("operation", "")) == "build-strip" \
				and str((acts[0] as Dictionary).get("hex", "")) == TARGET:
			strip_row = row
			break
	expect.call(not strip_row.is_empty(), "视图层为选中的轴心工程兵给出 2.2h 修建跑道动作")
	if not strip_row.is_empty():
		var strip_action: Dictionary = (strip_row.actions as Array)[0]
		expect.call(str(strip_action.get("type", "")) == CampaignAirfieldWork.TYPE
			and str(strip_action.get("hex", "")) == TARGET
			and _total_tokens(strip_action.get("payments", [])) == 1,
			"2.2h 动作带正确类型、目标格与 1T 付款")
	var build_state := _state(data)
	var build_action := {"type": CampaignAirfieldWork.TYPE, "operation": "build", "hex": TARGET,
		"unitIds": [ENGINEER], "payments": [{"dumpId": "axis:hex:" + TARGET, "tokens": 4}]}
	var build_check := CampaignAirfieldWork.check(build_state, "axis", build_action, data)
	expect.call(build_check.ok and int(build_check.get("cost", -1)) == 4,
		"空地新建空军基地需付 4T")
	var built_base := CampaignAirfieldWork.apply(build_state, "axis", build_action, data)
	expect.call(built_base.ok
		and int((built_base.value.opening.airBases[0] as Dictionary).get("level", 0)) == 1
		and int(built_base.value.supplyDumps.axis[TARGET]) == 6,
		"新建空军基地写为 1 级并扣 4T")
	var upgrade_state := _state(data)
	upgrade_state.opening.airBases = [{"hex": TARGET, "side": "axis", "level": 0,
		"strip": "marker:id:4409"}]
	var upgrade_action := {"type": CampaignAirfieldWork.TYPE, "operation": "build", "hex": TARGET,
		"unitIds": [ENGINEER], "payments": [{"dumpId": "axis:hex:" + TARGET, "tokens": 3}]}
	var upgrade_check := CampaignAirfieldWork.check(upgrade_state, "axis", upgrade_action, data)
	expect.call(upgrade_check.ok and int(upgrade_check.get("cost", -1)) == 3,
		"在简易跑道上升级空军基地只需 3T")
	var upgraded := CampaignAirfieldWork.apply(upgrade_state, "axis", upgrade_action, data)
	expect.call(upgraded.ok
		and int((upgraded.value.opening.airBases[0] as Dictionary).get("level", 0)) == 1
		and str((upgraded.value.opening.airBases[0] as Dictionary).get("strip", "")) == "marker:id:4409"
		and int(upgraded.value.supplyDumps.axis[TARGET]) == 7,
		"升级后保留跑道标记并扣 3T")
	if upgraded.ok:
		var upgraded_bases: Array = CampaignAirRefit.bases(upgraded.value, "axis", data)
		expect.call(not upgraded_bases.is_empty()
			and int((upgraded_bases[0] as Dictionary).get("capacity", 0)) == 2,
			"15.2A：跑道升级后按 1 级空军基地整备（容量 2 架）")
	var level2_state := _state(data)
	level2_state.opening.airBases = [{"hex": TARGET, "side": "axis", "level": 1,
		"strip": "marker:id:4409"}]
	var level2_check := CampaignAirfieldWork.check(level2_state, "axis", build_action, data)
	expect.call(level2_check.ok and int(level2_check.get("cost", -1)) == 4,
		"15.3：1 级空军基地再升级按 4T 计")
	var captured_state := _state(data)
	captured_state.cursor.phasing = "soviet"
	captured_state.supplyDumps = {"axis": {}, "soviet": {}}
	captured_state.opening.airBases = [{"hex": TARGET, "side": "axis", "level": 0,
		"strip": "marker:id:4409"}]
	captured_state.opening.units = {"soviet-captor": {"side": "soviet", "combat": true,
		"attackCapable": true, "kind": "land", "mobility": "leg", "hex": TARGET,
		"definition": "land:id:2070", "printedRe": 3, "stepsLost": 0}}
	var captured := CampaignCapture.resolve_entry(captured_state, "soviet", TARGET,
		["soviet-captor"], data)
	expect.call(captured.ok, "苏军进格夺取轴心跑道基地：" + str(captured.get("errorMessage", "")))
	if captured.ok:
		var after: Dictionary = captured.value
		expect.call(CampaignAirfieldWork.current_base(after, TARGET) == null,
			"苏军攻占含简易跑道的基地时不翻面，直接移除基地")
		expect.call(CampaignAirfieldWork.airstrip_pool(after, data).has("marker:id:4409"),
			"被苏军拿走的跑道标记回到标记池")
	var upgraded_capture_state := captured_state.duplicate(true)
	upgraded_capture_state.opening.airBases = [{"hex": TARGET, "side": "axis", "level": 1,
		"strip": "marker:id:4409"}]
	var upgraded_capture := CampaignCapture.resolve_entry(upgraded_capture_state,
		"soviet", TARGET, ["soviet-captor"], data)
	expect.call(upgraded_capture.ok,
		"苏军进格夺取已升级的跑道基地：" + str(upgraded_capture.get("errorMessage", "")))
	if upgraded_capture.ok:
		var after_up: Dictionary = upgraded_capture.value
		var base_up: Variant = CampaignAirfieldWork.current_base(after_up, TARGET)
		expect.call(base_up is Dictionary
			and str((base_up as Dictionary).get("side", "")) == "soviet"
			and int((base_up as Dictionary).get("level", 0)) == 1
			and not (base_up as Dictionary).has("strip"),
			"已升级基地被苏军夺取后翻面归苏军，跑道标记移除")
		expect.call(CampaignAirfieldWork.airstrip_pool(after_up, data).has("marker:id:4409"),
			"已升级基地上的跑道标记同样回到标记池")
	var disp := Campaign.apply(state, "axis", _action("build-strip", paid), data)
	expect.call(disp.ok, "战役入口派发 work-campaign-airfield：" + str(disp.get("errorMessage", "")))


static func _action(operation: String, payments: Array) -> Dictionary:
	return {"type": CampaignAirfieldWork.TYPE, "operation": operation, "hex": TARGET,
		"unitIds": [ENGINEER], "payments": payments}


static func _total_tokens(payments: Array) -> int:
	var total := 0
	for row: Variant in payments:
		if row is Dictionary:
			total += int((row as Dictionary).get("tokens", 0))
	return total


static func _state(data: Dictionary) -> Dictionary:
	var engineer: Dictionary = data.opening.units[ENGINEER].duplicate(true)
	engineer.hex = TARGET
	return {
		"turn": {"number": 1, "weather": {"ground": "dry", "flight": "normal"}},
		"cursor": {"turn": 1, "first": "axis", "phasing": "axis", "phase": "movement"},
		"weather": {"ground": "dry", "flight": "normal"},
		"opening": {"units": {ENGINEER: engineer}, "airBases": [], "hexControl": {}},
		"supplyDumps": {"axis": {TARGET: 10}},
		"groundMovement": {"moved": [], "zocNegated": []},
	}