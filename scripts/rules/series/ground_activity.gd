extends RefCounted

## 通规实现：本文件是 OCS 通规判定本体，作品差异走作品层包装或 ruleset 选项。

const Modes := preload("res://scripts/rules/series/modes.gd")
const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")

const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

## 对应 src/match/scorpion-ground-activity.ts：地面活动记录（本阶段已空运单位、已花点数）。
## TS 只在记录与本方当前 回合/席位/阶段 一致时才认；换阶段后旧记录一律作废。


static func activity(state: Dictionary) -> Dictionary:
	var stored: Variant = state.get("groundActivity")
	var cursor: Dictionary = state.get("cursor", {})
	if stored is Dictionary and _same_phase(cursor, stored):
		return stored
	return {"turn": int(cursor.get("turn", 0)), "phasing": str(cursor.get("phasing", "")),
		"phase": str(cursor.get("phase", "")), "spent": {}, "airlifted": []}


## OCS §4.5b — 本阶段承担过抵消 ZOC 的单位，阶段结束前不能再消耗 MP。
static func zoc_negated(state: Dictionary) -> Array:
	var list: Variant = activity(state).get("zocNegated", [])
	return list if list is Array else []


static func blocked_by_zoc_negation(state: Dictionary, unit_id: String) -> bool:
	return zoc_negated(state).has(unit_id)


static func airlifted(state: Dictionary) -> Array:
	var list: Variant = activity(state).get("airlifted", [])
	return list if list is Array else []


static func _same_phase(cursor: Dictionary, record: Dictionary) -> bool:
	return int(record.get("turn", -1)) == int(cursor.get("turn", -2)) \
		and str(record.get("phasing", "")) == str(cursor.get("phasing", "")) \
		and str(record.get("phase", "")) == str(cursor.get("phase", ""))


## OCS v4.3 §5.7–5.10 / §6.1: phase eligibility and the existing shared mode multiplier.
static func can_move(unit: Dictionary, phase: String) -> bool:
	return unit.get("extender") == null and (phase == PhaseNames.MOVEMENT \
		or (phase == PhaseNames.REACTION and unit.get("released") == true) \
		or (phase == PhaseNames.EXPLOITATION and (unit.get("released") == true or unit.get("exploit") == true)))


static func allowance(unit: Dictionary, phase: String, data: Dictionary = {}) -> float:
	var marker: Variant = null
	if unit.get("disorganized") == true:
		marker = "dg"
	elif Modes.is_strategic(unit):
		marker = "strat"
	elif unit.get("exploit") == true:
		marker = "exploit"
	elif Modes.has_reserve_marker(unit):
		marker = "reserve"
	var modes := SeriesRules.implementation(data, SeriesRules.GROUND_MODES)
	return float(unit.get("allowance", 0)) * modes.ground_mode_movement_factor(
		{"face": "move" if unit.get("moveMode") == true else "combat",
		 "marker": marker, "released": unit.get("released", false)}, phase)


## OCS v4.3 §2.2 / §10.0e: ordinary barrage ends the movement segment of its own phase.
static func movement_segment_closed(state: Dictionary) -> bool:
	for report: Dictionary in state.get("barrageHistory", []):
		var air: Dictionary = report.air if report.get("air") is Dictionary else {}
		if _same_phase(state.get("cursor", {}), report) and air.get("hipShoot") != true:
			return true
	for report: Dictionary in state.get("airHistory", []):
		if _same_phase(state.get("cursor", {}), report) and report.get("kind") in ["barrage", "trainbusting"] \
				and report.get("target", {}).get("kind") == "hex":
			return true
	return false

## OCS v4.3 §6.1c 最小移动：MP 不足也能走进一格，但只有"从零开始的第一步"能这样耗尽——
## 已有进度（续行、空运后半程、路线第二格起）都不得借这一步超出剩余 MP。
static func minimum_move_step(index: int, started: bool) -> bool:
	return index == 0 and not started


## 深拷贝的活动账本：作品层要就地改 spent/airlifted 时用，避免与 state 共享引用。
static func activity_snapshot(state: Dictionary) -> Dictionary:
	var kept: Dictionary = activity(state).duplicate(true)
	kept["spent"] = kept.get("spent", {}).duplicate()
	kept["airlifted"] = kept.get("airlifted", []).duplicate()
	if kept.has("zocNegated"):
		kept["zocNegated"] = (kept["zocNegated"] as Array).duplicate()
	return kept
