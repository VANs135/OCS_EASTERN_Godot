extends RefCounted

## P3 共享对局场景契约：正式场景不认作品名，按作品层注入盘面与初设；
## L2 仅显示具备真实投影的模块，不渲染空说明段落。

const WorksCatalog := preload("res://scripts/session/works_catalog.gd")
const OpeningRequest := preload("res://scripts/session/opening_request.gd")
const MatchScene := preload("res://scripts/view/series_match.gd")
const Board := preload("res://scripts/view/series_match_board.gd")
const L2Panel := preload("res://scripts/view/series_l2_ui/series_l2_panel.gd")
const TfbUi := preload("res://works/tfb/view/match_ui.gd")
const CrimeaUi := preload("res://works/crimea/view/match_ui.gd")
const BoardBase := preload("res://scripts/view/series_board_base.gd")


class PartisanHost:
	var content_root := VBoxContainer.new()
	var sent: Array = []

	func content() -> VBoxContainer:
		return content_root

	func standard_controls(_view: Dictionary) -> void:
		pass

	func add_row(title: String) -> HBoxContainer:
		var row := HBoxContainer.new()
		content_root.add_child(row)
		var label := Label.new()
		label.text = title
		row.add_child(label)
		return row

	func add_options(row: Container, values: Array, _initial := "") -> OptionButton:
		var option := OptionButton.new()
		row.add_child(option)
		for value: Variant in values:
			option.add_item(str(value))
		if option.item_count > 0:
			option.select(0)
		return option

	func add_button(row: Container, title: String, apply: Callable) -> Button:
		var button := Button.new()
		button.text = title
		button.pressed.connect(apply)
		row.add_child(button)
		return button

	func send_action(action: Dictionary) -> void:
		sent.append(action)


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	_shared_scene_boundary(expect)
	_board_geometry(expect)
	_board_base_crop(expect)
	_tfb_board(expect, compare)
	_tfb_partisan_ui(expect)
	_crimea_board(expect, compare)
	_open_scene(expect, compare, "05-partisan-army", "axis")
	_open_scene(expect, compare, "03-eviction-notice", "soviet")
	_optional_rules_lock(expect)
	_l2_skips_empty_sections(expect)
	_supply_controls_contract(expect)
	_standard_controls_contract(expect)
	_crimea_coastal_overrun_ui(expect)


static func _shared_scene_boundary(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string("res://scripts/view/series_match.gd")
	expect.call(not source.is_empty(), "共享对局场景源码可读")
	expect.call(source.contains("series_shell.gd") and source.contains("series_l2_ui/series_l2_panel.gd"),
		"共享对局场景复用通规共享壳与 L2 共享面板")
	for work: String in ["third-winter", "smolensk", "tfb", "crimea"]:
		expect.call(not source.contains('"' + work + '"'), "共享对局场景不写死作品名 " + work)
	expect.call(not source.contains("view.session =="), "共享对局场景不按会话分支")
	var board_source := FileAccess.get_file_as_string("res://scripts/view/series_match_board.gd")
	expect.call(board_source.contains("hexOrientation") and board_source.contains('"fill"'),
		"共享盘面按作品层模型的 hexOrientation 与 fill 绘制")
	expect.call(not board_source.contains("TERRAIN_FILL"),
		"共享盘面不内置地形色表，具体地图色表留在作品层")
	for work: String in ["third-winter", "smolensk", "tfb", "crimea"]:
		expect.call(not board_source.contains('"' + work + '"'), "共享盘面不写死作品名 " + work)
	for terrain_name: String in ["Kerch Strait", "Sivash", "Spit", "Heavy Woods"]:
		expect.call(not board_source.contains(terrain_name), "共享盘面不写死具体地图地形 " + terrain_name)


static func _board_geometry(expect: Callable) -> void:
	expect.call(is_equal_approx(Board.vertex_angle("flat-top", 0), 0.0),
		"flat-top 六角格首顶点从 0 度起")
	expect.call(is_equal_approx(Board.vertex_angle("flat-top", 1), PI / 3.0),
		"flat-top 六角格按 60 度递增")
	expect.call(is_equal_approx(Board.vertex_angle("pointy-top", 0), -PI / 2.0),
		"pointy-top 六角格首顶点从 -90 度起")
	expect.call(is_equal_approx(Board.vertex_angle("pointy-top", 1), -PI / 6.0),
		"pointy-top 六角格按 60 度递增")


static func _board_base_crop(expect: Callable) -> void:
	var base := {"path": "res://works/tfb/assets/maps/tfb-composite-half.jpg",
		"x0": 0.0, "y0": 0.0, "scale": 0.5, "width": 5933.0, "height": 3809.0}
	var partial: Dictionary = BoardBase.cropped(base,
		[{"x": 1000.0, "y": 1000.0}, {"x": 2000.0, "y": 1500.0}], 100.0)
	expect.call(partial.get("crop") is Dictionary, "底图按剧本格集裁子图（不全图取景）")
	if partial.get("crop") is Dictionary:
		var crop: Dictionary = partial.crop
		expect.call(int(crop.x) == 450 and int(crop.y) == 450 and int(crop.w) == 600 and int(crop.h) == 350,
			"子图矩形 = 格集包围盒外扩 pad 后按 scale 折成贴图像素")
		expect.call(not partial.has("missing"), "盘上有图时底图不标 missing")
	var whole := [{"x": 100.0, "y": 100.0}, {"x": 11800.0, "y": 7590.0}]
	expect.call(not BoardBase.cropped(base, whole, 400.0).has("crop"), "整幅都用得上时不带 crop")
	var lost: Dictionary = BoardBase.cropped(
		{"path": "res://works/tfb/assets/maps/no-such-map.jpg", "scale": 0.5, "width": 10.0, "height": 10.0},
		[{"x": 1.0, "y": 1.0}], 1.0)
	expect.call(lost.get("missing", false) == true, "底图文件不在盘上时标 missing")

	var board: Control = Board.new()
	board.set_model({"hexOrientation": "flat-top",
		"hexes": [{"id": "A1", "x": 100.0, "y": 100.0}, {"id": "A2", "x": 195.0, "y": 100.0}],
		"base": {"path": str(base.path), "x0": 10.0, "y0": 20.0, "scale": 0.5,
			"width": 5933.0, "height": 3809.0, "crop": {"x": 40.0, "y": 50.0, "w": 200.0, "h": 120.0}}})
	expect.call(board.has_base(), "带 crop 的底图仍算有底图")
	var rect: Rect2 = board.base_rect()
	expect.call(rect.is_equal_approx(Rect2(90.0, 120.0, 400.0, 240.0)),
		"盘面底图矩形按 crop 折回世界坐标（原点随子图平移）")
	board.free()


static func _tfb_partisan_ui(expect: Callable) -> void:
	var view := {"phase": "movement", "actor": "soviet", "standardOptions": {"partisanActions": {
		"units": [{"id": "p1", "ref": "Sov 2-0-1 Partisan Bde", "hex": "C36.22", "acted": false,
			"targets": [{"kind": "airbase", "hex": "C36.21", "label": "机场 C36.21"}],
			"tracks": [{"hex": "C36.22", "target": "C35.21", "label": "C36.22→C35.21"}]}],
		"markers": [{"hex": "C38.17", "target": "C38.18"}],
		"rebuilds": [{"partisanId": "p1", "divisionId": "d1",
			"label": "Sov 2-0-1 Partisan Bde → Sov 106 Rifle Div"}],
		"log": [{"text": "机场 C36.21 掷 5：Ju.87D 损失 1 步"}]}}}
	var host := PartisanHost.new()
	TfbUi.fill(host, view)
	var labels: Array = []
	_collect_labels(host.content_root, labels)
	expect.call(labels.has("Sov 2-0-1 Partisan Bde  C36.22")
		and labels.has("机场 C36.21 掷 5：Ju.87D 损失 1 步"),
		"TFB L3 UI · 移动阶段渲染游击队行与掷骰结果")
	var attack := _button(host.content_root, "破坏")
	expect.call(attack != null, "TFB L3 UI · 提供破坏按钮")
	if attack != null:
		attack.pressed.emit()
	expect.call(host.sent.size() >= 1 and host.sent[0] == {"type": "partisan-activity",
		"unitId": "p1", "kind": "airbase", "hex": "C36.21"}, "TFB L3 UI · 破坏按钮回传结构化目标")
	var lay := _button(host.content_root, "铺设")
	expect.call(lay != null, "TFB L3 UI · 提供铺设小径按钮")
	if lay != null:
		lay.pressed.emit()
	expect.call(host.sent.size() >= 2 and host.sent[1] == {"type": "partisan-track",
		"unitId": "p1", "hex": "C36.22", "target": "C35.21"}, "TFB L3 UI · 铺设按钮回传小径与朝向")
	var remove := _button(host.content_root, "移除")
	expect.call(remove != null, "TFB L3 UI · 提供移除现有小径按钮")
	if remove != null:
		remove.pressed.emit()
	expect.call(host.sent.size() >= 3 and host.sent[2] == {"type": "remove-partisan-track",
		"hex": "C38.17"}, "TFB L3 UI · 移除按钮回传小径格")
	var absorb := _button(host.content_root, "吸收")
	expect.call(absorb != null and labels.has("补员  Sov 2-0-1 Partisan Bde → Sov 106 Rifle Div"),
		"TFB L3 UI · 提供游击队回池补员行与吸收按钮")
	if absorb != null:
		absorb.pressed.emit()
	expect.call(host.sent.size() >= 4 and host.sent[3] == {"type": "partisan-rebuild",
		"unitId": "p1", "divisionId": "d1"}, "TFB L3 UI · 吸收按钮回传游击队与步兵师")
	var axis_host := PartisanHost.new()
	TfbUi.fill(axis_host, view.merged({"actor": "axis"}, true))
	expect.call(_button(axis_host.content_root, "破坏") == null
		and _button(axis_host.content_root, "铺设") == null,
		"TFB L3 UI · 轴方不显示游击队控件")
	host.content_root.free()
	axis_host.content_root.free()


static func _tfb_board(expect: Callable, compare: Callable) -> void:
	var entry := WorksCatalog.scenario("05-partisan-army")
	var request := OpeningRequest.make(entry, "solo", "axis", 1977)
	var session := _open(request)
	expect.call(session != null, "TFB 05 共享场景可开会话")
	if session == null:
		return
	var model: Dictionary = TfbUi.board_model(session.view())
	expect.call((model.get("hexes", []) as Array).size() > 100, "TFB 盘面模型覆盖 C 图东段格")
	expect.call((model.get("units", []) as Array).size() >= 40, "TFB 盘面模型带出初设算子")
	compare.call(model.get("hexOrientation", ""), "flat-top", "TFB 作品层声明本作地图为 flat-top")
	var base: Dictionary = model.get("base", {})
	expect.call(FileAccess.file_exists(str(base.get("path", ""))), "TFB 盘面带扫描底图（仓内半尺寸四拼图）")
	expect.call(base.get("missing", false) != true and base.get("crop") is Dictionary,
		"TFB 05 只用 C 图一段，底图裁到剧本图幅")
	for raw_dir: Variant in model.get("imageDirectories", []):
		expect.call(DirAccess.dir_exists_absolute(str(raw_dir)), "TFB 贴图目录若给出必须真实存在")
	var face_units := 0
	for face_row: Dictionary in model.units:
		if not str(face_row.get("asset", "")).is_empty():
			face_units += 1
	expect.call(face_units >= 40, "TFB 盘面算子带印面贴图文件名（查共享 counter_faces 索引）")
	expect.call(TfbUi.terrain_fill("Heavy Woods") != TfbUi.FALLBACK_TERRAIN_FILL,
		"TFB 地图色表覆盖 Heavy Woods")
	var ids := {}
	var expected_fill := Color.BLACK
	for row: Dictionary in model.hexes:
		ids[str(row.id)] = true
		expect.call(row.get("fill") is Color, "TFB 每格带作品层投影的填色 " + str(row.id))
		if str(row.id) == "C31.21":
			expected_fill = row.fill
	expect.call(ids.has("C31.21"), "TFB 盘面含剧本指定格 C31.21")
	var board: Control = Board.new()
	board.set_model(model)
	compare.call(board.orientation(), "flat-top", "共享盘面消费 TFB 的地图朝向")
	expect.call(board.hex_fill("C31.21") == expected_fill, "共享盘面消费 TFB 每格填色")
	board.free()


static func _crimea_board(expect: Callable, compare: Callable) -> void:
	var entry := WorksCatalog.scenario("03-eviction-notice")
	var request := OpeningRequest.make(entry, "solo", "soviet", 1977)
	var session := _open(request)
	expect.call(session != null, "克里米亚 03 共享场景可开会话")
	if session == null:
		return
	var model: Dictionary = CrimeaUi.board_model(session.view())
	expect.call((model.get("hexes", []) as Array).size() > 100, "克里米亚盘面模型覆盖 F 图相关格")
	expect.call((model.get("units", []) as Array).size() > 0, "克里米亚盘面模型带出初设算子")
	compare.call(model.get("hexOrientation", ""), "flat-top", "克里米亚作品层声明本作地图为 flat-top")
	var base: Dictionary = model.get("base", {})
	expect.call(FileAccess.file_exists(str(base.get("path", ""))), "克里米亚盘面带扫描底图（仓内半尺寸 F 图）")
	expect.call(base.get("missing", false) != true and base.get("crop") is Dictionary,
		"克里米亚 03 只用 F 图一段，底图裁到剧本图幅")
	for raw_dir: Variant in model.get("imageDirectories", []):
		expect.call(DirAccess.dir_exists_absolute(str(raw_dir)), "克里米亚贴图目录若给出必须真实存在")
	var face_units := 0
	for face_row: Dictionary in model.units:
		if not str(face_row.get("asset", "")).is_empty():
			face_units += 1
	expect.call(face_units > 0, "克里米亚盘面算子带印面贴图文件名（查共享 counter_faces 索引）")
	expect.call(CrimeaUi.terrain_fill("Spit") != CrimeaUi.FALLBACK_TERRAIN_FILL,
		"克里米亚地图色表覆盖 Spit")
	var sivash_rows := 0
	for row: Dictionary in model.hexes:
		expect.call(row.get("fill") is Color, "克里米亚每格带作品层投影的填色 " + str(row.id))
		expect.call(row.get("fill") != CrimeaUi.FALLBACK_TERRAIN_FILL,
			"克里米亚可见格地形不缺色 " + str(row.id) + " " + str(row.get("terrain", "")))
		if str(row.get("terrain", "")) == "Sivash":
			sivash_rows += 1
			expect.call(row.fill == CrimeaUi.terrain_fill("Sivash"), "Sivash 使用作品层本地图色")
	expect.call(sivash_rows > 0, "克里米亚盘面模型含 Sivash 格")
	var board: Control = Board.new()
	board.set_model(model)
	compare.call(board.orientation(), "flat-top", "共享盘面消费克里米亚的地图朝向")
	expect.call(board.has_base() and board.base_rect().size.x < 5994.0,
		"克里米亚共享盘面底图按 crop 收窄取景")
	expect.call(board.hex_fill("30.12") == CrimeaUi.terrain_fill("Sivash"),
		"共享盘面消费克里米亚 Sivash 填色")
	board.free()


static func _open(request: Dictionary) -> RefCounted:
	var opened: Dictionary = preload("res://scripts/session/series_session.gd").open(
		str(request.get("workId", "")), str(request.get("scenarioId", "")),
		int(request.get("seed", 0)), {})
	return opened.value if opened.ok else null


static func _open_scene(expect: Callable, compare: Callable, scenario_id: String, seat: String) -> void:
	var entry := WorksCatalog.scenario(scenario_id)
	var request := OpeningRequest.make(entry, "solo", seat, 1977)
	var scene: Control = MatchScene.new()
	scene.request_override = request
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(scene)
	scene._ready()
	expect.call(scene.session() != null, "%s 共享对局场景按开局请求打开会话" % scenario_id)
	if scene.session() == null:
		scene.queue_free()
		return
	expect.call(scene.board_view().hex_count() > 100, "%s 共享场景渲染六角格盘面" % scenario_id)
	expect.call(scene.board_view().unit_count() > 0, "%s 共享场景盘面带算子" % scenario_id)
	compare.call(scene.board_view().orientation(), "flat-top", "%s 共享场景盘面朝向由作品层注入" % scenario_id)
	expect.call(scene.shell_view() != null, "%s 共享场景挂载通规共享壳" % scenario_id)
	expect.call(scene.shell_view().drawer.visible, "%s 初设阶段打开操作抽屉" % scenario_id)
	var confirm := _button(scene.shell_view().drawer, "确认本方布设")
	expect.call(confirm != null, "%s 共享场景提供通用布设确认按钮" % scenario_id)
	expect.call(scene.l2_panel() != null, "%s 共享场景挂载 L2 专规面板" % scenario_id)
	if scene.l2_panel() != null:
		var texts: Array = []
		_collect_labels(scene.l2_panel(), texts)
		for banned: String in ["本回合无阵线记录", "无后勤记录", "图外空军盒为空", "当前无渡口/跨越条目"]:
			expect.call(not texts.has(banned), "%s L2 不显示空模块说明：%s" % [scenario_id, banned])
	scene.queue_free()


static func _optional_rules_lock(expect: Callable) -> void:
	var entry := WorksCatalog.scenario("05-partisan-army")
	var request := OpeningRequest.make(entry, "solo", "axis", 1977, "", ["21.2"])
	var scene: Control = MatchScene.new()
	scene.request_override = request
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(scene)
	scene._ready()
	expect.call(scene.session() != null, "共享对局场景接收选剧本页可选规则")
	if scene.session() != null:
		var state: Dictionary = scene.session().record().state
		var options: Dictionary = state.get("seriesRules", {}).get("options", {})
		expect.call(bool(options.get("proportionalLoss", false)),
			"21.2 在选剧本页决定后随会话装配")
		expect.call(not bool(options.get("artilleryFactors", true)),
			"未勾选的 HR-7 保持关闭")
	var buttons: Array = []
	_collect_buttons(scene, buttons)
	for label: String in buttons:
		for banned: String in ["比例损失", "HR-7", "可选规则", "炮兵因子"]:
			expect.call(not label.contains(banned),
				"进入对局后不提供可选规则开关：%s" % label)
	scene.queue_free()


static func _supply_controls_contract(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string("res://scripts/view/series_match.gd")
	expect.call(source.contains("supplySummary") and not source.contains("supplyPhase"),
		"共享补给 UI 只消费运行时摘要，不直接判断补给规则")
	var entry := WorksCatalog.scenario("05-partisan-army")
	var scene: Control = MatchScene.new()
	scene.request_override = OpeningRequest.make(entry, "solo", "axis", 1977)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(scene)
	scene._ready()
	if scene.session() == null:
		expect.call(false, "共享补给 UI 契约需先打开 TFB 会话")
		scene.queue_free()
		return
	var group_view := {"phase": "supply", "state": {"supplySummary": {
		"assess": {"inSupply": 3, "canEat": 4, "outOfSupply": 2},
		"groups": [
			{"hex": "C38.16", "unitIds": ["u1", "u2"], "cost": 3,
				"payments": [{"id": "soviet:hex:C38.16", "hex": "C38.16", "tokens": 12, "cost": 3}]},
			{"hex": "C39.17", "unitIds": ["u3"], "cost": 1, "payments": []},
		],
		"recovery": [], "pending": {}, "forage": [], "canClose": false,
	}}}
	_clear_scene_content(scene)
	scene._supply_controls(group_view)
	var labels: Array = []
	_collect_labels(scene.content(), labels)
	expect.call(labels.has("补给：在补给 3 · 可由补给源供养 4 · 断补 2"), "共享补给 UI 显示三类补给计数")
	expect.call(labels.has("C38.16 · 2 单位 · 需 3T") and labels.has("C39.17 · 1 单位 · 需 1T"),
		"共享补给 UI 逐堆显示断补堆叠")
	var buttons: Array = []
	_collect_buttons(scene.content(), buttons)
	expect.call(buttons.has("处理该堆") and buttons.has("掷断补骰"), "共享补给 UI 区分有付款来源与需掷骰的堆叠")
	expect.call(not buttons.has("结束补给，进入反应"), "共享补给 UI 未结算完不显示结束补给")
	var option_count := _option_item_count(scene.content())
	expect.call(option_count == 2, "共享补给 UI 的付款来源列表含掷骰与补给堆选项")
	_clear_scene_content(scene)
	scene._supply_controls({"phase": "supply", "state": {"supplySummary": {
		"assess": {"inSupply": 3, "canEat": 4, "outOfSupply": 2},
		"groups": [], "recovery": [], "forage": [], "canClose": false,
		"pending": {"hex": "C39.17", "dice": [5, 2], "losses": 2,
			"units": [{"id": "u1", "name": "第1团", "steps": 4}, {"id": "u2", "name": "第2团", "steps": 1}]},
	}}})
	labels.clear()
	_collect_labels(scene.content(), labels)
	buttons.clear()
	_collect_buttons(scene.content(), buttons)
	expect.call(labels.has("断补损耗 C39.17 · 骰 5·2 · 需 2 步"), "共享补给 UI 显示断补骰与所需步损")
	expect.call(buttons.has("确认分配") and not buttons.has("处理该堆"),
		"共享补给 UI 在步损分配期间只显示分配操作")
	var spins := 0
	for child: Node in scene.content().get_children():
		for grandchild: Node in child.get_children():
			if grandchild is SpinBox:
				spins += 1
	expect.call(spins == 2, "共享补给 UI 为待分配步损的单位提供步数输入")
	_clear_scene_content(scene)
	scene._supply_controls({"phase": "supply", "state": {}})
	expect.call(scene.content().get_child_count() == 0, "未接通补给的作品不显示空补给控件")
	_clear_scene_content(scene)
	scene._supply_controls({"phase": "supply", "state": {"supplySummary": {
		"assess": {"inSupply": 1, "canEat": 0, "outOfSupply": 0},
		"groups": [], "recovery": [], "pending": {}, "forage": [], "canClose": true,
	}}})
	buttons.clear()
	_collect_buttons(scene.content(), buttons)
	expect.call(buttons.has("结束补给，进入反应"), "共享补给 UI 结算完成后提供结束补给")
	scene.queue_free()


static func _standard_controls_contract(expect: Callable) -> void:
	var entry := WorksCatalog.scenario("05-partisan-army")
	var scene: Control = MatchScene.new()
	scene.request_override = OpeningRequest.make(entry, "solo", "axis", 1977)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(scene)
	scene._ready()
	if scene.session() == null:
		expect.call(false, "共享通规控件契约需先打开 TFB 会话")
		scene.queue_free()
		return
	expect.call(scene._barrage_entry_ids({"unitIds": ["art1", "art2"], "unitId": "art1"})
		== ["art1", "art2"], "通规炮击 UI 优先取完整 unitIds 列表")
	expect.call(scene._barrage_entry_ids({"unitId": "art1"}) == ["art1"],
		"通规炮击 UI 对单炮兵候选回退 unitId")
	var options := {
		"combats": [{"ids": ["u1"], "target": "C38.16", "label": "u1 → C38.16"}],
		"overruns": [{"ids": ["u2"], "target": "C38.17", "label": "u2 → C38.17", "attackerLead": "u2"}],
		"barrages": [{"unitId": "art1", "unitIds": ["art1", "art2"], "target": "C38.16",
			"label": "2 门炮兵合击 → C38.16"}],
	}
	_clear_scene_content(scene)
	scene.standard_controls({"phase": "combat", "actor": "axis", "state": {"pending": {}},
		"standardOptions": options})
	var labels: Array = []
	var buttons: Array = []
	_collect_labels(scene.content(), labels)
	_collect_buttons(scene.content(), buttons)
	var option_labels: Array = []
	_collect_option_labels(scene.content(), option_labels)
	expect.call(buttons.has("结束战斗，进入进击"), "通规 UI 在战斗阶段无待结算窗口时提供阶段收口")
	expect.call(buttons.has("战斗预览") and buttons.has("突袭"), "通规 UI 消费地面战斗与突袭候选")
	expect.call(option_labels.has("2 门炮兵合击 → C38.16")
		and buttons.has("炮击预览") and buttons.has("炮击开火"),
		"通规 UI 渲染多炮兵合击候选并回传完整 unitIds")
	_clear_scene_content(scene)
	scene.standard_controls({"phase": "combat", "actor": "axis",
		"state": {"pending": {"kind": "combat"}}, "standardOptions": options})
	buttons.clear()
	_collect_buttons(scene.content(), buttons)
	expect.call(not buttons.has("结束战斗，进入进击"),
		"通规 UI 在待结算窗口期间不提供结束战斗")
	scene._plugin = CrimeaUi
	CrimeaUi._coastal_choice = true
	var overrun_extras: Dictionary = scene.overrun_roll_action(
		{"ids": ["u2"], "target": "F45.10", "attackerLead": "u2"},
		{"phase": "movement", "actor": "axis",
			"state": {"scenarioId": "03-eviction-notice", "turn": 1}})
	expect.call(bool((overrun_extras.get("options", {}) as Dictionary).get("useCoastalDrm", false)),
		"通规 UI · 移动阶段突袭掷骰声明合并作品层 roll_action_extras 上下文选项")
	var overrun_inland: Dictionary = scene.overrun_roll_action(
		{"ids": ["u2"], "target": "36.11", "attackerLead": "u2"},
		{"phase": "movement", "actor": "axis",
			"state": {"scenarioId": "03-eviction-notice", "turn": 1}})
	expect.call(not overrun_inland.has("options"),
		"通规 UI · 突袭非海岸目标不并入海岸炮击选项")
	CrimeaUi._coastal_choice = false
	scene.queue_free()


static func _crimea_coastal_overrun_ui(expect: Callable) -> void:
	CrimeaUi._coastal_choice = false
	var host := PartisanHost.new()
	var view := {"phase": "movement", "actor": "axis",
		"state": {"scenarioId": "03-eviction-notice", "turn": 1, "units": {}, "spent": {},
			"kerchLedger": {"turn": 1, "routes": {}, "supplyReceivedT": {}}},
		"standardOptions": {"overruns": [{"ids": ["u2"], "target": "F45.10",
			"label": "u2 → 45.10", "attackerLead": "u2"}]}}
	CrimeaUi.fill(host, view)
	var check := _first_checkbox(host.content_root)
	expect.call(check != null and check.text == "海岸炮击支援 +2 DRM",
		"克里米亚03专规 UI · 移动阶段海岸突袭候选显示海岸炮击支援复选框")
	if check != null:
		check.button_pressed = true
		check.toggled.emit(true)
	var extras: Dictionary = CrimeaUi.roll_action_extras("overrun",
		{"kind": "overrun", "hex": "45.10", "phase": "movement", "actor": "axis",
			"scenarioId": "03-eviction-notice"})
	expect.call(extras == {"options": {"useCoastalDrm": true}},
		"克里米亚03专规 UI · 海岸突袭掷骰附带 useCoastalDrm 选项")
	var inland: Dictionary = CrimeaUi.roll_action_extras("overrun",
		{"kind": "overrun", "hex": "36.11", "phase": "movement", "actor": "axis",
			"scenarioId": "03-eviction-notice"})
	expect.call(inland.is_empty(), "克里米亚03专规 UI · 非海岸目标不附带海岸炮击支援")
	var wrong_phase: Dictionary = CrimeaUi.roll_action_extras("overrun",
		{"kind": "overrun", "hex": "45.10", "phase": "combat", "actor": "axis",
			"scenarioId": "03-eviction-notice"})
	expect.call(wrong_phase.is_empty(), "克里米亚03专规 UI · 突袭海岸炮击选项仅限移动阶段")
	if check != null:
		check.button_pressed = false
		check.toggled.emit(false)
	CrimeaUi._coastal_choice = false


static func _first_checkbox(node: Node) -> CheckBox:
	if node is CheckBox:
		return node
	for child: Node in node.get_children():
		var found := _first_checkbox(child)
		if found != null:
			return found
	return null


static func _clear_scene_content(scene: Control) -> void:
	for child: Node in scene.content().get_children():
		child.free()


static func _option_item_count(node: Node) -> int:
	if node is OptionButton:
		return (node as OptionButton).item_count
	for child: Node in node.get_children():
		var count := _option_item_count(child)
		if count > 0:
			return count
	return 0


static func _collect_buttons(node: Node, labels: Array) -> void:
	if node is Button and (node as Button).text != "":
		labels.append((node as Button).text)
	for child: Node in node.get_children():
		_collect_buttons(child, labels)


static func _l2_skips_empty_sections(expect: Callable) -> void:
	var panel = L2Panel.new()
	var view := {
		"common": {"date": "1944-01-01", "turn": 1, "phase": "movement", "actor": "axis",
			"footer": {}, "hex": {}, "stacks": []},
		"modules": {
			"front_posture": {"enabled": true, "fronts": []},
			"logistics": {"enabled": true, "counters": []},
			"rail": {"enabled": true, "capacity": {"title": "运力", "rows": [{"label": "干线", "value": "2"}]}},
		},
	}
	panel.set_l2({"modules": {"front_posture": {"enabled": true}, "logistics": {"enabled": true}, "rail": {"enabled": true}}}, view)
	var texts: Array = []
	_collect_labels(panel, texts)
	expect.call(not texts.has("阵线姿态"), "无投影的阵线姿态整段不显示")
	expect.call(not texts.has("后勤盘点"), "无投影的后勤盘点整段不显示")
	expect.call(texts.has("铁路运力"), "有投影的模块照常显示")
	panel.free()


static func _collect_option_labels(node: Node, texts: Array) -> void:
	if node is OptionButton:
		var options := node as OptionButton
		for index in options.item_count:
			texts.append(options.get_item_text(index))
	for child: Node in node.get_children():
		_collect_option_labels(child, texts)


static func _collect_labels(node: Node, texts: Array) -> void:
	if node is Label and (node as Label).text != "":
		texts.append((node as Label).text)
	for child: Node in node.get_children():
		_collect_labels(child, texts)


static func _button(node: Node, title: String) -> Button:
	if node is Button and (node as Button).text == title:
		return node as Button
	for child: Node in node.get_children():
		var found := _button(child, title)
		if found != null:
			return found
	return null