extends RefCounted

## 06「戈梅利–基辅攻势」TFB—第三冬联动运行层确定性用例（L3）。
const Setup := preload("res://scripts/session/linked_campaigns.gd")
const Campaign := preload("res://works/linked-campaigns/runtime/gomel_kiev_campaign.gd")
const GomelKiev := preload("res://works/linked-campaigns/rules/gomel_kiev.gd")
const Map := preload("res://works/linked-campaigns/data/board.gd")

const DATES := ["1943-09-26", "1943-09-29", "1943-10-01", "1943-10-05", "1943-10-08", "1943-10-12",
	"1943-10-15", "1943-10-19", "1943-10-22", "1943-10-26", "1943-10-29", "1943-11-01", "1943-11-05"]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var prepared := Setup.prepare("tfb-ttw", "gomel-kiev", 4321)
	expect.call(prepared.ok, "06 戈梅利–基辅联动封版可由设置索引装配")
	if not prepared.ok:
		return
	var rejected := Campaign.build({"mapId": "tfb-ttw"})
	expect.call(not rejected.ok and str(rejected.get("errorCode", "")) == "link:06-opening",
		"06 联动回合机拒绝非戈梅利–基辅联动封版输入")
	var built := Campaign.build(prepared.value)
	expect.call(built.ok, "06 联动回合机可装配：%s" % built.get("errorMessage", ""))
	if not built.ok:
		return
	_initial(built.value, expect)
	_rules(built.value, expect)
	_scoring(prepared.value, expect)
	_victory_labels(prepared.value, expect)
	_supply(prepared.value, expect)
	_partisans(prepared.value, expect)
	_arrival_sequence(prepared.value, expect)
	_postures_and_boundary(prepared.value, expect)
	_rounds_and_arrivals(prepared.value, expect)


static func _fresh(seed: int = 4321) -> Dictionary:
	var prepared := Setup.prepare("tfb-ttw", "gomel-kiev", seed)
	if not prepared.ok:
		return {}
	var built := Campaign.build(prepared.value)
	return built.value if built.ok else {}


static func _unit_by_ref(game: Dictionary, ref: String) -> Dictionary:
	for raw: Variant in (game.get("units", {}) as Dictionary).values():
		if raw is Dictionary and str((raw as Dictionary).get("ref", "")) == ref:
			return raw
	return {}


static func _unit_id_by_ref(game: Dictionary, ref: String) -> String:
	for raw_id: Variant in (game.get("units", {}) as Dictionary):
		var unit: Dictionary = game.units[raw_id]
		if str(unit.get("ref", "")) == ref:
			return str(raw_id)
	return ""


static func _unit_id_by_side(game: Dictionary, side: String) -> String:
	for raw_id: Variant in (game.get("units", {}) as Dictionary):
		var unit: Dictionary = game.units[raw_id]
		if str(unit.get("side", "")) == side and str(unit.get("hex", "")) != "":
			return str(raw_id)
	return ""


static func _free_air_target(game: Dictionary, targets: Array) -> String:
	var bases: Dictionary = game.get("airBases", {}) if game.get("airBases") is Dictionary else {}
	for raw_hex: Variant in targets:
		var hex := str(raw_hex)
		var cap := 4 + int(bases.get(hex, {}).get("level", 0))
		var used := 0
		for raw_air: Variant in (game.get("aircraft", {}) as Dictionary).values():
			if raw_air is Dictionary and str((raw_air as Dictionary).get("hex", "")) == hex:
				used += 1
		if used < cap:
			return hex
	return ""


static func _block_by_channel(blocks: Array, channel: String) -> Dictionary:
	for raw: Variant in blocks:
		if raw is Dictionary and str((raw as Dictionary).get("channel", "")) == channel:
			return raw
	return {}


static func _block_by_ref(blocks: Array, ref: String) -> Dictionary:
	for raw: Variant in blocks:
		if not raw is Dictionary:
			continue
		for raw_entry: Variant in (raw as Dictionary).get("entries", []):
			if raw_entry is Dictionary and str((raw_entry as Dictionary).get("ref", "")) == ref:
				return raw
	return {}


static func _initial(game: Dictionary, expect: Callable) -> void:
	expect.call(str(game.campaignId) == "tfb-ttw/gomel-kiev"
		and str(game.scenarioId) == "06-gomel-kiev-offensive" and int(game.turn) == 1
		and str(game.date) == "1943-09-26" and str(game.activeSide) == "soviet"
		and str(game.firstSide) == "soviet" and str(game.secondSide) == "axis",
		"06 首回合从 1943-09-26 开始，苏军先手、轴心先设置")
	expect.call((game.playableHexes as Array).size() == 1330
		and (game.northwestObjectiveHexes as Array).size() == 97
		and (game.kievHexes as Array).size() == 5 and str(game.gomelHex) == "M78.83",
		"06 拼接可玩区 1,330 格、普里皮亚季河西北目标区 97 格、基辅 5 格、戈梅利 1 格")
	var nw: Dictionary = game.northwestObjectiveSet
	expect.call(nw.has("M58.67") and nw.has("M68.67") and nw.has("M63.72")
		and not nw.has("M68.68") and not nw.has("M58.52") and not nw.has("M58.83"),
		"西北目标区只取大河以西且 Bxx.33 行以北（世界行 ≥ 67），不含河南岸与河东岸")
	expect.call((game.kievHexes as Array).has("M65.58") and (game.kievHexes as Array).has("M68.57")
		and (game.kievHexes as Array).has("M66.58") and (game.kievHexes as Array).has("M67.58")
		and (game.kievHexes as Array).has("M66.57"),
		"基辅 5 个城市格投影为 M65.58 / M66.57 / M66.58 / M67.58 / M68.57")
	expect.call((game.cityControl as Dictionary).size() == 3
		and str(game.cityControl.get("M66.57", "")) == "axis"
		and str(game.cityControl.get("M68.57", "")) == "axis"
		and str(game.cityControl.get("M78.83", "")) == "axis",
		"初设控制：基辅 B4.23/B6.23 与戈梅利 D16.15 归轴心，其余基辅格未定")
	expect.call((game.units as Dictionary).size() == 284 and (game.aircraft as Dictionary).size() == 38
		and (game.airOffMap as Array).size() == 5 and (game.deadPile as Array).size() == 9
		and (game.partisanPool as Array).size() == 5 and (game.partisanDraws as Array).size() == 3
		and (game.markers as Dictionary).size() == 2,
		"06 初设 284 地面（含 3 枚面朝下游击队）/ 38 在盘飞机 / 5 图外飞机 / 9 死堆 / 5 游击队池 / 2 航司HQ标记")
	expect.call(str(_unit_by_ref(game, "Sov 1-0-1 Partisan Bde").get("hex", "")) == "M63.72"
		and (game.partisanDraws as Array).all(func(draw: Dictionary) -> bool:
			return draw.get("active", true) == false and not draw.has("activationDie")),
		"06 三枚面朝下游击队落 D1.04/D4.05/D5.04 且不掷激活骰")
	expect.call((game.airBases as Dictionary).size() == 14
		and int(game.airBases.get("M58.68", {}).get("level", 0)) == 0
		and (game.dumps as Dictionary).size() == 10
		and Campaign.dump_tokens(game, "soviet", "M74.60") == 24
		and Campaign.dump_tokens(game, "axis", "M66.77") == 8
		and (game.railheads as Array).size() == 8
		and (game.mapAWestEdge as Dictionary).size() == 18,
		"06 空军基地 14 处、初设补给堆 10 处（苏 B12.26 24T / 轴 D4.09 8T）、铁路端点 8 条、Map A 西缘 18 格")
	expect.call((game.frontPostures as Dictionary).size() == 2
		and int(game.frontPostures["Sov HQ 1st Ukr Front"].turns) == 3
		and int(game.frontPostures["Sov HQ 1st Belo Front"].turns) == 6
		and str(_unit_by_ref(game, "Sov HQ 1st Ukr Front").get("posture", "")) == "offensive"
		and int(_unit_by_ref(game, "Sov HQ 1st Ukr Front").get("turnsInPosture", 0)) == 3,
		"06 开局 1st Ukrainian 进攻姿态第 3 回合、1st Belorussian 第 6 回合")
	var barrage: Dictionary = game.frontBarrage
	expect.call(str(barrage["1st-ukrainian"].status) == "ready"
		and str(barrage["1st-belorussian"].status) == "track"
		and int(barrage["1st-belorussian"].readyTurn) == 6
		and int(game.reserve.soviet) == 6 and int(game.reserve.axis) == 5
		and int(game.railCap.soviet) == 2 and int(game.railCap.axis) == 3,
		"06 方面军弹幕 1st Ukrainian Ready / 1st Belorussian 第 6 格，Reserve 6/5，Rail Cap 2/3")
	var markers: Array = (game.markers as Dictionary).values()
	var army_hexes := []
	for raw: Variant in markers:
		var row: Dictionary = raw
		army_hexes.append("%s:%s@%s" % [str(row.get("mapGroup", "")), str(row.get("army", "")),
			str(row.get("hex", ""))])
	expect.call(army_hexes.has("third-winter:2nd@M79.53") and army_hexes.has("tfb:16th@M81.77"),
		"2nd / 16th Air Army HQ 标记分别落第三冬 B17.19 与 TFB D19.09")
	expect.call((game.kgMarkers as Array).size() == 2 and str(game.kgMarkers[0].name) == "Von Sauc (TFB)"
		and str(game.kgMarkers[1].group) == "third-winter",
		"06 KG 标记 Von Sauc 归 TFB、Vorman 归第三冬")
	expect.call(int(game.victory.sovietVP) == 2 and int(game.victory.axisVP) == 1
		and int(game.victory.netVP) == 1 and str(game.victory.result) == "axis"
		and int(game.victory.facts.eligibleAxisPanzerUnitsDead) == 4
		and not bool(game.victory.facts.noSovietsInNorthwestObjective),
		"06 开局计分：苏军死堆 4 装甲师 2 VP、轴心戈梅利 1 VP；D1.04 游击队位于西北目标区故轴心不得该 VP")
	expect.call((game.reinforcementGroups as Array).size() == 14,
		"06 专属增援/撤编表共 14 组随联动初设载入")


static func _rules(_game: Dictionary, expect: Callable) -> void:
	expect.call(GomelKiev.parse_world("m58.67") == [58, 67] and GomelKiev.parse_world("bad").is_empty()
		and GomelKiev.make_world(58, 67) == "M58.67"
		and GomelKiev.printed_group("A") == "third-winter" and GomelKiev.printed_group("D") == "tfb"
		and GomelKiev.printed_group("x") == "",
		"06 世界格/印刷分图换算工具可用")
	expect.call(GomelKiev.odd_date("1943-09-29") and GomelKiev.odd_date("1943-10-05")
		and not GomelKiev.odd_date("1943-09-26") and not GomelKiev.odd_date("bad"),
		"06 游击队只在奇数日期回合可激活")
	expect.call(GomelKiev.axis_panzer_division_unit({"ref": "Ge 4.Pz II-35 Pz Bn", "side": "axis",
			"formation": "4 Pz Div"})
		and GomelKiev.axis_panzer_division_unit({"ref": "Ge 9.Pz II-9 Pz Bn", "side": "axis"})
		and not GomelKiev.axis_panzer_division_unit({"ref": "Ge 20.PG 120 Aufk Bn", "side": "axis",
			"formation": "20 PG Div"})
		and not GomelKiev.axis_panzer_division_unit({"ref": "Ge 8.Pz 80 Arty Rgt", "side": "axis",
			"formation": "8 Pz Div"})
		and not GomelKiev.axis_panzer_division_unit({"ref": "Ge 8.Pz Truck", "side": "axis",
			"formation": "8 Pz Div"})
		and not GomelKiev.axis_panzer_division_unit({"ref": "Sov 1.Gd Tk 15 Gd Tk Bde", "side": "soviet"}),
		"06 死堆装甲师计数排除 20 PG、炮兵、Organic Truck 与苏军单位")
	var dead := [
		{"ref": "Ge 4.Pz II-35 Pz Bn", "side": "axis", "formation": "4 Pz Div"},
		{"ref": "Ge 5.Pz I-31 Pz Bn", "side": "axis", "formation": "5 Pz Div"},
		{"ref": "Ge 20.PG 120 Aufk Bn", "side": "axis", "formation": "20 PG Div"},
		{"ref": "Ge 8.Pz 80 Arty Rgt", "side": "axis", "formation": "8 Pz Div"},
		{"ref": "Ge 12.Pz I-29 Pz Bn", "side": "axis", "formation": "12 Pz Div"},
	]
	expect.call(GomelKiev.dead_pile_panzer_count(dead) == 3,
		"06 死堆 5 条中仅 3 条计入装甲师口径")
	var g := _fresh()
	expect.call(GomelKiev.dead_pile_panzer_count(g.deadPile) == 4
		and str(_unit_by_ref(g, "Sov 1-0-1 Partisan Bde").hex) == "M63.72"
		and GomelKiev.northwest_has_soviet(g),
		"06 初设死堆计入 4 个轴心装甲师单位；D1.04 游击队使西北目标区有苏军")


static func _scoring(prepared: Dictionary, expect: Callable) -> void:
	# 游击队离开目标区后，轴心获得西北目标区 1 VP
	var g: Dictionary = _fresh()
	var partisan_id := _unit_id_by_ref(g, "Sov 1-0-1 Partisan Bde")
	var moved := Campaign.move_unit(g, partisan_id, "M68.68")
	expect.call(moved.ok and bool(g.victory.facts.noSovietsInNorthwestObjective)
		and int(g.victory.axisVP) == 2 and int(g.victory.netVP) == 0
		and str(g.victory.result) == "axis",
		"游击队移出西北目标区后轴心增至 2 VP、净分 0")
	Campaign.move_unit(g, partisan_id, "M63.72")
	expect.call(not bool(g.victory.facts.noSovietsInNorthwestObjective) and int(g.victory.axisVP) == 1,
		"游击队回到 M63.72 后轴心失去西北目标区 VP")
	# 基辅全部 5 格：最后通过者得 2 VP
	for printed: String in ["B3.24", "B4.23", "B4.24", "B5.24", "B6.23"]:
		var set: Dictionary = Campaign.set_hex_control_printed(g, "third-winter", printed, "soviet")
		expect.call(set.ok, "基辅格 %s 可设为苏军控制" % printed)
	expect.call(str(g.victory.facts.allFiveKievHexesControlledBy) == "soviet"
		and int(g.victory.sovietVP) == 4 and int(g.victory.netVP) == 3
		and str(g.victory.result) == "draw",
		"苏军控制基辅全部 5 格得 2 VP，与戈梅利 1 VP 抵消后净分 3 平局")
	Campaign.set_hex_control_printed(g, "third-winter", "B3.24", "axis")
	expect.call(str(g.victory.facts.allFiveKievHexesControlledBy) == ""
		and int(g.victory.sovietVP) == 2,
		"基辅一格被轴心占去后苏军失去全部 5 格 VP")
	for printed: String in ["B3.24", "B4.23", "B4.24", "B5.24", "B6.23"]:
		Campaign.set_hex_control_printed(g, "third-winter", printed, "axis")
	expect.call(str(g.victory.facts.allFiveKievHexesControlledBy) == "axis"
		and int(g.victory.axisVP) == 3 and int(g.victory.netVP) == -1,
		"轴心控制基辅全部 5 格得 2 VP，并保留戈梅利 1 VP")
	var bad_hex := Campaign.set_hex_control(g, "M1.1", "soviet")
	var bad_side := Campaign.set_hex_control(g, "M70.60", "neutral")
	expect.call(not bad_hex.ok and str(bad_hex.get("errorCode", "")) == "link:06-hex"
		and not bad_side.ok and str(bad_side.get("errorCode", "")) == "link:06-control",
		"06 设控制拒绝图外格与非法阵营")
	# 戈梅利：最后通过者得 1 VP
	var g2: Dictionary = _fresh()
	var sov_id := _unit_id_by_side(g2, "soviet")
	var axis_id := _unit_id_by_ref(g2, "Ge 217 Inf Div")
	var to_gomel := Campaign.move_unit(g2, sov_id, "M78.83")
	expect.call(to_gomel.ok and str(g2.cityControl.get("M78.83", "")) == "soviet"
		and int(g2.victory.sovietVP) == 3 and int(g2.victory.axisVP) == 0,
		"苏军进入戈梅利后苏军得 1 VP 且轴心失去戈梅利 VP")
	Campaign.move_unit(g2, sov_id, "M70.60")
	expect.call(str(g2.cityControl.get("M78.83", "")) == "soviet",
		"戈梅利控制按最后通过者保留，不因离格清零")
	var back := Campaign.move_unit(g2, axis_id, "M78.83")
	expect.call(back.ok and str(g2.cityControl.get("M78.83", "")) == "axis"
		and int(g2.victory.sovietVP) == 2 and int(g2.victory.axisVP) == 1,
		"轴心重新进入戈梅利夺回控制与 1 VP")
	# 死堆 VP
	var g3: Dictionary = _fresh()
	var add_one := Campaign.record_dead(g3, "Ge 9.Pz II-9 Pz Bn", "axis", "9 Pz Div")
	expect.call(add_one.ok and int(add_one.value) == 5 and int(g3.victory.sovietVP) == 2,
		"第 5 个装甲师单位进死堆仍为 2 VP（每 2 个 1 VP）")
	var add_two := Campaign.record_dead(g3, "Ge Das Reich II-2 Pz Bn", "axis", "Das Reich Pz Div")
	expect.call(add_two.ok and int(add_two.value) == 6 and int(g3.victory.sovietVP) == 3,
		"第 6 个装甲师单位进死堆后苏军得第 3 个 VP")
	Campaign.record_dead(g3, "Ge 20.PG 120 Aufk Bn", "axis", "20 PG Div")
	Campaign.record_dead(g3, "Ge 8.Pz 80 Arty Rgt", "axis", "8 Pz Div")
	Campaign.record_dead(g3, "Ge 8.Pz Truck", "axis", "8 Pz Div")
	expect.call(int(g3.victory.facts.eligibleAxisPanzerUnitsDead) == 6
		and int(g3.victory.sovietVP) == 3,
		"20 PG、炮兵与 Organic Truck 不进装甲师死堆 VP 口径")
	var empty_dead := Campaign.record_dead(g3, "", "axis")
	expect.call(not empty_dead.ok and str(empty_dead.get("errorCode", "")) == "link:06-dead",
		"死堆记录拒绝空单位名")
	# 西缘离场 VP（每 8 战斗 step 1 VP）
	var g4: Dictionary = _fresh()
	var bad_steps := Campaign.record_exit(g4, 0, "M58.60")
	var bad_edge := Campaign.record_exit(g4, 8, "M70.60")
	expect.call(not bad_steps.ok and str(bad_steps.get("errorCode", "")) == "link:06-exit"
		and not bad_edge.ok and str(bad_edge.get("errorCode", "")) == "link:06-exit-edge",
		"06 西缘离场拒绝 0 step 与非西缘格")
	var first_exit := Campaign.record_exit(g4, 7, "M58.60")
	expect.call(first_exit.ok and int(g4.exitCombatSteps) == 7 and int(g4.victory.sovietVP) == 2,
		"7 个战斗 step 离场尚不足 8 step 不给 VP")
	var second_exit := Campaign.record_exit(g4, 1, "M58.60")
	expect.call(second_exit.ok and int(g4.exitCombatSteps) == 8 and int(g4.victory.sovietVP) == 3
		and (g4.exitLog as Array).size() == 2,
		"凑满 8 个战斗 step 离场后苏军得 1 VP")


static func _victory_labels(prepared: Dictionary, expect: Callable) -> void:
	var kiev_printed := ["B3.24", "B4.23", "B4.24", "B5.24", "B6.23"]
	var g_axis := _fresh()
	var axis_out := Campaign.finalize_victory(g_axis)
	expect.call(bool(g_axis.over) and str(axis_out.winner) == "axis"
		and str(axis_out.level) == "victory" and str(axis_out.label) == "2 or less"
		and int(axis_out.netVP) == 1,
		"06 终局轴心胜：winner=axis / level=victory / label=2 or less")
	var g_draw := _fresh()
	for printed: String in kiev_printed:
		Campaign.set_hex_control_printed(g_draw, "third-winter", printed, "soviet")
	var draw_out := Campaign.finalize_victory(g_draw)
	expect.call(bool(g_draw.over) and int(draw_out.netVP) == 3 and str(draw_out.result) == "draw"
		and str(draw_out.winner) == "draw" and str(draw_out.level) == "draw" and str(draw_out.label) == "3",
		"06 终局平局：净分 3，winner=draw / level=draw / label=3")
	var g_tac := _fresh()
	for printed: String in kiev_printed:
		Campaign.set_hex_control_printed(g_tac, "third-winter", printed, "soviet")
	Campaign.record_dead(g_tac, "Ge 9.Pz II-9 Pz Bn", "axis", "9 Pz Div")
	Campaign.record_dead(g_tac, "Ge 10.Pz II-10 Pz Bn", "axis", "10 Pz Div")
	var tac_out := Campaign.finalize_victory(g_tac)
	expect.call(bool(g_tac.over) and int(tac_out.netVP) == 4 and str(tac_out.result) == "soviet-tactical"
		and str(tac_out.winner) == "soviet" and str(tac_out.level) == "tactical" and str(tac_out.label) == "4-5",
		"06 终局苏军战术胜利：净分 4，winner=soviet / level=tactical / label=4-5")
	var g_dec := _fresh()
	for printed: String in kiev_printed:
		Campaign.set_hex_control_printed(g_dec, "third-winter", printed, "soviet")
	var extra_panzer := [
		["Ge 9.Pz II-9 Pz Bn", "9 Pz Div"], ["Ge 10.Pz II-10 Pz Bn", "10 Pz Div"],
		["Ge 16.Pz II-16 Pz Bn", "16 Pz Div"], ["Ge 19.Pz II-19 Pz Bn", "19 Pz Div"],
		["Ge 23.Pz II-23 Pz Bn", "23 Pz Div"], ["Ge 24.Pz II-24 Pz Bn", "24 Pz Div"],
	]
	for pair: Array in extra_panzer:
		Campaign.record_dead(g_dec, str(pair[0]), "axis", str(pair[1]))
	var dec_out := Campaign.finalize_victory(g_dec)
	expect.call(bool(g_dec.over) and int(dec_out.netVP) == 6 and str(dec_out.result) == "soviet-decisive"
		and str(dec_out.winner) == "soviet" and str(dec_out.level) == "decisive" and str(dec_out.label) == "6+",
		"06 终局苏军决定性胜利：净分 6，winner=soviet / level=decisive / label=6+")


static func _supply(prepared: Dictionary, expect: Callable) -> void:
	var g := _fresh()
	expect.call(not Campaign.roll_supply(g, "other", {}).ok
		and str(Campaign.roll_supply(g, "soviet", {"third-winter": 5}).get("errorCode", "")) == "link:06-supply-die"
		and str(Campaign.roll_supply(g, "soviet", {"third-winter": 7, "tfb": 4}).get("errorCode", "")) == "link:06-supply-die",
		"06 补给骰拒绝非法阵营、缺骰与越界骰点")
	var ukr_before := Campaign.dump_tokens(g, "soviet", "M78.62")
	var belo_before := Campaign.dump_tokens(g, "soviet", "M77.70")
	var sov := Campaign.roll_supply(g, "soviet", {"third-winter": 5, "tfb": 4})
	expect.call(sov.ok and int(sov.value.sp) == 2 and (sov.value.deposits as Array).size() == 2
		and str(sov.value.deposits[0].frontHq) == "Sov HQ 1st Ukr Front"
		and str(sov.value.deposits[0].hex) == "M78.62"
		and Campaign.dump_tokens(g, "soviet", "M78.62") == ukr_before + 4
		and Campaign.dump_tokens(g, "soviet", "M77.70") == belo_before + 4,
		"苏军两图组各掷 1 骰分别除 3 向下取整（5→1、4→1），SP 各送本组方面军 HQ")
	var dup := Campaign.roll_supply(g, "soviet", {"third-winter": 6, "tfb": 6})
	expect.call(not dup.ok and str(dup.get("errorCode", "")) == "link:06-supply-done",
		"同回合同方补给骰只结算一次")
	var no_dest := Campaign.roll_supply(g, "axis", {"third-winter": 5, "tfb": 6})
	var bad_dest := Campaign.roll_supply(g, "axis", {"third-winter": 5, "tfb": 6}, "M70.60")
	expect.call(not no_dest.ok and str(no_dest.get("errorCode", "")) == "link:06-supply-dest"
		and not bad_dest.ok and str(bad_dest.get("errorCode", "")) == "link:06-supply-dest",
		"轴心补给骰必须指定 HQ、基辅或戈梅利落点")
	var gomel_before := Campaign.dump_tokens(g, "axis", "M78.83")
	var axis := Campaign.roll_supply(g, "axis", {"third-winter": 5, "tfb": 6}, "M78.83")
	expect.call(axis.ok and int(axis.value.sp) == 2
		and Campaign.dump_tokens(g, "axis", "M78.83") == gomel_before + 8
		and int(axis.value.dice["third-winter"]) + int(axis.value.dice["tfb"]) == 11,
		"轴心两图组各 1 骰合计 11 除 4 得 2 SP 送戈梅利（+8 运输点）")
	var g2 := _fresh()
	var axis_hq := Campaign.roll_supply(g2, "axis", {"third-winter": 4, "tfb": 4}, "M67.69")
	expect.call(axis_hq.ok and int(axis_hq.value.sp) == 2
		and Campaign.dump_tokens(g2, "axis", "M67.69") == 8,
		"轴心补给 SP 可落轴心 HQ 所在格（Ge HQ 42 Corps M67.69）")


static func _partisans(prepared: Dictionary, expect: Callable) -> void:
	var weather_cb := func(s: Dictionary, d: String) -> Dictionary:
		return Setup.next_weather(s, d)
	var g := _fresh()
	expect.call(not Campaign.partisan_activation_allowed(g)
		and str(Campaign.activate_partisan(g).get("errorCode", "")) == "link:06-partisan",
		"06 首回合 26 Sep 为偶数日期，不能激活游击队")
	var first_end := Campaign.end_player_turn(g)
	expect.call(first_end.ok, "06 苏方结束首回合轮到轴心")
	var advanced := Campaign.end_player_turn(g, weather_cb)
	expect.call(advanced.ok and int(advanced.value.turn) == 2 and str(advanced.value.date) == "1943-09-29"
		and str(advanced.value.activeSide) == "soviet" and int(g.turn) == 1,
		"天气回调成功进入 1943-09-29 第 2 回合并保留原状态")
	var cur: Dictionary = advanced.value
	var draws: Array = cur.partisanDraws
	var first_id := str(draws[0].get("unitId", ""))
	var second_id := str(draws[1].get("unitId", ""))
	var third_id := str(draws[2].get("unitId", ""))
	expect.call(Campaign.partisan_activation_allowed(cur)
		and first_id != "" and second_id != "" and third_id != ""
		and bool(cur.units[first_id].active) == false
		and str(cur.units[first_id].hex) == str(draws[0].get("hex", "")),
		"06 奇数日期 29 Sep 回合允许翻开在盘未激活游击队（3 枚初设 id 可定位）")
	var bad_unit := Campaign.activate_partisan(cur, "No Such Partisan")
	var by_ref := Campaign.activate_partisan(cur, "Sov 3-1-1 Partisan Bde")
	var bad_hex_arg := Campaign.activate_partisan(cur, "M70.60")
	expect.call(not bad_unit.ok and str(bad_unit.get("errorCode", "")) == "link:06-partisan-unit"
		and not by_ref.ok and str(by_ref.get("errorCode", "")) == "link:06-partisan-unit"
		and not bad_hex_arg.ok and str(bad_hex_arg.get("errorCode", "")) == "link:06-partisan-unit"
		and (cur.partisanPool as Array).size() == 5 and not bool(cur.partisanActivatedThisTurn)
		and bool(cur.units[first_id].active) == false and (cur.units as Dictionary).size() == 284,
		"06 游击队激活只认在盘未激活 unitId，拒绝池名/不存在 id，且不扣留池不增删算子")
	var active := Campaign.activate_partisan(cur, first_id)
	expect.call(active.ok and str(active.value.unitId) == first_id
		and str(active.value.ref) == str(draws[0].get("item", ""))
		and str(active.value.hex) == str(draws[0].get("hex", ""))
		and bool(cur.partisanActivatedThisTurn) and (cur.partisanPool as Array).size() == 5
		and (cur.units as Dictionary).size() == 284
		and bool(cur.units[first_id].active) and str(cur.units[first_id].mode) == "combat"
		and str(cur.units[first_id].hex) == str(draws[0].get("hex", "")),
		"06 29 Sep 翻开第 1 枚在盘游击队：原地 active/combat，留池仍为 5，单位总数不变")
	var again := Campaign.activate_partisan(cur, second_id)
	expect.call(not again.ok and str(again.get("errorCode", "")) == "link:06-partisan"
		and bool(cur.units[second_id].active) == false and (cur.partisanPool as Array).size() == 5,
		"06 同一回合不得翻开第 2 枚游击队")
	# 推进到 1943-10-01（日期 1 为奇数）：新回合可再翻开 1 枚；再到 1943-10-05（奇数）
	Campaign.end_player_turn(cur)
	cur = Campaign.end_player_turn(cur, weather_cb).value
	expect.call(str(cur.date) == "1943-10-01" and Campaign.partisan_activation_allowed(cur)
		and not bool(cur.partisanActivatedThisTurn),
		"06 1943-10-01 为奇数日期，新回合可再翻开游击队")
	var second := Campaign.activate_partisan(cur)
	expect.call(second.ok and str(second.value.unitId) == second_id
		and bool(cur.units[second_id].active) and (cur.partisanPool as Array).size() == 5
		and (cur.units as Dictionary).size() == 284
		and bool(cur.units[third_id].active) == false,
		"06 1943-10-01 未指定时翻开剩余在盘游击队中排序最前的一枚")
	Campaign.end_player_turn(cur)
	cur = Campaign.end_player_turn(cur, weather_cb).value
	expect.call(str(cur.date) == "1943-10-05" and Campaign.partisan_activation_allowed(cur),
		"06 1943-10-05 为奇数日期，尚有第 3 枚面朝下在盘游击队可翻开")
	var third := Campaign.activate_partisan(cur, third_id)
	expect.call(third.ok and bool(cur.units[third_id].active)
		and (cur.partisanPool as Array).size() == 5 and (cur.units as Dictionary).size() == 284,
		"06 1943-10-05 翻开第 3 枚游击队，全部 3 枚面朝上后留池 5 枚不动")
	# 1943-10-08 为偶数日期；继续到 1943-10-19（奇数）验证翻完后不再从留池补/生成游击队
	Campaign.end_player_turn(cur)
	cur = Campaign.end_player_turn(cur, weather_cb).value
	expect.call(str(cur.date) == "1943-10-08" and not Campaign.partisan_activation_allowed(cur)
		and not Campaign.activate_partisan(cur).ok,
		"06 1943-10-08 为偶数日期，不可激活游击队")
	for _i in range(3):
		Campaign.end_player_turn(cur)
		cur = Campaign.end_player_turn(cur, weather_cb).value
	expect.call(str(cur.date) == "1943-10-19" and GomelKiev.odd_date(str(cur.date))
		and not Campaign.partisan_activation_allowed(cur) and not Campaign.activate_partisan(cur).ok
		and (cur.partisanPool as Array).size() == 5 and (cur.units as Dictionary).size() == 284,
		"06 1943-10-19 奇数日期但 3 枚游击队均已激活：不得从留池生成新游击队")


static func _arrival_sequence(prepared: Dictionary, expect: Callable) -> void:
	var weather_cb := func(s: Dictionary, d: String) -> Dictionary:
		return Setup.next_weather(s, d)
	var g := _fresh()
	for _i in range(3):
		Campaign.end_player_turn(g)
		g = Campaign.end_player_turn(g, weather_cb).value
	expect.call(str(g.date) == "1943-10-05", "06 到达序号用例推进至 1943-10-05")
	var block5 := _block_by_ref(Campaign.arrival_blocks(g), "Sov 237 Rifle Div")
	var placed5 := Campaign.settle_arrivals(g, str(block5.get("key", "")), {"hex": "M78.62"}) \
		if not block5.is_empty() else {"ok": false}
	var id5 := _unit_id_by_ref(g, "Sov 237 Rifle Div")
	expect.call(placed5.ok and id5 != "" and (g.units as Dictionary).size() == 285
		and int(g.get("arrivalSeq", 0)) == 1,
		"06 1943-10-05 到达 Sov 237 Rifle Div 落 1 Ukr Front HQ 并分配单调到达序号 1")
	for _i in range(5):
		Campaign.end_player_turn(g)
		g = Campaign.end_player_turn(g, weather_cb).value
	expect.call(str(g.date) == "1943-10-22" and _unit_id_by_ref(g, "Sov 6 Gd AT Bde") == ""
		and (g.units as Dictionary).size() == 284,
		"06 1943-10-22 撤编 Sov 6 Gd AT Bde 后在盘单位回落至 284")
	Campaign.end_player_turn(g)
	g = Campaign.end_player_turn(g, weather_cb).value
	expect.call(str(g.date) == "1943-10-26", "06 到达序号用例推进至 1943-10-26")
	var block26 := _block_by_ref(Campaign.arrival_blocks(g), "Sov 5 Gd Katy Div")
	var placed26 := Campaign.settle_arrivals(g, str(block26.get("key", "")), {"hex": "M77.70"}) \
		if not block26.is_empty() else {"ok": false}
	var id26 := _unit_id_by_ref(g, "Sov 5 Gd Katy Div")
	var kept5 := _unit_by_ref(g, "Sov 237 Rifle Div")
	expect.call(placed26.ok and id26 != "" and id26 != id5 and kept5.get("hex", "") == "M78.62"
		and (g.units as Dictionary).size() == 285 and int(g.get("arrivalSeq", 0)) == 2,
		"06 1943-10-26 到达 Sov 5 Gd Katy Div 用新序号 2，不覆盖 10-05 的 Sov 237 Rifle Div")


static func _postures_and_boundary(prepared: Dictionary, expect: Callable) -> void:
	var g := _fresh()
	var unknown := Campaign.set_front_posture(g, "No Such Front", "regrouping")
	var invalid := Campaign.set_front_posture(g, "Sov HQ 1st Ukr Front", "defensive")
	expect.call(not unknown.ok and not invalid.ok
		and str(invalid.get("errorCode", "")) == "link:06-front-posture",
		"06 方面军姿态只接受 regrouping/offensive 且必须为 06 方面军")
	var regroup := Campaign.set_front_posture(g, "Sov HQ 1st Ukr Front", "regrouping")
	expect.call(regroup.ok and int(regroup.value.turns) == 0
		and int(g.frontPostures["Sov HQ 1st Ukr Front"].turns) == 0
		and str(_unit_by_ref(g, "Sov HQ 1st Ukr Front").posture) == "regrouping"
		and int(_unit_by_ref(g, "Sov HQ 1st Ukr Front").turnsInPosture) == 0,
		"06 方面军改姿态后姿态计时清零并同步到 HQ 单位")
	var same := Campaign.set_front_posture(g, "Sov HQ 1st Ukr Front", "regrouping")
	expect.call(same.ok and int(same.value.turns) == 0,
		"06 保持同一姿态不清零也不改变计时")
	# 南移上限 4 格
	var b := _fresh()
	expect.call(Campaign.shift_front_boundary_south(b, 3).ok and int(b.frontBoundaryShiftSouth) == 3
		and not Campaign.shift_front_boundary_south(b, 2).ok and int(b.frontBoundaryShiftSouth) == 3
		and Campaign.shift_front_boundary_south(b, 1).ok and int(b.frontBoundaryShiftSouth) == 4
		and not Campaign.shift_front_boundary_south(b, 1).ok,
		"06 方面军分界全程最多南移 4 格，超限失败且不计入")
	expect.call(not Campaign.shift_front_boundary_south(b, 0).ok,
		"06 分界南移须为正整数格")


static func _rounds_and_arrivals(prepared: Dictionary, expect: Callable) -> void:
	var weather_cb := func(s: Dictionary, d: String) -> Dictionary:
		return Setup.next_weather(s, d)
	# 无回调/回调失败不推进
	var w := _fresh()
	var half := Campaign.end_player_turn(w)
	expect.call(half.ok and str(w.activeSide) == "axis", "06 先手苏方结束后轮到轴心")
	var missing := Campaign.end_player_turn(w)
	expect.call(not missing.ok and str(missing.get("errorCode", "")) == "link:06-weather-callback"
		and str(w.activeSide) == "axis" and int(w.turn) == 1 and str(w.date) == "1943-09-26",
		"06 轴心结束回合无天气回调时拒绝推进且状态不变")
	var failing := func(_s: Dictionary, _d: String) -> Dictionary:
		return {"ok": false, "errorCode": "probe:weather", "errorMessage": "fail"}
	var failed := Campaign.end_player_turn(w, failing)
	expect.call(not failed.ok and str(failed.get("errorCode", "")) == "probe:weather"
		and str(w.activeSide) == "axis" and int(w.turn) == 1 and str(w.date) == "1943-09-26",
		"06 天气回调失败不推进回合、不消耗当前后手")
	# 第 1 回合弹幕、补员与完整推进
	var cur := _fresh()
	expect.call(str(Campaign.front_barrage_state(cur)["1st-belorussian"].status) == "track"
		and not Campaign.use_front_barrage(cur, "1st-belorussian").ok
		and str(Campaign.use_front_barrage(cur, "no-such").get("errorCode", "")) == "link:06-barrage-front",
		"06 1st Belorussian 弹幕尚未就绪时不能使用，未知方面军标记被拒")
	var used := Campaign.use_front_barrage(cur, "1st-ukrainian")
	expect.call(used.ok and int(used.value.readyTurn) == 10
		and str(Campaign.front_barrage_state(cur)["1st-ukrainian"].status) == "track"
		and not Campaign.use_front_barrage(cur, "1st-ukrainian").ok,
		"06 1st Ukrainian 首回合 Ready 使用后进 Track，9 回合后（第 10 回合）再就绪")
	expect.call(Campaign.variable_replacement_due(cur, "soviet")
		and not Campaign.variable_replacement_due(cur, "axis")
		and not Campaign.special_replacement_due(cur)
		and not Campaign.roll_special_replacement(cur, [3, 4]).ok,
		"06 首回合苏军每回合可变补员生效，轴心第 2 回合起每两回合，特殊补员不在 26 Sep")
	expect.call(not Campaign.special_replacement_due(cur)
		and str(Campaign.roll_special_replacement(cur, [3, 4]).get("errorCode", "")) == "link:06-special-repl-date",
		"06 非特殊补员日期拒绝掷特殊补员骰")
	# 首回合到达（苏方）
	var sblk := Campaign.arrival_blocks(cur)
	expect.call(sblk.size() == 2
		and not _block_by_channel(sblk, "1 Ukr Front HQ").is_empty()
		and not _block_by_channel(sblk, "1 Belo Front HQ").is_empty()
		and (Campaign.arrival_blocks(cur, "axis") as Array).size() == 1,
		"06 1943-09-26 苏方两个方面军 HQ 到达块、轴心一个第三冬到达块")
	var ukr_block := _block_by_channel(sblk, "1 Ukr Front HQ")
	expect.call(str(ukr_block.entries[0].ref) == "Sov 193 Rifle Div" and str(ukr_block.entries[0].kind) == "ground"
		and Campaign.arrival_targets(cur, str(ukr_block.key), 0) == ["M78.62"],
		"06 1 Ukr Front HQ 到达块只允许落 1st Ukrainian 方面军 HQ 当前格 M78.62")
	var wrong_hq := Campaign.settle_arrivals(cur, str(ukr_block.key), {"hex": "M77.70"})
	expect.call(not wrong_hq.ok and str(wrong_hq.get("errorCode", "")) == "link:06-arrival-hex"
		and (cur.units as Dictionary).size() == 284
		and not (cur.arrivalLog as Dictionary).has(str(ukr_block.key)),
		"06 到达落错方面军 HQ 被拒，不落算子不记到达日志")
	var placed_ukr := Campaign.settle_arrivals(cur, str(ukr_block.key), {"hex": "M78.62"})
	var new_ukr: Dictionary = cur.units.get(str(placed_ukr.value.placed[0].id), {}) if placed_ukr.ok else {}
	expect.call(placed_ukr.ok and (cur.units as Dictionary).size() == 285
		and str(new_ukr.ref) == "Sov 193 Rifle Div" and str(new_ukr.hex) == "M78.62"
		and str(new_ukr.mapGroup) == "third-winter" and bool(new_ukr.get("definitionMissing", false))
		and (cur.arrivalLog as Dictionary).has(str(ukr_block.key)),
		"06 1 Ukr 到达可落 1st Ukrainian HQ 所在格；缺本地定义的 Sov 193 Rifle Div 以占位算子落盘并标记")
	expect.call(not Campaign.settle_arrivals(cur, str(ukr_block.key), {"hex": "M78.62"}).ok,
		"06 已结算到达块不能重复结算")
	var belo_block := _block_by_channel(sblk, "1 Belo Front HQ")
	var placed_belo := Campaign.settle_arrivals(cur, str(belo_block.key), {"hex": "M77.70"})
	var new_belo: Dictionary = cur.units.get(str(placed_belo.value.placed[0].id), {}) if placed_belo.ok else {}
	expect.call(placed_belo.ok and (cur.units as Dictionary).size() == 286
		and str(new_belo.ref) == "Sov 65 Tk Bn" and not bool(new_belo.get("definitionMissing", false)),
		"06 1 Belo Front HQ 到达落 1st Belorussian HQ 格且 Sov 65 Tk Bn 有本地定义")
	# 推进到轴心首回合到达
	Campaign.end_player_turn(cur)
	var ablks := Campaign.arrival_blocks(cur)
	expect.call(ablks.size() == 1
		and str(ablks[0].channel) == "Third Winter Corps HQ or west edge of Map A"
		and (ablks[0].entries as Array).size() == 2
		and str(ablks[0].entries[0].kind) == "ground" and str(ablks[0].entries[1].kind) == "sp",
		"06 轴心 26 Sep 到达块含 1 个地面单位与 1 SP")
	var axis_targets := Campaign.arrival_targets(cur, str(ablks[0].key), 0)
	expect.call(axis_targets.has("M58.68") and axis_targets.has("M67.69")
		and axis_targets.size() >= 19 and not axis_targets.has("M78.83"),
		"06 第三冬到达块可落 Map A 西缘 A58.18–A58.35 或第三冬轴心军级 HQ 格")
	expect.call(not GomelKiev.arrival_hex_allowed(cur, str(ablks[0].channel), "M58.68", "air"),
		"06 第三冬地图轴心到达渠道不收飞机")
	var bad_axis_hex := Campaign.settle_arrivals(cur, str(ablks[0].key), {"hex": "M78.83"})
	expect.call(not bad_axis_hex.ok and str(bad_axis_hex.get("errorCode", "")) == "link:06-arrival-hex"
		and (cur.units as Dictionary).size() == 286 and Campaign.dump_tokens(cur, "axis", "M78.83") == 4,
		"06 第三冬到达落到非西缘/非军部格被拒")
	var placed_axis := Campaign.settle_arrivals(cur, str(ablks[0].key), {"hex": "M58.68"})
	var new_axis_id := ""
	if placed_axis.ok:
		for row: Variant in placed_axis.value.placed:
			if row is Dictionary and str((row as Dictionary).get("kind", "")) == "ground":
				new_axis_id = str(row.id)
	var new_axis: Dictionary = cur.units.get(new_axis_id, {})
	expect.call(placed_axis.ok and (cur.units as Dictionary).size() == 287
		and str(new_axis.ref) == "Ge 2.Pz II-3 Pz Bn" and str(new_axis.hex) == "M58.68"
		and bool(new_axis.get("definitionMissing", false))
		and Campaign.dump_tokens(cur, "axis", "M58.68") == 4
		and (placed_axis.value.placed as Array).size() == 2,
		"06 第三冬到达落 Map A 西缘 M58.68：缺定义 Ge 2.Pz II-3 Pz Bn 占位落盘，同时 +4 运输点")
	expect.call(not Campaign.settle_arrivals(cur, str(ablks[0].key), {"hex": "M58.68"}).ok,
		"06 第三冬到达块结算后不可重复")
	# 第 2 回合开始天气与姿态计时
	var adv2 := Campaign.end_player_turn(cur, weather_cb)
	expect.call(adv2.ok and int(adv2.value.turn) == 2 and str(adv2.value.date) == "1943-09-29"
		and str(adv2.value.activeSide) == "soviet"
		and (adv2.value.weatherRolls as Array).size() > 0
		and (adv2.value.weatherByGroup as Dictionary).has("third-winter")
		and (adv2.value.weatherByGroup as Dictionary).has("tfb")
		and int(adv2.value.frontPostures["Sov HQ 1st Ukr Front"].turns) == 4
		and int(adv2.value.frontPostures["Sov HQ 1st Belo Front"].turns) == 7
		and int(_unit_by_ref(adv2.value, "Sov HQ 1st Ukr Front").turnsInPosture) == 4,
		"06 进入 1943-09-29 第 2 回合：掷两图组天气并推进方面军姿态计时 +1")
	cur = adv2.value
	# 推进到第 13 回合，逐项检查日期、补员、弹幕、到达、撤编与终局
	for turn in range(2, 13):
		Campaign.end_player_turn(cur)
		var advanced := Campaign.end_player_turn(cur, weather_cb)
		expect.call(advanced.ok, "06 第 %d 回合可推进到第 %d 回合" % [turn, turn + 1])
		if not advanced.ok:
			return
		cur = advanced.value
		var nt := turn + 1
		expect.call(int(cur.turn) == nt and str(cur.date) == DATES[nt - 1]
			and str(cur.activeSide) == "soviet" and not bool(cur.over),
			"06 第 %d 回合为 %s，苏军先手" % [nt, DATES[nt - 1]])
		if nt == 3:
			expect.call(Campaign.partisan_activation_allowed(cur)
				and not Campaign.variable_replacement_due(cur, "axis"),
				"06 1943-10-01 为奇数日期可激活游击队，轴心可变补员未到期")
			var blocks3 := Campaign.arrival_blocks(cur)
			var air_block := _block_by_channel(blocks3, "Any Soviet Air Base")
			expect.call(not air_block.is_empty() and str(air_block.entries[0].ref) == "Sov Yak.7b"
				and str(air_block.entries[0].kind) == "air",
				"06 1943-10-01 任一苏军空军基地到达块：缺定义的 Sov Yak.7b 仍按飞机识别")
			var air_targets := Campaign.arrival_targets(cur, str(air_block.key), 0)
			expect.call(air_targets.size() == 10
				and air_targets.has(Map.to_world(cur.board, "third-winter", "B33.30"))
				and Map.to_world(cur.board, "third-winter", "B33.30") == "M95.64",
				"06 任一苏军空军基地到达目标为 10 处苏军基地（含 B33.30 世界格 M95.64）")
			var axis_base := Map.to_world(cur.board, "third-winter", "B2.24")
			var wrong_air := Campaign.settle_arrivals(cur, str(air_block.key), {"airHex": axis_base})
			expect.call(not wrong_air.ok and str(wrong_air.get("errorCode", "")) == "link:06-arrival-hex",
				"06 苏军空军到达不能落轴心基地 B2.24")
			var free_air := _free_air_target(cur, air_targets)
			var placed_air := Campaign.settle_arrivals(cur, str(air_block.key), {"airHex": free_air}) \
				if free_air != "" else {"ok": false}
			var new_air: Dictionary = {}
			if placed_air.ok:
				for raw_air: Variant in (cur.aircraft as Dictionary).values():
					if raw_air is Dictionary and bool((raw_air as Dictionary).get("arrival", false)) \
							and str((raw_air as Dictionary).get("ref", "")) == "Sov Yak.7b":
						new_air = raw_air
			expect.call(placed_air.ok and (cur.aircraft as Dictionary).size() == 39
				and str(new_air.get("hex", "")) == free_air
				and bool(new_air.get("definitionMissing", false)),
				"06 Sov Yak.7b 以飞机行落苏军空军基地（有空位）并按缺定义标记")
		if nt == 4:
			expect.call(Campaign.special_replacement_due(cur)
				and Campaign.variable_replacement_due(cur, "axis"),
				"06 1943-10-05 为苏军特殊补员日且轴心第 4 回合触发可变补员")
			var bad_die := Campaign.roll_special_replacement(cur, [7, 1])
			expect.call(not bad_die.ok
				and str(bad_die.get("errorCode", "")) == "link:06-special-repl-die",
				"06 特殊补员拒绝越界骰点")
			var special := Campaign.roll_special_replacement(cur, [3, 4])
			expect.call(special.ok and int(special.value.sum) == 7 and bool(special.value.tableLookupPending)
				and str(special.value.date) == "1943-10-05",
				"06 1943-10-05 特殊补员记录 2D6=7 且明确标记查表待补")
			expect.call(not Campaign.roll_special_replacement(cur, [2, 2]).ok,
				"06 同回合特殊补员骰不可重复")
		if nt == 6:
			expect.call(str(Campaign.front_barrage_state(cur)["1st-belorussian"].status) == "ready"
				and str(Campaign.front_barrage_state(cur)["1st-ukrainian"].status) == "track",
				"06 第 6 回合 1st Belorussian 弹幕就绪而 1st Ukrainian 仍在冷却")
			var use_belo := Campaign.use_front_barrage(cur, "1st-belorussian")
			expect.call(use_belo.ok and int(use_belo.value.readyTurn) == 15,
				"06 第 6 回合使用 1st Belorussian 弹幕后第 15 回合再就绪（超出剧本回合）")
			var blocks6 := Campaign.arrival_blocks(cur)
			var truck_block := _block_by_channel(blocks6, "1 Ukr Front HQ")
			expect.call(not truck_block.is_empty() and (truck_block.entries as Array).size() == 1
				and str(truck_block.entries[0].kind) == "truck_point",
				"06 1943-10-12 1 Ukr 到达块为 1 Truck Point")
			var truck_settle := Campaign.settle_arrivals(cur, str(truck_block.key), {"hex": "M78.62"})
			expect.call(truck_settle.ok and (cur.arrivalGrants as Array).size() == 1
				and str(cur.arrivalGrants[0].kind) == "truck_point"
				and int(cur.arrivalGrants[0].count) == 1,
				"06 1 Truck Point 到达记入 arrivalGrants 而不生成地面单位")
			var pe_block := _block_by_channel(blocks6, "Any Soviet Air Base")
			var pe_targets := Campaign.arrival_targets(cur, str(pe_block.key), 0) \
				if not pe_block.is_empty() else []
			var pe_free := _free_air_target(cur, pe_targets)
			var pe_settle := Campaign.settle_arrivals(cur, str(pe_block.key), {"airHex": pe_free}) \
				if pe_free != "" else {"ok": false}
			expect.call(pe_settle.ok and not pe_block.is_empty()
				and str(pe_block.entries[0].ref) == "Sov Pe.2",
				"06 1943-10-12 Sov Pe.2 到达可落苏军空军基地")
		if nt == 8:
			expect.call(Campaign.special_replacement_due(cur)
				and Campaign.variable_replacement_due(cur, "axis"),
				"06 1943-10-19 为第二个苏军特殊补员日")
		if nt == 9:
			var has_withdrawn := _unit_id_by_ref(cur, "Sov 6 Gd AT Bde") != ""
			var ledger: Array = cur.withdrawals
			var hit := false
			for row: Variant in ledger:
				if row is Dictionary and str((row as Dictionary).get("date", "")) == "1943-10-22" \
						and str((row as Dictionary).get("ref", "")) == "Sov 6 Gd AT Bde" \
						and not bool((row as Dictionary).get("notOnMap", true)) \
						and str((row as Dictionary).get("unitId", "")) != "":
					hit = true
			expect.call(not has_withdrawn and hit and (cur.withdrawals as Array).size() == 1,
				"06 1943-10-22 第 9 回合撤编 Sov 6 Gd AT Bde 并写入撤回台账")
		if nt == 10:
			expect.call(str(Campaign.front_barrage_state(cur)["1st-ukrainian"].status) == "ready",
				"06 第 10 回合 1st Ukrainian 弹幕冷却结束重新就绪")
		if nt == 12:
			expect.call(Campaign.special_replacement_due(cur)
				and Campaign.variable_replacement_due(cur, "axis"),
				"06 1943-11-01 为第三个苏军特殊补员日且轴心可变补员触发")
	# 第 13 回合终局
	expect.call(int(cur.turn) == 13 and str(cur.date) == "1943-11-05"
		and not Campaign.special_replacement_due(cur)
		and not Campaign.variable_replacement_due(cur, "axis")
		and str(Campaign.front_barrage_state(cur)["1st-belorussian"].status) == "track",
		"06 第 13 回合 1943-11-05 无特殊补员/轴心补员，1st Belorussian 弹幕仍在轨")
	var half13 := Campaign.end_player_turn(cur)
	expect.call(half13.ok and str(cur.activeSide) == "axis" and not bool(cur.over),
		"06 第 13 回合苏方结束后待轴心结束才终局")
	var final := Campaign.end_player_turn(cur)
	expect.call(final.ok and bool(cur.over)
		and str(cur.outcome.result) == "axis" and str(cur.outcome.winner) == "axis"
		and int(cur.outcome.netVP) == 1 and str(cur.outcome.label) == "2 or less"
		and int(cur.outcome.turn) == 13 and str(cur.activeSide) == "soviet",
		"06 第 13 回合轴心结束即按净分 1（≤2）判德军胜利并锁定终局")
	var after_over := Campaign.end_player_turn(cur)
	var exit_after := Campaign.record_exit(cur, 8, "M58.60")
	var control_after := Campaign.set_hex_control(cur, "M70.60", "soviet")
	expect.call(not after_over.ok and str(after_over.get("errorCode", "")) == "link:06-over"
		and not exit_after.ok and str(exit_after.get("errorCode", "")) == "link:06-over"
		and not control_after.ok and str(control_after.get("errorCode", "")) == "link:06-over",
		"06 终局后拒绝继续推进回合、离场计分与改控制")