extends RefCounted

## OCS 12.3a/12.3c/12.3d：直接拖取与 HQ 投递的相邻通融只算一次；
## 被未抵消敌方 ZOC 压制的格不能起算路径，只能从相邻格取补给（覆盖与路径枚举同口径）。

const SupplyNetwork := preload("res://scripts/rules/series/supply_network.gd")

const A := "s1.01"
const X := "s1.02"
const Y := "s1.03"
const E := "s1.04"
const Q := "s1.00"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_single_adjacency(expect)
	_test_blocked_origin_trace(expect)
	_test_plain_direct_draw(expect)
	_test_hq_adjacency_once(expect)
	_test_rail_control(expect)


## 12.3c 只放宽单位本格那一条格边。HQ 投送只盖到 M 的相邻格 N 时，M 有补给；
## 与 M 相邻的 U 不能再靠 M 的这次通融取补给（否则同一条规则连用两次）。
## 链路 S—P—N—M—U，每边 5 MP；S 是补给站，HQ 在 P（自身由 S 供给）、投送 5 MP 只盖到 P/N/S。
static func _test_hq_adjacency_once(expect: Callable) -> void:
	var neighbors := {
		"S": ["P"], "P": ["S", "N"], "N": ["P", "M"], "M": ["N", "U"], "U": ["M"],
	}
	var board := _line_board(neighbors)
	var hq := {"hex": "P", "id": "hq-probe", "mobility": "wheel", "throwRange": 5}
	var state := {"controlled": [], "enemyCombat": [], "unnegatedEnemyZoc": [], "headquarters": [hq],
		"sources": ["S"], "extenders": []}
	var net := SupplyNetwork.new(board, state)
	var m_options: Array = net.trace("M", "wheel")
	expect.call(net.has_trace("M", "wheel") and not m_options.is_empty(),
		"12.3c HQ 投送到相邻格：M 有补给且报得出来源")
	var via_hq := false
	for option: Dictionary in m_options:
		if str(option.get("kind", "")) == "hq" and str(option.get("headquarters", "")) == "hq-probe":
			via_hq = true
	expect.call(via_hq, "12.3c M 的来源记在投送指挥部 P 上")
	expect.call(not net.has_trace("U", "wheel"), "12.3c 相邻通融不叠加：U 不能靠 M 的相邻再通融一次")
	expect.call(net.trace("U", "wheel").is_empty(), "12.3c 覆盖与来源同口径：U 也列不出来源")
	var drift: Array = []
	for hex: String in ["S", "P", "N", "M", "U"]:
		if net.has_trace(hex, "wheel") != not net.trace(hex, "wheel").is_empty():
			drift.append(hex)
	expect.call(drift.is_empty(), "12.3c 全链覆盖判定与来源枚举同口径（不一致：%s）" % [drift])


## 受压制起点到补给站三条各 5 MP 的边：只通融一条边仍需 10 MP，5 MP 拖不到。
static func _test_single_adjacency(expect: Callable) -> void:
	var net := SupplyNetwork.new(_board(), _state([A], [E]))
	expect.call(not net.can_draw(A, E, "wheel"), "12.3c 相邻通融只算一次：15 MP 的链条拖不到")
	expect.call(not net.has_trace(A, "wheel"), "12.3d 受压制格不能借相邻格再借一次相邻")
	expect.call(net.trace(A, "wheel").is_empty(), "12.3c 受压制格的来源枚举也不得叠两次相邻")
	var near := SupplyNetwork.new(_board(), _state([A], [X]))
	expect.call(near.can_draw(A, X, "wheel"), "12.3d 受压制起点可以按 12.3c 从相邻格取到紧邻的站")
	var one_edge := SupplyNetwork.new(_board(), _state([A], [Y]))
	expect.call(one_edge.has_trace(A, "wheel"), "12.3c 相邻格自身 5MP 直达的源仍可供给受压制格")


## 覆盖（has_trace）说“有补给”，路径枚举（trace）必须能给出同一个来源。
static func _test_blocked_origin_trace(expect: Callable) -> void:
	var net := SupplyNetwork.new(_board(), _state([A], [X]))
	expect.call(net.has_trace(A, "wheel"), "12.3c 受压制格按相邻格算作有追溯补给")
	var options: Array = net.trace(A, "wheel")
	expect.call(not options.is_empty(), "12.3c 覆盖为真时路径枚举也要给出来源")
	if options.is_empty():
		return
	var sources := {}
	for option: Dictionary in options:
		sources[str(option.get("source", ""))] = true
	expect.call(sources.has(X), "12.3c 路径枚举给出来源 %s" % X)


## 未被压制的起点按 5 MP 正常拖取，相邻格通融也仍然可用。
static func _test_plain_direct_draw(expect: Callable) -> void:
	var net := SupplyNetwork.new(_board(), _state([Q], [E]))
	expect.call(not net.can_draw(Q, E, "wheel"), "12.3a 5 MP 之外的站拖不到")
	var adjacent := SupplyNetwork.new(_board(), _state([Q], [X]))
	expect.call(adjacent.can_draw(Q, X, "wheel"), "12.3a 相邻站可以拖取")
	expect.call(not adjacent.trace(Q, "wheel").is_empty(), "12.3a 正常拖取也给出路径来源")


## 盘面：Q—A—X—Y—E 一条线，每边 5 MP；rail 与邻接都不提供额外捷径。
static func _board() -> Dictionary:
	var neighbors := {
		Q: [A], A: [Q, X], X: [A, Y], Y: [X, E], E: [Y],
	}
	var has_hex := func(hex: String) -> bool: return neighbors.has(hex)
	var trace_cost := func(from: String, to: String, _mobility: String) -> Variant:
		return 5.0 if (neighbors.get(from, []) as Array).has(to) else null
	var detrainable := func(_hex: String) -> bool: return false
	var rail := func(_from: String, _to: String) -> bool: return false
	return {"neighbors": func(hex: String) -> Array: return (neighbors.get(hex, []) as Array).duplicate(),
		"hasHex": has_hex, "traceCost": trace_cost, "detrainable": detrainable,
		"railCanTrace": rail}


## `suppressed` 里的格带未抵消敌方 ZOC；`sources` 里的格是具象补给源。
static func _state(suppressed: Array, sources: Array) -> Dictionary:
	return {"controlled": [], "enemyCombat": [], "unnegatedEnemyZoc": suppressed,
		"headquarters": [], "sources": sources, "extenders": []}


## 与 `_board` 同一套 5 MP 边，但邻接表由调用方给出。
static func _line_board(neighbors: Dictionary) -> Dictionary:
	var has_hex := func(hex: String) -> bool: return neighbors.has(hex)
	var trace_cost := func(from: String, to: String, _mobility: String) -> Variant:
		return 5.0 if (neighbors.get(from, []) as Array).has(to) else null
	var detrainable := func(_hex: String) -> bool: return false
	var rail := func(_from: String, _to: String) -> bool: return false
	return {"neighbors": func(hex: String) -> Array: return (neighbors.get(hex, []) as Array).duplicate(),
		"hasHex": has_hex, "traceCost": trace_cost, "detrainable": detrainable,
		"railCanTrace": rail}


## 13.3h：铁路路径只能进入或穿过本方控制的可卸车格；配置补给源若本身是可卸车格也须受控。
static func _test_rail_control(expect: Callable) -> void:
	var board := _control_board(true, false)
	var blocked := SupplyNetwork.new(board, _control_state(["A"], []))
	expect.call(not blocked.has_trace("D", "wheel"),
		"13.3h 铁路路径不得穿过未控制的可卸车格继续延伸")
	var open := SupplyNetwork.new(board, _control_state(["A"], ["B"]))
	expect.call(open.has_trace("D", "wheel"),
		"13.3h 铁路路径通过本方控制的可卸车格时继续延伸")
	var source_blocked := SupplyNetwork.new(board, _control_state(["B"], []))
	expect.call(not source_blocked.has_trace("B", "wheel"),
		"13.3h 未控制的可卸车格不能作为配置补给源")
	var source_open := SupplyNetwork.new(board, _control_state(["B"], ["B"]))
	expect.call(source_open.has_trace("B", "wheel"),
		"13.3h 本方控制的可卸车格可恢复为配置补给源")
	var road := SupplyNetwork.new(_control_board(false, true), _control_state(["A"], []))
	expect.call(road.has_trace("D", "wheel"),
		"13.3h 公路路径不因未控制的可卸车格被阻断")
	var direct_blocked := SupplyNetwork.new(_control_board(true, false, 2.0), _control_state(["A"], []))
	expect.call(not direct_blocked.has_trace("C", "wheel"),
		"13.3h 5 MP 铁路追溯路径不得穿过未控制的可卸车格")
	var direct_open := SupplyNetwork.new(_control_board(true, false, 2.0), _control_state(["A"], ["B"]))
	expect.call(direct_open.has_trace("C", "wheel"),
		"13.3h 5 MP 铁路追溯路径通过本方控制的可卸车格可行")


static func _pair(a: String, b: String) -> String:
	return a + "|" + b


static func _control_board(rail_enabled: bool, road_enabled: bool, step_cost := 5.0) -> Dictionary:
	var neighbors := {"A": ["B"], "B": ["A", "C"], "C": ["B", "D"], "D": ["C", "E"], "E": ["D"]}
	var edges := {}
	for pair: Array in [["A", "B"], ["B", "C"], ["C", "D"], ["D", "E"]]:
		edges[_pair(str(pair[0]), str(pair[1]))] = true
		edges[_pair(str(pair[1]), str(pair[0]))] = true
	var trace_cost := func(from: String, to: String, _mobility: String) -> Variant:
		return step_cost if edges.has(_pair(from, to)) else null
	return {
		"neighbors": func(hex: String) -> Array: return (neighbors.get(hex, []) as Array).duplicate(),
		"hasHex": func(hex: String) -> bool: return neighbors.has(hex),
		"traceCost": trace_cost,
		"detrainable": func(hex: String) -> bool: return hex == "B",
		"railCanTrace": func(from: String, to: String) -> bool:
			return rail_enabled and edges.has(_pair(from, to)),
		"roadCanTrace": func(from: String, to: String) -> bool:
			return road_enabled and edges.has(_pair(from, to)),
	}


static func _control_state(sources: Array, controlled: Array) -> Dictionary:
	return {"controlled": controlled, "enemyCombat": [], "unnegatedEnemyZoc": [],
		"headquarters": [], "sources": sources, "extenders": []}