extends RefCounted

const Match := preload("res://works/smolensk/runtime/match.gd")
const Setup := preload("res://works/smolensk/runtime/setup_placement.gd")
const Supply := preload("res://works/smolensk/runtime/supply.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Session := preload("res://scripts/session/match_session.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var game: RefCounted = Match.start(1977, "01-smolensk-campaign").value
	var hq: Dictionary = game.units_at("03.07")[0]
	expect.call(game.units_at("03.07").size() == 1 and hq.side == "axis" and hq.hq, "03.07 无苏军混入")
	expect.call(not game.setup_move_unit(hq.id, "03.08").ok and not game.setup_flip_unit(hq.id).ok \
		and not game.setup_toggle_reserve(hq.id).ok, "固定初设禁止拖动、翻面、改预备")
	expect.call(game.confirm_setup().ok and game.actor() == "soviet", "轴心固定初设可确认")
	expect.call(Setup.pending(game, "soviet") == 30 and not game.confirm_setup().ok, "苏方不得跳过初设")
	var stocks: Array = []
	for unit: Dictionary in Setup.items(game, "soviet"):
		if unit.kind == "sp":
			stocks.append(unit)
			continue
		var targets := Setup.candidates(game, unit)
		expect.call(not targets.has("03.07") and not game.setup_move_unit(unit.id, "03.07").ok, "苏军不可部署到敌方 HQ")
		if unit.setupRule.type == "relative_hex":
			expect.call(targets.has("34.21") and not targets.has("34.22"), "第二锚点的三格边界")
		expect.call(not targets.is_empty() and game.setup_move_unit(unit.id, targets.keys()[0]).ok, "逐枚放置")
	expect.call(not game.confirm_setup().ok and Setup.pending(game, "soviet") == 13, "SP 也必须布设")
	for stock: Dictionary in stocks:
		var targets := Setup.candidates(game, stock).keys()
		expect.call(not targets.is_empty() and game.setup_move_unit(stock.id, targets[0]).ok, "放置 SP")
	var sp: Dictionary = stocks.back()
	var eligible := Setup.candidates(game, sp).keys()
	var total := _tokens(game)
	expect.call(game.setup_move_unit(sp.id, eligible.back()).ok and total == _tokens(game), "重新分配不会复制 SP")
	expect.call(game.confirm_setup().ok and not game.is_setup_open(), "双方均已完成初设")
	game.state.phase = Phase.SUPPLY
	Supply.open(game)
	var report := Supply.assess(game).filter(func(row: Dictionary): return row.unitId == hq.id)
	expect.call(report.size() == 1 and report[0].status == "inSupply", "第 24 军 HQ 实际结算有补给")
	var net: RefCounted = game.board.supply_network(game.state, "axis")
	expect.call(game.board.active_source_hexes(game.state, "axis").has("01.07") and \
		net.trace("03.07").any(func(row: Dictionary): return row.source == "01.07"), "03.07 连通 01.07")
	expect.call(not game.fuel_unit(hq.id, "axis:hex:03.07", "hq").ok, "补给阶段不提供批量加油")
	_fuel(game, hq.id, expect)
	_tolerant(expect)


static func _tokens(game: RefCounted) -> int:
	var total := 0
	for dump: Dictionary in game.state.dumps.values():
		total += int(dump.tokens)
	return total


static func _fuel(game: RefCounted, hq_id: String, expect: Callable) -> void:
	game.state.phase = Phase.MOVEMENT
	var members: Array = game.units_at("14.27").filter(func(u: Dictionary): return u.get("formation") == "20 Mtr Div")
	var truck: Dictionary = members.filter(func(u: Dictionary): return u.kind == "transport")[0]
	var leader: Dictionary = members.filter(func(u: Dictionary): return u.get("mobility") == "leg")[0]
	var session := Session.from_match(game)
	var request := {"kind": "command", "action": {"type": "fuel", "method": "formation",
		"unitId": leader.id, "source": truck.id}}
	expect.call(session.dispatch(request).ok, "20 摩从步行面成员执行编队加油")
	expect.call(game.state.units[truck.id].cargo == truck.cargo - 4, "编制卡车实扣 1 SP")
	for member: Dictionary in members:
		if member.get("combat", false):
			expect.call(game.state.units[member.id].get("bulkFuel") == "formation", "同一编队获得油料")
	expect.call(not session.dispatch(request).ok, "已付编队不能重复扣款")
	expect.call(session.undo() and game.state.units[truck.id].cargo == truck.cargo \
		and not game.state.units[leader.id].fueled, "撤回恢复油料及全部单位状态")
	var stock := "axis:hex:03.07"
	var before := int(game.state.dumps[stock].tokens)
	# 给 HQ 同格放一个独立单位和一个编队单位，另一个独立单位留在投送距离外。
	for test: String in ["independent", "attached", "far"]:
		var copy: Dictionary = game.state.units[leader.id].duplicate(true)
		copy.id = test
		copy.hex = "14.27" if test == "far" else "03.07"
		copy.formation = leader.formation if test == "attached" else ""
		game.state.units[test] = copy
	expect.call(not game.fuel_unit(leader.id, stock, "hq").ok, "非 HQ 不能执行指挥部加油")
	expect.call(game.fuel_unit(hq_id, stock, "hq").ok and game.state.dumps[stock].tokens == before - 4, "HQ 加油实扣 1 SP")
	expect.call(game.state.units[hq_id].fueled and game.state.units.independent.fueled and \
		not game.state.units.attached.fueled and not game.state.units.far.fueled, "只覆盖 HQ 和范围内独立单位")
	expect.call(not game.fuel_unit(hq_id, stock, "hq").ok, "指挥部不能重复扣款")
	game.BulkFuel.expire(game.state, "soviet")
	expect.call(game.state.units[hq_id].fueled, "保留到己方清理阶段")
	game.BulkFuel.expire(game.state, "axis")
	expect.call(not game.state.units[hq_id].fueled and not game.state.units.independent.fueled, "清理后供油标记消失")


static func _tolerant(expect: Callable) -> void:
	var game: RefCounted = Match.start(1977, "03-late-july-start").value
	for turn in range(2):
		for u: Dictionary in Setup.items(game, game.actor()):
			if u.hex == "":
				var targets := Setup.candidates(game, u)
				if not targets.is_empty():
					game.setup_move_unit(u.id, targets.keys()[0])
		if game.actor() == "axis":
			expect.call(not game.confirm_setup().ok, "34.17 超堆叠须散开")
			for u: Dictionary in game.units_at("34.17"):
				if u.get("setupRule", {}).get("type") == "tolerant" and u.printedRe >= 1:
					var options := Setup.candidates(game, u)
					expect.call(not game.setup_move_unit(u.id, "34.19").ok, "† 不能移出一格")
					expect.call(not options.is_empty() and game.setup_move_unit(u.id, options.keys()[0]).ok, "† 可移至邻格")
					break
		expect.call(game.confirm_setup().ok, "后期剧本完成初设")
