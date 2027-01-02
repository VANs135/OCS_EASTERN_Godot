extends RefCounted

## 通规集 UI 四题共享层独立用例：宿主契约、行军窗口、初设窗口、战斗交互。
## 不加载任何作品数据、作品运行时或贴图；只验证共享模型与通用夹具可脱离作品复用。

const Host := preload("res://scripts/view/series_ui/series_match_host.gd")
const MoveUI := preload("res://scripts/view/series_ui/series_move_ui.gd")
const SetupUI := preload("res://scripts/view/series_ui/series_setup_ui.gd")
const CombatUI := preload("res://scripts/view/series_ui/series_combat_ui.gd")
const AdvanceUI := preload("res://scripts/view/series_ui/series_advance_ui.gd")
const RetreatUI := preload("res://scripts/view/series_ui/series_retreat_ui.gd")
const ReinfUI := preload("res://scripts/view/series_ui/series_reinforcement_ui.gd")
const PaymentUI := preload("res://scripts/view/series_ui/series_payment_ui.gd")
const SaveUI := preload("res://scripts/view/series_ui/series_save_ui.gd")
const AirUI := preload("res://scripts/view/series_ui/series_air_ui.gd")
const RailUI := preload("res://scripts/view/series_ui/series_rail_ui.gd")
const HelpUI := preload("res://scripts/view/series_ui/series_help_ui.gd")
const Hotkeys := preload("res://scripts/view/series_ui/series_hotkeys.gd")
const SupplyUI := preload("res://scripts/view/series_ui/series_supply_ui.gd")
const FuelUI := preload("res://scripts/view/series_ui/series_fuel_ui.gd")
const BarrageUI := preload("res://scripts/view/series_ui/series_barrage_ui.gd")
const Shell := preload("res://scripts/view/series_ui/series_shell.gd")
const SeriesWindow := preload("res://scripts/view/series_ui/series_window.gd")
const Theme32 := preload("res://scripts/view/series_ui/series_theme.gd")
const Fixtures := preload("res://tests/fixtures/series_ui_fixtures.gd")
const FLOW_FILES := ["series_match_host.gd", "series_move_ui.gd", "series_setup_ui.gd", "series_combat_ui.gd",
	"series_advance_ui.gd", "series_retreat_ui.gd", "series_reinforcement_ui.gd", "series_payment_ui.gd",
	"series_save_ui.gd", "series_air_ui.gd", "series_rail_ui.gd", "series_help_ui.gd",
	"series_hotkeys.gd", "series_supply_ui.gd", "series_fuel_ui.gd", "series_barrage_ui.gd"]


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
	_reinforcement_flow(expect, compare)
	_payment_flow(expect, compare)
	_save_flow(expect, compare)
	_air_flow(expect, compare)
	_rail_hotkey_help_flow(expect, compare)
	_supply_flow(expect, compare)
	_fuel_flow(expect, compare)
	_barrage_flow(expect, compare)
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


static func _reinforcement_flow(expect: Callable, compare: Callable) -> void:
	# 分屏：不可见/空步骤不留；换屏只切屏不结束阶段。
	var projection := [
		{"id": "arrival", "label": "到达投放", "visible": true},
		{"id": "roll", "label": "掷骰与落位", "visible": true},
		{"id": "slow", "label": "慢动员", "visible": false},
		{"id": "rebuild", "label": "重建", "visible": true, "empty": false},
	]
	var flow: Dictionary = ReinfUI.screen_create(projection)
	compare.call(ReinfUI.screen_step_ids(flow), ["arrival", "roll", "rebuild"],
		"增援分屏 · 无慢动员模型不留空步骤")
	compare.call(ReinfUI.screen_current(flow), "arrival", "增援分屏 · 初始第一屏")
	var blocked_step: Dictionary = ReinfUI.screen_next(flow, {"blocked": true,
		"errorCode": "arrival-pending", "message": "还有 1 项到达未投放"})
	expect.call(not bool(blocked_step.ok) and blocked_step.errorCode == "arrival-pending"
		and ReinfUI.screen_current(flow) == "arrival" and not bool(blocked_step.endedPhase),
		"增援分屏 · 未完成第一屏不得换屏")
	var to_roll: Dictionary = ReinfUI.screen_next(flow)
	expect.call(bool(to_roll.ok) and bool(to_roll.changed) and to_roll.to == "roll"
		and not bool(to_roll.endedPhase), "增援分屏 · 第一屏完成只换屏不结束阶段")
	expect.call(not bool(to_roll.endedPhase), "增援分屏 · 换屏回执恒 endedPhase=false")
	compare.call(ReinfUI.screen_next(flow).to, "rebuild", "增援分屏 · 无慢动员直接到重建")
	expect.call(ReinfUI.screen_at_end(flow), "增援分屏 · 末屏标记")
	var at_end: Dictionary = ReinfUI.screen_next(flow)
	expect.call(bool(at_end.ok) and not bool(at_end.changed) and bool(at_end.atEnd)
		and not bool(at_end.endedPhase), "增援分屏 · 末屏不自动结束阶段")
	compare.call(ReinfUI.screen_back(flow).to, "roll", "增援分屏 · 可返回上一屏")
	var with_slow: Dictionary = ReinfUI.screen_refresh(flow, [
		{"id": "arrival", "label": "到达投放", "visible": true},
		{"id": "roll", "label": "掷骰与落位", "visible": true},
		{"id": "slow", "label": "慢动员", "visible": true},
		{"id": "rebuild", "label": "重建", "visible": true},
	])
	expect.call((with_slow.current as String) == "roll"
		and ReinfUI.screen_step_ids(flow) == ["arrival", "roll", "slow", "rebuild"],
		"增援分屏 · 出现慢动员时插在重建前")
	compare.call(ReinfUI.screen_next(flow).to, "slow", "增援分屏 · 掷骰屏后进入慢动员")
	var gone: Dictionary = ReinfUI.screen_refresh(flow, projection)
	expect.call(bool(gone.removed) and gone.current == "rebuild"
		and ReinfUI.screen_step_ids(flow) == ["arrival", "roll", "rebuild"],
		"增援分屏 · 慢动员无待办后自动收到重建、不留空屏")
	expect.call(not bool(ReinfUI.screen_goto(flow, "slow").ok), "增援分屏 · 不可跳到隐藏步骤")
	# 到达清单：移除先行、选库、地图落点、剩余与拒绝同步。
	var plan := {
		"demands": [
			{"index": 0, "label": "2x Div", "kind": "unit", "placed": false,
				"candidates": ["01.01", "01.02"], "needsRecord": true, "recordId": ""},
			{"index": 1, "label": "HQ", "kind": "hq", "placed": false,
				"candidates": ["02.01"], "recordId": "hq1"},
			{"index": 2, "label": "Reserve Marker", "kind": "marker", "placed": false},
			{"index": 3, "label": "Transport", "kind": "transportPoint", "placed": true,
				"candidates": ["03.01"], "recordId": "tr1"},
		],
		"removals": [{"index": 0, "label": "Remove 9th Corps", "done": false}],
		"notes": ["1.6a 先移除"],
	}
	var arrival: Dictionary = ReinfUI.arrival_create(plan)
	var arrival_stats: Dictionary = ReinfUI.arrival_stats(arrival)
	compare.call([arrival_stats.remaining, arrival_stats.placed, arrival_stats.removalsPending,
		arrival_stats.canContinue], [2, 1, 1, false], "增援清单 · 剩余/已放/移除/可继续统计")
	var arrival_view: Dictionary = ReinfUI.arrival_view(arrival)
	expect.call(arrival_view.rows.size() == 4 and bool(arrival_view.rows[2].manual)
		and bool(arrival_view.rows[3].placed) and str(arrival_view.hint).contains("强制移除"),
		"增援清单 · 手动条目与已放条目不误计待办")
	var first_select: Dictionary = ReinfUI.arrival_select(arrival, 0)
	expect.call(not bool(first_select.ok) and first_select.errorCode == "arrival-removals-first",
		"增援清单 · 强制移除未完成不得选条目")
	plan["removals"][0]["done"] = true
	ReinfUI.arrival_sync(arrival, plan)
	expect.call(ReinfUI.arrival_select(arrival, 2).errorCode == "arrival-not-actionable",
		"增援清单 · 非可投放条目拒绝选择")
	expect.call(ReinfUI.arrival_select(arrival, 3).errorCode == "arrival-placed",
		"增援清单 · 已投放条目拒绝再选")
	var picked: Dictionary = ReinfUI.arrival_select(arrival, 0)
	expect.call(bool(picked.ok) and bool(picked.needsRecord) and bool(arrival.library_open),
		"增援清单 · 需选型号的条目自动打开选库")
	var no_record: Dictionary = ReinfUI.arrival_click_hex(arrival, "01.01")
	expect.call(not bool(no_record.ok) and no_record.errorCode == "arrival-record",
		"增援清单 · 未选型号不得落点")
	var records := [{"id": "r1", "label": "Rifle Div"}, {"id": "r2", "label": "Panzer Div"}]
	compare.call(ReinfUI.arrival_library_rows(arrival, records).size(), 2, "增援选库 · 无过滤列出全部")
	ReinfUI.arrival_set_filter(arrival, "rif")
	compare.call(ReinfUI.arrival_library_rows(arrival, records).size(), 1, "增援选库 · 名称过滤")
	expect.call(ReinfUI.arrival_pick_record(arrival, "r1").ok and not bool(arrival.library_open),
		"增援选库 · 选定型号关闭选库")
	var bad_hex: Dictionary = ReinfUI.arrival_click_hex(arrival, "09.09")
	expect.call(not bool(bad_hex.ok) and bad_hex.errorCode == "arrival-hex"
		and int(ReinfUI.arrival_stats(arrival).remaining) == 2, "增援清单 · 非入场格拒绝且剩余不变")
	var placed_first: Dictionary = ReinfUI.arrival_click_hex(arrival, "01.01")
	expect.call(bool(placed_first.ok) and placed_first.placement == {"index": 0, "hex": "01.01",
		"recordId": "r1", "airBox": false}, "增援清单 · 合法落点返回投放命令")
	plan["demands"][0]["placed"] = true
	ReinfUI.arrival_sync(arrival, plan)
	expect.call(int(ReinfUI.arrival_stats(arrival).remaining) == 1
		and ReinfUI.arrival_stats(arrival).selected == -1, "增援清单 · 落位后剩余同步且清选择")
	expect.call(ReinfUI.arrival_finish(arrival).errorCode == "arrival-pending",
		"增援清单 · 尚有未投放时完成被拒")
	ReinfUI.arrival_select(arrival, 1)
	var placed_second: Dictionary = ReinfUI.arrival_click_hex(arrival, "02.01")
	expect.call(bool(placed_second.ok) and placed_second.placement.recordId == "hq1",
		"增援清单 · 无需选库条目用自带型号")
	plan["demands"][1]["placed"] = true
	ReinfUI.arrival_sync(arrival, plan)
	var stats_done: Dictionary = ReinfUI.arrival_stats(arrival)
	expect.call(bool(stats_done.canContinue) and stats_done.remaining == 0
		and stats_done.placed == 3, "增援清单 · 全部落位后可继续")
	var finish_ok: Dictionary = ReinfUI.arrival_finish(arrival)
	expect.call(bool(finish_ok.ok) and not bool(finish_ok.endedPhase),
		"增援清单 · 完成到达只允许换屏不结束阶段")
	# 空军盒与无选择拒绝。
	var air_plan := {"demands": [
		{"index": 0, "label": "2x Yak", "kind": "aircraft", "placed": false,
			"candidates": [], "airBox": true, "recordId": "yak1"},
		{"index": 1, "label": "2x Bomber", "kind": "aircraft", "placed": false,
			"candidates": ["10.01"], "airBox": false, "recordId": "b1"},
	]}
	var air_state: Dictionary = ReinfUI.arrival_create(air_plan)
	expect.call(ReinfUI.arrival_click_hex(air_state, "10.01").errorCode == "arrival-select",
		"增援清单 · 未选条目点图拒绝")
	expect.call(ReinfUI.arrival_select(air_state, 0).ok
		and not ReinfUI.arrival_candidate_hexes(air_state).size(), "增援清单 · 空军盒条目无图格候选")
	var boxed: Dictionary = ReinfUI.arrival_place_box(air_state)
	expect.call(bool(boxed.ok) and bool(boxed.placement.airBox) and boxed.placement.hex == "",
		"增援清单 · 允许的条目可落图外空军盒")
	ReinfUI.arrival_select(air_state, 1)
	expect.call(ReinfUI.arrival_place_box(air_state).errorCode == "arrival-no-airbox",
		"增援清单 · 未允许图外机场的条目拒绝入盒")
	# 掷骰与落位同窗：结果与随机事件同屏，未掷/待放不可继续。
	var roll: Dictionary = ReinfUI.roll_create({"rolled": false, "required": true,
		"rows": [{"label": "补给", "value": "7"}, {"label": "补员", "value": "Pax 2 · Eq 1"}],
		"eventRows": [{"label": "3.6 随机事件", "value": "补给列车 +2 SP"}],
		"pending": [{"id": "sp", "label": "待放 SP", "remaining": 2}], "blockers": []})
	var roll_stats: Dictionary = ReinfUI.roll_stats(roll)
	expect.call(bool(roll_stats.needRoll) and roll_stats.pendingRemaining == 2
		and not bool(roll_stats.canContinue), "增援掷骰 · 未掷且有待放不可继续")
	compare.call(ReinfUI.roll_finish(roll).errorCode, "roll-not-made", "增援掷骰 · 未掷骰拒绝换屏")
	expect.call(ReinfUI.roll_rows(roll).size() == 2 and ReinfUI.roll_event_rows(roll).size() == 1,
		"增援掷骰 · 补员结果与随机事件同窗展示")
	ReinfUI.roll_sync(roll, {"rolled": true, "required": true,
		"rows": [{"label": "补给", "value": "7"}, {"label": "补员", "value": "Pax 2 · Eq 1"}],
		"eventRows": [{"label": "3.6 随机事件", "value": "补给列车 +2 SP"}],
		"pending": [{"id": "sp", "label": "待放 SP", "remaining": 2}], "blockers": []})
	expect.call(ReinfUI.roll_finish(roll).errorCode == "roll-pending",
		"增援掷骰 · 待放未清拒绝换屏")
	ReinfUI.roll_sync(roll, {"rolled": true, "required": true,
		"rows": [{"label": "补给", "value": "7"}], "eventRows": [{"label": "3.6", "value": "无"}],
		"pending": [{"id": "sp", "label": "待放 SP", "remaining": 0}],
		"blockers": ["1.6c：先选择特殊补员第二项"]})
	expect.call(ReinfUI.roll_finish(roll).errorCode == "roll-blocked",
		"增援掷骰 · 有阻塞项拒绝换屏")
	ReinfUI.roll_sync(roll, {"rolled": true, "required": true,
		"rows": [{"label": "补给", "value": "7"}], "eventRows": [{"label": "3.6", "value": "无"}],
		"pending": [], "blockers": []})
	var roll_done: Dictionary = ReinfUI.roll_finish(roll)
	expect.call(bool(roll_done.ok) and not bool(roll_done.endedPhase),
		"增援掷骰 · 掷过且落位清空后可换屏且不结束阶段")
	# 分组配额：多集团军一次提交；返回不重置选择。
	var slow: Dictionary = ReinfUI.groups_create([
		{"id": "30th", "label": "30th", "quota": 2, "required": 2,
			"candidates": [{"id": "u1", "label": "U1"}, {"id": "u2", "label": "U2"},
				{"id": "u3", "label": "U3"}]},
		{"id": "28th", "label": "28th", "quota": 1, "required": 1,
			"candidates": [{"id": "u4", "label": "U4"}]},
		{"id": "24th", "label": "24th", "quota": 0, "required": 0, "candidates": []},
	])
	compare.call(ReinfUI.groups_view(slow).size(), 2, "增援配额 · 无配额组不出现空组")
	expect.call(ReinfUI.groups_toggle(slow, "30th", "u1").ok
		and ReinfUI.groups_toggle(slow, "30th", "u2").ok, "增援配额 · 选满第一组")
	expect.call(ReinfUI.groups_toggle(slow, "30th", "u3").errorCode == "groups-quota",
		"增援配额 · 超当日配额被拒")
	expect.call(ReinfUI.groups_submit_command(slow).errorCode == "groups-incomplete",
		"增援配额 · 尚有组未选满整批拒绝")
	expect.call(ReinfUI.groups_toggle(slow, "28th", "u4").ok, "增援配额 · 选第二组")
	var submit: Dictionary = ReinfUI.groups_submit_command(slow)
	expect.call(bool(submit.ok) and submit.command.type == "mobilization-submit"
		and submit.command.groups == {"30th": ["u1", "u2"], "28th": ["u4"]},
		"增援配额 · 多集团军合成一条提交命令")
	# 返回/换屏不改配额选择；同步后保留仍有效选择并按 required 截断。
	var keep: Dictionary = ReinfUI.screen_create([{"id": "slow", "visible": true}])
	ReinfUI.screen_next(keep, {})
	ReinfUI.screen_back(keep)
	compare.call(ReinfUI.groups_view(slow)[0].selectedCount, 2, "增援配额 · 换屏返回不重置配额选择")
	ReinfUI.groups_sync(slow, [{"id": "30th", "label": "30th", "quota": 2, "required": 1,
		"candidates": [{"id": "u1", "label": "U1"}, {"id": "u2", "label": "U2"}]}])
	var synced: Array = ReinfUI.groups_view(slow)
	expect.call(synced.size() == 1 and int(synced[0].selectedCount) == 1
		and str((synced[0].candidates[0] as Dictionary).id) == "u1",
		"增援配额 · 同步保留有效选择并按新配额截断")
	# 重建：选合格对象、报价付款、落位；非法格/取消不产生命令不扣费。
	var rebuild: Dictionary = ReinfUI.rebuild_create([
		{"key": "dead:0", "label": "Rifle Div", "suggestedType": "Infantry Div step",
			"types": ["Infantry Div step", "Infantry Rgt"], "hexes": ["04.07", "04.08"]},
		{"key": "dead:1", "label": "IL.2", "suggestedType": "Aircraft", "types": ["Aircraft"],
			"aircraft": true, "hexes": ["19.28"], "boxHex": "air_box"},
	])
	expect.call(ReinfUI.rebuild_click_hex(rebuild, "04.07").errorCode == "rebuild-select",
		"重建流程 · 未选对象不得落位")
	ReinfUI.rebuild_select(rebuild, "dead:0")
	expect.call(ReinfUI.rebuild_click_hex(rebuild, "04.07").errorCode == "rebuild-quote",
		"重建流程 · 未核算费用不得落位")
	ReinfUI.rebuild_set_quote(rebuild, {"ok": false, "errorCode": "13.5",
		"message": "补员不足：需 1 Pax + 1 Eq"})
	expect.call(not ReinfUI.rebuild_can_place(rebuild)
		and ReinfUI.rebuild_click_hex(rebuild, "04.07").errorCode == "13.5",
		"重建流程 · 补员不足拒绝落位")
	expect.call(ReinfUI.rebuild_set_type(rebuild, "Infantry Rgt").ok
		and ReinfUI.rebuild_set_mode(rebuild, "move").ok, "重建流程 · 选表行与模式")
	ReinfUI.rebuild_set_quote(rebuild, {"ok": true, "cost": {"pax": 1, "eq": 1},
		"costText": "1 Pax + 1 Eq"})
	expect.call(ReinfUI.rebuild_can_place(rebuild)
		and str(ReinfUI.rebuild_view(rebuild, {"pax": 1, "eq": 1}).selected.costText) == "1 Pax + 1 Eq",
		"重建流程 · 报价可落位并显示费用")
	expect.call(ReinfUI.rebuild_click_hex(rebuild, "09.09").errorCode == "rebuild-hex",
		"重建流程 · 非高亮落点拒绝且不产生命令")
	var rebuild_cmd: Dictionary = ReinfUI.rebuild_click_hex(rebuild, "04.07")
	expect.call(bool(rebuild_cmd.ok) and rebuild_cmd.command == {"type": "rebuild", "key": "dead:0",
		"hex": "04.07", "steps": 0, "rebuildType": "Infantry Rgt", "mode": "move"},
		"重建流程 · 合法落点只产出重建命令")
	var cancelled: Dictionary = ReinfUI.rebuild_cancel(rebuild)
	expect.call(bool(cancelled.ok) and bool(cancelled.cancelled) and not bool(cancelled.charged)
		and (cancelled.command as Dictionary).is_empty()
		and str(rebuild.selected) == "" and not ReinfUI.rebuild_can_place(rebuild),
		"重建流程 · 取消清选择且不扣费")
	ReinfUI.rebuild_select(rebuild, "dead:1")
	ReinfUI.rebuild_set_quote(rebuild, {"ok": true, "cost": {"tac": 1}, "costText": "1 Tac"})
	var boxed_rebuild: Dictionary = ReinfUI.rebuild_place_box(rebuild)
	expect.call(bool(boxed_rebuild.ok) and boxed_rebuild.command.hex == "air_box",
		"重建流程 · 飞机可重建至图外机场")
	ReinfUI.rebuild_after_commit(rebuild)
	expect.call(str(rebuild.selected) == "" and not ReinfUI.rebuild_can_place(rebuild),
		"重建流程 · 落位完成后清选择")


static func _payment_flow(expect: Callable, compare: Callable) -> void:
	# 一、选机与容量：上限内可选可退，超容量/名单外拒绝且不改选择。
	var model: Dictionary = PaymentUI.create({
		"step": "select", "base": "base-A", "baseLabel": "基地甲",
		"aircraft": [], "capacity": 2, "cost": 1, "free": false,
		"sources": [
			{"id": "depot-1", "hex": "H1.01", "tokens": 2, "subject": "站点甲"},
			{"id": "depot-2", "hex": "H1.02", "tokens": 3, "subject": "站点乙"},
		],
		"commandType": "refit-base",
	})
	compare.call(PaymentUI.step_of(model), "select", "付款共享 · 初始为选机步骤")
	var start: Dictionary = PaymentUI.summary(model)
	expect.call(not bool(start.canEnterPay) and str(start.blocked) == "no-aircraft",
		"付款共享 · 未选飞机不可进入付款")
	var early: Dictionary = PaymentUI.enter_pay(model)
	expect.call(not bool(early.ok) and str(early.errorCode) == "payment:no-aircraft",
		"付款共享 · 未选飞机进入付款被拒")
	var t1: Dictionary = PaymentUI.toggle_aircraft(model, "obj-1", ["obj-1", "obj-2", "obj-3"])
	expect.call(bool(t1.ok) and t1.action == "select" and PaymentUI.aircraft_ids(model) == ["obj-1"],
		"付款共享 · 勾选第一架")
	var t2: Dictionary = PaymentUI.toggle_aircraft(model, "obj-2", ["obj-1", "obj-2", "obj-3"])
	expect.call(bool(t2.ok) and PaymentUI.aircraft_ids(model) == ["obj-1", "obj-2"],
		"付款共享 · 勾选第二架")
	var over_air: Dictionary = PaymentUI.toggle_aircraft(model, "obj-3", ["obj-1", "obj-2", "obj-3"])
	expect.call(not bool(over_air.ok) and str(over_air.errorCode) == "payment:capacity"
		and PaymentUI.aircraft_ids(model) == ["obj-1", "obj-2"],
		"付款共享 · 超容量勾选被拒且不改名单")
	expect.call(str(over_air.message).contains("容量"), "付款共享 · 超容量给出原因")
	var outside: Dictionary = PaymentUI.toggle_aircraft(model, "obj-9", ["obj-1", "obj-2", "obj-3"])
	expect.call(not bool(outside.ok) and str(outside.errorCode) == "payment:aircraft"
		and PaymentUI.aircraft_ids(model) == ["obj-1", "obj-2"],
		"付款共享 · 名单外飞机不能勾选")
	var untoggle: Dictionary = PaymentUI.toggle_aircraft(model, "obj-1", ["obj-1", "obj-2", "obj-3"])
	expect.call(bool(untoggle.ok) and untoggle.action == "deselect"
		and PaymentUI.aircraft_ids(model) == ["obj-2"], "付款共享 · 再点取消勾选")
	PaymentUI.toggle_aircraft(model, "obj-1", ["obj-1", "obj-2", "obj-3"])
	compare.call(PaymentUI.aircraft_ids(model), ["obj-2", "obj-1"], "付款共享 · 恢复两架")
	var ready: Dictionary = PaymentUI.summary(model)
	expect.call(bool(ready.canEnterPay) and int(ready.aircraftCount) == 2
		and int(ready.capacity) == 2 and not bool(ready.overCapacity),
		"付款共享 · 容量内可确认进入付款")
	compare.call(PaymentUI.aircraft_ids(model), ["obj-2", "obj-1"], "付款共享 · 选机名单保持")
	# 二、进入付款：默认首个可付来源；地图点单站只改来源，基地与已选机不动。
	var entered: Dictionary = PaymentUI.enter_pay(model)
	expect.call(bool(entered.ok) and str(entered.selected) == "depot-1",
		"付款共享 · 进入付款并默认首个来源")
	compare.call(PaymentUI.step_of(model), "pay", "付款共享 · 步骤到付款")
	compare.call(PaymentUI.sources_view(model)[0].label, "H1.01 · 站点甲 · 2T",
		"付款共享 · 来源标签带格号主题与吨数")
	compare.call(PaymentUI.map_marks(model), {"H1.01": true, "H1.02": false},
		"付款共享 · 地图高亮全部候选并标出选中格")
	compare.call(PaymentUI.highlight_hexes(model).size(), 2, "付款共享 · 高亮格数量")
	compare.call(PaymentUI.selected_hex(model), "H1.01", "付款共享 · 选中来源格号")
	var clicked: Dictionary = PaymentUI.click_hex(model, "H1.02")
	expect.call(bool(clicked.consumed) and clicked.action == "select"
		and str(clicked.sourceId) == "depot-2" and bool(clicked.changed),
		"付款共享 · 点单站格切换来源并消费点击")
	compare.call(PaymentUI.selected_source(model), "depot-2", "付款共享 · 选中来源已切换")
	compare.call(PaymentUI.base_of(model), "base-A", "付款共享 · 点来源格不改基地")
	compare.call(PaymentUI.aircraft_ids(model), ["obj-2", "obj-1"], "付款共享 · 点来源格不改已选机")
	compare.call(PaymentUI.map_marks(model), {"H1.01": false, "H1.02": true},
		"付款共享 · 高亮随选中来源切换")
	compare.call(PaymentUI.selected_hex(model), "H1.02", "付款共享 · 选中来源格号随点击切换")
	var miss: Dictionary = PaymentUI.click_hex(model, "H9.99")
	expect.call(bool(miss.consumed) and miss.action == "reject"
		and PaymentUI.selected_source(model) == "depot-2",
		"付款共享 · 付款中点非候选仍消费且不改来源")
	expect.call(str(miss.notice).contains("补给站") and str(miss.notice).contains("高亮"),
		"付款共享 · 非候选给出点高亮提示")
	var confirmed: Dictionary = PaymentUI.confirm_command(model)
	expect.call(bool(confirmed.ok) and confirmed.command == {
		"type": "refit-base", "hex": "base-A",
		"aircraftIds": ["obj-2", "obj-1"], "source": "depot-2"},
		"付款共享 · 确认命令带基地/飞机/来源")
	expect.call(bool(confirmed.charged) and not bool(confirmed.free)
		and int(confirmed.cost) == 1, "付款共享 · 付费确认标记扣费一次")
	var repeated: Dictionary = PaymentUI.confirm_command(model)
	expect.call(not bool(repeated.ok) and str(repeated.errorCode) == "payment:done",
		"付款共享 · 重复确认被拒防重复扣费")
	expect.call(not bool(PaymentUI.click_hex(model, "H1.01").consumed),
		"付款共享 · 确认后退出付款不再接管地图点击")
	# 三、取消/返回选机：退出付款后恢复普通选格，不扣费。
	var cancel_model: Dictionary = PaymentUI.create({
		"step": "select", "base": "base-A", "aircraft": [], "capacity": 2, "cost": 1,
		"sources": [{"id": "depot-1", "hex": "H1.01", "tokens": 2}], "commandType": "refit-base",
	})
	PaymentUI.toggle_aircraft(cancel_model, "obj-1")
	PaymentUI.enter_pay(cancel_model)
	var cancelled: Dictionary = PaymentUI.cancel(cancel_model)
	expect.call(bool(cancelled.ok) and bool(cancelled.cancelled) and not bool(cancelled.charged)
		and cancelled.command == null and PaymentUI.step_of(cancel_model) == ""
		and not bool(PaymentUI.is_payment_active(cancel_model)),
		"付款共享 · 取消清步骤且不扣费不产命令")
	expect.call(not bool(PaymentUI.click_hex(cancel_model, "H1.01").consumed),
		"付款共享 · 取消后同格恢复普通点击")
	var back_model: Dictionary = PaymentUI.create({
		"step": "select", "base": "base-A", "aircraft": [], "capacity": 2, "cost": 1,
		"sources": [{"id": "depot-1", "hex": "H1.01", "tokens": 2}], "commandType": "refit-base",
	})
	PaymentUI.toggle_aircraft(back_model, "obj-1")
	PaymentUI.enter_pay(back_model)
	var backed: Dictionary = PaymentUI.back_to_select(back_model)
	expect.call(bool(backed.ok) and not bool(backed.charged)
		and PaymentUI.step_of(back_model) == "select"
		and PaymentUI.selected_source(back_model) == ""
		and PaymentUI.map_marks(back_model).is_empty()
		and not bool(PaymentUI.click_hex(back_model, "H1.01").consumed),
		"付款共享 · 返回选机退出付款接管并清来源")
	# 四、同格多站：列表明细可区分，地图点格不默认取第一条，须在清单选定。
	var multi: Dictionary = PaymentUI.create({
		"step": "select", "base": "base-M", "aircraft": ["m-1"], "capacity": 2, "cost": 1,
		"sources": [
			{"id": "m-a", "hex": "M1.01", "tokens": 2, "subject": "站点一"},
			{"id": "m-b", "hex": "M1.01", "tokens": 1, "subject": "站点二"},
			{"id": "m-c", "hex": "M1.02", "tokens": 0, "subject": "空站"},
		],
		"commandType": "refit-base",
	})
	var multi_enter: Dictionary = PaymentUI.enter_pay(multi)
	expect.call(bool(multi_enter.ok) and PaymentUI.selected_source(multi) == "m-a",
		"付款共享 · 同格多站默认首个可付来源")
	var rows: Array = PaymentUI.sources_view(multi)
	expect.call(rows.size() == 3 and str(rows[0].label) != str(rows[1].label)
		and str(rows[0].label).contains("#1") and str(rows[1].label).contains("#2")
		and bool(rows[0].sameHex) and bool(rows[1].sameHex) and not bool(rows[2].sameHex),
		"付款共享 · 同格多站标签与槽位可区分")
	var groups: Array = PaymentUI.same_hex_groups(multi)
	expect.call(groups.size() == 2 and bool(groups[0].multiple)
		and int(groups[0].count) == 2 and groups[0].ids == ["m-a", "m-b"]
		and str(groups[0].selectedId) == "m-a" and not bool(groups[1].multiple)
		and int(groups[1].count) == 1, "付款共享 · 同格分组区分两份来源")
	var multi_click: Dictionary = PaymentUI.click_hex(multi, "M1.01")
	expect.call(bool(multi_click.consumed) and multi_click.action == "choose"
		and multi_click.reason == "multiple" and PaymentUI.selected_source(multi) == "m-a"
		and payment_rows_ids(multi_click.ids) == ["m-a", "m-b"]
		and str(multi_click.notice).contains("2 个来源"),
		"付款共享 · 点同格多站不默认取第一条而要求显式选")
	compare.call(PaymentUI.base_of(multi), "base-M", "付款共享 · 同格多点不改基地")
	compare.call(PaymentUI.aircraft_ids(multi), ["m-1"], "付款共享 · 同格多点不改已选机")
	var pick_second: Dictionary = PaymentUI.select_source(multi, "m-b")
	expect.call(bool(pick_second.ok) and bool(pick_second.changed)
		and PaymentUI.selected_source(multi) == "m-b",
		"付款共享 · 按 id 精确选定同格第二份来源")
	expect.call(str(PaymentUI.summary(multi).selectedLabel).contains("站点二")
		and str(PaymentUI.summary(multi).selectedLabel).contains("#2"),
		"付款共享 · 选中显示精确到同格槽位")
	var pick_empty: Dictionary = PaymentUI.select_source(multi, "m-c")
	expect.call(not bool(pick_empty.ok) and str(pick_empty.errorCode) == "payment:insufficient"
		and PaymentUI.selected_source(multi) == "m-b", "付款共享 · 不足来源不能选定")
	var pick_missing: Dictionary = PaymentUI.select_source(multi, "m-zzz")
	expect.call(not bool(pick_missing.ok) and str(pick_missing.errorCode) == "payment:source",
		"付款共享 · 清单外来源拒绝")
	var poor_click: Dictionary = PaymentUI.click_hex(multi, "M1.02")
	expect.call(bool(poor_click.consumed) and poor_click.action == "reject"
		and poor_click.reason == "insufficient"
		and PaymentUI.selected_source(multi) == "m-b",
		"付款共享 · 点不足站消费点击并给拒绝反馈")
	var multi_confirm: Dictionary = PaymentUI.confirm_command(multi)
	expect.call(bool(multi_confirm.ok) and str(multi_confirm.command.source) == "m-b"
		and multi_confirm.aircraft == ["m-1"], "付款共享 · 确认只带精确选中的来源")
	# 五、无来源、容量不足、付费不足。
	var none: Dictionary = PaymentUI.create({
		"step": "select", "base": "base-E", "aircraft": [], "capacity": 2, "cost": 1,
		"sources": [], "free": false, "commandType": "refit-base",
	})
	PaymentUI.toggle_aircraft(none, "e-1")
	var none_summary: Dictionary = PaymentUI.summary(none)
	expect.call(str(none_summary.blocked) == "no-source" and not bool(none_summary.canEnterPay),
		"付款共享 · 无来源标注阻挡且不可进入付款")
	var none_enter: Dictionary = PaymentUI.enter_pay(none)
	expect.call(not bool(none_enter.ok) and str(none_enter.errorCode) == "payment:no-source"
		and str(none_enter.message).contains("来源"),
		"付款共享 · 无来源进入付款被拒并说明原因")
	var none_pay: Dictionary = PaymentUI.create({
		"step": "pay", "base": "base-E", "aircraft": ["e-1"], "capacity": 2, "cost": 1,
		"sources": [], "free": false, "commandType": "refit-base",
	})
	var none_pay_summary: Dictionary = PaymentUI.summary(none_pay)
	expect.call(str(none_pay_summary.blocked) == "no-source"
		and not bool(none_pay_summary.canConfirm)
		and not bool(PaymentUI.confirm_command(none_pay).ok),
		"付款共享 · 无来源时付款确认不可用")
	var capped: Dictionary = PaymentUI.create({
		"step": "select", "base": "base-C", "aircraft": ["c-1", "c-2"], "capacity": 1, "cost": 1,
		"sources": [{"id": "c-d", "hex": "C1.01", "tokens": 2}], "condition": "",
		"commandType": "refit-base",
	})
	var capped_summary: Dictionary = PaymentUI.summary(capped)
	expect.call(bool(capped_summary.overCapacity) and str(capped_summary.blocked) == "capacity"
		and not bool(capped_summary.canEnterPay),
		"付款共享 · 超容量标注阻挡")
	var capped_enter: Dictionary = PaymentUI.enter_pay(capped)
	expect.call(not bool(capped_enter.ok) and str(capped_enter.errorCode) == "payment:capacity",
		"付款共享 · 超容量进入付款被拒")
	var poor: Dictionary = PaymentUI.create({
		"step": "pay", "base": "base-P", "aircraft": ["p-1"], "capacity": 2, "cost": 1,
		"sources": [{"id": "p-d", "hex": "P1.01", "tokens": 0}], "free": false,
		"commandType": "refit-base",
	})
	var poor_summary: Dictionary = PaymentUI.summary(poor)
	expect.call(str(poor_summary.blocked) == "insufficient" and not bool(poor_summary.canConfirm),
		"付款共享 · 来源不足标注阻挡")
	var poor_confirm: Dictionary = PaymentUI.confirm_command(poor)
	expect.call(not bool(poor_confirm.ok) and str(poor_confirm.errorCode) == "payment:insufficient",
		"付款共享 · 来源不足确认被拒")
	# 六、图外免费整备：无需来源、不高亮地图、不消费地图点击、不计费。
	var free_model: Dictionary = PaymentUI.create({
		"step": "select", "base": "", "aircraft": [], "capacity": 0, "cost": 0,
		"sources": [], "free": true, "commandType": "refit-air-box",
	})
	var free_pick: Dictionary = PaymentUI.toggle_aircraft(free_model, "box-1")
	expect.call(bool(free_pick.ok) and PaymentUI.aircraft_ids(free_model) == ["box-1"],
		"付款共享 · 图外免费仍可勾选飞机")
	var free_ready: Dictionary = PaymentUI.summary(free_model)
	expect.call(bool(free_ready.free) and bool(free_ready.canEnterPay)
		and str(free_ready.blocked) == "", "付款共享 · 图外免费无来源也可确认")
	var free_enter: Dictionary = PaymentUI.enter_pay(free_model)
	expect.call(bool(free_enter.ok) and PaymentUI.step_of(free_model) == "pay",
		"付款共享 · 图外免费进入确认步骤")
	expect.call(PaymentUI.map_marks(free_model).is_empty()
		and PaymentUI.highlight_hexes(free_model).is_empty(),
		"付款共享 · 图外免费不铺付款高亮")
	expect.call(not bool(PaymentUI.click_hex(free_model, "H1.01").consumed),
		"付款共享 · 图外免费不接管地图点击")
	var free_confirm: Dictionary = PaymentUI.confirm_command(free_model)
	expect.call(bool(free_confirm.ok) and bool(free_confirm.free)
		and not bool(free_confirm.charged) and int(free_confirm.cost) == 0
		and free_confirm.command == {"type": "refit-air-box", "aircraftIds": ["box-1"]},
		"付款共享 · 图外免费确认不产付款字段且不计费")
	var free_again: Dictionary = PaymentUI.confirm_command(free_model)
	expect.call(not bool(free_again.ok) and str(free_again.errorCode) == "payment:done",
		"付款共享 · 图外免费同样防重复确认")
	# 七、来源模型通用：两套夹具的不同阵营/名称/任意基地标识与来源编号皆可复用，无需知道基地编号。
	for dataset: Dictionary in Fixtures.datasets():
		var side := str((dataset.sides as Array)[0].id)
		var title := str((dataset.units as Array)[0].name)
		var base_id := "site-" + side
		var stock_id := "stock:" + side
		var other: Dictionary = PaymentUI.create({
			"step": "select", "base": base_id, "aircraft": ["air-" + side], "capacity": 1,
			"cost": 1, "sources": [{"id": stock_id, "hex": "Z9.09", "tokens": 2, "subject": title}],
			"commandType": "refit-base",
		})
		var other_enter: Dictionary = PaymentUI.enter_pay(other)
		expect.call(bool(other_enter.ok) and PaymentUI.selected_source(other) == stock_id
			and str(PaymentUI.summary(other).selectedLabel).contains(title),
			"付款共享 · 通用来源模型复用 %s 夹具" % str(dataset.id))
		var other_click: Dictionary = PaymentUI.click_hex(other, "Z9.09")
		expect.call(bool(other_click.consumed) and other_click.action == "select"
			and PaymentUI.base_of(other) == base_id,
			"付款共享 · 来源只按格号匹配不解析基地编号 %s" % str(dataset.id))
		var other_confirm: Dictionary = PaymentUI.confirm_command(other)
		expect.call(bool(other_confirm.ok) and str(other_confirm.command.hex) == base_id
			and str(other_confirm.command.source) == stock_id,
			"付款共享 · 通用确认命令保留调用方基地标识 %s" % str(dataset.id))
	# 八、刷新投影：仍合法保留、失效回退首个可付来源，基地/飞机不变。
	var refreshed: Dictionary = PaymentUI.create({
		"step": "pay", "base": "base-R", "aircraft": ["r-1"], "capacity": 2, "cost": 1,
		"sources": [{"id": "r-old", "hex": "R1.01", "tokens": 2}],
		"selected": "r-old", "commandType": "refit-base",
	})
	var kept: Dictionary = PaymentUI.refresh(refreshed, {
		"sources": [{"id": "r-old", "hex": "R1.01", "tokens": 2},
			{"id": "r-new", "hex": "R1.02", "tokens": 3}]})
	expect.call(bool(kept.ok) and str(refreshed.selected) == "r-old" and not bool(kept.changed),
		"付款共享 · 刷新保留仍合法的已选来源")
	var dropped: Dictionary = PaymentUI.refresh(refreshed, {
		"sources": [{"id": "r-new", "hex": "R1.02", "tokens": 3}]})
	expect.call(bool(dropped.ok) and str(refreshed.selected) == "r-new" and bool(dropped.changed)
		and PaymentUI.base_of(refreshed) == "base-R"
		and PaymentUI.aircraft_ids(refreshed) == ["r-1"],
		"付款共享 · 刷新对失效来源回退且不改基地/飞机")


static func payment_rows_ids(ids: Variant) -> Array:
	return ids.duplicate() if ids is Array else []


static func _collect_controls(node: Node, labels: Array, buttons: Dictionary) -> void:
	if node is Label:
		labels.append(str((node as Label).text))
	elif node is Button:
		buttons[str((node as Button).name)] = node
	for child: Node in node.get_children():
		_collect_controls(child, labels, buttons)


static func _save_slot_ready() -> Dictionary:
	return {"exists": true, "usable": true, "scenarioId": "scenario-1",
		"scenarioName": "北境演习", "savedAt": 1700000000,
		"savedAtText": "2023-11-14 22:13:20", "turn": 2, "phase": "movement",
		"phaseLabel": "移动", "form": "advancing", "formLabel": "可推进",
		"seed": 42, "drawCount": 3, "logEntries": 5, "revision": 7,
		"termination": "", "error": {}}


static func _save_flow(expect: Callable, compare: Callable) -> void:
	# 一、初设未确认 / 阻塞：不提供保存动作，也不调用宿主保存意图。
	var blocked_ctx := {"storage": true, "canSave": false, "blocked": "setup",
		"blockedText": "初设未确认 · 暂不能存档", "sessionPresent": false,
		"sessionLabel": "", "slot": {}, "lastAutosaveAt": 0,
		"versionRows": [{"label": "存档格式", "value": "v1"}]}
	var state: Dictionary = SaveUI.create(blocked_ctx)
	var info: Dictionary = SaveUI.summary(state)
	expect.call(bool(info.storage) and bool(info.showEntry), "存读档共享 · 有存储时显示入口")
	expect.call(bool(info.sessionPresent) == false and str(info.sessionLabel).contains("初设"),
		"存读档共享 · 未确认初设显示未建立会话")
	expect.call(not bool(info.canSave) and not bool(info.canLoad) and not bool(info.canClear),
		"存读档共享 · 阻塞时不提供非法保存")
	expect.call((info.actions as Array).is_empty(), "存读档共享 · 阻塞时动作清单为空")
	expect.call(str(info.hint).contains("初设未确认"), "存读档共享 · 阻塞提示说明初设原因")
	var called := []
	var host := {"save": func() -> Dictionary: called.append("save"); return {"ok": true}}
	var rejected: Dictionary = SaveUI.request(state, "save", host)
	expect.call(not bool(rejected.ok) and called.is_empty()
		and str(rejected.errorCode) == "save_blocked"
		and str(state.feedback.kind) == "error", "存读档共享 · 阻塞时保存被拒且不调宿主")
	var bad_action: Dictionary = SaveUI.request(state, "nope", host)
	expect.call(not bool(bad_action.ok) and str(bad_action.errorCode) == "ui_save_action",
		"存读档共享 · 未知动作拒绝")
	var no_load: Dictionary = SaveUI.request(state, "load", host)
	expect.call(not bool(no_load.ok) and str(no_load.errorCode) == "load_unavailable"
		and called.is_empty(), "存读档共享 · 无档读档被拒")
	var no_clear: Dictionary = SaveUI.request(state, "clear", host)
	expect.call(not bool(no_clear.ok) and str(no_clear.errorCode) == "clear_empty",
		"存读档共享 · 无档清空被拒")
	# 结算阻塞（已有会话但不可保存）。
	var settling: Dictionary = SaveUI.create({"storage": true, "canSave": false,
		"blocked": "settlement", "blockedText": "结算未完成 · 暂不能存档",
		"sessionPresent": true, "sessionLabel": "待结算", "slot": _save_slot_ready(),
		"lastAutosaveAt": 0, "versionRows": []})
	var settling_info: Dictionary = SaveUI.summary(settling)
	expect.call(not bool(settling_info.canSave) and bool(settling_info.canLoad)
		and bool(settling_info.canClear), "存读档共享 · 结算阻塞仍可读档/清空")
	var settle_labels: Array = []
	var settle_buttons := {}
	var settle_window: PanelContainer = SaveUI.new_window()
	SaveUI.render_window(settle_window, settling, {})
	_collect_controls(settle_window, settle_labels, settle_buttons)
	expect.call(not settle_buttons.has("SaveAction"), "存读档窗 · 阻塞时无保存按钮")
	expect.call(settle_buttons.has("LoadAction") and settle_buttons.has("ClearAction"),
		"存读档窗 · 槽可用时展示读档与清空")
	var settle_text := "\n".join(PackedStringArray(settle_labels))
	expect.call(settle_text.contains("结算未完成 · 暂不能存档"), "存读档窗 · 展示阻塞原因")
	settle_window.free()
	# 二、无存储能力：不显示空入口，保存/读档/清空均拒绝。
	var no_storage: Dictionary = SaveUI.create({"storage": false, "canSave": false,
		"blocked": "storageUnavailable", "sessionPresent": true, "sessionLabel": "可推进"})
	var no_storage_info: Dictionary = SaveUI.summary(no_storage)
	expect.call(not bool(no_storage_info.showEntry) and not bool(no_storage_info.storage),
		"存读档共享 · 无存储能力不显示入口")
	expect.call(not bool(no_storage_info.canSave)
		and (str(no_storage_info.hint).contains("本地存储不可用")
			or str(no_storage_info.hint).contains("无存储")),
		"存读档共享 · 无存储能力提示不可用")
	# 三、槽可用：可保存/读档/清空，宿主回调按意图调用；反馈保留到刷新。
	var slot_ready := _save_slot_ready()
	var usable: Dictionary = SaveUI.create({"storage": true, "canSave": true,
		"blocked": "", "blockedText": "", "sessionPresent": true, "sessionLabel": "可推进",
		"slot": slot_ready, "lastAutosaveAt": 1700000001, "versionRows": [
			{"label": "存档格式", "value": "v1"}, {"label": "会话容器", "value": "v1"}]})
	var usable_info: Dictionary = SaveUI.summary(usable)
	expect.call(bool(usable_info.canSave) and bool(usable_info.canLoad) and bool(usable_info.canClear),
		"存读档共享 · 槽可用时保存/读档/清空均可用")
	compare.call((usable_info.actions as Array).map(func(row: Dictionary) -> String: return str(row.id)),
		["save", "load", "clear"], "存读档共享 · 动作顺序与可用性")
	compare.call(str((usable_info.actions as Array)[0]["label"]), "保存到槽",
		"存读档共享 · 保存按钮文案")
	expect.call(str(usable_info.hint) == "", "存读档共享 · 可用时无阻塞提示")
	expect.call(str(usable_info.lastAutosaveText).length() > 0, "存读档共享 · 上次自动存档时间格式")
	var calls := []
	var refreshed := {"storage": true, "canSave": true, "sessionPresent": true,
		"sessionLabel": "可推进", "slot": _save_slot_ready(), "lastAutosaveAt": 1700000002}
	var host2 := {
		"save": func() -> Dictionary: calls.append("save"); return {"ok": true, "message": "已保存到槽"},
		"load": func() -> Dictionary: calls.append("load"); return {"ok": true, "message": "已从槽读档"},
		"clear": func() -> Dictionary:
			calls.append("clear"); refreshed["slot"] = {}
			return {"ok": true, "message": "存档槽已清空（当前对局未受影响）"},
		"refresh": func() -> Dictionary: return refreshed,
	}
	var save_res: Dictionary = SaveUI.request(usable, "save", host2)
	expect.call(bool(save_res.ok) and calls == ["save"] and str(save_res.message) == "已保存到槽"
		and str(usable.feedback.kind) == "success", "存读档共享 · 保存意图转交宿主并回执")
	var load_res: Dictionary = SaveUI.request(usable, "load", host2)
	expect.call(bool(load_res.ok) and calls == ["save", "load"]
		and str(usable.feedback.message) == "已从槽读档", "存读档共享 · 读档意图转交宿主并回执")
	var clear_res: Dictionary = SaveUI.request(usable, "clear", host2)
	expect.call(bool(clear_res.ok) and calls == ["save", "load", "clear"]
		and str(clear_res.message).contains("当前对局未受影响"),
		"存读档共享 · 清空意图转交宿主并回执")
	expect.call(not bool(SaveUI.summary(usable).slotExists)
		and not bool(SaveUI.summary(usable).canLoad), "存读档共享 · 清空后刷新槽为空")
	# sync 保留反馈并更新可用性
	var synced: Dictionary = SaveUI.sync(usable, {"storage": true, "canSave": false,
		"blocked": "settlement", "blockedText": "结算未完成 · 暂不能存档",
		"sessionPresent": true, "sessionLabel": "待结算", "slot": _save_slot_ready()})
	expect.call(not bool(synced.canSave)
		and str(synced.feedbackText) != "", "存读档共享 · sync 更新状态并保留反馈")
	# 操作失败反馈
	var failing_state: Dictionary = SaveUI.create({"storage": true, "canSave": true,
		"sessionPresent": true, "sessionLabel": "可推进", "slot": _save_slot_ready()})
	var failed: Dictionary = SaveUI.request(failing_state, "save", {
		"save": func() -> Dictionary: return {"ok": false, "errorCode": "save_io", "errorMessage": "磁盘写入失败"}})
	expect.call(not bool(failed.ok) and str(failed.message) == "磁盘写入失败"
		and str(failing_state.feedback.kind) == "error", "存读档共享 · 宿主失败回执进入反馈")
	var no_host: Dictionary = SaveUI.request(failing_state, "save", {})
	expect.call(not bool(no_host.ok) and str(no_host.errorCode) == "ui_save_host",
		"存读档共享 · 缺宿主回调时拒绝")
	# 四、损坏/版本不符：读档被拒并展示分层原因，清空仍可用；渲染动作与回调。
	var mismatch_slot := {"exists": true, "usable": false, "error": {
		"kind": "versionMismatch", "label": "版本不匹配", "layer": "存档格式",
		"expected": 1, "actual": 99, "detail": "存档格式版本不符（期望 1，实际 99）",
		"hint": "请清空槽后以当前版本重新保存。", "reason": "save_version"}}
	var mismatch: Dictionary = SaveUI.create({"storage": true, "canSave": true,
		"sessionPresent": true, "sessionLabel": "可推进", "slot": mismatch_slot})
	var mismatch_info: Dictionary = SaveUI.summary(mismatch)
	expect.call(not bool(mismatch_info.canLoad) and bool(mismatch_info.canClear)
		and str(mismatch_info.errorKind) == "versionMismatch"
		and str(mismatch_info.errorLabel) == "版本不匹配", "存读档共享 · 版本不符不可读但可清空")
	var refused: Dictionary = SaveUI.request(mismatch, "load", host2)
	expect.call(not bool(refused.ok) and str(refused.errorCode) == "load_unavailable"
		and str(refused.message).contains("版本不符"), "存读档共享 · 版本不符读档在 UI 层被拒")
	var mm_labels: Array = []
	var mm_buttons := {}
	var mm_window: PanelContainer = SaveUI.new_window()
	var mm_hooks := {"save": func() -> void: calls.append("ui-save"),
		"load": func() -> void: calls.append("ui-load"),
		"clear": func() -> void: calls.append("ui-clear"),
		"close": func() -> void: calls.append("ui-close")}
	SaveUI.render_window(mm_window, mismatch, mm_hooks)
	_collect_controls(mm_window, mm_labels, mm_buttons)
	var mm_text := "\n".join(PackedStringArray(mm_labels))
	expect.call(mm_text.contains("版本不匹配") and mm_text.contains("涉及层：存档格式")
		and mm_text.contains("期望 1 / 实际 99") and mm_text.contains("怎么办："),
		"存读档窗 · 版本不符展示涉及层/期望实际/建议")
	expect.call(mm_buttons.has("SaveAction") and not mm_buttons.has("LoadAction")
		and mm_buttons.has("ClearAction") and mm_buttons.has("CloseAction"),
		"存读档窗 · 版本不符隐藏读档但保留保存/清空/关闭")
	(mm_buttons["ClearAction"] as Button).pressed.emit()
	(mm_buttons["CloseAction"] as Button).pressed.emit()
	expect.call(calls.has("ui-clear") and calls.has("ui-close"), "存读档窗 · 按钮回调宿主意图")
	mm_window.free()
	# 可用槽窗：展示摘要字段与全部动作；损坏类错误展示通用标签。
	var ready_labels: Array = []
	var ready_buttons := {}
	var ready_window: PanelContainer = SaveUI.new_window()
	SaveUI.render_window(ready_window, SaveUI.create({"storage": true, "canSave": true,
		"sessionPresent": true, "sessionLabel": "可推进", "slot": _save_slot_ready(),
		"lastAutosaveAt": 1700000001, "versionRows": [{"label": "存档格式", "value": "v1"}]}), mm_hooks)
	_collect_controls(ready_window, ready_labels, ready_buttons)
	var ready_text := "\n".join(PackedStringArray(ready_labels))
	expect.call(ready_text.contains("scenario-1 · 北境演习") and ready_text.contains("第 2 回合 · 移动")
		and ready_text.contains("已掷 3 次") and ready_text.contains("自动存档："),
		"存读档窗 · 槽摘要展示剧本/回合阶段/掷骰游标/自动存档说明")
	expect.call(ready_text.contains("存档格式  v1"), "存读档窗 · 展示版本行")
	expect.call(ready_buttons.has("SaveAction") and ready_buttons.has("LoadAction")
		and ready_buttons.has("ClearAction"), "存读档窗 · 槽可用展示保存/读档/清空")
	ready_window.free()
	var corrupt_slot := {"exists": true, "usable": false, "error": {
		"kind": "notJson", "label": "文件不是 JSON", "detail": "存档文件不是合法 JSON",
		"hint": "可清空槽后重新保存。"}}
	var corrupt_state: Dictionary = SaveUI.create({"storage": true, "canSave": true,
		"sessionPresent": true, "sessionLabel": "可推进", "slot": corrupt_slot})
	var corrupt_labels: Array = []
	var corrupt_buttons := {}
	var corrupt_window: PanelContainer = SaveUI.new_window()
	SaveUI.render_window(corrupt_window, corrupt_state, {})
	_collect_controls(corrupt_window, corrupt_labels, corrupt_buttons)
	var corrupt_text := "\n".join(PackedStringArray(corrupt_labels))
	expect.call(corrupt_text.contains("文件不是 JSON") and corrupt_text.contains("可清空槽后重新保存"),
		"存读档窗 · 损坏档展示原因与建议")
	corrupt_window.free()


static func _air_flow(expect: Callable, compare: Callable) -> void:
	# 一、可用菜单：只由规则层给的本环节类型构成，可按目标不可用剔除。
	var menu: Array = AirUI.menu_items(["hip-shoot", "transport", "air-drop", "fighter-sweep"],
		{"transport": false})
	compare.call(menu.map(func(row: Dictionary) -> String: return str(row.kind)),
		["hip-shoot", "air-drop", "fighter-sweep"], "空军共享 · 菜单只列可用任务")
	compare.call(str(menu[0].label), "空军任务 · 低空扫射", "空军共享 · 菜单项文案带任务名")
	compare.call(AirUI.kind_label("barrage"), "轰炸", "空军共享 · 任务名映射")
	compare.call(AirUI.segment_label("barrage"), "轰炸环节", "空军共享 · 环节名映射")
	# 二、任务分配：选机上限、单机任务、锁定后地图点击不改目标、宣布命令形状。
	var select: Dictionary = AirUI.create_selection("barrage", "H1", "axis")
	var roster := ["p1", "p2", "p3", "p4", "p5"]
	for id: String in ["p1", "p2", "p3", "p4"]:
		expect.call(bool(AirUI.toggle_plane(select, id, roster).ok), "空军共享 · 可选第 %s 架" % id)
	var over: Dictionary = AirUI.toggle_plane(select, "p5", roster)
	expect.call(not bool(over.ok) and str(over.errorCode) == "air-limit"
		and AirUI.selection_planes(select) == ["p1", "p2", "p3", "p4"], "空军共享 · 超过四架拒绝")
	expect.call(bool(AirUI.toggle_plane(select, "p2", roster).ok)
		and AirUI.selection_planes(select) == ["p1", "p3", "p4"], "空军共享 · 再点取消选机")
	var single: Dictionary = AirUI.create_selection("hip-shoot", "H1", "axis")
	expect.call(bool(AirUI.toggle_plane(single, "p1", roster, 1).ok), "空军共享 · 扫射可选一架")
	expect.call(not bool(AirUI.toggle_plane(single, "p2", roster, 1).ok), "空军共享 · 扫射仅限一架")
	compare.call(AirUI.set_target(select, "H2", ["H1", "H2"]), {"ok": true, "target": "H2"},
		"空军共享 · 选机后可在地图改合法目标")
	var bad_target: Dictionary = AirUI.click_selection_map(select, "H9", ["H1", "H2"])
	expect.call(bool(bad_target.handled) and not bool(bad_target.changed)
		and str(select.target) == "H2", "空军共享 · 非法目标不改已选目标")
	var summary: Dictionary = AirUI.selection_summary(select)
	expect.call(bool(summary.canAnnounce) and str(summary.targetLabel) == "H2"
		and int(summary.planeCount) == 3, "空军共享 · 分配摘要可宣布")
	var announce: Dictionary = AirUI.announce_command(select, {"cargo": [{"tokens": 1}]})
	expect.call(bool(announce.ok) and str(announce.command.type) == "air-mission-begin"
		and announce.command.kind == "barrage" and announce.command.target == "H2"
		and arrive_count(announce.command.planeIds) == 3 and announce.command.options.cargo.size() == 1,
		"空军共享 · 宣布命令带类型/目标/参战机")
	AirUI.lock(select)
	var locked_click: Dictionary = AirUI.click_selection_map(select, "H1", ["H1", "H2"])
	expect.call(bool(locked_click.handled) and not bool(locked_click.changed)
		and str(locked_click.action) == "locked" and str(select.target) == "H2"
		and not bool(AirUI.set_target(select, "H1", []).ok)
		and not bool(AirUI.toggle_plane(select, "p5", roster).ok),
		"空军共享 · 宣布后地图点击与改目标均被锁定")
	var empty: Dictionary = AirUI.create_selection("barrage", "", "axis")
	expect.call(not bool(AirUI.announce_command(empty).ok), "空军共享 · 空分配不可宣布")
	# 三、分步流程：无空战经防空停任务结算；空战先等待，再给出逐轮战果；拦截应答与战果展示。
	var flow := {
		"step": "resolveMission", "kind": "barrage", "target": "H2", "side": "axis",
		"combat": {"occurs": false, "detail": "目标格无敌方空军基地，不发生空战"},
		"airCombat": {}, "interception": {}, "outcome": {}, "aborted": false,
		"flying": ["p1", "p3"], "planes": ["p1", "p3"],
		"flak": {"applies": true, "dice": [5, 6], "drm": 1, "hit": true, "lossAircraftId": "p1"},
	}
	var step_view: Dictionary = AirUI.step_view(flow)
	expect.call(int(step_view.index) == 4 and str(step_view.step) == "resolveMission"
		and (step_view.labels as Array).size() == 6, "空军共享 · 无空战防空后停在任务结算步")
	var flak_lines: Array = AirUI.flak_lines(flow)
	expect.call(flak_lines.size() == 2 and str(flak_lines[0].text).contains("5+6")
		and str(flak_lines[0].text).contains("命中") and str(flak_lines[1].text).contains("p1"),
		"空军共享 · 防空行展示骰值/修正/命中与损失机")
	var actions: Array = AirUI.step_actions(flow)
	expect.call(actions.size() == 1 and str((actions[0] as Dictionary).id) == "settle"
		and str(AirUI.settle_command().type) == "air-mission-settle", "空军共享 · 任务结算唯一决定")
	var combat_flow := {
		"step": "airCombat", "kind": "barrage", "target": "H2", "side": "axis",
		"combat": {"occurs": true, "detail": "发生空战：任务方为攻方，敌方为守方"},
		"airCombat": {}, "interception": {}, "outcome": {}, "flak": {},
		"flying": ["p1", "p2"], "planes": ["p1", "p2"],
	}
	expect.call(int(AirUI.step_view(combat_flow).index) == 1
		and str((AirUI.step_actions(combat_flow)[0] as Dictionary).label) == "结算空战并继续",
		"空军共享 · 发生空战停在空战决策点")
	var combat_text := "\n".join(PackedStringArray(AirUI.combat_lines(combat_flow).map(
		func(row: Dictionary) -> String: return str(row.text))))
	expect.call(combat_text.contains("发生空战") and combat_text.contains("攻方"), "空军共享 · 空战前展示双方角色")
	var resolved_flow := combat_flow.duplicate(true)
	resolved_flow["step"] = "resolveMission"
	resolved_flow["airCombat"] = {"rounds": [{"round": 1, "detail": "第 1 轮：p1 对 e1 ⇒ 修正骰 9 ⇒ 守方返航"}],
		"detail": "空战 1 轮；一方成为该格唯一一方"}
	resolved_flow["interception"] = {"eligible": true, "declared": true, "interceptorId": "e1",
		"candidates": [{"id": "e1", "name": "E1", "rating": 4}],
		"defenders": [{"id": "p1", "name": "P1", "rating": 4}],
		"combat": {"interceptorWon": true, "detail": "拦截空战：修正骰 9 ⇒ 任务机返航"}}
	var report_text := "\n".join(PackedStringArray(AirUI.report_lines(resolved_flow).map(
		func(row: Dictionary) -> String: return str(row.text))))
	expect.call(report_text.contains("第 1 轮") and report_text.contains("拦截")
		and report_text.contains("拦截机胜"), "空军共享 · 报告行展示空战逐轮与拦截结论")
	var intercept_flow := {
		"step": "interception", "kind": "barrage", "target": "H2", "side": "axis",
		"combat": {"occurs": false}, "airCombat": {}, "flak": {}, "outcome": {},
		"interception": {"eligible": true, "declared": false,
			"candidates": [{"id": "e1", "name": "E1", "rating": 4}],
			"defenders": [{"id": "p1", "name": "P1", "rating": 4}], "combat": {}},
	}
	var intercept_view: Dictionary = AirUI.interception_view(intercept_flow)
	expect.call(bool(intercept_view.eligible) and (intercept_view.candidates as Array).size() == 1
		and (intercept_view.defenders as Array).size() == 1, "空军共享 · 拦截决策点展示对方应答候选")
	var intercept_cmd: Dictionary = AirUI.interception_command(true, "e1", "p1")
	expect.call(intercept_cmd.type == "air-mission-continue" and bool(intercept_cmd.declared)
		and intercept_cmd.interceptorId == "e1" and intercept_cmd.defenderId == "p1",
		"空军共享 · 拦截应答命令形状")
	var decline_cmd: Dictionary = AirUI.interception_command(false)
	expect.call(decline_cmd.type == "air-mission-continue" and not bool(decline_cmd.declared)
		and str(decline_cmd.interceptorId) == "", "空军共享 · 不拦截命令形状")
	var outcome_flow := {
		"step": "returnToBase", "kind": "barrage", "target": "H2", "side": "axis",
		"outcome": {"code": "DG", "dice": [3, 4], "detail": "目标 DG"}, "flak": {}, "combat": {},
		"airCombat": {}, "interception": {},
	}
	var outcome_text := "\n".join(PackedStringArray(AirUI.outcome_lines(outcome_flow).map(
		func(row: Dictionary) -> String: return str(row.text))))
	expect.call(outcome_text.contains("DG") and outcome_text.contains("3+4")
		and outcome_text.contains("目标 DG"), "空军共享 · 任务结算战果行")
	# 四、返航：逐机选出发基地/图外机场/其他基地，已选状态可见；未选齐不能确认。
	var options := [
		{"id": "p1", "name": "P1", "origin": "H1", "departure": "H1", "fromBox": false,
			"boxAvailable": true, "bases": [{"hex": "H1", "label": "H1", "departure": true},
				{"hex": "H3", "label": "H3", "departure": false}]},
		{"id": "p2", "name": "P2", "origin": "", "departure": "", "fromBox": true,
			"boxAvailable": true, "bases": [{"hex": "H1", "label": "H1", "departure": false}]},
	]
	var ret: Dictionary = AirUI.create_return(options)
	var initial_rows: Array = AirUI.return_rows(ret)
	expect.call(initial_rows.size() == 2 and not bool((initial_rows[0] as Dictionary).chosen)
		and str((initial_rows[0] as Dictionary).choiceLabel) == "未选"
		and not bool(AirUI.return_command(ret).ok)
		and str(AirUI.return_command(ret).errorCode) == "air-return-incomplete",
		"空军共享 · 返航初始未选且未选齐不可确认")
	var changed_defaults: Array = AirUI.return_default_all(ret)
	expect.call(changed_defaults.size() == 2, "空军共享 · 默认补齐返航落点")
	var default_rows: Array = AirUI.return_rows(ret)
	expect.call(bool((default_rows[0] as Dictionary).chosen)
		and str((default_rows[0] as Dictionary).choiceLabel) == "基地 H1（出发基地）"
		and bool((default_rows[1] as Dictionary).chosen)
		and str((default_rows[1] as Dictionary).choiceLabel) == "图外机场",
		"空军共享 · 已选出发基地与图外机场可区分")
	compare.call(AirUI.return_candidate_hexes(ret), ["H1", "H3"], "空军共享 · 当前机返航候选格")
	expect.call(bool(AirUI.return_choose_base(ret, "H3", "p1").ok), "空军共享 · 可改选其它己方基地")
	compare.call(str((AirUI.return_rows(ret)[0] as Dictionary).choiceLabel), "基地 H3", "空军共享 · 已选其它基地文案")
	var rejected_hex: Dictionary = AirUI.return_click_hex(ret, "H9")
	expect.call(bool(rejected_hex.handled) and not bool(rejected_hex.changed)
		and str((AirUI.return_rows(ret)[0] as Dictionary).baseHex) == "H3",
		"空军共享 · 非法返航格被拒且保留已选")
	expect.call(bool(AirUI.return_click_hex(ret, "H1").changed)
		and str((AirUI.return_rows(ret)[0] as Dictionary).baseHex) == "H1",
		"空军共享 · 地图点合法基地改选当前返航机")
	expect.call(bool(AirUI.return_set_current(ret, "p2").ok)
		and bool(AirUI.return_choose_base(ret, "H1", "p2").ok),
		"空军共享 · 切到另一架并改选基地")
	AirUI.return_set_current(ret, "p1")
	expect.call(bool(AirUI.return_choose_box(ret, "p1").ok)
		and str((AirUI.return_rows(ret)[0] as Dictionary).choiceLabel) == "图外机场",
		"空军共享 · 图上起飞也可选图外机场返航")
	var ret_summary: Dictionary = AirUI.return_summary(ret)
	expect.call(bool(ret_summary.allChosen) and int(ret_summary.chosenCount) == 2,
		"空军共享 · 返航已选齐摘要")
	var ret_cmd: Dictionary = AirUI.return_command(ret)
	var returns: Array = ret_cmd.command.returns if ret_cmd.has("command") else []
	expect.call(bool(ret_cmd.ok) and str(ret_cmd.command.type) == "air-mission-return"
		and returns.size() == 2, "空军共享 · 返航命令形状")
	var p1_dest: Dictionary = returns[0] if returns.size() > 0 else {}
	var p2_dest: Dictionary = returns[1] if returns.size() > 1 else {}
	expect.call(bool(p1_dest.get("offMapBox", false)) and str(p2_dest.get("baseHex", "")) == "H1",
		"空军共享 · 返航命令区分图外盒与地图基地")


static func arrive_count(value: Variant) -> int:
	return (value as Array).size() if value is Array else 0


static func _hotkey_event(keycode: int, modifiers := {}) -> InputEventKey:
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = keycode
	for name: String in modifiers:
		key.set(name, bool(modifiers[name]))
	return key


static func _rail_hotkey_help_flow(expect: Callable, compare: Callable) -> void:
	# 一、顶栏投影：只列观察方盒组；盒数量、文案后缀、动作全由投影决定（不写死阵营或盒数）。
	var projection := {
		"viewer": "blue",
		"sides": [
			{"id": "blue", "label": "蓝军", "short": "蓝", "boxes": [
				{"kind": "dead", "glyph": "dead", "label": "死人堆"},
				{"kind": "supply", "glyph": "track", "label": "补给盒", "action": "supply-blue"},
			]},
			{"id": "red", "label": "红军", "short": "红", "boxes": [
				{"kind": "dead", "label": "死人堆"},
				{"kind": "air", "label": "地图外空军盒"},
				{"kind": "offmap", "label": "地图外盒"},
				{"kind": "extra", "label": "额外盒", "action": "extra-red"},
			]},
			{"id": "green", "label": "绿军", "short": "绿", "boxes": [
				{"kind": "dead", "label": "死人堆"},
			]},
		],
		"capacity": {"glyph": "track", "label": "容量轨", "action": "track"},
		"actions": {"status": "status", "log": "log", "undo": "undo", "settings": "settings"},
	}
	var summary: Dictionary = RailUI.summary(projection)
	compare.call(summary.sideIds, ["blue"], "顶栏投影 · 只列决策方")
	compare.call(int(summary.boxCount), 2, "顶栏投影 · 盒数量随投影（非固定三枚）")
	compare.call((summary.boxes as Array).map(func(row: Dictionary) -> String: return str(row.label)),
		["死人堆 · 蓝", "补给盒 · 蓝"], "顶栏投影 · 盒名带方短名")
	compare.call((summary.boxes as Array).map(func(row: Dictionary) -> String: return str(row.action)),
		["dead-blue", "supply-blue"], "顶栏投影 · 盒动作来自投影")
	var entries: Array = summary.entries
	var side_rows: Array = []
	var entry_actions: Array = []
	var entry_kinds: Array = []
	for raw_entry: Variant in entries:
		var entry: Dictionary = raw_entry
		entry_actions.append(str(entry.get("action", "")))
		entry_kinds.append(str(entry.get("kind", "")))
		if str(entry.get("kind", "")) == "side":
			side_rows.append(entry)
	expect.call(side_rows.size() == 1 and str(side_rows[0].get("id", "")) == "blue"
		and (side_rows[0].get("buttons", []) as Array).size() == 2,
		"顶栏投影 · 只建决策方盒组条目")
	expect.call(entry_actions.has("status") and entry_actions.has("log")
		and entry_kinds.has("undo") and entry_actions.has("settings"),
		"顶栏投影 · 容量轨/战况/战报/撤回/设置保留")
	# 另一套盒数量与动作的投影，同一壳可重建。
	var shell := Shell.new()
	shell.build(Control.new(), {"rail": projection})
	var fired: Array = []
	shell.requested.connect(func(action: String) -> void: fired.append(action))
	compare.call(shell._side_buttons.keys(), ["blue"], "顶栏投影 · 壳只建一个阵营商")
	compare.call((shell._side_buttons["blue"] as Array).size(), 2, "顶栏投影 · 壳按投影建两枚盒")
	var blue_tips: Array = []
	for button: Button in shell._side_buttons["blue"]:
		blue_tips.append(button.tooltip_text)
	compare.call(blue_tips, ["死人堆 · 蓝", "补给盒 · 蓝"], "顶栏投影 · 按钮提示带方短名")
	(shell._side_buttons["blue"][1] as Button).pressed.emit()
	compare.call(fired, ["supply-blue"], "顶栏投影 · 自定义盒动作回传")
	for action: String in ["track", "status", "log", "undo", "settings"]:
		expect.call(shell._inspector_buttons.has(action), "顶栏投影 · 保留入口 " + action)
	var red_projection := projection.duplicate(true)
	red_projection["viewer"] = "red"
	shell.rebuild_rail(red_projection)
	compare.call(shell._side_buttons.keys(), ["red"], "顶栏投影 · 换方后只建另一方盒组")
	compare.call((shell._side_buttons["red"] as Array).size(), 4, "顶栏投影 · 另一套四枚盒正常显示")
	var red_actions: Array = []
	for button: Button in shell._side_buttons["red"]:
		red_actions.append(button.tooltip_text)
	compare.call(red_actions, ["死人堆 · 红", "地图外空军盒 · 红", "地图外盒 · 红", "额外盒 · 红"],
		"顶栏投影 · 各盒各自名称与短名")
	(shell._side_buttons["red"][3] as Button).pressed.emit()
	compare.call(fired, ["supply-blue", "extra-red"], "顶栏投影 · 重建后动作改用新投影")
	var all_projection := red_projection.duplicate(true)
	all_projection["showAllSides"] = true
	shell.rebuild_rail(all_projection)
	compare.call(shell._side_buttons.keys(), ["blue", "red", "green"], "顶栏投影 · 裁判全显列三方")
	compare.call((shell._side_buttons["blue"] as Array).size() + (shell._side_buttons["red"] as Array).size()
		+ (shell._side_buttons["green"] as Array).size(), 7, "顶栏投影 · 全显时盒数按各方投影合计")
	var hidden_projection := red_projection.duplicate(true)
	hidden_projection["viewer"] = "nobody"
	shell.rebuild_rail(hidden_projection)
	compare.call(shell._side_buttons.size(), 0, "顶栏投影 · 未知观察方不建盒组")
	shell.free()

	# 二、快捷键纯函数：按键 → 动作、修饰键、输入框与控件放行、说明表全覆盖。
	var key := InputEventKey.new()
	key.pressed = true
	var pairs := [
		[KEY_1, "tool-move"], [KEY_M, "tool-move"], [KEY_2, "tool-battle"], [KEY_B, "tool-battle"],
		[KEY_F, "tool-battle"], [KEY_S, "stack-toggle"], [KEY_ENTER, "move-end"],
		[KEY_KP_ENTER, "move-end"], [KEY_BACKSPACE, "undo"], [KEY_U, "undo"],
		[KEY_ESCAPE, "cancel"], [KEY_T, "side-next"], [KEY_PLUS, "zoom-in"], [KEY_EQUAL, "zoom-in"],
		[KEY_KP_ADD, "zoom-in"], [KEY_MINUS, "zoom-out"], [KEY_UNDERSCORE, "zoom-out"],
		[KEY_KP_SUBTRACT, "zoom-out"], [KEY_0, "fit"], [KEY_KP_0, "fit"], [KEY_H, "panel-toggle"],
		[KEY_QUESTION, "help-toggle"],
	]
	for pair: Array in pairs:
		key.keycode = int(pair[0])
		compare.call(Hotkeys.command_for(key), str(pair[1]), "热键映射 · %s" % str(pair[1]))
	for unbound: int in [KEY_3, KEY_P, KEY_TAB, KEY_F5, KEY_Z, KEY_SLASH]:
		key.keycode = unbound
		compare.call(Hotkeys.command_for(key), "", "热键映射 · 未绑定键不触发 %d" % unbound)
	key.keycode = KEY_S
	key.ctrl_pressed = true
	compare.call(Hotkeys.command_for(key), "save-open", "热键映射 · Ctrl+S 存档")
	key.ctrl_pressed = false
	key.meta_pressed = true
	compare.call(Hotkeys.command_for(key), "save-open", "热键映射 · Meta+S 存档")
	key.meta_pressed = false
	key.keycode = KEY_U
	key.ctrl_pressed = true
	compare.call(Hotkeys.command_for(key), "", "热键映射 · Ctrl+U 放行")
	key.ctrl_pressed = false
	key.alt_pressed = true
	key.keycode = KEY_M
	compare.call(Hotkeys.command_for(key), "", "热键映射 · Alt+M 放行")
	key.alt_pressed = false
	key.keycode = KEY_ENTER
	key.echo = true
	compare.call(Hotkeys.command_for(key), "", "热键映射 · 长按重复不触发")
	key.echo = false
	key.pressed = false
	compare.call(Hotkeys.command_for(key), "", "热键映射 · 松开不触发")
	expect.call(Hotkeys.command_for(InputEventMouseButton.new()) == "", "热键映射 · 非键盘事件忽略")
	compare.call(Hotkeys.is_typing_owner(LineEdit.new()), true, "焦点 · 单行输入框视为打字")
	compare.call(Hotkeys.is_typing_owner(TextEdit.new()), true, "焦点 · 多行输入框视为打字")
	compare.call(Hotkeys.is_typing_owner(Button.new()), false, "焦点 · 按钮不算打字")
	compare.call(Hotkeys.is_typing_owner(null), false, "焦点 · 无焦点不算打字")
	var enter := _hotkey_event(KEY_ENTER)
	var space := _hotkey_event(KEY_SPACE)
	var btn := Button.new()
	compare.call(Hotkeys.control_owns_key(enter, btn), true, "控件放行 · 按钮回车归按钮")
	compare.call(Hotkeys.control_owns_key(space, btn), true, "控件放行 · 按钮空格归按钮")
	compare.call(Hotkeys.control_owns_key(_hotkey_event(KEY_S), btn), false, "控件放行 · 按钮上 S 仍走热键")
	compare.call(Hotkeys.control_owns_key(enter, null), false, "控件放行 · 无焦点回车照常映射")
	btn.free()
	# 说明表覆盖全部动作且每条有按键、说明与条款号。
	var docs: Array = Hotkeys.docs()
	var doc_actions := {}
	for raw_doc: Variant in docs:
		var doc: Dictionary = raw_doc
		doc_actions[str(doc.get("action", ""))] = true
		expect.call(str(doc.get("keys", "")) != "" and str(doc.get("label", "")) != ""
			and str(doc.get("rule", "")) != "", "热键说明 · 每条有按键/说明/条款")
	for action: String in Hotkeys.ACTIONS:
		expect.call(doc_actions.has(action), "热键说明 · 覆盖动作 " + action)
	compare.call(docs.size(), Hotkeys.ACTIONS.size(), "热键说明 · 每条动作一条说明")

	# 三、共享帮助窗：开/关/切换状态 + 渲染文档行 + 关闭回调。
	var help_state: Dictionary = HelpUI.create()
	expect.call(not bool(HelpUI.summary(help_state).open), "帮助共享 · 初始关闭")
	expect.call(bool(HelpUI.toggle(help_state)) and HelpUI.is_open(help_state), "帮助共享 · 切换打开")
	expect.call(not bool(HelpUI.toggle(help_state)) and not HelpUI.is_open(help_state), "帮助共享 · 再切关闭")
	HelpUI.open(help_state)
	compare.call(int(HelpUI.summary(help_state).rowCount), docs.size(), "帮助共享 · 摘要列出全部说明行")
	var help_window: PanelContainer = HelpUI.new_window()
	var close_calls: Array = []
	HelpUI.render_window(help_window, help_state, {"close": func() -> void: close_calls.append("close")})
	var seen_text: Array = []
	var seen_buttons := {}
	_collect_controls(help_window, seen_text, seen_buttons)
	var text := "\n".join(PackedStringArray(seen_text))
	expect.call(text.contains("1 / M") and text.contains("Ctrl + S") and text.contains("?")
		and text.contains("输入框里打字不触发快捷键"),
		"帮助窗 · 渲染按键/说明/输入框纪律")
	expect.call(seen_buttons.has("HelpCloseAction"), "帮助窗 · 关闭按钮存在")
	(seen_buttons["HelpCloseAction"] as Button).pressed.emit()
	compare.call(close_calls, ["close"], "帮助窗 · 关闭回传宿主")
	help_window.free()


static func _supply_projection(include_cache := false) -> Dictionary:
	return {
		"phase": "supply", "actor": "north",
		"capabilities": {"recovery": true, "attrition": true, "supplyCache": include_cache},
		"recoveryDone": true, "recoveryDuties": [],
		"groups": [
			{"hex": "A1", "kind": "payable", "pending": true, "payable": true, "needsLoss": false,
				"cost": 2, "equivalents": 3.0, "steps": 2, "rating": 4,
				"unitIds": ["n1", "n2"],
				"unitRows": [
					{"id": "n1", "name": "北一", "hex": "A1", "steps": 2, "re": 1.0},
					{"id": "n2", "name": "北二", "hex": "A1", "steps": 2, "re": 2.0},
				],
				"payments": [
					{"id": "m1", "hex": "S1", "tokens": 5, "cost": 2, "subject": "补给站",
						"affordable": true, "label": "S1 · 补给站 · 5T"},
					{"id": "m2", "hex": "S2", "tokens": 2, "cost": 2, "subject": "补给站",
						"affordable": true, "label": "S2 · 补给站 · 2T"},
				], "trace": []},
			{"hex": "B2", "kind": "attrition", "pending": true, "payable": false, "needsLoss": true,
				"cost": 1, "equivalents": 1.0, "steps": 1, "rating": 3,
				"unitIds": ["n3"],
				"unitRows": [{"id": "n3", "name": "北三", "hex": "B2", "steps": 2, "re": 1.0}],
				"payments": [], "trace": []},
		],
		"assessments": [
			{"unitId": "n1", "name": "北一", "hex": "A1", "re": 1.0, "steps": 2,
				"status": "canEatOffTheMap", "flow": "payable", "sources": ["m1", "m2"],
				"groupCost": 2, "payable": true, "level": "ready"},
			{"unitId": "n2", "name": "北二", "hex": "A1", "re": 2.0, "steps": 2,
				"status": "canEatOffTheMap", "flow": "payable", "sources": ["m1", "m2"],
				"groupCost": 2, "payable": true, "level": "ready"},
			{"unitId": "n3", "name": "北三", "hex": "B2", "re": 1.0, "steps": 2,
				"status": "outOfSupply", "flow": "attrition", "sources": [], "level": "ready"},
			{"unitId": "n4", "name": "北四", "hex": "R9", "re": 1.0, "steps": 1,
				"status": "inSupply", "flow": "inSupply", "trace": true, "sources": [],
				"level": "low"},
		],
		"forageOptions": [{"hqId": "hq1", "name": "HQ 1", "hex": "H1", "unitIds": ["n1"]}],
		"pendingAttrition": {},
		"ledger": {
			"title": "补给账本", "rule": "12.6",
			"sides": [{"id": "north", "label": "北军"}, {"id": "south", "label": "南军"}],
			"caches": {"north": 2, "south": 1},
			"dumps": [{"id": "d1", "side": "north", "hex": "S1", "tokens": 5}],
			"canOpenPhase": true,
		},
	}


static func _supply_attrition_projection(base: Dictionary) -> Dictionary:
	var projection := base.duplicate(true)
	projection["pendingAttrition"] = {"kind": "attrition", "hex": "B2", "dice": [3, 5],
		"losses": 3, "units": ["n3", "n1"],
		"unitRows": [
			{"id": "n3", "name": "北三", "hex": "B2", "steps": 2},
			{"id": "n1", "name": "北一", "hex": "B2", "steps": 2},
		]}
	return projection


static func _supply_flow(expect: Callable, compare: Callable) -> void:
	# 一、无缓存能力的通用作品投影：不出现缓存专规选项，账本不列缓存，只读且保留待办。
	var base := _supply_projection(false)
	var state: Dictionary = SupplyUI.create(base)
	var summary: Dictionary = SupplyUI.summary(state)
	compare.call(summary.step, "check", "补给共享 · 恢复完成后停在补给检定")
	compare.call(summary.counts, {"inSupply": 1, "payable": 2, "attrition": 1, "done": 0, "notRequired": 0},
		"补给共享 · 区分有补给/可支付/需损耗/已处理")
	compare.call(SupplyUI.forage_options(state), [], "补给共享 · 无缓存能力不返回任何缓存选项")
	expect.call(not bool(summary.forage.visible) and not bool(summary.canForage),
		"补给共享 · 无缓存能力隐藏整段缓存入口")
	var forbidden_forage: Dictionary = SupplyUI.forage_command(state, "hq1")
	expect.call(not bool(forbidden_forage.ok) and str(forbidden_forage.errorCode) == "supply:forage-unavailable",
		"补给共享 · 无缓存能力拒绝缓存命令")
	var ledger: Dictionary = SupplyUI.ledger_summary(state)
	compare.call(ledger.cacheLines, [], "补给共享 · 无缓存作品账本不列缓存项")
	expect.call(bool(ledger.readOnly) and (ledger.sides as Array).size() == 2,
		"补给共享 · 账本只读且侧别来自投影")
	compare.call((ledger.dumpLines[0] as Dictionary).label, "北军 · S1", "补给共享 · 账本补给站按投影侧别名")
	compare.call((ledger.extraLines[0] as Dictionary).value, "2", "补给共享 · 账本待处理堆叠数")
	# 有缓存能力的另一套投影才显示缓存入口。
	var cached := _supply_projection(true)
	var cached_state: Dictionary = SupplyUI.create(cached)
	var cached_summary: Dictionary = SupplyUI.summary(cached_state)
	expect.call(bool(cached_summary.forage.visible) and (cached_summary.forage.options as Array).size() == 1,
		"补给共享 · 有缓存能力显示缓存选项")
	var cached_ledger: Dictionary = SupplyUI.ledger_summary(cached_state)
	expect.call((cached_ledger.cacheLines as Array).size() == 2
		and str((cached_ledger.cacheLines[0] as Dictionary).value) == "2",
		"补给共享 · 有缓存能力账本列缓存数量")
	var forage_cmd: Dictionary = SupplyUI.forage_command(cached_state, "hq1")
	expect.call(bool(forage_cmd.ok) and str(forage_cmd.command.type) == "supply-forage"
		and str(forage_cmd.command.unitId) == "hq1", "补给共享 · 缓存命令只带 HQ")
	# 二、从待处置项定位地图 + 地图选站 / 清单改选 / 取消不扣费。
	var locate_check: Dictionary = SupplyUI.select_unit(state, "n4")
	expect.call(bool(locate_check.ok) and str(locate_check.hex) == "R9"
		and str(locate_check.mode) == "overview" and str(SupplyUI.selected_unit(state)) == "n4",
		"补给共享 · 点有补给项定位地图但不进处置")
	compare.call(SupplyUI.ledger_summary(state).readOnly, true, "补给共享 · 账本始终只读")
	var locate_row: Dictionary = SupplyUI.click_hex(state, "A1")
	expect.call(bool(locate_row.consumed) and str(locate_row.action) == "open-dispose"
		and SupplyUI.mode_of(state) == "dispose" and SupplyUI.selected_hex(state) == "A1",
		"补给共享 · 点待处置格定位并进入处置")
	var dispose: Dictionary = SupplyUI.summary(state).disposition
	expect.call(bool(dispose.open) and bool(dispose.payable) and str(dispose.disposition) == "feed"
		and str(dispose.sourceId) == "m1" and bool(dispose.canConfirm)
		and str(dispose.confirmLabel) == "确认支付 2 T",
		"补给共享 · 可支付堆默认吃图上补给并预选首个可付来源")
	var marks: Dictionary = SupplyUI.map_marks(state)
	compare.call(marks.candidates, ["S1", "S2"], "补给共享 · 处置铺出候选来源格")
	compare.call(marks.marks, {"S1": true, "S2": false}, "补给共享 · 标记当前选中来源格")
	var choose_map: Dictionary = SupplyUI.click_hex(state, "S2")
	expect.call(bool(choose_map.consumed) and str(choose_map.action) == "select"
		and str(SupplyUI.selected_source(state)) == "m2",
		"补给共享 · 地图点另一座来源改选不扣费")
	var bad_map: Dictionary = SupplyUI.click_hex(state, "Z9")
	expect.call(bool(bad_map.consumed) and str(bad_map.action) == "reject"
		and str(SupplyUI.selected_source(state)) == "m2" and str(bad_map.notice) != "",
		"补给共享 · 非候选格被拒且保留已选来源")
	var no_charge_back: Dictionary = SupplyUI.back(state)
	expect.call(bool(no_charge_back.ok) and SupplyUI.mode_of(state) == "overview"
		and not bool(no_charge_back.charged) and str(no_charge_back.command) == "<null>",
		"补给共享 · 返回总览不扣费不发命令")
	SupplyUI.select_entry(state, "A1")
	var accept_switch: Dictionary = SupplyUI.set_disposition(state, "accept")
	expect.call(bool(accept_switch.ok) and not bool(accept_switch.charged)
		and SupplyUI.sources(state).is_empty(), "补给共享 · 改选接受断补不扣费且不列来源")
	var accept_plan: Dictionary = SupplyUI.confirm_command(state)
	expect.call(bool(accept_plan.ok) and str(accept_plan.action) == "roll"
		and str(accept_plan.command.type) == "supply-choose" and str(accept_plan.command.source) == ""
		and int(accept_plan.cost) == 0, "补给共享 · 接受断补产出掷损耗命令且不付款")
	var feed_switch: Dictionary = SupplyUI.set_disposition(state, "feed")
	expect.call(bool(feed_switch.ok) and str(SupplyUI.selected_source(state)) == "m1"
		and not bool(feed_switch.charged), "补给共享 · 切回吃图上补给恢复来源未扣费")
	var cancel_plan: Dictionary = SupplyUI.cancel(state)
	expect.call(bool(cancel_plan.ok) and not bool(cancel_plan.charged)
		and SupplyUI.mode_of(state) == "overview" and SupplyUI.selected_hex(state) == "",
		"补给共享 · 取消处置清空本地选择且不扣费")
	# 子集供养只产出逐单位命令；来源与整堆支付同一次确认。
	SupplyUI.select_entry(state, "A1")
	var pick: Dictionary = SupplyUI.toggle_unit(state, "n1")
	expect.call(bool(pick.ok) and SupplyUI.selected_units(state) == ["n1"],
		"补给共享 · 勾选子集供养单位")
	var subset_plan: Dictionary = SupplyUI.confirm_command(state)
	expect.call(bool(subset_plan.ok) and str(subset_plan.command.type) == "supply-eat"
		and subset_plan.command.unitIds == ["n1"] and str(subset_plan.command.source) == "m1"
		and not bool(subset_plan.costKnown),
		"补给共享 · 子集走逐单位吃地图命令")
	SupplyUI.toggle_unit(state, "n1")
	var full_plan: Dictionary = SupplyUI.confirm_command(state)
	expect.call(bool(full_plan.ok) and str(full_plan.command.type) == "supply-choose"
		and str(full_plan.command.hex) == "A1" and str(full_plan.command.source) == "m1"
		and int(full_plan.cost) == 2 and bool(full_plan.costKnown)
		and not bool(full_plan.charged),
		"补给共享 · 整堆确认在同一条命令里带格号与来源")
	# 同格多来源：地图点击不默认取第一条，须清单明确选择。
	var multi := base.duplicate(true)
	var multi_row: Dictionary = multi.groups[0]
	multi_row.payments = [
		{"id": "d1", "hex": "S1", "tokens": 5, "cost": 2, "subject": "补给站", "affordable": true},
		{"id": "d2", "hex": "S1", "tokens": 4, "cost": 2, "subject": "补给站", "affordable": true},
	]
	var multi_state: Dictionary = SupplyUI.create(multi)
	SupplyUI.select_entry(multi_state, "A1")
	var multi_sources: Array = SupplyUI.sources(multi_state)
	expect.call(multi_sources.size() == 2 and str(multi_sources[0].label).contains("#1")
		and str(multi_sources[1].label).contains("#2"), "补给共享 · 同格多来源按槽位区分")
	var before_multi := str(SupplyUI.selected_source(multi_state))
	var multi_click: Dictionary = SupplyUI.click_hex(multi_state, "S1")
	expect.call(bool(multi_click.consumed) and str(multi_click.action) == "choose"
		and str(SupplyUI.selected_source(multi_state)) == before_multi,
		"补给共享 · 同格多来源地图点击要求显式选清单")
	var pick_second: Dictionary = SupplyUI.select_source(multi_state, "d2")
	expect.call(bool(pick_second.ok) and str(SupplyUI.selected_source(multi_state)) == "d2"
		and not bool(pick_second.charged), "补给共享 · 同格清单可选第二条来源且未扣费")
	# 三、待分配损耗：未分完不能推进；加减行/清空草稿；合法完成移到下一项。
	var attr_proj := _supply_attrition_projection(base)
	SupplyUI.sync(state, attr_proj)
	var attr_state: Dictionary = SupplyUI.summary(state).attrition
	expect.call(bool(attr_state.active) and SupplyUI.mode_of(state) == "attrition"
		and SupplyUI.selected_hex(state) == "B2" and int(attr_state.losses) == 3
		and int(attr_state.allocated) == 0 and not bool(attr_state.canConfirm)
		and str(attr_state.diceText) == "3 + 5 = 8",
		"补给共享 · 出现损耗待办进入分配步骤并显示骰点")
	var blocked_finish: Dictionary = SupplyUI.finish_command(state)
	expect.call(not bool(blocked_finish.ok) and str(blocked_finish.errorCode) == "supply:blocked"
		and not bool(SupplyUI.advance_summary(state).canFinish),
		"补给共享 · 损耗未分配完不能结束阶段")
	var incomplete: Dictionary = SupplyUI.confirm_command(state)
	expect.call(not bool(incomplete.ok) and str(incomplete.errorCode) == "supply:attrition-incomplete",
		"补给共享 · 损耗未分完确认被拒")
	compare.call(SupplyUI.add_loss(state, "n3"), {"ok": true, "unitId": "n3", "alloc": 1, "changed": true,
		"allocated": 1, "remaining": 2, "canConfirm": false}, "补给共享 · 逐次选损")
	compare.call(SupplyUI.add_loss(state, "n3").get("alloc"), 2, "补给共享 · 同一单位可继续选损")
	var over_unit: Dictionary = SupplyUI.add_loss(state, "n3")
	expect.call(not bool(over_unit.ok) and str(over_unit.errorCode) == "supply:attrition-unit",
		"补给共享 · 超过单位现有军力被拒")
	SupplyUI.add_loss(state, "n1")
	var over_loss: Dictionary = SupplyUI.add_loss(state, "n1")
	expect.call(not bool(over_loss.ok) and str(over_loss.errorCode) == "supply:attrition-over",
		"补给共享 · 超过须分配步数被拒")
	compare.call(SupplyUI.remove_loss(state, "n1").get("alloc"), 0, "补给共享 · 可减少某单位分配")
	SupplyUI.add_loss(state, "n1")
	expect.call(bool(SupplyUI.summary(state).attrition.canConfirm),
		"补给共享 · 分满后允许确认")
	var assign_plan: Dictionary = SupplyUI.confirm_command(state)
	expect.call(bool(assign_plan.ok) and str(assign_plan.command.type) == "supply-assign-losses"
		and assign_plan.command.losses == {"n3": 2, "n1": 1} and not bool(assign_plan.charged),
		"补给共享 · 确认产出整批损耗分配命令")
	# 合法完成后移到下一项：新投影仍有另一待处置堆叠。
	var after_proj := base.duplicate(true)
	after_proj.groups[0] = {"hex": "A1", "kind": "fed", "pending": false, "payable": false,
		"needsLoss": false, "unitIds": [], "unitRows": [], "payments": [], "decision": "fed", "trace": []}
	after_proj.groups[1] = {"hex": "C3", "kind": "payable", "pending": true, "payable": true,
		"needsLoss": false, "cost": 1, "equivalents": 1.0, "steps": 1, "rating": 3,
		"unitIds": ["n5"], "unitRows": [{"id": "n5", "name": "北五", "hex": "C3", "steps": 1, "re": 1.0}],
		"payments": [{"id": "m3", "hex": "S3", "tokens": 4, "cost": 1, "subject": "补给站",
			"affordable": true, "label": "S3 · 补给站 · 4T"}], "trace": []}
	after_proj.pendingAttrition = {}
	var moved: Dictionary = SupplyUI.sync(state, after_proj)
	expect.call(bool(moved.advanced) and bool(moved.finished) and str(moved.next) == "C3"
		and SupplyUI.mode_of(state) == "dispose" and SupplyUI.selected_hex(state) == "C3"
		and _supply_list_empty(state.get("attrition_alloc", {"x": 1})),
		"补给共享 · 损耗合法完成后自动移到下一项并清空旧草稿")
	# 全部处理完：回总览且可结束阶段。
	var done_proj := after_proj.duplicate(true)
	done_proj.groups[1] = {"hex": "C3", "kind": "fed", "pending": false, "payable": false,
		"needsLoss": false, "unitIds": [], "unitRows": [], "payments": [], "decision": "fed", "trace": []}
	done_proj.assessments = []
	var done_sync: Dictionary = SupplyUI.sync(state, done_proj)
	expect.call(str(done_sync.mode) == "overview" and str(done_sync.selectedHex) == ""
		and bool(SupplyUI.advance_summary(state).canFinish)
		and bool(SupplyUI.finish_command(state).ok)
		and str(SupplyUI.finish_command(state).command.type) == "advance",
		"补给共享 · 全部处理完可结束补给阶段")
	# 四、账本打开/关闭与同步不丢当前待办与选损草稿。
	var pending_state: Dictionary = SupplyUI.create(base)
	SupplyUI.select_entry(pending_state, "A1")
	SupplyUI.toggle_unit(pending_state, "n1")
	var open_ledger: Dictionary = SupplyUI.open_ledger(pending_state)
	expect.call(bool(open_ledger.ok) and bool(SupplyUI.ledger_summary(pending_state).open)
		and bool(SupplyUI.ledger_summary(pending_state).readOnly),
		"补给共享 · 打开只读账本")
	var ledger_while := SupplyUI.summary(pending_state)
	expect.call(ledger_while.mode == "dispose" and ledger_while.selectedHex == "A1"
		and ledger_while.selectedUnitIds == ["n1"], "补给共享 · 账本打开时保留当前处置与勾选")
	var close_ledger: Dictionary = SupplyUI.close_ledger(pending_state)
	expect.call(bool(close_ledger.ok) and str(close_ledger.mode) == "dispose"
		and str(close_ledger.selectedHex) == "A1" and int(close_ledger.pendingCount) == 2,
		"补给共享 · 关闭账本回到原待办且待办数不变")
	SupplyUI.sync(pending_state, base)
	expect.call(SupplyUI.mode_of(pending_state) == "dispose"
		and SupplyUI.selected_hex(pending_state) == "A1"
		and SupplyUI.selected_units(pending_state) == ["n1"],
		"补给共享 · 重绘同步不丢当前处置与勾选")
	var draft_state: Dictionary = SupplyUI.create(_supply_attrition_projection(base))
	SupplyUI.add_loss(draft_state, "n3")
	SupplyUI.open_ledger(draft_state)
	SupplyUI.close_ledger(draft_state)
	SupplyUI.sync(draft_state, _supply_attrition_projection(base))
	compare.call(SupplyUI.attrition_summary(draft_state).rows[0].alloc, 1,
		"补给共享 · 打开关闭账本与同步保留选损草稿")
	# 五、恢复步骤与损耗完成后的命令形状。
	var rec_proj := base.duplicate(true)
	rec_proj.recoveryDone = false
	rec_proj.recoveryDuties = [{"unitId": "n1", "name": "北一", "hex": "A1", "level": "low",
		"fullCost": 2, "lowCost": 2, "multiStep": false, "canDraw": true, "currentRe": 1.0}]
	var rec_state: Dictionary = SupplyUI.create(rec_proj)
	expect.call(bool(SupplyUI.recovery_pending(rec_state))
		and str(SupplyUI.summary(rec_state).step) == "recovery"
		and bool(SupplyUI.recovery_command(rec_state).ok)
		and str(SupplyUI.recovery_command(rec_state).command.type) == "supply-recover",
		"补给共享 · 恢复未结算时优先停恢复步骤")
	var rec_after := base.duplicate(true)
	SupplyUI.sync(rec_state, rec_after)
	expect.call(not bool(SupplyUI.recovery_pending(rec_state))
		and str(SupplyUI.summary(rec_state).step) == "check",
		"补给共享 · 恢复结算后进入补给检定")


static func _supply_list_empty(value: Variant) -> bool:
	if value is Dictionary:
		return (value as Dictionary).is_empty()
	if value is Array:
		return (value as Array).is_empty()
	return value == null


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


static func _fuel_flow(expect: Callable, compare: Callable) -> void:
	# 一、第二套来源模型（编队）：输入来源 ID/格号/可付额/覆盖对象与费用，不引用任何作品名。
	var covered := [{"id": "obj-1", "name": "受供甲", "hex": "K1.01"},
		{"id": "obj-2", "name": "受供乙", "hex": "K1.02"}]
	var model := FuelUI.create({
		"method": "formation", "cost": 4, "costUnit": "SP",
		"subject": {"id": "obj-alpha", "name": "甲部", "hex": "K1.01"},
		"targets": covered,
		"sources": [
			{"id": "depot-a", "hex": "K1.01", "tokens": 9, "subject": "站点甲", "covered": covered},
			{"id": "depot-b", "hex": "K1.01", "tokens": 6, "subject": "站点乙", "covered": covered},
			{"id": "depot-short", "hex": "K2.02", "tokens": 2, "subject": "薄站", "covered": covered},
			{"id": "depot-blind", "hex": "K3.03", "tokens": 8, "subject": "远站", "covered": []},
		],
		"command": {"type": "fuel", "method": "formation", "unitId": "obj-alpha"},
	})
	compare.call(FuelUI.method_label("single"), "供油", "燃料共享 · 单单位法标题")
	compare.call(FuelUI.menu_label("single"), "供油 1T", "燃料共享 · 单单位法菜单")
	compare.call(FuelUI.menu_label("formation"), "编队加油 1SP", "燃料共享 · 编队法菜单")
	compare.call(FuelUI.menu_label("hq"), "指挥部加油 1SP", "燃料共享 · 指挥部法菜单")
	compare.call(FuelUI.menu_label("batch"), "批量供油", "燃料共享 · 批量入口")
	var summary: Dictionary = FuelUI.summary(model)
	expect.call(str(summary.method) == "formation" and str(summary.methodLabel) == "编队加油"
		and str(summary.rule) == "12.5c" and int(summary.cost) == 4
		and str(summary.costLabel) == "4 SP" and str(summary.note).contains("编队"),
		"燃料共享 · 方式/费用/说明取自输入投影")
	expect.call((summary.sources as Array).size() == 2 and int(summary.sourceCount) == 4
		and int(summary.usableCount) == 2, "燃料共享 · 只保留足额且有覆盖的可用来源")
	var rows: Array = summary.sources
	expect.call(str(rows[0].label).contains("站点甲") and str(rows[0].label).contains("#1")
		and str(rows[1].label).contains("站点乙") and str(rows[1].label).contains("#2")
		and bool(rows[0].sameHex) and bool(rows[1].sameHex)
		and int(rows[0].coverageCount) == 2 and int(rows[1].afterTokens) == 2,
		"燃料共享 · 同格多源标签带槽位、每源带覆盖与付后余额")
	var groups: Array = summary.sameHexGroups
	expect.call(groups.size() == 1 and bool(groups[0].multiple) and int(groups[0].count) == 2
		and groups[0].ids == ["depot-a", "depot-b"], "燃料共享 · 同格多源分组")
	expect.call(str(summary.selected) == "" and str(summary.blocked) == "no-selection"
		and not bool(summary.canConfirm) and FuelUI.highlight_hexes(model) == ["K1.01"]
		and bool(FuelUI.map_marks(model).has("K1.01")),
		"燃料共享 · 初始不默认替玩家选来源，只高亮候选格")
	var early: Dictionary = FuelUI.confirm_command(model)
	expect.call(not bool(early.ok) and str(early.errorCode) == "fuel:no-selection"
		and str(early.message).contains("来源"), "燃料共享 · 未选来源不能确认")
	var non_candidate: Dictionary = FuelUI.click_hex(model, "K9.99")
	expect.call(bool(non_candidate.consumed) and str(non_candidate.action) == "reject"
		and str(non_candidate.reason) == "not-candidate"
		and str(non_candidate.notice).contains("高亮")
		and FuelUI.selected_source(model) == "",
		"燃料共享 · 点非候选格消费点击且不改选择")
	var multi_click: Dictionary = FuelUI.click_hex(model, "K1.01")
	expect.call(bool(multi_click.consumed) and str(multi_click.action) == "choose"
		and str(multi_click.reason) == "multiple"
		and int(multi_click.ids.size()) == 2 and str(multi_click.notice).contains("2 个来源")
		and FuelUI.selected_source(model) == "",
		"燃料共享 · 点同格多源要求显式选定而非默认取第一条")
	var short_pick: Dictionary = FuelUI.select_source(model, "depot-short")
	expect.call(not bool(short_pick.ok) and str(short_pick.errorCode) == "fuel:insufficient",
		"燃料共享 · 余额不足来源不能选定")
	var blind_pick: Dictionary = FuelUI.select_source(model, "depot-blind")
	expect.call(not bool(blind_pick.ok) and str(blind_pick.errorCode) == "fuel:coverage",
		"燃料共享 · 无覆盖来源不能选定")
	var missing_pick: Dictionary = FuelUI.select_source(model, "depot-x")
	expect.call(not bool(missing_pick.ok) and str(missing_pick.errorCode) == "fuel:source",
		"燃料共享 · 清单外来源拒绝")
	var short_click: Dictionary = FuelUI.click_hex(model, "K2.02")
	expect.call(bool(short_click.consumed) and str(short_click.reason) == "insufficient"
		and str(short_click.notice).contains("余额不足"), "燃料共享 · 点余额不足格给出原因")
	var blind_click: Dictionary = FuelUI.click_hex(model, "K3.03")
	expect.call(bool(blind_click.consumed) and str(blind_click.reason) == "no-coverage"
		and str(blind_click.notice).contains("覆盖"), "燃料共享 · 点无覆盖格给出原因")
	# 改选同步更新覆盖与余额；精确选定同格第二份来源。
	var pick_b: Dictionary = FuelUI.select_source(model, "depot-b")
	expect.call(bool(pick_b.ok) and bool(pick_b.changed) and int(pick_b.tokens) == 6
		and int(pick_b.afterTokens) == 2, "燃料共享 · 改选同步返回余额")
	summary = FuelUI.summary(model)
	expect.call(str(summary.selected) == "depot-b" and str(summary.selectedHex) == "K1.01"
		and str(summary.selectedLabel).contains("站点乙") and str(summary.selectedLabel).contains("#2")
		and int(summary.afterTokens) == 2 and int(summary.coverageCount) == 2
		and str(summary.coverageLabel).contains("受供甲") and str(summary.coverageLabel).contains("受供乙")
		and bool(summary.canConfirm) and FuelUI.map_marks(model) == {"K1.01": true},
		"燃料共享 · 改选后覆盖对象与余额同步")
	var pick_a: Dictionary = FuelUI.select_source(model, "depot-a")
	summary = FuelUI.summary(model)
	expect.call(bool(pick_a.ok) and bool(pick_a.changed) and str(summary.selected) == "depot-a"
		and int(summary.afterTokens) == 5 and str(summary.selectedLabel).contains("站点甲")
		and str(summary.selectedLabel).contains("#1"), "燃料共享 · 再改选回第一份来源")
	# 确认只产出一次命令且只回传意图，不带多余字段。
	var confirmed: Dictionary = FuelUI.confirm_command(model)
	var command: Dictionary = confirmed.command
	expect.call(bool(confirmed.ok) and bool(confirmed.charged) and int(confirmed.cost) == 4
		and int(confirmed.coverageCount) == 2 and str(confirmed.source) == "depot-a",
		"燃料共享 · 确认返回已选来源与覆盖")
	expect.call(str(command.type) == "fuel" and str(command.method) == "formation"
		and str(command.unitId) == "obj-alpha" and str(command.source) == "depot-a"
		and not command.has("aircraftIds") and not command.has("hex"),
		"燃料共享 · 自定义确认命令只带基础字段与来源")
	summary = FuelUI.summary(model)
	expect.call(bool(summary.paid) and bool(summary.confirmed) and not bool(summary.canConfirm)
		and str(summary.selected) == "" and FuelUI.map_marks(model).is_empty(),
		"燃料共享 · 确认后进入已付款状态且退出地图高亮")
	expect.call(not bool(FuelUI.click_hex(model, "K1.01").consumed)
		and not bool(FuelUI.select_source(model, "depot-a").ok),
		"燃料共享 · 已付款后地图点击与改选都不再生效")
	var repeat: Dictionary = FuelUI.confirm_command(model)
	expect.call(not bool(repeat.ok) and str(repeat.errorCode) == "fuel:paid",
		"燃料共享 · 已付款后不能重复支付")
	# 运行时拒绝回滚确认标记后可再次确认。
	FuelUI.reopen(model)
	expect.call(not bool(FuelUI.summary(model).paid)
		and FuelUI.selected_source(model) == "depot-a"
		and bool(FuelUI.summary(model).canConfirm), "燃料共享 · 回滚确认保留来源")
	var reconfirmed: Dictionary = FuelUI.confirm_command(model)
	expect.call(bool(reconfirmed.ok) and str(reconfirmed.command.source) == "depot-a",
		"燃料共享 · 回滚后可再次确认一次")
	# 二、第二套来源模型（单单位）：取消不扣费、退出接管、已取消不能再确认。
	var cancel_model := FuelUI.create({
		"method": "single", "cost": 1, "costUnit": "T",
		"subject": {"id": "bolt-9", "name": "螺栓九", "hex": "T7.07"},
		"sources": [
			{"id": "well-north", "hex": "T7.07", "tokens": 3, "subject": "北库",
				"covered": [{"id": "bolt-9", "name": "螺栓九", "hex": "T7.07"}]},
			{"id": "well-south", "hex": "T8.08", "tokens": 2, "subject": "南库",
				"covered": [{"id": "bolt-9", "name": "螺栓九", "hex": "T7.07"}]},
		],
		"command": {"type": "fuel", "method": "single", "unitId": "bolt-9"},
	})
	var south_click: Dictionary = FuelUI.click_hex(cancel_model, "T8.08")
	expect.call(bool(south_click.consumed) and str(south_click.action) == "select"
		and str(FuelUI.selected_source(cancel_model)) == "well-south",
		"燃料共享 · 单站格点击直接切换来源")
	var cancelled: Dictionary = FuelUI.cancel(cancel_model)
	expect.call(bool(cancelled.ok) and bool(cancelled.cancelled)
		and not bool(cancelled.charged) and cancelled.command == null
		and FuelUI.is_closed(cancel_model) and not FuelUI.is_active(cancel_model),
		"燃料共享 · 付款前取消不扣费不产命令")
	expect.call(not bool(FuelUI.click_hex(cancel_model, "T7.07").consumed)
		and not bool(FuelUI.confirm_command(cancel_model).ok)
		and FuelUI.map_marks(cancel_model).is_empty(),
		"燃料共享 · 取消后退出地图接管且不能再确认")
	# 三、无来源、仅余额不足、仅无覆盖：同一组件给出阻挡与点击处理。
	var no_source := FuelUI.create({
		"method": "single", "cost": 1, "costUnit": "T",
		"subject": {"id": "u0", "name": "零号", "hex": "N1.01"}, "sources": [],
		"command": {"type": "fuel", "method": "single", "unitId": "u0"},
	})
	var no_summary: Dictionary = FuelUI.summary(no_source)
	expect.call(str(no_summary.blocked) == "no-source"
		and str(no_summary.blockedMessage).contains("来源") and not bool(no_summary.canConfirm)
		and not bool(FuelUI.confirm_command(no_source).ok), "燃料共享 · 无来源阻挡且不可确认")
	var no_click: Dictionary = FuelUI.click_hex(no_source, "N1.01")
	expect.call(bool(no_click.consumed) and str(no_click.reason) == "no-source",
		"燃料共享 · 无来源时点击由同一组件消费")
	var poor_model := FuelUI.create({
		"method": "formation", "cost": 4, "costUnit": "SP",
		"subject": {"id": "p1", "name": "甲", "hex": "P1.01"},
		"sources": [{"id": "thin", "hex": "P1.01", "tokens": 1, "subject": "薄库",
			"covered": [{"id": "p1", "name": "甲", "hex": "P1.01"}]}],
		"command": {"type": "fuel", "method": "formation", "unitId": "p1"},
	})
	expect.call(str(FuelUI.summary(poor_model).blocked) == "insufficient"
		and str(FuelUI.summary(poor_model).blockedMessage).contains("余额不足"),
		"燃料共享 · 仅余额不足标注 insufficient")
	var empty_cover := FuelUI.create({
		"method": "formation", "cost": 4, "costUnit": "SP",
		"subject": {"id": "c1", "name": "丙", "hex": "C1.01"},
		"sources": [{"id": "lonely", "hex": "C1.01", "tokens": 8, "subject": "孤库",
			"covered": []}],
		"command": {"type": "fuel", "method": "formation", "unitId": "c1"},
	})
	expect.call(str(FuelUI.summary(empty_cover).blocked) == "no-coverage"
		and str(FuelUI.summary(empty_cover).blockedMessage).contains("覆盖"),
		"燃料共享 · 仅无覆盖标注 no-coverage")
	# 四、运行时已付款：同一组件直接呈已付款且拒绝重复支付。
	var paid_model := FuelUI.create({
		"method": "hq", "cost": 4, "costUnit": "SP",
		"subject": {"id": "hq-1", "name": "群部", "hex": "Q1.01"},
		"sources": [{"id": "dep-a", "hex": "Q1.01", "tokens": 12, "subject": "仓甲",
			"covered": [{"id": "hq-1", "name": "群部", "hex": "Q1.01"}]}],
		"paid": true,
		"command": {"type": "fuel", "method": "hq", "unitId": "hq-1"},
	})
	var paid_summary: Dictionary = FuelUI.summary(paid_model)
	expect.call(bool(paid_summary.paid) and not bool(paid_summary.canConfirm)
		and str(paid_summary.blocked) == "" and FuelUI.map_marks(paid_model).is_empty()
		and not bool(FuelUI.click_hex(paid_model, "Q1.01").consumed),
		"燃料共享 · 已付款输入直接显示完成且不接管地图")
	var paid_again: Dictionary = FuelUI.confirm_command(paid_model)
	expect.call(not bool(paid_again.ok) and str(paid_again.errorCode) == "fuel:paid",
		"燃料共享 · 已付款状态不能重复确认")
	# 五、批量入口：多枚受供对象 + 同一来源共同足额。
	var batch_model := FuelUI.create({
		"method": "batch", "cost": 2, "costUnit": "T", "subject": {},
		"targets": covered,
		"sources": [{"id": "depot-a", "hex": "K1.01", "tokens": 9, "subject": "站点甲",
			"covered": covered}],
		"command": {"type": "fuel", "unitIds": ["obj-1", "obj-2"]},
	})
	var batch_pick: Dictionary = FuelUI.click_hex(batch_model, "K1.01")
	var batch_summary: Dictionary = FuelUI.summary(batch_model)
	expect.call(bool(batch_pick.consumed) and str(FuelUI.selected_source(batch_model)) == "depot-a"
		and str(batch_summary.costLabel) == "2 T" and int(batch_summary.coverageCount) == 2
		and int(batch_summary.afterTokens) == 7, "燃料共享 · 批量入口选站同步覆盖与余额")
	var batch_confirm: Dictionary = FuelUI.confirm_command(batch_model)
	expect.call(bool(batch_confirm.ok)
		and batch_confirm.command == {"type": "fuel", "unitIds": ["obj-1", "obj-2"], "source": "depot-a"},
		"燃料共享 · 批量确认命令保持逐枚名单形状")


static func _barrage_projection(cost := 3) -> Dictionary:
	return {
		"ok": true,
		"preview": {"target": "T1.01", "cost": cost, "strength": 12.0,
			"initialColumn": 3, "column": 2, "hasSpotter": true, "facility": false,
			"shifts": {"density": -1.0, "terrain": -1.0}},
		"facility": false,
		"columns": ["1 or less", "2", "3-4", "5-7", "8-11"],
		"shifts": [{"label": "密度", "value": "-1"}, {"label": "地形", "value": "-1"}],
		"reChoices": [{"unitId": "b1",
			"entries": [{"id": "1", "label": "1"}, {"id": "2", "label": "2"}], "chosen": "2"}],
		"shellOptions": [
			{"id": "0", "count": 0, "label": "缓存×0", "remaining": cost,
				"sources": [
					{"id": "d1", "hex": "D1.01", "tokens": 5, "subject": "站点甲"},
					{"id": "d2", "hex": "D1.02", "tokens": 4, "subject": "站点乙"},
					{"id": "d3", "hex": "D1.01", "tokens": 6, "subject": "站点丙"},
				]},
			{"id": "1", "count": 1, "label": "缓存×1", "remaining": maxi(0, cost - 2),
				"sources": [
					{"id": "d1", "hex": "D1.01", "tokens": 5, "subject": "站点甲"},
					{"id": "d2", "hex": "D1.02", "tokens": 4, "subject": "站点乙"},
				]},
		],
		"baseText": "", "portDamageText": "",
	}


static func _barrage_flow(expect: Callable, compare: Callable) -> void:
	# 一、选子与清单同步：未宣布时选/取消一枚炮实时改名单；取消整次不付款。
	var model := BarrageUI.create({
		"batteries": [{"id": "b1", "name": "炮一", "hex": "F1.01"},
			{"id": "b2", "name": "炮二", "hex": "F1.02"}],
		"selected": ["b1"],
		"targetKinds": ["combat-units", "airbase"],
		"options": {"deferLosses": true},
	})
	var start: Dictionary = BarrageUI.summary(model)
	expect.call(str(start.stage) == "select" and start.selected == ["b1"]
		and int(start.selectedCount) == 1
		and str((start.selectedBatteries as Array)[0].name) == "炮一"
		and bool(start.canDeclare) and not bool(start.canFire)
		and str(start.blocked) == "no-target",
		"炮击共享 · 未宣布时列出已选清单且尚未可开火")
	var off: Dictionary = BarrageUI.toggle_unit(model, "b1")
	var empty_summary: Dictionary = BarrageUI.summary(model)
	expect.call(bool(off.ok) and str(off.action) == "deselect" and off.selected == []
		and not bool(empty_summary.canDeclare) and str(empty_summary.blocked) == "no-unit",
		"炮击共享 · 取消一枚炮清单同步清空")
	var on: Dictionary = BarrageUI.toggle_unit(model, "b1")
	var add: Dictionary = BarrageUI.toggle_unit(model, "b2")
	expect.call(bool(on.ok) and str(on.action) == "select"
		and bool(add.ok) and add.selected == ["b1", "b2"]
		and int(BarrageUI.summary(model).selectedCount) == 2,
		"炮击共享 · 再选两枚炮清单同步增加")
	var outside: Dictionary = BarrageUI.toggle_unit(model, "b9")
	expect.call(not bool(outside.ok) and str(outside.errorCode) == "barrage:unit"
		and BarrageUI.selected_ids(model) == ["b1", "b2"],
		"炮击共享 · 候选外单位不能进清单")
	var synced: Dictionary = BarrageUI.set_selection(model, ["b2", "b1", "b2", "b9"])
	expect.call(bool(synced.ok) and bool(synced.changed)
		and synced.selected == ["b2", "b1"] and BarrageUI.selected_ids(model) == ["b2", "b1"],
		"炮击共享 · 同步名单剔除重复与候选外 id")
	var kind_swap: Dictionary = BarrageUI.set_target_kind(model, "airbase")
	expect.call(bool(kind_swap.ok) and bool(kind_swap.changed)
		and BarrageUI.target_kind_of(model) == "airbase", "炮击共享 · 宣布前可切整体目标类别")
	var kind_bad: Dictionary = BarrageUI.set_target_kind(model, "port")
	expect.call(not bool(kind_bad.ok) and str(kind_bad.errorCode) == "barrage:target-kind"
		and BarrageUI.target_kind_of(model) == "airbase", "炮击共享 · 作品未注入的目标类别被拒")
	BarrageUI.set_target_kind(model, "combat-units")
	# 二、宣布：预览失败不宣布；成功则同窗进入付款并锁定目标/参炸单位（过期配置不能改写目标）。
	var failed_declare: Dictionary = BarrageUI.declare_target(model, "T2.02",
		{"ok": false, "errorCode": "smolensk:barrage-hex", "message": "本阶段该格已轰炸"})
	expect.call(not bool(failed_declare.ok) and str(failed_declare.errorCode) == "barrage:preview"
		and str(failed_declare.message).contains("已轰炸")
		and not BarrageUI.is_declared(model) and BarrageUI.target_of(model) == "",
		"炮击共享 · 预览被运行时拒绝时保持未宣布且记录原因")
	var declared: Dictionary = BarrageUI.declare_target(model, "T1.01", _barrage_projection())
	expect.call(bool(declared.ok) and bool(declared.declared)
		and BarrageUI.is_declared(model) and BarrageUI.target_of(model) == "T1.01"
		and str(BarrageUI.stage_of(model)) == "pay" and int(declared.remaining) == 3
		and BarrageUI.selected_source(model) == "",
		"炮击共享 · 宣布后同窗进入付款且目标锁定")
	var locked_toggle: Dictionary = BarrageUI.toggle_unit(model, "b2")
	var locked_kind: Dictionary = BarrageUI.set_target_kind(model, "airbase")
	var locked_declare: Dictionary = BarrageUI.declare_target(model, "T2.02", _barrage_projection())
	expect.call(not bool(locked_toggle.ok) and str(locked_toggle.errorCode) == "barrage:declared"
		and not bool(locked_kind.ok) and str(locked_kind.errorCode) == "barrage:declared"
		and not bool(locked_declare.ok) and str(locked_declare.errorCode) == "barrage:declared"
		and BarrageUI.selected_ids(model) == ["b2", "b1"]
		and BarrageUI.target_kind_of(model) == "combat-units"
		and BarrageUI.target_of(model) == "T1.01",
		"炮击共享 · 宣布后改写参炸单位/类别/目标均被拒")
	# 三、地图点击只服务选来源；点其它目标格不改写已宣布目标；同格多源可区分。
	var other_click: Dictionary = BarrageUI.click_hex(model, "T2.02")
	expect.call(bool(other_click.consumed) and bool(other_click.changed) == false
		and str(other_click.target) == "T1.01"
		and BarrageUI.target_of(model) == "T1.01"
		and str(other_click.notice).contains("目标已锁定"),
		"炮击共享 · 宣布后点其它目标格只提示锁定而不改写目标")
	var rows: Array = BarrageUI.sources(model)
	expect.call(rows.size() == 3 and str(rows[0].hex) == "D1.01" and str(rows[2].hex) == "D1.01"
		and str(rows[0].label) != str(rows[2].label)
		and str(rows[0].label).contains("#") and str(rows[2].label).contains("#"),
		"炮击共享 · 来源清单区分同格多站")
	var same_hex: Dictionary = BarrageUI.click_hex(model, "D1.01")
	expect.call(bool(same_hex.consumed) and str(same_hex.action) == "choose"
		and str(same_hex.reason) == "multiple"
		and str(same_hex.notice).contains("2 个来源")
		and BarrageUI.selected_source(model) == "" and str(same_hex.target) == "T1.01",
		"炮击共享 · 点同格多源不默认取第一条")
	var pick_second: Dictionary = BarrageUI.select_source(model, "d3")
	expect.call(bool(pick_second.ok) and bool(pick_second.changed)
		and BarrageUI.selected_source(model) == "d3"
		and str(BarrageUI.summary(model).sourceChosen) == "d3",
		"炮击共享 · 清单可精确选定同格第二份来源")
	var pick_bad: Dictionary = BarrageUI.select_source(model, "d9")
	expect.call(not bool(pick_bad.ok) and str(pick_bad.errorCode) == "barrage:source"
		and BarrageUI.selected_source(model) == "d3", "炮击共享 · 清单外来源被拒且不改选择")
	var pick_map: Dictionary = BarrageUI.click_hex(model, "D1.02")
	expect.call(bool(pick_map.consumed) and str(pick_map.action) == "select"
		and BarrageUI.selected_source(model) == "d2"
		and bool((BarrageUI.map_marks(model) as Dictionary).get("D1.02", false))
		and not bool((BarrageUI.map_marks(model) as Dictionary).get("D1.01", true)),
		"炮击共享 · 点地图单站格切换来源并同步高亮")
	# 四、弹药缓存改档同步余额与来源；先付后选/免费档可开火；改 RE 后过期配置锁定。
	var shells_one: Dictionary = BarrageUI.set_shells(model, "1")
	expect.call(bool(shells_one.ok) and int(shells_one.remaining) == 1
		and int(shells_one.shells) == 1 and BarrageUI.selected_source(model) == "d2"
		and int(BarrageUI.shells_of(model)) == 1,
		"炮击共享 · 改弹药缓存档同步余额并尽量保留合法来源")
	var shell_bad: Dictionary = BarrageUI.set_shells(model, "9")
	expect.call(not bool(shell_bad.ok) and str(shell_bad.errorCode) == "barrage:shell",
		"炮击共享 · 未注入的缓存档被拒")
	var re_choice: Dictionary = BarrageUI.set_re(model, "b1", "1")
	expect.call(bool(re_choice.ok) and bool(re_choice.changed)
		and bool(BarrageUI.summary(model).needsRefresh)
		and not bool(BarrageUI.fire_order(model).ok),
		"炮击共享 · 改发射 RE 后进入待刷新状态且不能直接开火")
	var refresh_bad: Dictionary = BarrageUI.refresh_projection(model,
		{"ok": false, "errorCode": "smolensk:barrage-hex", "message": "本阶段该格已轰炸"})
	expect.call(not bool(refresh_bad.ok) and str(refresh_bad.errorCode) == "barrage:stale"
		and BarrageUI.target_of(model) == "T1.01" and bool(BarrageUI.summary(model).stale)
		and str(BarrageUI.click_hex(model, "T2.02").get("action", "")) == "locked"
		and BarrageUI.target_of(model) == "T1.01",
		"炮击共享 · 过期选择只标失效且仍不能改写目标")
	var refresh_ok: Dictionary = BarrageUI.refresh_projection(model, _barrage_projection())
	expect.call(bool(refresh_ok.ok) and not bool(BarrageUI.summary(model).stale)
		and BarrageUI.target_of(model) == "T1.01"
		and str(BarrageUI.summary(model).reChoices[0].chosen) == "1"
		and str(BarrageUI.summary(model).blocked) == "no-selection",
		"炮击共享 · 重新投影恢复合法状态且目标不因失效改写")
	BarrageUI.select_source(model, "d2")
	var free_shells: Dictionary = BarrageUI.set_shells(model, "1")
	BarrageUI.select_source(model, "d2")
	BarrageUI.refresh_projection(model, {
		"ok": true, "preview": {"cost": 2, "strength": 12.0, "initialColumn": 3, "column": 2,
			"hasSpotter": true},
		"facility": false, "columns": ["1", "2", "3"], "shifts": [],
		"reChoices": [{"unitId": "b1", "entries": [{"id": "1", "label": "1"}, {"id": "2", "label": "2"}],
			"chosen": "1"}],
		"shellOptions": [
			{"id": "0", "count": 0, "label": "缓存×0", "remaining": 2,
				"sources": [{"id": "d2", "hex": "D1.02", "tokens": 4, "subject": "站点乙"}]},
			{"id": "1", "count": 1, "label": "缓存×1", "remaining": 0, "sources": []},
		],
		"baseText": "", "portDamageText": "",
	})
	var free_pick: Dictionary = BarrageUI.set_shells(model, "1")
	expect.call(bool(free_pick.ok) and int(free_pick.remaining) == 0
		and BarrageUI.selected_source(model) == ""
		and bool(BarrageUI.summary(model).canFire)
		and BarrageUI.map_marks(model).is_empty(),
		"炮击共享 · 弹药缓存覆盖全额后无需来源也可开火")
	var free_click: Dictionary = BarrageUI.click_hex(model, "T2.02")
	expect.call(bool(free_click.consumed) and str(free_click.action) == "locked"
		and BarrageUI.target_of(model) == "T1.01", "炮击共享 · 免费档仍锁定已宣布目标")
	var order: Dictionary = BarrageUI.fire_order(model)
	var cmd: Dictionary = order.command if order.get("command") is Dictionary else {}
	var cmd_opts: Dictionary = cmd.get("options", {}) if cmd.get("options") is Dictionary else {}
	var bats: Array = cmd_opts.get("batteries", []) if cmd_opts.get("batteries") is Array else []
	expect.call(bool(order.ok) and str(order.source) == ""
		and cmd.type == "artillery-barrage" and cmd.units == ["b2", "b1"]
		and str(cmd.target) == "T1.01" and str(cmd.source) == ""
		and str(cmd_opts.get("targetKind", "")) == "combat-units"
		and int(cmd_opts.get("shells", 0)) == 1 and bool(cmd_opts.get("deferLosses", false))
		and bats.size() == 1 and str(bats[0].id) == "b1" and int(bats[0].firingRe) == 1,
		"炮击共享 · 开火命令带锁定目标/参炸单位/弹药/RE 与透传选项")
	var double_fire: Dictionary = BarrageUI.fire_order(model)
	expect.call(not bool(double_fire.ok) and str(double_fire.errorCode) == "barrage:done"
		and not double_fire.has("command"),
		"炮击共享 · 合法确认只产出一次开火命令")
	BarrageUI.reopen(model)
	var again: Dictionary = BarrageUI.fire_order(model)
	expect.call(bool(again.ok) and str(again.command.target) == "T1.01",
		"炮击共享 · 运行时拒绝后可回滚再确认一次")
	# 五、取消整次选择：不付款、不产命令，清空名单与目标。
	var cancel_model := BarrageUI.create({
		"batteries": [{"id": "b1", "name": "炮一"}], "selected": ["b1"],
		"targetKinds": ["combat-units"], "options": {"deferLosses": true},
	})
	var cancelled: Dictionary = BarrageUI.cancel(cancel_model)
	expect.call(bool(cancelled.ok) and bool(cancelled.cancelled)
		and not bool(cancelled.charged) and cancelled.command == null
		and BarrageUI.selected_ids(cancel_model) == []
		and BarrageUI.is_closed(cancel_model)
		and not bool(BarrageUI.declare_target(cancel_model, "T1.01", _barrage_projection()).ok),
		"炮击共享 · 取消整次选择不付款不产命令并关闭窗口")
	var no_src_model := BarrageUI.create({
		"batteries": [{"id": "b1", "name": "炮一"}], "selected": ["b1"],
		"targetKinds": ["combat-units"], "options": {"deferLosses": true},
	})
	var no_src_proj := _barrage_projection()
	no_src_proj["shellOptions"] = [{"id": "0", "count": 0, "label": "缓存×0",
		"remaining": 3, "sources": []}]
	BarrageUI.declare_target(no_src_model, "T1.01", no_src_proj)
	expect.call(str(BarrageUI.summary(no_src_model).blocked) == "no-source"
		and not bool(BarrageUI.fire_order(no_src_model).ok)
		and BarrageUI.map_marks(no_src_model).is_empty(),
		"炮击共享 · 无合法来源标注阻挡且不可开火")
	# 六、设施目标：无横移、投影直出基地说明；开火命令带 airbase 类别。
	var facility_model := BarrageUI.create({
		"batteries": [{"id": "b1", "name": "炮一"}], "selected": ["b1"],
		"targetKinds": ["combat-units", "airbase"], "options": {"deferLosses": true},
	})
	BarrageUI.set_target_kind(facility_model, "airbase")
	var facility_proj := {
		"ok": true, "preview": {"cost": 2, "strength": 20.0, "initialColumn": 4, "column": 4,
			"hasSpotter": false, "facility": true},
		"facility": true, "columns": ["1", "2", "3"], "shifts": [],
		"reChoices": [],
		"shellOptions": [{"id": "0", "count": 0, "label": "缓存×0", "remaining": 2,
			"sources": [{"id": "d1", "hex": "D1.01", "tokens": 5, "subject": "站点甲"}]}],
		"baseText": "2 级", "portDamageText": "",
	}
	BarrageUI.declare_target(facility_model, "T3.03", facility_proj)
	BarrageUI.select_source(facility_model, "d1")
	var facility_summary: Dictionary = BarrageUI.summary(facility_model)
	var facility_pay_model: Dictionary = BarrageUI.pay_model(facility_model)
	var facility_order: Dictionary = BarrageUI.fire_order(facility_model)
	var fc: Dictionary = facility_order.command if facility_order.get("command") is Dictionary else {}
	var fopts: Dictionary = fc.get("options", {}) if fc.get("options") is Dictionary else {}
	expect.call(str(facility_summary.targetKind) == "airbase"
		and str(facility_summary.projection.get("baseText", "")) == "2 级"
		and bool(facility_pay_model.facility) and str(facility_pay_model.baseText) == "2 级"
		and str(facility_pay_model.kindLabel) == "机场"
		and bool(facility_order.ok) and str(fopts.get("targetKind", "")) == "airbase",
		"炮击共享 · 设施目标只显示基地/设施信息且命令带设施类别")
	# 七、目标方选损：候选来自投影；未分满不可提交；足额只结算一次；等待方不可代答。
	var loss_proj := {"pairKey": "T1.01:soviet:2:1", "target": "T1.01", "side": "soviet",
		"enemy": "soviet", "required": 2, "available": 3, "code": "1", "dg": true,
		"units": [{"id": "e1", "name": "敌甲", "hex": "T1.01", "steps": 1},
			{"id": "e2", "name": "敌乙", "hex": "T1.01", "steps": 2}]}
	var loss := BarrageUI.create_loss(loss_proj)
	var loss_start: Dictionary = BarrageUI.loss_summary(loss)
	expect.call(int(loss_start.required) == 2 and int(loss_start.available) == 3
		and str(loss_start.side) == "soviet" and int(loss_start.used) == 0
		and not bool(loss_start.canConfirm), "炮击共享 · 选损按目标方投影建立候选")
	var early_loss: Dictionary = BarrageUI.loss_confirm(loss)
	expect.call(not bool(early_loss.ok) and str(early_loss.errorCode) == "barrage:loss-incomplete",
		"炮击共享 · 步损选不足不可提交")
	var bad_unit: Dictionary = BarrageUI.loss_add(loss, "e9")
	expect.call(not bool(bad_unit.ok) and str(bad_unit.errorCode) == "barrage:unit",
		"炮击共享 · 候选外单位不能分损")
	var over_max: Dictionary = BarrageUI.loss_add(loss, "e1")
	BarrageUI.loss_add(loss, "e1")
	expect.call(bool(over_max.ok) and not bool(BarrageUI.loss_add(loss, "e1").ok)
		and int(BarrageUI.loss_summary(loss).alloc.get("e1", 0)) == 1,
		"炮击共享 · 不能超过该单位可用步数")
	BarrageUI.loss_clear(loss)
	BarrageUI.loss_add(loss, "e1")
	BarrageUI.loss_add(loss, "e2")
	var ready_loss: Dictionary = BarrageUI.loss_summary(loss)
	expect.call(bool(ready_loss.canConfirm) and int(ready_loss.used) == 2
		and str(ready_loss.summary).contains("敌甲 −1") and str(ready_loss.summary).contains("敌乙 −1"),
		"炮击共享 · 分满后显示进度与摘要")
	var loss_cmd_res: Dictionary = BarrageUI.loss_confirm(loss)
	expect.call(bool(loss_cmd_res.ok)
		and loss_cmd_res.command == {"type": "barrage-allocate",
			"losses": [{"unitId": "e1", "steps": 1}, {"unitId": "e2", "steps": 1}],
			"side": "soviet"}
		and str(loss_cmd_res.side) == "soviet",
		"炮击共享 · 可损确认生成目标方侧别的分配命令")
	var loss_twice: Dictionary = BarrageUI.loss_confirm(loss)
	expect.call(not bool(loss_twice.ok) and str(loss_twice.errorCode) == "barrage:done"
		and not loss_twice.has("command"), "炮击共享 · 合法确认只结算一次")
	var waiting_loss := BarrageUI.create_loss(loss_proj, {"waiting": true,
		"waitingText": "等待目标方分配损失"})
	var wait_summary: Dictionary = BarrageUI.loss_summary(waiting_loss)
	var wait_cmd: Dictionary = BarrageUI.loss_confirm(waiting_loss)
	var wait_add: Dictionary = BarrageUI.loss_add(waiting_loss, "e1")
	expect.call(bool(wait_summary.waiting) and not bool(wait_summary.canConfirm)
		and not bool(wait_cmd.ok) and str(wait_cmd.errorCode) == "barrage:waiting"
		and not bool(wait_add.ok) and str(wait_add.errorCode) == "barrage:waiting",
		"炮击共享 · 等待方只看等待状态不可代答")
	var loss_model: Dictionary = BarrageUI.loss_model(waiting_loss)
	expect.call(str(loss_model.stage) == "loss" and str(loss_model.title) == "炮击损失"
		and int(loss_model.loss.required) == 2 and bool(loss_model.loss.waiting)
		and str(loss_model.loss.side) == "soviet" and str(loss_model.loss.sideLabel) == "苏军",
		"炮击共享 · 选损渲染模型带目标方侧别与等待状态")
	BarrageUI.loss_reopen(loss)
	var loss_again: Dictionary = BarrageUI.loss_confirm(loss)
	expect.call(bool(loss_again.ok), "炮击共享 · 选损运行时拒绝后可回滚再确认")
	# 八、金额封顶：投影 required 超过可用步数时按可用步数封顶。
	var capped := BarrageUI.create_loss({"target": "T1.01", "side": "axis", "required": 9,
		"units": [{"id": "u1", "steps": 1}, {"id": "u1", "steps": 3}]})
	expect.call(int(BarrageUI.loss_summary(capped).required) == 1
		and int(BarrageUI.loss_summary(capped).available) == 1
		and (BarrageUI.loss_summary(capped).units as Array).size() == 1,
		"炮击共享 · 选损候选去重且所需步数按可用步数封顶")


static func _boundary(expect: Callable) -> void:
	for name: String in FLOW_FILES:
		var text := FileAccess.get_file_as_string("res://scripts/view/series_ui/" + name)
		expect.call(text != "", "四题共享 · 文件存在 " + name)
		expect.call(not text.contains("res://works/"), "四题共享 · 不引用作品层 " + name)
		expect.call(not text.contains("scripts/session"), "四题共享 · 不引用会话外壳 " + name)
		expect.call(not text.contains("state.") or not text.contains("state[") or not text.contains("= patch"),
			"四题共享 · 不写权威状态 " + name)
