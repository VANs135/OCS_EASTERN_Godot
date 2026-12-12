extends RefCounted

## TTW 2.1b / 3.1b：剧本原文只写 any air base 的飞机先留在待放置池，
## 初设阶段由玩家落到本方空军基地（须在补给追溯内）或剧本声明的离图空军盒，
## 落位即 Active。06 p.43 的离图盒是苏军专用，07 p.52 只把图上 A1.30/A2.17
## 算 3 级基地，没有离图盒。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Placement := preload("res://works/third-winter/rules/campaign_air_placement.gd")

const PACK_06 := "works/third-winter/data/packs/06-opening-data.json"
const PACK_07 := "works/third-winter/data/packs/07-opening-data.json"
const SCENARIO_06 := "06-rumanian-finish"
const SCENARIO_07 := "07-hubes-pocket"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var six := _record(PACK_06, SCENARIO_06, expect)
	if six.is_empty():
		return
	var state: Dictionary = six.state
	var data: Dictionary = six.data
	var pools: Array = data.opening.get("pool", [])
	var aircraft := pools.filter(func(row: Variant) -> bool:
		return row is Dictionary and str((row as Dictionary).get("definition", "")).begins_with("aircraft:"))
	expect.call(Placement.pool(state).size() == aircraft.size(), "06 待放置池收齐 any air base 的飞机")
	expect.call(not Placement.pool_for(state, "soviet").is_empty(), "06 苏军有待放置飞机")
	var top_before := (state.get("pieces", []) as Array).size()
	var soviet_bases := Placement.bases(state, "soviet", data)
	var hex_base := ""
	for entry: Dictionary in soviet_bases:
		if str(entry.get("kind", "")) == "hex":
			hex_base = str(entry.get("hex", ""))
			break
	expect.call(hex_base != "", "06 苏军有图上空军基地")
	if hex_base == "":
		return
	var piece_id := Placement.next_id_for(state, "soviet", _first_definition(state, "soviet"))
	var placed := _place(state, "soviet", piece_id, {"kind": "hex", "hex": hex_base}, data)
	expect.call(placed.ok, "06 可把飞机进驻本方空军基地（%s）" % hex_base)
	if not placed.ok:
		return
	var after_state: Dictionary = placed.value
	var opening_pieces_before: int = (state.opening.get("pieces", []) as Array).size()
	expect.call((after_state.opening.pieces as Array).size() == opening_pieces_before + 1,
		"进驻后 opening.pieces 多一枚飞机算子")
	var newest: Dictionary = (after_state.opening.pieces as Array).back()
	expect.call(newest.get("active") == true, "进驻即 Active（2.1b）")
	expect.call(str(newest.get("location", {}).get("hex", "")) == hex_base, "落位记录在所选基地格")
	expect.call(Placement.pool(after_state).size() == aircraft.size() - 1, "进驻后池内减少一架")
	expect.call((after_state.get("pieces", []) as Array).size() == top_before,
		"进驻不写顶层 state.pieces（战役只读 opening.pieces）")
	var rosters: Array = ScorpionView.roster(after_state, "soviet", data)
	var listed := false
	for piece: Dictionary in rosters:
		if str(piece.get("id", "")) == piece_id:
			listed = true
	expect.call(listed, "战术名册能看到刚落位的飞机")
	var boxed := _place(after_state, "soviet",
		Placement.next_id_for(after_state, "soviet", _first_definition(after_state, "soviet")),
		{"kind": "off-map-air", "box": "east"}, data)
	expect.call(boxed.ok, "06 可把飞机进驻离图空军盒（p.43）")
	if boxed.ok:
		var box_piece: Dictionary = ((boxed.value.opening.pieces as Array).back() as Dictionary)
		expect.call(str(box_piece.get("location", {}).get("kind", "")) == "off-map-air", "盒内落位记为 off-map-air")
	var axis_base := ""
	for entry: Dictionary in Placement.bases(after_state, "axis", data):
		if str(entry.get("kind", "")) == "hex":
			axis_base = str(entry.get("hex", ""))
			break
	expect.call(axis_base != "", "06 轴心也有图上空军基地")
	var wrong := _place(after_state, "soviet",
		Placement.next_id_for(after_state, "soviet", _first_definition(after_state, "soviet")),
		{"kind": "hex", "hex": axis_base}, data)
	expect.call(not wrong.ok and str(wrong.errorCode) == "air_placement_base", "不能进驻敌方空军基地")
	var axis_box := _place(after_state, "axis",
		Placement.next_id_for(after_state, "axis", _first_definition(after_state, "axis")),
		{"kind": "off-map-air", "box": "east"}, data)
	expect.call(not axis_box.ok and str(axis_box.errorCode) == "air_placement_base", "离图盒只给苏军（p.43）")
	var closed := _close_setup(after_state, data)
	expect.call(closed.ok, "06 可结束双方初设")
	if closed.ok:
		var late := _place(closed.value, "soviet",
			Placement.next_id_for(closed.value, "soviet", _first_definition(closed.value, "soviet")),
			{"kind": "hex", "hex": hex_base}, data)
		expect.call(not late.ok and str(late.errorCode) == "air_placement_closed", "初设结束后不能再进驻")
	_test_07(expect)


static func _test_07(expect: Callable) -> void:
	var seven := _record(PACK_07, SCENARIO_07, expect)
	if seven.is_empty():
		return
	var state: Dictionary = seven.state
	var data: Dictionary = seven.data
	expect.call(not Placement.pool(state).is_empty(), "07 有待放置飞机")
	var box_rows := Placement.bases(state, "soviet", data).filter(func(entry: Dictionary) -> bool:
		return str(entry.get("kind", "")) == "off-map-air")
	expect.call(box_rows.is_empty(), "07 没有离图空军盒（p.52 只列图上 3 级基地）")
	var level_three := "A1.30"
	var placed := _place(state, "axis", Placement.next_id_for(state, "axis", _first_definition(state, "axis")),
		{"kind": "hex", "hex": level_three}, data)
	expect.call(placed.ok, "07 轴心飞机可进驻 A01.30（p.52 的 3 级基地）")


static func _record(path: String, scenario: String, expect: Callable) -> Dictionary:
	var bundle := ScorpionData.read_for(path, scenario)
	expect.call(bundle.ok, "%s 数据包可读" % scenario)
	if not bundle.ok:
		return {}
	var data: Dictionary = bundle.value
	var made := Campaign.create_record(data.opening, 11.0, data)
	expect.call(made.ok, "%s 可建盘" % scenario)
	if not made.ok:
		return {}
	return {"state": made.value.state, "data": data}


static func _first_definition(state: Dictionary, side: String) -> String:
	for entry: Dictionary in Placement.pool_for(state, side):
		return str(entry.get("definition", ""))
	return ""


static func _place(state: Dictionary, side: String, piece_id: String, base: Dictionary,
		data: Dictionary) -> Dictionary:
	return Campaign.apply(state, side, {"type": Placement.TYPE, "side": side,
		"pieceId": piece_id, "base": base}, data)


static func _close_setup(state: Dictionary, data: Dictionary) -> Dictionary:
	var current := state
	for side: String in ["soviet", "axis"]:
		var result := Campaign.apply(current, side, {"type": "complete-campaign-setup", "side": side}, data)
		if not result.ok:
			return result
		current = result.value
	return {"ok": true, "value": current}