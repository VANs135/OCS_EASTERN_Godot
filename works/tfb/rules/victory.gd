extends RefCounted

## TFB §§1.9、2.1c、3.11、5.0。事件表和到达池由核对后的剧本传入。
const Result := preload("res://scripts/core/result.gd")


static func standard(city_rules: Array, control: Dictionary, map: Dictionary, event_vp: int,
		army_hq_losses: int, army_group_hq_losses: int, qualifying_west_exit_corps: int, resolve_printed: Callable) -> Dictionary:
	var breakdown := city_breakdown(city_rules, control, map, resolve_printed)
	if not breakdown.ok:
		return breakdown
	var city_vp := int(breakdown.value.cityVP)
	var vp := city_vp + event_vp + army_hq_losses + 2 * army_group_hq_losses + qualifying_west_exit_corps
	return Result.success({"cityVP": city_vp, "vp": vp, "result": result_for(vp)})


## 5.0a：城市格逐城判定控制方；明斯克按地图上全部印刷城市格（恰 4 格）。
static func city_breakdown(city_rules: Array, control: Dictionary, map: Dictionary,
		resolve_printed: Callable) -> Dictionary:
	var cities := {}
	var city_vp := 0
	for rule: Dictionary in city_rules:
		var hexes: Array = rule.get("hexes", []).duplicate()
		var label := str(rule.get("name", ""))
		if rule.get("allMappedCityHexes") == true:
			for hex: String in map.hexes:
				if "tfb" in map.regions[hex] and str(map.hexes[hex].get("city_name", "")).nocasecmp_to(label) == 0:
					hexes.append(hex)
			if hexes.size() != 4:
				return Result.failure("tfb:victory-city", "须核对明斯克全部四个城市格")
		else:
			hexes = hexes.map(resolve_printed)
			if "" in hexes:
				return Result.failure("tfb:victory-city", "地图缺少 %s 的印刷格号" % label)
		var held := not hexes.is_empty() and hexes.all(func(hex: String) -> bool: return control.get(hex) == "soviet")
		if held:
			city_vp += int(rule.points)
		cities[label] = {"points": int(rule.points), "held": held, "hexes": hexes}
	return Result.success({"cityVP": city_vp, "cities": cities})


## TFB Scenario Book pp.10–18 / §5.0a《The Liberation Offensive》战役终局计分（净 VP）：
## 控制明斯克 4 格 +3；控制维尔纽斯（A35.22）+2、维捷布斯克（B18.18/B18.19）+2、其余 8 城各 +1；
## 每消灭轴心集团军/坦克集团军 HQ +1；每消灭中央集团军群 HQ 单位 +2；
## ≥4RE 坦克/机械化/骑兵军退出地图西缘 +1（退出机制未接线，恒 0）；
## 紧急增援/STAVKA 呼吁加减 VP（未接线，eventVP 恒 0）。苏联胜 VP ≥ 6、轴心胜 VP ≤ 3、其余平局。
static func campaign(facts: Dictionary) -> Dictionary:
	var city_vp := int(facts.get("cityVP", 0))
	var event_vp := int(facts.get("eventVP", 0))
	var army_hq := int(facts.get("armyHqLosses", 0))
	var army_group_hq := int(facts.get("armyGroupHqLosses", 0))
	var west_exit := int(facts.get("westExitCorps", 0))
	var vp := city_vp + event_vp + army_hq + 2 * army_group_hq + west_exit
	var result := result_for(vp)
	var label := "平局：净 VP %d（4–5）" % vp
	if result == "soviet":
		label = "苏联胜利：净 VP %d ≥ 6" % vp
	elif result == "axis":
		label = "轴心胜利：净 VP %d ≤ 3" % vp
	return Result.success({
		"winner": result,
		"level": result,
		"label": label,
		"vp": vp,
		"facts": {
			"mode": "campaign",
			"cityVP": city_vp,
			"cities": facts.get("cities", {}),
			"eventVP": event_vp,
			"armyHqLosses": army_hq,
			"armyGroupHqLosses": army_group_hq,
			"westExitCorps": west_exit,
		},
	})


static func result_for(vp: int, alternate := false) -> String:
	var soviet := 21 if alternate else 6
	var axis := 15 if alternate else 3
	return "soviet" if vp >= soviet else ("axis" if vp <= axis else "draw")


## TFB Scenario Book p.25《The Partisan Army》终局计分：
## 苏军分 - 轴心分；苏军：每个德军空军步损、每个德军团级步损各 0.5，
## Gorodok 被占领或断补 1；轴心：Gorodok 处于 trace supply 1，
## 每消灭 2 个游击队 0.5，每消灭 1 个苏联骑兵师 0.5。
static func partisan_army(objectives: Dictionary, facts: Dictionary) -> Dictionary:
	var air_steps := maxi(0, int(facts.get("germanAirStepsLost", 0)))
	var regiment_steps := maxi(0, int(facts.get("germanRegimentStepsLost", 0)))
	var partisans := maxi(0, int(facts.get("partisansDestroyed", 0)))
	var cavalry := maxi(0, int(facts.get("cavalryDivisionsDestroyed", 0)))
	var gorodok_soviet := bool(facts.get("gorodokSovietControlled", false))
	var gorodok_trace := bool(facts.get("gorodokAxisTrace", false))
	var axis_holds_gorodok := not gorodok_soviet and gorodok_trace
	var soviet_half := air_steps + regiment_steps + (0 if axis_holds_gorodok else 2)
	var axis_half := (2 if axis_holds_gorodok else 0) + int(floor(float(partisans) / 2.0)) + cavalry
	var net_vp := float(soviet_half - axis_half) / 2.0
	var band := _scenario_band(objectives, net_vp)
	if band.is_empty():
		return Result.failure("tfb:victory-band", "剧本目标缺少终局分数段")
	return Result.success({
		"winner": str(band.get("winner", "draw")),
		"level": str(band.get("level", "draw")),
		"label": str(band.get("label", "")),
		"sovietVP": float(soviet_half) / 2.0,
		"axisVP": float(axis_half) / 2.0,
		"netVP": net_vp,
		"facts": {
			"germanAirStepsLost": air_steps,
			"germanRegimentStepsLost": regiment_steps,
			"partisansDestroyed": partisans,
			"cavalryDivisionsDestroyed": cavalry,
			"gorodokSovietControlled": gorodok_soviet,
			"gorodokAxisTrace": gorodok_trace,
		},
	})


## TFB Scenario Book p.1《Fighting Retreat》终局计分（苏军单一 VP 口径）：
## 苏军按“最后占领”四城得 1/1/1/2 VP（Gomel/Rechitsa/Zlobhin/Mozyr）；
## 每消灭 1 个德军 HQ +0.5 VP。分段见 objectives.terminal.bands（半档归平局）。
static func fighting_retreat(objectives: Dictionary, facts: Dictionary) -> Dictionary:
	var raw_cities: Variant = facts.get("cities", {})
	var cities: Dictionary = raw_cities if raw_cities is Dictionary else {}
	var city_vp := 0
	for raw_key: Variant in cities:
		var row: Variant = cities[raw_key]
		if row is Dictionary and bool((row as Dictionary).get("held", false)):
			city_vp += int((row as Dictionary).get("points", 0))
	var hq_destroyed := maxi(0, int(facts.get("germanHqDestroyed", 0)))
	var hq_vp := 0.5 * float(hq_destroyed)
	var vp := float(city_vp) + hq_vp
	var band := _scenario_band(objectives, vp)
	if band.is_empty():
		return Result.failure("tfb:victory-band", "剧本目标缺少终局分数段")
	return Result.success({
		"winner": str(band.get("winner", "draw")),
		"level": str(band.get("level", "draw")),
		"label": "%s（%s VP）" % [str(band.get("label", "")), _vp_text(vp)],
		"vp": vp,
		"sovietVP": vp,
		"axisVP": 0.0,
		"netVP": vp,
		"facts": {
			"mode": "fighting-retreat",
			"cities": cities,
			"cityVP": city_vp,
			"germanHqDestroyed": hq_destroyed,
			"hqVP": hq_vp,
		},
	})


static func _vp_text(value: float) -> String:
	if absf(value - round(value)) < 0.001:
		return str(int(round(value)))
	return "%.1f" % value


## TFB Scenario Book p.22《Festung Kovel》终局计分：
## 苏军占/最后通过 Kovel、Lutsk、Chelm 各 1 VP；双线铁路轴心控制 −1；
## 剧本结束时 Bug 河以西有苏军 +1、无苏军 −1。
static func festung_kovel(objectives: Dictionary, facts: Dictionary) -> Dictionary:
	var raw_cities: Variant = facts.get("cities", {})
	var cities: Dictionary = raw_cities if raw_cities is Dictionary else {}
	var captured := {}
	var city_vp := 0
	for key: String in ["kovel", "lutsk", "chelm"]:
		var held: bool = cities.get(key, false) == true
		captured[key] = held
		if held:
			city_vp += 1
	var rail_axis: bool = facts.get("railAxisControl", true) == true
	var west: bool = facts.get("sovietWestOfBug", false) == true
	var score := city_vp - (1 if rail_axis else 0) + (1 if west else -1)
	var band := _scenario_band(objectives, float(score))
	if band.is_empty():
		return Result.failure("tfb:victory-band", "剧本目标缺少终局分数段")
	return Result.success({
		"winner": str(band.get("winner", "draw")),
		"level": str(band.get("level", "draw")),
		"label": str(band.get("label", "")),
		"sovietVP": float(score),
		"axisVP": 0.0,
		"netVP": float(score),
		"facts": {
			"cities": captured,
			"cityVP": city_vp,
			"railAxisControl": rail_axis,
			"sovietWestOfBug": west,
		},
	})


## TFB Scenario Book p.19《Vitebsk: The Winter Siege》终局判定（三档，不折算 VP）：
## 苏军决定性胜利：占领维捷布斯克两格；轴心胜利：轴心占一格或两格且处于无需 Kessel HQ 的追溯补给；
## 其余（轴心占格但断补或仅靠 Kessel HQ，或轴心未占维捷布斯克格）为苏军小胜。
static func vitebsk(facts: Dictionary) -> Dictionary:
	var soviet_both: bool = facts.get("sovietBothVitebsk", false) == true
	var axis_any: bool = facts.get("axisOccupiesVitebsk", false) == true
	var axis_traced: bool = facts.get("axisTraceWithoutKessel", false) == true
	var axis_kessel: bool = facts.get("axisTraceKesselOnly", false) == true
	var winner := "soviet"
	var level := "minor"
	var label := "苏军小胜：轴心未能以无需 Kessel HQ 的追溯补给占住维捷布斯克"
	if soviet_both:
		winner = "soviet"
		level = "decisive"
		label = "苏军决定性胜利：占领维捷布斯克两格"
	elif axis_any and axis_traced:
		winner = "axis"
		level = "victory"
		label = "轴心胜利：占住维捷布斯克且处于无需 Kessel HQ 的追溯补给"
	return Result.success({
		"winner": winner,
		"level": level,
		"label": label,
		"facts": {
			"sovietBothVitebsk": soviet_both,
			"axisOccupiesVitebsk": axis_any,
			"axisTraceWithoutKessel": axis_traced,
			"axisTraceKesselOnly": axis_kessel,
		},
	})


static func _scenario_band(objectives: Dictionary, net: float) -> Dictionary:
	var terminal: Dictionary = objectives.get("terminal", {}) if objectives.get("terminal") is Dictionary else {}
	var raw_bands: Variant = terminal.get("bands", [])
	if not raw_bands is Array:
		return {}
	var draw_band := {}
	for raw: Variant in (raw_bands as Array):
		if not raw is Dictionary:
			continue
		var band: Dictionary = raw
		var span: Variant = band.get("net", null)
		if span is Array and (span as Array).size() == 2 \
				and net >= float((span as Array)[0]) and net <= float((span as Array)[1]):
			return band
		if str(band.get("winner", "")) == "draw":
			draw_band = band
	## 原文允许 0.5 VP；落在 -1 与 2 两个胜负门槛之间的半档按平局。
	return draw_band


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
