extends RefCounted

const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")
const MapData := preload("res://works/gb2+cb/data/map_data.gd")
const ROOT := "res://works/gb2+cb/"
const SOURCE_FILES := {
	"mapConfig": "map-config", "mapLayers": "map-layers",
	"axisUnits": "units-axis", "sovietUnits": "units-soviet",
	"aircraft": "aircraft", "ships": "ships", "formations": "formations",
	"markers": "markers", "counterSlots": "counter-slots", "auxCards": "aux-cards",
	"panelScans": "panel-scans", "terrainChart": "charts-tec",
	"axisArrivals": "arrivals-axis", "sovietArrivals": "arrivals-soviet",
	"scenarios": "scenarios", "scenarioSetup": "scenario-setup",
}


## 只提供标注数据。这里没有注册可玩的剧本，也不自动套用其他作品的规则。
static func load_catalog() -> Dictionary:
	var index := JsonFile.read(ROOT + "data/source-index.json")
	if not index.ok:
		return index
	var registry := JsonFile.read(ROOT + "scenarios/registry.json")
	if not registry.ok:
		return registry
	if registry.value.document.workId != "gb2+cb" or index.value.document.workId != "gb2+cb":
		return Result.failure("gb2cb:work", "作品 ID 不匹配")
	var docs := {}
	for key: String in SOURCE_FILES:
		var doc := JsonFile.read(ROOT + "data/source/" + SOURCE_FILES[key] + ".json")
		if not doc.ok:
			return doc
		docs[key] = doc.value.document
	var board := MapData.build_index(docs.mapConfig, docs.mapLayers)
	if not board.ok:
		return board
	var catalog := {"source": index.value.document, "documents": docs, "map": board.value,
		"registry": registry.value.document.scenarios, "setupEntries": {}}
	for spec: Array in [
		["scenarios", docs.scenarios.scenarios, "id"],
		["groundUnits", docs.axisUnits.units + docs.sovietUnits.units, "id"],
		["aircraft", docs.aircraft.aircraft, "aircraftId"], ["ships", docs.ships.ships, "id"],
		["markers", docs.markers.markers, "id"], ["formations", docs.formations.formations, "formationId"],
		["slots", docs.counterSlots.slots, "slot"]]:
		var records := {}
		for row: Dictionary in spec[1]:
			var id: String = row[spec[2]]
			if records.has(id):
				return Result.failure("gb2cb:duplicate", "重复记录 " + id)
			records[id] = row
		catalog[spec[0]] = records
	for row: Dictionary in docs.scenarioSetup.entries:
		if not catalog.setupEntries.has(row.scenarioId):
			catalog.setupEntries[row.scenarioId] = []
		catalog.setupEntries[row.scenarioId].append(row)
	return Result.success(catalog)


static func scenario_data(catalog: Dictionary, scenario_id: String) -> Dictionary:
	if not catalog.scenarios.has(scenario_id) or not catalog.setupEntries.has(scenario_id):
		return Result.failure("gb2cb:unknown-scenario", "未收录初设 " + scenario_id)
	var scenario: Dictionary = catalog.scenarios[scenario_id]
	var board: Dictionary = catalog.map
	if scenario.layout != board.layoutId:
		var alt := MapData.build_index(catalog.documents.mapConfig, catalog.documents.mapLayers, scenario.layout)
		if not alt.ok:
			return alt
		board = alt.value
	return Result.success({"scenario": scenario, "map": board, "setupEntries": catalog.setupEntries[scenario_id]})
