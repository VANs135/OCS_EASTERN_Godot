extends RefCounted

## TTW 5.0 / 5.0b — 战役 VP 胜负与突然死亡。
## VP 为苏军分数：≥12 苏胜、≤6 轴胜、其余平局；达到 16 / −2 立即结束。

const SOVIET_WIN := 12
const AXIS_WIN := 6
const SUDDEN_SOVIET := 16
const SUDDEN_AXIS := -2
## TTW SR §5.0a 终局城市（Kiev/Odessa/Uman/Vinnitsa/Tarnopol，各 +2）。
const VP_CITIES := ["Kiev", "Odessa", "Uman", "Vinnitsa", "Tarnopol"]
const DnieperRiver := preload("res://works/third-winter/rules/dnieper_river.gd")
## 5.0a 的河段区间：Kiev B04.24 到 Dnepropetrovsk D44.24（数据格号不补零）。
const DNEPR_LINE_FROM := "B4.24"
const DNEPR_LINE_TO := "D44.24"


static func initial(opening_vp: int, facts: Dictionary) -> Dictionary:
	return {"score": int(facts.get("start", opening_vp)), "ledger": [],
		"sources": (facts.get("sources", []) as Array).duplicate(true)}


static func score(state: Dictionary) -> int:
	var ledger: Dictionary = state.get("campaign", {}).get("vp", {})
	return int(ledger.get("score", int(state.get("vp", 0)) + int(state.get("sovietVp", 0))))


## TTW SR §5.0a。重复计分的 HQ 歼灭保留每次来源，单次条件用 once_key 去重。
static func credit(state: Dictionary, source: String, points: int, reference := "", once_key := "") -> void:
	var campaign: Dictionary = state.get("campaign", {})
	var vp: Dictionary = campaign.get("vp", initial(score(state), {}))
	var ledger: Array = vp.ledger
	if once_key != "":
		for entry: Dictionary in ledger:
			if entry.get("onceKey") == once_key:
				return
	var posted := points
	for row: Dictionary in vp.sources:
		if row.get("type") == source:
			posted = int(row.points)
			break
	if posted == 0:
		return
	ledger.append({"source": source, "points": posted, "reference": reference,
		"turn": int(state.get("turn", 1)), "onceKey": once_key})
	vp.score = int(vp.score) + posted
	campaign["vp"] = vp
	state["campaign"] = campaign


## TTW SR §5.0a：1943-10-05 波尔塔瓦 −1；苏军每次清整另查罗马尼亚投降、两条地图边缘军级 VP。
static func settle_cleanup(state: Dictionary, actor: String, data: Dictionary = {}) -> void:
	if actor != "soviet":
		return
	if str(state.get("when", {}).get("date", "")) == "1943-10-05":
		for unit: Dictionary in state.get("opening", {}).get("units", {}).values():
			if unit.get("side") == "axis" and unit.get("combat") == true \
					and unit.get("hex") in ["B41.6", "B42.6"]:
				credit(state, "occupation_timed", -1, "Poltava", "poltava-1943-10-05")
				break
	if corps_re_on_edge(state, edge_hexes_a()) >= 4.0:
		credit(state, "map_edge_corps_a", 2, "A1.18–A1.35", "map-edge-a")
	if corps_re_on_edge(state, edge_hexes_c()) >= 4.0:
		credit(state, "map_edge_corps_c", 2, "C13.01–C19.01", "map-edge-c")
	if str(state.get("when", {}).get("date", "")) == "1944-02-01" and dniepr_line_held(state, data):
		credit(state, "dniepr_line_timed", -1, "Kiev–Dnepropetrovsk", "dniepr-line-1944-02-01")
	if str(state.get("when", {}).get("date", "")) == "1944-02-01" and nikopol_held(state, data):
		credit(state, "nikopol_timed", -1, "Nikopol", "nikopol-1944-02-01")


## 5.0a dniepr_line：1944-02-01 苏军清整阶段，任一轴心战斗单位与 Kiev–Dnepropetrovsk
## 之间的河段相邻即 −1（原文不要求该单位有补给）。区间由河段 BFS 取路径，不按列号。
static func dniepr_line_held(state: Dictionary, data: Dictionary) -> bool:
	var span := DnieperRiver.span(data, DNEPR_LINE_FROM, DNEPR_LINE_TO)
	if span.is_empty():
		return false
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	for unit: Dictionary in state.get("opening", {}).get("units", {}).values():
		if unit.get("side") != "axis" or unit.get("combat") != true:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or span.has(hex):
			continue
		for near: Variant in neighbors.get(hex, []):
			if span.has(str(near)):
				return true
	return false


## 5.0a nikopol：1944-02-01 同一时点，轴心占 Nikopol D35.13，且另有 ≥10 个格既在河以南、
## 又在尼科波尔 5 格内，并由轴心战斗单位占据（格去重；尼科波尔本身不计入这 10 格）。
static func nikopol_held(state: Dictionary, data: Dictionary) -> bool:
	var nikopol := "D35.13"
	var held := false
	var occupied := {}
	for unit: Dictionary in state.get("opening", {}).get("units", {}).values():
		if unit.get("side") != "axis" or unit.get("combat") != true:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		if hex == nikopol:
			held = true
			continue
		if DnieperRiver.south_of(hex, data) and DnieperRiver.distance(data, hex, nikopol, 5) >= 0:
			occupied[hex] = true
	return held and occupied.size() >= 10


## TTW SR §5.0a：游戏结束时控制五座城市各 +2（每城一次）。城市格由地图 cities 表按名聚合，
## 多格城市须全部归苏军；控制取 opening.hexControl（最后经过的战斗单位方）。
static func settle_end(state: Dictionary, data: Dictionary) -> void:
	var cities: Dictionary = data.get("view", {}).get("mapGraph", {}).get("cities", {})
	var control: Dictionary = state.get("opening", {}).get("hexControl", {})
	for city: String in VP_CITIES:
		var hexes: Array = []
		for hex: String in cities:
			var entry: Variant = cities[hex]
			if entry is Dictionary and str((entry as Dictionary).get("name", "")) == city:
				hexes.append(hex)
		if hexes.is_empty():
			continue
		var held := true
		for hex: String in hexes:
			if str(control.get(hex, "")) != "soviet":
				held = false
				break
		if held:
			credit(state, "control_city_end", 2, city, "city-" + city)


## TTW SR §5.0a：苏军清整时，同一坦克/机械化军在地图边缘格合计 ≥4 RE。
## 编队名口径 `N.Tk` / `N.Mech` / `N.Gd Tk` / `N.Gd Mech`；骑兵军不算。
static func corps_re_on_edge(state: Dictionary, hexes: Array) -> float:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var by_corps: Dictionary = {}
	for id: String in units:
		var unit: Variant = units[id]
		if not unit is Dictionary:
			continue
		var entry: Dictionary = unit
		if str(entry.get("side", "")) != "soviet" or entry.get("combat") != true:
			continue
		if not hexes.has(str(entry.get("hex", ""))):
			continue
		var formation := str(entry.get("formation", ""))
		if not (formation.contains("Tk") or formation.contains("Mech")):
			continue
		by_corps[formation] = float(by_corps.get(formation, 0.0)) + float(entry.get("currentRe", 0.0))
	var best := 0.0
	for key: String in by_corps:
		best = maxf(best, float(by_corps[key]))
	return best


static func edge_hexes_a() -> Array:
	var out: Array = []
	for col: int in range(18, 36):
		out.append("A1.%d" % col)
	return out


static func edge_hexes_c() -> Array:
	var out: Array = []
	for col: int in range(13, 20):
		out.append("C%d.1" % col)
	return out


static func result_for(vp: int) -> String:
	if vp >= SOVIET_WIN:
		return "soviet"
	if vp <= AXIS_WIN:
		return "axis"
	return "draw"


## 返回 "" 表示未触发突然死亡。
static func sudden_death(vp: int) -> String:
	if vp >= SUDDEN_SOVIET:
		return "soviet"
	if vp <= SUDDEN_AXIS:
		return "axis"
	return ""


## 收口：写 victory 记录并把 cursor 停在 ended。
static func finish(state: Dictionary, winner: String, reason: String) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	next["victory"] = {"winner": winner, "reason": reason,
		"turn": int(next.get("turn", 1)), "vp": score(next)}
	next["cursor"] = {"phase": "ended", "reason": reason, "winner": winner}
	return next
