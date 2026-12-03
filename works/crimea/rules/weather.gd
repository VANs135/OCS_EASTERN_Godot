extends RefCounted

## Crimea v1.1 §1.1g、§1.4c 与 2024-06-29 勘误：天气、飞行、刻赤冰情。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const GROUND := ["dry", "mud", "freeze"]
const FLIGHT := ["normal", "limited"]
const TURN_DAYS := [1, 5, 8, 12, 15, 19, 22, 26, 29]
const NORMAL_FLIGHT_MAX := {"dry": 5, "mud": 3, "freeze": 1}
const FREEZE_TRACK := "fall"
const THAW_TRACK := "spring"
const INACTIVE_TRACK := "inactive"
## 各月 Dry / Mud 的累计骰上限，其余骰为 Freeze。10、11 月另分上下半月。
const GROUND_MONTH := [[0, 0], [0, 1], [1, 5], [4, 6], [6, 6], [6, 6],
	[6, 6], [6, 6], [6, 6], [3, 6], [4, 4], [1, 1]]


## 首回合由剧本提供 ground/flight，跳过掷骰。每个后续天气骰都是 1D6。
static func weather_for_turn(date: String, first_turn_weather: Dictionary = {},
		ground_roll := 0, flight_roll := 0) -> Dictionary:
	var parsed := parse_turn_date(date)
	if not parsed.ok:
		return parsed
	var month: int = parsed.value.month
	var ice_track := _ice_track_for_month(month)
	if not first_turn_weather.is_empty():
		var ground: Variant = first_turn_weather.get("ground")
		var flight: Variant = first_turn_weather.get("flight")
		if not GROUND.has(ground) or not FLIGHT.has(flight):
			return Result.failure("crimea:weather-setup", "剧本须指定合法的首回合地面与飞行条件")
		return Result.success({"ground": ground, "flight": flight, "rolled": false, "iceTrack": ice_track})
	if not _valid_die(ground_roll) or not _valid_die(flight_roll):
		return Result.failure("crimea:weather-roll", "地面与飞行天气各需 1 至 6 的骰值")
	var day: int = parsed.value.day
	var limits: Array = GROUND_MONTH[month - 1]
	if month == 10 and day > 15:
		limits = [2, 6]
	elif month == 11 and day >= 15:
		limits = [2, 2]
	var ground: String
	if ground_roll <= limits[0]:
		ground = "dry"
	elif ground_roll <= limits[1]:
		ground = "mud"
	else:
		ground = "freeze"
	return Result.success({"ground": ground,
		"flight": "normal" if flight_roll <= NORMAL_FLIGHT_MAX[ground] else "limited",
		"rolled": true, "iceTrack": ice_track})


## 勘误划分秋季和春季轨，未给月份边界。Map F 日历在 10 月至次年 1 月跑冻结轨，
## 2 月至 4 月跑解冻轨，5 月至 9 月不推进冰情。
static func _ice_track_for_month(month: int) -> String:
	if month == 1 or month >= 10:
		return FREEZE_TRACK
	return THAW_TRACK if month <= 4 else INACTIVE_TRACK


static func parse_turn_date(date: String) -> Dictionary:
	var fields := date.split("-")
	if fields.size() != 3 or date.length() != 10 \
			or not fields[0].is_valid_int() or not fields[1].is_valid_int() or not fields[2].is_valid_int():
		return Result.failure("crimea:turn-date", "需使用有效的 YYYY-MM-DD 回合日")
	var year := int(fields[0])
	var month := int(fields[1])
	var day := int(fields[2])
	if year < 1 or month < 1 or month > 12 or not TURN_DAYS.has(day) \
			or (month == 2 and day == 29) or date != "%04d-%02d-%02d" % [year, month, day]:
		return Result.failure("crimea:turn-date", "日期 %s 不在回合轨" % date)
	return Result.success({"year": year, "month": month, "day": day})


static func initial_ice(frozen := false, streak := 0) -> Dictionary:
	return {"turn": 0, "frozen": frozen, "streak": streak, "changeNextTurn": false}


## 第三次达成先记入 changeNextTurn，下一回合才执行。首回合预设地况照常计数。
## initial_ice 的初始进度指首回合开始前已累计的天气。
static func advance_ice(prior: Dictionary, turn: int, weather: Dictionary) -> Dictionary:
	var previous: Variant = prior.get("turn")
	var frozen_value: Variant = prior.get("frozen")
	var streak_value: Variant = prior.get("streak")
	var pending: Variant = prior.get("changeNextTurn")
	var ground: Variant = weather.get("ground")
	var rolled: Variant = weather.get("rolled")
	var track: Variant = weather.get("iceTrack")
	if not previous is int or previous < 0 or turn != previous + 1 \
			or not frozen_value is bool or not pending is bool or not streak_value is int \
			or streak_value < 0 or streak_value > 2 or (pending and streak_value != 0) \
			or not GROUND.has(ground) or not rolled is bool or (not rolled and turn != 1) \
			or track not in [FREEZE_TRACK, THAW_TRACK, INACTIVE_TRACK]:
		return Result.failure("crimea:ice-cursor", "冰情须按完整的连续回合状态推进")
	var frozen: bool = not frozen_value if pending else frozen_value
	var matches: bool = (track == THAW_TRACK and ground != "freeze") if frozen \
		else (track == FREEZE_TRACK and ground == "freeze")
	var streak: int = streak_value + 1 if matches else 0
	return Result.success({"turn": turn, "frozen": frozen, "streak": 0 if streak == 3 else streak,
		"changeNextTurn": streak == 3})


## 天气只否决任务，拦截和整备仍交通规。正常飞行不放宽通规时机。
static func air_mission_refusal(facts: Dictionary) -> Variant:
	var air_weather: Variant = facts.get("airWeather", facts.get("flight"))
	var kind := str(facts.get("kind", "")).replace("_", "-")
	if air_weather != "limited" or kind in ["interception", "refit"]:
		return null
	var side: Variant = facts.get("side")
	if kind in ["hip-shoot", "strafing"] or facts.get("phase") != Phase.MOVEMENT \
			or side not in ["axis", "soviet"] or side != facts.get("phasing"):
		return {"code": "crimea:limited-flight", "message": "受限飞行仅准己方移动阶段执行任务，禁止低空扫射"}
	return null


static func _valid_die(roll: int) -> bool:
	return roll >= 1 and roll <= 6
