extends PanelContainer

## 东线家族专规集（L2）共享面板：只读投影、按模块渲染、回传结构化动作。
## 本文件不读取任何作品数据，不出现作品名、阵营名或规则判断；作品差异经 profile/view 注入。

signal action_requested(action: Dictionary)

const Contract := preload("res://scripts/view/series_l2_ui/series_l2_contract.gd")
const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const Icon := preload("res://scripts/view/series_ui/series_icon.gd")

const PANEL_WIDTH := 326.0
const MAX_HEIGHT := 520.0
const MIN_HEIGHT := 160.0
const DEFAULT_BOTTOM_MARGIN := 8.0
const MODULE_TITLES := {
	"front_posture": "阵线姿态",
	"fortification": "工事与障碍",
	"replacement": "补员窗口",
	"rail": "铁路运力",
	"logistics": "后勤盘点",
	"offmap_air": "图外空军",
	"weather_victory": "天气与胜利",
	"crossing": "渡口与跨越",
	"reserve_box": "预备队盒",
	"airdrop": "空投计划",
	"conditional_arrivals": "条件增援",
}

var _title: Label
var _body: VBoxContainer
var _scroll: ScrollContainer
var _profile: Dictionary = {}
var _view: Dictionary = {}
var _top_inset := 0.0
var _bottom_margin := DEFAULT_BOTTOM_MARGIN


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.x = PANEL_WIDTH
	add_theme_stylebox_override("panel", Style32.box(Style32.GLASS, Style32.HAIR, 0, 0))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	var header := HBoxContainer.new()
	header.custom_minimum_size.y = float(Style32.HEAD_HEIGHT)
	header.add_theme_constant_override("separation", 4)
	var bar := Style32.margin(8, 4, 4)
	bar.add_child(header)
	column.add_child(bar)
	_title = Style32.label("专规", Style32.DIM, 10)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var close := Icon.new()
	close.glyph = "close"
	close.tint = Style32.ACCENT
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(24, 24)
	close.tooltip_text = "关闭专规面板"
	close.add_theme_stylebox_override("normal", Style32.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0)))
	close.add_theme_stylebox_override("hover", Style32.box(Style32.RAISED, Style32.HAIR))
	close.add_theme_stylebox_override("pressed", Style32.box(Style32.SELECTED, Style32.EDGE))
	close.pressed.connect(hide)
	header.add_child(close)
	column.add_child(Style32.divider())
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	var pad := Style32.margin(8, 6, 8)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(pad)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 6)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_child(_body)


## 面板高度：不超过 520，同时按宿主视口高度收缩并在底部留安全边距，避免手机横屏下滚不到底。
static func panel_height(viewport_height: float, top: float, bottom_margin: float = DEFAULT_BOTTOM_MARGIN) -> float:
	var available := viewport_height - top - bottom_margin
	return clampf(minf(MAX_HEIGHT, available), MIN_HEIGHT, MAX_HEIGHT)


## 由宿主在加入场景树后调用：定位到顶栏下方，并随视口尺寸变化更新底边。
func place_below(top: float, bottom_margin: float = DEFAULT_BOTTOM_MARGIN) -> void:
	_top_inset = top
	_bottom_margin = bottom_margin
	offset_top = top
	_apply_height()
	var vp := _host_viewport()
	if vp == null:
		return
	var callback := Callable(self, "_apply_height")
	if not vp.size_changed.is_connected(callback):
		vp.size_changed.connect(callback)


func _apply_height() -> void:
	var viewport_height := 900.0
	var vp := _host_viewport()
	if vp != null:
		viewport_height = vp.get_visible_rect().size.y
	offset_bottom = _top_inset + panel_height(viewport_height, _top_inset, _bottom_margin)


func _host_viewport() -> Viewport:
	var vp := get_viewport()
	if vp != null:
		return vp
	var parent := get_parent()
	return parent as Viewport if parent is Viewport else null


func set_l2(profile: Dictionary, view: Dictionary) -> void:
	_profile = profile.duplicate(true) if profile is Dictionary else {}
	_view = view.duplicate(true) if view is Dictionary else {}
	_rebuild()


func clear_l2() -> void:
	_profile = {}
	_view = {}
	_rebuild()


func current_view() -> Dictionary:
	return _view


## 模块必须具备真实可渲染内容才占一段；未具备投影的能力整段不显示。
static func module_has_content(module_id: String, model: Dictionary) -> bool:
	if not model is Dictionary or model.is_empty():
		return false
	match module_id:
		"front_posture":
			return model.get("fronts") is Array and not (model.get("fronts") as Array).is_empty()
		"fortification":
			var levels: Variant = model.get("levels")
			return (levels is Dictionary and not (levels as Dictionary).is_empty()) \
				or (model.get("entries") is Array and not (model.get("entries") as Array).is_empty()) \
				or str(model.get("summary", "")) != ""
		"replacement":
			return _window_has_content(model.get("window"))
		"rail":
			return _window_has_content(model.get("capacity"))
		"logistics":
			return model.get("counters") is Array and not (model.get("counters") as Array).is_empty()
		"offmap_air":
			return model.get("boxes") is Array and not (model.get("boxes") as Array).is_empty()
		"weather_victory":
			if _window_has_content(model.get("weather")):
				return true
			var victory: Variant = model.get("victory")
			if not victory is Dictionary:
				return false
			var v: Dictionary = victory
			return str(v.get("scoreText", v.get("score", ""))) != "" \
				or str(v.get("status", "")) != "" \
				or (v.get("rows") is Array and not (v.get("rows") as Array).is_empty()) \
				or (v.get("bands") is Array and not (v.get("bands") as Array).is_empty()) \
				or (v.get("options") is Array and not (v.get("options") as Array).is_empty())
		"crossing":
			return model.get("entries") is Array and not (model.get("entries") as Array).is_empty()
		"reserve_box":
			return model.get("boxes") is Array and not (model.get("boxes") as Array).is_empty()
		"airdrop":
			return model.get("plans") is Array and not (model.get("plans") as Array).is_empty()
		"conditional_arrivals":
			return model.get("rows") is Array and not (model.get("rows") as Array).is_empty()
	return false


static func _window_has_content(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	var window: Dictionary = raw
	for key: String in ["rows", "lines", "options"]:
		var list: Variant = window.get(key)
		if list is Array and not (list as Array).is_empty():
			return true
	return str(window.get("note", "")) != ""


func _rebuild() -> void:
	if _body == null:
		return
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var common: Dictionary = _view.get("common", {}) if _view.get("common") is Dictionary else {}
	_title.text = "专规  %s" % str(common.get("date", ""))
	var rendered := 0
	for module_id: String in Contract.MODULE_ORDER:
		if not Contract.module_enabled(_view, module_id):
			continue
		var model: Dictionary = Contract.module_model(_view, module_id)
		if model.is_empty() or not module_has_content(module_id, model):
			continue
		var section := VBoxContainer.new()
		section.add_theme_constant_override("separation", 3)
		_body.add_child(section)
		_add_heading(section, str(MODULE_TITLES.get(module_id, module_id)), str(model.get("code", "")))
		_render_module(section, module_id, model)
		rendered += 1
		if module_id != Contract.MODULE_ORDER.back():
			_body.add_child(Style32.divider())
	if rendered == 0:
		var empty := Style32.label("当前剧本未启用专规模块", Style32.MUTED, Style32.BODY_SIZE)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(empty)


func _add_heading(parent: Control, title: String, code: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var label := Style32.label(title, Style32.GOLD, Style32.HEAD_SIZE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	if code != "":
		row.add_child(Style32.label(code, Style32.MUTED, 10))


func _render_module(parent: Control, module_id: String, model: Dictionary) -> void:
	match module_id:
		"front_posture":
			_render_fronts(parent, model)
		"fortification":
			_render_fortification(parent, model)
		"replacement":
			_render_replacement(parent, model)
		"rail":
			_render_rail(parent, model)
		"logistics":
			_render_logistics(parent, model)
		"offmap_air":
			_render_offmap_air(parent, model)
		"weather_victory":
			_render_weather(parent, model)
		"crossing":
			_render_crossing(parent, model)
		"reserve_box":
			_render_reserve_boxes(parent, model)
		"airdrop":
			_render_airdrop(parent, model)
		"conditional_arrivals":
			_render_conditional_arrivals(parent, model)
		_:
			_text(parent, str(model.get("summary", "")), Style32.DIM)


func _render_fronts(parent: Control, model: Dictionary) -> void:
	var fronts: Array = model.get("fronts", [])
	if fronts.is_empty():
		return
	for raw: Variant in fronts:
		if not raw is Dictionary:
			continue
		var front: Dictionary = raw
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 2)
		parent.add_child(card)
		var line := HBoxContainer.new()
		card.add_child(line)
		var name := Style32.label(str(front.get("title", "")), Style32.TITLE, Style32.BODY_SIZE)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.clip_text = true
		line.add_child(name)
		line.add_child(Style32.label(str(front.get("postureLabel", front.get("posture", ""))), Style32.ACCENT, Style32.BODY_SIZE))
		var meta := _join_parts([str(front.get("subtitle", "")), str(front.get("limitText", ""))])
		if meta != "":
			_text(card, meta, Style32.DIM, 11)
		var badges: Array = front.get("badges", []) if front.get("badges") is Array else []
		if not badges.is_empty():
			_text(card, " · ".join(badges), Style32.GOLD, 11)
		_options_row(card, front.get("options", []), bool(front.get("locked", false)))


func _render_fortification(parent: Control, model: Dictionary) -> void:
	var levels: Dictionary = model.get("levels", {}) if model.get("levels") is Dictionary else {}
	if not levels.is_empty():
		for key: Variant in levels.keys():
			_kv(parent, str(key), str(levels[key]))
	var note := str(model.get("summary", ""))
	if note != "":
		_text(parent, note, Style32.DIM, 11)
	var chips: Array = model.get("entries", []) if model.get("entries") is Array else []
	for raw: Variant in chips:
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		parent.add_child(row)
		var label := Style32.label(str(entry.get("label", entry.get("hex", ""))), Style32.TEXT, Style32.BODY_SIZE)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		row.add_child(label)
		_options_row(row, entry.get("options", []), bool(entry.get("locked", false)))


func _render_replacement(parent: Control, model: Dictionary) -> void:
	var window: Dictionary = model.get("window", {}) if model.get("window") is Dictionary else {}
	_render_window(parent, window)


func _render_rail(parent: Control, model: Dictionary) -> void:
	var capacity: Dictionary = model.get("capacity", {}) if model.get("capacity") is Dictionary else {}
	_render_window(parent, capacity)


func _render_window(parent: Control, window: Dictionary) -> void:
	var title := str(window.get("title", ""))
	var code := str(window.get("code", ""))
	if title != "" or code != "":
		var head := HBoxContainer.new()
		parent.add_child(head)
		var label := Style32.label(title, Style32.TEXT, Style32.BODY_SIZE)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		head.add_child(label)
		if code != "":
			head.add_child(Style32.label(code, Style32.MUTED, 11))
	var rows: Array = window.get("rows", []) if window.get("rows") is Array else []
	for raw: Variant in rows:
		if raw is Dictionary:
			var row: Dictionary = raw
			_kv(parent, str(row.get("label", "")), str(row.get("value", "")))
		elif raw != null:
			_text(parent, str(raw), Style32.DIM, 11)
	var lines: Array = window.get("lines", []) if window.get("lines") is Array else []
	for raw: Variant in lines:
		_text(parent, str(raw), Style32.DIM, 11)
	_options_row(parent, window.get("options", []), bool(window.get("locked", false)))
	var note := str(window.get("note", ""))
	if note != "":
		_text(parent, note, Style32.MUTED, 11)


func _render_logistics(parent: Control, model: Dictionary) -> void:
	var counters: Array = model.get("counters", [])
	if counters.is_empty():
		return
	for raw: Variant in counters:
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		parent.add_child(row)
		var label := Style32.label(str(entry.get("label", entry.get("id", ""))), Style32.TEXT, Style32.BODY_SIZE)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		row.add_child(label)
		row.add_child(Style32.label(str(entry.get("value", "")), Style32.ACCENT, Style32.BODY_SIZE))
		var detail := str(entry.get("detail", ""))
		if detail != "":
			_text(parent, "  " + detail, Style32.MUTED, 11)
		if entry.has("options"):
			_options_row(parent, entry.get("options", []), bool(entry.get("locked", false)))


func _render_offmap_air(parent: Control, model: Dictionary) -> void:
	var boxes: Array = model.get("boxes", [])
	if boxes.is_empty():
		return
	for raw: Variant in boxes:
		if not raw is Dictionary:
			continue
		var box: Dictionary = raw
		var head := HBoxContainer.new()
		parent.add_child(head)
		var label := Style32.label(str(box.get("title", "")), Style32.TEXT, Style32.BODY_SIZE)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		head.add_child(label)
		head.add_child(Style32.label(str(box.get("countText", "")), Style32.ACCENT, Style32.BODY_SIZE))
		var subtitle := str(box.get("subtitle", ""))
		if subtitle != "":
			_text(parent, subtitle, Style32.MUTED, 11)
		var counters: Array = box.get("counters", []) if box.get("counters") is Array else []
		for raw_plane: Variant in counters:
			if not raw_plane is Dictionary:
				continue
			var plane: Dictionary = raw_plane
			var row := HBoxContainer.new()
			parent.add_child(row)
			var plane_label := Style32.label(str(plane.get("label", plane.get("id", ""))), Style32.TEXT, Style32.BODY_SIZE)
			plane_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			plane_label.clip_text = true
			row.add_child(plane_label)
			row.add_child(Style32.label(str(plane.get("detail", "")), Style32.DIM, 11))
		_options_row(parent, box.get("options", []), bool(box.get("locked", false)))


func _render_weather(parent: Control, model: Dictionary) -> void:
	var weather: Dictionary = model.get("weather", {}) if model.get("weather") is Dictionary else {}
	_render_window(parent, weather)
	var victory: Dictionary = model.get("victory", {}) if model.get("victory") is Dictionary else {}
	if not victory.is_empty():
		parent.add_child(Style32.divider())
		var score := str(victory.get("scoreText", victory.get("score", "")))
		if score != "":
			_kv(parent, "当前比分", score)
		var rows: Array = victory.get("rows", []) if victory.get("rows") is Array else []
		for raw: Variant in rows:
			if raw is Dictionary:
				_kv(parent, str((raw as Dictionary).get("label", "")), str((raw as Dictionary).get("value", "")))
		var bands: Array = victory.get("bands", []) if victory.get("bands") is Array else []
		for raw_band: Variant in bands:
			if not raw_band is Dictionary:
				continue
			var band: Dictionary = raw_band
			var text := "%s  %s" % [str(band.get("range", "")), str(band.get("label", ""))]
			var active := bool(band.get("active", false))
			_text(parent, ("▸ " if active else "  ") + text, Style32.GOLD if active else Style32.MUTED, 11)
		var status := str(victory.get("status", ""))
		if status != "":
			_text(parent, status, Style32.ACCENT, 11)
		_options_row(parent, victory.get("options", []), bool(victory.get("locked", false)))


func _render_crossing(parent: Control, model: Dictionary) -> void:
	var entries: Array = model.get("entries", [])
	if entries.is_empty():
		return
	for raw: Variant in entries:
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 2)
		parent.add_child(card)
		var head := HBoxContainer.new()
		card.add_child(head)
		var title := Style32.label(str(entry.get("title", "")), Style32.TEXT, Style32.BODY_SIZE)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.clip_text = true
		head.add_child(title)
		head.add_child(Style32.label(str(entry.get("state", "")), Style32.ACCENT, Style32.BODY_SIZE))
		var detail := _join_parts([str(entry.get("subtitle", "")), str(entry.get("detail", ""))])
		if detail != "":
			_text(card, detail, Style32.DIM, 11)
		_options_row(card, entry.get("options", []), bool(entry.get("locked", false)))


func _render_conditional_arrivals(parent: Control, model: Dictionary) -> void:
	var rows: Array = model.get("rows", []) if model.get("rows") is Array else []
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		_kv(parent, str(row.get("label", "")), str(row.get("value", row.get("detail", ""))))
	_options_row(parent, model.get("options", []), false)


func _render_reserve_boxes(parent: Control, model: Dictionary) -> void:
	var boxes: Array = model.get("boxes", [])
	if boxes.is_empty():
		return
	for raw: Variant in boxes:
		if not raw is Dictionary:
			continue
		var box: Dictionary = raw
		var head := HBoxContainer.new()
		parent.add_child(head)
		var label := Style32.label(str(box.get("title", "")), Style32.TEXT, Style32.BODY_SIZE)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		head.add_child(label)
		head.add_child(Style32.label(str(box.get("countText", "")), Style32.ACCENT, Style32.BODY_SIZE))
		var subtitle := str(box.get("subtitle", ""))
		if subtitle != "":
			_text(parent, subtitle, Style32.MUTED, 11)
		var items: Array = box.get("items", []) if box.get("items") is Array else []
		for raw_item: Variant in items:
			if not raw_item is Dictionary:
				continue
			var item: Dictionary = raw_item
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			parent.add_child(row)
			var item_label := Style32.label(str(item.get("label", item.get("id", ""))), Style32.TEXT, Style32.BODY_SIZE)
			item_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			item_label.clip_text = true
			row.add_child(item_label)
			var state := str(item.get("state", item.get("detail", "")))
			if state != "":
				row.add_child(Style32.label(state, Style32.DIM, 11))
			if item.has("options"):
				_options_row(row, item.get("options", []), bool(item.get("locked", false)))
		_options_row(parent, box.get("options", []), bool(box.get("locked", false)))


func _render_airdrop(parent: Control, model: Dictionary) -> void:
	var plans: Array = model.get("plans", [])
	if plans.is_empty():
		return
	for raw: Variant in plans:
		if not raw is Dictionary:
			continue
		var plan: Dictionary = raw
		var head := HBoxContainer.new()
		parent.add_child(head)
		var title := Style32.label(str(plan.get("title", "")), Style32.TEXT, Style32.BODY_SIZE)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.clip_text = true
		head.add_child(title)
		head.add_child(Style32.label(str(plan.get("status", "")), Style32.ACCENT, Style32.BODY_SIZE))
		var detail := _join_parts([str(plan.get("subtitle", "")), str(plan.get("detail", ""))])
		if detail != "":
			_text(parent, detail, Style32.DIM, 11)
		_options_row(parent, plan.get("options", []), bool(plan.get("locked", false)))


func _kv(parent: Control, caption: String, value: String) -> void:
	if caption == "" and value == "":
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var key := Style32.label(caption, Style32.DIM, Style32.BODY_SIZE)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key.clip_text = true
	row.add_child(key)
	row.add_child(Style32.label(value, Style32.TEXT, Style32.BODY_SIZE))


func _text(parent: Control, value: String, color: Color, font_size: int = Style32.BODY_SIZE) -> void:
	if value == "":
		return
	var label := Style32.label(value, color, font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)


func _options_row(parent: Control, raw_options: Variant, locked: bool) -> void:
	if not raw_options is Array or (raw_options as Array).is_empty():
		return
	var flow := HBoxContainer.new()
	flow.add_theme_constant_override("separation", 4)
	parent.add_child(flow)
	var reasons: Array = []
	for raw: Variant in raw_options:
		if not raw is Dictionary:
			continue
		var option: Dictionary = raw
		var action: Variant = option.get("action")
		if not action is Dictionary or (action as Dictionary).is_empty():
			continue
		var button := Style32.button(str(option.get("label", "执行")), Callable(),
			bool(option.get("primary", false)))
		button.focus_mode = Control.FOCUS_NONE
		button.disabled = locked or not bool(option.get("enabled", true))
		button.tooltip_text = str(option.get("tooltip", ""))
		if button.disabled:
			var why := str(option.get("disabledReason", option.get("tooltip", ""))).strip_edges()
			if why != "" and not reasons.has(why):
				reasons.append(why)
		button.pressed.connect(_emit_action.bind((action as Dictionary).duplicate(true)))
		flow.add_child(button)
	# 单个不可用项压暗之外，另给一行可见拒绝原因（不依赖悬停提示）。
	if not reasons.is_empty():
		_text(parent, "；".join(reasons), Style32.ALERT, 11)


func _emit_action(action: Dictionary) -> void:
	if action.is_empty():
		return
	action_requested.emit(action)


func _join_parts(parts: Array) -> String:
	var kept: Array = []
	for raw: Variant in parts:
		var text := str(raw)
		if text != "":
			kept.append(text)
	return " · ".join(kept)