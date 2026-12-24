extends RefCounted

## 克里米亚 01「通往克里米亚之门」与 02「虎尾」：runtime 装配、范围初设落位、VP 台账胜负；
## 以及 05/07 runtime.json 的 groundBounds / 开局补给池。

const Match := preload("res://works/crimea/runtime/match.gd")
const Victory := preload("res://works/crimea/rules/victory.gd")
const Session := preload("res://scripts/session/series_session.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Turn := preload("res://scripts/rules/series/turn_machine.gd")
const Airbase := preload("res://scripts/rules/series/airbase.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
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
		var used := {}
		for raw_piece: Variant in own:
			var piece: Dictionary = raw_piece
			if str(piece.get("group", "")) == "units":
				var loc: Dictionary = piece.get("location", {}) if piece.get("location", {}) is Dictionary else {}
				var chosen := str(loc.get("anchor", ""))
				if chosen == "":
					return false
				if not _send(session, {"type": "place-opening-unit", "unitId": piece.id,
						"hex": "F" + chosen}).ok:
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
		"02 苏军先布设；待布设 50 项（7 个 F15.06 范围单位 + 22 个 F10.04 两格内单位 + 21 架飞机）")
	expect.call(int(state.get("replacements", {}).get("axis", {}).get("pax", 0)) == 2,
		"02 初始 Saved Pax 轴心 2")
	var f1506 := 0
	var f1004 := 0
	var sevastopol_id := ""
	for raw_id: Variant in state.pendingPlacements:
		var piece: Dictionary = state.pendingPlacements[raw_id]
		if str(piece.get("group", "")) != "units":
			continue
		var anchor := str((piece.get("location", {}) as Dictionary).get("anchor", ""))
		if anchor == "15.06":
			f1506 += 1
		elif anchor == "10.04":
			f1004 += 1
			if sevastopol_id == "":
				sevastopol_id = str(raw_id)
	expect.call(f1506 == 7 and f1004 == 22,
		"02 范围地面单位锚点：F15.06 7 个、F10.04 两格内 22 个")
	if sevastopol_id != "":
		var banned := _send(session, {"type": "place-opening-unit", "unitId": sevastopol_id, "hex": "12.03"})
		expect.call(str(banned.get("errorCode", "")) == "setup:unit-range",
			"02 塞瓦斯托波尔两格内布设排除 F12.03")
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