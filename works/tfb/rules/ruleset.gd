extends RefCounted

## The Forgotten Battles × OCS v4.3。
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")
const Logistics := preload("res://works/tfb/rules/logistics.gd")
const Operations := preload("res://works/tfb/rules/operations.gd")
const DATA_PATH := "res://works/tfb/data/rules.json"


static func compile(scenario_overlay: Dictionary = {}, tables: Dictionary = {}) -> Dictionary:
	var loaded := JsonFile.read(DATA_PATH)
	if not loaded.ok:
		return loaded
	var data: Variant = loaded.value.document
	if not data is Dictionary or not data.get("cities") is Array or not data.get("offensiveLimitFrom") is String:
		return Result.failure("tfb:rule-data", "专规缺少战役计分或方面军姿态日历")
	var overlays := [{"layer": "work", "id": "tfb", "rulePrefix": "TFB", "codePrefix": "tfb:",
		"provides": {"tfb.ruleData": data, "tfb.supplyCacheEnabled": false},
		"judges": {
			"airMission": {"rule": "TFB §§1.8、2.2、3.2", "veto": Operations.air_refusal},
			"hedgehogBuild": {"rule": "TFB §§1.1b、2.4a", "veto": Logistics.hedgehog_refusal},
			"groundMove": {"rule": "TFB §§2.4、2.5", "veto": Operations.movement_refusal},
			"traceExit": {"rule": "TFB §4.4", "veto": Logistics.trace_exit_refusal},
		}}]
	if not scenario_overlay.is_empty():
		overlays.append(scenario_overlay)
	return Compiled.compile(data.seriesVersion, overlays, tables, ["tfb.ruleData"])
