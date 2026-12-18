extends RefCounted

## TTW 3.3c–e：方面军姿态、切换窗口、计时与移动/轰炸限制。
##
## 原文（TTW Exclusive Rules 3.3c–e）：
## - Offensive 只能在苏军增援阶段开始时切换，最多两个方面军同时处于 Offensive；
##   Offensive Front HQ 不能移动，只有 Offensive 方面军可以用炮兵标记。
## - Regrouping 只能在苏军增援阶段结束时切换；Front HQ 可沿铁路移动，费用 5 RE，
##   不能停在另一 Front HQ 20 格内、不能停在有补给的轴心战斗单位 5 格内；
##   1/2 乌克兰不得南于 C/D 图 xx.25，3/4 乌克兰不得北于 A/B 图 xx.05，
##   1944-04-01 后 2 乌克兰可到 C/D 图 xx.20（含）。
## - Offensive 至少 3 回合、最多 9 回合；Regrouping 至少 3 回合。
## - 随机事件可改写 `lockOffensiveUntilTurn` 与 `maxOffensiveTurns`。
##
## 本模块只落可从现有数据判定的部分：Front HQ、姿态、计时、切换、Front HQ 移动、
## 轰炸资格与进攻 AR。方面军边界/Army HQ 隶属的守势收益仍走 `campaign_posture`
## 既有的 `benefit_eligible` 判据，边界几何由剧本数据补入后自动生效。

const Result := preload("res://scripts/core/result.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CombatSupply := preload("res://scripts/rules/series/combat_supply.gd")

const TYPE_CHANGE := "change-campaign-front-posture"
const POSTURES := ["offensive", "regrouping"]
const MAX_OFFENSIVE := 2
const MIN_TURNS := 3
const MAX_OFFENSIVE_TURNS := 9
const REGROUPING_RAIL_RE := 5.0
const OTHER_FRONT_HQ_DISTANCE := 20
const AXIS_COMBAT_DISTANCE := 5

const DEFENSIVE_BARRAGE := {
	"table": "barrage", "column": "12-16", "shifts": 0, "supplyCost": 0,
	"requiresArtillery": false, "timing": "after-combat-sequence-step-2",
	"appliesTo": ["combat", "overrun"], "per": "attacking-stack",
}
const DEFENDING_AR_BONUS := 1
const ATTACKING_AR_PENALTY := 2
## 3.3d 末条：每个 Front HQ 每回合最多 2 SP 进攻补给。1 SP = 4T，故上限 8T。
const ATTACK_SUPPLY_LIMIT_PER_TURN := 2
const ATTACK_SUPPLY_TOKENS_PER_SP := 4
const ATTACK_SUPPLY_LIMIT_TOKENS := ATTACK_SUPPLY_LIMIT_PER_TURN * ATTACK_SUPPLY_TOKENS_PER_SP


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if actor != "soviet":
		return Result.failure("campaign_posture_side", "只有苏军可以调整方面军姿态")
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement" or str(cursor.get("phasing", "")) != "soviet":
		return Result.failure("campaign_posture_phase", "方面军姿态只在苏军增援阶段调整")
	var target := str(action.get("posture", ""))
	if target not in POSTURES:
		return Result.failure("campaign_posture_target", "姿态必须是 offensive 或 regrouping")
	var number := int(action.get("front", 0))
	var front := front_by_number(state, number)
	if front.is_empty():
		return Result.failure("campaign_posture_front", "请选择剧本中的苏军方面军")
	if str(front.get("posture", "")) == target:
		return Result.failure("campaign_posture_same", "该方面军已处于此姿态")
	# 剧本锁定（如 07 p.49：第 1、第 2 乌克兰全程进攻）：玩家不能改姿态。
	if bool(front.get("alwaysOffensive", false)):
		return Result.failure("campaign_posture_scenario_locked", "本剧本该方面军全程进攻，姿态不可调整")
	var checked := _check_switch(state, front, str(front.get("posture", "")), target, int(state.get("turn", 1)))
	if not checked.ok:
		return checked
	var next: Dictionary = state.duplicate(true)
	var next_front := front_by_number(next, number)
	next_front["posture"] = target
	next_front["turnsInPosture"] = 1
	next_front["postureChangedTurn"] = int(state.get("turn", 1))
	var log: Array = (next.get("campaign", {}).get("postureChangeLog", []) as Array).duplicate(true)
	log.append({"front": number, "from": str(front.get("posture", "")), "to": target,
		"turn": int(state.get("turn", 1)), "revision": int(state.get("revision", 0)) + 1})
	var campaign: Dictionary = next.get("campaign", {})
	campaign["postureChangeLog"] = log
	next["campaign"] = campaign
	return Result.success(next)


static func _check_switch(state: Dictionary, front: Dictionary, current: String, target: String, turn: int) -> Dictionary:
	if target == "offensive":
		var window: Dictionary = state.get("reinforcement", {}).get("window", {})
		if str(state.get("reinforcement", {}).get("stage", "")) != "ordinary" \
				or str(window.get("segment", "")) != "scheduled" \
				or not (window.get("settledOrders", []) as Array).is_empty():
			return Result.failure("campaign_posture_window", "Offensive 只能在苏军增援阶段开始时切换")
		if offensive_count(state) >= MAX_OFFENSIVE:
			return Result.failure("campaign_posture_limit", "同时最多两个方面军处于 Offensive")
		var lock: Variant = front.get("lockOffensiveUntilTurn")
		if lock != null and turn < int(lock):
			return Result.failure("campaign_posture_locked", "该方面军仍受随机事件的进攻锁定")
		# 3.3e 原例：1 Oct 切 Regrouping 时计第 1 回合，5 Oct 第 2、8 Oct 第 3（卡面
		# 第 3 格），12 Oct 再往右才进 Ready（第 4 回合）——「After three turns」才可
		# 按 3.3c 在增援阶段开始时转回 Offensive，所以门槛是 turnsInPosture > 最短回合数。
		if int(front.get("turnsInPosture", 0)) <= int(front.get("minTurnsInPosture", MIN_TURNS)):
			return Result.failure("campaign_posture_minimum", "该方面军尚未完成当前姿态的最短 3 回合")
		return Result.success({})
	if target == "regrouping":
		var window: Dictionary = state.get("reinforcement", {}).get("window", {})
		var end_ok := str(window.get("segment", "")) == "rebuild-consolidate" \
			or str(state.get("reinforcement", {}).get("stage", "")) == "closing"
		if not end_ok:
			return Result.failure("campaign_posture_window", "Regrouping 只能在苏军增援阶段结束时切换")
		if int(front.get("turnsInPosture", 0)) < int(front.get("minTurnsInPosture", MIN_TURNS)) \
				or (current == "offensive" and int(front.get("turnsInPosture", 0)) < MIN_TURNS):
			return Result.failure("campaign_posture_minimum", "该方面军尚未完成当前姿态的最短 3 回合")
		return Result.success({})
	return Result.failure("campaign_posture_target", "未知方面军姿态")


## 3.3e「must do so after nine turns」：攻势标记从第 1 格起每回合右移一格，第 9 格
## 是最后一个黑色数字格，第 10 格才是红底 Regroup Required——走到第 10 格（计时 =
## 上限 + 1）的那次苏军增援阶段结束时必须切回 Regrouping。
## 剧本锁定「全程进攻」的方面军（04/07 的 alwaysOffensive）不能切换姿态，不受该上限约束。
static func required(state: Dictionary) -> Array:
	var due := []
	for front: Dictionary in fronts(state):
		if bool(front.get("alwaysOffensive", false)):
			continue
		if str(front.get("posture", "")) == "offensive" \
				and int(front.get("turnsInPosture", 0)) > int(front.get("maxOffensiveTurns", MAX_OFFENSIVE_TURNS)):
			due.append(int(front.get("front", 0)))
	return due


static func advance_posture(state: Dictionary) -> void:
	if int(state.get("turn", 1)) <= 1:
		return
	var next_fronts := fronts(state).duplicate(true)
	var turn := int(state.get("turn", 1))
	for front: Dictionary in next_fronts:
		front["turnsInPosture"] = int(front.get("turnsInPosture", 0)) + 1
		# TTW 1.9 R-55-56：事件把方面军临时改为 Regrouping，只持续本回合；
		# 下一回合增援阶段恢复原姿态，缺的那回合仍计入 3.3e 的 9 回合上限。
		var until: Variant = front.get("temporaryRegroupingUntilTurn")
		if until != null and turn >= int(until):
			if str(front.get("posture", "")) == "regrouping" and front.has("returnPosture"):
				front["posture"] = str(front.get("returnPosture", "offensive"))
			front.erase("temporaryRegroupingUntilTurn")
			front.erase("returnPosture")
	_set_campaign_field(state, "fronts", next_fronts)


static func fronts(state: Dictionary) -> Array:
	return state.get("campaign", {}).get("fronts", [])


static func front_by_number(state: Dictionary, number: int) -> Dictionary:
	for front: Dictionary in fronts(state):
		if int(front.get("front", 0)) == number:
			return front
	return {}


static func front_of_hq(state: Dictionary, hq_id: String) -> Dictionary:
	for front: Dictionary in fronts(state):
		if str(front.get("hqId", "")) == hq_id:
			return front
	return {}


static func front_of_hex(state: Dictionary, hex: String) -> int:
	return int((state.get("campaign", {}).get("frontBoundaries", {})
		.get("ownership", {}) as Dictionary).get(hex, 0))


static func offensive_count(state: Dictionary) -> int:
	var count := 0
	for front: Dictionary in fronts(state):
		if str(front.get("posture", "")) == "offensive":
			count += 1
	return count


static func posture_of_unit(state: Dictionary, unit: Dictionary) -> String:
	var hq := front_of_hq(state, str(unit.get("id", "")))
	return str(hq.get("posture", ""))


## Front HQ 的地面移动限制：Offensive 不能移动；Regrouping 只能走铁路。
static func ground_move_blocked(state: Dictionary, unit: Dictionary, unit_id: String = "") -> String:
	if unit.get("hqKind") != "front":
		return ""
	var id := unit_id if unit_id != "" else str(unit.get("id", ""))
	var front := front_of_hq(state, id)
	if front.is_empty():
		return ""
	if str(front.get("posture", "")) == "offensive":
		return "campaign_posture_front_immobile"
	if str(front.get("posture", "")) == "regrouping":
		return "campaign_posture_front_rail_only"
	return ""


## 3.3d-A：Regrouping Front HQ 的铁路终点限制。
static func rail_destination_error(state: Dictionary, data: Dictionary, front: Dictionary, hex: String) -> String:
	if hex == "":
		return "campaign_posture_front_destination"
	var row := _map_row(hex)
	var letter := hex.substr(0, 1).to_upper()
	var number := int(front.get("front", 0))
	if number in [1, 2] and letter in ["C", "D"]:
		var south_limit := 20 if number == 2 and _after_april_first(state) else 25
		# 行号朝上：xx.25 是南界，row 小于 25 才是南于该线。
		if row < south_limit:
			return "campaign_posture_front_latitude"
	if number in [3, 4] and letter in ["A", "B"] and row > 5:
		# 行号朝上：xx.05 是北界，row 大于 5 才是北于该线。
		return "campaign_posture_front_latitude"
	for other: Dictionary in fronts(state):
		if int(other.get("front", 0)) == number:
			continue
		var hq: Dictionary = state.get("opening", {}).get("units", {}).get(str(other.get("hqId", "")), {})
		var other_hex := str(hq.get("hex", ""))
		if other_hex != "" and _distance(hex, other_hex) <= OTHER_FRONT_HQ_DISTANCE:
			return "campaign_posture_front_hq_distance"
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != "axis" or unit.get("combat") != true:
			continue
		var unit_hex := str(unit.get("hex", ""))
		if unit_hex == "":
			continue
		if _distance(hex, unit_hex) <= AXIS_COMBAT_DISTANCE:
			return "campaign_posture_front_axis_distance"
	return ""


static func rail_cost(front: Dictionary) -> float:
	return REGROUPING_RAIL_RE if str(front.get("posture", "")) == "regrouping" else -1.0


## 3.3b-E：Front HQ 指挥半径内的补给不得经铁路/运输点运出该方面军边界。
## 无边界或起点不在任何 Front HQ 指挥半径内时返回空串（不启用）。
static func supply_transport_error(state: Dictionary, data: Dictionary, origin: String,
		destination: String) -> String:
	if origin == "" or destination == "" or front_of_hex(state, origin) <= 0:
		return ""
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for front: Dictionary in fronts(state):
		var hq: Dictionary = units.get(str(front.get("hqId", "")), {})
		var hq_hex := str(hq.get("hex", ""))
		if hq_hex == "":
			continue
		if not FrontBarrage.command_hexes(state, data, hq_hex).has(origin):
			continue
		if front_of_hex(state, destination) != int(front.get("front", 0)):
			return "campaign_posture_supply_boundary"
		return ""
	return ""


## 3.3b-E 的路径版：不能只看起点/终点，补给途经的每一格都不得离开该方面军。
## 逐段以“当前所在格”判定；补给在半径外装车、驶入半径后再驶出，同样会被拦住。
static func supply_transport_path_error(state: Dictionary, data: Dictionary, origin: String,
		path: Array) -> String:
	var current := origin
	for value: Variant in path:
		var destination := str(value)
		var error := supply_transport_error(state, data, current, destination)
		if error != "":
			return error
		current = destination
	return ""


## 3.3d-B/C：Regrouping 方面军边界内、可取得 trace 的单位不得发起炮兵弹幕。
static func barrage_blocked(state: Dictionary, data: Dictionary, unit: Dictionary) -> bool:
	return benefit_eligible(unit_facts(state, data, unit))


## 3.3d-B：来自 Regrouping 方面军边界内、可取得 trace 的进攻单位领队 AR -2。
static func attack_ar_penalty(state: Dictionary, data: Dictionary, unit: Dictionary) -> int:
	return ATTACKING_AR_PENALTY if benefit_eligible(unit_facts(state, data, unit)) else 0


const ATTACK_SUPPLY_LEDGER := "attackSupplyByFront"


## 3.3d 末条：每个 Front HQ 每回合最多 2 SP 进攻补给。
## 无方面军边界时按 Front HQ 指挥半径认领攻击格；都不在半径内则不计账（不阻塞既有剧本）。
static func attacking_front_of_hex(state: Dictionary, data: Dictionary, hex: String) -> int:
	if hex == "":
		return 0
	var direct := front_of_hex(state, hex)
	if direct > 0:
		return direct
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for front: Dictionary in fronts(state):
		var hq: Dictionary = units.get(str(front.get("hqId", "")), {})
		var hq_hex := str(hq.get("hex", ""))
		if hq_hex != "" and FrontBarrage.command_hexes(state, data, hq_hex).has(hex):
			return int(front.get("front", 0))
	return 0


static func attack_supply_usage(state: Dictionary, data: Dictionary, units: Dictionary, attackers: Array,
		internal: Array = []) -> Dictionary:
	var usage := {}
	for raw: Variant in attackers:
		var id := str(raw)
		# OCS 12.4：使用部队储备的单位不从 SP 付款，不占方面军 2 SP 额度。
		if internal.has(id):
			continue
		var unit: Dictionary = units.get(id, {})
		if unit.is_empty():
			continue
		var front := attacking_front_of_hex(state, data, str(unit.get("hex", "")))
		if front <= 0:
			continue
		var cost := CombatSupply.attack_supply_cost(unit)
		usage[str(front)] = float(usage.get(str(front), 0.0)) + float(cost)
	return usage


## 返回本回合各 Front 已用进攻补给（单位 T），供提交后累计。
static func attack_supply_check(state: Dictionary, data: Dictionary, units: Dictionary, attackers: Array,
		internal: Array = []) -> Dictionary:
	var turn := int(state.get("turn", 1))
	var usage := attack_supply_usage(state, data, units, attackers, internal)
	var ledger: Dictionary = state.get("campaign", {}).get(ATTACK_SUPPLY_LEDGER, {})
	var row: Dictionary = ledger.get(str(turn), {}) if ledger.get(str(turn), {}) is Dictionary else {}
	for front: String in usage:
		var used := float(row.get(front, 0.0))
		if used + float(usage[front]) > float(ATTACK_SUPPLY_LIMIT_TOKENS) + 0.001:
			return Result.failure("campaign_attack_supply_cap",
				"方面军 %s 本回合进攻补给已达 2 SP（%dT）上限" % [front, ATTACK_SUPPLY_LIMIT_TOKENS])
	return Result.success({"turn": turn, "usage": usage})


static func commit_attack_supply(state: Dictionary, pending: Dictionary) -> void:
	var usage: Dictionary = pending.get("usage", {})
	if usage.is_empty():
		return
	var turn := str(int(pending.get("turn", state.get("turn", 1))))
	var campaign: Dictionary = state.get("campaign", {})
	var ledger: Dictionary = campaign.get(ATTACK_SUPPLY_LEDGER, {})
	var row: Dictionary = ledger.get(turn, {}) if ledger.get(turn, {}) is Dictionary else {}
	for front: String in usage:
		row[front] = float(row.get(front, 0.0)) + float(usage[front])
	ledger[turn] = row
	campaign[ATTACK_SUPPLY_LEDGER] = ledger
	state["campaign"] = campaign


static func attack_supply_used(state: Dictionary, front: int, turn: int) -> float:
	var ledger: Dictionary = state.get("campaign", {}).get(ATTACK_SUPPLY_LEDGER, {})
	var row: Dictionary = ledger.get(str(turn), {}) if ledger.get(str(turn), {}) is Dictionary else {}
	return float(row.get(str(front), 0.0))



static func _map_row(hex: String) -> int:
	var dot := hex.find(".")
	if dot < 0:
		return -1
	return int(hex.substr(dot + 1))


static func _after_april_first(state: Dictionary) -> bool:
	var date := str(state.get("when", {}).get("date", ""))
	if date.length() < 10:
		return false
	var month := int(date.substr(5, 2))
	var day := int(date.substr(8, 2))
	return month > 4 or (month == 4 and day >= 1)


## 平面六角距离；A/B/C/D 图幅偏移与岸别模块一致。
static func _distance(a: String, b: String) -> int:
	var left := _plane(a)
	var right := _plane(b)
	return (absi(left.x - right.x) + absi(left.y - right.y) + absi(left.z - right.z)) / 2


static func _plane(hex: String) -> Vector3i:
	var letter := hex.substr(0, 1).to_upper()
	var dot := hex.find(".")
	var col := int(hex.substr(1, dot - 1))
	var row := int(hex.substr(dot + 1))
	var q := col
	var r := row - int(floor(float(col - 1) / 2.0))
	if letter == "B":
		q += 62
	elif letter == "C":
		r -= 34
	elif letter == "D":
		q += 62
		r -= 34
	var x := q
	var z := r
	var y := -x - z
	return Vector3i(x, y, z)


## 资格谓词：边界内、从 Assigned Army HQ 可 trace、该 Army HQ 在 Front HQ
## Command Radius 内、且该方面军处于 Regrouping Posture，四项缺一不可。
static func benefit_eligible(facts: Dictionary) -> bool:
	return bool(facts.get("withinFrontBoundary", false)) \
		and bool(facts.get("traceFromAssignedArmyHq", false)) \
		and bool(facts.get("armyHqInCommandRadius", false)) \
		and str(facts.get("posture", "")) == "regrouping"


static func defensive_barrages(attacking_stacks: Array, defender_eligible: bool) -> Array:
	if not defender_eligible:
		return []
	var targets := []
	for stack: Variant in attacking_stacks:
		var hex := str(stack)
		if hex != "" and not targets.has(hex):
			targets.append(hex)
	return targets


## 3.3b 的边界/编属由玩家在苏军增援阶段输入，剧本包不再需要静态
## `frontBoundaries` / `assignedArmyHqs`。此函数只保留给调用方问“规则是否可用”，
## 具体边界仍由 `front_of_hex` 与 `frontAssignments` 判定。
static func posture_data_available(_data: Dictionary) -> bool:
	return true


static func unit_facts(state: Dictionary, data: Dictionary, unit: Dictionary) -> Dictionary:
	var hex := str(unit.get("hex", ""))
	var scenario_value: Variant = data.get("view", {}).get("scenario", {})
	var scenario: Dictionary = scenario_value if scenario_value is Dictionary else {}
	var explicit_value: Variant = scenario.get("postureFacts", {})
	var explicit: Dictionary = explicit_value if explicit_value is Dictionary else {}
	if explicit.has(hex) and explicit[hex] is Dictionary:
		var given: Dictionary = (explicit[hex] as Dictionary).duplicate(true)
		given["hex"] = hex
		return given
	var state_front := front_of_hex(state, hex)
	var front_id := str(state_front) if state_front > 0 else _front_of_hex(scenario, hex, int(state.get("turn", 1)))
	var front := front_by_number(state, int(front_id)) if front_id != "" else {}
	var in_radius := false
	var trace := false
	if not front.is_empty():
		var units: Dictionary = state.get("opening", {}).get("units", {})
		var front_hq: Dictionary = units.get(str(front.get("hqId", "")), {})
		var command := FrontBarrage.command_hexes(state, data, str(front_hq.get("hex", "")))
		var network := CampaignSupply.network_for(state, data, "soviet")
		var assignments: Dictionary = state.get("campaign", {}).get("frontAssignments", {})
		for army_id: String in assignments:
			if int(assignments[army_id]) != int(front.get("front", 0)):
				continue
			var army: Dictionary = units.get(army_id, {})
			if army.is_empty() or not command.has(str(army.get("hex", ""))):
				continue
			in_radius = true
			if network.in_throw_range(army_id, hex):
				trace = true
				break
	return {
		"hex": hex,
		"withinFrontBoundary": front_id != "",
		"traceFromAssignedArmyHq": trace,
		"armyHqInCommandRadius": in_radius,
		"posture": str(front.get("posture", "")),
	}


## 3.3d-B 是按单位判定：返回堆叠中每一个真正合格的单位，而不是“堆里有一个就整堆免”。
static func defender_eligible_ids(state: Dictionary, data: Dictionary, defenders: Array) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var result := []
	for raw: Variant in defenders:
		var id := str(raw)
		var unit: Dictionary = units.get(id, {})
		if not unit.is_empty() and benefit_eligible(unit_facts(state, data, unit)):
			result.append(id)
	return result


## 兼容旧调用：只回答“堆里是否至少有一个合格单位”。费用/半强度必须用上面的 ID 列表。
static func defender_eligible(state: Dictionary, data: Dictionary, defenders: Array) -> bool:
	return not defender_eligible_ids(state, data, defenders).is_empty()


static func plan_defensive_barrages(state: Dictionary, data: Dictionary, attacker_side: String,
		attackers: Array, defenders: Array) -> Array:
	if attacker_side != "axis" or defender_eligible_ids(state, data, defenders).is_empty():
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var plan := []
	var seen := {}
	for raw: Variant in attackers:
		var hex := str(units.get(str(raw), {}).get("hex", ""))
		if hex == "" or seen.has(hex):
			continue
		seen[hex] = true
		var barrage := DEFENSIVE_BARRAGE.duplicate(true)
		barrage["target"] = hex
		barrage["side"] = attacker_side
		barrage["resolved"] = false
		plan.append(barrage)
	return plan


static func _front_of_hex(scenario: Dictionary, hex: String, turn: int) -> String:
	for raw: Variant in (scenario.get("frontBoundaries", []) as Array):
		if not raw is Dictionary:
			continue
		var boundary: Dictionary = raw
		var from_turn := int(boundary.get("effectiveFromTurn", 0))
		var until_turn := int(boundary.get("fixedUntilTurn", from_turn))
		if turn < from_turn or turn > until_turn:
			continue
		var ownership_value: Variant = boundary.get("hexOwnership", {})
		if ownership_value is Dictionary and (ownership_value as Dictionary).has(hex):
			return str((ownership_value as Dictionary)[hex])
	return ""


static func _set_campaign_field(state: Dictionary, key: String, value: Variant) -> void:
	var campaign: Dictionary = state.get("campaign", {})
	campaign[key] = value
	state["campaign"] = campaign
