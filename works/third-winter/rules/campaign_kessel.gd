extends RefCounted

## TTW 专规 2.3a — Kessel HQ（Ge HQ 1 Pz Kessel）。
##
## 原文要点：
## - 在轴心增援阶段放置或移走，不限位置；放置时须与本方任一战斗单位同格（被围/EZOC 内亦可）；
## - 被战斗摧毁或主动移走后，3 回合后返还（放在回合记录轨对应格）；
## - 战斗面防御 2、移动面 1，不能当工兵，Flak DRM 0；
## - 仅 Alert 补员可放在 Kessel HQ 所在格；
## - 补给范围与免费行军（2.3a-A/B）分别在 campaign_supply 与移动模块处理。
##
## 本模块只做放置/移走/返还计时，状态取战役层 `state.opening.units`。

const Result := preload("res://scripts/core/result.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")

const KIND := "kessel"
const RETURN_TURNS := 3
const TYPE_PLACE := "place-campaign-kessel-hq"
const TYPE_REMOVE := "remove-campaign-kessel-hq"


static func _units(state: Dictionary) -> Dictionary:
	var opening: Variant = state.get("opening")
	if opening is Dictionary:
		var nested: Variant = (opening as Dictionary).get("units")
		if nested is Dictionary:
			return nested
	var top: Variant = state.get("units")
	return top if top is Dictionary else {}


static func _definitions(data: Dictionary) -> Dictionary:
	var value: Variant = data.get("view", {}).get("catalog", {}).get("definitions", {})
	return value if value is Dictionary else {}


## 认 Kessel HQ：unit 自带 hqKind/abilities/headquarters.kessel，或目录定义标注。
static func is_kessel_unit(unit: Dictionary, data: Dictionary = {}) -> bool:
	if unit.is_empty():
		return false
	if str(unit.get("hqKind", "")) == KIND:
		return true
	var headquarters: Variant = unit.get("headquarters")
	if headquarters is Dictionary and (headquarters as Dictionary).get("kessel") == true:
		return true
	var abilities: Variant = unit.get("abilities", [])
	if abilities is Array and (abilities as Array).has("kessel_supply"):
		return true
	if not data.is_empty():
		var definition: Variant = _definitions(data).get(str(unit.get("definition", "")))
		if definition is Dictionary:
			if str((definition as Dictionary).get("hqKind", "")) == KIND:
				return true
			var defined_abilities: Variant = (definition as Dictionary).get("abilities", [])
			if defined_abilities is Array and (defined_abilities as Array).has("kessel_supply"):
				return true
	return false


static func on_board(state: Dictionary, unit: Dictionary) -> bool:
	return str(unit.get("hex", "")) != "" and not bool(unit.get("deadPile", false))


static func window_error(state: Dictionary, actor: String) -> String:
	var cursor: Dictionary = state.get("cursor", {})
	if actor != "axis" or str(cursor.get("phase", "")) != "reinforcement" \
			or str(cursor.get("phasing", "")) != "axis":
		return "kessel_phase"
	return ""


static func _has_axis_combat(state: Dictionary, side: String, hex: String) -> bool:
	if hex == "" or hex.begins_with("off:"):
		return false
	var units := _units(state)
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != side or unit.get("combat") != true \
				or bool(unit.get("deadPile", false)):
			continue
		if str(unit.get("hex", "")) == hex:
			return true
	return false


## 当前可操作的 Kessel HQ 列表；ready = 不在盘面且已到返还回合。
static func slots(state: Dictionary, data: Dictionary) -> Array:
	var result := []
	var units := _units(state)
	var definitions := _definitions(data)
	var returns: Dictionary = state.get("kesselReturns", {}) if state.get("kesselReturns") is Dictionary else {}
	var turn := int(state.get("turn", 1))
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != "axis" or not is_kessel_unit(unit, data):
			continue
		var definition := str(unit.get("definition", ""))
		var on := on_board(state, unit)
		var available_turn := int(returns.get(definition, 1))
		var name := str((definitions.get(definition, {}) as Dictionary).get("name", raw_id))
		result.append({
			"unitId": str(raw_id), "definition": definition, "name": name,
			"onBoard": on, "availableTurn": available_turn,
			"ready": not on and turn >= available_turn,
		})
	return result


static func _slot_by_definition(state: Dictionary, data: Dictionary, definition: String) -> Dictionary:
	for entry: Dictionary in slots(state, data):
		if str(entry.get("definition", "")) == definition:
			return entry
	return {}


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var kind := str(action.get("type", ""))
	if kind not in [TYPE_PLACE, TYPE_REMOVE]:
		return Result.failure("kessel_action", "无法识别的 Kessel HQ 操作")
	var window := window_error(state, actor)
	if window != "":
		return Result.failure(window, "Kessel HQ 只能在轴心增援阶段放置或移走")
	var unit_id := str(action.get("unitId", ""))
	var units := _units(state)
	if unit_id == "":
		var definition := str(action.get("definition", ""))
		if definition != "":
			var slot := _slot_by_definition(state, data, definition)
			unit_id = str(slot.get("unitId", ""))
	if unit_id == "" and kind == TYPE_PLACE:
		var open_slots := []
		for entry: Dictionary in slots(state, data):
			if bool(entry.get("ready", false)):
				open_slots.append(entry)
		if open_slots.size() == 1:
			unit_id = str(open_slots[0].get("unitId", ""))
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor or not is_kessel_unit(unit, data):
		return Result.failure("kessel_unit", "请选择本方的 Kessel HQ")
	var definition := str(unit.get("definition", ""))
	var turn := int(state.get("turn", 1))
	if kind == TYPE_REMOVE:
		if not on_board(state, unit):
			return Result.failure("kessel_remove", "该 Kessel HQ 不在盘面")
		var next: Dictionary = state.duplicate(true)
		var target: Dictionary = _units(next)[unit_id]
		target["hex"] = ""
		target["outOfSupply"] = false
		var returns: Dictionary = (next.get("kesselReturns", {}) as Dictionary).duplicate(true)
		returns[definition] = turn + RETURN_TURNS
		next["kesselReturns"] = returns
		return Result.success(next)
	if on_board(state, unit):
		return Result.failure("kessel_place", "该 Kessel HQ 已经在盘面")
	var ready_turn := int((state.get("kesselReturns", {}) as Dictionary).get(definition, 1))
	if turn < ready_turn:
		return Result.failure("kessel_return_wait", "Kessel HQ 要到第 %d 回合才能返还" % ready_turn)
	var hex := str(action.get("hex", ""))
	if not _has_axis_combat(state, actor, hex):
		return Result.failure("kessel_target", "Kessel HQ 须放置在本方战斗单位所在格")
	var placed: Dictionary = state.duplicate(true)
	var target_unit: Dictionary = _units(placed)[unit_id]
	target_unit["hex"] = hex
	target_unit.erase("deadPile")
	target_unit["currentRe"] = int(target_unit.get("printedRe", 1))
	target_unit["stepsLost"] = 0
	target_unit["outOfSupply"] = false
	target_unit["disorganized"] = false
	target_unit["fueled"] = false
	target_unit["mode"] = "combat"
	target_unit.erase("internalStocks")
	target_unit.erase("reserve")
	target_unit.erase("rvgkBox")
	var remaining: Dictionary = (placed.get("kesselReturns", {}) as Dictionary).duplicate(true)
	remaining.erase(definition)
	placed["kesselReturns"] = remaining
	return Result.success(placed)


# ---------- TTW 2.3a-B：Kessel HQ 免费行军 ----------

## 盘面上的轴心 Kessel HQ（含格号；离场/被毁的不算）。
static func on_board_hqs(state: Dictionary, data: Dictionary) -> Array:
	var result := []
	var units := _units(state)
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != "axis" or not is_kessel_unit(unit, data) \
				or not on_board(state, unit):
			continue
		result.append({"unitId": str(raw_id), "hex": str(unit.get("hex", ""))})
	return result


## 格距按地图邻接 BFS，最多走两格。
static func within_two(graph: Dictionary, start: String, target: String) -> bool:
	if start == "" or target == "" or target.begins_with("off:"):
		return false
	if start == target:
		return true
	var neighbors: Dictionary = graph.get("neighbors", {})
	var visited := {start: true}
	var frontier: Array = [start]
	for _depth in 2:
		var next: Array = []
		for raw: Variant in frontier:
			for edge: Variant in neighbors.get(str(raw), []):
				var hex := str(edge)
				if visited.has(hex):
					continue
				if hex == target:
					return true
				visited[hex] = true
				next.append(hex)
		frontier = next
	return false


## 能覆盖整条路径（每个进入格都在 HQ 两格内）的 Kessel HQ。
static func hqs_for_path(state: Dictionary, data: Dictionary, path: Array) -> Array:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var result := []
	for hq: Dictionary in on_board_hqs(state, data):
		var hex := str(hq.get("hex", ""))
		var covered := true
		for raw: Variant in path:
			if not within_two(graph, hex, str(raw)):
				covered = false
				break
		if covered:
			result.append(str(hq.get("unitId", "")))
	return result


## 地图 x 坐标向东递增；缺坐标时退回印刷列号。
static func east_x(data: Dictionary, hex: String) -> float:
	var table: Variant = data.get("view", {}).get("hexLayout", {}).get("hexes", {})
	if table is Dictionary and (table as Dictionary).has(hex):
		var point: Variant = (table as Dictionary)[hex]
		if point is Array and (point as Array).size() >= 1:
			return float((point as Array)[0])
	return float(HexGrid.column(hex))


static func further_east(data: Dictionary, from_hex: String, to_hex: String) -> bool:
	return east_x(data, to_hex) > east_x(data, from_hex) + 0.01


static func chain_hq_error(state: Dictionary, unit_id: String, hq_id: String) -> String:
	var used_value: Variant = state.get("kesselFreeUse")
	if not used_value is Dictionary:
		return ""
	var used: Dictionary = used_value
	var entry: Variant = used.get(unit_id)
	if not entry is Dictionary:
		return ""
	var record: Dictionary = entry
	if int(record.get("turn", -1)) != int(state.get("turn", 1)):
		return ""
	var prior := str(record.get("hq", ""))
	if prior != "" and prior != hq_id:
		return "kessel_free_daisy"
	return ""


static func record_free_move(state: Dictionary, unit_ids: Array, hq_id: String) -> void:
	var turn := int(state.get("turn", 1))
	var used_value: Variant = state.get("kesselFreeUse")
	var used: Dictionary = (used_value as Dictionary).duplicate(true) if used_value is Dictionary else {}
	for raw: Variant in unit_ids:
		used[str(raw)] = {"turn": turn, "hq": hq_id}
	state["kesselFreeUse"] = used