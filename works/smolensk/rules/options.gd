extends RefCounted

const Result := preload("res://scripts/core/result.gd")

## 选项值来自双方已确认的对局设置，可随存档重放。
const DEFAULTS := {
	"ignoreSovietOperationalLimits": false,
	"panzerDividingLine": true,
	"panzerSupply": false,
	"moreAxisSupply": false,
	"earlyRailRepairRoutes": false,
	"initiativeTieToPreviousFirst": false,
	"axisLastStepInfantry": false,
	"minimalFuel": false,
	"setupWiggle": false,
}

## 稳定选项 id → DEFAULTS 字段。只映射有规则消费的条目；其余条目保留在 agreedOptions 里。
const TOKEN_KEYS := {
	"4.1a-2.3e": ["ignoreSovietOperationalLimits", true],
	"4.1a-3.4": ["panzerDividingLine", false],
	"4.1b-more-axis-supply": ["moreAxisSupply", true],
	"4.1c-rail-repair": ["earlyRailRepairRoutes", true],
	"4.2a-initiative-tie": ["initiativeTieToPreviousFirst", true],
	"4.2b-loss-effects": ["axisLastStepInfantry", true],
	"4.2c-minimal-fuel": ["minimalFuel", true],
	"4.3-setup-wiggle": ["setupWiggle", true],
	"3.4b-sp-panzer": ["panzerSupply", true],
}


## 把开局页或旧存档传入的选项归一为完整布尔表 + agreedOptions 原文列表。
## 接受 Array（稳定 id 或旧中文标签）或 Dictionary（optionalRules/selected/agreedOptions + 显式布尔键）。
static func resolve(selection: Variant) -> Dictionary:
	var resolved: Dictionary = DEFAULTS.duplicate(true)
	var chosen: Array[String] = []
	var list: Variant = selection
	if selection is Dictionary:
		var dictionary: Dictionary = selection
		list = dictionary.get("optionalRules", dictionary.get("selected", dictionary.get("agreedOptions", [])))
		if dictionary.has("resolved") and dictionary.get("resolved") is Dictionary:
			var stored: Dictionary = dictionary.resolved
			for key: String in DEFAULTS:
				if stored.has(key):
					resolved[key] = bool(stored[key])
			if stored.get("agreedOptions", []) is Array:
				for raw: Variant in stored.agreedOptions:
					if not str(raw).is_empty() and not chosen.has(str(raw)):
						chosen.append(str(raw))
	for raw: Variant in (list if list is Array else []):
		_apply_token(resolved, chosen, str(raw))
	if selection is Dictionary:
		for key: String in DEFAULTS:
			if selection.has(key):
				resolved[key] = bool(selection[key])
	resolved["agreedOptions"] = chosen
	return resolved


## 只把 DEFAULTS 内的布尔键交给 Rules.compile，兼容既有规则编译器。
static func compile_options(resolved: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: String in DEFAULTS:
		out[key] = bool(resolved.get(key, DEFAULTS[key]))
	return out


static func _apply_token(resolved: Dictionary, chosen: Array[String], token: String) -> void:
	if token.is_empty():
		return
	if not chosen.has(token):
		chosen.append(token)
	if TOKEN_KEYS.has(token):
		var pair: Array = TOKEN_KEYS[token]
		resolved[str(pair[0])] = pair[1]
		return
	if token.contains("4.1a") and token.contains("2.3e"):
		resolved["ignoreSovietOperationalLimits"] = true
	if token.contains("4.1a") and token.contains("3.4") and not token.contains("3.4b"):
		resolved["panzerDividingLine"] = false
	if token.contains("4.1b"):
		resolved["moreAxisSupply"] = true
	if token.contains("4.1c"):
		resolved["earlyRailRepairRoutes"] = true
	if token.contains("4.2a"):
		resolved["initiativeTieToPreviousFirst"] = true
	if token.contains("4.2b"):
		resolved["axisLastStepInfantry"] = true
	if token.contains("4.2c"):
		resolved["minimalFuel"] = true
	if token.contains("4.3") and not token.contains("4.3b"):
		resolved["setupWiggle"] = true
	if token.contains("3.4b"):
		resolved["panzerSupply"] = true


## §4.1c：换轨路线由地图层解析，轨距及换轨次序仍由通规核验。
static func early_repair_assignment(entry: String) -> String:
	match entry:
		"H": return "Mogilev"
		"J": return "Orsha"
	return ""


static func early_repair_refusal(facts: Dictionary, enabled: bool) -> Variant:
	if not enabled or facts.side != "axis" or facts.assignmentComplete:
		return null
	if facts.onAssignedRoute:
		return null
	return {"code": "smolensk:early-rail-repair-route", "message": "轴方铁路工兵须先完成开局分配的入场与换轨路线"}


## §4.2a：仅在平手时替换通规的重掷分支。
static func initiative_tie_winner(enabled: bool, axis_roll: int, soviet_roll: int,
		previous_first: String) -> String:
	if enabled and axis_roll == soviet_roll and previous_first in ["axis", "soviet"]:
		return previous_first
	return ""


## §4.2b：null 表示沿用通规军力折算。
static func last_step_strength(enabled: bool, unit: Dictionary, attacking: bool) -> Variant:
	if enabled and unit.side == "axis" and unit.branch == "infantry" and unit.division and (
			int(unit.printedSteps) == 4 and int(unit.steps) == 1):
		return 0.25 if attacking else 0.5
	return null


## §4.2c：仍须先通过通规补油窗口和受益单位检查。
static func minimal_fuel_plan(enabled: bool, target: String) -> Dictionary:
	if not enabled or target not in ["formation", "hq"]:
		return Result.failure("smolensk:minimal-fuel", "最省供油仅在选项启用时用于编队或 HQ")
	return Result.success({"costTokens": 2, "maMultiplier": 0.25, "expires": "phase-end"})


## §4.3A：剧本声明是否适用微调。AR 库存由当局拆分团库存给出。
static func setup_breakdown_plan(enabled: bool, scenario_allows: bool, facts: Dictionary) -> Dictionary:
	var parent: Dictionary = facts.parent
	if not enabled or not scenario_allows or parent.side != "soviet" or parent.branch != "infantry" or (
			not parent.division or int(parent.steps) < 2 or parent.steps != parent.printedSteps):
		return Result.failure("smolensk:setup-wiggle-parent", "须为允许微调剧本里的满员苏军步兵师")
	if int(facts.used) >= 6 or facts.parentAlreadyUsed or not facts.counterAvailable:
		return Result.failure("smolensk:setup-wiggle-stock", "拆分名额、母师使用次数或算子库存不足")
	if int(facts.distance) < 0 or int(facts.distance) > 2:
		return Result.failure("smolensk:setup-wiggle-range", "拆分团须部署在母师两格内")
	return Result.success({"parentStepLoss": 1})


## §4.3B：is_first_motorized 由初设条目的单位定义给出。
static func setup_motorized_radius(enabled: bool, scenario_allows: bool, is_first_motorized: bool) -> Dictionary:
	if enabled and scenario_allows and is_first_motorized:
		return {"anchor": "18.17", "radius": 1}
	return {}


## 剧本首回合减半与通规的模式、燃料等倍率一并应用。
static func opening_ma_multiplier(scenario_half_ma: bool, first_turn: bool,
		side: String, ground_unit: bool) -> float:
	return 0.5 if scenario_half_ma and first_turn and side == "soviet" and ground_unit else 1.0
