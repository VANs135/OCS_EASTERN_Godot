extends RefCounted

## 装配独立剧本的初设、规则和首回合预设天气。自由部署与抽取留给初设操作。
const Catalog := preload("res://works/crimea/data/catalog.gd")
const Series := preload("res://scripts/rules/series/ruleset.gd")
const Ruleset := preload("res://works/crimea/rules/ruleset.gd")
const Weather := preload("res://works/crimea/rules/weather.gd")
const CommandLog := preload("res://scripts/core/command_log.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Result := preload("res://scripts/core/result.gd")


static func prepare(scenario_id: String, seed: int, series_options := {}) -> Dictionary:
	var catalog := Catalog.load_catalog()
	if not catalog.ok:
		return catalog
	var scenario := Catalog.scenario_data(catalog.value, scenario_id)
	if not scenario.ok:
		return scenario
	var data: Dictionary = scenario.value
	if data.linkedOnly:
		return Result.failure("crimea:linked-scenario", "达摩克利斯之剑须使用第三冬—克里米亚 1 月设置")
	var series := Series.resolve(data.manifest.seriesVersion, series_options, data.manifest.requiredSeriesRules)
	if not series.ok:
		return series
	var rules := Ruleset.compile()
	if not rules.ok:
		return rules
	var date: String = data.turnDates[0]
	var weather := Weather.weather_for_turn(date, data.manifest.setup.firstWeather)
	if not weather.ok:
		return weather
	var ice := Weather.advance_ice(Weather.initial_ice(), 1, weather.value)
	if not ice.ok:
		return ice
	var rng := Rng.create_rng_state(seed)
	var first: String = data.manifest.setup.first
	var setup_first: String = data.setup.meta.setup_order
	var state := {"kind": "setup", "workId": "crimea", "scenarioId": scenario_id,
		"turn": 1, "date": date, "cursor": Phase.player_turn_start(first), "setupSide": setup_first,
		"weather": weather.value, "ice": ice.value, "rng": rng, "units": {}, "aircraft": {},
		"markers": [], "offMap": {}, "pendingPlacements": {}, "deadPile": data.setup.dead_pile,
		"pools": data.setup.pools, "randomDraws": data.setup.random_draws,
		"unresolved": data.setup.unresolved, "seriesRules": series.value}
	for group: String in ["units", "markers", "air"]:
		var collected := _collect_pieces(state, data.setup[group], catalog.value.units, group)
		if not collected.ok:
			return collected
	return Result.success({"scenario": data, "map": catalog.value.map,
		"unitDefinitions": catalog.value.units, "compiled": rules.value, "date": date, "turn": 1,
		"firstSide": first, "setupFirst": setup_first, "weather": weather.value,
		"ice": ice.value, "rng": rng, "record": CommandLog.create_record(state)})


static func _collect_pieces(state: Dictionary, rows: Array, definitions: Dictionary,
		group: String) -> Dictionary:
	for index in rows.size():
		var row: Dictionary = rows[index]
		var id := "%s:%s:%d" % [state.scenarioId, group, index + 1]
		var piece := row.merged({"id": id, "definitionId": row.unitId, "group": group}, true)
		if group == "air":
			var faction: String = definitions[row.unitId].profile.faction
			if faction not in ["AXIS", "SOV"]:
				return Result.failure("crimea:air-faction", "初设飞机缺少阵营：%s" % row.ref)
			piece["side"] = "axis" if faction == "AXIS" else "soviet"
		match str(row.location.kind):
			"hex":
				piece["hex"] = row.location.hex
				match group:
					"units": state.units[id] = piece
					"markers": state.markers.append(piece)
					"air": state.aircraft[id] = piece
			"box":
				var box: String = row.location.id
				if not state.offMap.has(box):
					state.offMap[box] = []
				state.offMap[box].append(piece)
			_:
				state.pendingPlacements[id] = piece
	return Result.success(null)
