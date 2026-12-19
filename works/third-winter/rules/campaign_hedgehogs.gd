extends RefCounted

## TTW 1.1b + OCS v4.3 §16.0b–c / §13.8d：战役态的环形工事构筑/拆除命令。
## 盘面形状是 `opening.units / opening.hedgehogs / supplyDumps / groundMovement.moved`；
## 08 的原生实现仍在 hedgehogs.gd。动作 `work-campaign-hedgehog`，形态与 08 的
## `work-hedgehog` 一致：`{type, operation: build|reduce, hex, unitIds, payments:[{dumpId,tokens}]}`。
## 构筑上限按 TTW 1.1b 压到 Level-2（构筑 0→1、1→2），拆除免费；每回合同格同向一次。

const Result := preload("res://scripts/core/result.gd")
const Hedgehogs := preload("res://works/third-winter/rules/hedgehogs.gd")
const CampaignPayments := preload("res://works/third-winter/rules/campaign_payments.gd")

const TYPE := "work-campaign-hedgehog"
const MAX_BUILD_LEVEL := 2
const BUILT_LOG := "hedgehogBuiltAt"
const REDUCED_LOG := "hedgehogReducedAt"


## 施工命令：成功返回新状态；拒绝时不改盘面。
static func apply(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var checked := check(state, side, action, data)
	if not bool(checked.get("ok", false)):
		return Result.failure(str(checked.errorCode), str(checked.errorMessage))
	var operation := str(checked.operation)
	var hex_id := str(checked.hex)
	var workers: Array = checked.workers
	var worker_ids: Array = checked.workerIds
	var payments: Array = action.get("payments", [])
	var cost := int(checked.cost)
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
	for entry: Variant in worker_ids:
		if not moved.has(str(entry)):
			moved.append(str(entry))
	progress["moved"] = moved
	next["groundMovement"] = progress
	var opening: Dictionary = next.get("opening", {})
	var hedgehogs: Array = []
	for raw: Variant in (opening.get("hedgehogs", []) as Array):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) != hex_id:
			hedgehogs.append(raw)
	var next_level := int(checked.nextLevel)
	if next_level > 0:
		hedgehogs.append({"hex": hex_id, "side": side, "level": next_level})
	opening["hedgehogs"] = hedgehogs
	next["opening"] = opening
	var log_key := REDUCED_LOG if operation == "reduce" else BUILT_LOG
	var logs: Dictionary = (next.get(log_key, {}) as Dictionary).duplicate(true)
	logs[hex_id] = int(state.get("cursor", {}).get("turn", 0))
	next[log_key] = logs
	return Result.success(next)


## 只读校验（不扣补给、不写状态）；成功返回施工事实包。
static func check(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != side:
		return _fail("hedgehog_phase", "环形工事作业只能在本方移动阶段进行")
	var operation := str(action.get("operation", ""))
	if operation != "build" and operation != "reduce":
		return _fail("hedgehog_operation", "环形工事作业只能是构筑或拆除")
	var building := operation == "build"
	var hex_id := str(action.get("hex", "")).strip_edges()
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	if hex_id == "" or not graph.get("terrains", {}).has(hex_id):
		return _fail("hedgehog_hex", "环形工事作业格不在地图上：%s" % hex_id)
	var current: Variant = current_hedgehog(state, hex_id)
	var current_level := int((current as Dictionary).get("level", 0)) if current is Dictionary else 0
	if current is Dictionary and str((current as Dictionary).get("side", "")) != side:
		return _fail("hedgehog_owner", "该格环形工事属于另一方")
	if not building and current == null:
		return _fail("hedgehog_reduce", "只能拆除本方格上的环形工事")
	if building and current_level >= MAX_BUILD_LEVEL:
		return _fail("hedgehog_level", "环形工事等级已达上限，不能再构筑")
	if enemy_in_hex(state, side, hex_id):
		return _fail("hedgehog_hex", "敌方单位所在格不能作业环形工事")
	var log_key := BUILT_LOG if building else REDUCED_LOG
	var log: Dictionary = state.get(log_key, {}) if state.get(log_key) is Dictionary else {}
	if log.get(hex_id) == cursor.get("turn"):
		return _fail("hedgehog_once_per_turn", "该格环形工事等级本回合已变动过一次")
	var unit_ids: Array = action.get("unitIds", [])
	if unit_ids.is_empty() or unit_ids.size() != _distinct(unit_ids).size():
		return _fail("hedgehog_workers", "须选择互不重复的作业单位")
	var workers: Array = []
	for entry: Variant in unit_ids:
		var worker := Hedgehogs.stationary_worker(state, side, str(entry))
		if worker.is_empty():
			return _fail("hedgehog_workers", "环形工事作业须由静止的战斗模式合格单位承担")
		workers.append(worker)
	if not eligible_workers(workers, state, side, unit_ids, hex_id, graph):
		return _fail("hedgehog_workers", "须选择格内 1 RE 本地单位，或两格内的工程合格单位")
	var cost := Hedgehogs.BUILD_COST if building else 0
	var payments: Array = action.get("payments", [])
	if _total_tokens(payments) != cost:
		return _fail("hedgehog_cost", "环形工事%s须恰付 %dT" % ["构筑" if building else "拆除", cost])
	var next_level := 0
	if building:
		next_level = 2 if current_level == 1 else 1
	elif current_level == 2:
		next_level = 1
	return {"ok": true, "operation": operation, "hex": hex_id, "cost": cost,
		"workers": workers, "workerIds": unit_ids.duplicate(),
		"current": current, "currentLevel": current_level, "nextLevel": next_level}


## 移动阶段右键/行动窗可用的构筑与拆除行。只产出通过校验的操作。
static func options(state: Dictionary, data: Dictionary, side: String, selection: Dictionary) -> Array:
	var rows: Array = []
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != side:
		return rows
	var ids: Array = selection.get("unitIds", []) if selection.get("unitIds") is Array else []
	if ids.is_empty() and selection.get("unitId") != null:
		ids = [selection.get("unitId")]
	var workers: Array = []
	var worker_ids: Array = []
	for entry: Variant in ids:
		var id := str(entry)
		var worker := Hedgehogs.stationary_worker(state, side, id)
		if worker.is_empty() or worker_ids.has(id):
			continue
		workers.append(worker)
		worker_ids.append(id)
	if workers.is_empty():
		return rows
	var hex_id := str(selection.get("hex", ""))
	if hex_id == "":
		hex_id = str(workers[0].get("hex", ""))
	hex_id = hex_id.strip_edges()
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	if hex_id == "" or not graph.get("terrains", {}).has(hex_id):
		return rows
	if enemy_in_hex(state, side, hex_id):
		return rows
	if not eligible_workers(workers, state, side, worker_ids, hex_id, graph):
		return rows
	var current: Variant = current_hedgehog(state, hex_id)
	var current_level := int((current as Dictionary).get("level", 0)) if current is Dictionary else 0
	if current is Dictionary and str((current as Dictionary).get("side", "")) != side:
		return rows
	var turn: Variant = cursor.get("turn")
	var built_log: Dictionary = state.get(BUILT_LOG, {}) if state.get(BUILT_LOG) is Dictionary else {}
	var reduced_log: Dictionary = state.get(REDUCED_LOG, {}) if state.get(REDUCED_LOG) is Dictionary else {}
	if current_level < MAX_BUILD_LEVEL and built_log.get(hex_id) != turn:
		var opened := CampaignPayments.open(state, data, side)
		var sources: Array = opened.ledger.available(workers, false)
		rows.append_array(_build_rows(hex_id, worker_ids, sources))
	if current != null and current_level > 0 and reduced_log.get(hex_id) != turn:
		rows.append({"label": "拆除环形工事 · 格 %s（免费）" % hex_id,
			"action": {"type": TYPE, "operation": "reduce", "hex": hex_id,
				"unitIds": worker_ids.duplicate(), "payments": []}})
	return rows


static func current_hedgehog(state: Dictionary, hex_id: String) -> Variant:
	for raw: Variant in (state.get("opening", {}).get("hedgehogs", []) as Array):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex_id:
			return raw
	return null


static func enemy_in_hex(state: Dictionary, side: String, hex_id: String) -> bool:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side and str(unit.get("hex", "")) == hex_id \
				and unit.get("deadPile") != true:
			return true
	return false


static func eligible_workers(workers: Array, state: Dictionary, side: String, worker_ids: Array,
		hex_id: String, graph: Dictionary) -> bool:
	if workers.is_empty():
		return false
	var local := true
	var strongest_re := 0.0
	for worker: Dictionary in workers:
		if str(worker.get("hex", "")) != hex_id or worker.get("disorganized", false) == true:
			local = false
		strongest_re = maxf(strongest_re,
			float(worker.get("printedRe", 0.0)) - float(worker.get("stepsLost", 0)))
	if local and strongest_re >= 1.0:
		return true
	return worker_ids.size() == 1 and Hedgehogs.can_engineer_at(
		state, side, str(worker_ids[0]), hex_id, graph)


## 按来源数分层列付款组合：先单源，再多源；每行只带真实存在的 T。
static func _build_rows(hex_id: String, worker_ids: Array, sources: Array) -> Array:
	var usable: Array = []
	for source: Dictionary in sources:
		if int(source.get("tokens", 0)) > 0:
			usable.append(source)
	if usable.is_empty():
		return []
	var subsets: Array = []
	_subsets(usable, 3, subsets)
	var seen := {}
	var rows: Array = []
	for subset: Array in subsets:
		var plan := _plan(subset, Hedgehogs.BUILD_COST)
		if plan.is_empty():
			continue
		var signature := ""
		var labels: Array = []
		for payment: Dictionary in plan:
			signature += "%s:%d|" % [str(payment.dumpId), int(payment.tokens)]
			labels.append("%s %dT" % [_tail(str(payment.dumpId)), int(payment.tokens)])
		if seen.has(signature):
			continue
		seen[signature] = true
		rows.append({"label": "构筑环形工事 · 格 %s（%dT · %s）" % [
			hex_id, Hedgehogs.BUILD_COST, " + ".join(labels)],
			"action": {"type": TYPE, "operation": "build", "hex": hex_id,
				"unitIds": worker_ids.duplicate(), "payments": plan}})
		if rows.size() >= 8:
			break
	return rows


static func _subsets(sources: Array, max_sources: int, out: Array) -> void:
	var count := sources.size()
	for first in range(count):
		out.append([sources[first]])
	if max_sources >= 2:
		for first in range(count):
			for second in range(first + 1, count):
				out.append([sources[first], sources[second]])
	if max_sources >= 3:
		for first in range(count):
			for second in range(first + 1, count):
				for third in range(second + 1, count):
					out.append([sources[first], sources[second], sources[third]])


static func _plan(subset: Array, total: int) -> Array:
	var plan: Array = []
	var left := total
	for source: Dictionary in subset:
		var take := mini(int(source.get("tokens", 0)), left)
		if take <= 0:
			continue
		plan.append({"dumpId": str(source.get("dumpId", "")), "tokens": take})
		left -= take
		if left == 0:
			return plan
	return []


static func _tail(id: String) -> String:
	var parts := id.split(":")
	return parts[parts.size() - 1] if parts.size() > 1 else id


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