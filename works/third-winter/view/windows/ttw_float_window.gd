extends RefCounted

## 第三冬作品层窗口插件：空军盒与离图空军整备浮窗。

const SeriesTheme := preload("res://scripts/view/series_ui/series_theme.gd")
const SIDE_NAMES := {"axis": "轴心", "soviet": "苏联"}


static func rebuild(host) -> void:
	host._float_panel.visible = false
	if host._float_mode == "":
		return
	var title_text := ""
	var subtitle := ""
	var rule_text := ""
	var items: Array = []
	var refit_base := {}
	match host._float_mode:
		"setup-air":
			title_text = "空军盒 · %s" % str(SIDE_NAMES.get(host._float_side, host._float_side))
			var assets: Variant = host.view.get("rosterAssets", {})
			for raw: Variant in host.waiting_air_entries(host._float_side):
				var entry: Dictionary = raw
				var id := str(entry.get("id", ""))
				var asset := str((assets as Dictionary).get(id, "")) if assets is Dictionary else ""
				items.append({"id": id, "asset": asset, "name": str(entry.get("label", id)), "badge": ""})
			subtitle = "待部署 %d 架" % items.size()
		"offmap-view":
			title_text = "地图外空军盒 · %s" % str(SIDE_NAMES.get(host._float_side, host._float_side))
			for raw: Variant in host._float_inventory.get("counters", []):
				if not raw is Dictionary:
					continue
				var counter: Dictionary = raw
				var badges: Array = counter.get("badges", []) if counter.get("badges") is Array else []
				var badge_text := ""
				if not badges.is_empty() and badges[0] is Dictionary:
					badge_text = str((badges[0] as Dictionary).get("text", ""))
				items.append({"id": str(counter.get("id", "")), "asset": str(counter.get("asset", "")),
					"name": str(counter.get("label", "")), "badge": badge_text})
			subtitle = "在册 %d 架" % items.size()
		"offmap-refit":
			rule_text = "15.1"
			refit_base = host._refit_base_entry()
			if refit_base.is_empty():
				host._float_mode = ""
				return
			var side_text := str(refit_base.get("side", ""))
			title_text = "地图外空军盒" + (" · %s" % SIDE_NAMES[side_text] if SIDE_NAMES.has(side_text) else "")
			for raw: Variant in refit_base.get("aircraft", []):
				if not raw is Dictionary:
					continue
				var craft: Dictionary = raw
				items.append({"id": str(craft.get("id", "")), "asset": str(craft.get("asset", "")),
					"name": str(craft.get("name", "")), "badge": ""})
			if bool(refit_base.get("blocked", false)):
				subtitle = "未抵消敌方 ZOC（15.1C）"
			else:
				subtitle = "费用 %dT · 已选 %d/1 · 已整备 %d 架" % [int(refit_base.get("cost", 0)),
					1 if host._refit_piece != "" else 0, int(refit_base.get("refitted", 0))]
		_:
			return
	host._float_panel.visible = true
	host._float_panel.configure(title_text, subtitle, rule_text, true)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	host._float_panel.content.add_child(flow)
	if items.is_empty():
		flow.add_child(host._label("无", 11, SeriesTheme.MUTED))
	for raw: Variant in items:
		var item: Dictionary = raw
		var id := str(item.get("id", ""))
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		var selected: bool = host._float_mode == "offmap-refit" and host._refit_piece == id
		var button: Button = host._icon_button(str(item.get("asset", "")), Vector2(64, 64), selected, true)
		button.tooltip_text = str(item.get("name", id))
		button.custom_minimum_size = Vector2(64, 64)
		match host._float_mode:
			"setup-air":
				button.pressed.connect(host._on_float_unit.bind(id))
			"offmap-refit":
				button.pressed.connect(host._on_refit_aircraft.bind(id))
			_:
				button.pressed.connect(func() -> void: pass)
		cell.add_child(button)
		var badge_text := str(item.get("badge", ""))
		if badge_text != "":
			var badge: Label = host._label(badge_text, 9, SeriesTheme.GOLD)
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cell.add_child(badge)
		flow.add_child(cell)
	if host._float_mode == "offmap-refit":
		var confirm: Button = host._make_button("确认整备", 32, 12)
		confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var can_confirm: bool = host._refit_piece != "" and int(refit_base.get("remaining", 0)) > 0 \
			and not bool(refit_base.get("blocked", false))
		confirm.disabled = not can_confirm
		confirm.pressed.connect(host._confirm_refit)
		host._float_panel.actions.add_child(confirm)
		var cancel: Button = host._make_button("取消", 32, 12)
		cancel.pressed.connect(host._close_float_pressed)
		host._float_panel.actions.add_child(cancel)
	host._float_panel.finish()


static func layout(host) -> void:
	if host._float_panel == null or not host._float_panel.visible:
		return
	var width := clampf(host.workspace.size.x - 24.0, 240.0, float(SeriesTheme.FLOAT_WIDTH))
	host._float_panel.size = Vector2(width, 0)
	host._float_panel.reset_size()
	var min_size: Vector2 = host._float_panel.get_combined_minimum_size()
	var height := clampf(min_size.y, 110.0, maxf(host.workspace.size.y - 16.0, 110.0))
	host._float_panel.size = Vector2(width, height)
	var pos := Vector2(maxf((host.workspace.size.x - width) * 0.5, 8.0), 10.0)
	pos.x = clampf(pos.x, 4.0, maxf(host.workspace.size.x - width - 4.0, 4.0))
	pos.y = clampf(pos.y, 2.0, maxf(host.workspace.size.y - height - 4.0, 2.0))
	host._float_panel.position = pos