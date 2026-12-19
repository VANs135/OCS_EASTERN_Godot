extends RefCounted

## TTW 1.3 / 3.2 / OCS ch.14 — 战役态空军任务适配层：
## 1) 盒外基地按 `box` 区分（罗马尼亚盒仅轴心 / 06 苏军东侧盒）；
## 2) 扫荡、运输破坏、转场、空运、空投及其应答/返航/基地超容走战役入口；
## 3) 阶段段门禁、任务格 15 格/60 格与轰炸入口不重复接管。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignAirOperations := preload("res://works/third-winter/rules/campaign_air_operations.gd")
const AirBases := preload("res://works/third-winter/rules/air_bases.gd")
const AirOperations := preload("res://works/third-winter/rules/air_operations.gd")
const CampaignAirMission := preload("res://works/third-winter/rules/campaign_air_mission.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const CampaignSpecialRules := preload("res://works/third-winter/rules/campaign_special_rules.gd")
const AirTransport := preload("res://works/third-winter/rules/air_transport.gd")
const RumaniaAirBox := preload("res://works/third-winter/rules/rumania_air_box.gd")
const CampaignOffmapAir := preload("res://works/third-winter/rules/campaign_offmap_air.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	# 1.3 盒外基地按盒名区分；01 只有轴心能挂罗马尼亚盒。
	expect.call(RumaniaAirBox.configured(data), "01 配了罗马尼亚边界")
	var normalized_east := AirBases.normalize_base({"kind": "off-map-air", "box": "east"})
	expect.call(str(normalized_east.get("box", "")) == "east", "normalize_base 保留 box 字段")
	expect.call(not AirBases.at_base({"kind": "off-map-air", "box": "east"},
		{"kind": "off-map-air", "box": "rumania"}), "at_base 区分不同盒外基地")
	var fake_state := {"airBases": [], "pieces": [
		{"id": "a1", "kind": "aircraft", "side": "soviet", "active": true,
			"location": {"kind": "off-map-air", "box": "east"}}]}
	var soviet_bases := AirBases.friendly_bases({"airBases": [], "pieces": []}, "soviet", data)
	for base: Dictionary in soviet_bases:
		expect.call(str(base.get("box", "")) != RumaniaAirBox.NAME and str(base.get("box", "")) != "east",
			"01 苏军没有罗马尼亚盒，也不凭空给东侧盒")
	var existing_east := AirBases.friendly_bases(fake_state, "soviet", data)
	var found_east := false
	for base: Dictionary in existing_east:
		if str(base.get("box", "")) == "east":
			found_east = true
	expect.call(found_east, "已驻有飞机的盒仍认作本方基地")
	var axis_bases := AirBases.friendly_bases(fake_state, "axis", data)
	var has_rumania := false
	for base: Dictionary in axis_bases:
		if str(base.get("box", "")) == RumaniaAirBox.NAME:
			has_rumania = true
	expect.call(has_rumania, "01 轴心有罗马尼亚盒")
	# 01–07/09 数据包无 `.air` 字段：档案换算须保留印刷面数值与 2.2a/3.2d 口径。
	var fw_profile := AirBases.profile_of(data, {"definition": "aircraft:id:4167"})
	expect.call(fw_profile.get("fighter") == true and int(fw_profile.get("range", 0)) == 50
		and int(fw_profile.get("airCombat", 0)) == 5, "01 飞机由 combatStats 推导档案（Fw.190A）")
	var hs_profile := AirBases.profile_of(data, {"definition": "aircraft:id:4289"})
	expect.call(hs_profile.get("tankBuster") == true and hs_profile.get("hipShoot") == true
		and hs_profile.get("fighter") != true, "01 Hs.129 反坦克/贴地射击、非战斗机")
	var d_profile := AirBases.profile_of(data, {"definition": "aircraft:id:4170"})
	expect.call(d_profile.get("tankBuster") != true and d_profile.get("hipShoot") != true,
		"2.2a 勘误：Ju.87D 不能贴地射击/反坦克")
	var he_profile := AirBases.profile_of(data, {"definition": "aircraft:id:4169"})
	expect.call(is_equal_approx(float(he_profile.get("transport", 0)), 0.5)
		and int(he_profile.get("bombing", 0)) == 12, "01 He.111H 保留 0.5 运力")
	var il_profile := AirBases.profile_of(data, {"definition": "aircraft:id:2566"})
	expect.call(int(il_profile.get("airArmy", -1)) == 17 and int(il_profile.get("bombing", 0)) == 8,
		"01 苏军飞机从名称解析空军集团军（17th Air Army）")

	var record := _record(data)
	var state: Dictionary = record.state
	# 阶段环节门禁：运输破坏属于轰炸环节，地面移动段不能起飞。
	var blocked_state: Dictionary = state.duplicate(true)
	blocked_state.movementSegment = "movement"
	var blocked := CampaignAirOperations.apply(blocked_state, "axis", {"type": "launch-air-mission",
		"mission": "trainbusting", "unitIds": ["01-air:69"], "target": {"kind": "hex", "hex": "B20.29"}}, data)
	expect.call(not blocked.ok and blocked.errorCode == "air_mission_phase",
		"运输破坏在移动段被拒，只能走轰炸环节（%s）" % str(blocked.get("errorCode", "")))
	# 轰炸/贴地射击必须继续走 CampaignCombat，不能从空军适配层绕入。
	state.movementSegment = "barrage"
	var wrong_kind := CampaignAirOperations.apply(state, "axis", {"type": "launch-air-mission",
		"mission": "barrage", "unitIds": [], "target": {"kind": "hex", "hex": "B20.29"}}, data)
	expect.call(not wrong_kind.ok and wrong_kind.errorCode == "air_mission_campaign_route",
		"轰炸任务不归空军适配层")

	# 真实 01 盘面：轴心运输破坏任务从起飞、拦截/高炮到返航/历史入账全链路。
	var launched := _launch_trainbusting(state, data, "axis")
	expect.call(not launched.is_empty(), "01 轴心可起飞运输破坏任务")
	if not launched.is_empty():
		var target_hex := ""
		if launched.get("airMission") is Dictionary:
			target_hex = str(((launched.airMission as Dictionary).get("target", {}) as Dictionary).get("hex", ""))
		elif (launched.get("campaignAirHistory", []) as Array).size() > 0:
			var entry: Dictionary = (launched.campaignAirHistory as Array)[-1]
			target_hex = str((entry.get("target", {}) as Dictionary).get("hex", ""))
		expect.call(target_hex != "", "空军任务目标格可从结果/历史读取")
		if target_hex != "":
			var rows := DnieperMenu.build(state, {}, data, "axis", target_hex, "", 1)
			var saw_launch := false
			for row: Dictionary in rows:
				for candidate: Dictionary in (row.get("actions", []) as Array):
					if str(candidate.get("type", "")) == "launch-air-mission" \
							and CampaignAirOperations.OPS_MISSIONS.has(str(candidate.get("mission", ""))):
						saw_launch = true
			expect.call(saw_launch, "战役右键菜单能列出空军任务入口（非轰炸）")
			expect.call(DnieperMenu.build(state, {}, data, "soviet", target_hex, "", 1).is_empty(),
				"非行动方右键菜单无空军任务入口")
		expect.call(launched.get("campaignAirHistory") is Array or launched.get("airMission") is Dictionary,
			"空军任务状态写回战役顶层字段")
		var finished := _finish_mission(launched, data, "axis")
		expect.call((finished.get("campaignAirHistory", []) as Array).size() >= 1,
			"空军任务完成后写入 campaignAirHistory")
		var history: Array = finished.get("campaignAirHistory", [])
		if not history.is_empty():
			expect.call(str((history[-1] as Dictionary).get("kind", "")) == "trainbusting",
				"空军历史记录任务类型")
		expect.call(finished.get("airMission") == null, "返航完成后清空 airMission")

	# 3.2c：苏军任务格超出 HQ 15 格被拒。
	var ranged := _expect_soviet_range_reject(state, data)
	expect.call(ranged, "3.2c 苏军任务格超 15 格被拒")

	# 1.3：罗马尼亚盒只能进不能出；进盒也不能突破四架。
	var box_out := _expect_rumania_box_transfer_out(data)
	expect.call(box_out == "rumania_air_box_bounds", "罗马尼亚盒内飞机不能转场出盒（%s）" % box_out)
	var box_limit := _expect_rumania_box_full_reject(data)
	expect.call(box_limit == "rumania_air_box_limit", "罗马尼亚盒满四架后禁止转入（%s）" % box_limit)

	# 10.0a / 14.7：移动阶段末空/海军射击段只给空军轰炸与空军任务；普通火炮不得在该段出菜单。
	_test_movement_barrage_menu(expect, data)
	# 14.9a/b：1/2T 运输机须合并计容，单架 1/2T 不能取整为 1T；菜单提供两架合运行。
	_test_fractional_transport(expect, data)

	# 6. 06/07 苏军东侧离图盒只给苏军，且轴心罗马尼亚盒不混入。
	var bundle06 := ScorpionData.read_for("works/third-winter/data/packs/06-opening-data.json",
		"06-nikopol-krivoi-rog")
	if bundle06.ok:
		var data06: Dictionary = bundle06.value
		expect.call(CampaignOffmapAir.configured(data06), "06 配了苏军离图基地")
		var bases06 := AirBases.friendly_bases({"airBases": [], "pieces": []}, "soviet", data06)
		var boxes06 := []
		for base: Dictionary in bases06:
			if str(base.get("kind", "")) == "off-map-air":
				boxes06.append(str(base.get("box", "")))
		expect.call(boxes06 == ["east"], "06 苏军只有东侧盒（%s）" % str(boxes06))
		var axis06 := []
		for base: Dictionary in AirBases.friendly_bases({"airBases": [], "pieces": []}, "axis", data06):
			if str(base.get("kind", "")) == "off-map-air":
				axis06.append(str(base.get("box", "")))
		expect.call(axis06 == [RumaniaAirBox.NAME], "06 轴心只有罗马尼亚盒（%s）" % str(axis06))

	# 14.10b–c：01 数据包只有 view.turnDates，空投计划回合上限/菜单/战役写回须兼容。
	var drop_state: Dictionary = _record(data).state
	drop_state.turn = 3
	drop_state.cursor = {"first": "axis", "phasing": "soviet", "phase": "aircraft-refit"}
	var drop_unit := ""
	for unit_id: String in drop_state.opening.units:
		if DnieperMenu.DropPlan.eligible_unit(drop_state.opening.units[unit_id], data):
			drop_unit = unit_id
			break
	var drop_target := ""
	var axis_sources: Array = data.get("view", {}).get("supplySources", {}).get("axis", [])
	for raw_hex: Variant in data.get("view", {}).get("mapGraph", {}).get("terrains", {}):
		if not axis_sources.has(str(raw_hex)):
			drop_target = str(raw_hex)
			break
	expect.call(drop_unit != "" and drop_target != "", "01 找到可规划空投的苏军单位与目标格")
	if drop_unit != "" and drop_target != "":
		var drop_plan_action := {"type": "plan-air-drop", "unitId": drop_unit,
			"target": drop_target, "turn": 5}
		var drop_planned: Dictionary = CampaignAirOperations.apply(drop_state.duplicate(true), "soviet",
			drop_plan_action, data)
		expect.call(drop_planned.ok and drop_planned.value.get("campaignDropPlan") is Dictionary
			and int(drop_planned.value.campaignDropPlan.turn) == 5,
			"14.10b 战役整备阶段可提前两回合规划空投（%s）" % str(drop_planned.get("errorCode", "")))
		var drop_rows := DnieperMenu.build(drop_state, {}, data, "soviet", drop_target, drop_unit, 1)
		var has_plan_row := false
		for row: Dictionary in drop_rows:
			for candidate: Dictionary in (row.get("actions", []) as Array):
				if str(candidate.get("type", "")) == "plan-air-drop" \
						and str(candidate.get("unitId", "")) == drop_unit:
					has_plan_row = true
		expect.call(has_plan_row, "14.10b 整备阶段菜单列出空投计划行（turnDates 可读）")
		if drop_planned.ok:
			var drop_delayed: Dictionary = CampaignAirOperations.apply(drop_planned.value, "soviet",
				{"type": "delay-air-drop"}, data)
			expect.call(drop_delayed.ok and int(drop_delayed.value.campaignDropPlan.turn) == 6,
				"14.10c 空投计划可延后一回合（%s）" % str(drop_delayed.get("errorCode", "")))
			var drop_cancelled: Dictionary = CampaignAirOperations.apply(drop_planned.value, "soviet",
				{"type": "cancel-air-drop"}, data)
			expect.call(drop_cancelled.ok and drop_cancelled.value.get("campaignDropPlan") == null,
				"14.10c 空投计划可取消（%s）" % str(drop_cancelled.get("errorCode", "")))
		# 游戏开始前（setup）也可制定空投计划，且菜单可见。
		var setup_state := {"kind": "campaign", "turn": 1, "cursor": {"phase": "setup"},
			"opening": {"seat": "soviet", "units": drop_state.opening.units.duplicate(true),
				"pieces": drop_state.opening.pieces.duplicate(true),
				"airBases": drop_state.opening.airBases.duplicate(true),
				"hexControl": drop_state.opening.hexControl.duplicate(true) if drop_state.opening.get("hexControl") is Dictionary else {},
				"hedgehogs": drop_state.opening.hedgehogs.duplicate(true) if drop_state.opening.get("hedgehogs") is Array else []},
			"rng": drop_state.rng.duplicate(true) if drop_state.get("rng") is Dictionary else {},
			"weather": {"ground": "dry", "flight": "normal"}}
		var setup_plan: Dictionary = CampaignAirOperations.apply(setup_state, "soviet",
			{"type": "plan-air-drop", "unitId": drop_unit, "target": drop_target, "turn": 1}, data)
		expect.call(setup_plan.ok and setup_plan.value.get("campaignDropPlan") is Dictionary
			and int(setup_plan.value.campaignDropPlan.turn) == 1,
			"14.10b 游戏开始前可制定空投计划（%s）" % str(setup_plan.get("errorCode", "")))
		var setup_rows := DnieperMenu.build(setup_state, {}, data, "soviet", drop_target, drop_unit, 1)
		var has_setup_plan_row := false
		for row: Dictionary in setup_rows:
			for candidate: Dictionary in (row.get("actions", []) as Array):
				if str(candidate.get("type", "")) == "plan-air-drop":
					has_setup_plan_row = true
		expect.call(has_setup_plan_row, "14.10b 开局设置菜单列出空投计划行")

	_test_other_air_missions(expect, data)
	_test_phase_segment_gates(expect, data)


## OCS 2.3 / 14.2e / 14.6 / 14.9 / 14.10b：阶段与环节门禁矩阵。
static func _test_phase_segment_gates(expect: Callable, data: Dictionary) -> void:
	var probe: Dictionary = _record(data).state
	probe.cursor = {"first": "axis", "phasing": "axis", "phase": "movement"}
	probe.movementSegment = "movement"
	expect.call(CampaignAirOperations.segment_missions(probe) == CampaignAirOperations.movement_missions(),
		"移动阶段移动环节放行扫荡/转场/空运/空投")
	probe.movementSegment = "barrage"
	expect.call(CampaignAirOperations.segment_missions(probe) == CampaignAirOperations.BARRAGE_MISSIONS,
		"移动阶段轰炸环节只放行运输破坏")
	probe.movementSegment = "breakout"
	expect.call(CampaignAirOperations.segment_missions(probe).is_empty(), "突破段不放行空军任务")
	probe.cursor = {"first": "axis", "phasing": "axis", "phase": "reaction"}
	probe.erase("movementSegment")
	probe.lateTurnSegment = "movement"
	expect.call(CampaignAirOperations.segment_missions(probe) == CampaignAirOperations.movement_missions(),
		"反应阶段移动环节放行扫荡/转场/空运/空投")
	probe.lateTurnSegment = "shooting"
	expect.call(CampaignAirOperations.segment_missions(probe) == CampaignAirOperations.BARRAGE_MISSIONS,
		"反应阶段射击环节只放行运输破坏")
	probe.lateTurnSegment = "ground-combat"
	expect.call(CampaignAirOperations.segment_missions(probe).is_empty(), "反应阶段地面战斗段不放行空军任务")
	probe.cursor = {"first": "axis", "phasing": "axis", "phase": "combat"}
	probe.lateTurnSegment = "shooting"
	expect.call(CampaignAirOperations.segment_missions(probe).is_empty(), "战斗阶段不放行空军任务入口")

	# 14.6：战机扫荡在反应/进击阶段的移动环节均可执行。
	var react_state: Dictionary = _record(data).state
	react_state.cursor = {"first": "axis", "phasing": "axis", "phase": "reaction"}
	react_state.erase("movementSegment")
	react_state.lateTurnSegment = "movement"
	react_state.weather = {"ground": "dry", "flight": "normal"}
	var react_sweep := _launch_fighter_sweep(react_state, data)
	expect.call(not react_sweep.is_empty(), "反应阶段移动环节可执行战机扫荡")
	var sweep_target := ""
	var sweep_plane := ""
	if not react_sweep.is_empty():
		var mission: Dictionary = react_sweep.get("airMission", {})
		sweep_target = str((mission.get("target", {}) as Dictionary).get("hex", ""))
		var flights: Array = mission.get("flights", [])
		if not flights.is_empty():
			sweep_plane = str((flights[0] as Dictionary).get("id", ""))
	var exploit_state: Dictionary = _record(data).state
	exploit_state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "exploitation"}
	exploit_state.erase("movementSegment")
	exploit_state.lateTurnSegment = "movement"
	exploit_state.weather = {"ground": "dry", "flight": "normal"}
	expect.call(not _launch_fighter_sweep(exploit_state, data).is_empty(),
		"进击阶段移动环节可执行战机扫荡")
	if sweep_target != "" and sweep_plane != "":
		var shoot_state := react_state.duplicate(true)
		shoot_state.lateTurnSegment = "shooting"
		var reject_phase := CampaignAirOperations._launch_checks(shoot_state, data, "soviet",
			{"unitIds": [sweep_plane], "target": {"kind": "hex", "hex": sweep_target}}, "fighter-sweep")
		expect.call(str(reject_phase.get("errorCode", "")) == "air_mission_phase",
			"反应阶段射击环节拒绝战机扫荡（%s）" % str(reject_phase.get("errorCode", "")))
		var menu_state: Dictionary = _record(data).state
		menu_state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
		menu_state.movementSegment = "movement"
		menu_state.weather = {"ground": "dry", "flight": "normal"}
		var move_rows := DnieperMenu.build(menu_state, {}, data, "soviet", sweep_target, "", 1)
		var saw_move_sweep := false
		for row: Dictionary in move_rows:
			for candidate: Dictionary in (row.get("actions", []) as Array):
				if str(candidate.get("type", "")) == "launch-air-mission" \
						and str(candidate.get("mission", "")) == "fighter-sweep":
					saw_move_sweep = true
		expect.call(saw_move_sweep, "移动阶段移动环节菜单列出战机扫荡")
		menu_state.movementSegment = "barrage"
		var barrage_rows := DnieperMenu.build(menu_state, {}, data, "soviet", sweep_target, "", 1)
		var barrage_has_nontrain := false
		for row: Dictionary in barrage_rows:
			for candidate: Dictionary in (row.get("actions", []) as Array):
				if str(candidate.get("type", "")) == "launch-air-mission" \
						and str(candidate.get("mission", "")) != "trainbusting":
					barrage_has_nontrain = true
		expect.call(not barrage_has_nontrain, "移动阶段轰炸环节菜单不再列扫荡/转场/空运/空投")
		menu_state.cursor = {"first": "axis", "phasing": "axis", "phase": "reaction"}
		menu_state.erase("movementSegment")
		menu_state.lateTurnSegment = "movement"
		var react_rows := DnieperMenu.build(menu_state, {}, data, "soviet", sweep_target, "", 1)
		var saw_react_sweep := false
		for row: Dictionary in react_rows:
			for candidate: Dictionary in (row.get("actions", []) as Array):
				if str(candidate.get("type", "")) == "launch-air-mission" \
						and str(candidate.get("mission", "")) == "fighter-sweep":
					saw_react_sweep = true
		expect.call(saw_react_sweep, "反应阶段移动环节菜单列出战机扫荡")

	# 14.10b：补给空投在反应/进击移动环节可执行、射击环节拒绝；战斗单位空投仅移动阶段。
	var drop_state: Dictionary = _record(data).state
	drop_state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	drop_state.movementSegment = "movement"
	var drop_pair := _find_airdrop(drop_state, data)
	if not drop_pair.is_empty():
		var drop_origin := str(drop_pair.origin)
		var drop_target := str(drop_pair.target)
		var drop_action := {"type": "launch-air-mission", "mission": "air-drop",
			"unitIds": [str(drop_pair.id)],
			"target": {"kind": "hex", "hex": drop_target},
			"supplySource": {"kind": "hex", "hex": drop_origin}, "supplyTokens": 1}
		var drop_base := drop_state.duplicate(true)
		drop_base["supplyDumps"] = {"soviet": {drop_origin: 2}, "axis": {}}
		var react_drop := drop_base.duplicate(true)
		react_drop.cursor = {"first": "axis", "phasing": "axis", "phase": "reaction"}
		react_drop.erase("movementSegment")
		react_drop.lateTurnSegment = "movement"
		expect.call(CampaignAirOperations.apply(react_drop, "soviet", drop_action, data).ok,
			"反应阶段移动环节允许补给空投")
		var exploit_drop := drop_base.duplicate(true)
		exploit_drop.cursor = {"first": "soviet", "phasing": "soviet", "phase": "exploitation"}
		exploit_drop.erase("movementSegment")
		exploit_drop.lateTurnSegment = "movement"
		expect.call(CampaignAirOperations.apply(exploit_drop, "soviet", drop_action, data).ok,
			"进击阶段移动环节允许补给空投")
		var shoot_drop := drop_base.duplicate(true)
		shoot_drop.cursor = {"first": "axis", "phasing": "axis", "phase": "reaction"}
		shoot_drop.erase("movementSegment")
		shoot_drop.lateTurnSegment = "shooting"
		var reject_drop := CampaignAirOperations.apply(shoot_drop, "soviet", drop_action, data)
		expect.call(not reject_drop.ok and reject_drop.errorCode == "air_mission_phase",
			"反应阶段射击环节拒绝补给空投（%s）" % str(reject_drop.get("errorCode", "")))
		var unit_drop_payload := {"unitIds": [str(drop_pair.id)],
			"target": {"kind": "hex", "hex": drop_target}, "cargoUnitIds": ["dummy"]}
		expect.call(CampaignAirOperations._launch_checks(drop_base, data, "soviet",
			unit_drop_payload, "air-drop").is_empty(),
			"移动阶段放行战斗单位空投（仅环节门禁）")
		var reject_unit_drop := CampaignAirOperations._launch_checks(react_drop, data, "soviet",
			unit_drop_payload, "air-drop")
		expect.call(str(reject_unit_drop.get("errorCode", "")) == "air_mission_phase",
			"反应阶段拒绝战斗单位空投（%s）" % str(reject_unit_drop.get("errorCode", "")))


static func _test_other_air_missions(expect: Callable, data: Dictionary) -> void:
	# 1) 3.2/14.6：苏军战斗机扫荡敌方有 Active 飞机的空军基地。
	var sweep_state: Dictionary = _record(data).state
	sweep_state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	sweep_state.movementSegment = "movement"
	var sweep_out := _launch_fighter_sweep(sweep_state, data)
	expect.call(not sweep_out.is_empty(), "01 苏军可起飞战机扫荡任务")
	if not sweep_out.is_empty():
		var sweep_done := _finish_mission(sweep_out, data, "soviet")
		var sweep_history: Array = sweep_done.get("campaignAirHistory", [])
		expect.call(not sweep_history.is_empty()
			and str((sweep_history[-1] as Dictionary).get("kind", "")) == "fighter-sweep",
			"扫荡任务结算后写入空军历史")
		expect.call(sweep_done.get("airMission") == null, "扫荡任务完成后清空 airMission")

	# 2) 14.9/15.1：转场到本方另一空军基地（两倍印刷航程），落地后飞机位置回写。
	var transfer_state: Dictionary = _record(data).state
	transfer_state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	transfer_state.movementSegment = "movement"
	var transfer_pair := _find_transfer(transfer_state, data)
	expect.call(not transfer_pair.is_empty(), "01 找到可转场的苏军飞机与目标基地")
	if not transfer_pair.is_empty():
		var transfer_action := {"type": "launch-air-mission", "mission": "base-transfer",
			"unitIds": [str(transfer_pair.id)],
			"target": {"kind": "hex", "hex": str(transfer_pair.target)}}
		var transfer_out := CampaignAirOperations.apply(transfer_state, "soviet", transfer_action, data)
		expect.call(transfer_out.ok, "01 苏军可执行空军转场（%s）" % str(transfer_out.get("errorCode", "")))
		if transfer_out.ok:
			var transfer_done := _finish_mission(transfer_out.value, data, "soviet")
			var moved_hex := ""
			for raw: Variant in transfer_done.get("opening", {}).get("pieces", []):
				var piece: Dictionary = raw
				if str(piece.get("id", "")) == str(transfer_pair.id):
					var loc: Variant = piece.get("location")
					if loc is Dictionary:
						moved_hex = str((loc as Dictionary).get("hex", ""))
			expect.call(moved_hex == str(transfer_pair.target), "转场后飞机位置写到目标基地")
			var transfer_history: Array = transfer_done.get("campaignAirHistory", [])
			expect.call(not transfer_history.is_empty()
				and str((transfer_history[-1] as Dictionary).get("kind", "")) == "base-transfer",
				"转场完成后写入空军历史")

	# 3) 14.9：运输机从出发基地装载 1T 补给飞到另一本方基地卸载。
	var transport_state: Dictionary = _record(data).state
	transport_state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	transport_state.movementSegment = "movement"
	var transport_pair := _find_transport(transport_state, data)
	expect.call(not transport_pair.is_empty(), "01 找到可空运的运输机、出发基地与目标基地")
	if not transport_pair.is_empty():
		var origin_hex := str(transport_pair.origin)
		var dest_hex := str(transport_pair.target)
		transport_state["supplyDumps"] = {"soviet": {origin_hex: 2}, "axis": {}}
		var transport_action := {"type": "launch-air-mission", "mission": "transport",
			"unitIds": [str(transport_pair.id)],
			"target": {"kind": "hex", "hex": dest_hex},
			"supplySource": {"kind": "hex", "hex": origin_hex}, "supplyTokens": 1}
		var transport_out := CampaignAirOperations.apply(transport_state, "soviet", transport_action, data)
		expect.call(transport_out.ok, "01 苏军可执行空军空运（%s）" % str(transport_out.get("errorCode", "")))
		if transport_out.ok:
			var transport_done := _finish_mission(transport_out.value, data, "soviet")
			var dest_tokens := int(transport_done.get("supplyDumps", {}).get("soviet", {}).get(dest_hex, 0))
			var origin_tokens := int(transport_done.get("supplyDumps", {}).get("soviet", {}).get(origin_hex, 0))
			expect.call(dest_tokens == 1 and origin_tokens == 1, "空运完成后补给从出发基地转入目标基地")
			var transport_history: Array = transport_done.get("campaignAirHistory", [])
			expect.call(not transport_history.is_empty()
				and str((transport_history[-1] as Dictionary).get("kind", "")) == "transport",
				"空运完成后写入空军历史")
			expect.call(transport_done.get("airMission") == null, "空运完成后清空 airMission")

	# 4) 14.10：运输机对开阔/友方格执行补给空投（无地面单位的空投计划门禁）。
	var drop_state: Dictionary = _record(data).state
	drop_state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	drop_state.movementSegment = "movement"
	var drop_pair := _find_airdrop(transport_state, data)
	expect.call(not drop_pair.is_empty(), "01 找到可补给空投的运输机与合法目标格")
	if not drop_pair.is_empty():
		var drop_origin := str(drop_pair.origin)
		drop_state["supplyDumps"] = {"soviet": {drop_origin: 2}, "axis": {}}
		var drop_action := {"type": "launch-air-mission", "mission": "air-drop",
			"unitIds": [str(drop_pair.id)],
			"target": {"kind": "hex", "hex": str(drop_pair.target)},
			"supplySource": {"kind": "hex", "hex": drop_origin}, "supplyTokens": 1}
		var drop_out := CampaignAirOperations.apply(drop_state, "soviet", drop_action, data)
		expect.call(drop_out.ok, "01 苏军可执行补给空投（%s）" % str(drop_out.get("errorCode", "")))
		if drop_out.ok:
			var drop_done := _finish_mission(drop_out.value, data, "soviet")
			var drop_history: Array = drop_done.get("campaignAirHistory", [])
			expect.call(not drop_history.is_empty()
				and str((drop_history[-1] as Dictionary).get("kind", "")) == "air-drop",
				"补给空投完成后写入空军历史")
			expect.call(drop_done.get("airMission") == null, "补给空投完成后清空 airMission")


static func _launch_fighter_sweep(state: Dictionary, data: Dictionary) -> Dictionary:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var targets := {}
	for base: Dictionary in state.opening.airBases:
		var hex := str(base.get("hex", ""))
		if str(base.get("side", "")) == "axis" and hex != "":
			targets[hex] = true
	for raw: Variant in state.opening.pieces:
		var piece: Dictionary = raw
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != "soviet" \
				or piece.get("active") != true:
			continue
		var loc: Variant = piece.get("location")
		if not loc is Dictionary or str((loc as Dictionary).get("kind", "")) != "hex":
			continue
		var profile := AirBases.profile_of(data, piece)
		if profile.get("fighter") != true:
			continue
		var origin := str((loc as Dictionary).get("hex", ""))
		for target_hex: String in targets:
			if target_hex == origin:
				continue
			if not AirBases.in_range({"kind": "hex", "hex": origin},
					{"kind": "hex", "hex": target_hex}, int(profile.get("range", 0)), data):
				continue
			if AirBases.soviet_restriction("fighter-sweep", [profile],
					{"kind": "hex", "hex": target_hex}, data) != null:
				continue
			if CampaignAirMission.mission_error(state, data, "soviet", target_hex, [str(piece.get("id", ""))]) != "":
				continue
			var outcome := CampaignAirOperations.apply(state, "soviet",
				{"type": "launch-air-mission", "mission": "fighter-sweep",
					"unitIds": [str(piece.get("id", ""))], "target": {"kind": "hex", "hex": target_hex}}, data)
			if outcome.ok:
				return outcome.value
	return {}


static func _find_transfer(state: Dictionary, data: Dictionary) -> Dictionary:
	for raw: Variant in state.opening.pieces:
		var piece: Dictionary = raw
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != "soviet" \
				or piece.get("active") != true:
			continue
		var loc: Variant = piece.get("location")
		if not loc is Dictionary or str((loc as Dictionary).get("kind", "")) != "hex":
			continue
		var origin := str((loc as Dictionary).get("hex", ""))
		var profile := AirBases.profile_of(data, piece)
		for base: Dictionary in state.opening.airBases:
			if str(base.get("side", "")) != "soviet":
				continue
			var target := str(base.get("hex", ""))
			if target == "" or target == origin:
				continue
			if not AirBases.in_range({"kind": "hex", "hex": origin}, {"kind": "hex", "hex": target},
					int(profile.get("range", 0)) * AirBases.BASE_TRANSFER_RANGE_MULTIPLIER, data):
				continue
			var outcome := CampaignAirOperations.apply(state, "soviet",
				{"type": "launch-air-mission", "mission": "base-transfer",
					"unitIds": [str(piece.get("id", ""))], "target": {"kind": "hex", "hex": target}}, data)
			if outcome.ok:
				return {"id": str(piece.get("id", "")), "target": target}
	return {}


static func _find_transport(state: Dictionary, data: Dictionary) -> Dictionary:
	for raw: Variant in state.opening.pieces:
		var piece: Dictionary = raw
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != "soviet" \
				or piece.get("active") != true:
			continue
		var loc: Variant = piece.get("location")
		if not loc is Dictionary or str((loc as Dictionary).get("kind", "")) != "hex":
			continue
		var profile := AirBases.profile_of(data, piece)
		if float(profile.get("transport", 0)) < 1.0:
			continue
		var origin := str((loc as Dictionary).get("hex", ""))
		for base: Dictionary in state.opening.airBases:
			if str(base.get("side", "")) != "soviet":
				continue
			var target := str(base.get("hex", ""))
			if target == "" or target == origin:
				continue
			if not AirBases.in_range({"kind": "hex", "hex": origin}, {"kind": "hex", "hex": target},
					int(profile.get("range", 0)), data):
				continue
			if AirBases.soviet_restriction("transport", [profile], {"kind": "hex", "hex": target}, data) != null:
				continue
			var probe := state.duplicate(true)
			probe["supplyDumps"] = {"soviet": {origin: 2}, "axis": {}}
			var outcome := CampaignAirOperations.apply(probe, "soviet",
				{"type": "launch-air-mission", "mission": "transport",
					"unitIds": [str(piece.get("id", ""))], "target": {"kind": "hex", "hex": target},
					"supplySource": {"kind": "hex", "hex": origin}, "supplyTokens": 1}, data)
			if outcome.ok:
				return {"id": str(piece.get("id", "")), "origin": origin, "target": target}
	return {}


static func _find_airdrop(state: Dictionary, data: Dictionary) -> Dictionary:
	var terrains: Dictionary = data.get("view", {}).get("mapGraph", {}).get("terrains", {})
	var axis_sources: Array = data.get("view", {}).get("supplySources", {}).get("axis", [])
	for raw: Variant in state.opening.pieces:
		var piece: Dictionary = raw
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != "soviet" \
				or piece.get("active") != true:
			continue
		var loc: Variant = piece.get("location")
		if not loc is Dictionary or str((loc as Dictionary).get("kind", "")) != "hex":
			continue
		var profile := AirBases.profile_of(data, piece)
		if float(profile.get("transport", 0)) < 1.0:
			continue
		var origin := str((loc as Dictionary).get("hex", ""))
		for raw_hex: Variant in terrains:
			var target := str(raw_hex)
			if target == origin or axis_sources.has(target):
				continue
			var terrain: Variant = terrains[target]
			var clear := false
			if terrain is Array:
				for kind: Variant in terrain:
					if str(kind) == "Open" or str(kind) == "Village":
						clear = true
						break
			if not clear:
				continue
			if not AirBases.in_range({"kind": "hex", "hex": origin}, {"kind": "hex", "hex": target},
					int(profile.get("range", 0)), data):
				continue
			if AirBases.soviet_restriction("air-drop", [profile], {"kind": "hex", "hex": target}, data) != null:
				continue
			var probe := state.duplicate(true)
			probe["supplyDumps"] = {"soviet": {origin: 2}, "axis": {}}
			var outcome := CampaignAirOperations.apply(probe, "soviet",
				{"type": "launch-air-mission", "mission": "air-drop",
					"unitIds": [str(piece.get("id", ""))], "target": {"kind": "hex", "hex": target},
					"supplySource": {"kind": "hex", "hex": origin}, "supplyTokens": 1}, data)
			if outcome.ok:
				return {"id": str(piece.get("id", "")), "origin": origin, "target": target}
	return {}


static func _record(data: Dictionary) -> Dictionary:
	var record: Dictionary = Campaign.create_record(data.opening, 7.0, data).value
	record.state.cursor = {"first": "axis", "phasing": "axis", "phase": "movement"}
	record.state.movementSegment = "barrage"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	_place_free_aircraft(record.state)
	return record


## 初设结束后自由初设飞机已落位：把池里的飞机按本方空军基地轮流铺开，供空军任务用例取机。
static func _place_free_aircraft(state: Dictionary) -> void:
	var bases := {"axis": [], "soviet": []}
	for raw_base: Variant in state.opening.airBases:
		if raw_base is Dictionary and str((raw_base as Dictionary).get("side", "")) in bases:
			var hex := str((raw_base as Dictionary).get("hex", ""))
			if hex != "":
				(bases[str((raw_base as Dictionary).get("side", ""))] as Array).append(hex)
	var remaining := []
	var cursor := {"axis": 0, "soviet": 0}
	for raw_pool: Variant in state.get("airPool", []):
		if not raw_pool is Dictionary:
			continue
		var entry: Dictionary = raw_pool
		var side := str(entry.get("side", ""))
		var side_bases: Array = bases.get(side, [])
		if side_bases.is_empty():
			remaining.append(entry)
			continue
		var base_hex := str(side_bases[int(cursor.get(side, 0)) % side_bases.size()])
		cursor[side] = int(cursor.get(side, 0)) + 1
		(state.opening.pieces as Array).append({
			"id": str(entry.get("id", "")), "kind": "aircraft", "side": side,
			"definition": str(entry.get("definition", "")),
			"location": {"kind": "hex", "hex": base_hex},
			"stepsLost": 0, "reduced": entry.get("reduced") == true, "active": true,
			"setupPlaced": true})
	state["airPool"] = remaining


static func _launch_trainbusting(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var terrains: Dictionary = data.get("view", {}).get("mapGraph", {}).get("terrains", {})
	for raw: Variant in state.opening.pieces:
		var piece: Dictionary = raw
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != side \
				or piece.get("active") != true:
			continue
		var location: Variant = piece.get("location")
		if not location is Dictionary or str((location as Dictionary).get("kind", "")) != "hex":
			continue
		var profile: Dictionary = (definitions.get(str(piece.get("definition", "")), {}) as Dictionary).get("combatStats", {})
		if float(profile.get("bombing", 0)) <= 0 or profile.get("tankBuster") == true:
			continue
		var origin := str((location as Dictionary).get("hex", ""))
		var targets := _nearby_targets(origin, neighbors, terrains, 4)
		var tried := 0
		for target_hex: String in targets:
			if target_hex == origin:
				continue
			if int(profile.get("range", 0)) <= 0 \
					or not AirBases.in_range({"kind": "hex", "hex": origin},
						{"kind": "hex", "hex": target_hex}, int(profile.get("range", 0)), data):
				continue
			if CampaignAirMission.axis_range_error(state, data, target_hex) != "":
				continue
			tried += 1
			if tried > 6:
				break
			var action := {"type": "launch-air-mission", "mission": "trainbusting",
				"unitIds": [str(piece.get("id", ""))], "target": {"kind": "hex", "hex": target_hex}}
			var outcome := CampaignAirOperations.apply(state, side, action, data)
			if outcome.ok:
				return outcome.value
	return {}


static func _nearby_targets(origin: String, neighbors: Dictionary, terrains: Dictionary,
		max_depth: int) -> Array:
	var result := []
	var frontier := [origin]
	var seen := {origin: true}
	var depth := 0
	while not frontier.is_empty() and depth < max_depth:
		depth += 1
		var next := []
		for hex: String in frontier:
			for raw: Variant in (neighbors.get(hex, []) as Array):
				var step := str(raw)
				if seen.has(step):
					continue
				seen[step] = true
				next.append(step)
				if terrains.has(step):
					result.append(step)
		frontier = next
	return result


static func _finish_mission(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var current := state
	for _step in range(12):
		var mission: Variant = current.get("airMission")
		if not mission is Dictionary:
			return current
		var step: Dictionary = (mission as Dictionary).get("step", {})
		var kind := str(step.get("kind", ""))
		var actor := CampaignAirOperations.pending_actor(current, data)
		if kind == "interception":
			var skip := CampaignAirOperations.apply(current, actor,
				{"type": "respond-interception", "unitId": null}, data)
			if not skip.ok:
				return current
			current = skip.value
		elif kind == "combat-aborts":
			var none := CampaignAirOperations.apply(current, actor,
				{"type": "choose-air-aborts", "unitIds": []}, data)
			if not none.ok:
				return current
			current = none.value
		elif kind == "pick-attacker" or kind == "pick-defender":
			var target: Dictionary = (mission as Dictionary).get("target", {})
			var candidates := AirBases.active_at(CampaignAirOperations.board_view(current, data),
				actor, target)
			var picked := ""
			for piece: Dictionary in candidates:
				if kind == "pick-attacker" \
						and AirBases.profile_of(data, piece).get("fighter") != true:
					continue
				picked = str(piece.get("id", ""))
				break
			if picked == "":
				return current
			var fight := CampaignAirOperations.apply(current, actor,
				{"type": "choose-air-combat-unit", "unitId": picked}, data)
			if not fight.ok:
				return current
			current = fight.value
		elif kind == "flak-loss":
			var candidates: Array = step.get("candidates", [])
			if candidates.is_empty():
				return current
			var loss := CampaignAirOperations.apply(current, actor,
				{"type": "choose-flak-loss", "unitId": str(candidates[0])}, data)
			if not loss.ok:
				return current
			current = loss.value
		elif kind == "return":
			var returning: Array = (mission as Dictionary).get("returning", [])
			if returning.is_empty():
				return current
			var plane_id := str(returning[0])
			var board := CampaignAirOperations.board_view(current, data)
			var options := AirBases.return_options(board, side, plane_id, data)
			if options.is_empty():
				return current
			var back := CampaignAirOperations.apply(current, side,
				{"type": "return-aircraft", "unitId": plane_id, "base": options[0]}, data)
			if not back.ok:
				return current
			current = back.value
		elif kind == "airlift-cargo" or kind == "airdrop-cargo" or kind == "airlift-landing":
			var quit: String = str((mission as Dictionary).get("side", side))
			var action: Dictionary = {"type": kind.replace("airlift-", "choose-airlift-")}
			if kind == "airdrop-cargo":
				var options: Array = step.get("options", [])
				if options.is_empty():
					return current
				action = {"type": "choose-airdrop-cargo",
					"disposition": str((options[0] as Dictionary).get("choice", "drop"))}
			else:
				action = {"type": "choose-airlift-cargo", "cargo": {"unitIds": [], "tokens": 0}}
			var settled := CampaignAirOperations.apply(current, str(quit), action, data)
			if not settled.ok:
				return current
			current = settled.value
		else:
			return current
	return current


static func _axis_planes(state: Dictionary) -> Array:
	var ids: Array = []
	for piece: Variant in state.opening.pieces:
		if str((piece as Dictionary).get("kind", "")) == "aircraft" \
				and str((piece as Dictionary).get("side", "")) == "axis":
			ids.append(str((piece as Dictionary).get("id", "")))
	return ids


static func _set_plane(state: Dictionary, id: String, location: Dictionary) -> void:
	for piece: Variant in state.opening.pieces:
		if str((piece as Dictionary).get("id", "")) == id:
			(piece as Dictionary)["location"] = location
			(piece as Dictionary)["active"] = true
			return


static func _expect_rumania_box_transfer_out(data: Dictionary) -> String:
	var record := _record(data)
	var state: Dictionary = record.state
	var ids := _axis_planes(state)
	if ids.is_empty():
		return "no_axis_plane"
	_set_plane(state, str(ids[0]), {"kind": "off-map-air", "box": RumaniaAirBox.NAME})
	var origin_hex := "C50.1"
	state.opening.airBases.append({"side": "axis", "hex": origin_hex, "level": 2})
	state.movementSegment = "movement"
	var outcome := CampaignAirOperations.apply(state, "axis", {"type": "launch-air-mission",
		"mission": "base-transfer", "unitIds": [str(ids[0])],
		"target": {"kind": "hex", "hex": origin_hex}}, data)
	if outcome.ok:
		return "ok"
	return str(outcome.errorCode)


static func _expect_rumania_box_full_reject(data: Dictionary) -> String:
	var record := _record(data)
	var state: Dictionary = record.state
	var ids := _axis_planes(state)
	if ids.size() < 5:
		return "not_enough_axis_planes"
	for index in range(4):
		_set_plane(state, str(ids[index]), {"kind": "off-map-air", "box": RumaniaAirBox.NAME})
	var origin_hex := "C50.1"
	state.opening.airBases.append({"side": "axis", "hex": origin_hex, "level": 2})
	_set_plane(state, str(ids[4]), {"kind": "hex", "hex": origin_hex})
	state.movementSegment = "movement"
	var outcome := CampaignAirOperations.apply(state, "axis", {"type": "launch-air-mission",
		"mission": "base-transfer", "unitIds": [str(ids[4])],
		"target": {"kind": "off-map-air", "box": RumaniaAirBox.NAME}}, data)
	if outcome.ok:
		return "ok"
	return str(outcome.errorCode)


static func _expect_soviet_range_reject(_state: Dictionary, _data: Dictionary) -> bool:
	var neighbors := {}
	var terrains := {}
	for index in range(17):
		var hex := "h%d" % index
		terrains[hex] = ["Open"]
		if index < 16:
			neighbors[hex] = ["h%d" % (index + 1)]
		else:
			neighbors[hex] = []
	for index in range(1, 17):
		neighbors["h%d" % index].append("h%d" % (index - 1))
	var data := {"campaign": {"fronts": []}, "view": {
		"mapGraph": {"neighbors": neighbors, "terrains": terrains},
		"catalog": {"definitions": {
			"hq": {"kind": "land", "side": "soviet", "name": "Sov 3 Ukr Front - 17th Air Army"},
			"air": {"kind": "aircraft", "side": "soviet", "name": "Sov IL.2 17th Air Army",
				"combatStats": {"bombing": 3, "range": 99}}}}}}
	var state := {
		"turn": 1,
		"cursor": {"first": "soviet", "phasing": "soviet", "phase": "movement"},
		"movementSegment": "barrage",
		"weather": {"ground": "dry", "flight": "normal"},
		"rng": {},
		"barrageHistory": [], "trainbusting": [], "supplyDumps": {"soviet": {}, "axis": {}},
		"opening": {
			"units": {"hq": {"side": "soviet", "kind": "air-army-hq", "definition": "hq", "hex": "h0"}},
			"pieces": [{"id": "p1", "kind": "aircraft", "side": "soviet", "definition": "air",
				"location": {"kind": "hex", "hex": "h0"}, "active": true}],
			"airBases": [{"side": "soviet", "hex": "h0"}],
			"hexControl": {}, "hedgehogs": [], "dumps": {}}}
	var outcome := CampaignAirOperations.apply(state, "soviet", {"type": "launch-air-mission",
		"mission": "trainbusting", "unitIds": ["p1"], "target": {"kind": "hex", "hex": "h16"}}, data)
	return not outcome.ok and outcome.errorCode == "air_mission_range"


static func _test_movement_barrage_menu(expect: Callable, data: Dictionary) -> void:
	var state: Dictionary = _record(data).state
	# 普通地面炮兵在移动阶段末空/海军射击段不能轰炸（无方面军标记时）。
	var probe_units := {
		"test:axis-gun": {"hex": "B20.29", "side": "axis", "kind": "land", "combat": true,
			"definition": "land:id:1", "printedRe": 1, "printedSteps": 1, "mode": "combat"},
		"test:soviet-target": {"hex": "B20.28", "side": "soviet", "kind": "land", "combat": true,
			"printedRe": 1, "printedSteps": 1},
	}
	var probe_state := {"cursor": {"first": "axis", "phasing": "axis", "phase": "movement"},
		"movementSegment": "barrage", "barrage": null, "combat": null, "barrageHistory": [],
		"opening": {"units": probe_units}, "supplyDumps": {"axis": {}, "soviet": {}}}
	var refused: Dictionary = CampaignCombat._declare_barrage(probe_state, "axis",
		{"target": "B20.28", "batteries": [{"unitId": "test:axis-gun"}]}, data)
	expect.call(not refused.ok and refused.errorCode == "barrage_phase",
		"移动阶段末普通地面炮兵不能轰炸（%s）" % str(refused.get("errorCode", "")))

	var target_hex := _axis_barrage_target(state, data)
	expect.call(target_hex != "", "01 轴心能在移动阶段末找到可实施空军轰炸的目标格")
	if target_hex == "":
		return
	var rows := DnieperMenu.build(state, {}, data, "axis", target_hex, "", 1)
	var saw_air_barrage := false
	var saw_ground_barrage := false
	var saw_launch := false
	var air_action := {}
	for row: Dictionary in rows:
		for candidate: Dictionary in (row.get("actions", []) as Array):
			var kind := str(candidate.get("type", ""))
			if kind == "declare-campaign-barrage":
				if candidate.get("aircraft") is Array and not (candidate.get("aircraft") as Array).is_empty():
					saw_air_barrage = true
					air_action = candidate
				if candidate.get("batteries") is Array and not (candidate.get("batteries") as Array).is_empty():
					saw_ground_barrage = true
			elif kind == "launch-air-mission":
				saw_launch = true
	expect.call(saw_air_barrage, "移动阶段末菜单列出空军轰炸行")
	expect.call(not saw_ground_barrage, "移动阶段末菜单不出现普通地面炮兵轰炸行")
	expect.call(saw_launch, "移动阶段末轰炸环节菜单列出空军任务行（运输破坏）")
	if not air_action.is_empty():
		var declared: Dictionary = CampaignCombat.apply(state.duplicate(true), "axis", air_action, data)
		expect.call(declared.ok, "菜单空军轰炸动作可提交（%s）" % str(declared.get("errorCode", "")))
	# 2.2f：目标格只有软目标时，右键空军轰炸不得选反坦克机。
	var soft_state: Dictionary = state.duplicate(true)
	var soft_targets := []
	for unit_id: String in soft_state.opening.units:
		var unit: Dictionary = soft_state.opening.units[unit_id]
		if str(unit.get("side", "")) == "soviet" and unit.get("combat") == true \
				and str(unit.get("hex", "")) == target_hex:
			soft_targets.append(unit_id)
	for unit_id: String in soft_targets:
		soft_state.opening.units.erase(unit_id)
	soft_state.opening.units["test:soviet:soft-target"] = {
		"hex": target_hex, "side": "soviet", "kind": "land", "combat": true,
		"combatClass": "other", "printedRe": 1, "printedSteps": 1}
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var piece_index := {}
	for raw_piece: Variant in soft_state.opening.pieces:
		piece_index[str((raw_piece as Dictionary).get("id", ""))] = raw_piece
	var picks_tank_buster := false
	for plane_id: Variant in DnieperMenu._aircraft_for(soft_state, data, "axis", target_hex):
		if CampaignSpecialRules.is_tank_buster(piece_index.get(str(plane_id), {}), definitions):
			picks_tank_buster = true
	expect.call(not picks_tank_buster, "2.2f：右键空军轰炸对软目标不选反坦克机")
	# 1.3：驻罗马尼亚空军盒的轴心飞机可对罗马尼亚境内目标出空军轰炸行（盒内不战斗/不轰炸指盒本身）。
	var box_state: Dictionary = _record(data).state
	var box_piece_id := ""
	var box_range := 0
	for raw_piece: Variant in box_state.opening.pieces:
		var piece: Dictionary = raw_piece
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != "axis" \
				or piece.get("active") != true:
			continue
		var stats: Dictionary = (definitions.get(str(piece.get("definition", "")), {}) as Dictionary).get("combatStats", {})
		if float(stats.get("bombing", 0)) < 1.0:
			continue
		box_piece_id = str(piece.get("id", ""))
		box_range = int(stats.get("range", 0))
		break
	expect.call(box_piece_id != "" and box_range > 0, "01 找到可驻罗马尼亚盒的轴心轰炸机")
	for raw_piece: Variant in box_state.opening.pieces:
		var piece: Dictionary = raw_piece
		if box_piece_id != "" and str(piece.get("id", "")) == box_piece_id:
			piece["location"] = {"kind": "off-map-air", "box": RumaniaAirBox.NAME}
		elif str(piece.get("kind", "")) == "aircraft" and str(piece.get("side", "")) == "axis":
			piece["active"] = false
	var box_target := ""
	var luftflotte_hex := ""
	for unit: Dictionary in box_state.opening.units.values():
		if str(unit.get("side", "")) == "axis" and str(unit.get("kind", "")) == "luftflotte-hq" \
				and str(unit.get("hex", "")) != "":
			luftflotte_hex = str(unit.get("hex", ""))
			break
	if box_piece_id != "":
		for raw_hex: Variant in data.get("view", {}).get("mapGraph", {}).get("terrains", {}):
			var hex := str(raw_hex)
			if RumaniaAirBox.mission_error(hex, box_range, data) != "":
				continue
			if luftflotte_hex != "" \
					and CampaignAirMission.distance(data, luftflotte_hex, hex, 61) > 60:
				continue
			box_target = hex
			break
		expect.call(box_target != "", "01 找到罗马尼亚境内且满足 2.2c 的轰炸目标格")
	if box_target != "":
		box_state.opening.units["test:soviet:box-target"] = {
			"hex": box_target, "side": "soviet", "kind": "land", "combat": true,
			"combatClass": "armor", "printedRe": 1, "printedSteps": 1}
		var box_aircraft := DnieperMenu._aircraft_for(box_state, data, "axis", box_target)
		expect.call(box_aircraft.has(box_piece_id), "1.3：罗马尼亚盒内飞机进入空军轰炸候选（%s）" % str(box_aircraft))
		var box_rows := DnieperMenu.build(box_state, {}, data, "axis", box_target, "", 1)
		var box_barrage_row: Dictionary = {}
		var box_train_row: Dictionary = {}
		for row: Dictionary in box_rows:
			for candidate: Dictionary in (row.get("actions", []) as Array):
				if str(candidate.get("type", "")) == "declare-campaign-barrage" \
						and (candidate.get("aircraft", []) as Array).has(box_piece_id):
					box_barrage_row = candidate
				elif str(candidate.get("type", "")) == "launch-air-mission" \
						and str(candidate.get("mission", "")) == "trainbusting" \
						and (candidate.get("unitIds", []) as Array).has(box_piece_id):
					box_train_row = candidate
		expect.call(not box_barrage_row.is_empty(), "1.3：移动阶段末菜单列出罗马尼亚盒起飞的空军轰炸行")
		if not box_barrage_row.is_empty():
			var box_declared: Dictionary = CampaignCombat.apply(box_state.duplicate(true), "axis", box_barrage_row, data)
			expect.call(box_declared.ok, "1.3：罗马尼亚盒起飞的空军轰炸可提交（%s）" % str(box_declared.get("errorCode", "")))
		expect.call(not box_train_row.is_empty(), "1.3：罗马尼亚盒内飞机可列出运输破坏任务行")
		if not box_train_row.is_empty():
			var box_launched: Dictionary = CampaignAirOperations.apply(box_state.duplicate(true), "axis", box_train_row, data)
			expect.call(box_launched.ok, "1.3：罗马尼亚盒内飞机运输破坏任务可提交（%s）" % str(box_launched.get("errorCode", "")))

	# 侧栏同一阶段使用同一组入口。
	var record := {"state": state, "revision": 1}
	var side_actions := DnieperView._actions(record, data, {"hex": target_hex}, "axis")
	var side_launch := false
	for row: Dictionary in side_actions:
		for candidate: Dictionary in (row.get("actions", []) as Array):
			if str(candidate.get("type", "")) == "launch-air-mission" \
					and CampaignAirOperations.OPS_MISSIONS.has(str(candidate.get("mission", ""))):
				side_launch = true
	expect.call(side_launch, "移动阶段末侧栏也列出空军任务入口")


static func _axis_barrage_target(state: Dictionary, data: Dictionary) -> String:
	var terrains: Dictionary = data.get("view", {}).get("mapGraph", {}).get("terrains", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	for raw: Variant in state.opening.pieces:
		var piece: Dictionary = raw
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != "axis" \
				or piece.get("active") != true:
			continue
		var location: Variant = piece.get("location")
		if not location is Dictionary or str((location as Dictionary).get("kind", "")) != "hex":
			continue
		var origin := str((location as Dictionary).get("hex", ""))
		for raw_target: Variant in (neighbors.get(origin, []) as Array):
			var target := str(raw_target)
			if target == origin or not terrains.has(target):
				continue
			if CampaignAirMission.axis_range_error(state, data, target) != "":
				continue
			state.opening.units["test:soviet:barrage-target"] = {
				"hex": target, "side": "soviet", "kind": "land", "combat": true,
				"combatClass": "armor", "printedRe": 1, "printedSteps": 1}
			return target
	return ""


static func _test_fractional_transport(expect: Callable, data: Dictionary) -> void:
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var terrains: Dictionary = data.get("view", {}).get("mapGraph", {}).get("terrains", {})
	var origin := ""
	var target := ""
	for raw: Variant in neighbors:
		var hex := str(raw)
		if not terrains.has(hex):
			continue
		for raw_neighbor: Variant in (neighbors[raw] as Array):
			var step := str(raw_neighbor)
			if terrains.has(step):
				origin = hex
				target = step
				break
		if origin != "":
			break
	if origin == "":
		expect.call(false, "01 地图图能取到相邻两格用于空运测试")
		return
	var pieces := [
		{"id": "test:he-1", "kind": "aircraft", "side": "axis", "definition": "aircraft:id:4169",
			"location": {"kind": "hex", "hex": origin}, "active": true},
		{"id": "test:he-2", "kind": "aircraft", "side": "axis", "definition": "aircraft:id:4169",
			"location": {"kind": "hex", "hex": origin}, "active": true},
	]
	var dump_id := "axis:hex:%s" % origin
	var state := {
		"pieces": pieces, "units": {}, "cursor": {"phase": "movement", "phasing": "axis",
			"first": "axis", "turn": 1}, "turn": 1,
		"weather": {"ground": "dry", "flight": "normal"}, "airHistory": [],
		"dumps": {dump_id: {"side": "axis", "location": "on-map", "tokens": 2}},
		"airBases": [{"side": "axis", "hex": origin, "level": 2},
			{"side": "axis", "hex": target, "level": 2}],
		"moved": [], "groundMovement": {"moved": []}, "supplyDumps": {"axis": {}, "soviet": {}},
		"barrage": null, "combat": null, "airMission": null, "airfieldCapacityChoice": null,
		"_airData": data,
	}
	var profile := AirBases.profile_of(data, pieces[0])
	var action := {"supplySource": {"kind": "hex", "hex": origin}, "supplyTokens": 1}
	var single := AirTransport.load(state, "axis", {"kind": "hex", "hex": target}, action,
		[{"id": "test:he-1", "origin": {"kind": "hex", "hex": origin}}], [profile], data)
	expect.call(not single.ok and single.errorCode == "air_cargo_capacity",
		"单架 1/2T 运输机不能装载 1T 补给（%s）" % str(single.get("errorCode", "")))
	var flights := [
		{"id": "test:he-1", "origin": {"kind": "hex", "hex": origin}},
		{"id": "test:he-2", "origin": {"kind": "hex", "hex": origin}},
	]
	var combined := AirTransport.load(state, "axis", {"kind": "hex", "hex": target}, action,
		flights, [profile, profile], data)
	expect.call(combined.ok and int(combined.value.airlift.tokens) == 1
		and (combined.value.airlift.carriers as Array).size() == 2,
		"两架 1/2T 运输机合并可装载 1T 补给（%s）" % str(combined.get("errorCode", "")))
	var too_much := {"supplySource": {"kind": "hex", "hex": origin}, "supplyTokens": 2}
	var over := AirTransport.load(state, "axis", {"kind": "hex", "hex": target}, too_much,
		flights, [profile, profile], data)
	expect.call(not over.ok and over.errorCode == "air_cargo_capacity",
		"两架 1/2T 合计 1T，不能装载 2T（%s）" % str(over.get("errorCode", "")))

	# 菜单按 14.9a/b 提供两架合运 1T 的入口。
	var board := state.duplicate(true)
	board["turn"] = {"weather": {"flight": "normal"}}
	board["airMission"] = null
	var menu: Array = []
	ScorpionView._append_air_launch_menu(board, "axis", {"hex": target}, data, menu)
	var found_combined := false
	for entry: Dictionary in menu:
		for candidate: Dictionary in (entry.get("actions", []) as Array):
			if str(candidate.get("type", "")) != "launch-air-mission" \
					or str(candidate.get("mission", "")) != "transport":
				continue
			if (candidate.get("unitIds", []) as Array).size() == 2 \
					and int(candidate.get("supplyTokens", 0)) == 1:
				found_combined = true
	expect.call(found_combined, "空军起飞菜单提供两架 1/2T 合运 1T 的入口")