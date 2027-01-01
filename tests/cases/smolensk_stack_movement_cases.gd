extends RefCounted

const Match := preload("res://works/smolensk/runtime/match.gd")
const March := preload("res://works/smolensk/runtime/stack_movement.gd")
const Setup := preload("res://works/smolensk/runtime/setup_placement.gd")
const Combat := preload("res://works/smolensk/runtime/land_combat.gd")
const Session := preload("res://scripts/session/match_session.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_batch(expect)
	_air(expect)
	_march(expect)
	_transport(expect)
	_assault(expect, 1)
	_assault(expect, 5)


static func _send(session: RefCounted, action: Dictionary) -> Dictionary:
	return session.dispatch({"kind": "command", "action": action})


static func _batch(expect: Callable) -> void:
	var game: RefCounted = Match.start(1977, "01-smolensk-campaign").value
	game.confirm_setup()
	var session := Session.from_match(game)
	var units := Setup.items(game, "soviet")
	var first := units.filter(func(u: Dictionary): return u.setupRule.type == "relative_hex")
	var second := units.filter(func(u: Dictionary): return u.setupRule.type == "any_hq")
	var before: Dictionary = game.state.duplicate(true)
	var action := {"type": "setup-move", "unitIds": [first[1].id, second[0].id], "target": "34.17"}
	expect.call(not _send(session, action).ok and game.state == before, "批量初设中途失败时完整回滚")
	action.unitIds = [first[0].id, first[1].id]
	expect.call(_send(session, action).ok and game.state.units[first[0].id].hex == "34.17" \
		and game.state.units[first[1].id].hex == "34.17", "批量初设同格落位")
	expect.call(session.undo() and game.state == before, "批量初设整组撤回")


static func _air(expect: Callable) -> void:
	for kind: String in ["barrage", "hip-shoot"]:
		var game: RefCounted = Match.start(1977, "00-vitebsk").value
		game.advance()
		game.state.weather.air = "normal"
		game.state.weather.flight = "normal"
		game.state.units["land-39"].hex = "19.29"
		game.state.dumps = {}
		for unit: Dictionary in game.state.units.values():
			if unit.has("cargo"):
				unit.cargo = 0
		var result: Dictionary = game.execute_air_mission(kind, ["plane-47"], "19.28")
		expect.call(result.ok and result.value.get("cost", -1) == 0 and game.state.dumps.is_empty(),
			"%s 无地面补给可出击 %s" % [kind, result.get("errorMessage", "")])


static func _march(expect: Callable) -> void:
	var game: RefCounted = Match.start(1977, "00-vitebsk").value
	game.advance()
	var session := Session.from_match(game)
	var ids := ["land-39", "land-40"]
	var plan := March.plan(game, ids)
	var destination := "15.27"
	var action := {"type": "move", "unitIds": ids, "target": destination}
	var before: Dictionary = game.state.duplicate(true)
	expect.call(not _send(session, {"type": "move", "unitIds": [ids[0], ids[0]], "target": destination}).ok,
		"重复算子不可一起移动")
	expect.call(not _send(session, {"type": "move", "unitIds": [ids[0], "transport-22"], "target": destination}).ok,
		"异格算子不可一起移动")
	expect.call(_send(session, action).ok and game.state.moving == ids, "整堆移动后保持选中")
	for id: String in ids:
		expect.call(game.state.units[id].hex == destination and game.state.spent[id] == plan.value.members[id].costs[destination],
			"整堆同行且逐枚扣 MP")
	var revision: int = session.revision()
	for other: Dictionary in [{"type": "move", "unitId": "land-41", "target": destination},
			{"type": "advance"}, {"type": "air-mission", "kind": "hip-shoot"}, {"type": "flip", "unitId": "land-41"}]:
		var result := _send(session, other)
		expect.call(not result.ok and result.errorCode == "move:unfinished" and session.revision() == revision,
			"正在移动时禁止 %s" % other.type)
	expect.call(session.undo() and game.state == before, "撤回到移动前解除移动锁")
	expect.call(_send(session, action).ok and _send(session, {"type": "finish-move"}).ok, "结束堆叠移动")
	expect.call(not game.move_plan(ids[0]).ok and not game.move_plan(ids[1]).ok and game.move_plan("land-41").ok,
		"已结束单位不能续移，其他单位可行动")
	expect.call(session.undo() and session.undo(), "撤回结束及移动")
	action.target = "14.28"
	expect.call(_send(session, action).ok and game.state.moving.is_empty() and game.state.stopped.has(ids[0]),
		"耗尽 MA 自动结束，无须再次点结束")


static func _transport(expect: Callable) -> void:
	var game: RefCounted = Match.start(1977, "00-vitebsk").value
	game.advance()
	var id := "transport-22"
	var origin: String = game.state.units[id].hex
	var target: String = game.move_plan(id).value.paths.keys()[0]
	expect.call(game.move_unit(id, target).ok and game.state.moving.is_empty(), "马车可暂停移动")
	var spent := float(game.state.spent[id])
	expect.call(game.move_plan("land-39").ok and game.move_unit(id, origin).ok and game.state.spent[id] > spent,
		"运输点分段移动累计耗点")
	for i in range(30):
		var next := target if game.state.units[id].hex == origin else origin
		if not game.move_unit(id, next).ok:
			break
	expect.call(game.state.spent[id] <= game.move_budget(game.state.units[id]) and not game.move_unit(id,
		target if game.state.units[id].hex == origin else origin).ok, "马车不可超过阶段总 MA")


static func _assault(expect: Callable, seed: int) -> void:
	var game: RefCounted = Match.start(seed, "00-vitebsk").value
	game.advance()
	var ids := ["land-38", "land-39"]
	for id: String in ids:
		var u: Dictionary = game.state.units[id]
		u.hex = "19.30"
		u.allowance = 9.0
		u.fueled = true
	game.state.dumps["axis:hex:19.29"] = {"hex": "19.29", "location": "hex", "tokens": 50, "side": "axis"}
	var defenders: Array = game.units_at("19.28").filter(func(u: Dictionary): return u.get("combat", false))
	for unit: Dictionary in defenders.slice(1):
		game.state.units.erase(unit.id)
	defenders[0].steps = 1
	game._snapshot_phase_origins()
	expect.call(March.move(game, ids, "19.29").ok, "突袭前移动至邻格")
	var cost: Dictionary = game.state.spent.duplicate()
	expect.call(Combat.overrun_options(game, "19.28").value.byOrigin.has("19.29"), "离开阶段起点仍可突袭")
	var rolled := Combat.overrun_roll(game, ids, "19.28", "axis:hex:19.29", "", ids[0], defenders[0].id)
	expect.call(rolled.ok and game.state.pending.overrun, "使用突袭奇袭表")
	if not rolled.ok:
		return
	var d: Dictionary = game.state.pending.defender
	expect.call(Combat.settle(game, 0, mini(int(d.option), maxi(0, 1 - int(d.loss)))).ok, "结算突袭")
	for id: String in ids:
		expect.call(game.state.spent[id] == cost[id] + 3.0, "突袭只扣 3 MP")
	if seed == 1:
		expect.call(game.state.moving.is_empty() and game.state.stopped.has(ids[1]), "攻方撤退终止移动")
	else:
		expect.call(game.state.pending.is_empty() and game.state.units[ids[1]].hex == "19.28" \
			and game.state.moving == [ids[1]] and game.move_plan(ids[1]).ok, "胜利免费推进，幸存者保留移动")
		expect.call(not game.state.attacked.has("movement:19.28"), "突袭不锁定同一目标格")
