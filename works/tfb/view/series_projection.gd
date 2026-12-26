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
const CAMPAIGN_CITY_LABELS := {"Minsk": "明斯克", "Vilnius": "维尔纽斯", "Vitebsk": "维捷布斯克",
	"Orsha": "奥尔沙", "Gomel": "戈梅尔", "Mogilev": "莫吉廖夫", "Pinsk": "平斯克", "Polotsk": "波洛茨克",
	"Borisov": "鲍里索夫", "Gorodok": "戈罗多克", "Bobruisk": "博布鲁伊斯克"}
const GRANT_KIND_LABELS := {"rp": "补员", "points": "点数", "marker": "标记"}
const FIGHTING_RETREAT_CITIES := [["Gomel", "戈梅尔"], ["Rechitsa", "列奇察"],
	["Zlobhin", "日洛宾"], ["Mozyr", "莫济里"]]
const OCCUPIER_LABELS := {"soviet": "苏军", "axis": "德军"}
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
			_weather_victory(state, objectives, meta, runtime)),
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
	var refs: Array = []
	var raw_refs: Variant = runtime.get("frontHqs", null)
	if raw_refs is Array:
		for item: Variant in (raw_refs as Array):
			if str(item) != "" and not refs.has(str(item)):
				refs.append(str(item))
	if refs.is_empty() and str(runtime.get("frontHq", "")) != "":
		refs.append(str(runtime.get("frontHq", "")))
	var multi := refs.size() > 1
	var posture_default := str(runtime.get("frontPosture", ""))
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	var soviet_reinforcement := str(cursor.get("phase", "")) == "reinforcement" \
		and str(cursor.get("phasing", "")) == "soviet"
	var barrage := _front_barrage_projection(state, runtime)
	var front_refs_done := {}
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if not refs.has(str(unit.get("ref", ""))):
			continue
		front_refs_done[str(unit.get("ref", ""))] = true
		var posture := str(unit.get("posture", posture_default))
		var turns := int(unit.get("turnsInPosture", runtime.get("frontPostureTurns", 0)))
		fronts.append(_front_card(str(unit.get("id", "front-hq")), str(unit.get("ref", "")),
			str(SIDE_LABELS.get(str(unit.get("side", "")), "")), posture, turns, soviet_reinforcement, multi))
	## 07 退却：方面军指挥部无实体算子，按 runtime.frontHqAnchors 虚拟锚点投影（不占 units）。
	var raw_anchors: Variant = state.get("frontHqAnchors", [])
	if raw_anchors is Array:
		for raw_anchor: Variant in (raw_anchors as Array):
			if not raw_anchor is Dictionary:
				continue
			var anchor: Dictionary = raw_anchor
			var anchor_ref := str(anchor.get("ref", ""))
			if anchor_ref == "" or front_refs_done.has(anchor_ref):
				continue
			if not refs.is_empty() and not refs.has(anchor_ref):
				continue
			fronts.append(_front_card(str(anchor.get("id", anchor_ref)), anchor_ref,
				str(SIDE_LABELS.get(str(anchor.get("side", "")), "")),
				str(anchor.get("posture", posture_default)), int(anchor.get("turnsInPosture", 0)),
				soviet_reinforcement, true))
	if fronts.is_empty() and posture_default != "":
		var turns := int(runtime.get("frontPostureTurns", 0))
		for ref: Variant in (refs if not refs.is_empty() else [""]):
			var title := str(ref) if str(ref) != "" else "方面军"
			fronts.append(_front_card("front" if not multi else "front:%s" % str(ref), title, "",
				posture_default, turns, soviet_reinforcement, multi))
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
		turns: int, soviet_reinforcement: bool, with_unit: bool = false) -> Dictionary:
	var label := str(POSTURE_LABELS.get(posture, posture))
	var target := "regrouping" if posture == "offensive" else "offensive"
	var can_switch := soviet_reinforcement and turns >= 3
	var badges := []
	if posture == "offensive" and turns >= 9:
		badges.append("须转整编")
	var action := {"type": "front-posture", "posture": target}
	if with_unit:
		action["unitId"] = id
	var option := {
		"label": "转" + str(POSTURE_LABELS.get(target, target)),
		"action": action,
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
			and int((raw_status as Dictionary).get("turn", -1)) == turn \
			else {"sp": 0, "alerts": 0, "pax": 0, "draws": []}
		var need_sp := int(config.get("sp", 0))
		var need_alert := int(config.get("alertDraws", 0))
		var need_pax := int(config.get("pax", 0))
		var placed_sp := int(status.get("sp", 0))
		var drawn_alerts := int(status.get("alerts", 0))
		var placed_pax := int(status.get("pax", 0))
		var summary_parts: Array = ["SP %d/%d" % [placed_sp, need_sp]]
		if need_pax > 0:
			summary_parts.append("Pax %d/%d" % [placed_pax, need_pax])
		summary_parts.append("Alert %d/%d" % [drawn_alerts, need_alert])
		rows.append({"label": "轴心增援", "value": " · ".join(summary_parts)})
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
			var left_pax := maxi(0, need_pax - placed_pax)
			if (left_sp > 0 or left_alert > 0 or left_pax > 0) and hqs.is_empty():
				lines.append("轴心增援：没有处于追溯补给中的 HQ，无法放置")
			for raw_hex: Variant in hqs:
				var hex := str(raw_hex)
				if left_sp >= 1:
					options.append({"label": "1 SP·%s" % hex, "action": {
						"type": "tfb-reinforce-sp", "hex": hex, "sp": 1}})
				if left_sp >= 2:
					options.append({"label": "2 SP·%s" % hex, "action": {
						"type": "tfb-reinforce-sp", "hex": hex, "sp": 2}})
				if left_pax > 0:
					for pax_amount in range(1, left_pax + 1):
						options.append({"label": "%d Pax·%s" % [pax_amount, hex], "action": {
							"type": "tfb-reinforce-pax", "hex": hex, "pax": pax_amount}})
				if left_alert > 0:
					options.append({"label": "抽 Alert·%s" % hex, "action": {
						"type": "tfb-reinforce-alert", "hex": hex}})
	var soviet_config: Dictionary = state.get("sovietArrival", {}) \
		if state.get("sovietArrival") is Dictionary else {}
	var soviet_at := str(soviet_config.get("at", ""))
	if soviet_at == "perHq" and int(soviet_config.get("sp", 0)) > 0:
		var s_turn := int(state.get("turn", 1))
		var raw_s: Variant = state.get("sovietReinforcement", {})
		var s_status: Dictionary = raw_s if raw_s is Dictionary \
			and int((raw_s as Dictionary).get("turn", -1)) == s_turn \
			else {"turn": s_turn, "sp": 0, "places": [], "pax": 0, "hqs": []}
		var legal_hqs: Array = state.get("sovietPerHqHqs", []) \
			if state.get("sovietPerHqHqs") is Array else []
		var done_hqs: Array = s_status.get("hqs", []) if s_status.get("hqs") is Array else []
		var placed_hqs := done_hqs.size()
		var expected_hqs := maxi(legal_hqs.size(), placed_hqs)
		var s_pax := int(s_status.get("pax", 0))
		var need_pax := int(soviet_config.get("pax", 0))
		rows.append({"label": "苏军增援",
			"value": "每个追补集团军 HQ 各 1 SP（已发 %d/%d）· Pax %d/%d" % [
				placed_hqs, expected_hqs, s_pax, need_pax]})
		if str(view.get("phase", "")) == "reinforcement" and str(view.get("actor", "")) == "soviet":
			var left_hqs := 0
			for raw_hq: Variant in legal_hqs:
				if not raw_hq is Dictionary:
					continue
				var hq: Dictionary = raw_hq
				var hq_id := str(hq.get("unitId", ""))
				if done_hqs.has(hq_id):
					continue
				left_hqs += 1
				options.append({"label": "1 SP·%s（%s）" % [str(hq.get("hex", "")), str(hq.get("ref", ""))],
					"action": {"type": "tfb-reinforce-soviet-sp", "unitId": hq_id,
						"hex": str(hq.get("hex", "")), "sp": 1}})
			if s_pax < need_pax:
				options.append({"label": "领取 Pax（%d/%d）" % [s_pax + 1, need_pax],
					"action": {"type": "tfb-reinforce-soviet-pax"}})
			if left_hqs == 0 and s_pax >= need_pax:
				lines.append("苏军增援：本回合各追补集团军 HQ 的 1 SP 与 Pax 均已领取")
	elif soviet_at == "armyHq" and int(soviet_config.get("sp", 0)) > 0:
		var s_total := int(soviet_config.get("sp", 0))
		var s_turn := int(state.get("turn", 1))
		var raw_s: Variant = state.get("sovietReinforcement", {})
		var s_placed := 0
		if raw_s is Dictionary and int((raw_s as Dictionary).get("turn", -1)) == s_turn:
			s_placed = int((raw_s as Dictionary).get("sp", 0))
		rows.append({"label": "苏军补员", "value": "SP %d/%d" % [s_placed, s_total]})
		if str(view.get("phase", "")) == "reinforcement" and str(view.get("actor", "")) == "soviet" \
				and s_placed < s_total:
			var s_hqs: Array = state.get("sovietReinforcementHqs", []) \
				if state.get("sovietReinforcementHqs") is Array else []
			var s_left := s_total - s_placed
			if s_hqs.is_empty():
				lines.append("苏军补员：没有处于追溯补给中的集团军 HQ，无法放置")
			for raw_hex: Variant in s_hqs:
				var hex := str(raw_hex)
				for sp_amount in range(1, mini(s_left, 3) + 1):
					options.append({"label": "%d SP·%s" % [sp_amount, hex], "action": {
						"type": "tfb-reinforce-soviet-sp", "hex": hex, "sp": sp_amount}})
	var raw_withdrawals: Variant = state.get("withdrawals", [])
	if raw_withdrawals is Array:
		for raw_wd: Variant in (raw_withdrawals as Array):
			if not raw_wd is Dictionary:
				continue
			var wd: Dictionary = raw_wd
			var wd_side := str(SIDE_LABELS.get(str(wd.get("side", "")), str(wd.get("side", ""))))
			var moved := (wd.get("unitIds", []) as Array).size() if wd.get("unitIds") is Array else 0
			rows.append({"label": "%s 撤编 · %s" % [wd_side, str(wd.get("ref", ""))],
				"value": ("已移出 %d 枚（%s）" % [moved, str(wd.get("date", ""))]) if moved > 0 \
					else "已移出（死堆/减员，%s）" % str(wd.get("date", ""))})
	var raw_grants: Variant = state.get("arrivalGrants", [])
	if raw_grants is Array:
		for raw_grant: Variant in (raw_grants as Array):
			if raw_grant is Dictionary:
				rows.append({"label": "到达补员记账",
					"value": "%s（%s）" % [str((raw_grant as Dictionary).get("note", "")).trim_prefix("src: "),
						str((raw_grant as Dictionary).get("date", ""))]})
	if meta.get("no_replacements", false) == true:
		lines.append("本剧本禁止补员")
	elif meta.has("variable_repls"):
		var raw: Variant = meta.get("variable_repls")
		if raw is Dictionary:
			for side: Variant in (raw as Dictionary).keys():
				lines.append("%s：%s" % [str(SIDE_LABELS.get(str(side), str(side))), str((raw as Dictionary)[side])])
		elif raw is String or raw is Array:
			lines.append(str(raw))
	for row: Variant in _arrival_rows(state, view):
		rows.append(row)
	return {"window": {"title": "补员与增援", "rows": rows, "lines": lines, "options": options}}


## 剧本到达表（OCS 13.6）：当日条目及落盘状态；放置控件走作品层对局控件，不占 L2 按钮行。
## 撤离（withdraw）与补员记账（rp/points/marker）条目不进落点流程，按台账显示已办/待办；
## 带 condition 的条件块不进常态到达流程，投影也不列为待放置。
static func _arrival_rows(state: Dictionary, view: Dictionary) -> Array:
	var out: Array = []
	var scenario_id := str(state.get("scenarioId", ""))
	if scenario_id.is_empty():
		return out
	var parsed := JsonFile.read(ROOT + scenario_id + "/reinforcements.json")
	if not parsed.ok or not parsed.value.document is Array:
		return out
	var date := str(view.get("date", state.get("date", "")))
	var placed := {}
	var raw_placed: Variant = state.get("arrivalsPlaced", [])
	if raw_placed is Array:
		for raw: Variant in raw_placed:
			if raw is Dictionary:
				placed[str((raw as Dictionary).get("key", ""))] = str((raw as Dictionary).get("hex", ""))
	var granted := {}
	var raw_grants: Variant = state.get("arrivalGrants", [])
	if raw_grants is Array:
		for raw: Variant in raw_grants:
			if raw is Dictionary:
				granted[str((raw as Dictionary).get("key", ""))] = true
	var withdrawn := {}
	var raw_withdrawals: Variant = state.get("withdrawals", [])
	if raw_withdrawals is Array:
		for raw: Variant in raw_withdrawals:
			if raw is Dictionary:
				withdrawn["%s|%s|%s" % [str((raw as Dictionary).get("date", "")),
					str((raw as Dictionary).get("side", "")), str((raw as Dictionary).get("ref", ""))]] = true
	var seq_by_side := {}
	for raw_group: Variant in (parsed.value.document as Array):
		if not raw_group is Dictionary:
			continue
		var group: Dictionary = raw_group
		var side := str(group.get("side", ""))
		if str(group.get("date", "")) != date:
			continue
		seq_by_side[side] = int(seq_by_side.get(side, -1)) + 1
		var group_seq := int(seq_by_side[side])
		if str(group.get("condition", "")) != "":
			continue
		var group_phase := str(group.get("phase", "reinforce"))
		var entries: Array = group.get("entries", []) if group.get("entries") is Array else []
		for entry_index in entries.size():
			if not entries[entry_index] is Dictionary:
				continue
			var entry: Dictionary = entries[entry_index]
			var raw_ref: Variant = entry.get("ref", null)
			var ref := str(raw_ref) if raw_ref != null else ""
			var note := str(entry.get("note", "")) if entry.get("note", null) != null else ""
			var entry_kind := str(entry.get("kind", ""))
			var side_label := str(SIDE_LABELS.get(side, side))
			var label_ref := ref if ref != "" else note.trim_prefix("src: ")
			if group_phase == "withdraw" or entry_kind == "withdraw":
				var wd_key := "%s|%s|%s" % [date, side, ref]
				out.append({"label": "%s 撤离 · %s" % [side_label, label_ref],
					"value": "已撤离" if withdrawn.has(wd_key) else "待撤离（%s）" % date})
				continue
			if entry_kind != "":
				var grant_key := "%s|%s|%d|%d" % [date, side, group_seq, entry_index]
				var kind_label := str(GRANT_KIND_LABELS.get(entry_kind, entry_kind))
				out.append({"label": "%s 到达 · %s" % [side_label, label_ref],
					"value": ("已记账（%s）" % kind_label) if granted.has(grant_key) else "待记账（%s）" % date})
				continue
			var placed_hex := str(placed.get("%s|%s|%d|%d" % [date, side, group_seq, entry_index], ""))
			var status := "已到达 %s" % placed_hex if placed_hex != "" \
				else "待放置（%s）" % str(group.get("channel", ""))
			out.append({"label": "%s 到达 · %s" % [side_label, label_ref], "value": status})
	return out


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


static func _weather_victory(state: Dictionary, objectives: Dictionary, meta: Dictionary,
		runtime: Dictionary = {}) -> Dictionary:
	var weather: Variant = state.get("weather", {})
	var rows := []
	if weather is Dictionary:
		var w: Dictionary = weather
		for pair: Array in [["ground", "地面"], ["flight", "飞行"], ["ice", "冰面"]]:
			var key: String = pair[0]
			if not w.has(key):
				continue
			var value: Variant = w[key]
			## 1.8a 四月泥泞终局时 Weather.resolve 不裁定飞行天气（flight = null），投影跳过空值行。
			if value == null:
				continue
			if key == "ice":
				rows.append({"label": pair[1], "value": "已冻结" if value == true else "未冻结"})
			else:
				rows.append({"label": pair[1], "value": str(WEATHER_LABELS.get(str(value), str(value)))})
	## 剧本 7：受限苏军单位状态（轴心先攻击或 1943-11-19 到期解除）。
	var restricted_units: Variant = state.get("restrictedUnits", [])
	if restricted_units is Array and not (restricted_units as Array).is_empty():
		var restrictions: Dictionary = runtime.get("restrictions", {}) \
			if runtime.get("restrictions") is Dictionary else {}
		var release_date := str(restrictions.get("releaseDate", ""))
		if bool(state.get("restrictedReleased", false)):
			var reason := str(state.get("restrictedRelease", ""))
			var reason_label := "轴心攻击触发" if reason == "axis-attack" else (
				"%s 到期" % release_date if reason == "date" and release_date != "" else reason)
			rows.append({"label": "受限单位", "value": "已解除（%d 枚；%s）" % [
				(restricted_units as Array).size(), reason_label]})
		else:
			rows.append({"label": "受限单位", "value": "%d 枚未解除（轴心攻击或 %s 自动解除）" % [
				(restricted_units as Array).size(), release_date]})
	var victory := {}
	var outcome := str(state.get("outcome", ""))
	var saved: Dictionary = state.get("victory", {}) if state.get("victory") is Dictionary else {}
	var active_winner := outcome if outcome != "" else str(saved.get("winner", ""))
	var terminal: Dictionary = objectives.get("terminal", {}) if objectives.get("terminal") is Dictionary else {}
	if not terminal.is_empty():
		var bands := []
		var raw_bands: Variant = terminal.get("bands", [])
		var active_level := str(saved.get("level", ""))
		if raw_bands is Array:
			for raw: Variant in (raw_bands as Array):
				if raw is Dictionary:
					var band: Dictionary = raw
					var band_level := str(band.get("level", ""))
					var is_active := str(band.get("winner", "")) == active_winner \
						and (band_level == "" or active_level == "" or band_level == active_level)
					bands.append({"range": "", "label": "%s：%s" % [
						str(SIDE_LABELS.get(str(band.get("winner", "")), str(band.get("winner", "平局")))),
						str(band.get("label", ""))],
						"active": is_active})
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
	if not saved.has("sovietVP") and not saved.has("axisVP"):
		return str(saved.get("label", ""))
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
	if str(facts.get("mode", "")) == "campaign":
		var cities: Dictionary = facts.get("cities", {}) if facts.get("cities") is Dictionary else {}
		var rows := []
		for raw_name: Variant in cities:
			var city: Dictionary = cities[raw_name] if cities[raw_name] is Dictionary else {}
			var city_name := str(CAMPAIGN_CITY_LABELS.get(str(raw_name), str(raw_name)))
			var held: bool = city.get("held", false) == true
			var value := "未控制 / 0 VP"
			if held:
				value = "已控制 / %d VP" % int(city.get("points", 0))
			rows.append({"label": "苏军·%s" % city_name, "value": value})
		var army_hq := int(facts.get("armyHqLosses", 0))
		var army_group_hq := int(facts.get("armyGroupHqLosses", 0))
		rows.append({"label": "苏军·消灭集团军/坦克集团军 HQ",
			"value": "%d 个 / %d VP" % [army_hq, army_hq]})
		rows.append({"label": "苏军·消灭中央集团军群 HQ",
			"value": "%d 个 / %d VP" % [army_group_hq, army_group_hq * 2]})
		rows.append({"label": "苏军·≥4RE 军西缘退出（未接线）",
			"value": "%d 个 / %d VP" % [int(facts.get("westExitCorps", 0)), int(facts.get("westExitCorps", 0))]})
		rows.append({"label": "紧急增援 / STAVKA 呼吁（未接线）",
			"value": "%d VP" % int(facts.get("eventVP", 0))})
		return rows
	if str(facts.get("mode", "")) == "fighting-retreat":
		var cities: Dictionary = facts.get("cities", {}) if facts.get("cities") is Dictionary else {}
		var rows := []
		for pair: Array in FIGHTING_RETREAT_CITIES:
			var city: Dictionary = cities.get(pair[0], {}) if cities.get(pair[0]) is Dictionary else {}
			var points := int(city.get("points", 0))
			var last := str(city.get("lastOccupier", ""))
			var held: bool = city.get("held", false) == true
			var value := "未被占领 / 0 VP"
			if held:
				value = "苏军最后占领 / %d VP" % points
			elif last != "":
				value = "%s最后占领 / 0 VP" % str(OCCUPIER_LABELS.get(last, last))
			rows.append({"label": "苏军·%s（%s）" % [str(pair[1]), str(city.get("hex", ""))],
				"value": value})
		var hq_destroyed := int(facts.get("germanHqDestroyed", 0))
		var hq_vp := float(facts.get("hqVP", 0.5 * float(hq_destroyed)))
		rows.append({"label": "苏军·消灭德军 HQ",
			"value": "%d 个 / %s VP" % [hq_destroyed, _vp_text(hq_vp)]})
		rows.append({"label": "苏军·四城得分",
			"value": "%d VP" % int(facts.get("cityVP", 0))})
		return rows
	if facts.has("sovietBothVitebsk"):
		var soviet_both: bool = facts.get("sovietBothVitebsk", false) == true
		var axis_any: bool = facts.get("axisOccupiesVitebsk", false) == true
		var axis_traced: bool = facts.get("axisTraceWithoutKessel", false) == true
		var axis_kessel: bool = facts.get("axisTraceKesselOnly", false) == true
		return [
			{"label": "苏军·占维捷布斯克两格", "value": "已达成" if soviet_both else "未达成"},
			{"label": "轴心·占维捷布斯克格", "value": "占一格或两格" if axis_any else "未占格"},
			{"label": "轴心·无需 Kessel HQ 的追溯补给", "value": "已满足" if axis_traced \
				else ("仅靠 Kessel HQ" if axis_kessel else "未满足")},
		]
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