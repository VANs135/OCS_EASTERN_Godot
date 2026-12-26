extends RefCounted

## L1 通规动作：飞机整备（OCS v4.3 §15.1、§1.4a 地图外空军盒）。
## 只读 context.state；付款来源、盘面邻接与状态写入均由 patch 对外表达。

const Result := preload("res://scripts/core/result.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const Airbase := preload("res://scripts/rules/series/airbase.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")


static func candidates(context: Dictionary, base_hex: String) -> Array:
	var state := Support.state_of(context)
	var side := _actor(context)
	var result: Array = []
	var units: Dictionary = _dict(state.get("units", {}))
	for raw: Variant in units.values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("kind", "")) != "aircraft" or str(unit.get("side", "")) != side:
			continue
		if str(unit.get("hex", "")) != base_hex or unit.get("active", false) == true:
			continue
		result.append(unit)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("id", "")) < str(b.get("id", "")))
	return result


static func block_reason(context: Dictionary, base_hex: String) -> String:
	var state := Support.state_of(context)
	if str(state.get("phase", "")) != PhaseOrder.AIRCRAFT_REFIT:
		return "整备只在飞机整备阶段进行（15.1A）"
	var side := _actor(context)
	var base: Dictionary = {}
	for raw: Variant in _array(state.get("airBases", [])):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == base_hex:
			base = raw
			break
	if base.is_empty() or str(base.get("side", "")) != side:
		return "只能在本方空军基地整备（15.1）"
	var blocked_cb := _callable(context, "refitBlockedAt")
	if blocked_cb.is_valid():
		var blocked_text := str(blocked_cb.call(base_hex))
		if blocked_text != "":
			return blocked_text
	if _dict(state.get("refittedBases", {})).has(base_hex):
		return "该基地本阶段已整备（15.1A）"
	var neighbors: Dictionary = _dict(Support.board_of(context).get("neighbors", {}))
	var units: Dictionary = _dict(state.get("units", {}))
	var raw_zoc: Array = Zoc.enemy_zoc(units, side, neighbors)
	var unnegated: Array = Zoc.unnegated(raw_zoc, Support.combat_hexes(state, side))
	if unnegated.has(base_hex):
		return "基地处于未抵消的敌方 ZOC 内（15.1C）"
	if candidates(context, base_hex).is_empty():
		return "基地内没有非激活飞机"
	if capacity(context, base_hex) <= 0:
		return "基地容量或激活堆叠已满"
	return ""


static func capacity(context: Dictionary, base_hex: String) -> int:
	var state := Support.state_of(context)
	var level := 1
	var airstrip := false
	for raw: Variant in _array(state.get("airBases", [])):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == base_hex:
			level = maxi(1, int((raw as Dictionary).get("level", 1)))
			airstrip = bool((raw as Dictionary).get("airstrip", false))
			break
	var active := 0
	var units: Dictionary = _dict(state.get("units", {}))
	for raw: Variant in units.values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("kind", "")) == "aircraft" and str(unit.get("hex", "")) == base_hex \
				and unit.get("active", false) == true:
			active += 1
	return maxi(0, mini(Airbase.refit_capacity(level, airstrip),
		Airbase.active_stack_limit(level, airstrip) - active))


static func payment_sources(context: Dictionary, base_hex: String) -> Array:
	var side := _actor(context)
	var cb := _callable(context, "paymentSources")
	if not cb.is_valid():
		return []
	var payer := {"id": "", "hex": base_hex, "side": side, "formation": ""}
	var raw: Variant = cb.call(payer, 1, "other")
	return raw if raw is Array else []


static func plan_base(context: Dictionary, base_hex: String, aircraft_ids: Array = [],
		source: String = "") -> Dictionary:
	var blocked := block_reason(context, base_hex)
	if blocked != "":
		return Result.failure(_code(context, "refit"), blocked)
	var candidates := candidates(context, base_hex)
	var picked: Array = []
	for unit: Dictionary in candidates:
		if aircraft_ids.is_empty() or aircraft_ids.has(str(unit.get("id", ""))):
			picked.append(unit)
	if picked.is_empty():
		return Result.failure(_code(context, "refit-roster"), "请选择基地内待整备的非激活飞机")
	if not aircraft_ids.is_empty():
		for raw_id: Variant in aircraft_ids:
			var found := false
			for unit: Dictionary in candidates:
				found = found or str(unit.get("id", "")) == str(raw_id)
			if not found:
				return Result.failure(_code(context, "refit-roster"), "所选飞机不在此基地待整备名单内")
	if picked.size() > capacity(context, base_hex):
		return Result.failure(_code(context, "refit-limit"), "超出本阶段整备容量或激活堆叠上限（15.1B）")
	## 专规可经上下文声明某基地整备免付 1T（不在此写作品名/专规词）。
	var free_cb := _callable(context, "airRefitFree")
	var free_refit: bool = free_cb.is_valid() and bool(free_cb.call(base_hex))
	var pay_id := ""
	if not free_refit:
		var sources := payment_sources(context, base_hex)
		pay_id = source
		if pay_id == "" and not sources.is_empty():
			pay_id = str(_dict(sources[0]).get("id", ""))
		var valid := false
		for entry: Variant in sources:
			if entry is Dictionary and str((entry as Dictionary).get("id", "")) == pay_id:
				valid = true
				break
		if pay_id == "" or not valid:
			return Result.failure(_code(context, "refit-supply"), "基地可拖取的补给中须有 1T 支付整备（15.1B）")
	var state := Support.state_of(context)
	var patch := Support.base_patch()
	var dumps: Dictionary = _dict(state.get("dumps", {}))
	if free_refit:
		pass
	elif dumps.has(pay_id) and dumps[pay_id] is Dictionary:
		var dump: Dictionary = (dumps[pay_id] as Dictionary).duplicate(true)
		dump["tokens"] = int(dump.get("tokens", 0)) - 1
		(patch.dumpUpserts as Dictionary)[pay_id] = dump
	else:
		var units: Dictionary = _dict(state.get("units", {}))
		if not units.has(pay_id) or not units[pay_id] is Dictionary:
			return Result.failure(_code(context, "refit-supply"), "基地可拖取的补给中须有 1T 支付整备（15.1B）")
		var payer_unit: Dictionary = (units[pay_id] as Dictionary).duplicate(true)
		payer_unit["cargo"] = int(payer_unit.get("cargo", 0)) - 1
		(patch.unitUpserts as Dictionary)[pay_id] = payer_unit
	var refit_ids: Array = []
	for unit: Dictionary in picked:
		var unit_id := str(unit.get("id", ""))
		var row_source: Variant = (patch.unitUpserts as Dictionary).get(unit_id, unit)
		var row: Dictionary = (row_source as Dictionary).duplicate(true)
		row["active"] = true
		(patch.unitUpserts as Dictionary)[unit_id] = row
		refit_ids.append(unit_id)
	var refitted: Dictionary = _dict(state.get("refittedBases", {})).duplicate(true)
	refitted[base_hex] = true
	patch.stateSets = {"refittedBases": refitted}
	patch.logs = ["%s 整备 %d 架%s" % [base_hex, picked.size(), "（免费）" if free_refit else "（1T）"]]
	return Result.success({"patch": patch, "baseHex": base_hex, "refitIds": refit_ids})


static func plan_air_box(context: Dictionary, aircraft_ids: Array = []) -> Dictionary:
	var state := Support.state_of(context)
	if str(state.get("phase", "")) != PhaseOrder.AIRCRAFT_REFIT:
		return Result.failure(_code(context, "refit-phase"), "整备只在飞机整备阶段进行（15.1A）")
	var side := _actor(context)
	var candidates: Array = []
	var units: Dictionary = _dict(state.get("units", {}))
	for raw: Variant in units.values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("kind", "")) == "aircraft" and str(unit.get("side", "")) == side \
				and str(unit.get("hex", "")) == "" and unit.get("active", false) != true:
			candidates.append(unit)
	if candidates.is_empty():
		return Result.failure(_code(context, "refit-roster"), "地图外空军盒没有非激活飞机")
	var picked: Array = []
	for unit: Dictionary in candidates:
		if aircraft_ids.is_empty() or aircraft_ids.has(str(unit.get("id", ""))):
			picked.append(unit)
	if picked.is_empty():
		return Result.failure(_code(context, "refit-roster"), "请选择要整备的飞机")
	var patch := Support.base_patch()
	var refit_ids: Array = []
	for unit: Dictionary in picked:
		var unit_id := str(unit.get("id", ""))
		var row: Dictionary = unit.duplicate(true)
		row["active"] = true
		(patch.unitUpserts as Dictionary)[unit_id] = row
		refit_ids.append(unit_id)
	patch.logs = ["地图外空军盒整备 %d 架（免费）" % picked.size()]
	return Result.success({"patch": patch, "refitIds": refit_ids})


static func _actor(context: Dictionary) -> String:
	var state := Support.state_of(context)
	return str(context.get("actor", state.get("phasing", "")))


static func _code(context: Dictionary, key: String) -> String:
	return "%s:%s" % [str(context.get("errorNamespace", "series")), key]


static func _callable(context: Dictionary, key: String) -> Callable:
	var value: Variant = context.get(key, null)
	if value is Callable and (value as Callable).is_valid():
		return value
	return Callable()


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []