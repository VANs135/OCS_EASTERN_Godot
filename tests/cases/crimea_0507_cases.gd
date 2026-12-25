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
	_initiative_policy_cases(expect)
	_initiative_open_cases(expect)
	_victory_07_cases(expect)
	_victory_05_cases(expect)
	_open_cases(expect)
	_chain_cases(expect)
	_naval_l3_cases(expect)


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
