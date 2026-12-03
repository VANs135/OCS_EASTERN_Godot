extends RefCounted

## TTW 3.5 RVGK（苏军最高统帅部预备队）：盒内容与最低保有量（3.5b）、入盒（3.5c）、
## 出盒（3.5d A 敌方逼近自动放出 / B 移动阶段主动释放）。
## 3.5a 的标记铁路移动与盒内容对轴心隐藏属界面/铁路段，不在本模块。

const Result := preload("res://scripts/core/result.gd")
const SupplyTrace := preload("res://works/third-winter/rules/supply_trace.gd")
const CampaignRailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")
const CampaignRail := preload("res://works/third-winter/rules/campaign_rail.gd")

const BOXES := ["RVGK-1", "RVGK-2"]
## 数据里标记的键（`opening.rvgkMarkers`）：RVGK-1 在 C/D 图，RVGK-2 在 A/B 图。
const MARKER_KEYS := {"RVGK-1": "rvgk-1", "RVGK-2": "rvgk-2"}

## 3.5d A：轴心战斗单位移动到标记 5 格内，整盒放到标记 3 格内；B：移动阶段主动释放，5 格内。
const AUTO_RANGE := 5
const AUTO_PLACE := 3
const RELEASE_RANGE := 5
## 3.5c：盒内单位可回盒的距离（用战略模式从标记 20 格内入盒）。
const ENTER_RANGE := 20
## 3.5d B：独立单位随每个坦克集团军 HQ 出盒的上限 5 RE。
const HQ_RELEASE_RE := 5

## 3.5b 两盒合计的最低保有量。
const MINIMUMS := {
	"tank-mech-corps": 6,
	"cavalry-corps": 1,
	"artillery-divisions": 2,
	"infantry-divisions": 3,
	"tank-army-hq": 1,
}

const TANK_ARMY_HQ := "tank-army-hq"


## 3.5b 分类：只有“军”（formation）与“师”计入最低量，旅/团/营不计。
static func unit_class(definition: Dictionary) -> String:
	var kind := str(definition.get("kind", ""))
	var category := str(definition.get("category", ""))
	var name := str(definition.get("name", ""))
	if kind == "hq":
		var hq_kind := str(definition.get("hqKind", ""))
		return TANK_ARMY_HQ if hq_kind == "tank_army" or hq_kind == "guard_tank_army" else ""
	if kind == "formation":
		if category == "armor" or category == "mech":
			return "tank-mech-corps"
		if category == "cav":
			return "cavalry-corps"
		return ""
	if kind != "land":
		return ""
	var division := name.ends_with("Div") or name.ends_with("Division")
	if not division:
		return ""
	if category == "arty":
		return "artillery-divisions"
	if category == "infantry" or category == "inf" or category == "mtn":
		return "infantry-divisions"
	return ""


static func in_box(unit: Dictionary) -> bool:
	return str(unit.get("rvgkBox", "")) != ""


static func box_units(state: Dictionary, box_id: String) -> Array:
	var result := []
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("rvgkBox", "")) == box_id:
			result.append(id)
	return result


## 标记表容错：02–09 的数据包没有 rvgkMarkers（旧默认是数组），一律当空表。
static func _marker_table(from: Dictionary) -> Dictionary:
	var raw: Variant = from.get("opening", {}).get("rvgkMarkers", {})
	return raw if raw is Dictionary else {}


static func marker_hex(state: Dictionary, data: Dictionary, box_id: String) -> String:
	var markers: Dictionary = _marker_table(state)
	if markers.is_empty():
		markers = _marker_table(data)
	return str(markers.get(MARKER_KEYS.get(box_id, ""), ""))


## 3.5b 两盒合计的达标情况：`{key: {need, have, gap}}`；05/06 这类剧本可在数据里声明豁免。
static func minimums(state: Dictionary, data: Dictionary) -> Dictionary:
	var exempt: bool = data.get("view", {}).get("scenario", {}).get("rvgkMinimum", true) == false
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var counts := {}
	for key: String in MINIMUMS:
		counts[key] = 0
	for box_id: String in BOXES:
		for id: String in box_units(state, box_id):
			var definition: Dictionary = definitions.get(str(state.opening.units[id].get("definition", "")), {})
			var klass := unit_class(definition)
			if klass != "":
				counts[klass] = int(counts.get(klass, 0)) + 1
	var report := {}
	for key: String in MINIMUMS:
		var need := 0 if exempt else int(MINIMUMS[key])
		var have := int(counts.get(key, 0))
		report[key] = {"need": need, "have": have, "gap": maxi(need - have, 0)}
	return report


static func minimums_ok_after(state: Dictionary, data: Dictionary, leaving: Dictionary) -> bool:
	var report := minimums(state, data)
	for id: String in leaving:
		var unit: Dictionary = state.opening.units.get(id, {})
		var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
		var klass := unit_class(definitions.get(str(unit.get("definition", "")), {}))
		if klass == "":
			continue
		report[klass].have = int(report[klass].have) - 1
		report[klass].gap = maxi(int(report[klass].need) - int(report[klass].have), 0)
	for key: String in report:
		if int(report[key].gap) > 0:
			return false
	return true


## 3.5d A：轴心战斗单位落在某个标记 5 格内时，返回被触发的盒。
## `is_combat` 由调用方按单位模式给（3.5d A 只认战斗单位，非战斗单位经过不触发）。
static func auto_boxes(state: Dictionary, data: Dictionary, mover_hex: String,
		is_combat: bool = true) -> Array:
	if not is_combat:
		return []
	var result := []
	for box_id: String in BOXES:
		var marker := marker_hex(state, data, box_id)
		if marker == "" or mover_hex == "":
			continue
		if box_units(state, box_id).is_empty():
			continue
		if _distance(marker, mover_hex) <= AUTO_RANGE:
			result.append(box_id)
	return result


## 出盒落点：标记 radius 格内、地图上存在、无敌方单位占用。
static func placed_hexes(state: Dictionary, data: Dictionary, box_id: String, radius: int,
		side: String) -> Array:
	var marker := marker_hex(state, data, box_id)
	if marker == "":
		return []
	var markers_hexes: Dictionary = data.get("view", {}).get("hexLayout", {}).get("hexes", {})
	if markers_hexes.is_empty():
		markers_hexes = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var occupied := {}
	var enemy := "axis" if side == "soviet" else "soviet"
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != enemy:
			continue
		var hex := str(unit.get("hex", ""))
		if hex != "":
			occupied[hex] = true
	var result := []
	for hex: Variant in markers_hexes:
		var target := str(hex)
		if occupied.has(target):
			continue
		if _distance(marker, target) <= radius:
			result.append(target)
	return result


## 3.5d B：主动释放。`placements` 是 [{unitId, hex}]，每格都必须在 5 格内。
## 校验顺序：盒内存在 → 落点半径 → 同回合不得进出 → 满员 → 独立单位随坦克集团军 HQ → 最低保有量。
static func release(state: Dictionary, data: Dictionary, box_id: String, placements: Array,
		side: String) -> Dictionary:
	if side != "soviet":
		return Result.failure("campaign_rvgk_side_only", "3.5d B 只有苏军能主动释放 RVGK 盒")
	var turn := int(state.get("turn", 1))
	var marker := marker_hex(state, data, box_id)
	if marker == "":
		return Result.failure("campaign_rvgk_no_marker", "还没有 %s 的标记格" % box_id)
	if not BOXES.has(box_id):
		return Result.failure("campaign_rvgk_unknown_box", "没有这个 RVGK 盒：%s" % box_id)
	var ids := []
	var hexes := {}
	var leaving := {}
	placements = _normalize(placements)
	if placements.is_empty():
		return Result.failure("campaign_rvgk_empty", "没有指定要释放的单位")
	for raw: Variant in placements:
		if not raw is Dictionary:
			return Result.failure("campaign_rvgk_bad_placement", "释放条目形状不对")
		var entry: Dictionary = raw
		var unit_id := str(entry.get("unitId", ""))
		var hex := str(entry.get("hex", ""))
		var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
		if unit.is_empty():
			return Result.failure("campaign_rvgk_unknown_unit", "盒里没有这个单位：%s" % unit_id)
		if str(unit.get("rvgkBox", "")) != box_id:
			return Result.failure("campaign_rvgk_wrong_box", "%s 不在 %s" % [unit_id, box_id])
		if int(unit.get("rvgkTurn", -1)) == turn:
			return Result.failure("campaign_rvgk_same_turn", "%s 本回合才进盒，不能同回合放出" % unit_id)
		if hex == "" or _distance(marker, hex) > RELEASE_RANGE:
			return Result.failure("campaign_rvgk_bad_hex", "%s 的落点不在标记 %d 格内" % [unit_id, RELEASE_RANGE])
		if int(unit.get("stepsLost", 0)) > 0:
			return Result.failure("campaign_rvgk_not_full", "%s 未满员，不能主动释放（3.5d B）" % unit_id)
		ids.append(unit_id)
		hexes[hex] = true
		leaving[unit_id] = true
	if not _hq_rule_ok(state, data, ids, side):
		return Result.failure("campaign_rvgk_hq_required",
			"独立单位只能随坦克集团军 HQ 一同出盒，且每个 HQ 至多 %d RE" % HQ_RELEASE_RE)
	if not minimums_ok_after(state, data, leaving):
		return Result.failure("campaign_rvgk_minimum", "释放后低于 3.5b 最低保有量")
	var next: Dictionary = state.duplicate(true)
	for raw: Variant in placements:
		var entry: Dictionary = raw
		var unit_id := str(entry.get("unitId", ""))
		var counter: Dictionary = next.opening.units[unit_id]
		counter["hex"] = str(entry.get("hex", ""))
		counter.erase("rvgkBox")
		counter["lastSide"] = side
	next["rvgk"] = (state.get("rvgk", {}) as Dictionary).duplicate(true)
	var log: Array = next.rvgk.get("releases", [])
	log.append({"turn": turn, "box": box_id, "units": ids})
	next["rvgk"]["releases"] = log
	return Result.success(next)


## 3.5d A：敌方逼近的强制放出。整盒一次放出，不受最低量与满员限制；
## 落点由调用方给（必须在标记 3 格内），Kessel 供给的单位由调用方从航迹里排除。
static func force_release(state: Dictionary, data: Dictionary, box_id: String, placements: Array,
		side: String) -> Dictionary:
	var marker := marker_hex(state, data, box_id)
	if marker == "":
		return Result.failure("campaign_rvgk_no_marker", "还没有 %s 的标记格" % box_id)
	var ids := box_units(state, box_id)
	if ids.is_empty():
		return Result.success(state)
	placements = _normalize(placements)
	if placements.is_empty():
		return Result.failure("campaign_rvgk_empty", "强制放出没有给落点")
	var by_id := {}
	for raw: Variant in placements:
		if raw is Dictionary:
			by_id[str((raw as Dictionary).get("unitId", ""))] = str((raw as Dictionary).get("hex", ""))
	var next: Dictionary = state.duplicate(true)
	for id: String in ids:
		var hex := str(by_id.get(id, ""))
		if hex == "" or _distance(marker, hex) > AUTO_PLACE:
			return Result.failure("campaign_rvgk_bad_hex", "%s 的落点不在标记 %d 格内" % [id, AUTO_PLACE])
		var counter: Dictionary = next.opening.units[id]
		counter["hex"] = hex
		counter.erase("rvgkBox")
		counter["lastSide"] = side
	next["rvgk"] = (state.get("rvgk", {}) as Dictionary).duplicate(true)
	var log: Array = next.rvgk.get("releases", [])
	log.append({"turn": int(state.get("turn", 1)), "box": box_id, "units": ids, "forced": true})
	next["rvgk"]["releases"] = log
	return Result.success(next)


## 3.5c：地图单位入盒（整编一起进；这里只校验半径与“不得部分在盘上”留给调用方）。
static func enter(state: Dictionary, data: Dictionary, box_id: String, unit_ids: Array,
		side: String) -> Dictionary:
	var turn := int(state.get("turn", 1))
	var marker := marker_hex(state, data, box_id)
	if marker == "":
		return Result.failure("campaign_rvgk_no_marker", "还没有 %s 的标记格" % box_id)
	if unit_ids.is_empty():
		return Result.failure("campaign_rvgk_empty", "没有指定要入盒的单位")
	var next: Dictionary = state.duplicate(true)
	for raw: Variant in unit_ids:
		var unit_id := str(raw)
		var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
		if unit.is_empty():
			return Result.failure("campaign_rvgk_unknown_unit", "地图上没有这个单位：%s" % unit_id)
		if str(unit.get("side", "")) != side:
			return Result.failure("campaign_rvgk_wrong_side", "%s 不属于 %s" % [unit_id, side])
		if in_box(unit):
			return Result.failure("campaign_rvgk_already_in_box", "%s 已经在盒里" % unit_id)
		if _distance(marker, str(unit.get("hex", ""))) > ENTER_RANGE:
			return Result.failure("campaign_rvgk_too_far", "%s 不在标记 %d 格内" % [unit_id, ENTER_RANGE])
		var counter: Dictionary = next.opening.units[unit_id]
		counter.erase("hex")
		counter["rvgkBox"] = box_id
		counter["rvgkTurn"] = turn
	return Result.success(next)


## 3.5d B 的独立单位规则：本批须含至少一个坦克集团军 HQ；独立单位 RE 总量 ≤ 5 × HQ 数。
## “独立单位”只指不属于军/师的单兵种单位（旅/团/营），军与师本身占编制、不计入该上限。
static func _hq_rule_ok(state: Dictionary, data: Dictionary, ids: Array, side: String) -> bool:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var hq_count := 0
	var independent_re := 0
	for id: String in ids:
		var unit: Dictionary = state.opening.units.get(id, {})
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		if unit_class(definition) == TANK_ARMY_HQ:
			hq_count += 1
			continue
		if not _whole_unit(definition):
			independent_re += int(unit.get("currentRe", 0))
	if hq_count == 0:
		# 本批不含坦克集团军 HQ 时，只允许不含“独立单位”的批量：军/师本身不算独立单位。
		return _independent_only(state, data, ids) == false
	return independent_re <= HQ_RELEASE_RE * hq_count


## 军（formation）与师（名称以 Div/Division 结尾）都算“整建制”，不是 3.5d B 的独立单位。
static func _whole_unit(definition: Dictionary) -> bool:
	if str(definition.get("kind", "")) == "formation":
		return true
	var name := str(definition.get("name", ""))
	return name.ends_with("Div") or name.ends_with("Division")


## 独立单位 = 不属于任何军/师的单兵种单位（旅/团/营）。师与军本身可以单独出盒。
static func _independent_only(state: Dictionary, data: Dictionary, ids: Array) -> bool:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var has_formation := false
	var has_independent := false
	for id: String in ids:
		var definition: Dictionary = definitions.get(str(state.opening.units[id].get("definition", "")), {})
		var kind := str(definition.get("kind", ""))
		var name := str(definition.get("name", ""))
		if kind == "formation" or name.ends_with("Div") or name.ends_with("Division"):
			has_formation = true
		else:
			has_independent = true
	return has_independent and not has_formation


## 3.5a：标记只能停在指定图；3.5a D：盒内容对轴心隐藏；苏军看到 Rebuilding / Ready 两节。
const RAIL_COST_RE := 5
const AXIS_SAFE_RANGE := 10
const BOX_MAPS := {"RVGK-1": ["C", "D"], "RVGK-2": ["A", "B"]}


## 盒内容投影。轴心只拿到标记位置与 hidden 标记，拿不到任何单位。
static func contents(state: Dictionary, data: Dictionary, viewer: String) -> Dictionary:
	var markers: Dictionary = _marker_table(state)
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var boxes := {}
	for box_id: String in BOXES:
		var marker := str(markers.get(MARKER_KEYS.get(box_id, ""), ""))
		if viewer == "axis":
			boxes[box_id] = {"marker": marker, "hidden": true}
			continue
		var ready := []
		var rebuilding := []
		for id: String in box_units(state, box_id):
			var unit: Dictionary = state.opening.units[id]
			var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
			var row := {"unitId": id, "name": str(definition.get("name", id)),
				"class": unit_class(definition), "re": int(unit.get("currentRe", 0))}
			if int(unit.get("stepsLost", 0)) == 0:
				ready.append(row)
			else:
				rebuilding.append(row)
		boxes[box_id] = {"marker": marker, "hidden": false, "ready": ready,
			"rebuilding": rebuilding, "minimums": minimums(state, data)}
	return {"hidden": viewer == "axis", "boxes": boxes}


const TYPE_MARKER_MOVE := "move-campaign-rvgk-marker"

## 3.5a A/B 的落点选项：从当前标记格沿苏方铁路，列出所有合法终点
## （可卸车、指定图、全程不进轴心战斗单位 10 格内）。BFS 用最短路径，一格只入队一次，
## 因此不会枚举绕行路径——铁路网稀疏，按图通行已够。
static func marker_routes(state: Dictionary, data: Dictionary, box_id: String,
		max_depth: int = 16) -> Array:
	var start := marker_hex(state, data, box_id)
	if start == "":
		return []
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var routes := []
	var seen := {start: true}
	var queue := [[[start], 0]]
	while not queue.is_empty():
		var entry: Array = queue.pop_front()
		var path: Array = entry[0]
		var depth := int(entry[1])
		var last := str(path[path.size() - 1])
		if last != start and marker_map_ok(box_id, last) \
				and SupplyTrace.printed_unloading_site(graph, last):
			routes.append(path)
		if depth >= max_depth:
			continue
		for to: String in graph.get("neighbors", {}).get(last, []):
			if seen.has(to):
				continue
			if not marker_map_ok(box_id, to):
				continue
			if not SupplyTrace.rail_can_trace(graph, last, to, "soviet"):
				continue
			if not _safe_from_axis(state, data, to):
				continue
			seen[to] = true
			var next_path: Array = path.duplicate()
			next_path.append(to)
			queue.append([next_path, depth + 1])
	return routes


## 3.5a A：标记只能停在 RVGK-1 的 C/D 或 RVGK-2 的 A/B。
static func marker_map_ok(box_id: String, hex: String) -> bool:
	return (BOX_MAPS.get(box_id, []) as Array).has(str(hex).substr(0, 1))


## 3.5a A/B：标记只靠铁路移动、终点须可卸车、须在指定图、全程离轴心战斗单位 10 格以外。
## 运力只报 5 RE；多轨折扣与 Trainbusting 由铁路模块扣。
static func marker_move_check(state: Dictionary, data: Dictionary, box_id: String,
		path: Array) -> Dictionary:
	var current := marker_hex(state, data, box_id)
	if current == "":
		return Result.failure("campaign_rvgk_no_marker", "还没有 %s 的标记格" % box_id)
	if not BOXES.has(box_id):
		return Result.failure("campaign_rvgk_unknown_box", "没有这个 RVGK 盒：%s" % box_id)
	if path.is_empty():
		return Result.failure("campaign_rvgk_marker_path", "请给出标记的铁路路线")
	if str(path[0]) != current:
		return Result.failure("campaign_rvgk_marker_start", "标记必须从当前格 %s 出发" % current)
	var last := str(path[path.size() - 1])
	if not marker_map_ok(box_id, last):
		return Result.failure("campaign_rvgk_marker_map",
			"%s 标记只能停在 %s 图" % [box_id, " 或 ".join(PackedStringArray(BOX_MAPS[box_id]))])
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	for index in range(1, path.size()):
		if not SupplyTrace.rail_can_trace(graph, str(path[index - 1]), str(path[index]), "soviet"):
			return Result.failure("campaign_rvgk_marker_rail",
				"%s → %s 不是可用的苏方铁路边" % [str(path[index - 1]), str(path[index])])
	if not SupplyTrace.printed_unloading_site(graph, last):
		return Result.failure("campaign_rvgk_marker_detrain", "标记必须停在可卸车格")
	for hex: Variant in path:
		if not _safe_from_axis(state, data, str(hex)):
			return Result.failure("campaign_rvgk_marker_axis",
				"标记不得进入轴心战斗单位 %d 格内的格" % AXIS_SAFE_RANGE)
	return {"ok": true, "cost": RAIL_COST_RE}


## 3.5a A 的运费：`{ok, cost, detail, reason}`。复线减半、破路区翻倍都走 §13.3a。
static func marker_route_cost(state: Dictionary, data: Dictionary, path: Array) -> Dictionary:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var gauges: Dictionary = CampaignRail.ledger(graph, state.get("railGauge", {}))
	var inspected := CampaignRailTransport.inspect(path, graph, gauges, "soviet",
		{"trainbusting": state.get("trainbusting", {})})
	if not bool(inspected.get("ok", false)):
		return {"ok": false, "reason": str(inspected.get("reason", ""))}
	var detail := CampaignRailTransport.cargo_cost(
		[{"kind": "unit", "re": float(RAIL_COST_RE), "mobility": "", "moveMa": 0.0}],
		bool(inspected.get("hasTrainbustingZone", false)),
		bool(inspected.get("entirePathMultiTrack", false)))
	return {"ok": true, "cost": float(detail.get("cost", 0.0)), "detail": detail}


## 标记铁路移动：3.5a A 的 5 RE 按 §13.3a 扣运力（复线减半、破路区翻倍），只改
## opening.rvgkMarkers，不动单位。运力账沿用铁路模块，不另开一套。
static func marker_move(state: Dictionary, data: Dictionary, box_id: String, path: Array) -> Dictionary:
	var checked := marker_move_check(state, data, box_id, path)
	if not checked.ok:
		return checked
	var usable := CampaignRailTransport.usable(state, "soviet")
	if not usable.ok:
		return usable
	var priced := marker_route_cost(state, data, path)
	if not bool(priced.get("ok", false)):
		return Result.failure("campaign_rvgk_marker_rail",
			"铁路路线不可用：%s" % str(priced.get("reason", "")))
	var cost: Dictionary = priced.get("detail", {})
	var left := CampaignRailTransport.remaining(state, "soviet", int(state.get("turn", 1)))
	if float(cost.get("cost", 0.0)) > left:
		return Result.failure("campaign_rvgk_rail_capacity", "本阶段剩余运力不足：需 %.1f，余 %.1f"
			% [float(cost.get("cost", 0.0)), left])
	var next: Dictionary = state.duplicate(true)
	var markers: Dictionary = _marker_table(next).duplicate()
	markers[MARKER_KEYS[box_id]] = str(path[path.size() - 1])
	next["opening"]["rvgkMarkers"] = markers
	next["rvgk"] = (state.get("rvgk", {}) as Dictionary).duplicate(true)
	var log: Array = next.rvgk.get("markerMoves", [])
	log.append({"turn": int(state.get("turn", 1)), "box": box_id,
		"to": str(path[path.size() - 1]), "cost": float(cost.get("cost", 0.0))})
	next["rvgk"]["markerMoves"] = log
	var charged := CampaignRailTransport.charge(next, "soviet", cost)
	if not charged.ok:
		return charged
	return Result.success(charged.value)


## 3.5a B：轴心战斗单位 10 格内为禁区；被 Kessel HQ 供给的单位不计（其能力标 kessel_supply）。
static func _safe_from_axis(state: Dictionary, data: Dictionary, hex: String) -> bool:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != "axis":
			continue
		if str(unit.get("mode", "combat")) != "combat":
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		if (definition.get("abilities", []) as Array).has("kessel_supply"):
			continue
		if _distance(hex, str(unit.get("hex", ""))) <= AXIS_SAFE_RANGE:
			return false
	return true


## 3.5d B 的独立单位方案：规则只要求“每个坦克集团军 HQ 至多带 5 RE 离开盒”，
## 不绑定事实编制。所以一个 HQ 一批，把盒里满员的旅/团/营按 RE 累计到 5 为止；
## HQ 放出后仍须留下 3.5b 的 1 个，所以盒里只有 1 个 HQ 时不列方案。
static func independent_plans(state: Dictionary, data: Dictionary, box_id: String,
		side: String) -> Array:
	if side != "soviet":
		return []
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var report := minimums(state, data)
	var hq_allow := int(report[TANK_ARMY_HQ]["have"]) - int(report[TANK_ARMY_HQ]["need"])
	if hq_allow <= 0:
		return []
	var hq := ""
	for id: String in box_units(state, box_id):
		var unit: Dictionary = state.opening.units[id]
		if unit_class(definitions.get(str(unit.get("definition", "")), {})) != TANK_ARMY_HQ:
			continue
		if str(unit.get("side", "")) != side or int(unit.get("stepsLost", 0)) > 0:
			continue
		hq = id
		break
	if hq == "":
		return []
	var units := []
	var total_re := 0
	for id: String in box_units(state, box_id):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != side or int(unit.get("stepsLost", 0)) > 0:
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		if unit_class(definition) != "" or _whole_unit(definition):
			continue
		var re := maxi(int(unit.get("currentRe", 1)), 1)
		if total_re + re > HQ_RELEASE_RE:
			continue
		units.append(id)
		total_re += re
	if units.is_empty():
		return []
	return [{"hqId": hq, "units": units, "re": total_re}]


static func independent_placements(state: Dictionary, data: Dictionary, box_id: String,
		plan: Dictionary) -> Array:
	var hq_id := str(plan.get("hqId", ""))
	var units: Array = plan.get("units", [])
	if hq_id == "" or units.is_empty():
		return []
	var spots := placed_hexes(state, data, box_id, RELEASE_RANGE, "soviet")
	if spots.is_empty():
		return []
	spots.sort()
	var ids: Array = units.duplicate()
	ids.append(hq_id)
	return _fill(state, ids, spots)


## 3.5d B 的可执行方案：只放“军/师 + 坦克集团军 HQ”，按 3.5b 各类余量取，
## 连级独立单位不自动放进方案（它们要玩家明确指定随哪个 HQ）。
static func release_plan(state: Dictionary, data: Dictionary, box_id: String, side: String) -> Array:
	if side != "soviet":
		return []
	var report := minimums(state, data)
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var turn := int(state.get("turn", 1))
	var allow := {}
	for key: String in MINIMUMS:
		allow[key] = maxi(int(report[key]["have"]) - int(report[key]["need"]), 0)
	var chosen := []
	var per_class := {}
	for id: String in box_units(state, box_id):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != side:
			continue
		if int(unit.get("rvgkTurn", -1)) == turn or int(unit.get("stepsLost", 0)) > 0:
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		var klass := unit_class(definition)
		if klass == "":
			continue
		var used := int(per_class.get(klass, 0))
		if used >= int(allow.get(klass, 0)):
			continue
		per_class[klass] = used + 1
		chosen.append(id)
	if chosen.is_empty():
		return []
	var spots := placed_hexes(state, data, box_id, RELEASE_RANGE, side)
	if spots.is_empty():
		return []
	spots.sort()
	return _fill(state, chosen, spots)


## 3.5d A 的自动执行：轴心战斗单位落到标记 5 格内，整盒放出到标记 3 格内。
static func auto_release(state: Dictionary, data: Dictionary, mover_hex: String,
		is_combat: bool, side: String) -> Dictionary:
	var next := state
	for box_id: String in auto_boxes(state, data, mover_hex, is_combat):
		var ids := box_units(next, box_id)
		if ids.is_empty():
			continue
		var spots := placed_hexes(next, data, box_id, AUTO_PLACE, side)
		if spots.is_empty():
			return next
		spots.sort()
		var placements := _fill(next, ids, spots)
		if placements.is_empty():
			return next
		var forced := force_release(next, data, box_id, placements, side)
		if not forced.ok:
			return next
		next = forced.value
	return next


## 把单位按 RE 4/格分到可用格；`spots` 须已排序。
static func _fill(state: Dictionary, ids: Array, spots: Array) -> Array:
	var placements := []
	var index := 0
	var used_re := 0
	for id: String in ids:
		var re := maxi(int(state.opening.units[id].get("currentRe", 1)), 1)
		while index < spots.size() and used_re + re > 4:
			index += 1
			used_re = 0
		if index >= spots.size():
			return []
		placements.append({"unitId": id, "hex": str(spots[index])})
		used_re += re
	return placements


static func _normalize(placements: Variant) -> Array:
	if placements is Array:
		return placements
	return []


## TTW 四张字母图的印刷格距；通规 HexGrid 目前只认 Scorpion 的 S 图，这里按同一轴向公式算。
static func _distance(from: String, to: String) -> int:
	var a := _parts(from)
	var b := _parts(to)
	if a.is_empty() or b.is_empty():
		return 999
	if str(a[0]) != str(b[0]):
		return 999
	var aq := int(a[1])
	var ar := int(a[2]) - int(floor(float(int(a[1]) - 1) / 2.0))
	var bq := int(b[1])
	var br := int(b[2]) - int(floor(float(int(b[1]) - 1) / 2.0))
	var dq := aq - bq
	var dr := ar - br
	return maxi(maxi(absi(dq), absi(dr)), absi(dq + dr))


static func _parts(hex: String) -> Array:
	var text := hex.strip_edges()
	if text.length() < 4:
		return []
	var map_letter := text.substr(0, 1)
	var body := text.substr(1).split(".")
	if body.size() != 2:
		return []
	if not body[0].is_valid_int() or not body[1].is_valid_int():
		return []
	return [map_letter, int(body[0]), int(body[1])]
