extends RefCounted

## RVGK 盒的界面入口（TTW 3.5d）：苏军移动段开始给"从盒中放出"，交给会话层能整单结算；
## 3.5d A 由轴心战斗单位移动触发，整盒自动落到标记 3 格内。
## 用 01 的真实数据包与真实定义。01 的 RVGK-1 现在装着原文的 29 枚，
## 本用例只测入口形状，所以先把该盒清空，再按五类各放“需求 +1”个构造盒内容。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignRvgk := preload("res://works/third-winter/rules/campaign_rvgk.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const BOX := "RVGK-1"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record: Dictionary = Campaign.create_record(data.opening, 9.0, data).value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	_fill_box(record.state, data)
	# 3.5d B 的独立单位要随坦克集团军 HQ 出盒，因此盒里得有第二个 HQ 才腾得出余量。
	var definitions: Dictionary = data.view.get("catalog", {}).get("definitions", {})
	var hq_def := _definition_for(definitions, CampaignRvgk.TANK_ARMY_HQ)
	var ind_def := _independent_definition(definitions)
	expect.call(hq_def != "" and ind_def != "", "01 有坦克集团军 HQ 与独立单位定义")
	record.state.opening.units["h2"] = {"side": "soviet", "definition": hq_def, "hex": "",
		"rvgkBox": BOX, "rvgkTurn": 0, "currentRe": 1, "stepsLost": 0}
	record.state.opening.units["x1"] = {"side": "soviet", "definition": ind_def, "hex": "",
		"rvgkBox": BOX, "rvgkTurn": 0, "currentRe": 2, "stepsLost": 0}
	var filled := CampaignRvgk.box_units(record.state, BOX).size()
	expect.call(filled >= 13, "盒内已备好五类单位（%d 个）" % filled)
	var marker := CampaignRvgk.marker_hex(record.state, data, BOX)
	expect.call(marker != "", "01 的 RVGK-1 标记格可读（%s）" % marker)

	var view := DnieperView.project(record, {}, data, "soviet")
	expect.call(not bool(view.get("rvgkBoxes", {}).get("hidden", true)), "苏军视图不隐藏盒内容")
	expect.call(not (view.get("rvgkBoxes", {}).get("boxes", {}).get(BOX, {}).get("point", {}) as Dictionary)
		.is_empty(), "盒标记带盘面坐标")
	var axis_view := DnieperView.project(record, {}, data, "axis")
	expect.call(bool(axis_view.get("rvgkBoxes", {}).get("hidden", false)), "轴心视图隐藏盒内容")
	expect.call(not (axis_view.get("rvgkBoxes", {}).get("boxes", {}).get("RVGK-1", {}) as Dictionary)
		.has("ready"), "轴心视图拿不到盒内清单")
	expect.call(_marker_rows(axis_view).is_empty(), "轴心视图没有标记铁路移动入口")
	expect.call(_marker_on_broad(data, marker), "RVGK-1 标记格 %s 在苏军宽轨网内" % marker)
	# 3.5a 只认城市可卸车点：D60.19 所在 D 图横线 16 格内无城市，开局自然给 0 条行；
	# 一旦标记落到带城市的宽轨格（改轨或推进后），下面的提交分支就会走通。
	var marker_rows := _marker_rows(view)
	if not marker_rows.is_empty():
		var moved_marker: Dictionary = Campaign.submit(record, "soviet",
			{"id": "rvgk-marker", "expectedRevision": int(record.revision),
				"action": marker_rows[0].actions[0]}, data)
		expect.call(moved_marker.ok, moved_marker.get("errorMessage", "标记铁路移动提交成功"))
		if moved_marker.ok:
			var marker_state: Dictionary = moved_marker.value.record.state
			var box_key := str(marker_rows[0].actions[0].get("boxId", "")).to_lower()
			expect.call(str(marker_state.opening.rvgkMarkers[box_key]) \
				== str(marker_rows[0].actions[0].path[-1]), "标记落到所选终点")
			expect.call(float(marker_state.get("railTransport", {}).get("used", 0.0)) >= 5.0,
				"标记移动按 5 RE 扣运力")
	var ind := _row_by_label(view, "随坦克集团军 HQ")
	expect.call(not ind.is_empty(), "盒内独立单位给随 HQ 出盒行")
	var current_turn := int(record.state.get("turn", 1))
	var same_unit := record.duplicate(true)
	same_unit.state.opening.units["x1"]["rvgkTurn"] = current_turn
	expect.call(_independent_row_for_box(DnieperView.project(same_unit, {}, data, "soviet"), BOX).is_empty(),
		"本回合进盒的独立单位不给出盒入口")
	var same_hq := record.duplicate(true)
	for same_id: Variant in same_hq.state.opening.units:
		var same_counter: Variant = same_hq.state.opening.units[same_id]
		if not same_counter is Dictionary or str((same_counter as Dictionary).get("rvgkBox", "")) != BOX:
			continue
		var same_def: Dictionary = definitions.get(str((same_counter as Dictionary).get("definition", "")), {})
		if CampaignRvgk.unit_class(same_def) == CampaignRvgk.TANK_ARMY_HQ:
			(same_counter as Dictionary)["rvgkTurn"] = current_turn
	expect.call(_independent_row_for_box(DnieperView.project(same_hq, {}, data, "soviet"), BOX).is_empty(),
		"本回合进盒的坦克集团军 HQ 不给出盒入口")
	if not ind.is_empty():
		var sent: Dictionary = Campaign.submit(record, "soviet",
			{"id": "rvgk-independent", "expectedRevision": int(record.revision),
				"action": ind.actions[0]}, data)
		expect.call(sent.ok, sent.get("errorMessage", "独立单位随 HQ 放出成功"))
		if sent.ok:
			expect.call(not (sent.value.record.state.opening.units["x1"] as Dictionary).has("rvgkBox"),
				"独立单位离开盒")
	var row := _rvgk_row(view, BOX)
	expect.call(not row.is_empty(), "苏军移动段开始给 RVGK 盒的放出行")
	if row.is_empty():
		return
	expect.call(str(row.get("label", "")).contains("3.5d"), "放出行标条款号")
	var placements: Array = row.actions[0].get("placements", [])
	expect.call(placements.size() >= 5, "方案按每类余量给出（%d 个）" % placements.size())

	var submitted: Dictionary = Campaign.submit(record, "soviet",
		{"id": "rvgk-release", "expectedRevision": int(record.revision),
			"action": row.actions[0]}, data)
	expect.call(submitted.ok, submitted.get("errorMessage", "放出提交成功"))
	if not submitted.ok:
		return
	var after: Dictionary = submitted.value.record
	expect.call(CampaignRvgk.box_units(after.state, BOX).size() == filled - placements.size(),
		"放出后盒内减少相应数量")
	var again := _rvgk_row(DnieperView.project(after, {}, data, "soviet"), BOX)
	expect.call(again.is_empty(), "余量用尽后入口消失")

	# 3.5d B 只在本阶段尚未移动时允许。
	var moved: Dictionary = record.state.duplicate(true)
	moved["groundMovement"] = {"moved": ["campaign-setup:1"]}
	expect.call(CampaignMovement.apply(moved, "soviet", row.actions[0], data).errorCode \
		== "campaign_rvgk_not_at_start", "已开始移动后不再允许放出")
	expect.call(CampaignMovement.apply(record.state, "axis", row.actions[0], data).errorCode \
		== "campaign_rvgk_phase", "非苏军不能放出 RVGK 盒")

	# 3.5d A：轴心战斗单位走到标记附近，整盒自动放出，不受最低量限制。
	var before := CampaignRvgk.box_units(record.state, BOX).size()
	expect.call(before >= 13, "强制放出前盒内已备好单位")
	var released := CampaignRvgk.auto_release(record.state, data, marker, true, "soviet")
	expect.call(CampaignRvgk.box_units(released, BOX).is_empty(), "3.5d A 触发后盒清空")
	expect.call(before > 0, "触发前盒内确实有单位")
	expect.call(CampaignRvgk.box_units(record.state, BOX).size() == before, "强制放出不改原状态")


## 在盒里按 3.5b 五类各放"需求 +1"个，这样 release_plan 每类正好有 1 个余量。
static func _fill_box(state: Dictionary, data: Dictionary) -> int:
	var definitions: Dictionary = data.view.get("catalog", {}).get("definitions", {})
	# 清掉 01 原文自带的盒内容，改用下面构造的五类单位，入口形状才可控。
	for unit_id: String in state.opening.units.keys():
		if str((state.opening.units[unit_id] as Dictionary).get("rvgkBox", "")) == BOX:
			state.opening.units.erase(unit_id)
	var pools := {"tank-mech-corps": 6, "cavalry-corps": 1, "artillery-divisions": 2,
		"infantry-divisions": 3, "tank-army-hq": 1}
	var index := 0
	var placed := 0
	for klass: String in pools:
		var definition_id := _definition_for(definitions, klass)
		if definition_id == "":
			continue
		for _i in range(int(pools[klass]) + 1):
			var id := "rvgk-test:%d" % index
			index += 1
			state.opening.units[id] = {"side": "soviet", "definition": definition_id, "hex": "",
				"rvgkBox": BOX, "rvgkTurn": 0, "currentRe": 4, "stepsLost": 0}
			placed += 1
	return placed


static func _independent_definition(definitions: Dictionary) -> String:
	for key: String in definitions:
		var definition: Dictionary = definitions[key]
		if str(definition.get("kind", "")) != "land" or CampaignRvgk.unit_class(definition) != "":
			continue
		var name := str(definition.get("name", ""))
		if name.ends_with("Div") or name.ends_with("Division"):
			continue
		return key
	return ""


static func _definition_for(definitions: Dictionary, klass: String) -> String:
	for key: String in definitions:
		if CampaignRvgk.unit_class(definitions[key]) == klass:
			return key
	return ""


static func _marker_rows(view: Dictionary) -> Array:
	var rows := []
	for row: Variant in (view.get("actions", []) as Array):
		if not row is Dictionary:
			continue
		for action: Variant in ((row as Dictionary).get("actions", []) as Array):
			if action is Dictionary \
					and str((action as Dictionary).get("type", "")) == "move-campaign-rvgk-marker":
				rows.append(row)
	return rows


static func _marker_on_broad(data: Dictionary, hex: String) -> bool:
	var graph: Dictionary = data.view.mapGraph
	var ledger: Dictionary = graph.get("railGauge", {})
	for key: String in (graph.get("edges", {}) as Dictionary):
		if (graph.edges[key] as Dictionary).get("rail") == null:
			continue
		if not (key.split("|") as PackedStringArray).has(hex):
			continue
		if str(ledger.get(key, "")) == "broad":
			return true
	return false


static func _row_by_label(view: Dictionary, needle: String) -> Dictionary:
	for row: Variant in (view.get("actions", []) as Array):
		if row is Dictionary and str((row as Dictionary).get("label", "")).contains(needle):
			return row
	return {}


static func _independent_row_for_box(view: Dictionary, box_id: String) -> Dictionary:
	for row: Variant in (view.get("actions", []) as Array):
		if not row is Dictionary or not str((row as Dictionary).get("label", "")).contains("随坦克集团军 HQ"):
			continue
		for action: Variant in ((row as Dictionary).get("actions", []) as Array):
			if action is Dictionary and str((action as Dictionary).get("boxId", "")) == box_id:
				return row
	return {}


static func _rvgk_row(view: Dictionary, box_id: String = "") -> Dictionary:
	for row: Variant in (view.get("actions", []) as Array):
		if not row is Dictionary:
			continue
		if str((row as Dictionary).get("label", "")).contains("随坦克集团军 HQ"):
			continue
		for action: Variant in ((row as Dictionary).get("actions", []) as Array):
			if not action is Dictionary:
				continue
			if str((action as Dictionary).get("type", "")) != "release-campaign-rvgk":
				continue
			if box_id != "" and str((action as Dictionary).get("boxId", "")) != box_id:
				continue
			return row
	return {}
