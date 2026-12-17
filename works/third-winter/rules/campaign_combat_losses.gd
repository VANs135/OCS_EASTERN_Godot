extends RefCounted

## 剧本 01 战斗/轰炸损失落账（campaign-combat-losses.ts 的 GDScript 版）。
## OCS 4.3「4.6 团级当量」：多军力单位每损 1 点军力 RE 减 1，`currentRe = printedRe - stepsLost`。
## 整枚消灭进死人堆；轴心 Army/Army Group HQ 记苏军歼灭 VP，Corps HQ 掷 1 骰定恢复。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Victory := preload("res://works/third-winter/rules/campaign_victory.gd")
const CampaignAgs := preload("res://works/third-winter/rules/campaign_ags.gd")
const CampaignKessel := preload("res://works/third-winter/rules/campaign_kessel.gd")
const OpeningAlerts := preload("res://works/third-winter/rules/opening_alerts.gd")

const ARMY_HQ_DESTROYED_VP := 1
const ARMY_GROUP_HQ_DESTROYED_VP := 2
const ARMY_HQ_KINDS := ["army", "pz_army"]
const ARMY_GROUP_HQ_KINDS := ["ags"]
const CORPS_HQ_KINDS := ["corps", "pz_corps"]


static func remaining(unit: Dictionary) -> int:
	return maxi(0, int(unit.get("printedSteps", 1)) - int(unit.get("stepsLost", 0)))


## 4.6：RE 是印值（营 ½、连 ¼），剩余 RE 按印值减已损步数，不做取整。
static func current_re_after(unit: Dictionary, losses: int) -> float:
	return float(unit.get("printedRe", 0.0)) - int(unit.get("stepsLost", 0)) - losses


## allocation: {unitId: steps}。校验全部通过才落地，失败不改盘也不消耗骰。
static func apply(state: Dictionary, allocation: Dictionary, data: Dictionary = {}) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var units: Dictionary = next.get("opening", {}).get("units", {})
	var recoveries: Array = (next.get("hqRecoveries", []) as Array).duplicate(true)
	var destroyed: Array = (next.get("destroyedUnits", []) as Array).duplicate(true)
	var rng: Dictionary = next.get("rng", {})
	for raw_id: Variant in allocation:
		var unit_id := str(raw_id)
		var steps := int(allocation[raw_id])
		if not units.has(unit_id):
			return Result.failure("loss_unit", "承受损失的算子不在盘面：%s" % unit_id)
		var unit: Dictionary = units[unit_id]
		var left := remaining(unit)
		if steps < 1 or steps > left:
			return Result.failure("loss_steps", "损失步数不合法：%s" % unit_id)
		if steps < left:
			var re := current_re_after(unit, steps)
			if re <= 0.0:
				return Result.failure("loss_re", "损失后剩余 RE 不合法：%s" % unit_id)
			unit["stepsLost"] = int(unit.get("stepsLost", 0)) + steps
			unit["currentRe"] = re
			continue
		var kind := str(unit.get("hqKind", ""))
		# TTW 3.3a-D：方面军 HQ 不可消灭；整枚损失时保留最后一步，由
		# campaign_front_hq.enforce 在敌入/断铁时负责位移。
		if kind == "front":
			var printed := maxi(1, int(unit.get("printedSteps", 1)))
			unit["stepsLost"] = printed - 1
			unit["currentRe"] = maxi(1, int(unit.get("printedRe", 1)) - int(unit.get("stepsLost", 0)))
			next["frontHqSurvived"] = {"unit": unit_id, "turn": int(next.get("turn", 1))}
			continue
		if str(unit.get("side", "")) == "axis" and str(unit.get("kind", "")) == "hq":
			# TTW 2.3a：Kessel HQ 被战斗摧毁后不进普通军/集团军重建账，3 回合后返还。
			if CampaignKessel.is_kessel_unit(unit, data):
				var kessel_returns: Dictionary = (next.get("kesselReturns", {}) as Dictionary).duplicate(true)
				kessel_returns[str(unit.get("definition", ""))] = \
					int(next.get("turn", 1)) + CampaignKessel.RETURN_TURNS
				next["kesselReturns"] = kessel_returns
			elif kind in ARMY_GROUP_HQ_KINDS:
				Victory.credit(next, "ag_south_hq_destroyed", ARMY_GROUP_HQ_DESTROYED_VP, unit_id)
				recoveries.append(_recovery(unit_id, unit, kind, "free-rebuild", 0, next))
				# TTW 2.3c-G：AGS 被毁至重建完成期间，轴心进攻 -1、防御 +1。
				CampaignAgs.mark_destroyed(next)
			elif kind in ARMY_HQ_KINDS:
				Victory.credit(next, "hq_eliminated", ARMY_HQ_DESTROYED_VP, unit_id)
				recoveries.append(_recovery(unit_id, unit, kind, "free-rebuild", 0, next))
			elif kind in CORPS_HQ_KINDS and _is_german(unit, data):
				var draw: Dictionary = Rng.roll_die(rng)
				if not draw.get("ok", false):
					return draw
				rng = draw.value.rng
				var die := int(draw.value.value)
				recoveries.append(_recovery(unit_id, unit, kind,
					"free-rebuild" if die <= 3 else "dead-pile", die, next))
		unit["hex"] = ""
		unit["deadPile"] = true
		unit["outOfSupply"] = false
		unit["currentRe"] = 0
		unit["stepsLost"] = int(unit.get("printedSteps", 1))
		destroyed.append({"id": unit_id, "definition": str(unit.get("definition", "")),
			"side": str(unit.get("side", "")), "kind": str(unit.get("kind", "")),
			"turn": int(next.get("turn", 1))})
		# TTW 2.4b：警戒营被消灭后回到离图 Alert 池。
		OpeningAlerts.return_to_pool(next, unit, data)
	next["hqRecoveries"] = recoveries
	next["destroyedUnits"] = destroyed
	next["rng"] = rng
	return Result.success(next)


## TTW 2.3d：只有德军军 HQ 在整枚损失后掷骰免费重建；罗马尼亚/匈牙利军 HQ 直接进死亡堆。
static func _is_german(unit: Dictionary, data: Dictionary) -> bool:
	var nation := str(unit.get("nation", ""))
	if nation != "":
		return nation == "Ge"
	var definition := str(unit.get("definition", ""))
	var profiles: Dictionary = data.get("view", {}).get("catalog", {}).get("rebuild", {})
	var profile: Variant = profiles.get(definition)
	if profile is Dictionary:
		nation = str((profile as Dictionary).get("nation", ""))
	if nation != "":
		return nation == "Ge"
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var definition_row: Variant = definitions.get(definition)
	if definition_row is Dictionary:
		var name := str((definition_row as Dictionary).get("name", ""))
		if name.begins_with("Rum "):
			return false
		if name.begins_with("Hun "):
			return false
	# 旧调用没有 data 时保持原行为；生产入口都会传 data。
	return true


## TTW 2.3b/d：下一个轴心增援阶段可免费重建；苏军先手的苏军回合内当回合即可用。
static func _recovery(unit_id: String, unit: Dictionary, kind: String, outcome: String, die: int,
		state: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var same_turn := str(cursor.get("phasing", "")) == "soviet" and str(cursor.get("first", "")) == "soviet"
	var entry := {"id": unit_id, "definition": str(unit.get("definition", "")),
		"kind": kind, "result": outcome, "turn": int(state.get("turn", 1)),
		"availableTurn": int(state.get("turn", 1)) + (0 if same_turn else 1)}
	if die > 0:
		entry["die"] = die
	return entry
