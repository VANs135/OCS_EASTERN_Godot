extends RefCounted

## §13.2c / §13.2f 通规动作规划器：运输点数装载、卸载、合并、拆分。
## 只读 context.state，不改任何状态；返回 Result.value = 摘要 + patch，由作品运行时落盘。

const Result := preload("res://scripts/core/result.gd")
const TransportPoints := preload("res://scripts/rules/series/transport_points.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")


static func plan_load(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or not Support.is_cargo_carrier(context, unit):
		return Result.failure("action:transport-unit", "请选择运输算子")
	var side := str(unit.get("side", ""))
	if not Support.movement_window(context, side):
		return Result.failure("action:transport-phase", "只能在本方移动阶段装卸")
	var entries := Support.dump_entries_at(state, str(unit.get("hex", "")), side)
	if not TransportPoints.can_load_here(not entries.is_empty()):
		return Result.failure("action:transport-load-dump", "装载需与补给站同格")
	var capacity := Support.transport_capacity(unit)
	var room := capacity - int(unit.get("cargo", 0))
	if room <= 0:
		return Result.failure("action:transport-full", "运输点数已满载")
	var cost := int(TransportPoints.load_unload_mp_cost(int(unit.get("allowance", 0))))
	if Support.remaining_mp(state, unit) < float(cost):
		return Result.failure("action:transport-mp", "剩余移动力不足以装载")
	var patch := Support.base_patch()
	var loaded := 0
	for entry: Dictionary in entries:
		if loaded >= room:
			break
		var dump_id := str(entry.id)
		var row: Dictionary = (entry.dump as Dictionary).duplicate(true)
		var take := mini(room - loaded, int(row.get("tokens", 0)))
		row["tokens"] = int(row.get("tokens", 0)) - take
		loaded += take
		(patch.dumpUpserts as Dictionary)[dump_id] = row
	if loaded <= 0:
		return Result.failure("action:transport-load-empty", "同格补给站没有可装载的补给点")
	var updated := unit.duplicate(true)
	updated["cargo"] = int(unit.get("cargo", 0)) + loaded
	(patch.unitUpserts as Dictionary)[str(updated.id)] = updated
	var spent: Dictionary = (state.get("spent", {}) as Dictionary).duplicate(true)
	spent[str(unit.id)] = float(spent.get(str(unit.id), 0.0)) + float(cost)
	(patch.stateSets as Dictionary)["spent"] = spent
	(patch.logs as Array).append("%s 装载 %dT（%dMP）" % [str(unit.get("name", "")), loaded, cost])
	return Result.success({"unitId": str(unit.id), "loaded": loaded,
		"cargo": int(updated.cargo), "mp": cost, "patch": patch})


static func plan_unload(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or not Support.is_cargo_carrier(context, unit):
		return Result.failure("action:transport-unit", "请选择运输算子")
	var side := str(unit.get("side", ""))
	if not Support.movement_window(context, side):
		return Result.failure("action:transport-phase", "只能在本方移动阶段装卸")
	var cargo := int(unit.get("cargo", 0))
	if cargo <= 0:
		return Result.failure("action:transport-empty", "运输点数没有货载")
	var hex := str(unit.get("hex", ""))
	var friendly_combat := false
	for other: Variant in Support.units_at(state, hex):
		var row: Dictionary = other
		if str(row.get("side", "")) == side and row.get("attackCapable", false) and row.get("combat", false):
			friendly_combat = true
			break
	var has_airbase := false
	for base: Variant in state.get("airBases", []):
		if base is Dictionary and str((base as Dictionary).get("hex", "")) == hex \
				and str((base as Dictionary).get("side", "")) == side:
			has_airbase = true
			break
	var entries := Support.dump_entries_at(state, hex, side)
	if not TransportPoints.can_unload_here({"friendlyCombatUnit": friendly_combat, "airbase": has_airbase,
			"unloadedDump": not entries.is_empty(), "port": false}):
		return Result.failure("action:transport-unload-hex", "此格无友军战斗单位、空军基地或补给站可接收")
	var cost := int(TransportPoints.load_unload_mp_cost(int(unit.get("allowance", 0))))
	if Support.remaining_mp(state, unit) < float(cost):
		return Result.failure("action:transport-mp", "剩余移动力不足以卸载")
	var patch := Support.base_patch()
	var dump_id := ""
	var dump_row: Dictionary = {}
	if entries.is_empty():
		dump_id = "%s:hex:%s" % [side, hex]
		var suffix := 1
		var dumps: Dictionary = state.get("dumps", {})
		while dumps.has(dump_id):
			dump_id = "%s:hex:%s-%d" % [side, hex, suffix]
			suffix += 1
		dump_row = {"side": side, "location": "hex", "hex": hex, "tokens": 0}
	else:
		dump_id = str((entries[0] as Dictionary).id)
		dump_row = ((entries[0] as Dictionary).dump as Dictionary).duplicate(true)
	dump_row["tokens"] = int(dump_row.get("tokens", 0)) + cargo
	(patch.dumpUpserts as Dictionary)[dump_id] = dump_row
	var updated := unit.duplicate(true)
	updated["cargo"] = 0
	(patch.unitUpserts as Dictionary)[str(updated.id)] = updated
	var spent: Dictionary = (state.get("spent", {}) as Dictionary).duplicate(true)
	spent[str(unit.id)] = float(spent.get(str(unit.id), 0.0)) + float(cost)
	(patch.stateSets as Dictionary)["spent"] = spent
	(patch.logs as Array).append("%s 卸载 %dT（%dMP）" % [str(unit.get("name", "")), cargo, cost])
	return Result.success({"unitId": str(unit.id), "unloaded": cargo, "mp": cost, "patch": patch})


static func plan_merge(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or not Support.is_transport_point(context, unit):
		return Result.failure("action:transport-unit", "请选择运输点数算子")
	var side := str(unit.get("side", ""))
	if not Support.movement_window(context, side):
		return Result.failure("action:transport-phase", "只能在本方移动阶段合并")
	var left := _merge_facts(context, unit)
	var partner: Dictionary = {}
	for other: Variant in Support.units_at(state, str(unit.get("hex", ""))):
		var candidate: Dictionary = other
		if str(candidate.get("id", "")) == str(unit.id) or not Support.is_transport_point(context, candidate):
			continue
		if not TransportPoints.mergeable(left, _merge_facts(context, candidate)):
			continue
		var points := int(unit.get("transportPoints", 0)) + int(candidate.get("transportPoints", 0))
		if points > 5 or int(unit.get("cargo", 0)) + int(candidate.get("cargo", 0)) \
				> points * TransportPoints.DEFAULT_TOKENS_PER_POINT:
			continue
		partner = candidate
		break
	if partner.is_empty():
		return Result.failure("action:transport-merge-none", "无同格同型且合并后不超 5 点的运输点数")
	var points := int(unit.get("transportPoints", 0)) + int(partner.get("transportPoints", 0))
	var merged := unit.duplicate(true)
	merged["cargo"] = int(unit.get("cargo", 0)) + int(partner.get("cargo", 0))
	merged["transportPoints"] = points
	merged = Support.resize_transport_point(context, merged, points)
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[str(unit.id)] = merged
	(patch.unitRemoves as Array).append(str(partner.id))
	var spent: Dictionary = (state.get("spent", {}) as Dictionary).duplicate(true)
	spent[str(unit.id)] = maxf(float(spent.get(str(unit.id), 0.0)), float(spent.get(str(partner.id), 0.0)))
	spent.erase(str(partner.id))
	(patch.stateSets as Dictionary)["spent"] = spent
	(patch.logs as Array).append("%s 合并为 %d 点" % [str(unit.get("name", "")), points])
	return Result.success({"unitId": str(unit.id), "points": points,
		"cargo": int(merged.cargo), "patch": patch})


static func _merge_facts(context: Dictionary, unit: Dictionary) -> Dictionary:
	return {"side": str(unit.get("side", "")), "hex": str(unit.get("hex", "")),
		"mobility": str(unit.get("mobility", "")), "allowance": int(unit.get("allowance", 0)),
		"isOrganicTruck": Support.is_organic_truck(context, unit),
		"isExtender": Support.is_extender(context, unit), "combat": unit.get("combat", false)}


static func plan_split(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or not Support.is_transport_point(context, unit):
		return Result.failure("action:transport-unit", "请选择运输点数算子")
	var side := str(unit.get("side", ""))
	if not Support.movement_window(context, side):
		return Result.failure("action:transport-phase", "只能在本方移动阶段拆分")
	var points := int(unit.get("transportPoints", 0))
	if points < 2:
		return Result.failure("action:transport-split-min", "运输点数不足 2 点，无法拆分")
	var cargo := int(unit.get("cargo", 0))
	var split_cargo := mini(cargo, TransportPoints.DEFAULT_TOKENS_PER_POINT)
	var rest_points := points - 1
	var kind := Support.transport_kind_of(unit)
	var new_id := Support.next_id(context, "transport")
	var new_unit := Support.make_transport_point(context, side, kind, 1, str(unit.get("hex", "")), new_id)
	if new_unit.is_empty():
		return Result.failure("action:transport-def", "算子库缺少运输点数算子")
	new_unit["cargo"] = split_cargo
	var rest := unit.duplicate(true)
	rest["transportPoints"] = rest_points
	rest["cargo"] = cargo - split_cargo
	rest = Support.resize_transport_point(context, rest, rest_points)
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[new_id] = new_unit
	(patch.unitUpserts as Dictionary)[str(unit.id)] = rest
	var spent: Dictionary = (state.get("spent", {}) as Dictionary).duplicate(true)
	spent[new_id] = float(spent.get(str(unit.id), 0.0))
	(patch.stateSets as Dictionary)["spent"] = spent
	(patch.logs as Array).append("%s 拆出 1 点" % str(unit.get("name", "")))
	return Result.success({"unitId": str(unit.id), "newId": new_id, "points": rest_points,
		"cargo": int(rest.cargo), "splitCargo": split_cargo, "patch": patch})