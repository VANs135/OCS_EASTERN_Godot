extends RefCounted

## TTW 1.9 随机事件：步骤门禁、结算落账、一次性事件、年份前置、表外代码、结算后进飞机整备。
## 事件表取自 01 数据包 campaign.events.table（common 27 行 / rare 19 行）。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Events := preload("res://works/third-winter/rules/campaign_events.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const TYPE := "resolve-campaign-event"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（1.9 事件）"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_gate(expect, data)
	_check_settle(expect, data)
	_check_auto_initiative(expect, data)
	_check_once(expect, data)
	_check_precondition(expect, data)
	_check_table_miss(expect, data)


## 第 1 回合的随机事件步骤：cursor 落在 pre-turn / random-event，事件记录挂在 cursor.event。
static func _state(data: Dictionary, code: int, table := "common") -> Dictionary:
	var created := Campaign.create_record(data.opening, 1.0, data)
	var st: Dictionary = created.value.state
	st.cursor = {"first": "axis", "phasing": "axis", "phase": "pre-turn", "segment": "random-event",
		"event": {"table": table, "code": code}}
	return st


static func _check_gate(expect: Callable, data: Dictionary) -> void:
	var wrong_step := _state(data, 11)
	wrong_step.cursor["phase"] = "aircraft-refit"
	var refused := Events.apply(wrong_step, "axis", {"type": TYPE}, data)
	expect.call(not refused.ok and refused.errorCode == "campaign_event_not_due", "不在事件步骤时拒绝结算")
	var wrong_kind := Events.apply(_state(data, 11), "axis", {"type": "other"}, data)
	expect.call(not wrong_kind.ok and wrong_kind.errorCode == "campaign_action_unavailable", "非事件动作类型拒绝")
	var no_event := _state(data, 11)
	no_event.cursor.erase("event")
	var missing := Events.apply(no_event, "axis", {"type": TYPE}, data)
	expect.call(not missing.ok and missing.errorCode == "campaign_event_missing", "没掷事件时拒绝结算")


static func _check_settle(expect: Callable, data: Dictionary) -> void:
	# common 11 = Luftwaffe Reserves：轴心 +2 空军补员。
	var done := Events.apply(_state(data, 11), "axis", {"type": TYPE}, data)
	expect.call(done.ok, done.get("errorMessage", "common 11 可结算"))
	if not done.ok:
		return
	var after: Dictionary = done.value
	var log: Dictionary = after.eventLog[after.eventLog.size() - 1]
	expect.call(str(log.outcome) == "settled" and str(log.id) == "C-11"
		and (log.applied as Array).size() == 1, "C-11 结算并记入事件日志")
	expect.call(str(after.cursor.phase) == "aircraft-refit", "第 1 回合结算后进飞机整备")


static func _check_auto_initiative(expect: Callable, data: Dictionary) -> void:
	# common 16 = autoInitiative：先手直接指定。
	var done := Events.apply(_state(data, 16), "axis", {"type": TYPE}, data)
	expect.call(done.ok, done.get("errorMessage", "common 16 可结算"))
	if not done.ok:
		return
	var after: Dictionary = done.value
	expect.call(after.has("initiativeAuto") and str(after.initiativeAuto) in ["axis", "soviet"],
		"autoInitiative 落到 initiativeAuto")


static func _check_once(expect: Callable, data: Dictionary) -> void:
	# common 12–13 = Dispute，once：第一次落方面军进攻锁定，第二次作 no event。
	var first := Events.apply(_state(data, 12), "axis", {"type": TYPE}, data)
	expect.call(first.ok, first.get("errorMessage", "common 12 可结算"))
	if not first.ok:
		return
	var first_log: Dictionary = first.value.eventLog[first.value.eventLog.size() - 1]
	expect.call(str(first_log.outcome) == "settled" and (first_log.pending as Array).is_empty(),
		"C-12-13 已接入方面军进攻锁定")
	expect.call(int(first.value.campaign.events.modifiers.get("frontOffensiveLockUntil", 0)) >= 2,
		"C-12-13 写入本回合与下回合的进攻锁定")
	for front: Dictionary in first.value.campaign.fronts:
		expect.call(int(front.get("lockOffensiveUntilTurn", 0)) >= 2,
			"C-12-13 每个苏军方面军都带锁定回合")
	var again_state: Dictionary = first.value
	again_state.cursor = {"first": "axis", "phasing": "axis", "phase": "pre-turn", "segment": "random-event",
		"event": {"table": "common", "code": 13}}
	var again := Events.apply(again_state, "axis", {"type": TYPE}, data)
	expect.call(again.ok, again.get("errorMessage", "common 13 可结算"))
	if not again.ok:
		return
	var second_log: Dictionary = again.value.eventLog[again.value.eventLog.size() - 1]
	expect.call(str(second_log.outcome) == "already-used" and str(second_log.id) == "C-12-13",
		"一次性事件第二次作 no event")


static func _check_precondition(expect: Callable, data: Dictionary) -> void:
	# common 14 = Hungarian Puppet Government，前置 year:1944；01 剧本开局 1943-09-26。
	var done := Events.apply(_state(data, 14), "axis", {"type": TYPE}, data)
	expect.call(done.ok, done.get("errorMessage", "common 14 可结算"))
	if not done.ok:
		return
	var log: Dictionary = done.value.eventLog[done.value.eventLog.size() - 1]
	expect.call(str(log.outcome) == "precondition-year", "1943 年不满足 year:1944 前置")


static func _check_table_miss(expect: Callable, data: Dictionary) -> void:
	var done := Events.apply(_state(data, 99), "axis", {"type": TYPE}, data)
	expect.call(done.ok, done.get("errorMessage", "表外代码仍走完流程"))
	if not done.ok:
		return
	var log: Dictionary = done.value.eventLog[done.value.eventLog.size() - 1]
	expect.call(str(log.outcome) == "event-table-unavailable", "表外代码记 event-table-unavailable")
