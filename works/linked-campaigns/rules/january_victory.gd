extends RefCounted

## L3（第三冬—克里米亚 1 月联动层）：06 的第三冬 5.0a / 5.0b VP 来源台账。
## 14 条来源清单取自 06 合并剧本 objectives.vpSources；日期、河段、边缘格、终局城市与预记城市
## 由第三冬 5.0a 计分配置（game.ttwScoring）注入。本模块只做联动层记账，不跨作品 preload。

const Map := preload("res://works/linked-campaigns/data/board.gd")

const RIVER_CLASSES := ["major", "dnieper"]


static func initial(objectives: Dictionary, scoring: Dictionary) -> Dictionary:
	var vp: Dictionary = objectives.get("vp", {}) if objectives.get("vp") is Dictionary else {}
	var start_vp := int(vp.get("start", 0))
	var sources: Array = (objectives.get("vpSources", []) as Array).duplicate(true) if objectives.get("vpSources") is Array else []
	var entries: Array = []
	if start_vp != 0:
		var reference := ""
		var end_rule: Dictionary = scoring.get("endCities", {}) if scoring.get("endCities") is Dictionary else {}
		var precredited: Array = end_rule.get("precredited", []) if end_rule.get("precredited") is Array else []
		if not precredited.is_empty():
			reference = str(precredited[0])
		entries.append({"source": "start_tally", "key": "start_tally", "bucket": "thirdWinter",
			"points": start_vp, "reference": reference, "turn": 1})
	return {"start": start_vp, "score": start_vp, "sevastopolVP": 0, "sevastopolHexes": 0,
		"entries": entries, "sources": sources, "endSettled": false}


static func has_source(game: Dictionary, source_type: String) -> bool:
	return not _source_row(game, source_type).is_empty()


## 台账读的 objectives：合并层把第三冬 5.0a 摊平成 `ttwObjectives`，06 直接用 `objectives`。
static func objectives_of(game: Dictionary) -> Dictionary:
	var flat: Variant = game.get("ttwObjectives", null)
	if flat is Dictionary:
		return flat
	return game.get("objectives", {}) if game.get("objectives") is Dictionary else {}


static func _source_row(game: Dictionary, source_type: String) -> Dictionary:
	var objectives := objectives_of(game)
	var sources: Variant = objectives.get("vpSources", [])
	if not sources is Array:
		return {}
	for raw: Variant in sources:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == source_type:
			return raw
	return {}


## 按来源类型记一笔；单次来源以 once_key 去重，per=each 来源可重复记分。
static func credit(game: Dictionary, source_type: String, reference := "", once_key := "") -> Dictionary:
	if bool(game.get("over", false)):
		return {"credited": false, "points": 0, "reason": "over"}
	var row := _source_row(game, source_type)
	if row.is_empty():
		return {"credited": false, "points": 0, "reason": "source"}
	var points := int(row.get("points", 0))
	var repeatable := str(row.get("per", "")) == "each"
	if not repeatable and once_key == "":
		once_key = source_type
	return _post(game, source_type, points, reference, once_key, "thirdWinter", repeatable)


static func _post(game: Dictionary, source: String, points: int, reference: String,
		once_key: String, bucket: String, repeatable := false) -> Dictionary:
	var ledger: Dictionary = game.get("vpLedger", {}) if game.get("vpLedger") is Dictionary else {}
	if ledger.is_empty():
		return {"credited": false, "points": 0, "reason": "ledger"}
	var entries: Array = ledger.get("entries", []) if ledger.get("entries") is Array else []
	if not repeatable and once_key != "":
		for raw: Variant in entries:
			if raw is Dictionary and str((raw as Dictionary).get("key", "")) == once_key:
				return {"credited": false, "points": 0, "reason": "once", "entry": raw}
	if points == 0:
		return {"credited": false, "points": 0, "reason": "zero"}
	var entry := {"source": source, "key": once_key, "bucket": bucket, "points": points,
		"reference": reference, "turn": int(game.get("turn", 1))}
	entries.append(entry)
	ledger["entries"] = entries
	if bucket == "thirdWinter":
		ledger["score"] = int(ledger.get("score", 0)) + points
	elif bucket == "sevastopol":
		ledger["sevastopolVP"] = points
	game["vpLedger"] = ledger
	_sync_inputs(game)
	return {"credited": true, "points": points, "entry": entry}


static func _sync_inputs(game: Dictionary) -> void:
	var inputs: Dictionary = game.get("victoryInputs", {}) if game.get("victoryInputs") is Dictionary else {}
	if bool(inputs.get("manual", false)):
		return
	var ledger: Dictionary = game.get("vpLedger", {}) if game.get("vpLedger") is Dictionary else {}
	inputs["thirdWinterVp"] = int(ledger.get("score", 0))
	inputs["sevastopolHexes"] = int(ledger.get("sevastopolHexes", 0))
	game["victoryInputs"] = inputs


## 苏军清整阶段：结算点名格（occupation）、1 Feb 时点条件与地图边缘军级 RE。
static func settle_cleanup(game: Dictionary) -> void:
	if bool(game.get("over", false)):
		return
	var inputs: Dictionary = game.get("victoryInputs", {}) if game.get("victoryInputs") is Dictionary else {}
	if bool(inputs.get("manual", false)):
		return
	var scoring: Dictionary = game.get("ttwScoring", {}) if game.get("ttwScoring") is Dictionary else {}
	if scoring.is_empty():
		return
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	var date := str(game.get("date", ""))
	for raw_row: Variant in scoring.get("occupation", []):
		if not raw_row is Dictionary:
			continue
		var occupation: Dictionary = raw_row
		if str(occupation.get("date", "")) != date:
			continue
		var hexes_v: Variant = occupation.get("hexes", [])
		if not hexes_v is Array or (hexes_v as Array).is_empty():
			continue
		if units_at_print_hexes(board, units, hexes_v, "axis"):
			credit(game, str(occupation.get("source", "occupation_timed")),
				str(occupation.get("reference", "")), str(occupation.get("onceKey", "")))
	var line: Dictionary = scoring.get("dnieprLine", {}) if scoring.get("dnieprLine") is Dictionary else {}
	if not line.is_empty() and str(line.get("date", "")) == date and dniepr_line_held(board, units, line):
		credit(game, str(line.get("source", "dniepr_line_timed")), str(line.get("reference", "")),
			str(line.get("onceKey", "dniepr-line")))
	var nikopol: Dictionary = scoring.get("nikopol", {}) if scoring.get("nikopol") is Dictionary else {}
	if not nikopol.is_empty() and str(nikopol.get("date", "")) == date and nikopol_held(board, units, nikopol):
		credit(game, str(nikopol.get("source", "nikopol_timed")), str(nikopol.get("reference", "")),
			str(nikopol.get("onceKey", "nikopol")))
	var edges: Array = scoring.get("mapEdge", []) if scoring.get("mapEdge") is Array else []
	for raw: Variant in edges:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if corps_re_on_edge(board, units, row) >= float(row.get("minimumRe", 4.0)):
			credit(game, str(row.get("source", "map_edge_corps_a")), str(row.get("reference", "")),
				str(row.get("onceKey", "")))


## 终局：结算五城控制与塞瓦斯托波尔两格；预记城市在起始净分中已计入，失守扣回，守住不重复记。
static func settle_end(game: Dictionary, sevastopol_world: Array) -> void:
	if bool(game.get("over", false)):
		return
	var inputs: Dictionary = game.get("victoryInputs", {}) if game.get("victoryInputs") is Dictionary else {}
	if bool(inputs.get("manual", false)):
		return
	var ledger: Dictionary = game.get("vpLedger", {}) if game.get("vpLedger") is Dictionary else {}
	if bool(ledger.get("endSettled", false)):
		return
	var scoring: Dictionary = game.get("ttwScoring", {}) if game.get("ttwScoring") is Dictionary else {}
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var control: Dictionary = game.get("hexControl", {}) if game.get("hexControl") is Dictionary else {}
	var end_rule: Dictionary = scoring.get("endCities", {}) if scoring.get("endCities") is Dictionary else {}
	var cities: Array = end_rule.get("cities", []) if end_rule.get("cities") is Array else []
	var precredited: Array = end_rule.get("precredited", []) if end_rule.get("precredited") is Array else []
	var source := str(end_rule.get("source", "control_city_end"))
	for raw_city: Variant in cities:
		var city := str(raw_city)
		var hexes := city_world_hexes(board, city)
		if hexes.is_empty():
			continue
		var held := true
		for hex: String in hexes:
			if str(control.get(hex, "")) != "soviet":
				held = false
				break
		if city in precredited:
			if not held:
				_post(game, "control_city_adjustment", -2, city, "city-adjustment-" + city, "thirdWinter")
		elif held:
			credit(game, source, city, "city-" + city)
	if not sevastopol_world.is_empty():
		var count := 0
		for raw_hex: Variant in sevastopol_world:
			if str(control.get(str(raw_hex), "")) == "soviet":
				count += 1
		_record_sevastopol(game, count)
	ledger = game.get("vpLedger", {}) if game.get("vpLedger") is Dictionary else {}
	ledger["endSettled"] = true
	game["vpLedger"] = ledger
	_sync_inputs(game)


static func _record_sevastopol(game: Dictionary, count: int) -> void:
	var ledger: Dictionary = game.get("vpLedger", {}) if game.get("vpLedger") is Dictionary else {}
	var entries: Array = ledger.get("entries", []) if ledger.get("entries") is Array else []
	var kept: Array = []
	for raw: Variant in entries:
		if raw is Dictionary and str((raw as Dictionary).get("key", "")) == "city-Sevastopol":
			continue
		kept.append(raw)
	if count == 2:
		kept.append({"source": "control_city_end", "key": "city-Sevastopol", "bucket": "sevastopol",
			"points": 2, "reference": "Sevastopol", "turn": int(game.get("turn", 1))})
	ledger["entries"] = kept
	ledger["sevastopolHexes"] = count
	ledger["sevastopolVP"] = 2 if count == 2 else 0
	game["vpLedger"] = ledger
	_sync_inputs(game)


static func city_world_hexes(board: Dictionary, city: String) -> Array:
	var out: Array = []
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	for raw_hex: Variant in hexes:
		var row: Variant = hexes[raw_hex]
		if row is Dictionary and str((row as Dictionary).get("city_name", "")) == city:
			out.append(str(raw_hex))
	out.sort()
	return out


## 5.0a 点名格条件（如 1943-10-05 波尔塔瓦）：任一指定方战斗单位在该组印刷格（投影为世界格）上即成立。
static func units_at_print_hexes(board: Dictionary, units: Dictionary, printed_hexes: Array, side: String) -> bool:
	var world := {}
	for raw_hex: Variant in printed_hexes:
		var hex := Map.to_world(board, "third-winter", str(raw_hex))
		if hex != "":
			world[hex] = true
	if world.is_empty():
		return false
	for raw: Variant in units.values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != side or not _is_combat(unit):
			continue
		if world.has(str(unit.get("hex", ""))):
			return true
	return false


static func _is_combat(unit: Dictionary) -> bool:
	return bool(unit.get("combat", false))


static func _row_of(hex: String) -> int:
	var parts := hex.split(".")
	return int(parts[1]) if parts.size() == 2 else -1


static func _river_edges(board: Dictionary) -> Array:
	var edges: Dictionary = board.get("edges", {}) if board.get("edges") is Dictionary else {}
	var out: Array = []
	for raw: Variant in edges.values():
		if not raw is Dictionary:
			continue
		var edge: Dictionary = raw
		if str(edge.get("edge_terrain", "")) != "river":
			continue
		if str(edge.get("river_class", "")) not in RIVER_CLASSES:
			continue
		var a := str(edge.get("hex_a", ""))
		var b := str(edge.get("hex_b", ""))
		if a != "" and b != "":
			out.append([a, b])
	return out


static func _river_adjacency(edges: Array, reach: Dictionary = {}) -> Dictionary:
	var adj := {}
	for raw: Variant in edges:
		var pair: Array = raw
		var a := str(pair[0])
		var b := str(pair[1])
		if not reach.is_empty() and (not reach.has(a) or not reach.has(b)):
			continue
		if not adj.has(a):
			adj[a] = []
		if not adj.has(b):
			adj[b] = []
		(adj[a] as Array).append(b)
		(adj[b] as Array).append(a)
	return adj


static func _walk(adj: Dictionary, start: String) -> Dictionary:
	var seen := {start: true}
	var queue: Array = [start]
	var head := 0
	while head < queue.size():
		var cur := str(queue[head])
		head += 1
		for raw_next: Variant in adj.get(cur, []):
			var next := str(raw_next)
			if seen.has(next):
				continue
			seen[next] = true
			queue.append(next)
	return seen


## 第聂伯河权威范围：从 B8.35 沿 major/dnieper 连通，并纳入所有 dnieper 级段。
static func dnieper_reach(board: Dictionary) -> Dictionary:
	var edges := _river_edges(board)
	var all_adj := _river_adjacency(edges)
	var reach := {}
	var start := Map.to_world(board, "third-winter", "B8.35")
	if start != "" and all_adj.has(start):
		reach = _walk(all_adj, start)
	var board_edges: Dictionary = board.get("edges", {}) if board.get("edges") is Dictionary else {}
	for raw: Variant in board_edges.values():
		if not raw is Dictionary:
			continue
		var edge: Dictionary = raw
		if str(edge.get("edge_terrain", "")) != "river" or str(edge.get("river_class", "")) != "dnieper":
			continue
		var a := str(edge.get("hex_a", ""))
		var b := str(edge.get("hex_b", ""))
		# 伏尔加级段即使与上游不接，也按专规整段归属第聂伯河；由边类 dnieper 识别。
		if a != "" and b != "":
			reach[a] = true
			reach[b] = true
	return reach


## Kiev B04.24 与 Dnepropetrovsk D44.24 间的河段区间：与第三冬 DnieperRiver.span 同口径，
## 在河段格集合内按全相邻格做 BFS（不只沿河边）。
static func dnieper_span(board: Dictionary, from_printed: String, to_printed: String) -> Dictionary:
	var from_hex := Map.to_world(board, "third-winter", from_printed)
	var to_hex := Map.to_world(board, "third-winter", to_printed)
	if from_hex == "" or to_hex == "":
		return {}
	var reach := dnieper_reach(board)
	if not reach.has(from_hex) or not reach.has(to_hex):
		return {}
	var adj := _neighbor_edges_in_reach(board, reach)
	var prev := {from_hex: ""}
	var queue: Array = [from_hex]
	var head := 0
	while head < queue.size():
		var cur := str(queue[head])
		head += 1
		if cur == to_hex:
			break
		for raw_near: Variant in adj.get(cur, []):
			var near := str(raw_near)
			if prev.has(near):
				continue
			prev[near] = cur
			queue.append(near)
	var out := {}
	if not prev.has(to_hex):
		return out
	var node := to_hex
	while true:
		out[node] = true
		var back: Variant = prev.get(node, "")
		if back == null or str(back) == "":
			break
		node = str(back)
	return out


static func _neighbor_edges_in_reach(board: Dictionary, reach: Dictionary) -> Dictionary:
	var neighbors: Dictionary = board.get("neighbors", {}) if board.get("neighbors") is Dictionary else {}
	var adj := {}
	for raw_hex: Variant in reach:
		var cur := str(raw_hex)
		for raw_near: Variant in neighbors.get(cur, []):
			var near := str(raw_near)
			if not reach.has(near):
				continue
			if not adj.has(cur):
				adj[cur] = []
			(adj[cur] as Array).append(near)
	return adj


static func dniepr_line_held(board: Dictionary, units: Dictionary, rule: Dictionary) -> bool:
	var span := dnieper_span(board, str(rule.get("from", "")), str(rule.get("to", "")))
	if span.is_empty():
		return false
	var neighbors: Dictionary = board.get("neighbors", {}) if board.get("neighbors") is Dictionary else {}
	for raw: Variant in units.values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != "axis" or not _is_combat(unit):
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or span.has(hex):
			continue
		for raw_near: Variant in neighbors.get(hex, []):
			if span.has(str(raw_near)):
				return true
	return false


static func distance(board: Dictionary, from_hex: String, to_hex: String, max_steps := 99) -> int:
	if from_hex == to_hex:
		return 0
	var neighbors: Dictionary = board.get("neighbors", {}) if board.get("neighbors") is Dictionary else {}
	var seen := {from_hex: 0}
	var queue: Array = [from_hex]
	var head := 0
	while head < queue.size():
		var cur := str(queue[head])
		head += 1
		var step := int(seen[cur])
		if step >= max_steps:
			continue
		for raw_near: Variant in neighbors.get(cur, []):
			var next := str(raw_near)
			if seen.has(next):
				continue
			seen[next] = step + 1
			if next == to_hex:
				return step + 1
			queue.append(next)
	return -1


static func south_of(board: Dictionary, reach: Dictionary, hex: String) -> bool:
	if reach.has(hex):
		return false
	var neighbors: Dictionary = board.get("neighbors", {}) if board.get("neighbors") is Dictionary else {}
	var own := _row_of(hex)
	if own < 0:
		return false
	var seen := {hex: 0}
	var queue: Array = [hex]
	var head := 0
	var best := 99
	var best_max := -1
	while head < queue.size():
		var cur := str(queue[head])
		head += 1
		var step := int(seen[cur])
		if step >= 6:
			continue
		for raw_near: Variant in neighbors.get(cur, []):
			var next := str(raw_near)
			if seen.has(next):
				continue
			seen[next] = step + 1
			if reach.has(next):
				var other := _row_of(next)
				if step + 1 < best:
					best = step + 1
					best_max = other
				elif step + 1 == best:
					best_max = maxi(best_max, other)
				continue
			queue.append(next)
	if best == 99:
		return false
	return own < best_max


static func nikopol_held(board: Dictionary, units: Dictionary, rule: Dictionary) -> bool:
	var nikopol := Map.to_world(board, "third-winter", str(rule.get("hex", "")))
	var radius := int(rule.get("radius", 5))
	var minimum := int(rule.get("minimumHexes", 10))
	if nikopol == "":
		return false
	var reach := dnieper_reach(board)
	var held := false
	var occupied := {}
	for raw: Variant in units.values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != "axis" or not _is_combat(unit):
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		if hex == nikopol:
			held = true
			continue
		if south_of(board, reach, hex) and distance(board, hex, nikopol, radius) >= 0:
			occupied[hex] = true
	return held and occupied.size() >= minimum


## 归一化军级编队键，兼容初设注记（`23 Tank Corps`/`5 Gd Tank Corps`）与 ref 前缀（`23.Tk`/`5.Gd Tk`）。
static func _corps_key(formation: String) -> String:
	var f := formation.strip_edges().to_lower()
	if f == "" or f.contains("army"):
		return ""
	f = f.replace(".", " ").replace("-", " ").replace("_", " ")
	var number := ""
	var guards := false
	var kind := ""
	for raw_token: Variant in f.split(" ", false):
		var token := str(raw_token)
		if number == "":
			var digits := ""
			for i in token.length():
				var ch := token.substr(i, 1)
				if ch >= "0" and ch <= "9":
					digits += ch
				elif digits != "":
					break
			if digits != "":
				number = digits
				continue
		if token == "gd" or token == "guards":
			guards = true
		elif token.begins_with("tank") or token == "tk":
			kind = "tk"
		elif token.begins_with("mech") or token == "mc":
			kind = "mech"
	if number == "" or kind == "":
		return ""
	return "%s|%s|%s" % [number, "gd" if guards else "", kind]


## 同一机械化军/坦克军在指定地图边缘格上的当前 RE 合计最大值。
static func corps_re_on_edge(board: Dictionary, units: Dictionary, rule: Dictionary) -> float:
	var edge := {}
	for raw_hex: Variant in rule.get("hexes", []):
		var world := Map.to_world(board, "third-winter", str(raw_hex))
		if world != "":
			edge[world] = true
	if edge.is_empty():
		return 0.0
	var by_formation := {}
	for raw: Variant in units.values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != "soviet" or not _is_combat(unit):
			continue
		if not edge.has(str(unit.get("hex", ""))):
			continue
		var key := _corps_key(str(unit.get("formation", "")))
		if key == "":
			continue
		by_formation[key] = float(by_formation.get(key, 0.0)) + float(unit.get("currentRe", 1.0))
	var best := 0.0
	for raw_total: Variant in by_formation.values():
		best = maxf(best, float(raw_total))
	return best