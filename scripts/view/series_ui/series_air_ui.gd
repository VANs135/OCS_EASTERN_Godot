extends RefCounted

## 空军任务共享交互模型：可用任务菜单、机群选择、目标格锁定、决策点（空战/拦截/防空/
## 任务结算/返航）、对方应答、战果与返航候选。
## 只读规则层/宿主提供的清单与状态；输出展示行和命令形状，不写权威状态、不掷骰、不执行命令。

const KIND_LABELS := {
	"barrage": "轰炸", "hip-shoot": "低空扫射", "fighter-sweep": "战斗扫荡",
	"trainbusting": "铁路破坏", "air-drop": "空投", "transport": "空运",
	"base-transfer": "转场",
}
const SEGMENT_LABELS := {"movement": "移动环节", "barrage": "轰炸环节"}
const STEP_BAR_LABELS := ["宣布", "空战", "拦截", "防空", "结算", "返航"]
const STEP_INDEX := {"airCombat": 1, "interception": 2, "flak": 3, "resolveMission": 4,
	"returnToBase": 5}
const STEP_HINTS := {
	"airCombat": "空战等待结算：敌我双方激活机与敌方基地同格（14.3）",
	"interception": "拦截应答：对方可派一架合格战斗机拦截（14.5）",
	"resolveMission": "任务结算：确认后执行任务并进入返航（14.2f-F）",
	"returnToBase": "返航：逐机选择本方基地或图外机场（14.1c）",
}


static func kind_label(kind: String) -> String:
	return str(KIND_LABELS.get(kind, kind))


static func segment_label(segment: String) -> String:
	return str(SEGMENT_LABELS.get(segment, segment))


## 右键菜单可用任务：只列规则层给出的本环节任务；target_ok 可按类型排除不可用目标。
static func menu_items(available_kinds: Array, target_ok: Dictionary = {}) -> Array:
	var rows: Array = []
	for raw_kind: Variant in available_kinds:
		var kind := str(raw_kind)
		if kind == "":
			continue
		if target_ok.has(kind) and not bool(target_ok[kind]):
			continue
		rows.append({"id": kind, "kind": kind, "label": "空军任务 · %s" % kind_label(kind)})
	return rows


## ── 任务分配（宣布前）──

static func create_selection(kind := "", target := "", side := "", mode := "mission",
		max_aircraft := 4) -> Dictionary:
	return {"kind": kind, "target": target, "side": side, "mode": mode,
		"planes": [], "locked": false, "maxAircraft": maxi(1, max_aircraft),
		"notice": ""}


static func is_locked(state: Dictionary) -> bool:
	return bool(state.get("locked", false))


static func lock(state: Dictionary) -> Dictionary:
	state["locked"] = true
	return state


static func selection_planes(state: Dictionary) -> Array:
	var raw: Variant = state.get("planes", [])
	return (raw as Array).duplicate() if raw is Array else []


static func toggle_plane(state: Dictionary, id: String, roster_ids: Array, limit := -1) -> Dictionary:
	if is_locked(state):
		return _fail("air-locked", "任务已宣布，不能改写参战飞机（14.2f）")
	if id == "" or not roster_ids.has(id):
		return _fail("air-roster", "该飞机不可选择（14.1a）")
	var planes := selection_planes(state)
	if planes.has(id):
		planes.erase(id)
		state["planes"] = planes
		return {"ok": true, "selected": planes.duplicate()}
	var cap := int(state.get("maxAircraft", 4))
	if limit > 0:
		cap = mini(cap, limit)
	if planes.size() >= cap:
		return _fail("air-limit", "一次任务最多 %d 架飞机（14.2a）" % cap)
	planes.append(id)
	state["planes"] = planes
	return {"ok": true, "selected": planes.duplicate()}


static func set_target(state: Dictionary, hex: String, allowed_hexes: Array = []) -> Dictionary:
	if is_locked(state):
		return _fail("air-locked", "任务已宣布，不能改写目标格（14.2f）")
	if hex == "":
		return _fail("air-target", "请选择目标格（14.2f-B）")
	if not allowed_hexes.is_empty() and not allowed_hexes.has(hex):
		return _fail("air-target-invalid", "该格不是当前任务的合法目标（14.2f-B）")
	state["target"] = hex
	return {"ok": true, "target": hex}


## 地图点击：宣布前可改目标；宣布后只消费点击，绝不改写已宣布任务的目标或类型。
static func click_selection_map(state: Dictionary, hex: String, allowed_hexes: Array = []) -> Dictionary:
	if is_locked(state):
		return {"handled": true, "action": "locked", "reason": "air-announced",
			"target": str(state.get("target", "")), "changed": false,
			"message": "任务已宣布，地图点击不改写任务（14.2f）"}
	var result := set_target(state, hex, allowed_hexes)
	if not bool(result.get("ok", false)):
		return {"handled": true, "action": "ignored", "reason": str(result.get("errorCode", "")),
			"target": str(state.get("target", "")), "changed": false,
			"message": str(result.get("message", ""))}
	return {"handled": true, "action": "target", "target": str(state.get("target", "")),
		"changed": true, "message": ""}


static func roster_rows(roster: Array, planes: Array) -> Array:
	var rows: Array = []
	for raw: Variant in roster:
		if not raw is Dictionary:
			continue
		var row: Dictionary = (raw as Dictionary).duplicate(true)
		row["selected"] = planes.has(str(row.get("id", "")))
		rows.append(row)
	return rows


static func selection_summary(state: Dictionary, box_sentinel := "") -> Dictionary:
	var target := str(state.get("target", ""))
	var display_target := "图外机场" if box_sentinel != "" and target == box_sentinel else target
	var planes := selection_planes(state)
	var kind := str(state.get("kind", ""))
	return {"kind": kind, "kindLabel": kind_label(kind), "target": target,
		"targetLabel": "未选" if display_target == "" else display_target,
		"planes": planes, "planeCount": planes.size(), "locked": is_locked(state),
		"canAnnounce": not is_locked(state) and kind != "" and target != "" and not planes.is_empty(),
		"hint": str(state.get("notice", ""))}


static func announce_command(state: Dictionary, options := {}) -> Dictionary:
	if is_locked(state):
		return _fail("air-locked", "任务已宣布")
	if str(state.get("kind", "")) == "":
		return _fail("air-kind", "缺少任务类型（14.2e）")
	if str(state.get("target", "")) == "":
		return _fail("air-target", "请先选择目标格（14.2f-B）")
	var planes := selection_planes(state)
	if planes.is_empty():
		return _fail("air-roster", "请先选择参战飞机（14.2a）")
	var command := {"type": "air-mission-begin", "kind": str(state.get("kind", "")),
		"planeIds": planes, "target": str(state.get("target", ""))}
	if options is Dictionary and not (options as Dictionary).is_empty():
		command["options"] = (options as Dictionary).duplicate(true)
	return {"ok": true, "command": command}


## ── 14.2f 分步流程展示 ──

static func step_view(flow: Dictionary) -> Dictionary:
	var step := str(flow.get("step", ""))
	var index := int(STEP_INDEX.get(step, 0))
	return {"step": step, "labels": STEP_BAR_LABELS.duplicate(), "index": index,
		"kind": str(flow.get("kind", "")), "kindLabel": kind_label(str(flow.get("kind", ""))),
		"target": str(flow.get("target", "")), "hint": str(STEP_HINTS.get(step, "")),
		"finished": flow.is_empty()}


static func checklist(flow: Dictionary) -> Array:
	var labels := ["宣布", "空战", "拦截", "防空", "任务结算", "返航"]
	var order := ["declare", "airCombat", "interception", "flak", "resolveMission", "returnToBase"]
	var current := str(flow.get("step", ""))
	var current_pos := maxi(0, order.find(current))
	var rows: Array = []
	for i in labels.size():
		rows.append({"step": order[i], "label": labels[i],
			"done": i < current_pos, "current": i == current_pos})
	return rows


static func combat_lines(flow: Dictionary) -> Array:
	var lines: Array = []
	var combat: Dictionary = flow.get("combat", {}) if flow.get("combat", {}) is Dictionary else {}
	if not combat.is_empty():
		var occurs := bool(combat.get("occurs", false))
		lines.append({"key": "combat-preview", "text": "空战：%s" % (
			"发生" if occurs else "不发生")})
		if str(combat.get("detail", "")) != "" and occurs:
			lines.append({"key": "combat-role", "text": str(combat.get("detail", ""))})
	var resolved: Dictionary = flow.get("airCombat", {}) if flow.get("airCombat", {}) is Dictionary else {}
	if not resolved.is_empty():
		var rounds: Array = resolved.get("rounds", []) if resolved.get("rounds", []) is Array else []
		for raw_round: Variant in rounds:
			if raw_round is Dictionary:
				lines.append({"key": "round-%d" % int((raw_round as Dictionary).get("round", rounds.size())),
					"text": str((raw_round as Dictionary).get("detail", ""))})
		if str(resolved.get("detail", "")) != "":
			lines.append({"key": "combat-summary", "text": str(resolved.get("detail", ""))})
	return lines


static func interception_view(flow: Dictionary) -> Dictionary:
	var raw: Variant = flow.get("interception", {})
	var data: Dictionary = raw if raw is Dictionary else {}
	var result: Dictionary = data.get("combat", {}) if data.get("combat", {}) is Dictionary else {}
	var lines: Array = []
	if not result.is_empty():
		if str(result.get("detail", "")) != "":
			lines.append({"key": "interception-detail", "text": str(result.get("detail", ""))})
		lines.append({"key": "interception-outcome",
			"text": "拦截：%s" % ("拦截机胜" if bool(result.get("interceptorWon", false)) else "任务机继续")})
	return {"eligible": bool(data.get("eligible", false)),
		"candidates": (data.get("candidates", []) as Array).duplicate(true) if data.get("candidates", []) is Array else [],
		"defenders": (data.get("defenders", []) as Array).duplicate(true) if data.get("defenders", []) is Array else [],
		"declared": bool(data.get("declared", false)),
		"interceptorId": str(data.get("interceptorId", "")),
		"responded": data.has("declared") and data.has("candidates") and not result.is_empty(),
		"lines": lines}


static func flak_lines(flow: Dictionary) -> Array:
	var lines: Array = []
	var raw: Variant = flow.get("flak", {})
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return lines
	var flak: Dictionary = raw
	if not bool(flak.get("applies", false)):
		lines.append({"key": "flak", "text": "防空：本任务不受防空影响（14.4a）"})
		return lines
	var dice: Variant = flak.get("dice", [])
	var dice_text := "—"
	if dice is Array:
		var parts: Array = []
		for face: Variant in (dice as Array):
			parts.append(str(int(face)))
		dice_text = "+".join(PackedStringArray(parts)) if not parts.is_empty() else "—"
	else:
		dice_text = str(dice)
	var drm := int(flak.get("drm", 0))
	var total := 0
	if dice is Array:
		for face: Variant in (dice as Array):
			total += int(face)
	var modified := total + drm
	lines.append({"key": "flak-roll",
		"text": "防空：2 骰 %s + 修正 %+d = %d ⇒ %s" % [dice_text, drm, modified,
			"命中" if bool(flak.get("hit", false)) else "未命中"]})
	if bool(flak.get("hit", false)) and str(flak.get("lossAircraftId", "")) != "":
		lines.append({"key": "flak-loss", "text": "防空损失：%s 损失 1 点军力" % str(flak.get("lossAircraftId", ""))})
	return lines


static func outcome_lines(flow: Dictionary) -> Array:
	var lines: Array = []
	var raw: Variant = flow.get("outcome", {})
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return lines
	var outcome: Dictionary = raw
	if bool(outcome.get("aborted", false)):
		lines.append({"key": "outcome", "text": str(outcome.get("detail", "任务中止"))})
		return lines
	var detail := str(outcome.get("detail", ""))
	if detail != "":
		lines.append({"key": "outcome", "text": "战果：%s" % detail})
	var code := str(outcome.get("code", ""))
	if code != "":
		var text := "对地结果：%s" % code
		var dice: Variant = outcome.get("dice", [])
		if dice is Array and not (dice as Array).is_empty():
			var parts: Array = []
			for face: Variant in (dice as Array):
				parts.append(str(int(face)))
			text += "（骰 %s）" % "+".join(PackedStringArray(parts))
		lines.append({"key": "outcome-code", "text": text})
	var success: Variant = outcome.get("success", null)
	if success is bool:
		lines.append({"key": "outcome-facility",
			"text": "设施结果：%s" % ("成功" if bool(success) else "无效果")})
	var nested: Variant = outcome.get("outcome", null)
	if nested is Dictionary and str((nested as Dictionary).get("detail", "")) != "":
		lines.append({"key": "outcome-detail", "text": str((nested as Dictionary).get("detail", ""))})
	if lines.is_empty():
		lines.append({"key": "outcome", "text": "任务已结算"})
	return lines


static func report_lines(flow: Dictionary) -> Array:
	var lines: Array = []
	lines.append_array(combat_lines(flow))
	lines.append_array(interception_view(flow).get("lines", []))
	lines.append_array(flak_lines(flow))
	lines.append_array(outcome_lines(flow))
	return lines


static func step_actions(flow: Dictionary) -> Array:
	var step := str(flow.get("step", ""))
	if step == "airCombat":
		return [{"id": "continue", "label": "结算空战并继续", "primary": true, "disabled": false}]
	if step == "interception":
		var view := interception_view(flow)
		var eligible := bool(view.get("eligible", false))
		return [{"id": "decline", "label": "不拦截并继续", "primary": false, "disabled": false},
			{"id": "intercept", "label": "拦截并继续", "primary": true, "disabled": not eligible}]
	if step == "resolveMission":
		return [{"id": "settle", "label": "结算任务", "primary": true, "disabled": false}]
	if step == "returnToBase":
		return [{"id": "return", "label": "确认返航", "primary": true, "disabled": false}]
	return []


static func continue_command() -> Dictionary:
	return {"type": "air-mission-continue"}


static func interception_command(declared: bool, interceptor_id := "", defender_id := "") -> Dictionary:
	return {"type": "air-mission-continue", "declared": declared,
		"interceptorId": interceptor_id, "defenderId": defender_id}


static func settle_command() -> Dictionary:
	return {"type": "air-mission-settle"}


## ── 14.2f-G 返航 ──

static func create_return(options: Array) -> Dictionary:
	var order: Array = []
	var rows := {}
	for raw: Variant in options:
		if not raw is Dictionary:
			continue
		var source: Dictionary = raw
		var id := str(source.get("id", ""))
		if id == "" or rows.has(id):
			continue
		var bases: Array = []
		for raw_base: Variant in (source.get("bases", []) if source.get("bases", []) is Array else []):
			if raw_base is Dictionary:
				var base: Dictionary = raw_base
				var hex := str(base.get("hex", ""))
				if hex != "":
					bases.append({"hex": hex, "label": str(base.get("label", hex)),
						"departure": bool(base.get("departure", false))})
		order.append(id)
		rows[id] = {"id": id, "name": str(source.get("name", id)),
			"origin": str(source.get("origin", "")), "departure": str(source.get("departure", "")),
			"fromBox": bool(source.get("fromBox", false)),
			"canBox": bool(source.get("boxAvailable", false)),
			"bases": bases, "baseHex": "", "offMapBox": false, "chosen": false}
	return {"order": order, "rows": rows, "current": str(order[0]) if not order.is_empty() else ""}


static func return_current(state: Dictionary) -> String:
	var current := str(state.get("current", ""))
	var rows: Dictionary = state.get("rows", {}) if state.get("rows", {}) is Dictionary else {}
	return current if rows.has(current) else ""


static func return_set_current(state: Dictionary, id: String) -> Dictionary:
	var rows: Dictionary = state.get("rows", {}) if state.get("rows", {}) is Dictionary else {}
	if not rows.has(id):
		return _fail("air-return-unit", "该机不在返航名单（14.2f-G）")
	state["current"] = id
	return {"ok": true, "current": id}


static func return_default_all(state: Dictionary) -> Array:
	var changed: Array = []
	var rows: Dictionary = state.get("rows", {}) if state.get("rows", {}) is Dictionary else {}
	for raw_id: Variant in (state.get("order", []) if state.get("order", []) is Array else []):
		var id := str(raw_id)
		var row: Dictionary = rows.get(id, {}) if rows.get(id, {}) is Dictionary else {}
		if row.is_empty() or bool(row.get("chosen", false)):
			continue
		if bool(row.get("fromBox", false)) and bool(row.get("canBox", false)):
			row["offMapBox"] = true
			row["baseHex"] = ""
			row["chosen"] = true
			rows[id] = row
			changed.append(id)
		elif str(row.get("departure", "")) != "":
			for raw_base: Variant in (row.get("bases", []) if row.get("bases", []) is Array else []):
				if raw_base is Dictionary and str((raw_base as Dictionary).get("hex", "")) == str(row.get("departure", "")):
					row["baseHex"] = str(row.get("departure", ""))
					row["offMapBox"] = false
					row["chosen"] = true
					rows[id] = row
					changed.append(id)
					break
		elif bool(row.get("canBox", false)):
			row["offMapBox"] = true
			row["baseHex"] = ""
			row["chosen"] = true
			rows[id] = row
			changed.append(id)
	state["rows"] = rows
	return changed


static func _return_row(state: Dictionary, id: String) -> Dictionary:
	var rows: Dictionary = state.get("rows", {}) if state.get("rows", {}) is Dictionary else {}
	if id == "":
		id = return_current(state)
	if id == "" or not rows.has(id):
		return {}
	return rows[id] if rows[id] is Dictionary else {}


static func return_choose_box(state: Dictionary, id := "") -> Dictionary:
	var target_id := id if id != "" else return_current(state)
	var row := _return_row(state, target_id)
	if row.is_empty():
		return _fail("air-return-unit", "请先选择要返航的飞机")
	if not bool(row.get("canBox", false)):
		return _fail("air-return-box", "该机航程不足以往返图外机场（14.1c）")
	row["offMapBox"] = true
	row["baseHex"] = ""
	row["chosen"] = true
	return {"ok": true, "id": target_id, "offMapBox": true, "chosen": true}


static func return_choose_base(state: Dictionary, hex: String, id := "") -> Dictionary:
	var target_id := id if id != "" else return_current(state)
	var row := _return_row(state, target_id)
	if row.is_empty():
		return _fail("air-return-unit", "请先选择要返航的飞机")
	var found := false
	for raw_base: Variant in (row.get("bases", []) if row.get("bases", []) is Array else []):
		if raw_base is Dictionary and str((raw_base as Dictionary).get("hex", "")) == hex:
			found = true
			break
	if hex == "" or not found:
		return _fail("air-return-base", "该格不在本机可返航的本方基地内（14.1c）")
	row["baseHex"] = hex
	row["offMapBox"] = false
	row["chosen"] = true
	return {"ok": true, "id": target_id, "baseHex": hex, "chosen": true}


## 地图点格：只认当前返航机的合法基地；非法格消费点击并保留已选状态。
static func return_click_hex(state: Dictionary, hex: String) -> Dictionary:
	var current := return_current(state)
	if current == "":
		return {"handled": true, "action": "ignored", "reason": "no-current", "changed": false,
			"message": "没有待返航飞机"}
	var result := return_choose_base(state, hex, current)
	if not bool(result.get("ok", false)):
		return {"handled": true, "action": "ignored", "reason": str(result.get("errorCode", "")),
			"changed": false, "message": str(result.get("message", ""))}
	return {"handled": true, "action": "base", "id": current, "baseHex": hex, "changed": true,
		"message": ""}


static func return_choice_text(row: Dictionary) -> String:
	if not bool(row.get("chosen", false)):
		return "未选"
	if bool(row.get("offMapBox", false)):
		return "图外机场"
	var hex := str(row.get("baseHex", ""))
	return "基地 %s%s" % [hex, "（出发基地）" if hex == str(row.get("departure", "")) else ""]


static func return_rows(state: Dictionary) -> Array:
	var rows: Dictionary = state.get("rows", {}) if state.get("rows", {}) is Dictionary else {}
	var current := return_current(state)
	var out: Array = []
	for raw_id: Variant in (state.get("order", []) if state.get("order", []) is Array else []):
		var id := str(raw_id)
		var row: Dictionary = rows.get(id, {}) if rows.get(id, {}) is Dictionary else {}
		if row.is_empty():
			continue
		var bases: Array = []
		for raw_base: Variant in (row.get("bases", []) if row.get("bases", []) is Array else []):
			if raw_base is Dictionary:
				bases.append((raw_base as Dictionary).duplicate(true))
		out.append({"id": id, "name": str(row.get("name", id)),
			"current": id == current, "chosen": bool(row.get("chosen", false)),
			"offMapBox": bool(row.get("offMapBox", false)), "baseHex": str(row.get("baseHex", "")),
			"departure": str(row.get("departure", "")), "canBox": bool(row.get("canBox", false)),
			"bases": bases, "choiceLabel": return_choice_text(row)})
	return out


static func return_candidate_hexes(state: Dictionary) -> Array:
	var row := _return_row(state, return_current(state))
	var out: Array = []
	for raw_base: Variant in (row.get("bases", []) if row.get("bases", []) is Array else []):
		if raw_base is Dictionary:
			var hex := str((raw_base as Dictionary).get("hex", ""))
			if hex != "" and not out.has(hex):
				out.append(hex)
	return out


static func return_summary(state: Dictionary) -> Dictionary:
	var rows: Dictionary = state.get("rows", {}) if state.get("rows", {}) is Dictionary else {}
	var total := 0
	var chosen_count := 0
	for raw_id: Variant in (state.get("order", []) if state.get("order", []) is Array else []):
		var row: Dictionary = rows.get(str(raw_id), {}) if rows.get(str(raw_id), {}) is Dictionary else {}
		if row.is_empty():
			continue
		total += 1
		if bool(row.get("chosen", false)):
			chosen_count += 1
	return {"total": total, "chosenCount": chosen_count, "allChosen": total > 0 and chosen_count == total,
		"current": return_current(state), "canConfirm": total > 0 and chosen_count == total}


static func return_command(state: Dictionary) -> Dictionary:
	var summary := return_summary(state)
	if not bool(summary.get("canConfirm", false)):
		return _fail("air-return-incomplete", "请先为每架返航飞机选定基地或图外机场（14.2f-G）")
	var rows: Dictionary = state.get("rows", {}) if state.get("rows", {}) is Dictionary else {}
	var returns: Array = []
	for raw_id: Variant in (state.get("order", []) if state.get("order", []) is Array else []):
		var id := str(raw_id)
		var row: Dictionary = rows.get(id, {}) if rows.get(id, {}) is Dictionary else {}
		if row.is_empty():
			continue
		if bool(row.get("offMapBox", false)):
			returns.append({"aircraftId": id, "offMapBox": true})
		else:
			returns.append({"aircraftId": id, "baseHex": str(row.get("baseHex", ""))})
	return {"ok": true, "command": {"type": "air-mission-return", "returns": returns},
		"returns": returns}


static func _fail(code: String, message: String) -> Dictionary:
	return {"ok": false, "errorCode": code, "message": message}
