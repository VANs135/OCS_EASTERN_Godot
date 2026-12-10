extends RefCounted

## 条款：§13.6、§13.6a–§13.6c — 增援入场的通规判定：以主动模式进入、可入敌方 ZOC、
## 港口入场受容量与 EZOC 限制、地面单位放置时可超堆叠而飞机必须符合正常堆叠、
## 边缘入场格被阻挡时退到最近的未阻挡边缘格、经铁路抵达时免除登车厢。
##
## 抵达表、可变增援表、入场格编号与控制记录属于作品/剧本层；本模块只回答"这样放行不行"。

## §13.6b — 增援可以以任何主动模式进入游戏；主动模式按 §5.3 是战斗、移动、战略、预备四种。
const ACTIVE_MODES := ["combat", "movement", "strategy", "reserve"]


## §13.6b — 入场模式合法？DG 不是模式，断补也不是模式；非主动模式一律拒绝。
static func arrival_mode_ok(mode: String) -> bool:
	return mode in ACTIVE_MODES


## §13.6 — 飞机以激活状态到达任意友方空军基地。
static func aircraft_arrival(airbase: String, active := true) -> Dictionary:
	return {"hex": airbase, "active": active, "mode": "movement"}


## §13.6a — 港口放增援：格内不可有敌方 ZOC，且入场单位数不得超过港口当前容量。
static func port_placement_ok(facts: Dictionary) -> bool:
	if facts.get("enemyZoc") == true:
		return false
	return int(facts.get("portCapacity", 0)) >= int(facts.get("arrivingCount", 0))


## §13.6a — 地面单位在放置时可以超堆叠（后续按 §4.8a 正常收尾）。
static func ground_may_overstack() -> bool:
	return true


## §13.6a — 飞机抵达时必须符合正常堆叠（§14.2a 空军基地容量 / §18.2a 航母）。
static func aircraft_stack_ok(facts: Dictionary) -> bool:
	var capacity := int(facts.get("airbaseCapacity", 0))
	var present := int(facts.get("aircraftInHex", 0))
	return present + 1 <= capacity


## §13.6b — 增援可放在有敌方 ZOC 的格中（港口入场除外，见 §13.6a）。
static func ezoc_entry_ok(is_port: bool) -> bool:
	return not is_port


## §13.6b — 经铁路抵达时忽略 §13.3e 的登车厢要求：入场格有铁路即可，但必须是己方控制的
## 铁路格（§13.3h 的控制口径）。
static func rail_arrival_ok(facts: Dictionary) -> bool:
	return facts.get("rail") == true and facts.get("controlled") == true


## §13.6b — 地图边缘的入场格被敌方单位阻挡时，改放在最近的未阻挡边缘格。
## `distances` 是以入场格为原点的边缘格距离表；并列最近时全部返回，作品侧再列给玩家挑。
static func nearest_open_edges(open_edges: Array, distances: Dictionary) -> Array:
	var best := 1 << 30
	var result: Array = []
	for value: Variant in open_edges:
		var hex := str(value)
		var distance := int(distances.get(hex, 1 << 30))
		if distance < best:
			best = distance
			result = [hex]
		elif distance == best:
			result.append(hex)
	return result


## §13.6b — 只取一个落点时的便利入口：并列取列表首个，找不到给空串。
static func nearest_open_edge(open_edges: Array, distances: Dictionary) -> String:
	var result := nearest_open_edges(open_edges, distances)
	return "" if result.is_empty() else str(result[0])


## §13.6c — 编内卡车抵达时是装载 SP 的；其他运输点数只有与该回合抵达的 SP 在同一地点时才装载。
static func transport_arrival_loaded(is_organic_truck: bool, sp_same_place: bool) -> bool:
	return true if is_organic_truck else sp_same_place


## §13.6 — 玩家不能延迟增援单位的进入（"被遗忘"的单位不再抵达）。
static func may_delay_arrival() -> bool:
	return false

## §13.6 — 日程增援只在印刷回合入场（不能延后）；可选力量在其印刷回合之后的各回合仍可入场。
static func arrival_turn_ok(printed_turn: int, current_turn: int, optional: bool) -> bool:
	if optional:
		return current_turn >= printed_turn
	return current_turn == printed_turn
