extends RefCounted

## 通规地图付款选择共享交互模型：候选来源、地图高亮、同格多来源、点击事件消费与确认/取消。
## 只接收调用方传入的基地、飞机、来源、费用与当前步骤；不引用作品或会话，不写权威状态。
## 合格性与图外免费等例外由运行时投影进 sources / free / capacity，本文件只做交互与校验。

const STEP_SELECT := "select"
const STEP_PAY := "pay"


## 建立付款选择态。context 字段：
##   step: "select" 选机步骤 | "pay" 付款步骤（缺省 pay）
##   base / baseLabel: 当前基地标识与显示名（来源模型无需知道任何基地编号）
##   aircraft: 已选飞机 id 或含 id 的字典数组
##   capacity: 整备容量上限（0 表示不限）
##   sources: 运行时已判定的合法来源 [{id, hex, tokens, subject?, ...}]（同格多条即多站）
##   cost: 本次费用（默认 1）
##   selected: 初始来源 id（无效或付不出时回退到首个可付来源）
##   free: 图外/免费整备，无需来源
##   commandType / commandExtra: 确认命令的种类与附加字段
##   autoSelect: 进入付款时是否自动选中首个可付来源（缺省 true；燃料等模式传 false）
##   commandMode: "payment"（缺省，确认命令带基地/飞机/来源）| "custom"（只带 commandExtra + 来源）
static func create(context: Dictionary = {}) -> Dictionary:
	var step := str(context.get("step", STEP_PAY))
	if step != STEP_SELECT and step != STEP_PAY:
		step = STEP_PAY
	var cost := int(context.get("cost", 1))
	if cost < 0:
		cost = 0
	var free := bool(context.get("free", false))
	var capacity := int(context.get("capacity", 0))
	if capacity < 0:
		capacity = 0
	var base := _base_id(context.get("base", ""))
	var sources := _normalize_sources(_array(context.get("sources", [])), cost)
	var state := {
		"step": step,
		"base": base,
		"baseLabel": str(context.get("baseLabel", base)),
		"aircraft": _normalize_aircraft(context.get("aircraft", [])),
		"capacity": capacity,
		"cost": cost,
		"free": free,
		"sources": sources,
		"selected": str(context.get("selected", "")),
		"notice": "",
		"confirmed": false,
		"closed": false,
		"charged": false,
		"commandType": str(context.get("commandType", "refit-base")),
		"commandExtra": _dict(context.get("commandExtra", {})).duplicate(true),
		"autoSelect": bool(context.get("autoSelect", true)),
		"commandMode": str(context.get("commandMode", "payment")),
	}
	_sync_selection(state)
	return state


## 运行时投影刷新：只更新传入的字段，保留仍合法且付得起的已选来源；失效则重新取首个可付来源。
static func refresh(state: Dictionary, context: Dictionary) -> Dictionary:
	if bool(state.get("closed", false)) or bool(state.get("confirmed", false)):
		return {"ok": false, "errorCode": "payment:closed", "message": "当前付款已结束",
			"selected": str(state.get("selected", ""))}
	var previous := str(state.get("selected", ""))
	var old_step := str(state.get("step", ""))
	if context.has("step"):
		var step := str(context.get("step", ""))
		if step == STEP_SELECT or step == STEP_PAY:
			state["step"] = step
	if context.has("base"):
		state["base"] = _base_id(context.get("base", ""))
		state["baseLabel"] = str(context.get("baseLabel", state.get("base", "")))
	elif context.has("baseLabel"):
		state["baseLabel"] = str(context.get("baseLabel", ""))
	if context.has("aircraft"):
		state["aircraft"] = _normalize_aircraft(context.get("aircraft", []))
	if context.has("capacity"):
		state["capacity"] = maxi(0, int(context.get("capacity", 0)))
	if context.has("cost"):
		state["cost"] = maxi(0, int(context.get("cost", 0)))
	if context.has("free"):
		state["free"] = bool(context.get("free", false))
	if context.has("sources"):
		state["sources"] = _normalize_sources(_array(context.get("sources", [])),
			int(state.get("cost", 0)))
	elif context.has("cost"):
		state["sources"] = _normalize_sources(_array(state.get("sources", [])),
			int(state.get("cost", 0)))
	if context.has("commandType"):
		state["commandType"] = str(context.get("commandType", "refit-base"))
	if context.has("commandExtra"):
		state["commandExtra"] = _dict(context.get("commandExtra", {})).duplicate(true)
	state["selected"] = previous
	_sync_selection(state)
	return {"ok": true, "step": str(state.get("step", "")),
		"selected": str(state.get("selected", "")), "changed": previous != str(state.get("selected", "")),
		"stepChanged": old_step != str(state.get("step", ""))}


static func step_of(state: Dictionary) -> String:
	return str(state.get("step", ""))


static func base_of(state: Dictionary) -> String:
	return str(state.get("base", ""))


static func aircraft_ids(state: Dictionary) -> Array:
	return _array(state.get("aircraft", [])).duplicate()


static func selected_source(state: Dictionary) -> String:
	return str(state.get("selected", ""))


static func selected_hex(state: Dictionary) -> String:
	var row := _find_row(state, str(state.get("selected", "")))
	return str(row.get("hex", "")) if not row.is_empty() else ""


static func is_closed(state: Dictionary) -> bool:
	return bool(state.get("closed", false))


static func is_confirmed(state: Dictionary) -> bool:
	return bool(state.get("confirmed", false))


## 仅付款步骤且非免费、未关闭未确认时接管地图点击；其余时刻一律不消费，交还普通选格。
static func is_payment_active(state: Dictionary) -> bool:
	return not bool(state.get("closed", false)) and not bool(state.get("confirmed", false)) \
		and str(state.get("step", "")) == STEP_PAY and not bool(state.get("free", false))


static func sources_view(state: Dictionary) -> Array:
	var rows: Array = _array(state.get("sources", []))
	return rows.duplicate(true)


## 同格分组：同格多站可逐条区分（id / 标签 / 槽位），地图点击不替玩家默认取第一条。
static func same_hex_groups(state: Dictionary) -> Array:
	var order: Array = []
	var groups: Dictionary = {}
	for raw: Variant in _array(state.get("sources", [])):
		var row: Dictionary = raw if raw is Dictionary else {}
		var hex := str(row.get("hex", ""))
		if not groups.has(hex):
			order.append(hex)
			groups[hex] = {"hex": hex, "ids": [], "labels": [], "count": 0, "multiple": false,
				"selectedId": ""}
		var group: Dictionary = groups[hex]
		(group.get("ids") as Array).append(str(row.get("id", "")))
		(group.get("labels") as Array).append(str(row.get("label", "")))
		group["count"] = int(group.get("count", 0)) + 1
	var out: Array = []
	for raw_hex: Variant in order:
		var hex := str(raw_hex)
		var group: Dictionary = groups[hex]
		group["multiple"] = int(group.get("count", 0)) > 1
		for raw_id: Variant in (group.get("ids") as Array):
			if str(raw_id) == str(state.get("selected", "")):
				group["selectedId"] = str(raw_id)
		out.append(group)
	return out


## 地图高亮：只在付款步骤有效；候选格全部列出，值表示该格是否有当前选中的来源。
static func map_marks(state: Dictionary) -> Dictionary:
	if not is_payment_active(state):
		return {}
	var marks: Dictionary = {}
	var selected := str(state.get("selected", ""))
	for raw: Variant in _array(state.get("sources", [])):
		var row: Dictionary = raw if raw is Dictionary else {}
		var hex := str(row.get("hex", ""))
		if hex == "":
			continue
		var chosen := str(row.get("id", "")) == selected and selected != ""
		marks[hex] = bool(marks.get(hex, false)) or chosen
	return marks


static func highlight_hexes(state: Dictionary) -> Array:
	var marks := map_marks(state)
	var out: Array = []
	for raw_hex: Variant in marks:
		out.append(str(raw_hex))
	return out


## 选机步骤：按容量勾选/取消飞机；超容量或名单外拒绝且不改选择。
static func toggle_aircraft(state: Dictionary, aircraft_id: String, candidates: Array = []) -> Dictionary:
	if bool(state.get("closed", false)) or bool(state.get("confirmed", false)):
		return {"ok": false, "errorCode": "payment:closed", "message": "当前整备已结束",
			"aircraft": aircraft_ids(state)}
	if str(state.get("step", "")) != STEP_SELECT:
		return {"ok": false, "errorCode": "payment:step", "message": "只能在选机步骤调整待整备飞机",
			"aircraft": aircraft_ids(state)}
	var id := str(aircraft_id)
	if id == "":
		return {"ok": false, "errorCode": "payment:aircraft", "message": "请选择一架待整备飞机",
			"aircraft": aircraft_ids(state)}
	if not candidates.is_empty():
		var known := false
		for raw: Variant in candidates:
			if str(raw) == id:
				known = true
				break
		if not known:
			return {"ok": false, "errorCode": "payment:aircraft", "message": "所选飞机不在待整备名单内",
				"aircraft": aircraft_ids(state)}
	var selected: Array = _array(state.get("aircraft", []))
	if selected.has(id):
		selected.erase(id)
		state["aircraft"] = selected
		return {"ok": true, "action": "deselect", "aircraft": selected.duplicate(), "message": ""}
	var capacity := int(state.get("capacity", 0))
	if capacity > 0 and selected.size() >= capacity:
		return {"ok": false, "errorCode": "payment:capacity",
			"message": "超出基地本阶段整备容量（上限 %d 架）" % capacity,
			"aircraft": selected.duplicate()}
	selected.append(id)
	state["aircraft"] = selected
	return {"ok": true, "action": "select", "aircraft": selected.duplicate(), "message": ""}


## 确认选机进入付款步骤；无飞机、超容量、无来源或来源不足都在此拒绝。
static func enter_pay(state: Dictionary) -> Dictionary:
	if bool(state.get("closed", false)):
		return {"ok": false, "errorCode": "payment:closed", "message": "当前整备已结束"}
	if bool(state.get("confirmed", false)):
		return {"ok": false, "errorCode": "payment:done", "message": "该笔整备已确认"}
	if str(state.get("step", "")) != STEP_SELECT:
		return {"ok": false, "errorCode": "payment:step", "message": "当前已在付款步骤"}
	var reason := _blocked_reason(state)
	if reason != "":
		return {"ok": false, "errorCode": "payment:" + reason, "message": _message_for(reason, state)}
	state["step"] = STEP_PAY
	state["selected"] = ""
	state["notice"] = ""
	_sync_selection(state)
	return {"ok": true, "step": STEP_PAY, "selected": str(state.get("selected", "")), "message": ""}


## 返回选机：清掉已选来源、退出付款接管，不扣费。
static func back_to_select(state: Dictionary) -> Dictionary:
	if bool(state.get("closed", false)):
		return {"ok": false, "errorCode": "payment:closed", "message": "当前整备已结束"}
	if bool(state.get("confirmed", false)):
		return {"ok": false, "errorCode": "payment:done", "message": "该笔整备已确认"}
	state["step"] = STEP_SELECT
	state["selected"] = ""
	state["notice"] = ""
	state["charged"] = false
	_sync_selection(state)
	return {"ok": true, "step": STEP_SELECT, "charged": false, "message": ""}


## 来源清单点选（含同格多站时逐条区分）；不可付/清单外拒绝。
static func select_source(state: Dictionary, source_id: String) -> Dictionary:
	if bool(state.get("closed", false)) or bool(state.get("confirmed", false)):
		return {"ok": false, "errorCode": "payment:closed", "message": "当前付款已结束",
			"selected": str(state.get("selected", ""))}
	if str(state.get("step", "")) != STEP_PAY:
		return {"ok": false, "errorCode": "payment:step", "message": "请先确认整备进入付款步骤",
			"selected": str(state.get("selected", ""))}
	if bool(state.get("free", false)):
		return {"ok": false, "errorCode": "payment:free", "message": "图外整备免费，无需选择来源",
			"selected": ""}
	var id := str(source_id)
	var row := _find_row(state, id)
	if id == "" or row.is_empty():
		return {"ok": false, "errorCode": "payment:source", "message": "该来源不在候选清单内",
			"selected": str(state.get("selected", ""))}
	if not bool(row.get("affordable", false)):
		return {"ok": false, "errorCode": "payment:insufficient",
			"message": _message_for("insufficient", state), "selected": str(state.get("selected", ""))}
	var previous := str(state.get("selected", ""))
	state["selected"] = id
	state["notice"] = ""
	_sync_selection(state)
	return {"ok": true, "selected": id, "changed": previous != id, "message": ""}


## 地图点击：付款步骤内恒消费（即使该格同时是另一座基地/普通格子），
## 同格单站直接改付款来源；同格多站要求到清单选定；非候选/不足则留反馈且不改选择。
## 退出付款（取消/确认/返回选机/免费）后 consumed=false，恢复普通选格。
static func click_hex(state: Dictionary, hex: String) -> Dictionary:
	var selected := str(state.get("selected", ""))
	if not is_payment_active(state):
		return {"consumed": false, "action": "pass", "sourceId": "", "selected": selected,
			"notice": "", "message": "", "changed": false}
	var rows_at: Array = []
	var affordable: Array = []
	for raw: Variant in _array(state.get("sources", [])):
		var row: Dictionary = raw if raw is Dictionary else {}
		if str(row.get("hex", "")) != str(hex):
			continue
		rows_at.append(row)
		if bool(row.get("affordable", false)):
			affordable.append(row)
	if rows_at.is_empty():
		var missing := "该格不是合法补给来源，请选择高亮的补给站"
		return {"consumed": true, "action": "reject", "reason": "not-candidate", "hex": str(hex),
			"sourceId": "", "selected": selected, "notice": missing, "message": missing,
			"changed": false}
	if affordable.is_empty():
		var short := _message_for("insufficient", state)
		return {"consumed": true, "action": "reject", "reason": "insufficient", "hex": str(hex),
			"sourceId": "", "selected": selected, "notice": short, "message": short,
			"changed": false}
	if rows_at.size() > 1:
		var ids: Array = []
		for row: Dictionary in affordable:
			ids.append(str(row.get("id", "")))
		var note := "该格有 %d 个来源，请在来源清单中选定一项" % rows_at.size()
		state["notice"] = note
		return {"consumed": true, "action": "choose", "reason": "multiple", "hex": str(hex),
			"ids": ids, "sourceId": "", "selected": selected, "notice": note, "message": note,
			"changed": false}
	var picked: Dictionary = affordable[0]
	var picked_id := str(picked.get("id", ""))
	state["selected"] = picked_id
	state["notice"] = ""
	_sync_selection(state)
	return {"consumed": true, "action": "select", "sourceId": picked_id,
		"selected": picked_id, "notice": "", "message": "", "changed": selected != picked_id}


## 确认命令：只有付款步骤（或免费整备）可确认；同一状态只放行一次，防重复扣费。
static func confirm_command(state: Dictionary) -> Dictionary:
	if bool(state.get("closed", false)):
		return {"ok": false, "errorCode": "payment:closed", "message": "当前付款已结束"}
	if bool(state.get("confirmed", false)):
		return {"ok": false, "errorCode": "payment:done", "message": "该笔整备已确认，请勿重复提交"}
	var step := str(state.get("step", ""))
	if step != STEP_PAY:
		return {"ok": false, "errorCode": "payment:step", "message": "请先确认整备进入付款步骤"}
	var free := bool(state.get("free", false))
	var reason := _blocked_reason(state)
	if reason != "":
		return {"ok": false, "errorCode": "payment:" + reason, "message": _message_for(reason, state)}
	var selected := "" if free else str(state.get("selected", ""))
	var command: Dictionary = _dict(state.get("commandExtra", {})).duplicate(true)
	command["type"] = str(state.get("commandType", "refit-base"))
	var base := str(state.get("base", ""))
	var custom := str(state.get("commandMode", "payment")) == "custom"
	if not custom:
		if base != "":
			command["hex"] = base
		command["aircraftIds"] = _array(state.get("aircraft", [])).duplicate()
	if not free:
		command["source"] = selected
	state["confirmed"] = true
	state["charged"] = not free
	state["notice"] = ""
	return {"ok": true, "command": command, "source": selected,
		"aircraft": _array(state.get("aircraft", [])).duplicate(), "base": base,
		"cost": 0 if free else int(state.get("cost", 0)), "free": free,
		"charged": not free, "message": ""}


## 运行时拒绝后回滚确认标记：保留已选来源与步骤，允许修正后再次确认。
static func reopen(state: Dictionary) -> Dictionary:
	state["confirmed"] = false
	state["charged"] = false
	return state


## 取消：退出付款、清选择、不扣费、不产出命令。
static func cancel(state: Dictionary) -> Dictionary:
	state["closed"] = true
	state["step"] = ""
	state["selected"] = ""
	state["confirmed"] = false
	state["charged"] = false
	state["notice"] = ""
	_sync_selection(state)
	return {"ok": true, "cancelled": true, "charged": false, "command": null}


## 面板/摘要投影：步骤、基地、飞机与容量、费用、来源行、同格分组、阻挡原因与按钮可用性。
static func summary(state: Dictionary) -> Dictionary:
	var rows := sources_view(state)
	var selected := str(state.get("selected", ""))
	var selected_row: Dictionary = {}
	var selected_tokens := 0
	for raw: Variant in rows:
		var row: Dictionary = raw if raw is Dictionary else {}
		if str(row.get("id", "")) == selected and selected != "":
			selected_row = row
			selected_tokens = int(row.get("tokens", 0))
			break
	var aircraft: Array = _array(state.get("aircraft", []))
	var capacity := int(state.get("capacity", 0))
	var step := str(state.get("step", ""))
	var free := bool(state.get("free", false))
	var blocked := _blocked_reason(state)
	var closed := bool(state.get("closed", false))
	var confirmed := bool(state.get("confirmed", false))
	var cost := int(state.get("cost", 0))
	return {
		"step": step,
		"base": str(state.get("base", "")),
		"baseLabel": str(state.get("baseLabel", "")),
		"aircraft": aircraft.duplicate(),
		"aircraftCount": aircraft.size(),
		"capacity": capacity,
		"overCapacity": capacity > 0 and aircraft.size() > capacity,
		"cost": cost,
		"free": free,
		"sources": rows,
		"sameHexGroups": same_hex_groups(state),
		"selected": selected,
		"selectedRow": selected_row.duplicate(true),
		"selectedLabel": str(selected_row.get("label", "")),
		"selectedTokens": selected_tokens,
		"afterTokens": 0 if selected_row.is_empty() else selected_tokens - cost,
		"blocked": blocked,
		"blockedMessage": _message_for(blocked, state),
		"notice": str(state.get("notice", "")),
		"canEnterPay": step == STEP_SELECT and not closed and not confirmed and blocked == "",
		"canConfirm": step == STEP_PAY and not closed and not confirmed and blocked == "",
		"confirmed": confirmed,
		"charged": bool(state.get("charged", false)),
		"paymentActive": is_payment_active(state),
	}


static func _base_id(value: Variant) -> String:
	if value is Dictionary:
		var row: Dictionary = value
		return str(row.get("id", row.get("hex", "")))
	if value == null:
		return ""
	return str(value)


static func _normalize_aircraft(value: Variant) -> Array:
	var out: Array = []
	if not value is Array:
		return out
	for raw: Variant in value:
		var id := ""
		if raw is Dictionary:
			id = str((raw as Dictionary).get("id", ""))
		elif raw != null:
			id = str(raw)
		if id != "" and not out.has(id):
			out.append(id)
	return out


static func _normalize_sources(raw_sources: Array, cost: int) -> Array:
	var valid: Array = []
	var seen: Dictionary = {}
	for raw: Variant in raw_sources:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		var subject := str(row.get("subject", row.get("label", row.get("name", ""))))
		if subject == "":
			subject = "补给站"
		valid.append({"id": id, "hex": str(row.get("hex", "")),
			"tokens": int(row.get("tokens", 0)), "subject": subject})
	var counts: Dictionary = {}
	for row: Dictionary in valid:
		var hex := str(row.get("hex", ""))
		counts[hex] = int(counts.get(hex, 0)) + 1
	var slots: Dictionary = {}
	var out: Array = []
	for row: Dictionary in valid:
		var hex := str(row.get("hex", ""))
		var slot := int(slots.get(hex, 0)) + 1
		slots[hex] = slot
		var count := int(counts.get(hex, 0))
		var tokens := int(row.get("tokens", 0))
		var subject := str(row.get("subject", ""))
		var label := "%s · %s · %dT" % [hex, subject, tokens]
		if hex == "":
			label = "%s · %dT" % [subject, tokens]
		elif count > 1:
			label = "%s · %s #%d · %dT" % [hex, subject, slot, tokens]
		out.append({
			"id": str(row.get("id", "")),
			"hex": hex,
			"tokens": tokens,
			"subject": str(row.get("subject", "")),
			"slot": slot,
			"sameHexCount": count,
			"sameHex": count > 1,
			"affordable": tokens >= cost,
			"selected": false,
			"label": label,
		})
	return out


static func _sync_selection(state: Dictionary) -> void:
	var step := str(state.get("step", ""))
	var free := bool(state.get("free", false))
	var selected := str(state.get("selected", ""))
	var keep := false
	if step == STEP_PAY and not free and selected != "":
		var row := _find_row(state, selected)
		keep = not row.is_empty() and bool(row.get("affordable", false))
	if not keep:
		selected = ""
		if step == STEP_PAY and not free and bool(state.get("autoSelect", true)):
			for raw: Variant in _array(state.get("sources", [])):
				var row: Dictionary = raw if raw is Dictionary else {}
				if bool(row.get("affordable", false)):
					selected = str(row.get("id", ""))
					break
	state["selected"] = selected
	for raw: Variant in _array(state.get("sources", [])):
		var row: Dictionary = raw if raw is Dictionary else {}
		row["selected"] = selected != "" and str(row.get("id", "")) == selected


static func _find_row(state: Dictionary, source_id: String) -> Dictionary:
	if source_id == "":
		return {}
	for raw: Variant in _array(state.get("sources", [])):
		var row: Dictionary = raw if raw is Dictionary else {}
		if str(row.get("id", "")) == source_id:
			return row
	return {}


static func _blocked_reason(state: Dictionary) -> String:
	if bool(state.get("closed", false)):
		return "closed"
	if bool(state.get("confirmed", false)):
		return ""
	var step := str(state.get("step", ""))
	if step != STEP_SELECT and step != STEP_PAY:
		return "closed"
	var aircraft: Array = _array(state.get("aircraft", []))
	if aircraft.is_empty():
		return "no-aircraft"
	var capacity := int(state.get("capacity", 0))
	if capacity > 0 and aircraft.size() > capacity:
		return "capacity"
	var free := bool(state.get("free", false))
	if free:
		return ""
	var rows: Array = _array(state.get("sources", []))
	if rows.is_empty():
		return "no-source"
	var any_affordable := false
	for raw: Variant in rows:
		var row: Dictionary = raw if raw is Dictionary else {}
		if bool(row.get("affordable", false)):
			any_affordable = true
			break
	if not any_affordable:
		return "insufficient"
	if step == STEP_PAY:
		var selected := str(state.get("selected", ""))
		var picked := _find_row(state, selected)
		if picked.is_empty():
			return "no-selection"
		if not bool(picked.get("affordable", false)):
			return "insufficient"
	return ""


static func _message_for(reason: String, state: Dictionary) -> String:
	match reason:
		"closed":
			return "当前整备已结束"
		"no-aircraft":
			return "请选择待整备的飞机"
		"capacity":
			return "超出基地本阶段整备容量"
		"no-source":
			return "没有可用的补给来源"
		"insufficient":
			return "补给不足，无法支付 %dT" % int(state.get("cost", 0))
		"no-selection":
			return "请选择地图高亮的补给站或来源清单中的一项"
	return ""


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []
