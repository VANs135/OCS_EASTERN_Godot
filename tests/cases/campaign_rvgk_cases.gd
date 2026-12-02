extends RefCounted

## 作品层 RVGK（`works/third-winter/rules/campaign_rvgk.gd`）：TTW 3.5b 最低保有量、
## 3.5c 入盒、3.5d A 敌方逼近强制放出与 B 移动阶段主动释放。
## 用例只钉判定，不跑整条回合链。

const Rvgk := preload("res://works/third-winter/rules/campaign_rvgk.gd")

const MARKER_1 := "D60.19"
const MARKER_2 := "B43.20"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_classes(expect)
	_test_distance(expect)
	_test_minimums(expect)
	_test_minimum_exempt(expect)
	_test_auto_trigger(expect)
	_test_release_rejects(expect)
	_test_release_ok(expect)
	_test_force_release(expect)
	_test_enter(expect)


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
				"hq:id:4": {"name": "Sov HQ 1st Tank Army", "kind": "hq", "hqKind": "tank_army"},
			}},
			"mapGraph": {"terrains": {
				"D60.19": true, "D60.20": true, "D60.21": true, "D60.22": true,
				"D60.23": true, "D60.24": true, "D60.26": true, "B43.21": true, "D80.19": true,
			}},
		},
	}


## 13 个刚好达标的盒内单位（RVGK-1），外加一个待释放的满员步兵师 i4。
static func _box_state(turn: int) -> Dictionary:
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
	return {"turn": turn, "opening": {"units": units,
		"rvgkMarkers": {"rvgk-1": MARKER_1, "rvgk-2": MARKER_2}}}
