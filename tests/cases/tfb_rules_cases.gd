extends RefCounted

const Map := preload("res://works/linked-campaigns/data/board.gd")
const Rules := preload("res://works/tfb/rules/ruleset.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Weather := preload("res://works/tfb/rules/weather.gd")
const Logistics := preload("res://works/tfb/rules/logistics.gd")
const Command := preload("res://works/tfb/rules/command.gd")
const Operations := preload("res://works/tfb/rules/operations.gd")
const Reinforcements := preload("res://works/tfb/rules/reinforcements.gd")
const Victory := preload("res://works/tfb/rules/victory.gd")
const RearArea := preload("res://works/tfb/rules/rear_area.gd")
const Partisans := preload("res://works/tfb/rules/partisans.gd")
const Topology := preload("res://scripts/data/board_topology.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var loaded := Map.load_map("tfb")
	var rules := Rules.compile()
	expect.call(loaded.ok and rules.ok, "TFB 封版地图与专规装配成功")
	if not loaded.ok or not rules.ok:
		return
	var data: Dictionary = rules.value.provides["tfb.ruleData"].value
	expect.call(loaded.value.hexes.size() == 8928 and loaded.value.edges.size() == 27347, "TFB 封版逐格逐边入库")
	expect.call(not rules.value.provides["tfb.supplyCacheEnabled"].value, "TFB 不使用缓存")
	_weather(expect)
	_command(expect, data)
	_operations(expect, rules.value)
	_victory(expect, data, loaded.value)
	_rear_area(expect)
	_partisan_deployment(expect, loaded.value)


static func _partisan_deployment(expect: Callable, board: Dictionary) -> void:
	var legal := ""
	var open := ""
	var road_woods := ""
	var track_woods := ""
	for raw_hex: Variant in board.hexes:
		var hex := str(raw_hex)
		var cell: Dictionary = board.hexes[hex]
		if not cell.get("on_map", false):
			continue
		var terrain := str(cell.get("terrain", ""))
		if legal == "" and terrain in ["Light Woods", "Heavy Woods", "Swamp"] \
				and not Partisans.hex_has_road_or_rail(board, hex):
			legal = hex
		if open == "" and terrain == "Open":
			open = hex
		if road_woods == "" and terrain in ["Light Woods", "Heavy Woods", "Swamp"] \
				and Partisans.hex_has_road_or_rail(board, hex):
			road_woods = hex
		if track_woods == "" and terrain in ["Light Woods", "Heavy Woods", "Swamp"]:
			var has_track := false
			var has_road_or_rail := false
			for raw_neighbor: Variant in board.neighbors.get(hex, []):
				var edge: Dictionary = Topology.edge(board, hex, str(raw_neighbor))
				if bool(edge.get("rail_present", false)):
					has_road_or_rail = true
				elif bool(edge.get("road_present", false)):
					if str(edge.get("road_subclass", "")) == "Track":
						has_track = true
					else:
						has_road_or_rail = true
			if has_track and not has_road_or_rail:
				track_woods = hex
		if legal != "" and open != "" and road_woods != "" and track_woods != "":
			break
	expect.call(legal != "" and Partisans.displacement_legal(board, legal, {}, {}),
		"TFB §3.7a · 无道路/铁路的 Light/Heavy Woods 或 Swamp 可作为游击队位移落点")
	expect.call(open != "" and not Partisans.displacement_legal(board, open, {}, {}),
		"TFB §3.7a · Open 地形不可作为游击队位移落点")
	expect.call(road_woods != "" and not Partisans.displacement_legal(board, road_woods, {}, {}),
		"TFB §3.7a · 含道路/铁路线的林地或沼泽不可作为游击队位移落点")
	expect.call(track_woods != "" and not Partisans.hex_has_road_or_rail(board, track_woods) \
		and Partisans.displacement_legal(board, track_woods, {}, {}),
		"TFB §3.7a · 仅含 Track/Trail 的林地或沼泽仍是合法位移落点")
	expect.call(not Partisans.displacement_legal(board, legal, {legal: true}, {})
		and not Partisans.displacement_legal(board, legal, {}, {legal: true}),
		"TFB §3.7a · 轴军占据或 EZOC 目标格不可作为游击队位移落点")


static func _rear_area(expect: Callable) -> void:
	var police := {"side": "axis", "hex": "C38.20", "combat": true, "attackCapable": true,
		"mode": "combat", "ref": "Hun 58 Police Rgt"}
	var police_profile := {"name": "Hun 58 Police Rgt", "type": "Rgt", "nation": "Hun",
		"factors": {"combat": {"attack": 2, "defense": 2}}}
	expect.call(RearArea.is_rear_area(police, police_profile),
		"TFB §2.4h · 匈牙利警察团属于后方区域单位")
	var reserve := {"side": "axis", "hex": "C38.20", "combat": true, "attackCapable": true,
		"mode": "combat", "ref": "Ge 141 Reserve Div"}
	var reserve_profile := {"name": "Ge 141 Reserve Div", "type": "Reserve Div", "nation": "Ge",
		"factors": {"combat": {"attack": 5, "defense": 5}}}
	expect.call(RearArea.is_rear_area(reserve, reserve_profile),
		"TFB §2.4h · Reserve 师属于后方区域单位")
	var corps := {"side": "axis", "hex": "C38.20", "combat": true, "attackCapable": true,
		"mode": "combat", "ref": "Ge HQ 61 Reserve Corps"}
	var corps_profile := {"name": "Ge HQ 61 Reserve Corps", "type": "Reserve Corps", "nation": "Ge",
		"factors": {"combat": {"attack": 1, "defense": 1}}}
	expect.call(not RearArea.is_rear_area(corps, corps_profile),
		"TFB §2.4h · Reserve Corps 军部不属于后方区域单位")
	var normal := {"side": "axis", "hex": "C36.15", "combat": true, "attackCapable": true,
		"mode": "combat", "ref": "Ge Korpsabteilung E Div"}
	var normal_profile := {"name": "Ge Korpsabteilung E Div", "type": "Div", "nation": "Ge",
		"factors": {"combat": {"attack": 5, "defense": 5}}}
	expect.call(not RearArea.is_rear_area(normal, normal_profile),
		"TFB §2.4h · 普通步兵师不属于后方区域单位")
	var sec := {"side": "axis", "hex": "C38.20", "combat": true, "attackCapable": true,
		"mode": "combat", "ref": "Ge 454 Sec Div"}
	var sec_profile := {"name": "Ge 454 Sec Div", "type": "Sec Div", "nation": "Ge",
		"factors": {"combat": {"attack": 2, "defense": 2}}}
	expect.call(RearArea.is_rear_area(sec, sec_profile),
		"TFB §2.4h · Sec Div 缩写属于后方区域单位")
	var sov := {"side": "soviet", "hex": "C37.15", "combat": true, "attackCapable": true, "mode": "combat"}
	var sov_profile := {"name": "Sov 106 Rifle Div", "type": "Div", "nation": "Sov",
		"factors": {"combat": {"attack": 12, "defense": 12}}}
	expect.call(RearArea.attack_capable(sov, sov_profile),
		"TFB §2.4h · 苏军步兵师是可攻击战斗单位")
	var hostile := RearArea.hostile_attack_hexes({"units": {"s": sov}},
		func(_unit: Dictionary) -> Dictionary: return sov_profile)
	expect.call(RearArea.entry_refusal(police, "C37.14", {"C37.14": ["C37.15"]}, hostile, police_profile),
		"TFB §2.4h · 后方区域单位不得主动移至苏军战斗单位相邻格")
	expect.call(not RearArea.entry_refusal(police, "C37.13", {"C37.13": ["C37.14"]}, hostile, police_profile),
		"TFB §2.4h · 非相邻格不受限")
	expect.call(not RearArea.entry_refusal(normal, "C37.14", {"C37.14": ["C37.15"]}, hostile, normal_profile),
		"TFB §2.4h · 普通单位可主动移至相邻格")
	expect.call(RearArea.overrun_refusal(police, police_profile) and not RearArea.overrun_refusal(normal, normal_profile),
		"TFB §2.4h · 后方区域单位不得参与突袭，普通单位不受限")


static func _weather(expect: Callable) -> void:
	var turns: Array = [{"month": 12, "day": 29}, {"month": 1, "day": 1},
		{"month": 1, "day": 5}, {"month": 1, "day": 8}]
	var history := Weather.initial_history()
	for index: int in turns.size():
		var date: Dictionary = turns[index]
		var die := func(kind: String) -> int: return 6 if kind == "ground-weather" else 1
		var result := Weather.resolve(date, history, die)
		expect.call(result.ok and result.value.weather.ice == (index == 3), "Ice 第四回合生效 %d" % index)
		if not result.ok:
			return
		history = result.value.state
		if index > 0:
			expect.call(result.value.weather.ground == "deep-freeze" and result.value.weather.flight == "none"
				and result.value.simulcast, "严寒自动禁飞且并行")
	var effects := Weather.effects("deep-freeze")
	expect.call(effects.entryExtraMp == 1 and effects.attritionDrm == 2 and not effects.breakoutAllowed
		and not effects.constructionAllowed and effects.specialHedgehogReplacementAllowed, "严寒勘误保留环形工事特别补员")
	var interrupted := Weather.initial_history()
	var march_days := [1, 5, 8, 12]
	var ground_dice := [1, 1, 6, 1]
	for index: int in march_days.size():
		var ground_die: int = ground_dice[index]
		var probe := Weather.resolve({"month": 3, "day": march_days[index]}, interrupted,
			func(reason: String) -> int: return ground_die if reason == "ground-weather" else 1)
		if not probe.ok:
			expect.call(false, "TFB 间断冻融日期应可解析")
			break
		interrupted = probe.value.state
	expect.call(interrupted.freezeRun == 1 and not interrupted.ice and not interrupted.iceNextTurn,
		"非连续的冻结回合不能合计成冰")
	expect.call(Reinforcements.special({"side": "axis", "kind": "hog", "inTrace": true,
		"hedgehogLevel": 1, "ground": "deep-freeze"}).ok, "TFB 勘误允许严寒中放置掷出的环形工事")
	var end := Weather.resolve({"month": 4, "day": 8}, {"aprilMudRun": 2},
		func(_reason: String) -> int: return 6)
	expect.call(end.ok and end.value.endGame and end.value.weather.flight == null, "第三次四月泥泞先于飞行骰终局")


static func _command(expect: Callable, data: Dictionary) -> void:
	var key := {"side": "soviet", "phase": "reinforcement", "target": "offensive",
		"current": "regrouping", "completedTurns": 3, "otherOffensive": 1, "window": "start"}
	expect.call(Command.posture(key.merged({"date": "1944-02-26"}), data.offensiveLimitFrom).ok
		and not Command.posture(key.merged({"date": "1944-03-01"}), data.offensiveLimitFrom).ok,
		"三月起进攻方面军同时最多一处")
	expect.call(Command.must_regroup(9) and not Command.must_regroup(8), "第九回合后须转守势")
	var regrouping := Command.regrouping_effects({"posture": "regrouping",
		"insideBoundary": true, "traceFromAssignedHqInside": true, "inCommandRange": false})
	expect.call(regrouping.defenseArDrm == 1 and regrouping.attackArDrm == -2
		and regrouping.defensiveBarrage == "12-16", "TFB 守势效果覆盖分界内合格部队")
	expect.call(Command.kessel_extension({"completedTurns": 6, "cityOrAirbase": true,
		"activeTransportStepInRange": true, "flight": "limited"}).value.transportStepsCost == 1, "Kessel 第七回合可付空运步续期")
	var kessel := Command.kessel_extension({"completedTurns": 6, "cityOrAirbase": true, "flight": "none", "turn": 8})
	expect.call(kessel.ok and kessel.value.remove and kessel.value.reusableFromTurn == 11, "Kessel 禁飞不能续期")
	var ste := {"side": "soviet", "phase": "movement", "box": "ready", "truckPath": true,
		"hexDistance": 15, "truckMp": 22.5}
	expect.call(Logistics.ste_deployment(ste) and not Logistics.ste_deployment(ste.merged({"viaSte": true})),
		"STE 双限同时检查，不可串联")
	var front := {"posture": "regrouping", "byRail": true, "connectedSovietRail": true,
		"nearestFront": 15.5, "nearestTracedAxis": 5.5}
	expect.call(Command.front_move(front).ok, "TFB 守势方面军可移出十五格/五格边界")
	expect.call(not Command.front_move(front.merged({"nearestFront": 15.0}, true)).ok,
		"TFB 守势方面军不可进入距其他方面军 15 格内（含 15）")
	expect.call(not Command.front_move(front.merged({"nearestTracedAxis": 5.0}, true)).ok,
		"TFB 守势方面军不可距追溯轴军 5 格内（含 5）")


static func _operations(expect: Callable, compiled: Dictionary) -> void:
	var facts := {"rail": true, "joinedToSovietRail": true, "side": "soviet", "phase": "cleanup", "gauge": "standard",
		"axisUnits": [{"combat": true, "inTrace": true, "distance": 10, "kesselTrace": true}]}
	expect.call(Logistics.auto_convert(facts), "自动换轨十格范围忽略只依 Kessel 追溯的轴军")
	facts.axisUnits[0].kesselTrace = false
	expect.call(not Logistics.auto_convert(facts), "可追溯的轴军在十格处阻止换轨")
	var air := {"kind": "hip-shoot", "side": "axis", "airWeather": "normal", "aircraftType": "Hs.129", "commandDistance": 60}
	expect.call(Compiled.veto(compiled, "airMission", air).value == null, "Hs.129 正常可执行低空扫射")
	air.aircraftType = "Bf.109"
	expect.call(Compiled.veto(compiled, "airMission", air).value.code == "tfb:hip-shoot", "轴方低空扫射只开放指定机型")
	var soviet := {"side": "soviet", "airWeather": "normal", "phase": "movement",
		"commandDistance": 15, "regroupingAircraft": true}
	for kind: String in ["trainbusting", "interdiction", "facility-barrage"]:
		expect.call(Compiled.veto(compiled, "airMission", soviet.merged({"kind": kind})).value == null,
			"TFB 守势可用对设施轰炸表 " + kind)
	var ordinary := soviet.merged({"kind": "barrage"})
	var blocked := Compiled.veto(compiled, "airMission", ordinary)
	expect.call(blocked.ok and blocked.value is Dictionary and blocked.value.code == "tfb:air-regrouping",
		"TFB 守势不得执行对地普通轰炸")
	expect.call(Compiled.veto(compiled, "airMission", ordinary.merged({"targetKind": "air-base"})).value == null,
		"TFB 对空军基地的轰炸按设施表处理")
	var out_of_range := Compiled.veto(compiled, "airMission", soviet.merged(
		{"kind": "trainbusting", "commandDistance": 16}, true))
	expect.call(out_of_range.ok and out_of_range.value is Dictionary and out_of_range.value.code == "tfb:air-range",
		"TFB 运输破坏仍受 15 格指挥距离限制")
	expect.call(Operations.garrison({"activate": true, "enemyDistance": 2, "steps": 2}).re == 2,
		"守备队两格触发后按步数计 RE")
	expect.call(not Reinforcements.special({"side": "axis", "kind": "hog", "inTrace": true,
		"garrisonHedgehog": true}).ok, "环形工事特别补员不能升级守备队自带的环形工事")
	# TFB §3.7c：rail 4-6 放阻绝；airbase 5-6 毁 1 步；supply 5-6 毁整 SP 的 25%（向下取整）。
	var rail_ok := Operations.partisan_disruption("rail", 4, 0)
	var rail_no := Operations.partisan_disruption("rail", 3, 0)
	expect.call(rail_ok.ok and rail_ok.value.blockRail and not rail_no.value.blockRail,
		"TFB 游击队破坏铁路 4-6 生效、1-3 无效")
	var air_ok := Operations.partisan_disruption("airbase", 5, 0)
	var air_no := Operations.partisan_disruption("airbase", 4, 0)
	expect.call(air_ok.value.airStepsLost == 1 and air_no.value.airStepsLost == 0,
		"TFB 游击队破坏机场 5-6 毁 1 步、1-4 无效")
	var dump_7sp := Operations.partisan_disruption("supply", 6, 28)
	var dump_3sp := Operations.partisan_disruption("supply", 6, 12)
	var dump_miss := Operations.partisan_disruption("supply", 4, 28)
	expect.call(dump_7sp.value.spLost == 1 and dump_7sp.value.tokensLost == 4
		and dump_3sp.value.spLost == 0 and dump_3sp.value.tokensLost == 0
		and dump_miss.value.tokensLost == 0,
		"TFB 游击队破坏补给站按整 SP 的 25% 向下取整（7SP→1SP、3SP→0）")


static func _victory(expect: Callable, data: Dictionary, board: Dictionary) -> void:
	var control := {}
	for city: String in ["A51.7", "A52.6", "A52.7", "A53.7", "B18.18", "B18.19", "C41.17"]:
		control[city] = "soviet"
	var resolve := func(printed: String) -> String: return Map.to_world(board, "tfb", printed)
	var all_cities := Victory.standard(data.cities, control, board, 0, 0, 0, 0, resolve)
	expect.call(all_cities.ok and all_cities.value.vp == 6 and all_cities.value.result == "soviet",
		"TFB 明斯克、维捷布斯克全城计分，戈罗多克用 C41.17")
	control.erase("B18.19")
	var partial := Victory.standard(data.cities, control, board, 0, 0, 0, 0, resolve)
	expect.call(partial.ok and partial.value.vp == 4 and partial.value.result == "draw", "少一格就失去整座维捷布斯克的 VP")
	var objectives := {"terminal": {"bands": [
		{"net": [-99, -1], "winner": "axis", "level": "victory", "label": "-1 or less"},
		{"net": [0, 1], "winner": "draw", "level": "draw", "label": "0 to 1"},
		{"net": [2, 99], "winner": "soviet", "level": "victory", "label": "2+"}]}}
	var quiet := Victory.partisan_army(objectives, {"gorodokAxisTrace": true})
	expect.call(quiet.ok and quiet.value.winner == "axis" and quiet.value.axisVP == 1.0
		and quiet.value.sovietVP == 0.0, "剧本 5 计分：Gorodok 在 trace supply 且无战损时德军胜")
	var half_gap := Victory.partisan_army(objectives, {"germanAirStepsLost": 1, "gorodokAxisTrace": true})
	expect.call(half_gap.ok and half_gap.value.netVP == -0.5 and half_gap.value.winner == "draw",
		"剧本 5 计分：-0.5 净分落在两胜负门槛间按平局")
	var upper_gap := Victory.partisan_army(objectives, {"germanAirStepsLost": 1,
		"gorodokSovietControlled": true, "gorodokAxisTrace": false})
	expect.call(upper_gap.ok and upper_gap.value.netVP == 1.5 and upper_gap.value.winner == "draw",
		"剧本 5 计分：1.5 净分按平局")
	var pairs := Victory.partisan_army(objectives, {"partisansDestroyed": 2,
		"cavalryDivisionsDestroyed": 1, "gorodokAxisTrace": true})
	expect.call(pairs.ok and pairs.value.axisVP == 2.0 and pairs.value.winner == "axis",
		"剧本 5 计分：每 2 个游击队 0.5、每骑兵师 0.5、Gorodok 1")
	var single_partisan := Victory.partisan_army(objectives, {"partisansDestroyed": 1,
		"gorodokAxisTrace": true})
	expect.call(single_partisan.ok and single_partisan.value.axisVP == 1.0,
		"剧本 5 计分：单个游击队不构成 2 个一档")
	var soviet_points := Victory.partisan_army(objectives, {"germanAirStepsLost": 1,
		"germanRegimentStepsLost": 1, "gorodokSovietControlled": true, "gorodokAxisTrace": false})
	expect.call(soviet_points.ok and soviet_points.value.sovietVP == 2.0
		and soviet_points.value.winner == "soviet",
		"剧本 5 计分：Gorodok 被占 + 空军步损 + 团级步损达 2 VP 苏军胜")
