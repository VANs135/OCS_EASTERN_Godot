extends RefCounted

## 通规 §12.5c 燃料补给共享交互模型：单单位 / 批量 / 编队 / 指挥部入口共用地图选站与付款。
## 只接收运行时投影（方式、来源 id/格号/可付额、覆盖对象、费用）并回传选择/确认意图；
## 内部复用 PaymentUI 的候选高亮、同格多源、点击消费与确认防重。本文件不引用作品或会话、不写权威状态。
## 供油资格、费用口径与油标有效期留在运行时；共享层只消费投影并处理同格、无来源与已付款状态。

const PaymentUI := preload("res://scripts/view/series_ui/series_payment_ui.gd")
const METHODS := ["single", "batch", "formation", "hq"]


static func method_label(method: String) -> String:
	match method:
		"formation":
			return "编队加油"
		"hq":
			return "指挥部加油"
		"batch":
			return "批量供油"
	return "供油"


static func menu_label(method: String) -> String:
	match method:
		"formation":
			return "编队加油 1SP"
		"hq":
			return "指挥部加油 1SP"
		"batch":
			return "批量供油"
	return "供油 1T"


static func method_note(method: String) -> String:
	match method:
		"formation":
			return "1 SP · 同一来源可供油的编队成员"
		"hq":
			return "1 SP · 投送距离内的独立单位"
		"batch":
			return "每枚 1 T · 逐枚供油"
	return "1 T · 仅在本阶段有效"


## 建立加油交互态。context 字段：
##   method: single | batch | formation | hq
##   cost / costUnit: 本次费用与单位（缺省按方式取 T / SP）
##   subject: 受注对象 {id,name,hex}
##   targets: 覆盖对象清单 [{id,name,hex}]（缺省为 subject）
##   sources: 运行时已判定的候选来源 [{id,hex,tokens,subject,covered:[...]}]；
##            covered 为覆盖对象清单；共享层按 tokens>=cost 且有覆盖筛出可用来源
##   paid: 运行时已标记为已付款（同一组件处理不可重复支付）
##   command: 确认命令基础字段（不含 source）；或 commandType + commandExtra
static func create(context: Dictionary = {}) -> Dictionary:
	var raw_method := str(context.get("method", "single"))
	var method := raw_method if METHODS.has(raw_method) else "single"
	var cost := maxi(0, int(context.get("cost", 1)))
	var default_unit := "SP" if method in ["formation", "hq"] else "T"
	var cost_unit := str(context.get("costUnit", default_unit))
	if cost_unit == "":
		cost_unit = default_unit
	var subject := _object(context.get("subject", {}))
	var targets := _objects(context.get("targets", []))
	if targets.is_empty() and not subject.is_empty():
		targets.append(subject.duplicate(true))
	var raw_sources: Array = []
	var usable: Array = []
	var coverage: Dictionary = {}
	var seen: Dictionary = {}
	for raw: Variant in _array(context.get("sources", [])):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		var hex := str(row.get("hex", ""))
		var tokens := int(row.get("tokens", 0))
		var display_subject := str(row.get("subject", row.get("name", "")))
		if display_subject == "":
			display_subject = "来源"
		var covered := _covered_objects(row, targets)
		coverage[id] = covered
		var affordable := tokens >= cost and not covered.is_empty()
		raw_sources.append({"id": id, "hex": hex, "tokens": tokens, "subject": display_subject,
			"covered": covered, "affordable": affordable})
		if affordable:
			usable.append({"id": id, "hex": hex, "tokens": tokens, "subject": display_subject})
	var command_type := "fuel"
	var base_command: Dictionary = {}
	if context.get("command") is Dictionary:
		base_command = (context.get("command") as Dictionary).duplicate(true)
	else:
		base_command["type"] = str(context.get("commandType", "fuel"))
		var extra: Variant = context.get("commandExtra", {})
		if extra is Dictionary:
			for key: Variant in (extra as Dictionary):
				base_command[key] = (extra as Dictionary)[key]
	command_type = str(base_command.get("type", "fuel"))
	base_command.erase("type")
	base_command.erase("source")
	var payment_targets: Array = []
	for item: Dictionary in targets:
		var target_id := str(item.get("id", ""))
		if target_id != "" and not payment_targets.has(target_id):
			payment_targets.append(target_id)
	if payment_targets.is_empty():
		payment_targets.append(str(subject.get("id", "fuel-subject")))
	var payment := PaymentUI.create({
		"step": PaymentUI.STEP_PAY,
		"base": "",
		"aircraft": payment_targets,
		"capacity": 0,
		"cost": cost,
		"free": false,
		"sources": usable,
		"selected": "",
		"autoSelect": false,
		"commandType": command_type,
		"commandExtra": base_command,
		"commandMode": "custom",
	})
	return {
		"method": method,
		"rule": str(context.get("rule", "12.5c")),
		"cost": cost,
		"costUnit": cost_unit,
		"costLabel": "%d %s" % [cost, cost_unit],
		"subject": subject,
		"targets": targets,
		"rawSources": raw_sources,
		"coverage": coverage,
		"commandType": command_type,
		"command": base_command,
		"paid": bool(context.get("paid", false)),
		"confirmed": false,
		"closed": false,
		"notice": str(context.get("notice", "")),
		"payment": payment,
	}


static func method_of(state: Dictionary) -> String:
	return str(state.get("method", "single"))


static func cost_of(state: Dictionary) -> int:
	return int(state.get("cost", 0))


static func subject_of(state: Dictionary) -> Dictionary:
	return _dict(state.get("subject", {})).duplicate(true)


static func target_ids(state: Dictionary) -> Array:
	var out: Array = []
	for item: Dictionary in _objects(state.get("targets", [])):
		out.append(str(item.get("id", "")))
	return out


static func is_paid(state: Dictionary) -> bool:
	if bool(state.get("paid", false)):
		return true
	var payment := _dict(state.get("payment", {}))
	return bool(payment.get("confirmed", false))


static func is_closed(state: Dictionary) -> bool:
	return bool(state.get("closed", false))


static func is_active(state: Dictionary) -> bool:
	return not is_closed(state) and not is_paid(state)


static func selected_source(state: Dictionary) -> String:
	if not is_active(state):
		return ""
	return PaymentUI.selected_source(_dict(state.get("payment", {})))


static func selected_hex(state: Dictionary) -> String:
	if not is_active(state):
		return ""
	return PaymentUI.selected_hex(_dict(state.get("payment", {})))


## 来源清单（可付来源）：合并共享覆盖对象、付后余额与同格槽位标签。
static func sources_view(state: Dictionary) -> Array:
	var rows: Array = []
	var coverage := _dict(state.get("coverage", {}))
	var cost := int(state.get("cost", 0))
	for raw: Variant in PaymentUI.sources_view(_dict(state.get("payment", {}))):
		if not raw is Dictionary:
			continue
		var row: Dictionary = (raw as Dictionary).duplicate(true)
		var id := str(row.get("id", ""))
		var covered: Array = []
		if coverage.get(id) is Array:
			covered = (coverage[id] as Array).duplicate(true)
		row["covered"] = covered
		row["coverageCount"] = covered.size()
		row["coverageLabel"] = _coverage_label(covered)
		row["afterTokens"] = int(row.get("tokens", 0)) - cost
		rows.append(row)
	return rows


static func same_hex_groups(state: Dictionary) -> Array:
	return PaymentUI.same_hex_groups(_dict(state.get("payment", {})))


static func map_marks(state: Dictionary) -> Dictionary:
	if not is_active(state) or sources_view(state).is_empty():
		return {}
	return PaymentUI.map_marks(_dict(state.get("payment", {})))


static func highlight_hexes(state: Dictionary) -> Array:
	var marks := map_marks(state)
	var out: Array = []
	for raw_hex: Variant in marks:
		out.append(str(raw_hex))
	return out


## 来源清单点选：同格多站按 id 精确区分；改选只更新选择/覆盖与余额，不扣费。
static func select_source(state: Dictionary, source_id: String) -> Dictionary:
	var current := selected_source(state)
	if is_closed(state):
		return {"ok": false, "errorCode": "fuel:closed", "message": "当前加油已结束",
			"selected": current, "changed": false}
	if is_paid(state):
		return {"ok": false, "errorCode": "fuel:paid", "message": "该笔加油已支付，请勿重复提交",
			"selected": current, "changed": false}
	var id := str(source_id)
	var raw := _raw_by_id(state, id)
	if id == "" or raw.is_empty():
		return {"ok": false, "errorCode": "fuel:source", "message": "该来源不在候选清单内",
			"selected": current, "changed": false}
	var cost := int(state.get("cost", 0))
	if int(raw.get("tokens", 0)) < cost:
		return {"ok": false, "errorCode": "fuel:insufficient",
			"message": "来源余额不足，无法支付 %s" % str(state.get("costLabel", "")),
			"selected": current, "changed": false}
	var covered: Array = _array(raw.get("covered", []))
	if covered.is_empty():
		return {"ok": false, "errorCode": "fuel:coverage", "message": "该来源未覆盖需要加油的单位",
			"selected": current, "changed": false}
	var result: Dictionary = PaymentUI.select_source(_dict(state.get("payment", {})), id)
	if not bool(result.get("ok", false)):
		return {"ok": false, "errorCode": "fuel:source",
			"message": str(result.get("message", "该来源不在候选清单内")),
			"selected": current, "changed": false}
	state["notice"] = ""
	return {"ok": true, "selected": id, "changed": current != id, "charged": false,
		"coverage": covered.duplicate(true), "coverageCount": covered.size(),
		"tokens": int(raw.get("tokens", 0)), "afterTokens": int(raw.get("tokens", 0)) - cost,
		"message": ""}


## 地图点击：只有当前未付款的加油窗接管点击。无来源 / 无覆盖 / 余额不足也由本组件处理；
## 单站格直接切换来源；同格多站要求到清单显式选定；非候选格消费点击并给提示，不改选择。
static func click_hex(state: Dictionary, hex: String) -> Dictionary:
	if not is_active(state):
		return {"consumed": false, "action": "pass", "sourceId": "", "selected": "",
			"notice": "", "message": "", "changed": false}
	var target := str(hex)
	var rows := sources_view(state)
	var raw_all := _array(state.get("rawSources", []))
	var selected := selected_source(state)
	if raw_all.is_empty():
		var message := "无可达且足额的补给来源"
		state["notice"] = message
		return {"consumed": true, "action": "reject", "reason": "no-source", "hex": target,
			"sourceId": "", "selected": selected, "notice": message, "message": message,
			"changed": false}
	if rows.is_empty():
		var info := _blocked_info(state)
		var reason := str(info.get("reason", "no-source"))
		var message := str(info.get("message", "无可达且足额的补给来源"))
		state["notice"] = message
		return {"consumed": true, "action": "reject", "reason": reason, "hex": target,
			"sourceId": "", "selected": selected, "notice": message, "message": message,
			"changed": false}
	var raw_at := _raw_at(state, target)
	if raw_at.is_empty():
		var message := "该格不是合法补给来源，请选择高亮的补给站"
		state["notice"] = message
		return {"consumed": true, "action": "reject", "reason": "not-candidate", "hex": target,
			"sourceId": "", "selected": selected, "notice": message, "message": message,
			"changed": false}
	var usable_at: Array = []
	for raw: Variant in rows:
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == target:
			usable_at.append(raw)
	if usable_at.is_empty():
		var reason := "no-coverage"
		var message := "该格来源未覆盖需要加油的单位，或余额不足"
		var cost := int(state.get("cost", 0))
		var all_short := true
		for raw: Variant in raw_at:
			if int((raw as Dictionary).get("tokens", 0)) >= cost:
				all_short = false
				break
		if all_short:
			reason = "insufficient"
			message = "该格来源余额不足，无法支付 %s" % str(state.get("costLabel", ""))
		state["notice"] = message
		return {"consumed": true, "action": "reject", "reason": reason, "hex": target,
			"sourceId": "", "selected": selected, "notice": message, "message": message,
			"changed": false}
	var result: Dictionary = PaymentUI.click_hex(_dict(state.get("payment", {})), target)
	if not bool(result.get("consumed", false)):
		return result
	var action := str(result.get("action", ""))
	var notice := str(result.get("notice", result.get("message", "")))
	if action == "select":
		state["notice"] = ""
		notice = ""
	else:
		state["notice"] = notice
	result["selected"] = selected_source(state)
	result["notice"] = notice
	result["message"] = notice
	result["coverage"] = _selected_coverage(state)
	result["coverageCount"] = (result["coverage"] as Array).size()
	if action == "select":
		var picked := _raw_by_id(state, selected_source(state))
		result["afterTokens"] = int(picked.get("tokens", 0)) - int(state.get("cost", 0))
	return result


## 确认命令：同一状态只放行一次；已付款 / 无来源 / 未选来源都拒绝且不扣费。
static func confirm_command(state: Dictionary) -> Dictionary:
	if is_closed(state):
		return {"ok": false, "errorCode": "fuel:closed", "message": "当前加油已结束"}
	if is_paid(state):
		return {"ok": false, "errorCode": "fuel:paid", "message": "该笔加油已支付，请勿重复提交"}
	var info := _blocked_info(state)
	if str(info.get("reason", "")) != "":
		return {"ok": false, "errorCode": "fuel:" + str(info.get("reason", "")),
			"message": str(info.get("message", ""))}
	var picked := selected_source(state)
	var covered := _selected_coverage(state)
	var result: Dictionary = PaymentUI.confirm_command(_dict(state.get("payment", {})))
	if not bool(result.get("ok", false)):
		var code := str(result.get("errorCode", "payment:error")).trim_prefix("payment:")
		return {"ok": false, "errorCode": "fuel:" + code,
			"message": str(result.get("message", "当前无法确认加油"))}
	var source := str(result.get("source", picked))
	state["paid"] = true
	state["confirmed"] = true
	state["notice"] = ""
	return {"ok": true, "command": _dict(result.get("command", {})).duplicate(true),
		"source": source, "coverage": covered, "coverageCount": covered.size(),
		"cost": int(state.get("cost", 0)), "costLabel": str(state.get("costLabel", "")),
		"charged": true, "message": ""}


## 运行时派发被拒后回滚确认标记：保留来源与选择，允许修正后再次确认。
static func reopen(state: Dictionary) -> Dictionary:
	if bool(state.get("closed", false)):
		return state
	state["paid"] = false
	state["confirmed"] = false
	state["notice"] = ""
	var payment := _dict(state.get("payment", {}))
	if not payment.is_empty():
		PaymentUI.reopen(payment)
	return state


## 取消：退出加油、清选择、不扣费、不产出命令。
static func cancel(state: Dictionary) -> Dictionary:
	var was_paid := is_paid(state)
	state["closed"] = true
	state["confirmed"] = false
	state["notice"] = ""
	var payment := _dict(state.get("payment", {}))
	if not payment.is_empty():
		PaymentUI.cancel(payment)
	return {"ok": true, "cancelled": true, "charged": was_paid, "command": null}


static func set_notice(state: Dictionary, text: String) -> void:
	state["notice"] = str(text)


## 面板摘要：方式/费用/受注对象、来源行（含同格槽位与覆盖）、当前选中来源的覆盖与余额、
## 阻挡原因与按钮可用性；已付款后只剩已付款摘要。
static func summary(state: Dictionary) -> Dictionary:
	var rows := sources_view(state)
	var selected := selected_source(state)
	var selected_row: Dictionary = {}
	var coverage: Array = []
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if selected != "" and str(row.get("id", "")) == selected:
			selected_row = row
			coverage = _array(row.get("covered", [])).duplicate(true)
			break
	var info := _blocked_info(state)
	var paid := is_paid(state)
	var closed := is_closed(state)
	var active := is_active(state)
	var cost := int(state.get("cost", 0))
	var cost_unit := str(state.get("costUnit", "T"))
	var selected_tokens := int(selected_row.get("tokens", 0))
	var selected_hex_value := selected_hex(state)
	var selected_label := "" if paid else str(selected_row.get("label", ""))
	var method := method_of(state)
	return {
		"method": method,
		"methodLabel": method_label(method),
		"note": method_note(method),
		"rule": str(state.get("rule", "12.5c")),
		"subject": _dict(state.get("subject", {})).duplicate(true),
		"targets": _objects(state.get("targets", [])),
		"cost": cost,
		"costUnit": cost_unit,
		"costLabel": "%d %s" % [cost, cost_unit],
		"sources": rows,
		"sameHexGroups": same_hex_groups(state),
		"selected": "" if paid or closed else selected,
		"selectedRow": {} if paid or closed else selected_row.duplicate(true),
		"selectedHex": selected_hex_value,
		"selectedLabel": selected_label,
		"selectedTokens": 0 if paid else selected_tokens,
		"afterTokens": 0 if paid or selected_row.is_empty() else selected_tokens - cost,
		"coverage": [] if paid else coverage,
		"coverageCount": 0 if paid else coverage.size(),
		"coverageLabel": "" if paid else _coverage_label(coverage),
		"blocked": str(info.get("reason", "")),
		"blockedMessage": str(info.get("message", "")),
		"notice": str(state.get("notice", "")),
		"paid": paid,
		"confirmed": bool(state.get("confirmed", false)),
		"closed": closed,
		"canConfirm": active and not paid and str(info.get("reason", "")) == "" and selected != "",
		"canCancel": not closed and not paid,
		"paymentActive": active,
		"sourceCount": _array(state.get("rawSources", [])).size(),
		"usableCount": rows.size(),
	}


static func _blocked_info(state: Dictionary) -> Dictionary:
	if is_closed(state):
		return {"reason": "closed", "message": "当前加油已结束"}
	if is_paid(state):
		return {"reason": "", "message": ""}
	var raw_all := _array(state.get("rawSources", []))
	if raw_all.is_empty():
		return {"reason": "no-source", "message": "无可达且足额的补给来源"}
	var rows := sources_view(state)
	if rows.is_empty():
		var cost := int(state.get("cost", 0))
		var any_affordable := false
		for raw: Variant in raw_all:
			if raw is Dictionary and int((raw as Dictionary).get("tokens", 0)) >= cost:
				any_affordable = true
				break
		if not any_affordable:
			return {"reason": "insufficient",
				"message": "来源余额不足，无法支付 %s" % str(state.get("costLabel", ""))}
		return {"reason": "no-coverage", "message": "没有能覆盖受供单位的补给来源"}
	if selected_source(state) == "":
		return {"reason": "no-selection", "message": "请点地图高亮的补给站或来源清单选定一项"}
	return {"reason": "", "message": ""}


static func _selected_coverage(state: Dictionary) -> Array:
	var selected := selected_source(state)
	if selected == "":
		return []
	var coverage := _dict(state.get("coverage", {}))
	if coverage.get(selected) is Array:
		return (coverage[selected] as Array).duplicate(true)
	return []


static func _raw_by_id(state: Dictionary, source_id: String) -> Dictionary:
	if source_id == "":
		return {}
	for raw: Variant in _array(state.get("rawSources", [])):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == source_id:
			return raw as Dictionary
	return {}


static func _raw_at(state: Dictionary, hex: String) -> Array:
	var out: Array = []
	for raw: Variant in _array(state.get("rawSources", [])):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex:
			out.append(raw)
	return out


static func _covered_objects(row: Dictionary, targets: Array) -> Array:
	var raw: Variant = row.get("covered", null)
	if raw == null:
		return targets.duplicate(true)
	return _objects(raw)


static func _objects(value: Variant) -> Array:
	var out: Array = []
	if not value is Array:
		return out
	for raw: Variant in (value as Array):
		var item := _object(raw)
		if not item.is_empty() and str(item.get("id", "")) != "":
			out.append(item)
	return out


static func _object(value: Variant) -> Dictionary:
	if value is Dictionary:
		var row: Dictionary = value
		var id := str(row.get("id", row.get("unitId", "")))
		if id == "":
			return {}
		return {"id": id, "name": str(row.get("name", row.get("unitName", id))),
			"hex": str(row.get("hex", row.get("unitHex", "")))}
	if value is String and str(value) != "":
		return {"id": str(value), "name": str(value), "hex": ""}
	return {}


static func _coverage_label(covered: Array) -> String:
	var names: Array = []
	for raw: Variant in covered:
		if raw is Dictionary:
			var item: Dictionary = raw
			names.append(str(item.get("name", item.get("id", ""))))
	return "、".join(PackedStringArray(names))


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []
