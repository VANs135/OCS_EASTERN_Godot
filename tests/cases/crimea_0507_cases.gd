extends RefCounted

## 克里米亚 07「解放攻势」与 05「铁十字」：runtime 参数、§2.3 先手窗口、剧本数据分档胜负。

const Match := preload("res://works/crimea/runtime/match.gd")
const Victory := preload("res://works/crimea/rules/victory.gd")
const InitiativeWindow := preload("res://scripts/rules/series/initiative_window.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Rng := preload("res://scripts/core/rng.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
const Ports := preload("res://works/crimea/rules/ports.gd")
const SeaCap := preload("res://works/crimea/rules/sea_cap.gd")
const NavalPorts := preload("res://scripts/rules/series/naval/ports.gd")
const SeriesProjection := preload("res://works/crimea/view/series_projection.gd")
const Tables := preload("res://works/crimea/rules/reinforcement_tables.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")
const Airbase := preload("res://scripts/rules/series/airbase.gd")
const FourthUkrainian := preload("res://works/crimea/rules/fourth_ukrainian.gd")
const RailGauge := preload("res://works/crimea/rules/rail_gauge.gd")
const Regions := preload("res://works/crimea/rules/regions.gd")
const L2Panel := preload("res://scripts/view/series_l2_ui/series_l2_panel.gd")


## 补给网桩：只认白名单格「处于追溯补给」，用来验证 trace_within 判的是单位自身追溯状态，
## 而不是能否向锚点格拖取补给。
class TraceStubNetwork:
	extends RefCounted

	var traced: Dictionary = {}

	func has_trace(hex: String, _mobility: String = "wheel") -> bool:
		return traced.has(hex)


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_runtime_cases(expect)
	_table_1943_cases(expect)
	_initiative_policy_cases(expect)
	_initiative_open_cases(expect)
	_victory_07_cases(expect)
	_victory_05_cases(expect)
	_open_cases(expect)
	_air_setup_cases(expect)
	_chain_cases(expect)
	_naval_l3_cases(expect)
	_fourth_ukrainian_cases(expect)
	_convoy_cases(expect)
	_interdiction_cases(expect)
	_railheads_cases(expect)


static func _runtime_cases(expect: Callable) -> void:
	for scenario: String in ["07-liberation-offensive", "05-cross-of-iron"]:
		var read := JsonFile.read("res://works/crimea/scenarios/%s/runtime.json" % scenario)
		expect.call(read.ok, "%s 具备回合入口 runtime.json" % scenario)
		if not read.ok:
			continue
		var runtime: Dictionary = read.value.document
		expect.call(runtime.get("reinforcementTables", {}).get("enabled") == true,
			"%s 启用逐回合补给/补员印表" % scenario)
		expect.call(runtime.get("reinforcementTables", {}).get("skipFirstTurn") == true,
			"%s 首回合跳过印表掷骰" % scenario)
	var seven := JsonFile.read("res://works/crimea/scenarios/07-liberation-offensive/runtime.json")
	if seven.ok:
		var policy := InitiativeWindow.policy_of(seven.value.document)
		expect.call(policy.get("autoFirst", {}).get("2") == "soviet", "07 第 2 回合苏军自动先手")
		expect.call(InitiativeWindow.is_single_player_turn(policy, 1), "07 第 1 回合只有苏军玩家回合")
		expect.call(not InitiativeWindow.is_single_player_turn(policy, 2), "07 第 2 回合恢复双方回合")
	var five := JsonFile.read("res://works/crimea/scenarios/05-cross-of-iron/runtime.json")
	if five.ok:
		var policy := InitiativeWindow.policy_of(five.value.document)
		expect.call(policy.get("autoFirst", {}).is_empty(), "05 不固定先手，每回合按 §2.3 掷骰")
		expect.call(not InitiativeWindow.is_single_player_turn(policy, 1), "05 首回合仍为双方回合")


static func _initiative_policy_cases(expect: Callable) -> void:
	var policy := {"autoFirst": {"2": "soviet"}, "singlePlayerTurns": [1]}
	expect.call(InitiativeWindow.policy_of({"initiative": policy}).get("autoFirst", {}).get("2") == "soviet",
		"策略表从 runtime.initiative 读出")
	expect.call(InitiativeWindow.policy_of({"initiative": 3}).is_empty(), "非字典策略退化为空")
	expect.call(not InitiativeWindow.is_single_player_turn(policy, 3), "非列出的回合不是单方回合")
	var unknown := {"rng": Rng.create_rng_state(5)}
	var drawn := InitiativeWindow.open(unknown, 4, {"autoFirst": {"4": "nobody"}})
	expect.call(drawn.ok and unknown.initiative.get("auto", "") == "",
		"非法阵营不当作固定先手，退回掷骰")


static func _initiative_open_cases(expect: Callable) -> void:
	var forced := {"rng": Rng.create_rng_state(3)}
	var opened := InitiativeWindow.open(forced, 2, {"autoFirst": {"2": "soviet"}})
	expect.call(opened.ok and forced.kind == "opening-first", "固定先手同样走先手选择窗口")
	expect.call(str(forced.get("firstChooser", "")) == "soviet", "固定先手交给苏军选择先后")
	expect.call(forced.initiative.get("auto") == "soviet", "固定先手回执标注 auto")
	var rolled := {"rng": Rng.create_rng_state(11)}
	var drawn := InitiativeWindow.open(rolled, 3, {})
	expect.call(drawn.ok and rolled.kind == "opening-first", "普通回合掷先手后打开选择窗口")
	expect.call(str(rolled.get("firstChooser", "")) in ["axis", "soviet"], "先手胜方为有效阵营")
	var rolls: Array = rolled.initiative.get("rolls", [])
	expect.call(rolls.size() >= 1, "先手掷骰留下回执")
	var first: Dictionary = rolls[0]
	expect.call(first.axis >= 2 and first.axis <= 12 and first.soviet >= 2 and first.soviet <= 12,
		"先手骰为双方各 2D6")
	expect.call(str(first.winner) != "" or rolls.size() > 1, "平局时重掷而非直接定先手")
	expect.call(rolled.get("rng", {}).get("drawCount", 0) >= 4, "先手掷骰推进随机流")


static func _scenario_objectives(scenario: String) -> Dictionary:
	var read := JsonFile.read("res://works/crimea/scenarios/%s/data.json" % scenario)
	if not read.ok:
		return {}
	return {"scenario": {"objectives": read.value.document.get("objectives", {})}}


static func _unit(side: String, hex: String, combat: bool = true, attack: bool = false) -> Dictionary:
	return {"side": side, "hex": hex, "combat": combat, "attackCapable": attack}


static func _victory_07_cases(expect: Callable) -> void:
	var game := _scenario_objectives("07-liberation-offensive")
	expect.call(Victory.bands_for(game).size() == 4, "07 四个胜负档位都带结构化条件")
	var context := {
		"on_map": func(_hex: String) -> bool: return true,
		"distance": func(_a: String, _b: String) -> int: return 0,
	}
	var holding := {"units": {"a1": _unit("axis", "F20.20")}}
	var held := Victory.evaluate(holding, game, context)
	expect.call(held.get("winner") == "axis" and held.get("level") == "victory",
		"07 终局仍有轴心地面单位即轴心胜")
	var gone := {"units": {"s1": _unit("soviet", "F20.20")}}
	var major := Victory.evaluate(gone, game, context)
	expect.call(major.get("winner") == "soviet" and major.get("level") == "major",
		"07 轴心无单位在克里米亚即苏军重大胜利")
	var noncombat := {"units": {"a1": _unit("axis", "F20.20", false)}}
	expect.call(Victory.evaluate(noncombat, game, context).get("winner") == "soviet",
		"07 只有非战斗单位不算轴心留守")


static func _victory_05_cases(expect: Callable) -> void:
	var game := _scenario_objectives("05-cross-of-iron")
	expect.call(Victory.bands_for(game).size() == 5, "05 五个胜负档位都带结构化条件")
	var context := {
		"on_map": func(_hex: String) -> bool: return true,
		"distance": func(_a: String, _b: String) -> int: return 0,
	}
	var sevastopol := {"units": {"s1": _unit("soviet", "F10.04")},
		"control": {"10.04": "soviet", "11.05": "soviet"}}
	var strategic := Victory.evaluate(sevastopol, game, context)
	expect.call(strategic.get("winner") == "soviet" and strategic.get("level") == "strategic",
		"05 控制塞瓦斯托波尔两城市格即苏军战略胜利")
	var half := {"units": {"s1": _unit("soviet", "F10.04")},
		"control": {"10.04": "soviet", "11.05": "axis", "33.08": "axis"}}
	var operational := Victory.evaluate(half, game, context)
	expect.call(operational.get("winner") == "axis" and operational.get("level") == "operational",
		"05 仅控一城时按费奥多西亚判轴心战役胜利")
	## trace_within：看候选单位自身是否对本方补给源处于追溯补给；锚点格只定 10 格半径。
	var stub := TraceStubNetwork.new()
	var trace_context := {
		"on_map": func(_hex: String) -> bool: return true,
		"distance": func(a: String, b: String) -> int: return 1 if a == "9.04" and b == "10.04" else 99,
		"network_for": func(_side: String) -> RefCounted: return stub,
	}
	var near_force := {"units": {"s1": _unit("soviet", "F9.04", true, true), "a1": _unit("axis", "F11.05")},
		"control": {"10.04": "soviet", "11.05": "axis", "33.08": "axis"}}
	stub.traced = {"9.04": true}
	var traced := Victory.evaluate(near_force, game, trace_context)
	expect.call(traced.get("winner") == "soviet" and traced.get("level") == "operational",
		"05 十格内有攻击力苏军处于追溯补给即苏军战役胜利")
	stub.traced = {}
	var untraced := Victory.evaluate(near_force, game, trace_context)
	expect.call(untraced.get("winner") == "axis" and untraced.get("level") == "operational",
		"05 十格内苏军不在追溯补给不算苏军战役胜利（不按向锚点格拖取判定）")
	stub.traced = {"9.04": true}
	var anchor_held := {"units": {"s1": _unit("soviet", "F9.04", true, true), "a1": _unit("axis", "F10.04")},
		"control": {"10.04": "soviet", "11.05": "axis", "33.08": "axis"}}
	var under_siege := Victory.evaluate(anchor_held, game, trace_context)
	expect.call(under_siege.get("winner") == "soviet" and under_siege.get("level") == "operational",
		"05 锚点格 F10.04 仍有轴心战斗单位时不阻断苏军战役胜利认定")
	var unarmed := {"units": {"s1": _unit("soviet", "F9.04", true, false), "a1": _unit("axis", "F11.05")},
		"control": {"10.04": "soviet", "11.05": "axis", "33.08": "axis"}}
	var no_attack := Victory.evaluate(unarmed, game, trace_context)
	expect.call(no_attack.get("winner") == "axis" and no_attack.get("level") == "operational",
		"05 十格内处于追溯补给但无攻击力的单位不算苏军战役胜利")
	stub.traced = {}
	var kerch := {"units": {"s1": _unit("soviet", "F10.04")},
		"control": {"10.04": "axis", "11.05": "axis", "33.08": "soviet", "45.10": "axis"}}
	var axis_strategic := Victory.evaluate(kerch, game, context)
	expect.call(axis_strategic.get("winner") == "axis" and axis_strategic.get("level") == "strategic",
		"05 控制刻赤即轴心战略胜利")
	var neither := {"units": {"s1": _unit("soviet", "F10.04")}, "control": {}}
	var drawn := Victory.evaluate(neither, game, context)
	expect.call(drawn.get("winner") == "draw", "05 其余结果判平局")


static func _open_cases(expect: Callable) -> void:
	for scenario: String in ["05-cross-of-iron", "07-liberation-offensive"]:
		var opened := Match.open(scenario, 7)
		expect.call(opened.ok, "%s 可开局" % scenario)
		if not opened.ok:
			print(opened.errorMessage)
			continue
		var game: Dictionary = opened.value
		expect.call(str(game.record.state.get("kind", "")) == "setup", "%s 开局进入初设窗口" % scenario)
		expect.call(game.runtime.has("reinforcementTables"), "%s 运行时携带印表参数" % scenario)
		expect.call((game.record.state.get("units", {}) as Dictionary).size() > 100,
			"%s 初设算子已上盘" % scenario)


## 初设空军落基地：07 的 35 架、05 的 13 架 any_airbase 飞机按 §14.2a 落本方基地，双方确认后进入对局。
static func _air_setup_cases(expect: Callable) -> void:
	## 印刷初设架数（数据回归时钉住，避免用例跟着数据一起漂）。
	var printed := {"07-liberation-offensive": {"soviet": 27, "axis": 8},
		"05-cross-of-iron": {"soviet": 7, "axis": 6}}
	for scenario: String in ["07-liberation-offensive", "05-cross-of-iron"]:
		var opened := Match.open(scenario, 29)
		expect.call(opened.ok, "%s 初设空军用例可开局" % scenario)
		if not opened.ok:
			continue
		var game: Dictionary = opened.value
		var total := (game.record.state.get("pendingPlacements", {}) as Dictionary).values().filter(
			func(piece: Variant) -> bool:
				return piece is Dictionary and str((piece as Dictionary).get("group", "")) == "air").size()
		var expected: Dictionary = printed[scenario]
		expect.call(total == int(expected.soviet) + int(expected.axis),
			"%s 初设待部署飞机共 %d 架" % [scenario, int(expected.soviet) + int(expected.axis)])
		var completed := _complete_setup(game)
		var state: Dictionary = game.record.state
		var aircraft: Dictionary = state.get("aircraft", {})
		expect.call(completed and aircraft.size() == total,
			"%s 初设 %d 架飞机全部落基地" % [scenario, total])
		expect.call((state.get("pendingPlacements", {}) as Dictionary).is_empty(),
			"%s 双方初设确认后无遗留待布设条目" % scenario)
		expect.call(str(state.get("kind", "")) == "playing", "%s 双方初设确认后进入对局" % scenario)
		var per_base := {}
		var per_side := {}
		var overflow := 0
		var bases: Dictionary = state.get("openingAirbases", {})
		for raw_id: Variant in aircraft:
			var plane: Dictionary = aircraft[raw_id]
			expect.call(str(plane.get("side", "")) != "" and str(plane.get("hex", "")) != "",
				"%s 落基地的飞机带本方阵营与基地格 %s" % [scenario, str(raw_id)])
			var side := str(plane.get("side", ""))
			per_side[side] = int(per_side.get(side, 0)) + 1
			var key := "%s@%s" % [side, str(plane.get("hex", ""))]
			per_base[key] = int(per_base.get(key, 0)) + 1
		for side: Variant in expected.keys():
			expect.call(int(per_side.get(side, 0)) == int(expected[side]),
				"%s %s 方落基地 %d 架" % [scenario, str(side), int(expected[side])])
		for raw_key: Variant in per_base.keys():
			var parts := str(raw_key).split("@")
			var base: Dictionary = bases.get(parts[1], {})
			var limit := Airbase.active_stack_limit(int(base.get("level", 0)), bool(base.get("airstrip", false)))
			if int(per_base[raw_key]) > limit:
				overflow += 1
		expect.call(overflow == 0, "%s 各基地活跃飞机不超过 4+等级" % scenario)
	## 真实落位飞机可走 §15.1 Air 补员恢复：受损飞机在本方增援阶段消耗 Air 结果复原。
	var refit := Match.open("07-liberation-offensive", 31)
	if refit.ok:
		var rgame: Dictionary = refit.value
		_complete_setup(rgame)
		var rstate: Dictionary = rgame.record.state
		var damaged := ""
		for raw_id: Variant in (rstate.get("aircraft", {}) as Dictionary).keys():
			if str((rstate.aircraft[raw_id] as Dictionary).get("side", "")) == "soviet":
				damaged = str(raw_id)
				break
		expect.call(not damaged.is_empty(), "07 初设落位后存在苏军飞机可测 Air 补员")
		if not damaged.is_empty():
			rstate.aircraft[damaged]["reduced"] = true
			rstate["replacements"] = {"soviet": {"air": 1}}
			rstate["cursor"] = {"phase": Phase.REINFORCEMENT, "phasing": "soviet", "first": "soviet"}
			var recovered := Match.apply(rstate, "soviet", {"type": "recover-air-unit",
				"aircraftId": damaged}, rgame)
			expect.call(recovered.ok, "07 初设飞机可按 §15.1 恢复受损空军单位")
			expect.call(not bool(rstate.aircraft[damaged].get("reduced", true)),
				"07 Air 补员把初设飞机恢复为完整状态")
			expect.call(int(rstate.get("replacements", {}).get("soviet", {}).get("air", 1)) == 0,
				"07 Air 补员消耗一格 Air 结果")


## 初设全流程桩：按本方基地顺序落飞机、按候选格顺序落地面单位与初设补给，供初设用例走完双方确认。
static func _complete_setup(game: Dictionary) -> bool:
	var guard := 0
	while str(game.record.state.get("kind", "")) == "setup" and guard < 3:
		guard += 1
		var side := str(game.record.state.get("setupSide", ""))
		var cands := _setup_candidates(game, side)
		for raw_id: Variant in (game.record.state.get("pendingPlacements", {}) as Dictionary).keys():
			var piece: Dictionary = game.record.state.pendingPlacements[raw_id]
			if str(piece.get("side", "")) != side or str(piece.get("group", "")) != "air":
				continue
			for hex: String in cands:
				_setup_action(game, side, {"type": "base-opening-aircraft",
					"unitId": str(raw_id), "hex": hex})
				if not (game.record.state.get("pendingPlacements", {}) as Dictionary).has(raw_id):
					break
		for raw_id: Variant in (game.record.state.get("pendingPlacements", {}) as Dictionary).keys():
			var piece: Dictionary = game.record.state.pendingPlacements[raw_id]
			if str(piece.get("side", "")) != side or str(piece.get("group", "")) == "air":
				continue
			for hex: String in cands:
				_setup_action(game, side, {"type": "place-opening-unit",
					"unitId": str(raw_id), "hex": hex})
				if not (game.record.state.get("pendingPlacements", {}) as Dictionary).has(raw_id):
					break
		var spends := 0
		while int(game.record.state.get("openingSupply", {}).get(side, 0)) > 0 and spends < 8:
			spends += 1
			var left := int(game.record.state.openingSupply.get(side, 0))
			for hex: String in cands:
				_setup_action(game, side, {"type": "place-opening-supply", "hex": hex, "sp": left})
				if int(game.record.state.openingSupply.get(side, 0)) < left:
					break
		_setup_action(game, side, {"type": "confirm-setup"})
	return str(game.record.state.get("kind", "")) != "setup"


static func _setup_action(game: Dictionary, side: String, action: Dictionary) -> void:
	var res := Match.apply(game.record.state, side, action, game)
	if res.ok:
		game.record.state = res.value


## 初设候选格：先本方空军基地，再按地图顺序补其余可占据格（含范围布设锚点附近）。
static func _setup_candidates(game: Dictionary, side: String) -> Array:
	var out: Array = []
	var bases: Dictionary = game.record.state.get("openingAirbases", {})
	for raw_hex: Variant in bases.keys():
		if str((bases[raw_hex] as Dictionary).get("side", "")) == side:
			out.append(str(raw_hex))
	for raw_hex: Variant in (game.map.get("hexes", {}) as Dictionary).keys():
		var site: Dictionary = game.map.hexes[raw_hex]
		if not site.get("on_map", false) or str(site.get("terrain", "")) in ["Blocked", "Kerch Strait"]:
			continue
		var hex := MapData.normalize_hex(str(raw_hex))
		if not out.has(hex):
			out.append(hex)
	return out


## 回合推进链路：07 第 2 回合固定先手窗口、终局按剧本数据分档结算。
static func _chain_cases(expect: Callable) -> void:
	var seven := Match.open("07-liberation-offensive", 11)
	expect.call(seven.ok, "07 链路用例可开局")
	if seven.ok:
		var game: Dictionary = seven.value
		var state: Dictionary = game.record.state
		state["turn"] = 2
		var advanced := Match._on_turn_end(state, game)
		expect.call(advanced.ok, "07 第 2 回合可推进")
		expect.call(str(state.get("kind", "")) == "opening-first", "07 第 2 回合打开先手选择窗口")
		expect.call(str(state.get("firstChooser", "")) == "soviet", "07 第 2 回合由苏军先选先后")
	var settled := Match.open("07-liberation-offensive", 13)
	if settled.ok:
		var game: Dictionary = settled.value
		var state: Dictionary = game.record.state
		state["turn"] = int(game.scenario.manifest.setup.turns) + 1
		state["kind"] = "playing"
		var ended := Match._on_turn_end(state, game)
		expect.call(ended.ok and str(state.get("outcome", "")) != "",
			"07 超过最后一回合同样结束对局")
		expect.call(state.get("victory", {}).get("winner") == "axis",
			"07 终局有轴心地面单位时判轴心胜")
		expect.call(str(state.victory.get("reason", "")).begins_with("Axis ground unit"),
			"07 终局理由取自剧本数据档位")
	## 05 终局第二档：真实补给网上，苏军攻击力单位停在 10.04 邻格但断补，不得误判苏军战役胜利。
	var five := Match.open("05-cross-of-iron", 7)
	if five.ok:
		var fgame: Dictionary = five.value
		var fstate: Dictionary = fgame.record.state
		var mover := ""
		for raw_id: Variant in fstate.units:
			var u: Dictionary = fstate.units[raw_id]
			if str(u.get("side", "")) == "soviet" and bool(u.get("attackCapable", false)):
				mover = str(raw_id)
				break
		var removed := 0
		for raw_id: Variant in fstate.units.keys():
			var u: Dictionary = fstate.units[raw_id]
			if str(u.get("side", "")) == "axis" and bool(u.get("combat", false)) \
					and MapData.normalize_hex(str(u.get("hex", ""))) == "10.04":
				fstate.units.erase(raw_id)
				removed += 1
		expect.call(five.ok and removed > 0 and not mover.is_empty(),
			"05 终局链路用例：清空 F10.04 轴心守军、置一支攻击力苏军于邻格 9.04")
		if not mover.is_empty():
			fstate.units[mover]["hex"] = "9.04"
			fstate["control"] = {"10.04": "soviet", "11.05": "axis", "33.08": "axis"}
			var settled_five := Match._settle_terminal(fstate, fgame)
			expect.call(settled_five.ok and fstate.get("victory", {}).get("winner") == "axis"
				and fstate.get("victory", {}).get("level") == "operational",
				"05 十格内苏军断补时终局落轴心战役胜利（不按向锚点格拖取误判）")


## 克里米亚 05/07 海军 L3：港口容量、滩头、Sea Cap、投影与 L3 动作。
static func _naval_l3_cases(expect: Callable) -> void:
	var meta05 := {"sea_cap_values": {"soviet_1943": 2, "soviet_1944": 3, "axis": 2}}
	expect.call(SeaCap.base_values(meta05, "1943-09-26").get("soviet") == 2.0,
		"05 1943 年苏军 Sea Cap 2 SP")
	expect.call(SeaCap.base_values(meta05, "1944-01-01").get("soviet") == 3.0,
		"05 1944 年苏军 Sea Cap 3 SP")
	var all_halved := SeaCap.values({"sea_cap_values": {"soviet": 3, "axis": 2}}, "1944-04-08",
		{"artilleryInRange": true, "hqCoastal": true, "interdiction": true}, true)
	expect.call(is_equal_approx(float(all_halved.get("axis", 0.0)), 0.25),
		"07 轴心 Sea Cap 三项条件叠加减半至 0.25 SP")
	expect.call(NavalPorts.can_repair_port({"phase": "movement", "engineer": true,
		"repairedThisTurn": false, "costT": 2.0, "tokensAvailable": 2.0}).get("ok") == true,
		"小港修理可用当前受损容量 2T 支付")
	expect.call(NavalPorts.can_repair_port({"phase": "movement", "engineer": true,
		"repairedThisTurn": false, "costT": 2.0, "tokensAvailable": 1.0}).get("ok") == false,
		"小港修理补给堆不足当前受损容量时拒绝")

	var seven := Match.open("07-liberation-offensive", 17)
	expect.call(seven.ok, "07 海军 L3 用例可开局")
	if seven.ok:
		var game: Dictionary = seven.value
		var state: Dictionary = game.record.state
		expect.call(state.ports.size() == 12, "07 开局生成 12 个港口状态")
		var sevastopol: Dictionary = state.ports["10.04"]
		expect.call(sevastopol.get("fixedLate", false) == true and int(sevastopol.get("hits", 0)) == 4
			and NavalPorts.port_capacity_t(sevastopol) == 8.0, "07 塞瓦斯托波尔固定 8T、4 命中且不可修")
		expect.call(NavalPorts.port_capacity_t(state.ports["45.10"]) == 8.0, "刻赤港晚年代 2 SP")
		expect.call(NavalPorts.port_capacity_t(state.ports["44.09"]) == 2.0, "卡梅什布伦港 0.5 SP")
		expect.call(NavalPorts.port_capacity_t(state.ports["46.10"]) == 1.0
			and state.ports["46.10"].get("kerchStriped", false) == true, "科隆卡港 1T 且刻赤条纹")
		expect.call(str(state.ports["48.08"].get("region", "")) == "azov", "塔曼港属亚速海区")
		expect.call(state.beachhead.get("status") == "deployed" and state.beachhead.get("hex") == "47.11",
			"07 开局滩头已部署 F47.11")
		expect.call(is_equal_approx(float(state.seaCap.get("soviet", 0.0)), 3.0)
			and is_equal_approx(float(state.seaCap.get("axis", 0.0)), 1.0),
			"07 初始苏军 3 SP、轴心因 F9.06 封锁减半为 1 SP")
		var control: Dictionary = Match._standard_context(state, "soviet", game)
		expect.call(control.portAt.call("47.11").get("lstPort") == true,
			"07 滩头 F47.11 作为 1 SP LST 港回调")
		expect.call(control.seaFactsAt.call("47.11").get("isAllSeaHex") == true,
			"07 苏军舰船可进入己方滩头格")
		expect.call(control.seaFactsAt.call("47.10").get("isAllSeaHex") == true,
			"刻赤海峡为全海格")
		expect.call(Match._is_water_cell(MapData.hex_at(game.map, "48.08")) == false,
			"塔曼陆地港不按水格判定")
		expect.call(Match._is_azov_hex(game, "54.09") and Match._is_azov_hex(game, "55.10")
			and not Match._is_azov_hex(game, "54.03") and not Match._is_azov_hex(game, "55.03")
			and not Match._is_azov_hex(game, "36.03"),
			"亚速海按刻赤海峡以北连通水域判定，不把黑海安纳帕/塞瓦斯托波尔外海误判为亚速海")
		var fake_bb := {"units": {"bb": {"navalKind": "ship", "shipType": "BB", "blackSeaShip": true}}}
		expect.call(Match._naval_move_refusal(fake_bb, "soviet",
			{"unitId": "bb", "path": ["54.09"]}, game) != "", "黑海舰船/战列舰不得进入亚速海水格 F54.09")
		expect.call(Match._naval_move_refusal(fake_bb, "soviet",
			{"unitId": "bb", "path": ["36.03"]}, game) == "", "黑海舰船可在黑海水格 F36.03 航行")
		expect.call(Match._naval_move_refusal(fake_bb, "soviet",
			{"unitId": "bb", "location": "55.09"}, game) != "", "黑海舰船/战列舰不得以 location 进入亚速海港 F55.09")
		expect.call(Match._naval_move_refusal(fake_bb, "soviet",
			{"unitId": "bb", "location": "55.03"}, game) == "", "黑海舰船/战列舰可进入黑海港 F55.03")
		var mtr_id := ""
		var arty_id := ""
		var fleet_id := ""
		for uid: Variant in state.units:
			var ref := str((state.units[uid] as Dictionary).get("ref", ""))
			if ref == "Sov 19 Mtr Bde":
				mtr_id = str(uid)
			elif ref == "Sov 2a Gd Arty Div":
				arty_id = str(uid)
			elif ref == "Sov Black Sea Naval Unit":
				fleet_id = str(uid)
		expect.call(mtr_id != "" and arty_id != "" and fleet_id != "", "07 初设含 19 Mtr Bde、2a Gd Arty Div、黑海海军单位")
		if mtr_id != "" and arty_id != "" and fleet_id != "":
			var mtr_old := str(state.units[mtr_id].get("hex", ""))
			state.units[mtr_id]["hex"] = "10.04"
			expect.call(Match._sea_cap_halving_facts(state, game).get("artilleryInRange") == false,
				"19 Mtr Bde（Mtr）虽在 F10.04 射程内也不触发轴心 Sea Cap 减半")
			state.units[mtr_id]["hex"] = mtr_old
			var fleet_old := str(state.units[fleet_id].get("hex", ""))
			state.units[fleet_id]["hex"] = "10.04"
			expect.call(Match._sea_cap_halving_facts(state, game).get("artilleryInRange") == false,
				"黑海舰队单位不按地面炮兵触发轴心 Sea Cap 减半")
			state.units[fleet_id]["hex"] = fleet_old
			var arty_old := str(state.units[arty_id].get("hex", ""))
			state.units[arty_id]["hex"] = "10.04"
			expect.call(Match._sea_cap_halving_facts(state, game).get("artilleryInRange") == true,
				"非迫击炮炮兵 2a Gd Arty Div 在 F10.04 射程内触发轴心 Sea Cap 减半")
			state.units[arty_id]["hex"] = arty_old
		var projected := SeriesProjection.project({"phase": "movement", "actor": "soviet",
			"date": state.date, "turn": state.turn}, state, game)
		var entries: Dictionary = {}
		for entry: Dictionary in projected.modules.crossing.entries:
			entries[str(entry.get("id", ""))] = entry
		expect.call(entries.has("sea-cap") and str(entries["sea-cap"].detail).contains("轴心 1 SP")
			and str(entries["sea-cap"].detail).contains("苏军 3 SP"), "投影显示实时 Sea Cap")
		expect.call(entries.has("beachhead") and str(entries["beachhead"].state).contains("F47.11"),
			"投影显示 07 滩头部署状态")
		expect.call(entries.has("ports") and str(entries["ports"].state).contains("12"),
			"投影列出 12 港口容量")
		expect.call(entries.has("soviet-interdiction") and str(entries["soviet-interdiction"].state) == "F9.06",
			"投影显示苏军 F9.06 封锁标记")
		var mover_id := ""
		for uid: Variant in state.units:
			if str((state.units[uid] as Dictionary).get("ref", "")) == "Ge Schuma SS Pioneer Rgt":
				mover_id = str(uid)
				break
		expect.call(mover_id != "", "07 初设含可执行普通移动的轴心地面单位")
		if mover_id != "":
			for uid: Variant in state.units.keys():
				var row: Dictionary = state.units[uid]
				if str(row.get("side", "")) == "soviet" and str(row.get("hex", "")) in ["47.11", "46.10", "46.11"]:
					state.units.erase(uid)
			state.units[mover_id]["hex"] = "46.11"
			state["kind"] = "playing"
			state["cursor"] = {"phase": "movement", "phasing": "axis", "first": "axis"}
			var moved := Match.apply(state, "axis",
				{"type": "move-ground", "unitId": mover_id, "target": "47.11"}, game)
			expect.call(moved.ok and str(state.units[mover_id].get("hex", "")) == "47.11"
				and str(state.beachhead.get("status", "")) == "displaced"
				and str(state.beachhead.get("displacedFrom", "")) == "47.11"
				and Match._beachhead_port(state, "47.11").is_empty(),
				"普通 move-ground 进入滩头格 F47.11 即触发被占二选一，且不再作为 LST 港")
		state["kind"] = "playing"
		state["cursor"] = {"phase": "movement", "phasing": "soviet", "first": "soviet"}
		var captured_state := Match.apply(state, "soviet",
			{"type": "port-capture", "hex": "45.10", "control": "soviet"}, game)
		expect.call(captured_state.ok and str(state.control.get("45.10", "")) == "soviet"
			and str(state.ports["45.10"].get("control", "")) == "soviet",
			"07 港口夺取同步 state.control 与 ports 控制方")

	var five := Match.open("05-cross-of-iron", 19)
	expect.call(five.ok, "05 海军 L3 用例可开局")
	if five.ok:
		var fgame: Dictionary = five.value
		var fstate: Dictionary = fgame.record.state
		expect.call(fstate.ports.size() == 12 and fstate.beachhead.get("status") == "ready",
			"05 开局 12 港、滩头待部署")
		expect.call(is_equal_approx(float(fstate.seaCap.get("axis", 0.0)), 2.0)
			and is_equal_approx(float(fstate.seaCap.get("soviet", 0.0)), 2.0),
			"05 1943 年初始双方 Sea Cap 2 SP")
		var fcontrol: Dictionary = Match._standard_context(fstate, "soviet", fgame)
		expect.call(fcontrol.portAt.call("47.11").is_empty(), "05 未部署滩头时无 LST 港回调")
		var fproj := SeriesProjection.project({"phase": "reinforcement", "actor": "soviet",
			"date": fstate.date, "turn": fstate.turn}, fstate, fgame)
		var fentries: Dictionary = {}
		for entry: Dictionary in fproj.modules.crossing.entries:
			fentries[str(entry.get("id", ""))] = entry
		expect.call(fentries.has("beachhead") and str(fentries["beachhead"].state) == "待部署",
			"05 投影显示滩头待部署")
		var candidates := SeriesProjection._beachhead_candidates(fstate, fgame, "soviet")
		expect.call(candidates.has("55.03") and not candidates.has("48.08")
			and not candidates.has("54.03") and not candidates.has("55.09"),
			"05 滩头合法候选含黑海港 F55.03，排除亚速海港/水格 F48.08/F55.09/F54.03")
		var fbeach: Dictionary = fentries.get("beachhead", {})
		var place_option := false
		for option: Dictionary in fbeach.get("options", []):
			var act: Dictionary = option.get("action", {})
			if str(act.get("type", "")) == "place-beachhead" and str(act.get("hex", "")) == "55.03":
				place_option = true
		expect.call(place_option, "05 苏军增援阶段投影给出 F55.03 部署滩头按钮")
		var candidate := "55.03"
		if candidate != "":
			fstate["control"][candidate] = "soviet"
			fstate["kind"] = "playing"
			fstate["cursor"] = {"phase": "reinforcement", "phasing": "soviet", "first": "soviet"}
			fstate["turn"] = 2
			var placed := Match.apply(fstate, "soviet",
				{"type": "place-beachhead", "hex": candidate}, fgame)
			expect.call(placed.ok and fstate.beachhead.get("status") == "deployed"
				and fstate.beachhead.get("hex") == candidate, "05 增援阶段可在 10 格内友方海岸部署滩头")
			var placed_ctx: Dictionary = Match._standard_context(fstate, "soviet", fgame)
			expect.call(placed_ctx.portAt.call(candidate).get("lstPort") == true,
				"05 部署后滩头立即作为 1 SP LST 港")
			var removed := Match.apply(fstate, "soviet", {"type": "remove-beachhead"}, fgame)
			expect.call(removed.ok and fstate.beachhead.get("status") == "ready"
				and int(fstate.beachhead.get("readyTurn", 0)) == 11,
				"05 移除滩头后进入记录轨 9 回合可用")
			fstate["turn"] = 11
			fstate["cursor"] = {"phase": "reinforcement", "phasing": "soviet", "first": "soviet"}
			fstate["control"][candidate] = "soviet"
			var replaced := Match.apply(fstate, "soviet",
				{"type": "place-beachhead", "hex": candidate}, fgame)
			expect.call(replaced.ok, "05 记录轨满 9 回合后可重新部署滩头")
			Match._claim_detrainable(fstate, fgame, {"combat": true, "side": "axis"}, candidate)
			expect.call(fstate.beachhead.get("status") == "displaced"
				and fstate.beachhead.get("displacedFrom") == candidate
				and int(fstate.beachhead.get("readyTurn", 0)) == 11
				and Match._standard_context(fstate, "soviet", fgame).portAt.call(candidate).is_empty(),
				"05 滩头被占进入 displaced 待选（不移入记录轨、不作用于 LST 港）")
			fstate["control"]["48.07"] = "soviet"
			var displaced_proj := SeriesProjection.project({"phase": "movement", "actor": "soviet",
				"date": fstate.date, "turn": fstate.turn}, fstate, fgame)
			var displaced_entry: Dictionary = {}
			for entry: Dictionary in displaced_proj.modules.crossing.entries:
				if str(entry.get("id", "")) == "beachhead":
					displaced_entry = entry
			var has_relocate := false
			var has_remove := false
			for option: Dictionary in displaced_entry.get("options", []):
				var act: Dictionary = option.get("action", {})
				if str(act.get("type", "")) == "relocate-beachhead" and str(act.get("hex", "")) == "48.07":
					has_relocate = true
				if str(act.get("type", "")) == "remove-beachhead":
					has_remove = true
			expect.call(has_relocate and has_remove
				and str(displaced_entry.get("state", "")).contains("被占"),
				"05 滩头被占投影给出苏军移至合法格或移除二选一")
			var axis_displaced := SeriesProjection.project({"phase": "movement", "actor": "axis",
				"date": fstate.date, "turn": fstate.turn}, fstate, fgame)
			var axis_options := -1
			for entry: Dictionary in axis_displaced.modules.crossing.entries:
				if str(entry.get("id", "")) == "beachhead":
					axis_options = (entry.get("options", []) as Array).size()
			expect.call(axis_options == 0, "05 轴心视角的被占滩头不显示苏军二选一按钮")
			fstate["cursor"] = {"phase": "movement", "phasing": "soviet", "first": "soviet"}
			var place_blocked := Match.apply(fstate, "soviet",
				{"type": "place-beachhead", "hex": candidate}, fgame)
			expect.call(not place_blocked.ok, "05 滩头被占待选时不能直接重新部署")
			var relocated := Match.apply(fstate, "soviet",
				{"type": "relocate-beachhead", "hex": "48.07"}, fgame)
			expect.call(relocated.ok and fstate.beachhead.get("status") == "deployed"
				and fstate.beachhead.get("hex") == "48.07"
				and not fstate.beachhead.has("displacedFrom")
				and int(fstate.beachhead.get("readyTurn", 0)) == 11,
				"05 苏军选择移至另一合法格后滩头恢复部署且不进记录轨")
			Match._claim_detrainable(fstate, fgame, {"combat": true, "side": "axis"}, "48.07")
			var removed_again := Match.apply(fstate, "soviet", {"type": "remove-beachhead"}, fgame)
			expect.call(removed_again.ok and fstate.beachhead.get("status") == "ready"
				and str(fstate.beachhead.get("hex", "")) == ""
				and not fstate.beachhead.has("displacedFrom")
				and int(fstate.beachhead.get("readyTurn", 0)) == 20,
				"05 滩头再次被占后苏军选择移除才回记录轨并重新计 9 回合")
		fstate["kind"] = "playing"
		fstate["cursor"] = {"phase": "movement", "phasing": "soviet", "first": "soviet"}
		var repair_denied := Match.apply(fstate, "soviet",
			{"type": "port-work", "operation": "repair", "hex": "10.04",
			"unitId": "none", "dumpId": "none"}, fgame)
		expect.call(not repair_denied.ok and str(repair_denied.get("errorCode", "")) == "crimea:sevastopol-repair",
			"05 塞瓦斯托波尔 1943–44 年修理被 L3 拒绝")
		var reduce_denied := Match.apply(fstate, "soviet",
			{"type": "port-work", "operation": "reduce", "hex": "45.10",
			"unitId": "none"}, fgame)
		expect.call(not reduce_denied.ok and str(reduce_denied.get("errorCode", "")) == "crimea:port-reduction",
			"05 禁止自愿降低港口容量")


## 克里米亚 1943-44 切片：Apr 8–May 12 苏军补给列、轴心全 SP 入 Constanta、
## 补员/补给 DRM、Alert 池与落地回池、Air 恢复/重建、轴心重建限德军/限 Constanta。
static func _table_1943_cases(expect: Callable) -> void:
	expect.call(Tables.supply_period_for_date("soviet", "1944-04-08") == Tables.PERIOD_APR_MAY_44
		and Tables.period_for_date("1944-04-08") == Tables.PERIOD_SEP_43_MAY_44
		and int(Tables.supply_tokens("soviet", Tables.PERIOD_APR_MAY_44, 7).value) == 28
		and int(Tables.supply_tokens("soviet", Tables.PERIOD_APR_MAY_44, 8).value) == 32
		and Tables.constanta_forced("axis", Tables.PERIOD_SEP_43_MAY_44)
		and not Tables.constanta_forced("axis", Tables.PERIOD_SEP_4142),
		"印表 · 苏军 Apr 8–May 12 1944 单列 28/32 tokens，轴心 1943-44 强制全部入 Constanta Box")
	var opened7 := Match.open("07-liberation-offensive", 1977)
	var opened5 := Match.open("05-cross-of-iron", 1977)
	expect.call(opened7.ok and opened5.ok, "克里米亚 1943-44 印表用例可装配 05/07")
	if not opened7.ok or not opened5.ok:
		return
	var game7: Dictionary = opened7.value
	var game5: Dictionary = opened5.value
	var env7: Dictionary = game7.record.state.duplicate(true)
	var env5: Dictionary = game5.record.state.duplicate(true)

	## 轴心 Supply 1943-44：4th Ukr 已到场 -2、Mud -1，且全部 tokens 强制进 Constanta Box。
	var ax_supply := _table_state(env7, "axis", "1944-04-12", 1977)
	var const_before := _dump_tokens(ax_supply, Board.dump_id_off_map("axis", "constanta"))
	var ax_supply_res := Match.apply(ax_supply, "axis", {"type": "roll-supply"}, game7)
	var ax_rec: Dictionary = ax_supply.supplyRolls.get("2:axis", {})
	var const_after := _dump_tokens(ax_supply, Board.dump_id_off_map("axis", "constanta"))
	expect.call(ax_supply_res.ok and int(ax_rec.get("drm", 0)) == -2
		and bool(ax_rec.get("constantaForced", false))
		and str(ax_rec.get("destination", {}).get("box", "")) == "constanta"
		and int(ax_rec.get("tokens", 0)) in [6, 8]
		and const_after - const_before == int(ax_rec.get("tokens", -1)),
		"轴心 1944-04-12 补给表：4th Ukr -2 DRM，全部 SP 落入 Constanta Box")
	var ax_mud := _table_state(env7, "axis", "1944-04-12", 1977)
	ax_mud.weather["ground"] = "mud"
	var mud_res := Match.apply(ax_mud, "axis", {"type": "roll-supply"}, game7)
	expect.call(mud_res.ok and int(ax_mud.supplyRolls.get("2:axis", {}).get("drm", 0)) == -3,
		"轴心 1944-04-12 补给表：Mud 再 -1（与 4th Ukr 叠加）")
	var ax5_supply := _table_state(env5, "axis", "1943-09-26", 1977)
	var ax5_res := Match.apply(ax5_supply, "axis", {"type": "roll-supply"}, game5)
	var ax5_rec: Dictionary = ax5_supply.supplyRolls.get("2:axis", {})
	expect.call(ax5_res.ok and int(ax5_rec.get("drm", 0)) == 0
		and bool(ax5_rec.get("constantaForced", false))
		and str(ax5_rec.get("destination", {}).get("box", "")) == "constanta",
		"05 1943-09-26 轴心补给同样强制入 Constanta，无 4th Ukr 时无 -2 DRM")

	## 苏军 Supply：Apr 8–May 12 单独列 4th Ukr 5SP + Coastal 2/3SP；此前用 Sep 1943–Apr 1 列。
	var sv_supply := _table_state(env7, "soviet", "1944-04-12", 1977)
	var sv_before := _dump_tokens(sv_supply, Board.dump_id_off_map("soviet", "novorossiysk"))
	var sv_res := Match.apply(sv_supply, "soviet", {"type": "roll-supply"}, game7)
	var sv_rec: Dictionary = sv_supply.supplyRolls.get("2:soviet", {})
	var sv_after := _dump_tokens(sv_supply, Board.dump_id_off_map("soviet", "novorossiysk"))
	var front: Array = sv_rec.get("frontBreakdown", []) if sv_rec.get("frontBreakdown") is Array else []
	var coastal_sp := int((front[1] as Dictionary).get("sp", 0)) if front.size() == 2 else 0
	expect.call(sv_res.ok and str(sv_rec.get("supplyPeriod", "")) == Tables.PERIOD_APR_MAY_44
		and int(sv_rec.get("tokens", 0)) in [28, 32]
		and front.size() == 2 and int((front[0] as Dictionary).get("sp", 0)) == 5
		and coastal_sp in [2, 3] and int(sv_rec.get("tokens", 0)) == 20 + coastal_sp * 4
		and sv_after - sv_before == int(sv_rec.get("tokens", -1)),
		"苏军 1944-04-12 补给表：走 Apr 8–May 12 列（28/32 tokens，4th Ukr 5SP + Coastal 2/3SP）")
	var sv_old := _table_state(env5, "soviet", "1943-09-26", 1977)
	var sv_old_res := Match.apply(sv_old, "soviet", {"type": "roll-supply"}, game5)
	var sv_old_rec: Dictionary = sv_old.supplyRolls.get("2:soviet", {})
	expect.call(sv_old_res.ok and str(sv_old_rec.get("supplyPeriod", "")) == Tables.PERIOD_SEP_43_MAY_44
		and (sv_old_rec.get("frontBreakdown", []) as Array).is_empty()
		and int(sv_old_rec.get("drm", 0)) == 0,
		"苏军 1943-09-26 仍走 Sep 1943–Apr 1 列，Taman 有轴心地面单位时无 -5 DRM")
	## 1.1a 的边界不是列号：F46.10（Kolonka）/F46.11/F47.11 在海峡西侧、属克里米亚
	## （1.1a「克里米亚…延伸至 F47.11」），只有含 F48.08 的陆地块才算塔曼半岛。
	var taman_false: Array = []
	for hex_value: String in ["45.10", "46.10", "46.11", "47.11", "44.09"]:
		if Match._is_taman_hex(game5, hex_value):
			taman_false.append(hex_value)
	expect.call(taman_false.is_empty()
		and Match._is_taman_hex(game5, "48.08") and Match._is_taman_hex(game5, "50.10")
		and Match._is_taman_hex(game5, "55.09"),
		"地图 1.1a · Taman 按陆地块判定：F46.10/F46.11/F47.11 属克里米亚，F48.08/F50.10/F55.09 属塔曼")
	# 只清掉塔曼半岛内的轴心单位（按格号点名，不用被测函数挑单位），F46.10 的轴心单位留着。
	# 点名格来自 05 初设：塔曼侧 48.08/52.08/53.05/53.06/53.10/54.07/55.06–55.09/56.06–56.09。
	const TAMAN_AXIS_HEXES := ["48.08", "52.08", "53.05", "53.06", "53.10", "54.07",
		"55.06", "55.07", "55.08", "55.09", "56.06", "56.07", "56.08", "56.09"]
	var sv_no_taman := _table_state(env5, "soviet", "1943-09-26", 1977)
	for raw_id: Variant in (sv_no_taman.units as Dictionary).keys():
		var unit: Dictionary = sv_no_taman.units[raw_id]
		if str(unit.get("side", "")) != "axis":
			continue
		if MapData.normalize_hex(str(unit.get("hex", ""))) in TAMAN_AXIS_HEXES:
			sv_no_taman.units.erase(raw_id)
	var kerch_kept := 0
	for raw_id: Variant in (sv_no_taman.units as Dictionary).keys():
		var unit: Dictionary = sv_no_taman.units[raw_id]
		if str(unit.get("side", "")) == "axis" \
				and MapData.normalize_hex(str(unit.get("hex", ""))) == "46.10":
			kerch_kept += 1
	var sv_no_taman_res := Match.apply(sv_no_taman, "soviet", {"type": "roll-supply"}, game5)
	var sv_no_taman_rec: Dictionary = sv_no_taman.supplyRolls.get("2:soviet", {})
	expect.call(sv_no_taman_res.ok and kerch_kept > 0
		and not Match._axis_taman_ground(sv_no_taman, game5)
		and int(sv_no_taman_rec.get("drm", 0)) == -5
		and int(sv_no_taman_rec.get("tokens", 0)) == 4,
		"苏军 1943 年塔曼无轴心地面单位时 -5 DRM（克里米亚侧 F46.10 有轴心单位也不抵消）")
	# 反向：轴心单位只在塔曼 F48.08，克里米亚侧清空，-5 DRM 不触发。
	var sv_taman_only := _table_state(env5, "soviet", "1943-09-26", 1977)
	for raw_id: Variant in (sv_taman_only.units as Dictionary).keys():
		var unit: Dictionary = sv_taman_only.units[raw_id]
		if str(unit.get("side", "")) != "axis":
			continue
		if MapData.normalize_hex(str(unit.get("hex", ""))) != "48.08":
			sv_taman_only.units.erase(raw_id)
	var sv_taman_only_res := Match.apply(sv_taman_only, "soviet", {"type": "roll-supply"}, game5)
	var sv_taman_only_rec: Dictionary = sv_taman_only.supplyRolls.get("2:soviet", {})
	expect.call(sv_taman_only_res.ok and int(sv_taman_only_rec.get("drm", 0)) == 0,
		"苏军 1943 年轴心单位只在塔曼 F48.08 时无 -5 DRM")

	## 轴心 Replacement：Taman 苏控 -2；Alert 抽池 → 待放置 → HQ 落子 → 阵亡回池。
	var ax_rep5 := _table_state(env5, "axis", "1943-09-26", 1977)
	var rep5_res := Match.apply(ax_rep5, "axis", {"type": "roll-replacements"}, game5)
	expect.call(rep5_res.ok and int(ax_rep5.replacementRolls.get("2:axis", {}).get("drm", 0)) == 0,
		"05 轴心补员表 Taman 轴心控制时无 -2 DRM")
	var alert_state: Dictionary = {}
	var alert_seed := -1
	for seed_value: int in range(1, 80):
		var cand := _table_state(env7, "axis", "1944-04-12", seed_value)
		var cand_res := Match.apply(cand, "axis", {"type": "roll-replacements"}, game7)
		var cand_rec: Dictionary = cand.replacementRolls.get("2:axis", {})
		var cand_out: Dictionary = cand_rec.get("result", {}) if cand_rec.get("result") is Dictionary else {}
		if cand_res.ok and int(cand_out.get("alert", 0)) == 1:
			alert_state = cand
			alert_seed = seed_value
			break
	expect.call(alert_seed > 0, "07 轴心 1944-04-12 补员表可抽到 Alert 结果")
	if alert_seed <= 0:
		return
	var alert_rec: Dictionary = alert_state.replacementRolls.get("2:axis", {})
	var alert_result: Dictionary = alert_rec.get("result", {})
	var drawn: Dictionary = alert_rec.get("alertDrawn", {}) if alert_rec.get("alertDrawn") is Dictionary else {}
	var pending: Dictionary = alert_state.get("pendingAlert", {}) if alert_state.get("pendingAlert") is Dictionary else {}
	var pool_before := _alert_pool_total(env7)
	var pool_after_draw := _alert_pool_total(alert_state)
	expect.call(int(alert_rec.get("drm", 0)) == -2 and int(alert_result.get("alert", 0)) == 1
		and not drawn.is_empty() and pending.get("side") == "axis"
		and str(pending.get("definitionId", "")) == str(drawn.get("definitionId", ""))
		and pool_before - pool_after_draw == 1,
		"07 轴心补员表 Taman 苏控 -2 DRM；Alert 结果从场外池随机抽取并生成待放置回执")
	var hq_hexes: Array = Match.alert_hq_hexes(alert_state, "axis", game7)
	var alert_proj := SeriesProjection.project({"phase": "reinforcement", "actor": "axis"}, alert_state, game7)
	var alert_opts := _option_actions(alert_proj.modules.replacement.window, "place-alert-unit")
	expect.call(not hq_hexes.is_empty() and alert_opts.size() == hq_hexes.size()
		and (alert_proj.modules.replacement.window.rows as Array).any(
			func(row: Dictionary) -> bool: return str(row.get("label", "")) == "Alert 待放置"),
		"L3 投影为每个轴心 HQ 格给出 Alert 放置按钮并显示待放置行")
	var blocked_alert := alert_state.duplicate(true)
	blocked_alert.supplyRolls["2:axis"] = {}
	blocked_alert.replacementRolls["2:axis"] = {}
	var blocked_res := Match._complete_phase(blocked_alert, "axis", game7)
	expect.call(not blocked_res.ok and str(blocked_res.get("errorCode", "")) == "crimea:alert-open",
		"Alert 待放置未落地前增援阶段不能收口")
	var place_action: Dictionary = (alert_opts[0] as Dictionary).get("action", {})
	var placed_res := Match.apply(alert_state, "axis", place_action, game7)
	var placements: Array = alert_state.get("alertPlacements", []) if alert_state.get("alertPlacements") is Array else []
	var alert_unit_id := str((placements[0] as Dictionary).get("id", "")) if placements.size() == 1 else ""
	var alert_unit: Dictionary = alert_state.units.get(alert_unit_id, {}) \
		if alert_unit_id != "" and alert_state.units.get(alert_unit_id) is Dictionary else {}
	expect.call(placed_res.ok and str(place_action.get("hex", "")) == str(hq_hexes[0])
		and not alert_state.has("pendingAlert") and not alert_unit.is_empty()
		and bool(alert_unit.get("isAlert", false)) and str(alert_unit.get("group", "")) == "alert"
		and str(alert_unit.get("alertPoolRef", "")) == str(pending.get("ref", "")),
		"Alert 单位按所选 HQ 格落盘、带 Alert 标记并清除待放置回执")
	var after_place_proj := SeriesProjection.project({"phase": "reinforcement", "actor": "axis"}, alert_state, game7)
	expect.call((after_place_proj.modules.replacement.window.rows as Array).any(
		func(row: Dictionary) -> bool: return str(row.get("label", "")) == "Alert 放置"),
		"L3 投影记录本回合 Alert 落点日志")
	if alert_unit_id != "" and alert_state.units.has(alert_unit_id):
		alert_state.deadPile.append(alert_state.units[alert_unit_id].duplicate(true))
		var recycle_res := Match.apply(alert_state, "axis", {"type": "roll-supply"}, game7)
		expect.call(recycle_res.ok and _alert_pool_total(alert_state) == pool_before
			and alert_state.units.has(alert_unit_id)
			and not (alert_state.deadPile as Array).any(
				func(entry: Variant) -> bool:
					return entry is Dictionary and bool((entry as Dictionary).get("isAlert", false))),
			"阵亡清单中的 Alert 单位在下一次成功动作后回场外池、不留在死亡堆")
	var no_hq := _table_state(env7, "axis", "1944-04-12", alert_seed)
	for raw_id: Variant in (no_hq.units as Dictionary).keys():
		if str((no_hq.units[raw_id] as Dictionary).get("side", "")) == "axis":
			no_hq.units.erase(raw_id)
	var no_hq_res := Match.apply(no_hq, "axis", {"type": "roll-replacements"}, game7)
	var no_hq_rec: Dictionary = no_hq.replacementRolls.get("2:axis", {})
	expect.call(no_hq_res.ok and int((no_hq_rec.get("result", {}) as Dictionary).get("alert", 0)) == 1
		and str(no_hq_rec.get("alertDiscarded", "")) == "no-hq"
		and not no_hq.has("pendingAlert") and Match.alert_hq_hexes(no_hq, "axis", game7).is_empty(),
		"轴心无 HQ 时 Alert 结果作废并记录 no-hq，不生成待放置回执")

	## 轴心重建 1943-10-26 起仅在 Constanta Box；1943-44 Pax 仅能重建德军。
	var rebuild_state := _table_state(env7, "axis", "1944-04-12", 1977)
	rebuild_state.replacements.axis = {"pax": 10, "eq": [4], "air": 0, "special": 1}
	rebuild_state.deadPile.append({"ref": "Rum 31 Engr Bn"})
	var placement := Match.rebuild_placement(rebuild_state, "axis", {}, game7)
	expect.call(placement.ok and str(placement.value.get("kind", "")) == "box"
		and str(placement.value.get("box", "")) == "constanta",
		"07 1944-04-12 轴心重建落点强制 Constanta Box")
	var german_index := _dead_index(rebuild_state, "Ge Turkmen Ost Bn")
	var german_rebuild := Match.apply(rebuild_state, "axis",
		{"type": "rebuild-dead-unit", "deadIndex": german_index, "steps": 1}, game7)
	var rebuilt_box := _offmap_unit(rebuild_state, "constanta", "Ge Turkmen Ost Bn")
	expect.call(german_rebuild.ok and int(rebuild_state.replacements.axis.pax) == 9
		and not rebuilt_box.is_empty() and str(rebuilt_box.get("id", "")) == "07-liberation-offensive:rebuilt:1"
		and str(rebuilt_box.get("location", {}).get("kind", "")) == "box"
		and str(rebuilt_box.get("location", {}).get("id", "")) == "constanta",
		"轴心德军单位 1 Pax 重建后进入 Constanta Box")
	var rum_index := _dead_index(rebuild_state, "Rum 31 Engr Bn")
	var rum_rebuild := Match.apply(rebuild_state, "axis",
		{"type": "rebuild-dead-unit", "deadIndex": rum_index, "steps": 1}, game7)
	var rebuild_proj := SeriesProjection.project({"phase": "reinforcement", "actor": "axis"}, rebuild_state, game7)
	var rebuild_opts := _option_actions(rebuild_proj.modules.replacement.window, "rebuild-dead-unit")
	expect.call(not rum_rebuild.ok and str(rum_rebuild.get("errorCode", "")) == "crimea:rebuild-axis-nation"
		and int(rebuild_state.replacements.axis.pax) == 9
		and not rebuild_opts.any(func(opt: Dictionary) -> bool:
			return str((opt as Dictionary).get("label", "")).contains("Rum 31 Engr Bn")),
		"1943-44 轴心 Pax 拒绝重建罗马尼亚单位，L3 投影不生成其重建按钮")

	## Air 结果接线：恢复受损机上单位或从死亡堆重建完整机，阶段末清空不可留存。
	var air_state := _table_state(env7, "soviet", "1944-04-12", 1977)
	air_state.replacements.soviet = {"pax": 0, "eq": [], "air": 2, "special": 0}
	var plane_id := "crm_0214"
	air_state.aircraft["probe-plane"] = {"id": "probe-plane", "definitionId": plane_id,
		"unitId": plane_id, "ref": "Sov P.40", "side": "soviet", "hex": "54.07",
		"group": "air", "reduced": true, "active": true}
	air_state.deadPile.append({"id": "dead-plane", "definitionId": plane_id, "unitId": plane_id,
		"ref": "Sov P.40", "group": "air", "side": "soviet", "reduced": false})
	var air_index := (air_state.deadPile as Array).size() - 1
	var air_choices := Match.air_replacement_choices(air_state, "soviet", game7)
	var air_proj := SeriesProjection.project({"phase": "reinforcement", "actor": "soviet"}, air_state, game7)
	var recover_opts := _option_actions(air_proj.modules.replacement.window, "recover-air-unit")
	var rebuild_air_opts := _option_actions(air_proj.modules.replacement.window, "rebuild-air-unit")
	expect.call((air_choices.get("recover", []) as Array).size() == 1
		and (air_choices.get("rebuild", []) as Array).size() == 1
		and recover_opts.size() == 1 and rebuild_air_opts.size() > 0
		and rebuild_air_opts.size() == (((air_choices.rebuild[0] as Dictionary).get("bases", []) as Array).size()),
		"Air 结果投影同时给出受损恢复与死亡堆重建候选，并按可用空军基地逐格给按钮")
	var recover_res := Match.apply(air_state, "soviet", (recover_opts[0] as Dictionary).action, game7)
	expect.call(recover_res.ok
		and bool(air_state.aircraft["probe-plane"].get("reduced", true)) == false
		and int(air_state.replacements.soviet.air) == 1,
		"Air 结果恢复图上受损空军单位并扣 1 次 Air")
	var rebuild_air_res := Match.apply(air_state, "soviet", (rebuild_air_opts[0] as Dictionary).action, game7)
	var new_plane: Dictionary = air_state.aircraft.get("07-liberation-offensive:air_rebuilt:1", {})
	expect.call(rebuild_air_res.ok and int(air_state.replacements.soviet.air) == 0
		and str(new_plane.get("group", "")) == "air" and bool(new_plane.get("active", false))
		and not bool(new_plane.get("reduced", true))
		and not (air_state.deadPile as Array).any(
			func(entry: Variant) -> bool:
				return entry is Dictionary and str((entry as Dictionary).get("id", "")) == "dead-plane"),
		"Air 结果从死亡堆重建完整空军单位并按空军基地容量落点")
	var clear_state := _table_state(env7, "soviet", "1944-04-12", 1977)
	clear_state.replacements.soviet = {"pax": 3, "eq": [4], "air": 1, "special": 1}
	Match._clear_immediate_replacements(clear_state, "soviet")
	expect.call(not clear_state.replacements.soviet.has("air")
		and not clear_state.replacements.soviet.has("eq")
		and not clear_state.replacements.soviet.has("special")
		and int(clear_state.replacements.soviet.pax) == 3,
		"增援阶段结束时立即重建结果（Eq/Special/Air）清空，可留存 Pax 保留")


static func _table_state(base: Dictionary, side: String, date: String,
		seed_value: int = 1977) -> Dictionary:
	var state: Dictionary = base.duplicate(true)
	state["kind"] = "playing"
	state["turn"] = 2
	state["date"] = date
	state["weather"] = {"ground": "dry", "flight": "normal", "rolled": true, "iceTrack": "inactive"}
	var cursor: Dictionary = Phase.player_turn_start(side)
	cursor["phase"] = Phase.REINFORCEMENT
	state["cursor"] = cursor
	state["supplyRolls"] = {}
	state["replacementRolls"] = {}
	state["replacements"] = {"axis": {"pax": 0, "eq": [], "air": 0, "special": 0},
		"soviet": {"pax": 0, "eq": [], "air": 0, "special": 0}}
	state["rng"] = Rng.create_rng_state(seed_value)
	state.erase("pendingAlert")
	state.erase("alertPlacements")
	state.erase("airReplacements")
	state.erase("airRebuildSerial")
	state.erase("alertSerial")
	return state


static func _dump_tokens(state: Dictionary, dump_id: String) -> int:
	var dumps: Variant = state.get("dumps", {})
	if not dumps is Dictionary:
		return 0
	var dump: Variant = (dumps as Dictionary).get(dump_id, {})
	return int((dump as Dictionary).get("tokens", 0)) if dump is Dictionary else 0


static func _alert_pool_total(state: Dictionary) -> int:
	var total := 0
	var pool: Variant = state.get("alertPool", {})
	if pool is Dictionary:
		for raw: Variant in (pool as Dictionary).values():
			if raw is Dictionary:
				total += int((raw as Dictionary).get("count", 0))
	return total


static func _dead_index(state: Dictionary, ref_name: String) -> int:
	var dead: Variant = state.get("deadPile", [])
	if dead is Array:
		for i in (dead as Array).size():
			var entry: Variant = (dead as Array)[i]
			if entry is Dictionary and str((entry as Dictionary).get("ref", "")) == ref_name:
				return i
	return -1


static func _offmap_unit(state: Dictionary, box: String, ref_name: String) -> Dictionary:
	var offmap: Variant = state.get("offMap", {})
	if offmap is Dictionary and (offmap as Dictionary).get(box) is Array:
		for raw: Variant in (offmap as Dictionary)[box]:
			if raw is Dictionary and str((raw as Dictionary).get("ref", "")) == ref_name:
				return raw
	return {}


static func _option_actions(window: Dictionary, type_value: String) -> Array:
	var out: Array = []
	var options: Variant = window.get("options", [])
	if options is Array:
		for raw: Variant in options:
			if raw is Dictionary:
				var action: Variant = (raw as Dictionary).get("action", {})
				if action is Dictionary and str((action as Dictionary).get("type", "")) == type_value:
					out.append(raw)
	return out


## 05 专规（L3）：第 4 乌克兰方面军——到达六档、到场整块落到印刷格、到场后两回合、
## 「任何激活回合」块与 Regrouping/Offensive 姿态。全部按 Playbook p17–p18 原文。
static func _fourth_ukrainian_cases(expect: Callable) -> void:
	var read := JsonFile.read("res://works/crimea/scenarios/05-cross-of-iron/data.json")
	expect.call(read.ok, "05 数据可读")
	if not read.ok:
		return
	var data: Dictionary = read.value.document
	var schedule := FourthUkrainian.schedule_rows(data)
	expect.call(schedule.size() == 6, "4 Ukr 到达日程共六档")
	expect.call(FourthUkrainian.roll_succeeds(schedule[0], 6)
		and not FourthUkrainian.roll_succeeds(schedule[0], 5), "10-26 仅 1D6=6 到场")
	expect.call(FourthUkrainian.roll_succeeds(schedule[4], 4)
		and not FourthUkrainian.roll_succeeds(schedule[4], 3), "11-08 4-6 到场")
	expect.call(FourthUkrainian.automatic(schedule[5])
		and FourthUkrainian.roll_succeeds(schedule[5], 1), "11-12 自动到场")
	var arrival_block := FourthUkrainian.block(data, FourthUkrainian.CH_OF_ARRIVAL)
	expect.call(FourthUkrainian.note_hex(arrival_block.entries[0]) == "F15.29",
		"到场块首条印刷落点 F15.29")
	expect.call(FourthUkrainian.level_one_airbases(arrival_block) == ["F10.31", "F15.29", "F34.30"],
		"到场块印刷三处 Level-I 基地")
	var supplies := FourthUkrainian.supply_placements(arrival_block)
	expect.call(supplies.size() == 2 and str(supplies[0].hex) == "15.29" and int(supplies[0].sp) == 3
		and str(supplies[1].hex) == "31.28" and int(supplies[1].sp) == 2,
		"到场块印刷补给 3 SP F15.29 / 2 SP F31.28")
	var opened := Match.open("05-cross-of-iron", 20261225)
	expect.call(opened.ok, "05 可开局（4 Ukr 用例）")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	expect.call(_complete_setup(game), "05 初设可完成（4 Ukr 用例）")
	var state: Dictionary = game.record.state
	var dates: Array = game.scenario.turnDates
	state["kind"] = "playing"
	state["fourthUkrainian"] = Match._fourth_ukrainian_initial()
	if not state.get("cursor") is Dictionary:
		state["cursor"] = {}
	state.cursor["phase"] = Phase.REINFORCEMENT
	state["turn"] = 10
	state["date"] = "1943-10-26"
	var first := Match._roll_fourth_ukrainian_arrival(state, "soviet", game)
	expect.call(first.ok, "10-26 到达骰可掷")
	var fu: Dictionary = state.fourthUkrainian
	if bool(fu.get("arrived", false)):
		expect.call(_fu_ground_total(state) == 16 and int(_fu_ground(state).get("15.29", 0)) == 6,
			"到场块共 16 枚，其中 F15.29 六枚（HQ51/19Tk/79/202/10GdCav/1T）")
		expect.call(int(_fu_ground(state).get("20.27", 0)) == 3, "到场块落 F20.27 三个步兵师")
		expect.call(int(_fu_ground(state).get("31.28", 0)) == 5, "到场块落 F31.28 五枚（HQ28/87/347/2×Gd4-4-3）")
		expect.call(int(_fu_ground(state).get("10.31", 0)) == 1
			and int(_fu_ground(state).get("34.30", 0)) == 1, "两处 Level-I 基地各放 1T（wagon 背面）")
		expect.call(_fu_planes(state) == 4, "到场块落 4 架飞机（2×La.5 + 2×Yak.7b）")
		var plane_hexes: Array = _fu_plane_hexes(state)
		var base_ok := true
		for hex: String in plane_hexes:
			if not ["10.31", "15.29", "34.30"].has(hex):
				base_ok = false
		expect.call(base_ok, "到场飞机落在新落成的乌克兰 Level-I 基地")
		expect.call(int(_dump_tokens(state, Board.dump_id("soviet", "15.29"))) == 12
			and int(_dump_tokens(state, Board.dump_id("soviet", "31.28"))) == 8,
			"到场补给 3 SP→F15.29、2 SP→F31.28（dump 12/8 点）")
		var base_levels := {}
		for raw_base: Variant in (state.get("airBases", []) as Array):
			if raw_base is Dictionary:
				base_levels[str((raw_base as Dictionary).get("hex", ""))] = \
					int((raw_base as Dictionary).get("level", 0))
		expect.call(int(base_levels.get("10.31", 0)) == 1 and int(base_levels.get("15.29", 0)) == 1
			and int(base_levels.get("34.30", 0)) == 1, "三处印刷 Level-I 基地登记为 1 级")
		var marker_ok := false
		for raw_marker: Variant in (state.get("markers", []) as Array):
			if raw_marker is Dictionary \
					and str((raw_marker as Dictionary).get("ref", "")) == "Sov 4 Ukr Front - 8th Air Army":
				marker_ok = str((raw_marker as Dictionary).get("hex", "")) == "24.34"
		expect.call(marker_ok, "8th Air Army 标记落 F24.34（不是飞机）")
		expect.call((fu.get("hqs", []) as Array).size() == 2, "登记两个 4 Ukr HQ（51/28 集团军）")
		var arrived_turn := int(fu.get("arrivedTurn", 0))
		state["turn"] = arrived_turn + 1
		state["date"] = str(dates[arrived_turn])
		Match._fourth_ukrainian_turn_start(state, game)
		expect.call(_fu_ground_total(state) == 25, "「Turn after Arrival」再落 9 枚（地面合计 25）")
		Match._fourth_ukrainian_turn_start(state, game)
		expect.call(_fu_ground_total(state) == 25, "同回合重复推进不重复落子")
		state["turn"] = arrived_turn + 2
		if arrived_turn + 1 < dates.size():
			state["date"] = str(dates[arrived_turn + 1])
		Match._fourth_ukrainian_turn_start(state, game)
		expect.call(str(state.fourthUkrainian.get("posture", "")) == "regrouping",
			"「Second Turn after Arrival」转为 Regrouping")
		expect.call(_fu_regrouping_planes(state) == 4, "Regrouping 传给 4 Ukr 全部 4 架飞机")
		# Regrouping 生效前（到场后第 1 回合）不得改姿态
		state["turn"] = arrived_turn + 1
		var early := {"scenarioId": "05-cross-of-iron", "phase": "reinforcement",
			"actor": "soviet", "date": str(dates[arrived_turn]), "turn": arrived_turn + 1}
		var early_module: Variant = (SeriesProjection.project(early, state, game).get("modules", {}) as Dictionary) \
			.get("conditional_arrivals", {})
		var early_options: Array = (early_module as Dictionary).get("options", []) if early_module is Dictionary else []
		var early_activation := false
		for raw_option: Variant in early_options:
			if raw_option is Dictionary \
					and str((((raw_option as Dictionary).get("action", {})) as Dictionary).get("type", "")) \
						== "roll-fourth-ukrainian-activation":
				early_activation = true
		expect.call(not early_activation, "到场后第 1 回合（Regrouping 未生效）不给激活骰按钮")
		var early_roll := Match._roll_fourth_ukrainian_activation(state, "soviet", {"hqHex": "15.29"}, game)
		expect.call(not early_roll.ok and str(early_roll.get("errorCode", ""))
			== "crimea:fourth-ukrainian-regrouping-pending", "Regrouping 未生效时掷激活骰被拒")
		expect.call(str(state.fourthUkrainian.get("posture", "")) == "regrouping",
			"被拒的激活骰不改姿态")
		state["turn"] = arrived_turn + 2
		var hq_hex := _fu_hq_hex(state)
		expect.call(not hq_hex.is_empty(), "可取得 4 Ukr HQ 所在格")
		var hq_before := int(_fu_ground(state).get(hq_hex, 0))
		var sp_before := int(_dump_tokens(state, Board.dump_id("soviet", hq_hex)))
		var view := {"scenarioId": "05-cross-of-iron", "phase": "reinforcement",
			"actor": "soviet", "date": "1943-10-26", "turn": int(state.get("turn", 10))}
		var projected := SeriesProjection.project(view, state, game)
		var module: Variant = (projected.get("modules", {}) as Dictionary).get("conditional_arrivals", {})
		expect.call(module is Dictionary and bool((module as Dictionary).get("enabled", false)),
			"05 投影启用 4 Ukr 模块")
		var fu_rows: Array = (module as Dictionary).get("rows", []) if module is Dictionary else []
		expect.call(fu_rows.size() >= 2, "4 Ukr 投影给出到达与姿态行")
		var has_activation_option := false
		for raw_option: Variant in ((module as Dictionary).get("options", []) if module is Dictionary else []):
			if raw_option is Dictionary \
					and str((((raw_option as Dictionary).get("action", {})) as Dictionary).get("type", "")) \
						== "roll-fourth-ukrainian-activation":
				has_activation_option = true
		expect.call(has_activation_option, "4 Ukr 投影给出激活骰按钮（按 HQ 格）")
		# 投影必须真的进得了共享 L2 面板（否则实机不可达）
		var panel = L2Panel.new()
		panel.set_l2(SeriesProjection.build_profile(), projected)
		var panel_texts: Array = []
		_collect_texts(panel, panel_texts)
		expect.call(panel_texts.has("条件增援"), "05 的 4 Ukr 段在共享 L2 面板里有标题")
		expect.call(panel_texts.has("4 Ukr 到达") and panel_texts.has("4 Ukr 姿态"),
			"共享 L2 面板渲染 4 Ukr 到达与姿态行")
		var panel_button := false
		for text: String in panel_texts:
			if text.begins_with("掷 4 Ukr 激活骰（→F%s）" % hq_hex):
				panel_button = true
		expect.call(panel_button, "共享 L2 面板显示按 HQ 格的激活骰按钮")
		panel.free()
		var hit := false
		for attempt in 40:
			state["turn"] = arrived_turn + 3 + attempt
			state.cursor["phase"] = Phase.REINFORCEMENT
			var rolled := Match._roll_fourth_ukrainian_activation(state, "soviet",
				{"hqHex": hq_hex}, game)
			if not rolled.ok:
				break
			if str(state.fourthUkrainian.get("posture", "")) == "offensive":
				hit = true
				break
		expect.call(hit, "2D6 命中 11-12 后进入 Offensive 姿态")
		if hit:
			expect.call(int(state.fourthUkrainian.get("activations", 0)) == 1, "激活计数为 1")
			expect.call(_fu_regrouping_planes(state) == 0, "进攻姿态清掉 4 Ukr 飞机的 regroup 标记")
			expect.call(int(_dump_tokens(state, Board.dump_id("soviet", hq_hex))) == sp_before + 12,
				"「任何激活回合」把 3 SP 放到该 HQ 格")
			var hq_units := int(_fu_ground(state).get(hq_hex, 0))
			expect.call(hq_units == hq_before + 3,
				"「任何激活回合」在 HQ 格再落 3 枚拆分单位（%d→%d）" % [hq_before, hq_before + 3])
	# 自动档：11-12 未到场则自动到场
	var auto := Match.open("05-cross-of-iron", 7)
	if auto.ok:
		var auto_game: Dictionary = auto.value
		if _complete_setup(auto_game):
			var auto_state: Dictionary = auto_game.record.state
			auto_state["kind"] = "playing"
			auto_state["fourthUkrainian"] = Match._fourth_ukrainian_initial()
			auto_state["turn"] = 15
			auto_state["date"] = "1943-11-12"
			Match._fourth_ukrainian_turn_start(auto_state, auto_game)
			expect.call(bool(auto_state.fourthUkrainian.get("arrived", false)),
				"1943-11-12 未到场时自动到场")
			expect.call(int(_fu_ground(auto_state).get("15.29", 0)) == 6,
				"自动到场同样落 F15.29 六枚")
	# 到达骰去重：同一回合第二次掷骰必须被拒
	var dup := Match.open("05-cross-of-iron", 99)
	if dup.ok:
		var dup_game: Dictionary = dup.value
		if _complete_setup(dup_game):
			var dup_state: Dictionary = dup_game.record.state
			dup_state["kind"] = "playing"
			dup_state["fourthUkrainian"] = Match._fourth_ukrainian_initial()
			if not dup_state.get("cursor") is Dictionary:
				dup_state["cursor"] = {}
			dup_state.cursor["phase"] = Phase.REINFORCEMENT
			dup_state["turn"] = 10
			dup_state["date"] = "1943-10-26"
			dup_state.fourthUkrainian["rolled"] = {"1943-10-26": 3}
			var again := Match._roll_fourth_ukrainian_arrival(dup_state, "soviet", dup_game)
			expect.call(not again.ok and str(again.get("errorCode", "")) == "crimea:fourth-ukrainian-rolled",
				"同一回合重复掷到达骰被拒")
			dup_state["date"] = "1943-09-26"
			var outside := Match._roll_fourth_ukrainian_arrival(dup_state, "soviet", dup_game)
			expect.call(not outside.ok and str(outside.get("errorCode", "")) == "crimea:fourth-ukrainian-window",
				"非到达窗口回合不可掷 4 Ukr 到达骰")


static func _collect_texts(node: Node, out: Array) -> void:
	if node is Label:
		var text := (node as Label).text
		if text != "":
			out.append(text)
	elif node is Button:
		out.append((node as Button).text)
	for child: Node in node.get_children():
		_collect_texts(child, out)


static func _fu_ground(state: Dictionary) -> Dictionary:
	var tally := {}
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw_unit is Dictionary or not bool((raw_unit as Dictionary).get("fourthUkrainian", false)):
			continue
		var hex := MapData.normalize_hex(str((raw_unit as Dictionary).get("hex", "")))
		tally[hex] = int(tally.get(hex, 0)) + 1
	return tally


static func _fu_ground_total(state: Dictionary) -> int:
	var total := 0
	for value: Variant in _fu_ground(state).values():
		total += int(value)
	return total


static func _fu_plane_hexes(state: Dictionary) -> Array:
	var out: Array = []
	for raw_plane: Variant in (state.get("aircraft", {}) as Dictionary).values():
		if raw_plane is Dictionary and bool((raw_plane as Dictionary).get("fourthUkrainian", false)):
			out.append(MapData.normalize_hex(str((raw_plane as Dictionary).get("hex", ""))))
	return out


static func _fu_planes(state: Dictionary) -> int:
	return _fu_plane_hexes(state).size()


static func _fu_regrouping_planes(state: Dictionary) -> int:
	var count := 0
	for raw_plane: Variant in (state.get("aircraft", {}) as Dictionary).values():
		if raw_plane is Dictionary and bool((raw_plane as Dictionary).get("fourthUkrainian", false)) \
				and bool((raw_plane as Dictionary).get("regrouping", false)):
			count += 1
	return count


static func _fu_hq_hex(state: Dictionary) -> String:
	var hqs: Array = state.fourthUkrainian.get("hqs", [])
	var found := ""
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw_unit is Dictionary or str((raw_unit as Dictionary).get("side", "")) != "soviet":
			continue
		if not hqs.has(str((raw_unit as Dictionary).get("ref", ""))):
			continue
		var hex := MapData.normalize_hex(str((raw_unit as Dictionary).get("hex", "")))
		if not hex.is_empty() and (found.is_empty() or hex < found):
			found = hex
	return found


## 克里米亚 05/06/07 §1.2/§2.1a/§3.1a/§1.4b/§1.1a：Railheads 双端点、宽轨分界、补给源日历、
## 4th Ukr 到场/端头前推与轴心进入乌克兰格的激活触发。
static func _railheads_cases(expect: Callable) -> void:
	var opened := Match.open("05-cross-of-iron", 20261228)
	expect.call(opened.ok, "05 可开局（铁路端头用例）")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	expect.call(_complete_setup(game), "05 初设可完成（铁路端头用例）")
	var state: Dictionary = game.record.state
	var map: Dictionary = game.map
	expect.call(state.get("railheads") == ["58.01", "62.02"], "05 初设苏军端头 F58.01/F62.02")
	var broad0: Dictionary = Match._rail_gauge_broad(state, game)
	expect.call(broad0.size() == 23 and broad0.has("48.08") and not broad0.has("10.31")
		and not broad0.has("13.29") and not broad0.has("27.25") and not broad0.has("36.35"),
		"05 开局宽轨仅塔曼 23 格（不含 F10.31/F13.29/F27.25/F36.35）")
	expect.call(RailGauge.edge_gauge(broad0, "48.08", "49.08") == "broad"
		and RailGauge.edge_gauge(broad0, "13.29", "14.28") == "standard",
		"塔曼铁路边为苏军宽轨、北线端头外为德式标准轨")
	# 补给源日历（§2.1a / §3.1a）：05 开局 09-26 轴心 36.35 仍有效、7.34 有效；09-30 起 36.35 失效。
	var axis_start: Array = Match._supply_sources(state, "axis", game)
	expect.call(axis_start.has("36.35") and axis_start.has("7.34"),
		"05 开局 1943-09-26 轴心补给源含 F36.35 与 F7.34")
	state["date"] = "1943-09-30"
	var axis_oct: Array = Match._supply_sources(state, "axis", game)
	expect.call(not axis_oct.has("36.35") and axis_oct.has("7.34"),
		"05 1943-09-30 起轴心 F36.35 失效、F7.34 仍在")
	var soviet_before: Array = Match._supply_sources(state, "soviet", game)
	expect.call(soviet_before == ["59.01", "62.02"], "05 4 Ukr 未到场时苏军仅 F59.01/F62.02")
	expect.call(Match._edge_line_open(map, "soviet", "58.01", "58.02", true, broad0)
		and not Match._edge_line_open(map, "axis", "58.01", "58.02", true, broad0)
		and Match._edge_line_open(map, "axis", "13.29", "14.28", true, broad0)
		and not Match._edge_line_open(map, "soviet", "13.29", "14.28", true, broad0),
		"轨距接线：F58.01→F58.02 仅苏军可走，F13.29→F14.28 仅轴心可走")
	expect.call(Match._axis_fourth_ukr_arrived({"fourthUkrainian": {"arrived": true}, "units": {}}, game)
		and not Match._axis_fourth_ukr_arrived({"fourthUkrainian": {"arrived": false}, "units": {}}, game),
		"2.1b DRM 认 4 Ukr 的 fu.arrived（仅凭该标志即可）")
	# 4 Ukr 到场（1943-11-12 自动档）：端头 F10.31/F36.35、Railhead 标记、宽轨 46 格。
	state["turn"] = 15
	state["date"] = "1943-11-12"
	Match._fourth_ukrainian_turn_start(state, game)
	expect.call(state.get("railheads") == ["58.01", "62.02", "10.31", "36.35"],
		"4 Ukr 到场把 F10.31/F36.35 并入苏军铁路端头")
	var rail_marker_hexes: Array = []
	for raw_marker: Variant in (state.get("markers", []) as Array):
		if raw_marker is Dictionary \
				and str((raw_marker as Dictionary).get("ref", "")) == Match.RAILHEAD_MARKER_REF:
			rail_marker_hexes.append(MapData.normalize_hex(str((raw_marker as Dictionary).get("hex", ""))))
	expect.call(rail_marker_hexes.has("10.31") and rail_marker_hexes.has("36.35")
		and rail_marker_hexes.size() == 2, "4 Ukr 到场落两枚 Railhead 标记（F10.31/F36.35）")
	var broad1: Dictionary = Match._rail_gauge_broad(state, game)
	expect.call(broad1.size() == 46 and broad1.has("10.31") and broad1.has("7.34")
		and broad1.has("48.08") and broad1.has("36.35") and not broad1.has("12.29"),
		"4 Ukr 到场后宽轨 46 格（北缘链与西支 F10.31→F7.34 转苏轨）")
	expect.call(RailGauge.edge_gauge(broad1, "10.31", "11.32") == "broad"
		and RailGauge.edge_gauge(broad1, "10.31", "11.31") == "standard"
		and RailGauge.edge_gauge(broad1, "11.31", "11.30") == "standard"
		and RailGauge.edge_gauge(broad1, "36.35", "36.34") == "standard",
		"到场后轨距分界：F10.31→F11.32 苏轨，F10.31→F11.31、F11.31→F11.30 与 F36.35→F36.34 仍德轨")
	var axis_arrived: Array = Match._supply_sources(state, "axis", game)
	expect.call(not axis_arrived.has("7.34"), "4 Ukr 到场后轴心 F7.34 不再是补给源（§2.1a）")
	var soviet_arrived: Array = Match._supply_sources(state, "soviet", game)
	expect.call(soviet_arrived.has("36.35") and soviet_arrived.has("10.31"),
		"4 Ukr 到场后苏军补给源新增 F36.35 与 F10.31（§3.1a）")
	expect.call(Match._edge_line_open(map, "soviet", "10.31", "11.32", true, broad1)
		and not Match._edge_line_open(map, "axis", "10.31", "11.32", true, broad1)
		and Match._edge_line_open(map, "axis", "11.31", "11.30", true, broad1)
		and not Match._edge_line_open(map, "soviet", "11.31", "11.30", true, broad1),
		"轨距接线随端头更新：F10.31→F11.32 转苏轨，F11.31→F11.30 仍德轨")
	# 投影：rail 模块显示苏军铁路端头。
	var view := {"scenarioId": "05-cross-of-iron", "phase": "reinforcement",
		"actor": "soviet", "date": str(state.get("date", "")), "turn": int(state.get("turn", 1))}
	var projected := SeriesProjection.project(view, state, game)
	var rail_module: Variant = (projected.get("modules", {}) as Dictionary).get("rail", {})
	var rail_rows: Array = ((rail_module as Dictionary).get("capacity", {}) as Dictionary) \
		.get("rows", []) if rail_module is Dictionary else []
	var rail_text := ""
	for raw_row: Variant in rail_rows:
		if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")) == "苏军铁路端头":
			rail_text = str((raw_row as Dictionary).get("value", ""))
	expect.call(rail_text == "F58.01、F62.02、F10.31、F36.35",
		"投影 rail 模块显示苏军铁路端头列表（%s）" % rail_text)
	# §1.1a 区域几何：乌克兰格集含北线铁路格、排除克里米亚与塔曼。
	var ukraine: Dictionary = Regions.ukraine_hexes(map)
	var taman: Dictionary = Regions.taman_hexes(map)
	expect.call(taman.size() == 149 and ukraine.size() == 469,
		"§1.1a 区域划分：塔曼 149 格、乌克兰 469 格（%d/%d）" % [taman.size(), ukraine.size()])
	expect.call(ukraine.has("10.31") and ukraine.has("36.35") and ukraine.has("13.29")
		and ukraine.has("27.25") and ukraine.has("7.34") and ukraine.has("15.29")
		and not ukraine.has("16.26") and not ukraine.has("23.18") and not ukraine.has("17.26")
		and not ukraine.has("45.10") and not ukraine.has("48.08"),
		"乌克兰格集含 F10.31/F36.35/F13.29/F27.25/F7.34/F15.29，不含 F16.26/F23.18/F17.26/F45.10/F48.08")
	# 05 第 30 回合（1944-01-01）：resolve-arrivals 把端头前推到 F13.29/F27.25，宽轨 65 格。
	state["turn"] = 30
	state["date"] = "1944-01-01"
	state["kind"] = "playing"
	state["cursor"] = {"phase": Phase.REINFORCEMENT, "phasing": "soviet"}
	var resolved := Match.apply(state, "soviet", {"type": "resolve-arrivals"}, game)
	expect.call(resolved.ok, "05 第 30 回合苏军到达结算可执行（含铁路端头前推）")
	if resolved.ok:
		expect.call(state.get("railheads") == ["58.01", "62.02", "13.29", "27.25"],
			"第 30 回合端头前推至 F13.29/F27.25")
		expect.call(state.get("dumps", {}) is Dictionary and not _has_railhead_at(state, "10.31")
			and not _has_railhead_at(state, "36.35")
			and _has_railhead_at(state, "13.29") and _has_railhead_at(state, "27.25"),
			"Railhead 标记随端头前移至 F13.29/F27.25")
		var broad2: Dictionary = Match._rail_gauge_broad(state, game)
		expect.call(broad2.size() == 65 and RailGauge.edge_gauge(broad2, "12.29", "13.29") == "broad"
			and RailGauge.edge_gauge(broad2, "13.29", "14.28") == "standard"
			and RailGauge.edge_gauge(broad2, "27.24", "27.25") == "standard"
			and RailGauge.edge_gauge(broad2, "27.25", "28.25") == "broad"
			and RailGauge.edge_gauge(broad2, "36.34", "36.35") == "broad",
			"前推后宽轨 65 格：F13.29/F27.25 为端点，F36.35–F27.25 全线转苏轨")
		var logbook: Dictionary = state.get("arrivalLog", {})
		var row_text := ""
		for raw_row: Variant in (logbook.get("1944-01-01:soviet", {}).get("rows", []) as Array):
			if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")) == "铁路端头前推":
				row_text += str((raw_row as Dictionary).get("value", ""))
		expect.call(row_text.contains("10.31 → F13.29") and row_text.contains("36.35 → F27.25"),
			"到达结算日志记下两条端头前推")
	# 07 开局同口径（F13.29/F27.25/F48.08，宽轨 65 格）。
	var seven := Match.open("07-liberation-offensive", 20261228)
	expect.call(seven.ok, "07 可开局（铁路端头用例）")
	if seven.ok:
		var seven_game: Dictionary = seven.value
		var seven_state: Dictionary = seven_game.record.state
		expect.call(seven_state.get("railheads") == ["13.29", "27.25", "48.08"],
			"07 初设端头 F13.29/F27.25/F48.08")
		var broad07: Dictionary = Match._rail_gauge_broad(seven_state, seven_game)
		expect.call(broad07.size() == 65 and broad07.has("48.08") and broad07.has("13.29")
			and broad07.has("27.25") and broad07.has("36.35") and not broad07.has("14.28"),
			"07 开局宽轨 65 格与 05 第 30 回合一致")
		var seven_soviet: Array = Match._supply_sources(seven_state, "soviet", seven_game)
		expect.call(seven_soviet.has("36.35") and seven_soviet.has("10.31"),
			"07 开局苏军补给源含 F36.35 与 F10.31（1944-01-26 起）")
	# 05 轴心进入乌克兰格触发：仅在到场后第 2 回合起的 Regrouping 窗口生效，下一苏军玩家回合落地。
	var fu_open := Match.open("05-cross-of-iron", 20261229)
	expect.call(fu_open.ok, "05 可开局（乌克兰格触发用例）")
	if not fu_open.ok:
		return
	var fu_game: Dictionary = fu_open.value
	expect.call(_complete_setup(fu_game), "05 初设可完成（乌克兰格触发用例）")
	var fu_state: Dictionary = fu_game.record.state
	fu_state["kind"] = "playing"
	fu_state["turn"] = 15
	fu_state["date"] = "1943-11-12"
	Match._fourth_ukrainian_turn_start(fu_state, fu_game)
	expect.call(bool(fu_state.fourthUkrainian.get("arrived", false))
		and int(fu_state.fourthUkrainian.get("arrivedTurn", 0)) == 15,
		"触发用例：4 Ukr 于第 15 回合自动到场")
	var axis_ground := ""
	for raw_id: Variant in (fu_state.get("units", {}) as Dictionary).keys():
		var raw_unit: Variant = (fu_state.get("units", {}) as Dictionary)[raw_id]
		if raw_unit is Dictionary and Match._is_axis_ground_unit(raw_unit as Dictionary):
			axis_ground = str(raw_id)
			break
	expect.call(not axis_ground.is_empty(), "可定位一支轴心地面单位")
	# 到场后第 1 回合（第 16 回合）不属 Regrouping 窗口：进入乌克兰格不触发。
	fu_state["turn"] = 16
	Match._note_ukraine_incursion(fu_state, fu_game, [axis_ground], ["15.29"])
	expect.call(not bool(fu_state.fourthUkrainian.get("pendingActivation", false)),
		"到场后第 1 回合轴心进入乌克兰格不触发 4 Ukr 激活")
	# 非乌克兰格（克里米亚 F16.26）不触发。
	fu_state["turn"] = 17
	Match._note_ukraine_incursion(fu_state, fu_game, [axis_ground], ["16.26"])
	expect.call(not bool(fu_state.fourthUkrainian.get("pendingActivation", false)),
		"轴心进入克里米亚格（F16.26）不触发")
	# 第 17 回合（到场后第 2 回合）进入乌克兰格 F15.29：挂起，等下一苏军玩家回合。
	Match._note_ukraine_incursion(fu_state, fu_game, [axis_ground], ["15.29"])
	expect.call(bool(fu_state.fourthUkrainian.get("pendingActivation", false)),
		"到场后第 2 回合轴心地面单位进入 F15.29 → 4 Ukr 待激活")
	var log_before := (fu_state.fourthUkrainian.get("log", []) as Array).size()
	Match._note_ukraine_incursion(fu_state, fu_game, [axis_ground], ["10.31"])
	expect.call((fu_state.fourthUkrainian.get("log", []) as Array).size() == log_before,
		"已挂起时不重复记触发日志")
	var pending_view := {"scenarioId": "05-cross-of-iron", "phase": "reinforcement",
		"actor": "soviet", "date": "1943-12-05", "turn": 17}
	var pending_projected := SeriesProjection.project(pending_view, fu_state, fu_game)
	var pending_module: Variant = (pending_projected.get("modules", {}) as Dictionary) \
		.get("conditional_arrivals", {})
	var pending_row := false
	for raw_row: Variant in ((pending_module as Dictionary).get("rows", []) if pending_module is Dictionary else []):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")) == "4 Ukr 待激活":
			pending_row = true
	expect.call(pending_row, "投影显示「4 Ukr 待激活」行")
	# 下一苏军玩家回合开始（cursor 停在苏军 AIRCRAFT_REFIT 起点）：转进攻姿态并落「任何激活回合」块。
	var hq_hex := _fu_hq_hex(fu_state)
	var hq_before := int(_fu_ground(fu_state).get(hq_hex, 0))
	var sp_before := int(_dump_tokens(fu_state, Board.dump_id("soviet", hq_hex)))
	fu_state["cursor"] = {"phase": Phase.AIRCRAFT_REFIT, "phasing": "soviet"}
	var began := Match._fourth_ukrainian_begin_turn(fu_state, fu_game)
	expect.call(began.ok, "苏军玩家回合开始可落地待激活")
	expect.call(str(fu_state.fourthUkrainian.get("posture", "")) == "offensive"
		and not bool(fu_state.fourthUkrainian.get("pendingActivation", false))
		and int(fu_state.fourthUkrainian.get("activations", 0)) == 1
		and int(fu_state.fourthUkrainian.get("activationTurn", 0)) == 17,
		"乌克兰格触发把 4 Ukr 转 Offensive（第 17 回合，激活计数 1）")
	expect.call(int(_fu_ground(fu_state).get(hq_hex, 0)) == hq_before + 3
		and int(_dump_tokens(fu_state, Board.dump_id("soviet", hq_hex))) == sp_before + 12,
		"自动激活把 3 枚拆分单位与 3 SP 落到 4 Ukr HQ 格 F%s" % hq_hex)
	expect.call(_fu_regrouping_planes(fu_state) == 0, "进攻姿态清掉 4 Ukr 飞机 regroup 标记")
	# 非苏军玩家回合起点（轴心起点）不落地。
	fu_state.fourthUkrainian["pendingActivation"] = true
	fu_state["cursor"] = {"phase": Phase.AIRCRAFT_REFIT, "phasing": "axis"}
	var axis_begin := Match._fourth_ukrainian_begin_turn(fu_state, fu_game)
	expect.call(axis_begin.ok and bool(fu_state.fourthUkrainian.get("pendingActivation", false)),
		"轴心玩家回合起点不消费待激活")
	fu_state["cursor"] = {"phase": Phase.AIRCRAFT_REFIT, "phasing": "soviet"}
	fu_state["turn"] = 18
	fu_state.fourthUkrainian["pendingActivation"] = true
	var again := Match._fourth_ukrainian_begin_turn(fu_state, fu_game)
	expect.call(again.ok and str(fu_state.fourthUkrainian.get("posture", "")) == "offensive"
		and int(fu_state.fourthUkrainian.get("activations", 0)) == 2,
		"下个苏军回合再次触发可再激活（激活计数 2）")
	# 玩家回合结束：4 Ukr 由 Offensive 回到 Regrouping（只在苏军玩家回合结束时复位）。
	Match._fourth_ukrainian_end_player_turn(fu_state, fu_game, "axis")
	expect.call(str(fu_state.fourthUkrainian.get("posture", "")) == "offensive",
		"轴心方收口不把 4 Ukr 从 Offensive 复位")
	Match._fourth_ukrainian_end_player_turn(fu_state, fu_game, "soviet")
	expect.call(str(fu_state.fourthUkrainian.get("posture", "")) == "regrouping"
		and _fu_regrouping_planes(fu_state) == 4,
		"苏军玩家回合结束 4 Ukr 回到 Regrouping（飞机重新带 regroup 标记）")
	Match._fourth_ukrainian_end_player_turn(fu_state, fu_game, "soviet")
	expect.call(str(fu_state.fourthUkrainian.get("posture", "")) == "regrouping",
		"回合结束复位幂等")
	# 真实入口：回合终点先手窗口占位 cursor、choose-opening-first 选苏/轴先手、轴心清阶段交棒。
	var flow: Dictionary = fu_state.duplicate(true)
	flow["kind"] = "playing"
	flow["turn"] = 17
	flow["date"] = "1943-12-05"
	flow["outcome"] = ""
	flow["ice"] = {"turn": 17, "frozen": false, "streak": 0, "changeNextTurn": false}
	flow.fourthUkrainian["pendingActivation"] = true
	flow.fourthUkrainian["posture"] = "regrouping"
	flow.fourthUkrainian["activations"] = 0
	flow["cursor"] = {"first": "soviet", "phasing": "axis", "phase": Phase.CLEANUP}
	var ended := Match.apply(flow, "axis", {"type": "complete-phase"}, fu_game)
	expect.call(ended.ok and str(flow.get("kind", "")) == "opening-first"
		and str(flow.get("firstChooser", "")) in ["axis", "soviet"]
		and str(flow.cursor.get("phase", "")) == Phase.AIRCRAFT_REFIT
		and str(flow.cursor.get("phasing", "")) == "soviet"
		and bool(flow.fourthUkrainian.get("pendingActivation", false))
		and str(flow.fourthUkrainian.get("posture", "")) == "regrouping"
		and int(flow.fourthUkrainian.get("activations", 0)) == 0,
		"回合终点 opening-first 占位 cursor 不提前落地 4 Ukr 待激活")
	var chooser := str(flow.get("firstChooser", ""))
	var pick_soviet := "second" if chooser == "axis" else "first"
	var pick_axis := "first" if chooser == "axis" else "second"
	var hq2 := _fu_hq_hex(flow)
	var hq2_before := int(_fu_ground(flow).get(hq2, 0))
	var sp2_before := int(_dump_tokens(flow, Board.dump_id("soviet", hq2)))
	var chosen_s := Match.apply(flow, chooser, {"type": "choose-opening-first", "choice": pick_soviet}, fu_game)
	expect.call(chosen_s.ok, "choose-opening-first 选苏军先手可执行")
	if chosen_s.ok:
		var chosen_state: Dictionary = chosen_s.value
		expect.call(str(chosen_state.get("kind", "")) == "playing"
			and str(chosen_state.cursor.get("phasing", "")) == "soviet"
			and str(chosen_state.cursor.get("phase", "")) == Phase.AIRCRAFT_REFIT
			and str(chosen_state.fourthUkrainian.get("posture", "")) == "offensive"
			and not bool(chosen_state.fourthUkrainian.get("pendingActivation", false))
			and int(chosen_state.fourthUkrainian.get("activations", 0)) == 1
			and int(chosen_state.fourthUkrainian.get("activationTurn", 0)) == int(chosen_state.get("turn", 0)),
			"choose-opening-first 选苏军先手：待激活在苏军回合起点落地转 Offensive")
		expect.call(int(_fu_ground(chosen_state).get(hq2, 0)) == hq2_before + 3
			and int(_dump_tokens(chosen_state, Board.dump_id("soviet", hq2))) == sp2_before + 12,
			"真实入口落地 3 枚拆分单位与 3 SP 到 4 Ukr HQ 格 F%s" % hq2)
	var picked_a := Match.apply(flow, chooser, {"type": "choose-opening-first", "choice": pick_axis}, fu_game)
	expect.call(picked_a.ok, "choose-opening-first 选轴心先手可执行")
	if picked_a.ok:
		var axis_state: Dictionary = picked_a.value
		expect.call(str(axis_state.get("kind", "")) == "playing"
			and str(axis_state.cursor.get("phasing", "")) == "axis"
			and bool(axis_state.fourthUkrainian.get("pendingActivation", false))
			and str(axis_state.fourthUkrainian.get("posture", "")) == "regrouping"
			and int(axis_state.fourthUkrainian.get("activations", 0)) == 0,
			"轴心选先手：苏军回合未开始，待激活保留不落地")
		axis_state["cursor"] = {"first": "axis", "phasing": "axis", "phase": Phase.CLEANUP}
		var handoff := Match.apply(axis_state, "axis", {"type": "complete-phase"}, fu_game)
		expect.call(handoff.ok and str(axis_state.cursor.get("phase", "")) == Phase.AIRCRAFT_REFIT
			and str(axis_state.cursor.get("phasing", "")) == "soviet"
			and str(axis_state.fourthUkrainian.get("posture", "")) == "offensive"
			and not bool(axis_state.fourthUkrainian.get("pendingActivation", false))
			and int(axis_state.fourthUkrainian.get("activations", 0)) == 1
			and int(axis_state.fourthUkrainian.get("activationTurn", 0)) == int(axis_state.get("turn", 0)),
			"轴心先手清理交棒苏军：待激活落地 Offensive 且不被轴心收口复位")
	# 原子性：落地失败（无在场 HQ）不改原状态，待激活保留可重试。
	var fail_state: Dictionary = flow.duplicate(true)
	fail_state["kind"] = "playing"
	fail_state["cursor"] = {"first": "soviet", "phasing": "soviet", "phase": Phase.AIRCRAFT_REFIT}
	fail_state.fourthUkrainian["hqs"] = []
	fail_state.fourthUkrainian["pendingActivation"] = true
	fail_state.fourthUkrainian["posture"] = "regrouping"
	fail_state.fourthUkrainian["activations"] = 0
	var fail_before := _fu_ground_total(fail_state)
	var failed := Match._fourth_ukrainian_begin_turn(fail_state, fu_game)
	expect.call(not failed.ok
		and bool(fail_state.fourthUkrainian.get("pendingActivation", false))
		and str(fail_state.fourthUkrainian.get("posture", "")) == "regrouping"
		and int(fail_state.fourthUkrainian.get("activations", 0)) == 0
		and _fu_ground_total(fail_state) == fail_before,
		"自动激活落地失败不半写：待激活保留、原状态不变")
	# 真实动作：轴心地面单位 move-ground 进入乌克兰格 → 挂起待激活。
	var move_state: Dictionary = fu_state.duplicate(true)
	move_state["kind"] = "playing"
	move_state["outcome"] = ""
	move_state["cursor"] = {"first": "axis", "phasing": "axis", "phase": Phase.MOVEMENT}
	move_state["spent"] = {}
	move_state["attacked"] = {}
	move_state["pending"] = {}
	move_state.fourthUkrainian["pendingActivation"] = false
	move_state.fourthUkrainian["posture"] = "regrouping"
	var mover_id := ""
	for uid: Variant in (move_state.units as Dictionary).keys():
		var u: Dictionary = move_state.units[uid]
		if str(u.get("ref", "")) == "Rum 9 Cav Div" and Match._is_axis_ground_unit(u):
			mover_id = str(uid)
			break
	expect.call(mover_id != "", "可定位可移动的轴心地面单位 Rum 9 Cav Div")
	if mover_id != "":
		var occupied := {}
		for raw_u: Variant in (move_state.units as Dictionary).values():
			if raw_u is Dictionary:
				occupied[str((raw_u as Dictionary).get("hex", ""))] = true
		var m_src := ""
		var m_dst := ""
		for raw_hex: Variant in Regions.ukraine_hexes(fu_game.map).keys():
			var h := str(raw_hex)
			if occupied.has(h):
				continue
			var clear := true
			for raw_n: Variant in MapData.neighbors_at(fu_game.map, h):
				if occupied.has(str(raw_n)):
					clear = false
					break
			if not clear:
				continue
			for raw_n2: Variant in MapData.neighbors_at(fu_game.map, h):
				var nh := str(raw_n2)
				if not Regions.is_ukraine_hex(fu_game.map, nh) or occupied.has(nh):
					continue
				var clear2 := true
				for raw_n3: Variant in MapData.neighbors_at(fu_game.map, nh):
					if occupied.has(str(raw_n3)):
						clear2 = false
						break
				if clear2:
					m_src = nh
					m_dst = h
					break
			if m_dst != "":
				break
		expect.call(m_src != "" and m_dst != "", "可找到远离单位的相邻乌克兰格对")
		if m_src != "" and m_dst != "":
			move_state.units[mover_id]["hex"] = m_src
			move_state.units[mover_id]["location"] = {"kind": "hex", "hex": m_src}
			var moved := Match.apply(move_state, "axis",
				{"type": "move-ground", "unitId": mover_id, "target": m_dst}, fu_game)
			expect.call(moved.ok and str(move_state.units[mover_id].get("hex", "")) == m_dst
				and bool(move_state.fourthUkrainian.get("pendingActivation", false)),
				"真实 move-ground 进入乌克兰格 F%s → 4 Ukr 待激活" % m_dst)


static func _has_railhead_at(state: Dictionary, hex: String) -> bool:
	for raw_marker: Variant in (state.get("markers", []) as Array):
		if raw_marker is Dictionary \
				and str((raw_marker as Dictionary).get("ref", "")) == Match.RAILHEAD_MARKER_REF \
				and MapData.normalize_hex(str((raw_marker as Dictionary).get("hex", ""))) == hex:
			return true
	return false


## 克里米亚 §1.6（1943–44）护航航线：Constanta 盒键归一、端点/阶段/模式/ZOC/撤离前置门禁、
## 每向 2 RE 容量、单位与 SP 双向转运、撤离 RE 计入 07 胜负分档、投影状态与按钮。
static func _convoy_cases(expect: Callable) -> void:
	for scenario: String in ["07-liberation-offensive", "05-cross-of-iron"]:
		var probe := Match.open(scenario, 41)
		expect.call(probe.ok, "%s 护航盒键用例可开局" % scenario)
		if not probe.ok:
			continue
		var probe_state: Dictionary = probe.value.record.state
		var off_map: Dictionary = probe_state.get("offMap", {})
		expect.call(off_map.has("constanta") and not off_map.has("romania") and not off_map.has("constantza"),
			"%s Constanta 盒键归一到 constanta（无 romania/constantza 异体键）" % scenario)
		expect.call(int((probe_state.get("convoyLedger", {}) as Dictionary).get("turn", 0))
			== int(probe_state.get("turn", 1)), "%s 开局初始化护航台账" % scenario)
	var seven := Match.open("07-liberation-offensive", 43)
	expect.call(seven.ok, "07 护航航线用例可开局")
	if not seven.ok:
		return
	var game: Dictionary = seven.value
	_complete_setup(game)
	var state: Dictionary = game.record.state
	expect.call(str(state.get("kind", "")) == "playing", "07 护航用例完成初设进入对局")
	var sec_bn := _axis_unit_at(state, "10.04", "Ge 755 Sec Bn")
	var constr := _axis_unit_at(state, "10.04", "Ge KM Sevastopol Constr Rgt")
	var fortress := _axis_unit_at(state, "10.04", "Ge Sevastopol Fortress Bde")
	expect.call(sec_bn != "" and constr != "" and fortress != "",
		"07 F10.04 内有 755 Sec Bn / KM Constr Rgt / Fortress Bde")
	if sec_bn.is_empty() or constr.is_empty() or fortress.is_empty():
		return
	state["kind"] = "playing"
	state["cursor"] = {"phase": Phase.MOVEMENT, "phasing": "soviet", "first": "soviet"}
	var side_denied := Match.apply(state, "soviet",
		{"type": "convoy-sail", "direction": "into-crimea", "unitId": sec_bn}, game)
	expect.call(not side_denied.ok and str(side_denied.get("errorCode", "")) == "crimea:convoy-side",
		"苏军不得使用仅轴心生效的护航航线")
	state["cursor"] = {"phase": Phase.MOVEMENT, "phasing": "axis", "first": "axis"}
	state.units[sec_bn]["mode"] = "move"
	state.units[sec_bn]["moveMode"] = true
	## 苏军地面单位尚未进入 F10.04 相邻格前，不得用出向撤出地面单位（SP 不受限，见 05 段）。
	var early := Match.apply(state, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": sec_bn}, game)
	expect.call(not early.ok and str(early.get("errorCode", "")) == "crimea:convoy-evacuation",
		"无苏军邻接 F10.04 时护航出向拒运地面单位")
	expect.call((state.offMap.constanta as Array).is_empty() and state.units.has(sec_bn),
		"被拒的护航出向不改动盘面与 Constanta 盒")
	## 须 Move 面：constr 仍是 Combat 面。
	var combat_face := Match.apply(state, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": constr}, game)
	expect.call(not combat_face.ok and str(combat_face.get("errorCode", "")) == "crimea:convoy-context",
		"Combat 面单位不得走护航航线")
	## 非移动阶段拒绝。
	state["cursor"] = {"phase": Phase.COMBAT, "phasing": "axis", "first": "axis"}
	var wrong_phase := Match.apply(state, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": sec_bn}, game)
	expect.call(not wrong_phase.ok and str(wrong_phase.get("errorCode", "")) == "crimea:convoy-phase",
		"非移动阶段不得使用护航航线")
	state["cursor"] = {"phase": Phase.MOVEMENT, "phasing": "axis", "first": "axis"}
	## 苏军地面战斗单位进入 F10.04 邻格（9.04）→ 解除出向限制；同格仍有轴心战斗单位抵消 ZOC，路线照常运作。
	var soviet_mover := ""
	for raw_id: Variant in state.units:
		var mover_row: Dictionary = state.units[raw_id]
		if str(mover_row.get("side", "")) == "soviet" and Match._is_ground_combat(mover_row) \
				and str(mover_row.get("hex", "")) != "10.04":
			soviet_mover = str(raw_id)
			break
	expect.call(soviet_mover != "", "07 初设有苏军地面战斗单位可移到 F10.04 邻格")
	if soviet_mover.is_empty():
		return
	state.units[soviet_mover]["hex"] = "9.04"
	expect.call(Match._soviet_ground_adjacent(state, game, "10.04"), "苏军地面单位进入 9.04 即认定邻接 F10.04")
	expect.call(Match._port_enemy_zoc(state, game, "10.04", "axis")
		and Match._port_zoc_negated(state, game, "10.04", "axis") and Match.convoy_block_reason(state, game) == "",
		"塞瓦斯托波尔处于敌方 ZOC 但被同格友军抵消时护航航线仍运作")
	var projected := SeriesProjection.project({"phase": "movement", "actor": "axis",
		"date": state.date, "turn": state.turn}, state, game)
	var entry := {}
	for raw_entry: Dictionary in projected.modules.crossing.entries:
		if str(raw_entry.get("id", "")) == "convoy-route":
			entry = raw_entry
	expect.call(not entry.is_empty() and str(entry.get("state", "")).contains("出 0/2")
		and str(entry.get("state", "")).contains("入 0/2"), "07 投影显示护航航线每向运力 0/2")
	var evac_option := false
	var supply_option := false
	for option: Dictionary in entry.get("options", []):
		var act: Dictionary = option.get("action", {})
		if str(act.get("type", "")) == "convoy-sail" and str(act.get("direction", "")) == "out-of-crimea" \
				and str(act.get("unitId", "")) == sec_bn:
			evac_option = true
		if str(act.get("type", "")) == "convoy-sail" and str(act.get("kind", "")) == "supply" \
				and str(act.get("direction", "")) == "out-of-crimea":
			supply_option = true
	expect.call(evac_option, "07 轴心移动阶段投影给出 755 Sec Bn 撤往 Constanta 按钮")
	expect.call(supply_option, "07 投影给出 4SP 撤往 Constanta Box 按钮")
	var soviet_view := SeriesProjection.project({"phase": "movement", "actor": "soviet",
		"date": state.date, "turn": state.turn}, state, game)
	var soviet_options := -1
	for raw_entry: Dictionary in soviet_view.modules.crossing.entries:
		if str(raw_entry.get("id", "")) == "convoy-route":
			soviet_options = (raw_entry.get("options", []) as Array).size()
	expect.call(soviet_options == 0, "07 苏军视角不显示护航按钮")
	## 第一次护航出向：755 Sec Bn（0.5 RE，Move 面）→ 落入 Constanta Box。
	var sailed := Match.apply(state, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": sec_bn}, game)
	expect.call(sailed.ok, "07 755 Sec Bn 可经护航航线撤往 Constanta Box")
	if sailed.ok:
		expect.call(not state.units.has(sec_bn) and (state.offMap.constanta as Array).size() == 1,
			"护航出向后单位离盘并落入 offMap.constanta")
		var boxed: Dictionary = state.offMap.constanta[0]
		expect.call(str(boxed.get("id", "")) == sec_bn
			and str(boxed.get("location", {}).get("id", "")) == "constanta"
			and bool(boxed.get("combat", false)) and str(boxed.get("hex", "")) == "",
			"Constanta 盒内件带盒落点、保留战斗属性且无地图格")
		expect.call(is_equal_approx(float(state.convoyLedger.usage.get("out-of-crimea", 0.0)), 0.5),
			"护航出向记账 0.5 RE")
		expect.call(is_equal_approx(float(Match.convoy_status(state).usedOut), 0.5),
			"护航状态投影出向已用 0.5 RE")
		expect.call(is_equal_approx(Victory._evacuated_re(state, {}, "axis"), 0.5),
			"07 撤离 RE 计入 Constanta 盒内轴心战斗单位 0.5")
	## §1.6「耗整阶段」：本阶段刚出向入盒的件不得同阶段再入向回 F10.04，投影也不列为入向候选。
	var immediate_back := Match.apply(state, "axis",
		{"type": "convoy-sail", "direction": "into-crimea", "unitId": sec_bn}, game)
	expect.call(not immediate_back.ok and str(immediate_back.get("errorCode", "")) == "crimea:convoy-moved",
		"同阶段出向入盒的单位不得再经入向回 F10.04")
	expect.call((state.offMap.constanta as Array).size() == 1
		and str((state.offMap.constanta[0] as Dictionary).get("id", "")) == sec_bn
		and is_equal_approx(float(state.convoyLedger.usage.get("into-crimea", 0.0)), 0.0),
		"被拒的同阶段入向不改动 Constanta 盒与护航入向台账")
	var after_out := SeriesProjection.project({"phase": "movement", "actor": "axis",
		"date": state.date, "turn": state.turn}, state, game)
	var same_phase_inbound := false
	for raw_entry: Dictionary in after_out.modules.crossing.entries:
		if str(raw_entry.get("id", "")) != "convoy-route":
			continue
		for option: Dictionary in raw_entry.get("options", []):
			var act: Dictionary = option.get("action", {})
			if str(act.get("type", "")) == "convoy-sail" and str(act.get("direction", "")) == "into-crimea" \
					and str(act.get("unitId", "")) == sec_bn:
				same_phase_inbound = true
	expect.call(not same_phase_inbound, "同阶段出向后投影不再给出该件的入向按钮")
	## 容量：已用 0.5；Fortress Bde 2.0 RE 超 2 RE 上限被拒；Constr Rgt 改 Move 面后 1.0 RE 通过。
	state.units[fortress]["mode"] = "move"
	state.units[fortress]["moveMode"] = true
	var over_cap := Match.apply(state, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": fortress}, game)
	expect.call(not over_cap.ok and str(over_cap.get("errorCode", "")) == "crimea:convoy-cap",
		"出向已用 0.5 RE 时 2.0 RE 的 Fortress Bde 超出每向 2 RE 上限")
	state.units[constr]["mode"] = "move"
	state.units[constr]["moveMode"] = true
	var second := Match.apply(state, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": constr}, game)
	expect.call(second.ok and is_equal_approx(float(state.convoyLedger.usage.get("out-of-crimea", 0.0)), 1.5),
		"第二单位 Constr Rgt（1.0 RE）出向累计 1.5 RE")
	expect.call(is_equal_approx(Victory._evacuated_re(state, {}, "axis"), 1.5), "07 撤离 RE 累计 1.5")
	## 本阶段已移动过的单位不得再走护航航线；不在端点的单位被拒。
	var arty := _axis_unit_at(state, "10.04", "Ge KM Sevastopol 2 Arty Rgt")
	expect.call(arty != "", "07 F10.04 内有 KM Sevastopol 2 Arty Rgt")
	if arty != "":
		state.units[arty]["mode"] = "move"
		state.units[arty]["moveMode"] = true
		if not state.get("spent") is Dictionary:
			state["spent"] = {}
		state["spent"][arty] = true
		var moved_before := Match.apply(state, "axis",
			{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": arty}, game)
		expect.call(not moved_before.ok and str(moved_before.get("errorCode", "")) == "crimea:convoy-moved",
			"本阶段已移动过的单位不得再走护航航线")
		state["spent"].erase(arty)
		state.units[arty]["hex"] = "11.05"
		var elsewhere := Match.apply(state, "axis",
			{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": arty}, game)
		expect.call(not elsewhere.ok and str(elsewhere.get("errorCode", "")) == "crimea:convoy-terminus",
			"不在塞瓦斯托波尔港的单位不得走护航出向")
		state.units[arty]["hex"] = "10.04"
	## 下一回合：把 755 Sec Bn 从 Constanta Box 运回 F10.04（0.5 RE），到达即本阶段停移。
	state["turn"] = int(state.get("turn", 1)) + 1
	var back := Match.apply(state, "axis",
		{"type": "convoy-sail", "direction": "into-crimea", "unitId": sec_bn}, game)
	expect.call(back.ok and state.units.has(sec_bn)
		and str(state.units[sec_bn].get("hex", "")) == "10.04"
		and str(state.units[sec_bn].get("location", {}).get("hex", "")) == "10.04",
		"护航入向把盒内单位运抵 F10.04")
	expect.call((state.offMap.constanta as Array).size() == 1
		and str((state.offMap.constanta[0] as Dictionary).get("id", "")) == constr,
		"护航入向后 Constanta 盒内该单位移除、仅余 Constr Rgt")
	expect.call(bool(state.spent.get(sec_bn, false)), "护航运抵单位本阶段停移")
	expect.call(is_equal_approx(float(state.convoyLedger.usage.get("into-crimea", 0.0)), 0.5),
		"护航入向记账 0.5 RE")
	expect.call(is_equal_approx(Victory._evacuated_re(state, {}, "axis"), 1.0),
		"运回后撤离 RE 只余 Constr Rgt 1.0")
	var again := Match.apply(state, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": sec_bn}, game)
	expect.call(not again.ok and str(again.get("errorCode", "")) == "crimea:convoy-moved",
		"护航运抵单位同阶段不可再出运")
	## 换回合：每向容量归零；Fortress Bde（2.0 RE）正好占满出向。
	state["turn"] = int(state.get("turn", 1)) + 1
	var status_next := Match.convoy_status(state)
	expect.call(is_equal_approx(float(status_next.usedOut), 0.0) and is_equal_approx(float(status_next.usedIn), 0.0),
		"新回合护航每向运力归零")
	state.units[fortress]["mode"] = "move"
	state.units[fortress]["moveMode"] = true
	var full := Match.apply(state, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": fortress}, game)
	expect.call(full.ok and is_equal_approx(float(state.convoyLedger.usage.get("out-of-crimea", 0.0)), 2.0),
		"新回合 2.0 RE 的 Fortress Bde 正好占满出向容量")
	expect.call(is_equal_approx(Victory._evacuated_re(state, {}, "axis"), 3.0),
		"07 撤离 RE 累计 Constr 1.0 + Fortress 2.0 = 3.0")
	## 05：SP 经护航航线双向转运；未抵消敌方 ZOC 停运（被同格友军战斗单位抵消则仍运作）。
	var five := Match.open("05-cross-of-iron", 47)
	expect.call(five.ok, "05 护航航线用例可开局")
	if not five.ok:
		return
	var fgame: Dictionary = five.value
	_complete_setup(fgame)
	var fstate: Dictionary = fgame.record.state
	expect.call(str(fstate.get("kind", "")) == "playing", "05 护航用例完成初设进入对局")
	fstate["kind"] = "playing"
	fstate["cursor"] = {"phase": Phase.MOVEMENT, "phasing": "axis", "first": "axis"}
	expect.call(Match.convoy_supply_tokens(fstate, "out-of-crimea") == 4,
		"05 F10.04 开局 4T 补给堆可测 SP 护航")
	var fproj := SeriesProjection.project({"phase": "movement", "actor": "axis",
		"date": fstate.date, "turn": fstate.turn}, fstate, fgame)
	var fentry := {}
	for raw_entry: Dictionary in fproj.modules.crossing.entries:
		if str(raw_entry.get("id", "")) == "convoy-route":
			fentry = raw_entry
	expect.call(not fentry.is_empty() and str(fentry.get("detail", "")).contains("地面单位不可撤出"),
		"05 苏军未邻接时投影注明地面单位不可撤出")
	var f_supply_option := false
	var f_unit_option := false
	for option: Dictionary in fentry.get("options", []):
		var fact: Dictionary = option.get("action", {})
		if str(fact.get("type", "")) == "convoy-sail" and str(fact.get("kind", "")) == "supply" \
				and str(fact.get("direction", "")) == "out-of-crimea":
			f_supply_option = true
		if str(fact.get("type", "")) == "convoy-sail" and str(fact.get("direction", "")) == "out-of-crimea" \
				and str(fact.get("unitId", "")) != "":
			f_unit_option = true
	expect.call(f_supply_option and not f_unit_option, "05 未邻接时只给 SP 护航按钮，不给地面单位撤出按钮")
	var sp_out := Match.apply(fstate, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "kind": "supply", "tokens": 4}, fgame)
	expect.call(sp_out.ok and Match.convoy_supply_tokens(fstate, "out-of-crimea") == 0
		and Match.convoy_supply_tokens(fstate, "into-crimea") == 4
		and is_equal_approx(float(fstate.convoyLedger.usage.get("out-of-crimea", 0.0)), 1.0),
		"05 4SP（1 RE）经护航出向从 F10.04 转入 Constanta Box，不受苏军邻接前置限制")
	var sp_none := Match.apply(fstate, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "kind": "supply", "tokens": 4}, fgame)
	expect.call(not sp_none.ok and str(sp_none.get("errorCode", "")) == "crimea:convoy-cargo",
		"F10.04 堆无补给时拒运")
	var sp_back := Match.apply(fstate, "axis",
		{"type": "convoy-sail", "direction": "into-crimea", "kind": "supply", "tokens": 4}, fgame)
	expect.call(sp_back.ok and Match.convoy_supply_tokens(fstate, "out-of-crimea") == 4
		and Match.convoy_supply_tokens(fstate, "into-crimea") == 0
		and is_equal_approx(float(fstate.convoyLedger.usage.get("into-crimea", 0.0)), 1.0),
		"05 4SP 经护航入向从 Constanta Box 运回 F10.04")
	## 未抵消敌方 ZOC：苏军地面战斗单位邻接 F10.04 且同格无轴心地面战斗单位 → 停运。
	var f_soviet := ""
	for raw_id: Variant in fstate.units:
		var u: Dictionary = fstate.units[raw_id]
		if str(u.get("side", "")) == "soviet" and Match._is_ground_combat(u):
			f_soviet = str(raw_id)
			break
	expect.call(f_soviet != "", "05 初设有苏军地面战斗单位可移入邻格")
	if f_soviet != "":
		fstate.units[f_soviet]["hex"] = "9.04"
		for raw_id: Variant in fstate.units.keys():
			var u: Dictionary = fstate.units[raw_id]
			if str(u.get("side", "")) == "axis" and str(u.get("hex", "")) == "10.04" \
					and Match._is_ground_combat(u):
				fstate.units.erase(raw_id)
		var truck := _axis_unit_at(fstate, "10.04", "Axis Truck")
		expect.call(truck != "", "05 F10.04 留非战斗车辆作护航候选")
		if truck != "":
			fstate.units[truck]["mode"] = "move"
			fstate.units[truck]["moveMode"] = true
			expect.call(Match.convoy_block_reason(fstate, fgame) == "塞瓦斯托波尔处于未抵消敌方 ZOC",
				"F10.04 邻接苏军且无同格轴心战斗单位时判定未抵消敌方 ZOC 停运")
			var zoc_denied := Match.apply(fstate, "axis",
				{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": truck}, fgame)
			expect.call(not zoc_denied.ok and str(zoc_denied.get("errorCode", "")) == "crimea:convoy-zoc",
				"未抵消敌方 ZOC 下护航航线停运")
			var zoc_proj := SeriesProjection.project({"phase": "movement", "actor": "axis",
				"date": fstate.date, "turn": fstate.turn}, fstate, fgame)
			var zoc_entry := {}
			for raw_entry: Dictionary in zoc_proj.modules.crossing.entries:
				if str(raw_entry.get("id", "")) == "convoy-route":
					zoc_entry = raw_entry
			expect.call(str(zoc_entry.get("detail", "")).contains("停运")
				and (zoc_entry.get("options", []) as Array).is_empty(),
				"未抵消敌方 ZOC 下投影标注停运且不出护航按钮")


## §§1.6 / 1.9h：鱼雷机护航封锁运行层（标志、Sea Cap 减半、清理阶段移除）与 TP 载货护航/渡轮。
static func _interdiction_cases(expect: Callable) -> void:
	## --- A. 07 seed 44：苏军双鱼雷机封锁 F4.01 成功 → 护航受限
	var opened := Match.open("07-liberation-offensive", 44)
	expect.call(opened.ok, "07 封锁用例可开局（seed 44）")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	_complete_setup(game)
	var state: Dictionary = game.record.state
	state["kind"] = "playing"
	state["cursor"] = {"phase": Phase.MOVEMENT, "phasing": "soviet", "first": "soviet"}
	expect.call(is_equal_approx(float(state.seaCap.axis), 1.0) and is_equal_approx(float(state.seaCap.soviet), 3.0),
		"07 开局 Sea Cap：轴心 1 / 苏军 3")
	var options: Dictionary = Match.standard_options(state, "soviet", game)
	var lock_rows: Array = []
	for row: Variant in (options.get("airMissions", []) if options.get("airMissions", []) is Array else []):
		if row is Dictionary and str((row as Dictionary).get("kind", "")) == "interdiction":
			lock_rows.append(row)
	var lock_shape_ok: bool = lock_rows.size() == 3
	for row: Variant in lock_rows:
		var row_info: Dictionary = row
		if str(row_info.get("target", "")) != "4.01" or not str(row_info.get("label", "")).contains("封锁"):
			lock_shape_ok = false
	expect.call(lock_shape_ok, "07 苏军封锁候选 3 项（两单机 + 双机）且只指向 F4.01")
	var axis_options: Dictionary = Match.standard_options(state, "axis", game)
	var axis_has_lock := false
	for row: Variant in (axis_options.get("airMissions", []) if axis_options.get("airMissions", []) is Array else []):
		if row is Dictionary and str((row as Dictionary).get("kind", "")) == "interdiction":
			axis_has_lock = true
	expect.call(not axis_has_lock, "07 轴军初设无鱼雷轰炸机，不出现封锁候选")
	expect.call(Match._simulcast_forbidden({"type": "air-mission", "kind": "interdiction"}),
		"Simulcast 回合禁止封锁任务（OCS 2.4 不得进行任何战斗或轰炸）")
	var locked: Dictionary = _lock_crimea_convoy(state, game)
	expect.call(locked.ok, "07 苏军双鱼雷机可对 F4.01 宣布封锁（seed 44 防空未命中）")
	if not locked.ok:
		return
	var outcome: Dictionary = state.get("airMissions", {}).get("soviet", {}).get("outcome", {})
	expect.call(str(state.airMissions.soviet.get("kind", "")) == "interdiction"
		and bool(outcome.get("success", false)) and is_equal_approx(float(outcome.get("strength", 0.0)), 17.0)
		and int(outcome.get("column", -1)) == 4 and str(outcome.get("code", "")) == "1 S (4)",
		"07 封锁按设施表结算：强度 17 命中 41–80 列，掷 6 得含星号结果")
	var lock_markers: Array = _interdiction_markers(state)
	expect.call(lock_markers.size() == 1 and str(lock_markers[0].get("hex", "")) == "4.01"
		and str(lock_markers[0].get("side", "")) == "soviet" and str(lock_markers[0].get("cause", "")) == "airMission",
		"封锁成功在 F4.01 放置苏军封锁标记")
	expect.call(Match.Convoy.interdiction_active(state.get("markers", []), "soviet"), "封锁标记被识别为苏军护航封锁生效")
	expect.call(is_equal_approx(float(state.seaCap.axis), 1.0) and is_equal_approx(float(state.seaCap.soviet), 3.0),
		"苏军封锁 F4.01 不改变双方 Sea Cap")
	expect.call(bool(state.aircraft["07-liberation-offensive:air:1"].get("active", true)) == false
		and bool(state.aircraft["07-liberation-offensive:air:2"].get("active", true)) == false,
		"执行封锁后两架鱼雷机转为非激活")
	var projected: Dictionary = SeriesProjection.project({"phase": "movement", "actor": "axis",
		"date": state.date, "turn": state.turn}, state, game)
	var route: Dictionary = {}
	for raw_entry: Dictionary in projected.modules.crossing.entries:
		if str(raw_entry.get("id", "")) == "convoy-route":
			route = raw_entry
	expect.call(not route.is_empty() and str(route.get("state", "")).contains("苏军封锁 F4.01")
		and str(route.get("detail", "")).contains("封锁"), "投影在护航航线标注苏军封锁 F4.01")
	state["cursor"] = {"phase": Phase.MOVEMENT, "phasing": "axis", "first": "axis"}
	var sec_bn := _axis_unit_at(state, "10.04", "Ge 755 Sec Bn")
	expect.call(sec_bn != "", "07 F10.04 有 755 Sec Bn 可测封锁下出向")
	if sec_bn == "":
		return
	for raw_id: Variant in state.units:
		var unit_row: Dictionary = state.units[raw_id]
		if str(unit_row.get("side", "")) == "soviet" and Match._is_ground_combat(unit_row) \
				and str(unit_row.get("hex", "")) != "10.04":
			state.units[raw_id]["hex"] = "9.04"
			break
	state.units[sec_bn]["mode"] = "move"
	state.units[sec_bn]["moveMode"] = true
	var combat_sail: Dictionary = Match.apply(state, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": sec_bn}, game)
	expect.call(combat_sail.ok and bool(combat_sail.value.get("interdicted", false))
		and int(combat_sail.value.get("stepsLost", -1)) == 0
		and (combat_sail.value.get("dice", []) as Array) == [4],
		"封锁下护航出向战斗单位掷 1D6（seed 44 掷 4）安全到达")
	expect.call(not state.units.has(sec_bn) and (state.offMap.constanta as Array).size() == 1,
		"封锁下安全到达的单位照常落入 Constanta Box")
	## --- B. 07 seed 44：封锁下 SP 护航损失一半（向上取整至 T）
	var supply_open := Match.open("07-liberation-offensive", 44)
	expect.call(supply_open.ok, "07 封锁 SP 用例可开局")
	if not supply_open.ok:
		return
	var supply_game: Dictionary = supply_open.value
	_complete_setup(supply_game)
	var supply_state: Dictionary = supply_game.record.state
	supply_state["kind"] = "playing"
	supply_state["cursor"] = {"phase": Phase.MOVEMENT, "phasing": "soviet", "first": "soviet"}
	expect.call(_lock_crimea_convoy(supply_state, supply_game).ok, "07 第二局封锁仍成功（seed 44 固定流）")
	supply_state["cursor"] = {"phase": Phase.MOVEMENT, "phasing": "axis", "first": "axis"}
	expect.call(Match.convoy_supply_tokens(supply_state, "out-of-crimea") == 32
		and Match.convoy_supply_tokens(supply_state, "into-crimea") == 0,
		"07 F10.04 开局 32T 补给堆、Constanta Box 空")
	var supply_sail: Dictionary = Match.apply(supply_state, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "kind": "supply", "tokens": 4}, supply_game)
	expect.call(supply_sail.ok and bool(supply_sail.value.get("interdicted", false))
		and int(supply_sail.value.get("tokensLost", -1)) == 2,
		"封锁下护航运 4T 损失一半（2T，向上取整）")
	expect.call(Match.convoy_supply_tokens(supply_state, "out-of-crimea") == 28
		and Match.convoy_supply_tokens(supply_state, "into-crimea") == 2,
		"封锁下 SP 出向：F10.04 32T→28T，Constanta Box 只收到 2T")
	## --- C. 07 seed 44：封锁下 TP 按运输点数计 RE 载货出向
	var tp_open := Match.open("07-liberation-offensive", 44)
	expect.call(tp_open.ok, "07 封锁 TP 用例可开局")
	if not tp_open.ok:
		return
	var tp_game: Dictionary = tp_open.value
	_complete_setup(tp_game)
	var tp_state: Dictionary = tp_game.record.state
	tp_state["kind"] = "playing"
	tp_state["cursor"] = {"phase": Phase.MOVEMENT, "phasing": "soviet", "first": "soviet"}
	expect.call(_lock_crimea_convoy(tp_state, tp_game).ok, "07 第三局封锁仍成功（seed 44 固定流）")
	tp_state["cursor"] = {"phase": Phase.MOVEMENT, "phasing": "axis", "first": "axis"}
	var tp_id := ""
	for raw_id: Variant in tp_state.units:
		var tp_row: Dictionary = tp_state.units[raw_id]
		if str(tp_row.get("side", "")) == "axis" and str(tp_row.get("hex", "")) == "10.04" \
				and str(tp_row.get("kind", "")) == "transport" and int(tp_row.get("transportPoints", 0)) == 2:
			tp_id = str(raw_id)
			break
	expect.call(tp_id != "", "07 F10.04 有 2 点运输点（正面 Truck）可测载货护航")
	if tp_id == "":
		return
	expect.call(str(tp_state.units[tp_id].get("mode", "")) == "combat", "TP 初设不经模式切换（无战斗面）")
	## §1.6：TP 属地面单位，苏军尚未邻接 F10.04 时不得出向撤离。
	tp_state.units[tp_id]["cargo"] = 3
	var tp_early: Dictionary = Match.apply(tp_state, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": tp_id}, tp_game)
	expect.call(not tp_early.ok and str(tp_early.get("errorCode", "")) == "crimea:convoy-evacuation"
		and tp_state.units.has(tp_id) and int(tp_state.units[tp_id].get("cargo", 0)) == 3,
		"无苏军邻接 F10.04 时 TP 同样不得经护航出向撤离，载货不变")
	var tp_mover := ""
	for raw_id: Variant in tp_state.units:
		var mover_row: Dictionary = tp_state.units[raw_id]
		if str(mover_row.get("side", "")) == "soviet" and Match._is_ground_combat(mover_row) \
				and str(mover_row.get("hex", "")) != "10.04":
			tp_mover = str(raw_id)
			break
	expect.call(tp_mover != "", "07 初设有苏军地面战斗单位可移到 F10.04 邻格解除 TP 撤离限制")
	if tp_mover == "":
		return
	tp_state.units[tp_mover]["hex"] = "9.04"
	var tp_sail: Dictionary = Match.apply(tp_state, "axis",
		{"type": "convoy-sail", "direction": "out-of-crimea", "unitId": tp_id}, tp_game)
	expect.call(tp_sail.ok and bool(tp_sail.value.get("interdicted", false))
		and is_equal_approx(float(tp_sail.value.get("re", 0.0)), 2.0)
		and int(tp_sail.value.get("tokensLost", -1)) == 2 and int(tp_sail.value.get("stepsLost", -1)) == 0
		and (tp_sail.value.get("dice", []) as Array).is_empty(),
		"封锁下 2 点 TP 按 2 RE 出向、载货 3T 损失 2T，且不掷步损骰")
	var boxed := {}
	for raw: Variant in tp_state.offMap.constanta:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == tp_id:
			boxed = raw
	expect.call(not boxed.is_empty() and int(boxed.get("cargo", -1)) == 1, "TP 入 Constanta Box 后保留剩余 1T 载货")
	expect.call(is_equal_approx(float(tp_state.convoyLedger.usage.get("out-of-crimea", 0.0)), 2.0),
		"TP 护航出向按 2 RE 记账并占满该向运力")
	## 下一回合：TP 无 Move 面（入盒保持 combat），仍须与 Move 面单位同等列入入向候选并给出投影按钮。
	tp_state["turn"] = int(tp_state.get("turn", 1)) + 1
	var tp_in_ids: Array = []
	for cand: Dictionary in Match.convoy_candidates(tp_state, tp_game, "into-crimea"):
		tp_in_ids.append(str(cand.get("id", "")))
	expect.call(tp_in_ids.has(tp_id), "TP 入 Constanta Box 后下一回合列入护航入向候选")
	var tp_proj: Dictionary = SeriesProjection.project({"phase": "movement", "actor": "axis",
		"date": tp_state.date, "turn": tp_state.turn}, tp_state, tp_game)
	var tp_inbound_option := false
	for raw_entry_tp: Dictionary in tp_proj.modules.crossing.entries:
		if str(raw_entry_tp.get("id", "")) != "convoy-route":
			continue
		for option: Dictionary in raw_entry_tp.get("options", []):
			var act: Dictionary = option.get("action", {})
			if str(act.get("type", "")) == "convoy-sail" and str(act.get("direction", "")) == "into-crimea" \
					and str(act.get("unitId", "")) == tp_id:
				tp_inbound_option = true
	expect.call(tp_inbound_option, "护航航线投影为盒内 TP 给出运回 F10.04 按钮")
	var tp_back: Dictionary = Match.apply(tp_state, "axis",
		{"type": "convoy-sail", "direction": "into-crimea", "unitId": tp_id}, tp_game)
	expect.call(tp_back.ok and tp_state.units.has(tp_id)
		and str(tp_state.units[tp_id].get("hex", "")) == "10.04",
		"盒内 TP 可经护航入向运回 F10.04")
	## --- D. 07 seed 44：轴军鱼雷机（crm_0350）封锁 F47.01 → 苏军 Sea Cap 减半
	var axis_open := Match.open("07-liberation-offensive", 44)
	expect.call(axis_open.ok, "07 轴军封锁用例可开局")
	if not axis_open.ok:
		return
	var axis_game: Dictionary = axis_open.value
	_complete_setup(axis_game)
	var axis_state: Dictionary = axis_game.record.state
	axis_state["kind"] = "playing"
	axis_state["cursor"] = {"phase": Phase.MOVEMENT, "phasing": "axis", "first": "axis"}
	axis_state.aircraft["test:torp"] = {"id": "test:torp", "definitionId": "crm_0350", "ref": "Ge He.111H Torp",
		"side": "axis", "hex": "10.04", "active": true, "steps": 1, "reduced": false}
	var axis_opts: Dictionary = Match.standard_options(axis_state, "axis", axis_game)
	var axis_lock_row: Dictionary = {}
	for row: Variant in (axis_opts.get("airMissions", []) if axis_opts.get("airMissions", []) is Array else []):
		if row is Dictionary and str((row as Dictionary).get("kind", "")) == "interdiction":
			axis_lock_row = row
	expect.call(str(axis_lock_row.get("target", "")) == "47.01"
		and (axis_lock_row.get("aircraftIds", []) as Array) == ["test:torp"]
		and str(axis_lock_row.get("label", "")).contains("封锁"),
		"07 轴军鱼雷机（crm_0350）出现对 F47.01 的封锁候选")
	var axis_locked: Dictionary = Match.apply(axis_state, "axis",
		{"type": "air-mission", "kind": "interdiction", "aircraftIds": ["test:torp"], "target": "47.01"}, axis_game)
	expect.call(axis_locked.ok, "07 轴军鱼雷机可对 F47.01 宣布封锁（seed 44 防空未命中）")
	if not axis_locked.ok:
		return
	var axis_outcome: Dictionary = axis_state.get("airMissions", {}).get("axis", {}).get("outcome", {})
	expect.call(bool(axis_outcome.get("success", false)) and is_equal_approx(float(axis_outcome.get("strength", 0.0)), 7.0)
		and int(axis_outcome.get("column", -1)) == 3, "轴军封锁按设施表结算（强度 7 命中 5–10 列）")
	var axis_markers: Array = _interdiction_markers(axis_state)
	expect.call(axis_markers.size() == 1 and str(axis_markers[0].get("hex", "")) == "47.01"
		and str(axis_markers[0].get("side", "")) == "axis", "轴军封锁成功在 F47.01 放置轴军封锁标记")
	expect.call(is_equal_approx(float(axis_state.seaCap.soviet), 1.5) and is_equal_approx(float(axis_state.seaCap.axis), 1.0),
		"F47.01 轴军封锁标记使苏军 Sea Cap 减半（3→1.5），轴军仍为 1")
	var axis_projected: Dictionary = SeriesProjection.project({"phase": "movement", "actor": "axis",
		"date": axis_state.date, "turn": axis_state.turn}, axis_state, axis_game)
	var sea_detail := ""
	for raw_entry: Dictionary in axis_projected.modules.crossing.entries:
		if str(raw_entry.get("id", "")) == "sea-cap":
			sea_detail = str(raw_entry.get("detail", ""))
	expect.call(sea_detail.contains("F47.01") and sea_detail.contains("减半"),
		"投影海上运力上限注明轴军封锁 F47.01 使苏军 Sea Cap 减半")
	axis_state["cursor"] = {"phase": Phase.CLEANUP, "phasing": "axis", "first": "axis"}
	var own_cleanup: Dictionary = Match.apply(axis_state, "axis", {"type": "complete-phase"}, axis_game)
	expect.call(own_cleanup.ok and _interdiction_markers(axis_state).size() == 1
		and is_equal_approx(float(axis_state.seaCap.soviet), 1.5),
		"轴军清理阶段不移除本方封锁标记，苏军 Sea Cap 仍减半")
	## --- E. 07 seed 44：苏军清理阶段移除轴军封锁标记并恢复苏军 Sea Cap
	var clear_open := Match.open("07-liberation-offensive", 44)
	expect.call(clear_open.ok, "07 清理阶段用例可开局")
	if not clear_open.ok:
		return
	var clear_game: Dictionary = clear_open.value
	_complete_setup(clear_game)
	var clear_state: Dictionary = clear_game.record.state
	clear_state["kind"] = "playing"
	clear_state["cursor"] = {"phase": Phase.MOVEMENT, "phasing": "axis", "first": "axis"}
	clear_state.aircraft["test:torp"] = {"id": "test:torp", "definitionId": "crm_0350", "ref": "Ge He.111H Torp",
		"side": "axis", "hex": "10.04", "active": true, "steps": 1, "reduced": false}
	expect.call(Match.apply(clear_state, "axis",
		{"type": "air-mission", "kind": "interdiction", "aircraftIds": ["test:torp"], "target": "47.01"}, clear_game).ok
		and _interdiction_markers(clear_state).size() == 1, "07 第四局轴军封锁成功待清理")
	clear_state["cursor"] = {"phase": Phase.CLEANUP, "phasing": "soviet", "first": "soviet"}
	var soviet_cleanup: Dictionary = Match.apply(clear_state, "soviet", {"type": "complete-phase"}, clear_game)
	expect.call(soviet_cleanup.ok and _interdiction_markers(clear_state).is_empty()
		and is_equal_approx(float(clear_state.seaCap.soviet), 3.0),
		"苏军清理阶段移除轴军封锁标记并恢复苏军 Sea Cap 3")
	## --- F. 07：刻赤渡轮 TP 载货渡运（接收港容量、名额、接收港记账）
	var ferry_open := Match.open("07-liberation-offensive", 44)
	expect.call(ferry_open.ok, "07 渡轮 TP 用例可开局")
	if not ferry_open.ok:
		return
	var ferry_game: Dictionary = ferry_open.value
	_complete_setup(ferry_game)
	var ferry_state: Dictionary = ferry_game.record.state
	ferry_state["kind"] = "playing"
	ferry_state["cursor"] = {"phase": Phase.MOVEMENT, "phasing": "axis", "first": "axis"}
	for raw_id: Variant in (ferry_state.units as Dictionary).keys():
		var row: Dictionary = ferry_state.units[raw_id]
		if str(row.get("side", "")) == "soviet" and bool(row.get("combat", false)):
			ferry_state.units.erase(raw_id)
	var tp_west := _axis_unit_at(ferry_state, "45.10", "Axis Truck")
	expect.call(tp_west != "", "07 F45.10 有运输点可测刻赤渡轮载货")
	if tp_west == "":
		return
	expect.call(Match._ferry_blocked(ferry_state, ferry_game, "axis", "45.10") == false
		and Match._ferry_blocked(ferry_state, ferry_game, "axis", "48.08") == false
		and Match._ferry_route_in_enemy_zoc(ferry_state, ferry_game, "axis", "45.10", "48.08") == false,
		"移走苏军战斗单位后刻赤渡轮端点与航线无阻")
	ferry_state.units[tp_west]["cargo"] = 5
	var over_cap: Dictionary = Match.apply(ferry_state, "axis",
		{"type": "ferry-move", "unitId": tp_west, "to": "48.08"}, ferry_game)
	expect.call(not over_cap.ok and str(over_cap.get("errorCode", "")) == "crimea:kerch-port-cap",
		"TP 载货 5T 超过接收港 48.08 容量 4T 被拒")
	ferry_state.units[tp_west]["cargo"] = 3
	var ferried: Dictionary = Match.apply(ferry_state, "axis",
		{"type": "ferry-move", "unitId": tp_west, "to": "48.08"}, ferry_game)
	expect.call(ferried.ok and str(ferry_state.units[tp_west].get("hex", "")) == "48.08"
		and int(ferry_state.units[tp_west].get("cargo", -1)) == 3
		and int(((ferry_state.get("kerchLedger", {}) as Dictionary).get("supplyReceivedT", {}) as Dictionary).get("48.08", 0)) == 3,
		"TP 载货 3T 经刻赤渡轮从 45.10 渡到 48.08 并记入接收港 3T")
	var cav := _axis_unit_at(ferry_state, "45.10", "Rum 6 Cav Div")
	expect.call(cav != "", "07 F45.10 有 Rum 6 Cav Div 可测同渡轮第二名额")
	if cav != "":
		ferry_state.units[cav]["mode"] = "move"
		ferry_state.units[cav]["moveMode"] = true
		var cav_ferried: Dictionary = Match.apply(ferry_state, "axis",
			{"type": "ferry-move", "unitId": cav, "to": "48.08"}, ferry_game)
		expect.call(cav_ferried.ok and str(ferry_state.units[cav].get("hex", "")) == "48.08",
			"同渡轮第 2 个名额可渡普通单位")


static func _lock_crimea_convoy(state: Dictionary, game: Dictionary) -> Dictionary:
	return Match.apply(state, "soviet",
		{"type": "air-mission", "kind": "interdiction",
			"aircraftIds": ["07-liberation-offensive:air:1", "07-liberation-offensive:air:2"],
			"target": "4.01"}, game)


static func _interdiction_markers(state: Dictionary) -> Array:
	var out: Array = []
	for raw: Variant in (state.get("markers", []) as Array):
		if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "interdiction":
			out.append(raw)
	return out


static func _axis_unit_at(state: Dictionary, hex: String, ref_name: String) -> String:
	for raw_id: Variant in (state.get("units", {}) as Dictionary):
		var raw: Variant = state.units[raw_id]
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) == "axis" and str(unit.get("ref", "")) == ref_name \
				and MapData.normalize_hex(str(unit.get("hex", ""))) == hex:
			return str(raw_id)
	return ""
