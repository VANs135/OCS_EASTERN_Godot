extends RefCounted

## OCS v4.3 §13.9 / §14.1b — 整编合并动作规划器（四型）。
## 1) 多军力单位同格合并；2) 多单位编队与死亡堆另一编队对等单位互换；
## 3) 独立单位并入多单位编队（不可逆）；4) 同型同值同状态两架减损飞机合并。
## 只读 context.state，返回 Result + patch（unitUpserts/unitRemoves/stateSets/logs）。
## 作品差异经两个回调注入：
##   context.consolidationFacts(entry, in_dead, index) -> 规范化事实字典（缺省用 definitions 适配）
##   context.consolidationVeto(kind, keep_facts, remove_facts) -> 拒绝文案（空串放行；如专规禁用某类编队）

const Result := preload("res://scripts/core/result.gd")
const Consolidation := preload("res://scripts/rules/series/consolidation.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")
const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")
const TransportPoints := preload("res://scripts/rules/series/transport_points.gd")

const KIND_MULTI := "multi-step"
const KIND_FORMATION := "formation-exchange"
const KIND_INDEPENDENT := "independent-into-formation"
const KIND_AIRCRAFT := "aircraft"

const _IDENTITY_KEYS := ["definitionId", "name", "formation", "printedRe", "printedSteps",
	"attackCapable", "bracketed", "ability", "abilities", "transportPoints", "hq"]


## ── 事实适配 ────────────────────────────────────────────────────────────

static func facts_of(context: Dictionary, entry: Dictionary, in_dead: bool, entry_index := -1) -> Dictionary:
	var callback: Variant = context.get("consolidationFacts", null)
	if callback is Callable and (callback as Callable).is_valid():
		var value: Variant = (callback as Callable).call(entry, in_dead, entry_index)
		if value is Dictionary:
			var out: Dictionary = value
			if not out.has("in_dead_pile"):
				out["in_dead_pile"] = in_dead
			return out
	return _generic_facts(context, entry, in_dead, entry_index)


static func _generic_facts(context: Dictionary, entry: Dictionary, in_dead: bool, entry_index: int) -> Dictionary:
	var definitions: Variant = context.get("definitions", {})
	var definition: Dictionary = {}
	if definitions is Dictionary:
		var raw: Variant = (definitions as Dictionary).get(
			str(entry.get("definitionId", entry.get("unitId", ""))), {})
		if raw is Dictionary:
			definition = raw
	if str(entry.get("kind", "")) == "aircraft":
		return _generic_aircraft_facts(context, entry, in_dead, entry_index)
	return _generic_ground_facts(context, entry, definition, in_dead, entry_index)


static func _generic_ground_facts(context: Dictionary, entry: Dictionary, definition: Dictionary,
		in_dead: bool, entry_index: int) -> Dictionary:
	var factors: Dictionary = _dict(definition.get("factors", {}))
	var combat_face: Dictionary = _dict(factors.get("combat", {}))
	var move_face: Dictionary = _dict(factors.get("move", {}))
	var printed := int(entry.get("printedSteps", _steps_total(definition.get("steps", null), 1)))
	var steps := int(entry.get("steps", printed))
	var formation := str(entry.get("formation", definition.get("formation", "")))
	var organic := Support.is_organic_truck(context, entry)
	var combat := bool(entry.get("combat", definition.get("isCombat", true)))
	var role := "ground"
	if not combat:
		role = "organic-transport" if organic else "regular-transport"
	var hex := str(entry.get("hex", ""))
	var box := str(entry.get("box", entry.get("locationKey", "")))
	var location := ""
	if hex != "":
		location = "hex:" + hex
	elif box != "":
		location = "box:" + box
	var identity := entry.duplicate(true)
	if identity.get("definitionId", "") == "" and definition.get("id", "") != "":
		identity["definitionId"] = str(definition.id)
	if identity.get("name", "") == "":
		identity["name"] = str(definition.get("vassalName", ""))
	if not factors.is_empty():
		identity["factors"] = factors
		var mobility: Variant = definition.get("mobilityByFace", {})
		if mobility is Dictionary:
			identity["mobilityByFace"] = mobility
	return {
		"id": str(entry.get("id", entry.get("entryId", ""))),
		"entry_index": entry_index,
		"kind": "ground",
		"side": str(entry.get("side", "")),
		"combat_face_key": _face_key(combat_face),
		"move_face_key": _face_key(move_face),
		"disorganized": bool(entry.get("disorganized", false)),
		"internal_stocks": ["low", "exhausted"].has(str(entry.get("internalStocks", ""))),
		"location_key": location,
		"steps": steps,
		"printed_steps": printed,
		"steps_lost": int(entry.get("stepsLost", printed - steps)),
		"formation_id": formation if formation != "" else null,
		"role": role,
		"cargo_tokens": int(entry.get("cargo", 0)),
		"cargo_capacity_tokens": int(entry.get("transportPoints", 0)) * TransportPoints.DEFAULT_TOKENS_PER_POINT,
		"is_organic_truck": organic,
		"in_dead_pile": in_dead,
		"identity": identity,
	}


static func _generic_aircraft_facts(context: Dictionary, entry: Dictionary, in_dead: bool,
		entry_index: int) -> Dictionary:
	var aircraft_defs: Variant = context.get("aircraftDefinitions", {})
	var definition: Dictionary = {}
	if aircraft_defs is Dictionary:
		var raw: Variant = (aircraft_defs as Dictionary).get(str(entry.get("definitionId", "")), {})
		if raw is Dictionary:
			definition = raw
	var printed := int(entry.get("printedSteps", _steps_total(definition.get("steps", null), 2)))
	var steps := int(entry.get("steps", printed))
	var front := _int_or(definition.get("barrageStrength", entry.get("barrageStrength", 0)), 0)
	var back := _int_or(definition.get("barrageStrengthBack", entry.get("barrageStrengthBack", 0)), 0)
	var barrage := front if steps >= printed else back
	var type_key := str(entry.get("definitionId", definition.get("aircraftId", ""))) + ":" + str(barrage)
	var hex := str(entry.get("hex", ""))
	var box := str(entry.get("box", ""))
	var location := "hex:" + hex if hex != "" else ("box:" + box if box != "" else "")
	var rating := _int_or(definition.get("airCombatRating", 0), 0)
	var range_hexes := _int_or(definition.get("rangeHexes", 0), 0)
	return {
		"id": str(entry.get("id", "")),
		"entry_index": entry_index,
		"kind": "aircraft",
		"side": str(entry.get("side", "")),
		"combat_face_key": _face_key({"attack": barrage, "ar": rating, "ma": range_hexes}),
		"move_face_key": _face_key({"attack": barrage, "ar": rating, "ma": range_hexes}),
		"disorganized": false,
		"internal_stocks": false,
		"location_key": location,
		"steps": steps,
		"printed_steps": printed,
		"steps_lost": int(entry.get("stepsLost", printed - steps)),
		"formation_id": null,
		"role": "aircraft",
		"cargo_tokens": 0,
		"cargo_capacity_tokens": 0,
		"is_organic_truck": false,
		"active": bool(entry.get("active", false)),
		"type_and_values_key": type_key,
		"in_dead_pile": in_dead,
		"identity": entry.duplicate(true),
	}


static func _face_key(face: Dictionary) -> String:
	if face.is_empty():
		return ""
	return JSON.stringify([face.get("attack", null), face.get("ar", null), face.get("ma", null),
		face.get("barrage", null)])


static func _steps_total(raw: Variant, fallback: int) -> int:
	if raw is Dictionary:
		return int((raw as Dictionary).get("total", fallback))
	if raw is int or raw is float:
		return int(raw)
	return fallback


static func _dict(raw: Variant) -> Dictionary:
	return raw if raw is Dictionary else {}


static func _int_or(raw: Variant, fallback: int) -> int:
	if raw is int or raw is float:
		return int(raw)
	if raw is String and str(raw).is_valid_int():
		return int(raw)
	return fallback


## ── 时机与作品否决 ──────────────────────────────────────────────────────

static func _reinforcement_now(context: Dictionary, state: Dictionary) -> bool:
	if str(state.get("phase", "")) != PhaseNames.REINFORCEMENT:
		return false
	var actor := str(context.get("actor", state.get("phasing", "")))
	var phasing := str(state.get("phasing", actor))
	return actor == "" or phasing == "" or phasing == actor


static func _veto(context: Dictionary, kind: String, keep: Dictionary, remove: Dictionary) -> String:
	var callback: Variant = context.get("consolidationVeto", null)
	if callback is Callable and (callback as Callable).is_valid():
		var value: Variant = (callback as Callable).call(kind, keep, remove)
		if value is String and str(value) != "":
			return str(value)
	return ""


## ── 枚举 ────────────────────────────────────────────────────────────────

## 某枚盘面单位此刻可用的整编选项（只列现在就能执行的；含死亡堆互换与飞机合并）。
static func options(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty():
		return Result.failure("action:consolidate-unit", "请选择盘面单位")
	if str(unit.get("hex", "")) == "" and str(unit.get("box", "")) == "":
		return Result.failure("action:consolidate-unit", "请选择盘面单位")
	var actor := str(context.get("actor", ""))
	if actor != "" and str(unit.get("side", "")) != actor:
		return Result.failure("action:consolidate-owner", "只能整编本方单位")
	var facts := facts_of(context, unit, false, -1)
	var out: Array = []
	if str(facts.get("kind", "ground")) == "aircraft":
		var units: Dictionary = state.get("units", {})
		for other_id: Variant in units:
			var other_id_text := str(other_id)
			if other_id_text == unit_id or not (units[other_id] is Dictionary):
				continue
			var other: Dictionary = units[other_id]
			if str(other.get("side", "")) != str(unit.get("side", "")):
				continue
			var partner := facts_of(context, other, false, -1)
			if str(partner.get("kind", "ground")) != "aircraft":
				continue
			if _aircraft_legal(context, facts, partner):
				var plan := Consolidation.aircraft_plan(facts, partner)
				out.append(_option(KIND_AIRCRAFT, unit_id, other_id_text, -1, plan, facts, partner))
		return Result.success({"unitId": unit_id, "options": out})
	# 13.9-1 同格多步单位
	var same_stack: Array = Support.units_at(state, str(unit.get("hex", "")))
	for other: Dictionary in same_stack:
		if str(other.get("id", "")) == unit_id or str(other.get("side", "")) != str(unit.get("side", "")):
			continue
		var partner := facts_of(context, other, false, -1)
		if str(partner.get("kind", "ground")) != "ground":
			continue
		if not _ground_legal(context, state, KIND_MULTI, facts, partner):
			continue
		var plan := Consolidation.multi_step_plan(facts, partner)
		if plan.get("ok", false):
			out.append(_option(KIND_MULTI, unit_id, str(other.get("id", "")), -1, plan, facts, partner))
	# 13.9-2 / 13.9-3 死亡堆替换
	var dead: Array = state.get("deadPile", []) if state.get("deadPile", []) is Array else []
	for index: int in range(dead.size()):
		if not (dead[index] is Dictionary):
			continue
		var entry: Dictionary = dead[index]
		var replacement := facts_of(context, entry, true, index)
		if str(replacement.get("kind", "ground")) != "ground":
			continue
		if str(replacement.get("side", "")) != str(unit.get("side", "")):
			continue
		var kind := KIND_INDEPENDENT if _formation_is_empty(facts) else KIND_FORMATION
		if not _ground_legal(context, state, kind, facts, replacement):
			continue
		if Consolidation.formation_exchange_rejection(facts, replacement) != "":
			continue
		out.append({"kind": kind, "keepId": unit_id, "removeId": "", "deadIndex": index,
			"stepsAfter": int(facts.get("steps", 0)), "overflowLost": 0,
			"replacementName": _display_name(replacement), "replacementFormation": _formation_text(replacement)})
	return Result.success({"unitId": unit_id, "options": out})


## 本方当前全部可执行整编选项（供整编窗口直接列阵列）。
static func legal_options(context: Dictionary) -> Array:
	var state := Support.state_of(context)
	var actor := str(context.get("actor", ""))
	var out: Array = []
	var units: Dictionary = state.get("units", {})
	for raw_id: Variant in units:
		if not (units[raw_id] is Dictionary):
			continue
		var unit: Dictionary = units[raw_id]
		if actor != "" and str(unit.get("side", "")) != actor:
			continue
		if str(unit.get("hex", "")) == "" and str(unit.get("box", "")) == "":
			continue
		var result := options(context, str(raw_id))
		if not result.get("ok", false):
			continue
		var seen := {}
		for row: Dictionary in (result.value as Dictionary).get("options", []):
			if row.kind == KIND_MULTI:
				var pair := "%s|%s" % [row.keepId, row.removeId] if str(row.keepId) < str(row.removeId) \
					else "%s|%s" % [row.removeId, row.keepId]
				if seen.has(pair):
					continue
				seen[pair] = true
			out.append(row)
	return out


static func _option(kind: String, keep_id: String, remove_id: String, dead_index: int,
		plan: Dictionary, keep: Dictionary, remove: Dictionary) -> Dictionary:
	var body: Dictionary = plan.get("plan", {})
	return {"kind": kind, "keepId": keep_id, "removeId": remove_id, "deadIndex": dead_index,
		"stepsAfter": int(body.get("steps_after", 0)), "overflowLost": int(body.get("overflow_lost", 0)),
		"removeName": _display_name(remove)}


## ── 规划 ────────────────────────────────────────────────────────────────

## 执行一次整编。keep_id 为保留的盘面单位；remove_id 为同格被并入单位；
## dead_index ≥ 0 时以死亡堆第 dead_index 条为单位互换/并入来源（remove_id 忽略）。
static func plan(context: Dictionary, keep_id: String, remove_id := "", dead_index := -1) -> Dictionary:
	var state := Support.state_of(context)
	if str(state.get("outcome", "")) != "":
		return Result.failure("action:consolidate-outcome", "对局已结束")
	if bool(context.get("setupOpen", false)) or bool(state.get("setupOpen", false)):
		return Result.failure("action:consolidate-setup", "初设阶段不能整编")
	var pending: Variant = state.get("pending", {})
	if pending is Dictionary and not (pending as Dictionary).is_empty():
		return Result.failure("action:consolidate-pending", "先完成当前结算")
	var keep := Support.unit_by_id(state, keep_id)
	if keep.is_empty():
		return Result.failure("action:consolidate-keep", "请选择要保留的单位")
	var actor := str(context.get("actor", state.get("phasing", "")))
	if actor != "" and str(keep.get("side", "")) != actor:
		return Result.failure("action:consolidate-owner", "只能整编本方单位")
	var keep_facts := facts_of(context, keep, false, -1)
	var is_aircraft := str(keep_facts.get("kind", "ground")) == "aircraft"
	if dead_index >= 0:
		if is_aircraft:
			return Result.failure("action:consolidate-kind", "飞机不能与死亡堆互换")
		var dead: Array = state.get("deadPile", []) if state.get("deadPile", []) is Array else []
		if dead_index >= dead.size() or not (dead[dead_index] is Dictionary):
			return Result.failure("action:consolidate-dead", "死亡堆条目不存在")
		var entry: Dictionary = dead[dead_index]
		var replacement := facts_of(context, entry, true, dead_index)
		if str(replacement.get("kind", "ground")) != "ground":
			return Result.failure("action:consolidate-kind", "飞机不能与死亡堆互换")
		if str(replacement.get("side", "")) != str(keep.get("side", "")):
			return Result.failure("action:consolidate-side", "只能整编同方单位")
		var kind := KIND_INDEPENDENT if _formation_is_empty(keep_facts) else KIND_FORMATION
		return _plan_exchange(context, state, keep, keep_facts, replacement, dead_index, kind)
	if remove_id == "" or remove_id == keep_id:
		return Result.failure("action:consolidate-remove", "请选择要合并的单位")
	var remove := Support.unit_by_id(state, remove_id)
	if remove.is_empty():
		return Result.failure("action:consolidate-remove", "请选择要合并的单位")
	if str(remove.get("side", "")) != str(keep.get("side", "")):
		return Result.failure("action:consolidate-side", "只能合并同方单位")
	var remove_facts := facts_of(context, remove, false, -1)
	if is_aircraft != (str(remove_facts.get("kind", "ground")) == "aircraft"):
		return Result.failure("action:consolidate-kind", "地面单位与飞机不能互相合并")
	if is_aircraft:
		return _plan_aircraft(context, keep, keep_facts, remove, remove_facts)
	return _plan_multi(context, state, keep, keep_facts, remove, remove_facts)


static func _plan_multi(context: Dictionary, state: Dictionary, keep: Dictionary, keep_facts: Dictionary,
		remove: Dictionary, remove_facts: Dictionary) -> Dictionary:
	if not _reinforcement_now(context, state):
		return Result.failure("action:consolidate-phase", "多军力合并只能在本方增援阶段进行")
	var plan := Consolidation.multi_step_plan(keep_facts, remove_facts)
	if not plan.get("ok", false):
		return _criteria_failure(str(plan.get("reason", "")))
	var veto := _veto(context, KIND_MULTI, keep_facts, remove_facts)
	if veto != "":
		return Result.failure("action:consolidate-veto", veto)
	var body: Dictionary = plan.plan
	var steps_after := int(body.steps_after)
	var updated := keep.duplicate(true)
	updated["steps"] = steps_after
	updated["stepsLost"] = int(keep_facts.printed_steps) - steps_after
	if updated.has("currentRe"):
		updated["currentRe"] = float(steps_after)
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[str(keep.id)] = updated
	(patch.unitRemoves as Array).append(str(remove.id))
	var overflow := int(body.overflow_lost)
	var summary := "%s 并入 %s：%d → %d 步%s" % [str(remove.get("name", remove.id)),
		str(keep.get("name", keep.id)), int(keep_facts.steps), steps_after,
		"（溢出 %d 步直接损失）" % overflow if overflow > 0 else ""]
	(patch.logs as Array).append("整编 13.9-1：" + summary)
	return Result.success({"kind": KIND_MULTI, "keepId": str(keep.id), "removeId": str(remove.id),
		"stepsBefore": int(keep_facts.steps), "stepsAfter": steps_after, "overflowLost": overflow,
		"summary": summary, "patch": patch})


static func _plan_aircraft(context: Dictionary, keep: Dictionary, keep_facts: Dictionary,
		remove: Dictionary, remove_facts: Dictionary) -> Dictionary:
	var plan := Consolidation.aircraft_plan(keep_facts, remove_facts)
	if not plan.get("ok", false):
		return _criteria_failure(str(plan.get("reason", "")))
	var veto := _veto(context, KIND_AIRCRAFT, keep_facts, remove_facts)
	if veto != "":
		return Result.failure("action:consolidate-veto", veto)
	var steps_after := int((plan.plan as Dictionary).steps_after)
	var updated := keep.duplicate(true)
	updated["steps"] = steps_after
	updated["stepsLost"] = int(keep_facts.printed_steps) - steps_after
	if updated.has("currentRe"):
		updated["currentRe"] = float(steps_after)
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[str(keep.id)] = updated
	(patch.unitRemoves as Array).append(str(remove.id))
	var summary := "%s 并入 %s：%d → %d 步（两机同型同值同状态）" % [str(remove.get("name", remove.id)),
		str(keep.get("name", keep.id)), int(keep_facts.steps), steps_after]
	(patch.logs as Array).append("整编 13.9-4：" + summary)
	return Result.success({"kind": KIND_AIRCRAFT, "keepId": str(keep.id), "removeId": str(remove.id),
		"stepsBefore": int(keep_facts.steps), "stepsAfter": steps_after, "overflowLost": 0,
		"summary": summary, "patch": patch})


static func _plan_exchange(context: Dictionary, state: Dictionary, keep: Dictionary, keep_facts: Dictionary,
		replacement: Dictionary, dead_index: int, kind: String) -> Dictionary:
	if not _reinforcement_now(context, state):
		return Result.failure("action:consolidate-phase", "编队互换与并入只能在本方增援阶段进行")
	var reason := Consolidation.formation_exchange_rejection(keep_facts, replacement)
	if reason != "":
		return _criteria_failure(reason)
	var veto := _veto(context, kind, keep_facts, replacement)
	if veto != "":
		return Result.failure("action:consolidate-veto", veto)
	var steps_after := int(replacement.get("steps", keep_facts.get("steps", 0)))
	var printed := int(replacement.get("printed_steps", steps_after))
	var identity: Dictionary = replacement.get("identity", {}) if replacement.get("identity", {}) is Dictionary \
		else {}
	var updated := keep.duplicate(true)
	for key: String in _IDENTITY_KEYS:
		if identity.has(key):
			updated[key] = identity[key]
	updated["steps"] = steps_after
	updated["stepsLost"] = printed - steps_after
	updated["printedSteps"] = printed
	if updated.has("currentRe"):
		updated["currentRe"] = float(steps_after)
	# 模式与标记保持不变；未开拔时按新身份在当前面的印值更新机动。
	var spent: Dictionary = state.get("spent", {}) if state.get("spent", {}) is Dictionary else {}
	var factors: Dictionary = _dict(identity.get("factors", {}))
	var mode := str(updated.get("mode", "combat"))
	if not spent.has(str(keep.id)) and factors.has(mode) and factors[mode] is Dictionary:
		updated["allowance"] = float((factors[mode] as Dictionary).get("ma", updated.get("allowance", 0)))
		var mobility: Dictionary = _dict(identity.get("mobilityByFace", {}))
		if mobility.has(mode):
			updated["mobility"] = mobility[mode]
	var dead: Array = state.get("deadPile", []) if state.get("deadPile", []) is Array else []
	var next_dead: Array = []
	for index: int in range(dead.size()):
		if index != dead_index:
			next_dead.append(dead[index])
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[str(keep.id)] = updated
	(patch.stateSets as Dictionary)["deadPile"] = next_dead
	var label := "13.9-2 编队互换" if kind == KIND_FORMATION else "13.9-3 独立并入编队"
	var summary := "%s 换成死亡堆中的 %s（%s）" % [str(keep.get("name", keep.id)),
		_display_name(replacement), _formation_text(replacement)]
	(patch.logs as Array).append("整编 %s：%s" % [label, summary])
	return Result.success({"kind": kind, "keepId": str(keep.id), "removeId": "",
		"deadIndex": dead_index, "stepsBefore": int(keep_facts.get("steps", 0)),
		"stepsAfter": steps_after, "overflowLost": 0, "replacesIdentity": true,
		"summary": summary, "patch": patch})


## ── 合法性与错误映射 ────────────────────────────────────────────────────

static func _ground_legal(context: Dictionary, state: Dictionary, kind: String,
		keep_facts: Dictionary, remove_facts: Dictionary) -> bool:
	if not _reinforcement_now(context, state):
		return false
	if kind == KIND_MULTI:
		return Consolidation.multi_step_plan(keep_facts, remove_facts).get("ok", false) \
			and _veto(context, kind, keep_facts, remove_facts) == ""
	if _veto(context, kind, keep_facts, remove_facts) != "":
		return false
	return Consolidation.formation_exchange_rejection(keep_facts, remove_facts) == ""


static func _aircraft_legal(context: Dictionary, keep_facts: Dictionary, remove_facts: Dictionary) -> bool:
	var plan := Consolidation.aircraft_plan(keep_facts, remove_facts)
	return plan.get("ok", false) and _veto(context, KIND_AIRCRAFT, keep_facts, remove_facts) == ""


static func _formation_is_empty(facts: Dictionary) -> bool:
	var value: Variant = facts.get("formation_id", null)
	return value == null or str(value) == ""


static func _display_name(facts: Dictionary) -> String:
	var identity: Dictionary = facts.get("identity", {}) if facts.get("identity", {}) is Dictionary else {}
	var name_value := str(identity.get("name", ""))
	return name_value if name_value != "" else str(facts.get("id", ""))


static func _formation_text(facts: Dictionary) -> String:
	var value: Variant = facts.get("formation_id", null)
	return str(value) if value != null and str(value) != "" else "独立"


static func _criteria_failure(reason: String) -> Dictionary:
	var message := "该单位不能整编"
	match reason:
		"same-unit":
			message = "不能与自身合并"
		"different-location":
			message = "合并单位必须在同一格"
		"different-printed-faces", "missing-printed-face":
			message = "两单位两面印值不相同"
		"not-a-multi-step-unit":
			message = "仅多军力单位可合并"
		"invalid-current-steps":
			message = "单位当前军力不合法"
		"unit-is-disorganized":
			message = "DG 单位不能合并"
		"internal-stocks-low-or-exhausted":
			message = "部队储备低下或耗尽的单位不能合并"
		"replacement-is-not-a-formation-member":
			message = "死亡堆替换单位须属多单位编队"
		"same-formation":
			message = "替换单位须属不同编队"
		"incompatible-transport-role":
			message = "编内卡车只能换编内卡车"
		"unverified-or-excess-transport-cargo":
			message = "卡车载货状态无法核实或超过容量"
		"aircraft-is-not-reduced":
			message = "飞机须为减损状态"
		"missing-aircraft-facts":
			message = "飞机缺少型号或状态"
		"different-aircraft-status":
			message = "两架飞机激活状态不同"
		"different-aircraft-type-or-values":
			message = "两架飞机型号或印值不同"
	var code := "action:consolidate-" + (reason if reason != "" else "refused")
	return Result.failure(code, message)