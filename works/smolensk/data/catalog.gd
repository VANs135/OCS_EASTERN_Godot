extends RefCounted

## 作品数据库入口。加载一次，按 Godot 剧本 ID 取得初设数据。
const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")
const Manifest := preload("res://scripts/rules/series/contracts/manifest.gd")
const MapData := preload("res://works/smolensk/data/map_data.gd")

const ROOT := "res://works/smolensk"
const SOURCE_FILES := {
	"mapConfig": "map-config.json",
	"mapLayers": "map-layers.json",
	"axisUnits": "units-axis.json",
	"sovietUnits": "units-soviet.json",
	"aircraft": "aircraft.json",
	"formations": "formations.json",
	"markers": "markers.json",
	"auxCards": "aux-cards.json",
	"panelScans": "panel-scans.json",
	"terrainChart": "charts-tec.json",
	"chartsTables": "charts-tables.json",
	"rulesConstants": "rules-constants.json",
	"chartsSupplyRepl": "charts-supply-repl.json",
	"axisArrivals": "arrivals-axis.json",
	"sovietArrivals": "arrivals-soviet.json",
	"scenarios": "scenarios.json",
	"scenarioSetup": "scenario-setup.json",
}


static func load_catalog() -> Dictionary:
	var source := _read_object(ROOT + "/data/source-index.json")
	if not source.ok:
		return source
	var documents := {}
	for key: String in SOURCE_FILES:
		var loaded := _read_object(ROOT + "/data/source/" + SOURCE_FILES[key])
		if not loaded.ok:
			return loaded
		documents[key] = loaded.value

	var board := MapData.build_index(documents.mapConfig, documents.mapLayers)
	if not board.ok:
		return board
	var registry := _read_object(ROOT + "/scenarios/registry.json")
	if not registry.ok:
		return registry
	if registry.value.get("workId") != "smolensk" or not registry.value.get("scenarios") is Array:
		return Result.failure("smolensk:data-registry", "斯摩棱斯克剧本登记表格式错误")
	var manifests := {}
	for row: Dictionary in registry.value.scenarios:
		var id: String = row.scenarioId
		var manifest := _read_object(ROOT + "/scenarios/" + id + "/scenario.json")
		if not manifest.ok:
			return manifest
		var checked := Manifest.validate_scenario(manifest.value, "smolensk")
		if not checked.ok:
			return checked
		if checked.value.scenarioId != id or checked.value.data.fingerprint != source.value.get("fingerprint"):
			return Result.failure("smolensk:data-fingerprint", "剧本 %s 的 ID 或数据库指纹与登记表不一致" % id)
		manifests[id] = manifest.value

	var setup_entries := {}
	for row: Dictionary in documents.scenarioSetup.entries:
		if not setup_entries.has(row.scenarioId):
			setup_entries[row.scenarioId] = []
		setup_entries[row.scenarioId].append(row)
	var rules_doc := _read_object(ROOT + "/data/rules.json")
	if not rules_doc.ok:
		return rules_doc

	return Result.success({
		"source": source.value, "documents": documents, "registry": registry.value.scenarios,
		"manifests": manifests, "map": board.value, "setupEntries": setup_entries,
		"victoryConfig": rules_doc.value.get("victory", {}),
		"scenarios": _index_by(documents.scenarios.scenarios, "id"),
		"groundUnits": _index_by(documents.axisUnits.units + documents.sovietUnits.units, "id"),
		"aircraft": _index_by(documents.aircraft.aircraft, "aircraftId"),
		"formations": _index_by(documents.formations.formations, "formationId"),
	})


## scenario 是本剧本的记录，setupEntries 保持来源剧本的顺序和显式单位链接。
## sharedSetupScheme 提供来源剧本的设置，供未声明飞机初设等字段时回退。
static func scenario_data(catalog: Dictionary, scenario_id: String) -> Dictionary:
	if not catalog.manifests.has(scenario_id):
		return Result.failure("smolensk:unknown-scenario", "没有剧本 %s" % scenario_id)
	var manifest: Dictionary = catalog.manifests[scenario_id]
	var source_id: String = manifest.data.sourceId
	var setup_id: String = manifest.data.setupSourceId
	if not catalog.scenarios.has(source_id) or not catalog.setupEntries.has(setup_id) or (
			not catalog.scenarios.has(setup_id)):
		return Result.failure("smolensk:missing-setup", "剧本 %s 的数据或初设来源缺失" % scenario_id)
	var scenario: Dictionary = catalog.scenarios[source_id]
	var area: Array = []
	if scenario.has("playArea"):
		for hex: String in scenario.playArea.hexes:
			var key := MapData.normalize_hex(hex)
			if not catalog.map.cells.has(key):
				return Result.failure("smolensk:play-area", "剧本 %s 的活动区包含图外格 %s" % [scenario_id, hex])
			area.append(key)
	else:
		area = catalog.map.cells.keys()
	var dates: Array = []
	for turn: Dictionary in catalog.documents.markers.turnTrack:
		if turn.date >= manifest.data.firstDate and turn.date <= manifest.data.lastDate:
			dates.append(turn.date)
	if dates.size() != int(manifest.setup.turns):
		return Result.failure("smolensk:turn-dates", "剧本 %s 的回合数与日期范围不一致" % scenario_id)
	var effective_setup := _effective_setup(catalog, scenario)
	var setup_owner: Dictionary = catalog.scenarios[setup_id]
	return Result.success({"manifest": manifest, "scenario": scenario, "effectiveSetup": effective_setup,
		"setupEntries": catalog.setupEntries[setup_id], "sharedSetupScheme": _effective_setup(catalog, setup_owner),
		"playArea": area, "turnDates": dates})


## Web 剧本数据用 `inherits` 串起同初设的剧本（02→1、04→3、06→5、07→5）。
## 继承只补缺省：子剧本自己声明的键覆盖父剧本，嵌套对象逐层合并。
static func _effective_setup(catalog: Dictionary, scenario: Dictionary) -> Dictionary:
	var merged := {}
	var parent := str(scenario.get("inherits", ""))
	if parent != "" and catalog.scenarios.has(parent):
		merged = _effective_setup(catalog, catalog.scenarios[parent]).duplicate(true)
	var own: Dictionary = scenario.get("setup", {})
	return _merge_dictionaries(merged, own)


static func _merge_dictionaries(base: Dictionary, patch: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for key in patch:
		var value = patch[key]
		if value is Dictionary and out.get(key) is Dictionary:
			out[key] = _merge_dictionaries(out[key], value)
		else:
			out[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	return out


static func _read_object(path: String) -> Dictionary:
	var loaded := JsonFile.read(path)
	if not loaded.ok:
		return loaded
	if not loaded.value.document is Dictionary:
		return Result.failure("smolensk:data-object", "%s 须为 JSON 对象" % path)
	return Result.success(loaded.value.document)


## 双方库都带中性算子，查 ID 沿用旧版的第一条记录。
static func _index_by(rows: Array, id_key: String) -> Dictionary:
	var indexed := {}
	for row: Dictionary in rows:
		var id: String = row[id_key]
		if not indexed.has(id):
			indexed[id] = row
	return indexed
