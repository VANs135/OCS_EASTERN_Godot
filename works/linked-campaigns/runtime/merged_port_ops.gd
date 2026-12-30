extends RefCounted

## L3（东线联动层）：§19.0c 港口降容 / §19.0d 港口修理（Construction，移动阶段）。
## 条款：§4.7a（1 SP = 4T）、§13.8d（工程兵两格步行 MP 内）、§19.0c、§19.0d、
##       §19.0a（命中上限 4 与折档容量）、ch16（先手移动阶段可做事项含修理港口）。
##
## 分工：判据全在 L1，本文件只装配与回灌 ——
##   位置（港格 / 工程兵两格步行）· 本阶段未移动 · 每港每回合一次 ·
##   修理成本（1 SP / 点，§19.0d）→ `actions/naval_actions.gd::plan_port_work`；
##   命中上限与折档容量 → `series/naval/ports.gd`；
##   合并层携带量的港口字典（印值 + `portDamage` + `portOps` 回合标记）→ `rules/merged_ports.gd`。
##
## 回灌三本账（漏灌任一项都会让状态自相矛盾）：
##   `game.portDamage`  命中（`hex → 0..4`，与炮击共用）；
##   `game.portOps`     本回合已修/已降标记，供 L1 判「每港每回合一次」与共享 UI 置灰；
##   `game.dumps`       修理付款（L1 把扣账放在 patch 的 `dumpUpserts`，不放进 `stateSets`）。
##
## 未接：降容/修理后的容量消费者（海运 §19.0f、装货 §19.0a 台账、补给源 §19.0e）
## 仍在各自动作链里，本层只保证球门（`portDamage`/`portOps`）随动作正确落盘。

const Result := preload("res://scripts/core/result.gd")
const NavalActions := preload("res://scripts/rules/series/actions/naval_actions.gd")
const Ports := preload("res://scripts/rules/series/naval/ports.gd")
const Activity := preload("res://scripts/rules/series/ground_activity.gd")
const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")
const MergedPorts := preload("res://works/linked-campaigns/rules/merged_ports.gd")

const OPS_KEY := MergedPorts.OPS_KEY
const ACTIONS := ["port-work", "port-repair", "port-reduce"]
const OPERATION_OF := {"port-repair": "repair", "port-reduce": "reduce"}
## §19.0d：修 1 点耗 1 SP；§4.7a 1 SP = 4T。
const REPAIR_COST_T := 4.0
const MARK_KEYS := ["repairedTurn", "reducedTurn"]
## 候选预筛半径（邻接跳数）：工程兵可在港格两格步行 MP 内作业（§13.8d）。
## 步行 MP 取费最低 0.5/格（道路/车道），2 MP 最多跨越 4 格，故半径 4 是**完整上界**、
## 不会漏掉任何沿路可达的工兵；只用来少试算几次，能不能做仍由 L1 `plan_port_work` 判。
const CANDIDATE_RADIUS := 4


## 合并状态 → L1 港口作业认的 state（只读；写回走 patch）。
## `units` 只装本次要判的单位（L1 按 id 取，深拷贝全表会让每动作都复制上千算子）；
## `spent` 与地面移动同源（`groundActivity.spent`），「本阶段已动」口径与 L1 移动链一致。
static func state_of(game: Dictionary, view: Dictionary, side: String, unit_ids: Array) -> Dictionary:
	var cursor: Dictionary = view.get("cursor", {}) if view.get("cursor") is Dictionary else {}
	var all_units: Variant = view.get("units", {})
	var units := {}
	if all_units is Dictionary:
		for raw_id: Variant in unit_ids:
			var unit_id := str(raw_id)
			var unit: Variant = (all_units as Dictionary).get(unit_id)
			if unit is Dictionary:
				units[unit_id] = (unit as Dictionary).duplicate(true)
	var dumps: Variant = game.get("dumps", {})
	var activity: Variant = Activity.activity(view)
	var spent: Variant = (activity as Dictionary).get("spent", {}) if activity is Dictionary else {}
	return {
		"units": units,
		"dumps": (dumps as Dictionary).duplicate(true) if dumps is Dictionary else {},
		"turn": int(game.get("turn", 1)),
		"phase": str(cursor.get("phase", "")),
		"phasing": side,
		"spent": (spent as Dictionary).duplicate(true) if spent is Dictionary else {},
	}


## 只把要点名的单位定义装进 context（`Support.definition_of` 按 `unit.definitionId` 查），
## 并把印面事实 `stats.abilities` 提到顶层 `abilities` —— L1 `_engineer_capable` 读顶层键，
## 不提升的话合并库里 67 个印面写 `engineering` 的工兵（Pontoon/Rail Repair 等）会被判成「非工程兵」。
## 入参是**单位实例 id**（`mc:u:620` 之类），定义表的键是 `definitionId`，必须先换算。
static func definitions_of(game: Dictionary, view: Dictionary, unit_ids: Array) -> Dictionary:
	var defs: Variant = game.get("openingUnitDefinitions", {})
	if not defs is Dictionary:
		return {}
	var units: Variant = view.get("units", {})
	if not units is Dictionary:
		return {}
	var out := {}
	for raw_id: Variant in unit_ids:
		var unit_id := str(raw_id)
		var unit: Variant = (units as Dictionary).get(unit_id)
		if not unit is Dictionary:
			continue
		var uid := str((unit as Dictionary).get("definitionId", ""))
		if uid == "" or out.has(uid):
			continue
		var raw: Variant = (defs as Dictionary).get(uid)
		if not raw is Dictionary:
			continue
		var definition: Dictionary = raw
		var stats: Variant = definition.get("stats")
		if stats is Dictionary and (stats as Dictionary).get("abilities") is Array:
			var lifted: Dictionary = definition.duplicate()
			lifted["abilities"] = ((stats as Dictionary).get("abilities") as Array).duplicate()
			out[uid] = lifted
		else:
			out[uid] = definition
	return out


## 合并港口字典（印值 + 命中 + 回合标记 + 修理单价）；非港口格返回空字典。
static func port_at(game: Dictionary, hex: String) -> Dictionary:
	var port := MergedPorts.port_input(game, hex)
	if port.is_empty():
		return {}
	var ops: Variant = game.get(OPS_KEY, {})
	if ops is Dictionary:
		var marks: Variant = (ops as Dictionary).get(hex)
		if marks is Dictionary:
			for key: String in MARK_KEYS:
				var value := str((marks as Dictionary).get(key, ""))
				if value != "":
					port[key] = value
	port["repairCostT"] = REPAIR_COST_T
	return port


## 港口作业 context：判据全交给 L1，本层只供 state/dumps/定义/盘面与 `portAt` 回调。
## `port` 非空时作为该港的现成港口字典复用（候选试算与提交前已算过，别让 L1 每次都经回调控普查）。
static func context_of(game: Dictionary, view: Dictionary, side: String, unit_ids: Array,
		walk_board: Dictionary, port: Dictionary = {}) -> Dictionary:
	var state := state_of(game, view, side, unit_ids)
	var cached: Dictionary = port
	return {
		"state": state,
		"actor": side,
		"phase": str(state.get("phase", "")),
		"turn": str(state.get("turn", "")),
		"definitions": definitions_of(game, view, unit_ids),
		"board": walk_board,
		"portAt": func(target: String) -> Dictionary:
			if not cached.is_empty() and str(cached.get("hex", "")) == target:
				return cached.duplicate(true)
			return port_at(game, target),
	}


## 提交一次港口作业（降容或修理）：`action` 认 `{type, hex, unitId, dumpId?, operation?}`。
static func apply(game: Dictionary, view: Dictionary, side: String, action: Dictionary,
		walk_board: Dictionary) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	# 行动方闸门（与供油/炮击同码同口径）：L1 `plan_port_work` 只判 `unit.side == actor`，
	# 不判 actor 是否当前行动方；缺这道门，非行动方能在他方移动阶段修/降港口，
	# 并把对方的「每港每回合一次」额度一起占掉（台账不可回滚）。
	var actor := str(MergedCampaign.phase_actor(game))
	if actor != "" and actor != side:
		return Result.failure("link:action-actor", "当前阶段须由 %s 行动" % actor)
	var kind := str(action.get("type", ""))
	if not ACTIONS.has(kind):
		return Result.failure("link:port-work", "港口作业动作不认识：%s" % kind)
	var operation := str(action.get("operation", OPERATION_OF.get(kind, "")))
	if operation != "reduce" and operation != "repair":
		return Result.failure("link:port-work",
			"`port-work` 须带 operation（reduce/repair），本次为「%s」" % operation)
	var hex := str(action.get("hex", ""))
	if hex == "":
		return Result.failure("link:port-work", "未指定港口格")
	var unit_id := str(action.get("unitId", ""))
	if unit_id == "":
		return Result.failure("link:port-work", "未指定执行港口作业的单位")
	# 目标闸门：作业只能打本方控制的港（降容＝自毁港口、修理＝修本方设施），
	# 与炮击目标那边的「本方港不得作设施目标」同属 L3 的目标归属职责；L1 判据不看控制方。
	# 同时把港口字典就地算一次，经 `context_of` 复用，免得 L1 的 `portAt` 回调再做一遍全单位普查。
	var port := port_at(game, hex)
	if port.is_empty():
		return Result.failure("naval:port-work", "该格没有港口")
	var owner := str(port.get("control", ""))
	if owner != side:
		return Result.failure("link:port-owner",
			"只能对本方控制的港口作业（该港控制方：%s）" % (owner if owner != "" else "未知"))
	# §19.0a 命中上限 4 点：已达上限时降容等于白做，却会占掉该港本回合唯一一次降容额度
	# （L1 `can_reduce_port` 不判上限，`port_after_hits` 只 clamp），故在目标闸门里一并挡。
	if operation == "reduce" and not _hits_below_cap(port):
		return Result.failure("naval:port-work",
			"港口伤害已满 %d 点，降容无效" % Ports.port_max_hits())
	var context := context_of(game, view, side, [unit_id], walk_board, port)
	var planned: Dictionary = NavalActions.plan_port_work(context, hex, operation, action)
	if not bool(planned.get("ok", false)):
		return planned
	var value: Variant = planned.get("value", {})
	return write_back(game, value if value is Dictionary else {})


## 把 L1 patch 回灌成合并层三本账，并在成功后记一条历史。
static func write_back(game: Dictionary, planned: Dictionary) -> Dictionary:
	var patch: Variant = planned.get("patch", {})
	var report: Variant = planned.get("report", {})
	if not patch is Dictionary:
		return Result.failure("link:port-work", "港口作业未产出 patch")
	var sets: Variant = (patch as Dictionary).get("stateSets", {})
	var changed: Array = []
	if sets is Dictionary and (sets as Dictionary).get("ports") is Dictionary:
		var ports: Dictionary = (sets as Dictionary).get("ports")
		var damage: Variant = game.get("portDamage", {})
		var damage_rows: Dictionary = damage if damage is Dictionary else {}
		var ops: Variant = game.get(OPS_KEY, {})
		var ops_rows: Dictionary = ops if ops is Dictionary else {}
		for raw_hex: Variant in ports.keys():
			var row: Variant = ports[raw_hex]
			if not row is Dictionary:
				continue
			var hex := str(raw_hex)
			damage_rows[hex] = int((row as Dictionary).get("hits", 0))
			var marks := {}
			for key: String in MARK_KEYS:
				var value := str((row as Dictionary).get(key, ""))
				if value != "":
					marks[key] = value
			if marks.is_empty():
				ops_rows.erase(hex)
			else:
				ops_rows[hex] = marks
			changed.append(hex)
		game["portDamage"] = damage_rows
		game[OPS_KEY] = ops_rows
	_write_dumps(game, (patch as Dictionary).get("dumpUpserts", null),
		(patch as Dictionary).get("dumpRemoves", null))
	if not changed.is_empty():
		var logs: Variant = (patch as Dictionary).get("logs", [])
		var text := ""
		if logs is Array:
			var parts := PackedStringArray()
			for raw: Variant in (logs as Array):
				parts.append(str(raw))
			text = "；".join(parts)
		_log(game, "port-work", {"hexes": changed.duplicate(), "text": text,
			"report": (report as Dictionary).duplicate(true) if report is Dictionary else {}})
	return Result.success({"patch": patch,
		"report": report if report is Dictionary else {},
		"changed": changed})


## 修理付款：L1 把扣账放在 `dumpUpserts`/`dumpRemoves`（不是 `stateSets`），漏灌＝免费修理。
static func _write_dumps(game: Dictionary, upserts: Variant, removes: Variant) -> void:
	if not upserts is Dictionary and not removes is Array:
		return
	var dumps: Variant = game.get("dumps", {})
	var rows: Dictionary = dumps if dumps is Dictionary else {}
	if upserts is Dictionary:
		for raw_id: Variant in (upserts as Dictionary).keys():
			var row: Variant = (upserts as Dictionary)[raw_id]
			if row is Dictionary:
				rows[str(raw_id)] = (row as Dictionary).duplicate(true)
	if removes is Array:
		for raw_id: Variant in (removes as Array):
			rows.erase(str(raw_id))
	game["dumps"] = rows


## 本港此刻的作业候选（只读，供共享 UI 画按钮）：逐单位拿 L1 `plan_port_work` 试算，
## 本层不复制任何判据，只负责挑出「值得试算」的单位（本方、在盘、港格或两跳内）。
## 港口字典只算一次并传给每次试算（`context_of` 的 `portAt` 复用），否则每个候选都会经回调
## 重跑一遍 `MergedControl.control_of` 的全单位普查（18 港实测：修前合计 719 ms，最差 53.9 ms）。
static func options(game: Dictionary, view: Dictionary, side: String, hex: String,
		walk_board: Dictionary) -> Dictionary:
	var port := port_at(game, hex)
	if port.is_empty():
		return {}
	var candidates := _candidate_unit_ids(view, side, hex, walk_board)
	var hits := int(port.get("hits", 0))
	var repair_units: Array = []
	var reduce_units: Array = []
	var dumps := _sp_dump_ids(game, side)
	for raw_id: Variant in candidates:
		var unit_id := str(raw_id)
		if hits > 0 and not dumps.is_empty():
			var repair_action := {"unitId": unit_id, "dumpId": str(dumps[0])}
			if _plan_ok(game, view, side, hex, "repair", repair_action, walk_board, port):
				repair_units.append(unit_id)
		if _hits_below_cap(port) \
				and _plan_ok(game, view, side, hex, "reduce", {"unitId": unit_id}, walk_board, port):
			reduce_units.append(unit_id)
	return {
		"port": port,
		"repair": {"unitIds": repair_units, "dumps": dumps, "costT": REPAIR_COST_T},
		"reduce": {"unitIds": reduce_units},
	}


## §19.0a：命中上限 4 点（`apply` 与 `options` 共用，免得候选不给按钮、接口却能白做一次）。
static func _hits_below_cap(port: Dictionary) -> bool:
	return int(port.get("hits", 0)) < Ports.port_max_hits()


static func _plan_ok(game: Dictionary, view: Dictionary, side: String, hex: String,
		operation: String, action: Dictionary, walk_board: Dictionary,
		port: Dictionary = {}) -> bool:
	var context := context_of(game, view, side, [str(action.get("unitId", ""))], walk_board, port)
	var planned: Dictionary = NavalActions.plan_port_work(context, hex, operation, action)
	return bool(planned.get("ok", false))


## 候选预筛（不是判据）：本方在盘、且在港格或两跳邻域内。
static func _candidate_unit_ids(view: Dictionary, side: String, hex: String,
		walk_board: Dictionary) -> Array:
	var near := _neighborhood(hex, walk_board, CANDIDATE_RADIUS)
	var units: Variant = view.get("units", {})
	if not units is Dictionary:
		return []
	var out: Array = []
	for raw_id: Variant in (units as Dictionary).keys():
		var unit: Variant = (units as Dictionary)[raw_id]
		if not unit is Dictionary:
			continue
		if str((unit as Dictionary).get("side", "")) != side:
			continue
		if str((unit as Dictionary).get("status", "")) != "on-map":
			continue
		if not near.has(str((unit as Dictionary).get("hex", ""))):
			continue
		out.append(str(raw_id))
	return out


## 两跳邻域（含自身）；邻接表来自 L3 盘面拓扑，只用来筛候选。
static func _neighborhood(hex: String, walk_board: Dictionary, radius: int) -> Dictionary:
	var neighbors: Variant = walk_board.get("neighbors", {})
	var seen := {hex: true}
	if not neighbors is Dictionary:
		return seen
	var frontier: Array = [hex]
	for _step in radius:
		var next: Array = []
		for raw_hex: Variant in frontier:
			var rows: Variant = (neighbors as Dictionary).get(str(raw_hex), [])
			if not rows is Array:
				continue
			for raw_next: Variant in (rows as Array):
				var neighbor := str(raw_next)
				if seen.has(neighbor):
					continue
				seen[neighbor] = true
				next.append(neighbor)
		frontier = next
	return seen


## 本方可用于修理付款的补给堆（tokens ≥ 1 SP）。
static func _sp_dump_ids(game: Dictionary, side: String) -> Array:
	var dumps: Variant = game.get("dumps", {})
	if not dumps is Dictionary:
		return []
	var out: Array = []
	for raw_id: Variant in (dumps as Dictionary).keys():
		var row: Variant = (dumps as Dictionary)[raw_id]
		if not row is Dictionary:
			continue
		if str((row as Dictionary).get("side", "")) != side:
			continue
		if float((row as Dictionary).get("tokens", 0.0)) >= REPAIR_COST_T:
			out.append(str(raw_id))
	return out


static func _log(game: Dictionary, event: String, data: Dictionary) -> void:
	if not game.get("historyLog") is Array:
		game["historyLog"] = []
	(game["historyLog"] as Array).append({"turn": int(game.get("turn", 1)),
		"event": event, "data": data})
