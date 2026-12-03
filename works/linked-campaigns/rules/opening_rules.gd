extends RefCounted

## 联动剧本层覆盖由发行册所列的数据生成，作品层的通规判定继续生效。

static func overlay(opening: Dictionary) -> Dictionary:
	var rules: Dictionary = opening.get("specialRules", {})
	if rules.is_empty():
		return {}
	var authority: String = opening.source
	var prefix := "s%s:" % str(opening.id).substr(0, 2)
	return {"layer": "scenario", "id": opening.id, "codePrefix": prefix,
		"rulePrefix": authority, "provides": {"link.scenarioRules": rules},
		"judges": {
			"linkTransfer": {"rule": authority, "veto": _transfer_refusal.bind(rules, prefix)},
			"airMission": {"rule": authority, "veto": _air_refusal.bind(rules, prefix)},
			"artilleryBarrage": {"rule": authority, "veto": _barrage_refusal.bind(rules, prefix)},
		}}


static func _transfer_refusal(facts: Dictionary, rules: Dictionary, prefix: String) -> Variant:
	if facts.get("action") == "rvgk" and rules.get("rvgkEnabled") == false:
		return {"code": prefix + "rvgk", "message": "本剧本经回收池而不使用 RVGK"}
	if facts.get("fromGroup") != facts.get("toGroup") and facts.get("isMultiUnitFormation") == true:
		var limit: int = int(rules.get("crossGroupFormationLimit", {}).get(facts.get("side", ""), -1))
		var moved: Array = facts.get("crossedFormations", [])
		var formation := str(facts.get("formationId", ""))
		if limit >= 0 and (formation.is_empty() or (formation not in moved and moved.size() >= limit)):
			return {"code": prefix + "cross-limit", "message": "跨图区的多单位编队已达剧本上限"}
	return null


static func _air_refusal(facts: Dictionary, rules: Dictionary, prefix: String) -> Variant:
	if rules.get("luftflotteHomeOnly") == true and facts.get("side") == "axis" \
			and facts.get("kind") not in ["interception", "refit"] \
			and facts.get("luftflotteGroup") != facts.get("missionGroup"):
		return {"code": prefix + "luftflotte", "message": "本剧本航空队只在其所属地图组执行任务"}
	return null


static func _barrage_refusal(facts: Dictionary, rules: Dictionary, prefix: String) -> Variant:
	if rules.get("crossGroupArtillery") == false and facts.get("fromGroup") != facts.get("toGroup"):
		return {"code": prefix + "barrage", "message": "本剧本的炮兵射击不得跨地图组"}
	return null


static func score_gomel_kiev(facts: Dictionary) -> Dictionary:
	var soviet := int(facts.get("sovietControlsGomel", false))
	var axis := int(facts.get("axisControlsGomel", false))
	var kiev: Variant = facts.get("allFiveKievHexesControlledBy")
	soviet += 2 if kiev == "soviet" else 0
	axis += 2 if kiev == "axis" else 0
	soviet += floori(int(facts.get("eligibleAxisPanzerUnitsDead", 0)) / 2.0)
	soviet += floori(int(facts.get("sovietCombatStepsExitedWest", 0)) / 8.0)
	axis += int(facts.get("noSovietsInNorthwestObjective", false))
	var final := soviet - axis
	var result := "axis"
	if final >= 6:
		result = "soviet-decisive"
	elif final >= 4:
		result = "soviet-tactical"
	elif final == 3:
		result = "draw"
	return {"sovietVP": soviet, "axisVP": axis, "netVP": final, "result": result}
