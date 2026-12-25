extends RefCounted

## 条款：§2.1–§2.3、§7.0、§11.0（通规阶段交接与全阶段收口）。
## 只编排通规回合状态机与阶段切换；作品未接线阶段不再返回专用 phase-unwired。

const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Turn := preload("res://scripts/rules/series/turn_machine.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")


## 把扁平状态同步成动作规划器读取的 phase/phasing/actor 镜像字段。
static func sync_cursor(state: Dictionary) -> void:
	var cursor: Dictionary = state.get("cursor", {})
	state["phase"] = str(cursor.get("phase", ""))
	state["phasing"] = str(cursor.get("phasing", ""))
	state["actor"] = Turn.actor(state)


## 本阶段完成后是否还有未结算窗口。
static func can_close(state: Dictionary) -> Dictionary:
	var pending: Variant = state.get("pending", {})
	if pending is Dictionary and not (pending as Dictionary).is_empty():
		var kind := str((pending as Dictionary).get("kind", "combat"))
		return Result.failure("series:phase-pending", "当前有待结算的%s，不能结束阶段" % kind)
	return Result.success(null)


## 收口当前阶段：阶段内交接、玩家交接或回合终点。
## hooks.onTurnEnd(state) 由作品处理回合日期/天气/到达；hooks.onPhase(state, phase) 在切换后调用。
## hooks.singlePlayerTurn（bool）为真时按剧本规定本回合只有先手方行动：先手方清理阶段后直接回合结束。
static func finish_phase(state: Dictionary, side: String, hooks: Dictionary = {}) -> Dictionary:
	var open := can_close(state)
	if not open.ok:
		return open
	var previous := str(state.get("cursor", {}).get("phase", ""))
	var raw_skip: Variant = hooks.get("skipPhases", [])
	var skip_phases: Array = raw_skip if raw_skip is Array else []
	var next := Turn.advance_skipping(state.cursor, side,
		bool(hooks.get("singlePlayerTurn", false)), skip_phases)
	if not next.ok:
		return next
	var kind := str(next.value.get("kind", ""))
	if kind == "turn-end":
		state["turn"] = int(state.get("turn", 1)) + 1
		var on_turn_end: Variant = hooks.get("onTurnEnd", null)
		if on_turn_end is Callable and (on_turn_end as Callable).is_valid():
			var hooked: Variant = (on_turn_end as Callable).call(state)
			if hooked is Dictionary and not (hooked as Dictionary).get("ok", true):
				return hooked
		var first := str(state.get("cursor", {}).get("first", ""))
		state["cursor"] = Phase.player_turn_start(first)
		state["cursor"]["turn"] = state["turn"]
		_clear_phase_flags(state, true)
	else:
		state["cursor"] = next.value.cursor
		state["cursor"]["turn"] = int(state.get("turn", 1))
		_clear_phase_flags(state, false)
	sync_cursor(state)
	var on_phase: Variant = hooks.get("onPhase", null)
	if on_phase is Callable and (on_phase as Callable).is_valid():
		var changed: Variant = (on_phase as Callable).call(state, previous)
		if changed is Dictionary and not (changed as Dictionary).get("ok", true):
			return changed
	Turn.snapshot_origins(state)
	return Result.success({"state": state, "kind": kind, "phase": str(state.cursor.get("phase", "")),
		"actor": Turn.actor(state), "turn": int(state.get("turn", 1))})


static func _clear_phase_flags(state: Dictionary, turn_end: bool) -> void:
	state["pending"] = {}
	state["spent"] = {}
	state["attacked"] = {}
	state["barraged"] = {}
	state["phaseStartOrigins"] = {}
	state["combatPreview"] = {}
	state["railConvertedThisPhase"] = {}
	state["railConvertedByUnitThisPhase"] = {}
	state["convertedRailHexesThisPhase"] = []
	state["railRepairLeapfrog"] = {}
	## 20.0a/20.0d：拆分/吸收窗口只属于当前阶段，阶段交接必须关闭，不能残留到下一阶段。
	state.erase("breakdownWindow")
	state.erase("supplySummary")
	## §12.5c-C：单枚/编队油只在本阶段有效，交接后清掉过期阶段戳（保留无戳批量油）。
	Fuel.clear_expired_phase_fuel(state)
	if not turn_end:
		return
	state["turnStartOrigins"] = {}
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_id: Variant in units:
		if units[raw_id] is Dictionary:
			(units[raw_id] as Dictionary).erase("released")
			(units[raw_id] as Dictionary).erase("lastAttack")