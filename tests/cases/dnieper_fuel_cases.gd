extends RefCounted

## 剧本 01 单独单位燃料补给：1T 只从具象补给站支付，付后机械化单位可移动。
## 边缘补给源是抽象 trace 源，不能当油款；直接拖取须满足 12.3a/12.3c。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignFuel := preload("res://works/third-winter/rules/campaign_fuel.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const TRACK := "campaign-setup:8"
const EDGE_UNIT := "campaign-setup:10"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 燃料补给数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _record(data)
	var sources := CampaignFuel.sources(record.state, data, "soviet", TRACK)
	expect.call(_source_has(sources, "dump:D53.25"), "名册含 D53.25 具象补给站")
	expect.call(not _source_has(sources, "edge:B16.35"), "抽象边缘源不作为油款来源")
	expect.call(not _source_has(sources, "dump:B13.17"), "5 MP 直接拖取范围外的补给站不列入")

	var paid: Dictionary = Campaign.submit(record, "soviet",
		{"id": "fuel-dump", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": TRACK, "sourceKey": "dump:D53.25"}}, data)
	expect.call(paid.ok, paid.get("errorMessage", "具象补给站可付油"))
	if not paid.ok:
		return
	record = paid.value.record
	expect.call(record.state.opening.units[TRACK].fueled == true, "付油后标记 fueled")
	expect.call(int(record.state.supplyDumps.soviet["D53.25"]) == 3, "补给站扣 1T")
	expect.call(int(record.state.opening.dumps["supply:soviet:D53.25"].tokens) == 3, "地图投影同步扣 1T")
	var moved := CampaignMovement.check(record.state, "soviet", TRACK, ["D54.24"], data)
	expect.call(moved.ok, moved.get("message", "付油后履带单位可移动"))

	var again: Dictionary = Campaign.submit(record, "soviet",
		{"id": "fuel-again", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": TRACK, "sourceKey": "dump:D53.25"}}, data)
	expect.call(not again.ok and again.errorCode == "fuel_not_needed", "已付油单位不能重复付油")
	var leg: Dictionary = Campaign.submit(record, "soviet",
		{"id": "fuel-leg", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": "campaign-setup:1", "sourceKey": "dump:D53.25"}}, data)
	expect.call(not leg.ok and leg.errorCode == "fuel_not_needed", "步行单位不需要付油")
	var bad: Dictionary = Campaign.submit(record, "soviet",
		{"id": "fuel-bad", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": EDGE_UNIT, "sourceKey": "dump:X99.99"}}, data)
	expect.call(not bad.ok and bad.errorCode == "fuel_source", "不存在的补给站被拒")
	expect.call(record.state.opening.units[EDGE_UNIT].fueled == false, "失败付油不改盘")

	var before_dump := int(record.state.supplyDumps.soviet["D53.25"])
	var edge: Dictionary = Campaign.submit(record, "soviet",
		{"id": "fuel-edge", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": EDGE_UNIT, "sourceKey": "edge:B16.35"}}, data)
	expect.call(not edge.ok and edge.errorCode == "fuel_source", "抽象边缘源不能付油")
	expect.call(record.state.opening.units[EDGE_UNIT].fueled == false, "边缘源拒绝后不加油")
	expect.call(int(record.state.supplyDumps.soviet["D53.25"]) == before_dump,
		"边缘源拒绝后不动具象堆")

	var far: Dictionary = Campaign.submit(record, "soviet",
		{"id": "fuel-far", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": EDGE_UNIT, "sourceKey": "dump:B13.17"}}, data)
	expect.call(not far.ok and far.errorCode == "fuel_source", "5 MP 直接拖取范围外的补给站被拒")
	expect.call(record.state.opening.units[EDGE_UNIT].fueled == false, "远站拒绝后不加油")

	# OCS 12.5a：燃料按当前面判。21 高炮师战斗面是步行（免油），翻到轮式移动面才付。
	var aa := "campaign-setup:13"
	var aa_unit: Dictionary = record.state.opening.units.get(aa, {})
	expect.call(not aa_unit.is_empty(), "找到两面机动不同的 21 高炮师")
	if not aa_unit.is_empty():
		var combat_profile: Dictionary = CampaignMovement.movement_profile(aa_unit, data)
		expect.call(str(combat_profile.get("mobility", "")) == "leg", "21 高炮师战斗面按步行 MP 结算")
		var no_fuel: Dictionary = Campaign.submit(record, "soviet",
			{"id": "fuel-aa-combat", "expectedRevision": record.revision,
				"action": {"type": "fuel-campaign-unit", "unitId": aa, "sourceKey": "dump:D53.25"}}, data)
		expect.call(not no_fuel.ok and no_fuel.errorCode == "fuel_not_needed",
			"战斗面步行时不收燃料补给")
		var flipped: Dictionary = Campaign.submit(record, "soviet",
			{"id": "aa-to-move", "expectedRevision": record.revision,
				"action": {"type": "set-campaign-mode", "unitId": aa, "mode": "move"}}, data)
		expect.call(flipped.ok, flipped.get("errorMessage", "21 高炮师可翻到移动面"))
		if flipped.ok:
			record = flipped.value.record
			var move_profile: Dictionary = CampaignMovement.movement_profile(
				record.state.opening.units[aa], data)
			expect.call(str(move_profile.get("mobility", "")) == "wheel", "翻面后按轮式 MP 结算")
			var paid_aa: Dictionary = Campaign.submit(record, "soviet",
				{"id": "fuel-aa-move", "expectedRevision": record.revision,
					"action": {"type": "fuel-campaign-unit", "unitId": aa, "sourceKey": "dump:D53.25"}}, data)
			expect.call(paid_aa.ok, paid_aa.get("errorMessage", "轮式移动面要燃料补给"))

	# OCS 12.5a/12.5c-C：哪个阶段耗油就在哪个阶段付费——反应与进击移动段都要能付，
	# 而且单独单位油只在该阶段有效，移动阶段的付款不能带进进击阶段。
	var react := _record(data)
	react.state.cursor = {"first": "soviet", "phasing": "axis", "phase": "reaction"}
	react.state.erase("movementSegment")
	react.state.lateTurnSegment = "movement"
	var wrong_side: Dictionary = Campaign.submit(react, "axis",
		{"id": "fuel-reaction-axis", "expectedRevision": react.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": TRACK, "sourceKey": "dump:D53.25"}}, data)
	expect.call(not wrong_side.ok, "反应阶段只有反应方付油")
	var react_paid: Dictionary = Campaign.submit(react, "soviet",
		{"id": "fuel-reaction", "expectedRevision": react.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": TRACK, "sourceKey": "dump:D53.25"}}, data)
	expect.call(react_paid.ok, react_paid.get("errorMessage", "反应阶段可支付单独单位燃料补给"))
	if react_paid.ok:
		var react_record: Dictionary = react_paid.value.record
		expect.call(str(react_record.state.opening.units[TRACK].get("fueledPhase", "")).contains("reaction"),
			"反应阶段的油带反应阶段戳")
		var react_move_state: Dictionary = react_record.state.duplicate(true)
		# 反应阶段只有 released 单位能动（OCS 5.7）；这里补标记，只验付油后的移动放行。
		react_move_state.opening.units[TRACK]["released"] = true
		var react_move := CampaignMovement.check(react_move_state, "soviet", TRACK, ["D54.24"], data, true)
		expect.call(react_move.ok, react_move.get("message", "反应阶段付油后可移动"))
		var react_again: Dictionary = Campaign.submit(react_record, "soviet",
			{"id": "fuel-reaction-again", "expectedRevision": react_record.revision,
				"action": {"type": "fuel-campaign-unit", "unitId": TRACK, "sourceKey": "dump:D53.25"}}, data)
		expect.call(not react_again.ok and react_again.errorCode == "fuel_not_needed",
			"同一反应阶段不能重复付油")

	var explo := _record(data)
	var explo_paid: Dictionary = Campaign.submit(explo, "soviet",
		{"id": "fuel-explo", "expectedRevision": explo.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": TRACK, "sourceKey": "dump:D53.25"}}, data)
	expect.call(explo_paid.ok, explo_paid.get("errorMessage", "移动阶段付油成功（进击对照前置）"))
	if explo_paid.ok:
		var explo_record: Dictionary = explo_paid.value.record
		var explo_state: Dictionary = explo_record.state.duplicate(true)
		explo_state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "exploitation"}
		explo_state.erase("movementSegment")
		explo_state.lateTurnSegment = "movement"
		var refresh: Dictionary = CampaignFuel.apply(explo_state, "soviet",
			{"type": "fuel-campaign-unit", "unitId": TRACK, "sourceKey": "dump:D53.25"}, data)
		expect.call(refresh.ok, refresh.get("errorMessage", "进击移动段要按本阶段重新付油"))

	var view := DnieperView.project(record, {"unitId": TRACK}, data, "soviet")
	var fuel_rows := 0
	var has_close := false
	for row: Dictionary in view.get("actions", []):
		var kind := str((row.get("actions", []) as Array)[0].get("type", "")) \
			if not (row.get("actions", []) as Array).is_empty() else ""
		if kind == "fuel-campaign-unit":
			fuel_rows += 1
		if kind == "complete-campaign-ground-movement":
			has_close = true
	expect.call(fuel_rows == 0, "已付油单位的侧栏不再列油源")
	expect.call(has_close, "移动段保留结束移动入口")
	var fresh := DnieperView.project(_record(data), {"unitId": EDGE_UNIT}, data, "soviet")
	var fresh_fuel := 0
	for row: Dictionary in fresh.get("actions", []):
		if not (row.get("actions", []) as Array).is_empty() \
				and str(row.actions[0].type) == "fuel-campaign-unit":
			fresh_fuel += 1
	expect.call(fresh_fuel > 0, "未付油单位的侧栏列出油源")

	var session_record := _record(data)
	var started := LocalSession.open(data, 9.0)
	expect.call(started.ok, "01 燃料补给会话可开局")
	if started.ok:
		var session: RefCounted = started.value
		session._record = session_record
		session._shown = session.project("soviet")
		var picked: Dictionary = session.dispatch({"kind": "select-unit", "unitId": TRACK})
		expect.call(picked.ok, "会话选中履带单位")
		var first_fuel := ""
		for row: Dictionary in session._shown.get("actions", []):
			if not (row.get("actions", []) as Array).is_empty() \
					and str(row.actions[0].get("type", "")) == "fuel-campaign-unit":
				first_fuel = str(row.key)
				break
		expect.call(not first_fuel.is_empty(), "侧栏给出可点燃料补给行")
		if not first_fuel.is_empty():
			var fired: Dictionary = session.dispatch({"kind": "apply", "key": first_fuel})
			expect.call(fired.ok, fired.get("errorMessage", "侧栏燃料补给可提交"))
			expect.call(session.state().opening.units[TRACK].fueled == true, "会话提交后单位已加油")


static func _record(data: Dictionary) -> Dictionary:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _source_has(sources: Array, key: String) -> bool:
	for row: Dictionary in sources:
		if str(row.get("key", "")) == key:
			return true
	return false
