extends RefCounted

## OCS v4.3 §9.3–§9.4 — 战斗地形与反坦克的纯判定：
## 地形类别取守方所在格（§9.3），倍率按每个单位的类别独立计算（§9.4a），
## 守方只能读无括号值、缺 defense 列即 ×1（§9.4d），
## 攻方装甲/机步的 ×2 在守方同级或更高反坦克效果下降为 ×1.5（§9.4e）。
## 地形效果表、河岸表、单位面与模式解释由作品注入；本模块不持有作品表。

const Constants := preload("res://scripts/rules/series/constants.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

const CLASS_INDEX := {"armor": 0, "mech": 1, "other": 2}
const AT_DOWNGRADE_KEY := "combat.antiTank.downgradeFactor"


## 装甲 / 机械化 / 其他（OCS 3.2a）。未知类别按其他处理。
static func class_index(combat_class: String) -> int:
	return int(CLASS_INDEX.get(combat_class, 2))


## §9.4a/§9.4d — 从一条地形倍率列取该单位类别的值；缺列或空值读作 ×1。
static func column_factor(column: Variant, combat_class: String) -> float:
	if not column is Array:
		return 1.0
	var index := class_index(combat_class)
	var values: Array = column
	if index < 0 or index >= values.size() or values[index] == null:
		return 1.0
	return float(values[index])


## §9.4d — 攻方读 attack 列，守方读 defense 列；守方没有 defense 列就是 ×1。
static func entry_factor(entry: Dictionary, attacking: bool, combat_class: String) -> float:
	return column_factor(entry.get("attack" if attacking else "defense", null), combat_class)


## §9.4e — 攻方 ×2 地形效果遇同级或更高 AT 时降为 ×1.5；其他倍率不受影响。
static func anti_tank_factor(factor: float, attacker_at: int, defender_at: int) -> float:
	if factor == 2.0 and attacker_at > 0 and defender_at >= attacker_at:
		return float(Constants.value_of(AT_DOWNGRADE_KEY))
	return factor


## §9.11d — 攻方任何步损减半；守方步损达到印刷一半才减半；炮兵师防御不叠此减半。
static func step_loss_halves(attacking: bool, steps_lost: int, printed_re: float,
		artillery_division: bool) -> bool:
	return not artillery_division and (
		(attacking and steps_lost > 0) or
		(not attacking and steps_lost > 0 and steps_lost >= printed_re / 2.0))


## §9.5 — 断补与未付战斗补给各自 ×½，累计计算。
static func supply_factor(out_of_supply: bool, supplied: bool) -> float:
	return 0.5 if out_of_supply or not supplied else 1.0


## §9.3 — 地形对应的 CRT 类别（Open / Close / Very Close / Extr Close），表由作品注入。
static func category(table: Dictionary, terrain: String) -> String:
	return str(table.get(terrain, {}).get("crt", ""))


## §9.5、§9.11d — 战斗强度结算：印刷值/炮兵师 RE、模式系数、断补 ×½、步损减半、
## 地形倍率（含河岸列）与开阔地反坦克降级。
## options.artilleryDivisionReDefense：作品是否采用"炮兵师防御用当前 RE 且不叠步损减半"的专规口径。
## §21.2 可选（options.proportionalLoss 或 facts.proportionalLoss）：多军力单位的战斗值改按
## 「印刷值 × 当前军力 / 印刷军力」取整（4.1 半上取整），替代 §9.11d 的减半，攻守同用。
static func strength(facts: Dictionary, table: Dictionary, options: Dictionary = {},
		_data: Dictionary = {}) -> float:
	var attacking: bool = facts.get("attacking", false) == true
	var artillery_division: bool = not attacking \
		and options.get("artilleryDivisionReDefense", false) == true \
		and facts.get("artilleryDivision", false) == true
	var proportional: bool = not artillery_division and (
		options.get("proportionalLoss", false) == true or facts.get("proportionalLoss", false) == true)
	var current := float(facts.get("printedRe", 0)) - float(facts.get("stepsLost", 0)) \
		if artillery_division else float(facts.get("strength", 0))
	var steps_lost := int(facts.get("stepsLost", 0))
	if proportional and steps_lost > 0:
		var printed_steps := float(facts.get("printedSteps", facts.get("printedRe", 0)))
		var printed_strength := float(facts.get("strength", 0))
		if printed_steps > 0 and steps_lost < printed_steps:
			current = round(printed_strength * (printed_steps - float(steps_lost)) / printed_steps)
	var mode_factor := float(facts.get("attackFactor", 1)) if attacking \
		else float(facts.get("defenseFactor", 1))
	var base: float = current * mode_factor * (0.5 if facts.get("outOfSupply", false) == true else 1.0)
	var steps: bool = not proportional and step_loss_halves(attacking, steps_lost,
		float(facts.get("printedRe", 0)), artillery_division)
	var combat_class := str(facts.get("combatClass", "other"))
	var terrain := str(facts.get("terrain", ""))
	var terrain_factor: float
	if terrain == "minor-river":
		var minor: Array = [0.5, 1, 1] if facts.get("frozen", false) == true else [0.5, 0.5, 0.5]
		terrain_factor = column_factor(minor, combat_class)
	elif terrain == "major-river":
		var major: Array = [0.5, 0.5, 0.5] if facts.get("frozen", false) == true \
			else [0.25, 1.0 / 3.0, 0.5]
		terrain_factor = column_factor(major, combat_class)
	else:
		terrain_factor = entry_factor(table.get(terrain, {}), attacking, combat_class)
	if attacking:
		terrain_factor = anti_tank_factor(terrain_factor, int(facts.get("antiTank", 0)),
			int(facts.get("enemyAntiTank", 0)))
	return base * (0.5 if steps else 1.0) * supply_factor(false, facts.get("supplied", true) == true) * terrain_factor


## §9.4a — 行动值：AR × 模式 AR 系数 + 模式 AR 修正；模式解释由作品折算后传入。
static func rating(unit: Dictionary, ground_state: Dictionary, data: Dictionary = {}) -> int:
	var modes := SeriesRules.implementation(data, SeriesRules.GROUND_MODES)
	var effect: Dictionary = modes.ground_mode_effect(ground_state)
	var ar: int = int(unit.get("actionRating", 0))
	return ar * int(effect.get("actionRatingFactor", 1)) + int(effect.get("actionRatingModifier", 0))
