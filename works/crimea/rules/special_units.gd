extends RefCounted

## Crimea v1.1 §§1.9、2.4、3.6a–b。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")


static func flak(units: Array) -> int:
	var best := 0
	for unit: Dictionary in units:
		if unit.get("combatFace") == true and unit.get("flak") == true:
			best = maxi(best, int(unit.get("printedFlakDrm", 0)))
	return best


static func rail_artillery(facts: Dictionary) -> Dictionary:
	match facts.get("action"):
		"retreat":
			return Result.success({"eliminated": true})
		"move":
			if facts.get("byRail") == true and facts.get("mode") == "move" and facts.get("routeValidated") == true:
				return Result.success({"railCapCost": 0, "requiresDetrainable": false})
		"barrage":
			if facts.get("mode") == "combat":
				return Result.success({"mayFire": true})
	return Result.failure("crimea:rail-artillery", "铁路炮兵只可在移动模式乘铁路、战斗模式射击")


static func dora(facts: Dictionary) -> Dictionary:
	if facts.get("era") != "1941-42" or facts.get("phase") != Phase.COMBAT \
			or facts.get("action") != "barrage" or facts.get("withOtherArtillery") == true:
		return Result.failure("crimea:dora", "古斯塔夫重炮只在战斗阶段独立射击")
	return Result.success({"column": "69-116", "shift": 0, "normalSupply": true, "useHr7": false,
		"hedgehogReduction": mini(int(facts.get("barrageStepLosses", 0)), int(facts.get("targetHedgehog", 0)))})


static func assault_engineer_ar(printed: int, attack: bool, favored_terrain: bool) -> int:
	return printed if attack and favored_terrain else printed - 1


static func sevastopol_garrison(steps: int) -> Dictionary:
	return {"re": steps, "intrinsicHedgehog": 1 if steps > 0 else 0,
		"canMove": false, "canAttack": false, "canRetreat": false, "optionLossOnly": true, "lastLoss": true}


static func sivash_fort(facts: Dictionary) -> Dictionary:
	var flipped: bool = facts.get("sovietCaptured") == true
	var strong: bool = not flipped and facts.get("axisOccupying") == true and facts.get("attackFromNorth") == true
	return {"coverClass": "Very Close" if strong else "", "hedgehogEffect": 2 if strong else 0,
		"attackingMechanizedFactor": 0.5 if strong else 1.0, "entryExtraMp": 2 if flipped else 0,
		"railCapFactor": 2.0 if flipped else 1.0, "canImprove": false}


static func ur_support(facts: Dictionary) -> Dictionary:
	var eligible: bool = facts.get("era") == "1943-44" and facts.get("posture") == "regrouping" \
		and facts.get("moved") != true and facts.get("assignedHqTrace") == true
	return {"eligible": eligible, "placeAuxiliaries": eligible,
		"removeAuxiliaries": facts.get("alreadyPlaced") == true and not eligible,
		"combinedHedgehogLevel": mini(2, int(facts.get("localHedgehog", 0)) + int(eligible))}
