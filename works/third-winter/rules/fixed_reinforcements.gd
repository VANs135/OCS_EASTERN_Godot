extends RefCounted

## OCS 13.6：按回合和阵营领取增援，在数据包指定的固定入场格落子。

const Result := preload("res://scripts/core/result.gd")


## 本回合尚未落位的增援条目。
static func pending_arrivals(state: Dictionary, data: Dictionary, side: String) -> Array:
	var schedule: Dictionary = data.get("view", {}).get("reinforcement", {}).get("schedule", {})
	var turn_entries: Variant = schedule.get(str(int(state.get("turn", 1))), {})
	if not turn_entries is Dictionary:
		return []
	var entries: Variant = (turn_entries as Dictionary).get(side, [])
	if not entries is Array:
		return []
	var placed: Array = state.get("window", {}).get("placed", [])
	var pending := []
	for entry: Variant in entries:
		if entry is Dictionary and not placed.has(str((entry as Dictionary).get("id", ""))):
			pending.append(entry)
	return pending


static func place(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("reinforcement_phase", "只能在本方增援阶段落位")
	var window: Dictionary = state.get("window", {})
	if str(window.get("stage", "")) != "opening":
		return Result.failure("reinforcement_closed", "增援阶段已经结束")
	var arrival_id := str(action.get("arrivalId", ""))
	var entry := {}
	for candidate: Variant in pending_arrivals(state, data, actor):
		if str((candidate as Dictionary).get("id", "")) == arrival_id:
			entry = candidate
			break
	if entry.is_empty():
		return Result.failure("unknown_arrival", "这条增援令不属于当前回合或已经落位")
	var hex := str(action.get("hex", ""))
	var arrival_hex := entry_hex(data)
	if arrival_hex == "":
		return Result.failure("arrival_destination", "数据包未配置增援入场格")
	if hex != arrival_hex:
		return Result.failure("arrival_destination", "该增援只能在 %s 入场" % arrival_hex)
	if not (data.get("hexIds", []) as Array).has(hex):
		return Result.failure("arrival_destination", "入场格不在可玩区域")
	var definition := str(entry.get("definition", ""))
	var templates: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var template: Variant = templates.get(definition)
	if not template is Dictionary:
		return Result.failure("unknown_arrival", "缺少增援算子档案：%s" % definition)
	for unit: Dictionary in state.get("units", {}).values():
		if unit.get("combat") == true and str(unit.get("hex", "")) == hex \
				and str(unit.get("side", "")) != actor:
			return Result.failure("arrival_destination", "入场格有敌方战斗算子")
	var unit := _counter(actor, hex, definition, template)
	state["units"][arrival_id] = unit
	window["placed"] = (window.get("placed", []) as Array).duplicate()
	window.placed.append(arrival_id)
	state["window"] = window
	return Result.success(state)


## 增援只带 definition/side；印刷值从 definition 可导出字段装配，AR 未导出时登记缺项。
static func _counter(side: String, hex: String, definition: String, template: Dictionary) -> Dictionary:
	var kind := str(template.get("kind", "land"))
	var move_stats: Variant = template.get("moveProfile")
	var move_profile: Dictionary = move_stats if move_stats is Dictionary else {}
	var combat_stats: Variant = template.get("combatStats")
	var combat: Dictionary = combat_stats if combat_stats is Dictionary else {}
	var unit := {
		"definition": definition, "side": side, "kind": kind, "hex": hex,
		"combat": kind in ["land", "hq"],
		"mobility": str(move_profile.get("mobility", "leg")),
		"allowance": move_profile.get("allowance", 0),
		"printedRe": int(template.get("re", 1)), "currentRe": int(template.get("re", 1)),
		"stepsLost": 0, "strength": combat.get("attack", 0), "mode": "combat",
		"antiTank": int(template.get("antiTank", 0)), "combatClass": str(template.get("combatClass", "")),
		"fueled": false,
	}
	if template.get("abilities") is Array:
		unit["abilities"] = (template.abilities as Array).duplicate()
	if template.get("hqKind") != null:
		unit["hqKind"] = str(template.hqKind)
	if template.has("actionRating"):
		unit["actionRating"] = int(template.actionRating)
	return unit


static func entry_hex(data: Dictionary) -> String:
	var hex: Variant = data.get("view", {}).get("reinforcement", {}).get("entryHex")
	return hex if hex is String else ""
