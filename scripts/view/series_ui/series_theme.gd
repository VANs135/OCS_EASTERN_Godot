extends RefCounted

## 通规集 UI 令牌（v32 冷灰壳）：颜色、尺寸阶梯与最小组件构造。
## 作品层可直接复用；不得写入作品名、剧本号、日期或专规规则。

const BACK := Color("#0b0c0b")
const BAR := Color("#101210")
const PANEL := Color("#151815")
const RAISED := Color("#1b1f1b")
const SELECTED := Color("#23281f")
const GLASS := Color(0.0627, 0.0745, 0.0627, 0.86)
const HAIR := Color("#2a2f2a")
const EDGE := Color("#6f776f")
const ACCENT := Color("#c6d0cb")
const TITLE := Color("#f2f6f3")
const TEXT := Color("#e7ece7")
const DIM := Color("#b3bab4")
const MUTED := Color("#7f8880")
const RED := Color("#7a1f12")
const ALERT := Color("#e39482")
const AXIS := Color("#9dc0e2")
const SOVIET := Color("#e0a79d")
const GOLD := Color("#f3c85a")

const TOP_HEIGHT := 44
const FOOT_HEIGHT := 22
const HEAD_HEIGHT := 30
const BODY_SIZE := 12
const HEAD_SIZE := 13
const CONTROL_HEIGHT := 30
const SHEET_WIDTH := 320
const SUPPLY_WIDTH := 364
const FLOAT_WIDTH := 430
const TRAY_SIZE := 52
const TRAY_HEIGHT := 59

const BandButton := preload("res://scripts/view/series_ui/series_icon.gd")


static func box(fill: Color, edge: Color = HAIR, horizontal := 0, vertical := 0, radius := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.content_margin_left = horizontal
	style.content_margin_right = horizontal
	style.content_margin_top = vertical
	style.content_margin_bottom = vertical
	return style


static func create_theme(font: Font) -> Theme:
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = BODY_SIZE
	for type: String in ["Label", "Button", "CheckBox", "OptionButton", "LineEdit", "PopupMenu"]:
		theme.set_color("font_color", type, TEXT)
		theme.set_color("font_hover_color", type, TITLE)
		theme.set_color("font_pressed_color", type, TITLE)
		theme.set_color("font_disabled_color", type, MUTED)
	for type: String in ["Button", "OptionButton", "CheckBox"]:
		theme.set_stylebox("normal", type, box(PANEL, HAIR, 8, 3))
		theme.set_stylebox("hover", type, box(RAISED, EDGE, 8, 3))
		theme.set_stylebox("pressed", type, box(SELECTED, ACCENT, 8, 3))
		theme.set_stylebox("disabled", type, box(PANEL, HAIR, 8, 3))
		theme.set_stylebox("focus", type, box(Color.TRANSPARENT, ACCENT))
	theme.set_stylebox("normal", "LineEdit", box(BAR, HAIR, 6, 3))
	theme.set_stylebox("panel", "PopupMenu", box(PANEL, EDGE, 5, 4))
	theme.set_stylebox("hover", "PopupMenu", box(SELECTED, HAIR))
	var bar := box(PANEL, HAIR)
	bar.set_content_margin_all(3)
	theme.set_stylebox("scroll", "VScrollBar", bar)
	theme.set_stylebox("grabber", "VScrollBar", box(EDGE, HAIR))
	return theme


static func label(value: String, color: Color = TEXT, font_size := BODY_SIZE) -> Label:
	var item := Label.new()
	item.text = value
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return item


static func margin(horizontal: int, top: int, bottom: int) -> MarginContainer:
	var item := MarginContainer.new()
	item.add_theme_constant_override("margin_left", horizontal)
	item.add_theme_constant_override("margin_right", horizontal)
	item.add_theme_constant_override("margin_top", top)
	item.add_theme_constant_override("margin_bottom", bottom)
	return item


static func divider(tall := 0) -> ColorRect:
	var line := ColorRect.new()
	line.color = EDGE if tall > 0 else HAIR
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.custom_minimum_size = Vector2(1, tall if tall > 0 else 1)
	if tall > 0:
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return line


static func button(value: String, action: Callable, primary := false) -> Button:
	var control := Button.new()
	control.text = value
	if action.is_valid():
		control.pressed.connect(action)
	control.custom_minimum_size.y = CONTROL_HEIGHT
	if primary:
		control.add_theme_stylebox_override("normal", box(Color("#262b27"), ACCENT, 8, 2))
		control.add_theme_stylebox_override("hover", box(Color("#343b33"), TITLE, 8, 2))
	return control


static func icon(glyph: String, hint: String, action: Callable, color: Color = TEXT,
		advance := false, small := false) -> Button:
	var control := BandButton.new()
	control.glyph = glyph
	control.tint = color
	control.name = hint
	control.tooltip_text = hint
	control.custom_minimum_size = Vector2(46, TOP_HEIGHT) if advance else (Vector2(26, 26) if small else Vector2(40, 40))
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if action.is_valid():
		control.pressed.connect(action)
	control.add_theme_stylebox_override("normal", box(RED if advance else BAR, EDGE))
	control.add_theme_stylebox_override("hover", box(Color("#93271a") if advance else RAISED, ACCENT))
	control.add_theme_stylebox_override("pressed", box(SELECTED, TITLE))
	control.add_theme_stylebox_override("disabled", box(RED if advance else BAR, HAIR))
	return control