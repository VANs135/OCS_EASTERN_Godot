extends RefCounted

## Crimea v1.1 §1.1b–c、§1.1e–f、§1.4c：对已核对地图记录施加专规地形覆盖。
const MapData := preload("res://works/crimea/data/map_data.gd")
const Result := preload("res://scripts/core/result.gd")
const Ground := preload("res://scripts/rules/series/ground_terrain.gd")
const HEDGEHOG_CAP := 2
const KERCH_ICE_EDGE_EXCEPTIONS := ["46.10|47.10", "47.10|47.11"]


static func terrain_at(map: Dictionary, hex: String, strait_frozen := false) -> Dictionary:
	var row := MapData.hex_at(map, hex)
	if row.is_empty() or row.on_map != true:
		return Result.failure("crimea:terrain-hex", "地图 F 无有效的格 %s" % hex)
	var movement := str(row.get("movement_terrain", ""))
	var result := {"movementRow": movement, "combatClass": null, "armorFactor": null,
		"barrageTerrain": null, "iceMovement": null}
	if row.get("city_level") == "Major City":
		result.movementRow = "Minor City"
		result.combatClass = "Extr Close"
		result.armorFactor = 1.0 / 3.0
	elif row.get("terrain") == "Dry Lake":
		result.combatClass = "Very Close"
		result.barrageTerrain = "Open"
	if strait_frozen and row.has("kerch_ice_move"):
		result.iceMovement = row.get("kerch_ice_move")
	return Result.success(result)


## §1.4c：只解除 F47.10 西北与北侧的印刷封锁边，其余海岸边照旧。
static func edge_blocks_movement(edge: Dictionary, strait_frozen: bool) -> bool:
	return edge.get("edge_terrain") == "blocked" \
		and not (strait_frozen and edge.get("edge_key") in KERCH_ICE_EDGE_EXCEPTIONS)


## §1.1 及 TEC。已核对的混合海岸格经陆地格边按陆地计价，渡过锡瓦什另行结算。
static func dry_movement_cost(map: Dictionary, from: String, to: String, mobility: String) -> Variant:
	var edge := MapData.edge_at(map, from, to)
	var cell := MapData.hex_at(map, to)
	var coastal_ground := str(cell.get("coastal_land_terrain", ""))
	if edge.is_empty() or edge_blocks_movement(edge, false) or edge.edge_terrain == "lake" \
			or cell.get("terrain") in ["Kerch Strait", "Blocked"] \
			or (cell.get("terrain") == "Sivash" and (coastal_ground.is_empty() or edge.edge_terrain != "none")):
		return null
	var routes := []
	var river: bool = edge.edge_terrain == "river"
	if not river or edge.get("bridge", false):
		if edge.get("road_present", false) and edge.get("road_subclass") != "Track":
			routes.append(Ground.chart_cost(map.terrain.Road.move, "dry", mobility))
		if edge.get("road_subclass") == "Track" or edge.get("rail_present", false):
			routes.append(Ground.chart_cost(map.terrain["RR/Track"].move, "dry", mobility))
	var weights := []
	var features: Array = cell.get("terrains_present", [cell.movement_terrain]) if coastal_ground.is_empty() else [coastal_ground]
	for name: String in features:
		if name in ["Village", "Spit"]:
			continue
		if name == "Major City":
			name = "Minor City"
		var row: Dictionary = map.terrain.get(name, {})
		weights.append(Ground.chart_cost(row.get("move", {}), "dry", mobility))
	if weights.is_empty():
		weights.append(Ground.chart_cost(map.terrain.Open.move, "dry", mobility))
	var crossing: Variant = 0
	if river and not edge.get("bridge", false):
		var key := "Minor River" if edge.get("river_class") == "minor" else "Major River"
		crossing = Ground.chart_cost(map.terrain[key].move, "dry", mobility)
	return Ground.select_cost(Ground.most_expensive(weights), crossing,
		routes.filter(func(value: Variant) -> bool: return value is float))


## 判进攻方单次过边的强度。普通地形与其它修正由通规处理。
static func attack_edge_factor(edge: Dictionary) -> float:
	return 0.5 if edge.get("spit") == true else 1.0


static func hedgehog_build_refusal(facts: Dictionary) -> Variant:
	if int(facts.get("targetLevel", int(facts.get("level", 0)) + 1)) > HEDGEHOG_CAP:
		return {"code": "crimea:hedgehog-cap", "message": "克里米亚环形工事建造与重建最多到 2 级"}
	return null


static func hedgehog_after_capture(level: int) -> int:
	return maxi(0, level - (2 if level > HEDGEHOG_CAP else 1))


## F7.34 在独立 Map F 仍可铁路装卸（§1.7），赫尔松渡运留给联动裁定。
static func kherson_detrainable(hex: String) -> bool:
	return MapData.normalize_hex(hex) == "7.34"
