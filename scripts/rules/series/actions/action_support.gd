extends RefCounted

## L1 通规动作支持：只读上下文访问与通用单位分类，不引用任何作品层文件。
## 动作规划器统一返回 Result + patch；作品运行时负责把 patch 写入自己的对局状态。

const TransportPoints := preload("res://scripts/rules/series/transport_points.gd")
const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")


static func state_of(context: Dictionary) -> Dictionary:
	var value: Variant = context.get("state", {})
	return value if value is Dictionary else {}


static func definition_of(context: Dictionary, unit: Dictionary) -> Dictionary:
	var definitions: Variant = context.get("definitions", {})
	if definitions is Dictionary:
		var found: Dictionary = (definitions as Dictionary).get(str(unit.get("definitionId", "")), {})
		if not found.is_empty():
			return found
	return {}


static func noncombat_kind(context: Dictionary, unit: Dictionary) -> String:
	var direct := str(unit.get("noncombatKind", ""))
	if direct != "":
		return direct
	return str(definition_of(context, unit).get("noncombatKind", ""))


static func is_transport_point(context: Dictionary, unit: Dictionary) -> bool:
	return str(unit.get("kind", "")) == "transport" and int(unit.get("transportPoints", 0)) > 0 \
		and noncombat_kind(context, unit) in ["transport_point", ""]


static func is_organic_truck(context: Dictionary, unit: Dictionary) -> bool:
	return noncombat_kind(context, unit) == "organic_truck"


static func is_cargo_carrier(context: Dictionary, unit: Dictionary) -> bool:
	return is_transport_point(context, unit) or is_organic_truck(context, unit)


static func is_extender(context: Dictionary, unit: Dictionary) -> bool:
	return noncombat_kind(context, unit) == "supply_extender"


static func transport_kind_of(unit: Dictionary) -> String:
	if str(unit.get("transportKind", "")) in ["truck", "wagon"]:
		return str(unit.transportKind)
	if str(unit.get("mobility", "")) == "leg":
		return "wagon"
	return "truck"


static func movement_window(context: Dictionary, side: String) -> bool:
	var state := state_of(context)
	if str(state.get("outcome", "")) != "":
		return false
	if str(state.get("phase", "")) != PhaseNames.MOVEMENT:
		return false
	if str(state.get("phasing", "")) != side:
		return false
	var pending: Variant = state.get("pending", {})
	return pending is Dictionary and (pending as Dictionary).is_empty()


static func unit_by_id(state: Dictionary, unit_id: String) -> Dictionary:
	var units: Dictionary = state.get("units", {})
	var value: Variant = units.get(unit_id, {})
	return value if value is Dictionary else {}


static func combat_hexes(state: Dictionary, side: String) -> Dictionary:
	var result := {}
	var units: Dictionary = state.get("units", {})
	for id: Variant in units:
		var raw: Variant = units[id]
		if not (raw is Dictionary):
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) == side and unit.get("combat", false) \
				and str(unit.get("hex", "")) != "":
			result[str(unit.hex)] = true
	return result


static func enemy_facility_at(state: Dictionary, hex: String, enemy: String) -> bool:
	var dumps: Variant = state.get("dumps", {})
	if dumps is Dictionary:
		for dump: Variant in (dumps as Dictionary).values():
			if dump is Dictionary and str((dump as Dictionary).get("hex", "")) == hex \
					and str((dump as Dictionary).get("side", "")) == enemy:
				return true
	var bases: Variant = state.get("airBases", [])
	if bases is Array:
		for base: Variant in bases:
			if base is Dictionary and str((base as Dictionary).get("hex", "")) == hex \
					and str((base as Dictionary).get("side", "")) == enemy:
				return true
	for unit: Dictionary in units_at(state, hex):
		if str(unit.get("side", "")) == enemy and not unit.get("combat", false):
			return true
	return false


static func units_at(state: Dictionary, hex: String) -> Array:
	var out: Array = []
	var units: Dictionary = state.get("units", {})
	for unit: Variant in units.values():
		if unit is Dictionary and str((unit as Dictionary).get("hex", "")) == hex:
			out.append(unit)
	return out


static func remaining_mp(state: Dictionary, unit: Dictionary) -> float:
	var spent: Dictionary = state.get("spent", {})
	return float(unit.get("allowance", 0)) - float(spent.get(str(unit.get("id", "")), 0.0))


static func dumps_at(state: Dictionary, hex: String, side: String) -> Array:
	var out: Array = []
	var dumps: Dictionary = state.get("dumps", {})
	for dump: Variant in dumps.values():
		if not (dump is Dictionary):
			continue
		var row: Dictionary = dump
		if str(row.get("location", "hex")) == "hex" and str(row.get("hex", "")) == hex \
				and str(row.get("side", "")) == side and int(row.get("tokens", 0)) > 0:
			out.append(row)
	return out


static func dump_entries_at(state: Dictionary, hex: String, side: String) -> Array:
	var out: Array = []
	var dumps: Dictionary = state.get("dumps", {})
	for id: Variant in dumps:
		var dump: Variant = dumps[id]
		if not (dump is Dictionary):
			continue
		var row: Dictionary = dump
		if str(row.get("location", "hex")) == "hex" and str(row.get("hex", "")) == hex \
				and str(row.get("side", "")) == side and int(row.get("tokens", 0)) > 0:
			out.append({"id": str(id), "dump": row})
	return out


static func transport_capacity(unit: Dictionary) -> int:
	return int(unit.get("transportPoints", 0)) * TransportPoints.DEFAULT_TOKENS_PER_POINT


static func edge_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


static func board_of(context: Dictionary) -> Dictionary:
	var value: Variant = context.get("board", {})
	return value if value is Dictionary else {}


static func area_has(context: Dictionary, hex: String) -> bool:
	var area: Variant = board_of(context).get("area", {})
	if area is Dictionary:
		return (area as Dictionary).has(hex)
	if area is Array:
		return (area as Array).has(hex)
	return false


static func neighbors_of(context: Dictionary, hex: String) -> Array:
	var neighbors: Variant = board_of(context).get("neighbors", {})
	if neighbors is Dictionary:
		var value: Variant = (neighbors as Dictionary).get(hex, [])
		return value if value is Array else []
	return []


static func edge_between(context: Dictionary, a: String, b: String) -> Dictionary:
	var callable: Variant = board_of(context).get("edgeOf", null)
	if callable is Callable and (callable as Callable).is_valid():
		var value: Variant = (callable as Callable).call(a, b)
		if value is Dictionary:
			return value
	return {}


static func distance_between(context: Dictionary, a: String, b: String) -> int:
	var callable: Variant = board_of(context).get("distance", null)
	if callable is Callable and (callable as Callable).is_valid():
		return int((callable as Callable).call(a, b))
	return 0


static func rail_gauge(context: Dictionary, side: String) -> String:
	var callable: Variant = context.get("railGauge", null)
	if callable is Callable and (callable as Callable).is_valid():
		return str((callable as Callable).call(side))
	var by_side: Variant = context.get("railGaugeBySide", {})
	if by_side is Dictionary:
		return str((by_side as Dictionary).get(side, "broad"))
	return "broad"


static func detrainable(context: Dictionary, hex: String) -> bool:
	var callable: Variant = context.get("isDetrainable", null)
	if callable is Callable and (callable as Callable).is_valid():
		return bool((callable as Callable).call(hex))
	var cells: Variant = board_of(context).get("cells", {})
	if cells is Dictionary:
		var cell: Variant = (cells as Dictionary).get(hex, {})
		if cell is Dictionary and (cell as Dictionary).has("city"):
			return true
	var rail_heads: Variant = state_of(context).get("railHeads", [])
	return rail_heads is Array and (rail_heads as Array).has(hex)


static func normalize_hex(context: Dictionary, raw: String) -> String:
	var callable: Variant = context.get("normalizeHex", null)
	if callable is Callable and (callable as Callable).is_valid():
		return str((callable as Callable).call(raw))
	return raw


static func next_id(context: Dictionary, prefix: String, reserved: Dictionary = {}) -> String:
	var callable: Variant = context.get("nextUnitId", null)
	if callable is Callable and (callable as Callable).is_valid():
		var cb: Callable = callable
		var value: Variant
		if cb.get_argument_count() >= 2:
			value = cb.call(prefix, reserved)
		else:
			value = cb.call(prefix)
		var candidate := str(value)
		if not reserved.has(candidate):
			return candidate
		var suffix := 2
		while reserved.has("%s-%d" % [candidate, suffix]):
			suffix += 1
		return "%s-%d" % [candidate, suffix]
	var state := state_of(context)
	var units: Dictionary = state.get("units", {})
	var index := units.size() + 1
	while units.has("%s-%d" % [prefix, index]) or reserved.has("%s-%d" % [prefix, index]):
		index += 1
	return "%s-%d" % [prefix, index]


static func make_transport_point(context: Dictionary, side: String, kind: String,
		points: int, hex: String, id: String) -> Dictionary:
	var callable: Variant = context.get("makeTransportPoint", null)
	if callable is Callable and (callable as Callable).is_valid():
		var value: Variant = (callable as Callable).call(side, kind, points, hex, id)
		if value is Dictionary:
			return (value as Dictionary).duplicate(true)
	return {}


static func make_extender(context: Dictionary, side: String, kind: String,
		hex: String, id: String, split_points: Array) -> Dictionary:
	var callable: Variant = context.get("makeExtender", null)
	if callable is Callable and (callable as Callable).is_valid():
		var value: Variant = (callable as Callable).call(side, kind, hex, id, split_points)
		if value is Dictionary:
			return (value as Dictionary).duplicate(true)
	return {}


static func resize_transport_point(context: Dictionary, unit: Dictionary, points: int) -> Dictionary:
	var callable: Variant = context.get("resizeTransportPoint", null)
	if callable is Callable and (callable as Callable).is_valid():
		var value: Variant = (callable as Callable).call(unit, points)
		if value is Dictionary:
			return (value as Dictionary).duplicate(true)
	var copy: Dictionary = unit.duplicate(true)
	copy["transportPoints"] = points
	return copy


static func base_patch() -> Dictionary:
	return {"unitUpserts": {}, "unitRemoves": [], "dumpUpserts": {}, "dumpRemoves": [],
		"stateSets": {}, "logs": []}