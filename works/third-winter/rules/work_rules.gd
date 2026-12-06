extends RefCounted

## 装配第三冬作品层规则。地图格号与日期由地图包提供，裁定出处由覆盖项提供。
## 盘面事实统一放 data/map/board-rules.json：POI 卸货格、点名单轨格、按日期开放的补给源。

const CompiledRuleset := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")

const DATA_KEY := "_compiledWorkRules"
const POI_UNLOAD := "rail.additionalUnloadHexes"
const SPECIAL_GAUGE := "rail.specialGaugeHexes"
const DATED_SOURCES := "supply.datedSources"
const EAST_BANK := "dnieper.eastBank"
const BOARD_RULES := "res://works/third-winter/data/map/board-rules.json"
const GAUGES := ["standard", "wide"]

static var _compiled: Dictionary = {}


static func assemble() -> Dictionary:
	if not _compiled.is_empty():
		return Result.success(_compiled)
	var loaded := JsonFile.read(BOARD_RULES)
	if not loaded.ok:
		return loaded
	var board: Variant = loaded.value.document
	if not board is Dictionary:
		return Result.failure("ttw:board-rules", "地图规则包须为对象")
	var poi_check := _poi_hexes(board.get("pointOfInterestHexes"))
	if not poi_check.ok:
		return poi_check
	var gauge_check := _special_gauges(board.get("specialRailHexes"))
	if not gauge_check.ok:
		return gauge_check
	var sources_check := _dated_sources(board.get("datedSupplySources"))
	if not sources_check.ok:
		return sources_check
	var east_check := _east_bank(board.get("dnieperEastBank"))
	if not east_check.ok:
		return east_check
	var rules := CompiledRuleset.compile(CompiledRuleset.VERSION, [{
		"layer": "work", "id": "third-winter", "rulePrefix": "TTW", "codePrefix": "ttw:",
		"constants": {
			POI_UNLOAD: {"value": poi_check.value, "rule": "TTW §1.2b"},
			SPECIAL_GAUGE: {"value": gauge_check.value, "rule": "TTW §1.2a"},
			DATED_SOURCES: {"value": sources_check.value, "rule": "TTW §1.2b"},
			EAST_BANK: {"add": east_check.value, "rule": "TTW §2.4c"},
		},
	}])
	if rules.ok:
		_compiled = rules.value
	return rules


static func poi_unload_hexes(data: Dictionary) -> Array:
	var choice: Variant = _constant(data, POI_UNLOAD)
	return choice if choice is Array else []


static func special_gauge_hexes(data: Dictionary) -> Dictionary:
	var choice: Variant = _constant(data, SPECIAL_GAUGE)
	return choice if choice is Dictionary else {}


static func special_gauge(hex: String, data: Dictionary) -> String:
	var gauges := special_gauge_hexes(data)
	return str(gauges.get(hex, ""))


static func dated_supply_sources(data: Dictionary) -> Array:
	var choice: Variant = _constant(data, DATED_SOURCES)
	return choice if choice is Array else []


## TTW §2.4c：第聂伯河东岸分界的权威边序。缺省返回空表，调用方据此拒绝判定。
static func east_bank_boundary(data: Dictionary) -> Dictionary:
	var choice: Variant = _constant(data, EAST_BANK)
	return choice if choice is Dictionary else {}


static func _constant(data: Dictionary, key: String) -> Variant:
	var compiled: Dictionary = data.get(DATA_KEY, {})
	if compiled.is_empty():
		var assembled := assemble()
		if not assembled.ok:
			return null
		compiled = assembled.value
	var choice := CompiledRuleset.constant(compiled, key)
	return choice.value.value if choice.ok else null


static func _poi_hexes(raw: Variant) -> Dictionary:
	if not raw is Array:
		return Result.failure("ttw:board-rules", "地图 POI 卸货格须为数组")
	var seen := {}
	for hex: Variant in raw:
		if not hex is String or hex.is_empty() or seen.has(hex):
			return Result.failure("ttw:board-rules", "地图 POI 卸货格含空值或重复格号")
		seen[hex] = true
	return Result.success((raw as Array).duplicate())


static func _special_gauges(raw: Variant) -> Dictionary:
	if raw == null:
		return Result.success({})
	if not raw is Dictionary:
		return Result.failure("ttw:board-rules", "点名单轨格须为 {格号: 轨距}")
	var out := {}
	for hex: String in raw:
		var gauge := str(raw[hex])
		if hex.is_empty() or not GAUGES.has(gauge):
			return Result.failure("ttw:board-rules", "点名单轨格 %s 的轨距 %s 不合法" % [hex, gauge])
		out[hex] = gauge
	return Result.success(out)


static func _east_bank(raw: Variant) -> Dictionary:
	if raw == null:
		return Result.success({})
	if not raw is Dictionary:
		return Result.failure("ttw:board-rules", "第聂伯河东岸分界须为对象")
	var row: Dictionary = raw
	var from := str(row.get("from", ""))
	var to := str(row.get("to", ""))
	var raw_edges: Variant = row.get("edges")
	if from.is_empty() or to.is_empty() or not raw_edges is Array or (raw_edges as Array).is_empty():
		return Result.failure("ttw:board-rules", "第聂伯河东岸分界缺少起止格或边序")
	var seen := {}
	var edges: Array = []
	var previous: PackedStringArray = []
	for item: Variant in raw_edges:
		if not item is String:
			return Result.failure("ttw:board-rules", "第聂伯河东岸边序含非字符串")
		var parts: PackedStringArray = str(item).split("|")
		if parts.size() != 2 or parts[0].is_empty() or parts[1].is_empty() or seen.has(str(item)):
			return Result.failure("ttw:board-rules", "第聂伯河东岸边序含重复或残缺格边：%s" % str(item))
		seen[str(item)] = true
		if not previous.is_empty():
			var shared := 0
			for hex: String in parts:
				if previous.has(hex):
					shared += 1
			if shared != 1:
				return Result.failure("ttw:board-rules", "第聂伯河东岸边序在 %s 处不连续" % str(item))
		previous = parts
		edges.append(str(item))
	var first_parts: PackedStringArray = str(edges[0]).split("|")
	var last_parts: PackedStringArray = str(edges[edges.size() - 1]).split("|")
	if not first_parts.has(from) or not last_parts.has(to):
		return Result.failure("ttw:board-rules", "第聂伯河东岸边序与起止格不符")
	return Result.success({"from": from, "to": to, "edges": edges})


static func _dated_sources(raw: Variant) -> Dictionary:
	if raw == null:
		return Result.success([])
	if not raw is Array:
		return Result.failure("ttw:board-rules", "按日期开放的补给源须为数组")
	var out: Array = []
	var seen := {}
	for entry: Variant in raw:
		if not entry is Dictionary:
			return Result.failure("ttw:board-rules", "补给源条目须为对象")
		var row: Dictionary = entry
		var side := str(row.get("side", ""))
		var hex := str(row.get("hex", ""))
		var from := str(row.get("from", ""))
		if side not in ["axis", "soviet"] or hex.is_empty() or from.is_empty():
			return Result.failure("ttw:board-rules", "补给源条目缺少阵营、格号或开放日期")
		var key := "%s:%s" % [side, hex]
		if seen.has(key):
			return Result.failure("ttw:board-rules", "补给源 %s 重复登记" % key)
		seen[key] = true
		out.append({"side": side, "hex": hex, "from": from})
	return Result.success(out)
