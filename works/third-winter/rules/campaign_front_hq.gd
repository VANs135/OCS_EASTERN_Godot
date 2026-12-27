extends RefCounted

## TTW SR §3.3a-D — 方面军 HQ 不可消灭；敌战斗单位进入其格或失去苏军轨距
## 铁路线时，位移到 5 格或更远的合法格，并将该格补给一并带走。
##
## “合法格”按 3.3d-A/B：是苏军轨距铁路格、能沿铁路接回苏军补给源，
## 且没有敌战斗单位/未抵消敌 ZOC。这里用 Supply 网络的
## `has_connected_unload_site` 判定铁路连通；方面军 HQ 自身所在格按
## 3.3a-B 视为可卸车格。
##
## 断铁检查只在移动动作后跑一次，避免每个阶段收口都重建补给网。

const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const SupplyPosition := preload("res://works/third-winter/rules/supply_position.gd")

const DISPLACE_MIN := 5
const DISPLACE_MAX := 24


static func enforce(state: Dictionary, data: Dictionary) -> void:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if units.is_empty():
		return
	var enemy_zoc := {}
	for hex: Variant in SupplyPosition.enemy_zoc(units, "soviet", data):
		enemy_zoc[str(hex)] = true
	# 补给网络一次构建就够：位移 BFS 会对几十上百个候选格查铁路连通，逐格重建
	# network_for 会让一次移动动作卡到数分钟。
	var network: Variant = null
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("kind", "")) != "hq" \
				or str(unit.get("hqKind", "")) != "front" or str(unit.get("hex", "")) == "" \
				or bool(unit.get("deadPile", false)):
			continue
		var origin := str(unit.get("hex", ""))
		var must_move := _enemy_combat_at(units, origin)
		if not must_move:
			if network == null:
				network = CampaignSupply.network_for(state, data, "soviet")
			must_move = not _rail_ok_with(network, origin)
		if not must_move:
			continue
		if network == null:
			network = CampaignSupply.network_for(state, data, "soviet")
		var target := _displacement_hex(state, data, origin, enemy_zoc, network)
		if target == "":
			# 规则要求“位移到能占据的格”；没有合法格时保持原位，不销毁。
			continue
		_move_dump(state, origin, target)
		unit["hex"] = target
		var log: Array = (state.get("frontHqDisplacements", []) as Array).duplicate(true)
		log.append({"unit": str(raw_id), "from": origin, "to": target,
			"turn": int(state.get("turn", 1))})
		state["frontHqDisplacements"] = log
		network = null


static func _enemy_combat_at(units: Dictionary, hex: String) -> bool:
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("hex", "")) == hex and str(unit.get("side", "")) == "axis" \
				and unit.get("combat") == true:
			return true
	return false


static func rail_ok(state: Dictionary, data: Dictionary, hex: String) -> bool:
	return _rail_ok_with(CampaignSupply.network_for(state, data, "soviet"), hex)


static func _rail_ok_with(network: Variant, hex: String) -> bool:
	if network == null or not network.has_method("has_connected_rail"):
		return false
	return bool(network.has_connected_rail(hex))


static func _displacement_hex(state: Dictionary, data: Dictionary, origin: String,
		enemy_zoc: Dictionary, network: Variant = null) -> String:
	if network == null:
		network = CampaignSupply.network_for(state, data, "soviet")
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var frontier := [[origin]]
	var seen := {origin: true}
	for _step in DISPLACE_MAX:
		var next_frontier := []
		for path: Array in frontier:
			var at := str(path[path.size() - 1])
			for raw: Variant in neighbors.get(at, []):
				var to := str(raw)
				if seen.has(to):
					continue
				seen[to] = true
				var candidate: Array = path.duplicate()
				candidate.append(to)
				var distance := candidate.size() - 1
				if distance < DISPLACE_MIN:
					next_frontier.append(candidate)
					continue
				if _enemy_combat_at(units, to) or enemy_zoc.has(to):
					continue
				if _rail_ok_with(network, to):
					return to
				next_frontier.append(candidate)
		frontier = next_frontier
		if frontier.is_empty():
			break
	return ""


## 方面军 HQ 格内的补给随 HQ 一起移动；先扣旧格再入新格，保持具象账与
## 地图投影同源。
static func _move_dump(state: Dictionary, from_hex: String, to_hex: String) -> void:
	var dumps: Dictionary = state.get("supplyDumps", {})
	var by_hex: Dictionary = dumps.get("soviet", {})
	var tokens := int(by_hex.get(from_hex, 0))
	if tokens <= 0:
		return
	if not CampaignSupply.debit_dump(state, "soviet", from_hex, tokens):
		return
	CampaignSupply.credit_dump(state, "soviet", to_hex, tokens)
