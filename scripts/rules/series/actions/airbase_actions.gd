extends RefCounted

## §15.2–§15.4 通规动作规划器：空军基地修建 / 降低。
## 只读 context.state，不改任何状态；返回摘要 + patch。

const Result := preload("res://scripts/core/result.gd")
const AirfieldWork := preload("res://scripts/rules/series/airfield_work.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")


static func base_at(state: Dictionary, hex: String) -> Dictionary:
	var bases: Variant = state.get("airBases", [])
	if bases is Array:
		for raw: Variant in bases:
			if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex:
				return raw
	return {}


static func engineer_near(context: Dictionary, hex: String, side: String) -> Dictionary:
	if not Support.area_has(context, hex):
		return {}
	var state := Support.state_of(context)
	var best: Dictionary = {}
	var best_distance := 99
	var units: Dictionary = state.get("units", {})
	for id: Variant in units:
		var raw: Variant = units[id]
		if not (raw is Dictionary):
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "" \
				or not unit.get("combat", false):
			continue
		var abilities: Variant = unit.get("ability", [])
		if not (abilities is Array and (abilities as Array).has("engineer")):
			continue
		if unit.get("disorganized", false) or str(unit.get("mode", "")) != "combat":
			continue
		var distance := Support.distance_between(context, str(unit.hex), hex)
		if distance <= 2 and distance < best_distance:
			best = unit
			best_distance = distance
	return best


static func options(context: Dictionary, hex: String, side: String) -> Array:
	var state := Support.state_of(context)
	if not Support.movement_window(context, side) or not Support.area_has(context, hex):
		return []
	var engineer := engineer_near(context, hex, side)
	if engineer.is_empty() or float((state.get("spent", {}) as Dictionary).get(
			str(engineer.get("id", "")), 0.0)) > 0.0:
		return []
	var enemy_in_hex := false
	for raw: Variant in Support.units_at(state, hex):
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != side and unit.get("combat", false):
			enemy_in_hex = true
			break
	var current := base_at(state, hex)
	var ledger: Variant = state.get("airBaseLedger", {})
	var changed := ledger is Dictionary and int((ledger as Dictionary).get(
		"%d|%s" % [int(state.get("turn", 0)), hex], 0)) > 0
	var local_re := 0.0
	for raw: Variant in Support.units_at(state, hex):
		var unit: Dictionary = raw
		if str(unit.get("side", "")) == side and unit.get("combat", false):
			local_re += float(unit.get("printedRe", 1.0))
	var out: Array = []
	for operation: String in ["build", "reduce"]:
		var facts := {"operation": operation, "on_map": true, "enemy_in_hex": enemy_in_hex,
			"current": null if current.is_empty() else current, "side": side,
			"changed_this_turn": changed, "engineer_within2": true, "local_re": local_re}
		if AirfieldWork.work_refusal(facts) == "":
			out.append(operation)
	return out


static func plan_work(context: Dictionary, hex: String, operation: String) -> Dictionary:
	var state := Support.state_of(context)
	var side := str(context.get("actor", ""))
	if not Support.movement_window(context, side):
		return Result.failure("action:airbase-phase", "空军基地施工只能在本方移动阶段")
	if not options(context, hex, side).has(operation):
		return Result.failure("action:airbase-refused",
			"当前无法在该格%s" % ("修建空军基地" if operation == "build" else "降低空军基地"))
	var engineer := engineer_near(context, hex, side)
	var current := base_at(state, hex)
	var level := int(current.get("level", 0))
	var cost := int(AirfieldWork.token_cost(operation, null if current.is_empty() else current))
	var patch := Support.base_patch()
	if cost > 0:
		var dump_id := ""
		var dump_row: Dictionary = {}
		for entry: Variant in Support.dump_entries_at(state, str(engineer.get("hex", "")), side):
			var row: Dictionary = entry
			var candidate: Dictionary = row.dump
			if int(candidate.get("tokens", 0)) >= cost:
				dump_id = str(row.id)
				dump_row = candidate.duplicate(true)
				break
		if dump_row.is_empty():
			return Result.failure("action:airbase-dump", "工兵同格补给站不足 %dT" % cost)
		dump_row["tokens"] = int(dump_row.get("tokens", 0)) - cost
		(patch.dumpUpserts as Dictionary)[dump_id] = dump_row
	var next := int(AirfieldWork.next_level(operation, level))
	var bases: Array = (state.get("airBases", []) as Array).duplicate(true)
	var updated_existing := false
	for raw: Variant in bases:
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex:
			(raw as Dictionary)["level"] = next
			updated_existing = true
			break
	if not updated_existing:
		bases.append({"side": side, "kind": "hex", "hex": hex, "level": next, "strip": false})
	(patch.stateSets as Dictionary)["airBases"] = bases
	var spent: Dictionary = (state.get("spent", {}) as Dictionary).duplicate(true)
	spent[str(engineer.id)] = float(engineer.get("allowance", 0.0))
	(patch.stateSets as Dictionary)["spent"] = spent
	var ledger: Dictionary = (state.get("airBaseLedger", {}) as Dictionary).duplicate(true)
	var ledger_key := "%d|%s" % [int(state.get("turn", 0)), hex]
	ledger[ledger_key] = int(ledger.get(ledger_key, 0)) + 1
	(patch.stateSets as Dictionary)["airBaseLedger"] = ledger
	(patch.logs as Array).append("%s %s 空军基地 → %d 级（%dT）" % [
		hex, "修建" if operation == "build" else "降低", next, cost])
	return Result.success({"hex": hex, "operation": operation, "level": next, "cost": cost,
		"engineerId": str(engineer.id), "patch": patch})