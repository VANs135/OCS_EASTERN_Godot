extends Node2D

## EASTERN 地图显示层。规则全部由 Node 引擎结算，Godot 只负责显示与转发输入。
## 对局壳走 v32 极简布局：顶栏 44、底行 22、图片堆叠条、图片阵列会话窗与右键菜单。

const Shell := preload("res://works/third-winter/view/ttw_ui.gd")
const AssetPaths := preload("res://scripts/view/asset_paths.gd")
const SeriesTheme := preload("res://scripts/view/series_ui/series_theme.gd")
const SeriesL2Panel := preload("res://scripts/view/series_l2_ui/series_l2_panel.gd")
const MIN_FIT_ZOOM := 0.32
const MIN_ZOOM := 0.12
const MAX_ZOOM := 3.5
const DRAG_THRESHOLD := 5.0
const TOUCH_DRAG_THRESHOLD := 8.0
const LONG_PRESS_SECONDS := 0.5

var model: Dictionary = {}
var view: Dictionary = {}
var bridge: Node
var camera: Camera2D
var map_texture: Texture2D
var _textures: Dictionary = {}
var _asset_dirs: Array = []
var _ui_layer: CanvasLayer
var _shell: Control
var _l2_panel: Control
var _l2_toggle: Button
var _panning := false
var _drag_button := 0
var _drag_press := Vector2.ZERO
var _drag_moved := false
var _drag_active := false
var _drag_was_double := false
var _touch_points: Dictionary = {}
var _touch_tap_id := -1
var _touch_tap := false
var _touch_tap_start := Vector2.ZERO
var _touch_dragging := false
var _touch_last_ms := -10000
var _pinch_active := false
var _pinch_start_dist := 1.0
var _pinch_start_zoom := 1.0
var _pinch_world := Vector2.ZERO
var _long_press_pending := false
var _long_press_fired := false
var _long_press_origin := Vector2.ZERO
var _long_press_elapsed := 0.0
var _request_pending := false
## 01 初设里 Kiev/Poltava 有 9–11 枚同格算子，一页四枚；记住每格翻到第几页。
var _page: Dictionary = {}


func _ready() -> void:
	bridge = get_node_or_null("../Bridge")
	if bridge != null:
		bridge.bootstrap_ready.connect(_on_bootstrap)
		bridge.view_ready.connect(_on_view)
		bridge.bridge_failed.connect(_on_bridge_failed)
		bridge.bridge_log.connect(_on_bridge_log)
		if bridge.has_signal("action_rejected"):
			bridge.action_rejected.connect(_on_action_rejected)
	camera = Camera2D.new()
	camera.name = "Camera2D"
	add_child(camera)
	camera.make_current()
	_build_ui()


func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	add_child(_ui_layer)
	_shell = Shell.new()
	_shell.name = "Shell"
	_ui_layer.add_child(_shell)
	_shell.command_requested.connect(_on_shell_requested)
	_shell.fit_requested.connect(_fit_camera)
	_shell.zoom_in_requested.connect(func() -> void: _zoom_at(1.16, get_viewport_rect().size * 0.5))
	_shell.zoom_out_requested.connect(func() -> void: _zoom_at(1.0 / 1.16, get_viewport_rect().size * 0.5))
	_shell.return_requested.connect(_return_to_menu)
	_shell.unit_context_requested.connect(_on_unit_context_requested)
	_l2_toggle = SeriesTheme.button("专规", func() -> void: _toggle_l2())
	_l2_toggle.focus_mode = Control.FOCUS_NONE
	_l2_toggle.visible = false
	_l2_toggle.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_l2_toggle.offset_left = -78.0
	_l2_toggle.offset_right = -8.0
	_l2_toggle.offset_top = float(SeriesTheme.TOP_HEIGHT) + 6.0
	_l2_toggle.offset_bottom = float(SeriesTheme.TOP_HEIGHT) + 6.0 + float(SeriesTheme.CONTROL_HEIGHT)
	_ui_layer.add_child(_l2_toggle)
	_l2_panel = SeriesL2Panel.new()
	_l2_panel.name = "SeriesL2"
	_l2_panel.visible = false
	_l2_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_l2_panel.offset_left = -SeriesL2Panel.PANEL_WIDTH
	_l2_panel.offset_right = 0.0
	_l2_panel.action_requested.connect(_on_l2_action)
	_ui_layer.add_child(_l2_panel)
	_l2_panel.place_below(float(SeriesTheme.TOP_HEIGHT) + 8.0 + float(SeriesTheme.CONTROL_HEIGHT), float(SeriesTheme.FOOT_HEIGHT) + 4.0)


func _toggle_l2() -> void:
	if _l2_panel == null:
		return
	_l2_panel.visible = not _l2_panel.visible


func _refresh_l2() -> void:
	if _l2_panel == null or _l2_toggle == null or bridge == null:
		return
	if not bridge.has_method("l2_view"):
		_l2_toggle.visible = false
		_l2_panel.visible = false
		return
	var profile: Dictionary = bridge.l2_profile() if bridge.has_method("l2_profile") else {}
	var projected: Dictionary = bridge.l2_view()
	if projected.is_empty():
		_l2_toggle.visible = false
		_l2_panel.visible = false
		return
	_l2_toggle.visible = true
	_l2_panel.set_l2(profile, projected)


func _on_l2_action(action: Dictionary) -> void:
	if action.is_empty() or bridge == null:
		return
	_send({"kind": "command", "action": action})


func _on_bootstrap(next_model: Dictionary, next_view: Dictionary) -> void:
	_request_pending = false
	model = next_model
	view = next_view
	_asset_dirs = AssetPaths.directories(model)
	_textures.clear()
	_page.clear()
	_load_map()
	_shell.set_model(model)
	_shell.set_view(view)
	_fit_camera()
	_refresh_l2()
	queue_redraw()


func _on_view(next_view: Dictionary) -> void:
	_request_pending = false
	view = next_view
	if _shell != null:
		_shell.set_view(view)
	_refresh_l2()
	queue_redraw()


func _on_action_rejected(message: String) -> void:
	_request_pending = false
	if _shell != null:
		_shell.show_rejection(message)


func _on_bridge_failed(message: String) -> void:
	_request_pending = false
	if _shell != null:
		_shell.show_rejection("桥接失败：%s" % message)
	queue_redraw()


func _on_bridge_log(message: String) -> void:
	if _shell != null:
		_shell.tooltip_text = message


func _load_map() -> void:
	map_texture = null
	var path := str(model.get("map", ""))
	if path.is_empty():
		return
	var image := Image.load_from_file(path)
	if image == null:
		push_error("无法读取 EASTERN 地图：%s" % path)
		return
	image.generate_mipmaps()
	map_texture = ImageTexture.create_from_image(image)


func _fit_camera() -> void:
	var width := maxf(float(model.get("width", 1)), 1.0)
	var height := maxf(float(model.get("height", 1)), 1.0)
	var viewport := get_viewport_rect().size
	var usable_width := maxf(viewport.x, 200.0) * 0.94
	var usable_height := maxf(viewport.y - float(SeriesTheme.TOP_HEIGHT) - float(SeriesTheme.FOOT_HEIGHT), 120.0) * 0.94
	var zoom := minf(usable_width / width, usable_height / height)
	# 01 的 A–D 合版图拉到全图只有 7px 算子；初始至少给到能辨认印刷初设的倍率。
	zoom = maxf(zoom, MIN_FIT_ZOOM)
	camera.zoom = Vector2(zoom, zoom)
	camera.position = _focus_point(width, height)


## 01 的算子集中在东岸，合版图几何中心落在空白的西岸；有盘面算子时以其重心开局。
func _focus_point(width: float, height: float) -> Vector2:
	var stacks: Array = view.get("frame", {}).get("mapStacks", [])
	if stacks.size() < 20:
		return Vector2(width * 0.5, height * 0.5)
	var sum := Vector2.ZERO
	var count := 0
	for stack: Dictionary in stacks:
		sum += Vector2(float(stack.get("x", 0.0)), float(stack.get("y", 0.0)))
		count += 1
	if count == 0:
		return Vector2(width * 0.5, height * 0.5)
	var point := sum / count
	return Vector2(clampf(point.x, width * 0.25, width * 0.75),
		clampf(point.y, height * 0.2, height * 0.8))


func _draw() -> void:
	if not model.is_empty() and map_texture != null:
		draw_texture_rect(map_texture, Rect2(0, 0, float(model.width), float(model.height)), false)
	else:
		draw_rect(Rect2(0, 0, 1600, 900), Color(0.08, 0.09, 0.1))

	if view.is_empty():
		return
	var frame: Dictionary = view.get("frame", {})
	_draw_boxes(model.get("boxes", []), frame)
	_draw_front_boundary(frame)
	_draw_stacks(frame.get("mapStacks", []), frame.get("selectedUnits", []))
	_draw_link_targets(frame)
	_draw_markers(frame)
	_draw_rvgk(view.get("rvgkBoxes", {}))


## 3.3b / Q07：方面军边界线画在地图与算子之间，端点画格心圆点。
func _draw_front_boundary(frame: Dictionary) -> void:
	for line in frame.get("frontBoundaryLines", []):
		if line is Dictionary:
			_draw_boundary_line(line, 4.0)
	var draft: Variant = frame.get("frontBoundaryDraft")
	if not draft is Dictionary:
		return
	for line in (draft as Dictionary).get("lines", []):
		if line is Dictionary:
			_draw_boundary_line(line, 4.0)
	var start: Variant = (draft as Dictionary).get("start")
	if start is Dictionary and not (start as Dictionary).is_empty():
		var at := Vector2(float(start.get("x", 0)), float(start.get("y", 0)))
		draw_circle(at, 15.0, Color(1.0, 0.9, 0.3, 0.22))
		draw_arc(at, 15.0, 0.0, TAU, 28, Color(1.0, 0.9, 0.3, 0.95), 3.0, true)


func _draw_boundary_line(line: Dictionary, width: float) -> void:
	var a: Variant = line.get("a")
	var b: Variant = line.get("b")
	if not a is Dictionary or not b is Dictionary:
		return
	var color := Color(0.98, 0.72, 0.24, 0.85)
	var raw_color: Variant = line.get("color")
	if raw_color is Color:
		color = raw_color
	var points := PackedVector2Array([
		Vector2(float((a as Dictionary).get("x", 0)), float((a as Dictionary).get("y", 0))),
		Vector2(float((b as Dictionary).get("x", 0)), float((b as Dictionary).get("y", 0))),
	])
	draw_polyline(points, color, width, true)
	for point in points:
		draw_circle(point, 6.0, Color(1, 1, 1, 0.8))
		draw_arc(point, 8.0, 0.0, TAU, 20, color, 2.0, true)


## 3.5a：两盒的标记位置画成紫圈，圈里写盒号后一位（1=RVGK-1、2=RVGK-2）。
func _draw_rvgk(boxes: Variant) -> void:
	if not (boxes is Dictionary):
		return
	var table: Variant = (boxes as Dictionary).get("boxes", {})
	if not (table is Dictionary):
		return
	for box_id: String in (table as Dictionary):
		var entry: Variant = (table as Dictionary).get(box_id)
		if not (entry is Dictionary):
			continue
		var point: Variant = (entry as Dictionary).get("point")
		if not (point is Dictionary) or (point as Dictionary).is_empty():
			continue
		var at: Dictionary = point
		var center := Vector2(float(at.get("x", 0)), float(at.get("y", 0)))
		var scale := float(at.get("scale", 1.0))
		var radius := 34.0 * scale
		draw_circle(center, radius, Color(0.42, 0.28, 0.86, 0.4))
		draw_arc(center, radius, 0.0, TAU, 36, Color(0.74, 0.6, 1.0, 0.95), 3.0, true)
		var glyph := "1" if box_id.ends_with("1") else "2"
		draw_string(ThemeDB.fallback_font, center + Vector2(-radius * 0.28, radius * 0.34),
			glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, int(radius * 1.1), Color(1, 1, 1, 0.95))


## 盒区按印好的盒号画，盒里按「盒轨」摆同一批标记/算子（与辅助卡同源，见 ScorpionView.box_items）。
## 选中的那一类（frame.link）在盒轨里带金框；盒内算子点一下即选中，与卡片上点它是同一个目标。
func _draw_boxes(boxes: Array, frame: Dictionary) -> void:
	var items_by_cell := _box_items_by_cell(frame)
	var link := str(frame.get("link", ""))
	for box in boxes:
		if not (box is Dictionary):
			continue
		var rect := Rect2(float(box.get("x", 0)), float(box.get("y", 0)),
			float(box.get("w", 0)), float(box.get("h", 0)))
		draw_rect(rect, Color(1.0, 0.82, 0.28, 0.06), true)
		draw_rect(rect, Color(1.0, 0.82, 0.28, 0.35), false, 1.0)
		var items: Array = items_by_cell.get(int(box.get("id", -1)), [])
		if items.is_empty():
			continue
		var layout := _box_rail(rect, items.size())
		for index in items.size():
			var at: Dictionary = layout
			var slots: int = int(at.get("per_row", 1))
			var icon: float = float(at.get("icon", 0.0))
			if icon < 6.0:
				break
			var col := index % slots
			var row := int(index / slots)
			var start_x: float = float(at.get("x", 0.0))
			var start_y: float = float(at.get("y", 0.0))
			var item: Dictionary = items[index]
			var texture := _counter_texture(str(item.get("asset", "")))
			var cell_rect := Rect2(start_x + col * icon, start_y + row * icon, icon, icon)
			if texture != null:
				draw_texture_rect(texture, cell_rect, false)
			else:
				_draw_missing_counter(cell_rect)
			var item_link := str(item.get("link", ""))
			if link != "" and item_link == link:
				draw_rect(cell_rect.grow(1.5), Color(1.0, 0.86, 0.2, 1.0), false, 2.0)
		if items.size() > int(layout.get("capacity", items.size())):
			var extra := items.size() - int(layout.get("capacity", items.size()))
			draw_string(ThemeDB.fallback_font, rect.position + rect.size - Vector2(20, 4),
				"+%d" % extra, HORIZONTAL_ALIGNMENT_RIGHT, 20, 12, Color(1.0, 0.92, 0.7, 0.9))


func _box_items_by_cell(frame: Dictionary) -> Dictionary:
	var table: Dictionary = {}
	for raw in frame.get("boxItems", []):
		if not (raw is Dictionary):
			continue
		var cell := int((raw as Dictionary).get("cell", 0))
		if not table.has(cell):
			table[cell] = []
		(table[cell] as Array).append(raw)
	return table


func _box_rail(rect: Rect2, count: int) -> Dictionary:
	var pad := 3.0
	var inner := Rect2(rect.position + Vector2(pad, pad), rect.size - Vector2(pad * 2.0, pad * 2.0))
	if inner.size.x <= 4.0 or inner.size.y <= 4.0:
		return {"capacity": 0}
	var icon: float = clampf(inner.size.y / 2.0, 8.0, 34.0)
	var per_row: int = maxi(1, int(floor(inner.size.x / icon)))
	var rows: int = maxi(1, int(floor(inner.size.y / icon)))
	var capacity := per_row * rows
	icon = floorf(minf(inner.size.x / float(per_row), inner.size.y / float(mini(rows, maxi(1, int(ceil(float(mini(count, capacity)) / float(per_row))))))))
	var used_rows: int = maxi(1, int(ceil(float(mini(count, capacity)) / float(per_row))))
	return {"capacity": capacity, "per_row": per_row, "icon": icon,
		"x": inner.position.x, "y": inner.position.y + maxf((inner.size.y - used_rows * icon) * 0.5, 0.0)}


## 选中标记时把对应的盘面格圈出来（预备标记、空军基地、方面军弹幕标记、补给堆）。
func _draw_link_targets(frame: Dictionary) -> void:
	var targets: Variant = frame.get("linkTargets")
	if not (targets is Dictionary):
		return
	for raw in (targets as Dictionary).get("points", []):
		if not (raw is Dictionary):
			continue
		var at: Dictionary = raw
		var center := Vector2(float(at.get("x", 0)), float(at.get("y", 0)))
		var radius := 26.0 * float(at.get("scale", 1.0))
		draw_arc(center, radius, 0.0, TAU, 32, Color(1.0, 0.86, 0.2, 0.95), 3.0, true)


func _draw_stacks(stacks: Array, selected: Array) -> void:
	for stack in stacks:
		if not (stack is Dictionary):
			continue
		var sx := float(stack.get("x", 0))
		var sy := float(stack.get("y", 0))
		var pages: Array = stack.get("pages", [])
		if pages.is_empty():
			continue
		var hex := str(stack.get("hex", ""))
		var page: Array = pages[int(_page.get(hex, 0)) % pages.size()]
		for counter in page:
			if not (counter is Dictionary):
				continue
			var texture := _counter_texture(str(counter.get("asset", "")))
			var size := float(counter.get("size", 42))
			var rect := Rect2(sx + float(counter.get("x", 0)) - size * 0.5,
				sy + float(counter.get("y", 0)) - size * 0.5, size, size)
			if texture != null:
				draw_texture_rect(texture, rect, false)
			else:
				# 素材未装时也要把初设算子画在盘面上，避免整盘空白误判为算子未落位。
				_draw_missing_counter(rect)
			if str(counter.get("id", "")) in selected:
				draw_rect(rect.grow(2.0), Color(1.0, 0.86, 0.2, 1.0), false, 2.0)


func _draw_missing_counter(rect: Rect2) -> void:
	draw_rect(rect, Color(0.78, 0.76, 0.66), true)
	draw_rect(rect, Color(0.16, 0.18, 0.15), false, 1.0)
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(1.0, rect.size.y * 0.62),
		"?", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 2.0, maxi(9, int(rect.size.y * 0.42)),
		Color(0.18, 0.2, 0.16))


func _draw_markers(frame: Dictionary) -> void:
	var selected_hex = frame.get("selectedHex")
	if selected_hex is Dictionary:
		draw_circle(Vector2(float(selected_hex.get("x", 0)), float(selected_hex.get("y", 0))),
			24.0, Color(0.2, 0.9, 1.0, 0.25))
	for target in frame.get("targets", []):
		if target is Dictionary:
			draw_circle(Vector2(float(target.get("x", 0)), float(target.get("y", 0))),
				30.0, Color(0.25, 1.0, 0.4, 0.28))
	var front: Variant = frame.get("frontBarrageCenter")
	if front is Dictionary and not front.is_empty():
		draw_arc(Vector2(float(front.x), float(front.y)), 32.0, 0.0, TAU, 40,
			Color(1.0, 0.68, 0.16), 4.0, true)
	var route: Array = frame.get("route", [])
	if route.size() > 1:
		var points := PackedVector2Array()
		for point in route:
			if point is Dictionary:
				points.append(Vector2(float(point.get("x", 0)), float(point.get("y", 0))))
		draw_polyline(points, Color(1.0, 0.78, 0.15, 0.8), 3.0)


func _counter_texture(asset: String) -> Texture2D:
	return AssetPaths.load_texture(asset, _asset_dirs, _textures)


func _send(request: Dictionary) -> void:
	if bridge == null or _request_pending:
		return
	_request_pending = true
	bridge.request(request)


func _on_shell_requested(command: Dictionary) -> void:
	if bridge == null:
		return
	var kind := str(command.get("kind", ""))
	if kind == "apply":
		_send({"kind": "apply", "key": str(command.get("key", "")),
			"revision": int(view.get("revision", 0))})
	elif kind == "command":
		if command.get("actions") is Array:
			_send({"kind": "command-actions", "actions": command.get("actions")})
		else:
			_send({"kind": "command", "action": command.get("action")})
	elif kind == "setup-air-pick":
		_send({"kind": "setup-air-pick", "pieceId": str(command.get("pieceId", ""))})
	elif kind == "setup-air-place":
		_send({"kind": "setup-air-place", "pieceId": str(command.get("pieceId", "")),
			"base": command.get("base", {})})
	elif kind == "setup-choice-pick":
		_send({"kind": "setup-choice-pick", "choiceId": str(command.get("choiceId", ""))})
	elif kind == "select-unit":
		_send({"kind": "select-unit", "unitId": str(command.get("unitId", ""))})
	elif kind == "link":
		# 卡片/盒轨上选中标记：回到规则层走同一条选中态，再整帧重画。
		_send({"kind": "link", "link": str(command.get("link", ""))})
	elif kind == "undo":
		_send({"kind": "undo"})


func _on_unit_context_requested(unit_id: String) -> void:
	var world := _counter_world_by_unit(unit_id)
	if world == Vector2.INF:
		return
	_send_context_menu(world, unit_id, get_viewport().get_mouse_position())


func _counter_world_by_unit(unit_id: String) -> Vector2:
	var frame: Dictionary = view.get("frame", {})
	for stack in frame.get("mapStacks", []):
		if not stack is Dictionary:
			continue
		var sx := float(stack.get("x", 0))
		var sy := float(stack.get("y", 0))
		for raw_page in stack.get("pages", []):
			if not raw_page is Array:
				continue
			for counter in raw_page:
				if counter is Dictionary and str(counter.get("id", "")) == unit_id:
					return Vector2(sx + float(counter.get("x", 0)), sy + float(counter.get("y", 0)))
	return Vector2.INF


func _stack_at(world: Vector2) -> Dictionary:
	for stack in view.get("frame", {}).get("mapStacks", []):
		if not (stack is Dictionary):
			continue
		var pages: Array = stack.get("pages", [])
		if pages.is_empty() or not (pages[0] is Array) or (pages[0] as Array).is_empty():
			continue
		var size := float((pages[0] as Array)[0].get("size", 42))
		var point := Vector2(float(stack.get("x", 0)), float(stack.get("y", 0)))
		if point.distance_to(world) <= size * 0.75:
			return stack
	return {}


func _counter_at(world: Vector2) -> String:
	var frame: Dictionary = view.get("frame", {})
	for stack in frame.get("mapStacks", []):
		if not (stack is Dictionary):
			continue
		var pages: Array = stack.get("pages", [])
		if pages.is_empty():
			continue
		var hex := str(stack.get("hex", ""))
		var page: Array = pages[int(_page.get(hex, 0)) % pages.size()]
		var sx := float(stack.get("x", 0))
		var sy := float(stack.get("y", 0))
		for counter in page:
			if not (counter is Dictionary):
				continue
			var size := float(counter.get("size", 42))
			var rect := Rect2(sx + float(counter.get("x", 0)) - size * 0.5,
				sy + float(counter.get("y", 0)) - size * 0.5, size, size)
			if rect.has_point(world):
				return str(counter.get("id", ""))
	return ""


## 盒轨上的一枚（轨道标记或盒内算子）；画法与命中用同一套格子，保证点哪枚就是哪枚。
func _box_item_at(world: Vector2) -> Dictionary:
	var frame: Dictionary = view.get("frame", {})
	var table := _box_items_by_cell(frame)
	for raw in model.get("boxes", []):
		if not (raw is Dictionary):
			continue
		var rect := Rect2(float((raw as Dictionary).get("x", 0)), float((raw as Dictionary).get("y", 0)),
			float((raw as Dictionary).get("w", 0)), float((raw as Dictionary).get("h", 0)))
		if not rect.has_point(world):
			continue
		var items: Array = table.get(int((raw as Dictionary).get("id", -1)), [])
		if items.is_empty():
			return {}
		var rail := _box_rail(rect, items.size())
		var icon := float(rail.get("icon", 0.0))
		var per_row := int(rail.get("per_row", 1))
		if icon < 6.0 or per_row < 1:
			return {}
		for index in mini(items.size(), int(rail.get("capacity", 0))):
			var cell_rect := Rect2(float(rail.get("x", 0.0)) + (index % per_row) * icon,
				float(rail.get("y", 0.0)) + int(index / per_row) * icon, icon, icon)
			if cell_rect.has_point(world):
				return items[index]
		return {}
	return {}


func _activate_box_item(item: Dictionary) -> void:
	if str(item.get("kind", "")) == "piece":
		# 盒内算子按同一枚选中：规则层认 id，卡片与盒轨按 link 一起亮。
		_send({"kind": "select-unit", "unitId": str(item.get("id", ""))})
		return
	var link := str(item.get("link", ""))
	if link != "":
		var current := str(view.get("frame", {}).get("link", ""))
		_send({"kind": "link", "link": "" if current == link else link})


func _screen_to_world(screen: Vector2) -> Vector2:
	var viewport := get_viewport_rect().size
	return camera.position + (screen - viewport * 0.5) / camera.zoom


func _send_context_menu(world: Vector2, unit_id: String, anchor: Vector2) -> void:
	if _shell == null:
		return
	_shell.open_menu_at(anchor)
	var request := {"kind": "board-menu", "x": world.x, "y": world.y,
		"revision": int(view.get("revision", 0))}
	if unit_id != "":
		request["unitId"] = unit_id
	_send(request)


func _input(event: InputEvent) -> void:
	if model.is_empty():
		return
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			if _shell != null:
				_shell.close_card()
				_shell.close_menu()
				if _shell.is_float_open():
					_shell.close_float()
			return
		if event.keycode == KEY_EQUAL or event.keycode == KEY_PLUS or event.keycode == KEY_KP_ADD:
			_zoom_at(1.16, get_viewport_rect().size * 0.5)
			return
		if event.keycode == KEY_MINUS or event.keycode == KEY_KP_SUBTRACT:
			_zoom_at(1.0 / 1.16, get_viewport_rect().size * 0.5)
			return
		if event.keycode == KEY_0:
			_fit_camera()
			return
		if event.keycode == KEY_U and _shell != null and not event.echo:
			_shell.undo_last()
			return
	if event is InputEventScreenTouch:
		_on_screen_touch(event)
		return
	if event is InputEventScreenDrag:
		_on_screen_drag(event)
		return
	# 触摸屏会被系统模拟成鼠标事件，避免同一根手指触发两套手势。
	if Time.get_ticks_msec() - _touch_last_ms < 250:
		return
	if event is InputEventMouseButton:
		var over_ui: bool = _shell != null and _shell.blocks_map(event.position)
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			if not over_ui:
				_zoom_at(1.12, event.position)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			if not over_ui:
				_zoom_at(1.0 / 1.12, event.position)
			return
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			if event.pressed:
				if over_ui:
					return
				_drag_button = event.button_index
				_drag_press = event.position
				_drag_moved = false
				_drag_active = true
				_drag_was_double = event.double_click
				return
			if not _drag_active or _drag_button != event.button_index:
				return
			var was_drag := _drag_moved
			var button := _drag_button
			var was_double := _drag_was_double
			_reset_drag()
			if was_drag:
				return
			if button == MOUSE_BUTTON_LEFT:
				_map_left_click(event.position, was_double)
			elif button == MOUSE_BUTTON_RIGHT:
				_map_context_click(event.position)
		return
	if event is InputEventMouseMotion and _drag_active:
		if not _drag_moved and event.position.distance_to(_drag_press) >= DRAG_THRESHOLD:
			_drag_moved = true
			if _shell != null:
				_shell.close_menu()
			if _drag_button == MOUSE_BUTTON_LEFT and _shell != null and _shell.is_float_open():
				_shell.close_float()
		if _drag_moved:
			_panning = true
			camera.position -= event.relative / camera.zoom


func _process(delta: float) -> void:
	if not _long_press_pending or _long_press_fired or _touch_dragging or _pinch_active:
		return
	_long_press_elapsed += delta
	if _long_press_elapsed >= LONG_PRESS_SECONDS:
		_long_press_fired = true
		_touch_tap = false
		_map_context_click(_long_press_origin)


func _reset_drag() -> void:
	_drag_button = 0
	_drag_moved = false
	_drag_active = false
	_drag_was_double = false
	_panning = false


func _on_screen_touch(event: InputEventScreenTouch) -> void:
	_touch_last_ms = Time.get_ticks_msec()
	if event.pressed:
		if _shell != null and _shell.blocks_map(event.position):
			return
		_touch_points[event.index] = event.position
		if _touch_points.size() == 1:
			_touch_tap_id = event.index
			_touch_tap = true
			_touch_tap_start = event.position
			_touch_dragging = false
			_long_press_pending = true
			_long_press_fired = false
			_long_press_origin = event.position
			_long_press_elapsed = 0.0
		elif _touch_points.size() == 2:
			_touch_tap = false
			_touch_dragging = false
			_long_press_pending = false
			_begin_pinch()
		return
	if not _touch_points.has(event.index):
		return
	_touch_points.erase(event.index)
	if _pinch_active:
		if _touch_points.size() >= 2:
			_begin_pinch()
		else:
			_pinch_active = false
			_touch_tap = false
			_touch_dragging = false
			_long_press_pending = false
			var remaining: Array = _touch_points.keys()
			_touch_tap_id = int(remaining[0]) if remaining.size() == 1 else -1
			if remaining.size() == 1:
				_touch_tap_start = _touch_points[remaining[0]]
		return
	if event.index != _touch_tap_id:
		return
	_long_press_pending = false
	if _long_press_fired:
		_long_press_fired = false
		_touch_tap = false
		_touch_dragging = false
		_touch_tap_id = -1
		return
	if _touch_tap and not _touch_dragging \
			and event.position.distance_to(_touch_tap_start) <= TOUCH_DRAG_THRESHOLD:
		_map_left_click(event.position, false)
	_touch_tap = false
	_touch_dragging = false
	_touch_tap_id = -1


func _on_screen_drag(event: InputEventScreenDrag) -> void:
	_touch_last_ms = Time.get_ticks_msec()
	if not _touch_points.has(event.index):
		return
	_touch_points[event.index] = event.position
	if _pinch_active and _touch_points.size() >= 2:
		var keys: Array = _touch_points.keys()
		var a: Vector2 = _touch_points[keys[0]]
		var b: Vector2 = _touch_points[keys[1]]
		var mid := (a + b) * 0.5
		var dist := maxf(a.distance_to(b), 1.0)
		var next := clampf(_pinch_start_zoom * dist / _pinch_start_dist, MIN_ZOOM, MAX_ZOOM)
		camera.zoom = Vector2(next, next)
		camera.position = _pinch_world - (mid - get_viewport_rect().size * 0.5) / next
		return
	if event.index != _touch_tap_id or _long_press_fired:
		return
	if not _touch_dragging \
			and event.position.distance_to(_touch_tap_start) >= TOUCH_DRAG_THRESHOLD:
		_touch_dragging = true
		_touch_tap = false
		_long_press_pending = false
		if _shell != null:
			_shell.close_menu()
	if _touch_dragging:
		camera.position -= event.relative / camera.zoom


func _begin_pinch() -> void:
	_pinch_active = true
	var keys: Array = _touch_points.keys()
	if keys.size() < 2:
		_pinch_active = false
		return
	var a: Vector2 = _touch_points[keys[0]]
	var b: Vector2 = _touch_points[keys[1]]
	var mid := (a + b) * 0.5
	_pinch_start_dist = maxf(a.distance_to(b), 1.0)
	_pinch_start_zoom = camera.zoom.x
	_pinch_world = _screen_to_world(mid)


func _map_left_click(screen_position: Vector2, double_click: bool) -> void:
	if _shell != null:
		_shell.close_menu()
	if _shell != null and _shell.is_float_open():
		_shell.close_float()
	var world := _screen_to_world(screen_position)
	var box_item := _box_item_at(world)
	if not box_item.is_empty():
		_activate_box_item(box_item)
		return
	if _shell != null:
		var off_box: Dictionary = _shell.off_map_box_at(world)
		if not off_box.is_empty() and not _shell.has_pending_air_selection():
			_shell.open_offmap_box(str(off_box.get("side", "")), off_box.get("inventory", {}))
			return
	var hit := _stack_at(world)
	if not hit.is_empty() and not double_click:
		var hex := str(hit.get("hex", ""))
		var selected: Variant = view.get("frame", {}).get("selectedHex")
		if selected is Dictionary and str((selected as Dictionary).get("hex", "")) == hex:
			var pages: Array = hit.get("pages", [])
			if pages.size() > 1:
				_page[hex] = (int(_page.get(hex, 0)) + 1) % pages.size()
				queue_redraw()
	var unit_id := _counter_at(world)
	var request := {"kind": "board-left", "x": world.x, "y": world.y,
		"revision": int(view.get("revision", 0))}
	if not unit_id.is_empty():
		request["unitId"] = unit_id
	if double_click:
		request["confirm"] = true
	_send(request)


func _map_context_click(screen_position: Vector2) -> void:
	_close_pinch_if_needed()
	var world := _screen_to_world(screen_position)
	var unit_id := _counter_at(world)
	_send_context_menu(world, unit_id, screen_position)


func _close_pinch_if_needed() -> void:
	_pinch_active = false


func _zoom_at(factor: float, screen_position: Vector2) -> void:
	var viewport := get_viewport_rect().size
	var current := camera.zoom.x
	var next := clampf(current * factor, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(current, next):
		return
	var world_before := camera.position + (screen_position - viewport * 0.5) / current
	camera.zoom = Vector2(next, next)
	camera.position = world_before - (screen_position - viewport * 0.5) / next


func _zoom(factor: float) -> void:
	_zoom_at(factor, get_viewport_rect().size * 0.5)


func _return_to_menu() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")