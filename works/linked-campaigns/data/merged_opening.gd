extends RefCounted

## 联动正式合并初设快照装载器。快照由 tools/build-linked-openings.py 生成；
## 本装载器只负责按“来源作品组”解析引用、把印刷格投影到封版世界格并校验日期。
const Map := preload("res://works/linked-campaigns/data/board.gd")
const Result := preload("res://scripts/core/result.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const WORK := {"ttw": "third-winter", "tfb": "tfb", "crimea": "crimea"}


static func load_snapshot(board: Dictionary, date: String, path: String) -> Dictionary:
	var file := JsonFile.read(path)
	if not file.ok:
		return file
	var data: Variant = file.value.document
	if not data is Dictionary or not data.get("setup") is Dictionary \
			or not data.get("pieces") is Array or not data.get("arrivals") is Array \
			or not data.get("meta") is Dictionary:
		return Result.failure("link:opening-format", "合并初设快照缺少 setup/pieces/arrivals/meta：%s" % path)
	var turn_dates: Variant = data.get("turnDates", [])
	if not turn_dates is Array or (turn_dates as Array).is_empty() or str(turn_dates[0]) != date:
		return Result.failure("link:opening-date", "合并初设首回合日期与设置索引不一致：%s" % path)

	var pieces := {}
	var names := {}
	var unique := {}
	for raw_piece: Variant in data.pieces:
		if not raw_piece is Dictionary:
			return Result.failure("link:opening-piece", "算子条目格式错误")
		var piece: Dictionary = raw_piece
		var id := str(piece.get("id", ""))
		var name := str(piece.get("name", ""))
		var group := str(piece.get("source_db", ""))
		if id.is_empty() or name.is_empty() or not WORK.has(group) or pieces.has(id):
			return Result.failure("link:opening-piece", "算子条目缺少唯一 id/name/来源：%s" % id)
		var key := group + "|" + name
		if names.has(key):
			return Result.failure("link:opening-piece", "同一作品组内算子引用重名：%s" % key)
		pieces[id] = piece.duplicate(true)
		names[key] = id
		if unique.has(name):
			unique[name] = ""
		else:
			unique[name] = id

	var setup: Dictionary = (data.setup as Dictionary).duplicate(true)
	for section in ["units", "air", "markers"]:
		var rows: Variant = setup.get(section, [])
		if not rows is Array:
			return Result.failure("link:opening-setup", "合并初设 %s 不是数组" % section)
		for index in (rows as Array).size():
			var resolved := _resolve(rows[index], names, unique, board, "")
			if not resolved.ok:
				return resolved
			rows[index] = resolved.value
	for section: Variant in setup:
		if section in ["units", "air", "markers", "notes", "totals"]:
			continue
		var extras := _resolve_hexes(setup[section], board, "")
		if not extras.ok:
			return extras
		setup[section] = extras.value

	var control := {}
	for raw_control: Variant in data.get("initialControl", []):
		if not raw_control is Dictionary:
			return Result.failure("link:opening-control", "初始控制条目格式错误")
		var work := str(raw_control.get("work", ""))
		var printed := str(raw_control.get("hex", ""))
		var side := str(raw_control.get("side", ""))
		if work not in WORK.values() or side not in ["axis", "soviet"] or printed.is_empty():
			return Result.failure("link:opening-control", "初始控制条目缺少作品/格号/阵营")
		var world := Map.to_world(board, work, printed)
		if world.is_empty() or board.hexes.get(world, {}).get("on_map", true) != true:
			return Result.failure("link:opening-control", "初始控制格不在联动封版：%s %s" % [work, printed])
		control[world] = side

	var arrivals: Array = []
	var arrivals_by_date := {}
	for raw_block: Variant in data.arrivals:
		var resolved_block := _resolve(raw_block, names, unique, board, "")
		if not resolved_block.ok:
			return resolved_block
		var block: Dictionary = resolved_block.value
		var block_date := str(block.get("date", ""))
		if block_date.is_empty() or not (turn_dates as Array).has(block_date):
			return Result.failure("link:opening-arrival", "到达日期不在回合日程：%s" % block_date)
		if int(block.get("turn", 0)) != (turn_dates as Array).find(block_date) + 1:
			return Result.failure("link:opening-arrival", "到达回合与日期不一致：%s" % block_date)
		arrivals.append(block)
		if not arrivals_by_date.has(block_date):
			arrivals_by_date[block_date] = []
		arrivals_by_date[block_date].append(block)

	return Result.success({
		"meta": data.meta.duplicate(true),
		"setup": setup,
		"pieces": pieces,
		"unitDefinitions": pieces,
		"initialHexControl": control,
		"turnDates": (turn_dates as Array).duplicate(),
		"arrivals": arrivals,
		"arrivalsByDate": arrivals_by_date,
		"objectives": _duplicate_value(data.get("objectives", {})),
		"transfers": _duplicate_value(data.get("transfers", [])),
		"weather": _duplicate_value(data.get("weather", {})),
	})


## 附加初设字段只做带来源作品组的格号投影，保留原始引用名与历史格式。
static func _resolve_hexes(value: Variant, board: Dictionary, group_hint: String) -> Dictionary:
	if value is Array:
		var out: Array = []
		for item: Variant in value:
			var item_result := _resolve_hexes(item, board, group_hint)
			if not item_result.ok:
				return item_result
			out.append(item_result.value)
		return Result.success(out)
	if not value is Dictionary:
		return Result.success(value)
	var source: Dictionary = value
	var group := group_hint
	var raw_group := str(source.get("source_db", ""))
	if WORK.has(raw_group):
		group = raw_group
	var out := {}
	for key: Variant in source:
		var raw: Variant = source[key]
		if key == "at" and raw is Dictionary and (raw as Dictionary).has("map") \
				and (raw as Dictionary).has("col") and (raw as Dictionary).has("row") and WORK.has(group):
			var at: Dictionary = raw
			var printed := "%s%d.%d" % [str(at.map).to_upper(), int(at.col), int(at.row)]
			var world := Map.to_world(board, str(WORK[group]), printed)
			if world.is_empty() or board.hexes.get(world, {}).get("on_map", true) != true:
				return Result.failure("link:opening-hex", "合并初设格不在封版地图：%s %s" % [WORK[group], printed])
			out[key] = at.duplicate(true)
			out["worldHex"] = world
			out["atPrinted"] = printed
		elif key == "hex" and raw is String and not str(raw).is_empty() and WORK.has(group):
			var printed_hex := str(raw)
			var world := Map.to_world(board, str(WORK[group]), printed_hex)
			if world.is_empty() or board.hexes.get(world, {}).get("on_map", true) != true:
				return Result.failure("link:opening-hex", "合并初设格不在封版地图：%s %s" % [WORK[group], printed_hex])
			out[key] = printed_hex
			out["worldHex"] = world
			out["printedHex"] = printed_hex.strip_edges().to_upper()
		else:
			var nested := _resolve_hexes(raw, board, group)
			if not nested.ok:
				return nested
			out[key] = nested.value
	return Result.success(out)


static func _duplicate_value(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is Array:
		return (value as Array).duplicate(true)
	return value


static func _resolve(value: Variant, names: Dictionary, unique: Dictionary, board: Dictionary,
		group_hint: String) -> Dictionary:
	if value is Array:
		var out: Array = []
		for item: Variant in value:
			var item_result := _resolve(item, names, unique, board, group_hint)
			if not item_result.ok:
				return item_result
			out.append(item_result.value)
		return Result.success(out)
	if not value is Dictionary:
		return Result.success(value)
	var source: Dictionary = value
	var group := group_hint
	var raw_group := str(source.get("source_db", ""))
	if WORK.has(raw_group):
		group = raw_group
	var out := {}
	for key: Variant in source:
		var raw: Variant = source[key]
		if key == "ref":
			out[key] = raw
			if raw != null and not str(raw).is_empty():
				var ref_name := str(raw)
				var unit_id := ""
				if not group.is_empty() and names.has(group + "|" + ref_name):
					unit_id = str(names[group + "|" + ref_name])
				elif unique.has(ref_name):
					unit_id = str(unique[ref_name])
				if unit_id.is_empty():
					return Result.failure("link:opening-ref", "找不到合并初设引用定义：%s（组 %s）" % [ref_name, group])
				out["unitId"] = unit_id
		elif key == "at" and raw is Dictionary and (raw as Dictionary).has("map") \
				and (raw as Dictionary).has("col") and (raw as Dictionary).has("row"):
			if not WORK.has(group):
				return Result.failure("link:opening-group", "位置条目缺少来源作品组")
			var at: Dictionary = raw
			var printed := "%s%d.%d" % [str(at.map).to_upper(), int(at.col), int(at.row)]
			var world := Map.to_world(board, str(WORK[group]), printed)
			if world.is_empty() or board.hexes.get(world, {}).get("on_map", true) != true:
				return Result.failure("link:opening-hex", "合并初设格不在封版地图：%s %s" % [WORK[group], printed])
			out[key] = at.duplicate(true)
			out["worldHex"] = world
			out["atPrinted"] = printed
		elif key == "hex" and raw is String and not str(raw).is_empty():
			if not WORK.has(group):
				return Result.failure("link:opening-group", "格号条目缺少来源作品组")
			var printed_hex := str(raw)
			var world := Map.to_world(board, str(WORK[group]), printed_hex)
			if world.is_empty() or board.hexes.get(world, {}).get("on_map", true) != true:
				return Result.failure("link:opening-hex", "合并初设格不在封版地图：%s %s" % [WORK[group], printed_hex])
			out[key] = printed_hex
			out["worldHex"] = world
			out["printedHex"] = printed_hex.strip_edges().to_upper()
		else:
			var nested := _resolve(raw, names, unique, board, group)
			if not nested.ok:
				return nested
			out[key] = nested.value
	return Result.success(out)