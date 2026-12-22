extends RefCounted

## 条款：无（L1 通规上下文支撑）。
## 把作品运行时注入的扁平状态整理成通规动作规划器读取的只读上下文；
## 不识别任何作品名，也不写对局状态。

const TableLoader := preload("res://scripts/rules/series/table_loader.gd")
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
	var units: Dictionary = work.get("units", {}) if work.get("units") is Dictionary else {}
	for raw_id: Variant in units.keys():
		var row: Variant = units[raw_id]
		if row is Dictionary:
			units[raw_id] = normalize_unit.call(str(raw_id), row)
	work["units"] = units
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
	return {"face": str(unit.get("mode", "combat")), "marker": marker,
		"released": bool(unit.get("released", false))}