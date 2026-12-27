extends RefCounted

## 克里米亚定稿库的只读入口。数值分库按 ID 与母库对齐，剧本按印刷名称关联。
const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")
const Manifest := preload("res://scripts/rules/series/contracts/manifest.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
const ROOT := "res://works/crimea/"
const SIDES := ["axis", "soviet"]
## 印刷盒名与剧本数据里的异体写法（Romania / Constantza / Constanta）统一归一为三个盒 id。
const BOX_IDS := {"Novorossiysk Box": "novorossiysk", "Odessa Holding Box": "odessa",
	"Odessa Box": "odessa", "Constanta Box": "constanta", "Constanta": "constanta",
	"Constantza": "constanta", "Romania": "constanta"}


static func load_catalog() -> Dictionary:
	var database := JsonFile.read(ROOT + "data/source/units.json")
	if not database.ok:
		return database
	var registry := JsonFile.read(ROOT + "scenarios/registry.json")
	if not registry.ok:
		return registry
	var data: Variant = database.value.document
	var list: Variant = registry.value.document
	if not data is Dictionary or not data.get("pieces") is Array \
			or not list is Dictionary or list.get("schema") != "crimea-scenario-registry-v1" \
			or list.get("workId") != "crimea" or not list.get("scenarios") is Array:
		return Result.failure("crimea:database-format", "单位或剧本登记格式错误")
	var units := {}
	var units_by_name := {}
	for row: Dictionary in data.pieces:
		var id := str(row.get("id", ""))
		var name := str(row.get("name", ""))
		var profile: Variant = row.get("profile")
		if id.is_empty() or name.is_empty() or units.has(id) or units_by_name.has(name) \
				or not profile is Dictionary or profile.get("id") != id or profile.get("name") != name:
			return Result.failure("crimea:unit-definition", "单位母库与数值分库未对齐：%s" % id)
		units[id] = row
		units_by_name[name] = id
	var scenarios := {}
	for row: Dictionary in list.scenarios:
		var id := str(row.get("scenarioId", ""))
		if id.is_empty() or id.contains("/") or id.contains("\\") or scenarios.has(id):
			return Result.failure("crimea:scenario-registry", "剧本 ID 无效或重复：%s" % id)
		scenarios[id] = row
	var board := MapData.load_map()
	if not board.ok:
		return board
	return Result.success({"units": units, "unitIdsByName": units_by_name,
		"formations": data.formations, "unique": data.unique, "unitManifest": data.manifest,
		"scenarios": scenarios, "map": board.value})


static func scenario_data(catalog: Dictionary, scenario_id: String) -> Dictionary:
	if not catalog.scenarios.has(scenario_id):
		return Result.failure("crimea:unknown-scenario", "未登记剧本 %s" % scenario_id)
	var folder := ROOT + "scenarios/" + scenario_id + "/"
	var manifest := JsonFile.read(folder + "scenario.json")
	if not manifest.ok:
		return manifest
	var declared: Dictionary = manifest.value.document
	var checked := Manifest.validate_scenario(declared, "crimea")
	if not checked.ok:
		return checked
	var path := folder + "data.json"
	var loaded := JsonFile.read(path)
	if not loaded.ok:
		return loaded
	var data: Variant = loaded.value.document
	if not data is Dictionary or checked.value.scenarioId != scenario_id \
			or checked.value.data.fingerprint != "sha256:" + FileAccess.get_file_as_string(path).replace("\r\n", "\n").sha256_text():
		return Result.failure("crimea:scenario-fingerprint", "剧本与数据指纹不符：%s" % scenario_id)
	var setup := data.setup.duplicate(true) as Dictionary
	for field: String in ["units", "markers", "air", "dead_pile", "random_draws"]:
		var rows := _resolve_rows(catalog, setup[field], field)
		if not rows.ok:
			return rows
		setup[field] = rows.value
	var pools: Dictionary = setup.pools
	for field: String in ["alert", "markers"]:
		if not pools.has(field):
			continue
		var rows := _resolve_rows(catalog, pools[field], field)
		if not rows.ok:
			return rows
		pools[field] = rows.value
	var breakdown: Dictionary = pools.get("breakdown", {})
	for side: String in SIDES:
		if not breakdown.has(side):
			continue
		var rows := _resolve_rows(catalog, breakdown[side], "breakdown")
		if not rows.ok:
			return rows
		breakdown[side] = rows.value
	var dated := _resolve_blocks(catalog, data.arrivals)
	var conditional := _resolve_blocks(catalog, data.conditional)
	var optional := _resolve_blocks(catalog, data.optional)
	for result: Dictionary in [dated, conditional, optional]:
		if not result.ok:
			return result
	var by_date := {}
	for block: Dictionary in dated.value:
		var date: String = block.date
		if not by_date.has(date):
			by_date[date] = []
		by_date[date].append(block)
	return Result.success(data.merged({"manifest": declared, "setup": setup,
		"linkedOnly": catalog.scenarios[scenario_id].linkedOnly, "arrivals": dated.value,
		"arrivalsByDate": by_date, "optional": optional.value, "conditional": conditional.value}, true))


## 撤编与到达同属印刷日程。条件段、可选套件由各自的剧本规则选择。
static func arrivals_for(scenario: Dictionary, date: String, side: String) -> Array:
	if side not in SIDES:
		return []
	var rows: Array = scenario.arrivalsByDate.get(date, [])
	return rows.filter(func(block: Dictionary) -> bool: return block.side == side).duplicate(true)


static func _resolve_blocks(catalog: Dictionary, blocks: Array) -> Dictionary:
	var resolved := []
	for source: Dictionary in blocks:
		var rows := _resolve_rows(catalog, source.get("entries", []), "arrivals")
		if not rows.ok:
			return rows
		var block := source.duplicate(true)
		block["entries"] = rows.value
		resolved.append(block)
	return Result.success(resolved)


static func _resolve_rows(catalog: Dictionary, rows: Array, field: String) -> Dictionary:
	var resolved := []
	for source: Dictionary in rows:
		var row := source.duplicate(true)
		if row.has("ref"):
			var id: String = catalog.unitIdsByName.get(row.ref, "")
			if id.is_empty():
				return Result.failure("crimea:unknown-counter", "%s 中有未知算子 %s" % [field, row.ref])
			row["unitId"] = id
		if row.has("qty"):
			var qty := str(row.qty)
			if not qty.is_valid_int() or int(qty) < 1:
				return Result.failure("crimea:arrival-quantity", "无效到达数量：%s" % qty)
			row["quantity"] = int(qty)
		if row.has("at") or row.has("entry"):
			var placement := _placement(catalog.map, row)
			if not placement.ok:
				return placement
			row["location"] = placement.value
		resolved.append(row)
	return Result.success(resolved)


static func _placement(map: Dictionary, row: Dictionary) -> Dictionary:
	var at: Variant = row.get("at")
	if at is Dictionary:
		if at.has("box"):
			var box: String = BOX_IDS.get(at.box, "")
			if box.is_empty():
				return Result.failure("crimea:off-map-box", "未登记的地图外盒 %s" % at.box)
			return Result.success({"kind": "box", "id": box})
		if at.get("any", false):
			return Result.success({"kind": "choice"})
		var printed: Dictionary = row.within.center if row.has("within") else at
		if printed.map != "F":
			return Result.failure("crimea:setup-map", "独立剧本使用了 Map F 以外的格号")
		var key := "%d.%02d" % [printed.col, printed.row]
		if row.has("within"):
			if not MapData.hex_at(map, key).get("on_map", false):
				return Result.failure("crimea:setup-anchor", "范围部署锚点不在图上：%s" % key)
			return Result.success({"kind": "within", "anchor": key, "radius": row.within.radius})
		return _fixed_hex(map, key)
	var entry: Variant = row.get("entry")
	if entry == null or entry == "":
		return Result.success({"kind": "unspecified"})
	if entry == "any_airbase":
		return Result.success({"kind": "airbase-choice"})
	return _fixed_hex(map, str(entry))


static func _fixed_hex(map: Dictionary, printed: String) -> Dictionary:
	var key := MapData.normalize_hex(printed)
	if not MapData.hex_at(map, key).get("on_map", false):
		return Result.failure("crimea:setup-hex", "部署或到达格不在 Map F：%s" % printed)
	return Result.success({"kind": "hex", "hex": key})
