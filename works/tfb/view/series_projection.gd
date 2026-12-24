extends RefCounted

## TFB 作品层（L3）：把本作会话状态投影为东线共用专规集（L2）的 UiView。
## 只做字段适配与能力声明，不渲染控件；命令暂未接入运行时的按钮一律压暗并给出拒绝原因。

const Contract := preload("res://scripts/view/series_l2_ui/series_l2_contract.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Profile := preload("res://works/tfb/view/ui_profile.gd")

const ROOT := "res://works/tfb/scenarios/"
const SIDE_LABELS := {"axis": "德军", "soviet": "苏军"}
const POSTURE_LABELS := {"offensive": "进攻", "regrouping": "整编"}
const WEATHER_LABELS := {"dry": "干燥", "mud": "泥泞", "freeze": "冻结", "deep-freeze": "深冻",
	"normal": "正常飞行", "limited": "有限飞行", "none": "禁飞"}
const NO_COMMAND := "本作会话暂未接入该专规命令"


static func build_profile() -> Dictionary:
	return Profile.build()


static func project(view: Dictionary, state: Dictionary, _game: Dictionary = {}) -> Dictionary:
	var profile := build_profile()
	var scenario_id := str(state.get("scenarioId", view.get("scenarioId", "")))
	var meta := _doc(scenario_id, "meta.json")
	var setup := _doc(scenario_id, "setup.json")
	var runtime := _doc(scenario_id, "runtime.json")
	var objectives := _doc(scenario_id, "objectives.json")
	var base := ROOT + scenario_id + "/"
	var phase := str(view.get("phase", state.get("kind", "")))
	var actor := str(view.get("actor", ""))
	var modules := {
		"front_posture": _module(Contract.profile_enabled(profile, "front_posture"),
			_front_posture(state, runtime)),
		"fortification": _module(Contract.profile_enabled(profile, "fortification"),
			_fortification(setup, state)),
		"replacement": _module(Contract.profile_enabled(profile, "replacement"),
			_replacement(state, meta, view)),
		"rail": _module(Contract.profile_enabled(profile, "rail"),
			_rail(setup)),
		"logistics": _module(Contract.profile_enabled(profile, "logistics"),
			_logistics(state)),
		"offmap_air": _module(Contract.profile_enabled(profile, "offmap_air"),
			_offmap_air(state)),
		"weather_victory": _module(Contract.profile_enabled(profile, "weather_victory"),
			_weather_victory(state, objectives, meta)),
		"crossing": _module(Contract.profile_enabled(profile, "crossing"), {"entries": []}),
		"reserve_box": _module(Contract.profile_enabled(profile, "reserve_box"),
			_reserve_box(meta)),
		"airdrop": _module(Contract.profile_enabled(profile, "airdrop"), {"plans": []}),
	}
	return {
		"workId": str(profile.get("workId", "")),
		"scenarioId": scenario_id,
		"common": {
			"date": str(view.get("date", state.get("date", ""))),
			"turn": int(view.get("turn", state.get("turn", 1))),
			"phase": phase,
			"actor": actor,
			"footer": {"turns": int(meta.get("turns", 0)), "start": str(meta.get("start", "")),
				"end": str(meta.get("end", "")), "source": base},
			"hex": {"id": ""},
			"stacks": [],
		},
		"modules": modules,
	}


static func _module(enabled: bool, fields: Dictionary) -> Dictionary:
	var model := fields.duplicate(true)
	model["enabled"] = enabled
	return model


static func _doc(scenario_id: String, file: String) -> Dictionary:
	if scenario_id.is_empty():
		return {}
	var parsed := JsonFile.read(ROOT + scenario_id + "/" + file)
	if not parsed.ok:
		return {}
	var doc: Variant = parsed.value.document
	return doc if doc is Dictionary else {}


static func _front_posture(state: Dictionary, runtime: Dictionary) -> Dictionary:
	var fronts := []
	var hq := str(runtime.get("frontHq", ""))
	var posture := str(runtime.get("frontPosture", ""))
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	var soviet_reinforcement := str(cursor.get("phase", "")) == "reinforcement" \
		and str(cursor.get("phasing", "")) == "soviet"
	var barrage := _front_barrage_projection(state, runtime)
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if hq == "" or str(unit.get("ref", "")) != hq:
			continue
		posture = str(unit.get("posture", posture))
		var turns := int(unit.get("turnsInPosture", runtime.get("frontPostureTurns", 0)))
		fronts.append(_front_card(str(unit.get("id", "front-hq")), hq,
			str(SIDE_LABELS.get(str(unit.get("side", "")), "")), posture, turns, soviet_reinforcement))
	if fronts.is_empty() and posture != "":
		var turns := int(runtime.get("frontPostureTurns", 0))
		fronts.append(_front_card("front", hq if hq != "" else "方面军", "", posture, turns,
			soviet_reinforcement))
	if bool(barrage.get("available", false)) and not fronts.is_empty() and fronts[0] is Dictionary:
		var badge := str(barrage.get("badge", ""))
		if badge != "":
			((fronts[0] as Dictionary).get("badges", []) as Array).append(badge)
	return {"fronts": fronts, "barrage": barrage}


static func _front_barrage_projection(state: Dictionary, runtime: Dictionary) -> Dictionary:
	var cfg: Variant = runtime.get("barrageMarker", {})
	if not (cfg is Dictionary) or not bool((cfg as Dictionary).get("available", false)):
		return {"available": false}
	var ledger: Variant = state.get("frontBarrage", {})
	if not (ledger is Dictionary):
		return {"available": false}
	var ready := bool((ledger as Dictionary).get("ready", false))
	var placed := str((ledger as Dictionary).get("placedHex", ""))
	var ready_turn := int((ledger as Dictionary).get("readyTurn", 1))
	var badge := "弹幕 %s" % placed if placed != "" else (
		"弹幕就绪" if ready else "弹幕第 %d 回合就绪" % ready_turn)
	return {"available": true, "ready": ready, "placedHex": placed, "readyTurn": ready_turn,
		"firedTargets": (ledger as Dictionary).get("firedTargets", []),
		"usedUnits": (ledger as Dictionary).get("usedUnits", []), "badge": badge}


static func _front_card(id: String, title: String, subtitle: String, posture: String,
		turns: int, soviet_reinforcement: bool) -> Dictionary:
	var label := str(POSTURE_LABELS.get(posture, posture))
	var target := "regrouping" if posture == "offensive" else "offensive"
	var can_switch := soviet_reinforcement and turns >= 3
	var badges := []
	if posture == "offensive" and turns >= 9:
		badges.append("须转整编")
	var option := {
		"label": "转" + str(POSTURE_LABELS.get(target, target)),
		"action": {"type": "front-posture", "posture": target},
		"enabled": can_switch,
		"tooltip": "切换为%s姿态" % str(POSTURE_LABELS.get(target, target)) if can_switch \
			else "须在苏方增援阶段且当前姿态满 3 回合",
		"disabledReason": "" if can_switch else "须在苏方增援阶段且当前姿态满 3 回合",
	}
	return {"id": id, "title": title, "posture": posture, "postureLabel": label,
		"subtitle": subtitle, "turnsInPosture": turns,
		"limitText": "%s第 %d 回合" % [label, turns], "badges": badges,
		"options": [option], "locked": false}


static func _fortification(setup: Dictionary, state: Dictionary) -> Dictionary:
	var features: Dictionary = setup.get("features", {}) if setup.get("features") is Dictionary else {}
	var levels := {}
	var total := 0
	for key: String in ["axis_hogs_level2", "hogs_level2", "axis_hogs_level1", "hogs_level1"]:
		var count := (features.get(key, []) as Array).size() if features.get(key) is Array else 0
		if count > 0:
			levels[key] = count
			total += count
	var entries := []
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var ready: Dictionary = state.get("garrisonReady", {}) if state.get("garrisonReady") is Dictionary else {}
	var playing := str(state.get("kind", "")) == "playing"
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if unit.get("garrison", false) != true:
			continue
		var name := str(unit.get("ref", raw_id)).replace("Ge ", "").replace(" Garrison", "")
		if unit.get("garrisonActive", false) == true:
			entries.append({"label": "%s 守备队 · 已激活" % name, "options": []})
			continue
		var can: bool = playing and bool(ready.get(str(raw_id), false))
		entries.append({"label": "%s 守备队 · 未激活" % name, "options": [{
			"label": "激活",
			"action": {"type": "activate-garrison", "unitId": str(raw_id)},
			"enabled": can,
			"tooltip": "激活守备队",
			"disabledReason": "" if can else "苏军战斗单位距城市 2 格内时可激活"}]})
	return {"levels": levels, "summary": ("环形工事 %d 处" % total) if total > 0 else "",
		"entries": entries}


static func _replacement(state: Dictionary, meta: Dictionary, view: Dictionary) -> Dictionary:
	var rows := []
	var replacements: Dictionary = state.get("replacements", {}) if state.get("replacements") is Dictionary else {}
	for side: Variant in replacements.keys():
		var entry: Variant = replacements[side]
		if entry is Dictionary:
			var parts: Array = []
			for key: Variant in (entry as Dictionary).keys():
				parts.append("%s %s" % [str(key), str((entry as Dictionary)[key])])
			rows.append({"label": str(SIDE_LABELS.get(str(side), str(side))), "value": " · ".join(parts)})
	var options := []
	var lines := []
	var alert_pools: Variant = state.get("alertPools", {})
	if alert_pools is Dictionary and not (alert_pools as Dictionary).is_empty():
		var parts: Array = []
		var pool_labels := {"pg_ag": "AG/PG", "flak": "Flak", "infantry": "步兵骑兵"}
		for key: String in ["pg_ag", "flak", "infantry"]:
			if not (alert_pools as Dictionary).has(key):
				continue
			var counts: Variant = (alert_pools as Dictionary)[key]
			if not counts is Dictionary:
				continue
			var total_left := 0
			for raw_ref: Variant in (counts as Dictionary).keys():
				total_left += int((counts as Dictionary)[raw_ref])
			parts.append("%s %d" % [str(pool_labels.get(key, key)), total_left])
		if not parts.is_empty():
			rows.append({"label": "Alert 池剩余", "value": " · ".join(parts)})
	var config: Dictionary = state.get("axisReinforcementConfig", {}) \
		if state.get("axisReinforcementConfig") is Dictionary else {}
	if not config.is_empty():
		var turn := int(state.get("turn", 1))
		var raw_status: Variant = state.get("axisReinforcement", {})
		var status: Dictionary = raw_status if raw_status is Dictionary \
			and int((raw_status as Dictionary).get("turn", -1)) == turn else {"sp": 0, "alerts": 0, "draws": []}
		var need_sp := int(config.get("sp", 0))
		var need_alert := int(config.get("alertDraws", 0))
		var placed_sp := int(status.get("sp", 0))
		var drawn_alerts := int(status.get("alerts", 0))
		rows.append({"label": "轴心增援",
			"value": "SP %d/%d · Alert %d/%d" % [placed_sp, need_sp, drawn_alerts, need_alert]})
		var draws: Array = status.get("draws", []) if status.get("draws") is Array else []
		for raw_draw: Variant in draws:
			if raw_draw is Dictionary:
				var draw: Dictionary = raw_draw
				rows.append({"label": "Alert 抽取",
					"value": "%s → %s" % [str(draw.get("item", "")), str(draw.get("hex", ""))]})
		if str(view.get("phase", "")) == "reinforcement" and str(view.get("actor", "")) == "axis":
			var hqs: Array = state.get("axisReinforcementHqs", []) \
				if state.get("axisReinforcementHqs") is Array else []
			var left_sp := maxi(0, need_sp - placed_sp)
			var left_alert := maxi(0, need_alert - drawn_alerts)
			if (left_sp > 0 or left_alert > 0) and hqs.is_empty():
				lines.append("轴心增援：没有处于追溯补给中的 HQ，无法放置")
			for raw_hex: Variant in hqs:
				var hex := str(raw_hex)
				if left_sp >= 1:
					options.append({"label": "1 SP·%s" % hex, "action": {
						"type": "tfb-reinforce-sp", "hex": hex, "sp": 1}})
				if left_sp >= 2:
					options.append({"label": "2 SP·%s" % hex, "action": {
						"type": "tfb-reinforce-sp", "hex": hex, "sp": 2}})
				if left_alert > 0:
					options.append({"label": "抽 Alert·%s" % hex, "action": {
						"type": "tfb-reinforce-alert", "hex": hex}})
	if meta.get("no_replacements", false) == true:
		lines.append("本剧本禁止补员")
	elif meta.has("variable_repls"):
		var raw: Variant = meta.get("variable_repls")
		if raw is Dictionary:
			for side: Variant in (raw as Dictionary).keys():
				lines.append("%s：%s" % [str(SIDE_LABELS.get(str(side), str(side))), str((raw as Dictionary)[side])])
		elif raw is String or raw is Array:
			lines.append(str(raw))
	return {"window": {"title": "补员与增援", "rows": rows, "lines": lines, "options": options}}


static func _rail(setup: Dictionary) -> Dictionary:
	var supply: Dictionary = setup.get("supply", {}) if setup.get("supply") is Dictionary else {}
	var rows := []
	for pair: Array in [["axis_railheads", "德军铁路头"], ["soviet_railheads", "苏军铁路头"]]:
		var list: Array = supply.get(pair[0], []) if supply.get(pair[0]) is Array else []
		if not list.is_empty():
			rows.append({"label": pair[1], "value": "%d（%s）" % [list.size(), "、".join(list)]})
	return {"capacity": {"title": "铁路与补给源", "rows": rows, "options": []}}


static func _logistics(state: Dictionary) -> Dictionary:
	var counters := []
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	var axis_tokens := 0
	var soviet_tokens := 0
	for raw: Variant in dumps.values():
		if raw is Dictionary:
			var entry: Dictionary = raw
			var tokens := int(entry.get("tokens", 0))
			if str(entry.get("side", "")) == "axis":
				axis_tokens += tokens
			else:
				soviet_tokens += tokens
	counters.append({"id": "axis-dumps", "label": "德军盘面补给（吨）", "value": str(axis_tokens)})
	counters.append({"id": "soviet-dumps", "label": "苏军盘面补给（吨）", "value": str(soviet_tokens)})
	var offmap: Dictionary = state.get("offMap", {}) if state.get("offMap") is Dictionary else {}
	var offmap_air: Array = state.get("airOffMap", []) if state.get("airOffMap") is Array else []
	counters.append({"id": "offmap", "label": "图外盒条目", "value": str(offmap.size() + offmap_air.size())})
	return {"counters": counters}


static func _offmap_air(state: Dictionary) -> Dictionary:
	var boxes := []
	var raw_list: Variant = state.get("airOffMap", [])
	if not raw_list is Array:
		return {"boxes": boxes, "options": []}
	var by_side := {}
	for raw: Variant in (raw_list as Array):
		if not raw is Dictionary:
			continue
		var plane: Dictionary = raw
		var side := str(plane.get("side", ""))
		if not by_side.has(side):
			by_side[side] = []
		(by_side[side] as Array).append({"id": str(plane.get("id", "")),
			"label": str(plane.get("ref", plane.get("id", ""))), "detail": "图外"})
	for side: Variant in by_side.keys():
		var items: Array = by_side[side]
		boxes.append({"id": str(side), "title": str(SIDE_LABELS.get(str(side), str(side))),
			"countText": str(items.size()), "counters": items, "options": []})
	return {"boxes": boxes, "options": []}


static func _weather_victory(state: Dictionary, objectives: Dictionary, meta: Dictionary) -> Dictionary:
	var weather: Variant = state.get("weather", {})
	var rows := []
	if weather is Dictionary:
		var w: Dictionary = weather
		for pair: Array in [["ground", "地面"], ["flight", "飞行"], ["ice", "冰面"]]:
			var key: String = pair[0]
			if not w.has(key):
				continue
			var value: Variant = w[key]
			if key == "ice":
				rows.append({"label": pair[1], "value": "已冻结" if value == true else "未冻结"})
			else:
				rows.append({"label": pair[1], "value": str(WEATHER_LABELS.get(str(value), str(value)))})
	var victory := {}
	var outcome := str(state.get("outcome", ""))
	var saved: Dictionary = state.get("victory", {}) if state.get("victory") is Dictionary else {}
	var active_winner := outcome if outcome != "" else str(saved.get("winner", ""))
	var terminal: Dictionary = objectives.get("terminal", {}) if objectives.get("terminal") is Dictionary else {}
	if not terminal.is_empty():
		var bands := []
		var raw_bands: Variant = terminal.get("bands", [])
		if raw_bands is Array:
			for raw: Variant in (raw_bands as Array):
				if raw is Dictionary:
					var band: Dictionary = raw
					bands.append({"range": "", "label": "%s：%s" % [
						str(SIDE_LABELS.get(str(band.get("winner", "")), str(band.get("winner", "平局")))),
						str(band.get("label", ""))],
						"active": str(band.get("winner", "")) == active_winner})
		victory = {"scoreText": _score_text(saved), "bands": bands, "rows": _score_rows(saved), "options": []}
	if outcome != "":
		victory["status"] = "对局结束：" + _outcome_label(outcome)
	elif bool(state.get("ended", false)):
		victory["status"] = "剧本结束（共 %d 回合）" % int(meta.get("turns", 0))
	return {"weather": {"title": "天气与状态", "rows": rows, "options": []}, "victory": victory}


static func _vp_text(value: float) -> String:
	if absf(value - roundf(value)) < 0.001:
		return str(int(roundf(value)))
	return "%.1f" % value


static func _outcome_label(winner: String) -> String:
	if winner == "" or winner == "draw":
		return "平局"
	return "%s胜利" % str(SIDE_LABELS.get(winner, winner))


static func _score_text(saved: Dictionary) -> String:
	if not saved.has("sovietVP") or not saved.has("axisVP"):
		return ""
	var soviet_vp := float(saved.sovietVP)
	var axis_vp := float(saved.axisVP)
	var net := float(saved.get("netVP", soviet_vp - axis_vp))
	var sign := "+" if net > 0.0 else ""
	return "苏军 %s : 德军 %s（净 %s%s）" % [_vp_text(soviet_vp), _vp_text(axis_vp), sign, _vp_text(net)]


static func _score_rows(saved: Dictionary) -> Array:
	var facts: Dictionary = saved.get("facts", {}) if saved.get("facts") is Dictionary else {}
	if facts.is_empty():
		return []
	if facts.has("cityVP"):
		var cities: Dictionary = facts.get("cities", {}) if facts.get("cities") is Dictionary else {}
		var rows := []
		for pair: Array in [["kovel", "苏军·Kovel"], ["lutsk", "苏军·Lutsk"], ["chelm", "苏军·Chelm"]]:
			var held: bool = cities.get(pair[0], false) == true
			rows.append({"label": pair[1], "value": "已占领 / 1 VP" if held else "未占领 / 0 VP"})
		var rail_axis: bool = facts.get("railAxisControl", true) == true
		rows.append({"label": "轴心·双线铁路控制",
			"value": "轴心控制 / -1 VP" if rail_axis else "未控制 / 0 VP"})
		var west: bool = facts.get("sovietWestOfBug", false) == true
		rows.append({"label": "苏军·Bug 河以西",
			"value": "有苏军 / +1 VP" if west else "无苏军 / -1 VP"})
		return rows
	var air := int(facts.get("germanAirStepsLost", 0))
	var regiment := int(facts.get("germanRegimentStepsLost", 0))
	var partisans := int(facts.get("partisansDestroyed", 0))
	var cavalry := int(facts.get("cavalryDivisionsDestroyed", 0))
	var captured := bool(facts.get("gorodokSovietControlled", false))
	var trace := bool(facts.get("gorodokAxisTrace", false))
	var axis_city := not captured and trace
	var partisan_vp := float(int(floor(float(partisans) / 2.0))) * 0.5
	return [
		{"label": "苏军·德军空军步损", "value": "%d 步 / %s VP" % [air, _vp_text(float(air) * 0.5)]},
		{"label": "苏军·德军团级步损", "value": "%d 步 / %s VP" % [regiment, _vp_text(float(regiment) * 0.5)]},
		{"label": "苏军·Gorodok", "value": "未达成 / 0 VP" if axis_city else "占领或断补 / 1 VP"},
		{"label": "德军·Gorodok", "value": "处于 trace supply / 1 VP" if axis_city else "未满足 / 0 VP"},
		{"label": "德军·游击队每 2 个", "value": "%d 个 / %s VP" % [partisans, _vp_text(partisan_vp)]},
		{"label": "德军·苏联骑兵师", "value": "%d 个 / %s VP" % [cavalry, _vp_text(float(cavalry) * 0.5)]},
	]


static func _reserve_box(meta: Dictionary) -> Dictionary:
	var boxes := []
	var raw: Variant = meta.get("reserve_markers_raw", null)
	if raw == null:
		raw = meta.get("reserve_markers", null)
	if raw is Dictionary:
		for side: Variant in (raw as Dictionary).keys():
			var box := {"id": str(side), "title": str(SIDE_LABELS.get(str(side), str(side))),
				"countText": str((raw as Dictionary)[side]), "items": []}
			boxes.append(box)
	elif raw is String or raw is int or raw is float:
		boxes.append({"id": "all", "title": "预备标记", "countText": str(raw), "items": []})
		return {"boxes": boxes}
	else:
		var axis_raw: Variant = meta.get("reserve_markers_axis", null)
		var soviet_raw: Variant = meta.get("reserve_markers_soviet", null)
		if soviet_raw != null:
			boxes.append({"id": "soviet", "title": "苏军预备标记", "countText": str(soviet_raw), "items": []})
		if axis_raw != null:
			boxes.append({"id": "axis", "title": "德军预备标记", "countText": str(axis_raw), "items": []})
		elif raw != null:
			boxes.append({"id": "all", "title": "预备标记", "countText": str(raw), "items": []})
	return {"boxes": boxes}