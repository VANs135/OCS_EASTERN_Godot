extends RefCounted

## TTW 2.4a：要塞城的唯一证据是开局盘上的要塞单位（`fortress_defense`），
## `opening.fortresses` 按城名登记全城格：03 = Tarnopol/Chernovtsy/Iasi/Odessa，
## 05 = Tarnopol/Chernovtsy，06 = Iasi/Odessa，07 = Tarnopol；01 的 Poltava/Homostayivka 不变。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Fortress := preload("res://works/third-winter/rules/campaign_fortress.gd")
const Rail := preload("res://works/third-winter/rules/campaign_rail_transport.gd")

const PACK_REL := "works/third-winter/data/packs/%s"
const EXPECTED := [
	{"file": "03-opening-data.json", "id": "03-red-thunder",
		"cities": {"Tarnopol": 1, "Chernovtsy": 2, "Iasi": 2, "Odessa": 3}},
	{"file": "05-opening-data.json", "id": "05-ii-ss-pz-corps-strike",
		"cities": {"Tarnopol": 1, "Chernovtsy": 2}},
	{"file": "06-opening-data.json", "id": "06-rumanian-finish",
		"cities": {"Iasi": 2, "Odessa": 3}},
	{"file": "07-opening-data.json", "id": "07-hubes-pocket",
		"cities": {"Tarnopol": 1}},
]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for row: Dictionary in EXPECTED:
		var state := _state(str(row.file), str(row.id), expect)
		if state.is_empty():
			continue
		_check_cities(state, str(row.id), row.cities as Dictionary, expect)
	_test_opening_fortresses(expect)
	_test_exit_and_declare(expect)
	_test_fortress_pools(expect)


static func _check_cities(state: Dictionary, label: String, expected: Dictionary,
		expect: Callable) -> void:
	var fortresses: Array = state.opening.get("fortresses", [])
	expect.call(fortresses.size() == expected.size(), "%s 要塞城数量 %d" % [label, expected.size()])
	var by_city := {}
	for raw: Variant in fortresses:
		if raw is Dictionary:
			by_city[str((raw as Dictionary).get("city", ""))] = (raw as Dictionary).get("hexes", [])
	for city: String in expected:
		expect.call(by_city.has(city), "%s 要塞含 %s" % [label, city])
		if by_city.has(city):
			expect.call((by_city[city] as Array).size() == int(expected[city]),
				"%s %s 覆盖全部城格" % [label, city])
			expect.call(not Fortress.city_hexes_at(state, str((by_city[city] as Array)[0])).is_empty(),
				"%s %s 首格识别为要塞格" % [label, city])


## 01 走显式登记，不能被推导覆盖或去重掉。
static func _test_opening_fortresses(expect: Callable) -> void:
	var state := _state("01-opening-data.json", "01-dnepr-battles", expect)
	if state.is_empty():
		return
	var fortresses: Array = state.opening.get("fortresses", [])
	expect.call(fortresses.size() == 2, "01 两座要塞不变")
	var by_city := {}
	for raw: Variant in fortresses:
		by_city[str((raw as Dictionary).get("city", ""))] = (raw as Dictionary).get("hexes", [])
	expect.call((by_city.get("Poltava", []) as Array).size() == 2, "01 Poltava 两格")
	expect.call((by_city.get("Homostayivka", []) as Array).size() == 1, "01 Homostayivka 一格")


## 城内轴心单位不得自愿出城，但可以在同城别的格间移动；已是要塞的城市不能再宣布。
static func _test_exit_and_declare(expect: Callable) -> void:
	var state := _state("06-opening-data.json", "06-rumanian-finish", expect)
	if state.is_empty():
		return
	var odessa := Fortress.city_hexes_at(state, "C55.4")
	expect.call(odessa.size() == 3, "06 Odessa 三格连通")
	var unit_id := _axis_unit_at(state, "C55.4")
	expect.call(unit_id != "", "06 Odessa 有轴心单位")
	if unit_id != "":
		expect.call(Fortress.exit_refusal(state, unit_id, "C55.4", "C55.5") == "",
			"城内换格不算出城")
		expect.call(Fortress.exit_refusal(state, unit_id, "C55.4", "C54.4") == "fortress_city_no_exit",
			"出城被拒")
	# 2.4a 原文「even by rail」：要塞城内的轴心单位也不能以铁路出城。
	if unit_id != "":
		var railed: Dictionary = state.duplicate(true)
		railed["cursor"] = {"phase": "movement", "phasing": "axis"}
		railed["railTransport"] = {"aboard": [unit_id]}
		var out := Rail._move(railed, "axis", {"unitId": unit_id, "path": ["C54.4"]},
			_data("06-opening-data.json", "06-rumanian-finish"))
		expect.call(not out.ok and str(out.get("errorCode", "")) == "fortress_city_no_exit",
			"要塞城内不能以铁路出城")
		var inside := Rail._move(railed, "axis", {"unitId": unit_id, "path": ["C55.5"]},
			_data("06-opening-data.json", "06-rumanian-finish"))
		expect.call(str(inside.get("errorCode", "")) != "fortress_city_no_exit",
			"城内换格不撞要塞出城限制")
	var again := Fortress.apply(state, "axis", {"type": Fortress.TYPE_DECLARE,
		"city": "Iasi", "hex": "C26.20", "fortress": "german"}, _data("06-opening-data.json",
		"06-rumanian-finish"))
	expect.call(not again.ok and str(again.get("errorCode", "")) == "fortress_exists",
		"已宣布要塞不能重复宣布")
	# 2.4a：要塞状态持续到该城每格均苏控；部分格失守仍算要塞，全城苏控后城格不再算堡垒格。
	# 06 开局 C56.4 已在苏军手里，所以只留一格给轴心即「部分失守」。
	var partial: Dictionary = state.duplicate(true)
	var control: Dictionary = (partial.opening.get("hexControl", {}) as Dictionary).duplicate(true)
	for index in odessa.size() - 1:
		control[str(odessa[index])] = "soviet"
	# 06 开局 C56.4 已在苏军手里，只留一格给轴心即「部分失守」。
	control[str(odessa[1])] = "axis"
	partial.opening["hexControl"] = control
	expect.call(Fortress.city_hexes_at(partial, str(odessa[1])).size() == odessa.size(),
		"只丢一部分城格仍是要塞")
	var all_soviet: Dictionary = state.duplicate(true)
	var control_all: Dictionary = (all_soviet.opening.get("hexControl", {}) as Dictionary).duplicate(true)
	for hex: Variant in odessa:
		control_all[str(hex)] = "soviet"
	all_soviet.opening["hexControl"] = control_all
	expect.call(Fortress.city_hexes_at(all_soviet, "C55.4").is_empty(),
		"全城苏控后要塞状态终止")
	if unit_id != "":
		expect.call(Fortress.exit_refusal(all_soviet, unit_id, "C55.4", "C54.4") == "",
			"要塞终止后不再限制出城")


## 2.4a 要塞池：02 p.11 = 8 German + 1 Rum 可用；05 p.41 = 已宣布 2 German，
## 另 1 German 可用。模板缺失会让宣布入口直接不可用。
static func _test_fortress_pools(expect: Callable) -> void:
	var state_02 := _state("02-opening-data.json", "02-gotterdammerung", expect)
	if not state_02.is_empty():
		var data_02 := _data("02-opening-data.json", "02-gotterdammerung")
		expect.call(Fortress._available(state_02, data_02, "german").size() == 8,
			"02 德军要塞池 8 枚")
		expect.call(Fortress._available(state_02, data_02, "rumanian").size() == 1,
			"02 罗军要塞池 1 枚")
	var state_05 := _state("05-opening-data.json", "05-ii-ss-pz-corps-strike", expect)
	if not state_05.is_empty():
		var data_05 := _data("05-opening-data.json", "05-ii-ss-pz-corps-strike")
		expect.call(Fortress._available(state_05, data_05, "german").size() == 1,
			"05 德军要塞池剩 1 枚")
		expect.call(Fortress._available(state_05, data_05, "rumanian").is_empty(),
			"05 无罗军要塞池")


static func _axis_unit_at(state: Dictionary, hex: String) -> String:
	for id: String in (state.opening.get("units", {}) as Dictionary):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) == "axis" and str(unit.get("hex", "")) == hex:
			return id
	return ""


static func _state(file: String, id: String, expect: Callable) -> Dictionary:
	var bundle := ScorpionData.read_for(PACK_REL % file, id)
	expect.call(bundle.ok, "%s 数据包可读" % id)
	if not bundle.ok:
		return {}
	var data: Dictionary = bundle.value
	var made := Campaign.create_record(data.opening, 9.0, data)
	expect.call(made.ok, "%s 可建盘" % id)
	if not made.ok:
		return {}
	return made.value.state


static func _data(file: String, id: String) -> Dictionary:
	var bundle := ScorpionData.read_for(PACK_REL % file, id)
	return bundle.value if bundle.ok else {}