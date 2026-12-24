extends RefCounted

## 第三冬 02「诸神黄昏」/ 03「红色雷霆」的初设自由项走真实点击链路：
## `setup-choice-pick` 选中条目 → 在实测格心 `board-left` 落在候选格 → 条目账本与
## 盘面（补给账本 / 算子）同源写入；点非候选格不落位也不推进修订。
## 数据层一致性（catalog 与 setupChoices 同源）在 scenario_03_special_cases 里另行断言。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const CampaignSetupChoice := preload("res://works/third-winter/rules/campaign_setup_choice.gd")

const CASES := [
	{"scenario": "02-gotterdammerung", "pack": "works/third-winter/data/packs/02-opening-data.json"},
	{"scenario": "03-red-thunder", "pack": "works/third-winter/data/packs/03-opening-data.json"},
]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for raw: Variant in CASES:
		_click_case(ctx.expect, raw as Dictionary)
	# 03 的条目必须真落到盘上，名称/阵营/防御性由算子属性体现。
	_unit_case(expect)


static func _open(case: Dictionary) -> Dictionary:
	var bundle := ScorpionData.read_for(str(case.pack), str(case.scenario))
	if not bundle.ok:
		return {}
	var opened := LocalSession.open(bundle.value, 1.0)
	if not opened.ok:
		return {}
	return {"data": bundle.value, "session": opened.value}


## 初设阶段的镜头按"先确认哪一方"切换：把没有自由项的一方记为已确认，镜头交给另一方。
## 这是一次正常的初设推进，不走规则捷径——落位本身仍由点击链路与规则层校验。
static func _seat(session: RefCounted, side: String) -> bool:
	if str(session.call("_actor")) == side:
		return true
	var state: Dictionary = session._record.state
	var setup_row: Dictionary = state.get("setup", {}) if state.get("setup") is Dictionary else {}
	var done_value: Variant = setup_row.get("done", {})
	var done: Dictionary = done_value if done_value is Dictionary else {}
	var other := "axis" if side == "soviet" else "soviet"
	done[other] = true
	done[side] = false
	setup_row["done"] = done
	state["setup"] = setup_row
	session._shown = session.project(side)
	return str(session.call("_actor")) == side


static func _click_case(expect: Callable, case: Dictionary) -> void:
	var opened := _open(case)
	var label := str(case.scenario)
	expect.call(not opened.is_empty(), "%s 会话可开局" % label)
	if opened.is_empty():
		return
	var data: Dictionary = opened.data
	var session: RefCounted = opened.session
	var state: Dictionary = session._record.state
	var side := "soviet" if not (CampaignSetupChoice.choices_for(state, "soviet") as Array).is_empty() else "axis"
	expect.call(_seat(session, side), "%s 镜头可交到有初设自由项的席位 %s" % [label, side])
	state = session._record.state
	var choices: Array = CampaignSetupChoice.choices_for(state, side)
	expect.call(not choices.is_empty(), "%s 席位 %s 有初设自由项" % [label, side])
	if choices.is_empty():
		return
	var choice: Dictionary = choices[0]
	var choice_id := str(choice.get("id", ""))
	var candidates: Array = CampaignSetupChoice.candidates(state, choice)
	expect.call(not candidates.is_empty(), "%s 条目 %s 有候选格" % [label, choice_id])
	if candidates.is_empty():
		return
	var layout: Dictionary = data.view.get("hexLayout", {}).get("hexes", {})
	var pick: Dictionary = session.dispatch({"kind": "setup-choice-pick", "choiceId": choice_id})
	expect.call(pick.ok, "%s 可选中初设条目" % label)
	# 非候选格：既不落位，也不推进修订。
	var stray := ""
	for raw_hex: Variant in (data.get("hexIds", []) as Array):
		if not candidates.has(str(raw_hex)) and layout.has(str(raw_hex)):
			stray = str(raw_hex)
			break
	if stray != "":
		var revision := int(session.revision())
		var center: Array = layout[stray]
		session.dispatch({"kind": "board-left", "x": float(center[0]), "y": float(center[1])})
		var after: Dictionary = session._record.state
		expect.call(CampaignSetupChoice.placed_for(after, choice_id).is_empty() and session.revision() == revision,
			"%s 点非候选格不落位" % label)
	var target := str(candidates[0])
	var spot: Array = layout.get(target, [])
	expect.call(spot.size() == 2, "%s 候选格 %s 有实测格心" % [label, target])
	if spot.size() != 2:
		return
	var entry_side := str(choice.get("side", ""))
	var kind := str(choice.get("kind", ""))
	# 候选格上可能已有初设 dump，落位只做增量，断言按差值核对。
	var dumps_before: Dictionary = session._record.state.get("supplyDumps", {})
	var tokens_before := int(((dumps_before.get(entry_side, {}) as Dictionary) if dumps_before.get(entry_side) is Dictionary else {}).get(target, 0))
	session.dispatch({"kind": "setup-choice-pick", "choiceId": choice_id})
	var clicked: Dictionary = session.dispatch({"kind": "board-left", "x": float(spot[0]), "y": float(spot[1])})
	expect.call(clicked.ok, "%s 初设条目可点格落位" % label)
	if not clicked.ok:
		return
	var next: Dictionary = session._record.state
	var records: Array = CampaignSetupChoice.placed_for(next, choice_id)
	expect.call(records.size() == 1 and str((records[0] as Dictionary).get("hex", "")) == target,
		"%s 条目账本记下 %s" % [label, target])
	match kind:
		"supply":
			var tokens := int(choice.get("tokensPerPlacement", 4))
			var ledger: Dictionary = (next.get("supplyDumps", {}) as Dictionary).get(entry_side, {})
			var tokens_after := int((ledger as Dictionary).get(target, 0))
			expect.call(tokens_after == tokens_before + tokens,
				"%s 补给条目落位后账本 +%dT（%d→%d）" % [label, tokens, tokens_before, tokens_after])
		"unit", "transport":
			var unit_id := str((records[0] as Dictionary).get("unitId", ""))
			var units: Dictionary = (next.get("opening", {}) as Dictionary).get("units", {})
			expect.call(unit_id != "" and units.has(unit_id)
				and str((units[unit_id] as Dictionary).get("hex", "")) == target,
				"%s 算子条目落位后写进初设算子表" % label)
		"hedgehog":
			var found := false
			for raw_hg: Variant in ((next.get("opening", {}) as Dictionary).get("hedgehogs", []) as Array):
				if raw_hg is Dictionary and str((raw_hg as Dictionary).get("hex", "")) == target \
						and str((raw_hg as Dictionary).get("side", "")) == str(choice.get("side", "")):
					found = true
			expect.call(found, "%s 工事条目落位后写进初设工事表" % label)


static func _unit_case(expect: Callable) -> void:
	var opened := _open(CASES[1])
	expect.call(not opened.is_empty(), "03 会话可开局（初设条目）")
	if opened.is_empty():
		return
	var data: Dictionary = opened.data
	var session: RefCounted = opened.session
	expect.call(_seat(session, "soviet"), "03 镜头可交到苏军初设席位")
	var state: Dictionary = session._record.state
	var choices: Array = CampaignSetupChoice.choices_for(state, "soviet")
	expect.call(choices.size() == 1 and str((choices[0] as Dictionary).get("definition", "")) == "land:id:2456",
		"03 苏军初设条目为 Sov 76 AA Div")
	if choices.is_empty():
		return
	var choice: Dictionary = choices[0]
	var target := str((CampaignSetupChoice.candidates(state, choice) as Array)[0])
	var spot: Array = data.view.get("hexLayout", {}).get("hexes", {}).get(target, [])
	if spot.size() != 2:
		expect.call(false, "03 Sov 76 AA Div 候选格有格心")
		return
	session.dispatch({"kind": "setup-choice-pick", "choiceId": str(choice.get("id", ""))})
	session.dispatch({"kind": "board-left", "x": float(spot[0]), "y": float(spot[1])})
	var next: Dictionary = session._record.state
	var record: Dictionary = (CampaignSetupChoice.placed_for(next, str(choice.get("id", ""))) as Array)[0]
	var unit_id := str(record.get("unitId", ""))
	var unit: Dictionary = (next.get("opening", {}) as Dictionary).get("units", {}).get(unit_id, {})
	expect.call(str(unit.get("definition", "")) == "land:id:2456" and str(unit.get("side", "")) == "soviet"
		and str(unit.get("hex", "")) == target,
		"03 点格后 Sov 76 AA Div 以苏方身份落在 %s" % target)
	expect.call(bool(unit.get("combat", false)) == true and bool(unit.get("attackCapable", true)) == false,
		"03 Sov 76 AA Div 按印刷防御性取值（可受击不可主动进攻）")
