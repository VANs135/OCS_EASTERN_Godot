extends RefCounted

## L1 通规动作规划器夹具测试：不加载任何作品数据或作品运行时。
## 证明规划器只读 context、返回 patch，并且不依赖斯摩棱斯克实现即可完成规则落盘。

const Result := preload("res://scripts/core/result.gd")
const ActionSupport := preload("res://scripts/rules/series/actions/action_support.gd")
const TransportActions := preload("res://scripts/rules/series/actions/transport_points_actions.gd")
const ExtenderActions := preload("res://scripts/rules/series/actions/extender_actions.gd")
const RailActions := preload("res://scripts/rules/series/actions/rail_actions.gd")
const AirbaseActions := preload("res://scripts/rules/series/actions/airbase_actions.gd")
const HedgehogActions := preload("res://scripts/rules/series/actions/hedgehog_actions.gd")
const DumpBlowActions := preload("res://scripts/rules/series/actions/dump_blow_actions.gd")
const ModeActions := preload("res://scripts/rules/series/actions/mode_actions.gd")
const FuelActions := preload("res://scripts/rules/series/actions/fuel_actions.gd")
const SupplyNetworkActions := preload("res://scripts/rules/series/actions/supply_network_actions.gd")
const MovementActions := preload("res://scripts/rules/series/actions/movement_actions.gd")
const SupplyActions := preload("res://scripts/rules/series/actions/supply_actions.gd")
const AirMissionActions := preload("res://scripts/rules/series/actions/air_mission_actions.gd")
const StandardPhaseActions := preload("res://scripts/rules/series/standard_phase_actions.gd")
const CombatActions := preload("res://scripts/rules/series/actions/combat_actions.gd")
const OverrunActions := preload("res://scripts/rules/series/actions/overrun_actions.gd")
const BreakoutActions := preload("res://scripts/rules/series/actions/breakout_actions.gd")
const CombatOptionsActions := preload("res://scripts/rules/series/actions/combat_options_actions.gd")
const CombatSteps := preload("res://scripts/rules/series/combat_steps.gd")
const AirRefitActions := preload("res://scripts/rules/series/actions/air_refit_actions.gd")
const BarrageActions := preload("res://scripts/rules/series/actions/barrage_actions.gd")
const GroundMoveActions := preload("res://scripts/rules/series/actions/ground_move_actions.gd")
const ConsolidationActions := preload("res://scripts/rules/series/actions/consolidation_actions.gd")
const SpecialCombat := preload("res://scripts/rules/series/special_combat.gd")
const Capture := preload("res://scripts/rules/series/capture.gd")
const Rng := preload("res://scripts/core/rng.gd")


class FakeNetwork:
	var traced: Dictionary = {}
	var unit_traced: Dictionary = {}
	var throws: Dictionary = {}
	var connect_ok: Dictionary = {}

	func has_trace(hex: String, _mobility: String = "wheel", unit: Dictionary = {}) -> bool:
		var unit_id := str(unit.get("id", ""))
		if unit_id != "" and unit_traced.has(unit_id):
			return bool(unit_traced[unit_id])
		return bool(traced.get(hex, false))

	func in_throw_range(hq_id: String, hex: String, _unit: Dictionary = {}) -> bool:
		var row: Dictionary = throws.get(hq_id, {})
		return bool(row.get(hex, false))

	func trace(hex: String, _mobility: String = "wheel", unit: Dictionary = {}) -> Array:
		var unit_id := str(unit.get("id", ""))
		if unit_id != "" and unit_traced.has(unit_id):
			return ["SRC", hex] if bool(unit_traced[unit_id]) else []
		return ["SRC", hex] if traced.get(hex, false) else []

	func can_connect_extender(link: Dictionary) -> bool:
		return bool(connect_ok.get(str(link.get("hex", "")), true))


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	_transport_points(expect, compare)
	_extenders(expect, compare)
	_rail(expect, compare)
	_airbase(expect, compare)
	_hedgehog(expect, compare)
	_dump_blow(expect, compare)
	_modes(expect, compare)
	_reserve_release(expect, compare)
	_fuel(expect, compare)
	_supply_network(expect, compare)
	_movement(expect, compare)
	_supply(expect, compare)
	_supply_stage(expect, compare)
	_extender_stage(expect, compare)
	_air_mission(expect, compare)
	_combat_plan(expect, compare)
	_combat_terrain(expect, compare)
	_overrun_breakout(expect, compare)
	_combat_rules(expect, compare)
	_combat_roll(expect, compare)
	_combat_resolution(expect, compare)
	_air_refit(expect, compare)
	_barrage(expect, compare)
	_barrage_common_sources(expect, compare)
	_standard_phase_options(expect, compare)
	_barrage_advanced(expect, compare)
	_air_mission_execute(expect, compare)
	_air_mission_interdiction(expect, compare)
	_air_mission_flak_aftermath(expect, compare)
	_ground_move(expect, compare)
	_consolidation(expect, compare)
	_breakdown(expect, compare)
	_air_defense(expect, compare)
	_review_fixes(expect, compare)


static func _base_state() -> Dictionary:
	return {
		"phase": "movement", "phasing": "axis", "outcome": "", "pending": {},
		"turn": 2, "units": {}, "dumps": {"d1": {"side": "axis", "location": "hex",
			"hex": "A", "tokens": 6}},
		"spent": {}, "markers": [], "airBases": [], "airBaseLedger": {},
		"convertedRailEdges": {}, "railConvertedThisPhase": {"axis": 0, "soviet": 0},
		"railCapRemaining": {"axis": 5.0, "soviet": 0.0},
	}


static func _context(state: Dictionary, edges := {}) -> Dictionary:
	var context := {
		"state": state,
		"actor": "axis",
		"definitions": {
			"tp": {"id": "tp", "noncombatKind": "transport_point"},
			"ext-truck": {"id": "ext-truck", "noncombatKind": "supply_extender"},
			"inf": {"id": "inf", "factors": {"combat": {"ma": 4}, "move": {"ma": 6}},
				"mobilityByFace": {"combat": "leg", "move": "leg"}},
		},
		"board": {
			"area": {"A": true, "B": true, "C": true},
			"cells": {"A": {"city": true}, "B": {}, "C": {"city": true}},
			"neighbors": {"A": ["B"], "B": ["A", "C"], "C": ["B"]},
			"edgeOf": func(a: String, b: String) -> Dictionary:
				return edges.get(ActionSupport.edge_key(a, b), {}),
			"distance": func(a: String, b: String) -> int: return 0 if a == b else 1,
		},
		"railGauge": func(side: String) -> String:
			return "standard" if side == "axis" else "broad",
		"canUseSource": func(_side: String, _unit_hex: String, _source_hex: String) -> bool:
			return true,
		"normalizeHex": func(raw: String) -> String: return raw,
		"nextUnitId": func(prefix: String, reserved: Dictionary) -> String:
			var index := 1
			while state.units.has("%s-%d" % [prefix, index]) \
					or reserved.has("%s-%d" % [prefix, index]):
				index += 1
			return "%s-%d" % [prefix, index],
		"makeTransportPoint": func(_side: String, kind: String, points: int, hex: String,
				id: String) -> Dictionary:
			return {"id": id, "definitionId": "tp", "name": "%d TP" % points,
				"kind": "transport", "side": "axis", "hex": hex, "transportPoints": points,
				"cargo": 0, "allowance": 40.0, "mobility": "leg" if kind == "wagon" else "wheel",
				"transportKind": kind, "combat": false, "fueled": true, "mode": "combat"},
		"makeExtender": func(_side: String, kind: String, hex: String, id: String,
				split_points: Array) -> Dictionary:
			return {"id": id, "definitionId": "ext-truck", "name": "Extender",
				"side": "axis", "hex": hex, "kind": "transport", "combat": false,
				"allowance": 20.0, "mobility": "wheel", "transportPoints": 0, "cargo": 0,
				"transportKind": kind, "splitPoints": split_points.duplicate()},
		"resizeTransportPoint": func(unit: Dictionary, points: int) -> Dictionary:
			var copy: Dictionary = unit.duplicate(true)
			copy["transportPoints"] = points
			return copy,
	}
	return context


static func _tp(id: String, points: int, hex := "A", cargo := 0) -> Dictionary:
	return {"id": id, "definitionId": "tp", "name": "%s TP" % id, "kind": "transport",
		"side": "axis", "hex": hex, "transportPoints": points, "cargo": cargo,
		"allowance": 40.0, "mobility": "wheel", "transportKind": "truck",
		"combat": false, "fueled": true, "mode": "combat"}


static func _transport_points(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state.units["tp4"] = _tp("tp4", 4)
	var before := state.duplicate(true)
	var context := _context(state)
	var loaded := TransportActions.plan_load(context, "tp4")
	expect.call(loaded.ok, "通规动作 · 夹具运输点可装载")
	if loaded.ok:
		var patch: Dictionary = loaded.value.patch
		compare.call(int(patch.dumpUpserts.d1.tokens), 0, "通规动作 · 装载只把补给站减少写入 patch")
		compare.call(int(patch.unitUpserts.tp4.cargo), 6, "通规动作 · 装载货载写入 patch")
		compare.call(float(patch.stateSets.spent.tp4), 4.0, "通规动作 · 装载耗 10% MA 写入 patch")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 装载规划不直接修改对局状态")
	var split_state := _base_state()
	split_state.units["tp2"] = _tp("tp2", 2, "A", 5)
	var split_before := split_state.duplicate(true)
	var split := TransportActions.plan_split(_context(split_state), "tp2")
	expect.call(split.ok, "通规动作 · 夹具运输点可拆分")
	if split.ok:
		var patch: Dictionary = split.value.patch
		compare.call((patch.unitUpserts as Dictionary).size(), 2, "通规动作 · 拆分返回两个算子落盘")
		compare.call(int(patch.unitUpserts.tp2.transportPoints), 1, "通规动作 · 拆分保留原算子 1 点")
		compare.call(int(patch.unitUpserts[str(split.value.newId)].cargo), 4, "通规动作 · 拆分新算子带走 4T")
	compare.call(JSON.stringify(split_state) == JSON.stringify(split_before), true,
		"通规动作 · 拆分规划不直接修改对局状态")


static func _extenders(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state.units["tp3"] = _tp("tp3", 3)
	state.units["tp2"] = _tp("tp2", 2)
	var before := state.duplicate(true)
	var formed := ExtenderActions.plan_convert(_context(state), ["tp3", "tp2"])
	expect.call(formed.ok, "通规动作 · 夹具 5 点可组成延补队")
	if formed.ok:
		var patch: Dictionary = formed.value.patch
		var ext_id := str(formed.value.unitId)
		expect.call(patch.unitUpserts.has(ext_id) and (patch.unitRemoves as Array).size() == 2,
			"通规动作 · 延补队转换只生成 patch 增删")
		compare.call(float(patch.stateSets.spent[ext_id]), 10.0, "通规动作 · 延补队半额 MA 写入 patch")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 延补队规划不直接修改对局状态")
	var ext_state := _base_state()
	ext_state.units["ext1"] = {"id": "ext1", "definitionId": "ext-truck", "name": "Extender",
		"side": "axis", "hex": "A", "kind": "transport", "allowance": 20.0,
		"mobility": "wheel", "transportKind": "truck", "splitPoints": [3, 2]}
	var flipped := ExtenderActions.plan_split(_context(ext_state), "ext1")
	expect.call(flipped.ok, "通规动作 · 夹具延补队可翻回运输点数")
	if flipped.ok:
		var patch: Dictionary = flipped.value.patch
		var ids: Array = flipped.value.unitIds
		expect.call(ids.size() == 2 and str(ids[0]) != str(ids[1]),
			"通规动作 · 一次翻回的多个运输点编号互不冲突")
		compare.call(int(patch.unitUpserts[str(ids[0])].transportPoints), 3, "通规动作 · 翻回保留原 3 点面额")
		compare.call(int(patch.unitUpserts[str(ids[1])].transportPoints), 2, "通规动作 · 翻回保留原 2 点面额")


static func _rail(expect: Callable, compare: Callable) -> void:
	var edges := {
		"A|B": {"rail": true, "gauge": "standard"},
		"B|C": {"rail": true, "gauge": "standard"},
	}
	var state := _base_state()
	state.units["r1"] = {"id": "r1", "definitionId": "recon", "name": "Rail Unit",
		"side": "axis", "hex": "A", "combat": true, "mode": "move", "mobility": "wheel",
		"printedRe": 1.0, "allowance": 10.0}
	var before := state.duplicate(true)
	var context := _context(state, edges)
	compare.call(RailActions.targets(context, "r1"), ["C"], "通规动作 · 铁路可达目标由可用轨边枚举")
	var moved := RailActions.plan_transport(context, "r1", "C")
	expect.call(moved.ok, "通规动作 · 夹具可铁路运输")
	if moved.ok:
		var patch: Dictionary = moved.value.patch
		compare.call(str(patch.unitUpserts.r1.hex), "C", "通规动作 · 铁路落位写入 patch")
		compare.call(float(patch.stateSets.spent.r1), 10.0, "通规动作 · 铁路运输后定身写入 patch")
		expect.call(float(patch.stateSets.railCapRemaining.axis) < 5.0,
			"通规动作 · 铁路运力扣减写入 patch")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 铁路运输规划不直接修改对局状态")
	var repair_state := _base_state()
	var repair_context := _context(repair_state, {
		"A|B": {"rail": true}, "B|C": {"rail": true},
	})
	var engineer := {"id": "rr", "side": "axis", "hex": "B", "allowance": 20.0,
		"ability": ["rail_repair"]}
	var converted := RailActions.plan_repair_auto_convert(repair_context, engineer, "B")
	expect.call(converted.ok, "通规动作 · 夹具工兵可自动换轨")
	if converted.ok:
		var sets: Dictionary = converted.value.patch.stateSets
		compare.call((sets.convertedRailEdges as Dictionary).size(), 2, "通规动作 · 换轨只写入两条轨边")
		compare.call(int(sets.railConvertedThisPhase.axis), 1, "通规动作 · 换轨按格计数（一格多条轨边仍计 1 格）")
		compare.call(int(sets.railConvertedByUnitThisPhase.rr), 1, "通规动作 · 换轨同时按单位记额度")
		compare.call((sets.convertedRailHexesThisPhase as Array), ["B"], "通规动作 · 本阶段已换轨格入账")
	compare.call(repair_state.convertedRailEdges.is_empty(), true,
		"通规动作 · 换轨规划不直接修改对局状态")

	## 13.3f-B / 13.3g：普通移动进入铁路格自动换轨，不耗额外 MP；非战斗面/敌 ZOC 不换轨。
	var move_state := _base_state()
	move_state["control"] = {}
	move_state["stopped"] = {}
	move_state["rng"] = Rng.create_rng_state(12345)
	move_state.units["rr"] = {"id": "rr", "name": "Rail Repair", "side": "axis", "hex": "A",
		"combat": true, "attackCapable": false, "mode": "combat", "mobility": "leg",
		"allowance": 4.0, "printedRe": 1.0, "ability": ["rail_repair"]}
	var move_context := _context(move_state, {
		"A|B": {"rail": true}, "B|C": {"rail": true}, "C|D": {"rail": true},
	})
	move_context["board"]["area"]["D"] = true
	move_context["board"]["cells"]["D"] = {}
	move_context["board"]["neighbors"]["C"] = ["B", "D"]
	move_context["board"]["neighbors"]["D"] = ["C"]
	move_context["canAct"] = func(_unit: Dictionary) -> bool: return true
	move_context["moveBudget"] = func(unit: Dictionary) -> float: return float(unit.get("allowance", 0.0))
	move_context["board"]["cost"] = func(_a: String, _b: String, _mobility: String) -> Variant: return 1
	move_context["board"]["isSource"] = func(_hex: String, _side: String) -> bool: return false
	var auto_move := MovementActions.plan_move_unit(move_context, "rr", "D")
	expect.call(auto_move.ok, "通规动作 · 铁路修理单位可普通移动进入铁路格")
	if auto_move.ok:
		var moved_patch: Dictionary = auto_move.value.patch
		var moved_sets: Dictionary = moved_patch.stateSets
		compare.call(str(moved_patch.unitUpserts.rr.hex), "D", "通规动作 · 自动换轨不改变移动落位")
		compare.call(float(moved_sets.spent.rr), 3.0, "通规动作 · 自动换轨不额外消耗 MP")
		compare.call((moved_sets.convertedRailEdges as Dictionary).size(), 3,
			"通规动作 · 沿途进入的铁路格自动换轨（B、C 两格共 3 条轨边）")
		compare.call(int(moved_sets.railConvertedByUnitThisPhase.rr), 2,
			"通规动作 · 自动换轨按进入格数记额度")
	var move_face_state := _base_state()
	move_face_state["control"] = {}
	move_face_state["stopped"] = {}
	move_face_state.units["rr2"] = {"id": "rr2", "name": "Rail Repair", "side": "axis", "hex": "A",
		"combat": true, "mode": "move", "mobility": "leg", "allowance": 4.0, "printedRe": 1.0,
		"ability": ["rail_repair"]}
	var move_face_context := _context(move_face_state, {"A|B": {"rail": true}})
	move_face_context["canAct"] = func(_unit: Dictionary) -> bool: return true
	move_face_context["moveBudget"] = func(unit: Dictionary) -> float: return float(unit.get("allowance", 0.0))
	move_face_context["board"]["cost"] = func(_a: String, _b: String, _mobility: String) -> Variant: return 1
	move_face_context["board"]["isSource"] = func(_hex: String, _side: String) -> bool: return false
	var move_face := MovementActions.plan_move_unit(move_face_context, "rr2", "B")
	expect.call(move_face.ok and not (move_face.value.patch.stateSets as Dictionary).has("convertedRailEdges"),
		"通规动作 · 13.3g-D 非战斗面移动进入铁路格不自动换轨")
	var zoc_state := _base_state()
	zoc_state["control"] = {}
	zoc_state["stopped"] = {}
	zoc_state.units["rr3"] = {"id": "rr3", "name": "Rail Repair", "side": "axis", "hex": "A",
		"combat": true, "mode": "combat", "mobility": "leg", "allowance": 4.0, "printedRe": 1.0,
		"ability": ["rail_repair"]}
	zoc_state.units["enemy"] = {"id": "enemy", "side": "soviet", "hex": "C", "combat": true,
		"attackCapable": true}
	var zoc_context := _context(zoc_state, {"A|B": {"rail": true}, "B|C": {"rail": true}})
	zoc_context["canAct"] = func(_unit: Dictionary) -> bool: return true
	zoc_context["moveBudget"] = func(unit: Dictionary) -> float: return float(unit.get("allowance", 0.0))
	zoc_context["board"]["cost"] = func(_a: String, _b: String, _mobility: String) -> Variant: return 1
	zoc_context["board"]["isSource"] = func(_hex: String, _side: String) -> bool: return false
	var zoc_move := MovementActions.plan_move_unit(zoc_context, "rr3", "B")
	expect.call(zoc_move.ok and not (zoc_move.value.patch.stateSets as Dictionary).has("convertedRailEdges"),
		"通规动作 · 13.3f-A 敌方 ZOC 格自动换轨被拒绝")

	## 13.3g-B/C：铁路修理单位可在战斗模式下铁路运输，且可在任意铁路格登车/卸货；不扣后续 MA。
	var rail_repair_state := _base_state()
	rail_repair_state.units["rr"] = {"id": "rr", "name": "Rail Repair", "side": "axis", "hex": "A",
		"combat": true, "mode": "combat", "mobility": "leg", "allowance": 4.0,
		"printedRe": 1.0, "ability": ["rail_repair"]}
	var rail_repair_context := _context(rail_repair_state, {"A|B": {"rail": true, "gauge": "standard"}})
	var combat_rail := RailActions.plan_transport(rail_repair_context, "rr", "B")
	expect.call(combat_rail.ok, "通规动作 · 13.3g-B 铁路修理单位战斗模式可铁路运输")
	if combat_rail.ok:
		var combat_patch: Dictionary = combat_rail.value.patch
		compare.call(str(combat_patch.unitUpserts.rr.hex), "B", "通规动作 · 铁路修理单位可在非卸货格卸货")
		expect.call(not (combat_patch.stateSets.spent as Dictionary).has("rr"),
			"通规动作 · 13.3g-B 铁路修理单位铁路运输后保留剩余 MA（不减登车前额度）")
	var overload_state := _base_state()
	overload_state["spent"] = {"rr": 3.0}
	overload_state.units["rr"] = rail_repair_state.units["rr"].duplicate(true)
	var overload_context := _context(overload_state, {"A|B": {"rail": true, "gauge": "standard"}})
	var overload := RailActions.plan_transport(overload_context, "rr", "B")
	expect.call(not overload.ok, "通规动作 · 13.3e-1 登车前超过一半 MA 不能铁路运输")
	rail_repair_state["convertedRailHexesThisPhase"] = ["A"]
	var leap_context := _context(rail_repair_state, {"A|B": {"rail": true, "gauge": "standard"}})
	var leap_rail := RailActions.plan_transport(leap_context, "rr", "B")
	expect.call(leap_rail.ok and bool(leap_rail.value.patch.stateSets.railRepairLeapfrog.rr),
		"通规动作 · 13.3g-A 铁路修理单位经本阶段已换轨格铁路移动即记接力")
	if leap_rail.ok:
		rail_repair_state.units.rr.hex = "B"
		rail_repair_state["railRepairLeapfrog"] = {"rr": true}
		rail_repair_state["convertedRailEdges"] = {}
		var leap_denied := RailActions.plan_repair_auto_convert(leap_context, rail_repair_state.units.rr, "B")
		expect.call(not leap_denied.ok, "通规动作 · 13.3g-A 已铁路移动经过新换轨格的工兵不能再换轨（不能接力）")


	compare.call(RailActions.plan_turn_reset({"railCap": {"axis": 0, "soviet": 2}, "railCapRemaining": {"axis": 0, "soviet": 0}},
		{"axis": 1, "soviet": 3}).value.railCap, {"axis": 1.0, "soviet": 3.0}, "通规动作 · 铁路运力每回合按给定容量回满")
	compare.call(RailActions.plan_turn_reset({"railCap": {"red": 1, "blue": 2}},
		{"red": 5, "blue": 4}).value.railCap, {"red": 5.0, "blue": 4.0},
		"通规动作 · 铁路运力重置不写死作品双方名称")
	compare.call(RailActions.plan_turn_reset({"railCap": {"red": 1, "green": 2}},
		{"red": 5}).value.railCap, {"red": 5.0, "green": 2.0},
		"通规动作 · 未在容量表列出的既有阵营保留原容量")
	var free := RailActions.plan_free_rail_arrivals(3, ["C1"], [{"hex": "E1", "sp": 2}], ["C1", "C2"], ["E1", "E2"])
	expect.call(free.ok, "通规动作 · 免费铁运到达计划可生成")
	if free.ok:
		compare.call(int(free.value.railCapUsed), 0, "通规动作 · 免费铁运不扣铁路运力")
		compare.call(free.value.placements, [{"hex": "C1", "sp": 1, "reason": "freeRail"},
			{"hex": "E1", "sp": 2, "reason": "edgeSource"}], "通规动作 · 免费铁运每城市格 1 SP，余量落图边源")
	expect.call(not RailActions.plan_free_rail_arrivals(1, ["C1", "C1"], [], ["C1"], ["E1"]).ok,
		"通规动作 · 同一城市格不能重复免费放 SP")
	expect.call(not RailActions.plan_free_rail_arrivals(1, ["C1"], [{"hex": "E1", "sp": 1}], ["C1"], ["E1"]).ok,
		"通规动作 · 没有余量时不能给图边落点")
	expect.call(not RailActions.plan_free_rail_arrivals(2, ["C1"], [{"hex": "E1", "sp": 0}], ["C1"], ["E1"]).ok,
		"通规动作 · 图边落点 SP 必须为正且合计等于余量")
	expect.call(not RailActions.plan_free_rail_arrivals(2, ["C1"], [{"hex": "X", "sp": 1}], ["C1"], ["E1"]).ok,
		"通规动作 · 余量不能落非图边补给源格")
	expect.call(not RailActions.plan_free_rail_arrivals(1, ["C2"], [], ["C2"], ["E1"], ["C1"]).ok,
		"通规动作 · 免费铁运候选格必须属于可卸货格")


static func _airbase(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state.dumps = {"d1": {"side": "axis", "location": "hex", "hex": "B", "tokens": 5}}
	state.units["eng"] = {"id": "eng", "definitionId": "", "name": "Engineer",
		"side": "axis", "hex": "B", "combat": true, "mode": "combat",
		"allowance": 4.0, "printedRe": 1.0, "ability": ["engineer"]}
	var before := state.duplicate(true)
	var context := _context(state)
	compare.call(AirbaseActions.options(context, "A", "axis"), ["build"],
		"通规动作 · 基地施工选项由工兵距离与施工记录决定")
	var built := AirbaseActions.plan_work(context, "A", "build")
	expect.call(built.ok, "通规动作 · 夹具可修建空军基地")
	if built.ok:
		var patch: Dictionary = built.value.patch
		var sets: Dictionary = patch.stateSets
		compare.call(int((sets.airBases as Array)[0].level), 1, "通规动作 · 新建基地 1 级写入 patch")
		compare.call(int(patch.dumpUpserts.d1.tokens), 1, "通规动作 · 新建基地扣 4T 写入 patch")
		compare.call(float(sets.spent.eng), 4.0, "通规动作 · 施工工兵定身写入 patch")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 空军基地规划不直接修改对局状态")


static func _max_one_judge() -> Dictionary:
	return {"judges": {"hedgehogBuild": [{"layer": "work", "codePrefix": "test:", "rule": "test",
		"veto": func(facts: Dictionary) -> Variant:
			if int(facts.get("targetLevel", 0)) > 1:
				return {"code": "test:hedgehog-level", "message": "环形工事最高一级"}
			return null}]}}


static func _hedgehog(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state.dumps = {"d1": {"side": "axis", "location": "hex", "hex": "A", "tokens": 10}}
	state.units["inf1"] = {"id": "inf1", "definitionId": "inf", "name": "Inf",
		"side": "axis", "hex": "A", "combat": true, "mode": "combat",
		"allowance": 4.0, "printedRe": 1.0, "ability": [], "abilities": []}
	var before := state.duplicate(true)
	var context := _context(state)
	compare.call(HedgehogActions.options(context, "A", "axis"), ["build"],
		"通规动作 · 目标格 1RE 战斗模式单位可修建环形工事")
	var built := HedgehogActions.plan_work(context, "A", "build")
	expect.call(built.ok, "通规动作 · 夹具可修建环形工事")
	if built.ok:
		var patch: Dictionary = built.value.patch
		var sets: Dictionary = patch.stateSets
		compare.call(int(sets.hedgehogs.A.level), 1, "通规动作 · 环形工事 1 级写入 patch")
		compare.call(str(sets.hedgehogs.A.side), "axis", "通规动作 · 环形工事归属写入 patch")
		compare.call(int(patch.dumpUpserts.d1.tokens), 2, "通规动作 · 修建环形工事扣 2SP（8T）")
		compare.call(float(sets.spent.inf1), 4.0, "通规动作 · 施工小队本阶段定身")
		compare.call(int(sets.hedgehogLedger["2|A"].built), 1, "通规动作 · 本回合已修建账本")
		compare.call(int(built.value.cost), 2, "通规动作 · 环形工事费用摘要为 2 SP")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 环形工事规划不直接修改对局状态")
	var moved_state := state.duplicate(true)
	moved_state.spent = {"inf1": 1.0}
	compare.call(HedgehogActions.options(_context(moved_state), "A", "axis"), [],
		"通规动作 · 已移动单位不能修建环形工事")
	var built_again_state := state.duplicate(true)
	built_again_state.hedgehogLedger = {"2|A": {"built": 1, "reduced": 0}}
	var built_twice := HedgehogActions.plan_work(_context(built_again_state), "A", "build")
	expect.call(not built_twice.ok and built_twice.errorCode == "action:hedgehog-built",
		"通规动作 · 同格同回合不能再次修建")
	# 16.0c：己方动态工事免费降低一级，降到 0 即移除。
	var red_state := _base_state()
	red_state.dumps = {"d1": {"side": "axis", "location": "hex", "hex": "A", "tokens": 10}}
	red_state.hedgehogs = {"A": {"level": 1, "side": "axis"}}
	red_state.units["inf1"] = {"id": "inf1", "definitionId": "inf", "name": "Inf",
		"side": "axis", "hex": "A", "combat": true, "mode": "combat",
		"allowance": 4.0, "printedRe": 1.0, "ability": [], "abilities": []}
	var red_ctx := _context(red_state)
	red_ctx["fortAt"] = func(hex: String) -> Dictionary: return red_state.hedgehogs.get(hex, {})
	red_ctx["compiled"] = _max_one_judge()
	compare.call(HedgehogActions.options(red_ctx, "A", "axis"), ["reduce"],
		"通规动作 · 己方环形工事可降低")
	var reduced := HedgehogActions.plan_work(red_ctx, "A", "reduce")
	expect.call(reduced.ok, "通规动作 · 夹具可降低环形工事")
	if reduced.ok:
		var rpatch: Dictionary = reduced.value.patch
		var rsets: Dictionary = rpatch.stateSets
		expect.call(not rsets.hedgehogs.has("A"), "通规动作 · 降到 1 级以下移除工事")
		compare.call(int(rsets.hedgehogLedger["2|A"].reduced), 1, "通规动作 · 本回合已降低账本")
		expect.call((rpatch.dumpUpserts as Dictionary).is_empty(), "通规动作 · 降低环形工事免费")
		compare.call(float(rsets.spent.inf1), 4.0, "通规动作 · 降低工事同样定身")
	var enemy_ctx := _context(red_state)
	enemy_ctx["forts"] = {"A": {"level": 1, "side": "soviet"}}
	var enemy_red := HedgehogActions.plan_work(enemy_ctx, "A", "reduce")
	expect.call(not enemy_red.ok and enemy_red.errorCode == "action:hedgehog-enemy",
		"通规动作 · 不能降低敌方环形工事")
	# 13.8d / 13.8a：HQ 的 engineering_when_combat、步行 2 格半径、未移动。
	var hq_state := _base_state()
	hq_state.dumps = {"d1": {"side": "axis", "location": "hex", "hex": "A", "tokens": 8}}
	hq_state.units["hq"] = {"id": "hq", "definitionId": "", "name": "HQ",
		"side": "axis", "hex": "A", "combat": true, "mode": "combat",
		"allowance": 4.0, "printedRe": 1.0, "ability": ["hq"], "abilities": ["engineering_when_combat"]}
	var hq_ctx := _context(hq_state)
	hq_ctx.board.cost = func(_a: String, _b: String, _mobility: String) -> Variant: return 1.0
	compare.call(HedgehogActions.options(hq_ctx, "B", "axis"), ["build"],
		"通规动作 · 战斗面 HQ 具工程能力可在 1 格内施工")
	var hq_built := HedgehogActions.plan_work(hq_ctx, "B", "build")
	expect.call(hq_built.ok and str(hq_built.value.builderKind) == "engineer"
		and hq_built.value.builderIds == ["hq"], "通规动作 · 工程 HQ 施工记录工程执行者")
	if hq_built.ok:
		compare.call(int(hq_built.value.patch.dumpUpserts.d1.tokens), 0,
			"通规动作 · 工程 HQ 从其可达补给站扣 8T")
		compare.call(int(hq_built.value.patch.stateSets.hedgehogs.B.level), 1,
			"通规动作 · 工程 HQ 在目标格写入 1 级工事")
	var hq_move_state := hq_state.duplicate(true)
	hq_move_state.units.hq.mode = "move"
	var hq_move_ctx := _context(hq_move_state)
	hq_move_ctx.board.cost = func(_a: String, _b: String, _mobility: String) -> Variant: return 1.0
	compare.call(HedgehogActions.options(hq_move_ctx, "B", "axis"), [],
		"通规动作 · 移动面 HQ 不具工程能力")
	# 步行 MP > 2 不可施工：A→B→C 共 2 格可达，D 共 3 格不可达。
	var far_ctx := _context(hq_state)
	far_ctx.board.area = {"A": true, "B": true, "C": true, "D": true}
	far_ctx.board.neighbors = {"A": ["B"], "B": ["A", "C"], "C": ["B", "D"], "D": ["C"]}
	far_ctx.board.cost = func(_a: String, _b: String, _mobility: String) -> Variant: return 1.0
	compare.call(HedgehogActions.options(far_ctx, "C", "axis"), ["build"],
		"通规动作 · 工程单位可及步行 MP 2 格")
	compare.call(HedgehogActions.options(far_ctx, "D", "axis"), [],
		"通规动作 · 工程单位不可及步行 MP 3 格")
	# 专规格局否决（如斯摩棱斯克 1 级封顶）由 context.compiled 传入。
	var veto_ctx := _context(state)
	veto_ctx["forts"] = {"A": {"level": 1, "side": "axis"}}
	veto_ctx["compiled"] = _max_one_judge()
	var denied := HedgehogActions.plan_work(veto_ctx, "A", "build")
	expect.call(not denied.ok and denied.errorCode == "test:hedgehog-level",
		"通规动作 · 环形工事修建调用专规否决")


static func _dump_blow(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state.rng = Rng.create_rng_state(4242)
	state.dumps = {
		"d1": {"side": "axis", "location": "hex", "hex": "A", "tokens": 10},
		"d2": {"side": "soviet", "location": "hex", "hex": "B", "tokens": 8},
		"d3": {"side": "axis", "location": "hex", "hex": "C", "tokens": 3},
		"d4": {"side": "axis", "location": "hex", "hex": "B", "tokens": 16},
	}
	state.units["truck"] = {"id": "truck", "definitionId": "tp", "kind": "transport",
		"side": "axis", "hex": "A", "transportPoints": 2, "cargo": 4}
	var before := state.duplicate(true)
	var context := _context(state)
	context["errorNamespace"] = "test"
	compare.call(DumpBlowActions._percent_for_die(1), 25, "通规动作 · 销毁表 1 点 25%")
	compare.call(DumpBlowActions._percent_for_die(3), 50, "通规动作 · 销毁表 2-3 点 50%")
	compare.call(DumpBlowActions._percent_for_die(5), 75, "通规动作 · 销毁表 4-5 点 75%")
	compare.call(DumpBlowActions._percent_for_die(6), 100, "通规动作 · 销毁表 6 点 100%")
	var options := DumpBlowActions.options(context)
	compare.call(options.size(), 2, "通规动作 · 只列己方有整 SP 的补给站")
	compare.call(str(options[0].id), "d1", "通规动作 · 可选补给站按 id 排序")
	compare.call(int(options[0].sp), 2, "通规动作 · 持有 10T 折算 2 SP")
	compare.call(int(options[0].t), 2, "通规动作 · 持有 10T 余 2 T")
	compare.call(int(options[0].spT), 8, "通规动作 · 可销毁目标为全部 SP 的 8T")
	var planned := DumpBlowActions.plan_blow(context, "d1", -1, 4)
	expect.call(planned.ok, "通规动作 · 夹具可销毁补给站 %s" % planned.get("errorMessage", ""))
	if planned.ok:
		var value: Dictionary = planned.value
		var patch: Dictionary = value.patch
		compare.call(int(value.die), 4, "通规动作 · 固定骰面沿用传入值")
		compare.call(int(value.percent), 75, "通规动作 · 1d6=4 查表 75%")
		compare.call(int(value.destroyedT), 6, "通规动作 · 8T × 75% 取整销毁 6T")
		compare.call(int(patch.dumpUpserts.d1.tokens), 4, "通规动作 · 销毁后余额 4T 写入 patch")
		compare.call(int(patch.stateSets.dumpBlowAttempts.d1.count), 1,
			"通规动作 · 本阶段该站销毁尝试记账")
		expect.call(not patch.stateSets.has("rng"), "通规动作 · 固定骰面不推进 rng")
		expect.call(not (patch.unitUpserts as Dictionary).has("truck"),
			"通规动作 · 运输点数及其装载不以此方式摧毁")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 销毁补给站规划不直接修改对局状态")
	var second := state.duplicate(true)
	second.dumps.d1.tokens = 4
	second.dumpBlowAttempts = {"d1": {"turn": 2, "phase": "movement", "actor": "axis", "count": 1}}
	var repeated := DumpBlowActions.plan_blow(_dump_context(second), "d1", -1, 6)
	expect.call(not repeated.ok and repeated.errorCode == "test:dump-blow-attempted",
		"通规动作 · 每阶段每补给站只能尝试一次")
	compare.call(DumpBlowActions.options(_dump_context(second)).size(), 1,
		"通规动作 · 已尝试的补给站不再列入可选")
	var partial := state.duplicate(true)
	partial.dumps = {"d4": {"side": "axis", "location": "hex", "hex": "B", "tokens": 16}}
	var partial_plan := DumpBlowActions.plan_blow(_dump_context(partial), "d4", 4, 1)
	expect.call(partial_plan.ok and int(partial_plan.value.destroyedT) == 1
		and int(partial_plan.value.tokensAfter) == 15,
		"通规动作 · 只销毁部分 SP：4T × 25% 取整销毁 1T")
	var wrong := state.duplicate(true)
	wrong.phase = "combat"
	var wrong_context := _dump_context(wrong)
	compare.call(DumpBlowActions.options(wrong_context).size(), 0,
		"通规动作 · 战斗阶段不可销毁补给站")
	var wrong_plan := DumpBlowActions.plan_blow(wrong_context, "d1", -1, 6)
	expect.call(not wrong_plan.ok and wrong_plan.errorCode == "test:dump-blow-phase",
		"通规动作 · 非移动环节销毁补给站被拒")
	# 反应阶段由非阶段玩家行动（7.0a）：苏军可销毁己方补给站。
	var reaction := _base_state()
	reaction.phase = "reaction"
	reaction.phasing = "axis"
	reaction.rng = Rng.create_rng_state(99)
	reaction.dumps = {
		"d2": {"side": "soviet", "location": "hex", "hex": "B", "tokens": 8},
		"d1": {"side": "axis", "location": "hex", "hex": "A", "tokens": 8},
	}
	var reaction_context := _context(reaction)
	reaction_context["actor"] = "soviet"
	reaction_context["errorNamespace"] = "test"
	compare.call(DumpBlowActions.options(reaction_context).size(), 1,
		"通规动作 · 反应阶段行动方只列己方补给站")
	var reaction_plan := DumpBlowActions.plan_blow(reaction_context, "d2", -1, 6)
	expect.call(reaction_plan.ok and int(reaction_plan.value.tokensAfter) == 0,
		"通规动作 · 反应阶段可销毁己方全部 SP")
	var enemy_plan := DumpBlowActions.plan_blow(reaction_context, "d1", -1, 6)
	expect.call(not enemy_plan.ok and enemy_plan.errorCode == "test:dump-blow-owner",
		"通规动作 · 不能销毁敌方补给站")
	var no_sp_plan := DumpBlowActions.plan_blow(context, "d3", -1, 6)
	expect.call(not no_sp_plan.ok and no_sp_plan.errorCode == "test:dump-blow-no-sp",
		"通规动作 · 不足 1 SP 的余数 T 不能作为销毁目标")
	var rolled_context := _dump_context(state)
	rolled_context["rngBefore"] = state.rng.duplicate(true)
	var rolled := DumpBlowActions.plan_blow(rolled_context, "d1", -1, 0)
	expect.call(rolled.ok and rolled.value.patch.stateSets.has("rng"),
		"通规动作 · 未指定骰面时从 rng 掷 1d6 并写回 patch")
	expect.call(JSON.stringify(rolled_context.state.rng) == JSON.stringify(rolled_context.rngBefore),
		"通规动作 · 随机规划不直接推进对局 rng")


static func _dump_context(state: Dictionary) -> Dictionary:
	var context := _context(state)
	context["errorNamespace"] = "test"
	return context


static func _modes(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state.units["inf1"] = {"id": "inf1", "definitionId": "inf", "name": "Inf",
		"side": "axis", "hex": "A", "combat": true, "mode": "combat", "moveMode": false,
		"allowance": 4.0, "mobility": "leg", "reserve": false, "disorganized": false}
	var before := state.duplicate(true)
	var context := _context(state)
	context["canAct"] = func(_unit: Dictionary) -> bool: return true
	var flipped := ModeActions.plan_flip(context, "inf1")
	expect.call(flipped.ok, "通规动作 · 夹具单位可翻至移动面")
	if flipped.ok:
		var patch: Dictionary = flipped.value.patch
		compare.call(str(patch.unitUpserts.inf1.mode), "move", "通规动作 · 翻面模式写入 patch")
		compare.call(float(patch.unitUpserts.inf1.allowance), 6.0, "通规动作 · 翻面 MA 取印刷面")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 翻面规划不直接修改对局状态")
	var setup_ctx := _context(state)
	setup_ctx["setupOpen"] = true
	var moved := ModeActions.plan_setup_move(setup_ctx, "inf1", "C")
	expect.call(moved.ok and str(moved.value.patch.unitUpserts.inf1.hex) == "C",
		"通规动作 · 初设移动只写 patch")
	var reserve := ModeActions.plan_setup_toggle_reserve(setup_ctx, "inf1")
	expect.call(reserve.ok and bool(reserve.value.patch.unitUpserts.inf1.reserve),
		"通规动作 · 初设预备切换只写 patch")
	var setup_flip := ModeActions.plan_setup_flip(setup_ctx, "inf1")
	expect.call(setup_flip.ok and str(setup_flip.value.patch.unitUpserts.inf1.mode) == "move",
		"通规动作 · 初设翻面只写 patch")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 初设规划不直接修改对局状态")


static func _reserve_release(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state.phase = "reaction"
	state.phasing = "soviet"
	var base_unit := {"id": "res1", "definitionId": "inf", "name": "Reserve",
		"side": "axis", "hex": "A", "combat": true, "mode": "combat", "moveMode": false,
		"allowance": 4.0, "mobility": "leg", "reserve": true, "released": false,
		"disorganized": false}
	state.units["res1"] = base_unit.duplicate(true)
	state.units["res2"] = {"id": "res2", "definitionId": "inf", "name": "Soviet Reserve",
		"side": "soviet", "hex": "B", "combat": true, "mode": "combat", "moveMode": false,
		"allowance": 4.0, "mobility": "leg", "reserve": true, "released": false,
		"disorganized": false}
	state.units["dg1"] = {"id": "dg1", "definitionId": "inf", "name": "DG Reserve",
		"side": "axis", "hex": "C", "combat": true, "mode": "combat", "moveMode": false,
		"allowance": 4.0, "mobility": "leg", "reserve": true, "released": false,
		"disorganized": true}
	var before := state.duplicate(true)
	var context := _context(state)
	var planned := ModeActions.plan_release_reserve(context, "res1")
	expect.call(planned.ok, "通规动作 · 反应阶段非阶段方可释放预备 %s" % planned.get("errorMessage", ""))
	if planned.ok:
		var patch: Dictionary = planned.value.patch
		compare.call(bool(patch.unitUpserts.res1.reserve), false, "通规动作 · 释放预备摘除预备标记")
		compare.call(bool(patch.unitUpserts.res1.released), true, "通规动作 · 释放预备置本阶段已释放旗标")
		compare.call(float(planned.value.maMult), 0.5, "通规动作 · 反应阶段释放预备半 MA")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 预备释放规划不直接修改对局状态")
	var phasing_context := _context(state)
	phasing_context.actor = "soviet"
	phasing_context.state = state.duplicate(true)
	phasing_context.state.phasing = "soviet"
	var phasing_denied := ModeActions.plan_release_reserve(phasing_context, "res2")
	expect.call(not phasing_denied.ok, "通规动作 · 反应阶段阶段玩家不能释放预备")
	var owner_denied := ModeActions.plan_release_reserve(context, "res2")
	expect.call(not owner_denied.ok and owner_denied.errorCode == "action:reserve-owner",
		"通规动作 · 不能释放敌方预备")
	var dg_denied := ModeActions.plan_release_reserve(context, "dg1")
	expect.call(not dg_denied.ok, "通规动作 · 混乱单位不能释放预备")
	var released_state := state.duplicate(true)
	released_state.units.res1.reserve = false
	released_state.units.res1.released = true
	var released_denied := ModeActions.plan_release_reserve(_context(released_state), "res1")
	expect.call(not released_denied.ok, "通规动作 · 本阶段已释放不能再释放")
	var movement_state := state.duplicate(true)
	movement_state.phase = "movement"
	movement_state.phasing = "axis"
	var movement_denied := ModeActions.plan_release_reserve(_context(movement_state), "res1")
	expect.call(not movement_denied.ok, "通规动作 · 移动阶段不能释放预备")
	var exploit_state := state.duplicate(true)
	exploit_state.phase = "exploitation"
	exploit_state.phasing = "axis"
	var exploit_context := _context(exploit_state)
	exploit_context.actor = "axis"
	var exploit_planned := ModeActions.plan_release_reserve(exploit_context, "res1")
	expect.call(exploit_planned.ok and float(exploit_planned.value.maMult) == 1.0,
		"通规动作 · 进击阶段阶段玩家可释放预备并获全 MA")


static func _fuel(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state.units["arm1"] = {"id": "arm1", "definitionId": "inf", "name": "Armor",
		"side": "axis", "hex": "A", "combat": true, "mode": "combat",
		"mobility": "wheel", "fueled": false, "formation": "PzG 2", "allowance": 8.0}
	state.units["wagon1"] = {"id": "wagon1", "definitionId": "", "name": "Wagon",
		"kind": "transport", "side": "axis", "hex": "A", "cargo": 2, "formation": "PzG 2"}
	var before := state.duplicate(true)
	var context := _context(state)
	context["canAct"] = func(_unit: Dictionary) -> bool: return true
	var sources := FuelActions.payment_sources(context, state.units.arm1, 1, "fuel")
	expect.call(sources.size() == 2 and str(sources[0].id) == "d1" and str(sources[1].id) == "wagon1",
		"通规动作 · 燃料付款来源列出可达补给站与同编队运输车")
	var fueled := FuelActions.plan_fuel_unit(context, "arm1", "d1")
	expect.call(fueled.ok, "通规动作 · 夹具单位可从补给站加油")
	if fueled.ok:
		var patch: Dictionary = fueled.value.patch
		compare.call(int(patch.dumpUpserts.d1.tokens), 5, "通规动作 · 加油扣 1T 写入 patch")
		compare.call(bool(patch.unitUpserts.arm1.fueled), true, "通规动作 · 加油标记写入 patch")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 加油规划不直接修改对局状态")
	var wagon_fuel := FuelActions.plan_fuel_unit(context, "arm1", "wagon1")
	expect.call(wagon_fuel.ok and int(wagon_fuel.value.patch.unitUpserts.wagon1.cargo) == 1,
		"通规动作 · 运输车货载加油写入 patch")


static func _supply_network(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state.units["friend"] = {"id": "friend", "side": "axis", "hex": "A", "combat": true}
	state.units["enemy"] = {"id": "enemy", "side": "soviet", "hex": "C", "combat": true}
	var before := state.duplicate(true)
	var neighbors := {"A": ["B"], "B": ["A", "C"], "C": ["B"]}
	var context := {
		"state": state, "side": "axis", "board": {"neighbors": neighbors},
		"sources": ["A"], "controlled": ["A"], "headquarters": [], "extenders": [],
		"hasHex": func(_hex: String) -> bool: return true,
		"neighborsOf": func(hex: String) -> Array: return neighbors.get(hex, []),
		"traceCost": func(_a: String, _b: String, _mobility: String) -> Variant: return 1,
		"detrainable": func(_hex: String) -> bool: return false,
		"railCanTrace": func(_a: String, _b: String) -> bool: return false,
	}
	var network: RefCounted = SupplyNetworkActions.build(context)
	expect.call(network != null and network.eligible("A") and not network.eligible("C"),
		"通规动作 · 补给网络装配使用状态内敌战斗单位排除格")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 补给网络装配不修改对局状态")


static func _movement(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["control"] = {}
	state["stopped"] = {}
	state["rng"] = Rng.create_rng_state(12345)
	state["airBases"] = [{"side": "soviet", "hex": "B", "level": 1}]
	state.dumps["enemy_dump"] = {"side": "soviet", "location": "hex", "hex": "B", "tokens": 10}
	state.units["arm"] = {"id": "arm", "definitionId": "inf", "name": "Armor", "kind": "ground",
		"side": "axis", "hex": "A", "combat": true, "attackCapable": true, "mode": "move",
		"mobility": "wheel", "allowance": 8.0}
	state.units["truck"] = {"id": "truck", "definitionId": "tp", "name": "Truck", "kind": "transport",
		"side": "axis", "hex": "A", "combat": false, "attackCapable": false, "mode": "combat",
		"mobility": "wheel", "allowance": 8.0}
	state.units["enemy"] = {"id": "enemy", "side": "soviet", "hex": "C", "combat": true,
		"attackCapable": true}
	var before := state.duplicate(true)
	var context := _context(state)
	context["canAct"] = func(_unit: Dictionary) -> bool: return true
	context["moveBudget"] = func(unit: Dictionary) -> float: return float(unit.get("allowance", 0.0))
	context["movementSurcharge"] = func(side: String, _mobility: String, to_hex: String) -> float:
		return 1.0 if side == "axis" and to_hex == "B" else 0.0
	context["board"]["cost"] = func(_a: String, _b: String, _mobility: String) -> Variant: return 1
	context["board"]["isSource"] = func(_hex: String, _side: String) -> bool: return false
	var blocked := MovementActions.plan_move(context, "truck")
	expect.call(blocked.ok and (blocked.value.costs as Dictionary).is_empty(),
		"通规动作 · 非战斗单位不得进入敌方补给设施格")
	var planned := MovementActions.plan_move(context, "arm")
	expect.call(planned.ok, "通规动作 · 夹具单位可规划地面移动")
	if planned.ok:
		compare.call(float(planned.value.costs.get("B", -1.0)), 2.0,
			"通规动作 · 进入格费用叠加运输破坏附加")
		expect.call(not (planned.value.costs as Dictionary).has("C"),
			"通规动作 · 不得进入敌方战斗格")
		expect.call((planned.value.stops as Array).has("B"),
			"通规动作 · 轮式单位进入未抵消敌 ZOC 即停")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 地面移动规划不直接修改对局状态")
	var moved := MovementActions.plan_move_unit(context, "arm", "B")
	expect.call(moved.ok, "通规动作 · 夹具单位可生成落位补丁")
	if moved.ok:
		var patch: Dictionary = moved.value.patch
		compare.call(str(patch.unitUpserts.arm.hex), "B", "通规动作 · 移动终点写入 patch")
		compare.call(float(patch.stateSets.spent.arm), 2.0, "通规动作 · 已耗 MP 写入 patch")
		compare.call(bool(patch.stateSets.stopped.arm), true, "通规动作 · ZOC 停顿写入 patch")
		compare.call(str(patch.stateSets.control.B), "axis", "通规动作 · 进格控制权写入 patch")
		compare.call(str((patch.stateSets.airBases as Array)[0].side), "axis",
			"通规动作 · 进格占领敌空军基地写入 patch")
		compare.call((patch.dumpRemoves as Array).has("enemy_dump"), true,
			"通规动作 · 进格夺取敌补给站走 dumpRemoves")
		expect.call(patch.stateSets.has("rng"), "通规动作 · 夺取骰推进后写回随机状态")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 移动落位规划不直接修改对局状态")
	var arrived := MovementActions.plan_arrive(context, "arm", "B")
	expect.call(arrived.ok and str(arrived.value.patch.unitUpserts.arm.hex) == "B",
		"通规动作 · 单步进格只返回 patch")
	var truck_arrived := MovementActions.plan_arrive(context, "truck", "B")
	expect.call(truck_arrived.ok and not (truck_arrived.value.patch.stateSets as Dictionary).has("control"),
		"通规动作 · 非战斗单位进格不写控制权")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 单步进格规划不直接修改对局状态")


static func _supply_context(state: Dictionary, network: FakeNetwork) -> Dictionary:
	var context := _context(state)
	context["actor"] = "axis"
	context["definitions"]["hq"] = {"id": "hq", "throwRange": {"combatFace": 4, "moveFace": 4}}
	context["networkFor"] = func(_side: String) -> Variant: return network
	context["unitStats"] = func(_unit: Dictionary) -> Dictionary: return {"ar": 2}
	context["paymentSources"] = func(_unit: Dictionary, _cost: int) -> Array: return [{"id": "d1"}]
	return context


static func _supply(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["phase"] = "supply"
	state["phasing"] = "axis"
	state["turn"] = 3
	state["supplyCaches"] = {"axis": 2, "soviet": 2}
	state["supplyDecisions"] = {}
	state["forageUnits"] = {}
	state["foragedHqs"] = {}
	state["deadPile"] = []
	state["rng"] = Rng.create_rng_state(12345)
	state.units["hq1"] = {"id": "hq1", "definitionId": "hq", "name": "HQ 1", "side": "axis",
		"hex": "A", "combat": true, "steps": 1, "stepsLost": 0, "printedRe": 1.0}
	state.units["hq2"] = {"id": "hq2", "definitionId": "hq", "name": "HQ 2", "side": "axis",
		"hex": "B", "combat": true, "steps": 1, "stepsLost": 0, "printedRe": 1.0}
	state.units["inf1"] = {"id": "inf1", "definitionId": "inf", "name": "Inf", "side": "axis",
		"hex": "B", "combat": true, "steps": 2, "stepsLost": 0, "printedRe": 2.0}
	state.units["enemy"] = {"id": "enemy", "side": "soviet", "hex": "C", "combat": true}
	var network := FakeNetwork.new()
	network.traced = {"A": true, "B": false}
	network.throws = {"hq2": {"B": true}}
	var context := _supply_context(state, network)
	var before := state.duplicate(true)
	var opened := SupplyActions.plan_open(context)
	expect.call(opened.ok, "通规动作 · 补给阶段开启可生成补丁")
	if opened.ok:
		var patch: Dictionary = opened.value.patch
		compare.call(int((patch.unitUpserts.hq2 as Dictionary).hqCutSince), 3,
			"通规动作 · 首次断补 HQ 记录断补回合")
		expect.call(not (patch.unitUpserts as Dictionary).has("hq1"),
			"通规动作 · 在补给网内的 HQ 不记断补")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 补给开启规划不直接修改对局状态")
	var cut_state := state.duplicate(true)
	cut_state.units.hq2["hqCutSince"] = 3
	var cut_before := cut_state.duplicate(true)
	var cut_context := _supply_context(cut_state, network)
	var choices := SupplyActions.forage_options(cut_context)
	expect.call(choices.size() == 1 and str(choices[0].hqId) == "hq2" \
			and (choices[0].unitIds as Array).has("inf1"),
		"通规动作 · 首次断补且能投递的 HQ 可吃缓存并覆盖投递范围内部队")
	var foraged := SupplyActions.plan_forage(cut_context, "hq2")
	expect.call(foraged.ok, "通规动作 · 吃缓存可生成补丁")
	if foraged.ok:
		var sets: Dictionary = foraged.value.patch.stateSets
		compare.call(int((sets.supplyCaches as Dictionary).axis), 1, "通规动作 · 吃缓存扣执行方 1 枚")
		compare.call(bool((sets.foragedHqs as Dictionary).has("hq2")), true, "通规动作 · 吃缓存记录 HQ")
		compare.call(bool((sets.forageUnits as Dictionary).has("inf1")), true, "通规动作 · 投递范围内部队临时取得补给")
	compare.call(JSON.stringify(cut_state) == JSON.stringify(cut_before), true,
		"通规动作 · 吃缓存规划不直接修改对局状态")
	var rows := SupplyActions.groups(context)
	var cut_row: Dictionary = {}
	for row: Dictionary in rows:
		if str(row.get("hex", "")) == "B":
			cut_row = row
	expect.call(not cut_row.is_empty() and (cut_row.get("unitIds", []) as Array).has("inf1") \
			and int(cut_row.get("cost", 0)) == 2 and int(cut_row.get("steps", 0)) == 3,
		"通规动作 · 断补堆叠按 RE 折半向上取整计算供养费用")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 断补堆叠查询不修改对局状态")
	var fed := SupplyActions.plan_choose(context, "B", "d1")
	expect.call(fed.ok, "通规动作 · 支付补给站供养可生成补丁")
	if fed.ok:
		var patch: Dictionary = fed.value.patch
		compare.call(int(patch.dumpUpserts.d1.tokens), 4, "通规动作 · 供养扣 T 写入 dumpUpserts")
		compare.call(str(patch.stateSets.supplyDecisions.B), "fed", "通规动作 · 供养结果写入 supplyDecisions")
	var rolled := SupplyActions.plan_choose(context, "B", "")
	expect.call(rolled.ok, "通规动作 · 断补骰与损耗表可生成补丁")
	if rolled.ok:
		var patch: Dictionary = rolled.value.patch
		expect.call(patch.stateSets.has("rng"), "通规动作 · 断补骰推进写入随机状态")
		expect.call(patch.stateSets.has("pending") or patch.stateSets.has("supplyDecisions"),
			"通规动作 · 断补结果写入待分配或已裁定")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 断补掷骰规划不直接修改对局状态")
	var assign_state := state.duplicate(true)
	assign_state["pending"] = {"kind": "attrition", "hex": "B", "dice": [3, 4], "losses": 1,
		"units": ["inf1"]}
	var assign_context := _supply_context(assign_state, network)
	var assign_before := assign_state.duplicate(true)
	expect.call(not SupplyActions.plan_assign(assign_context, {}).ok, "通规动作 · 损耗分配总数不符须失败")
	var assigned := SupplyActions.plan_assign(assign_context, {"inf1": 1})
	expect.call(assigned.ok, "通规动作 · 断补损耗分配可生成补丁")
	if assigned.ok:
		var patch: Dictionary = assigned.value.patch
		compare.call(int(patch.unitUpserts.inf1.steps), 1, "通规动作 · 断补步损写入单位步数")
		compare.call(int(patch.unitUpserts.inf1.stepsLost), 1, "通规动作 · 断补步损累计 stepsLost")
		compare.call(str(patch.stateSets.supplyDecisions.B), "cut", "通规动作 · 分配完成标记断补已裁定")
		expect.call((patch.stateSets.pending as Dictionary).is_empty(), "通规动作 · 分配完成清空待分配")
	compare.call(JSON.stringify(assign_state) == JSON.stringify(assign_before), true,
		"通规动作 · 损耗分配规划不直接修改对局状态")
	var close_state := state.duplicate(true)
	close_state["supplyDecisions"] = {"B": "cut"}
	var close_context := _supply_context(close_state, network)
	var close_before := close_state.duplicate(true)
	var closed := SupplyActions.plan_close(close_context)
	expect.call(closed.ok, "通规动作 · 补给阶段收口可生成补丁")
	if closed.ok:
		var upserts: Dictionary = closed.value.patch.unitUpserts
		compare.call(bool(upserts.inf1.outOfSupply), true, "通规动作 · 断补单位标记 outOfSupply")
		expect.call(not (upserts as Dictionary).has("hq1") \
				or not bool((upserts.hq1 as Dictionary).get("outOfSupply", false)),
			"通规动作 · 有补给线单位不标记断补")
	compare.call(JSON.stringify(close_state) == JSON.stringify(close_before), true,
		"通规动作 · 补给收口规划不直接修改对局状态")
	var always_state := state.duplicate(true)
	always_state.units["always1"] = {"id": "always1", "definitionId": "inf", "name": "Always",
		"side": "axis", "hex": "B", "combat": true, "steps": 1, "stepsLost": 0, "printedRe": 1.0}
	always_state["supplyDecisions"] = {"B": "cut"}
	var always_net := FakeNetwork.new()
	always_net.traced = {"A": true, "B": true}
	always_net.unit_traced = {"inf1": false, "always1": false}
	var always_context := _supply_context(always_state, always_net)
	always_context["alwaysInTrace"] = func(unit: Dictionary) -> bool:
		return str(unit.get("id", "")) == "always1"
	var always_closed := SupplyActions.plan_close(always_context)
	expect.call(always_closed.ok, "通规动作 · 含恒追溯单位的堆叠可收口")
	if always_closed.ok:
		var upserts: Dictionary = always_closed.value.patch.unitUpserts
		compare.call(bool(upserts.always1.outOfSupply), false,
			"通规动作 · 混合堆中恒追溯单位收口不得标记断补")
		compare.call(bool(upserts.inf1.outOfSupply), true,
			"通规动作 · 混合堆中普通断补单位收口仍标记断补")
	var always_eat_state := state.duplicate(true)
	always_eat_state.units["always1"] = always_state.units.always1.duplicate(true)
	var always_eat_context := _supply_context(always_eat_state, always_net)
	always_eat_context["alwaysInTrace"] = always_context["alwaysInTrace"]
	var always_eaten := SupplyActions.plan_eat(always_eat_context, ["always1"], "d1")
	expect.call(not always_eaten.ok \
			and str(always_eaten.get("errorCode", "")).ends_with("supply-eat-trace"),
		"通规动作 · 恒追溯单位不得吃地图供养")


static func _supply_phase_state() -> Dictionary:
	var state := _base_state()
	state["phase"] = "supply"
	state["phasing"] = "axis"
	state["turn"] = 3
	state["supplyCaches"] = {"axis": 2, "soviet": 2}
	state["supplyDecisions"] = {}
	state["forageUnits"] = {}
	state["foragedHqs"] = {}
	state["supplyRecoveryDone"] = false
	state["supplyFedUnits"] = {}
	state["supplyFedReBySource"] = {}
	state["deadPile"] = []
	state["rng"] = Rng.create_rng_state(12345)
	return state


static func _supply_stage(expect: Callable, compare: Callable) -> void:
	## §12.10 内部储备恢复：门禁、优先全额、不足降档/耗尽与浪费。
	var state := _supply_phase_state()
	state.dumps.d1["tokens"] = 5
	state.units["hq1"] = {"id": "hq1", "definitionId": "hq", "name": "HQ 1", "side": "axis",
		"hex": "A", "combat": true, "steps": 1, "stepsLost": 0, "printedRe": 1.0}
	state.units["inf2"] = {"id": "inf2", "definitionId": "inf", "name": "Inf 2", "side": "axis",
		"hex": "A", "combat": true, "steps": 2, "stepsLost": 0, "printedRe": 3.0,
		"printedSteps": 2, "internalStocks": "exhausted"}
	state.units["inf3"] = {"id": "inf3", "definitionId": "inf", "name": "Inf 3", "side": "axis",
		"hex": "B", "combat": true, "steps": 1, "stepsLost": 0, "printedRe": 1.0,
		"printedSteps": 1, "internalStocks": "low"}
	var network := FakeNetwork.new()
	network.traced = {"A": true}
	network.throws = {"hq1": {"A": true, "B": true}}
	var context := _supply_context(state, network)
	var before := state.duplicate(true)
	var opened := SupplyActions.plan_open(context)
	expect.call(opened.ok, "通规动作 · 补给阶段开启（含恢复门禁）可生成补丁")
	if opened.ok:
		compare.call(opened.value.patch.stateSets.supplyRecoveryDone, false,
			"通规动作 · 有 Low/Exhausted 单位时开启不强标恢复已完成")
	var duties := SupplyActions.recovery_duties(context)
	expect.call(duties.size() == 2, "通规动作 · 恢复清单只列 Low/Exhausted 战斗单位")
	if duties.size() == 2:
		compare.call([str(duties[0].unitId), int(duties[0].lowCost), int(duties[0].fullCost),
			str(duties[1].unitId), int(duties[1].fullCost)],
			["inf2", 3, 6, "inf3", 2],
			"通规动作 · 多步 Exhausted 3RE 成本 6/降 Low 3、单步 Low 成本 2")
		compare.call(bool(duties[0].canDraw), true, "通规动作 · 可支付来源时 canDraw 为真")
	var blocked := SupplyActions.plan_choose(context, "B", "d1")
	expect.call(not blocked.ok and str(blocked.errorCode).ends_with("supply-recovery"),
		"通规动作 · 未结算恢复前处理断补堆叠被拒")
	var close_blocked := SupplyActions.plan_close(context)
	expect.call(not close_blocked.ok and str(close_blocked.errorCode).ends_with("supply-recovery"),
		"通规动作 · 未结算恢复前补给收口被拒")
	var eat_blocked := SupplyActions.plan_eat(context, ["inf3"], "d1")
	expect.call(not eat_blocked.ok and str(eat_blocked.errorCode).ends_with("supply-recovery"),
		"通规动作 · 未结算恢复前吃地图供养被拒")
	expect.call(SupplyActions.forage_options(context).is_empty(),
		"通规动作 · 未结算恢复前不提供吃缓存选项")
	var planned := SupplyActions.plan_recovery(context)
	expect.call(planned.ok, "通规动作 · 储备恢复可生成补丁")
	if planned.ok:
		compare.call([planned.value.spentT, planned.value.wastedT, planned.value.recoveries.size(),
			planned.value.unmet.size()], [5, 0, 2, 0],
			"通规动作 · 5T 池：先按序降 inf2 到 Low 花 3T，再全额恢复 inf3 花 2T")
		var patch: Dictionary = planned.value.patch
		compare.call(int(patch.dumpUpserts.d1.tokens), 0, "通规动作 · 恢复扣 T 落 dumpUpserts")
		compare.call(str(patch.unitUpserts.inf2.internalStocks), "low", "通规动作 · 降档写 low")
		expect.call(not (patch.unitUpserts.inf3 as Dictionary).has("internalStocks"),
			"通规动作 · 全额恢复到 ready 清除储备标记")
		compare.call(patch.stateSets.supplyRecoveryDone, true, "通规动作 · 恢复结算后标记已完成")
		compare.call(int(patch.stateSets.supplyRecovery.wastedT), 0, "通规动作 · 足额规划无浪费")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 储备恢复规划不直接修改对局状态")
	var settled := state.duplicate(true)
	settled.units.inf2["internalStocks"] = "low"
	settled.units.inf3.erase("internalStocks")
	settled["supplyRecoveryDone"] = true
	var settled_context := _supply_context(settled, network)
	var settled_duties := SupplyActions.recovery_duties(settled_context)
	expect.call(settled_duties.size() == 1 and str(settled_duties[0].unitId) == "inf2" \
			and str(settled_duties[0].level) == "low",
		"通规动作 · 降档后的 inf2 仍为 Low 待恢复、全额恢复的 inf3 退出清单")
	var again := SupplyActions.plan_recovery(settled_context)
	expect.call(not again.ok and str(again.errorCode).ends_with("supply-recovery-done"),
		"通规动作 · 已结算恢复本阶段拒绝重复结算")
	## 不足全额：耗尽现有全部 T，余下记浪费。
	var waste_state := _supply_phase_state()
	waste_state.dumps.d1["tokens"] = 3
	waste_state.units["ex"] = {"id": "ex", "definitionId": "inf", "name": "Ex", "side": "axis",
		"hex": "A", "combat": true, "steps": 1, "stepsLost": 0, "printedRe": 1.0,
		"printedSteps": 1, "internalStocks": "exhausted"}
	var waste_context := _supply_context(waste_state, FakeNetwork.new())
	var waste := SupplyActions.plan_recovery(waste_context)
	expect.call(waste.ok, "通规动作 · 不足全额时可降档恢复")
	if waste.ok:
		compare.call([waste.value.spentT, waste.value.wastedT], [2, 1],
			"通规动作 · Exhausted 单步 3T 池降 Low 花 2T、余 1T 记浪费")
		compare.call(str(waste.value.recoveries[0].to), "low", "通规动作 · Exhausted 够 Low 先降 Low")
		compare.call(int(waste.value.patch.dumpUpserts.d1.tokens), 0,
			"通规动作 · 浪费的 T 也从补给来源扣除")
		compare.call(int(waste.value.patch.stateSets.supplyRecovery.wastedT), 1,
			"通规动作 · 浪费写入 supplyRecovery.wastedT")
	## §12.6c 吃地图：逐单位供养、跨批 RE 累计向上取整、全堆已喂标记 fed。
	var eat_state := _supply_phase_state()
	eat_state["turn"] = 2
	eat_state["supplyRecoveryDone"] = true
	eat_state.dumps.d1 = {"side": "axis", "location": "hex", "hex": "B", "tokens": 6}
	eat_state.units["ua"] = {"id": "ua", "definitionId": "inf", "name": "UA", "side": "axis",
		"hex": "A", "combat": true, "steps": 1, "stepsLost": 0, "printedRe": 1.0}
	eat_state.units["u1"] = {"id": "u1", "definitionId": "inf", "name": "U1", "side": "axis",
		"hex": "B", "combat": true, "steps": 1, "stepsLost": 0, "printedRe": 1.0}
	eat_state.units["u2"] = {"id": "u2", "definitionId": "inf", "name": "U2", "side": "axis",
		"hex": "B", "combat": true, "steps": 1, "stepsLost": 0, "printedRe": 1.0}
	eat_state.units["u3"] = {"id": "u3", "definitionId": "inf", "name": "U3", "side": "axis",
		"hex": "B", "combat": true, "steps": 1, "stepsLost": 0, "printedRe": 2.0,
		"internalStocks": "low"}
	var eat_net := FakeNetwork.new()
	eat_net.traced = {"A": true}
	var eat_context := _supply_context(eat_state, eat_net)
	var eat_before := eat_state.duplicate(true)
	var rows := SupplyActions.groups(eat_context)
	var b_row: Dictionary = {}
	for row: Dictionary in rows:
		if str(row.get("hex", "")) == "B":
			b_row = row
	expect.call(not b_row.is_empty() and is_equal_approx(float(b_row.get("equivalents", 0.0)), 4.0) \
			and int(b_row.get("cost", 0)) == 2 and int(b_row.get("steps", 0)) == 3 \
			and (b_row.get("unitIds", []) as Array).size() == 3,
		"通规动作 · 断补堆叠按 4 RE 折 2T 列出 3 个待供养单位")
	if not b_row.is_empty():
		compare.call(int((b_row.payments[0] as Dictionary).get("cost", 0)), 2,
			"通规动作 · 付款来源按 feeding_cost_t 写入本批成本")
	var first_eat := SupplyActions.plan_eat(eat_context, ["u1"], "d1")
	expect.call(first_eat.ok, "通规动作 · 逐单位吃地图供养可生成补丁")
	if first_eat.ok:
		compare.call(first_eat.value.costT, 1, "通规动作 · 1 RE 首次供养付 1T")
		var patch: Dictionary = first_eat.value.patch
		compare.call(int(patch.dumpUpserts.d1.tokens), 5, "通规动作 · 吃地图扣补给源 T")
		compare.call(str(patch.stateSets.supplyFedUnits.u1), "d1", "通规动作 · 记录单位已喂来源")
		compare.call(float(patch.stateSets.supplyFedReBySource.d1), 1.0,
			"通规动作 · 累计来源已喂 RE")
		expect.call(not (patch.stateSets.supplyDecisions as Dictionary).has("B"),
			"通规动作 · 堆叠未全喂时不标记 fed")
	var traced_eat := SupplyActions.plan_eat(eat_context, ["ua"], "d1")
	expect.call(not traced_eat.ok and str(traced_eat.errorCode).ends_with("supply-eat-trace"),
		"通规动作 · 已有补给线的单位不能吃地图")
	var second_state := eat_state.duplicate(true)
	second_state.dumps.d1["tokens"] = 5
	second_state["supplyFedUnits"] = {"u1": "d1"}
	second_state["supplyFedReBySource"] = {"d1": 1.0}
	var second_context := _supply_context(second_state, eat_net)
	var second_before := second_state.duplicate(true)
	var second_eat := SupplyActions.plan_eat(second_context, ["u2", "u3"], "d1")
	expect.call(second_eat.ok, "通规动作 · 同来源组批量供养剩余单位可生成补丁")
	if second_eat.ok:
		compare.call(second_eat.value.costT, 1,
			"通规动作 · 已喂 1 RE 再喂 3 RE 只付增量 1T（合计 2T 喂 4 RE）")
		var patch: Dictionary = second_eat.value.patch
		compare.call(int(patch.dumpUpserts.d1.tokens), 4, "通规动作 · 增量扣 T 写入补给源")
		compare.call(float(patch.stateSets.supplyFedReBySource.d1), 4.0,
			"通规动作 · 跨批累计已喂 RE 为 4")
		compare.call(str(patch.stateSets.supplyDecisions.B), "fed",
			"通规动作 · 整堆均已喂时标记 fed")
		expect.call((patch.stateSets.supplyFedUnits as Dictionary).has("u1") \
				and (patch.stateSets.supplyFedUnits as Dictionary).has("u3"),
			"通规动作 · supplyFedUnits 保留既喂并追加新喂单位")
	compare.call(JSON.stringify(second_state) == JSON.stringify(second_before), true,
		"通规动作 · 吃地图供养规划不直接修改对局状态")
	var broken_state := eat_state.duplicate(true)
	broken_state.dumps.d1["tokens"] = 0
	var broken_eat := SupplyActions.plan_eat(_supply_context(broken_state, eat_net), ["u1"], "d1")
	expect.call(not broken_eat.ok and str(broken_eat.errorCode).ends_with("supply-source"),
		"通规动作 · 补给源 T 不足时吃地图失败")
	compare.call(JSON.stringify(eat_state) == JSON.stringify(eat_before), true,
		"通规动作 · 补给阶段查询/评估不修改对局状态")
	var assessed := SupplyActions.assess(eat_context)
	var by_id: Dictionary = {}
	for row: Dictionary in assessed:
		by_id[str(row.unitId)] = row
	compare.call([str(by_id.ua.status), str(by_id.ua.trace), str(by_id.u1.status),
		str(by_id.u3.status), str(by_id.u3.level), by_id.u3.sources],
		["inSupply", "true", "canEatOffTheMap", "canEatOffTheMap", "low", ["d1"]],
		"通规动作 · assess 区分有补给线/可吃地图并带储备档与可用来源")
	var cut_state := eat_state.duplicate(true)
	cut_state["supplyDecisions"] = {"B": "cut"}
	var cut_by_id: Dictionary = {}
	for row: Dictionary in SupplyActions.assess(_supply_context(cut_state, eat_net)):
		cut_by_id[str(row.unitId)] = row
	compare.call(str(cut_by_id.u1.status), "outOfSupply", "通规动作 · 断补裁定后 assess 标 outOfSupply")
	## 未结算恢复前 plan_eat 即便无待恢复也按门禁拒绝（supplyRecoveryDone=false 且无 Low 时放行）。
	var gate_state := _supply_phase_state()
	gate_state["supplyRecoveryDone"] = false
	gate_state.units["u1"] = {"id": "u1", "definitionId": "inf", "name": "U1", "side": "axis",
		"hex": "B", "combat": true, "steps": 1, "stepsLost": 0, "printedRe": 1.0}
	var gate_context := _supply_context(gate_state, eat_net)
	expect.call(SupplyActions.plan_open(gate_context).ok \
			&& bool(SupplyActions.plan_open(gate_context).value.patch.stateSets.supplyRecoveryDone),
		"通规动作 · 没有待恢复单位时开启补给阶段直接标恢复已完成")


static func _extender_stage(expect: Callable, compare: Callable) -> void:
	## 12.7d 子集和：4,3,3,2 中取 3+2 精确 5 点，跳过贪心选 4 的死路。
	var state := _base_state()
	state.units["tp4"] = _tp("tp4", 4)
	state.units["tp3"] = _tp("tp3", 3)
	state.units["tp2"] = _tp("tp2", 2)
	var grouped := ExtenderActions.plan_group(_context(state), "tp4")
	expect.call(grouped.ok, "通规动作 · 子集和可精确凑出 5 点运输点数")
	if grouped.ok:
		compare.call((grouped.value.ids as Array).size(), 2,
			"通规动作 · 组合跳过 4 点算子改取 3+2")
		expect.call((grouped.value.ids as Array).has("tp3") and (grouped.value.ids as Array).has("tp2"),
			"通规动作 · 选中的是 3 点与 2 点算子")
	var lonely := _base_state()
	lonely.units["tp4"] = _tp("tp4", 4)
	var no_group := ExtenderActions.plan_group(_context(lonely), "tp4")
	expect.call(not no_group.ok and no_group.errorCode == "action:extender-points",
		"通规动作 · 不足 5 点时组合失败")
	## 12.7d 连通性：该格须连到追溯补给来源才能组成延补队。
	var convert_state := _base_state()
	convert_state.units["tp3"] = _tp("tp3", 3)
	convert_state.units["tp2"] = _tp("tp2", 2)
	var blocked_net := FakeNetwork.new()
	blocked_net.connect_ok = {"A": false}
	var convert_before := convert_state.duplicate(true)
	var blocked_ctx := _context(convert_state)
	blocked_ctx["networkFor"] = func(_side: String) -> Variant: return blocked_net
	var denied := ExtenderActions.plan_convert(blocked_ctx, ["tp3", "tp2"])
	expect.call(not denied.ok and denied.errorCode == "action:extender-trace",
		"通规动作 · 未连到追溯补给来源的格不能组成延补队")
	compare.call(JSON.stringify(convert_state) == JSON.stringify(convert_before), true,
		"通规动作 · 连通性拒绝不修改对局状态")
	## 9.14d 崩溃：合法格、目标校验、位移翻面、无落点夺取。
	var board_hexes := {"s1.01": {}, "s1.05": {}, "s1.09": {}}
	var collapse_state := _base_state()
	collapse_state["rng"] = Rng.create_rng_state(4242)
	collapse_state.units["ext1"] = {"id": "ext1", "definitionId": "ext-truck", "name": "Extender",
		"side": "axis", "hex": "s1.01", "kind": "transport", "combat": false,
		"allowance": 20.0, "mobility": "wheel", "transportKind": "truck", "splitPoints": [3, 2]}
	var collapse_ctx := _context(collapse_state)
	collapse_ctx.board.cells = board_hexes
	collapse_ctx.board.area = {"s1.01": true, "s1.05": true, "s1.09": true}
	collapse_ctx.board.distance = func(a: String, b: String) -> int:
		return 0 if a == b else 1
	collapse_ctx["makeTransportPoint"] = func(side: String, kind: String, points: int, hex: String,
			id: String) -> Dictionary:
		return {"id": id, "definitionId": "tp", "name": "%d TP" % points,
			"kind": "transport", "side": side, "hex": hex, "transportPoints": points,
			"cargo": 0, "allowance": 40.0, "mobility": "leg" if kind == "wagon" else "wheel",
			"transportKind": kind, "combat": false, "fueled": true, "mode": "combat"}
	var trace_net := FakeNetwork.new()
	trace_net.traced = {"s1.05": true}
	collapse_ctx["networkFor"] = func(_side: String) -> Variant: return trace_net
	var collapse_before := collapse_state.duplicate(true)
	var out := ExtenderActions.collapse_outcome(collapse_ctx, collapse_state.units.ext1, "")
	compare.call([out.ok, out.legalHexes, out.target, out.captureCheckRequired, out.flip],
		[true, ["s1.05"], "s1.05", false, true],
		"通规动作 · 崩溃合法落点只保留有追溯补给的候选格")
	var bad_target := ExtenderActions.plan_collapse(collapse_ctx, "ext1", "s1.09")
	expect.call(not bad_target.ok and bad_target.errorCode == "action:extender-collapse-target",
		"通规动作 · 崩溃目标格无追溯补给时被拒")
	var split_collapse := ExtenderActions.plan_collapse(collapse_ctx, "ext1", "")
	expect.call(split_collapse.ok, "通规动作 · 有合法落点时可结算延补队崩溃")
	if split_collapse.ok:
		compare.call([split_collapse.value.hex, split_collapse.value.unitIds.size(),
			split_collapse.value.captureCheckRequired, split_collapse.value.capturedPoints],
			["s1.05", 2, false, 0], "通规动作 · 崩溃位移到 s1.05 并按 splitPoints 翻回 2 枚运输点")
		var patch: Dictionary = split_collapse.value.patch
		expect.call((patch.unitRemoves as Array).has("ext1"), "通规动作 · 崩溃移除原延补队")
		var new_ids: Array = split_collapse.value.unitIds
		if new_ids.size() == 2:
			compare.call([str(patch.unitUpserts[str(new_ids[0])].hex),
				int(patch.unitUpserts[str(new_ids[0])].transportPoints),
				str(patch.unitUpserts[str(new_ids[0])].side),
				int(patch.unitUpserts[str(new_ids[1])].transportPoints)],
				["s1.05", 3, "axis", 2], "通规动作 · 位移落点为合法格、面额保留 3+2")
		expect.call(not (patch.stateSets.spent as Dictionary).has("ext1") \
				and (patch.stateSets.spent as Dictionary).is_empty(),
			"通规动作 · 崩溃翻面零 MP 代价，清除原延补队已花 MP")
	compare.call(JSON.stringify(collapse_state) == JSON.stringify(collapse_before), true,
		"通规动作 · 崩溃位移规划不直接修改对局状态")
	## 无合法落点：原地翻面 + 9.14c 掷骰夺取。
	var capture_state := collapse_state.duplicate(true)
	var capture_ctx := _context(capture_state)
	capture_ctx.board.cells = board_hexes
	capture_ctx.board.area = {"s1.01": true, "s1.05": true, "s1.09": true}
	capture_ctx.board.distance = func(a: String, b: String) -> int: return 0 if a == b else 1
	capture_ctx["makeTransportPoint"] = collapse_ctx["makeTransportPoint"]
	var empty_net := FakeNetwork.new()
	capture_ctx["networkFor"] = func(_side: String) -> Variant: return empty_net
	var expected_draw := Rng.roll_die(Rng.create_rng_state(4242))
	expect.call(expected_draw.ok, "通规动作 · 骰具可掷 1d6")
	var expected_die := int(expected_draw.value.value)
	var expected_kind := Capture.transport_class(20.0)
	var expected_taken := Capture.transport_taken(5, expected_kind, expected_die)
	var captured := ExtenderActions.plan_collapse(capture_ctx, "ext1", "")
	expect.call(captured.ok, "通规动作 · 无合法落点可结算崩溃夺取")
	if captured.ok:
		compare.call([captured.value.hex, captured.value.captureCheckRequired,
			captured.value.capturedPoints, captured.value.legalHexes],
			["s1.01", true, expected_taken, []],
			"通规动作 · 无合法落点时原地翻面并掷 9.14c 夺取表")
		var patch: Dictionary = captured.value.patch
		compare.call(patch.stateSets.rng, expected_draw.value.rng, "通规动作 · 崩溃掷骰推进随机状态")
		compare.call(patch.stateSets.extenderCollapse, {"unitId": "ext1", "hex": "s1.01",
			"dice": expected_die, "capturedPoints": expected_taken, "capturingSide": "soviet"},
			"通规动作 · 崩溃记录骰面、夺取点与夺取方")
		var total_after := 0
		var stopped_count := 0
		var sides := {}
		for raw_id: Variant in captured.value.unitIds:
			var made: Dictionary = patch.unitUpserts[str(raw_id)]
			total_after += int(made.transportPoints)
			sides[str(made.side)] = int(sides.get(str(made.side), 0)) + int(made.transportPoints)
			if (patch.stateSets.stopped as Dictionary).has(str(raw_id)):
				stopped_count += 1
			compare.call(str(made.hex), "s1.01", "通规动作 · 原地翻面落点为原格")
		compare.call(total_after, 5, "通规动作 · 翻面后运输点合计仍为 5")
		compare.call([int(sides.get("soviet", 0)), stopped_count],
			[expected_taken, expected_taken],
			"通规动作 · 夺取点归进入方并标 stopped")
		if expected_taken < 5:
			compare.call(int(sides.get("axis", 0)), 5 - expected_taken,
				"通规动作 · 剩余运输点留原方")
	## 9.14d 进格自动崩溃：攻击单位进敌延补队格。
	var move_state := _base_state()
	move_state["rng"] = Rng.create_rng_state(4242)
	move_state["spent"] = {}
	move_state["control"] = {}
	move_state["stopped"] = {}
	move_state.units["arm"] = {"id": "arm", "definitionId": "inf", "name": "Armor", "side": "axis",
		"hex": "s1.01", "combat": true, "mode": "combat", "mobility": "leg", "steps": 3,
		"stepsLost": 0, "allowance": 6.0, "printedRe": 3.0, "attackCapable": true}
	move_state.units["ext1"] = {"id": "ext1", "definitionId": "ext-truck", "name": "Extender",
		"side": "soviet", "hex": "s1.02", "kind": "transport", "combat": false,
		"allowance": 20.0, "mobility": "wheel", "transportKind": "truck", "splitPoints": [5]}
	var map_hexes := {"s1.01": {}, "s1.02": {}, "s1.03": {}}
	var move_ctx := _context(move_state)
	move_ctx.board.cells = map_hexes
	move_ctx.board.area = {"s1.01": true, "s1.02": true, "s1.03": true}
	move_ctx.board.neighbors = {"s1.01": ["s1.02"], "s1.02": ["s1.01", "s1.03"], "s1.03": ["s1.02"]}
	move_ctx.board.distance = func(a: String, b: String) -> int: return 0 if a == b else 1
	move_ctx.board.cost = func(_a: String, _b: String, _mobility: String) -> Variant: return 1
	move_ctx.board.isSource = func(_hex: String, _side: String) -> bool: return false
	move_ctx["canAct"] = func(_unit: Dictionary) -> bool: return true
	move_ctx["moveBudget"] = func(unit: Dictionary) -> float: return float(unit.get("allowance", 0.0))
	move_ctx["makeTransportPoint"] = collapse_ctx["makeTransportPoint"]
	var soviet_net := FakeNetwork.new()
	soviet_net.traced = {"s1.03": true}
	move_ctx["networkFor"] = func(side: String) -> Variant:
		return soviet_net if side == "soviet" else FakeNetwork.new()
	var move_before := move_state.duplicate(true)
	var moved := MovementActions.plan_move_unit(move_ctx, "arm", "s1.02")
	expect.call(moved.ok, "通规动作 · 攻击单位可进入敌延补队所在的格")
	if moved.ok:
		var patch: Dictionary = moved.value.patch
		expect.call((patch.unitRemoves as Array).has("ext1"),
			"通规动作 · 进格触发 9.14d 崩溃并移除敌延补队")
		compare.call(str(patch.unitUpserts.arm.hex), "s1.02", "通规动作 · 进入方落在敌延补队格")
		compare.call(str(patch.stateSets.control["s1.02"]), "axis", "通规动作 · 进格控制权写入 patch")
		var placed: Array = []
		for raw_id: Variant in patch.unitUpserts:
			var made: Dictionary = patch.unitUpserts[raw_id]
			if str(raw_id) != "arm":
				placed.append(made)
		expect.call(placed.size() == 1 and str(placed[0].hex) == "s1.03" \
				and int(placed[0].transportPoints) == 5 and str(placed[0].side) == "soviet",
			"通规动作 · 崩溃后有合法落点时翻回运输点并位移到 s1.03")
		if placed.size() == 1:
			expect.call(not (patch.stateSets.get("stopped", {}) as Dictionary).has(str(placed[0].id)),
				"通规动作 · 位移落点不标 stopped")
	compare.call(JSON.stringify(move_state) == JSON.stringify(move_before), true,
		"通规动作 · 进格崩溃自动结算不修改原状态")
	## 9.14d 进格自动崩溃无落点：原地翻面掷骰夺取，夺取点标 stopped。
	var capture_move_state := move_state.duplicate(true)
	var capture_move_ctx := _context(capture_move_state)
	capture_move_ctx.board.cells = map_hexes
	capture_move_ctx.board.area = {"s1.01": true, "s1.02": true, "s1.03": true}
	capture_move_ctx.board.neighbors = {"s1.01": ["s1.02"], "s1.02": ["s1.01", "s1.03"], "s1.03": ["s1.02"]}
	capture_move_ctx.board.distance = func(a: String, b: String) -> int: return 0 if a == b else 1
	capture_move_ctx.board.cost = move_ctx.board.cost
	capture_move_ctx.board.isSource = move_ctx.board.isSource
	capture_move_ctx["canAct"] = move_ctx["canAct"]
	capture_move_ctx["moveBudget"] = move_ctx["moveBudget"]
	capture_move_ctx["makeTransportPoint"] = collapse_ctx["makeTransportPoint"]
	capture_move_ctx["networkFor"] = func(_side: String) -> Variant: return FakeNetwork.new()
	var capture_move_before := capture_move_state.duplicate(true)
	var capture_draw := Rng.roll_die(Rng.create_rng_state(4242))
	var capture_die := int(capture_draw.value.value)
	var capture_expected := Capture.transport_taken(5, Capture.transport_class(20.0), capture_die)
	var auto_capture := MovementActions.plan_move_unit(capture_move_ctx, "arm", "s1.02")
	expect.call(auto_capture.ok, "通规动作 · 无合法落点时进格仍可结算崩溃夺取")
	if auto_capture.ok:
		var patch: Dictionary = auto_capture.value.patch
		expect.call((patch.unitRemoves as Array).has("ext1"),
			"通规动作 · 无落点崩溃移除敌延补队")
		compare.call(patch.stateSets.get("rng", {}), capture_draw.value.rng,
			"通规动作 · 进格无落点崩溃推进随机状态（1d6）")
		expect.call(not (patch.stateSets as Dictionary).has("extenderCollapse"),
			"通规动作 · 进格自动崩溃只写 rng/stopped，不写主动崩溃记录")
		var stopped_map: Dictionary = patch.stateSets.get("stopped", {})
		var sides := {}
		var taken_ids: Array = []
		for raw_id: Variant in patch.unitUpserts:
			var made: Dictionary = patch.unitUpserts[raw_id]
			if str(raw_id) == "arm":
				continue
			sides[str(made.side)] = int(sides.get(str(made.side), 0)) + int(made.transportPoints)
			compare.call(str(made.hex), "s1.02", "通规动作 · 进格无落点崩溃运输点留在原格")
			if str(made.side) == "axis":
				taken_ids.append(str(made.id))
		compare.call(int(sides.get("axis", 0)), capture_expected,
			"通规动作 · 进格无落点崩溃夺取点归进入方")
		if capture_expected < 5:
			compare.call(int(sides.get("soviet", 0)), 5 - capture_expected,
				"通规动作 · 进格无落点崩溃剩余点留原方")
		var stopped_ok := stopped_map.size() == taken_ids.size()
		for tid: Variant in taken_ids:
			if not bool(stopped_map.get(str(tid), false)):
				stopped_ok = false
		expect.call(stopped_ok, "通规动作 · 被夺取的运输点只标这些 stopped（进入方不算停下）")
	compare.call(JSON.stringify(capture_move_state) == JSON.stringify(capture_move_before), true,
		"通规动作 · 进格无落点崩溃规划不修改原状态")


static func _air_mission(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["phase"] = "movement"
	state["phasing"] = "axis"
	state["weather"] = {"air": "clear"}
	state["airBases"] = [{"side": "axis", "hex": "A", "level": 1}]
	state.units["p1"] = {"id": "p1", "definitionId": "fighter", "name": "Fighter", "kind": "aircraft",
		"side": "axis", "hex": "A", "active": true, "steps": 2, "combat": false}
	state.units["p2"] = {"id": "p2", "definitionId": "fighter", "name": "Fighter Box", "kind": "aircraft",
		"side": "axis", "hex": "", "box": "air-axis", "active": true, "steps": 2, "combat": false}
	state.units["enemy_ground"] = {"id": "enemy_ground", "side": "soviet", "hex": "B",
		"combat": true, "attackCapable": true}
	var before := state.duplicate(true)
	var context := _context(state)
	context["actor"] = "axis"
	context["aircraftDefinitions"] = {"fighter": {"id": "fighter", "rangeHexes": 5,
		"airAbilities": {"canBarrage": true, "canInitiateAirCombat": true}}}
	context["airBoxDistance"] = func(_unit: Dictionary, _target: String) -> int: return 3
	context["board"]["distance"] = func(a: String, b: String) -> int:
		return 0 if a == b else (1 if (a == "A" and b == "B") or (a == "B" and b == "C") else 2)
	var planned := AirMissionActions.plan(context, "barrage", ["p1"], "B")
	expect.call(planned.ok, "通规动作 · 夹具飞机可规划轰炸任务")
	if planned.ok:
		compare.call(int(planned.value.aircraft.p1.distance), 1, "通规动作 · 轰炸任务航程按盘面距离计算")
		compare.call(int(planned.value.aircraft.p1.maximum), 5, "通规动作 · 轰炸任务航程上限取印刷航程")
		compare.call(str(planned.value.segment), "barrage", "通规动作 · 轰炸任务归属轰炸结算环节")
	var transfer := AirMissionActions.plan(context, "base-transfer", ["p1"], "A")
	expect.call(transfer.ok and int(transfer.value.aircraft.p1.maximum) == 10,
		"通规动作 · 转场航程上限按通规取印刷航程两倍")
	var box_plan := AirMissionActions.plan(context, "barrage", ["p2"], "B")
	expect.call(box_plan.ok and int(box_plan.value.aircraft.p2.distance) == 3,
		"通规动作 · 地图外空军盒出发航程由作品回调提供")
	var sweep := AirMissionActions.plan(context, "fighter-sweep", ["p1"], "B")
	expect.call(not sweep.ok and str(sweep.get("errorCode", "")) == "series:air-target",
		"通规动作 · 制空扫荡须以敌基地与激活敌机为对象")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 空军任务规划不直接修改对局状态")


static func _combat_plan(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["phase"] = "combat"
	state["phasing"] = "axis"
	state["attacked"] = {}
	state["pending"] = {}
	state.units["att"] = {"id": "att", "definitionId": "inf", "name": "Attacker", "side": "axis",
		"hex": "A", "combat": true, "attackCapable": true, "mode": "combat", "mobility": "leg",
		"printedRe": 4.0, "steps": 4, "stepsLost": 0, "lastAttack": "", "bracketed": false}
	state.units["def"] = {"id": "def", "definitionId": "inf", "name": "Defender", "side": "soviet",
		"hex": "B", "combat": true, "attackCapable": true, "mode": "combat", "mobility": "leg",
		"printedRe": 4.0, "steps": 4, "stepsLost": 0, "bracketed": false}
	var before := state.duplicate(true)
	var context := _context(state)
	context["actor"] = "axis"
	context["definitions"] = {"inf": {"id": "inf",
		"factors": {"combat": {"attack": 3, "defense": 4}},
		"classes": {"combatClass": "other"}}}
	context["board"]["cells"] = {"A": {"terrainsPresent": ["Clear"]}, "B": {"terrainsPresent": ["Clear"]},
		"C": {"terrainsPresent": ["Clear"]}}
	context["board"]["features"] = {"Clear": {"combatLine": "Open",
		"attack": {"other": {"kind": "multiplier", "attackerOnly": false, "mult": [1, 1]}}}}
	context["board"]["cost"] = func(_a: String, _b: String, _mobility: String) -> Variant: return 1
	context["unitStats"] = func(_unit: Dictionary) -> Dictionary: return {"canAttack": true, "ar": 2}
	context["modeState"] = func(unit: Dictionary) -> Dictionary:
		return {"face": str(unit.get("mode", "combat")), "marker": null, "released": false}
	context["paymentSources"] = func(_unit: Dictionary, _tokens: int, _purpose: String) -> Array:
		return [{"id": "d1"}]
	expect.call(CombatActions.candidate(context, "att", "B"),
		"通规动作 · 邻接可攻击单位可作为战斗候选")
	expect.call(not CombatActions.candidate(context, "att", "C"),
		"通规动作 · 非邻接目标不得宣布战斗")
	var declared := CombatActions.declare(context, ["att"], "B")
	expect.call(declared.ok, "通规动作 · 夹具可宣布地面战斗")
	if declared.ok:
		compare.call(int(declared.value.attackCost), 4, "通规动作 · 攻方战斗补给按存活 RE 计")
		compare.call(int(declared.value.defenseCost), 2, "通规动作 · 守方整堆超过 1 RE 付 2T")
		compare.call((declared.value.attackSources as Array).size(), 1, "通规动作 · 战斗补给来源取参战单位共同可用源")
	var preview := CombatActions.preview(context, ["att"], "B", true)
	expect.call(preview.ok, "通规动作 · 战斗预览可给出地形列与战力")
	if preview.ok:
		compare.call(float(preview.value.attack), 3.0, "通规动作 · 攻方战力按印刷攻击值与地形倍率")
		compare.call(float(preview.value.defense), 3.0, "通规动作 · 守方战力按印刷值与守方倍率")
		compare.call(str(preview.value.category), "Open", "通规动作 · 战斗地形列取目标格地形")
	var unpaid := CombatActions.preview(context, ["att"], "B", false)
	expect.call(unpaid.ok, "通规动作 · 守方不给补给仍可预览")
	if unpaid.ok:
		compare.call(float(unpaid.value.defense), 1.5, "通规动作 · 守方不给战斗补给防御战力 ×½")
		compare.call(float(unpaid.value.defenseSupplyFactor), 0.5, "通规动作 · 未补给守方倍率为 0.5")
	state.units.def["combatSupplyFree"] = true
	var free_preview := CombatActions.preview(context, ["att"], "B", false)
	expect.call(free_preview.ok, "通规动作 · 免战斗补给守方不给补给仍可预览")
	if free_preview.ok:
		compare.call(float(free_preview.value.defense), 3.0, "通规动作 · 免战斗补给守方不等同未补给折半")
		compare.call(bool(free_preview.value.defenseSupplied), true, "通规动作 · 守方补给成本为 0 时视为已补给")
		compare.call(float(free_preview.value.defenseSupplyFactor), 1.0, "通规动作 · 免补给守方倍率为 1.0")
	var free_terrain := CombatActions.choose_terrain(context, ["att"], "B", false, "Clear", {"A": "Clear"})
	expect.call(free_terrain.ok, "通规动作 · 免战斗补给守方可选择地形")
	if free_terrain.ok:
		compare.call(float(free_terrain.value.defense), 3.0, "通规动作 · 地形选择预览与战斗预览同口径")
		compare.call(bool(free_terrain.value.defenseSupplied), true, "通规动作 · 地形选择预览守方已补给")
		compare.call(float(free_terrain.value.defenseSupplyFactor), 1.0, "通规动作 · 地形选择预览倍率为 1.0")
	state.units.def.erase("combatSupplyFree")
	var options_decl := CombatActions.declare(context, ["att"], "B")
	if options_decl.ok:
		var defense_options: Array = options_decl.value.defenseOptions
		expect.call(defense_options.size() >= 2, "通规动作 · 守方付款方案含不付与盘上付款")
		var paid_row: Dictionary = {}
		for row: Variant in defense_options:
			if row is Dictionary and not (row as Dictionary).get("payments", []).is_empty():
				paid_row = row
		expect.call(not paid_row.is_empty(), "通规动作 · 守方付款方案给出实际扣款行")
		if not paid_row.is_empty():
			compare.call(int((paid_row.payments as Array)[0].tokens), 2, "通规动作 · 守方盘上方案扣 2T")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 地面战斗宣布与预览不直接修改对局状态")
	## 专规钩子：攻击游击队免攻方补给、战斗修正注入（共享层只消费回调，不写作品名）。
	context["attackSupplyFree"] = func(_unit: Dictionary, defenders: Array) -> bool:
		return defenders.any(func(d: Variant) -> bool: return d is Dictionary and bool((d as Dictionary).get("partisanHunt", false)))
	context["combatModifier"] = func(_setup: Dictionary) -> int: return 3
	state.units.def["partisanHunt"] = true
	var hooked := CombatActions.declare(context, ["att"], "B")
	expect.call(hooked.ok and int(hooked.value.attackCost) == 0 \
			and int((hooked.value.attackPlan as Array)[0].get("cost", -1)) == 0,
		"通规动作 · attackSupplyFree 回调将指定攻方战斗补给成本降为 0（且守方仍计费）")
	if hooked.ok:
		compare.call(int(hooked.value.defenseCost), 2, "通规动作 · attackSupplyFree 只免攻方，不影响守方补给成本")
	state.units.def.erase("partisanHunt")
	## 专规钩子：突袭资格拒绝（后方区域单位不得参与突袭），L1 不写作品名。
	var ov_state := _base_state()
	ov_state["phase"] = "movement"
	ov_state["phasing"] = "axis"
	ov_state["pending"] = {}
	ov_state["attacked"] = {}
	ov_state["phaseStartOrigins"] = {"att": "A"}
	ov_state.units["att"] = {"id": "att", "definitionId": "inf", "name": "Attacker", "side": "axis",
		"hex": "A", "combat": true, "attackCapable": true, "mode": "move", "mobility": "leg",
		"allowance": 5.0, "printedRe": 4.0, "steps": 4, "stepsLost": 0}
	ov_state.units["def"] = {"id": "def", "definitionId": "inf", "name": "Defender", "side": "soviet",
		"hex": "B", "combat": true, "attackCapable": true, "mode": "combat", "mobility": "leg",
		"printedRe": 4.0, "steps": 4, "stepsLost": 0}
	var ov_ctx := _combat_context(ov_state)
	var ov_opts := OverrunActions.options(ov_ctx, "B")
	expect.call(ov_opts.ok and ((ov_opts.value.byOrigin as Dictionary).get("A", []) as Array).size() == 1,
		"通规动作 · 无 overrunRefusal 回调时突袭候选正常给出")
	ov_ctx["overrunRefusal"] = func(unit: Dictionary, _target: String) -> bool:
		return str(unit.get("id", "")) == "att"
	var denied_opts := OverrunActions.options(ov_ctx, "B")
	expect.call(denied_opts.ok and ((denied_opts.value.byOrigin as Dictionary).get("A", []) as Array).is_empty(),
		"通规动作 · overrunRefusal 回调可过滤突袭候选")
	var denied_decl := CombatActions.declare(ov_ctx, ["att"], "B", true)
	expect.call(not denied_decl.ok, "通规动作 · overrunRefusal 回调拒绝突袭宣布")


static func _combat_terrain(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["phase"] = "combat"
	state["phasing"] = "axis"
	state["attacked"] = {}
	state["pending"] = {}
	state.units["att"] = {"id": "att", "definitionId": "inf", "name": "Attacker", "side": "axis",
		"hex": "A", "combat": true, "attackCapable": true, "mode": "combat", "mobility": "leg",
		"printedRe": 4.0, "steps": 4, "stepsLost": 0, "lastAttack": "", "bracketed": false}
	state.units["def"] = {"id": "def", "definitionId": "inf", "name": "Defender", "side": "soviet",
		"hex": "B", "combat": true, "attackCapable": true, "mode": "combat", "mobility": "leg",
		"printedRe": 4.0, "steps": 4, "stepsLost": 0, "bracketed": false}
	state["phaseStartOrigins"] = {"att": "A", "def": "B"}
	var context := _combat_context(state)
	context.board.cells["B"] = {"terrainsPresent": ["Clear", "Woods"]}
	context.board.features["Woods"] = {"combatLine": "Woods",
		"attack": {"other": {"kind": "multiplier", "attackerOnly": false, "mult": [1, 1]}}}
	var before := state.duplicate(true)
	var invalid := CombatActions.choose_terrain(context, ["att"], "B", true, "Swamp")
	expect.call(not invalid.ok and str(invalid.get("errorCode", "")) == "series:combat-terrain",
		"通规动作 · 守方地形须为防御格格内地形")
	var chosen := CombatActions.choose_terrain(context, ["att"], "B", true, "Woods", {"A": "Clear"})
	expect.call(chosen.ok, "通规动作 · 守方选定格内地形后返回战力预览")
	if chosen.ok:
		compare.call(str(chosen.value.category), "Woods", "通规动作 · 战斗列取守方选定地形")
		compare.call(str(chosen.value.terrain), "Woods", "通规动作 · 回显守方地形")
		compare.call(float(chosen.value.attack), 3.0, "通规动作 · 攻方按来向地形 Clear 计算战力")
	var river_edges := {"A|B": {"river": "minor"}}
	var river_context := _combat_context(state)
	river_context.board.edgeOf = func(a: String, b: String) -> Dictionary:
		return river_edges.get(ActionSupport.edge_key(a, b), river_edges.get("%s|%s" % [a, b], {}))
	river_context.board.features["Minor River"] = {"attack": {"other": {"kind": "multiplier",
		"attackerOnly": false, "mult": [1, 2]}}}
	var river := CombatActions.choose_terrain(river_context, ["att"], "B", true, "Clear", {"A": "minor-river"})
	expect.call(river.ok, "通规动作 · 攻方来向可选格边河岸地形")
	if river.ok:
		compare.call(float(river.value.attack), 1.5, "通规动作 · 跨小河进攻按河流倍率折减战力")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 战斗地形选择不直接修改对局状态")


static func _overrun_breakout(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["phase"] = "movement"
	state["phasing"] = "axis"
	state["actor"] = "axis"
	state["attacked"] = {}
	state["pending"] = {}
	state.units["att"] = {"id": "att", "definitionId": "inf", "name": "Attacker", "side": "axis",
		"hex": "A", "combat": true, "attackCapable": true, "mode": "combat", "mobility": "leg",
		"printedRe": 4.0, "steps": 4, "stepsLost": 0, "allowance": 4.0, "bracketed": false}
	state.units["def"] = {"id": "def", "definitionId": "inf", "name": "Defender", "side": "soviet",
		"hex": "B", "combat": true, "attackCapable": true, "mode": "combat", "mobility": "leg",
		"printedRe": 4.0, "steps": 4, "stepsLost": 0, "bracketed": false}
	state["phaseStartOrigins"] = {"att": "A", "def": "B"}
	var context := _combat_context(state)
	var before := state.duplicate(true)
	var options := OverrunActions.options(context, "B")
	expect.call(options.ok, "通规动作 · 移动阶段可查询突袭候选")
	if options.ok:
		compare.call((options.value.defenders as Array).size(), 1, "通规动作 · 突袭目标须列敌方战斗单位")
		expect.call((options.value.byOrigin as Dictionary).has("A"), "通规动作 · 突袭攻方按出发格聚合")
	var overrun_plan := OverrunActions.declare(context, ["att"], "B")
	expect.call(overrun_plan.ok, "通规动作 · 移动阶段同格可宣布突袭")
	if overrun_plan.ok:
		compare.call(overrun_plan.value.overrun, true, "通规动作 · 突袭宣布带 overrun 标记")
		compare.call(int(overrun_plan.value.overrunCost), 3, "通规动作 · 突袭每枚攻方 3 MP")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 突袭资格查询不直接修改对局状态")
	state["weather"] = {"ground": "thaw"}
	var thawed := OverrunActions.options(context, "B")
	expect.call(not thawed.ok and str(thawed.errorCode) == "series:overrun-weather",
		"通规动作 · 解冻天气拒绝突袭候选")
	var thawed_declare := OverrunActions.declare(context, ["att"], "B")
	expect.call(not thawed_declare.ok and str(thawed_declare.errorCode) == "series:combat-overrun-weather",
		"通规动作 · 解冻天气拒绝宣布突袭")
	state.erase("weather")
	state.units["att"]["mobility"] = "wheel"
	state.units["att"]["fueled"] = false
	var unfueled := OverrunActions.options(context, "B")
	expect.call(unfueled.ok and not (unfueled.value.byOrigin as Dictionary).has("A"),
		"通规动作 · 未加油机械化单位不可突袭")
	state.units["att"]["fueled"] = true
	state.units["att"]["mobility"] = "leg"
	state.units["att"].erase("fueled")
	state["phaseStartOrigins"]["att"] = "C"
	var wrong_start := OverrunActions.options(context, "B")
	expect.call(wrong_start.ok and not (wrong_start.value.byOrigin as Dictionary).has("A"),
		"通规动作 · 阶段起始不在当前出发格不可突袭")
	var wrong_declare := OverrunActions.declare(context, ["att"], "B")
	expect.call(not wrong_declare.ok and str(wrong_declare.errorCode) == "series:combat-overrun-stack",
		"通规动作 · 宣布突袭须验证阶段起始堆")
	state["phaseStartOrigins"]["att"] = "A"
	state.units["att2"] = state.units["att"].duplicate(true)
	state.units["att2"]["id"] = "att2"
	state["phaseStartOrigins"]["att2"] = "C"
	var split_stack := OverrunActions.options(context, "B")
	var stack_rows: Array = (split_stack.value.byOrigin as Dictionary).get("A", [])
	expect.call(split_stack.ok and stack_rows.size() == 1, "通规动作 · 突袭候选只保留阶段起始同堆单位")
	var stack_declare := CombatActions.declare(context, ["att", "att2"], "B", true)
	expect.call(not stack_declare.ok and str(stack_declare.errorCode) == "series:combat-overrun-stack",
		"通规动作 · 混合阶段起始堆拒绝宣布突袭")
	state.units.erase("att2")
	state["phaseStartOrigins"].erase("att2")
	state["phase"] = "combat"
	expect.call(not OverrunActions.options(context, "B").ok, "通规动作 · 非移动或反应阶段不得突袭")
	state["phase"] = "reaction"
	var reaction_hidden := OverrunActions.options(context, "B")
	expect.call(reaction_hidden.ok and not (reaction_hidden.value.byOrigin as Dictionary).has("A"),
		"通规动作 · 反应阶段未释放预备不列突袭候选")
	state.units["att"]["released"] = true
	var reaction_plan := OverrunActions.declare(context, ["att"], "B")
	expect.call(reaction_plan.ok, "通规动作 · 反应阶段已释放预备可突袭")
	state["phase"] = "movement"
	state.units["att"].erase("released")
	state["rng"] = Rng.create_rng_state(5)
	state["phase"] = "movement"
	var overrun_roll := OverrunActions.roll(context, ["att"], "B", "d1", "d1", "att", "def")
	expect.call(overrun_roll.ok, "通规动作 · 突袭可掷骰并写回 patch")
	if overrun_roll.ok:
		var opatch: Dictionary = overrun_roll.value.patch
		compare.call(opatch.stateSets.pending.get("overrun", false), true, "通规动作 · 突袭待结算带 overrun 标记")
		compare.call(float(opatch.stateSets.spent.get("att", 0)), 3.0, "通规动作 · 突袭扣攻方 3 MP")
	var free_overrun_context := _combat_context(state)
	free_overrun_context["attackSupplyFree"] = func(_unit: Dictionary, _defenders: Array) -> bool: return true
	var free_overrun := OverrunActions.roll(free_overrun_context, ["att"], "B", "", "d1", "att", "def")
	expect.call(free_overrun.ok, "通规动作 · 攻方免补给的突袭默认空补给源可掷骰 %s" % free_overrun.get("errorMessage", ""))
	if free_overrun.ok:
		var free_overrun_dumps: Dictionary = free_overrun.value.patch.get("dumpUpserts", {})
		compare.call(int((free_overrun_dumps.get("d1", {}) as Dictionary).get("tokens", -1)), 4,
			"通规动作 · 攻方免补给突袭仅扣守方 2T")
	var ineligible := BreakoutActions.eligibility(context, "att")
	expect.call(ineligible.ok and not ineligible.value.eligible,
		"通规动作 · 有追溯补给的部对不可突围")
	state.units["att"]["hasTraceSupply"] = false
	state.units["att"]["isCombatUnit"] = true
	state.units["att"]["baseMA"] = 4
	state.units["att"]["firstTurnOutOfSupply"] = true
	var eligible := BreakoutActions.eligibility(context, "att")
	expect.call(eligible.ok and eligible.value.eligible, "通规动作 · 断补首回合战斗单位可突围")
	compare.call(int(eligible.value.drm), 1, "通规动作 · 断补首回合突围 DRM +1")
	state.units["att"]["side"] = "soviet"
	var wrong_side := BreakoutActions.eligibility(context, "att")
	expect.call(not wrong_side.ok and str(wrong_side.errorCode) == "series:breakout-side",
		"通规动作 · 不得用会话命令让敌方单位突围")
	state.units["att"]["side"] = "axis"
	var terrain_state := state.duplicate(true)
	terrain_state["phase"] = "movement"
	terrain_state["rng"] = Rng.create_rng_state(5)
	var terrain_context := _combat_context(terrain_state)
	terrain_context.board.cells["B"] = {"terrainsPresent": ["Clear", "Woods"]}
	terrain_context.board.features["Woods"] = {"combatLine": "Open",
		"attack": {"other": {"kind": "multiplier", "attackerOnly": false, "mult": [1, 2]}}}
	var terrain_roll := OverrunActions.roll(terrain_context, ["att"], "B", "d1", "d1", "att", "def",
		[], [], [], [], "Woods", {})
	expect.call(terrain_roll.ok, "通规动作 · 突袭掷骰可带守方地形声明 %s" % terrain_roll.get("errorMessage", ""))
	if terrain_roll.ok:
		var terrain_pending: Dictionary = terrain_roll.value.patch.stateSets.pending
		compare.call(str(terrain_pending.get("defenderTerrain", "")), "Woods",
			"通规动作 · 突袭待结算保存守方地形选择")
		compare.call(float(terrain_pending.get("defense", 0)), 1.5,
			"通规动作 · 突袭守方选定地形实际参与战力计算")


static func _combat_rules(expect: Callable, compare: Callable) -> void:
	compare.call(CombatSteps.NINE_STEPS.size(), 9, "通规动作 · §9.2 正规战斗为九步")
	compare.call(CombatSteps.nine_labels().size(), 9, "通规动作 · 九步步骤条标签等长")
	var flow := CombatSteps.flow_initial()
	compare.call(str(flow.step), "declare", "通规动作 · 九步从宣布开始")
	compare.call(str(flow.owner), "attacker", "通规动作 · 宣布步归攻方")
	var guard := 0
	while not bool(flow.get("done", false)) and guard < 12:
		if str(flow.step) != "advance":
			var wrong := CombatSteps.flow_advance(flow, "advance")
			expect.call(not bool(wrong.get("ok", true)), "通规动作 · 九步不可跳步（当前 %s）" % str(flow.step))
		var stepped := CombatSteps.flow_advance(flow, str(flow.step))
		expect.call(bool(stepped.get("ok", false)), "通规动作 · 九步可按序推进 %s" % str(flow.step))
		flow = stepped.get("value", {})
		guard += 1
	expect.call(bool(flow.get("done", false)) and int(flow.get("index", -1)) == 9, "通规动作 · 九步走完标记 done")
	compare.call(CombatSteps.nine_next("declare"), "combat-supply", "通规动作 · 宣布后进入战斗补给")
	var ladder := [
		{"distance": 1, "allSafe": true, "allHaveLanding": true},
		{"distance": 2, "allSafe": true, "allHaveLanding": true},
	]
	var splits := CombatOptionsActions.plan_splits(3, 4, ladder)
	compare.call(splits, [{"retreatHexes": 2, "lossPoints": 1}, {"retreatHexes": 1, "lossPoints": 2},
		{"retreatHexes": 0, "lossPoints": 3}], "通规动作 · 选项切分优先全员安全退得最多，再全吃损失")
	var tight := CombatOptionsActions.plan_splits(3, 2, ladder)
	compare.call(tight, [{"retreatHexes": 2, "lossPoints": 1}, {"retreatHexes": 1, "lossPoints": 2}],
		"通规动作 · 选项切分受可用军力上限约束")
	var risky := CombatOptionsActions.plan_splits(3, 1, [
		{"distance": 2, "allSafe": false, "allHaveLanding": true}])
	compare.call(risky, [{"retreatHexes": 2, "lossPoints": 1}], "通规动作 · 必死撤退排在吃损失之后")
	compare.call(CombatOptionsActions.choose_split(0, 0, ladder), {"retreatHexes": 0, "lossPoints": 0},
		"通规动作 · 零选项直接返回零切分")
	compare.call(CombatOptionsActions.choose_split(2, 0, []), {"retreatHexes": 0, "lossPoints": 2},
		"通规动作 · 无可用撤退落点时退回全吃损失")


static func _combat_context(state: Dictionary) -> Dictionary:
	var context := _context(state)
	context["actor"] = "axis"
	context["definitions"] = {"inf": {"id": "inf",
		"factors": {"combat": {"attack": 3, "defense": 4}},
		"classes": {"combatClass": "other"}}}
	context["board"]["cells"] = {"A": {"terrainsPresent": ["Clear"]}, "B": {"terrainsPresent": ["Clear"]},
		"C": {"terrainsPresent": ["Clear"]}}
	context["board"]["features"] = {"Clear": {"combatLine": "Open",
		"attack": {"other": {"kind": "multiplier", "attackerOnly": false, "mult": [1, 1]}}}}
	context["board"]["cost"] = func(_a: String, _b: String, _mobility: String) -> Variant: return 1
	context["unitStats"] = func(_unit: Dictionary) -> Dictionary: return {"canAttack": true, "ar": 2}
	context["modeState"] = func(unit: Dictionary) -> Dictionary:
		return {"face": str(unit.get("mode", "combat")), "marker": null, "released": false}
	context["paymentSources"] = func(_unit: Dictionary, _tokens: int, _purpose: String) -> Array:
		return [{"id": "d1"}]
	return context


static func _combat_roll(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["phase"] = "combat"
	state["phasing"] = "axis"
	state["attacked"] = {}
	state["pending"] = {}
	state["rng"] = Rng.create_rng_state(7)
	state.units["att"] = {"id": "att", "definitionId": "inf", "name": "Attacker", "side": "axis",
		"hex": "A", "combat": true, "attackCapable": true, "mode": "combat", "mobility": "leg",
		"printedRe": 4.0, "steps": 4, "stepsLost": 0, "lastAttack": "", "bracketed": false}
	state.units["def"] = {"id": "def", "definitionId": "inf", "name": "Defender", "side": "soviet",
		"hex": "B", "combat": true, "mode": "combat", "mobility": "leg",
		"printedRe": 4.0, "steps": 4, "stepsLost": 0, "bracketed": false}
	var before := state.duplicate(true)
	var context := _combat_context(state)
	var rng_before := JSON.stringify(state.get("rng", {}))
	var planned := CombatActions.roll(context, ["att"], "B", "d1", "d1", "att", "def")
	expect.call(planned.ok, "通规动作 · 夹具可完成地面战斗掷骰与补给付款规划")
	if planned.ok:
		var patch: Dictionary = planned.value.patch
		var sets: Dictionary = patch.get("stateSets", {})
		expect.call(sets.has("pending") and sets.has("rng"), "通规动作 · 战斗规划写回 pending 与 rng")
		if sets.has("pending"):
			compare.call(str(sets.pending.get("hex", "")), "B", "通规动作 · 战斗待结算记录目标格")
			compare.call((sets.pending.get("attackers", []) as Array).size(), 1, "通规动作 · 战斗待结算记录攻方")
		if sets.has("rng"):
			expect.call(JSON.stringify(sets.rng) != rng_before, "通规动作 · 战斗规划推进 rng 状态")
		var dumps: Dictionary = patch.get("dumpUpserts", {})
		compare.call(not dumps.is_empty(), true, "通规动作 · 战斗补给扣款写进 patch")
		if dumps.has("d1"):
			compare.call(int(dumps.d1.get("tokens", -1)), 0, "通规动作 · 攻守共用补给源合计扣除 4T+2T")
		expect.call((patch.get("logs", []) as Array).size() > 0, "通规动作 · 战斗规划带战果日志")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 掷骰与补给付款规划不直接修改对局状态")
	var hook_state := state.duplicate(true)
	var hook_context := _combat_context(hook_state)
	var hook_calls := {"free": 0, "mod": 0}
	hook_context["attackSupplyFree"] = func(_unit: Dictionary, _defenders: Array) -> bool:
		hook_calls["free"] += 1
		return true
	hook_context["combatModifier"] = func(_setup: Dictionary) -> int:
		hook_calls["mod"] += 1
		return 3
	var hooked_roll := CombatActions.roll(hook_context, ["att"], "B", "d1", "d1", "att", "def")
	expect.call(hooked_roll.ok and int(hook_calls.free) >= 1 and int(hook_calls.mod) >= 1,
		"通规动作 · 战斗掷骰调用 attackSupplyFree 与 combatModifier 专规钩子")
	if hooked_roll.ok:
		var hook_dumps: Dictionary = hooked_roll.value.patch.get("dumpUpserts", {})
		compare.call(int((hook_dumps.get("d1", {}) as Dictionary).get("tokens", -1)), 4,
			"通规动作 · 免攻方补给后仅扣守方 2T")
	var free_default := CombatActions.roll(hook_context, ["att"], "B", "", "d1", "att", "def")
	expect.call(free_default.ok, "通规动作 · 攻方免补给且未选补给源时仍可掷骰 %s" % free_default.get("errorMessage", ""))
	if free_default.ok:
		var free_dumps: Dictionary = free_default.value.patch.get("dumpUpserts", {})
		compare.call(int((free_dumps.get("d1", {}) as Dictionary).get("tokens", -1)), 4,
			"通规动作 · 攻方免补给默认空补给源仅扣守方 2T")
	var terrain_state := state.duplicate(true)
	var terrain_context := _combat_context(terrain_state)
	terrain_context.board.cells["B"] = {"terrainsPresent": ["Clear", "Woods"]}
	terrain_context.board.features["Woods"] = {"combatLine": "Open",
		"attack": {"other": {"kind": "multiplier", "attackerOnly": false, "mult": [1, 2]}}}
	var terrain_roll := CombatActions.roll(terrain_context, ["att"], "B", "d1", "d1", "att", "def",
		[], [], [], [], false, "Woods", {})
	expect.call(terrain_roll.ok, "通规动作 · 战斗掷骰可带守方地形声明 %s" % terrain_roll.get("errorMessage", ""))
	if terrain_roll.ok:
		var tpending: Dictionary = terrain_roll.value.patch.stateSets.pending
		compare.call(str(tpending.get("defenderTerrain", "")), "Woods",
			"通规动作 · 战斗待结算保存守方地形选择")
		compare.call(float(tpending.get("defense", 0)), 1.5, "通规动作 · 守方选定地形实际参与战力计算")
		compare.call(str(tpending.get("category", "")), "Open", "通规动作 · 战斗列由选定地形的战斗线决定")
	var bad_terrain := CombatActions.roll(terrain_context, ["att"], "B", "d1", "d1", "att", "def",
		[], [], [], [], false, "Swamp", {})
	expect.call(not bad_terrain.ok and str(bad_terrain.get("errorCode", "")) == "series:combat-terrain",
		"通规动作 · 非防御格地形声明被战斗掷骰拒绝")
	var unpaid_context := _combat_context(state)
	var unpaid := CombatActions.roll(unpaid_context, ["att"], "B", "d1", "", "att", "def")
	expect.call(unpaid.ok, "通规动作 · 守方选择不付补给仍可掷骰")
	if unpaid.ok:
		var unpaid_pending: Dictionary = unpaid.value.patch.stateSets.pending
		compare.call(float(unpaid_pending.get("defense", 0)), 1.5,
			"通规动作 · 守方不付补给实际防御战力 ×½")
	var stock_state := state.duplicate(true)
	stock_state.units.att["internalStocks"] = "low"
	stock_state.units.def["internalStocks"] = "low"
	var stock_context := _combat_context(stock_state)
	stock_context["paymentSources"] = func(_unit: Dictionary, _tokens: int, _purpose: String) -> Array:
		return []
	var stock_options := CombatActions.declare(stock_context, ["att"], "B")
	expect.call(stock_options.ok, "通规动作 · 无外部补给时仍可宣布战斗")
	if stock_options.ok:
		var internal_rows: Array = (stock_options.value.defenseOptions as Array).filter(
			func(row: Variant) -> bool:
				return row is Dictionary and (row as Dictionary).get("internalUnitIds", []) == ["def"])
		compare.call(internal_rows.size(), 1, "通规动作 · 守方付款方案枚举自身内部库存")
		var stock_roll := CombatActions.roll(stock_context, ["att"], "B", "", "", "att", "def",
			[], ["att"], [], ["def"])
		expect.call(stock_roll.ok, "通规动作 · 攻守均可动用自身内部库存支付战斗补给")
		if stock_roll.ok:
			var upserts: Dictionary = stock_roll.value.patch.unitUpserts
			compare.call(str((upserts.get("att", {}) as Dictionary).get("internalStocks", "")), "exhausted",
				"通规动作 · 攻方动用内部库存 low → exhausted")
			compare.call(str((upserts.get("def", {}) as Dictionary).get("internalStocks", "")), "exhausted",
				"通规动作 · 守方动用内部库存 low → exhausted")
			compare.call(stock_roll.value.patch.get("dumpUpserts", {}), {},
				"通规动作 · 全部用内部库存时不扣盘上补给")
	var override_state := state.duplicate(true)
	var override_context := _combat_context(override_state)
	override_context["combatOptionOverride"] = func(_defenders: Array, _chosen: String, _points: int) -> Variant:
		return {"losses": 2, "retreat": 0}
	var override_roll := CombatActions.roll(override_context, ["att"], "B", "d1", "d1", "att", "def")
	expect.call(override_roll.ok, "通规动作 · 守方选项覆盖回调可参与战斗掷骰")
	if override_roll.ok:
		var override_pending: Dictionary = override_roll.value.patch.stateSets.pending
		compare.call(int((override_pending.get("defender", {}) as Dictionary).get("option", -1)), 2,
			"通规动作 · 掷骰步直接消费守方强制选项（全部选项吃损）")
		compare.call(int(override_pending.get("defender", {}).get("retreat", -1)), 0,
			"通规动作 · 强制选项禁止以撤退抵消")
		compare.call(int(override_pending.get("defenderOptionForced", 0)), 2,
			"通规动作 · 强制选项读数留在待结算记录")
		var no_override := CombatActions.roll(context, ["att"], "B", "d1", "d1", "att", "def")
		expect.call(no_override.ok and not (no_override.value.patch.stateSets.pending as Dictionary).has("defenderOptionForced"),
			"通规动作 · 无覆盖回调时不注入强制选项字段")


static func _combat_resolution(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["phase"] = "combat"
	state["phasing"] = "axis"
	state["attacked"] = {}
	state["deadPile"] = []
	state["control"] = {"A": "axis", "B": "soviet", "C": ""}
	state["dumps"] = {}
	state["rng"] = Rng.create_rng_state(11)
	state["pending"] = {"attacker": {"loss": 0, "option": 0, "exploit": null},
		"defender": {"loss": 1, "option": 0}, "code": "DL1", "hex": "B",
		"attackers": ["att"], "defenders": ["def"], "attackerLead": "att",
		"defenderLead": "def", "disorganize": false, "exploit": null}
	state.units["att"] = {"id": "att", "definitionId": "inf", "name": "Attacker", "side": "axis",
		"hex": "A", "combat": true, "attackCapable": true, "mode": "combat", "mobility": "leg",
		"printedRe": 4.0, "steps": 4, "stepsLost": 0, "lastAttack": "", "bracketed": false}
	state.units["def"] = {"id": "def", "definitionId": "inf", "name": "Defender", "side": "soviet",
		"hex": "B", "combat": true, "mode": "combat", "mobility": "leg",
		"printedRe": 1.0, "steps": 1, "stepsLost": 0, "bracketed": false}
	var before := state.duplicate(true)
	var context := _combat_context(state)
	var settled := CombatActions.settle(context, 0, 0, false)
	expect.call(settled.ok, "通规动作 · 夹具可完成战果结算")
	var settled_patch: Dictionary = {}
	if settled.ok:
		settled_patch = settled.value.patch
		expect.call((settled_patch.get("unitRemoves", []) as Array).has("def"),
			"通规动作 · 被消灭守方写入 unitRemoves")
		var sets: Dictionary = settled_patch.get("stateSets", {})
		compare.call((sets.get("deadPile", []) as Array).size(), 1, "通规动作 · 阵亡单位写入 deadPile")
		compare.call((sets.get("pending", {}).get("advance", []) as Array).has("att"), true,
			"通规动作 · 守军清空后可推进")
		compare.call(str(sets.get("attacked", {}).get("combat:B", "")), "true",
			"通规动作 · 结算记录本阶段该格已攻击")
		var upserts: Dictionary = settled_patch.get("unitUpserts", {})
		if upserts.has("att"):
			compare.call(str(upserts.att.get("lastAttack", "")), "combat",
				"通规动作 · 参战攻方记录本阶段已攻击")
		expect.call((settled_patch.get("logs", []) as Array).has("应用战果 DL1"),
			"通规动作 · 结算写入战果日志")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 战果结算不直接修改对局状态")
	if not settled.ok:
		return
	var advance_state := state.duplicate(true)
	advance_state["pending"] = settled_patch.stateSets.pending
	var advance_context := _combat_context(advance_state)
	var advance_before := advance_state.duplicate(true)
	var advanced := CombatActions.advance_after_combat(advance_context, ["att"])
	expect.call(advanced.ok, "通规动作 · 战后推进规划成功")
	if advanced.ok:
		var apatch: Dictionary = advanced.value.patch
		if (apatch.get("unitUpserts", {}) as Dictionary).has("att"):
			compare.call(str(apatch.unitUpserts.att.get("hex", "")), "B",
				"通规动作 · 推进单位移到目标格")
		compare.call((apatch.get("stateSets", {}) as Dictionary).get("pending", {"x": 1}), {},
			"通规动作 · 推进后清空 pending")
	compare.call(JSON.stringify(advance_state) == JSON.stringify(advance_before), true,
		"通规动作 · 战后推进规划不直接修改对局状态")
	# 交互撤退：守方撤一格后进入待选路线，再按所选路线落盘。
	var retreat_state := state.duplicate(true)
	retreat_state["pending"] = state.pending.duplicate(true)
	retreat_state.pending.attacker = {"loss": 0, "option": 0, "exploit": null}
	retreat_state.pending.defender = {"loss": 0, "option": 1}
	retreat_state.units.def.steps = 4
	retreat_state.units.def.printedRe = 4.0
	var retreat_before := retreat_state.duplicate(true)
	var retreat_context := _combat_context(retreat_state)
	var pending_retreat := CombatActions.settle(retreat_context, 0, 0, true)
	expect.call(pending_retreat.ok, "通规动作 · 交互结算可进入撤退选路")
	var retreat_pending: Dictionary = {}
	if pending_retreat.ok:
		retreat_pending = (pending_retreat.value.patch.get("stateSets", {}) as Dictionary).get("pending", {})
		compare.call(str(retreat_pending.get("kind", "")), "retreat",
			"通规动作 · 有撤退义务时挂起撤退窗口")
		compare.call((retreat_pending.get("routes", []) as Array).has(["B", "C"]), true,
			"通规动作 · 撤退路线枚举避开战斗开始格与敌补给源")
	compare.call(JSON.stringify(retreat_state) == JSON.stringify(retreat_before), true,
		"通规动作 · 悬挂撤退窗口不直接修改对局状态")
	if str(retreat_pending.get("kind", "")) != "retreat":
		return
	var chosen_state := retreat_state.duplicate(true)
	chosen_state["pending"] = retreat_pending
	chosen_state["control"] = {"B": "axis", "C": "axis"}
	chosen_state.units.def["attackCapable"] = false
	var chosen_before := chosen_state.duplicate(true)
	var chosen_context := _combat_context(chosen_state)
	var chosen := CombatActions.choose_retreat_path(chosen_context, ["B", "C"])
	expect.call(chosen.ok, "通规动作 · 选择合法撤退路线可结算")
	if chosen.ok:
		var cpatch: Dictionary = chosen.value.patch
		if (cpatch.get("unitUpserts", {}) as Dictionary).has("def"):
			compare.call(str(cpatch.unitUpserts.def.get("hex", "")), "C",
				"通规动作 · 守方按所选路线撤到终点")
		compare.call(str((cpatch.get("stateSets", {}) as Dictionary).get("control", {}).get("C", "")), "soviet",
			"通规动作 · 无攻击力地面战斗单位撤退进入可卸车格也换控制")
		compare.call((cpatch.get("stateSets", {}) as Dictionary).get("pending", {}).get("advance", []).has("att"),
			true, "通规动作 · 撤退完成后开放攻方推进")
	compare.call(JSON.stringify(chosen_state) == JSON.stringify(chosen_before), true,
		"通规动作 · 选择撤退路线不直接修改对局状态")


static func _air_refit(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["phase"] = "aircraft-refit"
	state["phasing"] = "axis"
	state["airBases"] = [{"hex": "B", "side": "axis", "level": 2}]
	state["refittedBases"] = {}
	state["dumps"] = {"d1": {"side": "axis", "location": "hex", "hex": "B", "tokens": 3}}
	state.units["p1"] = {"id": "p1", "kind": "aircraft", "side": "axis", "hex": "B",
		"active": false, "definitionId": "air"}
	state.units["p2"] = {"id": "p2", "kind": "aircraft", "side": "axis", "hex": "B",
		"active": false, "definitionId": "air"}
	state.units["p3"] = {"id": "p3", "kind": "aircraft", "side": "axis", "hex": "B",
		"active": true, "definitionId": "air"}
	state.units["p4"] = {"id": "p4", "kind": "aircraft", "side": "axis", "hex": "",
		"active": false, "definitionId": "air"}
	var before := state.duplicate(true)
	var context := _context(state)
	context["paymentSources"] = func(_unit: Dictionary, amount: int, _purpose: String) -> Array:
		var dumps: Dictionary = state.get("dumps", {})
		if dumps.has("d1") and int(dumps.d1.get("tokens", 0)) >= amount:
			return [{"id": "d1", "tokens": int(dumps.d1.tokens)}]
		return []
	compare.call(AirRefitActions.block_reason(context, "B"), "", "通规动作 · 满足条件时基地可整备")
	compare.call(AirRefitActions.capacity(context, "B"), 4, "通规动作 · 整备容量取等级×2 与激活上限较小值")
	var strip_state: Dictionary = state.duplicate(true)
	strip_state.airBases[0] = {"hex": "B", "side": "axis", "level": 1, "airstrip": true}
	compare.call(AirRefitActions.capacity(_context(strip_state), "B"), 1,
		"通规动作 · 简易机场整备容量固定 1 架（§15.2B）")
	var strip_full: Dictionary = state.duplicate(true)
	strip_full.airBases[0] = {"hex": "B", "side": "axis", "level": 1, "airstrip": true}
	strip_full.units["p1"]["active"] = true
	strip_full.units["p2"]["active"] = true
	strip_full.units["p4"]["hex"] = "B"
	strip_full.units["p4"]["active"] = true
	compare.call(AirRefitActions.capacity(_context(strip_full), "B"), 0,
		"通规动作 · 简易机场活跃堆叠上限固定 4 架（§15.2D）")
	var planned := AirRefitActions.plan_base(context, "B", ["p2"], "d1")
	expect.call(planned.ok, "通规动作 · 基地整备规划成功")
	if planned.ok:
		var patch: Dictionary = planned.value.patch
		if (patch.get("unitUpserts", {}) as Dictionary).has("p2"):
			compare.call(bool(patch.unitUpserts.p2.get("active", false)), true, "通规动作 · 整备飞机转为激活")
		if (patch.get("dumpUpserts", {}) as Dictionary).has("d1"):
			compare.call(int(patch.dumpUpserts.d1.get("tokens", -1)), 2, "通规动作 · 基地整备扣 1T")
		compare.call(bool((patch.get("stateSets", {}) as Dictionary).get("refittedBases", {}).get("B", false)),
			true, "通规动作 · 整备记录基地本阶段已用")
		expect.call((patch.get("logs", []) as Array).has("B 整备 1 架（1T）"), "通规动作 · 整备写入日志")
	var box := AirRefitActions.plan_air_box(context, [])
	expect.call(box.ok, "通规动作 · 地图外空军盒可免费整备")
	if box.ok:
		var box_patch: Dictionary = box.value.patch
		compare.call((box_patch.get("unitUpserts", {}) as Dictionary).keys(), ["p4"],
			"通规动作 · 盒整备只选地图外非激活飞机")
		expect.call((box_patch.get("dumpUpserts", {}) as Dictionary).is_empty(),
			"通规动作 · 盒整备不扣补给")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 飞机整备规划不直接修改对局状态")


static func _standard_row_exists(rows: Variant, key: String, value: String, target := "") -> bool:
	if not (rows is Array):
		return false
	for raw: Variant in (rows as Array):
		if not (raw is Dictionary):
			continue
		var row: Dictionary = raw
		if target != "" and str(row.get("target", "")) != target:
			continue
		var field: Variant = row.get(key, null)
		if field is Array and (field as Array).has(value):
			return true
		if not (field is Array) and str(field) == value:
			return true
	return false


static func _standard_phase_options(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["phase"] = "movement"
	state["phasing"] = "axis"
	state["attacked"] = {}
	state["barraged"] = {}
	state["spent"] = {}
	state["pending"] = {}
	state["units"] = {
		"att": {"id": "att", "definitionId": "inf", "name": "Attacker", "side": "axis",
			"hex": "A", "combat": true, "attackCapable": true, "mode": "combat", "mobility": "leg",
			"printedRe": 4.0, "steps": 4, "stepsLost": 0, "allowance": 4.0, "lastAttack": "",
			"bracketed": false},
		"art": {"id": "art", "definitionId": "inf", "name": "Artillery", "side": "axis",
			"hex": "A", "combat": true, "attackCapable": false, "mode": "move", "moveMode": true,
			"mobility": "leg", "steps": 1, "stepsLost": 0, "allowance": 4.0, "bracketed": false},
		"art2": {"id": "art2", "definitionId": "inf", "name": "Artillery II", "side": "axis",
			"hex": "C", "combat": true, "attackCapable": false, "mode": "move", "moveMode": true,
			"mobility": "leg", "steps": 1, "stepsLost": 0, "allowance": 4.0, "bracketed": false},
		"res": {"id": "res", "definitionId": "inf", "name": "Reserve", "side": "axis",
			"hex": "C", "combat": true, "attackCapable": true, "mode": "combat", "reserve": true,
			"mobility": "leg", "steps": 2, "stepsLost": 0, "allowance": 4.0, "bracketed": false},
		"def": {"id": "def", "definitionId": "inf", "name": "Defender", "side": "soviet",
			"hex": "B", "combat": true, "attackCapable": true, "mode": "combat", "mobility": "leg",
			"printedRe": 2.0, "printedSteps": 2, "steps": 2, "stepsLost": 0, "formation": "A",
			"bracketed": false},
	}
	state["phaseStartOrigins"] = {"att": "A", "art": "A", "art2": "C", "res": "C", "def": "B"}
	var context := _context(state)
	context["definitions"] = {
		"inf": {"id": "inf", "factors": {"combat": {"attack": 3, "defense": 4},
			"move": {"ma": 4}}, "mobilityByFace": {"combat": "leg", "move": "leg"},
			"classes": {"combatClass": "other"}},
	}
	context["board"]["cells"] = {"A": {"terrainsPresent": ["Clear"], "terrain": "Open"},
		"B": {"terrainsPresent": ["Clear"], "terrain": "Open"},
		"C": {"terrainsPresent": ["Clear"], "terrain": "Open"}}
	context["board"]["features"] = {"Clear": {"combatLine": "Open",
		"attack": {"other": {"kind": "multiplier", "attackerOnly": false, "mult": [1, 1]}}}}
	context["board"]["cost"] = func(_a: String, _b: String, _mobility: String) -> Variant: return 1
	context["modeState"] = func(unit: Dictionary) -> Dictionary:
		var marker: Variant = null
		if bool(unit.get("disorganized", false)):
			marker = "dg"
		elif bool(unit.get("reserve", false)):
			marker = "reserve"
		elif bool(unit.get("exploit", false)):
			marker = "exploit"
		return {"face": str(unit.get("mode", "combat")), "marker": marker,
			"released": bool(unit.get("released", false))}
	context["unitStats"] = func(unit: Dictionary) -> Dictionary:
		if str(unit.get("id", "")) in ["art", "art2"]:
			return {"ar": 1, "canAttack": false, "canBarrage": true, "barrage": 4.0, "range": 2}
		if str(unit.get("id", "")) == "att":
			return {"ar": 2, "canAttack": true, "canBarrage": false, "barrage": 0.0, "range": 0}
		return {"ar": 2, "canAttack": false, "canBarrage": false, "barrage": 0.0, "range": 0}
	context["fortLevel"] = func(_hex: String) -> int: return 0
	var grid: Array = []
	for index in range(11):
		grid.append(["1", "1"])
	context["barrageTable"] = func(_id: String) -> Dictionary:
		return {"columns": ["1-3", "4+"], "cost": [0, 1], "grid": grid}
	context["barrageStackRefusal"] = func(_details: Dictionary) -> Variant: return null
	context["paymentSources"] = func(_unit: Dictionary, _tokens: int, _purpose: String) -> Array:
		return [{"id": "d1", "side": "axis", "tokens": 6}]
	var move_options := StandardPhaseActions.options(state, "axis", context)
	expect.call(move_options.has("flips") and move_options.has("overruns")
		and move_options.has("combats") and move_options.has("barrages")
		and move_options.has("reserveReleases"), "通规动作 · 标准阶段选项输出五类候选")
	expect.call(_standard_row_exists(move_options.flips, "unitId", "att"),
		"通规动作 · 移动阶段翻面候选由规划器给出")
	expect.call(_standard_row_exists(move_options.overruns, "ids", "att", "B"),
		"通规动作 · 移动阶段突袭候选由规划器给出")
	compare.call((move_options.combats as Array).size(), 0, "通规动作 · 移动阶段不出常规战斗候选")
	compare.call((move_options.barrages as Array).size(), 0, "通规动作 · 移动阶段不出炮击候选")
	compare.call((move_options.reserveReleases as Array).size(), 0, "通规动作 · 移动阶段不出预备释放候选")
	state["phase"] = "combat"
	var combat_options := StandardPhaseActions.options(state, "axis", context)
	expect.call(_standard_row_exists(combat_options.combats, "ids", "att", "B"),
		"通规动作 · 战斗阶段常规战斗候选由规划器给出")
	expect.call(_standard_row_exists(combat_options.barrages, "unitId", "art", "B"),
		"通规动作 · 战斗阶段炮击候选由规划器给出")
	var combined := false
	for raw_entry: Variant in combat_options.barrages:
		if raw_entry is Dictionary and (raw_entry.get("unitIds", []) as Array).size() == 2 \
				and (raw_entry.unitIds as Array).has("art") and (raw_entry.unitIds as Array).has("art2") \
				and str(raw_entry.get("target", "")) == "B":
			combined = true
	expect.call(combined, "通规动作 · 同目标格多门可用炮兵合并为合击候选")
	var split_context := context.duplicate()
	split_context["paymentSources"] = func(unit: Dictionary, _tokens: int, _purpose: String) -> Array:
		return [{"id": "src-%s" % str(unit.get("id", "")), "side": "axis", "tokens": 6}]
	var split_options := StandardPhaseActions.options(state, "axis", split_context)
	var split_combined := false
	for raw_entry: Variant in split_options.barrages:
		if raw_entry is Dictionary and (raw_entry.get("unitIds", []) as Array).size() == 2 \
				and (raw_entry.unitIds as Array).has("art") and (raw_entry.unitIds as Array).has("art2") \
				and str(raw_entry.get("target", "")) == "B":
			split_combined = true
	expect.call(not split_combined, "通规动作 · 各炮兵无共同补给源时不列合击候选")
	expect.call(_standard_row_exists(split_options.barrages, "unitId", "art2", "B"),
		"通规动作 · 无共同补给源时单门炮击候选仍保留")
	compare.call((combat_options.overruns as Array).size(), 0, "通规动作 · 战斗阶段不出突袭候选")
	compare.call((combat_options.flips as Array).size(), 0, "通规动作 · 战斗阶段不出翻面候选")
	state["phase"] = "exploitation"
	state.units["att"]["exploit"] = true
	var exploit_options := StandardPhaseActions.options(state, "axis", context)
	expect.call(_standard_row_exists(exploit_options.overruns, "ids", "att", "B"),
		"通规动作 · 进击阶段带进击标记单位可突袭")
	expect.call(_standard_row_exists(exploit_options.reserveReleases, "unitId", "res"),
		"通规动作 · 进击阶段预备释放候选由规划器给出")
	state.units["att"].erase("exploit")
	var no_exploit := StandardPhaseActions.options(state, "axis", context)
	compare.call((no_exploit.overruns as Array).size(), 0, "通规动作 · 进击阶段无进击标记不可突袭")
	state["pending"] = {"overrun": true}
	for phase_name: String in ["movement", "combat", "exploitation"]:
		state["phase"] = phase_name
		var gated := StandardPhaseActions.options(state, "axis", context)
		compare.call((gated.flips as Array).size() + (gated.reserveReleases as Array).size()
			+ (gated.combats as Array).size() + (gated.overruns as Array).size()
			+ (gated.barrages as Array).size(), 0,
			"通规动作 · 结算窗口未完成时不列阶段候选 %s" % phase_name)
	state["pending"] = {}
	state["phase"] = "combat"
	var deny_context := context.duplicate()
	deny_context["unitStats"] = func(_unit: Dictionary) -> Dictionary:
		return {"ar": 1, "canAttack": false, "canBarrage": false, "barrage": 4.0, "range": 2}
	context["state"] = state
	deny_context["state"] = state
	var denied := BarrageActions.preview(deny_context, ["art"], "B")
	expect.call(not denied.ok and str(denied.get("errorCode", "")) == "series:barrage-battery",
		"通规动作 · canBarrage 为假时炮击被拒")
	var options_denied := StandardPhaseActions.options(state, "axis", deny_context)
	compare.call((options_denied.barrages as Array).size(), 0, "通规动作 · 不可炮击模式不列炮击候选")


static func _barrage(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["phase"] = "combat"
	state["phasing"] = "axis"
	state["rng"] = Rng.create_rng_state(7)
	state["barraged"] = {}
	state["spent"] = {}
	state["deadPile"] = []
	state["units"] = {
		"art": {"id": "art", "side": "axis", "kind": "ground", "hex": "A",
			"combat": true, "steps": 2, "name": "Artillery"},
		"enemy": {"id": "enemy", "side": "soviet", "kind": "ground", "hex": "B",
			"combat": true, "steps": 2, "stepsLost": 0, "printedRe": 2.0,
			"formation": "A", "name": "Rifle"},
	}
	var grid: Array = []
	for index in range(11):
		grid.append(["1", "1"])
	var table := {"columns": ["1-3", "4+"], "cost": [0, 1], "grid": grid}
	var context := _context(state)
	context["unitStats"] = func(_unit: Dictionary) -> Dictionary:
		return {"range": 2, "barrage": 4.0}
	context["fortLevel"] = func(_hex: String) -> int: return 0
	context["barrageTable"] = func(_id: String) -> Dictionary: return table
	context["barrageStackRefusal"] = func(_details: Dictionary) -> Variant: return null
	context["paymentSources"] = func(_unit: Dictionary, amount: int, _purpose: String) -> Array:
		var dumps: Dictionary = state.get("dumps", {})
		if dumps.has("d1") and int(dumps.d1.get("tokens", 0)) >= amount:
			return [{"id": "d1", "side": "axis", "tokens": int(dumps.d1.tokens)}]
		return []
	var before := state.duplicate(true)
	var preview := BarrageActions.preview(context, ["art"], "B")
	expect.call(preview.ok, "通规动作 · 炮兵炮击预览成功")
	if preview.ok:
		compare.call(int(preview.value.column), 1, "通规动作 · 炮击按轰炸值取列")
		compare.call(int(preview.value.cost), 1, "通规动作 · 炮击按初始列计费")
		compare.call((preview.value.sources as Array).size(), 1, "通规动作 · 炮击列出可用补给来源")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 炮击预览不直接修改对局状态")
	var fired := BarrageActions.fire(context, ["art"], "B", "d1")
	expect.call(fired.ok, "通规动作 · 炮兵炮击执行成功")
	if fired.ok:
		var patch: Dictionary = fired.value.patch
		compare.call(str(fired.value.report.get("source", "")), "d1", "通规动作 · 炮击记录付款来源")
		if (patch.get("dumpUpserts", {}) as Dictionary).has("d1"):
			compare.call(int(patch.dumpUpserts.d1.get("tokens", -1)), 5, "通规动作 · 炮击从补给站扣费")
		if (patch.get("unitUpserts", {}) as Dictionary).has("enemy"):
			compare.call(int(patch.unitUpserts.enemy.get("steps", -1)), 1, "通规动作 · 炮击结果码损 1 步")
			compare.call(int(patch.unitUpserts.enemy.get("stepsLost", -1)), 1, "通规动作 · 炮击减步写入 stepsLost")
		compare.call(bool((patch.get("stateSets", {}) as Dictionary).get("barraged", {}).get("2:axis:combat:B", false)),
			true, "通规动作 · 炮击占据本阶段该格额度")
		compare.call(bool((patch.get("stateSets", {}) as Dictionary).get("spent", {}).get("art", false)),
			true, "通规动作 · 炮击后炮兵计入已行动")
		compare.call(JSON.stringify(state) == JSON.stringify(before), true,
			"通规动作 · 炮击执行不直接修改对局状态")
		var after_state: Dictionary = state.duplicate(true)
		ActionSupport.apply_patch_to_work(after_state, patch)
		context["state"] = after_state
	var again := BarrageActions.preview(context, ["art"], "B")
	expect.call(not again.ok and str(again.errorCode) == "series:barrage-hex",
		"通规动作 · 同阶段同一目标格仅可轰炸一次")
	var snapshot: Dictionary = (context.state as Dictionary).duplicate(true)
	var applied := BarrageActions.apply_code(context, "DG", "B", "soviet", "artillery", 0, true)
	expect.call(applied.ok, "通规动作 · 轰炸结果码可直接落盘")
	if applied.ok:
		var dg_patch: Dictionary = applied.value.patch
		if (dg_patch.get("unitUpserts", {}) as Dictionary).has("enemy"):
			compare.call(bool(dg_patch.unitUpserts.enemy.get("disorganized", false)), true,
				"通规动作 · DG 落到目标格战斗单位")
		compare.call(JSON.stringify(context.state) == JSON.stringify(snapshot), true,
			"通规动作 · 轰炸结果码规划不直接修改对局状态")


static func _barrage_common_sources(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["phase"] = "combat"
	state["phasing"] = "axis"
	state["rng"] = Rng.create_rng_state(7)
	state["barraged"] = {}
	state["spent"] = {}
	state["deadPile"] = []
	state["units"] = {
		"artA": {"id": "artA", "side": "axis", "kind": "ground", "hex": "A",
			"combat": true, "steps": 2, "name": "Artillery A"},
		"artB": {"id": "artB", "side": "axis", "kind": "ground", "hex": "C",
			"combat": true, "steps": 2, "name": "Artillery B"},
		"enemy": {"id": "enemy", "side": "soviet", "kind": "ground", "hex": "B",
			"combat": true, "steps": 2, "stepsLost": 0, "printedRe": 2.0,
			"formation": "A", "name": "Rifle"},
	}
	var grid: Array = []
	for _row in range(11):
		grid.append(["1", "1"])
	var table := {"columns": ["1-3", "4+"], "cost": [0, 1], "grid": grid}
	var context := _context(state)
	context["unitStats"] = func(_unit: Dictionary) -> Dictionary:
		return {"range": 2, "barrage": 4.0}
	context["fortLevel"] = func(_hex: String) -> int: return 0
	context["barrageTable"] = func(_id: String) -> Dictionary: return table
	context["barrageStackRefusal"] = func(_details: Dictionary) -> Variant: return null
	context["paymentSources"] = func(unit: Dictionary, _amount: int, _purpose: String) -> Array:
		if str(unit.get("id", "")) == "artA":
			return [{"id": "d1", "side": "axis", "tokens": 6}]
		if str(unit.get("id", "")) == "artB":
			return [{"id": "d2", "side": "axis", "tokens": 6}]
		return []
	var disjoint := BarrageActions.preview(context, ["artA", "artB"], "B")
	expect.call(disjoint.ok, "通规动作 · 无共同补给源时合击预览仍可计算强度")
	if disjoint.ok:
		compare.call((disjoint.value.sources as Array).size(), 0,
			"通规动作 · 合击预览的可用来源须取各炮兵交集")
	var refused := BarrageActions.fire(context, ["artA", "artB"], "B", "d1")
	expect.call(not refused.ok and str(refused.errorCode) == "series:barrage-supply",
		"通规动作 · 无共同补给源时不得用任一单门炮兵来源开火")
	context["paymentSources"] = func(unit: Dictionary, _amount: int, _purpose: String) -> Array:
		if str(unit.get("id", "")) == "artA":
			return [{"id": "d1", "side": "axis", "tokens": 6}]
		if str(unit.get("id", "")) == "artB":
			return [{"id": "d1", "side": "axis", "tokens": 6},
				{"id": "d2", "side": "axis", "tokens": 6}]
		return []
	var shared := BarrageActions.preview(context, ["artA", "artB"], "B")
	expect.call(shared.ok, "通规动作 · 存在共同补给源时合击预览成功")
	if shared.ok:
		var sources: Array = shared.value.sources
		compare.call(sources.size(), 1, "通规动作 · 合击只列出各炮兵共同可用的来源")
		compare.call(str((sources[0] as Dictionary).get("id", "")), "d1",
			"通规动作 · 合击来源取交集后的唯一来源")
	var wrong := BarrageActions.fire(context, ["artA", "artB"], "B", "d2")
	expect.call(not wrong.ok and str(wrong.errorCode) == "series:barrage-supply",
		"通规动作 · 合击不得使用仅第二门炮兵可用的来源")
	var before := state.duplicate(true)
	var fired := BarrageActions.fire(context, ["artA", "artB"], "B", "d1")
	expect.call(fired.ok, "通规动作 · 多门炮兵可共用同一补给源开火")
	if fired.ok:
		compare.call(str(fired.value.report.get("source", "")), "d1", "通规动作 · 合击记录共同来源")
		var patch: Dictionary = fired.value.patch
		var dump_upserts: Dictionary = patch.get("dumpUpserts", {}) \
			if patch.get("dumpUpserts", {}) is Dictionary else {}
		compare.call(int((dump_upserts.get("d1", {}) as Dictionary).get("tokens", -1)), 5,
			"通规动作 · 合击从共同来源扣费")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 合击执行不直接修改对局状态")


static func _barrage_advanced(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["turn"] = 2
	state["phase"] = "combat"
	state["phasing"] = "axis"
	state["rng"] = Rng.create_rng_state(21)
	state["barraged"] = {}
	state["spent"] = {}
	state["deadPile"] = []
	state["pending"] = {}
	state["supplyCaches"] = {"axis": 1, "soviet": 0}
	state["airBases"] = [{"side": "soviet", "hex": "B", "kind": "hex", "level": 3}]
	state["markers"] = []
	state["units"] = {
		"hq": {"id": "hq", "side": "axis", "kind": "hq", "hex": "A", "combat": false, "steps": 1},
		"art": {"id": "art", "side": "axis", "kind": "ground", "hex": "A", "combat": true,
			"steps": 3, "printedRe": 3, "independentRe": true, "name": "Army Art"},
		"e1": {"id": "e1", "side": "soviet", "kind": "ground", "hex": "B", "combat": true,
			"steps": 2, "stepsLost": 0, "printedRe": 2.0, "formation": "A"},
		"e2": {"id": "e2", "side": "soviet", "kind": "ground", "hex": "B", "combat": true,
			"steps": 2, "stepsLost": 0, "printedRe": 2.0, "formation": "B"},
		"plane": {"id": "plane", "side": "soviet", "kind": "aircraft", "hex": "B", "steps": 2,
			"combat": false, "active": true},
	}
	var grid: Array = []
	for _row in range(11):
		grid.append(["1", "1"])
	var table := {"id": "barrage", "columns": ["1-3", "4+"], "cost": [0, 1], "grid": grid}
	var facility_grid: Array = []
	for _row in range(6):
		facility_grid.append(["1 (6)"])
	var facility_table := {"id": "barrage-vs-facility", "columns": ["1-3"], "cost": [2],
		"grid": facility_grid}
	var context := _context(state)
	context["unitStats"] = func(unit: Dictionary) -> Dictionary:
		return {"range": 2, "barrage": 9.0, "printedRe": 3, "independentRe": unit.get("id") == "art"}
	context["fortLevel"] = func(_hex: String) -> int: return 0
	context["barrageTable"] = func(id: String) -> Dictionary:
		return facility_table if id == "barrage-vs-facility" else table
	context["barrageStackRefusal"] = func(_details: Dictionary) -> Variant: return null
	context["paymentSources"] = func(_unit: Dictionary, _amount: int, _purpose: String) -> Array: return []
	# 独立 RE 炮兵：按实射 RE 折算，不可超出可用 RE。
	var reduced := BarrageActions.preview(context, ["art"], "B", {"batteries": [{"id": "art", "firingRe": 1}]})
	expect.call(reduced.ok, "通规动作 · 独立 RE 炮兵按实射 RE 预览")
	if reduced.ok:
		compare.call(float(reduced.value.strength), 3.0, "通规动作 · 独立 RE 炮兵 9×(1/3)=3")
	var over := BarrageActions.preview(context, ["art"], "B", {"batteries": [{"id": "art", "firingRe": 4}]})
	expect.call(not over.ok, "通规动作 · 独立 RE 炮兵不可超出可用 RE")
	# 目标方分配窗口：挂起步损，改由目标方提交。
	var fired := BarrageActions.fire(context, ["art"], "B", "", {"deferLosses": true,
		"batteries": [{"id": "art", "firingRe": 1}]})
	expect.call(fired.ok, "通规动作 · 炮击可挂起目标方损失分配")
	if fired.ok:
		var report: Dictionary = fired.value.report
		compare.call(bool(report.get("awaitingAllocation", false)), true, "通规动作 · 报告等待目标方分配")
		compare.call(int(report.get("lossRequired", 0)), 1, "通规动作 · 挂起所需步损为 1")
		var pending: Dictionary = (fired.value.patch.stateSets as Dictionary).get("pending", {})
		compare.call(str(pending.get("kind", "")), "barrage-losses", "通规动作 · patch 写入 barrage-losses 窗口")
		var pending_upserts: Dictionary = fired.value.patch.unitUpserts
		compare.call(int((pending_upserts.get("e1", {}) as Dictionary).get("steps", 2)), 2,
			"通规动作 · 挂起时不直接扣步")
		var after_state: Dictionary = state.duplicate(true)
		ActionSupport.apply_patch_to_work(after_state, fired.value.patch)
		context["state"] = after_state
		var wrong_side := BarrageActions.allocate_losses(context, [{"unitId": "e2", "steps": 1}], "axis")
		expect.call(not wrong_side.ok, "通规动作 · 非目标方不能分配炮击损失")
		var bad_sum := BarrageActions.allocate_losses(context, [{"unitId": "e2", "steps": 2}], "soviet")
		expect.call(not bad_sum.ok, "通规动作 · 损失分配必须等于所需步损")
		var allocated := BarrageActions.allocate_losses(context, [{"unitId": "e2", "steps": 1}], "soviet")
		expect.call(allocated.ok, "通规动作 · 目标方按所选单位分配炮击损失")
		if allocated.ok:
			compare.call(int(allocated.value.patch.unitUpserts.e2.get("steps", -1)), 1,
				"通规动作 · 目标方选择的单位受损 1 步")
			compare.call((allocated.value.patch.unitUpserts as Dictionary).has("e1"), false,
				"通规动作 · 未被选中的单位不扣步")
			compare.call((allocated.value.patch.stateSets as Dictionary).get("pending", {}),
				{}, "通规动作 · 分配完成后清空挂起窗口")
			after_state = context.state.duplicate(true)
			ActionSupport.apply_patch_to_work(after_state, allocated.value.patch)
			after_state["barraged"] = {}
			after_state["spent"] = {}
			context["state"] = after_state
	# 设施轰炸：补给缓存支付 + 机场降级 + 设施表无移位。
	var facility := BarrageActions.fire(context, ["art"], "B", "", {
		"targetKind": "airbase", "shells": 1, "batteries": [{"id": "art", "firingRe": 1}]})
	expect.call(facility.ok, "通规动作 · 机场设施轰炸执行成功")
	if facility.ok:
		var freport: Dictionary = facility.value.report
		compare.call(int(freport.get("damage", 0)), 1, "通规动作 · 设施表解析 1 点伤害")
		compare.call(int(freport.get("baseLevelAfter", 0)), 2, "通规动作 · 机场等级降低 1 级")
		compare.call(int((freport.get("payment", {}) as Dictionary).get("shells", 0)), 1,
			"通规动作 · 轰炸可用补给缓存抵付")
		compare.call(str(freport.get("source", "")), "",
			"通规动作 · 补给缓存付清后不再从补给站扣费")
		var sets: Dictionary = facility.value.patch.stateSets
		compare.call(int((sets.get("supplyCaches", {}) as Dictionary).get("axis", -1)), 0,
			"通规动作 · 花用补给缓存扣 1 枚")
		var bases: Array = sets.get("airBases", [])
		compare.call(int(bases[0].get("level", 0)) if not bases.is_empty() else -1, 2,
			"通规动作 · patch 写入机场降级")
	var no_hq: Dictionary = context.state.duplicate(true)
	no_hq["units"].erase("hq")
	no_hq["units"]["art2"] = {"id": "art2", "side": "axis", "kind": "ground", "hex": "A",
		"combat": true, "steps": 1}
	no_hq["barraged"] = {}
	no_hq["airBases"] = [{"side": "soviet", "hex": "B", "kind": "hex", "level": 3}]
	no_hq["supplyCaches"] = {"axis": 1}
	var no_hq_ctx := context.duplicate()
	no_hq_ctx["state"] = no_hq
	no_hq_ctx["unitStats"] = func(_unit: Dictionary) -> Dictionary: return {"range": 2, "barrage": 3.0}
	var refused := BarrageActions.fire(no_hq_ctx, ["art2"], "B", "", {"targetKind": "airbase", "shells": 1})
	expect.call(not refused.ok and str(refused.errorCode) == "series:barrage-supply",
		"通规动作 · 没有友方 HQ 时不能用补给缓存抵付")
	var facility_state: Dictionary = (context.state as Dictionary).duplicate(true)
	facility_state["barraged"] = {}
	facility_state["spent"] = {}
	facility_state["markers"] = []
	facility_state["supplyCaches"] = {"axis": 10, "soviet": 0}
	facility_state["units"] = {
		"hq": {"id": "hq", "side": "axis", "kind": "hq", "hex": "A", "combat": false, "steps": 1},
		"art": {"id": "art", "side": "axis", "kind": "ground", "hex": "A", "combat": true,
			"steps": 3, "printedRe": 3, "independentRe": true, "name": "Army Art"},
	}
	var facility_ctx := context.duplicate()
	facility_ctx["state"] = facility_state
	facility_ctx["paymentSources"] = func(_unit: Dictionary, _amount: int, _purpose: String) -> Array: return []
	facility_ctx["barrageStackRefusal"] = func(_details: Dictionary) -> Variant: return null
	var facility_board: Dictionary = (context.board as Dictionary).duplicate(true)
	facility_board["neighbors"] = {"A": ["B"], "B": ["A", "C"], "C": ["B"]}
	facility_board["edgeOf"] = func(a: String, b: String) -> Dictionary:
		return {"rail": true} if ActionSupport.edge_key(a, b) == "B|C" else {}
	facility_ctx["board"] = facility_board
	var no_port_ctx := facility_ctx.duplicate()
	no_port_ctx.erase("facilityTargetError")
	var no_port := BarrageActions.fire(no_port_ctx, ["art"], "B", "", {"targetKind": "port",
		"shells": 1, "batteries": [{"id": "art", "firingRe": 1}]})
	expect.call(not no_port.ok and str(no_port.errorCode) == "series:barrage-target",
		"通规动作 · 缺少港口判定回调时拒绝港口目标")
	var port_ctx := facility_ctx.duplicate()
	port_ctx["facilityTargetError"] = func(_kind: String, _target: String, _side: String) -> Variant: return null
	var port_fire := BarrageActions.fire(port_ctx, ["art"], "B", "", {"targetKind": "port",
		"shells": 1, "batteries": [{"id": "art", "firingRe": 1}]})
	expect.call(port_fire.ok, "通规动作 · 作品注入港口判定后允许炮击港口（%s）" % port_fire.get("errorMessage", ""))
	var low_grid: Array = []
	for _row in range(11):
		low_grid.append(["1 (5)"])
	facility_ctx["barrageTable"] = func(id: String) -> Dictionary:
		if id != "barrage-vs-facility":
			return {}
		return {"id": "barrage-vs-facility", "columns": ["1-3"], "cost": [1], "grid": low_grid}
	var low_state: Dictionary = facility_state.duplicate(true)
	facility_ctx["state"] = low_state
	var low_fire := BarrageActions.fire(facility_ctx, ["art"], "B", "", {"targetKind": "trainbusting",
		"shells": 1, "batteries": [{"id": "art", "firingRe": 1}]})
	expect.call(low_fire.ok, "通规动作 · 有铁路的格可炮击运输破坏目标")
	if low_fire.ok:
		var low_markers: Array = (low_fire.value.patch.get("stateSets", {}) as Dictionary).get("markers", [])
		var placed_low := low_markers.any(func(marker: Variant) -> bool:
			return marker is Dictionary and str((marker as Dictionary).get("kind", "")) == "trainbusting")
		compare.call(placed_low, false, "通规动作 · 设施表结果无 * 时不放运输破坏标记")
	var star_grid: Array = []
	for _row in range(11):
		star_grid.append(["* (5)"])
	facility_ctx["barrageTable"] = func(id: String) -> Dictionary:
		if id != "barrage-vs-facility":
			return {}
		return {"id": "barrage-vs-facility", "columns": ["1-3"], "cost": [1], "grid": star_grid}
	facility_ctx["state"] = facility_state.duplicate(true)
	var star_fire := BarrageActions.fire(facility_ctx, ["art"], "B", "", {"targetKind": "trainbusting",
		"shells": 1, "batteries": [{"id": "art", "firingRe": 1}]})
	expect.call(star_fire.ok, "通规动作 · 设施表结果带 * 时执行运输破坏")
	if star_fire.ok:
		var star_markers: Array = (star_fire.value.patch.get("stateSets", {}) as Dictionary).get("markers", [])
		var placed_star := star_markers.any(func(marker: Variant) -> bool:
			return marker is Dictionary and str((marker as Dictionary).get("kind", "")) == "trainbusting" \
				and str((marker as Dictionary).get("hex", "")) == "B")
		expect.call(placed_star, "通规动作 · 设施表结果带 * 时放置运输破坏标记")


static func _air_mission_execute(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["phase"] = "movement"
	state["phasing"] = "axis"
	state["weather"] = {"air": "clear"}
	state["airBases"] = [{"side": "axis", "hex": "A", "level": 1}]
	state["airMissions"] = {}
	state["markers"] = []
	state["rng"] = Rng.create_rng_state(11)
	state["deadPile"] = []
	state.units["p1"] = {"id": "p1", "definitionId": "bomber", "name": "Bomber", "kind": "aircraft",
		"side": "axis", "hex": "A", "active": true, "steps": 2, "combat": false}
	state.units["p2"] = {"id": "p2", "definitionId": "bomber", "name": "Bomber 2", "kind": "aircraft",
		"side": "axis", "hex": "A", "active": true, "steps": 2, "combat": false}
	state.units["enemy_ground"] = {"id": "enemy_ground", "side": "soviet", "kind": "ground",
		"hex": "B", "combat": true, "attackCapable": true, "steps": 2, "stepsLost": 0,
		"printedRe": 2.0, "formation": "A", "name": "Rifle"}
	var edges := {ActionSupport.edge_key("B", "C"): {"rail": true}}
	var grid: Array = []
	for index in range(11):
		grid.append(["1", "1"])
	var table := {"columns": ["1-3", "4+"], "cost": [0, 1], "grid": grid}
	var context := _context(state, edges)
	context["aircraftDefinitions"] = {"bomber": {"id": "bomber", "rangeHexes": 5,
		"airAbilities": {"canBarrage": true}, "barrageStrength": 4, "barrageStrengthBack": 2}}
	context["airBoxDistance"] = func(_unit: Dictionary, _target: String) -> int: return 1
	context["fortLevel"] = func(_hex: String) -> int: return 0
	context["barrageTable"] = func(_id: String) -> Dictionary: return table
	context["paymentSources"] = func(_unit: Dictionary, amount: int, _purpose: String) -> Array:
		var dumps: Dictionary = state.get("dumps", {})
		if dumps.has("d1") and int(dumps.d1.get("tokens", 0)) >= amount:
			return [{"id": "d1", "side": "axis", "tokens": int(dumps.d1.tokens)}]
		return []
	var before := state.duplicate(true)
	var executed := AirMissionActions.execute(context, "barrage", ["p1"], "B")
	expect.call(executed.ok, "通规动作 · 空军轰炸任务执行成功")
	if executed.ok:
		var report: Dictionary = executed.value.result
		compare.call(int(report.get("strength", 0)), 4, "通规动作 · 空军轰炸强度取机型轰炸值")
		compare.call((report.get("dice", []) as Array).size(), 2, "通规动作 · 空军轰炸掷两骰")
		compare.call(int(report.get("cost", -1)), 1, "通规动作 · 空军轰炸按表列计费")
		var patch: Dictionary = executed.value.patch
		if (patch.get("dumpUpserts", {}) as Dictionary).has("d1"):
			compare.call(int(patch.dumpUpserts.d1.get("tokens", -1)), 5, "通规动作 · 空军轰炸从补给站扣费")
		if (patch.get("unitUpserts", {}) as Dictionary).has("p1"):
			compare.call(bool(patch.unitUpserts.p1.get("active", true)), false, "通规动作 · 空军任务后飞机转为未激活")
		if (patch.get("unitUpserts", {}) as Dictionary).has("enemy_ground"):
			compare.call(int(patch.unitUpserts.enemy_ground.get("steps", -1)), 1, "通规动作 · 空军轰炸结果码损 1 步")
		var missions: Dictionary = (patch.get("stateSets", {}) as Dictionary).get("airMissions", {})
		compare.call(str(missions.get("axis", {}).get("kind", "")), "barrage",
			"通规动作 · 空军任务记录到 airMissions")
		compare.call(JSON.stringify(state) == JSON.stringify(before), true,
			"通规动作 · 空军任务执行不直接修改对局状态")
		var after_state: Dictionary = state.duplicate(true)
		ActionSupport.apply_patch_to_work(after_state, patch)
		context["state"] = after_state
	var after_barrage: Dictionary = (context.state as Dictionary).duplicate(true)
	var train := AirMissionActions.execute(context, "trainbusting", ["p2"], "C")
	expect.call(train.ok, "通规动作 · 空军运输破坏任务执行成功")
	if train.ok:
		var train_patch: Dictionary = train.value.patch
		var markers: Array = (train_patch.get("stateSets", {}) as Dictionary).get("markers", [])
		var placed := false
		for marker: Variant in markers:
			if marker is Dictionary and str(marker.get("kind", "")) == "trainbusting" \
					and str(marker.get("hex", "")) == "C" and str(marker.get("side", "")) == "axis" \
					and str(marker.get("cause", "")) == "airMission":
				placed = true
		expect.call(placed, "通规动作 · 运输破坏任务放置本方运输破坏标记")
		if (train_patch.get("unitUpserts", {}) as Dictionary).has("p2"):
			compare.call(bool(train_patch.unitUpserts.p2.get("active", true)), false,
				"通规动作 · 运输破坏任务后飞机转为未激活")
		compare.call(JSON.stringify(context.state) == JSON.stringify(after_barrage), true,
			"通规动作 · 运输破坏任务执行不直接修改对局状态")
	# 14.7d 低空扫射、14.11 转场、14.6 扫场、14.9/14.10 空运与空投。
	var more: Dictionary = after_barrage.duplicate(true)
	more["units"]["p2"]["active"] = true
	more["units"]["p3"] = {"id": "p3", "definitionId": "fighter", "name": "Fighter", "kind": "aircraft",
		"side": "axis", "hex": "A", "active": true, "steps": 2, "combat": false}
	more["units"]["observer"] = {"id": "observer", "side": "axis", "kind": "ground", "hex": "C",
		"combat": true, "steps": 2, "name": "Observer"}
	more["units"]["enemy_fighter"] = {"id": "enemy_fighter", "definitionId": "enemy_fighter",
		"name": "Enemy Fighter", "kind": "aircraft", "side": "soviet", "hex": "C", "active": true,
		"steps": 2, "combat": false}
	more["airBases"] = [{"side": "axis", "hex": "A", "level": 1}, {"side": "axis", "hex": "B", "level": 1},
		{"side": "soviet", "hex": "C", "level": 1}]
	context["state"] = more
	var defs: Dictionary = context["aircraftDefinitions"]
	defs["bomber"]["aircraftType"] = "T"
	defs["bomber"]["airAbilities"]["canHipShoot"] = true
	defs["bomber"]["transportCapacity"] = 2
	defs["bomber"]["airAbilities"]["canAirDrop"] = true
	defs["fighter"] = {"id": "fighter", "name": "Fighter", "aircraftType": "F", "rangeHexes": 10,
		"airCombatRating": 3, "airCombatRatingBack": 1, "airAbilities": {"canInitiateAirCombat": true}}
	defs["enemy_fighter"] = {"id": "enemy_fighter", "aircraftType": "F", "rangeHexes": 10,
		"airCombatRating": 2, "airCombatRatingBack": 1, "airAbilities": {"canInitiateAirCombat": true}}
	var hip := AirMissionActions.execute(context, "hip-shoot", ["p2"], "B")
	expect.call(hip.ok, "通规动作 · 低空扫射（hip shoot）执行成功 %s" % hip.get("errorMessage", ""))
	if hip.ok:
		var hip_ups: Dictionary = hip.value.patch.get("unitUpserts", {})
		compare.call(bool(hip_ups.get("p2", {}).get("active", true)), false, "通规动作 · 低空扫射后飞机转未激活")
		compare.call(str(hip.value.result.get("kind", "")), "hip-shoot", "通规动作 · 低空扫射任务类型落账")
	var no_observer := more.duplicate(true)
	no_observer["units"].erase("observer")
	context["state"] = no_observer
	var no_spotter := AirMissionActions.execute(context, "hip-shoot", ["p2"], "B")
	expect.call(not no_spotter.ok and str(no_spotter.errorCode) == "series:air-spotter",
		"通规动作 · 低空扫射须有相邻友方战斗单位观察员")
	var combat_hip := more.duplicate(true)
	combat_hip["phase"] = "combat"
	context["state"] = combat_hip
	var wrong_phase := AirMissionActions.execute(context, "hip-shoot", ["p2"], "B")
	expect.call(not wrong_phase.ok and str(wrong_phase.errorCode) == "series:air-phase",
		"通规动作 · 低空扫射只在移动阶段执行")
	var reaction_state := more.duplicate(true)
	reaction_state["phase"] = "reaction"
	context["state"] = reaction_state
	defs["bomber"]["airAbilities"]["missionInReactionPhase"] = false
	var reaction_banned := AirMissionActions.execute(context, "barrage", ["p2"], "B")
	expect.call(not reaction_banned.ok and str(reaction_banned.errorCode) == "series:air-capability",
		"通规动作 · 机型能力可禁止反应阶段出击")
	defs["bomber"]["airAbilities"].erase("missionInReactionPhase")
	context["state"] = more.duplicate(true)
	var transfer := AirMissionActions.execute(context, "base-transfer", ["p2"], "B")
	expect.call(transfer.ok, "通规动作 · 轰炸机转场执行成功 %s" % transfer.get("errorMessage", ""))
	if transfer.ok:
		var tu: Dictionary = transfer.value.patch.get("unitUpserts", {})
		compare.call(str(tu.get("p2", {}).get("hex", "")), "B", "通规动作 · 转场落位目标基地")
		compare.call(bool(tu.get("p2", {}).get("active", true)), false, "通规动作 · 非战斗机转场后未激活")
	context["state"] = more.duplicate(true)
	var fighter_transfer := AirMissionActions.execute(context, "base-transfer", ["p3"], "B")
	expect.call(fighter_transfer.ok, "通规动作 · 战斗机正常航程内转场执行成功")
	if fighter_transfer.ok:
		var fu: Dictionary = fighter_transfer.value.patch.get("unitUpserts", {})
		compare.call(bool(fu.get("p3", {}).get("active", false)), true, "通规动作 · 战斗机正常航程内转场保持激活")
	context["state"] = more.duplicate(true)
	var sweep_exec := AirMissionActions.execute(context, "fighter-sweep", ["p3"], "C")
	expect.call(sweep_exec.ok, "通规动作 · 战斗机扫场执行成功 %s" % sweep_exec.get("errorMessage", ""))
	if sweep_exec.ok:
		var su: Dictionary = sweep_exec.value.patch.get("unitUpserts", {})
		compare.call(bool(su.get("p3", {}).get("active", true)), false, "通规动作 · 扫场后攻击机返场未激活")
		expect.call(sweep_exec.value.result.get("outcome", {}).has("total"), "通规动作 · 扫场写入空战结算结果")
	context["state"] = more.duplicate(true)
	var airdrop := AirMissionActions.execute(context, "air-drop", ["p2"], "C")
	expect.call(airdrop.ok, "通规动作 · 空投任务执行成功 %s" % airdrop.get("errorMessage", ""))
	if airdrop.ok:
		compare.call(bool(airdrop.value.patch.get("unitUpserts", {}).get("p2", {}).get("active", true)), false,
			"通规动作 · 空投后飞机未激活")
	context["state"] = more.duplicate(true)
	var airlift := AirMissionActions.execute(context, "transport", ["p2"], "B")
	expect.call(airlift.ok, "通规动作 · 空运任务执行成功 %s" % airlift.get("errorMessage", ""))
	if airlift.ok:
		var au: Dictionary = airlift.value.patch.get("unitUpserts", {})
		compare.call(str(au.get("p2", {}).get("hex", "")), "B", "通规动作 · 空运抵达目标基地")
		compare.call(bool(au.get("p2", {}).get("active", true)), false, "通规动作 · 空运后飞机未激活")


## §14.8a / §1.6：封锁任务走设施表 1D6；目标须由作品钩子放行；成功在目标格放本方封锁标记且不重复。
static func _air_mission_interdiction(expect: Callable, compare: Callable) -> void:
	var grid: Array = []
	for index in range(6):
		grid.append(["S (4)", "-"])
	var facility := {"columns": ["1-3", "4-8"], "grid": grid}
	var state := _base_state()
	state["phase"] = "movement"
	state["phasing"] = "axis"
	state["weather"] = {"air": "clear"}
	state["airBases"] = [{"side": "axis", "hex": "A", "level": 1}]
	state["airMissions"] = {}
	state["markers"] = []
	state["rng"] = Rng.create_rng_state(11)
	state["deadPile"] = []
	state.units["p1"] = {"id": "p1", "definitionId": "torp", "name": "Torp", "kind": "aircraft",
		"side": "axis", "hex": "A", "active": true, "steps": 2, "combat": false}
	var context := _context(state)
	context["aircraftDefinitions"] = {"torp": {"id": "torp", "aircraftType": "T", "rangeHexes": 8,
		"airAbilities": {"canBarrage": true}, "barrageStrength": 2, "barrageStrengthBack": 1}}
	context["airBoxDistance"] = func(_unit: Dictionary, _target: String) -> int: return 1
	context["barrageTable"] = func(id: String) -> Dictionary: return facility if id == "facility" else {}
	var no_hook := AirMissionActions.plan(context, "interdiction", ["p1"], "B")
	expect.call(not no_hook.ok and str(no_hook.errorCode) == "series:air-target",
		"通规动作 · 封锁目标须由作品钩子放行（无钩子被拒）")
	context["airMissionTargets"] = func(kind: String, who: String) -> Array:
		return ["B"] if kind == "interdiction" and who == "axis" else []
	context["airMissionTargetAllowed"] = func(who: String, kind: String, target: String) -> bool:
		return kind == "interdiction" and who == "axis" and target == "B"
	var planned := AirMissionActions.plan(context, "interdiction", ["p1"], "B")
	expect.call(planned.ok, "通规动作 · 封锁任务经钩子放行后可宣布 %s" % planned.get("errorMessage", ""))
	var opts := StandardPhaseActions.options(state, "axis", context)
	var listed := false
	for row: Variant in (opts.get("airMissions", []) if opts.get("airMissions", []) is Array else []):
		if row is Dictionary and str((row as Dictionary).get("kind", "")) == "interdiction" \
				and str((row as Dictionary).get("target", "")) == "B" \
				and str((row as Dictionary).get("label", "")).contains("封锁"):
			listed = true
	expect.call(listed, "通规动作 · 计划器把封锁目标列入 airMissions 选项")
	var wrong_target := AirMissionActions.plan(context, "interdiction", ["p1"], "C")
	expect.call(not wrong_target.ok and str(wrong_target.errorCode) == "series:air-target",
		"通规动作 · 不在钩子放行范围的封锁目标被拒")
	var before := state.duplicate(true)
	var executed := AirMissionActions.execute(context, "interdiction", ["p1"], "B")
	expect.call(executed.ok, "通规动作 · 封锁任务执行成功 %s" % executed.get("errorMessage", ""))
	if executed.ok:
		var outcome: Dictionary = executed.value.result.get("outcome", {})
		compare.call(str(executed.value.result.get("kind", "")), "interdiction", "通规动作 · 封锁结果记录任务类型")
		compare.call(bool(outcome.get("success", false)), true, "通规动作 · 设施表星号结果判封锁成功")
		compare.call((outcome.get("dice", []) as Array).size(), 1, "通规动作 · 封锁按设施表掷 1D6")
		compare.call(int(outcome.get("column", -1)), 0, "通规动作 · 强度 2 命中设施表 1–3 列")
		var patch: Dictionary = executed.value.patch
		var markers: Array = (patch.get("stateSets", {}) as Dictionary).get("markers", [])
		var placed := false
		for marker: Variant in markers:
			if marker is Dictionary and str((marker as Dictionary).get("kind", "")) == "interdiction" \
					and str((marker as Dictionary).get("hex", "")) == "B" \
					and str((marker as Dictionary).get("side", "")) == "axis":
				placed = true
		expect.call(placed, "通规动作 · 封锁成功在目标格放置本方封锁标记")
		if (patch.get("unitUpserts", {}) as Dictionary).has("p1"):
			compare.call(bool(patch.unitUpserts.p1.get("active", true)), false, "通规动作 · 封锁任务后飞机转为未激活")
		compare.call(JSON.stringify(state) == JSON.stringify(before), true, "通规动作 · 封锁执行不直接修改对局状态")
		var after_state: Dictionary = state.duplicate(true)
		ActionSupport.apply_patch_to_work(after_state, patch)
		after_state.units["p1"]["active"] = true
		context["state"] = after_state
		var again := AirMissionActions.execute(context, "interdiction", ["p1"], "B")
		expect.call(again.ok and str(again.value.result.get("outcome", {}).get("marker", "")) == "interdiction:B:air",
			"通规动作 · 已有封锁标记时再次封锁复用原标记")
		if again.ok:
			expect.call(not (again.value.patch.get("stateSets", {}) as Dictionary).has("markers"),
				"通规动作 · 已有同类封锁标记时不重复写入")
			var after_again: Dictionary = after_state.duplicate(true)
			ActionSupport.apply_patch_to_work(after_again, again.value.patch)
			var total := 0
			for marker: Variant in (after_again.get("markers", []) as Array):
				if marker is Dictionary and str((marker as Dictionary).get("kind", "")) == "interdiction":
					total += 1
			compare.call(total, 1, "通规动作 · 同一格同类封锁标记保持一枚")
		after_state["markers"] = []
		after_state.units["p1"]["active"] = true
		context["state"] = after_state
		context["aircraftDefinitions"] = {"torp": {"id": "torp", "aircraftType": "T", "rangeHexes": 8,
			"airAbilities": {"canBarrage": true}, "barrageStrength": 5, "barrageStrengthBack": 4}}
		var failed := AirMissionActions.execute(context, "interdiction", ["p1"], "B")
		expect.call(failed.ok and bool(failed.value.result.get("outcome", {}).get("success", true)) == false,
			"通规动作 · 设施表短横结果判封锁失败")
		if failed.ok:
			expect.call(not (failed.value.patch.get("stateSets", {}) as Dictionary).has("markers"),
				"通规动作 · 封锁失败不放置封锁标记")


static func _air_mission_flak_aftermath(expect: Callable, compare: Callable) -> void:
	# §14.2f/§14.4f：防空损失立即生效；幸存任务机继续执行，全灭时中止任务并保留防空结果。
	var grid: Array = []
	for index in range(11):
		grid.append(["1", "1"])
	var table := {"columns": ["1-3", "4+"], "cost": [0, 1], "grid": grid}
	var defs := {"bomber": {"id": "bomber", "aircraftType": "T", "rangeHexes": 5,
		"airAbilities": {"canBarrage": true}, "barrageStrength": 4, "barrageStrengthBack": 2}}
	var raw := _base_state()
	raw["phase"] = "movement"
	raw["phasing"] = "axis"
	raw["weather"] = {"air": "clear"}
	raw["rng"] = Rng.create_rng_state(33)
	raw["airMissions"] = {}
	raw["deadPile"] = []
	raw["airBases"] = [{"side": "axis", "hex": "A", "level": 1}]
	raw["units"] = {"enemy_ground": {"id": "enemy_ground", "side": "soviet", "kind": "ground",
		"hex": "B", "combat": true, "attackCapable": true, "steps": 2, "stepsLost": 0,
		"printedRe": 2.0, "formation": "A", "name": "Rifle"}}
	raw["aircraft"] = {"p1": {"id": "p1", "definitionId": "bomber", "name": "Bomber", "kind": "aircraft",
		"side": "axis", "hex": "A", "active": true, "reduced": true, "steps": 1, "combat": false}}
	var normalized: Dictionary = raw.duplicate(true)
	normalized["units"]["p1"] = (raw.aircraft["p1"] as Dictionary).duplicate(true)
	var context := _context(raw)
	context["state"] = normalized
	context["aircraftDefinitions"] = defs
	context["fortLevel"] = func(_hex: String) -> int: return 0
	context["barrageTable"] = func(_id: String) -> Dictionary: return table
	context["paymentSources"] = func(_unit: Dictionary, amount: int, _purpose: String) -> Array:
		var dumps: Dictionary = normalized.get("dumps", {})
		if dumps.has("d1") and int(dumps.d1.get("tokens", 0)) >= amount:
			return [{"id": "d1", "side": "axis", "tokens": int(dumps.d1.tokens)}]
		return []
	var first := StandardPhaseActions.apply(raw, "axis",
		{"type": "air-mission", "kind": "barrage", "aircraftIds": ["p1"], "target": "B"}, context)
	expect.call(first.ok, "通规动作 · 防空击毁唯一任务机后动作成功且任务中止 %s" % first.get("errorMessage", ""))
	compare.call(raw.aircraft.has("p1"), false, "通规动作 · 防空击毁的任务机从 aircraft 移除")
	compare.call((raw.deadPile as Array).size() == 1 \
		and str((raw.deadPile[0] as Dictionary).get("id", "")) == "p1", true,
		"通规动作 · 防空击毁的任务机进入 deadPile")
	var flak_log: Dictionary = raw.get("airFlak", {}) if raw.get("airFlak", {}) is Dictionary else {}
	var flak_row: Dictionary = flak_log.get("axis", {}) if flak_log.get("axis", {}) is Dictionary else {}
	compare.call(bool(flak_row.get("hit", false)) and str(flak_row.get("lossAircraftId", "")) == "p1", true,
		"通规动作 · 防空命中与损失机记录保留")
	compare.call(int((raw.rng as Dictionary).get("drawCount", 0)) >= 3, true,
		"通规动作 · 防空掷骰落盘")
	compare.call((raw.airMissions as Dictionary).is_empty(), true,
		"通规动作 · 全机被击毁时不登记已执行任务")
	# 双机编队：防空击毁第 2 架（减损机）后，第 1 架继续任务且轰炸强度按幸存机计算。
	var hit_seed := 0
	for seed: int in range(1, 500):
		var probe := Rng.roll_dice(Rng.create_rng_state(seed), 2)
		var faces: Array = probe.value.value.faces
		if int(faces[0]) + int(faces[1]) + 5 < 11:
			continue
		var loss := Rng.roll_dice(probe.value.rng, 1)
		if int(loss.value.value.faces[0]) >= 4:
			hit_seed = seed
			break
	expect.call(hit_seed > 0, "通规动作 · 可取得双机防空命中并损失第 2 机的确定性种子")
	var raw2 := raw.duplicate(true)
	raw2["rng"] = Rng.create_rng_state(hit_seed)
	raw2["airMissions"] = {}
	raw2["deadPile"] = []
	raw2["airFlak"] = {}
	raw2["aircraft"] = {
		"p1": {"id": "p1", "definitionId": "bomber", "name": "Bomber", "kind": "aircraft",
			"side": "axis", "hex": "A", "active": true, "steps": 2, "combat": false},
		"p2": {"id": "p2", "definitionId": "bomber", "name": "Bomber 2", "kind": "aircraft",
			"side": "axis", "hex": "A", "active": true, "reduced": true, "steps": 1, "combat": false},
	}
	var normalized2: Dictionary = raw2.duplicate(true)
	normalized2["units"]["p1"] = (raw2.aircraft["p1"] as Dictionary).duplicate(true)
	normalized2["units"]["p2"] = (raw2.aircraft["p2"] as Dictionary).duplicate(true)
	var context2 := _context(raw2)
	context2["state"] = normalized2
	context2["aircraftDefinitions"] = defs
	context2["fortLevel"] = func(_hex: String) -> int: return 0
	context2["barrageTable"] = func(_id: String) -> Dictionary: return table
	context2["paymentSources"] = func(_unit: Dictionary, amount: int, _purpose: String) -> Array:
		var dumps: Dictionary = normalized2.get("dumps", {})
		if dumps.has("d1") and int(dumps.d1.get("tokens", 0)) >= amount:
			return [{"id": "d1", "side": "axis", "tokens": int(dumps.d1.tokens)}]
		return []
	context2["flakContext"] = func(_kind: String, _planes: Array, _target: String) -> Dictionary:
		return {"inEnemyPatrolZone": true, "targetHasHQ": true, "airBaseLevel": 3, "missionHasFighter": true}
	var second := StandardPhaseActions.apply(raw2, "axis",
		{"type": "air-mission", "kind": "barrage", "aircraftIds": ["p1", "p2"], "target": "B"}, context2)
	expect.call(second.ok, "通规动作 · 编队减损机被防空击毁后幸存机继续任务 %s" % second.get("errorMessage", ""))
	compare.call(raw2.aircraft.has("p1") and not raw2.aircraft.has("p2"), true,
		"通规动作 · 仅被防空击毁的飞机从 aircraft 移除")
	compare.call(bool(raw2.aircraft.p1.get("active", true)) == false, true,
		"通规动作 · 幸存任务机执行后转未激活")
	var mission2: Dictionary = raw2.airMissions.get("axis", {}) \
		if raw2.airMissions.get("axis", {}) is Dictionary else {}
	compare.call(mission2.get("planes", []) == ["p1"], true,
		"通规动作 · 任务记录只保留幸存任务机")
	var outcome2: Dictionary = mission2.get("outcome", {}) if mission2.get("outcome", {}) is Dictionary else {}
	compare.call(int(round(float(outcome2.get("strength", 0)))) == 4, true,
		"通规动作 · 轰炸强度按防空后幸存机计算")
	# §14.4g：防空减损运输机后容量下降，超量货物按规则处理而不是把整次任务判失败。
	var raw3 := _base_state()
	raw3["phase"] = "movement"
	raw3["phasing"] = "axis"
	raw3["weather"] = {"air": "clear"}
	raw3["rng"] = Rng.create_rng_state(hit_seed)
	raw3["airMissions"] = {}
	raw3["deadPile"] = []
	raw3["airBases"] = [{"side": "axis", "hex": "B", "level": 1}]
	raw3["units"] = {}
	raw3["aircraft"] = {"t1": {"id": "t1", "definitionId": "transport", "name": "Transport",
		"kind": "aircraft", "side": "axis", "hex": "A", "active": true, "steps": 2, "combat": false}}
	var normalized3: Dictionary = raw3.duplicate(true)
	normalized3["units"]["t1"] = (raw3.aircraft["t1"] as Dictionary).duplicate(true)
	var defs3 := {"transport": {"id": "transport", "aircraftType": "Tpt", "rangeHexes": 50,
		"transportCapacity": 2, "transportCapacityBack": 1, "airAbilities": {"canAirDrop": true}}}
	var context3 := _context(raw3)
	context3["state"] = normalized3
	context3["aircraftDefinitions"] = defs3
	context3["flakContext"] = func(_kind: String, _planes: Array, _target: String) -> Dictionary:
		return {"inEnemyPatrolZone": true, "targetHasHQ": true, "airBaseLevel": 3, "missionHasFighter": false}
	var third := StandardPhaseActions.apply(raw3, "axis",
		{"type": "air-mission", "kind": "transport", "aircraftIds": ["t1"], "target": "B",
			"cargo": [{"tokens": 2}]}, context3)
	expect.call(third.ok, "通规动作 · 防空减损运输机后按 14.4g 处理货损 %s" % third.get("errorMessage", ""))
	if third.ok:
		compare.call(bool(raw3.aircraft.t1.get("reduced", false)) \
			and int(raw3.aircraft.t1.get("steps", 0)) == 1, true,
			"通规动作 · 防空步损写入运输机")
		var air_dump: Dictionary = raw3.dumps.get("air:axis:B", {}) \
			if raw3.dumps.get("air:axis:B", {}) is Dictionary else {}
		compare.call(int(air_dump.get("tokens", 0)), 1, "通规动作 · 防空后超量 1T 货物被销毁并运送剩余 1T")
		var mission3: Dictionary = raw3.airMissions.get("axis", {}) \
			if raw3.airMissions.get("axis", {}) is Dictionary else {}
		var outcome3: Dictionary = mission3.get("outcome", {}) \
			if mission3.get("outcome", {}) is Dictionary else {}
		var losses: Array = outcome3.get("cargoLosses", []) \
			if outcome3.get("cargoLosses", []) is Array else []
		compare.call(losses.size() == 1 and int((losses[0] as Dictionary).get("tokens", 0)) == 1, true,
			"通规动作 · 任务结果记录防空造成的货损")


static func _ground_move(expect: Callable, compare: Callable) -> void:
	var state := {
		"kind": "playing", "turn": 3, "cursor": {"turn": 3, "phasing": "axis", "phase": "movement"},
		"units": {"u1": {"id": "u1", "name": "Rifle", "side": "axis", "hex": "A", "combat": true,
			"attackCapable": true, "mobility": "leg", "allowance": 6.0, "location": {"kind": "hex", "hex": "A"}}},
		"control": {}, "groundMoves": [], "dumps": {}, "openingAirbases": {},
		"groundActivity": {"turn": 3, "phasing": "axis",
			"phase": "movement", "spent": {}, "airlifted": [], "zocNegated": []},
	}
	var board := {
		"neighbors": {"A": ["B"], "B": ["A", "C"], "C": ["B"]},
		"inPlay": func(hex: String) -> bool: return hex in ["A", "B", "C"],
		"settlement": func(hex: String) -> bool: return hex == "C",
		"cost": func(_state: Dictionary, _unit: Dictionary, _from: String, _to: String) -> Variant: return 1.0,
	}
	var before := state.duplicate(true)
	var planned := GroundMoveActions.plan_move(state, "axis", "u1", "C", board)
	expect.call(planned.ok, "通规动作 · ground_movement 移动规划成功")
	if planned.ok:
		compare.call(planned.value.cost, 2.0, "通规动作 · ground_movement 移动按格计费")
		var patch: Dictionary = planned.value.patch
		var moved: Dictionary = patch.unitUpserts.get("u1", {})
		compare.call(str(moved.get("hex", "")), "C", "通规动作 · 地面移动 patch 写入目的格")
		compare.call(str(moved.get("location", {}).get("hex", "")), "C", "通规动作 · 地面移动同步 location")
		var sets: Dictionary = patch.stateSets
		compare.call(float(sets.get("groundActivity", {}).get("spent", {}).get("u1", -1.0)), 2.0,
			"通规动作 · 地面活动账本记已花 MP")
		compare.call(sets.get("groundMoves", []).size(), 1, "通规动作 · 地面移动历史追加一条")
		compare.call(str(sets.get("control", {}).get("C", "")), "axis", "通规动作 · 经过居民点涂控制")
		compare.call(JSON.stringify(state) == JSON.stringify(before), true,
			"通规动作 · ground_movement 规划不直接修改对局状态")
	var blocked := GroundMoveActions.plan_move(state, "axis", "u1", "X", board)
	compare.call(blocked.ok, false, "通规动作 · 不可达目标返回失败")
	if not blocked.ok:
		compare.call(blocked.errorCode, "move:destination", "通规动作 · 不可达目标错误码")
	var hq_state := state.duplicate(true)
	hq_state.units.u1["attackCapable"] = false
	hq_state.units.u1["combat"] = true
	var hq_plan := GroundMoveActions.plan_move(hq_state, "axis", "u1", "C", board)
	compare.call(hq_plan.ok and str(hq_plan.value.patch.stateSets.get("control", {}).get("C", "")) == "axis", true,
		"通规动作 · 地面战斗单位（无攻击力 HQ/炮兵）经过居民点也换控制")


static func _consolidation_context(state: Dictionary) -> Dictionary:
	return {
		"state": state,
		"actor": "soviet",
		"definitions": {
			"inf": {"id": "inf", "isCombat": true, "vassalName": "Rifle",
				"factors": {"combat": {"attack": 4, "ar": 3, "ma": 6}, "move": {"attack": 0, "ar": 0, "ma": 8}}},
			"truck": {"id": "truck", "isCombat": false, "noncombatKind": "transport_point",
				"factors": {"combat": {"attack": 0, "ar": 0, "ma": 10}, "move": {"attack": 0, "ar": 0, "ma": 10}}},
		},
		"aircraftDefinitions": {
			"il2": {"aircraftId": "il2", "barrageStrength": 3, "barrageStrengthBack": 2,
				"airCombatRating": 2, "rangeHexes": 5, "steps": 2},
		},
	}


static func _consolidation_unit(id: String, hex: String, steps: int, printed: int, formation: String,
		extra := {}) -> Dictionary:
	var unit := {"id": id, "definitionId": "inf", "name": id, "side": "soviet", "hex": hex,
		"kind": "ground", "combat": true, "attackCapable": true, "mode": "combat", "moveMode": false,
		"formation": formation, "steps": steps, "printedSteps": printed, "stepsLost": printed - steps,
		"allowance": 6.0, "mobility": "leg", "fueled": false, "cargo": 0, "transportPoints": 0}
	unit.merge(extra, true)
	return unit


static func _consolidation(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["phase"] = "reinforcement"
	state["phasing"] = "soviet"
	state["units"] = {
		"a": _consolidation_unit("a", "H1", 3, 4, "10 Div"),
		"b": _consolidation_unit("b", "H1", 2, 4, "10 Div"),
		"c": _consolidation_unit("c", "H1", 1, 1, "10 Div"),
		"d": _consolidation_unit("d", "H2", 2, 4, "10 Div"),
		"ind": _consolidation_unit("ind", "H1", 1, 1, ""),
		"dg": _consolidation_unit("dg", "H1", 2, 4, "10 Div", {"disorganized": true}),
		"p1": {"id": "p1", "definitionId": "il2", "name": "IL-2", "kind": "aircraft", "side": "soviet",
			"hex": "H1", "box": "", "active": true, "steps": 1, "printedSteps": 2, "stepsLost": 1},
		"p2": {"id": "p2", "definitionId": "il2", "name": "IL-2", "kind": "aircraft", "side": "soviet",
			"hex": "H1", "box": "", "active": true, "steps": 1, "printedSteps": 2, "stepsLost": 1},
		"p3": {"id": "p3", "definitionId": "il2", "name": "IL-2", "kind": "aircraft", "side": "soviet",
			"hex": "H1", "box": "", "active": false, "steps": 1, "printedSteps": 2, "stepsLost": 1},
	}
	state["deadPile"] = [
		{"id": "dead-0", "definitionId": "inf", "name": "Dead X", "side": "soviet", "kind": "ground",
			"formation": "16 Div", "steps": 1, "printedSteps": 1, "stepsLost": 0},
		{"id": "dead-1", "definitionId": "inf", "name": "Dead Y", "side": "soviet", "kind": "ground",
			"formation": "20 Div", "steps": 1, "printedSteps": 1, "stepsLost": 0},
	]
	var context := _consolidation_context(state)
	var before := state.duplicate(true)

	# 13.9-1 多军力合并
	var merged := ConsolidationActions.plan(context, "a", "b")
	expect.call(merged.ok, "通规动作 · 13.9-1 同格多军力合并规划成功")
	if merged.ok:
		compare.call(int(merged.value.stepsAfter), 4, "通规动作 · 13.9-1 合并后步数取印刷上限")
		compare.call(int(merged.value.overflowLost), 1, "通规动作 · 13.9-1 溢出步数损失")
		var patch: Dictionary = merged.value.patch
		compare.call(int(patch.unitUpserts.a.steps), 4, "通规动作 · 13.9-1 保留方步数落盘")
		compare.call(int(patch.unitUpserts.a.stepsLost), 0, "通规动作 · 13.9-1 保留方 stepsLost 对齐")
		compare.call(patch.unitRemoves, ["b"], "通规动作 · 13.9-1 移除被并入单位")
	var dg := ConsolidationActions.plan(context, "a", "dg")
	compare.call(dg.ok == false and dg.errorCode == "action:consolidate-unit-is-disorganized", true,
		"通规动作 · 13.9-1 DG 单位不可合并")
	var apart := ConsolidationActions.plan(context, "a", "d")
	compare.call(apart.ok == false and apart.errorCode == "action:consolidate-different-location", true,
		"通规动作 · 13.9-1 跨格不可合并")
	var single := ConsolidationActions.plan(context, "a", "c")
	compare.call(single.ok == false and single.errorCode == "action:consolidate-not-a-multi-step-unit", true,
		"通规动作 · 13.9-1 单步单位不可参与多军力合并")

	# 13.9-2 编队互换（编队换死亡堆另一编队同等单位）
	var exchange := ConsolidationActions.plan(context, "c", "", 0)
	expect.call(exchange.ok, "通规动作 · 13.9-2 编队与死亡堆另一编队互换成功")
	if exchange.ok:
		compare.call(exchange.value.kind, "formation-exchange", "通规动作 · 13.9-2 判为编队互换")
		var patch: Dictionary = exchange.value.patch
		var updated: Dictionary = patch.unitUpserts.get("c", {})
		compare.call(str(updated.get("formation", "")), "16 Div", "通规动作 · 13.9-2 保留 id/格位并换成替换单位身份")
		compare.call(str(updated.get("name", "")), "Dead X", "通规动作 · 13.9-2 身份并入替换单位")
		compare.call(str(patch.stateSets.deadPile.size()), "1", "通规动作 · 13.9-2 死亡堆移除已换出条目")
		compare.call(str(patch.stateSets.deadPile[0].id), "dead-1", "通规动作 · 13.9-2 死亡堆下标重建保留其余条目")
		compare.call(patch.unitRemoves.is_empty(), true, "通规动作 · 13.9-2 不删除保留单位")
	var same_formation := ConsolidationActions.plan(context, "a", "", 0)
	expect.call(same_formation.ok, "通规动作 · 13.9-2 多军力编队成员可换死亡堆")
	# 13.9-3 独立单位并入编队
	var absorbed := ConsolidationActions.plan(context, "ind", "", 1)
	expect.call(absorbed.ok, "通规动作 · 13.9-3 独立单位并入编队成功")
	if absorbed.ok:
		compare.call(absorbed.value.kind, "independent-into-formation", "通规动作 · 13.9-3 判为独立并入")
		var updated: Dictionary = absorbed.value.patch.unitUpserts.get("ind", {})
		compare.call(str(updated.get("formation", "")), "20 Div", "通规动作 · 13.9-3 并入后带新编队")
	# 作品否决（3.3d 口径）
	var banned := context.duplicate()
	banned["consolidationVeto"] = func(kind: String, _keep: Dictionary, _remove: Dictionary) -> String:
		return "专规 3.3d：轴心国多单位编队不得整编" if kind != "aircraft" else ""
	var vetoed := ConsolidationActions.plan(banned, "a", "b")
	compare.call(vetoed.ok == false and vetoed.errorCode == "action:consolidate-veto", true,
		"通规动作 · 13.9 作品否决回调可拦下合并")
	# 时机
	var early := state.duplicate(true)
	early["phase"] = "movement"
	var wrong_phase := ConsolidationActions.plan(_consolidation_context(early), "a", "b")
	compare.call(wrong_phase.ok == false and wrong_phase.errorCode == "action:consolidate-phase", true,
		"通规动作 · 13.9-1 仅本方增援阶段可合并")
	var other_actor := context.duplicate()
	other_actor["actor"] = "axis"
	var not_owner := ConsolidationActions.plan(other_actor, "a", "b")
	compare.call(not_owner.ok == false and not_owner.errorCode == "action:consolidate-owner", true,
		"通规动作 · 13.9 只能整编本方单位")
	var busy := state.duplicate(true)
	busy["pending"] = {"kind": "combat"}
	var pending := ConsolidationActions.plan(_consolidation_context(busy), "a", "b")
	compare.call(pending.ok == false and pending.errorCode == "action:consolidate-pending", true,
		"通规动作 · 13.9 待结算时不可整编")

	# 13.9-4 减损飞机合并（任何阶段、任何激活状态相同）
	var any_phase := state.duplicate(true)
	any_phase["phase"] = "movement"
	var air_context := _consolidation_context(any_phase)
	var air := ConsolidationActions.plan(air_context, "p1", "p2")
	expect.call(air.ok, "通规动作 · 13.9-4 减损飞机可在移动阶段合并")
	if air.ok:
		compare.call(air.value.kind, "aircraft", "通规动作 · 13.9-4 判为飞机合并")
		compare.call(int(air.value.stepsAfter), 2, "通规动作 · 13.9-4 合并后恢复满步")
		var patch: Dictionary = air.value.patch
		compare.call(int(patch.unitUpserts.p1.steps), 2, "通规动作 · 13.9-4 保留机步数更新")
		compare.call(int(patch.unitUpserts.p1.stepsLost), 0, "通规动作 · 13.9-4 保留机 stepsLost 清零")
		compare.call(patch.unitRemoves, ["p2"], "通规动作 · 13.9-4 移除另一架")
	var inactive := ConsolidationActions.plan(air_context, "p1", "p3")
	compare.call(inactive.ok == false and inactive.errorCode == "action:consolidate-different-aircraft-status", true,
		"通规动作 · 13.9-4 激活状态不同不可合并")
	var no_dead := ConsolidationActions.plan(air_context, "p1", "", 0)
	compare.call(no_dead.ok == false and no_dead.errorCode == "action:consolidate-kind", true,
		"通规动作 · 13.9-4 飞机不能与死亡堆互换")

	# 选项枚举
	var options := ConsolidationActions.options(context, "ind")
	expect.call(options.ok, "通规动作 · 13.9 独立单位选项枚举成功")
	if options.ok:
		var rows: Array = options.value.options
		compare.call(rows.size(), 2, "通规动作 · 13.9 独立单位可换死亡堆两枚编队算子")
		compare.call(str(rows[0].kind), "independent-into-formation", "通规动作 · 13.9 选项标注并入类型")
	var air_options := ConsolidationActions.options(air_context, "p1")
	compare.call(air_options.ok and air_options.value.options.size() == 1
		and str(air_options.value.options[0].removeId) == "p2", true,
		"通规动作 · 13.9 飞机选项只列同型同状态减损伙伴")
	compare.call(ConsolidationActions.legal_options(context).size() > 0, true,
		"通规动作 · 13.9 legal_options 列出本方全部可执行整编")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true,
		"通规动作 · 13.9 整编规划不直接修改对局状态")
const BreakdownActions := preload("res://scripts/rules/series/actions/breakdown_actions.gd")


static func _breakdown(expect: Callable, compare: Callable) -> void:
	var state := _base_state()
	state["units"] = {"p1": {"id": "p1", "definitionId": "div", "side": "axis", "kind": "ground",
		"hex": "A", "steps": 3, "printedSteps": 4, "printedRe": 12.0, "ar": 4, "combat": true,
		"mode": "combat", "dg": false, "active": true}}
	state["breakdownPool"] = {"axis": {"4": 2}}
	var context := _context(state)
	context["definitions"] = {"div": {"classKind": "other"}}
	context["breakdownTemplate"] = func(_parent: Dictionary, ar: int) -> Dictionary:
		return {"ar": ar, "classKind": "other", "mode": "combat", "dg": false, "name": "Brk"}
	var before := state.duplicate(true)
	var made := BreakdownActions.plan_create(context, "p1", "startMove")
	expect.call(made.ok, "通规动作 · 20.0 拆分创建成功")
	if made.ok:
		var patch: Dictionary = made.value.patch
		compare.call(int(patch.unitUpserts.p1.steps), 2, "通规动作 · 20.0 母单位损失 1 点军力")
		compare.call(patch.unitUpserts.size(), 2, "通规动作 · 20.0 同格新增拆分单位")
		var child_id := str(made.value.created[0])
		var child: Dictionary = patch.unitUpserts[child_id]
		compare.call(str(child.branch), "breakdown", "通规动作 · 20.0f 拆分单位标记 breakdown")
		compare.call(int(child.steps), 1, "通规动作 · 20.0f 拆分单位 1 步")
		compare.call(int(patch.stateSets.breakdownPool.axis["4"]), 1, "通规动作 · 20.0g 池数量扣减")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true, "通规动作 · 20.0 拆分规划不修改状态")
	var armor := context.duplicate()
	armor["definitions"] = {"div": {"classKind": "armor"}}
	var refused := BreakdownActions.plan_create(armor, "p1", "startMove")
	compare.call(refused.ok == false and refused.errorCode == "action:breakdown-armor", true,
		"通规动作 · 20.0 装甲单位不可拆分")
	var late := BreakdownActions.plan_create(context, "p1", "reaction")
	compare.call(late.ok == false and late.errorCode == "action:breakdown-timing", true,
		"通规动作 · 20.0a 非允许时机拒绝拆分")
	var mismatch := context.duplicate()
	mismatch["breakdownTemplate"] = func(_parent: Dictionary, ar: int) -> Dictionary:
		return {"ar": ar, "classKind": "other", "mode": "combat", "dg": true}
	var bad_state := BreakdownActions.plan_create(mismatch, "p1", "startMove")
	compare.call(bad_state.ok == false and bad_state.errorCode == "action:breakdown-state", true,
		"通规动作 · 20.0c 标记不一致拒绝")
	# 吸收
	state["units"]["b1"] = {"id": "b1", "definitionId": "Breakdown Rgt", "side": "axis", "kind": "ground",
		"hex": "A", "steps": 1, "printedSteps": 1, "ar": 4, "combat": true, "mode": "combat",
		"dg": false, "branch": "breakdown"}
	state["units"]["p1"]["steps"] = 2
	var absorb_ctx := _context(state)
	absorb_ctx["definitions"] = {"div": {"classKind": "other"}}
	compare.call(BreakdownActions.absorb_options(absorb_ctx, "p1"), ["b1"], "通规动作 · 20.0d 同格合规拆分单位可吸收")
	var absorbed := BreakdownActions.plan_absorb(absorb_ctx, "p1", "b1")
	expect.call(absorbed.ok, "通规动作 · 20.0d 阶段结束吸收成功")
	if absorbed.ok:
		compare.call(int(absorbed.value.patch.unitUpserts.p1.steps), 3, "通规动作 · 20.0d 母单位恢复 1 点军力")
		compare.call(absorbed.value.patch.unitRemoves, ["b1"], "通规动作 · 20.0d 移除拆分单位")
	var early := BreakdownActions.plan_absorb(absorb_ctx, "p1", "b1", "startMove")
	compare.call(early.ok == false and early.errorCode == "action:breakdown-timing", true,
		"通规动作 · 20.0d 仅阶段结束可吸收")


const AirInterception := preload("res://scripts/rules/series/air_interception.gd")
const AirMissions := preload("res://scripts/rules/series/air_mission.gd")


static func _air_defense(expect: Callable, compare: Callable) -> void:
	compare.call(AirMissions.flak_drm({"aircraftCount": 3, "targetHasHQ": true,
		"airBaseLevel": 2, "baseIsAirstrip": false, "printedFlakValue": 1,
		"inEnemyPatrolZone": true, "missionHasFighter": true, "trainbustingInPatrolZone": true}), 7,
		"通规动作 · 14.4e 防空修正合计（≥3机+1、HQ+1、基地2、印刷1、巡逻区有战斗机+1、运输破坏+1）")
	compare.call(AirMissions.flak_drm({"aircraftCount": 1, "baseIsAirstrip": true, "airBaseLevel": 3,
		"inEnemyPatrolZone": true, "missionHasFighter": false}), 2,
		"通规动作 · 14.4e 简易机场不提供防空值；巡逻区无战斗机 +2")
	compare.call(AirMissions.air_transport_threshold(true, false), 5, "通规动作 · 14.10d 友方开阔地门槛 5")
	compare.call(AirMissions.air_transport_threshold(false, true), 7, "通规动作 · 14.10d 敌方关闭地门槛 7")
	var ok_soviet := AirMissions.air_transport_success(6, false, false, -1, false)
	var ok_glider := AirMissions.air_transport_success(5, true, false, 0, true)
	compare.call(bool(ok_soviet.success) == false and int(ok_soviet.drm) == -1 and int(ok_soviet.threshold) == 6,
		true, "通规动作 · 14.10d 苏军空投 −1 使 6 点落败")
	compare.call(bool(ok_glider.success) == true and int(ok_glider.drm) == 1 and int(ok_glider.threshold) == 5,
		true, "通规动作 · 14.10d 滑翔机 +1 使 5 点成功")
	var rng := Rng.create_rng_state(3)
	var hit_seed_state := {}
	var hit_seed := 1
	for seed: int in range(1, 120):
		var probe := Rng.roll_dice(Rng.create_rng_state(seed), 2)
		var probe_faces: Array = probe.value.value.faces
		if int(probe_faces[0]) + int(probe_faces[1]) >= 11:
			hit_seed = seed
		var live := Rng.roll_dice(Rng.create_rng_state(seed), 2)
		if int(live.value.value.faces[0]) + int(live.value.value.faces[1]) >= 11:
			hit_seed_state = Rng.create_rng_state(seed)
			break
	expect.call(not hit_seed_state.is_empty(), "通规动作 · 14.4e 可取得确定性防空命中种子")
	var state := _base_state()
	state["airBases"] = [{"side": "soviet", "hex": "A", "level": 2}, {"side": "axis", "hex": "B", "level": 1}]
	state["units"] = {
		"f1": {"id": "f1", "side": "soviet", "kind": "aircraft", "hex": "A", "active": true,
			"steps": 2, "definitionId": "fighter", "mode": "combat"},
		"m1": {"id": "m1", "side": "axis", "kind": "aircraft", "hex": "C", "active": true,
			"steps": 2, "definitionId": "bomber", "mode": "combat"},
		"m2": {"id": "m2", "side": "axis", "kind": "aircraft", "hex": "C", "active": true,
			"steps": 1, "definitionId": "bomber", "mode": "combat"},
		"cargo1": {"id": "cargo1", "side": "axis", "kind": "ground", "hex": "C", "combat": true,
			"printedRe": 1.0, "mode": "combat"},
		"tpt": {"id": "tpt", "side": "axis", "kind": "aircraft", "hex": "C", "active": true,
			"steps": 1, "definitionId": "transport", "mode": "combat"},
	}
	state["airBases"].append({"side": "soviet", "hex": "B", "level": 1})
	state["rng"] = hit_seed_state if not hit_seed_state.is_empty() else rng
	state["airMissions"] = {}
	var definitions := {
		"fighter": {"aircraftType": "F", "airCombatRating": 4, "airCombatRatingBack": 2,
			"barrageStrength": 2, "rangeHexes": 30, "airAbilities": {"canPatrolZone": true, "canInitiateAirCombat": true}},
		"bomber": {"aircraftType": "T", "airCombatRating": 1, "airCombatRatingBack": 0,
			"barrageStrength": 2, "rangeHexes": 30, "airAbilities": {"canBarrage": true}},
		"transport": {"aircraftType": "Tpt", "transportCapacity": 1, "rangeHexes": 30,
			"airCombatRating": 0, "airAbilities": {"canAirDrop": true}},
	}
	var board := {"area": ["A", "B", "C"], "distance": func(a: String, b: String) -> int:
		if a == b:
			return 0
		if (a == "A" and b in ["B", "C"]) or (b == "A" and a in ["B", "C"]):
			return 5
		return 3}
	var context := _context(state)
	context["board"] = board
	context["aircraftDefinitions"] = definitions
	context["actor"] = "soviet"
	var zone := AirInterception.patrol_zone_hexes(context, "soviet")
	expect.call(zone.has("A") and zone.has("B") and zone.has("C"), "通规动作 · 14.4c 激活战斗机基地建立 10 格巡逻区")
	var interceptors := AirInterception.interceptor_options(context, "soviet", "barrage", "B")
	compare.call(interceptors.size(), 1, "通规动作 · 14.5 巡逻区内任务可被一架激活战斗机拦截")
	compare.call(str(interceptors[0].id) if not interceptors.is_empty() else "", "f1", "通规动作 · 14.5 拦截候选为本方战斗机")
	var intercepted := AirInterception.plan_interception(context, "f1", "m1", "axis", "barrage", ["m1", "m2"], "B")
	expect.call(intercepted.ok, "通规动作 · 14.5 拦截空战规划成功 %s" % intercepted.get("errorMessage", ""))
	if intercepted.ok:
		var report: Dictionary = intercepted.value.report
		expect.call(report.has("interceptorWon") and report.has("missionAborted"), "通规动作 · 14.5 拦截输出胜负与任务中止结果")
		compare.call(bool(report.get("interceptorCountsAsMission", true)), false, "通规动作 · 14.5 拦截不计为执行任务")
	var same_side := AirInterception.plan_interception(context, "f1", "m1", "soviet", "barrage", ["m1", "m2"], "B")
	expect.call(not same_side.ok and str(same_side.errorCode) == "action:intercept-mission",
		"通规动作 · 14.5 拦截方与任务方不能相同")
	state["airInterceptions"] = {"2:movement:B:axis:barrage:m1|m2": true}
	var repeated := AirInterception.plan_interception(context, "f1", "m1", "axis", "barrage", ["m1", "m2"], "B")
	expect.call(not repeated.ok and str(repeated.errorCode) == "action:intercept-once",
		"通规动作 · 14.5 同一任务身份只能拦截一次")
	var other_mission := AirInterception.plan_interception(context, "f1", "m1", "axis", "barrage", ["m1"], "B")
	expect.call(other_mission.ok, "通规动作 · 14.5 任务身份包含任务机清单（%s）" % other_mission.get("errorMessage", ""))
	state["airInterceptions"] = {}
	var invalid_mission := AirInterception.plan_interception(context, "f1", "m1", "axis", "barrage", ["m1", "ghost"], "B")
	expect.call(not invalid_mission.ok and str(invalid_mission.errorCode) == "action:intercept-mission",
		"通规动作 · 14.5 拒绝拦截非法或不存在的空军任务")
	# Flak 命中并选一架任务机损 1 步
	var flak_ctx := _context(state)
	flak_ctx["actor"] = "axis"
	flak_ctx["aircraftDefinitions"] = definitions
	flak_ctx["flakContext"] = func(_kind: String, _planes: Array, _target: String) -> Dictionary:
		return {"inEnemyPatrolZone": true, "targetHasHQ": true, "airBaseLevel": 2,
			"missionHasFighter": true}
	var flak := AirMissionActions.resolve_flak(flak_ctx, "barrage", ["m1", "m2"], "B")
	expect.call(flak.ok, "通规动作 · 14.4e 防空结算成功 %s" % flak.get("errorMessage", ""))
	if flak.ok:
		var report: Dictionary = flak.value.report
		compare.call(bool(report.get("applies", false)), true, "通规动作 · 14.4a 轰炸始终受防空影响")
		compare.call(bool(report.get("hit", false)), true, "通规动作 · 14.4e 修正后 ≥11 命中")
		expect.call(str(report.get("lossAircraftId", "")) in ["m1", "m2"], "通规动作 · 14.4f 命中后由任务损失表指定一架损 1 步")
		compare.call(flak.value.patch.unitUpserts.size() > 0, true, "通规动作 · 14.4f 步损写入 patch")
		compare.call(not (flak.value.patch.get("stateSets", {}) as Dictionary).has("units"), true,
			"通规动作 · 14.4f 防空 patch 不整表写回 units")
	var no_flak := AirMissionActions.resolve_flak(flak_ctx, "fighter-sweep", ["m1"], "B")
	compare.call(no_flak.ok and no_flak.value.report.applies == false, true, "通规动作 · 14.4a 战机扫荡不受防空影响")
	# 空运：货物从出发格部署到目标基地
	var transport_ctx := _context(state)
	transport_ctx["actor"] = "axis"
	transport_ctx["aircraftDefinitions"] = definitions
	transport_ctx["board"] = board
	var moved := AirMissionActions.execute(transport_ctx, "transport", ["tpt"], "B", "", {"cargo": [{"unitId": "cargo1"}]})
	expect.call(moved.ok, "通规动作 · 14.9 空运装载货物飞抵目标基地 %s" % moved.get("errorMessage", ""))
	if moved.ok:
		compare.call(str(moved.value.patch.unitUpserts.cargo1.hex), "B", "通规动作 · 14.9 空运货物实际部署到目标格")
		compare.call(str(moved.value.patch.unitUpserts.cargo1.unitId if moved.value.patch.unitUpserts.cargo1.has("unitId") else "cargo1"), "cargo1", "通规动作 · 14.9 空运部署保留货物单位")
	# 空投：战斗单位须提前两回合登记计划（14.10b），逐件掷 2d6 查表，失败入死亡堆
	state["turn"] = 1
	state["phase"] = "movement"
	var drop_ctx := _context(state)
	drop_ctx["actor"] = "axis"
	drop_ctx["aircraftDefinitions"] = definitions
	drop_ctx["board"] = board
	var no_plan := AirMissionActions.execute(drop_ctx, "air-drop", ["tpt"], "B", "", {"cargo": [{"unitId": "cargo1"}], "friendly": true, "closed": false})
	compare.call(no_plan.ok, false, "通规动作 · 14.10b 未登记空投计划拒绝战斗单位空投")
	state["phase"] = "aircraft-refit"
	var planned := AirMissionActions.plan_airdrop(state, "axis", "cargo1", "B", 1)
	expect.call(planned.ok, "通规动作 · 14.10b 空投计划登记成功 %s" % planned.get("errorMessage", ""))
	state["airDropPlans"] = planned.value.get("airDropPlans", {}) if planned.ok else {}
	state["phase"] = "movement"
	var early := AirMissionActions.execute(drop_ctx, "air-drop", ["tpt"], "B", "", {"cargo": [{"unitId": "cargo1"}], "friendly": true, "closed": false})
	compare.call(early.ok, false, "通规动作 · 14.10b 提前不足两回合拒绝执行")
	state["turn"] = 3
	var dropped := AirMissionActions.execute(drop_ctx, "air-drop", ["tpt"], "B", "", {"cargo": [{"unitId": "cargo1"}], "friendly": true, "closed": false})
	expect.call(dropped.ok, "通规动作 · 14.10 空投任务执行成功 %s" % dropped.get("errorMessage", ""))
	if dropped.ok:
		var cargo_report: Dictionary = dropped.value.result.outcome.cargo
		compare.call(cargo_report.has("deployed") and cargo_report.has("destroyed"), true, "通规动作 · 14.10d 空投逐件掷骰并记录存毁")
		compare.call(cargo_report.results.size(), 1, "通规动作 · 14.10d 每个战斗单位单独掷一次 2d6")


static func _review_fixes(expect: Callable, compare: Callable) -> void:
	# #107 §10.0a：炮击表步损高于目标格可用总步数时，挂起需求截断为可用步数。
	var clamp_state := _base_state()
	clamp_state["turn"] = 2
	clamp_state["phase"] = "combat"
	clamp_state["phasing"] = "axis"
	clamp_state["rng"] = Rng.create_rng_state(21)
	clamp_state["barraged"] = {}
	clamp_state["spent"] = {}
	clamp_state["deadPile"] = []
	clamp_state["pending"] = {}
	clamp_state["supplyCaches"] = {"axis": 1, "soviet": 0}
	clamp_state["airBases"] = []
	clamp_state["markers"] = []
	clamp_state["units"] = {
		"hq": {"id": "hq", "side": "axis", "kind": "hq", "hex": "A", "combat": false, "steps": 1},
		"art": {"id": "art", "side": "axis", "kind": "ground", "hex": "A", "combat": true,
			"steps": 3, "printedRe": 3, "independentRe": true, "name": "Army Art"},
		"e1": {"id": "e1", "side": "soviet", "kind": "ground", "hex": "B", "combat": true,
			"steps": 1, "stepsLost": 0, "printedRe": 1.0, "formation": "A"},
	}
	var clamp_grid: Array = []
	for _row in range(11):
		clamp_grid.append(["5"])
	var clamp_table := {"id": "barrage", "columns": ["1-3"], "cost": [0], "grid": clamp_grid}
	var clamp_ctx := _context(clamp_state)
	clamp_ctx["unitStats"] = func(_unit: Dictionary) -> Dictionary:
		return {"range": 2, "barrage": 9.0, "printedRe": 3, "independentRe": true}
	clamp_ctx["fortLevel"] = func(_hex: String) -> int: return 0
	clamp_ctx["barrageTable"] = func(id: String) -> Dictionary:
		return clamp_table if id == "barrage" else {}
	clamp_ctx["barrageStackRefusal"] = func(_details: Dictionary) -> Variant: return null
	clamp_ctx["paymentSources"] = func(_unit: Dictionary, _amount: int, _purpose: String) -> Array: return []
	var clamped := BarrageActions.fire(clamp_ctx, ["art"], "B", "", {"deferLosses": true,
		"batteries": [{"id": "art", "firingRe": 1}]})
	expect.call(clamped.ok, "回归 #107 炮击挂起成功 %s" % clamped.get("errorMessage", ""))
	if clamped.ok:
		var creport: Dictionary = clamped.value.report
		compare.call(int(creport.get("outcomeStepLosses", 0)), 5, "回归 #107 保留表结果原始步损")
		compare.call(int(creport.get("lossRequired", 0)), 1, "回归 #107 所需步损按可用总步数截断")
		var cpending: Dictionary = (clamped.value.patch.stateSets as Dictionary).get("pending", {})
		compare.call(int(cpending.get("required", 0)), 1, "回归 #107 窗口 required 不超出可用步数")
		var after_clamp: Dictionary = clamp_state.duplicate(true)
		ActionSupport.apply_patch_to_work(after_clamp, clamped.value.patch)
		clamp_ctx["state"] = after_clamp
		var allocated := BarrageActions.allocate_losses(clamp_ctx, [{"unitId": "e1", "steps": 1}], "soviet")
		expect.call(allocated.ok, "回归 #107 窗口可按截断值确认，不再死锁")

	# #110 §9.4b：每支攻方来向二选一，格内地形与格边河流不累计。
	var terrain_state := _base_state()
	terrain_state["phase"] = "combat"
	terrain_state["phasing"] = "axis"
	terrain_state["attacked"] = {}
	terrain_state["pending"] = {}
	terrain_state.units["att"] = {"id": "att", "definitionId": "inf", "name": "Attacker", "side": "axis",
		"hex": "A", "combat": true, "attackCapable": true, "mode": "combat", "mobility": "leg",
		"printedRe": 4.0, "steps": 4, "stepsLost": 0, "lastAttack": "", "bracketed": false}
	terrain_state.units["att2"] = terrain_state.units["att"].duplicate(true)
	terrain_state.units["att2"]["id"] = "att2"
	terrain_state.units["att2"]["hex"] = "C"
	terrain_state.units["def"] = {"id": "def", "definitionId": "inf", "name": "Defender", "side": "soviet",
		"hex": "B", "combat": true, "attackCapable": true, "mode": "combat", "mobility": "leg",
		"printedRe": 4.0, "steps": 4, "stepsLost": 0, "bracketed": false}
	terrain_state["phaseStartOrigins"] = {"att": "A", "att2": "C", "def": "B"}
	var terrain_ctx := _combat_context(terrain_state)
	terrain_ctx.board.cells["B"] = {"terrainsPresent": ["Clear", "Woods"]}
	terrain_ctx.board.features["Woods"] = {"combatLine": "Open",
		"attack": {"other": {"kind": "multiplier", "attackerOnly": false, "mult": [1, 2]}}}
	terrain_ctx.board.features["Minor River"] = {"attack": {"other": {"kind": "multiplier",
		"attackerOnly": false, "mult": [1, 4]}}}
	terrain_ctx.board.edgeOf = func(a: String, b: String) -> Dictionary:
		return {"river": "minor"} if ActionSupport.edge_key(a, b) == "A|B" else {}
	var partial := CombatActions.choose_terrain(terrain_ctx, ["att", "att2"], "B", true, "Woods", {"A": "Woods"})
	expect.call(not partial.ok, "回归 #110 缺少任一攻方来向地形选择时拒绝")
	var woods_choice := CombatActions.choose_terrain(terrain_ctx, ["att"], "B", true, "Woods", {"A": "Woods"})
	expect.call(woods_choice.ok, "回归 #110 守方逐攻方选择地形成功")
	if woods_choice.ok:
		compare.call(is_equal_approx(float(woods_choice.value.attack), 1.5), true,
			"回归 #110 选树林只计地形倍率 ½，不再叠乘格边河流")
	var river_choice := CombatActions.choose_terrain(terrain_ctx, ["att"], "B", true, "Clear",
		{"A": "minor-river"})
	expect.call(river_choice.ok, "回归 #110 可选所跨格边河流")
	if river_choice.ok:
		compare.call(is_equal_approx(float(river_choice.value.attack), 0.75), true,
			"回归 #110 选河流只计河流倍率 ¼")

	# #108 §9.14f：战后推进夺取空军基地 +2 DRM；撤退进入没有该 +2。
	var special_context := _context(_base_state())
	special_context["opponentOf"] = func(side: String) -> String:
		return "soviet" if side == "axis" else "axis"
	compare.call(SpecialCombat.enemy_of("axis"), "", "回归 #114 L1 敌对方不再硬编码阵营")
	compare.call(SpecialCombat.enemy_of("axis", {"enemySide": "red"}), "red",
		"回归 #114 敌对方可由输入注入")
	compare.call(SpecialCombat.enemy_of("blue", {"opponentOf": func(side: String) -> String:
		return "red" if side == "blue" else "blue"}), "red", "回归 #114 敌对方可由回调注入")
	var arrive_roll := {}
	var arrive_seed := 1
	for seed: int in range(1, 80):
		var probe := Rng.roll_dice(Rng.create_rng_state(seed), 2)
		if not probe.ok:
			continue
		var faces: Array = probe.value.value.faces
		if int(faces[0]) + int(faces[1]) == 5:
			arrive_seed = seed
			arrive_roll = Rng.create_rng_state(seed)
			break
	expect.call(not arrive_roll.is_empty(), "回归 #108 可取得 2d6=5 的确定性种子")
	var arrival_defs := {"transport": {"rangeHexes": 30}}
	for kind: String in ["advance", "retreat"]:
		var a_state := _base_state()
		a_state["phase"] = "movement"
		a_state["phasing"] = "axis"
		a_state["rng"] = arrive_roll.duplicate(true)
		a_state["airBases"] = [{"side": "soviet", "hex": "B", "level": 1, "kind": "hex"},
			{"side": "soviet", "hex": "C", "level": 1, "kind": "hex"}]
		a_state["units"] = {
			"az": {"id": "az", "side": "axis", "kind": "ground", "hex": "A", "combat": true,
				"attackCapable": true, "steps": 2, "printedRe": 1.0},
			"p1": {"id": "p1", "side": "soviet", "kind": "aircraft", "hex": "B", "active": false,
				"steps": 2, "definitionId": "transport"},
		}
		var a_ctx := _context(a_state)
		a_ctx["opponentOf"] = func(side: String) -> String:
			return "soviet" if side == "axis" else "axis"
		a_ctx["aircraftDefinitions"] = arrival_defs
		a_ctx["board"] = {"area": {"A": true, "B": true, "C": true},
			"cells": {"A": {}, "B": {}, "C": {}},
			"neighbors": {"A": ["B"], "B": ["A", "C"], "C": ["B"]},
			"edgeOf": func(_a: String, _b: String) -> Dictionary: return {},
			"distance": func(a: String, b: String) -> int: return 0 if a == b else 2}
		var arrived := MovementActions.plan_arrive(a_ctx, "az", "B", kind)
		expect.call(arrived.ok, "回归 #108 到达链（%s）规划成功 %s" % [kind, arrived.get("errorMessage", "")])
		if arrived.ok:
			var plane_after: Dictionary = (arrived.value.patch.unitUpserts as Dictionary).get("p1", {})
			if bool((arrived.value.patch.unitRemoves as Array).has("p1")):
				plane_after = {}
			if kind == "advance":
				compare.call(int(plane_after.get("steps", -1)), 2,
					"回归 #108 战后推进夺取基地对飞机掷表 +2 DRM，2d6=5 不损步")
			else:
				compare.call(int(plane_after.get("steps", -1)), 1,
					"回归 #108 撤退进入按 9.14 处理但不享战后推进 +2，2d6=5 损 1 步")

	# #109 §14.4g：防空后按减步面容量重算，容量 1→½ 时 1T 仍存活；2T 只销毁超出部分。
	var flak_state := _base_state()
	flak_state["phase"] = "movement"
	flak_state["phasing"] = "axis"
	flak_state["turn"] = 3
	flak_state["airMissions"] = {}
	flak_state["deadPile"] = []
	flak_state["dumps"] = {}
	flak_state["airBases"] = [{"side": "axis", "hex": "B", "kind": "hex", "level": 1}]
	flak_state["units"] = {
		"tpt": {"id": "tpt", "side": "axis", "kind": "aircraft", "hex": "A", "active": true,
			"steps": 1, "reduced": true, "definitionId": "transport"},
		"c1": {"id": "c1", "side": "axis", "kind": "ground", "hex": "A", "combat": true,
			"attackCapable": true, "printedRe": 1.0, "steps": 2},
	}
	var flak_defs := {"transport": {"aircraftType": "Tpt", "transportCapacity": 1,
		"transportCapacityBack": 0.5, "rangeHexes": 30, "airCombatRating": 0,
		"airAbilities": {"canAirDrop": true}}}
	var flak_ctx := _context(flak_state)
	flak_ctx["actor"] = "axis"
	flak_ctx["aircraftDefinitions"] = flak_defs
	flak_ctx["board"] = {"area": {"A": true, "B": true, "C": true},
		"cells": {"A": {}, "B": {}, "C": {}},
		"neighbors": {"A": ["B"], "B": ["A", "C"], "C": ["B"]},
		"edgeOf": func(_a: String, _b: String) -> Dictionary: return {},
		"distance": func(a: String, b: String) -> int: return 0 if a == b else 1}
	var carried_unit := AirMissionActions.execute(flak_ctx, "transport", ["tpt"], "B", "",
		{"cargo": [{"unitId": "c1"}], "afterFlak": true})
	expect.call(carried_unit.ok, "回归 #109 减步后 1T 货物按取整存活 %s" % carried_unit.get("errorMessage", ""))
	if carried_unit.ok:
		compare.call(str((carried_unit.value.patch.unitUpserts as Dictionary).get("c1", {}).get("hex", "")), "B",
			"回归 #109 容量 ½ 时 1T 战斗单位成功部署")
	var token_state := flak_state.duplicate(true)
	token_state["units"].erase("c1")
	token_state["airBases"] = [{"side": "axis", "hex": "B", "kind": "hex", "level": 1}]
	token_state["dumps"] = {}
	var token_ctx := flak_ctx.duplicate(true)
	token_ctx["state"] = token_state
	var carried_tokens := AirMissionActions.execute(token_ctx, "transport", ["tpt"], "B", "",
		{"cargo": [{"tokens": 2}], "afterFlak": true})
	expect.call(carried_tokens.ok, "回归 #109 减步后 2T 货物重算并销毁超出部分 %s" % carried_tokens.get("errorMessage", ""))
	if carried_tokens.ok:
		var losses: Array = carried_tokens.value.result.outcome.get("cargoLosses", [])
		compare.call(losses.size() == 1 and int((losses[0] as Dictionary).get("tokens", 0)) == 1, true,
			"回归 #109 2T 超过 ½→取整 1T 时仅销毁 1T")
	# 五轮 review：空防后整件货物全毁（剩余容量 ½→取整 1T，2RE 单位被全毁）仍须把 deadPile 与 cargoLosses 落盘。
	var lost_state := flak_state.duplicate(true)
	lost_state["units"] = {
		"tpt": flak_state.units.tpt.duplicate(true),
		"big1": {"id": "big1", "side": "axis", "kind": "ground", "hex": "A", "combat": true,
			"attackCapable": true, "printedRe": 2.0, "steps": 2},
	}
	lost_state["deadPile"] = []
	var lost_transport_ctx := flak_ctx.duplicate(true)
	lost_transport_ctx["state"] = lost_state
	var lost_transport := AirMissionActions.execute(lost_transport_ctx, "transport", ["tpt"], "B", "",
		{"cargo": [{"unitId": "big1"}], "afterFlak": true})
	expect.call(lost_transport.ok, "回归五轮 全货损空运仍成功返回 %s" % lost_transport.get("errorMessage", ""))
	if lost_transport.ok:
		var lt_patch: Dictionary = lost_transport.value.patch
		compare.call((lt_patch.unitRemoves as Array).has("big1"), true, "回归五轮 全货损空运移除货载单位")
		var lt_sets: Dictionary = lt_patch.stateSets
		var lt_pile: Array = lt_sets.get("deadPile", [])
		compare.call(lt_sets.has("deadPile") and lt_pile.size() == 1 \
			and str((lt_pile[0] as Dictionary).get("id", "")) == "big1", true,
			"回归五轮 全货损空运把被毁单位写入 deadPile")
		var lt_outcome: Dictionary = lost_transport.value.result.outcome
		var lt_losses: Array = lt_outcome.get("cargoLosses", [])
		compare.call(str(lt_outcome.get("movedTo", "")) == "B" and lt_losses.size() == 1 \
			and str((lt_losses[0] as Dictionary).get("unitId", "")) == "big1", true,
			"回归五轮 全货损空运结果保留 cargoLosses 与飞机去向")
	var lost_drop_state := lost_state.duplicate(true)
	lost_drop_state["airBases"] = []
	lost_drop_state["airDropPlans"] = {}
	lost_drop_state["phase"] = "movement"
	lost_drop_state["turn"] = 3
	var lost_drop_ctx := flak_ctx.duplicate(true)
	lost_drop_ctx["state"] = lost_drop_state
	var lost_drop := AirMissionActions.execute(lost_drop_ctx, "air-drop", ["tpt"], "B", "",
		{"cargo": [{"unitId": "big1"}], "afterFlak": true, "friendly": true, "closed": false})
	expect.call(lost_drop.ok, "回归五轮 全货损空投仍成功返回 %s" % lost_drop.get("errorMessage", ""))
	if lost_drop.ok:
		var ld_patch: Dictionary = lost_drop.value.patch
		compare.call((ld_patch.unitRemoves as Array).has("big1"), true, "回归五轮 全货损空投移除货载单位")
		var ld_pile: Array = (ld_patch.stateSets as Dictionary).get("deadPile", [])
		compare.call(ld_pile.size() == 1 and str((ld_pile[0] as Dictionary).get("id", "")) == "big1", true,
			"回归五轮 全货损空投把被毁单位写入 deadPile")
		var ld_losses: Array = lost_drop.value.result.outcome.get("cargoLosses", [])
		compare.call(ld_losses.size() == 1 and str((ld_losses[0] as Dictionary).get("unitId", "")) == "big1", true,
			"回归五轮 全货损空投结果保留 cargoLosses")
	# #114 空投方修正从 context 回调注入，不在 L1 判断阵营名。
	var drm_state := flak_state.duplicate(true)
	drm_state["units"] = {"tpt": flak_state.units.tpt.duplicate(true)}
	drm_state.units.tpt["reduced"] = false
	drm_state.units.tpt["steps"] = 2
	drm_state["airBases"] = []
	drm_state["dumps"] = {}
	drm_state["rng"] = Rng.create_rng_state(3)
	var drm_seen := {"side": ""}
	var drm_ctx := flak_ctx.duplicate(true)
	drm_ctx["state"] = drm_state
	drm_ctx["airdropSideDrm"] = func(side: String) -> int:
		drm_seen["side"] = side
		return 0
	var dropped_tokens := AirMissionActions.execute(drm_ctx, "air-drop", ["tpt"], "B", "",
		{"cargo": [{"tokens": 1}], "friendly": false, "closed": false})
	expect.call(dropped_tokens.ok, "回归 #114 空投掷表走 context 注入修正 %s" % dropped_tokens.get("errorMessage", ""))
	compare.call(str(drm_seen.side), "axis", "回归 #114 L1 不硬编码阵营，回调接收当前方 id")

	# #112 §14.10b/c：空投计划绑定单位/目标/指定回合，仅整备阶段登记，可取消或推迟。
	var plan_state := _base_state()
	plan_state["phase"] = "aircraft-refit"
	plan_state["turn"] = 2
	plan_state["airDropPlans"] = {}
	plan_state["units"] = {
		"u1": {"id": "u1", "side": "axis", "kind": "ground", "hex": "A", "combat": true,
			"printedRe": 1.0, "steps": 2},
		"u2": {"id": "u2", "side": "axis", "kind": "ground", "hex": "A", "combat": true,
			"printedRe": 1.0, "steps": 2},
	}
	var first_plan := AirMissionActions.plan_airdrop(plan_state, "axis", "u1", "B", 2)
	expect.call(first_plan.ok, "回归 #112 整备阶段可登记空投计划")
	if first_plan.ok:
		plan_state["airDropPlans"] = first_plan.value.airDropPlans
	var dup := AirMissionActions.plan_airdrop(plan_state, "axis", "u1", "C", 2)
	expect.call(not dup.ok, "回归 #112 同一单位同时只能属于一个空投计划")
	var plan2 := AirMissionActions.plan_airdrop(plan_state, "axis", "u2", "B", 2)
	expect.call(plan2.ok, "回归 #112 可为另一战斗单位登记计划")
	if plan2.ok:
		plan_state["airDropPlans"] = plan2.value.airDropPlans
	compare.call(AirMissionActions.airdrop_ready(plan_state, "axis", "B", "u1", 3), false,
		"回归 #112 提前不足两回合不就绪")
	compare.call(AirMissionActions.airdrop_ready(plan_state, "axis", "B", "u1", 4), true,
		"回归 #112 到指定回合仅对应单位就绪")
	compare.call(AirMissionActions.airdrop_ready(plan_state, "axis", "C", "u1", 4), false,
		"回归 #112 计划绑定目标格，不会同格任意单位永久可空投")
	compare.call(AirMissionActions.airdrop_ready(plan_state, "axis", "B", "u2", 4), true,
		"回归 #112 同格另一有计划的单位也可就绪")
	var non_refit := plan_state.duplicate(true)
	non_refit["phase"] = "movement"
	expect.call(not AirMissionActions.plan_airdrop(non_refit, "axis", "u1", "B", 2).ok,
		"回归 #112 非整备阶段拒绝登记空投计划")
	var delayed := AirMissionActions.delay_airdrop(plan_state, "axis", "u1", 2)
	expect.call(delayed.ok and int(delayed.value.rows[0].readyTurn) == 5,
		"回归 #112 整备阶段可推迟该单位计划到下一回合")
	var cancelled := AirMissionActions.cancel_airdrop(plan_state, "axis", "u2")
	expect.call(cancelled.ok and not AirMissionActions.airdrop_ready(cancelled.value.airDropPlans, "axis", "B", "u2", 9),
		"回归 #112 整备阶段可取消部分计划")
	var replan_state := plan_state.duplicate(true)
	replan_state["airDropPlans"] = {}
	replan_state["turn"] = 4
	var replanned := AirMissionActions.plan_airdrop(replan_state, "axis", "u2", "B", 4)
	expect.call(replanned.ok and int(replanned.value.readyTurn) == 6,
		"回归 #112 取消后重新登记从零起算两回合")
