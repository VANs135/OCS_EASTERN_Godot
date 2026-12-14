extends RefCounted

## 作品层包装：TTW 战斗地形倍率表（Axis Player Booklet 的 TEC/战斗列）与专规口径开关。
## 算法本体在 `scripts/rules/series/combat_terrain.gd`（通规 §9.3–§9.5、§9.11d），
## 这里只把表值和"炮兵师防御按当前 RE"这条 TTW 专规（1.6d）传进去。

const Modes := preload("res://scripts/rules/series/modes.gd")
const Series := preload("res://scripts/rules/series/combat_terrain.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

## TTW Terrain Effects Chart（战斗倍率）。括号倍率只适用于进攻方；守方倍率缺省即 ×1。
const TERRAIN_COMBAT := {
	"Open": {"crt": "Open", "attack": [2, 2, 1]},
	"Hills": {"crt": "Close", "attack": [1, 1, 1]},
	"Woods": {"crt": "Close", "attack": [1, 1, 1]},
	"Forest": {"crt": "Close", "attack": [0.5, 1, 1], "defense": [0.5, 1, 1]},
	"Rough": {"crt": "Very Close", "attack": [0.5, 0.5, 1]},
	"Mountain": {"crt": "Extr Close", "attack": [1.0 / 3.0, 0.5, 1], "defense": [1.0 / 3.0, 1, 1]},
	"Swamp": {"crt": "Very Close", "attack": [0.5, 0.5, 1], "defense": [0.5, 0.5, 1]},
	"Village": {"crt": "Close", "attack": [1, 1, 1]},
	"Minor City": {"crt": "Very Close", "attack": [0.5, 0.5, 1], "defense": [0.5, 1, 1]},
	"Major City": {"crt": "Extr Close", "attack": [1.0 / 3.0, 0.5, 1], "defense": [1.0 / 3.0, 1, 1]},
}

## TTW 专规 1.6d：苏军炮兵师/卡秋莎师防御时防御力＝当前 RE，不另按步损减半。
const OPTIONS := {"artilleryDivisionReDefense": true}


## 地形对应的 CRT 类别（Extr Close / Very Close / Close / Open）。
static func combat_terrain_category(terrain: String) -> String:
	return Series.category(TERRAIN_COMBAT, terrain)


## 战斗强度结算（OCS 9.5/9.11d + TTW 1.6d）。
## facts 字段同 TS CombatStrengthFacts：attacking, terrain, frozen, supplied, enemyAntiTank,
## combatClass, strength, printedRe, stepsLost, antiTank, outOfSupply, artilleryDivision,
## attackFactor, defenseFactor。
## §21.2 是通规选项：由开局装配的 `_activeSeriesRules.options.proportionalLoss` 决定，
## 传 data 即可；不传按缺省（关闭）。
static func combat_strength(facts: Dictionary, data: Dictionary = {}) -> float:
	var options := OPTIONS.duplicate()
	if SeriesRules.options(data).get("proportionalLoss", false) == true:
		options["proportionalLoss"] = true
	return Series.strength(facts, TERRAIN_COMBAT, options)


## 行动值（OCS 9.4a 口径）：AR × 模式 AR 系数 + 模式 AR 修正。
static func combat_rating(unit: Dictionary, data: Dictionary = {}) -> int:
	return Series.rating(unit, _ground_state(unit), data)

## scorpion-mode-face.ts scorpionGroundMode：把盘上算子标记折成 GroundModeState。
static func _ground_state(unit: Dictionary) -> Dictionary:
	var marker: Variant = null
	var native_mode := str(unit.get("mode", "combat"))
	var strategic := Modes.is_strategic(unit)
	if unit.get("disorganized", false) == true:
		marker = "dg"
	elif strategic:
		marker = "strat"
	elif Modes.has_reserve_marker(unit):
		marker = "reserve"
	elif unit.get("exploit", false) == true:
		marker = "exploit"
	return {
		"face": "move" if unit.get("moveMode", false) == true or strategic or native_mode in ["move", "strat"] else "combat",
		"marker": marker,
		"released": unit.get("released", false) == true,
	}
