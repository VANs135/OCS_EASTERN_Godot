extends RefCounted

## 移动阶段侧栏走子：`scorpion_view._append_move_menu` 的行必须与「原始地形/阻挡」推出的可达邻格
## 一致——两步各自独立算（视图走 GroundMove.check，用例走 TerrainCost + 敌情），任何漂移都会红。

const JsonFile := preload("res://scripts/data/json_file.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const ScorpionMatch := preload("res://works/third-winter/scenarios/08-korsun-pocket/scorpion_match.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const SpPayment := preload("res://works/third-winter/rules/sp_payment.gd")
const Fuel := preload("res://works/third-winter/rules/fuel.gd")
const GroundMove := preload("res://works/third-winter/rules/ground_move.gd")
const PhaseFlow := preload("res://works/third-winter/rules/phase_flow.gd")
const SeriesGroundActivity := preload("res://scripts/rules/series/ground_activity.gd")
const SupplyPosition := preload("res://works/third-winter/rules/supply_position.gd")
const GroundModeActions := preload("res://works/third-winter/rules/ground_mode_actions.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")

const OPENING_REL := "works/third-winter/data/packs/08-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := _read_json(OPENING_REL)
	if bundle.is_empty():
		expect.call(false, "08 数据包可读（移动侧栏）")
		return
	var opening: Dictionary = bundle.get("opening", {})
	var state := {
		"kind": "playing",
		"turn": {"number": 1, "weather": {"ground": "freeze", "flight": "clear"}},
		"cursor": {"turn": 1, "phasing": "axis", "phase": "movement", "retention": 0},
		"units": (opening.get("units", {}) as Dictionary).duplicate(true),
		"dumps": (opening.get("dumps", {}) as Dictionary).duplicate(true),
		"pieces": [],
		"moved": [],
		"railControl": {},
		"rng": {"seed": 19440126, "state": 3682571752, "drawCount": 0},
	}
	var blocked := _blocked_hexes(state, bundle, "axis")
	var picked := _pick_unit(state, bundle, blocked)
	if picked.is_empty():
		expect.call(false, "初设里有能在移动阶段走一格的轴心步兵")
		return
	var unit_id := str(picked.get("id", ""))
	var from := str(picked.get("hex", ""))
	var expected: Array = _expected_targets(bundle, picked, from, blocked)
	expect.call(expected.size() > 0, "样例单位至少有一个可达邻格")
	var menu: Array = ScorpionView.menu_entries(state, "axis", {"unitId": unit_id, "hex": str(expected[0])}, bundle)
	var offers: Array = _move_offers(menu)
	expect.call(offers.size() == 1 and str((offers[0].get("path", []) as Array)[0]) == str(expected[0]),
		"点可达邻格给出唯一移动行 · %s" % str(expected[0]))
	## 点不可达的邻格与点自身格都不出移动行。
	var blocked_neighbor := _blocked_neighbor(state, bundle, picked, blocked)
	if not blocked_neighbor.is_empty():
		var blocked_menu: Array = ScorpionView.menu_entries(state, "axis",
			{"unitId": unit_id, "hex": blocked_neighbor}, bundle)
		expect.call(_move_offers(blocked_menu).is_empty(), "点被挡邻格不列移动行 · " + blocked_neighbor)
	var own_menu: Array = ScorpionView.menu_entries(state, "axis", {"unitId": unit_id, "hex": from}, bundle)
	expect.call(_move_offers(own_menu).is_empty(), "点自身格不列移动行")
	for hex: String in expected:
		var res := _submit(state, bundle, {"type": "ground-move", "unitId": unit_id, "path": [hex]})
		expect.call(bool(res.get("ok", false)), "侧栏行可直接提交 · %s → %s %s"
			% [from, hex, str(res.get("errorCode", ""))])
		if not res.get("ok", false):
			break
	## 已动过的算子不再列行。
	var spent := state.duplicate(true)
	(spent["moved"] as Array).append(unit_id)
	var spent_menu: Array = ScorpionView.menu_entries(spent, "axis", {"unitId": unit_id, "hex": str(expected[0])}, bundle)
	expect.call(_move_offers(spent_menu).is_empty(), "已移动算子不列移动行")
	## 解冻天气（非 freeze）不列行，规则也会拒。
	var thaw := state.duplicate(true)
	(thaw["turn"]["weather"] as Dictionary)["ground"] = "thaw"
	var thaw_menu: Array = ScorpionView.menu_entries(thaw, "axis", {"unitId": unit_id, "hex": str(expected[0])}, bundle)
	expect.call(_move_offers(thaw_menu).is_empty(), "解冻天气不列移动行")
	_capture_on_entry(ctx, bundle, state.duplicate(true), blocked)
	_fuel_rows(ctx, bundle, state, blocked)
	_trainbusting_movement(ctx, bundle, state, blocked)
	_trainbusting_cleanup(ctx, bundle, state)
	_hedgehog_markers(ctx, bundle, state)
	_minimum_move(ctx, bundle, state, picked, expected)
	_enemy_source_enterable(ctx, bundle, state)
	_strat_mode(ctx, bundle, state, blocked)
	_zoc_negation_lock(ctx, bundle, state)


## OCS 4.5b —— 抵消债记在格上：本阶段借过抵消的格，最后那枚战斗单位不能再走；
## 另有战斗单位接手、或敌方 ZOC 消失后即可走。
static func _zoc_negation_lock(ctx: Dictionary, bundle: Dictionary, state: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var board := SupplyPosition.position(state["units"], state.get("railControl", {}), "axis", bundle)
	var zoc: Array = board.get("enemyZoc", [])
	var probe := state.duplicate(true)
	probe["moved"] = []
	var unit_id := ""
	var hex := ""
	for id: String in probe["units"]:
		var unit: Dictionary = probe["units"][id]
		if str(unit.get("side", "")) != "axis" or unit.get("combat") != true:
			continue
		if UnitModel.normalize_mobility(str(unit.get("mobility", ""))) != "wheel":
			continue
		var at := str(unit.get("hex", ""))
		if not zoc.has(at):
			continue
		var alone := true
		for other: String in probe["units"]:
			if other == id or str(probe["units"][other].get("side", "")) != "axis" \
					or probe["units"][other].get("combat") != true:
				continue
			if str(probe["units"][other].get("hex", "")) == at:
				alone = false
				break
		if alone:
			unit_id = id
			hex = at
			break
	## 初设里没有现成的「单独处在敌方 ZOC 的轴心轮式战斗单位」时，把它摆到一个空着的 ZOC 格上。
	if unit_id == "":
		for candidate: String in probe["units"]:
			var unit: Dictionary = probe["units"][candidate]
			if str(unit.get("side", "")) != "axis" or unit.get("combat") != true:
				continue
			if UnitModel.normalize_mobility(str(unit.get("mobility", ""))) != "wheel":
				continue
			for zoc_hex: Variant in zoc:
				var occupied := false
				for other: String in probe["units"]:
					if str(probe["units"][other].get("hex", "")) == str(zoc_hex):
						occupied = true
						break
				if occupied:
					continue
				unit_id = candidate
				hex = str(zoc_hex)
				break
			if unit_id != "":
				break
	expect.call(unit_id != "", "有单独处在敌方 ZOC 的轴心轮式战斗单位可用于用例")
	if unit_id == "":
		return
	probe["units"][unit_id]["hex"] = hex
	# 08 里轴心轮式单位印的移动力为 0（越野受限），用例只关心 4.5b 的抵消债，给它一点移动力。
	probe["units"][unit_id]["allowance"] = 2.0
	probe["units"][unit_id]["fueled"] = true
	probe["groundActivity"] = {"turn": 1, "phasing": "axis", "phase": "movement",
		"spent": {}, "airlifted": [], "zocNegated": [{"hex": hex, "units": [unit_id]}]}
	var target := ""
	for to: Variant in (bundle.get("view", {}).get("mapGraph", {}).get("neighbors", {}) as Dictionary).get(hex, []):
		if not (board.get("enemyCombat", []) as Array).has(str(to)):
			target = str(to)
			break
	expect.call(target != "", "该格有可走的邻格")
	if target == "":
		return
	var locked := GroundMove.check(probe, "axis", unit_id, [target], bundle)
	expect.call(str(locked.get("errorCode", "")) == "movement_zoc_negation",
		"4.5b 承诺者不能走 · %s" % str(locked.get("errorCode", "")))
	## 新调进格的单位不是借道时的承诺者，不能替原承诺者解套。
	var relay := probe.duplicate(true)
	var relay_id := ""
	for id: String in relay["units"]:
		var unit: Dictionary = relay["units"][id]
		if id != unit_id and str(unit.get("side", "")) == "axis" and unit.get("combat") == true \
				and str(unit.get("hex", "")) != hex:
			relay_id = id
			break
	if relay_id != "":
		relay["units"][relay_id]["hex"] = hex
		relay["units"][relay_id]["fueled"] = true
		var shared := GroundMove.check(relay, "axis", unit_id, [target], bundle)
		expect.call(str(shared.get("errorCode", "")) == "movement_zoc_negation",
			"4.5b 新调进格的友军不能替原承诺者解套 · %s" % str(shared.get("errorCode", "")))
		## 借道时就在场的第二名战斗单位才是合法接手者。
		var paired := probe.duplicate(true)
		paired["units"][relay_id]["hex"] = hex
		paired["units"][relay_id]["fueled"] = true
		paired["groundActivity"]["zocNegated"] = [{"hex": hex, "units": [unit_id, relay_id]}]
		var handed := GroundMove.check(paired, "axis", unit_id, [target], bundle)
		expect.call(str(handed.get("errorCode", "")) != "movement_zoc_negation",
			"4.5b 另一名在场承诺者顶着时该单位可走 · %s" % str(handed.get("errorCode", "")))
	## 徒步/履带单位同样受承诺锁：08 不再只锁轮式。
	var leg_id := ""
	for id: String in probe["units"]:
		var unit: Dictionary = probe["units"][id]
		if id != unit_id and str(unit.get("side", "")) == "axis" and unit.get("combat") == true \
				and UnitModel.normalize_mobility(str(unit.get("mobility", ""))) == "leg":
			leg_id = id
			break
	if leg_id == "":
		for id: String in probe["units"]:
			var unit: Dictionary = probe["units"][id]
			if id != unit_id and str(unit.get("side", "")) == "axis" and unit.get("combat") == true \
					and UnitModel.normalize_mobility(str(unit.get("mobility", ""))) != "wheel":
				leg_id = id
				break
	if leg_id != "":
		var leg := probe.duplicate(true)
		leg["units"][leg_id]["hex"] = hex
		leg["units"][leg_id]["allowance"] = 2.0
		leg["units"][leg_id]["fueled"] = true
		leg["groundActivity"]["zocNegated"] = [{"hex": hex, "units": [leg_id]}]
		var leg_locked := GroundMove.check(leg, "axis", leg_id, [target], bundle)
		expect.call(str(leg_locked.get("errorCode", "")) == "movement_zoc_negation",
			"4.5b 徒步承诺者也受锁 · %s" % str(leg_locked.get("errorCode", "")))
	## 换阶段后账本清空，承诺解除。
	var cleared := probe.duplicate(true)
	cleared["groundActivity"] = {"turn": 1, "phasing": "axis", "phase": "movement",
		"spent": {}, "airlifted": [], "zocNegated": []}
	var freed := GroundMove.check(cleared, "axis", unit_id, [target], bundle)
	expect.call(str(freed.get("errorCode", "")) != "movement_zoc_negation",
		"4.5b 账本清空后不再按抵消限制 · %s" % str(freed.get("errorCode", "")))


## OCS 5.8 —— 战略模式：移动面朝上、2 倍 MA、不得进入原始敌方 ZOC、须在有 trace 的格结束。
static func _strat_mode(ctx: Dictionary, bundle: Dictionary, state: Dictionary, blocked: Array) -> void:
	var expect: Callable = ctx.expect
	var picked := _pick_unit(state, bundle, blocked)
	if picked.is_empty():
		expect.call(false, "战略模式用例需要一个轴心步行战斗单位")
		return
	var unit_id := str(picked.get("id", ""))
	var from := str(picked.get("hex", ""))
	var probe := state.duplicate(true)
	var unit: Dictionary = (probe["units"] as Dictionary)[unit_id]
	unit["moveMode"] = true
	unit["strat"] = true
	unit["fueled"] = true
	probe["moved"] = []
	var printed := float(unit.get("allowance", 0))
	expect.call(is_equal_approx(SeriesGroundActivity.allowance(unit, "movement"),
		printed * 2.0), "5.8 战略模式移动力翻倍 · %s" % str(SeriesGroundActivity.allowance(unit, "movement")))
	var board := SupplyPosition.position(probe["units"], probe.get("railControl", {}), "axis", bundle)
	var zoc: Array = board.get("enemyZoc", [])
	var network := SupplyPosition.trace_network(probe, "axis", bundle)
	var mobility := str(unit.get("mobility", "leg"))
	var into_zoc := ""
	var off_trace := ""
	for hex: Variant in (bundle.get("view", {}).get("mapGraph", {}).get("neighbors", {}) as Dictionary).get(from, []):
		var to := str(hex)
		if into_zoc.is_empty() and zoc.has(to) and not blocked.has(to):
			into_zoc = to
		if off_trace.is_empty() and not zoc.has(to) and not blocked.has(to) and not network.has_trace(to, mobility):
			off_trace = to
	if not into_zoc.is_empty():
		var zoc_res := GroundMove.check(probe, "axis", unit_id, [into_zoc], bundle)
		expect.call(str(zoc_res.get("errorCode", "")) == "movement_strategic_zoc",
			"5.8 战略模式不得进入敌方 ZOC · %s《%s》" % [into_zoc, str(zoc_res.get("errorCode", ""))])
	else:
		expect.call(false, "战略模式用例单位应有敌方 ZOC 邻格")
	if not off_trace.is_empty():
		var trace_res := GroundMove.check(probe, "axis", unit_id, [off_trace], bundle)
		expect.call(str(trace_res.get("errorCode", "")) == "movement_strategic_trace",
			"5.8 战略模式须在有 trace 的格结束 · %s《%s》" % [off_trace, str(trace_res.get("errorCode", ""))])
	## 5.8a：位于敌方 ZOC 的轴心单位不能进入战略模式（通规判决，作品层不另写门禁）。
	var in_zoc := ""
	for id: String in probe.get("units", {}):
		var candidate: Dictionary = probe["units"][id]
		if str(candidate.get("side", "")) == "axis" and candidate.get("combat") == true \
				and zoc.has(str(candidate.get("hex", ""))):
			in_zoc = id
			break
	if in_zoc != "":
		var refused: Dictionary = GroundModeActions.set_ground_mode(state.duplicate(true), "axis",
			{"unitId": in_zoc, "face": "strat"}, bundle)
		expect.call(not refused.ok and str(refused.get("errorCode", "")) == "mode_switch",
			"5.8a 敌方 ZOC 内不能进入战略模式 · %s" % str(refused.get("message", "")))
	else:
		expect.call(false, "应有位于敌方 ZOC 的轴心战斗单位")
	## 非战略模式的两条限制都不触发：同一格以普通移动面进入时不受 ZOC/ trace 收尾限制。
	var plain := probe.duplicate(true)
	plain["units"][unit_id].erase("strat")
	if not into_zoc.is_empty():
		var plain_res := GroundMove.check(plain, "axis", unit_id, [into_zoc], bundle)
		expect.call(str(plain_res.get("errorCode", "")) != "movement_strategic_zoc",
			"5.8 非战略模式不受该条限制 · %s" % str(plain_res.get("errorCode", "")))


## OCS 4.5/6.3 —— 只有敌方战斗单位占据的格阻挡移动。08 的苏军补给源有 12 格没有单位驻守，
## 旧实现把这些格也当阻挡，等于凭印值补给源位置造了一条"禁入线"。
static func _enemy_source_enterable(ctx: Dictionary, bundle: Dictionary, state: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var sources: Array = bundle.get("view", {}).get("supplySources", {}).get("soviet", [])
	var graph: Dictionary = bundle.get("view", {}).get("mapGraph", {})
	var held: Dictionary = {}
	for id: String in state.get("units", {}):
		var holder: Dictionary = (state["units"] as Dictionary)[id]
		if str(holder.get("side", "")) == "soviet" and holder.get("combat") == true:
			held[str(holder.get("hex", ""))] = true
	var target := ""
	var approach := ""
	for hex: String in sources:
		if held.has(hex):
			continue
		var neighbors: Array = graph.get("neighbors", {}).get(hex, [])
		if neighbors.is_empty():
			continue
		target = hex
		approach = str(neighbors[0])
		break
	if target.is_empty():
		expect.call(false, "08 苏军补给源应有带相邻格的格")
		return
	var probe := state.duplicate(true)
	var unit_id := ""
	for id: String in probe.get("units", {}):
		var candidate: Dictionary = (probe["units"] as Dictionary)[id]
		if str(candidate.get("side", "")) == "axis" and candidate.get("combat") == true \
				and str(candidate.get("mobility", "")) == "leg":
			unit_id = id
			break
	if unit_id.is_empty():
		expect.call(false, "08 初设应有轴心步行战斗单位")
		return
	var mover: Dictionary = (probe["units"] as Dictionary)[unit_id]
	mover["hex"] = approach
	mover["moveMode"] = true
	mover["fueled"] = true
	probe["moved"] = []
	var res := GroundMove.check(probe, "axis", unit_id, [target], bundle)
	expect.call(str(res.get("errorCode", "")) != "movement_blocked",
		"敌方补给源格不阻挡进入 · %s《%s》" % [target, str(res.get("errorCode", ""))])


## OCS v4.3 §6.1c 最小移动：MP 不足也能走进一格，但必须停在该格，不能借这一格连走。
static func _minimum_move(ctx: Dictionary, bundle: Dictionary, state: Dictionary,
		picked: Dictionary, expected: Array) -> void:
	var expect: Callable = ctx.expect
	if expected.is_empty():
		expect.call(false, "最小移动需要至少一个可达邻格")
		return
	var probe := state.duplicate(true)
	var unit_id := str(picked.get("id", ""))
	var unit: Dictionary = (probe["units"] as Dictionary).get(unit_id, {})
	unit["allowance"] = 0.5
	unit["moveMode"] = true
	unit["fueled"] = true
	unit.erase("disorganized")
	unit.erase("exploit")
	unit.erase("reserve")
	var target := str(expected[0])
	var one := GroundMove.check(probe, "axis", unit_id, [target], bundle)
	expect.call(bool(one.get("ok", false)),
		"6.1c 最小移动：首步 MP 不足仍可进一格 · %s" % str(one.get("errorCode", "")))
	expect.call(is_equal_approx(float(one.get("spent", 0.0)), 0.5),
		"6.1c 最小移动只耗尽剩余 MP · %s" % str(one.get("spent", 0.0)))
	var two := GroundMove.check(probe, "axis", unit_id, [target, str(picked.get("hex", ""))], bundle)
	expect.call(str(two.get("errorCode", "")) == "movement_allowance",
		"6.1c 最小移动不能连走两格 · %s" % str(two.get("errorCode", "")))


## OCS 16.0 — 盘面环形工事等级要画成标记，等级和归属都不能丢。
static func _hedgehog_markers(ctx: Dictionary, bundle: Dictionary, state: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var hex := "s15.14"
	var marked: Dictionary = state.duplicate(true)
	marked["hedgehogs"] = {hex: {"side": "axis", "level": 2}}
	var shown: Dictionary = {}
	for stack: Dictionary in ScorpionView.map_stacks(marked, bundle):
		if str(stack.get("hex", "")) != hex:
			continue
		for page: Array in stack.get("pages", []):
			for counter: Dictionary in page:
				if str(counter.get("id", "")) == "hedgehog:" + hex:
					shown = counter
	expect.call(not shown.is_empty() and str(shown.get("label", "")) == "轴心 2 级环形工事",
		"环形工事标记出现在地图 %s · %s" % [hex, str(shown.get("label", ""))])
	expect.call(not str(shown.get("asset", "")).is_empty(), "环形工事标记带印刷面")


## OCS 14.8b-c — 运输破坏标记只妨碍对方：地面移动进格多付 1 MP，同一格多枚标记也只加一次。
static func _trainbusting_movement(ctx: Dictionary, bundle: Dictionary, state: Dictionary, blocked: Array) -> void:
	var expect: Callable = ctx.expect
	var picked := _pick_unit(state, bundle, blocked)
	if picked.is_empty():
		expect.call(false, "初设里有可移动单位，用于运输破坏取费")
		return
	var unit_id := str(picked.get("id", ""))
	var from := str(picked.get("hex", ""))
	var targets := _expected_targets(bundle, picked, from, blocked)
	if targets.is_empty():
		expect.call(false, "运输破坏取费需要至少一个可达邻格")
		return
	var target := str(targets[0])
	var base := GroundMove.check(state, "axis", unit_id, [target], bundle)
	if not base.ok or not (base.spent is int or base.spent is float):
		expect.call(false, "运输破坏取费基线应是一步数值移动")
		return
	var marked := state.duplicate(true)
	marked["trainbusting"] = [{"hex": target, "side": "soviet"}]
	var with_marker := GroundMove.check(marked, "axis", unit_id, [target], bundle)
	expect.call(with_marker.ok and float(with_marker.spent) == float(base.spent) + 1.0,
		"敌方运输破坏标记使进格多付 1 MP · %s → %s" % [base.spent, with_marker.spent])
	## 多枚同格标记不叠加。
	marked["trainbusting"] = [{"hex": target, "side": "soviet"}, {"hex": target, "side": "soviet"}]
	var doubled := GroundMove.check(marked, "axis", unit_id, [target], bundle)
	expect.call(doubled.ok and float(doubled.spent) == float(base.spent) + 1.0,
		"同格多枚运输破坏标记仍只加 1 MP")
	## 自家标记不妨碍自家移动。
	marked["trainbusting"] = [{"hex": target, "side": "axis"}]
	var own := GroundMove.check(marked, "axis", unit_id, [target], bundle)
	expect.call(own.ok and float(own.spent) == float(base.spent),
		"己方运输破坏标记不妨碍己方移动")
	# OCS 14.8b — 标记是盘面计数器，地图叠层要能画出来。
	marked["trainbusting"] = [{"hex": target, "side": "soviet"}]
	var shown := false
	for stack: Dictionary in ScorpionView.map_stacks(marked, bundle):
		for counter: Dictionary in (stack.get("pages", []) as Array)[0]:
			if str(counter.get("id", "")) == "trainbusting:soviet:" + target:
				shown = true
	expect.call(shown, "敌方运输破坏标记出现在地图 %s 的叠层" % target)


## OCS 14.8d — 清理阶段移除对方放的运输破坏标记，保留己方放的标记。
static func _trainbusting_cleanup(ctx: Dictionary, bundle: Dictionary, state: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var cleanup := state.duplicate(true)
	cleanup.cursor = {"turn": 1, "first": "axis", "phasing": "axis", "phase": "cleanup", "retention": 0}
	cleanup.turn = {"number": 1, "weather": {"ground": "freeze", "flight": "clear"},
		"step": {"kind": "player-turn"}}
	cleanup["trainbusting"] = [{"hex": "s5.12", "side": "axis"}, {"hex": "s5.11", "side": "soviet"}]
	var res: Dictionary = PhaseFlow.apply(cleanup, "axis", {"type": "complete-cleanup"}, bundle)
	expect.call(res.ok, "清理阶段可推进 · " + str(res.get("errorCode", "")))
	if not res.ok:
		return
	var kept: Array = res.value.get("trainbusting", [])
	expect.call(kept.size() == 1 and str((kept[0] as Dictionary).get("side", "")) == "axis",
		"清理移除对方运输破坏标记、保留己方标记")


## 9.14 — 走到敌方补给站格必须当场挂起夺取窗口，结算后堆消失、历史留痕。
static func _capture_on_entry(ctx: Dictionary, bundle: Dictionary, state: Dictionary, blocked: Array) -> void:
	var expect: Callable = ctx.expect
	var graph: Dictionary = bundle.get("view", {}).get("mapGraph", {})
	var neighbors: Dictionary = graph.get("neighbors", {})
	## 初设里未必有「攻击单位贴着敌堆」的局面，这里把一个合格单位摆到邻格、再在邻格放一堆敌方补给，
	## 只补局面不碰规则：刻意造出的正是 9.14「走进有敌堆的格」。
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if str(unit.get("side", "")) != "axis" or unit.get("attackCapable") != true \
				or unit.get("reserve") != null or int(unit.get("allowance", 0)) <= 0:
			continue
		for near: Variant in neighbors.get(str(unit.get("hex", "")), []):
			var target := str(near)
			if blocked.has(target) or (state.get("dumps", {}) as Dictionary).has("soviet:hex:" + target):
				continue
			var probe := state.duplicate(true)
			probe.units[id].fueled = true
			probe.dumps["soviet:hex:" + target] = {"side": "soviet", "tokens": 2, "location": "on-map"}
			if not GroundMove.check(probe, "axis", id, [target], bundle).ok:
				continue
			var res := _submit(probe, bundle, {"type": "ground-move", "unitId": id, "path": [target]})
			expect.call(bool(res.get("ok", false)), "踩敌堆的移动成功并挂起夺取 · "
				+ str(res.get("errorCode", "")))
			if not res.get("ok", false):
				return
			var next: Dictionary = res.value.record.state
			expect.call(next.get("capture") == null, "只有补给站的夺取当场结清，不留待决窗口")
			expect.call(not (next.get("dumps", {}) as Dictionary).has("soviet:hex:" + target),
				"夺取后敌方补给站立即消失")
			var history: Array = next.get("captureHistory", [])
			expect.call(history.size() == 1 and str((history[0] as Dictionary).get("hex", "")) == target
				and (history[0] as Dictionary).get("dump") != null, "夺取历史记下该格与补给站结果")
			expect.call(next.get("moved", []).has(id), "进格夺取后算子仍计入本阶段已动")
			expect.call(str(next.units.get(id, {}).get("hex", "")) == target, "算子停在夺取格")
			return
	expect.call(false, "初设里找不到可贴着敌方补给站的攻击单位")


## 机械面：需油单位只列带 `fuelDumpId` 的行，付 1T 后能走、油源少 1T；不需要油时回到普通行。
static func _fuel_rows(ctx: Dictionary, bundle: Dictionary, state: Dictionary, blocked: Array) -> void:
	var expect: Callable = ctx.expect
	var picked := _pick_fuel_unit(state, bundle, blocked)
	if picked.is_empty():
		expect.call(false, "初设里有需要付油的机械化战斗面算子，且至少一个油源可追")
		return
	var unit_id := str(picked.get("id", ""))
	var fuel_hex := str(picked.get("hex", ""))
	var menu: Array = ScorpionView.menu_entries(state, "axis", {"unitId": unit_id, "hex": fuel_hex}, bundle)
	var offers: Array = _move_offers(menu)
	expect.call(offers.size() > 0, "需油单位点可达邻格给出付油行")
	var plain := 0
	var fueled_rows := 0
	for act: Dictionary in offers:
		if act.get("fuelDumpId") != null:
			fueled_rows += 1
		else:
			plain += 1
	expect.call(fueled_rows > 0 and plain == 0, "需油单位不出无油普通行（付油 %d 条）" % fueled_rows)
	if fueled_rows == 0:
		return
	var row := {}
	for act: Dictionary in offers:
		if act.get("fuelDumpId") != null:
			row = act
			break
	var dump_id := str(row.get("fuelDumpId", ""))
	var before := int(SpPayment.new(state, "axis", bundle).source(dump_id).get("tokens", 0))
	var res := _submit(state, bundle, row)
	expect.call(bool(res.get("ok", false)), "付油并移动一次过 · " + str(res.get("errorCode", "")))
	if not res.get("ok", false):
		return
	var next: Dictionary = res.value.record.state
	var moved_unit: Dictionary = next.units.get(unit_id, {})
	expect.call(moved_unit.get("fueled") == true, "付油后算子标为 fueled")
	expect.call(str(moved_unit.get("hex", "")) == fuel_hex, "付油后算子停在目标格 · %s" % fuel_hex)
	if not dump_id.is_empty():
		var after := int(next.get("dumps", {}).get(dump_id, {}).get("tokens", 0))
		expect.call(after == before - 1, "油源扣 1T · %d → %d" % [before, after])
	## 已经加过油：不再要第二笔，恢复普通行。
	var fueled_state := state.duplicate(true)
	fueled_state.units[unit_id].fueled = true
	var fueled_menu: Array = ScorpionView.menu_entries(fueled_state, "axis",
		{"unitId": unit_id, "hex": fuel_hex}, bundle)
	var fueled_offers: Array = _move_offers(fueled_menu)
	expect.call(fueled_offers.size() > 0 and fueled_offers[0].get("fuelDumpId") == null,
		"已加油的算子恢复普通移动行")
	## 批量油标记覆盖：同样不收第二笔，普通行直接可走。
	var bulk := state.duplicate(true)
	bulk["formationFuel"] = [{"side": "axis", "formation": str(state.units[unit_id].get("formation", "")),
		"recipients": [unit_id]}]
	var bulk_menu: Array = ScorpionView.menu_entries(bulk, "axis", {"unitId": unit_id, "hex": fuel_hex}, bundle)
	var bulk_offers: Array = _move_offers(bulk_menu)
	expect.call(bulk_offers.size() > 0 and bulk_offers[0].get("fuelDumpId") == null, "批量油覆盖时不列付油行")
	var bulk_row := {"type": "ground-move", "unitId": unit_id, "path": [fuel_hex]}
	var bulk_res := _submit(bulk, bundle, bulk_row)
	expect.call(bool(bulk_res.get("ok", false)), "批量油覆盖可无油直接走 · "
		+ str(bulk_res.get("errorCode", "")))
	var over_bulk := _submit(bulk, bundle, {"type": "ground-move", "unitId": unit_id,
		"path": [fuel_hex], "fuelDumpId": str(row.get("fuelDumpId", ""))})
	expect.call(not over_bulk.ok and str(over_bulk.get("errorCode", "")) == "fuel_not_needed",
		"批量油覆盖的算子再塞油源被拒")
	## 不需要油的算子被硬塞油源：规则拒，且不让油白流。
	var wrong := _submit(state, bundle, {"type": "ground-move", "unitId": unit_id,
		"path": [fuel_hex], "fuelDumpId": "axis:hex:zz.99"})
	expect.call(not wrong.ok, "无效油源被拒 · " + str(wrong.get("errorCode", "")))
	## 未付油硬走：规则仍按 movement_fuel 拒。
	var raw := _submit(state, bundle, {"type": "ground-move", "unitId": unit_id, "path": [fuel_hex]})
	expect.call(not raw.ok and str(raw.get("errorCode", "")) == "movement_fuel", "不付油原地走被 movement_fuel 拒")


## 与视图无关的可达性推断：邻格 → 去掉敌方战斗算子/敌方补给源 → 去掉无可通行格边。
static func _expected_targets(bundle: Dictionary, unit: Dictionary, from: String, blocked: Array) -> Array:
	var graph: Dictionary = bundle.get("view", {}).get("mapGraph", {})
	var neighbors: Array = (graph.get("neighbors", {}) as Dictionary).get(from, [])
	var result: Array = []
	for hex: Variant in neighbors:
		var to := str(hex)
		if blocked.has(to):
			continue
		if TerrainCost.step_cost(graph, from, to, str(unit.get("mobility")), "freeze") == null:
			continue
		## 用例只挑 leg 单位，卡车 ZOC 与横渡耗尽在此不触发；若挑到别样单位就跳过该用例单位。
		result.append(to)
	return result


static func _blocked_hexes(state: Dictionary, bundle: Dictionary, actor: String) -> Array:
	## OCS 4.5/6.3：只有敌方战斗单位占据的格阻挡移动；敌方补给源格可进入（进格夺取）。
	var blocked: Array = []
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if str(unit.get("side", "")) != actor and unit.get("combat") == true:
			blocked.append(str(unit.get("hex", "")))
	return blocked


## 首个能走的轴心步兵：移动面、leg、有移动力、未被标记为延补队。
static func _pick_unit(state: Dictionary, bundle: Dictionary, blocked: Array) -> Dictionary:
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if str(unit.get("side", "")) != "axis" or unit.get("extender") != null:
			continue
		if unit.get("moveMode") == true or str(unit.get("mobility")) != "leg":
			continue
		if int(unit.get("allowance", 0)) <= 0:
			continue
		var from := str(unit.get("hex", ""))
		if _expected_targets(bundle, unit, from, blocked).is_empty():
			continue
		var picked: Dictionary = unit.duplicate(true)
		picked["id"] = id
		return picked
	return {}


## 首个需要付油、且「邻格可走 + 至少一个油源可追」的轴心战斗面算子。
static func _pick_fuel_unit(state: Dictionary, bundle: Dictionary, blocked: Array) -> Dictionary:
	var graph: Dictionary = bundle.get("view", {}).get("mapGraph", {})
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if str(unit.get("side", "")) != "axis" or unit.get("extender") != null:
			continue
		if not Fuel.needs_fuel(unit, "axis") or int(unit.get("allowance", 0)) <= 0:
			continue
		var from := str(unit.get("hex", ""))
		for hex: Variant in (graph.get("neighbors", {}) as Dictionary).get(from, []):
			var to := str(hex)
			if blocked.has(to):
				continue
			if not GroundMove.check(state, "axis", id, [to], bundle, true).ok:
				continue
			var ledger := SpPayment.new(state, "axis", bundle)
			for source: Dictionary in ledger.available([unit]):
				var source_id := str(source.get("dumpId", ""))
				if int(source.get("tokens", 0)) >= Fuel.SINGLE_UNIT_FUEL_COST and ledger.can_use(unit, source_id):
					return {"id": id, "hex": to}
	return {}


static func _blocked_neighbor(state: Dictionary, bundle: Dictionary, unit: Dictionary, blocked: Array) -> String:
	var graph: Dictionary = bundle.get("view", {}).get("mapGraph", {})
	var neighbors: Array = (graph.get("neighbors", {}) as Dictionary).get(str(unit.get("hex", "")), [])
	for hex: Variant in neighbors:
		if blocked.has(str(hex)):
			return str(hex)
	return ""


static func _move_offers(menu: Array) -> Array:
	var offers: Array = []
	for entry: Dictionary in menu:
		for act: Dictionary in entry.get("actions", []):
			if str(act.get("type", "")) == "ground-move":
				offers.append(act)
	return offers


static func _submit(state: Dictionary, bundle: Dictionary, action: Dictionary) -> Dictionary:
	var record := {"state": state.duplicate(true), "revision": 0, "receipts": []}
	return ScorpionMatch.submit(record, "axis",
		{"id": "move:" + str(action.get("type", "")), "expectedRevision": 0, "action": action}, bundle)


static func _read_json(relative: String) -> Dictionary:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var path := (base + "/" + relative).simplify_path()
	var read: Dictionary = JsonFile.read(path)
	if read.get("ok", false):
		return read.value.document
	return {}
