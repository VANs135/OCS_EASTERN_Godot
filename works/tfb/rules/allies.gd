extends RefCounted

## TFB §2.5a/b：立陶宛边境单位激活与匈牙利地面/空军地理限制。
## 限制区 = C/D 图第 27 行以北（行号 > 27）+ D 图第聂伯河（D11.27 至 D7.1）以东。
## 河东按地图真实 major river 格边与洪泛判定，不用格中心直线弦。
## 匈牙利地面单位不得进入限制区；匈牙利空军基地与任务格均须留在限制区内（巡逻区可越出）。
const VILNIUS := "A35.22"
const DNEPR_NORTH := "D11.27"
const DNEPR_EAST_REF := "D12.27"
const NORTH_ROW_GT := 27


static func nation_of(unit: Dictionary, profile: Dictionary) -> String:
	var raw := str(profile.get("nation", unit.get("nation", ""))).strip_edges().to_lower()
	if raw == "hungarian":
		return "hun"
	return raw


static func is_hungarian(unit: Dictionary, profile: Dictionary) -> bool:
	return nation_of(unit, profile) == "hun"


static func is_ground(unit: Dictionary, profile: Dictionary) -> bool:
	if str(unit.get("kind", "")) == "aircraft":
		return false
	var category := str(profile.get("combat_category", "")).to_lower()
	if category in ["air", "aircraft", "air unit", "air_unit"]:
		return false
	return true


static func is_lithuanian_border(unit: Dictionary, profile: Dictionary) -> bool:
	if nation_of(unit, profile) not in ["lith", "lithuanian"]:
		return false
	var text := ("%s %s %s" % [str(unit.get("ref", "")), str(profile.get("name", "")),
		str(profile.get("type", ""))]).to_lower()
	return text.contains("border")


## 供开局与增援落位使用：匈牙利地面单位不得被放进限制区。
static func placement_refusal(unit: Dictionary, profile: Dictionary, hex: String,
		restricted: Dictionary) -> bool:
	return is_hungarian(unit, profile) and is_ground(unit, profile) and restricted.has(hex)


## 普通地面移动入口校验：匈牙利限制区/邻接苏战斗单位、立陶宛边境未激活。
static func entry_refusal(state: Dictionary, unit: Dictionary, hex: String, profile: Dictionary,
		board: Dictionary, restricted: Dictionary, profile_of: Callable) -> bool:
	if str(unit.get("side", "")) != "axis":
		return false
	if is_hungarian(unit, profile) and is_ground(unit, profile):
		if restricted.has(hex):
			return true
		if adjacent_to_soviet_combat(state, hex, board.neighbors, profile_of):
			return true
	if is_lithuanian_border(unit, profile) and lithuanian_move_refusal(state, unit):
		return true
	return false


## §2.5b：匈牙利地面单位不得主动移到苏军战斗单位（任意战斗单位，不要求可攻击）相邻格。
static func adjacent_to_soviet_combat(state: Dictionary, hex: String, neighbors: Dictionary,
		profile_of: Callable) -> bool:
	var units: Variant = state.get("units", {})
	if not units is Dictionary:
		return false
	var hostile_hexes := {}
	for raw_unit: Variant in (units as Dictionary).values():
		if not raw_unit is Dictionary:
			continue
		var other: Dictionary = raw_unit
		if str(other.get("side", "")) != "soviet" or str(other.get("hex", "")) == "":
			continue
		if not bool(other.get("combat", false)):
			continue
		hostile_hexes[str(other.hex)] = true
	if hostile_hexes.is_empty():
		return false
	for raw_neighbor: Variant in neighbors.get(hex, []):
		if hostile_hexes.has(str(raw_neighbor)):
			return true
	return false


## §2.5a：未激活立陶宛边境单位不得离开初设格；已激活或身不在初设格不拦。
static func lithuanian_move_refusal(state: Dictionary, unit: Dictionary) -> bool:
	if lithuanian_activated(state, unit):
		return false
	var setup: Variant = state.get("lithuanianSetup", {})
	if not setup is Dictionary:
		return false
	var origin := str((setup as Dictionary).get(str(unit.get("id", "")), ""))
	return origin != "" and str(unit.get("hex", "")) == origin


static func lithuanian_activated(state: Dictionary, unit: Dictionary) -> bool:
	var raw: Variant = state.get("lithuanianActivation", {})
	if not raw is Dictionary:
		return false
	var activation: Dictionary = raw
	if activation.get("all", false) == true:
		return true
	var units: Variant = activation.get("units", {})
	return units is Dictionary and (units as Dictionary).get(str(unit.get("id", "")), false) == true


static func ensure_lithuanian_state(state: Dictionary) -> void:
	if not state.get("lithuanianSetup") is Dictionary:
		state["lithuanianSetup"] = {}
	if not state.get("lithuanianActivation") is Dictionary:
		state["lithuanianActivation"] = {"all": false, "units": {}}
	elif not (state["lithuanianActivation"] as Dictionary).get("units") is Dictionary:
		(state["lithuanianActivation"] as Dictionary)["units"] = {}


## 记录初设格并立即检查是否已进入苏军 5 格触发范围。
static func prepare_lithuanian_state(state: Dictionary, board: Dictionary, profile_of: Callable) -> void:
	ensure_lithuanian_state(state)
	var setup: Dictionary = state["lithuanianSetup"]
	var units: Variant = state.get("units", {})
	if units is Dictionary:
		for raw_id: Variant in units:
			var unit: Variant = (units as Dictionary)[raw_id]
			if not unit is Dictionary:
				continue
			var piece: Dictionary = unit
			var profile: Dictionary = profile_of.call(piece)
			if not is_lithuanian_border(piece, profile):
				continue
			var id := str(piece.get("id", raw_id))
			if not setup.has(id) and str(piece.get("hex", "")) != "":
				setup[id] = str(piece.hex)
	refresh_lithuanian_activation(state, board)


## 每次成功后刷新：苏军进入某边境单位初设格 5 格内 → 该单位激活；
## 进入 Vilnius 5 格内 → 全部立陶宛单位激活。已激活状态持久保留，不因苏军离开回退。
static func refresh_lithuanian_activation(state: Dictionary, board: Dictionary) -> void:
	ensure_lithuanian_state(state)
	var activation: Dictionary = state["lithuanianActivation"]
	if activation.get("all", false) == true:
		return
	var setup: Dictionary = state.get("lithuanianSetup", {}) if state.get("lithuanianSetup") is Dictionary else {}
	if setup.is_empty():
		return
	var soviet_hexes := _soviet_unit_hexes(state, board)
	if soviet_hexes.is_empty():
		return
	var vilnius := _find_address(board, VILNIUS)
	if vilnius != "" and _any_soviet_within(board, vilnius, soviet_hexes, 5):
		activation["all"] = true
		return
	var units: Dictionary = activation.units
	for raw_id: Variant in setup:
		var id := str(raw_id)
		if units.get(id, false) == true:
			continue
		var origin := str(setup[raw_id])
		if origin != "" and _any_soviet_within(board, origin, soviet_hexes, 5):
			units[id] = true


static func _soviet_unit_hexes(state: Dictionary, board: Dictionary) -> Dictionary:
	var seen := {}
	for key: String in ["units", "aircraft"]:
		var pieces: Variant = state.get(key, {})
		var rows: Array = []
		if pieces is Dictionary:
			rows = (pieces as Dictionary).values()
		elif pieces is Array:
			rows = pieces
		for raw: Variant in rows:
			if not raw is Dictionary:
				continue
			var piece: Dictionary = raw
			if str(piece.get("side", "")) != "soviet":
				continue
			var hex := str(piece.get("hex", ""))
			if hex != "" and board.hexes.has(hex):
				seen[hex] = true
	return seen


static func _any_soviet_within(board: Dictionary, center: String, soviet_hexes: Dictionary,
		limit: int) -> bool:
	if soviet_hexes.has(center):
		return true
	var seen := {center: 0}
	var queue: Array = [center]
	var index := 0
	while index < queue.size():
		var current := str(queue[index])
		index += 1
		var depth := int(seen[current])
		if depth >= limit:
			continue
		for raw_next: Variant in board.neighbors.get(current, []):
			var next := str(raw_next)
			if seen.has(next):
				continue
			if soviet_hexes.has(next):
				return true
			seen[next] = depth + 1
			queue.append(next)
	return false


## 匈牙利空军：基地与任务格均须在限制区内（§2.5b；巡逻区可越出）。
static func hungarian_air_facts(details: Dictionary, state_for_actions: Dictionary,
		definitions: Dictionary, restricted: Dictionary) -> Dictionary:
	var has_hungarian := false
	var base_inside := true
	for raw_id: Variant in details.get("aircraftIds", []):
		var plane: Dictionary = {}
		var units: Variant = state_for_actions.get("units", {})
		if units is Dictionary and (units as Dictionary).get(str(raw_id), null) is Dictionary:
			plane = (units as Dictionary)[str(raw_id)]
		var def: Dictionary = definitions.get(str(plane.get("definitionId", "")), {})
		if not is_hungarian(plane, def):
			continue
		has_hungarian = true
		var base := str(plane.get("hex", plane.get("base", "")))
		if base == "" or not restricted.has(base):
			base_inside = false
	if not has_hungarian:
		return {}
	var target := str(details.get("target", ""))
	var target_inside := target != "" and restricted.has(target)
	return {"nation": "hungarian", "baseInRestrictionArea": base_inside,
		"targetInRestrictionArea": target_inside}


## 全图缓存：限制区格集合（C/D 图行号 > 27；D 图第聂伯河以东）。
static func hungarian_restricted_hexes(board: Dictionary) -> Dictionary:
	var result := {}
	if not board.get("hexes") is Dictionary:
		return result
	var addresses := {}
	var d_hexes := {}
	for raw_key: Variant in (board["hexes"] as Dictionary):
		var hex := str(raw_key)
		var addr := _tfb_address(board, hex)
		if addr.is_empty():
			continue
		addresses[hex] = addr
		if str(addr.panel) == "D":
			d_hexes[hex] = addr
	var east_bank := _dnepr_east_bank(board, d_hexes)
	for raw_key: Variant in addresses:
		var hex := str(raw_key)
		var addr: Dictionary = addresses[raw_key]
		var panel := str(addr.panel)
		var row := int(addr.row)
		if panel in ["C", "D"] and row > NORTH_ROW_GT:
			result[hex] = true
		elif panel == "D" and east_bank.has(hex):
			result[hex] = true
	return result


## 从地图真实河岸格边求第聂伯河东岸：先取 D 图内含 D11.27|D12.27 的 major river 连通格边组，
## 再从 D12.27 做不跨越这些河边的洪泛。独立板与联动板均按 TFB 原图地址工作。
static func _dnepr_east_bank(board: Dictionary, d_hexes: Dictionary) -> Dictionary:
	var east := {}
	if d_hexes.is_empty() or not board.get("edges") is Dictionary:
		return east
	var north := _find_address(board, DNEPR_NORTH)
	var east_ref := _find_address(board, DNEPR_EAST_REF)
	if north == "" or east_ref == "" or not d_hexes.has(north) or not d_hexes.has(east_ref):
		return east
	var edges: Dictionary = board["edges"]
	var seed: Variant = edges.get(_edge_key(north, east_ref), null)
	if not seed is Dictionary or str((seed as Dictionary).get("river_class", "")) != "major":
		return east
	var river_adj := {}
	for raw_edge: Variant in edges.values():
		if not raw_edge is Dictionary:
			continue
		var edge: Dictionary = raw_edge
		if str(edge.get("river_class", "")) != "major":
			continue
		var a := str(edge.get("hex_a", ""))
		var b := str(edge.get("hex_b", ""))
		if not d_hexes.has(a) or not d_hexes.has(b):
			continue
		if not river_adj.has(a):
			river_adj[a] = []
		if not river_adj.has(b):
			river_adj[b] = []
		(river_adj[a] as Array).append(b)
		(river_adj[b] as Array).append(a)
	var blocked := {}
	var river_seen := {north: true, east_ref: true}
	var river_queue: Array = [north, east_ref]
	var index := 0
	while index < river_queue.size():
		var current := str(river_queue[index])
		index += 1
		for raw_next: Variant in river_adj.get(current, []):
			var next := str(raw_next)
			blocked[_edge_key(current, next)] = true
			if not river_seen.has(next):
				river_seen[next] = true
				river_queue.append(next)
	if blocked.is_empty():
		return east
	var neighbors: Variant = board.get("neighbors", {})
	if not neighbors is Dictionary:
		return east
	east[east_ref] = true
	var queue: Array = [east_ref]
	index = 0
	while index < queue.size():
		var current := str(queue[index])
		index += 1
		for raw_next: Variant in (neighbors as Dictionary).get(current, []):
			var next := str(raw_next)
			if not d_hexes.has(next) or east.has(next):
				continue
			if blocked.has(_edge_key(current, next)):
				continue
			east[next] = true
			queue.append(next)
	return east


static func _edge_key(from: String, to: String) -> String:
	if from < to:
		return from + "|" + to
	return to + "|" + from


## 取某世界格在 TFB 原图上的图幅/列/行。联动板优先读 sources 中的 tfb 地址。
static func _tfb_address(board: Dictionary, hex: String) -> Dictionary:
	var rows: Variant = board.get("hexes", {})
	if not rows is Dictionary or not (rows as Dictionary).get(hex, null) is Dictionary:
		return {}
	var row: Dictionary = (rows as Dictionary)[hex]
	var sources: Variant = row.get("sources", null)
	if sources is Array:
		for raw_source: Variant in sources:
			if raw_source is Dictionary and str((raw_source as Dictionary).get("work", "")) == "tfb":
				var parsed := _parse_printed(str((raw_source as Dictionary).get("hex", "")))
				if not parsed.is_empty():
					return parsed
	if row.has("panel") and row.has("col") and row.has("row"):
		return {"panel": str(row.panel).to_upper(), "col": int(row.col), "row": int(row.row),
			"printed": "%s%d.%d" % [str(row.panel).to_upper(), int(row.col), int(row.row)]}
	return _parse_printed(hex)


static func _find_address(board: Dictionary, printed: String) -> String:
	var target := _canonical(printed)
	if target == "":
		return ""
	var rows: Variant = board.get("hexes", {})
	if not rows is Dictionary:
		return ""
	if (rows as Dictionary).has(target):
		return target
	for raw_key: Variant in (rows as Dictionary):
		var key := str(raw_key)
		var addr := _tfb_address(board, key)
		if not addr.is_empty() and _canonical(str(addr.printed)) == target:
			return key
	return ""


static func _parse_printed(value: String) -> Dictionary:
	var text := value.strip_edges().to_upper()
	var dot := text.find(".")
	if dot < 2:
		return {}
	var panel := text.substr(0, 1)
	var col_text := text.substr(1, dot - 1)
	var row_text := text.substr(dot + 1)
	if panel < "A" or panel > "Z" or not col_text.is_valid_int() or not row_text.is_valid_int():
		return {}
	var col := int(col_text)
	var row := int(row_text)
	if col < 1 or row < 0:
		return {}
	return {"panel": panel, "col": col, "row": row,
		"printed": "%s%d.%d" % [panel, col, row]}


static func _canonical(value: String) -> String:
	var parsed := _parse_printed(value)
	return str(parsed.get("printed", ""))