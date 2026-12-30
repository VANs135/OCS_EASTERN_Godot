extends RefCounted

## L3（东线联动层）：§12.6a 补给源表（地图边缘铁路/道路格 + 专规点名格）。
##
## 通规 §12.6a 的补给源只有三类：① 允许增援入场的地图边缘铁路格 + 游戏专属规则提到的其它源；
## ② 火车卸货格（§13.3c）；③ 可与卸货格或源相连的延补队格（§12.7）。**补给站（dump）不是补给源**
## （dump 走 §12.3a 直接拖取与 §12.6c 吃图上补给），所以本层不拿 `game.dumps` 当源。
## 本文件只落①类里的「地图边缘 + 专规点名格」；②③ 由后续批次按其各自规则接入。
##
## 规则原文（逐条对照）：
##   TFB 2.1a —— A、C 图西缘铁路格；C、D 图南缘且位于 AGS 标记以西的铁路格；A、B 图北缘
##               且位于 AGN 标记以西的铁路格，为轴心源。
##   TFB 3.1a —— B、D 图东缘铁路格；C、D 图南缘且位于 AGS 标记以东；A、B 图北缘且位于
##               AGN 标记以东，为苏军源。
##   TTW 2.1a —— 轴心：A 图北缘（开局）；A、C 图西缘；C 图南缘；D 图南缘（1943 年，
##               或直到 D17.01 被苏军夺取，1944-01-08 起转苏）；B2.35 仅 9 月。
##               Korosten (A50.34) 及其以东道路格 1944-01-01 转苏；Rovno (A25.35) 及其以东
##               1944-02-05 转苏。
##   TTW 3.1a —— 苏军：B、D 图东缘（任何道路/小径/铁路进图）；B 图北缘 B16.35（含）以东；
##               B2.35 自 1943-10-08；Korosten A50.34、A50.35 自 1944-01-01；D 图南缘自
##               1944-01-08；Rovno A25.35、A38.35、A42.35 自 1944-02-05。
##
## TFB 侧不重算 AGN/AGS 标记位置：数据层 `setup.tfbSupply` 已把两标记按初设物理线（AGN B25.35、
## AGS D8.01）推导成 `axis_supply_sources` / `soviet_supply_sources` 印刷格表，本层只投影成
## 世界格，并在 `audit` 里如实标出「标记随回合推进后本表不随之更新」这一缺口。
##
## 「进入地图」的严格判据（印面那条边确实通向图外）在合并盘上不可得：各图拼接后原图幅边缘
## 多数变成内部边。本层按「该格至少有一条 road/track/rail 边」取，与数据层推导 `tfbSupply`
## 时的口径一致；体检把「边缘格但无路」的格数一并报出，供核对原文措辞。
##
## 分层：本层只出格集，判「谁拿这条源」的规则留在各专规原句里（见上面逐条注释），
## 不做状态改写、不写 L1。

const Board := preload("res://works/linked-campaigns/data/board.gd")
const MergedControl := preload("res://works/linked-campaigns/rules/merged_control.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")

const TFB := "tfb"
const TTW := "third-winter"

## 日期闸门与列分界住在数据层（`data/supply-source-gates.json`），本文件不写具体日期（母版纪律 R7a）。
const GATES_PATH := "res://works/linked-campaigns/data/supply-source-gates.json"

## D 图南缘的轴心特例：D17.01 被苏军夺取即提前转苏。
const TTW_D17_01 := "D17.01"

static var _gates_cache: Dictionary = {}


## 数据层闸门表：`{ok, ttw:{b235ToSoviet, korostenToSoviet, dSouthToSoviet, rovnoToSoviet,
## aNorthKorostenCol, aNorthRovnoCol, bNorthCol, points{printed: gateKey}}}`。读取失败返回空表。
static func gates() -> Dictionary:
	if not _gates_cache.is_empty():
		return _gates_cache
	var response := JsonFile.read(GATES_PATH)
	if not response.ok:
		return {}
	var document: Variant = response.value.get("document", null)
	if not document is Dictionary:
		return {}
	var row: Variant = (document as Dictionary).get("ttw", {})
	if not row is Dictionary:
		return {}
	_gates_cache = {"ok": true, "ttw": row}
	return _gates_cache


## TFB 侧源（印刷格表来自数据层 `tfbSupply`）→ `{axis:[世界格], soviet:[世界格], printed:{...}}`。
static func tfb_sources(game: Dictionary) -> Dictionary:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var supply_v: Variant = game.get("tfbSupply", {})
	var supply: Dictionary = supply_v if supply_v is Dictionary else {}
	var out := {"axis": [], "soviet": [], "printed": {}}
	for side: String in ["axis", "soviet"]:
		var key := "axis_supply_sources" if side == "axis" else "soviet_supply_sources"
		var raw_v: Variant = supply.get(key, [])
		var printed: Array = raw_v if raw_v is Array else []
		var worlds: Array = []
		var unresolved: Array = []
		for raw: Variant in printed:
			var text := str(raw)
			var world := Board.to_world(board, TFB, text)
			if world == "":
				unresolved.append(text)
				continue
			if not worlds.has(world):
				worlds.append(world)
		worlds.sort()
		out[side] = worlds
		out["printed"][side] = {"count": worlds.size(), "unresolved": unresolved,
			"declared": printed.size()}
	var note_v: Variant = supply.get("sources_note", "")
	out["note"] = str(note_v) if note_v != null else ""
	return out


## 每 (work, panel) 的列/行极值：`{key: [colMin,colMax,rowMin,rowMax]}`。
## 只用盘面已有的印刷地址派生，不依赖手填图幅尺寸。
static func panel_bounds(board: Dictionary) -> Dictionary:
	var out := {}
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	for raw_hex: Variant in hexes.keys():
		var row: Variant = hexes[raw_hex]
		if not row is Dictionary:
			continue
		var addresses: Variant = (row as Dictionary).get("sources", [])
		if not addresses is Array:
			continue
		for raw_addr: Variant in addresses:
			if not raw_addr is Dictionary:
				continue
			var work := str((raw_addr as Dictionary).get("work", ""))
			var parsed := printed_address(str((raw_addr as Dictionary).get("hex", "")))
			if parsed.is_empty():
				continue
			var key := _bounds_key(work, str(parsed.get("panel", "")))
			var col := int(parsed["col"])
			var line := int(parsed["row"])
			if not out.has(key):
				out[key] = [col, col, line, line]
				continue
			var span: Array = out[key]
			span[0] = mini(int(span[0]), col)
			span[1] = maxi(int(span[1]), col)
			span[2] = mini(int(span[2]), line)
			span[3] = maxi(int(span[3]), line)
	return out


## 印刷格号 → `{panel, col, row}`；无法解析返回空。
static func printed_address(printed: String) -> Dictionary:
	var text := printed.strip_edges().to_upper()
	if text.is_empty():
		return {}
	var panel := ""
	if text[0] in ["A", "B", "C", "D", "F"]:
		panel = text[0]
		text = text.substr(1)
	var dot := text.find(".")
	if dot < 1:
		return {}
	var col_text := text.substr(0, dot)
	var row_text := text.substr(dot + 1)
	if not col_text.is_valid_int() or not row_text.is_valid_int():
		return {}
	return {"panel": panel, "col": int(col_text), "row": int(row_text)}


## 该格在某作品原图上的地址（缺返回空）。
static func address(board: Dictionary, work: String, hex: String) -> Dictionary:
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var row: Variant = hexes.get(hex, null)
	if not row is Dictionary:
		return {}
	var addresses: Variant = (row as Dictionary).get("sources", [])
	if not addresses is Array:
		return {}
	for raw_addr: Variant in addresses:
		if not raw_addr is Dictionary:
			continue
		if str((raw_addr as Dictionary).get("work", "")) != work:
			continue
		var parsed := printed_address(str((raw_addr as Dictionary).get("hex", "")))
		if parsed.is_empty():
			continue
		parsed["printed"] = str((raw_addr as Dictionary).get("hex", ""))
		return parsed
	return {}


## 有 road/track/rail 边的格集合（「道路进图」的合并盘可判口径，苏军侧 3.1a 用它）。
static func route_hexes(board: Dictionary) -> Dictionary:
	return _hexes_of_edges(board, true)


## 只有 road 或 rail 的格集合（把「只印 Track」的边排除在外，轴心侧 2.1a 用它）。
## 原文轴心侧总起句是 "any type of road or railroad"，苏军侧才是 "road, track or railroad"，
## 两侧措辞不同，所以两个格集分开取；`road_subclass` 缺省（未分类）按 road 处理，不猜成 track。
static func road_or_rail_hexes(board: Dictionary) -> Dictionary:
	return _hexes_of_edges(board, false)


static func _hexes_of_edges(board: Dictionary, with_track: bool) -> Dictionary:
	var out := {}
	var edges: Dictionary = board.get("edges", {}) if board.get("edges") is Dictionary else {}
	for raw_key: Variant in edges.keys():
		var edge: Variant = edges[raw_key]
		if not edge is Dictionary:
			continue
		var row: Dictionary = edge
		var has_route := bool(row.get("rail_present", false))
		if not has_route:
			var road := bool(row.get("road_present", false))
			var subclass := str(row.get("road_subclass", ""))
			has_route = road and (with_track or subclass != "Track")
		if not has_route:
			continue
		var from := str(row.get("hex_a", ""))
		var to := str(row.get("hex_b", ""))
		if from != "":
			out[from] = true
		if to != "":
			out[to] = true
	return out


## TTW 2.1a / 3.1a：按日期闸门派生双方源。返回
## `{axis:[世界格], soviet:[世界格], detail:{edge,points,deferred,noRoad,unresolved}}`。
static func ttw_sources(game: Dictionary, date: String) -> Dictionary:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var bounds := panel_bounds(board)
	var routes := route_hexes(board)
	var axis_routes := road_or_rail_hexes(board)
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var axis := {}
	var soviet := {}
	var from_edge := {"axis": 0, "soviet": 0}
	var no_road := {"axis": 0, "soviet": 0}
	var track_only := {"axis": 0, "soviet": 0}
	var d17_soviet := _soviet_took_d17(game)
	var table := gates()
	var ttw_gates: Dictionary = table.get("ttw", {}) if table.get("ttw") is Dictionary else {}
	var gate_b235 := str(ttw_gates.get("b235ToSoviet", ""))
	var gate_korosten := str(ttw_gates.get("korostenToSoviet", ""))
	var gate_d_south := str(ttw_gates.get("dSouthToSoviet", ""))
	var gate_rovno := str(ttw_gates.get("rovnoToSoviet", ""))
	var col_korosten := int(ttw_gates.get("aNorthKorostenCol", 0))
	var col_rovno := int(ttw_gates.get("aNorthRovnoCol", 0))
	var col_b_north := int(ttw_gates.get("bNorthCol", 0))
	var points_table: Dictionary = ttw_gates.get("points", {}) if ttw_gates.get("points") is Dictionary else {}

	for raw_hex: Variant in hexes.keys():
		var hex := str(raw_hex)
		var addr := address(board, TTW, hex)
		if addr.is_empty():
			continue
		var panel := str(addr.get("panel", ""))
		var col := int(addr.get("col", 0))
		var line := int(addr.get("row", 0))
		var printed := str(addr.get("printed", "")).to_upper()
		var span := _span(bounds, TTW, panel)
		if span.is_empty():
			continue
		var col_min := int(span[0])
		var col_max := int(span[1])
		var row_min := int(span[2])
		var row_max := int(span[3])

		var want_axis := false
		var want_soviet := false
		# —— TTW 2.1a 轴心 ——
		if panel == "A" and line == row_max:
			# A 图北缘：Korosten/Rovno 及其以东随各自闸门转苏
			if _before(date, gate_korosten):
				want_axis = true
			elif _before(date, gate_rovno):
				want_axis = col_korosten > 0 and col < col_korosten
			else:
				want_axis = col_rovno > 0 and col < col_rovno
		if panel in ["A", "C"] and col == col_min:
			want_axis = true
		if panel == "C" and line == row_min:
			want_axis = true
		if panel == "D" and line == row_min:
			if _before(date, gate_d_south) and not d17_soviet:
				want_axis = true
		if printed == "B2.35" and _before(date, gate_b235):
			want_axis = true
		# —— TTW 3.1a 苏军 ——
		if panel in ["B", "D"] and col == col_max:
			want_soviet = true
		if panel == "B" and line == row_max and col_b_north > 0 and col >= col_b_north:
			want_soviet = true
		if panel == "A" and line == row_max:
			# 「Korosten 及其以东道路格 1944-01-01 转苏；Rovno 及其以东 1944-02-05 转苏」
			if not _before(date, gate_rovno):
				want_soviet = col_rovno > 0 and col >= col_rovno
			elif not _before(date, gate_korosten):
				want_soviet = col_korosten > 0 and col >= col_korosten
		if panel == "D" and line == row_min and not _before(date, gate_d_south):
			want_soviet = true
		if printed == "B2.35" and not _before(date, gate_b235):
			want_soviet = true

		if not want_axis and not want_soviet:
			continue
		## 「道路进图」在合并盘上按「该格有路」判；无路的边缘格单列计数，不入源表。
		if not routes.has(hex):
			if want_axis:
				no_road["axis"] = int(no_road["axis"]) + 1
			if want_soviet:
				no_road["soviet"] = int(no_road["soviet"]) + 1
			continue
		## 轴心侧 2.1a 只认 road or railroad：只有 Track 进图的边缘格不算轴心源，单列计数。
		if want_axis and not axis_routes.has(hex):
			track_only["axis"] = int(track_only["axis"]) + 1
			want_axis = false
		if not want_axis and not want_soviet:
			continue
		if want_axis and not want_soviet:
			axis[hex] = true
			from_edge["axis"] = int(from_edge["axis"]) + 1
		elif want_soviet and not want_axis:
			soviet[hex] = true
			from_edge["soviet"] = int(from_edge["soviet"]) + 1
		else:
			# 同格两侧都成立（理论上的交角格）：轴心先失、苏军后得，交角格不属任何一方，单列计数。
			from_edge["conflict"] = int(from_edge.get("conflict", 0)) + 1

	## —— 点名格：原文按格号点名，不走几何边缘判据 ——
	var points := {"soviet": 0}
	var deferred: Array = []
	var unresolved: Array = []
	for printed: String in points_table.keys():
		var activate := str(ttw_gates.get(str(points_table[printed]), ""))
		var world := Board.to_world(board, TTW, printed)
		if world == "":
			unresolved.append(printed)
			continue
		if _before(date, activate):
			deferred.append({"printed": printed, "side": "soviet", "date": activate})
			continue
		if not routes.has(world):
			no_road["soviet"] = int(no_road["soviet"]) + 1
			continue
		if not soviet.has(world):
			points["soviet"] = int(points["soviet"]) + 1
		soviet[world] = true
		axis.erase(world)

	var list_axis: Array = axis.keys()
	list_axis.sort()
	var list_soviet: Array = soviet.keys()
	list_soviet.sort()
	var missing: Array = []
	if ttw_gates.is_empty():
		missing.append("ttw-gates")
	return {"axis": list_axis, "soviet": list_soviet, "detail": {
		"edge": from_edge, "points": points, "deferred": deferred,
		"noRoad": no_road, "trackOnly": track_only, "unresolved": unresolved,
		"d17Soviet": d17_soviet, "missing": missing}}


## 双方合并源表：`{axis:[世界格], soviet:[世界格], detail:{ttw,tfb,unresolved}}`。
static func sources(game: Dictionary, date: String = "") -> Dictionary:
	var ttw := ttw_sources(game, date)
	var tfb := tfb_sources(game)
	var ttw_axis: Array = ttw["axis"]
	var ttw_soviet: Array = ttw["soviet"]
	var tfb_axis: Array = tfb["axis"]
	var tfb_soviet: Array = tfb["soviet"]
	var unresolved: Array = []
	for raw: Variant in (tfb["printed"] as Dictionary).values():
		if not raw is Dictionary:
			continue
		for miss: Variant in (raw as Dictionary).get("unresolved", []):
			unresolved.append({"work": TFB, "printed": str(miss)})
	var out := {"axis": [], "soviet": [], "conflicts": [], "detail": {
		"ttw": ttw["detail"], "tfb": tfb["printed"], "unresolved": unresolved,
		"tfbNote": tfb["note"]}}
	for side: String in ["axis", "soviet"]:
		var seen := {}
		var merged: Array = []
		var half: Array = ttw_axis if side == "axis" else ttw_soviet
		var other: Array = tfb_axis if side == "axis" else tfb_soviet
		for raw: Variant in half + other:
			var hex := str(raw)
			if hex == "" or seen.has(hex):
				continue
			seen[hex] = true
			merged.append(hex)
		merged.sort()
		out[side] = merged
	## 同一世界格被判成两侧源：两作图幅在合并盘上叠格（如 TFB C50.0 与 TTW A50.34 叠在 M50.68），
	## 本层不裁决谁的印面算数——从双方表里都摘掉、单列 `conflicts`，免得下游拿重叠格互相送补给。
	var conflicts: Array = []
	for raw: Variant in (out["axis"] as Array):
		if (out["soviet"] as Array).has(str(raw)):
			conflicts.append(str(raw))
	if not conflicts.is_empty():
		conflicts.sort()
		var axis_kept: Array = []
		for raw: Variant in (out["axis"] as Array):
			if not conflicts.has(str(raw)):
				axis_kept.append(str(raw))
		var soviet_kept: Array = []
		for raw: Variant in (out["soviet"] as Array):
			if not conflicts.has(str(raw)):
				soviet_kept.append(str(raw))
		out["axis"] = axis_kept
		out["soviet"] = soviet_kept
	out["conflicts"] = conflicts
	return out


## 只读体检：双方源格数、同格两侧、投影失败等缺口。
static func audit(game: Dictionary, date: String = "") -> Dictionary:
	var table := sources(game, date)
	var axis: Array = table["axis"]
	var soviet: Array = table["soviet"]
	var both: Array = table.get("conflicts", []) if table.get("conflicts") is Array else []
	both.sort()
	var detail: Dictionary = table["detail"]
	var ttw_detail: Dictionary = detail.get("ttw", {}) if detail.get("ttw") is Dictionary else {}
	var issues: Array = []
	for raw: Variant in (detail.get("unresolved", []) as Array):
		issues.append({"kind": "source-unprojected", "work": str((raw as Dictionary).get("work", "")),
			"printed": str((raw as Dictionary).get("printed", ""))})
	for raw: Variant in (ttw_detail.get("unresolved", []) as Array):
		issues.append({"kind": "source-unprojected", "work": TTW, "printed": str(raw)})
	if both.size() > 0:
		issues.append({"kind": "source-both-sides", "hexes": both})
	var edge_detail: Dictionary = ttw_detail.get("edge", {}) if ttw_detail.get("edge") is Dictionary else {}
	if int(edge_detail.get("conflict", 0)) > 0:
		issues.append({"kind": "source-side-conflict", "count": int(edge_detail.get("conflict", 0))})
	for raw: Variant in (ttw_detail.get("missing", []) as Array):
		issues.append({"kind": "source-gates-missing", "what": str(raw)})
	return {"checked": axis.size() + soviet.size(), "axis": axis, "soviet": soviet,
		"both": both, "issues": issues, "detail": detail,
		"note": "TFB 源表按初设 AGN/AGS 标记位置推导；标记随 OOA 推进后本表不随之更新（推进未接）"}


static func _bounds_key(work: String, panel: String) -> String:
	return "%s:%s" % [work, panel]


static func _span(bounds: Dictionary, work: String, panel: String) -> Array:
	var row: Variant = bounds.get(_bounds_key(work, panel), null)
	return row if row is Array else []


## 印面日期字符串比较（YYYY-MM-DD 定长，可直接比）。
## 闸门缺失（边界为空）时按「尚未到该闸门」处理——等价开局口径，缺口由 `audit` 单列。
static func _before(date: String, boundary: String) -> bool:
	if date == "" or boundary == "":
		return true
	return date < boundary


## D 图南缘轴心特例：D17.01 已被苏军夺取即提前失去轴心源资格。
static func _soviet_took_d17(game: Dictionary) -> bool:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var world := Board.to_world(board, TTW, TTW_D17_01)
	if world == "":
		return false
	return MergedControl.control_of(game, world) == "soviet"
