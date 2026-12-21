extends RefCounted

## 斯摩棱斯克增援 / 到达卡（OCS 13.6、13.6b、13.6c、专规 1.6a/2.1/2.1a/3.1/2.4）。
## 数据源：arrivals-axis.json / arrivals-soviet.json；地图事实取自 Board / map-config。

const Result := preload("res://scripts/core/result.gd")
const MapData := preload("res://works/smolensk/data/map_data.gd")

const MONTHS := ["january", "february", "march", "april", "may", "june", "july",
	"august", "september", "october", "november", "december"]
const ALIASES := {"inf": "rifle", "mil": "militia", "mtr": "mot", "motorized": "mot",
	"mtn": "mountain", "abn": "airborne", "para": "airborne", "tk": "tank", "pz": "panzer",
	"cav": "cavalry", "arty": "artillery", "at": "antitank", "pj": "antitank",
	"bde": "brigade", "rgt": "regiment", "bn": "battalion", "co": "company", "div": "division",
	"krd": "recon", "mc": "recon", "aufk": "recon", "arm": "armored", "rec": "recon"}
const NOISE := ["each", "step", "steps", "loaded", "with", "sp", "2x", "3x", "4x", "5x", "6x",
	"7x", "8x", "9x", "10x", "see", "and", "the", "points", "point", "markers", "reserve",
	"ge", "ru", "so", "axis", "soviet"]


static func normalize_date(text: String) -> String:
	var cleaned := text.strip_edges()
	if cleaned.length() >= 10 and cleaned[4] == "-":
		return cleaned
	var parts := cleaned.split(" ")
	if parts.size() < 2 or not parts[0].is_valid_int():
		return ""
	var month_token := parts[1].to_lower().substr(0, 3)
	var month := -1
	for index in MONTHS.size():
		if MONTHS[index].substr(0, 3) == month_token:
			month = index + 1
			break
	if month < 0:
		return ""
	return "1941-%02d-%02d" % [month, int(parts[0])]


static func plan(game: RefCounted, side := "", date := "") -> Dictionary:
	var use_side: String = side if side != "" else game.actor()
	var use_date: String = date if date != "" else str(game.board.date)
	var doc: Dictionary = game.catalog.documents.axisArrivals if use_side == "axis" else game.catalog.documents.sovietArrivals
	var blocks: Array = doc.get("blocks", [])
	var demands: Array = []
	var removals: Array = []
	var notes: Array = []
	for block: Dictionary in blocks:
		if normalize_date(str(block.get("date", ""))) != use_date:
			continue
		for note: Variant in block.get("notes", []):
			notes.append(str(note))
		for raw: Variant in block.get("remove", []):
			removals.append({"kind": "remove", "raw": str(raw), "rule": "1.6a", "done": false})
		for raw: Variant in block.get("deadPile", []):
			removals.append({"kind": "deadPile", "raw": str(raw), "rule": "1.6a", "done": false})
		var groups: Array = block.get("groups", [])
		if not groups.is_empty():
			for group: Dictionary in groups:
				var label := str(group.get("label", ""))
				for item: Dictionary in group.get("units", []):
					demands.append(_demand(game, use_side, use_date, item, label))
		else:
			var entries: Dictionary = block.get("entries", {})
			for label: String in entries:
				for raw: Variant in entries[label]:
					demands.append(_demand(game, use_side, use_date, {"raw": str(raw)}, label))
		for raw: Variant in block.get("anyAirbase", []):
			demands.append(_demand(game, use_side, use_date, {"raw": str(raw), "kind": "aircraft"},
				"Any Airbase"))
		for raw: Variant in block.get("anyWestEdge", []):
			demands.append(_demand(game, use_side, use_date, {"raw": str(raw)}, "Any west edge hexes"))
		# deadPile 的到达卡条目同时是强制移除；保留一条需求便于界面逐条对照，但不可投放。
		for raw: Variant in block.get("deadPile", []):
			demands.append(_demand(game, use_side, use_date, {"raw": str(raw)}, "Dead Pile"))
	var ledger: Dictionary = game.state.get("arrivalPlaced", {}).get(use_side + "|" + use_date, {})
	for index in demands.size():
		var demand: Dictionary = demands[index]
		demand["index"] = index
		var entry: Dictionary = ledger.get(index, {})
		demand["placed"] = not entry.is_empty()
		demand["placedSlots"] = entry.get("slots", [])
		demand["placedUnits"] = entry.get("units", [])
		_fill_resolution(game, use_side, demand)
	for row in removals:
		var removal_ledger: Dictionary = game.state.get("arrivalRemovals", {})
		row["done"] = removal_ledger.get(use_side + "|" + use_date + "|" + str(row.kind) + "|" + str(row.raw), false)
	return {"side": use_side, "date": use_date, "demands": demands, "removals": removals, "notes": notes}


static func _demand(game: RefCounted, side: String, date: String, item: Dictionary, label: String) -> Dictionary:
	var raw := str(item.get("raw", ""))
	var structured := str(item.get("kind", ""))
	var kind := _kind_of(raw, structured, label)
	var placement := _parse_placement(label)
	if placement.kind == "" and item.has("locationKind"):
		var loc := str(item.get("location", ""))
		placement = _parse_placement(loc)
	var count := int(item.get("count", 1))
	if count < 1:
		count = 1
	var copies := 1
	var named_copies: Array = []
	var named_raw := _regex(raw, "^\\s*(\\d+)\\s*x\\s+")
	if named_raw != "" and not raw.contains(","):
		copies = clampi(int(named_raw), 1, 8)
	# 13.6 点名复制：`2x Corps HQ (9, 12)` 两枚分别匹配 9th / 12th Corps HQ
	var named_re := RegEx.new()
	named_re.compile("^\\s*\\d+\\s*x\\s+(.+?)\\s*\\(([^;)]+)\\)\\s*$")
	var nm := named_re.search(raw)
	if nm != null and structured != "formation":
		var base := nm.get_string(1).strip_edges()
		var pieces := nm.get_string(2).split(",")
		var all_numbers := pieces.size() > 0
		for piece: String in pieces:
			if not piece.strip_edges().is_valid_int():
				all_numbers = false
		if all_numbers and pieces.size() >= 2:
			for piece: String in pieces:
				var number := int(piece.strip_edges())
				named_copies.append("%d%s %s" % [number, _ordinal_suffix(number), base])
			copies = named_copies.size()
	var components: Array = []
	if structured == "formation":
		components = _component_names(raw)
	var slow_army := ""
	if kind == "unit" and str(item.get("parentType", "")).to_lower().contains("div"):
		# 集团军归属由分组标签之外的 HQ 条目给出（专规 2.4）
		slow_army = ""
	return {"raw": raw, "kind": kind, "name": str(item.get("name", raw)), "rawStructuredKind": structured,
		"count": count, "copies": copies, "namedCopies": named_copies, "components": components, "stepsLost": maxi(0, int(item.get("stepsLost", 0))),
		"loadedWithSp": kind == "transportPoint" or raw.to_lower().contains("loaded with sp"),
		"placement": placement, "label": label, "side": side, "date": date, "slowMobilizationArmy": slow_army}


static func _kind_of(raw: String, structured: String, label: String) -> String:
	if raw.contains("Reserve Markers"):
		return "marker"
	if raw.contains("Truck Point") or raw.contains("Wagon Point") or raw.contains("Mule Point"):
		return "transportPoint"
	if structured in ["hq", "formation", "airbase", "aircraft"]:
		return "unit" if structured == "formation" else structured
	if placement_is_air(label):
		return "aircraft"
	if structured == "unit":
		return "unit"
	if raw.begins_with("SP ") or raw.contains(" SP") and not raw.contains("-"):
		return "sp"
	return "unclassified"


static func placement_is_air(label: String) -> bool:
	return label.to_lower().strip_edges() == "any airbase"


static func _parse_placement(label: String) -> Dictionary:
	var text := label.strip_edges()
	var lower := text.to_lower()
	if lower == "any airbase":
		return {"kind": "anyAirbase", "label": text}
	if lower.begins_with("any west edge"):
		return {"kind": "anyWestEdge", "label": text}
	if lower == "dead pile":
		return {"kind": "deadPile", "label": text}
	var north := _regex(text, "north\\s+edge.*east\\s+of\\s+(\\d{1,2})")
	if not north.is_empty():
		return {"kind": "northEdgeEastOf", "col": int(north), "label": text}
	var geo := _regex(text, "w/i\\s+(\\d{1,2})\\s+of\\s+(\\d{1,2})\\.(\\d{1,2})")
	if not geo.is_empty():
		return {"kind": "geographic", "radius": int(geo), "anchor": text.split("of ")[1].strip_edges(), "label": text}
	var letters: Array = []
	var stripped := lower.replace("entry ", "")
	for token in ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l"]:
		if _word_in(stripped, token):
			letters.append(token.to_upper())
	if not letters.is_empty() and not lower.contains("west edge"):
		return {"kind": "entryHex", "letters": letters, "label": text}
	return {"kind": "", "label": text}


static func _regex(text: String, pattern: String, group := 1) -> String:
	var re := RegEx.new()
	re.compile(pattern)
	var m := re.search(text)
	if m == null:
		return ""
	return m.get_string(group)


static func _word_in(text: String, word: String) -> bool:
	var re := RegEx.new()
	re.compile("(^|[^a-z])" + word + "([^a-z]|$)")
	return re.search(text) != null


static func _ordinal_suffix(number: int) -> String:
	var tail := number % 100
	if tail >= 11 and tail <= 13:
		return "th"
	match number % 10:
		1: return "st"
		2: return "nd"
		3: return "rd"
		_: return "th"


static func _component_names(raw: String) -> Array:
	var start := raw.find("(")
	var end := raw.find(")", start)
	if start < 0 or end < 0:
		return []
	var body := raw.substr(start + 1, end - start - 1)
	if not body.contains(","):
		return []
	var out: Array = []
	for part: String in body.split(","):
		var piece := part.split(";")[0].strip_edges()
		if piece != "":
			out.append(piece)
	return out


# ── 落点（13.6 / 13.6b / 专规 2.1/2.1a）──

static func candidates(game: RefCounted, side: String, demand: Dictionary) -> Array:
	var placement: Dictionary = demand.get("placement", {})
	var kind := str(placement.get("kind", ""))
	var date := str(game.board.date)
	var result: Array = []
	match kind:
		"entryHex":
			for letter: String in placement.get("letters", []):
				if entry_closed(game, letter, date):
					continue
				for hex: String in entry_hexes(game, letter):
					if not is_blocked(game, side, hex):
						result.append(hex)
		"geographic":
			var anchor := MapData.normalize_hex(str(placement.get("anchor", "")))
			for hex: String in game.board.cells:
				if game.board.distance(hex, anchor) <= int(placement.get("radius", 0)) \
						and not is_blocked(game, side, hex):
					result.append(hex)
		"anyAirbase":
			for base: Dictionary in game.state.airBases:
				if base.get("side") == side and str(base.get("hex", "")) != "" \
						and not is_blocked(game, side, str(base.get("hex", ""))):
					result.append(str(base.get("hex")))
		"anyWestEdge":
			for hex: String in west_edge_hexes(game):
				if not is_blocked(game, side, hex):
					result.append(hex)
		"northEdgeEastOf":
			for hex: String in edge_sources(game, side, date):
				if is_north_edge(game, hex) and col_of(game, hex) >= int(placement.get("col", 0)):
					result.append(hex)
	if not result.is_empty():
		return _unique(result)
	# 13.6b：入口全被敌挡 ⇒ 最近未阻挡边缘格
	if kind == "entryHex":
		for letter: String in placement.get("letters", []):
			if entry_closed(game, letter, date):
				continue
			for hex: String in entry_hexes(game, letter):
				var fallback := nearest_open_edge(game, side, hex, date)
				if fallback != "":
					result.append(fallback)
	return _unique(result)


static func _unique(values: Array) -> Array:
	var seen := {}
	var out: Array = []
	for value: Variant in values:
		if not seen.has(value):
			seen[value] = true
			out.append(value)
	return out


static func entry_hexes(game: RefCounted, letter: String) -> Array:
	var table: Dictionary = game.catalog.documents.mapConfig.get("entryHexes", {})
	var out: Array = []
	for row: Dictionary in table.get(letter, []):
		out.append("%02d.%02d" % [int(row.col), int(row.row)])
	return out


static func west_edge_hexes(game: RefCounted) -> Array:
	# 专规 "Any west edge hexes"＝轴方字母入场段 K–F（与 Web ENTRY_EDGE.axis 同源）
	var out: Array = []
	for letter in ["K", "J", "I", "H", "G", "F"]:
		out.append_array(entry_hexes(game, letter))
	return _unique(out)


static func entry_closed(game: RefCounted, letter: String, date: String) -> bool:
	var constants: Dictionary = game.catalog.documents.rulesConstants.get("smolensk", {})
	var shutdown: Dictionary = constants.get("supplyShutdown", {})
	var limit := ""
	if letter == "L":
		limit = str(shutdown.get("entryL", ""))
	elif letter == "E":
		limit = str(shutdown.get("southSources", ""))
	return limit != "" and date >= limit


static func is_blocked(game: RefCounted, side: String, hex: String) -> bool:
	for unit: Dictionary in game.state.units.values():
		if unit.side != side and str(unit.get("hex", "")) == hex and int(unit.get("steps", 1)) > 0:
			return true
	return false


static func is_north_edge(game: RefCounted, hex: String) -> bool:
	var parts := hex.split(".")
	var col := int(parts[0])
	var row := int(parts[1])
	var north_row := row + (1 if col % 2 == 0 else 0)
	return not game.board.cells.has("%02d.%02d" % [col, north_row])


static func col_of(game: RefCounted, hex: String) -> int:
	return int(game.board.cells.get(hex, {}).get("col", 0))


static func edge_sources(game: RefCounted, side: String, date: String) -> Array:
	var out: Array = []
	var raw: Array = game.scenario.scenario.get("supplySources", {}).get(side + "Live", [])
	for entry: Variant in raw:
		var hex := MapData.normalize_hex(str(entry))
		if int(game.board.neighbors_of(hex).size()) < 6 and game.board.is_source(hex, side):
			out.append(hex)
	# 关闭规则作用于双方（2.1a）；board.is_source 只按苏方关停，轴方边缘源不关。
	return _unique(out)


static func direct_draw_hq_hexes(game: RefCounted, side: String) -> Array:
	var network: RefCounted = game.board.supply_network(game.state, side)
	var out: Array = []
	for unit: Dictionary in game.state.units.values():
		if unit.get("side") != side or str(unit.get("hex", "")) == "":
			continue
		var definition: Dictionary = game.catalog.groundUnits.get(unit.get("definitionId", ""), {})
		if not definition.has("throwRange") and not ("hq" in definition.get("specialized", [])):
			continue
		# 13.5a / 2.1：战斗面 HQ 可直接抽取；DG 但朝向战斗面的仍按战斗面计。
		if str(unit.get("mode", "combat")) != "combat":
			continue
		if network.trace(unit.hex).is_empty():
			continue
		out.append(unit.hex)
	# 地图外空军盒不是 HQ
	return _unique(out)


static func edge_source_candidates(game: RefCounted, side: String, date: String) -> Array:
	var free: Array = []
	var fallback: Array = []
	for hex: String in edge_sources(game, side, date):
		if is_blocked(game, side, hex):
			var near := nearest_open_edge(game, side, hex, date)
			if near != "":
				fallback.append(near)
		else:
			free.append(hex)
	return _unique(free + fallback)


static func nearest_open_edge(game: RefCounted, side: String, from: String, date: String) -> String:
	var best := ""
	var best_distance := 99999
	var best_col := 99999
	for hex: String in edge_sources(game, side, date):
		if is_blocked(game, side, hex):
			continue
		var distance: int = game.board.distance(from, hex)
		var col := col_of(game, hex)
		if distance < best_distance or (distance == best_distance and col < best_col):
			best_distance = distance
			best_col = col
			best = hex
	return best


static func air_box_available(game: RefCounted, side: String, demand: Dictionary) -> bool:
	if str(demand.get("placement", {}).get("kind", "")) != "anyAirbase":
		return false
	if str(demand.get("kind", "")) != "aircraft":
		return false
	# 盒按空军基地计（专规 1.4a）：原生以 hex="" 的飞机为盒内飞机。
	return true


static func _fill_resolution(game: RefCounted, side: String, demand: Dictionary) -> void:
	var placement: Dictionary = demand.get("placement", {})
	var kind := str(placement.get("kind", ""))
	var cand := candidates(game, side, demand)
	if kind == "entryHex":
		demand["candidates"] = cand
	elif kind in ["geographic", "anyAirbase", "anyWestEdge", "northEdgeEastOf"]:
		demand["candidates"] = cand
	else:
		demand["candidates"] = []
	demand["airBox"] = air_box_available(game, side, demand)
	demand["entryClosed"] = kind == "entryHex" and not placement.get("letters", []).filter(
		func(letter: Variant) -> bool: return not entry_closed(game, str(letter), str(game.board.date))).size() > 0
	# 记录匹配
	var record_id := ""
	var records: Array = []
	if str(demand.kind) in ["unit", "hq", "transportPoint"]:
		if not demand.get("namedCopies", []).is_empty():
			var named_records: Array = []
			var named_ok := true
			for copy_name: String in demand.namedCopies:
				var hit := match_record(game, side, copy_name)
				if hit.is_empty():
					named_ok = false
					break
				named_records.append(hit)
			if named_ok:
				demand["namedRecords"] = named_records
				record_id = "__named__"
				demand["record"] = {}
		elif not demand.components.is_empty():
			var resolved := resolve_formation(game, side, demand, str(game.board.date))
			records = resolved.records
			record_id = "" if records.is_empty() else "__formation__"
			demand["formationResult"] = resolved
			if not records.is_empty():
				demand["record"] = records[0]
		if record_id == "":
			var matched := match_record(game, side, str(demand.name if demand.name != "" else demand.raw))
			record_id = str(matched.get("id", ""))
		elif record_id == "__named__" and not demand.get("namedRecords", []).is_empty():
			demand["record"] = demand.namedRecords[0]
	elif str(demand.kind) == "aircraft":
		record_id = match_aircraft(game, side, str(demand.raw))
	demand["recordId"] = record_id
	if record_id != "__named__" and record_id != "__formation__":
		demand["record"] = game.catalog.groundUnits.get(record_id, {})


# ── 记录匹配（13.6 / 同 Web matchArrivalRecord）──

static func tokens(name: String) -> Array:
	var text := name.strip_edges().to_lower()
	var re := RegEx.new()
	re.compile("^(ge|ru|so|fi|it|hu|ro|ax|su)\\s+")
	text = re.sub(text, "")
	re.compile("\\([^)]*\\)")
	text = re.sub(text, " ", true)
	text = text.replace(".", " ").replace("/", " ")
	text = text.replace(",", " ").replace("'", "").replace("’", "")
	var out: Array = []
	for raw: String in text.split(" ", false):
		var token := raw.strip_edges()
		if token == "" or token in NOISE:
			continue
		if token.contains("-") and _digits_hyphen(token):
			continue
		var ordinal := RegEx.new()
		ordinal.compile("^(\\d+)(st|nd|rd|th)$")
		var om := ordinal.search(token)
		if om != null:
			token = om.get_string(1)
		if ALIASES.has(token):
			token = ALIASES[token]
		out.append(token)
	var has_militia := out.has("militia")
	for i in out.size():
		if has_militia:
			var mm := RegEx.new()
			mm.compile("^(\\d+)m$")
			var found := mm.search(str(out[i]))
			if found != null:
				out[i] = found.get_string(1)
	var unique: Array = []
	for token: Variant in out:
		if not unique.has(token):
			unique.append(token)
	unique.sort()
	return unique


static func _digits_hyphen(token: String) -> bool:
	for ch in token:
		if not (ch == "-" or (ch >= "0" and ch <= "9")):
			return false
	return true


static func token_key(name: String) -> String:
	return " ".join(tokens(name))


static func match_record(game: RefCounted, side: String, target: String) -> Dictionary:
	if target == "":
		return {}
	var wanted := tokens(target)
	if not wanted.any(func(token: Variant) -> bool: return str(token).contains("-") or _has_letter(str(token))):
		return {}
	var want_key := " ".join(wanted)
	var exact: Array = []
	var same_key: Array = []
	var subset: Array = []
	var units: Dictionary = game.catalog.groundUnits
	for id: String in units:
		var definition: Dictionary = units[id]
		if str(definition.get("side", "")) != side and str(definition.get("side", "")) != "both":
			continue
		if str(definition.get("branch", "")) in ["replacement", "breakdown", "supply", "airbase", "hedgehog", "extender"]:
			continue
		var candidate_name := str(definition.get("vassalName", ""))
		var other := tokens(candidate_name)
		if other.is_empty():
			continue
		var other_key := " ".join(other)
		if candidate_name == target or candidate_name == ("Ge " + target) or candidate_name == ("Ru " + target):
			exact.append(definition)
		if other_key == want_key:
			same_key.append(definition)
		if wanted.size() >= 2 and other.size() >= 2:
			var shared := 0
			var wanted_inside := true
			var other_inside := true
			for token: Variant in wanted:
				if other.has(token):
					shared += 1
				else:
					other_inside = false
			for token: Variant in other:
				if not wanted.has(token):
					wanted_inside = false
			if shared >= 2 and (wanted_inside or other_inside):
				subset.append({"definition": definition, "size": other.size()})
	if exact.size() == 1:
		return exact[0]
	if same_key.size() == 1:
		return same_key[0]
	if same_key.size() > 1 or exact.size() > 1:
		return {}
	# 子集档：只接受唯一命中
	var best := {}
	var best_size := 99
	for row: Dictionary in subset:
		if int(row.size) < best_size:
			best = row.definition
			best_size = int(row.size)
			subset = subset.filter(func(x: Dictionary) -> bool: return int(x.size) == best_size)
	if subset.size() == 1:
		return best
	return {}


static func _has_letter(text: String) -> bool:
	for ch in text:
		if ch >= "a" and ch <= "z":
			return true
	return false


static func match_aircraft(game: RefCounted, side: String, raw: String) -> String:
	var text := raw.strip_edges().to_lower()
	var re := RegEx.new()
	re.compile("^\\d+\\s*x\\s+")
	text = re.sub(text, "").strip_edges()
	re.compile("^(ge|ru|so)\\s+")
	text = re.sub(text, "").strip_edges()
	var compact := _compact(text)
	for id: String in game.catalog.aircraft:
		var aircraft: Dictionary = game.catalog.aircraft[id]
		if str(aircraft.get("side", side)) != side and str(aircraft.get("side", "")) != "both":
			continue
		var name := str(aircraft.get("name", "")).to_lower()
		name = re.sub(name, "").strip_edges()
		var own := _compact(name)
		if own == compact or own.ends_with(compact) or compact.ends_with(own):
			return id
	return ""


static func _compact(text: String) -> String:
	var out := ""
	for ch in text.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out


static func resolve_formation(game: RefCounted, side: String, demand: Dictionary, date: String) -> Dictionary:
	var wanted: Array = demand.components.duplicate()
	if wanted.is_empty():
		return {"components": [], "records": [], "missing": []}
	var base := str(demand.raw).split("(")[0].strip_edges()
	if base.to_lower().ends_with(" div"):
		base = base.substr(0, base.length() - 4).strip_edges()
	var prefix := ("Ge " if side == "axis" else "Ru ") + base.replace(" ", ".") + " "
	var pool: Array = []
	for id: String in game.catalog.groundUnits:
		var definition: Dictionary = game.catalog.groundUnits[id]
		if str(definition.get("vassalName", "")).begins_with(prefix) and definition.get("side", side) == side:
			pool.append(definition)
	if pool.is_empty():
		return {"components": wanted, "records": [], "missing": wanted}
	var records: Array = []
	var missing: Array = []
	for component: String in wanted:
		var target := _formation_part(component)
		var hits: Array = []
		for definition: Dictionary in pool:
			var own := _formation_part(str(definition.get("vassalName", "")).substr(prefix.length()))
			if target.number != "" and own.number != target.number:
				continue
			if target.number == "" and own.number != "":
				continue
			if target.kind != "" and own.kind != target.kind:
				continue
			hits.append(definition)
		if hits.size() == 1:
			records.append(hits[0])
		else:
			missing.append(component)
	return {"components": wanted, "records": records, "missing": missing}


static func _formation_part(text: String) -> Dictionary:
	var cleaned := text.strip_edges().replace("'", "").replace("’", "")
	var number_re := RegEx.new()
	number_re.compile("^([A-Za-z]{0,2}-?\\d+[A-Za-z]?)")
	var nm := number_re.search(cleaned)
	var number := "" if nm == null else nm.get_string(1).to_lower()
	var lower := cleaned.to_lower()
	var kind := ""
	if lower.contains("krd") or lower.contains("mc"): kind = "recon"
	elif lower.contains("aufk") or lower.contains("rec"): kind = "recon"
	elif lower.contains("truck"): kind = "truck"
	elif lower.contains("arty"): kind = "arty"
	elif lower.contains("pz"): kind = "pz"
	elif lower.contains("cav"): kind = "cav"
	elif lower.contains("inf") or lower.contains("mot"): kind = "inf"
	elif lower.contains("bike") or lower.contains("bc"): kind = "bike"
	return {"number": number, "kind": kind}


# ── 投放（13.6 / 13.6b / 13.6c / 2.4）──

static func place(game: RefCounted, index: int, hex: String, record_id := "", in_air_box := false) -> Dictionary:
	if game.state.phase != "reinforcement":
		return Result.failure("13.6", "只在增援阶段投放到达表（13.6）")
	if not game.state.pending.is_empty() or game.state.outcome != "":
		return Result.failure("13.6", "先完成当前结算")
	var side: String = game.actor()
	var plan_data := plan(game, side)
	var demands: Array = plan_data.demands
	if index < 0 or index >= demands.size():
		return Result.failure("13.6", "到达条目不存在")
	var demand: Dictionary = demands[index]
	if demand.placed:
		return Result.failure("13.6", "该到达条目已投放")
	if str(demand.kind) in ["marker", "unclassified", "sp", "airbase"]:
		return Result.failure("13.6", "该条目不是可投放算子")
	if not plan_data.removals.all(func(row: Dictionary) -> bool: return row.done):
		return Result.failure("1.6a", "先执行本日强制移除（1.6a）")
	if str(demand.kind) == "aircraft" and in_air_box:
		return _place_aircraft(game, side, demand, index, "", record_id, true)
	if not game.board.area.has(hex):
		return Result.failure("13.6", "落点不在图上")
	if is_blocked(game, side, hex):
		return Result.failure("13.6b", "增援不得与敌方单位同格（13.6b / 4.8c）")
	var allowed: Array = demand.candidates
	if not allowed.has(hex):
		return Result.failure("13.6", "该格不在到达条目的合法落点内（13.6）")
	if str(demand.kind) == "aircraft":
		return _place_aircraft(game, side, demand, index, hex, record_id, false)
	return _place_ground(game, side, demand, index, hex, record_id)


static func _place_aircraft(game: RefCounted, side: String, demand: Dictionary, index: int, hex: String,
		record_id: String, in_box: bool) -> Dictionary:
	var aircraft_id := record_id if record_id != "" else str(demand.get("recordId", ""))
	if aircraft_id == "":
		return Result.failure("13.6", "无法匹配飞机型号；请指定库中型号（13.6）")
	var definition: Dictionary = game.catalog.aircraft.get(aircraft_id, {})
	if definition.is_empty():
		return Result.failure("13.6", "飞机型号不存在")
	if not in_box:
		var limit := 4
		var active := 0
		for base: Dictionary in game.state.airBases:
			if base.get("side") == side and str(base.get("hex", "")) == hex:
				limit = 4 + int(base.get("level", 1))
		for unit: Dictionary in game.state.units.values():
			if unit.get("kind") == "aircraft" and unit.get("side") == side and unit.get("hex") == hex \
					and unit.get("active", false):
				active += 1
		if active + int(demand.copies) > limit:
			return Result.failure("14.2a", "基地激活飞机堆叠超过上限（14.2a）")
	var created: Array = []
	for n in int(demand.copies):
		var id := "arr-air-%d" % (game.state.units.size() + 1)
		var unit := {"id": id, "definitionId": aircraft_id, "name": str(definition.get("name", aircraft_id)),
			"kind": "aircraft", "side": side, "hex": hex, "box": "air" if in_box else "", "active": true,
			"steps": int(definition.get("steps", 1)), "mode": "combat"}
		game.state.units[id] = unit
		created.append(id)
	var ledger: Dictionary = game.state.get("arrivalPlaced", {})
	var key := side + "|" + str(game.board.date)
	if not ledger.has(key):
		ledger[key] = {}
	ledger[key][index] = {"slots": ["air"], "units": created}
	game.state["arrivalPlaced"] = ledger
	game._log("增援：%s 到达 %s（13.6：激活状态）" % [str(demand.raw), hex if hex != "" else "地图外空军盒"])
	return Result.success({"kind": "aircraft", "hex": hex, "units": created})


static func _place_ground(game: RefCounted, side: String, demand: Dictionary, index: int, hex: String,
		record_id: String) -> Dictionary:
	var created: Array = []
	var placed_slot := ""
	if not demand.get("namedCopies", []).is_empty():
		if record_id != "" and record_id != "__named__":
			return Result.failure("13.6", "点名到达条目须按卡面逐枚投放，不能替换为另一型号（13.6）")
		var named_records: Array = demand.get("namedRecords", [])
		if named_records.is_empty():
			return Result.failure("13.6", "点名到达条目有型号在库中匹配不到唯一算子；请补齐（13.6）")
		for definition: Dictionary in named_records:
			var unit := _build_unit(game, side, definition, hex, demand)
			game.state.units[unit.id] = unit
			created.append(unit.id)
		placed_slot = "named"
	elif not demand.components.is_empty():
		var resolved := resolve_formation(game, side, demand, str(game.board.date))
		if not resolved.missing.is_empty() or resolved.records.is_empty():
			if record_id == "":
				return Result.failure("13.6", "编成条目在库中匹配不到唯一算子（缺 %s）；请手工指定（13.6）" %
					"、".join(resolved.missing))
		if not resolved.missing.is_empty():
			return Result.failure("13.6", "编成条目尚有部件匹配不到唯一算子（13.6）")
		for definition: Dictionary in resolved.records:
			var unit := _build_unit(game, side, definition, hex, demand)
			game.state.units[unit.id] = unit
			created.append(unit.id)
		placed_slot = "formation"
	else:
		var definition: Dictionary = {}
		if record_id != "":
			definition = _selectable_record(game, side, record_id)
			if definition.is_empty():
				return Result.failure("13.6", "所选库中型号不可用")
		else:
			definition = demand.get("record", {})
		if definition.is_empty():
			return Result.failure("13.6", "单位库匹配不到唯一算子；请选择库中型号（13.6）")
		var copies := int(demand.copies)
		for n in copies:
			var unit := _build_unit(game, side, definition, hex, demand)
			game.state.units[unit.id] = unit
			created.append(unit.id)
		if copies > 1:
			placed_slot = "copies"
		else:
			placed_slot = "single"
	if demand.loadedWithSp:
		# 13.6c：运输点满载 SP。运输点算子的 transportPoints / cargo 记录；其他单位按运力点数记在 cargo。
		for uid: String in created:
			var unit: Dictionary = game.state.units[uid]
			var points := int(unit.get("transportPoints", 0))
			if points <= 0:
				points = int(game.catalog.groundUnits.get(unit.definitionId, {}).get("noncombatDetails", {}).get("transport", 0))
			if points > 0:
				unit["cargo"] = points * 4
				unit["loadedSpT"] = points * 4
	if int(demand.get("stepsLost", 0)) > 0:
		for uid: String in created:
			var unit: Dictionary = game.state.units[uid]
			unit["steps"] = maxi(0, int(unit.steps) - int(demand.stepsLost))
			unit["stepsLost"] = int(unit.get("stepsLost", 0)) + int(demand.stepsLost)
			if int(unit.steps) <= 0:
				game.state.units.erase(uid)
				game.state.deadPile.append(unit.duplicate(true))
				created.erase(uid)
	if str(demand.get("slowMobilizationArmy", "")) != "":
		for uid: String in created:
			game.state.units[uid]["locked"] = true
			game.state.units[uid]["slowMobilizationArmy"] = demand.slowMobilizationArmy
	var ledger: Dictionary = game.state.get("arrivalPlaced", {})
	var key := side + "|" + str(game.board.date)
	if not ledger.has(key):
		ledger[key] = {}
		ledger[key + "|raw"] = {}
	var slots: Array = ledger[key].get(index, {}).get("slots", [])
	if placed_slot != "":
		slots.append(placed_slot)
	ledger[key][index] = {"slots": slots, "units": ledger[key].get(index, {}).get("units", []) + created}
	game.state["arrivalPlaced"] = ledger
	game._log("增援：%s 到达 %s" % [str(demand.raw), hex])
	return Result.success({"kind": str(demand.kind), "hex": hex, "units": created})


static func _selectable_record(game: RefCounted, side: String, record_id: String) -> Dictionary:
	var definition: Dictionary = game.catalog.groundUnits.get(record_id, {})
	if definition.is_empty():
		return {}
	if str(definition.get("side", "")) != side and str(definition.get("side", "")) != "both":
		return {}
	if str(definition.get("branch", "")) in ["replacement", "breakdown", "supply", "airbase", "hedgehog"]:
		return {}
	return definition


static func _build_unit(game: RefCounted, side: String, definition: Dictionary, hex: String,
		demand: Dictionary) -> Dictionary:
	var id := "arr-%d" % (game.state.units.size() + 1)
	var combat: bool = definition.get("isCombat", false)
	var branch := str(definition.get("branch", ""))
	var face := "move" if branch in ["transport", "replacement"] or not definition.get("factors", {}).has("combat") else "combat"
	var raw: Dictionary = definition.get("factors", {}).get(face, {})
	var steps := int(definition.get("steps", {}).get("total", 1))
	var unit := {"id": id, "definitionId": str(definition.id), "name": str(definition.get("vassalName", id)),
		"side": side, "hex": hex, "kind": "ground" if combat else "transport", "combat": combat,
		"attackCapable": definition.get("attackCapable", false),
		"bracketed": definition.get("attackValueBracketed", false), "mode": face, "moveMode": face == "move",
		"reserve": false, "fueled": not combat, "formation": str(definition.get("formation", "")),
		"ability": definition.get("specialized", []), "abilities": definition.get("specialAbilities", []),
		"printedRe": float(definition.get("reSize", 0)), "printedSteps": steps, "steps": steps, "stepsLost": 0,
		"allowance": float(raw.get("ma", 0)),
		"mobility": definition.get("mobilityByFace", {}).get(face, "leg"),
		"transportPoints": int(definition.get("noncombatDetails", {}).get("transport", 0)), "cargo": 0}
	if definition.has("throwRange"):
		unit["throwRange"] = definition.throwRange
	if side == "axis" and demand.get("loadedWithSp", false) and combat:
		unit["fueled"] = false
	return unit


static func library_records(game: RefCounted, side: String, filter := "") -> Array:
	var out: Array = []
	var needle := filter.to_lower()
	for id: String in game.catalog.groundUnits:
		var definition: Dictionary = _selectable_record(game, side, id)
		if definition.is_empty() or str(definition.get("side", "")) == "neutral":
			continue
		if needle != "" and not str(definition.get("vassalName", id)).to_lower().contains(needle):
			continue
		out.append(definition)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.vassalName) < str(b.vassalName))
	return out


static func aircraft_records(game: RefCounted, side: String) -> Array:
	var out: Array = []
	for id: String in game.catalog.aircraft:
		var definition: Dictionary = game.catalog.aircraft[id]
		if str(definition.get("side", side)) == side or str(definition.get("side", "")) == "both":
			out.append(definition)
	return out


# ── 专规 1.6a 强制移除（到达卡 remove / deadPile）──

static func apply_removal(game: RefCounted, index: int) -> Dictionary:
	if game.state.phase != "reinforcement":
		return Result.failure("1.6a", "只在增援阶段执行到达卡移除")
	var plan_data := plan(game)
	var removals: Array = plan_data.removals
	if index < 0 or index >= removals.size():
		return Result.failure("1.6a", "强制移除条目不存在")
	if removals[index].done:
		return Result.failure("1.6a", "该强制移除已执行")
	var raw := str(removals[index].raw)
	var side: String = plan_data.side
	var removed: Array = []
	if str(removals[index].kind) == "deadPile":
		# 该算子必须已在盘面 / 盒内；移入死亡堆
		for id: String in game.state.units.keys():
			var unit: Dictionary = game.state.units[id]
			if unit.side == side and _matches_removal(game, side, unit, raw):
				game.state.deadPile.append(unit.duplicate(true))
				game.state.units.erase(id)
				removed.append(id)
				if removed.size() >= _removal_count(raw):
					break
	else:
		for id: String in game.state.units.keys():
			var unit: Dictionary = game.state.units[id]
			if unit.side == side and _matches_removal(game, side, unit, raw):
				game.state.units.erase(id)
				removed.append(id)
				if removed.size() >= _removal_count(raw):
					break
		var dead_after: Array = []
		for entry: Dictionary in game.state.deadPile:
			if str(entry.get("side", side)) == side and _matches_removal(game, side, entry, raw) \
					and removed.size() < _removal_count(raw):
				removed.append(str(entry.get("unitId", entry.get("name", ""))))
			else:
				dead_after.append(entry)
		game.state.deadPile = dead_after
	if removed.is_empty():
		return Result.failure("1.6a", "盘面与死亡堆中找不到该到达卡移除目标：%s" % raw)
	var ledger: Dictionary = game.state.get("arrivalRemovals", {})
	ledger[side + "|" + str(game.board.date) + "|" + str(removals[index].kind) + "|" + raw] = true
	game.state["arrivalRemovals"] = ledger
	game._log("到达卡移除（1.6a）：%s（%d 枚）" % [raw, removed.size()])
	return Result.success({"raw": raw, "removed": removed})


static func _removal_count(raw: String) -> int:
	var re := RegEx.new()
	re.compile("^\\s*(\\d+)\\s*x\\s+")
	var m := re.search(raw)
	return int(m.get_string(1)) if m != null else 1


static func _matches_removal(game: RefCounted, side: String, unit: Dictionary, raw: String) -> bool:
	var unit_name := str(unit.get("name", "")).to_lower()
	if unit_name == "":
		return false
	var body := raw.strip_edges()
	var re := RegEx.new()
	re.compile("^\\s*\\d+\\s*x\\s+")
	body = re.sub(body, "")
	var base := body.split("(")[0].strip_edges()
	# 编成整体移除：`7x Pz Div (3, 4, 12, ...; all units)` / `14 Mtr Div (54 Krd, 53 Inf)`
	if base.to_lower().ends_with(" div") and body.contains("("):
		var key := base.substr(0, base.length() - 4).strip_edges().replace(" ", ".")
		var prefix := ("Ge " if side == "axis" else "Ru ") + key + " "
		if unit_name.begins_with(prefix.to_lower()):
			return true
	# 飞机：型号名
	for aircraft_id: String in game.catalog.aircraft:
		if unit.get("definitionId") == aircraft_id:
			var air_name := str(game.catalog.aircraft[aircraft_id].get("name", "")).to_lower()
			if air_name == base.to_lower() or air_name.ends_with(" " + base.to_lower()):
				return true
	# 通用：卡面名 / 点名番号匹配
	var record := match_record(game, side, base)
	if not record.is_empty() and str(unit.get("definitionId", "")) == str(record.id):
		return true
	var paren := body.find("(")
	if paren >= 0:
		for part: String in body.substr(paren + 1).split(")"):
			for piece: String in part.split(","):
				var token := piece.strip_edges().to_lower()
				if token == "" or token.contains("step") or token.contains("all") or token.contains("unit"):
					continue
				if unit_name.contains(" " + token + " ") or unit_name.contains(" " + token) or token in tokens(unit_name):
					return true
	return false