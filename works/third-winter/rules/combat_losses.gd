extends RefCounted

## OCS v4.3 §9.11 战斗损失分配与落地（src/match/scorpion-combat-losses.ts、scorpion-losses.ts）。
## AR 领导单位承受第一点损失；损失超过单位数时先各摊一点再允许第二点（逐轮均摊）。
## 步损经 step_loss.gd 分流：残部回池 / 警戒营回池 / 死人堆；合格轴心师打光即按 TTW 2.4d
## 在盘面生成残部。
## 本轮缺口：Kessel 司令部离场后的 kesselReturns 返还回合未结算。

const Result := preload("res://scripts/core/result.gd")
const StepLoss := preload("res://scripts/rules/series/step_loss.gd")
const SeriesLossOrder := preload("res://scripts/rules/series/combat_loss_order.gd")
const SupplyPosition := preload("res://works/third-winter/rules/supply_position.gd")
const SupplyTrace := preload("res://works/third-winter/rules/supply_trace.gd")
const Remnants := preload("res://works/third-winter/rules/remnants.gd")


## 存活步数（TTW 2.4b 口径，下限 1）。
static func remaining(unit: Dictionary) -> int:
	return StepLoss.remaining(unit)


## 剧本册 08 p.53：轴心单位在“损失发生的那一刻”是否断补。
## 战斗损失、损耗、炮兵/空中轰炸三种消灭路径共用这一口径。
static func axis_out_of_trace(state: Dictionary, unit: Dictionary, data: Dictionary) -> bool:
	if unit.is_empty() or str(unit.get("side", "")) != "axis":
		return false
	var position := SupplyPosition.position(state.get("units", {}), state.get("railControl", {}),
		"axis", data)
	var weather := str(state.get("turn", {}).get("weather", {}).get("ground", "dry"))
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var network := SupplyTrace.network_for(data, graph, position, "axis", weather)
	var mobility := str(unit.get("traceDrawMobility", unit.get("mobility", "wheel")))
	return not network.has_trace(str(unit.get("hex", "")), mobility)


## 剧本册 08 p.53：断补轴心单位每损失一步记 1 VP；账本与突然死亡判定与战斗损失同源。
static func award_isolated_steps(state: Dictionary, steps: int) -> Dictionary:
	if steps <= 0:
		return state
	var vp: int = int(state.get("arrival", {}).get("sovietVp", 0)) + steps
	var arrival: Dictionary = state.get("arrival", {}).duplicate(true)
	arrival["sovietVp"] = vp
	state["arrival"] = arrival
	state["victory"] = _sudden_death(int(state.get("turn", {}).get("number", 1)), vp)
	return state


## §9.11c 军力损失分配校验：参战资格在本层核对，逐轮均摊判定在通规 combat_loss_order.gd。
## 返回 Result.success({ allocation: { unitId: steps } })。
static func validate_loss_order(state: Dictionary, participants: Array, leader: String,
		order: Array, required: int) -> Dictionary:
	var remaining := {}
	for id: String in participants:
		var unit: Dictionary = state.get("units", {}).get(id, {})
		if unit.is_empty():
			return Result.failure("loss_participant", "参战算子不在盘面：%s" % id)
		remaining[id] = StepLoss.remaining(unit)
	return SeriesLossOrder.validate(remaining, str(leader), order, required)


## 按分配落地步损。allocation 为 { unitId: steps }；remnants 为本轮玩家指定的残部落点
## 名单 [{ divisionId, hex }]。返回 Result.success({ state, vp, isolated, remnants, pendingKessel })。
static func apply_losses(state: Dictionary, allocation: Dictionary, data: Dictionary,
		_board: Variant = null, remnants: Array = []) -> Dictionary:
	var vp: int = int(state.get("arrival", {}).get("sovietVp", 0))
	var choices := {}
	for remnant: Dictionary in remnants:
		choices[str(remnant.get("divisionId", ""))] = str(remnant.get("hex", ""))
	if remnants.size() > 0 and choices.size() != remnants.size():
		return Result.failure("remnant_choice", "每枚可生成残部的师只能选择一个落点")
	var current: Dictionary = state.duplicate(true)
	var isolated: Array = []
	var placed_remnants: Array = []
	var pending_kessel: Array = []
	for id: String in allocation:
		var steps := int(allocation[id])
		var unit: Dictionary = current.get("units", {}).get(id, {})
		if unit.is_empty():
			return Result.failure("loss_unit", "承受损失的算子不在盘面：%s" % id)
		var isolated_flag := axis_out_of_trace(current, unit, data)
		var lost: Dictionary = StepLoss.apply(current, {id: steps}, data)
		if not lost.ok:
			return lost
		current = lost.value
		var headquarters: Variant = unit.get("headquarters")
		if headquarters is Dictionary and headquarters.get("kessel") == true and not current.get("units", {}).has(id):
			## TTW 2.3a：Kessel 司令部被毁或离场后三回合方可再放，返回账本随损失一起落盘。
			var returns: Dictionary = current.get("kesselReturns", {}).duplicate()
			returns[str(unit.get("definition", ""))] = int(current.get("turn", {}).get("number", 1)) + 3
			current["kesselReturns"] = returns
			pending_kessel.append({"unitId": id, "definition": str(unit.get("definition", "")),
				"availableFromTurn": int(current.get("turn", {}).get("number", 1)) + 3})
		var placed_remnant := false
		if str(unit.get("side", "")) == "axis" and not current.get("units", {}).has(id):
			## TTW 2.4d：合格轴心师打光即生成残部；非师级 / 非合格单位留在死人堆，不进残部。
			var requested: Variant = choices.get(id, null)
			if requested == null:
				var candidates: Array = Remnants.destinations(current, unit, data)
				if candidates.size() > 1:
					var choice_failure := Result.failure("remnant_choice", "请为该师选择残部落点")
					choice_failure["pending"] = {"kind": "combat-remnant", "divisionId": id,
						"hex": str(unit.get("hex", "")), "candidates": candidates}
					return choice_failure
			var place_res: Dictionary = Remnants.place(current, id, unit, requested, data)
			if not place_res.ok:
				return place_res
			current = place_res.value.state
			placed_remnant = place_res.value.placed
			if placed_remnant:
				placed_remnants.append({"divisionId": id,
					"remnantId": str(place_res.value.get("remnantId", "")),
					"hex": str(place_res.value.get("hex", ""))})
		## 剧本册 p.53：断补轴心单位按损失步数计 VP；否则生成残部的师记 1 VP。
		if isolated_flag:
			isolated.append({"unitId": id, "steps": steps})
			vp += steps
		elif placed_remnant:
			vp += 1
	if choices.size() > 0:
		for division_id: String in choices:
			var matched := false
			for entry: Dictionary in placed_remnants:
				if str(entry.get("divisionId", "")) == division_id:
					matched = true
					break
			if not matched:
				return Result.failure("remnant_unmatched", "残部落点须对应一枚被消灭的合格师")
	var victory: Variant = _sudden_death(int(current.get("turn", {}).get("number", 1)), vp)
	var arrival: Dictionary = current.get("arrival", {}).duplicate(true)
	arrival["sovietVp"] = vp
	current["arrival"] = arrival
	current["victory"] = victory
	return Result.success({"state": current, "vp": vp, "isolated": isolated,
		"remnants": placed_remnants, "pendingKessel": pending_kessel})


## 剧本册 p.53 突然死亡：第 3 回合起，VP ≤ -4 轴心大胜，≥ 20 苏军大胜。
static func _sudden_death(turn_number: int, vp: int) -> Variant:
	if turn_number < 3:
		return null
	if vp < -4:
		return {"outcome": "axis", "level": "major"}
	if vp > 19:
		return {"outcome": "soviet", "level": "major"}
	return null
