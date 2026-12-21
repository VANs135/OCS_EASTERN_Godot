extends RefCounted

## L1 通规动作：§12.8e 突围（Movement Phase 的 Breakout Segment，只读 context 返回 patch）。
## 资格与路径/距补给事实由作品层经 `context.breakoutFacts` 回调注入；本文件不引用作品。
## 掷骰：1d6 + 断补首回合 1；≥5 成功（从盘面移出，按再掷 1d6 的回合数记入 `state.breakoutReturns`
## 作为增援返场，保留军力损失标记），失败进死亡堆。

const Result := preload("res://scripts/core/result.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const Breakout := preload("res://scripts/rules/series/breakout.gd")
const Rolls := preload("res://scripts/rules/series/combat_rolls.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")

const FIRST_TURN_DRM := 1
const SUCCESS_MIN := 5


static func _code(context: Dictionary, key: String) -> String:
	var cb: Variant = context.get("actionErrorCode", null)
	if cb is Callable and (cb as Callable).is_valid():
		return str((cb as Callable).call(key))
	return "series:" + key


## 作品层注入事实；缺省时只按单位自身字段推导（无法得知追溯补给时视为断补）。
static func facts_of(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit: Dictionary = Support.unit_by_id(state, unit_id)
	var cb: Variant = context.get("breakoutFacts", null)
	if cb is Callable and (cb as Callable).is_valid():
		var value: Variant = (cb as Callable).call(unit_id, unit)
		if value is Dictionary:
			return value
	var first_turn: bool = bool(unit.get("firstTurnOutOfSupply", unit.get("isFirstTurnOutOfSupply", false)))
	if int(unit.get("outOfSupplyTurns", 0)) == 1:
		first_turn = true
	return {
		"hasTraceSupply": bool(unit.get("hasTraceSupply", unit.get("inSupply", false))),
		"isFirstTurnOutOfSupply": first_turn,
		"isCombatUnit": bool(unit.get("combat", false)),
		"isTransportPoint": Support.is_transport_point(context, unit),
		"baseMA": float(unit.get("baseMA", unit.get("printedMA", unit.get("MA", 0)))),
		"hasPathToSuppliedUnit": bool(unit.get("hasPathToSuppliedUnit", false)),
		"within15HexesOfSuppliedUnit": bool(unit.get("within15HexesOfSuppliedUnit", false)),
		"moveClass": str(unit.get("mobility", "")),
		"pathHasUnnegatedEZOC": bool(unit.get("pathHasUnnegatedEZOC", false)),
	}


## 只读资格查询：返回 {ok, value:{eligible, facts, drm, phase}}，不消耗骰子。
static func eligibility(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	if str(state.get("phase", "")) != PhaseOrder.MOVEMENT:
		return Result.failure(_code(context, "breakout-phase"), "突围只在移动阶段进行")
	var unit: Dictionary = Support.unit_by_id(state, unit_id)
	if unit.is_empty() or str(unit.get("hex", "")) == "":
		return Result.failure(_code(context, "breakout-unit"), "突围单位不在盘面")
	var actor := str(context.get("actor", state.get("actor", state.get("phasing", ""))))
	if actor != "" and str(unit.get("side", "")) != actor:
		return Result.failure(_code(context, "breakout-side"), "只能让行动方单位突围")
	var facts := facts_of(context, unit_id)
	var eligible := Breakout.can_attempt(facts)
	var first_turn := bool(facts.get("isFirstTurnOutOfSupply", false))
	return Result.success({"eligible": eligible, "facts": facts,
		"drm": FIRST_TURN_DRM if first_turn else 0, "phase": str(state.phase)})


## 执行一次突围尝试；offer 可回放骰面（{"breakout":[...],"return":[...]}），缺省推进 state.rng。
## 返回 {patch, roll, total, success, returnTurns, returnTurn}。
static func plan(context: Dictionary, unit_id: String, offer: Dictionary = {}) -> Dictionary:
	var state := Support.state_of(context)
	var pending: Variant = state.get("pending", {})
	if not (pending is Dictionary and (pending as Dictionary).is_empty()):
		return Result.failure(_code(context, "breakout-pending"), "先完成当前结算")
	var eligible := eligibility(context, unit_id)
	if not eligible.ok:
		return eligible
	if not bool(eligible.value.eligible):
		return Result.failure(_code(context, "breakout-ineligible"), "该单位不满足 12.8e 突围资格")
	var unit: Dictionary = Support.unit_by_id(state, unit_id)
	var rolls := Rolls.new(_dict(state.get("rng", {})), offer)
	var die := rolls.one({"kind": "breakout"})
	if rolls.failed():
		return rolls.error
	var total := die + int(eligible.value.drm)
	var success := total >= SUCCESS_MIN
	var work := state.duplicate(true)
	var return_turns: Array = []
	var return_turn := 0
	if success:
		var delay := rolls.one({"kind": "return"})
		if rolls.failed():
			return rolls.error
		return_turn = int(work.get("turn", 1)) + delay
		return_turns.append(return_turn)
		var returns: Variant = work.get("breakoutReturns", [])
		if not returns is Array:
			returns = []
		var returning: Dictionary = unit.duplicate(true)
		returning["returnTurn"] = return_turn
		returning["returnDelay"] = delay
		returning["dead"] = false
		returning.erase("hex")
		(returns as Array).append(returning)
		work["breakoutReturns"] = returns
	else:
		var dead: Variant = work.get("deadPile", [])
		if not dead is Array:
			dead = []
		var fallen: Dictionary = unit.duplicate(true)
		fallen["destroyedByBreakout"] = true
		(dead as Array).append(fallen)
		work["deadPile"] = dead
	var patch := Support.base_patch()
	patch.unitRemoves = [unit_id]
	(patch.stateSets as Dictionary)["rng"] = rolls.rng
	(patch.stateSets as Dictionary)["deadPile"] = work.get("deadPile", state.get("deadPile", []))
	(patch.stateSets as Dictionary)["breakoutReturns"] = work.get("breakoutReturns", state.get("breakoutReturns", []))
	patch.logs = ["%s 突围%s（1d6=%d%s）" % [unit_id, "成功" if success else "失败", die,
		" + 1" if int(eligible.value.drm) > 0 else ""]]
	return Result.success({"patch": patch, "roll": die, "total": total, "success": success,
		"returnTurns": return_turns, "returnTurn": return_turn})


## 将到期返场单位取出（供作品层在增援阶段作为增援落位）；返回 {patch, returning}。
static func collect_returns(context: Dictionary) -> Dictionary:
	var state := Support.state_of(context)
	var returns: Array = _array(state.get("breakoutReturns", []))
	var current_turn := int(state.get("turn", 1))
	var due: Array = []
	var remain: Array = []
	for row: Variant in returns:
		if row is Dictionary and int((row as Dictionary).get("returnTurn", 0)) <= current_turn:
			due.append((row as Dictionary).duplicate(true))
		else:
			remain.append(row)
	if due.is_empty():
		return Result.success({"patch": Support.base_patch(), "returning": []})
	var patch := Support.base_patch()
	(patch.stateSets as Dictionary)["breakoutReturns"] = remain
	patch.logs = ["突围返场 %d 枚" % due.size()]
	return Result.success({"patch": patch, "returning": due})


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []