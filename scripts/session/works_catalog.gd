extends RefCounted

## 作品与剧本目录：菜单、开局请求和会话装配共用的唯一选择来源。
## 目录的显示与入口配置覆盖各作 scenarios/registry.json 中的全部剧本。
## 本服务只做读取和一致性校验，不判断规则是否可实现。

const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")

const CATALOG_PATH := "res://data/catalog/works.json"
const STATUSES := ["playable", "trial", "locked"]
const MODES := ["solo", "pvp", "pvp-multi", "pve", "pve-online"]
const ENTRIES := ["native", "bridge-default", "scene"]

static var _cache: Dictionary = {}


## 返回 {works: [...], scenarios: [扁平条目]}；works 保留目录顺序，scenarios 按作品与编号排序。
static func entries() -> Dictionary:
	if not _cache.is_empty():
		return Result.success(_cache)
	var loaded := JsonFile.read(CATALOG_PATH)
	if not loaded.ok:
		return loaded
	var document: Variant = loaded.value.document
	if not document is Dictionary:
		return Result.failure("catalog:shape", "作品目录须为对象")
	var works_raw: Variant = document.get("works")
	if not works_raw is Array or (works_raw as Array).is_empty():
		return Result.failure("catalog:works", "作品目录没有登记任何作品")
	var works: Array = []
	var flat: Array = []
	var seen_works := {}
	var seen_scenarios := {}
	for work_value: Variant in works_raw:
		var checked := _work(work_value, seen_works, seen_scenarios)
		if not checked.ok:
			return checked
		works.append(checked.value.work)
		flat.append_array(checked.value.scenarios)
	if flat.is_empty():
		return Result.failure("catalog:scenarios", "作品目录没有登记任何剧本")
	_cache = {"works": works, "scenarios": flat}
	return Result.success(_cache)


static func scenario(scenario_id: String) -> Dictionary:
	var catalog := entries()
	if not catalog.ok:
		return {}
	for entry: Dictionary in catalog.value.scenarios:
		if str(entry.get("scenarioId", "")) == scenario_id:
			return entry
	return {}


## 联动存档按外层 mapId/openingId 反查目录剧本：菜单读档页把联动档挂回对应开局入口。
static func scenario_for_linked(map_id: String, opening_id: String) -> Dictionary:
	if map_id.is_empty() or opening_id.is_empty():
		return {}
	var catalog := entries()
	if not catalog.ok:
		return {}
	for entry: Dictionary in catalog.value.scenarios:
		if str(entry.get("mapId", "")) == map_id and str(entry.get("openingId", "")) == opening_id:
			return entry
	return {}


static func _work(raw: Variant, seen_works: Dictionary, seen_scenarios: Dictionary) -> Dictionary:
	if not raw is Dictionary:
		return Result.failure("catalog:work", "作品条目须为对象")
	var work: Dictionary = raw
	var work_id := str(work.get("workId", ""))
	if work_id.is_empty() or seen_works.has(work_id):
		return Result.failure("catalog:work", "作品键为空或重复：%s" % work_id)
	seen_works[work_id] = true
	for field: String in ["title", "subtitle", "registry"]:
		if str(work.get(field, "")).is_empty():
			return Result.failure("catalog:work", "作品 %s 缺少 %s" % [work_id, field])
	var registry := _registry(str(work.registry), work_id)
	if not registry.ok:
		return registry
	var scenes: Variant = work.get("scenarios")
	if not scenes is Array or (scenes as Array).is_empty():
		return Result.failure("catalog:scenarios", "作品 %s 没有登记剧本" % work_id)
	var rows: Array = []
	for row_value: Variant in scenes:
		var checked := _scenario(row_value, work, registry.value, seen_scenarios, len(rows))
		if not checked.ok:
			return checked
		rows.append(checked.value)
	if rows.size() != registry.value.size():
		return Result.failure("catalog:scenarios", "作品 %s 的目录漏列了已登记剧本" % work_id)
	return Result.success({"work": work, "scenarios": rows})


static func _scenario(raw: Variant, work: Dictionary, registry: Dictionary, seen: Dictionary, index: int) -> Dictionary:
	if not raw is Dictionary:
		return Result.failure("catalog:scenario", "剧本条目须为对象")
	var row: Dictionary = raw
	var scenario_id := str(row.get("scenarioId", ""))
	var work_id := str(work.workId)
	if scenario_id.is_empty() or seen.has(scenario_id):
		return Result.failure("catalog:scenario", "剧本键为空或重复：%s" % scenario_id)
	if not registry.has(scenario_id):
		return Result.failure("catalog:scenario", "%s 的剧本 %s 未在作品登记中声明" % [work_id, scenario_id])
	seen[scenario_id] = true
	var reg_row: Dictionary = registry.get(scenario_id, {})
	for field: String in ["title", "date", "turns", "maps", "kind", "status"]:
		if str(row.get(field, "")).is_empty():
			return Result.failure("catalog:scenario", "剧本 %s 缺少 %s" % [scenario_id, field])
	var status := str(row.status)
	if not STATUSES.has(status):
		return Result.failure("catalog:scenario", "剧本 %s 的状态 %s 不在目录口径内" % [scenario_id, status])
	var modes: Variant = row.get("modes", [])
	if not modes is Array or (modes as Array).is_empty():
		return Result.failure("catalog:scenario", "剧本 %s 没有可用模式" % scenario_id)
	for mode: Variant in modes:
		if not MODES.has(str(mode)):
			return Result.failure("catalog:scenario", "剧本 %s 的模式 %s 不在目录口径内" % [scenario_id, str(mode)])
	var data_pack := str(row.get("dataPack", ""))
	if not data_pack.is_empty() and not data_pack.begins_with("res://"):
		data_pack = "res://" + data_pack
	var scene := str(row.get("scene", ""))
	var entry := str(row.get("entry", "native"))
	var save := str(row.get("save", ""))
	if status != "locked" and data_pack.is_empty() and scene.is_empty() and entry != "bridge-default":
		return Result.failure("catalog:scenario", "剧本 %s 声明可进入，但没有数据包或对局场景" % scenario_id)
	if not entry in ENTRIES:
		return Result.failure("catalog:scenario", "剧本 %s 的入口类型 %s 不在目录口径内" % [scenario_id, entry])
	if not data_pack.is_empty() and not FileAccess.file_exists(data_pack):
		return Result.failure("catalog:scenario", "剧本 %s 的数据包不存在：%s" % [scenario_id, data_pack])
	if not scene.is_empty():
		if not scene.begins_with("res://") or not ResourceLoader.exists(scene):
			return Result.failure("catalog:scenario", "剧本 %s 的对局场景不存在：%s" % [scenario_id, scene])
	if not save.is_empty() and not save.begins_with("user://"):
		return Result.failure("catalog:scenario", "剧本 %s 的存档名须在 user:// 下" % scenario_id)
	return Result.success({
		"workId": work_id, "workTitle": str(work.title), "workSubtitle": str(work.subtitle),
		"scenarioId": scenario_id, "number": int(row.get("number", index + 1)),
		"title": str(row.title), "titleEn": str(row.get("titleEn", "")),
		"date": str(row.date), "turns": str(row.turns), "maps": str(row.maps), "kind": str(row.kind),
		"status": status, "modes": (modes as Array).duplicate(),
		"dataPack": data_pack, "scene": scene, "save": save, "entry": entry, "note": str(row.get("note", "")),
		"mapId": str(reg_row.get("mapId", "")), "openingId": str(reg_row.get("openingId", "")),
	})


static func _registry(path: String, work_id: String) -> Dictionary:
	var loaded := JsonFile.read(path)
	if not loaded.ok:
		return Result.failure("catalog:registry", "作品 %s 的登记表读不到：%s" % [work_id, path])
	var document: Variant = loaded.value.document
	if not document is Dictionary:
		return Result.failure("catalog:registry", "作品 %s 的登记表须为对象" % work_id)
	if str(document.get("workId", "")) != work_id:
		return Result.failure("catalog:registry", "作品 %s 的登记表 workId 不一致" % work_id)
	var rows: Variant = document.get("scenarios")
	if not rows is Array:
		return Result.failure("catalog:registry", "作品 %s 的登记表没有剧本数组" % work_id)
	var rows_by_id := {}
	for row: Variant in rows:
		if row is Dictionary and not str((row as Dictionary).get("scenarioId", "")).is_empty():
			rows_by_id[str((row as Dictionary).scenarioId)] = (row as Dictionary).duplicate(true)
	return Result.success(rows_by_id)
