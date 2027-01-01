extends RefCounted

const Result := preload("res://scripts/core/result.gd")
const Movement := preload("res://scripts/rules/series/actions/movement_actions.gd")
const Activity := preload("res://scripts/rules/series/ground_activity.gd")
const Stacking := preload("res://scripts/rules/series/stacking.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const LOCK_MESSAGE := "请先结束当前移动，再进行其他操作"


static func remaining(game: RefCounted, unit: Dictionary) -> float:
	return maxf(0, game.move_budget(unit) - float(game.state.spent.get(unit.id, 0)))


static func active(game: RefCounted) -> Array:
	return game.state.get("moving", [])


static func blocked() -> Dictionary:
	return Result.failure("move:unfinished", LOCK_MESSAGE)


static func can_continue(game: RefCounted, ids: Array) -> bool:
	var current := active(game)
	return current.is_empty() or (current.size() == ids.size() and current.all(func(id: String): return ids.has(id)))


static func plan(game: RefCounted, ids: Array) -> Dictionary:
	if ids.is_empty() or game.is_setup_open() or not can_continue(game, ids):
		return blocked()
	var origin := ""
	var plans := {}
	var members: Array = []
	for id: Variant in ids:
		if not id is String or plans.has(id) or not game.state.units.has(id):
			return Result.failure("move:ids", "移动名单中有重复或无效算子")
		var unit: Dictionary = game.state.units[id]
		if origin != "" and origin != unit.hex:
			return Result.failure("move:stack", "只能一起移动同格算子")
		origin = unit.hex
		var single: Dictionary = game.move_plan(id)
		if not single.ok:
			return single
		plans[id] = single.value
		members.append(unit)
	if ids.size() == 1:
		return Result.success({"paths": plans[ids[0]].paths, "costs": plans[ids[0]].costs, "members": plans})
	return _paths(game, members, plans, origin)


## 不同机动类型必须沿同一条路径行军。每格保留互不占优的各枚 MP 开销组合。
static func _paths(game: RefCounted, members: Array, plans: Dictionary, origin: String) -> Dictionary:
	var initial := {}
	var budgets := {}
	var routes := {}
	for u: Dictionary in members:
		initial[u.id] = 0.0
		budgets[u.id] = remaining(game, u)
		routes[u.id] = {"costs": {}, "stops": plans[u.id].stops}
	var queue: Array = [{"path": [origin], "mp": initial}]
	var frontier := {origin: [initial]}
	var paths := {}
	var costs := {}
	var index := 0
	while index < queue.size():
		var node: Dictionary = queue[index]
		index += 1
		var here: String = node.path.back()
		if not frontier[here].has(node.mp):
			continue
		for hex: String in game.board.neighbors_of(here):
			if node.path.has(hex):
				continue
			var mp := {}
			var score := 0.0
			for u: Dictionary in members:
				var id: String = u.id
				if not plans[id].costs.has(hex) or plans[id].stops.has(here):
					break
				var raw: Variant = game.board.cost(here, hex, u.mobility)
				if raw == null or node.mp[id] >= budgets[id]:
					break
				var cost: float = budgets[id] if raw is String else node.mp[id] + float(raw) \
					+ game._trainbusting_surcharge(u.side, u.mobility, hex)
				if cost > budgets[id]:
					if not Activity.minimum_move_step(node.path.size() - 1, game.state.spent.has(id)):
						break
					cost = budgets[id]
				mp[id] = cost
				score = maxf(score, cost / float(budgets[id]))
			if mp.size() != members.size():
				continue
			var prior: Array = frontier.get(hex, [])
			if prior.any(func(other: Dictionary): return _dominates(other, mp)):
				continue
			frontier[hex] = prior.filter(func(other: Dictionary): return not _dominates(mp, other))
			frontier[hex].append(mp)
			var path: Array = node.path + [hex]
			queue.append({"path": path, "mp": mp})
			if score < float(costs.get(hex, INF)):
				costs[hex] = score
				paths[hex] = path
				for id: String in mp:
					routes[id].costs[hex] = mp[id]
	for row: Dictionary in routes.values():
		row.paths = paths
	return Result.success({"paths": paths, "costs": costs, "members": routes})


static func _dominates(a: Dictionary, b: Dictionary) -> bool:
	for id: String in a:
		if a[id] > b[id]:
			return false
	return true


static func move(game: RefCounted, ids: Array, target: String) -> Dictionary:
	var planned := plan(game, ids)
	if not planned.ok:
		return planned
	if not planned.value.paths.has(target):
		return Result.failure("move:unreachable", "所选算子无法沿共同路径到达该格")
	for id: String in ids:
		var step := Movement.apply_move_plan(game._action_context(), id, target, planned.value.members[id])
		if not step.ok:
			return step
		game._run_action(step)
		game.destroy_construction_on_entry(game.state.units[id], target)
	if str(game._breakdown_window().get("timing", "")) == "startMove":
		game._close_breakdown_window()
	if game.state.phase == Phase.MOVEMENT and game.actor() == "axis":
		game.state["axisUnitMoved"] = true
	update(game, ids)
	return Result.success(true)


static func update(game: RefCounted, ids: Array) -> void:
	var moving: Array = []
	var needs_finish := false
	for id: String in ids:
		var unit: Dictionary = game.state.units.get(id, {})
		if unit.is_empty() or unit.hex == "" or game.state.stopped.has(id):
			continue
		if remaining(game, unit) <= 0:
			game.state.stopped[id] = true
			continue
		moving.append(id)
		if not game.is_transport_point(unit):
			needs_finish = true
	game.state["moving"] = moving if needs_finish else []
	game.clear_caches()


## 行军逐枚停车/运输点暂停：只把该枚移出当前移动组；最后一枚停下自动收窗。
## 战斗单位停车写 stopped，运输点只暂停（不写 stopped，之后可再分段移动）。
static func stop_member(game: RefCounted, id: String) -> Dictionary:
	var current := active(game)
	if current.is_empty() or not current.has(id):
		return Result.failure("move:member", "该单位不在移动中")
	var unit: Dictionary = game.state.units.get(id, {})
	if unit.is_empty():
		return Result.failure("move:member", "找不到单位")
	var rest: Array = current.filter(func(other: Variant) -> bool: return str(other) != id)
	var transport: bool = game.is_transport_point(unit)
	if transport:
		game.state.moving = rest
		update(game, rest)
		game._log("%s 暂停移动" % str(unit.get("name", id)))
	else:
		game.state.stopped[id] = true
		update(game, rest)
		game._log("%s 停车" % str(unit.get("name", id)))
	game.clear_caches()
	return Result.success(true)


static func finish(game: RefCounted) -> Dictionary:
	if active(game).is_empty() or not game.state.pending.is_empty():
		return Result.failure("move:finish", "当前没有可结束的移动")
	for id: String in active(game):
		if not game.is_transport_point(game.state.units[id]):
			game.state.stopped[id] = true
	game.state["moving"] = []
	game.clear_caches()
	game._log("结束移动")
	return Result.success(true)


static func overrun_refused(game: RefCounted, u: Dictionary, target: String) -> bool:
	if (not active(game).is_empty() and not active(game).has(u.id)) or game.state.get("stopped", {}).has(u.id) \
			or u.get("locked", false) or remaining(game, u) < 3.0:
		return true
	if game.board.is_source(target, Phase.other_side(u.side)):
		return true
	var step: Variant = game.board.cost(u.hex, target, u.mobility)
	if step == null or step is String or float(step) + game._trainbusting_surcharge(u.side, u.mobility, target) > 3.0:
		return true
	var total := 0.0
	for other: Dictionary in game.units_at(u.hex):
		if other.get("combat", false):
			total += maxf(0.0, float(other.get("printedRe", 0)) - float(other.get("stepsLost", 0)))
	return total > Stacking.limit()
