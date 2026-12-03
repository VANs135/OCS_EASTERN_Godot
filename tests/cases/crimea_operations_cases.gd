extends RefCounted

const Crossings := preload("res://works/crimea/rules/crossings.gd")
const Convoy := preload("res://works/crimea/rules/convoy.gd")
const Naval := preload("res://works/crimea/rules/naval.gd")
const Command := preload("res://works/crimea/rules/command.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Rules := preload("res://works/crimea/rules/ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compiled := Rules.compile()
	expect.call(compiled.ok, "克里米亚新专规可编译")
	if not compiled.ok:
		return
	_air_operations(compiled.value, expect)
	var calendar: Dictionary = compiled.value.provides["crimea.operationsCalendar"].value
	var next := {}
	for turn: int in range(1, 12):
		var bridge := Crossings.sivash_bridge({"turn": turn, "date": calendar.sivashBridgeFrom, "edgeKey": "a:b",
			"pontoonStation": "pontoon:a:0", "sovietPontoonCombatFace": true, "validSivashEdge": true,
			"bothBanksSoviet": turn != 5}, next, calendar.sivashBridgeFrom)
		expect.call(bridge.ok and bridge.value.open == (turn == 11), "锡瓦什第十次合格回合可用，插入一回合停工 %d" % turn)
		if not bridge.ok:
			return
		next = bridge.value
	var cross := {"side": "soviet", "era": "1943-44", "turn": 4, "unitId": "sample", "mobility": "leg",
		"mode": "move", "validSivashEdge": true, "eligibleUnitType": true, "destinationInTrace": true,
		"operation": "move", "re": 6.0}
	var move := Crossings.sivash_cross(cross, {})
	expect.call(move.ok and move.value.movementCost == "all", "锡瓦什 6 RE 跨越耗尽移动力")
	if move.ok:
		expect.call(not Crossings.sivash_cross(cross.merged({"operation": "attack", "re": 0.5}, true), move.value.ledger).ok,
			"移动与进攻合用锡瓦什配额")
	var losses := Convoy.losses(3, [1, 2, 3, 6], true)
	expect.call(losses.ok and losses.value == {"tokensLost": 2, "stepsLost": 2},
		"护航受截击时 SP 向上取整，每地面步单独掷骰")
	expect.call(Convoy.interdiction_target("soviet", true, "F4.01", true) == "convoy"
		and Convoy.interdiction_target("axis", true, "F47.01", true) == "soviet-sea-cap", "鱼雷机阵营与目标格限制")
	expect.call(not Naval.landing({"onlyNavalInfantry": false, "unitsAndSufficientTransportsInBox": true,
		"completedInBox": 4}).value.ready, "含非海军步兵的登陆准备需五回合")
	expect.call(Naval.landing({"onlyNavalInfantry": true, "unitsAndSufficientTransportsInBox": true,
		"completedInBox": 3}).value.ready, "海军步兵三回合可登陆")
	expect.call(Naval.move_refusal({"navalUnit": true, "inAzov": true, "shipType": "CL"}).code == "crimea:azov-ship",
		"轻巡洋舰不能驶入亚速海")
	var hq := Command.axis_army_hq_rebuild({"side": "axis", "phase": "reinforcement",
		"dueThisPhase": true, "candidateHexes": [{"hex": "X", "friendly": true, "detrainable": true, "enemyZoc": true}]})
	expect.call(hq.ok and hq.value.permanentlyWithdraw and hq.value.axisArmyArDrm == -1, "轴心集团军 HQ 无合法重建格时扣 AR")


static func _air_operations(compiled: Dictionary, expect: Callable) -> void:
	var action := {"side": "soviet", "era": "1943-44", "phase": "movement",
		"airWeather": "normal", "commandDistance": 15, "regroupingAircraft": true}
	for kind: String in ["trainbusting", "interdiction", "facility-barrage"]:
		var result := Compiled.veto(compiled, "airMission", action.merged({"kind": kind}))
		expect.call(result.ok and result.value == null, "克里米亚守势可用对设施轰炸表 " + kind)
	for kind: String in ["fighter-sweep", "barrage"]:
		var result := Compiled.veto(compiled, "airMission", action.merged({"kind": kind}))
		expect.call(result.ok and result.value is Dictionary and result.value.code == "crimea:air-regrouping",
			"克里米亚守势继续限制普通任务 " + kind)
	var beyond := Compiled.veto(compiled, "airMission", action.merged(
		{"kind": "interdiction", "commandDistance": 16}, true))
	expect.call(beyond.ok and beyond.value is Dictionary and beyond.value.code == "crimea:air-command",
		"克里米亚运输破坏仍受 15 格指挥距离限制")
