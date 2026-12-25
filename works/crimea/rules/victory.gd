extends RefCounted

## 克里米亚作品层：剧本终局胜负按剧本数据（`objectives.terminal.bands[].conditions`）判定。
## 判据只读剧本数据与已算好的盘面事实，不写作品名、剧本号或专规条款号；条件种类：
##   control       控制（默认全部）指定格的所属方
##   trace_within  本方有攻击能力单位在指定格 N 格内处于追溯补给
##   presence      指定方在地图上有地面战斗单位（`absence` 为同一判据取反）
##   evacuated_re  指定方已撤到地图外（Romania / Constanta）的 RE 总数不超过 max
##   vp_net        按剧本 objectives.vpSources 结算的 VP 台账（港口 / 海防工事 / 战列舰）：
##                 side 为 axis/soviet 时该方净领先不少于 min；为 both 时任意一方净领先不少于 min，
##                 胜方取台账领先方（分档 winner 写 both/leader）

const Result := preload("res://scripts/core/result.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
const Ports := preload("res://works/crimea/rules/ports.gd")
const EVACUATION_BOX_KEYS := ["romania", "constantza", "constanta"]


## 当前生效的胜负条件：剧本续玩已宣布且续玩段声明了 objectives 时改用续玩胜负条件，
## 否则读剧本基本 objectives（续玩开关只在剧本数据带 continuation 时存在）。
static func objectives_for(game: Dictionary, state: Dictionary = {}) -> Dictionary:
	var scenario: Variant = game.get("scenario", {})
	if not scenario is Dictionary:
		return {}
	var raw_scenario: Dictionary = scenario
	var continuation: Variant = state.get("continuation", {}) \
		if state.get("continuation") is Dictionary else {}
	if bool((continuation as Dictionary).get("announced", false)) \
			and raw_scenario.get("continuation") is Dictionary:
		var cont: Dictionary = raw_scenario["continuation"]
		if cont.get("objectives") is Dictionary:
			return cont["objectives"]
	var objectives: Variant = raw_scenario.get("objectives", {})
	return objectives if objectives is Dictionary else {}


## 剧本没有声明结构化条件时返回空字典，由调用方回落到既有终局口径。
static func bands_for(game: Dictionary, state: Dictionary = {}) -> Array:
	var objectives: Dictionary = objectives_for(game, state)
	if objectives.is_empty():
		return []
	var terminal: Variant = objectives.get("terminal", {})
	if not terminal is Dictionary:
		return []
	var bands: Variant = (terminal as Dictionary).get("bands", [])
	if not bands is Array:
		return []
	var structured := []
	for raw: Variant in (bands as Array):
		if raw is Dictionary and (raw as Dictionary).get("conditions") is Array:
			structured.append(raw)
	return structured


## 剧本 VP 来源涉及的格（港口格与海防工事候选格）：开局控制结算需为这些格记账，终局 VP 台账才可查。
static func vp_hexes(game: Dictionary, state: Dictionary = {}) -> Array:
	var out: Array = []
	var objectives: Dictionary = objectives_for(game, state)
	if objectives.is_empty():
		return out
	var sources: Variant = objectives.get("vpSources", [])
	if not sources is Array:
		return out
	for raw: Variant in (sources as Array):
		if not raw is Dictionary:
			continue
		var source: Dictionary = raw
		match str(source.get("type", "")):
			"port":
				var hex := _port_hex(source)
				if hex != "" and not out.has(hex):
					out.append(hex)
			"fort":
				for raw_hex: Variant in (source.get("eligible_hexes", []) as Array):
					var cell := MapData.normalize_hex(str(raw_hex))
					if cell != "" and not out.has(cell):
						out.append(cell)
	return out


## 3.1a（1.1d）：任何本方控制的港口格是苏方补给源；港口清单取全套地图港口（12 个），
## 不随剧本 VP 计分港口表增删。`game` 参数保留供调用方兼容。
static func port_hexes(_game: Dictionary = {}) -> Array:
	return Ports.port_hexes()


static func evaluate(state: Dictionary, game: Dictionary, context: Dictionary) -> Dictionary:
	var bands := bands_for(game, state)
	if bands.is_empty():
		return {}
	var facts := context
	var ledger := {}
	if _uses_vp_ledger(bands):
		ledger = vp_ledger(state, game)
		facts = context.duplicate()
		facts["vpLedger"] = ledger
	for raw: Variant in bands:
		var band: Dictionary = raw
		var conditions: Array = band.conditions
		if not _all_hold(conditions, state, game, facts):
			continue
		var winner := str(band.get("winner", "draw"))
		if winner in ["both", "leader"]:
			winner = _vp_leader(ledger)
			if winner == "":
				continue
		return {"winner": winner, "level": str(band.get("level", "draw")),
			"reason": str(band.get("label", ""))}
	return {}


static func _uses_vp_ledger(bands: Array) -> bool:
	for raw: Variant in bands:
		if not raw is Dictionary:
			continue
		var conditions: Variant = (raw as Dictionary).get("conditions", [])
		if not conditions is Array:
			continue
		for raw_cond: Variant in conditions:
			if raw_cond is Dictionary and str((raw_cond as Dictionary).get("type", "")) == "vp_net":
				return true
	return false


static func _vp_leader(ledger: Dictionary) -> String:
	var axis := int(ledger.get("axis", 0))
	var soviet := int(ledger.get("soviet", 0))
	if axis > soviet:
		return "axis"
	if soviet > axis:
		return "soviet"
	return ""


static func _all_hold(conditions: Array, state: Dictionary, game: Dictionary, context: Dictionary) -> bool:
	for raw: Variant in conditions:
		if not raw is Dictionary:
			return false
		if not _holds(raw, state, game, context):
			return false
	return true


static func _holds(condition: Dictionary, state: Dictionary, game: Dictionary, context: Dictionary) -> bool:
	match str(condition.get("type", "")):
		"always":
			return true
		"control":
			return _control_holds(condition, state)
		"trace_within":
			return _trace_within_holds(condition, state, game, context)
		"presence":
			return _presence_holds(condition, state, context)
		"absence":
			return not _presence_holds(condition, state, context)
		"evacuated_re":
			return _evacuated_re(state, context, str(condition.get("side", "axis"))) \
				<= float(condition.get("max", 0.0))
		"vp_net":
			return _vp_net_holds(condition, context)
	return false


static func _vp_net_holds(condition: Dictionary, context: Dictionary) -> bool:
	var ledger: Variant = context.get("vpLedger", {})
	if not ledger is Dictionary:
		return false
	var axis := int((ledger as Dictionary).get("axis", 0))
	var soviet := int((ledger as Dictionary).get("soviet", 0))
	var min_lead := float(condition.get("min", 1))
	var side := str(condition.get("side", "both"))
	if side in ["both", "any", "leader"]:
		return absf(float(axis - soviet)) >= min_lead
	if side != "axis" and side != "soviet":
		return false
	var own := axis if side == "axis" else soviet
	var other := soviet if side == "axis" else axis
	return float(own - other) >= min_lead


static func _control_holds(condition: Dictionary, state: Dictionary) -> bool:
	var control: Variant = state.get("control", {})
	if not control is Dictionary:
		return false
	var side := str(condition.get("side", ""))
	var mode := str(condition.get("mode", "all"))
	for raw_hex: Variant in (condition.get("hexes", []) as Array):
		var hex := MapData.normalize_hex(str(raw_hex))
		var held := hex != "" and str((control as Dictionary).get(hex, "")) == side
		if mode == "any" and held:
			return true
		if mode != "any" and not held:
			return false
	return mode != "any"


static func _trace_within_holds(condition: Dictionary, state: Dictionary, game: Dictionary,
		context: Dictionary) -> bool:
	var anchor := MapData.normalize_hex(str(condition.get("from", "")))
	var radius := int(condition.get("radius", 0))
	var side := str(condition.get("side", ""))
	var need_attack := bool(condition.get("attackCapable", false))
	if anchor == "" or radius <= 0:
		return false
	var candidate: Array = []
	for raw_id: Variant in (state.get("units", {}) as Dictionary):
		var piece: Variant = (state.get("units", {}) as Dictionary)[raw_id]
		if not piece is Dictionary or str((piece as Dictionary).get("side", "")) != side:
			continue
		var unit: Dictionary = piece
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if hex == "" or not _on_map(context, hex):
			continue
		if need_attack and not bool(unit.get("attackCapable", false)):
			continue
		if _distance(context, hex, anchor) > radius:
			continue
		candidate.append(hex)
	if candidate.is_empty():
		return false
	var provider: Variant = context.get("network_for", null)
	if not provider is Callable or not (provider as Callable).is_valid():
		return false
	var network: Variant = (provider as Callable).call(side)
	if network == null:
		return false
	## 「处于追溯补给」指对**本方**补给源/HQ 的追溯（§12.6）；锚点格只规定 N 格半径，
	## 不当作补给源，也不因锚点格被敌方占领而失效。
	for hex: String in candidate:
		if network.has_trace(hex, "wheel"):
			return true
	return false


static func _presence_holds(condition: Dictionary, state: Dictionary, context: Dictionary) -> bool:
	var side := str(condition.get("side", ""))
	var need_combat := bool(condition.get("combat", true))
	for raw_id: Variant in (state.get("units", {}) as Dictionary):
		var piece: Variant = (state.get("units", {}) as Dictionary)[raw_id]
		if not piece is Dictionary or str((piece as Dictionary).get("side", "")) != side:
			continue
		var unit: Dictionary = piece
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if hex == "" or not _on_map(context, hex):
			continue
		if need_combat and not bool(unit.get("combat", false)):
			continue
		return true
	return false


## 撤离 RE：地图外盒（Romania / Constanta）内该方地面单位的 RE 合计。
static func _evacuated_re(state: Dictionary, _context: Dictionary, side: String) -> float:
	var off_map: Variant = state.get("offMap", {})
	if not off_map is Dictionary:
		return 0.0
	var total := 0.0
	for raw_box: Variant in (off_map as Dictionary):
		var box := str(raw_box).to_lower()
		var evacuation := false
		for key: String in EVACUATION_BOX_KEYS:
			if box.contains(key):
				evacuation = true
				break
		if not evacuation:
			continue
		for raw_piece: Variant in ((off_map as Dictionary)[raw_box] as Array):
			if raw_piece is Dictionary and str((raw_piece as Dictionary).get("side", "")) == side \
					and bool((raw_piece as Dictionary).get("combat", false)):
				total += float((raw_piece as Dictionary).get("printedRe", 0.0))
	return total


static func _on_map(context: Dictionary, hex: String) -> bool:
	var probe: Variant = context.get("on_map", null)
	if probe is Callable and (probe as Callable).is_valid():
		return bool((probe as Callable).call(hex))
	return true


static func _distance(context: Dictionary, a: String, b: String) -> int:
	var measure: Variant = context.get("distance", null)
	if measure is Callable and (measure as Callable).is_valid():
		return int((measure as Callable).call(a, b))
	return 0


## 克里米亚剧本胜负的 VP 台账（数据来自 data.json `objectives.vpSources`，不写死剧本号）：
##   port   双方按“此时控制该港口格的所属方”各得 points（剧本 points 即港口未受损等级）
##   fort   指定方每控制一个位于 eligible_hexes 内、开局即在场的 Hedgehog 格得 points
##   naval  指定方战列舰受损得 points、击沉（已不在图、在死人堆/被消灭）得 sunk_points
static func vp_ledger(state: Dictionary, game: Dictionary) -> Dictionary:
	var ledger := {"axis": 0, "soviet": 0}
	var objectives: Dictionary = objectives_for(game, state)
	if objectives.is_empty():
		return ledger
	var sources: Variant = objectives.get("vpSources", [])
	if not sources is Array:
		return ledger
	var control: Variant = state.get("control", {})
	if not control is Dictionary:
		control = {}
	var hedgehogs: Variant = state.get("hedgehogs", {})
	if not hedgehogs is Dictionary:
		hedgehogs = {}
	var units: Variant = state.get("units", {})
	if not units is Dictionary:
		units = {}
	for raw: Variant in (sources as Array):
		if not raw is Dictionary:
			continue
		var source: Dictionary = raw
		match str(source.get("type", "")):
			"port":
				var hex := _port_hex(source)
				var holder := str((control as Dictionary).get(hex, ""))
				if ledger.has(holder):
					ledger[holder] += int(source.get("points", 0))
			"fort":
				var side := str(source.get("side", ""))
				if not ledger.has(side):
					continue
				for raw_hex: Variant in (source.get("eligible_hexes", []) as Array):
					var cell := MapData.normalize_hex(str(raw_hex))
					if cell != "" and (hedgehogs as Dictionary).has(cell) \
							and str((control as Dictionary).get(cell, "")) == side:
						ledger[side] += int(source.get("points", 0))
			"naval":
				var side := str(source.get("side", ""))
				var target := str(source.get("target", ""))
				if not ledger.has(side) or target == "":
					continue
				var found := false
				for raw_id: Variant in (units as Dictionary):
					var piece: Variant = (units as Dictionary)[raw_id]
					if not piece is Dictionary or str((piece as Dictionary).get("ref", "")) != target:
						continue
					found = true
					if _unit_damaged(piece as Dictionary):
						ledger[side] += int(source.get("points", 0))
				if not found and _in_dead_pile(state, target):
					ledger[side] += int(source.get("sunk_points", source.get("points", 0)))
	return ledger


static func _port_hex(source: Dictionary) -> String:
	var desc := str(source.get("desc", ""))
	var open := desc.find("(")
	var close := desc.find(")", open + 1)
	if open < 0 or close <= open:
		return ""
	return MapData.normalize_hex(desc.substr(open + 1, close - open - 1))


static func _unit_damaged(unit: Dictionary) -> bool:
	if bool(unit.get("vpExempt", false)):
		return false
	if bool(unit.get("reduced", false)) or int(unit.get("stepsLost", 0)) > 0:
		return true
	var max_steps := int(unit.get("maxSteps", unit.get("printedSteps", 0)))
	return max_steps > 0 and unit.has("steps") and int(unit.get("steps", max_steps)) < max_steps


static func _in_dead_pile(state: Dictionary, target: String) -> bool:
	var dead: Variant = state.get("deadPile", [])
	if dead is Array:
		for raw: Variant in (dead as Array):
			if raw is Dictionary and str((raw as Dictionary).get("ref", "")) == target:
				return true
	if dead is Dictionary:
		for raw_key: Variant in (dead as Dictionary):
			var entry: Variant = (dead as Dictionary)[raw_key]
			if entry is Dictionary and str((entry as Dictionary).get("ref", "")) == target:
				return true
	return false
