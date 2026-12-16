extends RefCounted

## 剧本 01 铁路运输（OCS §13.3）：运力表、路线板、登车 / 铁路移动 / 卸货。
##
## 判据一律取自通规 `rail_transport.gd`（§4.7a-c 当量、§13.3a 倍率、§13.3b 窗口、
## §13.3c 卸货格、§13.3e-f 逐格检查）；本文件只保留作品事实：哪条边是哪方轨距、
## 运力表的三个台阶（6/24/58 回合）与盘面的节点地形。
##
## 三类动作：
##   load-campaign-rail    登车（13.3b：只在移动阶段，登车本身不扣运力）
##   move-campaign-rail    沿铁路移动（13.3a：按当量扣运力，运输破坏/复线各按倍率）
##   unload-campaign-rail  卸货（13.3c：卸货格须有节点、己方控制、铁路路径通补给源）

const Modes := preload("res://scripts/rules/series/modes.gd")
const Result := preload("res://scripts/core/result.gd")
const CampaignRail := preload("res://works/third-winter/rules/campaign_rail.gd")
const ExitZones := preload("res://works/third-winter/rules/exit_zones.gd")
const CampaignKherson := preload("res://works/third-winter/rules/campaign_kherson_ferry.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const WorkRules := preload("res://works/third-winter/rules/work_rules.gd")
const CampaignSupplyTables := preload("res://works/third-winter/rules/campaign_supply_tables.gd")
const RailTransport := preload("res://scripts/rules/series/rail_transport.gd")
const EventModifiers := preload("res://works/third-winter/rules/campaign_event_modifiers.gd")
const CampaignFrontHq := preload("res://works/third-winter/rules/campaign_front_hq.gd")
const CampaignLuftflotte := preload("res://works/third-winter/rules/campaign_luftflotte.gd")
const CampaignPosture := preload("res://works/third-winter/rules/campaign_posture.gd")
const AxisAllies := preload("res://works/third-winter/rules/campaign_axis_allies.gd")
const CampaignFortress := preload("res://works/third-winter/rules/campaign_fortress.gd")
const CampaignCapture := preload("res://works/third-winter/rules/campaign_capture.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignRailConversion := preload("res://works/third-winter/rules/campaign_rail_conversion.gd")

const AXIS_CAPACITY := 10.0
const TURN_MIN := 1
const TURN_MAX := 63

const TYPE_LOAD := "load-campaign-rail"
const TYPE_MOVE := "move-campaign-rail"
const TYPE_UNLOAD := "unload-campaign-rail"

## 1.2a 的离图虚拟框前缀，与 `exit_zones.gd` 的 `off:<hex>` 同一命名。
const OFF_PREFIX := "off:"

## §13.3c 卸货格有"村庄/城市/港口/工程指挥部"。01 盘面只有前两类（港口与 HQ 无数据）。
const NODE_TERRAINS := ["Village", "Minor City", "Major City"]


## 运力取两个来源：
##   ① 剧本原文的 Set-Up Information「Rail Cap」（`view.scenario.railCap`，由 create_record
##      落进 `state.railCap`）：02 = 8/10、03 = 8.5/10、04 = 6/6、05 = 4.5/5、06 = 4/5；
##      07 的「Rail Cap: None」用 `noRailCap` 记为 0/0，表示双方都没有铁路容量。
##   ② 没有登记时按 01 战役口径（TTW_Soviet_OOA：苏军 6/24/58 回合提为 7.5/8/8.5，轴心固定 10）。
## 回合越界与「None」都返回 -1，调用方按 rail-capacity-unavailable 拒绝。
static func capacity(side: String, turn: int, state: Dictionary = {}) -> float:
	if turn < TURN_MIN or turn > TURN_MAX:
		return -1.0
	var base := _scenario_cap(side, state)
	if base < 0.0:
		base = AXIS_CAPACITY
		if side != "axis":
			if turn < 6:
				base = 7.0
			elif turn < 24:
				base = 7.5
			elif turn < 58:
				base = 8.0
			else:
				base = 8.5
	elif base == 0.0:
		return -1.0
	if not state.is_empty():
		base += EventModifiers.rail_cap_delta(state, side, turn)
	return maxf(0.0, base)


## 剧本登记的固定运力；未登记返回 -1，交给 01 战役口径兜底。
static func _scenario_cap(side: String, state: Dictionary) -> float:
	var table_value: Variant = state.get("railCap", null)
	if not table_value is Dictionary:
		return -1.0
	var table: Dictionary = table_value
	if not table.has(side):
		return -1.0
	return float(table.get(side, 0.0))


## blockers：enemyZoc / enemyCombat / controlBlocked / trainbusting 四个 hex 集合。
static func route_board(graph: Dictionary, ledger: Dictionary, side: String, blockers: Dictionary) -> Dictionary:
	var enemy_zoc: Dictionary = blockers.get("enemyZoc", {})
	var enemy_combat: Dictionary = blockers.get("enemyCombat", {})
	var control_blocked: Dictionary = blockers.get("controlBlocked", {})
	var trainbusting: Dictionary = blockers.get("trainbusting", {})
	return {
		"edge": func(from: String, to: String) -> Dictionary:
			var edge := CampaignRail.edge(graph, ledger, from, to)
			if edge.is_empty():
				return {}
			return {"usableGauge": CampaignRail.gauge_side(str(edge.gauge)) == side,
				"multiTrack": edge.multiTrack == true},
		"rawEnemyZocAt": func(hex: String) -> bool: return enemy_zoc.has(hex),
		"enemyCombatAt": func(hex: String) -> bool: return enemy_combat.has(hex),
		"controlBlocksAt": func(hex: String) -> bool: return control_blocked.has(hex),
		"trainbustingAt": func(hex: String) -> bool: return trainbusting.has(hex),
	}


static func inspect(path: Array, graph: Dictionary, ledger: Dictionary, side: String, blockers := {}) -> Dictionary:
	return RailTransport.inspect_route(path, route_board(graph, ledger, side, blockers))


## TTW 1.2a：离图铁路。出图后跳回本方另一条图边再进图，路线被切成若干图上段；
## 运力仍按 13.3a 只收一次，倍率取全程合并（任一段触运输破坏区就翻倍，所有段全复线才减半）。
static func inspect_legs(legs: Array, graph: Dictionary, ledger: Dictionary, side: String,
		blockers := {}) -> Dictionary:
	var board := route_board(graph, ledger, side, blockers)
	var trainbusting := false
	var multi := true
	var any := false
	for leg: Array in legs:
		var checked := RailTransport.inspect_route(leg, board)
		if not bool(checked.get("ok", false)):
			return checked
		trainbusting = trainbusting or bool(checked.get("hasTrainbustingZone", false))
		multi = multi and bool(checked.get("entirePathMultiTrack", false))
		any = true
	return {"ok": true, "hasTrainbustingZone": trainbusting, "entirePathMultiTrack": any and multi}


## 1.2a：把带 `off:<hex>` 的路径切成图上段。`off:X` = 从 X 出图，紧随的 `off:Y` = 从 Y 回图。
## 出图/回图点必须在 `ExitZones.zones` 里（边缘格 + 该方可用轨距的铁路格），所以
## 南边连片黑海封锁格（没有铁路）天然不是候选；货物也不允许停在图外。
static func offmap_plan(path: Array, state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var zones := {}
	for zone: Dictionary in ExitZones.zones(data, side, state.get("railGauge", {})):
		zones[str(zone.get("hex"))] = true
	var legs := []
	var leg := []
	var open := false
	var pending := ""
	for raw: Variant in path:
		var hex := str(raw)
		if not hex.begins_with(OFF_PREFIX):
			leg.append(hex)
			continue
		var at := hex.substr(OFF_PREFIX.length())
		if not zones.has(at) or not _on_rail(state, data, at, side):
			return {"ok": false, "reason": "rail_offmap_hex", "hex": at}
		if not open:
			open = true
			pending = at
			if not leg.is_empty():
				legs.append(leg)
				leg = []
		else:
			# 回图框：紧随其后的图上元素就是回图格本身，不在这里补进段首，否则会重复一格。
			open = false
			pending = ""
	if open:
		return {"ok": false, "reason": "rail_offmap_end", "hex": pending}
	if not leg.is_empty():
		legs.append(leg)
	return {"ok": true, "legs": legs}


## §13.3a/§4.7a-c：这批货物的运力当量。cargo 由调用方按盘面事实给出
## （{kind:"unit", re, mobility, moveMa} 或 {kind:"sp", amount}）。
static func cargo_cost(cargo: Array, has_trainbusting: bool, entire_multitrack: bool) -> Dictionary:
	return RailTransport.capacity_cost(cargo, has_trainbusting, entire_multitrack)


## §13.3b：该单位是否已在本回合的车上。
static func aboard(state: Dictionary, unit_id: String) -> bool:
	var ledger: Variant = state.get("railTransport", null)
	if not ledger is Dictionary:
		return false
	return ((ledger as Dictionary).get("aboard", []) as Array).has(unit_id)


## 盘面点目标格用：沿本方轨距铁路找一条从 from 到 to 的完整路线；
## 图上不通时自动选一对出图/回图口，返回带 `off:<hex>` 的路径。
## 只算几何连通，不替代 `inspect_legs`/运力/敌军阻挡的最终判定。
static func rail_route(state: Dictionary, data: Dictionary, side: String, from_hex: String, to_hex: String) -> Dictionary:
	if from_hex == "" or to_hex == "":
		return Result.failure("rail_route", "铁路路线缺少起点或终点")
	if from_hex == to_hex:
		return Result.failure("rail_route", "铁路终点就是起点")
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	if not graph.get("neighbors", {}).has(to_hex):
		return Result.failure("rail_route", "目标格不在图上")
	var ledger := CampaignRail.ledger(graph, state.get("railGauge", {}))
	var direct := _rail_distances(graph, ledger, side, from_hex)
	if (direct.dist as Dictionary).has(to_hex):
		var direct_path := _rail_path(direct.prev, from_hex, to_hex)
		return Result.success({"path": direct_path, "offmap": false})
	var zones := []
	for zone: Dictionary in ExitZones.zones(data, side, state.get("railGauge", {})):
		zones.append(str(zone.get("hex")))
	if zones.is_empty():
		return Result.failure("rail_route", "本剧本没有可用的出图铁路口")
	var from_side := _rail_distances(graph, ledger, side, from_hex)
	var to_side := _rail_distances(graph, ledger, side, to_hex)
	var best_cost := 1 << 30
	var best_exit := ""
	var best_entry := ""
	for exit_hex: String in zones:
		if not (from_side.dist as Dictionary).has(exit_hex):
			continue
		for entry_hex: String in zones:
			if entry_hex == exit_hex or not (to_side.dist as Dictionary).has(entry_hex):
				continue
			var cost := int(from_side.dist[exit_hex]) + int(to_side.dist[entry_hex]) + 2
			if cost < best_cost:
				best_cost = cost
				best_exit = exit_hex
				best_entry = entry_hex
	if best_exit == "" or best_entry == "":
		return Result.failure("rail_route", "沿铁路无法到达目标格")
	var out_path := _rail_path(from_side.prev, from_hex, best_exit)
	var in_path := _rail_path(to_side.prev, to_hex, best_entry)
	in_path.reverse()
	var path := out_path.duplicate()
	path.append(OFF_PREFIX + best_exit)
	path.append(OFF_PREFIX + best_entry)
	path.append_array(in_path)
	return Result.success({"path": path, "offmap": true, "exit": best_exit, "entry": best_entry})


## §13.3c：卸车格是否在接回补给源的铁路网内。给菜单决定是否给出卸货行。
static func unload_trace_clear(state: Dictionary, data: Dictionary, side: String, hex: String) -> bool:
	if hex == "":
		return false
	return CampaignSupply.network_for(state, data, side).has_connected_rail(hex)


static func _rail_distances(graph: Dictionary, ledger: Dictionary, side: String, start: String) -> Dictionary:
	var dist := {}
	var prev := {}
	if start == "" or not graph.get("neighbors", {}).has(start):
		return {"dist": dist, "prev": prev}
	dist[start] = 0
	prev[start] = ""
	var queue := [start]
	var index := 0
	while index < queue.size():
		var current := str(queue[index])
		index += 1
		for raw: Variant in graph.get("neighbors", {}).get(current, []):
			var neighbor := str(raw)
			if dist.has(neighbor):
				continue
			var edge := CampaignRail.edge(graph, ledger, current, neighbor)
			if edge.is_empty() or CampaignRail.gauge_side(str(edge.get("gauge", ""))) != side:
				continue
			dist[neighbor] = int(dist[current]) + 1
			prev[neighbor] = current
			queue.append(neighbor)
	return {"dist": dist, "prev": prev}


static func _rail_path(prev: Dictionary, start: String, target: String) -> Array:
	var path := []
	var current := target
	while current != "" and current != start:
		path.append(current)
		current = str(prev.get(current, ""))
	if current != start:
		return []
	path.append(start)
	path.reverse()
	return path


static func spent(state: Dictionary, side: String) -> float:
	var ledger: Variant = state.get("railTransport", null)
	if not ledger is Dictionary:
		return 0.0
	if int((ledger as Dictionary).get("turn", -1)) != int(state.get("turn", 1)):
		return 0.0
	if str((ledger as Dictionary).get("side", "")) != side:
		return 0.0
	return float((ledger as Dictionary).get("used", 0.0))


static func remaining(state: Dictionary, side: String, turn: int) -> float:
	var total := capacity(side, turn, state)
	if total < 0.0:
		return -1.0
	return maxf(0.0, total - spent(state, side))


## 铁路容量窗口：只在移动阶段、只有行动方可用。供铁路以外的条款（如 3.5a 标记）复用。
static func usable(state: Dictionary, actor: String) -> Dictionary:
	return _window(state, actor)


## 按当量直接扣本回合运力；调用方已确认路线与成本。返回新状态，不改原状态。
static func charge(state: Dictionary, side: String, cost: Dictionary) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var ledger := _ledger(next, side, int(next.get("turn", 1)))
	ledger["used"] = float(ledger.get("used", 0.0)) + float(cost.get("cost", 0.0))
	ledger["lastCost"] = cost
	next["railTransport"] = ledger
	return Result.success(next)


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	match str(action.get("type", "")):
		TYPE_LOAD:
			return _load(state, actor, action, data)
		TYPE_MOVE:
			return _move(state, actor, action, data)
		TYPE_UNLOAD:
			return _unload(state, actor, action, data)
	return Result.failure("campaign_action_unavailable", "这项铁路操作尚未迁移")


## OCS 2.2：反应阶段由非行动方行动，`cursor.phasing` 保持不变。与 CampaignMovement 同口径，
## 但不在本文件 preload 移动模块（否则与 campaign_rvgk / campaign_movement 形成回环）。
static func _acting_side(cursor: Dictionary) -> String:
	var phasing := str(cursor.get("phasing", ""))
	if str(cursor.get("phase", "")) != "reaction":
		return phasing
	return "soviet" if phasing == "axis" else "axis"


## §13.3b：铁路容量只在移动阶段可用，且只有行动方能用它运自己的东西。
static func _window(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if not RailTransport.capacity_usable_in(str(cursor.get("phase", ""))):
		return Result.failure("rail_phase", "铁路容量只在移动阶段可用")
	if _acting_side(cursor) != actor:
		return Result.failure("rail_side", "只有行动方可以调度铁路运输")
	if not RailTransport.capacity_carries_over() and int(state.get("turn", 1)) > TURN_MAX:
		return Result.failure("rail_capacity_unavailable", "回合超出剧本范围")
	if capacity(actor, int(state.get("turn", 1)), state) < 0.0:
		return Result.failure("rail_capacity_unavailable", "本回合没有铁路容量")
	return Result.success({})


static func _load(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var window := _window(state, actor)
	if not window.ok:
		return window
	var unit_id := str(action.get("unitId", ""))
	if unit_id == "":
		return _load_supply(state, actor, action, data)
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor:
		return Result.failure("rail_unit", "请选择本方的地面单位登上铁路")
	# TTW 1.4d：本阶段已用赫松渡轮渡运的单位不能再接受铁路运输。
	if CampaignKherson.ferried(state, unit_id):
		return Result.failure("rail_kherson", "本阶段已渡运过赫松渡轮，不能再上铁路")
	if unit.get("combat") == true and Modes.is_strategic(unit):
		return Result.failure("rail_unit", "战略模式单位不能登车")
	# TTW 3.3c：Offensive 方面军 HQ 不能移动；Regrouping HQ 只能铁路移动。
	var front := CampaignPosture.front_of_hq(state, unit_id)
	if not front.is_empty() and str(front.get("posture", "")) == "offensive":
		return Result.failure("rail_posture_front_immobile", "攻势姿态的方面军 HQ 不能移动")
	# OCS 5.5a：战斗模式的单位无法使用铁路运输。
	if str(unit.get("mode", "")) == "combat":
		return Result.failure("rail_mode", "战斗模式单位不能使用铁路")
	# TTW SR 1.6b：铁路炮兵只能以移动模式上铁路。
	if _has_ability(unit, data, "railway_gun") and str(unit.get("mode", "combat")) != "move":
		return Result.failure("rail_arty_mode", "铁路炮兵只能在移动模式下登车")
	if str(unit.get("kind", "land")) != "land" and not _axis_strategic_hq(unit):
		return Result.failure("rail_unit", "只有地面单位可以登车")
	var hex := str(unit.get("hex", ""))
	# TTW 2.3c-A：Army Group HQ 必须始终在大/小城市格。
	if _axis_ags_hq(unit) and not _is_city(data, hex):
		return Result.failure("rail_ags_city", "集团军群 HQ 必须位于大/小城市格")
	if not _on_rail(state, data, hex, actor):
		return Result.failure("rail_hex", "登车必须在可用轨距的铁路格内")
	var aboard: Array = _aboard(state)
	if aboard.has(unit_id):
		return Result.failure("rail_aboard", "该单位已经在车上")
	var next: Dictionary = state.duplicate(true)
	var ledger := _ledger(next, actor, int(next.get("turn", 1)))
	(ledger["aboard"] as Array).append(unit_id)
	next["railTransport"] = ledger
	return Result.success(next)


## 13.3a：SP 是合法铁路货物，但 SP 不能自己移动，只能被运力装载。
## 装车按 token 记（1 SP = 4 token，campaign_supply_tables.gd 的 TOKENS_PER_SP）。
static func _load_supply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var window := _window(state, actor)
	if not window.ok:
		return window
	var hex := str(action.get("supplyHex", ""))
	var tokens := int(action.get("tokens", 0))
	if hex == "" or tokens <= 0:
		return Result.failure("rail_supply", "请指定装车的补给格与 token 数")
	if not _on_rail(state, data, hex, actor):
		return Result.failure("rail_hex", "补给装车必须在可用轨距的铁路格内")
	if (_rail_blockers(state, data, actor).get("enemyZoc", {}) as Dictionary).has(hex):
		return Result.failure("rail_zoc", "敌 ZOC 内不能装车")
	var dump: Dictionary = state.get("opening", {}).get("dumps", {}).get(
		"supply:%s:%s" % [actor, hex], {})
	if dump.is_empty() or int(dump.get("tokens", 0)) < tokens:
		return Result.failure("rail_supply", "该格的补给不足 %d token" % tokens)
	if not _aboard_sp(state).is_empty():
		return Result.failure("rail_aboard", "车上已经有一批补给")
	var next: Dictionary = state.duplicate(true)
	if not CampaignSupply.debit_dump(next, actor, hex, tokens):
		return Result.failure("rail_supply", "该格的补给不足")
	var ledger := _ledger(next, actor, int(next.get("turn", 1)))
	ledger["aboardSp"] = {"tokens": tokens, "hex": hex, "origin": hex}
	next["railTransport"] = ledger
	return Result.success(next)


## 车上的 SP：{tokens, hex}，空字典表示没有。
static func _aboard_sp(state: Dictionary) -> Dictionary:
	var ledger: Variant = state.get("railTransport", null)
	if not ledger is Dictionary:
		return {}
	var sp: Variant = (ledger as Dictionary).get("aboardSp", null)
	return (sp as Dictionary) if sp is Dictionary else {}


## SP 沿铁路移动：与单位同一套逐格检查与倍率，但位置记在 aboardSp.hex 而不是单位格。
static func _move_supply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var window := _window(state, actor)
	if not window.ok:
		return window
	var aboard := _aboard_sp(state)
	if aboard.is_empty():
		return Result.failure("rail_aboard", "这批补给还没有装车")
	var tokens := int(aboard.get("tokens", 0))
	if tokens <= 0:
		return Result.failure("rail_aboard", "车上没有补给")
	var path: Array = action.get("path", [])
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var plan := offmap_plan(path, state, data, actor)
	if not plan.get("ok", false):
		return Result.failure(str(plan.get("reason", "rail_offmap_hex")), "离图铁路端点不可用")
	var checked := inspect_legs(plan.legs, graph, CampaignRail.ledger(graph, state.get("railGauge", {})), actor,
		_rail_blockers(state, data, actor))
	if not checked.get("ok", false):
		return Result.failure(str(checked.get("reason", "rail-not-connected")), "铁路路线不可用")
	# TTW 3.3b-E：Front HQ 指挥半径内的补给不得运出该方面军边界；铁路整段逐格检查。
	var boundary_error := CampaignPosture.supply_transport_path_error(state, data,
		str(aboard.get("hex", "")), path)
	if boundary_error != "":
		return Result.failure(boundary_error, "该补给受方面军边界限制，不能运出边界")
	var cost := cargo_cost([{"kind": "sp", "amount": float(tokens) / float(CampaignSupplyTables.TOKENS_PER_SP)}],
		bool(checked.get("hasTrainbustingZone", false)),
		bool(checked.get("entirePathMultiTrack", false)))
	var left := remaining(state, actor, int(state.get("turn", 1)))
	if left < 0.0:
		return Result.failure("rail_capacity_unavailable", "本回合没有铁路容量")
	if float(cost.get("cost", 0.0)) > left:
		return Result.failure("rail_capacity", "本阶段剩余运力不足：需 %.1f，余 %.1f"
			% [float(cost.get("cost", 0.0)), left])
	var next: Dictionary = state.duplicate(true)
	var ledger := _ledger(next, actor, int(next.get("turn", 1)))
	ledger["used"] = float(ledger.get("used", 0.0)) + float(cost.get("cost", 0.0))
	ledger["lastCost"] = cost
	ledger["aboardSp"] = {"tokens": tokens, "hex": str(path.back())}
	(ledger["moved"] as Array).append({"kind": "sp", "tokens": tokens, "cost": cost})
	next["railTransport"] = ledger
	return Result.success(next)


## SP 卸货：与单位同一套卸货格判据（13.3c），落成该格的具象补给站。
static func _unload_supply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var window := _window(state, actor)
	if not window.ok:
		return window
	var aboard := _aboard_sp(state)
	if aboard.is_empty():
		return Result.failure("rail_aboard", "这批补给还没有装车")
	var hex := str(aboard.get("hex", ""))
	var has_node := _has_node(data, hex)
	var controlled := str(state.get("opening", {}).get("hexControl", {}).get(hex, "")) == actor
	var clear: bool = action.get("railPathToSourceClear", false) == true
	if not RailTransport.train_unload_ok(has_node, controlled, clear):
		if not has_node:
			return Result.failure("rail_unload_hex", "卸货格不是村庄/城市")
		if not controlled:
			return Result.failure("rail_unload_control", "卸货格不在本方控制下")
		return Result.failure("rail_unload_trace", "卸货格的铁路路径没有通到补给源")
	var boundary_error := CampaignPosture.supply_transport_error(state, data,
		str(aboard.get("origin", hex)), hex)
	if boundary_error != "":
		return Result.failure(boundary_error, "该补给受方面军边界限制，不能运出边界")
	var next: Dictionary = state.duplicate(true)
	CampaignSupply.credit_dump(next, actor, hex, int(aboard.get("tokens", 0)))
	var ledger := _ledger(next, actor, int(next.get("turn", 1)))
	ledger["aboardSp"] = {}
	next["railTransport"] = ledger
	return Result.success(next)


## §13.3e-f：逐格检查全走通规；§13.3a：按当量×倍率扣运力，不够就整笔拒绝。
static func _move(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var window := _window(state, actor)
	if not window.ok:
		return window
	var unit_id := str(action.get("unitId", ""))
	if unit_id == "":
		return _move_supply(state, actor, action, data)
	if not _aboard(state).has(unit_id):
		return Result.failure("rail_aboard", "该单位还没有登车")
	var path: Array = action.get("path", [])
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var side := actor
	# TTW 2.4a：要塞城内的轴心地面单位不得移出城市，「even by rail」也适用；
	# 出城这一步先于路线检查判掉，免得给成 rail-not-connected 之类的误导错误。
	if not path.is_empty():
		var held: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
		var exit_error := CampaignFortress.exit_refusal(state, unit_id,
			str(held.get("hex", "")), str(path[0]))
		if exit_error != "":
			return Result.failure(exit_error, "要塞城内的轴心单位不得以铁路出城")
	var plan := offmap_plan(path, state, data, actor)
	if not plan.get("ok", false):
		return Result.failure(str(plan.get("reason", "rail_offmap_hex")), "离图铁路端点不可用")
	var checked := inspect_legs(plan.legs, graph, CampaignRail.ledger(graph, state.get("railGauge", {})), side,
		_rail_blockers(state, data, actor))
	if not checked.get("ok", false):
		return Result.failure(str(checked.get("reason", "rail-not-connected")), "铁路路线不可用")
	var unit: Dictionary = state.opening.units.get(unit_id, {})
	# TTW 2.5c：匈牙利单位只能在地图 A，且进入 A10.xx 及以西后不得再向东越过。
	# 铁路是移动的一种，必须与地面移动同一套盟军限制。
	var from_hex := str(unit.get("hex", ""))
	for raw: Variant in path:
		var to_hex := str(raw)
		var allied_error := AxisAllies.step_error(state, data, unit, from_hex, to_hex)
		if allied_error != "":
			return Result.failure(allied_error, AxisAllies.message(allied_error))
		from_hex = to_hex
	# TTW 1.9 R-43-44：平民恐慌——轴心单位进入城市格必须停下。
	var city_stop_error := _city_stop_error(state, data, actor, path)
	if city_stop_error != "":
		return Result.failure(city_stop_error, "平民恐慌：轴心单位进入该城市格后必须停止移动")
	# TTW 2.3c-A：Army Group HQ 的铁路终点必须是大/小城市格。
	if _axis_ags_hq(unit) and not _is_city(data, str(path.back())):
		return Result.failure("rail_ags_city", "集团军群 HQ 的铁路终点必须是大/小城市格")
	var front := CampaignPosture.front_of_hq(state, unit_id)
	var is_regrouping_front := not front.is_empty() and str(front.get("posture", "")) == "regrouping"
	if not front.is_empty() and str(front.get("posture", "")) == "offensive":
		return Result.failure("rail_posture_front_immobile", "攻势姿态的方面军 HQ 不能移动")
	if is_regrouping_front:
		var destination_error := CampaignPosture.rail_destination_error(state, data, front, str(path.back()))
		if destination_error != "":
			return Result.failure(destination_error, "守势方面军 HQ 的铁路终点不合法")
	# TTW SR 1.6b：铁路炮兵沿铁路移动不消耗运力，也不受本回合运力上限约束。
	var arty := _has_ability(unit, data, "railway_gun")
	var axis_hq := _axis_strategic_hq(unit)
	var cost: Dictionary = {"cost": 0.0, "byRe": 0.0}
	if is_regrouping_front:
		# TTW 3.3d-A：Regrouping Front HQ 的铁路转移固定按 5 RE 计，再乘复线/运输破坏倍率。
		cost = cargo_cost([{"kind": "unit", "re": CampaignPosture.REGROUPING_RAIL_RE,
			"mobility": "mot", "moveMa": 0}], bool(checked.get("hasTrainbustingZone", false)),
			bool(checked.get("entirePathMultiTrack", false)))
	elif axis_hq:
		# TTW 2.3b-A / 2.3c-A：Army / Army Group HQ 铁路移动固定计 1 RE。
		cost = cargo_cost([{"kind": "unit", "re": 1.0, "mobility": "mot", "moveMa": 0}],
			bool(checked.get("hasTrainbustingZone", false)),
			bool(checked.get("entirePathMultiTrack", false)))
		var left_hq := remaining(state, side, int(state.get("turn", 1)))
		if left_hq < 0.0:
			return Result.failure("rail_capacity_unavailable", "本回合没有铁路容量")
		if float(cost.get("cost", 0.0)) > left_hq:
			return Result.failure("rail_capacity", "本阶段剩余运力不足：需 %.1f，余 %.1f"
				% [float(cost.get("cost", 0.0)), left_hq])
	elif not arty:
		var cargo := [{"kind": "unit", "re": float(unit.get("printedRe", 1)),
			"mobility": str(unit.get("mobility", "")), "moveMa": float(unit.get("moveMa", 0))}]
		cost = cargo_cost(cargo, bool(checked.get("hasTrainbustingZone", false)),
			bool(checked.get("entirePathMultiTrack", false)))
		var left := remaining(state, side, int(state.get("turn", 1)))
		if left < 0.0:
			return Result.failure("rail_capacity_unavailable", "本回合没有铁路容量")
		if float(cost.get("cost", 0.0)) > left:
			return Result.failure("rail_capacity", "本阶段剩余运力不足：需 %.1f，余 %.1f"
				% [float(cost.get("cost", 0.0)), left])
	if is_regrouping_front:
		var left_front := remaining(state, side, int(state.get("turn", 1)))
		if left_front < 0.0:
			return Result.failure("rail_capacity_unavailable", "本回合没有铁路容量")
		if float(cost.get("cost", 0.0)) > left_front:
			return Result.failure("rail_capacity", "本阶段剩余运力不足：需 %.1f，余 %.1f"
				% [float(cost.get("cost", 0.0)), left_front])
	var next: Dictionary = state.duplicate(true)
	var ledger := _ledger(next, actor, int(next.get("turn", 1)))
	ledger["used"] = float(ledger.get("used", 0.0)) + float(cost.get("cost", 0.0))
	ledger["lastCost"] = cost
	(ledger["aboard"] as Array).erase(unit_id)
	(ledger["moved"] as Array).append({"unitId": unit_id, "cost": cost, "path": path.duplicate()})
	next.railTransport = ledger
	next.opening.units[unit_id]["hex"] = str(path.back())
	# TTW 2.2b：苏军铁路移动进入 10 格内时，航空队 HQ 立即移走。
	CampaignLuftflotte.enforce(next, data)
	return Result.success(next)


## §13.3c：卸货格须有节点、己方控制、且铁路路径能通到补给源。
## "路径通补给源"由调用方按补给 trace 给出事实（action.railPathToSourceClear）。
static func _unload(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var window := _window(state, actor)
	if not window.ok:
		return window
	var unit_id := str(action.get("unitId", ""))
	if unit_id == "":
		return _unload_supply(state, actor, action, data)
	if not _aboard(state).has(unit_id):
		return Result.failure("rail_aboard", "该单位还没有登车")
	var unit: Dictionary = state.opening.units.get(unit_id, {})
	var hex := str(unit.get("hex", ""))
	var front := CampaignPosture.front_of_hq(state, unit_id)
	if not front.is_empty() and str(front.get("posture", "")) == "regrouping":
		var destination_error := CampaignPosture.rail_destination_error(state, data, front, hex)
		if destination_error != "":
			return Result.failure(destination_error, "守势方面军 HQ 的铁路终点不合法")
	# TTW 3.3a-A：方面军 HQ 的铁路终点必须在接回补给源的苏联轨距铁路格。
	if str(unit.get("hqKind", "")) == "front" and not CampaignFrontHq.rail_ok(state, data, hex):
		return Result.failure("rail_front_hq", "方面军 HQ 的卸车格必须接回苏联铁路补给源")
	var has_node := _has_node(data, hex)
	# TTW 2.3b-A：Army HQ 的起止格不必是卸车格。
	if _axis_army_hq(unit):
		has_node = true
	# TTW 2.3c-A：Army Group HQ 必须在大/小城市格。
	if _axis_ags_hq(unit) and not _is_city(data, hex):
		return Result.failure("rail_ags_city", "集团军群 HQ 必须位于大/小城市格")
	# TTW SR 1.6b：铁路炮兵的起止格不必是卸车格。
	if _has_ability(unit, data, "railway_gun"):
		has_node = true
	# 13.3g C：铁路修理单位可在任意铁路格卸货，不必是卸货格。
	if not RailTransport.rail_repair_needs_unload_hex():
		if _is_rail_repair(unit, data):
			has_node = has_node or _on_rail(state, data, hex, actor)
	var controlled := str(state.get("opening", {}).get("hexControl", {}).get(hex, "")) == actor
	var clear: bool = action.get("railPathToSourceClear", false) == true
	if not RailTransport.train_unload_ok(has_node, controlled, clear):
		if not has_node:
			return Result.failure("rail_unload_hex", "卸货格不是村庄/城市")
		if not controlled:
			return Result.failure("rail_unload_control", "卸货格不在本方控制下")
		return Result.failure("rail_unload_trace", "卸货格的铁路路径没有通到补给源")
	var next: Dictionary = state.duplicate(true)
	var ledger := _ledger(next, actor, int(next.get("turn", 1)))
	(ledger["aboard"] as Array).erase(unit_id)
	next.railTransport = ledger
	# OCS 9.14b–f：卸货等于该单位进入卸货格，按可攻击单位结算夺取。
	var entered := CampaignCapture.resolve_entry(next, actor, hex, [unit_id], data)
	if not entered.ok:
		return entered
	# OCS 13.3g-A：铁路修理单位卸货到铁路格时可把该格整格换轨（受 13.3f/13.3g 全部限制）。
	var result_state: Dictionary = entered.value
	if str(result_state.get("cursor", {}).get("phase", "")) == "movement" \
			and str(result_state.get("movementSegment", "")) == "movement":
		var unloaded: Dictionary = result_state.opening.units.get(unit_id, {})
		if CampaignRailConversion.is_repair_unit(unloaded):
			CampaignRailConversion.convert_entered(result_state, actor, unit_id, [hex],
				CampaignMovement.movement_profile(unloaded, data, false), data)
	return Result.success(result_state)


static func _ledger(state: Dictionary, side: String, turn: int) -> Dictionary:
	var ledger: Variant = state.get("railTransport", null)
	if ledger is Dictionary and int((ledger as Dictionary).get("turn", -1)) == turn \
			and str((ledger as Dictionary).get("side", "")) == side:
		return (ledger as Dictionary).duplicate(true)
	return {"turn": turn, "side": side, "used": 0.0, "aboard": [], "moved": [], "lastCost": {}}


static func _aboard(state: Dictionary) -> Array:
	var ledger: Variant = state.get("railTransport", null)
	if not ledger is Dictionary:
		return []
	return ((ledger as Dictionary).get("aboard", []) as Array).duplicate()


## 该格是否处在"本方可用轨距"的铁路网里：任一邻边是可用铁路边即算。
static func _on_rail(state: Dictionary, data: Dictionary, hex: String, side: String) -> bool:
	if hex == "":
		return false
	# 专规点名格：图边单轨、图上无铁路邻边（剧本 01 的 B2.35），按铁路格处理。
	var special := ExitZones.special_gauge(hex, data)
	if special != "":
		return CampaignRail.gauge_side(special) == side
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var ledger: Dictionary = CampaignRail.ledger(graph, state.get("railGauge", {}))
	for to: String in graph.get("neighbors", {}).get(hex, []):
		var edge := CampaignRail.edge(graph, ledger, hex, to)
		if edge.is_empty():
			continue
		if CampaignRail.gauge_side(str(edge.gauge)) == side:
			return true
	return false


static func _has_node(data: Dictionary, hex: String) -> bool:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	# TTW 1.2b：Point of Interest 格也是卸货格。
	if graph.get("neighbors", {}).has(hex) and WorkRules.poi_unload_hexes(data).has(hex):
		return true
	var terrains: Array = graph.get("terrains", {}).get(hex, [])
	for name: String in terrains:
		if NODE_TERRAINS.has(name):
			return true
	return false


## TTW 2.3b：Axis Army（含 Panzer Army）HQ 只能铁路移动，起止格不必是卸车格。
static func _axis_army_hq(unit: Dictionary) -> bool:
	if str(unit.get("side", "")) != "axis" or str(unit.get("kind", "")) != "hq":
		return false
	return str(unit.get("hqKind", "")) in ["army", "pz_army"]


## TTW 2.3c：Axis Army Group HQ 只能铁路移动，且必须在大/小城市格。
static func _axis_ags_hq(unit: Dictionary) -> bool:
	return str(unit.get("side", "")) == "axis" and str(unit.get("kind", "")) == "hq" \
		and str(unit.get("hqKind", "")) == "ags"


static func _axis_strategic_hq(unit: Dictionary) -> bool:
	return _axis_army_hq(unit) or _axis_ags_hq(unit)


static func _is_city(data: Dictionary, hex: String) -> bool:
	var terrains: Array = data.get("view", {}).get("mapGraph", {}).get("terrains", {}).get(hex, [])
	return terrains.has("Major City") or terrains.has("Minor City")


## TTW 1.9 R-43-44：路径上第一个满足“20 格内有苏军战斗单位”的城市格必须是终点。
static func _city_stop_error(state: Dictionary, data: Dictionary, actor: String, path: Array) -> String:
	for index in path.size():
		var hex := str(path[index])
		if hex.begins_with(OFF_PREFIX):
			continue
		if not EventModifiers.city_stop_hit(state, data, actor, int(state.get("turn", 1)), hex):
			continue
		if index == path.size() - 1:
			return ""
		return "rail_city_stop"
	return ""


## 能力先看盘上算子自带的 abilities，再回落到编目定义。
static func _has_ability(unit: Dictionary, data: Dictionary, ability: String) -> bool:
	var abilities: Variant = unit.get("abilities", [])
	if abilities is Array and (abilities as Array).has(ability):
		return true
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var printed: Variant = definitions.get(str(unit.get("definition", "")), {})
	if printed is Dictionary:
		var declared: Variant = (printed as Dictionary).get("abilities", [])
		return declared is Array and (declared as Array).has(ability)
	return false


## 13.3g：轨道修理单位。
static func _is_rail_repair(unit: Dictionary, data: Dictionary) -> bool:
	return _has_ability(unit, data, "rail_repair")


## 13.3e-f 的事实：敌方战斗单位格、敌 ZOC、控制阻断、运输破坏区。
## 由盘面算，不从调用方猜：敌方战斗单位取 opening.units，运输破坏区取 state.trainbusting。
static func _rail_blockers(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var enemies := {}
	var enemy_combat := {}
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		var owner := str(unit.get("side", ""))
		if owner == side or owner == "":
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		enemies[hex] = true
		if unit.get("combat") == true:
			enemy_combat[hex] = true
	var busting := {}
	var raw_markers: Variant = state.get("trainbusting", {})
	if raw_markers is Array:
		for raw: Variant in raw_markers:
			if not raw is Dictionary:
				continue
			var marker: Dictionary = raw
			if str(marker.get("side", "")) == side:
				continue
			var marker_hex := str(marker.get("hex", ""))
			if marker_hex != "":
				busting[marker_hex] = true
	elif raw_markers is Dictionary:
		# 旧盘面/测试用的形状：只给格集合，未带标记方，按双方都受影响处理。
		for hex: Variant in raw_markers:
			busting[str(hex)] = true
	# TTW 1.9：事件写进 campaign.events.modifiers 的运输破坏标记（只取敌方放的）。
	for hex: String in EventModifiers.trainbusting_hexes(state, side, int(state.get("turn", 1))):
		busting[hex] = true
	# TTW 1.9 R-53-54：罗马尼亚铁路永久运输破坏，只妨碍轴心。
	for hex: String in EventModifiers.rail_trainbusting_hexes(state, data, side,
			int(state.get("turn", 1))):
		busting[hex] = true
	return {"enemyZoc": enemies, "enemyCombat": enemy_combat, "controlBlocked": {},
		"trainbusting": busting}
