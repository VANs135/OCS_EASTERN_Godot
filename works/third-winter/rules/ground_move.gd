extends RefCounted

const Result := preload("res://scripts/core/result.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const GroundActivity := preload("res://scripts/rules/series/ground_activity.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const SupplyPosition := preload("res://works/third-winter/rules/supply_position.gd")
const Fuel := preload("res://works/third-winter/rules/fuel.gd")
const Activity := preload("res://works/third-winter/rules/ground_activity.gd")
const Capture := preload("res://works/third-winter/rules/capture.gd")
const Trainbusting := preload("res://scripts/rules/series/trainbusting.gd")
const SeriesZoc := preload("res://scripts/rules/series/zoc.gd")
const JansenFuel := preload("res://works/third-winter/rules/jansen_fuel.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")
const CampaignBridges := preload("res://works/third-winter/rules/campaign_bridges.gd")
const ScenarioJudges := preload("res://works/third-winter/rules/scenario_judges.gd")


## OCS v4.3 §6.1 / §14.8c — one normal single-counter ground move of src/match/scorpion-movement.ts.
## The whole route is checked before the board changes, so a rejected move leaves the ledger intact.
static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var unit_id := str(action.get("unitId", ""))
	var path: Array = []
	for hex: Variant in action.get("path", []):
		path.append(str(hex))
	## 桌面 `ground-move` 可以顺带付油：先按 TS `fuelScorpionMovement` 走单枚油源，
	## 付完再校验路线；油源可以是补给站/运输车，也可以是已加油司令部投送给独立单位。
	var hq_id := str(action.get("fuelHeadquartersId", ""))
	var fuel_paid := false
	var dump_id := str(action.get("fuelDumpId", ""))
	if not hq_id.is_empty() and not dump_id.is_empty():
		return Result.failure("fuel_source", "一枚算子只选一个油源")
	if not dump_id.is_empty():
		## TS `fuelScorpionMovement`：不需要付油（含批量油覆盖）的算子被硬塞油源是错误，不是免费加油。
		if Fuel.has_bulk_fuel(state, unit_id):
			return Result.failure("fuel_not_needed", "这枚算子已被批量油覆盖，不必再付油")
		var fueled := Fuel.fuel_with_dump(state, actor, unit_id, dump_id, data)
		if not fueled.ok:
			return fueled
		fuel_paid = true
	elif not hq_id.is_empty():
		if Fuel.has_bulk_fuel(state, unit_id):
			return Result.failure("fuel_not_needed", "这枚算子已被批量油覆盖，不必再付油")
		var thrown := Fuel.fuel_with_headquarters(state, actor, unit_id, hq_id, data)
		if not thrown.ok:
			return thrown
		fuel_paid = true
	var checked := check(state, actor, unit_id, path, data, fuel_paid)
	if not checked.ok:
		return Result.failure(str(checked.errorCode), str(checked.message))
	var spent: float = float(checked.spent)
	var from := str(checked.to)
	var activity := _activity(state)
	var spent_book: Dictionary = activity.spent.duplicate()
	var total_spent := float(spent_book.get(unit_id, 0)) + spent
	if floor(total_spent) == total_spent:
		spent_book[unit_id] = int(total_spent)
	else:
		spent_book[unit_id] = total_spent
	activity.spent = spent_book
	# OCS 4.5b：把这次借友军抵消穿过的 ZOC 格记进本阶段的抵消债。
	var debts: Array = activity.get("zocNegated", []) if activity.get("zocNegated") is Array else []
	debts = (debts as Array).duplicate()
	for hex: String in checked.get("zocNegated", []):
		if not debts.has(hex):
			debts.append(hex)
	if not debts.is_empty():
		activity.zocNegated = debts
	state.groundActivity = activity
	var entered := from
	state.units[unit_id].hex = entered
	## 9.14 / TS `resolveScorpionMoveEntries`：逐格过一遍进格夺取，路径中途挂起必须停在该格。
	## `resolve_entry` 返回新状态（不就地改），所以整条链按返回值往下走，最后以它为准。
	var working := state
	for index in path.size():
		var step_res := Capture.resolve_entry(working, actor, str(path[index]), [unit_id], data, false,
			path.slice(index + 1))
		if not step_res.ok:
			return step_res
		working = step_res.value
		if working.get("capture") != null and index != path.size() - 1:
			return Result.failure("capture_route_end", "本次移动必须以待决夺取格为终点")
	state = working
	var moved: Array = state.get("moved", [])
	var next_moved: Array = moved.duplicate()
	if not next_moved.has(unit_id):
		next_moved.append(unit_id)
	state.moved = next_moved
	state.overrunMarch = null
	var settled_activity := _activity(state)
	if state.units[unit_id].get("combat") == true:
		settled_activity.erase("transport")
	else:
		settled_activity.transport = {"unitId": unit_id, "enteredHex": true}
	state.groundActivity = settled_activity
	return Result.success(state)


## 同一套校验的纯函数版（不改盘面）：视图用它决定要不要给出「移动到 X」，
## 规则用它落地，两侧不会因为各写一份判断而漂移。
static func check(state: Dictionary, actor: String, unit_id: String, path: Array, data: Dictionary,
		fuel_paid: bool = false) -> Dictionary:
	if state.kind != "playing":
		return _refuse("match_not_started", "请先开始 08 对局")
	if state.get("victory") != null:
		return _refuse("match_over", "对局已结束")
	var cursor: Dictionary = state.cursor
	if str(cursor.get("phase")) not in ["movement", "reaction", "exploitation"]:
		return _refuse("movement_phase", "当前不在移动阶段")
	var acting := str(cursor.get("phasing"))
	if cursor.get("phase") == "reaction":
		acting = "axis" if acting == "soviet" else "soviet"
	if acting != actor:
		return _refuse("wrong_actor", "该方不能执行移动")
	if str(state.turn.weather.ground) == "thaw":
		return _refuse("movement_weather", "解冻天气禁止移动")
	var unit: Dictionary = state.get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side")) != actor:
		return _refuse("movement_unit", "请选择本方的地面算子")
	if unit.get("extender") != null:
		return _refuse("movement_unit", "延补队不能自行移动")
	if not Activity.can_move(unit, str(cursor.get("phase"))) or Activity.movement_segment_closed(state) \
			or (cursor.get("phase") == "exploitation" and not state.get("combatTargets", []).is_empty()):
		return _refuse("movement_phase", "该算子当前不能在此移动段行动")
	var allowance := Activity.allowance(unit, str(cursor.get("phase")), data)
	var activity := _activity(state)
	var paused: Dictionary = activity.get("transport", {}) if activity.get("transport") is Dictionary else {}
	var continuing: bool = unit.get("combat") != true and paused.get("unitId") == unit_id
	var prior_handling: bool = not state.get("moved", []).has(unit_id) and unit.get("combat") != true \
		and float(activity.spent.get(unit_id, 0)) > 0.0
	var continuation: bool = continuing or prior_handling
	if continuation:
		allowance -= float(activity.spent.get(unit_id, 0))
	if activity.airlifted.has(unit_id):
		allowance = minf(allowance, maxf(0.0, Activity.allowance(unit, str(cursor.get("phase")), data) / 2.0 \
			- float(activity.spent.get(unit_id, 0))))
	if allowance <= 0:
		return _refuse("movement_allowance", "该算子没有可用移动力")
	# OCS v4.3 §6.1 — a combat counter with a mechanised face needs fuel before it can use that face.
	# OCS v4.3 §12.5c — 批量油标记覆盖的算子不必再逐枚付油（`hasScorpionBulkFuel`）。
	if not fuel_paid and unit.get("combat") == true and UnitModel.is_fuel_mobility(unit.get("mobility")) \
			and unit.get("fueled") != true and not Fuel.has_bulk_fuel(state, unit_id):
		return _refuse("movement_fuel", "机械化战斗面需要先加油")
	var moved: Array = state.get("moved", [])
	if moved.has(unit_id) and not continuing:
		return _refuse("movement_spent", "该算子在本阶段已经移动")
	if path.is_empty():
		return _refuse("movement_path", "请选择移动路线")
	var position := SupplyPosition.position(state.get("units", {}), state.get("railControl", {}), actor, data)
	var blocked_by_combat: Array = position.enemyCombat
	var unnegated: Array = position.unnegatedEnemyZoc
	var enemy_sources: Array = data.get("view", {}).get("supplySources", {}).get(
		"soviet" if actor == "axis" else "axis", [])
	# OCS 5.8a：战略模式看**原始**敌方 ZOC，友方抵消不解除这条限制。
	var enemy_zoc: Array = position.get("enemyZoc", [])
	var strategic := Modes.is_strategic(unit)
	var graph: Dictionary = data.view.mapGraph
	var weather := "freeze" if str(state.turn.weather.ground) == "freeze" else "dry"
	var wheel := UnitModel.normalize_mobility(unit.get("mobility", "")) == "wheel"
	var from := str(unit.hex)
	# TTW 4.2：本阶段按 Jansen 加过油的单位，逐格加"不得与敌相邻"与"每格至少 1 MP"。
	var jansen := JansenFuel.fueled_for(state, unit_id)
	# OCS 4.5b：抵消债记在格上——借友军抵消穿过一个 ZOC 格之后，该格本阶段必须留一枚战斗单位。
	# 债务格上最后那枚战斗单位不能再走；别人接手的、或敌方 ZOC 已经消失的，照常可以走。
	if wheel and SeriesZoc.negation_locked(GroundActivity.zoc_negated_hexes(state), enemy_zoc,
			state.get("units", {}), actor, unit_id):
		return _refuse("movement_zoc_negation", "该格仍在敌方控制区内，不能移走最后一个战斗单位")
	if continuation and paused.get("enteredHex") == true and wheel and unnegated.has(from):
		return _refuse("movement_zoc", "卡车进入敌方控制区后不能继续移动")
	# OCS v4.3 §13.8b 架桥 + TTW 1.5 舟桥：08 的单位只带 definition，资格回落到编成表。
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var bridge_hexes: Dictionary = CampaignBridges.occupied(state, definitions)
	var spent := 0.0
	for index in path.size():
		var to: String = path[index]
		var last: bool = index == path.size() - 1
		# OCS 4.5/6.3：通规只挡敌方战斗单位占据的格；TTW S08 p.53 的图缘补给源禁入另由剧本裁决。
		if blocked_by_combat.has(to):
			return _refuse("movement_blocked", "敌方战斗算子阻挡移动")
		var source_refusal: Variant = ScenarioJudges.supply_source_entry_refusal(
			str(data.get("scenarioId", "")), to, enemy_sources)
		if source_refusal is Dictionary:
			return _refuse(str(source_refusal.get("code", "s08:enemy-supply-source-entry")),
				str(source_refusal.get("message", "单位不得进入敌方图缘补给源格")))
		# TTW 4.2 第一条：Jansen 加油的单位也不能经过或停在敌相邻格（含补给点/运输点/空军基地）。
		if jansen and JansenFuel.adjacent(state, actor, to, data):
			return _refuse("movement_jansen_adjacent", "Jansen 加油的单位不能经过或停在敌方相邻格")
		# OCS 5.8a：战略模式不得进入敌方 ZOC（原始，不看友方抵消）。
		if strategic and enemy_zoc.has(to):
			return _refuse("movement_strategic_zoc", "战略模式不能进入敌方控制区")
		var step: Variant = TerrainCost.step_cost(graph, from, to, str(unit.mobility), weather, true, data,
			CampaignBridges.overlay_from(bridge_hexes, graph, actor, from, to, true, definitions, unit))
		if step == null:
			return _refuse("movement_passable", "没有可通行的格边")
		# TTW 4.2 第二条：道路移动每格至少 1 MP（普通道路 1/2 MP），道路仍否掉格内其他地形。
		if jansen and (step is int or step is float):
			step = maxf(float(step), JansenFuel.COST_MP_FLOOR)
		if (step is int or step is float) and Trainbusting.in_zone(state.get("trainbusting", []),
				actor, to, graph.get("neighbors", {}), str(unit.mobility)):
			# OCS 14.8c: a Trainbusting marker adds one MP at its hex/adjacent zone.
			step = float(step) + 1.0
		if step is String:
			# OCS v4.3 §6.1c — an "all" crossing consumes the whole allowance and must be the only hex.
			if continuation or activity.airlifted.has(unit_id) or index != 0 or not last:
				return _refuse("movement_crossing", "该横渡需要耗尽全部移动力")
			spent = allowance
		else:
			spent += float(step)
			if spent > allowance:
				# OCS v4.3 §6.1c 最小移动：MP 不足也可走进一格，但必须停在该格；
				# 续行、空运后半程与多步路线都不能借这一格超出。
				if not GroundActivity.minimum_move_step(index,
						continuation or activity.airlifted.has(unit_id)) or not last:
					return _refuse("movement_allowance", "移动力不足以走到该格")
				spent = allowance
		if not last and wheel and unnegated.has(to):
			return _refuse("movement_zoc", "轮式单位进入敌方控制区必须停下")
		from = to
	if strategic:
		# OCS 5.8b：战略模式移动必须在有追溯补给的格结束。
		var network := SupplyPosition.trace_network(state, actor, data)
		if not network.has_trace(from, str(unit.get("mobility", "wheel"))):
			return _refuse("movement_strategic_trace", "战略模式必须在有补给 trace 的格结束移动")
	var negated: Array = []
	if wheel:
		# 4.5b：起点格与终点格不算，只有中途穿过、靠友军顶住的 ZOC 格才记债。
		negated = SeriesZoc.negated_hexes([str(unit.get("hex", ""))] + path, enemy_zoc,
			state.get("units", {}), actor, unit_id)
	return {"ok": true, "spent": spent, "to": from, "zocNegated": negated}


static func _refuse(code: String, message: String) -> Dictionary:
	return {"ok": false, "errorCode": code, "message": message}


## src/match/scorpion-ground-activity.ts — the books reset whenever the acting player turn or phase moves.
static func _activity(state: Dictionary) -> Dictionary:
	return GroundActivity.activity_snapshot(state)
