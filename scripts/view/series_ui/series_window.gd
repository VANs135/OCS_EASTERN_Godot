extends PanelContainer

## 通规集可复用浮窗容器：标题 / 副标题 / 条款徽标 / 关闭 / 滚动内容 / 底部动作条。
## 作品层只注入文案、内容控件与动作，不复制通用窗口布局与主题令牌。

signal close_requested

const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const HEAD_HEIGHT := 30

var header: PanelContainer
var title_label: Label
var subtitle_label: Label
var tag_label: Label
var tag_box: PanelContainer
var close_button: Button
var content: VBoxContainer
var actions: HBoxContainer
var _actions_band: PanelContainer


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
	header.add_child(row)
	title_label = Style32.label("", Style32.TITLE, Style32.HEAD_SIZE)
	row.add_child(title_label)
	subtitle_label = Style32.label("", Style32.DIM, 10)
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
	close_button = Style32.icon("close", "关闭", func() -> void: close_requested.emit(), Style32.MUTED, false, true)
	close_button.custom_minimum_size = Vector2(26, 24)
	row.add_child(close_button)
	var body_margin := Style32.margin(10, 8, 8)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body_margin)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_margin.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	scroll.add_child(content)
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
	_actions_band.visible = actions.get_child_count() > 0


func add_label(value: String, color: Color = Style32.TEXT, font_size := 10) -> Label:
	var item := Style32.label(value, color, font_size)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(item)
	return item