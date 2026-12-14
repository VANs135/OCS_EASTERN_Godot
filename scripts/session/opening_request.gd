extends RefCounted

## 显式开局请求：菜单把作品、剧本、模式、席位、种子和续档选择一次性交给对局。
## AppState 只做传递；环境变量仍留给命令行调试与旧入口，读取方优先使用本请求。

const WorksCatalog := preload("res://scripts/session/works_catalog.gd")
const Result := preload("res://scripts/core/result.gd")


static func make(entry: Dictionary, mode_id := "solo", seat := "", seed := 0, resume_path := "",
		optional_rules: Array = []) -> Dictionary:
	return {
		"workId": str(entry.get("workId", "")),
		"scenarioId": str(entry.get("scenarioId", "")),
		"number": int(entry.get("number", 0)),
		"title": str(entry.get("title", "")),
		"modeId": mode_id,
		"seat": seat,
		"seed": int(seed),
		"resumePath": resume_path,
		"dataPack": str(entry.get("dataPack", "")),
		"scene": str(entry.get("scene", "")),
		"entry": str(entry.get("entry", "native")),
		"save": str(entry.get("save", "")),
		"optionalRules": optional_rules.duplicate(),
	}


static func validate(request: Dictionary) -> Dictionary:
	var scenario_id := str(request.get("scenarioId", ""))
	if scenario_id.is_empty():
		return Result.failure("opening:scenario", "开局请求没有剧本键")
	var entry := WorksCatalog.scenario(scenario_id)
	if entry.is_empty():
		return Result.failure("opening:scenario", "剧本 %s 不在作品目录里" % scenario_id)
	if str(request.get("workId", "")) != str(entry.workId):
		return Result.failure("opening:work", "剧本 %s 不属于作品 %s" % [scenario_id, str(request.workId)])
	if str(entry.status) == "locked":
		return Result.failure("opening:locked", "剧本 %s 尚未开放入口" % scenario_id)
	var mode_id := str(request.get("modeId", "solo"))
	if not (entry.modes as Array).has(mode_id):
		return Result.failure("opening:mode", "剧本 %s 不支持模式 %s" % [scenario_id, mode_id])
	var optional: Variant = request.get("optionalRules", [])
	if not optional is Array:
		return Result.failure("opening:optional", "开局请求的可选规则须为列表")
	for rule: Variant in (optional as Array):
		if not rule is String or (rule as String).is_empty():
			return Result.failure("opening:optional", "可选规则号须为非空字符串")
	return Result.success(request)


## 把请求写进 AppState；旧字段同步，盘面和桥仍可只读 scenario_id。
static func apply(state: Node, request: Dictionary) -> void:
	if state == null:
		return
	state.opening = request.duplicate(true)
	state.work_id = str(request.get("workId", ""))
	state.scenario_id = str(request.get("scenarioId", ""))
	state.mode_id = str(request.get("modeId", "solo"))
	state.scenario_label = "%02d · %s" % [int(request.get("number", 0)),
		str(request.get("title", state.scenario_id))]


static func from_app_state(state: Node) -> Dictionary:
	if state == null:
		return {}
	var stored: Variant = state.opening
	if stored is Dictionary and not (stored as Dictionary).is_empty():
		return (stored as Dictionary).duplicate(true)
	if not str(state.scenario_id).is_empty():
		return {"workId": str(state.work_id), "scenarioId": str(state.scenario_id),
			"modeId": str(state.mode_id), "seed": 0, "resumePath": ""}
	return {}
