extends RefCounted

## TTW 5.0 / 5.0b — 战役 VP 胜负与突然死亡。
## VP 为苏军分数：≥12 苏胜、≤6 轴胜、其余平局；达到 16 / −2 立即结束。
## 5.0a 的日期、点名格、河段与边缘格住在 data/campaign-scoring.json（战役包），
## 本模块只按来源记账；来源点数仍以各剧本 campaign.vp.sources 为准。

const JsonFile := preload("res://scripts/data/json_file.gd")
const DnieperRiver := preload("res://works/third-winter/rules/dnieper_river.gd")

const SOVIET_WIN := 12
const AXIS_WIN := 6
const SUDDEN_SOVIET := 16
const SUDDEN_AXIS := -2
const SCORING_PATH := "res://works/third-winter/data/campaign-scoring.json"

static var _scoring_document: Dictionary = {}
static var _scoring_loaded := false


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


## TTW SR §5.0a：苏军每次清整按战役包列出的时点条件记账：
## 点名格占领、第聂伯河线段、尼科波尔桥头堡，以及地图边缘的军级 RE。
static func settle_cleanup(state: Dictionary, actor: String, data: Dictionary = {}) -> void:
	if actor != "soviet":
		return
	var rules := scoring(data)
	var date := str(state.get("when", {}).get("date", ""))
	for row: Dictionary in rules.get("occupation", []):
		if str(row.get("date", "")) != date:
			continue
		if not _units_at(state, row.get("hexes", []), "axis"):
			continue
		credit(state, str(row.get("source", "occupation_timed")), 0,
			str(row.get("reference", "")), str(row.get("onceKey", "")))
	var line: Dictionary = rules.get("dnieprLine", {})
	if not line.is_empty() and str(line.get("date", "")) == date and dniepr_line_held(state, data, line):
		credit(state, str(line.get("source", "dniepr_line_timed")), 0,
			str(line.get("reference", "")), str(line.get("onceKey", "")))
	var nikopol: Dictionary = rules.get("nikopol", {})
	if not nikopol.is_empty() and str(nikopol.get("date", "")) == date and nikopol_held(state, data, nikopol):
		credit(state, str(nikopol.get("source", "nikopol_timed")), 0,
			str(nikopol.get("reference", "")), str(nikopol.get("onceKey", "")))
	for row: Dictionary in rules.get("mapEdge", []):
		if corps_re_on_edge(state, row.get("hexes", [])) < float(row.get("minimumRe", 4.0)):
			continue
		credit(state, str(row.get("source", "map_edge_corps_a")), 0,
			str(row.get("reference", "")), str(row.get("onceKey", "")))


## 5.0a dniepr_line：苏军清整阶段，任一轴心战斗单位与战役包点名的河段相邻即 −1
## （原文不要求该单位有补给）。区间由河段 BFS 取路径，不按列号。
static func dniepr_line_held(state: Dictionary, data: Dictionary, rule: Dictionary) -> bool:
	var from := str(rule.get("from", ""))
	var to := str(rule.get("to", ""))
	if from.is_empty() or to.is_empty():
		return false
	var span := DnieperRiver.span(data, from, to)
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


## 5.0a nikopol：轴心占战役包点名的尼科波尔格，且另有 ≥N 个格既在河以南、
## 又在尼科波尔半径内，并由轴心战斗单位占据（格去重；尼科波尔本身不计入这 N 格）。
static func nikopol_held(state: Dictionary, data: Dictionary, rule: Dictionary) -> bool:
	var nikopol := str(rule.get("hex", ""))
	var radius := int(rule.get("radius", 5))
	var minimum := int(rule.get("minimumHexes", 10))
	if nikopol.is_empty():
		return false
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
		if DnieperRiver.south_of(hex, data) and DnieperRiver.distance(data, hex, nikopol, radius) >= 0:
			occupied[hex] = true
	return held and occupied.size() >= minimum


## TTW SR §5.0a：游戏结束时控制战役包点名的城市各计一次。城市格由地图 cities 表按名聚合，
## 多格城市须全部归苏军；控制取 opening.hexControl（最后经过的战斗单位方）。
static func settle_end(state: Dictionary, data: Dictionary) -> void:
	var rule: Dictionary = scoring(data).get("endCities", {})
	var cities_named: Array = rule.get("cities", [])
	if cities_named.is_empty():
		return
	var cities: Dictionary = data.get("view", {}).get("mapGraph", {}).get("cities", {})
	var control: Dictionary = state.get("opening", {}).get("hexControl", {})
	var source := str(rule.get("source", "control_city_end"))
	for city: String in cities_named:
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
		var prepaid: Array = rule.get("precredited", [])
		if city in prepaid:
			if not held:
				credit(state, "control_city_adjustment", -2, city, "city-adjustment-" + city)
		elif held:
			credit(state, source, 0, city, "city-" + city)


static func uses_campaign_points(data: Dictionary) -> bool:
	return not scoring(data).has("objective")


## 终局分流。短剧本按自己的印刷目标，战役继续用 5.0 计分。
static func finish_at_end(state: Dictionary, data: Dictionary, reason: String) -> Dictionary:
	var objective: Dictionary = scoring(data).get("objective", {})
	var soviet_wins := false
	match str(objective.get("type", "")):
		"capture-city":
			var control: Dictionary = state.get("opening", {}).get("hexControl", {})
			for hexes: Array in objective.cities.values():
				if hexes.all(func(hex: String) -> bool: return control.get(hex) == "soviet"):
					soviet_wins = true
					break
		"map-edge-corps":
			soviet_wins = corps_re_on_edge(state, objective.hexes) >= float(objective.minimumRe)
			if not soviet_wins and objective.optionalRule in state.get("optionalRules", []):
				soviet_wins = not _units_at(state, objective.axisMustOccupy, "axis")
		"rumanian-collapse":
			soviet_wins = bool(state.get("rumaniaSurrendered", false))
		"evacuation":
			return _finish_evacuation(state, data, objective, reason)
		_:
			settle_end(state, data)
			return finish(state, result_for(score(state)), reason)
	var ended := finish(state, "soviet" if soviet_wins else "axis", reason)
	ended.victory["objective"] = objective.type
	ended.victory.erase("vp")
	return ended


## 按开局已经在东侧的算子身份追踪撤出，当前军力决定终局贡献。
static func evacuation_re(state: Dictionary, data: Dictionary, objective: Dictionary) -> float:
	var starting: Dictionary = data.get("opening", {}).get("units", {})
	var current: Dictionary = state.get("opening", {}).get("units", {})
	var panel: String = objective.panel
	var max_columns: Dictionary = objective.westBankMaxColumnByRow
	var re := 0.0
	for id: String in starting:
		var unit: Dictionary = starting[id]
		var origin := str(unit.get("hex", "")).split(".")
		if unit.get("side") != "axis" or unit.get("combat") != true or origin.size() != 2 \
				or not origin[0].begins_with(panel) or int(origin[0].substr(1)) <= int(objective.initialEastOfColumn):
			continue
		var live: Dictionary = current.get(id, {})
		var at := str(live.get("hex", "")).split(".")
		if at.size() != 2 or not at[0].begins_with(panel) or live.get("deadPile", false) \
				or live.get("withdrawn", false):
			continue
		var col := int(at[0].substr(1))
		if col > 0 and col <= int(max_columns.get(str(int(at[1])), 0)):
			re += float(live.get("currentRe", 0.0)) if int(unit.get("printedSteps", 1)) > 1 else 1.0
	return re


static func _finish_evacuation(state: Dictionary, data: Dictionary, rule: Dictionary, reason: String) -> Dictionary:
	var re := evacuation_re(state, data, rule)
	var moved := floori(re / float(rule.perRe))
	var city := int(rule.occupationPoints) if _units_at(state, rule.axisMustOccupy, "axis") else 0
	var lost := false
	for row: Dictionary in state.get("destroyedUnits", []):
		if row.get("definition") == rule.hqDefinition:
			lost = true
			break
	if not lost:
		for unit: Dictionary in state.get("opening", {}).get("units", {}).values():
			if unit.get("definition") == rule.hqDefinition and unit.get("deadPile", false):
				lost = true
				break
	var penalty := int(rule.hqLossPoints) if lost else 0
	var vp := moved + city - penalty
	var winner := "axis" if vp >= int(rule.minor) else ("draw" if vp >= int(rule.draw) else "soviet")
	var ended := finish(state, winner, reason)
	ended.victory.merge({"objective": rule.type, "vp": vp, "axisVp": vp, "evacuatedRe": re,
		"evacuatedVp": moved, "occupationVp": city, "hqLossVp": -penalty}, true)
	if winner == "axis":
		ended.victory["level"] = "major" if vp >= int(rule.major) else "minor"
	return ended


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


## 战役包按剧本号给出 5.0a 条件；未登记剧本不额外计分。
static func scoring(data: Dictionary) -> Dictionary:
	if not _scoring_loaded:
		_scoring_loaded = true
		var read := JsonFile.read(SCORING_PATH)
		if read.ok and read.value.document is Dictionary:
			_scoring_document = read.value.document
	var scenario := str(data.get("scenarioId", ""))
	if scenario.is_empty():
		scenario = str((data.get("view", {}).get("scenario", {}) as Dictionary).get("id", ""))
	var scenarios: Dictionary = _scoring_document.get("scenarios", {})
	var entry: Variant = scenarios.get(scenario, {})
	return entry if entry is Dictionary else {}


static func _units_at(state: Dictionary, hexes: Array, side: String) -> bool:
	if hexes.is_empty():
		return false
	for unit: Dictionary in state.get("opening", {}).get("units", {}).values():
		if str(unit.get("side", "")) != side or unit.get("combat") != true:
			continue
		if hexes.has(str(unit.get("hex", ""))):
			return true
	return false
