extends RefCounted

## 作品级战役回合的通用机械（L2）。
##
## 只放"换哪本剧本都一样"的部分：命令提交收口、飞机整备关闭、增援开局关闭、
## 预回合天气/事件判定序列、首回合跳表。剧本自己的动作表与阶段路由留在剧本层，
## 通过 hooks 注入——本模块不认识任何剧本号、阶段名或胜利条件。
##
## hooks 约定（缺项即视为该剧本没有这一环）：
##   "apply"        Callable(state, actor, action, data) -> Result   剧本动作分发
##   "victory"      Dictionary{ "sudden_death": Callable(score)->String,
##                              "finish": Callable(state, winner, reason)->Dictionary }
##   "on_end_game"  Callable(state) -> Dictionary                    天气致终局时的收尾

const CommandLog := preload("res://scripts/core/command_log.gd")
const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const CampaignWeather := preload("res://works/third-winter/rules/campaign_weather.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const ScenarioFlags := preload("res://works/third-winter/rules/campaign_scenario_flags.gd")


## 提交收口：先过命令日志（座位、幂等、revision），成功后再问剧本"这一手是否已分胜负"。
static func submit(record: Dictionary, seat: String, command: Dictionary,
		data: Dictionary, hooks: Dictionary) -> Dictionary:
	var apply_fn: Callable = hooks.get("apply")
	var victory: Dictionary = hooks.get("victory", {})
	return CommandLog.accept_command(record, seat, command,
		func(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
			var settled: Dictionary = apply_fn.call(state, actor, action, data)
			if not settled.ok or str(settled.value.get("cursor", {}).get("phase", "")) == "ended":
				return settled
			if not victory.has("sudden_death") or not victory.has("finish"):
				return settled
			var subject: Variant = settled.value
			if victory.has("score"):
				subject = (victory.get("score") as Callable).call(settled.value)
			var winner := str((victory.get("sudden_death") as Callable).call(subject))
			if winner != "":
				settled.value = (victory.get("finish") as Callable).call(settled.value, winner, "sudden-death")
			return settled)


## 第 1 回合剧本固定先手直接整备；第 2 回合起先进入先手判定（OCS 2.3）。
static func after_event_cursor(state: Dictionary, default_seat: String) -> Dictionary:
	var first := str(state.get("cursor", {}).get("first",
		state.get("opening", {}).get("first", default_seat)))
	if int(state.get("turn", 1)) <= 1:
		return PhaseOrder.player_turn_start(first)
	return {"first": first, "phasing": first, "phase": "pre-turn", "segment": "initiative"}


## 整备关闭：交给 recover 回填本回合可用的轰炸/舰炮，然后进增援开局。
static func complete_refit(state: Dictionary, actor: String, kind: String, data: Dictionary,
		refit_action: String, recover: Callable) -> Dictionary:
	if kind != refit_action:
		return Result.failure("campaign_action_unavailable", "这项战役操作尚未迁移")
	var cursor: Dictionary = state.cursor
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_refit_wrong_side", "只有当前行动方可以结束飞机整备")
	var next: Dictionary = state.duplicate(true)
	next.cursor = PhaseOrder.advance_cursor(cursor, actor)
	next.reinforcement = {"stage": "opening"}
	if recover.is_valid():
		recover.call(next, actor, data)
	next.erase("refittedBases")
	return Result.success(next)


## 增援开局窗口：剧本的可选初设已在导出包里落盘，本版没有待决义务。
static func close_reinforcement_opening(state: Dictionary, actor: String, kind: String,
		close_action: String) -> Dictionary:
	if kind != close_action:
		return Result.failure("campaign_action_unavailable", "这项战役操作尚未迁移")
	var cursor: Dictionary = state.cursor
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_reinforcement_wrong_side", "只有当前行动方可以关闭增援开局")
	if str(state.get("reinforcement", {}).get("stage", "")) != "opening":
		return Result.failure("campaign_reinforcement_opening_closed", "增援开局已经关闭")
	var next: Dictionary = state.duplicate(true)
	next.reinforcement = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": "scheduled", "rolls": []}}
	return Result.success(next)


## 预回合天气：第 1 回合用剧本指定值，之后按作品天气表掷骰（TTW 1.4b/1.8）。
## endGame 的收尾交给 on_end_game——通用层不知道这本剧本按什么判胜负。
static func weather_step(state: Dictionary, data: Dictionary, on_end_game: Callable,
		random_events: bool, april_end := true) -> Dictionary:
	var cursor: Dictionary = state.cursor
	if str(cursor.get("segment", "")) != "weather":
		return Result.failure("campaign_weather_not_due", "当前不是天气判定步骤")
	var date_parts: PackedStringArray = str(state.when.date).split("-")
	var date := {"month": int(date_parts[1]), "day": int(date_parts[2])}
	var opening: Dictionary = state.get("opening", {})
	var prescribed: Dictionary = opening.get("weather", {}) if int(state.get("turn", 1)) == 1 else {}
	var holder := {"rng": state.get("rng", {}), "rolls": (state.get("preTurnRolls", []) as Array).duplicate(true)}
	var turn := int(state.get("turn", 1))
	var throw := func(check: String) -> int:
		var drawn := roll_check(holder.rng, holder.rolls, turn, check)
		if not drawn.get("ok", false):
			return 0
		holder.rng = drawn.value.rng
		return int(drawn.value.value)
	var resolved := CampaignWeather.resolve(date, state.get("weatherHistory", {}), throw, prescribed,
		CampaignWeather.THAW_TIMING, april_end)
	if not resolved.get("ok", false):
		return Result.failure(str(resolved.get("reason", "weather-unavailable")), "天气判定失败")
	var next: Dictionary = state.duplicate(true)
	next["rng"] = holder.rng
	next["preTurnRolls"] = holder.rolls
	next.weather = resolved.weather
	next.weatherHistory = resolved.state
	if resolved.removeFerries:
		next.ferries = []
	# C-21 的"下回合自动先手"在回合初生效。
	if next.has("initiativeAutoNext"):
		next["initiativeAuto"] = str(next.initiativeAutoNext)
		next.erase("initiativeAutoNext")
	if resolved.endGame:
		if not on_end_game.is_valid():
			return Result.failure("campaign_endgame_unhandled", "剧本没有注入终局处理")
		return Result.success(on_end_game.call(next))
	# 数据层显式关闭随机事件时（如不用随机事件的剧本），直接跳到事件后的正式步骤。
	if random_events:
		next.cursor.segment = "random-event"
	else:
		next.cursor = after_event_cursor(next, default_seat(state))
	return Result.success(next)


## 随机事件判定：类别 1d6，6 = 本回合无事件；否则两枚 event-code 拼成 10a+b，5 = rare。
static func event_step(state: Dictionary, default_seat: String) -> Dictionary:
	var cursor: Dictionary = state.cursor
	if str(cursor.get("segment", "")) != "random-event" or cursor.has("event"):
		return Result.failure("campaign_event_not_due", "当前不是随机事件判定步骤")
	var next: Dictionary = state.duplicate(true)
	var rng: Dictionary = next.rng
	var rolls: Array = next.preTurnRolls
	var category := roll_check(rng, rolls, int(next.turn), "event-category")
	if not category.ok:
		return category
	rng = category.value.rng

	if int(category.value.value) == 6:
		next.rng = rng
		next.preTurnRolls = rolls
		next.cursor = after_event_cursor(next, default_seat)
		return Result.success(next)

	var first_code := roll_check(rng, rolls, int(next.turn), "event-code")
	if not first_code.ok:
		return first_code
	rng = first_code.value.rng
	var second_code := roll_check(rng, rolls, int(next.turn), "event-code")
	if not second_code.ok:
		return second_code
	rng = second_code.value.rng
	next.rng = rng
	next.preTurnRolls = rolls
	next.cursor["event"] = {"table": "rare" if int(category.value.value) == 5 else "common",
		"code": 10 * int(first_code.value.value) + int(second_code.value.value)}
	return Result.success(next)


static func default_seat(state: Dictionary) -> String:
	return str(state.get("opening", {}).get("seat", ""))


## 连续同 check 的掷骰合并成一条 preTurnRolls，格式对齐 TS preTurnDice。
static func roll_check(rng: Dictionary, rolls: Array, turn: int, check: String) -> Dictionary:
	var before := int(rng.drawCount)
	var draw := Rng.roll_die(rng)
	if not draw.ok:
		return draw
	var next_rng: Dictionary = draw.value.rng
	var face := int(draw.value.value)
	if not rolls.is_empty() and str(rolls.back().check) == check:
		var previous: Dictionary = rolls.back()
		previous.dice.faces.append(face)
		previous.dice.count += 1
		previous.dice.total += face
		previous.after = int(next_rng.drawCount)
	else:
		rolls.append({
			"turn": turn, "phase": "pre-turn", "segment": "random-event",
			"check": check, "before": before, "after": int(next_rng.drawCount),
			"dice": {"faces": [face], "count": 1, "total": face},
		})
	return Result.success({"rng": next_rng, "value": face})


## 首回合跳表：数据层的 firstTurnSkips 说这张表本回合不掷。
static func first_turn_skip(data: Dictionary, state: Dictionary, which: String) -> bool:
	if int(state.get("turn", 1)) != 1:
		return false
	var scenario: Variant = data.get("view", {}).get("scenario", {})
	if not scenario is Dictionary:
		return false
	var skips: Variant = (scenario as Dictionary).get("firstTurnSkips", {})
	return skips is Dictionary and bool((skips as Dictionary).get(which, false))


## 把"本回合跳过"落成可执行动作：只关窗口，不补数据缺口。
static func skip_first_turn_tables(state: Dictionary, actor: String, which: String,
		data: Dictionary, source: String) -> Dictionary:
	if which != "supply" and which != "replacements":
		return Result.failure("campaign_skip_not_due", "未知的跳表类别")
	# 07/09 没有补员表：旧存档停在补员段时也允许直接放行到重建合并。
	var no_table := which == "replacements" and not ScenarioFlags.has_replacements(data, actor)
	if not no_table and not first_turn_skip(data, state, which):
		return Result.failure("campaign_skip_not_due", "本回合不适用剧本跳表")
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_skip_not_due", "只有当前行动方在增援阶段可以跳表")
	var window: Dictionary = state.get("reinforcement", {}).get("window", {})
	var segment := str(window.get("segment", ""))
	if which == "supply":
		if segment != "supply" or window.get("supplyAward") != null:
			return Result.failure("campaign_skip_not_due", "当前不是尚未掷骰的补给段")
	else:
		if segment != "variable-replacements" or window.get("replacementAward") != null:
			return Result.failure("campaign_skip_not_due", "当前不是尚未掷骰的补员段")
	var next: Dictionary = state.duplicate(true)
	if which == "supply":
		next.reinforcement.window.supplyAward = {"status": "skipped", "pools": [],
			"grossTokens": 0, "tokensToPlace": 0, "skippedBy": source}
		next.reinforcement.window.segment = ScenarioFlags.after_supply_segment(data, actor)
	else:
		next.reinforcement.window.replacementAward = {"skipped": true, "skippedBy": source}
		next.reinforcement.window.specialReplacements = []
		next.reinforcement.window.segment = "rebuild-consolidate"
	return Result.success(next)
