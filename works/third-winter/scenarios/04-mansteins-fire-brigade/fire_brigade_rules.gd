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
## p.33：不用苏军 Front HQ，所有苏军视为属于一个进攻姿态方面军，且全程 Offensive（不可切换）。
const POSTURES := [
	{"front": 1, "posture": "offensive", "turnsInPosture": 0, "alwaysOffensive": true},
]
const OBJECTIVE_CITIES := ["Vinnitsa", "Uman"]
const SOVIET_SUPPLY_HEX := "A62.26"
const SUPPLY_REPLACEMENT_HALVING := {"sovietSupplyDivisor": 3, "sovietReplacementDivisor": 2,
	"axisSupplyDivisor": 2, "axisReplacementDivisor": 2}
## p.33 Soviet Set-Up Information「Rail Cap: 6 / Reserve Markers: 6」，
## p.35 Axis Set-Up Information「Rail Cap: 6 / Reserve Markers: 8 available」。
const RAIL_CAPACITY := {"soviet": 6, "axis": 6, "axisReserve": 8, "sovietReserve": 6}
const RVGK := false
