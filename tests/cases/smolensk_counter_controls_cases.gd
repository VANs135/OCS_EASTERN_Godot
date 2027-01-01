extends RefCounted

const Match := preload("res://works/smolensk/runtime/match.gd")
const Session := preload("res://scripts/session/match_session.gd")
const Table := preload("res://works/smolensk/view/table.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const SCENARIO := "01-smolensk-campaign"
const INFANTRY := ["land-77", "land-78"]


static func run(ctx: Dictionary) -> void:
	_setup(ctx.expect)
	_batch(ctx.expect)
	_selection(ctx.expect)


static func _send(session: RefCounted, action: Dictionary) -> Dictionary:
	return session.dispatch({"kind": "command", "revision": session.revision(), "action": action})


static func _movement() -> RefCounted:
	var game: RefCounted = Match.start(1977, SCENARIO).value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.clear_caches()
	return game


static func _setup(expect: Callable) -> void:
	var game: RefCounted = Match.start(1977, SCENARIO).value
	game.confirm_setup()
	var ids := ["land-213", "land-214"]
	expect.call(game.setup_move_group(ids, "34.17").ok, "苏军初设放置两个步兵师")
	var session := Session.from_match(game)
	var before : Dictionary = session.state()
	expect.call(not _send(session, {"type": "flip", "unitIds": ids}).ok, "初设不能绕过初设翻面限制")
	expect.call(_send(session, {"type": "setup-flip", "unitIds": ids}).ok and ids.all(
		func(id: String): return game.state.units[id].moveMode), "初设批量翻面")
	expect.call(session.undo() and game.state == before, "初设同时恢复两枚朝向")


static func _batch(expect: Callable) -> void:
	var game := _movement()
	var session := Session.from_match(game)
	var before : Dictionary = session.state()
	for ids: Variant in [[], ["land-77", "land-77"], ["land-77", "land-80"], ["land-77", "land-213"], [3], "land-77"]:
		expect.call(not _send(session, {"type": "flip", "unitIds": ids}).ok and session.revision() == 0,
			"拒绝重复、无效、非战斗或敌方名单 %s" % [ids])
	game.state.units["land-78"].disorganized = true
	var dg : Dictionary = session.state()
	var flip := {"type": "flip", "unitIds": INFANTRY}
	expect.call(not _send(session, flip).ok and game.state == dg and not session.can_undo(),
		"第二枚 DG 时首枚翻面和日志完整回滚")
	game.state = before.duplicate(true)
	game.state.units["land-80"].cargo = 1
	session = Session.from_match(game)
	expect.call(_send(session, flip).ok and session.revision() == 1, "两团翻面只记一条命令")
	var after_flip : Dictionary = session.state()
	var fuel := {"type": "fuel", "unitIds": INFANTRY, "source": "land-80"}
	expect.call(not _send(session, fuel).ok and game.state == after_flip and session.revision() == 1,
		"库存仅 1 T，第二枚失败时恢复首枚燃料、库存及日志")
	expect.call(not _send(session, {"type": "fuel", "method": "formation", "unitIds": INFANTRY,
		"source": "axis:hex:05.27"}).ok and game.state == after_flip, "禁止将编队支付重复套用到逐枚名单")
	fuel.source = "axis:hex:05.27"
	expect.call(_send(session, fuel).ok and game.state.dumps[fuel.source].tokens == after_flip.dumps[fuel.source].tokens - 2
		and INFANTRY.all(func(id: String): return game.state.units[id].fueled), "同一补给站逐枚供油 2 T")
	var after_fuel : Dictionary = session.state()
	expect.call(not _send(session, fuel).ok and game.state == after_fuel, "重复供油不扣库存")
	expect.call(session.undo() and game.state == after_flip, "一次撤回恢复全部库存和燃料")
	expect.call(session.undo() and not game.state.units["land-77"].moveMode and not session.can_undo(),
		"失败命令不额外占用撤回")


static func _selection(expect: Callable) -> void:
	var game := _movement()
	var table := Table.new()
	table._game = game
	table._session = Session.from_match(game)
	table._hud = Table.Hud.new()
	table.add_child(table._hud)
	table._briefing = false
	var before : Dictionary = table._session.state()
	table._select_hexes(["14.27", "24.24"], false, false)
	expect.call(table._march_ids().size() == 5 and table._march.has("land-80"), "框选 20 摩全堆，排除敌方")
	table._toggle_formation()
	expect.call(table._highlight_formation == "20 Mtr Div", "高亮所属编队")
	table._toggle_formation()
	table._select_hexes(["14.27", "05.27"], true, false)
	expect.call(table._cross_hex_selection() and table._march.size() == 8, "Shift 跨格追加且不重复")
	table._pick_hex("15.27")
	expect.call(game.state == before and table._session.revision() == 0, "跨格多选不能仅移动领头单位")
	table._select_hexes(["05.27"], false, true)
	expect.call(not table._cross_hex_selection() and table._march.size() == 5, "Ctrl 移除整格")
	table._flip_selected()
	expect.call(table._fuel_targets().size() == 4 and not game.state.units["land-80"].moveMode,
		"批量翻面保留编队卡车，四枚需要供油")
	var paid := _send(table._session, {"type": "fuel", "source": "land-80", "unitIds": table._fuel_targets()})
	expect.call(paid.ok and game.state.units["land-80"].cargo == 0, "从编队卡车一次支付 4 T")
	table._map = Table.Canvas.new()
	table.add_child(table._map)
	table._map.size = Vector2(1440, 834)
	table._map.preview_obstacle = Rect2(12, 10, 300, 202)
	var label: Rect2 = table._map._route_label_box(Vector2(580, 380), 180)
	expect.call(label.get_center().x == 580, "单位浮窗在左侧时路线费用仍跟随目的格")
	for pos: Vector2 in [Vector2(328, 120), Vector2(154, 220), Vector2(1420, 20)]:
		label = table._map._route_label_box(pos, 180)
		expect.call(not label.intersects(table._map.preview_obstacle) and label.end.x <= table._map.size.x,
			"路线费用避开浮窗和地图右边界")
	table._plot_reach()
	table._hover = "16.27"
	table._preview_route()
	expect.call(table._map.preview == ["14.27", "15.27", "16.27"] and table._map.preview_text.contains("耗 1 MP"),
		"整堆预览用真实 MP，不把寻路评分当作 MP")
	table._hover = "14.27"
	table._preview_route()
	expect.call(table._map.preview.is_empty() and table._map.preview_text == "", "回到起点清除预览")
	table._march.clear()
	table._unit_id = "land-80"
	table._plot_reach()
	table._hover = "10.28"
	table._preview_route()
	expect.call(table._map.preview == ["14.27", "13.27", "12.27", "11.27", "10.27", "10.28"]
		and table._map.preview_text.contains("耗 5 MP") and table._session.revision() == 2,
		"单枚悬停预览最低 MP 路径，预览不写入命令")
	table.free()
