extends RefCounted

## L3（联动层）：正式合并初设的共享动作链 —— 地面炮击子链。
## 条款：§10.0/§10.0a/§10.1b-A（判据与轰炸表全在 L1 `actions/barrage_actions.gd` 与
## `scripts/rules/series/data/tables/`，本层不复制任何一条）。
##
## 本文件只做三件事：
##   1. 把合并视图装成 L1 炮击规划器认的 state（步数/印刷 RE 归一、炮击台账、
##      盘面空军基地与环形工事表——工事等级来自盘面 `Hedgehog N` 标记，已在 `merged_campaign` 装配）；
##   2. 把合并封版盘面装成 `board`（cells/neighbors/area/distance），表格走
##      `StandardContext.shared_barrage_table`（共享 §10.0 表），不认作品名；
##   3. 转发 `preview`/`fire`，把 patch 按「合并盘面真实字段」回灌（`units[steps|mode|disorganized]`、
##      `deadPile`、`dumps`、`barrage.spent|barraged|history`、`pending`、`rng`），派生字段不回写。
##
## 尚未接的部分（按拒绝码显式挡住，不猜规则）：
##   `link:barrage-air-mission` 运输破坏（§14.8 属**空中任务**，须空军任务子链；炮兵不得执行，
##       §10.0c 表只提供 `*` 结果码，执行者是飞机）；
##   `link:barrage-supply` 补给缓存（§1.7/§21.10）——`supplyCaches` 台账未建。
## §10.0c 设施目标已接 `airbase`（#208）：炮兵打敌方空军基地，基地降级由 L1
## `barrage_actions.gd::_apply_facility_to_work` 结算，本层只回灌 `airBases`/`markers`/`portDamage`。
## §10.0c 港口目标已接（#211）：封版库自 2026-12-30 起带印面港口列（`port_hex`/`port_capacity_t`
## 与年代容量），本层只给 L1 那条 `context.facilityTargetError` 回调判「目标格有印面港口且控制方不是本方」；
## 伤害累计（`1`/`2` 结果码，上限 4 点，§10.0c 结果解释）由 L1 落，回灌进 `game.portDamage`。
## 港口容量随伤害下降（§4.7a 每 4 点降一档）与海运/护航链的消费者仍未接，见 README 遗留。
## **`(#)` 逐机损失已接（#209）**：`state_for` 把 `game.aircraft` 的在盘飞机并进 `state.units`
## （`kind="aircraft"`、`combat=false`、§14.1b 两步），L1 逐机掷骰后按 `unitUpserts`/`unitRemoves`
## 回灌 `game.aircraft` 的 `steps/stepsLost/reduced`（翻面即 `reduced=true`，第二次损失入 `deadPile`）。
## §10.0a 目标方选损窗已接（#207）：`fire` 带 `deferLosses` 时把步损挂进 `game.pending`，
## 由目标方走 `barrage-losses`（预览候选）与 `barrage-resolve`（提交分配，转 L1 `allocate_losses`）。

const Result := preload("res://scripts/core/result.gd")
const Barrage := preload("res://scripts/rules/series/actions/barrage_actions.gd")
const StandardContext := preload("res://scripts/rules/series/standard_context.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")
const FuelActions := preload("res://scripts/rules/series/actions/fuel_actions.gd")
const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")
const MergedFuel := preload("res://works/linked-campaigns/runtime/merged_fuel.gd")
const MergedSupply := preload("res://works/linked-campaigns/rules/merged_supply.gd")
const MergedControl := preload("res://works/linked-campaigns/rules/merged_control.gd")
const MergedPorts := preload("res://works/linked-campaigns/rules/merged_ports.gd")
const Ports := preload("res://scripts/rules/series/naval/ports.gd")

const LEDGER_KEY := "barrageLedger"
const BARRAGE_ACTIONS := ["barrage-preview", "barrage-fire"]
const COMBAT_UNITS := "combat-units"
# §10.0c 设施目标三类：airbase 与 port 归地面炮兵（Barrage Segment，10.0e）；
# 运输破坏是 §14.8 的**空中任务**（炮兵不得执行），按拒绝码挡住。
const AIR_MISSION_TARGETS := ["trainbusting"]
const TARGET_PORT := "port"
const TARGET_AIRBASE := "airbase"
## §10.0c 结果解释：港口承受 1/2 点伤害，最多累计 4 点。
const PORT_MAX_DAMAGE := 4
## §14.1b：每架飞机 2 步（翻面 = 1 步），第二次损失入死堆。
const AIRCRAFT_STEPS := 2

## 印面步数口径与两作运行层一致（TFB `_supply_unit` / 克里米亚 `_supply_unit`）：
## `printedSteps = max(1, ceil(printedRe))`，`steps = printedSteps - stepsLost`。
static func printed_steps(printed_re: float) -> int:
	return maxi(1, int(ceili(printed_re)))


## 合并视图的 `stats` 是生成器归一过的方块（`tools/build-linked-openings.py::ttw_def_meta`）：
## `attack`（战斗面 AR）/`artRange`（炮兵 AR）/`barrage`/`range`/`move`/`mobility`。
## 老快照若仍是 TFB 的 `front|back` 方言，这里回落取同键，绝不按 mode 猜值。
static func _stat(profile: Dictionary, key: String) -> Variant:
	if profile.has(key):
		return profile[key]
	var front: Variant = profile.get("front", null)
	if front is Dictionary and (front as Dictionary).has(key):
		return (front as Dictionary)[key]
	var back: Variant = profile.get("back", null)
	if back is Dictionary and (back as Dictionary).has(key):
		return (back as Dictionary)[key]
	return null


static func _num(value: Variant) -> float:
	if value is int or value is float:
		return float(value)
	if value is String and (value as String).strip_edges().is_valid_float():
		return float((value as String).strip_edges())
	return 0.0


## 合并视图 → L1 炮击认的 state。只补规划器要读的字段，不改印值。
static func state_for(game: Dictionary, view: Dictionary, side: String) -> Dictionary:
	var units := {}
	var raw_units: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	for raw_id: Variant in raw_units.keys():
		var id := str(raw_id)
		var source: Variant = raw_units[raw_id]
		if not source is Dictionary:
			continue
		var unit: Dictionary = (source as Dictionary).duplicate(true)
		var profile: Dictionary = unit.get("stats", {}) if unit.get("stats") is Dictionary else {}
		var printed_re := float(unit.get("printedRe", 0.0))
		if printed_re <= 0.0:
			printed_re = _num(profile.get("RE", 1.0))
			if printed_re <= 0.0:
				printed_re = 1.0
		var steps := printed_steps(printed_re)
		unit["printedRe"] = printed_re
		unit["printedSteps"] = steps
		unit["steps"] = maxi(0, steps - int(unit.get("stepsLost", 0)))
		unit["usedRe"] = int(unit.get("usedRe", 0))
		unit["independentRe"] = bool(unit.get("independentRe", false))
		# §10.0 弹幕密度按编队归属分档；编队键与 §12.5c-A 同一名字空间。
		unit["formation"] = str(unit.get("formation", unit.get("formationLabel", "")))
		units[id] = unit
	_merge_aircraft_units(game, units)
	var ledger: Dictionary = game.get(LEDGER_KEY, {}) if game.get(LEDGER_KEY) is Dictionary else {}
	var cursor: Dictionary = game.get("cursor", {}) if game.get("cursor") is Dictionary else {}
	var bases: Array = []
	var raw_bases: Variant = game.get("airBases", {})
	if raw_bases is Dictionary:
		for raw_hex: Variant in (raw_bases as Dictionary).keys():
			var row: Variant = (raw_bases as Dictionary)[raw_hex]
			if row is Dictionary:
				bases.append({"hex": str(raw_hex), "side": str((row as Dictionary).get("side", "")),
					"level": int((row as Dictionary).get("level", 1))})
	return {
		"units": units,
		"dumps": _dumps_of(game),
		"turn": int(game.get("turn", 1)),
		"phase": str(cursor.get("phase", "")),
		"phasing": str(cursor.get("phasing", side)),
		"pending": (game.get("pending", {}) as Dictionary).duplicate(true) \
			if game.get("pending") is Dictionary else {},
		"spent": (ledger.get("spent", {}) as Dictionary).duplicate(true) \
			if ledger.get("spent") is Dictionary else {},
		"barraged": (ledger.get("barraged", {}) as Dictionary).duplicate(true) \
			if ledger.get("barraged") is Dictionary else {},
		"rng": (game.get("rng", {}) as Dictionary).duplicate(true) \
			if game.get("rng") is Dictionary else {},
		"deadPile": (game.get("deadPile", []) as Array).duplicate(true) \
			if game.get("deadPile") is Array else [],
		"airBases": bases,
		"markers": (game.get("markers", []) as Array).duplicate(true) \
			if game.get("markers") is Array else [],
		"supplyCaches": (game.get("supplyCaches", {}) as Dictionary).duplicate(true) \
			if game.get("supplyCaches") is Dictionary else {},
		"portDamage": (game.get("portDamage", {}) as Dictionary).duplicate(true) \
			if game.get("portDamage") is Dictionary else {},
		"outcome": "" if not bool(game.get("over", false)) else "done",
		"hedgehogs": game.get("hedgehogs", {}) if game.get("hedgehogs") is Dictionary else {},
	}


## §10.0c 的 `(#)` 逐机损失要扫 `state.units` 里 `kind=="aircraft"` 的条目（L1
## `barrage_actions.gd::_apply_facility_to_work` 只看这一处），而合并层飞机在独立键
## `game.aircraft`（`merged_campaign.gd::_build_air` 装配），`state_view.units` 不合并它。
## 这里把在盘飞机并进 state：标 `kind="aircraft"`、`combat=false`（不进地面战斗与选损候选），
## 步数按 §14.1b **每架飞机 2 步**——`reduced`（翻面）即已损 1 步，第二次损失即入死堆。
## 这些派生字段只活在 state 里，回灌只写白名单键（见 `_write_back`）。
static func _merge_aircraft_units(game: Dictionary, units: Dictionary) -> void:
	var aircraft: Variant = game.get("aircraft", {})
	if not (aircraft is Dictionary):
		return
	for raw_plane: Variant in (aircraft as Dictionary).keys():
		var plane_id := str(raw_plane)
		if units.has(plane_id):
			continue
		var raw_row: Variant = (aircraft as Dictionary)[raw_plane]
		if not (raw_row is Dictionary):
			continue
		var plane: Dictionary = (raw_row as Dictionary).duplicate(true)
		if str(plane.get("hex", "")) == "" or str(plane.get("status", "on-map")) != "on-map":
			continue
		var lost := int(plane.get("stepsLost", -1))
		if lost < 0:
			lost = 1 if bool(plane.get("reduced", false)) else 0
		var steps := int(plane.get("steps", -1))
		if steps < 0:
			steps = clampi(AIRCRAFT_STEPS - lost, 0, AIRCRAFT_STEPS)
		if steps <= 0:
			continue
		plane["kind"] = str(plane.get("kind", "aircraft"))
		plane["combat"] = false
		plane["printedRe"] = 1.0
		plane["printedSteps"] = AIRCRAFT_STEPS
		plane["steps"] = steps
		plane["stepsLost"] = lost
		plane["usedRe"] = int(plane.get("usedRe", 0))
		plane["independentRe"] = bool(plane.get("independentRe", false))
		plane["formation"] = str(plane.get("formation", plane.get("formationLabel", "")))
		units[plane_id] = plane


## 合并视图 → 通规炮击上下文（`barrage_actions.gd` 只认这些回调，判据全在 L1）。
## `options` 供同源的战斗链（`merged_combat.gd`）复用同一套装配：炮击不读 `features` 与取费、
## 撤退与推进也不用，因此缺省时**行为与本批之前完全一致**（空地形表、取费返回 null）。
static func context(game: Dictionary, view: Dictionary, side: String, options: Dictionary = {}) -> Dictionary:
	var state := state_for(game, view, side)
	var raw: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes: Dictionary = raw.get("hexes", {}) if raw.get("hexes") is Dictionary else {}
	var neighbors: Dictionary = raw.get("neighbors", {}) if raw.get("neighbors") is Dictionary else {}
	var env := MergedFuel.environment(game, view, side)
	var network: Variant = env.get("network")
	var area: Array = []
	var cells := {}
	for raw_hex: Variant in hexes.keys():
		var hex := str(raw_hex)
		var cell: Variant = hexes[raw_hex]
		if not cell is Dictionary or not bool((cell as Dictionary).get("on_map", false)):
			continue
		area.append(hex)
		var present: Variant = (cell as Dictionary).get("terrains_present", [])
		var terrains: Array = present if present is Array else []
		if terrains.is_empty():
			terrains = [str((cell as Dictionary).get("terrain", "Open"))]
		cells[hex] = {"terrainsPresent": terrains, "terrain": str((cell as Dictionary).get("terrain", "Open"))}
	var hedgehogs: Dictionary = state.get("hedgehogs", {})
	var defs: Dictionary = game.get("openingUnitDefinitions", {}) \
		if game.get("openingUnitDefinitions") is Dictionary else {}
	var stats_by_id := {}
	var raw_units: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	for raw_id: Variant in raw_units.keys():
		var unit: Dictionary = raw_units[raw_id]
		var definition: Variant = defs.get(str(unit.get("definitionId", "")), {})
		var profile: Dictionary = (definition as Dictionary).get("stats", {}) \
			if definition is Dictionary and (definition as Dictionary).get("stats") is Dictionary else {}
		if profile.is_empty():
			profile = unit.get("stats", {}) if unit.get("stats") is Dictionary else {}
		var effect := Modes.ground_mode_effect(StandardContext.mode_state(unit))
		var printed_re := float(unit.get("printedRe", 1.0))
		if printed_re <= 0.0:
			printed_re = _num(_stat(profile, "RE"))
		if printed_re <= 0.0:
			printed_re = 1.0
		var steps := printed_steps(printed_re)
		# 炮兵 AR 取印面 `artRange`，普通单位取战斗面 `attack`；两者都缺按 0（不猜）。
		var ar_value: Variant = _stat(profile, "artRange")
		if ar_value == null:
			ar_value = _stat(profile, "attack")
		var barrage_value: Variant = _stat(profile, "barrage")
		stats_by_id[str(raw_id)] = {
			"ar": int(round(_num(ar_value))),
			"canAttack": ar_value != null,
			"canBarrage": bool(effect.get("canBarrage", true)) and barrage_value != null,
			"barrage": _num(barrage_value),
			"range": int(_num(_stat(profile, "range"))),
			"printedRe": printed_re,
			"remainingSteps": maxi(0, steps - int(unit.get("stepsLost", 0))),
			"usedRe": int(unit.get("usedRe", 0)),
			"independentRe": bool(unit.get("independentRe", false)),
			"barrageFactor": float(effect.get("barrageFactor", 1.0)),
		}
	var unit_stats := func(unit: Dictionary) -> Dictionary:
		return stats_by_id.get(str(unit.get("id", "")), {})
	var features: Dictionary = options.get("features", {}) if options.get("features") is Dictionary else {}
	var edge_cb: Variant = options.get("edgeOf", null)
	var cost_cb: Variant = options.get("cost", null)
	var source_cb: Variant = options.get("isSource", null)
	var edge_of: Callable = func(_from: String, _to: String) -> Dictionary: return {}
	if edge_cb is Callable:
		edge_of = edge_cb
	var cost: Callable = func(_from: String, _to: String, _mobility: String) -> Variant: return null
	if cost_cb is Callable:
		cost = cost_cb
	var is_source: Callable = func(_hex: String, _owner: String) -> bool: return false
	if source_cb is Callable:
		is_source = source_cb
	var board_ctx := StandardContext.build_board(area, cells, neighbors, features,
		edge_of, cost,
		func(a: String, b: String) -> int: return HexGrid.distance(a, b),
		is_source)
	return {
		"state": state,
		"actor": side,
		"definitions": defs,
		"board": board_ctx,
		"unitStats": unit_stats,
		"modeState": func(unit: Dictionary) -> Dictionary: return StandardContext.mode_state(unit),
		"paymentSources": func(unit: Dictionary, amount: int, purpose: String = "barrage") -> Array:
			return FuelActions.payment_sources(_payment_context(state, network), unit, amount, purpose),
		"canUseSource": func(_side: String, unit_hex: String, source_hex: String) -> bool:
			return network.can_draw(unit_hex, source_hex, MergedFuel.DRAW_MOBILITY),
		"canUseSourceForUnit": func(_side: String, unit_hex: String, source_hex: String,
				_unit: Dictionary) -> bool:
			return network.can_draw(unit_hex, source_hex, MergedFuel.DRAW_MOBILITY),
		"barrageTable": func(id: String) -> Dictionary: return StandardContext.shared_barrage_table(id),
		"fortLevel": func(hex: String) -> int: return int(hedgehogs.get(hex, 0)),
		"facilityTargetError": func(target_kind: String, target: String, actor: String) -> Variant:
			return _port_target_error(game, target_kind, target, actor),
	}


## §10.0c 港口目标：目标格须有印面港口（`port_hex` 或 `port_capacity_t > 0`），且控制方不是本方。
## 控制方沿用 `merged_control.gd` 口径（`hexControl` → 在场地面单位 → 初设归轴心），
## `contested` 放行——双方同在的港格仍属可炮击设施。只读 `game`，绝不改判面数据。
## §18.4f：LST 港口不可被轰炸（盘面暂无 `lstPort` 数据，判据先接在链上）。
static func _port_target_error(game: Dictionary, target_kind: String, target: String,
		actor: String) -> Variant:
	if target_kind != TARGET_PORT:
		return null
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var cell: Variant = hexes.get(target) if hexes.has(target) else null
	if not cell is Dictionary:
		return {"ok": false, "message": "目标格不在合并盘面：%s" % target}
	# 港口装配一次算完（含控制方），别再单独 `control_of` 走第二遍全单位普查。
	var port := MergedPorts.port_input(game, target)
	if port.is_empty():
		return {"ok": false, "message": "目标格没有印面港口：%s" % target}
	if not Ports.port_is_bombardable(port):
		return {"ok": false, "message": "LST 港口不可被轰炸（§18.4f）：%s" % target}
	var owner := str(port.get("control", ""))
	if owner != "contested" and owner == actor:
		return {"ok": false, "message": "目标格港口属于本方，不得作为设施目标：%s" % target}
	return null


## 合并台账 `game.dumps` 是本层唯一真相（#203 起由盘面标记装配、随存档走）；
## 台账为空时才回落到标记重装配。
static func _dumps_of(game: Dictionary) -> Dictionary:
	if game.get("dumps") is Dictionary:
		return (game.get("dumps") as Dictionary).duplicate(true)
	var markers: Variant = game.get("markers", [])
	return MergedSupply.dumps(markers if markers is Array else [])


static func _payment_context(state: Dictionary, network: Variant) -> Dictionary:
	return {
		"state": state,
		"canUseSourceForUnit": func(_side: String, unit_hex: String, source_hex: String,
				_unit: Dictionary) -> bool:
			return network.can_draw(unit_hex, source_hex, MergedFuel.DRAW_MOBILITY),
	}


## §10.0/§10.1b-A 预览：只读，返回行/列/偏移/补给来源，不改任何状态。
static func preview(game: Dictionary, view: Dictionary, side: String, action: Dictionary) -> Dictionary:
	var checked := _check(game, side, action)
	if not checked.ok:
		return checked
	var target_kind := str(action.get("targetKind", COMBAT_UNITS))
	var blocked: Variant = _target_kind_refusal(target_kind)
	if blocked != null:
		return blocked
	var target := str(action.get("target", action.get("hex", "")))
	var planned := Barrage.preview(context(game, view, side), _ids(action), target,
		_options(action, target_kind))
	return planned


## §10.0/§10.0a 开火：结算在当前工作副本上，patch 回灌合并状态。带 `deferLosses` 时步损挂进
## `game.pending`，等目标方用 `barrage-resolve` 提交分配（§10.0a 选择权在目标方）。
static func fire(game: Dictionary, view: Dictionary, side: String, action: Dictionary) -> Dictionary:
	var checked := _check(game, side, action)
	if not checked.ok:
		return checked
	var target_kind := str(action.get("targetKind", COMBAT_UNITS))
	var blocked: Variant = _target_kind_refusal(target_kind)
	if blocked != null:
		return blocked
	var target := str(action.get("target", action.get("hex", "")))
	var ids := _ids(action)
	var source_id := str(action.get("source", action.get("sourceId", action.get("dumpId", ""))))
	var fired := Barrage.fire(context(game, view, side), ids, target, source_id,
		_options(action, target_kind, true))
	if not fired.ok:
		return fired
	var patch: Dictionary = fired.value.get("patch", {}) if fired.value.get("patch") is Dictionary else {}
	_write_back(game, patch, target)
	var report: Dictionary = fired.value.get("report", {}) if fired.value.get("report") is Dictionary else {}
	# §10.0a：没有待分配时（含目标方在 `losses` 里已预先分配）记 `auto`，有 pending 时指向解题动作。
	if bool(report.get("awaitingAllocation", false)):
		report["canResolve"] = true
		report["pending"] = (game.get("pending", {}) as Dictionary).duplicate(true) \
			if game.get("pending") is Dictionary else {}
		report["allocationNote"] = "步损已挂起，由目标方提交 barrage-resolve"
	elif int(report.get("stepLosses", 0)) > 0:
		report["allocatedBy"] = "auto"
		report["allocationNote"] = "目标方未开选损窗，本批按 L1 轮流扣步"
	var ledger: Dictionary = game.get(LEDGER_KEY, {}) if game.get(LEDGER_KEY) is Dictionary else {}
	var history: Array = ledger.get("history", []) if ledger.get("history") is Array else []
	var entry := {"turn": int(game.get("turn", 1)), "side": side, "target": target,
		"batteries": ids.duplicate(), "code": str(report.get("code", "")),
		"dice": (report.get("dice", []) as Array).duplicate(), "column": int(report.get("column", 0)),
		"strength": float(report.get("strength", 0.0)), "cost": int(report.get("cost", 0)),
		"source": str(report.get("source", "")), "dg": bool(report.get("dg", false)),
		"stepLosses": int(report.get("stepLosses", 0)),
		"payment": (report.get("payment", {}) as Dictionary).duplicate(true) \
			if report.get("payment") is Dictionary else {},
		"destroyed": (report.get("destroyed", []) as Array).duplicate()}
	# §19.0a：港口挨打后当场记下命中与折档容量（`game.portDamage` 已在 `_write_back` 落盘），
	# 台账与报告一致；容量消费者（海运/装卸/补给源）尚未接，先让台账可查。
	var port_after := MergedPorts.port_row(game, target)
	if not port_after.is_empty():
		entry["portHits"] = int(port_after.get("hits", 0))
		entry["portCapacityT"] = float(port_after.get("capacityT", 0.0))
		entry["portCapacitySp"] = float(port_after.get("capacitySp", 0.0))
		report["portHits"] = int(port_after.get("hits", 0))
		report["portCapacityT"] = float(port_after.get("capacityT", 0.0))
		report["portCapacitySp"] = float(port_after.get("capacitySp", 0.0))
	history.append(entry)
	ledger["history"] = history
	game[LEDGER_KEY] = ledger
	return Result.success({"target": target, "report": report})


## §10.0a 目标方选损窗（只读）：列出挂起的结算与目标格可承步的候选单位。
## 候选与 `required` 的口径与 L1 `available_target_steps`/`validate_losses` 一致：
## 目标格内 `side == enemy` 且 `combat == true` 的单位，按当前 `steps` 累加。
## 调用方须传**当前**视图（`merged_movement.apply_action` 每次都取 `state_view`）。
static func losses_preview(game: Dictionary, view: Dictionary, side: String) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var pending: Dictionary = game.get("pending", {}) if game.get("pending") is Dictionary else {}
	if str(pending.get("kind", "")) != "barrage-losses":
		return Result.failure("link:barrage-losses-none", "没有待分配的炮击损失")
	var target := str(pending.get("target", ""))
	var owner := str(pending.get("side", ""))
	var enemy := str(pending.get("enemy", owner))
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	var view_units: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	var candidates: Array = []
	var available := 0
	for raw_id: Variant in units.keys():
		var unit: Dictionary = units[raw_id]
		if str(unit.get("hex", "")) != target or str(unit.get("side", "")) != enemy:
			continue
		if not bool(unit.get("combat", false)):
			continue
		var shown: Dictionary = view_units.get(str(raw_id), {}) if view_units.get(str(raw_id)) is Dictionary else {}
		# `steps` 只在被 patch 触及过的单位上存在（`state_view` 不做归一），所以按 `state_for`
		# 同一口径现算：`printedSteps = max(1,ceil(printedRe))`，再减 `stepsLost`。
		var printed_re := float(unit.get("printedRe", shown.get("printedRe", 0.0)))
		if printed_re <= 0.0:
			printed_re = 1.0
		var steps_here: int = maxi(0, printed_steps(printed_re) \
			- int(unit.get("stepsLost", shown.get("stepsLost", 0))))
		available += steps_here
		candidates.append({"id": str(raw_id), "ref": str(unit.get("ref", "")),
			"name": str(unit.get("name", "")), "steps": steps_here,
			"printedSteps": printed_steps(printed_re)})
	return Result.success({"side": owner, "target": target, "enemy": enemy,
		"required": mini(int(pending.get("required", 0)), available),
		"requiredRaw": int(pending.get("required", 0)), "available": available,
		"code": str(pending.get("code", "")), "dg": bool(pending.get("dg", false)),
		"candidates": candidates, "canAct": owner != "" and side == owner})


## §10.0a 目标方提交损失分配：转 L1 `allocate_losses`（校验合计/单位/可用步全在 L1），
## 回灌后 `game.pending` 被清空，阶段可以继续推进。
static func losses_resolve(game: Dictionary, view: Dictionary, side: String,
		allocations: Array) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var pending: Dictionary = game.get("pending", {}) if game.get("pending") is Dictionary else {}
	if str(pending.get("kind", "")) != "barrage-losses":
		return Result.failure("link:barrage-losses-none", "没有待分配的炮击损失")
	var owner := str(pending.get("side", ""))
	if owner != "" and side != owner:
		return Result.failure("link:barrage-losses-side", "只有目标方（%s）可以分配炮击损失" % owner)
	var target := str(pending.get("target", ""))
	var applied: Dictionary = Barrage.allocate_losses(context(game, view, side), allocations, side)
	if not applied.ok:
		return applied
	var patch: Dictionary = applied.value.get("patch", {}) if applied.value.get("patch") is Dictionary else {}
	_write_back(game, patch, target)
	var report: Dictionary = applied.value.get("report", {}) if applied.value.get("report") is Dictionary else {}
	var ledger: Dictionary = game.get(LEDGER_KEY, {}) if game.get(LEDGER_KEY) is Dictionary else {}
	var history: Array = ledger.get("history", []) if ledger.get("history") is Array else []
	history.append({"kind": "barrage-losses", "turn": int(game.get("turn", 1)), "side": side,
		"target": target, "allocations": allocations.duplicate(true),
		"stepLosses": int(report.get("stepLosses", 0)),
		"destroyed": (report.get("destroyed", []) as Array).duplicate()})
	ledger["history"] = history
	game[LEDGER_KEY] = ledger
	return Result.success({"target": target, "report": report})


## 炮击窗口检查（阶段 / 行动方 / 挂起结算），`_check` 与只读清单入口共用同一口径。
static func _window_check(game: Dictionary, side: String) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var actor := MergedCampaign.phase_actor(game)
	if actor == "" or actor != side:
		return Result.failure("link:action-actor", "当前阶段须由 %s 行动" % (actor if actor != "" else "行动方"))
	# 有未完成结算（如 `barrage-losses`，由 §10.0a 选损窗 `losses_resolve` 清掉）就先拦住，先清待办再开火。
	var waiting: Variant = game.get("pending", {})
	if waiting is Dictionary and not (waiting as Dictionary).is_empty():
		return Result.failure("link:barrage-pending", "先完成当前结算（%s）" % str((waiting as Dictionary).get("kind", "")))
	var cursor: Dictionary = game.get("cursor", {}) if game.get("cursor") is Dictionary else {}
	if not (str(cursor.get("phase", "")) in [Phase.REACTION, Phase.COMBAT, Phase.EXPLOITATION]):
		return Result.failure("link:barrage-window", "炮击只在反应/战斗/进击阶段")
	return Result.success({})


static func _check(game: Dictionary, side: String, action: Dictionary) -> Dictionary:
	var window := _window_check(game, side)
	if not window.ok:
		return window
	if int(action.get("shells", 0)) > 0:
		# §1.7/§21.10 补给缓存在合并层没有台账，宁可回绝也不静默按 0 抵扣。
		return Result.failure("link:barrage-supply", "补给缓存（§1.7/§21.10）台账未接线")
	if _ids(action).is_empty():
		return Result.failure("link:barrage-battery", "请选择本方炮兵")
	if str(action.get("target", action.get("hex", ""))) == "":
		return Result.failure("link:barrage-target", "请选择目标格")
	return Result.success({})


## 设施目标按类别先挡：`trainbusting` 是 §14.8 的空中任务（炮兵不得执行）。
## 其它类别（`airbase`/`port`）交给 L1 判（`series:barrage-target`）；港口另经
## `context.facilityTargetError` 回调确认印面港口与控制方（见 `_port_target_error`）。
static func _target_kind_refusal(target_kind: String) -> Variant:
	if AIR_MISSION_TARGETS.has(target_kind):
		return Result.failure("link:barrage-air-mission",
			"运输破坏（§14.8）是空中任务，炮兵不得执行：合并层暂未接空军任务子链")
	return null


static func _ids(action: Dictionary) -> Array:
	var raw: Variant = action.get("unitIds", action.get("batteries", []))
	if raw is Array:
		return (raw as Array).duplicate()
	var single := str(action.get("unitId", ""))
	return [single] if single != "" else []


## 透传给 L1 的选项。`shells` 一律不透传（要 `supplyCaches` 台账，§1.7/§21.10 未建，
## 在 `_check` 里按 `link:barrage-supply` 回绝）；`deferLosses` 只给 `fire`，把步损挂进 `pending`
## 交给目标方的选损窗（`barrage-losses`/`barrage-resolve`）。
static func _options(action: Dictionary, target_kind: String, allow_defer := false) -> Dictionary:
	var options: Dictionary = {"targetKind": target_kind}
	for key: String in ["batteries", "artilleryFactors", "losses"]:
		if action.has(key):
			options[key] = action[key]
	if allow_defer and bool(action.get("deferLosses", false)):
		options["deferLosses"] = true
	return options


## patch → 合并状态。只写盘面真实字段：单位回灌 `steps/stepsLost/mode/disorganized/usedRe`，
## 消灭件进 `deadPile` 并从 `units` 摘除；`dumps`/`pending`/`rng`/`deadPile` 走 stateSets；
## `barraged`/`spent` 进 `barrage` 台账（与 L1 同名键）。
## 飞机不在 `game.units`（在 `game.aircraft`），按 §14.1b 只回灌 `steps/stepsLost/reduced` 三键，
## 不把 `state_for` 补的 `kind/combat/printedRe/printedSteps` 等派生字段写进存档。
static func _write_back(game: Dictionary, patch: Dictionary, target: String) -> void:
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	var aircraft: Dictionary = game.get("aircraft", {}) if game.get("aircraft") is Dictionary else {}
	var upserts: Dictionary = patch.get("unitUpserts", {}) if patch.get("unitUpserts") is Dictionary else {}
	for raw_id: Variant in upserts.keys():
		var id := str(raw_id)
		var row: Dictionary = upserts[raw_id]
		if units.has(id) and units[id] is Dictionary:
			var piece: Dictionary = units[id]
			for key: String in ["steps", "stepsLost", "mode", "disorganized", "usedRe", "reduced"]:
				if row.has(key):
					piece[key] = row[key]
			if row.get("disorganized") == true:
				piece["exploit"] = false
			continue
		if aircraft.has(id) and aircraft[id] is Dictionary:
			var plane: Dictionary = aircraft[id]
			for key: String in ["steps", "stepsLost", "reduced"]:
				if row.has(key):
					plane[key] = row[key]
	var removes: Array = patch.get("unitRemoves", []) if patch.get("unitRemoves") is Array else []
	for raw_id: Variant in removes:
		var killed := str(raw_id)
		if units.has(killed):
			units.erase(killed)
		elif aircraft.has(killed):
			aircraft.erase(killed)
	game["units"] = units
	game["aircraft"] = aircraft
	var sets: Dictionary = patch.get("stateSets", {}) if patch.get("stateSets") is Dictionary else {}
	# §10.0 轰炸费用从补给站扣：L1 把扣账放在 `dumpUpserts`/`dumpRemoves`（不是 stateSets），
	# 这里必须逐行回灌，否则付款不落账（同一站可无限次放炮）。
	var dump_upserts: Dictionary = patch.get("dumpUpserts", {}) \
		if patch.get("dumpUpserts") is Dictionary else {}
	var dumps: Dictionary = game.get("dumps", {}) if game.get("dumps") is Dictionary else {}
	for raw_id: Variant in dump_upserts.keys():
		var id := str(raw_id)
		var row: Dictionary = (dump_upserts[raw_id] as Dictionary).duplicate(true)
		if dumps.has(id) and dumps[id] is Dictionary:
			(dumps[id] as Dictionary).merge(row, true)
		else:
			dumps[id] = row
	var dump_removes: Array = patch.get("dumpRemoves", []) if patch.get("dumpRemoves") is Array else []
	for raw_id: Variant in dump_removes:
		dumps.erase(str(raw_id))
	game["dumps"] = dumps
	if sets.get("dumps") is Dictionary:
		game["dumps"] = (sets.get("dumps") as Dictionary).duplicate(true)
	if sets.get("rng") is Dictionary:
		game["rng"] = (sets.get("rng") as Dictionary).duplicate(true)
	if sets.get("pending") is Dictionary:
		game["pending"] = (sets.get("pending") as Dictionary).duplicate(true)
	if sets.get("deadPile") is Array:
		# 死堆条目要与合并层其它入堆路径同形（超堆叠/到达撤编都带 `source/date/note`），
		# 否则按 `source` 分组的下游（投影、胜负台账）会漏掉炮击损失。
		var normalized: Array = []
		for raw_dead: Variant in (sets.get("deadPile") as Array):
			if not raw_dead is Dictionary:
				continue
			var row: Dictionary = (raw_dead as Dictionary).duplicate(true)
			if not row.has("source"):
				row["source"] = "link:barrage"
				row["note"] = "§10.0a 炮击损失"
				row["date"] = str(game.get("date", ""))
				row["hex"] = ""
			if str(row.get("kind", "")) == "aircraft":
				# 飞机入堆同样只留印面字段：`_merge_aircraft_units` 补的派生键是 state 用的，
				# 写进存档会与其它入堆路径的条目形状打架（`status` 也要从 on-map 改成 dead）。
				row["status"] = "dead"
				for key: String in ["combat", "printedRe", "printedSteps", "usedRe",
						"independentRe", "formation"]:
					row.erase(key)
			normalized.append(row)
		game["deadPile"] = normalized
	_write_facility_ledgers(game, sets)
	var ledger: Dictionary = game.get(LEDGER_KEY, {}) if game.get(LEDGER_KEY) is Dictionary else {}
	if sets.get("barraged") is Dictionary:
		ledger["barraged"] = (sets.get("barraged") as Dictionary).duplicate(true)
	if sets.get("spent") is Dictionary:
		ledger["spent"] = (sets.get("spent") as Dictionary).duplicate(true)
	game[LEDGER_KEY] = ledger
	var logs: Array = game.get("historyLog", []) if game.get("historyLog") is Array else []
	var patch_logs: Array = patch.get("logs", []) if patch.get("logs") is Array else []
	for raw: Variant in patch_logs:
		logs.append({"turn": int(game.get("turn", 1)),
			"phasing": str(game.get("cursor", {}).get("phasing", "") if game.get("cursor") is Dictionary else ""),
			"phase": str(game.get("cursor", {}).get("phase", "") if game.get("cursor") is Dictionary else ""),
			"kind": "barrage", "text": str(raw)})
	game["historyLog"] = logs


## §10.0c 设施轰炸的台账回灌：L1 只产 `airBases`（摊平数组）/`markers`/`portDamage`/`supplyCaches`。
## `airBases` 必须按 `hex` 并回 `game.airBases` 的字典条目，保留 `markerId`/`ref`（UI 与存档要）——
## 直接整表替换会把标记引用丢光，同一基地再来一炮就找不到原标记。
static func _write_facility_ledgers(game: Dictionary, sets: Dictionary) -> void:
	if sets.get("airBases") is Array:
		var merged := {}
		var previous: Dictionary = game.get("airBases", {}) if game.get("airBases") is Dictionary else {}
		for raw: Variant in (sets.get("airBases") as Array):
			if not raw is Dictionary:
				continue
			var row: Dictionary = raw
			var hex := str(row.get("hex", ""))
			if hex == "":
				continue
			var prev: Dictionary = (previous.get(hex, {}) as Dictionary).duplicate(true) \
				if previous.get(hex) is Dictionary else {}
			prev["side"] = str(row.get("side", prev.get("side", "")))
			prev["level"] = int(row.get("level", prev.get("level", 1)))
			merged[hex] = prev
		game["airBases"] = merged
	if sets.get("markers") is Array:
		game["markers"] = (sets.get("markers") as Array).duplicate(true)
	if sets.get("portDamage") is Dictionary:
		game["portDamage"] = (sets.get("portDamage") as Dictionary).duplicate(true)
	if sets.get("supplyCaches") is Dictionary:
		game["supplyCaches"] = (sets.get("supplyCaches") as Dictionary).duplicate(true)


## 当前阶段已轰过的目标格（只读，供共享 UI 置灰）：键形同 L1 `barrage_actions.gd::hex_key`。
static func barraged_hexes(game: Dictionary) -> Array:
	var ledger: Dictionary = game.get(LEDGER_KEY, {}) if game.get(LEDGER_KEY) is Dictionary else {}
	var barraged: Dictionary = ledger.get("barraged", {}) if ledger.get("barraged") is Dictionary else {}
	var out: Array = []
	for raw_key: Variant in barraged.keys():
		var parts := str(raw_key).split(":")
		if parts.size() == 4:
			out.append(parts[3])
	return out


## §10.0/§10.1a 炮兵可选清单（只读，视图入口用）：本方在盘、印面有轰炸值（`barrage > 0`）的炮兵逐门列出，
## 按「本阶段已行动 / 当前模式不可炮击 / 没有射程」标出不能开火的原因，`ready=true` 的可直接选来炮击。
## 每行 `{id, hex, ref, name, barrage, range, ready, reason, message}`。窗口判定与 `preview`/`fire` 同口径。
static func batteries(game: Dictionary, view: Dictionary, side: String) -> Dictionary:
	var window := _window_check(game, side)
	if not window.ok:
		return window
	var ctx := context(game, view, side)
	return Result.success({"side": side, "batteries": _battery_rows(ctx, side)})


## 炮兵清单本体：判据取自 `context` 的 `unitStats`（与 L1 `_battery_plan` 同一份 `barrage`/`range`/`canBarrage`），
## 台帐 `spent` 与 L1 同键；非炮兵（无轰炸值）不进清单。
static func _battery_rows(ctx: Dictionary, side: String) -> Array:
	var state: Dictionary = ctx.get("state", {}) if ctx.get("state") is Dictionary else {}
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var spent: Dictionary = state.get("spent", {}) if state.get("spent") is Dictionary else {}
	var stats_cb: Variant = ctx.get("unitStats", null)
	var out: Array = []
	for raw_id: Variant in units.keys():
		var raw_unit: Variant = units[raw_id]
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		var id := str(raw_id)
		if str(unit.get("side", "")) != side or not bool(unit.get("combat", false)) \
				or str(unit.get("hex", "")) == "":
			continue
		var stats: Dictionary = {}
		if stats_cb is Callable and (stats_cb as Callable).is_valid():
			var got: Variant = (stats_cb as Callable).call(unit)
			if got is Dictionary:
				stats = got
		var printed := float(stats.get("barrage", 0.0))
		if printed <= 0.0:
			continue
		var reach := int(stats.get("range", 0))
		var reason := ""
		var message := ""
		if spent.has(id):
			reason = "link:barrage-spent"
			message = "本阶段已行动"
		elif not bool(stats.get("canBarrage", true)):
			reason = "link:barrage-battery"
			message = "当前模式不可炮击"
		elif reach < 1:
			reason = "link:barrage-range"
			message = "没有射程"
		out.append({"id": id, "hex": str(unit.get("hex", "")), "ref": str(unit.get("ref", "")),
			"name": str(unit.get("name", "")), "barrage": printed, "range": reach,
			"ready": reason == "", "reason": reason, "message": message})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a.get("hex", "")) != str(b.get("hex", "")):
			return str(a.get("hex", "")) < str(b.get("hex", ""))
		return str(a.get("id", "")) < str(b.get("id", "")))
	return out


## §10.0/§10.0c/§10.1a 炮击目标格（只读）：给定本方炮兵，列出射程内且 `Barrage.preview` 判过可打的敌方格——
## 战斗单位格（combat-units）、敌方空军基地（airbase）、敌方/争夺中港口（port）。每行
## `{hex, kind, defenders?, strength, initialColumn, column, cost, sources, hasSpotter, facility}`；
## 判据全在 L1 `preview`，本函数只做射程预筛与去重（已轰格由 L1 `barrage-hex` 回绝，不进清单；
## 费用 > 0 却拿不到付款来源的也不进——开火必被 `barrage-supply` 拒）。
static func targets(game: Dictionary, view: Dictionary, side: String, ids: Array) -> Dictionary:
	var window := _window_check(game, side)
	if not window.ok:
		return window
	if ids.is_empty():
		return Result.failure("link:barrage-battery", "请选择本方炮兵")
	var ctx := context(game, view, side)
	var state: Dictionary = ctx.get("state", {}) if ctx.get("state") is Dictionary else {}
	var rows := _battery_rows(ctx, side)
	var ready := {}
	for raw: Variant in rows:
		if raw is Dictionary and bool((raw as Dictionary).get("ready", false)):
			ready[str((raw as Dictionary).get("id", ""))] = raw
	# 先验参战炮兵：不可开火的按清单同一原因拒绝（不静默给空表）。
	var reach_by_hex := {}
	for raw_id: Variant in ids:
		var id := str(raw_id)
		if not ready.has(id):
			for raw: Variant in rows:
				if raw is Dictionary and str((raw as Dictionary).get("id", "")) == id:
					return Result.failure(str((raw as Dictionary).get("reason", "link:barrage-battery")),
						str((raw as Dictionary).get("message", "该炮兵此刻不可炮击")))
			return Result.failure("link:barrage-battery", "只能选择本方在盘的炮兵：%s" % id)
		var row: Dictionary = ready[id]
		var at_hex := str(row.get("hex", ""))
		var range_value := int(row.get("range", 0))
		if not reach_by_hex.has(at_hex) or int(reach_by_hex[at_hex]) < range_value:
			reach_by_hex[at_hex] = range_value
	var in_reach := func(hex: String) -> bool:
		for raw_hex: Variant in reach_by_hex.keys():
			var distance := HexGrid.distance(str(raw_hex), hex)
			if distance >= 0 and distance <= int(reach_by_hex[raw_hex]):
				return true
		return false
	var candidates: Array = []
	var seen := {}
	var enemy_at := {}
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_id: Variant in units.keys():
		var raw_unit: Variant = units[raw_id]
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) == side or not bool(unit.get("combat", false)):
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or not in_reach.call(hex):
			continue
		enemy_at[hex] = int(enemy_at.get(hex, 0)) + 1
		if not seen.has("combat-units|" + hex):
			seen["combat-units|" + hex] = true
			candidates.append({"hex": hex, "kind": COMBAT_UNITS})
	var bases: Array = state.get("airBases", []) if state.get("airBases") is Array else []
	for raw_base: Variant in bases:
		if not raw_base is Dictionary:
			continue
		var base: Dictionary = raw_base
		var hex := str(base.get("hex", ""))
		if str(base.get("side", "")) == side or int(base.get("level", 0)) <= 0:
			continue
		if hex == "" or not in_reach.call(hex) or seen.has("airbase|" + hex):
			continue
		seen["airbase|" + hex] = true
		candidates.append({"hex": hex, "kind": TARGET_AIRBASE})
	for raw_port: Variant in MergedPorts.ports_of(game):
		if not raw_port is Dictionary:
			continue
		var port: Dictionary = raw_port
		var hex := str(port.get("hex", ""))
		if hex == "" or str(port.get("control", "")) == side or not bool(port.get("bombardable", false)):
			continue
		if not in_reach.call(hex) or seen.has("port|" + hex):
			continue
		seen["port|" + hex] = true
		candidates.append({"hex": hex, "kind": TARGET_PORT})
	var out: Array = []
	for raw_cand: Variant in candidates:
		var cand: Dictionary = raw_cand
		var hex := str(cand.get("hex", ""))
		var kind := str(cand.get("kind", COMBAT_UNITS))
		var planned: Dictionary = Barrage.preview(ctx, ids, hex, {"targetKind": kind})
		if not planned.ok:
			continue
		var value: Dictionary = planned.value if planned.value is Dictionary else {}
		var source_rows: Array = value.get("sources", []) if value.get("sources") is Array else []
		# 费用 > 0 却没有可用付款来源时开火必被 `barrage-supply` 拒，不算可炮击目标（费用 0 不需要来源）。
		if int(value.get("cost", 0)) > 0 and source_rows.is_empty():
			continue
		var row := {"hex": hex, "kind": kind,
			"strength": float(value.get("strength", 0.0)),
			"initialColumn": int(value.get("initialColumn", 0)),
			"column": int(value.get("column", 0)),
			"shiftSum": int(value.get("shiftSum", 0)),
			"cost": int(value.get("cost", 0)),
			"sources": source_rows.size(),
			"hasSpotter": bool(value.get("hasSpotter", false)),
			"facility": bool(value.get("facility", false))}
		if kind == COMBAT_UNITS:
			row["defenders"] = int(enemy_at.get(hex, 0))
		out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a.get("hex", "")) != str(b.get("hex", "")):
			return str(a.get("hex", "")) < str(b.get("hex", ""))
		return str(a.get("kind", "")) < str(b.get("kind", "")))
	return Result.success({"side": side, "targets": out})