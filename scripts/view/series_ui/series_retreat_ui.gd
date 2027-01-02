extends RefCounted

## 9.12 撤退落点共享交互模型：当前单位、候选落点与逐格后果、暂选结果、回选与按方确认。
## 只读规则层给出的整方预演（起点、落点、路径、后果）；输出选择态与命令形状。
## 选择与提交分离：暂选只改本地 state，不写权威状态、不消耗修订或骰序。

static func plan_key(plan: Dictionary) -> String:
	if str(plan.get("key", "")) != "":
		return str(plan.get("key"))
	var parts: Array = []
	for raw: Variant in _rows(plan):
		var row: Dictionary = raw
		var dests: Array = []
		for raw_dest: Variant in _array(row.get("destinations", [])):
			var dest: Dictionary = raw_dest if raw_dest is Dictionary else {}
			dests.append("%s:%s" % [str(dest.get("hex", "")), ",".join(_array(dest.get("path", [])))])
		dests.sort()
		parts.append("%s@%s=%s" % [str(row.get("id", "")), str(row.get("from", "")), ";".join(dests)])
	parts.sort()
	return "%s|%d|%s" % [str(plan.get("side", "")), int(plan.get("distance", 0)), "/".join(parts)]


## 从规则层整方预演建立暂选态。初始不预选；当前单位取名单里第一枚需选的单位。
static func create(plan: Dictionary) -> Dictionary:
	var order: Array = []
	var rows := {}
	for raw: Variant in _rows(plan):
		var source: Dictionary = raw
		var id := str(source.get("id", ""))
		if id == "" or rows.has(id):
			continue
		var dests: Array = []
		for raw_dest: Variant in _array(source.get("destinations", [])):
			var dest: Dictionary = raw_dest if raw_dest is Dictionary else {}
			if str(dest.get("hex", "")) == "":
				continue
			dests.append({"hex": str(dest.get("hex", "")),
				"path": _array(dest.get("path", [])).duplicate(),
				"outcome": _outcome(dest.get("outcome", {}))})
		order.append(id)
		rows[id] = {"id": id, "from": str(source.get("from", "")), "destinations": dests,
			"noLanding": dests.is_empty()}
	var state := {"key": plan_key(plan), "side": str(plan.get("side", "")),
		"distance": int(plan.get("distance", 0)), "hex": str(plan.get("hex", "")),
		"order": order, "rows": rows, "current": "", "staged": {}, "lastPath": [],
		"lastOutcome": {}, "stale": [], "closed": false}
	state["current"] = _next_unstaged(state, "")
	return state


static func is_closed(state: Dictionary) -> bool:
	return bool(state.get("closed", false))


static func close(state: Dictionary) -> Dictionary:
	state["closed"] = true
	state["current"] = ""
	return state


## 用规则层新预演刷新候选：暂选仍在（落点与路径不变）则保留；失效的移出并登记为
## 候选失效待重选，同时把当前单位聚焦到第一枚失效单位，供重新点选。
static func refresh(state: Dictionary, plan: Dictionary) -> Dictionary:
	if is_closed(state):
		return {"ok": false, "errorCode": "retreat-closed", "stale": [], "staleIds": []}
	var fresh := create(plan)
	var new_rows: Dictionary = fresh.rows
	var new_order: Array = fresh.order
	var staged: Dictionary = state.get("staged", {})
	var previous_stale: Array = _array(state.get("stale", []))
	var stale: Array = []
	for raw_id: Variant in staged.keys():
		var id := str(raw_id)
		var chosen: Dictionary = staged[raw_id]
		var row: Dictionary = new_rows.get(id, {})
		var found: Dictionary = {}
		for dest: Dictionary in _array(row.get("destinations", [])):
			if str(dest.get("hex", "")) == str(chosen.get("hex", "")) \
					and _same_path(_array(dest.get("path", [])), _array(chosen.get("path", []))):
				found = dest
				break
		if found.is_empty():
			stale.append(id)
		else:
			staged[id] = found
	for id: String in stale:
		staged.erase(id)
	var stale_ids: Array = stale.duplicate()
	for raw_id: Variant in previous_stale:
		var id := str(raw_id)
		if not new_rows.has(id) or staged.has(id) or stale_ids.has(id):
			continue
		stale_ids.append(id)
	var changed := str(state.get("key", "")) != str(fresh.key) or not stale.is_empty()
	state["key"] = str(fresh.key)
	state["side"] = str(fresh.side)
	state["distance"] = int(fresh.distance)
	state["hex"] = str(fresh.hex)
	state["order"] = new_order
	state["rows"] = new_rows
	state["staged"] = staged
	state["stale"] = stale_ids
	var current := str(state.get("current", ""))
	if not stale_ids.is_empty():
		current = str(stale_ids[0]) if new_rows.has(str(stale_ids[0])) else ""
	elif not new_rows.has(current) or staged.has(current):
		current = ""
	if current == "":
		current = _next_unstaged(state, "")
	state["current"] = current
	return {"ok": true, "stale": stale, "staleIds": stale_ids.duplicate(), "changed": changed}


static func current_id(state: Dictionary) -> String:
	if is_closed(state):
		return ""
	var rows: Dictionary = state.get("rows", {})
	var current := str(state.get("current", ""))
	return current if rows.has(current) else ""


## 回选/切换当前单位：点面板行即可改回已选或未选的单位重新选落点。
static func set_current(state: Dictionary, unit_id: String) -> Dictionary:
	if is_closed(state):
		return {"ok": false, "errorCode": "retreat-closed", "message": "本场撤退已结束"}
	var id := str(unit_id)
	var rows: Dictionary = state.get("rows", {})
	if not rows.has(id):
		return {"ok": false, "errorCode": "retreat-unit", "message": "该单位不在撤退名单"}
	if bool((rows[id] as Dictionary).get("noLanding", false)):
		return {"ok": false, "errorCode": "retreat-unit", "message": "该单位无合法落点", "noLanding": true}
	state["current"] = id
	return {"ok": true, "unitId": id}


## 当前单位（或指定单位）的候选落点；只有当前单位的候选会进入地图高亮。
static func candidates(state: Dictionary, unit_id := "") -> Array:
	var id := str(unit_id) if str(unit_id) != "" else str(state.get("current", ""))
	var rows: Dictionary = state.get("rows", {})
	if not rows.has(id):
		return []
	return _array((rows[id] as Dictionary).get("destinations", [])).duplicate(true)


static func candidate_hexes(state: Dictionary, unit_id := "") -> Array:
	var out: Array = []
	for raw: Variant in candidates(state, unit_id):
		var dest: Dictionary = raw if raw is Dictionary else {}
		var hex := str(dest.get("hex", ""))
		if hex != "" and not out.has(hex):
			out.append(hex)
	return out


static func destination_at(state: Dictionary, hex: String, unit_id := "") -> Dictionary:
	for raw: Variant in candidates(state, unit_id):
		var dest: Dictionary = raw if raw is Dictionary else {}
		if str(dest.get("hex", "")) == hex:
			return dest.duplicate(true)
	return {}


## 当前单位候选落点的三色分类：绿＝可绕开；橙＝有 DG / 额外损失；暗红＝被消灭。
static func marks(state: Dictionary) -> Dictionary:
	if is_closed(state):
		return {}
	var out := {}
	for raw: Variant in candidates(state):
		var dest: Dictionary = raw if raw is Dictionary else {}
		var hex := str(dest.get("hex", ""))
		if hex != "":
			out[hex] = category(dest.get("outcome", {}))
	return out


static func category(outcome: Variant) -> String:
	var data: Dictionary = outcome if outcome is Dictionary else {}
	if bool(data.get("destroyed", false)):
		return "doomed"
	if int(data.get("zocEntries", 0)) > 0 or bool(data.get("dgGained", false)) \
			or int(data.get("stepsLost", 0)) > 0:
		return "zoc"
	return "safe"


## 规则层后果转成玩家可读文字：DG、额外损失、被消灭。
static func outcome_text(outcome: Variant) -> String:
	var data: Dictionary = outcome if outcome is Dictionary else {}
	if bool(data.get("destroyed", false)):
		return "结果：被消灭"
	var parts: Array = []
	if int(data.get("zocEntries", 0)) > 0:
		parts.append("进 ZOC·DG")
	elif bool(data.get("dgGained", false)):
		parts.append("触发 DG")
	if int(data.get("stepsLost", 0)) > 0:
		parts.append("堆叠再损 1 点")
	if parts.is_empty():
		parts.append("绕开 ZOC")
	return "结果：" + " · ".join(parts)


## 地图点落点：命中当前单位候选则记下暂选并自动转下一枚未选单位；可回选改点。
static func click_hex(state: Dictionary, hex: String, _units_by_id: Dictionary = {}) -> Dictionary:
	if is_closed(state):
		return {"handled": true, "action": "closed", "reason": "retreat-closed",
			"highlight": false, "selected": selected_paths(state)}
	var rows: Dictionary = state.get("rows", {})
	var current := str(state.get("current", ""))
	if current == "" or not rows.has(current):
		return {"handled": true, "action": "all-selected", "highlight": false,
			"complete": all_selected(state), "selected": selected_paths(state)}
	var row: Dictionary = rows[current]
	var chosen: Dictionary = {}
	for raw: Variant in _array(row.get("destinations", [])):
		var dest: Dictionary = raw if raw is Dictionary else {}
		if str(dest.get("hex", "")) == hex:
			chosen = dest
			break
	if chosen.is_empty():
		for raw_id: Variant in _array(state.get("order", [])):
			var id := str(raw_id)
			if id == current:
				continue
			var other: Dictionary = rows.get(id, {})
			for raw: Variant in _array(other.get("destinations", [])):
				var dest: Dictionary = raw if raw is Dictionary else {}
				if str(dest.get("hex", "")) == hex:
					return {"handled": true, "action": "rejected",
						"reason": "not-current-candidate",
						"message": "该格不是当前单位 %s 的合法撤退落点" % _label_of(current, _units_by_id),
						"unitId": id, "hex": hex, "highlight": true,
						"selected": selected_paths(state)}
		return {"handled": false, "action": "ignored", "reason": "empty", "message": "",
			"highlight": true, "selected": selected_paths(state)}
	var staged: Dictionary = state.get("staged", {})
	var previous: Dictionary = staged.get(current, {}) if staged.get(current) is Dictionary else {}
	var changed := not previous.is_empty() and (str(previous.get("hex", "")) != hex
		or not _same_path(_array(previous.get("path", [])), _array(chosen.get("path", []))))
	staged[current] = chosen.duplicate(true)
	state["staged"] = staged
	state["lastPath"] = _array(chosen.get("path", [])).duplicate()
	state["lastOutcome"] = _outcome(chosen.get("outcome", {}))
	var stale: Array = _array(state.get("stale", []))
	stale.erase(current)
	state["stale"] = stale
	var next := _next_unstaged(state, current)
	state["current"] = next
	return {"handled": true, "action": "reselect" if changed else "select",
		"unitId": current, "hex": hex, "path": _array(chosen.get("path", [])).duplicate(),
		"outcome": _outcome(chosen.get("outcome", {})),
		"label": outcome_text(chosen.get("outcome", {})), "next": next,
		"complete": all_selected(state), "highlight": true, "selected": selected_paths(state)}


static func staged_hex(state: Dictionary, unit_id: String) -> String:
	var staged: Dictionary = state.get("staged", {})
	if not staged.has(unit_id) or not staged[unit_id] is Dictionary:
		return ""
	return str((staged[unit_id] as Dictionary).get("hex", ""))


static func staged_outcome(state: Dictionary, unit_id: String) -> Dictionary:
	var staged: Dictionary = state.get("staged", {})
	if not staged.has(unit_id) or not staged[unit_id] is Dictionary:
		return {}
	return _outcome((staged[unit_id] as Dictionary).get("outcome", {}))


## 预览路径：当前单位已选则显示它的路线；否则保留最近一次点选的路线便于回看。
static func preview_path(state: Dictionary) -> Array:
	if is_closed(state):
		return []
	var current := str(state.get("current", ""))
	var staged: Dictionary = state.get("staged", {})
	if staged.has(current) and staged[current] is Dictionary:
		return _array((staged[current] as Dictionary).get("path", [])).duplicate()
	if state.get("lastPath") is Array and not (state.get("lastPath") as Array).is_empty():
		return (state.get("lastPath") as Array).duplicate()
	for raw_id: Variant in _array(state.get("order", [])):
		var id := str(raw_id)
		if staged.has(id) and staged[id] is Dictionary:
			return _array((staged[id] as Dictionary).get("path", [])).duplicate()
	return []


static func preview_text(state: Dictionary) -> String:
	if is_closed(state):
		return ""
	var current := str(state.get("current", ""))
	var staged: Dictionary = state.get("staged", {})
	if staged.has(current) and staged[current] is Dictionary:
		return outcome_text((staged[current] as Dictionary).get("outcome", {}))
	if state.get("lastOutcome") is Dictionary and not (state.get("lastOutcome") as Dictionary).is_empty():
		return outcome_text(state.get("lastOutcome"))
	for raw_id: Variant in _array(state.get("order", [])):
		var id := str(raw_id)
		if staged.has(id) and staged[id] is Dictionary:
			return outcome_text((staged[id] as Dictionary).get("outcome", {}))
	return ""


## 选中环只给当前单位；关闭后为空，避免旧战斗高亮残留。
static func focus_ids(state: Dictionary) -> Array:
	var current := current_id(state)
	return [current] if current != "" else []


static func missing_ids(state: Dictionary) -> Array:
	var out: Array = []
	var rows: Dictionary = state.get("rows", {})
	var staged: Dictionary = state.get("staged", {})
	for raw_id: Variant in _array(state.get("order", [])):
		var id := str(raw_id)
		var row: Dictionary = rows.get(id, {})
		if bool(row.get("noLanding", false)):
			continue
		if not staged.has(id):
			out.append(id)
	return out


static func all_selected(state: Dictionary) -> bool:
	var order: Array = _array(state.get("order", []))
	return not order.is_empty() and missing_ids(state).is_empty()


## 校验：已关闭 / 候选失效 / 未选齐 / 无待撤单位 / 暂选路径已失效 都给出对应反馈。
static func validate(state: Dictionary) -> Dictionary:
	if is_closed(state):
		return {"ok": false, "errorCode": "retreat-closed", "message": "本场撤退已结束"}
	var order: Array = _array(state.get("order", []))
	if order.is_empty():
		return {"ok": false, "errorCode": "retreat-empty", "message": "没有待撤退单位"}
	var rows: Dictionary = state.get("rows", {})
	var staged: Dictionary = state.get("staged", {})
	var active_stale: Array = []
	for raw_id: Variant in _array(state.get("stale", [])):
		var id := str(raw_id)
		if rows.has(id) and not staged.has(id) and not active_stale.has(id):
			active_stale.append(id)
	var stale: Array = active_stale
	if not stale.is_empty():
		return {"ok": false, "errorCode": "retreat-stale",
			"message": "所选撤退落点已失效，请重新选择", "staleIds": stale}
	for raw_id: Variant in staged.keys():
		var id := str(raw_id)
		var chosen: Dictionary = staged[raw_id] if staged[raw_id] is Dictionary else {}
		var row: Dictionary = rows.get(id, {})
		var found := false
		for raw: Variant in _array(row.get("destinations", [])):
			var dest: Dictionary = raw if raw is Dictionary else {}
			if str(dest.get("hex", "")) == str(chosen.get("hex", "")) \
					and _same_path(_array(dest.get("path", [])), _array(chosen.get("path", []))):
				found = true
				break
		if not found:
			return {"ok": false, "errorCode": "retreat-stale",
				"message": "所选撤退落点已失效，请重新选择", "staleIds": [id]}
	var missing := missing_ids(state)
	if not missing.is_empty():
		return {"ok": false, "errorCode": "retreat-incomplete",
			"message": "还有 %d 枚单位未选撤退落点" % missing.size(), "missing": missing}
	return {"ok": true}


## 按方确认命令：只提交整方暂选路径；未选齐/失效时返回拒绝码，不产生部分生效状态。
static func confirm_command(state: Dictionary, _units_by_id: Dictionary = {}) -> Dictionary:
	var check := validate(state)
	if not bool(check.get("ok", false)):
		return {"ok": false, "errorCode": str(check.get("errorCode", "")),
			"message": str(check.get("message", "")),
			"staleIds": check.get("staleIds", []), "missing": check.get("missing", [])}
	var paths := {}
	var staged: Dictionary = state.get("staged", {})
	for raw_id: Variant in _array(state.get("order", [])):
		var id := str(raw_id)
		if staged.has(id) and staged[id] is Dictionary:
			paths[id] = _array((staged[id] as Dictionary).get("path", [])).duplicate()
	return {"ok": true, "command": {"type": "combat-retreat-paths", "paths": paths},
		"paths": paths.duplicate(true), "side": str(state.get("side", "")),
		"distance": int(state.get("distance", 0))}


static func summary(state: Dictionary) -> Dictionary:
	var order: Array = _array(state.get("order", []))
	var rows: Dictionary = state.get("rows", {})
	var staged: Dictionary = state.get("staged", {})
	var missing := missing_ids(state)
	var selectable := 0
	for raw_id: Variant in order:
		var row: Dictionary = rows.get(str(raw_id), {})
		if not bool(row.get("noLanding", false)):
			selectable += 1
	var no_landing := 0
	for raw_id: Variant in order:
		if bool((rows.get(str(raw_id), {}) as Dictionary).get("noLanding", false)):
			no_landing += 1
	var stale: Array = _array(state.get("stale", []))
	var hint := "点地图高亮格为当前单位选落点，点面板行可回选"
	if is_closed(state):
		hint = "本场撤退已结束"
	elif not stale.is_empty():
		hint = "所选撤退落点已失效，请重新选择"
	elif missing.is_empty():
		hint = "已选齐，可确认撤退" if selectable > 0 else "无合法落点，确认后按 9.12 消灭"
	elif no_landing > 0:
		hint = "点地图高亮格选落点；无合法落点的单位确认后被消灭"
	var check := validate(state)
	return {"side": str(state.get("side", "")), "distance": int(state.get("distance", 0)),
		"current": current_id(state), "selectedCount": staged.size(),
		"totalCount": selectable, "missingCount": missing.size(), "missing": missing,
		"noLandingCount": no_landing, "stale": stale.duplicate(),
		"complete": all_selected(state), "canConfirm": bool(check.get("ok", false)),
		"closed": is_closed(state), "hint": hint}


## 面板逐枚行：当前单位、已选落点与引擎后果文字、无落点/必死提示。
static func rows_view(state: Dictionary, units_by_id: Dictionary = {}) -> Array:
	var out: Array = []
	var rows: Dictionary = state.get("rows", {})
	var staged: Dictionary = state.get("staged", {})
	var stale: Array = _array(state.get("stale", []))
	var current := str(state.get("current", ""))
	for raw_id: Variant in _array(state.get("order", [])):
		var id := str(raw_id)
		var row: Dictionary = rows.get(id, {})
		var unit: Dictionary = units_by_id.get(id, {}) if units_by_id.get(id, {}) is Dictionary else {}
		var chosen: Dictionary = staged.get(id, {}) if staged.get(id) is Dictionary else {}
		var warning := ""
		if bool(row.get("noLanding", false)):
			warning = "无合法落点：确认后该单位被消灭"
		else:
			var all_doomed := true
			for raw: Variant in _array(row.get("destinations", [])):
				var dest: Dictionary = raw if raw is Dictionary else {}
				if not bool(_outcome(dest.get("outcome", {})).get("destroyed", false)):
					all_doomed = false
					break
			if all_doomed:
				warning = "只有必被消灭的落点"
		out.append({"id": id, "label": str(unit.get("name", id)), "from": str(row.get("from", "")),
			"chosenHex": str(chosen.get("hex", "")),
			"outcomeText": outcome_text(chosen.get("outcome", {})) if not chosen.is_empty() else "",
			"selected": not chosen.is_empty(), "noLanding": bool(row.get("noLanding", false)),
			"warning": warning, "current": id == current and not is_closed(state),
			"stale": stale.has(id), "canPick": not bool(row.get("noLanding", false)) and not is_closed(state)})
	return out


## 暂选路径映射（测试与回执用）。
static func selected_paths(state: Dictionary) -> Dictionary:
	var out := {}
	var staged: Dictionary = state.get("staged", {})
	for raw_id: Variant in _array(state.get("order", [])):
		var id := str(raw_id)
		if staged.has(id) and staged[id] is Dictionary:
			out[id] = _array((staged[id] as Dictionary).get("path", [])).duplicate()
	return out


static func _next_unstaged(state: Dictionary, after_id: String) -> String:
	var order: Array = _array(state.get("order", []))
	var rows: Dictionary = state.get("rows", {})
	var staged: Dictionary = state.get("staged", {})
	var start := 0
	if after_id != "":
		var index := order.find(after_id)
		start = index + 1 if index >= 0 else 0
	var indexes: Array = []
	for index: int in range(start, order.size()):
		indexes.append(index)
	for index: int in range(0, mini(start, order.size())):
		indexes.append(index)
	for index: int in indexes:
		var id := str(order[index])
		var row: Dictionary = rows.get(id, {})
		if bool(row.get("noLanding", false)) or staged.has(id):
			continue
		return id
	return ""


static func _label_of(unit_id: String, units_by_id: Dictionary) -> String:
	var unit: Dictionary = units_by_id.get(unit_id, {}) if units_by_id.get(unit_id, {}) is Dictionary else {}
	return str(unit.get("name", unit_id))


static func _rows(plan: Dictionary) -> Array:
	var raw: Variant = plan.get("units", [])
	if not raw is Array:
		return []
	var out: Array = []
	for item: Variant in raw:
		if item is Dictionary:
			out.append(item)
	return out


static func _outcome(raw: Variant) -> Dictionary:
	var data: Dictionary = raw if raw is Dictionary else {}
	return {"destroyed": bool(data.get("destroyed", false)),
		"dg": bool(data.get("dg", false)), "dgGained": bool(data.get("dgGained", false)),
		"stepsLost": int(data.get("stepsLost", 0)), "zocEntries": int(data.get("zocEntries", 0))}


static func _same_path(a: Variant, b: Variant) -> bool:
	var left: Array = _array(a)
	var right: Array = _array(b)
	if left.size() != right.size():
		return false
	for index: int in range(left.size()):
		if str(left[index]) != str(right[index]):
			return false
	return true


static func _array(value: Variant) -> Array:
	return value if value is Array else []
