extends RefCounted

## 通规 §12 补给阶段共享交互模型（恢复、断补处置、损耗分配与只读账本）。
## 输入运行时投影：是否断补、可支付来源与费用、损耗待办与账本均已由运行时判定；
## 本文件只保存本地选择态、输出摘要与命令形状，不引用作品或会话、不写权威状态。
## 选择与提交分离：改目标 / 改来源 / 改处置方式 / 选损草稿都不扣费、不掷骰、不消耗修订。

const MODE_OVERVIEW := "overview"
const MODE_DISPOSE := "dispose"
const MODE_ATTRITION := "attrition"
const STEP_LABELS := ["恢复", "补给检定", "损耗", "完成"]


## 建立补给阶段交互态。projection 缺省字段按空处理；能力缺省时只有补给缓存显式关闭。
static func create(projection: Dictionary = {}) -> Dictionary:
	var state := {
		"projection": _clean_projection(projection),
		"mode": MODE_OVERVIEW,
		"selected_hex": "",
		"selected_unit": "",
		"selected_units": [],
		"disposition": "feed",
		"payment_source": "",
		"attrition_key": "",
		"attrition_alloc": {},
		"feedback": "",
		"ledger_open": false,
	}
	sync(state, projection, true)
	return state


## 用最新运行时投影刷新状态：
## - 出现待分配损耗 ⇒ 进入损耗步骤；未分配草稿仅在待办键变化时清空。
## - 当前待处置堆叠已处理 ⇒ 自动移到下一项（无下一项则回总览）；
## - 仍待处置时保留合法改选（来源 / 子集 / 处置方式）；失效选择按规则回退，不扣费。
static func sync(state: Dictionary, projection: Dictionary, auto_advance := true) -> Dictionary:
	var fresh := _clean_projection(projection)
	var old_mode := str(state.get("mode", MODE_OVERVIEW))
	var old_hex := str(state.get("selected_hex", ""))
	var old_key := str(state.get("attrition_key", ""))
	state["projection"] = fresh
	var pending := _pending(fresh)
	var key := _pending_key(pending)
	var advanced := false
	var finished := false
	var moved_to := ""
	if not pending.is_empty():
		if old_key != key:
			state["attrition_alloc"] = {}
		state["attrition_key"] = key
		state["mode"] = MODE_ATTRITION
		state["selected_hex"] = str(pending.get("hex", ""))
		state["selected_unit"] = ""
		state["selected_units"] = []
		state["disposition"] = "accept"
		state["payment_source"] = ""
		_normalize_alloc(state, pending)
		moved_to = str(state.get("selected_hex", ""))
		advanced = old_key != key or old_mode != MODE_ATTRITION
		return {"ok": true, "mode": MODE_ATTRITION, "selectedHex": moved_to,
			"changed": old_mode != MODE_ATTRITION or old_key != key, "advanced": advanced,
			"finished": false, "next": moved_to, "pendingCount": _pending_rows(fresh).size()}
	if old_mode == MODE_ATTRITION or old_key != "":
		state["attrition_key"] = ""
		state["attrition_alloc"] = {}
		state["mode"] = MODE_OVERVIEW
		state["disposition"] = "feed"
		_clear_row_selection(state)
		old_mode = MODE_OVERVIEW
		old_hex = ""
		advanced = true
		finished = true
		if auto_advance:
			var next_after_attrition := _next_pending_hex(fresh, old_hex)
			if next_after_attrition != "":
				_open_row(state, next_after_attrition)
				moved_to = next_after_attrition
	if old_mode == MODE_DISPOSE:
		var row := _row_at(fresh, old_hex)
		if row.is_empty() or not _row_pending(row):
			advanced = true
			finished = true
			if auto_advance:
				var next_hex := _next_pending_hex(fresh, old_hex)
				if next_hex != "":
					_open_row(state, next_hex)
					moved_to = next_hex
				else:
					state["mode"] = MODE_OVERVIEW
					_clear_row_selection(state)
			else:
				state["mode"] = MODE_OVERVIEW
				_clear_row_selection(state)
		else:
			_refresh_dispose(state, row)
	elif str(state.get("mode", "")) == MODE_ATTRITION:
		state["mode"] = MODE_OVERVIEW
		state["attrition_key"] = ""
		state["attrition_alloc"] = {}
		_clear_row_selection(state)
	elif str(state.get("mode", "")) == MODE_OVERVIEW:
		var focus := str(state.get("selected_hex", ""))
		if focus != "" and not _hex_known(fresh, focus):
			state["selected_hex"] = ""
			state["selected_unit"] = ""
	return {"ok": true, "mode": str(state.get("mode", MODE_OVERVIEW)),
		"selectedHex": str(state.get("selected_hex", "")), "changed": old_hex != str(state.get("selected_hex", "")),
		"advanced": advanced, "finished": finished, "next": moved_to,
		"pendingCount": _pending_rows(fresh).size()}


static func mode_of(state: Dictionary) -> String:
	return str(state.get("mode", MODE_OVERVIEW))


static func selected_hex(state: Dictionary) -> String:
	return str(state.get("selected_hex", ""))


static func selected_unit(state: Dictionary) -> String:
	return str(state.get("selected_unit", ""))


static func is_ledger_open(state: Dictionary) -> bool:
	return bool(state.get("ledger_open", false))


static func set_feedback(state: Dictionary, text: String) -> void:
	state["feedback"] = str(text)


static func selected_source(state: Dictionary) -> String:
	return str(state.get("payment_source", ""))


static func selected_units(state: Dictionary) -> Array:
	var out: Array = []
	for raw: Variant in _array(state.get("selected_units", [])):
		out.append(str(raw))
	return out


## 从待处置项定位地图：待处置堆叠直接进入断补处置；已补给 / 已处理项只聚焦地图并保留总览。
static func select_entry(state: Dictionary, hex: String) -> Dictionary:
	var target := str(hex)
	var proj: Dictionary = _projection(state)
	if not _pending(proj).is_empty():
		var pending_hex := str((_pending(proj) as Dictionary).get("hex", ""))
		return {"ok": false, "errorCode": "supply:attrition-pending",
			"message": "先完成当前损耗分配（12.8b）", "hex": pending_hex, "mode": MODE_ATTRITION}
	var row := _row_at(proj, target)
	if not row.is_empty() and _row_pending(row):
		_open_row(state, target)
		state["feedback"] = ""
		return {"ok": true, "hex": target, "mode": MODE_DISPOSE, "opened": true,
			"kind": str(row.get("kind", "")), "message": ""}
	if not _hex_known(proj, target):
		return {"ok": false, "errorCode": "supply:no-entry", "message": "该格没有补给待办项",
			"hex": "", "mode": mode_of(state)}
	state["mode"] = MODE_OVERVIEW
	state["selected_hex"] = target
	var first := _first_assessment_at(proj, target)
	state["selected_unit"] = str(first.get("unitId", "")) if not first.is_empty() else ""
	state["selected_units"] = []
	state["payment_source"] = ""
	state["disposition"] = "feed"
	state["feedback"] = ""
	return {"ok": true, "hex": target, "mode": MODE_OVERVIEW, "opened": false,
		"kind": "focus", "unitId": str(state.get("selected_unit", "")), "message": ""}


## 点单位行同样先定位地图；在其格有待处置堆叠时直接打开该堆叠。
static func select_unit(state: Dictionary, unit_id: String) -> Dictionary:
	var id := str(unit_id)
	var proj: Dictionary = _projection(state)
	var assess := _assessment_by_id(proj, id)
	if assess.is_empty():
		return {"ok": false, "errorCode": "supply:no-unit", "message": "该单位不在本阶段判定名单内",
			"hex": "", "mode": mode_of(state)}
	var result := select_entry(state, str(assess.get("hex", "")))
	if bool(result.get("ok", false)) and str(result.get("mode", "")) == MODE_OVERVIEW:
		state["selected_unit"] = id
		result["unitId"] = id
	return result


## 返回总览 / 取消当前处置：清本地选择与草稿，不产生命令、不扣费、不掷骰。
static func back(state: Dictionary) -> Dictionary:
	var proj: Dictionary = _projection(state)
	if not _pending(proj).is_empty():
		return {"ok": false, "errorCode": "supply:attrition-pending",
			"message": "损耗尚未分配完，不能退出当前损耗步骤", "charged": false}
	state["mode"] = MODE_OVERVIEW
	state["disposition"] = "feed"
	_clear_row_selection(state)
	state["feedback"] = ""
	return {"ok": true, "mode": MODE_OVERVIEW, "charged": false, "command": null, "message": ""}


static func cancel(state: Dictionary) -> Dictionary:
	return back(state)


## 切换断补处置方式（吃图上补给 / 接受断补）：只改本地选择，不扣费。
static func set_disposition(state: Dictionary, disposition: String) -> Dictionary:
	if mode_of(state) != MODE_DISPOSE:
		return {"ok": false, "errorCode": "supply:no-entry", "message": "请先选择一处断补堆叠",
			"delivery": str(state.get("disposition", "")), "charged": false}
	var want := str(disposition)
	if want not in ["feed", "accept"]:
		return {"ok": false, "errorCode": "supply:disposition", "message": "未知断补处置方式",
			"disposition": str(state.get("disposition", "")), "charged": false}
	var row := _selected_row(state)
	if row.is_empty():
		return {"ok": false, "errorCode": "supply:stale", "message": "该待处置项已处理",
			"disposition": str(state.get("disposition", "")), "charged": false}
	if want == "feed" and not _row_payable(row):
		return {"ok": false, "errorCode": "supply:unpayable",
			"message": "该堆没有可支付来源，只能接受断补（12.6d / 12.8）",
			"disposition": str(state.get("disposition", "")), "charged": false}
	if want == "accept" and row.has("canAccept") and not bool(row.get("canAccept", true)):
		return {"ok": false, "errorCode": "supply:mode", "message": "运行时投影不允许该堆接受断补",
			"disposition": str(state.get("disposition", "")), "charged": false}
	var previous := str(state.get("disposition", "feed"))
	state["disposition"] = want
	if want == "accept":
		state["payment_source"] = ""
		state["selected_units"] = []
	else:
		_refresh_dispose(state, row)
	state["feedback"] = ""
	return {"ok": true, "disposition": want, "changed": previous != want, "charged": false,
		"cost": 0, "message": ""}


## 当前处置的来源清单：带同格槽位区分、费用与选中态；接受断补或无来源时为空。
static func sources(state: Dictionary) -> Array:
	if mode_of(state) != MODE_DISPOSE or str(state.get("disposition", "")) != "feed":
		return []
	var row := _selected_row(state)
	if row.is_empty() or not _row_payable(row):
		return []
	var selected := str(state.get("payment_source", ""))
	var out: Array = []
	for raw: Variant in _sources_for_row(row):
		var source: Dictionary = (raw as Dictionary).duplicate(true)
		source["selected"] = selected != "" and str(source.get("id", "")) == selected
		out.append(source)
	return out


## 来源清单点选（同格多站按 id 逐条区分）；只改本地付款来源，不扣费。
static func select_source(state: Dictionary, source_id: String) -> Dictionary:
	var current := str(state.get("payment_source", ""))
	if mode_of(state) != MODE_DISPOSE:
		return {"ok": false, "errorCode": "supply:no-entry", "message": "请先选择一处断补堆叠",
			"selected": current, "charged": false}
	if str(state.get("disposition", "")) != "feed":
		return {"ok": false, "errorCode": "supply:mode", "message": "当前选择接受断补，未选付款来源",
			"selected": current, "charged": false}
	var row := _selected_row(state)
	if row.is_empty() or not _row_pending(row):
		return {"ok": false, "errorCode": "supply:stale", "message": "该待处置项已处理",
			"selected": current, "charged": false}
	var id := str(source_id)
	var found: Dictionary = {}
	for raw: Variant in _sources_for_row(row):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == id:
			found = raw
			break
	if id == "" or found.is_empty():
		return {"ok": false, "errorCode": "supply:source", "message": "该来源不在本堆候选清单内",
			"selected": current, "charged": false}
	if not bool(found.get("affordable", false)):
		return {"ok": false, "errorCode": "supply:insufficient", "message": "该来源余额不足，无法支付本批",
			"selected": current, "charged": false}
	state["payment_source"] = id
	state["feedback"] = ""
	return {"ok": true, "selected": id, "changed": current != id, "charged": false,
		"cost": int(found.get("cost", 0)), "tokens": int(found.get("tokens", 0)),
		"after": int(found.get("tokens", 0)) - int(found.get("cost", 0)), "message": ""}


## 地图点击：处置中只服务付款来源选择；接受断补 / 损耗步骤消费点击但不改现状；
## 总览时点待处置格直接定位并打开处置，点已补给 / 已处理项只做地图定位。
static func click_hex(state: Dictionary, hex: String) -> Dictionary:
	var proj: Dictionary = _projection(state)
	if not _pending(proj).is_empty():
		return {"consumed": true, "action": "blocked", "reason": "attrition-pending",
			"notice": "先完成当前损耗分配（12.8b）", "changed": false}
	var target := str(hex)
	if mode_of(state) == MODE_OVERVIEW:
		var row := _row_at(proj, target)
		if not row.is_empty() and _row_pending(row):
			select_entry(state, target)
			return {"consumed": true, "action": "open-dispose", "hex": target, "changed": true,
				"notice": "", "message": "", "mode": MODE_DISPOSE}
		if _hex_known(proj, target):
			select_entry(state, target)
			return {"consumed": true, "action": "locate", "hex": target, "changed": true,
				"notice": "", "message": "", "mode": MODE_OVERVIEW}
		return {"consumed": false, "action": "pass", "hex": target, "changed": false,
			"notice": "", "message": ""}
	if mode_of(state) != MODE_DISPOSE:
		return {"consumed": true, "action": "blocked", "reason": "mode", "notice": "", "changed": false}
	var selected := _selected_row(state)
	if selected.is_empty() or not _row_pending(selected):
		return {"consumed": true, "action": "blocked", "reason": "stale",
			"notice": "该待处置项已处理，请重新选择", "changed": false}
	if str(state.get("disposition", "")) != "feed" or not _row_payable(selected):
		return {"consumed": true, "action": "ignore", "reason": "accept-mode",
			"notice": "当前选择接受断补；确认后按 12.8 掷损耗", "changed": false}
	var at: Array = []
	for raw: Variant in _sources_for_row(selected):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == target:
			at.append(raw)
	if at.is_empty():
		var missing := "该格不是本堆的合法来源，请选择高亮的补给站"
		return {"consumed": true, "action": "reject", "reason": "not-candidate", "hex": target,
			"sourceId": "", "notice": missing, "message": missing, "changed": false}
	var affordable: Array = []
	for raw: Variant in at:
		if raw is Dictionary and bool((raw as Dictionary).get("affordable", false)):
			affordable.append(raw)
	if affordable.is_empty():
		var short := "该格来源余额不足，无法支付本批"
		return {"consumed": true, "action": "reject", "reason": "insufficient", "hex": target,
			"sourceId": "", "notice": short, "message": short, "changed": false}
	if at.size() > 1:
		var ids: Array = []
		for raw: Variant in affordable:
			ids.append(str((raw as Dictionary).get("id", "")))
		var note := "该格有 %d 个来源，请在来源清单中选定一项" % at.size()
		return {"consumed": true, "action": "choose", "reason": "multiple", "hex": target,
			"ids": ids, "sourceId": "", "selected": str(state.get("payment_source", "")),
			"notice": note, "message": note, "changed": false}
	var picked_id := str((affordable[0] as Dictionary).get("id", ""))
	var picked := select_source(state, picked_id)
	return {"consumed": true, "action": "select", "hex": target, "sourceId": picked_id,
		"selected": str(state.get("payment_source", "")), "notice": "", "message": "",
		"changed": bool(picked.get("changed", false))}


## 勾选部分单位走逐单位吃地图（12.6c）；空选 / 全选表示整堆付款。
static func toggle_unit(state: Dictionary, unit_id: String) -> Dictionary:
	var id := str(unit_id)
	var current := selected_units(state)
	if mode_of(state) != MODE_DISPOSE:
		return {"ok": false, "errorCode": "supply:no-entry", "message": "请先选择一处断补堆叠",
			"units": current}
	if str(state.get("disposition", "")) != "feed":
		return {"ok": false, "errorCode": "supply:mode", "message": "接受断补时不能选供养单位",
			"units": current}
	var row := _selected_row(state)
	if row.is_empty() or not _row_payable(row):
		return {"ok": false, "errorCode": "supply:unpayable", "message": "该堆不可支付",
			"units": current}
	var allowed := _unit_ids(row)
	if id == "" or not allowed.has(id):
		return {"ok": false, "errorCode": "supply:unit", "message": "该单位不在本堆待供养名单内",
			"units": current}
	if current.has(id):
		current.erase(id)
	else:
		current.append(id)
	state["selected_units"] = current
	state["feedback"] = ""
	return {"ok": true, "changed": true, "selected": current.duplicate(), "units": current.duplicate()}


## 确认命令：处置中可按「吃图上补给（整堆 / 选中子集）」或「接受断补掷损耗」；
## 损耗步骤中须先分配完步数。命令只返回形状，真正落盘由宿主会话派发。
static func confirm_command(state: Dictionary) -> Dictionary:
	if mode_of(state) == MODE_ATTRITION:
		return attrition_command(state)
	if mode_of(state) != MODE_DISPOSE:
		return {"ok": false, "errorCode": "supply:no-entry",
			"message": "请先从待处置项选择一处断补堆叠或单位"}
	var proj: Dictionary = _projection(state)
	var row := _selected_row(state)
	if row.is_empty() or not _row_pending(row):
		return {"ok": false, "errorCode": "supply:stale", "message": "该待处置项已处理，请重新选择"}
	var hex := str(row.get("hex", ""))
	if not _row_payable(row) or str(state.get("disposition", "")) == "accept":
		return {"ok": true, "action": "roll", "kind": "attrition", "hex": hex,
			"command": {"type": "supply-choose", "hex": hex, "source": ""},
			"cost": 0, "source": "", "charged": false, "message": ""}
	var source_id := str(state.get("payment_source", ""))
	var source: Dictionary = {}
	for raw: Variant in _sources_for_row(row):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == source_id:
			source = raw
			break
	if source_id == "" or source.is_empty():
		return {"ok": false, "errorCode": "supply:no-source",
			"message": "请先选择地图高亮的补给来源或来源清单中的一项"}
	if not bool(source.get("affordable", false)):
		return {"ok": false, "errorCode": "supply:insufficient",
			"message": "该来源余额不足，无法支付本批"}
	var chosen := selected_units(state)
	var full := _unit_ids(row)
	var only_chosen := not chosen.is_empty() and chosen.size() < full.size()
	var cost := int(source.get("cost", int(row.get("cost", 0))))
	if only_chosen:
		return {"ok": true, "action": "eat", "kind": "payable", "hex": hex, "source": source_id,
			"command": {"type": "supply-eat", "unitIds": chosen.duplicate(), "source": source_id},
			"selectedUnits": chosen.duplicate(), "cost": cost, "costKnown": false,
			"charged": false, "message": ""}
	return {"ok": true, "action": "feed", "kind": "payable", "hex": hex, "source": source_id,
		"command": {"type": "supply-choose", "hex": hex, "source": source_id},
		"selectedUnits": full.duplicate(), "cost": cost, "costKnown": true,
		"charged": false, "message": ""}


static func attrition_command(state: Dictionary) -> Dictionary:
	var info := attrition_summary(state)
	if not bool(info.get("active", false)):
		return {"ok": false, "errorCode": "supply:no-attrition", "message": "当前没有待分配的断补损耗"}
	if not bool(info.get("canConfirm", false)):
		var remaining := int(info.get("remaining", 0))
		var msg := "损耗尚未分配完：还差 %d 步" % remaining if remaining > 0 \
			else "损耗分配数或单位上限不符，请检查"
		return {"ok": false, "errorCode": "supply:attrition-incomplete", "message": msg,
			"allocated": int(info.get("allocated", 0)), "losses": int(info.get("losses", 0)),
			"remaining": remaining}
	var losses: Dictionary = {}
	var alloc := _dict(state.get("attrition_alloc", {}))
	for raw: Variant in info.get("rows", []):
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		var amount := int(alloc.get(id, 0))
		if amount > 0:
			losses[id] = amount
	return {"ok": true, "action": "assign", "command": {"type": "supply-assign-losses", "losses": losses},
		"losses": losses.duplicate(true), "allocated": int(info.get("allocated", 0)),
		"required": int(info.get("losses", 0)), "charged": false, "message": ""}


static func recovery_pending(state: Dictionary) -> bool:
	var proj: Dictionary = _projection(state)
	if not _capability(proj, "recovery"):
		return false
	if bool(proj.get("recoveryDone", true)):
		return false
	return not _array(proj.get("recoveryDuties", [])).is_empty()


static func recovery_command(state: Dictionary) -> Dictionary:
	if not recovery_pending(state):
		return {"ok": false, "errorCode": "supply:recovery-none", "message": "本阶段无需或已结算部队储备恢复"}
	return {"ok": true, "command": {"type": "supply-recover"}, "charged": false, "message": ""}


## 专规能力：无补给缓存能力的作品不返回任何缓存选项（也不显示该节）。
static func forage_options(state: Dictionary) -> Array:
	var proj: Dictionary = _projection(state)
	if not _capability(proj, "supplyCache"):
		return []
	var out: Array = []
	for raw: Variant in _array(proj.get("forageOptions", [])):
		if not raw is Dictionary:
			continue
		var option: Dictionary = raw
		var id := str(option.get("hqId", option.get("id", "")))
		if id == "":
			continue
		out.append({"id": id, "hqId": id, "name": str(option.get("name", id)),
			"hex": str(option.get("hex", "")), "unitIds": _array(option.get("unitIds", [])).duplicate()})
	return out


static func forage_command(state: Dictionary, hq_id: String) -> Dictionary:
	if not _capability(_projection(state), "supplyCache"):
		return {"ok": false, "errorCode": "supply:forage-unavailable", "message": "本作没有补给缓存规则"}
	var id := str(hq_id)
	for raw: Variant in forage_options(state):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == id:
			return {"ok": true, "command": {"type": "supply-forage", "unitId": id},
				"charged": false, "message": ""}
	return {"ok": false, "errorCode": "supply:forage-option", "message": "该指挥部当前不能使用补给缓存"}


static func attrition_summary(state: Dictionary) -> Dictionary:
	var proj: Dictionary = _projection(state)
	var pending := _pending(proj)
	if pending.is_empty():
		return {"active": false, "hex": "", "dice": [], "diceText": "", "losses": 0,
			"allocated": 0, "remaining": 0, "rows": [], "canConfirm": false, "canClear": false,
			"blocked": "", "message": "", "complete": false}
	var unit_rows := _pending_unit_rows(proj, pending)
	var losses := maxi(0, int(pending.get("losses", 0)))
	var alloc := _dict(state.get("attrition_alloc", {}))
	var rows: Array = []
	var allocated := 0
	var within_caps := true
	var known: Dictionary = {}
	for raw: Variant in unit_rows:
		var unit: Dictionary = raw
		var id := str(unit.get("id", ""))
		known[id] = true
		var steps := maxi(0, int(unit.get("steps", 0)))
		var raw_amount := int(alloc.get(id, 0))
		var amount := clampi(raw_amount, 0, steps)
		if raw_amount < 0 or raw_amount > steps:
			within_caps = false
		allocated += amount
		rows.append({"id": id, "name": str(unit.get("name", id)), "hex": str(unit.get("hex", "")),
			"steps": steps, "alloc": amount, "selected": amount > 0,
			"max": steps})
	for raw_id: Variant in alloc:
		if not known.has(str(raw_id)) and int(alloc[raw_id]) != 0:
			within_caps = false
	var complete := within_caps and allocated == losses
	var remaining := maxi(0, losses - allocated)
	var message := ""
	if not complete:
		if not within_caps:
			message = "损耗分配数或单位上限不符，请检查"
		elif remaining > 0:
			message = "还差 %d 步未分配" % remaining
		else:
			message = "分配步数超过须分配数"
	return {"active": true, "hex": str(pending.get("hex", "")),
		"dice": _array(pending.get("dice", [])).duplicate(),
		"diceText": _dice_text(pending.get("dice", [])),
		"losses": losses, "allocated": allocated, "remaining": remaining,
		"rows": rows, "canConfirm": complete, "canClear": allocated > 0,
		"blocked": "" if complete else "incomplete", "message": message, "complete": complete}


## 选损草稿：新增 / 减少 / 指定某单位步数（只改本地草稿，不写单位、不消耗骰序）。
static func adjust_loss(state: Dictionary, unit_id: String, delta: int) -> Dictionary:
	var id := str(unit_id)
	var info := attrition_summary(state)
	if not bool(info.get("active", false)):
		return {"ok": false, "errorCode": "supply:no-attrition", "message": "当前没有待分配的断补损耗",
			"alloc": 0, "allocated": int(info.get("allocated", 0)),
			"remaining": int(info.get("remaining", 0))}
	var unit_row: Dictionary = {}
	for raw: Variant in info.get("rows", []):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == id:
			unit_row = raw
			break
	if unit_row.is_empty():
		return {"ok": false, "errorCode": "supply:attrition-unit", "message": "该单位不在当前损耗堆叠内",
			"alloc": 0, "allocated": int(info.get("allocated", 0)),
			"remaining": int(info.get("remaining", 0))}
	var alloc := _dict(state.get("attrition_alloc", {}))
	var current := int(alloc.get(id, 0))
	var steps := int(unit_row.get("steps", 0))
	var amount := current + int(delta)
	if amount < 0:
		return {"ok": false, "errorCode": "supply:attrition-negative", "message": "分配步数不能为负",
			"alloc": current, "allocated": int(info.get("allocated", 0)),
			"remaining": int(info.get("remaining", 0))}
	if amount > steps:
		return {"ok": false, "errorCode": "supply:attrition-unit",
			"message": "该单位仅有 %d 步，不能分配 %d 步" % [steps, amount],
			"alloc": current, "allocated": int(info.get("allocated", 0)),
			"remaining": int(info.get("remaining", 0))}
	var losses := int(info.get("losses", 0))
	if amount > current and int(info.get("allocated", 0)) + (amount - current) > losses:
		return {"ok": false, "errorCode": "supply:attrition-over",
			"message": "已分配不能超过须分配 %d 步" % losses,
			"alloc": current, "allocated": int(info.get("allocated", 0)),
			"remaining": int(info.get("remaining", 0))}
	if amount == 0:
		alloc.erase(id)
	else:
		alloc[id] = amount
	state["attrition_alloc"] = alloc
	var total := 0
	for raw_id: Variant in alloc:
		total += int(alloc[raw_id])
	return {"ok": true, "unitId": id, "alloc": amount, "changed": true,
		"allocated": total, "remaining": maxi(0, losses - total),
		"canConfirm": total == losses}


static func add_loss(state: Dictionary, unit_id: String) -> Dictionary:
	return adjust_loss(state, unit_id, 1)


static func remove_loss(state: Dictionary, unit_id: String) -> Dictionary:
	return adjust_loss(state, unit_id, -1)


static func set_loss(state: Dictionary, unit_id: String, amount: int) -> Dictionary:
	var info := attrition_summary(state)
	var current := 0
	for raw: Variant in info.get("rows", []):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == str(unit_id):
			current = int((raw as Dictionary).get("alloc", 0))
			break
	return adjust_loss(state, str(unit_id), int(amount) - current)


static func clear_attrition(state: Dictionary) -> Dictionary:
	if not bool(attrition_summary(state).get("active", false)):
		return {"ok": false, "errorCode": "supply:no-attrition", "message": "当前没有待分配的断补损耗"}
	state["attrition_alloc"] = {}
	return {"ok": true, "cleared": true, "allocated": 0, "remaining": int(attrition_summary(state).get("losses", 0))}


## 结束补给阶段门禁：恢复未完、损耗未分配、仍有待处置堆叠均不可推进。
static func advance_summary(state: Dictionary) -> Dictionary:
	var proj: Dictionary = _projection(state)
	var phase := str(proj.get("phase", "supply"))
	if phase != "" and phase != "supply":
		return {"canFinish": false, "blocked": "phase", "pendingCount": 0,
			"message": "当前不在补给阶段"}
	if recovery_pending(state):
		return {"canFinish": false, "blocked": "recovery",
			"pendingCount": _pending_rows(proj).size(), "message": "须先结算部队储备恢复（12.10e）"}
	if not _pending(proj).is_empty():
		var info := attrition_summary(state)
		return {"canFinish": false, "blocked": "attrition", "pendingCount": _pending_rows(proj).size(),
			"message": "损耗尚未分配完（%d/%d 步）" % [int(info.get("allocated", 0)), int(info.get("losses", 0))]}
	var pending_count := _pending_rows(proj).size()
	if pending_count > 0:
		return {"canFinish": false, "blocked": "supply", "pendingCount": pending_count,
			"message": "还有 %d 处断补待处置" % pending_count}
	return {"canFinish": true, "blocked": "", "pendingCount": 0, "message": ""}


static func finish_command(state: Dictionary) -> Dictionary:
	var info := advance_summary(state)
	if not bool(info.get("canFinish", false)):
		return {"ok": false, "errorCode": "supply:blocked",
			"message": str(info.get("message", "当前不能结束补给阶段"))}
	return {"ok": true, "command": {"type": "advance"}, "message": ""}


## 地图高亮：只有可支付处置且选择吃图上补给时，铺出候选来源格并标出当前选中来源格。
static func map_marks(state: Dictionary) -> Dictionary:
	if mode_of(state) != MODE_DISPOSE or str(state.get("disposition", "")) != "feed":
		return {"active": false, "candidates": [], "marks": {}, "selected": ""}
	var row := _selected_row(state)
	if row.is_empty() or not _row_payable(row):
		return {"active": false, "candidates": [], "marks": {}, "selected": ""}
	var selected := str(state.get("payment_source", ""))
	var chosen_hex := ""
	var candidates: Array = []
	var marks: Dictionary = {}
	for raw: Variant in _sources_for_row(row):
		if not raw is Dictionary:
			continue
		var source: Dictionary = raw
		var hex := str(source.get("hex", ""))
		if hex == "":
			continue
		if not candidates.has(hex):
			candidates.append(hex)
		if not marks.has(hex):
			marks[hex] = false
		if str(source.get("id", "")) == selected:
			chosen_hex = hex
	for hex: Variant in marks:
		marks[hex] = str(hex) == chosen_hex
	return {"active": true, "candidates": candidates, "marks": marks,
		"selected": str(state.get("selected_hex", "")), "selectedSourceHex": chosen_hex}


## 只读账本摘要：不改当前待办、不提供任何编辑动作；缓存能力关闭时不列缓存行。
static func ledger_summary(state: Dictionary) -> Dictionary:
	var proj: Dictionary = _projection(state)
	var ledger := _dict(proj.get("ledger", {}))
	var sides: Array = []
	var raw_sides: Array = _array(ledger.get("sides", proj.get("sides", [])))
	if raw_sides.is_empty():
		var ids: Array = []
		for raw: Variant in _dict(ledger.get("caches", {})).keys():
			if not ids.has(str(raw)):
				ids.append(str(raw))
		for raw: Variant in _array(ledger.get("dumps", [])):
			if raw is Dictionary:
				var sid := str((raw as Dictionary).get("side", ""))
				if sid != "" and not ids.has(sid):
					ids.append(sid)
		ids.sort()
		for raw: Variant in ids:
			sides.append({"id": str(raw), "label": str(raw)})
	else:
		for raw: Variant in raw_sides:
			if raw is Dictionary:
				var row: Dictionary = raw
				var sid := str(row.get("id", ""))
				if sid != "":
					sides.append({"id": sid, "label": str(row.get("label", sid))})
	var labels: Dictionary = {}
	for row: Dictionary in sides:
		labels[str(row.id)] = str(row.label)
	var caches := _dict(ledger.get("caches", {}))
	var cache_lines: Array = []
	if _capability(proj, "supplyCache"):
		for row: Dictionary in sides:
			var sid := str(row.id)
			cache_lines.append({"side": sid, "label": "缓存 · %s" % str(row.label),
				"value": str(int(caches.get(sid, 0)))})
	var dump_lines: Array = []
	var dumps: Array = _array(ledger.get("dumps", []))
	for row: Dictionary in sides:
		var sid := str(row.id)
		for raw: Variant in dumps:
			if not raw is Dictionary:
				continue
			var dump: Dictionary = raw
			if str(dump.get("side", "")) != sid:
				continue
			var tokens := int(dump.get("tokens", 0))
			if tokens <= 0:
				continue
			dump_lines.append({"side": sid, "hex": str(dump.get("hex", "")),
				"label": "%s · %s" % [str(row.label), str(dump.get("hex", ""))],
				"value": "%d T" % tokens})
	var pending_count := _pending_rows(proj).size()
	var recovery_text := "—"
	var duties := _array(proj.get("recoveryDuties", []))
	if recovery_pending(state):
		recovery_text = "待恢复 %d 单位" % duties.size()
	elif bool(proj.get("recoveryDone", false)) or (_capability(proj, "recovery") and duties.is_empty()):
		var saved := _dict(proj.get("recovery", {}))
		if not saved.is_empty():
			recovery_text = "已结算 · %d 单位 / %d T" % [
				_array(saved.get("recoveries", [])).size(), int(saved.get("spentT", 0))]
		else:
			recovery_text = "已结算 / 无待恢复"
	var pending_attr := _pending(proj)
	var attrition_text := "—"
	if not pending_attr.is_empty():
		var info := attrition_summary(state)
		attrition_text = "待分配 %d 步（已选 %d）" % [int(info.get("losses", 0)),
			int(info.get("allocated", 0))]
	var extra_lines: Array = [
		{"label": "待处理堆叠", "value": str(pending_count)},
		{"label": "储备恢复", "value": recovery_text},
		{"label": "断补损耗", "value": attrition_text},
	]
	var can_open := bool(ledger.get("canOpenPhase", str(proj.get("phase", "")) == "supply"))
	return {"title": str(ledger.get("title", "补给账本")), "rule": str(ledger.get("rule", "12.6")),
		"readOnly": true, "open": bool(state.get("ledger_open", false)),
		"sides": sides, "cacheLines": cache_lines, "dumpLines": dump_lines,
		"extraLines": extra_lines, "pendingCount": pending_count,
		"recoveryLine": recovery_text, "attritionLine": attrition_text,
		"canOpenPhase": can_open}


static func open_ledger(state: Dictionary) -> Dictionary:
	state["ledger_open"] = true
	return {"ok": true, "ledger": ledger_summary(state)}


static func close_ledger(state: Dictionary) -> Dictionary:
	state["ledger_open"] = false
	return {"ok": true, "mode": mode_of(state), "selectedHex": selected_hex(state),
		"pendingCount": _pending_rows(_projection(state)).size()}


## 总摘要：恢复 / 缓存 / 待处置项 / 判定行 / 处置摘要 / 损耗摘要 / 结束门禁 / 账本。
static func summary(state: Dictionary) -> Dictionary:
	var proj: Dictionary = _projection(state)
	var mode := mode_of(state)
	var recovery := recovery_pending(state)
	var pending_attr := _pending(proj)
	var pending_rows := _pending_rows(proj)
	var assessments_view := _assessments_view(state)
	var counts := {"inSupply": 0, "payable": 0, "attrition": 0, "done": 0, "notRequired": 0}
	for raw: Variant in assessments_view:
		var flow := str((raw as Dictionary).get("flow", ""))
		if counts.has(flow):
			counts[flow] = int(counts[flow]) + 1
		else:
			counts["notRequired"] = int(counts["notRequired"]) + 1
	var advance := advance_summary(state)
	var step_code := "done"
	var step_label := "补给完成"
	var step_index := 3
	if recovery:
		step_code = "recovery"
		step_label = "恢复部队储备"
		step_index = 0
	elif not pending_attr.is_empty():
		step_code = "attrition"
		step_label = "断补损耗分配"
		step_index = 2
	elif mode == MODE_DISPOSE:
		step_code = "dispose"
		step_label = "断补处置"
		step_index = 1
	elif not pending_rows.is_empty():
		step_code = "check"
		step_label = "补给检定"
		step_index = 1
	return {
		"phase": str(proj.get("phase", "")), "actor": str(proj.get("actor", "")),
		"mode": mode, "step": step_code, "stepLabel": step_label,
		"stepIndex": step_index, "steps": STEP_LABELS.duplicate(),
		"selectedHex": selected_hex(state), "selectedUnit": selected_unit(state),
		"selectedUnitIds": selected_units(state),
		"recovery": {"pending": recovery, "done": not recovery,
			"duties": _array(proj.get("recoveryDuties", [])).duplicate(true),
			"canRecover": recovery},
		"forage": {"visible": _capability(proj, "supplyCache") and not forage_options(state).is_empty(),
			"options": forage_options(state)},
		"rows": _rows_view(state), "assessments": assessments_view, "counts": counts,
		"pendingCount": pending_rows.size(),
		"disposition": _disposition_summary(state),
		"attrition": attrition_summary(state),
		"advance": advance, "ledger": ledger_summary(state),
		"ledgerOpen": is_ledger_open(state),
		"feedback": str(state.get("feedback", "")),
		"canForage": _capability(proj, "supplyCache") and not forage_options(state).is_empty(),
	}


static func _disposition_summary(state: Dictionary) -> Dictionary:
	var proj: Dictionary = _projection(state)
	var mode := mode_of(state)
	if mode != MODE_DISPOSE:
		return {"open": false, "mode": mode, "hex": selected_hex(state), "kind": "", "payable": false,
			"needsLoss": false, "canFeed": false, "canAccept": false, "disposition": "",
			"sources": [], "source": {}, "sourceId": "", "selectedUnits": [],
			"unitRows": [], "cost": 0, "canConfirm": false, "confirmLabel": "",
			"blocked": "", "message": ""}
	var row := _selected_row(state)
	if row.is_empty():
		return {"open": false, "mode": mode, "hex": selected_hex(state), "kind": "", "payable": false,
			"needsLoss": false, "canFeed": false, "canAccept": false, "disposition": "",
			"sources": [], "source": {}, "sourceId": "", "selectedUnits": [],
			"unitRows": [], "cost": 0, "canConfirm": false, "confirmLabel": "",
			"blocked": "stale", "message": "该待处置项已处理"}
	var payable := _row_payable(row) and bool(row.get("canFeed", true))
	var can_accept := bool(row.get("canAccept", true))
	var disposition := str(state.get("disposition", "feed"))
	if not payable and can_accept:
		disposition = "accept"
	var source_rows := sources(state) if disposition == "feed" else []
	var selected_source := str(state.get("payment_source", ""))
	var source_row: Dictionary = {}
	for raw: Variant in source_rows:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == selected_source:
			source_row = raw
			break
	var chosen_units := selected_units(state)
	if disposition != "feed":
		chosen_units = []
	var unit_rows := _row_unit_rows(proj, row)
	var selected_count := chosen_units.size()
	var confirm_plan := confirm_command(state)
	var can_confirm := bool(confirm_plan.get("ok", false))
	var confirm_label := "确认接受断补（掷损耗）"
	if disposition == "feed" and payable:
		if selected_count > 0 and selected_count < _unit_ids(row).size():
			confirm_label = "供养选中 %d 枚" % selected_count
		else:
			confirm_label = "确认支付 %d T" % int(source_row.get("cost", int(row.get("cost", 0))))
	var blocked := "" if can_confirm else str(confirm_plan.get("errorCode", ""))
	return {"open": true, "mode": mode, "hex": str(row.get("hex", "")),
		"kind": str(row.get("kind", "")), "payable": payable, "needsLoss": not payable,
		"canFeed": payable, "canAccept": can_accept, "disposition": disposition,
		"sources": source_rows, "source": source_row.duplicate(true), "sourceId": selected_source,
		"selectedUnits": chosen_units, "unitRows": unit_rows,
		"unitIds": _unit_ids(row), "cost": int(source_row.get("cost", int(row.get("cost", 0)))),
		"equivalents": float(row.get("equivalents", 0.0)), "steps": int(row.get("steps", 0)),
		"rating": int(row.get("rating", 0)), "canConfirm": can_confirm,
		"confirmLabel": confirm_label, "blocked": blocked,
		"message": str(confirm_plan.get("message", ""))}


static func _rows_view(state: Dictionary) -> Array:
	var proj: Dictionary = _projection(state)
	var selected := selected_hex(state)
	var out: Array = []
	for raw: Variant in _array(proj.get("groups", [])):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var pending := _row_pending(row)
		var payable := pending and _row_payable(row)
		var kind := str(row.get("kind", ""))
		if kind == "":
			kind = "payable" if payable else ("attrition" if pending else "done")
		var kind_label := _kind_label(kind)
		var units := _row_unit_rows(proj, row)
		var hex := str(row.get("hex", ""))
		var text := ""
		if pending:
			text = "断补 · %d 单位 · %s" % [units.size(), kind_label]
			if payable:
				text += " · 整堆 %d T" % int(row.get("cost", 0))
		else:
			text = kind_label
		out.append({"hex": hex, "pending": pending, "kind": kind, "kindLabel": kind_label,
			"payable": payable, "needsLoss": pending and not payable,
			"cost": int(row.get("cost", 0)), "equivalents": float(row.get("equivalents", 0.0)),
			"unitIds": _unit_ids(row), "units": units,
			"sources": _sources_for_row(row) if pending and payable else [],
			"selected": pending and selected == hex, "decision": str(row.get("decision", "")),
			"trace": _array(row.get("trace", [])).duplicate(true), "text": text})
	return out


static func _assessments_view(state: Dictionary) -> Array:
	var proj: Dictionary = _projection(state)
	var selected := selected_hex(state)
	var selected_unit := selected_unit(state)
	var out: Array = []
	for raw: Variant in _array(proj.get("assessments", [])):
		if not raw is Dictionary:
			continue
		var assess: Dictionary = raw
		var status := str(assess.get("status", ""))
		var flow := str(assess.get("flow", ""))
		if flow == "":
			match status:
				"inSupply": flow = "inSupply"
				"canEatOffTheMap": flow = "payable"
				"outOfSupply": flow = "attrition"
				_: flow = "notRequired"
		var label := _flow_label(flow)
		var detail := ""
		if flow == "payable":
			detail = "吃图上补给 · %d T" % int(assess.get("groupCost", 0)) \
				if int(assess.get("groupCost", 0)) > 0 else "可吃图上补给"
		elif flow == "attrition":
			detail = "断补 · 待掷损耗（12.8）"
		elif flow == "inSupply":
			var level := str(assess.get("level", "ready"))
			if level == "low":
				detail = "储备不足"
			elif level == "exhausted":
				detail = "储备耗尽"
		elif flow == "notRequired":
			detail = "非战斗单位不需判定"
		var unit_id := str(assess.get("unitId", ""))
		var hex := str(assess.get("hex", ""))
		out.append({"unitId": unit_id, "name": str(assess.get("name", unit_id)), "hex": hex,
			"re": float(assess.get("re", 0.0)), "steps": int(assess.get("steps", 0)),
			"status": status, "flow": flow, "flowLabel": label, "detail": detail,
			"level": str(assess.get("level", "ready")),
			"sources": _array(assess.get("sources", [])).duplicate(),
			"payable": bool(assess.get("payable", false)),
			"groupCost": int(assess.get("groupCost", 0)),
			"selected": hex == selected and selected != "",
			"selectedUnit": unit_id == selected_unit and selected_unit != "",
			"text": "%s · %s · %s" % [str(assess.get("name", unit_id)), hex, label]})
	return out


static func _clean_projection(projection: Dictionary) -> Dictionary:
	var copy: Dictionary = projection.duplicate(true)
	for key: String in ["groups", "assessments", "forageOptions", "recoveryDuties"]:
		if not copy.get(key) is Array:
			copy[key] = []
	if not copy.get("pendingAttrition") is Dictionary:
		copy["pendingAttrition"] = {}
	if not copy.get("capabilities") is Dictionary:
		copy["capabilities"] = {}
	if not copy.get("ledger") is Dictionary:
		copy["ledger"] = {}
	return copy


static func _projection(state: Dictionary) -> Dictionary:
	return _dict(state.get("projection", {}))


static func _capability(projection: Dictionary, key: String) -> bool:
	var caps := _dict(projection.get("capabilities", {}))
	if key == "supplyCache":
		return bool(caps.get(key, false))
	return bool(caps.get(key, true))


static func _pending(projection: Dictionary) -> Dictionary:
	var raw: Variant = projection.get("pendingAttrition", {})
	if not raw is Dictionary:
		return {}
	return raw


static func _pending_key(pending: Dictionary) -> String:
	if pending.is_empty():
		return ""
	var ids: Array = []
	for raw: Variant in _array(pending.get("units", [])):
		ids.append(str(raw))
	return "%s|%s|%s|%s" % [str(pending.get("hex", "")), str(pending.get("dice", [])),
		str(pending.get("losses", 0)), ",".join(ids)]


static func _pending_unit_rows(projection: Dictionary, pending: Dictionary) -> Array:
	var rows: Array = []
	if pending.get("unitRows") is Array and not (pending.get("unitRows") as Array).is_empty():
		for raw: Variant in (pending.get("unitRows") as Array):
			if raw is Dictionary:
				rows.append(raw)
		return rows
	for raw: Variant in _array(pending.get("units", [])):
		var id := str(raw)
		var assess := _assessment_by_id(projection, id)
		if not assess.is_empty():
			rows.append({"id": id, "name": str(assess.get("name", id)),
				"hex": str(assess.get("hex", "")), "steps": int(assess.get("steps", 0))})
		else:
			rows.append({"id": id, "name": id, "hex": str(pending.get("hex", "")), "steps": 0})
	return rows


static func _normalize_alloc(state: Dictionary, pending: Dictionary) -> void:
	var alloc := _dict(state.get("attrition_alloc", {}))
	var kept: Dictionary = {}
	var budget := maxi(0, int(pending.get("losses", 0)))
	for raw: Variant in _pending_unit_rows(_projection(state), pending):
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		var id := str(unit.get("id", ""))
		if id == "" or not alloc.has(id):
			continue
		var steps := maxi(0, int(unit.get("steps", 0)))
		var amount := clampi(int(alloc[id]), 0, steps)
		amount = mini(amount, budget)
		if amount > 0:
			kept[id] = amount
			budget -= amount
	state["attrition_alloc"] = kept


static func _row_pending(row: Dictionary) -> bool:
	if row.has("pending"):
		return bool(row.get("pending", false))
	var ids: Variant = row.get("unitIds", [])
	return ids is Array and not (ids as Array).is_empty()


static func _row_payable(row: Dictionary) -> bool:
	if row.has("payable"):
		return bool(row.get("payable", false))
	return not _array(row.get("payments", [])).is_empty()


static func _row_at(projection: Dictionary, hex: String) -> Dictionary:
	for raw: Variant in _array(projection.get("groups", [])):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == str(hex):
			return raw
	return {}


static func _assessment_by_id(projection: Dictionary, unit_id: String) -> Dictionary:
	for raw: Variant in _array(projection.get("assessments", [])):
		if raw is Dictionary and str((raw as Dictionary).get("unitId", "")) == str(unit_id):
			return raw
	return {}


static func _first_assessment_at(projection: Dictionary, hex: String) -> Dictionary:
	for raw: Variant in _array(projection.get("assessments", [])):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == str(hex):
			return raw
	return {}


static func _hex_known(projection: Dictionary, hex: String) -> bool:
	if hex == "":
		return false
	if not _row_at(projection, hex).is_empty():
		return true
	if not _first_assessment_at(projection, hex).is_empty():
		return true
	if not _pending(projection).is_empty() and str(_pending(projection).get("hex", "")) == hex:
		return true
	return false


static func _pending_rows(projection: Dictionary) -> Array:
	var rows: Array = []
	for raw: Variant in _array(projection.get("groups", [])):
		if raw is Dictionary and _row_pending(raw):
			rows.append(raw)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("hex", "")) < str(b.get("hex", "")))
	return rows


static func _first_pending_hex(projection: Dictionary) -> String:
	var rows := _pending_rows(projection)
	return str((rows[0] as Dictionary).get("hex", "")) if not rows.is_empty() else ""


static func _next_pending_hex(projection: Dictionary, after_hex: String) -> String:
	var rows := _pending_rows(projection)
	if rows.is_empty():
		return ""
	for raw: Variant in rows:
		var hex := str((raw as Dictionary).get("hex", ""))
		if hex > after_hex:
			return hex
	return str((rows[0] as Dictionary).get("hex", ""))


static func _clear_row_selection(state: Dictionary) -> void:
	if state.has("selected_hex"):
		state["selected_hex"] = ""
	state["selected_unit"] = ""
	state["selected_units"] = []
	state["payment_source"] = ""
	state["disposition"] = "feed"


static func _open_row(state: Dictionary, hex: String) -> void:
	var target := str(hex)
	var row := _row_at(_projection(state), target)
	state["mode"] = MODE_DISPOSE
	state["selected_hex"] = target
	state["selected_unit"] = ""
	state["selected_units"] = []
	state["payment_source"] = ""
	state["disposition"] = "feed" if _row_payable(row) else "accept"
	state["feedback"] = ""
	_refresh_dispose(state, row)


static func _refresh_dispose(state: Dictionary, row: Dictionary) -> void:
	if row.is_empty() or not _row_pending(row):
		return
	if not _row_payable(row):
		state["disposition"] = "accept"
		state["payment_source"] = ""
		state["selected_units"] = []
		return
	var disposition := str(state.get("disposition", "feed"))
	if disposition not in ["feed", "accept"]:
		disposition = "feed"
		state["disposition"] = disposition
	if disposition == "accept":
		state["payment_source"] = ""
		state["selected_units"] = []
		return
	var source_rows := _sources_for_row(row)
	var selected := str(state.get("payment_source", ""))
	var valid := false
	for raw: Variant in source_rows:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == selected \
				and bool((raw as Dictionary).get("affordable", false)):
			valid = true
			break
	if not valid:
		var replacement := ""
		for raw: Variant in source_rows:
			if raw is Dictionary and bool((raw as Dictionary).get("affordable", false)):
				replacement = str((raw as Dictionary).get("id", ""))
				break
		state["payment_source"] = replacement
	var allowed := _unit_ids(row)
	var kept: Array = []
	for raw: Variant in _array(state.get("selected_units", [])):
		var id := str(raw)
		if allowed.has(id) and not kept.has(id):
			kept.append(id)
	state["selected_units"] = kept


static func _selected_row(state: Dictionary) -> Dictionary:
	return _row_at(_projection(state), selected_hex(state))


static func _sources_for_row(row: Dictionary) -> Array:
	var payments: Array = _array(row.get("payments", []))
	var default_cost := int(row.get("cost", 1))
	var payloads: Array = []
	var counts: Dictionary = {}
	for raw: Variant in payments:
		if not raw is Dictionary:
			continue
		var source: Dictionary = (raw as Dictionary).duplicate(true)
		var hex := str(source.get("hex", ""))
		counts[hex] = int(counts.get(hex, 0)) + 1
		var tokens := int(source.get("tokens", 0))
		var cost := int(source.get("cost", default_cost))
		var subject := str(source.get("subject", ""))
		if subject == "":
			subject = "补给站"
		var affordable := bool(source.get("affordable", tokens >= cost))
		payloads.append({"id": str(source.get("id", "")), "hex": hex, "tokens": tokens,
			"cost": cost, "subject": subject, "affordable": affordable,
			"label": str(source.get("label", ""))})
	var slots: Dictionary = {}
	var out: Array = []
	for raw: Variant in payloads:
		var source: Dictionary = raw
		var hex := str(source.get("hex", ""))
		var slot := int(slots.get(hex, 0)) + 1
		slots[hex] = slot
		var count := int(counts.get(hex, 0))
		var tokens := int(source.get("tokens", 0))
		var subject := str(source.get("subject", ""))
		var label := str(source.get("label", ""))
		if label == "":
			if hex == "":
				label = "%s · %dT" % [subject, tokens]
			elif count > 1:
				label = "%s · %s #%d · %dT" % [hex, subject, slot, tokens]
			else:
				label = "%s · %s · %dT" % [hex, subject, tokens]
		source["slot"] = slot
		source["sameHexCount"] = count
		source["sameHex"] = count > 1
		source["label"] = label
		source["selected"] = false
		out.append(source)
	return out


static func _row_unit_rows(projection: Dictionary, row: Dictionary) -> Array:
	var out: Array = []
	if row.get("unitRows") is Array and not (row.get("unitRows") as Array).is_empty():
		for raw: Variant in (row.get("unitRows") as Array):
			if raw is Dictionary:
				out.append((raw as Dictionary).duplicate(true))
		return out
	for raw_id: Variant in _array(row.get("unitIds", [])):
		var id := str(raw_id)
		var assess := _assessment_by_id(projection, id)
		if not assess.is_empty():
			out.append({"id": id, "name": str(assess.get("name", id)),
				"hex": str(assess.get("hex", row.get("hex", ""))),
				"steps": int(assess.get("steps", 0)), "re": float(assess.get("re", 0.0))})
		else:
			out.append({"id": id, "name": id, "hex": str(row.get("hex", "")), "steps": 0, "re": 0.0})
	return out


static func _unit_ids(row: Dictionary) -> Array:
	var out: Array = []
	for raw: Variant in _array(row.get("unitIds", [])):
		out.append(str(raw))
	return out


static func _kind_label(kind: String) -> String:
	match kind:
		"payable":
			return "可支付"
		"attrition":
			return "需损耗"
		"trace":
			return "可追溯"
		"fed":
			return "已供养"
		"cut":
			return "已断补"
		"done":
			return "已处理"
	return kind


static func _flow_label(flow: String) -> String:
	match flow:
		"inSupply":
			return "有补给"
		"payable":
			return "可支付"
		"attrition":
			return "需损耗"
		"done":
			return "已处理"
		"notRequired":
			return "无需判定"
	return flow


static func _dice_text(value: Variant) -> String:
	if value is Array:
		var faces: Array = value
		if faces.is_empty():
			return "未掷"
		var parts: Array = []
		var total := 0
		for raw: Variant in faces:
			var n := int(raw)
			parts.append(str(n))
			total += n
		if parts.size() == 2:
			return "%s = %d" % [" + ".join(PackedStringArray(parts)), total]
		return " + ".join(PackedStringArray(parts))
	if value == null:
		return ""
	return str(value)


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []
