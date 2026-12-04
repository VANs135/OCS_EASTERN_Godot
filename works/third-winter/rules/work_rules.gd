extends RefCounted

## 装配第三冬作品层规则。地图格号由地图数据提供，裁定出处由覆盖项提供。

const CompiledRuleset := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")

const DATA_KEY := "_compiledWorkRules"
const POI_UNLOAD := "rail.additionalUnloadHexes"
const MAP_RAIL_UNLOAD := "res://works/third-winter/data/map/rail-unload.json"

static var _compiled: Dictionary = {}


static func assemble() -> Dictionary:
	if not _compiled.is_empty():
		return Result.success(_compiled)
	var loaded := JsonFile.read(MAP_RAIL_UNLOAD)
	if not loaded.ok:
		return loaded
	var map_data: Variant = loaded.value.document
	if not map_data is Dictionary or not map_data.get("pointOfInterestHexes") is Array:
		return Result.failure("ttw:map-rail-unload", "地图 POI 卸货格须为数组")
	var poi_hexes: Array = map_data.pointOfInterestHexes
	var seen := {}
	for hex: Variant in poi_hexes:
		if not hex is String or hex.is_empty() or seen.has(hex):
			return Result.failure("ttw:map-rail-unload", "地图 POI 卸货格含空值或重复格号")
		seen[hex] = true
	var rules := CompiledRuleset.compile(CompiledRuleset.VERSION, [{
		"layer": "work", "id": "third-winter", "rulePrefix": "TTW", "codePrefix": "ttw:",
		"constants": {POI_UNLOAD: {"value": poi_hexes, "rule": "TTW §1.2b"}},
	}])
	if rules.ok:
		_compiled = rules.value
	return rules


static func poi_unload_hexes(data: Dictionary) -> Array:
	var compiled: Dictionary = data.get(DATA_KEY, {})
	if compiled.is_empty():
		var assembled := assemble()
		if not assembled.ok:
			return []
		compiled = assembled.value
	var choice := CompiledRuleset.constant(compiled, POI_UNLOAD)
	return choice.value.value if choice.ok else []
