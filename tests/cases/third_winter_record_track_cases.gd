extends RefCounted

## TTW 地图外卡 General Record Track：预备上限、各补员点、铁路运力都用
## 十位/个位或 SP/T 实体标记落格，且随状态联动。

const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const TtwShell := preload("res://works/third-winter/view/ttw_shell.gd")
const TtwRecordTrack := preload("res://scripts/view/ttw_record_track.gd")


static func _data() -> Dictionary:
	return {"view": {"scenario": {"reserveMarkers": {"axis": 8, "soviet": 10}}}}


static func _state() -> Dictionary:
	return {
		"kind": "campaign", "turn": 1,
		"railCap": {"axis": 10.0, "soviet": 8.5},
		"opening": {"units": {}, "pieces": []},
		"campaign": {"replacementPools": {
			"axis": {"pax": 17, "allyPax": 4, "tiger": 12},
			"soviet": {"pax": 9, "allyPax": 0, "tiger": 0},
		}},
	}


static func _by_id(card: Dictionary) -> Dictionary:
	var result := {}
	for raw: Variant in card.get("counters", []):
		if raw is Dictionary:
			result[str((raw as Dictionary).get("id", ""))] = raw
	return result


static func _digit_x(side: String, digit: int) -> float:
	return TtwRecordTrack.column_x(side, digit)


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var cards: Dictionary = DnieperView.auxiliary_cards(_state(), _data(), "soviet")
	var axis: Dictionary = cards["axis-off-map"]
	var soviet: Dictionary = cards["soviet-off-map"]
	var axis_by := _by_id(axis)
	var sov_by := _by_id(soviet)

	# 预备上限：8 = 个位 x1 落 8 号格；10 = 十位 +10 落 1 号格。
	var axis_limit: Dictionary = axis_by.get("reserve-count:axis:ones", {})
	expect.call(not axis_limit.is_empty(), "轴心预备上限 8 出个位标记")
	expect.call(is_equal_approx(float(axis_limit.get("x", 0.0)) + float(axis_limit.get("size", 0.0)) * 0.5,
		_digit_x("axis", 8)), "轴心预备上限落 8 号格")
	expect.call(str(axis_limit.get("asset", "")) == "Reserves AvailX.png", "预备上限用 Available x1 面")
	expect.call((axis_limit.get("badges", []) as Array).is_empty(), "轨道标记不再挂数字徽标")
	expect.call(not axis_by.has("reserve-count:axis:tens"), "8 无十位标记")
	var sov_limit: Dictionary = sov_by.get("reserve-count:soviet:tens", {})
	expect.call(not sov_limit.is_empty() and str(sov_limit.get("asset", "")) == "Reserves AvailB.png",
		"苏军预备上限 10 用 Available +10 面")
	expect.call(is_equal_approx(float(sov_limit.get("x", 0.0)) + float(sov_limit.get("size", 0.0)) * 0.5,
		_digit_x("soviet", 1)), "苏军预备上限十位落 1 号格")
	expect.call(not sov_by.has("reserve-count:soviet:ones"), "10 的个位 0 不落标记")
	expect.call(str(axis_limit.get("link", "")) == "reserve:axis"
		and str(TtwShell.link_of_id("reserve-count:axis:ones")) == "reserve:axis", "预备上限沿用预备 link")

	# 补员点：德国 Pax 17 = +10 落 1 号格 + x1 落 7 号格；盟军 Pax 4；虎式 Eq 12。
	var pax_tens: Dictionary = axis_by.get("pax:axis:german:tens", {})
	var pax_ones: Dictionary = axis_by.get("pax:axis:german:ones", {})
	expect.call(not pax_tens.is_empty() and str(pax_tens.get("asset", "")) == "TTW S7 R11 C09B.png",
		"德国 Pax 十位用 +10 面")
	expect.call(not pax_ones.is_empty() and str(pax_ones.get("asset", "")) == "TTW S7 R11 C09.png",
		"德国 Pax 个位用 x1 面")
	expect.call(is_equal_approx(float(pax_tens.get("x", 0.0)) + float(pax_tens.get("size", 0.0)) * 0.5,
		_digit_x("axis", 1)) and is_equal_approx(float(pax_ones.get("x", 0.0)) + float(pax_ones.get("size", 0.0)) * 0.5,
		_digit_x("axis", 7)), "德国 Pax 17 落 1/7 号格")
	var ally: Dictionary = axis_by.get("pax:axis:ally:ones", {})
	expect.call(not ally.is_empty() and str(ally.get("asset", "")) == "TTW S7 R11 C10.png"
		and is_equal_approx(float(ally.get("x", 0.0)) + float(ally.get("size", 0.0)) * 0.5, _digit_x("axis", 4)),
		"轴心盟军 Pax 4 落 4 号格")
	var tiger_tens: Dictionary = axis_by.get("pax:axis:tiger:tens", {})
	var tiger_ones: Dictionary = axis_by.get("pax:axis:tiger:ones", {})
	expect.call(not tiger_tens.is_empty() and str(tiger_tens.get("asset", "")) == "TTW S7 R11 C08B.png"
		and not tiger_ones.is_empty() and str(tiger_ones.get("asset", "")) == "TTW S7 R11 C08.png",
		"虎式 Eq 12 用 +10/x1 两面")
	var sov_pax: Dictionary = sov_by.get("pax:soviet:ones", {})
	expect.call(not sov_pax.is_empty() and str(sov_pax.get("asset", "")) == "TTW S7 R02 C10.png"
		and is_equal_approx(float(sov_pax.get("x", 0.0)) + float(sov_pax.get("size", 0.0)) * 0.5, _digit_x("soviet", 9)),
		"苏军 Pax 9 落 9 号格")
	expect.call(TtwShell.link_of_id("pax:axis:german:tens") == "pax:axis:german"
		and TtwShell.link_of_id("pax:axis:german:ones") == "pax:axis:german", "十位/个位共用一个补员点 link")

	# 铁路运力：10 SP = 9 SP + 4 T；8.5 SP = 8 SP + 2 T。
	var axis_sp: Dictionary = axis_by.get("railcap:axis:sp", {})
	var axis_t: Dictionary = axis_by.get("railcap:axis:t", {})
	expect.call(not axis_sp.is_empty() and str(axis_sp.get("asset", "")) == "TTW S7 R14 C14.png"
		and is_equal_approx(float(axis_sp.get("x", 0.0)) + float(axis_sp.get("size", 0.0)) * 0.5, _digit_x("axis", 9)),
		"轴心 10 SP 拆出 9 SP 落 9 号格")
	expect.call(not axis_t.is_empty() and str(axis_t.get("asset", "")) == "TTW S7 R13 C14.png"
		and is_equal_approx(float(axis_t.get("x", 0.0)) + float(axis_t.get("size", 0.0)) * 0.5, _digit_x("axis", 4)),
		"轴心 10 SP 余 4 T 落 4 号格")
	var sov_sp: Dictionary = sov_by.get("railcap:soviet:sp", {})
	var sov_t: Dictionary = sov_by.get("railcap:soviet:t", {})
	expect.call(not sov_sp.is_empty() and str(sov_sp.get("asset", "")) == "TTW S7 R14 C15.png"
		and is_equal_approx(float(sov_sp.get("x", 0.0)) + float(sov_sp.get("size", 0.0)) * 0.5, _digit_x("soviet", 8)),
		"苏军 8.5 SP 拆出 8 SP 落 8 号格")
	expect.call(not sov_t.is_empty() and str(sov_t.get("asset", "")) == "TTW S7 R13 C15.png"
		and is_equal_approx(float(sov_t.get("x", 0.0)) + float(sov_t.get("size", 0.0)) * 0.5, _digit_x("soviet", 2)),
		"苏军 8.5 SP 余 2 T 落 2 号格")
	expect.call(TtwShell.link_of_id("railcap:axis:sp") == "railcap:axis"
		and TtwShell.link_of_id("railcap:axis:t") == "railcap:axis", "SP/T 共用一个运力 link")

	# 同格叠放：轴心 1 号格有 Pax 十位 + 虎式十位；4 号格有盟军 Pax + 4T。
	expect.call(_stacked_ok(axis, "axis", 1, 2), "1 号格两枚十位标记竖排不重叠")
	expect.call(_stacked_ok(axis, "axis", 4, 2), "4 号格两枚标记竖排不重叠")

	# 预备条与轨道分离：轨道上不再有底部的 reserve-count 跟踪标记。
	for raw: Variant in axis.get("counters", []):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == "reserve-count:axis":
			expect.call(false, "预备上限标记已移出 Reserve Markers 条")
	expect.call(not axis_by.has("reserve-count:axis"), "不再生成旧的单枚跟踪标记")
	expect.call(axis_by.size() >= 8 and axis_by.has("reserve:axis:0"), "可用预备标记仍按可用数排在条内")

	# 联动：补员余额与铁路已用量变化后，轨道标记随之改格。
	var changed := _state()
	changed.campaign.replacementPools.axis.pax = 7
	changed.railTransport = {"turn": 1, "side": "axis", "used": 1.5}
	var changed_by := _by_id(DnieperView.auxiliary_cards(changed, _data(), "axis")["axis-off-map"])
	expect.call(not changed_by.has("pax:axis:german:tens")
		and is_equal_approx(float(changed_by["pax:axis:german:ones"].x)
		+ float(changed_by["pax:axis:german:ones"].size) * 0.5, _digit_x("axis", 7)),
		"德国 Pax 降为 7 后十位消失、个位改落 7 号格")
	expect.call(is_equal_approx(float(changed_by["railcap:axis:sp"].x)
		+ float(changed_by["railcap:axis:sp"].size) * 0.5, _digit_x("axis", 8))
		and is_equal_approx(float(changed_by["railcap:axis:t"].x)
		+ float(changed_by["railcap:axis:t"].size) * 0.5, _digit_x("axis", 2)),
		"轴心铁路用 1.5 SP 后余 8.5 SP 改落 8 号格 + 2 T")

	# 无铁路运力剧本：不落运力标记。
	var no_rail := _state()
	no_rail.railCap = {"axis": 0.0, "soviet": 0.0}
	var no_rail_by := _by_id(DnieperView.auxiliary_cards(no_rail, _data(), "soviet")["axis-off-map"])
	expect.call(not no_rail_by.has("railcap:axis:sp") and not no_rail_by.has("railcap:axis:t"),
		"Rail Cap: None 不落铁路运力标记")

	# 08：预备上限 6 与 Pax 12 同样落在通用记录轨。
	var scorpion_data := {"view": {"catalog": {"markers": {
		"German Pax Tracker": {"combat": "TTW S7 R11 C09.png", "move": "TTW S7 R11 C09B.png"},
		"Soviet Pax Tracker": {"combat": "TTW S7 R02 C10.png", "move": "TTW S7 R02 C10B.png"},
		"Axis Reserves Tracker": {"combat": "Reserves AvailX.png", "move": "Reserves AvailXB.png"},
		"Soviet Reserves Tracker": {"combat": "Reserves Avail.png", "move": "Reserves AvailB.png"},
	}}}}
	var scorpion_state := {"kind": "playing", "pax": {"axis": 12, "soviet": 3},
		"opening": {"units": {}}}
	var s_axis: Dictionary = ScorpionView._reserve_card("axis", scorpion_state, scorpion_data)
	var s_by := _by_id(s_axis)
	expect.call(not s_by.has("reserve-count:axis") and s_by.has("reserve-count:axis:ones"),
		"08 不再在条内放单枚上限标记")
	var s_limit: Dictionary = s_by.get("reserve-count:axis:ones", {})
	expect.call(not s_limit.is_empty() and str(s_limit.get("asset", "")) == "Reserves AvailX.png"
		and is_equal_approx(float(s_limit.get("x", 0.0)) + float(s_limit.get("size", 0.0)) * 0.5, _digit_x("axis", 6)),
		"08 预备上限 6 落 6 号格")
	var s_pax_t: Dictionary = s_by.get("pax:axis:german:tens", {})
	var s_pax_o: Dictionary = s_by.get("pax:axis:german:ones", {})
	expect.call(not s_pax_t.is_empty() and not s_pax_o.is_empty()
		and str(s_pax_t.get("asset", "")) == "TTW S7 R11 C09B.png"
		and str(s_pax_o.get("asset", "")) == "TTW S7 R11 C09.png",
		"08 德国 Pax 12 用十位/个位标记")
	expect.call(_stacked_ok(s_axis, "axis", 1, 1) and _stacked_ok(s_axis, "axis", 2, 1),
		"08 轨道标记落在印格内")


static func _stacked_ok(card: Dictionary, side: String, digit: int, expected: int) -> bool:
	var members: Array = []
	for raw: Variant in card.get("counters", []):
		if not raw is Dictionary:
			continue
		var counter: Dictionary = raw
		var id := str(counter.get("id", ""))
		if not (id.begins_with("reserve-count:") or id.begins_with("pax:") or id.begins_with("railcap:")):
			continue
		var size := float(counter.get("size", 0.0))
		var cx := float(counter.get("x", 0.0)) + size * 0.5
		if absf(cx - _digit_x(side, digit)) < 4.0:
			members.append(counter)
	if members.size() != expected:
		return false
	var rects: Array = []
	for raw: Variant in members:
		var c: Dictionary = raw
		var size := float(c.get("size", 0.0))
		var y := float(c.get("y", 0.0))
		if size < 24.0 or y < 20.0 or y + size > 240.0:
			return false
		for raw_rect: Variant in rects:
			var r: Rect2 = raw_rect
			if r.grow(1.0).intersects(Rect2(float(c.x), y, size, size)):
				return false
		rects.append(Rect2(float(c.x), y, size, size))
	return true