extends RefCounted

## TFB §3.4 方面军炮兵弹幕标记（作品专规集）：
## 3.4a 准备就绪时在进攻姿态、移动阶段空军/海军弹幕环节使用；标记格须邻接位于配属方面军的
## 且在方面军指挥半径内的集团军 HQ 投送范围内的苏军战斗单位；同格或连续格的战斗模式炮兵可
## 无补给成本轰击标记格及至多两个相邻格，每门炮兵本段只轰一格；正常弹幕修正适用。
## 3.4b 用完后把标记放到 9 回合后的回合轨，在该回合苏军增援阶段重新就绪。
## 规则层只读 state/game 与 context 注入，不操作 UI；返回 patch 与报告由作品运行层落盘。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const BarrageActions := preload("res://scripts/rules/series/actions/barrage_actions.gd")
const ActionSupport := preload("res://scripts/rules/series/actions/action_support.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")

const RECOVERY_TURNS := 9
const MAX_VOLLEY_TARGETS := 3


static func initial_ledger(runtime: Dictionary) -> Dictionary:
	var cfg: Variant = runtime.get("barrageMarker", {})
	var row: Dictionary = cfg if cfg is Dictionary else {}
	var available := bool(row.get("available", false))
	return {
		"available": available,
		"ready": available and bool(row.get("ready", true)),
		"readyTurn": int(row.get("readyTurn", 1)),
		"placedHex": "",
		"placedTurn": 0,
		"usedUnits": [],
		"usedRe": {},
		"firedTargets": [],
	}


static func is_available(state: Dictionary) -> bool:
	var raw: Variant = state.get("frontBarrage", {})
	return raw is Dictionary and bool((raw as Dictionary).get("available", false))


## 进入苏军增援阶段：到达 readyTurn 的标记恢复就绪（§3.4b）。
static func refresh_ready(state: Dictionary) -> void:
	if not is_available(state):
		return
	var ledger: Dictionary = state.get("frontBarrage", {})
	if bool(ledger.get("ready", false)) or str(ledger.get("placedHex", "")) != "":
		return
	if int(state.get("turn", 1)) >= int(ledger.get("readyTurn", 1)):
		ledger["ready"] = true
		state["frontBarrage"] = ledger


static func _ledger(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get("frontBarrage", {})
	return (raw as Dictionary).duplicate(true) if raw is Dictionary else {}


static func _phase(state: Dictionary) -> String:
	var cursor: Variant = state.get("cursor", {})
	if cursor is Dictionary and str((cursor as Dictionary).get("phase", "")) != "":
		return str((cursor as Dictionary).get("phase", ""))
	return str(state.get("phase", ""))


static func _front_posture(state: Dictionary, ctx: Dictionary) -> String:
	var raw: Variant = ctx.get("frontPosture", null)
	if raw is String:
		return str(raw)
	return str(state.get("frontPosture", ""))


static func _friendly_combat_units(state: Dictionary, side: String) -> Array:
	var out: Array = []
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if raw is Dictionary and str((raw as Dictionary).get("side", "")) == side \
				and bool((raw as Dictionary).get("combat", false)) \
				and str((raw as Dictionary).get("hex", "")) != "":
			out.append(raw)
	return out


static func _army_hqs(ctx: Dictionary) -> Array:
	var raw: Variant = ctx.get("armyHqs", [])
	return raw if raw is Array else []


static func _hq_covers(hq: Dictionary, unit_hex: String) -> bool:
	var hq_hex := str(hq.get("hex", ""))
	var range := int(hq.get("throwRange", 0))
	if hq_hex == "" or range <= 0:
		return false
	return HexGrid.distance(hq_hex, unit_hex) <= range


## §3.4a：标记目标格须邻接苏军战斗单位，且该单位在配属且在方面军指挥半径内的集团军 HQ 投送范围内。
static func placement_ok(state: Dictionary, side: String, hex: String, ctx: Dictionary) -> Dictionary:
	if side != "soviet":
		return Result.failure("tfb:front-barrage", "只有苏军可使用方面军炮兵弹幕标记")
	if _phase(state) != Phase.MOVEMENT:
		return Result.failure("tfb:front-barrage", "方面军炮兵弹幕标记只能在移动阶段使用")
	if _front_posture(state, ctx) != "offensive":
		return Result.failure("tfb:front-barrage", "方面军须处于进攻姿态")
	var ledger := _ledger(state)
	if ledger.is_empty() or not bool(ledger.get("available", false)):
		return Result.failure("tfb:front-barrage", "本剧本没有可用的方面军炮兵弹幕标记")
	if not bool(ledger.get("ready", false)):
		return Result.failure("tfb:front-barrage", "方面军炮兵弹幕标记尚未就绪")
	if str(ledger.get("placedHex", "")) != "":
		return Result.failure("tfb:front-barrage", "本回合已放置方面军炮兵弹幕标记")
	var board: Dictionary = ctx.get("board", {}) if ctx.get("board") is Dictionary else {}
	var neighbors: Dictionary = board.get("neighbors", {}) if board.get("neighbors") is Dictionary else {}
	var candidate := ""
	for raw_unit: Variant in _friendly_combat_units(state, side):
		var unit: Dictionary = raw_unit
		var unit_hex := str(unit.get("hex", ""))
		if not (hex in (neighbors.get(unit_hex, []) as Array)):
			continue
		for raw_hq: Variant in _army_hqs(ctx):
			if raw_hq is Dictionary and _hq_covers(raw_hq as Dictionary, unit_hex):
				candidate = str(unit.get("id", ""))
				break
		if candidate != "":
			break
	if candidate == "":
		return Result.failure("tfb:front-barrage", "目标格须邻接受集团军 HQ 投送范围内的苏军战斗单位")
	return Result.success({"hex": hex, "spotUnitId": candidate})


## 可放置标记的格清单（用于 L2/L3 界面选项）。
static func placement_hexes(state: Dictionary, side: String, ctx: Dictionary) -> Array:
	var ledger := _ledger(state)
	if ledger.is_empty() or not bool(ledger.get("available", false)) \
			or not bool(ledger.get("ready", false)) or str(ledger.get("placedHex", "")) != "" \
			or _phase(state) != Phase.MOVEMENT or _front_posture(state, ctx) != "offensive" \
			or side != "soviet":
		return []
	var board: Dictionary = ctx.get("board", {}) if ctx.get("board") is Dictionary else {}
	var neighbors: Dictionary = board.get("neighbors", {}) if board.get("neighbors") is Dictionary else {}
	var out := {}
	for raw_unit: Variant in _friendly_combat_units(state, side):
		var unit_hex := str((raw_unit as Dictionary).get("hex", ""))
		var covered := false
		for raw_hq: Variant in _army_hqs(ctx):
			if raw_hq is Dictionary and _hq_covers(raw_hq as Dictionary, unit_hex):
				covered = true
				break
		if not covered:
			continue
		for raw_next: Variant in neighbors.get(unit_hex, []):
			var next := str(raw_next)
			if next != "":
				out[next] = true
	var rows: Array = out.keys()
	rows.sort()
	return rows


static func place(state: Dictionary, side: String, hex: String, ctx: Dictionary) -> Dictionary:
	var checked := placement_ok(state, side, hex, ctx)
	if not checked.ok:
		return checked
	var work: Dictionary = state.duplicate(true)
	var ledger := _ledger(work)
	ledger["placedHex"] = hex
	ledger["placedTurn"] = int(work.get("turn", 1))
	work["frontBarrage"] = ledger
	var patch := ActionSupport.patch_from_work(state, work, {}, ["frontBarrage"])
	patch.logs = ["方面军炮兵弹幕标记置于 %s" % hex]
	return Result.success({"patch": patch, "ledger": ledger})


## 结束本段弹幕：按 §3.4b 标记 9 回合后于苏军增援阶段重新就绪。
static func spend(state: Dictionary, side: String) -> Dictionary:
	if side != "soviet":
		return Result.failure("tfb:front-barrage", "只有苏军可结算方面军炮兵弹幕标记")
	var ledger := _ledger(state)
	if ledger.is_empty() or str(ledger.get("placedHex", "")) == "":
		return Result.failure("tfb:front-barrage", "没有已放置的方面军炮兵弹幕标记")
	var turn := int(state.get("turn", 1))
	var work: Dictionary = state.duplicate(true)
	ledger["placedHex"] = ""
	ledger["placedTurn"] = 0
	ledger["usedUnits"] = []
	ledger["usedRe"] = {}
	ledger["firedTargets"] = []
	ledger["ready"] = false
	ledger["readyTurn"] = turn + RECOVERY_TURNS
	work["frontBarrage"] = ledger
	var patch := ActionSupport.patch_from_work(state, work, {}, ["frontBarrage"])
	patch.logs = ["方面军炮兵弹幕标记回收：第 %d 回合苏军增援阶段就绪" % int(ledger.readyTurn)]
	return Result.success({"patch": patch, "ledger": ledger})


static func _stats(ctx: Dictionary, unit: Dictionary) -> Dictionary:
	var cb: Variant = ctx.get("unitStats", null)
	if cb is Callable and (cb as Callable).is_valid():
		var row: Variant = (cb as Callable).call(unit)
		if row is Dictionary:
			return row
	return {}


static func _normalize(ctx: Dictionary, unit: Dictionary) -> Dictionary:
	var cb: Variant = ctx.get("normalizeUnit", null)
	if cb is Callable and (cb as Callable).is_valid():
		var row: Variant = (cb as Callable).call(unit)
		if row is Dictionary:
			return row
	return unit


static func _table(ctx: Dictionary) -> Dictionary:
	var cb: Variant = ctx.get("barrageTable", null)
	if cb is Callable and (cb as Callable).is_valid():
		var row: Variant = (cb as Callable).call("barrage")
		if row is Dictionary:
			return row
	return {}


static func _contiguous(hexes: Array, neighbors: Dictionary) -> bool:
	if hexes.size() <= 1:
		return true
	var set := {}
	for raw: Variant in hexes:
		set[str(raw)] = true
	var start := str(hexes[0])
	var seen := {start: true}
	var queue: Array = [start]
	var index := 0
	while index < queue.size():
		var current := str(queue[index])
		index += 1
		for raw_next: Variant in neighbors.get(current, []):
			var next := str(raw_next)
			if set.has(next) and not seen.has(next):
				seen[next] = true
				queue.append(next)
	return seen.size() == set.size()


## §3.4a：校验一轮无补给成本弹幕（可多炮兵同目标）。
static func validate_volley(state: Dictionary, side: String, unit_ids: Array, target: String,
		ctx: Dictionary) -> Dictionary:
	if side != "soviet":
		return Result.failure("tfb:front-barrage", "只有苏军可执行方面军炮兵弹幕")
	if _phase(state) != Phase.MOVEMENT:
		return Result.failure("tfb:front-barrage", "方面军炮兵弹幕只能在移动阶段执行")
	if _front_posture(state, ctx) != "offensive":
		return Result.failure("tfb:front-barrage", "方面军须处于进攻姿态")
	var ledger := _ledger(state)
	if ledger.is_empty() or not bool(ledger.get("available", false)):
		return Result.failure("tfb:front-barrage", "本剧本没有可用的方面军炮兵弹幕标记")
	if not bool(ledger.get("ready", false)):
		return Result.failure("tfb:front-barrage", "方面军炮兵弹幕标记尚未就绪")
	var placed := str(ledger.get("placedHex", ""))
	if placed == "":
		return Result.failure("tfb:front-barrage", "请先放置方面军炮兵弹幕标记")
	var board: Dictionary = ctx.get("board", {}) if ctx.get("board") is Dictionary else {}
	var neighbors: Dictionary = board.get("neighbors", {}) if board.get("neighbors") is Dictionary else {}
	var allowed: Array = [placed]
	for raw_next: Variant in neighbors.get(placed, []):
		if str(raw_next) != "" and not (str(raw_next) in allowed):
			allowed.append(str(raw_next))
	if not (target in allowed):
		return Result.failure("tfb:front-barrage", "弹幕目标只能是标记格或其相邻格")
	var fired: Array = ledger.get("firedTargets", []) if ledger.get("firedTargets") is Array else []
	if target in fired:
		return Result.failure("tfb:front-barrage", "该目标格本段已执行过方面军弹幕")
	if not (target in fired) and fired.size() >= MAX_VOLLEY_TARGETS:
		return Result.failure("tfb:front-barrage", "方面军弹幕最多轰击标记格及两个相邻格")
	if unit_ids.is_empty():
		return Result.failure("tfb:front-barrage", "请选择本方炮兵")
	var used: Array = ledger.get("usedUnits", []) if ledger.get("usedUnits") is Array else []
	var used_re: Dictionary = ledger.get("usedRe", {}) if ledger.get("usedRe") is Dictionary else {}
	var batteries: Array = []
	var hexes: Array = []
	var chosen: Array = []
	var spent_after := {}
	var exhausted: Array = []
	var units_map: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_id: Variant in unit_ids:
		var id := str(raw_id)
		if id == "" or id in chosen:
			continue
		var raw_unit: Variant = units_map.get(id, null)
		if not (raw_unit is Dictionary):
			return Result.failure("tfb:front-barrage", "找不到所选炮兵")
		var unit: Dictionary = _normalize(ctx, raw_unit)
		if str(unit.get("side", "")) != side or not bool(unit.get("combat", false)) \
				or str(unit.get("mode", "combat")) != "combat" \
				or bool(unit.get("moveMode", false)) or str(unit.get("hex", "")) == "":
			return Result.failure("tfb:front-barrage", "只能选择战斗模式的苏军炮兵")
		var stats := _stats(ctx, unit)
		if stats.has("canBarrage") and not bool(stats.get("canBarrage", true)):
			return Result.failure("tfb:front-barrage", "该炮兵当前不可炮击")
		var printed := float(stats.get("barrage", 0.0))
		if printed <= 0.0:
			return Result.failure("tfb:front-barrage", "所选单位没有轰炸值")
		var distance := HexGrid.distance(str(unit.get("hex", "")), target)
		if distance < 0 or distance > int(stats.get("range", 0)):
			return Result.failure("tfb:front-barrage", "%s 超出射程" % str(unit.get("name", id)))
		var independent: bool = unit.get("independentRe", false) == true \
			or stats.get("independentRe", false) == true
		var printed_re := int(unit.get("printedRe", stats.get("printedRe", 1)))
		if independent and printed_re < 1:
			printed_re = 1
		var remaining_steps := int(unit.get("steps", stats.get("remainingSteps", 1))) if independent else 1
		var prior := int(used_re.get(id, 1 if id in used else 0))
		if prior >= remaining_steps or (not independent and id in used):
			return Result.failure("tfb:front-barrage", "每门炮兵本段每枚 RE 只能轰击一个目标格")
		# §3.4a / §1.6d：炮兵师按 RE 独立射击，每次齐射耗用该师 1 枚可用 RE。
		var firing_re: Variant = 1 if independent else null
		spent_after[id] = prior + 1
		if not independent or prior + 1 >= remaining_steps:
			exhausted.append(id)
		var unit_hex := str(unit.get("hex", ""))
		if not (unit_hex in hexes):
			hexes.append(unit_hex)
		batteries.append({
			"id": id, "strength": printed, "printedRe": printed_re,
			"remainingSteps": remaining_steps, "usedRe": prior,
			"firingRe": firing_re, "independentRe": independent,
			"barrageFactor": float(stats.get("barrageFactor", unit.get("barrageFactor", 1.0))),
		})
		chosen.append(id)
	if chosen.is_empty():
		return Result.failure("tfb:front-barrage", "请选择本方炮兵")
	if not _contiguous(hexes, neighbors):
		return Result.failure("tfb:front-barrage", "参战炮兵须位于同格或连续相邻格")
	var volley := BarrageResolution.volley_strength(batteries,
		{"artilleryFactors": bool(ctx.get("artilleryFactors", false))})
	if not volley.ok:
		return Result.failure("tfb:front-barrage", str(volley.errorMessage))
	return Result.success({"units": chosen, "hexes": hexes,
		"batteries": volley.value.get("batteries", []),
		"spentRe": spent_after, "exhausted": exhausted,
		"strength": float(volley.value.get("strength", 0.0))})


## §3.4a：结算一轮无补给成本弹幕；正常弹幕修正适用，目标格战斗单位由 BarrageActions 落盘。
static func volley(state: Dictionary, side: String, unit_ids: Array, target: String,
		ctx: Dictionary) -> Dictionary:
	var checked := validate_volley(state, side, unit_ids, target, ctx)
	if not checked.ok:
		return checked
	var plan: Dictionary = checked.value
	var strength := float(plan.get("strength", 0.0))
	var table := _table(ctx)
	if table.is_empty():
		return Result.failure("tfb:front-barrage", "缺少轰炸表")
	var initial_column := BarrageResolution.match_row_index(
		table.get("columns", []) as Array, int(roundi(strength)))
	if initial_column < 0:
		return Result.failure("tfb:front-barrage", "轰炸表缺少对应列")
	var state_units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var enemies: Array = []
	for raw: Variant in state_units.values():
		if raw is Dictionary and str((raw as Dictionary).get("side", "")) != side \
				and str((raw as Dictionary).get("hex", "")) == target \
				and bool((raw as Dictionary).get("combat", false)):
			enemies.append(_normalize(ctx, raw as Dictionary))
	if enemies.is_empty():
		return Result.failure("tfb:front-barrage", "目标格没有敌方战斗单位")
	var density_entries: Array = []
	for raw_enemy: Variant in enemies:
		var enemy: Dictionary = raw_enemy
		density_entries.append({
			"re": maxf(0.0, float(enemy.get("printedRe", 0.0)) - float(enemy.get("stepsLost", 0))),
			"formation": str(enemy.get("formation", "")),
			"multiStep": int(enemy.get("printedSteps", 1)) > 1,
		})
	var density := BarrageResolution.density(density_entries)
	var strategic := enemies.any(func(unit: Variant) -> bool:
		return unit is Dictionary and Modes.is_strategic(unit as Dictionary))
	var board: Dictionary = ctx.get("board", {}) if ctx.get("board") is Dictionary else {}
	var hemisphere: Dictionary = board.get("cells", {}) if board.get("cells") is Dictionary else {}
	var cell: Dictionary = hemisphere.get(target, {}) if hemisphere.get(target) is Dictionary else {}
	var hedgehog := 0
	var hh: Variant = state.get("hedgehogs", {})
	if hh is Dictionary:
		var row: Variant = (hh as Dictionary).get(target, 0)
		hedgehog = int((row as Dictionary).get("level", 0)) if row is Dictionary else int(row)
	var shifts := BarrageResolution.shifts({
		"density": density, "terrain": str(cell.get("terrain", "Open")),
		"hedgehog": hedgehog, "spotter": true, "strategicTarget": strategic,
		"air": {"shortRange": false}})
	var column := clampi(initial_column + BarrageResolution.shift_sum(shifts), 0,
		(table.get("columns", []) as Array).size() - 1)
	var work: Dictionary = state.duplicate(true)
	var touched := {}
	var rolled := Rng.roll_dice(work.get("rng", {}) if work.get("rng") is Dictionary else {}, 2)
	if not rolled.ok:
		return Result.failure("tfb:front-barrage", "无法掷骰")
	var dice: Array = (rolled.value as Dictionary).get("value", {}).get("faces", []) \
		if rolled.value is Dictionary else []
	if dice.size() < 2:
		return Result.failure("tfb:front-barrage", "无法掷骰")
	work["rng"] = (rolled.value as Dictionary).get("rng", work.get("rng", {}))
	var grid: Array = table.get("grid", []) if table.get("grid") is Array else []
	var row_index := int(dice[0]) + int(dice[1]) - 2
	if row_index < 0 or row_index >= grid.size() or column < 0 \
			or column >= (grid[row_index] as Array).size():
		return Result.failure("tfb:front-barrage", "轰炸表缺少对应结果")
	var code := str((grid[row_index] as Array)[column])
	var applied := BarrageActions.apply_code_to_work(work, code, target, Phase.other_side(side),
		"artillery", hedgehog, true, touched)
	if not applied.ok:
		return applied
	var ledger: Dictionary = work.get("frontBarrage", {})
	var used: Array = ledger.get("usedUnits", []) if ledger.get("usedUnits") is Array else []
	for raw_id: Variant in plan.get("exhausted", []):
		if not (str(raw_id) in used):
			used.append(str(raw_id))
	ledger["usedUnits"] = used
	var used_re: Dictionary = ledger.get("usedRe", {}) if ledger.get("usedRe") is Dictionary else {}
	var spent_after: Dictionary = plan.get("spentRe", {}) if plan.get("spentRe") is Dictionary else {}
	for raw_id: Variant in spent_after:
		used_re[str(raw_id)] = int(spent_after[raw_id])
	ledger["usedRe"] = used_re
	var fired: Array = ledger.get("firedTargets", []) if ledger.get("firedTargets") is Array else []
	if not (target in fired):
		fired.append(target)
	ledger["firedTargets"] = fired
	work["frontBarrage"] = ledger
	var patch := ActionSupport.patch_from_work(state, work, touched,
		["rng", "deadPile", "frontBarrage"])
	patch.logs = ["方面军炮兵弹幕 %s：%s（%s）" % [target, code, str(dice)]]
	var report: Dictionary = (applied.value as Dictionary).duplicate(true)
	report.merge({"target": target, "dice": dice, "column": column,
		"initialColumn": initial_column, "shifts": shifts, "strength": strength,
		"batteryPlan": plan.get("batteries", []), "cost": 0}, true)
	return Result.success({"patch": patch, "report": report})
