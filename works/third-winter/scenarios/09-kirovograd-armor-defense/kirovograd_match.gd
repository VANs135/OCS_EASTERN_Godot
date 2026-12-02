extends RefCounted

## TTW S09 基洛沃格勒装甲防御 — 原生对局命令入口。
## 初设走本剧本 deployment.gd；各回合采用规定天气（p.62）。
## 回合结算、换边与终局由回合接线交给作品层。

const CommandLog := preload("res://scripts/core/command_log.gd")
const Deployment := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/deployment.gd")
const CampaignTurnEngine := preload("res://works/third-winter/rules/campaign_turn_engine.gd")
const CampaignInitiative := preload("res://works/third-winter/rules/campaign_initiative.gd")
const Turn := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/kirovograd_turn.gd")
const Result := preload("res://scripts/core/result.gd")


static func submit(record: Dictionary, seat: String, command: Dictionary, data: Dictionary) -> Dictionary:
	return CommandLog.accept_command(record, seat, command, _apply.bind(data))


static func _apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if str(state.get("kind", "")) == "setup":
		return Deployment.apply_action(state, actor, action, data)
	match str(action.get("type", "")):
		"determine-campaign-weather":
			return _determine_weather(state, actor)
		CampaignInitiative.TYPE_ROLL, CampaignInitiative.TYPE_ELECT:
			return CampaignInitiative.apply(state, actor, action, data)
	return Turn.apply(state, actor, action, data)


static func _determine_weather(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "pre-turn" or str(cursor.get("segment", "")) != "weather":
		return Result.failure("weather_window", "当前不在天气步骤")
	var opening: Dictionary = state.get("opening", {})
	var first := str(cursor.get("first", opening.get("first", "soviet")))
	if actor != first:
		return Result.failure("wrong_actor", "请由先手方确定天气")
	var preset: Variant = opening.get("weather")
	if not preset is Dictionary:
		return Result.failure("missing_weather", "09 数据包缺少规定天气")
	state["weather"] = (preset as Dictionary).duplicate(true)
	state["cursor"] = CampaignTurnEngine.after_event_cursor(state, first)
	return Result.success(state)
