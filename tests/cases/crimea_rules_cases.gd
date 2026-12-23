extends RefCounted

const MapData := preload("res://works/crimea/data/map_data.gd")
const Rules := preload("res://works/crimea/rules/ruleset.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Terrain := preload("res://works/crimea/rules/terrain.gd")
const Weather := preload("res://works/crimea/rules/weather.gd")
const Kerch := preload("res://works/crimea/rules/kerch.gd")
const Ports := preload("res://works/crimea/rules/ports.gd")
const Supply := preload("res://works/crimea/rules/supply.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_map_cases(expect)
	_ice_cases(expect)
	_port_cases(expect)
	_ferry_cases(expect)
	_supply_cases(expect)
	_overlay_cases(expect)


static func _map_cases(expect: Callable) -> void:
	var loaded := MapData.load_map()
	expect.call(loaded.ok, "克里米亚 Map F 可独立装载")
	if not loaded.ok:
		print(loaded.errorMessage)
		return
	var board: Dictionary = loaded.value
	expect.call(board.hexes.size() == 2304 and board.edges.size() == 6547, "克里米亚格与边总数")
	expect.call(MapData.hex_at(board, "F10.04").get("city_name") == "Sevastopol", "克里米亚 F 前缀查询")
	expect.call(MapData.hex_at(board, "F07.34").get("city_name") == "Tsyurupinsk", "克里米亚补零列号归一")
	expect.call(MapData.normalize_hex("M97.24").is_empty(), "克里米亚拒绝联动图格号")
	expect.call(MapData.normalize_hex("F-1.0").is_empty(), "克里米亚拒绝负格号")
	expect.call(MapData.hex_at(board, "F27.24").get("terrain") == "Open", "克里米亚保留 F27.24 用户裁定")
	expect.call(MapData.hex_at(board, "F46.08").get("terrain") == "Blocked", "克里米亚 F46.08 为海格")
	var edge := MapData.edge_at(board, "F53.07", "53.06")
	expect.call(edge == MapData.edge_at(board, "F53.06", "F53.07"), "克里米亚双向格边查询")
	var east_edge := MapData.edge_at(board, "62.00", "63.00")
	expect.call(east_edge.get("edge_key") == "63.00|62.00" and east_edge == MapData.edge_at(board, "63.00", "62.00"),
		"克里米亚兼容东缘源数据的逆序边键")
	expect.call(edge.get("edge_terrain") == "blocked", "克里米亚勘误封锁边")
	expect.call("53.06" in MapData.neighbors_at(board, "F53.07"), "克里米亚几何邻接保留待裁定封锁边")
	expect.call(MapData.neighbors_at(board, "0.33").is_empty(), "克里米亚图外数据库格不生成地图邻接")
	var city := Terrain.terrain_at(board, "F61.34")
	expect.call(city.ok and city.value.movementRow == "Minor City" and city.value.combatClass == "Extr Close"
		and is_equal_approx(city.value.armorFactor, 1.0 / 3.0), "克里米亚马里乌波尔例外")
	var lakes: Array = board.hexes.values().filter(func(row): return row.on_map and row.terrain == "Dry Lake")
	var dry := Terrain.terrain_at(board, lakes.front().hex_id)
	expect.call(dry.ok and dry.value.combatClass == "Very Close" and dry.value.barrageTerrain == "Open", "克里米亚干湖地形")
	expect.call(Terrain.terrain_at(board, "F47.10", true).value.iceMovement == {"wheel": 2, "track": 1, "leg": "-"},
		"克里米亚条纹格用地图 TEC 的冰面 MP")
	expect.call(Terrain.terrain_at(board, "F46.10", true).value.iceMovement != null, "克里米亚 Kolonka 地面格仍在条纹区")
	for neighbor: String in ["46.10", "47.11"]:
		var ice_edge := MapData.edge_at(board, "47.10", neighbor)
		expect.call(Terrain.edge_blocks_movement(ice_edge, false) and not Terrain.edge_blocks_movement(ice_edge, true),
			"克里米亚冰封开放实图两条印刷封锁边")
	expect.call(Terrain.edge_blocks_movement(MapData.edge_at(board, "47.10", "47.09"), true),
		"克里米亚其他封锁边不随结冰解禁")
	expect.call(Terrain.attack_edge_factor(MapData.edge_at(board, "F25.20", "F26.20")) == 0.5 and Terrain.attack_edge_factor({}) == 1.0,
		"克里米亚跨沙嘴减半")
	expect.call(Terrain.hedgehog_after_capture(1) == 0 and Terrain.hedgehog_after_capture(2) == 1
		and Terrain.hedgehog_after_capture(3) == 1 and Terrain.hedgehog_after_capture(4) == 2,
		"克里米亚环形工事被夺按原等级降级")
	expect.call(Terrain.kherson_detrainable("F07.34") and not Terrain.kherson_detrainable("F6.34"),
		"克里米亚独立图仅启用 F7.34 装卸")


static func _ice_cases(expect: Callable) -> void:
	var first := Weather.weather_for_turn("1941-12-26", {"ground": "freeze", "flight": "normal"})
	expect.call(first.ok and not first.value.rolled, "克里米亚虎口拔牙首回合照预设冻结")
	expect.call(not Weather.weather_for_turn("1944-02-29", {}, 3, 3).ok, "克里米亚二月跳过 29 日")
	expect.call(not Weather.weather_for_turn("1941-11-26", {}, 0, 1).ok, "克里米亚骰值须在 1 至 6")
	var late_nov := Weather.weather_for_turn("1941-11-29", {}, 3, 2)
	expect.call(late_nov.ok and late_nov.value.ground == "freeze" and late_nov.value.flight == "limited",
		"克里米亚十一月后段按勘误 3 起结冻，结冻飞行骰 2 受限")
	expect.call(Weather.weather_for_turn("1941-11-12", {}, 3, 2).value.ground == "dry", "克里米亚十一月分段")
	expect.call(Weather.weather_for_turn("1941-10-19", {}, 3, 3).value == {
		"ground": "mud", "flight": "normal", "rolled": true, "iceTrack": "fall"}, "克里米亚十月天气表")

	var ice: Dictionary = Weather.advance_ice(Weather.initial_ice(), 1, first.value).value
	expect.call(ice.streak == 1, "克里米亚首回合预设冻结计为第一次")
	var winter_dates := ["1941-12-29", "1942-01-01", "1942-01-05"]
	for index: int in winter_dates.size():
		var weather: Dictionary = Weather.weather_for_turn(winter_dates[index], {}, 6, 1).value
		ice = Weather.advance_ice(ice, index + 2, weather).value
		if index == 1:
			expect.call(not ice.frozen and ice.changeNextTurn, "克里米亚第三次冻结在当回合登记")
	expect.call(ice.frozen and not ice.changeNextTurn, "克里米亚虎口拔牙的海峡于 1 月 5 日封冻")
	expect.call(not Weather.advance_ice(ice, 4, first.value).ok, "克里米亚冰情拒绝重复推进")

	ice = Weather.initial_ice(true)
	var fall_dry := ["1941-12-08", "1941-12-12", "1941-12-15", "1941-12-19"]
	for index: int in fall_dry.size():
		var weather: Dictionary = Weather.weather_for_turn(fall_dry[index], {}, 1, 1).value
		ice = Weather.advance_ice(ice, index + 1, weather).value
	expect.call(ice.frozen and ice.streak == 0 and not ice.changeNextTurn, "克里米亚秋季轨连续干燥不会触发解冻")

	var frost: Dictionary = Weather.weather_for_turn("1944-03-01", {}, 6, 1).value
	ice = Weather.advance_ice(Weather.initial_ice(true, 1), 1, frost).value
	expect.call(ice.frozen and ice.streak == 0, "克里米亚霜冻打断春季解冻计数")
	var thaw_dates := ["1944-03-05", "1944-03-08", "1944-03-12"]
	for index: int in thaw_dates.size():
		var roll := 1 if index == 0 else 2
		var weather: Dictionary = Weather.weather_for_turn(thaw_dates[index], {}, roll, 1).value
		ice = Weather.advance_ice(ice, index + 2, weather).value
	expect.call(ice.frozen and ice.changeNextTurn, "克里米亚春季连续三次干燥或泥泞触发次回合解冻")
	var refreeze_dates := ["1944-03-15", "1944-03-19", "1944-03-22", "1944-03-26"]
	for index: int in refreeze_dates.size():
		var weather: Dictionary = Weather.weather_for_turn(refreeze_dates[index], {}, 6, 1).value
		ice = Weather.advance_ice(ice, index + 5, weather).value
		if index == 0:
			expect.call(not ice.frozen and ice.streak == 0, "克里米亚已排定解冻在次回合生效，不受当回合霜冻取消")
	expect.call(not ice.frozen and ice.streak == 0, "克里米亚春季解冻后连续霜冻不会重新封海峡")


static func _port_cases(expect: Callable) -> void:
	var port := {"hex": "F21.05", "region": "black-sea", "active": true, "control": "soviet", "hits": 0}
	var facts := {"era": "1943-44", "side": "soviet", "enemyZoc": true, "zocNegated": true}
	var p := Ports.profile(port, facts)
	expect.call(p.ok and p.value.effectiveCapacityT == 2 and p.value.seaCapCostFactor == 2
		and p.value.trace == "limited" and p.value.traceLimitRE == 4, "克里米亚抵消 EZOC 港容减半并限追溯 RE")
	facts.zocNegated = false
	p = Ports.profile(port, facts)
	expect.call(p.ok and p.value.trace == "none" and p.value.shippingCapacityT == 0, "克里米亚未抵消 EZOC 停港")
	facts = {"era": "1941-42", "side": "axis"}
	port.control = "axis"
	expect.call(Ports.profile(port, facts).value.shippingCapacityT == 0, "克里米亚轴方控塞港前禁用黑海港")
	facts["controlsSevastopol"] = true
	p = Ports.profile(port, facts)
	expect.call(p.value.shippingCapacityT == 1 and p.value.trace == "none", "克里米亚轴方小港有运输容量但不供追溯")
	port.hex = "F10.04"
	port.hits = 1
	facts.era = "1943-44"
	p = Ports.profile(port, facts)
	expect.call(p.value.effectiveCapacityT == 8 and not p.value.repairable, "克里米亚后期塞港固定 2 SP 且不可修")
	port.region = "azov"
	facts["controlsBothShores"] = true
	facts["straitFrozen"] = true
	expect.call(Ports.profile(port, facts).value.effectiveCapacityT == 0, "克里米亚亚速海港遇冰关闭")
	port.region = "black-sea"
	port["kerchStriped"] = true
	p = Ports.profile(port, facts)
	expect.call(p.value.trace == "full" and p.value.shippingCapacityT == 0, "克里米亚条纹港遇冰只供追溯")
	var cargo := [{"kind": "unit", "re": 2, "mobility": "wheel"}, {"kind": "sp", "amount": 1}]
	expect.call(Ports.sea_cargo_equivalent(cargo, "axis") == 5.0
		and Ports.sea_cargo_equivalent(cargo, "soviet") == 3.0, "克里米亚轴方重装备海运当量翻倍")


static func _ferry_cases(expect: Callable) -> void:
	var ledger := Kerch.empty_ledger(2)
	var facts := {"from": "F48.08", "to": "F45.10", "startsAtTerminus": true, "phase": "movement",
		"turn": 2, "kind": "unit", "mode": "move", "lineEnemyZoc": true}
	var first := Kerch.ferry(facts, ledger)
	expect.call(first.ok and ledger.routes.is_empty() and first.value.riskRoll and first.value.stopMovement,
		"克里米亚渡运返回风险和停移计划，输入台账保持原值")
	if not first.ok:
		return
	facts.from = "45.10"
	facts.to = "48.08"
	var second := Kerch.ferry(facts, first.value.ledger)
	expect.call(second.ok and not Kerch.ferry(facts, second.value.ledger).ok, "克里米亚刻赤单航线双向共用两个名额")
	facts.from = "44.09"
	expect.call(Kerch.ferry(facts, second.value.ledger).ok, "克里米亚卡梅什布伦渡轮名额独立")
	facts["frontHq"] = true
	expect.call(not Kerch.ferry(facts, ledger).ok, "克里米亚方面军 HQ 禁止乘渡轮")
	facts["frontHq"] = false
	facts["frozen"] = true
	expect.call(not Kerch.ferry(facts, ledger).ok and not Kerch.rail_trace_open(true, true), "克里米亚结冰时渡运和铁路追溯停用")
	facts.frozen = false
	facts.phase = "reaction"
	expect.call(not Kerch.ferry(facts, ledger).ok and Kerch.rail_trace_open(false, true), "克里米亚反应阶段无渡运，未冻结铁路可追溯")
	facts.phase = "movement"
	facts.kind = "supply"
	facts["supplyT"] = 2
	facts["receivingCapacityT"] = 3
	var sp := Kerch.ferry(facts, ledger)
	expect.call(sp.ok and not Kerch.ferry(facts, sp.value.ledger).ok, "克里米亚 SP 累计受接收容量限制")
	facts.from = "48.08"
	facts.to = "44.09"
	expect.call(not Kerch.ferry(facts, sp.value.ledger).ok, "克里米亚每条渡轮补给只准单向")
	expect.call(Kerch.line_loss("supply", 5, 4).value.tokens == 2 and Kerch.line_loss("unit", 0, 6).value.steps == 1
		and Kerch.line_loss("supply", 5, 3).value.tokens == 0, "克里米亚渡轮风险步损与 SP 取整")
	expect.call(Kerch.route_hexes("F48.08", "F45.10") == ["47.09", "46.09"]
		and Kerch.route_hexes("45.10", "48.08") == ["47.09", "46.09"]
		and Kerch.route_hexes("48.08", "44.09") == ["47.09", "46.08", "45.09"]
		and Kerch.route_hexes("F44.09", "F48.08") == ["47.09", "46.08", "45.09"],
		"克里米亚渡轮航线按印刷虚线经过 47.09/46.09 与 47.09/46.08/45.09 且双向一致")
	var transport := {"from": "F48.08", "to": "F44.09", "kind": "transportPoint",
		"startsAtTerminus": true, "phase": "movement", "turn": 2, "lineEnemyZoc": true}
	var carried := Kerch.ferry(transport, ledger)
	expect.call(carried.ok and carried.value.ledger.routes["44.09"].units == 1 and carried.value.riskRoll,
		"克里米亚运输点可上渡轮并占一个单位名额")
	var full := Kerch.ferry(transport, carried.value.ledger)
	expect.call(full.ok and not Kerch.ferry(transport, full.value.ledger).ok,
		"克里米亚运输点计入渡轮的两个名额")
	transport["supplyT"] = 3
	transport["receivingCapacityT"] = 2
	expect.call(not Kerch.ferry(transport, ledger).ok and ledger.routes.is_empty(),
		"克里米亚运输点载货受接收港容量限制，失败不占名额")
	transport.receivingCapacityT = 3
	carried = Kerch.ferry(transport, ledger)
	expect.call(carried.ok and carried.value.ledger.supplyReceivedT["44.09"] == 3
		and carried.value.ledger.routes["44.09"].supplyFrom == "48.08", "克里米亚运输点载货计入补给台账与方向")
	expect.call(Kerch.line_loss("transportPoint", 5, 4).value == {"steps": 0, "tokens": 2},
		"克里米亚 5T 运输点在受袭时损失 2T 运量")
	expect.call(Kerch.line_loss("transportPoint", 5, 3).value == {"steps": 0, "tokens": 0}
		and Kerch.line_loss("transportPoint", 1, 6).value == {"steps": 0, "tokens": 0},
		"克里米亚运输点在低骰不损失，减半损失向下取整")


static func _supply_cases(expect: Callable) -> void:
	var built := Rules.compile()
	if not built.ok:
		expect.call(false, "克里米亚补给日期可装配")
		return
	var calendar: Dictionary = built.value.provides["crimea.supplyCalendar"].value
	var facts := {"side": "axis", "date": "1941-11-01", "controlsSevastopol": true, "tamanRailConnected": true}
	expect.call(Supply.fixed_sources(calendar, facts) == ["36.35", "7.34", "10.04", "48.08"], "克里米亚轴方补给源启用")
	facts.date = "1943-10-01"
	facts["fourthUkrainianFrontArrived"] = true
	expect.call(Supply.fixed_sources(calendar, facts) == ["10.04", "48.08"], "克里米亚轴方北线分别按日期与增援触发关闭")
	expect.call(Supply.fixed_sources(calendar, {"side": "soviet", "date": "1944-01-26"}) == ["59.01", "62.02", "36.35", "10.31"],
		"克里米亚苏方北线通常启用日期")
	expect.call(Supply.fixed_sources(calendar, {"side": "soviet", "date": "1944-01-26", "northByFrontArrival": true}) ==
		["59.01", "62.02"], "克里米亚增援触发剧本等待实际增援")
	expect.call(Supply.fixed_sources(calendar, {"side": "soviet", "date": "1943-10-26", "northByFrontArrival": true,
		"fourthUkrainianFrontArrived": true}) == ["59.01", "62.02", "36.35", "10.31"], "克里米亚增援触发启用北线")


static func _overlay_cases(expect: Callable) -> void:
	var compiled := Rules.compile()
	expect.call(compiled.ok and compiled.value.workId == "crimea", "克里米亚专规使用通规覆盖契约")
	if not compiled.ok:
		return
	var data: Dictionary = compiled.value
	var fort := Compiled.veto(data, "hedgehogBuild", {"level": 2})
	expect.call(fort.ok and fort.value.rule == "Crimea v1.1 §1.1c", "克里米亚否决带条款号")
	expect.call(Compiled.veto(data, "hedgehogBuild", {"level": 1}).value == null, "克里米亚允许二级环形工事")
	expect.call(Compiled.veto(data, "offMapRail", {"side": "soviet", "offMap": true, "from": "F58.00",
		"to": "novorossiysk"}).value == null, "克里米亚新罗西斯克铁路特例")
	expect.call(Compiled.veto(data, "offMapRail", {"side": "axis", "offMap": true}).value.code ==
		"crimea:off-map-rail", "克里米亚禁止普通图边铁路出入")
	var mission := {"airWeather": "limited", "phase": "reaction", "side": "axis",
		"phasing": "soviet", "kind": "barrage"}
	expect.call(Compiled.veto(data, "airMission", mission).value.code == "crimea:limited-flight",
		"克里米亚接受共用 airWeather 并拒绝受限天气下的反应阶段轰炸")
	mission.phase = "movement"
	expect.call(Compiled.veto(data, "airMission", mission).value.code == "crimea:limited-flight",
		"克里米亚受限飞行禁止非己方移动任务")
	mission.phasing = "axis"
	expect.call(Compiled.veto(data, "airMission", mission).value == null,
		"克里米亚受限飞行保留己方移动阶段的普通任务")
	for kind: String in ["hip-shoot", "hip_shoot", "strafing"]:
		mission.kind = kind
		expect.call(Compiled.veto(data, "airMission", mission).value.code == "crimea:limited-flight",
			"克里米亚受限飞行禁止低空扫射标识 " + kind)
	for kind: String in ["interception", "refit"]:
		mission.kind = kind
		mission.phase = "reaction" if kind == "interception" else "aircraft-refit"
		mission.phasing = "soviet" if kind == "interception" else "axis"
		expect.call(Compiled.veto(data, "airMission", mission).value == null,
			"克里米亚受限飞行仍将特殊空军动作交给通规 " + kind)
	expect.call(Compiled.veto(data, "airMission", {"flight": "limited", "phase": "reaction", "kind": "barrage"}).value.code
		== "crimea:limited-flight", "克里米亚兼容原有 flight 参数")
	expect.call(Compiled.veto(data, "portReduce", {}).value.code == "crimea:port-reduction", "克里米亚禁止港口主动缩减")
	expect.call(Compiled.veto(data, "portRepair", {"hex": "F10.04", "era": "1943-44"}).value.code ==
		"crimea:sevastopol-repair", "克里米亚后期塞港不可修理")
