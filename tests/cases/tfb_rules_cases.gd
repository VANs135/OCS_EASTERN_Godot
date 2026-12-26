extends RefCounted

const Map := preload("res://works/linked-campaigns/data/board.gd")
const Rules := preload("res://works/tfb/rules/ruleset.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Weather := preload("res://works/tfb/rules/weather.gd")
const Logistics := preload("res://works/tfb/rules/logistics.gd")
const Command := preload("res://works/tfb/rules/command.gd")
const Operations := preload("res://works/tfb/rules/operations.gd")
const Reinforcements := preload("res://works/tfb/rules/reinforcements.gd")
const Airfield := preload("res://works/tfb/rules/airfield.gd")
const Victory := preload("res://works/tfb/rules/victory.gd")
const RearArea := preload("res://works/tfb/rules/rear_area.gd")
const Partisans := preload("res://works/tfb/rules/partisans.gd")
const Allies := preload("res://works/tfb/rules/allies.gd")
const Topology := preload("res://scripts/data/board_topology.gd")
const JansenFuel := preload("res://scripts/rules/series/jansen_fuel.gd")
const TfbMatch := preload("res://works/tfb/runtime/match.gd")
const HedgehogActions := preload("res://scripts/rules/series/actions/hedgehog_actions.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")
const Kampfgruppe := preload("res://works/tfb/rules/kampfgruppe.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const CombatSupply := preload("res://scripts/rules/series/combat_supply.gd")
const StandardContext := preload("res://scripts/rules/series/standard_context.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const CombatActions := preload("res://scripts/rules/series/actions/combat_actions.gd")
const AirRefitActions := preload("res://scripts/rules/series/actions/air_refit_actions.gd")
const Rng := preload("res://scripts/core/rng.gd")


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
	_allied_restrictions(expect, loaded.value)
	_festung_kovel(expect)
	_tfb04_arrivals_and_offmap_air(expect)
	_tfb03_vitebsk(expect)
	_tfb02_liberation_offensive(expect)
	_tfb07_fighting_retreat(expect)
	_tfb01_red_army(expect)
	_kampfgruppe(expect)
	_front_posture(expect)
	_front_barrage_marker(expect)
	_front_rail(expect)
	_regrouping_covered_barrage(expect)
	_jansen_rules(expect)


static func _regrouping_covered_barrage(expect: Callable) -> void:
	var opened: Dictionary = TfbMatch.open("04-festung-kovel", 1234)
	expect.call(opened.ok, "§3.3c-B 用例可构建 04 状态")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	var front_id := ""
	for raw_id: Variant in state.units:
		if str(state.units[raw_id].get("ref", "")) == str(game.runtime.get("frontHq", "")):
			front_id = str(raw_id)
			break
	if front_id == "":
		return
	state.units[front_id]["posture"] = "regrouping"
	var ctx: Dictionary = TfbMatch._standard_context(state, "soviet", game)
	var defender_id := ""
	var defender_hex := ""
	for raw_id: Variant in ctx.state.units:
		var row: Dictionary = ctx.state.units[raw_id]
		if str(row.get("side", "")) == "soviet" and bool(row.get("combat", false)) \
				and bool(row.get("regroupingCovered", false)) and str(row.get("hex", "")) != "":
			defender_id = str(raw_id)
			defender_hex = str(row.get("hex", ""))
			break
	expect.call(defender_id != "" and defender_hex != "", "§3.3c-B 找到整编覆盖的苏军守方")
	if defender_id == "":
		return
	expect.call(TfbMatch._regrouping_defender_present(state, defender_hex, game),
		"§3.3c-B 整编覆盖守方触发轴心战前免费炮击")
	var table: Dictionary = StandardContext.shared_barrage_table("barrage")
	var column := BarrageResolution.match_row_index(table.get("columns", []), 12.0)
	var grid: Array = table.get("grid", table.get("matrix", []))
	var work: Dictionary = state.duplicate(true)
	work.units["test:axis:covered-atk"] = {"id": "test:axis:covered-atk", "side": "axis",
		"combat": true, "hex": defender_hex, "steps": 4, "actionRating": 2, "type": "Infantry"}
	work.units["test:axis:covered-atk2"] = {"id": "test:axis:covered-atk2", "side": "axis",
		"combat": true, "hex": defender_hex, "steps": 4, "actionRating": 2, "type": "Infantry"}
	var before_supply: Variant = work.get("supply", {}).duplicate(true) if work.get("supply") is Dictionary else null
	var before_barraged: Variant = work.get("barraged", {}).duplicate(true) if work.get("barraged") is Dictionary else null
	var prepared: Dictionary = TfbMatch._regrouping_barrage_work(work,
		["test:axis:covered-atk", "test:axis:covered-atk2"])
	expect.call(prepared.ok, "§3.3c-B 战前免费炮击可结算")
	if not prepared.ok:
		return
	var reports: Array = prepared.value.get("reports", [])
	var first: Dictionary = reports[0] if not reports.is_empty() else {}
	var faces: Array = first.get("dice", [])
	var expected_code := ""
	if faces.size() == 2 and column >= 0:
		var row_index := int(faces[0]) + int(faces[1]) - 2
		if row_index >= 0 and row_index < grid.size():
			expected_code = str((grid[row_index] as Array)[column])
	expect.call(reports.size() == 1 and faces.size() == 2 and str(first.get("code", "")) == expected_code
		and expected_code != "",
		"§3.3c-B 同堆攻方只掷一次 2d6 取轰炸表 12-16 栏无移位结果")
	expect.call(column >= 0 and str((table.get("columns", []) as Array)[column]) == "12-16",
		"§3.3c-B 使用通规轰炸表 12-16 栏")
	var supply_same: bool = (before_supply == null and not work.has("supply")) \
		or (work.get("supply") is Dictionary and before_supply is Dictionary and work.supply == before_supply)
	var barraged_same: bool = (before_barraged == null and not work.has("barraged")) \
		or (work.get("barraged") is Dictionary and before_barraged is Dictionary and work.barraged == before_barraged)
	expect.call(supply_same and barraged_same,
		"§3.3c-B 免费炮击不花补给、不占用正常轰炸标记")
	var loss_work: Dictionary = state.duplicate(true)
	loss_work.units["test:axis:covered-atk"] = {"id": "test:axis:covered-atk", "side": "axis",
		"combat": true, "hex": defender_hex, "steps": 4, "actionRating": 2, "type": "Infantry"}
	var loss_seed := 0
	for seed: int in range(1, 2000):
		var probe_roll := Rng.roll_dice(Rng.create_rng_state(seed), 2)
		if probe_roll.ok and int(probe_roll.value.value.total) == 12:
			loss_seed = seed
			break
	if loss_seed > 0:
		loss_work["rng"] = Rng.create_rng_state(loss_seed)
	var loss_prepared: Dictionary = TfbMatch._regrouping_barrage_work(loss_work, ["test:axis:covered-atk"])
	var loss_pending: Array = loss_prepared.value.get("pending", []) \
		if loss_prepared.ok and loss_prepared.value.get("pending") is Array else []
	expect.call(loss_prepared.ok and loss_pending.size() == 1
		and int(loss_pending[0].get("required", 0)) == 1
		and int(loss_work.units["test:axis:covered-atk"].get("steps", 0)) == 4,
		"§3.3c-B 战前炮击步损不自动扣步，挂起为轴心待分配窗口")
	var chosen: Dictionary = state.duplicate(true)
	if loss_seed > 0:
		chosen["rng"] = Rng.create_rng_state(loss_seed)
	chosen["kind"] = "playing"
	chosen["cursor"] = {"turn": 1, "phasing": "axis", "phase": "combat", "first": "axis"}
	chosen.units[front_id]["posture"] = "regrouping"
	var neighbor_hex := ""
	var attacker_id := ""
	for raw_def: Variant in ctx.state.units:
		var def_row: Dictionary = ctx.state.units[raw_def]
		if str(def_row.get("side", "")) != "soviet" or not bool(def_row.get("combat", false)) \
				or not bool(def_row.get("regroupingCovered", false)) \
				or str(def_row.get("hex", "")) == "":
			continue
		var probe_defender_hex := str(def_row.get("hex", ""))
		for raw_n: Variant in game.data.board.neighbors.get(probe_defender_hex, []):
			var candidate_hex := str(raw_n)
			if not TfbMatch._in_play(game, candidate_hex):
				continue
			for raw_axis: Variant in chosen.units:
				var axis_unit: Dictionary = chosen.units[raw_axis]
				if str(axis_unit.get("side", "")) != "axis" or not bool(axis_unit.get("combat", false)):
					continue
				if int(axis_unit.get("steps", 1)) < 1:
					continue
				var probe_state: Dictionary = chosen.duplicate(true)
				var probe_unit: Dictionary = probe_state.units[raw_axis]
				probe_unit["hex"] = candidate_hex
				probe_unit["mode"] = "combat"
				probe_unit["moveMode"] = false
				probe_unit["disorganized"] = false
				probe_unit["reserve"] = false
				probe_unit["lastAttack"] = ""
				var probe: Dictionary = TfbMatch._standard_context(probe_state, "axis", game)
				if not CombatActions.candidate(probe, str(raw_axis), probe_defender_hex):
					continue
				if not TfbMatch._regrouping_defender_present(probe_state, probe_defender_hex, game):
					continue
				axis_unit.merge(probe_unit, true)
				neighbor_hex = candidate_hex
				defender_hex = probe_defender_hex
				attacker_id = str(raw_axis)
				break
			if attacker_id != "":
				break
		if attacker_id != "":
			break
	expect.call(attacker_id != "", "§3.3c-B 用例找到可攻击覆盖守方的轴心单位")
	if attacker_id != "":
		chosen.units[attacker_id]["steps"] = maxi(2, int(chosen.units[attacker_id].get("steps", 1)))
		var combat_game: Dictionary = game.duplicate(true)
		combat_game["data"] = game.data.duplicate(true)
		var supply_cfg: Variant = combat_game.data.setup.get("supply", {})
		if not (supply_cfg is Dictionary):
			supply_cfg = {}
			combat_game.data.setup["supply"] = supply_cfg
		var dump_hex := ""
		for raw_adj: Variant in game.data.board.neighbors.get(neighbor_hex, []):
			var adj_hex := str(raw_adj)
			if adj_hex == defender_hex or not TfbMatch._in_play(game, adj_hex):
				continue
			var in_zoc := false
			for raw_u: Variant in chosen.units:
				var zoc_unit: Dictionary = chosen.units[raw_u]
				if str(zoc_unit.get("side", "")) != "soviet" or not bool(zoc_unit.get("combat", false)):
					continue
				var zoc_hex := str(zoc_unit.get("hex", ""))
				if zoc_hex == adj_hex \
						or (game.data.board.neighbors.get(zoc_hex, []) as Array).has(adj_hex):
					in_zoc = true
					break
			if not in_zoc:
				dump_hex = adj_hex
				break
		expect.call(dump_hex != "", "§3.3c-B 用例找到可作补给源的轴心邻格")
		var cell: Dictionary = game.data.board.hexes.get(dump_hex, {})
		var printed := "%s%d.%d" % [str(cell.get("panel", "")), int(cell.get("col", 0)),
			int(cell.get("row", 0))]
		var sources: Array = (supply_cfg as Dictionary).get("axis_supply_sources", [])
		if not (sources is Array):
			sources = []
		sources.append(printed)
		(supply_cfg as Dictionary)["axis_supply_sources"] = sources
		TfbMatch._deposit(chosen, "axis", dump_hex, 40)
		var rolled_cmd: Dictionary = TfbMatch._apply_command(chosen, "axis",
			{"type": "combat-roll", "ids": [attacker_id], "hex": defender_hex,
				"attackSp": "axis:hex:" + dump_hex}, combat_game)
		var last: Dictionary = chosen.get("regroupingBarrageLast", {}) if chosen.get("regroupingBarrageLast") is Dictionary else {}
		var last_reports: Array = last.get("reports", []) if last.get("reports") is Array else []
		expect.call(rolled_cmd.ok and last_reports.size() == 1,
			"§3.3c-B 轴心 combat-roll 先按 12-16 栏免费炮击每个攻方堆再接通规战斗："
				+ str(rolled_cmd.get("errorMessage", "")) + " last=" + str(last_reports.size()))
		if rolled_cmd.ok and chosen.get("pending") is Dictionary \
				and str(chosen.pending.get("kind", "")) == "barrage-losses":
			var alloc_target := str(chosen.pending.get("target", ""))
			var alloc_required := int(chosen.pending.get("required", 0))
			var allocations: Array = []
			for raw_atk: Variant in chosen.units:
				var atk_row: Dictionary = chosen.units[raw_atk]
				if str(atk_row.get("side", "")) == "axis" and str(atk_row.get("hex", "")) == alloc_target \
						and bool(atk_row.get("combat", false)) and int(atk_row.get("steps", 0)) > 0 \
						and alloc_required > 0:
					var take := mini(alloc_required, int(atk_row.get("steps", 0)))
					allocations.append({"unitId": str(raw_atk), "steps": take})
					alloc_required -= take
			var allocated: Dictionary = TfbMatch._apply_command(chosen, "axis",
				{"type": "barrage-allocate", "allocations": allocations}, combat_game)
			expect.call(allocated.ok and (chosen.get("pending") as Dictionary).is_empty(),
				"§3.3c-B 战前炮击步损可由轴心通过待分配窗口提交：" + str(allocated.get("errorMessage", "")))
			if chosen.has("regroupingBarrageResume"):
				var resumed_cmd: Dictionary = TfbMatch._apply_command(chosen, "axis",
					{"type": "combat-roll", "ids": [attacker_id], "hex": defender_hex,
						"attackSp": "axis:hex:" + dump_hex}, combat_game)
				var resumed_last: Dictionary = chosen.get("regroupingBarrageLast", {}) \
					if chosen.get("regroupingBarrageLast") is Dictionary else {}
				var resumed_reports: Array = resumed_last.get("reports", []) \
					if resumed_last.get("reports") is Array else []
				expect.call(resumed_cmd.ok and resumed_reports.size() == last_reports.size()
					and not chosen.has("regroupingBarrageResume"),
					"§3.3c-B 分配战前炮击损失后继续原战斗且不重复炮击：" + str(resumed_cmd.get("errorMessage", "")))
	state.units[front_id]["posture"] = "offensive"
	expect.call(not TfbMatch._regrouping_defender_present(state, defender_hex, game),
		"§3.3c-B 进攻姿态不对整编覆盖守方触发战前免费炮击")

static func _jansen_rules(expect: Callable) -> void:
	var base := {"kind": "playing", "cursor": {"turn": 1, "phasing": "soviet", "phase": "movement"},
		"units": {
			"u1": {"id": "u1", "side": "soviet", "combat": true, "formation": "F", "hex": "A",
				"mode": "combat", "moveMode": false},
			"u2": {"id": "u2", "side": "soviet", "combat": true, "formation": "F", "hex": "A",
				"mode": "move", "moveMode": true},
			"u3": {"id": "u3", "side": "soviet", "combat": true, "formation": "F", "hex": "",
				"mode": "combat", "moveMode": false}}}
	expect.call(not JansenFuel.enabled(base)
		and JansenFuel.recipients_of(base, "soviet", "F") == ["u1"],
		"TFB 4.2 · 未勾选不启用；仅图上战斗面单位属于编队候选")
	var state := base.duplicate(true)
	state["optionalRules"] = ["4.2"]
	expect.call(JansenFuel.enabled(state) and JansenFuel.window_open(state, "soviet")
		and not JansenFuel.window_open(state, "axis"),
		"TFB 4.2 · 勾选后只在本方移动阶段开启")
	var reaction := state.duplicate(true)
	reaction.cursor.phase = "reaction"
	var exploit := state.duplicate(true)
	exploit.cursor.phase = "exploitation"
	expect.call(not JansenFuel.window_open(reaction, "soviet") and not JansenFuel.window_open(exploit, "soviet"),
		"TFB 4.2 · 反应/进击阶段不能使用 Jansen 加油")
	var board := {"neighbors": {"A": ["B"], "B": ["A"]}}
	var clear := state.duplicate(true)
	expect.call(JansenFuel.adjacent(clear, "soviet", "A", board) == false,
		"TFB 4.2 · 无敌军相邻格可作起始格")
	var with_dump := state.duplicate(true)
	with_dump["dumps"] = {"axis:hex:B": {"side": "axis", "hex": "B", "location": "hex", "tokens": 1}}
	var with_airbase := state.duplicate(true)
	with_airbase["openingAirbases"] = {"B": {"side": "axis", "level": 1, "hex": "B"}}
	expect.call(JansenFuel.adjacent(with_dump, "soviet", "A", board)
		and JansenFuel.adjacent(with_airbase, "soviet", "A", board),
		"TFB 4.2 · 敌方补给站/空军基地同样计入相邻敌军")
	var verdict := JansenFuel.validate(clear, "soviet", "F", board)
	expect.call(verdict.get("ok", false) and verdict.get("members", []) == ["u1"],
		"TFB 4.2 · 校验只把战斗面且不邻敌的成员列入加油名单")
	var split := state.duplicate(true)
	split.units["u4"] = {"id": "u4", "side": "soviet", "combat": true, "formation": "F",
		"hex": "C", "mode": "combat", "moveMode": false}
	split["dumps"] = with_dump.dumps
	var split_board := {"neighbors": {"A": ["B"], "B": ["A"], "C": ["D"], "D": ["C"]}}
	var partial := JansenFuel.validate(split, "soviet", "F", split_board)
	expect.call(partial.get("ok", false) and partial.get("members", []) == ["u4"],
		"TFB 4.2 · 仅邻敌成员被排除，安全成员仍可加油")


static func _allied_restrictions(expect: Callable, board: Dictionary) -> void:
	var restricted := Allies.hungarian_restricted_hexes(board)
	expect.call(restricted.has("C38.28") and not restricted.has("C38.27") and not restricted.has("C38.19"),
		"TFB §2.5b · C 图第 27 行以北为限制区（含 28 行、不含 27 行）")
	expect.call(restricted.has("D12.27") and not restricted.has("D11.27") and not restricted.has("D6.10"),
		"TFB §2.5b · D 图第聂伯河以东为限制区（D12.27 属之、河西与线上不属）")
	expect.call(not restricted.has("D11.26") and not restricted.has("D8.1")
		and restricted.has("D9.20") and restricted.has("D10.20"),
		"TFB §2.5b · 第聂伯河限制区按真实 major river 格边判定，河道弯折处不误判两岸")
	var linked := Map.load_map("tfb-ttw")
	expect.call(linked.ok, "TFB §2.5b · 联动板可装配")
	if linked.ok:
		var linked_restricted := Allies.hungarian_restricted_hexes(linked.value)
		var linked_west := Map.to_world(linked.value, "tfb", "D11.26")
		var linked_east := Map.to_world(linked.value, "tfb", "D9.20")
		expect.call(linked_west != "" and not linked_restricted.has(linked_west)
			and linked_east != "" and linked_restricted.has(linked_east),
			"TFB §2.5b · 联动板按 sources 的 TFB 地址沿用真实第聂伯河岸限制区")
	var hun_profile := {"name": "Hun 58 Police Rgt", "type": "Police Rgt", "nation": "Hun",
		"combat_category": "inf"}
	var hun := {"side": "axis", "hex": "C38.27", "combat": true, "ref": "Hun 58 Police Rgt"}
	var ge_profile := {"name": "Ge 141 Reserve Div", "type": "Reserve Div", "nation": "Ge",
		"combat_category": "inf"}
	var ge := {"side": "axis", "hex": "C38.27", "combat": true, "ref": "Ge 141 Reserve Div"}
	expect.call(Allies.is_hungarian(hun, hun_profile) and not Allies.is_hungarian(ge, ge_profile),
		"TFB §2.5b · 按算子 nation 识别匈牙利单位")
	expect.call(Logistics.hq_may_supply("Hun", "Hun") and not Logistics.hq_may_supply("Hun", "Ge")
		and Logistics.hq_may_supply("Ge", "Hun") and Logistics.hq_may_supply("Ge", "Ge")
		and Logistics.hq_may_supply("Sov", "Sov"),
		"TFB §2.3e/§2.5b · 德军 HQ 可补给任意轴心单位，匈牙利 HQ 只补给匈牙利单位")
	expect.call(Allies.placement_refusal(hun, hun_profile, "C38.28", restricted)
		and not Allies.placement_refusal(hun, hun_profile, "C38.27", restricted)
		and not Allies.placement_refusal(ge, ge_profile, "C38.28", restricted),
		"TFB §2.5b · 匈牙利地面单位不得被放进限制区，其他国地面单位不受限")
	expect.call(not Allies.placement_refusal(hun, hun_profile, "D11.26", restricted)
		and Allies.placement_refusal(hun, hun_profile, "D9.20", restricted),
		"TFB §2.5b · 匈牙利地面落位按真实第聂伯河岸判定（D11.26 许可、D9.20 限制）")
	var lith_profile := {"name": "Lith 1 Border Rgt", "type": "Border Rgt", "nation": "Lith",
		"combat_category": "inf"}
	var lith := {"id": "lith:1", "side": "axis", "hex": "A35.28", "combat": true,
		"ref": "Lith 1 Border Rgt"}
	var profile_of := func(piece: Dictionary) -> Dictionary:
		return lith_profile if str(piece.get("id", "")) == "lith:1" else {}
	expect.call(Allies.is_lithuanian_border(lith, lith_profile)
		and not Allies.is_lithuanian_border(hun, hun_profile),
		"TFB §2.5a · 识别立陶宛边境团")
	var state := {"units": {"lith:1": lith, "sov:1": {"id": "sov:1", "side": "soviet",
		"hex": "A35.16", "combat": true}}, "aircraft": {}}
	Allies.prepare_lithuanian_state(state, board, profile_of)
	expect.call(Allies.lithuanian_move_refusal(state, lith),
		"TFB §2.5a · 苏军未进入 5 格内时立陶宛边境团不得离开初设格")
	state.units["sov:1"]["hex"] = "A33.28"
	Allies.refresh_lithuanian_activation(state, board)
	expect.call(not Allies.lithuanian_move_refusal(state, lith)
		and state.lithuanianActivation.get("all", false) != true,
		"TFB §2.5a · 苏军进入该团初设格 5 格内即激活该团")
	state.units["sov:1"]["hex"] = "A35.16"
	Allies.refresh_lithuanian_activation(state, board)
	expect.call(Allies.lithuanian_activated(state, lith),
		"TFB §2.5a · 激活状态持久保留，苏军离开后不回退")
	var global_state := {"units": {"lith:1": lith.duplicate(true), "sov:1": {"id": "sov:1",
		"side": "soviet", "hex": "A33.18", "combat": true}}, "aircraft": {}}
	Allies.prepare_lithuanian_state(global_state, board, profile_of)
	expect.call(global_state.lithuanianActivation.get("all", false) == true
		and Allies.lithuanian_activated(global_state, global_state.units["lith:1"]),
		"TFB §2.5a · 苏军进入 Vilnius 5 格内即激活全部立陶宛单位")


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


static func _festung_kovel(expect: Callable) -> void:
	var opened: Dictionary = TfbMatch.open("04-festung-kovel", 1234)
	expect.call(opened.ok, "04 科韦利要塞可构建对局状态")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	var pin: String = TfbMatch._hex(game, "C31.21")
	var kov: String = TfbMatch._hex(game, "C14.12")
	var hogs: Dictionary = state.get("hedgehogs", {})
	expect.call(hogs.size() == 13 and hogs.get(pin, {}).get("level", 0) == 1
		and hogs.get(pin, {}).get("garrison", false) == true
		and hogs.get(kov, {}).get("level", 0) == 2,
		"04 预设 1 个二级与 12 个一级环形工事入盘，Pinsk 激活守备队并入一级工事")
	var active_ids := []
	for raw_id: Variant in state.units:
		var unit: Dictionary = state.units[raw_id]
		if unit.get("garrison", false) == true:
			active_ids.append("%s:%s" % [str(unit.get("hex", "")), str(unit.get("garrisonActive", false))])
	expect.call(active_ids == ["%s:true" % pin], "04 Pinsk 守备队以激活态入盘")
	var ctx: Dictionary = TfbMatch._standard_context(state, "soviet", game)
	var flak: Dictionary = ctx.flakContext.call("bombing", [], pin)
	expect.call(int(flak.get("printedFlakValue", 0)) == 2,
		"04 激活守备队向防空上下文提供固有 +2 Flak")
	var defenders: Array = []
	for raw_id: Variant in state.units:
		var unit: Dictionary = state.units[raw_id]
		if str(unit.get("hex", "")) == pin and unit.get("garrisonActive", false) == true:
			defenders.append(unit)
	var force: Variant = Operations.garrison_option_override(defenders, "x", 1)
	expect.call(force is Dictionary and int((force as Dictionary).get("losses", 0)) == 1
		and int((force as Dictionary).get("retreat", -1)) == 0,
		"04 激活守备队被攻击时 option 结果转步损、不得撤退")
	var lock_ctx: Dictionary = TfbMatch._standard_context(state, "axis", game)
	lock_ctx.state["phase"] = "movement"
	lock_ctx.state["phasing"] = "axis"
	lock_ctx.state["pending"] = {}
	var forts := {}
	for raw_key: Variant in state.hedgehogs:
		forts[str(raw_key)] = state.hedgehogs[raw_key]
	lock_ctx["forts"] = forts
	var locked_build: Dictionary = HedgehogActions.plan_work(lock_ctx, pin, "build")
	expect.call(not locked_build.ok and str(locked_build.errorCode) == "action:hedgehog-locked",
		"04 激活守备队固有的一级工事不可再修建升级")

	# 初设流程：轴心先部署 10 架并确认，苏军部署 9 架入基地 + 1 架图外基地，再确认。
	var first_axis: Dictionary = {}
	for raw_plane: Variant in state.airPending:
		if raw_plane is Dictionary and str((raw_plane as Dictionary).get("side", "")) == "axis":
			first_axis = raw_plane
			break
	var wrong_base: Dictionary = TfbMatch.apply(state, "axis",
		{"type": "place-aircraft", "aircraftId": str(first_axis.get("id", "")), "hex": "C31.21"}, game)
	expect.call(not wrong_base.ok, "04 轴心飞机不能放到苏军空军基地")
	var offmap_placed := false
	var placed := 0
	for plane_side: String in ["axis", "soviet"]:
		for raw_plane: Variant in state.airPending.duplicate():
			var plane: Dictionary = raw_plane
			if str(plane.get("side", "")) != plane_side:
				continue
			if plane_side == "soviet" and not offmap_placed:
				var off_row: Dictionary = TfbMatch.apply(state, plane_side,
					{"type": "place-aircraft", "aircraftId": str(plane.id), "hex": "@offmap"}, game)
				if off_row.ok and off_row.value is Dictionary:
					state = off_row.value
					offmap_placed = true
				continue
			var bases: Array = game.data.setup.features.axis_level1_air_bases \
				+ game.data.setup.features.axis_level2_air_bases if plane_side == "axis" \
				else game.data.setup.features.level1_air_bases + game.data.setup.features.level2_air_bases
			var placed_row: Dictionary = TfbMatch.apply(state, plane_side,
				{"type": "place-aircraft", "aircraftId": str(plane.id), "hex": str(bases[placed % bases.size()])}, game)
			if placed_row.ok and placed_row.value is Dictionary:
				state = placed_row.value
				placed += 1
		var confirmed: Dictionary = TfbMatch.apply(state, plane_side, {"type": "confirm-setup"}, game)
		if confirmed.ok and confirmed.value is Dictionary:
			state = confirmed.value
	var off_air: Array = state.get("airOffMap", []) if state.get("airOffMap") is Array else []
	expect.call(offmap_placed and off_air.size() == 1
		and str((off_air[0] as Dictionary).get("box", "")) == "soviet-offmap-air"
		and str((off_air[0] as Dictionary).get("hex", "")) == "",
		"04 苏军可在初设把飞机放进图外空军基地盒")
	var off_ctx: Dictionary = TfbMatch._standard_context(state, "soviet", game)
	var near_edge: String = TfbMatch._hex(game, "C35.08")
	var far_edge: String = TfbMatch._hex(game, "C14.12")
	var dist_near: int = off_ctx.airBoxDistance.call(off_air[0], near_edge)
	var dist_far: int = off_ctx.airBoxDistance.call(off_air[0], far_edge)
	expect.call(dist_near == 40 and dist_far > 40,
		"04 图外空军基地距东边界 40 格，任务距离按边界起算")
	expect.call(placed == 19 and state.airPending.is_empty() and state.aircraft.size() == 19
		and str(state.kind) == "playing",
		"04 二十架待置飞机按双方初设放入本方基地/图外盒并完成初设")
	# §2.4a 激活：05 的 Pinsk 未激活守备队只在苏军战斗单位进入城市 2 格内后可激活。
	var opened5: Dictionary = TfbMatch.open("05-partisan-army", 1234)
	expect.call(opened5.ok, "05 游击军可构建对局状态")
	if opened5.ok:
		var game5: Dictionary = opened5.value
		var s5: Dictionary = game5.record.state
		s5["kind"] = "playing"
		var pin5: String = TfbMatch._hex(game5, "C31.21")
		var garrison_id := ""
		for raw_id: Variant in s5.units:
			var row: Dictionary = s5.units[raw_id]
			if row.get("garrisonInactive", false) == true and str(row.get("hex", "")) == pin5:
				garrison_id = str(raw_id)
				break
		expect.call(garrison_id != "", "05 Pinsk 守备队初始为未激活")
		if garrison_id != "":
			var far_ready: bool = s5.get("garrisonReady", {}).get(garrison_id, false)
			expect.call(not far_ready, "苏军未接近时 Pinsk 守备队不可激活")
			var near_hex := ""
			for raw_hex: Variant in game5.data.board.hexes:
				if HexGrid.distance(str(raw_hex), pin5) == 2:
					near_hex = str(raw_hex)
					break
			var soviet_id := ""
			for raw_id: Variant in s5.units:
				var row: Dictionary = s5.units[raw_id]
				if str(row.get("side", "")) == "soviet" and row.get("combat", false) == true:
					soviet_id = str(raw_id)
					break
			if near_hex != "" and soviet_id != "":
				s5.units[soviet_id]["hex"] = near_hex
				var act: Dictionary = TfbMatch.apply(s5, "soviet",
					{"type": "activate-garrison", "unitId": garrison_id}, game5)
				expect.call(act.ok and s5.units[garrison_id].get("garrisonActive", false) == true
					and s5.units[garrison_id].get("garrisonInactive", false) == false
					and s5.hedgehogs.get(pin5, {}).get("garrison", false) == true,
					"苏军战斗单位进入 2 格内可激活守备队并取得固有 1 级工事")
		var opened5b: Dictionary = TfbMatch.open("05-partisan-army", 1234)
		if opened5b.ok:
			var s5b: Dictionary = opened5b.value.record.state
			s5b["kind"] = "playing"
			var pin5b: String = TfbMatch._hex(opened5b.value, "C31.21")
			var dead_garrison := ""
			for raw_id: Variant in s5b.units:
				if s5b.units[raw_id].get("garrisonInactive", false) == true:
					dead_garrison = str(raw_id)
					break
			var entering := ""
			for raw_id: Variant in s5b.units:
				var row: Dictionary = s5b.units[raw_id]
				if str(row.get("side", "")) == "soviet":
					entering = str(raw_id)
					break
			if dead_garrison != "" and entering != "":
				s5b.units[entering]["hex"] = pin5b
				s5b.units[entering]["combat"] = false
				TfbMatch._sweep_inactive_garrisons(s5b)
				expect.call(not s5b.units.has(dead_garrison),
					"苏军任意单位占据城市格即消灭仍未激活的守备队")


static func _kampfgruppe(expect: Callable) -> void:
	var opened: Dictionary = TfbMatch.open("04-festung-kovel", 2)
	expect.call(opened.ok, "04 战斗群用例可构建状态")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	var defs: Dictionary = TfbMatch._standard_definitions(game)
	var hex: String = TfbMatch._hex(game, "C11.16")
	expect.call(state.get("kgMarkers", {}).get("Gollw", {}).get("hex", "") == hex,
		"04 初设把 Gollw 战斗群标记放在 C11.16")
	var units := Kampfgruppe.units_at(state, hex, defs)
	var annotated := Kampfgruppe.annotated(units, defs)
	var cap := Kampfgruppe.capacity(annotated, "Gollw")
	expect.call(units.size() == 3 and bool(cap.ok) and float(cap.limit) == 2.0
		and bool(cap.company) and float(cap.baseRe) == 2.0,
		"Gollw 装甲数字 2：2 RE + 一个连（含 AG 连 0.5 RE）不超编")
	var first_id := str((units[0] as Dictionary).get("id", ""))
	expect.call(not Kampfgruppe.entry_refusal(state, units[0], "C11.17", defs),
		"同格还有其他合格单位时 KG 成员可离开")
	state["cursor"] = {"turn": 2, "phasing": "axis", "phase": "movement", "first": "axis"}
	var recalled := Kampfgruppe.recall(state, "axis", "Gollw")
	expect.call(recalled.ok and str(state.kgMarkers["Gollw"].hex) == "", "轴心移动阶段可把 KG 标记志愿收回池")
	var placed := Kampfgruppe.place(state, "axis", "Gollw", hex, defs, true)
	expect.call(placed.ok and str(state.kgMarkers["Gollw"].hex) == hex, "移动阶段可把 KG 标记放到合格堆上")
	expect.call(not Kampfgruppe.can_recall(state, "axis", "Gollw").ok,
		"同一移动阶段放置的 KG 标记不能立即收回")
	for raw_id: Variant in state.units:
		var piece: Dictionary = state.units[raw_id]
		if str(piece.get("id", "")) != first_id and str(piece.get("hex", "")) == hex \
				and str(piece.get("side", "")) == "axis":
			piece["hex"] = "C11.17"
	expect.call(Kampfgruppe.entry_refusal(state, state.units[first_id], "C11.17", defs),
		"KG 格最后一名合格单位不得离开")
	for raw_id: Variant in state.units:
		var piece: Dictionary = state.units[raw_id]
		if str(piece.get("hex", "")) == "C11.17" and str(piece.get("side", "")) == "axis":
			piece["hex"] = hex
	state["kind"] = "playing"
	state["cursor"] = {"turn": 4, "phasing": "soviet", "phase": "reaction", "first": "axis"}
	var options: Dictionary = TfbMatch._kampfgruppe_options(state, "axis", game)
	expect.call(options.get("canRoll", false) == true and options.get("entries", []).size() == 1,
		"反应阶段轴心可见 KG 掷骰入口")
	var rolled := Kampfgruppe.roll_reaction(state, "axis")
	expect.call(rolled.ok and int(state.kgReaction.quota) == int(floor(float(state.kgReaction.die) / 2.0))
		and int(state.kgReaction.die) >= 4, "反应阶段轴心掷 1D6，半向下为可行动 KG 数")
	expect.call(not Kampfgruppe.roll_reaction(state, "axis").ok, "同一反应阶段只掷一次 KG 骰")
	var claimed := Kampfgruppe.claim(state, "axis", "Gollw", defs)
	expect.call(claimed.ok and (state.units[first_id] as Dictionary).get("released") == true
		and (state.units[first_id] as Dictionary).get("fueled") == true
		and str((state.units[first_id] as Dictionary).get("fueledPhase", "")) != "",
		"认领 KG 后单位本阶段释放预备并视为已加油")
	expect.call(not Kampfgruppe.claim(state, "axis", "Gollw", defs).ok, "同一 KG 每反应阶段只认领一次")
	expect.call(not Kampfgruppe.can_supply(state, "axis", defs).ok, "未实际移动或突袭的 KG 不获得 2T")
	Kampfgruppe.mark_acted(state, [first_id])
	expect.call(Kampfgruppe.can_supply(state, "axis", defs).ok, "实际移动或突袭后的 KG 可获得 2T")
	var before := 0
	for dump: Dictionary in state.dumps.values():
		if str(dump.get("hex", "")) == hex:
			before += int(dump.get("tokens", 0))
	var supplied := Kampfgruppe.supply(state, "axis", defs, "Gollw")
	var after := 0
	for dump: Dictionary in state.dumps.values():
		if str(dump.get("hex", "")) == hex:
			after += int(dump.get("tokens", 0))
	expect.call(supplied.ok and after - before == 2, "2T 补给落到该 KG 标记格")
	expect.call(not Kampfgruppe.supply(state, "axis", defs, "Gollw").ok, "每反应阶段只放一次 KG 2T")
	state["cursor"]["phase"] = "combat"
	Fuel.clear_expired_phase_fuel(state)
	expect.call((state.units[first_id] as Dictionary).get("fueled") == null, "阶段结束后清除 KG 单阶段油戳")
	for raw_id: Variant in state.units:
		var piece: Dictionary = state.units[raw_id]
		if str(piece.get("hex", "")) == hex and str(piece.get("side", "")) == "axis" \
				and Kampfgruppe.is_eligible(piece, defs.get(str(piece.get("ref", "")), {})):
			piece["hex"] = "C11.18"
	Kampfgruppe.prune(state, defs)
	expect.call(str(state.kgMarkers["Gollw"].hex) == "", "最后一名合格单位离开后 KG 标记立即回池")


static func _front_posture(expect: Callable) -> void:
	var opened: Dictionary = TfbMatch.open("04-festung-kovel", 1234)
	expect.call(opened.ok, "04 方面军姿态用例可构建状态")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	var front_id := ""
	for raw_id: Variant in state.units:
		if str(state.units[raw_id].get("ref", "")) == str(game.runtime.get("frontHq", "")):
			front_id = str(raw_id)
			break
	expect.call(front_id != "", "04 盘上存在方面军 HQ")
	if front_id == "":
		return
	state["cursor"] = {"turn": 1, "phasing": "soviet", "phase": "combat", "first": "axis"}
	state["kind"] = "playing"
	state.units[front_id]["posture"] = "offensive"
	var offensive: Dictionary = TfbMatch._standard_context(state, "soviet", game)
	state.units[front_id]["posture"] = "regrouping"
	if not state.get("aircraft") is Dictionary:
		state["aircraft"] = {}
	state.aircraft["test:air:army"] = {"id": "test:air:army", "ref": "Sov Yak.9 1st Air Army",
		"side": "soviet", "active": true, "hex": "C14.12"}
	state.aircraft["test:air:indep"] = {"id": "test:air:indep", "ref": "Sov Gd La.5",
		"side": "soviet", "active": true, "hex": "C14.12"}
	var ctx: Dictionary = TfbMatch._standard_context(state, "soviet", game)
	var covered_id := ""
	var uncovered_id := ""
	var barrage_id := ""
	var covered_count := 0
	for raw_id: Variant in ctx.state.units:
		var row: Dictionary = ctx.state.units[raw_id]
		if str(row.get("side", "")) != "soviet" or not bool(row.get("combat", false)):
			continue
		var before: Dictionary = offensive.state.units[raw_id]
		if bool(row.get("regroupingCovered", false)):
			covered_count += 1
			if barrage_id == "" and bool(offensive.unitStats.call(before).get("canBarrage", false)):
				barrage_id = str(raw_id)
			if covered_id == "" and int(row.get("actionRating", 0)) > 0 \
					and str(row.get("type", "")) not in ["Army", "Front"]:
				covered_id = str(raw_id)
		elif uncovered_id == "" and int(row.get("actionRating", 0)) > 0 \
				and str(row.get("type", "")) not in ["Army", "Front"]:
			uncovered_id = str(raw_id)
	expect.call(covered_count > 0 and covered_id != "" and uncovered_id != "",
		"04 整编方面军边界内从界内集团军 HQ 得追溯的苏军为覆盖单位，界外/断链者不覆盖")
	if covered_id == "" or uncovered_id == "":
		return
	var covered: Dictionary = ctx.state.units[covered_id]
	var uncovered: Dictionary = ctx.state.units[uncovered_id]
	expect.call(bool(covered.get("regroupingCovered", false)) and bool(covered.get("defenseSupplyFree", false))
		and CombatSupply.defensive_supply_cost([covered]) == 0
		and CombatSupply.defensive_supply_cost([uncovered]) > 0,
		"TFB §3.3d 覆盖单位防御战斗补给免费，未覆盖单位仍按原值付")
	expect.call(barrage_id != "" and bool(offensive.unitStats.call(offensive.state.units[barrage_id]).get("canBarrage", false))
		and not bool(ctx.unitStats.call(ctx.state.units[barrage_id]).get("canBarrage", false)),
		"TFB §3.3d 覆盖单位不得执行 Artillery Barrage")
	var def_mod: int = ctx.combatModifier.call({"attackers": [uncovered], "defenders": [covered],
		"attackerLead": uncovered_id, "defenderLead": covered_id})
	var atk_mod: int = ctx.combatModifier.call({"attackers": [covered], "defenders": [uncovered],
		"attackerLead": covered_id, "defenderLead": uncovered_id})
	var none_mod: int = ctx.combatModifier.call({"attackers": [uncovered], "defenders": [uncovered],
		"attackerLead": uncovered_id, "defenderLead": uncovered_id})
	expect.call(def_mod == 1 and atk_mod == -2 and none_mod == 0,
		"TFB §3.3d 覆盖守方主位 AR +1、覆盖攻方主位 AR −2")
	var off_mod: int = offensive.combatModifier.call({"attackers": [offensive.state.units[covered_id]],
		"defenders": [offensive.state.units[uncovered_id]],
		"attackerLead": covered_id, "defenderLead": uncovered_id})
	expect.call(off_mod == 0, "TFB 进攻姿态不套用整编覆盖的 AR 修正")
	var cost := CombatSupply.attack_supply_cost(covered)
	var action := {"type": "combat-roll", "ids": [covered_id], "hex": str(covered.get("hex", ""))}
	state["frontAttackSupply"] = {"turn": 1, "used": 8 - cost}
	var fit: Dictionary = TfbMatch._front_attack_supply_check(state, "soviet", action, ctx, game)
	state["frontAttackSupply"] = {"turn": 1, "used": 9 - cost}
	var over: Dictionary = TfbMatch._front_attack_supply_check(state, "soviet", action, ctx, game)
	expect.call(cost > 0 and bool(fit.get("applicable", false)) and bool(fit.get("ok", false))
		and not bool(over.get("ok", true)),
		"TFB §3.3d 每方面军每回合攻击补给上限 2 SP（8T），超额拒绝")
	state["frontAttackSupply"] = {"turn": 1, "used": 8}
	var internal_action := {"type": "combat-roll", "ids": [covered_id],
		"attackInternal": [covered_id], "hex": str(covered.get("hex", ""))}
	var internal_cap: Dictionary = TfbMatch._front_attack_supply_check(state, "soviet", internal_action, ctx, game)
	expect.call(bool(internal_cap.get("ok", false)) and int(internal_cap.get("cost", -1)) == 0,
		"TFB 攻击补给上限只计外部补给，走内部库存的覆盖单位不再占 8T")
	var bounded: Dictionary = game.duplicate()
	bounded["runtime"] = game.runtime.duplicate(true)
	var other_hex := ""
	for raw_id: Variant in state.units:
		var other := str((state.units[raw_id] as Dictionary).get("hex", ""))
		if other != "" and other != str(covered.get("hex", "")) and TfbMatch._in_play(game, other):
			other_hex = other
			break
	bounded.runtime["frontBoundaryHexes"] = [other_hex]
	var restricted: Dictionary = TfbMatch._standard_context(state, "soviet", bounded)
	expect.call(not bool(restricted.state.units[covered_id].get("regroupingCovered", false)),
		"TFB §3.3d 方面军边界清单外的单位不获整编覆盖")
	state["cursor"] = {"turn": 1, "phasing": "soviet", "phase": "movement", "first": "axis"}
	var sweep := {"side": "soviet", "phase": "movement", "kind": "fighter-sweep",
		"aircraftIds": ["test:air:army"], "target": "C14.12"}
	var regroup_ctx: Dictionary = TfbMatch._standard_context(state, "soviet", game)
	var sweep_refused: Variant = regroup_ctx.missionRefusal.call(sweep)
	var barrage_details := sweep.duplicate(true)
	barrage_details["kind"] = "barrage"
	barrage_details["targetKind"] = "ground"
	var barrage_refused: Variant = regroup_ctx.missionRefusal.call(barrage_details)
	var facility_details: Dictionary = barrage_details.duplicate(true)
	facility_details["targetKind"] = "air-base"
	var facility_allowed: Variant = regroup_ctx.missionRefusal.call(facility_details)
	var indep_sweep: Dictionary = sweep.duplicate(true)
	indep_sweep["aircraftIds"] = ["test:air:indep"]
	var indep_allowed: Variant = regroup_ctx.missionRefusal.call(indep_sweep)
	expect.call(sweep_refused is Dictionary and str((sweep_refused as Dictionary).get("code", "")) == "tfb:air-regrouping"
		and barrage_refused is Dictionary and str((barrage_refused as Dictionary).get("code", "")) == "tfb:air-regrouping"
		and facility_allowed == null and indep_allowed == null,
		"TFB §3.3c-D 整编姿态方面军所属航空集团军不得扫荡或轰炸表任务，设施表与独立机不受限")
	state.units[front_id]["posture"] = "offensive"
	var offense_ctx: Dictionary = TfbMatch._standard_context(state, "soviet", game)
	var offense_allowed: Variant = offense_ctx.missionRefusal.call(sweep)
	expect.call(offense_allowed == null, "TFB 进攻姿态方面军所属航空集团军可正常执行扫荡与轰炸")
	state.units[front_id]["posture"] = "regrouping"
	var front_hex := str(state.units[front_id].get("hex", ""))
	var move_target := ""
	for raw_nb: Variant in game.data.board.neighbors.get(front_hex, []):
		if TfbMatch._in_play(game, str(raw_nb)):
			move_target = str(raw_nb)
			break
	state.units[front_id]["posture"] = "offensive"
	var block_offense: Dictionary = TfbMatch._apply_command(state, "soviet",
		{"type": "move-ground", "unitId": front_id, "target": move_target}, game)
	state.units[front_id]["posture"] = "regrouping"
	var block_ground: Dictionary = TfbMatch._apply_command(state, "soviet",
		{"type": "move-ground", "unitId": front_id, "target": move_target}, game)
	expect.call(not block_offense.ok and str(block_offense.errorCode) == "tfb:front-hq-move"
		and not block_ground.ok and str(block_ground.errorCode) == "tfb:front-hq-rail",
		"TFB §3.3c 进攻姿态方面军 HQ 不能移动，整编姿态只能铁路移动（普通地面移动拒绝）")


## TFB §3.3d-A：整编方面军 HQ 铁运 5 RE（复线/运输破坏调整）、合法终点限制与带补给。
static func _front_rail(expect: Callable) -> void:
	var opened: Dictionary = TfbMatch.open("04-festung-kovel", 2468)
	expect.call(opened.ok, "04 方面军铁运用例可构建状态")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	var front_id := ""
	for raw_id: Variant in state.units:
		if str(state.units[raw_id].get("ref", "")) == str(game.runtime.get("frontHq", "")):
			front_id = str(raw_id)
			break
	expect.call(front_id != "", "04 盘上存在方面军 HQ 用于铁运")
	if front_id == "":
		return
	state["kind"] = "playing"
	state["cursor"] = {"turn": 1, "phasing": "soviet", "phase": "movement", "first": "axis"}
	var front: Dictionary = state.units[front_id]
	front["posture"] = "regrouping"
	var from_hex := str(front.get("hex", ""))
	TfbMatch._deposit(state, "soviet", from_hex, 8)
	var options := TfbMatch._front_rail_options(state, "soviet", game)
	var destinations: Array = options.get("destinations", []) if options.get("destinations") is Array else []
	expect.call(bool(options.get("available", false)) and not destinations.is_empty(),
		"TFB §3.3d-A 整编方面军 HQ 在苏方移动阶段给出合法铁运终点")
	if destinations.is_empty():
		return
	var all_far := true
	var axis_hexes: Array = TfbMatch._axis_intrace_combat_hexes(state, game)
	for raw_dest: Variant in destinations:
		var dest_hex := str((raw_dest as Dictionary).get("hex", ""))
		for axis_hex: String in axis_hexes:
			if TfbMatch.HexGrid.distance(dest_hex, axis_hex) <= 5:
				all_far = false
	expect.call(all_far, "TFB §3.3d-A 铁运终点均距在追溯轴心战斗单位超过 5 格")
	var first: Dictionary = destinations[0]
	var first_hex := str(first.get("hex", ""))
	var expected_cost := 5.0 * float(TfbMatch.RailTransport.capacity_factor(
		bool(first.get("trainbusting", false)), bool(first.get("multiTrack", true))))
	expect.call(absf(float(first.get("cost", 0.0)) - expected_cost) < 0.001,
		"TFB §3.3d-A 方面军铁运费用按 5 RE 经复线与运输破坏调整")
	var moved: Dictionary = TfbMatch._apply_command(state, "soviet",
		{"type": "front-hq-rail-move", "unitId": front_id, "hex": first_hex, "takeSupply": true}, game)
	expect.call(moved.ok and str(front.get("hex", "")) == first_hex
		and bool(state.get("frontRailLast", {}).get("takeSupply", false))
		and TfbMatch._has_supply_at(state, "soviet", first_hex),
		"TFB §3.3d-A 整编方面军 HQ 可铁运并免费携带同格补给")
	front["posture"] = "offensive"
	var blocked: Dictionary = TfbMatch._apply_command(state, "soviet",
		{"type": "front-hq-rail-move", "unitId": front_id,
			"hex": str((destinations[0] as Dictionary).get("hex", ""))}, game)
	expect.call(not blocked.ok and str(blocked.errorCode) == "tfb:front-rail-window",
		"TFB §3.3c-A 进攻姿态方面军 HQ 不能铁运")
	front["posture"] = "regrouping"
	front["hex"] = from_hex
	state["railCapRemaining"] = {"soviet": 4.9}
	var short_options := TfbMatch._front_rail_options(state, "soviet", game)
	expect.call((short_options.get("destinations", []) as Array).is_empty(),
		"TFB §3.3d-A 铁路运力不足时不给铁运终点")


static func _front_barrage_marker(expect: Callable) -> void:
	var opened: Dictionary = TfbMatch.open("04-festung-kovel", 4321)
	expect.call(opened.ok and bool(opened.value.record.state.get("frontBarrage", {}).get("available", true)) == false,
		"TFB §3.4 04 剧本声明无炮兵弹幕标记，状态不启用")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	var front_id := ""
	var army_id := ""
	var arty_id := ""
	var axis_id := ""
	var defs := TfbMatch._standard_definitions(game)
	for raw_id: Variant in state.units:
		var id := str(raw_id)
		var unit: Dictionary = state.units[id]
		var def: Dictionary = defs.get(str(unit.get("ref", "")), {})
		var kind := str(def.get("type", ""))
		if str(unit.get("side", "")) == "soviet" and kind == "Front" and front_id == "":
			front_id = id
		elif str(unit.get("side", "")) == "soviet" and kind == "Army" and army_id == "":
			army_id = id
		elif str(unit.get("side", "")) == "soviet" and arty_id == "" \
				and float((def.get("factors", {}) as Dictionary).get("combat", {}).get("barrage", 0.0)) > 0.0:
			arty_id = id
		elif str(unit.get("side", "")) == "axis" and axis_id == "" and bool(unit.get("combat", false)):
			axis_id = id
	expect.call(front_id != "" and army_id != "" and arty_id != "" and axis_id != "",
		"TFB §3.4 测试可定位方面军 HQ、集团军 HQ、炮兵与轴心目标")
	if front_id == "" or army_id == "" or arty_id == "" or axis_id == "":
		return
	var front_hex := "C14.12"
	var army_hex := ""
	for raw_nb: Variant in game.data.board.neighbors.get(front_hex, []):
		if TfbMatch._in_play(game, str(raw_nb)):
			army_hex = str(raw_nb)
			break
	var unit_hex := ""
	for raw_nb: Variant in game.data.board.neighbors.get(army_hex, []):
		if str(raw_nb) != front_hex and TfbMatch._in_play(game, str(raw_nb)):
			unit_hex = str(raw_nb)
			break
	var target_hex := ""
	for raw_nb: Variant in game.data.board.neighbors.get(unit_hex, []):
		var candidate := str(raw_nb)
		if candidate != army_hex and candidate != front_hex and TfbMatch._in_play(game, candidate):
			target_hex = candidate
			break
	expect.call(army_hex != "" and unit_hex != "" and target_hex != "",
		"TFB §3.4 测试地图存在相邻站位链")
	if army_hex == "" or unit_hex == "" or target_hex == "":
		return
	state["kind"] = "playing"
	state["cursor"] = {"turn": 1, "phasing": "soviet", "phase": "movement", "first": "axis"}
	state["frontBarrage"] = {"available": true, "ready": true, "readyTurn": 1,
		"placedHex": "", "placedTurn": 0, "usedUnits": [], "firedTargets": []}
	state.units[front_id]["hex"] = front_hex
	state.units[front_id]["posture"] = "offensive"
	state.units[army_id]["hex"] = army_hex
	state.units[arty_id]["hex"] = unit_hex
	state.units[arty_id]["mode"] = "combat"
	state.units[arty_id]["combat"] = true
	state.units[axis_id]["hex"] = target_hex
	state.units[axis_id]["combat"] = true
	state.units[axis_id]["mode"] = "combat"
	var placed: Dictionary = TfbMatch.apply(state, "soviet", {"type": "front-barrage-place",
		"hex": target_hex}, game)
	expect.call(placed.ok and str(state.frontBarrage.get("placedHex", "")) == target_hex,
		"TFB §3.4a 进攻姿态移动阶段可在邻接集团军 HQ 投送范围内苏军战斗单位之格放置标记")
	if not placed.ok:
		return
	var fired: Dictionary = TfbMatch.apply(state, "soviet", {"type": "front-barrage-volley",
		"unitIds": [arty_id], "hex": target_hex}, game)
	expect.call(fired.ok and (arty_id in state.frontBarrage.get("usedUnits", []))
		and (target_hex in state.frontBarrage.get("firedTargets", [])),
		"TFB §3.4a 弹幕不扣补给且记录本段已用炮兵与目标格")
	var again: Dictionary = TfbMatch.apply(state, "soviet", {"type": "front-barrage-volley",
		"unitIds": [arty_id], "hex": target_hex}, game)
	expect.call(not again.ok, "TFB §3.4a 同段每门炮兵只能对一个目标格执行一次弹幕")
	# §3.4a / §1.6d：炮兵师按 RE 独立射击，可分别对第二个、第三个目标格各射 1 枚 RE。
	var div_id := "test:arty_div"
	var div: Dictionary = state.units[arty_id].duplicate(true)
	div["id"] = div_id
	div["independentRe"] = true
	div["printedRe"] = 2
	div["stepsLost"] = 0
	state.units[div_id] = div
	var extra_targets: Array = []
	for raw_nb: Variant in game.data.board.neighbors.get(target_hex, []):
		var candidate := str(raw_nb)
		if candidate != unit_hex and TfbMatch._in_play(game, candidate) and extra_targets.size() < 2:
			extra_targets.append(candidate)
	expect.call(extra_targets.size() == 2, "TFB §3.4a 标记格存在两个可轰击相邻格")
	if extra_targets.size() == 2:
		state.units[axis_id]["hex"] = str(extra_targets[0])
		state.units[axis_id]["combat"] = true
		state.units[axis_id]["mode"] = "combat"
		var div_one: Dictionary = TfbMatch.apply(state, "soviet", {"type": "front-barrage-volley",
			"unitIds": [div_id], "hex": str(extra_targets[0])}, game)
		expect.call(div_one.ok and not (div_id in state.frontBarrage.get("usedUnits", []))
			and int((state.frontBarrage.get("usedRe", {}) as Dictionary).get(div_id, 0)) == 1,
			"TFB §3.4a 炮兵师首枚 RE 弹幕后仍有剩余 RE")
		state.units[axis_id]["hex"] = str(extra_targets[1])
		state.units[axis_id]["combat"] = true
		state.units[axis_id]["mode"] = "combat"
		var div_two: Dictionary = TfbMatch.apply(state, "soviet", {"type": "front-barrage-volley",
			"unitIds": [div_id], "hex": str(extra_targets[1])}, game)
		expect.call(div_two.ok and (div_id in state.frontBarrage.get("usedUnits", []))
			and int((state.frontBarrage.get("usedRe", {}) as Dictionary).get(div_id, 0)) == 2,
			"TFB §3.4a 炮兵师按 RE 独立射击，耗尽 2 枚 RE 后记入已用炮兵")
	var ended: Dictionary = TfbMatch.apply(state, "soviet", {"type": "front-barrage-end"}, game)
	expect.call(ended.ok and not bool(state.frontBarrage.get("ready", true))
		and int(state.frontBarrage.get("readyTurn", 0)) == 10,
		"TFB §3.4b 弹幕结束后标记放到 9 回合后的回合轨（第 10 回合苏军增援阶段就绪）")
	var options: Dictionary = TfbMatch.standard_options(state, "soviet", game)
	expect.call(not options.get("frontBarrage", {}).get("ready", true)
		and int(options.get("frontBarrage", {}).get("readyTurn", 0)) == 10,
		"TFB §3.4b L3 选项投影反映未就绪与就绪回合")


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


## 剧本 4 遗留补齐：5 Apr 轴心到达表落盘（OCS 13.6）与苏军图外空军基地免费整备/转场（§14.11、15.1A）。
static func _tfb04_arrivals_and_offmap_air(expect: Callable) -> void:
	expect.call(Reinforcements.arrival_hex_allowed("Any detrainable hex",
		{"inPlay": true, "detrainable": true, "enemyCombat": false}),
		"到达表渠道 Any detrainable hex 允许剧本内无敌军战斗单位的可卸车格")
	expect.call(not Reinforcements.arrival_hex_allowed("Any detrainable hex",
		{"inPlay": true, "detrainable": true, "enemyCombat": true}),
		"到达表落点不得是敌方战斗单位所在格")
	expect.call(not Reinforcements.arrival_hex_allowed("Any detrainable hex",
		{"inPlay": true, "detrainable": false, "enemyCombat": false})
		and not Reinforcements.arrival_hex_allowed("Any detrainable hex",
		{"inPlay": false, "detrainable": true, "enemyCombat": false}),
		"到达表落点须在剧本范围内且可卸车")
	expect.call(not Reinforcements.arrival_hex_allowed("Any Army or Army Group HQ",
		{"inPlay": true, "detrainable": true, "enemyCombat": false}),
		"其它到达渠道不按可卸车格渠道放行")
	# 04 图外空军基地纯判定：仅苏军有；免费整备限整备阶段、盒内、非激活；转场按两倍航程与 Aircraft 激活规则。
	var cfg := {"box": "soviet-offmap-air", "side": "soviet", "freeRefit": true, "unlimited": true}
	expect.call(Airfield.box_of(cfg, "soviet") == "soviet-offmap-air" and Airfield.box_of(cfg, "axis") == ""
		and Airfield.box_of({}, "soviet") == "", "图外空军基地按剧本配置归属一方")
	expect.call(Airfield.refit_verdict({"inOffMapBox": true, "side": "soviet", "cfgSide": "soviet",
		"phase": "aircraft-refit", "active": false, "freeRefit": true, "unlimited": true}).ok,
		"图外空军基地整备阶段对盒内非激活飞机免费整备")
	expect.call(not Airfield.refit_verdict({"inOffMapBox": true, "side": "soviet", "cfgSide": "soviet",
		"phase": "movement", "active": false, "freeRefit": true, "unlimited": true}).ok,
		"图外空军基地整备只在飞机整备阶段")
	expect.call(not Airfield.refit_verdict({"inOffMapBox": true, "side": "soviet", "cfgSide": "soviet",
		"phase": "aircraft-refit", "active": true, "freeRefit": true, "unlimited": true}).ok,
		"已激活飞机不重复整备")
	var short_range := Airfield.transfer_verdict({"distance": 100, "printedRange": 48, "airType": "T"})
	expect.call(not short_range.ok and str(short_range.get("errorCode", "")) == "tfb:air-transfer-range",
		"图外基地转场超出两倍航程被拒")
	var fighter_range := Airfield.transfer_verdict({"distance": 57, "printedRange": 81, "airType": "F"})
	var bomber_range := Airfield.transfer_verdict({"distance": 57, "printedRange": 48, "airType": "T"})
	expect.call(fighter_range.ok and fighter_range.value.keepsActive == true
		and bomber_range.ok and bomber_range.value.keepsActive == false,
		"战斗机正常航程内转场保持激活，轰炸机 2 倍航程内转场转非激活")
	expect.call(not Airfield.transfer_verdict({"distance": 5, "printedRange": 0, "airType": "F"}).ok,
		"无印刷航程的飞机不能转场")

	var opened: Dictionary = TfbMatch.open("04-festung-kovel", 1234)
	expect.call(opened.ok, "04 到达与图外基地用例可构建状态")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	state["kind"] = "playing"
	state["cursor"] = {"turn": 3, "phasing": "axis", "phase": "reinforcement", "first": "axis"}
	state["date"] = "1944-04-05"
	state["turn"] = 3
	var options: Dictionary = TfbMatch.standard_options(state, "axis", game)
	var entry: Dictionary = {}
	for raw: Variant in options.get("arrivals", {}).get("entries", []):
		if str((raw as Dictionary).get("ref", "")) == "Ge 2/505 Tiger Co":
			entry = raw
			break
	expect.call(not entry.is_empty() and (entry.get("hexes", []) as Array).has("C14.12"),
		"04 5 Apr 轴心到达表 Ge 2/505 Tiger Co 出现在增援阶段选项")
	var gate: Dictionary = TfbMatch.apply(state, "axis", {"type": "complete-phase"}, game)
	expect.call(not gate.ok and str(gate.get("errorCode", "")) == "tfb:arrivals-open",
		"04 到达表单位未落盘前轴心增援阶段不得收口")
	var bad: Dictionary = TfbMatch.apply(state, "axis", {"type": "tfb-arrival-place",
		"ref": "Ge 2/505 Tiger Co", "hex": "C1.01"}, game)
	expect.call(not bad.ok and str(bad.get("errorCode", "")) == "tfb:arrival-hex",
		"04 到达表单位不能放到剧本范围外的格")
	var wrong_side: Dictionary = TfbMatch.apply(state, "soviet", {"type": "tfb-arrival-place",
		"ref": "Ge 2/505 Tiger Co", "hex": "C14.12"}, game)
	expect.call(not wrong_side.ok, "到达表放置动作只能由当前行动方执行")
	var placed: Dictionary = TfbMatch.apply(state, "axis", {"type": "tfb-arrival-place",
		"ref": "Ge 2/505 Tiger Co", "hex": "C14.12"}, game)
	var new_row: Dictionary = state.units.get("04-festung-kovel:arr:1", {})
	expect.call(placed.ok and str(new_row.get("ref", "")) == "Ge 2/505 Tiger Co"
		and str(new_row.get("hex", "")) == "C14.12" and str(new_row.get("side", "")) == "axis"
		and new_row.get("combat", false) == true,
		"04 5 Apr 轴心到达表 Ge 2/505 Tiger Co 落到可卸车格并建算子入盘")
	expect.call((state.get("arrivalsPlaced", []) as Array).size() == 1
		and str((state.get("arrivalsPlaced", [])[0] as Dictionary).get("key", "")) == "1944-04-05|axis|0|0",
		"04 到达落盘记入到达台账")
	var again: Dictionary = TfbMatch.apply(state, "axis", {"type": "tfb-arrival-place",
		"ref": "Ge 2/505 Tiger Co", "hex": "C14.12"}, game)
	expect.call(not again.ok and str(again.get("errorCode", "")) == "tfb:arrival-none",
		"同一到达条目不得重复放置")
	expect.call(not TfbMatch.standard_options(state, "axis", game).has("arrivals"),
		"到达落盘后不再出现在增援阶段选项")
	state["axisReinforcement"] = {"turn": 3, "sp": 2, "alerts": 1, "draws": []}
	var closed: Dictionary = TfbMatch.apply(state, "axis", {"type": "complete-phase"}, game)
	expect.call(closed.ok, "04 到达落盘且增援配额结清后轴心增援阶段可收口（%s）" % str(closed.get("errorMessage", "")))

	# 苏军图外空军基地：路由、整备与转场。
	var cfg2: Dictionary = TfbMatch._offmap_air_config(game)
	expect.call(Airfield.box_of(cfg2, "soviet") == "soviet-offmap-air" and Airfield.box_of(cfg2, "axis") == "",
		"04 图外空军基地只配置给苏军")
	var definitions: Dictionary = TfbMatch._standard_definitions(game)
	var fighter: Dictionary = {}
	var bomber: Dictionary = {}
	for raw_plane: Variant in state.airPending:
		var row: Dictionary = (raw_plane as Dictionary)
		if str(row.get("side", "")) != "soviet":
			continue
		var def: Dictionary = definitions.get(str(row.get("ref", "")), {})
		var kind := str(def.get("aircraftType", ""))
		if fighter.is_empty() and kind.contains("F") and int(def.get("rangeHexes", 0)) == 81:
			fighter = row.duplicate(true)
		if bomber.is_empty() and kind == "T" and int(def.get("rangeHexes", 0)) == 48:
			bomber = row.duplicate(true)
	expect.call(not fighter.is_empty() and not bomber.is_empty(), "04 待置机群含 Yak.9（F/81）与 IL.2（T/48）")
	if fighter.is_empty() or bomber.is_empty():
		return
	for plane: Dictionary in [fighter, bomber]:
		plane["hex"] = ""
		plane["box"] = "soviet-offmap-air"
		plane["mapGroup"] = ""
	state["airOffMap"] = [fighter, bomber]
	state["aircraft"] = {}
	state["cursor"] = {"turn": 3, "phasing": "soviet", "phase": "aircraft-refit", "first": "axis"}
	var axis_try: Dictionary = TfbMatch.apply(state, "axis", {"type": "tfb-air-refit-box"}, game)
	expect.call(not axis_try.ok, "轴心不能使用苏军图外空军基地整备")
	var air_box_refit: Dictionary = TfbMatch.standard_options(state, "soviet", game).get("airBox", {})
	expect.call(int(air_box_refit.get("refitReady", -1)) == 2 and str(air_box_refit.get("phase", "")) == "aircraft-refit",
		"04 飞机整备阶段 airBox 选项报告盒内 2 架待整备飞机")
	var refit: Dictionary = TfbMatch.apply(state, "soviet", {"type": "tfb-air-refit-box"}, game)
	expect.call(refit.ok and fighter.get("active", false) == true and bomber.get("active", false) == true,
		"04 苏军图外空军基地在飞机整备阶段免费整备盒内飞机（不限容量）")
	var refit_again: Dictionary = TfbMatch.apply(state, "soviet", {"type": "tfb-air-refit-box"}, game)
	expect.call(not refit_again.ok and str(refit_again.get("errorCode", "")) == "tfb:offmap-refit-roster",
		"已激活飞机不再重复整备")
	var early: Dictionary = TfbMatch.apply(state, "soviet", {"type": "tfb-air-transfer",
		"aircraftId": str(fighter.id), "hex": "C18.12"}, game)
	expect.call(not early.ok and str(early.get("errorCode", "")) == "tfb:air-transfer-phase",
		"图外基地转场只在移动阶段进行（14.11）")
	state["cursor"]["phase"] = "movement"
	var air_box: Dictionary = TfbMatch.standard_options(state, "soviet", game).get("airBox", {})
	expect.call((air_box.get("boxPlanes", []) as Array).size() == 2
		and (air_box.get("mapBases", []) as Array) == ["C18.12", "C32.9", "C34.14"]
		and int(air_box.get("refitReady", -1)) == 0,
		"04 移动阶段 airBox 选项列出盒内两机与苏军三个地图基地")
	var dist_c18: int = TfbMatch._offmap_air_distance(game, "C18.12")
	expect.call(dist_c18 == 57, "04 图外基地到 C18.12 的距离 = 40 + 17 = 57 格")
	var non_base: Dictionary = TfbMatch.apply(state, "soviet", {"type": "tfb-air-transfer",
		"aircraftId": str(fighter.id), "hex": "C14.12"}, game)
	expect.call(not non_base.ok and str(non_base.get("errorCode", "")) == "tfb:air-transfer-target",
		"图外基地转场只能落到本方地图空军基地")
	var moved_f: Dictionary = TfbMatch.apply(state, "soviet", {"type": "tfb-air-transfer",
		"aircraftId": str(fighter.id), "hex": "C18.12"}, game)
	expect.call(moved_f.ok and state.aircraft.has(str(fighter.id))
		and str(fighter.get("hex", "")) == "C18.12" and str(fighter.get("box", "x")) == ""
		and fighter.get("active", false) == true and state.airOffMap.size() == 1,
		"04 战斗机 Yak.9 从图外基地转到 C18.12（57/81 正常航程内）保持激活")
	var moved_b: Dictionary = TfbMatch.apply(state, "soviet", {"type": "tfb-air-transfer",
		"aircraftId": str(bomber.id), "hex": "C18.12"}, game)
	expect.call(moved_b.ok and bomber.get("active", true) == false and str(bomber.get("hex", "")) == "C18.12"
		and state.airOffMap.is_empty(),
		"04 IL.2 转场到 57 格外（2×48 内、超正常航程）转成非激活（14.11）")
	var inactive_back: Dictionary = TfbMatch.apply(state, "soviet", {"type": "tfb-air-transfer",
		"aircraftId": str(bomber.id), "direction": "to-box"}, game)
	expect.call(not inactive_back.ok and str(inactive_back.get("errorCode", "")) == "tfb:air-transfer-active",
		"非激活飞机不得转场回图外基地")
	var back: Dictionary = TfbMatch.apply(state, "soviet", {"type": "tfb-air-transfer",
		"aircraftId": str(fighter.id), "direction": "to-box"}, game)
	expect.call(back.ok and state.airOffMap.size() == 1
		and str(fighter.get("hex", "x")) == "" and str(fighter.get("box", "")) == "soviet-offmap-air"
		and fighter.get("active", false) == true and not state.aircraft.has(str(fighter.id)),
		"04 战斗机 Yak.9 从地图基地 C18.12 转场回图外基地仍保持激活")

## 剧本 3「维捷布斯克：冬季围城」：双方面军姿态、苏军可变补员、轴心 Pax、撤离与到达记账、维捷布斯克三档胜负。
static func _tfb03_vitebsk(expect: Callable) -> void:
	var decisive: Dictionary = Victory.vitebsk({"sovietBothVitebsk": true})
	expect.call(decisive.ok and decisive.value.winner == "soviet" and decisive.value.level == "decisive",
		"03 胜负：苏军占维捷布斯克两格为苏军决定性胜利")
	var axis_win: Dictionary = Victory.vitebsk({"axisOccupiesVitebsk": true, "axisTraceWithoutKessel": true})
	expect.call(axis_win.ok and axis_win.value.winner == "axis" and axis_win.value.level == "victory",
		"03 胜负：轴心占格且处于无需 Kessel HQ 的追溯补给为轴心胜利")
	var cut_off: Dictionary = Victory.vitebsk({"axisOccupiesVitebsk": true, "axisTraceWithoutKessel": false})
	expect.call(cut_off.ok and cut_off.value.winner == "soviet" and cut_off.value.level == "minor",
		"03 胜负：轴心占格但断补为苏军小胜")
	var kessel_only: Dictionary = Victory.vitebsk({"axisOccupiesVitebsk": true, "axisTraceWithoutKessel": false,
		"axisTraceKesselOnly": true})
	expect.call(kessel_only.ok and kessel_only.value.winner == "soviet" and kessel_only.value.level == "minor"
		and kessel_only.value.facts.axisTraceKesselOnly == true,
		"03 胜负：轴心占格仅靠 Kessel HQ 取得追溯补给仍为苏军小胜")
	var none_held: Dictionary = Victory.vitebsk({})
	expect.call(none_held.ok and none_held.value.winner == "soviet" and none_held.value.level == "minor",
		"03 胜负：轴心未占维捷布斯克格按苏军小胜")
	var opened: Dictionary = TfbMatch.open("03-vitebsk-winter-siege", 1234)
	expect.call(opened.ok, "03 维捷布斯克用例可构建状态 %s" % opened.get("errorMessage", ""))
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	expect.call(str(state.date) == "1943-12-15" and int(state.turn) == 1
		and str(state.weather.get("ground", "")) == "freeze" and str(state.weather.get("flight", "")) == "limited"
		and state.weather.get("ice", false) == true,
		"03 开局 1943-12-15 天气 Freeze / Limited Flight / River Ice")
	var garrisons := {}
	for raw_id: Variant in (state.units as Dictionary):
		var unit: Dictionary = state.units[raw_id]
		if unit.get("garrison", false) == true:
			garrisons[str(unit.get("hex", ""))] = bool(unit.get("garrisonActive", false))
	expect.call(garrisons.get("B18.18", false) == true and garrisons.get("B18.19", false) == true
		and garrisons.get("B7.26", true) == false and garrisons.size() == 3,
		"03 初设守备队仅维捷布斯克两格已激活，Polotsk（B7.26）未激活")
	var fronts: Array = TfbMatch._front_hq_units(state, game)
	expect.call(fronts.size() == 2 and str((fronts[0] as Dictionary).get("posture", "")) == "offensive"
		and int((fronts[0] as Dictionary).get("turnsInPosture", 0)) == 4
		and int((fronts[1] as Dictionary).get("turnsInPosture", 0)) == 4,
		"03 两方面军（1st Baltic / Western）开局均为进攻姿态第 4 回合")
	expect.call(TfbMatch._in_play(game, "B8.15") and TfbMatch._in_play(game, "B10.15")
		and TfbMatch._in_play(game, "B20.15") and TfbMatch._in_play(game, "B24.15")
		and not TfbMatch._in_play(game, "B7.15"),
		"03 勘误 row-15 可玩格（B8.15/B10.15/B20.15）与 B24.15 越界补给源纳入盘面，其余边界外格仍出局")
	var div_256_id := ""
	for raw_unit_id: Variant in (state.units as Dictionary).keys():
		var row: Dictionary = state.units[raw_unit_id]
		if str(row.get("ref", "")) == "Ge 256 Inf Div":
			div_256_id = str(raw_unit_id)
	expect.call(div_256_id != "" and str(state.units[div_256_id].get("hex", "")) == "B20.15"
		and bool(state.units[div_256_id].get("combat", false)),
		"03 初设 Ge 256 Inf Div（减损 1 步）落在勘误可玩格 B20.15")
	var sov_bases: Array = TfbMatch._friendly_airbase_hexes(game, "soviet")
	var axis_bases: Array = TfbMatch._friendly_airbase_hexes(game, "axis")
	expect.call(sov_bases.has("B18.30") and sov_bases.has("B26.33") and axis_bases.has("B7.25")
		and axis_bases.has("B17.20"),
		"03 三级空军基地（B18.30/B26.33、B7.25/B17.20）可用于初设落机与整备")
	var pending0: Array = TfbMatch._pending_arrivals(state, game, "axis")
	expect.call(pending0.size() == 3 and str((pending0[0] as Dictionary).get("ref", "")) == "Ge 1/505 Tiger Co"
		and str((pending0[2] as Dictionary).get("ref", "")) == "Ge 3/505 Tiger Co"
		and str((pending0[0] as Dictionary).get("channel", "")) == "Any detrainable hex"
		and (TfbMatch._pending_arrivals(state, game, "soviet") as Array).is_empty(),
		"03 15 Dec 轴心到达表为三枚 Tiger Co（任意可卸车格），苏军无到达")
	var hqs: Array = TfbMatch._legal_soviet_army_hqs(state, game)
	expect.call(hqs == ["B15.26", "B15.29", "B19.30", "B22.28", "B24.15", "B25.21"],
		"03 处于追溯补给中的苏军集团军 HQ 六处（不含方面军 HQ）")
	expect.call((state.axisReinforcementHqs as Array) == ["B11.31", "B17.35", "B19.24", "B20.19", "B7.26"],
		"03 处于追溯补给中的轴心 HQ 五处")

	# 苏军每回合 3 SP 可变补员：只能拆放到在 Trace 的集团军 HQ。
	state["kind"] = "playing"
	state["cursor"] = {"turn": 1, "phasing": "soviet", "phase": "reinforcement", "first": "soviet"}
	var sov_options: Dictionary = TfbMatch.standard_options(state, "soviet", game).get("sovietReinforcement", {})
	expect.call(int(sov_options.get("sp", 0)) == 3 and int(sov_options.get("remaining", 0)) == 3
		and (sov_options.get("hqs", []) as Array).size() == 6,
		"03 苏军增援阶段选项报告每回合 3 SP 与六个合法集团军 HQ 落点")
	var front_try: Dictionary = TfbMatch.apply(state, "soviet", {"type": "tfb-reinforce-soviet-sp",
		"hex": "B26.33", "sp": 1}, game)
	expect.call(not front_try.ok and str(front_try.get("errorCode", "")) == "tfb:reinforcement-hq",
		"03 苏军补员 SP 不得放到方面军 HQ 格")
	var sov_over: Dictionary = TfbMatch.apply(state, "soviet", {"type": "tfb-reinforce-soviet-sp",
		"hex": "B15.26", "sp": 4}, game)
	expect.call(not sov_over.ok and str(sov_over.get("errorCode", "")) == "tfb:reinforcement-sp",
		"03 苏军补员每回合合计不得超过 3 SP")
	var sov_two: Dictionary = TfbMatch.apply(state, "soviet", {"type": "tfb-reinforce-soviet-sp",
		"hex": "B15.26", "sp": 2}, game)
	var dump_a: Dictionary = state.dumps.get("soviet:hex:B15.26", {})
	expect.call(sov_two.ok and int(dump_a.get("tokens", 0)) == 8,
		"03 苏军补员 2 SP 放到 B15.26 集团军 HQ 生成 8T 补给堆")
	var sov_one: Dictionary = TfbMatch.apply(state, "soviet", {"type": "tfb-reinforce-soviet-sp",
		"hex": "B24.15", "sp": 1}, game)
	var dump_b: Dictionary = state.dumps.get("soviet:hex:B24.15", {})
	expect.call(sov_one.ok and int(dump_b.get("tokens", 0)) == 4
		and ((TfbMatch._soviet_reinforcement_status(state).get("places", [])) as Array).size() == 2,
		"03 苏军补员 3 SP 可拆分放到第二个集团军 HQ 并记入本回合台账")
	expect.call(not TfbMatch.standard_options(state, "soviet", game).has("sovietReinforcement"),
		"03 苏军 3 SP 放完后不再给出补员选项")
	var front0_id := str((fronts[0] as Dictionary).get("id", ""))
	var front1_id := str((fronts[1] as Dictionary).get("id", ""))
	state.units[front0_id]["turnsInPosture"] = 9
	var regroup_gate: Dictionary = TfbMatch.apply(state, "soviet", {"type": "complete-phase"}, game)
	expect.call(not regroup_gate.ok and str(regroup_gate.get("errorCode", "")) == "tfb:front-regroup",
		"03 方面军进攻姿态满 9 回合未转整编时苏军增援阶段不得收口")
	state.units[front0_id]["turnsInPosture"] = 4

	# 轴心每回合 2 Pax：只能放到在 Trace 的 HQ，每回合重置额度。
	state["cursor"] = {"turn": 1, "phasing": "axis", "phase": "reinforcement", "first": "soviet"}
	var pax_bad: Dictionary = TfbMatch.apply(state, "axis", {"type": "tfb-reinforce-pax",
		"hex": "B18.18", "pax": 1}, game)
	expect.call(not pax_bad.ok and str(pax_bad.get("errorCode", "")) == "tfb:reinforcement-hq",
		"03 轴心 Pax 只能放到处于追溯补给中的 HQ")
	var pax_two: Dictionary = TfbMatch.apply(state, "axis", {"type": "tfb-reinforce-pax",
		"hex": "B11.31", "pax": 2}, game)
	var axis_rep: Dictionary = state.replacements.get("axis", {})
	expect.call(pax_two.ok and int(axis_rep.get("pax", 0)) == 2 and str(axis_rep.get("hex", "")) == "B11.31",
		"03 轴心 2 Pax 放到 B11.31 HQ 并记入轴心补员池")
	var pax_over: Dictionary = TfbMatch.apply(state, "axis", {"type": "tfb-reinforce-pax",
		"hex": "B11.31", "pax": 1}, game)
	expect.call(not pax_over.ok and str(pax_over.get("errorCode", "")) == "tfb:reinforcement-pax",
		"03 轴心 Pax 每回合合计不得超过 2")
	state["turn"] = 2
	state["cursor"] = {"turn": 2, "phasing": "axis", "phase": "reinforcement", "first": "soviet"}
	var pax_next: Dictionary = TfbMatch.apply(state, "axis", {"type": "tfb-reinforce-pax",
		"hex": "B11.31", "pax": 1}, game)
	expect.call(pax_next.ok and int((state.replacements.axis as Dictionary).get("pax", 0)) == 3,
		"03 下一回合轴心 Pax 额度刷新，可再放 1 Pax")

	# B20.15 勘误可玩格：Ge 256 Inf Div 从 B20.15 出发不再被判 move:outside。
	# （该减损面 mobility 为空是 TFB 全域旧账，这里临时给 leg 只为把出发点判定测到。）
	var saved_256_mobility := str(state.units[div_256_id].get("mobility", "")) if div_256_id != "" else ""
	state["cursor"] = {"turn": 2, "phasing": "axis", "phase": "movement", "first": "soviet"}
	if div_256_id != "":
		state.units[div_256_id]["mobility"] = "leg"
	var plan_256: Dictionary = TfbMatch.plan_movement(state, "axis", div_256_id, game)
	if div_256_id != "":
		state.units[div_256_id]["mobility"] = saved_256_mobility
	expect.call(div_256_id != "" and str(plan_256.get("errorCode", "")) != "move:outside"
		and str(plan_256.get("errorCode", "")) != "move:unit",
		"03 Ge 256 Inf Div 在 B20.15 的地面移动规划通过范围/可用性判定（不再 move:outside）")

	# 方面军 HQ 移动与铁运：进攻姿态不能移动；整编姿态铁运须指定方面军。
	state["cursor"] = {"turn": 2, "phasing": "soviet", "phase": "movement", "first": "soviet"}
	var front_move: Dictionary = TfbMatch.apply(state, "soviet", {"type": "move-ground",
		"unitId": front0_id, "target": "B26.34"}, game)
	expect.call(not front_move.ok and str(front_move.get("errorCode", "")) == "tfb:front-hq-move",
		"03 进攻姿态的方面军 HQ 不能地面移动（§3.3c）")
	state.units[front0_id]["posture"] = "regrouping"
	state.units[front1_id]["posture"] = "regrouping"
	var rail_options: Dictionary = TfbMatch._front_rail_options(state, "soviet", game)
	var rail_entries: Array = rail_options.get("entries", [])
	expect.call(rail_entries.size() == 2
		and str((rail_entries[0] as Dictionary).get("unitId", "")) == front0_id
		and ((rail_entries[0] as Dictionary).get("destinations", []) as Array).size() == 6
		and ((rail_entries[1] as Dictionary).get("destinations", []) as Array).size() == 0,
		"03 整编后方面军铁运选项按方面军分行：1st Baltic 6 个可落格，Western 受另一面军 15 格间距限制为 0")
	var rail_ambiguous: Dictionary = TfbMatch.apply(state, "soviet", {"type": "front-hq-rail-move",
		"hex": "B31.32"}, game)
	expect.call(not rail_ambiguous.ok and str(rail_ambiguous.get("errorCode", "")) == "tfb:front-rail-unit",
		"03 多个整编方面军时铁运必须显式指定 unitId")
	var rail_off: Dictionary = TfbMatch.apply(state, "soviet", {"type": "front-hq-rail-move",
		"unitId": front0_id, "hex": "B31.32"}, game)
	expect.call(not rail_off.ok and str(rail_off.get("errorCode", "")) == "tfb:front-rail-dest",
		"03 方面军不得铁运到距另一面军 15 格内或离轴心追溯战斗单位过近的格")

	# 胜负事实与终局：开局轴心两格 → 轴心胜利；苏军占两格 → 苏军决定性胜利。
	var start_facts: Dictionary = TfbMatch._vitebsk_facts(state, game)
	expect.call(start_facts.sovietBothVitebsk == false and start_facts.axisOccupiesVitebsk == true
		and start_facts.axisTraceWithoutKessel == true and start_facts.axisTraceKesselOnly == false,
		"03 开局维捷布斯克两格由轴心占领且处于无需 Kessel HQ 的追溯补给")
	var axis_settle: Dictionary = TfbMatch._settle_terminal(state, game)
	expect.call(axis_settle.ok and str(state.get("outcome", "")) == "axis"
		and str((state.get("victory", {}) as Dictionary).get("level", "")) == "victory",
		"03 终局模式 vitebsk：轴心占住维捷布斯克可追溯补给判轴心胜利")
	var opened_soviet: Dictionary = TfbMatch.open("03-vitebsk-winter-siege", 1234)
	if not opened_soviet.ok:
		return
	var game_s: Dictionary = opened_soviet.value
	var state_s: Dictionary = game_s.record.state
	var cleared := 0
	for raw_id: Variant in (state_s.units as Dictionary).keys():
		var row: Dictionary = state_s.units[raw_id]
		if str(row.get("hex", "")) in ["B18.18", "B18.19"]:
			(state_s.units as Dictionary).erase(raw_id)
			cleared += 1
	var movers: Array = []
	for raw_id: Variant in (state_s.units as Dictionary).keys():
		var row: Dictionary = state_s.units[raw_id]
		if str(row.get("side", "")) == "soviet" and str(row.get("hex", "")) != "" and movers.size() < 2:
			movers.append(str(raw_id))
	expect.call(cleared >= 2 and movers.size() == 2, "03 维捷布斯克两格原有轴心守备队可清空并移入苏军单位")
	if movers.size() == 2:
		state_s.units[movers[0]]["hex"] = "B18.18"
		state_s.units[movers[1]]["hex"] = "B18.19"
	var sov_facts: Dictionary = TfbMatch._vitebsk_facts(state_s, game_s)
	expect.call(sov_facts.sovietBothVitebsk == true and sov_facts.axisOccupiesVitebsk == false,
		"03 苏军占维捷布斯克两格时判定事实为两格占领、轴心未占")
	var sov_settle: Dictionary = TfbMatch._settle_terminal(state_s, game_s)
	expect.call(sov_settle.ok and str(state_s.get("outcome", "")) == "soviet"
		and str((state_s.get("victory", {}) as Dictionary).get("level", "")) == "decisive",
		"03 苏军占两格终局判苏军决定性胜利")

	# 撤离、到达记账与到达表进度。
	var opened_late: Dictionary = TfbMatch.open("03-vitebsk-winter-siege", 1234)
	if not opened_late.ok:
		return
	var game_l: Dictionary = opened_late.value
	var state_l: Dictionary = game_l.record.state
	var before_count: int = (state_l.units as Dictionary).size()
	TfbMatch._apply_scheduled_withdrawals(state_l, game_l, "1943-12-29")
	var ledger: Array = state_l.get("withdrawals", [])
	var refs: Array = []
	for raw_w: Variant in ledger:
		refs.append(str((raw_w as Dictionary).get("ref", "")))
	expect.call(ledger.size() == 10 and (state_l.units as Dictionary).size() == before_count - 10
		and refs.has("Sov HQ 10th Gd Army") and refs.has("Sov 21 Gd Rifle Div") and refs.has("Sov 312 Rifle Div")
		and str((ledger[0] as Dictionary).get("date", "")) == "1943-12-29"
		and str((ledger[0] as Dictionary).get("side", "")) == "soviet",
		"03 29 Dec 撤离名单 10 条苏军单位全部移出盘面并记入撤离台账")
	TfbMatch._apply_arrival_grants(state_l, game_l, "1943-12-19")
	TfbMatch._apply_arrival_grants(state_l, game_l, "1943-12-19")
	var grants: Array = state_l.get("arrivalGrants", [])
	expect.call(grants.size() == 1 and str((grants[0] as Dictionary).get("kind", "")) == "rp"
		and str((grants[0] as Dictionary).get("note", "")).contains("Tiger Repl")
		and str((grants[0] as Dictionary).get("key", "")) == "1943-12-19|axis|0|0",
		"03 19 Dec 轴心到达表补员条目 1x Tiger Repl 记入到达补员台账且不重复记账")
	state_l["date"] = "1943-12-19"
	var pending_hq: Array = TfbMatch._pending_arrivals(state_l, game_l, "axis")
	expect.call(pending_hq.size() == 1 and str((pending_hq[0] as Dictionary).get("ref", "")) == "Ge HQ 3 Pz Army"
		and str((pending_hq[0] as Dictionary).get("key", "")) == "1943-12-19|axis|0|1",
		"03 19 Dec 轴心到达表只把 Ge HQ 3 Pz Army 留作落盘条目（rp 不进落点流程）")


## 剧本 2「解放攻势」：5.0a 战役计分与阈值、首回合预定天气与之后掷骰、4 月连续泥泞提前终局、
## 四面方面军姿态/限额（3 月 1 日起限一面）、撤编与非算子到达件记账、到达渠道（HQ 格 / 空军基地）与飞机落盘。
static func _tfb02_liberation_offensive(expect: Callable) -> void:
	# 5.0a 胜负：苏军 ≥6，轴心 ≤3，其余平局；集团军 HQ +1，中央集团军群 HQ 每个 +2。
	var sov_win: Dictionary = Victory.campaign({"cityVP": 6})
	var draw_mid: Dictionary = Victory.campaign({"cityVP": 5})
	var axis_win: Dictionary = Victory.campaign({"cityVP": 3})
	var draw_low: Dictionary = Victory.campaign({"cityVP": 4})
	expect.call(sov_win.ok and str(sov_win.value.get("winner", "")) == "soviet" and int(sov_win.value.get("vp", 0)) == 6
		and draw_mid.ok and str(draw_mid.value.get("winner", "")) == "draw"
		and axis_win.ok and str(axis_win.value.get("winner", "")) == "axis"
		and draw_low.ok and str(draw_low.value.get("winner", "")) == "draw",
		"02 §5.0a：净 VP ≥6 苏联胜利、≤3 轴心胜利、4–5 平局")
	var hq_vp: Dictionary = Victory.campaign({"cityVP": 1, "armyHqLosses": 1, "armyGroupHqLosses": 2,
		"westExitCorps": 1})
	expect.call(hq_vp.ok and int(hq_vp.value.get("vp", 0)) == 7 and str(hq_vp.value.get("winner", "")) == "soviet"
		and str(hq_vp.value.get("facts", {}).get("mode", "")) == "campaign",
		"02 §5.0a：消灭集团军/坦克集团军 HQ +1、中央集团军群 HQ 每次 +2、西缘退出 ≥4RE 军 +1 可累计（1+1+2×2+1=7）")

	var opened: Dictionary = TfbMatch.open("02-liberation-offensive", 4242)
	expect.call(opened.ok, "02 解放攻势用例可构建状态（%s）" % str(opened.get("errorMessage", "")))
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	expect.call(str(state.get("date", "")) == "1944-01-26" and int(state.get("turn", 0)) == 1
		and int(game.data.meta.get("turns", 0)) == 27
		and (state.get("units", {}) as Dictionary).size() == 695
		and (state.get("openingAlertDraws", []) as Array).size() == 24
		and (state.get("openingAlerts", []) as Array).is_empty(),
		"02 开局 1944-01-26、27 回合：671 初设 + 24 预置警报全部落盘（共 695），待抽警报清空")
	var weather0: Dictionary = state.get("weather", {})
	expect.call(str(weather0.get("ground", "")) == "freeze" and str(weather0.get("flight", "")) == "none"
		and weather0.get("ice", false) == true,
		"02 首回合 1.8a 预定天气：Freeze / No Flight / River Ice")
	expect.call(str((state.get("control", {}) as Dictionary).get("D16.15", "")) == "soviet"
		and str((state.get("control", {}) as Dictionary).get("C41.17", "")) == "axis"
		and TfbMatch._in_play(game, "A51.7") and TfbMatch._in_play(game, "D2.27")
		and TfbMatch._in_play(game, "B18.18") and TfbMatch._in_play(game, "C58.3")
		and not TfbMatch._in_play(game, "E1.1"),
		"02 剧本范围为 A–D 四图（E 图格不在范围内）；戈梅尔开局属苏军、戈罗多克属轴心")
	expect.call(str(TfbMatch._weather_preset(game, "1944-01-26").get("ground", "")) == "freeze"
		and TfbMatch._weather_preset(game, "1944-01-29").is_empty(),
		"02 只有首日 26 Jan 为预定天气，其后按天气表掷骰")

	# 四面方面军初设姿态与回合数（1st Baltic 进攻第 4 回合、1st Belo 进攻第 3 回合、Western/2nd Belo 整编第 3 回合）。
	var fronts := {}
	var all_posture_present := true
	for raw_front: Variant in TfbMatch._front_hq_units(state, game):
		var front_row: Dictionary = raw_front
		fronts[str(front_row.get("ref", ""))] = front_row
		if str(front_row.get("posture", "")) == "" or not front_row.has("turnsInPosture") \
				or str(front_row.get("hex", "")) == "":
			all_posture_present = false
	var f_baltic: Dictionary = fronts.get("Sov HQ 1st Baltic Front", {})
	var f_western: Dictionary = fronts.get("Sov HQ Western Front", {})
	var f_belo2: Dictionary = fronts.get("Sov HQ 2nd Belo Front", {})
	var f_belo1: Dictionary = fronts.get("Sov HQ 1st Belo Front", {})
	expect.call(fronts.size() == 4 and all_posture_present
		and str(f_baltic.get("posture", "")) == "offensive" and int(f_baltic.get("turnsInPosture", -1)) == 4
		and str(f_western.get("posture", "")) == "regrouping" and int(f_western.get("turnsInPosture", -1)) == 3
		and str(f_belo2.get("posture", "")) == "regrouping" and int(f_belo2.get("turnsInPosture", -1)) == 3
		and str(f_belo1.get("posture", "")) == "offensive" and int(f_belo1.get("turnsInPosture", -1)) == 3
		and str(f_belo2.get("hex", "")) == "D16.15"
		and str(f_belo1.get("hex", "")) == TfbMatch._hex(game, "C58.03"),
		"02 四面方面军初设姿态：1st Baltic 进攻第 4 回合、1st Belo 进攻第 3 回合、Western/2nd Belo 整编第 3 回合")
	var baltic_id := str(f_baltic.get("id", ""))
	var western_id := str(f_western.get("id", ""))
	var belo2_id := str(f_belo2.get("id", ""))
	var belo1_id := str(f_belo1.get("id", ""))

	# 姿态切换：多面军须带 unitId；同时最多两面进攻；整编后方军可转进攻且回合数清零；3 月 1 日起限一面。
	var live: Dictionary = state.duplicate(true)
	live["kind"] = "playing"
	live["cursor"] = {"turn": 1, "phasing": "soviet", "phase": "reinforcement", "first": "soviet"}
	var no_target: Dictionary = TfbMatch.apply(live, "soviet", {"type": "front-posture", "posture": "offensive"}, game)
	expect.call(not no_target.ok and str(no_target.get("errorCode", "")) == "tfb:front-posture-unit",
		"02 四面方面军同场时姿态切换必须指定 unitId")
	var limit_two: Dictionary = TfbMatch.apply(live, "soviet",
		{"type": "front-posture", "unitId": belo2_id, "posture": "offensive"}, game)
	expect.call(not limit_two.ok and str(limit_two.get("errorCode", "")) == "tfb:front-posture-limit",
		"02 已有两面进攻时 2nd Belo 不能转进攻（§3.3e 最多两面）")
	var to_regroup: Dictionary = TfbMatch.apply(live, "soviet",
		{"type": "front-posture", "unitId": baltic_id, "posture": "regrouping"}, game)
	var now_two: Dictionary = TfbMatch.apply(live, "soviet",
		{"type": "front-posture", "unitId": belo2_id, "posture": "offensive"}, game)
	expect.call(to_regroup.ok and now_two.ok
		and str(live.units[baltic_id].get("posture", "")) == "regrouping"
		and int(live.units[baltic_id].get("turnsInPosture", -1)) == 0
		and str(live.units[belo2_id].get("posture", "")) == "offensive"
		and int(live.units[belo2_id].get("turnsInPosture", -1)) == 0,
		"02 1st Baltic 转整编后 2nd Belo 可转进攻（仍保持两面），切换后姿态回合清零")
	var closed: Dictionary = TfbMatch.apply(live, "soviet", {"type": "complete-phase"}, game)
	expect.call(closed.ok and str(live.cursor.get("phase", "")) == "movement"
		and str(live.cursor.get("phasing", "")) == "soviet",
		"02 苏军增援段无到达条目与待补员时可直接收口进入移动阶段")
	var feb: Dictionary = state.duplicate(true)
	feb["kind"] = "playing"
	feb["date"] = "1944-02-29"
	feb["cursor"] = {"turn": 1, "phasing": "soviet", "phase": "reinforcement", "first": "soviet"}
	var feb_regroup: Dictionary = TfbMatch.apply(feb, "soviet",
		{"type": "front-posture", "unitId": baltic_id, "posture": "regrouping"}, game)
	var feb_western: Dictionary = TfbMatch.apply(feb, "soviet",
		{"type": "front-posture", "unitId": western_id, "posture": "offensive"}, game)
	var feb_third: Dictionary = TfbMatch.apply(feb, "soviet",
		{"type": "front-posture", "unitId": belo2_id, "posture": "offensive"}, game)
	expect.call(feb_regroup.ok and feb_western.ok and not feb_third.ok
		and str(feb_third.get("errorCode", "")) == "tfb:front-posture-limit",
		"02 2 月 29 日仍允许两面进攻：1st Baltic 转整编后 Western 可转进攻，第三面被拒")
	var mar: Dictionary = state.duplicate(true)
	mar["kind"] = "playing"
	mar["date"] = "1944-03-01"
	mar["cursor"] = {"turn": 1, "phasing": "soviet", "phase": "reinforcement", "first": "soviet"}
	var mar_regroup: Dictionary = TfbMatch.apply(mar, "soviet",
		{"type": "front-posture", "unitId": baltic_id, "posture": "regrouping"}, game)
	var mar_western: Dictionary = TfbMatch.apply(mar, "soviet",
		{"type": "front-posture", "unitId": western_id, "posture": "offensive"}, game)
	expect.call(mar_regroup.ok and not mar_western.ok
		and str(mar_western.get("errorCode", "")) == "tfb:front-posture-limit",
		"02 3 月 1 日起仅允许一面进攻：1st Baltic 转整编后 Western 仍不能转进攻（1st Belo 仍在进攻）")

	# 回合末：日期推进、天气掷骰（Seed 4242）、姿态计时 +1、撤编结算。
	var roll: Dictionary = state.duplicate(true)
	roll["turn"] = 2
	var end2: Dictionary = TfbMatch._on_turn_end(roll, game)
	var w2: Dictionary = roll.get("weather", {})
	expect.call(end2.ok and str(roll.get("date", "")) == "1944-01-29"
		and str(w2.get("ground", "")) == "freeze" and str(w2.get("flight", "")) == "none"
		and w2.get("ice", false) == true
		and int(roll.units[belo1_id].get("turnsInPosture", -1)) == 4
		and int(roll.units[baltic_id].get("turnsInPosture", -1)) == 5
		and int(roll.units[belo2_id].get("turnsInPosture", -1)) == 4
		and int(roll.units[western_id].get("turnsInPosture", -1)) == 4,
		"02 第 2 回合（29 Jan）按天气表掷骰（Seed 4242：Freeze / No Flight / Ice）并推进四面方面军姿态回合")
	var roll2: Dictionary = roll.duplicate(true)
	roll2["turn"] = 3
	var end3: Dictionary = TfbMatch._on_turn_end(roll2, game)
	var w3: Dictionary = roll2.get("weather", {})
	expect.call(end3.ok and str(roll2.get("date", "")) == "1944-02-01"
		and str(w3.get("ground", "")) == "deep-freeze" and str(w3.get("flight", "")) == "none"
		and (roll2.get("withdrawals", []) as Array).size() == 3
		and (roll2.get("arrivalGrants", []) as Array).is_empty()
		and (roll2.units as Dictionary).size() == 693,
		"02 第 3 回合（1 Feb）Deep Freeze / No Flight：回合末结算 3 条撤编（在盘 2 条移出 → 693）")

	# 1.8a：4 月连续掷出第 3 次 Mud 立即终局，不再推进姿态计时/撤编/到达记账。
	var mud: Dictionary = state.duplicate(true)
	mud["turn"] = 20
	mud["date"] = "1944-04-01"
	mud["weatherHistory"] = {"ice": false, "iceNextTurn": false, "freezeRun": 0, "thawRun": 0, "aprilMudRun": 2}
	var end_mud: Dictionary = TfbMatch._on_turn_end(mud, game)
	expect.call(end_mud.ok and mud.get("ended", false) == true and str(mud.get("endReason", "")) == "april-mud"
		and str(mud.get("date", "")) == "1944-04-01"
		and str((mud.get("weather", {}) as Dictionary).get("ground", "")) == "mud"
		and str(mud.get("outcome", "")) == "axis"
		and (mud.get("withdrawals", []) as Array).is_empty()
		and int(mud.units[belo1_id].get("turnsInPosture", -1)) == 3,
		"02 §1.8a 4 月连续第 3 次 Mud 立即终局（april-mud）：按开局 1 VP 判轴心胜利，且不再推进姿态计时/撤编")

	# 5.0a 终局计分：开局仅戈梅尔属苏军 → 1 VP ≤ 3 轴心胜利；死堆 HQ 与城市占领可累计。
	var scoring: Dictionary = state.duplicate(true)
	var settled: Dictionary = TfbMatch._settle_terminal(scoring, game)
	var victory_row: Dictionary = scoring.get("victory", {})
	var settled_facts: Dictionary = victory_row.get("facts", {})
	expect.call(settled.ok and str(scoring.get("outcome", "")) == "axis"
		and str(victory_row.get("level", "")) == "axis" and int(victory_row.get("vp", -1)) == 1
		and str(settled_facts.get("mode", "")) == "campaign"
		and bool(settled_facts.get("cities", {}).get("Gomel", {}).get("held", false)) == true
		and bool(settled_facts.get("cities", {}).get("Minsk", {}).get("held", true)) == false
		and int(settled_facts.get("cityVP", -1)) == 1
		and int(settled_facts.get("eventVP", -1)) == 0 and int(settled_facts.get("westExitCorps", -1)) == 0,
		"02 开局终局计分：苏军仅控戈梅尔（1 VP ≤ 3）→ 轴心胜利，与剧本「开局记为 1 VP」一致；未接线项恒 0")
	var dead_state: Dictionary = state.duplicate(true)
	dead_state["deadPile"] = [
		{"id": "d1", "ref": "Ge HQ 9 Army", "side": "axis"},
		{"id": "d2", "ref": "Ge HQ 3 Pz Army", "side": "axis"},
		{"id": "d3", "ref": "Ge HQ AGC", "side": "axis"},
		{"id": "d4", "ref": "Ge HQ 9 Army", "side": "axis"},
		{"id": "d5", "ref": "Sov HQ 5th Army", "side": "soviet"},
		{"id": "d6", "ref": "Ge 12 Inf Div", "side": "axis"},
	]
	var dead_settled: Dictionary = TfbMatch._settle_terminal(dead_state, game)
	var dead_facts: Dictionary = dead_state.get("victory", {}).get("facts", {})
	expect.call(dead_settled.ok and int(dead_facts.get("armyHqLosses", -1)) == 3
		and int(dead_facts.get("armyGroupHqLosses", -1)) == 1
		and int(dead_state.get("victory", {}).get("vp", -1)) == 6
		and str(dead_state.get("outcome", "")) == "soviet",
		"02 死堆计分：轴心 3 个集团军/坦克集团军 HQ +3、中央集团军群 HQ +2（苏军 HQ 与普通师不计）→ 1+3+2=6 → 苏联胜利")
	var cap_state: Dictionary = state.duplicate(true)
	for printed_minsk: String in ["A51.7", "A52.6", "A52.7", "A53.7"]:
		cap_state.control[TfbMatch._hex(game, printed_minsk)] = "soviet"
	cap_state.control[TfbMatch._hex(game, "A35.22")] = "soviet"
	var cap_settled: Dictionary = TfbMatch._settle_terminal(cap_state, game)
	var cap_cities: Dictionary = cap_state.get("victory", {}).get("facts", {}).get("cities", {})
	expect.call(cap_settled.ok and bool(cap_cities.get("Minsk", {}).get("held", false)) == true
		and bool(cap_cities.get("Vilnius", {}).get("held", false)) == true
		and int(cap_state.get("victory", {}).get("facts", {}).get("cityVP", -1)) == 6
		and str(cap_state.get("outcome", "")) == "soviet",
		"02 城市计分：苏军占明斯克全部 4 格（+3）与维尔纽斯（+2）并保住戈梅尔（+1）→ 6 VP → 苏联胜利")

	# 撤编台账：1944-02-01 三条，在盘两条移出，不在盘的 Sov 2.Gd Tk Corps 仅记账。
	var wd: Dictionary = state.duplicate(true)
	var before_wd: int = (wd.units as Dictionary).size()
	TfbMatch._apply_scheduled_withdrawals(wd, game, "1944-02-01")
	var wd_ledger: Array = wd.get("withdrawals", [])
	var wd_refs: Array = wd_ledger.map(func(row: Dictionary) -> String: return str(row.get("ref", "")))
	var empty_ids := 0
	for raw_wd: Variant in wd_ledger:
		if ((raw_wd as Dictionary).get("unitIds", []) as Array).is_empty():
			empty_ids += 1
	expect.call(wd_ledger.size() == 3 and (wd.units as Dictionary).size() == before_wd - 2
		and wd_refs.has("Sov 106 Rifle Div") and wd_refs.has("Ge 81 Inf Div")
		and wd_refs.has("Sov 2.Gd Tk Corps") and empty_ids == 1
		and str((wd_ledger[0] as Dictionary).get("date", "")) == "1944-02-01",
		"02 1944-02-01 撤编 3 条：Sov 106 Rifle Div 与 Ge 81 Inf Div 移出盘面，不在盘的 Sov 2.Gd Tk Corps 仅记账")

	# 到达表非算子件记账与条件块：02-01 不给件；02-19 两条运输点；03-12 Reserve marker；04-08 条件块跳过。
	var grant_state: Dictionary = state.duplicate(true)
	TfbMatch._apply_arrival_grants(grant_state, game, "1944-02-01")
	expect.call((grant_state.get("arrivalGrants", []) as Array).is_empty(),
		"02 1944-02-01 被撤编组不记入到达补员台账")
	TfbMatch._apply_arrival_grants(grant_state, game, "1944-02-19")
	TfbMatch._apply_arrival_grants(grant_state, game, "1944-02-19")
	var grants_1: Array = (grant_state.get("arrivalGrants", []) as Array).duplicate(true)
	TfbMatch._apply_arrival_grants(grant_state, game, "1944-03-12")
	TfbMatch._apply_arrival_grants(grant_state, game, "1944-04-08")
	var grants_2: Array = (grant_state.get("arrivalGrants", []) as Array).duplicate(true)
	var grant_kinds: Array = grants_1.map(func(row: Dictionary) -> String: return str(row.get("kind", "")))
	var grant_notes: Array = grants_1.map(func(row: Dictionary) -> String: return str(row.get("note", "")))
	expect.call(grants_1.size() == 2 and grant_kinds == ["points", "points"]
		and grant_notes.has("src: 3 Truck Points") and grant_notes.has("src: 1 Wagon Point")
		and grants_2.size() == 3 and str((grants_2[2] as Dictionary).get("kind", "")) == "marker"
		and str((grants_2[2] as Dictionary).get("note", "")).contains("Reserve marker"),
		"02 1944-02-19 记 2 条运输点（3 Truck Points、1 Wagon Point）、1944-03-12 记 Reserve marker；重复记账幂等，04-08 条件块不进常态记账")
	var cond_state: Dictionary = state.duplicate(true)
	cond_state["kind"] = "playing"
	cond_state["date"] = "1944-04-08"
	cond_state["turn"] = 22
	cond_state["cursor"] = {"turn": 22, "phasing": "axis", "phase": "reinforcement", "first": "soviet"}
	var cond_pending: Array = TfbMatch._pending_arrivals(cond_state, game, "axis")
	var cond_refs: Array = cond_pending.map(func(row: Dictionary) -> String: return str(row.get("ref", "")))
	expect.call(cond_pending.size() == 1 and cond_refs.has("Ge 152 Repl Div")
		and not cond_refs.has("Ge He.177") and not cond_refs.has("Ge 21.Pz Div")
		and not cond_refs.has("Ge 5.SS Pz KG Gille Pz"),
		"02 1944-04-08 轴心到达表只留无条件条目 Ge 152 Repl Div，5.0a 条件块（紧急增援/西缘铁路/科韦利）不进常态到达流程")
	var axis_gate: Dictionary = TfbMatch.apply(cond_state, "axis", {"type": "complete-phase"}, game)
	expect.call(not axis_gate.ok and str(axis_gate.get("errorCode", "")) == "tfb:arrivals-open",
		"02 1944-04-08 无条件到达条目 Ge 152 Repl Div 未落盘前轴心增援阶段不得收口")
	var placed_152: Dictionary = TfbMatch.apply(cond_state, "axis", {"type": "tfb-arrival-place",
		"ref": "Ge 152 Repl Div", "hex": "A52.6"}, game)
	var axis_done: Dictionary = TfbMatch.apply(cond_state, "axis", {"type": "complete-phase"}, game)
	expect.call(placed_152.ok and axis_done.ok,
		"02 1944-04-08 落盘 Ge 152 Repl Div 后轴心增援阶段可收口（%s）" % str(axis_done.get("errorMessage", "")))

	# 到达渠道：02-01 轴心「Any Army or Army Group HQ」→ 5 个轴心 HQ 格；02-12 苏军「Any Front HQ」4 格 + 「At any Air Base」25 格。
	var arrive: Dictionary = state.duplicate(true)
	arrive["kind"] = "playing"
	arrive["date"] = "1944-02-01"
	arrive["turn"] = 3
	arrive["cursor"] = {"turn": 3, "phasing": "axis", "phase": "reinforcement", "first": "soviet"}
	var pending_axis: Array = TfbMatch._pending_arrivals(arrive, game, "axis")
	var pending_axis_refs: Array = pending_axis.map(func(row: Dictionary) -> String: return str(row.get("ref", "")))
	expect.call(pending_axis.size() == 2 and pending_axis_refs.has("Ge HQ Freiss Kessel")
		and pending_axis_refs.has("Hun 9 Sec Div")
		and str((pending_axis[0] as Dictionary).get("channel", "")) == "Any Army or Army Group HQ",
		"02 1944-02-01 轴心到达表 2 条（Ge HQ Freiss Kessel、Hun 9 Sec Div），撤编组不进到达流程")
	var arrival_opts: Dictionary = TfbMatch._arrival_options(arrive, "axis", game)
	var ax_hexes: Array = []
	for raw_opt: Variant in arrival_opts.get("entries", []):
		if str((raw_opt as Dictionary).get("ref", "")) == "Hun 9 Sec Div":
			ax_hexes = (raw_opt as Dictionary).get("hexes", [])
	expect.call(ax_hexes.size() == 5 and ax_hexes.has("A52.6") and ax_hexes.has("B11.9")
		and ax_hexes.has("B4.17") and ax_hexes.has("C52.17") and ax_hexes.has("D2.27"),
		"02 「Any Army or Army Group HQ」渠道给出全图 5 个轴心集团军/集团军群 HQ 格（%s）" % str(ax_hexes))
	var bad_hq: Dictionary = TfbMatch.apply(arrive, "axis", {"type": "tfb-arrival-place",
		"ref": "Ge HQ Freiss Kessel", "hex": "D16.15"}, game)
	expect.call(not bad_hq.ok and str(bad_hq.get("errorCode", "")) == "tfb:arrival-hex",
		"02 轴心到达条目不能落到苏军方面军 HQ 格 D16.15（非本方集团军 HQ 格）")
	var placed_hq: Dictionary = TfbMatch.apply(arrive, "axis", {"type": "tfb-arrival-place",
		"ref": "Ge HQ Freiss Kessel", "hex": "A52.6"}, game)
	var hq_row: Dictionary = arrive.units.get("02-liberation-offensive:arr:1", {})
	expect.call(placed_hq.ok and str(hq_row.get("ref", "")) == "Ge HQ Freiss Kessel"
		and str(hq_row.get("hex", "")) == "A52.6" and str(hq_row.get("side", "")) == "axis"
		and (arrive.get("arrivalsPlaced", []) as Array).size() == 1
		and TfbMatch._pending_arrivals(arrive, game, "axis").size() == 1,
		"02 轴心到达 Ge HQ Freiss Kessel 落到 A52.6 集团军 HQ 格并建算子入盘，剩余 1 条待放置")
	var arrive_s: Dictionary = state.duplicate(true)
	arrive_s["kind"] = "playing"
	arrive_s["date"] = "1944-02-12"
	arrive_s["turn"] = 6
	arrive_s["cursor"] = {"turn": 6, "phasing": "soviet", "phase": "reinforcement", "first": "soviet"}
	var pending_sov: Array = TfbMatch._pending_arrivals(arrive_s, game, "soviet")
	var sov_refs: Array = pending_sov.map(func(row: Dictionary) -> String: return str(row.get("ref", "")))
	expect.call(pending_sov.size() == 2 and sov_refs.has("Sov 38 Gd Rifle Div") and sov_refs.has("Sov IL.2"),
		"02 1944-02-12 苏军到达表 2 条（Sov 38 Gd Rifle Div、Sov IL.2）")
	var sov_arrive_opts: Dictionary = TfbMatch._arrival_options(arrive_s, "soviet", game)
	var hq_opts: Array = []
	var air_opts: Array = []
	for raw_sopt: Variant in sov_arrive_opts.get("entries", []):
		var sopt_row: Dictionary = raw_sopt
		if str(sopt_row.get("ref", "")) == "Sov 38 Gd Rifle Div":
			hq_opts = sopt_row.get("hexes", [])
		elif str(sopt_row.get("ref", "")) == "Sov IL.2":
			air_opts = sopt_row.get("hexes", [])
	expect.call(hq_opts.size() == 4 and hq_opts.has("B18.30") and hq_opts.has("B33.11")
		and hq_opts.has("C58.3") and hq_opts.has("D16.15")
		and air_opts.size() == 25 and air_opts.has("B18.30"),
		"02 苏军到达渠道：Any Front HQ 给出四面方面军 HQ 格（4 个）；At any Air Base 给出苏军地图空军基地 25 格")
	var bad_air: Dictionary = TfbMatch.apply(arrive_s, "soviet", {"type": "tfb-arrival-place",
		"ref": "Sov IL.2", "hex": "A51.7"}, game)
	expect.call(not bad_air.ok and str(bad_air.get("errorCode", "")) == "tfb:arrival-hex",
		"02 空军到达条目不能落到非苏军空军基地格 A51.7（明斯克）")
	var placed_air: Dictionary = TfbMatch.apply(arrive_s, "soviet", {"type": "tfb-arrival-place",
		"ref": "Sov IL.2", "hex": "B18.30"}, game)
	var air_ids: Array = (arrive_s.get("aircraft", {}) as Dictionary).keys()
	var air_row: Dictionary = {}
	if not air_ids.is_empty():
		air_row = arrive_s.aircraft[air_ids[0]]
	expect.call(placed_air.ok and air_ids.size() == 1 and str(air_row.get("ref", "")) == "Sov IL.2"
		and str(air_row.get("hex", "")) == "B18.30" and air_row.get("active", false) == true
		and str(air_row.get("side", "")) == "soviet"
		and TfbMatch._pending_arrivals(arrive_s, game, "soviet").size() == 1,
		"02 苏军到达飞机 Sov IL.2 落 B18.30 空军基地后写入 state.aircraft 并激活，剩余 1 条待放置")

	# §14.2a 基地活跃飞机上限 4+等级：Level 1 基地 C56.7 满 5 架后拒绝第 6 架，候选列表剔除满载基地。
	var cap: Dictionary = state.duplicate(true)
	cap["kind"] = "playing"
	cap["turn"] = 6
	cap["cursor"] = {"turn": 6, "phasing": "soviet", "phase": "reinforcement", "first": "soviet"}
	var cap_placed := 0
	var cap_rejected := 0
	var cap_rejected_code := ""
	var cap_options_filtered := false
	var cap_reject_ref := ""
	var cap_reject_date := ""
	for raw_cap_date: Variant in game.runtime.get("turnDates", []):
		var cap_date := str(raw_cap_date)
		cap["date"] = cap_date
		var cap_pending: Array = TfbMatch._pending_arrivals(cap, game, "soviet")
		for raw_cap_p: Variant in cap_pending:
			var cap_p: Dictionary = raw_cap_p
			if str(cap_p.get("channel", "")) != "At any Air Base":
				continue
			var cap_res: Dictionary = TfbMatch.apply(cap, "soviet", {"type": "tfb-arrival-place",
				"ref": str(cap_p.get("ref", "")), "hex": "C56.7"}, game)
			if cap_res.ok:
				cap_placed += 1
				continue
			cap_rejected += 1
			cap_rejected_code = str(cap_res.get("errorCode", ""))
			cap_reject_ref = str(cap_p.get("ref", ""))
			cap_reject_date = cap_date
			var cap_opts: Dictionary = TfbMatch._arrival_options(cap, "soviet", game)
			for raw_cap_opt: Variant in cap_opts.get("entries", []):
				var cap_opt: Dictionary = raw_cap_opt
				if str(cap_opt.get("ref", "")) == cap_reject_ref:
					var cap_hexes: Array = cap_opt.get("hexes", [])
					cap_options_filtered = not cap_hexes.has("C56.7") and cap_hexes.has("B18.30")
			break
		if cap_rejected > 0:
			break
	var cap_fallback: Dictionary = {}
	if cap_rejected > 0 and cap_reject_date != "":
		cap["date"] = cap_reject_date
		cap_fallback = TfbMatch.apply(cap, "soviet", {"type": "tfb-arrival-place",
			"ref": cap_reject_ref, "hex": "B18.30"}, game)
	expect.call(cap_placed == 5 and cap_rejected == 1 and cap_rejected_code == "tfb:airbase-capacity"
		and cap_options_filtered and cap_fallback.ok
		and TfbMatch._active_aircraft_at(cap, "soviet", "C56.7") == 5
		and TfbMatch._active_aircraft_at(cap, "soviet", "B18.30") == 1,
		"02 §14.2a：Level 1 基地 C56.7 满 5 架激活飞机后拒绝第 6 架到达机（tfb:airbase-capacity），候选列表剔除满载基地，改落 B18.30 成功")

	# §3.3e：1944-03-01 前合法转入双进攻后，3 月 1 日苏方增援段须先转掉一面整编才能收口。
	var post_limit: Dictionary = state.duplicate(true)
	post_limit["kind"] = "playing"
	post_limit["date"] = "1944-02-15"
	post_limit["turn"] = 7
	post_limit["cursor"] = {"turn": 7, "phasing": "soviet", "phase": "reinforcement", "first": "soviet"}
	post_limit.units[baltic_id]["turnsInPosture"] = 9
	post_limit.units[belo1_id]["turnsInPosture"] = 9
	var sl_baltic: Dictionary = TfbMatch.apply(post_limit, "soviet",
		{"type": "front-posture", "unitId": baltic_id, "posture": "regrouping"}, game)
	var sl_belo1: Dictionary = TfbMatch.apply(post_limit, "soviet",
		{"type": "front-posture", "unitId": belo1_id, "posture": "regrouping"}, game)
	var sl_belo2: Dictionary = TfbMatch.apply(post_limit, "soviet",
		{"type": "front-posture", "unitId": belo2_id, "posture": "offensive"}, game)
	var sl_western: Dictionary = TfbMatch.apply(post_limit, "soviet",
		{"type": "front-posture", "unitId": western_id, "posture": "offensive"}, game)
	var sl_pre_ok: bool = sl_baltic.ok and sl_belo1.ok and sl_belo2.ok and sl_western.ok
	post_limit["date"] = "1944-03-01"
	post_limit["turn"] = 11
	post_limit["cursor"] = {"turn": 11, "phasing": "soviet", "phase": "reinforcement", "first": "soviet"}
	post_limit.units[belo2_id]["turnsInPosture"] = 4
	post_limit.units[western_id]["turnsInPosture"] = 4
	if not post_limit.get("arrivalsPlaced") is Array:
		post_limit["arrivalsPlaced"] = []
	for raw_pl: Variant in TfbMatch._pending_arrivals(post_limit, game, "soviet"):
		(post_limit["arrivalsPlaced"] as Array).append({"key": str((raw_pl as Dictionary).get("key", ""))})
	var sl_blocked: Dictionary = TfbMatch.apply(post_limit, "soviet", {"type": "complete-phase"}, game)
	expect.call(sl_pre_ok
		and str(post_limit.units[belo2_id].get("posture", "")) == "offensive"
		and str(post_limit.units[western_id].get("posture", "")) == "offensive"
		and not sl_blocked.ok and str(sl_blocked.get("errorCode", "")) == "tfb:front-posture-limit",
		"02 §3.3e：2 月 15 日合法转入双进攻后，1944-03-01 苏方增援段收口被拒（须先转掉一面）")
	var sl_off: Dictionary = TfbMatch.apply(post_limit, "soviet",
		{"type": "front-posture", "unitId": belo2_id, "posture": "regrouping"}, game)
	var sl_done: Dictionary = TfbMatch.apply(post_limit, "soviet", {"type": "complete-phase"}, game)
	expect.call(sl_off.ok and sl_done.ok and str(post_limit.cursor.get("phase", "")) == "movement",
		"02 §3.3e：1944-03-01 将 2nd Belo 转整编（仅 1 面进攻）后苏方增援段可收口进入移动阶段")
static func _tfb07_fighting_retreat(expect: Callable) -> void:
	## 07 退却：终局半档分段（四城 1/1/1/2 VP + 每个德军 HQ 0.5 VP）。
	var opened: Dictionary = TfbMatch.open("07-fighting-retreat", 7777)
	expect.call(opened.ok, "07 退却用例可构建状态（%s）" % str(opened.get("errorMessage", "")))
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	var objectives: Dictionary = game.data.objectives
	var band_cases := [
		[0.0, {}, 0, "axis", "victory"],
		[2.0, {"Mozyr": true}, 0, "axis", "victory"],
		[2.5, {"Mozyr": true}, 1, "draw", "draw"],
		[3.0, {"Mozyr": true, "Gomel": true}, 0, "draw", "draw"],
		[3.5, {"Mozyr": true, "Gomel": true}, 1, "soviet", "minor"],
		[4.0, {"Mozyr": true, "Gomel": true, "Rechitsa": true}, 0, "soviet", "major"],
	]
	var bands_ok := true
	for row: Array in band_cases:
		var cities := {"Gomel": {"held": false, "points": 1}, "Rechitsa": {"held": false, "points": 1},
			"Zlobhin": {"held": false, "points": 1}, "Mozyr": {"held": false, "points": 2}}
		for raw_name: Variant in (row[1] as Dictionary).keys():
			cities[str(raw_name)]["held"] = true
		var scored: Dictionary = Victory.fighting_retreat(objectives, {"cities": cities,
			"germanHqDestroyed": int(row[2])})
		if not scored.ok or not is_equal_approx(float(scored.value.vp), float(row[0])) \
				or str(scored.value.winner) != str(row[3]) or str(scored.value.level) != str(row[4]):
			bands_ok = false
	bands_ok = bands_ok and is_equal_approx(float(Victory.fighting_retreat(objectives, {
		"cities": {"Gomel": {"held": true, "points": 1}, "Rechitsa": {"held": true, "points": 1},
			"Zlobhin": {"held": true, "points": 1}, "Mozyr": {"held": true, "points": 2}},
		"germanHqDestroyed": 0}).value.vp), 5.0)
	expect.call(bands_ok, "07 退却终局：<=2 德军胜、2.5/3 平局、3.5 苏军小胜、>=4 苏军大胜（含四城 5 VP 上限）")

	expect.call(int(game.data.meta.turns) == 7 and str(state.get("date", "")) == "1943-11-08" \
		and str(state.get("weather", {}).get("ground", "")) == "dry" \
		and str(state.get("weather", {}).get("flight", "")) == "normal" \
		and state.get("weather", {}).get("ice", true) == false,
		"07 开局 1943-11-08 共 7 回合，初设天气 Dry / Normal Flight / River Normal")
	var units: Dictionary = state.units
	var side_counts := {"axis": 0, "soviet": 0}
	for raw_unit: Variant in units.values():
		var side := str((raw_unit as Dictionary).get("side", ""))
		side_counts[side] = int(side_counts.get(side, 0)) + 1
	expect.call(units.size() == 181 and int(side_counts.axis) == 78 and int(side_counts.soviet) == 103 \
		and (state.openingAlertDraws as Array).size() == 7 and (state.openingAlerts as Array).is_empty(),
		"07 初设 168 单位 + 6 枚游击队 + 7 枚初设随机 Alert 全部落盘（轴心 78 / 苏军 103）")
	var restricted_ids: Array = state.get("restrictedUnits", [])
	var restricted_hex_counts := {}
	var restricted_row_ok := true
	for raw_id: Variant in restricted_ids:
		var hex := str((units[str(raw_id)] as Dictionary).get("hex", ""))
		restricted_hex_counts[hex] = int(restricted_hex_counts.get(hex, 0)) + 1
		## 剧本原文为苏军设于 xx.18 行及以北（row >= 18）的单位受限；格号格式为「列.行」。
		if hex == "" or int(hex.get_slice(".", 1)) < 18:
			restricted_row_ok = false
	var expected_restricted := {"D20.19": 2, "D20.20": 2, "D18.20": 1, "D18.21": 1,
		"D18.22": 2, "D17.18": 3, "D17.20": 2, "D17.23": 2}
	expect.call(restricted_ids.size() == 15 and restricted_row_ok \
		and restricted_hex_counts == expected_restricted \
		and state.get("restrictedReleased", true) == false,
		"07 苏军 xx.18 行及以北（row >= 18）15 枚单位初设受限，同列 D18/D19 低行 11 枚不受限")
	var last: Dictionary = state.get("victoryLastOccupier", {})
	expect.call(str(last.get("D16.15", "")) == "axis" and str(last.get("D10.15", "")) == "axis" \
		and str(last.get("D8.23", "")) == "axis" and str(last.get("C60.12", "")) == "axis",
		"07 四城（戈梅尔/列奇察/日洛宾/莫济里）开局均由轴心初设占据")
	var anchors: Array = state.get("frontHqAnchors", [])
	var front_rows: Array = TfbMatch._front_hq_units(state, game)
	expect.call(anchors.size() == 1 and front_rows.size() == 1 \
		and str(front_rows[0].get("id", "")) == "front:Sov HQ 1st Belo Front" \
		and str(front_rows[0].get("hex", "")) == "D17.10" \
		and str(front_rows[0].get("posture", "")) == "offensive" \
		and int(front_rows[0].get("turnsInPosture", 0)) == 1,
		"07 方面军虚拟锚点 1st Belo Front 落 D17.10，进攻姿态第 1 回合")
	var per_hq: Array = TfbMatch._legal_soviet_per_hq(state, game)
	var hq_refs := {}
	for raw_hq: Variant in per_hq:
		hq_refs[str((raw_hq as Dictionary).get("ref", ""))] = true
	expect.call(per_hq.size() == 6 and hq_refs.has("Sov HQ 3rd Army") and hq_refs.has("Sov HQ 63rd Army") \
		and hq_refs.has("Sov HQ 11th Army") and hq_refs.has("Sov HQ 48th Army") \
		and hq_refs.has("Sov HQ 65th Army") and hq_refs.has("Sov HQ 61st Army"),
		"07 追补补给下 6 个苏军集团军 HQ 各可领 1 SP（3/11/48/61/63/65）")
	var pools: Dictionary = state.get("alertPools", {})
	var pool_sums := {"pg_ag": 0, "flak": 0, "infantry": 0}
	for raw_pool: Variant in pools.keys():
		for raw_count: Variant in (pools[raw_pool] as Dictionary).values():
			pool_sums[str(raw_pool)] = int(pool_sums.get(str(raw_pool), 0)) + int(raw_count)
	expect.call(int(pool_sums.pg_ag) == 12 and int(pool_sums.flak) == 6 and int(pool_sums.infantry) == 21,
		"07 初设随机 Alert 后池余量：AG/PG 12、Flak 6（4 枚固定落盘）、Infantry 21")
	var until_ok := true
	for raw_draw: Variant in state.openingAlertDraws:
		var draw: Dictionary = raw_draw
		var item := str(draw.get("item", ""))
		if str(draw.get("until", "")) == "AG" and not (" " + item + " ").contains(" AG Alert "):
			until_ok = false
		if str(draw.get("until", "")) == "PG" and not (" " + item + " ").contains(" PG Alert "):
			until_ok = false
	var fixed_flak := 0
	for raw_unit: Variant in units.values():
		if str((raw_unit as Dictionary).get("ref", "")) == "Ge Flak Alert Bn":
			fixed_flak += 1
	expect.call(until_ok and fixed_flak == 4,
		"07 AG/PG 定向 Alert 只抽对应类型（AG 抽 AG、PG 抽 PG），4 枚 Flak 固定初设")
	expect.call(str(TfbMatch._weather_preset(game, "1943-11-19").get("ground", "")) == "dry" \
		and str(TfbMatch._weather_preset(game, "1943-11-19").get("flight", "")) == "normal" \
		and str(TfbMatch._weather_preset(game, "1943-11-22").get("ground", "")) == "freeze" \
		and str(TfbMatch._weather_preset(game, "1943-11-22").get("flight", "")) == "limited",
		"07 预报：8–19 Nov Dry+Normal，22 Nov 起 Freeze+Limited")
	expect.call(TfbMatch._in_play(game, "C60.5") and TfbMatch._in_play(game, "C62.23") \
		and TfbMatch._in_play(game, "D22.23") and not TfbMatch._in_play(game, "C59.14") \
		and not TfbMatch._in_play(game, "D22.4") and not TfbMatch._in_play(game, "D23.5"),
		"07 可用范围仅 C 图 C60–C62 与 D 图 D1–D22 的 row5–23（边界格可玩）")
	expect.call(state.get("hedgehogs", {}).get("D15.15", {}).get("level", 0) == 2 \
		and state.get("hedgehogs", {}).get("D17.16", {}).get("level", 0) == 2 \
		and state.get("hedgehogs", {}).get("D11.13", {}).get("level", 0) == 1 \
		and state.get("hedgehogs", {}).get("D8.23", {}).get("level", 0) == 1 \
		and not state.get("hedgehogs", {}).has("S11.13"),
		"07 环形工事含印刷笔误修正 S11.13→D11.13 与 2 格 2 级工事 D15.15/D17.16")

	# 空军：any_airbase 待放 21 架、简易机场容量、图外双方各一盒及格距。
	var pending_air: Array = state.get("airPending", [])
	var reduced_counts := {}
	for raw_plane: Variant in pending_air:
		var plane: Dictionary = raw_plane
		if bool(plane.get("reduced", false)):
			reduced_counts[str(plane.get("ref", ""))] = int(reduced_counts.get(str(plane.get("ref", "")), 0)) + 1
	expect.call(pending_air.size() == 21 and int(reduced_counts.get("Sov IL.2 16th Air Army", 0)) == 1 \
		and int(reduced_counts.get("Sov Yak.9 16th Air Army", 0)) == 1 \
		and int(reduced_counts.get("Sov Yak.7b 16th Air Army", 0)) == 1,
		"07 初设 21 架 any_airbase 待放，IL.2/Yak.9/Yak.7b 各 1 架 reduced")
	expect.call(TfbMatch._friendly_airbase_hexes(game, "soviet") == ["D16.10", "D19.19", "D20.7"] \
		and TfbMatch._friendly_airbase_hexes(game, "axis") == ["D10.14", "D11.14", "D11.18"],
		"07 本方地图基地：苏军 1x3 级 D20.7 + 2 简易机场 D16.10/D19.19；轴心 3x1 级基地")
	expect.call(TfbMatch._airbase_capacity_ok(state, game, "soviet", "D16.10", 4) \
		and not TfbMatch._airbase_capacity_ok(state, game, "soviet", "D16.10", 5) \
		and TfbMatch._airbase_capacity_ok(state, game, "soviet", "D20.7", 7) \
		and not TfbMatch._airbase_capacity_ok(state, game, "soviet", "D20.7", 8),
		"07 空军基地活跃上限：简易机场 4、3 级基地 7（4+等级）")
	var strip_ctx: Dictionary = TfbMatch._standard_context(state, "soviet", game)
	var strip_entry := {}
	for raw_base: Variant in strip_ctx.state.get("airBases", []):
		if raw_base is Dictionary and str((raw_base as Dictionary).get("hex", "")) == "D19.19":
			strip_entry = raw_base
	expect.call(bool(strip_entry.get("airstrip", false)) and AirRefitActions.capacity(strip_ctx, "D19.19") == 1,
		"07 通规上下文保留简易机场标记：D19.19 整备容量为 1 架（§15.2B）")
	expect.call(str(TfbMatch._offmap_air_config(game, "soviet").get("box", "")) == "soviet-offmap-air" \
		and str(TfbMatch._offmap_air_config(game, "axis").get("box", "")) == "axis-offmap-air" \
		and TfbMatch._offmap_air_distance(game, "D17.10", "soviet") == 15 \
		and TfbMatch._offmap_air_distance(game, "D17.10", "axis") == 29,
		"07 图外空军：苏军距东界 10 格（D17.10=15）、轴心距西界 10 格（D17.10=29）")
	var setup_place: Dictionary = state.duplicate(true)
	setup_place["setupSide"] = "soviet"
	var sov_plane_id := ""
	for raw_plane: Variant in setup_place.airPending:
		if str((raw_plane as Dictionary).get("side", "")) == "soviet":
			sov_plane_id = str((raw_plane as Dictionary).get("id", ""))
			break
	var wrong_base: Dictionary = TfbMatch.apply(setup_place, "soviet",
		{"type": "place-aircraft", "aircraftId": sov_plane_id, "hex": "D10.14"}, game)
	var strip_base: Dictionary = TfbMatch.apply(setup_place, "soviet",
		{"type": "place-aircraft", "aircraftId": sov_plane_id, "hex": "D19.19"}, game)
	expect.call(not wrong_base.ok and strip_base.ok and (setup_place.airPending as Array).size() == 20 \
		and str(setup_place.aircraft[sov_plane_id].get("hex", "")) == "D19.19" \
		and bool(setup_place.aircraft[sov_plane_id].get("active", false)),
		"07 任意基地飞机可放本方简易机场 D19.19 且落盘即激活，不得放对方基地 D10.14")
	var off_place: Dictionary = state.duplicate(true)
	off_place["setupSide"] = "soviet"
	var off_plane_id := ""
	for raw_plane: Variant in off_place.airPending:
		if str((raw_plane as Dictionary).get("side", "")) == "soviet":
			off_plane_id = str((raw_plane as Dictionary).get("id", ""))
			break
	var off_placed: Dictionary = TfbMatch.apply(off_place, "soviet",
		{"type": "place-aircraft", "aircraftId": off_plane_id, "hex": "@offmap"}, game)
	var off_rows: Array = off_place.get("airOffMap", [])
	expect.call(off_placed.ok and off_rows.size() == 1 and bool(off_rows[0].get("active", false)) \
		and str(off_rows[0].get("box", "")) == "soviet-offmap-air",
		"07 初设图外盒落盘飞机即激活（soviet-offmap-air）")
	var strip_full: Dictionary = strip_base.value if strip_base.value is Dictionary else setup_place
	var strip_count := 1
	var strip_over_id := ""
	for raw_plane: Variant in (strip_full.airPending as Array).duplicate():
		var plane_id := str((raw_plane as Dictionary).get("id", ""))
		if str((raw_plane as Dictionary).get("side", "")) != "soviet":
			continue
		if strip_count < 4:
			var more: Dictionary = TfbMatch.apply(strip_full, "soviet",
				{"type": "place-aircraft", "aircraftId": plane_id, "hex": "D19.19"}, game)
			if more.ok:
				strip_full = more.value
				strip_count += 1
		else:
			strip_over_id = plane_id
			break
	var strip_over: Dictionary = TfbMatch.apply(strip_full, "soviet",
		{"type": "place-aircraft", "aircraftId": strip_over_id, "hex": "D19.19"}, game)
	expect.call(strip_count == 4 and strip_over_id != "" and not strip_over.ok \
		and str(strip_over.get("errorCode", "")) == "tfb:airbase-capacity",
		"07 简易机场 D19.19 活跃飞机上限 4（§14.2a）：第 5 架初设落盘被拒")

	# 受限单位：移动/攻击被拒；轴心攻击目标判定；日期到期与轴心攻击解除。
	var live: Dictionary = state.duplicate(true)
	live["kind"] = "playing"
	live["cursor"] = {"turn": 2, "phasing": "soviet", "phase": "movement", "first": "soviet"}
	var restricted_id := str(restricted_ids[0])
	var restricted_hex := str(units[restricted_id].get("hex", ""))
	var moved: Dictionary = TfbMatch.apply(live, "soviet",
		{"type": "move-ground", "unitId": restricted_id, "hex": "D16.10"}, game)
	var attacked: Dictionary = TfbMatch.apply(live, "soviet",
		{"type": "combat-roll", "ids": [restricted_id], "hex": "D16.15"}, game)
	expect.call(not moved.ok and str(moved.get("errorCode", "")) == "tfb:restricted-move" \
		and not attacked.ok and str(attacked.get("errorCode", "")) == "tfb:restricted-attack",
		"07 受限苏军单位 19 Nov 前不得移动、攻击或炮击（tfb:restricted-move / tfb:restricted-attack）")
	expect.call(TfbMatch._axis_action_hits_restricted(live, "axis",
			{"type": "combat-roll", "hex": restricted_hex}, game) \
		and TfbMatch._axis_action_hits_restricted(live, "axis",
			{"type": "declare-artillery-barrage", "target": restricted_hex}, game) \
		and not TfbMatch._axis_action_hits_restricted(live, "axis",
			{"type": "combat-roll", "hex": "D16.10"}, game) \
		and not TfbMatch._axis_action_hits_restricted(live, "soviet",
			{"type": "combat-roll", "hex": restricted_hex}, game),
		"07 轴心对含受限单位格的地面战斗/炮击即触发全体解除，打空格或其他行动不触发")
	var released: Dictionary = state.duplicate(true)
	TfbMatch._release_restricted(released, "axis-attack")
	var any_restricted := false
	for raw_id: Variant in (released.restrictedUnits as Array):
		if bool(released.units[str(raw_id)].get("restricted", false)) \
				or TfbMatch._unit_restricted(released, str(raw_id)):
			any_restricted = true
	expect.call(released.restrictedReleased == true and str(released.restrictedRelease) == "axis-attack" \
		and not any_restricted,
		"07 轴心攻击触发解除后 15 枚受限单位全部恢复自由")

	# 天气/撤编/受限日期自动推进：第 3 回合 15 Nov 撤 11th Army HQ，第 4 回合 19 Nov 解除受限，第 5 回合 22 Nov 转冻。
	var timeline: Dictionary = state.duplicate(true)
	timeline["kind"] = "playing"
	timeline["turn"] = 3
	timeline["cursor"] = {"turn": 3, "phasing": "soviet", "phase": "cleanup", "first": "soviet"}
	var end3: Dictionary = TfbMatch._on_turn_end(timeline, game)
	var wd_refs: Array = []
	for raw_wd: Variant in timeline.get("withdrawals", []):
		wd_refs.append(str((raw_wd as Dictionary).get("ref", "")))
	var hq_after_wd: Array = TfbMatch._legal_soviet_per_hq(timeline, game)
	expect.call(end3.ok and str(timeline.date) == "1943-11-15" and wd_refs.has("Sov HQ 11th Army") \
		and not (timeline.units as Dictionary).values().any(
			func(raw: Variant) -> bool: return raw is Dictionary and str((raw as Dictionary).get("ref", "")) == "Sov HQ 11th Army") \
		and timeline.get("restrictedReleased", true) == false and hq_after_wd.size() == 5,
		"07 15 Nov 43 撤编移除 11th Army HQ（追补合法 HQ 6→5），受限尚未到期")
	var anchors3: Array = timeline.get("frontHqAnchors", [])
	expect.call(anchors3.size() == 1 and int((anchors3[0] as Dictionary).get("turnsInPosture", 0)) == 2,
		"07 方面军姿态回合随回合末推进（推进到 15 Nov 回合后进攻第 2 回合）")
	timeline["turn"] = 4
	var turn4_end: Dictionary = TfbMatch._on_turn_end(timeline, game)
	expect.call(turn4_end.ok and str(timeline.date) == "1943-11-19" and timeline.restrictedReleased == true \
		and str(timeline.get("restrictedRelease", "")) == "date" \
		and str(timeline.get("weather", {}).get("ground", "")) == "dry",
		"07 19 Nov 43 到期自动解除全部受限单位（restrictedRelease=date）")
	var turn5: Dictionary = state.duplicate(true)
	turn5["kind"] = "playing"
	turn5["turn"] = 5
	turn5["cursor"] = {"turn": 5, "phasing": "soviet", "phase": "cleanup", "first": "soviet"}
	var end5: Dictionary = TfbMatch._on_turn_end(turn5, game)
	expect.call(end5.ok and str(turn5.date) == "1943-11-22" \
		and str(turn5.get("weather", {}).get("ground", "")) == "freeze" \
		and str(turn5.get("weather", {}).get("flight", "")) == "limited",
		"07 22 Nov 43 转入 Freeze / Limited Flight")

	# 轴心增援：固定落点 C60.12/C61.14、5 SP + 1 Pax + 1 个固定 Infantry Alert 池。
	var axis_live: Dictionary = state.duplicate(true)
	axis_live["kind"] = "playing"
	axis_live["cursor"] = {"turn": 1, "phasing": "axis", "phase": "reinforcement", "first": "soviet"}
	expect.call(TfbMatch._legal_reinforcement_hqs(axis_live, "axis", game) == ["C60.12", "C61.14"],
		"07 轴心增援合法落点固定为 C60.12 / C61.14")
	var blocked_hexes: Dictionary = state.duplicate(true)
	var blocking_unit := ""
	for raw_id: Variant in (blocked_hexes.units as Dictionary).keys():
		var blocking_row: Dictionary = blocked_hexes.units[str(raw_id)]
		if str(blocking_row.get("side", "")) == "soviet" and bool(blocking_row.get("combat", false)):
			blocking_unit = str(raw_id)
			break
	blocked_hexes.units[blocking_unit]["hex"] = "C60.12"
	expect.call(blocking_unit != "" \
		and TfbMatch._legal_reinforcement_hqs(blocked_hexes, "axis", game) == ["C61.14"],
		"07 轴心增援遵守 OCS 13.6b：C60.12 有苏军战斗单位时只剩 C61.14")
	var bad_hex_sp: Dictionary = TfbMatch.apply(axis_live, "axis",
		{"type": "tfb-reinforce-sp", "hex": "D16.15", "sp": 5}, game)
	var axis_sp: Dictionary = TfbMatch.apply(axis_live, "axis",
		{"type": "tfb-reinforce-sp", "hex": "C60.12", "sp": 5}, game)
	var axis_sp_over: Dictionary = TfbMatch.apply(axis_live, "axis",
		{"type": "tfb-reinforce-sp", "hex": "C60.12", "sp": 1}, game)
	var axis_pax: Dictionary = TfbMatch.apply(axis_live, "axis",
		{"type": "tfb-reinforce-pax", "hex": "C61.14"}, game)
	var axis_pax_over: Dictionary = TfbMatch.apply(axis_live, "axis",
		{"type": "tfb-reinforce-pax", "hex": "C61.14"}, game)
	var before_inf := 0
	for raw_count: Variant in (axis_live.alertPools.infantry as Dictionary).values():
		before_inf += int(raw_count)
	var axis_alert: Dictionary = TfbMatch.apply(axis_live, "axis",
		{"type": "tfb-reinforce-alert", "hex": "C60.12"}, game)
	var axis_alert_over: Dictionary = TfbMatch.apply(axis_live, "axis",
		{"type": "tfb-reinforce-alert", "hex": "C60.12"}, game)
	var after_inf := 0
	for raw_count: Variant in (axis_live.alertPools.infantry as Dictionary).values():
		after_inf += int(raw_count)
	var alert_record: Dictionary = axis_live.alertDraws[0] if not (axis_live.alertDraws as Array).is_empty() else {}
	expect.call(not bad_hex_sp.ok and str(bad_hex_sp.get("errorCode", "")) == "tfb:reinforcement-hq" \
		and axis_sp.ok and not axis_sp_over.ok and axis_pax.ok and not axis_pax_over.ok \
		and axis_alert.ok and not axis_alert_over.ok and before_inf - after_inf == 1 \
		and bool(alert_record.get("fixedPool", false)) and str(alert_record.get("pool", "")) == "infantry" \
		and int(axis_live.axisReinforcement.sp) == 5 and int(axis_live.axisReinforcement.pax) == 1,
		"07 轴心每回合增援：5 SP（固定 C60.12/C61.14）、1 Pax、1 个固定 Infantry Alert 池抽取，超领被拒")
	expect.call(str(axis_live.units[str(alert_record.get("unitId", ""))].get("hex", "")) == "C60.12",
		"07 轴心随机 Alert 单位落在所选增援格 C60.12")
	var axis_done: Dictionary = TfbMatch._complete_phase(axis_live, "axis", game)
	expect.call(axis_done.ok, "07 轴心增援配额领完（5 SP/1 Pax/1 Alert）后增援段可收口")

	# 苏军增援：每回合每合法集团军 HQ 各 1 SP + 1 Pax；未领完不得收口。
	var sov_live: Dictionary = state.duplicate(true)
	sov_live["kind"] = "playing"
	sov_live["cursor"] = {"turn": 1, "phasing": "soviet", "phase": "reinforcement", "first": "soviet"}
	var sov_opts: Dictionary = TfbMatch._soviet_reinforcement_options(sov_live, "soviet", game)
	var blocked_before: Dictionary = TfbMatch._complete_phase(sov_live, "soviet", game)
	var sov_pax: Dictionary = TfbMatch.apply(sov_live, "soviet", {"type": "tfb-reinforce-soviet-pax"}, game)
	var sov_pax_over: Dictionary = TfbMatch.apply(sov_live, "soviet", {"type": "tfb-reinforce-soviet-pax"}, game)
	var all_hq_ok := true
	for raw_row: Variant in (sov_opts.get("hqs", []) as Array):
		var hq_id := str((raw_row as Dictionary).get("unitId", ""))
		var gave: Dictionary = TfbMatch.apply(sov_live, "soviet",
			{"type": "tfb-reinforce-soviet-sp", "unitId": hq_id, "sp": 1}, game)
		if gave.ok:
			var again: Dictionary = TfbMatch.apply(sov_live, "soviet",
				{"type": "tfb-reinforce-soviet-sp", "unitId": hq_id, "sp": 1}, game)
			if again.ok:
				all_hq_ok = false
		else:
			all_hq_ok = false
	var sov_done: Dictionary = TfbMatch._complete_phase(sov_live, "soviet", game)
	expect.call(str(sov_opts.get("at", "")) == "perHq" and int(sov_opts.get("sp", 0)) == 1 \
		and int(sov_opts.get("pax", 0)) == 1 and (sov_opts.get("hqs", []) as Array).size() == 6 \
		and not blocked_before.ok and str(blocked_before.get("errorCode", "")) == "tfb:soviet-reinforcements-open" \
		and sov_pax.ok and not sov_pax_over.ok and all_hq_ok \
		and int(sov_live.sovietReinforcement.sp) == 6 and int(sov_live.sovietReinforcement.pax) == 1 \
		and sov_done.ok,
		"07 苏军每回合 6 个追补集团军 HQ 各领 1 SP 且领 1 Pax；未领完收口被拒、领完通过")

	# 到达表：12 Nov 2x 随机 Infantry Alert；19 Nov 3 枚固定单位 + 1 个随机 PG/AG Alert（整池随机）。
	var arr2: Dictionary = state.duplicate(true)
	arr2["kind"] = "playing"
	arr2["turn"] = 2
	arr2["date"] = "1943-11-12"
	arr2["cursor"] = {"turn": 2, "phasing": "axis", "phase": "reinforcement", "first": "soviet"}
	var pending2: Array = TfbMatch._pending_arrivals(arr2, game, "axis")
	var entry2: Dictionary = pending2[0] if not pending2.is_empty() else {}
	var hexes2: Array = TfbMatch._arrival_hexes(arr2, game, "axis", str(entry2.get("channel", "")),
		str(entry2.get("ref", "")), int(entry2.get("count", 1)))
	var units_before2: int = (arr2.units as Dictionary).size()
	var placed2: Dictionary = TfbMatch.apply(arr2, "axis",
		{"type": "tfb-arrival-place", "ref": str(entry2.get("ref", "")), "hex": "C60.12"}, game)
	var placed2_again: Dictionary = TfbMatch.apply(arr2, "axis",
		{"type": "tfb-arrival-place", "ref": str(entry2.get("ref", "")), "hex": "C60.12"}, game)
	var drawn_refs2: Array = []
	for raw_row: Variant in arr2.get("arrivalsPlaced", []):
		drawn_refs2.append(str((raw_row as Dictionary).get("ref", "")))
	expect.call(pending2.size() == 1 and str(entry2.get("reward", "")) == "alert" \
		and str(entry2.get("pool", "")) == "infantry" and int(entry2.get("count", 0)) == 2 \
		and hexes2 == ["C60.12", "C61.14"] \
		and placed2.ok and not placed2_again.ok and (arr2.units as Dictionary).size() == units_before2 + 2 \
		and drawn_refs2.size() == 2 and (arr2.alertDraws as Array).size() == 2,
		"07 12 Nov 43 到达表 2x 随机 Infantry Alert：C60.12/C61.14 选一格落 2 枚并消耗池，重复放置被拒")
	var arr4: Dictionary = state.duplicate(true)
	arr4["kind"] = "playing"
	arr4["turn"] = 4
	arr4["date"] = "1943-11-19"
	arr4["cursor"] = {"turn": 4, "phasing": "axis", "phase": "reinforcement", "first": "soviet"}
	var pending4: Array = TfbMatch._pending_arrivals(arr4, game, "axis")
	var alert_entry4: Dictionary = {}
	for raw_row: Variant in pending4:
		if str((raw_row as Dictionary).get("reward", "")) == "alert":
			alert_entry4 = raw_row
	var pg_pool_keys: Array = (arr4.alertPools.pg_ag as Dictionary).keys()
	var pg_candidates: Array = TfbMatch._alert_candidates_until(arr4.alertPools.pg_ag,
		str(alert_entry4.get("until", "")))
	var pg_before := 0
	for raw_count: Variant in (arr4.alertPools.pg_ag as Dictionary).values():
		pg_before += int(raw_count)
	var pg_draw: Dictionary = TfbMatch.apply(arr4, "axis",
		{"type": "tfb-arrival-place", "ref": str(alert_entry4.get("ref", "")), "hex": "C61.14"}, game)
	var pg_after := 0
	for raw_count: Variant in (arr4.alertPools.pg_ag as Dictionary).values():
		pg_after += int(raw_count)
	var pg_item := ""
	var last_draw: Dictionary = (arr4.alertDraws as Array)[-1] if not (arr4.alertDraws as Array).is_empty() else {}
	pg_item = str(last_draw.get("item", ""))
	expect.call(pending4.size() == 4 and not alert_entry4.has("until") \
		and str(alert_entry4.get("pool", "")) == "pg_ag" \
		and pg_candidates.size() == pg_before and pg_before == 12 \
		and pg_draw.ok and pg_before - pg_after == 1 and bool(last_draw.get("arrival", false)) \
		and pg_pool_keys.has(pg_item) \
		and str(arr4.units[str(last_draw.get("unitId", ""))].get("hex", "")) == "C61.14",
		"07 19 Nov 43 到达表固定 3 单位 + 1 个随机 PG/AG Alert（整池 12 候选无 until 过滤，立即落 C61.14）")

	# 最后占领与终局计分接线。
	var occ: Dictionary = state.duplicate(true)
	var moved_unit := ""
	for raw_id: Variant in (occ.units as Dictionary).keys():
		var row: Dictionary = occ.units[raw_id]
		if str(row.get("side", "")) == "soviet" and str(row.get("hex", "")) != "":
			moved_unit = str(raw_id)
			break
	for raw_id: Variant in (occ.units as Dictionary).keys():
		var row: Dictionary = occ.units[raw_id]
		if str(row.get("hex", "")) == "D10.15":
			row["hex"] = "D16.10"
	occ.units[moved_unit]["hex"] = "D10.15"
	TfbMatch._update_victory_occupiers(occ, game)
	var occ_last: Dictionary = occ.get("victoryLastOccupier", {})
	expect.call(str(occ_last.get("D10.15", "")) == "soviet" and str(occ_last.get("D16.15", "")) == "axis" \
		and str(occ_last.get("C60.12", "")) == "axis",
		"07 最后占领方：苏军进入列奇察后 D10.15 归苏军，其余未易手城保持轴心")
	var term: Dictionary = state.duplicate(true)
	term["victoryLastOccupier"] = {"D16.15": "soviet", "D10.15": "soviet", "D8.23": "soviet",
		"C60.12": "soviet"}
	term["deadPile"] = [{"id": "d1", "ref": "Ge HQ 2 Army", "side": "axis"},
		{"id": "d2", "ref": "Ge HQ 23 Corps", "side": "axis"},
		{"id": "d3", "ref": "Ge 12 Inf Div", "side": "axis"},
		{"id": "d4", "ref": "Sov HQ 3rd Army", "side": "soviet"}]
	var term_result: Dictionary = TfbMatch._settle_terminal(term, game)
	var term_victory: Dictionary = term.get("victory", {})
	expect.call(term_result.ok and is_equal_approx(float(term_victory.get("vp", -1)), 6.0) \
		and str(term_victory.get("winner", "")) == "soviet" and str(term_victory.get("level", "")) == "major" \
		and int(term_victory.get("facts", {}).get("cityVP", -1)) == 5 \
		and int(term_victory.get("facts", {}).get("germanHqDestroyed", -1)) == 2 \
		and str(term.get("outcome", "")) == "soviet",
		"07 终局接线：四城全归苏军 5 VP + 消灭 2 个德军 HQ +1 VP = 6 VP（苏军大胜）")

	# 投影：方面军虚拟卡、受限与追补行、终局得分行。
	var Proj: Script = load("res://works/tfb/view/series_projection.gd")
	var view := {"scenarioId": "07-fighting-retreat", "phase": "setup", "actor": "axis",
		"date": "1943-11-08", "turn": 1, "state": state}
	var model: Dictionary = Proj.project(view, state, game)
	var fronts: Array = model.modules.front_posture.get("fronts", [])
	var repl_rows: Array = model.modules.replacement.get("window", {}).get("rows", [])
	var weather_rows: Array = model.modules.weather_victory.get("weather", {}).get("rows", [])
	var repl_text := ""
	for raw_row: Variant in repl_rows:
		repl_text += "%s=%s|" % [str((raw_row as Dictionary).get("label", "")), str((raw_row as Dictionary).get("value", ""))]
	var restricted_text := ""
	for raw_row: Variant in weather_rows:
		if str((raw_row as Dictionary).get("label", "")) == "受限单位":
			restricted_text = str((raw_row as Dictionary).get("value", ""))
	expect.call(fronts.size() == 1 and str(fronts[0].get("id", "")) == "front:Sov HQ 1st Belo Front" \
		and str(fronts[0].get("posture", "")) == "offensive" and int(fronts[0].get("turnsInPosture", 0)) == 1 \
		and repl_text.contains("每个追补集团军 HQ 各 1 SP（已发 0/6）") \
		and restricted_text.contains("15 枚未解除"),
		"07 投影：方面军虚拟卡、追补每 HQ 各 1 SP（0/6）与 15 枚受限状态行")
	var term_view := {"scenarioId": "07-fighting-retreat", "phase": "cleanup", "actor": "axis",
		"date": "1943-11-29", "turn": 7, "state": term}
	var term_model: Dictionary = Proj.project(term_view, term, game)
	var score_rows: Array = term_model.modules.weather_victory.get("victory", {}).get("rows", [])
	expect.call(score_rows.size() == 6 \
		and str(score_rows[0].get("label", "")).contains("戈梅尔") \
		and str(score_rows[0].get("value", "")).contains("苏军最后占领 / 1 VP") \
		and str(score_rows[3].get("label", "")).contains("莫济里") \
		and str(score_rows[3].get("value", "")).contains("苏军最后占领 / 2 VP") \
		and str(score_rows[4].get("value", "")).contains("2 个 / 1 VP"),
		"07 终局投影：四城最后占领行、消灭德军 HQ 2 个/1 VP 与四城得分 5 VP")


static func _tfb01_red_army(expect: Callable) -> void:
	var opened: Dictionary = TfbMatch.open("01-red-army-resurgent", 5150)
	expect.call(opened.ok, "01 红军再起用例可构建状态（%s）" % str(opened.get("errorMessage", "")))
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	var dates: Array = game.runtime.get("turnDates", []) if game.runtime.get("turnDates") is Array else []
	expect.call(int(game.data.meta.get("turns", 0)) == 63 and dates.size() == 63 \
		and str(dates[0]) == "1943-09-26" and str(dates[-1]) == "1944-04-26" \
		and str(state.get("date", "")) == "1943-09-26" and int(state.get("turn", 0)) == 1,
		"01 剧本 1943-09-26 至 1944-04-26 共 63 回合，runtime 日期表同长且首尾一致")
	var weather0: Dictionary = state.get("weather", {})
	expect.call(str(weather0.get("ground", "")) == "dry" and str(weather0.get("flight", "")) == "normal" \
		and weather0.get("ice", false) == false \
		and str(TfbMatch._weather_preset(game, "1943-09-26").get("ground", "")) == "dry" \
		and TfbMatch._weather_preset(game, "1943-09-29").is_empty(),
		"01 首回合 1.8a 预定天气：Dry / Normal / 无河冰，其后按天气表掷骰")
	expect.call((state.get("units", {}) as Dictionary).size() == 726 \
		and (state.get("openingAlertDraws", []) as Array).size() == 18 \
		and (state.get("openingAlerts", []) as Array).is_empty() \
		and (state.get("deadPile", []) as Array).size() == 9,
		"01 开局 708 初设 + 18 预置警报落盘（共 726）；初设死堆 9 枚")
	var dead_refs: Array = (state.get("deadPile", []) as Array).map(
		func(row: Dictionary) -> String: return str(row.get("ref", "")))
	expect.call(dead_refs.has("Ge 4.Pz II-35 Pz Bn") and dead_refs.has("Ge 5.Pz I-31 Pz Bn") \
		and dead_refs.has("Ge 12.Pz I-29 Pz Bn") and dead_refs.has("Ge 20.Pz I-21 Pz Bn") \
		and dead_refs.has("Ge 20.Pz 112 Mot Inf Rgt") and dead_refs.has("Sov 1.Gd Tk 15 Gd Tk Bde") \
		and not dead_refs.has("Sov 3.Gd Cav 5 Gd Cav Div"),
		"01 初设死堆 4 苏军 + 5 轴心；11 月增援才进死堆的 3.Gd Cav 5 Gd Cav Div 不在开局死堆")
	expect.call((state.get("partisanDraws", []) as Array).size() == 6 \
		and (state.get("partisanPool", []) as Array).size() == 2 \
		and state.partisanDraws.all(func(draw: Dictionary) -> bool:
			return not draw.has("activationDie") and draw.get("active", true) == false),
		"01 六枚游击队面朝下开局且不掷激活骰（activate_on 为空），两枚留池")
	var initial_markers: Dictionary = state.get("markerPositions", {})
	expect.call(str(initial_markers.get("agn", "")) == TfbMatch._hex(game, "B25.35") \
		and str(initial_markers.get("ags", "")) == TfbMatch._hex(game, "D8.01"),
		"01 初设 AGN=B25.35、AGS=D8.01 标记位置入状态")
	var supply: Dictionary = game.data.setup.get("supply", {})
	expect.call((supply.get("axis_supply_sources", []) as Array).size() == 33 \
		and (supply.get("soviet_supply_sources", []) as Array).size() == 21,
		"01 补给源：轴心 33 格（AGN B25.35 物理线）、苏军 21 格（AGS D8.01 物理线）")
	var fronts := {}
	for raw_front: Variant in TfbMatch._front_hq_units(state, game):
		var row: Dictionary = raw_front
		fronts[str(row.get("ref", ""))] = row
	var f_baltic: Dictionary = fronts.get("Sov HQ 1st Baltic Front", {})
	var f_western: Dictionary = fronts.get("Sov HQ Western Front", {})
	var f_belo2: Dictionary = fronts.get("Sov HQ 2nd Belo Front", {})
	var f_belo1: Dictionary = fronts.get("Sov HQ 1st Belo Front", {})
	expect.call(fronts.size() == 4 \
		and str(f_baltic.get("posture", "")) == "regrouping" and int(f_baltic.get("turnsInPosture", -1)) == 3 \
		and str(f_western.get("posture", "")) == "regrouping" and int(f_western.get("turnsInPosture", -1)) == 3 \
		and str(f_belo2.get("posture", "")) == "offensive" and int(f_belo2.get("turnsInPosture", -1)) == 5 \
		and str(f_belo1.get("posture", "")) == "offensive" and int(f_belo1.get("turnsInPosture", -1)) == 6,
		"01 四面方面军初设姿态：1st Belo 进攻第 6 回合、2nd Belo 进攻第 5 回合、Western/1st Baltic 整编第 3 回合")
	var moves: Dictionary = state.duplicate(true)
	TfbMatch._apply_marker_moves(moves, game, "1943-10-01")
	var ags_oct := str((moves.get("markerPositions", {}) as Dictionary).get("ags", ""))
	TfbMatch._apply_marker_moves(moves, game, "1943-11-08")
	var agn_nov := str((moves.get("markerPositions", {}) as Dictionary).get("agn", ""))
	TfbMatch._apply_marker_moves(moves, game, "1943-12-01")
	var ags_dec := str((moves.get("markerPositions", {}) as Dictionary).get("ags", ""))
	TfbMatch._apply_marker_moves(moves, game, "1944-02-01")
	var ags_feb := str((moves.get("markerPositions", {}) as Dictionary).get("ags", ""))
	expect.call(ags_oct == TfbMatch._hex(game, "D4.01") and agn_nov == TfbMatch._hex(game, "B23.35") \
		and ags_dec == TfbMatch._hex(game, "C54.01") and ags_feb == TfbMatch._hex(game, "C49.01"),
		"01 轴心标记按日期移动：1 Oct AGS→D4.01、8 Nov AGN→B23.35、1 Dec AGS→C54.01、1 Feb AGS→C49.01")
	var nov_sources: Dictionary = state.duplicate(true)
	TfbMatch._apply_marker_moves(nov_sources, game, "1943-11-08")
	var nov_sov_list: Array = TfbMatch._source_hexes(game, "soviet", nov_sources)
	var nov_axis_list: Array = TfbMatch._source_hexes(game, "axis", nov_sources)
	var nov_sov_net: RefCounted = TfbMatch._supply_network(nov_sources, "soviet", game)
	nov_sov_net.connect_sources()
	var nov_axis_net: RefCounted = TfbMatch._supply_network(nov_sources, "axis", game)
	nov_axis_net.connect_sources()
	expect.call(nov_sov_list.size() == 22 and nov_axis_list.size() == 32 \
		and nov_sov_list.has("B23.35") and not nov_axis_list.has("B23.35") \
		and (nov_sov_net._state["sources"] as Array).has("B23.35") \
		and not (nov_axis_net._state["sources"] as Array).has("B23.35"),
		"01 1943-11-08 AGN→B23.35 后该铁路格转为苏军补给源（苏 22 / 轴 32），双方补给网络输入同步")
	var feb_sov_list: Array = TfbMatch._source_hexes(game, "soviet", moves)
	var feb_axis_list: Array = TfbMatch._source_hexes(game, "axis", moves)
	var feb_sov_net: RefCounted = TfbMatch._supply_network(moves, "soviet", game)
	feb_sov_net.connect_sources()
	var feb_axis_net: RefCounted = TfbMatch._supply_network(moves, "axis", game)
	feb_axis_net.connect_sources()
	expect.call(feb_sov_list.size() == 23 and feb_axis_list.size() == 31 \
		and feb_sov_list.has("C50.0") and not feb_axis_list.has("C50.0") \
		and (feb_sov_net._state["sources"] as Array).has("C50.0") \
		and not (feb_axis_net._state["sources"] as Array).has("C50.0") \
		and TfbMatch._front_rail_sources(game, moves).has("C50.0"),
		"01 1944-02-01 AGS→C49.01 后 C50.0 转为苏军补给源（苏 23 / 轴 31），补给网络与方面军铁路源同步")
	var wd: Dictionary = state.duplicate(true)
	TfbMatch._apply_scheduled_withdrawals(wd, game, "1943-10-08")
	var kg_left := 0
	for raw_unit: Variant in (wd.units as Dictionary).values():
		if raw_unit is Dictionary and str((raw_unit as Dictionary).get("ref", "")).begins_with("Ge 2.Pz KG"):
			kg_left += 1
	var wd_refs: Array = (wd.get("withdrawals", []) as Array).map(
		func(row: Dictionary) -> String: return str(row.get("ref", "")))
	expect.call(kg_left == 0 and wd_refs.has("Ge 2.Pz KG Buck") and wd_refs.has("Ge 2.Pz KG Schmidthuber") \
		and (wd.get("withdrawals", []) as Array).size() == 2,
		"01 1943-10-08 撤编：2.Pz 的 Buck / Schmidthuber 两个战斗群移出盘面")
	var jan: Dictionary = state.duplicate(true)
	TfbMatch._apply_scheduled_withdrawals(jan, game, "1944-01-19")
	var pz12_left := 0
	for raw_unit2: Variant in (jan.units as Dictionary).values():
		if raw_unit2 is Dictionary \
				and TfbMatch._ref_formation(game, str((raw_unit2 as Dictionary).get("ref", ""))) == "12.Pz":
			pz12_left += 1
	var pz12_dead_left := false
	for raw_dead: Variant in (jan.get("deadPile", []) as Array):
		if raw_dead is Dictionary and str((raw_dead as Dictionary).get("ref", "")) == "Ge 12.Pz I-29 Pz Bn":
			pz12_dead_left = true
	var pz12_row: Dictionary = {}
	for raw_w: Variant in (jan.get("withdrawals", []) as Array):
		if raw_w is Dictionary and str((raw_w as Dictionary).get("ref", "")) == "Ge 12.Pz Div":
			pz12_row = raw_w
	expect.call(pz12_left == 0 and not pz12_dead_left and (pz12_row.get("unitIds", []) as Array).size() == 7 \
		and int(pz12_row.get("deadPileRemoved", 0)) == 1,
		"01 1944-01-19 撤编按编制展开：12.Pz 全师 7 枚在盘算子与死堆内 I-29 Pz Bn 一并移出")
	var nov_index := dates.find("1943-11-19")
	var nov: Dictionary = state.duplicate(true)
	nov["turn"] = nov_index + 1
	var nov_end: Dictionary = TfbMatch._on_turn_end(nov, game)
	var nov_added := false
	for raw_d: Variant in (nov.get("deadPile", []) as Array):
		if raw_d is Dictionary and str((raw_d as Dictionary).get("ref", "")) == "Sov 3.Gd Cav 5 Gd Cav Div":
			nov_added = true
	var nov_grant := false
	for raw_g: Variant in (nov.get("arrivalGrants", []) as Array):
		if raw_g is Dictionary and str((raw_g as Dictionary).get("kind", "")) == "dead-pile" \
				and str((raw_g as Dictionary).get("note", "")).contains("3 Gd Cav Corps"):
			nov_grant = true
	expect.call(nov_index >= 0 and nov_end.ok and str(nov.get("date", "")) == "1943-11-19" \
		and nov_added and nov_grant and (nov.get("deadPile", []) as Array).size() == 10,
		"01 1943-11-19 增援：Sov 3.Gd Cav 5 Gd Cav Div 记入死堆（9→10）且不建在盘算子")
	var dec_index := dates.find("1943-12-01")
	var dec: Dictionary = state.duplicate(true)
	dec["kind"] = "playing"
	dec["turn"] = dec_index + 1
	dec["date"] = "1943-12-01"
	var dec_markers: Dictionary = (dec.get("markerPositions", {}) as Dictionary).duplicate(true)
	dec_markers["agn"] = TfbMatch._hex(game, "B23.35")
	dec["markerPositions"] = dec_markers
	dec["cursor"] = {"turn": dec_index + 1, "phasing": "axis", "phase": "reinforcement", "first": "soviet"}
	var dec_pending: Array = TfbMatch._pending_arrivals(dec, game, "axis")
	var dec_refs: Array = dec_pending.map(func(row: Dictionary) -> String: return str(row.get("ref", "")))
	expect.call(dec_index >= 0 and dec_refs.has("Ge HQ 1 Corps") and not dec_refs.has("Ge 32 Inf Div") \
		and not dec_refs.has("Ge 81 Inf Div") and not dec_refs.has("Ge 132 Inf Div") \
		and not dec_refs.has("Ge HQ 2 Lw Field Corps"),
		"01 1943-12-01 轴心常态到达只含 HQ 1 Corps；北缘掷骰到达的 32/81/132 Inf Div 条件块不进常态，撤编组不进到达")
	var dec_opts: Array = []
	for raw_opt: Variant in TfbMatch._arrival_options(dec, "axis", game).get("entries", []):
		if str((raw_opt as Dictionary).get("ref", "")) == "Ge HQ 1 Corps":
			dec_opts = (raw_opt as Dictionary).get("hexes", [])
	expect.call(not dec_opts.is_empty(),
		"01 「Any north map-edge road hex west of the AGN marker」有候选北缘道路格（%s）" % str(dec_opts))
	var bad_north: Dictionary = TfbMatch.apply(dec, "axis", {"type": "tfb-arrival-place",
		"ref": "Ge HQ 1 Corps", "hex": "A51.7"}, game)
	expect.call(not bad_north.ok and str(bad_north.get("errorCode", "")) == "tfb:arrival-hex",
		"01 HQ 1 Corps 不能落到非北缘 AGN 以西道路格 A51.7")
	if not dec_opts.is_empty():
		var placed_north: Dictionary = TfbMatch.apply(dec, "axis", {"type": "tfb-arrival-place",
			"ref": "Ge HQ 1 Corps", "hex": str(dec_opts[0])}, game)
		var placed_ref := ""
		var placed_hex := ""
		for raw_unit3: Variant in (dec.units as Dictionary).values():
			if raw_unit3 is Dictionary and str((raw_unit3 as Dictionary).get("ref", "")) == "Ge HQ 1 Corps":
				placed_ref = str((raw_unit3 as Dictionary).get("ref", ""))
				placed_hex = str((raw_unit3 as Dictionary).get("hex", ""))
		expect.call(placed_north.ok and placed_ref == "Ge HQ 1 Corps" and placed_hex == str(dec_opts[0]),
			"01 HQ 1 Corps 落到北缘 AGN 以西道路格并建算子入盘（%s，%s）" % [str(dec_opts[0]), str(placed_north.get("errorMessage", ""))])
	var feb_index := dates.find("1944-02-05")
	var feb: Dictionary = state.duplicate(true)
	feb["kind"] = "playing"
	feb["turn"] = feb_index + 1
	feb["date"] = "1944-02-05"
	feb["cursor"] = {"turn": feb_index + 1, "phasing": "soviet", "phase": "reinforcement", "first": "soviet"}
	var feb_pending: Array = TfbMatch._pending_arrivals(feb, game, "soviet")
	var feb_refs: Array = feb_pending.map(func(row: Dictionary) -> String: return str(row.get("ref", "")))
	expect.call(feb_index >= 0 and feb_refs.has("Sov 2.Gd Cav 1459 SU Bn") \
		and feb_refs.has("Sov 7.Gd Cav 1816 SU Bn") \
		and not feb_refs.has("Sov 2.Gd Cav Corps") and not feb_refs.has("Sov 7.Gd Cav Corps"),
		"01 1944-02-05 苏军到达含 2.Gd Cav 1459 SU Bn / 7.Gd Cav 1816 SU Bn（按编制 Trace 落位），不再误列 2/7 Gd Cav Corps")
	var feb_hexes_1459: Array = []
	var feb_hexes_1816: Array = []
	for raw_opt2: Variant in TfbMatch._arrival_options(feb, "soviet", game).get("entries", []):
		var opt_row: Dictionary = raw_opt2
		if str(opt_row.get("ref", "")) == "Sov 2.Gd Cav 1459 SU Bn":
			feb_hexes_1459 = opt_row.get("hexes", [])
		elif str(opt_row.get("ref", "")) == "Sov 7.Gd Cav 1816 SU Bn":
			feb_hexes_1816 = opt_row.get("hexes", [])
	expect.call(not feb_hexes_1459.is_empty() and not feb_hexes_1816.is_empty(),
		"01 5 Feb 两个 SU Bn 均给出同编制单位所在且 Trace 的落点格（%s / %s）" % [str(feb_hexes_1459), str(feb_hexes_1816)])
	if not feb_hexes_1459.is_empty():
		var placed_1459: Dictionary = TfbMatch.apply(feb, "soviet", {"type": "tfb-arrival-place",
			"ref": "Sov 2.Gd Cav 1459 SU Bn", "hex": str(feb_hexes_1459[0])}, game)
		var after_refs: Array = TfbMatch._pending_arrivals(feb, game, "soviet").map(
			func(row: Dictionary) -> String: return str(row.get("ref", "")))
		expect.call(placed_1459.ok and not after_refs.has("Sov 2.Gd Cav 1459 SU Bn"),
			"01 1459 SU Bn 落到同编制 Trace 格后从待放置清单移除（%s）" % str(placed_1459.get("errorMessage", "")))
	var apr_index := dates.find("1944-04-08")
	var apr: Dictionary = state.duplicate(true)
	apr["kind"] = "playing"
	apr["date"] = "1944-04-08"
	apr["turn"] = apr_index + 1
	apr["cursor"] = {"turn": apr_index + 1, "phasing": "axis", "phase": "reinforcement", "first": "soviet"}
	var apr_pending: Array = TfbMatch._pending_arrivals(apr, game, "axis")
	var apr_refs: Array = apr_pending.map(func(row: Dictionary) -> String: return str(row.get("ref", "")))
	expect.call(apr_index >= 0 and apr_pending.size() == 1 and apr_refs[0] == "Ge 152 Repl Div" \
		and not apr_refs.has("Ge 5.SS Pz KG Gille Pz") and not apr_refs.has("Ge He.177") \
		and not apr_refs.has("Ge 21.Pz Div"),
		"01 1944-04-08 轴心常态到达只留 Ge 152 Repl Div；2.1c 条件块（科韦利/紧急增援/西缘铁路）不进常态到达")
	var term: Dictionary = state.duplicate(true)
	var term_res: Dictionary = TfbMatch._settle_terminal(term, game)
	var term_victory: Dictionary = term.get("victory", {})
	expect.call(term_res.ok and str(term_victory.get("facts", {}).get("mode", "")) == "campaign" \
		and str(term_victory.get("label", "")).contains("净 VP") \
		and int(term_victory.get("facts", {}).get("eventVP", -1)) == 0,
		"01 终局按 §5.0 campaign 计分（城市控制 + 德军集团军/集团军群 HQ 死堆，事件 VP 未接线恒 0）")
