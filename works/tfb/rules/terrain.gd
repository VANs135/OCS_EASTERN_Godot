extends RefCounted

## TFB §1.8b–c、§3.7c，以及本作印刷 TEC。
const Ground := preload("res://scripts/rules/series/ground_terrain.gd")
const Weather := preload("res://works/tfb/rules/weather.gd")


static func movement_cost(rows: Dictionary, cell: Dictionary, edge: Dictionary, weather: Dictionary,
		mobility: String, soviet_track: bool, partisan := false) -> Variant:
	if edge.is_empty() or edge.edge_terrain == "blocked":
		return null
	var frozen := bool(weather.get("ice", false))
	if edge.edge_terrain == "lake" and not frozen:
		return null
	var effects := Weather.effects(weather.ground)
	var ground_weather: String = effects.terrainWeather
	var routes := []
	if soviet_track:
		routes.append(Ground.chart_cost(rows.Track, ground_weather, mobility))
	if edge.edge_terrain != "river" or edge.get("bridge", false):
		var road := str(edge.get("road_subclass", ""))
		# TFB §3.7b：游击队不得从道路获得移动收益（Trails 即数据中的 Track 可用）。
		if edge.get("road_present", false) and rows.has(road) and (not partisan or road == "Track"):
			routes.append(Ground.chart_cost(rows[road], ground_weather, mobility))
		if edge.get("rail_present", false) and not partisan:
			routes.append(Ground.chart_cost(rows.Track, ground_weather, mobility))
	var terrain := []
	for name: String in cell.get("terrains_present", [cell.movement_terrain]):
		if name == "Village":
			continue
		if name == "Lake" and frozen:
			name = "Open"
		terrain.append(Ground.chart_cost(rows.get(name, {}), ground_weather, mobility))
	var crossing: Variant = 0
	if edge.edge_terrain == "river" and not edge.get("bridge", false):
		var key := "Major River" if edge.get("river_class") == "major" else "Minor River"
		crossing = Ground.chart_cost(rows[key], "ice" if frozen else ground_weather, mobility)
	var cost: Variant = Ground.select_cost(Ground.most_expensive(terrain), crossing,
		routes.filter(func(value: Variant) -> bool: return value is float))
	return cost + effects.entryExtraMp if cost is float else cost
