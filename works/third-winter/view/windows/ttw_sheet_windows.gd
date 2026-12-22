extends RefCounted

## 第三冬作品层窗口插件：整备、战斗、终局、主动权与行动抽屉。

const SeriesTheme := preload("res://scripts/view/series_ui/series_theme.gd")
const SIDE_NAMES := {"axis": "轴心", "soviet": "苏联"}


static func fill(host, kind: String, content: VBoxContainer, actions: HBoxContainer,
		sheet_data: Dictionary) -> void:
	match kind:
		"refit":
			_fill_refit(host, content, actions, sheet_data)
		"combat":
			_fill_combat(host, content, sheet_data)
		"result":
			_fill_result(host, content, sheet_data)
		"initiative":
			_fill_initiative(host, content, sheet_data)
		"actions":
			_fill_actions(host, content, sheet_data)


static func _fill_actions(host, content: VBoxContainer, sheet_data: Dictionary) -> void:
	for raw: Variant in sheet_data.get("rows", []):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var button: Button = host._make_button(str(row.get("label", "")), 30, 11)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(host._send_row.bind(row))
		content.add_child(button)


static func _fill_refit(host, content: VBoxContainer, box: HBoxContainer, sheet_data: Dictionary) -> void:
	var base: Dictionary = sheet_data.base
	var aircraft: Array = base.get("aircraft", [])
	var base_label := str(base.get("hex", ""))
	if str(base.get("kind", "")) == "off-map-air":
		base_label = "罗马尼亚空军盒" if str(base.get("box", "")) == "rumania" else "离图空军盒"
	elif base_label == "":
		base_label = "空军基地"
	var line: Label = host._label("基地 %s · %d架" % [base_label, aircraft.size()], 11, SeriesTheme.DIM)
	content.add_child(line)
	if bool(base.get("blocked", false)):
		var blocked: Label = host._label("未抵消敌方 ZOC（15.1C）", 11, SeriesTheme.ALERT)
		content.add_child(blocked)
	if aircraft.is_empty():
		var empty: Label = host._label("无待整备飞机", 11, SeriesTheme.MUTED)
		content.add_child(empty)
	else:
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		content.add_child(grid)
		for raw: Variant in aircraft:
			var craft: Dictionary = raw
			var id := str(craft.get("id", ""))
			var button: Button = host._icon_button(str(craft.get("asset", "")), Vector2(64, 64),
				host._refit_piece == id, true)
			button.tooltip_text = str(craft.get("name", id))
			button.custom_minimum_size = Vector2(64, 64)
			button.pressed.connect(host._on_refit_aircraft.bind(id))
			grid.add_child(button)
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 10)
	var picked := 1 if host._refit_piece != "" else 0
	var status_text := "已选 %d/1" % picked
	status_text += " · 费用 %dT" % int(base.get("cost", 0))
	status_text += " · 已整备 %d 架" % int(base.get("refitted", 0))
	status.add_child(host._label(status_text, 10, SeriesTheme.DIM))
	content.add_child(status)
	var confirm: Button = host._make_button("确认整备", 32, 12)
	confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var can_confirm: bool = host._refit_piece != "" and int(base.get("remaining", 0)) > 0 \
		and not bool(base.get("blocked", false))
	confirm.disabled = not can_confirm
	confirm.pressed.connect(host._confirm_refit)
	box.add_child(confirm)


static func _fill_combat(host, content: VBoxContainer, sheet_data: Dictionary) -> void:
	var info: Dictionary = sheet_data.info
	for raw_group: Variant in info.get("groups", []):
		if not raw_group is Dictionary:
			continue
		var group: Dictionary = raw_group
		var counters: Array = group.get("counters", [])
		if counters.is_empty():
			continue
		content.add_child(host._label(str(group.get("title", "")), 11, SeriesTheme.MUTED))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		content.add_child(row)
		for raw_counter: Variant in counters:
			var counter: Dictionary = raw_counter
			var cell := VBoxContainer.new()
			cell.add_theme_constant_override("separation", 2)
			var card: Button = host._icon_button(str(counter.get("asset", "")), Vector2(52, 52), false, false)
			card.tooltip_text = str(counter.get("name", ""))
			cell.add_child(card)
			var pips := HBoxContainer.new()
			pips.add_theme_constant_override("separation", 1)
			pips.alignment = BoxContainer.ALIGNMENT_CENTER
			var total := int(counter.get("steps", 1))
			var lost := int(counter.get("lost", 0))
			for index in total:
				var pip := ColorRect.new()
				pip.custom_minimum_size = Vector2(6, 3)
				pip.color = SeriesTheme.ALERT if index < lost else SeriesTheme.ACCENT
				pips.add_child(pip)
			cell.add_child(pips)
			row.add_child(cell)
	var actions: Array = host.view.get("actions", [])
	var rows := _action_rows_for_sheet(actions)
	for raw_row: Variant in rows:
		var row_data: Dictionary = raw_row
		var actions_list: Array = row_data.get("actions", []) if row_data.get("actions") is Array else []
		if actions_list.is_empty() and str(row_data.get("key", "")) == "":
			var wait: Label = host._label(str(row_data.get("label", "")), 11, SeriesTheme.MUTED)
			wait.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			content.add_child(wait)
			continue
		var button: Button = host._make_button(str(row_data.get("label", "")), 30, 11)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(host._send_row.bind(row_data))
		content.add_child(button)


static func _fill_result(host, content: VBoxContainer, sheet_data: Dictionary) -> void:
	var info: Dictionary = sheet_data.get("victory", {})
	var status: Dictionary = host.view.get("status", {}) if host.view.get("status") is Dictionary else {}
	if info.is_empty():
		content.add_child(host._label("对局已结束", 11, SeriesTheme.TEXT))
		return
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	content.add_child(grid)
	var outcome := str(info.get("winner", info.get("outcome", "")))
	var outcome_text := "平局" if outcome == "draw" else "%s胜" % str(SIDE_NAMES.get(outcome, outcome))
	grid.add_child(host._label("结果", 11, SeriesTheme.MUTED))
	grid.add_child(host._label(outcome_text, 11, SeriesTheme.TITLE))
	var level := str(info.get("level", info.get("degree", "")))
	if level != "":
		grid.add_child(host._label("等级", 11, SeriesTheme.MUTED))
		grid.add_child(host._label(str({"major": "大胜", "minor": "小胜", "draw": "平局"}.get(level, level)), 11, SeriesTheme.TEXT))
	if info.has("vp"):
		grid.add_child(host._label("VP", 11, SeriesTheme.MUTED))
		grid.add_child(host._label("苏联 %+d" % int(info.get("vp", 0)), 11, SeriesTheme.TEXT))
	elif info.has("outcome") and status.has("vp"):
		grid.add_child(host._label("VP", 11, SeriesTheme.MUTED))
		grid.add_child(host._label("苏联 %+d" % int(status.get("vp", 0)), 11, SeriesTheme.TEXT))
	if info.has("sovietVp") or info.has("axisVp"):
		grid.add_child(host._label("分项", 11, SeriesTheme.MUTED))
		grid.add_child(host._label("苏 %d · 轴 %d" % [int(info.get("sovietVp", 0)),
			int(info.get("axisVp", 0))], 11, SeriesTheme.TEXT))
	var turn := int(info.get("turn", status.get("turn", 0)))
	if turn > 0:
		grid.add_child(host._label("回合", 11, SeriesTheme.MUTED))
		grid.add_child(host._label(str(turn), 11, SeriesTheme.TEXT))
	var reason := str(info.get("reason", ""))
	if reason != "":
		grid.add_child(host._label("原因", 11, SeriesTheme.MUTED))
		grid.add_child(host._label(str({"april-mud": "四月泥泞", "turn-limit": "回合终了",
			"evacuation": "撤离结算"}.get(reason, reason)), 11, SeriesTheme.TEXT))


static func _fill_initiative(host, content: VBoxContainer, sheet_data: Dictionary) -> void:
	var info: Dictionary = sheet_data.info
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	content.add_child(grid)
	grid.add_child(host._label("当前回合", 11, SeriesTheme.MUTED))
	var first := str(info.get("first", "soviet"))
	var turn_text := "%d/%d %s先手" % [int(info.get("turn", 1)), int(info.get("turns", 0)),
		str(SIDE_NAMES.get(first, first))]
	grid.add_child(host._label(turn_text, 11, SeriesTheme.TEXT))
	grid.add_child(host._label("主动权", 11, SeriesTheme.MUTED))
	var value_text := "待掷"
	if bool(info.get("rolled", false)):
		var winner := str(info.get("winner", ""))
		if str(info.get("source", "")) == "event":
			value_text = "%s胜" % str(SIDE_NAMES.get(winner, winner))
		else:
			value_text = "苏 %d · 轴 %d %s胜" % [int(info.get("sovietDice", 0)),
				int(info.get("axisDice", 0)), str(SIDE_NAMES.get(winner, winner))]
	grid.add_child(host._label(value_text, 11, SeriesTheme.TEXT))
	for raw: Variant in host.view.get("actions", []):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var button: Button = host._make_button(str(row.get("label", "")), 32, 12)
		button.pressed.connect(host._send_row.bind(row))
		content.add_child(button)


static func _action_rows_for_sheet(actions: Array) -> Array:
	var rows: Array = []
	for raw: Variant in actions:
		if raw is Dictionary:
			rows.append(raw)
	return rows