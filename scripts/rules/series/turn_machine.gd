extends RefCounted

## OCS §2.1–§2.3、§7.0。通规维护布设交接与玩家回合的阶段转换。
## 作品结算阶段义务，传入剧本规定的布设次序和单玩家回合例外。
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Initiative := preload("res://scripts/rules/series/initiative.gd")
const Result := preload("res://scripts/core/result.gd")


static func actor(state: Dictionary) -> String:
	if state.get("kind") == "setup":
		return str(state.get("setupSide", ""))
	if state.get("kind") == "opening-first":
		return str(state.get("firstChooser", ""))
	var cursor: Dictionary = state.get("cursor", {})
	if state.get("kind") == "playing" and Phase.is_phase(str(cursor.get("phase", ""))):
		return Phase.conducted_by(cursor.phase, cursor.phasing)
	return ""


## OCS §8.1：记录阶段开始时各在场单位的所在格，突袭判定据此要求同堆。
static func snapshot_origins(state: Dictionary) -> void:
	var origins := {}
	var units: Variant = state.get("units", {})
	if units is Dictionary:
		for raw_id: Variant in (units as Dictionary):
			var unit: Variant = (units as Dictionary)[raw_id]
			if unit is Dictionary and str((unit as Dictionary).get("hex", "")) != "":
				origins[str(raw_id)] = str((unit as Dictionary).get("hex", ""))
	state["phaseStartOrigins"] = origins


static func confirm_setup(state: Dictionary, side: String, obligations_open: bool) -> Dictionary:
	if state.get("kind") != "setup" or actor(state) != side or Phase.other_side(side).is_empty():
		return Result.failure("setup:actor", "当前由另一方布设")
	if obligations_open:
		return Result.failure("setup:pending", "请先结清本方的初设要求")
	var confirmed: Array = state.get("setupConfirmed", []).duplicate()
	confirmed.append(side)
	if confirmed.size() == 1:
		return Result.success(state.merged({"setupSide": Phase.other_side(side), "setupConfirmed": confirmed}, true))
	var kind := "opening-first" if not str(state.get("firstChooser", "")).is_empty() else "playing"
	var next_state: Dictionary = state.merged({"kind": kind, "setupSide": "", "setupConfirmed": confirmed}, true)
	if kind == "playing":
		snapshot_origins(next_state)
	return Result.success(next_state)


static func choose_opening_first(state: Dictionary, side: String, choice: String) -> Dictionary:
	if state.get("kind") != "opening-first" or actor(state) != side:
		return Result.failure("turn:first-actor", "当前未轮到本方选择开局先后")
	var first := Initiative.first_player(side, choice)
	if first.is_empty():
		return Result.failure("turn:first-choice", "请选择本方先手或后手")
	var next_state: Dictionary = state.merged({"kind": "playing", "cursor": Phase.player_turn_start(first)}, true)
	snapshot_origins(next_state)
	return Result.success(next_state)


## 返回下一阶段、玩家交接或回合终点。预回合与判胜由作品接手。
static func advance(cursor: Dictionary, side: String, single_player_turn := false,
		skip_empty_reinforcement := false, skip_reaction := false) -> Dictionary:
	var phase := str(cursor.get("phase", ""))
	var phasing := str(cursor.get("phasing", ""))
	var first := str(cursor.get("first", ""))
	if not Phase.is_phase(phase) or Phase.other_side(phasing).is_empty() or Phase.other_side(first).is_empty() \
			or not Phase.conducted_by_actor(phase, phasing, side):
		return Result.failure("turn:actor", "当前阶段不能由该方结束")
	if Phase.turn_ends_after(phase) and (single_player_turn or first != phasing):
		return Result.success({"kind": "turn-end"})
	var next := Phase.advance_cursor(cursor, side)
	if skip_empty_reinforcement and next.phase == Phase.REINFORCEMENT:
		next.phase = Phase.next_phase(Phase.REINFORCEMENT)
	if skip_reaction and next.phase == Phase.REACTION:
		next.phase = Phase.next_phase(Phase.REACTION)
	return Result.success({"kind": "handoff" if next.phasing != phasing else "phase", "cursor": next})


## 跳过指定阶段序列（例如专规或事件声明的同步回合），仍按阶段执行者逐段交接。
static func advance_skipping(cursor: Dictionary, side: String, single_player_turn: bool,
		skip_phases: Array) -> Dictionary:
	var next := advance(cursor, side, single_player_turn)
	if not next.ok:
		return next
	var skipped := {}
	for raw: Variant in skip_phases:
		skipped[str(raw)] = true
	if skipped.is_empty():
		return next
	while str(next.value.get("kind", "")) in ["handoff", "phase"]:
		var row: Dictionary = next.value.cursor
		var phase := str(row.get("phase", ""))
		if not skipped.has(phase):
			break
		var phasing := str(row.get("phasing", ""))
		var acting := Phase.conducted_by(phase, phasing)
		var advanced := advance(row, acting, single_player_turn)
		if not advanced.ok:
			break
		next = advanced
	return next
