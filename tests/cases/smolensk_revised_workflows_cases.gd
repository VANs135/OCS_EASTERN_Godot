extends RefCounted

const Match := preload("res://works/smolensk/runtime/match.gd")
const MatchSession := preload("res://scripts/session/match_session.gd")
const Supply := preload("res://works/smolensk/runtime/supply.gd")
const Air := preload("res://works/smolensk/runtime/air_planning.gd")
const FireSupport := preload("res://works/smolensk/rules/fire_support.gd")
const Cache := preload("res://works/smolensk/rules/supply_cache.gd")
const Tables := preload("res://scripts/rules/series/table_loader.gd")
const Crt := preload("res://scripts/rules/series/crt.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var opened := Match.start(42)
	expect.call(opened.ok, "选择撤退和补给缓存具备原生开局")
	if not opened.ok:
		return
	_retreat(opened.value, expect)
	_forage(Match.start(42).value, expect)
	_air(Match.start(42).value, expect)
	var table := Tables.load_table("barrage", [Crt.series_table_dir()], "OCS v4.3 §10.0")
	expect.call(table.ok, "火力缓存使用通规炮击表")
	if not table.ok:
		return
	var downgraded := Cache.shells(table.value.value, 26, 1, 2, 0, 2, true)
	expect.call(downgraded.ok and downgraded.value.initialColumn == 7 and downgraded.value.affordableColumn == 4
		and downgraded.value.shellsPaidT == 2, "26 点炮兵仅用一枚缓存时降至 8–11 列")
	var mixed := Cache.shells(table.value.value, 26, 1, 2, 2, 2, true)
	expect.call(mixed.ok and mixed.value.affordableColumn == 7 and mixed.value.spT == 2, "缓存可与 2T 补给混付")
	expect.call(not Cache.shells(table.value.value, 26, 1, 2, 4, 2, false).ok, "非 HQ 投递不可花弹药缓存")

	var artillery := {"side": "axis", "phase": "combat", "artilleryHexes": ["19.29"],
		"markers": 1, "heldMarkers": 2, "availableT": 0, "shellsPerMarkerT": 2, "usesHqThrow": true,
		"density": 2, "terrain": "Open", "spotter": true}
	var volley := FireSupport.artillery_plan(opened.value.compiled, table.value.value, artillery,
		[{"id": "sample-arty", "strength": 26}])
	expect.call(volley.ok and volley.value.label == "8-11", "火炮计划由缓存支付后按通规取列")
	if volley.ok:
		var result := FireSupport.artillery_outcome(table.value.value, volley.value, [6, 6])
		expect.call(result.ok and result.value.code == str(table.value.value.matrix[10][4]), "炮击双骰取末行")


static func _air(game: RefCounted, expect: Callable) -> void:
	game.advance()
	var success := false
	var short := false
	for unit: Dictionary in game.state.units.values():
		if unit.kind != "aircraft" or unit.side != "axis" or not unit.hex.is_empty():
			continue
		var plan := Air.plan(game, "barrage", [unit.id], "19.28")
		if not plan.ok:
			continue
		success = success or plan.value.aircraft[unit.id].distance == 48
		for hex: String in game.board.area:
			if int(game.board.cells[hex].col) < 21:
				continue
			var distant := Air.plan(game, "trainbusting", [unit.id], hex)
			if distant.get("errorCode") == "smolensk:air-range":
				short = true
				break
		var denied := Air.plan(game, "barrage", [unit.id, unit.id], "19.28")
		expect.call(not denied.ok, "飞机不能重复编入任务")
	expect.call(success and short, "实盘空军航程含西缘 30 格，短程飞机被拒")


static func _retreat(game: RefCounted, expect: Callable) -> void:
	var attack := ""
	var defender := ""
	for unit: Dictionary in game.state.units.values():
		if unit.kind != "ground":
			continue
		if unit.hex == "14.27" and unit.side == "axis":
			attack = unit.id
		if unit.hex == "19.28" and unit.side == "soviet":
			defender = unit.id
	expect.call(not attack.is_empty() and not defender.is_empty(), "真实盘面有撤退测试双方")
	if attack.is_empty() or defender.is_empty():
		return
	game.state.units[attack].hex = "19.29"
	game.state.phase = "combat"
	game.state.pending = {"hex": "19.28", "code": "Ao1", "attacker": {"loss": 0, "option": 1},
		"defender": {"loss": 0, "option": 0}, "attackers": [attack], "defenders": [defender],
		"attackerLead": attack, "defenderLead": defender, "disorganize": false, "exploit": null}
	var session := MatchSession.from_match(game)
	var dice_before: Dictionary = game.state.rng.duplicate()
	var selected := _command(session, {"type": "combat-settle", "attackingLosses": 0, "defendingLosses": 0})
	expect.call(selected.ok and game.state.pending.get("kind") == "retreat"
		and selected.value.pending.kind == "retreat" and session.revision() == 1, "会话结算后投影进入撤退决策")
	if not selected.ok or game.state.pending.get("kind") != "retreat":
		return
	var routes: Array = game.state.pending.routes
	expect.call(routes.size() > 1 and not game.advance().ok, "多个合法退路等待选择，阶段锁定")
	var bad_route := _command(session, {"type": "combat-retreat", "path": ["19.29", "19.28"]})
	expect.call(not bad_route.ok and session.revision() == 1, "非法撤退路线不推进会话修订")
	var route: Array = routes[-1]
	var id: String = game.state.pending.unitId
	var applied := _command(session, {"type": "combat-retreat", "path": route})
	expect.call(applied.ok and applied.value.pending.is_empty() and session.revision() == 2
		and game.state.rng == dice_before,
		"路线确认后继续结算，不重掷战斗骰")
	if game.state.units.has(id):
		expect.call(game.state.units[id].hex == route.back(), "算子落到所选退路终点")


static func _forage(game: RefCounted, expect: Callable) -> void:
	game.advance()
	game.board.supply_sources = {"axisLive": [], "sovietLive": []}
	game.advance()
	var supply := Supply.forage_options(game)
	expect.call(game.state.supplyCaches.axis == 2 and not supply.is_empty(), "斯摩棱斯克首次断补 HQ 可花开局 2 枚缓存")
	if supply.is_empty():
		return
	var selected: Dictionary = supply[0]
	var session := MatchSession.from_match(game)
	var forage := {"type": "supply-forage", "unitId": selected.hqId}
	var used := _command(session, forage)
	expect.call(used.ok and used.value.supplyCaches.axis == 1 and used.value.supplyCaches.soviet == 2,
		"只扣执行方一枚缓存")
	expect.call(game.state.forageUnits.has(selected.hqId) and not _command(session, forage).ok
		and session.revision() == 1,
		"覆盖 HQ，禁止同一 HQ 在回合中重复使用")


static func _command(session: RefCounted, action: Dictionary) -> Dictionary:
	return session.dispatch({"kind": "command", "revision": session.revision(), "action": action})
