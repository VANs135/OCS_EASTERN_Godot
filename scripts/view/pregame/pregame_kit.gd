extends RefCounted

## 开始前页面的 Pixso 设计基线（896×414）与原生控件工厂。
## 只做视觉与最小控件，不承载页面状态或导航。

const BG := Color("0b0c0b")
const PANEL := Color("151815")
const PANEL_DEEP := Color("101310")
const PANEL_ALT := Color("1c231d")
const FIELD := Color("0f1410")
const BORDER := Color("303730")
const BORDER_SOFT := Color("334037")
const BORDER_STRONG := Color("65786b")
const BORDER_LIGHT := Color("69776d")
const TEXT := Color("f2f6f3")
const TEXT_MAIN := Color("e7ece7")
const TEXT_2 := Color("c6d0cb")
const TEXT_MUTED := Color("a2aba2")
const TEXT_DIM := Color("829181")
const TEXT_DARK := Color("12150f")
const PRIMARY := Color("c6d0cb")
const PRIMARY_HOVER := Color("d8e1da")
const PRIMARY_PRESSED := Color("aab6af")
const PRIMARY_BORDER := Color("dfe8e0")
const SIDE_COOL := Color("c7d3db")
const SIDE_WARM := Color("e2c0a8")
const WARN := Color("dbbd87")
const WARN_BG := Color("2a251b")
const WARN_BORDER := Color("4f4130")
const GOOD_TEXT := Color("b5cbb4")
const GOOD_BG := Color("28362b")
const GOOD_BORDER := Color("425648")

static var _cn: SystemFont
static var _latin: SystemFont
static var _cn_soft: FontVariation
static var _cn_heavy: FontVariation
static var _latin_soft: FontVariation


static func font_cn() -> Font:
	if _cn == null:
		_cn = SystemFont.new()
		_cn.font_names = PackedStringArray(["Noto Sans SC", "Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "sans-serif"])
		_cn.font_weight = 400
		_cn.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_cn.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	if _cn_soft == null:
		_cn_soft = FontVariation.new()
		_cn_soft.base_font = _cn
		_cn_soft.variation_embolden = 0.3
	return _cn_soft


static func font_cn_heavy() -> Font:
	if font_cn() == null:
		return null
	if _cn_heavy == null:
		_cn_heavy = FontVariation.new()
		_cn_heavy.base_font = _cn
		_cn_heavy.variation_embolden = 0.7
	return _cn_heavy


static func font_latin() -> Font:
	if _latin == null:
		_latin = SystemFont.new()
		_latin.font_names = PackedStringArray(["Inter", "Segoe UI", "Arial", "Noto Sans SC", "Microsoft YaHei UI", "sans-serif"])
		_latin.font_weight = 400
		_latin.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_latin.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	if _latin_soft == null:
		_latin_soft = FontVariation.new()
		_latin_soft.base_font = _latin
		_latin_soft.variation_embolden = 0.35
	return _latin_soft


static func box(bg: Color, border: Color, border_width: int = 1, radius: int = 3, shadow: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	if shadow > 0:
		style.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
		style.shadow_size = shadow
		style.shadow_offset = Vector2(0, 10)
	style.anti_aliasing = false
	return style


static func panel(parent: Node, pos: Vector2, size: Vector2, bg: Color = PANEL_DEEP, border: Color = BORDER, radius: int = 3, shadow: int = 0) -> Panel:
	var node := Panel.new()
	node.position = pos
	node.size = size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", box(bg, border, 1, radius, shadow))
	parent.add_child(node)
	return node


static func label(parent: Node, text: String, pos: Vector2, size: int, color: Color = TEXT_MAIN, latin: bool = false) -> Label:
	var node := Label.new()
	node.text = text
	node.position = pos
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_font_override("font", font_latin() if latin else (font_cn_heavy() if size >= 40 else font_cn()))
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	parent.add_child(node)
	return node


static func label_box(parent: Node, text: String, rect: Rect2, size: int, color: Color = TEXT_MAIN, align: int = HORIZONTAL_ALIGNMENT_LEFT, latin: bool = false) -> Label:
	var node := label(parent, text, rect.position, size, color, latin)
	node.clip_text = true
	node.size = rect.size
	node.horizontal_alignment = align
	node.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return node


static func line(parent: Node, pos: Vector2, width: float, color: Color = BORDER_SOFT) -> ColorRect:
	var node := ColorRect.new()
	node.color = color
	node.position = pos
	node.size = Vector2(width, 1)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node


static func vline(parent: Node, pos: Vector2, height: float, color: Color = BORDER_SOFT) -> ColorRect:
	var node := ColorRect.new()
	node.color = color
	node.position = pos
	node.size = Vector2(1, height)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node


static func dot(parent: Node, pos: Vector2, diameter: float, color: Color) -> Panel:
	var node := Panel.new()
	node.position = pos
	node.size = Vector2(diameter, diameter)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", box(color, color, 0, int(diameter / 2.0)))
	parent.add_child(node)
	return node


## 变体：primary / default / muted / ghost / danger / warn
static func button(parent: Node, text: String, pos: Vector2, width: float, height: float, variant: String = "default", font_size: int = 14, arrow: bool = false, centered: bool = true) -> Button:
	var btn := Button.new()
	btn.position = pos
	btn.size = Vector2(width, height)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal := box(PANEL_ALT, BORDER_SOFT, 1, 2)
	var hover := box(PANEL_ALT.lightened(0.06), BORDER_LIGHT, 1, 2)
	var pressed := box(PANEL_ALT.darkened(0.15), BORDER_SOFT, 1, 2)
	var disabled := box(PANEL, BORDER, 1, 2)
	var text_color := TEXT_MAIN
	match variant:
		"primary":
			normal = box(PRIMARY, PRIMARY, 1, 2)
			hover = box(PRIMARY_HOVER, PRIMARY_BORDER, 1, 2)
			pressed = box(PRIMARY_PRESSED, PRIMARY, 1, 2)
			disabled = box(PANEL_ALT, BORDER, 1, 2)
			text_color = TEXT_DARK
		"main":
			normal = box(PANEL_ALT, BORDER_STRONG, 1, 2)
			hover = box(PANEL_ALT.lightened(0.08), TEXT_2, 1, 2)
			pressed = box(PANEL_ALT.darkened(0.1), BORDER_LIGHT, 1, 2)
			disabled = box(PANEL_ALT.darkened(0.1), BORDER, 1, 2)
			text_color = Color("dce6dd")
		"muted":
			normal = box(PANEL, BORDER, 1, 2)
			hover = box(PANEL, BORDER, 1, 2)
			pressed = box(PANEL, BORDER, 1, 2)
			disabled = box(PANEL, BORDER, 1, 2)
			text_color = TEXT_DIM
		"solid":
			normal = box(PANEL_ALT, BORDER_SOFT, 1, 2)
			hover = box(PANEL_ALT.lightened(0.07), BORDER_LIGHT, 1, 2)
			pressed = box(PANEL_ALT.darkened(0.1), BORDER_SOFT, 1, 2)
			disabled = box(PANEL, BORDER, 1, 2)
			text_color = Color("dce6dd")
		"transparent":
			normal = box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0)
			hover = normal
			pressed = normal
			disabled = normal
			text_color = Color.TRANSPARENT
		"danger":
			normal = box(Color("322521"), Color("78534a"), 1, 2)
			hover = box(Color("3d2d28"), Color("8f6357"), 1, 2)
			pressed = box(Color("281d1a"), Color("78534a"), 1, 2)
			disabled = box(PANEL, BORDER, 1, 2)
			text_color = Color("e8a39b")
		_:
			normal = box(PANEL_ALT, BORDER_SOFT, 1, 2)
			hover = box(PANEL_ALT.lightened(0.07), BORDER_LIGHT, 1, 2)
			pressed = box(PANEL_ALT.darkened(0.1), BORDER_SOFT, 1, 2)
			disabled = box(PANEL, BORDER, 1, 2)
			text_color = Color("dce6dd")
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", text_color)
	btn.add_theme_color_override("font_hover_color", text_color)
	btn.add_theme_color_override("font_pressed_color", text_color)
	if variant == "muted":
		btn.disabled = true
	if btn.disabled:
		text_color = Color("667065") if variant != "muted" else TEXT_DIM
		btn.mouse_default_cursor_shape = Control.CURSOR_ARROW
	var content := Label.new()
	content.text = text
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_font_override("font", font_cn())
	content.add_theme_font_size_override("font_size", font_size)
	content.add_theme_color_override("font_color", text_color)
	if centered:
		content.set_anchors_preset(Control.PRESET_FULL_RECT)
		content.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	else:
		content.position = Vector2(13, (height - font_size * 1.45) * 0.5)
	btn.add_child(content)
	if arrow:
		var arrow_label := Label.new()
		arrow_label.text = "›"
		arrow_label.position = Vector2(width - 31, (height - 30) * 0.5 - 1)
		arrow_label.size = Vector2(20, 30)
		arrow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		arrow_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		arrow_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arrow_label.add_theme_font_override("font", font_cn())
		arrow_label.add_theme_font_size_override("font_size", 20 if height >= 44 else 18)
		arrow_label.add_theme_color_override("font_color", text_color)
		btn.add_child(arrow_label)
	parent.add_child(btn)
	return btn


static func styled_text_button(btn: Button, text: String, font_size: int, color: Color) -> void:
	for child in btn.get_children():
		if child is Label and child.name != "Arrow" and child.name != "Sub":
			(child as Label).text = text
			(child as Label).add_theme_font_size_override("font_size", font_size)
			(child as Label).add_theme_color_override("font_color", color)


## 文字链接式附属操作：无底板、无边框，右对齐并带 ›，用于主按钮旁的次要入口。
static func link(parent: Node, text: String, pos: Vector2, width: float, height: float, font_size: int = 13, cb: Callable = Callable()) -> Button:
	var btn := Button.new()
	btn.position = pos
	btn.size = Vector2(width, height)
	btn.text = text + "  ›"
	btn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	btn.add_theme_stylebox_override("disabled", empty)
	btn.add_theme_stylebox_override("focus", empty)
	btn.add_theme_font_override("font", font_cn())
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", TEXT_MUTED)
	btn.add_theme_color_override("font_hover_color", Color("dce6dd"))
	btn.add_theme_color_override("font_pressed_color", TEXT)
	btn.add_theme_color_override("font_focus_color", TEXT_MUTED)
	if cb.is_valid():
		btn.pressed.connect(cb)
	parent.add_child(btn)
	return btn


## 开关图形（只画不点，外层由行点击层承接）。
static func switch_view(parent: Node, pos: Vector2, on: bool) -> void:
	var track := Panel.new()
	track.position = pos
	track.size = Vector2(44, 22)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_theme_stylebox_override("panel", box(Color("a5b6a7") if on else Color("333b33"), Color(0, 0, 0, 0), 0, 11))
	parent.add_child(track)
	var knob := Panel.new()
	knob.position = Vector2(26 if on else 4, 4)
	knob.size = Vector2(14, 14)
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	knob.add_theme_stylebox_override("panel", box(Color("101310"), Color(0, 0, 0, 0), 0, 7))
	track.add_child(knob)


## 四柱音轨图标；(origin) 为图标底部基线左端。
static func equalizer(parent: Node, origin: Vector2, color: Color) -> void:
	var heights := [7.0, 13.0, 18.0, 10.0]
	for index in 4:
		var bar := Panel.new()
		bar.position = Vector2(origin.x + index * 4, origin.y - float(heights[index]))
		bar.size = Vector2(2, float(heights[index]))
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("panel", box(color, color, 0, 1))
		parent.add_child(bar)


## 在卡片/列表行上铺一个透明点击层，避免 Button 默认外观破坏设计稿。
static func hit(parent: Node, pos: Vector2, size: Vector2, cb: Callable) -> Button:
	var btn := Button.new()
	btn.position = pos
	btn.size = size
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if cb.is_valid():
		btn.pressed.connect(cb)
	parent.add_child(btn)
	return btn


static func line_edit(parent: Node, pos: Vector2, size: Vector2, text: String = "", placeholder: String = "", password: bool = false) -> LineEdit:
	var edit := LineEdit.new()
	edit.position = pos
	edit.size = size
	edit.text = text
	edit.placeholder_text = placeholder
	edit.secret = password
	edit.secret_character = "•"
	edit.max_length = 24
	edit.focus_mode = Control.FOCUS_ALL
	edit.add_theme_font_override("font", font_cn())
	edit.add_theme_font_size_override("font_size", 13)
	edit.add_theme_color_override("font_color", Color("dce6dd"))
	edit.add_theme_color_override("font_placeholder_color", TEXT_DIM)
	edit.add_theme_color_override("caret_color", TEXT_2)
	edit.add_theme_color_override("selection_color", Color("425648"))
	var normal := box(FIELD, BORDER_SOFT, 1, 3)
	normal.content_margin_left = 12
	normal.content_margin_right = 10
	var focus := box(FIELD, BORDER_STRONG, 1, 3)
	focus.content_margin_left = 12
	focus.content_margin_right = 10
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_stylebox_override("read_only", normal)
	parent.add_child(edit)
	return edit


static func style_scroll(scroll: ScrollContainer) -> void:
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.scroll_deadzone = 4
	scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 4
	bar.add_theme_stylebox_override("scroll", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 2))
	bar.add_theme_stylebox_override("grabber", box(Color("3d4a41"), Color("3d4a41"), 0, 2))
	bar.add_theme_stylebox_override("grabber_highlight", box(BORDER_LIGHT, BORDER_LIGHT, 0, 2))
	bar.add_theme_stylebox_override("grabber_pressed", box(TEXT_2, TEXT_2, 0, 2))


static func gradient_rect(parent: Node, pos: Vector2, size: Vector2, stops: Array, horizontal: bool = true) -> TextureRect:
	var gradient := Gradient.new()
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for stop: Array in stops:
		offsets.append(float(stop[0]))
		colors.append(stop[1] as Color)
	gradient.offsets = offsets
	gradient.colors = colors
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64 if horizontal else 4
	texture.height = 4 if horizontal else 64
	texture.fill = GradientTexture2D.FILL_LINEAR
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(1.0, 0.0) if horizontal else Vector2(0.0, 1.0)
	var node := TextureRect.new()
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_SCALE
	node.position = pos
	node.size = size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	node.position = pos
	node.size = size
	return node


static func clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


static func toggle(parent: Node, pos: Vector2, on: bool, cb: Callable) -> Button:
	var hit_btn := hit(parent, pos, Vector2(104, 44), cb)
	var state := Label.new()
	state.text = "开启" if on else "关闭"
	state.position = Vector2(2, 13)
	state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	state.add_theme_font_override("font", font_cn())
	state.add_theme_font_size_override("font_size", 12)
	state.add_theme_color_override("font_color", TEXT_2 if on else TEXT_DIM)
	hit_btn.add_child(state)
	var track := Panel.new()
	track.position = Vector2(44, 10)
	track.size = Vector2(48, 24)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_theme_stylebox_override("panel", box(Color("a5b6a7") if on else Color("333b33"), Color(0, 0, 0, 0), 0, 12))
	hit_btn.add_child(track)
	var knob := Panel.new()
	knob.position = Vector2(28 if on else 4, 4)
	knob.size = Vector2(16, 16)
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	knob.add_theme_stylebox_override("panel", box(Color("101310"), Color(0, 0, 0, 0), 0, 8))
	track.add_child(knob)
	return hit_btn