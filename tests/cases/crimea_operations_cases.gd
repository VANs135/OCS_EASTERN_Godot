extends RefCounted

const Crossings := preload("res://works/crimea/rules/crossings.gd")
const Convoy := preload("res://works/crimea/rules/convoy.gd")
const Naval := preload("res://works/crimea/rules/naval.gd")
const Command := preload("res://works/crimea/rules/command.gd")
const SeaCap := preload("res://works/crimea/rules/sea_cap.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Rules := preload("res://works/crimea/rules/ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compiled := Rules.compile()
	expect.call(compiled.ok, "克里米亚新专规可编译")
	if not compiled.ok:
		return
	_air_operations(compiled.value, expect)
	_interdiction_operations(expect)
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
	var sail := {"turn": 2, "side": "axis", "phase": "movement", "era": "1943-44",
		"operation": "transport", "fromTerminusAtPhaseStart": true, "sevastopolControl": "axis",
		"kind": "supply", "tokens": 4, "direction": "into-crimea"}
	var sailed := Convoy.sail(sail, {})
	expect.call(sailed.ok and sailed.value.stopMovement, "护航运输可运 1 RE 补给进入克里米亚")
	if sailed.ok:
		var over_cap := Convoy.sail(sail.merged({"tokens": 8, "direction": "into-crimea"}, true),
			sailed.value.ledger)
		expect.call(sailed.value.ledger.usage["into-crimea"] == 1.0 and not over_cap.ok
			and str(over_cap.errorCode) == "crimea:convoy-cap", "护航运输每向合计不超过 2 RE")
	var blocked_zoc := Convoy.sail(sail.merged({"sevastopolEnemyZoc": true}), {})
	expect.call(not blocked_zoc.ok and str(blocked_zoc.errorCode) == "crimea:convoy-zoc",
		"塞瓦斯托波尔处于未抵消敌 ZOC 时护航路线停运")
	expect.call(Convoy.sail(sail.merged({"sevastopolEnemyZoc": true, "sevastopolZocNegated": true}), {}).ok,
		"塞瓦斯托波尔敌 ZOC 被抵消时护航路线照常运作")
	expect.call(Convoy.sail(sail.merged({"kind": "transportPoint", "re": 1.0, "tokens": 0,
		"direction": "out-of-crimea", "mode": "", "sovietAdjacentSevastopol": true}, true), {}).ok,
		"运输点可按 RE 经护航路线渡运，不要求移动模式")
	expect.call(not Convoy.sail(sail.merged({"kind": "transportPoint", "re": 1.0, "tokens": 0,
		"direction": "out-of-crimea", "mode": ""}, true), {}).ok,
		"苏军邻接港口前运输点同样不得经护航航线出向撤离")
	expect.call(not Naval.landing({"onlyNavalInfantry": false, "unitsAndSufficientTransportsInBox": true,
		"completedInBox": 4}).value.ready, "含非海军步兵的登陆准备需五回合")
	expect.call(Naval.landing({"onlyNavalInfantry": true, "unitsAndSufficientTransportsInBox": true,
		"completedInBox": 3}).value.ready, "海军步兵三回合可登陆")
	expect.call(Naval.move_refusal({"navalUnit": true, "inAzov": true, "shipType": "CL"}).code == "crimea:azov-ship",
		"轻巡洋舰不能驶入亚速海")
	var hq := Command.axis_army_hq_rebuild({"side": "axis", "phase": "reinforcement",
		"dueThisPhase": true, "candidateHexes": [{"hex": "X", "friendly": true, "detrainable": true, "enemyZoc": true}]})
	expect.call(hq.ok and hq.value.permanentlyWithdraw and hq.value.axisArmyArDrm == -1, "轴心集团军 HQ 无合法重建格时扣 AR")
	var front := {"posture": "regrouping", "byRail": true, "connectedSovietRail": true,
		"regionalRailRE": 5.0, "crossesStraitByIceOrFerry": false,
		"nearestFront": 20.5, "nearestTracedAxis": 5.5}
	expect.call(Command.front_hq_move(front).ok, "克里米亚守势方面军 HQ 可移到二十格/五格边界外")
	expect.call(not Command.front_hq_move(front.merged({"nearestFront": 20.0}, true)).ok,
		"克里米亚守势方面军 HQ 不可进入距另一方军 HQ 20 格内（含 20）")
	expect.call(not Command.front_hq_move(front.merged({"nearestTracedAxis": 5.0}, true)).ok,
		"克里米亚守势方面军 HQ 不可距追溯轴军 5 格内（含 5）")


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


## §§1.6 / 1.9h：鱼雷机封锁只认本方海上设施格；Sea Cap 减半按轴军封锁标记单独作用。
static func _interdiction_operations(expect: Callable) -> void:
	expect.call(Convoy.interdiction_hex("soviet") == "4.01" and Convoy.interdiction_hex("axis") == "47.01"
		and Convoy.interdiction_hex("other") == "", "鱼雷机封锁格：苏军 F4.01、轴军 F47.01")
	var markers := [{"kind": "interdiction", "hex": "F4.01", "side": "soviet"},
		{"kind": "trainbusting", "hex": "47.01", "side": "axis"}]
	expect.call(Convoy.interdiction_active(markers, "soviet") and not Convoy.interdiction_active(markers, "axis"),
		"封锁标记按 kind/side/hex 识别，运输破坏标记不算")
	expect.call(not Convoy.interdiction_active([{"kind": "interdiction", "hex": "4.02", "side": "soviet"}], "soviet")
		and not Convoy.interdiction_active("bad", "soviet") and not Convoy.interdiction_active(null, "axis"),
		"异格或无标记数组不视为封锁生效")
	expect.call(Convoy.interdiction_refusal({"kind": "barrage", "era": "1943-44"}) == null, "非封锁任务不走鱼雷机拒绝")
	var base := {"kind": "interdiction", "era": "1943-44", "torpedo": true, "side": "soviet", "target": "F4.01",
		"commandDistance": 0.0, "mixedAirArmies": false}
	expect.call(Convoy.interdiction_refusal(base) == null, "苏军鱼雷机可封锁 F4.01")
	expect.call(Convoy.interdiction_refusal(base.merged({"side": "axis", "target": "47.01"}, true)) == null,
		"轴军鱼雷机可封锁 F47.01")
	var cases := [
		[{"era": "1941-42"}, "非 1943–44 年不适用封锁"],
		[{"torpedo": false}, "非鱼雷轰炸机不得封锁"],
		[{"side": "romania"}, "非双方的封锁方被拒"],
		[{"target": "F47.01"}, "苏军封锁只认 F4.01"],
		[{"side": "axis"}, "轴军封锁只认 F47.01"],
	]
	for entry: Variant in cases:
		var facts: Dictionary = base.merged((entry as Array)[0], true)
		var refused: Variant = Convoy.interdiction_refusal(facts)
		expect.call(refused is Dictionary and str((refused as Dictionary).get("code", "")) == "crimea:convoy-interdiction",
			"封锁专规拒绝：" + str((entry as Array)[1]))
	expect.call(Command.mission_refusal(base) == null,
		"苏军鱼雷机封锁 F4.01 通过指挥距离与守势限制校验（需带 torpedo 事实）")
	expect.call(Command.mission_refusal(base.merged({"torpedo": false}, true)) is Dictionary,
		"无鱼雷机事实的封锁任务被专规拒绝")
	expect.call(Command.mission_refusal(base.merged({"side": "axis", "target": "47.01", "commandDistance": 0.0}, true)) == null,
		"轴军鱼雷机封锁 F47.01 不受苏军 15 格指挥距离限制")
	expect.call(Command.mission_refusal(base.merged({"target": "4.02"}, true)) is Dictionary,
		"苏军封锁非 F4.01 格被拒")
	var meta := {"sea_cap_values": {"soviet": 3, "axis": 2}}
	var plain := SeaCap.values(meta, "1944-04-08")
	var halved := SeaCap.values(meta, "1944-04-08", {}, false, true)
	expect.call(is_equal_approx(float(plain.soviet), 3.0) and is_equal_approx(float(plain.axis), 2.0),
		"07 Sea Cap 基础值：苏军 3 / 轴军 2")
	expect.call(is_equal_approx(float(halved.soviet), 1.5) and is_equal_approx(float(halved.axis), 2.0),
		"轴军封锁 F47.01 只把苏军 Sea Cap 减半，轴军不变")
