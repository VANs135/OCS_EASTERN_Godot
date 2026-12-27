extends RefCounted

## TTW 3.5 RVGK（苏军最高统帅部预备队）：盒内容与最低保有量（3.5b）、入盒（3.5c）、
## 出盒（3.5d A 敌方逼近自动放出 / B 移动阶段主动释放）。
## 3.5a 的标记铁路移动与盒内容对轴心隐藏属界面/铁路段，不在本模块。

const Result := preload("res://scripts/core/result.gd")
const SupplyTrace := preload("res://works/third-winter/rules/supply_trace.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignRailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")
const CampaignRail := preload("res://works/third-winter/rules/campaign_rail.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const CampaignBridges := preload("res://works/third-winter/rules/campaign_bridges.gd")
const SeriesFuel := preload("res://scripts/rules/series/fuel.gd")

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


## 3.5b 是“编队”口径：同一编队整体最多计 1，不能把军属旅/团当成独立的军或师来数。
## 计数条件照原文（见 `_formation_in_boxes`）：至少 1 枚在盒、盘面 0 枚，其余可在任一盒或死亡堆。
static func _formation_ids(state: Dictionary, formation: String, side: String = "") -> Array:
	var result := []
	if formation == "":
		return result
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("formation", "")) != formation:
			continue
		if side != "" and str(unit.get("side", "")) != side:
			continue
		result.append(id)
	return result


static func _dead_unit(unit: Dictionary) -> bool:
	if bool(unit.get("deadPile", false)):
		return true
	var printed := int(unit.get("printedSteps", unit.get("printedRe", 1)))
	return printed > 0 and int(unit.get("stepsLost", 0)) >= printed


## 编队分类先看编成名（19.Tk / 1.Gd Mech / 1.Gd Cav / 12 Arty Div），
## 名字看不出时再看编内单位的类别；旅/团自己不是“军”。
static func _formation_class(state: Dictionary, data: Dictionary, ids: Array) -> String:
	if ids.is_empty():
		return ""
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var first: Dictionary = state.opening.units.get(str(ids[0]), {})
	var label := str(first.get("formation", "")).to_lower()
	if label.contains("cav"):
		return "cavalry-corps"
	if label.contains("tk") or label.contains("mech"):
		return "tank-mech-corps"
	if label.contains("rifle") or label.contains("inf"):
		return "infantry-divisions"
	if label.contains("arty") or label.contains("katy"):
		return "artillery-divisions"
	var categories := {}
	for raw: Variant in ids:
		var unit: Dictionary = state.opening.units.get(str(raw), {})
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		var category := str(definition.get("category", unit.get("category", ""))).to_lower()
		categories[category] = true
	if categories.has("cav"):
		return "cavalry-corps"
	if categories.has("armor") or categories.has("mech"):
		return "tank-mech-corps"
	if categories.has("arty"):
		return "artillery-divisions"
	if categories.has("infantry") or categories.has("inf") or categories.has("mtn"):
		return "infantry-divisions"
	return ""


## 3.5b 原文的计数条件：“For a multi-unit formation to count towards the minimum, at least
## one unit must be in an RVGK box (even if just the Organic Truck). All its remaining units
## must be in either the RVGK box or the Dead Pile. None may be deployed on the map.”
## 即：至少 1 枚存活单位在盒（任一盒），其余存活单位可在两盒中任意一盒或已进死亡堆，
## 盘面上一枚都不能有。`leaving` 里的单位按已离盒回到盘面处理，因此整个编队不再计数。
static func _formation_in_boxes(state: Dictionary, ids: Array, leaving: Dictionary) -> bool:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var boxed := 0
	for raw: Variant in ids:
		var id := str(raw)
		var unit: Dictionary = units.get(id, {})
		if unit.is_empty() or _dead_unit(unit):
			continue
		if leaving.has(id) or not in_box(unit):
			return false
		boxed += 1
	return boxed > 0


## 3.5b 两盒合计的达标情况：`{key: {need, have, gap}}`；05/06 这类剧本可在数据里声明豁免。
## `leaving` 用于“释放后是否仍达标”：这些单位按已离开盒处理，部分离开的编队不再计数。
static func minimums(state: Dictionary, data: Dictionary, leaving: Array = []) -> Dictionary:
	var scenario_cfg: Dictionary = data.get("view", {}).get("scenario", {})
	# 05/06 是 3.5b 明文豁免；07 是「RVGK 盒与标记都不使用」，两者都不查最低保有量。
	var exempt: bool = scenario_cfg.get("rvgkMinimum", true) == false \
		or bool(scenario_cfg.get("noRvGK", false))
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var exclude := {}
	for raw: Variant in leaving:
		exclude[str(raw)] = true
	var counts := {}
	for key: String in MINIMUMS:
		counts[key] = 0
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var groups := {}
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != "soviet":
			continue
		var formation := str(unit.get("formation", ""))
		if formation == "":
			continue
		var group_key := "%s|%s" % [str(unit.get("side", "")), formation]
		if not groups.has(group_key):
			groups[group_key] = {"formation": formation, "ids": []}
		(groups[group_key]["ids"] as Array).append(id)
	for group_key: String in groups:
		var group: Dictionary = groups[group_key]
		var ids: Array = group["ids"]
		var klass := _formation_class(state, data, ids)
		if klass == "":
			continue
		if _formation_in_boxes(state, ids, exclude):
			counts[klass] = int(counts.get(klass, 0)) + 1
	# 没有 formation 的单枚师/军照旧逐个计数。
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("formation", "")) != "":
			continue
		if exclude.has(id) or not in_box(unit):
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		var klass := unit_class(definition)
		if klass != "":
			counts[klass] = int(counts.get(klass, 0)) + 1
	# 剧本本身没给足这类编队时，最低保有量不按空头数额硬卡：3.5b 那句“formations
	# sufficient to restore the minimum”只能拿剧本实际放进盒里的编队去补，补不出来的
	# 部分不算缺口。封顶用 `data.opening`（剧本原始初设，恒定），不随玩家调动浮动。
	var capacity := _minimum_capacity(data)
	var report := {}
	for key: String in MINIMUMS:
		var need := 0 if exempt else mini(int(MINIMUMS[key]), int(capacity.get(key, 0)))
		var have := int(counts.get(key, 0))
		report[key] = {"need": need, "have": have, "gap": maxi(need - have, 0)}
	return report


## 3.5b 各档在剧本初设里能入盒的编队数：只有剧本没放在盘面上的（盒内或死亡堆）才算，
## 盘面部署的编队补不进盒，不能计入可补量。
static func _minimum_capacity(data: Dictionary) -> Dictionary:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var capacity := {}
	for key: String in MINIMUMS:
		capacity[key] = 0
	var units: Dictionary = data.get("opening", {}).get("units", {})
	var groups := {}
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != "soviet" or _dead_unit(unit):
			continue
		var formation := str(unit.get("formation", ""))
		if formation == "":
			if not in_box(unit):
				continue
			var klass := unit_class(definitions.get(str(unit.get("definition", "")), {}))
			if klass != "":
				capacity[klass] = int(capacity.get(klass, 0)) + 1
			continue
		if not groups.has(formation):
			groups[formation] = []
		(groups[formation] as Array).append(id)
	for formation: String in groups:
		var ids: Array = groups[formation]
		var klass := _formation_class(data, data, ids)
		if klass != "" and _formation_in_boxes(data, ids, {}):
			capacity[klass] = int(capacity.get(klass, 0)) + 1
	return capacity


static func minimums_ok_after(state: Dictionary, data: Dictionary, leaving: Dictionary) -> bool:
	var report := minimums(state, data, leaving.keys())
	for key: String in report:
		if int(report[key].gap) > 0:
			return false
	return true


## 3.5b：因撤离或部署低于最低量时，"必须在第一个可补的机会入盒"。所以增援阶段收口前
## 要先看：缺口还在、且本回合确实有整编够格（20 格内 + 战略可达）的编队能把缺口缩小，
## 那就不能先结束增援。没有合格编队时不拦，免得把局面卡死。
static func minimum_due(state: Dictionary, data: Dictionary) -> String:
	var report := minimums(state, data)
	var missing := ""
	for key: String in report:
		if int(report[key].get("gap", 0)) > 0:
			missing = key
			break
	if missing == "":
		return ""
	# 3.5d A：敌人已经逼到盒门口（轴心战斗单位在标记 5 格内）时，先处理威胁，
	# 最低保有量在威胁解除后再补，这一回合不算“可行机会”，否则会把局面卡死。
	for box_id: String in BOXES:
		var marker := marker_hex(state, data, box_id)
		if marker == "" or box_units(state, box_id).is_empty():
			continue
		for id: String in state.get("opening", {}).get("units", {}):
			var unit: Dictionary = state.opening.units[id]
			if str(unit.get("side", "")) != "axis" or unit.get("combat") != true or _dead_unit(unit):
				continue
			var hex := str(unit.get("hex", ""))
			if hex != "" and _within(data, marker, hex, AUTO_RANGE):
				return ""
	var base_gap := _gap_total(report)
	for box_id: String in BOXES:
		for raw: Variant in _enterable_groups(state, data, box_id):
			var group: Array = raw
			# 入盒后才会被计成一个编队，所以按“已入盒”试算一次再比缺口。
			var trial: Dictionary = state.duplicate(true)
			for member: Variant in group:
				var counter: Dictionary = trial.opening.units[str(member)]
				counter["rvgkBox"] = box_id
				counter["rvgkTurn"] = int(state.get("turn", 1))
			if _gap_total(minimums(trial, data)) < base_gap:
				return "3.5b 最低保有量不足（%s），本回合有能整编入盒的编队，须先补足再结束增援阶段" % missing
	return ""


static func _gap_total(report: Dictionary) -> int:
	var total := 0
	for key: String in report:
		total += int(report[key].get("gap", 0))
	return total


## 3.5b/3.5c 的入盒候选：在图上、满编一起走、且所有成员都在标记 20 格内并能用战略模式到达。
static func _enterable_groups(state: Dictionary, data: Dictionary, box_id: String) -> Array:
	var marker := marker_hex(state, data, box_id)
	if marker == "":
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var groups := {}
	var order := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != "soviet" or _dead_unit(unit) or in_box(unit):
			continue
		var formation := str(unit.get("formation", ""))
		if formation == "":
			continue
		if not groups.has(formation):
			groups[formation] = []
			order.append(formation)
		(groups[formation] as Array).append(id)
	var result := []
	var trace_cache := {}
	var ctx := reach_context(state, data, "soviet", marker, trace_cache)
	for formation: String in order:
		var ids: Array = groups[formation]
		var ready := true
		for raw: Variant in ids:
			var unit: Dictionary = units[str(raw)]
			var hex := str(unit.get("hex", ""))
			if hex == "" or not _within(data, marker, hex, ENTER_RANGE) \
					or not strat_reachable(state, data, hex, marker, "soviet", str(raw), trace_cache, ctx):
				ready = false
				break
		if ready:
			result.append(ids)
	return result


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
		if _within(data, marker, mover_hex, AUTO_RANGE):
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
	var covered := reach(data, marker, radius)
	var marker_panel := _panel(marker)
	var result := []
	for hex: Variant in markers_hexes:
		var target := str(hex)
		if occupied.has(target):
			continue
		if covered.has(target) or (_panel(target) == marker_panel and _distance(marker, target) <= radius):
			result.append(target)
	return result


## 3.5d B：同一编队必须整编同盒释放；有死单位时不能主动释放（未满员）。
static func _release_formation_error(state: Dictionary, ids: Array, box_id: String) -> String:
	var id_set := {}
	for raw: Variant in ids:
		id_set[str(raw)] = true
	for raw: Variant in ids:
		var id := str(raw)
		var unit: Dictionary = state.opening.units.get(id, {})
		var formation := str(unit.get("formation", ""))
		if formation == "":
			continue
		for other_raw: Variant in _formation_ids(state, formation, str(unit.get("side", ""))):
			var other_id := str(other_raw)
			var other: Dictionary = state.opening.units.get(other_id, {})
			if _dead_unit(other):
				return "%s 编队有死单位，不能主动释放" % formation
			if not id_set.has(other_id):
				return "%s 编队必须整编一起释放" % formation
			if str(other.get("rvgkBox", "")) != box_id:
				return "%s 编队必须留在同一个 RVGK 盒" % formation
	return ""


## 3.5c：同一编队必须一起进同一个盒；已经在同盒的单位可以留在原地。
static func _enter_formation_error(state: Dictionary, box_id: String, entering: Dictionary,
		side: String) -> String:
	for raw: Variant in entering:
		var id := str(raw)
		var unit: Dictionary = state.opening.units.get(id, {})
		var formation := str(unit.get("formation", ""))
		if formation == "":
			continue
		for other_raw: Variant in _formation_ids(state, formation, side):
			var other_id := str(other_raw)
			var other: Dictionary = state.opening.units.get(other_id, {})
			if _dead_unit(other) or entering.has(other_id):
				continue
			if str(other.get("rvgkBox", "")) == box_id:
				continue
			return "%s 编队必须整编进入同一个 RVGK 盒" % formation
	return ""


## 3.5d B：主动释放。`placements` 是 [{unitId, hex}]，每格都必须在 5 格内。
## 校验顺序：盒内存在 → 落点半径 → 同回合不得进出 → 满员 → 整编同盒 → 独立单位随坦克集团军 HQ → 最低保有量。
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
		if hex == "" or not _within(data, marker, hex, RELEASE_RANGE):
			return Result.failure("campaign_rvgk_bad_hex", "%s 的落点不在标记 %d 格内" % [unit_id, RELEASE_RANGE])
		# 3.5d B 是往盘面上放单位：格式对但图上没有的格、敌方占据的格都不能放。
		if not _playable(data, hex):
			return Result.failure("campaign_rvgk_bad_hex", "%s 的落点不是本剧本的盘面格" % unit_id)
		if _enemy_occupied(state, hex, side):
			return Result.failure("campaign_rvgk_hex_occupied", "%s 的落点被敌方单位占据" % unit_id)
		if int(unit.get("stepsLost", 0)) > 0:
			return Result.failure("campaign_rvgk_not_full", "%s 未满员，不能主动释放（3.5d B）" % unit_id)
		ids.append(unit_id)
		hexes[hex] = true
		leaving[unit_id] = true
	var formation_error := _release_formation_error(state, ids, box_id)
	if formation_error != "":
		return Result.failure("campaign_rvgk_formation_partial", formation_error)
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
		# 3.5d B：所有轮式/履带 MA 的算子释放后免费加油（Single Unit Method）。
		# 原文限定 “in the phase they are released”，而 12.5c-C 的单枚油只在本阶段有效，
		# 所以这口免费油要带阶段戳：下个阶段要动就得自己付油。
		if _is_wheel_or_track(state, data, unit_id):
			counter["fueled"] = true
			counter["fueledPhase"] = SeriesFuel.phase_key(state)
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
		if hex == "" or not _within(data, marker, hex, AUTO_PLACE):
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
	var entering := {}
	for raw: Variant in unit_ids:
		entering[str(raw)] = true
	var formation_error := _enter_formation_error(state, box_id, entering, side)
	if formation_error != "":
		return Result.failure("campaign_rvgk_formation_partial", formation_error)
	var next: Dictionary = state.duplicate(true)
	var trace_cache := {}
	for raw: Variant in unit_ids:
		var unit_id := str(raw)
		var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
		if unit.is_empty():
			return Result.failure("campaign_rvgk_unknown_unit", "地图上没有这个单位：%s" % unit_id)
		if str(unit.get("side", "")) != side:
			return Result.failure("campaign_rvgk_wrong_side", "%s 不属于 %s" % [unit_id, side])
		if in_box(unit):
			return Result.failure("campaign_rvgk_already_in_box", "%s 已经在盒里" % unit_id)
		if not _within(data, marker, str(unit.get("hex", "")), ENTER_RANGE):
			return Result.failure("campaign_rvgk_too_far", "%s 不在标记 %d 格内" % [unit_id, ENTER_RANGE])
		var mobility := str(unit.get("traceDrawMobility", unit.get("mobility", "leg")))
		if not _marker_traced(state, data, side, marker, mobility, trace_cache):
			return Result.failure("campaign_rvgk_marker_no_trace",
				"标记格 %s 没有追溯补给，战略模式不能在无补给的格内结束移动（OCS 5.8b）" % marker)
		if not strat_reachable(state, data, str(unit.get("hex", "")), marker, side, unit_id, trace_cache):
			return Result.failure("campaign_rvgk_no_path", "%s 没有能用战略模式走到标记的路径" % unit_id)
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
	var independent_re := 0.0
	for id: String in ids:
		var unit: Dictionary = state.opening.units.get(id, {})
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		if unit_class(definition) == TANK_ARMY_HQ:
			hq_count += 1
			continue
		if not _whole_unit(state, data, id):
			independent_re += float(unit.get("currentRe", 0.0))
	if hq_count == 0:
		# 本批不含坦克集团军 HQ 时，只允许不含“独立单位”的批量：军/师本身不算独立单位。
		return _independent_only(state, data, ids) == false
	return independent_re <= float(HQ_RELEASE_RE * hq_count)


## 3.5d B：所有轮式/履带机动类型的算子释放后免费加油（按 Single Unit Method）。
static func _is_wheel_or_track(state: Dictionary, data: Dictionary, id: String) -> bool:
	var unit: Dictionary = state.opening.units.get(id, {})
	if UnitModel.is_fuel_mobility(unit.get("mobility", "")):
		return true
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
	var profile: Variant = definition.get("moveProfile")
	if profile is Dictionary and UnitModel.is_fuel_mobility((profile as Dictionary).get("mobility", "")):
		return true
	var move_profile: Variant = definition.get("moveFaceProfile")
	return move_profile is Dictionary \
		and UnitModel.is_fuel_mobility((move_profile as Dictionary).get("mobility", ""))


## 军/师（含真实数据里的 formation 字段）都算“整建制”，不是 3.5d B 的独立单位。
static func _whole_unit(state: Dictionary, data: Dictionary, id: String) -> bool:
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(id, {})
	if str(unit.get("formation", "")) != "":
		return true
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
	if str(definition.get("kind", "")) == "formation":
		return true
	var name := str(definition.get("name", ""))
	return name.ends_with("Div") or name.ends_with("Division")


## 独立单位 = 不属于任何军/师的单兵种单位（旅/团/营）。师与军本身可以单独出盒。
static func _independent_only(state: Dictionary, data: Dictionary, ids: Array) -> bool:
	var has_formation := false
	var has_independent := false
	for raw: Variant in ids:
		var id := str(raw)
		if _whole_unit(state, data, id):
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
				"class": unit_class(definition), "re": float(unit.get("currentRe", 0.0))}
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


## 3.5a A 的运费：`{ok, cost, detail, reason}`。复线减半、运输破坏区翻倍都走 §13.3a。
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


## 标记铁路移动：3.5a A 的 5 RE 按 §13.3a 扣运力（复线减半、运输破坏区翻倍），只改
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


## 3.5c：入盒要求"能用战略模式走到标记"（OCS 5.8）。这里按战略模式的真实行走条件判：
## MA 取印刷值加倍（5.8），逐格按该单位机动类型的地形取费，敌方单位格与敌方 ZOC 都不能进
## （5.8a），横渡类“全耗”格边不算正常一步；终点还要落在有追溯补给的格（5.8b），所以标记
## 格本身必须对本方有 trace。邻接表没露出这两格时只能按 20 格判。
##
## `ctx` 由 `reach_context()` 生成：阻挡格是 O(单位数)、标记追溯要建整张补给网，逐单位重算
## 会让 01 这种千单位盘面的增援界面卡上几分钟，所以同一次扫描内必须共用一份。
static func strat_reachable(state: Dictionary, data: Dictionary, from_hex: String, marker: String,
		side: String, unit_id := "", trace_cache: Variant = null, ctx: Dictionary = {}) -> bool:
	if from_hex == "" or marker == "":
		return false
	if ctx.is_empty() or str(ctx.get("marker", "")) != marker:
		ctx = reach_context(state, data, side, marker, trace_cache)
	elif trace_cache is Dictionary:
		ctx["trace"] = trace_cache
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
	var mobility := str(unit.get("traceDrawMobility", unit.get("mobility", "leg")))
	if not _marker_traced(state, data, side, marker, mobility, ctx.get("trace")):
		return false
	if from_hex == marker:
		return true
	var neighbors: Dictionary = ctx.get("neighbors", {})
	if not neighbors.has(from_hex) or not neighbors.has(marker):
		return true
	var blocked: Dictionary = ctx.get("blocked", {})
	if blocked.has(from_hex):
		return false
	var budget := _strategic_ma(unit)
	if budget <= 0.0:
		# 没有 MA 数据时（夹具、旧档）退回只按邻接与阻挡判，不因缺字段误拒。
		return _adjacent_reachable(neighbors, blocked, from_hex, marker)
	var weather := str(ctx.get("weather", "dry"))
	if weather == "thaw":
		return false
	var reverse: Dictionary = ctx.get("reverse", {})
	if not reverse.has(mobility):
		reverse[mobility] = _reverse_reach(data, ctx, side, mobility, weather)
		ctx["reverse"] = reverse
		var cache_key := str(ctx.get("cache_key", ""))
		if cache_key != "" and not _reach_cache.has(cache_key):
			if _reach_cache.size() >= 24:
				_reach_cache.clear()
			_reach_cache[cache_key] = reverse
	var costs: Dictionary = reverse[mobility]
	return costs.has(from_hex) and float(costs[from_hex]) <= budget + 0.0001


## 从标记格反向做一次 Dijkstra：前向一步 prev→cur 的取费只进 cur 格，所以反向放松
## 直接用同一 `step_cost(prev, cur)` 即可。同一渲染/同一次校验内按机动类型各算一次，
## 供所有单位查表；避免 01 这种千单位盘面每单位重跑一次有界 Dijkstra 卡住界面。
static func _reverse_reach(data: Dictionary, ctx: Dictionary, side: String, mobility: String,
		weather: String) -> Dictionary:
	var graph: Dictionary = ctx.get("graph", {})
	var neighbors: Dictionary = ctx.get("neighbors", {})
	var blocked: Dictionary = ctx.get("blocked", {})
	var marker := str(ctx.get("marker", ""))
	var best := {marker: 0.0}
	if marker == "" or blocked.has(marker):
		return best
	var bridge_hexes: Dictionary = ctx.get("bridge", {})
	var definitions: Dictionary = ctx.get("definitions", {})
	var heap: Array = [[0.0, marker]]
	while not heap.is_empty():
		var top: Array = _heap_pop(heap)
		var cur := str(top[1])
		var spent := float(top[0])
		if spent > float(best.get(cur, 1.0e9)):
			continue
		for raw: Variant in neighbors.get(cur, []):
			var prev := str(raw)
			if blocked.has(prev):
				continue
			var step: Variant = TerrainCost.step_cost(graph, prev, cur, mobility, weather, true, data,
				CampaignBridges.overlay_from(bridge_hexes, graph, side, prev, cur, true, definitions))
			if step == null or step is String:
				continue
			var total := spent + float(step)
			if total < float(best.get(prev, 1.0e9)):
				best[prev] = total
				_heap_push(heap, [total, prev])
	return best


## 同一条命令/同一次渲染内共用：阻挡格、邻接表、标记格追溯结果只算一遍。
static func reach_context(state: Dictionary, data: Dictionary, side: String, marker: String,
		trace_cache: Variant = null) -> Dictionary:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var neighbors: Dictionary = graph.get("neighbors", {})
	var weather := "dry"
	var weather_state: Variant = state.get("weather")
	if weather_state is Dictionary:
		weather = str((weather_state as Dictionary).get("ground", "dry"))
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var blocked := _strat_blocked(state, neighbors, side)
	var bridge := CampaignBridges.occupied(state, definitions)
	var blocked_keys: Array = blocked.keys()
	blocked_keys.sort()
	# 无真实剧本数据（夹具）不缓存：避免不同 mapGraph 共用空 scenarioId/hexIds 时串表。
	var scenario_id := str(data.get("scenarioId", ""))
	var hex_ids: Variant = data.get("hexIds", [])
	var cache_key := ""
	if scenario_id != "" and hex_ids is Array and not (hex_ids as Array).is_empty():
		cache_key = "%s|%s|%s|%s|%s|%s|%s" % [
			scenario_id, data.get("hexIds", []).hash(), marker, side, weather,
			",".join(blocked_keys), _bridge_signature(bridge, side, definitions)]
	var reverse: Variant = _reach_cache.get(cache_key, null) if cache_key != "" else null
	if not reverse is Dictionary:
		reverse = {}
	return {
		"graph": graph,
		"neighbors": neighbors,
		"blocked": blocked,
		"marker": marker,
		"weather": weather,
		"trace": trace_cache if trace_cache is Dictionary else {},
		# 5.8 战略模式并不限于沿路，仍按地形取费：13.8b 架桥与 1.5 舟桥照常降费。
		"bridge": bridge,
		"definitions": definitions,
		"reverse": reverse,
		"cache_key": cache_key,
	}


## 战略成本缓存只认会影响反向 Dijkstra 的事实（标记、天气、阻挡格、友方桥层）。
## 苏军增援阶段逐条放置增援时敌方位置与桥层都不变，同一成本图可跨多次渲染复用。
static var _reach_cache: Dictionary = {}


static func _bridge_signature(by_hex: Dictionary, side: String, definitions: Dictionary) -> String:
	var parts := []
	for hex: Variant in by_hex:
		var text := str(hex)
		if CampaignBridges._has_pontoon(by_hex, side, text, definitions):
			parts.append("p:" + text)
		elif CampaignBridges._has_engineer(by_hex, side, text, definitions):
			parts.append("e:" + text)
	parts.sort()
	return ",".join(parts)


## 战略模式走位：按地形取费做有界 Dijkstra，越出 MA 的一律不入堆，碰到标记格即返回。
static func _reach_within(side: String, graph: Dictionary, neighbors: Dictionary, blocked: Dictionary,
		mobility: String, weather: String, from_hex: String, marker: String, budget: float,
		data: Dictionary, bridge_hexes: Dictionary = {}, definitions: Dictionary = {}) -> bool:
	var best := {from_hex: 0.0}
	var heap: Array = [[0.0, from_hex]]
	while not heap.is_empty():
		var top: Array = _heap_pop(heap)
		var at := str(top[1])
		var spent := float(top[0])
		if spent > float(best.get(at, 1.0e9)):
			continue
		for raw: Variant in neighbors.get(at, []):
			var to := str(raw)
			if blocked.has(to):
				continue
			var step: Variant = TerrainCost.step_cost(graph, at, to, mobility, weather, true, data,
				CampaignBridges.overlay_from(bridge_hexes, graph, side, at, to, true, definitions))
			if step == null or step is String:
				continue
			var total := spent + float(step)
			if total > budget + 0.0001:
				continue
			if to == marker:
				return true
			if total < float(best.get(to, 1.0e9)):
				best[to] = total
				_heap_push(heap, [total, to])
	return false


static func _heap_push(heap: Array, entry: Array) -> void:
	heap.append(entry)
	var index := heap.size() - 1
	while index > 0:
		var parent := (index - 1) / 2
		if float(heap[parent][0]) <= float(heap[index][0]):
			break
		var swap: Array = heap[parent]
		heap[parent] = heap[index]
		heap[index] = swap
		index = parent


static func _heap_pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var index := 0
		while true:
			var left := index * 2 + 1
			var right := left + 1
			var smallest := index
			if left < heap.size() and float(heap[left][0]) < float(heap[smallest][0]):
				smallest = left
			if right < heap.size() and float(heap[right][0]) < float(heap[smallest][0]):
				smallest = right
			if smallest == index:
				break
			var swap: Array = heap[smallest]
			heap[smallest] = heap[index]
			heap[index] = swap
			index = smallest
	return top


## OCS 5.8b：战略模式的单位永远吃不到图上补给，必须在“当前拥有追溯补给”的格内结束移动。
## 入盒的终点就是标记格，所以标记格本身要能追溯到补给。夹具与旧档没有 supplySources 时
## 不判（与上面的邻接表退化同口径），免得把测试与旧存档误拒。
static func _marker_traced(state: Dictionary, data: Dictionary, side: String, marker: String,
		mobility: String, cache: Variant) -> bool:
	if marker == "":
		return false
	var listed: Variant = data.get("view", {}).get("supplySources", {}).get(side, [])
	if not (listed is Array) or (listed as Array).is_empty():
		return true
	var key := "%s|%s" % [marker, mobility]
	if cache is Dictionary and (cache as Dictionary).has(key):
		return bool((cache as Dictionary)[key])
	var entry: Dictionary = CampaignSupply.trace_network_entry(state, data, side)
	CampaignSupply.trace_covers(entry, mobility)
	var net: RefCounted = entry.net
	var res: Dictionary = entry.get("res", {})
	if not entry.has("res"):
		entry["res"] = res
	if not res.has(key):
		res[key] = net.has_trace(marker, mobility)
	var ok: bool = bool(res[key])
	if cache is Dictionary:
		(cache as Dictionary)[key] = ok
	return ok


## OCS 5.8：战略模式的移动力是算子移动力的两倍。01–09 的算子用 `allowance` 记当前朝向的
## 移动面 MA，所以这里只做加倍，不另立一套印值表。取不到 MA 时返回 0，由调用方退回旧口径。
static func _strategic_ma(unit: Dictionary) -> float:
	if unit.is_empty():
		return 0.0
	var current: Variant = unit.get("allowance")
	if current is int or current is float:
		return float(current) * 2.0
	return 0.0


## 没有 MA 数据时的旧口径：只按邻接与阻挡判（夹具与旧档专用）。
static func _adjacent_reachable(neighbors: Dictionary, blocked: Dictionary, from_hex: String,
		marker: String) -> bool:
	var seen := {from_hex: true}
	var frontier := [from_hex]
	while not frontier.is_empty():
		var next_frontier := []
		for at: String in frontier:
			for raw: Variant in neighbors.get(at, []):
				var to := str(raw)
				if seen.has(to) or blocked.has(to):
					continue
				if to == marker:
					return true
				seen[to] = true
				next_frontier.append(to)
		frontier = next_frontier
	return false


## 战略模式不能进入的格：敌方单位所在格，加敌方战斗单位的相邻格（敌方 ZOC）。
static func _strat_blocked(state: Dictionary, neighbors: Dictionary, side: String) -> Dictionary:
	var blocked := {}
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) == side or _dead_unit(unit):
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		blocked[hex] = true
		if unit.get("combat") == true:
			for raw: Variant in neighbors.get(hex, []):
				blocked[str(raw)] = true
	return blocked


## 3.5a B：轴心战斗单位 10 格内为禁区；被 Kessel HQ 供给的单位不计。
## 只认 `combat`，不看 mode；Kessel HQ 自身不是“被它供给的单位”，仍会封锁。
static func _safe_from_axis(state: Dictionary, data: Dictionary, hex: String) -> bool:
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != "axis" or unit.get("combat") != true:
			continue
		if CampaignSupply.kessel_supplied(state, id):
			continue
		if _within(data, hex, str(unit.get("hex", "")), AXIS_SAFE_RANGE):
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
	var turn := int(state.get("turn", 1))
	var report := minimums(state, data)
	var hq_allow := int(report[TANK_ARMY_HQ]["have"]) - int(report[TANK_ARMY_HQ]["need"])
	if hq_allow <= 0:
		return []
	var hq := ""
	for id: String in box_units(state, box_id):
		var unit: Dictionary = state.opening.units[id]
		if unit_class(definitions.get(str(unit.get("definition", "")), {})) != TANK_ARMY_HQ:
			continue
		if str(unit.get("side", "")) != side or int(unit.get("stepsLost", 0)) > 0 \
				or int(unit.get("rvgkTurn", -1)) == turn:
			continue
		hq = id
		break
	if hq == "":
		return []
	var units := []
	var total_re := 0.0
	for id: String in box_units(state, box_id):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != side or int(unit.get("stepsLost", 0)) > 0 \
				or int(unit.get("rvgkTurn", -1)) == turn:
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		if unit_class(definition) != "" or _whole_unit(state, data, id):
			continue
		var re := float(unit.get("currentRe", 1.0))
		if re <= 0.0:
			continue
		if total_re + re > float(HQ_RELEASE_RE):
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
	var seen_formations := {}
	for id: String in box_units(state, box_id):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != side:
			continue
		if int(unit.get("rvgkTurn", -1)) == turn or int(unit.get("stepsLost", 0)) > 0:
			continue
		var formation := str(unit.get("formation", ""))
		if formation != "":
			if seen_formations.has(formation):
				continue
			seen_formations[formation] = true
			var group_ids := _formation_ids(state, formation, side)
			var complete := true
			for raw: Variant in group_ids:
				var group_unit: Dictionary = state.opening.units.get(str(raw), {})
				if _dead_unit(group_unit) or int(group_unit.get("stepsLost", 0)) > 0 \
						or str(group_unit.get("rvgkBox", "")) != box_id \
						or int(group_unit.get("rvgkTurn", -1)) == turn:
					complete = false
					break
			if not complete:
				continue
			var group_class := _formation_class(state, data, group_ids)
			if group_class == "":
				continue
			var group_used := int(per_class.get(group_class, 0))
			if group_used >= int(allow.get(group_class, 0)):
				continue
			per_class[group_class] = group_used + 1
			chosen.append_array(group_ids)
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


## 3.5d A：只看堆内是否有 Axis combat unit，不看 mode；仅 Kessel 供给的单位不算。
static func trigger_for_units(state: Dictionary, unit_ids: Array) -> bool:
	for raw: Variant in unit_ids:
		var id := str(raw)
		var unit: Dictionary = state.get("opening", {}).get("units", {}).get(id, {})
		if unit.get("combat") == true and not CampaignSupply.kessel_supplied(state, id):
			return true
	return false


## 3.5d A：沿整条路径逐格触发；起点不触发，离图盒格忽略。
## `origin` 必须是**移动前**所在格：调用方此时单位已落到终点，若仍从盘面读 hex
## 就会把终点误当起点跳过，终点首次进入 5 格圈的情形反而漏放。
static func auto_release_path(state: Dictionary, data: Dictionary, path: Array,
		unit_ids: Array, side: String = "soviet", origin: String = "") -> Dictionary:
	if not trigger_for_units(state, unit_ids):
		return state
	var start := origin
	if start == "" and not unit_ids.is_empty():
		start = str(state.get("opening", {}).get("units", {}).get(str(unit_ids[0]), {}).get("hex", ""))
	var next := state
	for raw: Variant in path:
		var hex := str(raw)
		if hex == "" or hex == start or hex.begins_with("off:"):
			continue
		next = auto_release(next, data, hex, true, side)
	return next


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
	var used_re := 0.0
	for id: String in ids:
		var re := maxf(float(state.opening.units[id].get("currentRe", 1.0)), 0.0)
		if re <= 0.0:
			return []
		while index < spots.size() and used_re + re > 4.0:
			index += 1
			used_re = 0.0
		if index >= spots.size():
			return []
		placements.append({"unitId": id, "hex": str(spots[index])})
		used_re += re
	return placements


static func _normalize(placements: Variant) -> Array:
	if placements is Array:
		return placements
	return []


## TTW 四张字母图的印刷格距只在本图内成立（A/B/C/D 之间 HexGrid 一律给 999）。
## 盘面却是拼起来的：C62.0 与 D1.1、A62.0 与 B1.0 都是相邻格。所以 RVGK 的
## 10／20／5／3 格半径走 `mapGraph.neighbors` 的邻接 BFS，与 AGS 投送距离同口径。
static func reach(data: Dictionary, from_hex: String, radius: int) -> Dictionary:
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	if from_hex == "" or radius < 0 or not neighbors.has(from_hex):
		return {}
	var distances := {from_hex: 0}
	var frontier := [from_hex]
	for step in range(1, radius + 1):
		var next_frontier := []
		for at: String in frontier:
			for raw: Variant in neighbors.get(at, []):
				var to := str(raw)
				if distances.has(to):
					continue
				distances[to] = step
				next_frontier.append(to)
		frontier = next_frontier
		if frontier.is_empty():
			break
	return distances


## 接缝感知的格距；不连通或超出 `limit` 时返回 `limit + 1`。
static func map_distance(data: Dictionary, from_hex: String, to_hex: String, limit: int = 20) -> int:
	if from_hex == to_hex:
		return 0
	var distances := reach(data, from_hex, limit)
	if distances.has(to_hex):
		return int(distances[to_hex])
	return limit + 1


## 半径判定：跨图只认邻接 BFS；同图内仍以印刷格距为准（数据包窗口可能只露出
## 部分邻接表，用邻接缺失去否掉同格距会误伤）。
static func _within(data: Dictionary, from_hex: String, to_hex: String, radius: int) -> bool:
	if from_hex == to_hex:
		return true
	if reach(data, from_hex, radius).has(to_hex):
		return true
	return _panel(from_hex) == _panel(to_hex) and _distance(from_hex, to_hex) <= radius


static func _panel(hex: String) -> String:
	var text := hex.strip_edges()
	return text.substr(0, 1).to_upper() if text.length() > 0 else ""


## 落点必须是本剧本盘面上真有的格；`hexLayout` 缺失时退回邻接表的键集。
static func _playable(data: Dictionary, hex: String) -> bool:
	if hex == "" or hex.begins_with("off:"):
		return false
	var view: Dictionary = data.get("view", {})
	var hexes: Dictionary = view.get("hexLayout", {}).get("hexes", {})
	if hexes.is_empty():
		hexes = view.get("mapGraph", {}).get("neighbors", {})
	return hexes.has(hex)


## 3.5d B 的落点不能是敌方单位占据的格。
static func _enemy_occupied(state: Dictionary, hex: String, side: String) -> bool:
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) == side or _dead_unit(unit):
			continue
		if str(unit.get("hex", "")) == hex:
			return true
	return false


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
