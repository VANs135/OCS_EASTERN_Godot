extends RefCounted

## §12.5 / §12.6 通规动作规划器：单枚单位加油的付款来源枚举与落盘 patch。
## 补给网络可达性与作品/剧本付款限制通过 context 回调注入。

const Result := preload("res://scripts/core/result.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")


static func _can_use_source(context: Dictionary, side: String, unit_hex: String, source_hex: String,
		unit: Dictionary = {}) -> bool:
	var scoped: Variant = context.get("canUseSourceForUnit", null)
	if scoped is Callable and (scoped as Callable).is_valid():
		return bool((scoped as Callable).call(side, unit_hex, source_hex, unit))
	var callable: Variant = context.get("canUseSource", null)
	if callable is Callable and (callable as Callable).is_valid():
		return bool((callable as Callable).call(side, unit_hex, source_hex))
	return false


## 同一条通规链提供燃料的直接拖取与司令部投送资格；付款来源范围由补给网络与作品回调约束。
static func payment_sources(context: Dictionary, unit: Dictionary, amount: int,
		purpose: String = "other") -> Array:
	var state := Support.state_of(context)
	var side := str(unit.get("side", ""))
	var unit_hex := str(unit.get("hex", ""))
	var allow: Variant = context.get("allowPayment", null)
	var sources: Array = []
	var dumps: Dictionary = state.get("dumps", {})
	for id: Variant in dumps:
		var raw: Variant = dumps[id]
		if not (raw is Dictionary):
			continue
		var dump: Dictionary = raw
		if str(dump.get("side", "")) != side or int(dump.get("tokens", 0)) < amount:
			continue
		if not _can_use_source(context, side, unit_hex, str(dump.get("hex", "")), unit):
			continue
		if allow is Callable and (allow as Callable).is_valid() \
				and not bool((allow as Callable).call(dump, unit, purpose)):
			continue
		sources.append({"id": str(id), "side": side, "hex": str(dump.get("hex", "")),
			"tokens": int(dump.get("tokens", 0))})
	var units: Dictionary = state.get("units", {})
	for id: Variant in units:
		var raw: Variant = units[id]
		if not (raw is Dictionary):
			continue
		var wagon: Dictionary = raw
		if str(wagon.get("side", "")) != side or int(wagon.get("cargo", 0)) < amount:
			continue
		if not _can_use_source(context, side, unit_hex, str(wagon.get("hex", "")), unit):
			continue
		var formation := str(wagon.get("formation", ""))
		if formation == "" or formation == str(unit.get("formation", "")):
			sources.append({"id": str(id), "hex": str(wagon.get("hex", "")),
				"tokens": int(wagon.get("cargo", 0))})
	return sources


## 单枚战斗单位付 1T 油：只允许从列出的可达来源支取，不改其它状态。
static func plan_fuel_unit(context: Dictionary, unit_id: String, source: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	var eligible: Variant = context.get("canAct", null)
	if eligible is Callable and (eligible as Callable).is_valid() \
			and not bool((eligible as Callable).call(unit)):
		return Result.failure("action:fuel-window", "当前没有该单位单枚供油动作")
	if not Fuel.needs_fuel(unit, str(context.get("actor", "")), state):
		return Result.failure("action:fuel-window", "当前没有该单位单枚供油动作")
	var amount := Fuel.single_unit_tokens()
	var found := false
	for payment: Variant in payment_sources(context, unit, amount, "fuel"):
		if str((payment as Dictionary).get("id", "")) == source:
			found = true
			break
	if not found:
		return Result.failure("action:fuel-source", "该来源无法向所选单位供油")
	var patch := Support.base_patch()
	var dumps: Dictionary = state.get("dumps", {})
	var unit_update := unit.duplicate(true)
	if dumps.has(source):
		var dump_update: Dictionary = (dumps[source] as Dictionary).duplicate(true)
		dump_update["tokens"] = int(dump_update.get("tokens", 0)) - amount
		(patch.dumpUpserts as Dictionary)[source] = dump_update
	else:
		if source == unit_id:
			unit_update["cargo"] = int(unit_update.get("cargo", 0)) - amount
		else:
			var carrier: Dictionary = Support.unit_by_id(state, source)
			if carrier.is_empty():
				return Result.failure("action:fuel-source", "该来源无法向所选单位供油")
			var carrier_update := carrier.duplicate(true)
			carrier_update["cargo"] = int(carrier_update.get("cargo", 0)) - amount
			(patch.unitUpserts as Dictionary)[source] = carrier_update
	unit_update["fueled"] = true
	unit_update["fueledPhase"] = Fuel.phase_key(state)
	(patch.unitUpserts as Dictionary)[unit_id] = unit_update
	(patch.logs as Array).append("%s 已加油（%dT）" % [str(unit.get("name", "")), amount])
	return Result.success({"unitId": unit_id, "source": source, "tokens": amount, "patch": patch})