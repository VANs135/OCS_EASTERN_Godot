extends RefCounted

## TFB §3.7a–d：游击队身份、活跃面、地形判定与反游击辅助。

const Topology := preload("res://scripts/data/board_topology.gd")


static func is_unit(unit: Dictionary, profile: Dictionary = {}) -> bool:
	var ref_text := str(unit.get("ref", "")).to_lower()
	var type_text := str(profile.get("type", "")).to_lower()
	return ref_text.contains("partisan") or type_text.contains("partisan")


## 活跃面为正面（combat）；未激活的游击队背面不得移动或执行活动。
static func active(unit: Dictionary, profile: Dictionary = {}) -> bool:
	if not is_unit(unit, profile):
		return false
	if unit.get("active", true) == false:
		return false
	return str(unit.get("mode", "combat")) == "combat" and unit.get("moveMode", false) != true


## §3.7c：游击队不得进入 Open 地形（多重地形以格主地形为准）。
static func is_open_terrain(cell: Dictionary) -> bool:
	if cell.is_empty():
		return false
	return str(cell.get("terrain", cell.get("movement_terrain", ""))) == "Open"


## §3.7a：游击队只能放在 Light/Heavy Woods 或 Swamp 主地形格。
static func is_deployable_terrain(cell: Dictionary) -> bool:
	if cell.is_empty():
		return false
	var terrain := str(cell.get("terrain", cell.get("movement_terrain", "")))
	return terrain in ["Light Woods", "Heavy Woods", "Swamp"]


## §3.7a/3.7c：含道路（Track/Trail 除外）或铁路线的格不得作为游击队放置/位移落点。
static func hex_has_road_or_rail(board: Dictionary, hex: String) -> bool:
	var neighbors: Array = board.get("neighbors", {}).get(hex, []) \
		if board.get("neighbors", {}) is Dictionary else []
	for raw_neighbor: Variant in neighbors:
		var edge := _edge(board, hex, str(raw_neighbor))
		if bool(edge.get("rail_present", false)):
			return true
		if bool(edge.get("road_present", false)) \
				and str(edge.get("road_subclass", "")) != "Track":
			return true
	return false


## §3.7a：未激活游击队被轴军进入时的位移落点须为无道路/铁路的 Light/Heavy Woods 或
## Swamp，且不含轴军单位、不处于 EZOC。
static func displacement_legal(board: Dictionary, hex: String, axis_hexes: Dictionary,
		axis_zoc: Dictionary) -> bool:
	if hex == "" or axis_hexes.has(hex) or axis_zoc.has(hex):
		return false
	var cell: Variant = board.get("hexes", {}).get(hex, {}) \
		if board.get("hexes", {}) is Dictionary else {}
	if not cell is Dictionary:
		return false
	return is_deployable_terrain(cell) and not hex_has_road_or_rail(board, hex)


## §3.7d：Axis Security / Police 识别（按算子 ref 与类型、名称文字，不依赖 abilities）。
static func is_security_police(unit: Dictionary, profile: Dictionary = {}) -> bool:
	var text := (str(unit.get("ref", "")) + " " + str(profile.get("name", "")) + " "
		+ str(profile.get("type", "")) + " " + str(profile.get("number", ""))).to_lower()
	return text.contains("security") or text.contains("police") or text.contains("polizei") \
		or text.contains("sec ") or text.contains("pol ") or text.contains("-sec") or text.contains("_sec")


## §3.7c：移除游击队可重建相邻的苏联步兵师（Rifle/空降/步兵师，不含骑兵/炮兵/装甲）。
static func is_soviet_infantry_division(unit: Dictionary, profile: Dictionary = {}) -> bool:
	if str(unit.get("side", "")) != "soviet" or is_unit(unit, profile):
		return false
	var kind := str(profile.get("type", ""))
	if kind in ["Rifle Div", "Abn Div"]:
		return true
	# 母库里非近卫/非步兵称号的步兵师（NKVD/爱沙尼亚/立陶宛等）type 为 Div，
	# 炮兵与火箭炮兵师同样写 Div，须按 combat_category 排除。
	return kind == "Div" and str(profile.get("combat_category", "")) in ["inf", "other"]


## §3.7c：扰乱 ZOC 投射地形——Hills / Woods (Major or Minor) / Swamp。
static func is_disruptive_terrain(cell: Dictionary) -> bool:
	if cell.is_empty():
		return false
	var names: Array = []
	var primary := str(cell.get("terrain", ""))
	if primary != "":
		names.append(primary)
	var listed: Variant = cell.get("terrains_present", [])
	if listed is Array:
		names.append_array(listed)
	for raw: Variant in names:
		match str(raw):
			"Hills", "Light Woods", "Heavy Woods", "Woods Major", "Woods Minor", "Woods", "Swamp":
				return true
	return false


## §3.7c：Village / City / Road（非 Track）抵消扰乱 ZOC；需查格内城市地形与任一路边。
static func has_negating_terrain(cell: Dictionary, board: Dictionary, hex: String) -> bool:
	if cell.is_empty():
		return false
	var names: Array = [str(cell.get("terrain", ""))]
	var listed: Variant = cell.get("terrains_present", [])
	if listed is Array:
		names.append_array(listed)
	for raw: Variant in names:
		if str(raw) in ["Village", "City", "Minor City", "Major City"]:
			return true
	if str(cell.get("city", "")) != "" or str(cell.get("city_level", "")) != "":
		return true
	var neighbors: Array = board.get("neighbors", {}).get(hex, []) if board.get("neighbors", {}) is Dictionary else []
	for raw_neighbor: Variant in neighbors:
		var edge := _edge(board, hex, str(raw_neighbor))
		if edge.is_empty():
			continue
		if not bool(edge.get("road_present", false)):
			continue
		if str(edge.get("road_subclass", "")) != "Track":
			return true
	return false


static func _edge(board: Dictionary, from: String, to: String) -> Dictionary:
	var raw: Variant = Topology.edge(board, from, to)
	return raw if raw is Dictionary else {}


## §3.7c：激活游击队仅保持 Combat 或 DG 模式，Front Posture 不适用；始终 Trace/Combat Supply。
static func enforce_state(state: Dictionary, profile_of: Callable) -> void:
	var units: Variant = state.get("units", {})
	if not units is Dictionary:
		return
	for raw_id: Variant in (units as Dictionary):
		var unit: Variant = (units as Dictionary)[raw_id]
		if not unit is Dictionary:
			continue
		var piece: Dictionary = unit
		var profile: Dictionary = profile_of.call(piece) if profile_of.is_valid() else {}
		if not is_unit(piece, profile):
			continue
		piece["mode"] = "combat"
		piece["moveMode"] = false
		piece["reserve"] = false
		piece["strategic"] = false
		piece["stratMode"] = false
		piece.erase("posture")
		piece["combatSupplyFree"] = true
		piece["movementSupported"] = active(piece, profile)