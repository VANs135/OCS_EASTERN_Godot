extends RefCounted

## 剧本 01 铁路运输 13.3a–f 原生用例：运力表、RE 当量、复线/运输破坏倍率、逐格路线合法性，
## 以及登车/铁路移动/卸货三类动作的门槛与记账（§13.3b 窗口、§13.3a 运力、§13.3c 卸货格）。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const CampaignRailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")
const RailTransport := preload("res://scripts/rules/series/rail_transport.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const BROAD_PATH := ["D55.5", "D56.5", "D56.6", "D56.7", "D55.8", "D55.9"]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_check_capacity(expect)
	_check_cargo(expect)
	_check_actions(expect)
	_check_rail_artillery(expect)
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 铁路运输数据包可读"))
	if not bundle.ok:
		return
	var graph: Dictionary = bundle.value.view.mapGraph
	_check_routes(expect, graph)


static func _check_capacity(expect: Callable) -> void:
	expect.call(CampaignRailTransport.capacity("axis", 1) == 10.0, "轴心第 1 回合运力 10")
	expect.call(CampaignRailTransport.capacity("axis", 63) == 10.0, "轴心运力全程固定 10")
	var soviet := [1, 5, 6, 23, 24, 57, 58, 63]
	var values := [7.0, 7.0, 7.5, 7.5, 8.0, 8.0, 8.5, 8.5]
	for index: int in soviet.size():
		expect.call(CampaignRailTransport.capacity("soviet", soviet[index]) == values[index],
			"苏军第 %d 回合运力 %.1f" % [soviet[index], values[index]])
	expect.call(CampaignRailTransport.capacity("soviet", 0) == -1.0, "第 0 回合越界")
	expect.call(CampaignRailTransport.capacity("soviet", 64) == -1.0, "第 64 回合越界")


static func _check_cargo(expect: Callable) -> void:
	expect.call(RailTransport.transport_equivalent(
		{"kind": "unit", "re": 2.0, "mobility": "leg", "moveMa": 3}) == 1.0,
		"步行单位 MA 1–6 按 RE/2")
	expect.call(RailTransport.transport_equivalent(
		{"kind": "unit", "re": 2.0, "mobility": "leg", "moveMa": 7}) == 2.0,
		"步行单位 MA 超过 6 不折半")
	expect.call(RailTransport.transport_equivalent(
		{"kind": "unit", "re": 3.0, "mobility": "track", "moveMa": 4}) == 3.0,
		"机械化单位按整 RE")
	expect.call(RailTransport.transport_equivalent({"kind": "sp", "amount": 2.5}) == 2.5, "SP 按点数")
	expect.call(RailTransport.transport_equivalent({"kind": "transportPoint", "size": 1}) == 1.0,
		"运输点按自身大小")

	var cargo := [
		{"kind": "unit", "re": 1.0, "mobility": "leg", "moveMa": 4},
		{"kind": "unit", "re": 1.0, "mobility": "wheel", "moveMa": 6},
	]
	var single := RailTransport.capacity_cost(cargo, false, false)
	expect.call(single.equivalent == 1.5 and single.factor == 1.0 and single.cost == 1.5,
		"单线无运输破坏：1.5 RE × 1.0")
	var doubled := RailTransport.capacity_cost(cargo, false, true)
	expect.call(doubled.factor == 0.5 and doubled.cost == 0.75, "全程复线减半")
	var busted := RailTransport.capacity_cost(cargo, true, false)
	expect.call(busted.factor == 2.0 and busted.cost == 3.0, "运输破坏区翻倍")
	var both := RailTransport.capacity_cost(cargo, true, true)
	expect.call(both.factor == 1.0 and both.cost == 1.5, "复线与运输破坏相乘，只作用一次")


static func _check_routes(expect: Callable, graph: Dictionary) -> void:
	var broad := CampaignRailTransport.inspect(BROAD_PATH, graph, {}, "soviet")
	expect.call(broad.get("ok") == true, "D55.5→…→D55.9 全程宽轨可通")
	expect.call(broad.get("entirePathMultiTrack") == false, "该通道全程单线")
	expect.call(broad.get("hasTrainbustingZone") == false, "无运输破坏区")

	var short := CampaignRailTransport.inspect(["D55.5"], graph, {}, "soviet")
	expect.call(short.get("reason") == "rail-route-too-short", "单格路线拒绝")
	var disconnected := CampaignRailTransport.inspect(["D55.5", "D55.4"], graph, {}, "soviet")
	expect.call(disconnected.get("reason") == "rail-not-connected" and disconnected.get("hex") == "D55.4",
		"无铁路边拒绝并报格")
	var wrong_gauge := CampaignRailTransport.inspect(["D55.5", "D54.5"], graph, {}, "soviet")
	expect.call(wrong_gauge.get("reason") == "rail-wrong-gauge" and wrong_gauge.get("hex") == "D54.5",
		"苏军走标准轨拒绝")
	var axis_wrong := CampaignRailTransport.inspect(BROAD_PATH, graph, {}, "axis")
	expect.call(axis_wrong.get("reason") == "rail-wrong-gauge", "轴心走宽轨拒绝")

	expect.call(CampaignRailTransport.inspect(["D54.5", "D53.5"], graph, {},
		"axis").get("ok") == true, "轴心标准轨短段可通")
	expect.call(CampaignRailTransport.inspect(["D55.5", "D54.5"], graph, {}, "axis").get("ok") == true,
		"轴心标准轨 D55.5→D54.5 可通")

	var zoc := CampaignRailTransport.inspect(BROAD_PATH, graph, {}, "soviet", {"enemyZoc": {"D56.6": true}})
	expect.call(zoc.get("reason") == "rail-enemy-zoc" and zoc.get("hex") == "D56.6", "敌 ZOC 阻断")
	var combat := CampaignRailTransport.inspect(BROAD_PATH, graph, {}, "soviet",
		{"enemyCombat": {"D55.8": true}})
	expect.call(combat.get("reason") == "rail-enemy-combat", "敌战斗格拒绝，先于 ZOC")
	var control := CampaignRailTransport.inspect(BROAD_PATH, graph, {}, "soviet",
		{"controlBlocked": {"D56.7": true}})
	expect.call(control.get("reason") == "rail-control-blocked", "控制点阻断")
	var busted := CampaignRailTransport.inspect(BROAD_PATH, graph, {}, "soviet",
		{"trainbusting": {"D56.5": true}})
	expect.call(busted.get("ok") == true and busted.get("hasTrainbustingZone") == true,
		"运输破坏区不阻断路线，只记倍率")

	var axis_double := CampaignRailTransport.inspect(["A10.26", "A10.25", "A11.25"], graph, {}, "axis")
	expect.call(axis_double.get("ok") == true and axis_double.get("entirePathMultiTrack") == true,
		"A10.26→A10.25→A11.25 全程复线")


## TTW SR 1.6b：铁路炮兵——登车须移动模式；沿铁路移动不扣运力；起止格不必卸车格。
static func _check_rail_artillery(expect: Callable) -> void:
	var data := _fixture_data()
	var combat_mode := _fixture_state()
	combat_mode.opening.units.u1.abilities = ["railway_gun"]
	var refused: Dictionary = CampaignRailTransport.apply(combat_mode, "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "unitId": "u1"}, data)
	expect.call(not refused.ok and str(refused.get("errorCode", "")) == "rail_arty_mode",
		"铁路炮兵在战斗模式下不能登车")
	var move_mode := _fixture_state()
	move_mode.opening.units.u1.abilities = ["railway_gun"]
	move_mode.opening.units.u1.mode = "move"
	var loaded: Dictionary = CampaignRailTransport.apply(move_mode, "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "unitId": "u1"}, data)
	expect.call(loaded.ok, "铁路炮兵移动模式可登车：" + str(loaded.get("errorMessage", "")))
	if not loaded.ok:
		return
	var spent: Dictionary = (loaded.value as Dictionary).duplicate(true)
	spent.railTransport.used = 10.0
	var ran: Dictionary = CampaignRailTransport.apply(spent, "axis",
		{"type": CampaignRailTransport.TYPE_MOVE, "unitId": "u1", "path": ["h1", "h2"]}, data)
	expect.call(ran.ok, "运力已用满时铁路炮兵仍可移动：" + str(ran.get("errorMessage", "")))
	if not ran.ok:
		return
	expect.call(float(ran.value.railTransport.used) == 10.0, "铁路炮兵沿铁路移动不扣运力")
	var off_node := _fixture_state()
	off_node.opening.units.u1.hex = "h3"
	off_node.opening.units.u1.abilities = ["railway_gun"]
	off_node.railTransport = {"turn": 1, "side": "axis", "used": 0.0, "aboard": ["u1"], "moved": []}
	var unloaded: Dictionary = CampaignRailTransport.apply(off_node, "axis",
		{"type": CampaignRailTransport.TYPE_UNLOAD, "unitId": "u1", "railPathToSourceClear": true}, data)
	expect.call(unloaded.ok, "铁路炮兵可在非卸车格卸货：" + str(unloaded.get("errorMessage", "")))


## §13.3b：铁路容量只在移动阶段、只有行动方能用；登车不扣运力，运行才按当量扣。
static func _check_actions(expect: Callable) -> void:
	var data := _fixture_data()

	var combat_phase := _fixture_state()
	combat_phase.cursor.phase = "combat"
	var out_of_phase: Dictionary = CampaignRailTransport.apply(combat_phase, "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "unitId": "u1"}, data)
	expect.call(not out_of_phase.ok and str(out_of_phase.get("errorCode", "")) == "rail_phase",
		"非移动阶段不能登车")

	# 越权两种：替对方调运力（rail_side）、给对方的单位登车（rail_unit）。
	var other_side: Dictionary = CampaignRailTransport.apply(_fixture_state(), "soviet",
		{"type": CampaignRailTransport.TYPE_LOAD, "unitId": "u2"}, data)
	expect.call(not other_side.ok and str(other_side.get("errorCode", "")) == "rail_side",
		"非行动方不能调度铁路运输")
	var enemy_unit: Dictionary = CampaignRailTransport.apply(_fixture_state(), "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "unitId": "u2"}, data)
	expect.call(not enemy_unit.ok and str(enemy_unit.get("errorCode", "")) == "rail_unit",
		"不能替对方的单位登车")

	# 登车：本格在可用轨距的铁路网里，记账到 aboard，但不扣运力。
	var loaded: Dictionary = CampaignRailTransport.apply(_fixture_state(), "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "unitId": "u1"}, data)
	expect.call(loaded.ok, "铁路格上的本方单位可以登车：" + str(loaded.get("errorMessage", "")))
	expect.call((loaded.value.railTransport.aboard as Array).has("u1"), "登车记账到 aboard")
	expect.call(float(loaded.value.railTransport.used) == 0.0, "登车不扣运力")

	var off_rail := _fixture_state()
	off_rail.opening.units.u1.hex = "f1"
	var bad_hex: Dictionary = CampaignRailTransport.apply(off_rail, "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "unitId": "u1"}, data)
	expect.call(not bad_hex.ok and str(bad_hex.get("errorCode", "")) == "rail_hex",
		"不在铁路格的单位不能登车")

	var boarded := _fixture_state()
	boarded.railTransport = {"turn": 1, "side": "axis", "used": 0.0, "aboard": ["u1"], "moved": []}
	var twice: Dictionary = CampaignRailTransport.apply(boarded, "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "unitId": "u1"}, data)
	expect.call(not twice.ok and str(twice.get("errorCode", "")) == "rail_aboard", "不能重复登车")

	# 宽轨对苏军可用、对轴心不可用：同一张图换 ledger 就该被拒。
	var broad := _fixture_data()
	broad.view.railGauge = {"h1|h2": "broad", "h2|h3": "broad"}
	# 生产包的轨距在 view.mapGraph.railGauge；view.railGauge 只是同一份数据的镜像，两个键同步。
	broad.view.mapGraph.railGauge = broad.view.railGauge
	var axis_broad: Dictionary = CampaignRailTransport.apply(_fixture_state(), "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "unitId": "u1"}, broad)
	expect.call(not axis_broad.ok and str(axis_broad.get("errorCode", "")) == "rail_hex",
		"轴心不能登宽轨车")

	# 铁路移动：RE 2 × 1.0 = 2 点，跑完就下车待卸。
	var moved: Dictionary = CampaignRailTransport.apply(boarded, "axis",
		{"type": CampaignRailTransport.TYPE_MOVE, "unitId": "u1", "path": ["h1", "h2"]}, data)
	expect.call(moved.ok, "铁路移动通过：" + str(moved.get("errorMessage", "")))
	expect.call(str(moved.value.opening.units.u1.hex) == "h2", "到达终点格")
	expect.call(float(moved.value.railTransport.used) == 2.0, "RE 2 扣 2 点运力")
	expect.call((moved.value.railTransport.aboard as Array).is_empty(), "运行后下车待卸")

	var not_aboard: Dictionary = CampaignRailTransport.apply(_fixture_state(), "axis",
		{"type": CampaignRailTransport.TYPE_MOVE, "unitId": "u1", "path": ["h1", "h2"]}, data)
	expect.call(not not_aboard.ok and str(not_aboard.get("errorCode", "")) == "rail_aboard",
		"没登车不能沿铁路走")

	var multitrack := _fixture_state()
	multitrack.opening.units.u1.hex = "h3"
	multitrack.railTransport = {"turn": 1, "side": "axis", "used": 0.0, "aboard": ["u1"], "moved": []}
	var half: Dictionary = CampaignRailTransport.apply(multitrack, "axis",
		{"type": CampaignRailTransport.TYPE_MOVE, "unitId": "u1", "path": ["h3", "h4"]}, data)
	expect.call(half.ok and float(half.value.railTransport.used) == 1.0, "全程复线运力减半")

	var busting := _fixture_state()
	busting.trainbusting = {"h2": true}
	busting.railTransport = {"turn": 1, "side": "axis", "used": 0.0, "aboard": ["u1"], "moved": []}
	var doubled: Dictionary = CampaignRailTransport.apply(busting, "axis",
		{"type": CampaignRailTransport.TYPE_MOVE, "unitId": "u1", "path": ["h1", "h2"]}, data)
	expect.call(doubled.ok and float(doubled.value.railTransport.used) == 4.0, "运输破坏区运力翻倍")

	var blocked := _fixture_state()
	blocked.opening.units.e1 = {"side": "soviet", "hex": "h2", "combat": true, "kind": "land"}
	blocked.railTransport = {"turn": 1, "side": "axis", "used": 0.0, "aboard": ["u1"], "moved": []}
	var stopped: Dictionary = CampaignRailTransport.apply(blocked, "axis",
		{"type": CampaignRailTransport.TYPE_MOVE, "unitId": "u1", "path": ["h1", "h2"]}, data)
	expect.call(not stopped.ok and str(stopped.get("errorCode", "")) == "rail-enemy-combat",
		"敌方战斗单位格不能通过")

	var poor := _fixture_state()
	poor.railTransport = {"turn": 1, "side": "axis", "used": 9.0, "aboard": ["u1"], "moved": []}
	var short: Dictionary = CampaignRailTransport.apply(poor, "axis",
		{"type": CampaignRailTransport.TYPE_MOVE, "unitId": "u1", "path": ["h1", "h2"]}, data)
	expect.call(not short.ok and str(short.get("errorCode", "")) == "rail_capacity", "运力不足整笔拒绝")
	expect.call(str(poor.opening.units.u1.hex) == "h1", "被拒后单位仍在原格")

	var no_rail: Dictionary = CampaignRailTransport.apply(boarded, "axis",
		{"type": CampaignRailTransport.TYPE_MOVE, "unitId": "u1", "path": ["h1", "f1"]}, data)
	expect.call(not no_rail.ok and str(no_rail.get("errorCode", "")) == "rail-not-connected",
		"没有印刷铁路的边不能走")

	# 1.2a 盘面选路：点目标格时路由层应自己给出完整路径；跨图外时自动补 `off:` 对。
	var direct_route := CampaignRailTransport.rail_route(_fixture_state(), data, "axis", "h1", "h4")
	expect.call(direct_route.ok and (direct_route.value.path as Array) == ["h1", "h2", "h3", "h4"],
		"铁路选路：图内直达 h4")
	var off_data := _offmap_fixture_data()
	var off_route := CampaignRailTransport.rail_route(_fixture_state(), off_data, "axis", "h1", "x2")
	expect.call(off_route.ok and bool(off_route.value.offmap), "铁路选路：跨图外自动选口")
	if off_route.ok:
		var plan := CampaignRailTransport.offmap_plan(off_route.value.path, _fixture_state(), off_data, "axis")
		expect.call(plan.ok, "铁路选路生成的 off: 路径可被离图计划接受")
		expect.call((off_route.value.path as Array).has("off:" + str(off_route.value.exit)),
			"铁路选路路径包含出图口")
	expect.call(CampaignRailTransport.aboard(boarded, "u1"), "已登车状态可查询")
	expect.call(not CampaignRailTransport.aboard(_fixture_state(), "u1"), "未登车状态为 false")
	var menu_state := _fixture_state()
	menu_state.movementSegment = "movement"
	var menu_rows := DnieperMenu.build(menu_state, {"unitId": "u1", "unitIds": ["u1"]},
		data, "axis", "h1", "u1", 1)
	var has_load := false
	for row: Dictionary in menu_rows:
		if str(row.get("label", "")).begins_with("登上铁路"):
			has_load = true
	expect.call(has_load, "盘面菜单给出铁路登车入口")

	# §13.3c：卸货格要有节点、己方控制、铁路路径通补给源。
	var unload := _fixture_state()
	unload.opening.units.u1.hex = "h2"
	unload.railTransport = {"turn": 1, "side": "axis", "used": 2.0, "aboard": ["u1"], "moved": []}
	var unloaded: Dictionary = CampaignRailTransport.apply(unload, "axis",
		{"type": CampaignRailTransport.TYPE_UNLOAD, "unitId": "u1", "railPathToSourceClear": true}, data)
	expect.call(unloaded.ok, "村庄格可卸货：" + str(unloaded.get("errorMessage", "")))
	expect.call((unloaded.value.railTransport.aboard as Array).is_empty(), "卸货后清 aboard")

	var no_trace := _fixture_state()
	no_trace.opening.units.u1.hex = "h2"
	no_trace.railTransport = {"turn": 1, "side": "axis", "used": 2.0, "aboard": ["u1"], "moved": []}
	var cut: Dictionary = CampaignRailTransport.apply(no_trace, "axis",
		{"type": CampaignRailTransport.TYPE_UNLOAD, "unitId": "u1"}, data)
	expect.call(not cut.ok and str(cut.get("errorCode", "")) == "rail_unload_trace",
		"铁路路径不通补给源不能卸货")

	var no_node := _fixture_state()
	no_node.opening.units.u1.hex = "h3"
	no_node.railTransport = {"turn": 1, "side": "axis", "used": 2.0, "aboard": ["u1"], "moved": []}
	var open_hex: Dictionary = CampaignRailTransport.apply(no_node, "axis",
		{"type": CampaignRailTransport.TYPE_UNLOAD, "unitId": "u1", "railPathToSourceClear": true}, data)
	expect.call(not open_hex.ok and str(open_hex.get("errorCode", "")) == "rail_unload_hex",
		"空地不能卸货")

	# 13.3g C：铁路修理单位可在任意铁路格卸货，不必是卸货格。
	var repair_unload := _fixture_state()
	repair_unload.opening.units.u1.hex = "h3"
	repair_unload.opening.units.u1.abilities = ["rail_repair"]
	repair_unload.railTransport = {"turn": 1, "side": "axis", "used": 2.0, "aboard": ["u1"], "moved": []}
	var repair_ok: Dictionary = CampaignRailTransport.apply(repair_unload, "axis",
		{"type": CampaignRailTransport.TYPE_UNLOAD, "unitId": "u1", "railPathToSourceClear": true}, data)
	expect.call(repair_ok.ok, "轨道修理单位在无节点铁路格可卸货：" + str(repair_ok.get("errorMessage", "")))

	# 同一格在铁路外时，修理单位也不得卸货（13.3g C 限定"铁路格"）。
	var repair_off_rail := _fixture_state()
	repair_off_rail.opening.units.u1.hex = "f1"
	repair_off_rail.opening.units.u1.abilities = ["rail_repair"]
	repair_off_rail.railTransport = {"turn": 1, "side": "axis", "used": 2.0, "aboard": ["u1"], "moved": []}
	var off_rail_unload: Dictionary = CampaignRailTransport.apply(repair_off_rail, "axis",
		{"type": CampaignRailTransport.TYPE_UNLOAD, "unitId": "u1", "railPathToSourceClear": true}, data)
	expect.call(not off_rail_unload.ok and str(off_rail_unload.get("errorCode", "")) == "rail_unload_hex",
		"轨道修理单位也不能在非铁路格卸货")

	var enemy_control := _fixture_state()
	enemy_control.opening.units.u1.hex = "h2"
	enemy_control.opening.hexControl = {"h2": "soviet"}
	enemy_control.railTransport = {"turn": 1, "side": "axis", "used": 2.0, "aboard": ["u1"], "moved": []}
	var lost: Dictionary = CampaignRailTransport.apply(enemy_control, "axis",
		{"type": CampaignRailTransport.TYPE_UNLOAD, "unitId": "u1", "railPathToSourceClear": true}, data)
	expect.call(not lost.ok and str(lost.get("errorCode", "")) == "rail_unload_control",
		"不在本方控制的格不能卸货")

	# §13.3b：运力不结转，换回合就清零。
	var carried := _fixture_state()
	carried.railTransport = {"turn": 1, "side": "axis", "used": 4.0, "aboard": [], "moved": []}
	expect.call(CampaignRailTransport.spent(carried, "axis") == 4.0, "本回合已用运力可读")
	carried.turn = 2
	expect.call(CampaignRailTransport.spent(carried, "axis") == 0.0, "运力不结转到下一回合")


## h1(Open)—h2(Village)—h3(Open)—h4(Major City) 一条印刷铁路；f1 是铁路外的空地。
static func _fixture_data() -> Dictionary:
	return {"view": {
		"mapGraph": {
			"neighbors": {"h1": ["h2", "f1"], "h2": ["h1", "h3"], "h3": ["h2", "h4"],
				"h4": ["h3"], "f1": ["h1"]},
			"edges": {"h1|h2": {"rail": "single"}, "h2|h3": {"rail": "single"},
				"h3|h4": {"rail": "double"}},
			"railGauge": {},
			"terrains": {"h1": ["Open"], "h2": ["Village"], "h3": ["Open"],
				"h4": ["Major City"], "f1": ["Open"]}},
		"railGauge": {}}}


## 两条互不相连的铁路边段；两个端头都是几何边缘格，用来逼出图外转运。
static func _offmap_fixture_data() -> Dictionary:
	var data := _fixture_data()
	var graph: Dictionary = data.view.mapGraph
	graph.neighbors["x1"] = ["x2"]
	graph.neighbors["x2"] = ["x1"]
	graph.edges["x1|x2"] = {"rail": "single"}
	graph.terrains["x1"] = ["Open"]
	graph.terrains["x2"] = ["Village"]
	return data


static func _fixture_state() -> Dictionary:
	return {
		"kind": "playing",
		"turn": 1,
		"cursor": {"phase": "movement", "phasing": "axis"},
		"opening": {
			"units": {
				"u1": {"side": "axis", "hex": "h1", "kind": "land", "printedRe": 2},
				"u2": {"side": "soviet", "hex": "x9", "kind": "land", "printedRe": 2}},
			"hexControl": {"h1": "axis", "h2": "axis", "h3": "axis", "h4": "soviet"}},
		"railTransport": null,
	}