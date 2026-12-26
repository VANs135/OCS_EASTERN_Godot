extends RefCounted

## 条款：无（L1 通规上下文支撑）。
## 把作品运行时注入的扁平状态整理成通规动作规划器读取的只读上下文；
## 不识别任何作品名，也不写对局状态。

const TableLoader := preload("res://scripts/rules/series/table_loader.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const SERIES_TABLE_DIR_REL := "scripts/rules/series/data/tables"


static func series_table_dir() -> String:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	return (base + "/" + SERIES_TABLE_DIR_REL).simplify_path()


## 复制状态并归一单位；phaseStartOrigins 缺省时按当前格补齐，供 §8.1 同堆突袭判据使用。
static func combat_state(state: Dictionary, normalize_unit: Callable) -> Dictionary:
	var work: Dictionary = state.duplicate(true)
	var origins: Dictionary = work.get("phaseStartOrigins", {}) if work.get("phaseStartOrigins") is Dictionary else {}
	if origins.is_empty():
		for raw_id: Variant in work.get("units", {}):
			var unit: Variant = work.units[raw_id]
			if unit is Dictionary and str((unit as Dictionary).get("hex", "")) != "":
				origins[str(raw_id)] = str((unit as Dictionary).get("hex", ""))
	work["phaseStartOrigins"] = origins
	if not work.get("pending") is Dictionary:
		work["pending"] = {}
	if not work.get("spent") is Dictionary:
		work["spent"] = {}
	if not work.get("attacked") is Dictionary:
		work["attacked"] = {}
	if not work.get("dumps") is Dictionary:
		work["dumps"] = {}
	var cursor: Dictionary = work.get("cursor", {}) if work.get("cursor") is Dictionary else {}
	if cursor.has("phase"):
		work["phase"] = str(cursor.get("phase", ""))
	elif not work.has("phase"):
		work["phase"] = ""
	if cursor.has("phasing"):
		work["phasing"] = str(cursor.get("phasing", ""))
	elif not work.has("phasing"):
		work["phasing"] = ""
	var units: Dictionary = work.get("units", {}) if work.get("units") is Dictionary else {}
	for raw_id: Variant in units.keys():
		var row: Variant = units[raw_id]
		if row is Dictionary:
			units[raw_id] = normalize_unit.call(str(raw_id), row)
	## 空军算子按通规统一放进 units（kind=aircraft），供整备/空投/铁路等通规规划器共用。
	var aircraft: Dictionary = work.get("aircraft", {}) if work.get("aircraft") is Dictionary else {}
	for raw_id: Variant in aircraft.keys():
		var piece: Variant = aircraft[raw_id]
		if piece is Dictionary:
			var plane: Dictionary = normalize_unit.call(str(raw_id), piece)
			plane["kind"] = "aircraft"
			plane["combat"] = false
			plane["hex"] = str(plane.get("hex", plane.get("base", "")))
			units[str(raw_id)] = plane
	var off_map: Variant = work.get("airOffMap", [])
	if off_map is Array:
		for piece: Variant in off_map:
			if not (piece is Dictionary):
				continue
			var plane_id := str((piece as Dictionary).get("id", ""))
			if plane_id == "":
				continue
			var plane: Dictionary = normalize_unit.call(plane_id, piece)
			plane["kind"] = "aircraft"
			plane["combat"] = false
			plane["hex"] = ""
			if not units.has(plane_id):
				units[plane_id] = plane
	elif off_map is Dictionary:
		for raw_id: Variant in off_map.keys():
			var piece: Variant = off_map[raw_id]
			if piece is Dictionary:
				var plane: Dictionary = normalize_unit.call(str(raw_id), piece)
				plane["kind"] = "aircraft"
				plane["combat"] = false
				plane["hex"] = ""
				if not units.has(str(raw_id)):
					units[str(raw_id)] = plane
	work["units"] = units
	## 开局印值基地转为通规 airBases 表（每格一条），已有运行期基地优先。
	if not (work.get("airBases") is Array) or (work.get("airBases", []) as Array).is_empty():
		var bases: Array = []
		var opening: Variant = work.get("openingAirbases", {})
		if opening is Dictionary:
			for raw_hex: Variant in (opening as Dictionary).keys():
				var row: Variant = (opening as Dictionary)[raw_hex]
				if row is Dictionary:
					bases.append({"hex": str(raw_hex), "side": str((row as Dictionary).get("side", "")),
						"level": maxi(1, int((row as Dictionary).get("level", 1))),
						"airstrip": bool((row as Dictionary).get("airstrip", false))})
		work["airBases"] = bases
	if not (work.get("refittedBases") is Dictionary):
		work["refittedBases"] = {}
	if not (work.get("airBaseLedger") is Dictionary):
		work["airBaseLedger"] = {}
	if not (work.get("hedgehogs") is Dictionary):
		work["hedgehogs"] = {}
	if not (work.get("hedgehogLedger") is Dictionary):
		work["hedgehogLedger"] = {}
	if not (work.get("dumpBlowAttempts") is Dictionary):
		work["dumpBlowAttempts"] = {}
	return work


## 共享通规表（§10.0 轰炸表 / §10.0c 设施表）；补齐代码侧读取的 cost 字段。
static func shared_barrage_table(id: String) -> Dictionary:
	var table_id := id
	if table_id == "facility" or table_id == "barrage-vs-facility":
		var loaded := TableLoader.load_table("facility", [series_table_dir()], "OCS v4.3 §10.0c")
		if loaded.get("ok", false):
			return _cost_alias(loaded.value.value)
		return {}
	if table_id == "barrage":
		var loaded2 := TableLoader.load_table("barrage", [series_table_dir()], "OCS v4.3 §10.0")
		if loaded2.get("ok", false):
			return _cost_alias(loaded2.value.value)
	return {}


static func _cost_alias(table: Dictionary) -> Dictionary:
	var result: Dictionary = table.duplicate(true)
	if not result.has("cost") and result.get("costs") is Array:
		result["cost"] = result["costs"]
	if not result.has("grid") and result.get("matrix") is Array:
		result["grid"] = result["matrix"]
	return result


## 作品侧通用板面：cells 已带 terrainsPresent，供 §9.4b/§10.0 读取。
static func build_board(area: Array, cells: Dictionary, neighbors: Dictionary,
		features: Dictionary, edge_of: Callable, cost: Callable, distance: Callable,
		is_source: Callable) -> Dictionary:
	return {"area": area, "cells": cells, "neighbors": neighbors, "features": features,
		"edgeOf": edge_of, "cost": cost, "distance": distance, "isSource": is_source}


## 单位当前模式状态（§3.2/§9.4a）：无专用标记时按盘面字段折算。
static func mode_state(unit: Dictionary) -> Dictionary:
	var marker: Variant = null
	if unit.get("disorganized", false):
		marker = "dg"
	elif unit.get("exploit", false):
		marker = "exploit"
	elif unit.get("reserve", false):
		marker = "reserve"
	elif Modes.is_strategic(unit):
		marker = "strat"
	return {"face": str(unit.get("mode", "combat")), "marker": marker,
		"released": bool(unit.get("released", false))}