extends RefCounted

## 通规集 UI 共享层夹具测试：不加载任何作品数据、作品运行时或作品贴图。
## 证明 scripts/view/series_ui 可以脱离斯摩棱斯克独立构建壳、棋子格、标签条与右键菜单。

const Theme32 := preload("res://scripts/view/series_ui/series_theme.gd")
const Shell := preload("res://scripts/view/series_ui/series_shell.gd")
const ActionUI := preload("res://scripts/view/series_ui/series_action_ui.gd")
const BarrageUI := preload("res://scripts/view/series_ui/series_barrage_ui.gd")
const SERIES_FILES := ["series_theme.gd", "series_icon.gd", "series_shell.gd", "series_action_ui.gd",
	"series_barrage_ui.gd", "series_match_host.gd", "series_move_ui.gd", "series_setup_ui.gd",
	"series_combat_ui.gd", "series_advance_ui.gd", "series_retreat_ui.gd",
	"series_reinforcement_ui.gd", "series_payment_ui.gd", "series_save_ui.gd",
	"series_air_ui.gd", "series_rail_ui.gd", "series_help_ui.gd", "series_hotkeys.gd",
	"series_supply_ui.gd", "series_fuel_ui.gd", "series_window.gd"]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	_tokens(expect, compare)
	_shell_default(expect, compare)
	_shell_custom(expect, compare)
	_shell_drawer(expect, compare)
	_shell_tray(expect, compare)
	_shell_menu(expect, compare)
	_action_ui(expect, compare)
	_shared_parts(expect, compare)
	_supply_ui(expect, compare)
	_barrage_ui(expect, compare)
	_context(expect, compare)
	_shared_boundary(expect, compare)


static func _tokens(expect: Callable, compare: Callable) -> void:
	compare.call(Theme32.TOP_HEIGHT, 44, "top band 44")
	compare.call(Theme32.FOOT_HEIGHT, 22, "footer 22")
	compare.call(Theme32.SHEET_WIDTH, 320, "sheet 320")
	compare.call(Theme32.FLOAT_WIDTH, 430, "float 430")
	compare.call(Theme32.TRAY_SIZE, 52, "tray tile 52")
	expect.call(Theme32.BACK != Theme32.PANEL and Theme32.PANEL != Theme32.RAISED, "冷灰阶有层次")
	var style: StyleBoxFlat = Theme32.box(Theme32.PANEL, Theme32.EDGE, 8, 3)
	expect.call(style.bg_color == Theme32.PANEL and style.border_color == Theme32.EDGE, "box 写入填充与描边")
	compare.call(style.content_margin_left, 8.0, "box 水平内边距")
	expect.call(style.border_width_top == 1, "box 单格描边")
	var theme: Theme = Theme32.create_theme(null)
	compare.call(theme.default_font_size, 12, "主题默认字号")
	compare.call(theme.get_color("font_color", "Button"), Theme32.TEXT, "按钮字色")
	var label: Label = Theme32.label("12", Theme32.TITLE, 13)
	expect.call(label.text == "12" and label.get_theme_color("font_color") == Theme32.TITLE, "标签令牌")
	compare.call(label.get_theme_font_size("font_size"), 13, "标签字号")
	var fired: Array = []
	var button: Button = Theme32.button("开火", func() -> void: fired.append("fire"), true)
	compare.call(button.custom_minimum_size.y, 30.0, "按钮高度 30")
	button.pressed.emit()
	compare.call(fired, ["fire"], "按钮回调")
	var icon = Theme32.icon("advance", "推进", func() -> void: fired.append("go"), Theme32.TITLE, true)
	expect.call(icon.get_script() == Theme32.BandButton and icon.glyph == "advance", "顶栏图标使用通规矢量按钮")
	expect.call(icon.custom_minimum_size.is_equal_approx(Vector2(46, 44)), "推进钉热区")
	icon.pressed.emit()
	compare.call(fired, ["fire", "go"], "顶栏图标回调")
	compare.call(Theme32.divider(22).custom_minimum_size.y, 22.0, "分隔线高度")
	var margin: MarginContainer = Theme32.margin(9, 6, 8)
	compare.call(margin.get_theme_constant("margin_left"), 9, "边距盒左")
	compare.call(margin.get_theme_constant("margin_bottom"), 8, "边距盒下")


static func _shell_default(expect: Callable, compare: Callable) -> void:
	var shell := Shell.new()
	var map := Control.new()
	shell.build(map)
	var sides: Array = Shell.default_sides()
	compare.call(sides.size(), 2, "默认双方")
	compare.call(str(sides[0].id), "axis", "默认第一方")
	compare.call(str(sides[1].label), "苏军", "默认第二方标签")
	expect.call(shell._side_buttons.has("axis") and shell._side_buttons.has("soviet"), "默认双方盒组按钮")
	for side: String in ["axis", "soviet"]:
		for prefix: String in ["dead-", "air-", "offmap-"]:
			expect.call(shell._inspector_buttons.has(prefix + side), "默认盒组入口 " + prefix + side)
	expect.call(shell.advance != null and shell.drawer != null and shell.workspace != null, "壳骨架完整")
	expect.call(shell.workspace.get_child_count() >= 4, "地图视口容纳浮层")
	expect.call(map.get_parent() == shell.workspace, "地图挂入视口")
	shell.set_band_side("axis")
	var axis_on := true
	for item: Button in shell._side_buttons["axis"]:
		axis_on = axis_on and item.visible
	var soviet_off := true
	for item: Button in shell._side_buttons["soviet"]:
		soviet_off = soviet_off and not item.visible
	expect.call(axis_on and soviet_off, "set_band_side 只显示所选一方盒组")
	shell.set_band_side("")
	var hidden := true
	for key: String in shell._side_buttons:
		for item: Button in shell._side_buttons[key]:
			hidden = hidden and not item.visible
	expect.call(hidden, "set_band_side 空串收起全部盒组")
	var fired: Array = []
	shell.requested.connect(func(action: String) -> void: fired.append(action))
	shell._inspector_buttons["track"].pressed.emit()
	shell.advance.pressed.emit()
	shell._inspector_buttons["settings"].pressed.emit()
	compare.call(fired, ["track", "advance", "settings"], "顶栏按钮回传 action")
	shell.set_undo_available(true)
	expect.call(not shell._inspector_buttons["undo"].disabled, "撤回可用")
	shell.set_undo_available(false)
	expect.call(shell._inspector_buttons["undo"].disabled, "撤回禁用")
	shell.set_advance_visible(false)
	expect.call(not shell.advance.visible, "推进钉可隐藏")
	shell.update_footer("6/22", "轴心 · 移动", "原因", "12/40", "推进", true)
	expect.call(shell.advance.disabled and shell.advance.tooltip_text == "推进", "底行推进锁定")
	shell.update_hex("B2", "轴心", 3, 2)
	expect.call(shell._hex.visible and shell._hex_stack.text == "3" and shell._hex_fort.text == "2", "格信息盒")
	shell.update_hex("", "", 0, 0)
	expect.call(not shell._hex.visible, "空格隐藏信息盒")
	shell.free()


static func _shell_custom(expect: Callable, compare: Callable) -> void:
	var shell := Shell.new()
	var calls: Array = []
	var factory := func(piece: Dictionary, definition: Dictionary, selected: bool) -> Control:
		calls.append([str(piece.get("id", "")), str(definition.get("id", "")), selected])
		var stub := Button.new()
		stub.name = "Stub"
		stub.text = str(piece.get("name", ""))
		return stub
	shell.build(Control.new(), {
		"sides": [{"id": "north", "label": "北军", "color": Color("#88aadd")}],
		"backLabel": "返回",
		"tileFactory": factory,
		"band": [
			{"kind": "advance"},
			{"kind": "back", "label": "返回"},
			{"kind": "side", "id": "north", "color": Color("#88aadd"),
				"buttons": [{"glyph": "dead", "label": "北军死亡堆", "action": "dead-north"}]},
			{"kind": "icon", "glyph": "table", "label": "检视", "action": "probe"},
			{"kind": "undo"},
			{"kind": "spacer"},
			{"kind": "settings"},
		],
	})
	expect.call(shell._side_buttons.has("north") and not shell._side_buttons.has("axis"), "自定义方只有自己的盒组")
	expect.call(shell._inspector_buttons.has("dead-north"), "自定义盒组按钮生成")
	expect.call(shell._inspector_buttons.has("probe"), "自定义图标入口")
	expect.call(not shell._inspector_buttons.has("track") and not shell._inspector_buttons.has("status"), "未声明的图标不出现")
	expect.call(shell._menu_box != null, "菜单层级已建")
	shell.update_tray([
		{"id": "n1", "name": "北军第 1 团", "definitionId": "d1"},
		{"id": "n2", "name": "北军第 2 团", "definitionId": "d1"},
	], {"d1": {"id": "def-1"}}, "n1", false)
	compare.call(calls.size(), 2, "自定义工厂接管堆叠条棋子格")
	compare.call(calls[0], ["n1", "def-1", true], "自定义工厂收到选中态")
	compare.call(calls[1], ["n2", "def-1", false], "自定义工厂收到未选态")
	expect.call(shell._tray.visible, "有棋子时显示堆叠条")
	compare.call(shell._tray_row.get_child_count(), 2, "堆叠条棋子数")
	var tile: Control = shell._tray_row.get_child(0)
	expect.call(tile.custom_minimum_size.is_equal_approx(Vector2(52, 52)), "堆叠条 52×52")
	compare.call(tile.tooltip_text, "北军第 1 团", "棋子格提示")
	var picked: Array = []
	shell.stack_picked.connect(func(id: String) -> void: picked.append(id))
	(tile as Button).pressed.emit()
	compare.call(picked, ["n1"], "堆叠条棋子格点选")
	shell.free()


static func _shell_drawer(expect: Callable, compare: Callable) -> void:
	var shell := Shell.new()
	shell.build(Control.new())
	shell.workspace.size = Vector2(1200, 700)
	shell.reset_drawer(true, "supply")
	expect.call(shell.drawer.visible and shell.drawer.offset_left == -364.0, "补给抽屉 364 宽")
	shell.reset_drawer(true, "move")
	expect.call(shell.drawer.offset_left == 12.0 and shell.drawer.offset_right == 442.0, "移动浮窗贴左上 430 宽")
	shell.reset_drawer(true, "unit")
	compare.call(shell.drawer.offset_top, 10.0, "单位浮窗贴顶")
	shell.reset_drawer(true, "sheet")
	expect.call(shell.drawer.offset_right == 0.0 and shell.drawer.offset_left == -320.0, "右侧抽屉 320 宽")
	shell.reset_drawer(false, "")
	expect.call(not shell.drawer.visible, "抽屉可收起")
	shell.reset_drawer(true, "sheet")
	shell.title.text = "标题"
	shell.set_steps(["炮兵", "目标", "补给"], 2)
	compare.call(shell.tabs.get_child_count(), 3, "步骤条按真实段数")
	var steps := shell.tabs.get_children()
	expect.call(((steps[2] as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat).border_width_bottom == 2, "当前步高亮")
	expect.call(((steps[0] as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat).border_width_bottom == 1, "非当前步无选中底线")
	shell.note.text = "原因"
	shell.actions.add_child(Theme32.button("开火", Callable()))
	shell.finish_drawer()
	expect.call(shell.tabs.visible and shell.actions.get_parent().visible and shell.drawer_note.visible, "抽屉零件按内容显隐")
	shell.set_drawer_locked(true)
	expect.call(not shell.close_button.visible, "锁定时不出关闭")
	shell.set_drawer_locked(false)
	expect.call(shell.close_button.visible, "解锁后可关闭")
	shell.show_band_selection("track")
	expect.call((shell._inspector_buttons["track"].get_theme_stylebox("normal") as StyleBoxFlat).bg_color == Theme32.SELECTED, "顶栏选中态")
	expect.call((shell._inspector_buttons["status"].get_theme_stylebox("normal") as StyleBoxFlat).bg_color == Theme32.BAR, "顶栏未选态")
	shell.free()


static func _shell_tray(expect: Callable, compare: Callable) -> void:
	var shell := Shell.new()
	shell.build(Control.new())
	shell.update_tray([], {}, "", true)
	expect.call(not shell._tray.visible, "空堆叠隐藏堆叠条")
	shell.update_tray([{"id": "u1", "name": "测试单位甲", "definitionId": "x"}], {}, "u1", true)
	shell.workspace.size = Vector2(1200, 700)
	shell.update_tray([{"id": "u1", "name": "测试单位甲", "definitionId": "x"}], {}, "u1", true)
	expect.call(shell._tray.visible, "默认工厂仍可出棋子格")
	var tile: Control = shell._tray_row.get_child(0)
	expect.call(tile is Button and tile.custom_minimum_size.is_equal_approx(Vector2(52, 52)), "默认棋子格 52×52")
	compare.call(tile.accessibility_name, "测试单位甲", "默认棋子格可访问名")
	var fired: Array = []
	shell.stack_context_requested.connect(func(id: String) -> void: fired.append(id))
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	tile.gui_input.emit(event)
	compare.call(fired, ["u1"], "堆叠条右键回传上下文")
	shell.free()


static func _shell_menu(expect: Callable, compare: Callable) -> void:
	var shell := Shell.new()
	shell.build(Control.new())
	shell.show_gear_menu()
	expect.call(shell.menu_open(), "设置菜单展开")
	var buttons := _buttons(shell._menu_box)
	compare.call(buttons.size(), 3, "默认设置菜单三项")
	var fired: Array = []
	shell.requested.connect(func(action: String) -> void: fired.append(action))
	buttons[0].pressed.emit()
	compare.call(fired, ["view-settings"], "设置菜单回传")
	expect.call(not shell.menu_open(), "点菜单项后收起")
	shell.show_status_menu([{"label": "记录", "action": "record"}, {"label": "禁用", "action": "locked", "disabled": true}])
	expect.call(shell.menu_open(), "战况菜单展开")
	compare.call(shell._menu_panel.offset_left, -180.0, "战况菜单右侧 168+12")
	var rows := _buttons(shell._menu_box)
	compare.call(rows.size(), 2, "战况菜单按钮数")
	expect.call(rows[1].disabled, "禁用项压暗")
	rows[0].pressed.emit()
	compare.call(fired, ["view-settings", "record"], "战况菜单回传")
	shell.show_menu("标题", [{"label": "一", "action": "a"}], 180, 0, 0)
	expect.call(shell.menu_open(), "自定义菜单展开")
	shell.close_menu()
	expect.call(not shell.menu_open(), "close_menu 收起")
	shell.free()


static func _action_ui(expect: Callable, compare: Callable) -> void:
	var shell := Shell.new()
	shell.build(Control.new())
	var ui := ActionUI.new(shell, null, Callable(), null, Callable())
	ui.heading("炮兵", "12.6")
	compare.call(shell.title.text, "炮兵", "标题委托")
	compare.call(shell.tag.text, "12.6", "条款徽标")
	expect.call(shell.title.custom_minimum_size.x > 0.0 and shell.title.custom_minimum_size.x <= 243.0, "标题宽度受上限")
	ui.row("一行说明", Theme32.ALERT)
	compare.call(shell.content.get_child_count(), 1, "文本行")
	expect.call((shell.content.get_child(0) as Label).autowrap_mode == TextServer.AUTOWRAP_WORD_SMART, "文本行换行")
	ui.rule()
	ui.kv("强度", "12")
	var kv_row: HBoxContainer = shell.content.get_child(2)
	compare.call(kv_row.custom_minimum_size.y, 18.0, "键值行高度")
	var value_label: Label = kv_row.get_child(1)
	expect.call(value_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT, "数值右对齐")
	expect.call(value_label.custom_minimum_size.x > 0.0 and value_label.custom_minimum_size.x <= 243.0, "数值宽度受上限")
	var grid: GridContainer = ui.grid()
	compare.call(grid.columns, 7, "棋子阵列 7 列")
	compare.call(grid.get_theme_constant("h_separation"), 3, "阵列列距")
	var fired: Array = []
	var action_button: Button = ui.action("开火", func() -> void: fired.append("fire"), true)
	expect.call(action_button.size_flags_horizontal == Control.SIZE_EXPAND_FILL, "主按钮撑满")
	action_button.pressed.emit()
	compare.call(fired, ["fire"], "主按钮回调")
	var holder := VBoxContainer.new()
	shell.content.add_child(holder)
	var tile: Control = ui.tile(holder, {"id": "u1", "name": "第 1 团"}, {}, false)
	expect.call(tile.custom_minimum_size.is_equal_approx(Vector2(40, 40)), "默认棋子格 40×40")
	compare.call(tile.tooltip_text, "第 1 团", "棋子格提示")
	expect.call(tile is Button and tile.mouse_filter == Control.MOUSE_FILTER_IGNORE, "无动作棋子格不抢点击")
	var picked: Array = []
	var clickable: Control = ui.tile(holder, {"id": "u2", "name": "第 2 团"}, {}, true, func() -> void: picked.append("u2"))
	clickable.pressed.emit()
	compare.call(picked, ["u2"], "有动作棋子格回调")
	var tile_calls: Array = []
	var custom := ActionUI.new(shell, null, func(piece: Dictionary, definition: Dictionary, selected: bool) -> Control:
		tile_calls.append([str(piece.get("id", "")), str(definition.get("id", "")), selected])
		return Button.new())
	var custom_tile: Control = custom.tile(holder, {"id": "u3", "name": "第 3 团"}, {"id": "d3"}, true)
	compare.call(tile_calls, [["u3", "d3", true]], "作品棋子工厂注入")
	expect.call(custom_tile.custom_minimum_size.is_equal_approx(Vector2(40, 40)), "注入棋子格仍守 40×40")
	var chips_picked: Array = []
	var flow: HFlowContainer = ui.chips(holder, [
		{"id": "a", "label": "甲"}, {"id": "b", "label": "乙"}, {"id": "c", "label": "丙"}],
		func(id: String) -> void: chips_picked.append(id), "b")
	compare.call(flow.get_child_count(), 3, "标签条按钮数")
	expect.call(((flow.get_child(1) as Button).get_theme_stylebox("normal") as StyleBoxFlat).bg_color == Color("#262b27"), "当前标签为主样式")
	(flow.get_child(2) as Button).pressed.emit()
	compare.call(chips_picked, ["c"], "标签条点选")
	compare.call(ActionUI.short_name({"name": "第 22 装甲师"}), "第 22 装甲师", "短名保留 ≤10 字")
	compare.call(ActionUI.short_name({"name": "第 22 装甲师第 1 团"}), "第 22 装甲师第…", "短名截断 10 字含省略")
	var strip: HBoxContainer = ui.step_strip(["a", "b", "c"], "b", ["甲", "乙", "丙"])
	compare.call(strip.get_child_count(), 3, "步骤条按步骤数生成")
	expect.call(((strip.get_child(1) as Label).get_theme_stylebox("normal") as StyleBoxFlat).bg_color == Theme32.GLASS, "当前步骤带选中样式")
	expect.call(not (((strip.get_child(0) as Label).get_theme_stylebox("normal")) is StyleBoxFlat)
		or ((strip.get_child(0) as Label).get_theme_stylebox("normal") as StyleBoxFlat).bg_color != Theme32.GLASS, "非当前步骤无选中样式")
	var die_label: Label = ui.dice_value(5, "战果骰")
	compare.call(die_label.text, "5", "骰值大数显示点数")
	compare.call(die_label.tooltip_text, "战果骰", "骰值保留说明")
	var lost_pick: Array = []
	var blocks: HBoxContainer = ui.loss_blocks(4, 1, func(index: int) -> void: lost_pick.append(index))
	compare.call(blocks.get_child_count(), 4, "损失行按总步数画格")
	expect.call((blocks.get_child(0) as Button).disabled, "已损失格不可点")
	(blocks.get_child(2) as Button).pressed.emit()
	compare.call(lost_pick, [2], "点击存活格回传序号")
	var hint: Label = ui.target_hint("选目标格")
	compare.call(hint.text, "选目标格", "目标提示一行")
	var merged_row := ActionUI.consolidation_choice({"kind": "multi-step", "keepId": "k", "removeId": "r",
		"stepsAfter": 3, "overflowLost": 1}, {"r": {"name": "第 14 装甲师"}})
	compare.call(merged_row.label, "并入 第 14 装甲师 → 3 步（溢出 1）", "整编行 · 多步并入文案")
	compare.call(merged_row.command, {"type": "consolidate", "unitId": "k", "removeId": "r"}, "整编行 · 并入命令形状")
	var air_row := ActionUI.consolidation_choice({"kind": "aircraft", "keepId": "p1", "removeId": "p2",
		"stepsAfter": 2}, {"p2": {"name": "Pe.2"}})
	compare.call(air_row.label, "并入 Pe.2 → 2 步", "整编行 · 飞机合并文案")
	var exchange_row := ActionUI.consolidation_choice({"kind": "formation-exchange", "keepId": "k",
		"deadIndex": 2, "replacementName": "Dead 50 Tk", "replacementFormation": "50 Tk Div"}, {})
	compare.call(exchange_row.label, "换 Dead 50 Tk · 50 Tk Div", "整编行 · 编队互换文案")
	compare.call(exchange_row.command, {"type": "consolidate", "unitId": "k", "deadIndex": 2}, "整编行 · 死亡堆命令形状")
	var absorb_row := ActionUI.consolidation_choice({"kind": "independent-into-formation", "keepId": "k",
		"deadIndex": 0, "replacementName": "Ru 48 Tk", "replacementFormation": "48 Tk Div"}, {})
	compare.call(absorb_row.label, "并入编队 48 Tk Div · Ru 48 Tk", "整编行 · 独立并入文案")
	shell.free()


static func _supply_ui(expect: Callable, compare: Callable) -> void:
	compare.call(ActionUI.supply_recovery_label({"name": "第 1 团", "to": "ready", "costT": 2}),
		"第 1 团 · 恢复就绪 · 2T", "补给 UI · 恢复就绪文案")
	compare.call(ActionUI.supply_recovery_label({"id": "u2", "to": "low", "costT": 3}),
		"u2 · 降到不足 · 3T", "补给 UI · 降档文案")
	var traced := ActionUI.supply_status({"unitId": "u1", "status": "inSupply", "level": "ready",
		"sources": ["d1"]})
	compare.call(traced, {"label": "有补给", "tone": "in",
		"command": {"type": "supply-eat", "unitIds": ["u1"], "source": "d1"}}, "补给 UI · 有补给状态行")
	var eat := ActionUI.supply_status({"unitId": "u2", "status": "canEatOffTheMap", "level": "low"})
	compare.call(eat, {"label": "可吃地图 · 储备不足", "tone": "eat",
		"command": {"type": "supply-eat", "unitIds": ["u2"], "source": ""}}, "补给 UI · 可吃地图状态行")
	var out := ActionUI.supply_status({"unitId": "u3", "status": "outOfSupply", "level": "exhausted",
		"sources": []})
	compare.call(out, {"label": "断补 · 储备耗尽", "tone": "out",
		"command": {"type": "supply-eat", "unitIds": ["u3"], "source": ""}}, "补给 UI · 断补状态行")
	compare.call(ActionUI.supply_recovery_command(), {"type": "supply-recover"}, "补给 UI · 恢复命令形状")
	var ids := ["u1", "u2"]
	var eat_cmd := ActionUI.supply_eat_command(ids, "d1")
	compare.call(eat_cmd, {"type": "supply-eat", "unitIds": ["u1", "u2"], "source": "d1"},
		"补给 UI · 吃地图命令形状")
	(eat_cmd.unitIds as Array).append("u9")
	compare.call(ids.size(), 2, "补给 UI · 命令不共享调用方数组")
	var names := {"u1": {"name": "第 1 团"}, "u2": {"name": "第 2 团"}}
	var unpaid := ActionUI.combat_defense_option({"payments": [], "internalUnitIds": []}, names)
	compare.call(unpaid.label, "不付补给", "战斗补给 UI · 不付方案")
	compare.call(unpaid.supplied, false, "战斗补给 UI · 不付无补给")
	var paid := ActionUI.combat_defense_option({"payments": [{"dumpId": "d1", "tokens": 2}],
		"internalUnitIds": []}, names)
	compare.call(paid.label, "盘上补给 · 2T", "战斗补给 UI · 盘上付款方案")
	var internal := ActionUI.combat_defense_option({"payments": [], "internalUnitIds": ["u1"]}, names)
	compare.call(internal.label, "内部库存 · 第 1 团", "战斗补给 UI · 内部库存方案")
	compare.call(internal.supplied, true, "战斗补给 UI · 内部库存算有补给")
	var mixed := ActionUI.combat_defense_option({"payments": [{"dumpId": "d1", "tokens": 1}],
		"internalUnitIds": ["u2"]}, names)
	compare.call(mixed.label, "盘上 1T + 内部 第 2 团", "战斗补给 UI · 混合方案")
	(mixed.payments as Array)[0]["tokens"] = 9
	compare.call(int(((ActionUI.combat_defense_option({"payments": [{"dumpId": "d1", "tokens": 1}],
		"internalUnitIds": ["u2"]}, names)).payments as Array)[0].tokens), 1, "战斗补给 UI · 付款方案深拷贝")


static func _barrage_ui(expect: Callable, compare: Callable) -> void:
	var kinds: Array = BarrageUI.kind_entries()
	compare.call(kinds.size(), 4, "炮击窗口 · 目标类别四项")
	compare.call(BarrageUI.kind_entries(["combat-units", "airbase"]).size(), 2,
		"炮击窗口 · 按作品允许列表裁剪目标类别")
	compare.call(ActionUI.flak_report_suffix({"dice": [3, 4], "drm": 0, "hit": false}),
		" · 防空 骰3+4 DRM+0 未中", "炮击窗口 · 防空骰值摘要按数组逐面格式化")
	compare.call(ActionUI.flak_report_suffix({}), "", "炮击窗口 · 无防空结果不追加摘要")
	compare.call(BarrageUI.kind_label("port"), "港口", "炮击窗口 · 类别译名")
	var alloc := [{"unitId": "u1", "steps": 1}]
	var loss_cmd := BarrageUI.loss_command(alloc, "soviet")
	compare.call(loss_cmd, {"type": "barrage-allocate", "losses": [{"unitId": "u1", "steps": 1}],
		"side": "soviet"}, "炮击窗口 · 损失命令形状")
	(alloc[0] as Dictionary)["steps"] = 3
	compare.call((loss_cmd.losses as Array)[0].steps, 1, "炮击窗口 · 损失命令不共享调用方字典")
	var raw_options := {"targetKind": "combat-units", "batteries": [{"id": "a", "firingRe": 2}]}
	var fire_cmd := BarrageUI.fire_command(["a"], "12.31", "d1", raw_options)
	(raw_options.batteries as Array).clear()
	compare.call((fire_cmd.options.batteries as Array).size(), 1, "炮击窗口 · 开火命令深拷贝选项")
	var shell := Shell.new()
	shell.build(Control.new())
	var picked: Array = []
	var toggled: Array = []
	var kinds_picked: Array = []
	var res_picked: Array = []
	var shells_picked: Array = []
	var sources_picked: Array = []
	var fired_actions: Array = []
	var loss_picked: Array = []
	var tile_fn := func(parent: Control, piece: Dictionary, selected: bool, handler: Callable) -> void:
		if handler.is_valid():
			handler.call()
		toggled.append([str(piece.get("id", "")), selected])
	var ui := ActionUI.new(shell, null, Callable(), null, Callable())
	var window := BarrageUI.new(ui, tile_fn, {
		"toggle": func(id: String) -> void: picked.append(["toggle", id]),
		"kind": func(id: String) -> void: kinds_picked.append(id),
		"cancel": func() -> void: fired_actions.append(["cancel", ""]),
		"re": func(value: String, unit_id: String) -> void: res_picked.append([unit_id, value]),
		"shells": func(value: String) -> void: shells_picked.append(value),
		"source": func(id: String) -> void: sources_picked.append(id),
		"back": func() -> void: fired_actions.append(["back", ""]),
		"fire": func() -> void: fired_actions.append(["fire", ""]),
		"loss-pick": func(id: String) -> void: loss_picked.append(id),
		"loss-clear": func() -> void: fired_actions.append(["clear", ""]),
		"loss-confirm": func() -> void: fired_actions.append(["confirm", ""]),
	})
	window.draw({"stage": "select", "title": "炮兵炮击", "rule": "10.0",
		"batteries": [{"id": "a", "name": "甲"}, {"id": "b", "name": "乙"}],
		"selected": ["a"], "kind": "combat-units", "selectedCount": 1})
	compare.call(shell.title.text, "炮兵炮击", "炮击窗口 · 选择步标题")
	compare.call(shell.tag.text, "10.0", "炮击窗口 · 规则徽标")
	compare.call(toggled, [["a", true], ["b", false]], "炮击窗口 · 选择步画炮兵格并标选中")
	expect.call(picked.has(["toggle", "a"]), "炮击窗口 · 炮兵格回调带单位号")
	var port_button: Button = _find_button(shell.content, "港口")
	expect.call(port_button != null, "炮击窗口 · 类别 chips 渲染四项")
	if port_button != null:
		port_button.pressed.emit()
	compare.call(kinds_picked, ["port"], "炮击窗口 · 切换目标类别回传")
	var cancel_button: Button = _find_button(shell.actions, "取消")
	if cancel_button != null:
		cancel_button.pressed.emit()
	compare.call(fired_actions, [["cancel", ""]], "炮击窗口 · 取消回调")
	_clear_content(shell.content)
	_clear_content(shell.actions)
	window.draw({"stage": "select", "title": "炮兵炮击", "rule": "10.0",
		"batteries": [{"id": "a", "name": "甲"}], "selected": ["a"], "kind": "combat-units",
		"selectedCount": 1, "kinds": ["combat-units", "airbase"]})
	compare.call(_find_button(shell.content, "港口") == null and _find_button(shell.content, "机场") != null,
		true, "炮击窗口 · 模型带 kinds 时仅渲染允许类别")
	_clear_content(shell.content)
	_clear_content(shell.actions)
	var pay := {"stage": "pay", "title": "炮兵炮击", "rule": "10.0",
		"batteries": [{"id": "a", "name": "甲"}, {"id": "b", "name": "乙"}], "target": "12.31",
		"kind": "combat-units", "strength": "20", "columns": ["1", "2", "3"], "initialColumn": 0,
		"column": 1, "cost": "3T", "facility": false, "spotter": false,
		"shifts": [{"label": "密度", "value": "-1"}],
		"reChoices": [{"unitId": "a", "chosen": "2", "entries": [{"id": "1", "label": "1"}, {"id": "2", "label": "2"}]}],
		"shellChoices": {"visible": true, "chosen": "1", "entries": [{"id": "0", "label": "缓存×0"}, {"id": "1", "label": "缓存×1"}]},
		"remaining": 1, "sources": [{"id": "d1", "label": "05.27 · 20T"}, {"id": "d2", "label": "10.29 · 4T"}],
		"sourceChosen": "", "canFire": false}
	window.draw(pay)
	var texts := _all_text(shell.content)
	expect.call(texts.contains("12.31") and texts.contains("20") and texts.contains("1 → 2") and texts.contains("-1"), "炮击窗口 · 付款步投影目标/强度/列位/修正")
	var re_button: Button = _find_button(shell.content, "2")
	expect.call(re_button != null, "炮击窗口 · 独立 RE 选项渲染")
	if re_button != null:
		re_button.pressed.emit()
	compare.call(res_picked, [["a", "2"]], "炮击窗口 · RE 选择回传单位与档位")
	var shell_button: Button = _find_button(shell.content, "缓存×1")
	if shell_button != null:
		shell_button.pressed.emit()
	compare.call(shells_picked, ["1"], "炮击窗口 · 缓存枚数回传")
	var payload_button: Button = _find_button(shell.content, "10.29 · 4T")
	if payload_button != null:
		payload_button.pressed.emit()
	compare.call(sources_picked, ["d2"], "炮击窗口 · 补给来源回传")
	var fire_button: Button = _find_button(shell.actions, "开火")
	expect.call(fire_button != null and fire_button.disabled, "炮击窗口 · 多来源未选时不高亮不错开火")
	pay["sourceChosen"] = "d2"
	pay["canFire"] = true
	_clear_content(shell.content)
	_clear_content(shell.actions)
	window.draw(pay)
	payload_button = _find_button(shell.content, "10.29 · 4T")
	expect.call(payload_button != null and ((payload_button.get_theme_stylebox("normal") as StyleBoxFlat).bg_color == Color("#262b27")), "炮击窗口 · 已选来源高亮一致")
	fire_button = _find_button(shell.actions, "开火")
	expect.call(fire_button != null and not fire_button.disabled, "炮击窗口 · 已选来源可开火")
	if fire_button != null:
		fire_button.pressed.emit()
	expect.call(fired_actions.has(["fire", ""]), "炮击窗口 · 开火回调")
	pay["facility"] = true
	pay["baseText"] = "2 级"
	pay["portDamageText"] = "3"
	_clear_content(shell.content)
	_clear_content(shell.actions)
	window.draw(pay)
	texts = _all_text(shell.content)
	expect.call(texts.contains("基地") and texts.contains("2 级") and texts.contains("港口伤害") and not texts.contains("观察员"), "炮击窗口 · 设施分支只显示基地与港口伤害")
	_clear_content(shell.content)
	_clear_content(shell.actions)
	window.draw({"stage": "loss", "title": "炮击损失", "rule": "10.0a",
		"loss": {"target": "12.31", "required": 2, "waiting": true, "waitingText": "等待目标方分配损失"}})
	texts = _all_text(shell.content)
	expect.call(texts.contains("等待目标方分配损失") and _find_button(shell.actions, "确认损失") == null, "炮击窗口 · 非目标方只看等待")
	_clear_content(shell.content)
	_clear_content(shell.actions)
	window.draw({"stage": "loss", "title": "炮击损失", "rule": "10.0a",
		"loss": {"target": "12.31", "required": 2, "waiting": false, "used": 1, "alloc": {"u1": 1},
			"units": [{"id": "u1", "name": "甲"}, {"id": "u2", "name": "乙"}],
			"summary": "甲 −1", "clearable": true, "canConfirm": false, "side": "soviet"}})
	compare.call(loss_picked, ["u1", "u2"], "炮击窗口 · 损失格回传单位号")
	texts = _all_text(shell.content)
	expect.call(texts.contains("1 / 2") and texts.contains("甲 −1"), "炮击窗口 · 损失进度与摘要")
	var confirm_button: Button = _find_button(shell.actions, "确认损失")
	expect.call(confirm_button != null and confirm_button.disabled, "炮击窗口 · 未分满禁用确认")
	var clear_button: Button = _find_button(shell.actions, "清空")
	if clear_button != null:
		clear_button.pressed.emit()
	if confirm_button != null:
		confirm_button.pressed.emit()
	compare.call(fired_actions, [["cancel", ""], ["fire", ""], ["clear", ""], ["confirm", ""]], "炮击窗口 · 清空与确认回调")
	pay["facility"] = false
	_clear_content(shell.content)
	_clear_content(shell.actions)
	window.draw(pay)
	var back_button: Button = _find_button(shell.actions, "返回")
	if back_button != null:
		back_button.pressed.emit()
	expect.call(fired_actions.has(["back", ""]), "炮击窗口 · 返回回调")
	shell.free()


static func _context(expect: Callable, compare: Callable) -> void:
	expect.call(ActionUI.context_size(3).is_equal_approx(Vector2(172, 105)), "菜单估算 172 宽与 29 行距")
	expect.call(ActionUI.context_position(Vector2(100, 100), 3, Vector2(1280, 720)).is_equal_approx(Vector2(112, 110)), "菜单贴锚点右下方")
	expect.call(ActionUI.context_position(Vector2(1270, 10), 3, Vector2(1280, 720)).is_equal_approx(Vector2(1102, 48)), "菜单靠右靠上时限幅")
	expect.call(ActionUI.context_position(Vector2(-50, -50), 1, Vector2(1280, 720)).is_equal_approx(Vector2(4, 48)), "菜单不越出左上安全区")
	var items: Array = [
		{"label": "选择 第 1 团", "action": "select"},
		{"label": "不可用项", "action": "locked", "disabled": true},
		{"label": "查看", "action": "inspect"},
	]
	var menu: PanelContainer = ActionUI.context_menu(items, Vector2(100, 100), Vector2(1280, 720))
	expect.call(menu.custom_minimum_size.x == 168.0, "右键菜单 168 宽")
	expect.call(menu.position.is_equal_approx(Vector2(112, 110)), "右键菜单定位")
	var box: VBoxContainer = menu.get_child(0)
	compare.call(box.get_child_count(), 3, "右键菜单项数")
	var rows := _buttons(box)
	expect.call(rows[0].alignment == HORIZONTAL_ALIGNMENT_LEFT and rows[0].custom_minimum_size.y == 27.0, "菜单项左对齐 27 高")
	expect.call(rows[1].disabled, "菜单禁用项")
	var got: Array = []
	menu.connect("picked", func(action: String, item: Dictionary) -> void: got.append([action, str(item.get("label", ""))]))
	rows[0].pressed.emit()
	rows[2].pressed.emit()
	compare.call(got, [["select", "选择 第 1 团"], ["inspect", "查看"]], "菜单项回传动作与条目")
	menu.free()
	var shell := Shell.new()
	shell.build(Control.new())
	var root := Control.new()
	root.size = Vector2(800, 600)
	var anchor_calls: Array = []
	var ui := ActionUI.new(shell, null, Callable(), root, func(hex: String) -> Vector2:
		anchor_calls.append(hex)
		return Vector2(200, 150))
	var panel: PanelContainer = ui.show_context([{"label": "查看", "action": "view"}], "B2")
	compare.call(anchor_calls, ["B2"], "落点回调收到格号")
	expect.call(panel.position.is_equal_approx(ActionUI.context_position(Vector2(200, 150), 1, Vector2(800, 600))), "弹窗按落点定位")
	expect.call(panel.get_parent() == root and panel.get_index() == root.get_child_count() - 1, "弹窗挂最前")
	panel.free()
	anchor_calls.clear()
	var centered: PanelContainer = ui.show_context([{"label": "无格", "action": "x"}], "")
	compare.call(anchor_calls.size(), 0, "无格时不取落点")
	expect.call(centered.position.is_equal_approx(Vector2(12, 48)), "无格时落左上安全区")
	centered.free()
	expect.call(ui.workspace_size().is_equal_approx(Vector2(800, 600)), "菜单根尺寸优先")
	root.free()
	shell.free()


static func _shared_boundary(expect: Callable, compare: Callable) -> void:
	for name: String in SERIES_FILES:
		var text := FileAccess.get_file_as_string("res://scripts/view/series_ui/" + name)
		expect.call(text != "", "通规 UI 文件存在 · " + name)
		expect.call(not text.contains("res://works/"), "通规 UI 不引用作品层 · " + name)
		expect.call(not text.contains("scripts/session"), "通规 UI 不引用会话外壳 · " + name)
	var shell_text := FileAccess.get_file_as_string("res://scripts/view/series_ui/series_shell.gd")
	expect.call(shell_text.contains("default_sides") and shell_text.contains("tileFactory"), "壳暴露双方与棋子工厂注入点")
	compare.call(SERIES_FILES.size(), 21, "共享层文件数")


static func _shared_parts(expect: Callable, compare: Callable) -> void:
	compare.call(ActionUI.combat_steps(), ["宣布", "补给", "行动值", "地形", "奇袭", "掷骰", "损失", "选项", "推进"], "战斗九步步骤条")
	compare.call(ActionUI.air_steps(), ["任务", "拦截/防空", "结算"], "空军三步步骤条")
	compare.call(ActionUI.combat_steps().size(), 9, "战斗步骤九段")
	var shell := Shell.new()
	shell.build(Control.new())
	var ui := ActionUI.new(shell, null, Callable(), null, Callable())
	var badge: Label = ui.dice_badge(null, 6, "战斗骰")
	expect.call(badge.name == "DiceBadge" and badge.text == "6", "骰值大数标签")
	compare.call(badge.get_theme_font_size("font_size"), 28, "骰值字号 28")
	compare.call(badge.tooltip_text, "战斗骰", "骰值说明仅作提示")
	var holder := VBoxContainer.new()
	shell.content.add_child(holder)
	var strip: HBoxContainer = ui.loss_strip(holder, 1, 3)
	expect.call(strip.name == "LossStrip" and int(strip.get_meta("redCells")) == 1 and int(strip.get_meta("totalCells")) == 3, "损失分配行元数据")
	expect.call(strip.get_child_count() == 3, "损失格数量")
	var cell0: ColorRect = strip.get_child(0)
	var cell1: ColorRect = strip.get_child(1)
	expect.call(cell0.color == Theme32.ALERT and cell1.color == Theme32.EDGE, "损失格红/灰着色")
	var hint: Label = ui.target_hint("选目标格")
	expect.call(hint.name == "TargetHint" and hint.text == "选目标格", "选目标提示行")
	compare.call(ActionUI.combat_steps()[8], "推进", "步骤条末段")
	compare.call(BarrageUI.pay_steps(false, false, false), ["炮兵", "目标", "开火"], "炮击基础付款步骤")
	compare.call(BarrageUI.pay_steps(true, true, true), ["炮兵", "目标", "合打", "发射", "弹药", "开火"],
		"炮击多炮兵/独立RE/弹药缓存付款步骤")
	compare.call(BarrageUI.kind_entries().size(), 4, "炮击目标四类（含机场/港口）")
	compare.call(BarrageUI.kind_label("airbase"), "机场", "设施类别标签")


static func _clear_content(parent: Node) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.free()


static func _find_button(parent: Node, text: String) -> Button:
	if parent is Button and (parent as Button).text == text:
		return parent as Button
	for child: Node in parent.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null


static func _all_text(parent: Node) -> String:
	var parts: Array = []
	if parent is Label and (parent as Label).text != "":
		parts.append((parent as Label).text)
	if parent is Button and (parent as Button).text != "":
		parts.append((parent as Button).text)
	for child: Node in parent.get_children():
		var nested := _all_text(child)
		if nested != "":
			parts.append(nested)
	return "\n".join(parts)


static func _buttons(parent: Node) -> Array:
	var result: Array = []
	for child: Node in parent.get_children():
		if child is Button:
			result.append(child)
	return result
