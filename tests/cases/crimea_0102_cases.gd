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
const OdessaBox := preload("res://works/crimea/rules/odessa_box.gd")
const SeaCap := preload("res://works/crimea/rules/sea_cap.gd")
const SeriesProjection := preload("res://works/crimea/view/series_projection.gd")
const CrimeaUi := preload("res://works/crimea/view/match_ui.gd")
const SupplyPhase := preload("res://scripts/rules/series/supply_phase_state.gd")


## 敖德萨盒面板的最小宿主：只记录行、标题、控件与发出的动作。
class OdessaBoxHost:
	var content_root := VBoxContainer.new()
	var sent: Array = []

	func standard_controls(_view: Dictionary) -> void:
		pass

	func add_row(title: String) -> HBoxContainer:
		var row := HBoxContainer.new()
		content_root.add_child(row)
		var label := Label.new()
		label.text = title
		row.add_child(label)
		return row

	func add_options(row: Container, values: Array, _initial := "") -> OptionButton:
		var option := OptionButton.new()
		row.add_child(option)
		for value: Variant in values:
			option.add_item(str(value))
		if option.item_count > 0:
			option.select(0)
		return option

	func add_button(row: Container, title: String, apply: Callable) -> Button:
		var button := Button.new()
		button.text = title
		button.pressed.connect(apply)
		row.add_child(button)
		return button

	func send_action(action: Dictionary) -> void:
		sent.append(action)

	func row_by_title_prefix(prefix: String) -> HBoxContainer:
		for child: Node in content_root.get_children():
			if child is HBoxContainer and child.get_child_count() > 0:
				var first := child.get_child(0)
				if first is Label and (first as Label).text.begins_with(prefix):
					return child as HBoxContainer
		return null

	func row_title(row: HBoxContainer) -> String:
		var first := row.get_child(0)
		return (first as Label).text if first is Label else ""

	func options_in(row: Container) -> Array:
		var out: Array = []
		for child: Node in row.get_children():
			if child is OptionButton:
				out.append(child)
		return out

	func button_in(row: Container, title: String) -> Button:
		for child: Node in row.get_children():
			if child is Button and (child as Button).text == title:
				return child as Button
		return null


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
	_restricted_projection_cases(expect)
	_odessa_cases(expect)
	_continuation_cases(expect)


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


static func _row_by_label(rows: Array, label: String) -> Dictionary:
	for raw: Variant in rows:
		if raw is Dictionary and str((raw as Dictionary).get("label", "")) == label:
			return raw
	return {}


static func _has_action(options: Array, type: String) -> bool:
	for raw: Variant in options:
		if raw is Dictionary and (raw as Dictionary).get("action") is Dictionary \
				and str(((raw as Dictionary)["action"] as Dictionary).get("type", "")) == type:
			return true
	return false


static func _restricted_projection_cases(expect: Callable) -> void:
	## 01 §5.1 Phantom Threat / 22 Inf Div 释放：L2 投影（weather_victory 行 + 掷骰按钮）。
	var opened := Match.open("01-rite-of-passage", 7)
	expect.call(opened.ok, "01 投影（受限）：会话可打开")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var base: Dictionary = game.record.state
	var phantom_total := 0
	var phantom_active := 0
	for raw_id: Variant in (base.units as Dictionary):
		var unit: Dictionary = base.units[raw_id]
		if Restricted.phantom_unit(unit):
			phantom_total += 1
			if Restricted.is_phantom_active(base, unit):
				phantom_active += 1
	var proj: Dictionary = SeriesProjection.project({"phase": "movement", "actor": "soviet"}, base, game)
	var model: Dictionary = proj.modules.weather_victory
	expect.call(bool(model.get("enabled", false)) and model.get("weather") is Dictionary,
		"01 投影 weather_victory 模块启用并带天气/状态窗口")
	var rows: Array = model.weather.rows
	var options: Array = model.weather.options
	var restricted_row := _row_by_label(rows, "苏军受限")
	var ooa_row := _row_by_label(rows, "22 Inf Div 释放")
	expect.call(phantom_total > 0 and phantom_active >= 1 and not restricted_row.is_empty() \
		and str(restricted_row.get("value", "")) == "已激活 %d/%d · 未激活 %d" % [phantom_active, phantom_total, phantom_total - phantom_active],
		"01 投影苏军受限行：已激活 %d/%d · 未激活 %d" % [phantom_active, phantom_total, phantom_total - phantom_active])
	expect.call(not ooa_row.is_empty() and str(ooa_row.get("value", "")) == "未释放（3 枚）",
		"01 投影 22 Inf Div 释放行：开局未释放（3 枚）")
	expect.call(not _has_action(options, "roll-restricted-activation") \
		and not _has_action(options, "roll-restricted-release"),
		"01 投影第 1 回合苏军移动阶段不出现激活/释放骰按钮")

	## 第 3 回合苏军移动阶段出现激活骰按钮；掷后显示半 MA 且按钮消失。
	var s3: Dictionary = base.duplicate(true)
	s3["kind"] = "playing"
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
	var proj3: Dictionary = SeriesProjection.project({"phase": "movement", "actor": "soviet"}, s3, game)
	var options3: Array = proj3.modules.weather_victory.weather.options
	expect.call(_has_action(options3, "roll-restricted-activation") \
		and not _has_action(options3, "roll-restricted-release"),
		"01 投影第 3 回合苏军移动阶段给出激活骰按钮")
	var axis_moment: Dictionary = SeriesProjection.project({"phase": "movement", "actor": "axis"}, s3, game)
	expect.call(not _has_action(axis_moment.modules.weather_victory.weather.options, "roll-restricted-activation"),
		"01 投影第 3 回合轴心阶段不给出激活骰按钮")
	var rolled := Match.apply(s3, "soviet", {"type": "roll-restricted-activation"}, game)
	expect.call(rolled.ok, "01 投影：激活骰可掷")
	var proj3b: Dictionary = SeriesProjection.project({"phase": "movement", "actor": "soviet"}, s3, game)
	var row3b := _row_by_label(proj3b.modules.weather_victory.weather.rows, "苏军受限")
	var half_count := (s3.restricted.halfMa as Dictionary).size()
	expect.call(str(row3b.get("value", "")).contains("已激活 %d/%d" % [phantom_total, phantom_total]) \
		and half_count > 0 and str(row3b.get("value", "")).contains("半 MA %d" % half_count) \
		and not _has_action(proj3b.modules.weather_victory.weather.options, "roll-restricted-activation"),
		"01 投影激活骰后：全部激活并显示半 MA %d，激活骰按钮消失" % half_count)
	var after_move: Dictionary = s3.duplicate(true)
	Match._restricted_after_movement(after_move, "soviet", game)
	var proj_after: Dictionary = SeriesProjection.project({"phase": "combat", "actor": "soviet"}, after_move, game)
	var row_after := _row_by_label(proj_after.modules.weather_victory.weather.rows, "苏军受限")
	expect.call(str(row_after.get("value", "")).begins_with("已全部解除（%d/%d）" % [phantom_total, phantom_total]) \
		and not _has_action(proj_after.modules.weather_victory.weather.options, "roll-restricted-activation"),
		"01 投影苏军移动阶段结束后：受限行显示已全部解除且无激活骰按钮")

	## 22 Inf Div 释放：5 Oct 轴心增援阶段给出释放骰按钮；命中释放后消失；非档期/非轴心不出现。
	var rel := _reinforcement_state("01-rite-of-passage", "1941-10-05", "axis")
	if not rel.is_empty():
		rel.state["turn"] = 4
		rel.state["restricted"] = Match._restricted_initial()
		var proj_rel: Dictionary = SeriesProjection.project({"phase": "reinforcement", "actor": "axis"}, rel.state, rel.game)
		var rel_row := _row_by_label(proj_rel.modules.weather_victory.weather.rows, "22 Inf Div 释放")
		var rel_options: Array = proj_rel.modules.weather_victory.weather.options
		expect.call(str(rel_row.get("value", "")) == "未释放（3 枚）· 本回合 1D6 命中 1" \
			and _has_action(rel_options, "roll-restricted-release") \
			and not _has_action(rel_options, "roll-restricted-activation"),
			"01 投影 5 Oct 轴心增援阶段：释放行显示本回合 1D6 命中 1，并给出 22 Inf Div 释放骰按钮")
		var wrong_actor: Dictionary = SeriesProjection.project({"phase": "reinforcement", "actor": "soviet"}, rel.state, rel.game)
		expect.call(not _has_action(wrong_actor.modules.weather_victory.weather.options, "roll-restricted-release"),
			"01 投影苏军增援阶段不给出 22 Inf Div 释放骰按钮")
		var hit_state: Dictionary = {}
		for seed_value in range(1, 25):
			var candidate: Dictionary = rel.state.duplicate(true)
			candidate["rng"] = Rng.create_rng_state(seed_value)
			var draw := Rng.roll_die(candidate.rng)
			if int(draw.value.value) != 1:
				continue
			var rr := Match.apply(candidate, "axis", {"type": "roll-restricted-release"}, rel.game)
			if rr.ok:
				hit_state = candidate
				break
		if not hit_state.is_empty():
			var proj_hit: Dictionary = SeriesProjection.project({"phase": "reinforcement", "actor": "axis"}, hit_state, rel.game)
			var hit_row := _row_by_label(proj_hit.modules.weather_victory.weather.rows, "22 Inf Div 释放")
			expect.call(str(hit_row.get("value", "")) == "已释放" \
				and not _has_action(proj_hit.modules.weather_victory.weather.options, "roll-restricted-release"),
				"01 投影 22 Inf Div 命中释放后：释放行已释放、释放骰按钮消失")
		else:
			expect.call(false, "01 投影：24 个种子内找不到 1 点释放骰")
		var out_window := _reinforcement_state("01-rite-of-passage", "1941-09-26", "axis")
		if not out_window.is_empty():
			var proj_out: Dictionary = SeriesProjection.project({"phase": "reinforcement", "actor": "axis"}, out_window.state, out_window.game)
			var out_row := _row_by_label(proj_out.modules.weather_victory.weather.rows, "22 Inf Div 释放")
			expect.call(str(out_row.get("value", "")) == "未释放（3 枚）" \
				and not _has_action(proj_out.modules.weather_victory.weather.options, "roll-restricted-release"),
				"01 投影非释放档日期（9-26）不给出释放骰按钮，释放行仅显示未释放（3 枚）")
	else:
		expect.call(false, "01 投影：可构造 5 Oct 轴心增援状态")

	## 02 没有 Phantom Threat / 22 Inf Div 专规：不出现受限行与按钮。
	var opened2 := Match.open("02-tiger-by-the-tail", 7)
	if opened2.ok:
		var proj02: Dictionary = SeriesProjection.project({"phase": "movement", "actor": "soviet"},
			opened2.value.record.state, opened2.value)
		var rows02: Array = proj02.modules.weather_victory.get("weather", {}).get("rows", [])
		var opts02: Array = proj02.modules.weather_victory.get("weather", {}).get("options", [])
		expect.call(_row_by_label(rows02, "苏军受限").is_empty() \
			and _row_by_label(rows02, "22 Inf Div 释放").is_empty() \
			and not _has_action(opts02, "roll-restricted-activation") \
			and not _has_action(opts02, "roll-restricted-release"),
			"02 投影不出现 01 专属受限行与掷骰按钮")


static func _odessa_piece_id(state: Dictionary, needle: String) -> String:
	for piece: Variant in _odessa_pieces(state):
		if piece is Dictionary and str((piece as Dictionary).get("ref", "")).contains(needle):
			return str((piece as Dictionary).get("id", ""))
	return ""


static func _odessa_pieces(state: Dictionary) -> Array:
	var offmap: Variant = state.get("offMap", {})
	if not offmap is Dictionary:
		return []
	var pieces: Variant = (offmap as Dictionary).get("odessa", [])
	return pieces if pieces is Array else []


static func _odessa_box_count(state: Dictionary) -> int:
	return _odessa_pieces(state).size()


static func _odessa_playing(state: Dictionary, side: String, turn: int, date: String) -> Dictionary:
	var out: Dictionary = state.duplicate(true)
	out["kind"] = "playing"
	out["turn"] = turn
	out["date"] = date
	out["spent"] = {}
	out.cursor = Phase.player_turn_start(side)
	out.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(out)
	return out


## 逐个尝试把盒内件运去 Novorossiysk Box；本回合 Sea Cap 用尽就推进到下一回合。
static func _odessa_ship_all(state: Dictionary, game: Dictionary) -> int:
	var shipped := 0
	var guard := 0
	while _odessa_box_count(state) > 0 and guard < 64:
		guard += 1
		var moved := false
		for piece: Variant in _odessa_pieces(state):
			if not (piece is Dictionary):
				continue
			var res := Match.apply(state, "soviet", {"type": "odessa-sealift",
				"unitId": str((piece as Dictionary).get("id", "")),
				"destination": "Novorossiysk Box"}, game)
			if res.ok:
				shipped += 1
				moved = true
				break
		if not moved:
			state["turn"] = int(state.turn) + 1
			state.cursor = Phase.player_turn_start("soviet")
			state.cursor.phase = Phase.MOVEMENT
			StandardPhaseState.sync_cursor(state)
			Match._odessa_turn_start(state, game)
	return shipped


static func _odessa_cases(expect: Callable) -> void:
	## 01 §3.6c Odessa Holding Box：账本、激活、撤运、清盒、控制权与预备标志。
	var opened := Match.open("01-rite-of-passage", 7)
	expect.call(opened.ok, "01 会话可打开（Odessa 盒用例）")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var base_state: Dictionary = game.record.state
	var scenario: Dictionary = game.scenario
	expect.call(OdessaBox.has_box(scenario) and OdessaBox.box_id(scenario) == "odessa"
		and OdessaBox.trigger_row(scenario) == 21 and OdessaBox.start_turn(scenario) == 10
		and OdessaBox.start_date(scenario) == "1941-10-26" and OdessaBox.withdraw_turns(scenario) == 4
		and OdessaBox.hq_ref(scenario) == "Sov HQ Maritime Op Grp",
		"01 data.json 3.6c 参数：盒 odessa / xx21 行 / 第 10 回合 1941-10-26 / 4 个玩家回合 / 海上作战群 HQ")
	var info0: Dictionary = base_state.get("odessaBox", {})
	expect.call(not info0.is_empty() and not bool(info0.get("active", true))
		and int(info0.get("deadlineTurn", -1)) == 0 and str(info0.get("control", "")) == "soviet"
		and not bool(info0.get("reserveAvailable", true)),
		"01 开局 odessaBox 账本：未激活、控制苏军、预备标志未可用")
	var opened2 := Match.open("02-tiger-by-the-tail", 7)
	expect.call(opened2.ok and not OdessaBox.has_box(opened2.value.scenario)
		and not opened2.value.record.state.has("odessaBox"),
		"02 没有 Odessa Holding Box 专规，不建账本")

	## 1.1d 海上运力：03/04 标量、01 sea_cap_sp、05 分年代字典。
	var sc3 := SeaCap.base_values({"sea_cap_values": 1}, "1941-10-01")
	expect.call(is_equal_approx(float(sc3.soviet), 1.0) and is_equal_approx(float(sc3.axis), 0.0),
		"Sea Cap：03 标量 sea_cap_values=1 → 苏军 1 SP")
	var sc4 := SeaCap.base_values({"sea_cap_values": 2}, "1944-05-01")
	expect.call(is_equal_approx(float(sc4.soviet), 2.0) and is_equal_approx(float(sc4.axis), 0.0),
		"Sea Cap：04 标量 sea_cap_values=2 → 苏军 2 SP")
	var sc1 := SeaCap.base_values({"sea_cap_sp": 3}, "1941-09-26")
	expect.call(is_equal_approx(float(sc1.soviet), 3.0) and is_equal_approx(float(sc1.axis), 0.0),
		"Sea Cap：01 sea_cap_sp=3 → 苏军 3 SP")
	var sc5 := SeaCap.base_values({"sea_cap_values": {"soviet_1943": 2, "soviet_1944": 3, "axis": 2}}, "1944-06-01")
	expect.call(is_equal_approx(float(sc5.soviet), 3.0) and is_equal_approx(float(sc5.axis), 2.0),
		"Sea Cap：05 分年代字典（1944 苏军 3 SP / 轴心 2 SP）仍按年份取值")
	var open_cap: Dictionary = base_state.get("seaCap", {})
	expect.call(is_equal_approx(float(open_cap.get("soviet", 0.0)), 3.0)
		and is_equal_approx(float(open_cap.get("axis", 0.0)), 0.0),
		"01 开局 state.seaCap：苏军 3 SP、轴心 0 SP")

	var id157 := _odessa_piece_id(base_state, "157 Rifle")
	var id95 := _odessa_piece_id(base_state, "95 Rifle")
	var id81 := _odessa_piece_id(base_state, "81 Tk")
	var id265 := _odessa_piece_id(base_state, "265 Arty")
	var id421 := _odessa_piece_id(base_state, "421 Rifle")
	var idBde := _odessa_piece_id(base_state, "Odessa Rifle Bde")
	var idHq := _odessa_piece_id(base_state, "HQ Maritime Op Grp")
	var id25 := _odessa_piece_id(base_state, "25 Rifle")
	expect.call(_odessa_box_count(base_state) == 8 and not id157.is_empty() and not id95.is_empty()
		and not id81.is_empty() and not id265.is_empty() and not id421.is_empty() and not idBde.is_empty()
		and not idHq.is_empty() and not id25.is_empty(),
		"01 Odessa 盒内 8 件可定位（157/95/81 Tk/265 Arty/421/Odessa Bde/HQ/25）")

	## 未激活：普通件被拒；带 boxRelease 的 157 步兵师 10-05 起仍可运出（OOA）。
	var s1 := _odessa_playing(base_state, "soviet", 1, "1941-09-26")
	var refused_inactive := Match.apply(s1, "soviet",
		{"type": "odessa-sealift", "unitId": id95, "destination": "10.04"}, game)
	expect.call(not refused_inactive.ok and str(refused_inactive.get("errorCode", "")) == "crimea:odessa-inactive" \
		and _odessa_box_count(s1) == 8 and not s1.has("sealiftUsed"),
		"01 未激活时普通件在盒内被拒（crimea:odessa-inactive），盒与 Sea Cap 账本不变")
	for piece: Variant in _odessa_pieces(s1):
		if piece is Dictionary and str((piece as Dictionary).get("id", "")) == id157:
			(piece as Dictionary)["boxRelease"] = true
	var rel := Match.apply(s1, "soviet",
		{"type": "odessa-sealift", "unitId": id157, "destination": "10.04"}, game)
	expect.call(rel.ok and is_equal_approx(float(rel.value.get("cost", 0.0)), 1.0) \
		and _odessa_box_count(s1) == 7 and s1.units.has(id157) \
		and str(s1.units[id157].get("hex", "")) == "10.04" and str(s1.units[id157].get("mode", "")) == "move" \
		and s1.units[id157].has("navalMovedPhase") and (s1.get("spent", {}) as Dictionary).has(id157) \
		and is_equal_approx(float((s1.get("sealiftUsed", {}) as Dictionary).get("1|movement|soviet", 0.0)), 1.0) \
		and (s1.get("portLedgers", {}) as Dictionary).has("1|movement|10.04"),
		"01 未激活时带 boxRelease 的 157 步兵师仍可运出至 F10.04（1 SP，落盘 hex/模式/已动/港台账）")

	## 阶段与阵营限制。
	var combat := s1.duplicate(true)
	combat.cursor.phase = Phase.COMBAT
	StandardPhaseState.sync_cursor(combat)
	var refused_phase := Match.apply(combat, "soviet",
		{"type": "odessa-sealift", "unitId": id25, "destination": "10.04"}, game)
	expect.call(not refused_phase.ok and str(refused_phase.get("errorCode", "")) == "crimea:odessa-phase",
		"01 非移动阶段不能撤运（crimea:odessa-phase）")
	var axis_turn := _odessa_playing(base_state, "axis", 2, "1941-09-29")
	var refused_axis := Match.apply(axis_turn, "axis",
		{"type": "odessa-sealift", "unitId": id25, "destination": "10.04"}, game)
	expect.call(not refused_axis.ok and str(refused_axis.get("errorCode", "")) == "crimea:odessa-phase",
		"01 轴心方不能执行敖德萨撤运（crimea:odessa-phase）")

	## 第 10 回合（1941-10-26）印刷撤运起点自动激活。
	var s10 := _odessa_playing(base_state, "soviet", 10, "1941-10-26")
	Match._odessa_turn_start(s10, game)
	var info10: Dictionary = s10.odessaBox
	expect.call(bool(info10.active) and int(info10.activatedTurn) == 10 and int(info10.deadlineTurn) == 13 \
		and str(info10.activatedDate) == "1941-10-26" and str(info10.reason).contains("第 10 回合"),
		"01 第 10 回合（1941-10-26）回合开始自动激活撤运，截止第 13 回合（4 个苏军玩家回合）")
	expect.call(Match.apply(s10, "soviet", {"type": "odessa-sealift", "unitId": "no-such-unit",
			"destination": "10.04"}, game).get("errorCode", "") == "crimea:odessa-unit" \
		and Match.apply(s10, "soviet", {"type": "odessa-sealift", "unitId": id25,
			"destination": "16.20"}, game).get("errorCode", "") == "crimea:odessa-port" \
		and Match.apply(s10, "soviet", {"type": "odessa-sealift", "unitId": id25,
			"destination": ""}, game).get("errorCode", "") == "crimea:odessa-destination",
		"01 撤运拒绝码：盒内无此单位 odessa-unit、到达格非苏军港 odessa-port、无目的地 odessa-destination")

	## 第 10 回合各件 Sea Cap 当量（4.6/4.7：RE × 步行 MA1–6 减半）：157=1、95=1、81 Tk=0.5、Odessa Bde=0.5。
	var ship157 := Match.apply(s10, "soviet",
		{"type": "odessa-sealift", "unitId": id157, "destination": "Novorossiysk Box"}, game)
	expect.call(ship157.ok and is_equal_approx(float(ship157.value.get("cost", 0.0)), 1.0) \
		and str(ship157.value.get("destination", "")) == "box:novorossiysk" \
		and _odessa_box_count(s10) == 7 and not (s10.get("portLedgers", {}) as Dictionary).has("10|movement|10.04"),
		"01 第 10 回合 157 步兵师运至 Novorossiysk Box：1 SP、不写到达港台账")
	var boxed157 := false
	for piece: Variant in ((s10.get("offMap", {}) as Dictionary).get("novorossiysk", []) as Array):
		if piece is Dictionary and str((piece as Dictionary).get("id", "")) == id157 \
				and bool((piece as Dictionary).get("sealifted", false)) == true:
			boxed157 = true
	expect.call(boxed157, "01 运至 Novorossiysk Box 的单位带 sealifted 入新罗西斯克盒")
	var ship95 := Match.apply(s10, "soviet",
		{"type": "odessa-sealift", "unitId": id95, "destination": "10.04"}, game)
	var ship81 := Match.apply(s10, "soviet",
		{"type": "odessa-sealift", "unitId": id81, "destination": "10.04"}, game)
	var shipBde := Match.apply(s10, "soviet",
		{"type": "odessa-sealift", "unitId": idBde, "destination": "Novorossiysk Box"}, game)
	expect.call(ship95.ok and is_equal_approx(float(ship95.value.get("cost", 0.0)), 1.0) \
		and ship81.ok and is_equal_approx(float(ship81.value.get("cost", 0.0)), 0.5) \
		and shipBde.ok and is_equal_approx(float(shipBde.value.get("cost", 0.0)), 0.5),
		"01 第 10 回合海运当量：95=1 SP、81 战车营=0.5 RE、敖德萨步兵旅=0.5（步行 MA4 减半）")
	expect.call(is_equal_approx(float((s10.get("sealiftUsed", {}) as Dictionary).get("10|movement|soviet", 0.0)), 3.0),
		"01 第 10 回合 Sea Cap 已用满 3 SP")
	var over_cap := Match.apply(s10, "soviet",
		{"type": "odessa-sealift", "unitId": id421, "destination": "10.04"}, game)
	expect.call(not over_cap.ok and str(over_cap.get("errorCode", "")) == "naval:19.0f-E" \
		and _odessa_box_count(s10) == 4 and not s10.units.has(id421) \
		and is_equal_approx(float((s10.get("sealiftUsed", {}) as Dictionary).get("10|movement|soviet", 0.0)), 3.0),
		"01 本阶段 Sea Cap 用尽后再运被拒（naval:19.0f-E），单位留盒、账本不变")

	## HQ 移出盒：下回合起预备标志可用。
	var s_hq := _odessa_playing(base_state, "soviet", 10, "1941-10-26")
	Match._odessa_turn_start(s_hq, game)
	var hq_ship := Match.apply(s_hq, "soviet",
		{"type": "odessa-sealift", "unitId": idHq, "destination": "10.04"}, game)
	expect.call(hq_ship.ok and int(s_hq.odessaBox.hqLeftTurn) == 10 and int(s_hq.odessaBox.reserveTurn) == 11 \
		and not bool(s_hq.odessaBox.reserveAvailable),
		"01 海上作战群 HQ 移出盒：当回合记录、下回合（第 11 回合）才解锁预备标志")
	s_hq["turn"] = 11
	s_hq["date"] = "1941-10-29"
	s_hq["cursor"] = Phase.player_turn_start("soviet")
	s_hq.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(s_hq)
	Match._odessa_turn_start(s_hq, game)
	expect.call(bool(s_hq.odessaBox.reserveAvailable), "01 第 11 回合回合开始：盒内预备标志对苏军可用")

	## 第 4 个苏军玩家回合后（第 14 回合开始）余部入死亡堆；盒清空下回合控制权转轴心。
	var s_purge := _odessa_playing(base_state, "soviet", 10, "1941-10-26")
	Match._odessa_turn_start(s_purge, game)
	var dead_before := (s_purge.get("deadPile", []) as Array).size()
	s_purge["turn"] = 13
	s_purge["date"] = "1941-11-19"
	Match._odessa_turn_start(s_purge, game)
	expect.call(not bool(s_purge.odessaBox.purged) and _odessa_box_count(s_purge) == 8,
		"01 第 4 个苏军玩家回合内（第 13 回合）盒仍开放")
	s_purge["turn"] = 14
	s_purge["date"] = "1941-11-22"
	Match._odessa_turn_start(s_purge, game)
	var dead_after: Array = s_purge.get("deadPile", [])
	var purged_dead := 0
	for item: Variant in dead_after:
		if item is Dictionary and bool((item as Dictionary).get("destroyedByOdessaDeadline", false)):
			purged_dead += 1
	expect.call(bool(s_purge.odessaBox.purged) and int(s_purge.odessaBox.purgedTurn) == 14 \
		and int(s_purge.odessaBox.emptyTurn) == 14 and str(s_purge.odessaBox.control) == "soviet" \
		and _odessa_box_count(s_purge) == 0 and dead_after.size() == dead_before + 8 and purged_dead == 8,
		"01 第 14 回合开始：盒内余部 8 枚入死亡堆（destroyedByOdessaDeadline），控制权当回合仍属苏军")
	s_purge["turn"] = 15
	s_purge["date"] = "1941-11-26"
	Match._odessa_turn_start(s_purge, game)
	expect.call(str(s_purge.odessaBox.control) == "axis" and int(s_purge.odessaBox.controlTurn) == 15,
		"01 盒清空的下个回合（第 15 回合）控制权转交轴心国")

	## 分批运完全部 8 枚：盒清空记账、下回合控制权转轴心。
	var s_empty := _odessa_playing(base_state, "soviet", 10, "1941-10-26")
	Match._odessa_turn_start(s_empty, game)
	var shipped := _odessa_ship_all(s_empty, game)
	var empty_turn := int(s_empty.odessaBox.emptyTurn)
	expect.call(shipped == 8 and _odessa_box_count(s_empty) == 0 and empty_turn >= 10 \
		and str(s_empty.odessaBox.control) == "soviet" and not bool(s_empty.odessaBox.purged),
		"01 逐回合经 Sea Cap 运完全部 8 枚：盒清空记账，控制权当回合仍归苏军")
	s_empty["turn"] = empty_turn + 1
	s_empty["cursor"] = Phase.player_turn_start("soviet")
	s_empty.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(s_empty)
	Match._odessa_turn_start(s_empty, game)
	expect.call(str(s_empty.odessaBox.control) == "axis" and int(s_empty.odessaBox.controlTurn) == empty_turn + 1,
		"01 盒清空的下个回合控制权转交轴心国（撤运清盒路径）")

	## xx21 行以南的轴心地面单位当回合激活；行北或苏军单位不触发。
	var trace := _odessa_playing(base_state, "axis", 2, "1941-09-29")
	var axis_unit := ""
	var trace_ids: Array = (trace.units as Dictionary).keys()
	trace_ids.sort()
	for raw_id: Variant in trace_ids:
		var row: Dictionary = trace.units[raw_id]
		if str(row.get("side", "")) == "axis" and bool(row.get("combat", false)) \
				and str(row.get("navalKind", "")) == "" and str(row.get("kind", "")) != "naval":
			axis_unit = str(raw_id)
			break
	var clear_unit := ""
	for raw_id: Variant in (trace.units as Dictionary).keys():
		var rowc: Dictionary = trace.units[raw_id]
		if str(rowc.get("side", "")) == "soviet" and bool(rowc.get("combat", false)):
			clear_unit = str(raw_id)
			break
	expect.call(axis_unit != "" and clear_unit != "", "01 测试辅助：盘面可取轴心/苏军地面单位")
	if axis_unit != "" and clear_unit != "":
		trace.units[axis_unit]["hex"] = "16.25"
		trace.units[axis_unit]["location"] = {"kind": "hex", "hex": "16.25"}
		trace.units[clear_unit]["hex"] = "16.20"
		trace.units[clear_unit]["location"] = {"kind": "hex", "hex": "16.20"}
		Match._odessa_refresh(trace, game)
		expect.call(not bool(trace.odessaBox.active),
			"01 轴心单位在 xx21 行以北（F16.25）且苏军单位在行南：不激活敖德萨盒")
		trace.units[axis_unit]["hex"] = "16.20"
		trace.units[axis_unit]["location"] = {"kind": "hex", "hex": "16.20"}
		Match._odessa_refresh(trace, game)
		expect.call(bool(trace.odessaBox.active) and int(trace.odessaBox.activatedTurn) == 2 \
			and int(trace.odessaBox.deadlineTurn) == 5 and str(trace.odessaBox.reason).contains("16.20"),
			"01 轴心地面单位进入 F16.20（xx21 行以南）当回合激活，截止第 5 回合（4 个苏军玩家回合）")

	## 投影：开局未激活 / HQ 移出后第 11 回合。
	var proj0: Dictionary = SeriesProjection.project({}, base_state, game)
	var odessa0 := {}
	for raw_entry: Variant in (proj0.modules.crossing.entries as Array):
		if raw_entry is Dictionary and str((raw_entry as Dictionary).get("id", "")) == "odessa-box":
			odessa0 = raw_entry
	var air_subtitle := ""
	for raw_box: Variant in (proj0.modules.offmap_air.boxes as Array):
		if raw_box is Dictionary and str((raw_box as Dictionary).get("id", "")) == "odessa":
			air_subtitle = str((raw_box as Dictionary).get("subtitle", ""))
	var soviet_rb0 := {}
	for raw_box: Variant in (proj0.modules.reserve_box.boxes as Array):
		if raw_box is Dictionary and str((raw_box as Dictionary).get("id", "")) == "soviet":
			soviet_rb0 = raw_box
	expect.call(str(odessa0.get("state", "")) == "未激活" and str(odessa0.get("detail", "")).contains("盒内 8") \
		and air_subtitle.contains("未激活") and str(soviet_rb0.get("countText", "")) == "0/1" \
		and str(soviet_rb0.get("subtitle", "")) == "敖德萨盒 · 未可用",
		"01 开局投影：crossing odessa-box 未激活、offmap_air 副标题未激活、苏军预备标记 0/1 未可用")
	var proj1: Dictionary = SeriesProjection.project({}, s_hq, game)
	var odessa1 := {}
	for raw_entry: Variant in (proj1.modules.crossing.entries as Array):
		if raw_entry is Dictionary and str((raw_entry as Dictionary).get("id", "")) == "odessa-box":
			odessa1 = raw_entry
	var soviet_rb1 := {}
	for raw_box: Variant in (proj1.modules.reserve_box.boxes as Array):
		if raw_box is Dictionary and str((raw_box as Dictionary).get("id", "")) == "soviet":
			soviet_rb1 = raw_box
	expect.call(str(odessa1.get("state", "")) == "撤离 第2/4回合" \
		and str(odessa1.get("detail", "")).contains("盒内 7") \
		and str(odessa1.get("detail", "")).contains("已运出 1") \
		and str(odessa1.get("detail", "")).contains("预备标志 可用") \
		and str(soviet_rb1.get("countText", "")) == "1/1" \
		and str(soviet_rb1.get("subtitle", "")) == "敖德萨盒 · 可用",
		"01 第 11 回合投影：odessa-box 撤离第 2/4 回合、盒内 7、已运出 1、预备标志可用、苏军预备标记 1/1")

	## 对局面板（苏军移动阶段）：状态行 + 可运出单位/目的地 + 运出按钮；轴心阶段不出现。
	var ui_state: Dictionary = s_hq.duplicate(true)
	var host := OdessaBoxHost.new()
	CrimeaUi.fill(host, {"phase": "movement", "actor": "soviet", "state": ui_state, "standardOptions": {}})
	var odessa_row := host.row_by_title_prefix("敖德萨盒")
	expect.call(odessa_row != null, "01 对局面板：苏军移动阶段出现敖德萨盒行")
	if odessa_row != null:
		var options: Array = host.options_in(odessa_row)
		var evac_button := host.button_in(odessa_row, "运出")
		expect.call(host.row_title(odessa_row).contains("撤离 第2/4回合") and options.size() == 2 \
			and evac_button != null,
			"01 对局面板：敖德萨盒行显示撤离第 2/4 回合、单位与目的地下拉 + 运出按钮")
		if options.size() == 2 and evac_button != null:
			var unit_pick: OptionButton = options[0]
			var dest_pick: OptionButton = options[1]
			expect.call(unit_pick.item_count == 7 and dest_pick.item_count == 13 \
				and dest_pick.get_item_text(dest_pick.item_count - 1) == "Novorossiysk Box",
				"01 敖德萨盒下拉：7 枚可运出单位、12 个苏军港 + Novorossiysk Box")
			dest_pick.select(dest_pick.item_count - 1)
			evac_button.pressed.emit()
			expect.call(host.sent.size() == 1 and str(host.sent[0].get("type", "")) == "odessa-sealift" \
				and str(host.sent[0].get("destination", "")) == "Novorossiysk Box" \
				and str(host.sent[0].get("unitId", "")) != "",
				"01 敖德萨盒运出按钮发送 odessa-sealift（unitId + destination）")
	var axis_host := OdessaBoxHost.new()
	CrimeaUi.fill(axis_host, {"phase": "movement", "actor": "axis", "state": ui_state, "standardOptions": {}})
	expect.call(axis_host.row_by_title_prefix("敖德萨盒") == null,
		"01 轴心移动阶段不显示敖德萨盒撤运行")


static func _continuation_at(state: Dictionary, turn: int, date: String,
		phasing: String, phase: String) -> Dictionary:
	var out: Dictionary = state.duplicate(true)
	out["kind"] = "playing"
	out["turn"] = turn
	out["date"] = date
	out["outcome"] = ""
	out["spent"] = {}
	out["pending"] = {}
	out.cursor = Phase.player_turn_start(phasing)
	out.cursor.phase = phase
	out.cursor["turn"] = turn
	StandardPhaseState.sync_cursor(out)
	return out


static func _continuation_cases(expect: Callable) -> void:
	## 01 §5.1 Optional Play Continuation：开局约定、22 Dec 宣布与秘密骰、塔曼兵力、5.2 胜负、Massive Assault。
	var session_result := Session.open("crimea", "01-rite-of-passage", 7)
	expect.call(session_result.ok, "01 续玩：会话可打开")
	if not session_result.ok:
		return
	var session: RefCounted = session_result.value
	var setup_state: Dictionary = session.view().state
	expect.call(setup_state.has("continuation") and not bool(setup_state.continuation.enabled) \
		and not bool(setup_state.continuation.announced) \
		and not bool(setup_state.continuation.forcePlaced),
		"01 开局 state.continuation 初始账本：未同意、未宣布、未放置")
	var proj_setup: Dictionary = SeriesProjection.project({"phase": "setup", "actor": "soviet"},
		setup_state, session._game)
	var setup_wv: Dictionary = proj_setup.modules.weather_victory
	var setup_rows: Array = setup_wv.weather.rows
	var setup_opts: Array = setup_wv.weather.options
	expect.call(str(_row_by_label(setup_rows, "续玩").get("value", "")) == "未同意" \
		and _has_action(setup_opts, "continuation-agree") \
		and int(proj_setup.common.footer.turns) == 28 \
		and str(proj_setup.common.footer.end) == "1941-12-26",
		"01 开局投影：续玩行未同意 + 同意续玩按钮，页脚 28 回合 / 1941-12-26")

	## 开局双方同意开关由会话直接收发。
	var sent_agree := _send(session, {"type": "continuation-agree", "enabled": true})
	expect.call(sent_agree.ok and bool(session.view().state.continuation.enabled),
		"01 开局会话动作 continuation-agree：同意续玩写入账本")
	var proj_agreed_setup: Dictionary = SeriesProjection.project({"phase": "setup", "actor": "soviet"},
		session.view().state, session._game)
	expect.call(str(_row_by_label(proj_agreed_setup.modules.weather_victory.weather.rows, "续玩").get("value", ""))
		== "已同意（22 Dec 宣布）",
		"01 开局投影：同意后显示「已同意（22 Dec 宣布）」")
	expect.call(_finish_setup(session) and str(session.view().state.kind) == "playing",
		"01 续玩：初设完成进入 playing")
	if str(session.view().state.kind) != "playing":
		return
	var game: Dictionary = session._game
	var playing: Dictionary = session._record.state
	expect.call(bool(playing.continuation.enabled) and not bool(playing.continuation.announced),
		"01 续玩约定跨初设保留到 playing 回合")
	var cfg: Dictionary = game.scenario.get("continuation", {})
	var data: Dictionary = game.scenario
	var force: Dictionary = cfg.get("force", {}) if cfg.get("force") is Dictionary else {}
	var schedule: Dictionary = cfg.get("roll_schedule", {}) if cfg.get("roll_schedule") is Dictionary else {}
	var ok_cfg := int(cfg.get("announce_turn", 0)) == 27 \
		and str(cfg.get("announce_date", "")) == "1941-12-22" \
		and str(cfg.get("end_date", "")) == "1942-03-01" \
		and int(cfg.get("total_turns", 0)) == 47 \
		and int(schedule.get("1", 0)) == 27 and int(schedule.get("2", 0)) == 27 \
		and int(schedule.get("3", 0)) == 28 and int(schedule.get("4", 0)) == 28 \
		and int(schedule.get("5", 0)) == 29 and int(schedule.get("6", 0)) == 29 \
		and (cfg.get("turnDates", []) as Array).size() == 19 \
		and str((cfg.get("turnDates", []) as Array)[0]) == "1941-12-29" \
		and str((cfg.get("turnDates", []) as Array)[18]) == "1942-03-01" \
		and (force.get("ground", []) as Array).size() == 23 \
		and (force.get("aircraft", []) as Array).size() == 6 \
		and int((force.get("wagons", {}) as Dictionary).get("count", 0)) == 2 \
		and int(force.get("reserve_markers", 0)) == 1 \
		and int((force.get("airbase", {}) as Dictionary).get("level", 0)) == 2 \
		and str((force.get("airbase", {}) as Dictionary).get("hex", "")) == "48.08"
	expect.call(ok_cfg, "01 data.json continuation 配置：22 Dec 宣布 / 骰表 27-27-28-28-29-29 / 19 个续玩日期 / 23 地面 + 6 飞机 + 2 Wagon + 1 Reserve + F48.08 Level-2 基地")
	var cont_obj: Dictionary = cfg.get("objectives", {})
	var cont_ports: Array = (cont_obj.get("vpSources", []) as Array).filter(
		func(s: Variant) -> bool: return s is Dictionary and str((s as Dictionary).get("type", "")) == "port")
	var cont_fort: Array = (cont_obj.get("vpSources", []) as Array).filter(
		func(s: Variant) -> bool: return s is Dictionary and str((s as Dictionary).get("type", "")) == "fort")
	var fort_entry: Dictionary = cont_fort[0] if cont_fort.size() == 1 else {}
	expect.call(cont_ports.size() == 12 and int((cont_obj.get("terminal", {}) as Dictionary).get("turn", 0)) == 47 \
		and int(fort_entry.get("points", 0)) == 1 \
		and (fort_entry.get("eligible_hexes", []) as Array).size() == 5 \
		and not (fort_entry.get("eligible_hexes", []) as Array).has("F11.05") \
		and not (fort_entry.get("eligible_hexes", []) as Array).has("F10.03"),
		"01 continuation 5.2 胜负：12 港 / 第 47 回合终局 / Hedgehog 1 分且只计 01 的 5 个工事格")

	## 开局后续（第 1 回合）仍可改约定；第 2 回合起与宣布后拒绝。
	var early := _continuation_at(playing, 1, "1941-09-26", "soviet", Phase.REINFORCEMENT)
	var toggle_ok := Match.apply(early, "axis", {"type": "continuation-agree", "enabled": false}, game)
	var late := _continuation_at(playing, 2, "1941-10-05", "soviet", Phase.MOVEMENT)
	var late_res := Match.apply(late, "soviet", {"type": "continuation-agree", "enabled": true}, game)
	expect.call(toggle_ok.ok and not bool(early.continuation.enabled) \
		and not late_res.ok and str(late_res.get("errorCode", "")) == "crimea:continuation-agree-window",
		"01 续玩约定：第 1 回合内可取消，第 2 回合起拒绝（crimea:continuation-agree-window）")

	## 宣布窗口：未同意 / 错误回合 / 苏军移动阶段拒绝；轴心阶段与苏军整备/增援阶段可宣布。
	var not_agreed := _continuation_at(playing, 27, "1941-12-22", "axis", Phase.MOVEMENT)
	not_agreed.continuation["enabled"] = false
	var r_not_agreed := Match.apply(not_agreed, "axis", {"type": "announce-continuation"}, game)
	var wrong_turn := _continuation_at(playing, 26, "1941-12-19", "axis", Phase.MOVEMENT)
	var r_wrong_turn := Match.apply(wrong_turn, "axis", {"type": "announce-continuation"}, game)
	var sov_mov := _continuation_at(playing, 27, "1941-12-22", "soviet", Phase.MOVEMENT)
	var r_sov_mov := Match.apply(sov_mov, "soviet", {"type": "announce-continuation"}, game)
	expect.call(not r_not_agreed.ok and str(r_not_agreed.get("errorCode", "")) == "crimea:continuation-not-agreed" \
		and not r_wrong_turn.ok and str(r_wrong_turn.get("errorCode", "")) == "crimea:continuation-turn" \
		and not r_sov_mov.ok and str(r_sov_mov.get("errorCode", "")) == "crimea:continuation-window",
		"01 宣布续玩拒绝口径：未同意 / 非 22 Dec / 苏军增援阶段之后（continuation-not-agreed / -turn / -window）")
	var proj_announce_axis: Dictionary = SeriesProjection.project({"phase": "movement", "actor": "axis"},
		_continuation_at(playing, 27, "1941-12-22", "axis", Phase.MOVEMENT), game)
	var proj_announce_sov_mov: Dictionary = SeriesProjection.project({"phase": "movement", "actor": "soviet"},
		sov_mov, game)
	var proj_announce_sov_refit: Dictionary = SeriesProjection.project({"phase": "aircraft-refit", "actor": "soviet"},
		_continuation_at(playing, 27, "1941-12-22", "soviet", Phase.AIRCRAFT_REFIT), game)
	expect.call(_has_action(proj_announce_axis.modules.weather_victory.weather.options, "announce-continuation") \
		and not _has_action(proj_announce_sov_mov.modules.weather_victory.weather.options, "announce-continuation") \
		and _has_action(proj_announce_sov_refit.modules.weather_victory.weather.options, "announce-continuation"),
		"01 第 27 回合投影：轴心任意阶段与苏军整备阶段出现宣布续玩，苏军移动阶段不出现")
	var proj_announce_axis_react: Dictionary = SeriesProjection.project({"phase": "reaction", "actor": "soviet"},
		_continuation_at(playing, 27, "1941-12-22", "axis", Phase.REACTION), game)
	var proj_announce_sov_react: Dictionary = SeriesProjection.project({"phase": "reaction", "actor": "axis"},
		_continuation_at(playing, 27, "1941-12-22", "soviet", Phase.REACTION), game)
	expect.call(_has_action(proj_announce_axis_react.modules.weather_victory.weather.options, "announce-continuation") \
		and not _has_action(proj_announce_sov_react.modules.weather_victory.weather.options, "announce-continuation"),
		"01 第 27 回合 Reaction 投影与运行层同按阶段方判定：轴心阶段方出现宣布续玩，苏军阶段方不出现")
	var sov_rf := _continuation_at(playing, 27, "1941-12-22", "soviet", Phase.REINFORCEMENT)
	var announced_res := Match.apply(sov_rf, "soviet", {"type": "announce-continuation"}, game)
	var die := int(sov_rf.continuation.get("tamanRoll", 0))
	expect.call(announced_res.ok and bool(sov_rf.continuation.announced) \
		and int(sov_rf.continuation.announcedTurn) == 27 \
		and str(sov_rf.continuation.announcedDate) == "1941-12-22" \
		and die >= 1 and die <= 6 and int(sov_rf.continuation.tamanTurn) == int(schedule.get(str(die), 0)) \
		and not bool(sov_rf.continuation.forcePlaced),
		"01 宣布续玩（苏军增援阶段）：秘密 1D6 入库并按骰表得塔曼到达回合")
	var axis_ann := _continuation_at(playing, 27, "1941-12-22", "axis", Phase.CLEANUP)
	var axis_ann_res := Match.apply(axis_ann, "soviet", {"type": "announce-continuation"}, game)
	expect.call(axis_ann_res.ok and bool(axis_ann.continuation.announced),
		"01 宣布续玩：轴心第 27 回合任意阶段可由任一玩家宣布")
	var again := Match.apply(sov_rf, "soviet", {"type": "announce-continuation"}, game)
	expect.call(not again.ok and str(again.get("errorCode", "")) == "crimea:continuation-announced",
		"01 续玩不可重复宣布（crimea:continuation-announced）")

	## 续玩回合与日期切换 + 5.2 胜负切换。
	expect.call(int(Match._scenario_total_turns(playing, game)) == 28 \
		and (Match._scenario_turn_dates(playing, game) as Array).size() == 28 \
		and int(Match._scenario_total_turns(sov_rf, game)) == 47 \
		and (Match._scenario_turn_dates(sov_rf, game) as Array).size() == 47 \
		and str((Match._scenario_turn_dates(sov_rf, game) as Array)[46]) == "1942-03-01",
		"01 续玩宣布后回合总数 28→47、日期表 28→47（第 47 回合 1942-03-01）")
	var s_vp: Dictionary = _continuation_at(playing, 30, "1942-01-05", "soviet", Phase.MOVEMENT)
	s_vp.continuation["announced"] = true
	var control: Dictionary = s_vp.control
	for raw_port: Variant in cont_ports:
		var desc := str((raw_port as Dictionary).get("desc", ""))
		var open := desc.find("(")
		var close := desc.find(")", open + 1)
		if open >= 0 and close > open:
			control[MapData.normalize_hex(desc.substr(open + 1, close - open - 1))] = "soviet"
	for raw_hex: Variant in ["11.03", "11.04", "11.06", "12.04"]:
		control[str(raw_hex)] = "axis"
	s_vp["control"] = control
	var ledger52: Dictionary = Victory.vp_ledger(s_vp, game)
	var ledger51_state: Dictionary = s_vp.duplicate(true)
	ledger51_state.continuation["announced"] = false
	var ledger51: Dictionary = Victory.vp_ledger(ledger51_state, game)
	expect.call(int(ledger52.soviet) == 20 and int(ledger52.axis) == 4 \
		and int(ledger51.soviet) == 17 and int(ledger51.axis) == 16,
		"01 5.2 胜负台账（续玩）：12 港苏军 20 VP（含 Taman/Temryuk/Anapa）+ 轴心 4 个 Hedgehog 4 VP；未续玩仍按 5.1 为 9 港 17 / 每个 4 分即 16")
	var verdict52 := Victory.evaluate(s_vp, game, Match._victory_context(s_vp, game))
	expect.call(str(verdict52.get("winner", "")) == "soviet" and not verdict52.is_empty(),
		"01 5.2 Victory.evaluate：苏军 20 对轴心 4 判苏军胜")

	## 塔曼兵力放置：阶段/到达回合/落点校验，未放置时增援阶段不能收口。
	var s_place: Dictionary = sov_rf.duplicate(true)
	s_place.continuation["tamanTurn"] = 27
	s_place.continuation["tamanRoll"] = 1
	var early_state: Dictionary = s_place.duplicate(true)
	early_state.continuation["tamanTurn"] = 28
	var r_early := Match.apply(early_state, "soviet", {"type": "place-continuation-force"}, game)
	var mov_state: Dictionary = s_place.duplicate(true)
	mov_state.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(mov_state)
	var r_phase := Match.apply(mov_state, "soviet", {"type": "place-continuation-force"}, game)
	var r_gate := Match.apply(s_place, "soviet", {"type": "complete-phase"}, game)
	expect.call(not r_early.ok and str(r_early.get("errorCode", "")) == "crimea:continuation-force-early" \
		and not r_phase.ok and str(r_phase.get("errorCode", "")) == "crimea:continuation-force-phase" \
		and not r_gate.ok and str(r_gate.get("errorCode", "")) == "crimea:continuation-force-open",
		"01 塔曼兵力：未到到达回合 / 非苏军增援阶段 / 未放置即收口均被拒（continuation-force-early/-phase/-open）")
	## 轴心先手到达回合：苏军未放置塔曼兵力时，轴心增援阶段仍可正常收口，不得锁死回合。
	var axis_rf: Dictionary = _continuation_at(s_place, 28, "1941-12-26", "axis", Phase.REINFORCEMENT)
	if not (axis_rf.get("supplyRolls") is Dictionary):
		axis_rf["supplyRolls"] = {}
	axis_rf["supplyRolls"]["28:axis"] = 6
	if not (axis_rf.get("replacementRolls") is Dictionary):
		axis_rf["replacementRolls"] = {}
	axis_rf["replacementRolls"]["28:axis"] = 6
	var r_axis_gate := Match.apply(axis_rf, "axis", {"type": "complete-phase"}, game)
	expect.call(r_axis_gate.ok and str(axis_rf.cursor.phase) == Phase.MOVEMENT \
		and not bool(axis_rf.continuation.forcePlaced),
		"01 轴心先手到达回合：苏军未放置塔曼兵力时轴心增援阶段可收口，移至轴心移动阶段")
	var s_bad: Dictionary = s_place.duplicate(true)
	var r_bad_wagon := Match.apply(s_bad, "soviet",
		{"type": "place-continuation-force", "wagonHex": "10.04"}, game)
	expect.call(not r_bad_wagon.ok and str(r_bad_wagon.get("errorCode", "")) == "crimea:continuation-wagon" \
		and not bool(s_bad.continuation.forcePlaced) and int(s_bad.continuation.placedGroundCount) == 0,
		"01 塔曼 Wagon 落点非法（F10.04 不在塔曼半岛）即拒且不留半截状态")
	var s_bad_air: Dictionary = s_place.duplicate(true)
	var r_bad_air := Match.apply(s_bad_air, "soviet",
		{"type": "place-continuation-force", "airHex": "12.03"}, game)
	expect.call(not r_bad_air.ok and str(r_bad_air.get("errorCode", "")) == "crimea:continuation-airbase" \
		and not bool(s_bad_air.continuation.forcePlaced) and int(s_bad_air.continuation.placedGroundCount) == 0,
		"01 塔曼飞机指定格非苏军空军基地即拒且不回滚前不落盘")
	var placed := Match.apply(s_place, "soviet", {"type": "place-continuation-force", "airHex": "48.08"}, game)
	expect.call(placed.ok, "01 第 27 回合苏军增援阶段可放置塔曼兵力：%s" % str(placed.get("errorMessage", "")))
	if not placed.ok:
		return
	var log: Array = s_place.continuation.placementLog
	var placed_count := 0
	var alive_skip := 0
	var skipped_refs: Array = []
	var ground_entries := 0
	var air_entries := 0
	var wagon_entries := 0
	var wagon_log_count := 0
	for raw_log: Variant in log:
		if not raw_log is Dictionary:
			continue
		var entry: Dictionary = raw_log
		var status := str(entry.get("status", ""))
		var dest := str(entry.get("destination", ""))
		if dest.begins_with("airbase:"):
			air_entries += 1
			continue
		if entry.has("count"):
			wagon_entries += 1
			if status == "placed":
				wagon_log_count = int(entry.get("count", 0))
			continue
		ground_entries += 1
		match status:
			"placed":
				placed_count += 1
			"already-in-play":
				alive_skip += 1
				skipped_refs.append(str(entry.get("ref", "")))
	expect.call(ground_entries == 23 and placed_count == 19 and alive_skip == 4 \
		and skipped_refs.has("Sov 157 Rifle Div") and skipped_refs.has("Sov 265 Arty Rgt") \
		and skipped_refs.has("Sov HQ 51st Army") and skipped_refs.has("Sov 156 Rifle Div") \
		and air_entries == 6 and wagon_entries == 1 and wagon_log_count == 2 \
		and int(s_place.continuation.placedGroundCount) == 19 \
		and int(s_place.continuation.placedAircraftCount) == 6 \
		and int(s_place.continuation.placedWagons) == 2,
		"01 塔曼兵力账本：23 项地面中 4 个已在场跳过（157/265/HQ 51st/156），实际放 19 地面 + 6 飞机 + 2 Wagon")
	var at_hex := {}
	for raw_id: Variant in s_place.units:
		var piece: Dictionary = s_place.units[raw_id]
		if bool(piece.get("continuationForce", false)):
			var hex := str(piece.get("hex", ""))
			at_hex[hex] = int(at_hex.get(hex, 0)) + 1
	expect.call(int(at_hex.get("48.08", 0)) == 5 and int(at_hex.get("49.11", 0)) == 2 \
		and int(at_hex.get("55.03", 0)) == 2 and int(at_hex.get("55.09", 0)) == 3 \
		and int(at_hex.get("59.06", 0)) == 1 and at_hex.size() == 5,
		"01 塔曼地面落点：F48.08=5（3 单位+2 Wagon）、F49.11=2、F55.03=2、F55.09=3、F59.06=1；F57.05/F59.10 因 157/156 已在场而空")
	var box_added := 0
	var box_list: Array = (s_place.offMap.get("novorossiysk", []) as Array)
	for raw_piece: Variant in box_list:
		if raw_piece is Dictionary and bool((raw_piece as Dictionary).get("continuationForce", false)):
			box_added += 1
	expect.call(box_added == 8, "01 塔曼兵力：Novorossiysk Box 新增 8 枚")
	var plane_ok := true
	var plane_count := 0
	for raw_id: Variant in s_place.aircraft:
		var plane: Dictionary = s_place.aircraft[raw_id]
		if bool(plane.get("continuationForce", false)):
			plane_count += 1
			if str(plane.get("hex", "")) != "48.08" or not bool(plane.get("active", false)) \
					or str(plane.get("location", {}).get("kind", "")) != "hex":
				plane_ok = false
	expect.call(plane_count == 6 and plane_ok,
		"01 塔曼 6 架飞机（I.16/Yak.1/MiG.3/TB.3/Li.2/Po.2）Active 落 F48.08 基地")
	var base_records: Array = s_place.airBases
	var found_base := false
	for raw_base: Variant in base_records:
		if raw_base is Dictionary and str((raw_base as Dictionary).get("hex", "")) == "48.08":
			found_base = str((raw_base as Dictionary).get("side", "")) == "soviet" \
				and int((raw_base as Dictionary).get("level", 0)) == 2
	var base_marker := false
	for raw_marker: Variant in s_place.markers:
		if raw_marker is Dictionary and str((raw_marker as Dictionary).get("id", "")) \
				== "01-rite-of-passage:continuation-base:48.08" \
				and str((raw_marker as Dictionary).get("ref", "")) == "Airbase Strength 2" \
				and str((raw_marker as Dictionary).get("hex", "")) == "48.08":
			base_marker = true
	expect.call(found_base and base_marker \
		and int(s_place.openingAirbases.get("48.08", {}).get("level", 0)) == 2 \
		and str(s_place.openingAirbases.get("48.08", {}).get("side", "")) == "soviet",
		"01 塔曼：F48.08 升为苏军 Level-2 Air Base（airBases + openingAirbases + Airbase Strength 2 标记）")
	expect.call(str(s_place.beachhead.get("status", "")) == "ready" \
		and str(s_place.beachhead.get("side", "")) == "soviet" \
		and str(s_place.beachhead.get("ref", "")) == "Amphib Assault Planning" \
		and bool(s_place.continuation.reserveAdded) and bool(s_place.continuation.forcePlaced) \
		and int(s_place.continuation.forcePlacedTurn) == 27,
		"01 塔曼：两栖登陆标记入 Ready box、+1 苏军 Reserve Marker 入账、forcePlaced 第 27 回合")
	var odessa_meta: Dictionary = {}
	if data.setup.get("meta") is Dictionary:
		odessa_meta = (data.setup.meta as Dictionary).duplicate(true)
	if data.get("meta") is Dictionary:
		for key: Variant in (data.meta as Dictionary).keys():
			odessa_meta[key] = data.meta[key]
	var box_before_text := ""
	var box_after_text := ""
	for raw_box: Variant in SeriesProjection._reserve_box(odessa_meta, playing).boxes:
		if raw_box is Dictionary and str((raw_box as Dictionary).get("id", "")) == "soviet":
			box_before_text = str((raw_box as Dictionary).get("countText", "0"))
	for raw_box: Variant in SeriesProjection._reserve_box(odessa_meta, s_place).boxes:
		if raw_box is Dictionary and str((raw_box as Dictionary).get("id", "")) == "soviet":
			box_after_text = str((raw_box as Dictionary).get("countText", "0"))
	var unlocked_state: Dictionary = s_place.duplicate(true)
	unlocked_state.odessaBox["reserveAvailable"] = true
	var box_unlocked_text := ""
	for raw_box: Variant in SeriesProjection._reserve_box(odessa_meta, unlocked_state).boxes:
		if raw_box is Dictionary and str((raw_box as Dictionary).get("id", "")) == "soviet":
			box_unlocked_text = str((raw_box as Dictionary).get("countText", "0"))
	expect.call(box_before_text == "0/1" and box_after_text == "1/2" and box_unlocked_text == "2/2",
		"01 续玩 Reserve Marker 投影：敖德萨盒未解锁时池内 +1 立即计入（0/1→1/2），解锁后 2/2")
	var again_place := Match.apply(s_place, "soviet", {"type": "place-continuation-force"}, game)
	expect.call(not again_place.ok and str(again_place.get("errorCode", "")) == "crimea:continuation-force-placed",
		"01 塔曼兵力不可重复放置（crimea:continuation-force-placed）")
	## 备选落点：Wagon 可改放 Novorossiysk Box。
	var s_box_alt: Dictionary = sov_rf.duplicate(true)
	s_box_alt.continuation["tamanTurn"] = 27
	s_box_alt.continuation["tamanRoll"] = 1
	var box_place := Match.apply(s_box_alt, "soviet",
		{"type": "place-continuation-force", "airHex": "48.08", "wagonBox": "novorossiysk"}, game)
	var box_wagons := 0
	for raw_piece: Variant in (s_box_alt.offMap.get("novorossiysk", []) as Array):
		if raw_piece is Dictionary and bool((raw_piece as Dictionary).get("continuationForce", false)) \
				and str((raw_piece as Dictionary).get("ref", "")) == "Sov Wagon":
			box_wagons += 1
	expect.call(box_place.ok and box_wagons == 2,
		"01 塔曼 Wagon 备选落点：2 Wagon points 可放入 Novorossiysk Box")

	## 投影：宣布后行/按钮/页脚与胜负档位切换；放置后大规模突击按钮。
	var s_proj: Dictionary = s_place.duplicate(true)
	s_proj.cursor = Phase.player_turn_start("soviet")
	s_proj.cursor.phase = Phase.MOVEMENT
	s_proj.cursor["turn"] = 27
	StandardPhaseState.sync_cursor(s_proj)
	var proj_placed: Dictionary = SeriesProjection.project({"phase": "movement", "actor": "soviet"}, s_proj, game)
	var wv_placed: Dictionary = proj_placed.modules.weather_victory
	var rows_placed: Array = wv_placed.weather.rows
	var opts_placed: Array = wv_placed.weather.options
	expect.call(str(_row_by_label(rows_placed, "续玩").get("value", "")).contains("1942-03-01") \
		and str(_row_by_label(rows_placed, "塔曼兵力").get("value", "")) == "已放置（第 27 回合）" \
		and str(_row_by_label(rows_placed, "大规模突击").get("value", "")) == "可用（苏军移动阶段）" \
		and _has_action(opts_placed, "declare-massive-assault") \
		and int(proj_placed.common.footer.turns) == 47 \
		and str(proj_placed.common.footer.end) == "1942-03-01",
		"01 放置后投影：续玩至 1942-03-01（第 47 回合）、塔曼已放置、大规模突击可用+按钮、页脚切换")
	var s_reinf: Dictionary = s_place.duplicate(true)
	s_reinf.cursor = Phase.player_turn_start("soviet")
	s_reinf.cursor.phase = Phase.REINFORCEMENT
	s_reinf.cursor["turn"] = 27
	StandardPhaseState.sync_cursor(s_reinf)
	var proj_reinf: Dictionary = SeriesProjection.project({"phase": "reinforcement", "actor": "soviet"}, s_reinf, game)
	expect.call(not _has_action(proj_reinf.modules.weather_victory.weather.options, "declare-massive-assault"),
		"01 大规模突击按钮只在苏军移动阶段投影")
	var s_wait: Dictionary = s_place.duplicate(true)
	s_wait.continuation["forcePlaced"] = false
	s_wait.continuation["forcePlacedTurn"] = 0
	s_wait.continuation["placedGroundCount"] = 0
	var proj_wait: Dictionary = SeriesProjection.project({"phase": "reinforcement", "actor": "soviet"},
		_continuation_at(s_wait, 27, "1941-12-22", "soviet", Phase.REINFORCEMENT), game)
	expect.call(str(_row_by_label(proj_wait.modules.weather_victory.weather.rows, "塔曼兵力").get("value", ""))
		== "待到达（苏军增援阶段）" \
		and _has_action(proj_wait.modules.weather_victory.weather.options, "place-continuation-force"),
		"01 宣布未放置投影：塔曼兵力待到达 + 放置塔曼兵力按钮")

	## Massive Assault：仅苏军移动阶段、放置后一次；宣布后跳过 Reaction 并在下回合固定苏军先手。
	var not_ready_mov: Dictionary = s_proj.duplicate(true)
	not_ready_mov.continuation["forcePlaced"] = false
	var r_not_ready := Match.apply(not_ready_mov, "soviet", {"type": "declare-massive-assault"}, game)
	var r_ms_phase := Match.apply(s_reinf, "soviet", {"type": "declare-massive-assault"}, game)
	var r_ms_axis := Match.apply(s_proj, "axis", {"type": "declare-massive-assault"}, game)
	expect.call(not r_not_ready.ok and str(r_not_ready.get("errorCode", "")) == "crimea:massive-assault-not-ready" \
		and not r_ms_phase.ok and str(r_ms_phase.get("errorCode", "")) == "crimea:massive-assault-window" \
		and not r_ms_axis.ok and str(r_ms_axis.get("errorCode", "")) == "turn:actor",
		"01 Massive Assault 拒绝口径：未放置 / 非苏军移动阶段 / 非苏军行动")
	var ms_res := Match.apply(s_proj, "soviet", {"type": "declare-massive-assault"}, game)
	expect.call(ms_res.ok and int(s_proj.continuation.massiveAssaultTurn) == 27,
		"01 Massive Assault：苏军移动阶段宣布成功，记入第 27 回合")
	var ms_again := Match.apply(s_proj, "soviet", {"type": "declare-massive-assault"}, game)
	expect.call(not ms_again.ok and str(ms_again.get("errorCode", "")) == "crimea:massive-assault-used",
		"01 Massive Assault 每剧本限一次（crimea:massive-assault-used）")
	## Reaction 跳过：L1 Turn.advance skip_reaction 直接验证 + SupplyPhase.finish 参数接线。
	var normal_cursor: Dictionary = {"first": "soviet", "phasing": "soviet", "phase": Phase.SUPPLY}
	var skipped := Turn.advance(normal_cursor, "soviet", false, false, true)
	var plain := Turn.advance(normal_cursor, "soviet")
	expect.call(plain.ok and str(plain.value.cursor.get("phase", "")) == Phase.REACTION \
		and skipped.ok and str(skipped.value.cursor.get("phase", "")) == Phase.COMBAT,
		"通规 Turn.advance skip_reaction：补给后常规进 Reaction，skip_reaction 直接进 Combat")
	var tiny := {"kind": "playing", "scenarioId": "01-rite-of-passage", "turn": 27, "units": {},
		"dumps": {}, "offMap": {}, "deadPile": [], "markers": [], "aircraft": {}, "control": {},
		"supplyPhase": {"supplyRecoveryDone": true},
		"cursor": {"first": "soviet", "phasing": "soviet", "phase": Phase.SUPPLY}}
	var tiny_plain_state := tiny.duplicate(true)
	var tiny_plain := SupplyPhase.finish(tiny_plain_state, "soviet", {})
	var tiny_skip := SupplyPhase.finish(tiny, "soviet", {}, true)
	expect.call(tiny_plain.ok and str(tiny_plain_state.cursor.get("phase", "")) == Phase.REACTION \
		and tiny_skip.ok and str(tiny.cursor.get("phase", "")) == Phase.COMBAT,
		"通规 SupplyPhase.finish skip_reaction：默认进 Reaction，显式跳过进 Combat")
	var s_supply: Dictionary = s_proj.duplicate(true)
	s_supply.cursor.phase = Phase.SUPPLY
	StandardPhaseState.sync_cursor(s_supply)
	expect.call(Match._continuation_skips_reaction(s_supply, "soviet") \
		and not Match._continuation_skips_reaction(s_supply, "axis"),
		"01 Massive Assault 接线：苏军补给收口时判定跳过 Reaction")
	## 下回合先手固定苏军（double-move）。
	var next_turn_state: Dictionary = s_proj.duplicate(true)
	next_turn_state["turn"] = 28
	next_turn_state["kind"] = "playing"
	next_turn_state["outcome"] = ""
	next_turn_state["ice"] = {"turn": 27, "frozen": false, "streak": 0, "changeNextTurn": false}
	var turned := Match._on_turn_end(next_turn_state, game)
	expect.call(turned.ok and str(next_turn_state.kind) == "opening-first" \
		and str(next_turn_state.firstChooser) == "soviet" \
		and int(next_turn_state.initiative.get("turn", 0)) == 28 \
		and str(next_turn_state.initiative.get("auto", "")) == "soviet",
		"01 Massive Assault：下一回合（第 28 回合）先手固定苏军")
	var proj_ms: Dictionary = SeriesProjection.project({"phase": "movement", "actor": "soviet"}, s_proj, game)
	expect.call(str(_row_by_label(proj_ms.modules.weather_victory.weather.rows, "大规模突击").get("value", ""))
		== "第 27 回合（无反应阶段，下回合苏军先手）" \
		and not _has_action(proj_ms.modules.weather_victory.weather.options, "declare-massive-assault"),
		"01 宣布 Massive Assault 后投影：显示第 27 回合效果且按钮消失")

	## 终局：续玩第 47 回合结束才结算（第 48 回合触发终局，turn 回落 47）。
	var s_end: Dictionary = s_proj.duplicate(true)
	s_end["turn"] = 48
	s_end["kind"] = "playing"
	s_end["outcome"] = ""
	s_end["ice"] = {"turn": 47, "frozen": false, "streak": 0, "changeNextTurn": false}
	var ended := Match._on_turn_end(s_end, game)
	expect.call(ended.ok and str(s_end.get("outcome", "")) != "" and int(s_end.get("turn", 0)) == 47,
		"01 续玩终局：第 47 回合结束后（turn 48 触发）按 5.2 条件结算并回落 turn=47")
	## 未续玩仍按 5.1 第 28 回合终局。
	var s_end51: Dictionary = s_proj.duplicate(true)
	s_end51.continuation["announced"] = false
	s_end51.continuation["massiveAssaultTurn"] = 0
	s_end51["turn"] = 29
	s_end51["kind"] = "playing"
	s_end51["outcome"] = ""
	s_end51["ice"] = {"turn": 28, "frozen": false, "streak": 0, "changeNextTurn": false}
	var ended51 := Match._on_turn_end(s_end51, game)
	expect.call(ended51.ok and str(s_end51.get("outcome", "")) != "" and int(s_end51.get("turn", 0)) == 28,
		"01 未续玩终局仍为第 28 回合：turn 29 触发终局并回落 turn=28")

	## 02 不出现续玩行/按钮，状态无续玩配置。
	var game02: Dictionary = Match.open("02-tiger-by-the-tail", 7).value
	var state02: Dictionary = game02.record.state.duplicate(true)
	var r02 := Match.apply(state02, "axis", {"type": "continuation-agree", "enabled": true}, game02)
	var proj02: Dictionary = SeriesProjection.project({"phase": "setup", "actor": "soviet"}, state02, game02)
	expect.call(not r02.ok and str(r02.get("errorCode", "")) == "crimea:continuation-unavailable" \
		and _row_by_label(proj02.modules.weather_victory.weather.rows, "续玩").is_empty() \
		and not _has_action(proj02.modules.weather_victory.weather.options, "continuation-agree") \
		and not _has_action(proj02.modules.weather_victory.weather.options, "announce-continuation") \
		and int(proj02.common.footer.turns) == 20 \
		and str(proj02.common.footer.end) == "1942-03-01",
		"02 没有续玩专规：continuation-agree 拒绝，投影无续玩行/按钮，页脚保持 20 回合")