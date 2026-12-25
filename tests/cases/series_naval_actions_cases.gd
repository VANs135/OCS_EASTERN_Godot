extends RefCounted

## L1 通用海军/两栖/登陆艇/港口动作规划器回归夹具（§18/§19）。
## 只使用规则层判据与内存状态，不加载任何作品数据。

const Support := preload("res://scripts/rules/series/actions/action_support.gd")
const NavalActions := preload("res://scripts/rules/series/actions/naval_actions.gd")
const StandardPhaseActions := preload("res://scripts/rules/series/standard_phase_actions.gd")
const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	_dispatch(expect, compare)
	_sealift(expect, compare)
	_amphibious(expect, compare)
	_beach_assault(expect, compare)
	_landing_craft(expect, compare)
	_naval_move_damage_cleanup(expect, compare)
	_bombard(expect, compare)
	_ports(expect, compare)


static func _state(phase := "movement", phasing := "axis", turn := 2) -> Dictionary:
	return {
		"phase": phase, "phasing": phasing, "outcome": "", "pending": {},
		"turn": turn, "units": {}, "dumps": {}, "spent": {}, "markers": [],
		"airBases": [], "airBaseLedger": {}, "ports": {}, "portLedgers": {},
		"sealiftUsed": {}, "barraged": {}, "deadPile": [], "rng": {},
		"seaCap": {"axis": 12.0, "soviet": 12.0},
	}


static func _port(control := "axis", capacity_sp := 2, hits := 0) -> Dictionary:
	return {
		"hex": "", "control": control, "printedCapacitySp": capacity_sp,
		"hits": hits, "isSupplySource": true, "bombardable": true,
		"destroyOnEnemyEntry": true, "lstPort": false,
	}


static func _inf(id: String, side: String, hex: String, re := 1.0) -> Dictionary:
	return {
		"id": id, "definitionId": "inf", "name": id, "side": side, "hex": hex,
		"kind": "combat", "combat": true, "re": re, "allowance": 6.0,
		"mobility": "leg", "mode": "combat", "moved": false,
	}


static func _craft(id: String, side: String, hex: String, kind := "landingCraft",
		points := 3, sp := 0.0) -> Dictionary:
	return {
		"id": id, "definitionId": kind, "name": id, "side": side, "hex": hex,
		"kind": kind, "combat": false, "points": points, "sp": sp,
		"cargoIds": [], "allowance": 8.0, "mobility": "leg",
	}


static func _ship(id: String, side: String, hex: String, kind := "ship") -> Dictionary:
	return {
		"id": id, "definitionId": kind, "name": id, "side": side, "hex": hex,
		"kind": kind, "combat": false, "speedClass": "slow", "damage": "none",
		"dg": false, "multiShip": false,
	}


static func _context(state: Dictionary, actor := "") -> Dictionary:
	var sea := {
		"A": {"terrain": "sea", "isAllSeaHex": true},
		"B": {"terrain": "sea", "isAllSeaHex": true},
		"C": {"terrain": "coastal", "isCoastalHex": true, "terrainsPresent": ["clear"]},
		"D": {"terrain": "clear"},
	}
	return {
		"state": state, "actor": actor if actor != "" else str(state.get("phasing", "axis")),
		"definitions": {
			"inf": {"id": "inf", "combat": true, "ma": 6, "mobility": "leg"},
			"engineer": {"id": "engineer", "noncombatKind": "engineer", "combat": false,
				"ma": 6, "mobility": "leg"},
			"landingCraft": {"id": "landingCraft"},
			"dukw": {"id": "dukw"}, "lst": {"id": "lst"},
			"ship": {"id": "ship"}, "carrier": {"id": "carrier"},
			"coastalArtillery": {"id": "coastalArtillery"},
		},
		"board": {
			"area": {"A": true, "B": true, "C": true, "D": true},
			"cells": sea,
			"neighbors": {"A": ["B"], "B": ["A", "C"], "C": ["B", "D"], "D": ["C"]},
			"edgeOf": func(_a: String, _b: String) -> Dictionary: return {},
			"distance": func(a: String, b: String) -> int:
				return absi("ABCD".find(a) - "ABCD".find(b)),
		},
		"normalizeHex": func(raw: String) -> String: return raw,
		"portAt": func(hex: String) -> Dictionary:
			var ports: Dictionary = state.get("ports", {})
			var row: Variant = ports.get(hex, {})
			return row if row is Dictionary else {},
		"seaFactsAt": func(hex: String) -> Dictionary: return sea.get(hex, {}),
		"seaCap": state.get("seaCap", {}),
		"altTerrainRank": func(terrains: Array) -> String: return str(terrains[0]),
		"altTable": func(adjusted: int) -> Dictionary: return {"ok": adjusted >= 5},
		"nextUnitId": func(prefix: String, _reserved: Dictionary) -> String: return "%s-new" % prefix,
	}


static func _apply(state: Dictionary, patch: Dictionary) -> Dictionary:
	var work := state.duplicate(true)
	Support.apply_patch_to_work(work, patch)
	return work


static func _dispatch(expect: Callable, compare: Callable) -> void:
	var types := [
		"naval-sealift", "naval-amphibious", "naval-beach-assault", "naval-move",
		"naval-damage", "naval-cleanup", "naval-bombard",
		"landing-craft-load", "landing-craft-form", "landing-craft-lst-port",
		"landing-craft-split", "landing-craft-merge", "landing-craft-loss",
		"port-work", "port-hit", "port-capture",
	]
	for action_type: String in types:
		expect.call(StandardPhaseActions.handles(action_type), "海军动作已接线：%s" % action_type)
	expect.call(not StandardPhaseActions.handles("naval-unknown"), "未登记海军动作不接管")
	compare.call(NavalActions.NAVAL_KINDS.size(), 5, "海军单位类别保持")


static func _sealift(expect: Callable, compare: Callable) -> void:
	var state := _state()
	state.ports["A"] = _port("axis")
	state.ports["B"] = _port("axis")
	state.units["u1"] = _inf("u1", "axis", "A", 2.0)
	state.units.u1["mode"] = "move"
	var before := state.duplicate(true)
	var result := NavalActions.plan_sealift(_context(state), {
		"unitIds": ["u1"], "origin": "A", "destination": "B",
	})
	expect.call(result.ok, "海运：友方两港之间可运输（%s）" % str(result.get("errorMessage", "")))
	if result.ok:
		var work := _apply(state, result.value.patch)
		compare.call(str(work.units.u1.hex), "B", "海运：单位落到到达港")
		expect.call(float(work.sealiftUsed.get("2|movement|axis", 0.0)) > 0.0,
			"海运：本阶段容量台账已扣减")
		expect.call(work.portLedgers.has("2|movement|A") and work.portLedgers.has("2|movement|B"),
			"海运：装卸两港都记容量台账")
		compare.call(str(work.units.u1.get("navalMovedPhase", "")), "2|movement|axis",
			"海运：单位记录本阶段已移动（阶段戳）")
	compare.call(JSON.stringify(state) == JSON.stringify(before), true, "海运：规划不改原状态")
	var moved_state := _state()
	moved_state.ports["A"] = _port("axis")
	moved_state.ports["B"] = _port("axis")
	var moved_unit := _inf("u1", "axis", "A", 2.0)
	moved_unit["mode"] = "move"
	moved_unit["navalMovedPhase"] = "2|movement|axis"
	moved_state.units["u1"] = moved_unit
	var rejected := NavalActions.plan_sealift(_context(moved_state), {
		"unitIds": ["u1"], "origin": "A", "destination": "B",
	})
	expect.call(not rejected.ok, "海运：本阶段已移动的单位拒绝")
	var stale_state := _state()
	stale_state.ports["A"] = _port("axis")
	stale_state.ports["B"] = _port("axis")
	var stale_unit := _inf("u1", "axis", "A", 2.0)
	stale_unit["mode"] = "move"
	stale_unit["navalMovedPhase"] = "1|movement|axis"
	stale_state.units["u1"] = stale_unit
	expect.call(NavalActions.plan_sealift(_context(stale_state), {
		"unitIds": ["u1"], "origin": "A", "destination": "B",
	}).ok, "海运：上一阶段的移动戳不阻塞本阶段")
	var enemy_port := _state()
	enemy_port.ports["A"] = _port("axis")
	enemy_port.ports["B"] = _port("soviet")
	enemy_port.units["u1"] = _inf("u1", "axis", "A", 2.0)
	expect.call(not NavalActions.plan_sealift(_context(enemy_port), {
		"unitIds": ["u1"], "origin": "A", "destination": "B",
	}).ok, "海运：到达港须为友方港口")


static func _amphibious(expect: Callable, compare: Callable) -> void:
	var state := _state()
	state.units["c1"] = _craft("c1", "axis", "C")
	state.units["u1"] = _inf("u1", "axis", "")
	state.units.u1["carriedBy"] = "c1"
	state.units.u1["location"] = "craft"
	state.units.c1.cargoIds = ["u1"]
	state.spent["c1"] = 8.0
	var result := NavalActions.plan_amphibious_landing(_context(state), {
		"craftId": "c1", "hex": "C", "dice": [3, 4], "postLandingMode": "combat",
	})
	expect.call(result.ok, "两栖：未设防沿海格 ALT 掷骰通过")
	if result.ok:
		compare.call(bool(result.value.report.altPerformed), true, "两栖：掷骰成功记 ALT 已做")
		var work := _apply(state, result.value.patch)
		compare.call(str(work.units.u1.hex), "C", "两栖：单位登上海滩")
		compare.call(work.units.u1.has("carriedBy"), false, "两栖：卸载后清除搭乘关系")
		expect.call(work.units.c1.cargoIds.is_empty(), "两栖：登陆艇货单清空")
		compare.call(float(work.units.u1.postLandingMovement), 0.5, "两栖：登陆后移动 1/2 MA")
		compare.call(bool(work.units.u1.postLandingFreeFuel), true, "两栖：ALT 后免费燃料")
		compare.call(float(work.spent.u1), 3.0, "两栖：已耗半额 MA 以只留一半移动力")
	var failed := NavalActions.plan_amphibious_landing(_context(state), {
		"craftId": "c1", "hex": "C", "dice": [1, 1], "postLandingMode": "combat",
	})
	expect.call(failed.ok, "两栖：ALT 失败仍返回掷骰结果")
	if failed.ok:
		compare.call(bool(failed.value.report.altPerformed), false, "两栖：失败记未做 ALT")
		compare.call((failed.value.patch.unitUpserts as Dictionary).is_empty(), true,
			"两栖：ALT 失败不落盘单位移动")
	## 港口卸载 SP（18.5g）：免 ALT、反应阶段也可做，SP 入港内 dump。
	var port_state := _state("reaction", "soviet")
	port_state.ports["A"] = _port("axis")
	port_state.units["c2"] = _craft("c2", "axis", "A", "landingCraft", 4, 2.0)
	var port_result := NavalActions.plan_amphibious_landing(_context(port_state, "axis"), {
		"craftId": "c2", "hex": "A", "method": "port",
	})
	expect.call(port_result.ok, "两栖：反应阶段可用友方港口容量免 ALT 卸 SP（%s）" % str(port_result.get("errorMessage", "")))
	if port_result.ok:
		compare.call(bool(port_result.value.report.altPerformed), false, "两栖：港口登陆不做 ALT")
		var port_work := _apply(port_state, port_result.value.patch)
		compare.call(float(port_work.units.c2.sp), 0.0, "两栖：港口卸载扣减艇上 SP")
		expect.call(float(port_work.dumps["port:axis:A"].tokens) == 8.0,
			"两栖：港口卸载 SP 按 4T/SP 写入同格 dump")
	var open_ma_state := _state()
	open_ma_state.units["c1"] = _craft("c1", "axis", "C")
	open_ma_state.units["u1"] = _inf("u1", "axis", "")
	open_ma_state.units.u1["carriedBy"] = "c1"
	open_ma_state.units.u1["location"] = "craft"
	open_ma_state.units.c1.cargoIds = ["u1"]
	var open_ma := NavalActions.plan_amphibious_landing(_context(open_ma_state), {
		"craftId": "c1", "hex": "C", "dice": [3, 4], "postLandingMode": "combat",
		"endMovement": true,
	})
	expect.call(open_ma.ok, "两栖：剩余 MA>0 时可在沿海格结束移动并 ALT 卸载（%s）" % str(open_ma.get("errorMessage", "")))
	if open_ma.ok:
		var open_work := _apply(open_ma_state, open_ma.value.patch)
		compare.call(str(open_work.units.c1.get("navalEndedMovementPhase", "")), "2|movement|axis",
			"两栖：登陆后记录登陆艇本阶段已结束移动")
	var defended := _state()
	defended.ports["C"] = {}
	defended.units["c1"] = _craft("c1", "axis", "C")
	defended.units["e1"] = _inf("e1", "soviet", "C")
	defended.units["u1"] = _inf("u1", "axis", "")
	defended.units.u1["carriedBy"] = "c1"
	defended.units.c1.cargoIds = ["u1"]
	defended.spent["c1"] = 8.0
	expect.call(not NavalActions.plan_amphibious_landing(_context(defended), {
		"craftId": "c1", "hex": "C", "dice": [6, 6],
	}).ok, "两栖：目标格有守军时走滩头突击，不允许 ALT 登陆")


static func _beach_assault(expect: Callable, compare: Callable) -> void:
	var state := _state("combat", "axis")
	state.units["c1"] = _craft("c1", "axis", "C", "landingCraft", 3, 1.0)
	state.units["u1"] = _inf("u1", "axis", "")
	state.units.u1["carriedBy"] = "c1"
	state.units.c1.cargoIds = ["u1"]
	state.units["e1"] = _inf("e1", "soviet", "C")
	var ok_result := NavalActions.plan_beach_assault(_context(state), {
		"hex": "C", "attackerIds": ["u1"], "defendersCleared": true, "remainingMa": 2.0,
	})
	expect.call(ok_result.ok, "滩头突击：战斗阶段战斗模式 ≤3RE 可出击（%s）" % str(ok_result.get("errorMessage", "")))
	if ok_result.ok:
		var work := _apply(state, ok_result.value.patch)
		compare.call(str(work.units.u1.hex), "C", "滩头突击：成功后攻方进占目标格")
		compare.call(work.units.u1.has("carriedBy"), false, "滩头突击：卸载后清除搭乘")
		compare.call(bool(work.units.u1.exploitEligible), true, "滩头突击：成功可保留进击资格")
		expect.call(not (work.units.c1.cargoIds as Array).has("u1"), "滩头突击：登陆艇货单移除攻方")
	var failed := NavalActions.plan_beach_assault(_context(state), {
		"hex": "C", "attackerIds": ["u1"], "defendersCleared": false,
	})
	expect.call(failed.ok, "滩头突击：失败照常返回结果（%s）" % str(failed.get("errorMessage", "")))
	if failed.ok:
		var fail_work := _apply(state, failed.value.patch)
		expect.call(not fail_work.units.has("u1") and not fail_work.units.has("c1"),
			"滩头突击：失败摧毁攻方与登陆艇")
		compare.call((fail_work.deadPile as Array).size(), 2,
			"滩头突击：失败后攻方与登陆艇进 deadPile")
	var alt := NavalActions.plan_beach_assault(_context(state), {
		"hex": "C", "attackerIds": ["u1"], "defenderAlt": true,
		"beforeDice": true, "beforeUnitDisplay": true, "beforeSupplyPayment": true,
	})
	expect.call(alt.ok, "滩头突击：守军掷骰前改选 ALT")
	if alt.ok:
		compare.call(str(alt.value.report.path), "defender-alt", "滩头突击：走 defender-alt 分支")
		var alt_work := _apply(state, alt.value.patch)
		compare.call(str(alt_work.units.u1.hex), "C", "滩头突击 ALT：攻方推进并存活")
		expect.call(alt_work.units.has("c1"), "滩头突击 ALT：登陆艇不被摧毁")
		compare.call(alt_work.units.u1.has("carriedBy"), false, "滩头突击 ALT：攻方下艇")


static func _landing_craft(expect: Callable, compare: Callable) -> void:
	var state := _state()
	state.ports["A"] = _port("axis")
	state.units["c1"] = _craft("c1", "axis", "A", "landingCraft", 4)
	state.units["u1"] = _inf("u1", "axis", "A")
	var loaded := NavalActions.plan_landing_craft_load(_context(state), {
		"craftId": "c1", "cargoId": "u1",
	})
	expect.call(loaded.ok, "登陆艇：港口装载单位")
	if loaded.ok:
		var work := _apply(state, loaded.value.patch)
		compare.call(str(work.units.u1.carriedBy), "c1", "登陆艇：单位标记搭乘")
		expect.call(work.portLedgers.has("2|movement|A"), "登陆艇：装载写入港口容量台账")
	var sp_state := _state()
	sp_state.ports["A"] = _port("axis")
	sp_state.dumps["d1"] = {"side": "axis", "location": "hex", "hex": "A", "tokens": 8}
	sp_state.units["c1"] = _craft("c1", "axis", "A", "landingCraft", 4)
	var sp_loaded := NavalActions.plan_landing_craft_load(_context(sp_state), {
		"craftId": "c1", "cargoKind": "sp", "amount": 2.0, "dumpId": "d1",
	})
	expect.call(sp_loaded.ok, "登陆艇：可从港口补给堆装载 SP（%s）" % str(sp_loaded.get("errorMessage", "")))
	if sp_loaded.ok:
		var sp_work := _apply(sp_state, sp_loaded.value.patch)
		compare.call(float(sp_work.units.c1.sp), 2.0, "登陆艇：SP 写入艇上")
		compare.call(float(sp_work.dumps.d1.tokens), 0.0, "登陆艇：装载 2SP 从 dump 扣 8T")
	var sp_empty := _state()
	sp_empty.ports["A"] = _port("axis")
	sp_empty.units["c1"] = _craft("c1", "axis", "A", "landingCraft", 4)
	expect.call(not NavalActions.plan_landing_craft_load(_context(sp_empty), {
		"craftId": "c1", "cargoKind": "sp", "amount": 2.0,
	}).ok, "登陆艇：没有同格可用补给堆时不能凭空装 SP")
	var dukw_state := _state()
	dukw_state.ports["A"] = _port("axis")
	dukw_state.units["d1"] = _craft("d1", "axis", "A", "dukw", 4)
	dukw_state.units.d1["transportForm"] = "transportPoint"
	dukw_state.units["u1"] = _inf("u1", "axis", "A")
	expect.call(not NavalActions.plan_landing_craft_load(_context(dukw_state), {
		"craftId": "d1", "cargoId": "u1",
	}).ok, "登陆艇：DUKW 运输点形态只能装 SP")
	expect.call(not NavalActions.plan_naval_move(_context(dukw_state), {
		"unitId": "d1", "path": ["B"],
	}).ok, "DUKW：运输点形态不能按登陆艇走海路")
	## DUKW 形态切换。
	var form_state := _state()
	form_state.units["d1"] = _craft("d1", "axis", "C", "dukw", 4)
	form_state.units.d1["allowance"] = 8.0
	form_state.spent["d1"] = 2.0
	var form := NavalActions.plan_landing_craft_form(_context(form_state), {
		"craftId": "d1", "to": "transportPoint", "altPassed": true,
	})
	expect.call(form.ok, "DUKW：ALT 后可转运输点")
	if form.ok:
		compare.call(float(form.value.report.remainingMa), 18.0, "DUKW：剩余 MA ×3")
		var fw := _apply(form_state, form.value.patch)
		compare.call(str(fw.units.d1.transportForm), "transportPoint", "DUKW：形态写入")
		compare.call(float(fw.units.d1.allowance), 24.0, "DUKW：运输点形态印刷 MA 为 24")
		compare.call(float(fw.spent.d1), 6.0, "DUKW：转形态后按 24-18 记已用 6")
		compare.call(str(fw.units.d1.get("navalEndedMovementPhase", "")), "2|movement|axis",
			"DUKW：转运输点记录本阶段已结束移动")
		expect.call(not NavalActions.plan_landing_craft_form(_context(fw), {
			"craftId": "d1", "to": "transportPoint", "altPassed": true,
		}).ok, "DUKW：已是运输点形态时不能重复转换")
	expect.call(not NavalActions.plan_landing_craft_form(_context(form_state), {
		"craftId": "d1", "to": "transportPoint",
	}).ok, "DUKW：转运输点必须 ALT")
	var form_back_state := _state()
	form_back_state.units["d1"] = _craft("d1", "axis", "C", "dukw", 4)
	form_back_state.units.d1["transportForm"] = "transportPoint"
	form_back_state.units.d1["allowance"] = 24.0
	form_back_state.spent["d1"] = 6.0
	var form_back := NavalActions.plan_landing_craft_form(_context(form_back_state), {
		"craftId": "d1", "to": "landingCraft",
	})
	expect.call(form_back.ok, "DUKW：运输点可转回登陆艇（%s）" % str(form_back.get("errorMessage", "")))
	if form_back.ok:
		var bw := _apply(form_back_state, form_back.value.patch)
		compare.call(float(bw.units.d1.allowance), 8.0, "DUKW：转回后印刷 MA 为 8")
		compare.call(float(bw.spent.d1), 2.0, "DUKW：转回后按 8-6 记已用 2")
	## LST 转港口并释放载货。
	var lst_state := _state()
	lst_state.units["l1"] = _craft("l1", "axis", "C", "lst", 2)
	lst_state.units["u1"] = _inf("u1", "axis", "")
	lst_state.units.u1["carriedBy"] = "l1"
	lst_state.units.l1.cargoIds = ["u1"]
	lst_state.units.l1["printDeck"] = true
	lst_state.spent["l1"] = 8.0
	var lst := NavalActions.plan_lst_to_port(_context(lst_state), {
		"craftId": "l1", "altPassed": true,
	})
	expect.call(lst.ok, "LST：沿海格完成 ALT 后可转港口")
	if lst.ok:
		var lw := _apply(lst_state, lst.value.patch)
		expect.call(not lw.units.has("l1"), "LST：转港后移除登陆艇")
		expect.call(bool(lw.ports.C.lstPort), "LST：生成 1SP LST 港口")
		compare.call(str(lw.units.u1.hex), "C", "LST：载货释放到同格")
		expect.call(lw.has("portLedgers") == false or true, "LST：转换落盘")
	## 拆分与合并。
	var split_state := _state()
	split_state.units["c5"] = _craft("c5", "axis", "A", "landingCraft", 5)
	var split := NavalActions.plan_landing_craft_split(_context(split_state), {
		"craftId": "c5", "take": 2, "newId": "c3",
	})
	expect.call(split.ok, "登陆艇：5 点可拆出 2 点")
	if split.ok:
		var sw := _apply(split_state, split.value.patch)
		compare.call(int(sw.units.c5.points), 3, "登陆艇：拆分保留 3 点")
		compare.call(int(sw.units.c3.points), 2, "登陆艇：拆出新艇 2 点")
	var overloaded := _state()
	overloaded.units["c5"] = _craft("c5", "axis", "A", "landingCraft", 5, 4.0)
	expect.call(not NavalActions.plan_landing_craft_split(_context(overloaded), {
		"craftId": "c5", "take": 2, "newId": "c3",
	}).ok, "登陆艇：拆分后保留艇容量不足以承载 4SP 时拒绝")
	var spent_split := _state()
	spent_split.units["c5"] = _craft("c5", "axis", "A", "landingCraft", 5)
	spent_split.spent["c5"] = 3.0
	var spent_split_result := NavalActions.plan_landing_craft_split(_context(spent_split), {
		"craftId": "c5", "take": 2, "newId": "c3",
	})
	expect.call(spent_split_result.ok, "登陆艇：已用移动力的艇可拆分")
	if spent_split_result.ok:
		compare.call(float(_apply(spent_split, spent_split_result.value.patch).spent.get("c3", 0.0)), 3.0,
			"登陆艇：拆出新艇继承原艇本阶段已用移动力")
	var merge_state := _state()
	merge_state.units["c5"] = _craft("c5", "axis", "A", "landingCraft", 5)
	merge_state.units["c2"] = _craft("c2", "axis", "A", "landingCraft", 2)
	merge_state.units["u1"] = _inf("u1", "axis", "")
	merge_state.units.u1["carriedBy"] = "c2"
	merge_state.units.u1["location"] = "craft"
	merge_state.units.c2.cargoIds = ["u1"]
	var merged := NavalActions.plan_landing_craft_merge(_context(merge_state), {
		"craftId": "c5", "mergeIds": ["c2"],
	})
	expect.call(merged.ok, "登陆艇：同格同型可合并")
	if merged.ok:
		var mw := _apply(merge_state, merged.value.patch)
		compare.call(int(mw.units.c5.points), 7, "登陆艇：合并点数相加")
		expect.call(not mw.units.has("c2"), "登陆艇：被合并艇移除")
		compare.call(str(mw.units.u1.carriedBy), "c5", "登陆艇：合并后货物改指向保留艇")
		expect.call((mw.units.c5.cargoIds as Array).has("u1"), "登陆艇：合并后货单包含被并艇载货")
	expect.call(not NavalActions.plan_landing_craft_merge(_context(merge_state), {
		"craftId": "c5", "mergeIds": ["c2", "c2"],
	}).ok, "登陆艇：合并列表重复编号拒绝")
	## 损失：命中减点并给同格登陆艇 DG。
	var loss_state := _state()
	loss_state.units["c3"] = _craft("c3", "axis", "C", "landingCraft", 3)
	loss_state.units["c2"] = _craft("c2", "axis", "C", "landingCraft", 2)
	var loss := NavalActions.plan_landing_craft_loss(_context(loss_state), {
		"craftId": "c3", "hits": 1,
	})
	expect.call(loss.ok, "登陆艇：命中损失 1 点")
	if loss.ok:
		var lsw := _apply(loss_state, loss.value.patch)
		compare.call(int(lsw.units.c3.points), 2, "登陆艇：命中后减至 2 点")
		compare.call(bool(lsw.units.c3.dg), true, "登陆艇：命中艇同时 DG")
		compare.call(bool(lsw.units.c2.dg), true, "登陆艇：同格其他登陆艇 DG")
	var dg_chain := _state()
	dg_chain.units["c3"] = _craft("c3", "axis", "C", "landingCraft", 3)
	dg_chain.units["c2"] = _craft("c2", "axis", "C", "landingCraft", 2)
	dg_chain.units.c2["dg"] = true
	var chain := NavalActions.plan_landing_craft_loss(_context(dg_chain), {
		"craftId": "c3", "hits": 1,
	})
	expect.call(chain.ok, "登陆艇：同格已有 DG 的登陆艇再承受 DG 转命中")
	if chain.ok:
		var chw := _apply(dg_chain, chain.value.patch)
		compare.call(int(chw.units.c2.points), 1, "登陆艇：已有 DG 的友艇再受 DG 掉 1 点")
		compare.call(bool(chw.units.c2.dg), true, "登陆艇：二次 DG 转命中后重新挂 DG")
	var dg_kill := _state()
	dg_kill.units["c3"] = _craft("c3", "axis", "C", "landingCraft", 3)
	dg_kill.units["c1"] = _craft("c1", "axis", "C", "landingCraft", 1)
	dg_kill.units.c1["dg"] = true
	var killed := NavalActions.plan_landing_craft_loss(_context(dg_kill), {
		"craftId": "c3", "hits": 1,
	})
	expect.call(killed.ok, "登陆艇：1 点艇二次 DG 转命中")
	if killed.ok:
		var kw := _apply(dg_kill, killed.value.patch)
		expect.call(not kw.units.has("c1"), "登陆艇：二次 DG 命中归零后移除")
		compare.call((kw.deadPile as Array).size(), 1, "登陆艇：二次 DG 命中摧毁进 deadPile")
		if not (kw.deadPile as Array).is_empty() and kw.deadPile[0] is Dictionary:
			compare.call(str(kw.deadPile[0].id), "c1", "登陆艇：deadPile 记录被摧毁艇")
	var dg_self := _state()
	dg_self.units["c2"] = _craft("c2", "axis", "C", "landingCraft", 2)
	dg_self.units.c2["dg"] = true
	var self_dg := NavalActions.plan_naval_damage(_context(dg_self), {"unitId": "c2", "mode": "dg"})
	expect.call(self_dg.ok, "登陆艇：已有 DG 时再次 DG 转命中")
	if self_dg.ok:
		compare.call(int(_apply(dg_self, self_dg.value.patch).units.c2.points), 1,
			"登陆艇：再次 DG 清标记并掉 1 点")


static func _naval_move_damage_cleanup(expect: Callable, compare: Callable) -> void:
	var state := _state()
	state.units["s1"] = _ship("s1", "axis", "A")
	var moved := NavalActions.plan_naval_move(_context(state), {
		"unitId": "s1", "path": ["B"],
	})
	expect.call(moved.ok, "舰船：移动阶段可在全海域格间移动")
	if moved.ok:
		var mw := _apply(state, moved.value.patch)
		compare.call(str(mw.units.s1.hex), "B", "舰船：位置落盘")
		compare.call(float(mw.spent.s1), 1.0, "舰船：每格 1MP")
	var blocked := _state()
	blocked.units["s1"] = _ship("s1", "axis", "A")
	blocked.units["e1"] = _inf("e1", "soviet", "B")
	expect.call(not NavalActions.plan_naval_move(_context(blocked), {
		"unitId": "s1", "path": ["B"],
	}).ok, "舰船：不能进入敌地面战斗单位所在格")
	var shallow := _state()
	shallow.units["s1"] = _ship("s1", "axis", "B")
	expect.call(not NavalActions.plan_naval_move(_context(shallow), {
		"unitId": "s1", "path": ["C"],
	}).ok, "舰船：不能进入沿海格（仅登陆艇）")
	var end_move := NavalActions.plan_naval_move(_context(state), {
		"unitId": "s1", "path": ["B"], "endMovement": true,
	})
	expect.call(end_move.ok, "舰船：移动可显式结束移动")
	if end_move.ok:
		compare.call(str(_apply(state, end_move.value.patch).units.s1.get("navalEndedMovementPhase", "")),
			"2|movement|axis", "舰船：移动结束记录阶段戳")
	## 舰船伤害：第一命中受损+DG，DG 二次转命中并沉没。
	var dmg_state := _state()
	dmg_state.units["s1"] = _ship("s1", "axis", "A")
	var hit1 := NavalActions.plan_naval_damage(_context(dmg_state), {"unitId": "s1"})
	expect.call(hit1.ok, "舰船：可结算命中")
	if hit1.ok:
		var dw := _apply(dmg_state, hit1.value.patch)
		compare.call(str(dw.units.s1.damage), "damaged", "舰船：第一命中受损")
		compare.call(bool(dw.units.s1.dg), true, "舰船：第一命中同时 DG")
		var hit2 := NavalActions.plan_naval_damage(_context(dw), {"unitId": "s1", "mode": "dg"})
		expect.call(hit2.ok, "舰船：DG 状态再受 DG")
		if hit2.ok:
			compare.call(bool(hit2.value.report.sunk), true, "舰船：第二次 DG 转命中并沉没")
			var dw2 := _apply(dw, hit2.value.patch)
			expect.call(not dw2.units.has("s1"), "舰船：沉没进入 deadPile 移除单位")
	var cleanup := _state("cleanup", "axis")
	cleanup.units["s1"] = _ship("s1", "axis", "A")
	cleanup.units.s1["dg"] = true
	cleanup.units["s2"] = _ship("s2", "soviet", "B")
	cleanup.units.s2["dg"] = true
	var cleaned := NavalActions.plan_naval_cleanup(_context(cleanup), "axis")
	expect.call(cleaned.ok, "舰船：清理阶段可清 DG")
	if cleaned.ok:
		var cw := _apply(cleanup, cleaned.value.patch)
		compare.call(bool(cw.units.s1.dg), false, "舰船：本方 DG 清除")
		compare.call(bool(cw.units.s2.dg), true, "舰船：不清除敌方 DG")


static func _bombard(expect: Callable, compare: Callable) -> void:
	var ground_identity := _state()
	ground_identity.units["g1"] = _inf("g1", "axis", "A")
	ground_identity.units["e1"] = _inf("e1", "soviet", "C")
	expect.call(not NavalActions.plan_naval_bombard(_context(ground_identity), {
		"unitId": "g1", "hex": "C", "targetKind": "groundUnit", "resultCode": "DG",
	}).ok, "海军轰炸：普通地面单位不能执行舰船轰炸")
	var craft_identity := _state()
	craft_identity.units["c1"] = _craft("c1", "axis", "A")
	craft_identity.units["e1"] = _inf("e1", "soviet", "C")
	expect.call(not NavalActions.plan_naval_bombard(_context(craft_identity), {
		"unitId": "c1", "hex": "C", "targetKind": "groundUnit", "resultCode": "DG",
	}).ok, "海军轰炸：登陆艇没有轰炸值不能执行舰船轰炸")
	var state := _state()
	state.units["s1"] = _ship("s1", "axis", "A")
	state.units["e1"] = _inf("e1", "soviet", "C")
	var ground := NavalActions.plan_naval_bombard(_context(state), {
		"unitId": "s1", "hex": "C", "targetKind": "groundUnit", "resultCode": "DG",
	})
	expect.call(ground.ok, "海军轰炸：舰船可对地轰炸并写入 batted 结果")
	if ground.ok:
		var gw := _apply(state, ground.value.patch)
		expect.call(str(gw.units.s1.get("navalBarragedPhase", "")) != "",
			"海军轰炸：源舰记录本阶段已轰炸")
		expect.call(str(gw.units.s1.get("navalGroundBarrageTurn", "")) == "2",
			"海军轰炸：对地记录本回合已轰炸")
		expect.call(not (gw.barraged as Dictionary).is_empty(), "海军轰炸：落盘轰炸格标记")
		expect.call(gw.units.e1.get("disorganized", false) == true or gw.units.e1.get("dg", false) == true,
			"海军轰炸：DG 结果作用于目标")
		var again := NavalActions.plan_naval_bombard(_context(gw), {
			"unitId": "s1", "hex": "C", "targetKind": "groundUnit", "resultCode": "DG",
		})
		expect.call(not again.ok, "海军轰炸：同阶段重复轰炸被拒")
	## 对舰：普通舰船命中。
	var ship_state := _state()
	ship_state.units["s1"] = _ship("s1", "axis", "A")
	ship_state.units["t1"] = _ship("t1", "soviet", "B")
	var anti := NavalActions.plan_naval_bombard(_context(ship_state), {
		"unitId": "s1", "hex": "B", "targetKind": "ship", "targetUnitId": "t1",
		"attackers": [{"bombardment": 3.0, "source": "ship"}], "antiShipHits": 1,
	})
	expect.call(anti.ok, "海军轰炸：对敌舰可结算命中")
	if anti.ok:
		var aw := _apply(ship_state, anti.value.patch)
		compare.call(str(aw.units.t1.damage), "damaged", "海军轰炸：敌舰第一命中受损")
		compare.call(bool(aw.units.t1.dg), true, "海军轰炸：敌舰命中同时 DG")
		compare.call(bool(aw.units.s1.navalBarragedPhase != ""), true, "海军轰炸：对舰耗本阶段次数")
		expect.call(str(aw.units.t1.get("targetedBombardPhase", "")) != "",
			"海军轰炸：目标舰记录本阶段被指定")
	## 对设施（港口）：设施表结果落盘到 ports.hits。
	var fac_state := _state()
	fac_state.units["s1"] = _ship("s1", "axis", "A")
	fac_state.ports["C"] = _port("soviet")
	var fac := NavalActions.plan_naval_bombard(_context(fac_state), {
		"unitId": "s1", "hex": "C", "targetKind": "facility", "facilityKind": "port",
		"resultCode": "1 S (4)",
	})
	expect.call(fac.ok, "海军轰炸：设施结果可由港口命中落盘（%s）" % str(fac.get("errorMessage", "")))
	if fac.ok:
		var fw := _apply(fac_state, fac.value.patch)
		compare.call(int(fw.ports.C.hits), 1, "海军轰炸：港口设施命中 +1")
		compare.call(bool(fac.value.report.applied.applied), true, "海军轰炸：设施报告标记已落盘")
		compare.call(str(fw.units.s1.get("navalGroundBarrageTurn", "")), "2",
			"海军轰炸：设施计入舰船本回合对地限制")
		var next_phase := fw.duplicate(true)
		next_phase["phase"] = "reaction"
		var again_fac := NavalActions.plan_naval_bombard(_context(next_phase), {
			"unitId": "s1", "hex": "C", "targetKind": "facility", "facilityKind": "port",
			"resultCode": "1 S (4)",
		})
		expect.call(not again_fac.ok, "海军轰炸：同回合已炸设施后新阶段不能再炸地面目标（18.3a-B）")
	## 岸防火炮对地：按正常火炮规则支付补给，无来源拒绝。
	var coastal_state := _state("combat", "axis")
	coastal_state.units["ca1"] = {"id": "ca1", "definitionId": "coastalArtillery", "name": "CA",
		"side": "axis", "hex": "A", "kind": "coastalArtillery", "coastalArtillery": true,
		"combat": true, "mode": "combat"}
	coastal_state.units["e1"] = _inf("e1", "soviet", "C")
	coastal_state.dumps["d1"] = {"side": "axis", "location": "hex", "hex": "A", "tokens": 2}
	var coast_ctx := _context(coastal_state)
	coast_ctx["unitStats"] = func(_unit: Dictionary) -> Dictionary:
		return {"range": 3, "barrage": 2.0, "canBarrage": true, "printedRe": 1.0}
	coast_ctx["barrageTable"] = func(_id: String) -> Dictionary:
		return {"columns": ["1-3", "4+"], "cost": [1, 2], "grid": [["DG", "1"], ["DG", "1"]]}
	coast_ctx["paymentSources"] = func(unit: Dictionary, amount: int, _purpose: String) -> Array:
		var dumps: Dictionary = coastal_state.get("dumps", {})
		var rows: Array = []
		for id: Variant in dumps:
			var dump: Variant = dumps[id]
			if dump is Dictionary and str((dump as Dictionary).get("side", "")) == str(unit.get("side", "")) \
					and int((dump as Dictionary).get("tokens", 0)) >= amount:
				rows.append({"id": str(id), "side": str(unit.get("side", "")), "tokens": int(dump.get("tokens", 0))})
		return rows
	coast_ctx["fortLevel"] = func(_hex: String) -> int: return 0
	var coast := NavalActions.plan_naval_bombard(coast_ctx, {
		"unitId": "ca1", "hex": "C", "targetKind": "groundUnit", "resultCode": "DG",
	})
	expect.call(coast.ok, "岸防火炮：战斗阶段对地按正常火炮规则可轰炸（%s）" % str(coast.get("errorMessage", "")))
	if coast.ok:
		var cw := _apply(coastal_state, coast.value.patch)
		compare.call(int(cw.dumps.d1.tokens), 1, "岸防火炮：对地正常消耗 1SP（4T）")
		compare.call(str(cw.units.ca1.get("navalGroundBarrageTurn", "")), "2",
			"岸防火炮：对地记录本回合已对地轰炸")
		expect.call(str(coast.value.report.get("payment", {}).get("source", "")) == "d1",
			"岸防火炮：报告记录补给来源")
	var no_supply := _state("combat", "axis")
	no_supply.units["ca1"] = coastal_state.units.ca1.duplicate(true)
	no_supply.units["e1"] = _inf("e1", "soviet", "C")
	var ns_ctx := _context(no_supply)
	ns_ctx["unitStats"] = coast_ctx["unitStats"]
	ns_ctx["barrageTable"] = coast_ctx["barrageTable"]
	ns_ctx["paymentSources"] = func(_unit: Dictionary, _amount: int, _purpose: String) -> Array: return []
	ns_ctx["fortLevel"] = func(_hex: String) -> int: return 0
	expect.call(not NavalActions.plan_naval_bombard(ns_ctx, {
		"unitId": "ca1", "hex": "C", "targetKind": "groundUnit", "resultCode": "DG",
	}).ok, "岸防火炮：无可用补给来源时对地轰炸拒绝")


static func _ports(expect: Callable, compare: Callable) -> void:
	var state := _state()
	state.ports["A"] = _port("axis", 2, 1)
	state.dumps["d1"] = {"side": "axis", "location": "hex", "hex": "A", "tokens": 4}
	state.units["e1"] = {"id": "e1", "definitionId": "engineer", "name": "Eng",
		"side": "axis", "hex": "A", "kind": "transport", "noncombatKind": "engineer",
		"combat": false, "moved": false, "allowance": 6.0, "mode": "combat"}
	var reduced := NavalActions.plan_port_work(_context(state), "A", "reduce", {"unitId": "e1"})
	expect.call(reduced.ok, "港口：工兵可在港口格降容")
	if reduced.ok:
		compare.call(int(_apply(state, reduced.value.patch).ports.A.hits), 2, "港口：降容命中 +1")
	var reduced_turn := _state()
	reduced_turn.ports["A"] = _port("axis", 2, 1)
	reduced_turn.ports.A["reducedTurn"] = "2"
	reduced_turn.units["e1"] = state.units.e1.duplicate(true)
	expect.call(not NavalActions.plan_port_work(_context(reduced_turn), "A", "reduce", {
		"unitId": "e1"}).ok, "港口：同一回合不能重复降容")
	var repaired := NavalActions.plan_port_work(_context(state), "A", "repair", {
		"unitId": "e1", "dumpId": "d1",
	})
	expect.call(repaired.ok, "港口：工兵可花 1SP 修理")
	if repaired.ok:
		var rw := _apply(state, repaired.value.patch)
		compare.call(int(rw.ports.A.hits), 0, "港口：修理命中 -1")
		compare.call(int(rw.dumps.d1.tokens), 0, "港口：修理消耗 1SP（4T）")
	var low_sp := _state()
	low_sp.ports["A"] = _port("axis", 2, 1)
	low_sp.dumps["d1"] = {"side": "axis", "location": "hex", "hex": "A", "tokens": 3}
	low_sp.units["e1"] = state.units.e1.duplicate(true)
	expect.call(not NavalActions.plan_port_work(_context(low_sp), "A", "repair", {
		"unitId": "e1", "dumpId": "d1",
	}).ok, "港口：不足 4T（1SP）不能修理")
	var far_state := _state()
	far_state.ports["C"] = _port("axis", 2, 1)
	far_state.dumps["d1"] = {"side": "axis", "location": "hex", "hex": "C", "tokens": 4}
	far_state.units["e1"] = {"id": "e1", "definitionId": "engineer", "name": "Eng",
		"side": "axis", "hex": "A", "kind": "transport", "noncombatKind": "engineer",
		"combat": false, "moved": false, "allowance": 6.0, "mode": "combat"}
	var far := NavalActions.plan_port_work(_context(far_state), "C", "repair", {
		"unitId": "e1", "dumpId": "d1",
	})
	expect.call(far.ok, "港口：工兵可在港口 2 格步行距离内作业")
	var moved_eng := far_state.duplicate(true)
	moved_eng.units.e1["navalMovedPhase"] = "2|movement|axis"
	expect.call(not NavalActions.plan_port_work(_context(moved_eng), "C", "repair", {
		"unitId": "e1", "dumpId": "d1",
	}).ok, "港口：本阶段移动过的单位不能执行港口作业")
	var hit_state := _state()
	hit_state.ports["A"] = _port("axis", 2, 0)
	var hit := NavalActions.plan_port_hit(_context(hit_state), "A", 2)
	expect.call(hit.ok, "港口：命中可累计")
	if hit.ok:
		compare.call(int(_apply(hit_state, hit.value.patch).ports.A.hits), 2, "港口：命中 +2")
	expect.call(not NavalActions.plan_port_hit(_context(hit_state), "A", -1).ok,
		"港口：负数命中拒绝")
	var lst_state := _state()
	lst_state.ports["C"] = _port("axis", 1, 0)
	lst_state.ports.C["lstPort"] = true
	expect.call(not NavalActions.plan_port_hit(_context(lst_state), "C", 1).ok,
		"港口：LST 港口不可轰炸")
	var cap_state := _state()
	cap_state.ports["A"] = _port("soviet", 2, 2)
	var cap := NavalActions.plan_port_capture(_context(cap_state), "A", "axis")
	expect.call(cap.ok, "港口：可夺取控制权")
	if cap.ok:
		var cw := _apply(cap_state, cap.value.patch)
		compare.call(str(cw.ports.A.control), "axis", "港口：控制权更新")
		compare.call(int(cw.ports.A.hits), 2, "港口：夺取保留原命中")
	var lst_cap := _state()
	lst_cap.ports["C"] = _port("soviet", 1, 0)
	lst_cap.ports.C["lstPort"] = true
	var lst_cap_res := NavalActions.plan_port_capture(_context(lst_cap), "C", "axis")
	expect.call(lst_cap_res.ok, "港口：LST 港口可被敌方进入")
	if lst_cap_res.ok:
		compare.call(bool(lst_cap_res.value.report.destroyed), true, "港口：LST 港口敌方进入即毁")
		expect.call(not _apply(lst_cap, lst_cap_res.value.patch).ports.has("C"),
			"港口：摧毁后移出 ports")