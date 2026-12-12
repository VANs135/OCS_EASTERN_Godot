extends RefCounted

## 作品层 RVGK（`works/third-winter/rules/campaign_rvgk.gd`）：TTW 3.5b 最低保有量、
## 3.5c 入盒、3.5d A 敌方逼近强制放出与 B 移动阶段主动释放。
## 用例只钉判定，不跑整条回合链。

const Rvgk := preload("res://works/third-winter/rules/campaign_rvgk.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const SeriesFuel := preload("res://scripts/rules/series/fuel.gd")
const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"

const MARKER_1 := "D60.19"
const MARKER_2 := "B43.20"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_classes(expect)
	_test_distance(expect)
	_test_minimums(expect)
	_test_minimum_exempt(expect)
	_test_formation_group(expect)
	_test_minimum_capacity(expect)
	_test_formation_entry_release(expect)
	_test_auto_trigger(expect)
	_test_auto_path(expect)
	_test_release_rejects(expect)
	_test_release_ok(expect)
	_test_force_release(expect)
	_test_seam_rings(expect)
	_test_enter(expect)
	_test_enter_paths(expect)
	_test_contents(expect)
	_test_marker_move(expect)
	_test_strategic_cost(expect)
	_test_release_fuel_phase(expect)
	_test_minimum_due(expect)


## 3.5b 只数“军”和“师”：旅/团/营不计，坦克集团军 HQ 单列。
static func _test_classes(expect: Callable) -> void:
	expect.call(Rvgk.unit_class({"kind": "formation", "category": "armor"}) == "tank-mech-corps",
		"装甲/机械军计入坦克机械军最低量")
	expect.call(Rvgk.unit_class({"kind": "formation", "category": "cav"}) == "cavalry-corps",
		"骑兵军单列")
	expect.call(Rvgk.unit_class({"kind": "land", "category": "infantry", "name": "Sov 117 Gd Rifle Div"})
		== "infantry-divisions", "步兵师计入步兵师最低量")
	expect.call(Rvgk.unit_class({"kind": "land", "category": "arty", "name": "Sov 12 Arty Div"})
		== "artillery-divisions", "炮兵师计入炮兵最低量")
	expect.call(Rvgk.unit_class({"kind": "land", "category": "arty", "name": "Sov 27 Gd Katy Bde"}) == "",
		"卡秋莎旅不计入炮兵师最低量")
	expect.call(Rvgk.unit_class({"kind": "hq", "hqKind": "tank_army"}) == "tank-army-hq",
		"坦克集团军 HQ 单列")
	expect.call(Rvgk.unit_class({"kind": "hq", "hqKind": "army"}) == "", "普通集团军 HQ 不计入")
	expect.call(Rvgk.unit_class({"kind": "land", "category": "armor", "name": "Sov 141 Tk Bn"}) == "",
		"坦克营不计入军级最低量")


## 3.5d 的半径按印刷格距直算；跨图（A/B 与 C/D）不相邻。
static func _test_distance(expect: Callable) -> void:
	expect.call(Rvgk._distance("D60.19", "D60.20") == 1, "相邻格距为 1")
	expect.call(Rvgk._distance("D60.19", "D60.19") == 0, "同格距为 0")
	expect.call(Rvgk._distance("D60.19", "B43.20") == 999, "跨图距离按无穷处理")
	expect.call(Rvgk._distance("D60.19", "bad") == 999, "非法格号按无穷处理")


## 3.5b 两盒合计：13 个满编单位刚好达标，少一个就报缺口。
static func _test_minimums(expect: Callable) -> void:
	var state := _box_state(5)
	var report := Rvgk.minimums(state, _data())
	expect.call(int(report["tank-mech-corps"]["have"]) == 6, "盒内 6 个装甲军计入")
	expect.call(report["infantry-divisions"]["gap"] == 0, "3 个步兵师刚好达标")
	var short: Dictionary = state.duplicate(true)
	short.opening.units.erase("f6")
	short.opening.units["f6"] = {"side": "soviet", "definition": "land:id:99", "hex": "D50.10",
		"currentRe": 2, "stepsLost": 0}
	var short_report := Rvgk.minimums(short, _data())
	expect.call(short_report["tank-mech-corps"]["gap"] == 1, "少一个装甲军就报 1 个缺口")


## 05/06 这类剧本在数据里声明豁免时，需求量为 0。
static func _test_minimum_exempt(expect: Callable) -> void:
	var data := _data()
	data.view.scenario = {"rvgkMinimum": false}
	var report := Rvgk.minimums(_box_state(5), data)
	for key: String in Rvgk.MINIMUMS:
		expect.call(int(report[key]["need"]) == 0, "豁免剧本的 %s 需求为 0" % key)


## 3.5b 按编队计数：19.Tk 的 7 枚算子只算 1 个坦克军；其余成员分处两盒或已进死亡堆照算，
## 只要盘面上没有该编队的算子（原文：all its remaining units must be in either the RVGK
## box or the Dead Pile. None may be deployed on the map.）。
static func _test_formation_group(expect: Callable) -> void:
	var state := _box_state(5)
	for id: String in ["f1", "f2", "f3", "f4", "f5", "f6", "c1"]:
		state.opening.units.erase(id)
	for index in range(7):
		state.opening.units["real%d" % (index + 1)] = {"side": "soviet", "kind": "land",
			"definition": "land:id:2", "formation": "19.Tk", "hex": "",
			"rvgkBox": "RVGK-1", "rvgkTurn": 1, "currentRe": 1, "stepsLost": 0}
	var grouped := Rvgk.minimums(state, _data())
	expect.call(int(grouped["tank-mech-corps"]["have"]) == 1,
		"19.Tk 的 7 枚算子只算 1 个坦克军（%d）" % int(grouped["tank-mech-corps"]["have"]))
	var split: Dictionary = state.duplicate(true)
	split.opening.units["real7"]["rvgkBox"] = "RVGK-2"
	var split_report := Rvgk.minimums(split, _data())
	expect.call(int(split_report["tank-mech-corps"]["have"]) == 1,
		"同一编队分处两盒仍算 1 个（%d）" % int(split_report["tank-mech-corps"]["have"]))
	var with_dead: Dictionary = state.duplicate(true)
	with_dead.opening.units["real3"]["deadPile"] = true
	with_dead.opening.units["real4"]["deadPile"] = true
	var dead_report := Rvgk.minimums(with_dead, _data())
	expect.call(int(dead_report["tank-mech-corps"]["have"]) == 1,
		"编队有算子进死亡堆仍算 1 个（%d）" % int(dead_report["tank-mech-corps"]["have"]))
	var leaked: Dictionary = state.duplicate(true)
	leaked.opening.units["real7"]["hex"] = "D60.20"
	leaked.opening.units["real7"].erase("rvgkBox")
	var leaked_report := Rvgk.minimums(leaked, _data())
	expect.call(int(leaked_report["tank-mech-corps"]["have"]) == 0,
		"编队有一枚算子留在盘面就一个都不算（%d）" % int(leaked_report["tank-mech-corps"]["have"]))


## 剧本本身没给足这类编队时（“绝对数量不足”），最低量按初设能入盒的数量封顶，不硬卡。
static func _test_minimum_capacity(expect: Callable) -> void:
	var data := _data()
	var thin: Dictionary = data.duplicate(true)
	(thin.opening.units as Dictionary).erase("a2")
	(thin.opening.units as Dictionary).erase("h1")
	var report := Rvgk.minimums(_box_state(5), thin)
	expect.call(int(report["artillery-divisions"]["need"]) == 1,
		"初设只给 1 个炮兵师时需求封顶为 1（%d）" % int(report["artillery-divisions"]["need"]))
	expect.call(int(report["tank-army-hq"]["need"]) == 0,
		"初设没有坦克集团军 HQ 时需求为 0（%d）" % int(report["tank-army-hq"]["need"]))
	expect.call(int(report["tank-mech-corps"]["need"]) == 6, "初设够 6 个装甲军时需求仍是 6")


## 3.5c/3.5d B：同一编队必须整编同盒进出；只放一枚旅算子要被拒绝。
static func _test_formation_entry_release(expect: Callable) -> void:
	var state := _box_state(5)
	for index in range(8):
		var definition := "transport:id:9" if index == 7 else "land:id:2"
		state.opening.units["real%d" % (index + 1)] = {"side": "soviet", "kind": "land",
			"definition": definition, "formation": "19.Tk", "hex": "D60.20",
			"rvgkTurn": 1, "currentRe": 1, "stepsLost": 0, "mobility": "wheel", "fueled": false}
	var partial_enter := Rvgk.enter(state, _data(), "RVGK-1", ["real1"], "soviet")
	expect.call(partial_enter.errorCode == "campaign_rvgk_formation_partial",
		"只让 19.Tk 的一枚算子入盒要被拒绝")
	var all_enter := Rvgk.enter(state, _data(), "RVGK-1",
		["real1", "real2", "real3", "real4", "real5", "real6", "real7", "real8"], "soviet")
	expect.call(all_enter.ok, "19.Tk 整编 8 枚算子可一起入盒")
	for index in range(8):
		state.opening.units["real%d" % (index + 1)]["rvgkBox"] = "RVGK-1"
		state.opening.units["real%d" % (index + 1)]["rvgkTurn"] = 1
	var partial_release := Rvgk.release(state, _data(), "RVGK-1",
		[{"unitId": "real1", "hex": "D60.20"}], "soviet")
	expect.call(partial_release.errorCode == "campaign_rvgk_formation_partial",
		"只放 19.Tk 的一枚算子要被拒绝")
	var placements := []
	for index in range(8):
		placements.append({"unitId": "real%d" % (index + 1), "hex": "D60.20"})
	var full_release := Rvgk.release(state, _data(), "RVGK-1", placements, "soviet")
	expect.call(full_release.ok, "19.Tk 整编 8 枚算子可一起释放")
	if full_release.ok:
		var still_in_box := 0
		for index in range(8):
			if str(full_release.value.opening.units["real%d" % (index + 1)].get("rvgkBox", "")) != "":
				still_in_box += 1
		expect.call(still_in_box == 0, "整编释放后 19.Tk 不再留盒")
		expect.call(full_release.value.opening.units["real8"].get("fueled", false) == true,
			"Truck 释放后免费加满油")


## 3.5d A：只看堆内 combat unit，不看 mode；路径逐格触发；Kessel 供给单位不触发。
static func _test_auto_path(expect: Callable) -> void:
	var base := _box_state(5)
	for id: String in base.opening.units.keys():
		if id != "i1":
			base.opening.units.erase(id)
	base.opening.units["ax1"] = {"side": "axis", "definition": "land:id:3", "hex": "D60.24",
		"combat": true, "mode": "move", "currentRe": 1, "stepsLost": 0}
	var released := Rvgk.auto_release_path(base, _data(), ["D60.20"], ["ax1"])
	expect.call(str(released.opening.units["i1"].get("hex", "")) != "",
		"Move Mode 的轴心战斗单位途经 5 格圈也触发放出")
	expect.call(str(released.opening.units["i1"].get("rvgkBox", "")) == "",
		"触发后单位离开 RVGK 盒")
	var only_kessel := base.duplicate(true)
	only_kessel.opening.units["ax1"]["kesselSupplied"] = true
	var kessel_kept := Rvgk.auto_release_path(only_kessel, _data(), ["D60.20"], ["ax1"])
	expect.call(str(kessel_kept.opening.units["i1"].get("hex", "")) == "",
		"仅 Kessel 供给的轴心单位不触发")
	var stack := base.duplicate(true)
	stack.opening.units["ax0"] = {"side": "axis", "definition": "land:id:3", "hex": "D60.24",
		"combat": false, "mode": "combat", "currentRe": 1, "stepsLost": 0}
	var second := Rvgk.auto_release_path(stack, _data(), ["D60.20"], ["ax0", "ax1"])
	expect.call(str(second.opening.units["i1"].get("hex", "")) != "",
		"战斗单位在堆叠第二枚也触发")
	var endpoint_out := Rvgk.auto_release_path(base, _data(), ["D60.20", "D60.35"], ["ax1"])
	expect.call(str(endpoint_out.opening.units["i1"].get("hex", "")) != "",
		"路径穿过 5 格圈、终点在圈外仍触发")
	var no_cross := Rvgk.auto_release_path(base, _data(), ["D60.35"], ["ax1"])
	expect.call(str(no_cross.opening.units["i1"].get("hex", "")) == "",
		"路径未经过 5 格圈不触发")
	# 3.5d A 的入口在单位已落到终点之后才调用：起点必须由调用方按移动前格传入，
	# 若仍从盘面读 hex 就会把终点当成起点跳过，终点首次进入 5 格圈反而漏放。
	var entry := base.duplicate(true)
	for id: String in entry.opening.units.keys():
		if id != "i1" and id != "i2" and id != "ax1":
			entry.opening.units.erase(id)
	entry.opening.units["ax1"]["hex"] = "D60.20"
	var entry_only := Rvgk.auto_release_path(entry, _data(), ["D60.20"], ["ax1"], "soviet", "D60.35")
	expect.call(str(entry_only.opening.units["i1"].get("hex", "")) != "",
		"终点首次进入 5 格圈也整盒放出")
	var far_spot := 0
	for id: String in entry_only.opening.units:
		var placed: Dictionary = entry_only.opening.units[id]
		if str(placed.get("side", "")) != "soviet" or str(placed.get("hex", "")) == "":
			continue
		far_spot = maxi(far_spot, Rvgk._distance(MARKER_1, str(placed.hex)))
	expect.call(far_spot <= 3, "放出落点距标记不超过 3 格")
	var kept_in_box := 0
	for id: String in entry_only.opening.units:
		if str(entry_only.opening.units[id].get("rvgkBox", "")) == "RVGK-1":
			kept_in_box += 1
	expect.call(kept_in_box == 0, "触发后整盒放出，盒内不留成员")
	var origin_inside := entry.duplicate(true)
	origin_inside.opening.units["ax1"]["hex"] = "D60.26"
	var stayed_out := Rvgk.auto_release_path(origin_inside, _data(), ["D60.26"], ["ax1"], "soviet", "D60.20")
	expect.call(str(stayed_out.opening.units["i1"].get("hex", "")) == "",
		"起点在圈内、之后未再进圈不触发")


## 3.5d A：轴心战斗单位进入标记 5 格内即触发对应盒。
static func _test_auto_trigger(expect: Callable) -> void:
	var state := _box_state(5)
	expect.call(Rvgk.auto_boxes(state, _data(), "D60.20") == ["RVGK-1"],
		"轴心单位进 5 格内触发 RVGK-1")
	expect.call(Rvgk.auto_boxes(state, _data(), "D60.20", false).is_empty(),
		"非战斗单位经过不触发")
	expect.call(Rvgk.auto_boxes(state, _data(), "D60.26").is_empty(), "超出 5 格不触发")
	expect.call(Rvgk.auto_boxes(state, _data(), "B43.21").is_empty(),
		"RVGK-2 盒内没有单位时即便靠近也不触发")


## 3.5d B 的四条拒绝：同回合进出、未满员、落点太远、低于最低量。
static func _test_release_rejects(expect: Callable) -> void:
	var state := _box_state(5)
	var same_turn: Dictionary = state.duplicate(true)
	same_turn.opening.units["i4"]["rvgkTurn"] = 5
	expect.call(Rvgk.release(same_turn, _data(), "RVGK-1",
		[{"unitId": "i4", "hex": "D60.20"}], "soviet").ok == false,
		"本回合刚进盒的单位不能同回合放出")
	var reduced: Dictionary = state.duplicate(true)
	reduced.opening.units["i4"]["stepsLost"] = 1
	expect.call(Rvgk.release(reduced, _data(), "RVGK-1",
		[{"unitId": "i4", "hex": "D60.20"}], "soviet").ok == false, "未满员不能主动释放")
	expect.call(Rvgk.release(state, _data(), "RVGK-1",
		[{"unitId": "i4", "hex": "D60.26"}], "soviet").ok == false, "落点不得超出标记 5 格")
	var below: Dictionary = state.duplicate(true)
	for key: String in ["i1", "i2", "i3", "i4"]:
		below.opening.units[key]["rvgkTurn"] = 1
	expect.call(Rvgk.release(below, _data(), "RVGK-1",
		[{"unitId": "i1", "hex": "D60.20"}, {"unitId": "i2", "hex": "D60.20"},
			{"unitId": "i3", "hex": "D60.20"}, {"unitId": "i4", "hex": "D60.20"}],
		"soviet").ok == false, "释放后低于 3.5b 最低量要拒绝")
	expect.call(Rvgk.release(state, _data(), "RVGK-1",
		[{"unitId": "x9", "hex": "D60.20"}], "soviet").ok == false, "盒内没有的单位不能释放")
	# 3.5d B：落点必须是盘面格且不能是敌方占据格。
	var occupied_state: Dictionary = state.duplicate(true)
	occupied_state.opening.units["ax7"] = {"side": "axis", "definition": "land:id:3", "hex": "D60.20",
		"combat": true, "currentRe": 1, "stepsLost": 0}
	expect.call(Rvgk.release(occupied_state, _data(), "RVGK-1",
		[{"unitId": "i4", "hex": "D60.20"}], "soviet").ok == false, "敌方占据的格不能放")
	var holed := _data()
	(holed.view.hexLayout.hexes as Dictionary).erase("D60.20")
	expect.call(Rvgk.release(state, holed, "RVGK-1",
		[{"unitId": "i4", "hex": "D60.20"}], "soviet").ok == false, "格式对但图上没有的格不能放")
	expect.call(Rvgk.release(state, _data(), "RVGK-1",
		[{"unitId": "i4", "hex": "D60.20"}], "axis").ok == false, "轴心不能释放苏军 RVGK 盒")


## 3.5d B 成功路径：清盒字段、落点写进 hex、记一条释放日志；独立单位必须随坦克集团军 HQ。
static func _test_release_ok(expect: Callable) -> void:
	var state := _box_state(5)
	# 盒内 4 个步兵师，释放 i4 后剩 3，刚好守住最低量。
	var released: Dictionary = Rvgk.release(state, _data(), "RVGK-1",
		[{"unitId": "i4", "hex": "D60.20"}], "soviet")
	expect.call(released.ok, "满足条件时释放成功")
	expect.call(not released.value.opening.units["i4"].has("rvgkBox"), "释放后清掉盒字段")
	expect.call(str(released.value.opening.units["i4"].get("hex", "")) == "D60.20", "释放后落点写入 hex")
	expect.call((released.value.get("rvgk", {}) as Dictionary).get("releases", []).size() == 1,
		"释放记一条日志")
	# 坦克集团军 HQ 是唯一的 tank-army-hq，单独释放必然跌破最低量，故在豁免剧本下验证流程。
	var data := _data()
	data.view.scenario = {"rvgkMinimum": false}
	expect.call(Rvgk.release(_box_state(5), data, "RVGK-1",
		[{"unitId": "h1", "hex": "D60.20"}], "soviet").ok, "坦克集团军 HQ 可单独出盒")


## 3.5d A：整盒强制放出，落点必须在标记 3 格内，且不受最低量与满员限制。
static func _test_force_release(expect: Callable) -> void:
	var state := _box_state(5)
	var placements := []
	for id: String in Rvgk.box_units(state, "RVGK-1"):
		placements.append({"unitId": id, "hex": "D60.20"})
	var forced: Dictionary = Rvgk.force_release(state, _data(), "RVGK-1", placements, "soviet")
	expect.call(forced.ok, "敌方逼近时整盒放出成功")
	expect.call(Rvgk.box_units(forced.value, "RVGK-1").is_empty(), "强制放出后盒清空")
	expect.call(((forced.value.get("rvgk", {}) as Dictionary).get("releases", [])[0] as Dictionary)
		.get("forced", false) == true, "强制放出日志标 forced")
	var far: Dictionary = state.duplicate(true)
	var bad := []
	for id: String in Rvgk.box_units(far, "RVGK-1"):
		bad.append({"unitId": id, "hex": "D60.24"})
	expect.call(Rvgk.force_release(far, _data(), "RVGK-1", bad, "soviet").ok == false,
		"强制放出的落点也不得超出标记 3 格")


## 3.5a／3.5c–d 的半径跨 A/B/C/D 接缝：印刷格号在图上互不相邻，盘面却是拼起来的。
## 用 01 真实邻接表验证 C62.0 ↔ D1.1 为一格，并覆盖 10／20／5／3 格四种半径。
static func _test_seam_rings(expect: Callable) -> void:
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（RVGK 接缝）"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	expect.call(Rvgk.map_distance(data, "C62.0", "D1.1") == 1, "C62.0 与 D1.1 跨图按相邻格算")
	expect.call(Rvgk.map_distance(data, "A62.0", "B1.0") == 1, "A62.0 与 B1.0 跨图按相邻格算")
	expect.call(Rvgk._distance("C62.0", "D1.1") == 999, "印刷格距本身不跨图")
	var state := _box_state(5)
	state.opening.rvgkMarkers = {"rvgk-1": "C62.0"}
	# 10 格禁区：轴心战斗单位站在接缝另一侧也封锁标记格。
	var blocked := state.duplicate(true)
	blocked.opening.units["ax9"] = {"side": "axis", "definition": "land:id:3", "hex": "D1.1",
		"combat": true, "currentRe": 1, "stepsLost": 0}
	expect.call(not Rvgk._safe_from_axis(blocked, data, "C62.0"),
		"跨图相邻的轴心战斗单位同样封锁 10 格禁区")
	# 5 格主动释放的落点清单：跨过接缝的格照样列出，远处的不列。
	var spots := Rvgk.placed_hexes(state, data, "RVGK-1", Rvgk.RELEASE_RANGE, "soviet")
	var crossed := false
	for raw: Variant in spots:
		if str(raw).begins_with("D"):
			crossed = true
			break
	expect.call(crossed, "5 格落点清单跨到 D 图")
	var outside := ""
	for raw: Variant in spots:
		if Rvgk.map_distance(data, "C62.0", str(raw), 8) > Rvgk.RELEASE_RANGE:
			outside = str(raw)
			break
	expect.call(outside == "", "5 格落点清单里没有超距格")
	# 3 格强制放出：接缝附近取一格 3 格、一格 4 格。
	var three := ""
	var four := ""
	for hex: String in ["D1.1", "D1.2", "D2.0", "D2.1", "D2.2", "D3.0", "D3.1", "D1.3", "D1.4"]:
		var distance := Rvgk.map_distance(data, "C62.0", hex, 6)
		if distance == 3 and three == "":
			three = hex
		elif distance == 4 and four == "":
			four = hex
	expect.call(three != "" and four != "", "接缝附近能取到距标记 3 格与 4 格的跨图格")
	if three != "":
		var placements := []
		for id: String in Rvgk.box_units(state, "RVGK-1"):
			placements.append({"unitId": id, "hex": three})
		var forced: Dictionary = Rvgk.force_release(state, data, "RVGK-1", placements, "soviet")
		expect.call(forced.ok, forced.get("errorMessage", "3 格内的跨图落点可强制放出"))
	if four != "":
		var bad := []
		for id: String in Rvgk.box_units(state, "RVGK-1"):
			bad.append({"unitId": id, "hex": four})
		expect.call(not Rvgk.force_release(state, data, "RVGK-1", bad, "soviet").ok,
			"4 格的跨图落点不能强制放出")
	# 20 格入盒：接缝另一侧一格可入，超过 20 格不行。
	# 标记格用 B62.0：它在 01 的苏军补给源里能 trace（C62.0 不能，5.8b 会拒绝，见 _test_strategic_cost）。
	var enter_state := _box_state(5)
	enter_state.opening.rvgkMarkers = {"rvgk-1": "B62.0"}
	enter_state.opening.units["m1"] = {"side": "soviet", "definition": "land:id:2", "hex": "D62.33",
		"currentRe": 2, "stepsLost": 0}
	var entered: Dictionary = Rvgk.enter(enter_state, data, "RVGK-1", ["m1"], "soviet")
	expect.call(entered.ok, entered.get("errorMessage", "跨图相邻格可入盒"))
	var far := ""
	for hex: String in ["D60.19", "A30.30", "A1.0"]:
		if Rvgk.map_distance(data, "B62.0", hex, Rvgk.ENTER_RANGE) > Rvgk.ENTER_RANGE:
			far = hex
			break
	expect.call(far != "", "01 上能取到距标记超过 20 格的格")
	if far != "":
		var far_state := _box_state(5)
		far_state.opening.rvgkMarkers = {"rvgk-1": "B62.0"}
		far_state.opening.units["m1"] = {"side": "soviet", "definition": "land:id:2", "hex": far,
			"currentRe": 2, "stepsLost": 0}
		expect.call(not Rvgk.enter(far_state, data, "RVGK-1", ["m1"], "soviet").ok,
			"超过 20 格不能入盒")


## 3.5c：20 格内可入盒，超距拒绝，入盒记 rvgkTurn。
static func _test_enter(expect: Callable) -> void:
	var state := _box_state(5)
	state.opening.units["m1"] = {"side": "soviet", "definition": "land:id:2", "hex": "D60.24",
		"currentRe": 2, "stepsLost": 0}
	var entered: Dictionary = Rvgk.enter(state, _data(), "RVGK-1", ["m1"], "soviet")
	expect.call(entered.ok, "标记 5 格内可入盒")
	expect.call(str(entered.value.opening.units["m1"].get("rvgkBox", "")) == "RVGK-1", "入盒后记盒号")
	expect.call(int(entered.value.opening.units["m1"].get("rvgkTurn", 0)) == 5, "入盒记回合")
	state.opening.units["m2"] = {"side": "soviet", "definition": "land:id:2", "hex": "D82.19",
		"currentRe": 2, "stepsLost": 0}
	expect.call(Rvgk.enter(state, _data(), "RVGK-1", ["m2"], "soviet").ok == false,
		"超出 20 格不能入盒")


## 3.5c：入盒还要能用战略模式走到标记（5.8／5.8a），且只能从苏军增援阶段提交；
## 编内卡车保留当前载量，强制放出后可以把成员放回盒恢复最低保有量。
static func _test_enter_paths(expect: Callable) -> void:
	var data := _data()
	var state := _box_state(5)
	state.opening.units["m1"] = {"side": "soviet", "definition": "land:id:2", "hex": "D60.22",
		"currentRe": 2, "stepsLost": 0}
	var reached: Dictionary = Rvgk.enter(state, data, "RVGK-1", ["m1"], "soviet")
	expect.call(reached.ok, reached.get("errorMessage", "20 格内有战略路径可入盒"))
	var walled := state.duplicate(true)
	walled.opening.units["ax5"] = {"side": "axis", "definition": "land:id:3", "hex": "D60.20",
		"combat": true, "currentRe": 1, "stepsLost": 0}
	var denied: Dictionary = Rvgk.enter(walled, data, "RVGK-1", ["m1"], "soviet")
	expect.call(not denied.ok and str(denied.errorCode) == "campaign_rvgk_no_path",
		"只有距离、战略模式走不到要拒绝")
	var truck := _box_state(5)
	truck.opening.units["t1"] = {"side": "soviet", "definition": "transport:id:9", "hex": "D60.21",
		"currentRe": 1, "stepsLost": 0, "cargo": {"tokens": 2, "points": 3}}
	var loaded: Dictionary = Rvgk.enter(truck, data, "RVGK-1", ["t1"], "soviet")
	var kept_tokens := int((loaded.value.opening.units["t1"].get("cargo", {}) as Dictionary)
		.get("tokens", 0)) if loaded.ok else -1
	expect.call(loaded.ok and kept_tokens == 2, "编内卡车进盒保留当前载量")
	var partial := _box_state(5)
	partial.opening.units["p1"] = {"side": "soviet", "definition": "formation:id:1", "hex": "D60.21",
		"formation": "F9", "currentRe": 4, "stepsLost": 0}
	partial.opening.units["p2"] = {"side": "soviet", "definition": "formation:id:1", "hex": "D82.19",
		"formation": "F9", "currentRe": 4, "stepsLost": 0}
	expect.call(not Rvgk.enter(partial, data, "RVGK-1", ["p1"], "soviet").ok,
		"编队部分成员不能单独进盒")
	var moving := state.duplicate(true)
	moving.cursor = {"turn": 5, "first": "soviet", "phasing": "soviet", "phase": "movement"}
	var wrong_phase: Dictionary = CampaignReinforcement.apply(moving, "soviet",
		{"type": CampaignReinforcement.ENTER_RVGK, "boxId": "RVGK-1", "unitIds": ["m1"]}, data)
	expect.call(not wrong_phase.ok and str(wrong_phase.errorCode) == "campaign_reinforcement_not_due",
		"非增援阶段不能提交入盒")
	# 3.5d A 强制放出后，3.5c 允许把成员放回盒，最低保有量随之恢复。
	var placements := []
	for id: String in Rvgk.box_units(state, "RVGK-1"):
		placements.append({"unitId": id, "hex": "D60.20"})
	var emptied: Dictionary = Rvgk.force_release(state, data, "RVGK-1", placements, "soviet")
	expect.call(emptied.ok and Rvgk.box_units(emptied.value, "RVGK-1").is_empty(), "强制放出后盒清空")
	var back_ids := []
	for entry: Dictionary in placements:
		back_ids.append(str(entry.unitId))
	var restored: Dictionary = Rvgk.enter(emptied.value, data, "RVGK-1", back_ids, "soviet")
	expect.call(restored.ok, restored.get("errorMessage", "强制放出后可把成员整编放回盒"))
	var report := Rvgk.minimums(restored.value, data)
	expect.call(int((report["tank-mech-corps"] as Dictionary).get("have", -1)) == 6,
		"放回后坦克军保有量恢复")


## 3.5a D：轴心只看到标记与"隐藏"，苏军看到 Ready / Rebuilding 两节。
static func _test_contents(expect: Callable) -> void:
	var state := _box_state(5)
	var reduced: Dictionary = state.opening.units["i4"]
	reduced["stepsLost"] = 2
	state.opening.units["i4"] = reduced
	expect.call(int(state.opening.units["i4"].get("stepsLost", -1)) == 2, "夹具 i4 已设缺步（%d）"
		% int(state.opening.units["i4"].get("stepsLost", -1)))
	var axis := Rvgk.contents(state, _data(), "axis")
	expect.call(bool(axis.get("hidden", false)), "轴心拿到的整体是隐藏")
	expect.call(bool(axis.boxes["RVGK-1"].get("hidden", false)), "RVGK-1 对轴心隐藏")
	expect.call(not axis.boxes["RVGK-1"].has("ready"), "轴心拿不到盒内单位清单")
	expect.call(str(axis.boxes["RVGK-1"].get("marker", "")) == MARKER_1, "轴心仍能看到标记位置")
	var soviet := Rvgk.contents(state, _data(), "soviet")
	expect.call(not bool(soviet.get("hidden", true)), "苏军不隐藏")
	expect.call((soviet.boxes["RVGK-1"].get("ready", []) as Array).size() == 13,
		"满员单位归入 Ready 节（%d）" % (soviet.boxes["RVGK-1"].get("ready", []) as Array).size())
	expect.call((soviet.boxes["RVGK-1"].get("rebuilding", []) as Array).size() == 1,
		"缺步的单位归入 Rebuilding 节（%d）" % (soviet.boxes["RVGK-1"].get("rebuilding", []) as Array).size())


## 3.5a：只能沿苏方铁路、停在可卸车且属于指定图的格，全程离轴心战斗单位 10 格以外。
static func _test_marker_move(expect: Callable) -> void:
	var state := _box_state(5)
	var data := _data()
	var ok: Dictionary = Rvgk.marker_move_check(state, data, "RVGK-1", [MARKER_1, "D60.20"])
	expect.call(ok.ok, "沿铁路到可卸车的相邻格可走")
	expect.call(int(ok.get("cost", 0)) == Rvgk.RAIL_COST_RE, "标记铁路移动报 5 RE")
	var not_rail: Dictionary = Rvgk.marker_move_check(state, data, "RVGK-1", [MARKER_1, "D60.22"])
	expect.call(not_rail.errorCode == "campaign_rvgk_marker_rail", "无铁路边的格不能走")
	var not_city: Dictionary = Rvgk.marker_move_check(state, data, "RVGK-1",
		[MARKER_1, "D60.20", "D60.21", "D60.22"])
	expect.call(not_city.errorCode == "campaign_rvgk_marker_detrain", "终点不是可卸车格要拒绝")
	var b_ok: Dictionary = Rvgk.marker_move_check(state, data, "RVGK-2", [MARKER_2, "B43.21"])
	expect.call(b_ok.ok, "RVGK-2 在 B 图沿铁路到可卸车格可走")
	var marker2: Dictionary = Rvgk.marker_move_check(state, data, "RVGK-1", [MARKER_1, "B43.21"])
	expect.call(marker2.errorCode == "campaign_rvgk_marker_map", "RVGK-1 不能停在 A/B 图")
	var blocked := _box_state(5)
	blocked.opening.units["ax1"] = {"side": "axis", "definition": "land:id:3", "hex": "D60.25",
		"currentRe": 2, "stepsLost": 0, "combat": true, "mode": "combat"}
	expect.call(Rvgk.marker_move_check(blocked, data, "RVGK-1", [MARKER_1, "D60.20"]).errorCode \
		== "campaign_rvgk_marker_axis", "轴心战斗单位 10 格内禁止")
	blocked.opening.units["ax1"]["mode"] = "move"
	expect.call(Rvgk.marker_move_check(blocked, data, "RVGK-1", [MARKER_1, "D60.20"]).errorCode \
		== "campaign_rvgk_marker_axis", "Move Mode 的轴心战斗单位仍构成禁区")
	blocked.opening.units["ax1"]["mode"] = "combat"
	blocked.opening.units["ax1"]["combat"] = false
	expect.call(Rvgk.marker_move_check(blocked, data, "RVGK-1", [MARKER_1, "D60.20"]).ok,
		"combat 模式的非战斗单位不构成禁区")
	blocked.opening.units["ax1"]["combat"] = true
	blocked.opening.units["ax1"]["kesselSupplied"] = true
	expect.call(Rvgk.marker_move_check(blocked, data, "RVGK-1", [MARKER_1, "D60.20"]).ok,
		"Kessel 供给的轴心战斗单位不构成禁区")
	blocked.opening.units["ax1"].erase("kesselSupplied")
	blocked.opening.units["ax1"]["outOfSupply"] = true
	expect.call(Rvgk.marker_move_check(blocked, data, "RVGK-1", [MARKER_1, "D60.20"]).errorCode \
		== "campaign_rvgk_marker_axis", "断补的普通轴心战斗单位仍构成禁区")
	blocked.opening.units["ax1"].erase("outOfSupply")
	blocked.opening.units["ax1"]["hex"] = "D60.35"
	expect.call(Rvgk.marker_move_check(blocked, data, "RVGK-1", [MARKER_1, "D60.20"]).ok,
		"超过 10 格不拦")
	var kessel_hq := _box_state(5)
	kessel_hq.opening.units["axk"] = {"side": "axis", "kind": "hq", "hqKind": "kessel",
		"combat": true, "definition": "hq:id:4", "hex": "D60.25", "currentRe": 1,
		"headquarters": {"kessel": true}}
	expect.call(Rvgk.marker_move_check(kessel_hq, data, "RVGK-1", [MARKER_1, "D60.20"]).errorCode \
		== "campaign_rvgk_marker_axis", "Kessel HQ 自身仍构成禁区")
	var moved: Dictionary = Rvgk.marker_move(state, data, "RVGK-1", [MARKER_1, "D60.20"])
	expect.call(moved.ok, "标记铁路移动成功")
	expect.call(str(moved.value.opening.rvgkMarkers["rvgk-1"]) == "D60.20", "标记位置写回数据")
	expect.call(str(state.opening.rvgkMarkers["rvgk-1"]) == MARKER_1, "移动不改原状态")
	expect.call(float(moved.value.get("railTransport", {}).get("used", 0.0)) == 5.0,
		"标记移动按 §13.3a 扣 5 RE 运力")
	expect.call(str(moved.value.get("railTransport", {}).get("side", "")) == "soviet",
		"运力记在苏军账上")


## TTW 3.5c / OCS 5.8：入盒要能用战略模式真走到标记——地形取费与战略 MA 都要算。
static func _test_strategic_cost(expect: Callable) -> void:
	var data := _data()
	var state := _box_state(5)
	state.opening.units["w1"] = {"side": "soviet", "definition": "land:id:2", "hex": "D60.22",
		"currentRe": 2, "stepsLost": 0, "allowance": 6, "mobility": "wheel"}
	var fine: Dictionary = Rvgk.enter(state, data, "RVGK-1", ["w1"], "soviet")
	expect.call(fine.ok, fine.get("errorMessage", "战略 MA 够时可用战略模式入盒"))
	var tired: Dictionary = state.duplicate(true)
	tired.opening.units["w1"]["allowance"] = 0.5
	var short: Dictionary = Rvgk.enter(tired, data, "RVGK-1", ["w1"], "soviet")
	expect.call(not short.ok and str(short.errorCode) == "campaign_rvgk_no_path",
		"战略 MP 不足要拒绝入盒（%s）" % str(short.get("errorCode", "")))
	var rugged := _data()
	rugged.view.mapGraph.terrains["D60.21"] = ["Mountain"]
	rugged.view.mapGraph.terrains["D60.22"] = ["Mountain"]
	rugged.view.mapGraph.edges.erase("D60.21|D60.22")
	var denied: Dictionary = Rvgk.enter(state, rugged, "RVGK-1", ["w1"], "soviet")
	expect.call(not denied.ok and str(denied.errorCode) == "campaign_rvgk_no_path",
		"地形禁行的格边要拒绝入盒（%s）" % str(denied.get("errorCode", "")))
	# OCS 5.8b：战略模式永远吃不到图上补给，必须在“当前拥有追溯补给”的格内结束移动。
	# 入盒终点是标记格，标记格没有 trace 时整批都不许入。
	var starved := _data()
	starved.view.supplySources = {"soviet": ["D60.35"]}
	starved.view.firstTurn = {"ground": "dry"}
	starved.deployment = {"controlSites": {}, "frontControl": {}}
	var starved_enter: Dictionary = Rvgk.enter(state, starved, "RVGK-1", ["w1"], "soviet")
	expect.call(not starved_enter.ok and str(starved_enter.errorCode) == "campaign_rvgk_marker_no_trace",
		"标记格没有追溯补给要拒绝入盒（%s）" % str(starved_enter.get("errorCode", "")))
	# TTW 3.5c：整编必须一起进，所以只要有一枚走不到（出了 20 格），整批都不能入盒。
	var split := _box_state(5)
	for id: String in ["w1", "w2"]:
		split.opening.units[id] = {"side": "soviet", "definition": "land:id:2", "formation": "9.Tk",
			"hex": "D60.22", "currentRe": 2, "stepsLost": 0, "allowance": 6, "mobility": "wheel"}
	split.opening.units["w2"]["hex"] = "D82.19"
	var gapped: Dictionary = Rvgk.enter(split, data, "RVGK-1", ["w1", "w2"], "soviet")
	expect.call(not gapped.ok and str(gapped.errorCode) == "campaign_rvgk_too_far",
		"整编里有一枚超出 20 格时整批拒绝（%s）" % str(gapped.get("errorCode", "")))
	var near := split.duplicate(true)
	near.opening.units["w2"]["hex"] = "D60.21"
	expect.call(Rvgk.enter(near, data, "RVGK-1", ["w1", "w2"], "soviet").ok,
		"两枚都在 20 格内时整编可一起入盒")


## TTW 3.5d-B / OCS 12.5c-C：主动释放的免费油只在本阶段有效。
static func _test_release_fuel_phase(expect: Callable) -> void:
	var data := _data()
	var state := _box_state(5)
	state.opening.units["m1"] = {"side": "soviet", "definition": "land:id:2", "hex": "",
		"rvgkBox": "RVGK-1", "rvgkTurn": 1, "currentRe": 2, "stepsLost": 0, "mobility": "wheel"}
	var released: Dictionary = Rvgk.release(state, data, "RVGK-1",
		[{"unitId": "m1", "hex": "D60.20"}], "soviet")
	expect.call(released.ok, released.get("errorMessage", "盒子里的轮式师可主动释放"))
	if not released.ok:
		return
	var unit: Dictionary = released.value.opening.units["m1"]
	expect.call(unit.get("fueled") == true, "释放后免费加油")
	expect.call(str(unit.get("fueledPhase", "")) != "", "免费油带阶段戳")
	expect.call(SeriesFuel.has_phase_fuel(released.value.duplicate(true), unit),
		"释放当阶段这口油有效")
	var later: Dictionary = released.value.duplicate(true)
	later.cursor = {"first": "soviet", "phasing": "soviet", "phase": "exploitation"}
	later.erase("movementSegment")
	later.lateTurnSegment = "movement"
	expect.call(not SeriesFuel.has_phase_fuel(later, later.opening.units["m1"]),
		"进入进击阶段后免费油失效")


## TTW 3.5b/3.5d-A：缺口在、且有能整编入盒的编队时，增援不得先关；敌人逼到门口时先让路。
static func _test_minimum_due(expect: Callable) -> void:
	var data := _data()
	var state := _box_state(5)
	expect.call(Rvgk.minimum_due(state, data) == "", "达标时不拦增援收口")
	var short := state.duplicate(true)
	short.opening.units.erase("f6")
	expect.call(Rvgk.minimum_due(short, data) == "", "有缺口但盘上没有合格编队时不拦")
	for index in range(2):
		short.opening.units["r%d" % (index + 1)] = {"side": "soviet", "kind": "land",
			"definition": "formation:id:1", "formation": "6.Tk",
			"hex": "D60.22" if index == 0 else "D60.21",
			"currentRe": 4, "printedRe": 4, "stepsLost": 0}
	expect.call(Rvgk.minimum_due(short, data) != "",
		"缺口在且有整编可补时要先补足最低保有量")
	var threatened := short.duplicate(true)
	threatened.opening.units["ax9"] = {"side": "axis", "definition": "land:id:3", "hex": "D60.23",
		"combat": true, "currentRe": 1, "stepsLost": 0}
	expect.call(Rvgk.minimum_due(threatened, data) == "", "敌人逼近时先处理威胁，最低量随后再补")


static func _data() -> Dictionary:
	return {
		"view": {
			"scenario": {"rvgkMinimum": true},
			"catalog": {"definitions": {
				"formation:id:1": {"name": "Sov 9.Tk Corps", "kind": "formation", "category": "armor"},
				"formation:id:6": {"name": "Sov 1.Gd Cav Corps", "kind": "formation", "category": "cav"},
				"land:id:2": {"name": "Sov 117 Gd Rifle Div", "kind": "land", "category": "infantry"},
				"land:id:5": {"name": "Sov 12 Arty Div", "kind": "land", "category": "arty"},
				"land:id:3": {"name": "Sov 141 Tk Bn", "kind": "land", "category": "armor"},
				"transport:id:9": {"name": "Sov 19.Tk Truck", "kind": "land", "category": "transport"},
				"hq:id:4": {"name": "Sov HQ 1st Tank Army", "kind": "hq", "hqKind": "tank_army"},
			}},
			"hexLayout": {"hexes": {
				"D60.19": true, "D60.20": true, "D60.21": true, "D60.22": true,
				"D60.23": true, "D60.24": true, "D60.26": true, "D60.35": true,
				"B43.20": true, "B43.21": true, "D82.19": true,
			}},
			"mapGraph": {
				"neighbors": {
					"D60.19": ["D60.20"], "D60.20": ["D60.19", "D60.21"],
					"D60.21": ["D60.20", "D60.22"], "D60.22": ["D60.21"],
					"B43.20": ["B43.21"], "B43.21": ["B43.20"],
				},
				"edges": {
					"D60.19|D60.20": {"rail": "single"},
					"D60.20|D60.21": {"rail": "single"},
					"D60.21|D60.22": {"rail": "single"},
					"B43.20|B43.21": {"rail": "single"},
				},
				"railGauge": {
					"D60.19|D60.20": "broad", "D60.20|D60.21": "broad",
					"D60.21|D60.22": "broad", "B43.20|B43.21": "broad",
				},
				"cities": {"D60.20": {"name": "Test"}, "B43.21": {"name": "Test"}},
				"terrains": {"D60.19": ["Open"], "D60.20": ["Open"], "D60.21": ["Open"],
					"D60.22": ["Open"], "D60.23": ["Open"], "D60.24": ["Open"],
					"B43.20": ["Open"], "B43.21": ["Open"], "D82.19": ["Open"]},
			},
		},
		# 剧本初设（恒定）：3.5b 可补量的上限就按这里算，不随玩家调动浮动。
		"opening": {"units": _opening_units()},
	}


## 13 个刚好达标的盒内单位（RVGK-1），外加一个待释放的满员步兵师 i4。
static func _box_state(turn: int) -> Dictionary:
	var units := _opening_units()
	return {"turn": turn,
		"cursor": {"first": "soviet", "phasing": "soviet", "phase": "movement"},
		"opening": {"units": units,
			"rvgkMarkers": {"rvgk-1": MARKER_1, "rvgk-2": MARKER_2}}}


## 剧本初设口径的盒内容：3.5b 五档都刚好够格，供“可补量封顶”用例使用。
static func _opening_units() -> Dictionary:
	var units := {}
	for index in range(6):
		var id := "f%d" % (index + 1)
		units[id] = {"side": "soviet", "definition": "formation:id:1", "hex": "",
			"rvgkBox": "RVGK-1", "rvgkTurn": 1, "currentRe": 4, "stepsLost": 0}
	units["c1"] = {"side": "soviet", "definition": "formation:id:6", "hex": "",
		"rvgkBox": "RVGK-1", "rvgkTurn": 1, "currentRe": 3, "stepsLost": 0}
	for index in range(2):
		units["a%d" % (index + 1)] = {"side": "soviet", "definition": "land:id:5", "hex": "",
			"rvgkBox": "RVGK-1", "rvgkTurn": 1, "currentRe": 2, "stepsLost": 0}
	for index in range(4):
		units["i%d" % (index + 1)] = {"side": "soviet", "definition": "land:id:2", "hex": "",
			"rvgkBox": "RVGK-1", "rvgkTurn": 1, "currentRe": 2, "stepsLost": 0}
	units["h1"] = {"side": "soviet", "definition": "hq:id:4", "hex": "",
		"rvgkBox": "RVGK-1", "rvgkTurn": 1, "currentRe": 1, "stepsLost": 0}
	return units
