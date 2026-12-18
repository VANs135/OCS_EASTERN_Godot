extends RefCounted

## TTW 1.6e / OCS 20.0 拆分：共享库装配（01–07/09）、开始移动窗口拆出、阶段末吸收阻塞窗口、
## 战后推进/撤退窗口拆出随行，以及辅助卡/右键菜单投影。08 自带拆分数据不被覆盖。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignBreakdown := preload("res://works/third-winter/rules/campaign_breakdown.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const KirovogradTurn := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/kirovograd_turn.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_01 := "works/third-winter/data/packs/01-opening-data.json"
const BUNDLE_08 := "works/third-winter/data/packs/08-opening-data.json"
const BUNDLE_09 := "works/third-winter/data/packs/09-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_01, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_library(expect)
	_check_movement_window(expect, data)
	_check_absorb_window(expect, data)
	_check_retreat_window(expect, data)
	_check_advance_window(expect, data)
	_check_cards(expect, data)
	var b9: Dictionary = ScorpionData.read_for(BUNDLE_09, "09-kirovograd-armor-defense")
	if b9.ok:
		_check_09(expect, b9.value)


## 共享库：13 个拆分定义、全 8 池父映射、辅助卡印盒；08 保留自带数据。
static func _check_library(expect: Callable) -> void:
	var classes := {}
	var rows: Array = []
	var packs := {
		"01-opening-data.json": "01-dnepr-battles",
		"02-opening-data.json": "02-gotterdammerung",
		"03-opening-data.json": "03-red-thunder",
		"04-opening-data.json": "04-mansteins-fire-brigade",
		"05-opening-data.json": "05-ii-ss-pz-corps-strike",
		"06-opening-data.json": "06-rumanian-finish",
		"07-opening-data.json": "07-hubes-pocket",
		"09-opening-data.json": "09-kirovograd-armor-defense",
	}
	for path: String in packs:
		var bundle: Dictionary = ScorpionData.read_for("works/third-winter/data/packs/" + path, packs[path])
		if not bundle.ok:
			expect.call(false, "%s 可读：%s" % [path, bundle.get("errorMessage", "")])
			continue
		var view: Dictionary = bundle.value.view
		if rows.is_empty():
			rows = view.get("breakdownRows", [])
		classes[path] = true
		expect.call(view.get("breakdownRows", []).size() == 13, "%s 注入 13 条拆分库存" % path)
		expect.call(view.get("breakdownCards", {}).get("axis", []).size() == 8
			and view.get("breakdownCards", {}).get("soviet", []).size() == 5,
			"%s 注入轴心 8 / 苏军 5 个拆分卡印盒" % path)
	expect.call(classes.size() == 8, "八个战役/09 包全部装配拆分库")
	var b1: Dictionary = ScorpionData.read_for(BUNDLE_01, SCENARIO).value
	expect.call(str(b1.view.breakdownParents.get("land:id:2070", "")) == "soviet:regular",
		"01：苏军步兵师映射普通拆分池")
	var guard := false
	var heer := false
	for definition: String in b1.view.breakdownParents:
		var pool := str(b1.view.breakdownParents[definition])
		if pool == "soviet:guard":
			guard = true
		if pool == "axis:heer":
			heer = true
	expect.call(guard and heer, "01：近卫池与国防军池皆有父师")
	expect.call(not b1.view.breakdownParents.has("land:id:4232"), "斯洛伐克师无拆分池不映射")
	expect.call(str(b1.view.catalog.counters.get("land:id:4008", {}).get("side", "")) == "axis"
		and int(b1.view.catalog.counters["land:id:4008"].actionRating) == 4,
		"01：共享 counters 含 4008 战斗面行动值 4")
	expect.call(b1.view.catalog.faces.get("land:id:4008", {}).get("combat", null) is Dictionary
		and b1.view.catalog.faces["land:id:4008"].combat.get("moveMode") == null,
		"01：共享 faces.combat 是正面算子字典")
	expect.call(str(b1.view.catalog.definitions.get("land:id:4008", {}).get("faces", {}).get("combat", ""))
		== "TTW S6 R08 C01.png", "01：4008 正面图路径")
	var b9: Dictionary = ScorpionData.read_for(BUNDLE_09, "09-kirovograd-armor-defense")
	if b9.ok:
		expect.call(b9.value.view.get("breakdownParents", {}).size() > 0, "09：父师池非空")
	var b8: Dictionary = ScorpionData.read_for(BUNDLE_08, "08-korsun-pocket")
	if b8.ok:
		expect.call(b8.value.view.get("breakdownRows", []).size() == 6, "08 自带 6 条拆分库存不被覆盖")


static func _record(data: Dictionary) -> Dictionary:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _submit(record: Dictionary, data: Dictionary, seat: String, action: Dictionary) -> Dictionary:
	return Campaign.submit(record, seat, {"id": "bd-%d-%s" % [int(record.revision), str(action.type)],
		"expectedRevision": int(record.revision), "action": action}, data)


## 20.0a 第一窗口：移动阶段开始，多步战斗单位拆出 1 RE；菜单列出、规则落账、动了就不能再拆。
static func _check_movement_window(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	var parent_id := "campaign-setup:1"
	var options := CampaignBreakdown.options(record.state, "soviet", parent_id, data)
	expect.call(not options.is_empty(), "开始移动时多步师有可拆出的拆分单位")
	if options.is_empty():
		return
	var definition := str(options[0].definition)
	var rows := DnieperMenu.build(record.state, {"unitId": parent_id}, data, "soviet", "D59.29",
		parent_id, int(record.revision))
	var detach_row := {}
	for row: Dictionary in rows:
		for action: Variant in (row.get("actions", []) as Array):
			if action is Dictionary and str((action as Dictionary).get("type", "")) == CampaignBreakdown.TYPE_DETACH:
				detach_row = row
	expect.call(not detach_row.is_empty(), "移动阶段右键菜单列出拆出行")
	var blocked := _submit(record, data, "axis", {"type": CampaignBreakdown.TYPE_DETACH,
		"parentId": parent_id, "definitions": [definition]})
	expect.call(not blocked.ok, "非行动方不能拆出")
	var detached := _submit(record, data, "soviet", {"type": CampaignBreakdown.TYPE_DETACH,
		"parentId": parent_id, "definitions": [definition]})
	expect.call(detached.ok, detached.get("errorMessage", "开始移动可拆出"))
	if not detached.ok:
		return
	record = detached.value.record
	var state: Dictionary = record.state
	var new_id := "breakdown:%s:1" % definition
	expect.call(state.opening.units.has(new_id), "拆分单位以 breakdown:<def>:1 落到盘上")
	if state.opening.units.has(new_id):
		var child: Dictionary = state.opening.units[new_id]
		expect.call(str(child.hex) == "D59.29" and int(child.stepsLost) == 0
			and int(child.printedRe) == 1 and int(child.currentRe) == 1,
			"拆分单位 1 RE 与母单位同格、零损失")
	expect.call(int(state.opening.units[parent_id].stepsLost) == 1, "母单位步损 +1")
	expect.call((state.get("breakdownDetached", []) as Array).has(new_id), "账本记下本阶段拆出")
	# 动了以后：开始移动窗口关闭。
	state.groundMovement = {"moved": [parent_id]}
	expect.call(CampaignBreakdown.options(state, "soviet", parent_id, data).is_empty(),
		"母单位开始移动后不能再拆")
	state.groundMovement = {"moved": []}
	# 轰炸子段窗口关闭。
	state.movementSegment = "barrage"
	expect.call(CampaignBreakdown.options(state, "soviet", parent_id, data).is_empty(),
		"轰炸准备段不能再拆")
	var closed := _submit(record, data, "soviet", {"type": CampaignBreakdown.TYPE_DETACH,
		"parentId": parent_id, "definitions": [definition]})
	expect.call(not closed.ok and closed.errorCode == "breakdown_window", "非开始移动窗口拆出被拒")
	# 超过可拆数量：3 步师已损 1 步只剩 2 步，一次拆 2 个必须拒。
	state.movementSegment = "movement"
	state.groundMovement = {"moved": []}
	var over := _submit(record, data, "soviet", {"type": CampaignBreakdown.TYPE_DETACH,
		"parentId": parent_id, "definitions": [definition, definition]})
	expect.call(not over.ok, "一次拆出数量不能让母单位失去最后一步")


## 20.0d 阶段末吸收：同格有可吸收拆分单位时挂起阻塞窗口，并回后才允许关闭移动阶段。
static func _check_absorb_window(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	var parent_id := "campaign-setup:1"
	var options := CampaignBreakdown.options(record.state, "soviet", parent_id, data)
	if options.is_empty():
		expect.call(false, "吸收用例缺少可拆候选")
		return
	var definition := ""
	for option: Dictionary in options:
		# 20.0b：吸收要求拆分单位 AR ≥ 母单位 AR（母师 AR 3），选 1723（AR 3）。
		if str(option.definition) == "land:id:1723":
			definition = "land:id:1723"
	expect.call(definition != "", "普通池含 AR 3 的 1723 拆分单位")
	if definition == "":
		return
	var detached := _submit(record, data, "soviet", {"type": CampaignBreakdown.TYPE_DETACH,
		"parentId": parent_id, "definitions": [definition]})
	if not detached.ok:
		expect.call(false, detached.get("errorMessage", "吸收用例拆出失败"))
		return
	record = detached.value.record
	var new_id := "breakdown:%s:1" % definition
	var to_barrage := _submit(record, data, "soviet", {"type": "complete-campaign-ground-movement"})
	expect.call(to_barrage.ok, to_barrage.get("errorMessage", "结束普通移动段进入轰炸准备"))
	if not to_barrage.ok:
		return
	record = to_barrage.value.record
	var closing := _submit(record, data, "soviet", {"type": "complete-campaign-movement-phase"})
	expect.call(closing.ok, closing.get("errorMessage", "移动阶段收口先开吸收窗口"))
	if not closing.ok:
		return
	record = closing.value.record
	var window: Variant = record.state.get("breakdownAbsorb")
	expect.call(window is Dictionary and str((window as Dictionary).get("side", "")) == "soviet",
		"阶段末挂起苏军吸收窗口")
	if not (window is Dictionary):
		return
	expect.call(str(record.state.cursor.get("phase", "")) == "movement", "吸收窗口未清不推进阶段")
	var menu := DnieperMenu.build(record.state, {}, data, "soviet", "D59.29", parent_id,
		int(record.revision))
	var absorb_row := {}
	for row: Dictionary in menu:
		for action: Variant in (row.get("actions", []) as Array):
			if action is Dictionary and str((action as Dictionary).get("type", "")) == CampaignBreakdown.TYPE_ABSORB:
				absorb_row = action
	expect.call(not absorb_row.is_empty(), "吸收窗口内右键菜单只给吸收行")
	expect.call(DnieperMenu.build(record.state, {}, data, "axis", "D59.29", "", int(record.revision)).is_empty(),
		"吸收窗口不对非窗口方出菜单")
	var move := _submit(record, data, "soviet", {"type": "move-campaign-ground",
		"unitId": parent_id, "to": "D59.30", "path": ["D59.30"]})
	expect.call(not move.ok and move.errorCode == "breakdown_absorb_pending", "吸收窗口阻塞其它动作")
	var wrong_side := _submit(record, data, "axis", {"type": CampaignBreakdown.TYPE_ABSORB,
		"parentId": parent_id, "breakdownId": new_id})
	expect.call(not wrong_side.ok, "非窗口方不能吸收")
	var absorbed := _submit(record, data, "soviet", {"type": CampaignBreakdown.TYPE_ABSORB,
		"parentId": parent_id, "breakdownId": new_id})
	expect.call(absorbed.ok, absorbed.get("errorMessage", "吸收拆分单位回母单位"))
	if not absorbed.ok:
		return
	record = absorbed.value.record
	expect.call(not record.state.opening.units.has(new_id), "吸收后拆分单位离开盘面")
	expect.call(int(record.state.opening.units[parent_id].stepsLost) == 0, "吸收后母单位恢复原步数")
	expect.call(record.state.get("breakdownAbsorb") == null, "义务清空后吸收窗口关闭")
	var finished := _submit(record, data, "soviet", {"type": "complete-campaign-movement-phase"})
	expect.call(finished.ok, finished.get("errorMessage", "吸收完成后可关闭移动阶段"))
	if finished.ok:
		expect.call(str(finished.value.record.state.cursor.get("phase", "")) != "movement",
			"移动阶段推进到下一阶段")


## 20.0a 第三窗口：守方撤退前拆出，拆分单位随母单位沿撤退路线同行。
static func _check_retreat_window(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "combat"}
	record.state.erase("movementSegment")
	record.state.lateTurnSegment = "ground-combat"
	var pair := _find_retreat_pair(record.state, data)
	expect.call(not pair.is_empty(), "撤退窗口：找得到轴心多步师守方与相邻苏军")
	if pair.is_empty():
		return
	var target := str(pair.target)
	var parent_id := str(pair.defender_parent)
	record.state.combat = _synthetic_combat(pair, record.state.opening.units,
		{"loss": 0, "option": 0}, {"loss": 0, "option": 2})
	var options := CampaignBreakdown.retreat_options(record.state, "axis", parent_id, data,
		pair.defenders)
	expect.call(not options.is_empty(), "撤退名单中的多步师有可拆候选")
	if options.is_empty():
		return
	var definition := str(options[0].definition)
	var resolved := _submit(record, data, "soviet", {"type": "resolve-campaign-combat",
		"lossOrder": [], "optionLosses": 0})
	expect.call(resolved.ok, resolved.get("errorMessage", "攻方结算进入守方结果"))
	if not resolved.ok:
		return
	record = resolved.value.record
	var defender_rows := DnieperMenu.build(record.state, {}, data, "axis", target, "", int(record.revision))
	var retreat_row := {}
	for row: Dictionary in defender_rows:
		for action: Variant in (row.get("actions", []) as Array):
			if not (action is Dictionary) or str((action as Dictionary).get("type", "")) != "settle-campaign-combat-defender":
				continue
			var raw_orders: Variant = (action as Dictionary).get("breakdowns", [])
			if not (raw_orders is Array) or (raw_orders as Array).is_empty():
				continue
			var order: Dictionary = (raw_orders as Array)[0]
			if str(order.get("parentId", "")) == parent_id:
				retreat_row = action
				definition = str((order.get("definitions", [""]) as Array)[0])
	expect.call(not retreat_row.is_empty(), "守方结果菜单列出带拆出的撤退行")
	if retreat_row.is_empty():
		return
	var before := str(record.state.opening.units[parent_id].hex)
	var settled := _submit(record, data, "axis", retreat_row)
	expect.call(settled.ok, settled.get("errorMessage", "撤退拆出可结算"))
	if not settled.ok:
		return
	record = settled.value.record
	var new_id := "breakdown:%s:1" % definition
	expect.call(record.state.opening.units.has(new_id), "撤退拆出的拆分单位落到盘上")
	if record.state.opening.units.has(new_id):
		var child: Dictionary = record.state.opening.units[new_id]
		expect.call(str(child.hex) != "" and str(child.hex) != before,
			"拆分单位随母单位沿撤退路线同行")
		expect.call(str(child.hex) == str(record.state.opening.units[parent_id].hex),
			"拆分单位与母单位撤到同一格")
	expect.call(int(record.state.opening.units[parent_id].stepsLost) >= 1,
		"撤退拆出后母单位步损至少 +1（另含撤退 ZOC 损失；实际 %s）" % str(record.state.opening.units[parent_id].stepsLost))


## 20.0a 第二窗口：战后推进前拆出，拆分单位随攻方进入目标格。
static func _check_advance_window(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "combat"}
	record.state.erase("movementSegment")
	record.state.lateTurnSegment = "ground-combat"
	var pair := _find_retreat_pair(record.state, data)
	expect.call(not pair.is_empty(), "推进窗口：找得到可推进的战斗")
	if pair.is_empty():
		return
	var target := str(pair.target)
	record.state.combat = _synthetic_combat(pair, record.state.opening.units,
		{"loss": 0, "option": 0}, {"loss": 0, "option": 2})
	var resolved := _submit(record, data, "soviet", {"type": "resolve-campaign-combat",
		"lossOrder": [], "optionLosses": 0})
	if not resolved.ok:
		expect.call(false, resolved.get("errorMessage", "推进用例攻方结算"))
		return
	record = resolved.value.record
	var settled := _submit(record, data, "axis", {"type": "settle-campaign-combat-defender",
		"lossOrder": [], "optionLosses": 0})
	if not settled.ok:
		expect.call(false, settled.get("errorMessage", "推进用例守方结算"))
		return
	record = settled.value.record
	expect.call(record.state.get("combat") is Dictionary and str(record.state.combat.get("step", "")) == "advance",
		"守方撤退后进入进击窗口")
	var attackers: Array = record.state.combat.get("attackers", [])
	var parent_id := ""
	var definition := ""
	for raw_id: Variant in attackers:
		var candidate := str(raw_id)
		var unit: Dictionary = record.state.opening.units.get(candidate, {})
		if unit.is_empty() or str(unit.get("hex", "")) == "":
			continue
		var options := CampaignBreakdown.advance_options(record.state, "soviet", candidate, data, attackers)
		if not options.is_empty():
			parent_id = candidate
			definition = str(options[0].definition)
			break
	expect.call(parent_id != "", "进击名单里有可拆出的多步攻方")
	if parent_id == "":
		return
	var advance_menu := DnieperMenu.build(record.state, {}, data, "soviet", target, "", int(record.revision))
	var advance_row := {}
	for row: Dictionary in advance_menu:
		for action: Variant in (row.get("actions", []) as Array):
			if not (action is Dictionary) or str((action as Dictionary).get("type", "")) != "advance-campaign-combat":
				continue
			var raw_orders: Variant = (action as Dictionary).get("breakdowns", [])
			if not (raw_orders is Array) or (raw_orders as Array).is_empty():
				continue
			var order: Dictionary = (raw_orders as Array)[0]
			if str(order.get("parentId", "")) == parent_id:
				advance_row = action
				definition = str((order.get("definitions", [""]) as Array)[0])
	expect.call(not advance_row.is_empty(), "进击窗口菜单列出带拆出的推进行")
	if advance_row.is_empty():
		return
	var advanced := _submit(record, data, "soviet", advance_row)
	expect.call(advanced.ok, advanced.get("errorMessage", "推进并拆出"))
	if not advanced.ok:
		return
	var new_id := "breakdown:%s:1" % definition
	expect.call(advanced.value.record.state.opening.units.has(new_id), "推进拆出的拆分单位落到盘上")
	expect.call(str(advanced.value.record.state.opening.units.get(new_id, {}).get("hex", "")) == target,
		"拆分单位随母单位推进进目标格")
	expect.call(int(advanced.value.record.state.opening.units[parent_id].stepsLost) == 1,
		"推进拆出后母单位步损 +1")


## 辅助卡：拆分卡印盒按剩余量摆算子图与余量徽标；拆出/吸收后随动。
static func _check_cards(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	var cards := DnieperView.auxiliary_cards(record.state, data, "soviet")
	var axis_card: Dictionary = cards.get("axis-breakdowns", {})
	var stock: Array = axis_card.get("counters", [])
	expect.call(stock.size() == 8, "轴心拆分卡 8 个印盒都有剩余拆分单位")
	var pick := ""
	for counter: Dictionary in stock:
		if str(counter.get("id", "")) == "breakdown-stock:axis:land:id:4008":
			pick = str(counter.id)
	expect.call(pick != "", "轴心卡含 4008 拆分单位")
	if pick == "":
		return
	var full_remaining := 30
	for counter: Dictionary in stock:
		if str(counter.id) == pick:
			expect.call(str(counter.get("badges", [{}])[0].get("text", "")) == str(full_remaining),
				"4008 拆分单位余量徽标初值 30")
	var parent_id := "campaign-setup:459"
	var unused := CampaignBreakdown.options(record.state, "soviet", parent_id, data)
	expect.call(unused.is_empty(), "轴心单位不在苏军拆分窗口内")
	# 改挂苏军单位，用苏军卡检查随动。
	var sov_card: Dictionary = cards.get("soviet-breakdowns", {})
	expect.call(sov_card.get("counters", []).size() >= 1, "苏军拆分卡有剩余拆分单位")
	var before := _soviet_stock_text(sov_card, "land:id:1724")
	expect.call(before == "34", "1724 拆分单位余量徽标初值 34")
	var parent_options := CampaignBreakdown.options(record.state, "soviet", "campaign-setup:1", data)
	var used_def := ""
	for option: Dictionary in parent_options:
		if str(option.definition) == "land:id:1724":
			used_def = "land:id:1724"
	if used_def == "" and not parent_options.is_empty():
		used_def = str(parent_options[0].definition)
	if used_def != "":
		var detached := _submit(record, data, "soviet", {"type": CampaignBreakdown.TYPE_DETACH,
			"parentId": "campaign-setup:1", "definitions": [used_def]})
		if detached.ok:
			var after_cards := DnieperView.auxiliary_cards(detached.value.record.state, data, "soviet")
			var after := _soviet_stock_text(after_cards.get("soviet-breakdowns", {}), used_def)
			expect.call(after != "" and int(after) == int(_soviet_stock_text(sov_card, used_def)) - 1,
				"拆出 1 枚后拆分卡对应印盒余量 -1")
		else:
			expect.call(false, detached.get("errorMessage", "拆分卡随动用例拆出"))
	expect.call(ScorpionView.breakdown_stock(record.state.opening.units,
		record.state.opening.pieces, data).size() == 13, "breakdown_stock 投影 13 条库存")


## 09 基洛沃格勒：回合骨架走同一个 CampaignBreakdown 适配层（拆出→阶段末吸收→再结束移动）。
static func _check_09(expect: Callable, data: Dictionary) -> void:
	var units: Dictionary = (data.opening.units as Dictionary).duplicate(true)
	var state := {
		"opening": {"units": units, "pieces": [], "hexControl": {}},
		"cursor": {"phase": "movement", "phasing": "soviet", "first": "soviet"},
		"movementSegment": "movement",
		"groundMovement": {"moved": []},
	}
	var parent_id := "campaign-setup:54"
	var options := CampaignBreakdown.options(state, "soviet", parent_id, data)
	expect.call(not options.is_empty(), "09：开始移动窗口列出拆分候选")
	if options.is_empty():
		return
	var definition := ""
	for option: Dictionary in options:
		if str(option.definition) == "land:id:1724":
			definition = "land:id:1724"
	if definition == "":
		definition = str(options[0].definition)
	var detached := KirovogradTurn.apply(state, "soviet", {"type": CampaignBreakdown.TYPE_DETACH,
		"parentId": parent_id, "definitions": [definition]}, data)
	expect.call(detached.ok, detached.get("errorMessage", "09 开始移动可拆出"))
	if not detached.ok:
		return
	state = detached.value
	var new_id := "breakdown:%s:1" % definition
	expect.call(state.opening.units.has(new_id), "09：拆分单位落到盘上")
	var closing := KirovogradTurn.apply(state, "soviet", {"type": "complete-movement"}, data)
	expect.call(closing.ok and closing.value.get("breakdownAbsorb") is Dictionary,
		closing.get("errorMessage", "09 移动阶段末挂起吸收窗口"))
	if not (closing.ok and closing.value.get("breakdownAbsorb") is Dictionary):
		return
	state = closing.value
	expect.call(str(state.cursor.get("phase", "")) == "movement", "09：吸收窗口未清不推进阶段")
	var absorbed := KirovogradTurn.apply(state, "soviet", {"type": CampaignBreakdown.TYPE_ABSORB,
		"parentId": parent_id, "breakdownId": new_id}, data)
	expect.call(absorbed.ok, absorbed.get("errorMessage", "09 吸收拆分单位"))
	if not absorbed.ok:
		return
	state = absorbed.value
	expect.call(not state.opening.units.has(new_id) and int(state.opening.units[parent_id].stepsLost) == 0,
		"09：吸收后拆分单位离盘、母单位复位")
	var finished := KirovogradTurn.apply(state, "soviet", {"type": "complete-movement"}, data)
	expect.call(finished.ok and str(finished.value.cursor.get("phase", "")) != "movement",
		finished.get("errorMessage", "09：吸收完成后可结束移动"))


static func _soviet_stock_text(card: Dictionary, definition: String) -> String:
	for counter: Dictionary in (card.get("counters", []) as Array):
		if str(counter.get("id", "")) == "breakdown-stock:soviet:%s" % definition:
			return str((counter.get("badges", [{}]) as Array)[0].get("text", ""))
	return ""


static func _synthetic_combat(pair: Dictionary, units: Dictionary, attacker_roll: Dictionary,
		defender_roll: Dictionary) -> Dictionary:
	var held := {"soviet": [], "axis": []}
	for id: String in pair.attackers:
		var hex := str(units[id].get("hex", ""))
		if hex != "" and not held.soviet.has(hex):
			held.soviet.append(hex)
	for id: String in pair.defenders:
		var hex := str(units[id].get("hex", ""))
		if hex != "" and not held.axis.has(hex):
			held.axis.append(hex)
	return {"target": str(pair.target), "attacker": "soviet", "defender": "axis",
		"attackers": pair.attackers, "defenders": pair.defenders, "step": "attacker-result",
		"attackerLeader": str(pair.attackers[0]), "defenderLeader": str(pair.defenders[0]),
		"terrain": "", "heldAtStart": held,
		"attackerOrigins": held.soviet.duplicate(),
		"roll": {"attacker": attacker_roll, "defender": defender_roll,
			"disorganize": false, "exploit": null}}


## 找轴心守方格：守方里含一枚多步父师（有拆分池且 AR 够拆），且攻守双方都有撤退去处。
static func _find_retreat_pair(state: Dictionary, data: Dictionary) -> Dictionary:
	var units: Dictionary = state.opening.units
	var neighbors: Dictionary = data.view.mapGraph.neighbors
	var by_hex := {}
	for id: String in units:
		var hex := str(units[id].get("hex", ""))
		if hex != "":
			by_hex[hex] = by_hex.get(hex, []) + [id]
	for target: String in by_hex:
		var defenders := []
		var parent_id := ""
		for id: String in by_hex[target]:
			var unit: Dictionary = units[id]
			if str(unit.get("side", "")) != "axis" or unit.get("combat") != true:
				continue
			defenders.append(id)
			if parent_id == "" and int(unit.get("printedRe", 0)) - int(unit.get("stepsLost", 0)) > 1 \
					and str(unit.get("combatClass", "")) == "other" \
					and data.view.breakdownParents.has(str(unit.get("definition", ""))):
				parent_id = id
		if defenders.is_empty() or parent_id == "":
			continue
		var attackers := []
		var attacker_hexes := {}
		for near: String in neighbors.get(target, []):
			for id: String in by_hex.get(near, []):
				var unit: Dictionary = units[id]
				if str(unit.get("side", "")) == "soviet" and unit.get("attackCapable") == true:
					attackers.append(id)
					attacker_hexes[near] = true
		if attackers.is_empty():
			continue
		var attacker_can := false
		for id: String in attackers:
			for raw: Variant in neighbors.get(str(units[id].get("hex", "")), []):
				if str(raw) != target:
					attacker_can = true
					break
			if attacker_can:
				break
		var defender_can := false
		for raw: Variant in neighbors.get(target, []):
			if not attacker_hexes.has(str(raw)):
				defender_can = true
				break
		if attacker_can and defender_can:
			return {"target": target, "attackers": attackers, "defenders": defenders,
				"defender_parent": parent_id}
	return {}