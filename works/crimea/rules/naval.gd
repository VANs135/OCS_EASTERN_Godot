extends RefCounted

## Crimea v1.1 §3.5。装卸与登陆失败仍按通规 ALT。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
const COASTAL_PASSAGES := ["15.01", "1.17", "1.18"]


static func landing(facts: Dictionary) -> Dictionary:
	if facts.get("viaPort") == true or facts.get("withinFriendlyBeachhead") == true:
		return Result.success({"prepareTurns": 0, "ready": true, "landingTurnTrace": not facts.get("viaPort", false)})
	var turns := 3 if facts.get("onlyNavalInfantry") == true else 5
	var prepared: bool = facts.get("unitsAndSufficientTransportsInBox") == true \
		and int(facts.get("completedInBox", 0)) >= turns
	return Result.success({"prepareTurns": turns, "ready": prepared, "landingTurnTrace": prepared})


static func beachhead(facts: Dictionary) -> Dictionary:
	var distance := float(facts.get("distanceToCoastalFront", INF))
	var turn := int(facts.get("turn", 0))
	if facts.get("side") != "soviet" or facts.get("phase") != Phase.REINFORCEMENT \
			or facts.get("era") != "1943-44" or facts.get("friendlyCoast") != true \
			or turn < 1 or turn < int(facts.get("readyTurn", 0)) or distance > 10:
		return Result.failure("crimea:beachhead", "滩头须在苏方增援阶段布于沿海方面军十格内的友方海岸")
	return Result.success({"portCapacityT": 4, "drawCostFactor": 2, "landingDistance": 2,
		"requiresAlt": true, "cargoAllowed": facts.get("inAzov") != true and facts.get("inFrozenStrait") != true,
		"readyAfterRemoval": turn + 9})


static func move_refusal(facts: Dictionary) -> Variant:
	if facts.get("navalUnit") != true:
		return null
	if facts.get("inSivash") == true:
		return {"code": "crimea:sivash-naval", "message": "海军单位不可进入锡瓦什"}
	if facts.get("inAzov") == true and (facts.get("shipType") in ["BB", "CL"] or facts.get("blackSeaShip") == true):
		return {"code": "crimea:azov-ship", "message": "战列舰、轻巡洋舰与黑海舰船不得进入亚速海"}
	if facts.get("endingAtCoast") == true and facts.get("friendlyPort") != true:
		return {"code": "crimea:coast-stop", "message": "舰船只能在友方港口停靠海岸格"}
	var hex := MapData.normalize_hex(str(facts.get("hex", "")))
	if facts.get("enemyGroundCombat") == true and hex not in COASTAL_PASSAGES:
		return {"code": "crimea:coast-enemy", "message": "舰船不能进入敌方战斗单位占据的海岸格"}
	return null


static func transport(facts: Dictionary) -> Dictionary:
	var late: bool = facts.get("era") == "1943-44"
	if facts.get("side") != "soviet" or (facts.get("cargoKind") == "unit" \
			and ((not late and facts.get("mode") != "move") \
			or facts.get("mobility") not in (["leg", "wheel"] if late else ["leg"]))):
		return Result.failure("crimea:naval-transport", "运输舰仅装载符合年代与机动类型的苏军单位或补给")
	return Result.success({"rangeHexes": 20, "embarkedSupplyUsable": false,
		"rebuildAfterUnloadOrLoss": int(facts.get("turn", 0)) + 9 if late else null,
		"rebuildBox": "novorossiysk" if late else null})


static func release_point(facts: Dictionary) -> Dictionary:
	var direction: Variant = facts.get("direction")
	if facts.get("side") != "soviet" or facts.get("connectsNovorossiysk") != true \
			or direction not in ["enter", "leave"] or facts.get("previousDirection") not in ["", null, direction]:
		return Result.failure("crimea:naval-release-point", "海军出入口仅连新罗西斯克，每阶段只能单向通行")
	return Result.success({"mp": 0, "direction": direction})
