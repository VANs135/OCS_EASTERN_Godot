extends RefCounted

## TTW §4.3 苏军第聂伯河桥头堡。
## 每回合最多 6 RE 步兵型 RE（移动模式面徒步 MA 的步兵/伞兵）可从进攻姿态方面军 HQ
## 的 Assigned HQ 追溯的伏尔加级河格边按 All 成本过河；可跨此边攻击但战斗值 ×1/4；
## 移动与攻击跨河都计入 6 RE，每回合（非每移动环节）重置。

const Result := preload("res://scripts/core/result.gd")
const CampaignPosture := preload("res://works/third-winter/rules/campaign_posture.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")
const OptionalRules := preload("res://works/third-winter/rules/optional_rules.gd")

const RULE := "TTW §4.3"
const PER_TURN_RE := 6.0
const ATTACK_FACTOR := 0.25
const LEDGER := "bridgehead"
const INFANTRY_CATEGORIES := ["infantry", "inf", "paratrooper", "airborne"]


static func remaining_re(unit: Dictionary) -> int:
	return maxi(1, int(unit.get("printedSteps", unit.get("printedRe", 1))) - int(unit.get("stepsLost", 0)))


## 4.3 的“步兵型”：移动模式面、徒步 MA 的步兵或伞兵。
static func infantry_type(unit: Dictionary, definitions: Dictionary) -> bool:
	if str(unit.get("side", "")) != "soviet" or unit.get("combat") != true:
		return false
	if str(unit.get("mobility", "leg")) != "leg":
		return false
	if unit.get("strat", false) == true:
		return false
	if str(unit.get("kind", "land")) != "land":
		return false
	var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
	if not INFANTRY_CATEGORIES.has(str(definition.get("category", ""))):
		return false
	var stats: Variant = definition.get("moveStats")
	if not stats is Dictionary:
		stats = definition.get("combatStats")
	if not stats is Dictionary:
		return false
	var ma: Variant = (stats as Dictionary).get("move")
	return (ma is int or ma is float) and float(ma) > 0.0


## 过河点须从进攻姿态方面军 HQ 的 Assigned Army HQ 可追溯。
## 玩家尚未编属时退化为 Front HQ 指挥半径（10 格）；一旦有 frontAssignments，
## 不再走退化路径。
static func trace_ok(state: Dictionary, data: Dictionary, hex: String) -> bool:
	if hex == "":
		return false
	var facts := CampaignPosture.unit_facts(state, data, {"hex": hex})
	var posture := str(facts.get("posture", ""))
	# 01 等剧本没有 frontBoundaries/postureFacts，unit_facts 返回空姿态；
	# 此时用“任一攻势方面军 HQ 的指挥半径”退化判定，有数据时仍按格所在方面军。
	if posture != "" and posture != "offensive":
		return false
	if facts.get("traceFromAssignedArmyHq", false) == true:
		return true
	var assignments: Dictionary = state.get("campaign", {}).get("frontAssignments", {})
	if not assignments.is_empty():
		return false
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for front: Dictionary in CampaignPosture.fronts(state):
		if str(front.get("posture", "")) != "offensive":
			continue
		var hq: Dictionary = units.get(str(front.get("hqId", "")), {})
		var hq_hex := str(hq.get("hex", ""))
		if hq_hex != "" and FrontBarrage.command_hexes(state, data, hq_hex).has(hex):
			return true
	return false


static func used(state: Dictionary, turn: int) -> float:
	var ledger: Dictionary = state.get("campaign", {}).get(LEDGER, {})
	if int(ledger.get("turn", 0)) != turn:
		return 0.0
	return float(ledger.get("re", 0.0))


static func remaining(state: Dictionary, turn: int) -> float:
	return maxf(0.0, PER_TURN_RE - used(state, turn))


## 过河资格。返回 {ok, re}；re 为该单位本次过河需要计入 6 RE 的数值。
static func crossing_allowed(state: Dictionary, data: Dictionary, unit: Dictionary, hex: String) -> Dictionary:
	if not enabled(state):
		return Result.failure("optional_4_3_disabled", "TTW 4.3 是可选规则，请先在增援段启用")
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	if not infantry_type(unit, definitions):
		return Result.failure("campaign_bridgehead_type", "只有移动模式面徒步 MA 的苏军步兵/伞兵可走桥头堡")
	if not trace_ok(state, data, hex):
		return Result.failure("campaign_bridgehead_trace", "过河点不在进攻姿态方面军 HQ 的可追溯范围")
	var re := float(remaining_re(unit))
	var turn := int(state.get("turn", 1))
	if re > remaining(state, turn) + 0.001:
		return Result.failure("campaign_bridgehead_limit", "本回合桥头堡 6 RE 已用尽")
	return Result.success({"re": re, "turn": turn})


static func commit_crossing(state: Dictionary, turn: int, re: float) -> void:
	if re <= 0.0:
		return
	var campaign: Dictionary = state.get("campaign", {})
	var ledger: Dictionary = campaign.get(LEDGER, {})
	if int(ledger.get("turn", 0)) != turn:
		ledger = {"turn": turn, "re": 0.0, "log": []}
	ledger["re"] = float(ledger.get("re", 0.0)) + re
	var log: Array = ledger.get("log", [])
	log.append({"re": re, "hex": str(state.get("bridgeheadHex", ""))})
	ledger["log"] = log
	campaign[LEDGER] = ledger
	state["campaign"] = campaign


## 攻击跨河资格：不要求桥况，只要求 4.3 的兵种与追溯。
static func attack_allowed(state: Dictionary, data: Dictionary, unit: Dictionary, hex: String) -> bool:
	if not enabled(state):
		return false
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	return infantry_type(unit, definitions) and trace_ok(state, data, hex)


static func enabled(state: Dictionary) -> bool:
	return OptionalRules.enabled(state, OptionalRules.BRIDGEHEAD)


## 一批攻击单位合计的桥头堡 RE；调用方先校验上限，再在落地后 commit。
static func attack_re(state: Dictionary, units: Dictionary, ids: Array) -> float:
	var total := 0.0
	for raw: Variant in ids:
		var unit: Dictionary = units.get(str(raw), {})
		if not unit.is_empty():
			total += float(remaining_re(unit))
	return total


static func attack_limit_error(state: Dictionary, re: float) -> Dictionary:
	var turn := int(state.get("turn", 1))
	if re > remaining(state, turn) + 0.001:
		return Result.failure("campaign_bridgehead_limit", "本回合桥头堡 6 RE 已用尽")
	return Result.success({})
