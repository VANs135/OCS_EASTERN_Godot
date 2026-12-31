extends Control

## 开局前剧本选择页（L1 通规组件，896×414 设计画板）。
## 页面只吃 PregameSetupModel.build() 生成的视图模型：左列分组剧本卡，右列一条决策列。
## 不读文件、不写作品名/专规词、不判断规则；事件由外层菜单接收后再写会话请求。

signal scenario_picked(scenario_id: String, teaching: bool)
signal option_toggled(option_id: String)
signal options_toggled(expanded: bool)
signal mode_picked(mode_id: String)
signal primary_pressed()
signal list_scrolled(value: float)

const Kit := preload("res://scripts/view/pregame/pregame_kit.gd")

var initial_scroll := 0

const LEFT_POS := Vector2(24, 72)
const LEFT_SIZE := Vector2(516, 326)
const RIGHT_POS := Vector2(550, 72)
const RIGHT_SIZE := Vector2(322, 326)


func build(parent: Node, model: Dictionary) -> void:
	position = Vector2.ZERO
	size = Vector2(896, 414)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if get_parent() == null:
		parent.add_child(self)
	_clear()
	_build_left(model.get("groups", []) as Array)
	_build_right(model.get("detail", {}) as Dictionary)


func _clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()


func _build_left(groups: Array) -> void:
	var panel := Kit.panel(self, LEFT_POS, LEFT_SIZE, Kit.PANEL_DEEP, Kit.BORDER, 3)
	Kit.label(panel, "选择剧本", Vector2(12, 9), 16, Kit.TEXT)
	var count_label := Kit.label_box(panel, "", Rect2(LEFT_SIZE.x - 130, 15, 118, 16), 10,
		Kit.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(12, 38)
	scroll.size = Vector2(LEFT_SIZE.x - 24, LEFT_SIZE.y - 48)
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(scroll)
	Kit.style_scroll(scroll)
	scroll.get_v_scroll_bar().value_changed.connect(func(value: float) -> void:
		list_scrolled.emit(value))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 3)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var seen := {}
	for raw_group: Variant in groups:
		if not raw_group is Dictionary:
			continue
		var group: Dictionary = raw_group
		var header := HBoxContainer.new()
		header.custom_minimum_size.y = 22
		header.add_theme_constant_override("separation", 8)
		list.add_child(header)
		var title := Label.new()
		title.text = str(group.get("title", ""))
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.add_theme_font_override("font", Kit.font_cn_heavy())
		title.add_theme_font_size_override("font_size", 12)
		title.add_theme_color_override("font_color", Kit.TEXT_MAIN)
		header.add_child(title)
		var note := Label.new()
		note.text = str(group.get("note", ""))
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		note.clip_text = true
		note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		note.add_theme_font_override("font", Kit.font_cn())
		note.add_theme_font_size_override("font_size", 10)
		note.add_theme_color_override("font_color", Kit.TEXT_MUTED)
		header.add_child(note)
		for raw_card: Variant in group.get("cards", []):
			if raw_card is Dictionary:
				_add_card(list, raw_card)
				seen[str(raw_card.get("id", ""))] = true
	count_label.text = "%d 个剧本" % seen.size()
	if initial_scroll > 0:
		call_deferred("_restore_scroll", scroll)


func _restore_scroll(scroll: ScrollContainer) -> void:
	if is_instance_valid(scroll):
		scroll.scroll_vertical = initial_scroll


func _add_card(list: VBoxContainer, card_data: Dictionary) -> void:
	var selected := bool(card_data.get("selected", false))
	var locked := bool(card_data.get("locked", false))
	var row := Panel.new()
	row.custom_minimum_size = Vector2(LEFT_SIZE.x - 30, 30)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_stylebox_override("panel", Kit.box(
		Kit.PANEL_ALT if selected else Kit.PANEL_DEEP,
		Kit.TEXT_MUTED if selected else Kit.BORDER, 1, 2))
	list.add_child(row)
	if selected:
		var mark := ColorRect.new()
		mark.color = Kit.TEXT_2
		mark.position = Vector2.ZERO
		mark.size = Vector2(2, 30)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(mark)
	var ink := Kit.TEXT if selected else (Kit.TEXT_DIM if locked else Kit.TEXT_MAIN)
	Kit.label(row, str(card_data.get("numberText", "")), Vector2(9, 7), 11,
		Kit.TEXT_MUTED, true)
	Kit.label(row, str(card_data.get("title", "")), Vector2(36, 6), 12, ink)
	# 日期列放得下「1943.09.26–1944.04.26」这种首末回合区间（21 字符约 116px）：列宽被裁时
	# 右对齐会把首个字符推到框外，看起来像年份少了开头一位。
	Kit.label_box(row, str(card_data.get("dateText", "")), Rect2(186, 8, 126, 15), 10,
		Kit.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT, true)
	Kit.label_box(row, str(card_data.get("turnsText", "")), Rect2(316, 8, 56, 15), 10,
		Kit.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	var tag_text := "未开放" if locked else str(card_data.get("tag", ""))
	Kit.label_box(row, tag_text, Rect2(376, 8, 80, 15), 10,
		Kit.WARN if locked else Kit.TEXT_2, HORIZONTAL_ALIGNMENT_RIGHT)
	Kit.label_box(row, "✓" if selected else "", Rect2(460, 6, 16, 16), 11,
		Kit.TEXT_2, HORIZONTAL_ALIGNMENT_RIGHT)
	Kit.hit(row, Vector2.ZERO, Vector2(LEFT_SIZE.x - 30, 30),
		scenario_picked.emit.bind(str(card_data.get("id", "")), bool(card_data.get("teaching", false))))


func _build_right(detail: Dictionary) -> void:
	var panel := Kit.panel(self, RIGHT_POS, RIGHT_SIZE, Kit.PANEL_DEEP, Kit.BORDER, 3)
	if bool(detail.get("empty", false)):
		Kit.label(panel, "作品目录没有可列出的剧本。", Vector2(14, 40), 12, Kit.WARN)
		return
	Kit.label(panel, "对局设置", Vector2(12, 9), 14, Kit.TEXT)
	Kit.label_box(panel, str(detail.get("numberLabel", "")), Rect2(RIGHT_SIZE.x - 100, 12, 88, 16),
		10, Kit.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(10, 36)
	scroll.size = Vector2(RIGHT_SIZE.x - 20, 240)
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(scroll)
	Kit.style_scroll(scroll)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 5)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	_add_facts(body, detail.get("facts", []) as Array)
	var player_note := str(detail.get("playerNote", ""))
	if not player_note.is_empty():
		var note := Label.new()
		note.text = player_note
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		note.add_theme_font_override("font", Kit.font_cn())
		note.add_theme_font_size_override("font_size", 10)
		note.add_theme_color_override("font_color", Kit.WARN)
		body.add_child(note)
	_add_modes(body, detail)
	_add_options(body, detail.get("options", {}) as Dictionary)
	var primary: Dictionary = detail.get("primary", {})
	var enabled := bool(primary.get("enabled", false))
	var button := Kit.button(panel, str(primary.get("label", "进入初设 →")),
		Vector2(10, 284), RIGHT_SIZE.x - 20, 34,
		"primary" if enabled else "muted", 13)
	if enabled:
		button.pressed.connect(primary_pressed.emit)
	else:
		button.disabled = true
		button.mouse_default_cursor_shape = Control.CURSOR_ARROW


func _add_facts(body: VBoxContainer, facts: Array) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 1)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(grid)
	for raw: Variant in facts:
		if not raw is Dictionary:
			continue
		var fact: Dictionary = raw
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 5)
		grid.add_child(row)
		var key := Label.new()
		key.text = str(fact.get("label", ""))
		key.custom_minimum_size.x = 30
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key.add_theme_font_override("font", Kit.font_cn())
		key.add_theme_font_size_override("font_size", 10)
		key.add_theme_color_override("font_color", Kit.TEXT_MUTED)
		row.add_child(key)
		var value := Label.new()
		value.text = str(fact.get("value", "—"))
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.mouse_filter = Control.MOUSE_FILTER_IGNORE
		value.clip_text = true
		value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		value.add_theme_font_override("font", Kit.font_cn_heavy())
		value.add_theme_font_size_override("font_size", 11)
		value.add_theme_color_override("font_color", Kit.TEXT_MAIN)
		row.add_child(value)


func _add_modes(body: VBoxContainer, detail: Dictionary) -> void:
	var heading := Label.new()
	heading.text = str(detail.get("modeTitle", "对局模式"))
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_font_override("font", Kit.font_cn_heavy())
	heading.add_theme_font_size_override("font_size", 11)
	heading.add_theme_color_override("font_color", Kit.TEXT_MAIN)
	body.add_child(heading)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	body.add_child(row)
	for raw: Variant in detail.get("modeItems", []):
		if not raw is Dictionary:
			continue
		var item: Dictionary = raw
		var selected := bool(item.get("selected", false))
		var chip := Panel.new()
		chip.custom_minimum_size = Vector2(56, 24)
		chip.add_theme_stylebox_override("panel", Kit.box(
			Kit.PANEL_ALT if selected else Kit.PANEL_DEEP,
			Kit.TEXT_2 if selected else Kit.BORDER, 1, 2))
		row.add_child(chip)
		var text := Kit.label_box(chip, str(item.get("label", "")), Rect2(0, 0, 56, 24), 11,
			Kit.TEXT if selected else Kit.TEXT_2, HORIZONTAL_ALIGNMENT_CENTER)
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		Kit.hit(chip, Vector2.ZERO, Vector2(56, 24), mode_picked.emit.bind(str(item.get("id", ""))))
	var note := Label.new()
	note.text = str(detail.get("modeNote", ""))
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.add_theme_font_override("font", Kit.font_cn())
	note.add_theme_font_size_override("font_size", 10)
	note.add_theme_color_override("font_color", Kit.TEXT_MUTED)
	body.add_child(note)


func _add_options(body: VBoxContainer, options: Dictionary) -> void:
	if not bool(options.get("present", false)):
		return
	var heading_row := HBoxContainer.new()
	heading_row.add_theme_constant_override("separation", 4)
	body.add_child(heading_row)
	var heading := Label.new()
	heading.text = str(options.get("title", "可选规则"))
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_font_override("font", Kit.font_cn_heavy())
	heading.add_theme_font_size_override("font_size", 11)
	heading.add_theme_color_override("font_color", Kit.TEXT_MAIN)
	heading_row.add_child(heading)
	var code_text := str(options.get("code", ""))
	if not code_text.is_empty():
		var code := Label.new()
		code.text = code_text
		code.mouse_filter = Control.MOUSE_FILTER_IGNORE
		code.add_theme_font_override("font", Kit.font_latin())
		code.add_theme_font_size_override("font_size", 10)
		code.add_theme_color_override("font_color", Kit.TEXT_MUTED)
		heading_row.add_child(code)
	if bool(options.get("forbidden", false)):
		var blocked := Kit.panel(body, Vector2.ZERO, Vector2(RIGHT_SIZE.x - 24, 26),
			Kit.PANEL, Kit.BORDER, 2)
		blocked.custom_minimum_size = Vector2(RIGHT_SIZE.x - 24, 26)
		Kit.label_box(blocked, str(options.get("notice", "本剧本不采用可选规则")),
			Rect2(8, 6, RIGHT_SIZE.x - 40, 16), 10, Kit.TEXT_DIM)
		return
	var expanded := bool(options.get("expanded", false))
	var toggle := Panel.new()
	toggle.custom_minimum_size = Vector2(RIGHT_SIZE.x - 24, 26)
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle.add_theme_stylebox_override("panel", Kit.box(Kit.PANEL, Kit.BORDER, 1, 2))
	body.add_child(toggle)
	var summary := Kit.label(toggle, str(options.get("countText", "已采用 0 项")),
		Vector2(8, 6), 10, Kit.TEXT_2)
	summary.tooltip_text = "点击展开或收起"
	Kit.label_box(toggle, "▾" if expanded else "▸", Rect2(RIGHT_SIZE.x - 52, 3, 16, 18), 13,
		Kit.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	Kit.hit(toggle, Vector2.ZERO, Vector2(RIGHT_SIZE.x - 24, 26),
		options_toggled.emit.bind(not expanded))
	if not expanded:
		return
	for raw: Variant in options.get("items", []):
		if not raw is Dictionary:
			continue
		var item: Dictionary = raw
		var checked := bool(item.get("checked", false))
		var row := Panel.new()
		row.custom_minimum_size = Vector2(RIGHT_SIZE.x - 24, 34)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_stylebox_override("panel", Kit.box(
			Kit.PANEL_ALT if checked else Kit.PANEL_DEEP,
			Kit.TEXT_MUTED if checked else Kit.BORDER, 1, 2))
		body.add_child(row)
		if checked:
			var mark := ColorRect.new()
			mark.color = Kit.TEXT_2
			mark.position = Vector2.ZERO
			mark.size = Vector2(2, 34)
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(mark)
		var label := Label.new()
		label.text = str(item.get("label", ""))
		label.position = Vector2(9, 3)
		label.size = Vector2(RIGHT_SIZE.x - 82, 28)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", Kit.font_cn())
		label.add_theme_font_size_override("font_size", 10)
		label.add_theme_color_override("font_color", Kit.TEXT_MAIN if checked else Kit.TEXT_2)
		row.add_child(label)
		var box := Panel.new()
		box.position = Vector2(RIGHT_SIZE.x - 62, 10)
		box.size = Vector2(14, 14)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_stylebox_override("panel", Kit.box(
			Kit.TEXT_2 if checked else Kit.FIELD,
			Kit.TEXT_2 if checked else Kit.BORDER_LIGHT, 1, 2))
		row.add_child(box)
		if checked:
			Kit.label_box(box, "✓", Rect2(0, -1, 14, 14), 10, Kit.TEXT_DARK,
				HORIZONTAL_ALIGNMENT_CENTER)
		Kit.hit(row, Vector2.ZERO, Vector2(RIGHT_SIZE.x - 24, 34),
			option_toggled.emit.bind(str(item.get("id", ""))))