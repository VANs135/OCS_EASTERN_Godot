extends RefCounted

## Smolensk Living Rules 1.1 × OCS v4.3。挂载作品层，不持盘面或回合状态。
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")
const MapRules := preload("res://works/smolensk/rules/map_rules.gd")
const SovietRules := preload("res://works/smolensk/rules/soviet_rules.gd")
const AxisRules := preload("res://works/smolensk/rules/axis_rules.gd")
const Options := preload("res://works/smolensk/rules/options.gd")

const ID := "smolensk"
const RULE_PREFIX := "Smolensk 1.1"
const DATA_PATH := "res://works/smolensk/data/rules.json"


## 场景层可再加一层覆盖。options 是已达成一致的规则选项。
static func compile(options: Dictionary = {}, scenario_overlay: Dictionary = {},
		series_tables: Dictionary = {}) -> Dictionary:
	var loaded := JsonFile.read(DATA_PATH)
	if not loaded.ok:
		return loaded
	var data: Dictionary = loaded.value.document
	var agreed := Options.DEFAULTS.duplicate()
	for key: Variant in options:
		if not agreed.has(key) or not options[key] is bool:
			return Result.failure("smolensk:option", "未知选项或非布尔选项 %s" % str(key))
		agreed[key] = options[key]
	var overlays := [_work_overlay(data, agreed)]
	if not scenario_overlay.is_empty():
		overlays.append(scenario_overlay)
	return Compiled.compile(data.source.seriesVersion, overlays, series_tables)


static func _work_overlay(data: Dictionary, agreed: Dictionary) -> Dictionary:
	return {
		"layer": "work", "id": ID, "rulePrefix": RULE_PREFIX, "codePrefix": "smolensk:",
		"provides": {"smolensk.ruleData": data, "smolensk.options": agreed},
		"constants": {
			"smolensk.supplyCacheInitialPerSide": {
				"add": data.map.initialSupplyCaches, "rule": RULE_PREFIX + " §1.7"},
			"smolensk.breakdownPools": {
				"add": data.map.breakdownPools, "rule": RULE_PREFIX + " §1.8a"},
			"smolensk.alarmPool": {
				"add": data.soviet.alarmPool, "rule": RULE_PREFIX + " §2.3a"},
		},
		"judges": {
			"supplySourceEntry": {"rule": RULE_PREFIX + " §1.1b",
				"veto": MapRules.safe_edge_refusal},
			"hedgehogBuild": {"rule": RULE_PREFIX + " §1.3b、§2.3e",
				"veto": func(facts): return _hedgehog_build_refusal(facts, data, agreed)},
			"hedgehogReduce": {"rule": RULE_PREFIX + " §1.3a",
				"veto": MapRules.hedgehog_reduce_refusal},
			"offMapAttack": {"rule": RULE_PREFIX + " §1.4",
				"veto": MapRules.off_map_attack_refusal},
			"airMission": {"rule": RULE_PREFIX + " §1.5、§2.2、§3.2a",
				"veto": SovietRules.air_mission_refusal},
			"defenderArChoice": {"rule": RULE_PREFIX + " §2.3b",
				"veto": SovietRules.nkvd_ar_refusal},
			"barrageStack": {"rule": RULE_PREFIX + " §2.3d",
				"veto": SovietRules.barrage_stack_refusal},
			"stratMode": {"rule": RULE_PREFIX + " §2.3e",
				"veto": func(facts): return _operational_refusal(facts, "strat-mode", data, agreed)},
			"lockedDivision": {"rule": RULE_PREFIX + " §2.4",
				"veto": SovietRules.mobilization_refusal},
			"formationConsolidation": {"rule": RULE_PREFIX + " §3.3d",
				"veto": AxisRules.consolidation_refusal},
			"panzerSupply": {"rule": RULE_PREFIX + " §3.4b",
				"veto": func(facts): return AxisRules.panzer_supply_refusal(facts, data.axis, agreed.panzerSupply)},
			"railRepairRoute": {"rule": RULE_PREFIX + " §4.1c",
				"veto": func(facts): return Options.early_repair_refusal(facts, agreed.earlyRailRepairRoutes)},
		},
	}


static func _hedgehog_build_refusal(facts: Dictionary, data: Dictionary, agreed: Dictionary) -> Variant:
	var refusal: Variant = MapRules.hedgehog_build_refusal(facts, data.map)
	if refusal != null:
		return refusal
	return _operational_refusal(facts, "hedgehog-build", data, agreed)


static func _operational_refusal(facts: Dictionary, operation: String, data: Dictionary, agreed: Dictionary) -> Variant:
	var context := {"side": facts.side, "date": facts.date, "operation": operation}
	return SovietRules.operational_refusal(context, data.soviet, agreed.ignoreSovietOperationalLimits)
