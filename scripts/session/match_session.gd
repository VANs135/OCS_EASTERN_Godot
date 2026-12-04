extends RefCounted

## 斯摩棱斯克会话适配器：把 Match 的开局、预览和命令收进与第三冬 LocalSession 相同的形状。
## 首批只接两作共有的推进、翻面、供油和移动；补给、战斗等窗口仍由盘面直接调用 Match，后续再扩契约。

const Match := preload("res://works/smolensk/runtime/match.gd")
const Result := preload("res://scripts/core/result.gd")

var _game: RefCounted
var _revision := 0
var _shown: Dictionary = {}


static func open(seed: int, scenario_id := "") -> Dictionary:
	var opened := Match.start(seed, scenario_id)
	if not opened.ok:
		return opened
	var session: RefCounted = (load("res://scripts/session/match_session.gd") as GDScript).new()
	session._game = opened.value
	session._shown = session.project()
	return Result.success(session)


func revision() -> int:
	return _revision


func state() -> Dictionary:
	return _game.state


func view() -> Dictionary:
	return _shown


func plan(unit_id: String) -> Dictionary:
	return _game.move_plan(unit_id)


func payment_sources(unit_id: String, amount: int) -> Array:
	return _game.payment_sources(_game.state.units.get(unit_id, {}), amount)


## 与 LocalSession 同形：view/ready 返回投影，command 执行一条动作后回新投影。
func dispatch(request: Dictionary) -> Dictionary:
	var kind := str(request.get("kind", ""))
	if kind == "ready":
		kind = "view"
	if kind == "view":
		return Result.success(_shown)
	if request.has("revision") and int(request.revision) != _revision:
		return Result.failure("stale_revision", "局面已更新，请重新选择")
	if kind != "command":
		return Result.failure("invalid_request", "无法识别此操作")
	var action: Variant = request.get("action")
	if not action is Dictionary or not action.get("type") is String:
		return Result.failure("invalid_command_action", "无法识别此操作")
	var done := _run(action)
	if not done.ok:
		return done
	_revision += 1
	_shown = project()
	return Result.success(_shown)


func _run(action: Dictionary) -> Dictionary:
	var unit_id := str(action.get("unitId", ""))
	match str(action.type):
		"advance":
			return _game.advance()
		"flip":
			return _game.flip_unit(unit_id)
		"fuel":
			return _game.fuel_unit(unit_id, str(action.get("source", "")))
		"move":
			return _game.move_unit(unit_id, str(action.get("target", "")))
		_:
			return Result.failure("invalid_command_action", "首批会话未接此操作")


func project() -> Dictionary:
	var state: Dictionary = _game.state
	var units: Array = []
	for id: String in state.units:
		var unit: Dictionary = state.units[id]
		units.append({"id": id, "name": str(unit.get("name", "")), "side": str(unit.get("side", "")),
			"definitionId": str(unit.get("definitionId", "")),
			"hex": str(unit.get("hex", "")), "kind": str(unit.get("kind", "")),
			"mode": str(unit.get("mode", "combat")), "steps": int(unit.get("steps", 0)),
			"allowance": float(unit.get("allowance", 0)), "spent": float(state.spent.get(id, 0)),
			"disorganized": bool(unit.get("disorganized", false)),
			"reserve": bool(unit.get("reserve", false)), "exploit": bool(unit.get("exploit", false))})
	return {
		"session": "smolensk", "scenarioId": str(_game.scenario.get("scenarioId", "")),
		"revision": _revision, "phase": str(state.phase), "phasing": str(state.phasing),
		"actor": _game.actor(), "turn": int(state.get("turn", 1)), "date": str(_game.board.date),
		"outcome": str(state.outcome), "pending": state.pending.duplicate(true),
		"units": units, "dumps": state.dumps.duplicate(true),
		"supplyCaches": state.get("supplyCaches", {}).duplicate(true),
		"history": state.history.slice(maxi(0, state.history.size() - 20)),
		"commands": ["advance", "flip", "fuel", "move"],
	}
