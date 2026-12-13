extends RefCounted

## 剧本 07 p.49 原文可执行摘录；不补原文未写的规则。
## 胜利判定：终局按轴心符合条件单位每 4 个 1 VP，外加 Tarnopol +3、4 Pz A HQ 被毁 −1；
## 10+ 大胜、7+ 小胜、5+ 平、<5 苏胜。实际结算读取 campaign-scoring.json。

const SCENARIO := "07-hubes-pocket"
const TURNS := 8
const FIRST := "soviet"
const FIRST_TURN_WEATHER := {"ground": "freeze", "flight": "limited"}
const FIRST_TURN_SKIPS := {"supply": true, "replacements": true}
const BARRAGE := false
const RANDOM_EVENTS := false
const POSTURES := [
	{"front": 1, "posture": "offensive", "alwaysOffensive": true},
	{"front": 2, "posture": "offensive", "alwaysOffensive": true},
]
const FORTRESSES := ["A14.22"]
## 北界第 25 行（含）以北；南界德涅斯特河与罗马尼亚边界线大部重合到入海口，
## 几何以专规集 `data/special-rules.json` 的 `borders.rumania` 为准，两端格号只留规则原文。
const MOVEMENT_BOUNDS := {"northOfRow": 25, "dnestr": ["A2.21", "A34.1"]}
## 07 专规：1 Pz A HQ 在轴心移动阶段可转移一次且仅一次，直接放到战区内另一个可卸车格，
## 视作铁路移动（剧本书 p.49）。
const HQ_RELOCATION := {"side": "axis", "definition": "hq:id:4146", "label": "1 Pz A HQ 一次性转移"}
const VICTORY := {"type": "vp_threshold", "startQualifyingUnits": 76, "perUnits": 4, "perPoints": 1,
	"major": 10, "minor": 7, "draw": 5, "tarnopol": "A14.22", "tarnopolPoints": 3, "hqDestroyedPoints": -1}
const NO_RAIL_CAP := true
## 补员按阵营：p.49 苏军「There are no Replacements at all」；p.51 轴心另有 1 Pax per turn。
const NO_REPLACEMENT_SIDES := ["soviet"]
const NO_RVGK := true
const SUPPLY_AWARDS := {"sovietSPPerTurn": 6, "axisSPPerTurn": 9, "axisPaxPerTurn": 1,
	"axisAlertPerTurn": 1, "axisFirstTwoSpHexes": ["A1.22", "A1.24"], "fiveAprEqRoll": "AR5"}
## 07 p.49：没有印定边界线；苏联玩家在苏军增援阶段把边界指示物放在战线中间。
## 放下后固定到下一次苏军增援阶段，默认继承；玩家可届时重划来覆盖旧线。
const FRONT_BOUNDARIES := {"placedByPlayer": true, "centerGuidance": "苏联战线中间",
	"inheritUntilRedrawn": true, "multiUnitFormationsPerFront": 8}
const OFF_MAP_AIR := {"hexes": ["A01.30", "A02.17"], "normalBase": true, "freeRefit": true,
	"luftflotte4Immobile": true}
