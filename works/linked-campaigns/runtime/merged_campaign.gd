extends RefCounted

## L3（东线联动层）：9 月/1 月正式合并初设的跨图回合状态装配与回合驱动。
## 本文件只消费 `prepare` 已装载的合并初设快照，不另判规则、不改 L1/L2：
## - 装配盘面/盒内单位、飞机与池、标记、初始控制、算术定义与回合日历；
## - 跨图回合机沿用先手→后手→整回合→下一回合（天气回调返回新状态）口径；
## - 当前日期的到达块按行动方列出待办（`arrival_blocks`），到达结算与动作链留待后续批次。
const Result := preload("res://scripts/core/result.gd")

const GROUPS := {
	"tfb-ttw": ["tfb", "third-winter"],
	"ttw-crimea": ["third-winter", "crimea"],
}
const WORK := {"ttw": "third-winter", "tfb": "tfb", "crimea": "crimea"}
const DATA_PACKS := {
	"tfb-ttw": ["tfb-ttw-september", "tfb-ttw-january"],
	"ttw-crimea": ["ttw-crimea-september"],
}
const MARKER_KINDS := ["marker", "air-army-hq", "luftflotte-hq"]


## 在 `Linked.prepare(...)` 结果上装配正式合并初设回合状态。
static func build(prepared: Dictionary) -> Dictionary:
	var map_id := str(prepared.get("mapId", ""))
	if not GROUPS.has(map_id):
		return Result.failure("link:campaign-map", "未知联动地图组：%s" % map_id)
	var opening_v: Variant = prepared.get("opening", {})
	var data_v: Variant = prepared.get("openingData", {})
	if not opening_v is Dictionary or not data_v is Dictionary:
		return Result.failure("link:campaign-opening", "联动设置缺少 opening/openingData")
	var opening: Dictionary = opening_v
	var od: Dictionary = data_v
	var opening_id := str(opening.get("id", ""))
	var pack := str(opening.get("dataPack", ""))
	if not (DATA_PACKS.get(map_id, []) as Array).has(pack):
		return Result.failure("link:campaign-opening", "该联动的初设不是正式合并快照：%s/%s" % [map_id, opening_id])
	var first := str(opening.get("firstSide", "soviet"))
	if first not in ["soviet", "axis"]:
		return Result.failure("link:campaign-opening", "合并初设先手无效：%s" % first)
	var meta_v: Variant = od.get("meta", {})
	var setup_v: Variant = od.get("setup", {})
	var dates_v: Variant = od.get("turnDates", [])
	var defs_v: Variant = od.get("unitDefinitions", od.get("pieces", {}))
	var control_v: Variant = od.get("initialHexControl", {})
	var objectives_v: Variant = od.get("objectives", {})
	if not meta_v is Dictionary or not setup_v is Dictionary or not dates_v is Array \
			or not defs_v is Dictionary or not control_v is Dictionary or not objectives_v is Dictionary:
		return Result.failure("link:campaign-opening-data", "合并初设缺少 meta/setup/turnDates/unitDefinitions/initialHexControl/objectives")
	var meta: Dictionary = meta_v
	var setup: Dictionary = setup_v
	var dates: Array = dates_v
	var defs: Dictionary = defs_v
	var control: Dictionary = control_v
	var objectives: Dictionary = objectives_v
	if str(meta.get("id", "")) != "%s/%s" % [map_id, opening_id]:
		return Result.failure("link:campaign-opening-data", "合并初设标识与设置索引不一致")
	if dates.is_empty() or dates.size() != int(opening.get("turns", dates.size())):
		return Result.failure("link:campaign-turn-dates", "合并初设回合日历与设置索引回合数不一致")
	if int(prepared.get("turn", 0)) != 1 or str(prepared.get("date", "")) != str(dates[0]):
		return Result.failure("link:campaign-turn-dates", "合并初设须从首回合日期装配")
	if not setup.get("units") is Array or not setup.get("air") is Array or not setup.get("markers") is Array:
		return Result.failure("link:campaign-setup", "合并初设 setup 缺少 units/air/markers 数组")
	if not objectives.get("terminal") is Dictionary:
		return Result.failure("link:campaign-objectives", "合并初设缺少终局回合配置")
	var terminal_turn := int((objectives.get("terminal") as Dictionary).get("turn", 0))
	if terminal_turn <= 0 or terminal_turn > dates.size():
		return Result.failure("link:campaign-objectives", "合并初设终局回合超出回合日历")
	var weather_v: Variant = prepared.get("weatherByGroup", {})
	if not weather_v is Dictionary or (weather_v as Dictionary).is_empty():
		return Result.failure("link:campaign-weather", "合并初设缺少首回合天气")
	var weather_by_group: Dictionary = weather_v
	for group: String in GROUPS[map_id]:
		if not weather_by_group.get(group) is Dictionary or (weather_by_group[group] as Dictionary).is_empty():
			return Result.failure("link:campaign-weather", "合并初设天气缺少地图组：%s" % group)

	var game := prepared.duplicate(false)
	game["campaignId"] = "%s/%s" % [map_id, opening_id]
	game["openingId"] = opening_id
	game["title"] = str(meta.get("title", opening_id))
	game["firstSide"] = first
	game["secondSide"] = "axis" if first == "soviet" else "soviet"
	game["activeSide"] = first
	game["turnDates"] = dates.duplicate(true)
	game["objectives"] = objectives.duplicate(true)
	game["groups"] = (GROUPS[map_id] as Array).duplicate()
	game["over"] = false
	game["terminalReached"] = false
	game["outcome"] = {}
	game["historyLog"] = []
	game["weatherByGroup"] = weather_by_group.duplicate(true)
	game["history"] = (prepared.get("history", {}) as Dictionary).duplicate(true) \
		if prepared.get("history") is Dictionary else {}
	game["weatherEffects"] = (prepared.get("weatherEffects", {}) as Dictionary).duplicate(true) \
		if prepared.get("weatherEffects") is Dictionary else {}
	game["weatherRolls"] = (prepared.get("weatherRolls", []) as Array).duplicate(true) \
		if prepared.get("weatherRolls") is Array else []
	game["rng"] = (prepared.get("rng", {}) as Dictionary).duplicate(true) \
		if prepared.get("rng") is Dictionary else {}
	game["openingUnitDefinitions"] = defs
	game["weatherMeta"] = (od.get("weather", {}) as Dictionary).duplicate(true) \
		if od.get("weather") is Dictionary else {}
	game["transfers"] = (od.get("transfers", []) as Array).duplicate(true) \
		if od.get("transfers") is Array else []

	var by_name := {}
	for raw_id: Variant in defs:
		var def: Variant = defs[raw_id]
		if not def is Dictionary:
			continue
		var key := str((def as Dictionary).get("source_db", "")) + "|" + str((def as Dictionary).get("name", ""))
		if not by_name.has(key):
			by_name[key] = str(raw_id)

	var built_units := _build_units(setup.get("units", []), defs, by_name)
	var built_air := _build_air(setup.get("air", []), defs, by_name)
	var built_markers := _build_markers(setup.get("markers", []), defs, by_name)
	game["units"] = built_units.units
	game["unitsByRef"] = built_units.by_ref
	game["rvgkBoxes"] = built_units.rvgk_boxes
	game["setupRefs"] = built_units.setup_refs
	game["placedUnitCount"] = built_units.placed
	game["boxedUnitCount"] = built_units.boxed
	game["unplacedUnitCount"] = built_units.unplaced
	game["unitMissingDefinitions"] = built_units.missing_defs
	game["aircraft"] = built_air.placed
	game["airPool"] = built_air.pool
	game["markers"] = built_markers.on_map
	game["markersByRef"] = built_markers.by_ref
	game["markerPool"] = []
	game["hexControl"] = control.duplicate(true)
	game["arrivalsByDate"] = (od.get("arrivalsByDate", {}) as Dictionary).duplicate(true) \
		if od.get("arrivalsByDate") is Dictionary else {}
	game["arrivalLog"] = {}
	game["arrivalSeq"] = 0
	game["deadPile"] = []

	var extras := {}
	for key: Variant in setup:
		if str(key) in ["units", "air", "markers"]:
			continue
		var value: Variant = setup[key]
		if value is Dictionary:
			extras[key] = (value as Dictionary).duplicate(true)
		elif value is Array:
			extras[key] = (value as Array).duplicate(true)
		else:
			extras[key] = value
	game["setupExtras"] = extras
	game["deadPile"] = _copy_array(extras.get("tfbDeadPile", []))
	game["pools"] = _copy_dict(extras.get("tfbPools", extras.get("crimeaPools", {})))
	game["randomAlerts"] = _copy_array(extras.get("tfbRandomAlerts", []))
	game["formationGroups"] = _copy_array(extras.get("tfbFormationGroups", []))
	game["pendingAirMarkers"] = _copy_array(extras.get("tfbPendingAirMarkers", []))
	game["rvgkBoxMarkers"] = _copy_dict(extras.get("ttwRvgkMarkers", {}))
	game["fortresses"] = _copy_array(extras.get("ttwFortresses", []))
	game["kampfgruppeMarkers"] = _copy_dict(extras.get("ttwKampfgruppeMarkers", {}))
	game["setupChoices"] = _copy_array(extras.get("ttwSetupChoices", []))
	game["tfbMarkers"] = _copy_dict(extras.get("tfbMarkers", {}))
	game["tfbPartisanSetup"] = _copy_dict(extras.get("tfbPartisanSetup", {}))
	game["tfbSupply"] = _copy_dict(extras.get("tfbSupply", {}))
	game["tfbRvgkBoxes"] = _copy_dict(extras.get("tfbRvgkBoxes", {}))
	game["crimeaPools"] = _copy_dict(extras.get("crimeaPools", {}))
	game["ignoredCrimeaConditional"] = _copy_dict(extras.get("ignoredCrimeaConditional", {}))

	_begin_game_turn(game)
	return Result.success(game)


static func _copy_array(value: Variant) -> Array:
	return (value as Array).duplicate(true) if value is Array else []


static func _copy_dict(value: Variant) -> Dictionary:
	return (value as Dictionary).duplicate(true) if value is Dictionary else {}


static func _definition_for(row: Dictionary, defs: Dictionary, by_name: Dictionary, group: String) -> Dictionary:
	var uid := str(row.get("unitId", ""))
	if uid != "" and defs.has(uid) and defs[uid] is Dictionary:
		return defs[uid]
	var key := group + "|" + str(row.get("ref", ""))
	if by_name.has(key):
		var resolved := str(by_name[key])
		if defs.has(resolved) and defs[resolved] is Dictionary:
			return defs[resolved]
	return {}


static func _row_side(row: Dictionary, definition: Dictionary) -> String:
	var side := str(row.get("side", ""))
	if side == "":
		side = str(definition.get("side", ""))
	return side


static func _work_of(source_db: String) -> String:
	return str(WORK.get(source_db, source_db))


static func _build_units(rows: Array, defs: Dictionary, by_name: Dictionary) -> Dictionary:
	var units := {}
	var by_ref := {}
	var rvgk_boxes := {}
	var setup_refs := {}
	var placed := 0
	var boxed := 0
	var unplaced := 0
	var missing_defs := 0
	for index in rows.size():
		var row: Dictionary = rows[index]
		var ref := str(row.get("ref", ""))
		var source_db := str(row.get("source_db", ""))
		var definition := _definition_for(row, defs, by_name, source_db)
		if definition.is_empty():
			missing_defs += 1
		var uid := str(row.get("unitId", definition.get("id", "")))
		var id := "mc:u:%d" % (index + 1)
		var box := str(row.get("rvgkBox", ""))
		var world := str(row.get("worldHex", ""))
		var status := "box" if box != "" else ("on-map" if world != "" else "unplaced")
		var piece := row.duplicate(true)
		piece.merge({
			"id": id, "unitId": uid, "definitionId": uid, "ref": ref,
			"side": _row_side(row, definition), "work": _work_of(source_db), "sourceDb": source_db,
			"group": "units", "hex": world, "status": status,
			"hasProfile": definition.get("profile") is Dictionary,
			"combat": bool(definition.get("combat", false)),
			"re": float(definition.get("re", 0.0)),
			"destroyed": false, "eliminated": false,
		}, true)
		units[id] = piece
		if not by_ref.has(ref):
			by_ref[ref] = []
		(by_ref[ref] as Array).append(id)
		if box != "":
			boxed += 1
			if not rvgk_boxes.has(box):
				rvgk_boxes[box] = []
			(rvgk_boxes[box] as Array).append(id)
		elif world != "":
			placed += 1
			setup_refs[ref] = true
		else:
			unplaced += 1
	return {"units": units, "by_ref": by_ref, "rvgk_boxes": rvgk_boxes,
		"setup_refs": setup_refs, "placed": placed, "boxed": boxed,
		"unplaced": unplaced, "missing_defs": missing_defs}


static func _build_air(rows: Array, defs: Dictionary, by_name: Dictionary) -> Dictionary:
	var placed := {}
	var pool: Array = []
	for index in rows.size():
		var row: Dictionary = rows[index]
		var ref := str(row.get("ref", ""))
		var source_db := str(row.get("source_db", ""))
		var definition := _definition_for(row, defs, by_name, source_db)
		var uid := str(row.get("unitId", definition.get("id", "")))
		var id := "mc:a:%d" % (index + 1)
		var world := str(row.get("worldHex", ""))
		var entry := str(row.get("entry", ""))
		var placement := "hex" if world != "" else ("any_airbase" if entry == "any_airbase" else "pool")
		var piece := row.duplicate(true)
		piece.merge({
			"id": id, "unitId": uid, "definitionId": uid, "ref": ref,
			"side": _row_side(row, definition), "work": _work_of(source_db), "sourceDb": source_db,
			"group": "air", "hex": world, "placement": placement,
			"status": "on-map" if world != "" else "pool",
			"hasProfile": definition.get("profile") is Dictionary,
			"reduced": bool(row.get("reduced", false)),
		}, true)
		if world != "":
			placed[id] = piece
		else:
			pool.append(piece)
	return {"placed": placed, "pool": pool}


static func _build_markers(rows: Array, defs: Dictionary, by_name: Dictionary) -> Dictionary:
	var on_map: Array = []
	var by_ref := {}
	for index in rows.size():
		var row: Dictionary = rows[index]
		var ref := str(row.get("ref", ""))
		var source_db := str(row.get("source_db", ""))
		var definition := _definition_for(row, defs, by_name, source_db)
		var uid := str(row.get("unitId", definition.get("id", "")))
		var id := "mc:m:%d" % (index + 1)
		var world := str(row.get("worldHex", ""))
		var piece := row.duplicate(true)
		piece.merge({
			"id": id, "unitId": uid, "definitionId": uid, "ref": ref,
			"side": _row_side(row, definition), "work": _work_of(source_db), "sourceDb": source_db,
			"group": "marker", "hex": world,
			"status": "on-map" if world != "" else "unplaced",
		}, true)
		on_map.append(piece)
		if not by_ref.has(ref):
			by_ref[ref] = []
		(by_ref[ref] as Array).append(id)
	return {"on_map": on_map, "by_ref": by_ref}


static func _begin_game_turn(game: Dictionary) -> void:
	game["activeSide"] = str(game.get("firstSide", "soviet"))
	var date := str(game.get("date", ""))
	var blocks: Array = []
	if game.get("arrivalsByDate") is Dictionary:
		var raw_blocks: Variant = (game.arrivalsByDate as Dictionary).get(date, [])
		if raw_blocks is Array:
			blocks = (raw_blocks as Array).duplicate(false)
	var entries := 0
	for raw_block: Variant in blocks:
		if raw_block is Dictionary:
			entries += ((raw_block as Dictionary).get("entries", []) as Array).size()
	game["turnArrivals"] = {"date": date, "turn": int(game.get("turn", 1)), "blocks": blocks, "entries": entries}
	_log(game, "turn-begin", {"turn": int(game.get("turn", 1)), "date": date, "arrivals": entries})


static func _log(game: Dictionary, event: String, data: Dictionary = {}) -> void:
	if not game.get("historyLog") is Array:
		game["historyLog"] = []
	(game.historyLog as Array).append({"turn": int(game.get("turn", 1)), "event": event, "data": data})


static func _terminal_turn(game: Dictionary) -> int:
	var objectives: Dictionary = game.get("objectives", {}) if game.get("objectives") is Dictionary else {}
	var terminal: Dictionary = objectives.get("terminal", {}) if objectives.get("terminal") is Dictionary else {}
	var turn := int(terminal.get("turn", 0))
	if turn <= 0:
		turn = (game.get("turnDates", []) as Array).size() if game.get("turnDates") is Array else 0
	return turn


## 当前日期 + 当前行动方的待办到达块（`arrivalLog` 已记的跳过）。本批只列队，不落盘。
static func arrival_blocks(game: Dictionary, side: String = "") -> Array:
	if bool(game.get("over", false)):
		return []
	var actor := side if side != "" else str(game.get("activeSide", ""))
	var date := str(game.get("date", ""))
	var out: Array = []
	var log: Dictionary = game.get("arrivalLog", {}) if game.get("arrivalLog") is Dictionary else {}
	var by_date: Dictionary = game.get("arrivalsByDate", {}) if game.get("arrivalsByDate") is Dictionary else {}
	var defs: Dictionary = game.get("openingUnitDefinitions", {}) if game.get("openingUnitDefinitions") is Dictionary else {}
	var raw_blocks: Variant = by_date.get(date, [])
	var blocks: Array = raw_blocks if raw_blocks is Array else []
	for index in blocks.size():
		var block: Dictionary = blocks[index]
		if str(block.get("side", "")) != actor:
			continue
		var key := "%s|%s|%d" % [str(block.get("date", date)), str(block.get("side", actor)), index]
		if log.has(key):
			continue
		var entries: Array = []
		for raw_entry: Variant in block.get("entries", []):
			var entry: Dictionary = raw_entry
			var uid := _text(entry.get("unitId", ""))
			var ref := _text(entry.get("ref", ""))
			var definition: Dictionary = defs.get(uid, {}) if uid != "" and defs.get(uid) is Dictionary else {}
			entries.append({
				"ref": ref,
				"unitId": uid,
				"note": _text(entry.get("note", "")),
				"qty": _quantity(entry),
				"kind": _entry_kind(definition, entry),
				"definitionMissing": (uid != "" or ref != "") and definition.is_empty(),
			})
		out.append({
			"key": key, "index": index, "date": date, "side": actor,
			"phase": _text(block.get("phase", "")),
			"channel": _text(block.get("channel", "")),
			"sourceDb": _text(block.get("source_db", "")),
			"entries": entries,
		})
	return out


static func _text(value: Variant) -> String:
	return "" if value == null else str(value)


static func _entry_kind(definition: Dictionary, entry: Dictionary) -> String:
	if not definition.is_empty():
		var kind := _normalize_kind(_text(definition.get("kind", "")))
		if kind != "":
			return kind
	var raw_kind := _normalize_kind(_text(entry.get("kind", "")).strip_edges())
	if raw_kind != "":
		return raw_kind
	var counter_kind := _text(entry.get("counterKind", "")).strip_edges().to_lower()
	if counter_kind != "":
		return counter_kind
	return "event"


static func _normalize_kind(kind: String) -> String:
	if kind in MARKER_KINDS:
		return "marker"
	if kind == "aircraft":
		return "air"
	return kind


static func _quantity(entry: Dictionary) -> int:
	var raw: Variant = entry.get("qty", 1)
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		return maxi(1, int(raw))
	if typeof(raw) == TYPE_STRING and str(raw).is_valid_int():
		return maxi(1, int(str(raw)))
	return 1


## 结束当前玩家回合：先手结束后轮到后手；后手结束后收整回合并调用天气回调进入下一回合。
## 回调签名 fun(state, next_date) -> Result（返回 `Linked.next_weather` 的结果）。
## 失败时不改写调用方状态；成功跨回合时返回新状态（与 `january_campaign.gd` 同口径）。
static func end_player_turn(game: Dictionary, next_weather: Callable = Callable()) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var first := str(game.get("firstSide", "soviet"))
	var second := str(game.get("secondSide", "axis"))
	var active := str(game.get("activeSide", first))
	if active == first:
		game["activeSide"] = second
		_log(game, "side-end", {"side": first, "next": second})
		return Result.success(game)
	if active != second:
		return Result.failure("link:campaign-side", "当前行动方无效：%s" % active)
	var turn := int(game.get("turn", 1))
	var terminal_turn := _terminal_turn(game)
	var dates: Array = game.get("turnDates", []) if game.get("turnDates") is Array else []
	if turn >= terminal_turn:
		_log(game, "side-end", {"side": second, "next": first})
		game["activeSide"] = first
		game["terminalReached"] = true
		game["over"] = true
		var objectives: Dictionary = game.get("objectives", {}) if game.get("objectives") is Dictionary else {}
		game["outcome"] = {"status": "pending-scoring", "turn": turn, "date": str(game.get("date", "")),
			"result": str(objectives.get("result", ""))}
		_log(game, "terminal", {"turn": turn, "date": str(game.get("date", ""))})
		return Result.success(game)
	if next_weather.is_null() or not next_weather.is_valid():
		return Result.failure("link:campaign-weather-callback", "进入下一回合须提供天气推进回调")
	if turn >= dates.size():
		return Result.failure("link:campaign-turn-dates", "回合日期已用尽")
	var next_date := str(dates[turn])
	var advanced: Variant = next_weather.call(game, next_date)
	if not advanced is Dictionary:
		return Result.failure("link:campaign-weather", "天气推进未返回结果")
	if not bool((advanced as Dictionary).get("ok", false)):
		return advanced
	var next_state: Variant = (advanced as Dictionary).get("value", {})
	if not next_state is Dictionary:
		return Result.failure("link:campaign-weather", "天气推进缺少新状态")
	var next_game: Dictionary = next_state
	if str(next_game.get("campaignId", "")) != str(game.get("campaignId", "")) \
			or int(next_game.get("turn", 0)) != turn + 1 or str(next_game.get("date", "")) != next_date:
		return Result.failure("link:campaign-weather", "天气推进返回的回合/日期与当前回合不一致")
	var next_weather_by_group: Variant = next_game.get("weatherByGroup", {})
	if not next_weather_by_group is Dictionary:
		return Result.failure("link:campaign-weather", "天气推进缺少 weatherByGroup")
	for group: String in (game.get("groups", []) as Array):
		if not (next_weather_by_group as Dictionary).get(group) is Dictionary \
				or ((next_weather_by_group as Dictionary).get(group, {}) as Dictionary).is_empty():
			return Result.failure("link:campaign-weather", "天气推进缺少地图组天气：%s" % group)
	if not next_game.get("units") is Dictionary or not next_game.get("hexControl") is Dictionary:
		return Result.failure("link:campaign-weather", "天气推进丢失盘面状态")
	next_game = next_game.duplicate(false)
	var next_log: Variant = next_game.get("historyLog", [])
	next_game["historyLog"] = (next_log as Array).duplicate(true) if next_log is Array else []
	_log(next_game, "side-end", {"side": second, "next": first})
	_begin_game_turn(next_game)
	return Result.success(next_game)