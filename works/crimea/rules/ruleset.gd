extends RefCounted

## Crimea: Conquest & Liberation v1.1（2024-06-29）× OCS v4.3，独立 Map F。
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Terrain := preload("res://works/crimea/rules/terrain.gd")
const Ports := preload("res://works/crimea/rules/ports.gd")
const Command := preload("res://works/crimea/rules/command.gd")
const Naval := preload("res://works/crimea/rules/naval.gd")
const Supply := preload("res://works/crimea/rules/supply.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")
const DATA_PATH := "res://works/crimea/data/rules.json"
const ID := "crimea"
const RULE_PREFIX := "Crimea v1.1"


static func compile(scenario_overlay: Dictionary = {}, series_tables: Dictionary = {}) -> Dictionary:
	var loaded := JsonFile.read(DATA_PATH)
	if not loaded.ok:
		return loaded
	var data: Variant = loaded.value.document
	if not data is Dictionary or not data.get("supplyCalendar") is Dictionary or not data.get("operationsCalendar") is Dictionary:
		return Result.failure("crimea:rule-data", "专规数据缺少补给源启用日期")
	var overlays := [_work_overlay(data)]
	if not scenario_overlay.is_empty():
		overlays.append(scenario_overlay)
	return Compiled.compile(data.get("seriesVersion"), overlays, series_tables)


static func _work_overlay(data: Dictionary) -> Dictionary:
	return {
		"layer": "work", "id": ID, "rulePrefix": RULE_PREFIX, "codePrefix": "crimea:",
		"provides": {"crimea.mapId": "F", "crimea.mapVersion": data.mapVersion,
			"crimea.supplyCalendar": data.supplyCalendar, "crimea.operationsCalendar": data.operationsCalendar},
		"judges": {
			"hedgehogBuild": {"rule": RULE_PREFIX + " §1.1c", "veto": Terrain.hedgehog_build_refusal},
			"portReduce": {"rule": RULE_PREFIX + " §1.1d", "veto": Ports.reduce_refusal},
			"portRepair": {"rule": RULE_PREFIX + " §1.1d", "veto": Ports.repair_refusal},
			"seaRoute": {"rule": RULE_PREFIX + " §1.1d", "veto": Ports.sea_route_refusal},
			"airMission": {"rule": RULE_PREFIX + " §§1.1g、2.2、3.2", "veto": Command.air_refusal.bind(data.operationsCalendar)},
			"navalMove": {"rule": RULE_PREFIX + " §§1.5c、3.5", "veto": Naval.move_refusal},
			"offMapRail": {"rule": RULE_PREFIX + " §1.2a、§1.3c", "veto": Supply.off_map_rail_refusal},
			"offMapAttack": {"rule": RULE_PREFIX + " §1.3a", "veto": Supply.off_map_attack_refusal},
			"offMapSupply": {"rule": RULE_PREFIX + " §1.3a", "veto": Supply.off_map_supply_refusal},
		},
	}
