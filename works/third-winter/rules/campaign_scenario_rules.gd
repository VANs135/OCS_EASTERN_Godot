extends RefCounted

## 剧本专规中只对单个剧本生效、且不属于 5.0a 计分语义的条目。
## 现只接 07「胡贝口袋」：1 Pz A HQ 在轴心移动阶段可转移一次且仅一次，
## 直接放到战区内另一个可卸车格，视作铁路移动（剧本书 p.49）。

const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const Borders := preload("res://works/third-winter/rules/borders.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")

const RULES_PATH := "res://works/third-winter/data/campaign-scenario-rules.json"
const TYPE_RELOCATE_HQ := "relocate-campaign-hq"
## 剧本把「8 Apr 视为第 5 回合进攻」给到某一个可自选的方面军（03 p.22）时，
## 苏军在初设阶段提交一次改选；入口与候选都来自 view.scenario.postureChoice。
const TYPE_CHOOSE_POSTURE := "choose-campaign-posture-front"

static var _document: Dictionary = {}
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var read := JsonFile.read(RULES_PATH)
	if read.ok and read.value.document is Dictionary:
		_document = read.value.document


static func _scenario_id(data: Dictionary) -> String:
	var view: Dictionary = data.get("view", {})
	var scenario: Dictionary = view.get("scenario", {}) if view.get("scenario") is Dictionary else {}
	var id := str(scenario.get("id", ""))
	if id.is_empty():
		id = str(data.get("scenarioId", ""))
	return id


static func relocation(data: Dictionary) -> Dictionary:
	_load()
	var scenarios: Dictionary = _document.get("scenarios", {}) if _document.get("scenarios") is Dictionary else {}
	var entry: Variant = scenarios.get(_scenario_id(data), {})
	if not entry is Dictionary:
		return {}
	var rule: Variant = (entry as Dictionary).get("hqRelocation")
	return rule if rule is Dictionary else {}


## 剧本给苏军空军集团军划的列号分区（08 p.53：2 空军军 ≤s8.xx、5 空军军 ≥s9.xx）。
## 没有登记该条的剧本一律返回空字典，等于不加分区限制。
static func air_army_columns(data: Dictionary) -> Dictionary:
	var rule: Variant = _entry(data).get("airArmyColumns")
	if not rule is Dictionary:
		return {}
	var bounds: Variant = (rule as Dictionary).get("bounds")
	return bounds if bounds is Dictionary else {}


## 按分区判定飞机能否在该格执行任务。返回空字符串表示放行，否则返回拒绝码。
static func air_army_column_refusal(data: Dictionary, army: String, column: int) -> String:
	var bounds := air_army_columns(data)
	if bounds.is_empty() or army == "":
		return ""
	var limit: Variant = bounds.get(army)
	if not limit is Dictionary:
		return ""
	if (limit as Dictionary).has("maxColumn") and column <= int((limit as Dictionary).get("maxColumn")):
		return ""
	if (limit as Dictionary).has("minColumn") and column >= int((limit as Dictionary).get("minColumn")):
		return ""
	return "ttw:air-army-column"


## 方面军 → 空军集团军 配对（08 p.53：「2nd Air Army (1st Ukrainian Front)」「5th Air Army
## (2nd Ukrainian Front)」）。没有登记该条的剧本一律返回空字典。
static func front_air_armies(data: Dictionary) -> Dictionary:
	var rule: Variant = _entry(data).get("airArmyColumns")
	if not rule is Dictionary:
		return {}
	var fronts: Variant = (rule as Dictionary).get("fronts")
	return fronts if fronts is Dictionary else {}


## 该方面军的炮兵弹幕标记能否用在某格：08 不用方面军 HQ，3.4a 的「对应方面军」边界
## 改用同一空军集团军的列号分区。没有登记该条的剧本放行（返回空字符串）。
static func front_column_refusal(data: Dictionary, front: int, hex: String) -> String:
	var army := str(front_air_armies(data).get(str(front), ""))
	if army == "":
		return ""
	return air_army_column_refusal(data, army, HexGrid.column(hex))


## 剧本锁死在地的算子（07 p.52：A1.30/A2.17 在战区外按正常空军基地对待，
## 但 Luftflotte 4 HQ 不得移动）。返回空字符串表示可以动。
static func immobile_error(data: Dictionary, unit: Dictionary) -> String:
	if unit.is_empty():
		return ""
	var entry := _entry(data)
	var rule: Variant = entry.get("immobile")
	if not rule is Dictionary:
		return ""
	var definition := str(unit.get("definition", ""))
	if definition == "":
		return ""
	for raw: Variant in (rule as Dictionary).get("definitions", []):
		if str(raw) == definition:
			return str((rule as Dictionary).get("label", "该算子在本剧本中不得移动"))
	return ""


static func _entry(data: Dictionary) -> Dictionary:
	_load()
	var scenarios: Dictionary = _document.get("scenarios", {}) if _document.get("scenarios") is Dictionary else {}
	var entry: Variant = scenarios.get(_scenario_id(data), {})
	return entry if entry is Dictionary else {}


## 侧栏入口：选中 HQ 且选中一个合法目标格时才给一行，不写说明段落。
static func offer(state: Dictionary, data: Dictionary, selection: Dictionary) -> Dictionary:
	var rule := relocation(data)
	if rule.is_empty():
		return {}
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != str(rule.get("side", "")):
		return {}
	if used(state):
		return {}
	var unit_id := str(selection.get("unitId", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if not _is_relocatable(unit, rule):
		return {}
	var hex := str(selection.get("hex", ""))
	if hex.is_empty() or hex == str(unit.get("hex", "")):
		return {}
	if not _check(state, data, rule, unit, unit_id, hex).ok:
		return {}
	return {"label": "%s → %s" % [str(rule.get("label", "HQ 转移")), hex],
		"action": {"type": TYPE_RELOCATE_HQ, "unitId": unit_id, "hex": hex}}


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var rule := relocation(data)
	if rule.is_empty():
		return Result.failure("ttw_scenario_rule", "本剧本没有 HQ 转移专规")
	if actor != str(rule.get("side", "")):
		return Result.failure("ttw_scenario_rule_side", "只有轴心可以转移该 HQ")
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("ttw_scenario_rule_phase", "HQ 转移只能在轴心移动阶段执行")
	if used(state):
		return Result.failure("ttw_scenario_rule_once", "该 HQ 的一次性转移已经用过")
	var unit_id := str(action.get("unitId", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if not _is_relocatable(unit, rule):
		return Result.failure("ttw_scenario_rule_unit", "只能转移 1 Pz A HQ")
	var hex := str(action.get("hex", ""))
	var checked := _check(state, data, rule, unit, unit_id, hex)
	if not checked.ok:
		return checked
	var next: Dictionary = state.duplicate(true)
	next.opening.units[unit_id]["hex"] = hex
	var specials: Dictionary = next.get("scenarioSpecials", {}) if next.get("scenarioSpecials") is Dictionary else {}
	specials["hqRelocation"] = {"unitId": unit_id, "from": str(unit.get("hex", "")), "to": hex,
		"turn": int(state.get("turn", 1))}
	next["scenarioSpecials"] = specials
	_record_moved(next, unit_id)
	return Result.success(next)


## 一次性标记只落 scenarioSpecials；回合清理不动它，整局只允许一次。
static func used(state: Dictionary) -> bool:
	var specials: Variant = state.get("scenarioSpecials")
	return specials is Dictionary and (specials as Dictionary).has("hqRelocation")


static func _is_relocatable(unit: Dictionary, rule: Dictionary) -> bool:
	if unit.is_empty() or str(unit.get("side", "")) != str(rule.get("side", "")):
		return false
	if str(unit.get("kind", "")) != "hq":
		return false
	return str(unit.get("definition", "")) == str(rule.get("definition", ""))


static func _check(state: Dictionary, data: Dictionary, rule: Dictionary, unit: Dictionary,
		unit_id: String, hex: String) -> Dictionary:
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	if not neighbors.has(hex):
		return Result.failure("ttw_scenario_rule_hex", "目标格不在图上")
	if hex == str(unit.get("hex", "")):
		return Result.failure("ttw_scenario_rule_same", "目标格就是当前格")
	var unload: Dictionary = CampaignSupply.detrainable_hexes(data,
		state.get("opening", {}).get("units", {}))
	if not unload.has(hex):
		return Result.failure("ttw_scenario_rule_unload", "目标格不是可卸车格")
	var bounds: Variant = data.get("view", {}).get("scenario", {}).get("movementBounds")
	if bounds is Dictionary and (bounds as Dictionary).has("northOfRow"):
		if _row(hex) >= int(bounds.northOfRow):
			return Result.failure("ttw_scenario_rule_bound",
				"目标格在剧本北界第 %d 行（含）以北" % int(bounds.northOfRow))
	if bounds is Dictionary and (bounds as Dictionary).has("dnestr"):
		if Borders.is_inside("rumania", hex, data):
			return Result.failure("ttw_scenario_rule_bound", "目标格在德涅斯特河以南")
	if _already_moved(state, unit_id):
		return Result.failure("ttw_scenario_rule_moved", "该 HQ 本阶段已经移动或上车")
	return Result.success(true)


static func _already_moved(state: Dictionary, unit_id: String) -> bool:
	var progress: Variant = state.get("groundMovement")
	if progress is Dictionary and (progress.get("moved", []) as Array).has(unit_id):
		return true
	var rail: Variant = state.get("railTransport")
	if rail is Dictionary:
		for entry: Variant in (rail as Dictionary).get("moved", []):
			if entry is Dictionary and str((entry as Dictionary).get("unitId", "")) == unit_id:
				return true
	return false


static func _record_moved(state: Dictionary, unit_id: String) -> void:
	var progress: Dictionary = state.get("groundMovement", {}) if state.get("groundMovement") is Dictionary else {}
	if not progress.has("moved"):
		progress["moved"] = []
	(progress["moved"] as Array).append(unit_id)
	state["groundMovement"] = progress
	var rail: Dictionary = state.get("railTransport", {}) if state.get("railTransport") is Dictionary else {}
	if not rail.has("moved"):
		rail["moved"] = []
	(rail["moved"] as Array).append({"unitId": unit_id, "cost": 0.0, "special": "hq-relocation"})
	state["railTransport"] = rail


static func _row(hex: String) -> int:
	var pieces := hex.split(".")
	return int(pieces[1]) if pieces.size() == 2 and pieces[1].is_valid_int() else 0


## 剧本级方面军姿态自选：8 Apr 视为第 5 回合进攻，交由玩家在候选方面军中挑一个
## （03 p.22：第 1 乌克兰 + 任一其他方面军）。数据落在 view.scenario.postureChoice。
static func posture_choice(data: Dictionary) -> Dictionary:
	var view: Dictionary = data.get("view", {}) if data.get("view") is Dictionary else {}
	var scenario: Variant = view.get("scenario", {})
	if not scenario is Dictionary:
		return {}
	var rule: Variant = (scenario as Dictionary).get("postureChoice")
	return rule if rule is Dictionary else {}


## 初设阶段侧栏：苏军玩家在候选方面军里改选一个为进攻姿态；当前已是进攻姿态的不重复列。
static func setup_posture_rows(state: Dictionary, data: Dictionary, viewer: String, revision: int) -> Array:
	var rule := posture_choice(data)
	if rule.is_empty():
		return []
	if viewer != str(rule.get("side", "soviet")):
		return []
	var done: Dictionary = state.get("setup", {}).get("done", {}) if state.get("setup") is Dictionary else {}
	if bool(done.get(viewer, false)):
		return []
	var candidates: Array = rule.get("fronts", [])
	var current := _chosen_posture_front(state, candidates)
	var rows := []
	for raw: Variant in candidates:
		var number := int(raw)
		if number == current:
			continue
		rows.append({"key": "action:%d:posture-front-%d" % [revision, number],
			"label": "改选第 %d 方面军为进攻姿态" % number,
			"actions": [{"type": TYPE_CHOOSE_POSTURE, "front": number}]})
	return rows


static func _chosen_posture_front(state: Dictionary, candidates: Array) -> int:
	var fronts: Variant = state.get("campaign", {}).get("fronts", [])
	if not fronts is Array:
		return 0
	for raw: Variant in fronts:
		if not raw is Dictionary:
			continue
		var front: Dictionary = raw
		if candidates.has(int(front.get("front", 0))) and str(front.get("posture", "")) == "offensive":
			return int(front.get("front", 0))
	return 0


static func apply_posture_choice(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var rule := posture_choice(data)
	if rule.is_empty():
		return Result.failure("ttw_scenario_rule", "本剧本没有方面军姿态自选专规")
	if actor != str(rule.get("side", "soviet")):
		return Result.failure("ttw_scenario_rule_side", "只有苏军玩家可以选择进攻方面军")
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "setup":
		return Result.failure("ttw_scenario_rule_phase", "方面军姿态自选只在初设阶段")
	var done: Dictionary = state.get("setup", {}).get("done", {}) if state.get("setup") is Dictionary else {}
	if bool(done.get(actor, false)):
		return Result.failure("ttw_scenario_rule_phase", "本方初设已经结束，不能再改选")
	var number := int(action.get("front", 0))
	var candidates: Array = rule.get("fronts", [])
	if not candidates.has(number):
		return Result.failure("ttw_scenario_rule_front", "只能在本剧本给出的方面军中改选")
	var next: Dictionary = state.duplicate(true)
	var frontiers: Variant = next.get("campaign", {}).get("fronts", [])
	if not frontiers is Array:
		return Result.failure("ttw_scenario_rule_front", "战役状态缺少方面军记录")
	var fronts: Array = frontiers
	var found := false
	for raw: Variant in fronts:
		if not raw is Dictionary:
			continue
		var front: Dictionary = raw
		var key := int(front.get("front", 0))
		if key == number:
			front["posture"] = "offensive"
			front["turnsInPosture"] = int(rule.get("turnsInPosture", 5))
			found = true
		elif candidates.has(key):
			front["posture"] = "regrouping"
			front["turnsInPosture"] = 0
	if not found:
		return Result.failure("ttw_scenario_rule_front", "剧本中没有该方面军")
	next.campaign["fronts"] = fronts
	next.campaign["postureChoice"] = number
	return Result.success(next)
