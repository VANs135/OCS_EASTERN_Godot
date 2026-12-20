extends RefCounted

const Match := preload("res://works/smolensk/runtime/match.gd")
const MatchSession := preload("res://scripts/session/match_session.gd")
const Supply := preload("res://works/smolensk/runtime/supply.gd")
const Air := preload("res://works/smolensk/runtime/air_planning.gd")
const FireSupport := preload("res://works/smolensk/rules/fire_support.gd")
const Cache := preload("res://works/smolensk/rules/supply_cache.gd")
const Tables := preload("res://scripts/rules/series/table_loader.gd")
const Crt := preload("res://scripts/rules/series/crt.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const CombatSupply := preload("res://scripts/rules/series/combat_supply.gd")
const LandCombat := preload("res://works/smolensk/runtime/land_combat.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var opened := Match.start(42)
	expect.call(opened.ok, "选择撤退和补给缓存具备原生开局")
	if not opened.ok:
		return
	_retreat(opened.value, expect)
	_forage(Match.start(42).value, expect)
	_air(Match.start(42).value, expect)
	_air_trainbusting(Match.start(42).value, expect)
	_barrage_outcome(Match.start(42).value, expect)
	_barrage_interaction(Match.start(42).value, expect)
	_combat_ledger(Match.start(42).value, expect)
	_supply_extenders(Match.start(42).value, expect)
	var table := Tables.load_table("barrage", [Crt.series_table_dir()], "OCS v4.3 §10.0")
	expect.call(table.ok, "火力缓存使用通规轰炸表")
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
		expect.call(result.ok and result.value.code == str(table.value.value.matrix[10][4]), "轰炸双骰取末行")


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


static func _air_trainbusting(game: RefCounted, expect: Callable) -> void:
	game.advance()
	var actor: String = game.actor()
	for unit: Dictionary in game.state.units.values():
		if unit.kind != "aircraft" or unit.side != actor or unit.get("active", false) != true \
				or not str(unit.get("hex", "")).is_empty():
			continue
		for hex: String in game.board.area:
			if not Air.plan(game, "trainbusting", [unit.id], hex).ok:
				continue
			var executed: Dictionary = game.execute_air_mission("trainbusting", [unit.id], hex)
			expect.call(executed.ok, "实盘可执行空军运输破坏任务")
			var placed := false
			for marker: Dictionary in game.trainbusting_markers():
				if marker.get("hex") == hex and marker.get("side") == actor and marker.get("cause") == "airMission":
					placed = true
			expect.call(placed, "空军运输破坏任务放置运输破坏标记")
			expect.call(game.state.units[unit.id].get("active", false) == false, "空军任务后飞机转为未激活")
			return
	expect.call(false, "实盘存在可执行的空军运输破坏任务")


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


static func _barrage_interaction(game: RefCounted, expect: Callable) -> void:
	game.advance()
	var move_candidates: Array = game.artillery_candidates()
	expect.call(not move_candidates.is_empty(), "炮兵候选由射程与轰炸值筛出")
	var early: Dictionary = game.artillery_barrage_preview([move_candidates[0].id], "00.00")
	expect.call(not early.ok and early.errorCode == "smolensk:barrage-window", "移动阶段不可执行地面炮击")
	game.state.phase = "combat"
	var candidates: Array = game.artillery_candidates()
	if candidates.is_empty():
		return
	var battery: Dictionary = candidates[0]
	var target := ""
	var plan: Dictionary = {}
	for row: Dictionary in candidates:
		for enemy: Dictionary in game.state.units.values():
			if enemy.get("side") == "axis" or enemy.get("combat", false) != true or enemy.get("hex", "") == "":
				continue
			var preview: Dictionary = game.artillery_barrage_preview([row.id], enemy.hex)
			if preview.ok:
				battery = row
				target = str(enemy.hex)
				plan = preview.value
				if plan.sources.size() >= 2:
					break
		if not target.is_empty() and plan.get("sources", []).size() >= 2:
			break
	expect.call(not target.is_empty() and plan.get("cost", 0) > 0
		and int(plan.get("initialColumn", -1)) >= 0 and not plan.sources.is_empty(),
		"炮击预览产出初始列、移位后列、费用与补给来源")
	if target.is_empty() or plan.sources.is_empty():
		return
	var invalid: Dictionary = game.artillery_barrage([battery.id], target, "no-such-source")
	expect.call(not invalid.ok and invalid.errorCode == "smolensk:barrage-supply"
		and not game.state.barraged.has(game._barrage_hex_key(target))
		and not game.state.spent.has(battery.id), "非法补给来源不扣款且不占地格炮击额度")
	var sources: Array = plan.sources
	var chosen: Dictionary = sources[-1]
	var before_tokens := int(chosen.tokens)
	var fired: Dictionary = game.artillery_barrage([battery.id], target, str(chosen.id))
	expect.call(fired.ok and str(fired.value.get("source", "")) == str(chosen.id)
		and game.state.spent.has(battery.id)
		and game.state.barraged.has(game._barrage_hex_key(target)),
		"炮击按所选来源付款并占据本阶段该格炮击额度")
	var after_tokens := int(game.state.dumps[chosen.id].tokens) if game.state.dumps.has(chosen.id) \
		else int(game.state.units[chosen.id].cargo)
	expect.call(after_tokens == before_tokens - int(plan.cost), "炮击费用从所选来源扣除")
	var again: Dictionary = game.artillery_barrage_preview([battery.id], target)
	expect.call(not again.ok and again.errorCode == "smolensk:barrage-hex", "同阶段同一目标格仅可轰炸一次")


static func _barrage_outcome(game: RefCounted, expect: Callable) -> void:
	var loss4: Dictionary = BarrageResolution.outcome_code("1/2", {"halfDie": 4})
	var loss3: Dictionary = BarrageResolution.outcome_code("1/2", {"halfDie": 3})
	expect.call(loss4.ok and bool(loss4.value.dg) and int(loss4.value.stepLosses) == 1,
		"1/2 取整骰 4–6 损 1 步并 DG")
	expect.call(loss3.ok and bool(loss3.value.dg) and int(loss3.value.stepLosses) == 0,
		"1/2 取整骰 1–3 只 DG")
	var direct: Dictionary = BarrageResolution.outcome_code("[1/2]", {"hedgehogLevel": 3, "kind": "artillery"})
	expect.call(direct.ok and bool(direct.value.dg) and not bool(direct.value.needsHalfDie)
		and int(direct.value.stepLosses) == 0, "等级 ≥3 环形工事内 [1/2] 直接视为 DG")
	var air_direct: Dictionary = BarrageResolution.outcome_code("[1/2]", {"kind": "air"})
	expect.call(air_direct.ok and bool(air_direct.value.dg) and not bool(air_direct.value.needsHalfDie),
		"飞机轰炸 [1/2] 直接视为 DG")
	var target := ""
	var victim_id := ""
	var before := 0
	for unit: Dictionary in game.state.units.values():
		if unit.side == "soviet" and unit.get("combat", false) and int(unit.get("steps", 0)) > 0 \
				and not unit.hex.is_empty() and unit.kind != "aircraft":
			target = unit.hex
			victim_id = unit.id
			before = int(unit.get("stepsLost", 0))
			break
	expect.call(target != "", "实盘存在炮击目标格")
	if target == "":
		return
	var hit: Dictionary = game._apply_barrage_code("1", target, "soviet", "artillery", 0, true)
	expect.call(hit.ok and bool(hit.value.dg) and int(hit.value.stepLosses) == 1
		and int(hit.value.destroyed.size()) <= 1, "炮击数值结果损 1 步并 DG")
	var after := before
	if game.state.units.has(victim_id):
		after = int(game.state.units[victim_id].get("stepsLost", 0))
	else:
		for entry: Variant in game.state.deadPile:
			if entry is Dictionary and str(entry.get("id", "")) == victim_id:
				after = int(entry.get("stepsLost", 0))
	expect.call(after - before == 1, "炮击减步同步写入 stepsLost")
	expect.call(game.units_at(target).filter(func(unit: Dictionary) -> bool:
		return unit.side == "soviet" and unit.get("combat", false) and not unit.get("disorganized", false)).is_empty(),
		"炮击 DG 落到目标格全部战斗单位")
	var disorg: Dictionary = BarrageResolution.outcome_code("DG")
	expect.call(disorg.ok and bool(disorg.value.dg) and int(disorg.value.stepLosses) == 0, "DG 结果只置 DG 不损步")
	expect.call(not bool(BarrageResolution.outcome_code("junk").ok), "无法解析的轰炸结果码被拒绝")


static func _combat_ledger(game: RefCounted, expect: Callable) -> void:
	var defender: Dictionary = {}
	for unit: Dictionary in game.units_at("19.28"):
		if unit.side == "soviet" and unit.get("combat", false):
			defender = unit
			break
	var attackers: Array = game.state.units.values().filter(func(unit: Dictionary):
		return unit.side == "axis" and unit.kind == "ground" and unit.get("attackCapable", false) \
			and int(unit.get("steps", 0)) > 0)
	expect.call(not defender.is_empty() and attackers.size() >= 2, "实盘存在两家可分别付款的攻方与守军")
	if defender.is_empty() or attackers.size() < 2:
		return
	var first: Dictionary = attackers[0]
	var second: Dictionary = attackers[1]
	first.hex = "19.29"
	second.hex = "19.29"
	game.state.phase = "combat"
	game.state.pending = {}
	game.state.attacked = {}
	game.state.dumps["axis:hex:19.29"] = {"side": "axis", "location": "hex", "hex": "19.29", "tokens": 10}
	game.state.dumps["axis:hex:20.29"] = {"side": "axis", "location": "hex", "hex": "20.29", "tokens": 10}
	game.state.dumps["soviet:hex:19.28"] = {"side": "soviet", "location": "hex", "hex": "19.28", "tokens": 10}
	var cost_first := CombatSupply.attack_supply_cost(first)
	var cost_second := CombatSupply.attack_supply_cost(second)
	var defense_cost := CombatSupply.defensive_supply_cost([defender])
	var defenders: Array = [str(defender.id)]
	var incomplete: Dictionary = LandCombat.roll(game, [first.id, second.id], "19.28", "", "",
		str(first.id), str(defender.id),
		[{"unitId": first.id, "dumpId": "axis:hex:19.29", "tokens": cost_first}], [],
		[{"dumpId": "soviet:hex:19.28", "tokens": defense_cost}], [])
	expect.call(not incomplete.ok, "缺一枚攻方补给的付款计划被拒")
	expect.call(int(game.state.dumps["axis:hex:19.29"].tokens) == 10
		and int(game.state.dumps["axis:hex:20.29"].tokens) == 10
		and int(game.state.dumps["soviet:hex:19.28"].tokens) == 10,
		"付款失败不扣任何补给（账本未提交）")
	var valid: Dictionary = LandCombat.roll(game, [first.id, second.id], "19.28", "", "",
		str(first.id), str(defender.id),
		[{"unitId": first.id, "dumpId": "axis:hex:19.29", "tokens": cost_first},
		 {"unitId": second.id, "dumpId": "axis:hex:20.29", "tokens": cost_second}], [],
		[{"dumpId": "soviet:hex:19.28", "tokens": defense_cost}], [])
	expect.call(valid.ok, "逐单位攻击补给与守方付款可分别来自不同补给站 %s" % valid.get("errorMessage", ""))
	expect.call(int(game.state.dumps["axis:hex:19.29"].tokens) == 10 - cost_first
		and int(game.state.dumps["axis:hex:20.29"].tokens) == 10 - cost_second
		and int(game.state.dumps["soviet:hex:19.28"].tokens) == 10 - defense_cost,
		"攻方逐单位付款与守方整堆付款分别扣到各自补给站")


static func _supply_extenders(game: RefCounted, expect: Callable) -> void:
	var before: RefCounted = game.board.supply_network(game.state, "axis")
	var remote := ""
	for hex: String in game.board.area:
		if not before.has_trace(hex, "leg") and not game.board.cells[hex].has("city"):
			remote = hex
			break
	expect.call(remote != "", "实盘存在仅靠延补队才能连通的远端格")
	if remote == "":
		return
	expect.call(before.trace(remote, "leg").is_empty(), "无延补队时远端格不通补给")
	var link := {"hex": remote, "range": 999.0, "mobility": "leg"}
	game.state.extenders = [link]
	var after: RefCounted = game.board.supply_network(game.state, "axis")
	expect.call(after.can_connect_extender(link), "补给网络接收状态中的延补队并判定可连接")
	expect.call(after.has_trace(remote, "leg"), "延补队所在格成为追溯补给源")
	game.state.extenders = []


static func _command(session: RefCounted, action: Dictionary) -> Dictionary:
	return session.dispatch({"kind": "command", "revision": session.revision(), "action": action})
