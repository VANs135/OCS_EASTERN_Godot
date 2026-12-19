extends RefCounted

## 剧本 01 初设预备与反应释放：OCS 5.7 / 5.7b / 7.0a；TTW 剧本 1 预备标记 8/10。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignSetup := preload("res://works/third-winter/rules/campaign_setup.gd")
const Reserve := preload("res://works/third-winter/rules/campaign_reserve.gd")
const CampaignReaction := preload("res://works/third-winter/rules/campaign_reaction.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 预备数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var limits: Dictionary = data.view.get("scenario", {}).get("reserveMarkers", {})
	expect.call(int(limits.get("axis", 0)) == 8 and int(limits.get("soviet", 0)) == 10,
		"剧本 1 预备标记上限 轴心 8 / 苏军 10")
	_check_setup(ctx, data)
	_check_setup_modes(ctx, data)
	_check_reaction(ctx, data)
	_check_split_pool(ctx, data)


static func _check_setup(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var created := Campaign.create_record(data.opening, 7.0, data)
	expect.call(created.ok, created.get("errorMessage", "01 战役记录可开"))
	if not created.ok:
		return
	var record: Dictionary = created.value
	expect.call(str(record.state.cursor.phase) == "setup", "开局停在初设阶段")
	var view := DnieperView.project(record, {}, data, "soviet")
	expect.call(str(view.get("phase", "")) == "初设", "初设显示初设")
	expect.call(_has_action(view, "complete-campaign-setup"), "初设给结束入口")
	expect.call((view.get("roster", []) as Array).size() > 0, "初设名册给出双方地面算子")
	var setup_info: Dictionary = view.get("setupInfo", {}) if view.get("setupInfo") is Dictionary else {}
	expect.call(str(setup_info.get("side", "")) == "soviet", "01 初设 UI 投射当前布设方")
	expect.call(int(setup_info.get("pending", {}).get("air", -1)) == 68, "01 苏军 68 架待落位自由初设飞机")
	expect.call(not (setup_info.get("usableHexBases", []) as Array).is_empty(), "01 初设投射可用空军基地格")
	var axis_view := DnieperView.project(record, {}, data, "axis")
	var axis_setup: Dictionary = axis_view.get("setupInfo", {}) if axis_view.get("setupInfo") is Dictionary else {}
	expect.call(str(axis_setup.get("side", "")) == "axis", "01 轴心初设 UI 投射本方为布设方")

	var eligible := _eligible(data, "soviet")
	expect.call(eligible.size() >= 11, "苏军至少有 11 枚可放置预备的算子")
	if eligible.size() >= 11:
		var marked_ids := []
		var marked_hexes := {}
		for unit_id: String in eligible:
			if marked_hexes.size() >= 10:
				break
			var hex := str(data.opening.units[unit_id].get("hex", ""))
			if marked_hexes.has(hex):
				continue
			var outcome := _submit(record, data, {"type": "set-campaign-mode",
				"unitId": unit_id, "mode": "reserve"})
			if outcome.ok:
				record = outcome.value.record
				marked_ids.append(unit_id)
				marked_hexes[hex] = true
		expect.call(marked_ids.size() == 10, "苏军放满 10 个预备标记")
		expect.call(CampaignSetup.reserve_hexes(record.state.opening.units, "soviet").size() == 10,
			"苏军盘面共 10 个预备标记")
		var overflow_id := ""
		for unit_id: String in eligible:
			if marked_hexes.has(str(data.opening.units[unit_id].get("hex", ""))):
				continue
			if CampaignSetup.reserve_check(record.state, "soviet", unit_id, data).get("ok", false):
				overflow_id = unit_id
				break
		var overflow := _submit(record, data, {"type": "set-campaign-mode",
			"unitId": overflow_id, "mode": "reserve"})
		expect.call(not overflow.ok and overflow.errorCode == "campaign_setup_reserve_limit",
			"第 11 个预备标记被上限拒绝")
		var marked_id := str(marked_ids[0])
		expect.call(not CampaignSetup.mode_options(record.state, data, "soviet", marked_id).any(
			func(option: Dictionary) -> bool: return str(option.get("mode", "")) == "reserve"),
			"已在预备的算子不再列初设设为预备")
		var cleared := _submit(record, data, {"type": "set-campaign-mode",
			"unitId": marked_id, "mode": "combat"})
		expect.call(cleared.ok, cleared.get("errorMessage", "初设可改回战斗模式"))
		if cleared.ok:
			record = cleared.value.record
		expect.call(not record.state.opening.units[marked_id].has("reserve")
			and str(record.state.opening.units[marked_id].get("mode", "")) == "combat",
			"改回战斗模式移除预备标记")

	var axis_done := _submit(record, data, {"type": "complete-campaign-setup", "side": "axis"})
	expect.call(axis_done.ok and str(axis_done.value.record.state.cursor.phase) == "setup",
		"只有轴心完成初设时仍停在初设")
	if axis_done.ok:
		record = axis_done.value.record
	var soviet_done := _submit(record, data, {"type": "complete-campaign-setup", "side": "soviet"})
	expect.call(soviet_done.ok, soviet_done.get("errorMessage", "苏军完成初设"))
	if soviet_done.ok:
		record = soviet_done.value.record
		expect.call(str(record.state.cursor.phase) == "pre-turn"
			and str(record.state.cursor.segment) == "weather", "双方初设完成后进入天气")


static func _check_setup_modes(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var record: Dictionary = Campaign.create_record(data.opening, 7.0, data).value
	var soviet := _eligible(data, "soviet")
	expect.call(not soviet.is_empty(), "初设模式测试找得到苏军地面算子")
	if soviet.is_empty():
		return
	var unit_id := str(soviet[0])
	var moved := _submit(record, data, {"type": "set-campaign-mode", "unitId": unit_id, "mode": "move"})
	expect.call(moved.ok and str(moved.value.record.state.opening.units[unit_id].mode) == "move",
		"初设可设为移动模式（IV-B）")
	if moved.ok:
		record = moved.value.record
	var reserved := _submit(record, data, {"type": "set-campaign-mode", "unitId": unit_id, "mode": "reserve"})
	expect.call(reserved.ok, reserved.get("errorMessage", "初设移动面可进入预备"))
	if reserved.ok:
		record = reserved.value.record
		var unit: Dictionary = record.state.opening.units[unit_id]
		expect.call(bool(unit.get("reserve", false)) and str(unit.get("mode", "")) == "move",
			"预备保持当前朝向（移动面）")
	var back := _submit(record, data, {"type": "set-campaign-mode", "unitId": unit_id, "mode": "combat"})
	expect.call(back.ok, back.get("errorMessage", "初设可改回战斗面"))
	if back.ok:
		record = back.value.record
		expect.call(not record.state.opening.units[unit_id].has("reserve")
			and str(record.state.opening.units[unit_id].get("mode", "")) == "combat", "战斗模式移除预备")
	var probe: Dictionary = record.state.duplicate(true)
	var neighbors: Dictionary = data.view.mapGraph.neighbors
	var home := ""
	var beside := ""
	for raw_hex: String in neighbors:
		var list: Array = neighbors[raw_hex]
		if not list.is_empty():
			home = str(list[0])
			beside = raw_hex
			break
	var axis := _eligible(data, "axis")
	if home != "" and not axis.is_empty():
		probe.opening.units[unit_id]["hex"] = home
		probe.opening.units[axis[0]]["hex"] = beside
		probe.opening.units[axis[0]].erase("reserve")
		probe.opening.units[axis[0]]["mode"] = "combat"
		probe.opening.units[unit_id].erase("reserve")
		probe.opening.units[unit_id]["mode"] = "combat"
		var reserve_blocked := CampaignSetup.setup_mode_check(probe, "soviet", unit_id, "reserve", data)
		var strat_blocked := CampaignSetup.setup_mode_check(probe, "soviet", unit_id, "strat", data)
		expect.call(not reserve_blocked.ok and str(reserve_blocked.errorCode) == "campaign_setup_contact",
			"相邻敌方攻击能力单位不能初设进入预备（IV-B）")
		expect.call(not strat_blocked.ok and str(strat_blocked.errorCode) == "campaign_setup_contact",
			"相邻敌方攻击能力单位不能初设进入战略（IV-B）")
		expect.call(CampaignSetup.setup_mode_check(probe, "soviet", unit_id, "move", data).ok,
			"相邻敌方仍可初设设为移动")
		probe.opening.units[axis[0]]["reserve"] = true
		expect.call(CampaignSetup.setup_mode_check(probe, "soviet", unit_id, "reserve", data).ok,
			"4.4：敌方处于预备后不再算攻击能力单位")
		probe.opening.units[axis[0]].erase("reserve")
		probe.opening.units[axis[0]]["mode"] = "strat"
		expect.call(CampaignSetup.setup_mode_check(probe, "soviet", unit_id, "strat", data).ok,
			"4.4：敌方处于战略后不再算攻击能力单位")


static func _check_reaction(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var created := Campaign.create_record(data.opening, 7.0, data)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "reaction"}
	record.state.lateTurnSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	var pick := _find_move(record.state, data, "axis")
	expect.call(not pick.is_empty(), "反应阶段找到轴心地面算子与相邻格")
	if pick.is_empty():
		return
	var blocked := CampaignMovement.check(record.state, "axis", str(pick.unitId), [str(pick.hex)], data, true)
	expect.call(blocked.ok == false and blocked.errorCode == "movement_reserve_release",
		"未释放的轴心单位不能移动（7.0a）")
	record.state.opening.units[pick.unitId]["reserve"] = true
	var soviet_release := _submit(record, data, {"type": "release-campaign-reserve",
		"unitId": str(pick.unitId)})
	expect.call(not soviet_release.ok and soviet_release.errorCode == "campaign_release_wrong_side",
		"阶段玩家不能释放对手预备")
	var released := Campaign.submit(record, "axis", {"id": "release-axis",
		"expectedRevision": int(record.revision),
		"action": {"type": "release-campaign-reserve", "unitId": str(pick.unitId)}}, data)
	expect.call(released.ok, released.get("errorMessage", "轴心可释放本方预备"))
	if not released.ok:
		return
	record = released.value.record
	var unit: Dictionary = record.state.opening.units[pick.unitId]
	expect.call(not unit.has("reserve") and unit.get("released") == true, "释放移除预备并置 released")
	var allowed := CampaignMovement.check(record.state, "axis", str(pick.unitId), [str(pick.hex)], data, true)
	expect.call(allowed.ok, "已释放预备可在反应阶段移动（%s）" % str(allowed.get("errorCode", "")))
	var half := CampaignMovement.movement_profile(unit, data, true)
	var full := CampaignMovement.movement_profile(unit, data, false)
	expect.call(absf(float(half.allowance) * 2.0 - float(full.allowance)) < 0.001,
		"反应阶段已释放预备按半 MA")
	var quarter := CampaignMovement.movement_profile({"reserve": true}, data, false)
	expect.call(quarter.allowance <= full.allowance * 0.25 + 0.001, "预备在移动阶段按 1/4 MA")
	var shooting := Campaign.submit(record, "axis", {"id": "close-reaction-shooting",
		"expectedRevision": int(record.revision),
		"action": {"type": "complete-campaign-late-segment", "segment": "shooting"}}, data)
	expect.call(shooting.ok, shooting.get("errorMessage", "反应阶段可进入射击段"))
	if shooting.ok:
		record = shooting.value.record
	var closed := Campaign.submit(record, "axis", {"id": "close-reaction",
		"expectedRevision": int(record.revision), "action": {"type": "complete-campaign-reaction"}}, data)
	expect.call(closed.ok, closed.get("errorMessage", "反应阶段可收口"))
	if closed.ok:
		expect.call(not closed.value.record.state.opening.units[pick.unitId].has("released"),
			"反应收口清除 released 时点标记")


static func _eligible(data: Dictionary, side: String) -> Array:
	var units: Dictionary = data.opening.units
	var ids := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) == side and unit.get("combat") == true \
				and str(unit.get("kind", "")) in ["land", "hq"] and str(unit.get("hex", "")) != "":
			ids.append(id)
	ids.sort()
	return ids


static func _check_split_pool(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var record: Dictionary = Campaign.create_record(data.opening, 7.0, data).value
	record.state.cursor = {"phase": "reaction", "phasing": "axis", "first": "axis"}
	record.state.lateTurnSegment = "movement"
	var candidate := _find_move(record.state, data, "soviet")
	expect.call(not candidate.is_empty(), "找到预备最小移动的相邻格")
	if candidate.is_empty():
		return
	var template: Dictionary = record.state.opening.units[candidate.unitId]
	var units := {}
	for index in range(5):
		units["reserve-test:%d" % index] = template.duplicate(true)
	record.state.opening.units = units
	record.state.cursor = {"phase": "movement", "phasing": "soviet", "first": "soviet"}
	record.state.movementSegment = "movement"
	var capped := data.duplicate()
	capped["view"] = data.view.duplicate()
	capped.view["scenario"] = data.view.scenario.duplicate()
	capped.view.scenario["reserveMarkers"] = {"soviet": 1}
	for index in range(3):
		var marked := _submit(record, capped, {"type": "set-campaign-mode",
			"unitId": "reserve-test:%d" % index, "mode": "reserve", "orientation": "combat"})
		expect.call(marked.ok, marked.get("errorMessage", "同格追加预备不占用新额度"))
		if not marked.ok:
			return
		record = marked.value.record
	expect.call(Reserve.hexes(record.state.opening.units, "soviet").size() == 1,
		"同格五枚中只有三枚预备，三枚共用一标记")
	var move := {"type": "move-campaign-ground", "unitId": "reserve-test:0", "path": [candidate.hex]}
	var blocked := _submit(record, capped, move)
	expect.call(not blocked.ok and blocked.errorCode == "movement_reserve_limit"
		and str(record.state.opening.units["reserve-test:0"].hex) == str(template.hex),
		"额满时拆堆拒绝，盘面原地")
	capped.view.scenario.reserveMarkers.soviet = 2
	var moved := _submit(record, capped, move)
	expect.call(moved.ok, moved.get("errorMessage", "有额度时可以按最小移动拆开"))
	if not moved.ok:
		return
	record = moved.value.record
	expect.call(Reserve.hexes(record.state.opening.units, "soviet").size() == 2,
		"拆开为两个预备格，占两枚")
	record.state.cursor = {"phase": "reaction", "phasing": "axis", "first": "axis"}
	record.state.lateTurnSegment = "movement"
	for entry: Array in [[1, 2], [2, 1], [0, 0]]:
		var released := _submit(record, capped, {"type": "release-campaign-reserve",
			"unitId": "reserve-test:%d" % entry[0]})
		expect.call(released.ok, released.get("errorMessage", "反应逐枚释放预备"))
		if not released.ok:
			return
		record = released.value.record
		expect.call(Reserve.hexes(record.state.opening.units, "soviet").size() == entry[1],
			"局部释放保留该格标记，仅在最后一枚释放后归还")


static func _find_move(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var neighbors: Dictionary = data.view.get("mapGraph", {}).get("neighbors", {})
	var units: Dictionary = state.opening.units
	var ids := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) == side and str(unit.get("hex", "")) != "" \
				and unit.get("combat") == true and str(unit.get("kind", "")) in ["land", "hq"]:
			ids.append(id)
	ids.sort()
	for id: String in ids:
		var unit: Dictionary = units[id]
		for raw: Variant in neighbors.get(str(unit.hex), []):
			var hex := str(raw)
			var probe: Dictionary = state.duplicate(true)
			probe.opening.units[id]["released"] = true
			if CampaignMovement.check(probe, side, id, [hex], data, true).ok:
				return {"unitId": id, "hex": hex}
	return {}


static func _submit(record: Dictionary, data: Dictionary, action: Dictionary) -> Dictionary:
	return Campaign.submit(record, "soviet", {"id": "reserve-%d" % int(record.revision),
		"expectedRevision": int(record.revision), "action": action}, data)


static func _has_action(view: Dictionary, kind: String) -> bool:
	for row: Dictionary in view.get("actions", []):
		for action: Dictionary in row.get("actions", []):
			if str(action.get("type", "")) == kind:
				return true
	return false
