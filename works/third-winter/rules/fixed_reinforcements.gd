extends RefCounted

## OCS 13.6：按回合和阵营领取增援，在数据包指定的固定入场格落子。

const Result := preload("res://scripts/core/result.gd")
const Supply := preload("res://works/third-winter/rules/campaign_supply.gd")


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


## 增援只带 definition/side；战斗资格和可用印刷数值从编目读入。
static func _counter(side: String, hex: String, definition: String, template: Dictionary) -> Dictionary:
	var kind := str(template.get("kind", "land"))
	var move_stats: Variant = template.get("moveProfile")
	var move_profile: Dictionary = move_stats if move_stats is Dictionary else {}
	var combat_stats: Variant = template.get("combatStats")
	var combat: Dictionary = combat_stats if combat_stats is Dictionary else {}
	var attack: Variant = combat.get("attack")
	var has_attack := attack is int or attack is float
	var land_combat: bool = kind == "land" and template.get("category") != "transport"
	var unit := {
		"definition": definition, "side": side, "kind": kind, "hex": hex,
		"combat": land_combat or kind == "hq",
		"attackCapable": land_combat and has_attack and combat.get("defensiveOnly") != true,
		"mobility": str(move_profile.get("mobility", "leg")),
		"allowance": move_profile.get("allowance", 0),
		"printedRe": float(template.get("re", 1.0)), "currentRe": float(template.get("re", 1.0)),
		"stepsLost": 0, "strength": attack if has_attack else 0, "mode": "combat",
		"antiTank": int(template.get("antiTank", 0)), "combatClass": str(template.get("combatClass", "")),
		"fueled": false,
	}
	if template.get("abilities") is Array:
		unit["abilities"] = (template.abilities as Array).duplicate()
	if template.get("hqKind") != null:
		unit["hqKind"] = str(template.hqKind)
	var rating: Variant = template.get("actionRating", combat.get("artRange"))
	if rating is int or rating is float:
		unit["actionRating"] = int(rating)
	return unit


## 按印刷配额发放增援补给。指定任选 HQ 的一方在增援窗口选定位置。
static func supply_choices(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var quota: Array = data.get("setup", {}).get("fixedSupply", {}).get(side, {}).get("chooseHqTokens", [])
	var turn_index := int(state.get("turn", 1)) - 1
	if turn_index < 0 or turn_index >= quota.size() or state.get("window", {}).get("supplyPlaced") == true:
		return {}
	var choices := {}
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if unit.get("side") != side or unit.get("kind") != "hq" or str(unit.get("hex", "")) == "":
			continue
		choices[id] = {"hex": str(unit.hex), "tokens": int(quota[turn_index])}
	return choices


static func place_supply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if cursor.get("phase") != "reinforcement" or cursor.get("phasing") != actor \
			or state.get("window", {}).get("stage") != "opening":
		return Result.failure("reinforcement_phase", "只能在本方增援阶段接收固定补给")
	var choices := supply_choices(state, data, actor)
	var chosen: Dictionary = choices.get(str(action.get("unitId", "")), {})
	if chosen.is_empty():
		return Result.failure("arrival_supply_hq", "请选择本回合可接收补给的本方 HQ")
	Supply.credit_dump(state, actor, str(chosen.hex), int(chosen.tokens))
	state.window["supplyPlaced"] = true
	return Result.success(state)


static func settle_hq_supply(state: Dictionary, data: Dictionary, actor: String) -> void:
	var rule: Dictionary = data.get("setup", {}).get("fixedSupply", {}).get(actor, {})
	var hq_kinds: Array = rule.get("hqKinds", [])
	var definitions: Array = rule.get("hqDefinitions", [])
	for unit: Dictionary in state.get("opening", {}).get("units", {}).values():
		var hex := str(unit.get("hex", ""))
		if unit.get("side") == actor and unit.get("kind") == "hq" and hex != "" \
				and (unit.get("hqKind") in hq_kinds or unit.get("definition") in definitions):
			Supply.credit_dump(state, actor, hex, int(rule.get("tokensPerHq", 0)))


static func entry_hex(data: Dictionary) -> String:
	var hex: Variant = data.get("view", {}).get("reinforcement", {}).get("entryHex")
	return hex if hex is String else ""
