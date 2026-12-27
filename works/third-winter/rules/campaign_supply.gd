extends RefCounted

## 剧本 01 开局补给态势：把 TS dnieperGroundMovementBoard 的 traceSupply 事实
## （边缘补给源、初设控制、HQ 投送、可卸载格、Kessel、Kherson 铁路轮渡、ZOC）
## 接到原生 SupplyTrace 上。只读初设包，不推进回合。
##
## 01 的逐边轨距是 standard/broad；SupplyTrace 已在 rail_can_trace 内归一为阵营。

const SupplyTrace := preload("res://works/third-winter/rules/supply_trace.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const SeriesZoc := preload("res://scripts/rules/series/zoc.gd")
const SeriesHq := preload("res://scripts/rules/series/hq.gd")
const HexControl := preload("res://scripts/rules/series/hex_control.gd")
const WorkRules := preload("res://works/third-winter/rules/work_rules.gd")
const FrontSupply := preload("res://works/third-winter/rules/campaign_front_supply.gd")
const CampaignBridges := preload("res://works/third-winter/rules/campaign_bridges.gd")

const KHERSON_WEST := "D14.3"
const KHERSON_EAST := "D15.3"


## OCS 4.5a：战斗面、有补给、可攻击的地面单位投射 ZOC；DG/预备/战略/移动面不投射。
## 判定属于通规，本层只保留调用点。
static func projects_zoc(unit: Dictionary) -> bool:
	return SeriesZoc.projects_zoc(unit)


## OCS 4.6 / 9.11 团级当量折算：多军力单位每损失 1 点军力，RE 规模减 1；
## 其他战斗单位承受军力损失时视为只有 1 点军力（即整枚消灭），所以这里只做减法。
## 4.6 的营 1/2、连 1/4 都是小数 RE，这里按浮点算，不能先取整（否则 ½ 会变 0）。
## extra_losses 是本阶段新落的损失；返回 0 表示该单位已不再保有 RE（应进 Dead Pile）。
static func current_re(unit: Dictionary, extra_losses := 0) -> float:
	var printed := float(unit.get("printedRe", 0)) if unit.get("printedRe") != null else 0.0
	var base := float(unit.get("currentRe", printed)) if unit.get("currentRe") != null else printed
	return maxf(0.0, base - maxf(0.0, float(extra_losses)))


## TS campaignGroundPosition 的 01 开局快照：敌我战斗格、未抵消敌 ZOC 与可投送 HQ。
## units_override / control_override 让战役层用当前盘面而非初设快照重算。
static func facts(data: Dictionary, side: String, units_override: Variant = null,
		control_override: Variant = null, state_override: Dictionary = {}) -> Dictionary:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var opening: Dictionary = data.get("opening", {})
	var units: Dictionary = units_override if units_override is Dictionary else opening.get("units", {})
	var hex_control: Dictionary = control_override if control_override is Dictionary else opening.get("hexControl", {})
	var neighbors: Dictionary = graph.get("neighbors", {})
	var friendly_combat := {}
	var enemy_combat := {}
	for id: String in units:
		var unit: Dictionary = units[id]
		if unit.get("combat") != true:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		if str(unit.get("side", "")) == side:
			friendly_combat[hex] = true
			continue
		enemy_combat[hex] = true
	var enemy_zoc: Array = SeriesZoc.enemy_zoc(units, side, neighbors)
	var unnegated: Array = SeriesZoc.unnegated(enemy_zoc, friendly_combat)

	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var headquarters := []
	var boundary_headquarters := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side:
			continue
		# TTW 3.5：RVGK 盒里的单位不在盘面，没有投送格，不能当补给源。
		if str(unit.get("hex", "")) == "":
			continue
		var hq: Variant = unit.get("headquarters")
		if not hq is Dictionary:
			continue
		var head: Dictionary = hq
		# 2.3a Kessel HQ 只作轴心的 selfContained 源；苏军不并入普通投送。
		if head.get("kessel") == true and side != "axis":
			continue
		var copy := head.duplicate()
		copy["id"] = id
		copy["hex"] = str(unit.get("hex", ""))
		# 投递距离是印刷值且随面变化，初设缓存只是当前面值，换面后必须重算。
		var printed: Variant = SeriesHq.delivery_range(unit, definitions)
		if printed != null:
			copy["throwRange"] = float(printed)
		if head.get("kessel") == true:
			copy["selfContained"] = true
		# 12.3b-C：战略模式 HQ 不能投送；但 3.3b-E 的 Assigned HQ 边界也约束 draw，
		# 所以另存一份“只供边界判定”的 HQ 事实，不把它并入普通 trace/throw 列表。
		if not SeriesHq.can_throw(unit):
			boundary_headquarters.append(copy)
			continue
		headquarters.append(copy)

	var sources := []
	for hex: Variant in data.get("view", {}).get("supplySources", {}).get(side, []):
		sources.append(str(hex))
	# §13.3h：控制只算聚落（城市/村镇）的归属——铁路本身不存在"占领"，通行按轨距与 ZOC 判。
	# 显式控制优先；没给控制数据的剧本按开局战线（离哪方单位更近）默认占领，再由当前占领覆盖。
	var settle := HexControl.settlements(graph)
	var control: Dictionary = hex_control
	if control.is_empty():
		control = HexControl.overlay(HexControl.seed(graph, units, settle.keys(), {}), units, settle)
	var controlled := []
	for hex: String in control:
		if str(control[hex]) == side:
			controlled.append(hex)
	# §13.3c/1.2b：端头只是轨距断点，不改变归属；但它要当卸车格，就得满足"己方可用"这条限制。
	# 剧本点名的 Railhead 属于该方（01 给 {side, hex}，03/05/06 的纯字符串是 Soviet Railheads），
	# 故端头格按所属方补进 controlled；不补则端头永不成为铁路节点，铁路 trace 收不了尾。
	for hex: String in _railhead_hexes(opening, side):
		if not controlled.has(hex):
			controlled.append(hex)
	# TTW 3.3a-B：方面军 HQ 占据格视为可卸车格；HQ 自身属于该方，必须按该方节点处理，
	# 否则位于非聚落格的方面军 HQ 会被 `_rail_node` 当成“不可控可卸车格”而误判己方铁路线。
	for unit_id: String in units:
		var hq_unit: Dictionary = units[unit_id]
		if str(hq_unit.get("side", "")) != side or str(hq_unit.get("kind", "")) != "hq" \
				or str(hq_unit.get("hqKind", "")) != "front" or bool(hq_unit.get("deadPile", false)):
			continue
		var hq_hex := str(hq_unit.get("hex", ""))
		if hq_hex != "" and not controlled.has(hq_hex):
			controlled.append(hq_hex)

	return {
		"sources": sources,
		"controlled": controlled,
		"enemyCombat": _keys(enemy_combat),
		"enemyZoc": enemy_zoc,
		"unnegatedEnemyZoc": unnegated,
		"headquarters": FrontSupply.decorate(headquarters, state_override),
		"boundaryHeadquarters": FrontSupply.decorate(boundary_headquarters, state_override),
		"extenders": _extender_links(units, side),
	}


## §12.7/3.6：地图上的延补队（普通延补队与苏军 STE）是临时补给源。
## `supply_network._connects_extender` 要吃 {hex, range, mobility}；这里把单位上的
## `extender`（12.7b 的投递距离 MP + 运输类型）摊成链接，供源连接与 5 MP 抽补消费。
static func _extender_links(units: Dictionary, side: String) -> Array:
	var links := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side:
			continue
		var extender: Variant = unit.get("extender")
		if not extender is Dictionary:
			continue
		var head: Dictionary = extender
		links.append({
			"id": id,
			"hex": str(unit.get("hex", "")),
			"range": float(head.get("range", 0)),
			"mobility": str(head.get("kind", "wheel")),
		})
	return links


## TTW 1.2b / 13.3c：可卸载格是 Minor/Major City 与书明 Railhead，不含 Village。
static func _railhead_hexes(opening: Dictionary, side: String) -> Array:
	var result := []
	for marker: Variant in opening.get("railheads", []):
		var head_hex := ""
		var head_side := "soviet"
		if marker is Dictionary:
			head_hex = str((marker as Dictionary).get("hex", ""))
			head_side = str((marker as Dictionary).get("side", "soviet"))
		elif marker is String:
			head_hex = str(marker)
		if head_hex != "" and head_side == side:
			result.append(head_hex)
	return result


## TTW 1.2b：把作品装配提供的 POI 加入当前地图的卸货格。
## TTW 3.3a-B：方面军 HQ 占据的格同样视为 Detrainable Hex；`units_override`
## 用于战役当前盘面，未给时退回初设 `opening.units`。
static func detrainable_hexes(data: Dictionary, units_override: Variant = null) -> Dictionary:
	var result := {}
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	for hex: String in graph.get("cities", {}):
		var level := str(graph.cities[hex].get("level", ""))
		if level == "Minor City" or level == "Major City":
			result[hex] = true
	for hex: String in WorkRules.poi_unload_hexes(data):
		if graph.get("neighbors", {}).has(hex):
			result[hex] = true
	for marker: Variant in data.get("opening", {}).get("railheads", []):
		# 01 用 {side, hex} 字典，03/05/06 只给 hex 字符串；两种形状都要认，
		# 否则 03/05/06 的端头不在可卸车格集合里，苏军铁路 trace 无法在端头收尾。
		var head_hex := ""
		if marker is Dictionary:
			head_hex = str((marker as Dictionary).get("hex", ""))
		elif marker is String:
			head_hex = str(marker)
		if head_hex != "":
			result[head_hex] = true
	var units: Variant = units_override
	if not units is Dictionary:
		units = data.get("opening", {}).get("units", {})
	var unit_table: Dictionary = units
	for id: String in unit_table:
		var unit: Dictionary = unit_table[id]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("kind", "")) != "hq" \
				or str(unit.get("hqKind", "")) != "front":
			continue
		var hq_hex := str(unit.get("hex", ""))
		if hq_hex != "" and not bool(unit.get("deadPile", false)):
			result[hq_hex] = true
	return result


static func network(data: Dictionary, side: String, ice := false, units_override: Variant = null,
		control_override: Variant = null, weather_override := "", gauge_override := {},
		state_override: Dictionary = {}) -> RefCounted:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var weather := weather_override if weather_override != "" \
		else str(data.get("opening", {}).get("weather", {}).get("ground", "dry"))
	var unload := detrainable_hexes(data, units_override)
	# 12.3d：追溯按假想非战斗单位算，6.1 限制全部适用；TTW 1.5 的舟桥是图上桥，
	# 追溯可以过；13.8b 架桥只对"友军单位进出该格"生效，追溯不享受，故关掉 engineering。
	var bridge_units: Dictionary = units_override if units_override is Dictionary \
		else data.get("opening", {}).get("units", {})
	var bridge_by_hex := CampaignBridges.occupied({"opening": {"units": bridge_units}})
	var cost := func(from: String, to: String, mobility: String) -> Variant:
		return TerrainCost.campaign_trace_step_cost(graph, from, to, mobility, weather, data,
			CampaignBridges.overlay_from(bridge_by_hex, graph, side, from, to, false))
	var can_trace := func(from: String, to: String) -> bool:
		return _rail_can_trace(graph, from, to, side, ice, gauge_override)
	var rail_neighbors := func(hex: String) -> Array:
		return _rail_neighbors(graph, hex, ice)
	var detrainable := func(hex: String) -> bool: return unload.has(hex)
	var road_can := func(from: String, to: String) -> bool: return _has_road(graph, from, to)
	return SupplyTrace.network_for(data, graph, facts(data, side, units_override, control_override,
		state_override), side, weather, cost, can_trace, rail_neighbors, detrainable, road_can)


## 公路在图中记在格边（`edges[key].road`），没有方向性。
static func _has_road(graph: Dictionary, from: String, to: String) -> bool:
	var edge: Variant = graph.get("edges", {}).get(TerrainCost.edge_key(from, to), null)
	return edge != null and edge.get("road") != null


## 具象补给同时写战役账与地图投影；两者同源，避免只更新一侧。
static func credit_dump(state: Dictionary, side: String, hex: String, tokens: int) -> void:
	var dumps: Dictionary = state.get("supplyDumps", {})
	if not dumps.has(side):
		dumps[side] = {}
	var by_hex: Dictionary = dumps[side]
	by_hex[hex] = int(by_hex.get(hex, 0)) + tokens
	state["supplyDumps"] = dumps
	var opening_dumps: Dictionary = state.get("opening", {}).get("dumps", {})
	var dump_id := "supply:%s:%s" % [side, hex]
	if opening_dumps.has(dump_id):
		opening_dumps[dump_id].tokens = int(opening_dumps[dump_id].get("tokens", 0)) + tokens
	elif hex.begins_with("off-map-air:"):
		opening_dumps[dump_id] = {"side": side, "tokens": tokens, "location": "off-map",
			"box": hex.get_slice(":", 1)}
	else:
		opening_dumps[dump_id] = {"side": side, "tokens": tokens, "location": "on-map", "hex": hex}


## 从具象补给站扣 T；不足时不改账。返回是否扣款成功。
static func debit_dump(state: Dictionary, side: String, hex: String, tokens: int) -> bool:
	if tokens <= 0:
		return false
	var dumps: Dictionary = state.get("supplyDumps", {})
	var by_hex: Dictionary = dumps.get(side, {})
	var have := int(by_hex.get(hex, 0))
	if have < tokens:
		return false
	if have == tokens:
		by_hex.erase(hex)
	else:
		by_hex[hex] = have - tokens
	dumps[side] = by_hex
	state["supplyDumps"] = dumps
	var opening_dumps: Dictionary = state.get("opening", {}).get("dumps", {})
	var remaining := tokens
	for dump_id: String in opening_dumps.keys():
		var dump: Dictionary = opening_dumps[dump_id]
		if dump.get("side") != side:
			continue
		if dump.get("location") == "on-map" and dump.get("hex") != hex:
			continue
		if dump.get("location") != "on-map" and dump_id != "supply:%s:%s" % [side, hex]:
			continue
		var take := mini(remaining, maxi(0, int(dump.get("tokens", 0))))
		dump.tokens = int(dump.get("tokens", 0)) - take
		if dump.tokens == 0:
			opening_dumps.erase(dump_id)
		remaining -= take
		if remaining == 0:
			break
	return true


## 当前战役盘面的网络：初设以后移动/夺取的单位与控制必须进入 trace。
## 控制 = 开局默认（state.opening.hexControl）+ 当前占领，敌方单位进格即换手。
static func network_for(state: Dictionary, data: Dictionary, side: String, ice := false) -> RefCounted:
	var weather_value: Variant = state.get("weather")
	var weather := str((weather_value as Dictionary).get("ground", "")) if weather_value is Dictionary else ""
	var settle := HexControl.settlements(data.get("view", {}).get("mapGraph", {}))
	var control: Dictionary = HexControl.overlay(state.get("opening", {}).get("hexControl", {}),
		state.get("opening", {}).get("units", {}), settle)
	return network(data, side, ice, state.get("opening", {}).get("units", {}), control, weather,
		state.get("railGauge", {}), state)


## 补给 trace 网络缓存：按会影响 trace 的事实（控制格、敌方战斗/ZOC、HQ、延补队、天气、
## 轨距、方面军编属）做键。苏军增援阶段逐条放置增援时这些事实常常不变，但网络构建与
## 逐机动覆盖准备很贵（01 全图一次约 2 秒），缓存后同回合的多次结算/渲染只查表。
static var _trace_network_cache: Dictionary = {}


static func trace_network_entry(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	# 夹具/无地图数据不缓存：它们常共用空 scenarioId 与空 hexIds，但 mapGraph 各不相同。
	var scenario_id := str(data.get("scenarioId", ""))
	var hex_ids: Variant = data.get("hexIds", [])
	if scenario_id == "" or not hex_ids is Array or (hex_ids as Array).is_empty():
		return {"net": network_for(state, data, side), "cov": {}}
	var weather_value: Variant = state.get("weather")
	var weather_ground := str((weather_value as Dictionary).get("ground", "")) if weather_value is Dictionary else ""
	var facts_now: Dictionary = facts(data, side, state.get("opening", {}).get("units", {}), null, state)
	var campaign: Dictionary = state.get("campaign", {})
	var sig := "%s|%s|%s|%s|%s|%s|%s|%s" % [
		scenario_id, (hex_ids as Array).hash(), side, weather_ground,
		str(state.get("railGauge", {})), str(campaign.get("frontAssignments", {})),
		str(facts_now), _bridge_signature(state, data)]
	var entry: Variant = _trace_network_cache.get(sig, null)
	if entry is Dictionary:
		return entry
	if _trace_network_cache.size() >= 8:
		_trace_network_cache.clear()
	entry = {"net": network_for(state, data, side), "cov": {}}
	_trace_network_cache[sig] = entry
	return entry


## 桥层只看单位面态与预备标记（13.8b 架桥、TTW 1.5 舟桥），这些字段不进 facts：
## 舟桥切到移动面/进预备后桥就消失，缓存键若不变就会继续沿用旧桥。
static func _bridge_signature(state: Dictionary, data: Dictionary) -> String:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var rows := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("hex", "")) == "":
			continue
		if not CampaignBridges.has_engineering_ability(unit, definitions) \
				and not CampaignBridges.unit_abilities(unit, definitions).has("pontoon"):
			continue
		rows.append("%s:%s:%s:%s:%s" % [id, str(unit.get("hex", "")),
			str(unit.get("mode", "combat")), str(unit.get("moveMode", false)),
			str(unit.get("reserve", false))])
	rows.sort()
	return "~".join(rows)


static func trace_network(state: Dictionary, data: Dictionary, side: String, mobility := "wheel") -> RefCounted:
	var entry: Dictionary = trace_network_entry(state, data, side)
	if mobility != "":
		trace_covers(entry, mobility)
	return entry.net


static func trace_covers(entry: Dictionary, mobility: String) -> void:
	var cov: Dictionary = entry.cov
	if cov.has(mobility):
		return
	(entry.net as RefCounted).prepare_trace_coverage(mobility)
	cov[mobility] = true


## 逐枚初设单位判定；返回 id → bool，供 oracle 对照与侧栏补给态势。
static func trace_units(data: Dictionary, side: String, ice := false) -> Dictionary:
	var net := network(data, side, ice)
	var result := {}
	var units: Dictionary = data.get("opening", {}).get("units", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		var mobility := str(unit.get("traceDrawMobility", unit.get("mobility", "leg")))
		var inside: bool = net.has_trace(hex, mobility)
		# 专规 2.3a-A：Kessel HQ 向 throw range 内的 combat units 提供 trace，这是 12.6a
		# "未抵消 EZOC 内不能 trace"的特例——被围口袋里的战斗单位仍有抽象补给。
		if not inside and _is_combat_unit(unit) and _kessel_covers(net, hex, mobility):
			inside = true
		# 运输/卡车单位不是战斗算子，不能靠 Kessel 投送，必须自己沿路或由普通 HQ 投送。
		if inside and str(unit.get("kind", "")) == "transport" and _kessel_only(net, hex, mobility):
			inside = false
		result[id] = inside
	return result


## 堡垒团等固定单位在包里 `combat=false`（表示不能移动/攻击），但按 OCS 属 combat unit。
static func _is_combat_unit(unit: Dictionary) -> bool:
	if unit.get("combat") == true:
		return true
	for ability: Variant in unit.get("abilities", []):
		if str(ability) == "fortification":
			return true
	return false


## 该格是否有 Kessel HQ 的 self-contained 投送覆盖（2.3a-A，不受未抵消 EZOC 限制）。
static func _kessel_covers(net: RefCounted, hex: String, mobility: String) -> bool:
	for option: Dictionary in net.trace(hex, mobility):
		if str(option.get("kind", "")) == "self-contained":
			return true
	return false


## 该格的 trace 选项是否全部来自 Kessel HQ 的 self-contained 投送（没有任何直接或普通 HQ 来源）。
static func _kessel_only(net: RefCounted, hex: String, mobility: String) -> bool:
	var seen := false
	for option: Dictionary in net.trace(hex, mobility):
		seen = true
		if str(option.get("kind", "")) != "self-contained":
			return false
	return seen


## OCS v4.3 12.9a / TTW 3.5d-A：Kessel HQ 自身不是“被 Kessel 供给的单位”。
static func is_kessel_hq(unit: Dictionary) -> bool:
	var headquarters: Variant = unit.get("headquarters")
	if headquarters is Dictionary and (headquarters as Dictionary).get("kessel") == true:
		return true
	return str(unit.get("hqKind", "")) == "kessel"


## 补给阶段写入的“正常抽象补给”判断。`fed` 是由补给站喂食，不算抽象 trace；
## `kessel` 是仅靠 Kessel HQ 的 self-contained 投送，不算正常抽象补给。
static func has_abstract_supply(state: Dictionary, id: String) -> bool:
	var unit := _unit_by_id(state, id)
	if unit.is_empty() or unit.get("outOfSupply") == true:
		return false
	if is_kessel_hq(unit):
		return false
	if unit.get("kesselSupplied") == true:
		return false
	var source := str(unit.get("supplySource", ""))
	if source == "kessel" or source == "kessel-hq" or source == "fed":
		return false
	return true


static func kessel_supplied(state: Dictionary, id: String) -> bool:
	var unit := _unit_by_id(state, id)
	if unit.is_empty():
		return false
	return unit.get("kesselSupplied") == true or str(unit.get("supplySource", "")) == "kessel"


## 3.2b 的“in-supply”：断补不算；仅靠 Kessel HQ 的不算；抽象 trace 与补给站喂食都算。
static func in_supply(state: Dictionary, id: String) -> bool:
	var unit := _unit_by_id(state, id)
	if unit.is_empty() or unit.get("outOfSupply") == true:
		return false
	if is_kessel_hq(unit):
		return false
	return not kessel_supplied(state, id)


## 3.5a-B / 3.5d-A 的例外：仅“被 Kessel HQ 供给”的单位被忽略；Kessel HQ 自身仍算轴心战斗单位。
static func not_kessel_supplied(state: Dictionary, id: String) -> bool:
	var unit := _unit_by_id(state, id)
	if unit.is_empty():
		return true
	if is_kessel_hq(unit):
		return true
	return not kessel_supplied(state, id)


static func _unit_by_id(state: Dictionary, id: String) -> Dictionary:
	var opening: Variant = state.get("opening")
	if opening is Dictionary:
		var nested: Variant = (opening as Dictionary).get("units")
		if nested is Dictionary and (nested as Dictionary).has(id):
			return (nested as Dictionary)[id]
	var top: Variant = state.get("units")
	if top is Dictionary:
		return (top as Dictionary).get(id, {})
	return {}


## TTW 1.2：只靠 Kessel HQ 自给的单位。自动换轨时这些单位不作为“轴心战斗单位”
## 的距离基准（专规原文 ignore units being supplied by a Kessel HQ）。
static func kessel_only_units(state: Dictionary, side: String, data: Dictionary) -> Array:
	if (data.get("view", {}).get("mapGraph", {}) as Dictionary).is_empty():
		return []
	var entry: Dictionary = trace_network_entry(state, data, side)
	var net: RefCounted = entry.net
	var result := []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side")) != side:
			continue
		if is_kessel_hq(unit):
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		var mobility := str(unit.get("traceDrawMobility", unit.get("mobility", "leg")))
		trace_covers(entry, mobility)
		if _kessel_only(net, hex, mobility):
			result.append(id)
	return result


## TTW 1.4d：Kherson 永久铁路轮渡在非冰面时连接两岸，但不产生地面格边或铁路运输线。
static func _rail_can_trace(graph: Dictionary, from: String, to: String, side: String, ice: bool,
		gauge_override := {}) -> bool:
	if not ice and _kherson_opposite(from) == to:
		return true
	return SupplyTrace.rail_can_trace(graph, from, to, side, gauge_override)


static func _rail_neighbors(graph: Dictionary, hex: String, ice: bool) -> Array:
	var neighbors: Array = (graph.get("neighbors", {}).get(hex, []) as Array).duplicate()
	var opposite := _kherson_opposite(hex)
	if not ice and opposite != "" and not neighbors.has(opposite):
		neighbors.append(opposite)
	return neighbors


static func _kherson_opposite(hex: String) -> String:
	if hex == KHERSON_WEST:
		return KHERSON_EAST
	if hex == KHERSON_EAST:
		return KHERSON_WEST
	return ""


static func _keys(source: Dictionary) -> Array:
	var result := []
	for key: String in source:
		result.append(key)
	result.sort()
	return result
