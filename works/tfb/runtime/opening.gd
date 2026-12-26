extends RefCounted

## TFB 剧本的开局入口。联动会话提供对应的拼接板，通规提供记录、阶段顺序、行动方与骰序。
## 作品专规和剧本数据在进入盘面前装配，同一入口可用于未来的会话或回放。
const JsonFile := preload("res://scripts/data/json_file.gd")
const Topology := preload("res://scripts/data/board_topology.gd")
const Result := preload("res://scripts/core/result.gd")
const CommandLog := preload("res://scripts/core/command_log.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const PoolDraw := preload("res://scripts/rules/series/pool_draw.gd")
const Series := preload("res://scripts/rules/series/ruleset.gd")
const WorkRules := preload("res://works/tfb/rules/ruleset.gd")

const ROOT := "res://works/tfb/"
const PACK_FILES := ["scenario", "meta", "setup", "reinforcements", "objectives"]


static func load_pack(scenario_id: String, linked_board := {}) -> Dictionary:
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
	var board_config: Dictionary = data.scenario.get("board", {})
	var map_id := str(board_config.get("id", "tfb"))
	if map_id == "tfb":
		var board := Topology.load_snapshot(ROOT + "data/map.json", "tfb")
		if not board.ok:
			return board
		data["board"] = board.value
	elif linked_board.get("snapshot", {}).get("id") == map_id:
		data["board"] = linked_board
	else:
		return Result.failure("tfb:setup-map", "剧本 %s 需要 %s 地图" % [scenario_id, map_id])
	return Result.success(data)


static func create(scenario_id: String, seed: float, linked_board := {}, series_options := {},
		optional_rules: Array = []) -> Dictionary:
	var loaded := load_pack(scenario_id, linked_board)
	if not loaded.ok:
		return loaded
	var data: Dictionary = loaded.value
	var series := Series.resolve(data.scenario.seriesVersion, series_options, data.scenario.requiredSeriesRules)
	if not series.ok:
		return series
	var scenario_options: Array = []
	if series_options.get("jansenFuel", false) == true and not scenario_options.has("4.2"):
		scenario_options.append("4.2")
	for raw_rule: Variant in optional_rules:
		var code := str(raw_rule)
		if code == "4.2" and not scenario_options.has(code):
			scenario_options.append(code)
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
		var hex := _world_hex(data, printed)
		if not data.board.hexes.get(hex, {}).get("on_map", false):
			unresolved.append({"ref": ref, "printedHex": printed, "reason": "missing-map-hex"})
			continue
		var id := "%s:%d" % [scenario_id, index + 1]
		units[id] = row.merged({"id": id, "definition": definition.definition.id,
			"sourceWork": definition.sourceWork, "hex": hex, "mapGroup": _map_group(data, printed),
			"reduced": row.get("reduced", false) or row.get("face", "") == "reduced",
			"organic": row.get("organic", false)}, true)
	var air := _place_aircraft(data, scenario_id)
	if not air.ok:
		return air
	for group: Dictionary in data.reinforcements:
		for row: Dictionary in group.entries:
			if row.get("ref") != null and not data.counters.has(row.ref):
				return Result.failure("tfb:counter", "增援引用缺少定义：%s" % str(row.ref))
	var cursor := Phase.player_turn_start(data.meta.first_player)
	var partisans := _draw_partisans(data, units, Rng.create_rng_state(seed))
	if not partisans.ok:
		return partisans
	## TFB 专规（Air Army HQ Marker）：固定印刷格自动落盘；写“任选/范围内”的留给玩家摆放。
	var air_markers := _air_army_markers(data, scenario_id)
	var opening := {"kind": "setup", "workId": "tfb", "scenarioId": scenario_id,
		"optionalRules": scenario_options,
		"turn": 1, "date": data.meta.start, "cursor": cursor,
		"setupSide": data.meta.setup_order, "firstActor": Phase.conducted_by(cursor.phase, cursor.phasing),
		"rng": partisans.value.rng, "units": units, "offMap": off_map,
		"markers": air_markers.markers, "pendingMarkerPlacements": air_markers.pending,
		"partisanDraws": partisans.value.draws, "partisanPool": partisans.value.remaining,
		"deadPile": _initial_dead_pile(data),
		"unresolved": unresolved, "aircraft": air.value.onMap, "airOffMap": air.value.offMap,
		"airPending": air.value.pending,
		"airUnresolved": data.setup.get("air_unresolved", []),
		"seriesRules": series.value}
	return Result.success({"record": CommandLog.create_record(opening), "data": data,
		"series": series.value, "compiled": compiled.value})


static func _initial_dead_pile(data: Dictionary) -> Array:
	var raw: Variant = data.setup.get("dead_pile", {})
	if not raw is Dictionary:
		return []
	var rows: Variant = (raw as Dictionary).get("units", [])
	if not rows is Array:
		return []
	var out: Array = []
	for row: Variant in (rows as Array):
		if row is Dictionary:
			out.append((row as Dictionary).duplicate(true))
	return out


static func _air_army_markers(data: Dictionary, scenario_id: String) -> Dictionary:
	var markers := {}
	var pending: Array = []
	var setup_markers: Variant = data.setup.get("markers", {})
	if not setup_markers is Dictionary:
		return {"markers": markers, "pending": pending}
	var raw: Variant = (setup_markers as Dictionary).get("air_army_markers", {})
	if not raw is Dictionary:
		return {"markers": markers, "pending": pending}
	for army: Variant in raw:
		var id := "%s:air-army-hq:%s" % [scenario_id, str(army)]
		var marker := {"id": id, "side": "soviet", "kind": "air_army_hq",
			"army": str(army), "label": "%s Air Army HQ" % str(army)}
		var spec := _canonical_printed(str(raw[army]))
		if not spec.is_empty():
			var hex := _world_hex(data, spec)
			if data.board.hexes.get(hex, {}).get("on_map", false):
				marker["hex"] = hex
				marker["mapGroup"] = _map_group(data, spec)
				markers[id] = marker
				continue
		marker["placement"] = str(raw[army]).strip_edges()
		pending.append(marker)
	return {"markers": markers, "pending": pending}


## 初设印刷格常写前导零（B34.03），地图格键为 B34.3。
static func _canonical_printed(text: String) -> String:
	var parts := text.strip_edges().split(".")
	if parts.size() != 2 or parts[0].length() < 2 or parts[1].is_empty():
		return ""
	var head := parts[0]
	var map := head.substr(0, 1).to_upper()
	if map < "A" or map > "Z" or not head.substr(1).is_valid_int() \
			or not parts[1].is_valid_int():
		return ""
	return "%s%d.%d" % [map, int(head.substr(1)), int(parts[1])]


## TFB 剧本册 pp.25–26。联动局 A/B 的印刷格属于第三冬，C/D 属于 TFB。
static func _world_hex(data: Dictionary, printed: String) -> String:
	return Topology.to_world(data.board, _map_group(data, printed), printed)


static func _map_group(data: Dictionary, printed: String) -> String:
	var sources: Dictionary = data.scenario.get("board", {}).get("sources", {})
	return str(sources.get(printed.left(1), "tfb"))


## 剧本册 p.25–26 / 剧本 4 p.23：从算子池等概率无放回抽取，并按印刷位置放置。
## 05 直接活跃；04 先面朝下放置，再逐枚掷 1D6，按 partisans_activate_on（4–6）决定是否翻面激活。
static func _draw_partisans(data: Dictionary, units: Dictionary, rng: Dictionary) -> Dictionary:
	var markers: Dictionary = data.setup.get("markers", {})
	var pool: Array = markers.get("partisan_pool", [])
	var raw_active: Variant = markers.get("partisans_active", false)
	var face_down: bool = markers.get("partisans_face_down", false) == true
	var active_now := false
	var sites: Array = []
	if raw_active is Array:
		active_now = true
		sites = raw_active
	elif raw_active == true:
		active_now = true
		sites = markers.get("partisans_hexes", [])
	elif face_down and not pool.is_empty():
		sites = markers.get("partisans_hexes", [])
	if pool.is_empty():
		sites = []
	var draws := PoolDraw.draw_without_replacement(rng, pool, sites.size())
	if not draws.ok:
		return draws
	var current_rng: Dictionary = draws.value.rng
	var raw_activate: Variant = markers.get("partisans_activate_on", null)
	var activate_on: Array = raw_activate if raw_activate is Array else [4, 5, 6]
	## 01 设置空数组：初设面朝下但不掷骰，全部保持未激活（3.7a/b）。
	var roll_activation: bool = not (raw_activate is Array and (raw_activate as Array).is_empty())
	for index in sites.size():
		var draw: Dictionary = draws.value.draws[index]
		var ref: String = draw.item
		var counter: Dictionary = data.counters.get(ref, {})
		var hex := _world_hex(data, sites[index])
		if counter.is_empty() or not data.board.hexes.get(hex, {}).get("on_map", false):
			return Result.failure("tfb:partisan-setup", "初设游击队缺少算子或图上格：%s %s" % [ref, sites[index]])
		var id := "%s:partisan:%d" % [data.scenario.scenarioId, index + 1]
		var active: bool = active_now
		var unit_record := {"id": id, "ref": ref, "definition": counter.definition.id,
			"sourceWork": counter.sourceWork, "side": "soviet", "hex": hex,
			"mapGroup": _map_group(data, sites[index]), "active": active,
			"reduced": false, "organic": false}
		if face_down and roll_activation:
			var rolled := Rng.roll_die(current_rng)
			if not rolled.ok:
				return rolled
			current_rng = rolled.value.rng
			var die: int = int(rolled.value.value)
			active = die in activate_on
			unit_record["active"] = active
			unit_record["activationDie"] = die
			draw["activationDie"] = die
		units[id] = unit_record
		draw["hex"] = hex
		draw["unitId"] = id
		draw["active"] = active
	return Result.success({"draws": draws.value.draws, "rng": current_rng, "remaining": draws.value.remaining})


static func _place_aircraft(data: Dictionary, scenario_id: String) -> Dictionary:
	var rows: Array = data.setup.get("air_units", [])
	var on_map := {}
	var off_map := []
	var pending := []
	for index in rows.size():
		var row: Dictionary = rows[index]
		var ref := str(row.get("ref", ""))
		var counter: Dictionary = data.counters.get(ref, {})
		if counter.is_empty():
			return Result.failure("tfb:counter", "初设飞机缺少定义：%s" % ref)
		var id := "%s:air:%d" % [scenario_id, index + 1]
		var aircraft := row.merged({"id": id, "definition": counter.definition.id,
			"sourceWork": counter.sourceWork}, true)
		var entry := str(row.get("entry", ""))
		if entry == "off_map":
			off_map.append(aircraft)
			continue
		var at: Variant = row.get("at")
		var printed := str(row.get("base", ""))
		if at is Dictionary:
			printed = "%s%d.%d" % [at.map, at.col, at.row]
		if printed.is_empty() and entry == "any_airbase":
			pending.append(aircraft)
			continue
		if printed.is_empty():
			printed = entry
		var hex := _world_hex(data, printed)
		if not data.board.hexes.get(hex, {}).get("on_map", false):
			return Result.failure("tfb:airbase-hex", "初设飞机空军基地不在图上：%s %s" % [ref, printed])
		aircraft["hex"] = hex
		aircraft["mapGroup"] = _map_group(data, printed)
		on_map[id] = aircraft
	return Result.success({"onMap": on_map, "offMap": off_map, "pending": pending})


## 电子库的 turn 字段是换算索引；执行窗口以印刷日期为准。
static func arrivals_on(data: Dictionary, date: String, side: String) -> Array:
	var arrivals := []
	for group: Dictionary in data.get("reinforcements", []):
		if group.date == date and group.side == side:
			arrivals.append(group)
	return arrivals
