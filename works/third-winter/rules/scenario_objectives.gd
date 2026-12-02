extends RefCounted

## TTW 剧本手册 p.62–64：指定城市的首次解放、终局归属及具名编队战损计分。
## 计分单位与阈值由数据包提供。战损取共用战斗及补给结算产生的销毁记录。

const HexControl := preload("res://scripts/rules/series/hex_control.gd")


static func prepare_control(state: Dictionary, data: Dictionary) -> void:
	var setup: Dictionary = data.get("setup", {})
	var config: Dictionary = setup.get("objectives", {})
	var hex := str(setup.get("kirovogradHex", ""))
	if config.is_empty() or hex == "":
		return
	var control: Dictionary = state.opening.get("hexControl", {})
	if control.is_empty():
		var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
		var settlements := HexControl.settlements(graph)
		var units: Dictionary = state.opening.get("units", {})
		control = HexControl.overlay(HexControl.seed(graph, units, settlements.keys(), {}), units, settlements)
		control[hex] = str(config.get("initialController", ""))
		state.opening["hexControl"] = control
	elif not control.has(hex):
		control[hex] = str(config.get("initialController", ""))
		state.opening["hexControl"] = control
	record_liberation(state, data)


static func record_liberation(state: Dictionary, data: Dictionary) -> void:
	var setup: Dictionary = data.get("setup", {})
	var config: Dictionary = setup.get("objectives", {})
	if config.is_empty():
		return
	var hex := str(setup.get("kirovogradHex", ""))
	var side := str(config.get("liberatingSide", ""))
	var control: Dictionary = state.opening.get("hexControl", {})
	if control.get(hex) == side:
		state["liberatedObjective"] = true


static func finish_game(state: Dictionary, data: Dictionary) -> Dictionary:
	var setup: Dictionary = data.get("setup", {})
	var config: Dictionary = setup.get("objectives", {})
	record_liberation(state, data)
	var city := str(setup.get("kirovogradHex", ""))
	var liberation := int(config.get("liberationPoints", 0)) if state.get("liberatedObjective") == true else 0
	var control: Dictionary = state.opening.get("hexControl", {})
	var end_control := int(config.get("endControlPoints", 0)) if control.get(city) == config.get("liberatingSide") else 0
	var axis_formation := 0
	var axis_hq := 0
	var soviet_formation := 0
	var axis_defs: Array = config.get("axisFormationDefinitions", [])
	var soviet_defs: Array = config.get("sovietFormationDefinitions", [])
	var casualties: Array = state.get("destroyedUnits", []).duplicate()
	for id: String in state.opening.get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if unit.get("deadPile") == true:
			casualties.append({"id": id, "definition": unit.get("definition"),
				"side": unit.get("side"), "kind": unit.get("kind")})
	var counted := {}
	for loss: Dictionary in casualties:
		var id := str(loss.get("id", ""))
		if id == "" or counted.has(id):
			continue
		counted[id] = true
		var definition := str(loss.get("definition", ""))
		if loss.get("side") == "axis":
			if loss.get("kind") == "hq":
				axis_hq += 1
			elif definition in axis_defs:
				axis_formation += 1
		elif loss.get("side") == "soviet" and definition in soviet_defs:
			soviet_formation += 1
	var hq_points := 1 if axis_hq >= 2 else 0
	var axis_points := floori(float(soviet_formation) / 2.0)
	var soviet_points := liberation + end_control + axis_formation + hq_points
	var vp := soviet_points - axis_points
	var winner := "axis"
	var degree := "major"
	for level: Dictionary in config.get("levels", []):
		if vp >= int(level.minVp):
			winner = str(level.side)
			degree = str(level.degree)
	state["victory"] = {"winner": winner, "degree": degree, "reason": "turn-limit",
		"turn": int(state.get("turn", 1)), "vp": vp, "axisVp": axis_points, "sovietVp": soviet_points,
		"breakdown": {"liberation": liberation, "endControl": end_control,
			"axisFormationLosses": axis_formation, "axisHqLosses": axis_hq, "sovietFormationLosses": soviet_formation}}
	state["cursor"] = {"phase": "ended", "reason": "turn-limit", "winner": winner}
	return state
