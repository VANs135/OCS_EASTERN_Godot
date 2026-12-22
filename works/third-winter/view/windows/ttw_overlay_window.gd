extends RefCounted

## 第三冬作品层窗口插件：辅助卡全屏叠层与算子/标记摆位。

const SeriesTheme := preload("res://scripts/view/series_ui/series_theme.gd")


static func rebuild(host) -> void:
	if host._overlay == null:
		return
	host._overlay.visible = host._active_card != ""
	if not host._overlay.visible:
		host._overlay_open = false
		return
	host._overlay_open = true
	var card: Dictionary = host._card_lookup.get(host._active_card, {})
	var asset := str(card.get("asset", ""))
	var texture: Texture2D = host._texture(asset)
	host._overlay_tex.texture = texture
	var size_px: Vector2 = texture.get_size() if texture != null else Vector2(
		float(card.get("width", 960)), float(card.get("height", 640)))
	host._overlay_tex_size = size_px
	host._overlay_tex.position = Vector2.ZERO
	host._overlay_tex.size = Vector2(1, 1)
	for child in host._overlay_content.get_children():
		if child != host._overlay_tex:
			child.queue_free()
	host._overlay_counters.clear()
	var aux: Variant = host.view.get("frame", {}).get("auxiliaryCards")
	var entry: Variant = null
	if aux is Dictionary:
		entry = (aux as Dictionary).get(host._active_card)
	if entry is Dictionary:
		var aux_entry: Dictionary = entry
		for raw: Variant in aux_entry.get("counters", []):
			if not raw is Dictionary:
				continue
			host._overlay_counters.append({"kind": "counter", "data": raw})
		for raw: Variant in aux_entry.get("captions", []):
			if not raw is Dictionary:
				continue
			host._overlay_counters.append({"kind": "caption", "data": raw})
	layout(host)


static func layout(host) -> void:
	if host._overlay == null or not host._overlay.visible:
		return
	host._overlay.position = Vector2.ZERO
	host._overlay.size = host.workspace.size
	var usable := Rect2(8, 4, maxf(host.workspace.size.x - 16, 80), maxf(host.workspace.size.y - 6, 60))
	var tex_size: Vector2 = host._overlay_tex_size
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		tex_size = Vector2(960, 640)
	var scale := minf(usable.size.x / tex_size.x, usable.size.y / tex_size.y) * 0.98
	var card_size := tex_size * scale
	var card_pos := Vector2(usable.position.x + (usable.size.x - card_size.x) * 0.5,
		usable.position.y + (usable.size.y - card_size.y) * 0.5)
	host._overlay_content.position = card_pos
	host._overlay_content.size = card_size
	host._overlay_tex.position = Vector2.ZERO
	host._overlay_tex.size = card_size
	for raw: Variant in host._overlay_counters:
		var entry: Dictionary = raw
		if str(entry.get("kind", "")) == "counter":
			var data: Dictionary = entry.data
			if not data.has("_node") or not is_instance_valid(data.get("_node")):
				var tex := TextureRect.new()
				tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tex.mouse_filter = Control.MOUSE_FILTER_STOP
				tex.texture = host._texture(str(data.get("asset", "")))
				tex.tooltip_text = str(data.get("label", ""))
				tex.gui_input.connect(host._on_card_counter_input.bind(data))
				host._overlay_content.add_child(tex)
				data["_node"] = tex
			var node: TextureRect = data.get("_node")
			var csize := float(data.get("size", 44.0)) * scale
			node.position = Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0))) * scale
			node.size = Vector2(csize, csize)
			var counter_link := str(data.get("link", ""))
			if counter_link == "":
				counter_link = host.link_of_id(str(data.get("id", "")))
			var active: bool = str(data.get("id", "")) != "" \
				and counter_link == host._current_link() and host._current_link() != ""
			if active and (not data.has("_frame") or not is_instance_valid(data.get("_frame"))):
				var border := Panel.new()
				border.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var style := StyleBoxFlat.new()
				style.bg_color = Color(0, 0, 0, 0)
				style.border_color = SeriesTheme.GOLD
				style.set_border_width_all(2)
				border.add_theme_stylebox_override("panel", style)
				host._overlay_content.add_child(border)
				data["_frame"] = border
			if data.has("_frame") and is_instance_valid(data.get("_frame")):
				var border: Panel = data.get("_frame")
				border.visible = active
				if active:
					border.position = node.position - Vector2(2, 2)
					border.size = node.size + Vector2(4, 4)
			var badges: Array = data.get("badges", []) if data.get("badges") is Array else []
			if not badges.is_empty() and not data.has("_badge"):
				var badge: Dictionary = badges[0]
				var tag: Label = host._label(str(badge.get("text", "")), 9, SeriesTheme.TITLE)
				tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
				host._overlay_content.add_child(tag)
				data["_badge"] = tag
			if data.has("_badge") and is_instance_valid(data.get("_badge")):
				var tag: Label = data.get("_badge")
				tag.position = node.position + Vector2(0, -1)
				tag.size = Vector2(csize, 12)
		elif str(entry.get("kind", "")) == "caption":
			var caption: Dictionary = entry.data
			if not caption.has("_node") or not is_instance_valid(caption.get("_node")):
				var text: Label = host._label(str(caption.get("text", "")), 10, SeriesTheme.TITLE)
				text.mouse_filter = Control.MOUSE_FILTER_IGNORE
				host._overlay_content.add_child(text)
				caption["_node"] = text
			var label_node: Label = caption.get("_node")
			label_node.position = Vector2(float(caption.get("x", 0.0)), float(caption.get("y", 0.0))) * scale