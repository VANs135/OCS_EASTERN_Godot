extends RefCounted

const Match := preload("res://works/smolensk/runtime/match.gd")
const Session := preload("res://scripts/session/match_session.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Face := preload("res://works/smolensk/view/counter_face.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var rng := Rng.create_rng_state(2)
	var normal := Rng.roll_2d6(rng)
	var tracked := rng.duplicate(true)
	tracked["_dice"] = []
	var pair := Rng.roll_2d6(tracked)
	var choice := Rng.pick_index(pair.value.rng, 6)
	var single := Rng.roll_die(choice.value.rng)
	expect.call(tracked._dice.is_empty() and not normal.value.rng.has("_dice"), "投骰跟踪不改输入和未启用跟踪的游戏")
	expect.call(pair.value.value == normal.value.value and single.value.rng._dice == [[6, 5], [single.value.value]],
		"两骰和单骰分组显示，随机抽签不作为投骰")
	expect.call(Rng.verify_rng_state(single.value.rng), "反馈不额外消耗随机数")
	_air(expect)
	_artillery(expect)


static func _air(expect: Callable) -> void:
	var game: RefCounted = Match.start(2, "00-vitebsk").value
	game.advance()
	game.state.weather.air = "normal"
	game.state.weather.flight = "normal"
	game.state.units["land-39"].hex = "19.29"
	var session := Session.from_match(game)
	var before: Dictionary = session.state()
	var command := {"kind": "command", "id": "test-flak",
		"action": {"type": "air-mission", "kind": "hip-shoot", "target": "19.28", "planeIds": ["plane-47"]}}
	var response: Dictionary = session.dispatch(command)
	expect.call(response.ok, "低空扫射回执")
	if not response.ok:
		return
	var feedback: Dictionary = response.value.get("rolls", {})
	expect.call(feedback.get("faces") == [[6, 5], [2], [3, 6]], "防空、损失、扫射按实际先后显示")
	expect.call(feedback.get("outcome") == "DG" and response.value.report.dg and game.units_at("19.28").any(Face.is_dg),
		"战果和堆叠 DG 一致")
	expect.call(game.state.history.back().contains("3 + 6 = 9") and game.state.history.back().contains("DG"),
		"投骰结果可在日志回看")
	expect.call(not game.state.rng.has("_dice") and game.state.rng.drawCount == 5, "投骰缓存不写入对局随机数状态")
	var history_size: int = game.state.history.size()
	var repeated: Dictionary = session.dispatch(command)
	expect.call(repeated.ok and not repeated.value.has("rolls") and game.state.history.size() == history_size,
		"重复命令不重掷，不重复弹出结果")
	expect.call(session.undo() and session.state() == before, "撤回恢复骰流、历史和堆叠状态")
	var replay: Dictionary = session.dispatch(command)
	expect.call(replay.ok and replay.value.rolls == feedback, "撤回后重做仍然得到相同骰面和结果")


static func _artillery(expect: Callable) -> void:
	for seed: int in [2, 5]:
		var game: RefCounted = Match.start(seed, "00-vitebsk").value
		game.advance()
		game.state.phase = Phase.COMBAT
		game.state.units["land-41"].hex = "19.29"
		var source := "axis:hex:19.29"
		game.state.dumps[source] = {"hex": "19.29", "location": "hex", "tokens": 50, "side": "axis"}
		var session := Session.from_match(game)
		var response: Dictionary = session.dispatch({"kind": "command", "action": {"type": "artillery-barrage",
			"units": ["land-41"], "source": source, "target": "19.28"}})
		expect.call(response.ok and response.value.has("rolls"), "炮击回执保留骰面")
		if not response.ok:
			continue
		if seed == 2:
			expect.call(response.value.rolls.faces == [[6, 5], [2]] and response.value.rolls.outcome.contains("DG"),
				"炮击半步判定与主骰分开显示")
		else:
			expect.call(response.value.rolls.faces == [[1, 2]] and response.value.rolls.outcome == "无效果",
				"炮击没有战果时仍显示骰面")
