extends RefCounted

## 克里米亚作品层：剧本终局胜负按剧本数据（`objectives.terminal.bands[].conditions`）判定。
## 判据只读剧本数据与已算好的盘面事实，不写作品名、剧本号或专规条款号；条件种类：
##   control       控制（默认全部）指定格的所属方
##   trace_within  本方有攻击能力单位在指定格 N 格内处于追溯补给
##   presence      指定方在地图上有地面战斗单位（`absence` 为同一判据取反）
##   evacuated_re  指定方已撤到地图外（Romania / Constanta）的 RE 总数不超过 max

const Result := preload("res://scripts/core/result.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
const EVACUATION_BOX_KEYS := ["romania", "constantza", "constanta"]


## 剧本没有声明结构化条件时返回空字典，由调用方回落到既有终局口径。
static func bands_for(game: Dictionary) -> Array:
	var scenario: Variant = game.get("scenario", {})
	if not scenario is Dictionary:
		return []
	var objectives: Variant = (scenario as Dictionary).get("objectives", {})
	if not objectives is Dictionary:
		return []
	var terminal: Variant = (objectives as Dictionary).get("terminal", {})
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


static func evaluate(state: Dictionary, game: Dictionary, context: Dictionary) -> Dictionary:
	var bands := bands_for(game)
	if bands.is_empty():
		return {}
	for raw: Variant in bands:
		var band: Dictionary = raw
		var conditions: Array = band.conditions
		if _all_hold(conditions, state, game, context):
			return {"winner": str(band.get("winner", "draw")), "level": str(band.get("level", "draw")),
				"reason": str(band.get("label", ""))}
	return {}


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
	return false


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
