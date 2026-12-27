extends RefCounted

## Crimea v1.1 §§2.2–2.3、3.2–3.3。
const Result := preload("res://scripts/core/result.gd")
const Weather := preload("res://works/crimea/rules/weather.gd")
const Convoy := preload("res://works/crimea/rules/convoy.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const COMMAND_MISSIONS := ["fighter-sweep", "barrage", "facility-barrage", "trainbusting", "interdiction"]


static func air_refusal(facts: Dictionary, calendar: Dictionary) -> Variant:
	var weather: Variant = Weather.air_mission_refusal(facts)
	if weather != null:
		return weather
	return mission_refusal(facts, str(calendar.get("sovietExploitationFrom", "")))


## Crimea v1.1 §§2.2、3.2。飞行天气另行按空军基地和任务格裁定。
static func mission_refusal(facts: Dictionary, soviet_exploitation_from := "") -> Variant:
	var kind := str(facts.get("kind", "")).replace("_", "-")
	var side := str(facts.get("side", ""))
	var era := str(facts.get("era", ""))
	if kind in ["refit", "interception"]:
		return null
	if kind == "air-drop" and facts.get("groundCargo") == true:
		return {"code": "crimea:unit-airdrop", "message": "克里米亚双方均不得空投地面单位"}
	if kind == "hip-shoot" and (side == "soviet" or (side == "axis" \
			and (facts.get("isGerman", false) != true \
				or (era == "1943-44" and facts.get("aircraftType") != "Ju.87D")))):
		return {"code": "crimea:hip-shoot", "message": "此架飞机在当前年代不得低空扫射"}
	# §1.6 / §1.9h：海上封锁任务（双方鱼雷机）先按专规校验机型与封锁格。
	if kind == "interdiction" and facts.has("torpedo"):
		var convoy_refusal: Variant = Convoy.interdiction_refusal(facts)
		if convoy_refusal != null:
			return convoy_refusal
	if side != "soviet":
		return null
	if era == "1941-42":
		var phase: Variant = facts.get("phase")
		if phase != Phase.MOVEMENT and (phase != Phase.EXPLOITATION \
				or soviet_exploitation_from.is_empty() or str(facts.get("date", "")) < soviet_exploitation_from):
			return {"code": "crimea:early-soviet-flight", "message": "早期苏军空军不能在该阶段出任务"}
		if kind in ["fighter-sweep", "barrage"] and float(facts.get("distanceFromBase", INF)) > 20:
			return {"code": "crimea:early-soviet-range", "message": "早期苏军扫荡及对地轰炸须在空军基地 20 格内"}
	if era == "1943-44" and kind in COMMAND_MISSIONS:
		if float(facts.get("commandDistance", INF)) > 15 or facts.get("mixedAirArmies") == true:
			return {"code": "crimea:air-command", "message": "苏方任务受所属航空集团军与 15 格指挥距离限制"}
		# OCS v4.3 §14.8a：运输破坏查对设施轰炸表，Crimea §3.2e 的守势限制不适用。
		var ordinary_barrage: bool = kind == "barrage" and facts.get("targetKind") != "air-base"
		if facts.get("regroupingAircraft") == true and (kind == "fighter-sweep" or ordinary_barrage):
			return {"code": "crimea:air-regrouping", "message": "守势方面军所属飞机不得执行扫荡或普通轰炸"}
	return null


static func axis_army_hq_rebuild(facts: Dictionary) -> Dictionary:
	if facts.get("side") != "axis" or facts.get("phase") != Phase.REINFORCEMENT \
			or facts.get("dueThisPhase") != true:
		return Result.failure("crimea:army-hq-rebuild", "集团军 HQ 只能在规定的下个轴心增援阶段免费重建")
	var choices := []
	for cell: Dictionary in facts.get("candidateHexes", []):
		if cell.get("friendly") == true and cell.get("detrainable") == true and cell.get("enemyZoc") != true:
			choices.append(cell.hex)
	return Result.success({"choices": choices, "permanentlyWithdraw": choices.is_empty(),
		"axisArmyArDrm": -1 if choices.is_empty() else 0})


static func front_hq_move(facts: Dictionary) -> Dictionary:
	var available_re := float(facts.get("regionalRailRE", 0))
	if facts.get("posture") != "regrouping" or facts.get("byRail") != true \
			or facts.get("connectedSovietRail") != true or available_re <= 0 \
			or facts.get("crossesStraitByIceOrFerry") == true or float(facts.get("nearestFront", INF)) <= 20 \
			or float(facts.get("nearestTracedAxis", INF)) <= 5:
		return Result.failure("crimea:front-hq-move", "守势方面军只能沿苏轨移动到满足间距的合法格")
	return Result.success({"baseRailRE": 5, "mayUseAllAvailableRailRE": available_re < 5,
		"takeCoLocatedSupply": true})


static func regrouping_effects(facts: Dictionary) -> Dictionary:
	var covered: bool = facts.get("posture") == "regrouping" \
		and facts.get("traceViaArmyHqInCommandRange") == true
	return {"defenseArDrm": 1 if covered else 0, "attackArDrm": -2 if covered else 0,
		"freeDefenseSupply": covered, "defensiveBarrage": "12-16" if covered else "",
		"defensiveBarrageShifts": 0, "mayBarrage": not covered, "attackSupplyLimitT": 8 if covered else null}
