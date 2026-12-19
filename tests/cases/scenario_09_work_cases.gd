extends RefCounted

## TTW S09 基洛沃格勒装甲防御 — 作品层接线用例。
## 覆盖：原生初设记录、八步初设计划（放置/抽签/确认）、首回合规定天气、会话分支与菜单声明。

const KirovogradMatch := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/kirovograd_match.gd")
const KirovogradOpening := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/opening.gd")
const KirovogradView := preload("res://scripts/view/kirovograd_view.gd")
const SupplyStage := preload("res://works/third-winter/rules/campaign_supply_stage.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Stacking := preload("res://scripts/rules/series/stacking.gd")
const NativeStore := preload("res://scripts/session/native_store.gd")
const Objectives := preload("res://works/third-winter/rules/scenario_objectives.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const WorksCatalog := preload("res://scripts/session/works_catalog.gd")

const S09 := "09-kirovograd-armor-defense"
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_opening(expect)
	_test_setup_flow(expect)
	_test_setup_reserve_ui(expect)
	_test_first_turn(expect)
	_test_view(expect)
	_test_session_branch(expect)
	_test_declarations(expect)
	_test_turn_flow(expect)
	_test_supply(expect)
	_test_late_turn(expect)
	_test_ground_combat(expect)
	_test_fixed_supply(expect)
	_test_artillery_and_air_support(expect)
	_test_air_flak(expect)
	_test_air_weather(expect)
	_test_arrival_placement(expect)
	_test_overstack_close(expect)


static func _unit(definition: String, side: String, hex: String) -> Dictionary:
	return {"definition": definition, "side": side, "kind": "land", "hex": hex, "combat": true,
		"mobility": "leg", "allowance": 4, "printedRe": 2, "currentRe": 2, "actionRating": 3,
		"strength": 4, "stepsLost": 0, "mode": "combat"}


static func _facts() -> Dictionary:
	var placed := _unit("land:id:1", "axis", "D10.30")
	var available := _unit("land:id:2", "axis", "")
	available.hex = ""
	var soviet := _unit("land:id:3", "soviet", "D14.30")
	var alert := _unit("land:id:4013", "axis", "")
	alert.hex = ""
	return {
		"scenarioId": S09,
		"rulesVersion": "4.3",
		"requiredSeriesRules": [],
		"opening": {
			"units": {"u-axis": placed, "u-sov": soviet},
			"availableUnits": {"u-place": available},
			"pieces": [],
			"dumps": {"supply:axis:D5.23": {"side": "axis", "tokens": 4, "location": "on-map", "hex": "D5.23"}},
			"alertPool": [{"id": "09:alert:land:id:4013:1", "definition": "land:id:4013"}],
			"alertProfiles": {"land:id:4013": alert},
			"weather": {"ground": "freeze", "flight": "limited"},
			"first": "soviet",
			"dates": ["1944-01-05", "1944-01-08", "1944-01-12", "1944-01-15", "1944-01-19"],
		},
		"setup": {
			"order": ["axis", "soviet"],
			"kirovogradHex": "D16.28",
			"steps": [
				{"id": "place:u-place", "side": "axis", "kind": "place", "counterId": "u-place",
					"destinations": ["D10.30", "D11.30"]},
				{"id": "draw:1", "side": "axis", "kind": "draw", "count": 1, "hex": "D5.23"},
				{"id": "confirm:axis", "side": "axis", "kind": "confirm"},
				{"id": "confirm:soviet", "side": "soviet", "kind": "confirm"},
			],
		},
		"hexIds": ["D10.30", "D11.30", "D14.30", "D5.23", "D16.28"],
		"deployment": {"airBases": []},
		"view": {
			"scenario": {"title": "基洛沃格勒装甲防御", "turns": 5, "maps": "D 图 1.23–31.35", "first": "soviet"},
			"dates": ["1944-01-05", "1944-01-08", "1944-01-12", "1944-01-15", "1944-01-19"],
			"catalog": {"definitions": {
				"land:id:1": {"name": "Axis 1", "side": "axis", "kind": "land", "re": 2, "faces": {}},
				"land:id:2": {"name": "Axis 2", "side": "axis", "kind": "land", "re": 2, "faces": {}},
				"land:id:3": {"name": "Sov 3", "side": "soviet", "kind": "land", "re": 2, "faces": {}},
				"land:id:4013": {"name": "Ge Alert", "side": "axis", "kind": "land", "re": 1, "faces": {}},
			}, "markers": {}},
			"hexLayout": {"scale": 1.0, "radius": 40.0, "width": 800, "height": 600,
				"hexes": {"D10.30": [100, 100], "D11.30": [180, 100], "D14.30": [420, 100],
					"D5.23": [60, 40], "D16.28": [520, 180]}},
			"model": {"width": 800, "height": 600, "map": "", "imageDirectory": "", "boxes": []},
		},
	}


static func _submit(record: Dictionary, seat: String, action: Dictionary, data: Dictionary, id: String) -> Dictionary:
	return KirovogradMatch.submit(record, seat,
		{"id": id, "expectedRevision": record.revision, "action": action}, data)


static func _test_opening(expect: Callable) -> void:
	var facts: Dictionary = _facts()
	var opened: Dictionary = KirovogradOpening.create_record(facts, 21.0)
	expect.call(opened.ok, "09 初设记录可创建")
	if not opened.ok:
		return
	expect.call(str(opened.value.state.kind) == "setup", "09 初设从 setup 开始")
	expect.call(str(opened.value.state.opening.seat) == "axis", "09 轴心先初设")
	var wrong: Dictionary = _submit(opened.value, "soviet", {"type": "setup-confirm", "stepId": "confirm:axis"}, facts, "wrong")
	expect.call(str(wrong.get("errorCode", "")) == "wrong_actor", "09 拒绝非当前初设方")


static func _test_setup_flow(expect: Callable) -> void:
	var facts: Dictionary = _facts()
	var record: Dictionary = KirovogradOpening.create_record(facts, 21.0).value
	var bad: Dictionary = _submit(record, "axis", {"type": "setup-place", "stepId": "place:u-place", "hex": "D16.28"}, facts, "bad-hex")
	expect.call(str(bad.get("errorCode", "")) == "invalid_destination", "09 拒绝非候选到达格")
	var placed: Dictionary = _submit(record, "axis", {"type": "setup-place", "stepId": "place:u-place", "hex": "D11.30"}, facts, "place")
	expect.call(placed.ok, "09 轴心可按候选格放置初设单位")
	record = placed.value.record
	expect.call(str(record.state.opening.units.get("u-place", {}).get("hex", "")) == "D11.30",
		"09 放置后单位进入盘面格")
	var drawn: Dictionary = _submit(record, "axis", {"type": "setup-draw", "stepId": "draw:1"}, facts, "draw")
	expect.call(drawn.ok, "09 轴心可抽取警戒营")
	record = drawn.value.record
	expect.call(record.state.opening.drawnAlerts.size() == 1, "09 抽签记录一枚警戒营")
	var axis_done: Dictionary = _submit(record, "axis", {"type": "setup-confirm", "stepId": "confirm:axis"}, facts, "confirm-axis")
	expect.call(axis_done.ok, "09 轴心结束初设")
	expect.call(str(axis_done.value.record.state.opening.seat) == "soviet", "09 轴心结束后轮到苏军")
	var started: Dictionary = _submit(axis_done.value.record, "soviet", {"type": "setup-confirm", "stepId": "confirm:soviet"}, facts, "confirm-soviet")
	expect.call(started.ok, "09 苏军结束初设后进入首回合")
	expect.call(started.ok and str(started.value.record.state.kind) == "playing", "09 初设完成后状态为 playing")


## 09 确认步的预备标记：脚本化初设没有 cursor.phase，也要能通过会话入口开关并点算子标记。
static func _setup_mode_row(menu_view: Dictionary, mode: String) -> Dictionary:
	for raw: Variant in menu_view.get("menu", []):
		if not raw is Dictionary or str((raw as Dictionary).get("group", "")) != "模式改变":
			continue
		var row: Dictionary = raw
		for action: Variant in row.get("actions", []):
			if action is Dictionary and str((action as Dictionary).get("type", "")) == "set-campaign-mode" \
					and str((action as Dictionary).get("mode", "")) == mode:
				return row
	return {}


static func _test_setup_reserve_ui(expect: Callable) -> void:
	var facts: Dictionary = _facts()
	facts["workId"] = "third-winter"
	facts["scenarioId"] = S09
	var opened: Dictionary = LocalSession.open(facts, 21.0)
	expect.call(opened.ok, "09 初设模式夹具可开会话")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var placed: Dictionary = session.dispatch({"kind": "command",
		"action": {"type": "setup-place", "stepId": "place:u-place", "hex": "D10.30"}})
	expect.call(placed.ok, "09 初设模式流程：轴心放置")
	var early_menu: Dictionary = session.dispatch({"kind": "board-menu", "x": 420.0, "y": 100.0,
		"revision": int(session.revision())})
	expect.call(early_menu.ok and (early_menu.value.get("menu", []) as Array).is_empty(),
		"09 放位步骤右键不出初设模式")
	var drawn: Dictionary = session.dispatch({"kind": "command",
		"action": {"type": "setup-draw", "stepId": "draw:1"}})
	expect.call(drawn.ok, "09 初设模式流程：轴心抽签")
	var axis_done: Dictionary = session.dispatch({"kind": "command",
		"action": {"type": "setup-confirm", "stepId": "confirm:axis"}})
	expect.call(axis_done.ok, "09 初设模式流程：轴心确认")
	var view: Dictionary = session.view()
	var setup_info: Dictionary = view.get("setupInfo", {}) if view.get("setupInfo") is Dictionary else {}
	expect.call(not setup_info.has("reserveMode"), "09 初设窗不再投射纸质预备卡选格态")
	var menu: Dictionary = session.dispatch({"kind": "board-menu", "x": 420.0, "y": 100.0,
		"revision": int(session.revision())})
	expect.call(menu.ok, menu.get("errorMessage", "09 确认步右键可出菜单"))
	var reserve_row := _setup_mode_row(menu.value, "reserve")
	expect.call(not reserve_row.is_empty() and str(reserve_row.get("label", "")) == "初设设为预备",
		"09 确认步右键有「模式改变」初设设为预备")
	if not reserve_row.is_empty():
		var marked: Dictionary = session.dispatch({"kind": "apply", "key": str(reserve_row.key)})
		expect.call(marked.ok, marked.get("errorMessage", "09 确认步可右键设预备"))
		expect.call(session.state().get("opening", {}).get("units", {}).get("u-sov", {}).has("reserve"),
			"09 右键设预备后 u-sov 带 reserve 标记")
	var combat_menu: Dictionary = session.dispatch({"kind": "board-menu", "x": 420.0, "y": 100.0,
		"revision": int(session.revision())})
	var cleared_row := _setup_mode_row(combat_menu.value, "combat")
	expect.call(not cleared_row.is_empty() and str(cleared_row.get("label", "")) == "初设设为战斗",
		"09 预备算子右键列初设设为战斗")
	if not cleared_row.is_empty():
		var cleared: Dictionary = session.dispatch({"kind": "apply", "key": str(cleared_row.key)})
		expect.call(cleared.ok and not session.state().get("opening", {}).get("units", {}).get("u-sov", {}).has("reserve"),
			"09 右键设战斗移除预备")
	var move_menu: Dictionary = session.dispatch({"kind": "board-menu", "x": 420.0, "y": 100.0,
		"revision": int(session.revision())})
	var move_row := _setup_mode_row(move_menu.value, "move")
	expect.call(not move_row.is_empty(), "09 初设右键列初设设为移动")
	if not move_row.is_empty():
		var moved: Dictionary = session.dispatch({"kind": "apply", "key": str(move_row.key)})
		expect.call(moved.ok and str(session.state().opening.units.get("u-sov", {}).get("mode", "")) == "move",
			"09 右键可设移动模式")
	var reserve_move_menu: Dictionary = session.dispatch({"kind": "board-menu", "x": 420.0, "y": 100.0,
		"revision": int(session.revision())})
	var reserve_move_row := _setup_mode_row(reserve_move_menu.value, "reserve")
	if not reserve_move_row.is_empty():
		var reserved: Dictionary = session.dispatch({"kind": "apply", "key": str(reserve_move_row.key)})
		var unit_now: Dictionary = session.state().opening.units.get("u-sov", {})
		expect.call(reserved.ok and bool(unit_now.get("reserve", false)) and str(unit_now.get("mode", "")) == "move",
			"09 预备保持当前移动面")
	var confirm_menu: Dictionary = session.dispatch({"kind": "board-menu", "x": 420.0, "y": 100.0,
		"revision": int(session.revision())})
	var back_row := _setup_mode_row(confirm_menu.value, "combat")
	if not back_row.is_empty():
		session.dispatch({"kind": "apply", "key": str(back_row.key)})
	var confirmed: Dictionary = session.dispatch({"kind": "command",
		"action": {"type": "setup-confirm", "stepId": "confirm:soviet"}})
	expect.call(confirmed.ok and str(session.state().get("kind", "")) == "playing",
		"09 苏军确认步可完成初设")


static func _test_first_turn(expect: Callable) -> void:
	var facts: Dictionary = _facts()
	var record: Dictionary = KirovogradOpening.create_record(facts, 21.0).value
	for step: Dictionary in facts.setup.steps:
		var action := {}
		match str(step.kind):
			"place":
				action = {"type": "setup-place", "stepId": step.id, "hex": step.destinations[0]}
			"draw":
				action = {"type": "setup-draw", "stepId": step.id}
			_:
				action = {"type": "setup-confirm", "stepId": step.id}
		var outcome: Dictionary = _submit(record, str(step.side), action, facts, str(step.id))
		expect.call(outcome.ok, "09 初设步骤可执行 · %s" % step.id)
		if not outcome.ok:
			return
		record = outcome.value.record
	var draws_before: int = int(record.state.rng.drawCount)
	var weather: Dictionary = _submit(record, "soviet", {"type": "determine-campaign-weather"}, facts, "weather")
	expect.call(weather.ok, "09 首回合可确定规定天气")
	if not weather.ok:
		return
	record = weather.value.record
	expect.call(str(record.state.weather.ground) == "freeze" and str(record.state.weather.flight) == "limited",
		"09 首回合天气为封冻/有限飞行")
	expect.call(str(record.state.cursor.phase) == "aircraft-refit", "09 规定天气后进入飞机整备")
	expect.call(int(record.state.rng.drawCount) == draws_before, "09 规定天气不消耗随机抽取")
	expect.call(int(record.state.totalTurns) == 5, "09 回合数为 5")


static func _test_view(expect: Callable) -> void:
	var facts: Dictionary = _facts()
	var record: Dictionary = KirovogradOpening.create_record(facts, 21.0).value
	var view: Dictionary = KirovogradView.project(record, {}, facts, "axis")
	expect.call(str(view.get("actor", "")) == "axis", "09 初设投影行动方为轴心")
	expect.call(str(view.get("phaseId", "")) == "setup", "09 初设投影阶段为 setup")
	var setup_info: Dictionary = view.get("setupInfo", {}) if view.get("setupInfo") is Dictionary else {}
	expect.call(bool(setup_info.get("scripted", false)) and str(setup_info.get("stepKind", "")) == "place",
		"09 初设投影给出脚本化初设面板")
	var current_card: Dictionary = setup_info.get("currentCard", {}) if setup_info.get("currentCard") is Dictionary else {}
	expect.call(str(current_card.get("id", "")) == "u-place", "09 初设面板带当前待放算子卡")
	expect.call((view.get("actions", []) as Array).is_empty(), "09 初设不再用右栏行列候选格")
	var other_view: Dictionary = KirovogradView.project(record, {}, facts, "soviet")
	expect.call(other_view.get("setupInfo", {}).is_empty() and (other_view.get("actions", []) as Array).is_empty(),
		"09 非当前初设方不显示初设操作")
	expect.call(view.has("frame") and view.frame.has("mapStacks"), "09 初设投影带地图叠层")


static func _test_session_branch(expect: Callable) -> void:
	var facts: Dictionary = _facts()
	facts["workId"] = "third-winter"
	facts["scenarioId"] = S09
	var opened: Dictionary = LocalSession.open(facts, 21.0)
	expect.call(opened.ok, "09 会话分支可打开")
	if not opened.ok:
		return
	var view: Dictionary = opened.value.view()
	expect.call(str(view.get("actor", "")) == "axis", "09 会话投影行动方为轴心")
	var command: Dictionary = opened.value.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "setup-place", "stepId": "place:u-place", "hex": "D10.30"}})
	expect.call(command.ok, "09 会话可提交初设放置")
	var placed := false
	for row: Dictionary in (command.value.get("roster", []) as Array):
		if str(row.get("id", "")) == "u-place" and str(row.get("hex", "")) == "D10.30":
			placed = true
	expect.call(command.ok and placed, "09 会话返回放置后的新投影")


static func _test_declarations(expect: Callable) -> void:
	var root := ProjectSettings.globalize_path("res://")
	var scenario := FileAccess.get_file_as_string(root + "works/third-winter/scenarios/%s/scenario.json" % S09)
	var scenario_data: Variant = JSON.parse_string(scenario)
	expect.call(scenario_data is Dictionary, "09 scenario.json 可读")
	if scenario_data is Dictionary:
		expect.call(str(scenario_data.get("status", "")) == "playable", "09 scenario.json 状态为 playable")
		expect.call((scenario_data.get("provides", []) as Array).has("reinforcements"), "09 provides 含 reinforcements")
		expect.call(str(scenario_data.get("data", {}).get("fingerprint", "")) != "pending", "09 指纹已做实")
	var catalog := WorksCatalog.scenario(S09)
	expect.call(not catalog.is_empty(), "09 目录登记剧本")
	if not catalog.is_empty():
		expect.call(str(catalog.get("status", "")) == "playable"
			and not str(catalog.get("dataPack", "")).is_empty(), "09 目录入口可进入并指向数据包")
	var session := FileAccess.get_file_as_string("res://scripts/session/local_session.gd")
	expect.call(session.contains("Kirovograd"), "09 会话分支已接入 local_session")


## 回合骨架夹具：两条苏军步行、一枚被扣 29 坦克军、一枚履带，外加轴心占位与具象补给站。
static func _movement_facts() -> Dictionary:
	var sov := _unit("land:id:3", "soviet", "D14.30")
	var held := _unit("land:id:29", "soviet", "D13.30")
	var mech := _unit("land:id:31", "soviet", "D15.30")
	mech.mobility = "track"
	mech.allowance = 6
	var axis := _unit("land:id:1", "axis", "D10.30")
	var hexes := ["D10.30", "D10.31", "D13.23", "D13.30", "D13.31", "D14.30", "D14.31", "D14.32",
		"D15.30", "D15.31", "D16.28"]
	var terrains := {}
	for hex: String in hexes:
		terrains[hex] = ["Open"]
	return {
		"scenarioId": S09, "rulesVersion": "4.3", "requiredSeriesRules": [],
		"opening": {
			"units": {"u-sov": sov, "u-held": held, "u-mech": mech, "u-axis": axis},
			"availableUnits": {}, "pieces": [],
			"dumps": {"supply:soviet:D15.30": {"side": "soviet", "tokens": 4,
				"location": "on-map", "hex": "D15.30"}},
			"alertPool": [], "alertProfiles": {},
			"weather": {"ground": "freeze", "flight": "limited"},
			"first": "soviet",
			"dates": ["1944-01-05", "1944-01-08", "1944-01-12", "1944-01-15", "1944-01-19"],
		},
		"setup": {
			"order": ["axis", "soviet"], "kirovogradHex": "D16.28",
			"movementHold": {"side": "soviet", "marker": "ttw-scenario-9:29th-tank-corps",
				"definitionNamePrefix": "Sov 29.Tk", "releaseRadius": 5},
			"steps": [
				{"id": "confirm:axis", "side": "axis", "kind": "confirm"},
				{"id": "confirm:soviet", "side": "soviet", "kind": "confirm"},
			],
		},
		"hexIds": hexes,
		"deployment": {"airBases": []},
		"view": {
			"scenario": {"title": "基洛沃格勒装甲防御", "turns": 5, "first": "soviet"},
			"dates": ["1944-01-05", "1944-01-08", "1944-01-12", "1944-01-15", "1944-01-19"],
			"catalog": {"definitions": {
				"land:id:1": {"name": "Axis 1", "side": "axis", "kind": "land", "re": 2, "faces": {}},
				"land:id:3": {"name": "Sov Rifle", "side": "soviet", "kind": "land", "re": 2, "faces": {}},
				"land:id:29": {"name": "Sov 29.Tk 25 Tk Bde", "side": "soviet", "kind": "land",
					"re": 1, "faces": {}},
				"land:id:31": {"name": "Sov Mech", "side": "soviet", "kind": "land", "re": 1, "faces": {}},
			}, "markers": {}},
			"mapGraph": {
				"neighbors": {
					"D10.30": ["D10.31"], "D10.31": ["D10.30"], "D13.23": [],
					"D13.30": ["D13.31"], "D13.31": ["D13.30"],
					"D14.30": ["D14.31"], "D14.31": ["D14.30", "D14.32"], "D14.32": ["D14.31"],
					"D15.30": ["D15.31"], "D15.31": ["D15.30"], "D16.28": [],
				},
				"terrains": terrains,
				"edges": {"D10.30|D10.31": {}, "D13.30|D13.31": {}, "D14.30|D14.31": {}, "D14.31|D14.32": {},
					"D15.30|D15.31": {}},
			},
			"supplySources": {"axis": ["D10.30"], "soviet": ["D15.30"]},
			"reinforcement": {"entryHex": "D13.23", "schedule": {"1": {
				"axis": [{"id": "r1", "definition": "land:id:1", "side": "axis"}], "soviet": []}}},
		},
	}


static func _test_turn_flow(expect: Callable) -> void:
	var facts: Dictionary = _movement_facts()
	var record: Dictionary = KirovogradOpening.create_record(facts, 21.0).value
	for step: Dictionary in facts.setup.steps:
		var outcome: Dictionary = _submit(record, str(step.side),
			{"type": "setup-confirm", "stepId": str(step.id)}, facts, str(step.id))
		expect.call(outcome.ok, "09 回合骨架初设 · %s" % step.id)
		if not outcome.ok:
			return
		record = outcome.value.record
	var weather: Dictionary = _submit(record, "soviet", {"type": "determine-campaign-weather"}, facts, "w")
	expect.call(weather.ok, "09 回合骨架确定天气")
	if not weather.ok:
		return
	record = weather.value.record
	var early: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-sov", "path": ["D14.31"]}, facts, "early")
	expect.call(str(early.get("errorCode", "")) == "movement_phase", "09 整备前拒绝移动")
	var refit: Dictionary = _submit(record, "soviet", {"type": "complete-refit"}, facts, "refit")
	expect.call(refit.ok and str(refit.value.record.state.cursor.phase) == "reinforcement",
		"09 飞机整备收口进入增援")
	if not refit.ok:
		return
	record = refit.value.record
	var reinforce: Dictionary = _submit(record, "soviet", {"type": "complete-reinforcement"}, facts, "reinforce")
	expect.call(reinforce.ok and str(reinforce.value.record.state.cursor.phase) == "movement",
		"09 苏军无增援，收口进入移动")
	if not reinforce.ok:
		return
	record = reinforce.value.record
	var move: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-sov", "path": ["D14.31"]}, facts, "move")
	expect.call(move.ok, "09 步行单位可走一格")
	if not move.ok:
		return
	record = move.value.record
	expect.call(str(record.state.units["u-sov"].hex) == "D14.31", "09 走子写回盘面格")
	expect.call((record.state.moved as Array).has("u-sov"), "09 走子记入本阶段已动")
	var spent: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-sov", "path": ["D14.30"]}, facts, "spent")
	expect.call(str(spent.get("errorCode", "")) == "movement_spent", "09 同一单位本阶段不能再走")
	var held: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-held", "path": ["D13.31"]}, facts, "held")
	expect.call(str(held.get("errorCode", "")) == "movement_hold", "09 未释放的 29 坦克军不能移动")
	var release_by_city: Dictionary = record.duplicate(true)
	release_by_city.state.units["u-sov"]["hex"] = str(facts.setup.kirovogradHex)
	var from_city := _submit(release_by_city, "soviet",
		{"type": "ground-move", "unitId": "u-held", "path": ["D13.31"]}, facts, "release-city")
	expect.call(from_city.ok, "09 苏军占领配置指定格后可移动被扣单位")
	var release_by_distance: Dictionary = record.duplicate(true)
	var nearby_facts := facts.duplicate(true)
	nearby_facts.view.mapGraph.neighbors["D13.30"] = ["D13.31", "D14.30"]
	release_by_distance.state.units["u-axis"]["hex"] = "D14.30"
	nearby_facts.setup.movementHold.releaseRadius = 0
	var outside := _submit(release_by_distance, "soviet",
		{"type": "ground-move", "unitId": "u-held", "path": ["D13.31"]}, nearby_facts, "release-outside")
	expect.call(str(outside.get("errorCode", "")) == "movement_hold", "09 配置半径外的敌军不触发释放")
	nearby_facts.setup.movementHold.releaseRadius = 1
	var inside := _submit(release_by_distance, "soviet",
		{"type": "ground-move", "unitId": "u-held", "path": ["D13.31"]}, nearby_facts, "release-inside")
	expect.call(inside.ok, "09 配置半径边界内的敌军触发释放")
	var dry: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-mech", "path": ["D15.31"]}, facts, "mech")
	expect.call(str(dry.get("errorCode", "")) == "movement_fuel", "09 履带未加油不能移动")
	var fuel: Dictionary = _submit(record, "soviet",
		{"type": "fuel-campaign-unit", "unitId": "u-mech", "sourceKey": "dump:D15.30"}, facts, "fuel")
	expect.call(fuel.ok, "09 履带可从具象补给站加油")
	if not fuel.ok:
		return
	record = fuel.value.record
	expect.call(record.state.units["u-mech"].fueled == true, "09 加油后履带记 fueled")
	expect.call(int(record.state.supplyDumps.soviet.get("D15.30", 0)) == 3, "09 加油从补给站扣 1T")
	var moved: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-mech", "path": ["D15.31"]}, facts, "mech-move")
	expect.call(moved.ok, "09 加油后的履带可移动")
	if not moved.ok:
		return
	record = moved.value.record
	var stopped: Dictionary = _submit(record, "soviet", {"type": "complete-movement"}, facts, "end")
	expect.call(stopped.ok and str(stopped.value.record.state.cursor.phase) == "supply",
		"09 结束移动进入补给入口")


static func _test_overstack_close(expect: Callable) -> void:
	# OCS 4.8a：移动阶段结束时一格不得超 10 RE，09 的收口要跟共用战役收口同一判据。
	var facts: Dictionary = _movement_facts()
	var record: Dictionary = KirovogradOpening.create_record(facts, 25.0).value
	for step: Dictionary in facts.setup.steps:
		var outcome: Dictionary = _submit(record, str(step.side),
			{"type": "setup-confirm", "stepId": str(step.id)}, facts, str(step.id))
		expect.call(outcome.ok, "09 超堆叠用例初设 · %s" % step.id)
		if not outcome.ok:
			return
		record = outcome.value.record
	for action: Dictionary in [{"type": "determine-campaign-weather"}, {"type": "complete-refit"},
			{"type": "complete-reinforcement"}]:
		var moved_on: Dictionary = _submit(record, "soviet", action, facts, "os-" + str(action.type))
		expect.call(moved_on.ok, "09 超堆叠用例推进 · %s" % str(action.type))
		if not moved_on.ok:
			return
		record = moved_on.value.record
	# 把本方三枚单位堆到 D14.30，合成 11 RE。
	var stacked: Dictionary = record.duplicate(true)
	for id: String in ["u-sov", "u-held", "u-mech"]:
		if stacked.state.units.has(id):
			stacked.state.units[id]["hex"] = "D14.30"
	stacked.state.units["u-sov"]["currentRe"] = 5
	stacked.state.units["u-held"]["currentRe"] = 4
	stacked.state.units["u-mech"]["currentRe"] = 2
	var refused: Dictionary = _submit(stacked, "soviet", {"type": "complete-movement"}, facts, "os-close")
	expect.call(not refused.ok and str(refused.get("errorCode", "")) == "movement_overstack",
		"09 移动收口拒绝 11 RE 超堆叠（%s）" % str(refused.get("errorCode", "")))
	# 降到 10 RE 后允许收口；注意 0.5 RE 也要按小数累计（4.6）。
	var legal: Dictionary = record.duplicate(true)
	for id: String in ["u-sov", "u-held", "u-mech"]:
		if legal.state.units.has(id):
			legal.state.units[id]["hex"] = "D14.30"
	legal.state.units["u-sov"]["currentRe"] = 5
	legal.state.units["u-held"]["currentRe"] = 4
	legal.state.units["u-mech"]["currentRe"] = 0.5
	legal.state.units["u-mech"]["printedRe"] = 0.5
	var allowed: Dictionary = _submit(legal, "soviet", {"type": "complete-movement"}, facts, "os-close-ok")
	expect.call(allowed.ok, "09 恰好 10 RE（含 0.5 RE）可以收口 · %s"
		% str(allowed.get("errorMessage", "")))
	var quarter: Dictionary = legal.duplicate(true)
	quarter.state.units["u-mech"]["currentRe"] = 1.5
	var blocked: Dictionary = _submit(quarter, "soviet", {"type": "complete-movement"}, facts, "os-close-105")
	expect.call(not blocked.ok and str(blocked.get("errorCode", "")) == "movement_overstack",
		"09 10.5 RE 仍被拦（4.6 小数 RE）")


static func _test_supply(expect: Callable) -> void:
	var facts: Dictionary = _movement_facts()
	var record: Dictionary = KirovogradOpening.create_record(facts, 21.0).value
	for step: Dictionary in facts.setup.steps:
		var setup: Dictionary = _submit(record, str(step.side),
			{"type": "setup-confirm", "stepId": str(step.id)}, facts, str(step.id))
		if not setup.ok:
			expect.call(false, "09 补给用例初设失败")
			return
		record = setup.value.record
	for action: Dictionary in [{"type": "determine-campaign-weather"},
			{"type": "complete-refit"}, {"type": "complete-reinforcement"},
			{"type": "complete-movement"}]:
		var outcome: Dictionary = _submit(record, "soviet", action, facts,
			"sup-" + str(action.type))
		expect.call(outcome.ok, "09 补给前推进 · %s" % str(action.type))
		if not outcome.ok:
			return
		record = outcome.value.record
	expect.call(str(record.state.cursor.phase) == "supply", "09 结束移动进入补给")
	var early: Dictionary = _submit(record, "soviet",
		{"type": "complete-campaign-supply"}, facts, "sup-early")
	expect.call(str(early.get("errorCode", "")) == "campaign_supply_recovery_open",
		"09 内部补给恢复前不能收口")
	var recovery: Dictionary = _submit(record, "soviet",
		{"type": "complete-campaign-stock-recovery"}, facts, "sup-recovery")
	expect.call(recovery.ok, recovery.get("errorMessage", "09 可完成内部补给恢复"))
	if not recovery.ok:
		return
	record = recovery.value.record
	var stage: Dictionary = SupplyStage.view(record.state, facts, "soviet")
	expect.call(str(stage.get("segment", "")) == "trace-and-feeding",
		"09 恢复后进入 trace/喂食段")
	var picks := 0
	while picks < 20:
		var pending: Array = stage.get("pending", [])
		if pending.is_empty():
			break
		var entry: Dictionary = pending[0]
		var chosen: Dictionary = _submit(record, "soviet",
			{"type": "choose-campaign-formation-trace", "formation": str(entry.formation),
				"anchor": str(entry.anchor)}, facts, "sup-anchor-%d" % picks)
		expect.call(chosen.ok, "09 可选编队 trace 锚点")
		if not chosen.ok:
			return
		record = chosen.value.record
		picks += 1
		stage = SupplyStage.view(record.state, facts, "soviet")
	var checked: Dictionary = _submit(record, "soviet",
		{"type": "check-campaign-attrition"}, facts, "sup-check")
	expect.call(checked.ok, checked.get("errorMessage", "09 可检查缺补给损耗"))
	if not checked.ok:
		return
	record = checked.value.record
	for item: Dictionary in record.state.supplyPhase.attrition:
		if item.get("assigned") == true:
			continue
		var allocation := []
		var left := int(item.losses)
		for raw: Variant in item.units:
			if left <= 0:
				break
			var id := str(raw)
			var unit: Dictionary = record.state.opening.units[id]
			var steps := maxi(1, int(unit.get("printedSteps", 1))) - int(unit.get("stepsLost", 0))
			var take := mini(steps, left)
			allocation.append({"unitId": id, "steps": take})
			left -= take
		var assigned: Dictionary = _submit(record, "soviet",
			{"type": "assign-campaign-attrition", "hex": str(item.hex),
				"allocation": allocation}, facts, "sup-assign-" + str(item.hex))
		expect.call(assigned.ok, assigned.get("errorMessage", "09 可分配断补损耗"))
		if not assigned.ok:
			return
		record = assigned.value.record
	var closed: Dictionary = _submit(record, "soviet",
		{"type": "complete-campaign-supply"}, facts, "sup-close")
	expect.call(closed.ok and str(closed.value.record.state.cursor.phase) == "reaction",
		"09 补给收口后停在 reaction 入口")
	if not closed.ok:
		return
	record = closed.value.record
	var after: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-sov", "path": ["D14.31"]}, facts, "sup-after")
	expect.call(str(after.get("errorCode", "")) == "movement_phase",
		"09 补给后 ground-move 被拒（已不在移动阶段）")
	record.state.units["u-axis"]["reserve"] = true
	expect.call(KirovogradView.decision_side(record.state) == "axis", "09 反应阶段交给非行动方")
	var release := {"type": "release-campaign-reserve", "unitId": "u-axis"}
	var wrong := _submit(record, "soviet", release, facts, "reaction-wrong-side")
	expect.call(wrong.get("errorCode") == "campaign_release_wrong_side", "09 行动方不能替对方释放预备")
	var released := _submit(record, "axis", release, facts, "reaction-release")
	expect.call(released.ok and released.value.record.state.units["u-axis"].get("released") == true,
		"09 非行动方释放预备并同步盘面")
	if not released.ok:
		return
	var moved := _submit(released.value.record, "axis", {"type": "move-campaign-ground", "unitId": "u-axis",
		"path": ["D10.31"]}, facts, "reaction-move")
	expect.call(moved.ok and moved.value.record.state.units["u-axis"].hex == "D10.31",
		"09 已释放单位通过共用反应移动")
	if not moved.ok:
		return
	var shooting := _submit(moved.value.record, "axis", {"type": "complete-campaign-late-segment",
		"segment": "shooting"}, facts, "reaction-shooting")
	expect.call(shooting.ok, shooting.get("errorMessage", "09 反应可从移动推进到射击"))
	if not shooting.ok:
		return
	var combat := _submit(shooting.value.record, "axis", {"type": "complete-campaign-reaction"}, facts, "reaction-done")
	expect.call(combat.ok and combat.value.record.state.cursor.phase == "combat"
		and KirovogradView.decision_side(combat.value.record.state) == "soviet", "09 反应收口后把战斗交回行动方")


static func _test_late_turn(expect: Callable) -> void:
	var facts := _movement_facts()
	facts.setup["objectives"] = {"initialController": "axis", "liberatingSide": "soviet",
		"liberationPoints": 1, "endControlPoints": 1, "axisFormationDefinitions": ["land:id:1"],
		"sovietFormationDefinitions": ["land:id:29"],
		"levels": [{"minVp": 1, "side": "axis", "degree": "minor"},
			{"minVp": 3, "side": "soviet", "degree": "minor"}, {"minVp": 5, "side": "soviet", "degree": "major"}]}
	var record := _late_record(facts, "combat", "soviet")
	for kind: String in ["complete-campaign-combat", "complete-campaign-late-segment",
			"complete-campaign-late-segment", "complete-campaign-exploitation", "complete-campaign-cleanup"]:
		var segment := "shooting" if record.state.get("lateTurnSegment") == "movement" else "ground-combat"
		var step := _submit(record, "soviet", {"type": kind, "segment": segment}, facts, "late-%s:%s" % [kind, segment])
		expect.call(step.ok, step.get("errorMessage", "09 战斗推进 · " + kind))
		if not step.ok:
			return
		record = step.value.record
	expect.call(record.state.cursor.phase == "aircraft-refit" and record.state.cursor.phasing == "axis",
		"09 首方清理后换边整备")
	record.state.cursor["phase"] = "cleanup"
	var next := _submit(record, "axis", {"type": "complete-campaign-cleanup"}, facts, "next-turn")
	expect.call(next.ok and next.value.record.state.turn == 2 and next.value.record.state.when.date == "1944-01-08",
		"09 第二方清理后读取五回合日期表")
	if not next.ok:
		return
	var weather := _submit(next.value.record, "soviet", {"type": "determine-campaign-weather"}, facts, "next-weather")
	expect.call(weather.ok and weather.value.record.state.weather.ground == "freeze"
		and weather.value.record.state.cursor.segment == "initiative", "09 后续回合仍封冻并进入先手判定")
	if weather.ok:
		var rolled := _submit(weather.value.record, "soviet", {"type": "roll-campaign-initiative"}, facts, "initiative")
		expect.call(rolled.ok, rolled.get("errorMessage", "09 第 2 回合可掷先手"))
		if rolled.ok:
			var winner := KirovogradView.decision_side(rolled.value.record.state)
			var elected := _submit(rolled.value.record, winner,
				{"type": "elect-campaign-initiative", "choice": "first"}, facts, "initiative-choice")
			expect.call(elected.ok and elected.value.record.state.cursor.phasing == winner,
				"09 先手骰胜者可选择并进入整备")
	var last := _late_record(facts, "cleanup", "axis")
	last.state.turn = 5
	last.state.opening["hexControl"] = {"D16.28": "soviet"}
	last.state.units["u-axis"]["hex"] = ""
	last.state.units["u-axis"]["deadPile"] = true
	last.state["destroyedUnits"] = [
		{"id": "hq-1", "kind": "hq", "side": "axis"},
		{"id": "hq-1", "kind": "hq", "side": "axis"},
		{"id": "hq-2", "kind": "hq", "side": "axis"}]
	var finished := _submit(last, "axis", {"type": "complete-campaign-cleanup"}, facts, "end-game")
	expect.call(finished.ok and finished.value.record.state.victory.vp == 4
		and finished.value.record.state.victory.degree == "minor", "09 第五回合按城市、编队和成对 HQ 损失判胜")
	if not finished.ok:
		return
	var same := _submit(finished.value.record, "axis", {"type": "complete-campaign-cleanup"}, facts, "end-game")
	expect.call(same.ok and same.value.duplicate and same.value.record.state.victory.vp == 4,
		"09 同一终局命令重放只确认回执")
	var saved := NativeStore.envelope(finished.value.record, "s09-test")
	var restored := NativeStore.restore(saved, "s09-test", facts)
	expect.call(restored.ok and restored.value.state.victory == finished.value.record.state.victory,
		"09 带战损的终局存档可恢复且保留 VP")
	var levels := ["axis:major", "axis:minor", "axis:minor", "soviet:minor", "soviet:minor", "soviet:major"]
	for score in range(levels.size()):
		var sample: Dictionary = _late_record(facts, "cleanup", "axis").state
		var casualties := []
		for index in range(score):
			casualties.append({"id": "axis-%d" % index, "side": "axis", "kind": "land",
				"definition": "land:id:1"})
		sample["destroyedUnits"] = casualties
		var total: Dictionary = Objectives.finish_game(sample, facts).victory
		expect.call(total.vp == score and "%s:%s" % [total.winner, total.degree] == levels[score],
			"09 %d 净 VP 对应正确胜负档" % score)


static func _test_ground_combat(expect: Callable) -> void:
	var facts := _movement_facts()
	var record := _late_record(facts, "combat", "soviet")
	record.state.units["u-axis"]["hex"] = "D14.31"
	record.state.units["u-axis"]["strength"] = 1
	record.state.units["u-sov"]["strength"] = 24
	record.state.units["u-sov"]["attackCapable"] = true
	record.state["supplyDumps"] = {"axis": {}, "soviet": {"D14.30": 4}}
	var attack := _submit(record, "soviet", {"type": "declare-campaign-combat",
		"attackers": ["u-sov"], "target": "D14.31",
		"supply": {"source": {"kind": "dump", "hex": "D14.30"}}}, facts, "ground-combat")
	expect.call(attack.ok, attack.get("errorMessage", "09 实际宣告地面战斗并付补给"))
	if not attack.ok:
		return
	record = attack.value.record
	for pass_index in range(4):
		if record.state.get("combat") == null:
			break
		var viewer := KirovogradView.decision_side(record.state)
		var frame := KirovogradView.project(record, {}, facts, viewer)
		var rows: Array = frame.get("actions", [])
		expect.call(not rows.is_empty(), "09 待决战斗显示给当前应答方")
		if rows.is_empty():
			return
		var resolved := _submit(record, viewer, rows[0].actions[0], facts, "ground-result-%d" % pass_index)
		expect.call(resolved.ok, resolved.get("errorMessage", "09 共用地面战斗结果可结算"))
		if not resolved.ok:
			return
		record = resolved.value.record
	expect.call(record.state.get("combat") == null and record.state.units == record.state.opening.units
		and record.state.combatTargets.has("D14.31"), "09 结算清空战斗窗口并同步盘面")


static func _test_fixed_supply(expect: Callable) -> void:
	var facts := _movement_facts()
	facts.setup["fixedSupply"] = {"soviet": {"chooseHqTokens": [8, 8, 4, 4, 3]},
		"axis": {"hqKinds": ["corps"], "tokensPerHq": 4}}
	var record := _late_record(facts, "reinforcement", "soviet")
	record.state["window"] = {"stage": "opening", "placed": []}
	record.state["supplyDumps"] = {"axis": {}, "soviet": {}}
	record.state.units["u-sov"]["kind"] = "hq"
	var early := _submit(record, "soviet", {"type": "complete-reinforcement"}, facts, "supply-skip")
	expect.call(early.get("errorCode") == "arrivals_pending", "09 可接收的固定补给须先选所在 HQ")
	var placed := _submit(record, "soviet", {"type": "place-fixed-reinforcement-supply",
		"unitId": "u-sov"}, facts, "supply-hq")
	expect.call(placed.ok and placed.value.record.state.supplyDumps.soviet["D14.30"] == 8,
		"09 苏军第 1 回合补给按选择的 HQ 入账")
	if not placed.ok:
		return
	var again := _submit(placed.value.record, "soviet", {"type": "place-fixed-reinforcement-supply",
		"unitId": "u-sov"}, facts, "supply-hq-again")
	expect.call(again.get("errorCode") == "arrival_supply_hq", "09 同一回合固定补给只能领取一次")
	var axis := _late_record(facts, "reinforcement", "axis")
	axis.state.turn = 5
	axis.state["window"] = {"stage": "opening", "placed": []}
	axis.state["supplyDumps"] = {"axis": {}, "soviet": {}}
	axis.state.units["u-axis"]["kind"] = "hq"
	axis.state.units["u-axis"]["hqKind"] = "corps"
	var closed := _submit(axis, "axis", {"type": "complete-reinforcement"}, facts, "axis-supply")
	expect.call(closed.ok and closed.value.record.state.supplyDumps.axis["D10.30"] == 4,
		"09 轴心军 HQ 在增援收口时获得 1SP")


static func _test_artillery_and_air_support(expect: Callable) -> void:
	var facts := _movement_facts()
	facts.setup["movementBarrage"] = true
	facts.setup["artillerySupplyCost"] = {"axis": {"factor": 0.5, "minimum": 1}}
	facts.setup["airSupportThroughTurn"] = {"axis": 5, "soviet": 3}
	facts.view.catalog.definitions["land:id:1"]["combatStats"] = {"barrage": 12, "range": 3}
	facts.view.catalog.definitions["air:A"] = {"combatStats": {"bombing": 5, "range": 12}}
	# OCS 10.0e-C/D：移动阶段的轰炸环节只准空军/海军，地面炮兵只能在战斗/反应/进击阶段射击。
	var battery_record := _late_record(facts, "combat", "axis")
	battery_record.state["lateTurnSegment"] = "shooting"
	battery_record.state.units["u-axis"]["hex"] = "D14.31"
	battery_record.state["supplyDumps"] = {"axis": {"D14.31": 5}, "soviet": {}}
	var battery_action := {"type": "declare-campaign-barrage", "target": "D14.30",
		"batteries": [{"unitId": "u-axis"}], "supply": {"source": {"kind": "dump", "hex": "D14.31"}}}
	var wrong_phase := battery_record.duplicate(true)
	wrong_phase.state.cursor["phase"] = "movement"
	wrong_phase.state["movementSegment"] = "barrage"
	var no_movement_artillery := _submit(wrong_phase, "axis", battery_action, facts, "barrage-movement")
	expect.call(no_movement_artillery.get("errorCode") == "barrage_phase",
		no_movement_artillery.get("errorMessage", "09 地面炮兵不能在移动轰炸环节射击"))
	var battery := _submit(battery_record, "axis", battery_action, facts, "barrage")
	expect.call(battery.ok and battery.value.record.state.barrage.cost == 1
		and battery.value.record.state.supplyDumps.axis["D14.31"] == 4,
		battery.get("errorMessage", "09 3T 轰炸表费减半后实扣 1T"))
	var record := _late_record(facts, "movement", "axis")
	record.state["movementSegment"] = "barrage"
	record.state.units["u-axis"]["hex"] = "D14.31"
	record.state["pieces"] = [{"id": "air-A", "kind": "aircraft", "side": "axis", "active": true,
		"definition": "air:A", "location": {"kind": "off-map-air"}}]
	var air := {"type": "declare-campaign-barrage", "target": "D14.30", "aircraft": ["air-A"]}
	record.state.turn = 5
	var launched := _submit(record, "axis", air, facts, "air")
	expect.call(launched.ok and launched.value.record.state.barrage.kind == "air",
		launched.get("errorMessage", "09 第五回合轴心可派盒外空援"))
	record.state.turn = 6
	var expired := _submit(record, "axis", air, facts, "air-expired")
	expect.call(expired.get("errorCode") == "barrage_phase", "09 轴心空援过期后不再出动")
	record.state.cursor["phasing"] = "soviet"
	record.state.pieces[0]["side"] = "soviet"
	record.state.turn = 3
	air.target = "D14.31"
	var soviet := _submit(record, "soviet", air, facts, "soviet-air")
	expect.call(soviet.ok, soviet.get("errorMessage", "09 第 3 回合苏军仍可派盒外空援"))
	record.state.turn = 4
	var soviet_expired := _submit(record, "soviet", air, facts, "soviet-air-expired")
	expect.call(soviet_expired.get("errorCode") == "barrage_phase", "09 第 4 回合苏军空援到期")


static func _air(id: String) -> Dictionary:
	return {"id": id, "kind": "aircraft", "side": "axis", "active": true,
		"definition": "air:A", "location": {"kind": "off-map-air"}}


class FixedDice extends RefCounted:
	var faces: Array

	func _init(values: Array) -> void:
		faces = values.duplicate()

	func draw(rng: Dictionary, _site: Dictionary, count: int) -> Dictionary:
		var picked := []
		for index: int in count:
			picked.append(faces.pop_front() if not faces.is_empty() else 1)
		return {"ok": true, "value": {"value": {"faces": picked, "count": count}, "rng": rng}}


## 14.4：空援轰炸恒受防空；未命中不损失，命中按损失表减损/击落，减损后以减值算强度。
static func _test_air_flak(expect: Callable) -> void:
	var facts := _movement_facts()
	facts.setup["movementBarrage"] = true
	facts.setup["airSupportThroughTurn"] = {"axis": 5, "soviet": 3}
	facts.view.catalog.definitions["air:A"] = {"combatStats": {"bombing": 5, "range": 12},
		"moveStats": {"bombing": 3, "range": 12}}
	var record := _late_record(facts, "movement", "axis")
	record.state["movementSegment"] = "barrage"
	record.state.turn = 3
	record.state.pieces = [_air("air-A")]
	record.state.opening.pieces = record.state.pieces
	var air := {"type": "declare-campaign-barrage", "target": "D14.30", "aircraft": ["air-A"]}
	var miss_facts := facts.duplicate(true)
	miss_facts["_reroll_probe"] = FixedDice.new([3, 3])
	var miss := _submit(record, "axis", air, miss_facts, "air-miss")
	expect.call(miss.ok and miss.value.record.state.barrage.kind == "air"
		and miss.value.record.state.pieces[0].get("reduced") != true,
		miss.get("errorMessage", "09 空援防空未命中不损失飞机"))
	var hit_facts := facts.duplicate(true)
	hit_facts["_reroll_probe"] = FixedDice.new([6, 6, 4])
	var hit := _submit(record, "axis", air, hit_facts, "air-hit")
	expect.call(hit.ok and hit.value.record.state.barrage.kind == "air"
		and hit.value.record.state.pieces[0].get("reduced") == true
		and is_equal_approx(float(hit.value.record.state.barrage.strength), 3.0),
		hit.get("errorMessage", "09 空援防空命中后减损并按减值算强度"))
	var many := record.duplicate(true)
	many.state.pieces = [_air("air-A"), _air("air-B"), _air("air-C"), _air("air-D")]
	many.state.opening.pieces = many.state.pieces
	var many_air := {"type": "declare-campaign-barrage", "target": "D14.30",
		"aircraft": ["air-A", "air-B", "air-C", "air-D"]}
	var many_facts := facts.duplicate(true)
	many_facts["_reroll_probe"] = FixedDice.new([6, 6, 6])
	var awaited := _submit(many, "axis", many_air, many_facts, "air-many")
	var pending: Variant = awaited.value.record.state.get("airFlak") if awaited.ok else null
	expect.call(pending is Dictionary and (pending as Dictionary).get("candidates", []).size() == 4
		and awaited.value.record.state.get("barrage") == null,
		awaited.get("errorMessage", "09 防空命中同评级多机时挂起待选"))
	if not (pending is Dictionary):
		return
	var chosen := _submit(awaited.value.record, "axis",
		{"type": "choose-campaign-air-flak-loss", "unitId": "air-B"}, facts, "air-flak-choose")
	expect.call(chosen.ok and chosen.value.record.state.get("airFlak") == null
		and chosen.value.record.state.barrage.kind == "air"
		and chosen.value.record.state.barrage.aircraft.size() == 4,
		chosen.get("errorMessage", "09 选择防空损失后继续生成轰炸"))
	var reduced_count := 0
	for piece: Dictionary in chosen.value.record.state.pieces:
		if piece.get("reduced") == true:
			reduced_count += 1
	expect.call(reduced_count == 1, "09 防空只减损所选一架")


# TTW 2.2f(D)：任务里有反坦克机时，防空损失只能在反坦克机之间按损失表选。
	# 候选若先取全体再过滤，会被护航机（轰炸值更高）挑走，过滤后成空集、任务卡死。
	var tb := record.duplicate(true)
	tb.state.turn = 3
	tb.state["movementSegment"] = "barrage"
	tb.state.units["u-sov"]["combatClass"] = "armor"
	tb.state.opening.units["u-sov"]["combatClass"] = "armor"
	var tb_facts := facts.duplicate(true)
	tb_facts.view.catalog.definitions["air:T"] = {"name": "hs.129",
		"combatStats": {"bombing": 4, "range": 12}, "moveStats": {"bombing": 2, "range": 12}}
	tb.state.pieces = [
		{"id": "air-A", "kind": "aircraft", "side": "axis", "active": true,
			"definition": "air:A", "location": {"kind": "off-map-air"}},
		{"id": "air-T", "kind": "aircraft", "side": "axis", "active": true,
			"definition": "air:T", "location": {"kind": "off-map-air"}}]
	tb.state.opening.pieces = tb.state.pieces
	# 2.2f-A 要求反坦克空袭有合格观察员：轴心战斗单位贴住目标格。
	tb.state.units["u-spot"] = _unit("land:id:29", "axis", "D14.31")
	tb.state.opening.units["u-spot"] = tb.state.units["u-spot"]
	tb_facts["_reroll_probe"] = FixedDice.new([6, 6, 1])
	var tank_hit := _submit(tb, "axis", {"type": "declare-campaign-barrage", "target": "D14.30",
		"aircraft": ["air-A", "air-T"]}, tb_facts, "air-tank-buster")
	expect.call(tank_hit.ok, tank_hit.get("errorMessage", "反坦克空袭可宣告"))
	if tank_hit.ok:
		var struck: Dictionary = tank_hit.value.record.state
		expect.call(struck.get("airFlak") == null and struck.get("barrage") != null,
			"反坦克空袭的防空损失不会卡在空候选上")
		var damaged := {}
		for piece: Dictionary in struck.get("pieces", []):
			if piece.get("reduced") == true:
				damaged[str(piece.get("id", ""))] = true
		expect.call(damaged.has("air-T") and not damaged.has("air-A"),
			"反坦克空袭的防空损失只落在反坦克机，不落在护航机")
	# 2.2f-A：反坦克机“Require a spotter”，没有相邻本方战斗单位时不得宣告。
	var no_spot := tb.duplicate(true)
	no_spot.state.units.erase("u-spot")
	no_spot.state.opening.units.erase("u-spot")
	var missing_spot := _submit(no_spot, "axis", {"type": "declare-campaign-barrage",
		"target": "D14.30", "aircraft": ["air-A", "air-T"]}, tb_facts, "air-tank-buster-no-spot")
	expect.call(missing_spot.get("errorCode") == "barrage_tank_buster_spotter",
		missing_spot.get("errorMessage", "反坦克空袭缺观察员时不宣告"))
	# 2.2f-B：损失只能落在战斗值最高的战斗模式红/黄符号单位，普通符号与更低战斗值都被拒。
	var loss_state: Dictionary = _late_record(facts, "movement", "axis").state
	loss_state["barrage"] = {"target": "D14.30", "defender": "soviet", "lossesDue": 1,
		"tankBuster": true, "batteries": [], "aircraft": [], "strength": 3.0,
		"initialColumn": 0, "hedgehog": 0, "kind": "air"}
	for pair: Array in [["t-armor", "armor", 5], ["t-mech", "mech", 7], ["t-plain", "other", 9]]:
		var loss_unit := _unit("land:tb:%s" % str(pair[1]), "soviet", "D14.30")
		loss_unit["combatClass"] = str(pair[1])
		loss_unit["strength"] = int(pair[2])
		loss_state.units[str(pair[0])] = loss_unit
		loss_state.opening.units[str(pair[0])] = loss_unit
	var takers: Array = CampaignCombat.tank_buster_loss_candidates(loss_state, "soviet",
		"D14.30", facts)
	expect.call(takers == ["t-mech"], "反坦克轰炸只把战斗值最高的黄符号单位算作损失承担者")
	var to_plain: Dictionary = CampaignCombat.apply(loss_state.duplicate(true), "soviet",
		{"type": "assign-campaign-barrage-loss",
			"allocation": [{"unitId": "t-plain", "steps": 1}]}, facts)
	expect.call(to_plain.get("errorCode") == "barrage_tank_buster_loss",
		to_plain.get("errorMessage", "反坦克轰炸不许把损失分给普通符号单位"))
	var to_armor: Dictionary = CampaignCombat.apply(loss_state.duplicate(true), "soviet",
		{"type": "assign-campaign-barrage-loss",
			"allocation": [{"unitId": "t-armor", "steps": 1}]}, facts)
	expect.call(to_armor.get("errorCode") == "barrage_tank_buster_loss",
		to_armor.get("errorMessage", "反坦克轰炸不许把损失分给低于最高战斗值的单位"))
	var to_mech: Dictionary = CampaignCombat.apply(loss_state.duplicate(true), "soviet",
		{"type": "assign-campaign-barrage-loss",
			"allocation": [{"unitId": "t-mech", "steps": 1}]}, facts)
	expect.call(to_mech.ok, to_mech.get("errorMessage", "反坦克轰炸可把损失分给最高战斗值单位"))
	# 并列最高时任选其一都可承担。
	var tie: Dictionary = loss_state.duplicate(true)
	tie.units["t-armor"]["strength"] = 7
	tie.opening.units["t-armor"]["strength"] = 7
	expect.call(CampaignCombat.tank_buster_loss_candidates(tie, "soviet", "D14.30", facts) \
		== ["t-armor", "t-mech"], "战斗值并列时两枚红/黄符号单位都是损失承担者")
	var tie_loss: Dictionary = CampaignCombat.apply(tie, "soviet",
		{"type": "assign-campaign-barrage-loss",
			"allocation": [{"unitId": "t-armor", "steps": 1}]}, facts)
	expect.call(tie_loss.ok, tie_loss.get("errorMessage", "并列最高时可选任意一枚承担损失"))
	# 14.7d：反坦克空袭属于特殊的低空扫射——单机、在移动环节、要正确观察员、
	# 不占每格每阶段一次；2.2a 勘误后只有 Ju.87G/Hs.129 能低空扫射。
	var hip := _late_record(facts, "movement", "axis")
	hip.state["movementSegment"] = "movement"
	# 天气表（1.8）受限飞行明文 "No Hip Shoots are possible"，本段只测低空扫射规则本身，
	# 所以把这一组的飞行条件放到正常飞行。
	hip.state.weather = {"ground": "freeze", "flight": "normal"}
	hip.state.opening.weather = {"ground": "freeze", "flight": "normal"}
	hip.state.turn = 3
	hip.state.units["u-sov"]["combatClass"] = "armor"
	hip.state.opening.units["u-sov"]["combatClass"] = "armor"
	hip.state.units["u-spot"] = _unit("land:id:29", "axis", "D14.31")
	hip.state.opening.units["u-spot"] = hip.state.units["u-spot"]
	hip.state.pieces = [{"id": "air-H", "kind": "aircraft", "side": "axis", "active": true,
		"definition": "air:H", "location": {"kind": "off-map-air"}}]
	hip.state.opening.pieces = hip.state.pieces
	var hip_facts := facts.duplicate(true)
	hip_facts.setup["movementBarrage"] = true
	hip_facts.setup["airSupportThroughTurn"] = {"axis": 5, "soviet": 3}
	hip_facts.view.catalog.definitions["air:H"] = {"name": "Hs.129",
		"combatStats": {"bombing": 4, "range": 12}, "moveStats": {"bombing": 2, "range": 12}}
	var hip_action := {"type": "declare-campaign-barrage", "target": "D14.30",
		"aircraft": ["air-H"], "hipShoot": true}
	hip_facts["_reroll_probe"] = FixedDice.new([3, 3])
	var hip_ok := _submit(hip, "axis", hip_action, hip_facts, "hip-shoot")
	expect.call(hip_ok.ok and hip_ok.value.record.state.barrage.get("hipShoot") == true,
		hip_ok.get("errorMessage", "Hs.129 可在移动环节低空扫射"))
	var hip_segment := hip.duplicate(true)
	hip_segment.state["movementSegment"] = "barrage"
	var wrong_segment := _submit(hip_segment, "axis", hip_action,
		_copy_with_dice(hip_facts, [3, 3]), "hip-shoot-segment")
	expect.call(wrong_segment.get("errorCode") == "barrage_hip_shoot_segment",
		wrong_segment.get("errorMessage", "低空扫射不在轰炸环节进行"))
	var hip_two := hip.duplicate(true)
	hip_two.state.pieces.append({"id": "air-H2", "kind": "aircraft", "side": "axis", "active": true,
		"definition": "air:H", "location": {"kind": "off-map-air"}})
	hip_two.state.opening.pieces = hip_two.state.pieces
	var two_air := _submit(hip_two, "axis", {"type": "declare-campaign-barrage", "target": "D14.30",
		"aircraft": ["air-H", "air-H2"], "hipShoot": true}, _copy_with_dice(hip_facts, [3, 3]),
		"hip-shoot-two")
	expect.call(two_air.get("errorCode") == "barrage_hip_shoot_single",
		two_air.get("errorMessage", "低空扫射只能单机"))
	var hip_fighter := hip.duplicate(true)
	hip_fighter.state.pieces = [{"id": "air-F", "kind": "aircraft", "side": "axis", "active": true,
		"definition": "air:A", "location": {"kind": "off-map-air"}}]
	hip_fighter.state.opening.pieces = hip_fighter.state.pieces
	var not_hip_type := _submit(hip_fighter, "axis", {"type": "declare-campaign-barrage",
		"target": "D14.30", "aircraft": ["air-F"], "hipShoot": true},
		_copy_with_dice(hip_facts, [3, 3]), "hip-shoot-type")
	expect.call(not_hip_type.get("errorCode") == "barrage_hip_shoot_aircraft",
		not_hip_type.get("errorMessage", "非 Ju.87G/Hs.129 不能低空扫射"))
	# 2.2a 勘误：印本 "Ju.87 and Hs.129" 收紧成 Ju.87G，D 型没有低空扫射资格。
	hip_facts.view.catalog.definitions["air:D87"] = {"name": "Ju.87D",
		"combatStats": {"bombing": 17, "range": 95}, "moveStats": {"bombing": 9, "range": 95}}
	var ju87d := hip.duplicate(true)
	ju87d.state.pieces = [{"id": "air-D87", "kind": "aircraft", "side": "axis", "active": true,
		"definition": "air:D87", "location": {"kind": "off-map-air"}}]
	ju87d.state.opening.pieces = ju87d.state.pieces
	var ju87d_hip := _submit(ju87d, "axis", {"type": "declare-campaign-barrage", "target": "D14.30",
		"aircraft": ["air-D87"], "hipShoot": true}, _copy_with_dice(hip_facts, [3, 3]),
		"hip-shoot-ju87d")
	expect.call(ju87d_hip.get("errorCode") == "barrage_hip_shoot_aircraft",
		ju87d_hip.get("errorMessage", "Ju.87D 没有低空扫射资格（2.2a 勘误）"))
	hip_facts.view.catalog.definitions["air:G87"] = {"name": "Ju.87G",
		"combatStats": {"bombing": 17, "range": 62}, "moveStats": {"bombing": 9, "range": 62}}
	var ju87g := hip.duplicate(true)
	ju87g.state.pieces = [{"id": "air-G87", "kind": "aircraft", "side": "axis", "active": true,
		"definition": "air:G87", "location": {"kind": "off-map-air"}}]
	ju87g.state.opening.pieces = ju87g.state.pieces
	var ju87g_hip := _submit(ju87g, "axis", {"type": "declare-campaign-barrage", "target": "D14.30",
		"aircraft": ["air-G87"], "hipShoot": true}, _copy_with_dice(hip_facts, [3, 3]),
		"hip-shoot-ju87g")
	expect.call(ju87g_hip.ok, ju87g_hip.get("errorMessage", "Ju.87G 可以低空扫射"))
	var hip_no_spot := hip.duplicate(true)
	hip_no_spot.state.units.erase("u-spot")
	hip_no_spot.state.opening.units.erase("u-spot")
	var hip_no_spotter := _submit(hip_no_spot, "axis", hip_action, _copy_with_dice(hip_facts, [3, 3]),
		"hip-shoot-no-spot")
	expect.call(hip_no_spotter.get("errorCode") == "barrage_hip_shoot_spotter",
		hip_no_spotter.get("errorMessage", "低空扫射缺观察员时不宣告"))
	# 14.7d-A：已低空扫射过的格，本阶段还能再扫一次，也还能再吃一次常规轰炸。
	var repeat := hip.duplicate(true)
	repeat.state["barrageHistory"] = [{"turn": 3, "phasing": "axis", "phase": "movement",
		"target": "D14.30", "hipShoot": true}]
	var again := _submit(repeat, "axis", hip_action, _copy_with_dice(hip_facts, [3, 3]), "hip-repeat")
	expect.call(again.ok, again.get("errorMessage", "同格同阶段可再次低空扫射"))
	var normal := repeat.duplicate(true)
	normal.state["movementSegment"] = "barrage"
	var normal_ok := _submit(normal, "axis", {"type": "declare-campaign-barrage",
		"target": "D14.30", "aircraft": ["air-H"]}, _copy_with_dice(hip_facts, [3, 3]),
		"hip-then-normal")
	expect.call(normal_ok.ok, normal_ok.get("errorMessage", "低空扫射不占该格每阶段一次的常规轰炸"))
	var blocked := normal.duplicate(true)
	blocked.state["barrageHistory"] = [{"turn": 3, "phasing": "axis", "phase": "movement",
		"target": "D14.30"}]
	var twice := _submit(blocked, "axis", {"type": "declare-campaign-barrage",
		"target": "D14.30", "aircraft": ["air-H"]}, _copy_with_dice(hip_facts, [3, 3]),
		"normal-twice")
	expect.call(twice.get("errorCode") == "barrage_target_used",
		twice.get("errorMessage", "常规轰炸仍受每格每阶段一次限制"))


## 复制测试数据并换上新的固定骰子（FixedDice 是共享对象，连续用例要各用一份）。
static func _copy_with_dice(data: Dictionary, faces: Array) -> Dictionary:
	var copy := data.duplicate(true)
	copy["_reroll_probe"] = FixedDice.new(faces)
	return copy


static func _late_record(facts: Dictionary, phase: String, actor: String) -> Dictionary:
	var units: Dictionary = facts.opening.units.duplicate(true)
	return {"revision": 0, "receipts": [], "state": {"kind": "playing", "turn": 1, "totalTurns": 5,
		"when": {"date": "1944-01-05", "scenarioId": S09}, "units": units, "pieces": [],
		"opening": {"units": units, "pieces": [], "dumps": {},
			"weather": {"ground": "freeze", "flight": "limited"}},
		"weather": {"ground": "freeze", "flight": "limited"},
		"cursor": {"phase": phase, "phasing": actor, "first": "soviet"},
		"lateTurnSegment": "ground-combat", "preTurnRolls": [], "rng": Rng.create_rng_state(21.0)}}


static func _test_arrival_placement(expect: Callable) -> void:
	var facts: Dictionary = _movement_facts()
	facts.view.catalog.definitions["land:id:1"]["combatStats"] = {"attack": 4, "artRange": 3}
	var state := {
		"kind": "playing", "turn": 1,
		"when": {"date": "1944-01-05", "scenarioId": S09},
		"opening": {"units": {}, "dumps": {}}, "units": {},
		"cursor": {"phase": "reinforcement", "phasing": "axis", "first": "soviet"},
		"window": {"stage": "opening", "turn": 1, "side": "axis", "placed": []},
		"weather": {"ground": "freeze", "flight": "limited"}, "moved": [],
	}
	var record := {"state": state, "revision": 0, "receipts": []}
	var wrong: Dictionary = _submit(record, "axis",
		{"type": "place-arrival", "arrivalId": "r1", "hex": "D14.30"}, facts, "arr-wrong")
	expect.call(str(wrong.get("errorCode", "")) == "arrival_destination", "09 增援只能落到印刷入场格")
	var placed: Dictionary = _submit(record, "axis",
		{"type": "place-arrival", "arrivalId": "r1", "hex": "D13.23"}, facts, "arr")
	expect.call(placed.ok, "09 轴心增援可落到 D13.23")
	if not placed.ok:
		return
	expect.call(placed.value.record.state.units.has("r1"), "09 增援落子生成算子")
	var counter: Dictionary = placed.value.record.state.units["r1"]
	expect.call(counter.attackCapable == true and int(counter.actionRating) == 3, "09 到场战斗单位保留攻击资格与 AR")
	expect.call((placed.value.record.state.window.placed as Array).has("r1"), "09 增援记入本回合已落位")
	var done: Dictionary = _submit(placed.value.record, "axis", {"type": "complete-reinforcement"}, facts, "arr-done")
	expect.call(done.ok and str(done.value.record.state.cursor.phase) == "movement",
		"09 落完增援后可进入移动")

	# OCS §4.8a 例外＋§13.6a：增援"在放置时可以超堆叠"，且"增援阶段中没有超堆叠限制"，
	# 所以收口时不强制疏解；超堆叠留到后续环节按 4.8a 处理。
	var stacked := {
		"kind": "playing", "turn": 1,
		"when": {"date": "1944-01-05", "scenarioId": S09},
		"opening": {"units": {}, "dumps": {}}, "units": {},
		"cursor": {"phase": "reinforcement", "phasing": "axis", "first": "soviet"},
		"window": {"stage": "opening", "turn": 1, "side": "axis", "placed": []},
		"weather": {"ground": "freeze", "flight": "limited"}, "moved": [],
	}
	stacked.units["filler"] = {"side": "axis", "combat": true, "hex": "D13.23",
		"printedRe": 10, "currentRe": 10, "stepsLost": 0, "printedSteps": 1,
		"actionRating": 2, "kind": "land", "definition": "land:id:1"}
	var stacked_record := {"state": stacked, "revision": 0, "receipts": []}
	var over := _submit(stacked_record, "axis",
		{"type": "place-arrival", "arrivalId": "r1", "hex": "D13.23"}, facts, "arr-over")
	expect.call(over.ok, "09 增援可落在已满 10 RE 的格（临时超堆叠）")
	if over.ok:
		expect.call(not Stacking.overstacked_hexes(over.value.record.state, "axis").is_empty(),
			"09 落地后该格确实是超堆叠")
		var closed := _submit(over.value.record, "axis",
			{"type": "complete-reinforcement"}, facts, "arr-over-done")
		expect.call(closed.ok, "09 临时超堆叠不阻拦增援收口")

## OCS 14.1f 与天气表：无飞行根本不能出任务；受限飞行只准本方移动阶段出任务、
## 禁止低空扫射。分级只判宣告端，拦截与整备不在本函数。
static func _test_air_weather(expect: Callable) -> void:
	var none := {"weather": {"ground": "freeze", "flight": "none"}, "cursor": {"phase": "movement"}}
	expect.call(CampaignCombat.air_weather_error(none, false) != "", "无飞行天气不能出空军任务")
	var limited_combat := {"weather": {"ground": "freeze", "flight": "limited"},
		"cursor": {"phase": "combat"}}
	expect.call(CampaignCombat.air_weather_error(limited_combat, false) != "",
		"受限飞行不能在本方战斗阶段出任务")
	var limited_movement := {"weather": {"ground": "freeze", "flight": "limited"},
		"cursor": {"phase": "movement"}}
	expect.call(CampaignCombat.air_weather_error(limited_movement, false) == "",
		"受限飞行准本方移动阶段出任务")
	expect.call(CampaignCombat.air_weather_error(limited_movement, true) != "",
		"受限飞行禁止低空扫射")
	var normal := {"weather": {"ground": "dry", "flight": "normal"}, "cursor": {"phase": "combat"}}
	expect.call(CampaignCombat.air_weather_error(normal, true) == "",
		"正常飞行不限阶段与低空扫射")
	# 内层 turn.weather 与顶层 weather 任一存在都要认。
	var nested := {"turn": {"weather": {"flight": "none"}}, "cursor": {"phase": "movement"}}
	expect.call(CampaignCombat.air_weather_error(nested, false) != "", "回合天气也参与飞行门禁")
	var facts := _movement_facts()
	facts.setup["movementBarrage"] = true
	facts.setup["airSupportThroughTurn"] = {"axis": 5, "soviet": 3}
	facts.view.catalog.definitions["air:A"] = {"combatStats": {"bombing": 5, "range": 12},
		"moveStats": {"bombing": 3, "range": 12}}
	var record := _late_record(facts, "movement", "axis")
	record.state["movementSegment"] = "barrage"
	record.state.turn = 3
	record.state.pieces = [_air("air-A")]
	record.state.opening.pieces = record.state.pieces
	var air := {"type": "declare-campaign-barrage", "target": "D14.30", "aircraft": ["air-A"]}
	var grounded := record.duplicate(true)
	grounded.state.weather = {"ground": "thaw", "flight": "none"}
	var refused := _submit(grounded, "axis", air, facts, "air-weather-none")
	expect.call(refused.get("errorCode") == "barrage_weather",
		refused.get("errorMessage", "无飞行天气下宣告空军轰炸被拒"))
	var flown := record.duplicate(true)
	flown.state.weather = {"ground": "freeze", "flight": "normal"}
	var launched := _submit(flown, "axis", air, facts, "air-weather-normal")
	expect.call(launched.ok, launched.get("errorMessage", "正常飞行天气可宣告空军轰炸"))
