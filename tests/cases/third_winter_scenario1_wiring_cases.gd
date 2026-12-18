extends RefCounted

## 剧本 01 专规接通回归：1.4a 炸桥决策、1.4d 渡轮 SP、1.5 舟桥、1.3 罗马尼亚盒、
## 2.3a Kessel HQ、3.3c–e 方面军姿态、13.3f-B/13.3g 铁路换轨与视图/菜单入口。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignVolga := preload("res://works/third-winter/rules/campaign_volga.gd")
const CampaignKherson := preload("res://works/third-winter/rules/campaign_kherson_ferry.gd")
const CampaignKessel := preload("res://works/third-winter/rules/campaign_kessel.gd")
const CampaignCombatLosses := preload("res://works/third-winter/rules/campaign_combat_losses.gd")
const CampaignAirPlacement := preload("res://works/third-winter/rules/campaign_air_placement.gd")
const CampaignAirRefit := preload("res://works/third-winter/rules/campaign_air_refit.gd")
const CampaignRailConversion := preload("res://works/third-winter/rules/campaign_rail_conversion.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignKhersonFerry := preload("res://works/third-winter/rules/campaign_kherson_ferry.gd")
const RumaniaAirBox := preload("res://works/third-winter/rules/rumania_air_box.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")
const CampaignSupplyPhase := preload("res://works/third-winter/rules/campaign_supply_phase.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const KESSEL_ID := "campaign-setup:654"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（专规接通）"))
	if not bundle.ok:
		return
	var data: Dictionary = (bundle.value as Dictionary).duplicate(true)
	_check_kessel(expect, data)
	_check_rumania_box(expect, data)
	_check_rumania_box_sp(expect, data)
	_check_front_hq_kinds(expect, data)
	_check_rail_conversion(expect, data)
	_check_bridge_rows(expect, data)
	_check_view_rows(expect, data)


static func _record(data: Dictionary) -> Dictionary:
	var record: Dictionary = Campaign.create_record(data.opening, 9.0, data).value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	record.state.opening.hexControl = {}
	record.state.groundMovement = {"moved": [], "zocNegated": []}
	return record


static func _check_front_hq_kinds(expect: Callable, data: Dictionary) -> void:
	var kinds := ["army", "tank_army", "guard_army", "guard_tank_army", "shock_army"]
	var expected := 0
	var covered := {}
	for raw_id: Variant in data.opening.units:
		var unit: Dictionary = data.opening.units[raw_id]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("kind", "")) != "hq" \
				or str(unit.get("hex", "")) == "":
			continue
		var hq_kind := str(unit.get("hqKind", ""))
		if hq_kind in kinds:
			expected += 1
		if FrontBarrage.is_army_hq_for(data, unit):
			covered[hq_kind] = true
	expect.call(expected >= 27 and covered.size() == kinds.size(),
		"3.3b：01 在图各类集团军 HQ 全部计入方面军编成（%d 枚）" % expected)
	expect.call(covered.has("tank_army") and covered.has("guard_army")
		and covered.has("guard_tank_army") and covered.has("shock_army"),
		"3.3b：坦克/近卫/近卫坦克/突击集团军 HQ 不再漏计")


static func _check_kessel(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	var state: Dictionary = record.state.duplicate(true)
	state.cursor = {"first": "axis", "phasing": "axis", "phase": "reinforcement"}
	state.reinforcement = {"stage": "ordinary"}
	var unit: Dictionary = state.opening.units[KESSEL_ID]
	expect.call(CampaignKessel.is_kessel_unit(unit, data), "2.3a：01 初设识别 Kessel HQ")
	expect.call(CampaignKessel.window_error(state, "axis") == "", "2.3a：轴心增援阶段窗口开放")
	expect.call(CampaignKessel.window_error(state, "soviet") != "", "2.3a：苏军增援阶段不能操作")
	var removed: Dictionary = CampaignKessel.apply(state, "axis",
		{"type": CampaignKessel.TYPE_REMOVE, "unitId": KESSEL_ID}, data)
	expect.call(removed.ok, "2.3a：轴心增援阶段可主动移走 Kessel HQ")
	if not removed.ok:
		return
	var after_remove: Dictionary = removed.value
	expect.call(str(after_remove.opening.units[KESSEL_ID].get("hex", "")) == "",
		"2.3a：移走后离开盘面")
	var ready_turn := int(state.get("turn", 1)) + CampaignKessel.RETURN_TURNS
	expect.call(int(after_remove.kesselReturns.get(unit.definition, 0)) == ready_turn,
		"2.3a：移走记 3 回合后返还")
	var early := CampaignKessel.apply(after_remove.duplicate(true), "axis",
		{"type": CampaignKessel.TYPE_PLACE, "unitId": KESSEL_ID, "hex": "B42.6"}, data)
	expect.call(not early.ok, "2.3a：未到返还回合不能放回")
	var target_hex := ""
	for raw_id: Variant in after_remove.opening.units:
		var other: Dictionary = after_remove.opening.units[raw_id]
		if str(other.get("side", "")) == "axis" and other.get("combat") == true \
				and str(other.get("hex", "")) != "" and not bool(other.get("deadPile", false)):
			target_hex = str(other.hex)
			break
	var later: Dictionary = after_remove.duplicate(true)
	later.turn = ready_turn
	var placed := CampaignKessel.apply(later, "axis",
		{"type": CampaignKessel.TYPE_PLACE, "unitId": KESSEL_ID, "hex": target_hex}, data)
	expect.call(placed.ok and str(placed.value.opening.units[KESSEL_ID].hex) == target_hex,
		"2.3a：到回合后可与本方战斗单位同格放回")
	var lost: Dictionary = CampaignCombatLosses.apply(state, {KESSEL_ID: 1}, data)
	expect.call(lost.ok, "2.3a：Kessel HQ 战斗损失结算")
	if lost.ok:
		expect.call(bool(lost.value.opening.units[KESSEL_ID].get("deadPile", false)),
			"2.3a：被毁进死人堆")
		expect.call(int(lost.value.get("kesselReturns", {}).get(unit.definition, 0))
			== int(state.get("turn", 1)) + 3, "2.3a：被毁同样记 3 回合后返还")
		expect.call(not bool(lost.value.get("hqRecoveries", []).size() > 0),
			"2.3a：Kessel HQ 不走普通 HQ 恢复账")


static func _check_rumania_box(expect: Callable, data: Dictionary) -> void:
	expect.call(RumaniaAirBox.is_box({"kind": "off-map-air", "box": "rumania"}),
		"1.3：罗马尼亚盒 location 被识别")
	expect.call(not RumaniaAirBox.is_box({"kind": "off-map-air", "box": "east"}),
		"1.3：东缘离图盒不再混作罗马尼亚盒")
	var record := _record(data)
	var state: Dictionary = record.state.duplicate(true)
	state.cursor = {"first": "axis", "phasing": "axis", "phase": "aircraft-refit"}
	var bases: Array = CampaignAirRefit.bases(state, "axis", data)
	var has_rumania := false
	for entry: Dictionary in bases:
		if str(entry.get("key", "")) == "off-map-air:rumania":
			has_rumania = true
			expect.call(int(entry.get("capacity", 0)) == RumaniaAirBox.LIMIT,
				"1.3：罗马尼亚盒整备容量按 4 架")
	expect.call(has_rumania, "1.3：轴心整备基地包含罗马尼亚盒")
	var pieces: Array = state.opening.pieces.duplicate(true)
	pieces.append({"id": "test-rumania-plane", "kind": "aircraft", "side": "axis",
		"definition": "", "location": {"kind": "off-map-air", "box": "rumania"},
		"active": false, "stepsLost": 0, "reduced": false})
	state.opening["pieces"] = pieces
	var refit_entry := {}
	for entry: Dictionary in CampaignAirRefit.bases(state, "axis", data):
		if str(entry.get("key", "")) == "off-map-air:rumania":
			refit_entry = entry
	expect.call(CampaignAirRefit.pending(state, "axis", refit_entry).has("test-rumania-plane"),
		"1.3：盒内非 Active 飞机进入待整备")
	var refitted := CampaignAirRefit.apply(state, "axis",
		{"type": CampaignAirRefit.TYPE, "base": "off-map-air:rumania", "pieceId": "test-rumania-plane"},
		data)
	expect.call(refitted.ok, "1.3：驻罗马尼亚盒整备成功")
	state.cursor = {"first": "axis", "phasing": "axis", "phase": "setup"}
	state.setup = {"done": {}}
	state.airPool = [{"id": "test-place-plane", "definition": "test-aircraft", "side": "axis"}]
	var placement_bases: Array = CampaignAirPlacement.bases(state, "axis", data)
	var has_place_rumania := false
	for base: Dictionary in placement_bases:
		if str(base.get("kind", "")) == "off-map-air" and str(base.get("box", "")) == "rumania":
			has_place_rumania = true
	expect.call(has_place_rumania, "1.3：初设进驻可选罗马尼亚盒")
	var placed := CampaignAirPlacement.apply(state, "axis",
		{"type": CampaignAirPlacement.TYPE, "side": "axis", "pieceId": "test-place-plane",
			"base": {"kind": "off-map-air", "box": "rumania"}}, data)
	expect.call(placed.ok, "1.3：飞机可进驻罗马尼亚盒")
	var full_pieces: Array = []
	for index in RumaniaAirBox.LIMIT:
		full_pieces.append({"id": "p%d" % index, "kind": "aircraft", "side": "axis",
			"definition": "test-aircraft", "location": {"kind": "off-map-air", "box": "rumania"},
			"active": true, "stepsLost": 0, "reduced": false})
	state.opening["pieces"] = full_pieces
	var overflow := CampaignAirPlacement.apply(state, "axis",
		{"type": CampaignAirPlacement.TYPE, "side": "axis", "pieceId": "test-place-plane",
			"base": {"kind": "off-map-air", "box": "rumania"}}, data)
	expect.call(not overflow.ok, "1.3：罗马尼亚盒满 4 架后拒绝第 5 架进驻")


static func _check_rumania_box_sp(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	var state: Dictionary = record.state.duplicate(true)
	state.cursor = {"first": "axis", "phasing": "axis", "phase": "reinforcement"}
	state.reinforcement = {"stage": "ordinary", "window": {"segment": "supply",
		"supplyAward": {"status": "awaiting-placement", "pools": [{"kind": "axis-hq", "tokens": 8}],
			"grossTokens": 8, "tokensToPlace": 8}}}
	var plan: Array = CampaignSupplyPhase.plan(state, data, "axis")
	var hq: Dictionary = {}
	for entry: Dictionary in plan:
		if str(entry.get("pool", "")) == "axis-hq":
			hq = entry
	var box_site: Dictionary = {}
	var army_group := ""
	for site: Dictionary in hq.get("sites", []):
		if str(site.get("hex", "")) == "off-map-air:rumania":
			box_site = site
		if (site.get("kinds", []) as Array).has("army-group"):
			army_group = str(site.get("hex", ""))
	expect.call(not box_site.is_empty() and int(box_site.get("maxTokens", 0)) == 2,
		"2.1b：轴心补给表可在罗马尼亚空军盒各放至多 2T")
	var choices: Array = CampaignSupplyPhase.placement_choices(state, data, "axis")
	var has_box_choice := false
	for choice: Array in choices:
		for row: Dictionary in choice:
			if str(row.get("hex", "")) == "off-map-air:rumania" and int(row.get("tokens", 0)) in [1, 2]:
				has_box_choice = true
	expect.call(has_box_choice, "2.1b：补给落点选项包含罗马尼亚空军盒")
	if box_site.is_empty() or army_group == "":
		return
	var placements := [{"pool": "axis-hq", "hex": "off-map-air:rumania", "tokens": 2},
		{"pool": "axis-hq", "hex": army_group, "tokens": 6}]
	var placed: Dictionary = CampaignSupplyPhase.apply(state, "axis",
		{"type": "place-campaign-supply", "placements": placements}, data)
	expect.call(placed.ok, "2.1b：可提交罗马尼亚空军盒 2T + 集团军群 HQ 6T 的补给分配")
	if placed.ok:
		var dumps: Dictionary = placed.value.get("supplyDumps", {}).get("axis", {})
		expect.call(int(dumps.get("off-map-air:rumania", 0)) == 2,
			"2.1b：盒内补给记入轴心补给账")


static func _check_rail_conversion(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	var state: Dictionary = record.state.duplicate(true)
	state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	state.movementSegment = "movement"
	state.groundMovement = {"moved": [], "zocNegated": []}
	var unit_id := "campaign-setup:5"
	var unit: Dictionary = state.opening.units[unit_id]
	expect.call(CampaignRailConversion.is_repair_unit(unit), "13.3f-B：识别苏军铁路修理单位")
	unit["mode"] = "combat"
	unit.erase("reserve")
	unit["disorganized"] = false
	var profile: Dictionary = CampaignMovement.movement_profile(unit, data, false)
	CampaignRailConversion.convert_entered(state, "soviet", unit_id, ["D54.5"], profile, data)
	expect.call(str((state.get("railGauge", {}) as Dictionary).get("D53.5|D54.5", "")) == "broad"
		and str((state.get("railGauge", {}) as Dictionary).get("D54.5|D55.5", "")) == "broad",
		"13.3f-B：进入铁路格即整格换为宽轨")
	var progress: Dictionary = state.get("groundMovement", {})
	expect.call(int((progress.get("railConversions", {}) as Dictionary).get(unit_id, 0)) == 1,
		"13.3g-D：记录本阶段已换 1 格")
	var move_unit: Dictionary = state.opening.units[unit_id].duplicate(true)
	move_unit["mode"] = "move"
	var move_profile: Dictionary = CampaignMovement.movement_profile(move_unit, data, false)
	var move_state: Dictionary = state.duplicate(true)
	move_state.groundMovement = {"moved": [], "zocNegated": []}
	move_state.railGauge = {}
	CampaignRailConversion.convert_entered(move_state, "soviet", unit_id, ["D54.5"], move_profile, data)
	expect.call((move_state.get("railGauge", {}) as Dictionary).is_empty(),
		"13.3g-D：移动面单位不能换轨")
	# 13.3g-A：本阶段已换过的格不能接力再换。
	var relay: Dictionary = state.duplicate(true)
	relay.railGauge = {}
	relay.groundMovement = {"moved": [], "zocNegated": [],
		"railConvertedHexes": ["D54.5"], "railConversions": {}}
	CampaignRailConversion.convert_entered(relay, "soviet", unit_id, ["D54.5"], profile, data)
	expect.call((relay.get("railGauge", {}) as Dictionary).is_empty(),
		"13.3g-A：本阶段刚换过的格不能接力换轨")


static func _check_bridge_rows(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	record.revision = 3
	var selection := {"unitId": "campaign-setup:5", "unitIds": ["campaign-setup:5"],
		"hex": "D25.4", "bridgePending": {"offers": ["D24.4|D25.4"],
		"movers": [{"id": "campaign-setup:5"}], "path": ["D25.4"]}}
	var rows: Array = DnieperView._actions(record, data, selection, "soviet")
	expect.call(rows.size() == 2, "1.4a：炸桥待选窗口给炸毁/保留两行")
	if rows.size() == 2:
		var destroy_action: Dictionary = (rows[0].actions as Array)[0]
		var decline_action: Dictionary = (rows[1].actions as Array)[0]
		expect.call(str((destroy_action.get("bridgeDecisions", {}) as Dictionary).get("D24.4|D25.4", "")) == "destroy",
			"1.4a：第一行传 destroy 决策")
		expect.call(str((decline_action.get("bridgeDecisions", {}) as Dictionary).get("D24.4|D25.4", "")) == "decline",
			"1.4a：第二行传 decline 决策")


static func _check_view_rows(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	var state: Dictionary = record.state
	# 1.5 舟桥：把 1 支舟桥放到 D24.4（紧邻伏尔加级河）后应给架设渡口行。
	state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	state.movementSegment = "movement"
	var pontoon_id := "campaign-setup:24"
	var volga_state: Dictionary = state.duplicate(true)
	volga_state.opening.units = {pontoon_id: volga_state.opening.units[pontoon_id].duplicate(true)}
	volga_state.opening.units[pontoon_id]["hex"] = "D24.4"
	volga_state.opening.units[pontoon_id]["mode"] = "combat"
	volga_state.opening.units[pontoon_id].erase("reserve")
	volga_state.groundMovement = {"moved": [], "zocNegated": []}
	var volga_rows: Array = DnieperView._volga_rows(volga_state, data, "soviet", 1)
	var has_deploy := false
	for row: Dictionary in volga_rows:
		if str(row.get("label", "")).contains("架设渡口"):
			has_deploy = true
	expect.call(has_deploy, "1.5：舟桥紧邻伏尔加河时给出架设渡口行")
	# 1.4d 渡轮 SP：给渡口端有补给的场景出渡运行。
	var ferry_state: Dictionary = state.duplicate(true)
	ferry_state.weather = {"ground": "dry", "flight": "normal"}
	ferry_state.opening.units = {}
	ferry_state.hexControl = {}
	ferry_state.supplyDumps = {"soviet": {"D14.3": 12}, "axis": {}}
	ferry_state.groundMovement = {"moved": [], "zocNegated": []}
	var ferry_rows: Array = DnieperView._ferry_supply_rows(ferry_state, data, "soviet", 1)
	var has_ferry := false
	for row: Dictionary in ferry_rows:
		if str(row.get("label", "")).contains("渡运") and str(row.get("label", "")).contains("SP"):
			has_ferry = true
	expect.call(has_ferry, "1.4d：渡口端有 SP 时给出渡运行")
	# 3.3 姿态：守势计时已越过最短回合数（3.3e 原例：第 4 个增援阶段才进 Ready）且窗口为增援开始时给进攻姿态行。
	var posture_state: Dictionary = state.duplicate(true)
	posture_state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "reinforcement"}
	posture_state.reinforcement = {"stage": "ordinary",
		"window": {"segment": "scheduled", "settledOrders": []}}
	var fronts: Array = (posture_state.campaign.get("fronts", []) as Array).duplicate(true)
	for front: Dictionary in fronts:
		front["posture"] = "regrouping"
		front["turnsInPosture"] = 4
		front["minTurnsInPosture"] = 3
		front.erase("lockOffensiveUntilTurn")
		front.erase("alwaysOffensive")
	posture_state.campaign["fronts"] = fronts
	var posture_rows: Array = DnieperView._posture_rows(posture_state, data, "soviet", 1, "offensive")
	expect.call(not posture_rows.is_empty() and str(posture_rows[0].get("label", "")).contains("进攻姿态"),
		"3.3c：苏军增援阶段开始时给出方面军进攻姿态行")
	# 2.3c：AGS 装车行需要移动阶段开始时同格有 1 SP。
	var ags_id := "campaign-setup:745"
	var ags_state: Dictionary = state.duplicate(true)
	ags_state.cursor = {"first": "axis", "phasing": "axis", "phase": "movement"}
	ags_state.movementSegment = "movement"
	ags_state.opening.units = {ags_id: ags_state.opening.units[ags_id].duplicate(true)}
	ags_state.opening.units[ags_id]["mode"] = "combat"
	ags_state.opening.units[ags_id].erase("reserve")
	ags_state.campaign = {"agsSupplyStart": {ags_id: 4}}
	ags_state.supplyDumps = {"axis": {"A42.11": 4}, "soviet": {}}
	ags_state.groundMovement = {"moved": [], "zocNegated": []}
	var ags_rows: Array = DnieperMenu._ags_supply_rows(ags_state, data, "axis", "A42.11", {}, 1)
	var has_ags := false
	for row: Dictionary in ags_rows:
		if str(row.get("label", "")).contains("AGS 装车"):
			has_ags = true
	expect.call(has_ags, "2.3c：AGS HQ 同格有 1 SP 时给出装车行")
	# 2.2a / 2.2b 菜单入口可运行（不满足观察员/航程条件时为空数组即可）。
	var menu_state: Dictionary = state.duplicate(true)
	expect.call(DnieperMenu._hip_shoot_rows(menu_state, data, "soviet", "B42.6", 1) is Array,
		"2.2a：低空扫射菜单入口可运行")
	var luft_state: Dictionary = state.duplicate(true)
	luft_state.cursor = {"first": "axis", "phasing": "axis", "phase": "movement"}
	luft_state.movementSegment = "movement"
	var luft_rows: Array = DnieperMenu._luftflotte_rows(luft_state, data, "axis", "A58.1", 1)
	expect.call(not luft_rows.is_empty() and str(luft_rows[0].get("label", "")).contains("航空队空运补给"),
		"2.2b：航空队 HQ 在移动阶段给空运补给行")
	menu_state.cursor = {"first": "axis", "phasing": "axis", "phase": "movement"}
	menu_state.movementSegment = "movement"
	expect.call(DnieperMenu._ags_supply_rows(menu_state, data, "axis", "B42.6", {}, 1) is Array,
		"2.3c：AGS 补给菜单入口可运行")
	# 2.3a：轴心增援阶段右键 Kessel 格出移走行。
	var kessel_state: Dictionary = state.duplicate(true)
	kessel_state.cursor = {"first": "axis", "phasing": "axis", "phase": "reinforcement"}
	kessel_state.reinforcement = {"stage": "ordinary"}
	var kessel_rows: Array = DnieperMenu._kessel_rows(kessel_state, data, "axis", "B42.6", 1)
	var has_remove := false
	for row: Dictionary in kessel_rows:
		if str(row.get("label", "")).contains("移走 Kessel HQ"):
			has_remove = true
	expect.call(has_remove, "2.3a：右键 Kessel HQ 格给出移走菜单行")
	# 1.3 罗马尼亚盒整备行不依赖选中格。
	var refit_state: Dictionary = state.duplicate(true)
	refit_state.cursor = {"first": "axis", "phasing": "axis", "phase": "aircraft-refit"}
	var pieces: Array = refit_state.opening.pieces.duplicate(true)
	pieces.append({"id": "box-plane-row", "kind": "aircraft", "side": "axis",
		"definition": "", "location": {"kind": "off-map-air", "box": "rumania"},
		"active": false, "stepsLost": 0, "reduced": false})
	refit_state.opening["pieces"] = pieces
	var refit_rows: Array = DnieperView._air_refit_rows(refit_state, data, "axis", {}, 1)
	var has_box_row := false
	for row: Dictionary in refit_rows:
		if str(row.get("label", "")).contains("罗马尼亚空军盒"):
			has_box_row = true
	expect.call(has_box_row, "1.3：整备行在未选格时也列出罗马尼亚盒")
	var ferry_used := 0.0
	expect.call(CampaignKhersonFerry.RE_LIMIT == 3 and ferry_used == 0.0,
		"1.4d：渡轮额度基线常量一致")