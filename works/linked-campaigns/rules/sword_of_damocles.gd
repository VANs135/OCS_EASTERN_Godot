extends RefCounted

## L3（第三冬—克里米亚 1 月联动层）：Crimea Playbook p10–p12 §5.6「达摩克利斯之剑」专属规则。
## 层级边界：只判 06 剧本专属条款；通规/第三冬通用流程不在此重复实现。
const Result := preload("res://scripts/core/result.gd")
const CrimeaLink := preload("res://works/linked-campaigns/rules/third_winter_crimea.gd")

const RULE := "Crimea v1.1 §5.6 (Playbook p10–p12)"
const UR_STACKS := {
	"Sov 116 UR Bde": {"fort": "Sov 116 UR Fld Engr Bde", "mg": "Sov 116 UR MG Bde"},
	"Sov 1 Gd UR Bde": {"fort": "Sov 1 Gd UR Fld Engr Bde", "mg": "Sov 1 Gd UR MG Bde"},
	"Sov 78 UR Bde": {"fort": "Sov 78 UR Fld Engr Bde", "mg": "Sov 78 UR MG Bde"},
}
const SOVIET_SETUP := {
	"crimeaRailCapT": 2.0, "tamanRailCapSP": 2.0, "seaCapSP": 3.0, "reserveMarkers": 3,
	"railheads": ["F13.29", "F27.25", "F48.08"],
	"breakdownPool": {
		"Gd 4-4-3 Brkdwn Rgt": 4, "Gd 3-3-3 Brkdwn Rgt": 1, "Gd 3-2-2 Brkdwn Rgt": 1,
		"3-3-3 Brkdwn Rgt": 2, "3-2-2 Brkdwn Rgt": 3,
	},
	"amphibiousAssaultMarker": "ready",
	"barrageMarker": "coastal-front-ready",
	"beachheadMarker": "deployed",
	"fourthUkrainianPosture": "regrouping",
	"coastalFrontPosture": "offensive",
	"coastalFrontOffensiveTurn": 1,
}
const AXIS_SETUP := {
	"railCapSP": 2.0, "seaCapSP": 1.0, "reserveMarkers": 2, "sevastopolPortDamage": 4,
}
## 塞瓦斯托波尔两个城市格的印刷号，只作盘面缺 `city_name` 时的投影回退；
## 正常路径一律按盘面派生（CRM 地图库 city_name = Sevastopol：F10.04 / F11.05），不再写死城格。
const SEVASTOPOL_PRINTED := ["F10.04", "F11.05"]
const HEDGEHOG_CAP := 2


static func ur_bde_refs() -> Array:
	return UR_STACKS.keys()


## §19.0f 海运力（Sea Cap）底值：06「达摩克利斯之剑」剧本套装印值，`{side: SP}`。
## 苏军 3 SP、轴心 1 SP（Playbook p10–p12 §5.6；`january_campaign` 的 `seaCapRemaining` 同源）。
static func sea_cap_values() -> Dictionary:
	return {"soviet": float(SOVIET_SETUP["seaCapSP"]), "axis": float(AXIS_SETUP["seaCapSP"])}


static func is_ur_bde(ref: String) -> bool:
	return UR_STACKS.has(ref)


static func sevastopol_printed() -> Array:
	return (SEVASTOPOL_PRINTED as Array).duplicate()


## 盘面上 `city_name` 为 Sevastopol 的世界格（升序）。盘面缺该字段时返回空表，由调用方回退印刷格投影。
static func sevastopol_hexes(board: Dictionary) -> Array:
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var out: Array = []
	for raw_hex: Variant in hexes.keys():
		var cell: Dictionary = hexes[raw_hex] if hexes[raw_hex] is Dictionary else {}
		if str(cell.get("city_name", "")) == "Sevastopol":
			out.append(str(raw_hex))
	out.sort()
	return out


## 06 p10：双方首回合不掷补给或补员表。
static func first_turn_roll_allowed(turn: int, kind: String) -> bool:
	if turn < 1:
		return false
	if turn == 1 and kind in ["supply", "replacement"]:
		return false
	return true


## 06 p10：4 乌克兰方面军处于 Regrouping 姿态、UR 旅在方面军边界内且一回合未移动时放随行两旅；
## UR 旅移动或方面军转 Offensive Posture 时移除。
static func auxiliary_support(facts: Dictionary) -> Dictionary:
	var posture := str(facts.get("frontPosture", ""))
	var in_boundary: bool = facts.get("inFrontBoundary") == true
	var stationary_turns := int(facts.get("stationaryTurns", 0))
	var already: bool = facts.get("alreadyPlaced") == true
	var moved_this_turn: bool = facts.get("movedThisTurn") == true
	var eligible: bool = posture == "regrouping" and in_boundary and stationary_turns >= 1 \
		and not moved_this_turn
	var remove: bool = already and (moved_this_turn or posture == "offensive")
	return {"eligible": eligible, "place": eligible and not already, "remove": remove}


## 06 p10：轴心攻击这些堆叠时，守方获得该方面军 Regrouping 收益并叠加环形工事收益。
## 随行工兵旅自带固有 Level-1 Hedgehog；环形工事上限仍为 2 级。
static func stack_defense(facts: Dictionary) -> Dictionary:
	var posture := str(facts.get("posture", ""))
	var regroup: bool = posture == "regrouping" \
		and facts.get("traceViaArmyHqInCommandRange") == true
	var accompanying: bool = facts.get("hasAccompanying") == true
	var local_hog := maxi(0, int(facts.get("localHedgehog", 0)))
	var hog := mini(HEDGEHOG_CAP, local_hog + (1 if accompanying else 0))
	return {"regroupingBenefit": regroup, "defenseArDrm": 1 if regroup else 0,
		"hedgehogLevel": hog, "hedgehogPresent": hog > 0,
		"combatRollDrm": -hog, "surpriseDrm": -1 if hog > 0 else 0}


## 06 p10：UR 堆叠须承担损失时 UR 旅最后才消灭（随行旅先损失）。
static func loss_order(refs: Array) -> Array:
	var first: Array = []
	var last: Array = []
	for raw: Variant in refs:
		var ref := str(raw)
		if is_ur_bde(ref):
			last.append(ref)
		else:
			first.append(ref)
	return first + last


## 06 p10 + OCS v4.3 §12.8e：UR 旅被消灭后，MG/工兵旅按成功 Breakout 放到若干回合后的回合轨。
## 每个随行旅各掷一次 1d6 决定未来回合数。
static func breakout_returns(destroyed_turn: int, aux: Array, rolls: Array) -> Dictionary:
	if destroyed_turn < 1:
		return Result.failure("link:06-breakout-turn", "UR 被消灭的回合须从 1 起算")
	if aux.size() != 2 or rolls.size() != aux.size():
		return Result.failure("link:06-breakout-rolls", "两个随行旅须各提供一枚 1d6 突围返回骰")
	var returns := []
	for index in aux.size():
		var die := int(rolls[index])
		if die < 1 or die > 6:
			return Result.failure("link:06-breakout-die", "突围返回骰须在 1 至 6")
		returns.append({"ref": str(aux[index]), "die": die, "turn": destroyed_turn + die})
	return Result.success({"returns": returns})


## 06 p10：按第三冬胜负，苏军控制塞瓦斯托波尔两个城市格加 +2 VP；
## 突然死亡阈值取自第三冬 5.0b，终局三档取自 5.0。
static func victory_outcome(third_winter_vp: int, soviet_sevastopol_hexes: int,
		terminal: Dictionary, turn: int, auto_only: bool = false) -> Dictionary:
	var scored := CrimeaLink.victory(third_winter_vp, soviet_sevastopol_hexes)
	var vp := int(scored.vp)
	var auto: Dictionary = terminal.get("autoVictory", {}) if terminal.get("autoVictory") is Dictionary else {}
	if vp <= int(auto.get("axis_win_at_or_below", -2)):
		return {"vp": vp, "sevastopolVP": int(scored.sevastopolVP), "winner": "axis",
			"level": "major", "label": "轴心胜利（突然死亡）", "reason": "auto"}
	if vp >= int(auto.get("soviet_win_at_or_above", 16)):
		return {"vp": vp, "sevastopolVP": int(scored.sevastopolVP), "winner": "soviet",
			"level": "major", "label": "苏军胜利（突然死亡）", "reason": "auto"}
	if auto_only:
		return {"vp": vp, "sevastopolVP": int(scored.sevastopolVP), "winner": "",
			"reason": "pending"}
	var final_turn := int(terminal.get("turn", 0))
	if final_turn > 0 and turn < final_turn:
		return {"vp": vp, "sevastopolVP": int(scored.sevastopolVP), "winner": "",
			"reason": "pending"}
	for raw_band: Variant in terminal.get("bands", []):
		if not raw_band is Dictionary:
			continue
		var band: Dictionary = raw_band
		var net: Variant = band.get("net", [])
		if not net is Array or (net as Array).size() < 2:
			continue
		if vp >= int(net[0]) and vp <= int(net[1]):
			return {"vp": vp, "sevastopolVP": int(scored.sevastopolVP),
				"winner": str(band.get("winner", "")), "level": band.get("level", null),
				"label": str(band.get("label", "")), "reason": "final"}
	return {"vp": vp, "sevastopolVP": int(scored.sevastopolVP), "winner": "",
		"reason": "unbanded"}