extends RefCounted

## TFB §§2.3、3.3–3.5。轨距、地形、受敌控制和距离由盘面提供。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const RVGK_MINIMUM := {"mobileCorps": 1, "cavalryCorps": 1, "artilleryDivisions": 1, "infantryDivisions": 2}


static func front_move(facts: Dictionary) -> Dictionary:
	if facts.get("posture") != "regrouping" or facts.get("byRail") != true \
			or facts.get("connectedSovietRail") != true or float(facts.get("nearestFront", INF)) <= 15 \
			or float(facts.get("nearestTracedAxis", INF)) <= 5:
		return Result.failure("tfb:front-move", "守势方面军只能按间距要求在苏轨上移动")
	return Result.success({"railRE": 5, "takeCoLocatedSupply": true})


static func posture(facts: Dictionary, limit_from: String) -> Dictionary:
	var to := str(facts.get("target", ""))
	var current := str(facts.get("current", ""))
	var duration := int(facts.get("completedTurns", 0))
	if facts.get("side") != "soviet" or facts.get("phase") != Phase.REINFORCEMENT \
			or to == current or to not in ["offensive", "regrouping"] or duration < 3:
		return Result.failure("tfb:front-posture", "方面军至少满三个回合方可在苏方增援段切换姿态")
	if to == "offensive":
		var limit := 1 if str(facts.get("date", "")) >= limit_from else 2
		limit += int(facts.get("eventLimitAdjustment", 0))
		if facts.get("window") != "start" or int(facts.get("otherOffensive", 0)) >= limit:
			return Result.failure("tfb:front-posture-limit", "进攻姿态须在增援开始时切换且不得超额")
	elif facts.get("window") != "end":
		return Result.failure("tfb:front-posture-window", "守势姿态在增援结束时切换")
	return Result.success({"posture": to, "completedTurns": 0})


static func must_regroup(completed_offensive_turns: int) -> bool:
	return completed_offensive_turns >= 9


static func regrouping_effects(facts: Dictionary) -> Dictionary:
	var covered: bool = facts.get("posture") == "regrouping" and facts.get("insideBoundary") == true \
		and facts.get("traceFromAssignedHqInside") == true
	return {"attackArDrm": -2 if covered else 0, "defenseArDrm": 1 if covered else 0,
		"freeDefenseSupply": covered, "mayBarrage": not covered,
		"defensiveBarrage": "12-16" if covered else "", "defensiveBarrageShifts": 0,
		"offensiveSupplyLimitT": 8 if covered else null}


static func front_minimum(facts: Dictionary) -> bool:
	return int(facts.get("assignedArmyHqsInside", 0)) >= 3 and int(facts.get("artilleryDivisionsCovered", 0)) >= 2


static func barrage_marker(facts: Dictionary) -> Dictionary:
	if facts.get("posture") != "offensive" or facts.get("ready") != true \
			or facts.get("airNavalBarrageWindow") != true or facts.get("adjacentCoveredUnit") != true \
			or facts.get("targetInSelectedThreeHexes") != true or facts.get("connectedCombatArtillery") != true \
			or int(facts.get("turn", 0)) < 1:
		return Result.failure("tfb:front-barrage", "尚不满足方面军炮兵免费轰炸窗口")
	return Result.success({"costT": 0, "readyTurn": int(facts.turn) + 9, "normalShifts": true})


static func rvgk_minimum(formations: Dictionary) -> bool:
	for group: String in RVGK_MINIMUM:
		if int(formations.get(group, 0)) < RVGK_MINIMUM[group]:
			return false
	return true


static func rvgk_deploy(facts: Dictionary) -> Dictionary:
	var emergency: bool = facts.get("enemyCombatInTraceClose") == true and facts.get("enemyKesselOnly") != true
	var distance := int(facts.get("placementDistance", -1))
	if distance < 0:
		return Result.failure("tfb:rvgk-place", "须确认放置格与 RVGK 标记的距离")
	if emergency and distance <= 3:
		return Result.success({"evacuateAll": true, "restoreMinimumWhenSafe": true, "freeFuel": false})
	if facts.get("phase") != Phase.MOVEMENT or facts.get("side") != "soviet" \
			or facts.get("phaseStart") != true or distance > 5 or facts.get("enteredThisTurn") == true \
			or facts.get("fullStrength") != true or not rvgk_minimum(facts.get("remainingFormations", {})) \
			or float(facts.get("independentRE", 0)) > (3 if facts.get("accompanyingHq") == true else 0):
		return Result.failure("tfb:rvgk-deploy", "正常部署须在苏方移动开始、满编并保留储备下限")
	return Result.success({"evacuateAll": false, "freeFuel": true})


static func kessel_extension(facts: Dictionary) -> Dictionary:
	var prior := int(facts.get("completedTurns", 0))
	var city_or_base: bool = facts.get("cityOrAirbase") == true
	var extra: bool = city_or_base and facts.get("activeTransportStepInRange") == true \
		and facts.get("flight") in ["normal", "limited"]
	if prior < 0:
		return Result.failure("tfb:kessel-turn", "包围圈 HQ 在场回合不能为负")
	if prior < 3 or (prior < 6 and city_or_base):
		return Result.success({"trace": true, "transportStepsCost": 0})
	if prior >= 6 and extra:
		return Result.success({"trace": true, "transportStepsCost": 1})
	return Result.success({"trace": false, "remove": true, "reusableFromTurn": int(facts.get("turn", 0)) + 3})
