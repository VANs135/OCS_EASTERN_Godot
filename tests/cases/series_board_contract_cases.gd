extends RefCounted

## 条款：无（校验通规盘面契约层 `scripts/rules/series/contracts/board.gd`）。
## 用例只喂最小字典，不读作品盘面；目的是把 L1 依赖的键面钉死。

const Board := preload("res://scripts/rules/series/contracts/board.gd")


static func _good_state() -> Dictionary:
	return {
		"units": [],
		"dumps": {},
		"cursor": {"turn": 1, "phasing": "axis", "phase": "movement"},
	}


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_validate_ok(expect)
	_test_validate_failures(expect)
	_test_accessors(expect)
	_test_phase_stamp(expect)
	_test_distance(expect)


static func _test_validate_ok(expect: Callable) -> void:
	var result := Board.validate(_good_state())
	expect.call(result.ok, "最小合法 state 通过契约校验")
	expect.call((result.violations as Array).is_empty(), "合法 state 无违规项")

	var full := _good_state()
	full["airBases"] = [{"side": "axis", "kind": "hex", "hex": "A.1", "level": 2}]
	full["airHistory"] = []
	full["weather"] = {"ground": "dry"}
	expect.call(Board.validate(full).ok, "带可选键的 state 也通过")


static func _test_validate_failures(expect: Callable) -> void:
	var missing := _good_state()
	missing.erase("units")
	var r1 := Board.validate(missing)
	expect.call(not r1.ok, "缺 units 被判违规")
	expect.call(_has_path(r1, "units"), "违规项指向 units")

	var wrong := _good_state()
	wrong["units"] = "abc"
	expect.call(not Board.validate(wrong).ok, "units 既非数组也非字典被判违规")

	var dict_units := _good_state()
	dict_units["units"] = {"transport:axis:1": {"side": "axis", "hex": "A.1"}}
	expect.call(Board.validate(dict_units).ok, "字典形 units 是合法形状")

	var bad_dict_unit := _good_state()
	bad_dict_unit["units"] = {"transport:axis:1": {"hex": "A.1"}}
	expect.call(not Board.validate(bad_dict_unit).ok, "字典形单位缺 side 被判违规")

	var bad_dump_id := _good_state()
	bad_dump_id["dumps"] = {"axis/A.1": {"side": "axis", "location": "on-map", "tokens": 3}}
	expect.call(not Board.validate(bad_dump_id).ok, "补给站 id 形状不合被判违规")

	var bad_tokens := _good_state()
	bad_tokens["dumps"] = {"axis:hex:A.1": {"side": "axis", "location": "on-map", "tokens": "3"}}
	expect.call(not Board.validate(bad_tokens).ok, "tokens 不是数字被判违规")

	var bad_cursor := _good_state()
	bad_cursor["cursor"] = {"turn": 1, "phasing": "axis"}
	expect.call(not Board.validate(bad_cursor).ok, "游标缺 phase 被判违规")

	var bad_unit := _good_state()
	bad_unit["units"] = [{"id": "u1"}]
	expect.call(not Board.validate(bad_unit).ok, "单位缺 side 被判违规")

	expect.call(not Board.validate("不是字典").ok, "非字典 state 直接被拒")


static func _test_accessors(expect: Callable) -> void:
	expect.call(Board.dump_id("axis", "A.1") == "axis:hex:A.1", "地图格补给站 id 为 side:hex:hex")
	expect.call(Board.dump_id_off_map("soviet", "East") == "soviet:off-map:East", "图外点 id 为 side:off-map:name")
	var parts := Board.dump_parts("axis:hex:A.1")
	expect.call(str(parts.get("side", "")) == "axis" and str(parts.get("hex", "")) == "A.1", "id 可拆回 side 与 hex")
	expect.call(Board.dump_parts("garbage").is_empty(), "形状不合的 id 拆出空字典")

	var dump_state := _good_state()
	dump_state["dumps"] = {"axis:hex:A.1": {"side": "axis", "location": "hex", "tokens": 3}}
	expect.call(int(Board.dump_at(dump_state, "axis", "A.1").get("tokens", 0)) == 3, "按方与格取到补给站")
	expect.call(Board.dump_at(dump_state, "axis", "Z.9").is_empty(), "空格没有补给站")
	expect.call(Board.dump_at(dump_state, "soviet", "A.1").is_empty(), "异方取不到补给站")
	expect.call(Board.dump_at({"dumps": 3}, "axis", "A.1").is_empty(), "dumps 形不对时给空字典")

	var state := _good_state()
	state["units"] = [
		{"id": "a1", "side": "axis", "hex": "A.1"},
		{"id": "s1", "side": "soviet", "hex": "A.1"},
		{"id": "a2", "side": "axis", "hex": "B.2"},
	]
	expect.call(Board.units(state).size() == 3, "units 访问器返回全部单位")
	expect.call(Board.units_of(state, "axis").size() == 2, "按方筛出两个单位")
	expect.call(Board.units_at(state, "axis", "A.1").size() == 1, "同格同方只有一枚")
	expect.call(Board.units_at(state, "soviet", "B.2").is_empty(), "异格不串味")

	var bases := [{"side": "axis", "kind": "hex", "hex": "A.1"}, {"side": "axis", "kind": "off-map-air"}]
	state["airBases"] = bases
	expect.call(Board.air_bases_of(state, "axis").size() == 2, "空军基地按方筛选")
	expect.call(str(Board.air_base_at(state, "axis", "A.1").get("hex", "")) == "A.1", "按格取基地")
	expect.call(Board.air_base_at(state, "axis", "Z.9").is_empty(), "空格没有基地")

	var dict_state := _good_state()
	dict_state["units"] = {"u9": {"side": "axis", "hex": "C.3"}}
	expect.call(Board.unit_rows(dict_state).size() == 1, "字典形 units 也给出行视图")
	expect.call(str(Board.unit_by_id(dict_state, "u9").get("hex", "")) == "C.3", "按 id 直接取到单位")
	expect.call(Board.unit_by_id(state, "a1").get("side", "") == "axis", "数组形按 id 也能取到")
	expect.call(Board.unit_by_id(state, "nope").is_empty(), "不存在的 id 给空字典")

	expect.call(Board.air_history(state).is_empty(), "没写 airHistory 时当作空数组")
	expect.call(Board.units({"noUnits": true}).is_empty(), "缺 units 时访问器给空数组不抛错")


static func _test_phase_stamp(expect: Callable) -> void:
	var cursor := Board.cursor_of(_good_state())
	expect.call(int(cursor.get("turn", 0)) == 1, "游标取到回合")
	expect.call(str(cursor.get("phase", "")) == "movement", "游标取到阶段")
	var stamp := Board.stamp_of(cursor)
	expect.call(int(stamp.get("turn", 0)) == 1 and str(stamp.get("phasing", "")) == "axis",
		"阶段戳与游标同形")
	expect.call(Board.cursor_of({}).is_empty(), "没有游标时返回空字典")


static func _test_distance(expect: Callable) -> void:
	expect.call(Board.distance("01.02", "01.02") == 0, "同格距离为 0")
	expect.call(Board.distance("01.02", "02.02") == 1, "偶列平顶相邻列距离为 1")
	expect.call(Board.distance("01.02", "03.02") == 2, "跨两列距离为 2")
	expect.call(Board.distance("01.02", "bad") == 999, "无效格号距离为 999")
	expect.call(Board.distance("1.2", "02.02") == 1, "未补零格号与补零格号按数值同格距")


static func _has_path(result: Dictionary, path: String) -> bool:
	for item: Dictionary in result.get("violations", []):
		if str(item.get("path", "")) == path:
			return true
	return false
