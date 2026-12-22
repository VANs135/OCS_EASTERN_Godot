extends RefCounted

## L1 通规动作：§20.0–§20.0g 拆分单位创建 / 吸收。
## 只读 context.state 返回 patch；各作品通过 context 注入池数量、拆分算子模板与锁定否决。
## 20.0a 创建时机：startMove / advanceAfterCombat / retreatAfterCombat（专规可选 setupWiggle 可加）。
## 20.0d 吸收时机：segmentEnd（任何阶段结束时）。

const Result := preload("res://scripts/core/result.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")

const CREATE_TIMINGS := ["startMove", "advanceAfterCombat", "retreatAfterCombat"]
const ABSORB_TIMINGS := ["segmentEnd"]


## 20.0 / 20.0a–c / 20.0g + 作品否决：可否由 parent 拆出 1 个拆分单位。
static func plan_create(context: Dictionary, parent_id: String, timing: String,
		breakdown := {}, count := 1) -> Dictionary:
	var state := Support.state_of(context)
	var parent: Dictionary = Support.unit_by_id(state, parent_id)
	if parent.is_empty():
		return Result.failure("action:breakdown-parent", "找不到要拆分的单位")
	var side := str(parent.get("side", context.get("actor", "")))
	var active_side := str(context.get("breakdownActor", context.get("actor", side)))
	if side != active_side:
		return Result.failure("action:breakdown-side", "只能拆出本方单位")
	if not parent.get("combat", true) or str(parent.get("kind", "")) == "aircraft":
		return Result.failure("action:breakdown-kind", "只有地面多军力战斗单位可拆分")
	var parent_facts := _facts(context, parent)
	if str(parent_facts.get("classKind", "other")) != "other":
		return Result.failure("action:breakdown-armor", "20.0：装甲或机械化多军力单位不能创建拆分单位")
	if timing not in CREATE_TIMINGS:
		return Result.failure("action:breakdown-timing", "20.0a：只有开始移动、战后推进或战后撤退时可拆分")
	var veto := _callable(context, "breakdownVeto")
	if veto.is_valid():
		var refusal: Variant = veto.call(parent_id, timing)
		if refusal is Dictionary:
			return Result.failure(str(refusal.get("code", "action:breakdown-veto")),
				str(refusal.get("message", "专规拒绝本次拆分")))
	var amount := maxi(1, count)
	if int(parent.get("steps", 0)) - amount < 1:
		return Result.failure("action:breakdown-last-step", "20.0：最后一点军力不能创建拆分单位")
	var template: Dictionary = breakdown if breakdown is Dictionary else {}
	var b_parent := _facts(context, parent)
	var template_ar := int(b_parent.get("ar", 0))
	if template.is_empty():
		var template_cb := _callable(context, "breakdownTemplate")
		if template_cb.is_valid():
			var made: Variant = template_cb.call(parent, template_ar)
			if made is Dictionary:
				template = made
	if template.is_empty():
		return Result.failure("action:breakdown-template", "没有可用的拆分单位模板")
	var b_child := _facts(context, template, parent)
	if int(b_child.get("ar", 0)) > int(b_parent.get("ar", 0)):
		return Result.failure("action:breakdown-ar", "20.0b：只能创建 AR 小于等于母单位的拆分单位")
	if not _same_state(b_parent, b_child):
		return Result.failure("action:breakdown-state", "20.0c：拆分单位的标记与模式必须与母单位相同")
	var pool := _pool_count(context, side, int(b_child.get("ar", 0)), template)
	if pool < amount:
		return Result.failure("action:breakdown-pool", "20.0g：同国籍拆分单位池不足（%d < %d）" % [pool, amount])
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	var target: Dictionary = Support.unit_by_id(work, parent_id)
	target["steps"] = int(target.get("steps", 0)) - amount
	target["stepsLost"] = int(target.get("stepsLost", 0)) + amount
	if bool(target.get("reduced", false)) and int(target["steps"]) >= int(target.get("printedSteps", target["steps"])):
		target["reduced"] = false
	touched[parent_id] = true
	var created: Array = []
	var units: Dictionary = work.get("units", {})
	var serial := int((work.get("breakdownSerial", {}) as Dictionary).get(side, 0))
	for index in amount:
		serial += 1
		var child_id := "breakdown:%s:%d" % [side, serial]
		var child := _make_child(template, parent, child_id)
		units[child_id] = child
		touched[child_id] = true
		created.append(child_id)
	work["units"] = units
	if not work.has("breakdownSerial") or not (work["breakdownSerial"] is Dictionary):
		work["breakdownSerial"] = {}
	work["breakdownSerial"][side] = serial
	_pool_set(work, context, side, int(b_child.get("ar", 0)), pool - amount, template)
	var patch := Support.patch_from_work(state, work, touched, ["units", "breakdownPool", "breakdownSerial"])
	patch.logs = ["%s 拆出 %d 个拆分单位（军力 %d → %d）" % [
		str(parent.get("name", parent_id)), amount, int(parent.get("steps", 0)), int(target["steps"])]]
	return Result.success({"patch": patch, "created": created, "parentStepsAfter": int(target["steps"])})


## 20.0d：阶段结束时，与减损多军力单位同格且符合吸收规则的拆分单位清单。
static func absorb_options(context: Dictionary, parent_id: String) -> Array:
	var state := Support.state_of(context)
	var parent: Dictionary = Support.unit_by_id(state, parent_id)
	var out: Array = []
	if parent.is_empty():
		return out
	var parent_facts := _facts(context, parent)
	if str(parent_facts.get("classKind", "other")) != "other":
		return out
	if int(parent.get("steps", 0)) >= int(parent.get("printedSteps", parent.get("steps", 0))):
		return out
	var hex := str(parent.get("hex", ""))
	for raw_id: Variant in (state.get("units", {}) as Dictionary).keys():
		var id := str(raw_id)
		if id == parent_id:
			continue
		var child: Dictionary = Support.unit_by_id(state, id)
		if str(child.get("side", "")) != str(parent.get("side", "")) or str(child.get("hex", "")) != hex:
			continue
		if str(child.get("branch", "")) != "breakdown" and not bool(child.get("breakdown", false)):
			continue
		if int(child.get("steps", 1)) != 1:
			continue
		var child_facts := _facts(context, child)
		if int(child_facts.get("ar", 0)) < int(parent_facts.get("ar", 0)):
			continue
		if not _same_state(parent_facts, child_facts):
			continue
		out.append(id)
	out.sort()
	return out


## 20.0d：吸收一个同格拆分单位（阶段结束时机）。
static func plan_absorb(context: Dictionary, parent_id: String, breakdown_id: String,
		timing := "segmentEnd") -> Dictionary:
	if timing not in ABSORB_TIMINGS:
		return Result.failure("action:breakdown-timing", "20.0d：只有阶段结束时可吸收拆分单位")
	if not absorb_options(context, parent_id).has(breakdown_id):
		return Result.failure("action:breakdown-absorb", "该拆分单位不能由该母单位吸收")
	var state := Support.state_of(context)
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	var parent: Dictionary = Support.unit_by_id(work, parent_id)
	var child: Dictionary = Support.unit_by_id(work, breakdown_id)
	var printed := int(parent.get("printedSteps", parent.get("steps", 1)))
	parent["steps"] = mini(printed, int(parent.get("steps", 0)) + int(child.get("steps", 1)))
	parent["stepsLost"] = maxi(0, printed - int(parent["steps"]))
	if int(parent["steps"]) >= printed:
		parent["reduced"] = false
	touched[parent_id] = true
	(work.get("units", {}) as Dictionary).erase(breakdown_id)
	touched[breakdown_id] = true
	var side := str(parent.get("side", ""))
	var ar := int(_facts(context, child).get("ar", 0))
	_pool_set(work, context, side, ar, _pool_count(context, side, ar, child) + 1, child)
	var patch := Support.patch_from_work(state, work, touched, ["units", "breakdownPool"])
	patch.logs = ["%s 吸收拆分单位（军力 → %d）" % [str(parent.get("name", parent_id)), int(parent["steps"])]]
	return Result.success({"patch": patch, "parentSteps": int(parent["steps"])})


## 20.0d：必须吸收的拆分单位（减损母单位同格有合规拆分单位）。side 为空表示双方。
static func absorb_due(context: Dictionary, side: Variant = null) -> Array:
	var state := Support.state_of(context)
	var all_sides := side is String and str(side) == ""
	var want_side := str(context.get("actor", state.get("phasing", ""))) if side == null else str(side)
	var out: Array = []
	for raw_id: Variant in (state.get("units", {}) as Dictionary).keys():
		var id := str(raw_id)
		var unit: Dictionary = Support.unit_by_id(state, id)
		if not all_sides and str(unit.get("side", "")) != want_side:
			continue
		if not unit.get("combat", true):
			continue
		var choices := absorb_options(context, id)
		if not choices.is_empty():
			out.append({"parent": id, "breakdowns": choices})
	return out


static func _facts(context: Dictionary, view: Dictionary, parent := {}) -> Dictionary:
	var facts: Dictionary = {}
	if context.get("definitions") is Dictionary:
		var definitions: Dictionary = context["definitions"]
		var definition: Variant = definitions.get(str(view.get("definitionId", "")), {})
		if definition is Dictionary:
			var def: Dictionary = definition
			var face := str(view.get("mode", "combat"))
			var factors: Variant = def.get("factors", {})
			var face_factors: Dictionary = {}
			if factors is Dictionary and (factors as Dictionary).get(face) is Dictionary:
				face_factors = factors[face]
			elif factors is Dictionary and (factors as Dictionary).get("combat") is Dictionary:
				face_factors = factors["combat"]
			var classes: Variant = def.get("classes", {})
			var class_kind := str(def.get("classKind", def.get("combatClass", "")))
			if class_kind == "" and classes is Dictionary:
				class_kind = str((classes as Dictionary).get("combatClass", ""))
			if class_kind != "":
				facts["classKind"] = class_kind
			if def.has("ar") or face_factors.has("ar"):
				facts["ar"] = int(def.get("ar", face_factors.get("ar", 0)))
			for key: String in ["dg", "internalStocks", "mode", "nationality"]:
				if def.has(key):
					facts[key] = def[key]
	for raw_key: String in ["classKind", "ar", "dg", "internalStocks", "mode", "nationality"]:
		if view.has(raw_key):
			facts[raw_key] = view[raw_key]
		elif parent.has(raw_key) and not facts.has(raw_key):
			facts[raw_key] = parent[raw_key]
	if str(facts.get("classKind", "")) == "":
		if bool(view.get("breakdown", false)) or str(view.get("branch", "")) == "breakdown":
			facts["classKind"] = "other"
		elif view.has("combatClass"):
			facts["classKind"] = str(view.get("combatClass"))
		else:
			facts["classKind"] = "other"
	if not facts.has("ar"):
		facts["ar"] = int(view.get("ar", 0))
	if not facts.has("dg"):
		facts["dg"] = bool(view.get("dg", false)) or bool(view.get("disorganized", false))
	if not facts.has("internalStocks"):
		facts["internalStocks"] = view.get("internalStocks", null)
	if not facts.has("mode"):
		var mode := str(view.get("mode", "combat"))
		if bool(view.get("reserve", false)):
			mode = "reserve"
		facts["mode"] = mode
	return facts


static func _same_state(a: Dictionary, b: Dictionary) -> bool:
	return bool(a.get("dg", false)) == bool(b.get("dg", false)) \
		and a.get("internalStocks", null) == b.get("internalStocks", null) \
		and str(a.get("mode", "combat")) == str(b.get("mode", "combat"))


static func _pool_key(context: Dictionary, side: String, ar: int, template := {}) -> String:
	var key_cb := _callable(context, "breakdownPoolKey")
	if key_cb.is_valid():
		var picked: Variant = key_cb.call(side, ar, template)
		if picked != null and str(picked) != "":
			return str(picked)
	var explicit := str(template.get("poolKey", ""))
	if explicit != "":
		return explicit
	return str(ar)


static func _pool_count(context: Dictionary, side: String, ar: int, template := {}) -> int:
	var cb := _callable(context, "breakdownPoolFor")
	if cb.is_valid():
		return int(cb.call(side, ar, template))
	var legacy := _callable(context, "breakdownPool")
	if legacy.is_valid():
		return int(legacy.call(side, ar))
	var state := Support.state_of(context)
	var pools: Variant = state.get("breakdownPool", {})
	if pools is Dictionary:
		var side_pool: Variant = pools.get(side, {})
		if side_pool is Dictionary:
			var key := _pool_key(context, side, ar, template)
			if side_pool.has(key):
				return int(side_pool[key])
			if side_pool.has(str(ar)):
				return int(side_pool[str(ar)])
			if side_pool.has(ar):
				return int(side_pool[ar])
	return 0


static func _pool_set(work: Dictionary, context: Dictionary, side: String, ar: int, left: int,
		template := {}) -> void:
	if not work.has("breakdownPool") or not (work["breakdownPool"] is Dictionary):
		work["breakdownPool"] = {}
	var pools: Dictionary = work["breakdownPool"]
	if not pools.has(side) or not (pools[side] is Dictionary):
		pools[side] = {}
	pools[side][_pool_key(context, side, ar, template)] = left


static func _make_child(template: Dictionary, parent: Dictionary, child_id: String) -> Dictionary:
	var child: Dictionary = template.duplicate(true)
	child["id"] = child_id
	child["side"] = str(parent.get("side", ""))
	child["kind"] = "ground"
	child["hex"] = str(parent.get("hex", ""))
	child["branch"] = "breakdown"
	child["breakdown"] = true
	child["steps"] = 1
	child["printedSteps"] = 1
	child["stepsLost"] = 0
	child["printedRe"] = float(child.get("printedRe", 1.0))
	child["combat"] = true
	child["active"] = true
	child["dg"] = bool(parent.get("dg", false)) or bool(parent.get("disorganized", false))
	child["mode"] = str(parent.get("mode", child.get("mode", "combat")))
	child["reserve"] = bool(parent.get("reserve", false))
	if parent.has("internalStocks"):
		child["internalStocks"] = parent["internalStocks"]
	if not child.has("name"):
		child["name"] = "拆分单位"
	child["definitionId"] = str(child.get("definitionId", "Breakdown Rgt"))
	return child


static func _callable(context: Dictionary, key: String) -> Callable:
	var value: Variant = context.get(key, null)
	if value is Callable and (value as Callable).is_valid():
		return value
	return Callable()