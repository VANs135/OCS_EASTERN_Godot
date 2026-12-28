extends RefCounted

## 1 月联动只读取已合并的初设。F 图独立底稿不叠加，以免重复放置转隶单位。
const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")
const Map := preload("res://works/linked-campaigns/data/board.gd")
const PATH := "res://works/crimea/data/source/january-link.json"
const VALUES_PATH := "res://works/linked-campaigns/data/january_unit_values.json"
const CONTROL_PATH := "res://works/linked-campaigns/data/january_initial_control.json"


static func load_january(board: Dictionary, date: String) -> Dictionary:
	var imported := JsonFile.read(PATH)
	if not imported.ok:
		return imported
	var data: Variant = imported.value.document
	if not data is Dictionary or not data.get("setup") is Dictionary or not data.get("pieces") is Array \
			or not data.get("arrivals") is Array or not data.get("turnDates") is Array \
			or data.turnDates.is_empty() or data.turnDates[0] != date:
		return Result.failure("link:crimea-opening-data", "1 月联动数据库的日期或结构无效")
	var values_read := JsonFile.read(VALUES_PATH)
	if not values_read.ok:
		return values_read
	var values: Variant = values_read.value.document
	if not values is Dictionary or not values.get("units") is Dictionary:
		return Result.failure("link:crimea-unit-values", "1 月联动算子战斗/RE 数据表无效")
	var control_read := JsonFile.read(CONTROL_PATH)
	if not control_read.ok:
		return control_read
	var control_data: Variant = control_read.value.document
	if not control_data is Dictionary or not control_data.get("control") is Dictionary \
			or not ("work" in control_data) or str(control_data.work) == "":
		return Result.failure("link:crimea-initial-control", "1 月联动初始控制表无效")
	var names := {}
	var units := {}
	for piece: Dictionary in data.pieces:
		var id := str(piece.get("id", ""))
		var name := str(piece.get("name", ""))
		if id.is_empty() or name.is_empty() or units.has(id) or names.has(name):
			return Result.failure("link:crimea-unit", "无效或重复的 1 月联动算子：%s" % name)
		var row: Variant = (values.units as Dictionary).get(name)
		if not row is Dictionary or not (row as Dictionary).has("combat") or not (row as Dictionary).has("re"):
			return Result.failure("link:crimea-unit-values", "1 月联动缺少算子战斗/RE：%s" % name)
		var combat_value: Variant = (row as Dictionary).combat
		var re_value: Variant = (row as Dictionary).re
		if typeof(combat_value) != TYPE_BOOL \
				or not (typeof(re_value) in [TYPE_INT, TYPE_FLOAT]) or float(re_value) < 0.0:
			return Result.failure("link:crimea-unit-values", "1 月联动算子战斗/RE 取值无效：%s" % name)
		var normalized: Dictionary = piece.duplicate(true)
		normalized["combat"] = bool(combat_value)
		normalized["re"] = float(re_value)
		units[id] = normalized
		names[name] = id
	var control := {}
	for raw_hex: Variant in (control_data.control as Dictionary):
		var printed := str(raw_hex)
		var side := str(control_data.control[raw_hex])
		if side not in ["axis", "soviet"]:
			return Result.failure("link:crimea-initial-control", "1 月联动初始控制方无效：%s" % printed)
		var world := Map.to_world(board, str(control_data.work), printed)
		if world.is_empty() or not board.hexes.has(world) or not bool(board.hexes[world].on_map):
			return Result.failure("link:crimea-initial-control", "联动初始控制格不在封版地图：%s" % printed)
		control[world] = side
	var extra: Variant = control_data.get("extraControl", [])
	if not extra is Array:
		return Result.failure("link:crimea-initial-control", "1 月联动附加控制表格式无效")
	for row: Variant in extra:
		if not row is Dictionary:
			return Result.failure("link:crimea-initial-control", "1 月联动附加控制条目无效")
		var extra_work := str((row as Dictionary).get("work", ""))
		var extra_printed := str((row as Dictionary).get("hex", ""))
		var extra_side := str((row as Dictionary).get("side", ""))
		if not (extra_work in ["crimea", "third-winter"]) or not (extra_side in ["axis", "soviet"]):
			return Result.failure("link:crimea-initial-control", "1 月联动附加控制方或图无效：%s" % extra_printed)
		var extra_world := Map.to_world(board, extra_work, extra_printed)
		if extra_world.is_empty() or not board.hexes.has(extra_world) or not bool(board.hexes[extra_world].on_map):
			return Result.failure("link:crimea-initial-control", "联动附加控制格不在封版地图：%s" % extra_printed)
		control[extra_world] = extra_side
	if control.is_empty():
		return Result.failure("link:crimea-initial-control", "1 月联动初始控制表为空")
	var setup := {}
	for field: String in data.setup:
		var response := _resolve(data.setup[field], names, board)
		if not response.ok:
			return response
		setup[field] = response.value
	var by_date := {}
	for source: Dictionary in data.arrivals:
		var response := _resolve(source, names, board)
		if not response.ok:
			return response
		var arrival_date: String = source.date
		if not by_date.has(arrival_date):
			by_date[arrival_date] = []
		by_date[arrival_date].append(response.value)
	return Result.success({"meta": data.meta, "setup": setup, "unitDefinitions": units,
		"initialHexControl": control, "turnDates": data.turnDates,
		"arrivalsByDate": by_date, "objectives": data.objectives, "transfers": data.transfers})


static func _resolve(value: Variant, names: Dictionary, board: Dictionary) -> Dictionary:
	if value is Array:
		var result := []
		for child: Variant in value:
			var row := _resolve(child, names, board)
			if not row.ok:
				return row
			result.append(row.value)
		return Result.success(result)
	if not value is Dictionary:
		return Result.success(value)
	var result := {}
	for key: String in value:
		var row := _resolve(value[key], names, board)
		if not row.ok:
			return row
		result[key] = row.value
	if value.has("ref"):
		var id: String = names.get(value.ref, "")
		if id.is_empty():
			return Result.failure("link:crimea-unit-ref", "联动初设或到达缺少算子 %s" % value.ref)
		result["unitId"] = id
	var at: Variant = value.get("at")
	if at is Dictionary and (at.has("box") or at.get("any", false)):
		return Result.success(result)
	var printed := str(value.get("hex", ""))
	if at is Dictionary and at.has("map") and at.has("col") and at.has("row"):
		printed = "%s%d.%02d" % [at.map, at.col, at.row]
	if _is_panel_hex(printed):
		var work := "crimea" if printed.begins_with("F") else "third-winter"
		var hex := Map.to_world(board, work, printed)
		if hex.is_empty() or not board.hexes[hex].on_map:
			return Result.failure("link:crimea-setup-hex", "联动格不在封版地图：%s" % printed)
		result["worldAnchor" if value.has("within") else "worldHex"] = hex
	return Result.success(result)


static func _is_panel_hex(value: String) -> bool:
	return value.length() >= 4 and value[0] in ["A", "B", "C", "D", "F"] and value.contains(".")
