extends RefCounted

## TTW 初设信息里的自由落位项（SP / 运输点 / 高射炮营 / Level-1 Hedgehog 等）：
## 数据包 `opening.setupChoices` 给出候选格与份数，`state.setupChoicePlaced` 记已落位记录；
## 每次只落一份，落位直接写入 opening 的 units / dumps / hedgehogs 与状态补给账本，与盘面同源。

const Result := preload("res://scripts/core/result.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")

const TYPE := "place-campaign-setup-choice"
const SIDES := ["axis", "soviet"]


static func choices(state: Dictionary) -> Array:
	var value: Variant = state.get("setupChoices")
	return (value as Array) if value is Array else []


static func choices_for(state: Dictionary, side: String) -> Array:
	var result := []
	for raw: Variant in choices(state):
		if raw is Dictionary and str((raw as Dictionary).get("side", "")) == side:
			result.append(raw)
	return result


static func _choice(state: Dictionary, choice_id: String) -> Dictionary:
	for raw: Variant in choices(state):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == choice_id:
			return raw
	return {}


static func placed(state: Dictionary) -> Array:
	var value: Variant = state.get("setupChoicePlaced")
	return (value as Array) if value is Array else []


static func placed_for(state: Dictionary, choice_id: String) -> Array:
	return placed(state).filter(func(raw: Variant) -> bool:
		return raw is Dictionary and str((raw as Dictionary).get("choiceId", "")) == choice_id)


static func remaining(state: Dictionary, choice: Dictionary) -> int:
	var total := int(choice.get("count", 0))
	var used := placed_for(state, str(choice.get("id", ""))).size()
	return maxi(0, total - used)


## 候选格：数据包给的静态候选，再按已落位的同格占位项（Hedgehog 每格一枚）动态剔除。
static func candidates(state: Dictionary, choice: Dictionary) -> Array:
	var raw_value: Variant = choice.get("candidates", [])
	var result := []
	if not raw_value is Array:
		return result
	var hedgehog_hexes := {}
	if str(choice.get("kind", "")) == "hedgehog":
		var side := str(choice.get("side", ""))
		for raw: Variant in (state.get("opening", {}).get("hedgehogs", []) as Array):
			if raw is Dictionary and str((raw as Dictionary).get("side", "")) == side:
				hedgehog_hexes[str((raw as Dictionary).get("hex", ""))] = true
	for raw_hex: Variant in raw_value:
		var hex := HexGrid.hex_id(str(raw_hex))
		if hex == "":
			continue
		if bool(choice.get("uniqueHex", false)) and hedgehog_hexes.has(hex):
			continue
		if not (hex in result):
			result.append(hex)
	return result


static func placement_error(state: Dictionary, actor: String, choice_id: String, raw_hex: String, _data: Dictionary = {}) -> String:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "setup":
		return "setup_choice_closed"
	var choice := _choice(state, choice_id)
	if choice.is_empty():
		return "setup_choice_missing"
	var side := str(choice.get("side", ""))
	if side != actor or not (side in SIDES):
		return "setup_choice_side"
	var done_value: Variant = state.get("setup", {}).get("done", {})
	var done: Dictionary = done_value if done_value is Dictionary else {}
	if bool(done.get(side, false)):
		return "setup_choice_closed"
	if remaining(state, choice) <= 0:
		return "setup_choice_exhausted"
	var hex := HexGrid.hex_id(raw_hex)
	if hex == "" or not (hex in candidates(state, choice)):
		return "setup_choice_hex"
	return ""


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var choice_id := str(action.get("choiceId", ""))
	var hex := HexGrid.hex_id(str(action.get("hex", "")))
	var error := placement_error(state, actor, choice_id, hex, data)
	if error != "":
		return Result.failure(error, _error_text(error))
	var choice := _choice(state, choice_id)
	var next: Dictionary = state.duplicate(true)
	var kind := str(choice.get("kind", ""))
	var side := str(choice.get("side", ""))
	var record := {"choiceId": choice_id, "hex": hex}
	match kind:
		"supply":
			var tokens := int(choice.get("tokensPerPlacement", 4))
			record["tokens"] = tokens
			record["dumpKey"] = _add_supply(next, side, hex, tokens)
		"hedgehog":
			var level := int(choice.get("level", 1))
			record["level"] = level
			_add_hedgehog(next, side, hex, level)
		"transport":
			record["unitId"] = _add_transport(next, side, hex, str(choice.get("definition", "")), data, choice_id)
		"unit":
			record["unitId"] = _add_unit(next, side, hex, str(choice.get("definition", "")), data, choice_id)
		_:
			return Result.failure("setup_choice_kind", "无法识别的初设项目")
	var ledger: Array = placed(next).duplicate(true)
	ledger.append(record)
	next["setupChoicePlaced"] = ledger
	return Result.success(next)


static func _error_text(code: String) -> String:
	match code:
		"setup_choice_closed": return "初设已经结束"
		"setup_choice_missing": return "无法识别该初设项目"
		"setup_choice_side": return "这不是本方的初设项目"
		"setup_choice_exhausted": return "该初设项目已放置完毕"
		"setup_choice_hex": return "该格不能放置此初设项目"
	return "无法放置该初设项目"


static func _add_supply(state: Dictionary, side: String, hex: String, tokens: int) -> String:
	var opening: Dictionary = state.opening
	var dumps: Dictionary = opening.get("dumps", {})
	var key := ""
	for raw_key: Variant in dumps:
		var dump: Variant = dumps[raw_key]
		if dump is Dictionary and str((dump as Dictionary).get("side", "")) == side \
				and str((dump as Dictionary).get("hex", "")) == hex \
				and str((dump as Dictionary).get("location", "")) != "off-map":
			key = str(raw_key)
			break
	if key == "":
		key = "setup-supply:%s:%s" % [side, hex]
		dumps[key] = {"side": side, "tokens": 0, "location": "on-map", "hex": hex}
	(dumps[key] as Dictionary)["tokens"] = int((dumps[key] as Dictionary).get("tokens", 0)) + tokens
	opening["dumps"] = dumps
	var supply_dumps: Dictionary = state.get("supplyDumps", {})
	if not supply_dumps is Dictionary:
		supply_dumps = {"axis": {}, "soviet": {}}
	var side_map: Dictionary = (supply_dumps as Dictionary).get(side, {})
	side_map[hex] = int(side_map.get(hex, 0)) + tokens
	(supply_dumps as Dictionary)[side] = side_map
	state["supplyDumps"] = supply_dumps
	return key


static func _add_hedgehog(state: Dictionary, side: String, hex: String, level: int) -> void:
	var opening: Dictionary = state.opening
	var list: Array = (opening.get("hedgehogs", []) as Array).duplicate(true)
	for raw: Variant in list:
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex \
				and str((raw as Dictionary).get("side", "")) == side:
			(raw as Dictionary)["level"] = int((raw as Dictionary).get("level", 0)) + level
			opening["hedgehogs"] = list
			return
	list.append({"hex": hex, "side": side, "level": level})
	opening["hedgehogs"] = list


static func _add_transport(state: Dictionary, side: String, hex: String, definition_id: String, data: Dictionary, choice_id: String) -> String:
	var opening: Dictionary = state.opening
	var units: Dictionary = opening.get("units", {})
	var definition: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {}).get(definition_id, {})
	var index := placed_for(state, choice_id).size() + 1
	var unit_id := "setup-choice:%s:%d" % [choice_id, index]
	while units.has(unit_id):
		index += 1
		unit_id = "setup-choice:%s:%d" % [choice_id, index]
	var move_profile: Dictionary = definition.get("moveProfile", {})
	units[unit_id] = {
		"side": side, "definition": definition_id, "hex": hex,
		"kind": "transport", "combat": false, "attackCapable": false, "mode": "move",
		"allowance": int(move_profile.get("allowance", 0)),
		"mobility": UnitModel.normalize_mobility(str(move_profile.get("mobility", "leg"))),
		"printedRe": 0, "currentRe": 0, "printedSteps": 0, "stepsLost": 0,
		"actionRating": 0, "strength": 0, "combatClass": "other", "antiTank": 0,
		"abilities": (definition.get("abilities", []) as Array).duplicate(),
		"transportCargoTokens": 0,
	}
	opening["units"] = units
	return unit_id


static func _add_unit(state: Dictionary, side: String, hex: String, definition_id: String, data: Dictionary, choice_id: String) -> String:
	var opening: Dictionary = state.opening
	var units: Dictionary = opening.get("units", {})
	var definition: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {}).get(definition_id, {})
	var index := placed_for(state, choice_id).size() + 1
	var unit_id := "setup-choice:%s:%d" % [choice_id, index]
	while units.has(unit_id):
		index += 1
		unit_id = "setup-choice:%s:%d" % [choice_id, index]
	var stats: Dictionary = definition.get("combatStats", {})
	var move_profile: Dictionary = definition.get("moveProfile", {})
	var printed_re := int(definition.get("re", 0))
	var steps_lost := 0
	var attack := int(stats.get("attack", 0))
	var attack_capable: bool = stats.has("attack") and attack > 0 \
		and stats.get("defensiveOnly", false) != true and str(definition.get("category", "")) != "artillery"
	units[unit_id] = {
		"side": side, "combat": true,
		"allowance": int(move_profile.get("allowance", 0)),
		"mobility": UnitModel.normalize_mobility(str(move_profile.get("mobility", "leg"))),
		"definition": definition_id, "hex": hex,
		"printedRe": printed_re,
		"actionRating": int(stats.get("artRange", 0)),
		"attackCapable": attack_capable,
		"strength": attack,
		"combatClass": str(definition.get("combatClass", "other")),
		"antiTank": int(definition.get("antiTank", 0)),
		"abilities": (definition.get("abilities", []) as Array).duplicate(),
		"printedSteps": maxi(1, printed_re),
		"currentRe": maxi(0, printed_re - steps_lost),
		"stepsLost": steps_lost, "fueled": false, "kind": "land",
	}
	opening["units"] = units
	return unit_id