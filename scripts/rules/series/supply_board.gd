extends RefCounted

## 通规 §12 — 把地图图结构装配成补给网络（supply_network.gd）要求的棋盘适配层。
## graph 键约定：terrains{hex:地形}、neighbors{hex:[相邻]}、edges{"from-to":边}。
## "哪些格能放货、哪些边可走铁路、走一格花多少 MP"由作品以 callable 注入，
## 本模块只负责统一 hasHex / neighbors / incomingNeighbors / detrainable /
## railCanTrace / traceCost 这组句柄，避免每作各写一份胶水。


## callbacks 可含：neighbors(hex)->Array、detrainable(hex)->bool、
## railCanTrace(from,to)->bool、traceCost(from,to,mobility)->Variant、
## railNeighbors(hex)->Array（可选，铁路网络专用邻接）。
static func board(graph: Dictionary, callbacks: Dictionary) -> Dictionary:
	var neighbors: Callable = callbacks.get("neighbors", Callable())
	if not neighbors.is_valid():
		neighbors = func(hex: String) -> Array: return graph.get("neighbors", {}).get(hex, [])
	var detrainable: Callable = callbacks.get("detrainable", Callable())
	if not detrainable.is_valid():
		detrainable = func(_hex: String) -> bool: return false
	var rail_can_trace: Callable = callbacks.get("railCanTrace", Callable())
	if not rail_can_trace.is_valid():
		rail_can_trace = func(_from: String, _to: String) -> bool: return false
	var trace_cost: Callable = callbacks.get("traceCost", Callable())
	if not trace_cost.is_valid():
		trace_cost = func(_from: String, _to: String, _mobility: String) -> Variant: return null
	var result := {
		"hasHex": func(hex: String) -> bool: return graph.get("terrains", {}).has(hex),
		"neighbors": neighbors,
		"incomingNeighbors": neighbors,
		"detrainable": detrainable,
		"railCanTrace": rail_can_trace,
		"traceCost": trace_cost,
	}
	var road_can_trace: Callable = callbacks.get("roadCanTrace", Callable())
	if road_can_trace.is_valid():
		result["roadCanTrace"] = road_can_trace
	var rail_neighbors: Callable = callbacks.get("railNeighbors", Callable())
	if rail_neighbors.is_valid():
		result["railNeighbors"] = rail_neighbors
	return result
