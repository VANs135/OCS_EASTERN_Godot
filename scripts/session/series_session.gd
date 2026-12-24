extends RefCounted

## 单机装配入口。各作品提供剧本资料与动作，修订、回执和当前行动方用通规契约。
const Tfb := preload("res://works/tfb/runtime/match.gd")
const Crimea := preload("res://works/crimea/runtime/match.gd")
const Smolensk := preload("res://scripts/session/match_session.gd")
const CommandLog := preload("res://scripts/core/command_log.gd")
const Result := preload("res://scripts/core/result.gd")
const Turn := preload("res://scripts/rules/series/turn_machine.gd")
const Movement := preload("res://scripts/rules/series/ground_movement.gd")

var _record: Dictionary
var _apply: Callable
var _plan: Callable
var _adapter: GDScript
var _game: Dictionary = {}


static func open(work_id: String, scenario_id: String, seed: int, series_options: Dictionary = {},
		optional_rules: Array = []) -> Dictionary:
	if work_id == "smolensk":
		return Smolensk.open(seed, scenario_id)
	var adapter: GDScript
	match work_id:
		"tfb": adapter = Tfb
		"crimea": adapter = Crimea
		_: return Result.failure("series:work", "该作品未登记此会话入口")
	var merged: Dictionary = series_options.duplicate(true)
	for key: Variant in series_options_from_rules(optional_rules):
		merged[key] = true
	var opening: Dictionary = adapter.open(scenario_id, seed, merged, optional_rules)
	if not opening.ok:
		return opening
	var session: RefCounted = (load("res://scripts/session/series_session.gd") as GDScript).new()
	session._record = opening.value.record
	session._apply = Callable(adapter, "apply").bind(opening.value)
	session._plan = Callable(adapter, "plan_movement").bind(opening.value)
	session._adapter = adapter
	session._game = opening.value
	return Result.success(session)


func revision() -> int:
	return _record.revision


## 把选剧本页勾选的规则号转成通规系列可选规则字典；仅登记共享通规选项，本作专有规则号不在此转换。
static func series_options_from_rules(rules: Array) -> Dictionary:
	var options := {}
	for raw: Variant in rules:
		match str(raw):
			"21.2":
				options["proportionalLoss"] = true
			"HR-7":
				options["artilleryFactors"] = true
			"4.2":
				options["jansenFuel"] = true
	return options


## 作品层 L3 的 L2 投影：按作品目录动态读取，不在共享层写作品分支。
func l2_profile() -> Dictionary:
	var path := "res://works/%s/view/series_projection.gd" % str(_record.state.get("workId", ""))
	if not ResourceLoader.exists(path):
		return {}
	var script: Script = load(path)
	return script.build_profile() if script.has_method("build_profile") else {}


func l2_view() -> Dictionary:
	var path := "res://works/%s/view/series_projection.gd" % str(_record.state.get("workId", ""))
	if not ResourceLoader.exists(path):
		return {}
	var script: Script = load(path)
	if not script.has_method("project"):
		return {}
	return script.project(view(), _record.state, _game)


func record() -> Dictionary:
	return _record.duplicate(true)


func view() -> Dictionary:
	var state: Dictionary = _record.state
	var side := Turn.actor(state)
	return {"session": state.workId, "scenarioId": state.scenarioId, "revision": revision(),
		"actor": side, "phase": state.cursor.phase if state.kind == "playing" else state.kind,
		"movementUnits": state.units.values().filter(
			func(unit: Dictionary) -> bool: return Movement.available(state, side, unit,
				str(state.cursor.phase))).duplicate(true),
		"turn": state.turn, "date": state.date, "state": state.duplicate(true),
		"standardOptions": _adapter.standard_options(state, side, _game) if _adapter != null else {}}


func dispatch(request: Dictionary) -> Dictionary:
	var kind := str(request.get("kind", ""))
	if kind in ["view", "ready"]:
		return Result.success(view())
	if kind == "plan-movement":
		return _plan.call(_record.state, Turn.actor(_record.state), str(request.get("unitId", "")))
	if kind != "command":
		return Result.failure("invalid_request", "无法识别此操作")
	var seat := str(request.get("seat", Turn.actor(_record.state)))
	var command := {"id": request.get("id", "local:%d" % revision()),
		"expectedRevision": request.get("revision", revision()), "action": request.get("action")}
	var accepted := CommandLog.accept_command(_record, seat, command, _apply)
	if not accepted.ok:
		return accepted
	_record = accepted.value.record
	return Result.success(view())
