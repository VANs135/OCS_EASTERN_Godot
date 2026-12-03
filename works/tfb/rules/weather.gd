extends RefCounted

## TFB §1.8a–c、3/17/25 勘误及天气表。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const Dice := preload("res://scripts/rules/series/weather.gd")
const GROUND := ["dry", "mud", "freeze", "deep-freeze"]
const FLIGHT := ["normal", "limited", "none"]
const FLIGHT_LIMITS := {"dry": [9, 11], "mud": [6, 9], "freeze": [4, 8]}


static func initial_history(ice := false, freeze_turns := 0, thaw_turns := 0) -> Dictionary:
	var history := Dice.initial_history()
	history.ice = ice
	history.iceNextTurn = ice
	history.freezeRun = freeze_turns
	history.thawRun = thaw_turns
	return history


## roll(reason) 由回合驱动提供。自动地况、Deep Freeze 和提前终局不额外耗骰。
static func resolve(date: Dictionary, previous: Dictionary, roll: Callable,
		prescribed: Dictionary = {}, april_end := true) -> Dictionary:
	var month := int(date.get("month", 0))
	var day := int(date.get("day", 0))
	if day < 1 or day > 31 or month not in [9, 10, 11, 12, 1, 2, 3, 4]:
		return Result.failure("tfb:weather-date", "天气日超出 TFB 战役天气表")
	var ground := str(prescribed.get("ground", ""))
	if prescribed.is_empty():
		var fixed := _fixed_ground(month, day)
		if fixed.is_empty():
			var ground_die := int(roll.call("ground-weather"))
			if not _is_die(ground_die):
				return Result.failure("tfb:weather-roll", "地面骰须在 1 至 6")
			ground = _rolled_ground(month, day, ground_die)
		else:
			ground = fixed
	if ground not in GROUND:
		return Result.failure("tfb:weather-setup", "初设地况须使用 TFB 天气类型")

	var frozen := ground in ["freeze", "deep-freeze"]
	var ice := bool(previous.get("iceNextTurn", false))
	var freeze_run := int(previous.get("freezeRun", 0)) + 1 if frozen and not ice else 0
	var thaw_run := int(previous.get("thawRun", 0)) + 1 if ice and not frozen else 0
	var mud_run := int(previous.get("aprilMudRun", 0)) + 1 \
		if month == 4 and ground == "mud" and prescribed.is_empty() else 0
	var state := {"ice": ice, "iceNextTurn": (ice and thaw_run < 3) or freeze_run >= 3,
		"freezeRun": mini(freeze_run, 3), "thawRun": mini(thaw_run, 3), "aprilMudRun": mud_run}
	var end_game := april_end and mud_run >= 3
	var flight: Variant = null
	if not end_game:
		if ground == "deep-freeze":
			flight = "none"
		elif not prescribed.is_empty():
			flight = prescribed.get("flight")
			if flight not in FLIGHT:
				return Result.failure("tfb:weather-setup", "初设须提供飞行天气")
		else:
			var a := int(roll.call("flight-weather"))
			var b := int(roll.call("flight-weather"))
			if not _is_die(a) or not _is_die(b):
				return Result.failure("tfb:weather-roll", "两枚飞行骰须在 1 至 6")
			var limits: Array = FLIGHT_LIMITS[ground]
			flight = "normal" if a + b <= limits[0] else ("limited" if a + b <= limits[1] else "none")
	return Result.success({"state": state, "weather": {"ground": ground, "flight": flight, "ice": ice},
		"endGame": end_game, "simulcast": ground == "deep-freeze",
		"iceBegan": ice and not bool(previous.get("ice", false))})


static func effects(ground: String) -> Dictionary:
	var deep := ground == "deep-freeze"
	return {"terrainWeather": "freeze" if deep else ground, "entryExtraMp": 1 if deep else 0,
		"attritionDrm": 2 if deep else 0, "refitRate": 0.5 if ground in ["freeze", "deep-freeze"] else 1.0,
		"breakoutAllowed": not deep, "constructionAllowed": not deep,
		"railAffected": false, "specialHedgehogReplacementAllowed": true}


static func flight_refusal(facts: Dictionary) -> Variant:
	var flight: Variant = facts.get("airWeather")
	var kind := str(facts.get("kind", "")).replace("_", "-")
	if kind == "refit":
		return null
	if flight == "none":
		return {"code": "tfb:no-flight", "message": "本回合无法执行空军任务"}
	if flight == "limited" and (kind in ["hip-shoot", "strafing"] or (
			kind != "interception" and (facts.get("phase") != Phase.MOVEMENT
				or facts.get("side") != facts.get("phasing")))):
		return {"code": "tfb:limited-flight", "message": "受限飞行仅准本方移动阶段出任务，禁止低空扫射"}
	return null


static func _fixed_ground(month: int, day: int) -> String:
	if month == 9 or (month == 10 and day == 1):
		return "dry"
	return "freeze" if month == 12 else ""


static func _rolled_ground(month: int, day: int, die: int) -> String:
	match month:
		10: return "dry" if die <= (2 if day <= 15 else 1) else "mud"
		11: return "dry" if die <= (4 if day <= 12 else 2) else "freeze"
		1, 2: return "deep-freeze" if die == 6 else "freeze"
		3: return "freeze" if die <= 3 else "mud"
		4: return "dry" if die <= 2 else "mud"
	return ""


static func _is_die(value: int) -> bool:
	return value >= 1 and value <= 6
