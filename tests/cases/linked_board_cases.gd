extends RefCounted

## 联动盘面（`merged_board_model.gd` → `series_match_board.gd`）的模型用例。
## 锁三件事：① 合并地图的每一格都进模型、坐标用印面中心像素（盘面按像素画，不能用格行列）；
## ② 堆叠只取投影里在盘上的单位与飞机，label 用印面代号；③ 城市格按 `city_level` 提亮，
## 非城市按 `terrain` 填色。断言一律聚合计数，不逐格断言（1.7 万格会把断言基线撑爆）。

const Setup := preload("res://scripts/session/linked_campaigns.gd")
const MergedView := preload("res://works/linked-campaigns/view/merged_projection.gd")
const Model := preload("res://works/linked-campaigns/view/merged_board_model.gd")
const BoardData := preload("res://works/linked-campaigns/data/board.gd")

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
		_expect_base(expect, crimea_model, crimea_hexes, "ttw-crimea",
			{"x0": 20.0, "y0": 7400.0, "scale": 0.4, "width": 5072, "height": 4444})

	# 印面格半径是世界几何量，盘面靠它和底图印刷格线贴合；反推（最近邻/√3）会偏小一圈。
	expect.call(is_equal_approx(float(model.get("hexRadius", 0.0)), 63.33),
		"模型给出印面格半径（%s）" % str(model.get("hexRadius", null)))
	_expect_base(expect, model, hexes, "tfb-ttw",
		{"x0": -8.8, "y0": -29.8, "scale": 0.35, "width": 4153, "height": 5332})

	# TFB 单库（map.json）没有拼接帧：`base_of` 必须给空，盘面退回纯矢量，不能报错。
	expect.call(BoardData.base_of("tfb").is_empty(), "TFB 单库无拼接底图")
	expect.call(BoardData.base_world_rect({}).is_empty(), "空底图不算世界矩形")

	# 盘面控件侧：认到模型里的底图、算出同一块世界矩形、纹理真能解码。
	var panel: Control = (load("res://scripts/view/series_match_board.gd") as Script).new()
	panel.set_model(model)
	expect.call(panel.call("has_base"), "盘面认到拼接底图")
	var panel_rect: Rect2 = panel.call("base_rect")
	expect.call(is_equal_approx(panel_rect.position.x, -8.8) and is_equal_approx(panel_rect.position.y, -29.8),
		"盘面底图左上 = (%s, %s)" % [panel_rect.position.x, panel_rect.position.y])
	expect.call(is_equal_approx(panel_rect.size.x, 4153.0 / 0.35), "盘面底图世界宽 = 像素 / 缩放")
	expect.call(is_equal_approx(float(panel.call("hex_radius")), 63.33), "盘面用模型给的格半径")
	expect.call(panel.call("base_texture") != null, "底图纹理解码成功")
	_expect_counter_art(expect, panel, model)
	panel.free()
	# 没底图的模型（如单作盘面）不能因为缺段就崩。
	var plain: Control = (load("res://scripts/view/series_match_board.gd") as Script).new()
	plain.set_model({"hexes": []})
	expect.call(not plain.call("has_base"), "模型缺 base 段时盘面不带底图")
	expect.call(plain.call("base_texture") == null, "无底图时不产纹理")
	plain.free()


## 印面算子贴图：模型给 `asset` + `imageDirectories`，盘面据此画印面图。
## 索引与图名来自仓库数据（必过），纹理解码只在本地 `local_assets` 装了扫描图时验，
## 免得没装素材的机器上用例恒红。
static func _expect_counter_art(expect: Callable, panel: Control, model: Dictionary) -> void:
	var faces := load("res://works/linked-campaigns/data/counter_faces.gd")
	expect.call(int(faces.call("count")) > 3000, "贴图索引覆盖三作（%d 条）" % int(faces.call("count")))
	expect.call(not str(faces.call("face", "ttw", "Sov 309 Rifle Div", false)).is_empty(),
		"第三冬件能查到战斗面文件名")
	expect.call(str(faces.call("face", "ttw", "Sov 309 Rifle Div", false)).ends_with(".png"),
		"面文件名是印面图文件名")
	expect.call(str(faces.call("face", "ttw", "不存在的件", false)).is_empty(), "查不到时给空串让盘面占位")

	var dirs: Array = model.get("imageDirectories", [])
	expect.call(not dirs.is_empty(), "模型带算子贴图目录")
	var bad_dir := 0
	for raw: Variant in dirs:
		if not DirAccess.dir_exists_absolute(str(raw)):
			bad_dir += 1
	expect.call(bad_dir == 0, "贴图目录都真实存在（坏 %d）" % bad_dir)

	var asset_paths := load("res://scripts/view/asset_paths.gd")
	var with_asset := 0
	var found := 0
	var first_with_file := ""
	for raw: Variant in model.get("units", []):
		var unit: Dictionary = raw
		var asset := str(unit.get("asset", ""))
		if asset.is_empty():
			continue
		with_asset += 1
		if str(asset_paths.call("find_asset", asset, dirs)) != "":
			found += 1
			if first_with_file.is_empty():
				first_with_file = asset
	var total: int = (model.get("units", []) as Array).size()
	expect.call(total > 0 and with_asset * 10 >= total * 8, "八成以上算子带印面图名（%d / %d）" % [with_asset, total])
	if found > 0:
		var texture: Variant = panel.call("_item_art", first_with_file)
		expect.call(texture != null, "印面图能解码成纹理（%s）" % first_with_file)
		if texture != null:
			expect.call((texture as Texture2D).get_width() > 8, "印面图宽度是扫描件量级")
	else:
		expect.call(panel.call("_item_art", "") == null, "没装素材时缺图不崩")


## 底图元数据 → 几何 → 覆盖：三件事一起验，任一套地图都要过。
static func _expect_base(expect: Callable, model: Dictionary, hexes: Array, map_id: String,
		want: Dictionary) -> void:
	var base: Variant = model.get("base", {})
	expect.call(base is Dictionary and not (base as Dictionary).is_empty(), "%s 模型带拼接底图" % map_id)
	if not base is Dictionary or (base as Dictionary).is_empty():
		return
	var row: Dictionary = base
	expect.call(is_equal_approx(float(row.get("x0", 0.0)), float(want.x0))
		and is_equal_approx(float(row.get("y0", 0.0)), float(want.y0)),
		"%s 底图原点与源库编辑器一致（%s, %s）" % [map_id, row.get("x0"), row.get("y0")])
	expect.call(is_equal_approx(float(row.get("scale", 0.0)), float(want.scale)),
		"%s 底图缩放 %s" % [map_id, want.scale])
	expect.call(int(row.get("width", 0)) == int(want.width) and int(row.get("height", 0)) == int(want.height),
		"%s 底图像素 %d×%d" % [map_id, int(want.width), int(want.height)])
	expect.call(row.get("missing", false) != true and FileAccess.file_exists(str(row.get("path", ""))),
		"%s 底图文件在仓库里" % map_id)
	var rect := BoardData.base_world_rect(row)
	var scale_value := float(want.scale)
	expect.call(is_equal_approx(float(rect.get("w", 0.0)), float(want.width) / scale_value)
		and is_equal_approx(float(rect.get("h", 0.0)), float(want.height) / scale_value),
		"%s 世界矩形 = 像素 / 缩放" % map_id)
	# 覆盖：每个盘上格的中心按 `px = (center - 原点) * 缩放` 换算后都要落在图内。
	var outside := 0
	for raw: Variant in hexes:
		var cell: Dictionary = raw
		var img_x := (float(cell.get("x", 0.0)) - float(want.x0)) * scale_value
		var img_y := (float(cell.get("y", 0.0)) - float(want.y0)) * scale_value
		if img_x < 0.0 or img_y < 0.0 or img_x > float(want.width) or img_y > float(want.height):
			outside += 1
	expect.call(outside == 0, "%s 全部盘上格中心落在底图内（图外 %d）" % [map_id, outside])
