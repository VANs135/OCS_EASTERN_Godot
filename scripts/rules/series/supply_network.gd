extends RefCounted

## 条款：§12.3a–§12.3e（图上补给）、§12.6a–§12.6h（追溯补给）、§12.7a–§12.7h（延补队）
## OCS 12.3, 12.6 and 12.7 supply network (packages/series/src/supply-network.ts).
## One instance is an immutable board snapshot: sources, rail connectivity, extender relays,
## HQ throw and the Kessel self-contained source.

const TracePath := preload("res://scripts/rules/series/trace_path.gd")
const TraceTargets := preload("res://scripts/rules/series/trace_targets.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")

var _board: Dictionary
var _state: Dictionary
var _sources: Dictionary = {}
var _controlled: Dictionary = {}
var _enemy_combat: Dictionary = {}
var _unnegated: Dictionary = {}
var _headquarters: Array = []
var _boundary_headquarters: Array = []
var _extenders: Array = []
var _adjacency: Dictionary = {}
var _incoming_adjacency: Dictionary = {}
var _eligibility: Dictionary = {}
var _costs: Dictionary = {"leg": {}, "wheel": {}, "track": {}}
var _ranges: Dictionary = {}
var _source_targets: RefCounted
var _rail_seen: Dictionary = {}
var _rail_seen_order: Array = []
var _rail_targets: Variant = null
var _queue: Array = []
var _connected := false
var _source_matches: Dictionary = {}
var _line_seen: Dictionary = {}
var _line_can: Callable = Callable()
var _rail_can: Callable = Callable()
var _throwing_by_hex: Variant = null
var _coverage: Dictionary = {}
var _hq_coverage: Variant = null
var _front_reaches: Dictionary = {}
var _hq_unit_allowed: Callable = Callable()


func _init(board: Dictionary, state: Dictionary) -> void:
	_board = board
	_state = state
	_controlled = _set_of(state.get("controlled", []))
	_enemy_combat = _set_of(state.get("enemyCombat", []))
	_unnegated = _set_of(state.get("unnegatedEnemyZoc", []))
	_headquarters = state.get("headquarters", [])
	_boundary_headquarters = state.get("boundaryHeadquarters", [])
	_extenders = state.get("extenders", [])
	_hq_unit_allowed = state.get("hqUnitAllowed", Callable())
	_source_targets = TraceTargets.new(Callable(self, "_neighbors_of"))
	_line_can = _board.get("roadCanTrace", Callable())
	_rail_can = _board.get("railCanTrace", Callable())


func _hq_supplies_unit(hq: Dictionary, unit: Dictionary) -> bool:
	if unit.is_empty() or not _hq_unit_allowed.is_valid():
		return true
	return bool(_hq_unit_allowed.call(hq, unit))


static func _set_of(values: Array) -> Dictionary:
	var result := {}
	for value: String in values:
		result[value] = true
	return result


func _neighbors_of(hex: String) -> Array:
	if _adjacency.has(hex):
		return _adjacency[hex]
	var result: Array = _board.neighbors.call(hex)
	_adjacency[hex] = result
	return result


func _incoming_of(hex: String) -> Array:
	var incoming: Variant = _board.get("incomingNeighbors")
	if incoming == null or incoming == _board.get("neighbors"):
		return _neighbors_of(hex)
	if _incoming_adjacency.has(hex):
		return _incoming_adjacency[hex]
	var result: Array = incoming.call(hex)
	_incoming_adjacency[hex] = result
	return result


func eligible(hex: String) -> bool:
	if _eligibility.has(hex):
		return _eligibility[hex]
	var result: bool = _board.hasHex.call(hex) and not _enemy_combat.has(hex)
	_eligibility[hex] = result
	return result


func rail_accessible(hex: String) -> bool:
	return eligible(hex) and not _unnegated.has(hex)


func allows(hex: String, mobility: String) -> bool:
	return eligible(hex) and (UnitModel.normalize_mobility(mobility) != "wheel" or not _unnegated.has(hex))


## OCS 12.3d 原文：用卡车 MP 计算补给路径时，未被抵消的敌方 ZOC 格会阻挡**进入该格
## 或离开该格**的路径。所以这种格既不能作为路径上的中间格（allows 拦进入），也不能
## 作为路径起点（这里拦离开）。
func blocked_origin(hex: String, mobility: String) -> bool:
	return UnitModel.normalize_mobility(mobility) == "wheel" and _unnegated.has(hex)


## 路径起点的可达集：起点被压制时，只能按 12.3c 从相邻格投递（最后一条格边不耗 MP，
## 所以相邻格的可达集就是本格的可达集）。
func draw_reach(origin: String, range: float, mobility: String) -> Dictionary:
	if not blocked_origin(origin, mobility):
		return reach(origin, range, mobility)
	var within := {}
	for near: String in _neighbors_of(origin):
		var step := str(near)
		if not allows(step, mobility):
			continue
		for hex: String in reach(step, range, mobility):
			within[str(hex)] = true
	return within


func _rail_neighbors_of(hex: String) -> Array:
	var rail: Variant = _board.get("railNeighbors")
	if rail == null:
		return _neighbors_of(hex)
	return rail.call(hex)


## §13.3h：铁路路径只能进入或穿过本方控制的可卸车格；同一格边若可走公路则不受限。
func _rail_path_blocked(from: String, to: String) -> bool:
	if not _rail_can.is_valid() or not bool(_rail_can.call(from, to)):
		return false
	if _line_can.is_valid() and bool(_line_can.call(from, to)):
		return false
	if _board.detrainable.call(from) and not _controlled.has(from):
		return true
	return _board.detrainable.call(to) and not _controlled.has(to)


func trace_cost(from: String, to: String, mobility: String) -> Variant:
	mobility = UnitModel.normalize_mobility(mobility)
	if not _costs.has(mobility):
		_costs[mobility] = {}
	if not _costs[mobility].has(from):
		_costs[mobility][from] = {}
	if _costs[mobility][from].has(to):
		return _costs[mobility][from][to]
	var cost: Variant = _board.traceCost.call(from, to, mobility)
	if cost != null and _rail_path_blocked(from, to):
		cost = null
	_costs[mobility][from][to] = cost
	return cost


func reach(origin: String, range: float, mobility: String) -> Dictionary:
	mobility = UnitModel.normalize_mobility(mobility)
	var key := "%s:%s:%s" % [origin, range, mobility]
	if _ranges.has(key):
		return _ranges[key]
	var result: Dictionary = TracePath.trace_reach(origin, range,
		func(hex: String) -> bool: return allows(hex, mobility),
		Callable(self, "_neighbors_of"),
		func(from: String, to: String) -> Variant: return trace_cost(from, to, mobility))
	_ranges[key] = result
	return result


## OCS 12.3c — the final adjacent hexside does not consume movement points.
func _reaches(within: Dictionary, id: String) -> bool:
	if within.has(id):
		return true
	for near: String in _neighbors_of(id):
		if within.has(near):
			return true
	return false


func can_draw(origin: String, source: String, mobility: String, front_hq: Variant = null) -> bool:
	var within: Dictionary
	if front_hq is Dictionary and not (front_hq as Dictionary).is_empty():
		# 12.3c 的“最后一条格边不耗 MP”不能绕过 3.3b-E：源格本身也必须在
		# 同一方面军一侧，不能只靠邻格落在界内就放行。
		if not _front_allows(front_hq, source):
			return false
		within = draw_reach_front(front_hq, origin, 5.0, mobility)
	else:
		within = draw_reach(origin, 5.0, mobility)
	# 12.3c 的“最后一条格边不耗 MP”只有一次。起点被压制时这条通融已经用在起点
	# （从相邻格起算），就不能再在源端叠一次，否则一条 5 MP 边会被算成能拖。
	if blocked_origin(origin, mobility):
		return within.has(source)
	return _reaches(within, source)


func _can_throw(hq: Dictionary, hex: String) -> bool:
	var origin := str(hq.get("hex", ""))
	var within := draw_reach(origin, float(hq.throwRange), hq.mobility)
	if blocked_origin(origin, hq.mobility):
		return within.has(hex)
	return _reaches(within, hex)


func _rail_node(hex: String) -> bool:
	if not rail_accessible(hex):
		return false
	return not _board.detrainable.call(hex) or _controlled.has(hex)


func _add_source(hex: String) -> void:
	_sources[hex] = true
	_source_targets.add(hex)


func _add_rail(hex: String) -> void:
	if _rail_seen.has(hex):
		return
	_rail_seen[hex] = true
	_rail_seen_order.append(hex)
	if _rail_targets != null:
		_rail_targets.add(hex)
	_queue.append(hex)
	if _board.detrainable.call(hex) and _controlled.has(hex):
		_add_source(hex)


func _outgoing_rail(link: Dictionary) -> Array:
	var result := []
	for hex: String in [link.hex] + _neighbors_of(link.hex):
		if not _rail_node(hex):
			continue
		for near: String in _rail_neighbors_of(hex):
			if _board.railCanTrace.call(hex, near):
				result.append(hex)
				break
	return result


func _reaches_rail(within: Dictionary) -> bool:
	if _rail_targets == null:
		_rail_targets = TraceTargets.new(Callable(self, "_neighbors_of"))
		for hex: String in _rail_seen_order:
			_rail_targets.add(hex)
	return _rail_targets.intersects(within)


func _connects_extender(link: Dictionary) -> bool:
	if not rail_accessible(link.hex):
		return false
	var reachable: Dictionary = reach(link.hex, float(link.range), link.mobility)
	if _source_targets.intersects(reachable):
		return true
	return _outgoing_rail(link).size() > 0 and _reaches_rail(reachable)


func connect_sources() -> void:
	if _connected:
		return
	for source: String in _state.get("sources", []):
		## §13.3c/13.3h：配置补给源若本身是可卸车格，也必须处于本方控制下才能作为补给源。
		if _rail_node(source):
			_add_source(source)
	# Snapshot the growing set: newly found sources still reach the rail queue through add_rail.
	for source: String in _sources.keys():
		_add_rail(source)
	var examined := 0
	var pending := _extenders.duplicate()
	# Grow from genuine sources. A disconnected cycle cannot make itself a source.
	while true:
		while examined < _queue.size():
			var from: String = _queue[examined]
			examined += 1
			for to: String in _rail_neighbors_of(from):
				if _rail_node(to) and _board.railCanTrace.call(from, to):
					_add_rail(to)
		var deferred := []
		for link: Dictionary in pending:
			if not _connects_extender(link):
				deferred.append(link)
				continue
			_add_source(link.hex)
			for hex: String in _outgoing_rail(link):
				_add_rail(hex)
		if deferred.size() == pending.size():
			break
		pending = deferred
	_grow_line_network()
	_connected = true


## OCS v4.3 §12.6a：追溯补给沿公路/铁路**不限长度**，离开路网最多 5 MP。
## 所以从补给源出发沿 road/rail 边无限延伸出的每个格都是可追溯目标；
## 单位只要 5 MP 内能到其中之一即在补给（中途不穿敌单位与未抵消敌 ZOC）。
func _grow_line_network() -> void:
	if not _line_can.is_valid():
		return
	if not _line_seen.is_empty():
		return
	var queue: Array = []
	for source: String in _sources.keys():
		if eligible(source):
			_line_seen[source] = true
			queue.append(source)
	var index := 0
	while index < queue.size():
		var from: String = queue[index]
		index += 1
		for to: String in _neighbors_of(from):
			if _line_seen.has(to) or not eligible(to) or _unnegated.has(to):
				continue
			## §13.3h：铁路路径只能进入或穿过本方控制的可卸车格；公路路径不受此限。
			var rail_ok: bool = _rail_node(from) and _rail_node(to) \
				and bool(_board.railCanTrace.call(from, to))
			var road_ok: bool = bool(_line_can.call(from, to))
			if rail_ok or road_ok:
				_line_seen[to] = true
				_add_source_target(to)
				queue.append(to)


func _add_source_target(hex: String) -> void:
	_source_targets.add(hex)


func can_connect_extender(link: Dictionary) -> bool:
	connect_sources()
	return _connects_extender(link)


func draw_sources(origin: String, mobility: String) -> Array:
	mobility = UnitModel.normalize_mobility(mobility)
	var key := "%s:%s" % [origin, mobility]
	if _source_matches.has(key):
		return _source_matches[key]
	var result: Array = _source_targets.matching(reach(origin, 5, mobility))
	_source_matches[key] = result
	return result


func headquarters_in_range(hex: String) -> Array:
	if _throwing_by_hex == null:
		_throwing_by_hex = {}
		var index := 0
		for hq: Dictionary in _headquarters:
			for reached: String in reach(hq.hex, float(hq.throwRange), hq.mobility):
				if not _throwing_by_hex.has(reached):
					_throwing_by_hex[reached] = []
				_throwing_by_hex[reached].append(index)
			index += 1
	var candidates := {}
	for reached: String in [hex] + _neighbors_of(hex):
		for index: int in _throwing_by_hex.get(reached, []):
			candidates[index] = true
	var order := candidates.keys()
	order.sort()
	var result := []
	for index: int in order:
		result.append(_headquarters[index])
	return result


func trace(hex: String, mobility := "wheel", unit: Dictionary = {}) -> Array:
	mobility = UnitModel.normalize_mobility(mobility)
	if not eligible(hex):
		return []
	connect_sources()
	var options := []
	var seen := {}
	var suppressed := blocked_origin(hex, mobility)
	if not suppressed:
		for source: String in draw_sources(hex, mobility):
			seen[source] = true
			options.append({"kind": "direct", "from": hex, "source": source})
	# OCS 12.3c：最后一条格边不耗 MP。起点被压制时（12.3d 拦“离开该格”）本格根本不能起算，
	# 只能整条路径从相邻格算起；相邻格必须是真能拖到补给站，且它自己不能再靠“相邻通融”
	# 取得补给（否则同一条规则连用两次）。因此这里只认相邻格自身 5MP 内**直达**的补给源，
	# 不再让 `matching` 把补给源的相邻格也算进来。
	# 配对关系写进 `adjacent`，与 has_trace 的覆盖同口径。
	if suppressed:
		for near: String in _neighbors_of(hex):
			var step := str(near)
			for source: String in _source_targets.matching_exact(reach(step, 5.0, mobility)):
				if seen.has(source):
					continue
				seen[source] = true
				options.append({"kind": "direct", "from": hex, "source": source, "adjacent": step})
	for hq: Dictionary in headquarters_in_range(hex):
		if not _hq_supplies_unit(hq, unit):
			continue
		var extra := {}
		if str(hq.get("id", "")) != "":
			extra["headquarters"] = hq.id
		if hq.get("selfContained") == true:
			var own := {"kind": "self-contained", "from": hq.hex, "source": hq.hex}
			own.merge(extra)
			options.append(own)
			continue
		for source: String in draw_sources(hq.hex, hq.mobility):
			var option := {"kind": "hq", "from": hq.hex, "source": source}
			option.merge(extra)
			options.append(option)
	return options


func prepare_trace_coverage(mobility := "wheel") -> void:
	mobility = UnitModel.normalize_mobility(mobility)
	if _board.get("incomingNeighbors") == null or _coverage.has(mobility):
		return
	connect_sources()
	# 12.6a：沿公路/铁路不限长度，`_grow_line_network()` 把整条线网都登记进
	# `_source_targets`；预计算必须覆盖这些目标及其邻格，不能只看 `_sources`，
	# 否则准备后的 has_trace 会比直接的 trace()/has_trace 少判。
	var target_hexes := {}
	var target_ids: Array = _source_targets.ids()
	for target: String in target_ids:
		target_hexes[target] = true
		for near: String in _neighbors_of(target):
			target_hexes[near] = true
	var targets: Array = target_hexes.keys()
	var direct: Variant = TracePath.incoming_coverage(targets, 5,
		Callable(self, "_incoming_of"),
		func(hex: String) -> bool: return allows(hex, mobility),
		func(from: String, to: String) -> Variant: return trace_cost(from, to, mobility))
	if direct == null:
		_coverage[mobility] = null
		return
	# 12.3c/12.3d：被未抵消敌方 ZOC 压制的轮式起点不能起算路径，只能从相邻格
	# 直达源（matching_exact，不叠第二次相邻）。反向覆盖的 allows 会跳过这些格，
	# 这里按 trace() 的受压制分支补回：相邻格 5MP 内能直达任一目标格即算覆盖。
	if mobility == "wheel" and not _unnegated.is_empty():
		var suppressed: Array = []
		for hex: String in _unnegated.keys():
			if eligible(hex):
				suppressed.append(hex)
		if not suppressed.is_empty():
			var exact: Variant = TracePath.incoming_coverage(target_ids, 5,
				Callable(self, "_incoming_of"),
				func(hex: String) -> bool: return allows(hex, mobility),
				func(from: String, to: String) -> Variant: return trace_cost(from, to, mobility))
			if exact == null:
				_coverage[mobility] = null
				return
			for hex: String in suppressed:
				for near: String in _neighbors_of(hex):
					if exact.has(near):
						direct[hex] = 0.0
						break
	if _hq_coverage == null:
		var supplied := {}
		for hq: Dictionary in _headquarters:
			if hq.get("selfContained") != true \
					and not _source_targets.intersects(draw_reach(str(hq.get("hex", "")), 5,
						str(hq.get("mobility", "wheel")))):
				continue
			for reached: String in draw_reach(str(hq.get("hex", "")), float(hq.throwRange),
					str(hq.get("mobility", "wheel"))):
				supplied[reached] = true
				for hex: String in _incoming_of(reached):
					if eligible(hex):
						supplied[hex] = true
		_hq_coverage = supplied
	for hex: String in _hq_coverage:
		direct[hex] = 0.0
	_coverage[mobility] = direct


func has_trace(hex: String, mobility := "wheel", unit: Dictionary = {}) -> bool:
	mobility = UnitModel.normalize_mobility(mobility)
	if not eligible(hex):
		return false
	if not unit.is_empty() and _hq_unit_allowed.is_valid():
		return not trace(hex, mobility, unit).is_empty()
	var prepared: Variant = _coverage.get(mobility)
	if prepared != null:
		return prepared.has(hex)
	# 12.3c 的“相邻即可”只放宽**单位本格**那一条格边，不能连着放宽两次。
	# 覆盖判定必须与实际来源枚举同一口径：列得出一个来源才算有补给，
	# 否则会出现“判定有补给、但补给面板上一条来源都报不出来”的格。
	return not trace(hex, mobility).is_empty()


func _trace_ok(hex: String, mobility: String) -> bool:
	# OCS v4.3 §4.5a-B：追溯补给的 ZOC 阻断只作用于「用轮式 MP 进入或离开某格」；
	# 步行/履带的单位与 HQ、延补队不受敌 ZOC 影响，仍可在 EZOC 内拖取。
	# 08 的 Scorpion 基准（无 roadCanTrace 回调）保留 TS 原语义，只在原生沿路模式生效。
	if _line_can.is_valid() and mobility == "wheel" and _unnegated.has(hex):
		return false
	var prepared: Variant = _coverage.get(mobility)
	if prepared != null:
		return prepared.has(hex)
	connect_sources()
	if _source_targets.intersects(reach(hex, 5, mobility)):
		return true
	for hq: Dictionary in headquarters_in_range(hex):
		if hq.get("selfContained") == true:
			return true
		if _source_targets.intersects(draw_reach(str(hq.get("hex", "")), 5, str(hq.get("mobility", "wheel")))):
			return true
	return false


## 3.3b-E 的具象补给边界限制只挂在 draw/throw 路径上；trace 路径不调用这些过滤。
## 3.3b-B 允许 Assigned HQ 待在所属方面军边界外，因此以它被编入的 Front 为基准：
## HQ 在界内，则两端都须在界内；HQ 在界外，则两端都须在界外。
func _front_allows(hq: Dictionary, hex: String) -> bool:
	var front := int(hq.get("assignedFront", 0))
	if front <= 0:
		return true
	var ownership: Dictionary = hq.get("frontOwnership", {})
	if ownership.is_empty():
		return true
	var hq_side := int(ownership.get(str(hq.get("hex", "")), 0))
	var target_side := int(ownership.get(hex, 0))
	if hq_side <= 0 or target_side <= 0:
		return true
	var hq_inside := hq_side == front
	return hq_inside == (target_side == front)


## 严格路径版：路径上的每个中间格都不得越过 Assigned HQ 的方面军边界。
func _front_reach(hq: Dictionary, origin: String, range: float, mobility: String) -> Dictionary:
	mobility = UnitModel.normalize_mobility(mobility)
	var key := "%s:%s:%s:%s" % [str(hq.get("id", "")), origin, range, mobility]
	if _front_reaches.has(key):
		return _front_reaches[key]
	var within: Dictionary = TracePath.trace_reach(origin, range,
		func(hex: String) -> bool: return allows(hex, mobility) and _front_allows(hq, hex),
		Callable(self, "_neighbors_of"),
		func(from: String, to: String) -> Variant: return trace_cost(from, to, mobility))
	_front_reaches[key] = within
	return within


func _can_throw_front(hq: Dictionary, hex: String) -> bool:
	# 同上：目标格不能在界外，哪怕它是投送半径末端的相邻格。
	if not _front_allows(hq, hex):
		return false
	var origin := str(hq.get("hex", ""))
	var within: Dictionary = draw_reach_front(hq, origin, float(hq.throwRange), hq.mobility)
	if blocked_origin(origin, hq.mobility):
		return within.has(hex)
	return _reaches(within, hex)


## 3.3b-E 边界版的起点可达集：HQ 自己落在被压制的格时同样只能从相邻格起算。
func draw_reach_front(hq: Dictionary, origin: String, range: float, mobility: String) -> Dictionary:
	if not blocked_origin(origin, mobility):
		return _front_reach(hq, origin, range, mobility)
	var within := {}
	for near: String in _neighbors_of(origin):
		var step := str(near)
		if not allows(step, mobility) or not _front_allows(hq, step):
			continue
		for hex: String in _front_reach(hq, step, range, mobility):
			within[str(hex)] = true
	return within


## OCS 12.3a：直接拖取算到补给站的距离，始终按轮式 MP 计。唯一例外是投递距离为
## 步行或履带的指挥部——它按印值对应的移动类型计距。单位自身印的机动类型（步行、
## 履带）不参与直接拖取计距，所以步兵也是按轮式 MP 走这条线（12.3d 的 ZOC 阻挡
## 因此也一并生效）。
func draw_mobility(unit_id: String, mobility: String) -> String:
	if unit_id.is_empty():
		return UnitModel.normalize_mobility(mobility)
	var own: Variant = _find_headquarter(unit_id)
	if own == null:
		own = _find_boundary_headquarter(unit_id)
	if own == null:
		return "wheel"
	return UnitModel.normalize_mobility(str(own.get("mobility", "wheel")))


func can_use_dump(location: String, source: String, mobility := "wheel", unit_id := "",
		unit: Dictionary = {}) -> bool:
	if not eligible(location) or not eligible(source):
		return false
	# 12.3a：直接拖取那一段按轮式 MP（或指挥部自己的投递距离类型）计距。
	mobility = draw_mobility(unit_id, mobility)
	var hq: Variant = _find_headquarter(unit_id)
	if hq == null:
		hq = _find_boundary_headquarter(unit_id)
	var direct_hq: Variant = hq if hq != null and str(hq.hex) == location else null
	if can_draw(location, source, mobility, direct_hq) and _direct_front_allows(unit_id, location, source):
		return true
	for candidate: Dictionary in headquarters_in_range(location):
		if not _hq_supplies_unit(candidate, unit):
			continue
		if not _front_allows(candidate, source):
			continue
		# 投送路径也要逐格判边界；只看 source/location 两个端点会漏掉绕出再绕回。
		if not _can_throw_front(candidate, location):
			continue
		if can_draw(candidate.hex, source, candidate.mobility, candidate):
			return true
	return false


func _direct_front_allows(unit_id: String, location: String, source: String) -> bool:
	if unit_id == "":
		return true
	var hq: Variant = _find_headquarter(unit_id)
	if hq == null:
		hq = _find_boundary_headquarter(unit_id)
	if hq == null or str(hq.hex) != location:
		return true
	return _front_allows(hq, source)


func can_draw_dump(location: String, source: String, mobility := "wheel", unit_id := "") -> bool:
	mobility = draw_mobility(unit_id, mobility)
	var hq: Variant = _find_headquarter(unit_id)
	if hq == null:
		hq = _find_boundary_headquarter(unit_id)
	var direct_hq: Variant = hq if hq != null and str(hq.hex) == location else null
	return eligible(location) and eligible(source) \
		and can_draw(location, source, mobility, direct_hq) and _direct_front_allows(unit_id, location, source)


func can_use_dump_via(hq_id: String, location: String, source: String, unit: Dictionary = {}) -> bool:
	var hq: Variant = _find_headquarter(hq_id)
	if hq == null or not eligible(hq.hex) or not eligible(location) or not eligible(source):
		return false
	if not _hq_supplies_unit(hq, unit):
		return false
	if not _front_allows(hq, source) or not _front_allows(hq, location):
		return false
	return can_draw(hq.hex, source, hq.mobility, hq) and _can_throw_front(hq, location)


## 这里是 3.4a / 3.3b-C 的“印刷投送距离”，不是具象补给投送语义；
## Assigned HQ 的跨边界限制只在 draw/throw 的 can_use_dump* 路径处理。
func in_throw_range(hq_id: String, location: String, unit: Dictionary = {}) -> bool:
	var hq: Variant = _find_headquarter(hq_id)
	if hq == null or not _hq_supplies_unit(hq, unit):
		return false
	return _can_throw(hq, location)


func _find_headquarter(hq_id: String) -> Variant:
	for hq: Dictionary in _headquarters:
		if str(hq.get("id", "")) == hq_id:
			return hq
	return null


## 战略模式 HQ 不能 throw，所以不在 `_headquarters`；但 3.3b-E 的 Assigned HQ
## 边界仍约束其 draw。单独查边界事实，避免把这类 HQ 混进普通 trace/throw 列表。
func _find_boundary_headquarter(hq_id: String) -> Variant:
	for hq: Dictionary in _boundary_headquarters:
		if str(hq.get("id", "")) == hq_id:
			return hq
	return null


func has_connected_unload_site(hex: String) -> bool:
	connect_sources()
	return _board.detrainable.call(hex) and _controlled.has(hex) and _rail_seen.has(hex)


## TTW 3.3a-A：该格是否在已接回补给源的铁路网内（不要求是卸车格）。
func has_connected_rail(hex: String) -> bool:
	connect_sources()
	return rail_accessible(hex) and _rail_seen.has(hex)
