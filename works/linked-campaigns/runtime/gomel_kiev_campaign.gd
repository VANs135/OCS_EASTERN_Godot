extends RefCounted

## L3（TFB—第三冬联动层）：06「戈梅利–基辅攻势」联动回合机。
## 负责 06 的拼接版初设状态、回合/天气/到达/撤编/游击队日期/方面军姿态与弹幕/补给骰与专属计分；
## 通用地形、战斗、补给网络与 UI 仍由既有通规与作品层承载。
const Result := preload("res://scripts/core/result.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Map := preload("res://works/linked-campaigns/data/board.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")
const GomelKiev := preload("res://works/linked-campaigns/rules/gomel_kiev.gd")

const CAMPAIGN_ID := "tfb-ttw/gomel-kiev"
const SCENARIO_ROOT := "res://works/tfb/scenarios/"
const COUNTERS_PATH := "res://works/tfb/data/counters.json"


## 在 Linked.prepare("tfb-ttw", "gomel-kiev", seed) 的结果上装配 06 联动回合状态。
static func build(prepared: Dictionary) -> Dictionary:
	if str(prepared.get("mapId", "")) != "tfb-ttw" \
			or not prepared.get("openingData") is Dictionary:
		return Result.failure("link:06-opening", "06 须由 TFB—第三冬戈梅利–基辅联动设置装配")
	var opening: Dictionary = prepared.get("opening", {}) if prepared.get("opening") is Dictionary else {}
	var scenario_id := str(opening.get("scenarioId", ""))
	var od: Dictionary = prepared.openingData
	if not od.get("record") is Dictionary or not od.get("objectives") is Dictionary \
			or not od.get("reinforcements") is Array:
		return Result.failure("link:06-opening-data", "06 联动初设、增援或胜负数据不完整")
	var opening_state: Dictionary = od.record.get("state", {}) if od.record.get("state") is Dictionary else {}
	if scenario_id == "" or str(opening_state.get("scenarioId", "")) != scenario_id:
		return Result.failure("link:06-scenario", "联动设置不是 06 戈梅利–基辅攻势")
	var root := SCENARIO_ROOT + scenario_id + "/"
	var runtime_read := JsonFile.read(root + "runtime.json")
	if not runtime_read.ok:
		return Result.failure("link:06-runtime", "06 runtime.json 不可读")
	var runtime: Dictionary = runtime_read.value.document
	var setup_read := JsonFile.read(root + "setup.json")
	if not setup_read.ok:
		return Result.failure("link:06-setup", "06 setup.json 不可读")
	var setup: Dictionary = setup_read.value.document
	var counters_read := JsonFile.read(COUNTERS_PATH)
	if not counters_read.ok:
		return Result.failure("link:06-counters", "TFB 算子库不可读")
	var definitions: Dictionary = counters_read.value.document.get("definitions", {}) \
		if counters_read.value.document.get("definitions") is Dictionary else {}
	var board: Dictionary = prepared.board
	var game := prepared.duplicate(false)
	game["campaignId"] = CAMPAIGN_ID
	game["scenarioId"] = scenario_id
	game["runtime"] = runtime
	game["setup"] = setup
	game["counterDefinitions"] = definitions
	var first := str(runtime.get("firstSide", "soviet"))
	game["firstSide"] = first
	game["secondSide"] = "axis" if first == "soviet" else "soviet"
	game["activeSide"] = first
	game["turnDates"] = (runtime.get("turnDates", []) as Array).duplicate(true)
	game["objectives"] = od.objectives
	game["over"] = false
	game["outcome"] = {}
	game["historyLog"] = []
	game["units"] = (opening_state.get("units", {}) as Dictionary).duplicate(true)
	game["aircraft"] = (opening_state.get("aircraft", {}) as Dictionary).duplicate(true)
	game["airOffMap"] = (opening_state.get("airOffMap", {}) as Dictionary).duplicate(true) \
		if opening_state.get("airOffMap") is Dictionary else (opening_state.get("airOffMap", []) as Array).duplicate(true)
	game["airPending"] = (opening_state.get("airPending", []) as Array).duplicate(true)
	game["deadPile"] = (opening_state.get("deadPile", []) as Array).duplicate(true)
	game["partisanPool"] = (opening_state.get("partisanPool", []) as Array).duplicate(true)
	game["partisanDraws"] = (opening_state.get("partisanDraws", []) as Array).duplicate(true)
	game["markers"] = (opening_state.get("markers", {}) as Dictionary).duplicate(true)
	game["reinforcementGroups"] = (od.reinforcements as Array).duplicate(true)
	game["weatherByGroup"] = prepared.get("weatherByGroup", {}).duplicate(true)
	game["history"] = prepared.get("history", {}).duplicate(true)
	game["weatherEffects"] = prepared.get("weatherEffects", {}).duplicate(true)
	game["weatherRolls"] = prepared.get("weatherRolls", []).duplicate(true)
	game["rng"] = prepared.get("rng", {}).duplicate(true)
	var playable := GomelKiev.playable_hexes(board, runtime)
	var expected := int(runtime.get("bounds", {}).get("expectedHexes", 0))
	if expected > 0 and playable.size() != expected:
		return Result.failure("link:06-bounds", "06 可玩区应为 %d 格，实算 %d 格" % [expected, playable.size()])
	game["playableHexes"] = playable
	var playable_set := {}
	for hex: String in playable:
		playable_set[hex] = true
	game["playableSet"] = playable_set
	var kiev_hexes: Array = []
	var kiev_cfg: Dictionary = runtime.get("kiev", {}) if runtime.get("kiev") is Dictionary else {}
	for raw_printed: Variant in kiev_cfg.get("hexes", []):
		var world := Map.to_world(board, str(kiev_cfg.get("work", "third-winter")), str(raw_printed))
		if world == "" or not playable_set.has(world):
			return Result.failure("link:06-kiev", "基辅城市格 %s 无法投影到可玩区" % str(raw_printed))
		kiev_hexes.append(world)
	if kiev_hexes.size() != 5:
		return Result.failure("link:06-kiev", "基辅应有 5 个城市格")
	game["kievHexes"] = kiev_hexes
	var gomel_cfg: Dictionary = runtime.get("gomel", {}) if runtime.get("gomel") is Dictionary else {}
	var gomel_hex := Map.to_world(board, str(gomel_cfg.get("work", "tfb")), str(gomel_cfg.get("hex", "")))
	if gomel_hex == "" or not playable_set.has(gomel_hex):
		return Result.failure("link:06-gomel", "戈梅利格无法投影到可玩区")
	game["gomelHex"] = gomel_hex
	var northwest := GomelKiev.northwest_objective(board, runtime)
	if not northwest.ok:
		return northwest
	game["northwestObjectiveHexes"] = northwest.value.hexes
	game["northwestObjectiveSet"] = northwest.value.set
	var map_a_west := {}
	var west_cfg: Dictionary = runtime.get("arrivalChannels", {}).get(
		"Third Winter Corps HQ or west edge of Map A", {}) \
		if runtime.get("arrivalChannels") is Dictionary else {}
	if west_cfg is Dictionary and str(west_cfg.get("westEdgeMap", "")) == "A":
		var rows: Array = west_cfg.get("westEdgeRow", [18, 35])
		for row in range(int(rows[0]), int(rows[1]) + 1):
			var world := Map.to_world(board, str(west_cfg.get("westEdgeWork", "third-winter")),
				"A58.%02d" % row)
			if world != "" and playable_set.has(world):
				map_a_west[world] = true
	if map_a_west.is_empty():
		return Result.failure("link:06-west-edge", "06 Map A 西缘格为空")
	game["mapAWestEdge"] = map_a_west
	var built_bases := _build_airbases(setup, board, playable_set)
	if not built_bases.ok:
		return built_bases
	game["airBases"] = built_bases.value
	game["dumps"] = _initial_supply_dumps(setup, board, playable_set)
	game["railheads"] = _map_hex_list(setup.get("supply", {}).get("railheads", []), board, playable_set)
	game["frontHqs"] = (runtime.get("frontHqs", []) as Array).duplicate(true)
	game["frontPostures"] = _initial_front_postures(runtime)
	for raw: Variant in (game.units as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		var ref := str(unit.get("ref", ""))
		if game.frontPostures.has(ref):
			unit["posture"] = str(game.frontPostures[ref].posture)
			unit["turnsInPosture"] = int(game.frontPostures[ref].turns)
	game["reserve"] = (runtime.get("reserve", {}) as Dictionary).duplicate(true)
	game["railCap"] = (runtime.get("railCap", {}) as Dictionary).duplicate(true)
	game["truckExtenders"] = (runtime.get("truckExtenders", {}) as Dictionary).duplicate(true)
	game["kesselHqs"] = (runtime.get("kesselHqs", {}) as Dictionary).duplicate(true)
	game["fortressUnits"] = (runtime.get("fortressUnits", {}) as Dictionary).duplicate(true)
	var kg: Array = []
	for raw_name: Variant in runtime.get("kgMarkers", []):
		var name := str(raw_name)
		kg.append({"name": name, "group": "tfb" if name.contains("TFB") else "third-winter",
			"placedHex": "", "inPool": true})
	game["kgMarkers"] = kg
	var pontoon_printed := str(setup.get("markers", {}).get("pontoon_marker", ""))
	game["pontoonMarker"] = Map.to_world(board, "tfb", pontoon_printed) \
		if pontoon_printed.begins_with("D") else Map.to_world(board, "third-winter", pontoon_printed)
	game["frontBarrage"] = _initial_barrage(runtime)
	game["frontBoundaryShiftSouth"] = 0
	game["cityControl"] = {}
	game["cityControlLog"] = []
	game["exitCombatSteps"] = 0
	game["exitLog"] = []
	game["partisanActivations"] = []
	game["partisanActivatedThisTurn"] = false
	game["supplyRolls"] = []
	game["replacementLog"] = []
	game["arrivalLog"] = {}
	game["arrivalSeq"] = 0
	game["arrivalGrants"] = []
	game["withdrawals"] = []
	game["withdrawalDoneDates"] = []
	var initial_control := _initial_city_control(game)
	game["cityControl"] = initial_control
	_begin_game_turn(game)
	_refresh_victory(game)
	return Result.success(game)


static func _build_airbases(setup: Dictionary, board: Dictionary, playable: Dictionary) -> Dictionary:
	var features: Dictionary = setup.get("features", {}) if setup.get("features") is Dictionary else {}
	var sources := {
		"axis": [["axis_level3_air_bases", 3], ["axis_level2_air_bases", 2], ["axis_level1_air_bases", 1]],
		"soviet": [["level3_air_bases", 3], ["level2_air_bases", 2], ["level1_air_bases", 1]],
	}
	var out := {}
	for side: String in sources:
		for spec: Array in sources[side]:
			var key := str(spec[0])
			var level := int(spec[1])
			for raw_printed: Variant in features.get(key, []):
				var printed := str(raw_printed)
				var group := GomelKiev.printed_group(printed.substr(0, 1))
				var world := Map.to_world(board, group, printed)
				if world == "" or not playable.has(world):
					return Result.failure("link:06-airbase", "空军基地 %s 无法投影到 06 可玩区" % printed)
				if out.has(world) and str(out[world].side) != side:
					return Result.failure("link:06-airbase", "空军基地 %s 双方归属冲突" % printed)
				var existing_level := int(out.get(world, {}).get("level", 0))
				out[world] = {"side": side, "level": maxi(level, existing_level), "printed": printed}
	return Result.success(out)


static func _map_hex_list(rows: Array, board: Dictionary, playable: Dictionary) -> Array:
	var out: Array = []
	for raw: Variant in rows:
		var printed := str(raw)
		var world := Map.to_world(board, GomelKiev.printed_group(printed.substr(0, 1)), printed)
		if world != "" and playable.has(world):
			out.append(world)
	return out


static func _initial_supply_dumps(setup: Dictionary, board: Dictionary, playable: Dictionary) -> Dictionary:
	var out := {}
	var groups: Dictionary = setup.get("supply", {}).get("on_map_sp", {}) \
		if setup.get("supply", {}) is Dictionary and setup.get("supply", {}).get("on_map_sp") is Dictionary else {}
	for raw_side: Variant in groups:
		var side := str(raw_side)
		for raw_row: Variant in groups[side]:
			if not raw_row is Dictionary:
				continue
			var row: Dictionary = raw_row
			var printed := str(row.get("hex", ""))
			var world := Map.to_world(board, GomelKiev.printed_group(printed.substr(0, 1)), printed)
			if world == "" or not playable.has(world):
				continue
			_deposit(out, side, world, int(row.get("sp", 0)) * 4)
	return out


static func _initial_front_postures(runtime: Dictionary) -> Dictionary:
	var out := {}
	var raw: Dictionary = runtime.get("frontPostures", {}) if runtime.get("frontPostures") is Dictionary else {}
	for ref: Variant in raw:
		var row: Dictionary = raw[ref] if raw[ref] is Dictionary else {}
		out[str(ref)] = {"posture": str(row.get("posture", "offensive")), "turns": int(row.get("turns", 0))}
	return out


static func _initial_barrage(runtime: Dictionary) -> Dictionary:
	var out := {}
	var raw: Dictionary = runtime.get("barrage", {}) if runtime.get("barrage") is Dictionary else {}
	for key: Variant in raw:
		if str(key) == "reuseDelayTurns":
			continue
		var row: Dictionary = raw[key] if raw[key] is Dictionary else {}
		var initial := str(row.get("initial", "ready"))
		out[str(key)] = {"status": initial, "readyTurn": int(row.get("readyTurn", 0)),
			"usedTurn": 0}
	return out


static func _initial_city_control(game: Dictionary) -> Dictionary:
	var out := {}
	var tracked := {}
	for raw_hex: Variant in game.get("kievHexes", []):
		tracked[str(raw_hex)] = true
	tracked[str(game.get("gomelHex", ""))] = true
	var seen := {}
	for raw: Variant in (game.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		var hex := str(unit.get("hex", ""))
		if not tracked.has(hex):
			continue
		if not seen.has(hex):
			seen[hex] = {}
		seen[hex][str(unit.get("side", ""))] = true
	for hex: Variant in seen:
		var sides: Dictionary = seen[hex]
		if sides.size() == 1:
			out[str(hex)] = str(sides.keys()[0])
	return out


static func _begin_game_turn(game: Dictionary) -> void:
	game["activeSide"] = str(game.get("firstSide", "soviet"))
	game["partisanActivatedThisTurn"] = false
	var turn := int(game.get("turn", 1))
	var date := str(game.get("date", ""))
	var barrage: Dictionary = game.get("frontBarrage", {}) if game.get("frontBarrage") is Dictionary else {}
	for key: Variant in barrage:
		var row: Dictionary = barrage[key]
		if str(row.get("status", "")) == "track" and int(row.get("readyTurn", 0)) > 0 \
				and turn >= int(row.get("readyTurn", 0)):
			row["status"] = "ready"
	_apply_withdrawals(game)
	_log(game, "turn-begin", {"turn": turn, "date": date,
		"arrivals": arrival_blocks(game, str(game.get("activeSide", "soviet"))).size(),
		"specialReplacementDue": special_replacement_due(game)})


static func _apply_withdrawals(game: Dictionary) -> void:
	var date := str(game.get("date", ""))
	var done: Array = game.get("withdrawalDoneDates", []) if game.get("withdrawalDoneDates") is Array else []
	if done.has(date):
		return
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	var ledger: Array = game.get("withdrawals", []) if game.get("withdrawals") is Array else []
	var log_rows: Array = []
	for raw: Variant in game.get("reinforcementGroups", []):
		if not raw is Dictionary:
			continue
		var group: Dictionary = raw
		if str(group.get("phase", "")) != "withdraw" or str(group.get("date", "")) != date:
			continue
		for raw_entry: Variant in group.get("entries", []):
			var entry: Dictionary = raw_entry
			var ref := str(entry.get("ref", ""))
			var matched: Array = []
			for raw_id: Variant in units:
				if str((units[raw_id] as Dictionary).get("ref", "")) == ref:
					matched.append(str(raw_id))
			if matched.is_empty():
				var missing := {"date": date, "ref": ref, "unitId": "", "notOnMap": true}
				ledger.append(missing)
				log_rows.append(missing.duplicate())
				continue
			for id: String in matched:
				units.erase(id)
				var row := {"date": date, "ref": ref, "unitId": id, "notOnMap": false}
				ledger.append(row)
				log_rows.append(row.duplicate())
	game["withdrawals"] = ledger
	done.append(date)
	game["withdrawalDoneDates"] = done
	if not log_rows.is_empty():
		_log(game, "withdraw", {"date": date, "removed": log_rows})


static func _log(game: Dictionary, event: String, data: Dictionary = {}) -> void:
	if not game.get("historyLog") is Array:
		game["historyLog"] = []
	(game.historyLog as Array).append({"turn": int(game.get("turn", 1)), "event": event, "data": data})


static func _deposit(dumps: Dictionary, side: String, hex: String, tokens: int) -> void:
	if hex == "" or tokens <= 0:
		return
	var id := Board.dump_id(side, hex)
	var dump: Dictionary = dumps.get(id, {"side": side, "location": "hex", "hex": hex, "tokens": 0})
	dump["tokens"] = int(dump.get("tokens", 0)) + tokens
	dumps[id] = dump


static func dump_tokens(game: Dictionary, side: String, hex: String) -> int:
	var dumps: Dictionary = game.get("dumps", {}) if game.get("dumps") is Dictionary else {}
	return int(dumps.get(Board.dump_id(side, hex), {}).get("tokens", 0))


static func _refresh_victory(game: Dictionary) -> Dictionary:
	var scored := GomelKiev.score(game)
	game["victory"] = scored
	return scored


static func set_hex_control(game: Dictionary, hex: String, side: String) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	if side not in ["soviet", "axis", ""]:
		return Result.failure("link:06-control", "控制方只能是 soviet 或 axis")
	var playable: Dictionary = game.get("playableSet", {}) if game.get("playableSet") is Dictionary else {}
	if not playable.has(hex):
		return Result.failure("link:06-hex", "格号不在 06 可玩区：%s" % hex)
	var control: Dictionary = game.get("cityControl", {}) if game.get("cityControl") is Dictionary else {}
	if side == "":
		control.erase(hex)
	else:
		control[hex] = side
	game["cityControl"] = control
	var log_rows: Array = game.get("cityControlLog", []) if game.get("cityControlLog") is Array else []
	log_rows.append({"turn": int(game.get("turn", 1)), "date": str(game.get("date", "")),
		"hex": hex, "side": side})
	game["cityControlLog"] = log_rows
	_log(game, "hex-control", {"hex": hex, "side": side})
	_refresh_victory(game)
	return Result.success({"hex": hex, "side": side})


static func set_hex_control_printed(game: Dictionary, work: String, printed: String, side: String) -> Dictionary:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hex := Map.to_world(board, work, printed)
	if hex == "":
		return Result.failure("link:06-hex", "印刷格号无法投影：%s %s" % [work, printed])
	return set_hex_control(game, hex, side)


static func move_unit(game: Dictionary, unit_id: String, hex: String) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	if not units.has(unit_id):
		return Result.failure("link:06-unit", "单位不存在：%s" % unit_id)
	var playable: Dictionary = game.get("playableSet", {}) if game.get("playableSet") is Dictionary else {}
	if not playable.has(hex):
		return Result.failure("link:06-hex", "格号不在 06 可玩区：%s" % hex)
	var unit: Dictionary = units[unit_id]
	unit["hex"] = hex
	_log(game, "unit-move", {"unitId": unit_id, "hex": hex})
	var tracked := {}
	for raw_hex: Variant in game.get("kievHexes", []):
		tracked[str(raw_hex)] = true
	tracked[str(game.get("gomelHex", ""))] = true
	if tracked.has(hex) and str(unit.get("side", "")) != "":
		return set_hex_control(game, hex, str(unit.get("side", "")))
	_refresh_victory(game)
	return Result.success({"unitId": unit_id, "hex": hex})


static func record_dead(game: Dictionary, ref: String, side: String, formation: String = "") -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	if ref == "":
		return Result.failure("link:06-dead", "死堆单位名称不能为空")
	var dead: Array = game.get("deadPile", []) if game.get("deadPile") is Array else []
	var entry := {"ref": ref, "side": side}
	if formation != "":
		entry["formation"] = formation
	dead.append(entry)
	game["deadPile"] = dead
	_log(game, "dead-pile", entry)
	_refresh_victory(game)
	return Result.success(GomelKiev.dead_pile_panzer_count(dead))


static func record_exit(game: Dictionary, steps: int, from_hex: String = "") -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	if steps <= 0:
		return Result.failure("link:06-exit", "离场战斗 step 须为正整数")
	var runtime: Dictionary = game.get("runtime", {}) if game.get("runtime") is Dictionary else {}
	var west_col := 58
	if runtime.get("exit") is Dictionary:
		west_col = int(runtime.exit.get("westEdgeColumn", 58))
	if from_hex != "":
		var pos := GomelKiev.parse_world(from_hex)
		var playable: Dictionary = game.get("playableSet", {}) if game.get("playableSet") is Dictionary else {}
		if pos.is_empty() or not playable.has(from_hex) or int(pos[0]) != west_col:
			return Result.failure("link:06-exit-edge", "苏军离场须从可玩区西缘出发")
	game["exitCombatSteps"] = int(game.get("exitCombatSteps", 0)) + steps
	var logs: Array = game.get("exitLog", []) if game.get("exitLog") is Array else []
	logs.append({"turn": int(game.get("turn", 1)), "date": str(game.get("date", "")),
		"steps": steps, "fromHex": from_hex})
	game["exitLog"] = logs
	_log(game, "west-exit", {"steps": steps, "fromHex": from_hex})
	var scored := _refresh_victory(game)
	return Result.success({"exitCombatSteps": int(game.exitCombatSteps), "sovietVP": int(scored.sovietVP)})


static func shift_front_boundary_south(game: Dictionary, hexes: int = 1) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	if hexes <= 0:
		return Result.failure("link:06-boundary", "方面军分界南移格数须为正整数")
	var runtime: Dictionary = game.get("runtime", {}) if game.get("runtime") is Dictionary else {}
	var max_shift := 4
	var markers: Dictionary = (game.get("setup", {}) as Dictionary).get("markers", {}) \
		if (game.get("setup", {}) as Dictionary).get("markers") is Dictionary else {}
	if markers.has("frontal_boundary_shift_max"):
		max_shift = int(markers.frontal_boundary_shift_max)
	elif runtime.get("frontBoundaryShiftMax") != null:
		max_shift = int(runtime.frontBoundaryShiftMax)
	var total := int(game.get("frontBoundaryShiftSouth", 0)) + hexes
	if total > max_shift:
		return Result.failure("link:06-boundary-limit", "方面军分界全程南移不得超过 %d 格" % max_shift)
	game["frontBoundaryShiftSouth"] = total
	_log(game, "front-boundary-shift", {"hexes": hexes, "total": total})
	return Result.success({"shiftSouth": total, "max": max_shift})


static func set_front_posture(game: Dictionary, ref: String, posture: String) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	if posture not in ["offensive", "regrouping"]:
		return Result.failure("link:06-front-posture", "方面军姿态只能是 regrouping 或 offensive")
	var fronts: Dictionary = game.get("frontPostures", {}) if game.get("frontPostures") is Dictionary else {}
	if not fronts.has(ref):
		return Result.failure("link:06-front-missing", "06 没有该方面军：%s" % ref)
	var row: Dictionary = fronts[ref]
	var changed := str(row.get("posture", "")) != posture
	if changed:
		row["turns"] = 0
	row["posture"] = posture
	fronts[ref] = row
	for raw: Variant in (game.get("units", {}) as Dictionary).values():
		if raw is Dictionary and str((raw as Dictionary).get("ref", "")) == ref:
			(raw as Dictionary)["posture"] = posture
			(raw as Dictionary)["turnsInPosture"] = int(row.turns)
	_log(game, "front-posture", {"ref": ref, "posture": posture, "changed": changed})
	return Result.success({"ref": ref, "posture": posture, "turns": int(row.turns)})


static func front_barrage_state(game: Dictionary) -> Dictionary:
	return (game.get("frontBarrage", {}) as Dictionary).duplicate(true) \
		if game.get("frontBarrage") is Dictionary else {}


static func use_front_barrage(game: Dictionary, front_key: String) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	var barrage: Dictionary = game.get("frontBarrage", {}) if game.get("frontBarrage") is Dictionary else {}
	if not barrage.has(front_key):
		return Result.failure("link:06-barrage-front", "未知方面军弹幕标记：%s" % front_key)
	var row: Dictionary = barrage[front_key]
	if str(row.get("status", "")) != "ready":
		return Result.failure("link:06-barrage-not-ready", "方面军炮兵弹幕标记尚未就绪")
	var runtime: Dictionary = game.get("runtime", {}) if game.get("runtime") is Dictionary else {}
	var delay := int((runtime.get("barrage", {}) as Dictionary).get("reuseDelayTurns", 9)) \
		if runtime.get("barrage") is Dictionary else 9
	row["status"] = "track"
	row["usedTurn"] = int(game.get("turn", 1))
	row["readyTurn"] = int(game.get("turn", 1)) + delay
	barrage[front_key] = row
	game["frontBarrage"] = barrage
	_log(game, "barrage-use", {"front": front_key, "readyTurn": int(row.readyTurn)})
	return Result.success({"front": front_key, "readyTurn": int(row.readyTurn)})


static func _valid_die(value: Variant) -> bool:
	return (value is int or value is float) and float(value) == float(int(value)) \
		and int(value) >= 1 and int(value) <= 6


## 苏军每图组掷 1 骰、各自除 3 向下取整送本组方面军 HQ；轴心两图组各 1 骰合计除 4 向下取整，
## 送到轴心 HQ、Kiev 或 Gomel 的指定格。每方每回合只结算一次。
static func roll_supply(game: Dictionary, side: String, dice: Dictionary, destination: String = "") -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	if side not in ["soviet", "axis"]:
		return Result.failure("link:06-supply", "补给骰方只能是 soviet 或 axis")
	var rolls: Array = game.get("supplyRolls", []) if game.get("supplyRolls") is Array else []
	for raw: Variant in rolls:
		if raw is Dictionary and int((raw as Dictionary).get("turn", 0)) == int(game.get("turn", 1)) \
				and str((raw as Dictionary).get("side", "")) == side:
			return Result.failure("link:06-supply-done", "本回合该方补给骰已结算")
	var runtime: Dictionary = game.get("runtime", {}) if game.get("runtime") is Dictionary else {}
	var cfg: Dictionary = runtime.get("supply", {}).get(side, {}) \
		if runtime.get("supply") is Dictionary else {}
	var groups: Array = cfg.get("diceByGroup", []) if cfg.get("diceByGroup") is Array else []
	if groups.is_empty():
		return Result.failure("link:06-supply-config", "06 缺少补给骰配置")
	var values := {}
	var total_die := 0
	for raw_group: Variant in groups:
		var group := str(raw_group)
		if not dice.has(group) or not _valid_die(dice[group]):
			return Result.failure("link:06-supply-die", "缺少或无效的 1D6：%s" % group)
		values[group] = int(dice[group])
		total_die += int(dice[group])
	var divisor := int(cfg.get("divisor", 1))
	if divisor <= 0:
		return Result.failure("link:06-supply-config", "补给骰除数无效")
	var sp_total := 0
	var deposits: Array = []
	var dumps: Dictionary = (game.get("dumps", {}) as Dictionary).duplicate(true) \
		if game.get("dumps") is Dictionary else {}
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	if side == "soviet":
		for raw_group: Variant in groups:
			var group := str(raw_group)
			var sp := floori(float(values[group]) / float(divisor))
			var front_ref := _front_hq_for_group(game, group)
			var hq_hex := _unit_hex_by_ref(units, front_ref)
			if hq_hex == "":
				return Result.failure("link:06-supply-front-hq", "找不到 %s 方面军 HQ" % group)
			var tokens := sp * 4
			if tokens > 0:
				_deposit(dumps, "soviet", hq_hex, tokens)
			sp_total += sp
			deposits.append({"group": group, "die": int(values[group]), "sp": sp,
				"hex": hq_hex, "frontHq": front_ref, "tokens": tokens})
	else:
		sp_total = int(total_die / divisor)
		if destination == "":
			return Result.failure("link:06-supply-dest", "轴心补给骰须指定 HQ、Kiev 或 Gomel 落点")
		var playable: Dictionary = game.get("playableSet", {}) if game.get("playableSet") is Dictionary else {}
		if not playable.has(destination) or not _axis_supply_destination(game, destination):
			return Result.failure("link:06-supply-dest", "轴心补给落点须为 HQ、Kiev 或 Gomel")
		var tokens_axis := sp_total * 4
		if tokens_axis > 0:
			_deposit(dumps, "axis", destination, tokens_axis)
		deposits.append({"dieSum": total_die, "sp": sp_total, "hex": destination, "tokens": tokens_axis})
	game["dumps"] = dumps
	var record := {"turn": int(game.get("turn", 1)), "date": str(game.get("date", "")),
		"side": side, "dice": values, "divisor": divisor, "sp": sp_total, "deposits": deposits}
	rolls.append(record)
	game["supplyRolls"] = rolls
	_log(game, "supply-roll", record)
	return Result.success(record)


static func _front_hq_for_group(game: Dictionary, group: String) -> String:
	var runtime: Dictionary = game.get("runtime", {}) if game.get("runtime") is Dictionary else {}
	var mapping: Dictionary = runtime.get("frontHqMapGroup", {}) \
		if runtime.get("frontHqMapGroup") is Dictionary else {}
	for ref: Variant in mapping:
		if str(mapping[ref]) == group:
			return str(ref)
	return ""


static func _unit_hex_by_ref(units: Dictionary, ref: String) -> String:
	if ref == "":
		return ""
	for raw: Variant in units.values():
		if raw is Dictionary and str((raw as Dictionary).get("ref", "")) == ref:
			return str((raw as Dictionary).get("hex", ""))
	return ""


static func _axis_supply_destination(game: Dictionary, hex: String) -> bool:
	if hex == str(game.get("gomelHex", "")):
		return true
	for raw_hex: Variant in game.get("kievHexes", []):
		if hex == str(raw_hex):
			return true
	for raw: Variant in (game.get("units", {}) as Dictionary).values():
		if raw is Dictionary and str((raw as Dictionary).get("side", "")) == "axis" \
				and str((raw as Dictionary).get("hex", "")) == hex:
			var ref := str((raw as Dictionary).get("ref", ""))
			if ref.contains("HQ"):
				return true
	return false


static func special_replacement_due(game: Dictionary) -> bool:
	if bool(game.get("over", false)):
		return false
	var runtime: Dictionary = game.get("runtime", {}) if game.get("runtime") is Dictionary else {}
	var cfg: Dictionary = runtime.get("replacements", {}).get("soviet", {}) \
		if runtime.get("replacements") is Dictionary else {}
	var dates: Array = cfg.get("specialDates", []) if cfg.get("specialDates") is Array else []
	return dates.has(str(game.get("date", "")))


static func variable_replacement_due(game: Dictionary, side: String) -> bool:
	if bool(game.get("over", false)):
		return false
	var runtime: Dictionary = game.get("runtime", {}) if game.get("runtime") is Dictionary else {}
	var cfg: Dictionary = runtime.get("replacements", {}).get(side, {}) \
		if runtime.get("replacements") is Dictionary else {}
	if side == "soviet":
		return true
	if side == "axis":
		var turn := int(game.get("turn", 1))
		var start_turn := int(cfg.get("variableFromTurn", 2))
		var every := int(cfg.get("variableEveryTurns", 2))
		return turn >= start_turn and (turn - start_turn) % every == 0
	return false


## 06 特殊补员（5 Oct / 19 Oct / 1 Nov）：记录本回合 2D6 骰点与和；具体 2D6→算子类别换算表
## 在 OCR/规则书表中尚未逐列核实，runtime.replacements.soviet.specialTableEncoded=false，表查暂不落账。
static func roll_special_replacement(game: Dictionary, dice: Array) -> Dictionary:
	if not special_replacement_due(game):
		return Result.failure("link:06-special-repl-date", "当前回合不是苏军特殊补员回合")
	var logs: Array = game.get("replacementLog", []) if game.get("replacementLog") is Array else []
	for raw: Variant in logs:
		if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "soviet-special" \
				and int((raw as Dictionary).get("turn", 0)) == int(game.get("turn", 1)):
			return Result.failure("link:06-special-repl-done", "本回合特殊补员骰已记录")
	if dice.size() != 2 or not _valid_die(dice[0]) or not _valid_die(dice[1]):
		return Result.failure("link:06-special-repl-die", "特殊补员须掷 2D6")
	var record := {"kind": "soviet-special", "turn": int(game.get("turn", 1)),
		"date": str(game.get("date", "")), "dice": [int(dice[0]), int(dice[1])],
		"sum": int(dice[0]) + int(dice[1]), "tableLookupPending": true}
	logs.append(record)
	game["replacementLog"] = logs
	_log(game, "special-replacement", record)
	return Result.success(record)


static func _entry_kind(game: Dictionary, entry: Dictionary, channel: String = "") -> String:
	if entry.has("kind") and str(entry.kind) != "":
		var kind := str(entry.kind)
		if kind == "sp":
			return "sp"
		if kind == "truck_point":
			return "truck_point"
		return kind
	## 渠道本身就是到达类别的最可靠依据：例如 Sov Yak.7b 在本地 counters.json 尚无精确定义，
	## 不能因缺定义就误判为地面单位。
	if channel == "Any Soviet Air Base":
		return "air"
	var ref := str(entry.get("ref", ""))
	var defs: Dictionary = game.get("counterDefinitions", {}) if game.get("counterDefinitions") is Dictionary else {}
	var def: Dictionary = defs.get(ref, {}).get("definition", {}) if defs.get(ref) is Dictionary else {}
	if str(def.get("type", "")) in ["Fighter", "Tactical Bomber", "Bomber", "Air Transport"] \
			or str(def.get("combat_category", "")) == "air":
		return "air"
	return "ground"


static func arrival_blocks(game: Dictionary, side: String = "") -> Array:
	if bool(game.get("over", false)):
		return []
	var actor := side if side != "" else str(game.get("activeSide", ""))
	var date := str(game.get("date", ""))
	var log: Dictionary = game.get("arrivalLog", {}) if game.get("arrivalLog") is Dictionary else {}
	var groups: Array = game.get("reinforcementGroups", []) if game.get("reinforcementGroups") is Array else []
	var out: Array = []
	for index in groups.size():
		var group: Dictionary = groups[index]
		if str(group.get("phase", "")) != "reinforce" or str(group.get("date", "")) != date \
				or str(group.get("side", "")) != actor:
			continue
		var key := "arrival:%d" % index
		if log.has(key):
			continue
		var entries: Array = []
		for raw: Variant in group.get("entries", []):
			var entry: Dictionary = raw
			entries.append({"ref": str(entry.get("ref", "")), "note": str(entry.get("note", "")),
				"kind": _entry_kind(game, entry, str(group.get("channel", ""))),
				"qty": int(entry.get("count", 1))})
		out.append({"key": key, "index": index, "date": date, "side": actor,
			"channel": str(group.get("channel", "")), "entries": entries})
	return out


static func arrival_targets(game: Dictionary, key: String, entry_index: int = 0) -> Array:
	var block: Dictionary = {}
	for raw: Variant in arrival_blocks(game):
		if str((raw as Dictionary).get("key", "")) == key:
			block = raw
			break
	if block.is_empty():
		return []
	var entries: Array = block.get("entries", []) if block.get("entries") is Array else []
	if entry_index < 0 or entry_index >= entries.size():
		return []
	var kind := str((entries[entry_index] as Dictionary).get("kind", "ground"))
	if kind == "truck_point":
		return []
	return GomelKiev.arrival_targets(game, str(block.get("channel", "")), kind)


static func _active_aircraft_at(game: Dictionary, hex: String) -> int:
	var count := 0
	for raw: Variant in (game.get("aircraft", {}) as Dictionary).values():
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex:
			count += 1
	return count


static func settle_arrivals(game: Dictionary, key: String, choice: Dictionary = {}) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束，不再结算到达")
	var block: Dictionary = {}
	for raw: Variant in arrival_blocks(game):
		if str((raw as Dictionary).get("key", "")) == key:
			block = raw
			break
	if block.is_empty():
		return Result.failure("link:06-arrival-stale", "该到达块不在当前日期与行动方的待办队列")
	var channel := str(block.get("channel", ""))
	var side := str(block.get("side", ""))
	var entries: Array = block.get("entries", []) if block.get("entries") is Array else []
	var hex_ground := str(choice.get("hex", choice.get("airHex", "")))
	var hex_air := str(choice.get("airHex", choice.get("hex", "")))
	var plan: Array = []
	for raw: Variant in entries:
		var entry: Dictionary = raw
		var kind := str(entry.get("kind", "ground"))
		if kind == "truck_point":
			plan.append({"kind": kind, "qty": int(entry.get("qty", 1))})
			continue
		if kind == "sp":
			if not GomelKiev.arrival_hex_allowed(game, channel, hex_ground, "sp"):
				return Result.failure("link:06-arrival-hex", "到达渠道 %s 不允许落 %s" % [channel, hex_ground])
			plan.append({"kind": kind, "qty": int(entry.get("qty", 1)), "hex": hex_ground})
			continue
		if kind == "air":
			if not GomelKiev.arrival_hex_allowed(game, channel, hex_air, "air"):
				return Result.failure("link:06-arrival-hex", "到达渠道 %s 不允许落 %s" % [channel, hex_air])
			var bases: Dictionary = game.get("airBases", {}) if game.get("airBases") is Dictionary else {}
			var level := int(bases.get(hex_air, {}).get("level", 0))
			var capacity := 4 + level
			if _active_aircraft_at(game, hex_air) >= capacity:
				return Result.failure("link:06-arrival-capacity", "空军基地 %s 已满（上限 %d）" % [hex_air, capacity])
			plan.append({"kind": kind, "ref": str(entry.get("ref", "")),
				"note": str(entry.get("note", "")), "hex": hex_air})
			continue
		if not GomelKiev.arrival_hex_allowed(game, channel, hex_ground, "ground"):
			return Result.failure("link:06-arrival-hex", "到达渠道 %s 不允许落 %s" % [channel, hex_ground])
		plan.append({"kind": "ground", "ref": str(entry.get("ref", "")),
			"note": str(entry.get("note", "")), "hex": hex_ground})
	var record := {"date": str(block.get("date", "")), "side": side, "channel": channel,
		"placed": [], "grants": []}
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	var aircraft: Dictionary = game.get("aircraft", {}) if game.get("aircraft") is Dictionary else {}
	var defs: Dictionary = game.get("counterDefinitions", {}) if game.get("counterDefinitions") is Dictionary else {}
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	for raw: Variant in plan:
		var row: Dictionary = raw
		var kind := str(row.kind)
		if kind == "truck_point":
			var grant := {"turn": int(game.get("turn", 1)), "date": str(game.get("date", "")),
				"side": side, "kind": "truck_point", "count": int(row.qty)}
			(game.get("arrivalGrants", []) as Array).append(grant)
			record.grants.append(grant)
			continue
		if kind == "sp":
			var dumps: Dictionary = game.get("dumps", {}) if game.get("dumps") is Dictionary else {}
			_deposit(dumps, side, str(row.hex), int(row.qty) * 4)
			game["dumps"] = dumps
			record.placed.append({"kind": "sp", "hex": str(row.hex), "sp": int(row.qty),
				"tokens": int(row.qty) * 4})
			continue
		var ref := str(row.ref)
		var definition := ""
		if defs.has(ref) and defs[ref] is Dictionary and (defs[ref] as Dictionary).get("definition") is Dictionary:
			definition = str((defs[ref] as Dictionary).definition.get("id", ""))
		var group := _hex_map_group(board, str(row.hex))
		if kind == "air":
			var air_seq := int(game.get("arrivalSeq", 0)) + 1
			game["arrivalSeq"] = air_seq
			var air_id := "%s:arrival:air:%d" % [str(game.get("scenarioId", "")), air_seq]
			var air_row := {"id": air_id, "side": side, "ref": ref, "hex": str(row.hex),
				"mapGroup": group, "reduced": false, "active": true, "definition": definition,
				"note": str(row.note), "sourceWork": "tfb", "arrival": true}
			if definition == "":
				air_row["definitionMissing"] = true
			aircraft[air_id] = air_row
			record.placed.append({"kind": "air", "id": air_id, "ref": ref, "hex": str(row.hex)})
		else:
			var unit_seq := int(game.get("arrivalSeq", 0)) + 1
			game["arrivalSeq"] = unit_seq
			var unit_id := "%s:arrival:unit:%d" % [str(game.get("scenarioId", "")), unit_seq]
			var unit_row := {"id": unit_id, "side": side, "ref": ref, "hex": str(row.hex),
				"mapGroup": group, "mode": "combat", "reduced": false, "definition": definition,
				"note": str(row.note), "sourceWork": "tfb", "arrival": true}
			if definition == "":
				unit_row["definitionMissing"] = true
			units[unit_id] = unit_row
			record.placed.append({"kind": "ground", "id": unit_id, "ref": ref, "hex": str(row.hex)})
	game["units"] = units
	game["aircraft"] = aircraft
	var log: Dictionary = game.get("arrivalLog", {}) if game.get("arrivalLog") is Dictionary else {}
	log[key] = record
	game["arrivalLog"] = log
	_log(game, "arrival-settle", {"key": key, "channel": channel, "placed": record.placed.size()})
	_refresh_victory(game)
	return Result.success(record)


static func _hex_map_group(board: Dictionary, hex: String) -> String:
	var addresses: Array = Map.source_addresses(board, hex)
	for raw: Variant in addresses:
		if raw is Dictionary:
			var work := str((raw as Dictionary).get("work", ""))
			if work in ["third-winter", "tfb"]:
				return work
	return "third-winter"


## TFB §3.7b：激活是翻开一枚已在盘的未激活（面朝下）游击队，不是从留池生成新单位。
static func _inactive_partisan_ids(game: Dictionary) -> Array:
	var out: Array = []
	for raw_id: Variant in (game.get("units", {}) as Dictionary):
		if not game.units[raw_id] is Dictionary:
			continue
		var unit: Dictionary = game.units[raw_id]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("hex", "")) == "":
			continue
		if not str(unit.get("ref", "")).to_lower().contains("partisan"):
			continue
		if unit.get("active", true) == false:
			out.append(str(raw_id))
	out.sort()
	return out


static func partisan_activation_allowed(game: Dictionary) -> bool:
	if bool(game.get("over", false)) or bool(game.get("partisanActivatedThisTurn", false)):
		return false
	var runtime: Dictionary = game.get("runtime", {}) if game.get("runtime") is Dictionary else {}
	var cfg: Dictionary = runtime.get("partisans", {}) if runtime.get("partisans") is Dictionary else {}
	if not bool(cfg.get("activationOnOddDates", false)):
		return false
	if not GomelKiev.odd_date(str(game.get("date", ""))):
		return false
	return not _inactive_partisan_ids(game).is_empty()


static func activate_partisan(game: Dictionary, unit_id: String = "") -> Dictionary:
	if not partisan_activation_allowed(game):
		return Result.failure("link:06-partisan", "仅奇数日期回合可激活 1 枚在盘未激活游击队")
	var candidates := _inactive_partisan_ids(game)
	var chosen := unit_id
	if chosen == "":
		chosen = str(candidates[0])
	elif not candidates.has(chosen):
		return Result.failure("link:06-partisan-unit", "没有可翻面的在盘未激活游击队：%s" % chosen)
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	var unit: Dictionary = units[chosen]
	var ref := str(unit.get("ref", ""))
	var hex := str(unit.get("hex", ""))
	unit["active"] = true
	unit["mode"] = "combat"
	unit.erase("moveMode")
	units[chosen] = unit
	game["units"] = units
	game["partisanActivatedThisTurn"] = true
	var record := {"turn": int(game.get("turn", 1)), "date": str(game.get("date", "")),
		"unitId": chosen, "ref": ref, "hex": hex}
	var rows: Array = game.get("partisanActivations", []) if game.get("partisanActivations") is Array else []
	rows.append(record)
	game["partisanActivations"] = rows
	_log(game, "partisan-activate", record)
	_refresh_victory(game)
	return Result.success(record)


static func finalize_victory(game: Dictionary) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	var scored := _refresh_victory(game)
	var result := str(scored.get("result", "axis"))
	var winner := "soviet" if result in ["soviet-decisive", "soviet-tactical"] \
		else ("axis" if result == "axis" else "draw")
	var level := "victory"
	if result == "soviet-decisive":
		level = "decisive"
	elif result == "soviet-tactical":
		level = "tactical"
	elif result == "draw":
		level = "draw"
	var label := ""
	var terminal: Dictionary = game.get("objectives", {}).get("terminal", {}) \
		if game.get("objectives") is Dictionary else {}
	for raw_band: Variant in terminal.get("bands", []):
		if raw_band is Dictionary and str((raw_band as Dictionary).get("level", "")) == level:
			label = str((raw_band as Dictionary).get("label", ""))
	var outcome := scored.duplicate(true)
	outcome["winner"] = winner
	outcome["level"] = level
	outcome["label"] = label
	outcome["turn"] = int(game.get("turn", 1))
	game["victory"] = outcome
	game["outcome"] = outcome
	game["over"] = true
	_log(game, "game-over", outcome)
	return outcome


## 结束当前玩家回合：先手→后手；后手结束后推进天气、方面军姿态计时并进入下一回合；
## 到达终局回合（13）时结算 06 胜负。
static func end_player_turn(game: Dictionary, next_weather: Callable = Callable()) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:06-over", "对局已结束")
	var first := str(game.get("firstSide", "soviet"))
	var second := str(game.get("secondSide", "axis"))
	var active := str(game.get("activeSide", first))
	if active == first:
		game["activeSide"] = second
		_log(game, "side-end", {"side": first, "next": second})
		return Result.success(game)
	if active != second:
		return Result.failure("link:06-side", "当前行动方无效：%s" % active)
	var turn := int(game.get("turn", 1))
	var terminal_turn := int(game.get("objectives", {}).get("terminal", {}).get("turn", 0)) \
		if game.get("objectives") is Dictionary else 0
	if terminal_turn <= 0:
		terminal_turn = (game.get("turnDates", []) as Array).size()
	var dates: Array = game.get("turnDates", []) if game.get("turnDates") is Array else []
	var advanced_pre: Dictionary = {}
	if turn < terminal_turn:
		if next_weather.is_null() or not next_weather.is_valid():
			return Result.failure("link:06-weather-callback", "进入下一回合须提供天气推进回调")
		if turn >= dates.size():
			return Result.failure("link:06-turn-dates", "回合日期已用尽")
		var next_date := str(dates[turn])
		var advanced: Variant = next_weather.call(game, next_date)
		if not advanced is Dictionary:
			return Result.failure("link:06-weather", "天气推进未返回结果")
		if not bool(advanced.get("ok", false)):
			return advanced
		advanced_pre = advanced.value
		_advance_front_postures(advanced_pre)
	_log(game, "side-end", {"side": second, "next": first})
	if turn >= terminal_turn:
		game["activeSide"] = first
		finalize_victory(game)
		return Result.success(game)
	_begin_game_turn(advanced_pre)
	return Result.success(advanced_pre)


static func _advance_front_postures(game: Dictionary) -> void:
	var fronts: Dictionary = game.get("frontPostures", {}) if game.get("frontPostures") is Dictionary else {}
	for ref: Variant in fronts:
		var row: Dictionary = fronts[ref]
		row["turns"] = int(row.get("turns", 0)) + 1
		fronts[ref] = row
	game["frontPostures"] = fronts
	for raw: Variant in (game.get("units", {}) as Dictionary).values():
		if raw is Dictionary and fronts.has(str((raw as Dictionary).get("ref", ""))):
			var ref := str((raw as Dictionary).get("ref", ""))
			(raw as Dictionary)["turnsInPosture"] = int(fronts[ref].turns)