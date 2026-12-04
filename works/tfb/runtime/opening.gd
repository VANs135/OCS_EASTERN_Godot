extends RefCounted

## 独立 TFB 的开局入口。通规提供记录、阶段顺序、行动方与骰序。
## 作品专规和剧本数据在进入盘面前装配，同一入口可用于未来的会话或回放。
const JsonFile := preload("res://scripts/data/json_file.gd")
const Topology := preload("res://scripts/data/board_topology.gd")
const Result := preload("res://scripts/core/result.gd")
const CommandLog := preload("res://scripts/core/command_log.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Series := preload("res://scripts/rules/series/ruleset.gd")
const WorkRules := preload("res://works/tfb/rules/ruleset.gd")

const ROOT := "res://works/tfb/"
const PACK_FILES := ["scenario", "meta", "setup", "reinforcements", "objectives"]


static func load_pack(scenario_id: String) -> Dictionary:
	var registry := JsonFile.read(ROOT + "scenarios/registry.json")
	if not registry.ok:
		return registry
	var known := false
	for item: Dictionary in registry.value.document.scenarios:
		if item.scenarioId == scenario_id:
			known = true
			break
	if not known:
		return Result.failure("tfb:scenario", "TFB 未登记剧本 %s" % scenario_id)
	var data := {}
	for name: String in PACK_FILES:
		var payload := JsonFile.read(ROOT + "scenarios/%s/%s.json" % [scenario_id, name])
		if not payload.ok:
			return payload
		data[name] = payload.value.document
	if not data.scenario is Dictionary or data.scenario.get("scenarioId") != scenario_id \
			or data.scenario.get("workId") != "tfb" or not data.meta is Dictionary \
			or Phase.other_side(str(data.meta.get("first_player", ""))).is_empty() \
			or Phase.other_side(str(data.meta.get("setup_order", ""))).is_empty() \
			or not data.meta.get("start") is String or int(data.meta.get("turns", 0)) < 1 \
			or not data.setup is Dictionary or not data.setup.get("units") is Array \
			or not data.reinforcements is Array or not data.objectives is Dictionary:
		return Result.failure("tfb:pack", "TFB 剧本字段不完整：%s" % scenario_id)
	var catalog := JsonFile.read(ROOT + "data/counters.json")
	if not catalog.ok:
		return catalog
	var counters: Dictionary = catalog.value.document
	data["counters"] = counters.definitions.merged(counters.borrowedByScenario.get(scenario_id, {}))
	data["formations"] = counters.formations
	var board := Topology.load_snapshot(ROOT + "data/map.json", "tfb")
	if not board.ok:
		return board
	data["board"] = board.value
	return Result.success(data)


static func create(scenario_id: String, seed: float) -> Dictionary:
	var loaded := load_pack(scenario_id)
	if not loaded.ok:
		return loaded
	var data: Dictionary = loaded.value
	var series := Series.resolve(data.scenario.seriesVersion, {}, data.scenario.requiredSeriesRules)
	if not series.ok:
		return series
	var compiled := WorkRules.compile({
		"layer": "scenario", "id": scenario_id, "rulePrefix": "TFB S" + scenario_id.substr(0, 2),
		"codePrefix": "s%s:" % scenario_id.substr(0, 2), "provides": {"tfb.scenarioId": scenario_id},
	})
	if not compiled.ok:
		return compiled
	var units := {}
	var off_map := []
	var unresolved: Array = data.setup.get("unresolved", []).duplicate(true)
	var placements: Array = data.setup.units
	for index in placements.size():
		var row: Dictionary = placements[index]
		var ref := str(row.get("ref", ""))
		var definition: Dictionary = data.counters.get(ref, {})
		if definition.is_empty():
			return Result.failure("tfb:counter", "部署引用缺少定义：%s" % ref)
		var at: Variant = row.get("at")
		if not at is Dictionary:
			off_map.append(row)
			continue
		var printed := "%s%d.%d" % [at.map, at.col, at.row]
		var hex := Topology.to_world(data.board, "tfb", printed)
		if not data.board.hexes.get(hex, {}).get("on_map", false):
			unresolved.append({"ref": ref, "printedHex": printed, "reason": "missing-map-hex"})
			continue
		var id := "%s:%d" % [scenario_id, index + 1]
		units[id] = {"id": id, "ref": ref, "definition": definition.definition.id,
			"sourceWork": definition.sourceWork, "side": row.side, "hex": hex,
			"reduced": row.get("face", "") == "reduced", "organic": row.get("organic", false)}
	for row: Dictionary in data.setup.get("air_units", []):
		if not data.counters.has(str(row.get("ref", ""))):
			return Result.failure("tfb:counter", "初设飞机缺少定义：%s" % str(row.get("ref", "")))
	for group: Dictionary in data.reinforcements:
		for row: Dictionary in group.entries:
			if row.get("ref") != null and not data.counters.has(row.ref):
				return Result.failure("tfb:counter", "增援引用缺少定义：%s" % str(row.ref))
	var cursor := Phase.player_turn_start(data.meta.first_player)
	var opening := {"kind": "setup", "workId": "tfb", "scenarioId": scenario_id,
		"turn": 1, "date": data.meta.start, "cursor": cursor,
		"setupSide": data.meta.setup_order, "firstActor": Phase.conducted_by(cursor.phase, cursor.phasing),
		"rng": Rng.create_rng_state(seed), "units": units, "offMap": off_map,
		"unresolved": unresolved, "airPending": data.setup.get("air_units", []),
		"airUnresolved": data.setup.get("air_unresolved", [])}
	return Result.success({"record": CommandLog.create_record(opening), "data": data,
		"series": series.value, "compiled": compiled.value})


## 电子库的 turn 字段是换算索引；执行窗口以印刷日期为准。
static func arrivals_on(data: Dictionary, date: String, side: String) -> Array:
	var arrivals := []
	for group: Dictionary in data.get("reinforcements", []):
		if group.date == date and group.side == side:
			arrivals.append(group)
	return arrivals
