extends RefCounted

## TTW 剧本手册 p.62：编队在满足数据包声明的释放条件前不得移动。


static func blocks_move(unit: Dictionary, units: Dictionary, data: Dictionary, city: String) -> bool:
	var config: Dictionary = data.get("setup", {}).get("movementHold", {})
	return _is_held(unit, data, config) and not _released(units, data, config, city)


## 指定格有本方战斗单位，或扣留单位附近有敌方战斗单位，即可释放。
static func _released(units: Dictionary, data: Dictionary, config: Dictionary, city: String) -> bool:
	var side := str(config.get("side", ""))
	for unit: Dictionary in units.values():
		if city != "" and unit.get("side") == side and unit.get("combat") == true \
				and unit.get("hex") == city:
			return true
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var held_hexes := []
	for unit: Dictionary in units.values():
		if _is_held(unit, data, config) and str(unit.get("hex", "")) != "":
			held_hexes.append(str(unit.hex))
	if held_hexes.is_empty():
		return false
	var near := {}
	for hex: String in held_hexes:
		for reachable: String in _within(neighbors, hex, int(config.get("releaseRadius", 0))):
			near[reachable] = true
	for unit: Dictionary in units.values():
		if unit.get("side") != side and unit.get("combat") == true \
				and near.has(str(unit.get("hex", ""))):
			return true
	return false


static func _is_held(unit: Dictionary, data: Dictionary, config: Dictionary) -> bool:
	var marker := str(config.get("marker", ""))
	if marker != "" and unit.get("held") == marker:
		return true
	var prefix := str(config.get("definitionNamePrefix", ""))
	if prefix == "":
		return false
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var definition: Variant = definitions.get(str(unit.get("definition", "")))
	if not definition is Dictionary:
		return false
	return str((definition as Dictionary).get("name", "")).begins_with(prefix)


## 按地图相邻关系计格。
static func _within(neighbors: Dictionary, origin: String, radius: int) -> Array:
	var seen := {origin: true}
	var frontier := [origin]
	var result := [origin]
	for _step in radius:
		var next := []
		for hex: Variant in frontier:
			for to: Variant in neighbors.get(str(hex), []):
				var key := str(to)
				if seen.has(key):
					continue
				seen[key] = true
				result.append(key)
				next.append(key)
		frontier = next
		if frontier.is_empty():
			break
	return result
