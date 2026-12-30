extends RefCounted

## L3（东线联动层）：§19.0f 海运（Sea Cap）+ §19.0a 装卸共用港口容量台账。
## 条款：§19.0f（1 点海运力 = 1 SP、单位须 Move Mode、仅 Movement Phase、装卸前后均不得移动、
##      敌方 ZOC 使港口无法使用 Sea Cap）、§19.0a（单相位装卸共用同一容量额度，不留余量跨相位）、
##      §4.7a（1 SP = 4T）、§19.0c（命中折档容量）。
##
## 分工：判据全在 L1，本文件只装配与回灌 ——
##   两港须港口且友方 · 货载当量 · Move Mode 一致 · 装卸前后未移动 · 舰船不走海运 ·
##   出发/到达港各扣一次容量台账 · Sea Cap 按方按阶段记账 → `actions/naval_actions.gd::plan_sealift`；
##   Sea Cap 底值 `{side: SP}` → `game.seaCap`（按联动包剧本印值，见 `merged_campaign._sea_cap_table`）。
##
## 本层补 L1 在合并盘面上取不到的两件事：
##   ① **港口 ZOC 事实**：L1 `_enemy_zoc`/`_zoc_negated` 优先读港口字典的 `enemyZoc`/
##      `zocNegatedByFriendly`，而合并库港口行（`merged_ports.gd::port_input`）只有印值与命中，
##      不补这两个键的话敌方 ZOC 港仍能海运（§19.0f-E 直接失效）。
##   ② **Sea Cap 底值**：合并盘面无剧本 `seaCap` 状态，底值由 L3 装配时算好写进 `game.seaCap`。
##
## 回灌三本账（漏灌任一项都会让状态自相矛盾）：
##   `game.units`        只回灌 L1 改过的 `hex`/`navalMovedPhase`/`sealifted` ——
##                       `state.units` 是**归一视图**，整件写回会把归一后的 `combat/allowance/re`
##                       落到原始件上（与移动链 `merged_movement._write_back` 同口径）；
##   `game.sealiftUsed`  Sea Cap 阶段台账（键 `turn|phase|side`，由 L1 `_phase_key` 生成）；
##   `game.portLedgers`  装卸容量台账（键 `turn|phase|hex`，由 L1 `_ledger_key` 生成）；
##   `game.groundActivity.spent` 载货单位本阶段用掉的全部 MP（`_is_moved` 据此判「已动」）。
##
## 未接：实盘动作入口（`merged_projection.modules` 仍空）、船运两港须同一海区的连线判据
## （L1 本就不查，本层不另立）、两栖 ALT（§18.5）与登陆船装卸（§18.4）另属 L1 其它子链。

const Result := preload("res://scripts/core/result.gd")
const NavalActions := preload("res://scripts/rules/series/actions/naval_actions.gd")
const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")
const MergedPorts := preload("res://works/linked-campaigns/rules/merged_ports.gd")
const MergedPortOps := preload("res://works/linked-campaigns/runtime/merged_port_ops.gd")

const ACTIONS := ["sealift", "sea-lift"]
## 台账键名（与 `merged_ports.gd::OPS_KEY` 分开：那是降容/修理的回合标记，不是容量用量）。
const LEDGER_KEY := "portLedgers"
const USED_KEY := "sealiftUsed"
## L1 在海运成功时改动的单位字段（其余字段一律不回灌，见文件头）。
const UNIT_FIELDS := ["hex", "navalMovedPhase", "sealifted"]


## §19.0f：海运力底值（SP）。缺 `game.seaCap` 或该方缺键返回 0 —— 海运整链按 0 拒，
## 不拿别的作品值顶替（两档 tfb-ttw 剧本未给印值，属数据缺口，见 README 遗留）。
static func sea_cap_of(game: Dictionary, side: String) -> float:
	var raw: Variant = game.get("seaCap", {})
	if raw is Dictionary:
		return float((raw as Dictionary).get(side, 0.0))
	return 0.0


## §19.0a/§4.5a：港口 ZOC 事实（原始敌方 ZOC 格集 + 本方战斗单位所在格集）。
## 邻接表直取 `game.board.neighbors`（封版库已装好），不为 ZOC 重建盘面。
static func zoc_facts(game: Dictionary, view: Dictionary, side: String) -> Dictionary:
	var units: Variant = view.get("units", {})
	var raw: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var neighbors: Dictionary = raw.get("neighbors", {}) if raw.get("neighbors") is Dictionary else {}
	return MergedPorts.zoc_facts(units if units is Dictionary else {}, side, neighbors)


## 合并港口字典 + ZOC 两键（L1 优先读港口字典，缺键才走 `enemyZocAt`/`zocNegatedAt` 回调）。
## **不得**顺手补 `friendly`：`naval_actions._port_friendly` 见到 `friendly` 键就直接采信，
## 会跳过 `control` 比较，等于让任意港都成友方港。
static func port_at(game: Dictionary, hex: String, facts: Dictionary = {}) -> Dictionary:
	var port := MergedPortOps.port_at(game, hex)
	if port.is_empty():
		return {}
	var raw_zoc: Array = facts.get("zoc", []) if facts.get("zoc") is Array else []
	var friendly: Dictionary = facts.get("friendly", {}) if facts.get("friendly") is Dictionary else {}
	port["enemyZoc"] = raw_zoc.has(hex)
	port["zocNegatedByFriendly"] = bool(friendly.get(hex, false))
	return port


## 合并状态 → L1 海运认的 state：在 `merged_port_ops.state_of` 之上补两本海运台账。
## `units` 只装本次要判的单位（L1 按 id 取；深拷贝全表会让每个动作复制上千算子）。
static func state_of(game: Dictionary, view: Dictionary, side: String,
		unit_ids: Array) -> Dictionary:
	var state := MergedPortOps.state_of(game, view, side, unit_ids)
	state[LEDGER_KEY] = (game.get(LEDGER_KEY, {}) as Dictionary).duplicate(true) \
		if game.get(LEDGER_KEY) is Dictionary else {}
	state[USED_KEY] = (game.get(USED_KEY, {}) as Dictionary).duplicate(true) \
		if game.get(USED_KEY) is Dictionary else {}
	return state


## 海运 context：`seaCap` 传本方的**标量**（L1 `_sea_cap` 对 float 直接采信，对字典按 side 取，
## 传标量可以避免 side 传错时静默取到对方额度）；`ports` 是已算好的港口字典，供 `portAt` 复用。
static func context_of(game: Dictionary, view: Dictionary, side: String, unit_ids: Array,
		facts: Dictionary, ports: Dictionary = {}) -> Dictionary:
	var state := state_of(game, view, side, unit_ids)
	var cached: Dictionary = ports
	return {
		"state": state,
		"actor": side,
		"phase": str(state.get("phase", "")),
		"turn": str(state.get("turn", "")),
		"seaCap": sea_cap_of(game, side),
		"definitions": MergedPortOps.definitions_of(game, view, unit_ids),
		"portAt": func(target: String) -> Dictionary:
			if cached.has(target) and cached[target] is Dictionary:
				return (cached[target] as Dictionary).duplicate(true)
			return port_at(game, target, facts),
	}


## 提交一次海运：`action` 认 `{type, unitIds|unitId, origin, destination}`。
static func apply(game: Dictionary, view: Dictionary, side: String, action: Dictionary) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	# 行动方闸门（与港口作业/供油/炮击同码同口径）：L1 `plan_sealift` 只判 `unit.side == actor`。
	var actor := str(MergedCampaign.phase_actor(game))
	if actor != "" and actor != side:
		return Result.failure("link:action-actor", "当前阶段须由 %s 行动" % actor)
	var kind := str(action.get("type", "sealift"))
	if not ACTIONS.has(kind):
		return Result.failure("link:sealift", "海运动作不认识：%s" % kind)
	var unit_ids := _unit_ids(action)
	if unit_ids.is_empty():
		return Result.failure("link:sealift", "未指定海运单位")
	var origin := str(action.get("origin", ""))
	var destination := str(action.get("destination", action.get("to", action.get("target", ""))))
	var facts := zoc_facts(game, view, side)
	var ports := {}
	for hex: String in [origin, destination]:
		if hex == "":
			continue
		var port := port_at(game, hex, facts)
		if not port.is_empty():
			ports[hex] = port
	var context := context_of(game, view, side, unit_ids, facts, ports)
	var planned: Dictionary = NavalActions.plan_sealift(context, action)
	if not bool(planned.get("ok", false)):
		return planned
	# L1 的 `Result.success` 把 `{patch, report}` 放在 `value` 里，不是顶层（港口作业同口径）。
	var value_v: Variant = planned.get("value", {})
	return write_back(game, side, value_v if value_v is Dictionary else {})


## 把 L1 patch 回灌成合并层四本账，并在成功后记一条历史。
static func write_back(game: Dictionary, side: String, planned: Dictionary) -> Dictionary:
	var patch_v: Variant = planned.get("patch", {})
	var report_v: Variant = planned.get("report", {})
	if not patch_v is Dictionary:
		return Result.failure("link:sealift", "海运未产出 patch")
	var patch: Dictionary = patch_v
	var moved := _write_units(game, patch.get("unitUpserts", null))
	var sets_v: Variant = patch.get("stateSets", {})
	if sets_v is Dictionary:
		var sets: Dictionary = sets_v
		if sets.get(USED_KEY) is Dictionary:
			game[USED_KEY] = (sets.get(USED_KEY) as Dictionary).duplicate(true)
		if sets.get(LEDGER_KEY) is Dictionary:
			game[LEDGER_KEY] = (sets.get(LEDGER_KEY) as Dictionary).duplicate(true)
		if sets.get("spent") is Dictionary:
			_merge_spent(game, sets.get("spent") as Dictionary)
	if not moved.is_empty():
		var logs_v: Variant = patch.get("logs", [])
		var text := ""
		if logs_v is Array:
			var parts := PackedStringArray()
			for raw: Variant in (logs_v as Array):
				parts.append(str(raw))
			text = "；".join(parts)
		_log(game, "sealift", {"side": side, "units": moved.duplicate(),
			"report": (report_v as Dictionary).duplicate(true) if report_v is Dictionary else {},
			"text": text})
	return Result.success({"patch": patch,
		"report": report_v if report_v is Dictionary else {}, "moved": moved})


## 本港此刻可海运的货（只读，供共享 UI 画按钮）：逐单位拿 L1 `plan_sealift` 试算。
## 目的地由界面另选，故候选按「已指定起讫港」给（`plan_sealift` 两港齐判，本层不复制判据）。
## 容量字段取 L1 report 的 `originCapacityT`/`destinationCapacityT`（已含命中折档、ZOC 归零与
## ratios），**不要**用印值 ×4 自算——那会把被折档或 ZOC 关停的港显示成满容量；全候选被拒时给 0。
static func options(game: Dictionary, view: Dictionary, side: String, origin: String,
		destination: String) -> Dictionary:
	var facts := zoc_facts(game, view, side)
	var ports := {}
	for hex: String in [origin, destination]:
		if hex == "":
			continue
		var port := port_at(game, hex, facts)
		if not port.is_empty():
			ports[hex] = port
	if ports.size() < 2:
		return {}
	var units_v: Variant = view.get("units", {})
	if not units_v is Dictionary:
		return {}
	var units: Dictionary = units_v
	var candidates: Array = []
	for raw_id: Variant in units.keys():
		var unit: Variant = units[raw_id]
		if not unit is Dictionary:
			continue
		if str((unit as Dictionary).get("side", "")) != side:
			continue
		if str((unit as Dictionary).get("status", "")) != "on-map":
			continue
		if str((unit as Dictionary).get("hex", "")) != origin:
			continue
		candidates.append(str(raw_id))
	var out: Array = []
	var costs := {}
	var origin_capacity_t := 0.0
	var destination_capacity_t := 0.0
	for raw_id: Variant in candidates:
		var unit_id := str(raw_id)
		var action := {"unitIds": [unit_id], "origin": origin, "destination": destination}
		var context := context_of(game, view, side, [unit_id], facts, ports)
		var planned: Dictionary = NavalActions.plan_sealift(context, action)
		if not bool(planned.get("ok", false)):
			continue
		var value_v: Variant = planned.get("value", {})
		var report_v: Variant = (value_v as Dictionary).get("report", {}) if value_v is Dictionary else {}
		var report: Dictionary = report_v if report_v is Dictionary else {}
		out.append(unit_id)
		costs[unit_id] = float(report.get("cost", 0.0))
		if origin_capacity_t <= 0.0:
			origin_capacity_t = float(report.get("originCapacityT", 0.0))
			destination_capacity_t = float(report.get("destinationCapacityT", 0.0))
	return {
		"origin": origin,
		"destination": destination,
		"units": out,
		"costs": costs,
		"seaCap": sea_cap_of(game, side),
		"used": _used_of(game, view, side),
		"originCapacityT": origin_capacity_t,
		"destinationCapacityT": destination_capacity_t,
	}


## 本阶段已用海运力（只读；键格式归 L1 `_phase_key`，这里按同一格式拼）。
static func _used_of(game: Dictionary, view: Dictionary, side: String) -> float:
	var used_v: Variant = game.get(USED_KEY, {})
	if not used_v is Dictionary:
		return 0.0
	var cursor: Variant = view.get("cursor", {})
	var phase := str((cursor as Dictionary).get("phase", "")) if cursor is Dictionary else ""
	var key := "%s|%s|%s" % [str(game.get("turn", "")), phase, side]
	return float((used_v as Dictionary).get(key, 0.0))


static func _unit_ids(action: Dictionary) -> Array:
	var raw: Variant = action.get("unitIds", action.get("ids", []))
	var out: Array = []
	if raw is Array:
		for item: Variant in (raw as Array):
			if str(item) != "":
				out.append(str(item))
	elif raw is String and str(raw) != "":
		out.append(str(raw))
	if out.is_empty() and str(action.get("unitId", "")) != "":
		out.append(str(action.get("unitId", "")))
	return out


## 只回灌 L1 改过的字段（视图归一值不得落到原始件，见文件头）。
static func _write_units(game: Dictionary, upserts: Variant) -> Array:
	var units_v: Variant = game.get("units", {})
	if not upserts is Dictionary or not units_v is Dictionary:
		return []
	var moved: Array = []
	for raw_id: Variant in (upserts as Dictionary).keys():
		var unit_id := str(raw_id)
		var row: Variant = (upserts as Dictionary)[raw_id]
		if not row is Dictionary:
			continue
		var raw: Variant = (units_v as Dictionary).get(unit_id)
		if not raw is Dictionary:
			continue
		for key: String in UNIT_FIELDS:
			if (row as Dictionary).has(key):
				(raw as Dictionary)[key] = (row as Dictionary)[key]
		moved.append(unit_id)
	return moved


## 本阶段用掉的 MP 写回 `game.groundActivity.spent`（保留该账本其它键：空袭运载、ZOC 抵消等）。
static func _merge_spent(game: Dictionary, spent: Dictionary) -> void:
	var activity_v: Variant = game.get("groundActivity")
	var activity: Dictionary = (activity_v as Dictionary).duplicate(true) \
		if activity_v is Dictionary else {}
	var rows_v: Variant = activity.get("spent", {})
	var rows: Dictionary = (rows_v as Dictionary).duplicate(true) if rows_v is Dictionary else {}
	for raw_id: Variant in spent.keys():
		rows[str(raw_id)] = spent[raw_id]
	activity["spent"] = rows
	game["groundActivity"] = activity


static func _log(game: Dictionary, event: String, data: Dictionary) -> void:
	if not game.get("historyLog") is Array:
		game["historyLog"] = []
	(game["historyLog"] as Array).append({"turn": int(game.get("turn", 1)),
		"event": event, "data": data})
