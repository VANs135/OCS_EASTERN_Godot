extends RefCounted

## 克里米亚作品层（L3）：把本作会话状态投影为东线共用专规集（L2）的 UiView。
## 只做字段适配与能力声明，不渲染控件；未接入运行时的能力不显示空按钮。

const Contract := preload("res://scripts/view/series_l2_ui/series_l2_contract.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Profile := preload("res://works/crimea/view/ui_profile.gd")
const Rebuild := preload("res://works/crimea/rules/rebuild.gd")
const Tables := preload("res://works/crimea/rules/reinforcement_tables.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const StandardContext := preload("res://scripts/rules/series/standard_context.gd")
const Match := preload("res://works/crimea/runtime/match.gd")
const Ports := preload("res://works/crimea/rules/ports.gd")
const Convoy := preload("res://works/crimea/rules/convoy.gd")
const NavalPorts := preload("res://scripts/rules/series/naval/ports.gd")
const SeaCap := preload("res://works/crimea/rules/sea_cap.gd")
const FourthUkrainian := preload("res://works/crimea/rules/fourth_ukrainian.gd")
const OdessaBox := preload("res://works/crimea/rules/odessa_box.gd")
const Restricted := preload("res://works/crimea/rules/restricted.gd")

const ROOT := "res://works/crimea/scenarios/"
static var _unit_profiles: Dictionary = {}
static var _unit_profiles_loaded := false
const SIDE_LABELS := {"axis": "轴心", "soviet": "苏军", "draw": "平局"}
const WEATHER_LABELS := {"dry": "干燥", "mud": "泥泞", "freeze": "冻结",
	"normal": "正常飞行", "limited": "有限飞行",
	"fall": "冻结轨", "spring": "解冻轨", "inactive": "未启用"}
const RAIL_LABELS := {"soviet_crimea_sp": "苏军 克里米亚（SP）",
	"soviet_taman_sp": "苏军 塔曼（SP）", "axis_t": "轴心（T）"}
const REPLACEMENT_LABELS := {"pax": "Pax", "eq": "Eq", "air": "Air"}
const BOX_LABELS := {"novorossiysk": "Novorossiysk Box", "constanta": "Constanta Box",
	"odessa": "Odessa Holding Box"}


static func build_profile() -> Dictionary:
	return Profile.build()


static func project(view: Dictionary, state: Dictionary, game: Dictionary = {}) -> Dictionary:
	var profile := build_profile()
	var scenario_id := str(state.get("scenarioId", view.get("scenarioId", "")))
	var data := _doc(scenario_id, "data.json")
	var meta: Dictionary = data.get("meta", {}) if data.get("meta") is Dictionary else {}
	## 01/06/07 的预备标记与铁路运力只在 setup.meta 中；顶层同名键优先。
	var setup_meta: Dictionary = _setup_meta(data)
	if not setup_meta.is_empty():
		var merged: Dictionary = setup_meta.duplicate(true)
		for key: Variant in meta.keys():
			merged[key] = meta[key]
		meta = merged
	var phase := str(view.get("phase", state.get("kind", "")))
	var actor := str(view.get("actor", ""))
	var continuation: Variant = state.get("continuation", {})
	var cont_data: Variant = data.get("continuation", {})
	var footer_end := str(meta.get("end", ""))
	var footer_turns := int(meta.get("turns", 0))
	if continuation is Dictionary and bool((continuation as Dictionary).get("announced", false)) \
			and cont_data is Dictionary and not (cont_data as Dictionary).is_empty():
		footer_end = str((cont_data as Dictionary).get("end_date", footer_end))
		footer_turns = int((cont_data as Dictionary).get("total_turns", footer_turns))
	var modules := {
		"front_posture": _module(Contract.profile_enabled(profile, "front_posture"), {"fronts": []}),
		"fortification": _module(Contract.profile_enabled(profile, "fortification"),
			_fortification(state)),
		"replacement": _module(Contract.profile_enabled(profile, "replacement"),
			_replacement(state, data, meta, phase, actor, game)),
		"rail": _module(Contract.profile_enabled(profile, "rail"), _rail(meta, state)),
		"logistics": _module(Contract.profile_enabled(profile, "logistics"),
			_logistics(state)),
		"offmap_air": _module(Contract.profile_enabled(profile, "offmap_air"),
			_offmap_air(state)),
		"weather_victory": _module(Contract.profile_enabled(profile, "weather_victory"),
			_weather_victory(state, data, game, phase, actor)),
		"crossing": _module(Contract.profile_enabled(profile, "crossing"),
			_crossing(meta, state, game, phase, actor)),
		"reserve_box": _module(Contract.profile_enabled(profile, "reserve_box"),
			_reserve_box(meta, state)),
		"airdrop": _module(Contract.profile_enabled(profile, "airdrop"), {"plans": []}),
		"conditional_arrivals": _module(
			Contract.profile_enabled(profile, "conditional_arrivals") and FourthUkrainian.has_flow(data),
			_fourth_ukrainian(state, data, phase, actor)),
	}
	return {
		"workId": str(profile.get("workId", "")),
		"scenarioId": scenario_id,
		"common": {
			"date": str(view.get("date", state.get("date", ""))),
			"turn": int(view.get("turn", state.get("turn", 1))),
			"phase": phase,
			"actor": actor,
			"footer": {"start": str(meta.get("start", "")), "end": footer_end,
				"turns": footer_turns, "maps": str(meta.get("maps", ""))},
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


static func _setup_meta(data: Dictionary) -> Dictionary:
	var setup: Variant = data.get("setup", null)
	if setup is Dictionary and (setup as Dictionary).get("meta") is Dictionary:
		return (setup as Dictionary)["meta"]
	return {}


static func _fortification(state: Dictionary) -> Dictionary:
	var levels := {}
	var raw: Variant = state.get("markers", [])
	if raw is Array:
		for item: Variant in (raw as Array):
			if not item is Dictionary:
				continue
			var ref := str((item as Dictionary).get("ref", ""))
			var lower := ref.to_lower()
			if lower.contains("hedgehog") or lower.contains("ring"):
				levels[ref] = int(levels.get(ref, 0)) + 1
	return {"levels": levels, "summary": "", "entries": []}


static func _replacement(state: Dictionary, data: Dictionary, meta: Dictionary,
		phase: String, actor: String, game: Dictionary = {}) -> Dictionary:
	var rows := []
	var lines := []
	var options := []
	if meta.get("no_replacements", false) == true:
		lines.append("本剧本禁止补员")
	if meta.get("no_rebuilds", false) == true:
		lines.append("本剧本禁止重建")
	var raw: Variant = state.get("replacements", {})
	if raw is Dictionary:
		for side: Variant in (raw as Dictionary).keys():
			var entry: Variant = (raw as Dictionary)[side]
			if entry is Dictionary:
				var parts: Array = []
				for key: Variant in (entry as Dictionary).keys():
					var raw_value: Variant = (entry as Dictionary)[key]
					if str(key) == "eq":
						var eq_values: Array = []
						if raw_value is Array:
							for raw_eq: Variant in (raw_value as Array):
								if raw_eq is int or raw_eq is float:
									eq_values.append(int(raw_eq))
						for eq_value: int in eq_values:
							parts.append("Eq(%d)" % eq_value)
						continue
					if str(key) == "special":
						var special_amount := int(raw_value) \
							if raw_value is int or raw_value is float else 0
						if special_amount > 0:
							parts.append("特殊重建×%d" % special_amount)
						continue
					var amount := int(raw_value) \
						if raw_value is int or raw_value is float else 0
					if amount <= 0:
						continue
					parts.append("%s %d" % [str(REPLACEMENT_LABELS.get(str(key), str(key))), amount])
				if not parts.is_empty():
					rows.append({"label": str(SIDE_LABELS.get(str(side), str(side))), "value": " · ".join(parts)})
	var tables_raw: Variant = state.get("reinforcementTables", {})
	if tables_raw is Dictionary and (tables_raw as Dictionary).get("enabled", false) == true:
		var tables: Dictionary = tables_raw
		var turn := int(state.get("turn", 1))
		var window_open := str(state.get("outcome", "")) == ""
		var skip_first := bool(tables.get("skipFirstTurn", false)) and turn <= 1
		if skip_first:
			lines.append("首回合不掷补给表与补员表")
		elif actor in ["axis", "soviet"]:
			var key := "%d:%s" % [turn, actor]
			var supply_rolls: Dictionary = state.get("supplyRolls", {}) \
				if state.get("supplyRolls") is Dictionary else {}
			var repl_rolls: Dictionary = state.get("replacementRolls", {}) \
				if state.get("replacementRolls") is Dictionary else {}
			var supply_rec: Variant = supply_rolls.get(key, null)
			var repl_rec: Variant = repl_rolls.get(key, null)
			if supply_rec is Dictionary:
				rows.append({"label": "补给表（本回合）", "value": _supply_roll_text(supply_rec)})
			if repl_rec is Dictionary:
				rows.append({"label": "补员表（本回合）", "value": _replacement_roll_text(repl_rec)})
			if window_open and phase == "reinforcement":
				if not supply_rec is Dictionary:
					var date := str(state.get("date", ""))
					var period := Tables.period_for_date(date)
					var supply_tip := "2D6 查辅助卡当前时期补给表"
					if actor == "axis" and Tables.constanta_forced("axis", period):
						supply_tip = "2D6 查辅助卡当前时期补给表（1943-44：全部 SP 入 Constanta Box）"
					elif actor == "soviet" and Tables.supply_period_for_date("soviet", date) == Tables.PERIOD_APR_MAY_44:
						supply_tip = "2D6 查辅助卡 Apr 8–May 12, 1944 列（4th Ukr 5 SP + Coastal 2/3 SP）"
					options.append({"label": "掷补给表",
						"action": {"type": "roll-supply"},
						"tooltip": supply_tip})
					if actor == "axis":
						var limit := Tables.constanta_limit("axis", period)
						for amount in range(1, limit + 1):
							options.append({"label": "掷补给表（Constanta %dT）" % amount,
								"action": {"type": "roll-supply", "constantaTokens": amount},
								"tooltip": "将 %dT 放入 Constanta Box，其余按补给表落点" % amount})
						var taman_cap := int(((state.get("randomEvents", {}) as Dictionary).get("counters", {}) \
							as Dictionary).get("axisTamanSupply", 0)) \
							if state.get("randomEvents") is Dictionary and (state.get("randomEvents", {}) as Dictionary).get("counters") is Dictionary else 0
						if taman_cap > 0 and Match._axis_taman_friendly(state):
							for amount in range(1, mini(2, taman_cap) + 1):
								options.append({"label": "掷补给表（Taman %dT）" % amount,
									"action": {"type": "roll-supply", "tamanTokens": amount},
									"tooltip": "事件 16：将本次收到的 %dT 放入 Taman（F48.08），余量按补给表落点" % amount})
					elif actor == "soviet":
						for hex: String in _soviet_front_hq_hexes(state):
							options.append({"label": "掷补给表（→%s）" % hex,
								"action": {"type": "roll-supply", "hex": hex},
								"tooltip": "将补给表所得放入方面军 HQ 格 %s" % hex})
				if not repl_rec is Dictionary:
					options.append({"label": "掷补员表",
						"action": {"type": "roll-replacements"},
						"tooltip": "2D6 查辅助卡当前时期补员表"})
				var pending_alert: Variant = state.get("pendingAlert", null)
				if pending_alert is Dictionary and not (pending_alert as Dictionary).is_empty():
					var alert_side := str((pending_alert as Dictionary).get("side", ""))
					var alert_ref := str((pending_alert as Dictionary).get("ref", ""))
					rows.append({"label": "Alert 待放置",
						"value": "%s（%s）" % [alert_ref, str(SIDE_LABELS.get(alert_side, alert_side))]})
					if actor == alert_side and not game.is_empty():
						for hq_hex: String in Match.alert_hq_hexes(state, alert_side, game):
							options.append({"label": "放置 %s → F%s" % [alert_ref, hq_hex],
								"action": {"type": "place-alert-unit", "hex": hq_hex},
								"tooltip": "2.1b：Alert 警戒单位可放到任一本方 HQ 格（即使被包围）"})
	var raw_pools: Variant = state.get("breakdownPool", {})
	var templates: Variant = state.get("breakdownTemplates", {})
	if raw_pools is Dictionary and not (raw_pools as Dictionary).is_empty():
		for side: String in ["axis", "soviet"]:
			var side_pool: Variant = (raw_pools as Dictionary).get(side, {})
			if not side_pool is Dictionary or (side_pool as Dictionary).is_empty():
				continue
			var keys: Array = (side_pool as Dictionary).keys()
			keys.sort()
			var parts: Array = []
			for raw_key: Variant in keys:
				var key := str(raw_key)
				var left := int((side_pool as Dictionary)[raw_key])
				if left <= 0:
					continue
				var label := key
				if templates is Dictionary and (templates as Dictionary).get(key) is Dictionary:
					label = str(((templates as Dictionary)[key] as Dictionary).get("name", key))
				parts.append("%s×%d" % [label, left])
			if not parts.is_empty():
				rows.append({"label": "%s拆分池" % str(SIDE_LABELS.get(side, side)),
					"value": " · ".join(parts)})
	var optional_raw: Variant = data.get("optional", [])
	if optional_raw is Array and not (optional_raw as Array).is_empty():
		var chosen_raw: Variant = state.get("optionalChosen", {})
		var chosen: Dictionary = chosen_raw if chosen_raw is Dictionary else {}
		var finished := str(state.get("outcome", "")) != ""
		for side: String in ["axis", "soviet"]:
			var blocks: Array = []
			for raw_block: Variant in (optional_raw as Array):
				if raw_block is Dictionary and str((raw_block as Dictionary).get("side", "")) == side:
					blocks.append(raw_block)
			if blocks.is_empty():
				continue
			var raw_picked: Variant = chosen.get(side, [])
			var picked: Array = raw_picked if raw_picked is Array else []
			var picked_parts: Array = []
			for index in blocks.size():
				if picked.has(index + 1):
					picked_parts.append("套件%d" % (index + 1))
			var status := "%d/%d" % [picked.size(), blocks.size()]
			if not picked_parts.is_empty():
				status += "（%s）" % "、".join(picked_parts)
			rows.append({"label": "%s可选增援" % str(SIDE_LABELS.get(side, side)), "value": status})
			if finished or phase != "reinforcement" or actor != side:
				continue
			for index in blocks.size():
				if picked.has(index + 1):
					continue
				var block: Dictionary = blocks[index]
				_append_optional_options(options, state, side, index, block, game)
	var game_over := str(state.get("outcome", "")) != ""
	if tables_raw is Dictionary and (tables_raw as Dictionary).get("enabled", false) == true:
		rows.append_array(_rebuild_rows(state, actor))
		rows.append_array(_replacement_log_rows(state, actor))
		if not game_over and phase == "reinforcement" and actor in ["axis", "soviet"] \
				and meta.get("no_rebuilds", false) != true:
			_append_rebuild_options(options, state, actor, game)
		if not game_over and phase == "reinforcement" and actor in ["axis", "soviet"]:
			_append_air_options(lines, options, state, actor, game)
	_append_arrival_window(rows, options, state, meta, phase, actor, game)
	return {"window": {"title": "补员与重建", "rows": rows, "lines": lines, "options": options}}


## 1.10b / 2.1b / 3.1b：本回合到达与撤编的结算行与落点按钮（到达模块由作品层投影）。
static func _append_arrival_window(rows: Array, options: Array, state: Dictionary, meta: Dictionary,
		phase: String, actor: String, game: Dictionary = {}) -> void:
	if game.is_empty() or actor not in ["axis", "soviet"]:
		return
	var choices := Match.arrival_choices(state, actor, game)
	if not bool(choices.get("exists", false)):
		return
	var settled := bool(choices.get("settled", false))
	if settled:
		for raw_row: Variant in (choices.get("rows", []) if choices.get("rows", []) is Array else []):
			if raw_row is Dictionary:
				rows.append(raw_row)
		return
	if phase != "reinforcement" or str(state.get("outcome", "")) != "":
		return
	for raw_row: Variant in (choices.get("rows", []) if choices.get("rows", []) is Array else []):
		if raw_row is Dictionary:
			rows.append(raw_row)
	var error := str(choices.get("error", ""))
	if not error.is_empty():
		rows.append({"label": "到达受阻", "value": error})
		return
	var has_ground := bool(choices.get("hasGround", false)) or bool(choices.get("hasMarker", false))
	var has_air := bool(choices.get("hasAir", false))
	var air_count := int(choices.get("airCount", 0))
	var ground_choices: Array = choices.get("groundChoices", []) \
		if choices.get("groundChoices", []) is Array else []
	var air_bases: Array = choices.get("airBases", []) \
		if choices.get("airBases", []) is Array else []
	var ground_tip := "地面与标记按所选落点结算"
	if has_ground and not has_air:
		for raw_choice: Variant in ground_choices:
			if not raw_choice is Dictionary:
				continue
			var choice: Dictionary = raw_choice
			var action: Dictionary = {"type": "resolve-arrivals"}
			var params: Variant = choice.get("params", {})
			if params is Dictionary:
				for key: Variant in (params as Dictionary).keys():
					action[str(key)] = (params as Dictionary)[key]
			options.append({"label": "结算到达（→%s）" % str(choice.get("label", "")),
				"action": action, "tooltip": ground_tip})
		return
	if not has_ground and has_air:
		var combined := 0
		for raw_base: Variant in air_bases:
			if raw_base is Dictionary:
				combined += int((raw_base as Dictionary).get("available", 0))
				var hex := str((raw_base as Dictionary).get("hex", ""))
				if int((raw_base as Dictionary).get("available", 0)) >= air_count:
					options.append({"label": "结算到达（飞机→F%s）" % hex,
						"action": {"type": "resolve-arrivals", "airHex": hex},
						"tooltip": "新到飞机 Active 落处于追溯补给中的空军基地 F%s" % hex})
		if combined >= air_count:
			options.append({"label": "结算到达（自动分配基地）",
				"action": {"type": "resolve-arrivals"},
				"tooltip": "按空军基地容量自动分配新到飞机"})
		elif air_bases.is_empty() or combined < air_count:
			if options.is_empty():
				rows.append({"label": "到达受阻", "value": "没有可容纳新到飞机的追溯补给空军基地"})
		return
	if has_ground and has_air:
		var auto_ok := false
		var combined := 0
		for raw_base: Variant in air_bases:
			if raw_base is Dictionary:
				combined += int((raw_base as Dictionary).get("available", 0))
		auto_ok = combined >= air_count
		if auto_ok:
			for raw_choice: Variant in ground_choices:
				if not raw_choice is Dictionary:
					continue
				var choice: Dictionary = raw_choice
				var action: Dictionary = {"type": "resolve-arrivals"}
				var params: Variant = choice.get("params", {})
				if params is Dictionary:
					for key: Variant in (params as Dictionary).keys():
						action[str(key)] = (params as Dictionary)[key]
				options.append({"label": "结算到达（→%s）" % str(choice.get("label", "")),
					"action": action, "tooltip": ground_tip + "；飞机自动分配至追溯补给空军基地"})
		for raw_base: Variant in air_bases:
			if not raw_base is Dictionary:
				continue
			var base: Dictionary = raw_base
			var hex := str(base.get("hex", ""))
			if int(base.get("available", 0)) < air_count:
				continue
			var action: Dictionary = {"type": "resolve-arrivals", "airHex": hex}
			if not ground_choices.is_empty() and ground_choices[0] is Dictionary \
					and (ground_choices[0] as Dictionary).get("params") is Dictionary:
				for key: Variant in ((ground_choices[0] as Dictionary).params as Dictionary).keys():
					action[str(key)] = (ground_choices[0] as Dictionary).params[key]
			options.append({"label": "结算到达（飞机→F%s）" % hex,
				"action": action,
				"tooltip": "地面与标记按默认落点，飞机 Active 落空军基地 F%s" % hex})
		if options.is_empty():
			rows.append({"label": "到达受阻", "value": "没有可容纳新到飞机的追溯补给空军基地"})
		return
	options.append({"label": "结算到达与撤编", "action": {"type": "resolve-arrivals"},
		"tooltip": "按规则结算本回合到达、撤编、替换与事件"})


static func _append_rebuild_options(options: Array, state: Dictionary, side: String,
		game: Dictionary = {}) -> void:
	var dead: Variant = state.get("deadPile", [])
	if not dead is Array:
		return
	var replacements: Variant = state.get("replacements", {})
	var row: Dictionary = {}
	if replacements is Dictionary and (replacements as Dictionary).get(side) is Dictionary:
		row = (replacements as Dictionary)[side]
	var dest := _rebuild_destination_text(state, side, game)
	if dest.is_empty():
		return
	for index in (dead as Array).size():
		var raw: Variant = (dead as Array)[index]
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var profile := _dead_profile(entry)
		if profile.is_empty() or _profile_owner(profile) != side:
			continue
		if str(profile.get("combat_category", "")) == "air":
			continue
		var base := Rebuild.cost(profile)
		if base.get("ok", false) != true:
			continue
		var name := str(entry.get("ref", profile.get("name", "")))
		var max_steps := int(base.get("maxSteps", 1))
		if max_steps > 1:
			if _rebuild_payment_allowed(profile, 1, row, state, side):
				options.append({"label": "重建 %s（1步）" % name,
					"action": {"type": "rebuild-dead-unit", "deadIndex": index, "steps": 1},
					"tooltip": _rebuild_tooltip(profile, 1, dest)})
			if _rebuild_payment_allowed(profile, max_steps, row, state, side):
				options.append({"label": "重建 %s（满编）" % name,
					"action": {"type": "rebuild-dead-unit", "deadIndex": index, "steps": max_steps},
					"tooltip": _rebuild_tooltip(profile, max_steps, dest)})
		elif _rebuild_payment_allowed(profile, 1, row, state, side):
			options.append({"label": "重建 %s" % name,
				"action": {"type": "rebuild-dead-unit", "deadIndex": index, "steps": 1},
				"tooltip": _rebuild_tooltip(profile, 1, dest)})


static func _rebuild_payment_allowed(profile: Dictionary, steps: int, row: Dictionary,
		state: Dictionary, side: String) -> bool:
	var payment := Rebuild.payment(profile, steps, row)
	if payment.get("ok", false) != true:
		return false
	if side == "axis" and str(profile.get("nation", "")) != "Ge":
		if int(payment.get("eq", 0)) > 0:
			return false
		if Tables.period_for_date(str(state.get("date", ""))) == Tables.PERIOD_SEP_43_MAY_44 \
				and int(payment.get("pax", 0)) > 0:
			return false
	return true


static func _append_air_options(lines: Array, options: Array, state: Dictionary, side: String,
		game: Dictionary) -> void:
	if game.is_empty():
		return
	var replacements: Variant = state.get("replacements", {})
	var row: Dictionary = (replacements as Dictionary).get(side, {}) \
		if replacements is Dictionary and (replacements as Dictionary).get(side) is Dictionary else {}
	var air := int(row.get("air", 0))
	if air <= 0:
		return
	var choices: Dictionary = Match.air_replacement_choices(state, side, game)
	var recover: Array = choices.get("recover", []) if choices.get("recover") is Array else []
	var rebuild: Array = choices.get("rebuild", []) if choices.get("rebuild") is Array else []
	if recover.is_empty() and rebuild.is_empty():
		lines.append("Air：无可恢复的图上受损飞机，也无本方死亡堆空军单位")
		return
	for raw_plane: Variant in recover:
		if not raw_plane is Dictionary:
			continue
		var plane: Dictionary = raw_plane
		options.append({"label": "Air 恢复 %s（F%s）" % [str(plane.get("ref", "")), str(plane.get("hex", ""))],
			"action": {"type": "recover-air-unit", "aircraftId": str(plane.get("id", ""))},
			"tooltip": "1.10a：消耗 1 次 Air 结果，把图上受损空军单位恢复完整"})
	for raw_wing: Variant in rebuild:
		if not raw_wing is Dictionary:
			continue
		var wing: Dictionary = raw_wing
		var bases: Array = wing.get("bases", []) if wing.get("bases") is Array else []
		if bases.is_empty():
			lines.append("Air：%s 无可用追溯补给空军基地" % str(wing.get("ref", "")))
			continue
		for raw_base: Variant in bases:
			var base_hex := str(raw_base)
			options.append({"label": "Air 重建 %s（→F%s）" % [str(wing.get("ref", "")), base_hex],
				"action": {"type": "rebuild-air-unit", "deadIndex": int(wing.get("deadIndex", 0)),
					"airHex": base_hex},
				"tooltip": "1.10a：消耗 1 次 Air 结果，从死亡堆重建满编空军单位并落到追溯补给空军基地"})


static func _replacement_log_rows(state: Dictionary, actor: String) -> Array:
	var rows: Array = []
	var turn := int(state.get("turn", 1))
	var alerts: Variant = state.get("alertPlacements", [])
	if alerts is Array:
		for raw: Variant in (alerts as Array):
			if raw is Dictionary and str((raw as Dictionary).get("side", "")) == actor \
					and int((raw as Dictionary).get("turn", 0)) == turn:
				var entry: Dictionary = raw
				rows.append({"label": "Alert 放置",
					"value": "%s · %s" % [str(entry.get("ref", "")), str(entry.get("hex", ""))]})
	var airs: Variant = state.get("airReplacements", [])
	if airs is Array:
		for raw: Variant in (airs as Array):
			if raw is Dictionary and str((raw as Dictionary).get("side", "")) == actor \
					and int((raw as Dictionary).get("turn", 0)) == turn:
				var entry: Dictionary = raw
				var verb := "恢复" if str(entry.get("kind", "")) == "recover" else "重建"
				rows.append({"label": "Air %s" % verb,
					"value": "%s · %s" % [str(entry.get("ref", "")), str(entry.get("hex", ""))]})
	return rows


static func _rebuild_tooltip(profile: Dictionary, steps: int, dest: String) -> String:
	var cost := Rebuild.total_cost(profile, steps)
	var parts: Array = []
	var pax := int(cost.get("pax", 0))
	if pax > 0:
		parts.append("%d Pax" % pax)
	var eq := int(cost.get("eq", 0))
	if eq > 0:
		parts.append("Eq×%d（需 Eq AR≥%d）" % [eq, Rebuild.ar(profile)])
	var special := int(cost.get("special", 0))
	if special > 0:
		parts.append("特殊重建×%d" % special)
	return "消耗 %s · %s" % [" + ".join(parts), dest]


static func _rebuild_rows(state: Dictionary, actor: String) -> Array:
	var rows: Array = []
	var raw_log: Variant = state.get("rebuilds", [])
	if not raw_log is Array:
		return rows
	var turn := int(state.get("turn", 1))
	for raw: Variant in (raw_log as Array):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		if str(entry.get("side", "")) != actor or int(entry.get("turn", 0)) != turn:
			continue
		var parts: Array = ["%d步" % int(entry.get("steps", 1))]
		var pax := int(entry.get("pax", 0))
		if pax > 0:
			parts.append("%d Pax" % pax)
		var raw_eq: Variant = entry.get("eqUsed", [])
		if raw_eq is Array:
			for raw_value: Variant in (raw_eq as Array):
				if raw_value is int or raw_value is float:
					parts.append("Eq(%d)" % int(raw_value))
		var special := int(entry.get("special", 0))
		if special > 0:
			parts.append("特殊重建×%d" % special)
		parts.append(_location_text(entry.get("location")))
		rows.append({"label": "重建 %s" % str(entry.get("ref", "")),
			"value": " · ".join(parts)})
	return rows


static func _location_text(raw: Variant) -> String:
	if not raw is Dictionary:
		return ""
	var location: Dictionary = raw
	if str(location.get("kind", "")) == "box":
		var box := str(location.get("id", location.get("box", "")))
		return str(BOX_LABELS.get(box, box))
	return str(location.get("hex", ""))


static func _rebuild_destination_text(state: Dictionary, side: String,
		game: Dictionary = {}) -> String:
	if side == "soviet":
		var units: Variant = state.get("units", {})
		if units is Dictionary:
			for raw: Variant in (units as Dictionary).values():
				if not raw is Dictionary:
					continue
				var unit: Dictionary = raw
				if str(unit.get("side", "")) != "soviet" or str(unit.get("hex", "")).is_empty():
					continue
				if Rebuild.is_front_hq(_unit_profile(unit)) \
						and not Modes.is_strategic(unit) \
						and Modes.hq_can_rebuild(StandardContext.mode_state(unit)):
					return str(unit.get("hex", ""))
		return "Novorossiysk Box"
	if side != "axis":
		return ""
	if not game.is_empty():
		var placed: Dictionary = Match.rebuild_placement(state, side, {}, game)
		if placed.get("ok", false) != true:
			return ""
		var value: Variant = placed.get("value", {})
		if not value is Dictionary:
			return ""
		if str(value.get("kind", "")) == "hex":
			return str(value.get("hex", ""))
		if str(value.get("kind", "")) == "box":
			var box := str(value.get("box", ""))
			return str(BOX_LABELS.get(box, box))
		return ""
	var hexes: Array = []
	var raw_units: Variant = state.get("units", {})
	if raw_units is Dictionary:
		for raw: Variant in (raw_units as Dictionary).values():
			if not raw is Dictionary:
				continue
			var unit: Dictionary = raw
			var hex := MapData.normalize_hex(str(unit.get("hex", "")))
			if str(unit.get("side", "")) != "axis" or hex.is_empty() \
					or not Rebuild.is_hq(_unit_profile(unit)) \
					or Modes.is_strategic(unit) \
					or not Modes.hq_can_rebuild(StandardContext.mode_state(unit)):
				continue
			hexes.append(hex)
	hexes.sort()
	return str(hexes[0]) if not hexes.is_empty() else ""


static func _soviet_front_hq_hexes(state: Dictionary) -> Array:
	var seen := {}
	var raw_units: Variant = state.get("units", {})
	if raw_units is Dictionary:
		for raw: Variant in (raw_units as Dictionary).values():
			if not raw is Dictionary:
				continue
			var unit: Dictionary = raw
			if str(unit.get("side", "")) != "soviet":
				continue
			var hex := MapData.normalize_hex(str(unit.get("hex", "")))
			if hex.is_empty():
				continue
			if unit.has("steps") and int(unit.get("steps", 0)) <= 0:
				continue
			if not Rebuild.is_front_hq(_unit_profile(unit)):
				continue
			seen[hex] = true
	var out: Array = seen.keys()
	out.sort()
	return out


static func _dead_profile(entry: Dictionary) -> Dictionary:
	var def_id := str(entry.get("definitionId", entry.get("unitId", "")))
	var profiles := _profiles()
	if profiles.has(def_id) and profiles[def_id] is Dictionary:
		return profiles[def_id]
	var printed := str(entry.get("ref", ""))
	for raw: Variant in profiles.values():
		if raw is Dictionary and str((raw as Dictionary).get("name", "")) == printed:
			return raw
	return {}


static func _profiles() -> Dictionary:
	if _unit_profiles_loaded:
		return _unit_profiles
	_unit_profiles_loaded = true
	var parsed := JsonFile.read("res://works/crimea/data/source/units.json")
	if not parsed.ok:
		return _unit_profiles
	var doc: Variant = parsed.value.document
	if not doc is Dictionary or not (doc as Dictionary).get("pieces") is Array:
		return _unit_profiles
	for raw: Variant in ((doc as Dictionary)["pieces"] as Array):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var profile: Variant = row.get("profile")
		if profile is Dictionary and not str(row.get("id", "")).is_empty():
			_unit_profiles[str(row.get("id", ""))] = profile
	return _unit_profiles


static func _unit_profile(unit: Dictionary) -> Dictionary:
	var def_id := str(unit.get("definitionId", unit.get("unitId", "")))
	var profiles := _profiles()
	if profiles.has(def_id) and profiles[def_id] is Dictionary:
		return profiles[def_id]
	return {}


static func _profile_owner(profile: Dictionary) -> String:
	var faction := str(profile.get("faction", ""))
	if faction == "SOV":
		return "soviet"
	if faction == "AXIS":
		return "axis"
	return ""


static func _tokens_text(tokens: int) -> String:
	if tokens <= 0:
		return "0"
	if tokens % 4 == 0:
		return "%d SP" % (tokens / 4)
	if tokens % 2 == 0:
		return "%s SP" % str(float(tokens) / 4.0)
	return "%dT" % tokens


static func _dice_text(rec: Dictionary) -> String:
	var parts: Array = []
	var faces: Variant = rec.get("dice", [])
	if faces is Array:
		for face: Variant in (faces as Array):
			parts.append(str(int(face)))
	var text := "2D6 %s=%d" % ["+".join(parts), int(rec.get("total", 0))]
	var drm := int(rec.get("drm", 0))
	if drm != 0:
		text += "（DRM %d）→ %d" % [drm, int(rec.get("modified", rec.get("total", 0)))]
	return text


static func _supply_roll_text(rec: Dictionary) -> String:
	var tokens := int(rec.get("tokens", 0))
	var constanta := int(rec.get("constantaTokens", 0))
	var main_tokens := maxi(0, tokens - constanta)
	var text := _dice_text(rec) + " → " + _tokens_text(main_tokens)
	var dest: Variant = rec.get("destination", {})
	if dest is Dictionary and main_tokens > 0:
		var kind := str((dest as Dictionary).get("kind", ""))
		if kind == "box":
			var box := str((dest as Dictionary).get("box", ""))
			text += " · " + str(BOX_LABELS.get(box, box))
		elif kind == "hex":
			text += " · " + str((dest as Dictionary).get("hex", ""))
	if constanta > 0:
		text += " + Constanta Box %dT" % constanta
	var raw_breakdown: Variant = rec.get("frontBreakdown", [])
	if raw_breakdown is Array and not (raw_breakdown as Array).is_empty():
		var parts: Array = []
		for raw_line: Variant in (raw_breakdown as Array):
			if raw_line is Dictionary:
				parts.append("%s %d SP" % [str((raw_line as Dictionary).get("front", "")),
					int((raw_line as Dictionary).get("sp", 0))])
		if not parts.is_empty():
			text += "（%s）" % "，".join(parts)
	return text


static func _replacement_roll_text(rec: Dictionary) -> String:
	var result: Dictionary = rec.get("result", {}) if rec.get("result") is Dictionary else {}
	var parts: Array = []
	var pax := int(result.get("pax", 0))
	if pax > 0:
		parts.append("Pax×%d" % pax)
	var eq: Variant = result.get("eq", [])
	if eq is Array and not (eq as Array).is_empty():
		var eq_parts: Array = []
		for value: Variant in (eq as Array):
			eq_parts.append(str(int(value)))
		parts.append("Eq(%s)" % ",".join(eq_parts))
	var air := int(result.get("air", 0))
	if air > 0:
		parts.append("Air×%d" % air)
	var alert := int(result.get("alert", 0))
	if alert > 0:
		var drawn: Variant = rec.get("alertDrawn", {})
		if drawn is Dictionary and not (drawn as Dictionary).is_empty():
			parts.append("Alert×1（%s 待放置）" % str((drawn as Dictionary).get("ref", "")))
		elif str(rec.get("alertDiscarded", "")) == "no-hq":
			parts.append("Alert×1（无 HQ 可放）")
		elif str(rec.get("alertDiscarded", "")) == "empty-pool":
			parts.append("Alert×1（池空）")
		else:
			parts.append("Alert×%d" % alert)
	var special := int(result.get("special", 0))
	if special > 0:
		var targets := int(rec.get("specialTargets", 0))
		if targets <= 0:
			parts.append("特殊重建（无适用目标）")
		else:
			parts.append("特殊重建×%d" % special)
	if parts.is_empty():
		parts.append("无结果")
	return _dice_text(rec) + " → " + "、".join(parts)


## 含飞机的可选增援套件：逐基地给出按钮（13.6/3.1b），单基地容量不足时保留自动分配。
static func _append_optional_options(options: Array, state: Dictionary, side: String, index: int,
		block: Dictionary, game: Dictionary) -> void:
	var label := "选%s套件%d" % [str(SIDE_LABELS.get(side, side)), index + 1]
	var block_tip := _optional_block_tooltip(block)
	if game.is_empty():
		options.append({"label": label,
			"action": {"type": "choose-optional-reinforcement", "set": index + 1},
			"tooltip": block_tip})
		return
	var runtime_block := block
	var raw_optional: Variant = game.scenario.get("optional", [])
	if raw_optional is Array:
		var side_blocks: Array = []
		for raw_block: Variant in (raw_optional as Array):
			if raw_block is Dictionary and str((raw_block as Dictionary).get("side", "")) == side:
				side_blocks.append(raw_block)
		if index < side_blocks.size() and side_blocks[index] is Dictionary:
			runtime_block = side_blocks[index]
	var choices := Match.optional_airbase_choices(state, side, runtime_block, game)
	var air_count := int(choices.get("airCount", 0))
	if air_count <= 0:
		options.append({"label": label,
			"action": {"type": "choose-optional-reinforcement", "set": index + 1},
			"tooltip": block_tip})
		return
	var raw_bases: Variant = choices.get("bases", [])
	if not raw_bases is Array:
		raw_bases = []
	var shown := 0
	for raw_base: Variant in (raw_bases as Array):
		if not raw_base is Dictionary:
			continue
		var base: Dictionary = raw_base
		if int(base.get("available", 0)) < air_count:
			continue
		var hex := str(base.get("hex", ""))
		options.append({"label": "%s（→%s）" % [label, hex],
			"action": {"type": "choose-optional-reinforcement", "set": index + 1, "hex": hex},
			"tooltip": "%s · 空军基地 %s（活跃 %d/%d）" % [block_tip, hex,
				int(base.get("used", 0)), int(base.get("limit", 0))]})
		shown += 1
	if shown == 0 and int(choices.get("combinedAvailable", 0)) >= air_count:
		options.append({"label": "%s（自动分配）" % label,
			"action": {"type": "choose-optional-reinforcement", "set": index + 1},
			"tooltip": block_tip + " · 自动分配至本方空军基地（按容量依次填充）"})


static func _optional_block_tooltip(block: Dictionary) -> String:
	var parts: Array = []
	var raw_entries: Variant = block.get("entries", [])
	if raw_entries is Array:
		for raw_entry: Variant in (raw_entries as Array):
			if not raw_entry is Dictionary:
				continue
			var entry: Dictionary = raw_entry
			var ref := str(entry.get("ref", ""))
			var quantity := 1
			var raw_qty := str(entry.get("qty", "1"))
			if raw_qty.is_valid_int() and int(raw_qty) > 1:
				quantity = int(raw_qty)
			parts.append(ref if quantity == 1 else "%s×%d" % [ref, quantity])
	var supply := int(block.get("supply", 0))
	if supply > 0:
		parts.append("%d SP" % supply)
	var raw_markers: Variant = block.get("markers", [])
	if raw_markers is Array:
		for raw_marker: Variant in (raw_markers as Array):
			parts.append(str(raw_marker))
	return "、".join(parts)


static func _rail(meta: Dictionary, state: Dictionary) -> Dictionary:
	var values: Variant = meta.get("rail_cap_values", {})
	var head: Variant = state.get("railhead", null)
	var head_text := ""
	if head is Dictionary and not str((head as Dictionary).get("hex", "")).is_empty():
		head_text = "%s · %s" % [str(SIDE_LABELS.get(str((head as Dictionary).get("side", "")), "")),
			str((head as Dictionary).get("hex", ""))]
		if int((head as Dictionary).get("turn", 0)) == int(state.get("turn", 1)):
			head_text += "（本回合已推进）"
	if values is Dictionary and not (values as Dictionary).is_empty():
		var rows := []
		for key: Variant in (values as Dictionary).keys():
			rows.append({"label": str(RAIL_LABELS.get(str(key), str(key))),
				"value": str((values as Dictionary)[key])})
		if head_text != "":
			rows.append({"label": "铁路端点", "value": head_text})
		var heads_text := _railheads_text(state)
		if heads_text != "":
			rows.append({"label": "苏军铁路端头", "value": heads_text})
		return {"capacity": {"title": "铁路运力", "rows": rows, "options": []}}
	var raw: Variant = meta.get("rail_cap", "")
	if raw != null and str(raw) != "":
		var lines: Array = [str(raw)]
		if head_text != "":
			lines.append("铁路端点：%s" % head_text)
		var heads_line := _railheads_text(state)
		if heads_line != "":
			lines.append("苏军铁路端头：%s" % heads_line)
		return {"capacity": {"title": "铁路运力", "lines": lines, "options": []}}
	return {"capacity": {"title": "铁路运力", "options": []}}


## §3.1a：05/06/07 苏军铁路端头（Railhead）列表投影；01–04 无该字段时不显示。
static func _railheads_text(state: Dictionary) -> String:
	var raw: Variant = state.get("railheads", [])
	if not raw is Array:
		return ""
	var parts: Array = []
	for raw_hex: Variant in (raw as Array):
		var hex := MapData.normalize_hex(str(raw_hex))
		if not hex.is_empty():
			parts.append("F" + hex)
	return "、".join(parts)


static func _logistics(state: Dictionary) -> Dictionary:
	var counters := []
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	var axis_sp := 0.0
	var soviet_sp := 0.0
	for raw: Variant in dumps.values():
		if raw is Dictionary:
			var entry: Dictionary = raw
			var sp := float(entry.get("tokens", 0)) / 4.0
			if str(entry.get("side", "")) == "axis":
				axis_sp += sp
			else:
				soviet_sp += sp
	var opening: Dictionary = state.get("openingSupply", {}) if state.get("openingSupply") is Dictionary else {}
	for side: Variant in opening.keys():
		if str(side) == "axis":
			axis_sp += float(opening[side])
		else:
			soviet_sp += float(opening[side])
	counters.append({"id": "axis-supply", "label": "轴心补给（SP）", "value": _number(axis_sp)})
	counters.append({"id": "soviet-supply", "label": "苏军补给（SP）", "value": _number(soviet_sp)})
	var dead: Variant = state.get("deadPile", [])
	counters.append({"id": "dead", "label": "阵亡堆", "value": str((dead as Array).size()) if dead is Array else "0"})
	return {"counters": counters}


static func _number(value: float) -> String:
	if is_equal_approx(value, round(value)):
		return str(int(round(value)))
	return "%.1f" % value


static func _offmap_air(state: Dictionary) -> Dictionary:
	var boxes := []
	var offmap: Dictionary = state.get("offMap", {}) if state.get("offMap") is Dictionary else {}
	for box: Variant in offmap.keys():
		var raw: Variant = offmap[box]
		if not raw is Array:
			continue
		var items := []
		for plane: Variant in (raw as Array):
			if plane is Dictionary:
				var entry: Dictionary = plane
				items.append({"id": str(entry.get("id", "")),
					"label": str(entry.get("ref", entry.get("unitId", entry.get("id", "")))),
					"detail": str(SIDE_LABELS.get(str(entry.get("side", "")), ""))})
		var entry_box := {"id": str(box), "title": str(BOX_LABELS.get(str(box), str(box))),
			"countText": str(items.size()), "counters": items, "options": []}
		if str(box) == "odessa" and state.get("odessaBox") is Dictionary:
			entry_box["subtitle"] = _odessa_box_subtitle(state)
		elif state.get("boxControl") is Dictionary and (state["boxControl"] as Dictionary).has(str(box)):
			var owner := str((state["boxControl"] as Dictionary).get(str(box), ""))
			entry_box["subtitle"] = "%s可用" % str(SIDE_LABELS.get(owner, owner))
		boxes.append(entry_box)
	return {"boxes": boxes, "options": []}


static func _weather_victory(state: Dictionary, data: Dictionary, game: Dictionary = {},
		phase: String = "", actor: String = "") -> Dictionary:
	var rows := []
	var options: Array = []
	var weather: Variant = state.get("weather", {})
	if weather is Dictionary:
		var w: Dictionary = weather
		for pair: Array in [["ground", "地面"], ["flight", "飞行"], ["iceTrack", "冰情轨"]]:
			var value := str(w.get(pair[0], ""))
			if value != "":
				rows.append({"label": pair[1], "value": str(WEATHER_LABELS.get(value, value))})
	var ice: Variant = state.get("ice", "")
	var ice_text := _ice_text(ice)
	if not ice_text.is_empty():
		rows.append({"label": "刻赤冰情", "value": ice_text})
	_append_restricted(rows, options, state, data, game, phase, actor)
	_append_continuation(rows, options, state, data, game, phase, actor)
	_append_scenario_massive_assault(rows, options, state, data, game, phase, actor)
	_append_random_events(rows, options, state, game, phase)
	_append_rail_cap(rows, state)
	var victory := {}
	var objectives: Dictionary = _effective_objectives(data, state)
	var terminal: Dictionary = objectives.get("terminal", {}) if objectives.get("terminal") is Dictionary else {}
	var level_labels := {"decisive": "决定性胜利", "substantial": "重大胜利",
		"marginal": "边际胜利", "victory": "胜利", "draw": "平局"}
	if not terminal.is_empty():
		var bands := []
		var raw_bands: Variant = terminal.get("bands", [])
		if raw_bands is Array:
			for raw: Variant in (raw_bands as Array):
				if raw is Dictionary:
					var band: Dictionary = raw
					var winner := str(SIDE_LABELS.get(str(band.get("winner", "")), str(band.get("winner", ""))))
					var level := str(band.get("level", ""))
					bands.append({"range": "", "label": "%s %s：%s" % [
						winner, str(level_labels.get(level, level)), str(band.get("label", ""))]})
		victory = {"scoreText": "", "bands": bands, "rows": [], "options": []}
		var outcome := str(state.get("outcome", ""))
		if outcome != "":
			var settled: Dictionary = state.get("victory", {}) if state.get("victory") is Dictionary else {}
			var level := str(settled.get("level", ""))
			if outcome == "draw":
				victory["status"] = "对局结束：平局"
			else:
				victory["status"] = "对局结束：%s %s" % [
					str(SIDE_LABELS.get(outcome, outcome)), str(level_labels.get(level, level))]
	return {"weather": {"title": "天气与状态", "rows": rows, "options": options}, "victory": victory}


## 01 §5.1 Phantom Threat & Group Batov / 22 Inf Div Order of Arrival：只投影受限账本状态与掷骰入口。
static func _append_restricted(rows: Array, options: Array, state: Dictionary, data: Dictionary,
		game: Dictionary, phase: String, actor: String) -> void:
	var ledger_raw: Variant = state.get("restricted", null)
	if not ledger_raw is Dictionary:
		return
	var scenario: Dictionary = data
	if game.get("scenario") is Dictionary:
		scenario = game["scenario"]
	var has_phantom := Restricted.has_phantom(scenario)
	var ooa := not Restricted.ooa_flow(scenario).is_empty()
	if not has_phantom and not ooa:
		return
	var ledger: Dictionary = ledger_raw
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var half_raw: Variant = ledger.get("halfMa", {})
	var turn := int(state.get("turn", 1))
	var date := str(state.get("date", ""))
	var game_over := str(state.get("outcome", "")) != ""
	if has_phantom:
		var total := 0
		var active := 0
		for raw_id: Variant in units:
			var raw_unit: Variant = units[raw_id]
			if not (raw_unit is Dictionary) or not Restricted.phantom_unit(raw_unit):
				continue
			total += 1
			if Restricted.is_phantom_active(state, raw_unit):
				active += 1
		var all_active := bool(ledger.get("allActive", false))
		var status := ""
		if all_active:
			status = "已全部解除（%d/%d）" % [active, total]
		else:
			status = "已激活 %d/%d · 未激活 %d" % [active, total, total - active]
		if half_raw is Dictionary and not (half_raw as Dictionary).is_empty():
			status += " · 半 MA %d" % (half_raw as Dictionary).size()
		rows.append({"label": "苏军受限", "value": status})
		if not game_over and actor == "soviet" and phase == "movement" \
				and turn == Restricted.activation_roll_turn(scenario) and not all_active \
				and int(ledger.get("rollTurn", 0)) != turn:
			options.append({"label": "掷苏军激活骰",
				"action": {"type": "roll-restricted-activation"},
				"tooltip": "第 %d 回合苏军移动阶段：每个含未激活苏军地面单位的格各掷 1D6，1 点格满 MA、2–6 点格半 MA" % turn})
	if ooa:
		var ooa_total := 0
		for raw_id: Variant in units:
			var raw_unit2: Variant = units[raw_id]
			if raw_unit2 is Dictionary and Restricted.ooa_unit(raw_unit2):
				ooa_total += 1
		var released := Restricted.is_ooa_released(state)
		var row := Restricted.ooa_row(scenario, date)
		var faces := _dice_faces_text(row.get("releases_on", []))
		var status_text := "已释放"
		if not released:
			if row.is_empty():
				status_text = "未释放（%d 枚）" % ooa_total
			elif Restricted.row_automatic(row):
				status_text = "未释放（%d 枚）· 本回合无条件释放" % ooa_total
			else:
				status_text = "未释放（%d 枚）· 本回合 1D6 命中 %s" % [ooa_total, faces]
		rows.append({"label": "22 Inf Div 释放", "value": status_text})
		if not game_over and actor == "axis" and phase == "reinforcement" and not released \
				and not row.is_empty():
			var rolls: Variant = ledger.get("releaseRolls", {})
			if not (rolls is Dictionary and (rolls as Dictionary).has(date)):
				if Restricted.row_automatic(row):
					options.append({"label": "22 Inf Div 无条件释放",
						"action": {"type": "roll-restricted-release"},
						"tooltip": "Order of Arrival %s：22 Inf Div 全部释放" % date})
				else:
					options.append({"label": "掷 22 Inf Div 释放骰",
						"action": {"type": "roll-restricted-release"},
						"tooltip": "Order of Arrival %s：1D6 命中 %s 即全部释放" % [date, faces]})


static func _append_random_events(rows: Array, options: Array, state: Dictionary,
		game: Dictionary = {}, phase: String = "") -> void:
	var raw: Variant = state.get("randomEvents", {})
	if not raw is Dictionary:
		return
	var rec: Dictionary = raw
	var last: Variant = rec.get("last", {})
	if last is Dictionary and not (last as Dictionary).is_empty():
		var row: Dictionary = last
		var title := str(row.get("title", ""))
		var detail := str(row.get("detail", ""))
		var code := str(row.get("code", ""))
		var text := title if code == "" else "%s（%s）%s" % [title, code,
			"：" + detail if detail != "" else ""]
		rows.append({"label": "随机事件", "value": text})
	var mods: Variant = state.get("eventTurnMods", {})
	if mods is Dictionary and bool((mods as Dictionary).get("simulcast", false)):
		rows.append({"label": "同时回合", "value": "本回合执行 Simulcast（跳过反应/战斗/进击，禁止攻击性行动）"})
	if mods is Dictionary:
		var pending_air: Variant = (mods as Dictionary).get("pendingPartisanAirbase", null)
		if pending_air is Dictionary and not bool((pending_air as Dictionary).get("resolved", false)):
			rows.append({"label": "游击队袭机场", "value": "待苏军选择一座轴心空军基地"})
			for hex: String in Match._partisan_airbase_hexes(state):
				options.append({"label": "苏军选被袭机场 F%s" % hex,
					"action": {"type": "choose-partisan-airbase", "hex": hex}})
		var blocked_raw: Variant = (mods as Dictionary).get("noRefitHexes", [])
		if blocked_raw is Array and not (blocked_raw as Array).is_empty():
			rows.append({"label": "本回合禁止整备", "value": "、".join((blocked_raw as Array).map(
				func(hex: Variant) -> String: return "F" + str(hex)))})
		var pending_return: Variant = (mods as Dictionary).get("axisReserveReturnPending", [])
		if pending_return is Array and not (pending_return as Array).is_empty():
			rows.append({"label": "预备标记需移除", "value": "选择一处堆叠移除轴心预备标记"})
			for raw_hex: Variant in (pending_return as Array):
				var hex := str(raw_hex)
				options.append({"label": "移除预备标记 F%s" % hex,
					"action": {"type": "event-return-reserve", "hex": hex}})
		if bool((mods as Dictionary).get("axisFreeReserve", false)) \
				and not bool((mods as Dictionary).get("axisFreeReserveUsed", false)) \
				and phase == "reinforcement" and not game.is_empty():
			for hex: String in Match._axis_reserve_candidate_hexes(state, game):
				options.append({"label": "事件 62 放预备标记 F%s" % hex,
					"action": {"type": "event-axis-reserve", "hex": hex}})
	var mods_turn := int((mods as Dictionary).get("turn", 0)) if mods is Dictionary else 0
	if mods is Dictionary and mods_turn == int(state.get("turn", 1)):
		var penalty := int((mods as Dictionary).get("axisReservePenalty", 0))
		if penalty > 0:
			rows.append({"label": "轴心预备标记", "value": "本回合可用 -%d" % penalty})
	var markers: Variant = state.get("eventMarkers", [])
	if markers is Array and not (markers as Array).is_empty():
		var hexes: Array = []
		for raw_marker: Variant in (markers as Array):
			if raw_marker is Dictionary:
				var hx := str((raw_marker as Dictionary).get("hex", ""))
				if hx != "" and not hexes.has(hx):
					hexes.append(hx)
		rows.append({"label": "事件标记", "value": "Interdiction/Trainbusting ×%d%s" % [
			(markers as Array).size(), "（%s）" % "、".join(hexes) if not hexes.is_empty() else ""]})
	var counters: Variant = rec.get("counters", {})
	if counters is Dictionary:
		var flags := []
		if bool((counters as Dictionary).get("assaultBoat", false)):
			flags.append("Assault Boat")
		if str((counters as Dictionary).get("reroll", "")) != "":
			flags.append("Re-Roll:%s" % str((counters as Dictionary).get("reroll", "")))
		if int((counters as Dictionary).get("lendLeaseTrucks", 0)) > 0:
			flags.append("Lend Lease %dT" % int((counters as Dictionary).get("lendLeaseTrucks", 0)))
		var coastal_used: Variant = (counters as Dictionary).get("coastalArtilleryUsed", [])
		if coastal_used is Array and not (coastal_used as Array).is_empty():
			flags.append("海岸炮兵 %d/7" % (coastal_used as Array).size())
		if int((counters as Dictionary).get("axisTamanSupply", 0)) > 0:
			flags.append("Taman 索道 %dT" % int((counters as Dictionary).get("axisTamanSupply", 0)))
		if not flags.is_empty():
			rows.append({"label": "事件计数", "value": " / ".join(flags)})


static func _append_rail_cap(rows: Array, state: Dictionary) -> void:
	var raw: Variant = state.get("railCapRemaining", {})
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return
	var parts := []
	for key: String in ["axis", "soviet_crimea", "soviet_taman", "soviet"]:
		if not (raw as Dictionary).has(key):
			continue
		var label: String = str({"axis": "轴心", "soviet_crimea": "苏军·克里米亚",
			"soviet_taman": "苏军·塔曼", "soviet": "苏军"}.get(key, key))
		parts.append("%s %s" % [label, _number(float((raw as Dictionary)[key]))])
	if not parts.is_empty():
		rows.append({"label": "铁路运力", "value": " / ".join(parts)})


static func _effective_objectives(data: Dictionary, state: Dictionary) -> Dictionary:
	var cont: Variant = state.get("continuation", {})
	if cont is Dictionary and bool((cont as Dictionary).get("announced", false)) \
			and data.get("continuation") is Dictionary:
		var cont_data: Dictionary = data["continuation"]
		if cont_data.get("objectives") is Dictionary:
			return cont_data["objectives"]
	var objectives: Variant = data.get("objectives", {})
	return objectives if objectives is Dictionary else {}


## 01 §5.1 Optional Play Continuation：开局约定开关、22 Dec 宣布入口、塔曼兵力与 Massive Assault 状态。
static func _append_continuation(rows: Array, options: Array, state: Dictionary, data: Dictionary,
		game: Dictionary, phase: String, actor: String) -> void:
	var cfg: Variant = data.get("continuation", {})
	if not cfg is Dictionary or (cfg as Dictionary).is_empty():
		return
	var cont_raw: Variant = state.get("continuation", null)
	if not cont_raw is Dictionary:
		return
	var cont: Dictionary = cont_raw
	var config: Dictionary = cfg
	var kind := str(state.get("kind", ""))
	var turn := int(state.get("turn", 1))
	var game_over := str(state.get("outcome", "")) != ""
	var enabled := bool(cont.get("enabled", false))
	var announced := bool(cont.get("announced", false))
	var force_placed := bool(cont.get("forcePlaced", false))
	var announce_turn := int(config.get("announce_turn", 0))
	var taman_turn := int(cont.get("tamanTurn", 0))
	var massive_turn := int(cont.get("massiveAssaultTurn", 0))
	if not announced:
		var at_start := kind in ["setup", "opening-first"] or (kind == "playing" and turn <= 1)
		var text := "已同意（22 Dec 宣布）" if enabled else "未同意"
		rows.append({"label": "续玩", "value": text})
		if at_start and not game_over:
			if enabled:
				options.append({"label": "取消续玩", "action": {"type": "continuation-agree", "enabled": false},
					"tooltip": "取消开局续玩约定"})
			else:
				options.append({"label": "同意续玩", "action": {"type": "continuation-agree", "enabled": true},
					"tooltip": "双方同意：22 Dec 任一玩家可宣布续玩至剧本结束日"})
		elif enabled and not game_over and turn == announce_turn:
			if Match.continuation_announce_window(state):
				options.append({"label": "宣布续玩", "action": {"type": "announce-continuation"},
					"tooltip": "22 Dec：苏军秘密掷 1D6 决定塔曼兵力到达回合"})
		return
	var end_text := "已宣布 · 至 %s（第 %d 回合）" % [str(config.get("end_date", "")),
		int(config.get("total_turns", 0))]
	rows.append({"label": "续玩", "value": end_text})
	var force_text := "待到达（苏军增援阶段）"
	if force_placed:
		force_text = "已放置（第 %d 回合）" % int(cont.get("forcePlacedTurn", 0))
	rows.append({"label": "塔曼兵力", "value": force_text})
	if force_placed:
		var assault_text := "可用（苏军移动阶段）"
		if massive_turn > 0:
			assault_text = "第 %d 回合（无反应阶段，下回合苏军先手）" % massive_turn
		rows.append({"label": "大规模突击", "value": assault_text})
	if not game_over and actor == "soviet":
		if not force_placed and phase == "reinforcement" and turn >= taman_turn:
			options.append({"label": "放置塔曼兵力", "action": {"type": "place-continuation-force"},
				"tooltip": "苏军增援阶段：在 5.2 落点放置塔曼兵力与配属单位"})
		elif force_placed and massive_turn == 0 and phase == "movement":
			options.append({"label": "宣布大规模突击", "action": {"type": "declare-massive-assault"},
				"tooltip": "本回合无德军反应阶段；下一回合苏军先手"})


## 02 剧本专规 Massive Assault（不依附续玩）；01 的续玩版本仍由 _append_continuation 投影。
static func _append_scenario_massive_assault(rows: Array, options: Array, state: Dictionary,
		data: Dictionary, game: Dictionary, phase: String, actor: String) -> void:
	var cont_cfg: Variant = data.get("continuation", {})
	if cont_cfg is Dictionary and not (cont_cfg as Dictionary).is_empty():
		return
	var cfg: Dictionary = Match._massive_assault_config(state, game)
	if cfg.is_empty() or bool(cfg.get("continuation", false)):
		return
	var used := int(cfg.get("usedTurn", 0))
	if used > 0:
		rows.append({"label": "大规模突击", "value": "第 %d 回合（无反应阶段，下回合苏军先手）" % used})
		return
	rows.append({"label": "大规模突击", "value": "可用（苏军移动阶段）"})
	if str(state.get("outcome", "")) != "" or actor != "soviet" or phase != "movement":
		return
	var cursor: Variant = state.get("cursor", null)
	if cursor is Dictionary and str((cursor as Dictionary).get("phasing", "")) != "soviet":
		return
	options.append({"label": "宣布大规模突击", "action": {"type": "declare-massive-assault"},
		"tooltip": "本回合无德军反应阶段；下回合苏军先手"})


static func _dice_faces_text(raw: Variant) -> String:
	if not raw is Array:
		return ""
	var values: Array = []
	for face: Variant in (raw as Array):
		if face is int or face is float:
			values.append(int(face))
	values.sort()
	if values.is_empty():
		return ""
	var contiguous := true
	for i in range(values.size()):
		if int(values[i]) != i + 1:
			contiguous = false
			break
	if contiguous and values.size() > 1:
		return "1–%d" % int(values.back())
	var parts: Array = []
	for value: int in values:
		parts.append(str(value))
	return "、".join(parts)


static func _ice_text(ice: Variant) -> String:
	if ice is Dictionary:
		var state: Dictionary = ice
		var parts := ["已封冻" if state.get("frozen", false) == true else "未封冻"]
		var streak := int(state.get("streak", 0))
		if streak > 0:
			parts.append("连续 %d 次" % streak)
		if state.get("changeNextTurn", false) == true:
			parts.append("下回合翻转")
		return " · ".join(parts)
	if ice == null:
		return ""
	return str(ice)


static func _crossing(meta: Dictionary, state: Dictionary, game: Dictionary = {},
		phase: String = "", actor: String = "") -> Dictionary:
	var entries := []
	var has_game: bool = not game.is_empty() and game.get("map") is Dictionary \
		and game.get("scenario") is Dictionary
	var date := str(state.get("date", ""))
	var sea_values: Dictionary = Match._sea_cap_values(state, game) if has_game \
		else SeaCap.base_values(meta, date)
	if not sea_values.is_empty() and (float(sea_values.get("soviet", 0.0)) + float(sea_values.get("axis", 0.0))) > 0.0:
		var detail := "轴心 %s SP · 苏军 %s SP" % [
			_sp_text(float(sea_values.get("axis", 0.0))),
			_sp_text(float(sea_values.get("soviet", 0.0)))]
		if bool(state.get("axisSeaCapHalving", false)) and has_game:
			var facts := Match._sea_cap_halving_facts(state, game)
			var count := SeaCap.axis_halvings(facts)
			if count > 0:
				detail += "（轴心受 %d 项苏军条件减半）" % count
		if Convoy.interdiction_active(state.get("markers", []), "axis"):
			detail += "（轴军封锁 F47.01：苏军 Sea Cap 减半）"
		entries.append({"id": "sea-cap", "title": "海上运力上限", "state": "当前",
			"detail": detail, "options": []})
	elif meta.has("sea_cap"):
		entries.append({"id": "sea-cap", "title": "海上运力上限", "state": "上限",
			"detail": str(meta.get("sea_cap", "")), "options": []})
	var ledger: Variant = state.get("kerchLedger", null)
	if ledger is Dictionary:
		var routes: Variant = (ledger as Dictionary).get("routes", {})
		if routes is Dictionary:
			var used_kerch := int((((routes as Dictionary).get("45.10", {})) as Dictionary).get("units", 0))
			var used_kamysh := int((((routes as Dictionary).get("44.09", {})) as Dictionary).get("units", 0))
			entries.append({"id": "kerch-ferry", "title": "刻赤渡轮",
				"state": "%d/2 · %d/2" % [used_kerch, used_kamysh],
				"detail": "45.10 · 44.09（每航线每回合 2 单位）", "options": []})
	if Ports.era_of(date) == "1943-44" and state.get("convoyLedger") is Dictionary:
		entries.append(_convoy_entry(state, game, has_game, phase, actor))
	var strait := str(meta.get("kerch_strait", ""))
	if strait != "":
		entries.append({"id": "kerch-strait", "title": "刻赤海峡", "state": strait, "options": []})
	var interdiction := MapData.normalize_hex(str(state.get("sovietInterdictionHex", "")))
	if interdiction != "":
		entries.append({"id": "soviet-interdiction", "title": "苏军封锁标记",
			"state": _hex_label(interdiction),
			"detail": "苏军封锁标记位于 %s 时使轴心海上运力减半" % _hex_label(interdiction),
			"options": []})
	var seaborne: Variant = state.get("seaborneAssault", null)
	if seaborne is Dictionary and not (seaborne as Dictionary).is_empty():
		var seaborne_row: Dictionary = seaborne
		var seaborne_status := str(seaborne_row.get("status", ""))
		var seaborne_label := "未就绪"
		var seaborne_detail := ""
		if seaborne_status == "ready":
			seaborne_label = "就绪（Ready）"
			seaborne_detail = "起始于 Ready box；苏军可执行两栖登陆"
		elif seaborne_status == "forbidden":
			seaborne_label = "禁止"
			seaborne_detail = "本剧本苏军不得进行两栖登陆"
		entries.append({"id": "seaborne-assault", "title": "两栖突击计划",
			"state": seaborne_label, "detail": seaborne_detail, "options": []})
	var beach: Variant = state.get("beachhead", null)
	if beach is Dictionary and not (beach as Dictionary).is_empty():
		var row: Dictionary = beach
		var status := str(row.get("status", ""))
		var deployed := status == "deployed" and str(row.get("hex", "")) != ""
		var displaced := status == "displaced"
		var beach_hex := MapData.normalize_hex(str(row.get("hex", "")))
		var from_hex := MapData.normalize_hex(str(row.get("displacedFrom", "")))
		var beach_detail := "视为 1SP LST 港；滩头 2 格内友方海岸卸载需 ALT；从滩头取 SP 视同方面军 HQ 但耗 SP 翻倍"
		var beach_state := "待部署"
		if displaced:
			beach_state = "被占 " + _hex_label(from_hex)
			beach_detail = "被敌军占据（原 %s）；苏军选择移至另一合法格或移除（移除后记录轨 9 回合）；被占期间不作为 1SP LST 港" % _hex_label(from_hex)
		elif deployed:
			beach_state = "已部署 " + _hex_label(beach_hex)
			beach_detail = "已部署于 %s；%s" % [_hex_label(beach_hex), beach_detail]
		elif int(row.get("removedTurn", 0)) > 0:
			beach_state = "记录轨 第%d回合" % int(row.get("readyTurn", 0))
			beach_detail = "记录轨可用：第 %d 回合；%s" % [int(row.get("readyTurn", 0)), beach_detail]
		else:
			beach_detail = "待部署（苏军增援阶段，沿海方面军十格内友方海岸格）；%s" % beach_detail
		var beach_options: Array = []
		if displaced and has_game and actor == str(row.get("side", "soviet")):
			for candidate: String in _beachhead_candidates(state, game, str(row.get("side", "soviet"))):
				beach_options.append({"label": "滩头移至 %s" % _hex_label(candidate),
					"action": {"type": "relocate-beachhead", "hex": candidate},
					"tooltip": "苏军选择：移至另一合法格（不移入记录轨）"})
			beach_options.append({"label": "移除滩头标记", "action": {"type": "remove-beachhead"},
				"tooltip": "苏军选择：移除后回到记录轨，9 回合后可再次使用"})
		elif deployed and str(row.get("side", "")) == actor:
			beach_options.append({"label": "移除滩头标记", "action": {"type": "remove-beachhead"},
				"tooltip": "随时可移除；移除后回到记录轨，9 回合后可再次使用"})
		elif not deployed and not displaced and actor == "soviet" and phase == "reinforcement" and has_game \
				and int(state.get("turn", 1)) >= int(row.get("readyTurn", 0)):
			for candidate: String in _beachhead_candidates(state, game, str(row.get("side", "soviet"))):
				beach_options.append({"label": "在 %s 部署滩头" % _hex_label(candidate),
					"action": {"type": "place-beachhead", "hex": candidate},
					"tooltip": "沿海方面军十格内友方海岸"})
		entries.append({"id": "beachhead", "title": "滩头标记",
			"state": beach_state, "detail": beach_detail, "options": beach_options})
	var ports: Variant = state.get("ports", null)
	if ports is Dictionary and not (ports as Dictionary).is_empty():
		var control: Dictionary = state.get("control", {}) if state.get("control") is Dictionary else {}
		var synced: Dictionary = Ports.synced_ports(ports as Dictionary, control)
		var chunks: Array = []
		for hex: String in Ports.PORT_HEXES:
			var port: Variant = synced.get(hex, null)
			if not port is Dictionary:
				continue
			var port_row: Dictionary = port
			var cell := MapData.hex_at(game.map, hex) if has_game else {}
			var title := str(cell.get("city_name", "")) if cell.get("city_name", "") != null else ""
			if title == "" or title == "<null>":
				title = hex
			var cap_t := NavalPorts.port_capacity_t(port_row)
			var text := "%s %s：%sSP" % [_hex_label(hex), title, _sp_text(cap_t / 4.0)]
			if str(port_row.get("control", "")) == "":
				text += " 无控制"
			else:
				text += " %s" % str(SIDE_LABELS.get(str(port_row.get("control", "")), str(port_row.get("control", ""))))
			var hits := int(port_row.get("hits", 0))
			if port_row.get("fixedLate", false) == true:
				text += " 命中%d/4 不可修" % hits
			elif hits > 0:
				var repair_t := minf(4.0, cap_t)
				text += " 命中%d/4 修%sT" % [hits, _sp_text(repair_t)]
			if has_game and str(port_row.get("control", "")) != "":
				var owner_side := str(port_row.get("control", ""))
				if Match._port_enemy_zoc(state, game, hex, owner_side) \
						and not Match._port_zoc_negated(state, game, hex, owner_side):
					text += " 敌ZOC"
			chunks.append(text)
		if not chunks.is_empty():
			entries.append({"id": "ports", "title": "港口容量",
				"state": "%d 港" % chunks.size(), "detail": "；".join(chunks), "options": []})
	if OdessaBox.has_box({"meta": meta}) and state.get("odessaBox") is Dictionary:
		var box_info: Dictionary = state["odessaBox"]
		entries.append({"id": "odessa-box", "title": "Odessa Holding Box",
			"state": _odessa_status_text(state, box_info, meta),
			"detail": _odessa_detail_text(state, box_info, meta), "options": []})
	if meta.has("axis_coastal_drm"):
		var used := bool(state.get("axisCoastalDrmUsed", false))
		entries.append({"id": "axis-coastal-drm", "title": "海岸炮击支援",
			"state": "已使用" if used else ("+2 DRM" if int(state.get("turn", 1)) == 1 else "+1 DRM"),
			"options": []})
	return {"entries": entries}


## §1.6（1943–44）：塞瓦斯托波尔 F10.04 ↔ Constanta Box 护航航线状态与可运按钮（仅轴心移动阶段）。
static func _convoy_entry(state: Dictionary, game: Dictionary, has_game: bool,
		phase: String, actor: String) -> Dictionary:
	var status: Dictionary = Match.convoy_status(state)
	var used_text := "出 %s/2 · 入 %s/2" % [_sp_text(float(status.get("usedOut", 0.0))),
		_sp_text(float(status.get("usedIn", 0.0)))]
	var detail := "F10.04 ↔ Constanta Box，每向 2 RE，仅轴心移动阶段；单位须 Move 面在端点开始、整阶段停移"
	if Convoy.interdiction_active(state.get("markers", []), "soviet"):
		used_text += " · 苏军封锁 F4.01"
		detail += "；苏军封锁 F4.01 生效：海运 SP 损失一半（向上取整至 1T），海运战斗单位每步掷 1D6 1–2 损失一步"
	var block := ""
	var evac_allowed := false
	if has_game:
		block = Match.convoy_block_reason(state, game)
		evac_allowed = Match._soviet_ground_adjacent(state, game, Match.CONVOY_TERMINUS)
	if block != "":
		detail += "；停运：" + block
	elif has_game and not evac_allowed:
		detail += "；苏军地面单位尚未进入 F10.04 相邻格，地面单位不可撤出"
	else:
		evac_allowed = true
	var options: Array = []
	if has_game and actor == "axis" and phase == "movement" and block == "":
		if evac_allowed:
			for cand: Dictionary in Match.convoy_candidates(state, game, "out-of-crimea"):
				options.append({"label": "撤往 Constanta Box：%s（%s RE）" % [str(cand.get("ref", "")),
					_sp_text(float(cand.get("re", 0.0)))],
					"action": {"type": "convoy-sail", "direction": "out-of-crimea",
						"unitId": str(cand.get("id", ""))},
					"tooltip": "§1.6 护航出向：耗本回合出向运力，单位整阶段停移并落入 Constanta Box"})
		for cand: Dictionary in Match.convoy_candidates(state, game, "into-crimea"):
			options.append({"label": "运回 F10.04：%s（%s RE）" % [str(cand.get("ref", "")),
				_sp_text(float(cand.get("re", 0.0)))],
				"action": {"type": "convoy-sail", "direction": "into-crimea",
					"unitId": str(cand.get("id", ""))},
				"tooltip": "§1.6 护航入向：从 Constanta Box 运抵塞瓦斯托波尔港，本阶段停移"})
		var out_room := float(status.get("usedOut", 0.0)) + 1.0 <= Match.CONVOY_CAP
		var in_room := float(status.get("usedIn", 0.0)) + 1.0 <= Match.CONVOY_CAP
		if out_room and Match.convoy_supply_tokens(state, "out-of-crimea") >= 4:
			options.append({"label": "运 4SP 撤往 Constanta Box", "action": {"type": "convoy-sail",
				"direction": "out-of-crimea", "kind": "supply", "tokens": 4},
				"tooltip": "§1.6 补给经护航航线撤往 Constanta Box（4SP = 1 RE）"})
		if in_room and Match.convoy_supply_tokens(state, "into-crimea") >= 4:
			options.append({"label": "从 Constanta Box 运 4SP 入 F10.04", "action": {"type": "convoy-sail",
				"direction": "into-crimea", "kind": "supply", "tokens": 4},
				"tooltip": "§1.6 补给经护航航线运入塞瓦斯托波尔港（4SP = 1 RE）"})
	return {"id": "convoy-route", "title": "护航航线", "state": used_text,
		"detail": detail, "options": options}


static func _sp_text(value: float) -> String:
	if absf(value - roundf(value)) < 0.001:
		return str(int(roundf(value)))
	return str(snappedf(value, 0.01))


static func _hex_label(hex: String) -> String:
	return "F" + MapData.normalize_hex(hex)


static func _beachhead_candidates(state: Dictionary, game: Dictionary, side: String) -> Array:
	var control: Dictionary = state.get("control", {}) if state.get("control") is Dictionary else {}
	if Match._hq56_hex(state) == "":
		return []
	var out: Array = []
	for raw: Variant in control.keys():
		var hex := MapData.normalize_hex(str(raw))
		if hex == "" or str(control.get(raw, "")) != side:
			continue
		if Match._beachhead_hex_legal(state, game, side, hex):
			out.append(hex)
	out.sort()
	return out


static func _reserve_box(meta: Dictionary, state: Dictionary = {}) -> Dictionary:
	var boxes := []
	var pair: Array = [["soviet", "soviet", "苏军预备标记"], ["axis", "axis", "轴心预备标记"]]
	var odessa_on: bool = state.get("odessaBox") is Dictionary and OdessaBox.has_box({"meta": meta})
	var cont_raw: Variant = state.get("continuation", {})
	var reserve_extra := 0
	if cont_raw is Dictionary and bool((cont_raw as Dictionary).get("reserveAdded", false)):
		reserve_extra = 1
	for row: Array in pair:
		var raw: Variant = meta.get("reserve_markers_" + str(row[0]), null)
		if raw != null:
			var base_count := int(raw)
			var pool_extra := reserve_extra if str(row[0]) == "soviet" else 0
			var count := base_count + pool_extra
			var mods_raw: Variant = state.get("eventTurnMods", {})
			if str(row[0]) == "axis" and mods_raw is Dictionary \
					and int((mods_raw as Dictionary).get("turn", 0)) == int(state.get("turn", 1)):
				count = maxi(0, count - int((mods_raw as Dictionary).get("axisReservePenalty", 0)))
			var entry := {"id": row[0], "title": row[2], "countText": str(count), "items": []}
			if odessa_on and str(row[0]) == "soviet":
				var info: Dictionary = state["odessaBox"]
				var total := count
				var reserve_unlocked := OdessaBox.reserve_available(info)
				var available := pool_extra + (base_count if reserve_unlocked else 0)
				entry["countText"] = "%d/%d" % [available, total]
				if reserve_unlocked:
					entry["subtitle"] = "敖德萨盒 · 可用"
				elif int(info.get("hqLeftTurn", 0)) > 0:
					entry["subtitle"] = "敖德萨盒 · 第%d回合起可用" % int(info.get("reserveTurn", 0))
				else:
					entry["subtitle"] = "敖德萨盒 · 未可用"
			boxes.append(entry)
	if boxes.is_empty():
		var total: Variant = meta.get("reserve_markers", null)
		if total != null:
			boxes.append({"id": "all", "title": "预备标记", "countText": str(int(total) + reserve_extra),
				"items": []})
	return {"boxes": boxes}


## 3.6c 敖德萨盒：状态短语 + 账本事实（只投影账本，不写规则说明）。
static func _odessa_status_text(state: Dictionary, info: Dictionary, meta: Dictionary) -> String:
	if bool(info.get("purged", false)) == true:
		return "已封盒"
	if not bool(info.get("active", false)):
		return "未激活"
	var total := OdessaBox.withdraw_turns({"meta": meta})
	var turn := int(state.get("turn", 1))
	var remaining := OdessaBox.remaining_turns(turn, int(info.get("deadlineTurn", 0)))
	var round_index := clampi(total - remaining + 1, 1, total)
	return "撤离 第%d/%d回合" % [round_index, total]


static func _odessa_detail_text(state: Dictionary, info: Dictionary, meta: Dictionary) -> String:
	var box := OdessaBox.box_id({"meta": meta})
	var parts: Array = []
	var inside := OdessaBox.box_units(state, box).size()
	var evacuated: Variant = info.get("evacuated", [])
	var out_count := (evacuated as Array).size() if evacuated is Array else 0
	parts.append("盒内 %d · 已运出 %d" % [inside, out_count])
	if bool(info.get("purged", false)) == true:
		parts.append("第%d回合入死亡堆" % int(info.get("purgedTurn", 0)))
	parts.append("控制 %s" % ("轴心" if OdessaBox.control_side(info) == "axis" else "苏军"))
	if OdessaBox.reserve_available(info):
		parts.append("预备标志 可用")
	elif int(info.get("hqLeftTurn", 0)) > 0:
		parts.append("预备标志 第%d回合起可用" % int(info.get("reserveTurn", 0)))
	else:
		parts.append("预备标志 未可用")
	return " · ".join(parts)


static func _odessa_box_subtitle(state: Dictionary) -> String:
	var info: Dictionary = state["odessaBox"]
	var doc := _doc(str(state.get("scenarioId", "")), "data.json")
	var meta: Dictionary = doc.get("meta", {}) if doc.get("meta") is Dictionary else {}
	return "%s · %s" % [_odessa_status_text(state, info, meta), _odessa_detail_text(state, info, meta)]
## 05 专规：第 4 乌克兰方面军到达骰 / 姿态激活骰的投影（行与按钮）。
static func _fourth_ukrainian(state: Dictionary, data: Dictionary, phase: String,
		actor: String) -> Dictionary:
	var rows: Array = []
	var options: Array = []
	if not FourthUkrainian.has_flow(data):
		return {"rows": rows, "options": options}
	var raw_fu: Variant = state.get("fourthUkrainian", {})
	var fu: Dictionary = raw_fu if raw_fu is Dictionary else {}
	var arrived := bool(fu.get("arrived", false))
	var date := str(state.get("date", ""))
	var row := FourthUkrainian.schedule_row(data, date)
	var rolled: Dictionary = fu.get("rolled", {}) if fu.get("rolled") is Dictionary else {}
	if arrived:
		rows.append({"label": "4 Ukr 到达", "value": "第 %d 回合到场" % int(fu.get("arrivedTurn", 0))})
	else:
		var window := "本回合无到达窗口"
		if not row.is_empty():
			window = "自动到场" if FourthUkrainian.automatic(row) \
				else "1D6 命中 %s" % str(row.get("arrives_on", []))
		rows.append({"label": "4 Ukr 到达", "value": "未到场（%s）" % window})
	var posture := str(fu.get("posture", ""))
	if not posture.is_empty():
		var posture_label := "Regrouping" if posture == "regrouping" else "Offensive"
		if posture == "offensive":
			posture_label += "（第 %d 回合）" % int(fu.get("activationTurn", 0))
		rows.append({"label": "4 Ukr 姿态", "value": posture_label})
	if bool(fu.get("pendingActivation", false)):
		rows.append({"label": "4 Ukr 待激活",
			"value": "轴心进入/攻击乌克兰格——下一苏军玩家回合转 Offensive"})
	var roll_dates: Array = rolled.keys()
	roll_dates.sort()
	for raw_date: Variant in roll_dates:
		var roll_value := int(rolled[raw_date])
		rows.append({"label": "4 Ukr 到达骰 %s" % str(raw_date),
			"value": "自动" if roll_value <= 0 else "1D6=%d" % roll_value})
	if actor != "soviet" or phase != "reinforcement" or str(state.get("outcome", "")) != "":
		return {"rows": rows, "options": options}
	if not arrived:
		if not row.is_empty() and not rolled.has(date):
			if FourthUkrainian.automatic(row):
				options.append({"label": "第 4 乌克兰方面军到场",
					"action": {"type": "roll-fourth-ukrainian-arrival"},
					"tooltip": "印刷最后一档（%s）若仍未到场即自动到场，并落 F15.29/F20.27/F31.28" % str(row.get("date", ""))})
			else:
				options.append({"label": "掷 4 Ukr 到达骰",
					"action": {"type": "roll-fourth-ukrainian-arrival"},
					"tooltip": "1D6 命中 %s 即到场，并把「Turn of Arrival」整块落到印刷格" % str(row.get("arrives_on", []))})
		return {"rows": rows, "options": options}
	var turn := int(state.get("turn", 1))
	if turn < int(fu.get("arrivedTurn", 0)) + 2:
		return {"rows": rows, "options": options}
	if posture == "offensive" and int(fu.get("activationTurn", 0)) == turn:
		return {"rows": rows, "options": options}
	if FourthUkrainian.block(data, FourthUkrainian.CH_ACTIVATION_CHECK).is_empty():
		return {"rows": rows, "options": options}
	var hq_refs: Array = fu.get("hqs", []) if fu.get("hqs") is Array else []
	var hq_hexes: Array = []
	var raw_units: Variant = state.get("units", {})
	if raw_units is Dictionary:
		for raw_id: Variant in (raw_units as Dictionary).keys():
			var raw_unit: Variant = (raw_units as Dictionary)[raw_id]
			if not raw_unit is Dictionary:
				continue
			var unit: Dictionary = raw_unit
			if str(unit.get("side", "")) != "soviet" or not hq_refs.has(str(unit.get("ref", ""))):
				continue
			var hex := MapData.normalize_hex(str(unit.get("hex", "")))
			if not hex.is_empty() and not hq_hexes.has(hex):
				hq_hexes.append(hex)
	hq_hexes.sort()
	for hex: Variant in hq_hexes:
		options.append({"label": "掷 4 Ukr 激活骰（→F%s）" % str(hex),
			"action": {"type": "roll-fourth-ukrainian-activation", "hqHex": str(hex)},
			"tooltip": "2D6 命中 11-12 即本回合进攻姿态，并把拆分单位与 3 SP 放到该 HQ 格"})
	return {"rows": rows, "options": options}
