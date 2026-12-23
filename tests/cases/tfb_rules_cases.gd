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
