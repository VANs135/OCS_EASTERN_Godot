extends RefCounted

## 通规集 UI 四题共享层独立用例：宿主契约、行军窗口、初设窗口、战斗交互。
## 不加载任何作品数据、作品运行时或贴图；只验证共享模型与通用夹具可脱离作品复用。

const Host := preload("res://scripts/view/series_ui/series_match_host.gd")
const MoveUI := preload("res://scripts/view/series_ui/series_move_ui.gd")
const SetupUI := preload("res://scripts/view/series_ui/series_setup_ui.gd")
const CombatUI := preload("res://scripts/view/series_ui/series_combat_ui.gd")
const AdvanceUI := preload("res://scripts/view/series_ui/series_advance_ui.gd")
const RetreatUI := preload("res://scripts/view/series_ui/series_retreat_ui.gd")
const Shell := preload("res://scripts/view/series_ui/series_shell.gd")
const SeriesWindow := preload("res://scripts/view/series_ui/series_window.gd")
const Theme32 := preload("res://scripts/view/series_ui/series_theme.gd")
const Fixtures := preload("res://tests/fixtures/series_ui_fixtures.gd")
const FLOW_FILES := ["series_match_host.gd", "series_move_ui.gd", "series_setup_ui.gd", "series_combat_ui.gd",
	"series_advance_ui.gd", "series_retreat_ui.gd"]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	_host_contract(expect, compare)
	_two_fixture_shells(expect, compare)
	_host_click_and_window(expect, compare)
	_move_flow(expect, compare)
	_setup_flow(expect, compare)
	_combat_flow(expect, compare)
	_advance_flow(expect, compare)
	_retreat_flow(expect, compare)
	_retreat_followers_extra(expect, compare)
	_shell_window(expect, compare)
	_boundary(expect)


static func _host_contract(expect: Callable, compare: Callable) -> void:
	var host := Host.new()
	var missing: Dictionary = host.configure({})
	expect.call(not missing.ok and missing.missing.has("model") and missing.missing.has("hexCenter"),
		"宿主契约 · 缺必填提供者时列出缺项")
	var model := {"turn": 1, "units": [{"id": "u1", "side": "red"}]}
	var seen: Array = []
	var providers := {
		"model": func() -> Dictionary: return model,
		"candidates": func(kind: String, query: Dictionary) -> Array:
			seen.append([kind, str(query.get("unitId", ""))])
			return [{"hex": "01.02", "cost": 2.0}],
		"hexCenter": func(hex: String) -> Vector2: return Vector2(100, 200) if hex == "01.02" else Vector2.ZERO,
		"unitFactory": func(piece: Dictionary, _definition: Dictionary, selected: bool) -> Control:
			var stub := Button.new()
			stub.name = "FixtureTile" if selected else "FixtureTileOff"
			stub.text = str(piece.get("name", ""))
			return stub,
		"submit": func(payload: Dictionary, _raw: Dictionary) -> String: return "submitted:" + str(payload.get("id", "")),
		"cancel": func(_payload: Dictionary, _raw: Dictionary) -> String: return "cancelled",
		"reject": func(_payload: Dictionary, _raw: Dictionary) -> String: return "rejected",
		"select": func(payload: Dictionary, _raw: Dictionary) -> String: return "selected:" + str(payload.get("unitId", "")),
		"close": func(_payload: Dictionary, _raw: Dictionary) -> String: return "closed",
		"undo": func(_payload: Dictionary, _raw: Dictionary) -> String: return "undone",
	}
	var configured: Dictionary = host.configure(providers)
	expect.call(configured.ok and configured.missing.is_empty(), "宿主契约 · 完整提供者通过")
	var read := host.read_model()
	compare.call(read.turn, 1, "宿主契约 · 只读模型")
	(read.units as Array).clear()
	compare.call((model.units as Array).size(), 1, "宿主契约 · 窗口改模型副本不写回权威状态")
	var rows: Array = host.candidates("hexes", {"unitId": "u1"})
	compare.call(rows.size(), 1, "宿主契约 · 合法候选来自宿主")
	compare.call(seen[0], ["hexes", "u1"], "宿主契约 · 候选查询原样转发")
	(rows[0] as Dictionary)["hex"] = "99.99"
	compare.call(str(host.candidates("hexes", {})[0].hex), "01.02", "宿主契约 · 候选返回深拷贝")
	expect.call(host.hex_center("01.02").is_equal_approx(Vector2(100, 200)), "宿主契约 · 格心由宿主提供")
	expect.call(host.hex_center("").is_equal_approx(Vector2.ZERO), "宿主契约 · 未知格回退原点")
	var tile: Control = host.unit_tile({"name": "甲"}, {}, true)
	expect.call(tile.name == "FixtureTile" and tile.custom_minimum_size.is_equal_approx(Vector2(40, 40)),
		"宿主契约 · 注入算子工厂并守通用尺寸")
	tile.free()
	var fallback_host := Host.new()
	fallback_host.configure({
		"model": func() -> Dictionary: return {},
		"candidates": func(_kind: String, _query: Dictionary) -> Array: return [],
		"hexCenter": func(_hex: String) -> Vector2: return Vector2.ZERO,
		"unitFactory": func(_p: Dictionary, _d: Dictionary, _s: bool) -> Control: return null,
		"submit": func(_p: Dictionary, _r: Dictionary) -> void: pass,
		"cancel": func(_p: Dictionary, _r: Dictionary) -> void: pass,
		"reject": func(_p: Dictionary, _r: Dictionary) -> void: pass,
	})
	var fallback: Control = fallback_host.unit_tile({"name": "乙"}, {}, false)
	expect.call(fallback is Button and (fallback as Button).text == "乙", "宿主契约 · 无贴图时回退通用棋子格")
	fallback.free()
	compare.call(host.dispatch_result({"outcome": "submit", "payload": {"id": "c1"}}).value,
		"submitted:c1", "宿主契约 · 提交回调")
	compare.call(host.dispatch_result({"outcome": "cancel"}).value, "cancelled", "宿主契约 · 取消回调")
	compare.call(host.dispatch_result({"outcome": "close"}).value, "closed", "宿主契约 · 关闭回调")
	compare.call(host.dispatch_result({"outcome": "undo"}).value, "undone", "宿主契约 · 撤回回调")
	compare.call(host.dispatch_result({"outcome": "select", "payload": {"unitId": "u9"}}).value,
		"selected:u9", "宿主契约 · 选择回调")
	compare.call(host.dispatch_result({"outcome": "reject", "payload": {"message": "bad"}}).value,
		"rejected", "宿主契约 · 拒绝回调")
	expect.call(not host.dispatch_result({"outcome": "nope"}).ok, "宿主契约 · 未知结果拒绝")
	# 两套不同阵营名/贴图/动作的数据复用同一宿主契约，不写死作品。
	var datasets := [
		{"side": "北军", "name": "第一营", "actions": ["move"]},
		{"side": "南军", "name": "第二营", "actions": ["move", "combat"]},
	]
	for data: Dictionary in datasets:
		var reused := Host.new()
		var ok: Dictionary = reused.configure({
			"model": func() -> Dictionary: return data,
			"candidates": func(_kind: String, _query: Dictionary) -> Array: return (data.actions as Array).duplicate(),
			"hexCenter": func(_hex: String) -> Vector2: return Vector2(8, 8),
			"unitFactory": func(piece: Dictionary, _d: Dictionary, _s: bool) -> Control:
				var button := Button.new()
				button.text = str(piece.get("name", ""))
				return button,
			"submit": func(_p: Dictionary, _r: Dictionary) -> String: return str(data.side),
			"cancel": func(_p: Dictionary, _r: Dictionary) : pass,
			"reject": func(_p: Dictionary, _r: Dictionary) : pass,
		})
		var candidate: Array = reused.candidates("actions", {"unitId": "x"})
		compare.call(candidate, data.actions, "宿主契约 · 夹具 %s 可用动作由数据决定" % str(data.side))
		var fixture_tile: Control = reused.unit_tile({"name": data.name}, {}, false)
		compare.call((fixture_tile as Button).text, data.name, "宿主契约 · 夹具 %s 贴图名" % str(data.side))
		expect.call(ok.ok, "宿主契约 · 夹具 %s 配置通过" % str(data.side))
		fixture_tile.free()



static func _two_fixture_shells(expect: Callable, compare: Callable) -> void:
	var datasets: Array = Fixtures.datasets()
	compare.call(datasets.size(), 2, "双夹具 · 两套不同数据")
	expect.call(str(datasets[0].title) != str(datasets[1].title), "双夹具 · 阵营名与标题不同")
	expect.call(datasets[0].actions != datasets[1].actions, "双夹具 · 可用动作不同")
	expect.call(datasets[0].units[0].texture != datasets[1].units[0].texture, "双夹具 · 贴图资源不同")
	var host := Host.new()
	for data: Dictionary in datasets:
		var ok: Dictionary = host.configure({
			"model": func() -> Dictionary: return data,
			"candidates": func(kind: String, _query: Dictionary) -> Array:
				return (data.actions as Array).duplicate() if kind == "actions" else [],
			"hexCenter": func(_hex: String) -> Vector2: return Vector2(12, 12),
			"unitFactory": func(piece: Dictionary, _definition: Dictionary, selected: bool) -> Control:
				var button := Button.new()
				button.name = "FixtureTile"
				button.text = str(piece.get("name", ""))
				button.icon = piece.get("texture", null)
				button.flat = not selected
				return button,
			"submit": func(_payload: Dictionary, _raw: Dictionary) -> void: pass,
			"cancel": func(_payload: Dictionary, _raw: Dictionary) -> void: pass,
			"reject": func(_payload: Dictionary, _raw: Dictionary) -> void: pass,
		})
		expect.call(ok.ok, "双夹具 · 同一宿主契约接受 %s" % str(data.title))
		compare.call(host.candidates("actions"), data.actions, "双夹具 · %s 可用动作" % str(data.id))
		var unit_row: Dictionary = (data.units as Array)[0]
		var tile: Control = host.unit_tile(unit_row, (data.definitions as Dictionary).get(unit_row.definitionId, {}), true)
		expect.call(tile is Button and (tile as Button).icon == unit_row.texture
			and (tile as Button).text == str(unit_row.name), "双夹具 · %s 贴图与名承接" % str(data.id))
		var shell := Shell.new()
		shell.build(Control.new(), {
			"sides": data.sides,
			"tileFactory": func(piece: Dictionary, definition: Dictionary, selected: bool) -> Control:
				return host.unit_tile(piece, definition, selected, Theme32.TRAY_SIZE),
		})
		var side_ids: Array = (data.sides as Array).map(func(row: Dictionary) -> String: return str(row.id))
		expect.call(shell._side_buttons.has(side_ids[0]) and shell._side_buttons.has(side_ids[1]),
			"双夹具 · %s 壳按数据生成双方按钮" % str(data.id))
		expect.call(shell._side_buttons.has(side_ids[0]) or shell._side_buttons.has(side_ids[1]),
			"双夹具 · %s 双方按钮存在" % str(data.id))
		shell.update_tray(data.units, data.definitions, str(unit_row.id), false)
		expect.call(shell._tray.visible and shell._tray_row.get_child_count() == (data.units as Array).size(),
			"双夹具 · %s 堆叠条按数据出棋子格" % str(data.id))
		var tray_tile: Control = shell._tray_row.get_child(0)
		expect.call((tray_tile as Button).icon == unit_row.texture,
			"双夹具 · %s 堆叠条使用数据贴图" % str(data.id))
		shell.free()
		tile.free()

static func _host_click_and_window(expect: Callable, compare: Callable) -> void:
	var host := Host.new()
	host.set_task_window({"open": true, "kind": "combat", "mandatory": false})
	var first: Dictionary = host.route_map_click("05.27")
	expect.call(first.consumed and first.route == "window" and first.once, "点击路由 · 任务窗先消费一次点击")
	var second: Dictionary = host.route_map_click("05.27")
	expect.call(second.consumed and second.route == "blocked" and not second.once,
		"点击路由 · 同一点击不再触发普通选格")
	host.set_task_window({"open": true, "kind": "combat", "mandatory": true})
	compare.call(host.route_map_click("05.27").route, "blocked", "点击路由 · 必答项不可被普通面板覆盖")
	host.clear_task_window()
	compare.call(host.route_map_click("05.27").route, "map", "点击路由 · 关闭窗口后恢复普通选格")
	var combat: Dictionary = Host.window_placement("combat", Vector2(1280, 720))
	expect.call(combat.side == "left" and combat.mode == "float", "浮窗落点 · 战斗靠左")
	var normal: Dictionary = Host.window_placement("supply", Vector2(1280, 720))
	expect.call(normal.side == "right" and normal.mode == "float", "浮窗落点 · 普通任务窗靠右")
	var reinforcement: Dictionary = Host.window_placement("reinforcement", Vector2(1280, 720))
	expect.call(reinforcement.side == "right" and reinforcement.full and reinforcement.height == 720.0,
		"浮窗落点 · 增援为右侧整栏")
	expect.call(bool(combat.draggable) and bool(combat.collapsible) and bool(combat.doubleClickReset),
		"浮窗落点 · 可拖动/折叠/双击复位")
	var moved: Vector2 = Host.drag_window(Vector2(100, 80), Vector2(-500, 30), Rect2(0, 0, 800, 600), Vector2(320, 400))
	compare.call(moved, Vector2(0, 110), "浮窗拖动 · 限幅在视口内")
	var collapsed: Dictionary = Host.collapse_window(true)
	expect.call(bool(collapsed.collapsed) and bool(collapsed.keepContent) and not bool(collapsed.bodyVisible),
		"浮窗折叠 · 隐藏内容但保留数据")
	var locked: Dictionary = Host.confirm_abandon({"fixed": true}, true)
	expect.call(not locked.ok and locked.errorCode == "ui_setup_fixed", "初设放弃 · 固定项目不可动")
	var armed: Dictionary = Host.confirm_abandon({"abandonable": true}, false)
	expect.call(not armed.ok and armed.needConfirm, "初设放弃 · 首次要求二次确认")
	expect.call(bool(Host.confirm_abandon({"abandonable": true}, true).confirmed),
		"初设放弃 · 二次确认后放行")


static func _move_flow(expect: Callable, compare: Callable) -> void:
	var units := [
		{"id": "A", "side": "red", "hex": "05.27", "kind": "ground"},
		{"id": "B", "side": "red", "hex": "05.27", "kind": "ground"},
		{"id": "C", "side": "blue", "hex": "05.27", "kind": "ground"},
	]
	var group: Array = MoveUI.begin_group("A", units, "red", {"A": true, "B": true})
	compare.call(group, ["A", "B"], "行军窗口 · 同格同方可动单位成组")
	var state := {"moving": group, "actor": "red", "phase": "movement",
		"units": {"A": units[0], "B": units[1]}}
	var click_a: Dictionary = MoveUI.tray_click(state, "A")
	expect.call(click_a.action == "stop" and click_a.command == {"type": "stop", "unitId": "A"}
		and not click_a.close and click_a.remaining == ["B"], "行军窗口 · 点掉 A 只停 A")
	var click_b: Dictionary = MoveUI.tray_click({"moving": ["B"], "actor": "red", "phase": "movement",
		"units": {"B": units[1]}}, "B")
	expect.call(click_b.action == "stop" and click_b.close, "行军窗口 · 最后一枚停下才收窗")
	var select: Dictionary = MoveUI.tray_click({"moving": [], "actor": "red", "phase": "movement"}, "A")
	expect.call(select.action == "select", "行军窗口 · 非移动组点底栏为选择")
	var transport := {"id": "T", "side": "red", "hex": "05.27", "kind": "transport", "transportPoints": 3}
	var pause: Dictionary = MoveUI.tray_click({"moving": ["T"], "actor": "red", "phase": "movement",
		"units": {"T": transport}, "transportPause": true}, "T")
	expect.call(pause.action == "pause" and pause.command.type == "stop"
		and bool(pause.command.pause), "行军窗口 · 运输点暂停命令与停车同形")
	compare.call(MoveUI.pause_command("T"), {"type": "stop", "unitId": "T", "pause": true},
		"行军窗口 · 运输点暂停命令形状")
	var routed: Dictionary = MoveUI.map_click({"activeUnit": "A", "paths": {"06.27": ["05.27", "06.27"]}},
		"06.27", {"06.27": 1.5})
	expect.call(routed.action == "move" and routed.command.target == "06.27" and routed.cost == 1.5
		and routed.path.size() == 2, "行军窗口 · 地图点击只转发宿主候选")
	compare.call(MoveUI.map_click({"activeUnit": "A"}, "06.28", {"06.27": 1.5}).action, "inspect",
		"行军窗口 · 无候选不抢普通选格")
	var preview: Dictionary = MoveUI.route_preview(["05.27", "06.27", "06.28"], 3.0, 8.0, 2.0)
	expect.call(preview.cells == 2 and preview.remaining == 3.0 and str(preview.label).contains("剩 3 MP"),
		"行军窗口 · 路线预览显示路径与余量")
	var actions: Array = MoveUI.window_actions({"canUndoStep": true, "transport": true, "canCancel": true})
	var ids: Array = actions.map(func(item: Dictionary) -> String: return str(item.id))
	compare.call(ids, ["undo-step", "pause", "cancel"], "行军窗口 · 按需出撤销一步/暂停/取消")
	var no_actions: Array = MoveUI.window_actions({"canUndoStep": false, "transport": false, "canCancel": true})
	var no_ids: Array = no_actions.map(func(item: Dictionary) -> String: return str(item.id))
	expect.call(no_ids == ["cancel"], "行军窗口 · 不摆无效按钮也无独立结束移动键")
	expect.call(not MoveUI.window_actions({"canUndoStep": true, "transport": true}).any(
		func(item: Dictionary) -> bool: return str(item.label).contains("结束移动")), "行军窗口 · 无独立结束移动键")
	var undo_ok: Dictionary = MoveUI.undo_feedback({"ok": true, "hex": "06.27", "atOrigin": false})
	expect.call(undo_ok.action == "continue" and str(undo_ok.label).contains("06.27"), "行军窗口 · 撤销退一格反馈")
	var undo_origin: Dictionary = MoveUI.undo_feedback({"ok": true, "hex": "05.27", "atOrigin": true})
	expect.call(undo_origin.action == "cancel-supported" and str(undo_origin.label).contains("起点"),
		"行军窗口 · 退至起点可取消改选")
	var sealed: Dictionary = MoveUI.undo_feedback({"ok": false, "errorCode": "sealed"})
	expect.call(not sealed.ok and str(sealed.label).contains("封账"), "行军窗口 · 封账后不可越界")
	var boxed_units := [
		{"id": "x1", "side": "red", "hex": "01.01"},
		{"id": "x2", "side": "red", "hex": "01.02"},
		{"id": "x3", "side": "red", "hex": "01.02"},
		{"id": "x4", "side": "blue", "hex": "01.03"},
	]
	var centers := {"01.01": Vector2(10, 10), "01.02": Vector2(30, 10), "01.03": Vector2(50, 10)}
	compare.call(MoveUI.box_selection(boxed_units, centers, Rect2(0, 0, 60, 20), "red"),
		["x1", "x2", "x3"], "行军窗口 · 跨格框选去重且排除敌我异方")
	compare.call(MoveUI.box_selection(boxed_units, centers, Rect2(20, 0, 20, 20), "red"),
		["x2", "x3"], "行军窗口 · 同堆框选只取框内格")
	expect.call(MoveUI.scroll_to_selection(range(15).map(func(i: int) -> String: return str(i)), "13").needsScroll,
		"行军窗口 · 第 13 枚及以后可滚动选中")
	expect.call(not MoveUI.follow_group(["A", "B"], "Z").allowed, "行军窗口 · 移动中不跟随组外单位")


static func _setup_flow(expect: Callable, compare: Callable) -> void:
	var tabs: Array = SetupUI.section_tabs(SetupUI.DEFAULT_SECTIONS, "units", {"units": 2, "sp": 1, "air": 0})
	expect.call(tabs.size() == 3 and tabs[2].dimmed and tabs[0].active, "初设窗口 · 三段计数与空段压暗")
	var units := [
		{"id": "g1", "side": "red", "kind": "ground", "hex": "01.01"},
		{"id": "sp1", "side": "red", "kind": "transport", "transportPoints": 3, "hex": "01.01"},
		{"id": "a1", "side": "red", "kind": "aircraft", "hex": "01.01", "active": true, "steps": 2, "printedSteps": 2},
		{"id": "a2", "side": "red", "kind": "aircraft", "hex": "01.01", "active": true, "steps": 1, "printedSteps": 2},
		{"id": "a3", "side": "red", "kind": "aircraft", "hex": "", "active": false, "steps": 2, "printedSteps": 2},
		{"id": "a4", "side": "red", "kind": "aircraft", "hex": "", "active": false, "steps": 1, "printedSteps": 2},
	]
	compare.call(SetupUI.section_counts(units), {"units": 1, "sp": 1, "air": 4}, "初设窗口 · 分段数量")
	var groups: Array = SetupUI.group_aircraft(units.filter(func(u: Dictionary) -> bool: return u.kind == "aircraft"))
	compare.call(groups.map(func(g: Dictionary) -> String: return str(g.id)),
		["active-ready", "active-reduced", "inactive-ready", "inactive-reduced"],
		"初设窗口 · 飞机四态固定排列")
	expect.call(groups.all(func(g: Dictionary) -> bool: return int(g.count) > 0), "初设窗口 · 空组隐藏")
	var only_active: Array = SetupUI.group_aircraft([{"id": "p1", "kind": "aircraft", "active": true, "steps": 2}])
	compare.call(only_active.size(), 1, "初设窗口 · 无未激活飞机时不摆空组")
	compare.call(SetupUI.group_by_face([{"id": "p1", "definitionId": "F1"}, {"id": "p2", "definitionId": "F1"}]).size(),
		1, "初设窗口 · 按牌面分组")
	compare.call(SetupUI.group_by_face([{"id": "p1", "definitionId": "F1"}, {"id": "p2", "definitionId": "F1"}])[0].count,
		2, "初设窗口 · 同牌面计数")
	var base3 := {"kind": "hex", "level": 3}
	var full: Dictionary = SetupUI.activation_capacity(base3, 7, 1)
	expect.call(not full.ok and full.reason == "ui_setup_air_stack" and full.remaining == 0,
		"初设窗口 · 三级机场 7 架激活后拒绝第 8 架")
	expect.call(bool(SetupUI.activation_capacity(base3, 6, 1).ok), "初设窗口 · 三级机场激活未满可落位")
	expect.call(bool(SetupUI.activation_capacity(base3, 0, 100).ok) == false, "初设窗口 · 非激活不占机位但整备容量仍限")
	var offmap := {"kind": "offmap", "unlimited": true}
	expect.call(bool(SetupUI.activation_capacity(offmap, 99, 20).ok), "初设窗口 · 图外盒不限机位")
	var inactive_only := [{"id": "p1", "side": "red", "kind": "aircraft", "active": false, "hex": "01.01"}]
	compare.call(SetupUI.sole_active_count(inactive_only, "01.01"), 0, "初设窗口 · 非激活不占激活机位")
	var batch: Dictionary = SetupUI.batch_activate_command(base3, 6, ["p1", "p2"])
	expect.call(not batch.ok and (batch.placed as Array).is_empty() and (batch.command as Dictionary).is_empty(),
		"初设窗口 · 批量超容量整批不落位")
	var batch_ok: Dictionary = SetupUI.batch_activate_command(base3, 5, ["p1", "p2"], "01.01")
	expect.call(bool(batch_ok.ok) and batch_ok.command.type == "setup-air-batch"
		and batch_ok.command.hex == "01.01" and batch_ok.command.unitIds == ["p1", "p2"],
		"初设窗口 · 批量容量内整批通过且命令形状统一")
	compare.call(SetupUI.legal_hexes({"kind": "aircraft", "active": true}, ["01.01", "02.01", "02.01"],
		{"01.01": 1}, 1), ["02.01"], "初设窗口 · 合法格高亮去重并排除占用")
	compare.call(SetupUI.offmap_points([]), [], "初设窗口 · 没有图外盒时不画空点")
	compare.call(SetupUI.offmap_points([{"id": "box", "label": "盒", "unlimited": true}]).size(), 1,
		"初设窗口 · 图外落点由作品数据给出")
	var switched: Dictionary = SetupUI.side_changed({"side": "red", "selected": "u1", "selectedHex": "01.01",
		"highlight": ["01.01"]}, "blue")
	expect.call(switched.changed and switched.selected == "" and switched.selectedHex == ""
		and (switched.highlight as Array).is_empty(), "初设窗口 · 切方清选择")
	expect.call(SetupUI.side_changed({"side": "red", "selected": "u1"}, "red").selected == "u1",
		"初设窗口 · 同方切换不清选择")
	compare.call(SetupUI.side_counts(units, "red"), {"total": 6, "units": 1, "sp": 1, "air": 4, "offmap": 2},
		"初设窗口 · 剩余数与盘面相符")
	var no_actions: Dictionary = SetupUI.primary_action([{"id": "a", "enabled": false}])
	expect.call(not bool(no_actions.visible), "初设窗口 · 无可用操作不渲染主按钮")
	var unique: Dictionary = SetupUI.primary_action([{"id": "finish", "enabled": true}], true)
	expect.call(bool(unique.visible) and bool(unique.auto) and str(unique.action.id) == "finish",
		"初设窗口 · 唯一主操作自动成为主键")
	expect.call(bool(SetupUI.auto_place(["01.01"]).auto), "初设窗口 · 唯一合法格自动放置")
	expect.call(not bool(SetupUI.auto_place(["01.01"], true).auto), "初设窗口 · 固定初设不自动挪动")
	expect.call(not bool(SetupUI.abandon_gate({"fixed": true}).ok), "初设窗口 · 固定初设不可误动")
	expect.call(bool(SetupUI.abandon_gate({"abandonable": true}, false).needConfirm), "初设窗口 · 放弃项二次确认")
	expect.call(bool(SetupUI.abandon_gate({"abandonable": true}, true).ok), "初设窗口 · 二次确认后放弃")


static func _combat_flow(expect: Callable, compare: Callable) -> void:
	expect.call(bool(CombatUI.after_terrain_confirmed().roll) and
		CombatUI.after_terrain_confirmed().skipConfirmationSteps == ["surprise", "battle-dice"],
		"战斗交互 · 确认地形后直接滚骰不再多步确认")
	var pending := {"hex": "05.27", "code": "DL", "surpriseDice": [3, 4], "shift": -1,
		"initialColumn": 4, "column": 3, "row": 5, "combatDice": [2, 5],
		"attack": 16, "defense": 8, "attacker": {"loss": 0, "option": 1},
		"defender": {"loss": 1, "option": 0}}
	var lines: Array = CombatUI.report_lines(pending)
	var text := "\n".join(lines.map(func(row: Dictionary) -> String: return str(row.text)))
	expect.call(text.contains("奇袭骰 3 + 4 = 7") and text.contains("列移位 -1")
		and text.contains("4 → 3") and text.contains("战斗骰 2+5（7）") and text.contains("战果 DL"),
		"战斗交互 · 结果展示奇袭/列移位/骰面/战果")
	compare.call(CombatUI.dice_total([4, 6]), 10, "战斗交互 · 骰面汇总")
	var forced: Dictionary = CombatUI.classify_scenario("forced", {"attacker": 3, "defender": 2})
	expect.call(not forced.stop and forced.autoSettle and int(forced.attackingLosses) == 0,
		"战斗交互 · 仅强制损失无需额外确认")
	var optional: Dictionary = CombatUI.classify_scenario("optional", {"attacker": 3, "defender": 2})
	expect.call(optional.stop and not optional.autoSettle and int(optional.optionalAttacker) == 1,
		"战斗交互 · 存在可选损失时停下等决定")
	var no_loss: Dictionary = CombatUI.classify_scenario("no-loss", {"attacker": 3, "defender": 2})
	expect.call(not no_loss.stop and no_loss.autoSettle, "战斗交互 · 无损自动结算")
	var loss_first: Dictionary = CombatUI.first_decision(pending)
	expect.call(loss_first.stop and loss_first.kind == "losses" and loss_first.ownStep == 6,
		"战斗交互 · 停在首个未完成选择（损失）")
	compare.call(CombatUI.settle_command(1, 0), {"type": "combat-settle", "attackingLosses": 1,
		"defendingLosses": 0}, "战斗交互 · 结算命令形状")
	compare.call(CombatUI.next_window({"kind": "retreat", "routes": []}), "retreat", "战斗交互 · 提交后进撤退窗")
	compare.call(CombatUI.next_window({"advance": ["u1"]}), "advance", "战斗交互 · 提交后进推进窗")
	compare.call(CombatUI.next_window({}), "closed", "战斗交互 · 无后续则收窗")
	var sig: String = CombatUI.report_signature(pending)
	expect.call(sig.contains("05.27") and sig.contains("DL"), "战斗交互 · 报告签名含身份与骰面")
	expect.call(not CombatUI.action_guard(sig, sig, "auto-settle").allow, "战斗交互 · 重复点击不重复结算")
	expect.call(not CombatUI.action_guard(sig, sig, "roll").allow, "战斗交互 · 重复点击不重复掷骰")
	expect.call(CombatUI.action_guard(sig, "", "roll").allow, "战斗交互 · 首次掷骰放行")
	expect.call(CombatUI.action_guard("other", sig, "auto-settle").allow, "战斗交互 · 新战果可结算")
	var steps: Dictionary = CombatUI.steps_view(6, pending, true)
	expect.call(steps.labels[4] == "奇袭✓" and steps.labels[5] == "掷骰✓" and steps.index == 6,
		"战斗交互 · 奇袭和掷骰标为已自动处理")
	# 突袭入口沿用同一结果分类，不含作品专属选项也应能判定。
	var overrun := {"hex": "05.27", "code": "DD", "overrun": true,
		"attacker": {"loss": 0, "option": 0}, "defender": {"loss": 0, "option": 0}}
	expect.call(bool(CombatUI.first_decision(overrun, {"attacker": 2, "defender": 2}).autoSettle),
		"战斗交互 · 突袭无决策项同样自动结算")



static func _advance_flow(expect: Callable, compare: Callable) -> void:
	var pending := {"advance": ["A", "B", "C"], "hex": "05.27"}
	var state: Dictionary = AdvanceUI.create(pending)
	compare.call(AdvanceUI.eligible_ids(state), ["A", "B", "C"], "推进选择 · 可推进名单")
	compare.call(AdvanceUI.selected_ids(state), [], "推进选择 · 初始不预选")
	var initial: Dictionary = AdvanceUI.summary(state)
	expect.call(not bool(initial.canConfirm) and bool(initial.canDecline), "推进选择 · 空选择不可确认可放弃")
	var all: Dictionary = AdvanceUI.click_hex(state, "05.27", [], false)
	expect.call(all.action == "select-all" and AdvanceUI.selected_ids(state) == ["A", "B", "C"]
		and bool(all.highlight), "推进选择 · 点防御格全选可推进者")
	var off: Dictionary = AdvanceUI.toggle_unit(state, "B")
	expect.call(off.action == "deselect" and AdvanceUI.selected_ids(state) == ["A", "C"],
		"推进选择 · 取消其中一枚")
	AdvanceUI.click_hex(state, "05.27", [], false)
	compare.call(AdvanceUI.selected_ids(state), ["A", "B", "C"], "推进选择 · 再点防御格恢复全选")
	var bad_unit: Dictionary = AdvanceUI.toggle_unit(state, "X")
	expect.call(not bool(bad_unit.handled) and bad_unit.reason == "not-eligible"
		and AdvanceUI.selected_ids(state) == ["A", "B", "C"], "推进选择 · 不可推进单位不入预选")
	var blocked: Dictionary = AdvanceUI.click_hex(state, "05.27", [], true)
	expect.call(blocked.action == "blocked" and not bool(blocked.highlight)
		and AdvanceUI.selected_ids(state) == ["A", "B", "C"], "推进选择 · 守方尚在时不高亮不改选择")
	var hex_toggle: Dictionary = AdvanceUI.click_hex(state, "05.28",
		[{"id": "A"}, {"id": "B"}, {"id": "X"}], false)
	expect.call(hex_toggle.action == "toggle-hex" and hex_toggle.unitIds == ["A", "B"]
		and AdvanceUI.selected_ids(state) == ["C"], "推进选择 · 点图逐枚增减并忽略不可推进者")
	AdvanceUI.click_hex(state, "05.28", [{"id": "A"}, {"id": "B"}], false)
	compare.call(AdvanceUI.selected_ids(state), ["C", "A", "B"], "推进选择 · 再点攻击格恢复")
	var empty_click: Dictionary = AdvanceUI.click_hex(state, "09.09", [], false)
	expect.call(not bool(empty_click.handled) and AdvanceUI.selected_ids(state) == ["C", "A", "B"],
		"推进选择 · 空点不抢普通选格")
	AdvanceUI.toggle_unit(state, "B")
	AdvanceUI.toggle_unit(state, "C")
	compare.call(AdvanceUI.selected_ids(state), ["A"], "推进选择 · 逐枚切换至单枚")
	var rings: Array = AdvanceUI.ring_ids(state)
	compare.call(rings, ["A"], "推进选择 · 选中环与选择一致")
	compare.call(AdvanceUI.ring_ids(state, true), [], "推进选择 · 守方尚在时无选中环")
	var confirm: Dictionary = AdvanceUI.confirm_command(state)
	expect.call(bool(confirm.ok) and confirm.command == {"type": "combat-advance", "units": ["A"]},
		"推进选择 · 确认只提交选中者")
	AdvanceUI.toggle_unit(state, "A")
	var refused: Dictionary = AdvanceUI.confirm_command(state)
	expect.call(not bool(refused.ok) and refused.errorCode == "advance-empty",
		"推进选择 · 空选择确认被拒")
	var decline: Dictionary = AdvanceUI.decline_command(state)
	expect.call(bool(decline.ok) and decline.command == {"type": "combat-advance", "units": []},
		"推进选择 · 允许放弃时可不推进结束")
	var forced: Dictionary = AdvanceUI.create(pending, true)
	AdvanceUI.select_all(forced)
	var forced_decline: Dictionary = AdvanceUI.decline_command(forced)
	expect.call(not bool(forced_decline.ok) and forced_decline.errorCode == "advance-required"
		and not bool(AdvanceUI.summary(forced).canDecline), "推进选择 · 强制时不可放弃")
	var rows: Array = AdvanceUI.panel_rows(state, {"A": {"name": "甲"}, "B": {"name": "乙"},
		"C": {"name": "丙"}})
	expect.call(rows.size() == 3 and rows[0].label == "甲" and rows[0].selected == false,
		"推进选择 · 面板逐枚行与勾选态一致")
	AdvanceUI.close(state)
	expect.call(AdvanceUI.is_closed(state) and AdvanceUI.ring_ids(state).is_empty()
		and AdvanceUI.click_hex(state, "05.27", [], false).action == "closed"
		and not bool(AdvanceUI.confirm_command(state).ok
		or AdvanceUI.decline_command(state).ok), "推进选择 · 结束后点图不重开旧战斗")
	compare.call(AdvanceUI.pending_key({"advance": ["B", "A"], "hex": "05.27"}),
		AdvanceUI.pending_key({"advance": ["A", "B"], "hex": "05.27"}), "推进选择 · 同一局面键稳定")
	expect.call(AdvanceUI.pending_key({"advance": ["A"], "hex": "05.27"}, true)
		!= AdvanceUI.pending_key({"advance": ["A"], "hex": "05.27"}, false), "推进选择 · 强制标志进入局面键")

static func _retreat_plan(unit_a_dests: Array = []) -> Dictionary:
	var safe := {"hex": "05.29", "path": ["05.27", "05.28", "05.29"],
		"outcome": {"destroyed": false, "dg": false, "dgGained": false, "stepsLost": 0, "zocEntries": 0}}
	var zoc := {"hex": "06.28", "path": ["05.27", "06.27", "06.28"],
		"outcome": {"destroyed": false, "dg": true, "dgGained": true, "stepsLost": 1, "zocEntries": 1}}
	var doomed := {"hex": "07.27", "path": ["05.27", "06.27", "07.27"],
		"outcome": {"destroyed": true, "dg": false, "dgGained": false, "stepsLost": 0, "zocEntries": 0}}
	var a_dests: Array = unit_a_dests if not unit_a_dests.is_empty() else [safe, zoc, doomed]
	return {"key": "plan-1", "side": "defender", "distance": 2, "hex": "05.27", "units": [
		{"id": "A", "from": "05.27", "destinations": a_dests},
		{"id": "B", "from": "05.29", "destinations": [
			{"hex": "05.31", "path": ["05.29", "05.30", "05.31"],
				"outcome": {"destroyed": false, "dg": false, "dgGained": false, "stepsLost": 0, "zocEntries": 0}}]},
	]}


static func _retreat_flow(expect: Callable, compare: Callable) -> void:
	var plan := _retreat_plan()
	var state: Dictionary = RetreatUI.create(plan)
	compare.call(RetreatUI.current_id(state), "A", "撤退落点 · 初始当前单位为第一枚")
	compare.call(RetreatUI.missing_ids(state), ["A", "B"], "撤退落点 · 未选名单")
	compare.call(RetreatUI.focus_ids(state), ["A"], "撤退落点 · 选中环只给当前单位")
	var marks: Dictionary = RetreatUI.marks(state)
	compare.call(marks.keys(), ["05.29", "06.28", "07.27"], "撤退落点 · 只高亮当前单位候选")
	compare.call(marks["05.29"], "safe", "撤退落点 · 绕开 ZOC 分类")
	compare.call(marks["06.28"], "zoc", "撤退落点 · 进 ZOC/再损分类")
	compare.call(marks["07.27"], "doomed", "撤退落点 · 被消灭分类")
	expect.call(not marks.has("05.31"), "撤退落点 · 不泄漏下一枚单位的候选")
	compare.call(RetreatUI.outcome_text(plan.units[0].destinations[0].outcome), "结果：绕开 ZOC",
		"撤退落点 · 安全后果文字")
	compare.call(RetreatUI.outcome_text(plan.units[0].destinations[1].outcome),
		"结果：进 ZOC·DG · 堆叠再损 1 点", "撤退落点 · DG 与额外损失后果文字")
	compare.call(RetreatUI.outcome_text(plan.units[0].destinations[2].outcome), "结果：被消灭",
		"撤退落点 · 消灭后果文字")
	var initial: Dictionary = RetreatUI.summary(state)
	expect.call(not bool(initial.canConfirm) and initial.missingCount == 2 and initial.totalCount == 2,
		"撤退落点 · 未选齐不可确认")
	expect.call(not bool(RetreatUI.confirm_command(state).ok)
		and RetreatUI.confirm_command(state).errorCode == "retreat-incomplete",
		"撤退落点 · 未选齐确认返回拒绝码")
	# 点当前单位候选：暂选并自动转下一枚。
	var clicked: Dictionary = RetreatUI.click_hex(state, "05.29")
	expect.call(bool(clicked.handled) and clicked.action == "select" and clicked.unitId == "A"
		and clicked.next == "B", "撤退落点 · 点落点记暂选并转下一枚")
	compare.call(RetreatUI.staged_hex(state, "A"), "05.29", "撤退落点 · 暂选落点")
	compare.call(RetreatUI.preview_path(state), ["05.27", "05.28", "05.29"], "撤退落点 · 点后更新预览路径")
	compare.call(RetreatUI.preview_text(state), "结果：绕开 ZOC", "撤退落点 · 预览显示引擎后果")
	compare.call(RetreatUI.current_id(state), "B", "撤退落点 · 自动转下一枚未选")
	compare.call(RetreatUI.marks(state).keys(), ["05.31"], "撤退落点 · 高亮切到新当前单位候选")
	compare.call(RetreatUI.focus_ids(state), ["B"], "撤退落点 · 选中环跟随当前单位")
	# 点别枚的候选：拒绝并给反馈，不改选择与高亮。
	var wrong: Dictionary = RetreatUI.click_hex(state, "05.29")
	expect.call(bool(wrong.handled) and wrong.action == "rejected"
		and wrong.reason == "not-current-candidate" and str(wrong.message).contains("B"),
		"撤退落点 · 点别枚候选给对应反馈")
	compare.call(RetreatUI.staged_hex(state, "A"), "05.29", "撤退落点 · 拒绝不改已选")
	compare.call(RetreatUI.current_id(state), "B", "撤退落点 · 拒绝不切换当前")
	var empty_click: Dictionary = RetreatUI.click_hex(state, "09.99")
	expect.call(not bool(empty_click.handled) and empty_click.reason == "empty",
		"撤退落点 · 空点不抢普通地图点击")
	# 选齐并确认：只产出命令，不改权威状态。
	var last: Dictionary = RetreatUI.click_hex(state, "05.31")
	expect.call(last.action == "select" and last.next == "" and bool(last.complete),
		"撤退落点 · 选齐最后一枚")
	compare.call(RetreatUI.focus_ids(state), [], "撤退落点 · 选齐后当前单位清空")
	var summary: Dictionary = RetreatUI.summary(state)
	expect.call(bool(summary.complete) and bool(summary.canConfirm), "撤退落点 · 选齐可确认")
	var confirmed: Dictionary = RetreatUI.confirm_command(state)
	expect.call(bool(confirmed.ok) and confirmed.command.type == "combat-retreat-paths"
		and confirmed.command.paths == {"A": ["05.27", "05.28", "05.29"],
			"B": ["05.29", "05.30", "05.31"]}, "撤退落点 · 确认命令带整方暂选路径")
	compare.call(RetreatUI.confirm_command(state), confirmed, "撤退落点 · 重复确认结果一致")
	# 回选改点：点面板行切回 A，改选有 DG/再损的落点。
	var reselect: Dictionary = RetreatUI.create(plan)
	RetreatUI.click_hex(reselect, "05.29")
	var picked: Dictionary = RetreatUI.set_current(reselect, "A")
	expect.call(bool(picked.ok) and RetreatUI.current_id(reselect) == "A", "撤退落点 · 可回选已选单位")
	var changed: Dictionary = RetreatUI.click_hex(reselect, "06.28")
	expect.call(changed.action == "reselect" and changed.hex == "06.28"
		and str(changed.label).contains("再损"), "撤退落点 · 回选改点更新暂选与后果")
	compare.call(RetreatUI.preview_path(reselect), ["05.27", "06.27", "06.28"],
		"撤退落点 · 改点后预览同步")
	compare.call(RetreatUI.current_id(reselect), "B", "撤退落点 · 改点后再转下一枚")
	var wrong_unit: Dictionary = RetreatUI.set_current(reselect, "ZZ")
	expect.call(not bool(wrong_unit.ok) and wrong_unit.errorCode == "retreat-unit",
		"撤退落点 · 未知单位回选被拒")
	# 只有必死落点的提示与无落点单位。
	var doomed_plan := _retreat_plan([_retreat_plan().units[0].destinations[2]])
	doomed_plan.units.append({"id": "C", "from": "05.27", "destinations": []})
	var doomed_state: Dictionary = RetreatUI.create(doomed_plan)
	var rows: Array = RetreatUI.rows_view(doomed_state, {"A": {"name": "甲"}, "B": {"name": "乙"},
		"C": {"name": "丙"}})
	compare.call(rows.size(), 3, "撤退落点 · 面板逐枚成行")
	expect.call(rows[0].label == "甲" and rows[0].current and str(rows[0].warning).contains("只有必被消灭"),
		"撤退落点 · 必死落点明示后果")
	expect.call(str(rows[2].warning).contains("无合法落点") and not bool(rows[2].canPick),
		"撤退落点 · 无落点单位明示消灭且不可点选")
	expect.call(not RetreatUI.missing_ids(doomed_state).has("C"), "撤退落点 · 无落点单位不计入未选")
	var doomed_confirm: Dictionary = RetreatUI.summary(doomed_state)
	expect.call(int(doomed_confirm.noLandingCount) == 1, "撤退落点 · 摘要统计无落点单位")
	RetreatUI.click_hex(doomed_state, "07.27")
	var doomed_rows_after: Array = RetreatUI.rows_view(doomed_state, {"A": {"name": "甲"}, "C": {"name": "丙"}})
	expect.call(str(doomed_rows_after[0].outcomeText) == "结果：被消灭", "撤退落点 · 行显示被消灭后果")
	expect.call(str(doomed_rows_after[0].warning).contains("只有必被消灭"),
		"撤退落点 · 选中必死落点仍保留提示")
	# B 的候选尚未选，确认应提示缺 B（C 无需选择；B 仍待选）。
	var doomed_cmd: Dictionary = RetreatUI.confirm_command(doomed_state)
	expect.call(not bool(doomed_cmd.ok) and doomed_cmd.errorCode == "retreat-incomplete"
		and doomed_cmd.missing == ["B"], "撤退落点 · 仅无落点单位免选")
	RetreatUI.click_hex(doomed_state, "05.31")
	var doomed_ok: Dictionary = RetreatUI.confirm_command(doomed_state)
	expect.call(bool(doomed_ok.ok) and not doomed_ok.command.paths.has("C")
		and doomed_ok.command.paths.has("A") and doomed_ok.command.paths.has("B"),
		"撤退落点 · 确认只提交已选单位（无落点由规则层消灭）")
	# 候选失效：新预演删掉原暂选落点（或改路径）后失效。
	var stale_state: Dictionary = RetreatUI.create(plan)
	RetreatUI.click_hex(stale_state, "05.29")
	var refreshed: Dictionary = RetreatUI.refresh(stale_state, _retreat_plan([_retreat_plan().units[0].destinations[1]]))
	expect.call(bool(refreshed.ok) and (refreshed.stale as Array).has("A")
		and (refreshed.staleIds as Array).has("A"), "撤退落点 · 刷新预演标记候选失效")
	compare.call(RetreatUI.staged_hex(stale_state, "A"), "", "撤退落点 · 失效暂选被移出")
	compare.call(RetreatUI.current_id(stale_state), "A", "撤退落点 · 自动聚焦失效单位重选")
	expect.call(bool(RetreatUI.summary(stale_state).stale.has("A")), "撤退落点 · 摘要暴露失效状态")
	var stale_confirm: Dictionary = RetreatUI.confirm_command(stale_state)
	expect.call(not bool(stale_confirm.ok) and stale_confirm.errorCode == "retreat-stale"
		and (stale_confirm.staleIds as Array).has("A"), "撤退落点 · 候选失效确认被拒且不落部分状态")
	var reclicked: Dictionary = RetreatUI.click_hex(stale_state, "06.28")
	expect.call(bool(reclicked.handled) and reclicked.action == "select"
		and not RetreatUI.summary(stale_state).stale.has("A"), "撤退落点 · 重选有效落点清除失效标记")
	RetreatUI.click_hex(stale_state, "05.31")
	var ok_after: Dictionary = RetreatUI.confirm_command(stale_state)
	expect.call(bool(ok_after.ok) and ok_after.command.paths.A == ["05.27", "06.27", "06.28"],
		"撤退落点 · 重选后可按新预演确认")
	# 同预演刷新保留有效暂选。
	var keep_state: Dictionary = RetreatUI.create(plan)
	RetreatUI.click_hex(keep_state, "05.29")
	var kept: Dictionary = RetreatUI.refresh(keep_state, _retreat_plan())
	expect.call(bool(kept.ok) and (kept.stale as Array).is_empty()
		and RetreatUI.staged_hex(keep_state, "A") == "05.29", "撤退落点 · 刷新保留仍有效的暂选")
	# 关闭后不再高亮、不再收点击或确认。
	RetreatUI.close(keep_state)
	compare.call(RetreatUI.focus_ids(keep_state), [], "撤退落点 · 关闭后无选中环")
	compare.call(RetreatUI.marks(keep_state), {}, "撤退落点 · 关闭后无候选高亮")
	expect.call(not bool(RetreatUI.confirm_command(keep_state).ok)
		and RetreatUI.confirm_command(keep_state).errorCode == "retreat-closed",
		"撤退落点 · 关闭后确认被拒")
	expect.call(RetreatUI.click_hex(keep_state, "05.30").action == "closed",
		"撤退落点 · 关闭后点图不再重开旧战斗")
	# 空预演不给确认。
	var empty_state: Dictionary = RetreatUI.create({"side": "attacker", "distance": 0, "units": []})
	expect.call(not bool(RetreatUI.confirm_command(empty_state).ok)
		and RetreatUI.confirm_command(empty_state).errorCode == "retreat-empty",
		"撤退落点 · 无待撤单位时拒绝确认")
	compare.call(RetreatUI.plan_key(plan), RetreatUI.plan_key(_retreat_plan()), "撤退落点 · 同预演键稳定")


static func _retreat_plan_10(follower_two_joinable := true, follower_one_path := ["05.27", "05.28", "05.29"]) -> Dictionary:
	var safe_a := {"hex": "05.29", "path": follower_one_path,
		"outcome": {"destroyed": false, "dg": false, "dgGained": false, "extraLoss": false,
			"stepsLost": 0, "zocEntries": 0}}
	var risk_a := {"hex": "06.28", "path": ["05.27", "06.27", "06.28"],
		"outcome": {"destroyed": false, "dg": true, "dgGained": true, "extraLoss": true,
			"stepsLost": 0, "zocEntries": 2}}
	var dest_b := {"hex": "05.31", "path": ["05.29", "05.30", "05.31"],
		"outcome": {"destroyed": false, "dg": false, "dgGained": false, "extraLoss": false,
			"stepsLost": 0, "zocEntries": 0}}
	var f1_dests := [{"hex": "05.29", "path": follower_one_path,
		"outcome": {"destroyed": false, "dg": false, "dgGained": false, "extraLoss": false,
			"stepsLost": 0, "zocEntries": 0}},
		{"hex": "06.28", "path": ["05.27", "06.27", "06.28"],
			"outcome": {"destroyed": false, "dg": true, "dgGained": true, "extraLoss": true,
				"stepsLost": 0, "zocEntries": 2}}]
	var f2_dests := [{"hex": "05.30", "path": ["05.27", "05.28", "05.30"],
		"outcome": {"destroyed": false, "dg": false, "dgGained": false, "extraLoss": false,
			"stepsLost": 0, "zocEntries": 0}},
		{"hex": "06.27", "path": ["05.27", "06.26", "06.27"],
			"outcome": {"destroyed": false, "dg": true, "dgGained": true, "extraLoss": true,
				"stepsLost": 0, "zocEntries": 1}}]
	var followers: Array = [
		{"id": "F1", "from": "05.27", "joinable": true, "destinations": f1_dests},
		{"id": "F2", "from": "05.27", "joinable": follower_two_joinable,
			"destinations": f2_dests if follower_two_joinable else []},
		{"id": "F3", "from": "05.27", "joinable": false, "destinations": []},
	]
	return {"key": "plan-10-" + ("1" if follower_two_joinable else "0"), "side": "defender",
		"distance": 2, "hex": "05.27", "units": [
			{"id": "A", "from": "05.27", "destinations": [safe_a, risk_a]},
			{"id": "B", "from": "05.29", "destinations": [dest_b]},
		], "followers": followers}


static func _retreat_followers_extra(expect: Callable, compare: Callable) -> void:
	var units := {"A": {"name": "甲"}, "B": {"name": "乙"}, "F1": {"name": "跟随一"},
		"F2": {"name": "跟随二"}, "F3": {"name": "跟随三"}}
	var plan := _retreat_plan_10()
	var state: Dictionary = RetreatUI.create(plan)
	var cands: Array = RetreatUI.follower_candidates(state, units)
	compare.call(cands.size(), 3, "撤退跟随 · 候选按规则层给出")
	compare.call(cands[0].label, "跟随一", "撤退跟随 · 候选带名称")
	compare.call(cands[2].joinable, false, "撤退跟随 · 无合法落点不可加入")
	expect.call(not bool(RetreatUI.toggle_follower(state, "ZZ").ok), "撤退跟随 · 名单外单位不能跟随")
	var bad_join: Dictionary = RetreatUI.toggle_follower(state, "F3")
	expect.call(not bool(bad_join.ok) and bad_join.errorCode == "retreat-follower"
		and str(bad_join.message).contains("无合法撤退落点"), "撤退跟随 · 无落点加入被拒并给反馈")
	compare.call(RetreatUI.joined_ids(state), [], "撤退跟随 · 拒绝后不进入跟随名单")
	# 加入 F1：立即成为当前单位，只高亮它的候选。
	var join1: Dictionary = RetreatUI.toggle_follower(state, "F1")
	expect.call(bool(join1.ok) and bool(join1.joined) and join1.current == "F1",
		"撤退跟随 · 加入跟随者并切为当前选点对象")
	compare.call(RetreatUI.joined_ids(state), ["F1"], "撤退跟随 · 跟随名单记录")
	compare.call(RetreatUI.current_id(state), "F1", "撤退跟随 · 当前单位为跟随者")
	compare.call(RetreatUI.marks(state).keys(), ["05.29", "06.28"], "撤退跟随 · 只高亮当前跟随者候选")
	var after_a: Dictionary = RetreatUI.click_hex(state, "06.28")
	expect.call(after_a.action == "select" and after_a.unitId == "F1", "撤退跟随 · 给跟随者选带额外损失落点")
	compare.call(RetreatUI.staged_hex(state, "F1"), "06.28", "撤退跟随 · 跟随者落点独立记录")
	compare.call(RetreatUI.current_id(state), "A", "撤退跟随 · 选完跟随者转下一枚未选")
	# 加入 F2 并选与 F1 不同的落点。
	var join2: Dictionary = RetreatUI.toggle_follower(state, "F2")
	expect.call(bool(join2.ok) and bool(join2.joined), "撤退跟随 · 第二名跟随者可加入")
	var after_f2: Dictionary = RetreatUI.click_hex(state, "05.30")
	expect.call(after_f2.unitId == "F2" and RetreatUI.staged_hex(state, "F2") == "05.30",
		"撤退跟随 · 两名跟随者走不同落点")
	compare.call(RetreatUI.current_id(state), "A", "撤退跟随 · 两跟随者选完回参战单位")
	# 完成参战单位选择，确认命令带跟随名单与各自不同路径。
	RetreatUI.click_hex(state, "05.29")
	RetreatUI.set_current(state, "B")
	RetreatUI.click_hex(state, "05.31")
	expect.call(RetreatUI.all_selected(state), "撤退跟随 · 参战与跟随者全部选齐")
	var rows: Array = RetreatUI.rows_view(state, units)
	expect.call(rows.size() == 4 and rows[2].tagalong and rows[2].label == "跟随一",
		"撤退跟随 · 面板逐枚含跟随者标记")
	var confirm: Dictionary = RetreatUI.confirm_command(state, units)
	expect.call(bool(confirm.ok) and confirm.command.tagalongs == ["F1", "F2"]
		and confirm.command.paths.F1 == ["05.27", "06.27", "06.28"]
		and confirm.command.paths.F2 == ["05.27", "05.28", "05.30"],
		"撤退跟随 · 确认命令带跟随名单与各自路径")
	# 退出跟随：移出名单与暂选，不再要求它选落点。
	var leave: Dictionary = RetreatUI.toggle_follower(state, "F1")
	expect.call(bool(leave.ok) and not bool(leave.joined), "撤退跟随 · 可退出跟随")
	compare.call(RetreatUI.joined_ids(state), ["F2"], "撤退跟随 · 退出后名单更新")
	compare.call(RetreatUI.staged_hex(state, "F1"), "", "撤退跟随 · 退出后清暂选")
	var rows_after: Array = RetreatUI.rows_view(state, units)
	expect.call(rows_after.size() == 3, "撤退跟随 · 退出后面板行移除")
	var confirm_after: Dictionary = RetreatUI.confirm_command(state, units)
	expect.call(bool(confirm_after.ok) and confirm_after.command.tagalongs == ["F2"]
		and not confirm_after.command.paths.has("F1"), "撤退跟随 · 退出后确认不再带该跟随者")
	# 刷新预演：跟随者不再可加入→移出并回报；路径变化→暂选失效重选。
	var join_state: Dictionary = RetreatUI.create(plan)
	RetreatUI.toggle_follower(join_state, "F1")
	RetreatUI.click_hex(join_state, "05.29")
	RetreatUI.toggle_follower(join_state, "F2")
	RetreatUI.click_hex(join_state, "05.30")
	var refreshed: Dictionary = RetreatUI.refresh(join_state, _retreat_plan_10(false))
	expect.call((refreshed.droppedFollowers as Array).has("F2"), "撤退跟随 · 刷新移除失效跟随者并回报")
	compare.call(RetreatUI.joined_ids(join_state), ["F1"], "撤退跟随 · 有效跟随者保留")
	compare.call(RetreatUI.staged_hex(join_state, "F2"), "", "撤退跟随 · 移除跟随者暂选清除")
	compare.call(RetreatUI.staged_hex(join_state, "F1"), "05.29", "撤退跟随 · 有效暂选保留")
	var changed_plan := _retreat_plan_10(true, ["05.27", "06.27", "05.29"])
	var refreshed2: Dictionary = RetreatUI.refresh(join_state, changed_plan)
	expect.call((refreshed2.stale as Array).has("F1"), "撤退跟随 · 跟随者路径变化触发候选失效")
	expect.call(not bool(RetreatUI.confirm_command(join_state).ok)
		and RetreatUI.confirm_command(join_state).errorCode == "retreat-stale",
		"撤退跟随 · 失效候选不得提交")
	compare.call(RetreatUI.current_id(join_state), "F1", "撤退跟随 · 失效自动聚焦跟随者重选")
	RetreatUI.click_hex(join_state, "06.28")
	RetreatUI.toggle_follower(join_state, "F2")
	RetreatUI.click_hex(join_state, "05.30")
	RetreatUI.set_current(join_state, "A")
	RetreatUI.click_hex(join_state, "05.29")
	RetreatUI.set_current(join_state, "B")
	RetreatUI.click_hex(join_state, "05.31")
	expect.call(RetreatUI.all_selected(join_state), "撤退跟随 · 刷新后重新选齐")
	# 9.12e 两堆触发：各自列承受者，未选齐不得提交，禁用首枚隐式选择。
	var extra_state: Dictionary = RetreatUI.create(plan)
	RetreatUI.toggle_follower(extra_state, "F1")
	RetreatUI.click_hex(extra_state, "06.28")
	RetreatUI.toggle_follower(extra_state, "F2")
	RetreatUI.click_hex(extra_state, "06.27")
	RetreatUI.set_current(extra_state, "A")
	RetreatUI.click_hex(extra_state, "06.28")
	RetreatUI.set_current(extra_state, "B")
	RetreatUI.click_hex(extra_state, "05.31")
	expect.call(RetreatUI.all_selected(extra_state), "撤退额外 · 两堆触发前选齐")
	var set: Dictionary = RetreatUI.set_extra_loss(extra_state, [
		{"hex": "05.27", "unitIds": ["A", "F1"]},
		{"hex": "05.29", "unitIds": ["B"]},
	])
	expect.call(bool(set.ok) and int(set.points) == 2, "撤退额外 · 两堆各自成组")
	var extra_summary: Dictionary = RetreatUI.summary(extra_state)
	expect.call(int(extra_summary.extraPoints) == 2 and int(extra_summary.extraWaiting) == 2
		and not bool(extra_summary.canConfirm), "撤退额外 · 未选承受者不可确认")
	var blocked: Dictionary = RetreatUI.confirm_command(extra_state, units)
	expect.call(not bool(blocked.ok) and blocked.errorCode == "retreat-extra-loss"
		and blocked.unpicked.size() == 2 and str(blocked.message).contains("2"),
		"撤退额外 · 未选齐返回拒绝码且不隐式取首枚")
	var wrong: Dictionary = RetreatUI.choose_extra_taker(extra_state, "ZZ")
	expect.call(not bool(wrong.ok) and wrong.errorCode == "retreat-extra-loss",
		"撤退额外 · 错误方/非候选承受者被拒")
	expect.call(RetreatUI.choose_extra_taker(extra_state, "A").ok, "撤退额外 · 第一堆选择承受者")
	var rows_extra: Array = RetreatUI.extra_rows(extra_state, units)
	expect.call(rows_extra.size() == 2 and bool(rows_extra[0].picked) and not bool(rows_extra[1].picked),
		"撤退额外 · 逐堆显示已选/待选")
	compare.call(rows_extra[0].choices[0].selected, true, "撤退额外 · 已选承受者高亮")
	var one_waiting: Dictionary = RetreatUI.summary(extra_state)
	expect.call(int(one_waiting.extraWaiting) == 1 and not bool(one_waiting.canConfirm),
		"撤退额外 · 剩一堆未选仍不可确认")
	var blocked_one: Dictionary = RetreatUI.confirm_command(extra_state, units)
	expect.call(not bool(blocked_one.ok) and blocked_one.unpicked == ["05.29"],
		"撤退额外 · 只报未选的那一堆")
	expect.call(RetreatUI.choose_extra_taker(extra_state, "B").ok, "撤退额外 · 第二堆选择承受者")
	var extra_ok: Dictionary = RetreatUI.summary(extra_state)
	expect.call(bool(extra_ok.canConfirm) and int(extra_ok.extraPicked) == 2,
		"撤退额外 · 两堆均选后可确认")
	var extra_cmd: Dictionary = RetreatUI.confirm_command(extra_state, units)
	expect.call(bool(extra_cmd.ok)
		and extra_cmd.command.extraLossTakers == {"05.27": "A", "05.29": "B"},
		"撤退额外 · 确认命令带逐堆承受者")
	compare.call(RetreatUI.confirm_command(extra_state, units), extra_cmd,
		"撤退额外 · 重复确认不改变选择")
	# 改选后重新校验：新预演里原承受者不再合格→清除并回到待选，不得多扣。
	var revalidate: Dictionary = RetreatUI.set_extra_loss(extra_state, [
		{"hex": "05.27", "unitIds": ["F1"]},
		{"hex": "05.29", "unitIds": ["B"]},
	])
	expect.call((revalidate.cleared as Array).has("05.27"), "撤退额外 · 改选后失效承受者被清除")
	compare.call(RetreatUI.summary(extra_state).extraWaiting, 1, "撤退额外 · 清除后回到待选")
	expect.call(not bool(RetreatUI.confirm_command(extra_state, units).ok),
		"撤退额外 · 失效承受者存在时不得提交")
	expect.call(RetreatUI.choose_extra_taker(extra_state, "F1").ok, "撤退额外 · 重选合格承受者")
	compare.call(RetreatUI.confirm_command(extra_state, units).command.extraLossTakers,
		{"05.27": "F1", "05.29": "B"}, "撤退额外 · 重选后更新承受者")
	# 无触发时整段跳过且不要求选择。
	var cleared_all: Dictionary = RetreatUI.set_extra_loss(extra_state, [])
	expect.call(bool(cleared_all.ok) and int(cleared_all.points) == 0
		and RetreatUI.extra_rows(extra_state, units).is_empty(), "撤退额外 · 无触发时跳过整段")
	var no_extra_cmd: Dictionary = RetreatUI.confirm_command(extra_state, units)
	expect.call(bool(no_extra_cmd.ok) and not no_extra_cmd.command.has("extraLossTakers"),
		"撤退额外 · 无触发时确认不带承受者")
	compare.call(RetreatUI.outcome_text({"dgGained": true, "extraLoss": true, "zocEntries": 0}),
		"结果：触发 DG · 堆叠再损 1 点", "撤退额外 · 后果文字含额外损失")
	compare.call(RetreatUI.category({"extraLoss": true}), "zoc", "撤退额外 · 触发额外损失归入风险格")


static func _shell_window(expect: Callable, compare: Callable) -> void:
	var shell := Shell.new()
	shell.build(Control.new())
	shell.workspace.size = Vector2(1200, 700)
	shell.reset_drawer(true, "combat")
	expect.call(shell.drawer.offset_left == 12.0 and shell.drawer.offset_right == 442.0,
		"壳窗口 · 战斗窗靠左浮窗")
	shell.title.text = "战斗"
	shell.content.add_child(Theme32.label("保留的数据"))
	shell.finish_drawer()
	shell.set_drawer_collapsed(true)
	expect.call(shell.drawer_collapsed() and shell.content.get_child_count() == 1
		and not shell._drawer_scroll.visible, "壳窗口 · 折叠保留数据并隐藏正文")
	shell.set_drawer_collapsed(false)
	expect.call(not shell.drawer_collapsed() and shell._drawer_scroll.visible, "壳窗口 · 展开恢复正文")
	shell.title.text = "标题"
	# 窄屏：各任务窗宽限幅在工作区可达范围内，操作条仍存在。
	shell.workspace.size = Vector2(320, 480)
	for mode: String in ["combat", "supply", "sheet", "reinforcement", "dock", "move"]:
		shell.reset_drawer(true, mode)
		var left: float = shell.drawer.offset_left if shell.drawer.anchor_left == 0.0 else 320.0 + shell.drawer.offset_left
		expect.call(left >= -0.01 and left < 320.0, "窄屏浮窗 · %s 左缘可达" % mode)
		expect.call(shell.drawer.visible, "窄屏浮窗 · %s 保持可见" % mode)
	shell.reset_drawer(true, "reinforcement")
	shell.actions.add_child(Theme32.button("确认", Callable()))
	shell.finish_drawer()
	expect.call(shell.actions.get_parent().visible and shell.drawer.offset_left >= -312.0,
		"窄屏浮窗 · 整栏仍露出操作条")
	var many: Array = []
	for index: int in range(15):
		many.append({"id": str(index), "name": "算子%d" % index, "definitionId": "d"})
	shell.workspace.size = Vector2(1200, 700)
	shell.update_tray(many, {"d": {"id": "d"}}, "13", false)
	compare.call(shell._tray_ids.size(), 15, "底栏滚动 · 15 枚全部登记")
	expect.call(shell._tray_scroll != null and shell._tray_row.get_child_count() == 15,
		"底栏滚动 · 第 13 枚以后仍可构建棋子格")
	shell._scroll_tray_to("13")
	expect.call(shell._tray_ids.find("13") == 13, "底栏滚动 · 目标第 13 枚可供跟随")
	shell.free()
	var window := SeriesWindow.new()
	window.size = Vector2(320, 240)
	window.position = Vector2(40, 30)
	window.configure("浮窗", "副标题", "9.2", true)
	window.content.add_child(Theme32.label("内容"))
	window.finish()
	window.set_drag_bounds(Rect2(0, 0, 800, 600))
	window.reset_position()
	window.set_collapsed(true)
	expect.call(window.is_collapsed() and not window._scroll.visible and window.content.get_child_count() == 1,
		"窗口零件 · 折叠保留数据")
	window.set_collapsed(false)
	expect.call(not window.is_collapsed() and window._scroll.visible, "窗口零件 · 展开恢复")
	window.free()


static func _boundary(expect: Callable) -> void:
	for name: String in FLOW_FILES:
		var text := FileAccess.get_file_as_string("res://scripts/view/series_ui/" + name)
		expect.call(text != "", "四题共享 · 文件存在 " + name)
		expect.call(not text.contains("res://works/"), "四题共享 · 不引用作品层 " + name)
		expect.call(not text.contains("scripts/session"), "四题共享 · 不引用会话外壳 " + name)
		expect.call(not text.contains("state.") or not text.contains("state[") or not text.contains("= patch"),
			"四题共享 · 不写权威状态 " + name)
