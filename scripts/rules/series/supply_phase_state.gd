extends RefCounted

## 条款：§12.0 补给阶段。
## 通规补给阶段状态桥：把 L1 `SupplyActions` 接到扁平作品状态。
## 作品只经 options 提供网络、付款来源、单位归一化与定义；本文件不认作品名、不判专规。
## 文件放在通规运行层而非 actions/ 规划器目录：规划器只产 patch，这里负责把 patch 落盘。

const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Turn := preload("res://scripts/rules/series/turn_machine.gd")
const Result := preload("res://scripts/core/result.gd")
const SupplyActions := preload("res://scripts/rules/series/actions/supply_actions.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")

const PHASE_KEYS := ["supplyDecisions", "supplyFedUnits", "supplyFedReBySource",
	"supplyRecoveryDone", "supplyRecovery", "forageUnits", "foragedHqs", "pending"]


static func open(state: Dictionary, side: String, options: Dictionary) -> Dictionary:
	if not _valid(state, side):
		return _refuse(options, "supply-phase", "当前不在本方补给阶段")
	if state.has("supplyDeadPile"):
		state["deadPile"] = _dead_pile_with_legacy(state)
		state.erase("supplyDeadPile")
	state["supplyPhase"] = {}
	var ctx := context(state, side, options)
	var planned := SupplyActions.plan_open(ctx)
	if not planned.ok:
		return planned
	_apply(state, ctx, planned.value.patch, options)
	_refresh(state, side, options)
	return Result.success(state)


static func choose(state: Dictionary, side: String, hex: String, source: String, options: Dictionary) -> Dictionary:
	if not _valid(state, side):
		return _refuse(options, "supply-phase", "当前不在本方补给阶段")
	var ctx := context(state, side, options)
	var planned := SupplyActions.plan_choose(ctx, hex, source)
	if not planned.ok:
		return planned
	_apply(state, ctx, planned.value.patch, options)
	_refresh(state, side, options)
	return Result.success(state)


static func assign(state: Dictionary, side: String, losses: Dictionary, options: Dictionary) -> Dictionary:
	if not _valid(state, side):
		return _refuse(options, "supply-phase", "当前不在本方补给阶段")
	var ctx := context(state, side, options)
	var planned := SupplyActions.plan_assign(ctx, losses)
	if not planned.ok:
		return planned
	_apply(state, ctx, planned.value.patch, options)
	_refresh(state, side, options)
	return Result.success(state)


static func recover(state: Dictionary, side: String, options: Dictionary) -> Dictionary:
	if not _valid(state, side):
		return _refuse(options, "supply-phase", "当前不在本方补给阶段")
	var ctx := context(state, side, options)
	var planned := SupplyActions.plan_recovery(ctx)
	if not planned.ok:
		return planned
	_apply(state, ctx, planned.value.patch, options)
	_refresh(state, side, options)
	return Result.success(state)


static func forage(state: Dictionary, side: String, hq_id: String, options: Dictionary) -> Dictionary:
	if not _valid(state, side):
		return _refuse(options, "supply-phase", "当前不在本方补给阶段")
	var ctx := context(state, side, options)
	var planned := SupplyActions.plan_forage(ctx, hq_id)
	if not planned.ok:
		return planned
	_apply(state, ctx, planned.value.patch, options)
	_refresh(state, side, options)
	return Result.success(state)


static func finish(state: Dictionary, side: String, options: Dictionary,
		skip_reaction := false, skip_phases: Array = []) -> Dictionary:
	if not _valid(state, side):
		return _refuse(options, "supply-phase", "当前不在本方补给阶段")
	var ctx := context(state, side, options)
	var planned := SupplyActions.plan_close(ctx)
	if not planned.ok:
		return planned
	_apply(state, ctx, planned.value.patch, options)
	var next: Dictionary
	if not skip_phases.is_empty():
		next = Turn.advance_skipping(state.cursor, side, false, skip_phases)
	else:
		next = Turn.advance(state.cursor, side, false, false, skip_reaction)
	if not next.ok:
		return next
	state.cursor = next.value.cursor
	state.cursor["turn"] = state.turn
	state.erase("supplySummary")
	Fuel.clear_expired_phase_fuel(state)
	return Result.success(state)


static func context(state: Dictionary, side: String, options: Dictionary) -> Dictionary:
	var working := _working_copy(state, options)
	return {
		"state": working,
		"actor": side,
		"scenarioId": str(state.get("scenarioId", "")),
		"phase": Phase.SUPPLY,
		"turn": int(state.get("turn", 1)),
		"definitions": options.get("definitions", {}),
		"errorNamespace": str(options.get("errorNamespace", "series")),
		"networkFor": options.get("networkFor", Callable()),
		"paymentSources": options.get("paymentSources", Callable()),
		"unitStats": options.get("unitStats", Callable()),
	}


## 供共享 UI 读取的只读摘要；状态形状和可关闭条件由 L1 负责计算。
static func _refresh(state: Dictionary, side: String, options: Dictionary) -> void:
	var ctx := context(state, side, options)
	var working: Dictionary = ctx["state"]
	var pending := _pending_summary(working)
	var groups: Array = []
	if pending.is_empty():
		for raw_row: Variant in SupplyActions.groups(ctx):
			if raw_row is Dictionary and (raw_row as Dictionary).has("unitIds"):
				groups.append(raw_row)
	var counts := {"inSupply": 0, "canEat": 0, "outOfSupply": 0}
	for raw_row: Variant in SupplyActions.assess(ctx):
		if not raw_row is Dictionary:
			continue
		match str((raw_row as Dictionary).get("status", "")):
			"inSupply":
				counts["inSupply"] = int(counts["inSupply"]) + 1
			"canEatOffTheMap":
				counts["canEat"] = int(counts["canEat"]) + 1
			_:
				counts["outOfSupply"] = int(counts["outOfSupply"]) + 1
	var recovery: Array = []
	if not bool(working.get("supplyRecoveryDone", false)):
		for raw_duty: Variant in SupplyActions.recovery_duties(ctx):
			if not raw_duty is Dictionary:
				continue
			var duty: Dictionary = raw_duty
			recovery.append({"unitId": str(duty.get("unitId", "")),
				"name": str(duty.get("name", duty.get("unitId", ""))),
				"hex": str(duty.get("hex", "")), "level": str(duty.get("level", "")),
				"fullCost": int(duty.get("fullCost", 0))})
	var forage: Array = SupplyActions.forage_options(ctx)
	state["supplySummary"] = {
		"groups": groups,
		"assess": counts,
		"recovery": recovery,
		"pending": pending,
		"forage": forage,
		"canClose": pending.is_empty() and groups.is_empty() and recovery.is_empty(),
	}


static func _pending_summary(working: Dictionary) -> Dictionary:
	var pending: Variant = working.get("pending", {})
	if not pending is Dictionary or (pending as Dictionary).is_empty():
		return {}
	var row: Dictionary = pending
	if str(row.get("kind", "")) != "attrition":
		return {}
	var units: Dictionary = working.get("units", {})
	var unit_rows: Array = []
	for raw_id: Variant in row.get("units", []):
		var id := str(raw_id)
		var piece: Dictionary = units.get(id, {}) if units.get(id) is Dictionary else {}
		if piece.is_empty():
			continue
		unit_rows.append({"id": id, "name": _unit_name(piece), "steps": int(piece.get("steps", 0))})
	return {"hex": str(row.get("hex", "")), "losses": int(row.get("losses", 0)),
		"dice": row.get("dice", []), "units": unit_rows}


static func _working_copy(state: Dictionary, options: Dictionary) -> Dictionary:
	var normalize: Variant = options.get("normalizeUnit", null)
	var units := {}
	var source_units: Variant = state.get("units", {})
	if source_units is Dictionary:
		for raw_id: Variant in source_units:
			if not (source_units as Dictionary)[raw_id] is Dictionary:
				continue
			var id := str(raw_id)
			var piece: Dictionary = ((source_units as Dictionary)[raw_id] as Dictionary).duplicate(true)
			if not piece.has("id"):
				piece["id"] = id
			if normalize is Callable and (normalize as Callable).is_valid():
				var normalized: Variant = (normalize as Callable).call(id, piece)
				if normalized is Dictionary:
					piece = normalized
			units[id] = piece
	var dumps := {}
	var source_dumps: Variant = state.get("dumps", {})
	if source_dumps is Dictionary:
		for raw_id: Variant in source_dumps:
			if not (source_dumps as Dictionary)[raw_id] is Dictionary:
				continue
			var dump: Dictionary = ((source_dumps as Dictionary)[raw_id] as Dictionary).duplicate(true)
			dump["id"] = str(raw_id)
			dumps[str(raw_id)] = dump
	var working := {
		"phase": Phase.SUPPLY,
		"turn": int(state.get("turn", 1)),
		"units": units,
		"dumps": dumps,
		"rng": _duplicate_value(state.get("rng", {})),
		"deadPile": _dead_pile_with_legacy(state),
		"supplyCaches": _duplicate_value(state.get("supplyCaches", {})),
		"supplyDecisions": {},
		"supplyFedUnits": {},
		"supplyFedReBySource": {},
		"supplyRecoveryDone": false,
		"supplyRecovery": {},
		"forageUnits": {},
		"foragedHqs": {},
		"pending": {},
	}
	var overlay: Variant = state.get("supplyPhase", {})
	if overlay is Dictionary:
		for key: String in PHASE_KEYS:
			if (overlay as Dictionary).has(key):
				working[key] = _duplicate_value((overlay as Dictionary)[key])
	return working


static func _apply(state: Dictionary, ctx: Dictionary, patch: Dictionary, options: Dictionary) -> void:
	var working: Dictionary = ctx["state"]
	var overlay: Dictionary = state.get("supplyPhase", {}) if state.get("supplyPhase") is Dictionary else {}
	var state_sets: Variant = patch.get("stateSets", {})
	if state_sets is Dictionary:
		for raw_key: Variant in state_sets:
			var key := str(raw_key)
			var value: Variant = (state_sets as Dictionary)[raw_key]
			_merge_state_set(state, overlay, key, _duplicate_value(value))
	var original_units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var upserts: Variant = patch.get("unitUpserts", {})
	if upserts is Dictionary:
		for raw_id: Variant in upserts:
			if not (upserts as Dictionary)[raw_id] is Dictionary:
				continue
			var id := str(raw_id)
			var clean: Dictionary = ((upserts as Dictionary)[raw_id] as Dictionary).duplicate(true)
			var original: Dictionary = original_units.get(id, {}) if original_units.get(id) is Dictionary else {}
			clean.erase("printedSteps")
			clean.erase("actionRating")
			if not original.has("printedRe"):
				clean.erase("printedRe")
			if not original.has("definitionId"):
				clean.erase("definitionId")
			if not original.has("name"):
				clean.erase("name")
			_store_unit(original_units, id, clean)
	var removes: Variant = patch.get("unitRemoves", [])
	if removes is Array:
		for raw_id: Variant in removes:
			original_units.erase(str(raw_id))
	var dump_upserts: Variant = patch.get("dumpUpserts", {})
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	if dump_upserts is Dictionary:
		for raw_id: Variant in dump_upserts:
			if not (dump_upserts as Dictionary)[raw_id] is Dictionary:
				continue
			var did := str(raw_id)
			var dump: Dictionary = ((dump_upserts as Dictionary)[raw_id] as Dictionary).duplicate(true)
			var old_dump: Dictionary = dumps.get(did, {}) if dumps.get(did) is Dictionary else {}
			if not old_dump.has("id"):
				dump.erase("id")
			dumps[did] = dump
	state["dumps"] = dumps
	state["supplyPhase"] = overlay
	var cache: Variant = options.get("cache", null)
	if cache is Dictionary:
		(cache as Dictionary).clear()
	# 同步工作副本仅用于保持调用方上下文一致。
	working["units"] = original_units


static func _merge_state_set(state: Dictionary, overlay: Dictionary, key: String, value: Variant) -> void:
	match key:
		"deadPile":
			state["deadPile"] = value
			state.erase("supplyDeadPile")
		"supplyCaches":
			state["supplyCaches"] = value
		"rng":
			state["rng"] = value
		_:
			overlay[key] = value


static func _store_unit(units: Dictionary, id: String, row: Dictionary) -> void:
	if units.has(id) and units[id] is Dictionary:
		var existing: Dictionary = units[id]
		existing.clear()
		existing.merge(row, true)
	else:
		units[id] = row


static func _unit_name(piece: Dictionary) -> String:
	var value := str(piece.get("name", ""))
	return value if not value.is_empty() else str(piece.get("id", ""))


static func _valid(state: Dictionary, side: String) -> bool:
	if str(state.get("kind", "")) != "playing" or side.is_empty():
		return false
	var cursor: Variant = state.get("cursor", {})
	if not cursor is Dictionary or str((cursor as Dictionary).get("phase", "")) != Phase.SUPPLY:
		return false
	return Turn.actor(state) == side


static func _refuse(options: Dictionary, key: String, message: String) -> Dictionary:
	return Result.failure("%s:%s" % [str(options.get("errorNamespace", "series")), key], message)


static func _duplicate_value(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is Array:
		return (value as Array).duplicate(true)
	return value


static func _duplicate_array(value: Variant) -> Array:
	return (value as Array).duplicate(true) if value is Array else []


## 通规补给断补消灭与战斗消灭共用同一死亡堆；兼容旧状态里遗留的 supplyDeadPile。
static func _dead_pile_with_legacy(state: Dictionary) -> Array:
	var pile: Array = _duplicate_array(state.get("deadPile", []))
	var legacy: Array = _duplicate_array(state.get("supplyDeadPile", []))
	if legacy.is_empty():
		return pile
	var seen := {}
	for entry: Variant in pile:
		if entry is Dictionary and (entry as Dictionary).has("id"):
			seen[str((entry as Dictionary)["id"])] = true
	for entry: Variant in legacy:
		var id := str((entry as Dictionary).get("id", "")) if entry is Dictionary else ""
		if not id.is_empty() and seen.has(id):
			continue
		pile.append(entry)
	return pile