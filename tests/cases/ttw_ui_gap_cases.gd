extends RefCounted

## 2026-12-19 专规 UI 缺项：战役环形工事、08/09 超堆叠入口、桥头堡余量投影与终局壳。
## 规则条文：TTW 1.1b / OCS 16.0b–c、4.8a、4.3、5.0。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignHedgehogs := preload("res://works/third-winter/rules/campaign_hedgehogs.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignTurn := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/kirovograd_turn.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const TtwShell := preload("res://works/third-winter/view/ttw_shell.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_01 := "works/third-winter/data/packs/01-opening-data.json"
const BUNDLE_08 := "works/third-winter/data/packs/08-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	expect.call(TtwShell != null, "UI 壳脚本可编译（方面军边界入口/终局窗/桥头堡底行）")
	_campaign_hedgehog(expect)
	_scenario09_discard(expect)
	_scenario08_overstack_menu(expect)
	_bridgehead_status(expect)
	_shell_result_sheet(expect)


static func _campaign_hedgehog(expect: Callable) -> void:
	var bundle := ScorpionData.read_for(BUNDLE_01, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var created := Campaign.create_record(data.opening, 7.0, data)
	expect.call(created.ok, created.get("errorMessage", "01 开局可创建"))
	if not created.ok:
		return
	var state: Dictionary = created.value.state
	var hex_id := _free_hex(state, data)
	expect.call(hex_id != "", "01 地图上找到未被占用且有地形的格")
	if hex_id == "":
		return
	state["cursor"] = {"phase": "movement", "phasing": "soviet", "turn": 1}
	state["turn"] = 1
	state["movementSegment"] = "movement"
	state["groundMovement"] = {"moved": [], "zocNegated": []}
	state["supplyDumps"]["soviet"][hex_id] = 8
	state.opening.units["test-worker"] = {
		"side": "soviet", "combat": true, "mode": "combat", "hex": hex_id,
		"definition": "land:id:2070", "kind": "land", "mobility": "leg",
		"printedRe": 2, "printedSteps": 2, "currentRe": 2, "stepsLost": 0,
		"allowance": 3, "attackCapable": true, "actionRating": 3, "strength": 5,
		"abilities": [],
	}
	state.opening.hedgehogs = []
	var dump_id := "soviet:hex:%s" % hex_id
	# 侧栏/右键：本地 1 RE 静止战斗单位给出 8T 构筑行与免费拆除行（有工事时）。
	var options := CampaignHedgehogs.options(state, data, "soviet",
		{"unitId": "test-worker", "hex": hex_id})
	expect.call(not options.is_empty() and str((options[0] as Dictionary).label).begins_with("构筑环形工事"),
		"16.0b · 战役层给出构筑环形工事行")
	var build_action := _first_action(options, "build")
	expect.call(not build_action.is_empty(), "16.0b · 构筑行带 work-campaign-hedgehog/build")
	if build_action.is_empty():
		return
	build_action["payments"] = [{"dumpId": dump_id, "tokens": 8}]
	var built := Campaign.apply(state, "soviet", build_action, data)
	expect.call(built.ok, built.get("errorMessage", "16.0b · 8T 构筑经战役分发成功"))
	if not built.ok:
		return
	var after: Dictionary = built.value
	var entry: Variant = CampaignHedgehogs.current_hedgehog(after, hex_id)
	expect.call(entry is Dictionary and int((entry as Dictionary).level) == 1 \
		and str((entry as Dictionary).side) == "soviet", "16.0b · 构筑后 opening.hedgehogs 写入一级、本方")
	expect.call(int(after.supplyDumps.soviet.get(hex_id, 0)) == 0, "16.0b · 构筑扣除 8T")
	expect.call((after.groundMovement.moved as Array).has("test-worker"),
		"16.0b · 构筑后作业单位停止移动")
	# 同回合同一格不得再抬高；拆除免费且清掉工事。
	var second_state: Dictionary = built.value.duplicate(true)
	second_state.groundMovement.moved = []
	second_state.supplyDumps.soviet[hex_id] = 8
	var second := CampaignHedgehogs.apply(second_state, "soviet",
		{"type": CampaignHedgehogs.TYPE, "operation": "build", "hex": hex_id,
		 "unitIds": ["test-worker"], "payments": [{"dumpId": dump_id, "tokens": 8}]}, data)
	expect.call(not second.ok and str(second.get("errorCode")) == "hedgehog_once_per_turn",
		"16.0b · 同回合同格不得再构筑一级")
	var reduced := CampaignHedgehogs.apply(second_state, "soviet",
		{"type": CampaignHedgehogs.TYPE, "operation": "reduce", "hex": hex_id,
		 "unitIds": ["test-worker"], "payments": []}, data)
	expect.call(reduced.ok, reduced.get("errorMessage", "16.0c · 拆除免费"))
	if reduced.ok:
		var reduced_state: Dictionary = reduced.value
		expect.call(CampaignHedgehogs.current_hedgehog(reduced_state, hex_id) == null,
			"16.0c · 拆除一级降到 0 并从格上移除")
	# TTW 1.1b：构筑上限 Level-2，拆除只能降一级。
	var capped := state.duplicate(true)
	capped.opening.hedgehogs = [{"hex": hex_id, "side": "soviet", "level": 2}]
	var too_high := CampaignHedgehogs.apply(capped, "soviet",
		{"type": CampaignHedgehogs.TYPE, "operation": "build", "hex": hex_id,
		 "unitIds": ["test-worker"], "payments": [{"dumpId": dump_id, "tokens": 8}]}, data)
	expect.call(not too_high.ok and str(too_high.get("errorCode")) == "hedgehog_level",
		"TTW 1.1b · 环形工事不得构筑高于 Level-2")
	var cap_reduce := CampaignHedgehogs.apply(capped, "soviet",
		{"type": CampaignHedgehogs.TYPE, "operation": "reduce", "hex": hex_id,
		 "unitIds": ["test-worker"], "payments": []}, data)
	expect.call(cap_reduce.ok and int((CampaignHedgehogs.current_hedgehog(
		cap_reduce.value, hex_id) as Dictionary).level) == 1, "16.0c · 拆除只降一级（2→1）")
	# 敌军所在格不能作业；已移动单位不能再作业。
	var blocked := state.duplicate(true)
	blocked.opening.units["enemy"] = {"side": "axis", "combat": true, "hex": hex_id}
	var enemy_result := CampaignHedgehogs.apply(blocked, "soviet", build_action, data)
	expect.call(not enemy_result.ok and str(enemy_result.get("errorCode")) == "hedgehog_hex",
		"16.0b · 敌方格不能构筑环形工事")
	var moved_state := state.duplicate(true)
	moved_state.groundMovement.moved = ["test-worker"]
	var moved_result := CampaignHedgehogs.apply(moved_state, "soviet", build_action, data)
	expect.call(not moved_result.ok and str(moved_result.get("errorCode")) == "hedgehog_workers",
		"16.0b · 已移动单位不能作业")
	var wrong_phase := state.duplicate(true)
	wrong_phase.cursor.phase = "combat"
	var phase_result := CampaignHedgehogs.apply(wrong_phase, "soviet", build_action, data)
	expect.call(not phase_result.ok and str(phase_result.get("errorCode")) == "hedgehog_phase",
		"16.0b · 非本方移动阶段拒绝作业")


static func _scenario09_discard(expect: Callable) -> void:
	var state := {"kind": "campaign", "turn": 1,
		"cursor": {"phase": "movement", "phasing": "soviet", "turn": 1},
		"opening": {"units": {
			"a": _combat_unit("soviet", "D1.1", 8.0),
			"b": _combat_unit("soviet", "D1.1", 8.0),
		}}, "groundMovement": {"moved": []}}
	var outcome: Dictionary = CampaignTurn._apply_action(state, "soviet",
		{"type": CampaignMovement.TYPE_DISCARD_OVERSTACK, "unitId": "a"}, {})
	expect.call(outcome.ok, outcome.get("errorMessage", "4.8a · 09 分发可执行 eliminate-campaign-overstack"))
	if outcome.ok:
		var next: Dictionary = outcome.value
		expect.call(next.opening.units.a.get("deadPile") == true \
			and str(next.opening.units.a.get("hex", "x")) == "", "4.8a · 09 超堆叠单位进入死人堆")
		expect.call(next.opening.units.b.get("deadPile", false) == false,
			"4.8a · 09 未选单位仍在盘面")
	var wrong_phase := state.duplicate(true)
	wrong_phase.cursor.phase = "combat"
	var rejected: Dictionary = CampaignTurn._apply_action(wrong_phase, "soviet",
		{"type": CampaignMovement.TYPE_DISCARD_OVERSTACK, "unitId": "a"}, {})
	expect.call(not rejected.ok, "4.8a · 非移动阶段不走 09 超堆叠收口")


static func _scenario08_overstack_menu(expect: Callable) -> void:
	var bundle := ScorpionData.read_for(BUNDLE_08, "08-korsun-pocket")
	expect.call(bundle.ok, bundle.get("errorMessage", "08 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var state := {"kind": "playing", "victory": null,
		"turn": {"number": 4, "weather": {"ground": "freeze", "flight": "clear"},
			"step": {"kind": "player-turn"}},
		"cursor": {"turn": 4, "phase": "movement", "phasing": "soviet"},
		"moved": [], "dumps": {}, "hedgehogs": {},
		"units": {
			"u10": _combat_unit("soviet", "s16.02", 10.0),
			"u8": _combat_unit("soviet", "s16.02", 8.0),
			"u5": _combat_unit("soviet", "s16.02", 5.0),
		}}
	var menu := ScorpionView.menu_entries(state, "soviet", {"hex": "s16.02"}, data)
	var rows := _type_rows(menu, "reduce-overstack")
	expect.call(not rows.is_empty(), "4.8a · 08 移动阶段超堆叠格给出消灭组合行")
	var valid_combo := false
	for row: Dictionary in rows:
		for action: Dictionary in row.get("actions", []):
			var ids: Array = action.get("unitIds", [])
			var removed := 0.0
			for id: Variant in ids:
				removed += float(state.units[str(id)].printedRe)
			if ids.size() == 2 and removed >= 13.0 and removed <= 15.0:
				valid_combo = true
	expect.call(valid_combo, "4.8a · 08 组合一次消灭足够 RE 使该格回到 ≤10 RE")
	var reinforcement := state.duplicate(true)
	reinforcement.cursor.phase = "reinforcement"
	var reinforcement_rows := _type_rows(
		ScorpionView.menu_entries(reinforcement, "soviet", {"hex": "s16.02"}, data),
		"reduce-overstack")
	expect.call(reinforcement_rows.is_empty(), "13.6 · 08 增援阶段不给超堆叠消灭入口")


static func _bridgehead_status(expect: Callable) -> void:
	var data := {"view": {"firstTurn": {"date": "1944-01-01", "number": 1}, "scenario": {"turns": 10}}}
	var state := {"when": {"date": "1944-01-05"}, "weather": {"ground": "dry", "flight": "clear"},
		"turn": 3, "totalTurns": 10, "optionalRules": ["4.3"],
		"campaign": {"bridgehead": {"turn": 3, "re": 2.5}}}
	var status: Dictionary = DnieperView._status(state, data, "soviet", "移动")
	var bridgehead: Variant = status.get("bridgehead")
	expect.call(bridgehead is Dictionary and absf(float((bridgehead as Dictionary).get("remaining", 0.0)) - 3.5) < 0.001,
		"4.3 · 底行投影桥头堡本回合剩余 3.5 RE")
	expect.call(bridgehead is Dictionary and absf(float((bridgehead as Dictionary).get("limit", 0.0)) - 6.0) < 0.001,
		"4.3 · 桥头堡上限投影为 6 RE")
	var disabled := state.duplicate(true)
	disabled["optionalRules"] = []
	var none_status: Dictionary = DnieperView._status(disabled, data, "soviet", "移动")
	expect.call((none_status.get("bridgehead", {}) as Dictionary).is_empty(),
		"4.3 · 未启用可选规则 4.3 不显示桥头堡余量")


static func _shell_result_sheet(expect: Callable) -> void:
	var shell: Control = TtwShell.new()
	var sheet := PanelContainer.new()
	shell.add_child(sheet)
	shell.set("_sheet", sheet)
	shell.set("view", {"ended": true,
		"victory": {"winner": "soviet", "level": "major", "vp": 12, "turn": 4}})
	shell.call("_rebuild_sheet")
	expect.call(str(shell.get("_sheet_kind")) == "result" and bool(sheet.visible),
		"5.0 · 终局态固定打开结果窗")
	var texts: Array = []
	_collect_label_texts(sheet, texts)
	expect.call(texts.has("终局") and texts.has("5.0") and texts.has("苏联胜") and texts.has("大胜") and texts.has("苏联 +12"),
		"5.0 · 结果窗列出胜方、等级与 VP")
	shell.free()


static func _collect_label_texts(node: Node, out: Array) -> void:
	if node is Label:
		out.append((node as Label).text)
	for child: Node in node.get_children():
		_collect_label_texts(child, out)


static func _free_hex(state: Dictionary, data: Dictionary) -> String:
	var terrains: Dictionary = data.view.mapGraph.terrains
	var occupied := {}
	for id: String in state.opening.units:
		var unit: Dictionary = state.opening.units[id]
		if unit.get("deadPile") != true and str(unit.get("hex", "")) != "":
			occupied[str(unit.hex)] = true
	for side: String in ["soviet", "axis"]:
		for dumped: String in state.supplyDumps.get(side, {}):
			occupied[dumped] = true
	for hex: String in terrains:
		if not occupied.has(hex):
			return hex
	return ""


static func _first_action(options: Array, operation: String) -> Dictionary:
	for raw: Variant in options:
		var option: Dictionary = raw
		var action: Dictionary = option.get("action", {})
		if str(action.get("operation", "")) == operation:
			return action.duplicate(true)
	return {}


static func _type_rows(menu: Array, action_type: String) -> Array:
	var rows := []
	for raw: Variant in menu:
		var row: Dictionary = raw
		if row.get("actions") is Array:
			for action: Variant in row.actions:
				if action is Dictionary and str((action as Dictionary).get("type", "")) == action_type:
					rows.append(row)
					break
	return rows


static func _combat_unit(side: String, hex: String, printed_re: float) -> Dictionary:
	return {"side": side, "hex": hex, "combat": true, "mode": "combat",
		"printedRe": printed_re, "stepsLost": 0, "printedSteps": 4,
		"currentRe": printed_re, "definition": "test", "kind": "infantry",
		"mobility": "leg", "allowance": 3, "attackCapable": true, "strength": 5}