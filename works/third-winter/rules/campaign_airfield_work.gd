extends RefCounted

## TTW 2.2h + OCS v4.3 §15.2–15.4：战役态的空军基地/简易跑道施工命令。
## 判定在 scripts/rules/series/airfield_work.gd；本文件把战役盘面
## `opening.units / opening.airBases / supplyDumps` 接上，负责阶段门、
## 费用扣除、等级与跑道标记写回。动作类型 `work-campaign-airfield`，
## 形态与 08 的 `work-airfield` 一致：
## `{type, operation, hex, unitIds, payments:[{dumpId,tokens}]}`。

const Result := preload("res://scripts/core/result.gd")
const SeriesAirfieldWork := preload("res://scripts/rules/series/airfield_work.gd")
const SeriesConstants := preload("res://scripts/rules/series/constants.gd")
const Hedgehogs := preload("res://works/third-winter/rules/hedgehogs.gd")
const CampaignPayments := preload("res://works/third-winter/rules/campaign_payments.gd")

const TYPE := "work-campaign-airfield"
const BUILT_LOG := "airfieldBuiltAt"
const REDUCED_LOG := "airfieldReducedAt"


## 施工命令：成功返回新状态；拒绝时不改盘面。
static func apply(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var checked := check(state, side, action, data)
	if not bool(checked.get("ok", false)):
		return Result.failure(str(checked.errorCode), str(checked.errorMessage))
	var operation := str(checked.operation)
	var hex_id := str(checked.hex)
	var pool: Array = checked.pool
	var payments: Array = action.get("payments", [])
	var cost := int(checked.cost)
	var workers: Array = checked.workers
	var next: Dictionary = state.duplicate(true)
	if cost > 0:
		var opened := CampaignPayments.open(state, data, side)
		var ledger: Variant = opened.ledger
		var spend: Dictionary = ledger.spend(payments, func(row: Dictionary) -> bool:
			var dump_id := str(row.get("dumpId", ""))
			return workers.all(func(worker: Dictionary) -> bool:
				return ledger.can_use(worker, dump_id)))
		if not spend.ok:
			return spend
		CampaignPayments.commit(next, side, ledger.settle(opened.board.units))
	var progress_value: Variant = next.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary \
		else {"moved": [], "zocNegated": []}
	var moved: Array = (progress.get("moved", []) as Array).duplicate()
	for entry: Variant in checked.workerIds:
		if not moved.has(str(entry)):
			moved.append(str(entry))
	progress["moved"] = moved
	next["groundMovement"] = progress
	var opening: Dictionary = next.get("opening", {})
	var bases: Array = []
	for raw: Variant in (opening.get("airBases", []) as Array):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) != hex_id:
			bases.append(raw)
	var current: Variant = checked.current
	var current_level := int((checked.currentFacts as Dictionary).get("level", 0)) \
		if checked.currentFacts is Dictionary else 0
	var level := SeriesAirfieldWork.next_level(operation, current_level)
	var strip: Variant = (current as Dictionary).get("strip") if current is Dictionary else null
	if operation == "build-strip":
		strip = "" if pool.is_empty() else str(pool[0])
	var base := {"hex": hex_id, "side": side, "level": level}
	if strip != null and str(strip) != "":
		base["strip"] = str(strip)
	bases.append(base)
	opening["airBases"] = bases
	next["opening"] = opening
	if operation == "build" or operation == "reduce":
		var log_key := REDUCED_LOG if operation == "reduce" else BUILT_LOG
		var logs: Dictionary = (next.get(log_key, {}) as Dictionary).duplicate(true)
		logs[hex_id] = int(state.get("cursor", {}).get("turn", 0))
		next[log_key] = logs
	return Result.success(next)


## 只读校验（不扣补给、不写状态）；成功返回施工事实包，失败返回 errorCode/errorMessage。
static func check(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != side:
		return _fail("airfield_phase", "空军基地施工只能在本方移动阶段进行")
	var operation := str(action.get("operation", ""))
	if not SeriesAirfieldWork.OPERATIONS.has(operation):
		return _fail("airfield-operation-invalid", "空军基地施工只能是新建、降级或修建简易跑道")
	var unit_ids: Array = action.get("unitIds", [])
	if unit_ids.is_empty() or unit_ids.size() != _distinct(unit_ids).size():
		return _fail("airfield_workers", "须选择互不重复的本方静止战斗单位")
	var workers: Array = []
	for entry: Variant in unit_ids:
		var worker := Hedgehogs.stationary_worker(state, side, str(entry))
		if worker.is_empty():
			return _fail("airfield_workers", "须选择本方未移动的静止战斗单位")
		workers.append(worker)
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var hex_id := str(action.get("hex", ""))
	var on_map: bool = graph.get("terrains", {}).has(hex_id)
	var current: Variant = current_base(state, hex_id)
	var current_facts: Variant = null
	if current is Dictionary:
		current_facts = {"side": str((current as Dictionary).get("side", "")),
			"level": int((current as Dictionary).get("level", 0)),
			"strip": (current as Dictionary).has("strip") \
				and int((current as Dictionary).get("level", 0)) <= 0}
	var engineer := unit_ids.size() == 1 and on_map \
		and Hedgehogs.can_engineer_at(state, side, str(unit_ids[0]), hex_id, graph)
	var local_re := local_re(state, side, unit_ids, hex_id)
	var enemy_in_hex := _enemy_in_hex(state, side, hex_id)
	var log_key := REDUCED_LOG if operation == "reduce" else BUILT_LOG
	var changed := int((state.get(log_key, {}) as Dictionary).get(hex_id, -1)) == int(cursor.get("turn", -1))
	var pool := airstrip_pool(state, data)
	var refusal := SeriesAirfieldWork.work_refusal({
		"operation": operation,
		"on_map": on_map,
		"enemy_in_hex": enemy_in_hex,
		"current": current_facts,
		"side": side,
		"changed_this_turn": changed,
		"engineer_within2": engineer,
		"local_re": local_re,
		"strip_in_pool": not pool.is_empty(),
	})
	if refusal != "":
		return _fail(refusal, _refusal_text(refusal))
	var cost := SeriesAirfieldWork.token_cost(operation, current_facts)
	var payments: Array = action.get("payments", [])
	if _total_tokens(payments) != cost:
		return _fail("airfield_cost", "空军基地施工须恰付 %dT" % cost)
	return {"ok": true, "operation": operation, "hex": hex_id, "cost": cost,
		"pool": pool, "workers": workers, "workerIds": unit_ids.duplicate(),
		"current": current, "currentFacts": current_facts}


## 为一名工人挑第一份可追溯的付款方案；不足则返回空数组。
static func auto_payment(state: Dictionary, data: Dictionary, side: String, worker: Dictionary,
		cost: int) -> Array:
	if cost <= 0:
		return []
	var opened := CampaignPayments.open(state, data, side)
	var sources: Array = opened.ledger.available([worker], false)
	if sources.is_empty():
		return []
	return CampaignPayments.allocate(sources, cost)


static func current_base(state: Dictionary, hex_id: String) -> Variant:
	for raw: Variant in (state.get("opening", {}).get("airBases", []) as Array):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex_id:
			return raw
	return null


## 15.2：简易跑道标记池从共享 view.airstrips 取；已被空军基地占用的不再可用。
static func airstrip_pool(state: Dictionary, data: Dictionary) -> Array:
	var in_use := {}
	for raw: Variant in (state.get("opening", {}).get("airBases", []) as Array):
		if raw is Dictionary and (raw as Dictionary).has("strip"):
			in_use[str((raw as Dictionary).get("strip", ""))] = true
	var keys: Array = []
	for raw: Variant in (data.get("view", {}).get("airstrips", []) as Array):
		if not raw is Dictionary:
			continue
		var key := str((raw as Dictionary).get("definition", ""))
		if key != "" and not in_use.has(key) and not keys.has(key):
			keys.append(key)
	return keys


## 15.4：工程单位或目标格内静止的 1 RE 战斗单位承担降级。
static func local_re(state: Dictionary, side: String, unit_ids: Array, hex_id: String) -> float:
	var strongest := 0.0
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for entry: Variant in unit_ids:
		var unit: Dictionary = units.get(str(entry), {})
		if unit.is_empty() or str(unit.get("side", "")) != side or str(unit.get("hex", "")) != hex_id \
				or unit.get("disorganized", false) == true:
			return 0.0
		strongest = maxf(strongest, float(unit.get("printedRe", 0.0)) - float(unit.get("stepsLost", 0)))
	return strongest


static func max_level() -> int:
	return int(SeriesConstants.value_of("airbase.maxLevel"))


static func token_cost(operation: String, current: Variant = null) -> int:
	return SeriesAirfieldWork.token_cost(operation, current)


static func _enemy_in_hex(state: Dictionary, side: String, hex_id: String) -> bool:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side and str(unit.get("hex", "")) == hex_id:
			return true
	return false


static func _total_tokens(payments: Array) -> int:
	var total := 0
	for raw: Variant in payments:
		if raw is Dictionary:
			total += int((raw as Dictionary).get("tokens", 0))
	return total


static func _distinct(list: Array) -> Array:
	var seen := {}
	var out: Array = []
	for entry: Variant in list:
		if not seen.has(entry):
			seen[entry] = true
			out.append(entry)
	return out


static func _fail(code: String, message: String) -> Dictionary:
	return {"ok": false, "errorCode": code, "errorMessage": message}


static func _refusal_text(code: String) -> String:
	match code:
		"airfield-operation-invalid":
			return "空军基地施工只能是新建、降级或修建简易跑道"
		"airfield-hex-off-map":
			return "空军基地施工格不在地图上"
		"airfield-enemy-in-hex":
			return "敌方单位所在格不能施工空军基地"
		"airfield-enemy-owned":
			return "该格空军基地属于另一方"
		"airfield-once-per-turn":
			return "该格空军基地本回合已变动过一次"
		"airfield-engineer-required":
			return "空军基地施工须由两格内的合格工程单位承担"
		"airfield-max-level":
			return "空军基地等级已达上限，不能再新建"
		"airfield-level-illegal":
			return "空军基地等级已到最低，不能降级"
		"airfield-workers-required":
			return "降级须由工程单位或格内静止的 1 RE 战斗单位承担"
		"airfield-strip-axis-only":
			return "只有轴心可以修建简易跑道"
		"airfield-strip-needs-empty-hex":
			return "简易跑道只能建在没有空军基地的格"
		"airfield-strip-pool-empty":
			return "跑道标记池已空"
	return "空军基地施工被拒绝"