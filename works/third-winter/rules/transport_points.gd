extends RefCounted

## OCS 13.2c / 6.1f — 把同一格、同型的普通运输算子重新打包成印值点数。
## 移植自 `src/match/scorpion-transport-points.ts` 的 `repackScorpionTransport`；
## 印值分母从原生 `data.view.catalog.definitions` 读，部署模板取 `catalog.counters`。
##
## 判定口径已交回通规集：可合并（§13.2c）、窗口（§13.2c）、单份边界（§13.2c）
## 分别由 `scripts/rules/series/transport_points.gd` 的 `mergeable`/`window_ok`/`division_ok` 给出。
## 本文件只留作品侧的东西：盘面键读写、计数器库存、印值分母挑选、序列号与移动账本。

const Result := preload("res://scripts/core/result.gd")
const SpPayment := preload("res://works/third-winter/rules/sp_payment.gd")
const SeriesTransportPoints := preload("res://scripts/rules/series/transport_points.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")

## 作品表值：运输点数每点可载的 T 数（通规 §13.2c 只说"以 SP 为单位"，比值由作品表给）。
const CARGO_PER_POINT := 4
const CAMPAIGN_REPACK := "repack-campaign-transport"


## `assertScorpionTransportWindow`：本方玩家回合、移动段、未解冻、无战斗/炮击待决。
static func window(state: Dictionary, side: String) -> bool:
	if state.get("kind") != "playing" or state.get("victory") != null:
		return false
	var turn: Dictionary = state.get("turn", {})
	if str(turn.get("step", {}).get("kind", "")) != "player-turn":
		return false
	var cursor: Dictionary = Board.cursor_of(state)
	if not SeriesTransportPoints.window_ok(str(cursor.get("phase", "")), str(cursor.get("phasing", "")), side):
		return false
	if str(turn.get("weather", {}).get("ground", "")) == "thaw":
		return false
	if state.get("combat") != null or state.get("barrage") != null:
		return false
	return true


## `transportPoints(definition)` — 运输印值点数；非运输/无点数返回 0。
static func points(unit: Dictionary, data: Dictionary) -> int:
	var definition: Dictionary = _definition(data, str(unit.get("definition", "")))
	if str(definition.get("kind", "")) != "transport":
		return 0
	var value: Variant = definition.get("transport")
	if value == null:
		return 0
	var count := int(value)
	return count if count > 0 else 0


static func tokens(unit: Dictionary) -> int:
	return SpPayment.carried_tokens(unit)


## `collectTransportPoints`：同一格、同 allowance/mobility 的普通运输算子，逐枚给出点数与货载。
static func collect(state: Dictionary, side: String, ids: Array, data: Dictionary) -> Dictionary:
	if ids.is_empty():
		return Result.failure("transport_choice", "请选择运输算子")
	var seen := {}
	for value: Variant in ids:
		var id := str(value)
		if seen.has(id):
			return Result.failure("transport_choice", "运输算子不能重复选择")
		seen[id] = true
	var first: Dictionary = Board.unit_by_id(state, str(ids[0]))
	if first.is_empty():
		return Result.failure("transport_choice", "请选择同一格的普通运输算子")
	var rows: Array = []
	for value: Variant in ids:
		var id := str(value)
		var unit: Dictionary = Board.unit_by_id(state, id)
		if unit.is_empty() or str(unit.get("side", "")) != side:
			return Result.failure("transport_choice", "请选择同一格的普通运输算子")
		var definition: Dictionary = _definition(data, str(unit.get("definition", "")))
		var count := points(unit, data)
		if str(definition.get("kind", "")) != "transport" or count <= 0:
			return Result.failure("transport_choice", "请选择同一格的普通运输算子")
		## §13.2c：同格、同方、同移动类型与同印值，且都不是编内卡车/延伸器/战斗单位。
		if not SeriesTransportPoints.mergeable(_facts(first), _facts(unit)):
			return Result.failure("transport_choice", "运输算子须同格、同型")
		rows.append({"id": id, "unit": unit, "points": count, "tokens": tokens(unit)})
	return Result.success({"rows": rows, "points": _sum(rows, "points"), "tokens": _sum(rows, "tokens")})


static func same_hex_group(units: Dictionary, side: String, selected: String, data: Dictionary) -> Array:
	var base: Dictionary = units.get(selected, {})
	if base.get("side") != side or points(base, data) == 0:
		return []
	var group := [selected]
	for id: String in units:
		var unit: Dictionary = units[id]
		if id != selected and unit.get("hex") == base.get("hex") and points(unit, data) > 0 \
				and SeriesTransportPoints.mergeable(_facts(base), _facts(unit)):
			group.append(id)
	return group


## `regularTransportDefinition`：在同方、同 mobility/allowance 的运输印值里找指定点数的那一枚。
static func regular_definition(catalog: Dictionary, base: Dictionary, count: int) -> String:
	if count <= 0:
		return ""
	var definitions: Dictionary = catalog.get("definitions", {})
	var mobility := str(base.get("mobility", ""))
	var allowance := int(base.get("allowance", 0))
	for key: String in definitions:
		var row: Dictionary = definitions[key]
		if str(row.get("kind", "")) != "transport" or str(row.get("side", "")) != str(base.get("side", "")):
			continue
		if (row.get("abilities", []) as Array).has("organic_truck"):
			continue
		var profile: Dictionary = row.get("moveProfile", {})
		if str(profile.get("mobility", "track")) == "track":
			continue
		if str(profile.get("mobility", "")) != mobility or int(profile.get("allowance", 0)) != allowance:
			continue
		if int(row.get("transport", 0)) != count:
			continue
		return key
	return ""


## `deployScorpionGroundCounter`：catalog 模板 + 落格 + 步损 0；模板缺失时不臆造计数器。
static func deploy(catalog: Dictionary, definition: String, hex: String, fallback := {}) -> Dictionary:
	var template: Dictionary = catalog.get("counters", {}).get(definition, {})
	if template.is_empty() and not fallback.is_empty():
		var printed: Dictionary = catalog.get("definitions", {}).get(definition, {})
		if printed.get("kind") == "transport" and str(printed.get("sourceId", "")).begins_with("tp_"):
			template = fallback.merged({"definition": definition}, true)
	if template.is_empty():
		return {}
	var unit: Dictionary = template.duplicate(true)
	unit["hex"] = hex
	unit["stepsLost"] = 0
	return unit


## 作品层适配战役的移动账及 ID。印值、守恒和继承剩余移动力由通规校验。
static func repack_campaign(state: Dictionary, side: String, action: Dictionary, data: Dictionary,
		preview := false) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if not SeriesTransportPoints.window_ok(str(cursor.get("phase", "")), str(cursor.get("phasing", "")), side) \
			or state.get("movementSegment") != "movement" or state.get("combat") != null \
			or state.get("barrage") != null or state.get("weather", {}).get("ground") == "thaw":
		return Result.failure("transport_window", "只能在并非解冻的本方移动段重新打包运输点")
	var ids: Variant = action.get("unitIds", [])
	var divisions: Variant = action.get("divisions", [])
	if not ids is Array or not divisions is Array or not ids.all(func(id: Variant) -> bool: return id is String) \
			or not divisions.all(func(row: Variant) -> bool: return row is Dictionary):
		return Result.failure("transport_choice", "运输点数分配格式有误")
	var old_units: Dictionary = state.opening.units
	var collected := collect({"units": old_units}, side, ids, data)
	if not collected.ok:
		return collected
	if not SeriesTransportPoints.divisions_ok(collected.value.rows, divisions, CARGO_PER_POINT):
		return Result.failure("transport_keep", "必须保留全部运输点数与货载，每点最多载 4T")
	var progress: Dictionary = state.get("groundMovement", {}).duplicate(true)
	var moved: Array = progress.get("moved", [])
	var spent: Dictionary = progress.get("transportSpent", {})
	var active := str(progress.get("activeTransport", ""))
	var movement := SeriesTransportPoints.repack_movement(ids, moved, spent, active,
		action.get("continueWith"), divisions.size())
	if not movement.ok:
		return movement
	var units := old_units.duplicate()
	var ferried: Array = progress.get("khersonUnits", [])
	var stopped: Array = progress.get("transportStopped", [])
	var has_ferried: bool = ids.any(func(id: String) -> bool: return id in ferried)
	for id: String in ids:
		units.erase(id)
		moved.erase(id)
		spent.erase(id)
		stopped.erase(id)
		ferried.erase(id)
	if active in ids:
		progress.erase("activeTransport")
	var catalog: Dictionary = data.get("view", {}).get("catalog", {})
	var base: Dictionary = collected.value.rows[0].unit
	var serial := int(state.get("nextTransportSerial", 1))
	for index in divisions.size():
		var division: Dictionary = divisions[index]
		var key := regular_definition(catalog, base, int(division.points))
		if key.is_empty():
			return Result.failure("transport_denomination", "没有对应点数的印刷运输面")
		var unit := base.duplicate(true)
		unit["definition"] = key
		unit["transportCargoTokens"] = int(division.get("tokens", 0))
		var id := str(ids[index]) if index < ids.size() else ""
		while id.is_empty() or units.has(id):
			id = "campaign-transport:%s:%d" % [side, serial]
			serial += 1
		units[id] = unit
		spent[id] = movement.value.spent
		if movement.value.started:
			moved.append(id)
			if index == movement.value.continuation:
				progress["activeTransport"] = id
			else:
				stopped.append(id)
		if has_ferried:
			ferried.append(id)
	var checked := _assert_stock(old_units, units, side, data)
	if not checked.ok:
		return checked
	if preview:
		return Result.success(true)
	var next := state.duplicate(true)
	next.opening.units = units.duplicate(true)
	next["nextTransportSerial"] = serial
	progress.merge({"moved": moved, "transportSpent": spent,
		"transportStopped": stopped, "khersonUnits": ferried}, true)
	next["groundMovement"] = progress
	return Result.success(next)


static func campaign_options(state: Dictionary, side: String, ids: Array, data: Dictionary) -> Array:
	var collected := collect({"units": state.get("opening", {}).get("units", {})}, side, ids, data)
	if not collected.ok or collected.value.points < 2:
		return []
	var catalog: Dictionary = data.get("view", {}).get("catalog", {})
	var base: Dictionary = collected.value.rows[0].unit
	var denominations := []
	for value in range(1, collected.value.points + 1):
		if not regular_definition(catalog, base, value).is_empty():
			denominations.append(value)
	var prior: Array = collected.value.rows.map(func(row: Dictionary) -> int: return row.points)
	prior.sort()
	prior.reverse()
	var progress: Dictionary = state.get("groundMovement", {})
	var options := []
	for parts: Array in SeriesTransportPoints.partitions(collected.value.points, denominations):
		if parts == prior:
			continue
		for split: Array in SeriesTransportPoints.cargo_partitions(collected.value.tokens, parts):
			var divisions := []
			for index in parts.size():
				divisions.append({"points": parts[index], "tokens": split[index]})
			var action := {"type": CAMPAIGN_REPACK, "unitIds": ids, "divisions": divisions}
			if not repack_campaign(state, side, action, data, true).ok:
				continue
			options.append(action)
			if str(progress.get("activeTransport", "")) in ids:
				for index in parts.size():
					var continuation := action.merged({"continueWith": index})
					if repack_campaign(state, side, continuation, data, true).ok:
						options.append(continuation)
			if options.size() >= 24:
				return options.slice(0, 24)
	return options


## `repackScorpionTransport`：全部点数与货载都要留在新分母里。
static func repack(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if not window(state, side):
		return Result.failure("transport_window", "只能在并非解冻的移动段重新打包运输点")
	var ids: Array = action.get("unitIds", [])
	var collected: Dictionary = collect(state, side, ids, data)
	if not collected.ok:
		return collected
	var rows: Array = collected.value.rows
	var total_points := int(collected.value.points)
	var total_tokens := int(collected.value.tokens)
	var divisions: Array = action.get("divisions", [])
	if divisions.is_empty() or _sum(divisions, "points") != total_points or _sum(divisions, "tokens") != total_tokens:
		return Result.failure("transport_keep", "必须保留全部运输点与货载")
	var catalog: Dictionary = data.get("view", {}).get("catalog", {})
	var base: Dictionary = rows[0].unit
	var replacements: Array = []
	for value: Variant in divisions:
		var division: Dictionary = value
		var count := int(division.get("points", 0))
		var load := int(division.get("tokens", 0))
		var key := regular_definition(catalog, base, count)
		if key.is_empty() or not SeriesTransportPoints.division_ok(count, load, CARGO_PER_POINT):
			return Result.failure("transport_denomination", "请选择印值分母，且货载不超过点数 × 4")
		var unit := deploy(catalog, key, str(base.get("hex", "")), base)
		if unit.is_empty():
			return Result.failure("transport_denomination", "计数器库存里没有对应的运输模板")
		unit["transportCargoTokens"] = load
		replacements.append(unit)
	## `Only the active transport may retain movement after repacking`
	var activity: Dictionary = state.get("groundActivity", {})
	var paused: Variant = activity.get("transport")
	var active := "" if paused == null else str((paused as Dictionary).get("unitId", ""))
	var moved: Array = state.get("moved", [])
	var spent_book: Dictionary = activity.get("spent", {}).duplicate()
	var moving := SeriesTransportPoints.repack_movement(ids, moved, spent_book, active,
		action.get("continueWith"), replacements.size())
	if not moving.ok:
		return moving
	var units: Dictionary = state.get("units", {}).duplicate(true)
	for value: Variant in ids:
		units.erase(str(value))
		spent_book.erase(str(value))
	var serial := int(state.get("nextTransportSerial", 1))
	var new_ids: Array = []
	for index in replacements.size():
		var new_id := ""
		if index < ids.size():
			new_id = str(ids[index])
		else:
			while true:
				new_id = "transport:%s:%d" % [side, serial]
				serial += 1
				if not units.has(new_id):
					break
		units[new_id] = replacements[index]
		spent_book[new_id] = moving.value.spent
		new_ids.append(new_id)
	var open := ""
	if moving.value.continuation >= 0:
		open = str(new_ids[moving.value.continuation])
	var kept_moved: Array = []
	for value: Variant in moved:
		if not ids.has(str(value)):
			kept_moved.append(value)
	if moving.value.started or not open.is_empty():
		for value: Variant in new_ids:
			kept_moved.append(value)
	var entered := false
	if paused != null:
		entered = bool((paused as Dictionary).get("enteredHex", false))
	var stock := _assert_stock(state.get("units", {}), units, side, data)
	if not stock.ok:
		return stock
	state["units"] = units
	state["nextTransportSerial"] = serial
	state["moved"] = kept_moved
	var next_activity: Dictionary = activity.duplicate(true)
	next_activity["spent"] = spent_book
	next_activity["transport"] = null if open.is_empty() else {"unitId": open, "enteredHex": entered}
	state["groundActivity"] = next_activity
	state["overrunMarch"] = null
	state["groundCaptureMove"] = null
	return Result.success(state)


## `assertTransportStock`：只查计数增加的方向；老存档超过后来配置的上限仍可继续往下拆。
static func _assert_stock(before: Dictionary, after: Dictionary, side: String, data: Dictionary) -> Dictionary:
	var rows: Array = data.get("view", {}).get("transportRows", [])
	var limits := {}
	for row: Variant in rows:
		if row is Dictionary and (row as Dictionary).get("limit") != null:
			limits[_row_key(row)] = int(row.get("limit", 0))
	if not limits.is_empty():
		var excess := SeriesTransportPoints.excess_stock(_unit_stock(before, side, data), _unit_stock(after, side, data), limits)
		if not excess.is_empty():
			return Result.failure("transport_stock", "运输计数器库存超限：%s" % excess)
	return Result.success(true)


static func _unit_stock(units: Dictionary, side: String, data: Dictionary) -> Dictionary:
	var counts := {}
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side or unit.get("combat") == true or unit.get("organicTruck") != null:
			continue
		var key := _definition_key(_definition(data, str(unit.get("definition", ""))))
		if not key.is_empty():
			counts[key] = int(counts.get(key, 0)) + 1
	return counts


static func _definition_key(definition: Dictionary) -> String:
	if str(definition.get("kind", "")) != "transport":
		return ""
	var profile: Variant = definition.get("moveProfile")
	if not profile is Dictionary:
		return ""
	var count := int(definition.get("transport", 0))
	if count <= 0:
		return ""
	return "%s:%s:%d:%d" % [str(definition.get("side", "")), str((profile as Dictionary).get("mobility", "")),
		int((profile as Dictionary).get("allowance", 0)), count]


static func _row_key(row: Dictionary) -> String:
	return "%s:%s:%d:%d" % [str(row.get("side", "")), str(row.get("mobility", "")),
		int(row.get("allowance", 0)), int(row.get("points", 0))]


static func _definition(data: Dictionary, key: String) -> Dictionary:
	return data.get("view", {}).get("catalog", {}).get("definitions", {}).get(key, {})


## 把作品算子字段翻成通规 `mergeable` 认得的面。
static func _facts(unit: Dictionary) -> Dictionary:
	return {
		"side": str(unit.get("side", "")),
		"hex": str(unit.get("hex", "")),
		"mobility": str(unit.get("mobility", "")),
		"allowance": int(unit.get("allowance", 0)),
		"isOrganicTruck": unit.get("organicTruck") != null,
		"isExtender": unit.get("extender") != null,
		"combat": unit.get("combat") == true,
	}


static func _sum(rows: Array, field: String) -> int:
	var total := 0
	for row: Dictionary in rows:
		total += int(row.get(field, 0))
	return total
