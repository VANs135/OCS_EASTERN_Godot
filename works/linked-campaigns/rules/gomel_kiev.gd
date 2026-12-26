extends RefCounted

## L3（TFB—第三冬联动层）：06「戈梅利–基辅攻势」专属规则判定。
## 只做 06 的可玩区、目标区、到达渠道、死堆/离场计分与游击队日期判定；
## 通用地形、天气、补给与战斗结算沿用通规/各作既有层。
const Result := preload("res://scripts/core/result.gd")
const Topology := preload("res://scripts/data/board_topology.gd")
const Map := preload("res://works/linked-campaigns/data/board.gd")
const OpeningRules := preload("res://works/linked-campaigns/rules/opening_rules.gd")


static func parse_world(hex: String) -> Array:
	var text := hex.strip_edges().to_upper()
	if not text.begins_with("M"):
		return []
	var parts := text.substr(1).split(".")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return []
	return [int(parts[0]), int(parts[1])]


static func make_world(col: int, row: int) -> String:
	return "M%d.%d" % [col, row]


static func printed_group(map_letter: String) -> String:
	var letter := map_letter.strip_edges().to_upper()
	return "third-winter" if letter in ["A", "B"] else ("tfb" if letter in ["C", "D"] else "")


static func hex_in_rect(hex: String, rect: Dictionary) -> bool:
	var pos := parse_world(hex)
	if pos.is_empty():
		return false
	var col := int(pos[0])
	var row := int(pos[1])
	return col >= int(rect.get("minCol", 0)) and col <= int(rect.get("maxCol", -1)) \
		and row >= int(rect.get("minRow", 0)) and row <= int(rect.get("maxRow", -1))


static func playable_hexes(board: Dictionary, runtime: Dictionary) -> Array:
	var rect: Dictionary = runtime.get("bounds", {}).get("worldRect", {}) \
		if runtime.get("bounds", {}) is Dictionary else {}
	var out: Array = []
	for raw: Variant in board.get("hexes", {}):
		var hex := str(raw)
		if not hex_in_rect(hex, rect):
			continue
		var row: Dictionary = board.hexes[hex]
		if row.has("on_map") and not bool(row.on_map):
			continue
		out.append(hex)
	out.sort_custom(func(a: String, b: String) -> bool:
		var pa := parse_world(a)
		var pb := parse_world(b)
		if int(pa[0]) != int(pb[0]):
			return int(pa[0]) < int(pb[0])
		return int(pa[1]) < int(pb[1]))
	return out


static func _blocked_major_river_edges(board: Dictionary, start: String, end: String) -> Dictionary:
	if not board.get("hexes", {}).has(start) or not board.get("hexes", {}).has(end):
		return Result.failure("link:06-pripyat-hex", "普里皮亚季河端点不在联动地图上")
	var comp := {start: true}
	var queue: Array = [start]
	var index := 0
	while index < queue.size():
		var cur := str(queue[index])
		index += 1
		for raw_to: Variant in board.get("neighbors", {}).get(cur, []):
			var to := str(raw_to)
			if comp.has(to):
				continue
			var edge: Dictionary = board.edges.get(Topology.edge_key(cur, to), {})
			if str(edge.get("river_class", "")) != "major":
				continue
			comp[to] = true
			queue.append(to)
	if not comp.has(end):
		return Result.failure("link:06-pripyat-link", "普里皮亚季河端点不在同一大河连通分量")
	var blocked := {}
	for raw_cur: Variant in comp:
		var cur := str(raw_cur)
		for raw_to: Variant in board.get("neighbors", {}).get(cur, []):
			var to := str(raw_to)
			if not comp.has(to):
				continue
			var key := Topology.edge_key(cur, to)
			var edge: Dictionary = board.edges.get(key, {})
			if str(edge.get("river_class", "")) == "major":
				blocked[key] = true
	return Result.success({"component": comp, "blocked": blocked})


## 原文胜负条件：无苏军单位位于普里皮亚季河（TTW B6.33 至 TFB C58.14 大河）以西、
## 且 Bxx.33 行以北（含）的目标区。TTW B33 行对应世界行 67；世界行向北递增，
## 故“以北（含）”为世界行 ≥ 67。先沿西缘（河在西缘 M58.82 出海/出界处及以南）洪泛出
## 河西一侧 252 格，再截取世界行 ≥ 67 的北段得 97 格。
static func northwest_objective(board: Dictionary, runtime: Dictionary) -> Dictionary:
	var cfg: Dictionary = runtime.get("northwestObjective", {}) if runtime.get("northwestObjective") is Dictionary else {}
	var start := Map.to_world(board, str(cfg.get("pripyatWorkStart", "third-winter")),
		str(cfg.get("pripyatStart", "B6.33")))
	var end := Map.to_world(board, str(cfg.get("pripyatWorkEnd", "tfb")),
		str(cfg.get("pripyatEnd", "C58.14")))
	if start == "" or end == "":
		return Result.failure("link:06-pripyat", "普里皮亚季河目标区缺少印刷格")
	var flood := _blocked_major_river_edges(board, start, end)
	if not flood.ok:
		return flood
	var blocked: Dictionary = flood.value.blocked
	var playable := playable_hexes(board, runtime)
	var playable_set := {}
	for hex: String in playable:
		playable_set[hex] = true
	var west_col := int(cfg.get("westEdgeColumn", 58))
	var north_row := int(cfg.get("northRowWorld", 67))
	var end_pos := parse_world(end)
	var seed_max_row := int(end_pos[1])
	var visited := {}
	var queue: Array = []
	for hex: String in playable:
		var pos := parse_world(hex)
		if int(pos[0]) == west_col and int(pos[1]) <= seed_max_row:
			visited[hex] = true
			queue.append(hex)
	var index := 0
	while index < queue.size():
		var cur := str(queue[index])
		index += 1
		for raw_to: Variant in board.get("neighbors", {}).get(cur, []):
			var to := str(raw_to)
			if visited.has(to) or not playable_set.has(to):
				continue
			if blocked.has(Topology.edge_key(cur, to)):
				continue
			visited[to] = true
			queue.append(to)
	var inside: Array = []
	for raw: Variant in visited:
		var hex := str(raw)
		if int(parse_world(hex)[1]) >= north_row:
			inside.append(hex)
	inside.sort_custom(func(a: String, b: String) -> bool:
		var pa := parse_world(a)
		var pb := parse_world(b)
		if int(pa[0]) != int(pb[0]):
			return int(pa[0]) < int(pb[0])
		return int(pa[1]) < int(pb[1]))
	var expected := int(cfg.get("expectedHexes", 0))
	if expected > 0 and inside.size() != expected:
		return Result.failure("link:06-northwest-size",
			"普里皮亚季河西北目标区应为 %d 格，实算 %d 格" % [expected, inside.size()])
	var inside_set := {}
	for hex: String in inside:
		inside_set[hex] = true
	return Result.success({"hexes": inside, "set": inside_set, "count": inside.size(),
		"blockedEdges": blocked.size(), "pripyatStart": start, "pripyatEnd": end})


static func is_artillery_or_organic_truck(entry: Dictionary) -> bool:
	var ref := str(entry.get("ref", ""))
	var lower := ref.to_lower()
	if lower.contains("arty") or lower.contains("mort") or lower.contains("katy") \
			or lower.contains("werfer"):
		return true
	if lower.contains("organic truck"):
		return true
	var parts := ref.split(" ", false)
	return not parts.is_empty() and str(parts[-1]).to_lower() == "truck"


## 原文：每 2 个进入 Dead Pile 的轴心装甲师单位（不含炮兵与 Organic Truck）给苏军 1 VP。
## 20 PG Div 属装甲掷弹兵师，严格按 “Panzer Division” 口径不计入。
static func axis_panzer_division_unit(entry: Dictionary) -> bool:
	if str(entry.get("side", "")).to_lower() != "axis":
		return false
	if is_artillery_or_organic_truck(entry):
		return false
	var formation := str(entry.get("formation", ""))
	if formation != "":
		if formation.contains("Pz Div") or formation.to_lower().contains("panzer division"):
			return true
		return false
	var ref := str(entry.get("ref", ""))
	if ref.begins_with("Ge ") and (ref.contains(".Pz ") or ref.contains(".Pz.")):
		return true
	return false


static func dead_pile_panzer_count(dead_pile: Array) -> int:
	var count := 0
	for raw: Variant in dead_pile:
		if raw is Dictionary and axis_panzer_division_unit(raw):
			count += 1
	return count


static func _axis_corps_hq_at(game: Dictionary, hex: String, group: String) -> bool:
	for raw: Variant in (game.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != "axis" or str(unit.get("hex", "")) != hex:
			continue
		if str(unit.get("mapGroup", "")) != group:
			continue
		var ref := str(unit.get("ref", ""))
		if ref.contains("HQ") and ref.contains("Corps"):
			return true
	return false


static func arrival_hex_allowed(game: Dictionary, channel: String, hex: String, kind: String = "ground") -> bool:
	var runtime: Dictionary = game.get("runtime", {}) if game.get("runtime") is Dictionary else {}
	var channels: Dictionary = runtime.get("arrivalChannels", {}) if runtime.get("arrivalChannels") is Dictionary else {}
	var playable_set: Dictionary = game.get("playableSet", {}) if game.get("playableSet") is Dictionary else {}
	if playable_set.size() > 0 and not playable_set.has(hex):
		return false
	if channel == "1 Ukr Front HQ" or channel == "1 Belo Front HQ":
		var cfg: Dictionary = channels.get(channel, {}) if channels.get(channel) is Dictionary else {}
		var ref := str(cfg.get("frontHq", ""))
		if ref == "":
			return false
		for raw: Variant in (game.get("units", {}) as Dictionary).values():
			if raw is Dictionary and str((raw as Dictionary).get("ref", "")) == ref \
					and str((raw as Dictionary).get("hex", "")) == hex:
				return true
		return false
	if channel == "Third Winter Corps HQ or west edge of Map A":
		if kind != "ground" and kind != "sp":
			return false
		var west: Dictionary = game.get("mapAWestEdge", {}) if game.get("mapAWestEdge") is Dictionary else {}
		if west.has(hex):
			return true
		var cfg: Dictionary = channels.get(channel, {}) if channels.get(channel) is Dictionary else {}
		return _axis_corps_hq_at(game, hex, str(cfg.get("corpsHqGroup", "third-winter")))
	if channel == "Any Soviet Air Base":
		if kind != "air":
			return false
		var bases: Dictionary = game.get("airBases", {}) if game.get("airBases") is Dictionary else {}
		var base: Dictionary = bases.get(hex, {}) if bases.get(hex) is Dictionary else {}
		return str(base.get("side", "")) == "soviet" and int(base.get("level", 0)) > 0
	return false


static func arrival_targets(game: Dictionary, channel: String, kind: String = "ground") -> Array:
	var out: Array = []
	if channel == "1 Ukr Front HQ" or channel == "1 Belo Front HQ":
		var ref := "Sov HQ 1st Ukr Front" if channel == "1 Ukr Front HQ" else "Sov HQ 1st Belo Front"
		for raw: Variant in (game.get("units", {}) as Dictionary).values():
			if raw is Dictionary and str((raw as Dictionary).get("ref", "")) == ref:
				var hex := str((raw as Dictionary).get("hex", ""))
				if arrival_hex_allowed(game, channel, hex, kind):
					out.append(hex)
		return out
	if channel == "Third Winter Corps HQ or west edge of Map A":
		var west: Dictionary = game.get("mapAWestEdge", {}) if game.get("mapAWestEdge") is Dictionary else {}
		for raw_hex: Variant in west:
			out.append(str(raw_hex))
		for raw: Variant in (game.get("units", {}) as Dictionary).values():
			if not raw is Dictionary:
				continue
			var unit: Dictionary = raw
			if str(unit.get("side", "")) != "axis" or str(unit.get("mapGroup", "")) != "third-winter":
				continue
			var ref := str(unit.get("ref", ""))
			if ref.contains("HQ") and ref.contains("Corps"):
				var hex := str(unit.get("hex", ""))
				if not out.has(hex) and arrival_hex_allowed(game, channel, hex, kind):
					out.append(hex)
		out.sort()
		return out
	if channel == "Any Soviet Air Base":
		var bases: Dictionary = game.get("airBases", {}) if game.get("airBases") is Dictionary else {}
		var keys: Array = bases.keys()
		keys.sort()
		for raw_hex: Variant in keys:
			var hex := str(raw_hex)
			if arrival_hex_allowed(game, channel, hex, kind):
				out.append(hex)
		return out
	return out


static func odd_date(date: String) -> bool:
	var day_text := str(date).get_slice("-", 2)
	if not day_text.is_valid_int():
		return false
	return int(day_text) % 2 == 1


static func northwest_has_soviet(game: Dictionary) -> bool:
	var zone: Dictionary = game.get("northwestObjectiveSet", {}) if game.get("northwestObjectiveSet") is Dictionary else {}
	for raw: Variant in (game.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) == "soviet" and zone.has(str(unit.get("hex", ""))):
			return true
	return false


## 从当前盘面/台账汇总 06 胜负事实，再交给联动层共用 score_gomel_kiev。
static func score(game: Dictionary) -> Dictionary:
	var control: Dictionary = game.get("cityControl", {}) if game.get("cityControl") is Dictionary else {}
	var kiev: Array = game.get("kievHexes", []) if game.get("kievHexes") is Array else []
	var kiev_soviet := kiev.size() > 0
	var kiev_axis := kiev.size() > 0
	for raw_hex: Variant in kiev:
		var side := str(control.get(str(raw_hex), ""))
		if side != "soviet":
			kiev_soviet = false
		if side != "axis":
			kiev_axis = false
	var kiev_holder := ""
	if kiev_soviet:
		kiev_holder = "soviet"
	elif kiev_axis:
		kiev_holder = "axis"
	var gomel_side := str(control.get(str(game.get("gomelHex", "")), ""))
	var dead: Array = game.get("deadPile", []) if game.get("deadPile") is Array else []
	var facts := {
		"sovietControlsGomel": gomel_side == "soviet",
		"axisControlsGomel": gomel_side == "axis",
		"allFiveKievHexesControlledBy": kiev_holder,
		"eligibleAxisPanzerUnitsDead": dead_pile_panzer_count(dead),
		"sovietCombatStepsExitedWest": int(game.get("exitCombatSteps", 0)),
		"noSovietsInNorthwestObjective": not northwest_has_soviet(game),
	}
	var scored := OpeningRules.score_gomel_kiev(facts)
	scored["facts"] = facts
	return scored