extends RefCounted

## 第三冬作品层窗口插件：初设与开局抽屉。
## 只构建控件与事件委托，不持有会话状态；界面骨架与主题令牌来自通规集。

const SeriesTheme := preload("res://scripts/view/series_ui/series_theme.gd")


static func fill(host, sheet_data: Dictionary) -> void:
	var setup_now: Dictionary = sheet_data.get("setup", {})
	var pending_now: Dictionary = setup_now.get("pending", {})
	var pending_count := int(pending_now.get("ground", 0)) + int(pending_now.get("supply", 0)) \
		+ int(pending_now.get("air", 0))
	var tab_key := _selected_tab(host)
	for raw: Node in host.tabs.get_children():
		host.tabs.remove_child(raw)
		raw.queue_free()
	var tab_specs := [["ground", "地面与基地"], ["supply", "SP 与运输点"], ["air", "飞机"]]
	for spec: Array in tab_specs:
		var key := str(spec[0])
		var tab_button: Button = host._make_button("%s %d" % [str(spec[1]), int(pending_now.get(key, 0))], 24, 9)
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if key == tab_key:
			tab_button.add_theme_color_override("font_color", SeriesTheme.TITLE)
			tab_button.add_theme_stylebox_override("normal",
				host._style(SeriesTheme.SELECTED, SeriesTheme.TITLE, 1, 2))
			tab_button.add_theme_stylebox_override("hover",
				host._style(SeriesTheme.SELECTED, SeriesTheme.TITLE, 1, 2))
		tab_button.pressed.connect(host._setup_tab_pressed.bind(key))
		host.tabs.add_child(tab_button)
	if tab_key == "air":
		host.content.add_child(_build_air_pickbar(host, setup_now))
	elif str(setup_now.get("choiceSelected", "")) != "":
		var choice_pickbar := _build_choice_pickbar(host, setup_now)
		if choice_pickbar != null:
			host.content.add_child(choice_pickbar)
	match tab_key:
		"ground":
			_fill_ground(host, host.content, setup_now)
		"supply":
			_fill_supply(host, host.content, setup_now)
		"air":
			_fill_air(host, host.content, setup_now)
	var scripted_now := bool(setup_now.get("scripted", false))
	var primary_action_value: Variant = setup_now.get("primaryAction", {})
	var has_primary_action := primary_action_value is Dictionary and not (primary_action_value as Dictionary).is_empty()
	var show_footer := has_primary_action if scripted_now else pending_count > 0
	if show_footer:
		if scripted_now:
			var primary_button: Button = host._setup_primary_button(str(setup_now.get("primaryLabel", "")), 30)
			primary_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			primary_button.pressed.connect(host._setup_primary_action_pressed)
			host.actions.add_child(primary_button)
		else:
			var auto_button: Button = host._make_button("自动放置", 30, 9)
			auto_button.custom_minimum_size = Vector2(108, 30)
			auto_button.disabled = pending_count <= 0
			auto_button.pressed.connect(host._setup_auto_place_pressed)
			host.actions.add_child(auto_button)
			var complete_button: Button = host._setup_primary_button("确认", 30)
			complete_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			complete_button.pressed.connect(host._complete_setup_pressed.bind(str(setup_now.get("side", ""))))
			host.actions.add_child(complete_button)


static func _selected_tab(host) -> String:
	if host._setup_tab == "ground" or host._setup_tab == "supply" or host._setup_tab == "air":
		return host._setup_tab
	return "ground"


static func _fill_ground(host, content: VBoxContainer, setup_now: Dictionary) -> void:
	var pending_now: Dictionary = setup_now.get("pending", {})
	var scripted_now := bool(setup_now.get("scripted", false))
	var step_kind := str(setup_now.get("stepKind", ""))
	content.add_child(host._label("待落位 %d 项" % int(pending_now.get("ground", 0)), 9, SeriesTheme.MUTED))
	if scripted_now:
		if step_kind == "place":
			var card_value: Variant = setup_now.get("currentCard", {})
			if card_value is Dictionary and not (card_value as Dictionary).is_empty():
				var card: Dictionary = card_value
				content.add_child(host._setup_divider())
				var card_row := HBoxContainer.new()
				card_row.add_theme_constant_override("separation", 8)
				content.add_child(card_row)
				var unit_chip: Button = host._icon_button(str(card.get("asset", "")), Vector2(40, 40), false, false)
				unit_chip.tooltip_text = str(card.get("name", ""))
				card_row.add_child(unit_chip)
				var card_labels := VBoxContainer.new()
				card_labels.add_theme_constant_override("separation", 1)
				card_labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				card_row.add_child(card_labels)
				var name_label: Label = host._label(str(card.get("name", "")), 10, SeriesTheme.TEXT)
				name_label.clip_text = true
				card_labels.add_child(name_label)
				card_labels.add_child(host._label("剩 %d" % int(pending_now.get("ground", 0)), 9, SeriesTheme.DIM))
			return
		if step_kind == "draw":
			content.add_child(host._setup_divider())
			var draw_row := HBoxContainer.new()
			draw_row.add_theme_constant_override("separation", 6)
			content.add_child(draw_row)
			draw_row.add_child(host._label("警戒营", 10, SeriesTheme.TEXT))
			var spacer := Control.new()
			spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			draw_row.add_child(spacer)
			draw_row.add_child(host._label("剩 %d" % int(setup_now.get("drawRemaining", 0)), 9, SeriesTheme.DIM))
			return
		if step_kind != "confirm":
			return
	_fill_choices(host, content, setup_now, "ground")
	var posture_rows: Array = setup_now.get("postureRows", []) if setup_now.get("postureRows") is Array else []
	if not posture_rows.is_empty():
		content.add_child(host._setup_divider())
		content.add_child(host._label("姿态", 9, SeriesTheme.MUTED))
		for raw: Variant in posture_rows:
			if not raw is Dictionary:
				continue
			var row: Dictionary = raw
			var posture_button: Button = host._make_button(str(row.get("label", "")), 28, 10)
			posture_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			posture_button.pressed.connect(host._send_row.bind(row))
			content.add_child(posture_button)


static func _fill_supply(host, content: VBoxContainer, setup_now: Dictionary) -> void:
	var pending_now: Dictionary = setup_now.get("pending", {})
	content.add_child(host._label("待落位 %d 项" % int(pending_now.get("supply", 0)), 9, SeriesTheme.MUTED))
	_fill_choices(host, content, setup_now, "supply")


static func _choices_of(setup_now: Dictionary, category: String) -> Array:
	var result := []
	var raw_list: Variant = setup_now.get("choices", [])
	if not raw_list is Array:
		return result
	for raw: Variant in raw_list:
		if raw is Dictionary and str((raw as Dictionary).get("category", "ground")) == category:
			result.append(raw)
	return result


static func _fill_choices(host, content: VBoxContainer, setup_now: Dictionary, category: String) -> void:
	var choices := _choices_of(setup_now, category)
	if choices.is_empty():
		return
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	content.add_child(grid)
	for raw: Variant in choices:
		if not raw is Dictionary:
			continue
		var choice: Dictionary = raw
		var choice_id := str(choice.get("id", ""))
		var is_selected := bool(choice.get("selected", false))
		var card: Button = host._icon_button(str(choice.get("asset", "")), Vector2(40, 40), is_selected, true)
		card.tooltip_text = str(choice.get("name", choice_id))
		var remaining := int(choice.get("remaining", 0))
		if int(choice.get("count", 0)) > 1 and remaining > 0:
			var badge: Label = host._label(str(remaining), 7, Color("#f4f7f4"))
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			badge.add_theme_stylebox_override("normal",
				host._style(Color("#262b28"), Color("#c9cfcb"), 1, 1, 2, 0))
			badge.position = Vector2(24, 26)
			badge.size = Vector2(14, 12)
			card.add_child(badge)
		card.pressed.connect(host._setup_choice_pick_pressed.bind(choice_id))
		grid.add_child(card)


static func _choice_by_id(setup_now: Dictionary, choice_id: String) -> Dictionary:
	var raw_list: Variant = setup_now.get("choices", [])
	if raw_list is Array:
		for raw: Variant in raw_list:
			if raw is Dictionary and str((raw as Dictionary).get("id", "")) == choice_id:
				return raw
	return {}


static func _build_choice_pickbar(host, setup_now: Dictionary) -> Control:
	var selected := str(setup_now.get("choiceSelected", ""))
	var choice := _choice_by_id(setup_now, selected)
	if choice.is_empty():
		return null
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	margin.add_child(row)
	var cancel: Button = host._make_button("取消选格", 22, 9)
	cancel.pressed.connect(host._setup_choice_pick_pressed.bind(""))
	row.add_child(cancel)
	row.add_child(host._label(str(choice.get("name", selected)), 9, SeriesTheme.TEXT))
	row.add_child(host._label("剩 %d" % int(choice.get("remaining", 0)), 9, SeriesTheme.DIM))
	return margin


static func air_all_chips(setup_now: Dictionary) -> Array:
	var chips: Array = []
	var air_now: Dictionary = setup_now.get("air", {})
	var groups: Array = air_now.get("groups", []) if air_now.get("groups") is Array else []
	for raw_group: Variant in groups:
		if not raw_group is Dictionary:
			continue
		var group_chips: Variant = (raw_group as Dictionary).get("chips", [])
		if group_chips is Array:
			for chip_raw: Variant in group_chips:
				if chip_raw is Dictionary:
					chips.append(chip_raw)
	return chips


static func _air_chip_by_id(setup_now: Dictionary, piece_id: String) -> Dictionary:
	for raw: Variant in air_all_chips(setup_now):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == piece_id:
			return raw
	return {}


static func _fill_air(host, content: VBoxContainer, setup_now: Dictionary) -> void:
	var air_now: Dictionary = setup_now.get("air", {})
	var groups: Array = air_now.get("groups", []) if air_now.get("groups") is Array else []
	if groups.is_empty():
		content.add_child(host._label("待落位 0 项", 9, SeriesTheme.MUTED))
		return
	var selected := str(air_now.get("selected", ""))
	for group_index in groups.size():
		var raw_group: Variant = groups[group_index]
		if not raw_group is Dictionary:
			continue
		var group: Dictionary = raw_group
		if group_index > 0:
			content.add_child(host._setup_divider())
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		content.add_child(head)
		head.add_child(host._label(str(group.get("label", "")), 9, SeriesTheme.MUTED))
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(spacer)
		head.add_child(host._label(str(int(group.get("count", 0))), 9, SeriesTheme.DIM))
		var grid := GridContainer.new()
		grid.columns = 6
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		content.add_child(grid)
		var group_chips: Array = group.get("chips", []) if group.get("chips") is Array else []
		for raw_chip: Variant in group_chips:
			if not raw_chip is Dictionary:
				continue
			var chip: Dictionary = raw_chip
			var piece_id := str(chip.get("id", ""))
			var placed := bool(chip.get("placed", false))
			var is_selected := selected != "" and selected == piece_id
			var card: Button = host._icon_button(str(chip.get("asset", "")), Vector2(40, 40), is_selected, true)
			card.tooltip_text = str(chip.get("name", piece_id))
			if placed:
				card.modulate = Color(1, 1, 1, 0.36)
				card.pressed.connect(host._setup_air_return_pressed.bind(str(setup_now.get("side", "")), piece_id))
			else:
				if bool(chip.get("reduced", false)):
					var badge: Label = host._label("减", 7, Color("#ffd9d0"))
					badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
					badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					badge.add_theme_stylebox_override("normal",
						host._style(Color("#5a1d14"), Color("#c86a5a"), 1, 1, 2, 0))
					badge.position = Vector2(26, 28)
					badge.size = Vector2(12, 10)
					card.add_child(badge)
				card.pressed.connect(host._setup_air_pick_pressed.bind(piece_id))
			grid.add_child(card)


static func _build_air_pickbar(host, setup_now: Dictionary) -> Control:
	var air_now: Dictionary = setup_now.get("air", {})
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	margin.add_child(row)
	var selected := str(air_now.get("selected", ""))
	if selected != "":
		var chip := _air_chip_by_id(setup_now, selected)
		var offmap_bases: Array = air_now.get("offmapBases", []) if air_now.get("offmapBases") is Array else []
		for raw_base: Variant in offmap_bases:
			var base_name := str((raw_base as Dictionary).get("box", "")) if raw_base is Dictionary else str(raw_base)
			if base_name == "":
				continue
			var label_text := "入盒"
			if offmap_bases.size() > 1:
				label_text = "入盒·%s" % _box_short_name(base_name)
			var box_button: Button = host._make_button(label_text, 22, 9)
			box_button.pressed.connect(host._setup_air_box_pressed.bind(selected, base_name))
			row.add_child(box_button)
		var cancel: Button = host._make_button("取消选格", 22, 9)
		cancel.pressed.connect(host._setup_air_pick_pressed.bind(""))
		row.add_child(cancel)
		row.add_child(host._label(str(chip.get("name", selected)), 9, SeriesTheme.TEXT))
		var definition := str(chip.get("definition", ""))
		var remaining := 0
		for raw: Variant in air_all_chips(setup_now):
			if raw is Dictionary and not bool((raw as Dictionary).get("placed", false)) \
					and str((raw as Dictionary).get("definition", "")) == definition:
				remaining += 1
		row.add_child(host._label("剩 %d" % remaining, 9, SeriesTheme.DIM))
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(spacer)
	else:
		var spacer_left := Control.new()
		spacer_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(spacer_left)
	row.add_child(host._label("盒 %d" % int(air_now.get("boxCount", 0)), 9, SeriesTheme.DIM))
	return margin


static func _box_short_name(base_name: String) -> String:
	match base_name:
		"rumania":
			return "罗马尼亚"
		"east":
			return "东线"
	return base_name