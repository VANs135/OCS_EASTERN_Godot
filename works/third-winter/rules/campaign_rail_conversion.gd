extends RefCounted

## 剧本 01 铁路工兵 13.3f-B 整格换轨（TS campaign-rail-conversion.ts）。
##
## 换轨按“进入的铁路格”整格改所有相邻铁路边，不按选定子集；分边改写会在同一
## 分界留下两个假端头。这里只做纯规则与拒绝原因，单位是否具备 rail_repair
## 由 is_repair_unit 单独判定，回合计数/MA 由调用方提供。

const CampaignRail := preload("res://works/third-winter/rules/campaign_rail.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const SeriesRailConversion := preload("res://scripts/rules/series/rail_conversion.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")


## OCS 13.3f-B / 5.10e：判定在通规 rail_conversion.gd；本文件只把剧本事实接上。
static func refusal(mode: Dictionary, current_ma: float, converted: int, raw_enemy_zoc: bool,
		used_newly_converted: bool) -> String:
	return SeriesRailConversion.refusal(mode, current_ma, converted, raw_enemy_zoc, used_newly_converted)


static func is_repair_unit(unit: Dictionary) -> bool:
	return SeriesRailConversion.is_repair_unit(unit)


## 成功返回 {ok:true, ledger, changed, gauge}；失败返回 {ok:false, reason, hex}。
static func plan(graph: Dictionary, ledger: Dictionary, hex: String, side: String, connections: Array,
		mode: Dictionary, current_ma: float, converted: int, raw_enemy_zoc: bool,
		used_newly_converted := false) -> Dictionary:
	var reason := refusal(mode, current_ma, converted, raw_enemy_zoc, used_newly_converted)
	if reason != "":
		return {"ok": false, "reason": reason, "hex": hex}

	var rail_edges := []
	for to: String in graph.get("neighbors", {}).get(hex, []):
		var edge := CampaignRail.edge(graph, ledger, hex, to)
		if not edge.is_empty():
			rail_edges.append({"to": to, "gauge": str(edge.gauge)})
	if rail_edges.is_empty():
		return {"ok": false, "reason": "rail-edge-not-convertible", "hex": hex}
	for connection: String in connections:
		var found := false
		for item: Dictionary in rail_edges:
			if str(item.get("to", "")) == connection:
				found = true
				break
		if not found:
			return {"ok": false, "reason": "rail-edge-not-convertible", "hex": hex}

	var gauge := CampaignRail.side_gauge(side)
	var edges: Dictionary = ledger.duplicate()
	var changed := []
	for item: Dictionary in rail_edges:
		if str(item.get("gauge", "")) == gauge:
			continue
		var to := str(item.get("to", ""))
		edges[TerrainCost.edge_key(hex, to)] = gauge
		changed.append(to)
	if changed.is_empty():
		return {"ok": false, "reason": "rail-edge-not-convertible", "hex": hex}
	changed.sort()
	return {"ok": true, "hex": hex, "ledger": edges, "changed": changed, "gauge": gauge}


## 13.3f-B / 13.3g：铁路修理单位进入 path 中的铁路格后，逐格尝试整格换轨。
## 不阻断移动本身：不符合条件（敌 ZOC、非战斗面、超过 4 格/MA、本阶段已换过）的格静默跳过。
## `profile` 取 CampaignMovement.movement_profile(unit, data)；`used_newly_converted` 由调用方给出
## 可能因铁路移动刚换过轨的格（13.3g-A 不得接力）。
static func convert_entered(state: Dictionary, actor: String, unit_id: String, path: Array,
		profile: Dictionary, data: Dictionary, used_newly_converted_hexes: Array = []) -> void:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or not is_repair_unit(unit):
		return
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	if graph.is_empty():
		return
	var progress_value: Variant = state.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary else {"moved": [], "zocNegated": []}
	var counts_value: Variant = progress.get("railConversions")
	var counts: Dictionary = counts_value if counts_value is Dictionary else {}
	var done_value: Variant = progress.get("railConvertedHexes")
	var done_hexes: Array = (done_value if done_value is Array else []).duplicate()
	var overlay_value: Variant = state.get("railGauge")
	var overlay: Dictionary = overlay_value if overlay_value is Dictionary else {}
	var mode := {"face": str(profile.get("face", "")),
		"marker": "dg" if unit.get("disorganized", false) == true else ""}
	var current_ma := float(profile.get("allowance", 0.0))
	var facts: Dictionary = CampaignSupply.facts(data, actor, units,
		state.get("opening", {}).get("hexControl", {}))
	var enemy_zoc: Array = facts.get("enemyZoc", [])
	var converted := int(counts.get(unit_id, 0))
	for raw_hex: Variant in path:
		var hex := str(raw_hex)
		if hex == "" or hex.begins_with("off:"):
			continue
		var ledger := CampaignRail.ledger(graph, overlay)
		var used_newly_converted := done_hexes.has(hex) or used_newly_converted_hexes.has(hex)
		var plan := plan(graph, ledger, hex, actor, [], mode, current_ma, converted,
			enemy_zoc.has(hex), used_newly_converted)
		if not bool(plan.get("ok", false)):
			continue
		var gauge := str(plan.get("gauge", ""))
		for raw_to: Variant in plan.get("changed", []):
			var to := str(raw_to)
			overlay[TerrainCost.edge_key(hex, to)] = gauge
		converted += 1
		if not done_hexes.has(hex):
			done_hexes.append(hex)
	if converted > int(counts.get(unit_id, 0)):
		counts[unit_id] = converted
		progress["railConversions"] = counts
		progress["railConvertedHexes"] = done_hexes
		state["railGauge"] = overlay
		state["groundMovement"] = progress
