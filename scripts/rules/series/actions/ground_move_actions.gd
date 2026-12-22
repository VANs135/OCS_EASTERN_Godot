extends RefCounted

## L1 通规动作：按 ground_movement.gd 判据规划一次普通地面移动（OCS §4.5、§5.7、§6.1、§6.2、§12.5），
## 返回 patch 供使用 groundActivity / groundMoves 账本的作品运行时落盘。
## 只读 state；可达性、抵消锁、燃油、战略模式与补给追溯判定全部交给 L1 判据。

const Result := preload("res://scripts/core/result.gd")
const Movement := preload("res://scripts/rules/series/ground_movement.gd")
const Activity := preload("res://scripts/rules/series/ground_activity.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")


static func plan_move(state: Dictionary, side: String, unit_id: String, target: String, board: Dictionary,
		phase: String = "") -> Dictionary:
	var reach := Movement.plan(state, side, unit_id, board,
		phase if phase != "" else str(state.get("cursor", {}).get("phase", "movement")))
	if not reach.ok:
		return reach
	var paths: Dictionary = reach.value.get("paths", {})
	if not paths.has(target):
		var reasons: Dictionary = reach.value.get("blockedReason", {})
		if reasons.has(target):
			return Result.failure(str(reasons[target]), "战略模式必须在有追溯补给的格内结束移动")
		return Result.failure("move:destination", "当前无法移动到该格")
	var path: Array = paths[target]
	var cost: float = float(reach.value.costs[target])
	var unit: Dictionary = state.units[unit_id]
	var work_unit: Dictionary = unit.duplicate(true)
	work_unit["hex"] = target
	if work_unit.get("location") is Dictionary:
		work_unit["location"] = {"kind": "hex", "hex": target}
	var sets := {}
	var neighbors: Dictionary = board.get("neighbors", {}) if board.get("neighbors") is Dictionary else {}
	var negated_now: Array = []
	if UnitModel.normalize_mobility(str(work_unit.get("mobility", ""))) == "wheel":
		negated_now = Zoc.negated_hexes(path, Zoc.enemy_zoc(state.units, side, neighbors),
			state.units, side, unit_id)
	if work_unit.get("attackCapable", false):
		var settlement: Variant = board.get("settlement")
		if settlement is Callable:
			var control: Dictionary = (state.get("control", {}) as Dictionary).duplicate(true)
			for hex: String in path.slice(1):
				if (settlement as Callable).call(hex):
					control[hex] = side
			sets["control"] = control
	var activity := Activity.activity_snapshot(state)
	activity.spent[unit_id] = cost
	if not negated_now.is_empty():
		activity["zocNegated"] = Zoc.merge_negations(activity.get("zocNegated", []), negated_now)
	sets["groundActivity"] = activity
	var history: Array = (state.get("groundMoves", []) as Array).duplicate(true)
	history.append({"unitId": unit_id, "path": path.duplicate(), "cost": cost, "side": side, "turn": state.turn})
	sets["groundMoves"] = history
	var patch := {
		"unitUpserts": {unit_id: work_unit},
		"unitRemoves": [],
		"dumpUpserts": {},
		"dumpRemoves": [],
		"stateSets": sets,
		"logs": ["%s → %s · %s MP" % [str(work_unit.get("name", unit_id)), target, cost]],
	}
	return Result.success({"unitId": unit_id, "target": target, "cost": cost, "path": path, "patch": patch})