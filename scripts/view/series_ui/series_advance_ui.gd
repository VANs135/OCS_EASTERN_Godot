extends RefCounted

## 战后推进共享交互模型：预选名单、地图/底栏点击、逐枚增减、确认与不推进。
## 只读可推进名单与单位投影，输出选择态和命令形状；不写权威状态、不执行推进。
## 选择与提交分离：预选只改本地 state，不消耗修订/骰序；提交由宿主的会话执行。


static func pending_key(pending: Dictionary, forced := false) -> String:
	var eligible: Array = pending.get("advance", []) if pending.get("advance", []) is Array else []
	var ids: Array = []
	for raw: Variant in eligible:
		ids.append(str(raw))
	ids.sort()
	return "%s|%s|%s" % [str(pending.get("hex", "")), ",".join(ids), "1" if forced else "0"]


## 建立本地预选态：初始不预选；点防御格时才全选。
static func create(pending: Dictionary, forced := false) -> Dictionary:
	var eligible: Array = []
	for raw: Variant in (pending.get("advance", []) if pending.get("advance", []) is Array else []):
		var id := str(raw)
		if id != "" and not eligible.has(id):
			eligible.append(id)
	return {"key": pending_key(pending, forced), "hex": str(pending.get("hex", "")),
		"eligible": eligible, "selected": [], "forced": forced, "closed": false}


static func is_closed(state: Dictionary) -> bool:
	return bool(state.get("closed", false))


static func close(state: Dictionary) -> Dictionary:
	state["closed"] = true
	return state


static func selected_ids(state: Dictionary) -> Array:
	var selected: Array = state.get("selected", []) if state.get("selected", []) is Array else []
	return selected.duplicate()


static func eligible_ids(state: Dictionary) -> Array:
	var eligible: Array = state.get("eligible", []) if state.get("eligible", []) is Array else []
	return eligible.duplicate()


static func can_confirm(state: Dictionary) -> bool:
	if is_closed(state):
		return false
	var selected: Array = state.get("selected", [])
	return not selected.is_empty() and selected.all(func(id: Variant) -> bool:
		return (state.get("eligible", []) as Array).has(str(id)))


static func can_decline(state: Dictionary) -> bool:
	return not is_closed(state) and not bool(state.get("forced", false))


## 点防御格：把当前全部可推进者一次全选；取消其中一枚后再点格恢复全选。
static func select_all(state: Dictionary) -> Dictionary:
	if is_closed(state):
		return {"handled": true, "action": "closed", "reason": "advance-closed", "selected": []}
	var eligible: Array = eligible_ids(state)
	state["selected"] = eligible.duplicate()
	return {"handled": true, "action": "select-all", "selected": eligible.duplicate(),
		"count": eligible.size()}


## 点攻击算子逐枚切换；不可推进单位不进入预选并返回拒绝原因。
static func toggle_unit(state: Dictionary, unit_id: String) -> Dictionary:
	if is_closed(state):
		return {"handled": true, "action": "closed", "reason": "advance-closed",
			"selected": selected_ids(state)}
	var id := str(unit_id)
	var eligible: Array = state.get("eligible", [])
	if id == "" or not eligible.has(id):
		return {"handled": false, "action": "ignored", "reason": "not-eligible",
			"message": "该单位不可战后推进", "selected": selected_ids(state)}
	var selected: Array = state.get("selected", [])
	if selected.has(id):
		selected.erase(id)
		return {"handled": true, "action": "deselect", "unitId": id, "selected": selected.duplicate()}
	selected.append(id)
	return {"handled": true, "action": "select", "unitId": id, "selected": selected.duplicate()}


## 地图点击：防御格全选；攻击方所在格按其格内可推进者逐枚切换；其他格不抢普通选格。
## defenders_present 为真时（守方尚在目标格）不产生推进高亮，也不改选择。
static func click_hex(state: Dictionary, hex: String, units_at_hex: Array,
		defenders_present := false) -> Dictionary:
	if is_closed(state):
		return {"handled": true, "action": "closed", "reason": "advance-closed",
			"selected": selected_ids(state), "highlight": false}
	if defenders_present:
		return {"handled": true, "action": "blocked", "reason": "defenders-present",
			"message": "", "selected": selected_ids(state), "highlight": false}
	if hex == str(state.get("hex", "")):
		var all := select_all(state)
		all["highlight"] = true
		return all
	var eligible: Array = state.get("eligible", [])
	var hits: Array = []
	for raw: Variant in units_at_hex:
		var unit: Dictionary = raw if raw is Dictionary else {}
		var id := str(unit.get("id", ""))
		if id != "" and eligible.has(id) and not hits.has(id):
			hits.append(id)
	if hits.is_empty():
		var has_any := not units_at_hex.is_empty()
		return {"handled": has_any, "action": "ignored",
			"reason": "not-eligible" if has_any else "empty",
			"message": "该格单位不可战后推进" if has_any else "",
			"selected": selected_ids(state), "highlight": true}
	var selected: Array = state.get("selected", [])
	var changed: Array = []
	for id: String in hits:
		if selected.has(id):
			selected.erase(id)
			changed.append(id)
		else:
			selected.append(id)
			changed.append(id)
	return {"handled": true, "action": "toggle-hex", "unitIds": changed,
		"selected": selected.duplicate(), "highlight": true}


## 确认推进：只提交当前选中者；空选择拒绝；已关闭的旧战斗拒绝重开。
static func confirm_command(state: Dictionary) -> Dictionary:
	if is_closed(state):
		return {"ok": false, "errorCode": "advance-closed", "message": "本场推进已结束"}
	if not can_confirm(state):
		return {"ok": false, "errorCode": "advance-empty", "message": "请先选择要推进的单位"}
	return {"ok": true, "command": {"type": "combat-advance",
		"units": selected_ids(state)}, "selected": selected_ids(state)}


## 不推进：允许放弃时发空名单结束；强制推进时拒绝。
static func decline_command(state: Dictionary) -> Dictionary:
	if is_closed(state):
		return {"ok": false, "errorCode": "advance-closed", "message": "本场推进已结束"}
	if bool(state.get("forced", false)):
		return {"ok": false, "errorCode": "advance-required", "message": "当前战斗结果必须推进"}
	return {"ok": true, "command": {"type": "combat-advance", "units": []}}


## 选中环：只返回仍在可推进名单内的选中者；旧战斗关闭或守方尚在时返回空。
static func ring_ids(state: Dictionary, defenders_present := false) -> Array:
	if is_closed(state) or defenders_present:
		return []
	var eligible: Array = state.get("eligible", [])
	var out: Array = []
	for raw: Variant in (state.get("selected", []) if state.get("selected", []) is Array else []):
		var id := str(raw)
		if eligible.has(id) and not out.has(id):
			out.append(id)
	return out


## 面板摘要：已选/可推进、强制标志、两个按钮可用性与提示。
static func summary(state: Dictionary) -> Dictionary:
	var selected: Array = state.get("selected", [])
	var eligible: Array = state.get("eligible", [])
	return {"selectedCount": selected.size(), "eligibleCount": eligible.size(),
		"forced": bool(state.get("forced", false)), "closed": is_closed(state),
		"canConfirm": can_confirm(state), "canDecline": can_decline(state),
		"selected": selected.duplicate(),
		"hint": "成功突袭必须推进" if bool(state.get("forced", false)) else "点防御格全选，点算子逐枚改选"}


## 面板行：逐枚显示可推进单位与当前勾选态，供底栏/面板共用同一份选择。
static func panel_rows(state: Dictionary, units_by_id: Dictionary) -> Array:
	var selected: Array = state.get("selected", [])
	var rows: Array = []
	for raw: Variant in (state.get("eligible", []) if state.get("eligible", []) is Array else []):
		var id := str(raw)
		var unit: Dictionary = units_by_id.get(id, {}) if units_by_id.get(id, {}) is Dictionary else {}
		rows.append({"id": id, "label": str(unit.get("name", id)),
			"hex": str(unit.get("hex", "")), "selected": selected.has(id)})
	return rows
