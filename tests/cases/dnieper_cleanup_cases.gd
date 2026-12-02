extends RefCounted

## 剧本 01 进击收口 → 清整 → 换手/下一回合的最小闭环（OCS 2.2 H、13.8、12.5b）。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignVictory := preload("res://works/third-winter/rules/campaign_victory.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 清整数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _record(data)
	record.state.lateTurnSegment = "movement"
	var early := _submit(record, data, "soviet", {"type": "complete-campaign-exploitation"})
	expect.call(not early.ok and early.errorCode == "campaign_exploitation_segment_open",
		"进击还在移动段时不能收口")
	record.state.lateTurnSegment = "ground-combat"
	var wrong := _submit(record, data, "axis", {"type": "complete-campaign-exploitation"})
	expect.call(not wrong.ok and wrong.errorCode == "campaign_exploitation_wrong_side",
		"非行动方不能结束进击")

	var probe := _first_unit(record.state, "soviet")
	record.state.opening.units[probe]["disorganized"] = true
	record.state.opening.units[probe]["fueled"] = true
	var closed := _submit(record, data, "soviet", {"type": "complete-campaign-exploitation"})
	expect.call(closed.ok, closed.get("errorMessage", "进击地面段可收口进清整"))
	if not closed.ok:
		return
	record = closed.value.record
	expect.call(str(record.state.cursor.phase) == "cleanup", "进击收口进入清整")
	expect.call(not record.state.has("lateTurnSegment"), "清整没有回合末环节")
	expect.call(not record.state.has("combatTargets"), "清整前清空攻击记录")
	expect.call(bool(record.state.opening.units[probe].get("disorganized", false)),
		"DG 保留到清整收口才解除")
	var view := DnieperView.project(record, {}, data, "soviet")
	expect.call(str(view.get("phase", "")) == "清整", "轴心视角前显示清整阶段")
	expect.call(_has_action(view, "complete-campaign-cleanup"), "清整给出换手入口")
	var observer := DnieperView.project(record, {}, data, "axis")
	expect.call(not _has_action(observer, "complete-campaign-cleanup"), "非行动方没有清整入口")

	var advanced := _submit(record, data, "soviet", {"type": "complete-campaign-cleanup"})
	expect.call(advanced.ok, advanced.get("errorMessage", "苏军先手后换轴心行动"))
	if not advanced.ok:
		return
	record = advanced.value.record
	expect.call(str(record.state.cursor.phase) == "aircraft-refit", "换手从第二玩家飞机整备开始")
	expect.call(str(record.state.cursor.phasing) == "axis", "苏军先手后轮到轴心")
	expect.call(int(record.state.turn) == 1, "同一回合内不翻回合")
	expect.call(not record.state.opening.units[probe].has("fueled"), "清整清掉本方油料标记")
	expect.call(not record.state.opening.units[probe].has("disorganized"), "清整解除本方 DG")

	var date_before := str(record.state.get("when", {}).get("date", ""))
	record.state.cursor = {"first": "soviet", "phasing": "axis", "phase": "cleanup"}
	var next_turn := _submit(record, data, "axis", {"type": "complete-campaign-cleanup"})
	expect.call(next_turn.ok, next_turn.get("errorMessage", "轴心后手收口进下一回合"))
	if next_turn.ok:
		record = next_turn.value.record
		expect.call(int(record.state.turn) == 2, "轴心后手收口翻到第 2 回合")
		expect.call(str(record.state.cursor.phasing) == "soviet", "新回合仍由苏军先手")
		expect.call(str(record.state.cursor.phase) == "pre-turn"
			and str(record.state.cursor.segment) == "weather", "新回合从天气判定开始")
		expect.call(str(record.state.get("when", {}).get("date", "")) != date_before,
			"新游戏回合推进日期")
		expect.call(not record.state.has("weather"), "新回合作废上一回合天气")
	_check_poltava_vp(expect, data)
	_check_city_vp(expect, data)
	_check_map_edge_vp(expect, data)
	_check_sudden_with_city(expect, data)


static func _check_poltava_vp(expect: Callable, data: Dictionary) -> void:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var record: Dictionary = created.value
	var state: Dictionary = record.state
	state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "cleanup"}
	state.turn = 4
	state.when.date = "1943-10-05"
	state.opening.units["test:poltava"] = {"side": "axis", "combat": true, "hex": "B41.6"}
	var action := {"type": "complete-campaign-cleanup"}
	var done := _submit(record, data, "soviet", action)
	expect.call(done.ok, done.get("errorMessage", "苏军清整结算波尔塔瓦"))
	if not done.ok:
		return
	var after: Dictionary = done.value.record.state
	var vp: Dictionary = after.campaign.vp
	expect.call(vp.sources.size() == 14 and vp.score == -1 and vp.ledger.size() == 1
		and vp.ledger[0].source == "occupation_timed", "VP 账本读取来源并记波尔塔瓦 −1")
	after.cursor = {"first": "soviet", "phasing": "soviet", "phase": "cleanup"}
	var repeat := _submit(done.value.record, data, "soviet", action)
	expect.call(repeat.ok and repeat.value.record.state.campaign.vp.score == -1,
		"单次来源重复进入窗口也只记一次")
	state.campaign.vp.score = -1
	var sudden := _submit(record, data, "soviet", action)
	expect.call(sudden.ok and sudden.value.record.state.victory.winner == "axis"
		and sudden.value.record.state.victory.vp == -2,
		"清整记分触发立即突然死亡")


## TTW SR §5.0a：终局控制五城；多格城市须全部归苏军，单城只记一次。
static func _check_city_vp(expect: Callable, data: Dictionary) -> void:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var state: Dictionary = created.value.state
	state.opening.hexControl = {}
	var base := CampaignVictory.score(state)
	CampaignVictory.settle_end(state, data)
	expect.call(CampaignVictory.score(state) == base, "无城市控制时终局不加分")
	var kiev: Array = []
	var cities: Dictionary = data.view.mapGraph.cities
	for hex: String in cities:
		if str((cities[hex] as Dictionary).get("name", "")) == "Kiev":
			kiev.append(hex)
	expect.call(kiev.size() == 5, "基辅聚合出五格")
	for index: int in range(4):
		state.opening.hexControl[kiev[index]] = "soviet"
	CampaignVictory.settle_end(state, data)
	expect.call(CampaignVictory.score(state) == base, "基辅只控四格不算控制")
	state.opening.hexControl[kiev[4]] = "soviet"
	CampaignVictory.settle_end(state, data)
	expect.call(CampaignVictory.score(state) == base + 2, "基辅五格全控记 +2")
	for city: String in ["Odessa", "Uman", "Vinnitsa", "Tarnopol"]:
		for hex: String in cities:
			if str((cities[hex] as Dictionary).get("name", "")) == city:
				state.opening.hexControl[hex] = "soviet"
	CampaignVictory.settle_end(state, data)
	expect.call(CampaignVictory.score(state) == base + 10, "五城全控共 +10")


## TTW SR §5.0a：同一坦克/机械化军在 A1.18–A1.35 或 C13.01–C19.01 合计 ≥4 RE。
static func _check_map_edge_vp(expect: Callable, data: Dictionary) -> void:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var state: Dictionary = created.value.state
	var ids: Array = []
	for id: String in state.opening.units:
		var unit: Variant = state.opening.units[id]
		if unit is Dictionary and str((unit as Dictionary).get("side", "")) == "soviet" \
				and str((unit as Dictionary).get("formation", "")) == "1.Gd Mech":
			ids.append(id)
	expect.call(ids.size() >= 4, "1.Gd Mech 有至少四枚单位")
	for index: int in range(3):
		state.opening.units[ids[index]].hex = "A1.%d" % (18 + index)
		state.opening.units[ids[index]].currentRe = 1
	CampaignVictory.settle_cleanup(state, "soviet", data)
	expect.call(CampaignVictory.score(state) == 0, "三 RE 在边缘不记分")
	state.opening.units[ids[3]].hex = "A1.21"
	state.opening.units[ids[3]].currentRe = 1
	CampaignVictory.settle_cleanup(state, "soviet", data)
	expect.call(CampaignVictory.score(state) == 2, "四 RE 在 A 边记 +2")
	state.opening.units[ids[0]].hex = "C13.1"
	CampaignVictory.settle_cleanup(state, "soviet", data)
	expect.call(CampaignVictory.score(state) == 2, "挪走一枚后不足四 RE，不再记分")
	var cids: Array = []
	for id: String in state.opening.units:
		var unit: Variant = state.opening.units[id]
		if unit is Dictionary and str((unit as Dictionary).get("side", "")) == "soviet" \
				and str((unit as Dictionary).get("formation", "")) == "10.Tk":
			cids.append(id)
	expect.call(cids.size() >= 4, "10.Tk 有至少四枚单位")
	for index: int in range(4):
		state.opening.units[cids[index]].hex = "C%d.1" % (13 + index)
		state.opening.units[cids[index]].currentRe = 1
	CampaignVictory.settle_cleanup(state, "soviet", data)
	expect.call(CampaignVictory.score(state) == 4, "四 RE 在 C 边再记 +2")


## TTW §5.0b/§5.0a：sudden death 只看当时分数，城市分只在第 63 回合正常收口结算。
static func _check_sudden_with_city(expect: Callable, data: Dictionary) -> void:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "cleanup"}
	record.state.opening.hexControl["A58.1"] = "soviet"
	record.state.campaign.vp.score = 15
	var done := _submit(record, data, "soviet", {"type": "complete-campaign-cleanup"})
	expect.call(done.ok, done.get("errorMessage", "城市分不进 sudden 判定"))
	if not done.ok:
		return
	var after: Dictionary = done.value.record.state
	expect.call(str(after.cursor.get("phase", "")) != "ended"
		and int(after.campaign.vp.score) == 15,
		"15 分 + 乌曼 +2 不触发 sudden，城市分留到终局")
	var back: Dictionary = Campaign.create_record(data.opening, 9.0, data).value
	var bstate: Dictionary = back.state
	bstate.cursor = {"first": "soviet", "phasing": "soviet", "phase": "cleanup"}
	bstate.campaign.vp.score = -2
	for hex: String in ["B3.24", "B4.23", "B4.24", "B5.24", "B6.23"]:
		bstate.opening.hexControl[hex] = "soviet"
	var flipped := _submit(back, data, "soviet", {"type": "complete-campaign-cleanup"})
	expect.call(flipped.ok, flipped.get("errorMessage", "−2 触发轴心突然死亡"))
	if flipped.ok:
		var bafter: Dictionary = flipped.value.record.state
		expect.call(int(bafter.victory.get("vp", 0)) == -2
			and str(bafter.victory.get("winner", "")) == "axis",
			"sudden 记录触发时的分数，不叠加城市分")


static func _record(data: Dictionary) -> Dictionary:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "exploitation"}
	record.state.lateTurnSegment = "ground-combat"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _first_unit(state: Dictionary, side: String) -> String:
	for id: String in state.opening.units:
		if str(state.opening.units[id].get("hex", "")) != "" \
				and str(state.opening.units[id].get("side", "")) == side:
			return id
	return ""


static func _submit(record: Dictionary, data: Dictionary, seat: String, action: Dictionary) -> Dictionary:
	return Campaign.submit(record, seat, {"id": "late-%d-%s" % [int(record.revision), str(action.type)],
		"expectedRevision": int(record.revision), "action": action}, data)


static func _find_axis_move(state: Dictionary, data: Dictionary) -> Dictionary:
	var neighbors: Dictionary = data.view.get("mapGraph", {}).get("neighbors", {})
	for id: String in state.opening.units:
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != "axis" or str(unit.get("hex", "")) == "" \
				or unit.get("combat") != true or not (str(unit.get("kind", "")) in ["land", "hq"]):
			continue
		for raw: Variant in neighbors.get(str(unit.hex), []):
			var to := str(raw)
			if CampaignMovement.check(state, "axis", id, [to], data).ok:
				return {"unitId": id, "hex": to}
	return {}


static func _has_action(view: Dictionary, kind: String) -> bool:
	for row: Dictionary in view.get("actions", []):
		for action: Dictionary in row.get("actions", []):
			if str(action.get("type", "")) == kind:
				return true
	return false
