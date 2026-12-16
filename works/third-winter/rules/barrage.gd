extends RefCounted

## 第三冬地面炮兵轰炸（OCS 10.0 / TTW 2.2f）。
## 移植自 games/third-winter/src/match/scorpion-barrage.ts 的普通地面炮兵轰炸路径：
## `declare-artillery-barrage` / `choose-barrage-terrain` / `assign-barrage-loss` 三个动作。
## 本切片提供地面轰炸动作；设施轰炸表的读取与掷骰入口供 AirBarrage 的空军基地轰炸/运输破坏复用。
## 不含：空中轰炸（scorpion-air-barrage.ts）。TTW 3.4a 方面军炮兵弹幕标记的免费齐射走
## `declare_free_volley`（免补给、由专规豁免火炮阶段窗口），标记本身在 `front_barrage_markers.gd`。

const Result := preload("res://scripts/core/result.gd")
const GroundActivity := preload("res://scripts/rules/series/ground_activity.gd")
const Reroll := preload("res://works/third-winter/rules/reroll.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const CombatTerrain := preload("res://works/third-winter/rules/combat_terrain.gd")
const SpPayment := preload("res://works/third-winter/rules/sp_payment.gd")
const StepLoss := preload("res://scripts/rules/series/step_loss.gd")
const CombatLosses := preload("res://works/third-winter/rules/combat_losses.gd")
const Stacking := preload("res://works/third-winter/rules/stacking.gd")
const GroundModeActions := preload("res://works/third-winter/rules/ground_mode_actions.gd")
const SeriesArtillery := preload("res://scripts/rules/series/artillery.gd")
const SeriesBarrage := preload("res://scripts/rules/series/barrage.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const TableLoader := preload("res://scripts/rules/series/table_loader.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")

const SERIES_TABLE_DIR_REL := "scripts/rules/series/data/tables"
const BARRAGE_RULE := "OCS v4.3 §10.0"
const FACILITY_RULE := "OCS v4.3 §10.0c"
## OCS v4.3 通规：地面炮兵可在反应 / 战斗 / 追击阶段开火（series fire-timing.ts）。
const ARTILLERY_PHASES := ["reaction", "combat", "exploitation"]


# ---------- 公开入口 ----------

## 与 src/match/scorpion-barrage.ts `applyScorpionBarrage` 对齐。
## 成功返回 Result.success(新状态字典)；拒绝返回 Result.failure(errorCode, errorMessage)。
static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var action_type := str(action.get("type", ""))
	match action_type:
		"declare-artillery-barrage":
			return _declare(state, actor, action, data)
		"choose-barrage-terrain", "assign-barrage-loss":
			return _respond(state, actor, action, data)
		_:
			return Result.failure("barrage_unsupported", "该轰炸动作尚未接入本切片")


## src/match/scorpion-barrage.ts `targetUnits`：目标格内本方指定阵营的战斗算子。
static func target_units(state: Dictionary, side: String, at: String) -> Array:
	var result: Array = []
	for unit_id: String in state.get("units", {}):
		var unit: Dictionary = state.units[unit_id]
		if unit.get("combat") == true and str(unit.get("side")) == side and str(unit.get("hex")) == at:
			result.append([unit_id, unit])
	return result


## 只读预览：复用声明资格核查与齐射强度/列位/费用计算，供菜单草案列出合格炮兵与费用；不改盘面。
static func volley_preview(state: Dictionary, actor: String, action: Dictionary, data: Dictionary,
		free: bool = false) -> Dictionary:
	var fired: Array = _phase_battery_history(state)
	var target := _hex_id(str(action.get("target", "")))
	return _prepare_barrage(state, actor, action, data, fired, target, {"free": free})


## OCS 10.0b 正确的观察员：相邻、本方、战斗单位、未装载于登陆艇。
## 邻接关系由地图邻接表给出，判定本身交给通规轰炸模块。
static func has_spotter(state: Dictionary, side: String, target: String, data: Dictionary) -> bool:
	var graph: Dictionary = data.view.get("mapGraph", {})
	var near: Array = graph.get("neighbors", {}).get(target, [])
	for unit_id: String in state.get("units", {}):
		var unit: Dictionary = state.units[unit_id]
		if SeriesBarrage.is_correct_spotter({
				"side": str(unit.get("side", "")), "friendly_side": side,
				"hex": str(unit.get("hex", "")), "adjacent_hexes": near,
				"is_combat": unit.get("combat") == true,
				"loaded_on_landing_craft": unit.get("loadedOnLandingCraft") == true}):
			return true
	return false


# ---------- 声明轰炸 ----------

static func _declare(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase"))
	var defender := "soviet" if actor == "axis" else "axis"
	var target := _hex_id(str(action.get("target", "")))
	if target == "":
		return Result.failure("barrage_target", "轰炸目标格号无效")
	var target_exists := target_units(state, defender, target).size() > 0
	var busy: bool = state.get("barrage") != null or state.get("combat") != null \
		or (state.get("combatTargets", []) as Array).size() > 0
	var regular: Dictionary = _regular_targets(state)
	if busy or _acting_side(cursor) != actor or not _allows_source(phase, "artillery") \
		or not _map_has_hex(data, target) or not target_exists or regular.has(target):
		return Result.failure("barrage_phase", "炮兵每阶段只能在常规战斗前轰炸一次敌方目标")
	# OCS 5.11 / assertScorpionMovementEnd：非战斗阶段收口前先核堆叠（环形工事核查 08 无环形工事）。
	if phase != "combat":
		var stacked := Stacking.assert_phase_stacking(state, actor)
		if not stacked.ok:
			return stacked
	var fired: Array = _phase_battery_history(state)
	var prepared := _prepare_barrage(state, actor, action, data, fired, target)
	if not prepared.ok:
		return prepared
	var barrage: Dictionary = prepared.value
	var cost := int(barrage.get("cost", 0))
	var batteries: Array = barrage.get("batteries", [])
	var supply: Dictionary = action.get("supply", {})
	var payments: Array = supply.get("payments", [])
	var total := _total_tokens(payments)
	var dump_ids := {}
	for row: Dictionary in payments:
		dump_ids[str(row.get("dumpId", ""))] = true
	var direct_multi: bool = str(supply.get("kind")) == "direct" and batteries.size() > 1 \
		and dump_ids.size() != 1
	if total != cost or direct_multi:
		return Result.failure("barrage_supply", "初始列位费用须经共同 HQ 或同一个补给站支付")
	var ledger := SpPayment.new(state, actor, data)
	var method := {}
	if str(supply.get("kind")) == "hq":
		method = {"headquartersId": str(supply.get("hqId", ""))}
	var permitted := func(row: Dictionary) -> bool:
		var dump_id := str(row.get("dumpId", ""))
		for battery: Dictionary in batteries:
			var unit: Dictionary = state.get("units", {}).get(str(battery.get("unitId", "")), {})
			if not ledger.can_use(unit, dump_id, method):
				return false
		return true
	var spent := ledger.spend(payments, permitted)
	if not spent.ok:
		return Result.failure("barrage_supply", str(spent.get("errorMessage", "")))
	var settled: Dictionary = ledger.settle(state.get("units", {}))
	var paid := state.duplicate(true)
	paid.units = settled.units
	paid.dumps = settled.dumps
	paid.barrage = barrage
	return Result.success(paid)


## src/match/scorpion-barrage.ts `prepareBarrage`：资格核查、齐射强度合计与列位/费用。
static func _prepare_barrage(state: Dictionary, actor: String, action: Dictionary, data: Dictionary,
		fired: Array, target: String, options: Dictionary = {}) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase"))
	var activity := _activity(state)
	var volley_batteries: Array = action.get("batteries", [])
	if volley_batteries.is_empty():
		return Result.failure("barrage_battery", "选择一枚或多枚不同的炮兵算子")
	var ids := {}
	for battery: Dictionary in volley_batteries:
		var bid := str(battery.get("unitId", ""))
		if ids.has(bid):
			return Result.failure("barrage_battery", "炮兵算子不得重复选择")
		ids[bid] = true
	var facts: Array = []
	var modes := SeriesRules.implementation(data, SeriesRules.GROUND_MODES)
	for battery: Dictionary in volley_batteries:
		var bid := str(battery.get("unitId", ""))
		var unit: Dictionary = state.get("units", {}).get(bid, {})
		var face: Variant = SeriesArtillery.barrage_face(unit)
		var mode: Dictionary = modes.ground_mode_effect(CombatTerrain._ground_state(unit))
		var eligible: bool = not unit.is_empty() and str(unit.get("side")) == actor \
			and SeriesArtillery.can_barrage(unit, mode) \
			and int(face.get("strength", 0)) > 0 and int(face.get("range", 0)) > 0 \
			and str(unit.get("hex")) != target \
			and _hex_distance(str(unit.get("hex")), target) <= int(face.get("range"))
		# 阶段资格：反应阶段须已释放；追击阶段未释放时须为 exploit 且非空运；移动面/混乱不得轰炸。
		if phase == "reaction" and unit.get("released") != true:
			eligible = false
		if phase == "exploitation" and unit.get("released") != true \
			and (unit.get("exploit") != true or activity.airlifted.has(bid)):
			eligible = false
		if phase == "movement" and (unit.get("moveMode") == true or unit.get("disorganized") == true):
			eligible = false
		if not eligible:
			return Result.failure("barrage_battery", "选择射程内合格的炮兵算子")
		var used_re := 0
		for fb: Dictionary in fired:
			if str(fb.get("unitId")) == bid:
				used_re += int(fb.get("re", 0))
		facts.append({
			"id": bid, "strength": int(face.get("strength", 0)),
			"printedRe": float(unit.get("printedRe", 0.0)),
			"independentRe": face.get("independentRe") == true,
			"remainingSteps": StepLoss.remaining(unit), "usedRe": used_re,
			"barrageFactor": float(mode.get("barrageFactor", 1)),
			"firingRe": battery.get("re"),
			"firingFactors": battery.get("factors"),
		})
	var volley := _volley_strength(facts, {
		"artilleryFactors": SeriesRules.options(data).get("artilleryFactors", false) == true})
	if not volley.ok:
		return volley
	var strength: float = volley.value.strength
	var batteries: Array = []
	for fired_battery: Dictionary in volley.value.batteries:
		var entry := {"unitId": fired_battery.get("id"), "re": fired_battery.get("re")}
		if fired_battery.get("factors") != null:
			entry["factors"] = int(fired_battery.get("factors"))
		batteries.append(entry)
	# OCS 10.0e：每格每阶段一次、同类型、阶段门槛与最低轰炸值统一交给通规模块把关。
	var spotter := has_spotter(state, actor, target, data)
	var gate := SeriesBarrage.can_barrage({
		"kind": "artillery", "phase": phase, "total_value": strength,
		"kinds": ["artillery"], "has_spotter": spotter,
		"hex_already_barraged": _regular_targets(state).has(target),
		"phase_exempt": options.get("free") == true,
	})
	if not gate.get("ok", false):
		return Result.failure("barrage_phase",
			"轰炸资格不满足（%s）：%s" % [str(gate.get("rule", "")), str(gate.get("reason", ""))])
	var table := _table(data)
	var column := _barrage_column(table, strength)
	if not column.ok:
		return column
	var hedgehog := _hedgehog_level(state, target)
	if hedgehog < 0 or hedgehog > 4:
		return Result.failure("barrage_battery", "环形工事等级无效")
	var barrage := {
		"target": target, "defender": "soviet" if actor == "axis" else "axis",
		"batteries": batteries, "strength": strength,
		"initialColumn": column.value.initialColumn, "cost": column.value.cost,
		"hedgehog": hedgehog,
	}
	return Result.success(barrage)


## TTW 3.4a — 方面军炮兵弹幕标记驱动的**免费**齐射：专规明令「There is no supply cost for this
## Barrage」，且该环节属移动阶段收尾的空军/海军轰炸环节，通规 10.0e-D 的火炮阶段窗口被专规开口子。
## 其余全部照通规：射程/最低轰炸值/每格每阶段一次/同类型齐射/混编禁止。标记与轮转由
## `front_barrage_markers.gd` 负责，这里只认 `front` 号以便轮次台账归属。
static func declare_free_volley(state: Dictionary, actor: String, action: Dictionary, data: Dictionary,
		scope: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if _acting_side(cursor) != actor:
		return Result.failure("barrage_phase", "只能由当前行动方轰炸")
	var target := _hex_id(str(action.get("target", "")))
	if target == "":
		return Result.failure("barrage_target", "轰炸目标格号无效")
	var busy: bool = state.get("barrage") != null or state.get("combat") != null \
		or (state.get("combatTargets", []) as Array).size() > 0
	if busy:
		return Result.failure("barrage_pending", "先结算当前轰炸或战斗")
	if not _map_has_hex(data, target):
		return Result.failure("barrage_target", "目标格不在图上")
	var defender := "soviet" if actor == "axis" else "axis"
	if target_units(state, defender, target).is_empty():
		return Result.failure("barrage_target", "轰炸目标须有敌方战斗单位")
	var fired: Array = _phase_battery_history(state)
	var prepared := _prepare_barrage(state, actor, action, data, fired, target,
		{"free": true, "front": int(scope.get("front", 0))})
	if not prepared.ok:
		return prepared
	var barrage: Dictionary = prepared.value
	barrage["cost"] = 0
	barrage["free"] = true
	barrage["front"] = int(scope.get("front", 0))
	var free := state.duplicate(true)
	free.barrage = barrage
	return Result.success(free)


## 本环节该方面军标记已经炸过的格（含正在结算的一发）。
static func front_targets(state: Dictionary) -> Array:
	var targets: Array = []
	for entry: Dictionary in _phase_barrages(state):
		if entry.get("front") == null:
			continue
		var at := str(entry.get("target", ""))
		if not targets.has(at):
			targets.append(at)
	if state.get("barrage") is Dictionary and state.barrage.get("front") != null:
		var flying := str(state.barrage.get("target", ""))
		if not targets.has(flying):
			targets.append(flying)
	return targets


# ---------- 被轰炸方应答 ----------

static func _respond(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var barrage: Variant = state.get("barrage")
	if barrage == null or str(actor) != str(barrage.get("defender")):
		return Result.failure("barrage_pending", "由被轰炸方应答本次轰炸")
	var action_type := str(action.get("type"))
	if action_type == "choose-barrage-terrain":
		if barrage.get("roll") != null:
			return Result.failure("barrage_terrain", "轰炸地形已经结算")
		return _settle_terrain(state, actor, barrage, str(action.get("terrain", "")), data)
	return _assign_loss(state, actor, barrage, action, data)


## src/match/scorpion-barrage.ts `settleTerrain`：掷轰炸表、定损失、写轰炸历史。
static func _settle_terrain(state: Dictionary, actor: String, barrage: Dictionary, terrain: String,
		data: Dictionary) -> Dictionary:
	var graph: Dictionary = data.view.get("mapGraph", {})
	var target := str(barrage.get("target", ""))
	var hex_terrains: Array = graph.get("terrains", {}).get(target, [])
	if not hex_terrains.has(terrain):
		return Result.failure("barrage_terrain", "选择目标格内印刷的地形")
	var defenders := target_units(state, actor, target)
	var density_units: Array = []
	for entry: Array in defenders:
		var unit: Dictionary = entry[1]
		density_units.append({"re": float(unit.get("printedRe", 0)) - float(unit.get("stepsLost", 0)),
			"formation": str(unit.get("formation", "")),
			"multiStep": int(unit.get("printedSteps", 0)) > 1})
	var density := _barrage_density(density_units)
	var attacker := "soviet" if actor == "axis" else "axis"
	var spotter := has_spotter(state, attacker, target, data)
	var table := _table(data)
	var category := CombatTerrain.combat_terrain_category(terrain)
	var tank_buster: bool = barrage.get("air") is Dictionary \
		and (barrage.get("air", {}) as Dictionary).get("tankBuster") == true
	var rolled := _roll_ground_barrage(table, int(barrage.get("initialColumn", 0)), {
		"density": density, "hedgehog": int(barrage.get("hedgehog", 0)), "terrain": category,
		"spotter": spotter, "air": barrage.get("air"), "dieModifier": 1 if tank_buster else 0,
		"resultOverrides": {"[1/2]": "1", "1/2": "1", "2": "1", "3": "1"} if tank_buster else null,
	}, state.get("rng", {}), target, data.get("_reroll_probe"))
	if not rolled.ok:
		return rolled
	var roll: Dictionary = rolled.value.roll
	var units: Dictionary = state.units.duplicate(true)
	if roll.get("disorganize") == true:
		_disorganize(units, target, actor)
	var remaining_total := 0
	for entry: Array in defenders:
		remaining_total += StepLoss.remaining(entry[1])
	var losses_due := mini(int(roll.get("loss", 0)), remaining_total)
	var result: Dictionary = barrage.duplicate(true)
	result["roll"] = roll
	result["lossesDue"] = losses_due
	if tank_buster and losses_due > 0:
		var strongest := -1
		var candidates: Array = []
		for entry: Array in defenders:
			var unit: Dictionary = entry[1]
			if str(unit.get("combatClass", "other")) == "other":
				continue
			var strength := _combat_mode_strength(unit, data)
			if strength > strongest:
				strongest = strength
				candidates = [str(entry[0])]
			elif strength == strongest:
				candidates.append(str(entry[0]))
		if not candidates.is_empty():
			result["lossCandidates"] = candidates
		else:
			result["lossCandidates"] = []
	# lossCandidates 仅空中 tank-buster 产生；地面轰炸不筛选候选单位。
	var cursor: Dictionary = state.get("cursor", {})
	var history: Array = state.get("barrageHistory", []).duplicate()
	var record: Dictionary = result.duplicate(true)
	record["turn"] = int(cursor.get("turn", 0))
	record["phasing"] = str(cursor.get("phasing", ""))
	record["phase"] = str(cursor.get("phase", ""))
	record["terrain"] = terrain
	history.append(record)
	var settled := state.duplicate(true)
	settled.units = units
	settled.rng = rolled.value.rng
	settled.barrage = result
	settled.barrageHistory = history
	if losses_due > 0:
		return Result.success(settled)
	return Result.success(_finish_barrage(settled))


## src/match/scorpion-barrage.ts `assign-barrage-loss` 分支：分配校验后走 step_loss 落地。
static func _assign_loss(state: Dictionary, actor: String, barrage: Dictionary, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var losses_due: Variant = barrage.get("lossesDue")
	var allocation: Array = action.get("allocation", [])
	var ids := {}
	var total := 0
	for row: Dictionary in allocation:
		var uid := str(row.get("unitId", ""))
		if ids.has(uid):
			return Result.failure("barrage_allocation", "同一单位不得重复分配")
		ids[uid] = true
		total += int(row.get("steps", 0))
	if losses_due == null or int(losses_due) < 1 or total != int(losses_due):
		return Result.failure("barrage_allocation", "须恰好分配强制轰炸损失")
	var defenders := {}
	for entry: Array in target_units(state, actor, str(barrage.get("target", ""))):
		defenders[entry[0]] = entry[1]
	var loss_candidates: Variant = barrage.get("lossCandidates")
	var allocation_map := {}
	for row: Dictionary in allocation:
		var uid := str(row.get("unitId", ""))
		var steps := int(row.get("steps", 0))
		var unit: Dictionary = defenders.get(uid, {})
		if unit.is_empty() or steps < 1 or steps > StepLoss.remaining(unit):
			return Result.failure("barrage_allocation", "只能由目标格内的战斗单位承受轰炸损失")
		if loss_candidates is Array and not (loss_candidates as Array).has(uid):
			return Result.failure("barrage_allocation", "反坦克损失须由最高战斗模式强度的合格单位承受")
		allocation_map[uid] = steps
	## 剧本册 08 p.53：断补轴心单位每损失一步记 1 VP，含轰炸消灭（口径同战损）。
	var isolated_steps := 0
	for uid: String in allocation_map:
		if CombatLosses.axis_out_of_trace(state, defenders.get(uid, {}), data):
			isolated_steps += int(allocation_map[uid])
	var settled := state.duplicate(true)
	var applied := StepLoss.apply(settled, allocation_map, data)
	if not applied.ok:
		return applied
	settled = CombatLosses.award_isolated_steps(applied.value, isolated_steps)
	return Result.success(_finish_barrage(settled))


## src/match/scorpion-barrage.ts `finishBarrage`：无前沿轰炸轮转时清空待决轰炸。
static func _finish_barrage(state: Dictionary) -> Dictionary:
	state.barrage = null
	return state


## TS `scorpionModeFace(..., 'combat').strength`：候选强度取印刷战斗面，而不是当前朝向值。
static func _combat_mode_strength(unit: Dictionary, data: Dictionary) -> int:
	var projected: Variant = GroundModeActions.project_face(unit, str(unit.get("definition", "")),
		"combat", data)
	var combat: Dictionary = projected if projected is Dictionary else unit
	return int(combat.get("strength", 0))


# ---------- 轰炸表（series/tables/barrage.ts） ----------

static func _barrage_column(table: Dictionary, strength: float) -> Dictionary:
	return BarrageResolution.column(table, strength)
## series/tables/barrage.ts `barrageDensity`：同编队 RE 合并，仅多步单位/编队封顶 3。
static func _barrage_density(units: Array) -> float:
	return BarrageResolution.density(units)
## series/tables/barrage.ts `barrageVolleyStrength`：独立 RE 炮兵按实射 RE/印刷 RE 折算强度。
## HR-7 可选时允许非独立炮兵按 `firingFactors` 少打因子。
static func _volley_strength(batteries: Array, options: Dictionary = {}) -> Dictionary:
	return BarrageResolution.volley_strength(batteries, options)
## series/tables/barrage.ts `rollGroundBarrage`：修正列位、掷骰、定代码/损失/混乱。
static func _roll_ground_barrage(table: Dictionary, initial_column: int, facts: Dictionary,
		rng_state: Dictionary, target: String, probe: RefCounted) -> Dictionary:
	var air: Variant = facts.get("air")
	var die_modifier := int(facts.get("dieModifier", 0))
	var hedgehog: int = int(facts.get("hedgehog", 0))
	var spotter: bool = facts.get("spotter", false) == true
	# 列位修正全部由通规 barrage_resolution.gd 给出（§10.0b–e）。
	var shifts: Dictionary = BarrageResolution.shifts(facts)
	var shift_sum := BarrageResolution.shift_sum(shifts)
	var density_shift: float = float(shifts.get("density", 0))
	var terrain_shift: float = float(shifts.get("terrain", 0))
	var hedgehog_shift: float = float(shifts.get("hedgehog", 0))
	var spotter_shift: float = float(shifts.get("spotter", 0))
	var strategic_shift: float = float(shifts.get("strategicTarget", 0))
	var short_shift: float = float(shifts.get("shortRange", 0))
	var columns: Array = table.get("columns", [])
	var column := clampi(initial_column + shift_sum, 0, columns.size() - 1)
	var dice_draw := Reroll.roll(probe, rng_state, {"kind": "barrage", "hex": target}, 2)
	if not dice_draw.ok:
		return dice_draw
	var dice: Array = dice_draw.value.value.faces
	var rng_next: Dictionary = dice_draw.value.rng
	var adjusted := clampi(int(dice[0]) + int(dice[1]) + die_modifier, 2, 12)
	var matrix: Array = table.get("matrix", [])
	var row: Array = matrix[adjusted - 2]
	if not row is Array or column < 0 or column >= row.size():
		return Result.failure("barrage_table", "轰炸表行列越界")
	var printed_code := str(row[column])
	var overrides: Variant = facts.get("resultOverrides")
	var code := printed_code
	if overrides != null and overrides is Dictionary and overrides.has(printed_code):
		code = str(overrides.get(printed_code))
	var need_half: bool = code == "1/2" or (code == "[1/2]" and air == null and hedgehog < 3 and spotter)
	var half_die: Variant = null
	if need_half:
		var half := Reroll.roll(probe, rng_next, {"kind": "barrage-half-loss", "hex": target}, 1)
		if not half.ok:
			return half
		half_die = int(half.value.value.faces[0])
		rng_next = half.value.rng
	var loss: int
	if half_die != null:
		loss = 1 if int(half_die) >= 4 else 0
	elif code == "1" or code == "2" or code == "3":
		loss = int(code)
	else:
		loss = 0
	var roll := {
		"code": code, "column": column,
		"shifts": {"density": density_shift, "terrain": terrain_shift, "hedgehog": hedgehog_shift,
			"spotter": spotter_shift, "strategicTarget": strategic_shift},
		"dice": dice, "halfDie": half_die, "loss": loss,
		"disorganize": code != "-",
	}
	if air is Dictionary:
		roll.shifts["shortRange"] = short_shift
	return Result.success({"roll": roll, "rng": rng_next})


## 只读入口：空中轰炸层复用同一张轰炸表、列位换算与格距，避免两套口径。
static func table_for(data: Dictionary) -> Dictionary:
	return _table(data)


static func column_for(table: Dictionary, strength: float) -> Dictionary:
	return _barrage_column(table, strength)


static func hex_distance(from: String, to: String) -> int:
	return _hex_distance(from, to)


static func map_has_hex(data: Dictionary, hex: String) -> bool:
	return _map_has_hex(data, _hex_id(hex))


## 空军基地/运输破坏共用 OCS v4.3 设施轰炸表；表值与 TS `data.board.facilityBarrage` 同源。
static func facility_table_for(data: Dictionary) -> Dictionary:
	var override: Variant = data.get("facilityBarrageTable")
	if override != null and override is Dictionary:
		return override
	var env: String = OS.get_environment("OCS_V43_FACILITY")
	if FileAccess.file_exists(env):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(env))
		return parsed if parsed is Dictionary else {}
	var loaded := TableLoader.load_table("facility", [series_table_dir()], FACILITY_RULE)
	return loaded.value.value if loaded.get("ok", false) else {}


## series/tables/barrage.ts `rollFacilityBarrage`：单骰、设施表行、空军基地损伤与飞机损失线。
static func roll_facility_barrage(table: Dictionary, column: int, rng_state: Dictionary, site: Dictionary,
		probe: RefCounted) -> Dictionary:
	var draw := Reroll.roll(probe, rng_state, site, 1)
	if not draw.ok:
		return draw
	var die := int(draw.value.value.faces[0])
	var matrix: Array = table.get("matrix", [])
	var row: Array = matrix[die - 1] if die >= 1 and die <= matrix.size() else []
	if column < 0 or column >= row.size():
		return Result.failure("barrage_table", "设施轰炸表行列越界")
	var code := str(row[column])
	var damage := 0
	var aircraft_loss_at: Variant = null
	var trainbusting := false
	if code != "-":
		var parsed := BarrageResolution.facility_code(code)
		if not parsed.ok:
			return parsed
		damage = int(parsed.value.damage)
		trainbusting = parsed.value.trainbusting == true
		aircraft_loss_at = parsed.value.aircraftLossAt
	return Result.success({"roll": {"die": die, "code": code, "damage": damage,
		"aircraftLossAt": aircraft_loss_at, "trainbusting": trainbusting}, "rng": draw.value.rng})


# ---------- 内部辅助 ----------

static func _acting_side(cursor: Dictionary) -> String:
	var phasing := str(cursor.get("phasing"))
	if str(cursor.get("phase")) != "reaction":
		return phasing
	return "soviet" if phasing == "axis" else "axis"


static func _allows_source(phase: String, source: String) -> bool:
	if source != "artillery":
		return false
	return ARTILLERY_PHASES.has(phase)


static func _phase_battery_history(state: Dictionary) -> Array:
	var result: Array = []
	for entry: Dictionary in _phase_barrages(state):
		for battery: Dictionary in entry.get("batteries", []):
			result.append(battery)
	return result


static func _phase_barrages(state: Dictionary) -> Array:
	var cursor: Dictionary = state.get("cursor", {})
	var history: Array = state.get("barrageHistory", [])
	var result: Array = []
	for entry: Dictionary in history:
		if int(entry.get("turn", -1)) == int(cursor.get("turn", -1)) \
			and str(entry.get("phasing")) == str(cursor.get("phasing")) \
			and str(entry.get("phase")) == str(cursor.get("phase")):
			result.append(entry)
	return result


static func _regular_targets(state: Dictionary) -> Dictionary:
	var targets := {}
	for entry: Dictionary in _phase_barrages(state):
		var air: Variant = entry.get("air")
		var hip: bool = air != null and air.get("hipShoot") == true
		if not hip:
			targets[str(entry.get("target", ""))] = true
	return targets


static func _hedgehog_level(state: Dictionary, hex: String) -> int:
	var hedgehogs: Variant = state.get("hedgehogs")
	if hedgehogs != null and hedgehogs is Dictionary and hedgehogs.has(hex):
		var entry: Variant = hedgehogs[hex]
		if entry != null and entry is Dictionary:
			return int(entry.get("level", 0))
	return 0


static func _disorganize(units: Dictionary, hex: String, side: String) -> void:
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if str(unit.get("hex")) != hex or str(unit.get("side")) != side:
			continue
		# OCS v4.3 §5.10: DG preserves the printed face and clears competing markers.
		if unit.get("combat") == true:
			unit["disorganized"] = true
			unit.erase("reserve")
			unit["exploit"] = false
			unit.erase("exploitRating")
		elif unit.get("organicTruck") != null and unit.get("reserve") != null:
			unit.erase("reserve")


static func _activity(state: Dictionary) -> Dictionary:
	return GroundActivity.activity_snapshot(state)


static func _total_tokens(payments: Array) -> int:
	var total := 0
	for row: Dictionary in payments:
		total += int(row.get("tokens", 0))
	return total


static func _map_has_hex(data: Dictionary, hex: String) -> bool:
	var graph: Dictionary = data.view.get("mapGraph", {})
	return graph.get("terrains", {}).has(hex)


static func _hex_id(source: String) -> String:
	return HexGrid.hex_id(source)


## 与 src/import/hex-id.ts `scorpionHexDistance` 同口径的轴向格距。
static func _hex_distance(from: String, to: String) -> int:
	return HexGrid.distance(from, to)


static func _match_row_index(rows: Array, value: int) -> int:
	return BarrageResolution.match_row_index(rows, value)
static func _numeric_range(label: String) -> Dictionary:
	return BarrageResolution.numeric_range(label)
static func _table(data: Dictionary) -> Dictionary:
	var override: Variant = data.get("barrageTable")
	if override != null and override is Dictionary:
		return override
	var env: String = OS.get_environment("OCS_V43_BARRAGE")
	if FileAccess.file_exists(env):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(env))
		return parsed if parsed is Dictionary else {}
	var loaded := TableLoader.load_table("barrage", [series_table_dir()], BARRAGE_RULE)
	return loaded.value.value if loaded.get("ok", false) else {}


## 通规表目录：由 series/table_loader 按 id 装载，作品只保留数据覆盖入口。
static func series_table_dir() -> String:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	return (base + "/" + SERIES_TABLE_DIR_REL).simplify_path()
