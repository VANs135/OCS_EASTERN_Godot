extends RefCounted

const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const NKVD_BORDER := "nkvd_border_forced_roll"
const EARLY_STURMOVIK := "early_sturmovik_one_step"


## §1.5、§2.2、§3.2a：这里给出作品侧空军任务否决，通规继续检查任务本身。
static func air_mission_refusal(facts: Dictionary) -> Variant:
	if facts.side == "soviet":
		if facts.phase in [Phase.REACTION, Phase.EXPLOITATION]:
			return {"code": "smolensk:soviet-air-phase", "message": "苏军不能在反应或进击阶段执行空军任务"}
		if facts.kind == "hip_shoot":
			return {"code": "smolensk:soviet-hip-shoot", "message": "苏军不能进行低空突袭"}
		if facts.kind == "air_drop" and facts.get("requiresPlan", false):
			return {"code": "smolensk:soviet-airborne", "message": "苏军不能执行需要预先计划的空降"}
	if facts.airWeather == "limited":
		if facts.phase in [Phase.REACTION, Phase.EXPLOITATION] or facts.kind == "hip_shoot":
			return {"code": "smolensk:limited-flight", "message": "受限飞行天气禁止该阶段或此类任务"}
	return null


## §2.2c：IL.2 早期型号只有一步。机型从单位定义取得。
static func aircraft_steps(side: String, abilities: Array, steps: int) -> int:
	if side == "soviet" and abilities.has(EARLY_STURMOVIK):
		return mini(1, steps)
	return steps


## §2.3b：能力标签由兵力库提供。结果保留玩家在多个合格边防团中选择的权利。
static func nkvd_ar_candidates(defenders: Array) -> Array:
	var ids: Array = []
	for unit: Dictionary in defenders:
		var abilities: Array = unit.get("abilities", [])
		if abilities.has(NKVD_BORDER):
			ids.append(unit.id)
	return ids


static func nkvd_ar_refusal(facts: Dictionary) -> Variant:
	var ids := nkvd_ar_candidates(facts.defenders)
	if not ids.is_empty() and not ids.has(facts.chosenId):
		return {"code": "smolensk:nkvd-ar", "message": "必须从防守堆叠的 NKVD 边防团中选择行动值单位"}
	return null


## 输入为战斗表的原始守方选择点数，在通规按攻击方退却抵消前调用。
## 强制损失的选点转换保留给通规；null 继续走常规处理。
static func nkvd_option_override(defenders: Array, chosen_id: String, original_points: int) -> Variant:
	if not nkvd_ar_candidates(defenders).has(chosen_id):
		return null
	return {"losses": maxi(0, original_points), "retreat": 0, "ignoreBecauseAttackerRetreated": false}


## §2.3c：到期批次不可留存，空军和 HQ/炮兵分别从死亡堆选择，调用方落实转化和重建。
static func frontal_reserve(data: Dictionary, date: String) -> Dictionary:
	for batch: Dictionary in data.frontalReserves:
		if batch.date == date:
			var plan := batch.duplicate(true)
			plan["freeRebuilds"] = [["IL.2"], ["hq", "artillery"]]
			return plan
	return {}


## §2.3d：苏联联合作炮时，所有参与的地面炮兵同格。
static func barrage_stack_refusal(facts: Dictionary) -> Variant:
	var firing_hexes: Array = facts.artilleryHexes
	if facts.side != "soviet" or firing_hexes.size() < 2:
		return null
	for hex: String in firing_hexes:
		if hex != firing_hexes[0]:
			return {"code": "smolensk:artillery-stack", "message": "苏军合并地面轰炸的炮兵须在同一格"}
	return null


## §2.3e、§4.1a：仅新建环形工事和切换到战略模式受日期限制。
static func operational_refusal(facts: Dictionary, data: Dictionary, ignore_limits: bool) -> Variant:
	if ignore_limits or facts.side != "soviet":
		return null
	if facts.operation == "strat-mode" and facts.date < data.stratModeFrom:
		return {"code": "smolensk:soviet-strat-date", "message": "苏军尚未开放战略模式"}
	if facts.operation == "hedgehog-build" and facts.date < data.hedgehogBuildFrom:
		return {"code": "smolensk:soviet-hedgehog-date", "message": "苏军尚未开放环形工事建造"}
	return null


## §2.4：当日各集团军独立记账，前一回合已释放的师不占当日名额。
static func mobilization_quota(data: Dictionary, date: String, army: String, already_released: int) -> int:
	for row: Dictionary in data.mobilization:
		if row.date == date and row.army == army:
			return maxi(0, int(row.unlockDivisions) - already_released)
	return 0


## remaining_locked 是当前仍锁定且可选择的师 ID。只能释放这些单位，且同批不能重复。
static func mobilization_plan(data: Dictionary, date: String, army: String,
		already_released: int, remaining_locked: Array, selected: Array) -> Dictionary:
	var quota := mobilization_quota(data, date, army, already_released)
	if selected.size() > quota:
		return Result.failure("smolensk:mobilization-quota", "选择超过该集团军当日剩余解锁名额")
	var seen := {}
	for id: String in selected:
		if seen.has(id) or not remaining_locked.has(id):
			return Result.failure("smolensk:mobilization-unit", "选择必须是尚未解锁的不同师")
		seen[id] = true
	return Result.success({"releaseIds": selected.duplicate(),
		"remainingRequired": mini(quota, remaining_locked.size()) - selected.size()})


static func mobilization_refusal(facts: Dictionary) -> Variant:
	if facts.locked and facts.operation in ["move", "rail", "breakdown", "edge-box", "overrun"]:
		return {"code": "smolensk:mobilization-locked", "message": "尚未动员的师不能移动或拆分"}
	return null
