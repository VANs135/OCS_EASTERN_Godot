extends RefCounted

## 9.12 / 9.12d / 9.12e 撤退落点共享交互模型：
## 当前单位、候选落点与逐格后果、暂选结果、跟随者加入/退出、逐堆额外损失承受者与按方确认。
## 只读规则层给出的整方预演与逐堆候选；输出选择态和命令形状。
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
	var follower_parts: Array = []
	for raw_follower: Variant in _array(plan.get("followers", [])):
		var follower: Dictionary = raw_follower if raw_follower is Dictionary else {}
		follower_parts.append("%s@%s:%s" % [str(follower.get("id", "")),
			str(follower.get("from", "")), "1" if bool(follower.get("joinable", false)) else "0"])
	follower_parts.sort()
	return "%s|%d|%s|%s" % [str(plan.get("side", "")), int(plan.get("distance", 0)),
		"/".join(parts), ";".join(follower_parts)]


## 从规则层整方预演建立暂选态。初始不预选、不加入跟随者；当前单位取名单里第一枚需选的单位。
static func create(plan: Dictionary) -> Dictionary:
	var order: Array = []
	var rows := {}
	for raw: Variant in _rows(plan):
		var source: Dictionary = raw
		var id := str(source.get("id", ""))
		if id == "" or rows.has(id):
			continue
		var dests := _parse_destinations(source.get("destinations", []))
		order.append(id)
		rows[id] = {"id": id, "from": str(source.get("from", "")), "destinations": dests,
			"noLanding": dests.is_empty(), "tagalong": false}
	var follower_order: Array = []
	var follower_defs := {}
	for raw: Variant in _array(plan.get("followers", [])):
		var source: Dictionary = raw if raw is Dictionary else {}
		var id := str(source.get("id", ""))
		if id == "" or rows.has(id) or follower_defs.has(id):
			continue
		var dests := _parse_destinations(source.get("destinations", []))
		var joinable := bool(source.get("joinable", not dests.is_empty())) and not dests.is_empty()
		follower_order.append(id)
		follower_defs[id] = {"id": id, "from": str(source.get("from", "")), "destinations": dests,
			"noLanding": false, "tagalong": true, "joinable": joinable}
	var state := {"key": plan_key(plan), "side": str(plan.get("side", "")),
		"distance": int(plan.get("distance", 0)), "hex": str(plan.get("hex", "")),
		"order": order, "rows": rows, "current": "", "staged": {}, "lastPath": [],
		"lastOutcome": {}, "stale": [], "closed": false,
		"follower_order": follower_order, "follower_defs": follower_defs, "joined": [],
		"extra_groups": [], "extra_picks": {}}
	state["current"] = _next_unstaged(state, "")
	return state


static func is_closed(state: Dictionary) -> bool:
	return bool(state.get("closed", false))


static func close(state: Dictionary) -> Dictionary:
	state["closed"] = true
	state["current"] = ""
	return state


## 用规则层新预演刷新候选：仍在且路径未变的暂选保留；失效的移出并登记为候选失效待重选；
## 已加入的跟随者若不再合格/不可加入则移出（回报 droppedFollowers）。同时重校验额外损失承受者。
static func refresh(state: Dictionary, plan: Dictionary) -> Dictionary:
	if is_closed(state):
		return {"ok": false, "errorCode": "retreat-closed", "stale": [], "staleIds": [],
			"droppedFollowers": []}
	var fresh := create(plan)
	var old_joined: Array = _array(state.get("joined", []))
	var new_joined: Array = []
	var dropped: Array = []
	for raw_id: Variant in old_joined:
		var id := str(raw_id)
		var definition: Dictionary = _dict((fresh.get("follower_defs", {}) as Dictionary).get(id, {}))
		if definition.is_empty() or not bool(definition.get("joinable", false)):
			dropped.append(id)
			continue
		new_joined.append(id)
	var new_order: Array = _array(fresh.get("order", [])).duplicate()
	var new_rows: Dictionary = _dict(fresh.get("rows", {})).duplicate(true)
	for raw_id: Variant in new_joined:
		var id := str(raw_id)
		new_order.append(id)
		new_rows[id] = _dict((fresh.get("follower_defs", {}) as Dictionary)[id]).duplicate(true)
	var old_staged: Dictionary = state.get("staged", {})
	var new_staged := {}
	var stale: Array = []
	for raw_id: Variant in old_staged.keys():
		var id := str(raw_id)
		var chosen: Dictionary = old_staged[raw_id] if old_staged[raw_id] is Dictionary else {}
		if not new_rows.has(id):
			continue
		var found: Dictionary = {}
		for raw_dest: Variant in _array(_dict(new_rows[id]).get("destinations", [])):
			var dest: Dictionary = raw_dest if raw_dest is Dictionary else {}
			if str(dest.get("hex", "")) == str(chosen.get("hex", "")) \
					and _same_path(_array(dest.get("path", [])), _array(chosen.get("path", []))):
				found = dest
				break
		if found.is_empty():
			stale.append(id)
		else:
			new_staged[id] = found.duplicate(true)
	var previous_stale: Array = _array(state.get("stale", []))
	var stale_ids: Array = stale.duplicate()
	for raw_id: Variant in previous_stale:
		var id := str(raw_id)
		if not new_rows.has(id) or new_staged.has(id) or stale_ids.has(id):
			continue
		stale_ids.append(id)
	var changed := str(state.get("key", "")) != str(fresh.get("key", "")) \
		or not stale.is_empty() or not dropped.is_empty()
	state["key"] = str(fresh.get("key", ""))
	state["side"] = str(fresh.get("side", ""))
	state["distance"] = int(fresh.get("distance", 0))
	state["hex"] = str(fresh.get("hex", ""))
	state["order"] = new_order
	state["rows"] = new_rows
	state["staged"] = new_staged
	state["stale"] = stale_ids
	state["follower_order"] = _array(fresh.get("follower_order", [])).duplicate()
	state["follower_defs"] = _dict(fresh.get("follower_defs", {})).duplicate(true)
	state["joined"] = new_joined
	var current := str(state.get("current", ""))
	if not stale_ids.is_empty():
		current = str(stale_ids[0]) if new_rows.has(str(stale_ids[0])) else ""
	elif not new_rows.has(current) or new_staged.has(current):
		current = ""
	if current == "":
		current = _next_unstaged(state, "")
	state["current"] = current
	_prune_extra_picks(state)
	return {"ok": true, "stale": stale, "staleIds": stale_ids.duplicate(),
		"droppedFollowers": dropped.duplicate(), "changed": changed}


static func current_id(state: Dictionary) -> String:
	if is_closed(state):
		return ""
	var rows: Dictionary = state.get("rows", {})
	var current := str(state.get("current", ""))
	return current if rows.has(current) else ""


## 回选/切换当前单位：点面板行即可改回已选或未选的单位（含已加入的跟随者）重新选落点。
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
			or int(data.get("stepsLost", 0)) > 0 or bool(data.get("extraLoss", false)):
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
	if int(data.get("stepsLost", 0)) > 0 or bool(data.get("extraLoss", false)):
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


## 校验：已关闭 / 候选失效 / 未选齐 / 额外损失未选承受者 / 无待撤单位 都给出对应反馈。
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
	if not active_stale.is_empty():
		return {"ok": false, "errorCode": "retreat-stale",
			"message": "所选撤退落点已失效，请重新选择", "staleIds": active_stale}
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
	var groups: Array = _array(state.get("extra_groups", []))
	var picks: Dictionary = state.get("extra_picks", {})
	var unpicked: Array = []
	for raw_group: Variant in groups:
		var group: Dictionary = raw_group if raw_group is Dictionary else {}
		var hex := str(group.get("hex", ""))
		var ids: Array = _array(group.get("unitIds", []))
		var pick := str(picks.get(hex, ""))
		if pick == "" or not ids.has(pick):
			unpicked.append(hex)
	if not unpicked.is_empty():
		return {"ok": false, "errorCode": "retreat-extra-loss",
			"message": "9.12e：还有 %d 个撤退堆叠未选择额外损失承受者" % unpicked.size(),
			"unpicked": unpicked}
	return {"ok": true}


## 按方确认命令：只提交整方暂选路径（含已加入跟随者），并带额外损失承受者选择；
## 未选齐/失效/未选承受者时返回拒绝码，不产生部分生效状态。
static func confirm_command(state: Dictionary, _units_by_id: Dictionary = {}) -> Dictionary:
	var check := validate(state)
	if not bool(check.get("ok", false)):
		return {"ok": false, "errorCode": str(check.get("errorCode", "")),
			"message": str(check.get("message", "")),
			"staleIds": check.get("staleIds", []), "missing": check.get("missing", []),
			"unpicked": check.get("unpicked", [])}
	var paths := {}
	var staged: Dictionary = state.get("staged", {})
	for raw_id: Variant in _array(state.get("order", [])):
		var id := str(raw_id)
		if staged.has(id) and staged[id] is Dictionary:
			paths[id] = _array((staged[id] as Dictionary).get("path", [])).duplicate()
	var joined := joined_ids(state)
	var picks := {}
	var picks_state: Dictionary = state.get("extra_picks", {})
	for raw_group: Variant in _array(state.get("extra_groups", [])):
		var group: Dictionary = raw_group if raw_group is Dictionary else {}
		var hex := str(group.get("hex", ""))
		var pick := str(picks_state.get(hex, ""))
		if pick != "" and _array(group.get("unitIds", [])).has(pick):
			picks[hex] = pick
	var command := {"type": "combat-retreat-paths", "paths": paths}
	if not joined.is_empty():
		command["tagalongs"] = joined.duplicate()
	if not picks.is_empty():
		command["extraLossTakers"] = picks.duplicate()
	return {"ok": true, "command": command, "paths": paths.duplicate(true),
		"tagalongs": joined.duplicate(), "extraLossTakers": picks.duplicate(),
		"side": str(state.get("side", "")), "distance": int(state.get("distance", 0))}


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
		var row: Dictionary = rows.get(str(raw_id), {})
		if bool(row.get("noLanding", false)):
			no_landing += 1
	var stale: Array = _array(state.get("stale", []))
	var groups: Array = _array(state.get("extra_groups", []))
	var picks_state: Dictionary = state.get("extra_picks", {})
	var extra_picked := 0
	for raw_group: Variant in groups:
		var group: Dictionary = raw_group if raw_group is Dictionary else {}
		var hex := str(group.get("hex", ""))
		var pick := str(picks_state.get(hex, ""))
		if pick != "" and _array(group.get("unitIds", [])).has(pick):
			extra_picked += 1
	var extra_waiting := groups.size() - extra_picked
	var hint := "点地图高亮格为当前单位选落点，点面板行可回选"
	if is_closed(state):
		hint = "本场撤退已结束"
	elif not stale.is_empty():
		hint = "所选撤退落点已失效，请重新选择"
	elif not missing.is_empty():
		hint = "点地图高亮格选落点；" + ("无合法落点的单位确认后被消灭" if no_landing > 0 else "可回选已选单位改点")
	elif extra_waiting > 0:
		hint = "9.12e：为每个触发额外损失的堆叠选择承受者"
	elif groups.size() > 0:
		hint = "额外损失承受者已选齐，可确认撤退"
	elif selectable == 0 and no_landing > 0:
		hint = "无合法落点，确认后按 9.12 消灭"
	else:
		hint = "已选齐，可确认撤退"
	var check := validate(state)
	return {"side": str(state.get("side", "")), "distance": int(state.get("distance", 0)),
		"current": current_id(state), "selectedCount": staged.size(),
		"totalCount": selectable, "missingCount": missing.size(), "missing": missing,
		"noLandingCount": no_landing, "stale": stale.duplicate(),
		"joinedCount": _array(state.get("joined", [])).size(),
		"extraPoints": groups.size(), "extraPicked": extra_picked,
		"extraWaiting": extra_waiting, "complete": all_selected(state),
		"canConfirm": bool(check.get("ok", false)), "closed": is_closed(state), "hint": hint}


## 面板逐枚行：当前单位、已选落点与引擎后果文字、无落点/必死提示；跟随者带 tagalong 标记。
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
			"tagalong": bool(row.get("tagalong", false)),
			"stale": stale.has(id), "canPick": not bool(row.get("noLanding", false)) and not is_closed(state)})
	return out


## 9.12d 跟随者名单：可加入/已加入与是否可加入（无合法落点不能加入）。
static func follower_candidates(state: Dictionary, units_by_id: Dictionary = {}) -> Array:
	var out: Array = []
	var joined: Array = _array(state.get("joined", []))
	var defs: Dictionary = state.get("follower_defs", {})
	for raw_id: Variant in _array(state.get("follower_order", [])):
		var id := str(raw_id)
		var definition: Dictionary = _dict(defs.get(id, {}))
		if definition.is_empty():
			continue
		var unit: Dictionary = units_by_id.get(id, {}) if units_by_id.get(id, {}) is Dictionary else {}
		var joinable := bool(definition.get("joinable", false))
		out.append({"id": id, "label": str(unit.get("name", id)),
			"from": str(definition.get("from", "")), "joinable": joinable,
			"joined": joined.has(id),
			"destinationCount": _array(definition.get("destinations", [])).size(),
			"warning": "" if joinable else "无合法撤退落点，不能加入"})
	return out


static func joined_ids(state: Dictionary) -> Array:
	return _array(state.get("joined", [])).duplicate()


## 9.12d 加入/退出跟随：不可跟随或无合法落点的单位拒绝并给出反馈；
## 加入后当前单位切到该跟随者，由玩家在规则允许的落点间选自己的路线。
static func toggle_follower(state: Dictionary, unit_id: String) -> Dictionary:
	if is_closed(state):
		return {"ok": false, "errorCode": "retreat-closed", "message": "本场撤退已结束"}
	var id := str(unit_id)
	var joined: Array = _array(state.get("joined", []))
	var order: Array = _array(state.get("order", []))
	var rows: Dictionary = state.get("rows", {})
	var staged: Dictionary = state.get("staged", {})
	if joined.has(id):
		joined.erase(id)
		order.erase(id)
		rows.erase(id)
		staged.erase(id)
		var stale: Array = _array(state.get("stale", []))
		stale.erase(id)
		state["joined"] = joined
		state["order"] = order
		state["rows"] = rows
		state["staged"] = staged
		state["stale"] = stale
		var current := str(state.get("current", ""))
		if current == id or not rows.has(current):
			state["current"] = _next_unstaged(state, "")
		return {"ok": true, "joined": false, "unitId": id,
			"current": str(state.get("current", "")), "needsDestination": false}
	var definitions: Dictionary = state.get("follower_defs", {})
	var definition: Dictionary = _dict(definitions.get(id, {}))
	if definition.is_empty():
		return {"ok": false, "errorCode": "retreat-follower",
			"message": "该单位不能跟随撤退（9.12d：仅未参战战斗单位与编内卡车可加入）"}
	if not bool(definition.get("joinable", false)):
		return {"ok": false, "errorCode": "retreat-follower",
			"message": "该单位无合法撤退落点，不能加入"}
	joined.append(id)
	rows[id] = definition.duplicate(true)
	order.append(id)
	state["joined"] = joined
	state["order"] = order
	state["rows"] = rows
	state["current"] = id
	return {"ok": true, "joined": true, "unitId": id, "current": id, "needsDestination": true}


## 9.12e 更新逐堆额外损失候选：保留仍有效的承受者选择，失效的清除并回报（宿主据此重校验提示）。
## groups 为空表示当前无触发（界面跳过整段，不要求选择）。
static func set_extra_loss(state: Dictionary, groups: Variant) -> Dictionary:
	if is_closed(state):
		return {"ok": false, "errorCode": "retreat-closed", "points": 0, "groups": [], "cleared": []}
	var normalized: Array = []
	var valid := {}
	for raw_group: Variant in _array(groups):
		var group: Dictionary = raw_group if raw_group is Dictionary else {}
		var hex := str(group.get("hex", ""))
		if hex == "":
			continue
		var ids: Array = []
		for raw_id: Variant in _array(group.get("unitIds", [])):
			var id := str(raw_id)
			if id != "" and not ids.has(id):
				ids.append(id)
		if ids.is_empty():
			continue
		normalized.append({"hex": hex, "unitIds": ids})
		valid[hex] = ids
	var picks: Dictionary = state.get("extra_picks", {})
	var cleared: Array = []
	for raw_key: Variant in picks.keys():
		var hex := str(raw_key)
		var pick := str(picks[raw_key])
		if not valid.has(hex) or not (valid[hex] as Array).has(pick):
			picks.erase(raw_key)
			if not cleared.has(hex):
				cleared.append(hex)
	state["extra_groups"] = normalized
	state["extra_picks"] = picks
	return {"ok": true, "points": normalized.size(), "groups": normalized.duplicate(true),
		"cleared": cleared}


## 9.12e 点选承受者：必须是当前触发堆叠的合格候选（错误方/非 DG/非本堆均拒绝，不多扣）。
static func choose_extra_taker(state: Dictionary, unit_id: String) -> Dictionary:
	if is_closed(state):
		return {"ok": false, "errorCode": "retreat-closed", "message": "本场撤退已结束"}
	var id := str(unit_id)
	for raw_group: Variant in _array(state.get("extra_groups", [])):
		var group: Dictionary = raw_group if raw_group is Dictionary else {}
		var hex := str(group.get("hex", ""))
		if _array(group.get("unitIds", [])).has(id):
			var picks: Dictionary = state.get("extra_picks", {})
			picks[hex] = id
			state["extra_picks"] = picks
			return {"ok": true, "hex": hex, "unitId": id}
	return {"ok": false, "errorCode": "retreat-extra-loss",
		"message": "该单位不是当前撤退堆叠的合格承受者"}


## 9.12e 面板投影：逐堆列出承受者候选与是否已选（未选不得提交）。
static func extra_rows(state: Dictionary, units_by_id: Dictionary = {}) -> Array:
	var out: Array = []
	var picks: Dictionary = state.get("extra_picks", {})
	for raw_group: Variant in _array(state.get("extra_groups", [])):
		var group: Dictionary = raw_group if raw_group is Dictionary else {}
		var hex := str(group.get("hex", ""))
		var ids: Array = _array(group.get("unitIds", []))
		var pick := str(picks.get(hex, ""))
		var picked := pick != "" and ids.has(pick)
		var choices: Array = []
		for raw_id: Variant in ids:
			var id := str(raw_id)
			var unit: Dictionary = units_by_id.get(id, {}) if units_by_id.get(id, {}) is Dictionary else {}
			choices.append({"id": id, "label": str(unit.get("name", id)),
				"selected": picked and id == pick})
		out.append({"hex": hex, "picked": picked, "waiting": not picked, "choices": choices})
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


static func _prune_extra_picks(state: Dictionary) -> void:
	var picks: Dictionary = state.get("extra_picks", {})
	var valid := {}
	for raw_group: Variant in _array(state.get("extra_groups", [])):
		var group: Dictionary = raw_group if raw_group is Dictionary else {}
		valid[str(group.get("hex", ""))] = _array(group.get("unitIds", []))
	for raw_key: Variant in picks.keys():
		var hex := str(raw_key)
		var pick := str(picks[raw_key])
		if not valid.has(hex) or not (valid[hex] as Array).has(pick):
			picks.erase(raw_key)
	state["extra_picks"] = picks


static func _parse_destinations(raw: Variant) -> Array:
	var dests: Array = []
	for raw_dest: Variant in _array(raw):
		var dest: Dictionary = raw_dest if raw_dest is Dictionary else {}
		var hex := str(dest.get("hex", ""))
		if hex == "":
			continue
		dests.append({"hex": hex, "path": _array(dest.get("path", [])).duplicate(),
			"outcome": _outcome(dest.get("outcome", {}))})
	return dests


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
		"extraLoss": bool(data.get("extraLoss", false)),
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


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}
