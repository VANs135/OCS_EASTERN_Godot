extends RefCounted

const Map := preload("res://works/linked-campaigns/data/board.gd")
const Rules := preload("res://works/linked-campaigns/rules/ruleset.gd")
const Tfb := preload("res://works/linked-campaigns/rules/tfb_third_winter.gd")
const Crimea := preload("res://works/linked-campaigns/rules/third_winter_crimea.gd")
const OpeningRules := preload("res://works/linked-campaigns/rules/opening_rules.gd")
const Setup := preload("res://scripts/session/linked_campaigns.gd")
const WorksCatalog := preload("res://scripts/session/works_catalog.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const CrimeaOpening := preload("res://works/crimea/runtime/opening.gd")
const JanuaryCampaign := preload("res://works/linked-campaigns/runtime/january_campaign.gd")
const JanuaryVictory := preload("res://works/linked-campaigns/rules/january_victory.gd")
const Sword := preload("res://works/linked-campaigns/rules/sword_of_damocles.gd")
const Arrivals := preload("res://works/linked-campaigns/rules/arrivals.gd")
const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")
const MergedArrivals := preload("res://works/linked-campaigns/rules/merged_arrivals.gd")
const MergedVictory := preload("res://works/linked-campaigns/rules/merged_victory.gd")
const MergedCrimeaVictory := preload("res://works/linked-campaigns/rules/merged_crimea_victory.gd")
const MergedTFBVictory := preload("res://works/linked-campaigns/rules/merged_tfb_victory.gd")
const MergedControl := preload("res://works/linked-campaigns/rules/merged_control.gd")
const MergedBoard := preload("res://works/linked-campaigns/rules/merged_board.gd")
const MergedTec := preload("res://works/linked-campaigns/rules/merged_tec.gd")
const TtwTerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const MergedMovement := preload("res://works/linked-campaigns/runtime/merged_movement.gd")
const MergedFuel := preload("res://works/linked-campaigns/runtime/merged_fuel.gd")
const MergedBarrage := preload("res://works/linked-campaigns/runtime/merged_barrage.gd")
const MergedPorts := preload("res://works/linked-campaigns/rules/merged_ports.gd")
const MergedSealift := preload("res://works/linked-campaigns/runtime/merged_sealift.gd")
const MergedSupply := preload("res://works/linked-campaigns/rules/merged_supply.gd")
const MergedSources := preload("res://works/linked-campaigns/rules/merged_supply_sources.gd")
const MergedTrace := preload("res://works/linked-campaigns/rules/merged_trace.gd")
const MergedLogistics := preload("res://works/linked-campaigns/rules/merged_logistics.gd")
const GroundMovement := preload("res://scripts/rules/series/ground_movement.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const MergedSave := preload("res://works/linked-campaigns/runtime/merged_save.gd")
const MergedProjection := preload("res://works/linked-campaigns/view/merged_projection.gd")
const L2Panel := preload("res://scripts/view/series_l2_ui/series_l2_panel.gd")
const L2Contract := preload("res://scripts/view/series_l2_ui/series_l2_contract.gd")
const Result := preload("res://scripts/core/result.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")
const Rng := preload("res://scripts/core/rng.gd")
const StandardContext := preload("res://scripts/rules/series/standard_context.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var tfb := Setup.prepare("tfb-ttw", "gomel-kiev", 4321)
	var crimea := Setup.prepare("ttw-crimea", "january", 4321)
	expect.call(tfb.ok and crimea.ok, "两套联动封版可由设置索引装配规则和地图")
	if not tfb.ok or not crimea.ok:
		return
	_tfb(tfb.value, expect)
	_crimea(crimea.value, expect)
	_merged_opening_cases(expect)
	_merged_board_cases(expect)
	_merged_tec_cases(expect)
	_merged_campaign_cases(expect)
	_merged_tfb_victory_cases(expect)
	_merged_phase_cases(expect)
	_merged_movement_cases(expect)
	_merged_view_purity_cases(expect)
	_merged_overstack_cases(expect)
	_merged_stacking_gate_cases(expect)
	_merged_overstack_close_cases(expect)
	_merged_port_supply_cases(expect)
	_merged_sealift_cases(expect)
	_merged_crimea_victory_cases(expect)
	_merged_crimea_trace_cases(expect)
	_merged_fuel_cases(expect)
	_merged_hq_fuel_cases(expect)
	_merged_formation_fuel_cases(expect)
	_merged_barrage_cases(expect)
	_merged_facility_cases(expect)
	_merged_aircraft_barrage_cases(expect)
	_merged_port_cases(expect)
	_merged_projection_cases(expect)
	_merged_arrival_settlement_cases(expect)
	_merged_save_cases(expect)
	_merged_slot_cases(expect)
	_crimea_06_contract(crimea.value, expect)
	_crimea_06_runtime(crimea.value, expect)
	_crimea_06_arrivals(crimea.value, expect)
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
	expect.call(opening.units.size() == 284 and opening.aircraft.size() == 38
		and opening.airOffMap.size() == 5 and not state.openingData.reinforcements.is_empty()
		and opening.deadPile.size() == 9 and opening.markers.size() == 2
		and opening.partisanDraws.size() == 3 and opening.partisanPool.size() == 5
		and opening.date == state.date and opening.rng == state.rng,
		"联动会话装配戈梅利–基辅初设、专属增援和同一随机序列")
	var january := Setup.prepare("tfb-ttw", "january", 4321)
	expect.call(january.ok and january.value.weatherByGroup["tfb"].ground == "freeze"
		and january.value.weatherByGroup["tfb"].flight == "none"
		and bool(january.value.weatherByGroup["tfb"].ice)
		and january.value.weatherByGroup["third-winter"].ground == "freeze"
		and january.value.weatherByGroup["third-winter"].flight == "none"
		and (january.value.weatherRolls as Array).is_empty()
		and not Setup.weather("tfb-ttw", "1944-01-26", 1, {}, func(_reason: String, _group: String) -> int: return 1, {}).ok,
		"1 月正式合并初设使用已核实的 Freeze / No Flight（TFB 河流结冰），缺首回合剧本天气仍拒绝")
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
	expect.call(not Crimea.kherson_source({"D10.3": "soviet", "D12.1": "soviet"})
		and Crimea.kherson_source({"D10.3": "soviet"}), "赫尔松两侧均敌占时切断补给")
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


static func _merged_opening_cases(expect: Callable) -> void:
	var september := Setup.prepare("tfb-ttw", "september", 4321)
	var january := Setup.prepare("tfb-ttw", "january", 4321)
	var crimea_september := Setup.prepare("ttw-crimea", "september", 4321)
	expect.call(september.ok and january.ok and crimea_september.ok,
		"9 月/1 月 TFB-TTW 与 9 月 TTW-Crimea 正式合并初设均可装配")
	if not (september.ok and january.ok and crimea_september.ok):
		return
	_merged_common(september.value, "tfb-ttw", "september", 1578, 86, 189, 3, 265, 2211, 301, 63, expect)
	_merged_common(january.value, "tfb-ttw", "january", 1609, 75, 196, 4, 283, 1941, 118, 27, expect)
	_merged_common(crimea_september.value, "ttw-crimea", "september", 1012, 86, 117, 3, 179, 1515, 173, 63, expect)
	_merged_tfb_ttw(september.value, january.value, expect)
	_merged_ttw_crimea(crimea_september.value, expect)


static func _merged_common(state: Dictionary, map_id: String, opening_id: String,
		units: int, boxed_units: int, air: int, air_on_map: int, markers: int, pieces: int,
		arrivals: int, turns: int, expect: Callable) -> void:
	var opening: Dictionary = state.opening
	var od: Dictionary = state.openingData
	var setup: Dictionary = od.setup
	var board: Dictionary = state.board
	var placed_units := 0
	var boxed := 0
	var placed_markers := 0
	var off_board := 0
	for raw: Variant in setup.units:
		var row: Dictionary = raw
		var box := str(row.get("rvgkBox", ""))
		if box != "":
			boxed += 1
			if row.has("at") or row.has("hex") or row.has("worldHex") or box not in ["RVGK-1", "RVGK-2"]:
				off_board += 1
			continue
		var world := str(row.get("worldHex", ""))
		if world != "":
			placed_units += 1
			if not board.hexes.has(world) or board.hexes[world].get("on_map", true) != true:
				off_board += 1
	for raw: Variant in setup.markers:
		var row: Dictionary = raw
		var world := str(row.get("worldHex", ""))
		if world != "":
			placed_markers += 1
			if not board.hexes.has(world) or board.hexes[world].get("on_map", true) != true:
				off_board += 1
	var placed_air := 0
	var non_aircraft := 0
	for raw: Variant in setup.air:
		var row: Dictionary = raw
		var piece: Dictionary = od.unitDefinitions.get(str(row.get("unitId", "")), {})
		if str(piece.get("kind", "")) != "aircraft":
			non_aircraft += 1
		if str(row.get("worldHex", "")) != "":
			placed_air += 1
			if not board.hexes.has(str(row.worldHex)):
				off_board += 1
	var blocks := 0
	var entries := 0
	var unresolved := 0
	for raw_block: Variant in od.arrivals:
		var block: Dictionary = raw_block
		blocks += 1
		for raw_entry: Variant in block.get("entries", []):
			var entry: Dictionary = raw_entry
			if entry.has("ref") and entry.get("ref") != null and str(entry.ref) != "":
				entries += 1
				if str(entry.get("unitId", "")) == "" or not od.unitDefinitions.has(str(entry.unitId)):
					unresolved += 1
	var bad_synthetic := 0
	for raw_piece: Variant in od.pieces.values():
		var piece: Dictionary = raw_piece
		var stats: Dictionary = piece.get("stats", {})
		if bool(stats.get("synthetic", false)) and str(piece.get("kind", "")) != "marker":
			bad_synthetic += 1
	expect.call(int(state.turn) == 1 and str(state.date) == str(opening.start)
		and (state.weatherRolls as Array).is_empty()
		and setup.units.size() == units and boxed == boxed_units
		and placed_units == units - boxed_units
		and setup.air.size() == air and placed_air == air_on_map and non_aircraft == 0
		and setup.markers.size() == markers and placed_markers == markers
		and off_board == 0 and dp_blocks(od) == arrivals and blocks == arrivals
		and od.pieces.size() == pieces and entries > 0 and unresolved == 0 and bad_synthetic == 0
		and od.initialHexControl.size() == 211 and od.turnDates.size() == turns
		and str(od.meta.get("id", "")) == map_id + "/" + opening_id,
		"合并初设 %s/%s：单位 %d（盘面 %d / RVGK 盒 %d）、飞机 %d（落盘 %d）、标记 %d、算子定义 %d、到达块 %d / 条目引用全部解析且投影在封版内" % [
			map_id, opening_id, units, units - boxed_units, boxed_units, air, air_on_map, markers, pieces, arrivals])


static func dp_blocks(od: Dictionary) -> int:
	var count := 0
	for raw_date: Variant in od.arrivalsByDate:
		count += (od.arrivalsByDate[raw_date] as Array).size()
	return count


## 合并层单位身份落盘：编队按「编队:」注记或 ref 前缀补全，当前 RE 按算子定义取；
## 5.0a 地图边缘军级 RE 判据靠这两个字段按同一军合计，缺一个就恒 0。
static func _merged_identity_cases(state: Dictionary, expect: Callable) -> void:
	var ref_dirty := 0
	var sample_formation := ""
	var sample_re := -1.0
	var sample_printed := -1.0
	var note_formation := ""
	var corps_covered := 0
	for raw_unit: Variant in (state.units as Dictionary).values():
		var unit: Dictionary = raw_unit
		if float(unit.get("currentRe", -1.0)) != float(unit.get("re", -2.0)):
			ref_dirty += 1
		if str(unit.get("side", "")) != "soviet" or not bool(unit.get("combat", false)):
			continue
		var formation := str(unit.get("formation", ""))
		if JanuaryVictory._corps_key(formation) != "":
			corps_covered += 1
		match str(unit.get("ref", "")):
			"Sov 1.Gd Tk 16 Gd Tk Bde":
				sample_formation = formation
				sample_re = float(unit.get("currentRe", -1.0))
				sample_printed = float(unit.get("printedRe", -1.0))
			"Sov 5.Gd Cav 11 Gd Cav Div":
				note_formation = formation
	expect.call(ref_dirty == 0 and sample_formation == "1.Gd Tk" and sample_re == 2.0
		and sample_printed == 2.0 and note_formation == "5.Gd Cav" and corps_covered >= 150,
		"合并层单位按注记/ref 前缀落编队并以印刷 RE 作当前 RE（%d 个坦克/机械化军单位可判边缘 RE）" % corps_covered)
	var board: Dictionary = state.board
	var rule_a: Dictionary = state.ttwScoring.mapEdge[0]
	var edge: Array = []
	for raw_hex: Variant in (rule_a.get("hexes", []) as Array):
		var world := Map.to_world(board, "third-winter", str(raw_hex))
		if world != "":
			edge.append(world)
	var by_formation := {}
	for raw_id: Variant in (state.units as Dictionary).keys():
		var unit: Dictionary = state.units[raw_id]
		if str(unit.get("side", "")) != "soviet" or not bool(unit.get("combat", false)):
			continue
		var formation := str(unit.get("formation", ""))
		if JanuaryVictory._corps_key(formation) == "":
			continue
		if not by_formation.has(formation):
			by_formation[formation] = []
		(by_formation[formation] as Array).append(str(raw_id))
	var chosen := ""
	var chosen_ids: Array = []
	var chosen_re := 0.0
	for raw_formation: Variant in by_formation.keys():
		var ids: Array = by_formation[raw_formation]
		if ids.size() < 2 or ids.size() > edge.size():
			continue
		var total := 0.0
		for raw_id: Variant in ids:
			total += float((state.units[str(raw_id)] as Dictionary).get("currentRe", 0.0))
		if total >= float(rule_a.get("minimumRe", 4.0)):
			chosen = str(raw_formation)
			chosen_ids = ids
			chosen_re = total
			break
	expect.call(edge.size() == 18 and chosen != "",
		"合并层 A1.18–A1.35 十八格可落，且初设里存在边缘 RE ≥ 4 的坦克/机械化军（%s:%.1f）" % [chosen, chosen_re])
	if chosen == "":
		return
	var probe: Dictionary = state.duplicate(true)
	var kept := {}
	for index in chosen_ids.size():
		var id := str(chosen_ids[index])
		var unit: Dictionary = (probe.units[id] as Dictionary).duplicate(true)
		unit["hex"] = str(edge[index])
		kept[id] = unit
	probe["units"] = kept
	probe["date"] = "1944-02-01"
	var before := int(probe.vpLedger.score)
	var on_edge := JanuaryVictory.corps_re_on_edge(probe.board, kept, rule_a)
	JanuaryVictory.settle_cleanup(probe)
	var keys: Array = []
	for raw: Variant in probe.vpLedger.entries:
		keys.append(str((raw as Dictionary).get("key", "")))
	expect.call(on_edge == chosen_re and "map-edge-a" in keys and int(probe.vpLedger.score) == before + 2,
		"合并层同一军 %s 全上地图边缘后按 %.1f RE 记 map_edge_corps_a +2 VP" % [chosen, on_edge])


## 合并封版盘面 → 通规取费 graph 的名目对位：格内地形名数组、格边障碍档（none/minor/major/blocked）、
## 路线档（Primary/Secondary Road → road、Track → track、铁路 → rail），以及 dnieper/lake 的专规标记。
## 取费表值不在本层（印面归属的 TEC 由调用方传入），故这里只验收装配和印面判读的自洽。
static func _merged_board_cases(expect: Callable) -> void:
	for spec: Dictionary in [
			{"id": "tfb-ttw", "hexes": 17112, "edges": 50813, "none": 43469, "minor": 6111,
				"major": 700, "blocked": 533, "road": 3625, "track": 2162, "dnieper": 147,
				"lake": 379},
			{"id": "ttw-crimea", "hexes": 10709, "edges": 31559, "none": 26150, "minor": 3665,
				"major": 457, "blocked": 1287, "road": 2312, "track": 685, "dnieper": 147,
				"lake": 279}]:
		var tail := str(spec.get("id", ""))
		var response := Map.load_map(tail)
		if not response.ok:
			expect.call(false, "%s 盘面可读（%s）" % [tail, str(response.error)])
			continue
		var board: Dictionary = response.value
		var graph: Dictionary = MergedBoard.graph(board)
		expect.call(graph.terrains.size() == int(spec.get("hexes", -1))
			and graph.terrains.size() == (board.hexes as Dictionary).size()
			and graph.edges.size() == int(spec.get("edges", -1))
			and graph.edges.size() == (board.edges as Dictionary).size(),
			"%s 合并盘面装配成通规 graph：%d 格 / %d 条实边（方向边不进 graph）"
				% [tail, graph.terrains.size(), graph.edges.size()])
		expect.call((graph.issues as Array).is_empty(),
			"%s 合并盘面装配无印面判读缺口（%d 条 issues）" % [tail, (graph.issues as Array).size()])
		var by_barrier := {"none": 0, "minor": 0, "major": 0, "blocked": 0}
		var by_route := {"road": 0, "track": 0, "rail": 0}
		var dnieper := 0
		var lake := 0
		var unknown := 0
		var empty_terrain := 0
		for raw_hex: Variant in (graph.terrains as Dictionary).keys():
			if ((graph.terrains as Dictionary)[raw_hex] as Array).is_empty():
				empty_terrain += 1
		for raw_key: Variant in (graph.edges as Dictionary).keys():
			var edge: Dictionary = (graph.edges as Dictionary)[raw_key]
			# 无河在 graph 里必须是 null（通规据此判「可走路线」），统计时归回 none 桶。
			var barrier := "none" if edge.get("river") == null else str(edge.get("river"))
			if by_barrier.has(barrier):
				by_barrier[barrier] = int(by_barrier[barrier]) + 1
			else:
				unknown += 1
			# 路线档在 graph 里按通规用语分两处记：`road` 键放 road/track，`rail` 键放铁路。
			match str(edge.get("road", "")):
				"road":
					by_route["road"] = int(by_route["road"]) + 1
				"track":
					by_route["track"] = int(by_route["track"]) + 1
			if str(edge.get("rail", "")) == "rail":
				by_route["rail"] = int(by_route["rail"]) + 1
			match str(edge.get("special", "")):
				"dnieper":
					dnieper += 1
				"lake":
					lake += 1
				"unknown":
					unknown += 1
		expect.call(empty_terrain == 0 and unknown == 0
			and int(by_barrier["none"]) == int(spec.get("none", -1))
			and int(by_barrier["minor"]) == int(spec.get("minor", -1))
			and int(by_barrier["major"]) == int(spec.get("major", -1))
			and int(by_barrier["blocked"]) == int(spec.get("blocked", -1))
			and dnieper == int(spec.get("dnieper", -1)) and lake == int(spec.get("lake", -1)),
			"%s 格边障碍档按印面 river_class 对位：none %d / minor %d / major %d / blocked %d（第聂伯 %d、湖岸 %d）"
				% [tail, int(by_barrier["none"]), int(by_barrier["minor"]), int(by_barrier["major"]),
					int(by_barrier["blocked"]), dnieper, lake])
		var road_rows := 0
		var track_rows := 0
		var rail_rows := 0
		for raw_key: Variant in (board.edges as Dictionary).keys():
			var row: Dictionary = (board.edges as Dictionary)[raw_key]
			if bool(row.get("rail_present", false)):
				rail_rows += 1
			if not bool(row.get("road_present", false)):
				continue
			match str(row.get("road_subclass", "")):
				"Primary Road", "Secondary Road":
					road_rows += 1
				"Track":
					track_rows += 1
		expect.call(int(by_route["road"]) == int(spec.get("road", -1))
			and int(by_route["track"]) == int(spec.get("track", -1))
			and int(by_route["road"]) == road_rows and int(by_route["track"]) == track_rows
			and int(by_route["rail"]) == rail_rows,
			"%s 路线档对位：道路 %d（Primary+Secondary）/ 车道 %d / 铁路 %d"
				% [tail, int(by_route["road"]), int(by_route["track"]), int(by_route["rail"])])
		_merged_board_cost_cases(graph, expect, tail)


## 取费契约：`graph` 的「无河」必须是 null，否则通规 `step_cost` 的
## `use_routes and (river == null or bridged)` 判为有河，§6.1d 路线替代整段失效
## （非河格边按格内取费记路）。这里真调 `MergedBoard.step_cost`，用 TTW 印表 TEC
## （roadDefault 0.5、otherDefault 1、minor dry leg 1、Rough dry leg 2）对三个样本取费。
static func _merged_board_cost_cases(graph: Dictionary, expect: Callable, tail: String) -> void:
	var tec: Dictionary = TtwTerrainCost.TEC
	var road_edge := ""
	var rail_edge := ""
	var river_edge := ""
	for raw_key: Variant in (graph.edges as Dictionary).keys():
		var key := str(raw_key)
		var parts := key.split("|")
		if parts.size() != 2:
			continue
		var edge: Dictionary = (graph.edges as Dictionary)[raw_key]
		var ta: Array = (graph.terrains as Dictionary).get(parts[0], [])
		var tb: Array = (graph.terrains as Dictionary).get(parts[1], [])
		if ta.is_empty() or tb.is_empty():
			continue
		var none_river: bool = edge.get("river") == null
		var bridged: bool = edge.get("bridge") == true
		if road_edge == "" and none_river and ta == ["Open"] and tb == ["Open"] \
				and str(edge.get("road", "")) == "road":
			road_edge = key
		# 通规 `step_cost` 先取道路、道路为空才取铁路，故铁路样本必须「有铁路无道路」。
		if rail_edge == "" and none_river and not bridged and str(edge.get("rail", "")) == "rail" \
				and edge.get("road") == null and (ta.has("Rough") or tb.has("Rough")):
			rail_edge = key
		# 未开桥的 minor 河段：路线替代不生效，只算格内 + 格边加成。
		if river_edge == "" and str(edge.get("river", "")) == "minor" and not bridged \
				and ta == ["Open"] and tb == ["Open"]:
			river_edge = key
		if road_edge != "" and rail_edge != "" and river_edge != "":
			break
	var road_cost: Variant = _merged_board_step(tec, graph, road_edge, "leg")
	expect.call(road_edge != "" and road_cost == 0.5,
		"%s 非河有路格边按 §6.1d 路线替代取 0.5（%s → %s，TTW roadDefault）"
			% [tail, road_edge, str(road_cost)])
	var rail_cost: Variant = _merged_board_step(tec, graph, rail_edge, "leg")
	expect.call(rail_edge != "" and rail_cost == 1.0,
		"%s 非河铁路跨 Rough 按铁路档取 1.0（不按格内 Rough 的 2；%s → %s）"
			% [tail, rail_edge, str(rail_cost)])
	var river_cost: Variant = _merged_board_step(tec, graph, river_edge, "leg")
	expect.call(river_edge != "" and river_cost == 2.0,
		"%s 未开桥的 minor 河段仍按格内 1 + 格边加成 1 取 2.0（%s → %s）"
			% [tail, river_edge, str(river_cost)])


static func _merged_board_step(tec: Dictionary, graph: Dictionary, key: String,
		mobility: String) -> Variant:
	var parts := key.split("|")
	if key == "" or parts.size() != 2:
		return null
	return MergedBoard.step_cost(tec, graph, str(parts[0]), str(parts[1]), mobility, "dry")


## 合并盘面取费（#199）：表由会话层注入（L3 不 preload 别作），按格印面归属换表，取费原语
## 全走通规。这里钉四件事：注入与归一的行数、第三冬路线行反装（Road 泥地分档）、
## 逐格归属（单源/`merge_weak_src` 弱方）、每作一条真实格边的手算值。
static func _merged_tec_cases(expect: Callable) -> void:
	var data: Dictionary = Setup.merged_tec_data()
	var tables: Dictionary = MergedTec.charts(data)
	var rows: Dictionary = tables.rows if tables.get("rows") is Dictionary else {}
	expect.call((tables.issues as Array).is_empty() and rows.size() == 3
		and (rows.get("tfb", {}) as Dictionary).size() == 12
		and (rows.get("third-winter", {}) as Dictionary).size() == 14
		and (rows.get("crimea", {}) as Dictionary).size() == 17,
		"三作地形表经会话层注入并归一到通规图表：TFB 12 行 / 第三冬 14 行 / 克里米亚 17 行（fort 行不入表）")
	expect.call(rows.has("crimea") and (rows["crimea"] as Dictionary).has("Dry Lake")
		and not (rows["crimea"] as Dictionary).has("Sivash Fort"),
		"克里米亚印刷表保留 `Dry Lake` 行、`Sivash Fort`（kind=fort）按附表略过")
	var ttw_rows: Dictionary = rows.get("third-winter", {})
	expect.call(ttw_rows.has("Road") and (ttw_rows["Road"].dry as Array) == [0.5, 0.5, 0.5]
		and (ttw_rows["Road"].mud as Array) == [1.0, 2.0, 1.0]
		and (ttw_rows["RR/Track"].dry as Array) == [1.0, 1.0, 1.0]
		and (ttw_rows["RR/Track"].mud as Array) == [1.0, 4.0, 1.0],
		"第三冬路线行反装：Road 干 [½,½,½] 泥 [1,2,1]、RR/Track 干 [1,1,1] 泥 [1,4,1]")
	var empty := MergedTec.charts({})
	expect.call((empty.issues as Array).size() == 3
		and str(((empty.issues as Array)[0] as Dictionary).get("kind", "")) == "tec-table-missing",
		"缺表时 `charts` 记三条 tec-table-missing，不填料")
	var probe_board: Dictionary = {
		"hexes": {
			"A1.1": {"sources": [{"work": "tfb"}], "terrains_present": ["Open"]},
			"A1.2": {"sources": [{"work": "tfb"}], "terrains_present": ["Open"]},
		},
		"edges": {"A1.1|A1.2": {"edge_key": "A1.1|A1.2", "hex_a": "A1.1", "hex_b": "A1.2",
			"edge_terrain": "none"}},
	}
	# 先证明这条边本身可走（有表时是数字），再证明空表时同一对格返回 null——
	# 否则「同格自边 + 空 edges」会让断言靠「这条边不存在」通过，缺表分支根本跑不到。
	var probe_with_tables: Variant = MergedTec.step_cost(probe_board, tables, "A1.1", "A1.2", "leg", "dry")
	expect.call((probe_with_tables is float or probe_with_tables is int)
		and MergedTec.step_cost(probe_board, empty, "A1.1", "A1.2", "leg", "dry") == null,
		"空表时单步取费按不可通行返回 null（同一边有表时取 %s，故 null 来自缺表门而非缺边）"
			% str(probe_with_tables))
	for map_id: String in ["tfb-ttw", "ttw-crimea"]:
		var tail := map_id
		var response := Map.load_map(tail)
		if not response.ok:
			expect.call(false, "%s 盘面可读（%s）" % [tail, str(response.error)])
			continue
		var board: Dictionary = response.value
		expect.call((MergedTec.audit(board, tables) as Array).is_empty(),
			"%s 盘面格名/路线行/河行在注入表里零缺口" % tail)
		_merged_tec_ownership(board, tail, expect)
		_merged_tec_edge_cases(board, tables, tail, expect)
	_merged_printed_edge_cases(expect)
	_merged_supply_source_cases(expect)
	_merged_trace_cases(expect)
	_merged_logistics_cases(expect)
	var opened := Setup.open_merged("ttw-crimea", "september", 4321)
	var game: Dictionary = opened.value if opened.ok else {}
	var injected: Dictionary = game.get("mergedTec", {})
	expect.call(opened.ok and injected.has("third-winter") and injected.has("crimea")
		and injected.has("tfb") and (injected.get("source", "") as String).length() > 0,
		"合并开局把三作地形表带进运行层 `game[\"mergedTec\"]`")
	expect.call((MergedSave.SKIP_KEYS as Array).size() == 5
		and (MergedSave.SKIP_KEYS as Array).has("mergedTec")
		and (MergedSave.SKIP_KEYS as Array).has("mergedUnitColors")
		and (MergedSave.SKIP_KEYS as Array).has("mergedCombatTerrain"),
		"存档跳过 `board`/`openingUnitDefinitions`/`mergedTec`/`mergedUnitColors`/`mergedCombatTerrain` 五项，载入时由 `prepare` 重新注入")


## 逐格归属：单源格归该作；双源格按 `merge_weak_src` 弱方（TFB/TTW/Crimea 标签）。
static func _merged_tec_ownership(board: Dictionary, tail: String, expect: Callable) -> void:
	var hexes: Dictionary = board.get("hexes", {})
	var bad := 0
	var single := 0
	var weak_seen := {}
	var weak_bad := 0
	for raw_hex: Variant in hexes.keys():
		var cell: Dictionary = hexes[raw_hex]
		var sources: Variant = cell.get("sources", [])
		var works: Array = []
		if sources is Array:
			for raw: Variant in sources:
				if raw is Dictionary:
					var key := str((raw as Dictionary).get("work", ""))
					if key != "" and not works.has(key):
						works.append(key)
		var weak: Variant = cell.get("merge_weak_src", [])
		if weak is Array and not (weak as Array).is_empty():
			for raw_label: Variant in weak:
				weak_seen[str(raw_label)] = int(weak_seen.get(str(raw_label), 0)) + 1
			var expected := "third-winter" if (weak as Array).has("TTW") else "crimea"
			if MergedTec.work_of(cell) != expected:
				weak_bad += 1
		elif works.size() == 1:
			single += 1
			if MergedTec.work_of(cell) != str(works[0]):
				bad += 1
	expect.call(bad == 0 and single > 0,
		"%s 单源格按印面归属取表：%d 格全部落到自己那一作" % [tail, single])
	expect.call(weak_bad == 0,
		"%s 双源格按 `merge_weak_src` 弱方取表：%s 全部命中" % [tail, str(weak_seen)])


## 每作一条真实格边的手算值（表值全部来自注入包，断言只钉「按哪一行的哪一列」）。
static func _merged_tec_edge_cases(board: Dictionary, tables: Dictionary, tail: String,
		expect: Callable) -> void:
	var hexes: Dictionary = board.get("hexes", {})
	var edges: Dictionary = board.get("edges", {})
	var ttw_track := ""
	var ttw_mountain_road := ""
	var ttw_minor := ""
	var ttw_major := ""
	var tfb_primary := ""
	var tfb_minor := ""
	var crm_road := ""
	var crm_major := ""
	var crm_blocked := ""
	for raw_key: Variant in edges.keys():
		var edge: Dictionary = edges[raw_key]
		var a := str(edge.get("hex_a", ""))
		var b := str(edge.get("hex_b", ""))
		if b == "" or not hexes.has(a) or not hexes.has(b):
			continue
		var key := str(raw_key)
		var river := str(edge.get("edge_terrain", "none"))
		var subclass := str(edge.get("road_subclass", ""))
		var bridged := bool(edge.get("bridge", false))
		var names_b: Array = MergedTec.hex_names(hexes[b])
		var names_a: Array = MergedTec.hex_names(hexes[a])
		var open_open := names_b == ["Open"] and names_a == ["Open"]
		match MergedTec.work_of(hexes[b]):
			"third-winter":
				if ttw_track == "" and river != "river" and subclass == "Track" \
						and not bool(edge.get("rail_present", false)) and open_open:
					ttw_track = key
				if ttw_mountain_road == "" and river != "river" and subclass == "Secondary Road" \
						and names_b.has("Mountain"):
					ttw_mountain_road = key
				if ttw_minor == "" and river == "river" and str(edge.get("river_class", "")) == "minor" \
						and not bridged and open_open:
					ttw_minor = key
				if ttw_major == "" and river == "river" and str(edge.get("river_class", "")) == "major" \
						and not bridged and names_b.has("Rough"):
					ttw_major = key
			"tfb":
				if tfb_primary == "" and river != "river" and subclass == "Primary Road" and open_open:
					tfb_primary = key
				if tfb_minor == "" and river == "river" and str(edge.get("river_class", "")) == "minor" \
						and not bridged and open_open:
					tfb_minor = key
			"crimea":
				if crm_road == "" and river != "river" and subclass == "Secondary Road" and open_open:
					crm_road = key
				if crm_major == "" and river == "river" and str(edge.get("river_class", "")) == "major" \
						and not bridged and names_b == ["Open"]:
					crm_major = key
				if crm_blocked == "" and names_b.has("Blocked") and river == "none":
					crm_blocked = key
	var ttw_track_cost: Variant = _merged_tec_step(board, tables, ttw_track, "leg", "dry")
	expect.call(ttw_track != "" and ttw_track_cost == 1.0,
		"%s 第三冬 Track 格边按 `RR/Track` 取 1.0，不按道路半价（%s → %s）"
			% [tail, ttw_track, str(ttw_track_cost)])
	var ttw_mountain_cost: Variant = _merged_tec_step(board, tables, ttw_mountain_road, "leg", "dry")
	expect.call(ttw_mountain_road != "" and ttw_mountain_cost == 0.5,
		"%s 第三冬沿路进 Mountain 格按路线替代 0.5（有路线即不按格内 all 拦；%s → %s）"
			% [tail, ttw_mountain_road, str(ttw_mountain_cost)])
	var ttw_minor_cost: Variant = _merged_tec_step(board, tables, ttw_minor, "leg", "dry")
	var ttw_minor_bridged: Variant = _merged_tec_step(board, tables, ttw_minor, "leg", "dry",
		{ttw_minor: {"bridge": true, "route": "road"}})
	expect.call(ttw_minor != "" and ttw_minor_cost == 2.0 and ttw_minor_bridged == 0.5,
		"%s 第三冬未开桥 minor 河段 1+1=2.0、overlay 架桥后按 Road 0.5（%s → %s/%s）"
			% [tail, ttw_minor, str(ttw_minor_cost), str(ttw_minor_bridged)])
	var ttw_major_freeze: Variant = _merged_tec_step(board, tables, ttw_major, "leg", "freeze")
	var ttw_major_trace: Variant = MergedTec.trace_step_cost(board, tables, _merged_tec_from(ttw_major),
		_merged_tec_to(ttw_major), "leg", "freeze")
	expect.call(ttw_major != "" and ttw_major_freeze == 4.0 and ttw_major_trace == 4.0,
		"%s 第三冬 major 河封冻步行 4.0：单步（干为 all）与 §17 追溯取常温/封冻较优者都得 4.0（%s → %s/%s）"
			% [tail, ttw_major, str(ttw_major_freeze), str(ttw_major_trace)])
	if tail == "ttw-crimea":
		expect.call(tfb_primary == "" and tfb_minor == "",
			"%s 克里米亚合并图无 TFB 归属格边，TFB 表不参与该盘取费" % tail)
		var crm_road_dry: Variant = _merged_tec_step(board, tables, crm_road, "leg", "dry")
		var crm_road_mud: Variant = _merged_tec_step(board, tables, crm_road, "leg", "mud")
		var crm_road_mud_wheel: Variant = _merged_tec_step(board, tables, crm_road, "wheel", "mud")
		expect.call(crm_road != "" and crm_road_dry == 0.5 and crm_road_mud == 1.0
			and crm_road_mud_wheel == 2.0,
			"%s 克里米亚 Road：干 ½、泥地步行 1、泥地轮式 2（%s → %s/%s/%s）"
				% [tail, crm_road, str(crm_road_dry), str(crm_road_mud), str(crm_road_mud_wheel)])
		var crm_major_leg: Variant = _merged_tec_step(board, tables, crm_major, "leg", "dry")
		var crm_major_wheel: Variant = _merged_tec_step(board, tables, crm_major, "wheel", "dry")
		expect.call(crm_major != "" and str(crm_major_leg) == "all" and crm_major_wheel == null,
			"%s 克里米亚 major 河未开桥：步行 all、轮式不可通行（%s → %s/%s）"
				% [tail, crm_major, str(crm_major_leg), str(crm_major_wheel)])
		var crm_blocked_cost: Variant = _merged_tec_step(board, tables, crm_blocked, "leg", "dry")
		expect.call(crm_blocked != "" and crm_blocked_cost == null,
			"%s 克里米亚 `Blocked` 格无路线也不得进入（%s → %s）"
				% [tail, crm_blocked, str(crm_blocked_cost)])
	else:
		var tfb_primary_cost: Variant = _merged_tec_step(board, tables, tfb_primary, "leg", "dry")
		var tfb_primary_wheel: Variant = _merged_tec_step(board, tables, tfb_primary, "wheel", "dry")
		var tfb_primary_wheel_ok: bool = tfb_primary_wheel is float \
			and absf(float(tfb_primary_wheel) - 1.0 / 3.0) < 0.0001
		expect.call(tfb_primary != "" and tfb_primary_cost == 0.5 and tfb_primary_wheel_ok,
			"%s TFB Primary Road 干：步行 ½、轮式 ⅓（%s → %s/%s）"
				% [tail, tfb_primary, str(tfb_primary_cost), str(tfb_primary_wheel)])
		var tfb_minor_cost: Variant = _merged_tec_step(board, tables, tfb_minor, "leg", "freeze")
		expect.call(tfb_minor != "" and tfb_minor_cost == 1.0,
			"%s TFB minor 河封冻：`Minor River` 冻列步行 0 + `Open` 1 = 1.0（%s → %s）"
				% [tail, tfb_minor, str(tfb_minor_cost)])
		expect.call(crm_road == "" and crm_major == "" and crm_blocked == "",
			"%s TFB 合并图无克里米亚归属格边，克里米亚表不参与该盘取费" % tail)


## §6.1d 逐格边印面值（`road_mp`/`river_mp`）接入取费。#221。
## 两件事分别钉死：①印面值真的被消费（造一条「表值≠印面值」的假格边，读数跟印面走）；
## ②合并封版库上印面值与三作表值现在的读数完全一致（`printed_edge_audit` 零差异），
## 于是接入不改变任何既有取费结果；克里米亚单图库无此字段，回落表值的路径照旧。
static func _merged_printed_edge_cases(expect: Callable) -> void:
	var data: Dictionary = Setup.merged_tec_data()
	var tables: Dictionary = MergedTec.charts(data)
	var pa := "X1.1"
	var pb := "X1.2"
	var key := Map.edge_key(pa, pb)
	var hexes := {
		pa: {"sources": [{"work": "tfb"}], "terrains_present": ["Open"]},
		pb: {"sources": [{"work": "tfb"}], "terrains_present": ["Open"]},
	}
	var plain_road := {"edge_key": key, "hex_a": pa, "hex_b": pb, "edge_terrain": "none",
		"road_present": true, "road_subclass": "Track"}
	var printed_road: Dictionary = plain_road.duplicate(true)
	printed_road["road_mp"] = {"dry": "2,2,2", "mud": "2,2,2"}
	var plain_river := {"edge_key": key, "hex_a": pa, "hex_b": pb, "edge_terrain": "river",
		"river_class": "minor"}
	var printed_river: Dictionary = plain_river.duplicate(true)
	printed_river["river_mp"] = {"dry": "+5,+5,+5", "freeze": "+5,+5,+5", "mud": "+5,+5,+5"}
	expect.call(_printed_edge_value(printed_road, "roadCost").get("dry") == ["2", "2", "2"]
		and _printed_edge_value(printed_river, "riverAdd").get("dry") == ["+5", "+5", "+5"],
		"印面逐格边值解析成三列行表：`1/2,1/2,1/2` 拆成履带/轮式/步行、`+5` 原样留给 chart_cost 认叠加")
	expect.call(_printed_edge_value({"river_mp": "SPECIAL(dnieper)"}, "riverAdd").is_empty()
		and _printed_edge_value({}, "roadCost").is_empty(),
		"`SPECIAL(dnieper)` 这类非字典值不进消耗值（归格边障碍判读），缺字段返回空表")
	var road_table: Variant = MergedTec.step_cost({"hexes": hexes, "edges": {key: plain_road}},
		tables, pa, pb, "leg", "dry")
	var road_printed: Variant = MergedTec.step_cost({"hexes": hexes, "edges": {key: printed_road}},
		tables, pa, pb, "leg", "dry")
	expect.call(road_table == 1.0 and road_printed == 2.0,
		"同一 Track 格边：无印面值时按表 `Track` 1.0，印面写 2 时读数跟印面 2.0（§6.1d 路线替代以印面为准，%s/%s）"
			% [str(road_table), str(road_printed)])
	var river_table: Variant = MergedTec.step_cost({"hexes": hexes, "edges": {key: plain_river}},
		tables, pa, pb, "leg", "dry")
	var river_printed: Variant = MergedTec.step_cost({"hexes": hexes, "edges": {key: printed_river}},
		tables, pa, pb, "leg", "dry")
	expect.call(river_table == 2.0 and river_printed == 6.0,
		"同一 minor 河格边未架桥：表列 `Minor River` +1（格内 1 → 2.0），印面写 +5 时读 6.0（印面加成取代两档，%s/%s）"
			% [str(river_table), str(river_printed)])
	var bridged_printed: Variant = MergedTec.step_cost({"hexes": hexes, "edges": {key: printed_river}},
		tables, pa, pb, "leg", "dry", {key: {"bridge": true, "route": "track"}})
	expect.call(bridged_printed == 1.0,
		"架桥后不再叠印面 `+n`（读数回到格内 1.0，河被降档即不吃加成）：%s" % str(bridged_printed))
	var graph_data: Dictionary = MergedBoard.graph({"hexes": hexes, "edges": {key: printed_river}})
	var graph_edge: Dictionary = graph_data.get("edges", {}).get(key, {})
	expect.call((graph_edge.get("riverAdd", {}) as Dictionary).get("dry") == ["+5", "+5", "+5"]
		and (graph_data.get("edges", {}) as Dictionary).has(key),
		"`MergedBoard.graph` 把印面 `+n` 一并挂到通规 edge 上（通规取费路径同一份数据）")
	for map_id: String in ["tfb-ttw", "ttw-crimea"]:
		var response := Map.load_map(map_id)
		if not response.ok:
			expect.call(false, "%s 盘面可读（%s）" % [map_id, str(response.error)])
			continue
		var board: Dictionary = response.value
		var report: Dictionary = MergedTec.printed_edge_audit(board, tables)
		var checked := int(report.get("checked", 0))
		var mismatch: Array = report.get("mismatch", [])
		var issues: Array = report.get("issues", [])
		var road_issues := 0
		var river_issues := 0
		for raw: Variant in issues:
			match str((raw as Dictionary).get("kind", "")):
				"edge-road-presence":
					road_issues += 1
				"edge-river-presence":
					river_issues += 1
		var heads: Array = []
		for raw: Variant in mismatch.slice(0, 3):
			heads.append(str(raw))
		if map_id == "tfb-ttw":
			expect.call(checked == 11978 and mismatch.is_empty(),
				"tfb-ttw 封版库 11978 条带印面值的格边：印面与三作表逐列同读数、零差异（%d 条 / %d 差异 %s）"
					% [checked, mismatch.size(), str(heads)])
			expect.call(road_issues == 2 and river_issues == 3,
				"tfb-ttw 引线自相矛盾如实上报：2 条边录了 `road_mp` 但 `road_present` 未录、3 条录了 `river_mp` 但 `edge_terrain` 不是 river（%d/%d）"
					% [road_issues, river_issues])
			var contradiction := "M1.69|M2.68"
			var row: Dictionary = (board.get("edges", {}) as Dictionary).get(contradiction, {})
			var leg_dry: Variant = MergedTec.step_cost(board, tables, "M1.69", "M2.68", "leg", "dry")
			expect.call(not row.is_empty() and not bool(row.get("road_present", false))
				and leg_dry == 3.0,
				"路线值与 `road_present` 不自洽时不采信印面：Swamp/Open 格边按格内取最贵（沼泽步行 3.0）、不按印面 ½ 走（%s）"
					% str(leg_dry))
		else:
			expect.call(checked == 0 and mismatch.is_empty() and issues.is_empty(),
				"ttw-crimea 单图库无 `road_mp`/`river_mp` 字段：体检 0 条、取费全走表值回落（%d 条）" % checked)


static func _printed_edge_value(row: Dictionary, key: String) -> Dictionary:
	var parsed: Dictionary = Map.edge_costs(row)
	var value: Variant = parsed.get(key, {})
	return value if value is Dictionary else {}


## §12.6a 补给源表：TFB 边沿源消费 + TTW 2.1a/3.1a 派生 + 日期闸门 + 叠格冲突。
static func _merged_supply_source_cases(expect: Callable) -> void:
	expect.call(MergedSources.printed_address("A50.34") == {"panel": "A", "col": 50, "row": 34}
		and MergedSources.printed_address("F10.04") == {"panel": "F", "col": 10, "row": 4}
		and MergedSources.printed_address("C1.00") == {"panel": "C", "col": 1, "row": 0}
		and (MergedSources.printed_address("nonsense") as Dictionary).is_empty(),
		"印刷格号解析：A50.34 / F10.04 / C1.00（两位行）都拆出 panel/col/row，非格号返回空")
	var gate_table: Dictionary = MergedSources.gates()
	var gate_ttw: Dictionary = gate_table.get("ttw", {}) if gate_table.get("ttw") is Dictionary else {}
	expect.call(bool(gate_table.get("ok", false))
		and (gate_ttw.get("points", {}) as Dictionary).size() == 6
		and int(gate_ttw.get("aNorthKorostenCol", 0)) == 50
		and int(gate_ttw.get("aNorthRovnoCol", 0)) == 25
		and int(gate_ttw.get("bNorthCol", 0)) == 16,
		"日期闸门与列分界住在数据层 `data/supply-source-gates.json`（6 个点名格、Korosten col 50、Rovno col 25、B 北缘 col 16），规则代码不含日期字面")

	var sept := Setup.open_merged("tfb-ttw", "september", 4321)
	if not sept.ok:
		expect.call(false, "9 月合并档可读（%s）" % str(sept.error))
		return
	var game: Dictionary = sept.value
	var board: Dictionary = game["board"]
	var sept_table: Dictionary = MergedSources.sources(game, "1943-09-26")
	var sept_detail: Dictionary = sept_table["detail"]
	var sept_ttw: Dictionary = sept_detail["ttw"]
	var sept_tfb: Dictionary = sept_detail["tfb"]
	expect.call((sept_tfb["axis"] as Dictionary).get("count", -1) == 33
		and (sept_tfb["soviet"] as Dictionary).get("count", -1) == 21
		and (sept_tfb["axis"] as Dictionary).get("unresolved", []).is_empty()
		and (sept_tfb["soviet"] as Dictionary).get("unresolved", []).is_empty(),
		"TFB 2.1a/3.1a 边沿源表按数据层 `tfbSupply` 投影：9 月 33 轴心 / 21 苏军，印刷格全部可投影")
	expect.call((sept_table["axis"] as Array).size() == 111
		and (sept_table["soviet"] as Array).size() == 53
		and (sept_table["conflicts"] as Array).is_empty()
		and (MergedSources.audit(game, "1943-09-26").issues as Array).is_empty(),
		"9 月合并源表 111 轴心 / 53 苏军、无叠格冲突、audit 无 issue")
	expect.call(int((sept_ttw["edge"] as Dictionary).get("axis", -1)) == 78
		and int((sept_ttw["edge"] as Dictionary).get("soviet", -1)) == 32
		and int((sept_ttw["points"] as Dictionary).get("soviet", -1)) == 0
		and (sept_ttw["deferred"] as Array).size() == 6,
		"TTW 2.1a/3.1a 边沿派生 78/32，点名格 6 条在 9 月全未激活（deferred 6）")
	expect.call(int((sept_ttw["noRoad"] as Dictionary).get("axis", -1)) == 170
		and int((sept_ttw["noRoad"] as Dictionary).get("soviet", -1)) == 84,
		"边缘格但无 road/track/rail 的格分别 170/84 条被挡在源表外（原文总起句「with any type of road or railroad that enters the map」）")
	expect.call(int((sept_ttw["trackOnly"] as Dictionary).get("axis", -1)) == 7
		and int((sept_ttw["trackOnly"] as Dictionary).get("soviet", -1)) == 0
		and not (sept_table["axis"] as Array).has(Map.to_world(board, "third-winter", "C25.00"))
		and not (sept_table["axis"] as Array).has(Map.to_world(board, "third-winter", "A28.35")),
		"轴心侧 2.1a 只认 road or railroad（苏军侧 3.1a 才写 road/track/railroad）：7 个「只印 Track 进图」的边缘格"
		+ "（C25.00 / C28.00 / C34.00 / D10.00 / D17.00 / A28.35 / A36.35）不计入轴心源，单列 trackOnly 计数，9 月轴心 118→111")

	var b235 := Map.to_world(board, "third-winter", "B2.35")
	expect.call(b235 == "M64.69" and (sept_table["axis"] as Array).has(b235)
		and not (sept_table["soviet"] as Array).has(b235),
		"TTW 2.1a：B2.35 在 9 月是轴心源（世界格 %s），不是苏军源" % b235)
	var oct := MergedSources.sources(game, "1943-10-08")
	expect.call(not (oct["axis"] as Array).has(b235) and (oct["soviet"] as Array).has(b235),
		"TTW 2.1a/3.1a：B2.35 自 1943-10-08 起转苏军源（轴心同时失去）")

	var jan := Setup.open_merged("tfb-ttw", "january", 4321)
	if not jan.ok:
		expect.call(false, "1 月合并档可读（%s）" % str(jan.error))
		return
	var jan_game: Dictionary = jan.value
	var jan_table: Dictionary = MergedSources.sources(jan_game, "1944-01-05")
	var korosten := Map.to_world(board, "third-winter", "A50.34")
	expect.call(korosten == "M50.68" and (jan_table["conflicts"] as Array).has(korosten)
		and not (jan_table["axis"] as Array).has(korosten)
		and not (jan_table["soviet"] as Array).has(korosten),
		"两作图幅叠格（TFB C50.0 轴心源 / TTW A50.34 1944-01-01 起苏军源：%s）从双方表都摘掉、单列 conflicts" % korosten)
	expect.call((jan_table["axis"] as Array).size() == 95
		and (jan_table["soviet"] as Array).size() == 68,
		"1 月源表 95 轴心 / 68 苏军（TFB 表随 AGS/AGN 初设线换成 21/33）")
	var jan_ttw: Dictionary = jan_table["detail"]["ttw"]
	expect.call(int((jan_ttw["points"] as Dictionary).get("soviet", -1)) == 1
		and (jan_table["soviet"] as Array).has(Map.to_world(board, "third-winter", "A50.35"))
		and (jan_ttw["deferred"] as Array).size() == 3,
		"TTW 点名格 1944-01-05：Korosten 只带 1 个新增源（A50.34 与 TFB C50.0 叠格、A50.35 已由 A 图北缘边沿规则覆盖），Rovno 三格仍在 deferred（3）")
	var rovno := Map.to_world(board, "third-winter", "A25.35")
	var feb := MergedSources.sources(jan_game, "1944-02-09")
	expect.call(rovno == "M25.69" and not (jan_table["soviet"] as Array).has(rovno)
		and (feb["soviet"] as Array).has(rovno)
		and (jan_ttw["deferred"] as Array).size() == 3,
		"TTW 3.1a：A25.35（Rovno，%s）自 1944-02-05 起才转苏军源" % rovno)

	var crimea := Setup.open_merged("ttw-crimea", "september", 4321)
	if not crimea.ok:
		expect.call(false, "TTW-CRM 9 月合并档可读（%s）" % str(crimea.error))
		return
	var crm_table: Dictionary = MergedSources.sources(crimea.value, "1943-09-26")
	var crm_tfb: Dictionary = crm_table["detail"]["tfb"]
	expect.call((crm_tfb["axis"] as Dictionary).get("count", -1) == 0
		and (crm_tfb["soviet"] as Dictionary).get("count", -1) == 0
		and (crm_table["axis"] as Array).size() == 77
		and (crm_table["soviet"] as Array).size() == 31,
		"TTW-CRM 档没有 TFB 图幅，TFB 源表为空（0/0），轴心/苏军只来自 TTW 派生 77/31")

## §12.6 追溯补给的源集装配。#223：把 #222 源表接进合并层环境，按 §12.6b 剔除源格内未抵消敌 ZOC，
## 并修掉 `_rail_sets` 按 `-` 拆边键导致的「铁路/公路事实集全空」——那是自 #220 起沿路扩网从未生效的根因。
static func _merged_trace_cases(expect: Callable) -> void:
	var sept := Setup.open_merged("tfb-ttw", "september", 4321)
	if not sept.ok:
		expect.call(false, "追溯补给：9 月合并档可读（%s）" % str(sept.error))
		return
	var game: Dictionary = sept.value
	var date := str(game.get("date", ""))
	expect.call(MergedTrace.edge_sources(game, "axis", date).size() == 111
		and MergedTrace.edge_sources(game, "soviet", date).size() == 53
		and MergedTrace.edge_sources(game, "AXIS", date).size() == 111
		and MergedTrace.edge_sources(game, "", date).is_empty(),
		"§12.6a①：边缘/点名源按方取（9 月 111 轴心 / 53 苏军），方名大小写无关，未知方返回空")
	var filtered := MergedTrace.usable(["M11.33", "M98.25", "M90.32"], {"M11.33": true, "M90.32": true})
	var filtered_arr := MergedTrace.usable(["M11.33", "M98.25", "M90.32"], ["M11.33", "M90.32"])
	expect.call((filtered["kept"] as Array) == ["M98.25"]
		and (filtered["blocked"] as Array) == ["M11.33", "M90.32"]
		and int(filtered["declared"]) == 3
		and (filtered_arr["kept"] as Array) == ["M98.25"],
		"§12.6b：源格内有未抵消敌 ZOC 即不可用（字典与格数组两种入参同口径，blocked 保持输入顺序）")
	var base := ["A", "B"]
	var merged := MergedTrace.merge_sources(base, ["B", "C", ""])
	expect.call(merged == ["A", "B", "C"] and base == ["A", "B"],
		"源集并入：去重、忽略空值、不改调用方数组")

	var env: Dictionary = MergedFuel.environment(game, MergedMovement.state_view(game, "axis"), "axis")
	var edge: Dictionary = env["edgeSources"]
	expect.call((edge["kept"] as Array).size() == 110
		and (edge["blocked"] as Array) == ["M108.0"]
		and (env["sources"] as Array).size() == 110
		and str(env.get("date", "")) == date,
		"§12.6a①+§12.6b 实盘装配：9 月轴心 111 个边缘/点名源里 1 个（M108.0）在未抵消敌 ZOC 下不可用，可供追溯的源 110 个，日期取 game.date")
	var net: RefCounted = env["network"]
	var traced: Array = []
	for want: String in ["M11.33", "M90.32", "M98.25"]:
		traced.append((net.call("trace", want, "wheel", {}) as Array).size() > 0)
	expect.call(traced == [true, true, true],
		"§12.6 线网生效：9 月轴心三个远离源格的格（M11.33 / M90.32 / M98.25）都能追溯补给——修边键前的旧装配在这三格全为空")

	var jan := Setup.open_merged("tfb-ttw", "january", 4321)
	if jan.ok:
		var jan_game: Dictionary = jan.value
		var jan_date := str(jan_game.get("date", ""))
		expect.call(jan_date == "1944-01-26"
			and MergedTrace.edge_sources(jan_game, "axis", jan_date).size() == 84
			and MergedTrace.edge_sources(jan_game, "soviet", jan_date).size() == 81,
			"日期闸门取开局日：1 月档 game.date=%s 的源表 84/81（不是 #222 用例里 1944-01-05 那档的 95/68）" % jan_date)
	else:
		expect.call(false, "追溯补给：1 月合并档可读（%s）" % str(jan.error))

	var crimea := Setup.open_merged("ttw-crimea", "september", 4321)
	if crimea.ok:
		var crm_env: Dictionary = MergedFuel.environment(crimea.value,
			MergedMovement.state_view(crimea.value, "axis"), "axis")
		var crm_edge: Dictionary = crm_env["edgeSources"]
		expect.call((crm_edge["kept"] as Array).size() == 75
			and (crm_edge["blocked"] as Array) == ["M108.31", "M109.31"]
			and (crm_env["sources"] as Array).size() == 89,
			"CRM 档同时装两路源：§12.6a① 边缘源 77 减 2 个 ZOC 压制的（M108.31 / M109.31）= 75，加上 §19.0e/CRM 1.1d 的 14 个可用港口源，共 89 格")
	else:
		expect.call(false, "追溯补给：TTW-CRM 档可读（%s）" % str(crimea.error))


static func _merged_logistics_cases(expect: Callable) -> void:
	var sept := Setup.open_merged("tfb-ttw", "september", 4321)
	if not sept.ok:
		expect.call(false, "物流台账：9 月合并档可读（%s）" % str(sept.error))
		return
	var game: Dictionary = sept.value
	var board: Dictionary = game.get("board", {})
	var hexes: Dictionary = (board.get("hexes", {}) as Dictionary)
	var sov_hq: Dictionary = MergedLogistics.front_hq_hexes(game, "soviet")
	var axis_hq: Dictionary = MergedLogistics.front_hq_hexes(game, "axis")
	expect.call(sov_hq.size() == 8 and axis_hq.is_empty()
		and sov_hq.has("M115.35") and sov_hq.has("M97.133")
		and not sov_hq.has("M121.29") and not sov_hq.has("M94.50"),
		"§13.3c 方面军 HQ 只认印面（第三冬 hqKind=front 4 枚 + TFB type=Front 4 枚 = 8 格）：9 月苏军含 3rd Ukr Front(M115.35) 与 1st Baltic Front(M97.133)，不含番号带 Front 的空军司令部格 M121.29/M94.50；轴心无方面军 HQ")

	var city_count := 0
	for raw_hex: Variant in hexes.keys():
		var cell: Variant = hexes[raw_hex]
		if not cell is Dictionary or not bool((cell as Dictionary).get("on_map", true)):
			continue
		if str((cell as Dictionary).get("city_level", "")) in MergedLogistics.CITY_LEVELS:
			city_count += 1
	var nodes: Dictionary = MergedLogistics.detrainable_nodes(game, "soviet")
	var nodes_ok := true
	for raw_hex: Variant in hexes.keys():
		var cell: Variant = hexes[raw_hex]
		if not cell is Dictionary or not bool((cell as Dictionary).get("on_map", true)):
			continue
		var city: bool = str((cell as Dictionary).get("city_level", "")) in MergedLogistics.CITY_LEVELS
		var hq: bool = sov_hq.has(str(raw_hex))
		if nodes.has(str(raw_hex)) != (city or hq):
			nodes_ok = false
			break
	expect.call(nodes_ok and nodes.size() == city_count + 8 - _merged_logistics_overlap(hexes, sov_hq),
		"§13.3c 可卸车节点 = 在盘城市格(%d) ∪ 本方在盘方面军 HQ 格(8)，逐格核对无多无少（共 %d 格）"
			% [city_count, nodes.size()])
	var rail: Dictionary = MergedLogistics.rail_hexes(game)
	var rail_only := ""
	for raw_hex: Variant in rail.keys():
		var hex := str(raw_hex)
		if hexes.has(hex) and not nodes.has(hex):
			rail_only = hex
			break
	expect.call(rail_only != "" and not MergedLogistics.is_detrainable_node(game, rail_only, "soviet"),
		"§13.3c 只压铁路的非城市非 HQ 格（%s）不是可卸车节点——修前把每个压铁路格都当卸货格" % rail_only)

	var env: Dictionary = MergedFuel.environment(game, MergedMovement.state_view(game, "soviet"), "soviet")
	var net: RefCounted = env["network"]
	var board_fn: Dictionary = net.get("_board") if net.get("_board") is Dictionary else {}
	var detrain: Callable = board_fn.get("detrainable", Callable())
	expect.call(detrain.is_valid() and rail_only != ""
		and not bool(detrain.call(rail_only))
		and bool(detrain.call("M115.35"))
		and bool(detrain.call("M97.133")),
		"merged_fuel.environment 的 board.detrainable 已接节点判定：压铁路非节点(%s)为假，方面军 HQ 格 M115.35 / M97.133 为真" % rail_only)

	var sov_rows: Array = MergedLogistics.train_unload_ledger(game, "soviet")
	var axis_rows: Array = MergedLogistics.train_unload_ledger(game, "axis")
	var sov_unload: Array = MergedLogistics.train_unload_hexes(game, "soviet")
	var ledger_ok := sov_rows.size() == 436 and sov_unload.size() == 59
	var unload_from_rows: Array = []
	var front_rows := 0
	for raw_row: Variant in sov_rows:
		var row: Dictionary = raw_row
		var hex := str(row.get("hex", ""))
		if not rail.has(hex) or not nodes.has(hex):
			ledger_ok = false
			break
		if bool(row.get("unload", false)) != (bool(row.get("controlled", false)) and str(row.get("owner", "")) == "soviet"):
			ledger_ok = false
			break
		if bool(row.get("controlled", false)) != (str(row.get("owner", "")) == "soviet"):
			ledger_ok = false
			break
		if bool(row.get("frontHq", false)):
			front_rows += 1
		if bool(row.get("unload", false)):
			unload_from_rows.append(hex)
	expect.call(ledger_ok and unload_from_rows == sov_unload and front_rows >= 8
		and axis_rows.size() == 432 and (MergedLogistics.train_unload_hexes(game, "axis") as Array).size() == 377,
		"§13.3c 火车卸货格台账：9 月苏军压轨节点 436 行（其中本方控制可卸 59 格，含 %d 个方面军 HQ 行），轴心 432 行（可卸 377）；unload 恒等于 controlled，未受控节点保留在表里但不进可卸格表" % front_rows)

	var sov_tp: Array = MergedLogistics.transport_point_ledger(game, "soviet")
	var axis_tp: Array = MergedLogistics.transport_point_ledger(game, "axis")
	var tp_ok: bool = sov_tp.size() == 12 and axis_tp.size() == 3
	var tp_refs := {}
	for raw_row: Variant in sov_tp:
		var row: Dictionary = raw_row
		tp_refs[str(row.get("ref", ""))] = true
		if int(row.get("points", 0)) != 1 or float(row.get("extenderRange", -1.0)) != 0.0 \
				or bool(row.get("flippable", true)) or bool(row.get("organic", true)) \
				or str(row.get("mobility", "")) == "":
			tp_ok = false
	for raw_row: Variant in axis_tp:
		var row: Dictionary = raw_row
		tp_refs[str(row.get("ref", ""))] = true
		if int(row.get("points", 0)) != 1 or float(row.get("extenderRange", -1.0)) != 0.0:
			tp_ok = false
	expect.call(tp_ok and tp_refs.has("Sov Truck") and tp_refs.has("Sov Wagon") and tp_refs.has("Axis Wagon"),
		"§12.7a 运输点数台账：9 月在盘 12 苏军 + 3 轴心件，合并快照已补回印刷点数（均 1 点、非编内卡车、无延补队面故 flippable=false、extenderRange=0）")
	expect.call((MergedLogistics.extender_ledger(game, "soviet") as Array).is_empty()
		and (MergedLogistics.extender_links(game, "soviet") as Array).is_empty()
		and (net.get("_extenders") as Array).is_empty(),
		"§12.7 无在盘带 extender 事实的件时，台账/links/network._extenders 全为空（12.7d 翻面动作未接）")

	var uid := str((sov_tp[0] as Dictionary).get("id", ""))
	var tp_hex := str((sov_tp[0] as Dictionary).get("hex", ""))
	var tp_unit: Dictionary = (game.units as Dictionary).get(uid, {})
	tp_unit["extender"] = {"range": 20, "kind": "wheel"}
	var links: Array = MergedLogistics.extender_links(game, "soviet")
	var led: Array = MergedLogistics.extender_ledger(game, "soviet")
	var env2: Dictionary = MergedFuel.environment(game, MergedMovement.state_view(game, "soviet"), "soviet")
	var net2: RefCounted = env2["network"]
	var net_ext: Array = net2.get("_extenders") if net2.get("_extenders") is Array else []
	net2.call("connect_sources")
	var src2: Variant = net2.get("_sources")
	var src_has: bool = src2 is Dictionary and (src2 as Dictionary).has(tp_hex)
	expect.call(led.size() == 1 and str((led[0] as Dictionary).get("mobility", "")) == "wheel"
		and float((led[0] as Dictionary).get("range", 0.0)) == 20.0
		and bool((led[0] as Dictionary).get("ste", true)) == false
		and links == [{"id": uid, "hex": tp_hex, "range": 20.0, "mobility": "wheel"}]
		and net_ext == links and src_has,
		"§12.7a–c 延补队接线：给在盘运输点(%s@%s)注入 extender {range:20,kind:wheel} 后，台账/links/network._extenders 同步出一项，connect_sources 后该格成为补给源" % [uid, tp_hex])
	tp_unit.erase("extender")

	var jan := Setup.open_merged("tfb-ttw", "january", 4321)
	if jan.ok:
		var jg: Dictionary = jan.value
		expect.call(MergedLogistics.front_hq_hexes(jg, "soviet").size() == 8
			and (MergedLogistics.detrainable_nodes(jg, "soviet") as Dictionary).size() == 578
			and (MergedLogistics.train_unload_ledger(jg, "soviet") as Array).size() == 435
			and (MergedLogistics.train_unload_hexes(jg, "soviet") as Array).size() == 95
			and (MergedLogistics.transport_point_ledger(jg, "soviet") as Array).is_empty(),
			"1 月档同口径：苏军节点 578、台账 435 行（可卸 95）、运输点尚未到场故台账 0 件")
	else:
		expect.call(false, "物流台账：1 月合并档可读（%s）" % str(jan.error))

	var crm := Setup.open_merged("ttw-crimea", "september", 4321)
	if crm.ok:
		var cg: Dictionary = crm.value
		var crm_hq: Dictionary = MergedLogistics.front_hq_hexes(cg, "soviet")
		expect.call(crm_hq.size() == 5 and crm_hq.has("M132.2") and not crm_hq.has("M132.9")
			and (MergedLogistics.detrainable_nodes(cg, "soviet") as Dictionary).size() == 271
			and (MergedLogistics.train_unload_ledger(cg, "soviet") as Array).size() == 200
			and (MergedLogistics.train_unload_hexes(cg, "soviet") as Array).size() == 46
			and (MergedLogistics.train_unload_ledger(cg, "axis") as Array).size() == 197
			and (MergedLogistics.train_unload_hexes(cg, "axis") as Array).size() == 154
			and (MergedLogistics.transport_point_ledger(cg, "soviet") as Array).size() == 12
			and (MergedLogistics.transport_point_ledger(cg, "axis") as Array).size() == 3,
			"克里米亚档：方面军 HQ 认印面 HQ Coastal Front(M132.2) 1 枚（+第三冬 4 枚=5 格），不含空军标记 M132.9；苏军节点 271/台账 200（可卸 46）、轴心 197（可卸 154）、运输点 12/3")
	else:
		expect.call(false, "物流台账：TTW-CRM 档可读（%s）" % str(crm.error))


## 城市格与方面军 HQ 格重叠计数（节点数 = 城市 ∪ HQ = 城市 + HQ − 重叠）。
static func _merged_logistics_overlap(hexes: Dictionary, hq_hexes: Dictionary) -> int:
	var n := 0
	for raw_hex: Variant in hq_hexes.keys():
		var cell: Variant = hexes.get(str(raw_hex))
		if cell is Dictionary and str((cell as Dictionary).get("city_level", "")) in MergedLogistics.CITY_LEVELS:
			n += 1
	return n


static func _merged_tec_from(key: String) -> String:
	var parts := key.split("|")
	return str(parts[0]) if parts.size() == 2 else ""


static func _merged_tec_to(key: String) -> String:
	var parts := key.split("|")
	return str(parts[1]) if parts.size() == 2 else ""


static func _merged_tec_step(board: Dictionary, tables: Dictionary, key: String, mobility: String,
		weather: String, overlay: Dictionary = {}) -> Variant:
	if key == "":
		return null
	return MergedTec.step_cost(board, tables, _merged_tec_from(key), _merged_tec_to(key),
		mobility, weather, overlay)


static func _merged_unit(setup: Dictionary, source_db: String, ref: String) -> Dictionary:
	for raw: Variant in setup.units:
		var row: Dictionary = raw
		if str(row.get("source_db", "")) == source_db and str(row.get("ref", "")) == ref:
			return row
	return {}


static func _merged_air_row(setup: Dictionary, source_db: String, ref: String) -> Dictionary:
	for raw: Variant in setup.air:
		var row: Dictionary = raw
		if str(row.get("source_db", "")) == source_db and str(row.get("ref", "")) == ref:
			return row
	return {}


static func _merged_piece_for(od: Dictionary, row: Dictionary) -> Dictionary:
	if row.is_empty():
		return {}
	return od.unitDefinitions.get(str(row.get("unitId", "")), {})


static func _merged_tfb_ttw(september: Dictionary, january: Dictionary, expect: Callable) -> void:
	var sep_weather: Dictionary = september.weatherByGroup
	var jan_weather: Dictionary = january.weatherByGroup
	expect.call(sep_weather["tfb"].ground == "dry" and sep_weather["tfb"].flight == "normal"
		and not bool(sep_weather["tfb"].get("ice", false))
		and sep_weather["third-winter"].ground == "dry" and sep_weather["third-winter"].flight == "normal"
		and jan_weather["tfb"].ground == "freeze" and jan_weather["tfb"].flight == "none"
		and bool(jan_weather["tfb"].ice)
		and jan_weather["third-winter"].ground == "freeze" and jan_weather["third-winter"].flight == "none",
		"TFB-TTW 9 月 Dry/Normal、1 月 Freeze/No Flight 且 TFB 河流结冰；两地图组首回合天气各自生效")
	var sep_obj: Dictionary = september.openingData.objectives
	var jan_obj: Dictionary = january.openingData.objectives
	expect.call(str(sep_obj.get("result", "")) == "two-games" and int(sep_obj.terminal.turn) == 63
		and not (sep_obj.thirdWinter as Dictionary).is_empty() and not (sep_obj.tfb as Dictionary).is_empty()
		and str(jan_obj.get("result", "")) == "two-games" and int(jan_obj.terminal.turn) == 27
		and not (jan_obj.thirdWinter as Dictionary).is_empty() and not (jan_obj.tfb as Dictionary).is_empty(),
		"TFB-TTW 两开局终局回合为 63 / 27，各自携带 TFB 与第三冬胜负配置并分别结算")
	var sep_board: Dictionary = september.board
	var sep_ttw := _merged_unit(september.openingData.setup, "ttw", "Sov 42 AT Bde")
	var sep_tfb := _merged_unit(september.openingData.setup, "tfb", "Sov 58 Rifle Div")
	expect.call(not sep_ttw.is_empty() and sep_ttw.at == {"map": "D", "col": 53, "row": 35}
		and sep_ttw.worldHex == Map.to_world(sep_board, "third-winter", "D53.35")
		and not sep_tfb.is_empty() and sep_tfb.at == {"map": "D", "col": 30, "row": 35}
		and sep_tfb.worldHex == Map.to_world(sep_board, "tfb", "D30.35"),
		"TTW B53.1 与 TFB B30.1 接缝印刷格均归并到封版保留侧 D53.35 / D30.35 且世界格一致")
	var jan_board: Dictionary = january.board
	var jan_ttw := _merged_unit(january.openingData.setup, "ttw", "Sov 1 Gd Abn Div")
	var jan_tfb := _merged_unit(january.openingData.setup, "tfb", "Sov 192 Rifle Div")
	expect.call(not jan_ttw.is_empty() and jan_ttw.at == {"map": "D", "col": 19, "row": 34}
		and jan_ttw.worldHex == Map.to_world(jan_board, "third-winter", "D19.34")
		and not jan_tfb.is_empty() and jan_tfb.at == {"map": "D", "col": 22, "row": 35}
		and jan_tfb.worldHex == Map.to_world(jan_board, "tfb", "D22.35"),
		"1 月 TTW B19.0 与 TFB B22.1 接缝印刷格归并到 D19.34 / D22.35")
	var sep_box := _merged_unit(september.openingData.setup, "ttw", "Sov 4.Gd Cav Corps")
	var jan_box := _merged_unit(january.openingData.setup, "ttw", "Sov HQ 2nd Tank Army")
	expect.call(not sep_box.is_empty() and str(sep_box.get("rvgkBox", "")) == "RVGK-1"
		and not sep_box.has("at") and not sep_box.has("worldHex")
		and not jan_box.is_empty() and str(jan_box.get("rvgkBox", "")) == "RVGK-1"
		and not jan_box.has("at") and not jan_box.has("worldHex"),
		"TTW 初设 RVGK 盒内单位保留 rvgkBox，不写入 at/worldHex")
	var sep_air_row := _merged_air_row(september.openingData.setup, "tfb", "Sov La.5 18th Air Army")
	var sep_air := _merged_piece_for(september.openingData, sep_air_row)
	var sep_air_stats: Dictionary = sep_air.get("stats", {})
	var sep_air_front: Dictionary = sep_air_stats.get("front", {})
	var sep_air_back: Dictionary = sep_air_stats.get("back", {})
	var sep_pj_row := _merged_unit(september.openingData.setup, "tfb", "Ge 474 PJ Bn")
	var sep_pj := _merged_piece_for(september.openingData, sep_pj_row)
	var sep_pj_stats: Dictionary = sep_pj.get("stats", {})
	var jan_air_row := _merged_air_row(january.openingData.setup, "tfb", "Sov La.5 18th Air Army")
	var jan_air := _merged_piece_for(january.openingData, jan_air_row)
	var jan_air_stats: Dictionary = jan_air.get("stats", {})
	expect.call(not sep_air.is_empty() and str(sep_air.get("kind", "")) == "aircraft"
		and int(sep_air_stats.get("airCombat", -1)) == 4 and int(sep_air_stats.get("bombing", -1)) == 3
		and str(sep_air_front.get("air_combat", "")) == "4" and str(sep_air_front.get("bombing", "")) == "3"
		and str(sep_air_back.get("air_combat", "")) == "3" and str(sep_air_back.get("bombing", "")) == "2"
		and not sep_pj.is_empty() and (sep_pj_stats.get("abilities", []) as Array).has("attack_only_defense")
		and not jan_air.is_empty() and str(jan_air.get("kind", "")) == "aircraft"
		and int(jan_air_stats.get("airCombat", -1)) == 4,
		"TFB 快照飞机定义改为 aircraft 并保留空战/轰炸/背面值，带能力单位保留 abilities")
	var sep_board_groups: Dictionary = september.openingData.weather.groups
	expect.call(str(sep_board_groups.tfb.roll) == "separate" and str(sep_board_groups["third-winter"].roll) == "shared"
		and int(sep_board_groups.size()) == 2 and not bool(sep_board_groups.tfb.initial.get("ice", false)),
		"TFB-TTW 9 月天气元数据登记 TFB 独立掷骰、第三冬共用掷骰与各自首回合初始值")
	_merged_tfb_setup_extra(september.openingData.setup, 3, 1, 18, 17, expect)
	_merged_tfb_setup_extra(january.openingData.setup, 4, 0, 24, 12, expect)


static func _merged_markers_of(setup: Dictionary, source_db: String, suffix: String) -> Array:
	var rows: Array = []
	for raw: Variant in setup.markers:
		var row: Dictionary = raw
		if str(row.get("source_db", "")) == source_db and str(row.get("ref", "")).ends_with(suffix):
			rows.append(row)
	return rows


static func _merged_tfb_setup_extra(setup: Dictionary, air_markers: int, pending_air: int,
		alerts: int, groups: int, expect: Callable) -> void:
	var fixed := _merged_markers_of(setup, "tfb", "Air Army HQ Marker")
	var placed := 0
	for raw: Variant in fixed:
		var row: Dictionary = raw
		if str(row.get("kind", "")) == "air-army-hq" and str(row.get("worldHex", "")) != "":
			placed += 1
	var pending: Array = setup.get("tfbPendingAirMarkers", [])
	expect.call(fixed.size() == air_markers and placed == air_markers
		and pending.size() == pending_air
		and (pending_air == 0 or (str(pending[0].army) == "3rd"
			and str(pending[0].placement).contains("任选"))),
		"TFB 初设空军集团军 HQ 标记：固定落盘 %d 枚、待玩家任选 %d 枚" % [air_markers, pending_air])
	var alert_rows: Array = setup.get("tfbRandomAlerts", [])
	var alert_placed := 0
	for raw: Variant in alert_rows:
		if str((raw as Dictionary).get("worldHex", "")) != "":
			alert_placed += 1
	var group_rows: Array = setup.get("tfbFormationGroups", [])
	var group_placed := 0
	for raw: Variant in group_rows:
		if str((raw as Dictionary).get("worldHex", "")) != "":
			group_placed += 1
	expect.call(alert_rows.size() == alerts and alert_placed == alerts
		and group_rows.size() == groups and group_placed == groups,
		"TFB 初设随机 Alert %d 条与编成组 %d 条全部保留并投影到封版世界格" % [alerts, groups])


static func _merged_ttw_crimea(state: Dictionary, expect: Callable) -> void:
	var weather: Dictionary = state.weatherByGroup
	expect.call(weather["third-winter"].ground == "dry" and weather["third-winter"].flight == "normal"
		and weather.crimea.ground == "dry" and weather.crimea.flight == "normal"
		and not bool(weather.crimea.get("ice", false)),
		"TTW-Crimea 9 月首回合 A-D 与 F 图均为 Dry / Normal，F 图未冻结")
	var od: Dictionary = state.openingData
	var setup: Dictionary = od.setup
	var choices: Array = od.meta.combinedChoices
	expect.call(choices.size() == 1 and str(choices[0].kept.ref) == "Sov 6 Gd Tk Bde"
		and str(choices[0].kept.hex) == "D47.14" and str(choices[0].dropped.ref) == "Sov 6 Gd Tk Bde (yellow)"
		and str(choices[0].dropped.hex) == "F59.06",
		"TTW-Crimea 9 月重复的近卫坦克营按 §4.1 二选一：保留 TTW 版 D47.14、删除 CRM 版 F59.06")
	var yellow_on_map := false
	for raw: Variant in setup.units:
		if str((raw as Dictionary).get("ref", "")) == "Sov 6 Gd Tk Bde (yellow)":
			yellow_on_map = true
	var kept := _merged_unit(setup, "ttw", "Sov 6 Gd Tk Bde")
	expect.call(not yellow_on_map and not kept.is_empty() and kept.at == {"map": "D", "col": 47, "row": 14},
		"CRM 版黄色近卫坦克营不在盘面，TTW 版近卫坦克营留在 D47.14")
	expect.call((od.transfers as Array).size() == 3
		and str(od.transfers[0].division) == "73" and str(od.transfers[0].arrivalDate) == "1943-12-08"
		and str(od.transfers[1].division) == "336" and str(od.transfers[1].arrivalDate) == "1944-01-12"
		and str(od.transfers[2].division) == "111" and str(od.transfers[2].arrivalDate) == "1944-01-29"
		and str(od.transfers[2].arrivalRef) == "Ge 111 Inf Div" and int(od.transfers[2].stepsLost) == 1
		and str(od.transfers[2].withdrawalDate) == "1944-01-05",
		"TTW-Crimea 9 月按 CRM Playbook p.16 登记 73/336/111 三师克里米亚到达（111 于 1944-01-29 抵达、减一阶，1944-01-05 从第三冬撤出）")
	expect.call(int(setup.ignoredCrimeaConditional.count) == 7 and od.transfers.size() == 3
		and od.objectives.result == "third-winter-plus-sevastopol"
		and int(od.objectives.crimeaBonus.vp) == 2
		and (od.objectives.crimeaBonus.hexes as Array).has("F10.04")
		and (od.objectives.crimeaBonus.hexes as Array).has("F11.05")
		and od.has("ttwScoring") and not (od.ttwScoring as Dictionary).is_empty(),
		"TTW-Crimea 9 月忽略 7 块 4th Ukrainian conditional，终局采用第三冬胜负并附加塞瓦斯托波尔双格 +2 VP")
	var box_unit := _merged_unit(setup, "ttw", "Sov 4.Gd Cav Corps")
	expect.call(not box_unit.is_empty() and str(box_unit.get("rvgkBox", "")) == "RVGK-1"
		and not box_unit.has("at") and not box_unit.has("worldHex"),
		"TTW-Crimea 9 月 TTW RVGK 盒内单位保留 rvgkBox，不落入盘面")
	var fw_row := _merged_air_row(setup, "crimea", "Ge Fw.190A")
	var fw := _merged_piece_for(od, fw_row)
	var fw_stats: Dictionary = fw.get("stats", {})
	var fw_front: Dictionary = fw_stats.get("front", {})
	var fw_back: Dictionary = fw_stats.get("back", {})
	var flak_row := _merged_unit(setup, "crimea", "Ge 86 Lw Flak Bn")
	var flak := _merged_piece_for(od, flak_row)
	var flak_stats: Dictionary = flak.get("stats", {})
	expect.call(not fw_row.is_empty() and str(fw_row.get("side", "")) == "axis"
		and not fw.is_empty() and str(fw.get("kind", "")) == "aircraft" and str(fw.get("side", "")) == "axis"
		and int(fw_stats.get("airCombat", -1)) == 5 and int(fw_stats.get("bombing", -1)) == 1
		and str(fw_front.get("air_combat", "")) == "5" and str(fw_front.get("bombing", "")) == "1"
		and str(fw_back.get("air_combat", "")) == "4" and str(fw_back.get("bombing", "")) == "0"
		and str(fw_stats.get("faction", "")) == "AXIS"
		and not flak.is_empty() and str((flak_stats.get("back", {}) as Dictionary).get("A", "")) == "(2)",
		"CRIMEA 快照飞机定义改为 aircraft 并补阵营/空战/轰炸/背面值，地面定义保留 back")


static func _merged_campaign_cases(expect: Callable) -> void:
	_merged_campaign_case("tfb-ttw", "september", {
		"start": "1943-09-26", "next": "1943-09-29", "end": "1944-04-26", "turns": 63,
		"units": 1578, "placed": 1492, "boxed": 86, "air": 189, "air_on_map": 3, "markers": 265,
		"blocks1": 5, "entries1": 9, "soviet_blocks": 3, "soviet_entries": 6,
		"axis_blocks": 2, "axis_entries": 3,
		"all_blocks": 301, "all_entries": 969, "nonpiece_entries": 36,
		"empty_channels": 0, "empty_notes": 0,
		"box_ref": "Sov 4.Gd Cav Corps", "onmap_ref": "Sov 50 Rifle Div", "result": "two-games",
	}, expect)
	_merged_campaign_case("tfb-ttw", "january", {
		"start": "1944-01-26", "next": "1944-01-29", "end": "1944-04-26", "turns": 27,
		"units": 1609, "placed": 1534, "boxed": 75, "air": 196, "air_on_map": 4, "markers": 283,
		"blocks1": 2, "entries1": 15, "soviet_blocks": 2, "soviet_entries": 15,
		"axis_blocks": 0, "axis_entries": 0,
		"all_blocks": 118, "all_entries": 437, "nonpiece_entries": 12,
		"empty_channels": 0, "empty_notes": 1,
		"box_ref": "Sov HQ 2nd Tank Army", "onmap_ref": "Sov 192 Rifle Div", "result": "two-games",
	}, expect)
	_merged_campaign_case("ttw-crimea", "september", {
		"start": "1943-09-26", "next": "1943-09-29", "end": "1944-04-26", "turns": 63,
		"units": 1012, "placed": 926, "boxed": 86, "air": 117, "air_on_map": 3, "markers": 179,
		"blocks1": 3, "entries1": 4, "soviet_blocks": 1, "soviet_entries": 1,
		"axis_blocks": 2, "axis_entries": 3,
		"all_blocks": 173, "all_entries": 708, "nonpiece_entries": 0,
		"empty_channels": 23, "empty_notes": 0,
		"box_ref": "Sov 4.Gd Cav Corps", "onmap_ref": "Sov 6 Gd Tk Bde", "result": "third-winter-plus-sevastopol",
	}, expect)
	var jan_state := Setup.prepare("ttw-crimea", "january", 4321)
	if jan_state.ok:
		var rejected := MergedCampaign.build(jan_state.value)
		expect.call(not rejected.ok and str(rejected.get("errorCode", "")) == "link:campaign-opening",
			"1 月 06 联动不走正式合并快照回合机")
	var gomel := Setup.open_merged("tfb-ttw", "gomel-kiev", 4321)
	expect.call(not gomel.ok and str(gomel.get("errorCode", "")) == "link:campaign-opening",
		"戈梅利–基辅独立剧本不冒充正式合并快照开局")
	var missing_game := {"over": false, "phase": "reinforcement", "activeSide": "soviet", "date": "1943-09-26", "arrivalLog": {},
		"arrivalsByDate": {"1943-09-26": [{"date": "1943-09-26", "side": "soviet", "phase": "reinforce",
			"channel": "any", "source_db": "tfb", "entries": [
				{"unitId": "mc:u:missing", "ref": "Ghost Unit", "note": "x", "kind": "unit"}]}]},
		"openingUnitDefinitions": {}}
	var missing_queue := MergedCampaign.arrival_blocks(missing_game)
	var missing_entry: Dictionary = (missing_queue[0] as Dictionary).entries[0] if missing_queue.size() == 1 else {}
	expect.call(not missing_entry.is_empty() and bool(missing_entry.get("definitionMissing", false))
		and str(missing_entry.get("kind", "")) == "unit",
		"到达待办对带具体 ref/unitId 但缺定义的条目仍标 definitionMissing=true")


static func _merged_campaign_case(map_id: String, opening_id: String, spec: Dictionary, expect: Callable) -> void:
	var opened := Setup.open_merged(map_id, opening_id, 4321)
	expect.call(opened.ok, "合并回合机可装配 %s/%s" % [map_id, opening_id])
	if not opened.ok:
		return
	var g: Dictionary = opened.value
	var board: Dictionary = g.board
	var groups: Array = ["tfb", "third-winter"] if map_id == "tfb-ttw" else ["third-winter", "crimea"]
	var tail := "%s/%s" % [map_id, opening_id]
	expect.call(str(g.campaignId) == tail and int(g.turn) == 1 and str(g.date) == str(spec.start)
		and str(g.activeSide) == "soviet" and str(g.firstSide) == "soviet" and str(g.secondSide) == "axis"
		and not bool(g.over) and not bool(g.terminalReached)
		and (g.groups as Array) == groups and (g.turnDates as Array).size() == int(spec.turns)
		and str((g.turnDates as Array)[-1]) == str(spec.end),
		"%s 首回合从 %s 开始、苏方先手、地图组 %s 与 %d 回合日历齐全" % [tail, spec.start, str(groups), int(spec.turns)])
	var boxed_seen := 0
	var box_bad := 0
	var rvgk_total := 0
	var bad_hex := 0
	for raw_box: Variant in g.rvgkBoxes:
		rvgk_total += ((g.rvgkBoxes as Dictionary)[raw_box] as Array).size()
	for raw: Variant in (g.units as Dictionary).values():
		var unit: Dictionary = raw
		var hex := str(unit.get("hex", ""))
		if str(unit.get("status", "")) == "box":
			boxed_seen += 1
			if hex != "" or str(unit.get("rvgkBox", "")) not in ["RVGK-1", "RVGK-2"] \
					or not (g.rvgkBoxes as Dictionary).has(str(unit.get("rvgkBox", ""))):
				box_bad += 1
		elif hex != "" and not (board.hexes as Dictionary).has(hex):
			bad_hex += 1
	for raw: Variant in (g.aircraft as Dictionary).values():
		var plane: Dictionary = raw
		if not (board.hexes as Dictionary).has(str(plane.get("hex", ""))):
			bad_hex += 1
	for raw: Variant in g.markers:
		var marker: Dictionary = raw
		if not (board.hexes as Dictionary).has(str(marker.get("hex", ""))):
			bad_hex += 1
	expect.call((g.units as Dictionary).size() == int(spec.units) and int(g.placedUnitCount) == int(spec.placed)
		and int(g.boxedUnitCount) == int(spec.boxed) and int(g.unplacedUnitCount) == 0
		and boxed_seen == int(spec.boxed) and rvgk_total == int(spec.boxed) and box_bad == 0
		and int(g.unitMissingDefinitions) == 0 and bad_hex == 0,
		"%s 装配 %d 地面单位（盘面 %d / RVGK 盒 %d / 未落位 0），盒内单位不落盘且定义无缺失" % [
			tail, int(spec.units), int(spec.placed), int(spec.boxed)])
	var pool_bad := 0
	for raw: Variant in g.airPool:
		var plane: Dictionary = raw
		if str(plane.get("placement", "")) not in ["pool", "any_airbase"] or str(plane.get("hex", "")) != "":
			pool_bad += 1
	expect.call((g.aircraft as Dictionary).size() == int(spec.air_on_map)
		and (g.airPool as Array).size() == int(spec.air) - int(spec.air_on_map)
		and (g.aircraft as Dictionary).size() + (g.airPool as Array).size() == int(spec.air)
		and pool_bad == 0 and (g.markers as Array).size() == int(spec.markers)
		and (g.hexControl as Dictionary).size() == 211,
		"%s 装配飞机 %d（落盘 %d / 池 %d）与标记 %d，初始控制 211 格" % [
			tail, int(spec.air), int(spec.air_on_map), int(spec.air) - int(spec.air_on_map), int(spec.markers)])
	expect.call(not (g.setupRefs as Dictionary).has(str(spec.box_ref))
		and (g.setupRefs as Dictionary).has(str(spec.onmap_ref))
		and not (g.rvgkBoxes as Dictionary).is_empty(),
		"%s 初设已提供集合只含盘面单位（盒内 %s 不入集合、盘面 %s 入集合）" % [tail, spec.box_ref, spec.onmap_ref])
	var expected_blocks1 := _merged_entry_count(g.arrivalsByDate.get(str(spec.start), []))
	expect.call(int(g.turnArrivals.turn) == 1 and str(g.turnArrivals.date) == str(spec.start)
		and (g.turnArrivals.blocks as Array).size() == int(spec.blocks1)
		and int(g.turnArrivals.entries) == int(spec.entries1) and expected_blocks1 == int(spec.entries1),
		"%s 首回合到达待办 %d 块 / %d 条" % [tail, int(spec.blocks1), int(spec.entries1)])
	var pending := MergedCampaign.arrival_blocks(g)
	var pending_entries := _merged_pending_entries(pending)
	expect.call(pending.size() == int(spec.soviet_blocks) and pending_entries == int(spec.soviet_entries)
		and _merged_pending_bad(pending, "soviet") == 0,
		"%s 首回合苏方到达待办 %d 块 / %d 条，条目定义齐全且按行动方过滤" % [tail, int(spec.soviet_blocks), int(spec.soviet_entries)])
	if not pending.is_empty():
		var first_key := str((pending[0] as Dictionary).get("key", ""))
		(g.arrivalLog as Dictionary)[first_key] = {"skipped": true}
		expect.call(MergedCampaign.arrival_blocks(g).size() == pending.size() - 1,
			"%s 已记 arrivalLog 的到达块从待办队列跳过" % tail)
		(g.arrivalLog as Dictionary).erase(first_key)
	var flip := MergedCampaign.end_player_turn(g)
	expect.call(flip.ok and str(g.activeSide) == "axis" and int(g.turn) == 1 and str(g.date) == str(spec.start),
		"%s 苏方结束后轮到轴心方且回合号/日期不变" % tail)
	var axis_pending := MergedCampaign.arrival_blocks(g)
	expect.call(axis_pending.size() == int(spec.axis_blocks) and _merged_pending_entries(axis_pending) == int(spec.axis_entries)
		and _merged_pending_bad(axis_pending, "axis") == 0,
		"%s 首回合轴心方到达待办 %d 块 / %d 条，条目定义齐全且按行动方过滤" % [tail, int(spec.axis_blocks), int(spec.axis_entries)])
	var audit := _merged_arrival_audit(g)
	expect.call(int(audit.blocks) == int(spec.all_blocks) and int(audit.entries) == int(spec.all_entries)
		and int(audit.nonpiece) == int(spec.nonpiece_entries) and int(audit.empty_channels) == int(spec.empty_channels)
		and int(audit.empty_notes) == int(spec.empty_notes) and int(audit.bad_text) == 0
		and int(audit.bad_kind) == 0 and int(audit.bad_missing) == 0,
		"%s 全回合到达块 %d / 条目 %d 无 <null>、空 kind 或非算子条目误报定义缺失（非算子 %d / 空 channel %d / 空 note %d）" % [
			tail, int(spec.all_blocks), int(spec.all_entries), int(spec.nonpiece_entries),
			int(spec.empty_channels), int(spec.empty_notes)])
	if map_id == "tfb-ttw" and opening_id == "september":
		var reach_cb := func(s: Dictionary, d: String) -> Dictionary:
			return Setup.next_weather(s, d)
		var reach_g: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
		var reach_guard := 0
		while str(reach_g.date) != "1943-10-12" and reach_guard < 20:
			var reach_step := MergedCampaign.end_player_turn(reach_g, reach_cb)
			if not reach_step.ok:
				break
			reach_g = reach_step.value
			reach_guard += 1
		var points_ok := false
		for raw_block: Variant in MergedCampaign.arrival_blocks(reach_g):
			var block: Dictionary = raw_block
			if str(block.get("key", "")) != "1943-10-12|soviet|2":
				continue
			for raw_entry: Variant in block.get("entries", []):
				var entry: Dictionary = raw_entry
				if str(entry.get("note", "")) == "src: 2 Truck Points":
					points_ok = str(entry.get("ref", "")) == "" and str(entry.get("kind", "")) == "points" \
						and not bool(entry.get("definitionMissing", true))
		expect.call(points_ok,
			"9 月联动推进到第 6 回合 1943-10-12，苏军到达待办 Truck Points 无 ref 条目 ref 空/kind=points/不误标定义缺失")
	if map_id == "tfb-ttw" and opening_id == "january":
		var jan_day: Dictionary = g.duplicate(false)
		jan_day["date"] = "1944-04-05"
		var equipment_ok := false
		for raw_block: Variant in MergedCampaign.arrival_blocks(jan_day, "axis"):
			for raw_entry: Variant in ((raw_block as Dictionary).get("entries", []) as Array):
				var entry: Dictionary = raw_entry
				if str(entry.get("kind", "")) == "equipment":
					equipment_ok = str(entry.get("ref", "")) == "" and str(entry.get("note", "")) == "" \
						and not bool(entry.get("definitionMissing", true))
		expect.call(equipment_ok,
			"1 月联动 1944-04-05 轴心 equipment 到达条目 ref/note 空值不输出 <null>、kind=counterKind 且不误标定义缺失")
	if map_id == "ttw-crimea" and opening_id == "september":
		var crm_day: Dictionary = g.duplicate(false)
		crm_day["date"] = "1943-10-05"
		var empty_channel_ok := false
		for raw_block: Variant in MergedCampaign.arrival_blocks(crm_day, "soviet"):
			var block: Dictionary = raw_block
			if str(block.get("channel", "")) == "" and str(block.get("phase", "")) != "":
				empty_channel_ok = true
		expect.call(empty_channel_ok,
			"克里米亚 9 月 1943-10-05 苏军到达块 channel 为 null 时输出空串而非 <null>")

	var weather_cb := func(s: Dictionary, d: String) -> Dictionary:
		return Setup.next_weather(s, d)
	var wg: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
	var reference := Setup.next_weather(wg, str(spec.next))
	expect.call(reference.ok, "%s 第二回合双组天气参考推进可计算" % tail)
	MergedCampaign.end_player_turn(wg)
	var old_log_size := (wg.historyLog as Array).size()
	var advanced := MergedCampaign.end_player_turn(wg, weather_cb)
	expect.call(advanced.ok and int(wg.turn) == 1 and str(wg.date) == str(spec.start)
		and (wg.historyLog as Array).size() == old_log_size,
		"%s 完整回合推进返回新状态，不改写调用方旧回合字典/日志" % tail)
	if advanced.ok and reference.ok:
		var wnext: Dictionary = advanced.value
		var weather_ok := true
		for group: String in groups:
			if not (wnext.weatherByGroup as Dictionary).has(group) or not wnext.weatherByGroup[group] is Dictionary:
				weather_ok = false
		var next_blocks: Array = wnext.arrivalsByDate.get(str(spec.next), []) if wnext.arrivalsByDate.has(str(spec.next)) else []
		var wlog: Array = wnext.historyLog if wnext.get("historyLog") is Array else []
		var last_log: Dictionary = wlog[-1] if not wlog.is_empty() and wlog[-1] is Dictionary else {}
		expect.call(int(wnext.turn) == 2 and str(wnext.date) == str(spec.next) and str(wnext.activeSide) == "soviet"
			and str(wnext.firstSide) == "soviet" and weather_ok
			and wnext.weatherByGroup == reference.value.weatherByGroup
			and wnext.weatherRolls == reference.value.weatherRolls
			and str(wnext.turnArrivals.date) == str(spec.next)
			and (wnext.turnArrivals.blocks as Array).size() == next_blocks.size()
			and int(wnext.turnArrivals.entries) == _merged_entry_count(next_blocks)
			and str(last_log.get("event", "")) == "turn-begin" and int(last_log.get("turn", 0)) == 2,
			"%s 回合结束经天气回调进入 %s，双组天气/骰序与参考推进一致并刷新到达待办" % [tail, spec.next])
	var mg: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
	MergedCampaign.end_player_turn(mg)
	var missing := MergedCampaign.end_player_turn(mg)
	expect.call(not missing.ok and str(missing.get("errorCode", "")) == "link:campaign-weather-callback"
		and int(mg.turn) == 1 and str(mg.date) == str(spec.start) and str(mg.activeSide) == "axis",
		"%s 缺天气回调时拒绝进入下一回合，仍停在第 1 回合轴心方" % tail)
	var bg: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
	MergedCampaign.end_player_turn(bg)
	var bad_cb := func(_s: Dictionary, _d: String) -> Dictionary:
		return Result.failure("test:weather", "boom")
	var bad := MergedCampaign.end_player_turn(bg, bad_cb)
	expect.call(not bad.ok and str(bad.get("errorCode", "")) == "test:weather"
		and int(bg.turn) == 1 and str(bg.date) == str(spec.start) and str(bg.activeSide) == "axis",
		"%s 天气回调失败时不推进回合也不改写原状态" % tail)
	var wg2: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
	MergedCampaign.end_player_turn(wg2)
	var wrong_cb := func(s: Dictionary, _d: String) -> Dictionary:
		return Result.success({"campaignId": str(s.campaignId), "turn": 99, "date": "1900-01-01",
			"weatherByGroup": s.weatherByGroup, "units": s.units, "hexControl": s.hexControl})
	var wrong := MergedCampaign.end_player_turn(wg2, wrong_cb)
	expect.call(not wrong.ok and str(wrong.get("errorCode", "")) == "link:campaign-weather"
		and str(wg2.date) == str(spec.start) and str(wg2.activeSide) == "axis",
		"%s 天气回调返回错日期/回合时按 link:campaign-weather 拒收" % tail)

	var tg: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
	var tt := int((tg.objectives as Dictionary).terminal.turn)
	tg["turn"] = tt
	tg["date"] = str((tg.turnDates as Array)[tt - 1])
	tg["activeSide"] = str(tg.secondSide)
	tg["phasing"] = str(tg.secondSide)
	(tg.cursor as Dictionary)["phasing"] = str(tg.secondSide)
	var called := [false]
	var probe_cb := func(s: Dictionary, d: String) -> Dictionary:
		called[0] = true
		return Setup.next_weather(s, d)
	var term := MergedCampaign.end_player_turn(tg, probe_cb)
	var term_outcome: Dictionary = tg.outcome if tg.outcome is Dictionary else {}
	expect.call(term.ok and bool(tg.over) and bool(tg.terminalReached)
		and str(term_outcome.get("status", "")) == "scored" and int(term_outcome.get("turn", 0)) == tt
		and str(term_outcome.get("result", "")) == str(spec.result) and not bool(called[0])
		and _merged_components_ok(term_outcome, map_id)
		and str(tg.activeSide) == "soviet",
		"%s 第 %d 回合收口结算终局（%s），第三冬档已出、TFB/CRM 未接项如实标注，不再调用天气回调" % [tail, tt, spec.result])
	var after_over := MergedCampaign.end_player_turn(tg, probe_cb)
	expect.call(not after_over.ok and str(after_over.get("errorCode", "")) == "link:campaign-over",
		"%s 终局后拒绝继续结束玩家回合" % tail)

	var loop_g: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
	var guard := 0
	var expected_calls := int(spec.turns) * 2
	var loop_ok := true
	var loop_start_vp := int((loop_g.vpLedger as Dictionary).get("score", 0))
	while not bool(loop_g.get("over", false)) and guard < expected_calls + 4:
		var step := MergedCampaign.end_player_turn(loop_g, weather_cb)
		if not step.ok:
			loop_ok = false
			break
		loop_g = step.value
		# 本用例只验收回合机（阶段/换手/天气/终局收口）；5.0a 时点记账与 5.0b 突然死亡另有专案，
		# 逐回合把净分钉回起始值，避免不移动的静态盘面在 1944-02-01 提前触发轴心突然死亡。
		(loop_g.vpLedger as Dictionary)["score"] = loop_start_vp
		guard += 1
	var loop_outcome: Dictionary = loop_g.outcome if loop_g.get("outcome") is Dictionary else {}
	expect.call(loop_ok and guard == expected_calls and bool(loop_g.get("over", false))
		and int(loop_g.turn) == int(spec.turns) and str(loop_g.date) == str(spec.end)
		and str(loop_g.activeSide) == "soviet"
		and str(loop_outcome.get("status", "")) == "scored"
		and str(loop_outcome.get("result", "")) == str(spec.result)
		and _merged_components_ok(loop_outcome, map_id),
		"%s 确定性推进 %d 回合至 %s 终局（已按作品分栏结算）" % [tail, int(spec.turns), spec.end])
	if int(spec.turns) == 63:
		# 静态盘面（尚无地面动作）按 5.0a 时点条件累计，1944-02-01 苏军清整到 −2 即按 5.0b 中途终止。
		var drift_g: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
		var drift_guard := 0
		while not bool(drift_g.get("over", false)) and drift_guard < int(spec.turns) * 2 + 4:
			var drift_step := MergedCampaign.end_player_turn(drift_g, weather_cb)
			if not drift_step.ok:
				break
			drift_g = drift_step.value
			drift_guard += 1
		var drift_victory: Dictionary = drift_g.victory if drift_g.get("victory") is Dictionary else {}
		expect.call(bool(drift_g.get("over", false)) and bool(drift_g.get("endedEarly", false))
			and str(drift_g.get("date", "")) == "1944-02-01" and int(drift_g.get("turn", 0)) == 39
			and str(drift_victory.get("winner", "")) == "axis" and int(drift_victory.get("vp", 0)) == -2,
			"%s 无地面动作时 1944-02-01 苏军清整累计到 −2，当场判轴心突然死亡（第 39 回合中途终止）" % tail)

	# 第三冬 5.0/5.0b 突然死亡：苏军清整记账后按当时分数判，命中即中途终止（不改 L1/L2）。
	var sd_g: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
	_force_soviet_cleanup(sd_g)
	(sd_g.vpLedger as Dictionary)["score"] = 15
	var below := MergedCampaign.end_phase(sd_g, "soviet", weather_cb)
	expect.call(below.ok and not bool(sd_g.over) and str(sd_g.activeSide) == "axis",
		"%s 净分 15 不触发突然死亡，苏军清整改常换手" % tail)
	# 阈值覆盖路径：`ttwObjectives.terminal.autoVictory` 由初设透传，设成极端值后 16 分不再判胜。
	var ov_g: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
	var ov_terminal: Variant = (ov_g.ttwObjectives as Dictionary).get("terminal", {})
	expect.call(ov_terminal is Dictionary and (ov_terminal as Dictionary).has("autoVictory"),
		"%s 初设 terminal.autoVictory 透传到合并层 5.0 判据" % tail)
	(ov_terminal as Dictionary)["autoVictory"] = {"soviet_win_at_or_above": 99, "axis_win_at_or_below": -99}
	_force_soviet_cleanup(ov_g)
	(ov_g.vpLedger as Dictionary)["score"] = 16
	var ov := MergedCampaign.end_phase(ov_g, "soviet", weather_cb)
	expect.call(ov.ok and not bool(ov_g.over) and str(ov_g.activeSide) == "axis",
		"%s terminal.autoVictory 生效：阈值改成 99 / −99 后净分 16 不再判突然死亡" % tail)
	var hi_g: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
	_force_soviet_cleanup(hi_g)
	(hi_g.vpLedger as Dictionary)["score"] = 16
	var hi := MergedCampaign.end_phase(hi_g, "soviet", weather_cb)
	var hi_victory: Dictionary = hi_g.victory if hi_g.get("victory") is Dictionary else {}
	var hi_outcome: Dictionary = hi_g.outcome if hi_g.get("outcome") is Dictionary else {}
	var hi_ttw: Dictionary = (hi_outcome.get("components", {}) as Dictionary).get("thirdWinter", {})
	expect.call(hi.ok and bool(hi_g.over) and bool(hi_g.get("endedEarly", false))
		and str(hi_victory.get("winner", "")) == "soviet" and str(hi_victory.get("reason", "")) == "auto"
		and int(hi_victory.get("vp", 0)) == 16 and str(hi_outcome.get("status", "")) == "scored"
		and str(hi_ttw.get("reason", "")) == "auto" and int(hi_ttw.get("vp", -1)) == 16,
		"%s 苏军清整后净分达 16 立即判苏军突然死亡并中途终止（reason=auto）" % tail)
	var after_sd := MergedCampaign.end_phase(hi_g, "soviet", weather_cb)
	expect.call(not after_sd.ok and str(after_sd.get("errorCode", "")) == "link:campaign-over"
		and not MergedCampaign.end_player_turn(hi_g, weather_cb).ok
		and not MergedCampaign.settle_arrivals(hi_g, "missing-block", {}).ok,
		"%s 突然死亡终止后不再接受阶段推进、整回合与到达结算" % tail)
	var lo_g: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
	_force_soviet_cleanup(lo_g)
	(lo_g.vpLedger as Dictionary)["score"] = -2
	var lo := MergedCampaign.end_phase(lo_g, "soviet", weather_cb)
	var lo_victory: Dictionary = lo_g.victory if lo_g.get("victory") is Dictionary else {}
	expect.call(lo.ok and bool(lo_g.over)
		and str(lo_victory.get("winner", "")) == "axis" and str(lo_victory.get("reason", "")) == "auto"
		and int(lo_victory.get("vp", 0)) == -2,
		"%s 净分降到 −2 立即判轴心突然死亡" % tail)
	# 终局先按当时分数判突然死亡，命中后不再结算城市分（与第三冬 `complete-campaign-cleanup` 同序）。
	var fin_g: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
	var fin_turn := int((fin_g.objectives as Dictionary).terminal.turn)
	fin_g["turn"] = fin_turn
	fin_g["date"] = str((fin_g.turnDates as Array)[fin_turn - 1])
	fin_g["activeSide"] = str(fin_g.secondSide)
	fin_g["phasing"] = str(fin_g.secondSide)
	(fin_g.cursor as Dictionary)["phasing"] = str(fin_g.secondSide)
	(fin_g.vpLedger as Dictionary)["score"] = 16
	var fin := MergedCampaign.end_player_turn(fin_g, weather_cb)
	var fin_victory: Dictionary = fin_g.victory if fin_g.get("victory") is Dictionary else {}
	var fin_ledger: Dictionary = fin_g.vpLedger if fin_g.get("vpLedger") is Dictionary else {}
	expect.call(fin.ok and bool(fin_g.over) and str(fin_victory.get("reason", "")) == "auto"
		and int(fin_victory.get("vp", 0)) == 16 and not bool(fin_ledger.get("endSettled", false)),
		"%s 第 %d 回合收口先判突然死亡，命中后不再结算城市分" % [tail, fin_turn])

	if map_id == "ttw-crimea" and opening_id == "september":
		var sv_g: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
		var sv_turn := int((sv_g.objectives as Dictionary).terminal.turn)
		sv_g["turn"] = sv_turn
		sv_g["date"] = str((sv_g.turnDates as Array)[sv_turn - 1])
		sv_g["activeSide"] = str(sv_g.secondSide)
		sv_g["phasing"] = str(sv_g.secondSide)
		(sv_g.cursor as Dictionary)["phasing"] = str(sv_g.secondSide)
		var sevastopol: Array = MergedVictory.sevastopol_world(sv_g)
		var control: Dictionary = sv_g.hexControl if sv_g.get("hexControl") is Dictionary else {}
		for raw_hex: Variant in sevastopol:
			control[str(raw_hex)] = "soviet"
		var base_vp := int((sv_g.vpLedger as Dictionary).get("score", 0))
		var sv_term := MergedCampaign.end_player_turn(sv_g, weather_cb)
		var sv_ttw: Dictionary = ((sv_g.outcome as Dictionary).get("components", {}) as Dictionary).get("thirdWinter", {})
		expect.call(sv_term.ok and sevastopol.size() == 2
			and int(sv_ttw.get("sevastopolHexes", 0)) == 2 and int(sv_ttw.get("sevastopolVP", 0)) == 2
			and int(sv_ttw.get("baseVp", -1)) == base_vp and int(sv_ttw.get("vp", -1)) == base_vp + 2
			and str(sv_ttw.get("winner", "")) in ["axis", "soviet", "draw"],
			"%s 终局苏军控制塞港两格（%s）时按 CRM §4.1 追加 +2 VP 并入第三冬档" % [tail, str(sevastopol)])
		var cl_g: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
		cl_g["date"] = "1944-02-01"
		var cl_first := MergedVictory.settle_cleanup(cl_g)
		var cl_score := int((cl_g.vpLedger as Dictionary).get("score", 0))
		var cl_entries: int = ((cl_g.vpLedger as Dictionary).get("entries", []) as Array).size()
		MergedVictory.settle_cleanup(cl_g)
		expect.call(bool(cl_first.get("settled", false))
			and int((cl_g.vpLedger as Dictionary).get("score", -1)) == cl_score
			and int(cl_first.get("score", -1)) == cl_score
			and ((cl_g.vpLedger as Dictionary).get("entries", []) as Array).size() == cl_entries,
			"%s 苏军清整时点结算幂等：重复结算不二次记分、不重复台账条目" % tail)
		var oc_g: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
		oc_g["date"] = "1943-10-05"
		var oc_start := int((oc_g.vpLedger as Dictionary).get("score", 0))
		var oc_first := MergedVictory.settle_cleanup(oc_g)
		var oc_score := int((oc_g.vpLedger as Dictionary).get("score", 0))
		var oc_entry := {}
		for raw: Variant in ((oc_g.vpLedger as Dictionary).get("entries", []) as Array):
			var e: Dictionary = raw
			if str(e.get("source", "")) == "occupation_timed":
				oc_entry = e
		MergedVictory.settle_cleanup(oc_g)
		expect.call(bool(oc_first.get("settled", false)) and oc_score == oc_start - 1
			and str(oc_entry.get("key", "")) == "poltava-1943-10-05" and int(oc_entry.get("points", 0)) == -1
			and int((oc_g.vpLedger as Dictionary).get("score", 0)) == oc_score,
			"%s 1943-10-05 苏军清整按 5.0a 点名格记波尔塔瓦 −1（轴心仍在该两格时），重复结算不再记" % tail)
	if map_id == "tfb-ttw" and opening_id == "september":
		_merged_identity_cases(g, expect)


## 把合并回合机直接摆到「苏军清整阶段」，用于验收清整记账与突然死亡判定。
static func _force_soviet_cleanup(game: Dictionary) -> void:
	game["phase"] = "cleanup"
	game["phasing"] = "soviet"
	game["activeSide"] = "soviet"
	game["actor"] = "soviet"
	var cursor: Dictionary = game.get("cursor", {}) if game.get("cursor") is Dictionary else {}
	cursor["phase"] = "cleanup"
	cursor["phasing"] = "soviet"
	cursor["turn"] = int(game.get("turn", 1))
	game["cursor"] = cursor


## TFB 5.0 战役计分在合并层的接线（城控折算 + HQ/西缘/事件台账）。
static func _merged_tfb_victory_cases(expect: Callable) -> void:
	var sept: Dictionary = Setup.open_merged("tfb-ttw", "september", 4321).value
	var sept_tfb: Dictionary = MergedTFBVictory.component(sept)
	var sept_cities: Dictionary = sept_tfb.get("cities", {}) if sept_tfb.get("cities") is Dictionary else {}
	var minsk: Dictionary = sept_cities.get("Minsk", {}) if sept_cities.get("Minsk") is Dictionary else {}
	var gomel_sept: Dictionary = sept_cities.get("Gomel", {}) if sept_cities.get("Gomel") is Dictionary else {}
	expect.call(str(sept_tfb.get("status", "")) == "scored" and int(sept_tfb.get("vp", -99)) == 0
		and int(sept_tfb.get("cityVP", -1)) == 0 and str(sept_tfb.get("winner", "")) == "axis"
		and str(sept_tfb.get("reason", "")) == "final"
		and sept_cities.size() == 11 and ((minsk.get("hexes", []) as Array) as Array).size() == 4
		and not bool(gomel_sept.get("held", true)),
		"9 月合并盘面按 TFB 5.0 城控结算：11 城均轴心控制、净 VP 0 判轴心胜利（≤3），明斯克 4 格齐全")
	var jan: Dictionary = Setup.open_merged("tfb-ttw", "january", 4321).value
	var jan_tfb: Dictionary = MergedTFBVictory.component(jan)
	var jan_start := int(((jan.objectives as Dictionary).tfb as Dictionary).vp.get("start", 0))
	var jan_cities: Dictionary = jan_tfb.get("cities", {}) if jan_tfb.get("cities") is Dictionary else {}
	var jan_gomel: Dictionary = jan_cities.get("Gomel", {}) if jan_cities.get("Gomel") is Dictionary else {}
	expect.call(int(jan_tfb.get("cityVP", -1)) == 1 and int(jan_tfb.get("vp", -1)) == 1
		and bool(jan_gomel.get("held", false))
		and jan_start == int(jan_tfb.get("cityVP", -1)),
		"1 月合并盘面按控制得戈梅利 1 分（与初设记录的 vp.start:1 同源、不重复累加）")
	var cap: Dictionary = Setup.open_merged("tfb-ttw", "september", 4321).value
	var resolved: Dictionary = MergedTFBVictory.breakdown(cap).value.get("hexes", {})
	var control: Dictionary = cap.get("hexControl", {}) if cap.get("hexControl") is Dictionary else {}
	cap["hexControl"] = control
	for hex: Variant in ((resolved.get("Minsk", {}) as Dictionary).get("hexes", []) as Array):
		control[str(hex)] = "soviet"
	var minsk_only: Dictionary = MergedTFBVictory.component(cap)
	expect.call(int(minsk_only.get("cityVP", -1)) == 3 and int(minsk_only.get("vp", -1)) == 3
		and str(minsk_only.get("winner", "")) == "axis",
		"合并层按 `hexControl` 取城控：苏军占明斯克 4 格得 3 VP，仍不够 6 分门槛（轴心胜利）")
	for city: String in ["Vilnius", "Vitebsk", "Gomel"]:
		for hex: Variant in ((resolved.get(city, {}) as Dictionary).get("hexes", []) as Array):
			control[str(hex)] = "soviet"
	var six: Dictionary = MergedTFBVictory.component(cap)
	expect.call(int(six.get("vp", -1)) == 8 and int(six.get("cityVP", -1)) == 8
		and str(six.get("winner", "")) == "soviet" and str(six.get("level", "")) == "soviet"
		and str(six.get("label", "")).contains("苏联胜利"),
		"占明斯克 + 维尔纽斯 + 维捷布斯克两格 + 戈梅利 得 8 VP，越过 ≥6 门槛判苏军胜利")
	var army := MergedTFBVictory.record_hq_loss(cap, "Ge HQ 9 Army", "army")
	var panzer := MergedTFBVictory.record_hq_loss(cap, "Ge HQ 3 Pz Army", "army")
	var group := MergedTFBVictory.record_hq_loss(cap, "Ge AGC", "army-group")
	var corps := MergedTFBVictory.record_hq_loss(cap, "Ge HQ 55 Corps", "corps")
	var exit := MergedTFBVictory.record_west_exit(cap, "Sov 5 Gd Tk Corps", 4.0)
	var weak := MergedTFBVictory.record_west_exit(cap, "Sov 1 Gd Cav Corps", 3.0)
	var twice := MergedTFBVictory.record_west_exit(cap, "Sov 5 Gd Tk Corps", 5.5)
	var event := MergedTFBVictory.add_event_vp(cap, -1)
	var ledger: Dictionary = MergedTFBVictory.component(cap)
	expect.call(army.ok and panzer.ok and group.ok and event.ok
		and not corps.ok and str(corps.get("errorCode", "")) == "link:tfb-hq-loss"
		and exit.ok and bool(exit.value.get("counted", false)) and not weak.ok
		and str(weak.get("errorCode", "")) == "link:tfb-west-exit"
		and twice.ok and not bool(twice.value.get("counted", true)),
		"TFB 5.0 台账入口：HQ 级别只认 army/army-group、西缘退出须 ≥4RE 且同 ref 只记一次")
	expect.call(int(ledger.get("armyHqLosses", -1)) == 2 and int(ledger.get("armyGroupHqLosses", -1)) == 1
		and int(ledger.get("westExitCorps", -1)) == 1 and int(ledger.get("eventVP", 0)) == -1
		and int(ledger.get("vp", -1)) == 12 and str(ledger.get("winner", "")) == "soviet",
		"TFB 5.0 净 VP = 城控 8 + 集团军 HQ 2×1 + 集团军群 HQ 1×2 + 西缘军 1 + 事件 −1 = 12（苏军胜利）")
	var out: Dictionary = MergedVictory.outcome(cap)
	var out_tfb: Dictionary = (out.get("components", {}) as Dictionary).get("tfb", {}) \
		if (out.get("components", {}) as Dictionary).get("tfb") is Dictionary else {}
	expect.call(int(out_tfb.get("vp", -1)) == 12
		and str(out.get("status", "")) == "scored" and str(out.get("result", "")) == "two-games",
		"终局分栏同步 TFB 分：`outcome.components.tfb` 与台账一致，第三冬档仍独立计分")
	var crimea: Dictionary = Setup.open_merged("ttw-crimea", "september", 4321).value
	expect.call(not ((MergedVictory.outcome(crimea).get("components", {}) as Dictionary).has("tfb")),
		"TTW-Crimea 没有 TFB 目标，分栏不出现 tfb 组件")
	expect.call(not (sept.get("tfbScoringInputs") is Dictionary)
		or int(MergedTFBVictory.inputs(sept).get("armyHqLosses", 0)) == 0,
		"未记账的合并开局 `tfbScoringInputs` 全为 0（初设死堆与撤编不算战果）")
	var injected: Dictionary = sept.get("tfbScoring", {}) if sept.get("tfbScoring") is Dictionary else {}
	expect.call(((injected.get("cities", []) as Array) as Array).size() == 11
		and str(injected.get("source", "")).contains("§5.0"),
		"TFB 5.0 城市表由会话层注入 `tfbScoring`（作品之间不互相 preload）")
	var starved: Dictionary = Setup.open_merged("tfb-ttw", "september", 4321).value
	starved["tfbScoring"] = {}
	expect.call(str(MergedTFBVictory.component(starved).get("status", "")) == "unavailable",
		"缺 `tfbScoring` 注入时 TFB 分栏如实留 unavailable，不猜分")


static func _merged_components_ok(outcome: Dictionary, map_id: String) -> bool:
	var comp: Dictionary = outcome.get("components", {}) if outcome.get("components") is Dictionary else {}
	var ttw: Dictionary = comp.get("thirdWinter", {}) if comp.get("thirdWinter") is Dictionary else {}
	if str(ttw.get("status", "")) != "scored" or str(ttw.get("label", "")) == "":
		return false
	if str(ttw.get("winner", "")) not in ["axis", "soviet", "draw"]:
		return false
	if int(ttw.get("vp", -999)) != int(ttw.get("baseVp", 0)) + int(ttw.get("sevastopolVP", 0)):
		return false
	if map_id == "tfb-ttw":
		var tfb: Dictionary = comp.get("tfb", {}) if comp.get("tfb") is Dictionary else {}
		if str(tfb.get("status", "")) != "scored" or str(tfb.get("label", "")) == "":
			return false
		if str(tfb.get("winner", "")) not in ["axis", "soviet", "draw"]:
			return false
		var tfb_sum := int(tfb.get("cityVP", 0)) + int(tfb.get("eventVP", 0)) \
			+ int(tfb.get("armyHqLosses", 0)) + 2 * int(tfb.get("armyGroupHqLosses", 0)) \
			+ int(tfb.get("westExitCorps", 0))
		if int(tfb.get("vp", -999)) != tfb_sum:
			return false
		return not comp.has("crimea")
	if map_id == "ttw-crimea":
		var crm: Dictionary = comp.get("crimea", {}) if comp.get("crimea") is Dictionary else {}
		return str(crm.get("status", "")) == "scored" \
			and str(crm.get("winner", "")) in ["soviet", "axis", "draw"] \
			and (crm.get("bands", []) as Array).size() == 5 \
			and not comp.has("tfb")
	return false


static func _merged_entry_count(blocks: Variant) -> int:
	var count := 0
	if blocks is Array:
		for raw: Variant in blocks:
			if raw is Dictionary:
				count += ((raw as Dictionary).get("entries", []) as Array).size()
	return count


static func _merged_pending_entries(pending: Array) -> int:
	var count := 0
	for raw: Variant in pending:
		count += ((raw as Dictionary).get("entries", []) as Array).size()
	return count


static func _merged_pending_bad(pending: Array, side: String) -> int:
	var bad := 0
	for raw_block: Variant in pending:
		var block: Dictionary = raw_block
		if str(block.get("side", "")) != side:
			bad += 1
		for raw_entry: Variant in block.get("entries", []):
			var entry: Dictionary = raw_entry
			if bool(entry.get("definitionMissing", true)) or str(entry.get("kind", "")) == "":
				bad += 1
	return bad


static func _merged_arrival_audit(g: Dictionary) -> Dictionary:
	var audit := {"blocks": 0, "entries": 0, "nonpiece": 0, "bad_text": 0,
		"bad_kind": 0, "bad_missing": 0, "empty_channels": 0, "empty_notes": 0}
	for raw_date: Variant in (g.arrivalsByDate as Dictionary).keys():
		var probe: Dictionary = g.duplicate(false)
		probe["date"] = str(raw_date)
		probe["over"] = false
		for side in ["soviet", "axis"]:
			for raw_block: Variant in MergedCampaign.arrival_blocks(probe, side):
				var block: Dictionary = raw_block
				audit.blocks = int(audit.blocks) + 1
				if str(block.get("channel", "")) == "":
					audit.empty_channels = int(audit.empty_channels) + 1
				for field in ["phase", "channel", "sourceDb"]:
					if str(block.get(field, "")).contains("<null>"):
						audit.bad_text = int(audit.bad_text) + 1
				for raw_entry: Variant in block.get("entries", []):
					var entry: Dictionary = raw_entry
					audit.entries = int(audit.entries) + 1
					for field in ["ref", "unitId", "note", "kind"]:
						if str(entry.get(field, "")).contains("<null>"):
							audit.bad_text = int(audit.bad_text) + 1
					if str(entry.get("kind", "")) == "":
						audit.bad_kind = int(audit.bad_kind) + 1
					if str(entry.get("note", "")) == "":
						audit.empty_notes = int(audit.empty_notes) + 1
					if str(entry.get("ref", "")) == "":
						audit.nonpiece = int(audit.nonpiece) + 1
						if bool(entry.get("definitionMissing", true)):
							audit.bad_missing = int(audit.bad_missing) + 1
	return audit


static func _merged_advance(game: Dictionary, steps: int) -> Dictionary:
	var weather_cb := func(s: Dictionary, d: String) -> Dictionary:
		return Setup.next_weather(s, d)
	var cur: Dictionary = game
	for i in steps:
		var side := str(cur.get("actor", ""))
		if side == "":
			side = str(cur.get("phasing", "soviet"))
		var r: Dictionary = MergedCampaign.end_phase(cur, side, weather_cb)
		if not r.get("ok", false):
			return cur
		var st: Variant = (r.value as Dictionary).get("state", null)
		cur = st if st is Dictionary else cur
	return cur


static func _merged_save_cases(expect: Callable) -> void:
	var specs: Array = [["tfb-ttw", "september"], ["tfb-ttw", "january"], ["ttw-crimea", "september"]]
	for raw: Variant in specs:
		var spec: Array = raw
		var map_id := str(spec[0])
		var tail := "%s/%s" % [map_id, str(spec[1])]
		var game: Dictionary = _merged_advance(Setup.open_merged(map_id, str(spec[1]), 4321).value, 5)
		var text := MergedSave.to_text(game)
		var snap: Dictionary = MergedSave.capture(game)
		var snap_state: Dictionary = snap.get("state", {}) if snap.get("state") is Dictionary else {}
		var base: Dictionary = Setup.open_merged(map_id, str(spec[1]), 4321).value
		var restored := MergedSave.from_text(text, base)
		var back: Dictionary = restored.value if restored.ok else {}
		expect.call(restored.ok and not back.is_empty() and text.length() > 1048576
			and snap_state.has("units") and not snap_state.has("board") and not snap_state.has("openingUnitDefinitions")
			and type_string(typeof(back.get("turn", null))) == "int"
			and MergedProjection.project(game) == MergedProjection.project(back)
			and str(back.get("phase", "")) == str(game.get("phase", ""))
			and str(back.get("date", "")) == str(game.get("date", ""))
			and (back.get("units", {}) as Dictionary).size() == (game.get("units", {}) as Dictionary).size()
			and (back.get("hexControl", {}) as Dictionary).size() == (game.get("hexControl", {}) as Dictionary).size(),
			"%s 存档往返：整档状态存取（不含 board/算子定义表）、整数不被 JSON 化成浮点、投影逐字段等价" % tail)

		var next_a := _merged_advance(game.duplicate(true), 2)
		var next_b := _merged_advance(back, 2)
		expect.call(str(next_a.get("phase", "")) == str(next_b.get("phase", ""))
			and int(next_a.get("turn", 0)) == int(next_b.get("turn", 0))
			and str(next_a.get("date", "")) == str(next_b.get("date", ""))
			and MergedProjection.project(next_a) == MergedProjection.project(next_b),
			"%s 存档续跑：载入后再推进两段阶段，回合/日期/阶段与投影与存档侧逐步一致" % tail)

		var ver_snap: Dictionary = snap.duplicate(true)
		ver_snap["version"] = 3
		var ver_base: Dictionary = Setup.open_merged(map_id, str(spec[1]), 1).value
		var ver_view_before := MergedProjection.project(ver_base)
		var ver_bad: Dictionary = MergedSave.restore(ver_base, ver_snap)
		expect.call(str(ver_bad.get("errorCode", "")) == "link:save-version"
			and MergedProjection.project(ver_base) == ver_view_before,
			"%s 版本不符的存档按 link:save-version 拒绝且不改写载入侧状态" % tail)

		var fmt_bad: Dictionary = MergedSave.from_text("not-a-save", Setup.open_merged(map_id, str(spec[1]), 1).value)
		var empty_snap: Dictionary = snap.duplicate(true)
		empty_snap["state"] = {}
		var empty_bad: Dictionary = MergedSave.restore(Setup.open_merged(map_id, str(spec[1]), 1).value, empty_snap)
		expect.call(str(fmt_bad.get("errorCode", "")) == "link:save-format"
			and str(empty_bad.get("errorCode", "")) == "link:save-format",
			"%s 非法字面量与缺状态主体都按 link:save-format 拒绝" % tail)

		var cut_snap: Dictionary = snap.duplicate(true)
		(cut_snap["state"] as Dictionary).erase("cursor")
		var cut_base: Dictionary = Setup.open_merged(map_id, str(spec[1]), 1).value
		var cut_view_before := MergedProjection.project(cut_base)
		var cut_bad: Dictionary = MergedSave.restore(cut_base, cut_snap)
		expect.call(str(cut_bad.get("errorCode", "")) == "link:save-format"
			and MergedProjection.project(cut_base) == cut_view_before,
			"%s 缺状态键（删 cursor）的档按 link:save-format 拒绝且不改写载入侧，不让开局初值顶成 phase/游标混用的状态" % tail)

		if map_id == "tfb-ttw":
			var other := "january" if str(spec[1]) == "september" else "september"
			var open_base: Dictionary = Setup.open_merged(map_id, str(spec[1]), 1).value
			var open_bad: Dictionary = MergedSave.restore(open_base, MergedSave.capture(Setup.open_merged(map_id, other, 1).value))
			expect.call(str(open_bad.get("errorCode", "")) == "link:save-opening",
				"%s 把 %s 存档载入本开局按 link:save-opening 拒绝" % [tail, other])


static func _merged_slot_cases(expect: Callable) -> void:
	var slot := "lc-test-slot"
	Setup.delete_slot(slot)
	var game: Dictionary = _merged_advance(Setup.open_merged("tfb-ttw", "september", 4321).value, 3)
	var saved := Setup.save_slot(game, slot)
	var header: Dictionary = saved.value.get("header", {}) if saved.ok and saved.value.get("header") is Dictionary else {}
	var hit: Dictionary = {}
	for raw: Variant in Setup.list_slots():
		if raw is Dictionary and str(raw.get("slot", "")) == slot:
			hit = raw
	expect.call(saved.ok and FileAccess.file_exists(str(saved.value.get("path", "")))
		and not hit.is_empty()
		and str(header.get("mapId", "")) == "tfb-ttw"
		and str(header.get("openingId", "")) == str(game.get("openingId", ""))
		and str(header.get("campaignId", "")) == str(game.get("campaignId", ""))
		and int(hit.get("turn", 0)) == int(game.get("turn", 0))
		and str(hit.get("phase", "")) == str(game.get("phase", ""))
		and int(hit.get("bytes", 0)) > 1048576
		and int(hit.get("savedAt", 0)) > 0,
		"落盘存档可被 list_slots 列出，外层识别字段（mapId/openingId/campaignId/回合/阶段）与内存侧一致，并带文件修改时间 savedAt")

	var newer: Dictionary = _merged_advance(game, 1)
	Setup.save_slot(newer, slot)
	var hit2: Dictionary = {}
	for raw: Variant in Setup.list_slots():
		if raw is Dictionary and str(raw.get("slot", "")) == slot:
			hit2 = raw
	expect.call(int(hit2.get("turn", 0)) == int(newer.get("turn", 0)),
		"同一存档槽重写后 list_slots 立即反映新回合（列表缓存随落盘失效）")
	game = newer

	var matched := WorksCatalog.scenario_for_linked(str(header.get("mapId", "")), str(header.get("openingId", "")))
	expect.call(not matched.is_empty() and str(matched.get("scene", "")).ends_with("linked_match.tscn"),
		"联动档按 mapId/openingId 能反查到目录里的联动剧本入口")

	var loaded := Setup.load_slot(slot, 4321)
	var back: Dictionary = loaded.value if loaded.ok else {}
	expect.call(loaded.ok and not back.is_empty()
		and MergedProjection.project(back) == MergedProjection.project(game)
		and str(back.get("date", "")) == str(game.get("date", "")),
		"读盘按存档自身 mapId/openingId 重建 base 再贴状态，投影与存档侧逐字段等价")

	var bad_slots: Array = ["", "../escape", "Upper", "a b", "x".repeat(65)]
	var bad_ok := true
	for raw: Variant in bad_slots:
		var r := Setup.save_slot(game, str(raw))
		bad_ok = bad_ok and str(r.get("errorCode", "")) == "link:save-slot"
	expect.call(bad_ok,
		"非法槽名（空、含路径分隔符、大写、空格、超 64 长）一律 link:save-slot，不把路径带进 user://")

	var miss_load := Setup.load_slot("lc-test-none")
	var miss_del := Setup.delete_slot("lc-test-none")
	expect.call(str(miss_load.get("errorCode", "")) == "link:save-missing"
		and str(miss_del.get("errorCode", "")) == "link:save-missing",
		"不存在的槽读/删都按 link:save-missing")

	var non_merged := Setup.save_slot({}, "lc-test-empty")
	expect.call(str(non_merged.get("errorCode", "")) == "link:save-format"
		and not FileAccess.file_exists("%s/lc-test-empty.sav" % Setup.SAVE_DIR),
		"非合并开局的状态（缺 mapId/openingId）按 link:save-format 拒绝且不落盘")

	var broken_path := "%s/lc-test-broken.sav" % Setup.SAVE_DIR
	DirAccess.make_dir_recursive_absolute(Setup.SAVE_DIR)
	var broken_snap: Dictionary = MergedSave.capture(game).duplicate(true)
	broken_snap.erase("state")
	var broken_file := FileAccess.open(broken_path, FileAccess.WRITE)
	broken_file.store_string(var_to_str(broken_snap))
	broken_file.close()
	var broken_entry: Dictionary = {}
	for raw: Variant in Setup.list_slots():
		if raw is Dictionary and str(raw.get("slot", "")) == "lc-test-broken":
			broken_entry = raw
	var broken_load := Setup.load_slot("lc-test-broken", 4321)
	DirAccess.remove_absolute(broken_path)
	expect.call(str(broken_entry.get("errorCode", "")) == "link:save-format"
		and str(broken_load.get("errorCode", "")) == "link:save-format",
		"外层字段完好但缺 state 主体的档在列表里带 errorCode=link:save-format、读档同样拒绝，不被当成可读档展示")

	var removed := Setup.delete_slot(slot)
	var gone := true
	for raw: Variant in Setup.list_slots():
		if raw is Dictionary and str(raw.get("slot", "")) == slot:
			gone = false
	expect.call(removed.ok and gone and str(Setup.load_slot(slot).get("errorCode", "")) == "link:save-missing",
		"删除后列表不再列出该槽，再读按 link:save-missing")


static func _merged_phase_cases(expect: Callable) -> void:
	var cases := [
		{"map": "tfb-ttw", "opening": "september", "next": "1943-09-29", "axis_blocks": 2},
		{"map": "tfb-ttw", "opening": "january", "next": "1944-01-29", "axis_blocks": 0},
		{"map": "ttw-crimea", "opening": "september", "next": "1943-09-29", "axis_blocks": 2},
	]
	for raw: Variant in cases:
		var spec: Dictionary = raw
		var map_id := str(spec.map)
		var opening_id := str(spec.opening)
		var tail := "%s/%s" % [map_id, opening_id]
		var opened: Dictionary = Setup.open_merged(map_id, opening_id, 4321).value
		var g: Dictionary = opened
		var start := str(g.date)
		expect.call(str(g.phase) == "reinforcement" and str(g.phasing) == "soviet"
			and str(g.actor) == "soviet" and str(g.activeSide) == "soviet"
			and str(g.cursor.phase) == "reinforcement" and int(g.cursor.turn) == 1
			and MergedCampaign.phase_actor(g) == "soviet",
			"%s 阶段游标从增援阶段起步（航空整备过渡跳过），苏方为行动方/阶段行动方" % tail)
		var first_pending := MergedCampaign.arrival_blocks(g)
		var first_key := str((first_pending[0] as Dictionary).get("key", "")) if not first_pending.is_empty() else ""
		var log_before := (g.historyLog as Array).size()
		var wrong := MergedCampaign.end_phase(g, "axis")
		expect.call(not first_pending.is_empty() and not wrong.ok
			and str(wrong.get("errorCode", "")) == "link:campaign-phase-actor"
			and str(g.phase) == "reinforcement" and (g.historyLog as Array).size() == log_before,
			"%s 增援阶段拒绝非行动方结束阶段且不改游标/日志" % tail)
		var to_movement := MergedCampaign.end_phase(g, "soviet")
		expect.call(to_movement.ok and str(to_movement.value.kind) == "phase"
			and str(to_movement.value.previous) == "reinforcement"
			and str(to_movement.value.phase) == "movement"
			and str(g.phase) == "movement" and str(g.phasing) == "soviet" and str(g.actor) == "soviet",
			"%s 增援阶段结束后苏方进入移动阶段" % tail)
		var gate_blocks := MergedCampaign.arrival_blocks(g)
		var gate_explicit := MergedCampaign.arrival_blocks(g, "soviet")
		var gate_settle := MergedCampaign.settle_arrivals(g, first_key, {})
		expect.call(first_key != "" and gate_blocks.is_empty() and gate_explicit.is_empty()
			and not gate_settle.ok and str(gate_settle.get("errorCode", "")) == "link:campaign-arrival-phase"
			and not (g.arrivalLog as Dictionary).has(first_key),
			"%s 离开增援阶段后到达待办为空，结算按 link:campaign-arrival-phase 拒绝" % tail)
		MergedCampaign.end_phase(g, "soviet")
		var to_reaction := MergedCampaign.end_phase(g, "soviet")
		expect.call(to_reaction.ok and str(g.phase) == "reaction" and str(g.phasing) == "soviet"
			and str(g.actor) == "axis" and str(g.activeSide) == "soviet"
			and str(g.cursor.phasing) == "soviet",
			"%s 补给阶段后进入反应阶段：阶段仍属苏方回合，阶段行动方为轴心" % tail)
		var wrong_reaction := MergedCampaign.end_phase(g, "soviet")
		expect.call(not wrong_reaction.ok
			and str(wrong_reaction.get("errorCode", "")) == "link:campaign-phase-actor"
			and str(g.phase) == "reaction",
			"%s 反应阶段拒绝阶段方自行结束，须由非行动方轴心结束" % tail)
		var reaction_blocks := MergedCampaign.arrival_blocks(g)
		expect.call(reaction_blocks.is_empty(), "%s 反应阶段不开放到达待办" % tail)
		var to_combat := MergedCampaign.end_phase(g, "axis")
		expect.call(to_combat.ok and str(g.phase) == "combat" and str(g.phasing) == "soviet"
			and str(g.actor) == "soviet",
			"%s 轴心结束反应阶段后回到苏方战斗阶段" % tail)
		MergedCampaign.end_phase(g, "soviet")
		MergedCampaign.end_phase(g, "soviet")
		expect.call(str(g.phase) == "cleanup" and str(g.actor) == "soviet",
			"%s 战斗→进击→清理按固定顺序推进" % tail)
		var handoff := MergedCampaign.end_phase(g, "soviet")
		var handoff_logs := g.historyLog as Array
		var last_log: Dictionary = handoff_logs[-1] if not handoff_logs.is_empty() else {}
		var prev_log: Dictionary = handoff_logs[-2] if handoff_logs.size() >= 2 else {}
		expect.call(handoff.ok and str(handoff.value.kind) == "handoff"
			and str(g.phase) == "reinforcement" and str(g.phasing) == "axis"
			and str(g.actor) == "axis" and str(g.activeSide) == "axis"
			and int(g.turn) == 1 and str(g.date) == start
			and str(last_log.get("event", "")) == "side-end"
			and str((last_log.get("data", {}) as Dictionary).get("next", "")) == "axis"
			and str(prev_log.get("event", "")) == "phase-end"
			and str((prev_log.get("data", {}) as Dictionary).get("phase", "")) == "cleanup"
			and str((prev_log.get("data", {}) as Dictionary).get("next", "")) == "reinforcement",
			"%s 苏方清理阶段结束换手轴心增援阶段（跳过航空整备），回合号/日期不变并留痕" % tail)
		var axis_pending := MergedCampaign.arrival_blocks(g)
		var axis_side_ok := axis_pending.size() == int(spec.axis_blocks)
		for raw_block: Variant in axis_pending:
			if str((raw_block as Dictionary).get("side", "")) != "axis":
				axis_side_ok = false
		expect.call(axis_side_ok,
			"%s 换手后轴心增援阶段重新开放到达待办且仅列轴心块" % tail)

	# 逐阶段走完轴心玩家回合：清理阶段缺天气回调拒收且不改写状态，带回调返回下一回合新状态。
	var fg: Dictionary = Setup.open_merged("tfb-ttw", "september", 4321).value
	MergedCampaign.end_player_turn(fg)
	for _step in 6:
		var actor := MergedCampaign.phase_actor(fg)
		var stepped := MergedCampaign.end_phase(fg, actor)
		if not stepped.ok:
			break
	var cleanup_log_size := (fg.historyLog as Array).size()
	var no_weather := MergedCampaign.end_phase(fg, "axis")
	expect.call(str(fg.phase) == "cleanup" and str(fg.phasing) == "axis" and not no_weather.ok
		and str(no_weather.get("errorCode", "")) == "link:campaign-weather-callback"
		and int(fg.turn) == 1 and str(fg.date) == "1943-09-26"
		and (fg.historyLog as Array).size() == cleanup_log_size,
		"阶段机轴心清理阶段缺天气回调时拒绝进入下一回合且不改写状态")
	var weather_cb := func(s: Dictionary, d: String) -> Dictionary:
		return Setup.next_weather(s, d)
	var next_phase_turn := MergedCampaign.end_phase(fg, "axis", weather_cb)
	var after_state: Dictionary = (next_phase_turn.value as Dictionary).get("state", {}) if next_phase_turn.ok else {}
	expect.call(next_phase_turn.ok and str(next_phase_turn.value.kind) == "turn-end"
		and int(fg.turn) == 1 and str(fg.date) == "1943-09-26" and str(fg.phase) == "cleanup"
		and (fg.historyLog as Array).size() == cleanup_log_size
		and int(after_state.get("turn", 0)) == 2 and str(after_state.get("date", "")) == "1943-09-29"
		and str(after_state.get("activeSide", "")) == "soviet"
		and str(after_state.get("phase", "")) == "reinforcement"
		and str(after_state.get("cursor", {}).get("phasing", "")) == "soviet",
		"阶段机轴心清理阶段经天气回调返回第 2 回合新状态，旧回合清理态与日志不被改写")

	var tg: Dictionary = Setup.open_merged("tfb-ttw", "january", 4321).value
	var terminal_turn := int((tg.objectives as Dictionary).terminal.turn)
	var terminal_date := str((tg.turnDates as Array)[terminal_turn - 1])
	tg["turn"] = terminal_turn
	tg["date"] = terminal_date
	tg["cursor"] = {"first": "soviet", "phasing": "axis", "phase": "cleanup", "turn": terminal_turn}
	tg["phasing"] = "axis"
	tg["phase"] = "cleanup"
	tg["activeSide"] = "axis"
	tg["actor"] = "axis"
	var called := [false]
	var probe_cb := func(s: Dictionary, d: String) -> Dictionary:
		called[0] = true
		return Setup.next_weather(s, d)
	var terminal := MergedCampaign.end_phase(tg, "axis", probe_cb)
	var term_outcome: Dictionary = tg.outcome if tg.outcome is Dictionary else {}
	expect.call(terminal.ok and str(terminal.value.kind) == "turn-end"
		and bool(tg.over) and bool(tg.terminalReached)
		and str(term_outcome.get("status", "")) == "scored"
		and _merged_components_ok(term_outcome, "tfb-ttw")
		and int(term_outcome.get("turn", 0)) == terminal_turn
		and str(tg.activeSide) == "soviet" and not bool(called[0]),
		"阶段机第 %d 回合轴心清理阶段收口结算终局（按作品分栏）且不调天气回调" % terminal_turn)
	var after_terminal := MergedCampaign.end_phase(tg, "soviet")
	expect.call(not after_terminal.ok
		and str(after_terminal.get("errorCode", "")) == "link:campaign-over",
		"阶段机终局后拒绝继续结束阶段")


## #200 合并层共享动作链·地面移动子链：方言归一、盘面取费、提交落盘、阶段收口与显式拒绝。
static func _merged_movement_cases(expect: Callable) -> void:
	var opened := Setup.open_merged("tfb-ttw", "september", 4321)
	expect.call(opened.ok, "合并移动：tfb-ttw/september 可开局")
	if not opened.ok:
		return
	var g: Dictionary = opened.value
	var defs: Dictionary = g.openingUnitDefinitions
	var colors := Setup.merged_unit_colors()
	var red_seen := false
	for raw_id: Variant in colors.keys():
		if str((colors[raw_id] as Dictionary).get("front", "")) == "red":
			red_seen = true
			break
	expect.call(colors.size() > 1000 and red_seen
		and str((colors.get("tfb_soviet_0048", {}) as Dictionary).get("front", "")) == "white",
		"合并移动：会话层按各作算子母库补出印面机动色表（%d 项，Sov 47 Rifle Div 白码）" % colors.size())

	var units: Dictionary = g.units
	var ttw_id := _merged_id_by_ref(g, "Sov 50 Rifle Div")
	var inf_id := _merged_id_by_ref(g, "Sov 23 Rifle Bde")
	var tank_id := _merged_id_by_ref(g, "Sov 5.Tk 24 Tk Bde")
	var hq_id := _merged_id_by_ref(g, "Sov HQ 4th Shock Army")
	expect.call(ttw_id != "" and inf_id != "" and tank_id != "" and hq_id != "",
		"合并移动：第三冬/TFB 印面件与无印值 HQ 均能在合并盘面上按 ref 定位")
	if ttw_id == "" or inf_id == "" or tank_id == "" or hq_id == "":
		return
	var ttw_view := MergedMovement.unit_view(units[ttw_id], defs[str((units[ttw_id] as Dictionary).definitionId)], colors)
	var inf_view := MergedMovement.unit_view(units[inf_id], defs[str((units[inf_id] as Dictionary).definitionId)], colors)
	var tank_view := MergedMovement.unit_view(units[tank_id], defs[str((units[tank_id] as Dictionary).definitionId)], colors)
	var hq_view := MergedMovement.unit_view(units[hq_id], defs[str((units[hq_id] as Dictionary).definitionId)], colors)
	expect.call(str(ttw_view.get("mobility", "")) == "leg" and float(ttw_view.get("allowance", 0.0)) == 3.0
		and float(ttw_view.get("printedRe", 0.0)) == 3.0 and bool(ttw_view.get("combat", true)),
		"合并移动：第三冬平字段方言归一为徒步 MA3 RE3 战斗单位（Sov 50 Rifle Div）")
	expect.call(str(inf_view.get("mobility", "")) == "leg" and float(inf_view.get("allowance", 0.0)) == 2.0
		and float(inf_view.get("printedRe", 0.0)) == 2.0,
		"合并移动：TFB 印刷方言按 MA 底色归一为徒步 MA2 RE2（Sov 23 Rifle Bde）")
	expect.call(str(tank_view.get("mobility", "")) == "track" and bool(tank_view.get("attackCapable", false)),
		"合并移动：TFB 黄码坦克件归一为履带且可攻击（Sov 5.Tk 24 Tk Bde）")
	expect.call(str(hq_view.get("mobility", "")) == "" and str(hq_view.get("name", "")) == "Sov HQ 4th Shock Army",
		"合并移动：印面缺机动色的 HQ 保留名字并把 mobility 留空（不猜类型）")

	var area := MergedMovement.board(g)
	var in_play: Callable = area.inPlay
	var settlement: Callable = area.settlement
	var cost_fn: Callable = area.cost
	var view_all := MergedMovement.state_view(g, "soviet")
	var village := "M95.128"
	var village_row: Dictionary = (g.board.hexes as Dictionary).get(village, {})
	var plain := ""
	for raw_hex2: Variant in (g.board.hexes as Dictionary).keys():
		var row2: Dictionary = (g.board.hexes as Dictionary)[raw_hex2]
		if bool(row2.get("on_map", false)) and str(row2.get("city_level", "")) == "":
			plain = str(raw_hex2)
			break
	var neighbour := ""
	for raw_n: Variant in (g.board.neighbors as Dictionary).get("M121.29", []):
		neighbour = str(raw_n)
		break
	expect.call(bool(in_play.call("M121.29")) and not bool(in_play.call("MZZ.999"))
		and bool(settlement.call(village)) and str(village_row.get("city_level", "")) == "Village"
		and plain != "" and not bool(settlement.call(plain)),
		"合并移动：盘面 inPlay 只认封版地图格，settlement 只认聚落格（%s=村，%s=无聚落）" % [village, plain])
	var leg_probe: Dictionary = (view_all.units as Dictionary)[ttw_id]
	var step_ok: Variant = cost_fn.call(view_all, leg_probe, "M121.29", neighbour)
	var step_same: Variant = cost_fn.call(view_all, leg_probe, "M121.29", "M121.29")
	var step_off: Variant = cost_fn.call(view_all, leg_probe, "M121.29", "MZZ.999")
	expect.call(step_ok is float and float(step_ok) > 0.0 and step_same == null and step_off == null,
		"合并移动：取费相邻格为数字（%s），自边与图外格为不可通行" % str(step_ok))

	var moves_before := (g.get("groundMoves", []) as Array).size()
	var logs_before := (g.historyLog as Array).size()
	var early := MergedMovement.apply_move(g, "soviet", {"type": "move-ground", "unitId": ttw_id, "target": neighbour})
	expect.call(not early.ok and str(early.get("errorCode", "")) == "link:move-phase",
		"合并移动：增援阶段拒绝普通地面移动（link:move-phase）")
	var wrong_actor := MergedMovement.apply_move(g, "axis", {"type": "move-ground", "unitId": ttw_id, "target": neighbour})
	expect.call(not wrong_actor.ok and str(wrong_actor.get("errorCode", "")) == "link:action-actor",
		"合并移动：非行动方提交被拒（link:action-actor）")
	var no_unit := MergedMovement.apply_move(g, "soviet", {"type": "move-ground", "unitId": "mc:u:none", "target": neighbour})
	expect.call(not no_unit.ok and str(no_unit.get("errorCode", "")) == "link:action-unit",
		"合并移动：盘面没有的算子被拒（link:action-unit）")

	var to_movement := MergedCampaign.end_phase(g, "soviet")
	expect.call(to_movement.ok and str(g.phase) == "movement",
		"合并移动：增援阶段结束后进入苏方移动阶段")
	var fuel_try := MergedMovement.apply_move(g, "soviet",
		{"type": "move-ground", "unitId": tank_id, "target": neighbour})
	expect.call(not fuel_try.ok and str(fuel_try.get("errorCode", "")) == "link:move-fuel",
		"合并移动：履带战斗单位未供油时拒绝移动（link:move-fuel）")
	var hq_try := MergedMovement.apply_move(g, "soviet", {"type": "move-ground", "unitId": hq_id, "target": neighbour})
	expect.call(not hq_try.ok and str(hq_try.get("errorCode", "")) == "link:unit-mobility",
		"合并移动：印面缺机动色的单位按 link:unit-mobility 拒绝，不猜类型")

	var pick_id := ""
	var pick_target := ""
	for raw_id: Variant in (view_all.units as Dictionary).keys():
		var unit: Dictionary = (view_all.units as Dictionary)[raw_id]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("hex", "")) == "":
			continue
		if not bool(unit.get("combat", false)) or str(unit.get("mobility", "")) != "leg":
			continue
		var reach := MergedMovement.plan_movement(g, "soviet", str(raw_id))
		if not reach.ok:
			continue
		var paths: Dictionary = reach.value.get("paths", {})
		if paths.is_empty():
			continue
		pick_id = str(raw_id)
		for raw_target: Variant in paths.keys():
			pick_target = str(raw_target)
			break
		break
	expect.call(pick_id != "" and pick_target != "", "合并移动：可找到一个有可达格的徒步单位作样本")
	if pick_id == "" or pick_target == "":
		return
	var from_hex := str((units[pick_id] as Dictionary).get("hex", ""))
	var moves_mid := (g.get("groundMoves", []) as Array).size()
	var plan_read := MergedMovement.plan_movement(g, "soviet", pick_id)
	expect.call(plan_read.ok and (g.get("groundMoves", []) as Array).size() == moves_mid
		and str((units[pick_id] as Dictionary).get("hex", "")) == from_hex,
		"合并移动：可达规划只读，不改算子上格与移动台账")
	var logs_move := (g.historyLog as Array).size()
	var moved := MergedMovement.apply_move(g, "soviet",
		{"type": "move-ground", "unitId": pick_id, "target": pick_target})
	var moved_path: Array = moved.value.get("path", []) if moved.ok else []
	var moved_value: String = JSON.stringify(moved.value) if moved.ok else ""
	expect.call(moved.ok and str((units[pick_id] as Dictionary).get("hex", "")) == pick_target
		and str((units[pick_id] as Dictionary).get("status", "")) == "on-map"
		and (g.get("groundMoves", []) as Array).size() == moves_mid + 1
		and (g.historyLog as Array).size() == logs_move + 1
		and not (g.get("groundActivity", {}) as Dictionary).is_empty()
		and float(((g.groundActivity as Dictionary).spent as Dictionary).get(pick_id, 0.0)) > 0.0
		and float(moved.value.get("cost", 0.0)) > 0.0
		and moved_path.size() >= 2 and str(moved_path[0]) == from_hex and str(moved_path[-1]) == pick_target,
		"%s 由 %s 移到 %s 落盘（MP 记账 + 移动台账 + 日志各一，路径首末正确）；value=%s" % [
			pick_id, from_hex, pick_target, moved_value])
	var again := MergedMovement.apply_move(g, "soviet", {"type": "move-ground", "unitId": pick_id, "target": from_hex})
	expect.call(not again.ok and str(again.get("errorCode", "")) == "move:unit",
		"合并移动：同一单位同阶段不能二次移动（move:unit）")

	var fake_view := {"units": {
		"a": {"id": "a", "side": "soviet", "combat": true, "hex": "H1", "printedRe": 8.0, "stepsLost": 0},
		"b": {"id": "b", "side": "soviet", "combat": true, "hex": "H2", "printedRe": 3.0, "stepsLost": 0},
		"c": {"id": "c", "side": "soviet", "combat": false, "hex": "H1", "printedRe": 0.0, "stepsLost": 0},
	}}
	var denied := MergedMovement.stacking_refusal(fake_view, "soviet", "b", "H1")
	var allowed := MergedMovement.stacking_refusal(fake_view, "soviet", "b", "H3")
	var free_move := MergedMovement.stacking_refusal(fake_view, "soviet", "c", "H1")
	expect.call(not denied.ok and str(denied.get("errorCode", "")) == "link:move-stacking"
		and allowed.ok and free_move.ok,
		"合并移动：8+3 RE 进同格按 link:move-stacking 拒绝，空格与非战斗单位不受限")

	var over_rows := MergedMovement.overstacked(g, "soviet")
	var over_ok := not over_rows.is_empty()
	for raw_row: Variant in over_rows:
		if not raw_row is Dictionary:
			continue
		var row: Dictionary = raw_row
		if str(row.get("hex", "")) == "" or float(row.get("re", 0.0)) <= float(row.get("limit", 0)):
			over_ok = false
	expect.call(over_ok,
		"合并移动：超堆叠只读查询按通规上限报出 %d 格（初设数据缺陷可见化）" % over_rows.size())
	var completed := MergedMovement.complete_phase(g, "soviet")
	var over_logged := false
	for raw_entry: Variant in (g.historyLog as Array):
		if str((raw_entry as Dictionary).get("event", "")) == "overstack":
			over_logged = true
	expect.call(completed.ok and str(g.phase) == "supply"
		and (completed.value.get("overstack", []) as Array).size() == over_rows.size()
		and over_logged,
		"合并移动：移动阶段收口推进到补给阶段并把既有超堆叠记入日志")
	var unknown := MergedMovement.apply_action(g, "soviet", {"type": "barrage"})
	expect.call(not unknown.ok and str(unknown.get("errorCode", "")) == "link:action",
		"合并移动：未接线的动作按 link:action 显式回绝")
	# 阶段门：此时游标已推进到补给阶段，名单按通规 `available` 的同口径应为空。
	var movable := MergedMovement.movable_units(g, "soviet")
	expect.call((movable as Array).is_empty(),
		"合并移动：补给阶段不再列可动名单（阶段门，%d 行）" % (movable as Array).size())

	# review P2 回归：通规移动判据只按 `openingAirbases` 建敌方基地初表，
	# `airBases` 数组仅更新既有键；合并层若给空表，§4.8c「非攻击型单位不得进敌方空军基地格」
	# 的门会整体失效。这里按当前归属整表补出，并做「改归属才可达」的 A/B。
	var gate_opened := Setup.open_merged("tfb-ttw", "september", 4321)
	expect.call(gate_opened.ok, "合并移动：基地阻挡回归前置（九月合并开局可装配）")
	if not gate_opened.ok:
		return
	var g2: Dictionary = gate_opened.value
	var gate_view := MergedMovement.state_view(g2, "soviet")
	var opening_rows: Variant = gate_view.get("openingAirbases", {})
	var owned_bases := 0
	var first_axis_base := ""
	for raw_bh: Variant in (g2.airBases as Dictionary).keys():
		var base_side := str(((g2.airBases as Dictionary)[raw_bh] as Dictionary).get("side", ""))
		if base_side == "":
			continue
		owned_bases += 1
		if base_side == "axis" and first_axis_base == "":
			first_axis_base = str(raw_bh)
	expect.call(owned_bases > 0 and opening_rows is Dictionary
		and (opening_rows as Dictionary).size() == owned_bases
		and str(((opening_rows as Dictionary).get(first_axis_base, {}) as Dictionary).get("side", "")) == "axis",
		"合并移动：状态视图按当前归属整表补出 openingAirbases 初表（%d 格，%s=axis）" % [
			(opening_rows as Dictionary).size() if opening_rows is Dictionary else -1, first_axis_base])
	var gate_board := MergedMovement.board(g2)
	var gate_ok := false
	var gate_detail := ""
	var walker_tried := 0
	for raw_walker: Variant in (gate_view.units as Dictionary).keys():
		if walker_tried >= 40:
			break
		var walker := str(raw_walker)
		var unit_w: Dictionary = (gate_view.units as Dictionary)[walker]
		if str(unit_w.get("side", "")) != "soviet" or str(unit_w.get("hex", "")) == "":
			continue
		if not bool(unit_w.get("combat", false)) or bool(unit_w.get("attackCapable", false)):
			continue
		if str(unit_w.get("mobility", "")) != "leg" or float(unit_w.get("allowance", 0.0)) <= 0.0:
			continue
		var stand := ""
		for raw_near: Variant in (g2.board.neighbors as Dictionary).get(first_axis_base, []):
			var near := str(raw_near)
			var taken := false
			for raw_id3: Variant in (gate_view.units as Dictionary).keys():
				var other3: Dictionary = (gate_view.units as Dictionary)[raw_id3]
				if str(other3.get("hex", "")) == near and bool(other3.get("combat", false)):
					taken = true
					break
			if not taken:
				stand = near
				break
		if stand == "":
			continue
		walker_tried += 1
		var gated: Dictionary = gate_view.duplicate(true)
		gated["cursor"] = {"first": "soviet", "phasing": "soviet", "phase": "movement", "turn": 1}
		((gated.units as Dictionary)[walker] as Dictionary)["hex"] = stand
		var blocked: Dictionary = GroundMovement.plan(gated, "soviet", walker, gate_board, "movement")
		if not blocked.ok or ((blocked.value.get("paths", {}) as Dictionary)).has(first_axis_base):
			continue
		var flipped: Dictionary = gated.duplicate(true)
		(flipped["openingAirbases"] as Dictionary)[first_axis_base] = {"side": "soviet"}
		for raw_row: Variant in (flipped.get("airBases", []) as Array):
			if raw_row is Dictionary and str((raw_row as Dictionary).get("hex", "")) == first_axis_base:
				(raw_row as Dictionary)["side"] = "soviet"
		var opened_gate: Dictionary = GroundMovement.plan(flipped, "soviet", walker, gate_board, "movement")
		if not opened_gate.ok or not ((opened_gate.value.get("paths", {}) as Dictionary)).has(first_axis_base):
			continue
		gate_ok = true
		gate_detail = "%s 由 %s 进 %s" % [walker, stand, first_axis_base]
		break
	expect.call(gate_ok,
		"合并移动：非攻击型单位被敌方空军基地格阻挡，仅改基地归属后可达（%s）" % gate_detail)

	# review P3 回归：`complete_phase` 的日志必须等阶段推进成功后才落。
	# 用最小盘面造一个「同格 11 RE、苏方移动阶段、错方收口」的拒绝路径。
	var mini := {
		"over": false,
		"turn": 1,
		"date": "1943-09-26",
		"cursor": {"first": "soviet", "phasing": "soviet", "phase": "movement", "turn": 1},
		"phase": "movement",
		"phasing": "soviet",
		"units": {
			"x1": {"id": "x1", "side": "soviet", "hex": "H1", "status": "on-map", "combat": true, "re": 8.0},
			"x2": {"id": "x2", "side": "soviet", "hex": "H1", "status": "on-map", "combat": true, "re": 3.0},
		},
		"openingUnitDefinitions": {}, "mergedUnitColors": {}, "airBases": {}, "historyLog": [],
	}
	var refused := MergedMovement.complete_phase(mini, "axis")
	expect.call(not refused.ok and str(refused.get("errorCode", "")) == "link:campaign-phase-actor"
		and (mini.historyLog as Array).is_empty() and str((mini.cursor as Dictionary).phase) == "movement",
		"合并移动：错方收口被拒时不写超堆叠日志，游标不动")
	var accepted := MergedMovement.complete_phase(mini, "soviet")
	var mini_over_count := (accepted.value.get("overstack", []) as Array).size() if accepted.ok else -1
	var mini_logged := false
	for raw_entry: Variant in (mini.historyLog as Array):
		if str((raw_entry as Dictionary).get("event", "")) == "overstack":
			mini_logged = true
	expect.call(accepted.ok and mini_over_count == 1 and mini_logged,
		"合并移动：推进成功后同一盘面才落超堆叠日志（%d 格）" % mini_over_count)

	# #202 口径收口：可动名单与通规 `available` 同口径（未结束 + 本方行动 + 只在移动阶段 +
	# 有机动色与剩余 MP），并把「有 MP、本层暂不可动」的件按拒绝码列出，供 UI 直接分栏显示。
	var gate_rows := MergedMovement.movable_units(g2, "soviet")
	expect.call((gate_rows as Array).is_empty(),
		"合并移动：增援阶段不列可动名单（%d 行）" % (gate_rows as Array).size())
	var mv_ready := MergedMovement.complete_phase(g2, "soviet")
	expect.call(mv_ready.ok and str(g2.phase) == "movement",
		"合并移动：可动名单前置（推进到移动阶段）")
	expect.call((MergedMovement.movable_units(g2, "axis") as Array).is_empty(),
		"合并移动：非行动方的可动名单为空")
	var rows_sv := MergedMovement.movable_units(g2, "soviet")
	var sv_view: Dictionary = MergedMovement.state_view(g2, "soviet")
	var ready_rows := 0
	var fuel_rows := 0
	var strat_rows := 0
	var bad_rows := 0
	for raw_row: Variant in rows_sv:
		var row: Dictionary = raw_row
		var unit_r: Dictionary = (sv_view.units as Dictionary).get(str(row.get("unitId", "")), {})
		if str(unit_r.get("side", "")) != "soviet" or str(unit_r.get("hex", "")) == "" \
				or not bool(unit_r.get("combat", false)):
			bad_rows += 1
		if bool(row.get("ready", false)):
			ready_rows += 1
			if str(row.get("reason", "")) != "":
				bad_rows += 1
		elif str(row.get("reason", "")) == "link:move-fuel":
			fuel_rows += 1
		elif str(row.get("reason", "")) == "link:move-strategic":
			strat_rows += 1
	expect.call(bad_rows == 0 and ready_rows > 0 and fuel_rows > 0,
		"合并移动：可动名单分类（可动 %d、断油 %d、战略 %d，全部为在盘本方战斗件）" % [
			ready_rows, fuel_rows, strat_rows])


static func _tinted_faces(rows: Dictionary) -> int:
	# 数 `stats.front/back.ma_color` 非空的件；定义表与单位表同形，共用本函数。
	var n := 0
	for raw_id: Variant in rows.keys():
		var row: Variant = rows[raw_id]
		if not row is Dictionary:
			continue
		var stats: Variant = (row as Dictionary).get("stats", {})
		if not stats is Dictionary:
			continue
		for face_name: String in ["front", "back"]:
			var face: Variant = (stats as Dictionary).get(face_name, null)
			if face is Dictionary and str((face as Dictionary).get("ma_color", "")) != "":
				n += 1
	return n


static func _stats_bearing(rows: Dictionary) -> int:
	# 数自带 `stats` 键的件（合并件的 stats 只在 `openingUnitDefinitions`，单位条目本身不带）。
	var n := 0
	for raw_id: Variant in rows.keys():
		var row: Variant = rows[raw_id]
		if row is Dictionary and (row as Dictionary).has("stats"):
			n += 1
	return n


static func _merged_view_purity_cases(expect: Callable) -> void:
	# 视图只读契约：`unit_view` 补注入的印面机动色时不得改写 `game` 里的字典。
	# `openingUnitDefinitions[*].stats` 与 `openingData` 里的同一批 stats 是共享引用，而
	# `openingData` 会随存档落盘（`SKIP_KEYS` 只剔 `openingUnitDefinitions`），写进去的注入色
	# 会落进档案，并让 `mergedUnitColors` 变成「先到先得」的旧值。
	var opened := Setup.open_merged("tfb-ttw", "september", 4321)
	expect.call(opened.ok, "合并视图纯净性：九月合并开局可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var defs: Dictionary = game.get("openingUnitDefinitions", {}) \
		if game.get("openingUnitDefinitions") is Dictionary else {}
	var colors: Dictionary = game.get("mergedUnitColors", {}) \
		if game.get("mergedUnitColors") is Dictionary else {}
	expect.call(defs.size() > 1000 and colors.size() > 1000,
		"合并视图纯净性：定义表与注入色表非空（%d/%d）" % [defs.size(), colors.size()])
	expect.call(_tinted_faces(defs) == 0,
		"合并视图纯净性：开局定义表无注入色（%d 面）" % _tinted_faces(defs))
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	# 探针件：TFB/克里米亚方言（有 `stats.front`）、印面本身无底色、注入色表里有它的 `stats.id`。
	var probe_id := ""
	var probe_def: Dictionary = {}
	for raw_id: Variant in units.keys():
		var piece: Variant = units[raw_id]
		if not piece is Dictionary:
			continue
		var definition: Variant = defs.get(str((piece as Dictionary).get("definitionId", "")), {})
		if not definition is Dictionary:
			continue
		var stats: Variant = (definition as Dictionary).get("stats", {})
		if not stats is Dictionary or not (stats as Dictionary).has("front"):
			continue
		var sid := str((stats as Dictionary).get("id", ""))
		var colored: Variant = colors.get(sid, null)
		if not colored is Dictionary or str((colored as Dictionary).get("front", "")) == "":
			continue
		var printed: Variant = (stats as Dictionary).get("front", {})
		if printed is Dictionary and str((printed as Dictionary).get("ma_color", "")) != "":
			continue
		probe_id = str(raw_id)
		probe_def = definition
		break
	expect.call(probe_id != "", "合并视图纯净性：找到可验注入色的方言件（%s）" % probe_id)
	if probe_id == "":
		return
	var before_def := JSON.stringify((probe_def.get("stats", {}) as Dictionary).get("front", {}))
	var before_piece := JSON.stringify((units[probe_id] as Dictionary).get("stats", {}))
	var unit := MergedMovement.unit_view(units[probe_id] as Dictionary, probe_def, colors)
	expect.call(str(unit.get("mobility", "")) != "",
		"合并视图纯净性：注入色生效（%s mobility=%s）" % [probe_id, str(unit.get("mobility", ""))])
	expect.call(JSON.stringify((probe_def.get("stats", {}) as Dictionary).get("front", {})) == before_def,
		"合并视图纯净性：单件归一如实不改写定义（%s）" % probe_id)
	expect.call(JSON.stringify((units[probe_id] as Dictionary).get("stats", {})) == before_piece,
		"合并视图纯净性：单件归一如实不改写单位")
	var view := MergedMovement.state_view(game, "soviet")
	expect.call((view.get("units", {}) as Dictionary).size() > 1000, "合并视图纯净性：全量视图单位数 >1000")
	expect.call(_tinted_faces(defs) == 0,
		"合并视图纯净性：全量归一如实不改写定义表（%d 面）" % _tinted_faces(defs))
	# 单位条目本身不带 `stats`（归一的唯一来源是 `openingUnitDefinitions[*].stats`）。
	# 这两条钉的是实际形状：写成 `_tinted_faces(units) == 0` 会恒真（`units` 里没有 stats），
	# 等于什么都没测；对照定义表件数才能证明「stats 在定义表、不在单位条目」。
	var defs_with_stats := _stats_bearing(defs)
	var units_with_stats := _stats_bearing(units)
	expect.call(defs_with_stats > 1000,
		"合并视图纯净性：归一来源是定义表（%d 件带 stats）" % defs_with_stats)
	expect.call(units_with_stats == 0,
		"合并视图纯净性：单位条目不自带 stats（%d 件带）" % units_with_stats)
	var text := MergedSave.to_text(game)
	expect.call(text.find("ma_color") < 0, "合并视图纯净性：存档文本不含注入色")
	var second := MergedMovement.state_view(game, "soviet")
	var drift := 0
	for raw_id: Variant in (view.get("units", {}) as Dictionary).keys():
		var first_unit: Dictionary = (view.get("units") as Dictionary)[raw_id]
		var again: Variant = (second.get("units", {}) as Dictionary).get(raw_id, null)
		if not again is Dictionary \
				or str((again as Dictionary).get("mobility", "")) != str(first_unit.get("mobility", "")):
			drift += 1
	expect.call(drift == 0, "合并视图纯净性：重复归一结果稳定（漂移 %d 件）" % drift)


static func _merged_overstack_cases(expect: Callable) -> void:
	# §4.8a 超堆叠消灭窗：清单口径、选择校验、落盘（盘面/死堆/日志）与拒绝码。
	var opened := Setup.open_merged("tfb-ttw", "september", 4321)
	expect.call(opened.ok, "合并超堆叠：九月合并开局可装配")
	if not opened.ok:
		return
	var g: Dictionary = opened.value
	var pending := MergedMovement.overstack_pending(g, "soviet")
	expect.call((pending as Array).size() == 3, "合并超堆叠：初设三格待裁决（%d 格）" % (pending as Array).size())
	var village: Dictionary = {}
	var second: Dictionary = {}
	for raw: Variant in pending:
		var row: Dictionary = raw
		if str(row.get("hex", "")) == "M95.128":
			village = row
		elif second.is_empty():
			second = row
	expect.call(not village.is_empty() and float(village.get("limit", 0.0)) == 10.0
		and float(village.get("re", 0.0)) > 10.0,
		"合并超堆叠：M95.128 按通规上限 10 RE 报出（当前 %s RE）" % str(village.get("re", 0.0)))
	var candidates: Array = village.get("units", []) as Array
	var scene: Dictionary = (MergedMovement.state_view(g, "soviet").units as Dictionary)
	var ordered := true
	var all_match := true
	var re_sum := 0.0
	var prior := 1e9
	for raw_unit: Variant in candidates:
		var unit: Dictionary = raw_unit
		if float(unit.get("re", 0.0)) > prior:
			ordered = false
		prior = float(unit.get("re", 0.0))
		re_sum += float(unit.get("re", 0.0))
		var shown: Dictionary = scene.get(str(unit.get("id", "")), {})
		if str(shown.get("side", "")) != "soviet" or not bool(shown.get("combat", false)) \
				or str(shown.get("hex", "")) != "M95.128":
			all_match = false
	expect.call((candidates as Array).size() >= 2 and ordered and all_match
		and absf(re_sum - float(village.get("re", 0.0))) < 0.01,
		"合并超堆叠：候选只列该格本方战斗单位、按 RE 降序且合计等于该格 RE（%d 枚 / %s RE）" % [
			(candidates as Array).size(), str(re_sum)])

	var wrong_hex := MergedMovement.resolve_overstack(g, "soviet", "M121.29",
		[str((candidates[0] as Dictionary).get("id", ""))])
	expect.call(not wrong_hex.ok and str(wrong_hex.get("errorCode", "")) == "link:overstack-hex",
		"合并超堆叠：不在待裁决清单的格按 link:overstack-hex 拒")
	var empty_pick := MergedMovement.resolve_overstack(g, "soviet", "M95.128", [])
	expect.call(not empty_pick.ok and str(empty_pick.get("errorCode", "")) == "link:overstack-choice",
		"合并超堆叠：空选择按 link:overstack-choice 拒")
	var small_id := ""
	for raw_unit: Variant in candidates:
		if float((raw_unit as Dictionary).get("re", 0.0)) <= 2.0:
			small_id = str((raw_unit as Dictionary).get("id", ""))
			break
	var dead_before := (g.deadPile as Array).size()
	var logs_before := (g.historyLog as Array).size()
	var too_few := MergedMovement.resolve_overstack(g, "soviet", "M95.128",
		[small_id] if small_id != "" else [])
	expect.call(small_id != "" and not too_few.ok
		and str(too_few.get("errorCode", "")) == "link:overstack-choice"
		and (g.deadPile as Array).size() == dead_before
		and (g.historyLog as Array).size() == logs_before,
		"合并超堆叠：选择不足以回到上限内即拒，且盘面/死堆/日志均不动")

	# 异侧守卫（`merged_overstack.gd` 的 side 检查）：该格实测没有轴心件，靠「一枚苏军件摘不掉」
	# 兜底也能得到同一个拒绝码，等于这条守卫没被测过；这里把一枚盘面轴心战斗件临时放进该格再试，
	# 用完立即还原 hex，避免污染后续断言。
	var axis_id := ""
	var axis_hex := ""
	var axis_piece: Dictionary = {}
	for raw_id4: Variant in (g.units as Dictionary).keys():
		var piece4: Dictionary = (g.units as Dictionary)[raw_id4]
		if str(piece4.get("side", "")) != "axis" or not bool(piece4.get("combat", false)):
			continue
		if str(piece4.get("hex", "")) == "" or str(piece4.get("status", "")) != "on-map":
			continue
		axis_id = str(raw_id4)
		axis_hex = str(piece4.get("hex", ""))
		axis_piece = piece4
		break
	expect.call(axis_id != "", "合并超堆叠：盘面存在可用的轴心战斗件（异侧守卫用例前提，%s）" % axis_id)
	var foreign_code := ""
	var foreign_message := ""
	var foreign_kept := false
	if axis_id != "":
		var dead_guard := (g.deadPile as Array).size()
		var logs_guard := (g.historyLog as Array).size()
		axis_piece["hex"] = "M95.128"
		var foreign := MergedMovement.resolve_overstack(g, "soviet", "M95.128", [axis_id])
		foreign_code = str(foreign.get("errorCode", ""))
		foreign_message = str(foreign.get("errorMessage", ""))
		foreign_kept = str(axis_piece.get("status", "")) == "on-map" \
			and str(axis_piece.get("hex", "")) == "M95.128" \
			and (g.deadPile as Array).size() == dead_guard \
			and (g.historyLog as Array).size() == logs_guard
		axis_piece["hex"] = axis_hex
	expect.call(foreign_code == "link:overstack-choice"
		and foreign_message.contains("只能消灭本方算子") and foreign_kept,
		"合并超堆叠：异侧件按「只能消灭本方算子」拒且盘面/死堆/日志不动（code=%s）" % foreign_code)

	var pick_ids: Array = []
	var remaining := float(village.get("re", 0.0))
	for raw_unit: Variant in candidates:
		if remaining <= 10.0:
			break
		pick_ids.append(str((raw_unit as Dictionary).get("id", "")))
		remaining -= float((raw_unit as Dictionary).get("re", 0.0))
	var solved := MergedMovement.resolve_overstack(g, "soviet", "M95.128", pick_ids)
	var all_dead: bool = solved.ok
	var dead_ok := (g.deadPile as Array).size() == dead_before + pick_ids.size()
	for raw_id5: Variant in pick_ids:
		var piece5: Dictionary = (g.units as Dictionary).get(str(raw_id5), {})
		if str(piece5.get("status", "")) != "dead" or str(piece5.get("hex", "")) != "":
			all_dead = false
	var logged := false
	for raw_entry: Variant in (g.historyLog as Array):
		if str((raw_entry as Dictionary).get("event", "")) == "overstack-eliminate":
			logged = str(((raw_entry as Dictionary).get("data", {}) as Dictionary).get("hex", "")) == "M95.128"
	expect.call(solved.ok and all_dead and dead_ok and logged,
		"合并超堆叠：消灭到 10 RE 内落盘（盘面 %d 枚转 dead、死堆同数、日志记 overstack-eliminate）" % pick_ids.size())
	var after := MergedMovement.overstack_pending(g, "soviet")
	var still_listed := false
	for raw: Variant in after:
		if str((raw as Dictionary).get("hex", "")) == "M95.128":
			still_listed = true
	expect.call((after as Array).size() == 2 and not still_listed,
		"合并超堆叠：裁决后该格退出清单，余下 %d 格仍待裁" % (after as Array).size())

	var routed := MergedMovement.apply_action(g, "soviet",
		{"type": "resolve-overstack", "hex": str(second.get("hex", "")),
			"unitIds": [str((((second.get("units", []) as Array)[0]) as Dictionary).get("id", ""))]})
	var routed_over: bool = not routed.ok and str(routed.get("errorCode", "")) == "link:overstack-choice"
	expect.call(routed.ok or routed_over,
		"合并超堆叠：动作入口把 resolve-overstack 转给同一校验（ok=%s code=%s）" % [
			str(routed.ok), str(routed.get("errorCode", ""))])


## §4.8a 段/阶段末硬闸门（#216）：基线按归一视图记、增援阶段不查、初设格宽免、新造成/加剧即拒。
static func _merged_stacking_gate_cases(expect: Callable) -> void:
	var sept := Setup.open_merged("tfb-ttw", "september", 4321)
	var jan := Setup.open_merged("tfb-ttw", "january", 4321)
	expect.call(sept.ok and jan.ok, "堆叠闸门：九月/一月合并开局可装配")
	if not sept.ok or not jan.ok:
		return
	var g: Dictionary = sept.value
	var sept_all: Variant = g.get("openingOverstack", {})
	var sept_map: Dictionary = sept_all if sept_all is Dictionary else {}
	var sept_hexes: Dictionary = {}
	if sept_map.get("soviet") is Dictionary:
		sept_hexes = sept_map["soviet"]
	expect.call((sept_hexes as Dictionary).size() == 3 and sept_hexes.has("M95.128")
		and sept_hexes.has("M96.110") and sept_hexes.has("M72.72"),
		"堆叠闸门：九月初设基线记 3 格（%d）" % (sept_hexes as Dictionary).size())
	# 基线必须与闸门同源（归一视图）：一月两格原始盘面只有 7/8 RE、归一后 12/14 RE，
	# 只用原始盘面会把这两格漏在基线外，等于把初设数据缺口算成玩家新造成的超堆叠。
	var jan_g: Dictionary = jan.value
	var jan_all: Variant = jan_g.get("openingOverstack", {})
	var jan_map: Dictionary = jan_all if jan_all is Dictionary else {}
	var jan_hexes: Dictionary = {}
	if jan_map.get("soviet") is Dictionary:
		jan_hexes = jan_map["soviet"]
	expect.call((jan_hexes as Dictionary).size() == 3 and jan_hexes.has("M80.136")
		and jan_hexes.has("M95.113") and jan_hexes.has("M78.128"),
		"堆叠闸门：一月基线按归一视图记 3 格（原始盘面只记得到 1 格）")
	expect.call(absf(float(jan_hexes.get("M80.136", 0.0)) - 12.0) < 0.01
		and absf(float(jan_hexes.get("M95.113", 0.0)) - 14.0) < 0.01,
		"堆叠闸门：一月基线 RE 取视图口径（12.0 / 14.0）")
	# 增援阶段不查（§4.8a：Reinforcement Phase 不检查）。
	var rein := MergedMovement.complete_phase(g, "soviet")
	expect.call(rein.ok and str((g.get("cursor", {}) as Dictionary).get("phase", "")) == "movement",
		"堆叠闸门：增援阶段末不查超堆叠（reinforcement → movement 放行）")
	# 初设固有格宽免：一月过完移动阶段末，3 个初设格仍超限也必须放行（日志照报）。
	var jan_rein := MergedMovement.complete_phase(jan_g, "soviet")
	var jan_move := MergedMovement.complete_phase(jan_g, "soviet")
	var jan_rows: Array = (jan_move.value as Dictionary).get("overstack", []) \
		if jan_move.value is Dictionary else []
	expect.call(jan_rein.ok and jan_move.ok and (jan_rows as Array).size() == 3
		and str((jan_g.get("cursor", {}) as Dictionary).get("phase", "")) == "supply",
		"堆叠闸门：初设固有 3 格按基线宽免放行，日志照报 3 格")
	# 新造成/加剧即拒：把一支 4 RE 级本方战斗件临时挪进一个 6–10 RE 的格（合计 12 RE），
	# 移动阶段末必须按 link:overstack 拒，且阶段原地不动（方便 UI 就着这格开消灭窗）。
	var view := MergedMovement.state_view(g, "soviet")
	var target := ""
	var donor := ""
	var per_hex := {}
	var ids := {}
	for raw_id: Variant in (view.units as Dictionary).keys():
		var u: Dictionary = (view.units as Dictionary)[raw_id]
		if str(u.get("side", "")) != "soviet" or not bool(u.get("combat", false)):
			continue
		var at := str(u.get("hex", ""))
		if at == "" or (sept_hexes as Dictionary).has(at):
			continue
		per_hex[at] = float(per_hex.get(at, 0.0)) + float(u.get("re", 0.0))
		if not ids.has(at):
			ids[at] = []
		(ids[at] as Array).append(str(raw_id))
	for raw_at: Variant in per_hex.keys():
		if float(per_hex[raw_at]) >= 6.0 and float(per_hex[raw_at]) <= 10.0:
			target = str(raw_at)
			break
	if target != "":
		for raw_at2: Variant in ids.keys():
			if str(raw_at2) == target:
				continue
			for raw_id2: Variant in (ids[raw_at2] as Array):
				var u2: Dictionary = (view.units as Dictionary)[raw_id2]
				if float(u2.get("re", 0.0)) >= 4.0:
					donor = str(raw_id2)
					break
			if donor != "":
				break
	expect.call(target != "" and donor != "",
		"堆叠闸门：找到注入位（%s 起步 %s RE + %s）" % [target,
			str(per_hex.get(target, 0.0)), donor])
	if target == "" or donor == "":
		return
	(g["units"] as Dictionary)[donor]["hex"] = target
	var refused := MergedMovement.complete_phase(g, "soviet")
	var hexes: Array = refused.get("hexes", []) as Array
	expect.call(not refused.ok and str(refused.get("errorCode", "")) == "link:overstack"
		and (hexes as Array).size() == 1
		and str((hexes[0] as Dictionary).get("hex", "")) == target
		and float((hexes[0] as Dictionary).get("re", 0.0)) > 10.0
		and str((g.get("cursor", {}) as Dictionary).get("phase", "")) == "movement",
		"堆叠闸门：移动阶段末新造成的超堆叠格按 link:overstack 拒，阶段原地不动")
	# 同一格写进基线（等于承认是初设固有）后应放行：基线读的是同一口径。
	var base_now_v: Variant = g.get("openingOverstack", {})
	var base_now: Dictionary = base_now_v if base_now_v is Dictionary else {}
	if not (base_now.get("soviet") is Dictionary):
		base_now["soviet"] = {}
	(base_now["soviet"] as Dictionary)[target] = float(per_hex[target]) + 4.0
	var waived := MergedMovement.complete_phase(g, "soviet")
	expect.call(waived.ok and str((g.get("cursor", {}) as Dictionary).get("phase", "")) == "supply",
		"堆叠闸门：同格写进基线后放行（基线/闸门同一 RE 口径）")
	# 兼容整回合接口（`MergedCampaign.end_phase` 直调，拿不到视图）走同一闸门：
	# 一月三个初设格在原始盘面是 7/8/11 RE，只有 M78.128 超限且在基线内，因此不能误拦。
	var raw_step := MergedCampaign.end_phase(jan_g, "soviet")
	expect.call(raw_step.ok,
		"堆叠闸门：兼容接口退回原始盘面也不误拦初设格（%s）" % str(raw_step.get("errorCode", "ok")))


## §4.8a 消灭窗与阶段闸门同口径：窗口排除基线格、拒绝体直接可开窗、消灭后重试放行。#219。
static func _merged_overstack_close_cases(expect: Callable) -> void:
	var sept := Setup.open_merged("tfb-ttw", "september", 4321)
	expect.call(sept.ok, "消灭窗：九月合并开局可装配")
	if not sept.ok:
		return
	var g: Dictionary = sept.value
	# 全量清单含初设 3 格（诊断口径），窗口为 0（闸门口径）：这一差异就是「基线宽免」。
	var all_rows := MergedMovement.overstack_pending(g, "soviet")
	var win_rows := MergedMovement.overstack_window(g, "soviet")
	expect.call((all_rows as Array).size() == 3 and (win_rows as Array).is_empty(),
		"消灭窗：全量清单报 3 格初设超堆叠，窗口按基线宽免为空（画窗必须用窗口，否则会逼玩家消灭初设件）")
	# 增援阶段不查（§4.8a），放到移动阶段末再制造新超堆叠。
	var rein := MergedMovement.complete_phase(g, "soviet")
	expect.call(rein.ok, "消灭窗：增援阶段末放行到移动阶段（%s）" % str(rein.get("errorCode", "ok")))
	var view := MergedMovement.state_view(g, "soviet")
	var baseline: Dictionary = {}
	var base_all: Variant = g.get("openingOverstack", {})
	if base_all is Dictionary and (base_all as Dictionary).get("soviet") is Dictionary:
		baseline = (base_all as Dictionary)["soviet"]
	var per_hex := {}
	var ids := {}
	for raw_id: Variant in (view.units as Dictionary).keys():
		var u: Dictionary = (view.units as Dictionary)[raw_id]
		if str(u.get("side", "")) != "soviet" or not bool(u.get("combat", false)):
			continue
		var at := str(u.get("hex", ""))
		if at == "" or baseline.has(at):
			continue
		per_hex[at] = float(per_hex.get(at, 0.0)) + float(u.get("re", 0.0))
		if not ids.has(at):
			ids[at] = []
		(ids[at] as Array).append(str(raw_id))
	var target := ""
	var donor := ""
	for raw_at: Variant in per_hex.keys():
		if float(per_hex[raw_at]) >= 6.0 and float(per_hex[raw_at]) <= 10.0:
			target = str(raw_at)
			break
	if target != "":
		for raw_at2: Variant in ids.keys():
			if str(raw_at2) == target:
				continue
			for raw_id2: Variant in (ids[raw_at2] as Array):
				if float((view.units as Dictionary)[raw_id2].get("re", 0.0)) >= 4.0:
					donor = str(raw_id2)
					break
			if donor != "":
				break
	expect.call(target != "" and donor != "",
		"消灭窗：找到注入位（%s 起步 %s RE + %s）" % [target, str(per_hex.get(target, 0.0)), donor])
	if target == "" or donor == "":
		return
	(g["units"] as Dictionary)[donor]["hex"] = target
	var refused := MergedMovement.complete_phase(g, "soviet")
	var hexes: Array = refused.get("hexes", []) as Array
	var window: Array = refused.get("window", []) as Array
	var refused_row: Dictionary = window[0] as Dictionary if not window.is_empty() else {}
	expect.call(not refused.ok and str(refused.get("errorCode", "")) == "link:overstack"
		and (hexes as Array).size() == 1 and str((hexes[0] as Dictionary).get("hex", "")) == target,
		"消灭窗：移动阶段末新造成的超堆叠按 link:overstack 拒，拒绝体给出该格")
	expect.call(not refused_row.is_empty() and str(refused_row.get("hex", "")) == target
		and (refused_row.get("units", []) as Array).size() >= 2,
		"消灭窗：拒绝体里的 window 直接带候选明细（%d 枚），UI 无需自己再算清单" % \
			((refused_row.get("units", []) as Array) as Array).size())
	var standalone := MergedMovement.overstack_window(g, "soviet")
	expect.call((standalone as Array).size() == 1
		and str((standalone[0] as Dictionary).get("hex", "")) == target
		and (standalone[0] as Dictionary).get("units", []) == refused_row.get("units", []),
		"消灭窗：独立入口 overstack_window 与闸门拒绝体同源（同格、同候选）")
	# 按候选 RE 从大到小贪心选择，直到该格 RE 落到上限内（判据与上限仍由 L1 校验）。
	var limit := float(refused_row.get("limit", 10.0))
	var rest := float(refused_row.get("re", 0.0))
	var picks: Array = []
	for raw_unit: Variant in (refused_row.get("units", []) as Array):
		if rest <= limit:
			break
		picks.append(str((raw_unit as Dictionary).get("id", "")))
		rest -= float((raw_unit as Dictionary).get("re", 0.0))
	var settled := MergedMovement.resolve_overstack(g, "soviet", target, picks)
	expect.call(settled.ok and (MergedMovement.overstack_window(g, "soviet") as Array).is_empty(),
		"消灭窗：按窗口候选消灭到上限内后窗口清空（消灭 %d 枚，余 %s RE）" % [
			(picks as Array).size(), str(rest)])
	var retried := MergedMovement.complete_phase(g, "soviet")
	expect.call(retried.ok and str((g.get("cursor", {}) as Dictionary).get("phase", "")) == "supply",
		"消灭窗：消灭后重试同一次阶段推进即放行（阶段未回退，%s）" % str(retried.get("errorCode", "ok")))
	var again := MergedMovement.resolve_overstack(g, "soviet", target,
		[str((picks[0]) if not picks.is_empty() else "")])
	expect.call(not again.ok and str(again.get("errorCode", "")) == "link:overstack-hex",
		"消灭窗：已解格再次提交按 link:overstack-hex 拒（清单不再含该格）")
	expect.call((MergedMovement.overstack_pending(g, "soviet") as Array).size() == 3,
		"消灭窗：全量清单仍报初设 3 格（诊断口径不受窗口过滤影响）")


## CRM 05「铁十字」独立胜负（控制档接线 + 追溯补给如实留待 12.6）。#218。
static func _merged_crimea_victory_cases(expect: Callable) -> void:
	var sept := Setup.open_merged("ttw-crimea", "september", 4321)
	expect.call(sept.ok, "CRM 05 胜负：铁十字合并开局可装配")
	if not sept.ok:
		return
	var game: Dictionary = sept.value
	var comp := MergedCrimeaVictory.component(game)
	var bands: Array = comp.get("bands", [])
	expect.call(str(comp.get("status", "")) == "scored" and str(comp.get("winner", "")) == "axis"
		and str(comp.get("level", "")) == "operational" and str(comp.get("reason", "")) == "final",
		"CRM 05 开局：塞港两城格与刻赤均初设轴心，Feodosiya 档命中判轴心战役级胜利（原文顺序自上而下）")
	expect.call(bands.size() == 5 and str((bands[4] as Dictionary).get("winner", "")) == "draw",
		"CRM 05 五档全列（含末档「其余为平局」），命中档之外仍逐条给出供界面显示")
	var control: Dictionary = comp.get("control", {})
	var sev: Array = comp.get("sevastopol", [])
	expect.call(str((control.get("F10.04", {}) as Dictionary).get("world", "")) == "M80.4"
		and str((control.get("F11.05", {}) as Dictionary).get("world", "")) == "M81.5"
		and str((control.get("F33.08", {}) as Dictionary).get("world", "")) == "M103.8"
		and str((control.get("F45.10", {}) as Dictionary).get("world", "")) == "M115.10"
		and sev.size() == 2 and str(sev[0]) == "M80.4" and str(sev[1]) == "M81.5",
		"CRM 05 印刷格经 `LinkMap.to_world` 投影成世界格，塞港两格取自地图地名派生")
	var trace: Dictionary = comp.get("trace", {})
	expect.call(str(trace.get("status", "")) == "not-wired", "CRM 05 追溯补给档如实标 not-wired（12.6 未建）")

	# 苏军控制塞港两城格 → 战略档，优先于 Feodosiya 的战役级。
	var g2: Dictionary = game.duplicate(true)
	var hexes2: Dictionary = g2.get("hexControl", {}) if g2.get("hexControl") is Dictionary else {}
	hexes2["M80.4"] = "soviet"
	hexes2["M81.5"] = "soviet"
	g2["hexControl"] = hexes2
	var comp2 := MergedCrimeaVictory.component(g2)
	expect.call(str(comp2.get("status", "")) == "scored" and str(comp2.get("winner", "")) == "soviet"
		and str(comp2.get("level", "")) == "strategic",
		"CRM 05 苏军控制塞港两格 → 苏军战略级（控制档优先于轴心 Feodosiya 档）")

	# 只控一格不算（原文要求两个城市格）。
	var g3: Dictionary = game.duplicate(true)
	var hexes3: Dictionary = g3.get("hexControl", {}) if g3.get("hexControl") is Dictionary else {}
	hexes3["M80.4"] = "soviet"
	g3["hexControl"] = hexes3
	var comp3 := MergedCrimeaVictory.component(g3)
	expect.call(str(comp3.get("winner", "")) == "axis" and str(comp3.get("level", "")) == "operational",
		"CRM 05 只控塞港一格不成立苏军战略档，落回 Feodosiya 战役级")

	# 苏军陆战单位进入塞港 10 格内：位置命中但补给未判 → 不冒充已结算。
	var anchor := str((control.get("F10.04", {}) as Dictionary).get("world", ""))
	var g4: Dictionary = game.duplicate(true)
	var moved := _crimea_move_one(g4, "soviet", anchor, true)
	expect.call(moved != "", "CRM 05 用例：能把一个苏军单位挪到塞港附近（%s）" % anchor)
	var comp4 := MergedCrimeaVictory.component(g4)
	expect.call(str(comp4.get("status", "")) == "pending-trace" and str(comp4.get("winner", "")) == ""
		and (comp4.get("blockedBy", []) as Array).has("trace_within"),
		"CRM 05 苏军战斗单位在塞港 10 格内：该档补给未判，结论未定如实标 pending-trace 且不给 winner")
	var facts4: Dictionary = ((((comp4.get("bands", []) as Array)[1] as Dictionary)
		.get("conditions", []) as Array)[0] as Dictionary).get("facts", {})
	expect.call(int(facts4.get("units", 0)) == 1 and int(facts4.get("nearestDistance", -1)) == 0,
		"CRM 05 位置档事实：命中单位数 1、最近距离 0（距离走 `HexGrid.distance`）")

	# 换成非战斗单位 → 不满足 Attack-Capable，直接落回 Feodosiya 档。
	var g5: Dictionary = game.duplicate(true)
	_crimea_move_one(g5, "soviet", anchor, false)
	var comp5 := MergedCrimeaVictory.component(g5)
	expect.call(str(comp5.get("status", "")) == "scored" and str(comp5.get("winner", "")) == "axis",
		"CRM 05 非 Attack-Capable 单位不算位置档，直接判 Feodosiya 战役级")

	# 苏军拿 Feodosiya、轴心拿刻赤 → 轴心战略档优先于平局。
	var g6: Dictionary = game.duplicate(true)
	var hexes6: Dictionary = g6.get("hexControl", {}) if g6.get("hexControl") is Dictionary else {}
	hexes6["M103.8"] = "soviet"
	g6["hexControl"] = hexes6
	var comp6 := MergedCrimeaVictory.component(g6)
	expect.call(str(comp6.get("winner", "")) == "axis" and str(comp6.get("level", "")) == "strategic",
		"CRM 05 苏军拿 Feodosiya、轴心控刻赤 → 轴心战略级（先于平局档）")
	var hexes7: Dictionary = g6.get("hexControl", {}) if g6.get("hexControl") is Dictionary else {}
	hexes7["M115.10"] = "soviet"
	g6["hexControl"] = hexes7
	var comp7 := MergedCrimeaVictory.component(g6)
	expect.call(str(comp7.get("winner", "")) == "draw" and str(comp7.get("level", "")) == "draw",
		"CRM 05 四格都不在原文档上 → 平局档")

	# 无该表的联动包不硬塞组件。
	var tfb_sept := Setup.open_merged("tfb-ttw", "september", 4321)
	var empty := MergedCrimeaVictory.component(tfb_sept.value)
	expect.call(str(empty.get("status", "")) == "not-wired" and not empty.has("bands"),
		"CRM 05 缺独立胜负表的开局（TFB-TTW）返回 not-wired，不凭控制猜结果")
	var out := MergedVictory.outcome(game)
	var out_crm: Dictionary = (out.get("components", {}) as Dictionary).get("crimea", {}) \
		if (out.get("components", {}) as Dictionary).get("crimea") is Dictionary else {}
	expect.call(str(out_crm.get("status", "")) == "scored" and str(out_crm.get("winner", "")) == "axis",
		"终局分栏的 crimea 组件已接线（不再是 not-wired）")


## CRM 05 ②档的追溯补给接线（§12.6 + #223 源表）。#224。
## 终局由 `merged_victory.crimea_trace` 装一次网、把「候选单位各自有无追溯补给」算成纯数据，
## 组件只消费数据；未传时仍如实 `not-wired`（中局展示不装网、不冒充已判）。
static func _merged_crimea_trace_cases(expect: Callable) -> void:
	var sept := Setup.open_merged("ttw-crimea", "september", 4321)
	expect.call(sept.ok, "CRM 05 追溯：ttw-crimea/september 可开局")
	if not sept.ok:
		return
	var game: Dictionary = sept.value
	var trace := MergedVictory.crimea_trace(game)
	expect.call(str(trace.get("status", "")) == "wired" and str(trace.get("side", "")) == "soviet"
		and str(trace.get("from", "")) == "M80.4" and int(trace.get("radius", 0)) == 10,
		"CRM 05 追溯：网按原文条件装（soviet / F10.04→M80.4 / 10 格），%s" % str(trace))
	expect.call((trace.get("candidates", []) as Array).is_empty() and int(trace.get("tracedCount", -1)) == 0
		and not bool(trace.get("any", true)),
		"CRM 05 追溯：9 月初设塞港 10 格内无苏军 Attack-Capable 单位，②档按位置即不成立")
	var comp := MergedCrimeaVictory.component(game, trace)
	expect.call(str((comp.get("trace", {}) as Dictionary).get("status", "")) == "wired"
		and str(comp.get("status", "")) == "scored" and str(comp.get("winner", "")) == "axis"
		and str(comp.get("level", "")) == "operational",
		"CRM 05 追溯：注入网后②档给确定结论（不挂 pending-trace），落到 Feodosiya 战役级")
	expect.call(not (comp.get("blockedBy", []) as Array).has("trace_within"),
		"CRM 05 追溯：注入网后 blockedBy 不再含 trace_within")

	# 位置命中但该格无追溯补给（1943-09 苏军源在半岛外）→ ②档确定不成立，而不是未判。
	var near: Dictionary = game.duplicate(true)
	var anchor_hex := str(trace.get("from", ""))
	expect.call(_crimea_move_one(near, "soviet", "M80.5", true) != "",
		"CRM 05 追溯用例：能把一个苏军战斗单位挪到 M80.5")
	var near_trace := MergedVictory.crimea_trace(near)
	expect.call((near_trace.get("candidates", []) as Array).size() == 1
		and int(near_trace.get("tracedCount", -1)) == 0 and not bool(near_trace.get("any", true)),
		"CRM 05 追溯：塞港相邻格的苏军战斗单位在 1943-09 无追溯补给（%s）" % str(near_trace.get("candidates", [])))
	var near_comp := MergedCrimeaVictory.component(near, near_trace)
	expect.call(str(near_comp.get("status", "")) == "scored" and str(near_comp.get("winner", "")) == "axis",
		"CRM 05 追溯：有位置、无补给 → ②档确定不成立（不写成 pending-trace）")
	var facts_near: Dictionary = ((((near_comp.get("bands", []) as Array)[1] as Dictionary)
		.get("conditions", []) as Array)[0] as Dictionary).get("facts", {})
	expect.call(int(facts_near.get("units", -1)) == 1 and int(facts_near.get("traced", -1)) == 0
		and str(facts_near.get("trace", "")) == "wired",
		"CRM 05 追溯：②档事实带出候选数 1、可追溯 0、trace=wired")

	# 有追溯补给 → ②档成立并优先于③④⑤（用注入数据，避免依赖某档盘面是否真打得到半岛）。
	var wired := {"status": "wired", "side": "soviet", "from": anchor_hex, "radius": 10,
		"attackCapable": true,
		"candidates": [{"id": "probe", "hex": anchor_hex, "distance": 0, "mobility": "leg", "trace": true}],
		"traced": {"probe": true}, "tracedCount": 1, "any": true}
	var ok_comp := MergedCrimeaVictory.component(game, wired)
	expect.call(str(ok_comp.get("status", "")) == "scored" and str(ok_comp.get("winner", "")) == "soviet"
		and str(ok_comp.get("level", "")) == "operational" and str(ok_comp.get("reason", "")) == "final",
		"CRM 05 追溯：有追溯补给时②档成立，判苏军战役级（优先于轴心 Feodosiya 档）")
	expect.call(int((ok_comp.get("trace", {}) as Dictionary).get("candidates", -1)) == 1
		and int((ok_comp.get("trace", {}) as Dictionary).get("traced", -1)) == 1,
		"CRM 05 追溯：trace 块带出候选数与被判通的格数")

	# 串档防护：注入的 trace 与本条条件 side/from/radius 对不上时按未注入处理。
	var mismatched := {"status": "wired", "side": "soviet", "from": "M999.999", "radius": 10,
		"candidates": [], "traced": {}, "tracedCount": 0, "any": false}
	var moved_g: Dictionary = game.duplicate(true)
	_crimea_move_one(moved_g, "soviet", anchor_hex, true)
	var mm_comp := MergedCrimeaVictory.component(moved_g, mismatched)
	expect.call(str(mm_comp.get("status", "")) == "pending-trace"
		and (mm_comp.get("blockedBy", []) as Array).has("trace_within"),
		"CRM 05 追溯：注入的 trace 与原文条件锚点不一致 → 按未注入处理，仍挂 pending-trace")

	# 中局展示：不给 trace 就绝不装网（不冒充已判、也不拖慢每帧）。
	var lazy := MergedVictory.outcome(game)
	var lazy_crimea: Dictionary = (lazy.get("components", {}) as Dictionary).get("crimea", {})
	expect.call(str((lazy_crimea.get("trace", {}) as Dictionary).get("status", "")) == "not-wired",
		"CRM 05 追溯：`outcome` 不带 trace 时不装网，crimea 组件的 trace 如实 not-wired")

	# 中途突然死亡也是终局（`merged_campaign.gd` 苏军清整阶段末调 `screen_sudden`，不经过 `settle_end`）：
	# 这条出口同样要装网，否则②档在真实自动回归路径上仍停在中局口径（not-wired）。
	var sd_g: Dictionary = game.duplicate(true)
	(sd_g.get("vpLedger", {}) as Dictionary)["score"] = -2
	var sd_verdict := MergedVictory.screen_sudden(sd_g)
	var sd_out_v: Variant = sd_g.get("outcome", {})
	var sd_out: Dictionary = sd_out_v if sd_out_v is Dictionary else {}
	var sd_comps_v: Variant = sd_out.get("components", {})
	var sd_comps: Dictionary = sd_comps_v if sd_comps_v is Dictionary else {}
	var sd_crimea_v: Variant = sd_comps.get("crimea", {})
	var sd_crimea: Dictionary = sd_crimea_v if sd_crimea_v is Dictionary else {}
	expect.call(str(sd_verdict.get("winner", "")) == "axis"
		and str((sd_crimea.get("trace", {}) as Dictionary).get("status", "")) == "wired"
		and bool(sd_g.get("over", false)) == false,
		"CRM 05 追溯：中途突然死亡（screen_sudden，不经 settle_end）也装网，②档 trace 块为 wired")

## 把一个单位挪到 `hex`（`combat` 由 `attack` 决定），返回被挪的 id（无合适单位返回空）。
static func _crimea_move_one(game: Dictionary, side: String, hex: String, attack: bool) -> String:
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	for raw_id: Variant in units.keys():
		var u: Dictionary = units[raw_id]
		if str(u.get("side", "")) != side or str(u.get("status", "")) != "on-map":
			continue
		u["hex"] = hex
		u["combat"] = attack
		u.erase("attackCapable")
		return str(raw_id)
	return ""


## §19.0e 港口作补给源（含 CRM 1.1d 分方档位）。#220。
## 通规：专属规则规定哪些港口是补给源；容量跌破 1SP 则失去该能力。
## 三作专规逐条核过：TFB 2.1a/3.1a 与 TTW 2.1a/3.1a 只把地图边沿带道路或铁轨的格定为补给源，
## 未把任何港口列为补给源；只有 CRM 1.1d 把港口定为源并分方给档（轴心跌破 1SP 即失源，
## 苏联仍是 1T 供 2RE 的有限源）。本组用例同时验「不把 CRM 专规外推到 TFB/TTW」。
static func _merged_port_supply_cases(expect: Callable) -> void:
	var opened := Setup.open_merged("ttw-crimea", "september", 4321)
	expect.call(opened.ok, "港口补给源：ttw-crimea/september 可开局")
	if not opened.ok:
		return
	var g: Dictionary = opened.value
	var axis_rows := MergedPorts.supply_source_rows(g, "axis")
	var soviet_rows := MergedPorts.supply_source_rows(g, "soviet")
	expect.call((axis_rows as Array).size() == 18 and (soviet_rows as Array).size() == 18,
		"港口补给源：两方向各报 18 个印面港口（%d/%d）" % [
			(axis_rows as Array).size(), (soviet_rows as Array).size()])
	var axis_src := _supply_hexes(axis_rows)
	var small: Array = []
	var foreign: Array = []
	for raw: Variant in axis_rows:
		var row: Dictionary = raw
		match str(row.get("reason", "")):
			"spec:19.0e-capacity":
				small.append(str(row.get("hex", "")))
			"spec:port-not-source":
				foreign.append(str(row.get("hex", "")))
	expect.call(axis_src.size() == 15 and small.size() == 2 and foreign.size() == 1,
		"港口补给源：轴心 1943-09 开局 15 港可作源、2 港容量不足 1SP、1 港非克里米亚属（%d/%d/%d）" % [
			axis_src.size(), small.size(), foreign.size()])
	expect.call(small.has("M114.9") and small.has("M116.10") and foreign == ["M55.36"],
		"港口补给源：容量不足的是 2T 的卡米什布伦与 1T 的科隆卡，非克里米亚属的是第三冬图的敖德萨")
	expect.call(_supply_hexes(soviet_rows).is_empty()
		and _reason_count(soviet_rows, "link:port-owner") == 18,
		"港口补给源：苏军在敌方控制的港口一无所得（18 港全 link:port-owner）")
	var view_axis := MergedMovement.state_view(g, "axis")
	var env_axis := MergedFuel.environment(g, view_axis, "axis")
	var axis_env_sources: Array = env_axis.get("sources", [])
	var net_axis: RefCounted = env_axis.get("network")
	var axis_ports_in := 0
	for hex: String in axis_src:
		if axis_env_sources.has(hex):
			axis_ports_in += 1
	expect.call(axis_ports_in >= 13 and axis_ports_in <= axis_src.size(),
		("港口补给源：可用港口装进补给网 sources（%d/%d 格；差额按 §13.3c 可卸车格须本方控制扣）。"
		+ "§12.6a① 起 sources 是「印面符号 + 港口 + 边缘/点名源」全集（当前 %d 格）") % [
			axis_ports_in, axis_src.size(), axis_env_sources.size()])
	expect.call(bool(net_axis.call("has_trace", "M80.4", "wheel")),
		"港口补给源：塞瓦斯托波尔成为追溯补给锚（has_trace=true）")
	var env_soviet := MergedFuel.environment(g, MergedMovement.state_view(g, "soviet"), "soviet")
	var net_soviet: RefCounted = env_soviet.get("network")
	var soviet_sources: Array = env_soviet.get("sources", [])
	expect.call(not soviet_sources.has("M80.4")
		and not bool(net_soviet.call("has_trace", "M80.4", "wheel")),
		"港口补给源：苏军方向没有任何克里米亚港口源（sources 只来自 §12.6a① 边缘/点名源），同一格也取不到追溯")
	var tfb := Setup.open_merged("tfb-ttw", "september", 4321)
	if tfb.ok:
		var tfb_rows := MergedPorts.supply_source_rows(tfb.value, "axis")
		expect.call((tfb_rows as Array).size() == 2 and _supply_hexes(tfb_rows).is_empty()
			and _reason_count(tfb_rows, "spec:port-not-source") == 2,
			"港口补给源：第三冬图的港口按 TTW 2.1a 不是补给源（%d 港全 spec:port-not-source）"
				% (tfb_rows as Array).size())
	# 容量档：12T 的赫尔松吃 4 点命中 → 1T（<1SP），轴心按 §19.0e 失源。
	var damaged: Dictionary = g.duplicate(true)
	damaged["portDamage"] = {"M76.34": 4}
	var damaged_rows := MergedPorts.supply_source_rows(damaged, "axis")
	expect.call(_reason_count(damaged_rows, "spec:19.0e-capacity") == 3
		and not _supply_hexes(damaged_rows).has("M76.34"),
		"港口补给源：4 点命中的赫尔松（12T→1T）按 §19.0e 失去补给源能力（容量不足档 %d 港）"
			% _reason_count(damaged_rows, "spec:19.0e-capacity"))
	# 分方档：塞港改由苏军控制并吃 4 点命中（8T→2T）→ 苏军是有限源（2T×2RE=4RE），轴心则失源。
	var flipped: Dictionary = g.duplicate(true)
	flipped["hexControl"] = {"M80.4": "soviet"}
	flipped["portDamage"] = {"M80.4": 4}
	var flipped_rows := MergedPorts.supply_source_rows(flipped, "soviet")
	var sev_soviet := _supply_row(flipped_rows, "M80.4")
	expect.call(not sev_soviet.is_empty() and bool(sev_soviet.get("limited", false))
		and is_equal_approx(float(sev_soviet.get("reLimit", 0.0)), 4.0),
		"港口补给源：CRM 1.1d 苏军有限档——2T 当前容量的塞港供 4RE 追溯（reLimit=%.1f）"
			% float(sev_soviet.get("reLimit", 0.0)))
	var axis_flipped := _supply_row(MergedPorts.supply_source_rows(flipped, "axis"), "M80.4")
	expect.call(not axis_flipped.is_empty() and not bool(axis_flipped.get("supplySource", false))
		and str(axis_flipped.get("reason", "")) == "link:port-owner",
		"港口补给源：同一格换轴心看是她方港口，不作本方源")
	# §19.0a/§4.5a：未抵消敌 ZOC 关停港口；己方单位抵消后恢复作源。
	var zoc_rows := MergedPorts.supply_source_rows(g, "axis", {"zoc": ["M80.4"], "friendly": {}})
	expect.call(_reason_count(zoc_rows, "naval:19.0a-zoc") == 1
		and not _supply_hexes(zoc_rows).has("M80.4"),
		"港口补给源：未抵消敌 ZOC 关停塞港，容量够也不作源（§19.0a）")
	var negated_rows := MergedPorts.supply_source_rows(g, "axis",
		{"zoc": ["M80.4"], "friendly": {"M80.4": true}})
	expect.call(_supply_hexes(negated_rows).has("M80.4"),
		"港口补给源：己方单位抵消 ZOC 后港口恢复作源（§4.5a 追溯补给可抵消）")
	var listed := MergedPorts.supply_source_hexes(g, "axis")
	expect.call(listed == axis_src and not (listed as Array).is_empty(),
		"港口补给源：只读入口 supply_source_hexes 与逐港行的源集一致且已排序（%d）"
			% (listed as Array).size())
	# CRM 1.1d：轴心两类港口共有的前提——控塞港；苏军侧不受此门。
	var sev_row := _supply_row(axis_rows, "M80.4")
	expect.call(str(sev_row.get("sevGate", "")) == "held"
		and _reason_count(axis_rows, "spec:19.0e-no-sevastopol") == 0,
		"港口补给源：1943-09 开局轴心控塞港，塞港门为 held、无港口因失塞港失源")
	var sev_lost: Dictionary = g.duplicate(true)
	var hc: Dictionary = (sev_lost.get("hexControl", {}) as Dictionary).duplicate()
	hc["M80.4"] = "soviet"
	hc["M81.5"] = "soviet"
	sev_lost["hexControl"] = hc
	# 塞港两城里只有 M80.4 带港口列（M81.5 是城格），故翻给苏军后轴心侧少的那一格变「她方港口」，
	# 其余 16 个仍在轴心手里的克里米亚港口（含原本 2 个容量不足档）全锁在塞港门上。
	var lost_rows := MergedPorts.supply_source_rows(sev_lost, "axis")
	expect.call(_supply_hexes(lost_rows).is_empty()
		and _reason_count(lost_rows, "spec:19.0e-no-sevastopol") == 16
		and _reason_count(lost_rows, "link:port-owner") == 1
		and _reason_count(lost_rows, "spec:port-not-source") == 1,
		"港口补给源：塞港翻给苏军后轴心 16 个克里米亚港口全失源（含容量够的与容量不足的）、塞港格归她方、1 港非本作（%d 失源 / %d 她方 / %d 非本作）"
			% [_reason_count(lost_rows, "spec:19.0e-no-sevastopol"),
				_reason_count(lost_rows, "link:port-owner"),
				_reason_count(lost_rows, "spec:port-not-source")])
	var lost_soviet := MergedPorts.supply_source_rows(sev_lost, "soviet")
	expect.call(_supply_hexes(lost_soviet).has("M80.4")
		and str(_supply_row(lost_soviet, "M80.4").get("sevGate", "")) == "n/a",
		"港口补给源：苏军侧不受塞港门（同一状态下塞港归苏军即作源，sevGate=n/a）")


static func _supply_hexes(rows: Array) -> Array:
	var out: Array = []
	for raw: Variant in rows:
		if bool((raw as Dictionary).get("supplySource", false)):
			out.append(str((raw as Dictionary).get("hex", "")))
	out.sort()
	return out


static func _reason_count(rows: Array, reason: String) -> int:
	var total := 0
	for raw: Variant in rows:
		if str((raw as Dictionary).get("reason", "")) == reason:
			total += 1
	return total


static func _supply_row(rows: Array, hex: String) -> Dictionary:
	for raw: Variant in rows:
		if str((raw as Dictionary).get("hex", "")) == hex:
			return raw
	return {}


## §19.0f 海运（Sea Cap）+ §19.0a 装卸容量台账。#217。
static func _merged_sealift_cases(expect: Callable) -> void:
	var sept := Setup.open_merged("ttw-crimea", "september", 4321)
	var jan := Setup.open_merged("tfb-ttw", "january", 4321)
	var tfb_sept := Setup.open_merged("tfb-ttw", "september", 4321)
	expect.call(sept.ok and jan.ok and tfb_sept.ok, "海运：三档合并开局可装配")
	if not sept.ok or not jan.ok or not tfb_sept.ok:
		return
	# ① 底值查表：只抄成员作品剧本印值；缺数据的档给空表（海运按 0 拒，不拿别档顶替）。
	var cap_sept_v: Variant = (sept.value as Dictionary).get("seaCap", {})
	var cap_jan_v: Variant = (jan.value as Dictionary).get("seaCap", {})
	var cap_tfb_v: Variant = (tfb_sept.value as Dictionary).get("seaCap", {})
	var cap_sept: Dictionary = cap_sept_v if cap_sept_v is Dictionary else {}
	var cap_jan: Dictionary = cap_jan_v if cap_jan_v is Dictionary else {}
	var cap_tfb: Dictionary = cap_tfb_v if cap_tfb_v is Dictionary else {}
	expect.call(absf(float(cap_sept.get("soviet", 0.0)) - 2.0) < 0.01
		and absf(float(cap_sept.get("axis", 0.0)) - 2.0) < 0.01,
		"海运：铁十字 1943 苏军 2 SP / 轴心 2 SP")
	expect.call(absf(float(cap_jan.get("soviet", 0.0)) - 3.0) < 0.01
		and absf(float(cap_jan.get("axis", 0.0)) - 1.0) < 0.01,
		"海运：一月档沿用达摩克利斯之剑套装 3 SP / 1 SP")
	expect.call(cap_tfb.is_empty(), "海运：tfb-ttw 九月档剧本无 Sea Cap 印值 → 空表")
	# ② 硬编码底值不得与作品剧本数据漂开：逐项对表铁十字 `meta.sea_cap_values`
	# （`JsonFile.read` 给的是 `{ok, value:{document:…}}`，正文在 `value.document` 里）。
	var read: Dictionary = JsonFile.read("res://works/crimea/scenarios/05-cross-of-iron/data.json")
	var outer_v: Variant = read.get("value", {})
	var doc_v: Variant = (outer_v as Dictionary).get("document", {}) if outer_v is Dictionary else {}
	var data: Dictionary = doc_v if doc_v is Dictionary else {}
	var meta_v: Variant = data.get("meta", {})
	var values_v: Variant = (meta_v as Dictionary).get("sea_cap_values", {}) if meta_v is Dictionary else {}
	var values: Dictionary = values_v if values_v is Dictionary else {}
	var rules_1943: Dictionary = Crimea.sea_cap_values("1943-09-26")
	var rules_1944: Dictionary = Crimea.sea_cap_values("1944-01-01")
	expect.call(not values.is_empty()
		and absf(float(values.get("soviet_1943", 0.0)) - float(rules_1943.get("soviet", 0.0))) < 0.01
		and absf(float(values.get("soviet_1944", 0.0)) - float(rules_1944.get("soviet", 0.0))) < 0.01
		and absf(float(values.get("axis", 0.0)) - float(rules_1944.get("axis", 0.0))) < 0.01
		and absf(float(rules_1944.get("soviet", 0.0)) - 3.0) < 0.01,
		"海运：L3 底值与铁十字剧本 data.json 的 sea_cap_values 一致（1943 苏 2 / 1944 苏 3 / 轴 2）")
	expect.call(MergedCampaign._sea_cap_table("tfb-ttw", "september", {}, "1944-01-01").is_empty()
		and MergedCampaign._sea_cap_table("tfb-ttw", "january", {}, "1944-01-26").size() == 2,
		"海运：底值按联动包分档（九月档空表 → 海运按 0 拒，一月档给套装值）")
	# ③ 轴向构造态：轴心移动阶段，M103.8 → M98.6 装运一件 Move Mode 地面件。
	var g: Dictionary = sept.value
	g["seaCap"] = {"soviet": 2.0, "axis": 2.0}
	var cursor_v: Variant = g.get("cursor", {})
	var cursor: Dictionary = cursor_v if cursor_v is Dictionary else {}
	cursor["phasing"] = "axis"
	cursor["phase"] = "movement"
	g["cursor"] = cursor
	var view := MergedMovement.state_view(g, "axis")
	var ports: Array = MergedPorts.ports_of(g, "axis", MergedSealift.zoc_facts(g, view, "axis"))
	var origin := ""
	var destination := ""
	var shutdown := ""
	for raw: Variant in ports:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if bool(row.get("shutdown", false)):
			shutdown = str(row.get("hex", ""))
			continue
		if not bool(row.get("usable", false)):
			continue
		if origin == "":
			origin = str(row.get("hex", ""))
		elif str(row.get("hex", "")) != origin and destination == "":
			destination = str(row.get("hex", ""))
	expect.call(origin != "" and destination != "" and shutdown != "",
		"海运：轴心可用港 / 到达港 / 被苏军 ZOC 关停港就绪（%s）" % shutdown)
	if origin == "" or destination == "" or shutdown == "":
		return
	var unit_id := ""
	for raw_id: Variant in (view.units as Dictionary).keys():
		var u: Dictionary = (view.units as Dictionary)[raw_id]
		if str(u.get("side", "")) != "axis" or str(u.get("hex", "")) != origin:
			continue
		if str(u.get("status", "")) != "on-map" or not bool(u.get("combat", false)):
			continue
		unit_id = str(raw_id)
		break
	expect.call(unit_id != "", "海运：出发港有轴心地面件可作货（%s）" % unit_id)
	if unit_id == "":
		return
	# §19.0f-A：被运单位须 Move Mode（合并初设轴心地面件多为 Combat 面）。
	(g["units"] as Dictionary)[unit_id]["mode"] = "move"
	var before_v: Variant = (g["units"] as Dictionary)[unit_id]
	var before: Dictionary = (before_v as Dictionary).duplicate(true) if before_v is Dictionary else {}
	view = MergedMovement.state_view(g, "axis")
	var opts := MergedSealift.options(g, view, "axis", origin, destination)
	expect.call((opts.get("units", []) as Array).has(unit_id),
		"海运：候选只给同港本方 Move Mode 且未行动的货（%d 件）" % (opts.get("units", []) as Array).size())
	var applied := MergedSealift.apply(g, view, "axis",
		{"unitIds": [unit_id], "origin": origin, "destination": destination})
	var report_v: Variant = (applied.value as Dictionary).get("report", {}) \
		if applied.ok and applied.value is Dictionary else {}
	var report: Dictionary = report_v if report_v is Dictionary else {}
	var cost := float(report.get("cost", 0.0))
	expect.call(applied.ok and cost > 0.0,
		"海运：轴心移动阶段两港装运成功（%s → %s，货载 %.2f SP）" % [origin, destination, cost])
	if not applied.ok:
		return
	expect.call(absf(float(opts.get("originCapacityT", 0.0)) - float(report.get("originCapacityT", 0.0))) < 0.01
		and absf(float(opts.get("destinationCapacityT", 0.0))
			- float(report.get("destinationCapacityT", 0.0))) < 0.01,
		"海运：候选容量与 L1 report 同源（折档/ZOC 后的实际容量，不用印值 ×4 自算）")
	var piece: Dictionary = (g["units"] as Dictionary)[unit_id]
	expect.call(str(piece.get("hex", "")) == destination
		and str(piece.get("navalMovedPhase", "")) != "" and piece.get("sealifted", false) == true,
		"海运：货到到达港并记 navalMovedPhase / sealifted")
	# 三本账：Sea Cap 阶段键、起讫两港容量台账、载货单位本阶段 MP。
	var used_v: Variant = g.get("sealiftUsed", {})
	var used: Dictionary = used_v if used_v is Dictionary else {}
	expect.call(used.size() == 1 and absf(float(used.values()[0]) - cost) < 0.01,
		"海运：Sea Cap 台账按 turn|phase|side 记一次（%.2f）" % float(used.values()[0] if used.size() > 0 else 0.0))
	var ledgers_v: Variant = g.get("portLedgers", {})
	var ledgers: Dictionary = ledgers_v if ledgers_v is Dictionary else {}
	expect.call(ledgers.size() == 2,
		"海运：起讫两港各扣一次装载/卸载容量（%d 键）" % ledgers.size())
	var activity_v: Variant = g.get("groundActivity", {})
	var spent_v: Variant = (activity_v as Dictionary).get("spent", {}) if activity_v is Dictionary else {}
	var spent: Dictionary = spent_v if spent_v is Dictionary else {}
	expect.call(spent.has(unit_id), "海运：载货单位本阶段 MP 已用尽并写回 groundActivity")
	# 视图归一字段不得落原始件：除三个 L1 字段外，原始件逐键不变。
	var after_v: Variant = (g["units"] as Dictionary)[unit_id]
	var after: Dictionary = (after_v as Dictionary).duplicate(true) if after_v is Dictionary else {}
	for key: String in ["hex", "navalMovedPhase", "sealifted"]:
		before.erase(key)
		after.erase(key)
	expect.call(JSON.stringify(before) == JSON.stringify(after),
		"海运：只回灌 hex/navalMovedPhase/sealifted，归一视图字段不落原始件")
	# ④ 已动 / ZOC / 额度 / 阶段 / 行动方五道拒。
	piece["hex"] = origin
	view = MergedMovement.state_view(g, "axis")
	var moved_again := MergedSealift.apply(g, view, "axis",
		{"unitIds": [unit_id], "origin": origin, "destination": destination})
	expect.call(not moved_again.ok,
		"海运：同一单位本阶段已动，再装运被拒（%s）" % str(moved_again.get("errorCode", "")))
	piece.erase("navalMovedPhase")
	piece.erase("sealifted")
	if activity_v is Dictionary:
		var spent_now_v: Variant = (activity_v as Dictionary).get("spent", {})
		if spent_now_v is Dictionary:
			(spent_now_v as Dictionary).erase(unit_id)
	g.erase("sealiftUsed")
	g.erase("portLedgers")
	view = MergedMovement.state_view(g, "axis")
	var zoc_bad := MergedSealift.apply(g, view, "axis",
		{"unitIds": [unit_id], "origin": origin, "destination": shutdown})
	expect.call(not zoc_bad.ok and str(zoc_bad.get("errorCode", "")) == "naval:19.0a",
		"海运：到达港被敌方 ZOC 关停即拒（19.0f-E / 19.0a）")
	g["seaCap"] = {"soviet": 2.0, "axis": 0.3}
	view = MergedMovement.state_view(g, "axis")
	var low_cap := MergedSealift.apply(g, view, "axis",
		{"unitIds": [unit_id], "origin": origin, "destination": destination})
	expect.call(not low_cap.ok and str(low_cap.get("errorCode", "")) == "naval:19.0f-E",
		"海运：超过本阶段剩余海运力即拒（%s）" % str(low_cap.get("errorCode", "")))
	g.erase("seaCap")
	view = MergedMovement.state_view(g, "axis")
	var no_cap := MergedSealift.apply(g, view, "axis",
		{"unitIds": [unit_id], "origin": origin, "destination": destination})
	expect.call(not no_cap.ok, "海运：盘面无 Sea Cap 数据时按 0 拒（不猜数）")
	g["seaCap"] = {"soviet": 2.0, "axis": 2.0}
	cursor["phase"] = "reinforcement"
	g["cursor"] = cursor
	view = MergedMovement.state_view(g, "axis")
	var wrong_phase := MergedSealift.apply(g, view, "axis",
		{"unitIds": [unit_id], "origin": origin, "destination": destination})
	expect.call(not wrong_phase.ok and str(wrong_phase.get("errorCode", "")).begins_with("naval:"),
		"海运：仅 Movement Phase 可做（增援阶段按 L1 拒：%s）" % str(wrong_phase.get("errorCode", "")))
	cursor["phase"] = "movement"
	cursor["phasing"] = "soviet"
	g["cursor"] = cursor
	view = MergedMovement.state_view(g, "axis")
	var wrong_actor := MergedSealift.apply(g, view, "axis",
		{"unitIds": [unit_id], "origin": origin, "destination": destination})
	expect.call(not wrong_actor.ok and str(wrong_actor.get("errorCode", "")) == "link:action-actor",
		"海运：非行动方调用被行动方闸门拒")


static func _merged_fuel_cases(expect: Callable) -> void:
	var opened := Setup.open_merged("tfb-ttw", "september", 4321)
	expect.call(opened.ok, "合并供油：tfb-ttw/september 可开局")
	if not opened.ok:
		return
	var g: Dictionary = opened.value
	var dumps: Dictionary = g.get("dumps", {})
	var sp: Dictionary = MergedSupply.sp_totals(dumps)
	expect.call(dumps.size() > 0 and int(sp.get("axis", 0)) > 0 and int(sp.get("soviet", 0)) > 0,
		"合并供油：盘面 Supply Point 标记落成补给站台账（%d 站，轴心 %d SP / 苏军 %d SP）" % [
			dumps.size(), int(sp.get("axis", 0)), int(sp.get("soviet", 0))])
	var shaped := true
	var counted := 0
	for raw_id: Variant in dumps.keys():
		var row: Variant = dumps[raw_id]
		if not row is Dictionary:
			shaped = false
			continue
		counted += 1
		if str((row as Dictionary).get("side", "")) == "" \
				or str((row as Dictionary).get("hex", "")) == "" \
				or str((row as Dictionary).get("location", "")) != "on-map" \
				or int((row as Dictionary).get("tokens", 0)) <= 0 \
				or not str(raw_id).begins_with("%s:hex:" % str((row as Dictionary).get("side", ""))):
			shaped = false
	expect.call(counted == dumps.size() and shaped,
		"合并供油：每条台账都带 side/hex/on-map/正点数，键形为 side:hex:格号")

	# 12.1c 的字母通用 dump（无 count）不落账：宁可缺账也不猜纸面点数。
	var counted_keys := {}
	for raw_marker: Variant in (g.markers as Array):
		var marker: Dictionary = raw_marker
		if MergedSupply.is_supply_marker(marker) and MergedSupply.sp_of(marker) > 0:
			counted_keys[MergedSupply.dump_id(str(marker.get("side", "")), str(marker.get("hex", "")))] = true
	var guessy := false
	for raw_marker: Variant in (g.markers as Array):
		var marker: Dictionary = raw_marker
		if not MergedSupply.is_supply_marker(marker) or MergedSupply.sp_of(marker) > 0:
			continue
		var key := MergedSupply.dump_id(str(marker.get("side", "")), str(marker.get("hex", "")))
		if dumps.has(key) and not counted_keys.has(key):
			guessy = true
	expect.call(not guessy, "合并供油：无 count 的通用补给站不落账（缺纸面点数时不猜）")

	# 窗口门：增援阶段没有单枚供油（12.5c-C 只在本阶段有效，先要有可动的阶段）。
	var first_fuel := ""
	var view0 := MergedMovement.state_view(g, "soviet")
	for raw_unit: Variant in (view0.units as Dictionary).keys():
		var unit0: Dictionary = (view0.units as Dictionary)[raw_unit]
		if str(unit0.get("side", "")) != "soviet" or not bool(unit0.get("combat", false)):
			continue
		var mob0 := str(unit0.get("mobility", ""))
		if str(unit0.get("hex", "")) != "" and (mob0 == "wheel" or mob0 == "track"):
			first_fuel = str(raw_unit)
			break
	var early := MergedMovement.apply_action(g, "soviet",
		{"type": "fuel-unit", "unitId": first_fuel, "source": "soviet:hex:M117.25"})
	var early_pending := MergedMovement.fuel_pending(g, "soviet", first_fuel)
	expect.call(first_fuel != "" and not early.ok
		and str(early.get("errorCode", "")) == "link:fuel-window"
		and not early_pending.ok and str(early_pending.get("errorCode", "")) == "link:fuel-window",
		"合并供油：增援阶段按 link:fuel-window 拒绝单枚供油（窗口=移动/反应/进击）")

	var advanced := MergedMovement.complete_phase(g, "soviet")
	expect.call(advanced.ok and str(g.cursor.get("phase", "")) == "movement",
		"合并供油：增援阶段收口推进到移动阶段")
	if not advanced.ok or str(g.cursor.get("phase", "")) != "movement":
		return

	var view := MergedMovement.state_view(g, "soviet")
	var fuel_ids: Array = []
	for raw_unit: Variant in (view.units as Dictionary).keys():
		var unit: Dictionary = (view.units as Dictionary)[raw_unit]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("hex", "")) == "":
			continue
		if not bool(unit.get("combat", false)):
			continue
		var mob := str(unit.get("mobility", ""))
		if mob == "wheel" or mob == "track":
			fuel_ids.append(str(raw_unit))
	var counts := MergedFuel.source_counts(g, view, "soviet", fuel_ids)
	var reachable: Array = []
	for raw_id: Variant in fuel_ids:
		if int(counts.get(str(raw_id), 0)) > 0:
			reachable.append(str(raw_id))
	expect.call(fuel_ids.size() > 100 and reachable.size() > 0,
		"合并供油：机械件里有 %d/%d 件本格能就近取到 SP（§12.3a 轮式 5 MP / 相邻）" % [
			reachable.size(), fuel_ids.size()])
	if reachable.is_empty():
		return

	var pick := str(reachable[0])
	var pend := MergedMovement.fuel_pending(g, "soviet", pick)
	var sources: Array = pend.value.get("sources", []) if pend.ok else []
	expect.call(pend.ok and (sources as Array).size() > 0 and int(pend.value.get("tokens", 0)) == 1,
		"合并供油：待付款清单给出可达补给站与单价 1T（%d 站）" % (sources as Array).size())
	if not pend.ok or (sources as Array).is_empty():
		return
	var source_row: Dictionary = (sources as Array)[0]
	var dump_id := str(source_row.get("id", ""))
	var tokens_before := int(source_row.get("tokens", 0))

	var applied := MergedMovement.apply_action(g, "soviet",
		{"type": "fuel-unit", "unitId": pick, "source": dump_id})
	var after_dumps: Dictionary = g.get("dumps", {})
	expect.call(applied.ok and int(applied.value.get("tokens", 0)) == 1
		and int((after_dumps.get(dump_id, {}) as Dictionary).get("tokens", -1)) == tokens_before - 1,
		"合并供油：付 1T 落账（%d→%d）" % [tokens_before,
			int((after_dumps.get(dump_id, {}) as Dictionary).get("tokens", -1))])

	var after_view := MergedMovement.state_view(g, "soviet")
	var fueled: Dictionary = (after_view.units as Dictionary).get(pick, {})
	var stamp := str(fueled.get("fueledPhase", ""))
	expect.call(fueled.get("fueled") == true and stamp == MergedFuel.phase_stamp(after_view),
		"合并供油：油戳写回算子（fueled=true，fueledPhase=%s）" % stamp)
	var again := MergedMovement.apply_action(g, "soviet",
		{"type": "fuel-unit", "unitId": pick, "source": dump_id})
	expect.call(not again.ok and str(again.get("errorCode", "")) == "action:fuel-window",
		"合并供油：同一阶段重复付款按通规 needs_fuel 拒（action:fuel-window，不重复扣点）")
	expect.call(int((g.get("dumps", {}) as Dictionary).get(dump_id, {}).get("tokens", 0)) == tokens_before - 1,
		"合并供油：被拒的第二次付款不改点数")

	var logs_before := (g.historyLog as Array).size()
	var fuelled_logged := false
	for raw_entry: Variant in (g.historyLog as Array):
		if str((raw_entry as Dictionary).get("event", "")) == "fuel" \
				and str(((raw_entry as Dictionary).get("data", {}) as Dictionary).get("unitId", "")) == pick:
			fuelled_logged = true
	expect.call((g.historyLog as Array).size() == logs_before and fuelled_logged,
		"合并供油：付款成功写一条 fuel 日志（被拒那次不写）")

	# 供油后 §12.5 不再拦移动：这一件再走移动时只能按其它判据回绝。
	var target := ""
	for raw_near: Variant in (g.board.neighbors as Dictionary).get(str(fueled.get("hex", "")), []):
		target = str(raw_near)
		break
	var moved := MergedMovement.apply_move(g, "soviet",
		{"type": "move-ground", "unitId": pick, "target": target})
	expect.call(target != "" and str(moved.get("errorCode", "")) != "link:move-fuel",
		"合并供油：供油后移动不再按 link:move-fuel 回绝（code=%s）" % str(moved.get("errorCode", "ok")))

	# 名单标注：断油件按同一判据标出可达补给站数，界面层不再自己推。
	var rows := MergedMovement.movable_units(g, "soviet")
	var fuel_rows := 0
	var with_sources := 0
	var without_sources := 0
	var unmarked := 0
	for raw_row: Variant in rows:
		var row: Dictionary = raw_row
		if str(row.get("reason", "")) != "link:move-fuel":
			continue
		fuel_rows += 1
		if not row.has("fuelSources"):
			unmarked += 1
		elif int(row.get("fuelSources", 0)) > 0:
			with_sources += 1
		else:
			without_sources += 1
	expect.call(fuel_rows > 0 and unmarked == 0 and with_sources > 0 and without_sources > 0,
		"合并供油：断油名单逐行标出可达补给站数（%d 行，可付 %d / 无源 %d）" % [
			fuel_rows, with_sources, without_sources])

	# 来源只认显式键：带通用 `hex`（单位所在格）而漏 `source` 时，不能把它当来源格扣油。
	var by_hex: Dictionary = MergedFuel.apply(g, MergedMovement.state_view(g, "soviet"), "soviet",
		{"unitId": pick, "hex": str((g.units as Dictionary).get(pick, {}).get("hex", ""))})
	expect.call(str(by_hex.get("errorCode", "")) == "link:fuel-source",
		"合并供油：只带通用 hex 不当作来源格（code=%s）" % str(by_hex.get("errorCode", "ok")))

	# 只给本方算子供油：敌方战斗件一律按 link:action-unit 拒。
	var enemy_id := ""
	for raw_unit: Variant in (g.units as Dictionary).keys():
		var enemy_unit: Dictionary = (g.units as Dictionary)[raw_unit]
		if str(enemy_unit.get("side", "")) != "soviet" and bool(enemy_unit.get("combat", false)) \
				and str(enemy_unit.get("hex", "")) != "":
			enemy_id = str(raw_unit)
			break
	var enemy_res: Dictionary = MergedFuel.apply(g, MergedMovement.state_view(g, "soviet"), "soviet",
		{"unitId": enemy_id, "source": dump_id})
	expect.call(enemy_id != "" and str(enemy_res.get("errorCode", "")) == "link:action-unit",
		"合并供油：敌方算子不能由行动方付款（%s）" % str(enemy_res.get("errorCode", "ok")))

	# §12.3d：天气临时降低的成本仍可用——封冻回合的可达来源只增不减。
	var sampled := ""
	for raw_sample_row: Variant in rows:
		var sample: Dictionary = raw_sample_row
		if str(sample.get("reason", "")) == "link:move-fuel" \
				and int(sample.get("fuelSources", 0)) > 0:
			sampled = str(sample.get("unitId", ""))
			break
	var weather_rows: Dictionary = g.get("weatherByGroup", {}) \
		if g.get("weatherByGroup") is Dictionary else {}
	var tfb_weather: Variant = weather_rows.get("tfb", null)
	var dry_n := 0
	var freeze_n := 0
	if sampled != "" and tfb_weather is Dictionary:
		dry_n = int(MergedFuel.source_counts(g, MergedMovement.state_view(g, "soviet"), "soviet",
			[sampled]).get(sampled, 0))
		(tfb_weather as Dictionary)["ground"] = "freeze"
		freeze_n = int(MergedFuel.source_counts(g, MergedMovement.state_view(g, "soviet"), "soviet",
			[sampled]).get(sampled, 0))
		(tfb_weather as Dictionary)["ground"] = "dry"
	expect.call(sampled != "" and freeze_n >= dry_n,
		"合并供油：封冻回合的天气减费不被漏掉（dry %d → freeze %d）" % [dry_n, freeze_n])

	# 存档往返：点数与油戳都进存档，载入后同一件仍算已付油。
	var text := MergedSave.to_text(g)
	var base: Dictionary = Setup.open_merged("tfb-ttw", "september", 1).value
	var restored := MergedSave.from_text(text, base)
	var back: Dictionary = restored.value if restored.ok else {}
	var back_dumps: Dictionary = back.get("dumps", {}) if back.get("dumps") is Dictionary else {}
	var back_back := bool(back.get("over", false))
	expect.call(restored.ok and not back_back
		and int((back_dumps.get(dump_id, {}) as Dictionary).get("tokens", -1)) == tokens_before - 1
		and (back.get("units", {}) as Dictionary).get(pick, {}).get("fueled") == true,
		"合并供油：补给站点数与油戳随存档往返（%s 余 %dT）" % [dump_id,
			int((back_dumps.get(dump_id, {}) as Dictionary).get("tokens", -1))])


## §12.5c-B：司令部批量油（1 SP = 4T）与投送（独立单位、投送距离、本阶段同一 HQ 不许换格再投）。
static func _merged_hq_fuel_cases(expect: Callable) -> void:
	var opened := Setup.open_merged("tfb-ttw", "september", 4321)
	expect.call(opened.ok, "合并司令部油：tfb-ttw/september 可开局")
	if not opened.ok:
		return
	var g: Dictionary = opened.value
	var to_move := MergedMovement.complete_phase(g, "soviet")
	expect.call(to_move.ok and str(g.cursor.get("phase", "")) == "movement",
		"合并司令部油：增援阶段收口推进到移动阶段")
	if not to_move.ok or str(g.cursor.get("phase", "")) != "movement":
		return
	var view := MergedMovement.state_view(g, "soviet")
	# 挑一支印面有投送距离、本格又能拖到本方 SP 的苏军司令部。
	var hq_total := 0
	var buy_hq := ""
	var buy_sources: Array = []
	var hq_range := 0.0
	for raw_unit: Variant in (view.units as Dictionary).keys():
		var unit: Dictionary = (view.units as Dictionary)[raw_unit]
		if str(unit.get("side", "")) != "soviet" or not unit.get("headquarters") is Dictionary:
			continue
		hq_total += 1
		if buy_hq != "":
			continue
		var pend := MergedFuel.hq_buy_pending(g, view, "soviet", str(raw_unit))
		if pend.ok and (pend.value.get("sources", []) as Array).size() > 0:
			buy_hq = str(raw_unit)
			buy_sources = pend.value.get("sources", [])
			hq_range = float(pend.value.get("throwRange", 0.0))
	expect.call(hq_total > 10 and buy_hq != "",
		"合并司令部油：苏军 %d 支司令部按印面归一投送距离，其中一支本格可付油（range=%s，%d 站）"
			% [hq_total, str(hq_range), buy_sources.size()])
	if buy_hq == "":
		return
	var flag: Dictionary = (view.units as Dictionary)[buy_hq].get("headquarters", {})
	expect.call(hq_range > 0.0 and str(flag.get("mobility", "")) != ""
		and float(flag.get("throwRange", 0.0)) == hq_range,
		"合并司令部油：视图 headquarters.throwRange/mobility 与买油清单同源（%s/%s）" % [
			str(flag.get("throwRange", "")), str(flag.get("mobility", ""))])
	var source_id := str((buy_sources[0] as Dictionary).get("id", ""))
	var tokens_before := int((buy_sources[0] as Dictionary).get("tokens", 0))
	var bought := MergedMovement.apply_action(g, "soviet",
		{"type": "fuel-headquarters", "headquartersId": buy_hq, "source": source_id})
	var markers_now: Array = g.get("headquartersFuel", []) if g.get("headquartersFuel") is Array else []
	expect.call(bought.ok and int(bought.value.get("tokens", 0)) == 4
		and int((g.get("dumps", {}) as Dictionary).get(source_id, {}).get("tokens", -1)) == tokens_before - 4
		and markers_now.size() == 1,
		"合并司令部油：买批量油按 1 SP=4T 落账（%d→%d）并记一条司令部标记" % [tokens_before,
			int((g.get("dumps", {}) as Dictionary).get(source_id, {}).get("tokens", -1))])
	var again := MergedMovement.apply_action(g, "soviet",
		{"type": "fuel-headquarters", "headquartersId": buy_hq, "source": source_id})
	expect.call(not again.ok and str(again.get("errorCode", "")) == "link:fuel-headquarters-active",
		"合并司令部油：同一司令部本回合不能重复买（%s）" % str(again.get("errorCode", "ok")))

	# 投送：先在真实盘面找「独立、需要油、在投送距离内」的件（判据全走 L1）。
	view = MergedMovement.state_view(g, "soviet")
	var env := MergedFuel.environment(g, view, "soviet")
	var inside_id := ""
	var outside_id := ""
	var nonindep_id := ""
	var tried := 0
	for raw_unit: Variant in (view.units as Dictionary).keys():
		var unit: Dictionary = (view.units as Dictionary)[raw_unit]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("hex", "")) == "":
			continue
		if not bool(unit.get("combat", false)):
			continue
		var mob := str(unit.get("mobility", ""))
		if mob != "wheel" and mob != "track":
			continue
		if not Fuel.needs_fuel(unit, "soviet", view):
			continue
		if not Fuel.is_independent(unit):
			if nonindep_id == "":
				nonindep_id = str(raw_unit)
			continue
		if tried >= 40:
			continue
		tried += 1
		var pend_unit := MergedFuel.hq_pending_with(env, g, view, "soviet", str(raw_unit))
		if pend_unit.ok and (pend_unit.value.get("headquarters", []) as Array).size() > 0:
			if inside_id == "":
				inside_id = str(raw_unit)
		elif outside_id == "":
			outside_id = str(raw_unit)
	expect.call(inside_id != "" and outside_id != "" and nonindep_id != "",
		"合并司令部油：投送判据按独立单位/距离分流（范围内 %s、范围外 %s、非独立 %s）" % [
			inside_id, outside_id, nonindep_id])
	if inside_id == "":
		return
	var pending_in := MergedFuel.hq_pending(g, view, "soviet", inside_id)
	var cand: Array = pending_in.value.get("headquarters", []) if pending_in.ok else []
	expect.call(pending_in.ok and (cand as Array).size() > 0
		and str((cand[0] as Dictionary).get("headquartersId", "")) == buy_hq,
		"合并司令部油：投送待选列出买了批量油的司令部（%d 个）" % (cand as Array).size())

	var delivered := MergedMovement.apply_action(g, "soviet",
		{"type": "fuel-headquarters-deliver", "unitId": inside_id, "headquartersId": buy_hq})
	var after := MergedMovement.state_view(g, "soviet")
	var fueled: Dictionary = (after.units as Dictionary).get(inside_id, {})
	expect.call(delivered.ok and fueled.get("fueled") == true
		and str(fueled.get("fueledPhase", "")) == "",
		"合并司令部油：投送不再付费，单位标 fueled 且无阶段戳（12.5c-B 持续到清理阶段末）")
	var dumps_after: Dictionary = g.get("dumps", {}) if g.get("dumps") is Dictionary else {}
	expect.call(int((dumps_after.get(source_id, {}) as Dictionary).get("tokens", -1)) == tokens_before - 4,
		"合并司令部油：投送本身不扣第二笔油（余 %dT）" % int(
			(dumps_after.get(source_id, {}) as Dictionary).get("tokens", -1)))
	var repeat := MergedMovement.apply_action(g, "soviet",
		{"type": "fuel-headquarters-deliver", "unitId": inside_id, "headquartersId": buy_hq})
	expect.call(not repeat.ok and str(repeat.get("errorCode", "")) == "link:fuel-not-needed",
		"合并司令部油：已投送单位不再重复投（%s）" % str(repeat.get("errorCode", "ok")))

	# 12.5c(C) 的「同一 HQ 本阶段不能从另一格再投」：把投送格改成别格后必须回绝另一件。
	var markers: Array = g.get("headquartersFuel", [])
	var locked := false
	if not markers.is_empty() and (markers[0] as Dictionary).get("used") is Dictionary:
		var saved: Variant = (markers[0] as Dictionary).duplicate(true)
		var used: Dictionary = (markers[0] as Dictionary).get("used", {}).duplicate(true)
		used["hex"] = "A1.01"
		(markers[0] as Dictionary)["used"] = used
		if outside_id != "":
			var blocked := MergedMovement.apply_action(g, "soviet",
				{"type": "fuel-headquarters-deliver", "unitId": outside_id, "headquartersId": buy_hq})
			locked = not blocked.ok
		g["headquartersFuel"] = [saved]
	expect.call(locked, "合并司令部油：同一 HQ 本阶段换格后不能再投（12.5c(C) 锁格）")

	var non_deliver := MergedMovement.apply_action(g, "soviet",
		{"type": "fuel-headquarters-deliver", "unitId": nonindep_id, "headquartersId": buy_hq})
	expect.call(str(non_deliver.get("errorCode", "")) == "link:fuel-independent",
		"合并司令部油：非独立单位不能接受司令部投送（%s）" % str(non_deliver.get("errorCode", "ok")))
	if outside_id != "":
		var out_deliver := MergedMovement.apply_action(g, "soviet",
			{"type": "fuel-headquarters-deliver", "unitId": outside_id, "headquartersId": buy_hq})
		expect.call(str(out_deliver.get("errorCode", "")) == "link:fuel-headquarters-range",
			"合并司令部油：投送范围外的单位回绝（%s）" % str(out_deliver.get("errorCode", "ok")))

	# 名单标注：断油件同时给出「可拖取站数」与「可投送司令部数」。
	var rows := MergedMovement.movable_units(g, "soviet")
	var with_hq := 0
	var unmarked := 0
	for raw_row: Variant in rows:
		var row: Dictionary = raw_row
		if str(row.get("reason", "")) != "link:move-fuel":
			continue
		if not row.has("hqFuel"):
			unmarked += 1
		elif int(row.get("hqFuel", 0)) > 0:
			with_hq += 1
	expect.call(unmarked == 0 and with_hq > 0,
		"合并司令部油：断油名单逐行标出可投送司令部数（%d 行有得投）" % with_hq)

	# 司令部识别不能只认 `kind`：TFB/克里米亚的合并件只带 `combatCategory=="hq"`，
	# 生成器已把印值搬进 `stats.dropRange/moveDropRange`，视图归一后必须进 §12.5c-B。
	var tfb_on_board := 0
	var tfb_sample := ""
	var front_with_range := 0
	for raw_tfb: Variant in (view.units as Dictionary).keys():
		var tfb_unit: Dictionary = (view.units as Dictionary)[raw_tfb]
		if str(tfb_unit.get("work", "")) != "tfb" or str(tfb_unit.get("side", "")) != "soviet":
			continue
		var tfb_stats: Dictionary = tfb_unit.get("stats", {}) \
			if tfb_unit.get("stats") is Dictionary else {}
		if str(tfb_stats.get("type", "")) == "Front":
			if tfb_unit.get("headquarters") is Dictionary:
				front_with_range += 1
			continue
		if not (tfb_unit.get("headquarters") is Dictionary):
			continue
		tfb_on_board += 1
		if tfb_sample == "":
			tfb_sample = str(raw_tfb)
	expect.call(tfb_on_board > 10 and front_with_range == 0,
		"合并司令部油：TFB 苏军 %d 支军/集团军级 HQ 带投送距离，方面军 HQ 不投（3.3a 指挥半径，%d 支越界）" % [
			tfb_on_board, front_with_range])
	if tfb_sample != "":
		var tfb_pend := MergedFuel.hq_buy_pending(g, view, "soviet", tfb_sample)
		expect.call(str(tfb_pend.get("errorCode", "")) != "link:fuel-headquarters",
			"合并司令部油：TFB 司令部进 §12.5c-B（%s → %s）" % [tfb_sample,
				str(tfb_pend.get("errorCode", "ok"))])
	var crimea_open := Setup.open_merged("ttw-crimea", "september", 4321)
	expect.call(crimea_open.ok, "合并司令部油：ttw-crimea/september 可开局")
	if crimea_open.ok:
		var crimea_g: Dictionary = crimea_open.value
		var crimea_move := MergedMovement.complete_phase(crimea_g, "soviet")
		var crimea_view := MergedMovement.state_view(crimea_g, "soviet")
		var crimea_hq := 0
		var crimea_sample := ""
		for raw_crimea: Variant in (crimea_view.units as Dictionary).keys():
			var crimea_unit: Dictionary = (crimea_view.units as Dictionary)[raw_crimea]
			if str(crimea_unit.get("work", "")) != "crimea" or str(crimea_unit.get("side", "")) != "soviet":
				continue
			if not (crimea_unit.get("headquarters") is Dictionary):
				continue
			crimea_hq += 1
			if crimea_sample == "":
				crimea_sample = str(raw_crimea)
		expect.call(crimea_move.ok and crimea_hq >= 4,
			"合并司令部油：克里米亚来源 %d 支苏军司令部带印值（原先全被漏认）" % crimea_hq)
		if crimea_sample != "":
			var crimea_pend := MergedFuel.hq_buy_pending(crimea_g, crimea_view, "soviet", crimea_sample)
			expect.call(str(crimea_pend.get("errorCode", "")) != "link:fuel-headquarters",
				"合并司令部油：克里米亚司令部进 §12.5c-B（%s → %s）" % [crimea_sample,
					str(crimea_pend.get("errorCode", "ok"))])

	# 清理阶段末收回：批量油与本回合司令部标记都不能跨回合。
	var steps := 0
	while steps < 12 and str(g.cursor.get("phase", "")) != "cleanup":
		var actor := MergedCampaign.phase_actor(g)
		if actor == "":
			break
		var moved_on := MergedMovement.complete_phase(g, actor)
		if not moved_on.ok:
			break
		steps += 1
	var cleaned := Result.failure("link:action-actor", "无行动方")
	var cleanup_actor := MergedCampaign.phase_actor(g)
	if cleanup_actor != "":
		cleaned = MergedMovement.complete_phase(g, cleanup_actor)
	var after_clean := MergedMovement.state_view(g, "soviet")
	var unit_after: Dictionary = (after_clean.units as Dictionary).get(inside_id, {})
	expect.call(cleaned.ok and (g.get("headquartersFuel", []) as Array).is_empty()
		and unit_after.get("fueled") != true,
		"合并司令部油：清理阶段末收回批量油与司令部标记（%s 步，fueled=%s）" % [
			str(steps), str(unit_after.get("fueled", false))])


## §12.5c-A：编队油（1 SP = 4T，持续到本方清理阶段末）。编队键＝印面编队（注记 → `stats.formation`），
## 印面没写编队归属的件回落到 5.0a 的军级归一；两条同源路径＝直抽同一补给站、或由已买油的司令部投送。
## #206 §10.0/§10.0a/§10.1b-A：合并层地面炮击子链（预览 / 开火 / 付款落账 / 台账 / 拒绝码）。
static func _merged_barrage_cases(expect: Callable) -> void:
	expect.call(MergedBarrage.printed_steps(0.5) == 1 and MergedBarrage.printed_steps(1.0) == 1
		and MergedBarrage.printed_steps(2.0) == 2 and MergedBarrage.printed_steps(3.0) == 3,
		"合并炮击：步数口径 printedSteps=max(1,ceil(RE))")
	var opened := Setup.open_merged("tfb-ttw", "september", 4321)
	expect.call(opened.ok, "合并炮击：tfb-ttw/september 可开局")
	if not opened.ok:
		return
	var g: Dictionary = opened.value
	var guard := 0
	while guard < 8 and not (str(g.cursor.get("phase", "")) in ["combat", "exploitation"] \
			and MergedCampaign.phase_actor(g) == "soviet"):
		var actor := MergedCampaign.phase_actor(g)
		var advanced := MergedMovement.complete_phase(g, actor if actor != "" else "soviet")
		if not advanced.ok:
			break
		guard += 1
	expect.call(str(g.cursor.get("phase", "")) == "combat" and MergedCampaign.phase_actor(g) == "soviet",
		"合并炮击：推进到苏军战斗阶段（%s / %s）" % [str(g.cursor.get("phase", "")),
			MergedCampaign.phase_actor(g)])
	if str(g.cursor.get("phase", "")) != "combat":
		return
	var view := MergedMovement.state_view(g, "soviet")
	expect.call(view.get("barraged") is Array and (view.get("barraged") as Array).is_empty()
		and (view.get("hedgehogs") as Dictionary).size() > 0,
		"合并炮击：视图导出炮击台账与环形工事表（已轰 %d 格、工事 %d 格）" % [
			(view.get("barraged", []) as Array).size(), (view.get("hedgehogs", {}) as Dictionary).size()])
	var guns: Array = []
	for raw_id: Variant in (view.units as Dictionary).keys():
		var unit: Dictionary = (view.units as Dictionary)[raw_id]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("hex", "")) == "" \
				or not bool(unit.get("combat", false)):
			continue
		var profile: Dictionary = unit.get("stats", {}) if unit.get("stats") is Dictionary else {}
		if profile.get("barrage") == null or profile.get("range") == null:
			continue
		guns.append({"id": str(raw_id), "hex": str(unit.get("hex", "")),
			"range": int(profile.get("range", 0)), "barrage": float(profile.get("barrage", 0.0))})
	expect.call(guns.size() > 20,
		"合并炮击：本方在盘炮兵 %d 门（印面 barrage/range 可读）" % guns.size())
	if guns.is_empty():
		return
	var target := ""
	var battery := ""
	var battery_hex := ""
	for gun: Dictionary in guns:
		var hex := _barrage_target_for(g, str(gun.hex), int(gun.range), "")
		if hex != "":
			target = hex
			battery = str(gun.id)
			battery_hex = str(gun.hex)
			break
	expect.call(target != "", "合并炮击：至少一门炮的射程内有敌方战斗单位（目标 %s、炮 %s）" % [target, battery])
	if target == "":
		return
	var pending := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-preview", "unitIds": [battery], "target": target})
	expect.call(pending.ok and float(pending.value.get("strength", 0.0)) > 0.0
		and int(pending.value.get("cost", 0)) > 0 and (pending.value.get("sources", []) as Array).size() > 0,
		"合并炮击：预览报出轰炸值/偏移/费用与付款来源（%s）" % str(pending.get("errorCode", "ok")))
	if not pending.ok:
		return
	var plan: Dictionary = pending.value
	var hedgehog := int((view.get("hedgehogs") as Dictionary).get(target, 0))
	expect.call(int((plan.get("shifts", {}) as Dictionary).get("hedgehog", 0)) <= 0
		and (hedgehog == 0 or int((plan.get("shifts", {}) as Dictionary).get("hedgehog", 0)) < 0),
		"合并炮击：偏移表的工事档取自盘面 Hedgehog 标记（目标格 %d 级 → %d 档）" % [hedgehog,
			int((plan.get("shifts", {}) as Dictionary).get("hedgehog", 0))])
	# 射程检查必须先于开火：同一格一旦入 `barraged`，`series:barrage-hex` 会先命中。
	var far := ""
	for gun: Dictionary in guns:
		if str(gun.id) == battery:
			continue
		if _distance(str(gun.hex), target) > int(gun.range):
			far = str(gun.id)
			break
	if far != "":
		var out_of_range := MergedMovement.apply_action(g, "soviet",
			{"type": "barrage-preview", "unitIds": [far], "target": target})
		expect.call(str(out_of_range.get("errorCode", "")) == "series:barrage-range",
			"合并炮击：超出射程的炮兵被回绝（%s）" % str(out_of_range.get("errorCode", "ok")))
	var cost := int(plan.get("cost", 0))
	var source_id := str(((plan.get("sources", []) as Array)[0] as Dictionary).get("id", ""))
	var tokens_before := int((g.dumps as Dictionary).get(source_id, {}).get("tokens", 0))
	var fired := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-fire", "unitIds": [battery], "target": target})
	expect.call(fired.ok, "合并炮击：开火结算成功（%s）" % str(fired.get("errorCode", "ok")))
	if not fired.ok:
		return
	var report: Dictionary = fired.value.get("report", {})
	var tokens_after := int((g.dumps as Dictionary).get(source_id, {}).get("tokens", -1))
	expect.call(str(report.get("code", "")) != "" and bool(report.get("awaitingAllocation", true)) == false,
		"合并炮击：轰炸表结果码 %s、DG %s、本批无待分配窗" % [str(report.get("code", "")),
			str(report.get("dg", false))])
	expect.call(source_id != "" and tokens_after == tokens_before - cost,
		"合并炮击：轰炸费用从补给站落账（%s %d→%d，费用 %d）" % [source_id, tokens_before, tokens_after, cost])
	var ledger: Dictionary = g.get("barrageLedger", {})
	expect.call((ledger.get("barraged", {}) as Dictionary).size() == 1
		and (ledger.get("spent", {}) as Dictionary).has(battery)
		and (ledger.get("history", []) as Array).size() == 1
		and (view.get("barraged", []) as Array).is_empty(),
		"合并炮击：已轰格与已行动炮兵入台账、历史留档")
	expect.call((MergedMovement.state_view(g, "soviet").get("barraged") as Array).has(target),
		"合并炮击：视图按格号报出本阶段已轰格（%s）" % target)
	var again := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-fire", "unitIds": [battery], "target": target})
	expect.call(not again.ok and str(again.get("errorCode", "")) == "series:barrage-hex",
		"合并炮击：同一格本阶段不得重复轰炸（%s）" % str(again.get("errorCode", "ok")))
	var other_hex := _barrage_target_for(g, battery_hex, 99, target)
	var spent := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-fire", "unitIds": [battery], "target": other_hex})
	expect.call(other_hex == "" or str(spent.get("errorCode", "")) == "series:barrage-spent",
		"合并炮击：本阶段已行动的炮兵不得再打（%s → %s）" % [other_hex,
			str(spent.get("errorCode", "ok"))])
	var facility := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-preview", "unitIds": [battery], "target": target, "targetKind": "port"})
	expect.call(not facility.ok and str(facility.get("errorCode", "")) == "series:barrage-hex",
		"合并炮击：港口目标同样受 §10.0e 每格每阶段一次限制（%s）" % str(facility.get("errorCode", "ok")))
	var air_mission := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-preview", "unitIds": [battery], "target": target, "targetKind": "trainbusting"})
	expect.call(not air_mission.ok and str(air_mission.get("errorCode", "")) == "link:barrage-air-mission",
		"合并炮击：运输破坏按 §14.8 空中任务回绝（%s）" % str(air_mission.get("errorCode", "ok")))
	var wrong_side := MergedMovement.apply_action(g, "axis",
		{"type": "barrage-fire", "unitIds": [battery], "target": target})
	expect.call(str(wrong_side.get("errorCode", "")) == "link:action-actor",
		"合并炮击：非本阶段行动方被回绝（%s）" % str(wrong_side.get("errorCode", "ok")))
	var no_gun := MergedMovement.apply_action(g, "soviet", {"type": "barrage-fire", "target": target})
	expect.call(str(no_gun.get("errorCode", "")) == "link:barrage-battery",
		"合并炮击：未选炮兵回绝（%s）" % str(no_gun.get("errorCode", "ok")))
	var no_target := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-fire", "unitIds": [battery]})
	expect.call(str(no_target.get("errorCode", "")) == "link:barrage-target",
		"合并炮击：未选目标格回绝（%s）" % str(no_target.get("errorCode", "ok")))
	var unknown := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-dance", "unitIds": [battery], "target": target})
	expect.call(str(unknown.get("errorCode", "")) == "link:action",
		"合并炮击：其余动作仍按未接线回绝（%s）" % str(unknown.get("errorCode", "ok")))
	# 另两个开局同形：炮与目标都找得到，preview 能报出方案（不参与开火，避免改写各自台账）。
	for raw_case: Variant in [["tfb-ttw", "january"], ["ttw-crimea", "september"]]:
		var pair: Array = raw_case
		var other_opened := Setup.open_merged(str(pair[0]), str(pair[1]), 4321)
		if not other_opened.ok:
			expect.call(false, "合并炮击：%s/%s 可开局" % [str(pair[0]), str(pair[1])])
			continue
		var og: Dictionary = other_opened.value
		var steps := 0
		while steps < 8 and not (str(og.cursor.get("phase", "")) in ["combat", "exploitation"] \
				and MergedCampaign.phase_actor(og) == "soviet"):
			var who := MergedCampaign.phase_actor(og)
			var adv2 := MergedMovement.complete_phase(og, who if who != "" else "soviet")
			if not adv2.ok:
				break
			steps += 1
		var ov := MergedMovement.state_view(og, "soviet")
		var ogun := ""
		var otarget := ""
		for raw_id2: Variant in (ov.units as Dictionary).keys():
			var ou: Dictionary = (ov.units as Dictionary)[raw_id2]
			if str(ou.get("side", "")) != "soviet" or str(ou.get("hex", "")) == "" \
					or not bool(ou.get("combat", false)):
				continue
			var op: Dictionary = ou.get("stats", {}) if ou.get("stats") is Dictionary else {}
			if op.get("barrage") == null or op.get("range") == null:
				continue
			var ohex := _barrage_target_for(og, str(ou.get("hex", "")), int(op.get("range", 0)), "")
			if ohex == "":
				continue
			ogun = str(raw_id2)
			otarget = ohex
			break
		var oplan := MergedMovement.apply_action(og, "soviet",
			{"type": "barrage-preview", "unitIds": [ogun], "target": otarget})
		expect.call(ogun != "" and otarget != "" and oplan.ok
			and float(oplan.value.get("strength", 0.0)) > 0.0,
			"合并炮击：%s/%s 同形预览出方案（%s）" % [str(pair[0]), str(pair[1]),
				str(oplan.get("errorCode", "ok"))])

	# review 回归（#206-R）：`deferLosses` 不再透传，否则 L1 写 `pending=barrage-losses` 但合并层
	# 没有分配窗动作，之后任何 `preview` 都被 `barrage-window` 挡回，对局锁死。
	var gate_opened := Setup.open_merged("tfb-ttw", "september", 1)
	expect.call(gate_opened.ok, "合并炮击：review 回归用 seed 1 可开局")
	if gate_opened.ok:
		var rg: Dictionary = gate_opened.value
		var gsteps := 0
		while gsteps < 8 and not (str(rg.cursor.get("phase", "")) in ["combat", "exploitation"] \
				and MergedCampaign.phase_actor(rg) == "soviet"):
			var gwho := MergedCampaign.phase_actor(rg)
			var gadv := MergedMovement.complete_phase(rg, gwho if gwho != "" else "soviet")
			if not gadv.ok:
				break
			gsteps += 1
		var rview := MergedMovement.state_view(rg, "soviet")
		var rgun := ""
		var rtarget := ""
		for raw_id3: Variant in (rview.units as Dictionary).keys():
			var ru: Dictionary = (rview.units as Dictionary)[raw_id3]
			if str(ru.get("side", "")) != "soviet" or str(ru.get("hex", "")) == "" \
					or not bool(ru.get("combat", false)):
				continue
			var rp: Dictionary = ru.get("stats", {}) if ru.get("stats") is Dictionary else {}
			if rp.get("barrage") == null or rp.get("range") == null:
				continue
			var rhex := _barrage_target_for(rg, str(ru.get("hex", "")), int(rp.get("range", 0)), "")
			if rhex == "":
				continue
			rgun = str(raw_id3)
			rtarget = rhex
			break
		var shells_bad: Dictionary = MergedMovement.apply_action(rg, "soviet",
			{"type": "barrage-preview", "unitIds": [rgun], "target": rtarget, "shells": 2})
		expect.call(shells_bad.get("errorCode", "") == "link:barrage-supply",
			"合并炮击：带补给缓存按未接线回绝（%s）" % str(shells_bad.get("errorCode", "ok")))
		var keep_pending: Variant = rg.get("pending", null)
		rg["pending"] = {"kind": "barrage-losses", "source": "link:barrage"}
		var pending_bad: Dictionary = MergedMovement.apply_action(rg, "soviet",
			{"type": "barrage-preview", "unitIds": [rgun], "target": rtarget})
		expect.call(pending_bad.get("errorCode", "") == "link:barrage-pending",
			"合并炮击：有未完成结算时先拦住（%s）" % str(pending_bad.get("errorCode", "ok")))
		rg["pending"] = keep_pending if keep_pending is Dictionary else {}
		# §10.0a 选损窗：真实开火带 `deferLosses` 时只允许两种结局——步损挂进 `pending`（等目标方
		# 提交），或本轮骰子没出步损（不留悬空 pending）。挂起期间既不许再开炮，也不许推进阶段。
		var defer_fired: Dictionary = MergedMovement.apply_action(rg, "soviet",
			{"type": "barrage-fire", "unitIds": [rgun], "target": rtarget, "deferLosses": true})
		var drep: Dictionary = defer_fired.value.get("report", {}) \
			if defer_fired.ok and defer_fired.value.get("report") is Dictionary else {}
		var pending_after: Variant = rg.get("pending", {})
		var deferred: bool = defer_fired.ok and bool(drep.get("awaitingAllocation", false))
		expect.call(defer_fired.ok and not (defer_fired.value as Dictionary).has("state"),
			"合并炮击：开火返回不带整份 game（state 键）")
		expect.call(defer_fired.ok and (not deferred or (pending_after is Dictionary \
			and str((pending_after as Dictionary).get("kind", "")) == "barrage-losses" \
			and int((pending_after as Dictionary).get("required", 0)) >= 1 \
			and bool(drep.get("canResolve", false)))),
			"合并炮击：deferLosses 有步损时挂进 pending 并给出解题动作（%s / %s）" % [
				str(defer_fired.get("errorCode", "ok")), str(pending_after)])
		expect.call(defer_fired.ok and (deferred or (pending_after is Dictionary \
			and (pending_after as Dictionary).is_empty())),
			"合并炮击：deferLosses 无步损时不留悬空 pending（%s）" % str(pending_after))
		if deferred:
			var pending_bad2: Dictionary = MergedMovement.apply_action(rg, "soviet",
				{"type": "barrage-preview", "unitIds": [rgun], "target": rtarget})
			expect.call(pending_bad2.get("errorCode", "") == "link:barrage-pending",
				"合并炮击：挂起期间不得再开炮（%s）" % str(pending_bad2.get("errorCode", "ok")))
			var advance_bad: Dictionary = MergedMovement.complete_phase(rg, "soviet")
			expect.call(advance_bad.get("errorCode", "") == "link:pending",
				"合并炮击：挂起期间不得推进阶段（%s）" % str(advance_bad.get("errorCode", "ok")))
			rg["pending"] = {}
		# 选损窗本体（不依赖骰子）：注入一条与 L1 同形的挂起结算，走预览/错方/超额/合法分配。
		var live := MergedMovement.state_view(rg, "axis")
		var ltarget := ""
		var lsteps_of := {}   # hex → 该格战斗单位按印刷 RE 现算的剩余步合计
		for raw_u: Variant in (live.units as Dictionary).keys():
			var uu: Dictionary = (live.units as Dictionary)[raw_u]
			if str(uu.get("side", "")) != "axis" or not bool(uu.get("combat", false)) \
					or str(uu.get("hex", "")) == "":
				continue
			var pr := float(uu.get("printedRe", 0.0))
			var rem := maxi(0, MergedBarrage.printed_steps(pr) - int(uu.get("stepsLost", 0)))
			var hx := str(uu.get("hex", ""))
			lsteps_of[hx] = int(lsteps_of.get(hx, 0)) + rem
			if ltarget == "" and rem >= 1:
				ltarget = hx
		expect.call(ltarget != "", "合并炮击：选损窗测试找得到仍有步数的轴心战斗单位")
		if ltarget != "":
			var before_steps := int(lsteps_of.get(ltarget, 0))
			rg["pending"] = {"kind": "barrage-losses", "side": "axis", "target": ltarget,
				"enemy": "axis", "required": 1, "code": "M1", "dg": false, "hexKey": ""}
			var loss_side: Dictionary = MergedMovement.apply_action(rg, "soviet",
				{"type": "barrage-losses"})
			var loss_owner: Dictionary = MergedMovement.apply_action(rg, "axis",
				{"type": "barrage-losses"})
			var cands: Array = loss_owner.value.get("candidates", []) \
				if loss_owner.ok and loss_owner.value.get("candidates") is Array else []
			expect.call(loss_side.ok and not bool(loss_side.value.get("canAct", true)),
				"合并炮击：非目标方打开选损窗只读不可作答")
			expect.call(loss_owner.ok and bool(loss_owner.value.get("canAct", false)) \
				and cands.size() >= 1 and int(loss_owner.value.get("required", 0)) == 1,
				"合并炮击：目标方选损窗列出候选与所需步数（%d 个候选 / required=%d）" % [
					cands.size(), int(loss_owner.value.get("required", 0)) if loss_owner.ok else -1])
			var first_id := str((cands[0] as Dictionary).get("id", "")) if cands.size() >= 1 else ""
			var wrong_resolve: Dictionary = MergedMovement.apply_action(rg, "soviet",
				{"type": "barrage-resolve", "allocations": [{"unitId": first_id, "steps": 1}]})
			expect.call(wrong_resolve.get("errorCode", "") == "link:barrage-losses-side",
				"合并炮击：非目标方不得提交损失分配（%s）" % str(wrong_resolve.get("errorCode", "ok")))
			var over_resolve: Dictionary = MergedMovement.apply_action(rg, "axis",
				{"type": "barrage-resolve", "allocations": [{"unitId": first_id, "steps": 2}]})
			expect.call(over_resolve.get("errorCode", "") != "" and rg.get("pending") is Dictionary \
				and not (rg.get("pending") as Dictionary).is_empty(),
				"合并炮击：分配合计不符时回绝且不清 pending（%s）" % str(over_resolve.get("errorCode", "ok")))
			var resolved: Dictionary = MergedMovement.apply_action(rg, "axis",
				{"type": "barrage-resolve", "allocations": [{"unitId": first_id, "steps": 1}]})
			var after_view := MergedMovement.state_view(rg, "axis")
			var after_steps := 0
			for raw_u3: Variant in (after_view.units as Dictionary).keys():
				var u3: Dictionary = (after_view.units as Dictionary)[raw_u3]
				if str(u3.get("hex", "")) == ltarget and str(u3.get("side", "")) == "axis" \
						and bool(u3.get("combat", false)):
					after_steps += int(u3.get("steps", 0))
			expect.call(resolved.ok and (rg.get("pending") as Dictionary).is_empty(),
				"合并炮击：目标方提交合法分配后结算落地、pending 清空（%s / %s）" % [
					str(resolved.get("errorCode", "ok")), str(rg.get("pending"))])
			expect.call(after_steps == before_steps - 1,
				"合并炮击：选损后目标格步数按分配扣减（%d → %d，应减 1）" % [before_steps, after_steps])
			var advance_ok: Dictionary = MergedMovement.complete_phase(rg, "soviet")
			expect.call(str(advance_ok.get("errorCode", "")) != "link:pending",
				"合并炮击：选损落地后阶段不再被 pending 挡住（%s）" % str(advance_ok.get("errorCode", "ok")))
		# 回归（review）：`state_view` 不导出 `steps`（只在被 patch 触及过的单位上有），所以候选
		# 步数必须按印刷 RE 现算；否则未开火过的盘面会给出 required=0、玩家无从作答而死锁。
		var fresh := Setup.open_merged("tfb-ttw", "september", 7)
		if fresh.ok:
			var fg: Dictionary = fresh.value
			var fview := MergedMovement.state_view(fg, "axis")
			var fhex := ""
			var fid := ""
			for raw_f: Variant in (fview.units as Dictionary).keys():
				var fu: Dictionary = (fview.units as Dictionary)[raw_f]
				if str(fu.get("side", "")) == "axis" and bool(fu.get("combat", false)) \
						and str(fu.get("hex", "")) != "":
					fhex = str(fu.get("hex", ""))
					fid = str(raw_f)
					break
			expect.call(fhex != "" and fid != "", "合并炮击：未开火盘面找得到轴心战斗单位（%s）" % fhex)
			if fhex != "" and fid != "":
				var has_steps_key := bool(((fview.units as Dictionary)[fid] as Dictionary).has("steps"))
				fg["pending"] = {"kind": "barrage-losses", "side": "axis", "target": fhex,
					"enemy": "axis", "required": 1, "code": "M1", "dg": false, "hexKey": ""}
				var fwin: Dictionary = MergedMovement.apply_action(fg, "axis", {"type": "barrage-losses"})
				var fcands: Array = fwin.value.get("candidates", []) \
					if fwin.ok and fwin.value.get("candidates") is Array else []
				var fmax := 0
				for raw_fc: Variant in fcands:
					fmax = maxi(fmax, int((raw_fc as Dictionary).get("steps", 0)))
				expect.call(not has_steps_key and fwin.ok \
					and int(fwin.value.get("required", 0)) == 1 and fmax >= 1,
					"合并炮击：视图无 steps 时按印刷 RE 现算候选（视图有 steps 键=%s / required=%d / 最大步 %d）" % [
						str(has_steps_key), int(fwin.value.get("required", 0)) if fwin.ok else -1, fmax])
				var fres: Dictionary = MergedMovement.apply_action(fg, "axis",
					{"type": "barrage-resolve", "allocations": [{"unitId": fid, "steps": 1}]})
				expect.call(fres.ok and (fg.get("pending") as Dictionary).is_empty(),
					"合并炮击：未开火盘面也能提交分配（%s）" % str(fres.get("errorCode", "ok")))
				var over_fresh: Dictionary = fg.duplicate(true)
				over_fresh["over"] = true
				var over_bad: Dictionary = MergedMovement.apply_action(over_fresh, "axis",
					{"type": "barrage-resolve", "allocations": [{"unitId": fid, "steps": 1}]})
				expect.call(over_bad.get("errorCode", "") == "link:campaign-over",
					"合并炮击：终局后不得再提交损失分配（%s）" % str(over_bad.get("errorCode", "ok")))
		var shape_ok := true
		for raw_dead: Variant in (rg.get("deadPile", []) as Array):
			if raw_dead is Dictionary and not (raw_dead as Dictionary).has("source"):
				shape_ok = false
		expect.call(shape_ok, "合并炮击：死堆条目带 source，与合并层其它入堆同形")
		var rtext := MergedSave.to_text(rg)
		var rbase_open := Setup.open_merged("tfb-ttw", "september", 1)
		if rbase_open.ok:
			var rrestored := MergedSave.from_text(rtext, rbase_open.value)
			var rledger: Dictionary = rrestored.value.get("barrageLedger", {}) \
				if rrestored.ok and rrestored.value.get("barrageLedger") is Dictionary else {}
			var rhist: Variant = rledger.get("history", [])
			var rbarred: Variant = rledger.get("barraged", {})
			expect.call(rrestored.ok and rhist is Array and (rhist as Array).size() >= 1 \
				and rbarred is Dictionary and not (rbarred as Dictionary).is_empty() \
				and rrestored.value.get("hedgehogs") is Dictionary,
				"合并炮击：存档往返保留炮击台账与工事表（%s）" % str(rrestored.get("errorCode", "ok")))


## 该炮兵射程内、非 `skip` 格的第一处敌方战斗单位格（找不到回空串）。
static func _barrage_target_for(g: Dictionary, gun_hex: String, reach: int, skip: String) -> String:
	if gun_hex == "":
		return ""
	var best := ""
	var best_distance := 999
	for raw_id: Variant in (g.units as Dictionary).keys():
		var enemy: Dictionary = (g.units as Dictionary)[raw_id]
		if str(enemy.get("side", "")) != "axis" or not bool(enemy.get("combat", false)):
			continue
		var hex := str(enemy.get("hex", ""))
		if hex == "" or hex == gun_hex or hex == skip:
			continue
		var distance := _distance(hex, gun_hex)
		if distance <= reach and distance < best_distance:
			best = hex
			best_distance = distance
	return best


static func _distance(a: String, b: String) -> int:
	return HexGrid.distance(a, b)


## #208：§10.0c 设施轰炸。炮兵打**敌方空军基地**（10.0c 表降级，最低 Level-1）；
## 运输破坏属 §14.8 空中任务（炮兵不得执行）按拒绝码挡住；港口目标自 #211 起接入（见 `_merged_port_cases`）。
static func _merged_facility_cases(expect: Callable) -> void:
	var opened := Setup.open_merged("tfb-ttw", "september", 4321)
	expect.call(opened.ok, "设施轰炸：tfb-ttw/september 可开局")
	if not opened.ok:
		return
	var g: Dictionary = opened.value
	var guard := 0
	while guard < 10 and not (str(g.cursor.get("phase", "")) in ["combat", "exploitation"] \
			and MergedCampaign.phase_actor(g) == "soviet"):
		var actor := MergedCampaign.phase_actor(g)
		var advanced := MergedMovement.complete_phase(g, actor if actor != "" else "soviet")
		if not advanced.ok:
			break
		guard += 1
	expect.call(str(g.cursor.get("phase", "")) == "combat" and MergedCampaign.phase_actor(g) == "soviet",
		"设施轰炸：推进到苏军战斗阶段（%s）" % str(g.cursor.get("phase", "")))
	if str(g.cursor.get("phase", "")) != "combat":
		return
	var bases: Dictionary = g.get("airBases", {})
	expect.call(bases.size() > 50, "设施轰炸：盘面空军基地索引已装配（%d 格）" % bases.size())
	var view := MergedMovement.state_view(g, "soviet")
	var gun_id := ""
	var gun_hex := ""
	var gun_range := 0
	for raw_id: Variant in (view.units as Dictionary).keys():
		var unit: Dictionary = (view.units as Dictionary)[raw_id]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("hex", "")) == "" \
				or not bool(unit.get("combat", false)):
			continue
		var profile: Dictionary = unit.get("stats", {}) if unit.get("stats") is Dictionary else {}
		if profile.get("barrage") == null or profile.get("range") == null:
			continue
		if int(profile.get("range", 0)) <= 0:
			continue
		gun_id = str(raw_id)
		gun_hex = str(unit.get("hex", ""))
		gun_range = int(profile.get("range", 0))
		break
	expect.call(gun_id != "", "设施轰炸：找得到有射程的苏军炮兵（%s @ %s r%d）" % [gun_id, gun_hex, gun_range])
	if gun_id == "":
		return
	# 战役开局炮兵离敌机场都远（实测 0 个轴心基地在射程内），用例把一格敌方基地注入到射程内，
	# 只改 `airBases` 台账，不动盘面地形与单位。
	var probe_hex := ""
	var hexes: Dictionary = (g.get("board", {}) as Dictionary).get("hexes", {})
	for raw_hex: Variant in hexes.keys():
		var hex := str(raw_hex)
		if not bool((hexes[raw_hex] as Dictionary).get("on_map", false)) or bases.has(hex):
			continue
		var d := _distance(gun_hex, hex)
		if d < 1 or d > gun_range:
			continue
		probe_hex = hex
		break
	expect.call(probe_hex != "", "设施轰炸：射程内找得到空闲格充当机场（%s，距 %s %d 格）" % [
		probe_hex, gun_hex, _distance(gun_hex, probe_hex) if probe_hex != "" else -1])
	if probe_hex == "":
		return
	bases[probe_hex] = {"side": "axis", "level": 3, "markerId": "probe:airbase", "ref": "Airbase Strength 3"}
	g["airBases"] = bases
	var plan := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-preview", "unitIds": [gun_id], "target": probe_hex, "targetKind": "airbase"})
	expect.call(plan.ok and bool(plan.value.get("facility", false))
		and float(plan.value.get("strength", 0.0)) > 0.0 and int(plan.value.get("cost", 0)) > 0,
		"设施轰炸：预览报出设施目标方案（%s / 强度 %.1f / 费用 %d）" % [
			str(plan.get("errorCode", "ok")), float(plan.value.get("strength", 0.0)) if plan.ok else 0.0,
			int(plan.value.get("cost", 0)) if plan.ok else -1])
	expect.call(plan.ok and (plan.value.get("shifts", {}) as Dictionary).is_empty() \
		and int(plan.value.get("column", -1)) == int(plan.value.get("initialColumn", -2)),
		"设施轰炸：设施表不走观察员/工事偏移（偏移表为空、列不横移）")
	if not plan.ok:
		return
	var markers_before := (g.get("markers", []) as Array).size()
	var fired := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-fire", "unitIds": [gun_id], "target": probe_hex, "targetKind": "airbase"})
	var report: Dictionary = fired.value.get("report", {}) \
		if fired.ok and fired.value.get("report") is Dictionary else {}
	expect.call(fired.ok and str(report.get("code", "")) != "" \
		and not report.has("awaitingAllocation"),
		"设施轰炸：开火结算出设施表结果码（%s → %s）" % [
			str(fired.get("errorCode", "ok")), str(report.get("code", ""))])
	if not fired.ok:
		return
	var after: Dictionary = (g.get("airBases", {}) as Dictionary).get(probe_hex, {})
	var level_after := int(report.get("baseLevelAfter", -1)) if report.get("baseLevelAfter") != null else 3
	expect.call(int(after.get("level", 0)) == level_after and level_after >= 1,
		"设施轰炸：基地等级按结果降级并落回台账（3 → %d，结果码 %s）" % [
			int(after.get("level", 0)), str(report.get("code", ""))])
	expect.call(str(after.get("markerId", "")) == "probe:airbase",
		"设施轰炸：降级回灌保留原标记引用（markerId=%s）" % str(after.get("markerId", "")))
	expect.call((g.get("markers", []) as Array).size() == markers_before,
		"设施轰炸：机场目标不产生运输破坏标记（标记 %d → %d）" % [
			markers_before, (g.get("markers", []) as Array).size()])
	var again := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-fire", "unitIds": [gun_id], "target": probe_hex, "targetKind": "airbase"})
	expect.call(not again.ok and str(again.get("errorCode", "")) == "series:barrage-hex",
		"设施轰炸：同一格本阶段不得重复轰炸（%s）" % str(again.get("errorCode", "ok")))
	# 己方基地不是设施目标（L1 `_enemy_airbase` 只认敌方）：另开一局，避免已开火炮兵的
	# `series:barrage-spent` 抢先命中，把目标校验的真实原因盖掉。
	var fresh := Setup.open_merged("tfb-ttw", "september", 4321)
	if fresh.ok:
		var fg: Dictionary = fresh.value
		var fsteps := 0
		while fsteps < 10 and not (str(fg.cursor.get("phase", "")) in ["combat", "exploitation"] \
				and MergedCampaign.phase_actor(fg) == "soviet"):
			var fwho := MergedCampaign.phase_actor(fg)
			var fadv := MergedMovement.complete_phase(fg, fwho if fwho != "" else "soviet")
			if not fadv.ok:
				break
			fsteps += 1
		var fview := MergedMovement.state_view(fg, "soviet")
		var fgun := ""
		var fgun_hex := ""
		var frange := 0
		for raw_fid: Variant in (fview.units as Dictionary).keys():
			var fu: Dictionary = (fview.units as Dictionary)[raw_fid]
			if str(fu.get("side", "")) != "soviet" or str(fu.get("hex", "")) == "" \
					or not bool(fu.get("combat", false)):
				continue
			var fp: Dictionary = fu.get("stats", {}) if fu.get("stats") is Dictionary else {}
			if fp.get("barrage") == null or int(fp.get("range", 0)) <= 0:
				continue
			fgun = str(raw_fid)
			fgun_hex = str(fu.get("hex", ""))
			frange = int(fp.get("range", 0))
			break
		var fprobe := ""
		var fhexes: Dictionary = (fg.get("board", {}) as Dictionary).get("hexes", {})
		for raw_hex3: Variant in fhexes.keys():
			var hex3 := str(raw_hex3)
			if not bool((fhexes[raw_hex3] as Dictionary).get("on_map", false)) \
					or (fg.get("airBases", {}) as Dictionary).has(hex3):
				continue
			var d3 := _distance(fgun_hex, hex3)
			if d3 < 1 or d3 > frange:
				continue
			fprobe = hex3
			break
		if fgun != "" and fprobe != "":
			(fg.get("airBases", {}) as Dictionary)[fprobe] = {"side": "soviet", "level": 2,
				"markerId": "probe:friendly", "ref": "Airbase Strength 2"}
			var friendly := MergedMovement.apply_action(fg, "soviet",
				{"type": "barrage-preview", "unitIds": [fgun], "target": fprobe, "targetKind": "airbase"})
			expect.call(str(friendly.get("errorCode", "")) == "series:barrage-target",
				"设施轰炸：己方空军基地不是目标（%s）" % str(friendly.get("errorCode", "ok")))
	var port := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-preview", "unitIds": [gun_id], "target": probe_hex, "targetKind": "port"})
	expect.call(str(port.get("errorCode", "")) == "series:barrage-hex",
		"设施轰炸：港口目标同样受 §10.0e 每格每阶段一次限制（%s）" % str(port.get("errorCode", "ok")))
	var trainbusting := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-preview", "unitIds": [gun_id], "target": probe_hex,
			"targetKind": "trainbusting"})
	expect.call(str(trainbusting.get("errorCode", "")) == "link:barrage-air-mission",
		"设施轰炸：运输破坏按 §14.8 空中任务回绝（%s）" % str(trainbusting.get("errorCode", "ok")))
	var text := MergedSave.to_text(g)
	var base_open := Setup.open_merged("tfb-ttw", "september", 4321)
	if base_open.ok:
		var restored := MergedSave.from_text(text, base_open.value)
		var saved: Dictionary = restored.value.get("airBases", {}) \
			if restored.ok and restored.value.get("airBases") is Dictionary else {}
		expect.call(restored.ok and saved.has(probe_hex) \
			and int((saved[probe_hex] as Dictionary).get("level", -1)) == int(after.get("level", -2)) \
			and str((saved[probe_hex] as Dictionary).get("markerId", "")) == "probe:airbase",
			"设施轰炸：存档往返保留降级后的基地与标记引用（%s）" % str(restored.get("errorCode", "ok")))


## 机场轰炸用例的公共前置：找一个有射程的苏军炮兵，以及它射程内一个尚无基地的空闲格。
static func _merged_airbase_spot(g: Dictionary, view: Dictionary) -> Dictionary:
	var gun_id := ""
	var gun_hex := ""
	var gun_range := 0
	for raw_id: Variant in (view.units as Dictionary).keys():
		var unit: Dictionary = (view.units as Dictionary)[raw_id]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("hex", "")) == "" \
				or not bool(unit.get("combat", false)):
			continue
		var profile: Dictionary = unit.get("stats", {}) if unit.get("stats") is Dictionary else {}
		if profile.get("barrage") == null or int(profile.get("range", 0)) <= 0:
			continue
		gun_id = str(raw_id)
		gun_hex = str(unit.get("hex", ""))
		gun_range = int(profile.get("range", 0))
		break
	if gun_id == "":
		return {}
	var bases: Dictionary = g.get("airBases", {}) if g.get("airBases") is Dictionary else {}
	var hexes: Dictionary = (g.get("board", {}) as Dictionary).get("hexes", {})
	for raw_hex: Variant in hexes.keys():
		var hex := str(raw_hex)
		if not bool((hexes[raw_hex] as Dictionary).get("on_map", false)) or bases.has(hex):
			continue
		var d := _distance(gun_hex, hex)
		if d < 1 or d > gun_range:
			continue
		return {"gun": gun_id, "gun_hex": gun_hex, "range": gun_range, "probe": hex}
	return {}


static func _probe_plane(id: String, hex: String, reduced: bool) -> Dictionary:
	return {"id": id, "unitId": "%s-def" % id.replace(":", "-"), "ref": "Ju 87d",
		"side": "axis", "hex": hex, "status": "on-map", "group": "air", "reduced": reduced}


## §10.0c `(#)` 的确定性骰序：L1 `_apply_facility_to_work` 先掷 1 骰定设施表行，再对基地内每架
## 飞机各掷 1 骰（≥ # 才受损）。用 mulberry32 搜种子，用例不依赖随机，也不改 L1 掷骰顺序。
static func _facility_aircraft_seed(column: int, planes: int) -> Dictionary:
	var matrix: Array = StandardContext.shared_barrage_table("facility").get("matrix", [])
	var want := 1 + planes
	for seed in range(1, 20001):
		var rolled := Rng.roll_dice(Rng.create_rng_state(float(seed)), want)
		if not rolled.ok:
			continue
		var faces: Array = (rolled.value.value as Dictionary).get("faces", [])
		if faces.size() != want:
			continue
		var row := int(faces[0]) - 1
		if row < 0 or row >= matrix.size() or column < 0 \
				or column >= (matrix[row] as Array).size():
			continue
		var code := str((matrix[row] as Array)[column])
		var parsed := BarrageResolution.facility_code(code)
		if not parsed.ok:
			continue
		var threshold := int((parsed.value as Dictionary).get("aircraftLossAt", 0))
		if threshold <= 0:
			continue
		var all_hit := true
		for index in range(1, faces.size()):
			if int(faces[index]) < threshold:
				all_hit = false
				break
		if all_hit:
			return {"seed": seed, "code": code, "threshold": threshold, "faces": faces}
	return {}


## §10.0c `(#)` 逐机损失（#209）：`state_for` 把在盘飞机并入 `state.units` 后，L1 的逐机掷骰
## 结果按 `unitUpserts`/`unitRemoves` 回灌 `game.aircraft`（翻面 → `reduced`，第二次损失入死堆）。
static func _merged_aircraft_barrage_cases(expect: Callable) -> void:
	var opened := Setup.open_merged("tfb-ttw", "september", 4321)
	expect.call(opened.ok, "机场逐机损失：tfb-ttw/september 可开局")
	if not opened.ok:
		return
	var g: Dictionary = opened.value
	var guard := 0
	while guard < 10 and not (str(g.cursor.get("phase", "")) in ["combat", "exploitation"] \
			and MergedCampaign.phase_actor(g) == "soviet"):
		var actor := MergedCampaign.phase_actor(g)
		var advanced := MergedMovement.complete_phase(g, actor if actor != "" else "soviet")
		if not advanced.ok:
			break
		guard += 1
	if str(g.cursor.get("phase", "")) != "combat":
		expect.call(false, "机场逐机损失：推进到苏军战斗阶段（%s）" % str(g.cursor.get("phase", "")))
		return
	var view := MergedMovement.state_view(g, "soviet")
	var spot := _merged_airbase_spot(g, view)
	expect.call(not spot.is_empty(), "机场逐机损失：找得到射程内空闲格充当机场（%s）" % str(spot.get("probe", "")))
	if spot.is_empty():
		return
	var probe_hex := str(spot.get("probe", ""))
	var gun_id := str(spot.get("gun", ""))
	(g.get("airBases", {}) as Dictionary)[probe_hex] = {"side": "axis", "level": 3,
		"markerId": "probe:airbase", "ref": "Airbase Strength 3"}
	var aircraft: Dictionary = g.get("aircraft", {}) if g.get("aircraft") is Dictionary else {}
	aircraft["probe:a:1"] = _probe_plane("probe:a:1", probe_hex, false)
	aircraft["probe:a:2"] = _probe_plane("probe:a:2", probe_hex, false)
	aircraft["probe:a:3"] = {"id": "probe:a:3", "unitId": "probe-ac3-def", "ref": "Ju 87d",
		"side": "axis", "hex": "", "status": "pool", "group": "air", "reduced": false}
	g["aircraft"] = aircraft
	var state := MergedBarrage.state_for(g, view, "soviet")
	var state_units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	expect.call(state_units.has("probe:a:1") and state_units.has("probe:a:2"),
		"机场逐机损失：在盘飞机并入炮击 state（%d 件）" % state_units.size())
	var plane: Dictionary = {}
	if state_units.get("probe:a:1") is Dictionary:
		plane = state_units.get("probe:a:1")
	expect.call(str(plane.get("kind", "")) == "aircraft" and plane.get("combat") == false \
		and int(plane.get("steps", 0)) == 2 and int(plane.get("printedSteps", 0)) == 2,
		"机场逐机损失：飞机按 §14.1b 两步并入且不进地面战斗（kind=%s steps=%d combat=%s）" % [
			str(plane.get("kind", "")), int(plane.get("steps", -1)), str(plane.get("combat", true))])
	expect.call(not state_units.has("probe:a:3"),
		"机场逐机损失：池内飞机（无格号）不并入炮击 state")
	var plan := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-preview", "unitIds": [gun_id], "target": probe_hex, "targetKind": "airbase"})
	expect.call(plan.ok, "机场逐机损失：设施预览可用（%s）" % str(plan.get("errorCode", "ok")))
	if not plan.ok:
		return
	var column := int(plan.value.get("column", -1))
	var dice_plan := _facility_aircraft_seed(column, 2)
	expect.call(not dice_plan.is_empty(),
		"机场逐机损失：设施表第 %d 列可搜到两机全中的确定性种子（%s / 阈值 %d）" % [
			column, str(dice_plan.get("code", "")), int(dice_plan.get("threshold", 0))])
	if dice_plan.is_empty():
		return
	g["rng"] = Rng.create_rng_state(float(dice_plan.get("seed", 1)))
	var dead_before := (g.get("deadPile", []) as Array).size()
	var fired := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-fire", "unitIds": [gun_id], "target": probe_hex, "targetKind": "airbase"})
	var report: Dictionary = fired.value.get("report", {}) \
		if fired.ok and fired.value.get("report") is Dictionary else {}
	var lost: Array = report.get("aircraftLost", []) if report.get("aircraftLost") is Array else []
	expect.call(fired.ok and lost.has("probe:a:1") and lost.has("probe:a:2"),
		"机场逐机损失：逐机掷骰命中并列出受损机（%s / %s）" % [
			str(fired.get("errorCode", "ok")), JSON.stringify(lost)])
	var faces: Array = dice_plan.get("faces", []) if dice_plan.get("faces") is Array else []
	var dice: Dictionary = report.get("aircraftDice", {}) \
		if report.get("aircraftDice") is Dictionary else {}
	expect.call(dice.size() == 2 and faces.size() == 3 \
		and int(dice.get("probe:a:1", -1)) == int(faces[1]) \
		and int(dice.get("probe:a:2", -1)) == int(faces[2]),
		"机场逐机损失：逐机骰值与确定性种子一致（%s）" % JSON.stringify(dice))
	var aircraft_now: Dictionary = g.get("aircraft", {}) if g.get("aircraft") is Dictionary else {}
	var after1: Dictionary = aircraft_now.get("probe:a:1", {}) \
		if aircraft_now.get("probe:a:1") is Dictionary else {}
	var after2: Dictionary = aircraft_now.get("probe:a:2", {}) \
		if aircraft_now.get("probe:a:2") is Dictionary else {}
	expect.call(int(after1.get("stepsLost", 0)) == 1 and bool(after1.get("reduced", false)) \
		and int(after1.get("steps", -1)) == 1 and int(after2.get("stepsLost", 0)) == 1,
		"机场逐机损失：损失回灌飞机台账（steps=%d stepsLost=%d reduced=%s）" % [
			int(after1.get("steps", -1)), int(after1.get("stepsLost", -1)), str(after1.get("reduced", false))])
	expect.call(not (g.get("units", {}) as Dictionary).has("probe:a:1"),
		"机场逐机损失：飞机不进地面单位表 `game.units`")
	expect.call((g.get("deadPile", []) as Array).size() == dead_before,
		"机场逐机损失：单步损失不入死堆（%d → %d）" % [
			dead_before, (g.get("deadPile", []) as Array).size()])
	var restored := MergedSave.from_text(MergedSave.to_text(g), opened.value)
	var saved_plane: Dictionary = {}
	if restored.ok and restored.value.get("aircraft") is Dictionary \
			and (restored.value.get("aircraft") as Dictionary).get("probe:a:1") is Dictionary:
		saved_plane = (restored.value.get("aircraft") as Dictionary)["probe:a:1"]
	expect.call(restored.ok and bool(saved_plane.get("reduced", false)) \
		and int(saved_plane.get("stepsLost", 0)) == 1,
		"机场逐机损失：存档往返保留受损飞机（%s）" % str(restored.get("errorCode", "ok")))
	# 已翻面（steps=1）的飞机再被命中 → 入死堆并从台账移除（§14.1b 第二次损失即消灭）。
	var fresh := Setup.open_merged("tfb-ttw", "september", 4321)
	if not fresh.ok:
		expect.call(false, "机场逐机损失：摧毁路径需另开一局")
		return
	var fg: Dictionary = fresh.value
	var fguard := 0
	while fguard < 10 and not (str(fg.cursor.get("phase", "")) in ["combat", "exploitation"] \
			and MergedCampaign.phase_actor(fg) == "soviet"):
		var fwho := MergedCampaign.phase_actor(fg)
		var fadv := MergedMovement.complete_phase(fg, fwho if fwho != "" else "soviet")
		if not fadv.ok:
			break
		fguard += 1
	var fview := MergedMovement.state_view(fg, "soviet")
	var fspot := _merged_airbase_spot(fg, fview)
	if fspot.is_empty() or str(fg.cursor.get("phase", "")) != "combat":
		expect.call(false, "机场逐机损失：摧毁路径开局前置不满足（%s）" % str(fg.cursor.get("phase", "")))
		return
	var fhex := str(fspot.get("probe", ""))
	var fgun := str(fspot.get("gun", ""))
	(fg.get("airBases", {}) as Dictionary)[fhex] = {"side": "axis", "level": 3,
		"markerId": "probe:airbase", "ref": "Airbase Strength 3"}
	var f_aircraft: Dictionary = fg.get("aircraft", {}) if fg.get("aircraft") is Dictionary else {}
	f_aircraft["probe:a:9"] = _probe_plane("probe:a:9", fhex, true)
	fg["aircraft"] = f_aircraft
	var fplan := MergedMovement.apply_action(fg, "soviet",
		{"type": "barrage-preview", "unitIds": [fgun], "target": fhex, "targetKind": "airbase"})
	if not fplan.ok:
		expect.call(false, "机场逐机损失：摧毁路径预览失败（%s）" % str(fplan.get("errorCode", "")))
		return
	var fseed := _facility_aircraft_seed(int(fplan.value.get("column", -1)), 1)
	expect.call(not fseed.is_empty(),
		"机场逐机损失：单机命中的确定性种子可搜（%s / 阈值 %d）" % [
			str(fseed.get("code", "")), int(fseed.get("threshold", 0))])
	if fseed.is_empty():
		return
	fg["rng"] = Rng.create_rng_state(float(fseed.get("seed", 1)))
	var dead_before2 := (fg.get("deadPile", []) as Array).size()
	var ffired := MergedMovement.apply_action(fg, "soviet",
		{"type": "barrage-fire", "unitIds": [fgun], "target": fhex, "targetKind": "airbase"})
	var fdead: Array = fg.get("deadPile", []) if fg.get("deadPile") is Array else []
	var dead_row: Dictionary = {}
	if not fdead.is_empty() and fdead[fdead.size() - 1] is Dictionary:
		dead_row = fdead[fdead.size() - 1]
	expect.call(ffired.ok and not (fg.get("aircraft", {}) as Dictionary).has("probe:a:9"),
		"机场逐机损失：翻面飞机再中弹即从台账移除（%s）" % str(ffired.get("errorCode", "ok")))
	expect.call(fdead.size() == dead_before2 + 1 and str(dead_row.get("ref", "")) == "Ju 87d" \
		and str(dead_row.get("status", "")) == "dead" and not dead_row.has("printedSteps"),
		"机场逐机损失：被摧毁飞机入死堆且只留印面字段（%d → %d / %s）" % [
			dead_before2, fdead.size(), JSON.stringify(dead_row).substr(0, 160)])


## §10.0c 港口目标（#211）：封版库自 2026-12-30 起带印面港口列（`port_hex`/`port_capacity_t`
## 与 1941-42/1943-44 年代容量），炮兵可用 `targetKind="port"` 走设施表；
## `1`/`2` 结果码的伤害由 L1 累计进 `state.portDamage`（上限 4 点），本层回灌 `game.portDamage`。
## 港口格判定由 `merged_barrage.gd::_port_target_error` 给 L1 的 `facilityTargetError` 回调。
static func _merged_port_cases(expect: Callable) -> void:
	var opened := Setup.open_merged("ttw-crimea", "september", 4321)
	expect.call(opened.ok, "港口目标：ttw-crimea/september 可开局")
	if not opened.ok:
		return
	var g: Dictionary = opened.value
	var board: Dictionary = g.get("board", {}) if g.get("board") is Dictionary else {}
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var sev: Dictionary = hexes.get("M80.4", {}) if hexes.get("M80.4") is Dictionary else {}
	expect.call(int(sev.get("port_capacity_t", 0)) == 32 and float(sev.get("port_capacity_sp", 0.0)) == 8.0,
		"港口目标：封版库带塞瓦斯托波尔港容量（%dT / %.1fSP）" % [
			int(sev.get("port_capacity_t", 0)), float(sev.get("port_capacity_sp", 0.0))])
	var era: Dictionary = sev.get("port_capacity_t_by_era", {}) if sev.get("port_capacity_t_by_era") is Dictionary else {}
	expect.call(int(era.get("1943-44", 0)) == 8 and int(era.get("1941-42", 0)) == 32,
		"港口目标：封版库带塞港分年代容量（1941-42 %dT / 1943-44 %dT）" % [
			int(era.get("1941-42", 0)), int(era.get("1943-44", 0))])
	var kherson: Dictionary = hexes.get("M76.34", {}) if hexes.get("M76.34") is Dictionary else {}
	expect.call(str(kherson.get("ferry_pair", "")) == "M77.34" and int(kherson.get("port_capacity_t", 0)) == 12,
		"港口目标：封版库带赫尔松港与渡轮成对（12T / pair=%s）" % str(kherson.get("ferry_pair", "")))
	expect.call((board.get("ferry_routes", []) as Array).size() == 2,
		"港口目标：封版库顶层带刻赤两条渡口航线（%d）" % (board.get("ferry_routes", []) as Array).size())
	var mark_count := 0
	var aep := 0
	var nrp := 0
	for raw_hex: Variant in hexes.keys():
		var mark := str((hexes[raw_hex] as Dictionary).get("sea_mark", ""))
		if mark == "":
			continue
		mark_count += 1
		if mark == "AEP":
			aep += 1
		elif mark == "NRP":
			nrp += 1
	expect.call(mark_count == 5 and aep == 3 and nrp == 2,
		"港口目标：封版库带场点标记 5 枚（AEP %d / NRP %d）" % [aep, nrp])
	var port_cells := 0
	for raw_ph: Variant in hexes.keys():
		if bool((hexes[raw_ph] as Dictionary).get("port_hex", false)):
			port_cells += 1
	expect.call(port_cells == 18, "港口目标：封版库带 18 个印面港口格（实测 %d）" % port_cells)
	# 推进到苏军战斗阶段，找一门有射程的炮。
	var guard := 0
	while guard < 12 and not (str(g.cursor.get("phase", "")) == "combat" \
			and MergedCampaign.phase_actor(g) == "soviet"):
		var actor := MergedCampaign.phase_actor(g)
		var advanced := MergedMovement.complete_phase(g, actor if actor != "" else "soviet")
		if not advanced.ok:
			break
		guard += 1
	expect.call(str(g.cursor.get("phase", "")) == "combat" and MergedCampaign.phase_actor(g) == "soviet",
		"港口目标：推进到苏军战斗阶段（%s）" % str(g.cursor.get("phase", "")))
	if str(g.cursor.get("phase", "")) != "combat":
		return
	var view := MergedMovement.state_view(g, "soviet")
	var gun_id := ""
	var gun_hex := ""
	var gun_range := 0
	for raw_id: Variant in (view.units as Dictionary).keys():
		var unit: Dictionary = (view.units as Dictionary)[raw_id]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("hex", "")) == "" \
				or not bool(unit.get("combat", false)):
			continue
		var profile: Dictionary = unit.get("stats", {}) if unit.get("stats") is Dictionary else {}
		if profile.get("barrage") == null or int(profile.get("range", 0)) <= 0:
			continue
		gun_id = str(raw_id)
		gun_hex = str(unit.get("hex", ""))
		gun_range = int(profile.get("range", 0))
		break
	expect.call(gun_id != "", "港口目标：找得到有射程的苏军炮兵（%s @ %s r%d）" % [gun_id, gun_hex, gun_range])
	if gun_id == "":
		return
	# 优先打真实印面港口：射程内且控制方不是苏军的港格。
	var real_port := ""
	for raw_hex2: Variant in hexes.keys():
		var hex2 := str(raw_hex2)
		var row2: Dictionary = hexes[raw_hex2]
		if not bool(row2.get("on_map", false)) or not bool(row2.get("port_hex", false)):
			continue
		var d2 := _distance(gun_hex, hex2)
		if d2 < 1 or d2 > gun_range:
			continue
		if MergedControl.control_of(g, hex2) == "soviet":
			continue
		real_port = hex2
		break
	# 射程内没有真实港就地注入一格（只改内存盘面，board 不入档）。
	var port_hex := real_port
	if port_hex == "":
		for raw_hex3: Variant in hexes.keys():
			var hex3 := str(raw_hex3)
			var row3: Dictionary = hexes[raw_hex3]
			if not bool(row3.get("on_map", false)) or bool(row3.get("port_hex", false)):
				continue
			var d3 := _distance(gun_hex, hex3)
			if d3 < 1 or d3 > gun_range:
				continue
			if MergedControl.control_of(g, hex3) == "soviet":
				continue
			row3["port_hex"] = true
			row3["port_capacity_t"] = 4
			row3["port_capacity_sp"] = 1.0
			port_hex = hex3
			break
	expect.call(port_hex != "", "港口目标：射程内有可炮击的港格（真实港 %s / 注入 %s）" % [real_port, port_hex])
	if port_hex == "":
		return
	var plan := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-preview", "unitIds": [gun_id], "target": port_hex, "targetKind": "port"})
	expect.call(plan.ok and bool(plan.value.get("facility", false)) and int(plan.value.get("cost", 0)) > 0,
		"港口目标：预览报出港口设施方案（%s / 费用 %d）" % [
			str(plan.get("errorCode", "ok")), int(plan.value.get("cost", 0)) if plan.ok else -1])
	if not plan.ok:
		return
	var fired := MergedMovement.apply_action(g, "soviet",
		{"type": "barrage-fire", "unitIds": [gun_id], "target": port_hex, "targetKind": "port"})
	var report: Dictionary = fired.value.get("report", {}) \
		if fired.ok and fired.value.get("report") is Dictionary else {}
	var ledger: Dictionary = g.get("portDamage", {}) if g.get("portDamage") is Dictionary else {}
	var damage := int(ledger.get(port_hex, 0))
	expect.call(fired.ok and damage >= 1 and damage <= 4,
		"港口目标：开火把结果码累计进 portDamage（%s → %d）" % [
			str(fired.get("errorCode", "ok")), damage])
	var reported: Variant = report.get("portDamage")
	var note := "港口目标：报告里的 portDamage 与台账一致（%d）" % damage \
		if reported != null else "港口目标：报告未给 portDamage"
	expect.call(reported != null and int(reported) == damage, note)
	# §19.0a：容量随命中折档（1 点 80% / 2 点 60% / 3 点 40% / 4 点 20%，取整到最近 T）。
	expect.call(MergedPorts.era_key("1944-02-01") == "1943-44" \
		and MergedPorts.era_key("1942-09-01") == "1941-42" and MergedPorts.era_key("") == "",
		"港口容量：年代档按作战日期切（%s / %s / 空日期 %s）" % [
			MergedPorts.era_key("1944-02-01"), MergedPorts.era_key("1942-09-01"),
			MergedPorts.era_key("")])
	var sev_row := MergedPorts.port_row(g, "M80.4")
	expect.call(int(sev_row.get("printedT", 0)) == 8 and int(sev_row.get("hits", 0)) == 0 \
		and is_equal_approx(float(sev_row.get("capacityT", 0.0)), 8.0),
		"港口容量：塞港 1943-44 印值 8T、未损 8T（%s / %s）" % [
			str(sev_row.get("printedT", "-")), str(sev_row.get("capacityT", "-"))])
	# 逐档摆命中读容量（只读 game，不改盘面）；印值 2SP 的 80/60/40/20% = 6.4/4.8/3.2/1.6 → 6/5/3/2T
	var saved_damage: Dictionary = (g.get("portDamage", {}) as Dictionary).duplicate(true) \
		if g.get("portDamage") is Dictionary else {}
	var ladder := [{"hits": 0, "t": 8.0}, {"hits": 1, "t": 6.0}, {"hits": 2, "t": 5.0},
		{"hits": 3, "t": 3.0}, {"hits": 4, "t": 2.0}]
	for step: Dictionary in ladder:
		var ledge: Dictionary = (g.get("portDamage", {}) as Dictionary).duplicate(true) \
			if g.get("portDamage") is Dictionary else {}
		ledge["M80.4"] = int(step.get("hits", 0))
		g["portDamage"] = ledge
		var got_t := MergedPorts.capacity_t(g, "M80.4")
		expect.call(is_equal_approx(got_t, float(step.get("t", 0.0))),
			"港口容量：塞港 %d 点伤害 → %sT（实测 %sT）" % [
				int(step.get("hits", 0)), str(step.get("t", 0.0)), str(got_t)])
	# 印面有专属伤害轨的港口按轨道值（塞港印面「3 命中 4、4 命中 2」，盘面尚未带轨道列 → 内存注入验通道）
	var sev_cell: Dictionary = hexes.get("M80.4", {}) if hexes.get("M80.4") is Dictionary else {}
	var track_backup: Variant = sev_cell.get("port_damage_track")
	sev_cell["port_damage_track"] = [8.0, 7.0, 6.0, 4.0, 2.0]
	var track_ledge: Dictionary = (g.get("portDamage", {}) as Dictionary).duplicate(true) \
		if g.get("portDamage") is Dictionary else {}
	track_ledge["M80.4"] = 3
	g["portDamage"] = track_ledge
	var track_t := MergedPorts.capacity_t(g, "M80.4")
	expect.call(is_equal_approx(track_t, 4.0),
		"港口容量：有专属伤害轨按轨道值（3 点 → 4T，实测 %sT）" % str(track_t))
	if track_backup == null:
		sev_cell.erase("port_damage_track")
	else:
		sev_cell["port_damage_track"] = track_backup
	g["portDamage"] = saved_damage
	# 开火报告与台账带折档后容量
	var cap_in_report: Variant = report.get("portCapacityT")
	var hits_in_report: Variant = report.get("portHits")
	expect.call(cap_in_report != null and hits_in_report != null \
		and is_equal_approx(float(cap_in_report), MergedPorts.capacity_t(g, port_hex)) \
		and int(hits_in_report) == damage,
		"港口容量：开火报告带命中与折档容量（%sT / %d）" % [
			str(cap_in_report), int(hits_in_report) if hits_in_report != null else -1])
	var last_history: Dictionary = {}
	var hist: Array = (g.get("barrageLedger", {}) as Dictionary).get("history", []) \
		if g.get("barrageLedger") is Dictionary else []
	if not hist.is_empty() and hist[hist.size() - 1] is Dictionary:
		last_history = hist[hist.size() - 1]
	expect.call(last_history.get("portCapacityT") != null \
		and is_equal_approx(float(last_history.get("portCapacityT", -1)), MergedPorts.capacity_t(g, port_hex)),
		"港口容量：炮击台账末条记同口径容量（%s）" % str(last_history.get("portCapacityT", "-")))
	# 视图台账：港口行供投影/海运共读
	var view_ports: Array = MergedMovement.state_view(g, "soviet").get("ports", [])
	var saw_sevastopol := false
	for row: Variant in view_ports:
		if row is Dictionary and str((row as Dictionary).get("hex", "")) == "M80.4":
			saw_sevastopol = true
			break
	expect.call(view_ports.size() >= 18 and saw_sevastopol,
		"港口容量：视图导出港口台账且含塞港（%d 行）" % view_ports.size())
	# 伤害上限 4 点：另开一局把台账先置 4，再打同一格仍为 4（§10.0c 结果解释「最多 4 点」）。
	var cap_open := Setup.open_merged("ttw-crimea", "september", 4321)
	if cap_open.ok:
		var cg: Dictionary = cap_open.value
		var csteps := 0
		while csteps < 12 and not (str(cg.cursor.get("phase", "")) == "combat" \
				and MergedCampaign.phase_actor(cg) == "soviet"):
			var cwho := MergedCampaign.phase_actor(cg)
			var cadv := MergedMovement.complete_phase(cg, cwho if cwho != "" else "soviet")
			if not cadv.ok:
				break
			csteps += 1
		var cboard: Dictionary = cg.get("board", {}) if cg.get("board") is Dictionary else {}
		var chexes: Dictionary = cboard.get("hexes", {}) if cboard.get("hexes") is Dictionary else {}
		var cview := MergedMovement.state_view(cg, "soviet")
		var cgun := ""
		var cgun_hex := ""
		var crange := 0
		for raw_cid: Variant in (cview.units as Dictionary).keys():
			var cu: Dictionary = (cview.units as Dictionary)[raw_cid]
			if str(cu.get("side", "")) != "soviet" or str(cu.get("hex", "")) == "" \
					or not bool(cu.get("combat", false)):
				continue
			var cp: Dictionary = cu.get("stats", {}) if cu.get("stats") is Dictionary else {}
			if cp.get("barrage") == null or int(cp.get("range", 0)) <= 0:
				continue
			cgun = str(raw_cid)
			cgun_hex = str(cu.get("hex", ""))
			crange = int(cp.get("range", 0))
			break
		var cap_hex := ""
		if cgun != "":
			for raw_ch: Variant in chexes.keys():
				var ch := str(raw_ch)
				var crow: Dictionary = chexes[raw_ch]
				if not bool(crow.get("on_map", false)):
					continue
				var cd := _distance(cgun_hex, ch)
				if cd < 1 or cd > crange or MergedControl.control_of(cg, ch) == "soviet":
					continue
				crow["port_hex"] = true
				crow["port_capacity_t"] = 8
				crow["port_capacity_sp"] = 2.0
				cap_hex = ch
				break
		if cgun != "" and cap_hex != "":
			cg["portDamage"] = {cap_hex: 4}
			var capped := MergedMovement.apply_action(cg, "soviet",
				{"type": "barrage-fire", "unitIds": [cgun], "target": cap_hex, "targetKind": "port"})
			var creport: Dictionary = capped.value.get("report", {}) \
				if capped.ok and capped.value.get("report") is Dictionary else {}
			expect.call(capped.ok and int((cg.get("portDamage", {}) as Dictionary).get(cap_hex, 0)) == 4,
				"港口目标：伤害封顶 4 点（%s → %d）" % [
					str(capped.get("errorCode", "ok")),
					int((cg.get("portDamage", {}) as Dictionary).get(cap_hex, 0))])
			expect.call(creport.get("portDamage") != null and int(creport.get("portDamage", -1)) == 4,
				"港口目标：封顶时报告也报 4（%d）" % int(creport.get("portDamage", -1)))
	# 己方港口不是设施目标：`hexControl` 记本方即拒。
	var own_open := Setup.open_merged("ttw-crimea", "september", 4321)
	if own_open.ok:
		var og: Dictionary = own_open.value
		var osteps := 0
		while osteps < 12 and not (str(og.cursor.get("phase", "")) == "combat" \
				and MergedCampaign.phase_actor(og) == "soviet"):
			var owho := MergedCampaign.phase_actor(og)
			var oadv := MergedMovement.complete_phase(og, owho if owho != "" else "soviet")
			if not oadv.ok:
				break
			osteps += 1
		var oboard: Dictionary = og.get("board", {}) if og.get("board") is Dictionary else {}
		var ohexes: Dictionary = oboard.get("hexes", {}) if oboard.get("hexes") is Dictionary else {}
		var oview := MergedMovement.state_view(og, "soviet")
		var ogun := ""
		var ogun_hex := ""
		var orange := 0
		for raw_oid: Variant in (oview.units as Dictionary).keys():
			var ou: Dictionary = (oview.units as Dictionary)[raw_oid]
			if str(ou.get("side", "")) != "soviet" or str(ou.get("hex", "")) == "" \
					or not bool(ou.get("combat", false)):
				continue
			var op: Dictionary = ou.get("stats", {}) if ou.get("stats") is Dictionary else {}
			if op.get("barrage") == null or int(op.get("range", 0)) <= 0:
				continue
			ogun = str(raw_oid)
			ogun_hex = str(ou.get("hex", ""))
			orange = int(op.get("range", 0))
			break
		# 本局未开火，同一门炮可以连续预览：先验「无印面港口的格」被回绝，再验「本方港口」被回绝。
		var empty_hex := ""
		if ogun != "":
			for raw_eh: Variant in ohexes.keys():
				var eh := str(raw_eh)
				var erow: Dictionary = ohexes[raw_eh]
				if not bool(erow.get("on_map", false)) or bool(erow.get("port_hex", false)):
					continue
				var ed := _distance(ogun_hex, eh)
				if ed < 1 or ed > orange:
					continue
				if MergedControl.control_of(og, eh) == "soviet":
					continue
				empty_hex = eh
				break
		if ogun != "" and empty_hex != "":
			var no_port := MergedMovement.apply_action(og, "soviet",
				{"type": "barrage-preview", "unitIds": [ogun], "target": empty_hex, "targetKind": "port"})
			expect.call(str(no_port.get("errorCode", "")) == "series:barrage-target",
				"港口目标：无印面港口的格被回绝（%s @ %s）" % [
					str(no_port.get("errorCode", "ok")), empty_hex])
		var own_hex := ""
		if ogun != "":
			for raw_oh: Variant in ohexes.keys():
				var oh := str(raw_oh)
				var orow: Dictionary = ohexes[raw_oh]
				if not bool(orow.get("on_map", false)) or bool(orow.get("port_hex", false)):
					continue
				var od := _distance(ogun_hex, oh)
				if od < 1 or od > orange:
					continue
				orow["port_hex"] = true
				orow["port_capacity_t"] = 4
				orow["port_capacity_sp"] = 1.0
				own_hex = oh
				break
		if ogun != "" and own_hex != "":
			var control: Dictionary = og.get("hexControl", {}) if og.get("hexControl") is Dictionary else {}
			control[own_hex] = "soviet"
			og["hexControl"] = control
			var friendly := MergedMovement.apply_action(og, "soviet",
				{"type": "barrage-preview", "unitIds": [ogun], "target": own_hex, "targetKind": "port"})
			expect.call(str(friendly.get("errorCode", "")) == "series:barrage-target" \
				and str(friendly.get("errorMessage", "")).contains("本方"),
				"港口目标：本方控制港口不是设施目标（%s @ %s / %s）" % [
					str(friendly.get("errorCode", "ok")), own_hex,
					str(friendly.get("errorMessage", ""))])
	# 存档往返：`portDamage` 随档走。
	var text := MergedSave.to_text(g)
	var base_open := Setup.open_merged("ttw-crimea", "september", 4321)
	if base_open.ok:
		var restored := MergedSave.from_text(text, base_open.value)
		var saved: Dictionary = restored.value.get("portDamage", {}) \
			if restored.ok and restored.value.get("portDamage") is Dictionary else {}
		expect.call(restored.ok and int(saved.get(port_hex, 0)) == damage,
			"港口目标：存档往返保留 portDamage（%d）" % int(saved.get(port_hex, 0)))
	_port_work_cases(expect)
	_merged_port_usage_cases(expect)


## §19.0c 降容 / §19.0d 修理（#214）：合并层只装配与回灌，判据全在 L1 `naval_actions.gd::plan_port_work`。
static func _port_work_cases(expect: Callable) -> void:
	var opened := Setup.open_merged("ttw-crimea", "september", 4321)
	expect.call(opened.ok, "港口作业：ttw-crimea/september 可开局")
	if not opened.ok:
		return
	var g: Dictionary = opened.value
	var steps := 0
	while steps < 12 and not (str(g.cursor.get("phase", "")) == "movement" \
			and MergedCampaign.phase_actor(g) == "axis"):
		var who := MergedCampaign.phase_actor(g)
		var advanced := MergedMovement.complete_phase(g, who if who != "" else "axis")
		if not advanced.ok:
			break
		steps += 1
	expect.call(str(g.cursor.get("phase", "")) == "movement" and MergedCampaign.phase_actor(g) == "axis",
		"港口作业：推进到轴心方移动阶段（%s / %s）" % [
			str(g.cursor.get("phase", "")), MergedCampaign.phase_actor(g)])
	if str(g.cursor.get("phase", "")) != "movement":
		return
	var view := MergedMovement.state_view(g, "axis")
	var defs: Dictionary = g.get("openingUnitDefinitions", {}) if g.get("openingUnitDefinitions") is Dictionary else {}
	var engineer_id := ""
	var engineer_hex := ""
	for raw_id: Variant in (view.units as Dictionary).keys():
		var unit: Dictionary = (view.units as Dictionary)[raw_id]
		if str(unit.get("side", "")) != "axis" or str(unit.get("status", "")) != "on-map":
			continue
		var definition: Variant = defs.get(str(unit.get("definitionId", "")))
		if not definition is Dictionary:
			continue
		var stats: Dictionary = (definition as Dictionary).get("stats", {}) if (definition as Dictionary).get("stats") is Dictionary else {}
		var abilities: Variant = stats.get("abilities", [])
		if not (abilities is Array) or not (abilities as Array).has("engineering"):
			continue
		engineer_id = str(raw_id)
		engineer_hex = str(unit.get("hex", ""))
		break
	expect.call(engineer_id != "", "港口作业：找得到轴心方工兵（%s @ %s）" % [engineer_id, engineer_hex])
	if engineer_id == "":
		return
	# 印面写的是 `engineering`（不是 `engineer`），L3 必须把 `stats.abilities` 提成顶层才能被 L1 认出。
	var port_hex := ""
	var control: Dictionary = g.get("hexControl", {}) if g.get("hexControl") is Dictionary else {}
	var hexes: Dictionary = (g.get("board", {}) as Dictionary).get("hexes", {}) \
		if g.get("board") is Dictionary else {}
	for raw_hex: Variant in hexes.keys():
		var cell: Dictionary = hexes[raw_hex]
		if not bool(cell.get("port_hex", false)) or not bool(cell.get("on_map", false)):
			continue
		if MergedControl.control_of(g, str(raw_hex)) == "axis":
			port_hex = str(raw_hex)
			break
	expect.call(port_hex != "", "港口作业：找得到轴心方控制的港口（%s）" % port_hex)
	if port_hex == "":
		return
	var dump_id := ""
	for raw_dump: Variant in (g.get("dumps", {}) if g.get("dumps") is Dictionary else {}).keys():
		var row: Variant = (g.get("dumps") as Dictionary)[raw_dump]
		if row is Dictionary and str((row as Dictionary).get("side", "")) == "axis" \
				and float((row as Dictionary).get("tokens", 0.0)) >= 4.0:
			dump_id = str(raw_dump)
			break
	expect.call(dump_id != "", "港口作业：找得到轴心方 1SP 以上补给堆（%s）" % dump_id)
	if dump_id == "":
		return
	# 只改内存盘面：命中置 2、工兵挪到港格（单位位置本来就是存档内状态）。
	var damage_rows: Dictionary = (g.get("portDamage", {}) as Dictionary).duplicate(true) \
		if g.get("portDamage") is Dictionary else {}
	damage_rows[port_hex] = 2
	g["portDamage"] = damage_rows
	var pieces: Dictionary = g.get("units", {}) if g.get("units") is Dictionary else {}
	(pieces[engineer_id] as Dictionary)["hex"] = port_hex
	g["units"] = pieces
	var tokens_before := float(((g.get("dumps") as Dictionary)[dump_id] as Dictionary).get("tokens", 0.0))
	var options := MergedMovement.port_options(g, "axis", port_hex)
	var repair_units: Array = (options.get("repair", {}) as Dictionary).get("unitIds", [])
	var reduce_units: Array = (options.get("reduce", {}) as Dictionary).get("unitIds", [])
	expect.call(repair_units.has(engineer_id) and reduce_units.has(engineer_id),
		"港口作业：候选列出可修/可降的工兵（修 %d / 降 %d）" % [repair_units.size(), reduce_units.size()])
	var repaired := MergedMovement.apply_action(g, "axis",
		{"type": "port-repair", "hex": port_hex, "unitId": engineer_id, "dumpId": dump_id})
	var repair_report: Dictionary = repaired.value.get("report", {}) \
		if repaired.ok and repaired.value.get("report") is Dictionary else {}
	var ledger_after: Dictionary = g.get("portDamage", {}) if g.get("portDamage") is Dictionary else {}
	var ops_after: Dictionary = g.get("portOps", {}) if g.get("portOps") is Dictionary else {}
	var tokens_after := float(((g.get("dumps") as Dictionary)[dump_id] as Dictionary).get("tokens", 0.0))
	expect.call(repaired.ok and int(ledger_after.get(port_hex, -1)) == 1 \
		and int(repair_report.get("hits", -1)) == 1,
		"港口作业：修理把命中 2 降到 1（%s / %d）" % [
			str(repaired.get("errorCode", "ok")), int(ledger_after.get(port_hex, -1))])
	expect.call(is_equal_approx(tokens_before - tokens_after, 4.0),
		"港口作业：修理从补给堆扣 1SP（%sT → %sT）" % [str(tokens_before), str(tokens_after)])
	expect.call(str((ops_after.get(port_hex, {}) as Dictionary).get("repairedTurn", "")) == str(g.get("turn", "")),
		"港口作业：修理记本回合标记（%s）" % str((ops_after.get(port_hex, {}) as Dictionary).get("repairedTurn", "")))
	var again := MergedMovement.apply_action(g, "axis",
		{"type": "port-repair", "hex": port_hex, "unitId": engineer_id, "dumpId": dump_id})
	expect.call(not again.ok and str(again.get("errorCode", "")) == "naval:19.0d",
		"港口作业：同回合第二次修理被拒（%s / %s）" % [
			str(again.get("errorCode", "")), str(again.get("errorMessage", ""))])
	var reduced := MergedMovement.apply_action(g, "axis",
		{"type": "port-reduce", "hex": port_hex, "unitId": engineer_id})
	var reduce_report: Dictionary = reduced.value.get("report", {}) \
		if reduced.ok and reduced.value.get("report") is Dictionary else {}
	var ops_reduce: Dictionary = g.get("portOps", {}) if g.get("portOps") is Dictionary else {}
	expect.call(reduced.ok and int((g.get("portDamage") as Dictionary).get(port_hex, -1)) == 2 \
		and str((ops_reduce.get(port_hex, {}) as Dictionary).get("reducedTurn", "")) == str(g.get("turn", "")),
		"港口作业：降容把命中 1 加到 2 并记回合（%s / %d）" % [
			str(reduced.get("errorCode", "ok")), int((g.get("portDamage") as Dictionary).get(port_hex, -1))])
	expect.call(is_equal_approx(float(reduce_report.get("capacityT", 0.0)),
		MergedPorts.capacity_t(g, port_hex)),
		"港口作业：降容报告容量与台账同口径（%sT）" % str(reduce_report.get("capacityT", "-")))
	var reduce_again := MergedMovement.apply_action(g, "axis",
		{"type": "port-reduce", "hex": port_hex, "unitId": engineer_id})
	expect.call(not reduce_again.ok and str(reduce_again.get("errorCode", "")) == "naval:19.0c",
		"港口作业：同回合第二次降容被拒（%s / %s）" % [
			str(reduce_again.get("errorCode", "")), str(reduce_again.get("errorMessage", ""))])
	# 视图与存档：港口行带作业标记，`portOps` 随档往返。
	var view_rows: Array = MergedMovement.state_view(g, "axis").get("ports", [])
	var saw_marks := false
	for raw_row: Variant in view_rows:
		if raw_row is Dictionary and str((raw_row as Dictionary).get("hex", "")) == port_hex:
			saw_marks = str((raw_row as Dictionary).get("repairedTurn", "")) != "" \
				and str((raw_row as Dictionary).get("reducedTurn", "")) != ""
			break
	expect.call(saw_marks, "港口作业：视图港口行带本回合已修/已降标记（%s）" % port_hex)
	var saved_text := MergedSave.to_text(g)
	var base_open := Setup.open_merged("ttw-crimea", "september", 4321)
	if base_open.ok:
		var restored := MergedSave.from_text(saved_text, base_open.value)
		var saved_ops: Dictionary = restored.value.get("portOps", {}) \
			if restored.ok and restored.value.get("portOps") is Dictionary else {}
		expect.call(restored.ok \
			and str((saved_ops.get(port_hex, {}) as Dictionary).get("repairedTurn", "")) == str(g.get("turn", "")),
			"港口作业：存档往返保留 portOps（%s）" % str((saved_ops.get(port_hex, {}) as Dictionary).get("repairedTurn", "")))
	# 旧档（#214 之前）没有两本港口台账：`restore` 须补空表，不能把「档里没这键」留成缺键。
	var legacy: Dictionary = MergedSave.capture(g)
	if legacy.get("state") is Dictionary:
		(legacy["state"] as Dictionary).erase("portOps")
		(legacy["state"] as Dictionary).erase("portDamage")
		var legacy_base := Setup.open_merged("ttw-crimea", "september", 4321)
		if legacy_base.ok:
			var legacy_loaded := MergedSave.restore(legacy_base.value, legacy)
			var legacy_ops: Variant = legacy_loaded.value.get("portOps", null) if legacy_loaded.ok else null
			expect.call(legacy_loaded.ok and legacy_ops is Dictionary \
				and (legacy_ops as Dictionary).is_empty(),
				"港口作业：旧档缺 portOps/portDamage 时补空表（%s）" % str(legacy_loaded.get("errorCode", "ok")))
	# 干净局验拒绝路径：无损伤不可修、非工兵不可修、补给不足不可修、三格步行外不可降。
	var clean_open := Setup.open_merged("ttw-crimea", "september", 4321)
	if clean_open.ok:
		var cg: Dictionary = clean_open.value
		var csteps := 0
		while csteps < 12 and not (str(cg.cursor.get("phase", "")) == "movement" \
				and MergedCampaign.phase_actor(cg) == "axis"):
			var cwho := MergedCampaign.phase_actor(cg)
			var cadv := MergedMovement.complete_phase(cg, cwho if cwho != "" else "axis")
			if not cadv.ok:
				break
			csteps += 1
		var cpieces: Dictionary = cg.get("units", {}) if cg.get("units") is Dictionary else {}
		var cdefs: Dictionary = cg.get("openingUnitDefinitions", {}) if cg.get("openingUnitDefinitions") is Dictionary else {}
		# 工兵先挪到港格：后面「无损伤」「补给不足」两例都要先过位置判据，才轮到各自的拒绝理由。
		if cpieces.get(engineer_id) is Dictionary:
			(cpieces[engineer_id] as Dictionary)["hex"] = port_hex
			cg["units"] = cpieces
		var infantry_id := ""
		for raw_cid: Variant in cpieces.keys():
			var cu: Dictionary = cpieces[raw_cid]
			if str(cu.get("side", "")) != "axis" or str(cu.get("status", "")) != "on-map":
				continue
			if not bool(cu.get("combat", false)):
				continue
			var cd: Variant = cdefs.get(str(cu.get("definitionId", "")))
			if not cd is Dictionary:
				continue
			var cstats: Dictionary = (cd as Dictionary).get("stats", {}) if (cd as Dictionary).get("stats") is Dictionary else {}
			var cab: Variant = cstats.get("abilities", [])
			if cab is Array and (cab as Array).has("engineering"):
				continue
			infantry_id = str(raw_cid)
			break
		# 非工兵修港：先给 2 点命中，否则会被「无损伤」拦在前面（`plan_port_work` 先判 hits）。
		cg["portDamage"] = {port_hex: 2}
		if infantry_id != "":
			(cpieces[infantry_id] as Dictionary)["hex"] = port_hex
			cg["units"] = cpieces
			var plain := MergedMovement.apply_action(cg, "axis",
				{"type": "port-repair", "hex": port_hex, "unitId": infantry_id, "dumpId": dump_id})
			expect.call(not plain.ok and str(plain.get("errorCode", "")) == "naval:19.0d",
				"港口作业：非工兵修港被拒（%s / %s）" % [
					str(plain.get("errorCode", "")), str(plain.get("errorMessage", ""))])
		cg["portDamage"] = {}
		var no_damage := MergedMovement.apply_action(cg, "axis",
			{"type": "port-repair", "hex": port_hex, "unitId": engineer_id, "dumpId": dump_id})
		expect.call(not no_damage.ok and str(no_damage.get("errorCode", "")) == "naval:port-work",
			"港口作业：无损伤港口不可修（%s / %s）" % [
				str(no_damage.get("errorCode", "")), str(no_damage.get("errorMessage", ""))])
		var short_damage: Dictionary = {port_hex: 1}
		cg["portDamage"] = short_damage
		var thin: Dictionary = (cg.get("dumps", {}) as Dictionary).duplicate(true) \
			if cg.get("dumps") is Dictionary else {}
		if thin.get(dump_id) is Dictionary:
			(thin[dump_id] as Dictionary)["tokens"] = 3.0
			cg["dumps"] = thin
			var broke := MergedMovement.apply_action(cg, "axis",
				{"type": "port-repair", "hex": port_hex, "unitId": engineer_id, "dumpId": dump_id})
			expect.call(not broke.ok and str(broke.get("errorCode", "")) == "naval:port-work",
				"港口作业：补给不足拒修（%s / %s）" % [
					str(broke.get("errorCode", "")), str(broke.get("errorMessage", ""))])
		# 三格步行外：把工兵挪到港格 3 跳外的格，降容仍须「港格或两格步行内」（13.8d）。
		var near := {}
		var neighbors: Dictionary = (MergedMovement.walk_board(cg).get("neighbors", {})) \
			if MergedMovement.walk_board(cg).get("neighbors") is Dictionary else {}
		var frontier: Array = [port_hex]
		near[port_hex] = true
		for _ring in 2:
			var next: Array = []
			for raw_h: Variant in frontier:
				for raw_nb: Variant in (neighbors.get(str(raw_h), []) if neighbors.get(str(raw_h), []) is Array else []):
					var nb := str(raw_nb)
					if near.has(nb):
						continue
					near[nb] = true
					next.append(nb)
			frontier = next
		var far_hex := ""
		for raw_fh: Variant in neighbors.keys():
			if not near.has(str(raw_fh)):
				far_hex = str(raw_fh)
				break
		if far_hex != "":
			var fpieces: Dictionary = cg.get("units", {}) if cg.get("units") is Dictionary else {}
			(fpieces[engineer_id] as Dictionary)["hex"] = far_hex
			cg["units"] = fpieces
			cg["portDamage"] = {port_hex: 1}
			var far := MergedMovement.apply_action(cg, "axis",
				{"type": "port-reduce", "hex": port_hex, "unitId": engineer_id})
			expect.call(not far.ok and str(far.get("errorCode", "")) == "naval:port-work",
				"港口作业：工兵在港格两格步行外不可降容（%s @ %s / %s）" % [
					str(far.get("errorCode", "")), far_hex, str(far.get("errorMessage", ""))])
		# 行动方闸门：非行动方（soviet）在 axis 移动阶段提交港口作业须被拒，且不改台账。
		var before_damage: Dictionary = (cg.get("portDamage", {}) as Dictionary).duplicate(true) \
			if cg.get("portDamage") is Dictionary else {}
		var before_ops: Dictionary = (cg.get("portOps", {}) as Dictionary).duplicate(true) \
			if cg.get("portOps") is Dictionary else {}
		var outsider := MergedMovement.apply_action(cg, "soviet",
			{"type": "port-reduce", "hex": port_hex, "unitId": engineer_id})
		var after_damage: Dictionary = cg.get("portDamage", {}) if cg.get("portDamage") is Dictionary else {}
		var after_ops: Dictionary = cg.get("portOps", {}) if cg.get("portOps") is Dictionary else {}
		expect.call(not outsider.ok and str(outsider.get("errorCode", "")) == "link:action-actor" \
			and after_damage == before_damage and after_ops == before_ops,
			"港口作业：非行动方提交被拒且不改台账（%s / %s）" % [
				str(outsider.get("errorCode", "")), str(outsider.get("errorMessage", ""))])
		# 目标闸门：敌方控制的港口不可被本方作业（降容＝自毁本方港口，修理＝修本方设施）。
		var ctrl_rows: Dictionary = (cg.get("hexControl", {}) as Dictionary).duplicate(true) \
			if cg.get("hexControl") is Dictionary else {}
		var ctrl_backup: Variant = ctrl_rows.get(port_hex)
		ctrl_rows[port_hex] = "soviet"
		cg["hexControl"] = ctrl_rows
		var cupieces2: Dictionary = cg.get("units", {}) if cg.get("units") is Dictionary else {}
		(cupieces2[engineer_id] as Dictionary)["hex"] = port_hex
		cg["units"] = cupieces2
		cg["portDamage"] = {port_hex: 1}
		var enemy_port := MergedMovement.apply_action(cg, "axis",
			{"type": "port-reduce", "hex": port_hex, "unitId": engineer_id})
		expect.call(not enemy_port.ok and str(enemy_port.get("errorCode", "")) == "link:port-owner" \
			and int((cg.get("portDamage", {}) as Dictionary).get(port_hex, -1)) == 1,
			"港口作业：敌方港口不可作业（%s / %s）" % [
				str(enemy_port.get("errorCode", "")), str(enemy_port.get("errorMessage", ""))])
		var ctrl_live: Dictionary = cg.get("hexControl", {}) if cg.get("hexControl") is Dictionary else {}
		if ctrl_backup == null:
			ctrl_live.erase(port_hex)
		else:
			ctrl_live[port_hex] = ctrl_backup
		cg["hexControl"] = ctrl_live
		# 命中上限：已满 4 点仍提交降容须被拒，且不占「本回合已降容」额度。
		cg["portDamage"] = {port_hex: 4}
		cg["portOps"] = {}
		var capped := MergedMovement.apply_action(cg, "axis",
			{"type": "port-reduce", "hex": port_hex, "unitId": engineer_id})
		var capped_ops: Dictionary = cg.get("portOps", {}) if cg.get("portOps") is Dictionary else {}
		expect.call(not capped.ok and str(capped.get("errorCode", "")) == "naval:port-work" \
			and not capped_ops.has(port_hex),
			"港口作业：命中已满时降容被拒（%s / %s）" % [
				str(capped.get("errorCode", "")), str(capped.get("errorMessage", ""))])
	# 阶段不对：在增援阶段提交降容被拒（19.0c 只在移动阶段）。
	var phase_open := Setup.open_merged("ttw-crimea", "september", 4321)
	if phase_open.ok and str(phase_open.value.cursor.get("phase", "")) != "movement":
		var pg: Dictionary = phase_open.value
		pg["portDamage"] = {port_hex: 2}
		var pctrl: Dictionary = (pg.get("hexControl", {}) as Dictionary).duplicate(true) \
			if pg.get("hexControl") is Dictionary else {}
		pctrl[port_hex] = "soviet"
		pg["hexControl"] = pctrl
		var pview := MergedMovement.state_view(pg, "soviet")
		var pwho := ""
		for raw_pid: Variant in (pview.units as Dictionary).keys():
			var pu: Dictionary = (pview.units as Dictionary)[raw_pid]
			if str(pu.get("side", "")) == "soviet" and str(pu.get("status", "")) == "on-map":
				pwho = str(raw_pid)
				break
		if pwho != "":
			# 把该件挪进港格：L1 判据里「非工程兵须与港口同格」先于「移动阶段」，
			# 不同格会先在位置上被拒，验不到本条的阶段判据。
			var pgpieces: Dictionary = pg.get("units", {}) if pg.get("units") is Dictionary else {}
			(pgpieces[pwho] as Dictionary)["hex"] = port_hex
			pg["units"] = pgpieces
			var wrong_phase := MergedMovement.apply_action(pg, "soviet",
				{"type": "port-reduce", "hex": port_hex, "unitId": pwho})
			expect.call(not wrong_phase.ok and str(wrong_phase.get("errorCode", "")) == "naval:19.0c",
				"港口作业：非移动阶段的港口作业被拒（%s / %s）" % [
					str(wrong_phase.get("errorCode", "")), str(wrong_phase.get("errorMessage", ""))])


## §19.0a/§4.5a 港口「谁控制、谁能用」（#215）：控制方闸门 + 敌方 ZOC 两档（海运不可抵消、
## 港口补给抵消后恢复），判据全在 L1 `ports.gd`，L3 只把事实表与 viewpoint 传进去。
static func _merged_port_usage_cases(expect: Callable) -> void:
	var opened := Setup.open_merged("ttw-crimea", "september", 4321)
	expect.call(opened.ok, "港口可用性：ttw-crimea/september 可开局")
	if not opened.ok:
		return
	var g: Dictionary = opened.value
	var axis_rows: Array = MergedMovement.state_view(g, "axis").get("ports", []) as Array
	var soviet_rows: Array = MergedMovement.state_view(g, "soviet").get("ports", []) as Array
	expect.call(axis_rows.size() == 18 and soviet_rows.size() == 18,
		"港口可用性：双方视角的港口台账同集（%d / %d）" % [axis_rows.size(), soviet_rows.size()])
	var axis_mine := 0
	var axis_usable := 0
	var shutdown_rows: Array = []
	for raw: Variant in axis_rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if bool(row.get("mine", false)):
			axis_mine += 1
		if bool(row.get("usable", false)):
			axis_usable += 1
		if bool(row.get("shutdown", false)):
			shutdown_rows.append(row)
	expect.call(axis_mine == 18 and axis_usable > 0,
		"港口可用性：1943-09 开局 18 港全归轴心方（mine %d、可用 %d）" % [axis_mine, axis_usable])
	# 关停档：原始敌方 ZOC 未抵消 → 港口关停、海运与港口补给两档都为 0。
	var shutdown_ok := true
	for raw_row: Variant in shutdown_rows:
		var r: Dictionary = raw_row
		if not (bool(r.get("enemyZoc", false)) and not bool(r.get("zocNegated", false)) \
				and float(r.get("sealiftT", 0.0)) <= 0.0 and float(r.get("portSupplyT", 0.0)) <= 0.0 \
				and not bool(r.get("usable", false)) and str(r.get("usageReason", "")) == "naval:19.0a"):
			shutdown_ok = false
	expect.call(shutdown_ok,
		"港口可用性：敌方 ZOC 未抵消的港口关停且两档容量归零（关停格 %d）" % shutdown_rows.size())
	var soviet_mine := 0
	var soviet_usable := 0
	var owner_reason := 0
	for raw_s: Variant in soviet_rows:
		if not raw_s is Dictionary:
			continue
		var rs: Dictionary = raw_s
		if bool(rs.get("mine", false)):
			soviet_mine += 1
		if bool(rs.get("usable", false)):
			soviet_usable += 1
		if str(rs.get("usageReason", "")) == "link:port-owner":
			owner_reason += 1
	expect.call(soviet_mine == 0 and soviet_usable == 0 and owner_reason == 18,
		"港口可用性：苏军视角 18 港全非本方控制、全不可用（mine %d / 可用 %d / 拒因 %d）" % [
			soviet_mine, soviet_usable, owner_reason])
	# 批量口径自洽：`ports_of(game, side, facts)` 与 `state_view().ports` 逐格同值（防两处漂移）。
	var neighbors: Dictionary = MergedMovement._board_neighbors(g)
	var direct: Array = MergedPorts.ports_of(g, "axis",
		MergedPorts.zoc_facts(MergedMovement.state_view(g, "axis").units, "axis", neighbors))
	var drift := 0
	var by_hex := {}
	for raw_d: Variant in direct:
		if raw_d is Dictionary:
			by_hex[str((raw_d as Dictionary).get("hex", ""))] = raw_d
	for raw_v: Variant in axis_rows:
		if not raw_v is Dictionary:
			continue
		var rv: Dictionary = raw_v
		var other: Variant = by_hex.get(str(rv.get("hex", "")))
		if not other is Dictionary:
			drift += 1
			continue
		for key: String in ["control", "capacityT", "sealiftT", "portSupplyT", "usable", "shutdown"]:
			if str(rv.get(key, "")) != str((other as Dictionary).get(key, "")):
				drift += 1
				break
	expect.call(drift == 0, "港口可用性：批量取表与视图逐格同值（漂移 %d）" % drift)
	# 注入未抵消：把一名苏军可攻击战斗单位放到某港相邻格 → 该港关停、两档归零。
	var units: Dictionary = g.get("units", {}) if g.get("units") is Dictionary else {}
	var avatar: Dictionary = MergedMovement.state_view(g, "axis")
	var pick := ""
	var near := ""
	var axis_combat_hexes := {}
	for raw_u: Variant in (avatar.get("units", {}) as Dictionary).keys():
		var au: Dictionary = (avatar.get("units") as Dictionary)[raw_u]
		if str(au.get("side", "")) == "axis" and bool(au.get("combat", false)) \
				and str(au.get("hex", "")) != "":
			axis_combat_hexes[str(au.get("hex", ""))] = true
	for raw_p: Variant in axis_rows:
		if not raw_p is Dictionary:
			continue
		var rp: Dictionary = raw_p
		if not bool(rp.get("usable", false)) or bool(rp.get("zocNegated", false)):
			continue
		var cand: Array = neighbors.get(str(rp.get("hex", "")), []) \
			if neighbors.get(str(rp.get("hex", ""))) is Array else []
		# 邻格必须没有本方战斗单位：否则注入苏军后该港被抵消，断言就不是「未抵消关停」。
		var empty_near := ""
		for raw_n: Variant in cand:
			if not axis_combat_hexes.has(str(raw_n)):
				empty_near = str(raw_n)
				break
		if empty_near == "":
			continue
		pick = str(rp.get("hex", ""))
		near = empty_near
		break
	var soviet_mover := ""
	var axis_holder := ""
	if pick != "":
		for raw_id: Variant in (avatar.get("units", {}) as Dictionary).keys():
			var pu: Dictionary = (avatar.get("units") as Dictionary)[raw_id]
			var hex := str(pu.get("hex", ""))
			if hex == "" or not bool(pu.get("combat", false)):
				continue
			if str(pu.get("side", "")) == "soviet" and bool(pu.get("attackCapable", false)) \
					and soviet_mover == "":
				soviet_mover = str(raw_id)
			elif str(pu.get("side", "")) == "axis" and hex != pick and axis_holder == "":
				axis_holder = str(raw_id)
	expect.call(pick != "" and soviet_mover != "",
		"港口可用性：找到可注入的港格与苏军可攻击单位（%s / %s）" % [pick, soviet_mover])
	if pick == "" or soviet_mover == "":
		return
	(units[soviet_mover] as Dictionary)["hex"] = near
	(units[soviet_mover] as Dictionary)["mode"] = "combat"
	(units[soviet_mover] as Dictionary)["fueled"] = true
	(units[soviet_mover] as Dictionary)["fueledPhase"] = str(g.get("cursor", {}).get("phase", ""))
	g["units"] = units
	var raw_shut := _port_row_of(g, "axis", pick)
	expect.call(bool(raw_shut.get("enemyZoc", false)) and not bool(raw_shut.get("zocNegated", false)) \
		and bool(raw_shut.get("shutdown", false)) and float(raw_shut.get("sealiftT", 0.0)) <= 0.0 \
		and float(raw_shut.get("portSupplyT", 0.0)) <= 0.0 and not bool(raw_shut.get("usable", false)),
		"港口可用性：注入敌 ZOC 未抵消后该港关停、两档归零（%s）" % pick)
	if axis_holder == "":
		return
	# 抵消：格内放一名本方战斗单位 → 关停解除、海运仍 0、港口补给按折档容量恢复。
	(units[axis_holder] as Dictionary)["hex"] = pick
	(units[axis_holder] as Dictionary)["mode"] = "combat"
	(units[axis_holder] as Dictionary)["fueled"] = true
	(units[axis_holder] as Dictionary)["fueledPhase"] = str(g.get("cursor", {}).get("phase", ""))
	g["units"] = units
	var raw_neg := _port_row_of(g, "axis", pick)
	var capacity := float(raw_neg.get("capacityT", 0.0))
	expect.call(bool(raw_neg.get("enemyZoc", false)) and bool(raw_neg.get("zocNegated", false)) \
		and not bool(raw_neg.get("shutdown", false)) \
		and float(raw_neg.get("sealiftT", 0.0)) <= 0.0 \
		and is_equal_approx(float(raw_neg.get("portSupplyT", 0.0)), capacity),
		"港口可用性：抵消后海运仍为 0、港口补给恢复满档（%s cap=%.1f lift=%.1f sup=%.1f）" % [
			pick, capacity, float(raw_neg.get("sealiftT", 0.0)), float(raw_neg.get("portSupplyT", 0.0))])


static func _port_row_of(game: Dictionary, side: String, hex: String) -> Dictionary:
	for raw: Variant in (MergedMovement.state_view(game, side).get("ports", []) as Array):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex:
			return raw
	return {}


static func _merged_formation_fuel_cases(expect: Callable) -> void:
	var opened := Setup.open_merged("tfb-ttw", "september", 4321)
	expect.call(opened.ok, "合并编队油：tfb-ttw/september 可开局")
	if not opened.ok:
		return
	var g: Dictionary = opened.value
	var to_move := MergedMovement.complete_phase(g, "soviet")
	expect.call(to_move.ok and str(g.cursor.get("phase", "")) == "movement",
		"合并编队油：增援阶段收口推进到移动阶段")
	if not to_move.ok or str(g.cursor.get("phase", "")) != "movement":
		return
	var view := MergedMovement.state_view(g, "soviet")
	# 编队键的覆盖：凡带 5.0a 军级归一的苏军件，都必须同时拿到编队键（否则既不独立、又无编队可订阅）。
	var groups := {}
	var form_only := 0
	for raw_unit: Variant in (view.units as Dictionary).keys():
		var unit: Dictionary = (view.units as Dictionary)[raw_unit]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("hex", "")) == "":
			continue
		if not bool(unit.get("combat", true)):
			continue
		var form := str(unit.get("formation", ""))
		var label := str(unit.get("formationLabel", ""))
		if form != "" and label == "":
			form_only += 1
		if label == "":
			continue
		var rows: Array = groups.get(label, [])
		rows.append(str(raw_unit))
		groups[label] = rows
	var multi := 0
	for key: Variant in groups.keys():
		if (groups[key] as Array).size() >= 2:
			multi += 1
	expect.call(form_only == 0 and groups.size() > 15 and multi > 15,
		"合并编队油：编队键覆盖印面与军级归一（%d 支编队、%d 支可整队订阅、无键件 %d）" % [
			groups.size(), multi, form_only])
	var pick := ""
	var pick_size := 0
	var buy_pick := ""
	var buy_size := 0
	var buy_sources: Array = []
	var buy_env := MergedFuel.environment(g, view, "soviet")
	for key: Variant in groups.keys():
		var size := (groups[key] as Array).size()
		if size > pick_size:
			pick_size = size
			pick = str(key)
		var cand := MergedFuel.formation_buy_pending_with(buy_env, g, view, "soviet", str(key))
		if not cand.ok:
			continue
		var cand_sources: Array = cand.value.get("sources", [])
		if cand_sources.is_empty():
			continue
		if size > buy_size:
			buy_size = size
			buy_pick = str(key)
			buy_sources = cand_sources
	expect.call(pick != "" and pick_size >= 4,
		"合并编队油：最大编队 %s 有 %d 件" % [pick, pick_size])
	# 同源是硬条件（12.6f/13.7a）：大编队常分散在多格，取交集后可能一站都剩不下，
	# 因此直抽用例取「有同源来源的最大编队」，而不是无条件下拿最大那支。
	expect.call(buy_pick != "",
		"合并编队油：至少一支编队能整队从同一补给站取油（最大可买 %s %d 件、%d 站）" % [
			buy_pick, buy_size, buy_sources.size()])
	if pick == "" or buy_pick == "":
		return
	var members := MergedFuel.formation_members(view, "soviet", pick)
	expect.call(members.size() == pick_size,
		"合并编队油：`formation_members` 与视图编队分组同口径（%d 件）" % members.size())

	var pending := MergedFuel.formation_buy_pending(g, view, "soviet", buy_pick)
	var pend_sources: Array = pending.value.get("sources", []) if pending.ok else []
	expect.call(pending.ok and int(pending.value.get("tokens", 0)) == 4 and pend_sources.size() > 0,
		"合并编队油：待付款按 1 SP=4T 报出同源补给站 %d 个（%s）" % [pend_sources.size(),
			str(pending.get("errorCode", "ok"))])
	if not pending.ok or pend_sources.is_empty():
		return
	pick = buy_pick
	members = MergedFuel.formation_members(view, "soviet", pick)
	var source_id := str((pend_sources[0] as Dictionary).get("id", ""))
	var tokens_before := int((pend_sources[0] as Dictionary).get("tokens", 0))
	var bought := MergedMovement.apply_action(g, "soviet",
		{"type": "fuel-formation", "formation": pick, "source": source_id})
	var after := MergedMovement.state_view(g, "soviet")
	var fueled_all := true
	for raw_member: Variant in members:
		if not (after.units as Dictionary).has(str(raw_member)):
			fueled_all = false
			continue
		var member: Dictionary = (after.units as Dictionary)[str(raw_member)]
		if member.get("fueled") != true or str(member.get("fueledPhase", "")) != "":
			fueled_all = false
	var markers: Array = g.get("formationFuel", []) if g.get("formationFuel") is Array else []
	expect.call(bought.ok and int(bought.value.get("tokens", 0)) == 4
		and int((g.get("dumps", {}) as Dictionary).get(source_id, {}).get("tokens", -1)) == tokens_before - 4
		and markers.size() == 1 and fueled_all,
		"合并编队油：直抽同源扣 4T（%d→%d）、整队标 fueled 且无阶段戳（延续到清理阶段末）并记一条编队标记"
			% [tokens_before, int((g.get("dumps", {}) as Dictionary).get(source_id, {})
				.get("tokens", -1))])
	var again := MergedMovement.apply_action(g, "soviet",
		{"type": "fuel-formation", "formation": pick, "source": source_id})
	expect.call(not again.ok and str(again.get("errorCode", "")) == "link:fuel-formation-active",
		"合并编队油：同一编队本阶段不能重复买（%s）" % str(again.get("errorCode", "ok")))
	var unknown := MergedFuel.formation_buy_pending(g, after, "soviet", "NO.SUCH.FMT")
	expect.call(str(unknown.get("errorCode", "")) == "link:fuel-formation-members",
		"合并编队油：不存在的编队回绝（%s）" % str(unknown.get("errorCode", "ok")))
	var empty := MergedFuel.formation_buy_pending(g, after, "soviet", "")
	expect.call(str(empty.get("errorCode", "")) == "link:fuel-formation",
		"合并编队油：未选编队回绝（%s）" % str(empty.get("errorCode", "ok")))
	var other := ""
	for key: Variant in groups.keys():
		if str(key) != pick:
			other = str(key)
			break
	# 未订阅的编队不给来源：必须按 `link:fuel-source` 回绝（不能靠「已订阅」这条先命中）。
	var no_source := MergedMovement.apply_action(g, "soviet",
		{"type": "fuel-formation", "formation": other})
	expect.call(other != "" and str(no_source.get("errorCode", "")) == "link:fuel-source",
		"合并编队油：未订阅编队不给来源按缺来源回绝（%s → %s）" % [other,
			str(no_source.get("errorCode", "ok"))])

	# 第二条同源路径：由一支司令部把某一站的油中继投给整支编队——付款仍是 1 SP=4T
	# （12.5c-A 的 `fuelCost(..., FORMATION)` 无条件 spend(1 SP)，作品层 buy_formation_fuel 同口径）。
	var view_hq := MergedMovement.state_view(g, "soviet")
	var scan_env := MergedFuel.environment(g, view_hq, "soviet")
	var hq_id := ""
	var relay_pick := ""
	var relay_source := ""
	var relay_members := 0
	for key: Variant in groups.keys():
		if str(key) == pick:
			continue
		var cand_pend := MergedFuel.formation_buy_pending_with(scan_env, g, view_hq, "soviet", str(key))
		if not cand_pend.ok:
			continue
		for raw_row: Variant in (cand_pend.value.get("headquarters", []) as Array):
			var row: Dictionary = raw_row
			var srcs: Array = row.get("sources", [])
			if srcs.is_empty():
				continue
			hq_id = str(row.get("headquartersId", ""))
			relay_source = str((srcs[0] as Dictionary).get("id", ""))
			relay_pick = str(key)
			relay_members = (cand_pend.value.get("members", []) as Array).size()
			break
		if hq_id != "":
			break
	expect.call(hq_id != "" and relay_pick != "",
		"合并编队油：有一支司令部能把整支 %s（%d 件）从其可抽的站投出去（%s ← %s）" % [relay_pick,
			relay_members, relay_source, hq_id])
	if hq_id == "":
		return
	# 中继路径不带来源：仍按缺来源回绝（HQ 不替代付款）。
	var relay_no_source := MergedMovement.apply_action(g, "soviet",
		{"type": "fuel-formation", "formation": relay_pick, "headquartersId": hq_id})
	expect.call(str(relay_no_source.get("errorCode", "")) == "link:fuel-source",
		"合并编队油：司令部中继也必须指定付款站（%s）" % str(relay_no_source.get("errorCode", "ok")))
	var relay_before := int((g.get("dumps", {}) as Dictionary).get(relay_source, {})
		.get("tokens", 0))
	var via_hq := MergedMovement.apply_action(g, "soviet",
		{"type": "fuel-formation", "formation": relay_pick, "headquartersId": hq_id,
			"source": relay_source})
	expect.call(via_hq.ok and int(via_hq.value.get("tokens", -1)) == 4
		and int((g.get("dumps", {}) as Dictionary).get(relay_source, {}).get("tokens", -1))
			== relay_before - 4,
		"合并编队油：司令部中继投送照付 4T（%d→%d）且整队订阅" % [relay_before,
			int((g.get("dumps", {}) as Dictionary).get(relay_source, {}).get("tokens", -1))])
	# 同一司令部再订阅第二支编队：必须再付一笔 4T（HQ 的 4T 不能免费覆盖多个编队）。
	var second_pick := ""
	var second_source := ""
	for key: Variant in groups.keys():
		if str(key) == pick or str(key) == relay_pick:
			continue
		var cand2 := MergedFuel.formation_buy_pending_with(scan_env, g, view_hq, "soviet", str(key))
		if not cand2.ok:
			continue
		for raw_row: Variant in (cand2.value.get("headquarters", []) as Array):
			var row: Dictionary = raw_row
			if str(row.get("headquartersId", "")) != hq_id:
				continue
			var srcs2: Array = row.get("sources", [])
			if srcs2.is_empty():
				continue
			second_pick = str(key)
			second_source = str((srcs2[0] as Dictionary).get("id", ""))
			break
		if second_pick != "":
			break
	if second_pick != "":
		var second_before := int((g.get("dumps", {}) as Dictionary).get(second_source, {})
			.get("tokens", 0))
		var second := MergedMovement.apply_action(g, "soviet",
			{"type": "fuel-formation", "formation": second_pick, "headquartersId": hq_id,
				"source": second_source})
		expect.call(second.ok and int(second.value.get("tokens", -1)) == 4
			and int((g.get("dumps", {}) as Dictionary).get(second_source, {}).get("tokens", -1))
				== second_before - 4,
			"合并编队油：同一司令部订阅第二支编队（%s）仍各付 4T（%d→%d）" % [second_pick,
				second_before, int((g.get("dumps", {}) as Dictionary).get(second_source, {})
					.get("tokens", -1))])

	# 名单标注：断油行带编队键，供共享 UI 直接显示「这支件属哪支编队」。
	var rows := MergedMovement.movable_units(g, "soviet")
	var fuel_rows := 0
	var labelled := 0
	for raw_row: Variant in rows:
		var row: Dictionary = raw_row
		if str(row.get("reason", "")) != "link:move-fuel":
			continue
		fuel_rows += 1
		if str(row.get("formation", "")) != "":
			labelled += 1
	expect.call(fuel_rows > 0 and labelled > 0,
		"合并编队油：断油名单逐行标出编队键（%d/%d 行有编队）" % [labelled, fuel_rows])

	# 清理阶段末收回编队油订阅；成员 fueled 一并撤销。
	var steps := 0
	while steps < 14 and str(g.cursor.get("phase", "")) != "cleanup":
		var actor := MergedCampaign.phase_actor(g)
		if actor == "":
			break
		if not MergedMovement.complete_phase(g, actor).ok:
			break
		steps += 1
	var cleanup_actor := MergedCampaign.phase_actor(g)
	var cleaned := MergedMovement.complete_phase(g, cleanup_actor) if cleanup_actor != "" \
		else Result.failure("link:action-actor", "无行动方")
	var final := MergedMovement.state_view(g, "soviet")
	var still_fueled := 0
	for raw_member: Variant in members:
		if (final.units as Dictionary).get(str(raw_member), {}).get("fueled") == true:
			still_fueled += 1
	expect.call(cleaned.ok and (g.get("formationFuel", []) as Array).is_empty() and still_fueled == 0,
		"合并编队油：清理阶段末收回编队订阅与 fueled（%s 步、残留 %d 件）" % [str(steps),
			still_fueled])

	# 克里米亚开局与第三冬共用编队键口径（其苏军件来自第三冬初设注记）。
	var crimea := Setup.open_merged("ttw-crimea", "september", 4321)
	expect.call(crimea.ok, "合并编队油：ttw-crimea/september 可开局")
	if crimea.ok:
		var cg: Dictionary = crimea.value
		var cview := MergedMovement.state_view(cg, "soviet")
		var cgroups := {}
		for raw_unit: Variant in (cview.units as Dictionary).keys():
			var unit: Dictionary = (cview.units as Dictionary)[raw_unit]
			if str(unit.get("side", "")) != "soviet" or str(unit.get("formationLabel", "")) == "":
				continue
			var rows_c: Array = cgroups.get(str(unit.get("formationLabel", "")), [])
			rows_c.append(str(raw_unit))
			cgroups[str(unit.get("formationLabel", ""))] = rows_c
		var c_pick := ""
		var c_size := 0
		for key: Variant in cgroups.keys():
			var size := (cgroups[key] as Array).size()
			if size > c_size:
				c_size = size
				c_pick = str(key)
		var c_pend := MergedFuel.formation_buy_pending(cg, cview, "soviet", c_pick) if c_pick != "" \
			else Result.failure("link:fuel-formation", "无编队")
		expect.call(cgroups.size() > 15 and c_size >= 4
			and str(c_pend.get("errorCode", "")) in ["ok", "link:fuel-window"],
			"合并编队油：克里米亚苏军 %d 支编队、最大 %s %d 件（待付款 %s）" % [cgroups.size(), c_pick,
				c_size, str(c_pend.get("errorCode", "ok"))])


static func _merged_id_by_ref(g: Dictionary, ref: String) -> String:
	var rows: Variant = (g.unitsByRef as Dictionary).get(ref, [])
	if rows is Array and not (rows as Array).is_empty():
		return str((rows as Array)[0])
	return ""


static func _merged_projection_cases(expect: Callable) -> void:
	var linked_source := FileAccess.get_file_as_string("res://scripts/view/linked_match.gd")
	expect.call(not linked_source.is_empty()
		and linked_source.contains("series_l2_ui/series_l2_panel.gd")
		and linked_source.contains("_ensure_l2_panel")
		and linked_source.contains("toggle-l2"),
		"联动对局视图在通用壳宿主里挂 L2 共享专规面板，并用顶栏「专规」页签开关")
	var cases := [
		{"map": "tfb-ttw", "opening": "september"},
		{"map": "tfb-ttw", "opening": "january"},
		{"map": "ttw-crimea", "opening": "september"},
	]
	for raw: Variant in cases:
		var spec: Dictionary = raw
		var tail := "%s/%s" % [str(spec.map), str(spec.opening)]
		var opened := Setup.open_merged(str(spec.map), str(spec.opening), 4321)
		expect.call(opened.ok, "%s 投影前置：合并开场可装配" % tail)
		if not opened.ok:
			continue
		var g: Dictionary = opened.value
		var units_before := (g.units as Dictionary).size()
		var aircraft_before := (g.aircraft as Dictionary).size()
		var markers_before := (g.markers as Array).size()
		var log_before := (g.historyLog as Array).size()
		var arrivals_before := (g.arrivalLog as Dictionary).size()
		var view := MergedProjection.project(g)
		var checked := MergedProjection.validate(view)
		expect.call(checked.ok, "%s 投影通过 L2 视图契约校验：%s" % [tail, str(checked.get("errors", []))])
		expect.call(str(view.workId) == "linked-campaigns"
			and str(view.header.campaignId) == str(g.campaignId)
			and str(view.common.date) == str(g.date) and int(view.common.turn) == int(g.turn)
			and str(view.common.phase) == "reinforcement" and str(view.common.actor) == "soviet"
			and str(view.header.phaseLabel) == "增援"
			and str(view.header.actorLabel) == "苏军"
			and str(view.header.firstSide) == "soviet" and str(view.header.end) == str((g.turnDates as Array)[-1])
			and int(view.header.turns) == (g.turnDates as Array).size(),
			"%s 投影头字段（战役标识/回合/日期/阶段与行动方中文标签）与运行层一致" % tail)

		var stack_units := 0
		var stack_air := 0
		var stack_markers := 0
		var bad_hex := 0
		var seen := {}
		var board_hexes: Dictionary = g.board.hexes
		for raw_stack: Variant in view.stacks:
			var stack: Dictionary = raw_stack
			var hex := str(stack.hex)
			if seen.has(hex) or not board_hexes.has(hex) or not bool((board_hexes[hex] as Dictionary).on_map):
				bad_hex += 1
			seen[hex] = true
			stack_units += (stack.units as Array).size()
			stack_air += (stack.air as Array).size()
			stack_markers += (stack.markers as Array).size()
		expect.call(bad_hex == 0 and seen.size() == (view.stacks as Array).size()
			and stack_units == int(g.placedUnitCount) and stack_air == aircraft_before
			and stack_markers == markers_before,
			"%s 投影堆叠：%d 格无重复且格号在封版地图内，地面 %d/飞机 %d/标记 %d 与运行层同数"
				% [tail, seen.size(), stack_units, stack_air, stack_markers])
		expect.call(seen.size() == (view.common.stacks as Array).size(),
			"%s 公共字段 stacks 与投影 stacks 同源同数" % tail)

		var pending: Array = MergedCampaign.arrival_blocks(g)
		var pending_entries := 0
		for raw_block: Variant in pending:
			pending_entries += ((raw_block as Dictionary).entries as Array).size()
		expect.call(int(view.arrivals.blocks.size()) == pending.size()
			and int(view.arrivals.entries) == pending_entries and bool(view.arrivals.active)
			and str(view.arrivals.side) == "soviet" and str(view.arrivals.sideLabel) == "苏军",
			"%s 到达待办投影与运行层增援闸门同表：%d 块 / %d 条目"
				% [tail, pending.size(), pending_entries])

		var groups: Array = (g.groups as Array).duplicate()
		groups.sort()
		var weather_keys: Array = (view.weather as Dictionary).keys()
		weather_keys.sort()
		expect.call(weather_keys == groups,
			"%s 双组天气按地图组全部投影（%s）" % [tail, str(weather_keys)])
		for raw_group: Variant in weather_keys:
			var row: Dictionary = view.weather[raw_group]
			expect.call(str(row.get("ground", "")) == str((g.weatherByGroup[raw_group] as Dictionary).get("ground", ""))
				and str(row.get("flight", "")) == str((g.weatherByGroup[raw_group] as Dictionary).get("flight", ""))
				and str(row.get("groundLabel", "")) != "" and str(row.get("flightLabel", "")) != "",
				"%s 地图组 %s 天气与标签一致" % [tail, str(raw_group)])

		var enabled_modules: Array = []
		var missing_content: Array = []
		for module_id: String in L2Contract.MODULE_ORDER:
			if not L2Contract.module_enabled(view, module_id):
				continue
			enabled_modules.append(module_id)
			if not L2Panel.module_has_content(module_id, L2Contract.module_model(view, module_id)):
				missing_content.append(module_id)
		expect.call(enabled_modules == ["logistics", "offmap_air", "weather_victory", "reserve_box"]
			and missing_content.is_empty(),
			"%s L2 专规模块只开有数据的四项（后勤/离图空军/天气与胜利/预备队盒）且都有内容" % tail)
		var w_rows: Array = view.modules.weather_victory.weather.get("rows", [])
		var wv_bands: Array = view.modules.weather_victory.victory.get("bands", [])
		var active_bands := 0
		for raw_band: Variant in wv_bands:
			if raw_band is Dictionary and bool((raw_band as Dictionary).get("active", false)):
				active_bands += 1
		var ledger: Dictionary = g.get("vpLedger", {}) if g.get("vpLedger") is Dictionary else {}
		var base_vp := int(ledger.get("score", 0))
		var expected_score := base_vp + int(ledger.get("sevastopolVP", 0))
		expect.call(w_rows.size() == groups.size() + 1 and str((w_rows[-1] as Dictionary).label) == "回合"
			and wv_bands.size() == 3 and active_bands == 1
			and str(view.modules.weather_victory.victory.scoreText) == "%d VP" % expected_score
			and str((view.modules.weather_victory.victory.rows[0] as Dictionary).value) == "%d VP" % base_vp,
			"%s 天气与胜利模块：双组天气+回合行、当前比分 %d VP 与 5.0a 台账一致、三档仅一亮档"
				% [tail, expected_score])
		var reserve_boxes: Array = view.modules.reserve_box.boxes
		var reserve_items := 0
		for raw_box: Variant in reserve_boxes:
			if raw_box is Dictionary and (raw_box as Dictionary).get("items") is Array:
				reserve_items += ((raw_box as Dictionary).get("items") as Array).size()
		var rvgk_items := 0
		for raw_rows: Variant in (g.rvgkBoxes as Dictionary).values():
			if raw_rows is Array:
				rvgk_items += (raw_rows as Array).size()
		var tfb_expected := 0
		var tfb_boxes: Variant = g.get("tfbRvgkBoxes", {})
		if tfb_boxes is Dictionary:
			for key: String in ["ready", "rebuilding", "ready_trucks", "rebuilding_trucks"]:
				var tfb_rows: Variant = (tfb_boxes as Dictionary).get(key, [])
				if tfb_rows is Array:
					tfb_expected += (tfb_rows as Array).size()
		expect.call(reserve_boxes.size() == (2 if tfb_expected == 0 else 3)
			and reserve_items == rvgk_items + tfb_expected,
			"%s 预备队盒模块：TTW RVGK 两盒 + TFB 盒共 %d 枚与运行层盒内账一致" % [tail, reserve_items])
		var air_boxes: Array = view.modules.offmap_air.boxes
		var air_count := 0
		for raw_box: Variant in air_boxes:
			if raw_box is Dictionary and (raw_box as Dictionary).get("counters") is Array:
				air_count += ((raw_box as Dictionary).get("counters") as Array).size()
		expect.call(air_boxes.size() == 2 and air_count == (g.airPool as Array).size(),
			"%s 离图空军模块：双方机池共 %d 架与 airPool 同数" % [tail, air_count])
		var dump_tokens := {"axis": 0, "soviet": 0}
		var dump_sites := {"axis": 0, "soviet": 0}
		for raw_dump: Variant in (g.dumps as Dictionary).values():
			if not raw_dump is Dictionary or str((raw_dump as Dictionary).get("location", "")) != "on-map":
				continue
			var dump_side := str((raw_dump as Dictionary).get("side", ""))
			if dump_tokens.has(dump_side):
				dump_tokens[dump_side] = int(dump_tokens[dump_side]) + int((raw_dump as Dictionary).get("tokens", 0))
				dump_sites[dump_side] = int(dump_sites[dump_side]) + 1
		var logistics_counters: Array = view.modules.logistics.counters
		expect.call(logistics_counters.size() == 2
			and str((logistics_counters[0] as Dictionary).value) \
				== "%dT / %d 处" % [int(dump_tokens["axis"]), int(dump_sites["axis"])]
			and str((logistics_counters[1] as Dictionary).value) \
				== "%dT / %d 处" % [int(dump_tokens["soviet"]), int(dump_sites["soviet"])],
			"%s 后勤盘点模块：双方盘面补给吨数与处数同 dumps 账一致" % tail)
		var panel: Control = L2Panel.new()
		panel.set_l2({}, view)
		var panel_texts: Array = []
		_collect_label_texts(panel, panel_texts)
		expect.call(panel_texts.has("天气与胜利") and panel_texts.has("预备队盒")
			and panel_texts.has("图外空军") and panel_texts.has("后勤盘点")
			and not panel_texts.has("阵线姿态") and not panel_texts.has("补员窗口"),
			"%s L2 共享面板按视图渲染四个有数据的模块，未接模块不出现空段" % tail)
		panel.free()
		var ended := g.duplicate(false)
		ended["outcome"] = {"status": "scored", "components": {
			"thirdWinter": {"status": "scored", "vp": expected_score, "winner": "soviet",
				"label": "苏军战术胜利"}}}
		var ended_view := MergedProjection.project(ended)
		var ended_labels: Array = []
		for raw_row: Variant in ended_view.modules.weather_victory.victory.rows:
			ended_labels.append(str((raw_row as Dictionary).get("label", "")))
		expect.call(ended_labels.has("第三个冬天") and not ended_labels.has("thirdWinter"),
			"%s 终局分栏：第三冬组件用中文标题「第三个冬天」，不下发内部键 thirdWinter" % tail)

		var rvgk_count := 0
		for raw_box: Variant in (view.boxes.rvgk as Dictionary).keys():
			rvgk_count += int(view.boxes.rvgk[raw_box])
		expect.call(rvgk_count == int(g.boxedUnitCount) and int(view.boxes.airPool) == (g.airPool as Array).size(),
			"%s 盒内计数与运行层一致（RVGK %d / 机池 %d）" % [tail, rvgk_count, int(view.boxes.airPool)])
		expect.call(int(view.control.tracked) == (g.hexControl as Dictionary).size()
			and int(view.control.bySide.soviet) + int(view.control.bySide.axis)
				+ int(view.control.bySide.other) == int(view.control.tracked),
			"%s 控制统计与初始控制格数一致（%d 格）" % [tail, int(view.control.tracked)])
		var orphans: Dictionary = view.boxes.orphans
		expect.call(int(orphans.get("units", -1)) == 0 and int(orphans.get("air", -1)) == 0
			and int(orphans.get("markers", -1)) == 0,
			"%s 投影无越界条目：判为在盘却不在封版地图格内的算子/飞机/标记计数全为 0" % tail)
		expect.call((g.units as Dictionary).size() == units_before
			and (g.aircraft as Dictionary).size() == aircraft_before
			and (g.markers as Array).size() == markers_before
			and (g.historyLog as Array).size() == log_before
			and (g.arrivalLog as Dictionary).size() == arrivals_before
			and str(g.phase) == "reinforcement" and int(g.turn) == 1,
			"%s 投影只读：不增删算子/标记/日志/到达账本，也不动阶段游标" % tail)

		var restarted := Setup.open_merged(str(spec.map), str(spec.opening), 4321)
		expect.call(restarted.ok, "%s 反应阶段前置：合并开场可装配" % tail)
		if not restarted.ok:
			continue
		var started: Dictionary = restarted.value
		var guard := 0
		while str(started.phase) != "reaction" and guard < 6:
			var stepped := MergedCampaign.end_phase(started, str(started.actor))
			if not stepped.ok:
				break
			guard += 1
		var reacted := MergedProjection.project(started)
		expect.call(str(started.phase) == "reaction" and str(reacted.common.actor) == "axis"
			and str(reacted.header.actorLabel) == "德军" and str(reacted.header.phaseLabel) == "反应"
			and (reacted.arrivals.blocks as Array).is_empty() and not bool(reacted.arrivals.active)
			and int(reacted.arrivals.entries) == 0,
			"%s 反应阶段投影按 §7.0 交给非行动方（德军），到达待办在非增援阶段为空" % tail)


static func _collect_label_texts(node: Node, out: Array) -> void:
	if node is Label and (node as Label).text != "":
		out.append((node as Label).text)
	for child: Node in node.get_children():
		_collect_label_texts(child, out)


static func _crimea_06_contract(state: Dictionary, expect: Callable) -> void:
	var opening: Dictionary = state.opening
	expect.call(str(opening.get("scenarioId", "")) == "06-sword-of-damocles"
		and int(opening.get("turns", 0)) == 27 and str(opening.get("end", "")) == "1944-04-26"
		and str(opening.get("firstSide", "")) == "soviet",
		"1 月联动设置索引登记 06 达摩克利斯之剑的回合跨度、终局日期与先手")
	var od: Dictionary = state.openingData
	var blocks := 0
	for raw_date: Variant in od.arrivalsByDate:
		blocks += (od.arrivalsByDate[raw_date] as Array).size()
	var setup: Dictionary = od.setup
	expect.call(setup.units.size() == 1068 and setup.air.size() == 120 and setup.markers.size() == 257
		and od.transfers.size() == 7 and blocks == 141 and od.turnDates.size() == 27,
		"1 月合并初设 1,068 地面 / 120 飞机 / 141 增援块 / 7 转隶 / 27 回合齐备")
	var placed := 0
	for raw_unit: Variant in setup.units:
		var unit: Dictionary = raw_unit
		if str(unit.get("worldHex", "")) != "" or str(unit.get("worldAnchor", "")) != "":
			placed += 1
	expect.call(placed == setup.units.size(), "1 月合并初设地面单位均投影到封版格号")
	expect.call(int(od.objectives.terminal.get("turn", 0)) == 27
		and od.objectives.terminal.bands.size() == 3 and od.objectives.vpSources.size() == 14,
		"06 终局按 27 回合三档与 14 条 VP 来源结算")
	var standalone := CrimeaOpening.prepare("06-sword-of-damocles", 7)
	expect.call(not standalone.ok and str(standalone.get("errorCode", "")) == "crimea:linked-scenario",
		"06 独立入口按 linkedOnly 拒绝并提示使用 1 月联动设置")
	var catalog_read := JsonFile.read("res://data/catalog/works.json")
	expect.call(catalog_read.ok, "作品目录可读")
	if catalog_read.ok:
		var crimea_entry: Dictionary = {}
		for raw_work: Variant in (catalog_read.value.document.works as Array):
			if str((raw_work as Dictionary).get("workId", "")) == "crimea":
				crimea_entry = raw_work
		var entry: Dictionary = {}
		for raw_scenario: Variant in (crimea_entry.get("scenarios", []) as Array):
			if str((raw_scenario as Dictionary).get("scenarioId", "")) == "06-sword-of-damocles":
				entry = raw_scenario
		expect.call(str(entry.get("status", "")) == "locked" and str(entry.get("entry", "")) == ""
			and str(entry.get("scene", "")) == "",
			"06 在作品目录保持锁定且不配置独立入口")


static func _crimea_06_runtime(state: Dictionary, expect: Callable) -> void:
	var weather_cb := func(s: Dictionary, d: String) -> Dictionary:
		return Setup.next_weather(s, d)
	var built := JanuaryCampaign.build(state)
	expect.call(built.ok, "06 可由 1 月联动设置装配联动回合状态")
	if not built.ok:
		return
	var game: Dictionary = built.value
	expect.call(game.campaignId == "ttw-crimea/january" and game.scenarioId == "06-sword-of-damocles"
		and game.turn == 1 and game.date == "1944-01-26" and game.activeSide == "soviet"
		and game.firstSide == "soviet" and game.secondSide == "axis",
		"06 首回合从 1944-01-26 开始且苏方先手")
	expect.call(game.units.size() == 1068 and game.aircraft.size() + game.airPool.size() == 120
		and game.markers.size() + game.markerPool.size() == 257,
		"06 合并初设装配 1,068 地面 / 120 飞机 / 257 标记条目")
	expect.call((game.airPool as Array).size() == 117 and game.aircraft.size() == 3
		and game.airPool[0].placement == "any_airbase",
		"06 空军 117 架进任意基地池、3 架落 D8.09")
	expect.call(game.airBases.size() == 86 and game.hedgehogs.size() == 39 and game.railheads.size() == 13
		and game.railheadMarkers.size() == 10 and game.supplyPoints.size() == 51,
		"06 初设空军基地、环形工事、铁路端点与补给点按盘面标记归集")
	expect.call(game.reserveMarkers.soviet == 15 and game.reserveMarkers.axis == 10
		and game.markerHoldings.has("Amphib Assault Planning")
		and game.markerHoldings.has("Coastal Arty Ready")
		and game.holdings.beachhead == "deployed",
		"06 预备队标记计数、两栖/炮击准备与滩头标记状态齐备")
	var rail_printed: Array = []
	for raw: Variant in game.railheads:
		rail_printed.append(str((raw as Dictionary).printed))
	expect.call("F13.29" in rail_printed and "F27.25" in rail_printed and "F48.08" in rail_printed,
		"06 三个苏军铁路端点落在 F13.29 / F27.25 / F48.08")
	expect.call(game.caps.crimeaRailCapT == 2.0 and game.caps.tamanRailCapSP == 2.0
		and game.caps.sovietSeaCapSP == 3.0 and game.caps.axisRailCapSP == 2.0
		and game.caps.axisSeaCapSP == 1.0 and game.caps.sevastopolPortDamage == 4,
		"06 双方铁路/海运容量与塞瓦斯托波尔 4 点港口损伤按 Playbook 落账")
	expect.call(game.fronts.fourthUkrainian.posture == "regrouping"
		and game.fronts.coastal.posture == "offensive" and int(game.fronts.coastal.offensiveTurn) == 1,
		"06 开局第四乌克兰方面军 Regrouping、滨海方面军首回合 Offensive")
	expect.call(game.unitsByRef["Sov 116 UR Bde"].size() == 1
		and game.unitsByRef["Sov 1 Gd UR Fld Engr Bde"].size() == 1
		and game.unitsByRef["Sov 78 UR MG Bde"].size() == 1,
		"06 三个 UR 旅及随行工兵/机枪旅均在合并初设中")
	expect.call(game.turnArrivals.date == state.date
		and (game.turnArrivals.blocks as Array).size() == (state.openingData.arrivalsByDate[state.date] as Array).size()
		and int(game.turnArrivals.entries) == 15,
		"06 首回合到达块按 1 月 26 日增援表挂入待办队列")
	expect.call(game.victoryInputs.thirdWinterVp == 2 and int(game.victory.vp) == 2
		and str(game.victory.winner) == "" and not game.over,
		"06 开局沿用第三冬 5.0 起始净分 2 VP")
	var sevastopol: Array = JanuaryCampaign.sevastopol_world_hexes(game)
	expect.call(sevastopol == ["M80.4", "M81.5"]
		and str(game.hexControl.get("M80.4", "")) == "axis"
		and str(game.hexControl.get("M81.5", "")) == "axis"
		and JanuaryCampaign.sevastopol_control_count(game, {sevastopol[0]: "soviet", sevastopol[1]: "soviet"}) == 2
		and JanuaryCampaign.sevastopol_control_count(game, {sevastopol[0]: "soviet"}) == 1,
		"06 塞瓦斯托波尔两城格按地图库 city_name 派生（M80.4/M81.5）且初设归轴心")
	expect.call(not JanuaryCampaign.roll_allowed(game, "supply")
		and not JanuaryCampaign.roll_allowed(game, "replacement")
		and not Sword.first_turn_roll_allowed(1, "supply") and Sword.first_turn_roll_allowed(2, "supply"),
		"06 双方首回合不得掷补给/补员表，第二回合放行")
	expect.call(game.urStacks.size() == 3
		and game.urStacks["Sov 116 UR Bde"].placed and game.urStacks["Sov 1 Gd UR Bde"].placed
		and game.urStacks["Sov 78 UR Bde"].placed and not game.urStacks["Sov 78 UR Bde"].destroyed,
		"06 三个 UR 堆叠初设即带随行两旅落盘")
	var defend := JanuaryCampaign.ur_stack_defense(game, "Sov 116 UR Bde",
		{"traceViaArmyHqInCommandRange": true, "localHedgehog": 0})
	expect.call(defend.ok and int(defend.value.defenseArDrm) == 1
		and int(defend.value.hedgehogLevel) == 1 and int(defend.value.combatRollDrm) == -1
		and int(defend.value.surpriseDrm) == -1,
		"06 轴心攻击 UR 堆叠同时吃 Regrouping +1 AR 与固有 Level-1 Hedgehog")
	var stacked := JanuaryCampaign.ur_stack_defense(game, "Sov 116 UR Bde",
		{"traceViaArmyHqInCommandRange": false, "localHedgehog": 2})
	expect.call(stacked.ok and int(stacked.value.defenseArDrm) == 0
		and int(stacked.value.hedgehogLevel) == 2 and int(stacked.value.combatRollDrm) == -2,
		"06 无 Regrouping 指挥追溯只享环形工事且总级封顶 2")
	var support := Sword.auxiliary_support({"frontPosture": "regrouping", "inFrontBoundary": true,
		"stationaryTurns": 1, "alreadyPlaced": false, "movedThisTurn": false})
	var support_remove := Sword.auxiliary_support({"frontPosture": "regrouping", "inFrontBoundary": true,
		"stationaryTurns": 2, "alreadyPlaced": true, "movedThisTurn": true})
	var support_off := Sword.auxiliary_support({"frontPosture": "offensive", "inFrontBoundary": true,
		"stationaryTurns": 2, "alreadyPlaced": true, "movedThisTurn": false})
	var support_out := Sword.auxiliary_support({"frontPosture": "regrouping", "inFrontBoundary": false,
		"stationaryTurns": 2, "alreadyPlaced": false, "movedThisTurn": false})
	expect.call(bool(support.place) and not bool(support.remove)
		and bool(support_remove.remove) and bool(support_off.remove) and not bool(support_out.eligible),
		"06 UR 随行旅按方面军姿态/边界/静止一回合放置，移动或转攻势即移除")
	var order := Sword.loss_order(["Sov 116 UR Bde", "Sov 116 UR Fld Engr Bde", "Sov 116 UR MG Bde"])
	expect.call(order == ["Sov 116 UR Fld Engr Bde", "Sov 116 UR MG Bde", "Sov 116 UR Bde"],
		"06 UR 堆叠步损顺序先随行旅、UR 旅最后消灭")
	var breakout := Sword.breakout_returns(3, ["Sov 116 UR Fld Engr Bde", "Sov 116 UR MG Bde"], [2, 6])
	expect.call(breakout.ok and int(breakout.value.returns[0].turn) == 5
		and int(breakout.value.returns[1].turn) == 9
		and not Sword.breakout_returns(3, ["a", "b"], [0, 4]).ok
		and not Sword.breakout_returns(3, ["a", "b"], [2]).ok,
		"06 被消灭 UR 堆叠的两个随行旅各按 1d6 放到未来回合轨")
	var moved := JanuaryCampaign.move_ur_brigade(game, "Sov 116 UR Bde", true)
	expect.call(moved.ok and (moved.value.removed as Array).size() == 2
		and not game.urStacks["Sov 116 UR Bde"].placed
		and str(game.units[game.urStacks["Sov 116 UR Bde"].auxUnitIds[0]].hex) == "",
		"06 UR 旅移动即移除同格工兵/机枪旅")
	var offensive := JanuaryCampaign.set_fourth_ukrainian_posture(game, "offensive")
	expect.call(offensive.ok and (offensive.value.removed as Array).size() == 4
		and not game.urStacks["Sov 1 Gd UR Bde"].placed and not game.urStacks["Sov 78 UR Bde"].placed,
		"06 第四乌克兰方面军转 Offensive 即移除其余 UR 随行旅")
	var no_regroup := JanuaryCampaign.ur_stack_defense(game, "Sov 78 UR Bde",
		{"traceViaArmyHqInCommandRange": true, "localHedgehog": 0})
	expect.call(no_regroup.ok and int(no_regroup.value.defenseArDrm) == 0
		and int(no_regroup.value.hedgehogLevel) == 0,
		"06 转攻势并移除随行旅后 UR 堆叠不再享 Regrouping 或固有 Hedgehog")
	var again_move := JanuaryCampaign.move_ur_brigade(game, "Sov 78 UR Bde", true)
	expect.call(again_move.ok and (again_move.value.removed as Array).is_empty()
		and not game.urStacks["Sov 78 UR Bde"].placed,
		"06 随行旅已移除时再次移动不重复移除")
	var regroup := JanuaryCampaign.set_fourth_ukrainian_posture(game, "regrouping")
	expect.call(regroup.ok and not game.urStacks["Sov 1 Gd UR Bde"].placed
		and int(game.urStacks["Sov 1 Gd UR Bde"].stationaryTurns) == 0,
		"06 方面军转回 Regrouping 须重新静止一回合才放回随行旅")
	if regroup.ok:
		var refreshed := JanuaryCampaign.refresh_ur_support(game)
		expect.call(not game.urStacks["Sov 116 UR Bde"].placed
			and game.urStacks["Sov 1 Gd UR Bde"].placed and not game.urStacks["Sov 78 UR Bde"].placed
			and (refreshed.placed as Array).size() == 1 and (refreshed.removed as Array).is_empty(),
			"06 姿态转回后静止堆叠补回随行旅，本回合移动过的 UR 旅仍留空")

	# 回合推进：先手→后手→下一回合天气/日期/到达；静止一回合后随行旅回位。
	var loop := JanuaryCampaign.build(state)
	if loop.ok:
		var cur: Dictionary = loop.value
		JanuaryCampaign.move_ur_brigade(cur, "Sov 78 UR Bde", true)
		var first_end := JanuaryCampaign.end_player_turn(cur)
		expect.call(first_end.ok and str(first_end.value.activeSide) == "axis"
			and int(first_end.value.turn) == 1, "06 苏方回合结束后轮到轴心方且回合号不变")
		var weather_out := JanuaryCampaign.end_player_turn(cur, weather_cb)
		expect.call(weather_out.ok and int(weather_out.value.turn) == 2
			and str(weather_out.value.date) == "1944-01-29"
			and str(weather_out.value.activeSide) == "soviet"
			and not (weather_out.value.weatherRolls as Array).is_empty()
			and weather_out.value.weatherByGroup.has("third-winter")
			and weather_out.value.weatherByGroup.has("crimea"),
			"06 整回合结束调用天气推进并进入 1944-01-29")
		if weather_out.ok:
			cur = weather_out.value
			expect.call((cur.turnArrivals.blocks as Array).size()
				== (state.openingData.arrivalsByDate["1944-01-29"] as Array).size()
				and int(cur.turnArrivals.entries) > 0,
				"06 第二回合到达块按 1 月 29 日表进入待办队列")
			expect.call(not cur.urStacks["Sov 78 UR Bde"].placed
				and int(cur.urStacks["Sov 78 UR Bde"].stationaryTurns) == 0,
				"06 移动过的 UR 旅在下一个整回合结束时仍不补回随行旅")
			JanuaryCampaign.end_player_turn(cur)
			var second_out := JanuaryCampaign.end_player_turn(cur, weather_cb)
			expect.call(second_out.ok and int(second_out.value.turn) == 3
				and second_out.value.urStacks["Sov 78 UR Bde"].placed
				and int(second_out.value.urStacks["Sov 78 UR Bde"].stationaryTurns) == 1
				and str(second_out.value.activeSide) == "soviet",
				"06 UR 旅在 Regrouping 边界内静止一回合后随行两旅回到其所在格")
			cur = second_out.value if second_out.ok else cur
			expect.call(JanuaryCampaign.roll_allowed(cur, "supply")
				and JanuaryCampaign.roll_allowed(cur, "replacement"),
				"06 第二回合起补给/补员掷骰放行")
			var aux_hex := str(cur.units[cur.urStacks["Sov 78 UR Bde"].auxUnitIds[1]].hex)
			expect.call(aux_hex == str(cur.units[cur.urStacks["Sov 78 UR Bde"].urUnitId].hex),
				"06 回位的随行旅落点与 UR 旅同格")
		var no_cb := JanuaryCampaign.build(state)
		if no_cb.ok:
			var g: Dictionary = no_cb.value
			JanuaryCampaign.end_player_turn(g)
			var missing := JanuaryCampaign.end_player_turn(g)
			expect.call(not missing.ok and str(missing.get("errorCode", "")) == "link:06-weather-callback",
				"06 缺天气推进回调时拒绝无天气进入下一回合")

	# UR 旅被消灭：随行旅按突围返回骰排入未来回合轨并在到期回合进入 dueReturns。
	var dead := JanuaryCampaign.build(state)
	if dead.ok:
		var g: Dictionary = dead.value
		var bad := JanuaryCampaign.destroy_ur_stack(g, "Sov 78 UR Bde", [0, 4])
		expect.call(not bad.ok and not g.urStacks["Sov 78 UR Bde"].destroyed
			and (g.scheduledReturns as Dictionary).is_empty(),
			"06 UR 消灭返回骰越界拒绝且不改写回合轨")
		var destroyed := JanuaryCampaign.destroy_ur_stack(g, "Sov 78 UR Bde", [2, 4])
		expect.call(destroyed.ok and g.urStacks["Sov 78 UR Bde"].destroyed
			and bool(g.units[g.urStacks["Sov 78 UR Bde"].urUnitId].eliminated)
			and (destroyed.value.returns as Array).size() == 2
			and int(destroyed.value.returns[0].turn) == 3
			and int(destroyed.value.returns[1].turn) == 5,
			"06 UR 旅被消灭后工兵/机枪旅按骰点 2、4 排到第 3、5 回合")
		expect.call(not JanuaryCampaign.destroy_ur_stack(g, "Sov 78 UR Bde", [1, 1]).ok,
			"06 已消灭的 UR 旅不可重复触发突围返回")
		var step := 0
		while step < 4 and not bool(g.over):
			var adv := JanuaryCampaign.end_player_turn(g, weather_cb)
			if not adv.ok:
				break
			g = adv.value
			step += 1
		expect.call(int(g.turn) == 3 and (g.dueReturns as Array).size() == 1
			and str(g.dueReturns[0].ref) == "Sov 78 UR Fld Engr Bde"
			and int(g.dueReturns[0].dueTurn) == 3,
			"06 第 3 回合到期时工兵旅进入回场队列")
		while step < 8 and not bool(g.over):
			var adv2 := JanuaryCampaign.end_player_turn(g, weather_cb)
			if not adv2.ok:
				break
			g = adv2.value
			step += 1
		expect.call(int(g.turn) == 5 and (g.dueReturns as Array).size() == 1
			and str(g.dueReturns[0].ref) == "Sov 78 UR MG Bde"
			and (g.pendingReturns as Array).size() == 2,
			"06 第 5 回合到期时机枪旅进入回场队列且此前到期单位保留在待回场台账")

	# 终局与突然死亡：全 27 回合确定性推进。
	var terminal: Dictionary = state.openingData.objectives.terminal
	var draw_score := Sword.victory_outcome(10, 0, terminal, 27, false)
	var soviet_score := Sword.victory_outcome(10, 2, terminal, 27, false)
	var pending := Sword.victory_outcome(10, 0, terminal, 10, false)
	expect.call(str(draw_score.winner) == "draw" and str(soviet_score.winner) == "soviet"
		and int(soviet_score.vp) == 12 and int(soviet_score.sevastopolVP) == 2
		and str(pending.winner) == "" and str(pending.reason) == "pending",
		"06 塞瓦斯托波尔双格 +2 VP 落到 27 回合终局三档")
	var full := JanuaryCampaign.build(state)
	if full.ok:
		var g: Dictionary = full.value
		var set_vi := JanuaryCampaign.set_victory_inputs(g, 10, 2)
		expect.call(set_vi.ok and int(set_vi.value.vp) == 12 and not g.over,
			"06 终局前只记 VP 输入，不提前锁死胜负")
		var calls := 0
		var failed := false
		while not bool(g.over) and calls < 60:
			var adv := JanuaryCampaign.end_player_turn(g, weather_cb)
			if not adv.ok:
				failed = true
				break
			g = adv.value
			calls += 1
		expect.call(not failed and calls == 54 and bool(g.over)
			and int(g.turn) == 27 and str(g.date) == "1944-04-26"
			and str(g.outcome.winner) == "soviet" and int(g.outcome.vp) == 12
			and str(g.outcome.reason) == "final" and (g.weatherRolls as Array).size() >= 2,
			"06 从 1944-01-26 完整推进 27 回合（54 个玩家回合）到 1944-04-26 苏军 12 VP 胜")
		expect.call((g.turnArrivals.blocks as Array).size()
			== (state.openingData.arrivalsByDate["1944-04-26"] as Array).size(),
			"06 终局回合仍按 4 月 26 日到达表挂入待办队列")
		var over := JanuaryCampaign.end_player_turn(g, weather_cb)
		expect.call(not over.ok and str(over.get("errorCode", "")) == "link:06-over",
			"06 终局后不可继续推进回合")
	var axis_auto := JanuaryCampaign.build(state)
	if axis_auto.ok:
		var g: Dictionary = axis_auto.value
		var auto := JanuaryCampaign.set_victory_inputs(g, -4, 0)
		expect.call(auto.ok and bool(g.over) and str(g.outcome.winner) == "axis"
			and str(g.outcome.reason) == "auto" and int(g.outcome.vp) == -4,
			"06 净分 -4 触发第三冬 5.0b 轴心突然死亡")
	var soviet_auto := JanuaryCampaign.build(state)
	if soviet_auto.ok:
		var g: Dictionary = soviet_auto.value
		var auto := JanuaryCampaign.set_victory_inputs(g, 16, 0)
		expect.call(auto.ok and bool(g.over) and str(g.outcome.winner) == "soviet"
			and str(g.outcome.reason) == "auto" and int(g.outcome.vp) == 16,
			"06 净分 16 触发第三冬 5.0b 苏军突然死亡")
		var invalid := JanuaryCampaign.set_victory_inputs(g, 10, 3)
		expect.call(not invalid.ok and int(g.victoryInputs.sevastopolHexes) == 0,
			"06 塞瓦斯托波尔控制格非法输入不改写胜负状态")
		var post_over := JanuaryCampaign.set_victory_inputs(g, 10, 0)
		expect.call(not post_over.ok and str(post_over.get("errorCode", "")) == "link:06-over"
			and bool(g.over) and str(g.outcome.winner) == "soviet" and int(g.outcome.vp) == 16
			and str(g.victory.winner) == "soviet" and int(g.victory.vp) == 16,
			"06 终局后合法胜负输入被拒绝且不改写 victory/outcome")
		var post_final := JanuaryCampaign.finalize_victory(g)
		expect.call(not post_final.ok and str(post_final.get("errorCode", "")) == "link:06-over"
			and str(g.outcome.winner) == "soviet" and int(g.outcome.vp) == 16
			and str(g.victory.winner) == "soviet" and int(g.victory.vp) == 16,
			"06 终局后 finalize_victory 被拒绝且不改写 victory/outcome")
	_crimea_06_vp_ledger(state, expect)


static func _crimea_06_vp_ledger(state: Dictionary, expect: Callable) -> void:
	var started := JanuaryCampaign.build(state)
	expect.call(started.ok, "06 VP 台账可随联动状态初始化")
	if not started.ok:
		return
	var base: Dictionary = started.value
	expect.call(base.vpLedger.sources.size() == 14 and int(base.vpLedger.start) == 2
		and int(base.vpLedger.score) == 2 and base.ttwScoring.endCities.precredited == ["Kiev"]
		and base.vpLedger.entries.size() == 1 and str(base.vpLedger.entries[0].source) == "start_tally",
		"06 VP 台账载入 14 条来源、5.0 起始 2 VP 且预记基辅")
	var terminal: Dictionary = base.objectives.get("terminal", {}) if base.get("objectives") is Dictionary else {}
	var dates: Array = base.get("turnDates", []) if base.get("turnDates") is Array else []
	expect.call(int(terminal.get("turn", 0)) == 27 and dates.size() == 27
		and str(dates[dates.size() - 1]) == "1944-04-26"
		and str(Sword.victory_outcome(10, 0, terminal, 26, false).get("winner", "")) == ""
		and str(Sword.victory_outcome(10, 0, terminal, 27, false).get("reason", "")) == "final",
		"06 判档口径（#233）：原版无独立终点，按合并终局第 27 回合（1944-04-26）判三档，不采用 CRM 05 单作 36 回合日程")
	var board: Dictionary = base.board
	var kiev_world := JanuaryVictory.city_world_hexes(board, "Kiev")
	var odessa_world := JanuaryVictory.city_world_hexes(board, "Odessa")
	var kiev_soviet := kiev_world.size() == 5
	for raw_hex: Variant in kiev_world:
		if str(base.hexControl.get(str(raw_hex), "")) != "soviet":
			kiev_soviet = false
	var odessa_axis := odessa_world.size() == 3
	for raw_hex: Variant in odessa_world:
		if str(base.hexControl.get(str(raw_hex), "")) != "axis":
			odessa_axis = false
	expect.call(base.hexControl.size() == 213 and kiev_soviet and odessa_axis,
		"06 初始控制为第三冬 02 的 211 格 + 塞瓦斯托波尔两城格 213 格（基辅五格苏军、敖德萨三格轴心）")
	var inferred_formation := ""
	var noted_formation := ""
	var built_su_re := -1.0
	var built_mortar_combat := false
	var built_truck_combat := true
	var built_hq_combat := true
	var built_fleet_combat := true
	var built_naval_rgt_combat := false
	var built_crm_re := -1.0
	for raw_unit: Variant in base.units.values():
		var unit_row: Dictionary = raw_unit
		match str(unit_row.get("ref", "")):
			"Sov 5.Gd Tk 20 Gd Tk Bde":
				inferred_formation = str(unit_row.get("formation", ""))
			"Sov 23.Tk 3 Tk Bde":
				noted_formation = str(unit_row.get("formation", ""))
			"Sov 23.Tk 1443 SU Bn":
				built_su_re = float(unit_row.get("currentRe", -1.0))
			"Sov 23.Tk 457 Mort Rgt":
				built_mortar_combat = bool(unit_row.get("combat", false))
			"Sov 23.Tk Truck":
				built_truck_combat = bool(unit_row.get("combat", true))
			"Ge HQ 4 Luftflotte":
				built_hq_combat = bool(unit_row.get("combat", true))
			"Sov Black Sea Naval Unit":
				built_fleet_combat = bool(unit_row.get("combat", true))
			"Ge KM Sevastopol Naval Rgt":
				built_naval_rgt_combat = bool(unit_row.get("combat", false))
			"Sov 267 Rifle Div":
				built_crm_re = float(unit_row.get("currentRe", -1.0))
	expect.call(inferred_formation == "5.Gd Tk" and noted_formation == "23 Tank Corps",
		"06 初设编队同时支持注记与 ref 前缀补全（无编队注记的坦克/机械化军仍可计边缘 RE）")
	expect.call(built_su_re == 0.5 and built_mortar_combat and not built_truck_combat
		and not built_hq_combat and not built_fleet_combat and built_naval_rgt_combat and built_crm_re == 2.0,
		"06 初设战斗分类与 RE 按开场包/源 profile 落地（卡车非战斗、迫击炮/HQ/海军团为战斗单位、SU 营 0.5 RE）")
	var line_rule: Dictionary = base.ttwScoring.dnieprLine
	var span := JanuaryVictory.dnieper_span(board, str(line_rule.from), str(line_rule.to))
	var span_hex := ""
	for raw: Variant in span:
		span_hex = str(raw)
		break
	var near_span := ""
	for raw: Variant in (board.neighbors.get(span_hex, []) as Array):
		if not span.has(str(raw)):
			near_span = str(raw)
			break
	var d34_world := Map.to_world(board, "third-winter", "D34.29")
	expect.call(span.size() == 55 and d34_world != "" and span.has(d34_world) and near_span != "",
		"06 第聂伯河基辅—第聂伯罗彼得罗夫斯克段 55 格与第三冬原生 span 一致")
	var on_span: Dictionary = JanuaryCampaign.build(state).value
	on_span["units"] = {"t:on_span": {"side": "axis", "combat": true, "hex": d34_world}}
	on_span["date"] = "1944-02-01"
	var on_span_settled := JanuaryCampaign.settle_soviet_cleanup(on_span)
	var on_span_keys: Array = []
	for raw: Variant in on_span.vpLedger.entries:
		on_span_keys.append(str((raw as Dictionary).get("key", "")))
	expect.call(on_span_settled.ok and int(on_span.vpLedger.score) == 2
		and not ("dniepr-line-1944-02-01" in on_span_keys),
		"06 位于河段格内的轴心战斗单位不触发第聂伯河邻格 −1 VP")
	var timed: Dictionary = JanuaryCampaign.build(state).value
	timed["units"] = {"t:dniepr": {"id": "t:dniepr", "side": "axis", "combat": true, "hex": near_span}}
	timed["date"] = "1944-01-29"
	JanuaryVictory.settle_cleanup(timed)
	expect.call(int(timed.vpLedger.score) == 2, "06 非 2 月 1 日清整不结算时点 VP")
	timed["date"] = "1944-02-01"
	var ended := JanuaryCampaign.end_player_turn(timed)
	expect.call(ended.ok and str(timed.activeSide) == "axis" and int(timed.vpLedger.score) == 1
		and int(timed.victoryInputs.thirdWinterVp) == 1,
		"06 苏方回合末自动结算第聂伯河邻格 −1 VP 并推进到轴心方")
	var entries: Array = []
	for raw: Variant in timed.vpLedger.entries:
		entries.append(str((raw as Dictionary).get("key", "")))
	var twice := JanuaryCampaign.settle_soviet_cleanup(timed)
	expect.call(twice.ok and int(timed.vpLedger.score) == 1
		and entries.count("dniepr-line-1944-02-01") == 1,
		"06 第聂伯河时点来源只记一次")
	var nik_rule: Dictionary = base.ttwScoring.nikopol
	var nikopol := Map.to_world(board, "third-winter", str(nik_rule.hex))
	var reach := JanuaryVictory.dnieper_reach(board)
	var south: Array = []
	for raw_hex: Variant in (board.hexes as Dictionary):
		var hex := str(raw_hex)
		if hex != nikopol and JanuaryVictory.south_of(board, reach, hex) \
				and JanuaryVictory.distance(board, hex, nikopol, int(nik_rule.radius)) >= 0:
			south.append(hex)
	expect.call(nikopol != "" and south.size() >= 10,
		"06 尼科波尔以南 5 格内至少有 10 个可占格")
	if south.size() >= 10:
		var nine := {"t:nik": {"side": "axis", "combat": true, "hex": nikopol}}
		for index in 9:
			nine["t:s:%d" % index] = {"side": "axis", "combat": true, "hex": str(south[index])}
		var ten := nine.duplicate(true)
		ten["t:s:9"] = {"side": "axis", "combat": true, "hex": str(south[9])}
		expect.call(not JanuaryVictory.nikopol_held(board, nine, nik_rule)
			and JanuaryVictory.nikopol_held(board, ten, nik_rule),
			"06 尼科波尔须另占 10 个第聂伯河以南、5 格内格才 −1 VP")
		var combined: Dictionary = JanuaryCampaign.build(state).value
		combined["date"] = "1944-02-01"
		var units: Dictionary = ten.duplicate(true)
		units["t:dniepr"] = {"side": "axis", "combat": true, "hex": near_span}
		combined["units"] = units
		var settled := JanuaryCampaign.settle_soviet_cleanup(combined)
		expect.call(settled.ok and int(combined.vpLedger.score) == 0
			and not bool(combined.over) and int(combined.victory.vp) == 0,
			"06 2 月 1 日苏军清整同时结算第聂伯河与尼科波尔两条 −1 VP")
	var edges: Dictionary = JanuaryCampaign.build(state).value
	edges["units"] = {}
	edges["date"] = "1944-02-01"
	var rule_a: Dictionary = edges.ttwScoring.mapEdge[0]
	var a_hexes: Array = []
	for raw_hex: Variant in (rule_a.hexes as Array).slice(0, 4):
		a_hexes.append(Map.to_world(board, "third-winter", str(raw_hex)))
	var bad_army := {"t:army": {"side": "soviet", "combat": true, "formation": "1st Tank Army HQ",
		"currentRe": 4.0, "hex": str(a_hexes[0])}}
	expect.call(a_hexes.size() == 4 and not a_hexes.has("")
		and JanuaryVictory.corps_re_on_edge(board, bad_army, rule_a) == 0.0,
		"06 地图边缘 RE 只认同一个坦克/机械化军，不含坦克集团军级单位")
	var mixed_format := {
		"t:mix1": {"side": "soviet", "combat": true, "formation": "5.Gd Tk", "currentRe": 2.0, "hex": str(a_hexes[0])},
		"t:mix2": {"side": "soviet", "combat": true, "formation": "5 Gd Tank Corps", "currentRe": 2.0, "hex": str(a_hexes[1])}}
	expect.call(JanuaryVictory.corps_re_on_edge(board, mixed_format, rule_a) == 4.0,
		"06 同一军的注记写法与 ref 缩写归一后合并 RE")
	for index in 3:
		edges.units["t:a:%d" % index] = {"side": "soviet", "combat": true,
			"formation": "23 Tank Corps", "currentRe": 1.0, "hex": str(a_hexes[index])}
	JanuaryCampaign.settle_soviet_cleanup(edges)
	expect.call(int(edges.vpLedger.score) == 2, "06 地图边缘军级 RE 不足 4 不计分")
	edges.units["t:a:3"] = {"side": "soviet", "combat": true,
		"formation": "23 Tank Corps", "currentRe": 1.0, "hex": str(a_hexes[3])}
	JanuaryCampaign.settle_soviet_cleanup(edges)
	expect.call(int(edges.vpLedger.score) == 4, "06 同军边缘合计 4 RE 记 A1.18–A1.35 +2 VP")
	var rule_c: Dictionary = edges.ttwScoring.mapEdge[1]
	var c_hexes: Array = []
	for raw_hex: Variant in (rule_c.hexes as Array).slice(0, 4):
		c_hexes.append(Map.to_world(board, "third-winter", str(raw_hex)))
	for index in 4:
		edges.units["t:c:%d" % index] = {"side": "soviet", "combat": true,
			"formation": "4 Gd Mech Corps", "currentRe": 1.0, "hex": str(c_hexes[index])}
	JanuaryCampaign.settle_soviet_cleanup(edges)
	expect.call(c_hexes.size() == 4 and not c_hexes.has("")
		and int(edges.vpLedger.score) == 6,
		"06 机械化军占 C13.01–C19.01 边缘 4 RE 记 +2 VP")
	var edge_keys: Array = []
	for raw: Variant in edges.vpLedger.entries:
		edge_keys.append(str((raw as Dictionary).get("key", "")))
	JanuaryCampaign.settle_soviet_cleanup(edges)
	expect.call(int(edges.vpLedger.score) == 6 and edge_keys.count("map-edge-a") == 1
		and edge_keys.count("map-edge-c") == 1,
		"06 两条地图边缘来源各只记一次")

	var actual_edges: Dictionary = JanuaryCampaign.build(state).value
	actual_edges["units"] = {}
	actual_edges["date"] = "1944-02-01"
	var edge_refs := ["Sov 23.Tk 3 Tk Bde", "Sov 23.Tk 135 Tk Bde",
		"Sov 23.Tk 56 Mot Inf Bde", "Sov 23.Tk 1443 SU Bn"]
	var actual_placed := true
	for index in edge_refs.size():
		var ids: Array = base.unitsByRef.get(str(edge_refs[index]), [])
		var unit_id := str(ids[0]) if ids.size() == 1 else ""
		if unit_id == "" or not base.units.has(unit_id):
			actual_placed = false
			continue
		var copy: Dictionary = (base.units[unit_id] as Dictionary).duplicate(true)
		copy["hex"] = str(a_hexes[index])
		actual_edges.units["t:real:%d" % index] = copy
	var truck_ids: Array = base.unitsByRef.get("Sov 23.Tk Truck", [])
	var truck_placed := false
	if truck_ids.size() == 1 and base.units.has(str(truck_ids[0])):
		var truck_copy: Dictionary = (base.units[str(truck_ids[0])] as Dictionary).duplicate(true)
		truck_copy["hex"] = str(a_hexes[0])
		actual_edges.units["t:real:truck"] = truck_copy
		truck_placed = true
	JanuaryCampaign.settle_soviet_cleanup(actual_edges)
	expect.call(actual_placed and truck_placed and int(actual_edges.vpLedger.score) == 2,
		"06 初设 23 坦克军三旅+SU 营 3.5 RE（含卡车不计）不足 4 RE，地图边缘不计分")
	var mortar_ids: Array = base.unitsByRef.get("Sov 23.Tk 457 Mort Rgt", [])
	var mortar_placed := false
	if mortar_ids.size() == 1 and base.units.has(str(mortar_ids[0])):
		var mortar_copy: Dictionary = (base.units[str(mortar_ids[0])] as Dictionary).duplicate(true)
		mortar_copy["hex"] = str(a_hexes[3])
		actual_edges.units["t:real:mortar"] = mortar_copy
		mortar_placed = true
	JanuaryCampaign.settle_soviet_cleanup(actual_edges)
	expect.call(mortar_placed and int(actual_edges.vpLedger.score) == 4,
		"06 23 坦克军增补 457 迫击炮团后战斗 RE 4.5 达 4 阈值，地图边缘记 +2 VP")

	var cities_game: Dictionary = JanuaryCampaign.build(state).value
	cities_game["turn"] = 27
	var city_names := ["Kiev", "Odessa", "Uman", "Vinnitsa", "Tarnopol"]
	for city: String in city_names:
		for raw_hex: Variant in JanuaryVictory.city_world_hexes(board, city):
			JanuaryCampaign.set_hex_control(cities_game, str(raw_hex), "soviet")
	for raw_world: Variant in JanuaryCampaign.sevastopol_world_hexes(cities_game):
		JanuaryCampaign.set_hex_control(cities_game, str(raw_world), "soviet")
	var final := JanuaryCampaign.finalize_victory(cities_game)
	expect.call(int(cities_game.vpLedger.score) == 10 and int(cities_game.victoryInputs.thirdWinterVp) == 10
		and int(cities_game.victoryInputs.sevastopolHexes) == 2
		and int(final.vp) == 12 and str(final.winner) == "soviet" and int(final.sevastopolVP) == 2
		and bool(cities_game.over),
		"06 终局五城含预记基辅合计 10 VP，塞瓦斯托波尔双格 +2 达 12 VP 苏军胜")
	var city_keys: Array = []
	for raw: Variant in cities_game.vpLedger.entries:
		city_keys.append(str((raw as Dictionary).get("key", "")))
	expect.call("city-Odessa" in city_keys and "city-Uman" in city_keys and "city-Vinnitsa" in city_keys
		and "city-Tarnopol" in city_keys and "city-Sevastopol" in city_keys
		and not ("city-Kiev" in city_keys) and not ("city-adjustment-Kiev" in city_keys),
		"06 五城与塞瓦斯托波尔逐项入账，预记基辅守住不重复记")

	var held_default: Dictionary = JanuaryCampaign.build(state).value
	held_default["turn"] = 27
	var held_final := JanuaryCampaign.finalize_victory(held_default)
	var held_keys: Array = []
	for raw: Variant in held_default.vpLedger.entries:
		held_keys.append(str((raw as Dictionary).get("key", "")))
	expect.call(int(held_default.vpLedger.score) == 2 and int(held_final.vp) == 2
		and not ("city-adjustment-Kiev" in held_keys) and not ("city-Kiev" in held_keys),
		"06 初始控制下基辅始终由苏军控制，终局保留预记 2 VP 不扣回不重复记")

	var lost: Dictionary = JanuaryCampaign.build(state).value
	lost["turn"] = 27
	for raw_hex: Variant in JanuaryVictory.city_world_hexes(board, "Kiev"):
		JanuaryCampaign.set_hex_control(lost, str(raw_hex), "axis")
	var lost_final := JanuaryCampaign.finalize_victory(lost)
	var lost_entries: Array = []
	for raw: Variant in lost.vpLedger.entries:
		lost_entries.append(str((raw as Dictionary).get("source", "")))
	expect.call(int(lost.vpLedger.score) == 0 and int(lost.victoryInputs.thirdWinterVp) == 0
		and int(lost_final.vp) == 0 and str(lost_final.winner) == "axis"
		and str(lost_final.reason) == "final" and "control_city_adjustment" in lost_entries,
		"06 预记基辅终局失守扣回 2 VP，净分 0 判轴心胜")

	var partial: Dictionary = JanuaryCampaign.build(state).value
	partial["turn"] = 27
	for raw_hex: Variant in JanuaryVictory.city_world_hexes(board, "Kiev"):
		JanuaryCampaign.set_hex_control(partial, str(raw_hex), "soviet")
	var odessa_hexes := JanuaryVictory.city_world_hexes(board, "Odessa")
	JanuaryCampaign.set_hex_control(partial, str(odessa_hexes[0]), "soviet")
	JanuaryCampaign.set_hex_control(partial, str(odessa_hexes[1]), "soviet")
	for raw_hex: Variant in JanuaryVictory.city_world_hexes(board, "Uman"):
		JanuaryCampaign.set_hex_control(partial, str(raw_hex), "soviet")
	var partial_final := JanuaryCampaign.finalize_victory(partial)
	var partial_keys: Array = []
	for raw: Variant in partial.vpLedger.entries:
		partial_keys.append(str((raw as Dictionary).get("key", "")))
	expect.call(int(partial.vpLedger.score) == 4 and "city-Uman" in partial_keys
		and not ("city-Odessa" in partial_keys) and int(partial_final.vp) == 4,
		"06 多格城市须全部控制才记分，单格乌曼完整控制 +2 VP")

	var events: Dictionary = JanuaryCampaign.build(state).value
	var hq1 := JanuaryCampaign.record_hq_loss(events, "hq_eliminated", "axis-hq-1")
	var hq2 := JanuaryCampaign.record_hq_loss(events, "hq_eliminated", "axis-hq-2")
	var ag1 := JanuaryCampaign.record_hq_loss(events, "ag_south_hq_destroyed", "ag-hq-1")
	var ag2 := JanuaryCampaign.record_hq_loss(events, "ag_south_hq_destroyed", "ag-hq-2")
	var rumania := JanuaryCampaign.record_rumania_surrender(events)
	var repeat_ru := JanuaryCampaign.record_rumania_surrender(events)
	var optional := JanuaryCampaign.record_optional_deployment(events, "optional_58_pz_corps")
	var repeat_opt := JanuaryCampaign.record_optional_deployment(events, "optional_58_pz_corps")
	expect.call(hq1.ok and hq1.value.credited and int(hq1.value.points) == 1
		and hq2.ok and ag1.ok and int(ag1.value.points) == 2 and ag2.ok
		and rumania.ok and rumania.value.credited and not bool(repeat_ru.value.credited)
		and optional.ok and optional.value.credited and not bool(repeat_opt.value.credited)
		and int(events.vpLedger.score) == 12 and int(events.victoryInputs.thirdWinterVp) == 12,
		"06 HQ 歼灭/AG South 摧毁逐次计分，罗马尼亚投降与 58 装甲军各一次共 12 VP")
	var dupe_ref: Dictionary = JanuaryCampaign.build(state).value
	var d1 := JanuaryCampaign.record_hq_loss(dupe_ref, "hq_eliminated", "same-hq")
	var d2 := JanuaryCampaign.record_hq_loss(dupe_ref, "hq_eliminated", "same-hq")
	var a1 := JanuaryCampaign.record_hq_loss(dupe_ref, "ag_south_hq_destroyed", "same-ag")
	var a2 := JanuaryCampaign.record_hq_loss(dupe_ref, "ag_south_hq_destroyed", "same-ag")
	expect.call(d1.ok and d2.ok and bool(d1.value.credited) and bool(d2.value.credited)
		and a1.ok and a2.ok and bool(a1.value.credited) and bool(a2.value.credited)
		and int(dupe_ref.vpLedger.score) == 8,
		"06 5.0a 可多次计分：同一 reference 的 HQ 歼灭/AG South 摧毁每次记账不去重（同 ref 两次 +1+1+2+2，总分 8）")
	var invalid_opt := JanuaryCampaign.record_optional_deployment(events, "unknown-option")
	var invalid_hq := JanuaryCampaign.record_hq_loss(events, "bad-kind", "x")
	var invalid_control := JanuaryCampaign.set_hex_control(events, "not-a-hex", "soviet")
	expect.call(not invalid_opt.ok and str(invalid_opt.get("errorCode", "")) == "link:06-vp-source"
		and not invalid_hq.ok and not invalid_control.ok
		and int(events.vpLedger.score) == 12,
		"06 未知 VP 来源或非法控制格拒绝且不改写台账")

	var sudden: Dictionary = JanuaryCampaign.build(state).value
	JanuaryCampaign.record_optional_deployment(sudden, "optional_58_pz_corps")
	JanuaryCampaign.record_rumania_surrender(sudden)
	JanuaryCampaign.record_hq_loss(sudden, "ag_south_hq_destroyed", "ag-1")
	JanuaryCampaign.record_hq_loss(sudden, "ag_south_hq_destroyed", "ag-2")
	for index in 5:
		JanuaryCampaign.record_hq_loss(sudden, "hq_eliminated", "hq-%d" % index)
	var before_auto := bool(sudden.over)
	var final_hq := JanuaryCampaign.record_hq_loss(sudden, "hq_eliminated", "hq-auto")
	expect.call(not before_auto and int(sudden.outcome.get("vp", 0)) == 16
		and str(sudden.outcome.winner) == "soviet" and str(sudden.outcome.reason) == "auto"
		and final_hq.ok,
		"06 台账累计到 16 VP 触发 5.0b 苏军突然死亡")
	var post_over := JanuaryCampaign.record_hq_loss(sudden, "hq_eliminated", "hq-late")
	expect.call(not post_over.ok and str(post_over.get("errorCode", "")) == "link:06-over"
		and int(sudden.vpLedger.score) == 16 and int(sudden.victory.vp) == 16,
		"06 终局后台账入口拒绝继续记分")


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


## 06 增援到达：印刷 channel 只判落盘类别，格号由玩家给；撤离块按同 ref 在场单位撤除。
static func _crimea_06_arrivals(state: Dictionary, expect: Callable) -> void:
	var built := JanuaryCampaign.build(state)
	expect.call(built.ok, "06 到达用例可由 1 月联动设置装配")
	if not built.ok:
		return
	var game: Dictionary = built.value
	var blocks := JanuaryCampaign.arrival_blocks(game)
	var hq_blocks := 0
	var withdraw_blocks := 0
	for raw: Variant in blocks:
		var block: Dictionary = raw
		if str(block.get("placement", "")) == "hq":
			hq_blocks += 1
		elif str(block.get("placement", "")) == "withdraw":
			withdraw_blocks += 1
	expect.call(blocks.size() == 8 and hq_blocks == 3 and withdraw_blocks == 5,
		"06 首回合苏方待办到达块为 8 块（3 个前线 HQ 到场 + 5 个撤离）")
	expect.call(Arrivals.placement_of("Any Front HQ") == "hq"
		and Arrivals.placement_of("add to dead pile") == "deadpile"
		and Arrivals.placement_of("rvgk 1 or 2") == "rvgk"
		and Arrivals.placement_of("any army or army group hq (Hungarian units on maps A/B)") == "hq"
		and Arrivals.placement_of("Lviv or within 10 hexes of Lviv, western map edge (optional rule 4.1)") == "optional",
		"06 印刷 channel 大小写无关地映射到落盘类别")
	expect.call(Arrivals.refusal("variable") != null and Arrivals.refusal("optional") != null
		and Arrivals.refusal(Arrivals.placement_of("unknown channel")) != null and Arrivals.refusal("hq") == null,
		"06 未登记/需裁决/可选规则的 channel 明确拒绝，已登记 channel 放行")
	expect.call(Arrivals.airbase_capacity(2) == 6 and Arrivals.airbase_capacity(0) == 4
		and Arrivals.is_resource("Supply Point") and Arrivals.is_resource("Truck Points"),
		"06 空军基地容量按 §14.2a 等级 +4，补给/运输点识别为资源条目")
	expect.call(Arrivals.hq_level("Sov HQ 4th Ukr Front") == "front"
		and Arrivals.hq_level("Ge HQ AGS") == "army-group"
		and Arrivals.hq_level("Ge HQ 1 Pz Army") == "army"
		and Arrivals.hq_level("Ge HQ 52 Corps") == ""
		and Arrivals.hq_site_ok("soviet", "front") and not Arrivals.hq_site_ok("soviet", "army")
		and Arrivals.hq_site_ok("axis", "army") and Arrivals.hq_site_ok("axis", "army-group")
		and not Arrivals.hq_site_ok("axis", "")
		and Arrivals.panels_of("any army or army group hq (Hungarian units on maps A/B)") == ["A", "B"]
		and Arrivals.panels_of("any front hq").is_empty()
		and Arrivals.entry_kind({"category": "air"}) == "air"
		and Arrivals.entry_kind({"category": "special"}) == "marker"
		and Arrivals.entry_kind({"category": "land"}) == "ground"
		and Arrivals.quantity({"qty": "1"}) == 1 and Arrivals.quantity({"qty": "2"}) == 2,
		"06 HQ 级别按算子名判（方面军/集团军/集团军群，军级 HQ 不合格），并登记 A/B 图限定、条目类别与数字字符串 qty")
	# 按 hq_site_ok 分出「合格 HQ 格」与「有 HQ 但不合格格」（苏军集团军级 / 轴心军级），不再只找任意含 HQ 的格。
	var hq_sites := {"soviet": {}, "axis": {}}
	for raw: Variant in (game.units as Dictionary).values():
		var unit: Dictionary = raw
		var hex := str(unit.get("hex", ""))
		var ref := str(unit.get("ref", ""))
		var side := str(unit.get("side", ""))
		if hex == "" or not ref.contains("HQ") or not (side in ["soviet", "axis"]):
			continue
		var table: Dictionary = hq_sites[side]
		if not table.has(hex):
			table[hex] = false
		if Arrivals.hq_site_ok(side, Arrivals.hq_level(ref)):
			table[hex] = true
	var hq_hex := ""
	var axis_hq_hex := ""
	var bad_sov_hq_hex := ""
	var bad_axis_hq_hex := ""
	var axis_hq_ab_hex := ""
	var axis_hq_non_ab_hex := ""
	for hex: String in (hq_sites["soviet"] as Dictionary):
		if bool(hq_sites["soviet"][hex]) and hq_hex == "":
			hq_hex = hex
		elif not bool(hq_sites["soviet"][hex]) and bad_sov_hq_hex == "":
			bad_sov_hq_hex = hex
	for hex: String in (hq_sites["axis"] as Dictionary):
		var qualifies := bool(hq_sites["axis"][hex])
		if qualifies and axis_hq_hex == "":
			axis_hq_hex = hex
		elif not qualifies and bad_axis_hq_hex == "":
			bad_axis_hq_hex = hex
		if qualifies and Arrivals.hex_in_panels(state.board, hex, ["A", "B"]) and axis_hq_ab_hex == "":
			axis_hq_ab_hex = hex
		if qualifies and not Arrivals.hex_in_panels(state.board, hex, ["A", "B"]) and axis_hq_non_ab_hex == "":
			axis_hq_non_ab_hex = hex
	expect.call(hq_hex != "" and axis_hq_hex != "" and hq_hex != axis_hq_hex
		and bad_sov_hq_hex != "" and bad_axis_hq_hex != "" and axis_hq_ab_hex != "" and axis_hq_non_ab_hex != "",
		"06 盘面上有苏军方面军级/轴心集团军级 HQ 格，也有不合格的集团军级/军级 HQ 格与 A/B 图内外的集团军级格")
	var first_hq: Dictionary = {}
	for raw: Variant in blocks:
		if str((raw as Dictionary).get("placement", "")) == "hq":
			first_hq = raw
			break
	if not first_hq.is_empty():
		var hq_key := str(first_hq.key)
		var wrong_side := JanuaryCampaign.settle_arrivals(game, hq_key, {"hex": axis_hq_hex})
		expect.call(not wrong_side.ok and wrong_side.errorCode == "link:06-arrival-hq",
			"06 苏方到达块落到轴心 HQ 格被拒（须本方方面军级 HQ）")
		var army_attempt := JanuaryCampaign.settle_arrivals(game, hq_key, {"hex": bad_sov_hq_hex})
		expect.call(not army_attempt.ok and army_attempt.errorCode == "link:06-arrival-hq",
			"06 any front hq 只认苏军方面军级 HQ 格，集团军级 HQ 格被拒")
		var no_hex := JanuaryCampaign.settle_arrivals(game, hq_key, {})
		expect.call(not no_hex.ok and no_hex.errorCode == "link:06-arrival-hex",
			"06 需要落点格的到达块不给格号被拒")
		var settled := JanuaryCampaign.settle_arrivals(game, hq_key, {"hex": hq_hex})
		expect.call(settled.ok, "06 前线 HQ 到达块可在本方方面军级 HQ 格结算")
		if settled.ok:
			var placed := 0
			for raw: Variant in (settled.value.placed as Array):
				var id := str((raw as Dictionary).get("id", ""))
				var unit: Dictionary = (game.units as Dictionary).get(id, {})
				if str(unit.get("hex", "")) == hq_hex and str(unit.get("source", "")) == "link:06-arrival":
					placed += 1
			var total := (settled.value.placed as Array).size() + (settled.value.skipped as Array).size()
			expect.call(placed == (settled.value.placed as Array).size()
				and total == (first_hq.entries as Array).size(),
				"06 到场单位全部落在所给 HQ 格，已在场条目按合并初设吸收跳过")
			var repeat := JanuaryCampaign.settle_arrivals(game, hq_key, {"hex": hq_hex})
			expect.call(not repeat.ok and repeat.errorCode == "link:06-arrival-stale",
				"06 同一到达块不可重复结算")
	var withdraw_blocks_settled := 0
	var withdraw_skipped := 0
	for raw: Variant in blocks:
		if str((raw as Dictionary).get("placement", "")) != "withdraw":
			continue
		var key := str((raw as Dictionary).get("key", ""))
		var result := JanuaryCampaign.settle_arrivals(game, key)
		if result.ok:
			withdraw_blocks_settled += 1
			withdraw_skipped += (result.value.skipped as Array).size()
	expect.call(withdraw_blocks_settled == 5 and withdraw_skipped == 11,
		"06 首回合 5 个撤离块所列 11 枚均不在合并初设盘面，结算为无操作并逐条留痕")
	var live_ref := ""
	for raw: Variant in (game.units as Dictionary).values():
		var unit: Dictionary = raw
		if str(unit.get("side", "")) == "soviet" and str(unit.get("hex", "")) != "":
			live_ref = str(unit.get("ref", ""))
			break
	var injected: Array = (game.arrivalsByDate as Dictionary).get(str(game.date), [])
	var injected_index := injected.size()
	injected.append({"date": str(game.date), "side": "soviet", "channel": "withdraw", "phase": "reinforce",
		"entries": [{"ref": live_ref, "note": "撤离机制用例注入"}]})
	var injected_key := Arrivals.block_key(injected[injected_index], injected_index)
	var injected_result := JanuaryCampaign.settle_arrivals(game, injected_key)
	expect.call(live_ref != "" and injected_result.ok
		and (injected_result.value.withdrawn as Array).size() == 1
		and (game.withdrawn as Array).size() == 1,
		"06 撤离块对在场单位执行撤除并记入撤离台账")
	var still_on_map := 0
	for raw: Variant in (game.withdrawn as Array):
		var id := str((raw as Dictionary).get("id", ""))
		if str((game.units as Dictionary).get(id, {}).get("hex", "")) != "":
			still_on_map += 1
	expect.call(still_on_map == 0, "06 撤离后的单位不再占据任何格")
	game["date"] = "1944-02-12"
	game["activeSide"] = "soviet"
	var feb := JanuaryCampaign.arrival_blocks(game)
	var has_rvgk := false
	var has_dead := false
	for raw: Variant in feb:
		var placement := str((raw as Dictionary).get("placement", ""))
		has_rvgk = has_rvgk or placement == "rvgk"
		has_dead = has_dead or placement == "deadpile"
	expect.call(has_rvgk and has_dead, "06 1944-02-12 苏方同日有 RVGK 到达块与进死亡堆块")
	var pool_before := (game.arrivalPool as Array).size()
	var dead_before := (game.deadPile as Array).size()
	for raw: Variant in feb:
		var block: Dictionary = raw
		if str(block.placement) == "rvgk":
			var missing_box := JanuaryCampaign.settle_arrivals(game, str(block.key), {})
			expect.call(not missing_box.ok and missing_box.errorCode == "link:06-arrival-box",
				"06 RVGK 到达块不给盒号被拒")
			var box_result := JanuaryCampaign.settle_arrivals(game, str(block.key), {"box": "RVGK-1"})
			expect.call(box_result.ok
				and (game.arrivalPool as Array).size() == pool_before + (block.entries as Array).size()
				and (box_result.value.pooled as Array).size() == (block.entries as Array).size(),
				"06 RVGK 到达块按指定盒逐条登记为离图待入场单位（不重复、不落盘）")
			var repeat_box := JanuaryCampaign.settle_arrivals(game, str(block.key), {"box": "RVGK-2"})
			expect.call(not repeat_box.ok and repeat_box.errorCode == "link:06-arrival-stale",
				"06 RVGK 到达块不得重复落盒")
		elif str(block.placement) == "deadpile":
			var dead_result := JanuaryCampaign.settle_arrivals(game, str(block.key))
			expect.call(dead_result.ok and (game.deadPile as Array).size() > dead_before,
				"06 进死亡堆块直接落入死亡堆而不上盘")
	game["date"] = "1944-03-05"
	game["activeSide"] = "axis"
	var variable_blocks := JanuaryCampaign.arrival_blocks(game)
	var variable_refused := false
	for raw: Variant in variable_blocks:
		var result := JanuaryCampaign.settle_arrivals(game, str((raw as Dictionary).get("key", "")))
		if not result.ok and result.errorCode == "link:06-arrival-variable":
			variable_refused = true
	expect.call(variable_refused, "06 variable 到达块在剧本裁决前拒绝落盘")
	game["date"] = "1944-04-12"
	game["activeSide"] = "axis"
	var optional_refused := false
	for raw: Variant in JanuaryCampaign.arrival_blocks(game):
		var result := JanuaryCampaign.settle_arrivals(game, str((raw as Dictionary).get("key", "")), {"hex": axis_hq_hex})
		if not result.ok and result.errorCode == "link:06-arrival-optional":
			optional_refused = true
	expect.call(optional_refused, "06 可选规则 4.1 的到达块在未启用选项时拒绝落盘")
	game["date"] = "1944-03-29"
	game["activeSide"] = "axis"
	var axis_base := ""
	var best_used := 99
	for base_hex: Variant in (game.airBases as Dictionary).keys():
		var base: Dictionary = (game.airBases as Dictionary)[base_hex]
		if str(base.get("side", "")) != "axis":
			continue
		var used := 0
		for raw: Variant in (game.aircraft as Dictionary).values():
			if str((raw as Dictionary).get("hex", "")) == str(base_hex):
				used += 1
		if used < best_used and used < Arrivals.airbase_capacity(int(base.get("level", 0))):
			best_used = used
			axis_base = str(base_hex)
	var air_before := (game.aircraft as Dictionary).size()
	var air_settled := false
	var air_ref := ""
	var air_unit_id := ""
	for raw: Variant in JanuaryCampaign.arrival_blocks(game):
		var block: Dictionary = raw
		if str(block.placement) != "airbase":
			continue
		var air_result := JanuaryCampaign.settle_arrivals(game, str(block.key), {"hex": axis_base})
		air_settled = air_result.ok and (game.aircraft as Dictionary).size() == air_before + 1
		if not (block.entries as Array).is_empty():
			air_ref = str((block.entries[0] as Dictionary).get("ref", ""))
			air_unit_id = str((block.entries[0] as Dictionary).get("unitId", ""))
	expect.call(axis_base != "" and air_settled and air_ref != "",
		"06 任一空军基地到达块把飞机落到本方基地并计入活跃机数")
	var air_blocks: Array = (game.arrivalsByDate as Dictionary).get(str(game.date), [])
	var air_index := air_blocks.size()
	air_blocks.append({"date": str(game.date), "side": "axis", "channel": "any airbase", "phase": "reinforce",
		"entries": [{"ref": air_ref, "unitId": air_unit_id, "note": "异日同 ref 用例注入"}]})
	var second_batch := JanuaryCampaign.settle_arrivals(game, Arrivals.block_key(air_blocks[air_index], air_index),
		{"hex": axis_base})
	expect.call(second_batch.ok and (second_batch.value.placed as Array).size() == 1
		and (second_batch.value.skipped as Array).is_empty()
		and (game.aircraft as Dictionary).size() == air_before + 2,
		"06 异日同 ref 飞机再次到达按独立架次落盘（不再按已在场跳过）")
	game["date"] = "1944-01-29"
	game["activeSide"] = "axis"
	var sevastopol_hexes: Array = JanuaryCampaign.sevastopol_world_hexes(game)
	var sevastopol_block: Dictionary = {}
	for raw: Variant in JanuaryCampaign.arrival_blocks(game):
		if str((raw as Dictionary).get("placement", "")) == "sevastopol":
			sevastopol_block = raw
	var sevastopol_wrong: Dictionary = {}
	if not sevastopol_block.is_empty():
		sevastopol_wrong = JanuaryCampaign.settle_arrivals(game, str(sevastopol_block.get("key", "")),
			{"hex": Map.to_world(state.board, "crimea", "F10.03")})
	var sevastopol_result: Dictionary = {}
	if not sevastopol_block.is_empty() and sevastopol_hexes.size() == 2:
		sevastopol_result = JanuaryCampaign.settle_arrivals(game, str(sevastopol_block.get("key", "")),
			{"hex": str(sevastopol_hexes[1])})
	var landed_at := ""
	if not sevastopol_result.is_empty() and sevastopol_result.ok:
		for raw: Variant in (sevastopol_result.value.placed as Array):
			var id := str((raw as Dictionary).get("id", ""))
			if (game.units as Dictionary).has(id):
				landed_at = str(((game.units as Dictionary)[id] as Dictionary).get("hex", ""))
	expect.call(sevastopol_wrong.get("errorCode", "") == "link:06-arrival-sevastopol"
		and sevastopol_result.get("ok", false) and (sevastopol_result.value.placed as Array).size() == 1
		and landed_at == str(sevastopol_hexes[1]),
		"06 塞瓦斯托波尔到达只认两个城格（F10.03 非城格被拒），111 师 1/29 按地图库城格落盘")
	# ---- 1944-04-01 轴心 any army or army group hq：军级 HQ 格被拒，集团军级 HQ 格可结算 ----
	game["date"] = "1944-04-01"
	game["activeSide"] = "axis"
	var axis_army_block: Dictionary = {}
	for raw: Variant in JanuaryCampaign.arrival_blocks(game):
		if str((raw as Dictionary).get("placement", "")) == "hq":
			axis_army_block = raw
			break
	var axis_corps_attempt := JanuaryCampaign.settle_arrivals(game, str(axis_army_block.get("key", "")),
		{"hex": bad_axis_hq_hex})
	expect.call(not axis_army_block.is_empty() and not axis_corps_attempt.ok
		and axis_corps_attempt.errorCode == "link:06-arrival-hq",
		"06 any army or army group hq 只认轴心集团军/集团军群级 HQ 格，军级 HQ 格被拒")
	var axis_army_settled := JanuaryCampaign.settle_arrivals(game, str(axis_army_block.get("key", "")),
		{"hex": axis_hq_hex})
	expect.call(axis_army_settled.ok, "06 轴心到达块可在本方集团军级 HQ 格结算")
	# ---- 1944-04-08 Hungarian maps A/B 变体：限 A/B 图上的集团军级 HQ 格 ----
	game["date"] = "1944-04-08"
	game["activeSide"] = "axis"
	var hun_block: Dictionary = {}
	for raw: Variant in JanuaryCampaign.arrival_blocks(game):
		if str((raw as Dictionary).get("placement", "")) == "hq":
			hun_block = raw
			break
	expect.call(not hun_block.is_empty() and (hun_block.get("panels", []) as Array) == ["A", "B"],
		"06 Hungarian maps A/B 变体的到达块带 A/B 图限定")
	var hun_off_panel := JanuaryCampaign.settle_arrivals(game, str(hun_block.get("key", "")),
		{"hex": axis_hq_non_ab_hex})
	expect.call(not hun_off_panel.ok and hun_off_panel.errorCode == "link:06-arrival-panel",
		"06 Hungarian maps A/B 变体落到非 A/B 图的集团军级 HQ 格被拒")
	var hun_on_panel := JanuaryCampaign.settle_arrivals(game, str(hun_block.get("key", "")),
		{"hex": axis_hq_ab_hex})
	expect.call(hun_on_panel.ok, "06 Hungarian maps A/B 变体可在 A/B 图上的集团军级 HQ 格结算")
	# ---- 空置苏军 2 级空军基地（供飞机/标记条目落盘）----
	var sov_base := ""
	for base_hex: Variant in (game.airBases as Dictionary).keys():
		var base: Dictionary = (game.airBases as Dictionary)[base_hex]
		if str(base.get("side", "")) != "soviet" or int(base.get("level", 0)) < 2:
			continue
		var used := 0
		for raw: Variant in (game.aircraft as Dictionary).values():
			if str((raw as Dictionary).get("hex", "")) == str(base_hex):
				used += 1
		if used == 0:
			sov_base = str(base_hex)
			break
	expect.call(sov_base != "", "06 可找到空置的苏军 2 级空军基地作为飞机到达落点")
	# ---- 1944-02-05：any front hq 通道里的飞机条目（Sov IL.4 Naval Torp）按 §3.1b 落空军基地 ----
	game["date"] = "1944-02-05"
	game["activeSide"] = "soviet"
	var il4_block: Dictionary = {}
	for raw: Variant in JanuaryCampaign.arrival_blocks(game):
		for e: Variant in (raw as Dictionary).entries:
			if str((e as Dictionary).get("ref", "")) == "Sov IL.4 Naval Torp":
				il4_block = raw
	var il4_entry: Dictionary = (il4_block["entries"] as Array)[0] if not il4_block.is_empty() else {}
	var il4_units_before := (game.units as Dictionary).size()
	var il4_air_before := (game.aircraft as Dictionary).size()
	var il4_at_hq := JanuaryCampaign.settle_arrivals(game, str(il4_block.get("key", "")), {"hex": hq_hex})
	expect.call(str(il4_entry.get("kind", "")) == "air" and not il4_at_hq.ok
		and il4_at_hq.errorCode == "link:06-arrival-airbase",
		"06 2/5 的 IL.4 是 any front hq 通道里的飞机条目，给 HQ 格被拒（须落本方空军基地）")
	var il4_settled := JanuaryCampaign.settle_arrivals(game, str(il4_block.get("key", "")), {"hex": sov_base})
	var il4_in_air := 0
	for raw: Variant in (game.aircraft as Dictionary).values():
		var piece: Dictionary = raw
		if str(piece.get("ref", "")) == "Sov IL.4 Naval Torp" and str(piece.get("hex", "")) == sov_base:
			il4_in_air += 1
	expect.call(il4_settled.ok and il4_in_air == 1
		and (game.units as Dictionary).size() == il4_units_before
		and (game.aircraft as Dictionary).size() == il4_air_before + 1,
		"06 2/5 IL.4 给本方空军基地格后落 aircraft（不进地面 units）")
	# ---- 2/8 与 3/5 的 Sov Li.2：同 ref 不同日期的两批飞机都必须到场 ----
	var li2_batches := 0
	for li_date: String in ["1944-02-08", "1944-03-05"]:
		game["date"] = li_date
		game["activeSide"] = "soviet"
		var li_block: Dictionary = {}
		for raw: Variant in JanuaryCampaign.arrival_blocks(game):
			for e: Variant in (raw as Dictionary).entries:
				if str((e as Dictionary).get("ref", "")) == "Sov Li.2":
					li_block = raw
		var li_settled := JanuaryCampaign.settle_arrivals(game, str(li_block.get("key", "")), {"hex": sov_base})
		if li_settled.ok and (li_settled.value.placed as Array).size() == 1 \
				and (li_settled.value.skipped as Array).is_empty():
			li2_batches += 1
	var li2_in_air := 0
	for raw: Variant in (game.aircraft as Dictionary).values():
		if str((raw as Dictionary).get("ref", "")) == "Sov Li.2" and str((raw as Dictionary).get("hex", "")) == sov_base:
			li2_in_air += 1
	expect.call(li2_batches == 2 and li2_in_air == 2,
		"06 2/8 与 3/5 两批 Sov Li.2 均按独立架次落 aircraft（同 ref 不跳过）")
	# ---- 2/19 与 3/22 的 Sov Yak.9：any airbase 两批都要落盘 ----
	var yak_batches := 0
	for yak_date: String in ["1944-02-19", "1944-03-22"]:
		game["date"] = yak_date
		game["activeSide"] = "soviet"
		var yak_block: Dictionary = {}
		for raw: Variant in JanuaryCampaign.arrival_blocks(game):
			for e: Variant in (raw as Dictionary).entries:
				if str((e as Dictionary).get("ref", "")) == "Sov Yak.9":
					yak_block = raw
		var yak_settled := JanuaryCampaign.settle_arrivals(game, str(yak_block.get("key", "")), {"hex": sov_base})
		if yak_settled.ok and (yak_settled.value.placed as Array).size() == 1 \
				and (yak_settled.value.skipped as Array).is_empty():
			yak_batches += 1
	var yak_in_air := 0
	for raw: Variant in (game.aircraft as Dictionary).values():
		if str((raw as Dictionary).get("ref", "")) == "Sov Yak.9" and str((raw as Dictionary).get("hex", "")) == sov_base:
			yak_in_air += 1
	expect.call(yak_batches == 2 and yak_in_air == 2,
		"06 2/19 与 3/22 的 Sov Yak.9 两批 any airbase 各自落盘（同 ref 已在场不跳过）")
	# ---- 1944-04-01：8th Air Army 是第三冬苏军 OOA 的撤编（withdraw），不是 any airbase 到达 ----
	game["date"] = "1944-04-01"
	game["activeSide"] = "soviet"
	var marker_block: Dictionary = {}
	for raw: Variant in JanuaryCampaign.arrival_blocks(game):
		for e: Variant in (raw as Dictionary).entries:
			if str((e as Dictionary).get("ref", "")) == "8th Air Army HQ Marker":
				marker_block = raw
	var eight_kinds := {}
	for raw: Variant in (marker_block.get("entries", []) as Array):
		var eight_entry: Dictionary = raw
		var eight_kind := str(eight_entry.get("kind", ""))
		eight_kinds[eight_kind] = int(eight_kinds.get(eight_kind, 0)) + 1
	var markers_before := (game.markers as Array).size()
	var marker_air_before := (game.aircraft as Dictionary).size()
	var marker_units_before := (game.units as Dictionary).size()
	var pool_before_8aa := (game.airPool as Array).size()
	var marker_on_map_before := 0
	for raw: Variant in (game.markers as Array):
		var eight_tile: Dictionary = raw
		if str(eight_tile.get("ref", "")) == "8th Air Army HQ Marker" \
				and str(eight_tile.get("hex", "")) != "":
			marker_on_map_before += 1
	var withdrawn_before := (game.withdrawn as Array).size()
	var marker_settled := JanuaryCampaign.settle_arrivals(game, str(marker_block.get("key", "")))
	var marker_on_map_after := 0
	for raw: Variant in (game.markers as Array):
		var kept_tile: Dictionary = raw
		if str(kept_tile.get("ref", "")) == "8th Air Army HQ Marker" \
				and str(kept_tile.get("hex", "")) != "":
			marker_on_map_after += 1
	var pool_8aa_after := 0
	for raw: Variant in (game.airPool as Array):
		if str((raw as Dictionary).get("ref", "")).ends_with("8th Air Army"):
			pool_8aa_after += 1
	var marker_withdrawn := (marker_settled.value.withdrawn as Array).size() if marker_settled.ok else -1
	var marker_skipped := (marker_settled.value.skipped as Array).size() if marker_settled.ok else -1
	expect.call(str(marker_block.get("channel", "")) == "withdraw"
		and str(marker_block.get("placement", "")) == "withdraw"
		and (marker_block.get("entries", []) as Array).size() == 14
		and int(eight_kinds.get("marker", 0)) == 1 and int(eight_kinds.get("air", 0)) == 13,
		"06 1944-04-01 的 8th Air Army 块为 withdraw（14 条：marker 1 + 飞机 13），不再是 any airbase 到达")
	expect.call(marker_on_map_before == 1 and marker_settled.ok and marker_withdrawn == 12
		and marker_skipped == 8 and marker_on_map_after == 0
		and (game.markers as Array).size() == markers_before - 1 and pool_8aa_after == 0
		and (game.airPool as Array).size() == pool_before_8aa - 11
		and (game.aircraft as Dictionary).size() == marker_air_before
		and (game.units as Dictionary).size() == marker_units_before
		and (game.withdrawn as Array).size() == withdrawn_before + 12,
		"06 1944-04-01 撤编撤掉盘面 8th Air Army HQ Marker 与 airPool 中 11 架 8th Air Army 飞机，不动 aircraft/units；同 ref 余下 8 条（含死堆 2 架 IL.2）记 not-in-play")
	# ---- §14.2a 容量：sov_base 已驻 5 架（IL.4 + 2 Li.2 + 2 Yak.9），合成注入 6 架 IL.2 的 any airbase 块超容量被拒 ----
	var il2_unit_id := ""
	for raw_id: Variant in (game.openingUnitDefinitions as Dictionary).keys():
		var il2_definition: Dictionary = game.openingUnitDefinitions[raw_id]
		if str(il2_definition.get("name", "")) == "Sov IL.2 8th Air Army":
			il2_unit_id = str(raw_id)
			break
	var il2_blocks: Array = (game.arrivalsByDate as Dictionary).get("1944-04-01", [])
	var il2_index := il2_blocks.size()
	var il2_entries: Array = []
	for n in 6:
		il2_entries.append({"ref": "Sov IL.2 8th Air Army", "unitId": il2_unit_id, "note": "容量用例合成注入"})
	il2_blocks.append({"turn": 20, "phase": "reinforce", "side": "soviet", "channel": "any airbase",
		"date": "1944-04-01", "raw_date": "Apr 1, 1944", "entries": il2_entries, "source_db": "ttw"})
	var il2_key := Arrivals.block_key(il2_blocks[il2_index], il2_index)
	var il2_count := 0
	for raw: Variant in JanuaryCampaign.arrival_blocks(game):
		if str((raw as Dictionary).get("key", "")) != il2_key:
			continue
		for e: Variant in (raw as Dictionary).entries:
			if str((e as Dictionary).get("kind", "")) == "air":
				il2_count += int((e as Dictionary).get("qty", 1))
	var il2_at_base := JanuaryCampaign.settle_arrivals(game, il2_key, {"hex": sov_base})
	expect.call(il2_unit_id != "" and il2_count == 6
		and il2_at_base.get("errorCode", "") == "link:06-arrival-airbase-capacity",
		"06 合成注入 6 架 IL.2 的 any airbase 块在已驻 5 架的 2 级基地超 §14.2a 容量被拒")


static func _merged_scene(g: Dictionary, date: String, side: String) -> void:
	g["date"] = date
	g["activeSide"] = side


static func _merged_block(g: Dictionary, date: String, side: String, placement: String = "",
		contains_text: String = "") -> Dictionary:
	_merged_scene(g, date, side)
	for raw: Variant in MergedCampaign.arrival_blocks(g, side):
		var block: Dictionary = raw
		if placement != "" and str(block.get("placement", "")) != placement:
			continue
		if contains_text != "":
			var hit := false
			for raw_entry: Variant in block.get("entries", []):
				var entry: Dictionary = raw_entry
				if str(entry.get("ref", "")) == contains_text or str(entry.get("note", "")) == contains_text:
					hit = true
					break
			if not hit:
				continue
		return block
	return {}


static func _merged_hq_hex(g: Dictionary, side: String, front: bool, want_qualified: bool,
		want_panel: String = "") -> String:
	var good := {}
	var bad := {}
	var board: Dictionary = g.board
	for raw: Variant in (g.units as Dictionary).values():
		var unit: Dictionary = raw
		var hex := str(unit.get("hex", ""))
		var ref := str(unit.get("ref", ""))
		if hex == "" or str(unit.get("side", "")) != side or not ref.contains("HQ"):
			continue
		if MergedCampaign._enemy_combat_at(g, hex, side):
			continue
		var level := Arrivals.hq_level(ref)
		var qualified := Arrivals.hq_site_ok(side, level) and (level == "front") == front
		if qualified:
			good[hex] = true
		else:
			bad[hex] = true
	var pool: Dictionary = good if want_qualified else bad
	var other: Dictionary = bad if want_qualified else good
	for raw_hex: Variant in pool:
		var hex := str(raw_hex)
		if other.has(hex):
			continue
		if want_panel != "":
			var in_ab := Arrivals.hex_in_panels(board, hex, ["A", "B"])
			if (want_panel == "AB") != in_ab:
				continue
		return hex
	return ""


static func _merged_airbase_hex(g: Dictionary, side: String, prefer_empty: bool = false) -> String:
	if not g.get("airBases") is Dictionary:
		return ""
	var bases: Dictionary = g.airBases
	for raw_hex: Variant in bases:
		var base: Dictionary = bases[raw_hex]
		if str(base.get("side", "")) != side or int(base.get("level", 0)) <= 0:
			continue
		var used := 0
		for raw_plane: Variant in (g.aircraft as Dictionary).values():
			if str((raw_plane as Dictionary).get("hex", "")) == str(raw_hex):
				used += 1
		if used >= Arrivals.airbase_capacity(int(base.get("level", 0))):
			continue
		if prefer_empty and used > 0:
			continue
		return str(raw_hex)
	return ""


static func _merged_city_hex(g: Dictionary, side: String, exclude: String = "") -> String:
	var board: Dictionary = g.board
	for raw_hex: Variant in (board.hexes as Dictionary).keys():
		var hex := str(raw_hex)
		if hex == exclude:
			continue
		var cell: Dictionary = (board.hexes as Dictionary)[hex]
		if not bool(cell.get("on_map", true)):
			continue
		if str(cell.get("city_level", "")) not in ["Village", "Minor City", "Major City"]:
			continue
		if MergedCampaign._enemy_combat_at(g, hex, side):
			continue
		return hex
	return ""


static func _merged_non_detrainable_hex(g: Dictionary, side: String) -> String:
	var board: Dictionary = g.board
	for raw_hex: Variant in (board.hexes as Dictionary).keys():
		var hex := str(raw_hex)
		var cell: Dictionary = (board.hexes as Dictionary)[hex]
		if not bool(cell.get("on_map", true)):
			continue
		if str(cell.get("city_level", "")) in ["Village", "Minor City", "Major City"]:
			continue
		if MergedCampaign._enemy_combat_at(g, hex, side):
			continue
		if MergedCampaign._front_hq_at(g, hex):
			continue
		return hex
	return ""


static func _merged_enemy_combat_hex(g: Dictionary, side: String) -> String:
	for raw: Variant in (g.units as Dictionary).values():
		var unit: Dictionary = raw
		var hex := str(unit.get("hex", ""))
		if hex == "" or str(unit.get("side", "")) == side:
			continue
		if bool(unit.get("combat", false)) and not bool(unit.get("destroyed", false)) \
				and not bool(unit.get("eliminated", false)):
			return hex
	return ""


static func _merged_refusal_code(placement: String) -> String:
	var refusal: Variant = MergedArrivals.refusal(placement)
	return str((refusal as Dictionary).get("code", "")) if refusal is Dictionary else ""


static func _merged_arrival_settlement_cases(expect: Callable) -> void:
	# ---- 规则模块：印刷 channel 分类、拒绝口径、点名格与 Hungarian A/B 图限定 ----
	expect.call(MergedArrivals.placement_of("Any Front HQ") == "front-hq"
		and MergedArrivals.placement_of("Any Army or Army Group HQ") == "army-hq"
		and MergedArrivals.placement_of("Any Army or Army Group HQ (Hungarian units on maps A/B)") == "army-hq"
		and MergedArrivals.placement_of("At any Air Base") == "airbase"
		and MergedArrivals.placement_of("any airbase") == "airbase"
		and MergedArrivals.placement_of("kherson d14.03") == "fixed-hex"
		and MergedArrivals.placement_of("At any detrainable hex") == "detrainable"
		and MergedArrivals.placement_of("rvgk 1 or 2") == "rvgk"
		and MergedArrivals.placement_of("add to dead pile") == "deadpile"
		and MergedArrivals.placement_of("available") == "available"
		and MergedArrivals.placement_of("special arrival") == "variable"
		and MergedArrivals.placement_of("Lviv or within 10 hexes of Lviv, western map edge (optional rule 4.1)") == "optional"
		and MergedArrivals.placement_of("Deploy") == "deploy"
		and MergedArrivals.placement_of("Any north map-edge road hex west of the AGN marker") == "unsupported"
		and MergedArrivals.placement_of("Any Front HQ", "withdraw") == "withdraw"
		and MergedArrivals.placement_of("variable", "reinforce", true) == "conditional"
		and MergedArrivals.placement_of("unknown channel") == "",
		"合并到达规则把三快照印刷 channel 大小写无关地归到核心落盘类别，撤编阶段与 condition 优先")
	expect.call(MergedArrivals.needs_choice("front-hq") and MergedArrivals.needs_choice("army-hq")
		and MergedArrivals.needs_choice("airbase") and MergedArrivals.needs_choice("fixed-hex")
		and MergedArrivals.needs_choice("detrainable") and MergedArrivals.needs_choice("rvgk")
		and not MergedArrivals.needs_choice("withdraw") and not MergedArrivals.needs_choice("deadpile")
		and not MergedArrivals.needs_choice("available") and not MergedArrivals.needs_choice("variable"),
		"合并到达规则区分需选格/选盒类别与免选择类别")
	expect.call(_merged_refusal_code("") == "link:campaign-arrival-channel"
		and _merged_refusal_code("conditional") == "link:campaign-arrival-conditional"
		and _merged_refusal_code("variable") == "link:campaign-arrival-variable"
		and _merged_refusal_code("optional") == "link:campaign-arrival-optional"
		and _merged_refusal_code("deploy") == "link:campaign-arrival-deploy"
		and _merged_refusal_code("unsupported") == "link:campaign-arrival-unsupported"
		and MergedArrivals.refusal("army-hq") == null,
		"合并到达规则对空 channel/条件块/variable/可选/Deploy/未接线渠道给出独立拒绝码，核心渠道放行")
	expect.call(MergedArrivals.fixed_hex_tokens("kherson d14.03") == ["D14.03"]
		and MergedArrivals.fixed_hex_tokens("A1.10 or A9.01") == ["A1.10", "A9.01"]
		and MergedArrivals.panels_for("Any Army or Army Group HQ (Hungarian units on maps A/B)",
			[{"ref": "Hun 2.Pz Div"}]) == ["A", "B"]
		and MergedArrivals.panels_for("Any Army or Army Group HQ (Hungarian units on maps A/B)",
			[{"ref": "Ge 8 Jg Bde"}]).is_empty(),
		"合并到达规则解析点名格 token，且仅当 Hungarian 变体块内确有 Hun 条目时施加 A/B 图限定")

	var g: Dictionary = Setup.open_merged("tfb-ttw", "september", 4321).value
	var board: Dictionary = g.board
	var ax_hq := _merged_hq_hex(g, "axis", false, true)
	var ax_bad_hq := _merged_hq_hex(g, "axis", false, false)
	var sov_hq := _merged_hq_hex(g, "soviet", true, true)
	var sov_bad_hq := _merged_hq_hex(g, "soviet", true, false)
	expect.call(ax_hq != "" and ax_bad_hq != "" and sov_hq != "" and sov_bad_hq != ""
		and ax_hq != sov_hq, "9 月合并初设盘面可找到合格/不合格的双方 HQ 格用于落点校验")

	# ---- 9/26 轴心 any army or army group hq：HQ 校验、sourceDb 落盘、重复结算拒绝 ----
	var ax_block := _merged_block(g, "1943-09-26", "axis", "army-hq")
	var ax_key := str(ax_block.get("key", ""))
	var ax_units_before := (g.units as Dictionary).size()
	var ax_placed_before := int(g.placedUnitCount)
	var ax_bad_hex := MergedCampaign.settle_arrivals(g, ax_key, {"hex": "ZZ99.99"})
	expect.call(not ax_block.is_empty() and str(ax_block.get("sourceDb", "")) == "ttw"
		and str(ax_block.get("channel", "")) == "any army or army group hq"
		and (ax_block.get("entries", []) as Array).size() == 2,
		"9/26 轴心任何集团军/集团军群 HQ 到达块 2 条（1 个编制汇总 + 1 个可落盘营）")
	expect.call(not ax_bad_hex.ok and ax_bad_hex.errorCode == "link:campaign-arrival-hex"
		and str(g.date) == "1943-09-26" and (g.arrivalLog as Dictionary).is_empty(),
		"落点不是盘面格时按 link:campaign-arrival-hex 拒绝且不改写状态")
	var ax_wrong_hq := MergedCampaign.settle_arrivals(g, ax_key, {"hex": ax_bad_hq})
	expect.call(not ax_wrong_hq.ok and ax_wrong_hq.errorCode == "link:campaign-arrival-hq"
		and (g.units as Dictionary).size() == ax_units_before and int(g.placedUnitCount) == ax_placed_before
		and (g.arrivalLog as Dictionary).is_empty(),
		"9/26 轴心到达落到非集团军/集团军群级 HQ 格被拒且失败不落盘")
	var ax_ok := MergedCampaign.settle_arrivals(g, ax_key, {"hex": ax_hq})
	var ax_placed: Array = ax_ok.value.placed if ax_ok.ok else []
	var ax_id := str((ax_placed[0] as Dictionary).get("id", "")) if ax_placed.size() == 1 else ""
	var ax_unit: Dictionary = (g.units as Dictionary).get(ax_id, {}) if ax_id != "" else {}
	var ax_last_log: Dictionary = (g.historyLog as Array)[-1] if (g.historyLog as Array).size() > 0 else {}
	expect.call(ax_ok.ok and ax_placed.size() == 1 and (ax_ok.value.skipped as Array).size() == 1
		and str((ax_placed[0] as Dictionary).get("ref", "")) == "Ge 2.Pz II-3 Pz Bn"
		and str((ax_ok.value.skipped[0] as Dictionary).get("reason", "")) == "not-a-counter"
		and str(ax_unit.get("hex", "")) == ax_hq and str(ax_unit.get("status", "")) == "on-map"
		and str(ax_unit.get("source", "")) == "link:campaign-arrival"
		and str(ax_unit.get("sourceDb", "")) == "ttw" and str(ax_unit.get("work", "")) == "third-winter"
		and str(ax_unit.get("arrivedOn", "")) == "1943-09-26" and str(ax_unit.get("arrivalKey", "")) == ax_key
		and (g.units as Dictionary).size() == ax_units_before + 1 and int(g.placedUnitCount) == ax_placed_before + 1
		and (g.arrivalLog as Dictionary).has(ax_key)
		and str(ax_last_log.get("event", "")) == "arrivals" and int((ax_ok.value as Dictionary).get("applied", 0)) == 1,
		"9/26 轴心到达可在集团军 HQ 格落盘 1 个单位（编制汇总跳过），sourceDb/work/arrivalKey 落盘齐全并记账")
	var ax_repeat := MergedCampaign.settle_arrivals(g, ax_key, {"hex": ax_hq})
	expect.call(not ax_repeat.ok and ax_repeat.errorCode == "link:campaign-arrival-stale",
		"已结算的到达块再次结算按 link:campaign-arrival-stale 拒绝")

	# ---- 9/26 轴心 at any detrainable hex：敌方战斗单位格/非可卸车格拒绝、城市格落 Supply Point ----
	var sp_block := _merged_block(g, "1943-09-26", "axis", "detrainable")
	var sp_key := str(sp_block.get("key", ""))
	var city_hex := _merged_city_hex(g, "axis")
	var non_detrainable := _merged_non_detrainable_hex(g, "axis")
	var enemy_hex := _merged_enemy_combat_hex(g, "axis")
	expect.call(not sp_block.is_empty() and city_hex != "" and non_detrainable != "" and enemy_hex != ""
		and city_hex != enemy_hex and non_detrainable != enemy_hex,
		"9/26 轴心可卸车到达可用城市格/非可卸车格/敌战斗单位格用例格齐全")
	var sp_pool_before := (g.arrivalPool as Array).size()
	var sp_enemy := MergedCampaign.settle_arrivals(g, sp_key, {"hex": enemy_hex})
	expect.call(not sp_enemy.ok and sp_enemy.errorCode == "link:campaign-arrival-enemy-hex"
		and (g.arrivalPool as Array).size() == sp_pool_before and not (g.arrivalLog as Dictionary).has(sp_key),
		"到达落点含敌方战斗单位时按 §13.6b link:campaign-arrival-enemy-hex 拒绝")
	var sp_bad := MergedCampaign.settle_arrivals(g, sp_key, {"hex": non_detrainable})
	expect.call(not sp_bad.ok and sp_bad.errorCode == "link:campaign-arrival-detrainable"
		and (g.arrivalPool as Array).size() == sp_pool_before,
		"at any detrainable hex 落到非城市且无方面军 HQ 的格被拒")
	var sp_ok := MergedCampaign.settle_arrivals(g, sp_key, {"hex": city_hex})
	var sp_pool_entry: Dictionary = (sp_ok.value.pooled[0] as Dictionary) if sp_ok.ok and (sp_ok.value.pooled as Array).size() == 1 else {}
	expect.call(sp_ok.ok and (g.arrivalPool as Array).size() == sp_pool_before + 1
		and str(sp_pool_entry.get("ref", "")) == "Supply Point" and int(sp_pool_entry.get("qty", -1)) == 4
		and str(sp_pool_entry.get("hex", "")) == city_hex and str(sp_pool_entry.get("reason", "")) == "resource"
		and str(((g.arrivalPool as Array)[-1] as Dictionary).get("ref", "")) == "Supply Point",
		"at any detrainable hex 落到城市格后 Supply Point 按印刷 4 SP 记入 arrivalPool 而不进 units")

	# ---- 9/26 苏军 Any Front HQ：方面军级 HQ 判据、TFB sourceDb、失败原子性 ----
	var sf_block := _merged_block(g, "1943-09-26", "soviet", "front-hq")
	var sf_key := str(sf_block.get("key", ""))
	var sf_units_before := (g.units as Dictionary).size()
	var sf_placed_before := int(g.placedUnitCount)
	var sf_bad := MergedCampaign.settle_arrivals(g, sf_key, {"hex": sov_bad_hq})
	expect.call(not sf_block.is_empty() and str(sf_block.get("sourceDb", "")) == "tfb"
		and not sf_bad.ok and sf_bad.errorCode == "link:campaign-arrival-hq"
		and (g.units as Dictionary).size() == sf_units_before and int(g.placedUnitCount) == sf_placed_before,
		"9/26 苏军方面军 HQ 到达落到集团军级 HQ 格被拒且不落盘")
	var sf_ok := MergedCampaign.settle_arrivals(g, sf_key, {"hex": sov_hq})
	var sf_placed: Array = sf_ok.value.placed if sf_ok.ok else []
	var sf_all_ok: bool = sf_ok.ok and sf_placed.size() == 2 and (sf_ok.value.skipped as Array).is_empty()
	if sf_all_ok:
		for raw: Variant in sf_placed:
			var unit: Dictionary = (g.units as Dictionary).get(str((raw as Dictionary).get("id", "")), {})
			if str(unit.get("hex", "")) != sov_hq or str(unit.get("sourceDb", "")) != "tfb" \
					or str(unit.get("work", "")) != "tfb":
				sf_all_ok = false
	expect.call(sf_all_ok and (g.units as Dictionary).size() == sf_units_before + 2
		and int(g.placedUnitCount) == sf_placed_before + 2,
		"9/26 苏军 Any Front HQ 可在方面军 HQ 格落盘 2 个 TFB 单位并保留 sourceDb=tfb/work=tfb")

	# ---- 条件块 / 无 ref 纯点数补偿块 / 补员解析 ----
	var cond_block := _merged_block(g, "1943-09-26", "soviet", "conditional")
	var cond_key := str(cond_block.get("key", ""))
	var cond_res := MergedCampaign.settle_arrivals(g, cond_key, {"hex": sov_hq})
	expect.call(not cond_block.is_empty() and not cond_res.ok
		and cond_res.errorCode == "link:campaign-arrival-conditional"
		and not (g.arrivalLog as Dictionary).has(cond_key),
		"带 condition 的到达块按 link:campaign-arrival-conditional 显式拒绝且不记账")
	var grant_block := _merged_block(g, "1943-10-12", "soviet", "front-hq", "src: 2 Truck Points")
	var grant_key := str(grant_block.get("key", ""))
	var grants_before := (g.arrivalGrants as Array).size()
	var grant_ok := MergedCampaign.settle_arrivals(g, grant_key, {})
	var grant_rec: Dictionary = (grant_ok.value.grants[0] as Dictionary) if grant_ok.ok and (grant_ok.value.grants as Array).size() == 1 else {}
	expect.call(not grant_block.is_empty() and grant_ok.ok and (grant_block.get("entries", []) as Array).size() == 1
		and (g.arrivalGrants as Array).size() == grants_before + 1
		and str(grant_rec.get("grant", "")) == "truck-points" and int(grant_rec.get("qty", 0)) == 2
		and str(grant_rec.get("side", "")) == "soviet" and str(grant_rec.get("sourceDb", "")) == "tfb"
		and str(grant_rec.get("ref", "")) == "" and str((grant_ok.value as Dictionary).get("hex", "")).is_empty(),
		"无 ref 的纯 Truck Points 补偿块无需选格，按 2 点记入 arrivalGrants 且不误报无落点")
	var p_eq := MergedCampaign._grant_of({"kind": "rp", "note": "src: 1x AR5 Eq"})
	var p_pax := MergedCampaign._grant_of({"kind": "rp", "note": "src: 2x Pax"})
	var p_wagon := MergedCampaign._grant_of({"kind": "event", "note": "src: 3 Wagon Points"})
	var p_mix := MergedCampaign._grant_of({"kind": "rp", "note": "src: Receive 2x Eq4 and 4x Pax"})
	expect.call(str(p_eq.get("grant", "")) == "equipment" and int(p_eq.get("armorRating", 0)) == 5
		and int(p_eq.get("qty", 0)) == 1 and str(p_pax.get("grant", "")) == "pax" and int(p_pax.get("qty", 0)) == 2
		and str(p_wagon.get("grant", "")) == "wagon-points" and int(p_wagon.get("qty", 0)) == 3
		and p_mix.is_empty(),
		"无 ref 补偿解析覆盖 AR5 Eq / Pax / 无 kind 的 Wagon Points，混合 Pax+Eq 条目显式不解析")

	# ---- 10/8 RVGK：缺盒/非法盒拒绝、盒内落盘不占盘面计数 ----
	var rv_block := _merged_block(g, "1943-10-08", "soviet", "rvgk")
	var rv_key := str(rv_block.get("key", ""))
	var rv_units_before := (g.units as Dictionary).size()
	var rv_placed_before := int(g.placedUnitCount)
	var rv_boxed_before := int(g.boxedUnitCount)
	var rv_missing := MergedCampaign.settle_arrivals(g, rv_key, {})
	var rv_bad_box := MergedCampaign.settle_arrivals(g, rv_key, {"box": "RVGK-3"})
	expect.call(not rv_block.is_empty() and not rv_missing.ok and rv_missing.errorCode == "link:campaign-arrival-box"
		and not rv_bad_box.ok and rv_bad_box.errorCode == "link:campaign-arrival-box"
		and (g.units as Dictionary).size() == rv_units_before
		and not (g.rvgkBoxes as Dictionary).get("RVGK-3") is Array,
		"RVGK 到达缺盒号或盒号非 RVGK-1/RVGK-2 被拒且不创建非法盒")
	var rv_ok := MergedCampaign.settle_arrivals(g, rv_key, {"box": "RVGK-1"})
	var rv_placed: Array = rv_ok.value.placed if rv_ok.ok else []
	var rv_all_ok: bool = rv_ok.ok and rv_placed.size() == 6 and (rv_ok.value.skipped as Array).size() == 1
	if rv_all_ok:
		for raw: Variant in rv_placed:
			var piece: Dictionary = (g.units as Dictionary).get(str((raw as Dictionary).get("id", "")), {})
			if str(piece.get("status", "")) != "box" or str(piece.get("rvgkBox", "")) != "RVGK-1" \
					or str(piece.get("hex", "")) != "" or str(piece.get("sourceDb", "")) != "ttw" \
					or str(piece.get("work", "")) != "third-winter":
				rv_all_ok = false
	expect.call(rv_all_ok and (g.units as Dictionary).size() == rv_units_before + 6
		and (g.rvgkBoxes["RVGK-1"] as Array).size() >= 6 and int(g.boxedUnitCount) == rv_boxed_before + 6
		and int(g.placedUnitCount) == rv_placed_before and str((rv_ok.value.skipped[0] as Dictionary).get("reason", "")) == "not-a-counter",
		"RVGK-1 到达 6 个地面单位入盒（status=box/hex 空/不增 placedUnitCount），编制汇总条目跳过")

	# ---- 10/8 deadpile / 预备队 available / 其他标记池 ----
	var dead_block := _merged_block(g, "1943-10-08", "axis", "deadpile")
	var dead_before := (g.deadPile as Array).size()
	var dead_units_before := (g.units as Dictionary).size()
	var dead_ok := MergedCampaign.settle_arrivals(g, str(dead_block.get("key", "")), {})
	var dead_last: Dictionary = (g.deadPile as Array)[-1] if dead_ok.ok and (g.deadPile as Array).size() > dead_before else {}
	expect.call(dead_ok.ok and (g.deadPile as Array).size() == dead_before + 1
		and str(dead_last.get("ref", "")) == "Ge 14.Pz II-36 Pz Bn" and str(dead_last.get("side", "")) == "axis"
		and str(dead_last.get("source_db", "")) == "ttw" and (g.units as Dictionary).size() == dead_units_before
		and (dead_ok.value.skipped as Array).size() == 1,
		"add to dead pile 把 TTW 单位记入 deadPile（不进 units），编制汇总条目跳过")
	var sov_res_block := _merged_block(g, "1943-12-15", "soviet", "available")
	var res_before := int((g.reserveMarkers as Dictionary).get("soviet", 0))
	var sov_res_ok := MergedCampaign.settle_arrivals(g, str(sov_res_block.get("key", "")), {})
	expect.call(sov_res_ok.ok and int((g.reserveMarkers as Dictionary).get("soviet", 0)) == res_before + 1,
		"TTW Available 块的 Sov Reserve 标记累加到 reserveMarkers.soviet")
	var ax_res_block := _merged_block(g, "1943-12-22", "axis", "available")
	var ax_res_before := int((g.reserveMarkers as Dictionary).get("axis", 0))
	var ax_res_ok := MergedCampaign.settle_arrivals(g, str(ax_res_block.get("key", "")), {})
	expect.call(ax_res_ok.ok and int((g.reserveMarkers as Dictionary).get("axis", 0)) == ax_res_before + 1
		and str((ax_res_block.entries[0] as Dictionary).get("kind", "")) == "marker"
		and str((ax_res_block.entries[0] as Dictionary).get("ref", "")) == "",
		"TFB Available 块无 ref 的 Reserve marker 按备注识别并累加到 reserveMarkers.axis")
	var ext_block := _merged_block(g, "1944-01-01", "soviet", "available", "Supply Extender - Truck 20MP")
	var ext_pool_before := (g.arrivalPool as Array).size()
	var ext_markers_before := (g.markers as Array).size()
	var ext_ok := MergedCampaign.settle_arrivals(g, str(ext_block.get("key", "")), {})
	var ext_last: Dictionary = (g.arrivalPool as Array)[-1] if ext_ok.ok and (g.arrivalPool as Array).size() > ext_pool_before else {}
	expect.call(ext_ok.ok and (g.arrivalPool as Array).size() == ext_pool_before + 1
		and (g.markers as Array).size() == ext_markers_before
		and str(ext_last.get("ref", "")) == "Supply Extender - Truck 20MP" and str(ext_last.get("kind", "")) == "marker"
		and str(ext_last.get("channel", "")) == "available",
		"Available 非预备队标记（Supply Extender）记入 arrivalPool 而不落在盘面 markers")

	# ---- 4/8 Hungarian A/B 图变体：非 A/B HQ 拒绝、A/B HQ 落盘 ----
	var hun_block := _merged_block(g, "1944-04-08", "axis", "army-hq", "Hun 2.Pz Div")
	var hun_key := str(hun_block.get("key", ""))
	var hun_ab_hq := _merged_hq_hex(g, "axis", false, true, "AB")
	var hun_non_hq := _merged_hq_hex(g, "axis", false, true, "NONAB")
	var hun_units_before := (g.units as Dictionary).size()
	var hun_wrong := MergedCampaign.settle_arrivals(g, hun_key, {"hex": hun_non_hq})
	expect.call(not hun_block.is_empty() and (hun_block.entries as Array).size() == 8
		and MergedArrivals.panels_for(str(hun_block.channel), hun_block.entries) == ["A", "B"]
		and hun_ab_hq != "" and hun_non_hq != ""
		and not hun_wrong.ok and hun_wrong.errorCode == "link:campaign-arrival-panel"
		and (g.units as Dictionary).size() == hun_units_before,
		"4/8 轴心 Hungarian A/B 变体落到非 A/B 图集团军 HQ 格被拒且不落盘")
	var hun_ok := MergedCampaign.settle_arrivals(g, hun_key, {"hex": hun_ab_hq})
	var hun_placed: Array = hun_ok.value.placed if hun_ok.ok else []
	var hun_all_ok: bool = hun_ok.ok and hun_placed.size() + (hun_ok.value.skipped as Array).size() == 8
	if hun_all_ok:
		for raw: Variant in hun_placed:
			var unit: Dictionary = (g.units as Dictionary).get(str((raw as Dictionary).get("id", "")), {})
			if str(unit.get("hex", "")) != hun_ab_hq or str(unit.get("sourceDb", "")) != "ttw" \
					or str(unit.get("work", "")) != "third-winter":
				hun_all_ok = false
	expect.call(hun_all_ok and (g.units as Dictionary).size() == hun_units_before + hun_placed.size(),
		"4/8 Hungarian A/B 变体落到 A/B 图集团军 HQ 格后剩余条目落盘，编制汇总跳过")

	# ---- 10/1 kherson d14.03 点名格 ----
	var kh_block := _merged_block(g, "1943-10-01", "axis", "fixed-hex")
	var kh_hex := Map.to_world(board, "third-winter", "D14.03")
	var kh_wrong_hex := _merged_city_hex(g, "axis", kh_hex)
	var kh_units_before := (g.units as Dictionary).size()
	var kh_wrong := MergedCampaign.settle_arrivals(g, str(kh_block.get("key", "")), {"hex": kh_wrong_hex})
	expect.call(not kh_block.is_empty() and kh_hex != "" and (board.hexes as Dictionary).has(kh_hex)
		and kh_wrong_hex != "" and kh_wrong_hex != kh_hex
		and not kh_wrong.ok and kh_wrong.errorCode == "link:campaign-arrival-fixed-hex"
		and (g.units as Dictionary).size() == kh_units_before,
		"kherson d14.03 到达落到非点名格（另一城市）被拒，落点投影到世界格 %s 一致" % kh_hex)
	var kh_ok := MergedCampaign.settle_arrivals(g, str(kh_block.get("key", "")), {"hex": kh_hex})
	var kh_placed: Array = kh_ok.value.placed if kh_ok.ok else []
	var kh_all_ok: bool = kh_ok.ok and kh_placed.size() == 3
	if kh_all_ok:
		for raw: Variant in kh_placed:
			var unit: Dictionary = (g.units as Dictionary).get(str((raw as Dictionary).get("id", "")), {})
			if str(unit.get("hex", "")) != kh_hex:
				kh_all_ok = false
	expect.call(kh_all_ok and (g.units as Dictionary).size() == kh_units_before + 3,
		"kherson d14.03 点名格解析为世界格 %s 后落盘 3 个地面单位" % kh_hex)

	# ---- 1/22 轴心混合块：通道含飞机时另给 airHex，地面落 HQ、飞机落基地 ----
	var mix_block := _merged_block(g, "1944-01-22", "axis", "army-hq", "Ge Fw.190F")
	var mix_key := str(mix_block.get("key", ""))
	var mix_hq := _merged_hq_hex(g, "axis", false, true)
	var mix_base := _merged_airbase_hex(g, "axis")
	var mix_units_before := (g.units as Dictionary).size()
	var mix_air_before := (g.aircraft as Dictionary).size()
	var mix_missing_air := MergedCampaign.settle_arrivals(g, mix_key, {"hex": mix_hq})
	expect.call(not mix_block.is_empty() and (mix_block.entries as Array).size() == 3
		and mix_hq != "" and mix_base != ""
		and not mix_missing_air.ok and mix_missing_air.errorCode == "link:campaign-arrival-airbase"
		and (g.units as Dictionary).size() == mix_units_before
		and (g.aircraft as Dictionary).size() == mix_air_before
		and not (g.arrivalLog as Dictionary).has(mix_key),
		"1/22 轴心 any army or army group hq 混合块含 Fw.190F，缺 airHex 按 link:campaign-arrival-airbase 拒绝")
	var mix_ok := MergedCampaign.settle_arrivals(g, mix_key, {"hex": mix_hq, "airHex": mix_base})
	var mix_ground_ok: bool = mix_ok.ok and (g.units as Dictionary).size() == mix_units_before + 2
	var mix_air_ok: bool = mix_ok.ok and (g.aircraft as Dictionary).size() == mix_air_before + 1
	var mix_air_piece: Dictionary = {}
	if mix_ok.ok:
		for raw: Variant in (mix_ok.value.placed as Array):
			var entry: Dictionary = raw
			if str(entry.get("id", "")).begins_with("mc:a:r:"):
				mix_air_piece = (g.aircraft as Dictionary).get(str(entry.get("id", "")), {})
			else:
				var unit: Dictionary = (g.units as Dictionary).get(str(entry.get("id", "")), {})
				if str(unit.get("hex", "")) != mix_hq or str(unit.get("sourceDb", "")) != "ttw":
					mix_ground_ok = false
		if str(mix_air_piece.get("hex", "")) != mix_base or str(mix_air_piece.get("ref", "")) != "Ge Fw.190F" \
				or str(mix_air_piece.get("placement", "")) != "hex" or str(mix_air_piece.get("status", "")) != "on-map" \
				or str(mix_air_piece.get("sourceDb", "")) != "ttw" or str(mix_air_piece.get("work", "")) != "third-winter":
			mix_air_ok = false
	expect.call(mix_ground_ok and mix_air_ok
		and str((mix_ok.value as Dictionary).get("hex", "")) == mix_hq
		and str((mix_ok.value as Dictionary).get("airHex", "")) == mix_base
		and (mix_ok.value.placed as Array).size() == 3,
		"1/22 混合块给齐 hex/airHex 后 2 个地面单位落 HQ 格、Fw.190F 落基地并写入 aircraft")

	# ---- 9 月 TFB 撤编 Ge 12.Pz Div 按编制前缀展开 + 无 ref Truck Points 撤编记账 ----
	var exp_block := _merged_block(g, "1944-01-19", "axis", "withdraw", "Ge 12.Pz Div")
	var exp_key := str(exp_block.get("key", ""))
	var exp_refs: Array = []
	for raw: Variant in (g.units as Dictionary).values():
		var unit: Dictionary = raw
		if str(unit.get("ref", "")).begins_with("Ge 12.Pz ") and str(unit.get("status", "")) == "on-map":
			exp_refs.append(str(unit.get("id", "")))
	var exp_ok := MergedCampaign.settle_arrivals(g, exp_key, {})
	var exp_withdrawn_ok: bool = exp_ok.ok and exp_refs.size() >= 1
	if exp_withdrawn_ok:
		for id: String in exp_refs:
			var unit: Dictionary = (g.units as Dictionary).get(id, {})
			if str(unit.get("status", "")) != "withdrawn" or str(unit.get("hex", "")) != "":
				exp_withdrawn_ok = false
	var exp_point_ok := false
	if exp_ok.ok:
		for raw: Variant in (exp_ok.value.withdrawn as Array):
			var rec: Dictionary = raw
			if str(rec.get("ref", "")) == "" and str(rec.get("grant", "")) == "truck-points" \
					and int(rec.get("qty", 0)) == 2:
				exp_point_ok = true
	expect.call(not exp_block.is_empty() and exp_withdrawn_ok and exp_point_ok,
		"9 月 TFB withdraw 块按 Ge 12.Pz 编制前缀展开撤出子单位，并把无 ref 的 2 Truck Points 记入撤离台账")

	# ---- 9 月 1/1 无 ref 的 3 Wagon Points 撤编条目 ----
	var wp_block := _merged_block(g, "1944-01-01", "soviet", "withdraw", "src: 3 Wagon Points")
	var wp_ok := MergedCampaign.settle_arrivals(g, str(wp_block.get("key", "")), {})
	var wp_grant_ok := false
	if wp_ok.ok:
		for raw: Variant in (wp_ok.value.withdrawn as Array):
			var rec: Dictionary = raw
			if str(rec.get("ref", "")) == "" and str(rec.get("grant", "")) == "wagon-points" \
					and int(rec.get("qty", 0)) == 3:
				wp_grant_ok = true
	expect.call(not wp_block.is_empty() and wp_ok.ok and wp_grant_ok,
		"9/1/1 苏军 withdraw 块中无 kind 的 3 Wagon Points 条目按 grant 记入撤离台账而非整块拒绝")

	# ---- 1 月 TTW 撤编精确同 ref、4/1 8th Air Army HQ Marker 不重复落盘、4/1 大撤编块 ----
	var gj: Dictionary = Setup.open_merged("tfb-ttw", "january", 4321).value
	var jan_block := _merged_block(gj, "1944-01-26", "soviet", "withdraw", "Sov 137 Rifle Div")
	var jan_key := str(jan_block.get("key", ""))
	var jan_placed_before := int(gj.placedUnitCount)
	var jan_win_before := (gj.withdrawn as Array).size()
	var jan_ok := MergedCampaign.settle_arrivals(gj, jan_key, {})
	var jan_unit_ok := false
	if jan_ok.ok:
		for raw: Variant in (gj.units as Dictionary).values():
			var unit: Dictionary = raw
			if str(unit.get("ref", "")) == "Sov 137 Rifle Div":
				jan_unit_ok = str(unit.get("status", "")) == "withdrawn" and str(unit.get("hex", "")) == ""
	expect.call(not jan_block.is_empty() and str(jan_block.get("sourceDb", "")) == "ttw"
		and jan_ok.ok and (jan_ok.value.withdrawn as Array).size() == 1
		and (jan_ok.value.skipped as Array).size() == 10 and int(gj.placedUnitCount) == jan_placed_before - 1
		and (gj.withdrawn as Array).size() == jan_win_before + 1 and jan_unit_ok,
		"1 月 1/26 TTW withdraw 按精确 ref 撤出盘面 Sov 137 Rifle Div，其余 10 条记 not-in-play")
	# ---- 4/1 TTW 撤编块：第 8 航空军 HQ 标记与 13 架飞机按 TTW 01 OOA 撤出，与同日大撤编并块 ----
	var apr_block := _merged_block(gj, "1944-04-01", "soviet", "withdraw", "8th Air Army HQ Marker")
	var apr_key := str(apr_block.get("key", ""))
	var apr_entries := (apr_block.get("entries", []) as Array).size()
	var apr_pool_before := (gj.airPool as Array).size()
	var apr_markers_before := (gj.markers as Array).size()
	var apr_ok := MergedCampaign.settle_arrivals(gj, apr_key, {})
	var apr_marker_skip := false
	var apr_dup_skip := 0
	var apr_air_pool := 0
	var apr_units_gone: bool = apr_ok.ok
	if apr_ok.ok:
		for raw: Variant in (apr_ok.value.skipped as Array):
			var skip: Dictionary = raw
			var skip_ref := str(skip.get("ref", ""))
			if skip_ref == "8th Air Army HQ Marker" and str(skip.get("reason", "")) == "not-in-play":
				apr_marker_skip = true
			elif skip_ref.ends_with(" 8th Air Army") and str(skip.get("reason", "")) == "not-in-play":
				apr_dup_skip += 1
		for raw: Variant in (apr_ok.value.withdrawn as Array):
			var rec: Dictionary = raw
			if str(rec.get("kind", "")) == "air-pool" and str(rec.get("ref", "")).ends_with(" 8th Air Army"):
				apr_air_pool += 1
			var id := str(rec.get("id", ""))
			var unit: Dictionary = (gj.units as Dictionary).get(id, {}) if id != "" else {}
			if not unit.is_empty() and str(unit.get("hex", "")) != "" and str(unit.get("status", "")) != "withdrawn":
				apr_units_gone = false
	var apr_pool_clear := true
	for raw: Variant in (gj.airPool as Array):
		if str((raw as Dictionary).get("ref", "")).ends_with(" 8th Air Army"):
			apr_pool_clear = false
	var apr_marker_free := true
	for raw: Variant in (gj.markers as Array):
		if str((raw as Dictionary).get("ref", "")) == "8th Air Army HQ Marker":
			apr_marker_free = false
	expect.call(not apr_block.is_empty() and apr_entries > 60 and apr_ok.ok and apr_units_gone
		and int((apr_ok.value as Dictionary).get("applied", 0)) > 0
		and apr_marker_skip and apr_marker_free and (gj.markers as Array).size() == apr_markers_before
		and apr_air_pool == 11 and apr_dup_skip == 8 and apr_pool_clear
		and (gj.airPool as Array).size() == apr_pool_before - 11,
		"4/1 TTW 撤编块（%d 条）已并入第 8 航空军 HQ 标记与 13 架飞机撤出：在盒 11 架全撤、同 ref 重复条目记 not-in-play、不在盘面的标记不重复铸造" % apr_entries)

	# ---- 显式拒绝：variable / 可选 4.1 / 未接线 / Deploy 混合备注 / 空 channel ----
	var var_block := _merged_block(g, "1944-03-05", "axis", "variable")
	var var_res := MergedCampaign.settle_arrivals(g, str(var_block.get("key", "")), {})
	var opt_block := _merged_block(g, "1944-04-12", "axis", "optional")
	var opt_res := MergedCampaign.settle_arrivals(g, str(opt_block.get("key", "")), {"hex": ax_hq})
	var uns_block := _merged_block(g, "1943-12-01", "axis", "unsupported")
	var uns_res := MergedCampaign.settle_arrivals(g, str(uns_block.get("key", "")), {"hex": ax_hq})
	var dep_block := _merged_block(g, "1943-12-15", "axis", "army-hq", "src: Deploy 1x random Heinrici Defense base per TFB 2.4g")
	var dep_res := MergedCampaign.settle_arrivals(g, str(dep_block.get("key", "")), {"hex": ax_hq})
	expect.call(not var_block.is_empty() and var_res.errorCode == "link:campaign-arrival-variable"
		and not opt_block.is_empty() and opt_res.errorCode == "link:campaign-arrival-optional"
		and not uns_block.is_empty() and uns_res.errorCode == "link:campaign-arrival-unsupported"
		and not dep_block.is_empty() and dep_res.errorCode == "link:campaign-arrival-deploy"
		and not (g.arrivalLog as Dictionary).has(str(dep_block.get("key", ""))),
		"variable、可选规则 4.1、AGN 道路未接线渠道与 HQ 块内 Deploy 混合备注均按各自拒绝码显式拒绝")
	var gc: Dictionary = Setup.open_merged("ttw-crimea", "september", 4321).value
	var empty_block := _merged_block(gc, "1943-10-05", "soviet", "")
	var empty_res := MergedCampaign.settle_arrivals(gc, str(empty_block.get("key", "")), {})
	expect.call(not empty_block.is_empty() and str(empty_block.get("channel", "")) == ""
		and empty_res.errorCode == "link:campaign-arrival-channel",
		"克里米亚合并快照空 channel 块按 link:campaign-arrival-channel 显式拒绝")
	var crm_hq := _merged_hq_hex(gc, "axis", false, true)
	var crm_ax_block := _merged_block(gc, "1943-09-26", "axis", "army-hq")
	var crm_ax_ok := MergedCampaign.settle_arrivals(gc, str(crm_ax_block.get("key", "")), {"hex": crm_hq})
	var crm_wd_block := _merged_block(gc, "1943-10-08", "soviet", "withdraw")
	var crm_wd_ok := MergedCampaign.settle_arrivals(gc, str(crm_wd_block.get("key", "")), {})
	var crm_ax_placed: Dictionary = {}
	if crm_ax_ok.ok and (crm_ax_ok.value.placed as Array).size() == 1:
		crm_ax_placed = (gc.units as Dictionary).get(str((crm_ax_ok.value.placed[0] as Dictionary).get("id", "")), {})
	expect.call(not crm_ax_block.is_empty() and crm_ax_ok.ok and not crm_ax_placed.is_empty()
		and str(crm_ax_placed.get("sourceDb", "")) == "ttw" and str(crm_ax_placed.get("work", "")) == "third-winter"
		and not crm_wd_block.is_empty() and crm_wd_ok.ok and (crm_wd_ok.value.withdrawn as Array).size() == 1,
		"克里米亚合并快照 9/26 轴心 HQ 到达与 10/8 TTW withdraw 均可正常结算")

	# ---- CRM Playbook p.16：111 师 1944-01-05 撤出第三冬、1944-01-29 转隶抵达塞瓦斯托波尔（-1 step）----
	expect.call(MergedArrivals.placement_of("Sevastopol") == "sevastopol"
		and MergedArrivals.needs_choice("sevastopol")
		and MergedArrivals.sevastopol_hexes() == ["F10.04", "F11.05"],
		"合并到达规则把 Sevastopol 归为需选城格的 sevastopol 类别，城格取 CRM 地图库 10.04 / 11.05")
	var g111: Dictionary = Setup.open_merged("ttw-crimea", "september", 4321).value
	var t111_wd := _merged_block(g111, "1944-01-05", "axis", "withdraw", "Ge 111 Inf Div")
	var t111_wd_ok := MergedCampaign.settle_arrivals(g111, str(t111_wd.get("key", "")), {})
	var t111_gone := false
	if t111_wd_ok.ok:
		for raw: Variant in (g111.units as Dictionary).values():
			var unit: Dictionary = raw
			if str(unit.get("ref", "")) == "Ge 111 Inf Div" and str(unit.get("sourceDb", "")) == "ttw":
				t111_gone = str(unit.get("status", "")) == "withdrawn" and str(unit.get("hex", "")) == ""
	var t111_block := _merged_block(g111, "1944-01-29", "axis", "sevastopol", "Ge 111 Inf Div")
	var t111_inplay := true
	var t111_steps := 0
	for raw: Variant in t111_block.get("entries", []):
		var entry: Dictionary = raw
		if str(entry.get("ref", "")) == "Ge 111 Inf Div":
			t111_inplay = bool(entry.get("inPlay", true))
			t111_steps = int(entry.get("stepsLost", 0))
	var sev_hexes: Array = []
	for raw_token: Variant in MergedArrivals.sevastopol_hexes():
		var world := str(Map.to_world(g111.board, "crimea", str(raw_token)))
		if world != "" and not sev_hexes.has(world):
			sev_hexes.append(world)
	var wrong_hex := _merged_hq_hex(g111, "axis", false, true)
	if wrong_hex == "" or sev_hexes.has(wrong_hex):
		wrong_hex = ""
		for raw_hex: Variant in (g111.board.hexes as Dictionary).keys():
			if not sev_hexes.has(str(raw_hex)) and str((g111.board.hexes[raw_hex] as Dictionary).get("terrain", "")) != "":
				wrong_hex = str(raw_hex)
				break
	var t111_bad := MergedCampaign.settle_arrivals(g111, str(t111_block.get("key", "")), {"hex": wrong_hex})
	var t111_bad_logged := (g111.arrivalLog as Dictionary).has(str(t111_block.get("key", "")))
	var t111_ok := MergedCampaign.settle_arrivals(g111, str(t111_block.get("key", "")), {"hex": str(sev_hexes[0])})
	var t111_on_map := false
	if t111_ok.ok:
		for raw: Variant in (t111_ok.value.placed as Array):
			var rec: Dictionary = raw
			if str(rec.get("ref", "")) != "Ge 111 Inf Div":
				continue
			var placed: Dictionary = (g111.units as Dictionary).get(str(rec.get("id", "")), {})
			t111_on_map = not placed.is_empty() and MergedCampaign._unit_active(placed) \
				and str(placed.get("hex", "")) == str(sev_hexes[0]) \
				and str(placed.get("sourceDb", "")) == "crimea"
	expect.call(not t111_wd.is_empty() and t111_wd_ok.ok and t111_gone
		and not t111_block.is_empty() and not t111_inplay and t111_steps == 1
		and sev_hexes.size() == 2 and wrong_hex != ""
		and t111_bad.errorCode == "link:campaign-arrival-sevastopol" and not t111_bad_logged
		and t111_ok.ok and t111_on_map,
		"111 师 1/5 撤出第三冬后 1/29 按 CRM Playbook p.16 落盘塞瓦斯托波尔城格并带减一阶标记；非城格按 link:campaign-arrival-sevastopol 拒绝且不改写状态")

	# ---- 塞港城格按地图库派生 + 查本方控制（与 06 层统一口径）----
	expect.call(MergedControl.city_hexes(g111.board, "crimea", "Sevastopol") == ["M80.4", "M81.5"],
		"合并盘面按 city_name 派生塞瓦斯托波尔两城格（M80.4 / M81.5），印刷常量只在缺地名时兜底")
	var gsev: Dictionary = Setup.open_merged("ttw-crimea", "september", 4321).value
	var sev_block := _merged_block(gsev, "1944-01-29", "axis", "sevastopol", "Ge 111 Inf Div")
	var sev_derived := MergedControl.city_hexes(gsev.board, "crimea", "Sevastopol")
	var sev_default := MergedControl.control_of(gsev, str(sev_derived[0])) if sev_derived.size() == 2 else ""
	if sev_derived.size() == 2:
		(gsev.hexControl as Dictionary)[str(sev_derived[0])] = "soviet"
	var sev_enemy := MergedCampaign.settle_arrivals(gsev, str(sev_block.get("key", "")), {"hex": str(sev_derived[0])})
	var sev_enemy_logged := (gsev.arrivalLog as Dictionary).has(str(sev_block.get("key", "")))
	var sev_own := MergedCampaign.settle_arrivals(gsev, str(sev_block.get("key", "")), {"hex": str(sev_derived[1])})
	var sev_own_owner := MergedControl.control_of(gsev, str(sev_derived[1]))
	expect.call(sev_default == "axis" and str(sev_enemy.get("errorCode", "")) == "link:campaign-arrival-sevastopol"
		and not sev_enemy_logged and sev_own.ok and sev_own_owner == "axis",
		"塞港到达须落在本方控制的城格：初设归轴心，`hexControl` 改判苏军后轴心转隶按 link:campaign-arrival-sevastopol 拒绝且不改写状态")

	# ---- review 修正：初设单位撤编后再次到达不得被静态 setupRefs 误跳过 ----
	var gwd: Dictionary = Setup.open_merged("ttw-crimea", "september", 4321).value
	var hq_ref := "Sov HQ 18th Army"
	var hq_before_block := _merged_block(gwd, "1943-11-01", "soviet", "front-hq", hq_ref)
	var hq_before_inplay := false
	for raw: Variant in hq_before_block.get("entries", []):
		if str((raw as Dictionary).get("ref", "")) == hq_ref:
			hq_before_inplay = bool((raw as Dictionary).get("inPlay", false))
	var hq_wd_block := _merged_block(gwd, "1943-10-22", "soviet", "withdraw", hq_ref)
	var hq_wd_ok := MergedCampaign.settle_arrivals(gwd, str(hq_wd_block.get("key", "")), {})
	var hq_withdrawn := false
	if hq_wd_ok.ok:
		for raw: Variant in (gwd.units as Dictionary).values():
			var unit: Dictionary = raw
			if str(unit.get("ref", "")) == hq_ref:
				hq_withdrawn = str(unit.get("status", "")) == "withdrawn" and str(unit.get("hex", "")) == ""
	var hq_arr_block := _merged_block(gwd, "1943-11-01", "soviet", "front-hq", hq_ref)
	var hq_arr_inplay := true
	for raw: Variant in hq_arr_block.get("entries", []):
		if str((raw as Dictionary).get("ref", "")) == hq_ref:
			hq_arr_inplay = bool((raw as Dictionary).get("inPlay", true))
	var hq_front := _merged_hq_hex(gwd, "soviet", true, true)
	var hq_arr_ok := MergedCampaign.settle_arrivals(gwd, str(hq_arr_block.get("key", "")), {"hex": hq_front})
	var hq_placed := false
	var hq_on_map := false
	if hq_arr_ok.ok:
		for raw: Variant in (hq_arr_ok.value.placed as Array):
			var rec: Dictionary = raw
			if str(rec.get("ref", "")) != hq_ref:
				continue
			hq_placed = true
			var placed_hq: Dictionary = (gwd.units as Dictionary).get(str(rec.get("id", "")), {})
			hq_on_map = MergedCampaign._unit_active(placed_hq) and str(placed_hq.get("hex", "")) == hq_front
	expect.call(not hq_wd_block.is_empty() and hq_before_inplay and hq_wd_ok.ok and hq_withdrawn \
		and not hq_arr_block.is_empty() and not hq_arr_inplay and hq_front != "" and hq_arr_ok.ok \
		and hq_placed and hq_on_map,
		"克里米亚 10/22 撤编 Sov HQ 18th Army 后 11/1 再次到达不再按静态 setupRefs 误跳过，落盘到合格方面军 HQ 格")

	var gsep: Dictionary = Setup.open_merged("tfb-ttw", "september", 4321).value
	var rifle_ref := "Sov 1 Gd Rifle Div"
	var rifle_wd_block := _merged_block(gsep, "1943-10-01", "soviet", "withdraw", rifle_ref)
	var rifle_wd_ok := MergedCampaign.settle_arrivals(gsep, str(rifle_wd_block.get("key", "")), {})
	var rifle_arr_block := _merged_block(gsep, "1943-10-19", "soviet", "front-hq", rifle_ref)
	var rifle_front := _merged_hq_hex(gsep, "soviet", true, true)
	var rifle_arr_ok := MergedCampaign.settle_arrivals(gsep, str(rifle_arr_block.get("key", "")), {"hex": rifle_front})
	var rifle_placed := false
	if rifle_arr_ok.ok:
		for raw: Variant in (rifle_arr_ok.value.placed as Array):
			if str((raw as Dictionary).get("ref", "")) == rifle_ref:
				rifle_placed = true
	expect.call(not rifle_wd_block.is_empty() and rifle_wd_ok.ok and not rifle_arr_block.is_empty() \
		and rifle_front != "" and rifle_arr_ok.ok and rifle_placed,
		"TFB-TTW 9 月 10/1 撤编 Sov 1 Gd Rifle Div 后 10/19 再次到达正常落盘")

	# ---- §14.2a 空军基地容量上限 ----
	var gcap: Dictionary = Setup.open_merged("tfb-ttw", "september", 4321).value
	var cap_block := _merged_block(gcap, "1943-10-12", "soviet", "airbase", "Sov Pe.2")
	var cap_base := _merged_airbase_hex(gcap, "soviet", true)
	var cap_level := int(((gcap.airBases as Dictionary).get(cap_base, {}) as Dictionary).get("level", 0)) if cap_base != "" else 0
	var cap_need := Arrivals.airbase_capacity(cap_level)
	var dummy_added := 0
	if cap_base != "":
		for i in cap_need:
			(gcap.aircraft as Dictionary)["test:cap:%d" % i] = {"id": "test:cap:%d" % i, "hex": cap_base}
			dummy_added += 1
	var cap_before := int((gcap.aircraft as Dictionary).size())
	var cap_res := MergedCampaign.settle_arrivals(gcap, str(cap_block.get("key", "")), {"hex": cap_base})
	expect.call(not cap_block.is_empty() and cap_base != "" and cap_need == cap_level + 4 and dummy_added == cap_need
		and not cap_res.ok and cap_res.errorCode == "link:campaign-arrival-airbase-capacity"
		and int((gcap.aircraft as Dictionary).size()) == cap_before
		and not (gcap.arrivalLog as Dictionary).has(str(cap_block.get("key", ""))),
		"空军基地已驻满 §14.2a 等级 +4 容量时再落 1 架飞机按 link:campaign-arrival-airbase-capacity 拒绝且不落盘")

