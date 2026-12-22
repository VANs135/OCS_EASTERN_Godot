extends RefCounted

## 第三冬作品层（L3）：dnieper_view.gd → UiView 适配器。
## 把本作对局投影适配为 L2 共享面板视图；只做字段映射、能力裁剪与命令回传（结构化 action），不复制共享控件或主题令牌。

const Profile := preload("res://works/third-winter/view/ui_profile.gd")
const Contract := preload("res://scripts/view/series_l2_ui/series_l2_contract.gd")
const RailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")

const POSTURE_LABELS := {"offensive": "进攻", "regrouping": "整补"}
const SIDE_LABELS := {"axis": "轴心", "soviet": "苏军"}
const REPLACEMENT_SEGMENT_LABELS := {
	"scheduled": "日程增援", "supply": "补给",
	"variable-replacements": "补员表", "rebuild-consolidate": "重建与整编",
}
const REPLACEMENT_STAGE_LABELS := {"ordinary": "常规", "closing": "收尾", "opening": "开局"}


static func build_profile() -> Dictionary:
	return Profile.build()


static func project(view: Dictionary, state: Dictionary, data: Dictionary = {}) -> Dictionary:
	var profile := Profile.build()
	var status: Dictionary = view.get("status", {}) if view.get("status") is Dictionary else {}
	var frame: Dictionary = view.get("frame", {}) if view.get("frame") is Dictionary else {}
	var action_rows: Array = view.get("actions", []) if view.get("actions") is Array else []
	var common := {
		"date": str(status.get("date", _state_date(state))),
		"turn": int(status.get("turn", state.get("turn", 1))),
		"phase": str(view.get("phaseId", state.get("cursor", {}).get("phase", ""))),
		"actor": str(view.get("actor", status.get("actor", ""))),
		"footer": {
			"date": str(status.get("date", _state_date(state))),
			"turn": int(status.get("turn", state.get("turn", 1))),
			"turns": int(status.get("turns", _total_turns(state))),
			"phase": str(view.get("phase", "")),
			"score": int(status.get("vp", 0)),
		},
		"hex": _hex_common(view, frame, state),
		"stacks": _stacks_common(view),
	}
	var modules := {
		"front_posture": _front_posture(profile, state, action_rows),
		"fortification": _fortification(profile, state, action_rows),
		"replacement": _replacement(profile, state, action_rows),
		"rail": _rail(profile, state, action_rows),
		"logistics": _logistics(profile, state, view),
		"offmap_air": _offmap_air(profile, state, action_rows),
		"weather_victory": _weather_victory(profile, state, status),
		"crossing": _crossing(profile, state, action_rows),
		"reserve_box": _reserve_box(profile, state, view),
		"airdrop": _airdrop(profile, state, action_rows),
	}
	return {"profile": profile, "common": common, "modules": modules}


static func _module(enabled: bool, fields: Dictionary) -> Dictionary:
	var model := fields.duplicate(true)
	model["enabled"] = enabled
	return model


static func _state_date(state: Dictionary) -> String:
	var when: Variant = state.get("when", {})
	if when is Dictionary:
		var date := str((when as Dictionary).get("date", ""))
		if date != "":
			return date
	var opening: Variant = state.get("opening", {})
	if opening is Dictionary:
		var dates: Variant = (opening as Dictionary).get("dates", [])
		if dates is Array and not (dates as Array).is_empty():
			return str((dates as Array)[0])
	return ""


static func _total_turns(state: Dictionary) -> int:
	if state.has("totalTurns"):
		return int(state.get("totalTurns", 0))
	var opening: Variant = state.get("opening", {})
	if opening is Dictionary:
		var dates: Variant = (opening as Dictionary).get("dates", [])
		if dates is Array and not (dates as Array).is_empty():
			return (dates as Array).size()
	return 0


static func _hex_common(view: Dictionary, frame: Dictionary, state: Dictionary) -> Dictionary:
	var info: Dictionary = frame.get("selectedHexInfo", {}) if frame.get("selectedHexInfo") is Dictionary else {}
	var hex_id := str(view.get("hex", "")) if view.get("hex") != null else ""
	var result := {"id": hex_id}
	for key: Variant in info:
		result[str(key)] = info[key]
	return result


static func _stacks_common(view: Dictionary) -> Array:
	var stacks := []
	for raw: Variant in view.get("stack", []):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var bits := []
		for key: String in ["strength", "actionRating", "mode"]:
			if row.get(key) != null and str(row[key]) != "":
				bits.append(str(row[key]))
		stacks.append({
			"id": str(row.get("id", row.get("unitId", ""))),
			"label": str(row.get("label", row.get("id", ""))),
			"hex": str(row.get("hex", "")),
			"summary": " · ".join(bits),
		})
	return stacks


## 从视图动作行抽取匹配的结构化动作，保持原顺序与原标签。
static func _options(action_rows: Array, predicate: Callable) -> Array:
	var options := []
	for raw: Variant in action_rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var actions: Array = row.get("actions", []) if row.get("actions") is Array else []
		if actions.size() != 1 or not (actions[0] is Dictionary):
			continue
		var action: Dictionary = actions[0]
		if not predicate.call(str(action.get("type", "")), action):
			continue
		options.append({"label": str(row.get("label", "执行")), "enabled": true, "action": action})
	return options


static func _front_posture(profile: Dictionary, state: Dictionary, action_rows: Array) -> Dictionary:
	var enabled := Contract.profile_enabled(profile, "front_posture")
	var by_front := {}
	for raw: Variant in action_rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var actions: Array = row.get("actions", []) if row.get("actions") is Array else []
		if actions.size() != 1 or not (actions[0] is Dictionary):
			continue
		var action: Dictionary = actions[0]
		if str(action.get("type", "")) != "change-campaign-front-posture":
			continue
		var number := int(action.get("front", 0))
		if not by_front.has(number):
			by_front[number] = []
		(by_front[number] as Array).append({"label": str(row.get("label", "")), "enabled": true,
			"action": action.duplicate(true)})
	var fronts := []
	var raw_fronts: Array = state.get("campaign", {}).get("fronts", []) if state.get("campaign", {}).get("fronts") is Array else []
	for raw: Variant in raw_fronts:
		if not raw is Dictionary:
			continue
		var front: Dictionary = raw
		var number := int(front.get("front", 0))
		var posture := str(front.get("posture", ""))
		var always: bool = front.get("alwaysOffensive", false) == true
		var badges := []
		if always:
			badges.append("全程进攻")
		var limit := str(front.get("maxOffensiveTurns", 9))
		var meta := "已持续 %d 回合" % int(front.get("turnsInPosture", 0))
		if posture == "offensive":
			meta += " · 上限 %s" % limit
		var options: Array = by_front.get(number, [])
		fronts.append({
			"id": "front-%d" % number,
			"title": "第 %d 方面军" % number,
			"subtitle": meta,
			"posture": posture,
			"postureLabel": str(POSTURE_LABELS.get(posture, posture)),
			"badges": badges,
			"options": options,
			"locked": always or options.is_empty(),
		})
	return _module(enabled, {"fronts": fronts})


static func _fortification(profile: Dictionary, state: Dictionary, action_rows: Array) -> Dictionary:
	var enabled := Contract.profile_enabled(profile, "fortification")
	var levels := {}
	var hedgehogs: Array = state.get("opening", {}).get("hedgehogs", []) if state.get("opening", {}).get("hedgehogs") is Array else []
	for raw: Variant in hedgehogs:
		if not raw is Dictionary:
			continue
		var level := int((raw as Dictionary).get("level", 1))
		var key := "Level %d" % level
		levels[key] = int(levels.get(key, 0)) + 1
	var entries := []
	for raw: Variant in action_rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var actions: Array = row.get("actions", []) if row.get("actions") is Array else []
		if actions.size() != 1 or not (actions[0] is Dictionary):
			continue
		var action: Dictionary = actions[0]
		if str(action.get("type", "")) != "work-campaign-hedgehog":
			continue
		entries.append({
			"id": str(row.get("key", "hedgehog:%d" % entries.size())),
			"hex": str(action.get("hex", "")),
			"label": str(row.get("label", "")),
			"options": [{"label": str(row.get("label", "")), "enabled": true, "action": action.duplicate(true)}],
		})
	return _module(enabled, {"levels": levels, "entries": entries,
		"summary": "当前盘面环形工事 %d 处" % hedgehogs.size() if not hedgehogs.is_empty() else ""})


static func _replacement(profile: Dictionary, state: Dictionary, action_rows: Array) -> Dictionary:
	var enabled := Contract.profile_enabled(profile, "replacement")
	var window: Dictionary = state.get("reinforcement", {}).get("window", {}) if state.get("reinforcement", {}).get("window") is Dictionary else {}
	var rows := []
	var segment := str(window.get("segment", ""))
	if segment != "":
		rows.append({"label": "结算段", "value": str(REPLACEMENT_SEGMENT_LABELS.get(segment, segment))})
	var stage := str(window.get("stage", ""))
	if stage != "":
		rows.append({"label": "增援阶段", "value": str(REPLACEMENT_STAGE_LABELS.get(stage, stage))})
	var phasing := str(window.get("phasing", ""))
	if phasing != "":
		rows.append({"label": "行动方", "value": str(SIDE_LABELS.get(phasing, phasing))})
	var award: Variant = window.get("replacementAward")
	if award is Dictionary:
		rows.append({"label": "补员奖励", "value": _replacement_award_text(award)})
	elif award != null and str(award) != "":
		rows.append({"label": "补员奖励", "value": str(award)})
	var options := _options(action_rows, func(kind: String, _action: Dictionary) -> bool:
		return kind.contains("replacement"))
	return _module(enabled, {"window": {"title": "补员结算", "rows": rows, "options": options}})


static func _replacement_award_text(award: Dictionary) -> String:
	if bool(award.get("skipped", false)):
		return "本回合跳过"
	var parts := []
	if bool(award.get("fixed", false)):
		parts.append("固定")
	var pax := int(award.get("pax", 0))
	if pax > 0:
		parts.append("Pax %d" % pax)
	var ally := int(award.get("ally", 0))
	if ally > 0:
		parts.append("盟军 Pax %d" % ally)
	var air := int(award.get("air", 0))
	if air > 0:
		parts.append("空军 %d" % air)
	var alert := int(award.get("alert", 0))
	if alert > 0:
		parts.append("Alert %d" % alert)
	var eq: Variant = award.get("eq", [])
	if eq is Array and not (eq as Array).is_empty():
		var eq_parts := []
		for raw: Variant in (eq as Array):
			eq_parts.append(str(raw))
		parts.append("Eq " + "/".join(eq_parts))
	if bool(award.get("special", false)):
		parts.append("特殊补员")
	return " · ".join(parts) if not parts.is_empty() else "无补员"


static func _rail(profile: Dictionary, state: Dictionary, action_rows: Array) -> Dictionary:
	var enabled := Contract.profile_enabled(profile, "rail")
	var turn := int(state.get("turn", 1))
	var rows := []
	for side: String in ["axis", "soviet"]:
		var cap := RailTransport.capacity(side, turn, state)
		var remaining := RailTransport.remaining(state, side, turn)
		if cap >= 0.0:
			rows.append({"label": "轴心运力" if side == "axis" else "苏军运力",
				"value": "%.1f / %.1f" % [remaining, cap]})
	var options := _options(action_rows, func(kind: String, _action: Dictionary) -> bool:
		return kind in ["load-campaign-rail", "move-campaign-rail", "unload-campaign-rail"])
	return _module(enabled, {"capacity": {"title": "铁路运力", "code": "回合 %d" % turn,
		"rows": rows, "options": options}})


static func _logistics(profile: Dictionary, state: Dictionary, view: Dictionary) -> Dictionary:
	var enabled := Contract.profile_enabled(profile, "logistics")
	var counters := []
	var dumps: Dictionary = state.get("opening", {}).get("dumps", {}) if state.get("opening", {}).get("dumps") is Dictionary else {}
	var tokens := {"axis": 0, "soviet": 0}
	var sites := {"axis": 0, "soviet": 0}
	for key: Variant in dumps:
		var dump: Variant = dumps[key]
		if not dump is Dictionary:
			continue
		var side := str((dump as Dictionary).get("side", ""))
		if side not in tokens:
			continue
		if str((dump as Dictionary).get("location", "")) != "on-map":
			continue
		tokens[side] = int(tokens[side]) + int((dump as Dictionary).get("tokens", 0))
		sites[side] = int(sites[side]) + 1
	counters.append({"id": "dumps-axis", "label": "轴心盘面补给堆", "value": "%dT / %d 处" % [tokens.axis, sites.axis]})
	counters.append({"id": "dumps-soviet", "label": "苏军盘面补给堆", "value": "%dT / %d 处" % [tokens.soviet, sites.soviet]})
	var pools: Dictionary = state.get("campaign", {}).get("replacementPools", {}) if state.get("campaign", {}).get("replacementPools") is Dictionary else {}
	for side: String in ["axis", "soviet"]:
		var pool: Dictionary = pools.get(side, {}) if pools.get(side) is Dictionary else {}
		var total := 0
		for key: String in ["pax", "allyPax", "eq4", "eq5", "air", "special"]:
			var raw_value: Variant = pool.get(key, 0)
			if typeof(raw_value) == TYPE_INT or typeof(raw_value) == TYPE_FLOAT:
				total += int(raw_value)
			elif raw_value is Array:
				total += (raw_value as Array).size()
		if total > 0:
			counters.append({"id": "repl-%s" % side, "label": "补员持有 · %s" % ("轴心" if side == "axis" else "苏军"),
				"value": str(total)})
	var reserve_balance: Dictionary = view.get("reserveMarkers", {}) if view.get("reserveMarkers") is Dictionary else {}
	for side: String in ["axis", "soviet"]:
		var entry: Dictionary = reserve_balance.get(side, {}) if reserve_balance.get(side) is Dictionary else {}
		if not entry.is_empty():
			counters.append({"id": "reserve-%s" % side,
				"label": "预备标记可用 · %s" % ("轴心" if side == "axis" else "苏军"),
				"value": "%d / %d" % [int(entry.get("available", 0)), int(entry.get("limit", 0))]})
	return _module(enabled, {"counters": counters})


static func _offmap_air(profile: Dictionary, state: Dictionary, action_rows: Array) -> Dictionary:
	var enabled := Contract.profile_enabled(profile, "offmap_air")
	var grouped := {"axis": [], "soviet": []}
	var pieces: Array = state.get("opening", {}).get("pieces", []) if state.get("opening", {}).get("pieces") is Array else []
	for raw: Variant in pieces:
		if not raw is Dictionary:
			continue
		var piece: Dictionary = raw
		if str(piece.get("kind", "")) != "aircraft":
			continue
		var location: Variant = piece.get("location")
		if not location is Dictionary or str((location as Dictionary).get("kind", "")) != "off-map-air":
			continue
		var side := str(piece.get("side", ""))
		if not grouped.has(side):
			continue
		(grouped[side] as Array).append({
			"id": str(piece.get("id", "")),
			"label": str(piece.get("definition", piece.get("id", ""))),
			"detail": "非激活" if piece.get("active") == false else "可用",
		})
	var boxes := []
	for side: String in ["axis", "soviet"]:
		if not (grouped[side] as Array).is_empty():
			boxes.append({"id": "offmap-%s" % side, "title": "离图空军 · %s" % ("轴心" if side == "axis" else "苏军"),
				"countText": "%d 架" % (grouped[side] as Array).size(), "counters": grouped[side]})
	var options := _options(action_rows, func(kind: String, _action: Dictionary) -> bool:
		return kind.contains("air-placement") or kind.contains("return-campaign-aircraft"))
	if not options.is_empty():
		boxes.append({"id": "offmap-actions", "title": "空军整备动作", "countText": "", "options": options})
	return _module(enabled, {"boxes": boxes})


static func _weather_victory(profile: Dictionary, state: Dictionary, status: Dictionary) -> Dictionary:
	var enabled := Contract.profile_enabled(profile, "weather_victory")
	var weather_state: Dictionary = state.get("weather", {}) if state.get("weather") is Dictionary else {}
	var total_turns := int(status.get("turns", _total_turns(state)))
	var rows := [
		{"label": "地面", "value": str(status.get("ground", weather_state.get("ground", "")))},
		{"label": "飞行", "value": str(status.get("flight", weather_state.get("flight", "")))},
		{"label": "回合", "value": "%d / %d" % [int(status.get("turn", state.get("turn", 1))), total_turns]},
	]
	var bridgehead: Dictionary = status.get("bridgehead", {}) if status.get("bridgehead") is Dictionary else {}
	if not bridgehead.is_empty():
		rows.append({"label": "桥头堡", "value": "%d / %d" % [int(bridgehead.get("remaining", 0)),
			int(bridgehead.get("limit", 0))]})
	var vp: Dictionary = state.get("campaign", {}).get("vp", {}) if state.get("campaign", {}).get("vp") is Dictionary else {}
	var score := int(status.get("vp", vp.get("score", 0)))
	var bands := []
	for raw: Variant in vp.get("bands", []):
		if not raw is Dictionary:
			continue
		var band: Dictionary = raw
		var bounds: Array = band.get("net", []) if band.get("net") is Array else []
		var active := bounds.size() == 2 and score >= int(bounds[0]) and score <= int(bounds[1])
		bands.append({"range": "%s–%s" % [str(bounds[0]) if bounds.size() > 0 else "",
			str(bounds[1]) if bounds.size() > 1 else ""], "label": str(band.get("label", "")), "active": active})
	return _module(enabled, {
		"weather": {"title": "天气与桥头", "rows": rows},
		"victory": {"scoreText": str(score), "rows": [], "bands": bands,
			"status": str(state.get("victory", "")) if state.get("victory") != null else ""},
	})


static func _crossing(profile: Dictionary, state: Dictionary, action_rows: Array) -> Dictionary:
	var enabled := Contract.profile_enabled(profile, "crossing")
	var entries := []
	for raw: Variant in action_rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var actions: Array = row.get("actions", []) if row.get("actions") is Array else []
		if actions.size() != 1 or not (actions[0] is Dictionary):
			continue
		var action: Dictionary = actions[0]
		var kind := str(action.get("type", ""))
		if not (kind.contains("ferry") or kind.contains("bridge") or kind.contains("volga")):
			continue
		entries.append({
			"id": str(row.get("key", "crossing:%d" % entries.size())),
			"title": str(row.get("label", "")),
			"subtitle": str(action.get("hex", "")),
			"state": "可执行",
			"options": [{"label": str(row.get("label", "")), "enabled": true, "action": action.duplicate(true)}],
		})
	return _module(enabled, {"entries": entries})


static func _reserve_box(profile: Dictionary, state: Dictionary, view: Dictionary) -> Dictionary:
	var enabled := Contract.profile_enabled(profile, "reserve_box")
	var boxes := []
	var balance: Dictionary = view.get("reserveMarkers", {}) if view.get("reserveMarkers") is Dictionary else {}
	for side: String in ["axis", "soviet"]:
		var entry: Dictionary = balance.get(side, {}) if balance.get(side) is Dictionary else {}
		if entry.is_empty():
			continue
		var items := []
		for index: int in range(int(entry.get("used", 0)), int(entry.get("limit", 0))):
			var label := "预备标记 %d" % (index + 1)
			items.append({"id": "reserve-%s-%d" % [side, index + 1], "label": label, "state": "可用"})
		boxes.append({"id": "reserve-%s" % side,
			"title": "预备标记 · %s" % ("轴心" if side == "axis" else "苏军"),
			"countText": "%d / %d" % [int(entry.get("available", 0)), int(entry.get("limit", 0))],
			"subtitle": "已用 %d 枚" % int(entry.get("used", 0)), "items": items})
	var rvgk: Dictionary = view.get("rvgkBoxes", {}) if view.get("rvgkBoxes") is Dictionary else {}
	if rvgk.get("hidden", false) != true and rvgk.get("boxes") is Dictionary:
		var raw_boxes: Dictionary = rvgk.get("boxes")
		for box_id: Variant in raw_boxes:
			if not raw_boxes[box_id] is Dictionary:
				continue
			var box: Dictionary = raw_boxes[box_id]
			if box.get("hidden", false) == true:
				continue
			var items := []
			for key: String in ["ready", "rebuilding"]:
				for raw: Variant in box.get(key, []):
					if raw is Dictionary:
						items.append({"id": str((raw as Dictionary).get("unitId", "")),
							"label": str((raw as Dictionary).get("name", (raw as Dictionary).get("unitId", ""))),
							"state": "就绪" if key == "ready" else "重建中"})
			boxes.append({"id": "rvgk-%s" % str(box_id),
				"title": "方面军预备队盒 %s" % str(box_id),
				"countText": "%d 枚" % items.size(), "items": items})
	return _module(enabled, {"boxes": boxes})


static func _airdrop(profile: Dictionary, state: Dictionary, action_rows: Array) -> Dictionary:
	var enabled := Contract.profile_enabled(profile, "airdrop")
	var plans := []
	var plan: Variant = state.get("campaignDropPlan", state.get("opening", {}).get("dropPlan", null))
	if plan is Dictionary and not (plan as Dictionary).is_empty():
		plans.append({"id": "drop-plan",
			"title": str((plan as Dictionary).get("unitId", "空投计划")),
			"subtitle": "目标格 %s" % str((plan as Dictionary).get("target", "")),
			"status": "待执行" if int((plan as Dictionary).get("turn", 0)) > 0 else "初设规划",
			"options": []})
	var options := _options(action_rows, func(kind: String, _action: Dictionary) -> bool:
		return kind.contains("air-drop") or kind.contains("drop-plan"))
	if not options.is_empty():
		plans.append({"id": "drop-actions", "title": "空投指令", "status": "", "options": options})
	return _module(enabled, {"plans": plans})