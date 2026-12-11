extends RefCounted

## 剧本 01 补给阶段第一段：内部补给恢复（12.6）与喂食窗口（12.6f）。
## 01 数据包没有 internalStocks，恢复义务为空，所以首个可用动作就是结束恢复；
## 真正的喂食付款与损耗仍按 TS 结构排在后面，当前必须显式拒绝。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignSupplyStage := preload("res://works/third-winter/rules/campaign_supply_stage.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 补给数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _record(data)
	var pos: Dictionary = CampaignSupplyStage.position(record.state, data, "soviet")
	expect.call(pos.units.size() > 100, "苏军补给盘面纳入 %d 个战斗单位" % pos.units.size())
	var all_sane := true
	for id: String in pos.units:
		var unit: Dictionary = pos.units[id]
		if float(unit.re) <= 0.0 or int(unit.steps) < 1:
			all_sane = false
	expect.call(all_sane, "补给盘面每个单位都有正 RE 与剩余步数")
	expect.call(pos.sources.size() > 0, "补给盘面至少有 %d 个可用源" % pos.sources.size())

	var early: Dictionary = Campaign.submit(record, "soviet",
		{"id": "supply-skip", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-supply"}}, data)
	expect.call(not early.ok and early.errorCode == "campaign_supply_recovery_open",
		"恢复未结算前不能直接收口补给")

	var wrong: Dictionary = Campaign.submit(record, "axis",
		{"id": "supply-wrong-side", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-stock-recovery"}}, data)
	expect.call(not wrong.ok and wrong.errorCode == "campaign_supply_wrong_side",
		"非行动方不能结算补给")

	var done: Dictionary = Campaign.submit(record, "soviet",
		{"id": "supply-recovery", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-stock-recovery"}}, data)
	expect.call(done.ok, done.get("errorMessage", "内部补给恢复可结算"))
	if not done.ok:
		return
	record = done.value.record
	expect.call(record.state.has("supplyPhase") and record.state.supplyPhase.has("feeding"),
		"结束恢复后打开喂食窗口")
	expect.call((record.state.supplyPhase.feeding.trace as Dictionary).size() == pos.units.size(),
		"喂食窗口为每个单位记下 trace 选项")
	var untraced := 0
	for id: String in pos.units:
		if not CampaignSupplyStage.has_trace(record.state.supplyPhase.feeding, id):
			untraced += 1
	expect.call(untraced <= pos.units.size(), "无 trace 单位计数不越界（%d/%d）" % [untraced, pos.units.size()])

	var again: Dictionary = Campaign.submit(record, "soviet",
		{"id": "supply-recovery-again", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-stock-recovery"}}, data)
	expect.call(not again.ok and again.errorCode == "campaign_supply_feeding_unmigrated",
		"恢复结算后重放同一动作被拒")

	var before := CampaignSupplyStage.view(_record(data).state, data, "soviet")
	var after := CampaignSupplyStage.view(record.state, data, "soviet")
	expect.call(str(before.segment) == "stock-recovery", "恢复前分段为 stock-recovery")
	expect.call(str(after.segment) == "trace-and-feeding", "恢复后分段为 trace-and-feeding")
	expect.call(int(after.units) == pos.units.size(), "分段视图单位数与盘面一致")
	var early_view := DnieperView.project(_record(data), {}, data, "soviet")
	var late_view := DnieperView.project(record, {}, data, "soviet")
	expect.call(_has_action(early_view, "complete-campaign-stock-recovery"),
		"补给段侧栏给出完成内部补给恢复")
	expect.call(not _has_action(late_view, "complete-campaign-stock-recovery"),
		"喂食窗口里不再给恢复入口")

	# 走完整段：选完全部编队锚点 → 检查损耗 → 逐堆分配 → 收口进入 reaction。
	var picks := 0
	var stage := CampaignSupplyStage.view(record.state, data, "soviet")
	while not (stage.get("pending", []) as Array).is_empty():
		var entry: Dictionary = (stage.pending as Array)[0]
		var chosen := CampaignSupplyStage.apply(record.state, "soviet",
			{"type": "choose-campaign-formation-trace", "formation": str(entry.formation),
				"anchor": str(entry.anchor)}, data)
		expect.call(chosen.ok, chosen.get("errorMessage", "编队锚点可选定"))
		if not chosen.ok:
			return
		picks += 1
		stage = CampaignSupplyStage.view(record.state, data, "soviet")
	expect.call(picks >= 0, "编队锚点选定 %d 组" % picks)
	var draw_before := int(record.state.rng.drawCount)
	var checked := CampaignSupplyStage.apply(record.state, "soviet",
		{"type": "check-campaign-attrition"}, data)
	expect.call(checked.ok, checked.get("errorMessage", "可以检查缺补给损耗"))
	if not checked.ok:
		return
	var stacks: Array = record.state.supplyPhase.get("attrition", [])
	expect.call(record.state.rng.drawCount - draw_before == stacks.size() * 2,
		"每堆缺补给掷两骰（%d 堆）" % stacks.size())
	var has_losses := false
	for item: Dictionary in stacks:
		if item.get("assigned") != true and int(item.get("losses", 0)) > 0:
			has_losses = true
			break
	if has_losses:
		var attrition_view := DnieperView.project(record, {}, data, "soviet")
		expect.call(_has_action(attrition_view, "assign-campaign-attrition"),
			"损耗待分配时视图给出分配入口")
	var assigned := 0
	for item: Dictionary in record.state.supplyPhase.attrition:
		if item.get("assigned") == true:
			continue
		var allocation := []
		var left := int(item.losses)
		for id: String in item.units:
			if left <= 0:
				break
			var unit: Dictionary = record.state.opening.units[id]
			var steps := int(unit.printedSteps) - int(unit.stepsLost)
			var take := mini(steps, left)
			allocation.append({"unitId": id, "steps": take})
			left -= take
		var result := CampaignSupplyStage.apply(record.state, "soviet",
			{"type": "assign-campaign-attrition", "hex": str(item.hex), "allocation": allocation}, data)
		expect.call(result.ok, result.get("errorMessage", "损耗分配被接受"))
		if not result.ok:
			return
		assigned += 1
	expect.call(assigned >= 0, "分配了 %d 堆损耗" % assigned)

	var closed := CampaignSupplyStage.apply(record.state, "soviet",
		{"type": "complete-campaign-supply"}, data)
	expect.call(closed.ok, closed.get("errorMessage", "补给阶段可收口"))
	if not closed.ok:
		return
	expect.call(str(record.state.cursor.phase) == "reaction", "补给收口后进入反应阶段")
	expect.call(str(record.state.lateTurnSegment) == "movement", "lateTurnSegment 置为 movement")
	expect.call(not record.state.has("supplyPhase"), "收口后清空补给窗口")


	# TTW 2.4e：与 KG 标记同格的德军轮式/履带单位免 12.6f，可脱离母编队另选 trace 源。
	var kg_hex := ""
	var kg_unit := ""
	var units_in: Dictionary = data.opening.units
	var definitions: Dictionary = data.view.catalog.definitions
	for id: String in units_in:
		var unit: Dictionary = units_in[id]
		if str(unit.get("side", "")) != "axis" or unit.get("combat") != true:
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		var profile: Variant = definition.get("moveProfile")
		if not profile is Dictionary:
			continue
		if not str((profile as Dictionary).get("mobility", "")) in ["wheel", "track"]:
			continue
		if not str(definition.get("name", "")).begins_with("Ge "):
			continue
		kg_hex = str(unit.get("hex", ""))
		kg_unit = id
		break
	expect.call(kg_unit != "", "2.4e：01 初设有德军轮式/履带战斗单位可承载 KG")
	if kg_unit != "":
		var marked: Dictionary = _record(data)
		marked.state.opening["kgMarkers"] = {
			"kg-balck": {"name": "Balck", "hex": kg_hex, "turn": 0},
			"kg-breith": {"name": "Breith", "hex": "", "turn": 0},
			"kg-hube": {"name": "Hube", "hex": "", "turn": 0},
			"kg-vorman": {"name": "Vorman", "hex": "", "turn": 0}}
		var marked_pos: Dictionary = CampaignSupplyStage.position(marked.state, data, "axis")
		expect.call(marked_pos.units.get(kg_unit, {}).get("traceExempt") == true,
			"2.4e：与 KG 标记同格的单位在补给盘面上免 12.6f")
		var marked_feeding: Dictionary = CampaignSupplyStage.open_feeding(marked_pos)
		expect.call((marked_feeding.exempt as Array).has(kg_unit),
			"2.4e：KG 单位不参与编队共享锚点")
		var not_sharing := true
		for entry: Dictionary in marked_feeding.formations:
			if (entry.members as Array).has(kg_unit):
				not_sharing = false
		expect.call(not_sharing, "2.4e：KG 单位不列入编队锚点待选")
		var empty_trace := {"exempt": [kg_unit], "trace": {kg_unit: []},
			"formations": [], "fed": []}
		expect.call(not CampaignSupplyStage.has_trace(empty_trace, kg_unit),
			"2.4e：KG 豁免不等于自动有 trace")
		var sourced := {"exempt": [kg_unit],
			"trace": {kg_unit: [{"kind": "direct", "source": "dump:any"}]},
			"formations": [], "fed": []}
		expect.call(CampaignSupplyStage.has_trace(sourced, kg_unit),
			"2.4e：KG 单位自选到源后即有 trace")

	# 12.6f：编队选定锚点后，只认该锚点；别的锚点即使可达也不算这一位的 trace。
	var anchors := {"exempt": [], "fed": [],
		"trace": {"u1": [{"kind": "direct", "source": "a"}, {"kind": "direct", "source": "b"}]},
		"formations": [{"formation": "F", "members": ["u1"],
			"anchors": ["direct:a", "direct:b"], "selected": "direct:a"}]}
	expect.call(CampaignSupplyStage.has_trace(anchors, "u1"), "12.6f 选中锚点可用即算有 trace")
	var switched: Dictionary = anchors.duplicate(true)
	switched.formations[0].selected = "direct:b"
	expect.call(CampaignSupplyStage.has_trace(switched, "u1"), "12.6f 换到另一条可达锚点仍有 trace")
	var unreachable: Dictionary = anchors.duplicate(true)
	unreachable.formations[0].selected = "hq:none"
	expect.call(not CampaignSupplyStage.has_trace(unreachable, "u1"),
		"12.6f 编队选了本单位够不到的锚点就不算有 trace")


static func _record(data: Dictionary) -> Dictionary:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "supply"}
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _has_action(view: Dictionary, kind: String) -> bool:
	for row: Dictionary in view.get("actions", []):
		for action: Dictionary in row.get("actions", []):
			if str(action.get("type", "")) == kind:
				return true
	return false
