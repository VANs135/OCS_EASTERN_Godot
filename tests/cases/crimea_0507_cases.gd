extends RefCounted

## 克里米亚 07「解放攻势」与 05「铁十字」：runtime 参数、§2.3 先手窗口、剧本数据分档胜负。

const Match := preload("res://works/crimea/runtime/match.gd")
const Victory := preload("res://works/crimea/rules/victory.gd")
const InitiativeWindow := preload("res://scripts/rules/series/initiative_window.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Rng := preload("res://scripts/core/rng.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_runtime_cases(expect)
	_initiative_policy_cases(expect)
	_initiative_open_cases(expect)
	_victory_07_cases(expect)
	_victory_05_cases(expect)
	_open_cases(expect)
	_chain_cases(expect)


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
