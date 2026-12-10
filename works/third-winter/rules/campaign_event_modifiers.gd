extends RefCounted

## TTW §1.9 随机事件修正的消费端。
## `campaign_event_effects.gd` 只负责把事件写进 `state.campaign.events.modifiers`；
## 本模块提供按回合读取的统一入口，供战斗、补给、铁路、替换、轰炸各阶段消费。

const MODS_PATH := ["campaign", "events", "modifiers"]
const Borders := preload("res://works/third-winter/rules/borders.gd")


static func mods(state: Dictionary) -> Dictionary:
	var campaign: Dictionary = state.get("campaign", {})
	var events: Dictionary = campaign.get("events", {})
	var mods: Dictionary = events.get("modifiers", {})
	return mods if mods is Dictionary else {}


static func _rows(state: Dictionary, key: String) -> Array:
	var value: Variant = mods(state).get(key, [])
	return value if value is Array else []


static func _active(row: Dictionary, turn: int) -> bool:
	var applies := int(row.get("turn", turn))
	return applies == turn


## §1.9 战斗 DRM（按事件骰修正，逐条累计）。
static func combat_drm(state: Dictionary, side: String, turn: int) -> int:
	var total := 0
	for raw: Variant in _rows(state, "combatDrm"):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if str(row.get("side", "")) != side or not _active(row, turn):
			continue
		total += int(row.get("count", 1)) * int(row.get("drm", 1))
	return total


## §1.9 补给减少（SP）。
static func supply_penalty(state: Dictionary, side: String, turn: int) -> int:
	var total := 0
	for raw: Variant in _rows(state, "supplyPenalty"):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if str(row.get("side", "soviet")) == side and _active(row, turn):
			total += int(row.get("sp", 0))
	return total


## §1.9 替换减少（EQ）。
static func replacement_penalty(state: Dictionary, side: String, turn: int) -> int:
	var total := 0
	for raw: Variant in _rows(state, "replacementPenalty"):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if str(row.get("side", "soviet")) == side and _active(row, turn):
			total += int(row.get("eq", 1))
	return total


## §1.9 铁路容量增减（RE）。
static func rail_cap_delta(state: Dictionary, side: String, turn: int) -> float:
	var total := 0
	for raw: Variant in _rows(state, "railCapDelta"):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if str(row.get("side", "axis")) == side and _active(row, turn):
			total += int(row.get("delta", 0))
	return float(total)


## §1.9 轰炸费用折扣：{count, delta}；count 为可用次数。
static func barrage_cost_discount(state: Dictionary, side: String, turn: int) -> Dictionary:
	for raw: Variant in _rows(state, "barrageCostDiscount"):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if str(row.get("side", "axis")) == side and _active(row, turn):
			return {"count": int(row.get("count", 0)), "delta": int(row.get("delta", -2))}
	return {"count": 0, "delta": 0}


## §1.9 单单位 AR 加成；`eventArBonusUntilTurn` 覆盖包含该回合。
static func ar_bonus(unit: Dictionary, turn: int) -> int:
	var until: Variant = unit.get("eventArBonusUntilTurn")
	if until == null or int(until) < turn:
		return 0
	return int(unit.get("eventArBonus", 0))


## §1.9 环形工事池（累积，不按回合清空）。
static func hedgehog_pool(state: Dictionary, side: String) -> int:
	var pool: Variant = mods(state).get("hedgehogPool", {})
	if not pool is Dictionary:
		return 0
	return int((pool as Dictionary).get(side, 0))


## 战斗前消费一枚环形工事（守方在目标格自动获得 1 级环形工事）。
static func take_hedgehog(state: Dictionary, side: String) -> bool:
	var pool: Dictionary = mods(state).get("hedgehogPool", {})
	if int(pool.get(side, 0)) <= 0:
		return false
	pool[side] = int(pool[side]) - 1
	var all: Dictionary = mods(state)
	all["hedgehogPool"] = pool
	return true


## §1.9 运输破坏标记：`{side, hex, turn, permanent}`；永久标记跨回合有效。
## 标记只妨碍对方（OCS 14.8b），因此这里返回“敌方放的”标记；`side` 是通行方。
static func trainbusting_hexes(state: Dictionary, side: String, turn: int) -> Array:
	var hexes := []
	for raw: Variant in _rows(state, "trainbusting"):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if str(row.get("side", "")) == side:
			continue
		if row.get("permanent", false) != true and not _active(row, turn):
			continue
		var hex := str(row.get("hex", ""))
		if hex != "":
			hexes.append(hex)
	return hexes


## TTW 1.9 R-53-54：罗马尼亚铁路全部视为永久运输破坏；只妨碍轴心。
## 事件只写 `railTrainbusting`，这里按“进入罗马尼亚的铁路边”动态展开，
## 不把整条罗马尼亚国境线误当运输破坏区。
static func rail_trainbusting_active(state: Dictionary, turn: int) -> bool:
	var row: Variant = mods(state).get("railTrainbusting", {})
	return row is Dictionary and bool((row as Dictionary).get("rumania", false)) \
		and int((row as Dictionary).get("turn", turn)) <= turn


static func rail_trainbusting_hexes(state: Dictionary, data: Dictionary, side: String,
		turn: int) -> Array:
	if side != "axis" or not rail_trainbusting_active(state, turn):
		return []
	var inside := Borders.inside("rumania", data)
	var edge := Borders.edge("rumania", data)
	var border := {}
	for hex: Variant in inside.keys():
		border[str(hex)] = true
	for hex: Variant in edge.keys():
		border[str(hex)] = true
	if border.is_empty():
		return []
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var result := {}
	for key: String in graph.get("edges", {}):
		var rail_edge: Variant = graph.edges[key]
		if not rail_edge is Dictionary or (rail_edge as Dictionary).get("rail") == null:
			continue
		var parts := key.split("|")
		if parts.size() != 2:
			continue
		if border.has(parts[0]) or border.has(parts[1]):
			result[parts[0]] = true
			result[parts[1]] = true
	return result.keys()


## §1.9 堡垒/警戒营部署事件；由增援阶段消费一次。
static func deploy_fortresses_alerts(state: Dictionary, turn: int) -> Dictionary:
	var row: Variant = mods(state).get("deployFortressesAlerts", {})
	if row is Dictionary and _active(row, turn):
		return row
	return {}


static func city_stop(state: Dictionary, side: String, turn: int) -> Dictionary:
	var row: Variant = mods(state).get("cityStop", {})
	if row is Dictionary and str((row as Dictionary).get("side", "")) == side and _active(row, turn):
		return row
	return {}


## TTW 1.9 R-43-44：进入距苏军战斗单位 20 格内的大/小城市格必须停止移动。
static func city_stop_hit(state: Dictionary, data: Dictionary, side: String, turn: int,
		hex: String) -> bool:
	var row := city_stop(state, side, turn)
	if row.is_empty() or hex == "":
		return false
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var cities: Variant = graph.get("cities", {})
	var is_city: bool = (cities is Dictionary) and (cities as Dictionary).has(hex)
	if not is_city:
		var terrains: Array = graph.get("terrains", {}).get(hex, [])
		is_city = terrains.has("Major City") or terrains.has("Minor City")
	if not is_city:
		return false
	var enemy := "soviet" if side == "axis" else "axis"
	var marks := {}
	for raw_id: Variant in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[raw_id]
		if str(unit.get("side", "")) == enemy and unit.get("combat") == true:
			marks[str(unit.get("hex", ""))] = true
	var neighbors: Dictionary = graph.get("neighbors", {})
	var frontier := [hex]
	var seen := {hex: true}
	for _step in int(row.get("range", 20)):
		var next_frontier := []
		for at: Variant in frontier:
			for raw: Variant in neighbors.get(str(at), []):
				var near := str(raw)
				if seen.has(near):
					continue
				seen[near] = true
				if marks.has(near):
					return true
				next_frontier.append(near)
		frontier = next_frontier
		if frontier.is_empty():
			break
	return marks.has(hex)
