extends RefCounted

## TTW SR §2.2b — 航空队 HQ（Luftflotte HQ）。
##
## 注：方面军色带是苏军 Air Army 的归属标识（3.2b）；德军 Luftflotte
## 没有按方面军配属的色带，2.2b 不按色带做任何校验。
##
## 规则要点：
## - 只能位于村庄/城市格或己方基地；
## - 距任一“有补给的苏军战斗单位”至少 10 格；
## - 在本方移动阶段移动；苏军战斗单位进入 10 格内时必须移走；
## - 被攻击时无地面战斗值、不提供 Flak DRM；若单独在格，立即移走；
## - 每局一次，可在 60 格内任意友方格放置补给：基地 2 SP、非基地 1 SP，
##   使用后翻面；该补给不计入补给表所得。
##
## “有补给的苏军战斗单位”沿用战役补给网的 trace 口径；没有地图或补给网时
## 不凭空放行——把现有苏军战斗格都当作威胁，宁可拒绝也不猜。

const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignAirMission := preload("res://works/third-winter/rules/campaign_air_mission.gd")
const CampaignScenarioRules := preload("res://works/third-winter/rules/campaign_scenario_rules.gd")
const Result := preload("res://scripts/core/result.gd")

const KIND := "luftflotte-hq"
const MIN_SOVIET_DISTANCE := 10
const SUPPLY_RANGE := 60
const TOKENS_PER_SP := 4
const TYPE_PLACE_SUPPLY := "place-campaign-luftflotte-supply"


static func _units(state: Dictionary) -> Dictionary:
	var opening: Variant = state.get("opening")
	if opening is Dictionary:
		var nested: Variant = (opening as Dictionary).get("units")
		if nested is Dictionary:
			return nested
	var top: Variant = state.get("units")
	return top if top is Dictionary else {}


static func _graph(data: Dictionary) -> Dictionary:
	var view: Variant = data.get("view")
	if not view is Dictionary:
		return {}
	var graph: Variant = (view as Dictionary).get("mapGraph")
	return graph if graph is Dictionary else {}


static func _neighbors(data: Dictionary) -> Dictionary:
	var neighbors: Variant = _graph(data).get("neighbors")
	return neighbors if neighbors is Dictionary else {}


static func _air_bases(state: Dictionary) -> Array:
	var opening: Variant = state.get("opening")
	if opening is Dictionary:
		var nested: Variant = (opening as Dictionary).get("airBases")
		if nested is Array:
			return nested
	var top: Variant = state.get("airBases")
	return top if top is Array else []


static func hq_units(state: Dictionary) -> Array:
	var result := []
	for raw_id: Variant in _units(state):
		var unit: Dictionary = _units(state)[raw_id]
		if str(unit.get("side", "")) != "axis" or str(unit.get("kind", "")) != KIND:
			continue
		if str(unit.get("hex", "")) == "" or bool(unit.get("deadPile", false)):
			continue
		result.append(unit)
	return result


## 地图格 BFS 距离沿用空中任务模块的四幅拼图实现，避免第二份距离口径。
static func _on_map(data: Dictionary, hex: String) -> bool:
	return hex != "" and _neighbors(data).has(hex)


static func _is_settlement(data: Dictionary, hex: String) -> bool:
	var cities: Variant = _graph(data).get("cities")
	if not cities is Dictionary:
		return false
	var city: Variant = (cities as Dictionary).get(hex)
	if not city is Dictionary:
		return false
	return str((city as Dictionary).get("level", "")) in ["Village", "Minor City", "Major City"]


static func _is_friendly_base(state: Dictionary, side: String, hex: String) -> bool:
	for raw: Variant in _air_bases(state):
		if not raw is Dictionary:
			continue
		var base: Dictionary = raw
		if str(base.get("side", "")) == side and str(base.get("hex", "")) == hex \
				and not bool(base.get("deadPile", false)):
			return true
	return false


static func _enemy_combat_at(state: Dictionary, side: String, hex: String) -> bool:
	for raw_id: Variant in _units(state):
		var unit: Dictionary = _units(state)[raw_id]
		if str(unit.get("side", "")) != side or unit.get("combat") != true:
			continue
		if str(unit.get("hex", "")) == hex:
			return true
	return false


static func _friendly_hex(state: Dictionary, side: String, hex: String) -> bool:
	if _enemy_combat_at(state, "soviet" if side == "axis" else "axis", hex):
		return false
	var opening: Variant = state.get("opening")
	var control: Variant = null
	if opening is Dictionary:
		control = (opening as Dictionary).get("hexControl")
	if not control is Dictionary:
		control = state.get("hexControl")
	if control is Dictionary and (control as Dictionary).has(hex) \
			and str((control as Dictionary)[hex]) != side:
		return false
	return true


## 触发“必须移走”的是任一苏军战斗单位，不论其当前是否有补给。
static func _all_soviet_combat_hexes(state: Dictionary) -> Array:
	var result := []
	for raw_id: Variant in _units(state):
		var unit: Dictionary = _units(state)[raw_id]
		if str(unit.get("side", "")) != "soviet" or unit.get("combat") != true:
			continue
		var hex := str(unit.get("hex", ""))
		if hex != "":
			result.append(hex)
	return result


## 有补给的苏军战斗单位所在格。补给网不可用时退化为全部苏军战斗格；
## 这会让 2.2b 的距离限制更保守，但不会把未知当成安全。
static func _soviet_threats(state: Dictionary, data: Dictionary) -> Array:
	var all_combat := []
	var any := false
	for raw_id: Variant in _units(state):
		var unit: Dictionary = _units(state)[raw_id]
		if str(unit.get("side", "")) != "soviet" or unit.get("combat") != true:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		any = true
		var mobility := str(unit.get("traceDrawMobility", ""))
		if mobility == "":
			mobility = str(unit.get("mobility", "leg"))
		all_combat.append({"hex": hex, "mobility": mobility})
	if not any:
		return []
	if _graph(data).is_empty():
		var fallback := []
		for row: Dictionary in all_combat:
			fallback.append(str(row.get("hex", "")))
		return fallback
	var probe := state
	var opening: Variant = state.get("opening")
	if (not opening is Dictionary) or not ((opening as Dictionary).get("units") is Dictionary):
		probe = state.duplicate(true)
		probe["opening"] = {"units": _units(state), "airBases": _air_bases(state)}
	var entry: Dictionary = CampaignSupply.trace_network_entry(probe, data, "soviet")
	var mobilities := {}
	for row: Dictionary in all_combat:
		mobilities[str(row.get("mobility", "leg"))] = true
	for mobility: String in mobilities:
		CampaignSupply.trace_covers(entry, mobility)
	var network: RefCounted = entry.net
	var result := []
	for row: Dictionary in all_combat:
		var hex := str(row.get("hex", ""))
		if network.has_trace(hex, str(row.get("mobility", "leg"))):
			result.append(hex)
	return result


static func position_error(state: Dictionary, data: Dictionary, side: String, hex: String) -> String:
	return _position_error_with_threats(state, data, side, hex, _soviet_threats(state, data))


static func _position_error_with_threats(state: Dictionary, data: Dictionary, side: String,
		hex: String, threats: Array) -> String:
	if not _on_map(data, hex):
		return "luftflotte_hex"
	if not _is_settlement(data, hex) and not _is_friendly_base(state, side, hex):
		return "luftflotte_terrain"
	if _enemy_combat_at(state, "soviet" if side == "axis" else "axis", hex):
		return "luftflotte_enemy"
	for raw: Variant in threats:
		if CampaignAirMission.distance(data, hex, str(raw), MIN_SOVIET_DISTANCE) < MIN_SOVIET_DISTANCE:
			return "luftflotte_soviet_10"
	return ""


## 2.2b：移动阶段的拾取放置。路径只能是单个目标格；不走普通 MA，也不征地。
static func check_move(state: Dictionary, actor: String, unit_id: String, path: Array,
		data: Dictionary, reaction: bool = false) -> Dictionary:
	if reaction:
		return {"ok": false, "errorCode": "luftflotte_phase", "message": "航空队 HQ 不能反应移动"}
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return {"ok": false, "errorCode": "luftflotte_phase", "message": "航空队 HQ 只能在本方移动阶段移动"}
	var unit: Dictionary = _units(state).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor or str(unit.get("kind", "")) != KIND:
		return {"ok": false, "errorCode": "luftflotte_unit", "message": "请选择本方航空队 HQ"}
	# 07 p.52：A1.30/A2.17 在战区外按正常空军基地对待，但 Luftflotte 4 HQ 不得移动。
	var immobile := CampaignScenarioRules.immobile_error(data, unit)
	if immobile != "":
		return {"ok": false, "errorCode": "movement_scenario_immobile", "message": immobile}
	if path.size() != 1:
		return {"ok": false, "errorCode": "luftflotte_path", "message": "航空队 HQ 直接拾取放置，路径只能有一个格"}
	var target := str(path[0])
	if target == str(unit.get("hex", "")):
		return {"ok": false, "errorCode": "luftflotte_same_hex", "message": "航空队 HQ 已在该格"}
	var moved: Array = (state.get("groundMovement", {}).get("moved", []) as Array)
	if moved.has(unit_id):
		return {"ok": false, "errorCode": "luftflotte_moved", "message": "该航空队 HQ 本阶段已经移动"}
	var error := position_error(state, data, actor, target)
	if error != "":
		return {"ok": false, "errorCode": error, "message": message(error)}
	return {"ok": true, "to": target, "moves": {}, "enemyCombat": {}, "ferryCharges": {},
		"khersonRe": 0.0, "bridgeheadRe": 0.0}


static func apply_move(state: Dictionary, actor: String, unit_id: String, target: String,
		data: Dictionary) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var units := _units(next)
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor or str(unit.get("kind", "")) != KIND:
		return Result.failure("luftflotte_unit", "请选择本方航空队 HQ")
	unit["hex"] = target
	var opening: Variant = next.get("opening")
	if opening is Dictionary:
		(opening as Dictionary)["units"] = units
	else:
		next["units"] = units
	var progress_value: Variant = next.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary else {"moved": []}
	var moved: Array = (progress.get("moved", []) as Array).duplicate()
	if not moved.has(unit_id):
		moved.append(unit_id)
	progress["moved"] = moved
	next["groundMovement"] = progress
	enforce(next, data)
	return Result.success(next)


## 苏军进入 10 格内，或苏军战斗单位进入 HQ 格时，自动拾取到最近的合法格。
## 规则没有给玩家“原地不动”的选项；没有合法格时保持原位并留痕，不销毁。
static func enforce(state: Dictionary, data: Dictionary) -> void:
	var units := _units(state)
	if units.is_empty():
		return
	# 没有盘面上的轴心航空队 HQ 时没有需要检查的单位，先跳过后续扫描。
	var any_luftflotte := false
	for raw_id: Variant in units:
		var probe: Dictionary = units[raw_id]
		if str(probe.get("side", "")) == "axis" and str(probe.get("kind", "")) == KIND \
				and str(probe.get("hex", "")) != "" and not bool(probe.get("deadPile", false)):
			any_luftflotte = true
			break
	if not any_luftflotte:
		return
	var trigger_hexes := _all_soviet_combat_hexes(state)
	var threats_cache: Variant = null
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != "axis" or str(unit.get("kind", "")) != KIND:
			continue
		var origin := str(unit.get("hex", ""))
		if origin == "" or bool(unit.get("deadPile", false)):
			continue
		var must_move := _enemy_combat_at(state, "soviet", origin)
		if not must_move:
			for raw: Variant in trigger_hexes:
				if CampaignAirMission.distance(data, origin, str(raw), MIN_SOVIET_DISTANCE) \
						< MIN_SOVIET_DISTANCE:
					must_move = true
					break
		if not must_move:
			continue
		# 只有真的要迁走时才建苏军补给网核对“有补给的苏军战斗单位”：
		# 01 的航空队 HQ 整局多半距苏军远远超过 10 格，之前的全图 trace（每次 2–20 秒）
		# 全是白算的。
		if threats_cache == null:
			threats_cache = _soviet_threats(state, data)
		var target := _relocation_hex(state, data, origin, threats_cache)
		if target == "":
			var stuck: Array = (state.get("luftflotteStuck", []) as Array).duplicate(true)
			stuck.append({"unit": str(raw_id), "hex": origin, "turn": int(state.get("turn", 1))})
			state["luftflotteStuck"] = stuck
			continue
		unit["hex"] = target
		var log: Array = (state.get("luftflotteDisplacements", []) as Array).duplicate(true)
		log.append({"unit": str(raw_id), "from": origin, "to": target,
			"turn": int(state.get("turn", 1))})
		state["luftflotteDisplacements"] = log


static func _relocation_hex(state: Dictionary, data: Dictionary, origin: String,
		threats: Array) -> String:
	var neighbors := _neighbors(data)
	var frontier: Array = [origin]
	var seen := {origin: true}
	var depth := 0
	while not frontier.is_empty() and depth < SUPPLY_RANGE:
		depth += 1
		var next: Array = []
		for raw: Variant in frontier:
			var at := str(raw)
			for raw_step: Variant in (neighbors.get(at, []) as Array):
				var step := str(raw_step)
				if seen.has(step):
					continue
				seen[step] = true
				next.append(step)
				if _position_error_with_threats(state, data, "axis", step, threats) == "":
					return step
		frontier = next
	return ""


## 2.2b：每局一次，在 60 格内友方格放补给；基地 2 SP、非基地 1 SP。
## 原文只说“每局一次”，没有限定移动阶段；限制为轴心方自己的行动窗口。
## 这不是空军任务，因此不走敌机拦截/EZOC 流程，也不占运输点。
static func place_supply(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if actor != "axis" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("luftflotte_phase", "航空队 HQ 补给只能在轴心方行动时放置")
	var unit_id := str(action.get("unitId", action.get("hqId", "")))
	var units := _units(state)
	if unit_id == "":
		var pool := hq_units(state)
		if pool.size() == 1:
			for raw_id: Variant in units:
				if units[raw_id] == pool[0]:
					unit_id = str(raw_id)
					break
	if unit_id == "":
		return Result.failure("luftflotte_unit", "请选择航空队 HQ")
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor or str(unit.get("kind", "")) != KIND:
		return Result.failure("luftflotte_unit", "请选择本方航空队 HQ")
	if unit.get("spDropUsed") == true or unit.get("flipped") == true:
		return Result.failure("luftflotte_supply_used", "该航空队 HQ 本局已经使用过补给投放")
	var hq_hex := str(unit.get("hex", ""))
	var target := str(action.get("hex", action.get("target", "")))
	if target == "" or not _on_map(data, target):
		return Result.failure("luftflotte_supply_hex", "补给投放目标必须是本图格")
	if CampaignAirMission.distance(data, hq_hex, target, SUPPLY_RANGE + 1) > SUPPLY_RANGE:
		return Result.failure("luftflotte_supply_range", "补给投放目标距航空队 HQ 超过 60 格")
	if not _friendly_hex(state, actor, target):
		return Result.failure("luftflotte_supply_target", "补给投放目标不是友方控制格")
	var at_base := _is_friendly_base(state, actor, target)
	var tokens := (2 if at_base else 1) * TOKENS_PER_SP
	var next: Dictionary = state.duplicate(true)
	var next_unit: Dictionary = _units(next).get(unit_id, {})
	next_unit["spDropUsed"] = true
	next_unit["flipped"] = true
	next_unit["supplyDropHex"] = target
	next_unit["supplyDropTurn"] = int(state.get("turn", 1))
	CampaignSupply.credit_dump(next, "axis", target, tokens)
	var log: Array = (next.get("luftflotteSupplyDrops", []) as Array).duplicate(true)
	log.append({"unit": unit_id, "hex": target, "tokens": tokens,
		"sp": 2 if at_base else 1, "turn": int(state.get("turn", 1))})
	next["luftflotteSupplyDrops"] = log
	return Result.success(next)


static func message(code: String) -> String:
	match code:
		"luftflotte_hex":
			return "航空队 HQ 必须放在本图格"
		"luftflotte_terrain":
			return "航空队 HQ 必须位于村庄/城市格或己方基地"
		"luftflotte_enemy":
			return "航空队 HQ 不能放在敌战斗单位格"
		"luftflotte_soviet_10":
			return "航空队 HQ 距有补给的苏军战斗单位不足 10 格"
		"luftflotte_phase":
			return "航空队 HQ 只能在本方移动阶段移动"
		"luftflotte_path":
			return "航空队 HQ 直接拾取放置，路径只能有一个格"
		"luftflotte_same_hex":
			return "航空队 HQ 已在该格"
		"luftflotte_moved":
			return "该航空队 HQ 本阶段已经移动"
	return "航空队 HQ 操作不合法"
