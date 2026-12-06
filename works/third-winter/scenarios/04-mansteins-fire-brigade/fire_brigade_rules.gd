extends RefCounted

## 剧本 04 p.33 原文可执行摘录；不补原文未写的规则。
## 终局以 Vinnitsa 或 Uman 为目标。实际结算读取 campaign-scoring.json。

const SCENARIO := "04-mansteins-fire-brigade"
const TURNS := 9
const FIRST := "soviet"
const FIRST_TURN_WEATHER := {"ground": "freeze", "flight": "normal"}
const FIRST_TURN_SKIPS := {"supply": true, "replacements": true}
const RANDOM_EVENTS := false
const FRONT_HQ := false
const POSTURES := [
	{"front": 1, "posture": "offensive", "turnsInPosture": 0},
]
const OBJECTIVE_CITIES := ["Vinnitsa", "Uman"]
const SOVIET_SUPPLY_HEX := "A62.26"
const SUPPLY_REPLACEMENT_HALVING := {"sovietSupplyDivisor": 3, "sovietReplacementDivisor": 2,
	"axisSupplyDivisor": 2, "axisReplacementDivisor": 2}
const RAIL_CAPACITY := {"soviet": 8.5, "axis": 10, "axisReserve": 8, "sovietReserve": 14}
const RVGK := false
