extends RefCounted

## TTW SR §2.5b 罗马尼亚崩溃：触发条件、离图 RE 区间、检查骰与投降 +2 VP。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignRumania := preload("res://works/third-winter/rules/campaign_rumania.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Session := preload("res://scripts/session/local_session.gd")
const Store := preload("res://scripts/session/native_store.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（2.5b）"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_range(expect)
	_check_exit_re(expect, data)
	_check_iasi(expect, data)
	_check_gate(expect, data)
	_check_rolls(expect, data)
	_check_command(expect, data)


## C13.1–C19.1 这一行的边界。
static func _check_range(expect: Callable) -> void:
	expect.call(CampaignRumania.in_exit_range("C13.1") and CampaignRumania.in_exit_range("C19.1"),
		"C13.1 与 C19.1 都在离图区间内")
	expect.call(not CampaignRumania.in_exit_range("C12.1")
		and not CampaignRumania.in_exit_range("C20.1")
		and not CampaignRumania.in_exit_range("C13.2")
		and not CampaignRumania.in_exit_range("B13.1"),
		"C12.1/C20.1/C13.2/B13.1 都不在区间内")


## 3 RE 苏军从区间离图即触发；不足 3 RE 不触发。
static func _check_exit_re(expect: Callable, data: Dictionary) -> void:
	var state := _state(data, 1)
	state.offMapExits = [{"side": "soviet", "hex": "C13.1", "re": 2, "turn": 3},
		{"side": "soviet", "hex": "C17.1", "re": 1, "turn": 3}]
	expect.call(is_equal_approx(CampaignRumania.exit_re(state), 3.0)
		and CampaignRumania.triggered(state), "C13.1+C17.1 合计 3 RE 触发 2.5b")
	var thin := _state(data, 1)
	thin.offMapExits = [{"side": "soviet", "hex": "C13.1", "re": 2, "turn": 3},
		{"side": "axis", "hex": "C19.1", "re": 5, "turn": 3}]
	expect.call(not CampaignRumania.triggered(thin), "轴心离图与不足 3 RE 都不触发")
	# 非战斗单位（运输/纯补给）离图不计入 3 RE；HQ 按每枚 1 RE 计入。
	var non_combat := _state(data, 1)
	non_combat.offMapExits = [
		{"side": "soviet", "hex": "C13.1", "re": 3, "combat": false, "kind": "transport"},
		{"side": "soviet", "hex": "C17.1", "re": 3, "combat": false, "kind": "land"}]
	expect.call(is_equal_approx(CampaignRumania.exit_re(non_combat), 0.0)
		and not CampaignRumania.triggered(non_combat), "非战斗单位离图不计 2.5b 的 3 RE")
	var hq_exits := _state(data, 1)
	hq_exits.offMapExits = [
		{"side": "soviet", "hex": "C13.1", "re": 1, "combat": true, "kind": "hq"},
		{"side": "soviet", "hex": "C17.1", "re": 1, "combat": true, "kind": "hq"},
		{"side": "soviet", "hex": "C19.1", "re": 1, "combat": true, "kind": "hq"}]
	expect.call(is_equal_approx(CampaignRumania.exit_re(hq_exits), 3.0)
		and CampaignRumania.triggered(hq_exits), "三枚 HQ 离图各计 1 RE，凑满 3 RE 触发")


## 苏军占 Iasi 两格（C25.20 / C26.20）即触发。
static func _check_iasi(expect: Callable, data: Dictionary) -> void:
	var state := _state(data, 1)
	state.opening.hexControl = {"C25.20": "soviet", "C26.20": "soviet"}
	expect.call(not CampaignRumania.triggered(state), "只有控制、没有驻军不能触发")
	_occupy(state)
	expect.call(CampaignRumania.triggered(state), "占 Iasi 两格触发 2.5b")
	state.opening.units.erase("test-iasi-east")
	expect.call(not CampaignRumania.triggered(state), "只占一格不触发")


## 未触发时掷骰被拒；非轴心被拒。
static func _check_gate(expect: Callable, data: Dictionary) -> void:
	var state := _state(data, 1)
	var early := CampaignRumania.roll(state, "axis", data)
	expect.call(not early.ok and early.errorCode == "rumania_not_triggered", "未触发时不能掷检查骰")
	_occupy(state)
	var wrong := CampaignRumania.roll(state, "soviet", data)
	expect.call(not wrong.ok and wrong.errorCode == "rumania_wrong_side", "苏军不掷罗马尼亚检查")
	# 缺补员段台账时干净拒绝，而不是点访问崩掉调用方（曾有整组断言因此静默失效）。
	var stripped := _state(data, 1)
	_occupy(stripped)
	stripped.erase("reinforcement")
	var no_window := CampaignRumania.roll(stripped, "axis", data)
	expect.call(not no_window.ok and no_window.errorCode == "rumania_no_reinforcement_window",
		"缺补员段台账时干净拒绝")


## 骰 1–3 投降并 +2 VP；4–6 只记触发。mulberry32 固定：seed 1 单骰 = 2，seed 2 单骰 = 6。
static func _check_rolls(expect: Callable, data: Dictionary) -> void:
	var state := _state(data, 1)
	_occupy(state)
	var done := CampaignRumania.roll(state, "axis", data)
	expect.call(done.ok, done.get("errorMessage", "投降骰可掷"))
	if done.ok:
		var after: Dictionary = done.value
		expect.call(bool(after.get("rumaniaSurrendered", false))
			and int(after.campaign.vp.score) == 2, "1–3 投降并 +2 VP")
		expect.call(int(after.campaign.get("rumaniaWithdrawnCount", 0)) >= 25
			and not bool(after.campaign.get("rumaniaWithdrawalPending", true)),
			"投降后图上原有的罗军全撤出（nation=Rum）")
		expect.call(int(after.campaign.get("rumaniaWithdrawnAircraft", 0)) == 3, "罗军飞机一并撤出")
		expect.call(_all_rumanian_off_board(after, data), "撤出的罗军不再占格")
		expect.call((after.reinforcement.window.rolls as Array).size() == 1,
			"检查骰记入补员段掷骰台账")
		state.campaign.rumaniaTriggered = false
		state.opening.hexControl = {}
		var again := CampaignRumania.roll(after, "axis", data)
		expect.call(not again.ok and again.errorCode == "rumania_already_surrendered",
			"投降后不再掷检查骰")
	var miss := _state(data, 2)
	_occupy(miss)
	var rolled := CampaignRumania.roll(miss, "axis", data)
	expect.call(rolled.ok and not bool(rolled.value.get("rumaniaSurrendered", true))
		and bool(rolled.value.campaign.get("rumaniaTriggered", false)),
		"4–6 不投降但记下触发")
	if rolled.ok:
		var after: Dictionary = rolled.value
		var repeat := CampaignRumania.roll(after, "axis", data)
		expect.call(repeat.get("errorCode") == "rumania_already_checked", "同回合不可重掷")
		after.turn += 1
		after.opening.units.erase("test-iasi-east")
		expect.call(not CampaignRumania.due(after, "axis"), "下回合伊阿希失守后检查不再到期")


static func _check_command(expect: Callable, data: Dictionary) -> void:
	var state := _state(data, 1)
	_occupy(state)
	var opened := Session.resume(data, {"state": state, "revision": 0, "receipts": []})
	expect.call(opened.ok, "罗马尼亚检查 · 会话可以续接补员窗口")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var bypass: Dictionary = session.dispatch({"kind": "command", "action": {"type": "roll-campaign-replacements"}})
	expect.call(bypass.get("errorCode") == "rumania_check_required" and session.revision() == 0,
		"罗马尼亚检查 · 不能提前结算普通补员")
	var menu: Array = session.view().actions
	expect.call(not menu.is_empty() and menu[0].actions[0].type == CampaignRumania.TYPE_ROLL,
		"罗马尼亚检查 · 权威命令出现在菜单首项")
	if menu.is_empty():
		return
	var applied: Dictionary = session.dispatch({"kind": "apply", "key": menu[0].key})
	expect.call(applied.ok and session.state().get("rumaniaSurrendered") == true and session.revision() == 1,
		"罗马尼亚检查 · 实际按钮落账")
	if not applied.ok:
		return
	var envelope := Store.envelope(session.record(), data.fingerprint)
	expect.call(Store.restore(envelope, data.fingerprint, data).ok, "罗马尼亚撤出后的盘面可续档")


static func _occupy(state: Dictionary) -> void:
	for row: Dictionary in [{"id": "test-iasi-west", "hex": "C25.20"}, {"id": "test-iasi-east", "hex": "C26.20"}]:
		state.opening.units[row.id] = {"side": "soviet", "combat": true, "hex": row.hex,
			"definition": "test-infantry"}


static func _all_rumanian_off_board(state: Dictionary, data: Dictionary) -> bool:
	for unit_id: Variant in CampaignRumania.rumanian_units(state, data):
		var unit: Dictionary = state.opening.units[unit_id]
		if str(unit.get("hex", "")) != "" or unit.get("withdrawn") != true:
			return false
	return true


static func _state(data: Dictionary, seed: int) -> Dictionary:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var record: Dictionary = created.value
	var state: Dictionary = record.state
	state.rng = Rng.create_rng_state(float(seed))
	state.opening.hexControl = {}
	state["offMapExits"] = []
	state["rumaniaSurrendered"] = false
	state.campaign["rumaniaTriggered"] = false
	state.campaign["rumaniaWithdrawalPending"] = false
	state.campaign.vp.score = 0
	state.campaign.vp.ledger = []
	# 2.5b 的检查骰只在轴心补员阶段掷：create_record 只建到 setup，要按真实补员段形态补上
	# reinforcement（stage + window.rolls），否则 roll() 里的台账写入会落空。
	state.cursor = {"first": state.opening.seat, "phasing": "axis", "phase": "reinforcement"}
	state["reinforcement"] = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": "variable-replacements", "rolls": []}}
	return state
