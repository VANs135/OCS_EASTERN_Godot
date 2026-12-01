extends RefCounted

## 条款：无（战役回合共用引擎与剧本 01 适配层的边界核对）
##
## 第 1 步把 `dnieper_campaign.gd` 的通用机械上收 `campaign_turn_engine.gd`。
## 本用例给引擎喂一个"假剧本"（桩 apply + 桩胜利判定），证明它不认识 01：
## 换掉动作表与胜利条件后照样能跑完提交、整备、增援、跳表这几环。

const CampaignTurnEngine := preload("res://works/third-winter/rules/campaign_turn_engine.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const Result := preload("res://scripts/core/result.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_submit_with_stub_script(expect)
	_test_cursor_and_refit(expect)
	_test_reinforcement_opening(expect)
	_test_skip_parity(expect)
	_test_no_scenario_coupling(expect)


static func _blank_state(turn: int = 1) -> Dictionary:
	var record: Dictionary = DnieperCampaign.create_record(
		{"units": {}, "pieces": {}, "dumps": {}}, 5.0, { "scenarioId": "01-dnepr-battles", "view": { "scenario": { "first": "soviet", "turns": 63 }, "firstTurn": { "date": "1943-09-26", "ground": "dry", "flight": "normal", "vp": 0 } } }).value
	var state: Dictionary = record.duplicate(true)
	state["turn"] = turn
	return state


## 假剧本：动作表只打标记，胜利判定固定归 axis。
static func _stub(tally: Dictionary) -> Dictionary:
	return {
		"apply": func(state: Dictionary, actor: String, action: Dictionary, payload: Dictionary) -> Dictionary:
			tally["apply"] = int(tally.get("apply", 0)) + 1
			var next: Dictionary = state.duplicate(true)
			next["stub"] = str(action.get("type", ""))
			return Result.success(next),
		"victory": {
			"score": func(_state: Dictionary) -> int:
				return 0,
			"sudden_death": func(_score: int) -> String:
				return "axis",
			"finish": func(state: Dictionary, winner: String, reason: String) -> Dictionary:
				var next: Dictionary = state.duplicate(true)
				next["cursor"] = {"phase": "ended"}
				next["winner"] = winner
				next["endedBy"] = reason
				return next,
		},
	}


static func _test_submit_with_stub_script(expect: Callable) -> void:
	var tally := {}
	var record: Dictionary = DnieperCampaign.create_record(
		{"units": {}, "pieces": {}, "dumps": {}}, 5.0, { "scenarioId": "01-dnepr-battles", "view": { "scenario": { "first": "soviet", "turns": 63 }, "firstTurn": { "date": "1943-09-26", "ground": "dry", "flight": "normal", "vp": 0 } } }).value
	var settled: Dictionary = CampaignTurnEngine.submit(record, "soviet",
		{"id": "stub-1", "action": {"type": "stub-move"},
		"expectedRevision": int(record.revision)}, {}, _stub(tally))
	expect.call(settled.get("ok", false), "假剧本的合法动作被接收 %s" % str(settled))
	expect.call(int(tally.get("apply", 0)) == 1, "动作表被调用恰好一次 %s" % str(tally))
	var after: Dictionary = settled.value.record.state
	expect.call(str(after.get("stub", "")) == "stub-move", "动作结果留在 state 上")
	expect.call(str(after.get("cursor", {}).get("phase", "")) == "ended", "突判胜负即收局")
	expect.call(str(after.get("winner", "")) == "axis", "收局写入引擎外的胜利判定结论")

	# apply 失败时不问胜负。
	var deny := func(_state: Dictionary, _actor: String, _action: Dictionary, _payload: Dictionary) -> Dictionary:
		return Result.failure("stub_denied", "假剧本拒绝")
	var bad := {"apply": deny, "victory": {"sudden_death": func(_s: int) -> String: return "axis"}}
	var rejected: Dictionary = CampaignTurnEngine.submit(record, "soviet",
		{"id": "stub-2", "action": {"type": "stub-move"},
		"expectedRevision": int(record.revision)}, {}, bad)
	expect.call(not rejected.get("ok", false), "动作被拒时提交也失败")
	expect.call(str(rejected.get("errorCode", "")) != "", "拒绝带原因码")

	# 没有胜利判定就只走动作，不强行收局。
	var idle := func(state: Dictionary, _a: String, _b: Dictionary, _c: Dictionary) -> Dictionary:
		return Result.success(state.duplicate(true))
	var plain: Dictionary = CampaignTurnEngine.submit(record, "soviet",
		{"id": "stub-3", "action": {"type": "stub-move"},
		"expectedRevision": int(record.revision)}, {}, {"apply": idle})
	expect.call(plain.get("ok", false), "只有动作表也能提交")
	expect.call(str(plain.value.get("cursor", {}).get("phase", "")) != "ended", "无胜利判定就不收局")


static func _test_cursor_and_refit(expect: Callable) -> void:
	var turn1 := _blank_state(1)
	turn1["opening"]["first"] = "axis"
	var first: Dictionary = CampaignTurnEngine.after_event_cursor(turn1, "soviet")
	expect.call(str(first.get("phase", "")) == "aircraft-refit", "第 1 回合事件后直接整备")
	expect.call(str(first.get("first", "")) == "axis", "先手取自 opening")
	var turn2 := _blank_state(2)
	var second: Dictionary = CampaignTurnEngine.after_event_cursor(turn2, "soviet")
	expect.call(str(second.get("phase", "")) == "pre-turn", "第 2 回合先回预回合")
	expect.call(str(second.get("segment", "")) == "initiative", "预回合从先手判定起")

	var state := _blank_state(1)
	state["cursor"] = {"first": "soviet", "phasing": "soviet", "phase": "aircraft-refit"}
	var wrong_kind: Dictionary = CampaignTurnEngine.complete_refit(state, "soviet", "not-refit", {},
		DnieperCampaign.REFIT_ACTION, Callable())
	expect.call(str(wrong_kind.get("errorCode", "")) == "campaign_action_unavailable", "非整备动作不受理")
	var wrong_side: Dictionary = CampaignTurnEngine.complete_refit(state, "axis", DnieperCampaign.REFIT_ACTION,
		{}, DnieperCampaign.REFIT_ACTION, Callable())
	expect.call(str(wrong_side.get("errorCode", "")) == "campaign_refit_wrong_side", "非当前行动方不能收整备")

	var recovered := {}
	var done: Dictionary = CampaignTurnEngine.complete_refit(state, "soviet", DnieperCampaign.REFIT_ACTION, {},
		DnieperCampaign.REFIT_ACTION,
		func(next: Dictionary, caller: String, payload: Dictionary) -> void:
			recovered["side"] = caller
			recovered["payload"] = payload)
	expect.call(done.get("ok", false), "整备正常收口")
	expect.call(str(done.value.get("cursor", {}).get("phase", "")) == "reinforcement", "整备收口进增援")
	expect.call(str(done.value.get("reinforcement", {}).get("stage", "")) == "opening", "增援从开局段起")
	expect.call(str(recovered.get("side", "")) == "soviet", "回填回调拿到当前行动方")


static func _test_reinforcement_opening(expect: Callable) -> void:
	var state := _blank_state(1)
	state["cursor"] = {"first": "soviet", "phasing": "soviet", "phase": "reinforcement"}
	state["reinforcement"] = {"stage": "opening"}
	var closing: Dictionary = CampaignTurnEngine.close_reinforcement_opening(state, "soviet",
		DnieperCampaign.REINFORCEMENT_OPENING_ACTION, DnieperCampaign.REINFORCEMENT_OPENING_ACTION)
	expect.call(closing.get("ok", false), "增援开局可以关闭")
	expect.call(str(closing.value.get("reinforcement", {}).get("stage", "")) == "ordinary", "关闭后进常规增援")
	expect.call(str(closing.value.reinforcement.window.get("segment", "")) == "scheduled",
		"常规增援从日程段起")
	var twice: Dictionary = CampaignTurnEngine.close_reinforcement_opening(closing.value, "soviet",
		DnieperCampaign.REINFORCEMENT_OPENING_ACTION, DnieperCampaign.REINFORCEMENT_OPENING_ACTION)
	expect.call(str(twice.get("errorCode", "")) == "campaign_reinforcement_opening_closed", "开局只能关一次")


static func _test_skip_parity(expect: Callable) -> void:
	var data := {"view": {"scenario": {"firstTurnSkips": {"supply": true, "replacements": true}}}}
	var state := _blank_state(1)
	expect.call(CampaignTurnEngine.first_turn_skip(data, state, "supply"), "引擎认第 1 回合的跳表声明")
	expect.call(CampaignTurnEngine.first_turn_skip(data, state, "supply")
		== DnieperCampaign.first_turn_skip(data, state, "supply"), "剧本壳与引擎同一结论")
	var later := _blank_state(2)
	expect.call(not CampaignTurnEngine.first_turn_skip(data, later, "supply"), "第 2 回合不再跳表")
	expect.call(not CampaignTurnEngine.first_turn_skip({"view": {}}, state, "supply"), "无声明就不跳")

	var armed := _blank_state(1)
	armed["cursor"] = {"first": "soviet", "phasing": "soviet", "phase": "reinforcement"}
	armed["reinforcement"] = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": "supply", "rolls": []}}
	var skipped: Dictionary = CampaignTurnEngine.skip_first_turn_tables(armed, "soviet", "supply", data,
		DnieperCampaign.SKIP_SOURCE)
	expect.call(skipped.get("ok", false), "跳补给表动作成功")
	expect.call(str(skipped.value.reinforcement.window.supplyAward.get("skippedBy", ""))
		== DnieperCampaign.SKIP_SOURCE, "跳表记账带上剧本出处")
	expect.call(str(skipped.value.reinforcement.window.get("segment", "")) == "variable-replacements",
		"补给段之后进可变补员段")
	var unknown: Dictionary = CampaignTurnEngine.skip_first_turn_tables(armed, "soviet", "weather", data,
		DnieperCampaign.SKIP_SOURCE)
	expect.call(str(unknown.get("errorCode", "")) == "campaign_skip_not_due", "未知跳表类别不受理")
	var early := _blank_state(1)
	early["cursor"] = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	var zoned: Dictionary = CampaignTurnEngine.skip_first_turn_tables(early, "soviet", "supply", data,
		DnieperCampaign.SKIP_SOURCE)
	expect.call(str(zoned.get("errorCode", "")) == "campaign_skip_not_due", "只有增援阶段能跳表")


## 架构护栏：共用引擎里不许出现剧本号/剧本名，否则它就不是共用层了。
static func _test_no_scenario_coupling(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string(
		"res://works/third-winter/rules/campaign_turn_engine.gd")
	var leaks: Array = []
	for token in ["dnepr", "Dnieper", "dnieper", "01-dnepr-battles"]:
		if source.contains(token):
			leaks.append(token)
	expect.call(leaks.is_empty(), "共用引擎不认任何剧本：%s" % str(leaks))
