extends PanelContainer

## 通规集可复用浮窗容器：标题 / 副标题 / 条款徽标 / 关闭 / 滚动内容 / 底部动作条。
## 作品层只注入文案、内容控件与动作，不复制通用窗口布局与主题令牌。

signal close_requested
signal collapsed_changed(collapsed: bool)

const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const HEAD_HEIGHT := 30

var header: PanelContainer
var title_label: Label
var subtitle_label: Label
var tag_label: Label
var tag_box: PanelContainer
var close_button: Button
var collapse_button: Button
var content: VBoxContainer
var actions: HBoxContainer
var _actions_band: PanelContainer
var _body_margin: MarginContainer
var _scroll: ScrollContainer
var _collapsed := false
var _dragging := false
var _drag_last := Vector2.ZERO
var _drag_bounds := Rect2()
var _reset_position := Vector2.ZERO
var _has_reset := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", Style32.box(Style32.GLASS, Style32.EDGE, 0, 0, 4))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	header = PanelContainer.new()
	header.custom_minimum_size.y = HEAD_HEIGHT
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	var header_style := Style32.box(Color(0, 0, 0, 0), Style32.HAIR, 10, 0)
	header_style.border_width_top = 0
	header_style.border_width_left = 0
	header_style.border_width_right = 0
	header_style.border_width_bottom = 1
	header.add_theme_stylebox_override("panel", header_style)
	root.add_child(header)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	header.add_child(row)
	title_label = Style32.label("", Style32.TITLE, Style32.HEAD_SIZE)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title_label)
	subtitle_label = Style32.label("", Style32.DIM, 10)
	subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subtitle_label.clip_text = true
	row.add_child(subtitle_label)
	tag_box = PanelContainer.new()
	tag_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_box.add_theme_stylebox_override("panel", Style32.box(Color(0, 0, 0, 0), Style32.EDGE, 4, 1, 2))
	tag_label = Style32.label("", Style32.ACCENT, 9)
	tag_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_box.add_child(tag_label)
	row.add_child(tag_box)
	collapse_button = Button.new()
	collapse_button.text = "▾"
	collapse_button.flat = true
	collapse_button.focus_mode = Control.FOCUS_NONE
	collapse_button.tooltip_text = "折叠窗口"
	collapse_button.custom_minimum_size = Vector2(22, 22)
	collapse_button.add_theme_font_size_override("font_size", 12)
	collapse_button.pressed.connect(func() -> void: set_collapsed(not _collapsed))
	row.add_child(collapse_button)
	close_button = Style32.icon("close", "关闭", func() -> void: close_requested.emit(), Style32.MUTED, false, true)
	close_button.custom_minimum_size = Vector2(26, 24)
	row.add_child(close_button)
	header.gui_input.connect(_header_input)
	_body_margin = Style32.margin(10, 8, 8)
	_body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_body_margin)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body_margin.add_child(_scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	_scroll.add_child(content)
	_actions_band = PanelContainer.new()
	_actions_band.add_theme_stylebox_override("panel", Style32.box(Style32.PANEL, Style32.HAIR, 10, 6, 2))
	root.add_child(_actions_band)
	actions = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	_actions_band.add_child(actions)
	_actions_band.hide()


func configure(title_text: String, subtitle := "", rule := "", closable := false) -> void:
	for node: Node in content.get_children():
		content.remove_child(node)
		node.queue_free()
	for node: Node in actions.get_children():
		actions.remove_child(node)
		node.queue_free()
	title_label.text = title_text
	subtitle_label.text = subtitle
	subtitle_label.visible = subtitle != ""
	tag_label.text = rule
	tag_box.visible = rule != ""
	close_button.visible = closable
	_actions_band.hide()


func finish() -> void:
	_actions_band.visible = not _collapsed and actions.get_child_count() > 0
	_body_margin.visible = not _collapsed
	_scroll.visible = not _collapsed
	collapse_button.text = "▸" if _collapsed else "▾"
	collapse_button.tooltip_text = "展开窗口" if _collapsed else "折叠窗口"


func set_collapsed(collapsed: bool) -> void:
	if _collapsed == collapsed:
		return
	_collapsed = collapsed
	finish()
	custom_minimum_size.y = HEAD_HEIGHT if _collapsed else 0.0
	collapsed_changed.emit(collapsed)


func is_collapsed() -> bool:
	return _collapsed


func set_drag_bounds(bounds: Rect2) -> void:
	_drag_bounds = bounds


func reset_position() -> void:
	if _has_reset:
		position = _reset_position


func _header_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and button.pressed and button.double_click:
			reset_position()
			accept_event()
			return
		if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed and _dragging:
			_dragging = false
			accept_event()
			return
		if button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
			_dragging = true
			_drag_last = get_global_mouse_position()
			if not _has_reset:
				_reset_position = position
				_has_reset = true
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var current := get_global_mouse_position()
		var delta := current - _drag_last
		_drag_last = current
		var next := position + delta
		if _drag_bounds.size.x > 0.0 and _drag_bounds.size.y > 0.0:
			next.x = clampf(next.x, _drag_bounds.position.x,
				maxf(_drag_bounds.position.x, _drag_bounds.end.x - size.x))
			next.y = clampf(next.y, _drag_bounds.position.y,
				maxf(_drag_bounds.position.y, _drag_bounds.end.y - minf(size.y, HEAD_HEIGHT)))
		position = next
		accept_event()


func add_label(value: String, color: Color = Style32.TEXT, font_size := 10) -> Label:
	var item := Style32.label(value, color, font_size)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(item)
	return item