extends RefCounted

## 增援段共享交互模型（不引用作品或会话、不写权威状态）：
## · 分屏：按宿主投影的步骤顺序过滤不可见/空步骤，只切屏不结束阶段；
## · 增援清单与地图落点：剩余/已放、选库型号、落点拒绝与可继续状态；
## · 掷骰与落位同窗：掷骰结果与附加事件结果同屏、待落项与可继续判定；
## · 分组配额：逐组限额选择、整批提交命令与未选齐反馈；
## · 重建选择/付款/落位/取消：取消不产生费用或命令。

const PLACEABLE_KINDS := ["unit", "hq", "transportPoint", "aircraft"]


# ── 分屏 ────────────────────────────────────────────────

## 过滤投影步骤：visible=false 或 empty=true 的步骤不显示，不留空步骤。
static func build_steps(projection: Array) -> Array:
	var out: Array = []
	var seen := {}
	for raw: Variant in projection:
		if not raw is Dictionary:
			continue
		var step: Dictionary = raw
		var id := str(step.get("id", ""))
		if id == "" or seen.has(id):
			continue
		if step.has("visible") and not bool(step.get("visible", true)):
			continue
		if bool(step.get("empty", false)):
			continue
		seen[id] = true
		out.append({"id": id, "label": str(step.get("label", step.get("title", id))),
			"kind": str(step.get("kind", id))})
	return out


static func screen_create(projection: Array) -> Dictionary:
	var steps := build_steps(projection)
	return {"steps": steps, "index": 0 if not steps.is_empty() else -1}


## 刷新步骤：当前步骤仍在则保持；若当前步骤被隐藏/移除（如配额步骤已无待办），
## 留在原序位收到下一可见步骤，不出现空步骤。
static func screen_refresh(state: Dictionary, projection: Array) -> Dictionary:
	var old_steps: Array = _array(state.get("steps", []))
	var old_id := screen_current(state)
	var old_index := int(state.get("index", -1))
	var new_steps := build_steps(projection)
	state["steps"] = new_steps
	var new_index := -1
	if not new_steps.is_empty():
		if old_id != "":
			for index: int in range(new_steps.size()):
				if str((new_steps[index] as Dictionary).get("id", "")) == old_id:
					new_index = index
					break
		if new_index < 0:
			new_index = clampi(old_index, 0, new_steps.size() - 1) if old_index >= 0 else 0
	state["index"] = new_index
	var removed_step := old_id != "" and screen_current(state) != old_id
	return {"ok": true, "changed": old_steps.size() != new_steps.size() or removed_step,
		"current": screen_current(state), "removed": removed_step,
		"stepCount": new_steps.size()}


static func screen_current(state: Dictionary) -> String:
	var steps: Array = _array(state.get("steps", []))
	var index := int(state.get("index", -1))
	if index < 0 or index >= steps.size():
		return ""
	return str((steps[index] as Dictionary).get("id", ""))


static func screen_step_ids(state: Dictionary) -> Array:
	var out: Array = []
	for raw: Variant in _array(state.get("steps", [])):
		out.append(str((raw as Dictionary).get("id", "")))
	return out


static func screen_index(state: Dictionary) -> int:
	return int(state.get("index", -1))


static func screen_at_end(state: Dictionary) -> bool:
	var steps: Array = _array(state.get("steps", []))
	return int(state.get("index", -1)) >= steps.size() - 1


## 换到下一屏：只更新当前屏，绝不结束阶段（endedPhase 恒为 false）。
## facts.blocked=true 时拒绝换屏并带出反馈。
static func screen_next(state: Dictionary, facts: Dictionary = {}) -> Dictionary:
	var current := screen_current(state)
	if current == "":
		return {"ok": false, "errorCode": "screen-empty", "message": "没有可显示的环节",
			"changed": false, "endedPhase": false, "current": ""}
	if bool(facts.get("blocked", false)):
		return {"ok": false, "errorCode": str(facts.get("errorCode", "screen-blocked")),
			"message": str(facts.get("message", "当前环节尚未完成")),
			"changed": false, "endedPhase": false, "current": current}
	var steps: Array = _array(state.get("steps", []))
	var index := int(state.get("index", -1))
	if index >= steps.size() - 1:
		return {"ok": true, "changed": false, "atEnd": true, "endedPhase": false,
			"from": current, "to": current, "current": current}
	state["index"] = index + 1
	var next_id := screen_current(state)
	return {"ok": true, "changed": true, "atEnd": false, "endedPhase": false,
		"from": current, "to": next_id, "current": next_id}


## 返回上一屏：不重置任何环节状态（配额选择/掷骰结果由宿主状态保留）。
static func screen_back(state: Dictionary) -> Dictionary:
	var current := screen_current(state)
	if current == "":
		return {"ok": false, "errorCode": "screen-empty", "changed": false,
			"endedPhase": false, "current": ""}
	var index := int(state.get("index", -1))
	if index <= 0:
		return {"ok": true, "changed": false, "atStart": true, "endedPhase": false,
			"from": current, "to": current, "current": current}
	state["index"] = index - 1
	var previous := screen_current(state)
	return {"ok": true, "changed": true, "atStart": false, "endedPhase": false,
		"from": current, "to": previous, "current": previous}


static func screen_goto(state: Dictionary, step_id: String) -> Dictionary:
	var steps: Array = _array(state.get("steps", []))
	for index: int in range(steps.size()):
		if str((steps[index] as Dictionary).get("id", "")) == step_id:
			var from := screen_current(state)
			state["index"] = index
			return {"ok": true, "changed": from != step_id, "endedPhase": false,
				"from": from, "to": step_id, "current": step_id}
	return {"ok": false, "errorCode": "screen-missing", "message": "当前环节不显示该分屏",
		"changed": false, "endedPhase": false, "current": screen_current(state)}


# ── 增援清单、选库与地图落点 ───────────────────────────────

static func arrival_create(plan: Dictionary) -> Dictionary:
	var state := {"demands": [], "removals": [], "notes": [], "selected": -1,
		"library_open": false, "library_filter": "", "selected_record": "", "feedback": ""}
	_arrival_apply(state, plan)
	return state


## 用规则层最新到达计划同步：保留仍合法的选择；已落位/移除清掉选择与选库。
static func arrival_sync(state: Dictionary, plan: Dictionary) -> Dictionary:
	var previous_selected := int(state.get("selected", -1))
	var previous_record := str(state.get("selected_record", ""))
	var previous_library := bool(state.get("library_open", false))
	var previous_filter := str(state.get("library_filter", ""))
	_arrival_apply(state, plan)
	state["library_filter"] = previous_filter
	var demands: Array = state.demands
	if previous_selected >= 0 and previous_selected < demands.size():
		var demand: Dictionary = demands[previous_selected]
		if bool(demand.get("placeable", false)) and not bool(demand.get("placed", false)):
			state["selected"] = previous_selected
			state["selected_record"] = previous_record
			state["library_open"] = previous_library
		else:
			state["selected"] = -1
			state["selected_record"] = ""
			state["library_open"] = false
	else:
		state["selected"] = -1
		state["selected_record"] = ""
		state["library_open"] = false
	return {"ok": true, "stats": arrival_stats(state)}


static func _arrival_apply(state: Dictionary, plan: Dictionary) -> void:
	var demands: Array = []
	for position: int in range(_array(plan.get("demands", [])).size()):
		var raw: Variant = _array(plan.get("demands", []))[position]
		var row: Dictionary = raw if raw is Dictionary else {}
		var index := int(row.get("index", position))
		var kind := str(row.get("kind", ""))
		var placeable := bool(row.get("placeable", kind in PLACEABLE_KINDS))
		demands.append({"index": index, "label": str(row.get("label", row.get("raw", row.get("name", str(index))))),
			"kind": kind, "placeable": placeable, "placed": bool(row.get("placed", false)),
			"candidates": _string_array(row.get("candidates", [])),
			"airBox": bool(row.get("airBox", false)),
			"recordId": str(row.get("recordId", "")),
			"needsRecord": bool(row.get("needsRecord", false)),
			"raw": str(row.get("raw", ""))})
	var removals: Array = []
	for position: int in range(_array(plan.get("removals", [])).size()):
		var raw: Variant = _array(plan.get("removals", []))[position]
		var row: Dictionary = raw if raw is Dictionary else {}
		removals.append({"index": int(row.get("index", position)),
			"label": str(row.get("label", row.get("raw", str(position)))),
			"done": bool(row.get("done", false))})
	state["demands"] = demands
	state["removals"] = removals
	state["notes"] = _string_array(plan.get("notes", []))


static func arrival_stats(state: Dictionary) -> Dictionary:
	var demands: Array = _array(state.get("demands", []))
	var remain := 0
	var total := 0
	for raw: Variant in demands:
		var demand: Dictionary = raw
		if not bool(demand.get("placeable", false)):
			continue
		total += 1
		if not bool(demand.get("placed", false)):
			remain += 1
	var removals_pending := 0
	for raw: Variant in _array(state.get("removals", [])):
		if not bool((raw as Dictionary).get("done", false)):
			removals_pending += 1
	return {"total": total, "placed": total - remain, "remaining": remain,
		"removalsPending": removals_pending,
		"canContinue": remain == 0 and removals_pending == 0,
		"selected": int(state.get("selected", -1)),
		"selectedRecord": str(state.get("selected_record", "")),
		"libraryOpen": bool(state.get("library_open", false))}


static func arrival_view(state: Dictionary) -> Dictionary:
	var stats := arrival_stats(state)
	var rows: Array = []
	var selected := int(state.get("selected", -1))
	for raw: Variant in _array(state.get("demands", [])):
		var demand: Dictionary = raw
		var index := int(demand.get("index", 0))
		rows.append({"index": index, "label": str(demand.get("label", str(index))),
			"kind": str(demand.get("kind", "")), "placeable": bool(demand.get("placeable", false)),
			"placed": bool(demand.get("placed", false)),
			"pending": bool(demand.get("placeable", false)) and not bool(demand.get("placed", false)),
			"selected": index == selected, "manual": not bool(demand.get("placeable", false)),
			"candidatesCount": _array(demand.get("candidates", [])).size(),
			"airBox": bool(demand.get("airBox", false)),
			"needsRecord": bool(demand.get("needsRecord", false))})
	var removal_rows: Array = []
	for raw: Variant in _array(state.get("removals", [])):
		var row: Dictionary = raw
		removal_rows.append({"index": int(row.get("index", 0)),
			"label": str(row.get("label", "")), "done": bool(row.get("done", false))})
	var hint := ""
	if int(stats.removalsPending) > 0:
		hint = "先执行本日强制移除（1.6a），再投放到达算子"
	elif selected >= 0:
		hint = "点地图高亮入场格投放所选条目"
	elif int(stats.remaining) > 0:
		hint = "还有 %d 项到达未投放" % int(stats.remaining)
	else:
		hint = "到达已全部完成，可进入下一屏"
	return {"rows": rows, "removals": removal_rows, "stats": stats, "hint": hint,
		"notes": _array(state.get("notes", [])).duplicate()}


static func arrival_select(state: Dictionary, index: int) -> Dictionary:
	var demand := _arrival_demand(state, index)
	if demand.is_empty():
		return _arrival_fail(state, "arrival-missing", "到达条目不存在")
	if not bool(demand.get("placeable", false)):
		return _arrival_fail(state, "arrival-not-actionable", "该条目不是可投放算子")
	if bool(demand.get("placed", false)):
		return _arrival_fail(state, "arrival-placed", "该到达条目已投放")
	if int(arrival_stats(state).removalsPending) > 0:
		return _arrival_fail(state, "arrival-removals-first", "先执行本日强制移除（1.6a），再放置到达算子")
	var candidates: Array = _array(demand.get("candidates", []))
	if candidates.is_empty() and not bool(demand.get("airBox", false)):
		return _arrival_fail(state, "arrival-no-candidate", "本条目没有合法落点")
	var same := int(state.get("selected", -1)) == index
	state["selected"] = index
	if not same:
		state["selected_record"] = ""
	state["library_open"] = bool(demand.get("needsRecord", false))
	state["feedback"] = ""
	return {"ok": true, "index": index,
		"candidates": candidates.duplicate(), "airBox": bool(demand.get("airBox", false)),
		"needsRecord": bool(demand.get("needsRecord", false))}


static func arrival_clear(state: Dictionary) -> Dictionary:
	state["selected"] = -1
	state["library_open"] = false
	state["selected_record"] = ""
	state["feedback"] = ""
	return {"ok": true}


static func arrival_open_library(state: Dictionary) -> Dictionary:
	var demand := _arrival_demand(state, int(state.get("selected", -1)))
	if demand.is_empty():
		return _arrival_fail(state, "arrival-select", "先选择到达条目")
	state["library_open"] = true
	state["feedback"] = ""
	return {"ok": true}


static func arrival_close_library(state: Dictionary) -> Dictionary:
	state["library_open"] = false
	return {"ok": true}


static func arrival_set_filter(state: Dictionary, text: String) -> Dictionary:
	state["library_filter"] = text
	return {"ok": true}


static func arrival_library_rows(state: Dictionary, records: Array) -> Array:
	if not bool(state.get("library_open", false)):
		return []
	var needle := str(state.get("library_filter", "")).to_lower()
	var chosen := str(state.get("selected_record", ""))
	var out: Array = []
	for raw: Variant in records:
		var record: Dictionary = raw if raw is Dictionary else {}
		var id := str(record.get("id", ""))
		if id == "":
			continue
		var label := str(record.get("label", record.get("name", record.get("vassalName", id))))
		if needle != "" and not label.to_lower().contains(needle):
			continue
		out.append({"id": id, "label": label, "selected": id == chosen})
	return out


static func arrival_pick_record(state: Dictionary, record_id: String) -> Dictionary:
	if not bool(state.get("library_open", false)):
		return _arrival_fail(state, "arrival-library-closed", "当前未打开型号选择")
	var id := str(record_id)
	if id == "":
		return _arrival_fail(state, "arrival-record", "请选择库中型号")
	state["selected_record"] = id
	state["library_open"] = false
	state["feedback"] = ""
	return {"ok": true, "recordId": id}


static func arrival_candidate_hexes(state: Dictionary) -> Array:
	var demand := _arrival_demand(state, int(state.get("selected", -1)))
	return _array(demand.get("candidates", [])).duplicate() if not demand.is_empty() else []


static func arrival_click_hex(state: Dictionary, hex: String) -> Dictionary:
	var demand := _arrival_demand(state, int(state.get("selected", -1)))
	if demand.is_empty():
		return _arrival_fail(state, "arrival-select", "先选择到达条目")
	var gate := _arrival_place_gate(state, demand)
	if not bool(gate.get("ok", false)):
		return gate
	var allowed: Array = _array(demand.get("candidates", []))
	if not allowed.has(hex) and not allowed.has(str(hex)):
		return _arrival_fail(state, "arrival-hex", "这一格不是入场格：请点地图高亮的入场格")
	var record_id := _arrival_record_id(state, demand)
	if bool(demand.get("needsRecord", false)) and record_id == "":
		return _arrival_fail(state, "arrival-record", "单位库匹配不到对应算子；请先指定型号")
	state["feedback"] = ""
	return {"ok": true, "placement": {"index": int(demand.get("index", 0)), "hex": str(hex),
		"recordId": record_id, "airBox": false}}


static func arrival_place_box(state: Dictionary) -> Dictionary:
	var demand := _arrival_demand(state, int(state.get("selected", -1)))
	if demand.is_empty():
		return _arrival_fail(state, "arrival-select", "先选择到达条目")
	var gate := _arrival_place_gate(state, demand)
	if not bool(gate.get("ok", false)):
		return gate
	if not bool(demand.get("airBox", false)):
		return _arrival_fail(state, "arrival-no-airbox", "该条目未允许图外机场")
	var record_id := _arrival_record_id(state, demand)
	if bool(demand.get("needsRecord", false)) and record_id == "":
		return _arrival_fail(state, "arrival-record", "单位库匹配不到对应算子；请先指定型号")
	state["feedback"] = ""
	return {"ok": true, "placement": {"index": int(demand.get("index", 0)), "hex": "",
		"recordId": record_id, "airBox": true}}


## 第一屏完成：仍有未投放条目或未执行移除时拒绝；成功只返回可换屏，不结束阶段。
static func arrival_finish(state: Dictionary) -> Dictionary:
	var stats := arrival_stats(state)
	var remaining := int(stats.remaining)
	var pending_removals := int(stats.removalsPending)
	if remaining > 0 or pending_removals > 0:
		var parts: Array = []
		if remaining > 0:
			parts.append("%d 项到达未投放" % remaining)
		if pending_removals > 0:
			parts.append("%d 项强制移除未执行" % pending_removals)
		var message := "还有 " + "、".join(parts)
		state["feedback"] = message
		return {"ok": false, "errorCode": "arrival-pending", "message": message,
			"remaining": remaining, "removalsPending": pending_removals}
	state["feedback"] = ""
	return {"ok": true, "remaining": 0, "removalsPending": 0, "endedPhase": false}


static func _arrival_place_gate(state: Dictionary, demand: Dictionary) -> Dictionary:
	if bool(demand.get("placed", false)):
		return _arrival_fail(state, "arrival-placed", "该到达条目已投放")
	if int(arrival_stats(state).removalsPending) > 0:
		return _arrival_fail(state, "arrival-removals-first", "先执行本日强制移除（1.6a），再放置到达算子")
	return {"ok": true}


static func _arrival_record_id(state: Dictionary, demand: Dictionary) -> String:
	var chosen := str(state.get("selected_record", ""))
	if chosen != "":
		return chosen
	return str(demand.get("recordId", ""))


static func _arrival_demand(state: Dictionary, index: int) -> Dictionary:
	for raw: Variant in _array(state.get("demands", [])):
		var demand: Dictionary = raw
		if int(demand.get("index", -1)) == index:
			return demand
	return {}


static func _arrival_fail(state: Dictionary, code: String, message: String) -> Dictionary:
	state["feedback"] = message
	return {"ok": false, "errorCode": code, "message": message}


# ── 掷骰与落位同窗（结果与附加事件同屏）────────────────────

static func roll_create(data: Dictionary = {}) -> Dictionary:
	var state := {"rolled": false, "required": true, "rows": [], "eventRows": [], "pending": [],
		"blockers": [], "feedback": ""}
	roll_sync(state, data)
	return state


## data: rolled/required/rows/eventRows/pending([{id,label,remaining}])/blockers([...])
static func roll_sync(state: Dictionary, data: Dictionary) -> Dictionary:
	state["rolled"] = bool(data.get("rolled", state.get("rolled", false)))
	state["required"] = bool(data.get("required", state.get("required", true)))
	state["rows"] = _copy_rows(data.get("rows", state.get("rows", [])))
	state["eventRows"] = _copy_rows(data.get("eventRows", state.get("eventRows", [])))
	var pending: Array = []
	for raw: Variant in _array(data.get("pending", [])):
		var row: Dictionary = raw if raw is Dictionary else {}
		pending.append({"id": str(row.get("id", "")), "label": str(row.get("label", row.get("id", ""))),
			"remaining": int(row.get("remaining", 0))})
	state["pending"] = pending
	state["blockers"] = _string_array(data.get("blockers", []))
	return {"ok": true, "stats": roll_stats(state)}


static func roll_stats(state: Dictionary) -> Dictionary:
	var need_roll := bool(state.get("required", true)) and not bool(state.get("rolled", false))
	var pending_count := 0
	var pending_remaining := 0
	for raw: Variant in _array(state.get("pending", [])):
		var row: Dictionary = raw
		pending_count += 1
		pending_remaining += maxi(0, int(row.get("remaining", 0)))
	var blocked_by: Array = []
	if need_roll:
		blocked_by.append("roll-not-made")
	if pending_remaining > 0:
		blocked_by.append("roll-pending")
	if not _array(state.get("blockers", [])).is_empty():
		blocked_by.append("roll-blocked")
	return {"rolled": bool(state.get("rolled", false)),
		"required": bool(state.get("required", true)), "needRoll": need_roll,
		"pendingCount": pending_count, "pendingRemaining": pending_remaining,
		"canContinue": blocked_by.is_empty(), "blockedBy": blocked_by}


static func roll_rows(state: Dictionary) -> Array:
	return _array(state.get("rows", [])).duplicate(true)


static func roll_event_rows(state: Dictionary) -> Array:
	return _array(state.get("eventRows", [])).duplicate(true)


## 第二屏完成：未掷骰、待落位未完成或阻塞时拒绝；成功只返回可换屏，不结束阶段。
static func roll_finish(state: Dictionary) -> Dictionary:
	var stats := roll_stats(state)
	if bool(stats.needRoll):
		var message := "先掷骰检定（1.6b）"
		state["feedback"] = message
		return {"ok": false, "errorCode": "roll-not-made", "message": message}
	if int(stats.pendingRemaining) > 0:
		var message := "还有 %d 项落位未完成" % int(stats.pendingRemaining)
		state["feedback"] = message
		return {"ok": false, "errorCode": "roll-pending", "message": message}
	if not _array(state.get("blockers", [])).is_empty():
		var message := str((_array(state.get("blockers", [])) as Array)[0])
		state["feedback"] = message
		return {"ok": false, "errorCode": "roll-blocked", "message": message}
	state["feedback"] = ""
	return {"ok": true, "endedPhase": false}


# ── 分组配额（按组限额与整批提交）────────────────────────────

static func groups_create(raw_groups: Array) -> Dictionary:
	var state := {"groups": []}
	groups_sync(state, raw_groups)
	return state


## 只保留 required>0 且候选非空的组；未变组保留已选（不再有效者剔除）。
static func groups_sync(state: Dictionary, raw_groups: Array) -> Dictionary:
	var old_selected := {}
	for raw: Variant in _array(state.get("groups", [])):
		var group: Dictionary = raw
		old_selected[str(group.get("id", ""))] = _string_array(group.get("selected", []))
	var groups: Array = []
	for raw: Variant in raw_groups:
		var source: Dictionary = raw if raw is Dictionary else {}
		var id := str(source.get("id", ""))
		if id == "":
			continue
		var required := int(source.get("required", 0))
		if required <= 0:
			continue
		var candidates: Array = []
		var candidate_ids: Array = []
		for raw_candidate: Variant in _array(source.get("candidates", [])):
			var candidate: Dictionary = raw_candidate if raw_candidate is Dictionary else {"id": str(raw_candidate), "label": str(raw_candidate)}
			var candidate_id := str(candidate.get("id", ""))
			if candidate_id == "":
				continue
			candidates.append({"id": candidate_id,
				"label": str(candidate.get("label", candidate_id))})
			candidate_ids.append(candidate_id)
		if candidates.is_empty():
			continue
		required = mini(required, candidates.size())
		var selected: Array = []
		for unit_id: Variant in _array(old_selected.get(id, [])):
			var text := str(unit_id)
			if candidate_ids.has(text) and not selected.has(text):
				selected.append(text)
		if selected.size() > required:
			selected.resize(required)
		groups.append({"id": id, "label": str(source.get("label", id)),
			"quota": int(source.get("quota", required)), "required": required,
			"candidates": candidates, "selected": selected})
	var changed := _groups_signature(groups) != _groups_signature(_array(state.get("groups", [])))
	state["groups"] = groups
	return {"ok": true, "changed": changed, "stats": groups_stats(state)}


static func groups_stats(state: Dictionary) -> Dictionary:
	var groups: Array = _array(state.get("groups", []))
	var outstanding: Array = []
	for raw: Variant in groups:
		var group: Dictionary = raw
		if _array(group.get("selected", [])).size() != int(group.get("required", 0)):
			outstanding.append(str(group.get("id", "")))
	return {"groupCount": groups.size(), "outstanding": outstanding,
		"outstandingCount": outstanding.size(), "ready": groups.size() > 0 and outstanding.is_empty()}


static func groups_toggle(state: Dictionary, group_id: String, unit_id: String) -> Dictionary:
	var group := _groups_find(state, group_id)
	if group.is_empty():
		return {"ok": false, "errorCode": "groups-missing", "message": "该集团军没有待解锁配额（2.4）"}
	var candidates: Array = _array(group.get("candidates", []))
	var candidate_ids: Array = []
	for raw: Variant in candidates:
		candidate_ids.append(str((raw as Dictionary).get("id", "")))
	if not candidate_ids.has(unit_id):
		return {"ok": false, "errorCode": "groups-unit", "message": "只能选择该集团军仍锁定的师"}
	var selected: Array = _string_array(group.get("selected", []))
	if selected.has(unit_id):
		selected.erase(unit_id)
		group["selected"] = selected
		return {"ok": true, "groupId": group_id, "unitId": unit_id, "selected": selected.duplicate(),
			"outstanding": selected.size() != int(group.get("required", 0))}
	var required := int(group.get("required", 0))
	if selected.size() >= required:
		return {"ok": false, "errorCode": "groups-quota",
			"message": "本回合该集团军最多选择 %d 个师" % required, "selected": selected.duplicate()}
	selected.append(unit_id)
	group["selected"] = selected
	return {"ok": true, "groupId": group_id, "unitId": unit_id, "selected": selected.duplicate(),
		"outstanding": selected.size() != required}


static func groups_outstanding(state: Dictionary) -> Array:
	return _array(groups_stats(state).outstanding).duplicate()


static func groups_ready(state: Dictionary) -> bool:
	var stats := groups_stats(state)
	return int(stats.groupCount) > 0 and bool(stats.ready)


static func groups_view(state: Dictionary) -> Array:
	var out: Array = []
	for raw: Variant in _array(state.get("groups", [])):
		var group: Dictionary = raw
		var selected: Array = _string_array(group.get("selected", []))
		var rows: Array = []
		for raw_candidate: Variant in _array(group.get("candidates", [])):
			var candidate: Dictionary = raw_candidate
			rows.append({"id": str(candidate.get("id", "")),
				"label": str(candidate.get("label", candidate.get("id", ""))),
				"selected": selected.has(str(candidate.get("id", "")))})
		var required := int(group.get("required", 0))
		out.append({"id": str(group.get("id", "")), "label": str(group.get("label", "")),
			"quota": int(group.get("quota", required)), "required": required,
			"selectedCount": selected.size(), "outstanding": selected.size() != required,
			"candidates": rows})
	return out


## 多组一次提交命令：任一组未选满即整批拒绝、不产生命令。
static func groups_submit_command(state: Dictionary) -> Dictionary:
	var groups: Array = _array(state.get("groups", []))
	if groups.is_empty():
		return {"ok": false, "errorCode": "groups-empty", "message": "没有待解锁的集团军"}
	var pending: Array = []
	var payload := {}
	for raw: Variant in groups:
		var group: Dictionary = raw
		var id := str(group.get("id", ""))
		var selected := _string_array(group.get("selected", []))
		if selected.size() != int(group.get("required", 0)):
			pending.append(id)
			continue
		payload[id] = selected.duplicate()
	if not pending.is_empty():
		return {"ok": false, "errorCode": "groups-incomplete",
			"message": "还有 %d 个集团军未选满配额" % pending.size(), "pending": pending}
	return {"ok": true, "groups": payload.duplicate(true),
		"command": {"type": "mobilization-submit", "groups": payload.duplicate(true)}}


# ── 重建：选择/付款/落位/取消 ──────────────────────────────

static func rebuild_create(candidates: Array) -> Dictionary:
	var state := {"candidates": [], "selected": "", "rebuild_type": "", "mode": "combat",
		"quote": {}, "feedback": ""}
	rebuild_sync(state, candidates)
	return state


static func rebuild_sync(state: Dictionary, candidates: Array) -> Dictionary:
	var rows: Array = []
	var keys: Array = []
	for raw: Variant in candidates:
		var source: Dictionary = raw if raw is Dictionary else {}
		var key := str(source.get("key", ""))
		if key == "":
			continue
		keys.append(key)
		rows.append({"key": key, "label": str(source.get("label", key)),
			"suggestedType": str(source.get("suggestedType", "")),
			"types": _string_array(source.get("types", [])),
			"aircraft": bool(source.get("aircraft", false)),
			"hexes": _string_array(source.get("hexes", [])),
			"boxHex": str(source.get("boxHex", ""))})
	var old_selected := str(state.get("selected", ""))
	state["candidates"] = rows
	if old_selected != "" and not keys.has(old_selected):
		state["selected"] = ""
		state["rebuild_type"] = ""
		state["quote"] = {}
		state["feedback"] = ""
	elif old_selected != "" and str(state.get("rebuild_type", "")) == "":
		var selected_row := _rebuild_candidate(state, old_selected)
		state["rebuild_type"] = str(selected_row.get("suggestedType", ""))
	return {"ok": true, "changed": true, "count": rows.size()}


static func rebuild_select(state: Dictionary, key: String) -> Dictionary:
	var candidate := _rebuild_candidate(state, key)
	if candidate.is_empty():
		state["feedback"] = "重建候选不存在"
		return {"ok": false, "errorCode": "rebuild-candidate", "message": "重建候选不存在"}
	state["selected"] = key
	state["rebuild_type"] = str(candidate.get("suggestedType", ""))
	state["mode"] = "combat"
	state["quote"] = {}
	state["feedback"] = ""
	return {"ok": true, "key": key, "suggestedType": state["rebuild_type"],
		"types": _array(candidate.get("types", [])).duplicate()}


static func rebuild_set_type(state: Dictionary, kind: String) -> Dictionary:
	if str(state.get("selected", "")) == "":
		return {"ok": false, "errorCode": "rebuild-select", "message": "先选择要重建的算子"}
	var candidate := _rebuild_candidate(state, str(state.get("selected", "")))
	var types: Array = _array(candidate.get("types", []))
	if not types.is_empty() and not types.has(kind):
		return {"ok": false, "errorCode": "rebuild-type", "message": "该单位没有该重建表行"}
	state["rebuild_type"] = kind
	state["quote"] = {}
	state["feedback"] = ""
	return {"ok": true, "rebuildType": kind}


static func rebuild_set_mode(state: Dictionary, mode: String) -> Dictionary:
	if str(state.get("selected", "")) == "":
		return {"ok": false, "errorCode": "rebuild-select", "message": "先选择要重建的算子"}
	if mode not in ["combat", "move"]:
		return {"ok": false, "errorCode": "rebuild-mode", "message": "重建后的模式只能选战斗面或移动面（13.5b）"}
	state["mode"] = mode
	state["quote"] = {}
	state["feedback"] = ""
	return {"ok": true, "mode": mode}


## 宿主把规则层的报价结果（只读、不扣费）交给共享模型；失败时保留原因并禁止落位。
static func rebuild_set_quote(state: Dictionary, quote: Dictionary) -> Dictionary:
	var normalized := {"ok": bool(quote.get("ok", false)),
		"cost": quote.get("cost", {}) if quote.get("cost", {}) is Dictionary else {},
		"costText": str(quote.get("costText", "")),
		"message": str(quote.get("message", "")),
		"errorCode": str(quote.get("errorCode", ""))}
	state["quote"] = normalized
	state["feedback"] = "" if normalized.ok else str(normalized.message)
	return {"ok": true, "canPlace": normalized.ok}


static func rebuild_can_place(state: Dictionary) -> bool:
	return str(state.get("selected", "")) != "" and bool((state.get("quote", {}) as Dictionary).get("ok", false))


## 点落点重建：未选/未通过报价/非法落点都不产生命令；成功只返回命令，不扣费不改权威状态。
static func rebuild_click_hex(state: Dictionary, hex: String) -> Dictionary:
	var gate := _rebuild_place_gate(state)
	if not bool(gate.get("ok", false)):
		return gate
	var key := str(state.get("selected", ""))
	var candidate := _rebuild_candidate(state, key)
	var allowed: Array = _array(candidate.get("hexes", []))
	if not allowed.has(hex) and not allowed.has(str(hex)):
		state["feedback"] = "该格不满足重建落点条件（13.5a）"
		return {"ok": false, "errorCode": "rebuild-hex", "message": state["feedback"]}
	state["feedback"] = ""
	var command := {"type": "rebuild", "key": key, "hex": str(hex), "steps": 0,
		"rebuildType": str(state.get("rebuild_type", "")), "mode": str(state.get("mode", "combat"))}
	return {"ok": true, "command": command,
		"placement": {"key": key, "hex": str(hex), "rebuildType": command.rebuildType,
			"mode": command.mode}}


static func rebuild_place_box(state: Dictionary) -> Dictionary:
	var gate := _rebuild_place_gate(state)
	if not bool(gate.get("ok", false)):
		return gate
	var key := str(state.get("selected", ""))
	var candidate := _rebuild_candidate(state, key)
	var box_hex := str(candidate.get("boxHex", ""))
	if not bool(candidate.get("aircraft", false)) or box_hex == "":
		state["feedback"] = "该单位不能重建至图外机场"
		return {"ok": false, "errorCode": "rebuild-no-box", "message": state["feedback"]}
	state["feedback"] = ""
	var command := {"type": "rebuild", "key": key, "hex": box_hex, "steps": 0,
		"rebuildType": str(state.get("rebuild_type", "")), "mode": str(state.get("mode", "combat"))}
	return {"ok": true, "command": command,
		"placement": {"key": key, "hex": box_hex, "rebuildType": command.rebuildType,
			"mode": command.mode}}


## 取消重建：清掉选择/报价/类型与模式，不产生费用；返回 charged=false。
static func rebuild_cancel(state: Dictionary) -> Dictionary:
	state["selected"] = ""
	state["rebuild_type"] = ""
	state["mode"] = "combat"
	state["quote"] = {}
	state["feedback"] = "已取消（未付款）"
	return {"ok": true, "cancelled": true, "charged": false, "command": {}}


static func rebuild_after_commit(state: Dictionary) -> void:
	state["selected"] = ""
	state["rebuild_type"] = ""
	state["mode"] = "combat"
	state["quote"] = {}
	state["feedback"] = ""


static func rebuild_view(state: Dictionary, holdings: Dictionary = {}) -> Dictionary:
	var selected_key := str(state.get("selected", ""))
	var rows: Array = []
	for raw: Variant in _array(state.get("candidates", [])):
		var candidate: Dictionary = raw
		rows.append({"key": str(candidate.get("key", "")), "label": str(candidate.get("label", "")),
			"selected": str(candidate.get("key", "")) == selected_key,
			"aircraft": bool(candidate.get("aircraft", false)),
			"types": _array(candidate.get("types", [])).duplicate(),
			"suggestedType": str(candidate.get("suggestedType", ""))})
	var quote: Dictionary = state.get("quote", {}) if state.get("quote", {}) is Dictionary else {}
	var detail := {}
	if selected_key != "":
		var candidate := _rebuild_candidate(state, selected_key)
		detail = {"key": selected_key, "label": str(candidate.get("label", selected_key)),
			"aircraft": bool(candidate.get("aircraft", false)),
			"types": _array(candidate.get("types", [])).duplicate(),
			"rebuildType": str(state.get("rebuild_type", "")),
			"mode": str(state.get("mode", "combat")),
			"cost": quote.get("cost", {}), "costText": str(quote.get("costText", "")),
			"canPlace": rebuild_can_place(state),
			"quoteOk": bool(quote.get("ok", false)),
			"message": str(quote.get("message", "")),
			"boxAvailable": bool(candidate.get("aircraft", false)) and str(candidate.get("boxHex", "")) != ""}
	var hint := "选择待重建算子"
	if selected_key != "":
		if quote.is_empty():
			hint = "核算重建费用中"
		elif not bool(quote.get("ok", false)):
			hint = str(quote.get("message", "补员不足"))
		else:
			hint = "点地图高亮格落位；取消不扣费"
	return {"candidates": rows, "selected": detail, "hint": hint,
		"holdings": holdings.duplicate(true), "feedback": str(state.get("feedback", ""))}


static func _rebuild_place_gate(state: Dictionary) -> Dictionary:
	var key := str(state.get("selected", ""))
	if key == "":
		state["feedback"] = "先选择要重建的算子"
		return {"ok": false, "errorCode": "rebuild-select", "message": state["feedback"]}
	var quote: Dictionary = state.get("quote", {}) if state.get("quote", {}) is Dictionary else {}
	if quote.is_empty():
		state["feedback"] = "尚未核算重建费用"
		return {"ok": false, "errorCode": "rebuild-quote", "message": state["feedback"]}
	if not bool(quote.get("ok", false)):
		state["feedback"] = str(quote.get("message", "补员不足"))
		return {"ok": false, "errorCode": str(quote.get("errorCode", "rebuild-unaffordable")),
			"message": state["feedback"]}
	return {"ok": true}


static func _rebuild_candidate(state: Dictionary, key: String) -> Dictionary:
	if key == "":
		return {}
	for raw: Variant in _array(state.get("candidates", [])):
		var candidate: Dictionary = raw
		if str(candidate.get("key", "")) == key:
			return candidate
	return {}


static func _groups_find(state: Dictionary, group_id: String) -> Dictionary:
	for raw: Variant in _array(state.get("groups", [])):
		var group: Dictionary = raw
		if str(group.get("id", "")) == group_id:
			return group
	return {}


static func _groups_signature(groups: Array) -> String:
	var parts: Array = []
	for raw: Variant in groups:
		var group: Dictionary = raw
		parts.append("%s:%d:%s" % [str(group.get("id", "")), int(group.get("required", 0)),
			",".join(_string_array(group.get("selected", [])))])
	return "|".join(parts)


static func _copy_rows(raw: Variant) -> Array:
	var out: Array = []
	for item: Variant in _array(raw):
		var row: Dictionary = item if item is Dictionary else {}
		out.append({"label": str(row.get("label", "")), "value": str(row.get("value", ""))})
	return out


static func _string_array(raw: Variant) -> Array:
	var out: Array = []
	for item: Variant in _array(raw):
		var text := str(item)
		if text != "" and not out.has(text):
			out.append(text)
	return out


static func _array(value: Variant) -> Array:
	return value if value is Array else []
