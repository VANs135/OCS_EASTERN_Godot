extends VBoxContainer

## 通规集对局壳（v32 冷灰）：顶栏图标带 / 地图视口 / 格信息盒 / 底部堆叠条 / 右侧抽屉 / 底行 / 菜单。
## 作品层只注入配置与棋子贴图工厂（sides / tileFactory / gearItems / band），壳内不写作品名、剧本号、日期或专规规则。

signal requested(action: String)
signal stack_picked(id: String)
signal stack_context_requested(id: String)

const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const RailUI := preload("res://scripts/view/series_ui/series_rail_ui.gd")

var workspace: Control
var advance: Button
var drawer: PanelContainer
var title: Label
var tag: Label
var tabs: HBoxContainer
var content: VBoxContainer
var actions: HBoxContainer
var drawer_note: PanelContainer
var note: Label
var close_button: Button
var _drawer_stack: VBoxContainer
var _hex: PanelContainer
var _hex_header: Label
var _hex_control: Label
var _hex_stack: Label
var _hex_fort: Label
var _tray: PanelContainer
var _tray_scroll: ScrollContainer
var _tray_row: HBoxContainer
var _tray_ids: Array = []
var _date: Label
var _flow: Label
var _notice: Label
var _score: Label
var _inspector_buttons: Dictionary = {}
var _side_buttons: Dictionary = {}
var _menu_layer: Control
var _menu_panel: PanelContainer
var _menu_box: VBoxContainer
var _band_bar: PanelContainer
var _band_strip: HBoxContainer
var _drawer_header: PanelContainer
var _drawer_scroll: ScrollContainer
var _drawer_mode := "sheet"
var _drawer_collapsed := false
var _drawer_dragging := false
var _drawer_drag_last := Vector2.ZERO
var _drawer_expanded_rect := Rect2()
var collapse_button: Button
var _sides: Array = []
var _band: Array = []
var _rail_projection: Dictionary = {}
var _gear_items: Array = []
var _tile_factory: Callable = Callable()


static func _default_box_specs() -> Array:
	return [
		{"kind": "dead", "glyph": "dead", "label": "死人堆"},
		{"kind": "air", "glyph": "air", "label": "地图外空军盒"},
		{"kind": "offmap", "glyph": "offmap", "label": "地图外盒"},
	]


static func default_sides() -> Array:
	return [
		{"id": "axis", "label": "轴心", "short": "轴", "color": Style32.AXIS,
			"boxes": _default_box_specs()},
		{"id": "soviet", "label": "苏军", "short": "苏", "color": Style32.SOVIET,
			"boxes": _default_box_specs()},
	]


static func default_gear_items() -> Array:
	return [
		{"label": "设置", "action": "view-settings"},
		{"label": "表", "action": "tables"},
		{"label": "退出对局", "action": "exit"},
	]


static func _default_side_buttons(side: Dictionary) -> Array:
	var spec: Dictionary = side.duplicate()
	if not spec.has("boxes") and not spec.has("buttons"):
		spec["boxes"] = _default_box_specs()
	if spec.has("buttons") and not spec.has("boxes"):
		var id := str(spec.get("id", ""))
		var rows: Array = []
		for raw: Variant in (spec.get("buttons", []) as Array):
			if raw is Dictionary:
				var row: Dictionary = raw
				var copy := row.duplicate()
				rows.append(copy)
		return rows
	return RailUI.box_buttons(spec)


func _default_projection(back_label: String) -> Dictionary:
	var sides: Array = []
	for side: Dictionary in _sides:
		var spec: Dictionary = side.duplicate(true)
		if not spec.has("boxes"):
			spec["boxes"] = _default_box_specs()
		sides.append(spec)
	return {
		"viewer": "",
		"showAllSides": true,
		"sides": sides,
		"backLabel": back_label,
		"capacity": {"glyph": "track", "label": "容量轨", "action": "track"},
		"actions": {"status": "status", "log": "log", "undo": "undo", "settings": "settings"},
	}


func _default_band(back_label: String) -> Array:
	return RailUI.band_entries(_default_projection(back_label))


## config 可选项：
##   sides: [{id, label, color, buttons?}]（默认 axis/soviet，盒组按钮随 label 生成）
##   tileFactory: func(piece: Dictionary, definition: Dictionary, selected: bool) -> Control（堆叠条棋子格）
##   gearItems: [{label, action}]（设置菜单）
##   band: [{kind: advance|back|side|icon|undo|spacer|divider|settings, ...}]（整条顶栏自定义）
##   backLabel: String（默认「开始台」）
func build(map: Control, config: Dictionary = {}) -> void:
	_sides = config.get("sides", default_sides())
	_tile_factory = config.get("tileFactory", Callable())
	_gear_items = config.get("gearItems", default_gear_items())
	var band: Array = config.get("band", [])
	var rail: Variant = config.get("rail", null)
	if rail is Dictionary:
		_rail_projection = (rail as Dictionary).duplicate(true)
	if not band.is_empty():
		_band = band
	elif not _rail_projection.is_empty():
		_band = RailUI.band_entries(_rail_projection)
	else:
		_band = _default_band(str(config.get("backLabel", "开始台")))
	add_theme_constant_override("separation", 0)
	_build_band()
	workspace = Control.new()
	workspace.clip_contents = true
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(workspace)
	workspace.add_child(map)
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_hex_box()
	_build_tray()
	_build_zoom()
	_build_drawer()
	_build_menu()
	_build_footer()


func _build_band() -> void:
	_band_bar = PanelContainer.new()
	_band_bar.custom_minimum_size.y = Style32.TOP_HEIGHT
	_band_bar.add_theme_stylebox_override("panel", Style32.box(Style32.BAR, Style32.EDGE))
	add_child(_band_bar)
	_band_strip = HBoxContainer.new()
	_band_strip.add_theme_constant_override("separation", 4)
	_band_bar.add_child(_band_strip)
	for entry: Dictionary in _band:
		_build_band_entry(_band_strip, entry)


## 重建整条顶栏（作品层只在状态/数据变化时传声明式条目，不复制壳骨架）。
func rebuild_band(entries: Array) -> void:
	if _band_strip == null:
		return
	_band = entries.duplicate(true)
	_clear(_band_strip)
	_inspector_buttons.clear()
	_side_buttons.clear()
	advance = null
	for entry: Dictionary in _band:
		_build_band_entry(_band_strip, entry)


## 用最新顶栏投影重建盒组与次要素（决策方/盒数量/动作都由投影决定，不写死阵营或盒数）。
func rebuild_rail(projection: Dictionary) -> void:
	_rail_projection = projection.duplicate(true)
	rebuild_band(RailUI.band_entries(projection))


func rail_projection() -> Dictionary:
	return _rail_projection.duplicate(true)


func _build_band_entry(strip: HBoxContainer, entry: Dictionary) -> void:
	match str(entry.get("kind", "")):
		"advance":
			advance = Style32.icon("advance", str(entry.get("label", "推进")), _request.bind("advance"),
				Style32.TITLE, true)
			strip.add_child(advance)
		"back":
			_band_icon(strip, "back", str(entry.get("label", "开始台")), str(entry.get("action", "menu")))
		"divider":
			strip.add_child(Style32.divider(22))
		"side":
			var side_id := str(entry.get("id", ""))
			if not _side_buttons.has(side_id):
				_side_buttons[side_id] = []
			var ink: Color = entry.get("color", Style32.TEXT)
			for spec: Dictionary in entry.get("buttons", []):
				var action := str(spec.get("action", ""))
				var button := Style32.icon(str(spec.get("glyph", "")), str(spec.get("label", "")),
					_request.bind(action), ink)
				_inspector_buttons[action] = button
				_side_buttons[side_id].append(button)
				strip.add_child(button)
		"icon":
			_band_icon(strip, str(entry.get("glyph", "")), str(entry.get("label", "")),
				str(entry.get("action", "")))
		"tab":
			_build_band_tab(strip, entry)
		"undo":
			var undo_label := str(entry.get("label", "撤回"))
			if not entry.has("label"):
				undo_label = "撤回 · 当前无可撤操作"
			var button := _band_icon(strip, "undo", undo_label, "undo")
			button.disabled = true
		"spacer":
			var spacer := Control.new()
			spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			strip.add_child(spacer)
		"settings":
			_band_icon(strip, "settings", str(entry.get("label", "设置与菜单")), "settings")


func _band_icon(row: HBoxContainer, icon: String, label: String, action: String,
		color: Color = Style32.TEXT) -> Button:
	var button := Style32.icon(icon, label, _request.bind(action), color)
	_inspector_buttons[action] = button
	row.add_child(button)
	return button


## 顶栏两行文字页签（辅助卡/工具栏等通用形状）：只读取声明式标题、色调、选中态并回传 action。
func _build_band_tab(strip: HBoxContainer, entry: Dictionary) -> Button:
	var action := str(entry.get("action", ""))
	var active := bool(entry.get("selected", false))
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.clip_contents = true
	button.custom_minimum_size = Vector2(float(entry.get("width", 38.0)), 36.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.tooltip_text = str(entry.get("tooltip", entry.get("title", action)))
	button.pressed.connect(_request.bind(action))
	var side := str(entry.get("side", "shared"))
	var bg := Style32.SELECTED if active else (Style32.RAISED if side != "shared" else Style32.PANEL)
	var border := Style32.TITLE if active else Style32.HAIR
	var border_width := 2 if active else 1
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := Style32.box(bg, border, 0, 0, 2)
		style.border_width_left = border_width
		style.border_width_right = border_width
		style.border_width_top = border_width
		style.border_width_bottom = border_width
		if state == "hover" and not active:
			style.bg_color = Style32.SELECTED
			style.border_color = Style32.EDGE
		elif state == "pressed":
			style.bg_color = Style32.SELECTED
		button.add_theme_stylebox_override(state, style)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", -2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := Style32.label(str(entry.get("title", "")), entry.get("color", Style32.MUTED) if not active else Style32.DIM, 8)
	top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(top)
	var bottom := Style32.label(str(entry.get("subtitle", "")), Style32.TITLE if active else Style32.DIM, 10)
	bottom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bottom)
	button.add_child(column)
	strip.add_child(button)
	_inspector_buttons[action] = button
	return button


func set_band_side(side: String) -> void:
	for key: String in _side_buttons:
		for button: Button in _side_buttons[key]:
			button.visible = key == side and side != ""


func set_undo_available(available: bool) -> void:
	var button: Button = _inspector_buttons.get("undo")
	if button == null:
		return
	button.disabled = not available
	button.tooltip_text = "撤回" if available else "撤回 · 当前无可撤操作"
	button.queue_redraw()


func _build_hex_box() -> void:
	_hex = PanelContainer.new()
	_hex.offset_left = 8
	_hex.offset_top = 8
	_hex.custom_minimum_size.x = 108
	_hex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hex.add_theme_stylebox_override("panel", Style32.box(Style32.GLASS, Style32.EDGE, 6, 4))
	workspace.add_child(_hex)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 0)
	_hex.add_child(rows)
	_hex_header = Style32.label("", Style32.TITLE, Style32.HEAD_SIZE)
	rows.add_child(_hex_header)
	rows.add_child(Style32.divider())
	_hex_control = _key_value(rows, "控制")
	_hex_stack = _key_value(rows, "堆叠")
	_hex_fort = _key_value(rows, "环形工事")
	_hex.hide()


func _key_value(parent: BoxContainer, caption: String) -> Label:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	var key := Style32.label(caption, Style32.DIM, 11)
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key)
	var value := Style32.label("", Style32.TITLE, 11)
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(value)
	return value


func _build_tray() -> void:
	_tray = PanelContainer.new()
	_tray.add_theme_stylebox_override("panel", Style32.box(Style32.GLASS, Style32.EDGE, 6, 3))
	workspace.add_child(_tray)
	_tray.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_tray.offset_top = -Style32.TRAY_HEIGHT
	_tray_scroll = ScrollContainer.new()
	_tray_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tray_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_tray_scroll.gui_input.connect(_tray_scroll_input)
	_tray.add_child(_tray_scroll)
	_tray_row = HBoxContainer.new()
	_tray_row.add_theme_constant_override("separation", 4)
	_tray_scroll.add_child(_tray_row)
	_tray.hide()


## 底栏横向滚动：滚轮上下/左右都能翻到第 13 枚以后的棋子格，不改变选择语义。
func _tray_scroll_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not (event as InputEventMouseButton).pressed:
		return
	var button := event as InputEventMouseButton
	var delta := 0
	if button.button_index == MOUSE_BUTTON_WHEEL_DOWN or button.button_index == MOUSE_BUTTON_WHEEL_RIGHT:
		delta = 56
	elif button.button_index == MOUSE_BUTTON_WHEEL_UP or button.button_index == MOUSE_BUTTON_WHEEL_LEFT:
		delta = -56
	if delta != 0 and _tray_scroll != null:
		_tray_scroll.scroll_horizontal = maxi(0, _tray_scroll.scroll_horizontal + delta)
		_tray_scroll.accept_event()


func _build_zoom() -> void:
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 2)
	workspace.add_child(tools)
	tools.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tools.offset_left = -88
	tools.offset_right = -8
	tools.offset_top = 8
	for item: Array in [["minus", "缩小"], ["fit", "全图"], ["plus", "放大"]]:
		tools.add_child(Style32.icon(item[0], item[1], _request.bind(item[0]), Style32.TEXT, false, true))


func _build_drawer() -> void:
	drawer = PanelContainer.new()
	drawer.add_theme_stylebox_override("panel", Style32.box(Style32.GLASS, Style32.EDGE))
	workspace.add_child(drawer)
	_drawer_stack = VBoxContainer.new()
	_drawer_stack.add_theme_constant_override("separation", 0)
	drawer.add_child(_drawer_stack)
	_drawer_header = PanelContainer.new()
	_drawer_header.add_theme_stylebox_override("panel", Style32.box(Color(0.082, 0.094, 0.082, 0.82), Style32.HAIR, 9))
	_drawer_header.custom_minimum_size.y = Style32.HEAD_HEIGHT
	_drawer_header.mouse_filter = Control.MOUSE_FILTER_STOP
	_drawer_header.gui_input.connect(_drawer_header_input)
	_drawer_stack.add_child(_drawer_header)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	_drawer_header.add_child(row)
	title = Style32.label("", Style32.TITLE, Style32.HEAD_SIZE)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title)
	tag = Style32.label("", Style32.MUTED, 11)
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tag)
	collapse_button = Button.new()
	collapse_button.text = "▾"
	collapse_button.flat = true
	collapse_button.focus_mode = Control.FOCUS_NONE
	collapse_button.tooltip_text = "折叠窗口"
	collapse_button.custom_minimum_size = Vector2(22, 22)
	collapse_button.add_theme_font_size_override("font_size", 12)
	collapse_button.pressed.connect(func() -> void: set_drawer_collapsed(not _drawer_collapsed))
	row.add_child(collapse_button)
	close_button = Style32.icon("close", "关闭", _request.bind("close"), Style32.MUTED, false, true)
	row.add_child(close_button)
	tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 0)
	_drawer_stack.add_child(tabs)
	_drawer_scroll = ScrollContainer.new()
	_drawer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_drawer_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_drawer_stack.add_child(_drawer_scroll)
	var body := Style32.margin(9, 6, 8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drawer_scroll.add_child(body)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 5)
	body.add_child(content)
	drawer_note = PanelContainer.new()
	drawer_note.add_theme_stylebox_override("panel", Style32.box(Style32.PANEL, Style32.HAIR, 8, 4))
	note = Style32.label("", Style32.DIM, 11)
	drawer_note.add_child(note)
	_drawer_stack.add_child(drawer_note)
	var band := PanelContainer.new()
	band.add_theme_stylebox_override("panel", Style32.box(Style32.PANEL, Style32.HAIR, 9, 6))
	_drawer_stack.add_child(band)
	actions = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 5)
	band.add_child(actions)
	drawer.hide()


func _build_footer() -> void:
	var strip := PanelContainer.new()
	strip.custom_minimum_size.y = Style32.FOOT_HEIGHT
	strip.add_theme_stylebox_override("panel", Style32.box(Style32.BACK, Style32.EDGE, 8))
	add_child(strip)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	strip.add_child(bar)
	_date = Style32.label("", Style32.DIM, 11)
	bar.add_child(_date)
	bar.add_child(Style32.divider(12))
	_flow = Style32.label("", Style32.DIM, 11)
	bar.add_child(_flow)
	bar.add_child(Style32.divider(12))
	_notice = Style32.label("", Style32.ALERT, 11)
	_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_notice)
	_score = Style32.label("", Style32.TITLE, 11)
	bar.add_child(_score)


func update_footer(date: String, flow: String, message: String, score: String, hint: String, locked: bool) -> void:
	_date.text = date
	_flow.text = flow
	_notice.text = message
	_notice.tooltip_text = message
	_score.text = score
	if advance != null:
		advance.tooltip_text = hint
		advance.accessibility_name = hint
		advance.disabled = locked
		advance.queue_redraw()


func update_hex(heading: String, side: String, pile: int, fort: int) -> void:
	_hex.visible = heading != ""
	_hex_header.text = heading
	_hex_control.text = side
	_hex_stack.text = str(pile)
	_hex_fort.text = str(fort)


static func _default_tray_tile(unit: Dictionary, _definition: Dictionary, selected: bool) -> Control:
	var tile := Button.new()
	tile.text = str(unit.get("name", "?")).left(4)
	tile.flat = not selected
	tile.clip_text = true
	if selected:
		tile.add_theme_stylebox_override("normal", Style32.box(Style32.SELECTED, Style32.ACCENT, 3, 2))
	return tile


func update_tray(units: Array, definitions: Dictionary, chosen: String, sheet: bool) -> void:
	_clear(_tray_row)
	_tray_ids = []
	_tray.visible = not units.is_empty()
	_tray.offset_right = -drawer.size.x if sheet else 0
	for unit: Dictionary in units:
		var unit_id := str(unit.get("id", ""))
		_tray_ids.append(unit_id)
		var definition: Dictionary = definitions.get(unit.get("definitionId", ""), {})
		var selected := chosen == unit_id
		var tile: Control = _tile_factory.call(unit, definition, selected) if _tile_factory.is_valid() \
			else _default_tray_tile(unit, definition, selected)
		if tile == null:
			tile = _default_tray_tile(unit, definition, selected)
		tile.custom_minimum_size = Vector2.ONE * Style32.TRAY_SIZE
		tile.tooltip_text = str(unit.get("name", ""))
		tile.accessibility_name = str(unit.get("name", ""))
		if tile is BaseButton:
			(tile as BaseButton).pressed.connect(_pick_stack.bind(unit_id))
		tile.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
				stack_context_requested.emit(unit_id)
				tile.accept_event())
		_tray_row.add_child(tile)
	if chosen != "":
		call_deferred("_scroll_tray_to", chosen)


func _scroll_tray_to(unit_id: String) -> void:
	var index := _tray_ids.find(unit_id)
	if index < 0 or _tray_scroll == null or index >= _tray_row.get_child_count():
		return
	var tile := _tray_row.get_child(index) as Control
	if tile != null:
		_tray_scroll.ensure_control_visible(tile)


func reset_drawer(show: bool, mode: String) -> void:
	for node: Control in [tabs, content, actions]:
		_clear(node)
	tag.text = ""
	note.text = ""
	drawer_note.hide()
	drawer.visible = show
	_drawer_collapsed = false
	position_drawer(mode)


## 标题栏拖动、双击复位与折叠：折叠只隐藏内容区，保留 content/actions 内数据。
func _drawer_header_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and button.pressed and button.double_click:
			reset_drawer_position()
			drawer.accept_event()
			return
		if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed and _drawer_dragging:
			_drawer_dragging = false
			drawer.accept_event()
			return
		if button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
			_drawer_dragging = true
			_drawer_drag_last = drawer.get_global_mouse_position()
			_pin_drawer_rect()
			drawer.accept_event()
	elif event is InputEventMouseMotion and _drawer_dragging:
		var current := drawer.get_global_mouse_position()
		var delta := current - _drawer_drag_last
		_drawer_drag_last = current
		var bounds := Rect2(Vector2.ZERO, workspace.size)
		var next := _clamp_drawer_position(drawer.position + delta, bounds)
		drawer.position = next
		drawer.accept_event()


func _pin_drawer_rect() -> void:
	var rect := drawer.get_rect()
	drawer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	drawer.position = rect.position
	drawer.size = rect.size


func _clamp_drawer_position(pos: Vector2, bounds: Rect2) -> Vector2:
	var max_x := maxf(bounds.position.x, bounds.end.x - drawer.size.x)
	var max_y := maxf(bounds.position.y, bounds.end.y - minf(drawer.size.y, Style32.HEAD_HEIGHT))
	return Vector2(clampf(pos.x, bounds.position.x, max_x), clampf(pos.y, bounds.position.y, max_y))


func reset_drawer_position() -> void:
	_drawer_collapsed = false
	_drawer_expanded_rect = Rect2()
	position_drawer(_drawer_mode)
	_apply_drawer_collapsed()
	drawer.reset_size()


func set_drawer_collapsed(collapsed: bool) -> void:
	if collapsed == _drawer_collapsed:
		return
	if collapsed:
		_pin_drawer_rect()
		_drawer_expanded_rect = Rect2(drawer.position, drawer.size)
	else:
		_pin_drawer_rect()
	_drawer_collapsed = collapsed
	_apply_drawer_collapsed()
	if collapsed:
		drawer.size.y = Style32.HEAD_HEIGHT
	elif _drawer_expanded_rect.size.x > 0.0:
		drawer.position = _drawer_expanded_rect.position
		drawer.size = _drawer_expanded_rect.size


func drawer_collapsed() -> bool:
	return _drawer_collapsed


func _apply_drawer_collapsed() -> void:
	if _drawer_scroll == null:
		return
	_drawer_scroll.visible = not _drawer_collapsed
	tabs.visible = not _drawer_collapsed and tabs.get_child_count() > 0
	drawer_note.visible = not _drawer_collapsed and note.text != ""
	actions.get_parent().visible = not _drawer_collapsed and actions.get_child_count() > 0
	if collapse_button != null:
		collapse_button.text = "▸" if _drawer_collapsed else "▾"
		collapse_button.tooltip_text = "展开窗口" if _drawer_collapsed else "折叠窗口"


func position_drawer(mode: String) -> void:
	_drawer_mode = mode
	var view_w := maxf(workspace.size.x, 320.0)
	var view_h := maxf(workspace.size.y, 120.0)
	if mode == "move" or mode == "unit":
		_place_left_float(view_w, view_h, minf(212, view_h - 8))
	elif mode == "combat":
		_place_left_float(view_w, view_h, minf(view_h * 0.72, view_h - 8))
	elif mode == "dock" or mode == "dock-right":
		var width := minf(Style32.FLOAT_WIDTH, maxf(view_w - 16.0, 120.0))
		if mode == "dock":
			drawer.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			drawer.offset_left = 8
			drawer.offset_right = 8 + width
		else:
			drawer.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
			drawer.offset_left = -8 - width
			drawer.offset_right = -8
		drawer.offset_top = 8
		drawer.offset_bottom = minf(view_h * 0.72, view_h - 8)
	else:
		var width := Style32.SHEET_WIDTH
		if mode == "supply":
			width = Style32.SUPPLY_WIDTH
		drawer.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		drawer.offset_left = -minf(width, maxf(view_w - 8.0, 120.0))
		drawer.offset_right = 0
		drawer.offset_top = 0
		drawer.offset_bottom = 0


func _place_left_float(view_w: float, view_h: float, height: float) -> void:
	drawer.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	drawer.offset_left = 12
	drawer.offset_top = 10
	drawer.offset_right = minf(Style32.FLOAT_WIDTH + 12, view_w - 12)
	drawer.offset_bottom = minf(height, view_h - 8)


func set_drawer_locked(locked: bool) -> void:
	if close_button != null:
		close_button.visible = not locked


func finish_drawer() -> void:
	actions.get_parent().visible = not _drawer_collapsed and actions.get_child_count() > 0
	tabs.visible = not _drawer_collapsed and tabs.get_child_count() > 0
	drawer_note.visible = not _drawer_collapsed and note.text != ""


func set_steps(names: Array, index: int) -> void:
	for step: int in range(names.size()):
		var band := PanelContainer.new()
		var style := Style32.box(Style32.SELECTED if step == index else Style32.PANEL, Style32.HAIR)
		if step == index:
			style.border_color = Style32.ACCENT
			style.set_border_width_all(0)
			style.border_width_bottom = 2
		band.add_theme_stylebox_override("panel", style)
		band.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		band.custom_minimum_size.y = 23
		var label := Style32.label(names[step], Style32.TEXT if step == index else Style32.MUTED, 11)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		band.add_child(label)
		tabs.add_child(band)


func show_band_selection(action: String) -> void:
	for id: String in _inspector_buttons:
		var button: Button = _inspector_buttons[id]
		button.add_theme_stylebox_override("normal",
			Style32.box(Style32.SELECTED if id == action else Style32.BAR, Style32.TITLE if id == action else Style32.EDGE))


func _build_menu() -> void:
	_menu_layer = Control.new()
	_menu_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	workspace.add_child(_menu_layer)
	var mask := ColorRect.new()
	mask.color = Color(0, 0, 0, 0.001)
	mask.mouse_filter = Control.MOUSE_FILTER_STOP
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mask.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close_menu()
			mask.accept_event())
	_menu_layer.add_child(mask)
	_menu_panel = PanelContainer.new()
	_menu_panel.add_theme_stylebox_override("panel", Style32.box(Style32.GLASS, Style32.EDGE))
	_menu_layer.add_child(_menu_panel)
	_menu_box = VBoxContainer.new()
	_menu_box.add_theme_constant_override("separation", 0)
	_menu_panel.add_child(_menu_box)
	_menu_layer.visible = false


func close_menu() -> void:
	if _menu_layer != null:
		_menu_layer.visible = false


func menu_open() -> bool:
	return _menu_layer != null and _menu_layer.visible


func show_gear_menu() -> void:
	show_menu("", _gear_items, 180, 0, 0)


func show_status_menu(items: Array) -> void:
	show_menu("战况", items, 168, 12, 6)


func show_menu(heading: String, items: Array, width: int, right_margin: int, top: int) -> void:
	_clear(_menu_box)
	if heading != "":
		var head := HBoxContainer.new()
		head.custom_minimum_size.y = 30
		var left := Style32.margin(10, 0, 0)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title_label := Style32.label(heading, Style32.TITLE, Style32.HEAD_SIZE)
		left.add_child(title_label)
		head.add_child(left)
		head.add_child(Style32.icon("close", "收起", close_menu, Style32.MUTED, false, true))
		_menu_box.add_child(head)
		_menu_box.add_child(Style32.divider())
	for item: Dictionary in items:
		var button := Style32.button(str(item.label), _menu_pick.bind(str(item.get("action", ""))))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 34
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if bool(item.get("disabled", false)):
			button.disabled = true
		_menu_box.add_child(button)
	_menu_layer.visible = true
	_menu_layer.move_to_front()
	_menu_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_menu_panel.offset_left = -float(width + right_margin)
	_menu_panel.offset_right = -float(right_margin)
	_menu_panel.offset_top = float(top)
	_menu_panel.offset_bottom = float(top + 30 + items.size() * 35 + (34 if heading != "" else 8))


func _menu_pick(action: String) -> void:
	close_menu()
	if action != "":
		requested.emit(action)


func set_advance_visible(visible_now: bool) -> void:
	if advance != null:
		advance.visible = visible_now


func _request(action: String) -> void:
	requested.emit(action)


func _pick_stack(id: String) -> void:
	stack_picked.emit(id)


func _clear(parent: Node) -> void:
	for node: Node in parent.get_children():
		parent.remove_child(node)
		node.queue_free()