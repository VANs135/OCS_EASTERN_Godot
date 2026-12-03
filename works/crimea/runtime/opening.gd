extends RefCounted

## 装配独立剧本的初设、规则和首回合预设天气。自由部署与抽取留给初设操作。
const Catalog := preload("res://works/crimea/data/catalog.gd")
const Ruleset := preload("res://works/crimea/rules/ruleset.gd")
const Weather := preload("res://works/crimea/rules/weather.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Result := preload("res://scripts/core/result.gd")


static func prepare(scenario_id: String, seed: int) -> Dictionary:
	var catalog := Catalog.load_catalog()
	if not catalog.ok:
		return catalog
	var scenario := Catalog.scenario_data(catalog.value, scenario_id)
	if not scenario.ok:
		return scenario
	var data: Dictionary = scenario.value
	if data.linkedOnly:
		return Result.failure("crimea:linked-scenario", "达摩克利斯之剑须使用第三冬—克里米亚 1 月设置")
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
	return Result.success({"scenario": data, "map": catalog.value.map,
		"unitDefinitions": catalog.value.units, "compiled": rules.value, "date": date, "turn": 1,
		"firstSide": data.manifest.setup.first, "setupFirst": data.setup.meta.setup_order,
		"weather": weather.value, "ice": ice.value, "rng": Rng.create_rng_state(seed)})
