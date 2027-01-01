extends RefCounted

## L3（东线联动层）：正式合并初设的盘面投影。
## 只把 `merged_campaign.gd` 的回合状态整理成东线家族专规 UI（L2）契约里的 UiView 形状：
## 公共字段（date/turn/phase/actor/footer/hex/stacks）、阶段标题、双组天气、盘面算子堆叠、
## 空军基地、到达待办、盒内计数与控制统计。本文件不判规则、不改状态、不渲染控件，
## 也不提供动作按钮——共享动作链与命令入口接入前，界面只显示盘面与待办。
const Contract := preload("res://scripts/view/series_l2_ui/series_l2_contract.gd")
const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")
const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")

const WORK_ID := "linked-campaigns"
const SIDE_LABELS := {"soviet": "苏军", "axis": "德军"}
const PHASE_LABELS := {
	"aircraft-refit": "航空整备", "reinforcement": "增援", "movement": "移动", "supply": "补给",
	"reaction": "反应", "combat": "战斗", "exploitation": "进击", "cleanup": "清理",
}
const WORK_LABELS := {"tfb": "被遗忘的战役", "third-winter": "第三个冬天", "crimea": "克里米亚"}
const GROUND_LABELS := {"dry": "干燥", "mud": "泥泞", "freeze": "冻结", "deep-freeze": "深冻"}
const FLIGHT_LABELS := {"normal": "正常飞行", "limited": "有限飞行", "none": "禁飞"}
const LOG_TAIL := 12


## 投影入口：传 `merged_campaign.gd::build` 的 game 字典，返回可交给 L2 契约校验的视图。
static func project(game: Dictionary) -> Dictionary:
	var orphans := {"units": 0, "air": 0, "markers": 0}
	var stacks: Array = _stacks(game, orphans)
	var common := {
		"date": str(game.get("date", "")),
		"turn": int(game.get("turn", 1)),
		"phase": str(game.get("phase", "")),
		"actor": MergedCampaign.phase_actor(game),
		"footer": _footer(game),
		"hex": {"id": ""},
		"stacks": stacks.duplicate(true),
	}
	var weather := _weather(game)
	var modules := _modules(game, weather)
	return {
		"workId": WORK_ID,
		"campaignId": str(game.get("campaignId", "")),
		"openingId": str(game.get("openingId", "")),
		"title": str(game.get("title", "")),
		"common": common,
		"modules": modules,
		"header": _header(game),
		"weather": weather,
		"stacks": stacks,
		"airbases": _airbases(game),
		"arrivals": _arrivals(game),
		"boxes": _boxes(game, orphans),
		"control": _control(game),
		"log": _log_tail(game),
	}


## 契约自检：供用例与界面宿主在渲染前确认投影形状（不判规则）。
static func validate(view: Dictionary) -> Dictionary:
	return Contract.validate_view(view)


static func _header(game: Dictionary) -> Dictionary:
	var phase := str(game.get("phase", ""))
	var actor := MergedCampaign.phase_actor(game)
	var dates: Array = game.get("turnDates", []) if game.get("turnDates") is Array else []
	return {
		"campaignId": str(game.get("campaignId", "")),
		"openingId": str(game.get("openingId", "")),
		"title": str(game.get("title", "")),
		"firstSide": str(game.get("firstSide", "")),
		"secondSide": str(game.get("secondSide", "")),
		"phasing": str(game.get("phasing", "")),
		"phase": phase,
		"phaseLabel": str(PHASE_LABELS.get(phase, phase)),
		"actor": actor,
		"actorLabel": str(SIDE_LABELS.get(actor, actor)),
		"turn": int(game.get("turn", 1)),
		"date": str(game.get("date", "")),
		"turns": dates.size(),
		"end": str(dates[-1]) if not dates.is_empty() else "",
		"terminalTurn": int(_terminal(game).get("turn", 0)),
		"over": bool(game.get("over", false)),
		"outcome": (game.get("outcome", {}) as Dictionary).duplicate(true) \
			if game.get("outcome") is Dictionary else {},
	}


static func _footer(game: Dictionary) -> Dictionary:
	var dates: Array = game.get("turnDates", []) if game.get("turnDates") is Array else []
	return {
		"turns": dates.size(),
		"start": str(dates[0]) if not dates.is_empty() else str(game.get("date", "")),
		"end": str(dates[-1]) if not dates.is_empty() else "",
		"campaign": str(game.get("campaignId", "")),
	}


static func _terminal(game: Dictionary) -> Dictionary:
	var objectives: Dictionary = game.get("objectives", {}) if game.get("objectives") is Dictionary else {}
	return objectives.get("terminal", {}) if objectives.get("terminal") is Dictionary else {}


## 双组天气：键为地图组（`tfb` / `third-winter` / `crimea`），值带中文标签。
## 未取到槽位的组不补造数值，只保留可空字段。
static func _weather(game: Dictionary) -> Dictionary:
	var out := {}
	var raw: Variant = game.get("weatherByGroup", {})
	if not raw is Dictionary:
		return out
	var groups: Array = (raw as Dictionary).keys()
	groups.sort()
	for raw_group: Variant in groups:
		var group := str(raw_group)
		var row: Variant = (raw as Dictionary)[raw_group]
		if not row is Dictionary:
			continue
		var ground := str((row as Dictionary).get("ground", ""))
		var flight := str((row as Dictionary).get("flight", ""))
		out[group] = {
			"group": group,
			"work": str(WORK_LABELS.get(group, group)),
			"ground": ground,
			"flight": flight,
			"groundLabel": str(GROUND_LABELS.get(ground, ground)),
			"flightLabel": str(FLIGHT_LABELS.get(flight, flight)),
		}
	return out


## 盘面堆叠：只列有内容的格（地面单位 / 飞机 / 标记），按世界格号排序；
## 盒内与未落位条目不进 stacks，只在 `boxes` 里计数。
## 判为在盘却不在封版地图格内的条目记入 `orphans` 计数，不静默丢弃。
static func _stacks(game: Dictionary, orphans: Dictionary) -> Array:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var cells: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var by_hex := {}
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	for raw: Variant in units.values():
		var unit: Dictionary = raw
		if not _on_map(unit):
			continue
		var hex := str(unit.get("hex", ""))
		if not cells.has(hex):
			orphans["units"] = int(orphans.get("units", 0)) + 1
			continue
		var entry: Dictionary = _stack(by_hex, hex)
		(entry["units"] as Array).append({
			"id": str(unit.get("id", "")), "ref": str(unit.get("ref", "")),
			"name": str(unit.get("name", unit.get("ref", ""))),
			"side": str(unit.get("side", "")), "work": str(unit.get("work", "")),
			"kind": str(unit.get("kind", "unit")), "combat": bool(unit.get("combat", false)),
			"steps": int(unit.get("steps", unit.get("printedSteps", 1))),
			"mode": str(unit.get("mode", "combat")),
		})
	if game.get("aircraft") is Dictionary:
		for raw: Variant in (game.get("aircraft") as Dictionary).values():
			var plane: Dictionary = raw
			var hex := str(plane.get("hex", ""))
			if hex == "" or str(plane.get("status", "")) == "withdrawn":
				continue
			if not cells.has(hex):
				orphans["air"] = int(orphans.get("air", 0)) + 1
				continue
			var entry: Dictionary = _stack(by_hex, hex)
			(entry["air"] as Array).append({
				"id": str(plane.get("id", "")), "ref": str(plane.get("ref", "")),
				"name": str(plane.get("name", plane.get("ref", ""))),
				"side": str(plane.get("side", "")), "work": str(plane.get("work", "")),
				"reduced": bool(plane.get("reduced", false)),
			})
	if game.get("markers") is Array:
		for raw: Variant in game.get("markers", []):
			var marker: Dictionary = raw
			var hex := str(marker.get("hex", ""))
			if hex == "":
				continue
			if not cells.has(hex):
				orphans["markers"] = int(orphans.get("markers", 0)) + 1
				continue
			var entry: Dictionary = _stack(by_hex, hex)
			(entry["markers"] as Array).append({
				"id": str(marker.get("id", "")), "ref": str(marker.get("ref", "")),
				"name": str(marker.get("name", marker.get("ref", ""))),
				"side": str(marker.get("side", "")), "work": str(marker.get("work", "")),
			})
	var keys: Array = by_hex.keys()
	keys.sort()
	var out: Array = []
	for key: String in keys:
		var entry: Dictionary = by_hex[key]
		for section: String in ["units", "air", "markers"]:
			(entry[section] as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return str(a.get("id", "")) < str(b.get("id", "")))
		out.append(entry)
	return out


static func _stack(by_hex: Dictionary, hex: String) -> Dictionary:
	if not by_hex.has(hex):
		by_hex[hex] = {"hex": hex, "side": "", "units": [], "air": [], "markers": []}
	return by_hex[hex]


static func _on_map(unit: Dictionary) -> bool:
	if str(unit.get("hex", "")) == "":
		return false
	if str(unit.get("status", "")) != "on-map":
		return false
	return not bool(unit.get("destroyed", false)) and not bool(unit.get("eliminated", false))


static func _airbases(game: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = game.get("airBases", {})
	if not raw is Dictionary:
		return out
	var keys: Array = (raw as Dictionary).keys()
	keys.sort()
	for raw_hex: Variant in keys:
		var hex := str(raw_hex)
		var base: Variant = (raw as Dictionary)[raw_hex]
		if not base is Dictionary:
			continue
		out.append({
			"hex": hex, "side": str((base as Dictionary).get("side", "")),
			"level": int((base as Dictionary).get("level", 0)),
			"markerId": str((base as Dictionary).get("markerId", "")),
			"ref": str((base as Dictionary).get("ref", "")),
		})
	return out


## 到达待办：直接复用运行层的增援阶段闸门（非增援阶段/非行动方一律空表），
## 只补中文侧别标签，不改条目判据。
static func _arrivals(game: Dictionary) -> Dictionary:
	var actor := MergedCampaign.phase_actor(game)
	var blocks: Array = []
	var entries := 0
	for raw: Variant in MergedCampaign.arrival_blocks(game):
		var block: Dictionary = raw
		var rows: Array = []
		for raw_entry: Variant in block.get("entries", []):
			var entry: Dictionary = raw_entry
			rows.append({
				"ref": str(entry.get("ref", "")), "unitId": str(entry.get("unitId", "")),
				"qty": int(entry.get("qty", 1)), "kind": str(entry.get("kind", "")),
				"note": str(entry.get("note", "")), "sourceDb": str(entry.get("sourceDb", "")),
				"inPlay": bool(entry.get("inPlay", false)),
				"definitionMissing": bool(entry.get("definitionMissing", false)),
				"resource": bool(entry.get("resource", false)),
			})
			entries += 1
		blocks.append({
			"key": str(block.get("key", "")), "index": int(block.get("index", 0)),
			"date": str(block.get("date", "")), "side": str(block.get("side", "")),
			"phase": str(block.get("phase", "")), "channel": str(block.get("channel", "")),
			"sourceDb": str(block.get("sourceDb", "")),
			"placement": str(block.get("placement", "")),
			"conditional": bool(block.get("conditional", false)),
			"needsChoice": bool(block.get("needsChoice", false)),
			"entries": rows,
		})
	return {"side": actor, "sideLabel": str(SIDE_LABELS.get(actor, actor)),
		"active": str(game.get("phase", "")) == PhaseNames.REINFORCEMENT and actor != "",
		"blocks": blocks, "entries": entries}


static func _boxes(game: Dictionary, orphans: Dictionary) -> Dictionary:
	var rvgk := {}
	var raw: Variant = game.get("rvgkBoxes", {})
	if raw is Dictionary:
		var keys: Array = (raw as Dictionary).keys()
		keys.sort()
		for raw_id: Variant in keys:
			var rows: Variant = (raw as Dictionary)[raw_id]
			rvgk[str(raw_id)] = (rows as Array).size() if rows is Array else 0
	return {
		"rvgk": rvgk,
		"airPool": (game.get("airPool", []) as Array).size() if game.get("airPool") is Array else 0,
		"deadPile": (game.get("deadPile", []) as Array).size() if game.get("deadPile") is Array else 0,
		"withdrawn": (game.get("withdrawn", []) as Array).size() if game.get("withdrawn") is Array else 0,
		"orphans": orphans.duplicate(),
	}


## 控制统计只报记账格总数与双方格数；具体格号由 `hexControl` 原样提供，不在投影里另生成归属。
static func _control(game: Dictionary) -> Dictionary:
	var by_side := {"soviet": 0, "axis": 0, "other": 0}
	var tracked := 0
	var raw: Variant = game.get("hexControl", {})
	if raw is Dictionary:
		for raw_hex: Variant in (raw as Dictionary).keys():
			tracked += 1
			var side := str((raw as Dictionary)[raw_hex])
			by_side[side if by_side.has(side) else "other"] += 1
	return {"tracked": tracked, "bySide": by_side}


static func _log_tail(game: Dictionary) -> Array:
	var out: Array = []
	if not game.get("historyLog") is Array:
		return out
	var rows: Array = game.get("historyLog") as Array
	var start := maxi(0, rows.size() - LOG_TAIL)
	for index in range(start, rows.size()):
		var row: Variant = rows[index]
		if not row is Dictionary:
			continue
		out.append({"turn": int((row as Dictionary).get("turn", 0)),
			"event": str((row as Dictionary).get("event", "")),
			"data": ((row as Dictionary).get("data", {}) as Dictionary).duplicate(true) \
				if (row as Dictionary).get("data") is Dictionary else {}})
	return out


## ---- L2 专规模块（#234）----
## 只读合并盘面已有事实：双组天气 + 第三冬 5.0a 台账/终局分栏、RVGK 盒（TTW 编号盒 + TFB 盒）、
## 离图机池、盘面补给堆。没有规则挂接的模块一律 enabled=false，不摆空面板。
static func _module(enabled: bool, fields: Dictionary = {}) -> Dictionary:
	var out := fields.duplicate(true)
	out["enabled"] = enabled
	return out


static func _modules(game: Dictionary, weather: Dictionary) -> Dictionary:
	var modules := {}
	for module_id: String in Contract.MODULE_ORDER:
		modules[module_id] = _module(false)
	modules["weather_victory"] = _weather_victory_module(game, weather)
	modules["reserve_box"] = _reserve_box_module(game)
	modules["offmap_air"] = _offmap_air_module(game)
	modules["logistics"] = _logistics_module(game)
	return modules


static func _weather_victory_module(game: Dictionary, weather: Dictionary) -> Dictionary:
	var rows: Array = []
	var groups: Array = weather.keys()
	groups.sort()
	for raw_group: Variant in groups:
		var row: Variant = weather[raw_group]
		if not row is Dictionary:
			continue
		rows.append({
			"label": str((row as Dictionary).get("work", str(raw_group))),
			"value": "地面 %s · 飞行 %s" % [str((row as Dictionary).get("groundLabel", "")),
				str((row as Dictionary).get("flightLabel", ""))],
		})
	var dates: Array = game.get("turnDates", []) if game.get("turnDates") is Array else []
	rows.append({"label": "回合", "value": "%d / %d" % [int(game.get("turn", 1)), dates.size()]})
	var ledger: Dictionary = game.get("vpLedger", {}) if game.get("vpLedger") is Dictionary else {}
	var victory: Dictionary = game.get("victory", {}) if game.get("victory") is Dictionary else {}
	var base_vp := int(victory.get("vp", 0))
	var sevastopol_vp := int(victory.get("sevastopolVP", 0))
	if not ledger.is_empty():
		base_vp = int(ledger.get("score", base_vp))
		sevastopol_vp = int(ledger.get("sevastopolVP", sevastopol_vp))
	var score := base_vp + sevastopol_vp
	var objectives: Dictionary = game.get("objectives", {}) if game.get("objectives") is Dictionary else {}
	var ttw: Dictionary = objectives.get("thirdWinter", {}) if objectives.get("thirdWinter") is Dictionary else {}
	var bands: Array = []
	for raw_band: Variant in ttw.get("bands", []):
		if not raw_band is Dictionary:
			continue
		var band: Dictionary = raw_band
		var net: Variant = band.get("net", [])
		if not net is Array or (net as Array).size() < 2:
			continue
		var low := int((net as Array)[0])
		var high := int((net as Array)[1])
		bands.append({"range": "%d–%d" % [low, high],
			"label": str(band.get("label", "")), "active": score >= low and score <= high})
	var vrows: Array = [{"label": "第三冬基础分", "value": "%d VP" % base_vp}]
	if sevastopol_vp != 0:
		vrows.append({"label": "塞瓦斯托波尔", "value": "+%d VP" % sevastopol_vp})
	var outcome: Dictionary = game.get("outcome", {}) if game.get("outcome") is Dictionary else {}
	var status := ""
	if not outcome.is_empty():
		var outcome_status := str(outcome.get("status", ""))
		status = "终局结算" if outcome_status == "scored" else outcome_status
		var components: Dictionary = outcome.get("components", {}) \
			if outcome.get("components") is Dictionary else {}
		for key: String in ["thirdWinter", "tfb", "crimea"]:
			if components.get(key) is Dictionary:
				var label_key := "third-winter" if key == "thirdWinter" else key
				vrows.append({"label": str(WORK_LABELS.get(label_key, key)),
					"value": _component_text(components[key] as Dictionary)})
	else:
		var winner := str(victory.get("winner", ""))
		if winner != "":
			var label := str(victory.get("label", ""))
			status = "胜负：%s" % (label if label != "" else _result_label(winner))
	return _module(true, {
		"weather": {"title": "天气", "rows": rows},
		"victory": {"scoreText": "%d VP" % score, "rows": vrows, "bands": bands, "status": status},
	})


static func _component_text(comp: Dictionary) -> String:
	var status := str(comp.get("status", ""))
	if status != "scored":
		var note := str(comp.get("note", ""))
		return note if note != "" else status
	var label := str(comp.get("label", ""))
	if label == "":
		label = _result_label(str(comp.get("winner", "")))
	if comp.has("vp"):
		return "%s（%d VP）" % [label if label != "" else "已判", int(comp.get("vp", 0))]
	return label if label != "" else status


static func _result_label(winner: String) -> String:
	return str({"axis": "德军", "soviet": "苏军", "draw": "平局"}.get(winner, winner))


static func _reserve_box_module(game: Dictionary) -> Dictionary:
	var boxes: Array = []
	var rvgk: Dictionary = game.get("rvgkBoxes", {}) if game.get("rvgkBoxes") is Dictionary else {}
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	var box_ids: Array = rvgk.keys()
	box_ids.sort()
	for raw_box: Variant in box_ids:
		var box_id := str(raw_box)
		var rows: Variant = rvgk[raw_box]
		var items: Array = []
		if rows is Array:
			for raw_row: Variant in rows:
				var unit_id := str(raw_row)
				var unit_row: Variant = units.get(unit_id)
				var unit: Dictionary = unit_row if unit_row is Dictionary else {}
				var label := str(unit.get("ref", unit.get("name", unit_id)))
				var note := str(unit.get("note", ""))
				var state := "就绪" if note.contains("Ready") else "盒内"
				items.append({"id": unit_id, "label": label if label != "" else unit_id, "state": state})
		boxes.append({"id": box_id, "title": "方面军预备队盒 %s" % box_id,
			"countText": "%d 枚" % items.size(), "items": items})
	var tfb: Dictionary = game.get("tfbRvgkBoxes", {}) if game.get("tfbRvgkBoxes") is Dictionary else {}
	if not tfb.is_empty():
		var tfb_items: Array = []
		for key: String in ["ready", "rebuilding", "ready_trucks", "rebuilding_trucks"]:
			var rows: Variant = tfb.get(key, [])
			if not rows is Array:
				continue
			for raw: Variant in rows:
				var ref := ""
				if raw is Dictionary:
					ref = str((raw as Dictionary).get("ref", (raw as Dictionary).get("unitId", "")))
				else:
					ref = str(raw)
				if ref == "":
					continue
				var state := "就绪" if key.begins_with("ready") else "重建中"
				if key.ends_with("trucks"):
					state = "卡车 · " + state
				tfb_items.append({"id": ref, "label": ref, "state": state})
		if not tfb_items.is_empty():
			boxes.append({"id": "rvgk-tfb", "title": "方面军预备队盒 RVGK-3",
				"countText": "%d 枚" % tfb_items.size(), "items": tfb_items})
	return _module(true, {"boxes": boxes})


static func _offmap_air_module(game: Dictionary) -> Dictionary:
	var grouped := {"axis": [], "soviet": []}
	var pool: Variant = game.get("airPool", [])
	if pool is Array:
		for raw: Variant in pool:
			if not raw is Dictionary:
				continue
			var plane: Dictionary = raw
			var side := str(plane.get("side", ""))
			if not grouped.has(side):
				continue
			var id := str(plane.get("id", ""))
			var label := str(plane.get("ref", plane.get("name", id)))
			var detail := "已减面" if bool(plane.get("reduced", false)) else "可用"
			(grouped[side] as Array).append({"id": id, "label": label, "detail": detail})
	var boxes: Array = []
	for side: String in ["axis", "soviet"]:
		var counters: Array = grouped[side] if grouped[side] is Array else []
		if counters.is_empty():
			continue
		boxes.append({"id": "offmap-%s" % side,
			"title": "离图空军 · %s" % str(SIDE_LABELS.get(side, side)),
			"countText": "%d 架" % counters.size(), "counters": counters})
	return _module(true, {"boxes": boxes})


static func _logistics_module(game: Dictionary) -> Dictionary:
	var tokens := {"axis": 0, "soviet": 0}
	var sites := {"axis": 0, "soviet": 0}
	var dumps: Dictionary = game.get("dumps", {}) if game.get("dumps") is Dictionary else {}
	for raw: Variant in dumps.values():
		if not raw is Dictionary:
			continue
		var dump: Dictionary = raw
		var side := str(dump.get("side", ""))
		if not tokens.has(side):
			continue
		if str(dump.get("location", "")) != "on-map":
			continue
		tokens[side] = int(tokens[side]) + int(dump.get("tokens", 0))
		sites[side] = int(sites[side]) + 1
	var counters: Array = [
		{"id": "dumps-axis", "label": "德军盘面补给堆",
			"value": "%dT / %d 处" % [int(tokens["axis"]), int(sites["axis"])]},
		{"id": "dumps-soviet", "label": "苏军盘面补给堆",
			"value": "%dT / %d 处" % [int(tokens["soviet"]), int(sites["soviet"])]},
	]
	return _module(true, {"counters": counters})
