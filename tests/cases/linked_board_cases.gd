extends RefCounted

## 联动盘面（`merged_board_model.gd` → `series_match_board.gd`）的模型用例。
## 锁三件事：① 合并地图的每一格都进模型、坐标用印面中心像素（盘面按像素画，不能用格行列）；
## ② 堆叠只取投影里在盘上的单位与飞机，label 用印面代号；③ 城市格按 `city_level` 提亮，
## 非城市按 `terrain` 填色。断言一律聚合计数，不逐格断言（1.7 万格会把断言基线撑爆）。

const Setup := preload("res://scripts/session/linked_campaigns.gd")
const MergedView := preload("res://works/linked-campaigns/view/merged_projection.gd")
const Model := preload("res://works/linked-campaigns/view/merged_board_model.gd")

const MAP_ID := "tfb-ttw"
const OPENING_ID := "september"
const SEED := 4321


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var opened := Setup.open_merged(MAP_ID, OPENING_ID, SEED)
	expect.call(opened.ok, "合并初设可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var view := MergedView.project(game)
	var model := Model.build(game, view)
	for key: String in ["hexOrientation", "hexes", "units", "dumps"]:
		expect.call(model.has(key), "模型带 %s" % key)
	expect.call(str(model.get("hexOrientation", "")) == "flat-top", "平顶六角")

	var hexes: Array = model.get("hexes", [])
	var cells: Dictionary = {}
	var board: Variant = game.get("board", {})
	if board is Dictionary:
		var raw_cells: Variant = (board as Dictionary).get("hexes", {})
		if raw_cells is Dictionary:
			cells = raw_cells
	var on_map := 0
	for raw: Variant in cells.values():
		if raw is Dictionary and (raw as Dictionary).get("on_map", true) == true:
			on_map += 1
	expect.call(on_map > 16000, "tfb-ttw 盘上格在上万量级（%d）" % on_map)
	expect.call(hexes.size() == on_map, "模型格数等于盘上格数（%d）" % hexes.size())

	var ids := {}
	var missing_fill := 0
	var missing_center := 0
	var bad_order := 0
	var cities := 0
	var prev_y := -INF
	for raw_row: Variant in hexes:
		var row: Dictionary = raw_row
		var id := str(row.get("id", ""))
		ids[id] = true
		if str(row.get("fill", "")).is_empty():
			missing_fill += 1
		if float(row.get("x", -1.0)) < 0.0 or float(row.get("y", -1.0)) < 0.0:
			missing_center += 1
		if str(row.get("city", "")) != "":
			cities += 1
		var y := float(row.get("y", 0.0))
		if y < prev_y - 0.001:
			bad_order += 1
		prev_y = y
	expect.call(missing_fill == 0, "每格都有填色（缺 %d）" % missing_fill)
	expect.call(missing_center == 0, "每格都有印面中心坐标（缺 %d）" % missing_center)
	expect.call(bad_order == 0, "模型按纵坐标排好（乱序 %d）" % bad_order)
	expect.call(cities > 400, "城市格带出聚落名（%d 格）" % cities)
	expect.call(ids.size() == hexes.size(), "格号不重复")

	# 城市格与野地格分别取样例：前者按 city_level 提亮，后者按 terrain 填色。
	var city_hex := ""
	var field_hex := ""
	for raw: Variant in cells.values():
		if not raw is Dictionary:
			continue
		var cell: Dictionary = raw
		if cell.get("on_map", true) != true:
			continue
		var level := str(cell.get("city_level", ""))
		var hex_id := str(cell.get("hex_id", ""))
		if level != "" and city_hex == "":
			city_hex = hex_id
		elif level == "" and field_hex == "" and str(cell.get("terrain", "")) == "Open":
			field_hex = hex_id
		if city_hex != "" and field_hex != "":
			break
	expect.call(city_hex != "", "盘上有城市格样例")
	expect.call(field_hex != "", "盘上有空野格样例")
	var city_fills: Dictionary = Model.CITY_FILL
	var city_html := str(city_fills.values()[0]) if not city_fills.is_empty() else ""
	var by_id := {}
	for raw: Variant in hexes:
		by_id[str((raw as Dictionary).get("id", ""))] = (raw as Dictionary).get("fill", "")
	if city_hex != "" and not city_html.is_empty():
		var city_fill := str(by_id.get(city_hex, ""))
		expect.call(city_fills.values().has(city_fill), "城市格 %s 用城市填色（%s）" % [city_hex, city_fill])
	if field_hex != "":
		expect.call(str(by_id.get(field_hex, "")) == Model.terrain_fill("Open"),
			"空野格 %s 用地形填色" % field_hex)

	# 单位：模型里的条目数必须等于投影里所有堆叠的单位 + 飞机条目数，label 不空。
	var expected_units := 0
	for raw_stack: Variant in view.get("stacks", []):
		if not raw_stack is Dictionary:
			continue
		var stack: Dictionary = raw_stack
		for section: String in ["units", "air"]:
			expected_units += (stack.get(section, []) as Array).size()
	var units: Array = model.get("units", [])
	expect.call(units.size() == expected_units, "盘面算子数等于投影堆叠条目数（%d / %d）" % [units.size(), expected_units])
	var blank_label := 0
	var off_board := 0
	for raw_unit: Variant in units:
		var unit: Dictionary = raw_unit
		if str(unit.get("label", "")).is_empty():
			blank_label += 1
		if not ids.has(str(unit.get("hex", ""))):
			off_board += 1
	expect.call(blank_label == 0, "算子都有印面代号（空 %d）" % blank_label)
	expect.call(off_board == 0, "算子都落在盘上格（越界 %d）" % off_board)

	var dumps: Array = model.get("dumps", [])
	var bad_dump := 0
	for raw_pile: Variant in dumps:
		var pile: Dictionary = raw_pile
		if int(pile.get("tokens", 0)) <= 0 or not ids.has(str(pile.get("hex", ""))):
			bad_dump += 1
	expect.call(bad_dump == 0, "补给堆都有正点数且落在盘上格（坏 %d）" % bad_dump)

	# 不传投影时自己跑一次 project，格数与传投影时一致。
	var alone := Model.build(game)
	expect.call((alone.get("hexes", []) as Array).size() == hexes.size(), "不传投影也装出同样格数")

	# 另一套合并地图同样能装：几何来自地图包，不按 tfb-ttw 写死。
	var crimea := Setup.open_merged("ttw-crimea", OPENING_ID, SEED)
	expect.call(crimea.ok, "ttw-crimea 合并初设可装配")
	if crimea.ok:
		var crimea_model := Model.build(crimea.value)
		var crimea_hexes: Array = crimea_model.get("hexes", [])
		expect.call(crimea_hexes.size() > 9000, "ttw-crimea 盘上格数上万（%d）" % crimea_hexes.size())
		expect.call(crimea_hexes.size() != hexes.size(), "两套地图格数不同，几何按包走")
