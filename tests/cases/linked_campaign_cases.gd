extends RefCounted

const Map := preload("res://works/linked-campaigns/data/board.gd")
const Rules := preload("res://works/linked-campaigns/rules/ruleset.gd")
const Tfb := preload("res://works/linked-campaigns/rules/tfb_third_winter.gd")
const Crimea := preload("res://works/linked-campaigns/rules/third_winter_crimea.gd")
const OpeningRules := preload("res://works/linked-campaigns/rules/opening_rules.gd")
const Setup := preload("res://scripts/session/linked_campaigns.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var tfb := Setup.prepare("tfb-ttw", "gomel-kiev", 4321)
	var crimea := Setup.prepare("ttw-crimea", "january", 4321)
	expect.call(tfb.ok and crimea.ok, "两套联动封版可由设置索引装配规则和地图")
	if not tfb.ok or not crimea.ok:
		return
	_tfb(tfb.value, expect)
	_crimea(crimea.value, expect)
	_air_missions(tfb.value.compiled, "tfb", expect)
	_air_missions(crimea.value.compiled, "crimea", expect)
	expect.call(not Setup.prepare("tfb-crimea", "january", 0).ok, "未经规则支持的联动拒绝装配")


static func _tfb(state: Dictionary, expect: Callable) -> void:
	var board: Dictionary = state.board
	var compiled: Dictionary = state.compiled
	var shared := Map.to_world(board, "tfb", "c010.01")
	expect.call(shared == "M10.69" and shared == Map.to_world(board, "third-winter", "A10.35"),
		"TFB 接缝保留同一世界格的两个印刷格号")
	expect.call(shared not in board.exterior and Rules.is_crossing(board, shared, "M10.70", "third-winter", "tfb"),
		"TFB 接缝用真实格边通行，保留地形裁定")
	expect.call(not Setup.tfb_edge_supply(board, "axis", "C10.1", "south", 20),
		"TFB 接缝原印刷边停止图外补给")
	expect.call(state.weatherRolls.is_empty() and state.weatherByGroup["tfb"].flight == "normal"
		and state.weatherByGroup["third-winter"].flight == "normal", "戈梅利–基辅首回合使用发行册的干燥与正常飞行")
	var opening: Dictionary = state.openingData.record.state
	expect.call(opening.units.size() == 281 and opening.aircraft.size() == 38
		and opening.airOffMap.size() == 5 and not state.openingData.reinforcements.is_empty()
		and opening.date == state.date and opening.rng == state.rng,
		"联动会话装配戈梅利–基辅初设、专属增援和同一随机序列")
	var unscheduled := Setup.prepare("tfb-ttw", "january", 4321)
	expect.call(unscheduled.ok and not Setup.next_weather(unscheduled.value, unscheduled.value.opening.start).ok,
		"未核实战役首回合须显式提供剧本天气")
	var crossed := {"fromGroup": "tfb", "toGroup": "third-winter", "side": "soviet",
		"isMultiUnitFormation": true, "crossedFormations": ["first"], "formationId": "second"}
	expect.call(Compiled.veto(compiled, "linkTransfer", crossed).value.code == "sgo:cross-limit",
		"戈梅利–基辅仅允许一个苏方编队跨组")
	expect.call(Compiled.veto(compiled, "artilleryBarrage", crossed).value.code == "sgo:barrage",
		"戈梅利–基辅炮兵轰炸不能跨组")
	var score := OpeningRules.score_gomel_kiev({"sovietControlsGomel": true,
		"allFiveKievHexesControlledBy": "soviet", "eligibleAxisPanzerUnitsDead": 3,
		"sovietCombatStepsExitedWest": 8, "noSovietsInNorthwestObjective": true})
	expect.call(score.netVP == 4 and score.result == "soviet-tactical", "戈梅利–基辅按战役净分分级")
	var cross := _cross_rail(board, "tfb", "third-winter")
	expect.call(not cross.is_empty(), "TFB 封版存在实盘跨组铁路")
	if not cross.is_empty():
		var rail := {"fromGroup": "tfb", "toGroup": "third-winter", "from": cross[0], "to": cross[1],
			"routeValidated": true, "cargo": [{"kind": "unit", "role": "infantry", "originGroup": "tfb",
			"re": 2, "mobility": "leg", "moveMa": 5}]}
		var plan := Rules.rail_plan(compiled, board, rail)
		expect.call(plan.ok and plan.value.chargedGroup == "third-winter" and plan.value.cost.cost == 1,
			"TFB 跨区铁路按目的地扣铁路容量")
		rail["strategicTransferredThisTurn"] = true
		expect.call(Rules.rail_plan(compiled, board, rail).get("errorCode") == "link:strategic-rail",
			"TFB 轴心战略转运后同回合不可再走普通铁路")
		rail.erase("strategicTransferredThisTurn")
		rail.cargo[0].role = "front-hq"
		expect.call(Rules.rail_plan(compiled, board, rail).get("errorCode") == "link:tfb-origin-group",
			"TFB 跨区铁路拒绝留域 HQ")
	var controls := {}
	for city: String in Tfb.STRATEGIC_CITIES:
		controls[city] = "axis"
	controls.minsk = "soviet"
	var transfer := {"fromCity": "odessa", "toCity": "uman", "side": "axis", "phase": "reinforcement",
		"turn": 3, "unitId": "sample-panzer", "panzerDivision": true, "control": controls,
		"fromDistance": 1, "toDistance": 1}
	var first := Tfb.axis_strategic(transfer, {})
	expect.call(first.ok and first.value.capacityRE == 8 and first.value.costRE == 5
		and first.value.fuelCostT == 0 and first.value.railCost == 0 and first.value.allowOrdinaryMove,
		"轴战略铁路失去明斯克扣 2 RE，装甲师按 5 RE")
	expect.call(not Tfb.axis_strategic(transfer.merged({"phase": "movement"}, true), {}).ok
		and not Tfb.axis_strategic(transfer.merged({"toDistance": 2}, true), {}).ok,
		"轴心战略铁路须在增援阶段办理且起止各在指定城市一格内")
	if first.ok:
		expect.call(not Tfb.axis_strategic(transfer.merged({"unitId": "sample-next"}, true), first.value.ledger).ok,
			"轴战略铁路累计运力不可透支")
	expect.call(Tfb.rvgk_transfer({"side": "soviet", "fromState": "ready", "toState": "ready",
		"fromBox": 3, "toBox": 1, "turn": 7, "strategicConnection": true}).value.deployFromTurn == 8,
		"苏 RVGK 转运当回合不可部署")
	expect.call(Tfb.victory("axis", "soviet") == {"tfb": "axis", "third-winter": "soviet"},
		"TFB 联动分别判胜")


static func _crimea(state: Dictionary, expect: Callable) -> void:
	var board: Dictionary = state.board
	var kherson := Map.to_world(board, "crimea", "F6.34")
	expect.call(kherson == "M76.34" and kherson == Map.to_world(board, "third-winter", "D14.03")
		and board.hexes[kherson].city_name == "Kherson", "赫尔松同格按两套印刷格号查询")
	var shore := Map.to_world(board, "crimea", "F7.34")
	var ferry_edge := Map.edge(board, kherson, shore)
	expect.call(ferry_edge.get("river_class") == "dnieper" and not ferry_edge.get("rail_present", true),
		"赫尔松渡口两端保留实盘河障，未经专规授权不自动铺轨")
	expect.call(state.weatherRolls.is_empty() and state.weatherByGroup["crimea"].flight == "normal"
		and state.weatherByGroup["third-winter"].flight == "none", "联动首回合各地图天气独立")
	var action := {"side": "soviet", "phasing": "soviet", "phase": "movement", "kind": "transport",
		"baseGroup": "crimea", "missionGroup": "crimea", "weatherByGroup": state.weatherByGroup}
	expect.call(Compiled.veto(state.compiled, "airMission", action).value == null, "第三冬禁飞不影响 F 图内任务")
	action["missionGroup"] = "third-winter"
	expect.call(Compiled.veto(state.compiled, "airMission", action).value.code == "link:air-weather",
		"飞机跨图须同时满足基地和任务格天气")
	var next := Setup.next_weather(state, "1944-01-29")
	expect.call(next.ok and next.value.turn == 2 and next.value.weatherRolls[0].group == "third-winter"
		and next.value.weatherRolls[-1].group == "crimea" and state.turn == 1, "次回合按组掷骰并保留原状态")
	expect.call(not Crimea.kherson_source({"D10.03": "soviet", "D12.01": "soviet"})
		and Crimea.kherson_source({"D10.03": "soviet"}), "赫尔松两侧均敌占时切断补给")
	expect.call(not Crimea.edge_effect(true, true) and Crimea.edge_effect(true, false), "第四乌克兰方面军南面停用图缘效果")
	expect.call(Setup.crimea_victory(5, 1).vp == 5 and Setup.crimea_victory(5, 2).vp == 7, "塞瓦斯托波尔两格同时控制才加分")
	expect.call(Crimea.mandatory_transfer({"division": "111", "scheduled": true,
		"fromGroup": "third-winter", "toGroup": "crimea"}).value.movementCost == 0, "强制转隶师入克里米亚免 MP")
	var evacuation := {"turn": 2, "side": "axis", "mode": "combat", "mobility": "leg", "re": 2,
		"odessaControl": "axis", "fromSevastopol": true, "nearestSoviet": 15, "unitId": "sample-one"}
	var result := Crimea.evacuate(evacuation, {}, func(_reason): return 5)
	expect.call(result.ok and result.value.eliminated and not result.value.arrives, "轴撤运骰 5 损失并照常占配额")
	if result.ok:
		expect.call(not Crimea.evacuate(evacuation.merged({"unitId": "sample-two"}, true),
			result.value.ledger, func(_reason): return 1).ok, "轴撤运上限按回合累计")


static func _air_missions(compiled: Dictionary, group: String, expect: Callable) -> void:
	var weather := {group: {"flight": "normal"}, "third-winter": {"flight": "normal"}}
	var action := {"side": "soviet", "phasing": "soviet", "phase": "movement", "baseGroup": group,
		"missionGroup": group, "kind": "barrage", "regroupingAircraft": true, "commandDistance": 15,
		"weatherByGroup": weather}
	var ordinary := Compiled.veto(compiled, "airMission", action)
	expect.call(ordinary.ok and ordinary.value is Dictionary and ordinary.value.code == ("link:%s-air-regrouping" % group),
		"联动保留成员作品守势普通轰炸限制 " + group)
	var transferred := Compiled.veto(compiled, "airMission", action.merged(
		{"baseGroup": "third-winter", "originGroup": group}, true))
	expect.call(transferred.ok and transferred.value == ordinary.value, "跨组转场后沿用飞机所属作品 " + group)
	for kind: String in ["trainbusting", "facility-barrage"]:
		var facility := Compiled.veto(compiled, "airMission", action.merged({"kind": kind}, true))
		expect.call(facility.ok and facility.value == null, "联动保留守势对设施表任务 " + group + " " + kind)
	weather["third-winter"]["flight"] = "none"
	var closed_target := Compiled.veto(compiled, "airMission", action.merged(
		{"kind": "trainbusting", "missionGroup": "third-winter"}, true))
	expect.call(closed_target.ok and closed_target.value is Dictionary and closed_target.value.code == "link:air-weather",
		"合法设施任务仍受另一地图组天气限制 " + group)


static func _cross_rail(board: Dictionary, source: String, target: String) -> Array:
	for edge: Dictionary in board.edges.values():
		if not edge.get("rail_present", false):
			continue
		var a: String = edge.hex_a
		var b: String = edge.hex_b
		if Rules.is_crossing(board, a, b, source, target):
			return [a, b]
		if Rules.is_crossing(board, b, a, source, target):
			return [b, a]
	return []
