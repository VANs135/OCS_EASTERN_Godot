extends RefCounted

## TFB §§1.9、2.1c、3.11、5.0。事件表和到达池由核对后的剧本传入。
const Result := preload("res://scripts/core/result.gd")


static func standard(city_rules: Array, control: Dictionary, map: Dictionary, event_vp: int,
		army_hq_losses: int, army_group_hq_losses: int, qualifying_west_exit_corps: int, resolve_printed: Callable) -> Dictionary:
	var city_vp := 0
	for rule: Dictionary in city_rules:
		var hexes: Array = rule.get("hexes", []).duplicate()
		if rule.get("allMappedCityHexes") == true:
			for hex: String in map.hexes:
				if "tfb" in map.regions[hex] and str(map.hexes[hex].get("city_name", "")).nocasecmp_to(rule.name) == 0:
					hexes.append(hex)
			if hexes.size() != 4:
				return Result.failure("tfb:victory-city", "须核对明斯克全部四个城市格")
		else:
			hexes = hexes.map(resolve_printed)
			if "" in hexes:
				return Result.failure("tfb:victory-city", "地图缺少 %s 的印刷格号" % rule.name)
		if not hexes.is_empty() and hexes.all(func(hex: String) -> bool: return control.get(hex) == "soviet"):
			city_vp += int(rule.points)
	var vp := city_vp + event_vp + army_hq_losses + 2 * army_group_hq_losses + qualifying_west_exit_corps
	return Result.success({"cityVP": city_vp, "vp": vp, "result": result_for(vp)})


static func result_for(vp: int, alternate := false) -> String:
	var soviet := 21 if alternate else 6
	var axis := 15 if alternate else 3
	return "soviet" if vp >= soviet else ("axis" if vp <= axis else "draw")


static func emergency(facts: Dictionary) -> Dictionary:
	if facts.get("alreadyTaken") == true:
		return Result.failure("tfb:emergency-repeat", "本到达池已经动用")
	match facts.get("pool"):
		"vitebsk":
			if facts.get("controlsBothCityHexes") == true:
				return Result.success({"sovietVP": 1})
		"kovel":
			if float(facts.get("nearestSoviet", INF)) <= 5:
				return Result.success({"sovietVP": 0})
	return Result.failure("tfb:emergency-trigger", "应急增援条件尚未满足")


static func event_roll(campaign: bool, starred: bool, total: int, entry: Dictionary = {}) -> Dictionary:
	if not campaign or not starred:
		return Result.success({"rolled": false, "event": false})
	if total < 2 or total > 12:
		return Result.failure("tfb:event-dice", "特别事件须使用 2D6")
	if total < 8:
		return Result.success({"rolled": true, "event": false})
	if entry.is_empty():
		return Result.failure("tfb:event-table", "触发后须查核对过的特别事件表")
	var eligible: bool = entry.get("prerequisitesMet") == true and entry.get("alreadyUsed") != true
	return Result.success({"rolled": true, "event": eligible, "id": entry.get("id", "") if eligible else ""})
