extends RefCounted

## 图外盒、初设与 14.2a 机位。通过实际 SMO 会话和剧本检查落盘及拒绝后的状态。
const Match := preload("res://works/smolensk/runtime/match.gd")
const Basing := preload("res://works/smolensk/runtime/air_basing.gd")
const Session := preload("res://scripts/session/match_session.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Arrivals := preload("res://works/smolensk/runtime/arrivals.gd")
const CAMPAIGN := "01-smolensk-campaign"
const HOME := "02.02"
const OTHER := "01.19"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://works/smolensk/scenarios/registry.json"))
	for item: Dictionary in registry.scenarios:
		var loaded := Match.start(1977, item.scenarioId)
		expect.call(loaded.ok, "%s 可开局" % item.scenarioId)
		if not loaded.ok:
			continue
		var game: RefCounted = loaded.value
		for side: String in ["axis", "soviet"]:
			expect.call(Basing.validate_setup(game, side).ok, "%s %s 所有驻机合法" % [item.scenarioId, side])
		if item.number in [5, 6]:
			var boxed: Array = game.state.units.values().filter(func(u: Dictionary) -> bool:
				return u.kind == "aircraft" and u.side == "soviet" and u.active and u.hex == "" and u.box == "air")
			expect.call(boxed.size() == 4, "24 架激活飞机，图内 20 架，余 4 架在盒内")
	_setup(expect)
	_transfer(expect)
	_replacement(expect)


static func _planes(game: RefCounted) -> Array:
	return game.state.units.values().filter(func(u: Dictionary) -> bool: return u.kind == "aircraft" and u.side == "axis")


static func _send(session: RefCounted, id: String, target: String) -> Dictionary:
	return session.dispatch({"kind": "command", "revision": session.revision(),
		"action": {"type": "setup-move", "unitId": id, "target": target}})


static func _setup(expect: Callable) -> void:
	var game: RefCounted = Match.start(1977, CAMPAIGN).value
	var planes := _planes(game)
	var s := Session.from_match(game)
	var id: String = planes[0].id
	for invalid: String in ["", "00.99", "24.24", "15.10"]:
		expect.call(not _send(s, id, invalid).ok and game.state.units[id].hex == HOME and not s.can_undo(),
			"拒绝越界、无机场和敌方机场 %s" % invalid)
	expect.call(not _send(s, "land-80", Basing.BOX).ok, "地面单位不能进入空军盒")
	expect.call(_send(s, id, Basing.BOX).ok and game.state.units[id].box == "air" and game.state.units[id].hex == "",
		"图内飞机可入盒")
	expect.call(not game.refit_air_box().ok, "初设时不能免费整备")
	expect.call(_send(s, id, OTHER).ok and not game.state.units[id].active and game.state.units[id].box == "",
		"出盒时保留非激活状态")
	expect.call(s.undo() and game.state.units[id].hex == "" and game.state.units[id].box == "air",
		"撤回出盒同时恢复位置与盒标记")
	for level: int in [1, 2, 3, 0]:
		game = Match.start(1977, CAMPAIGN).value
		planes = _planes(game)
		var base: Dictionary = game.state.airBases.filter(func(b: Dictionary) -> bool: return b.hex == HOME)[0]
		base.level = maxi(1, level)
		base.airstrip = level == 0
		var limit := 4 + level
		for i: int in range(limit + 1):
			planes[i].active = true
			planes[i].hex = OTHER if i >= limit - 1 else HOME
		s = Session.from_match(game)
		expect.call(_send(s, planes[limit - 1].id, HOME).ok, "等级 %d 可放至上限" % level)
		expect.call(not _send(s, planes[limit].id, HOME).ok and game.state.units[planes[limit].id].hex == OTHER,
			"等级 %d 拒绝第 %d 架" % [level, limit + 1])
		expect.call(game.refit_capacity(HOME) == 0, "满员基地整备机位为零")
		expect.call(_send(s, planes[-1].id, Basing.BOX).ok and _send(s, planes[-1].id, HOME).ok,
			"未激活飞机不占机位")
		game.state.units[planes[limit].id].hex = HOME
		expect.call(not game.confirm_setup().ok and game.actor() == "axis", "超限存量不能确认初设")


static func _transfer(expect: Callable) -> void:
	var game: RefCounted = Match.start(1977, CAMPAIGN).value
	game.state.setupFinished = true
	game.state.phasing = "axis"
	game.state.phase = Phase.MOVEMENT
	var planes := _planes(game)
	for i: int in range(6):
		planes[i].active = true
		planes[i].hex = OTHER if i >= 4 else HOME
	var pair := [planes[4].id, planes[5].id]
	var before: Dictionary = game.state.duplicate(true)
	expect.call(not game.air_mission_plan("base-transfer", pair, HOME).ok, "仅余一个机位时拒绝两架战斗机")
	expect.call(not game.execute_air_mission("base-transfer", pair, HOME).ok and game.state == before,
		"转场整批拒绝，飞机和骰序不变")
	expect.call(game.execute_air_mission("base-transfer", pair, Basing.BOX).ok, "两架战斗机转入图外机场")
	expect.call(not game.execute_air_mission("base-transfer", pair, HOME).ok, "从图外出发也受目标容量限制")
	expect.call(game.execute_air_mission("base-transfer", [pair[0]], HOME).ok and Basing.active_at(game.state.units, HOME) == 5,
		"图外战斗机按实际航程转回并保持激活")
	var bomber: Dictionary = game.state.units[planes[13].id]
	bomber.active = true
	bomber.hex = OTHER
	expect.call(game.execute_air_mission("base-transfer", [bomber.id], HOME).ok and not game.state.units[bomber.id].active,
		"转场后非激活的轰炸机不占机位")


static func _replacement(expect: Callable) -> void:
	var game: RefCounted = Match.start(1977, CAMPAIGN).value
	game.state.setupFinished = true
	game.state.phasing = "axis"
	game.state.phase = Phase.REINFORCEMENT
	var planes := _planes(game)
	for i: int in range(5):
		planes[i].active = true
	var casualty: Dictionary = planes[0].duplicate(true)
	casualty.id = "test-fighter"
	casualty.steps = 0
	game.state.deadPile.append(casualty)
	game.state.replHoldings.axis.ftr = 3
	var key := "dead:%d" % (game.state.deadPile.size() - 1)
	var before: Dictionary = game.state.duplicate(true)
	expect.call(not game.rebuild_hexes(key).has(HOME) and not game.rebuild_unit(key, HOME, 1).ok and game.state == before,
		"满员时重建不扣补员，不动死亡堆")
	expect.call(game.rebuild_unit(key, Basing.BOX, 1).ok and game.state.units[casualty.id].box == "air"
		and game.state.units[casualty.id].hex == "", "死亡堆飞机可以在图外机场重建")
	var demand := {"raw": "Bf.109", "copies": 2}
	var size: int = game.state.units.size()
	expect.call(not Arrivals._place_aircraft(game, "axis", demand, 0, HOME, planes[0].definitionId, false).ok
		and game.state.units.size() == size, "增援超限整批拒绝")
	expect.call(Arrivals._place_aircraft(game, "axis", demand, 0, "", planes[0].definitionId, true).ok
		and game.state.units.size() == size + 2, "图外增援不受图内机位限制")
