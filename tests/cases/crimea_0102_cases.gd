extends RefCounted

## 克里米亚 01「通往克里米亚之门」与 02「虎尾」：runtime 装配、范围初设落位、VP 台账胜负；
## 以及 05/07 runtime.json 的 groundBounds / 开局补给池。

const Match := preload("res://works/crimea/runtime/match.gd")
const Victory := preload("res://works/crimea/rules/victory.gd")
const Session := preload("res://scripts/session/series_session.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Turn := preload("res://scripts/rules/series/turn_machine.gd")
const Airbase := preload("res://scripts/rules/series/airbase.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
const Ports := preload("res://works/crimea/rules/ports.gd")
const Restricted := preload("res://works/crimea/rules/restricted.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const StandardPhaseState := preload("res://scripts/rules/series/standard_phase_state.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_runtime_cases(expect)
	_victory_01_cases(expect)
	_victory_02_cases(expect)
	_flow_01_cases(expect)
	_flow_02_cases(expect)
	_arrival_cases(expect)
	_fort_control_cases(expect)
	_flow_07_setup_cases(expect)
	_0507_runtime_cases(expect)
	_port_and_airbase_cases(expect)
	_restricted_cases(expect)


static func _send(session: RefCounted, action: Dictionary) -> Dictionary:
	return session.dispatch({"kind": "command", "revision": session.revision(), "action": action})


## 测试辅助：按锚点落位全部待布设单位/飞机，确认双方初设并选轴心先手，进入 playing。
static func _finish_setup(session: RefCounted) -> bool:
	var guard := 0
	while guard < 4 and str(session.view().state.kind) == "setup":
		guard += 1
		var state: Dictionary = session.view().state
		var side := str(state.setupSide)
		var own: Array = state.pendingPlacements.values().filter(
			func(piece: Dictionary) -> bool: return str(piece.get("side", "")) == side)
		var bases: Array = (state.openingAirbases as Dictionary).keys().filter(
			func(raw: Variant) -> bool: return str(state.openingAirbases[raw].side) == side)
		bases.sort()
		var groups: Array = [
			own.filter(func(piece: Dictionary) -> bool:
				var loc: Dictionary = piece.get("location", {}) if piece.get("location", {}) is Dictionary else {}
				return str(piece.get("group", "")) == "units" and str(loc.get("kind", "")) == "within"),
			own.filter(func(piece: Dictionary) -> bool:
				var loc: Dictionary = piece.get("location", {}) if piece.get("location", {}) is Dictionary else {}
				return str(piece.get("group", "")) == "units" and str(loc.get("kind", "")) == "choice"),
			own.filter(func(piece: Dictionary) -> bool: return str(piece.get("group", "")) != "units"),
		]
		var used := {}
		for group: Array in groups:
			for raw_piece: Variant in group:
				var piece: Dictionary = raw_piece
				if str(piece.get("group", "")) == "units":
					var loc: Dictionary = piece.get("location", {}) if piece.get("location", {}) is Dictionary else {}
					var hex := ""
					if str(loc.get("kind", "")) == "within":
						var anchor := str(loc.get("anchor", ""))
						if anchor == "":
							return false
						hex = "F" + anchor
					elif bool(loc.get("withFriendly", false)):
						for raw_id: Variant in session.view().state.units:
							var placed_unit: Dictionary = session.view().state.units[raw_id]
							if str(placed_unit.get("side", "")) == side and str(placed_unit.get("hex", "")) != "":
								hex = "F" + str(placed_unit.hex)
								break
						if hex == "":
							return false
					else:
						hex = "F12.03"
					if not _send(session, {"type": "place-opening-unit", "unitId": piece.id, "hex": hex}).ok:
						return false
					continue
				var placed := false
				for raw_base: Variant in bases:
					var base_hex := str(raw_base)
					var capacity := Airbase.active_stack_limit(
						int(state.openingAirbases[base_hex].level))
					if int(used.get(base_hex, 0)) >= capacity:
						continue
					if _send(session, {"type": "base-opening-aircraft", "unitId": piece.id,
							"hex": "F" + base_hex}).ok:
						used[base_hex] = int(used.get(base_hex, 0)) + 1
						placed = true
						break
				if not placed:
					return false
		var supply_left := int(session.view().state.openingSupply.get(side, 0))
		if supply_left > 0:
			var supply_hex := "F10.04"
			var raw_rules: Variant = session.view().state.get("openingSupplyRules", [])
			if raw_rules is Array:
				for raw_rule: Variant in (raw_rules as Array):
					if raw_rule is Dictionary and str((raw_rule as Dictionary).get("side", "")) == side \
							and str((raw_rule as Dictionary).get("kind", "choice")) == "within":
						supply_hex = "F" + str((raw_rule as Dictionary).get("anchor", ""))
						break
			if not _send(session, {"type": "place-opening-supply", "hex": supply_hex, "sp": supply_left}).ok:
				return false
		if not _send(session, {"type": "confirm-setup"}).ok:
			return false
	if str(session.view().state.kind) != "opening-first":
		return false
	return _send(session, {"type": "choose-opening-first", "choice": "first"}).ok


static func _runtime_cases(expect: Callable) -> void:
	for row: Array in [["01-rite-of-passage", 2, 1], ["02-tiger-by-the-tail", 0, 2]]:
		var scenario := str(row[0])
		var read := JsonFile.read("res://works/crimea/scenarios/%s/runtime.json" % scenario)
		expect.call(read.ok, "%s 具备回合入口 runtime.json" % scenario)
		if not read.ok:
			continue
		var runtime: Dictionary = read.value.document
		expect.call(str(runtime.get("firstChooser", "")) == "axis",
			"%s 首回合先手由轴心选（First Player: Axis has initiative and chooses）" % scenario)
		expect.call(runtime.get("groundBounds") is Dictionary, "%s runtime 声明 groundBounds" % scenario)
		var tables: Variant = runtime.get("reinforcementTables", {})
		expect.call(tables is Dictionary and bool((tables as Dictionary).get("enabled", false))
			and bool((tables as Dictionary).get("skipFirstTurn", false)),
			"%s 启用补给/补员印表且首回合不掷" % scenario)
		var saved: Variant = (tables as Dictionary).get("savedPax", {}) if tables is Dictionary else {}
		expect.call(saved is Dictionary and int((saved as Dictionary).get("soviet", -1)) == int(row[1])
			and int((saved as Dictionary).get("axis", -1)) == int(row[2]),
			"%s Saved Pax 苏军 %d / 轴心 %d" % [scenario, int(row[1]), int(row[2])])


static func _victory_01_cases(expect: Callable) -> void:
	var opened := Match.open("01-rite-of-passage", 7)
	expect.call(opened.ok, "01 可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	expect.call(Victory.bands_for(game).size() == 3, "01 三个胜负档位都带结构化条件")
	var ledger := Victory.vp_ledger(state, game)
	expect.call(int(ledger.axis) == 0 and int(ledger.soviet) == 17,
		"01 开局苏军控制全部 9 个港口共 17 VP（VP 台账）")
	var opening := Victory.evaluate(state, game, {})
	expect.call(opening.get("winner") == "soviet" and opening.get("level") == "substantial",
		"01 开局净差 17 判苏军决定性胜利")
	state.control["10.04"] = "axis"
	for hex: String in ["11.03", "11.04", "11.06", "12.04"]:
		state.control[hex] = "axis"
	ledger = Victory.vp_ledger(state, game)
	expect.call(int(ledger.axis) == 24 and int(ledger.soviet) == 9,
		"01 轴心夺塞瓦斯托波尔（8）与 4 个海防工事格（各 4）得 24 VP，苏军余 9 VP")
	var held := Victory.evaluate(state, game, {})
	expect.call(held.get("winner") == "axis" and held.get("level") == "substantial",
		"01 轴心净领先 15 判轴心决定性胜利")
	var bb_id := ""
	for raw_id: Variant in state.units:
		if str((state.units[raw_id] as Dictionary).get("ref", "")) == "Sov BB Sevastopol":
			bb_id = str(raw_id)
			break
	expect.call(bb_id != "", "01 初设含苏联战列舰 Sevastopol")
	if bb_id != "":
		state.units[bb_id]["stepsLost"] = 1
		expect.call(int(Victory.vp_ledger(state, game).axis) == 25, "01 战列舰受损轴心得 1 VP")
		state.units.erase(bb_id)
		state["deadPile"] = [{"ref": "Sov BB Sevastopol"}]
		expect.call(int(Victory.vp_ledger(state, game).axis) == 26, "01 战列舰击沉轴心得 2 VP")
	## 未受损、仍在编的战列舰不计分。
	var clean := Match.open("01-rite-of-passage", 9)
	if clean.ok:
		var cgame: Dictionary = clean.value
		var cstate: Dictionary = cgame.record.state
		expect.call(int(Victory.vp_ledger(cstate, cgame).axis) == 0, "01 战列舰未受损不计 VP")


static func _victory_02_cases(expect: Callable) -> void:
	var opened := Match.open("02-tiger-by-the-tail", 7)
	expect.call(opened.ok, "02 可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	expect.call(Victory.bands_for(game).size() == 3, "02 三个胜负档位都带结构化条件")
	var fort_hexes: Array = []
	for raw: Variant in game.scenario.objectives.vpSources:
		var source: Dictionary = raw
		if str(source.get("type", "")) == "fort":
			for raw_hex: Variant in source.eligible_hexes:
				fort_hexes.append(MapData.normalize_hex(str(raw_hex)))
	expect.call(fort_hexes.size() == 7, "02 海防工事候选 7 格")
	## 除了 10.04 与 7 个工事格，其余 11 个港口归苏军（20-8=12 VP）。
	for raw: Variant in game.scenario.objectives.vpSources:
		var source: Dictionary = raw
		if str(source.get("type", "")) == "port":
			var desc := str(source.desc)
			state.control[MapData.normalize_hex(
				desc.substr(desc.find("(") + 1, desc.find(")") - desc.find("(") - 1))] = "soviet"
	state.control["10.04"] = "axis"
	for index in fort_hexes.size():
		state.control[str(fort_hexes[index])] = "axis" if index < 4 else "soviet"
	var ledger := Victory.vp_ledger(state, game)
	expect.call(int(ledger.axis) == 12 and int(ledger.soviet) == 12,
		"02 塞瓦斯托波尔 8 + 4 个工事 = 12 VP 与苏军 12 VP 持平")
	var drawn := Victory.evaluate(state, game, {})
	expect.call(drawn.get("winner") == "draw" and drawn.get("level") == "draw", "02 平分判平局")
	state.control[str(fort_hexes[4])] = "axis"
	var edge := Victory.evaluate(state, game, {})
	expect.call(edge.get("winner") == "axis" and edge.get("level") == "victory",
		"02 轴心净领先 1 分判普通胜利（未达 +3）")
	state.control[str(fort_hexes[5])] = "axis"
	state.control[str(fort_hexes[6])] = "axis"
	var decisive := Victory.evaluate(state, game, {})
	expect.call(int(Victory.vp_ledger(state, game).axis) == 15
		and decisive.get("winner") == "axis" and decisive.get("level") == "substantial",
		"02 轴心 7 个工事全计净领先 3 分判决定性胜利")


static func _flow_01_cases(expect: Callable) -> void:
	var opened := Session.open("crimea", "01-rite-of-passage", 7)
	expect.call(opened.ok, "01 会话可进入初设 %s" % opened.get("errorMessage", ""))
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var start: Dictionary = session.view().state
	expect.call(start.setupSide == "soviet" and start.pendingPlacements.size() == 20,
		"01 苏军先布设；待布设 20 项（6 个范围地面单位 + 14 架飞机）")
	expect.call(start.openingSupply.is_empty() and start.hedgehogs.size() == 12,
		"01 无补给池（固定补给标记已转 dump），开局海防工事 12 个")
	var ground := ""
	var far := ""
	for raw_id: Variant in start.pendingPlacements:
		var piece: Dictionary = start.pendingPlacements[raw_id]
		if str(piece.get("group", "")) == "units" and str(piece.get("side", "")) == "soviet":
			ground = str(raw_id)
			var loc: Dictionary = piece.get("location", {}) if piece.get("location", {}) is Dictionary else {}
			expect.call(str(loc.get("kind", "")) == "within" and str(loc.get("anchor", "")) == "19.21"
				and int(loc.get("radius", 0)) in [2, 3], "01 苏军待布设单位为 F19.21 起 2/3 格内的范围布设")
			far = "10.04"
			break
	expect.call(ground != "", "01 待布设含苏军范围地面单位")
	if ground != "":
		var rejected := _send(session, {"type": "place-opening-unit", "unitId": ground, "hex": far})
		expect.call(rejected.get("errorCode") == "setup:unit-range", "01 超出范围格被拒绝")
		var placed := _send(session, {"type": "place-opening-unit", "unitId": ground, "hex": "19.21"})
		expect.call(placed.ok and session.view().state.units.has(ground),
			"01 范围单位可落在锚点 F19.21 并转入在场单位")
		expect.call(not (session.view().state.pendingPlacements as Dictionary).has(ground),
			"01 落位后从待布设移除")
	var confirmed := 0
	var guard := 0
	while str(session.view().state.kind) == "setup" and guard < 6:
		guard += 1
		var side := str(session.view().actor)
		var state: Dictionary = session.view().state
		var bases: Array = state.openingAirbases.keys().filter(
			func(hex: String) -> bool: return state.openingAirbases[hex].side == side)
		var own: Array = state.pendingPlacements.values().filter(
			func(piece: Dictionary) -> bool: return piece.side == side)
		var base_index := 0
		var capacity := 0
		var ok_all := true
		for piece: Dictionary in own:
			if str(piece.get("group", "")) == "units":
				var anchor := str((piece.get("location", {}) as Dictionary).get("anchor", ""))
				ok_all = ok_all and _send(session, {"type": "place-opening-unit", "unitId": piece.id,
					"hex": anchor}).ok
				continue
			if capacity == 0:
				if base_index >= bases.size():
					ok_all = false
					break
				capacity = Airbase.active_stack_limit(int(state.openingAirbases[bases[base_index]].level))
				base_index += 1
			ok_all = ok_all and _send(session, {"type": "base-opening-aircraft", "unitId": piece.id,
				"hex": "F" + bases[base_index - 1]}).ok
			capacity -= 1
		expect.call(ok_all, "01 %s 待布设项均可落位" % side)
		var sent := _send(session, {"type": "confirm-setup"})
		expect.call(sent.ok, "01 %s 确认初设" % side)
		confirmed += 1
	expect.call(confirmed == 2 and str(session.view().state.kind) == "opening-first"
		and str(session.view().actor) == "axis",
		"01 双方确认后进入先手选择窗口，由轴心选择先后")
	var chosen := _send(session, {"type": "choose-opening-first", "choice": "first"})
	expect.call(chosen.ok and session.view().actor == "axis" and str(session.view().phase) == "aircraft-refit",
		"01 轴心选本方先手后进入轴心玩家回合")


static func _flow_02_cases(expect: Callable) -> void:
	var opened := Session.open("crimea", "02-tiger-by-the-tail", 7)
	expect.call(opened.ok, "02 会话可进入初设 %s" % opened.get("errorMessage", ""))
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var state: Dictionary = session.view().state
	expect.call(state.setupSide == "soviet" and state.pendingPlacements.size() == 50,
		"02 苏军先布设；待布设 50 项（7 个 F15.06 范围单位 + 18 个 F10.04 两格内单位 + 4 个 Sov Wagon + 21 架飞机）")
	expect.call(int(state.get("replacements", {}).get("axis", {}).get("pax", 0)) == 2,
		"02 初始 Saved Pax 轴心 2")
	var f1506 := 0
	var f1004 := 0
	var wagons := 0
	var aircraft := 0
	var sevastopol_id := ""
	var wagon_id := ""
	for raw_id: Variant in state.pendingPlacements:
		var piece: Dictionary = state.pendingPlacements[raw_id]
		if str(piece.get("group", "")) == "air":
			aircraft += 1
			continue
		if str(piece.get("group", "")) != "units":
			continue
		var loc: Dictionary = piece.get("location", {}) if piece.get("location", {}) is Dictionary else {}
		if str(loc.get("kind", "")) == "choice" and bool(loc.get("withFriendly", false)) \
				and str(piece.get("ref", "")) == "Sov Wagon":
			wagons += 1
			if wagon_id == "":
				wagon_id = str(raw_id)
			continue
		var anchor := str(loc.get("anchor", ""))
		if anchor == "15.06":
			f1506 += 1
		elif anchor == "10.04":
			f1004 += 1
			if sevastopol_id == "":
				sevastopol_id = str(raw_id)
	expect.call(f1506 == 7 and f1004 == 18 and wagons == 4 and aircraft == 21,
		"02 范围地面单位锚点：F15.06 7 个、F10.04 两格内 18 个、Sov Wagon 4 个任意友军格、飞机 21 架")
	var rules: Array = state.get("openingSupplyRules", [])
	expect.call(int(state.openingSupply.get("soviet", 0)) == 5 and rules.size() == 1 \
		and str(rules[0].get("kind", "")) == "within" and str(rules[0].get("anchor", "")) == "10.04" \
		and int(rules[0].get("radius", 0)) == 2 and (rules[0].get("exclude", []) as Array).has("12.03"),
		"02 F10.04 块的 5 SP 按 Playbook p4 转为两格内（排除 F12.03）待布设")
	var dumps: Dictionary = state.get("dumps", {})
	expect.call(not dumps.has(Board.dump_id("soviet", "10.04")) \
		and int(dumps.get(Board.dump_id("soviet", "55.09"), {}).get("tokens", 0)) == 24 \
		and int(dumps.get(Board.dump_id_off_map("soviet", "novorossiysk"), {}).get("tokens", 0)) == 8 \
		and int(dumps.get(Board.dump_id("axis", "14.03"), {}).get("tokens", 0)) == 4 \
		and int(dumps.get(Board.dump_id("axis", "15.06"), {}).get("tokens", 0)) == 28,
		"02 仅 F10.04 的 5 SP 转为待布设，其余固定 dump 保持原位")
	if sevastopol_id != "":
		var banned := _send(session, {"type": "place-opening-unit", "unitId": sevastopol_id, "hex": "12.03"})
		expect.call(str(banned.get("errorCode", "")) == "setup:unit-range",
			"02 塞瓦斯托波尔两格内布设排除 F12.03")
	if wagon_id != "" and sevastopol_id != "":
		var wagon_bad := _send(session, {"type": "place-opening-unit", "unitId": wagon_id, "hex": "12.03"})
		expect.call(str(wagon_bad.get("errorCode", "")) == "setup:unit-friendly",
			"02 Sov Wagon「With any friendly units」须落有本方地面单位的格")
		var ground_ok := _send(session, {"type": "place-opening-unit", "unitId": sevastopol_id, "hex": "10.04"})
		expect.call(ground_ok.ok, "02 F10.04 范围单位可在 F10.04 落位")
		var wagon_ok := _send(session, {"type": "place-opening-unit", "unitId": wagon_id, "hex": "10.04"})
		expect.call(wagon_ok.ok and str(session.view().state.units.get(wagon_id, {}).get("hex", "")) == "10.04",
			"02 Sov Wagon 可随 F10.04 友军落位")
	else:
		expect.call(false, "02 待布设项含 Sov Wagon 与 F10.04 单位")
	var supply_bad := _send(session, {"type": "place-opening-supply", "hex": "F12.03", "sp": 1})
	expect.call(str(supply_bad.get("errorCode", "")) == "crimea:opening-sp-range",
		"02 待布设 5 SP 排除 F12.03")
	var supply_far := _send(session, {"type": "place-opening-supply", "hex": "F13.04", "sp": 1})
	expect.call(str(supply_far.get("errorCode", "")) == "crimea:opening-sp-range",
		"02 待布设 5 SP 须在 F10.04 两格内")
	var supply_ok := _send(session, {"type": "place-opening-supply", "hex": "F10.04", "sp": 5})
	var after_supply: Dictionary = session.view().state
	expect.call(supply_ok.ok and int(after_supply.openingSupply.get("soviet", 0)) == 0 \
		and int(after_supply.dumps.get(Board.dump_id("soviet", "10.04"), {}).get("tokens", 0)) == 20,
		"02 F10.04 5 SP 可在两格内落位并转回 dump")
	var terminal_state: Dictionary = session.view().state
	terminal_state["turn"] = int(session._game.scenario.manifest.setup.turns) + 1
	terminal_state["kind"] = "playing"
	terminal_state["outcome"] = ""
	terminal_state["control"] = {"10.04": "soviet"}
	var ended := Match._on_turn_end(terminal_state, session._game)
	expect.call(ended.ok and terminal_state.get("victory", {}).get("winner") == "soviet"
		and str(terminal_state.victory.get("reason", "")) != "",
		"02 终局按 VP 台账判苏军胜（占塞瓦斯托波尔 8 分）")


static func _reinforcement_state(scenario: String, date: String, side: String) -> Dictionary:
	var opened := Match.open(scenario, 7)
	if not opened.ok:
		return {}
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	state["kind"] = "playing"
	state["cursor"] = {"phase": Phase.REINFORCEMENT, "phasing": side}
	state["date"] = date
	state["arrivalLog"] = {}
	state["arrivalSerial"] = 0
	return {"game": game, "state": state}


static func _arrival_cases(expect: Callable) -> void:
	## 01 苏军 10-05：release_from_box 只把 Odessa Holding Box 内 157 Rifle Div 标记为可运出。
	var release := _reinforcement_state("01-rite-of-passage", "1941-10-05", "soviet")
	if not release.is_empty():
		var game: Dictionary = release.game
		var state: Dictionary = release.state
		var before := Match.arrival_choices(state, "soviet", game)
		expect.call(before.exists and before.rows.any(func(row: Dictionary) -> bool: return str(row.get("label", "")) == "事件（待结算）" and str(row.get("value", "")) == "盒内单位可运出"),
			"01 10-05 苏军到达窗显示盒内可运出事件")
		var resolved := Match.apply(state, "soviet", {"type": "resolve-arrivals"}, game)
		expect.call(resolved.ok and (state.arrivalLog as Dictionary).has("1941-10-05:soviet"),
			"01 10-05 苏军到达事件可结算")
		var released := false
		for piece: Variant in ((state.get("offMap", {}) as Dictionary).get("odessa", []) as Array):
			if piece is Dictionary and str(piece.get("ref", "")) == "Sov 157 Rifle Div" \
					and bool(piece.get("boxRelease", false)):
				released = true
		expect.call(released, "01 10-05 release_from_box 标记 157 Rifle Div 可运出")
		expect.call(str(Match.apply(state, "soviet", {"type": "resolve-arrivals"}, game).get("errorCode", ""))
			== "crimea:arrivals-done", "01 同日期到达事件不可重复结算")

	## 01 轴心 10-12：地面落 11 集团军 HQ 卸车格 7.34（步损 1），两架飞机落追溯补给基地并遵守激活容量。
	var west := _reinforcement_state("01-rite-of-passage", "1941-10-12", "axis")
	if not west.is_empty():
		var game: Dictionary = west.game
		var state: Dictionary = west.state
		var choices := Match.arrival_choices(state, "axis", game)
		expect.call(choices.exists and choices.hasGround and choices.hasAir
			and not (choices.groundChoices as Array).is_empty()
			and not (choices.airBases as Array).is_empty(),
			"01 10-12 轴心到达窗给出地面落点与可用空军基地")
		var before_planes: Dictionary = state.aircraft.duplicate()
		var resolved := Match.apply(state, "axis", {"type": "resolve-arrivals"}, game)
		expect.call(resolved.ok, "01 10-12 轴心到达可结算 %s" % resolved.get("errorMessage", ""))
		if resolved.ok:
			var ground_found := false
			for unit: Dictionary in state.units.values():
				if str(unit.get("ref", "")) == "Ge 50 Inf Div #2":
					ground_found = str(unit.get("hex", "")) == "7.34" \
						and int(unit.get("stepsLost", 0)) == 1
			expect.call(ground_found, "01 10-12 Ge 50 Inf Div #2 落 F7.34 且带 1 步损")
			var added_planes := 0
			var active_by_base := {}
			var new_planes_active := true
			for raw_id: Variant in state.aircraft:
				var plane: Dictionary = state.aircraft[raw_id]
				if bool(plane.get("active", false)):
					var h := str(plane.get("hex", ""))
					active_by_base[h] = int(active_by_base.get(h, 0)) + 1
				if not before_planes.has(raw_id):
					added_planes += 1
					new_planes_active = new_planes_active and bool(plane.get("active", false))
			var capacity_ok := true
			for raw_hex: Variant in active_by_base:
				var h := str(raw_hex)
				var base: Dictionary = state.openingAirbases.get(h, {})
				if not base.is_empty() and int(active_by_base[h]) > Airbase.active_stack_limit(int(base.level)):
					capacity_ok = false
			expect.call(added_planes == 2 and new_planes_active and capacity_ok,
				"01 10-12 两架到达飞机 Active 入基地且不超激活堆叠")
			expect.call(int((state.arrivalLog as Dictionary).size()) == 1,
				"01 10-12 到达结算写入 arrivalLog")

	## 01 苏军 10-19：Pax +2 入补员池。
	var pax := _reinforcement_state("01-rite-of-passage", "1941-10-19", "soviet")
	if not pax.is_empty():
		var game: Dictionary = pax.game
		var state: Dictionary = pax.state
		var before := int((state.replacements as Dictionary).get("soviet", {}).get("pax", 0))
		var resolved := Match.apply(state, "soviet", {"type": "resolve-arrivals"}, game)
		var after := int((state.replacements as Dictionary).get("soviet", {}).get("pax", 0))
		expect.call(resolved.ok and after == before + 2,
			"01 10-19 苏军到达块 Pax +2 入补员池")

	## 01 苏军 11-22：Odessa Rifle Bde（盒内）替换为 109 Rifle Div，保留盒内位置与状态标记。
	var swap := _reinforcement_state("01-rite-of-passage", "1941-11-22", "soviet")
	if not swap.is_empty():
		var game: Dictionary = swap.game
		var state: Dictionary = swap.state
		for piece: Variant in ((state.get("offMap", {}) as Dictionary).get("odessa", []) as Array):
			if piece is Dictionary and str(piece.get("ref", "")) == "Sov Odessa Rifle Bde":
				(piece as Dictionary)["reserve"] = true
		var resolved := Match.apply(state, "soviet", {"type": "resolve-arrivals"}, game)
		var old_left := false
		var new_ok := false
		for piece: Variant in ((state.get("offMap", {}) as Dictionary).get("odessa", []) as Array):
			if not piece is Dictionary:
				continue
			if str(piece.get("ref", "")) == "Sov Odessa Rifle Bde":
				old_left = true
			if str(piece.get("ref", "")) == "Sov 109 Rifle Div" \
					and bool(piece.get("reserve", false)):
				new_ok = true
		expect.call(resolved.ok and not old_left and new_ok,
			"01 11-22 Odessa Rifle Bde 盒内原位换 109 Rifle Div 并保留状态")

	## 01 轴心 12-19：73 Inf Div #2 原位换 KG Hitzfeld，继承状态标记。
	var kg := _reinforcement_state("01-rite-of-passage", "1941-12-19", "axis")
	if not kg.is_empty():
		var game: Dictionary = kg.game
		var state: Dictionary = kg.state
		for raw_id: Variant in state.units:
			var unit: Dictionary = state.units[raw_id]
			if str(unit.get("ref", "")) == "Ge 73 Inf Div #2":
				unit["reserve"] = true
		var old_hex := ""
		for raw_id: Variant in state.units:
			if str((state.units[raw_id] as Dictionary).get("ref", "")) == "Ge 73 Inf Div #2":
				old_hex = str((state.units[raw_id] as Dictionary).get("hex", ""))
		var resolved := Match.apply(state, "axis", {"type": "resolve-arrivals"}, game)
		var hitzfeld := false
		var old_left := false
		for unit: Dictionary in state.units.values():
			if str(unit.get("ref", "")) == "Ge 73 Inf Div #2":
				old_left = true
			if str(unit.get("ref", "")) == "Ge KG Hitzfeld":
				hitzfeld = str(unit.get("hex", "")) == old_hex and bool(unit.get("reserve", false))
		expect.call(resolved.ok and old_hex != "" and not old_left and hitzfeld,
			"01 12-19 73 Inf Div #2 原位换 KG Hitzfeld 并保留状态")

	## 02 苏军 12-26：秘密掷骰 5–6 得 1 枚 Naval Transport Point 入 Novorossiysk Box。
	var secret := _reinforcement_state("02-tiger-by-the-tail", "1941-12-26", "soviet")
	if not secret.is_empty():
		var game: Dictionary = secret.game
		var state: Dictionary = secret.state
		var choices := Match.arrival_choices(state, "soviet", game)
		expect.call(choices.exists and choices.rows.any(func(row: Dictionary) -> bool: return str(row.get("label", "")) == "事件（待结算）" and str(row.get("value", "")).contains("海军运输掷骰")),
			"02 12-26 苏军到达窗显示秘密海军运输掷骰")
		var transports_before := 0
		for piece: Variant in ((state.get("offMap", {}) as Dictionary).get("novorossiysk", []) as Array):
			if piece is Dictionary and str(piece.get("ref", "")) == "Sov Naval Transport":
				transports_before += 1
		var resolved := Match.apply(state, "soviet", {"type": "resolve-arrivals"}, game)
		expect.call(resolved.ok and (state.arrivalLog as Dictionary).has("1941-12-26:soviet"),
			"02 12-26 秘密海军运输掷骰可结算")
		var transports_after := 0
		for piece: Variant in ((state.get("offMap", {}) as Dictionary).get("novorossiysk", []) as Array):
			if piece is Dictionary and str(piece.get("ref", "")) == "Sov Naval Transport":
				transports_after += 1
		var entry: Dictionary = (state.arrivalLog as Dictionary).get("1941-12-26:soviet", {})
		var rows: Array = entry.get("rows", []) if entry.get("rows", []) is Array else []
		var logged := str((rows[0] as Dictionary).get("value", "")) if not rows.is_empty() else ""
		expect.call((logged.contains("未获得") and transports_after == transports_before)
			or (logged.contains("Sov Naval Transport +1") and transports_after == transports_before + 1),
			"02 12-26 掷骰结果与 Novorossiysk Box 内 Naval Transport 增量一致")


static func _0507_runtime_cases(expect: Callable) -> void:
	var five := Match.open("05-cross-of-iron", 7)
	expect.call(five.ok, "05 可装配")
	if five.ok:
		var fgame: Dictionary = five.value
		var fstate: Dictionary = fgame.record.state
		expect.call(fgame.runtime.get("groundBounds") is Dictionary, "05 runtime 具备 groundBounds")
		var options := Match.standard_options(fstate, "soviet", fgame)
		expect.call(options is Dictionary, "05 标准动作选项不再因缺 groundBounds 报错")
	var seven := Match.open("07-liberation-offensive", 7)
	expect.call(seven.ok, "07 可装配")
	if not seven.ok:
		return
	var game: Dictionary = seven.value
	var state: Dictionary = game.record.state
	expect.call(game.runtime.get("groundBounds") is Dictionary, "07 runtime 具备 groundBounds")
	expect.call(int(state.openingSupply.get("axis", 0)) == 8
		and int(state.openingSupply.get("soviet", 0)) == 21,
		"07 开局补给池按 side 合并（轴心 8 SP；苏军 15+6 合并 21 SP）")
	var options := Match.standard_options(state, "soviet", game)
	expect.call(options is Dictionary, "07 标准动作选项不再因缺 groundBounds 报错")
	var actor := Turn.actor(state)
	var placed := Match.apply(state, actor, {"type": "place-opening-supply", "hex": "10.04",
		"sp": int(state.openingSupply.get(actor, 0))}, game)
	expect.call(placed.ok and int(state.openingSupply.get(actor, 0)) == 0,
		"07 %s 可按合并后的开局补给池一次性落位（不需 initialSupplyPlacement 键也不报错）" % actor)


## §13.3h + 01/02 剧本 VP：地面战斗单位普通移动进入非聚落海防工事格（11.04）同样换手并计入 VP 台账。
static func _fort_control_cases(expect: Callable) -> void:
	for row: Array in [["01-rite-of-passage", 0, 4], ["02-tiger-by-the-tail", 13, 14]]:
		var scenario := str(row[0])
		var game: Dictionary
		var state: Dictionary
		if scenario == "02-tiger-by-the-tail":
			var session_result := Session.open("crimea", scenario, 7)
			expect.call(session_result.ok, "%s 可装配（非聚落海防工事格换手）" % scenario)
			if not session_result.ok:
				continue
			var session: RefCounted = session_result.value
			expect.call(_finish_setup(session), "%s 初设可完成并按落位重算开局控制权" % scenario)
			if str(session.view().state.kind) != "playing":
				continue
			game = session._game
			state = session._record.state
		else:
			var opened := Match.open(scenario, 7)
			expect.call(opened.ok, "%s 可装配（非聚落海防工事格换手）" % scenario)
			if not opened.ok:
				continue
			game = opened.value
			state = game.record.state
		var mover := ""
		for raw_id: Variant in state.units:
			var unit: Dictionary = state.units[raw_id]
			if str(unit.get("side", "")) == "axis" and bool(unit.get("attackCapable", false)):
				mover = str(raw_id)
				break
		expect.call(mover != "", "%s 可取轴心地面战斗单位" % scenario)
		if mover == "":
			continue
		var board := Match._board(game, state)
		expect.call(board.settlement.call("11.04") and not board.settlement.call("12.03"),
			"%s settlement 记账格含非聚落工事格 11.04、不含普通地形 12.03" % scenario)
		state["kind"] = "playing"
		state["turn"] = 1
		state["spent"] = {}
		state.cursor = Phase.player_turn_start("axis")
		state.cursor.phase = Phase.MOVEMENT
		StandardPhaseState.sync_cursor(state)
		state.units[mover]["hex"] = "12.03"
		state.units[mover]["location"] = {"kind": "hex", "hex": "12.03"}
		state.units[mover]["mode"] = "move"
		expect.call(int(Victory.vp_ledger(state, game).axis) == int(row[1]),
			"%s 移动前轴心 VP 台账 %d" % [scenario, int(row[1])])
		var moved := Match.apply(state, "axis",
			{"type": "move-ground", "unitId": mover, "target": "F11.04"}, game)
		expect.call(moved.ok and str(state.units[mover].get("hex", "")) == "11.04",
			"%s 轴心战斗单位可普通移动进入 F11.04 %s" % [scenario, moved.get("errorMessage", "")])
		expect.call(str((state.get("control", {}) as Dictionary).get("11.04", "")) == "axis",
			"%s 进入非聚落海防工事格 11.04 即换手为轴心（§13.3h）" % scenario)
		expect.call(int(Victory.vp_ledger(state, game).axis) == int(row[2]),
			"%s 工事格换手后轴心 VP 台账计入该格（%d）" % [scenario, int(row[2])])


## 07「解放攻势」：In any hex 的待布设地面单位（location.kind=choice）由本方任选图上可占据格落位。
static func _flow_07_setup_cases(expect: Callable) -> void:
	var opened := Session.open("crimea", "07-liberation-offensive", 7)
	expect.call(opened.ok, "07 会话可进入初设")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var start: Dictionary = session.view().state
	var side := str(session.view().actor)
	var choices: Array = []
	for raw_id: Variant in start.pendingPlacements:
		var piece: Dictionary = start.pendingPlacements[raw_id]
		var loc: Dictionary = piece.get("location", {}) if piece.get("location", {}) is Dictionary else {}
		if str(piece.get("side", "")) == side and str(piece.get("group", "")) == "units" \
				and str(loc.get("kind", "")) == "choice":
			choices.append(str(raw_id))
	expect.call(choices.size() >= 2, "07 %s 待布设含 choice 任意格地面单位 %d 个" % [side, choices.size()])
	if choices.size() < 2:
		return
	var blocked := _send(session, {"type": "place-opening-unit", "unitId": choices[0], "hex": "10.05"})
	expect.call(str(blocked.get("errorCode", "")) == "setup:unit-hex",
		"07 choice 落位拒绝海面（Blocked）格 F10.05")
	var occupied := str(start.units[choices[0]].get("hex", "")) if start.units.has(choices[0]) else ""
	expect.call(occupied == "" and bool((session.view().state.pendingPlacements as Dictionary).has(choices[0])),
		"07 被拒的 choice 落位不消耗待布设条目")
	var placed := _send(session, {"type": "place-opening-unit", "unitId": choices[0], "hex": "12.03"})
	var now: Dictionary = session.view().state
	var placed_unit: Dictionary = now.units.get(choices[0], {})
	expect.call(placed.ok and str(placed_unit.get("hex", "")) == "12.03"
		and str(placed_unit.get("location", {}).get("kind", "")) == "hex"
		and not (now.pendingPlacements as Dictionary).has(choices[0]),
		"07 choice 单位可落任意图上格 F12.03 并转入在场单位")


## 复查修正：轴心港口补给源（2.1a/1.1d）、全套港口清单（3.1a）、空军基地控制权随占领更新（2.1b/3.1b）。
static func _port_and_airbase_cases(expect: Callable) -> void:
	var ports := Ports.port_hexes()
	expect.call(ports.size() == 12 and ports.has("48.08") and ports.has("55.09") and ports.has("55.03"),
		"克里米亚地图港口全集 12 个（含 Taman/Temryuk/Anapa）")
	var control := {"10.04": "axis", "10.13": "axis", "17.02": "axis", "21.05": "axis",
		"28.06": "axis", "55.03": "axis", "48.08": "axis", "55.09": "axis", "45.10": "axis"}
	var early := Ports.axis_supply_sources(control, "1941-12-26", {"straitFrozen": false, "controlsBothShores": true})
	expect.call(early.has("10.04") and early.has("10.13") and early.has("48.08") and early.has("55.09") \
		and early.has("45.10") and not early.has("21.05") and not early.has("28.06") and not early.has("55.03"),
		"轴心 1941–42 港口源：控制塞瓦斯托波尔后启用，1T/2T 小港（Alushta/Sudak/Anapa）容量不足 1 SP 排除")
	var late := Ports.axis_supply_sources(control, "1943-10-01", {"straitFrozen": false, "controlsBothShores": true})
	expect.call(late.has("21.05") and late.has("28.06") and late.has("55.03"),
		"轴心 1943–44 港口源：Alushta/Sudak/Anapa 升容后达 1 SP 以上")
	var azov_blocked := Ports.axis_supply_sources(control, "1941-12-26", {"straitFrozen": false, "controlsBothShores": false})
	var azov_frozen := Ports.axis_supply_sources(control, "1941-12-26", {"straitFrozen": true, "controlsBothShores": true})
	expect.call(not azov_blocked.has("48.08") and not azov_blocked.has("55.09") and azov_blocked.has("10.13") \
		and not azov_frozen.has("48.08") and not azov_frozen.has("55.09"),
		"轴心亚速海港口源须同时控制刻赤海峡两岸且未结冰")
	var no_sevastopol := control.duplicate()
	no_sevastopol.erase("10.04")
	expect.call(Ports.axis_supply_sources(no_sevastopol, "1943-10-01",
		{"straitFrozen": false, "controlsBothShores": true}).is_empty(),
		"轴心未控制塞瓦斯托波尔时任何港口均不作补给源")
	var o01 := Match.open("01-rite-of-passage", 7)
	expect.call(o01.ok, "01 可装配（港口源与空军基地复查）")
	if not o01.ok:
		return
	var g01: Dictionary = o01.value
	var s01: Dictionary = g01.record.state
	expect.call(str(s01.control.get("16.28", "")) == "axis" and str(s01.control.get("23.18", "")) == "soviet",
		"01 开局控制权记账纳入空军基地格（16.28 轴心 / 23.18 苏军）")
	var sov_ports := Match._port_supply_sources(s01, "soviet", g01)
	expect.call(sov_ports.size() == 12 and sov_ports.has("48.08") and sov_ports.has("55.09") and sov_ports.has("55.03"),
		"01 苏方补给源按全套 12 港口取本方控制格（补齐 Taman/Temryuk/Anapa）")
	expect.call(Match._port_supply_sources(s01, "axis", g01).is_empty(),
		"01 轴心未控制塞瓦斯托波尔时无港口补给源")
	s01["kind"] = "playing"
	s01["date"] = "1941-10-05"
	s01.control["10.04"] = "axis"
	s01.control["10.13"] = "axis"
	var axis_ports := Match._port_supply_sources(s01, "axis", g01)
	expect.call(axis_ports.has("10.04") and axis_ports.has("10.13"),
		"01 轴心控制塞瓦斯托波尔后其控制港口成为补给源")
	var o02 := Match.open("02-tiger-by-the-tail", 7)
	expect.call(o02.ok, "02 可装配（空军基地复查）")
	if o02.ok:
		var s02: Dictionary = (o02.value as Dictionary).record.state
		expect.call(str(s02.control.get("60.06", "")) == "soviet" and str(s02.control.get("16.28", "")) == "axis",
			"02 开局控制权记账纳入未计分空军基地格（60.06 苏军 / 16.28 轴心）")
	s01["turn"] = 1
	s01["spent"] = {}
	s01.cursor = Phase.player_turn_start("axis")
	s01.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(s01)
	var mover := ""
	for raw_id: Variant in s01.units:
		var unit: Dictionary = s01.units[raw_id]
		if str(unit.get("side", "")) == "axis" and bool(unit.get("attackCapable", false)):
			mover = str(raw_id)
			break
	expect.call(mover != "", "01 可取轴心攻击能力单位验证基地攻占")
	if mover != "":
		s01.units[mover]["hex"] = "17.08"
		s01.units[mover]["location"] = {"kind": "hex", "hex": "17.08"}
		s01.units[mover]["mode"] = "move"
		var moved := Match.apply(s01, "axis", {"type": "move-ground", "unitId": mover, "target": "F18.08"}, g01)
		var captured_side := ""
		for raw_base: Variant in Match._airbase_records(s01):
			if str((raw_base as Dictionary).get("hex", "")) == "18.08":
				captured_side = str((raw_base as Dictionary).get("side", ""))
		expect.call(moved.ok and captured_side == "axis" and str(s01.control.get("18.08", "")) == "axis",
			"01 普通移动进入苏军基地 F18.08 后控制权与 airBases 归属翻为轴心")
		g01.runtime["extraSupplySources"] = {"axis": ["18.08"]}
		var pool := Match._optional_airbase_pool(s01, "axis", g01)
		var in_pool := false
		for raw_base: Variant in (pool.get("bases", []) as Array):
			if str((raw_base as Dictionary).get("hex", "")) == "18.08":
				in_pool = true
		expect.call(in_pool, "01 攻占且处于追溯补给的 F18.08 进入轴心可用基地池（不再按开局归属过滤）")


## 01 5.1 专规（Playbook p1）：Phantom Threat & Group Batov；初设表脚注与 p15–p16 Axis Order of
## Arrival：22 Inf Div 三枚带 * 单位的逐档释放骰与受击即全部释放。
static func _restricted_cases(expect: Callable) -> void:
	var opened := Match.open("01-rite-of-passage", 7)
	expect.call(opened.ok, "01 可装配（受限单位 Phantom Threat / 22 Inf Div 释放）")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	expect.call(Restricted.has_phantom(game.scenario) and Restricted.batov_turn(game.scenario) == 2 \
		and Restricted.activation_roll_turn(game.scenario) == 3 \
		and Restricted.rebuild_active_before(game.scenario) == "1941-10-05",
		"01 5.1 Phantom Threat 数据就位（Batov 第 2 回合、激活骰第 3 回合、1941-10-05 前重建即激活）")
	var flow: Dictionary = Restricted.ooa_flow(game.scenario)
	expect.call(str(flow.get("group", "")) == "22 Inf Div" \
		and (flow.get("hexes", []) as Array) == ["20.26", "24.26", "27.24"] \
		and Restricted.ooa_schedule(game.scenario).size() == 6,
		"01 22 Inf Div 释放口径：F20.26 / F24.26 / F27.24，5–19 Oct 五档释放骰 + 22 Oct 无条件释放")
	expect.call(Restricted.row_releases(Restricted.ooa_row(game.scenario, "1941-10-05"), 1) \
		and not Restricted.row_releases(Restricted.ooa_row(game.scenario, "1941-10-05"), 2) \
		and Restricted.row_releases(Restricted.ooa_row(game.scenario, "1941-10-08"), 2) \
		and not Restricted.row_releases(Restricted.ooa_row(game.scenario, "1941-10-08"), 3) \
		and Restricted.row_releases(Restricted.ooa_row(game.scenario, "1941-10-19"), 5) \
		and not Restricted.row_releases(Restricted.ooa_row(game.scenario, "1941-10-19"), 6) \
		and Restricted.row_automatic(Restricted.ooa_row(game.scenario, "1941-10-22")),
		"01 22 Inf Div 释放档：5 Oct = 1；8 Oct = 1–2；19 Oct = 1–5；22 Oct 无条件")
	expect.call(Restricted.activation_roll_full(1) and not Restricted.activation_roll_full(2) \
		and not Restricted.activation_roll_full(6),
		"01 第 3 回合激活骰口径：1 = 满 MA，2–6 = 半 MA")

	## 开局账本：156 Rifle Div 在轴心 ZOC 内即激活；其余苏军地面单位未激活；Wagon 与舰船豁免。
	var units: Dictionary = state.units
	var div156 := ""
	var perekop := ""
	var wagon_id := ""
	var ship_id := ""
	var axis_unit := ""
	var ooa_ids: Array = []
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		var ref := str(unit.get("ref", ""))
		if ref == "Sov 156 Rifle Div":
			div156 = str(raw_id)
		if ref == "Sov 1 Perekop Rgt":
			perekop = str(raw_id)
		if str(unit.get("side", "")) == "soviet" and str(unit.get("kind", "")) == "transport" and wagon_id == "":
			wagon_id = str(raw_id)
		if str(unit.get("side", "")) == "soviet" and str(unit.get("kind", "")) == "naval" and ship_id == "":
			ship_id = str(raw_id)
		if str(unit.get("side", "")) == "axis" and bool(unit.get("attackCapable", false)) \
				and unit.get("combat", false) == true and unit.get("outOfSupply", false) != true \
				and unit.get("disorganized", false) != true and str(unit.get("mode", "combat")) == "combat" \
				and axis_unit == "":
			axis_unit = str(raw_id)
		if Restricted.ooa_unit(unit):
			ooa_ids.append(str(raw_id))
	var active_at_open: Dictionary = (state.get("restricted", {}) as Dictionary).get("active", {})
	expect.call(div156 != "" and active_at_open.has(div156) \
		and Restricted.is_phantom_active(state, units[div156]) \
		and not Restricted.is_restricted(game.scenario, state, units[div156]),
		"01 开局 156 Rifle Div 在轴心 ZOC 内即刻激活")
	expect.call(perekop != "" and not Restricted.is_phantom_active(state, units[perekop]) \
		and Restricted.is_restricted(game.scenario, state, units[perekop]),
		"01 开局其余苏军地面单位未激活，受 Phantom Threat 约束")
	expect.call(wagon_id != "" and not Restricted.phantom_unit(units[wagon_id]) \
		and ship_id != "" and not Restricted.phantom_unit(units[ship_id]),
		"01 Wagon 与舰船不受 Phantom Threat 约束")
	expect.call(ooa_ids.size() == 3, "01 22 Inf Div 带 * 单位三枚受 Order of Arrival 约束")

	## 未激活苏军地面单位：不得移动、不得攻击/炮击/突袭（Soviet MOVEMENT 第 1 回合）。
	state["kind"] = "playing"
	state["turn"] = 1
	state["date"] = "1941-09-26"
	state["spent"] = {}
	state.cursor = Phase.player_turn_start("soviet")
	state.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(state)
	var p_hex := MapData.normalize_hex(str(units[perekop].get("hex", "")))
	var p_near: Array = game.map.neighbors.get(p_hex, [])
	var blocked := Match.apply(state, "soviet",
		{"type": "move-ground", "unitId": perekop, "target": str(p_near[0])}, game)
	expect.call(not blocked.ok and str(blocked.get("errorCode", "")) == "crimea:restricted-phantom" \
		and str(state.units[perekop].get("hex", "")) == p_hex,
		"01 未激活苏军地面单位不得普通移动（crimea:restricted-phantom）")
	expect.call(str(Match.plan_movement(state, "soviet", perekop, game).get("errorCode", "")) \
		== "crimea:restricted-phantom", "01 未激活苏军地面单位 plan_movement 同样拒绝")
	var sov_ctx := Match._standard_context(state, "soviet", game)
	var idle_stats: Dictionary = sov_ctx.unitStats.call(sov_ctx.state.units[perekop])
	var active_stats: Dictionary = sov_ctx.unitStats.call(sov_ctx.state.units[div156])
	expect.call(idle_stats.get("canAttack", true) == false and idle_stats.get("canBarrage", true) == false,
		"01 未激活苏军地面单位 unitStats 不可攻击也不可炮击")
	expect.call(bool(active_stats.get("canAttack", false)) == bool(units[div156].get("attackCapable", false)) \
		and bool(units[div156].get("attackCapable", false)),
		"01 已激活的 156 Rifle Div 恢复按印刷攻击能力")
	expect.call(sov_ctx.overrunRefusal.call(sov_ctx.state.units[perekop], str(p_near[0])) == true \
		and sov_ctx.overrunRefusal.call(sov_ctx.state.units[div156], str(p_near[0])) == false,
		"01 未激活苏军单位不可参与突袭，已激活单位不受阻")

	## 激活路径 ①：轴心战斗单位相邻投射 ZOC。
	var zstate: Dictionary = state.duplicate(true)
	var z_hex := str(p_near[0])
	zstate.units[axis_unit]["hex"] = z_hex
	zstate.units[axis_unit]["location"] = {"kind": "hex", "hex": z_hex}
	expect.call(not Restricted.is_phantom_active(zstate, zstate.units[perekop]),
		"01 轴心单位未邻接前苏军单位保持未激活")
	Match._restricted_refresh(zstate, game)
	expect.call(Restricted.is_phantom_active(zstate, zstate.units[perekop]) \
		and not Restricted.is_restricted(game.scenario, zstate, zstate.units[perekop]),
		"01 轴心 ZOC 内苏军地面单位即刻激活")

	## 激活路径 ②：进入 Reserve Mode 本身即激活。
	var rstate: Dictionary = state.duplicate(true)
	rstate.units[perekop]["reserve"] = true
	Match._restricted_refresh(rstate, game)
	expect.call(Restricted.is_phantom_active(rstate, rstate.units[perekop]),
		"01 苏军地面单位进预备模式即激活")

	## 激活路径 ③：受攻击 / 炮击（attacked、barraged、pending 三种在案痕迹）。
	var astate: Dictionary = state.duplicate(true)
	astate["attacked"] = {"combat:" + p_hex: true}
	Match._restricted_refresh(astate, game)
	var bstate: Dictionary = state.duplicate(true)
	bstate["barraged"] = {"1:soviet:combat:" + p_hex: true}
	Match._restricted_refresh(bstate, game)
	var qstate: Dictionary = state.duplicate(true)
	qstate["pending"] = {"kind": "barrage-losses", "target": p_hex}
	Match._restricted_refresh(qstate, game)
	expect.call(Restricted.is_phantom_active(astate, astate.units[perekop]) \
		and Restricted.is_phantom_active(bstate, bstate.units[perekop]) \
		and Restricted.is_phantom_active(qstate, qstate.units[perekop]),
		"01 苏军地面单位受攻击或炮击即激活（attacked / barraged / pending）")

	## 激活路径 ④：Group Batov 于 29 Sep 41（第 2 回合）全部激活。
	var tstate: Dictionary = state.duplicate(true)
	tstate["turn"] = 2
	tstate["date"] = "1941-09-29"
	Match._restricted_refresh(tstate, game)
	var batov_total := 0
	var batov_active := 0
	for raw_id: Variant in tstate.units:
		var unit: Dictionary = tstate.units[raw_id]
		if int(unit.get("activate_turn", 0)) == 2:
			batov_total += 1
			if Restricted.is_phantom_active(tstate, unit):
				batov_active += 1
	expect.call(batov_total == 4 and batov_active == 4,
		"01 第 2 回合 Group Batov 在场四枚全部激活（含 156 Rifle Div）")
	var batov_log := false
	for row: Variant in ((tstate.get("restricted", {}) as Dictionary).get("log", []) as Array):
		if row is Dictionary and str((row as Dictionary).get("reason", "")).contains("Group Batov"):
			batov_log = true
	expect.call(batov_log, "01 Group Batov 激活写入受限账本日志")

	## 激活路径 ⑤：敌堆「even for a moment as an enemy stack moves past」——途经格相邻即激活。
	var pass_hex := ""
	var origin_hex := ""
	for raw_n: Variant in p_near:
		for raw_far: Variant in game.map.neighbors.get(str(raw_n), []):
			if str(raw_far) != p_hex and not p_near.has(str(raw_far)):
				pass_hex = str(raw_n)
				origin_hex = str(raw_far)
				break
		if pass_hex != "":
			break
	var wstate: Dictionary = state.duplicate(true)
	expect.call(pass_hex != "" and origin_hex != "", "01 可取一条经 Perekop 邻格的过路路径")
	Match._restricted_watch_move(wstate, game, axis_unit, [origin_hex, pass_hex])
	expect.call(Restricted.is_phantom_active(wstate, wstate.units[perekop]),
		"01 轴心战斗单位途经邻格瞬间即激活苏军地面单位")
	var wmove: Dictionary = state.duplicate(true)
	wmove.units[axis_unit]["mode"] = "move"
	Match._restricted_watch_move(wmove, game, axis_unit, [origin_hex, pass_hex])
	expect.call(not Restricted.is_phantom_active(wmove, wmove.units[perekop]),
		"01 移动面的轴心单位不投射 ZOC，途经不触发激活")

	## 激活路径 ⑥：5 Oct 1941 前重建落场的单位放置即激活。
	var rb_id := "01-rite-of-passage:rebuilt:1"
	var rbst: Dictionary = state.duplicate(true)
	var rebuilt: Dictionary = rbst.units[perekop].duplicate(true)
	rebuilt["id"] = rb_id
	rebuilt["group"] = "rebuilt"
	rebuilt.erase("activate_turn")
	rebuilt.erase("restricted")
	rebuilt["hex"] = "10.04"
	rbst.units[rb_id] = rebuilt
	rbst["date"] = "1941-10-04"
	Match._restricted_refresh(rbst, game)
	var rbst_late: Dictionary = rbst.duplicate(true)
	rbst_late["date"] = "1941-10-05"
	rbst_late["restricted"]["active"].erase(rb_id)
	Match._restricted_refresh(rbst_late, game)
	expect.call(Restricted.is_phantom_active(rbst, rbst.units[rb_id]) \
		and not Restricted.is_phantom_active(rbst_late, rbst_late.units[rb_id]),
		"01 1941-10-05 前重建落场即激活，当日及以后重建仍受 Phantom Threat")

	## 第 3 回合激活骰：逐格 1 骰（1 = 满 MA，2–6 = 半 MA），骰序与 rng 一致。
	var s3: Dictionary = state.duplicate(true)
	s3["turn"] = 3
	s3["date"] = "1941-10-01"
	s3["spent"] = {}
	s3["restricted"] = Match._restricted_initial()
	s3["attacked"] = {}
	s3["barraged"] = {}
	s3["pending"] = {}
	s3.cursor = Phase.player_turn_start("soviet")
	s3.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(s3)
	s3["rng"] = Rng.create_rng_state(20261001)
	var buckets := {}
	var bases_before := {}
	for raw_id: Variant in s3.units:
		var unit: Dictionary = s3.units[raw_id]
		if not Restricted.phantom_unit(unit) or Restricted.is_phantom_active(s3, unit):
			continue
		var h := MapData.normalize_hex(str(unit.get("hex", "")))
		if h == "":
			continue
		if not buckets.has(h):
			buckets[h] = []
		(buckets[h] as Array).append(str(raw_id))
		bases_before[str(raw_id)] = float(unit.get("allowance", 0.0))
	var dice_hexes: Array = buckets.keys()
	dice_hexes.sort()
	var expected_dice: Array = []
	var rng_cursor: Variant = s3.rng
	for _i in dice_hexes.size():
		var pre_draw := Rng.roll_die(rng_cursor)
		expected_dice.append(int(pre_draw.value.value))
		rng_cursor = pre_draw.value.rng
	var rolled := Match.apply(s3, "soviet", {"type": "roll-restricted-activation"}, game)
	expect.call(rolled.ok, "01 第 3 回合苏军移动阶段可掷 Phantom Threat 激活骰 %s" % rolled.get("errorMessage", ""))
	if rolled.ok:
		var info: Dictionary = s3.restricted
		var roll_rows: Array = info.get("rolls", []) if info.get("rolls", []) is Array else []
		var half: Dictionary = info.get("halfMa", {}) if info.get("halfMa", {}) is Dictionary else {}
		var sequence_ok := roll_rows.size() == dice_hexes.size()
		var full_ok := true
		var half_ok := true
		var all_activated := true
		for i in range(roll_rows.size()):
			var row: Dictionary = roll_rows[i]
			var die := int(row.get("die", 0))
			var h := str(row.get("hex", ""))
			if sequence_ok and (h != str(dice_hexes[i]) or die != int(expected_dice[i])):
				sequence_ok = false
			for raw_mid: Variant in (row.get("unitIds", []) as Array):
				var mid := str(raw_mid)
				var member: Dictionary = s3.units[mid]
				var base := float(bases_before.get(mid, 0.0))
				if not Restricted.is_phantom_active(s3, member):
					all_activated = false
				if die == 1:
					if absf(float(member.get("allowance", 0.0)) - base) > 0.0001 or half.has(mid):
						full_ok = false
				else:
					if absf(float(member.get("allowance", 0.0)) - base * 0.5) > 0.0001 \
							or not half.has(mid) \
							or absf(float(half[mid].get("value", 0.0)) - base * 0.5) > 0.0001 \
							or absf(float(half[mid].get("base", 0.0)) - base) > 0.0001:
						half_ok = false
		expect.call(int(info.get("rollTurn", 0)) == 3 and sequence_ok,
			"01 激活骰逐格 1 骰并与 rng 骰序一致（共 %d 格）" % dice_hexes.size())
		expect.call(all_activated and full_ok and half_ok,
			"01 激活骰：1 点格保留满 MA，2–6 点格激活且本回合 allowance 折半入 halfMa")
		expect.call(str(Match.apply(s3, "soviet", {"type": "roll-restricted-activation"}, game).get("errorCode", "")) \
			== "crimea:restricted-rolled", "01 同回合不可重复掷 Phantom Threat 激活骰")

	## 骰点回合外 / 非苏军移动阶段：拒绝。
	var early: Dictionary = s3.duplicate(true)
	early["turn"] = 1
	early["date"] = "1941-09-26"
	early["restricted"] = Match._restricted_initial()
	early["spent"] = {}
	early.cursor = Phase.player_turn_start("soviet")
	early.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(early)
	expect.call(str(Match.apply(early, "soviet", {"type": "roll-restricted-activation"}, game).get("errorCode", "")) \
		== "crimea:restricted-turn", "01 非第 3 回合不掷 Phantom Threat 激活骰")
	var wrong_phase: Dictionary = s3.duplicate(true)
	wrong_phase.cursor = Phase.player_turn_start("axis")
	wrong_phase.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(wrong_phase)
	expect.call(str(Match.apply(wrong_phase, "axis", {"type": "roll-restricted-activation"}, game).get("errorCode", "")) \
		== "crimea:restricted-phase", "01 Phantom Threat 激活骰只在苏军移动阶段")

	## 第 3 回合苏军移动阶段结束：全部苏军单位正常移动与攻击；次回合半 MA 还原并清账。
	var after_move: Dictionary = s3.duplicate(true)
	Match._restricted_after_movement(after_move, "soviet", game)
	expect.call(bool((after_move.get("restricted", {}) as Dictionary).get("allActive", false)) \
		and not Restricted.is_restricted(game.scenario, after_move, after_move.units[perekop]),
		"01 第 3 回合苏军移动阶段结束后全部苏军单位正常移动与攻击")
	expect.call(not bool((state.get("restricted", {}) as Dictionary).get("allActive", false)),
		"01 第 3 回合之前的苏军移动阶段结束不解除 Phantom Threat")
	var next_turn: Dictionary = s3.duplicate(true)
	next_turn["turn"] = 4
	next_turn["date"] = "1941-10-05"
	Match._restricted_turn_start(next_turn, game)
	var halved: Dictionary = (s3.get("restricted", {}) as Dictionary).get("halfMa", {})
	var restored := bool((next_turn.restricted as Dictionary).get("halfMa", {}).is_empty())
	for raw_mid: Variant in halved:
		var mid := str(raw_mid)
		var row_b: Dictionary = halved[raw_mid]
		if absf(float(next_turn.units[mid].get("allowance", 0.0)) \
				- float(row_b.get("base", 0.0))) > 0.0001:
			restored = false
	expect.call(restored, "01 换回合撤掉激活骰半 MA，allowance 还原为骰前值")

	## 22 Inf Div：释放前不得移动/攻击；轴心增援阶段逐档掷骰；任一枚受击全部立即释放。
	var ooa_hold := str(ooa_ids[0])
	for raw_oid: Variant in ooa_ids:
		if str(state.units[raw_oid].get("attackCapable", false)):
			ooa_hold = str(raw_oid)
			break
	var axis_ctx := Match._standard_context(state, "axis", game)
	expect.call(axis_ctx.unitStats.call(axis_ctx.state.units[ooa_hold]).get("canAttack", true) == false \
		and axis_ctx.overrunRefusal.call(axis_ctx.state.units[ooa_hold], "20.26") == true,
		"01 22 Inf Div 带 * 单位释放前不可攻击、不可突袭")
	state.cursor = Phase.player_turn_start("axis")
	state.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(state)
	var ooa_hex := MapData.normalize_hex(str(state.units[ooa_hold].get("hex", "")))
	var ooa_near: Array = game.map.neighbors.get(ooa_hex, [])
	var ooa_blocked := Match.apply(state, "axis",
		{"type": "move-ground", "unitId": ooa_hold, "target": str(ooa_near[0])}, game)
	expect.call(not ooa_blocked.ok and str(ooa_blocked.get("errorCode", "")) == "crimea:restricted-ooa" \
		and str(state.units[ooa_hold].get("hex", "")) == ooa_hex,
		"01 22 Inf Div 带 * 单位释放前不得移动（crimea:restricted-ooa）")
	expect.call(str(Match.apply(state, "axis", {"type": "roll-restricted-release"}, game).get("errorCode", "")) \
		== "crimea:restricted-phase", "01 22 Inf Div 释放骰只在轴心增援阶段")
	var out_window := _reinforcement_state("01-rite-of-passage", "1941-09-26", "axis")
	expect.call(str(Match.apply(out_window.state, "axis", {"type": "roll-restricted-release"}, out_window.game).get("errorCode", "")) \
		== "crimea:restricted-window", "01 非 22 Inf Div 释放档日期不掷释放骰")

	var window_hits := 0
	var window_misses := 0
	var window_consistent := true
	var hit_reject_ok := false
	var miss_reject_ok := false
	var hit_unrestricted := false
	var rel := _reinforcement_state("01-rite-of-passage", "1941-10-05", "axis")
	if not rel.is_empty():
		var rel_seed_state: Dictionary = rel.state
		rel_seed_state["turn"] = 4
		for seed_value in range(1, 25):
			var rstate2: Dictionary = rel_seed_state.duplicate(true)
			rstate2["restricted"] = Match._restricted_initial()
			rstate2["rng"] = Rng.create_rng_state(seed_value)
			var die_draw := Rng.roll_die(rstate2.rng)
			var want_die := int(die_draw.value.value)
			var release_roll := Match.apply(rstate2, "axis", {"type": "roll-restricted-release"}, rel.game)
			if not release_roll.ok:
				window_consistent = false
				continue
			var rinfo: Dictionary = rstate2.restricted
			var got_die := int((rinfo.get("releaseRolls", {}) as Dictionary).get("1941-10-05", 0))
			var hit := bool(rinfo.get("released", false))
			if got_die != want_die or hit != (want_die == 1):
				window_consistent = false
			if hit:
				window_hits += 1
			else:
				window_misses += 1
			var again := Match.apply(rstate2, "axis", {"type": "roll-restricted-release"}, rel.game)
			if hit:
				if str(again.get("errorCode", "")) == "crimea:restricted-released":
					hit_reject_ok = true
				if not Restricted.is_restricted(rel.game.scenario, rstate2, rstate2.units[ooa_hold]):
					hit_unrestricted = true
			elif str(again.get("errorCode", "")) == "crimea:restricted-rolled":
				miss_reject_ok = true
	expect.call(window_consistent and window_hits >= 1 and window_misses >= 1,
		"01 5 Oct 档 22 Inf Div 释放骰：1 点命中全部释放、其余未命中（24 个种子覆盖两路）")
	expect.call(hit_reject_ok and hit_unrestricted and miss_reject_ok,
		"01 22 Inf Div 已释放后再掷被拒（released 后带 * 单位不再受限）；同一档释放骰不可重复掷")

	var struck: Dictionary = state.duplicate(true)
	var struck_hex := MapData.normalize_hex(str(struck.units[ooa_hold].get("hex", "")))
	struck["attacked"] = {"combat:" + struck_hex: true}
	Match._restricted_refresh(struck, game)
	expect.call(bool((struck.get("restricted", {}) as Dictionary).get("released", false)) \
		and not Restricted.is_restricted(game.scenario, struck, struck.units[ooa_hold]),
		"01 22 Inf Div 带 * 单位任一受攻击即全部立即释放")
	var struck_pending: Dictionary = state.duplicate(true)
	struck_pending["pending"] = {"kind": "barrage-losses", "target": struck_hex}
	Match._restricted_refresh(struck_pending, game)
	expect.call(bool((struck_pending.get("restricted", {}) as Dictionary).get("released", false)),
		"01 22 Inf Div 带 * 单位任一被炮击（pending 目标格）即全部立即释放")

	var auto := _reinforcement_state("01-rite-of-passage", "1941-10-22", "axis")
	if not auto.is_empty():
		auto.state["turn"] = 9
		var auto_roll := Match.apply(auto.state, "axis", {"type": "roll-restricted-release"}, auto.game)
		expect.call(auto_roll.ok and bool((auto.state.get("restricted", {}) as Dictionary).get("released", false)) \
			and not Restricted.is_restricted(auto.game.scenario, auto.state, auto.state.units[ooa_hold]),
			"01 22 Oct 档 22 Inf Div 无条件释放（不掷骰）")
	var auto_turn: Dictionary = state.duplicate(true)
	auto_turn["turn"] = 9
	auto_turn["date"] = "1941-10-22"
	Match._restricted_turn_start(auto_turn, game)
	expect.call(bool((auto_turn.get("restricted", {}) as Dictionary).get("released", false)),
		"01 回合推进到 22 Oct 时 22 Inf Div 自动释放")

	## 海运货物（19.0f）：未激活/未释放地面单位不得作为海运货物，舰船自身不受限。
	expect.call(str(Match._restricted_sealift_refusal(state, game, {"unitIds": [perekop]}).get("errorCode", "")) \
		== "crimea:restricted-phantom" \
		and Match._restricted_sealift_refusal(state, game, {"unitIds": [ship_id]}).is_empty(),
		"01 未激活苏军地面单位不得海运，舰船不受 Phantom Threat 限制")
	## 登陆艇装载 / 两栖卸载 / 滩头突击：未激活地面单位同样不得乘艇或发起突击；SP 装载不受限。
	expect.call(str(Match._restricted_sealift_refusal(state, game,
			{"type": "landing-craft-load", "craftId": ship_id, "cargoId": perekop}).get("errorCode", "")) \
		== "crimea:restricted-phantom" \
		and Match._restricted_sealift_refusal(state, game,
			{"type": "landing-craft-load", "craftId": ship_id, "cargoKind": "sp", "amount": 1.0}).is_empty(),
		"01 未激活苏军地面单位不得装登陆艇，SP 装载不受限")
	expect.call(str(Match._restricted_sealift_refusal(state, game,
			{"type": "naval-amphibious", "craftId": ship_id, "cargoIds": [perekop]}).get("errorCode", "")) \
		== "crimea:restricted-phantom" \
		and str(Match._restricted_sealift_refusal(state, game,
			{"type": "naval-beach-assault", "attackerIds": [perekop]}).get("errorCode", "")) \
		== "crimea:restricted-phantom" \
		and Match._restricted_sealift_refusal(state, game,
			{"type": "naval-beach-assault", "attackerIds": [ship_id]}).is_empty(),
		"01 未激活苏军地面单位不得两栖卸载或发起滩头突击")

	## 渡轮（§1.4a，属移动）：未激活苏军地面单位即使翻到移动面也不得渡运；已激活单位同格可正常渡运。
	var ferry_state: Dictionary = state.duplicate(true)
	ferry_state["kind"] = "playing"
	ferry_state["turn"] = 1
	ferry_state["date"] = "1941-09-26"
	ferry_state["spent"] = {}
	ferry_state.cursor = Phase.player_turn_start("soviet")
	ferry_state.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(ferry_state)
	var ferry_unit := ""
	for raw_uid: Variant in ferry_state.units:
		var ferry_row: Dictionary = ferry_state.units[raw_uid]
		if str(ferry_row.get("hex", "")) in ["45.10", "44.09"] \
				and Restricted.is_restricted(game.scenario, ferry_state, ferry_row):
			ferry_unit = str(raw_uid)
			break
	expect.call(ferry_unit != "", "01 开局有未激活苏军地面单位在刻赤渡轮端点")
	if ferry_unit != "":
		var ferry_from := str(ferry_state.units[ferry_unit].get("hex", ""))
		var ferry_flip := Match.apply(ferry_state, "soviet", {"type": "flip-mode", "unitId": ferry_unit}, game)
		var ferry_blocked := Match.apply(ferry_state, "soviet",
			{"type": "ferry-move", "unitId": ferry_unit, "to": "48.08"}, game)
		expect.call(ferry_flip.ok and str(ferry_state.units[ferry_unit].get("mode", "")) == "move" \
			and Restricted.is_restricted(game.scenario, ferry_state, ferry_state.units[ferry_unit]) \
			and not ferry_blocked.ok and str(ferry_blocked.get("errorCode", "")) == "crimea:restricted-phantom" \
			and str(ferry_state.units[ferry_unit].get("hex", "")) == ferry_from,
			"01 未激活苏军地面单位翻到移动面后不得渡轮（crimea:restricted-phantom）")
		var free_state: Dictionary = ferry_state.duplicate(true)
		free_state.units[div156]["hex"] = ferry_from
		free_state.units[div156]["location"] = {"kind": "hex", "hex": ferry_from}
		free_state.units[div156]["mode"] = "move"
		var free_ferry := Match.apply(free_state, "soviet",
			{"type": "ferry-move", "unitId": div156, "to": "48.08"}, game)
		expect.call(free_ferry.ok and str(free_state.units[div156].get("hex", "")) == "48.08",
			"01 已激活苏军地面单位同格仍可渡轮（修复不拦合法渡运）")
		var ooa_ferry_state: Dictionary = ferry_state.duplicate(true)
		ooa_ferry_state.units[ooa_hold]["hex"] = ferry_from
		ooa_ferry_state.units[ooa_hold]["location"] = {"kind": "hex", "hex": ferry_from}
		ooa_ferry_state.units[ooa_hold]["mode"] = "move"
		var ooa_ferry := Match.apply(ooa_ferry_state, "soviet",
			{"type": "ferry-move", "unitId": ooa_hold, "to": "48.08"}, game)
		expect.call(not ooa_ferry.ok and str(ooa_ferry.get("errorCode", "")) == "crimea:restricted-ooa" \
			and str(ooa_ferry_state.units[ooa_hold].get("hex", "")) == ferry_from,
			"01 22 Inf Div 未释放单位同样不得渡轮（crimea:restricted-ooa）")