extends Control

signal hex_selected(hex: String)
signal hex_double_clicked(hex: String)
signal inspect_requested(hex: String)
signal hovered(hex: String)
signal counters_selected(hexes: Array, append: bool, toggle: bool)

const Assets := preload("res://works/smolensk/view/assets.gd")
const Face := preload("res://works/smolensk/view/counter_face.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const UI := preload("res://scripts/view/series_ui/series_theme.gd")
const RADIUS := 34.0
const TERRAIN := {"Open": Color("#59582e"), "Woods": Color("#4f542f"),
	"Forest": Color("#3e492e"), "Swamp": Color("#405448")}
const GRID := Color("#373720")
const PAPER := Color("#d8d2ad")
const GLOW := Color("#e1e7d4")
const BACK := Color("#292915")

var game: RefCounted
var selected := ""
var preview: Array = []
var preview_text := ""
var preview_obstacle := Rect2()
var selected_ids: Array = []
var formation := ""
var box_enabled := false
var coverage := {}
var reach := {}
var retreat_marks := {}
var focused_unit := ""
var payment_hexes := {}
var sources: Array = []
var attack_markers := {}
var show_image := true
var show_grid := false
var show_labels := true
var show_edges := true
var show_control := true
var show_zoc := false
var _hovered := ""
var visible_side := ""
var display_units: Array = []
var stack_size_hidden: Dictionary = {}
var _has_projection := false
var _zoom := 1.0
var _offset := Vector2.ZERO
var _centers := {}
var _bounds := Rect2()
var _press := Vector2.ZERO
var _drag := false
var _mouse_down := false
var _button := 0
var _boxing := false
var _box_end := Vector2.ZERO
var _append := false
var _toggle := false
var _font: Font
var _map_scan: Texture2D
var _scan_rect := Rect2()


func configure(source: RefCounted, font: Font) -> void:
	game = source
	_font = font
	if not mouse_exited.is_connected(_clear_hover):
		mouse_exited.connect(_clear_hover)
	_map_scan = Assets.map_texture()
	if _map_scan != null:
		var calibration: Dictionary = game.catalog.documents.mapConfig.geometry
		var scale_to_board := Vector2(1.5 * RADIUS / float(calibration.hexWidthPx),
			sqrt(3.0) * RADIUS / float(calibration.hexHeightPx))
		var origin := Vector2(float(calibration.originX), float(calibration.originY))
		_scan_rect = Rect2(Vector2(1.5 * RADIUS, 0) - origin * scale_to_board,
			_map_scan.get_size() * scale_to_board)
	var first := true
	for hex: String in game.board.cells:
		var row: Dictionary = game.board.cells[hex]
		var center := Vector2(1.5 * RADIUS * float(row.col),
			-sqrt(3.0) * RADIUS * (float(row.row) + (0.5 if int(row.col) % 2 == 0 else 0.0)))
		_centers[hex] = center
		if game.board.area.has(hex):
			_bounds = Rect2(center, Vector2.ZERO) if first else _bounds.expand(center)
			first = false
	_bounds = _bounds.grow(RADIUS)
	fit.call_deferred()


## 接收作品层交来的可见投影：地图只画投影里的算子，不自行判断敌情（4.9a 在投影阶段裁剪）。
func set_projection(projection: Dictionary) -> void:
	display_units = projection.get("units", []) if projection.get("units", []) is Array else []
	stack_size_hidden = projection.get("stackSizeHidden", {}) if projection.get("stackSizeHidden", {}) is Dictionary else {}
	_has_projection = true
	queue_redraw()


func fit() -> void:
	_clear_hover()
	if _bounds.size.x <= 0 or size.x <= 0:
		return
	var viewport := size
	_zoom = maxf(0.2, minf((viewport.x - 24.0) / _bounds.size.x, (viewport.y - 24.0) / _bounds.size.y))
	_offset = viewport / 2.0 - _bounds.get_center() * _zoom
	queue_redraw()


func zoom_by(factor: float, around: Vector2) -> void:
	_clear_hover()
	var before := _zoom
	_zoom = clampf(_zoom * factor, 0.25, 3.5)
	_offset = around - (around - _offset) * (_zoom / before)
	queue_redraw()


func reveal(hex: String, limit: float) -> void:
	if not _centers.has(hex) or limit < 100.0:
		return
	var p := _center(hex)
	var margin := RADIUS * _zoom + 20
	if p.x > limit - margin:
		_offset.x -= p.x - (limit - margin)
		_clear_hover()


func _center(id: String) -> Vector2:
	return _offset + (_centers[id] as Vector2) * _zoom


func screen_center(id: String) -> Vector2:
	return get_global_transform() * _center(id)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	if game == null or _font == null:
		return
	var raster: bool = _map_scan != null and show_image
	if raster:
		draw_texture_rect(_map_scan, Rect2(_offset + _scan_rect.position * _zoom, _scan_rect.size * _zoom), false)
	else:
		_draw_underlay()
	var zoc_hexes := {}
	if show_zoc and visible_side != "":
		for zoc_hex: Variant in Zoc.enemy_zoc(game.state.units, visible_side, game.board.neighbors):
			zoc_hexes[str(zoc_hex)] = true
	var visible := Rect2(Vector2.ZERO, size).grow(RADIUS * _zoom)
	var drawn := {}
	for hex: String in _centers:
		var p := _center(hex)
		if not visible.has_point(p):
			continue
		drawn[hex] = true
		var cell: Dictionary = game.board.cells[hex]
		var color: Color = TERRAIN.get(cell.terrain, TERRAIN.Open)
		if not game.board.area.has(hex):
			color = color.lerp(BACK, 0.53)
		if coverage.has(hex):
			color = color.lerp(Color("#899a68") if coverage[hex] else Color("#8d5d49"), 0.68)
		elif reach.has(hex):
			color = color.lerp(Color("#90a378"), 0.38)
		var mark := str(retreat_marks.get(hex, ""))
		if mark == "safe":
			color = color.lerp(Color("#5fa88c"), 0.55)
		elif mark == "zoc":
			color = color.lerp(Color("#c98a4b"), 0.55)
		elif mark == "doomed":
			color = color.lerp(Color("#a2483c"), 0.62)
		var corners := _polygon(p, RADIUS * _zoom)
		if not raster:
			draw_colored_polygon(corners, color)
			corners.append(corners[0])
			draw_polyline(corners, GRID, 1.0, true)
		else:
			if not game.board.area.has(hex) or coverage.has(hex) or reach.has(hex) or retreat_marks.has(hex):
				draw_colored_polygon(corners, Color(color, 0.52 if not game.board.area.has(hex) else 0.38))
			if show_grid:
				corners.append(corners[0])
				draw_polyline(corners, Color("#3b3d26"), 1.0, true)
		if zoc_hexes.has(hex):
			draw_colored_polygon(corners, Color("#a2483c", 0.20))
			var zoc_ring := _polygon(p, RADIUS * _zoom - 2.5)
			zoc_ring.append(zoc_ring[0])
			draw_polyline(zoc_ring, Color("#c56656"), 1.5, true)
		if mark != "":
			var mark_color: Color = {"safe": Color("#78d3b0"), "zoc": Color("#e2aa68"),
				"doomed": Color("#d87060")}.get(mark, Color("#78d3b0"))
			var mark_ring := _polygon(p, RADIUS * _zoom - 3.0)
			mark_ring.append(mark_ring[0])
			draw_polyline(mark_ring, mark_color, 2.2, true)
		if show_labels and raster and _zoom >= 0.42:
			draw_string(_font, p + Vector2(-RADIUS * _zoom * 0.42, RADIUS * _zoom * 0.62), hex,
				HORIZONTAL_ALIGNMENT_LEFT, -1, int(clampf(9.0 * _zoom, 7.0, 12.0)), Color(PAPER, 0.86))
		if show_control:
			var owner: String = str(game.state.control.get(hex, ""))
			if owner in ["axis", "soviet"]:
				var dot := p + Vector2(RADIUS * _zoom * 0.42, -RADIUS * _zoom * 0.48)
				var dot_radius: float = clampf(4.2 * _zoom, 3.0, 7.0)
				draw_circle(dot, dot_radius + 1.0, Color("#141512", 0.85))
				var side_color: Color = UI.AXIS if owner == "axis" else UI.SOVIET
				draw_circle(dot, dot_radius, side_color)
	if not raster and show_edges:
		_draw_schematic_features(drawn)

	if _centers.has(selected):
		var outline := _polygon(_center(selected), RADIUS * _zoom - 2.0)
		outline.append(outline[0])
		draw_polyline(outline, GLOW, 2.0, true)
	for dump: Dictionary in game.state.dumps.values():
		if visible_side != "" and dump.side != visible_side:
			continue
		if drawn.has(dump.hex) and dump.tokens > 0:
			_draw_stock(dump)
	var piles := {}
	var shown_units: Array = display_units if _has_projection else game.state.units.values()
	for raw_unit: Variant in shown_units:
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if drawn.has(unit.hex):
			if not piles.has(unit.hex):
				piles[unit.hex] = []
			piles[unit.hex].append(unit)
	for hex: String in piles:
		_draw_pile(_center(hex), piles[hex], bool(stack_size_hidden.get(hex, false)))
	for hex: String in attack_markers:
		if not drawn.has(hex):
			continue
		var outline := _polygon(_center(hex), RADIUS * _zoom - 1.0)
		outline.append(outline[0])
		var color := Color("#ffb45c") if attack_markers[hex] == "突" else Color("#ff7663")
		draw_polyline(outline, color, 2.5, true)
		var badge := _center(hex) + Vector2(RADIUS * _zoom * 0.52, -RADIUS * _zoom * 0.52)
		draw_circle(badge, 10, Color("#492016"))
		draw_arc(badge, 10, 0, TAU, 24, color, 1.5, true)
		draw_string(_font, badge + Vector2(-6, 4), attack_markers[hex], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	for hex: String in sources:
		if not drawn.has(hex):
			continue
		var p := _center(hex) + Vector2(0, -RADIUS * _zoom * 0.65)
		draw_circle(p, 10, Color("#0e4039"))
		draw_arc(p, 10, 0, TAU, 24, Color("#9fefd6"), 1.5, true)
		draw_string(_font, p + Vector2(-6, 4), "源", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	for marker: Dictionary in game.state.get("markers", []):
		if marker.get("kind", "") != "trainbusting" or not drawn.has(str(marker.get("hex", ""))):
			continue
		var marker_pos := _center(str(marker.hex)) + Vector2(-RADIUS * _zoom * 0.55, -RADIUS * _zoom * 0.55)
		var radius := maxf(5.0, 6.0 * _zoom)
		draw_circle(marker_pos, radius, Color("#8f2b2b"))
		draw_string(_font, marker_pos + Vector2(-radius * 0.6, radius * 0.45), "破",
			HORIZONTAL_ALIGNMENT_LEFT, -1, int(maxf(9, 11 * _zoom)), Color("#fff1df"))
	for raw_build: Variant in game.state.get("constructionPlacements", []):
		if not (raw_build is Dictionary):
			continue
		var build_hex := str((raw_build as Dictionary).get("hex", ""))
		if not drawn.has(build_hex):
			continue
		var build_is_bridge := str((raw_build as Dictionary).get("kind", "")) == "bridge"
		var build_pos := _center(build_hex) + Vector2(RADIUS * _zoom * 0.44, -RADIUS * _zoom * 0.46)
		var build_radius := maxf(4.5, 5.5 * _zoom)
		draw_circle(build_pos, build_radius + 1.0, Color("#141512", 0.9))
		draw_circle(build_pos, build_radius, Color("#c9b27c") if build_is_bridge else Color("#9ab6c9"))
		draw_string(_font, build_pos + Vector2(-build_radius * 0.62, build_radius * 0.45),
			"桥" if build_is_bridge else "场", HORIZONTAL_ALIGNMENT_LEFT, -1,
			int(maxf(8, 10 * _zoom)), Color("#141512"))
	var hedgehogs: Variant = game.state.get("hedgehogs", {})
	if hedgehogs is Dictionary:
		for raw_hex: Variant in hedgehogs:
			var fort_hex := str(raw_hex)
			var raw_fort: Variant = (hedgehogs as Dictionary).get(raw_hex, {})
			if not (raw_fort is Dictionary) or not drawn.has(fort_hex) \
					or int((raw_fort as Dictionary).get("level", 0)) <= 0:
				continue
			var fort_pos := _center(fort_hex) + Vector2(RADIUS * _zoom * 0.42, RADIUS * _zoom * 0.50)
			var fort_radius := maxf(4.5, 5.5 * _zoom)
			var fort_color := UI.AXIS if str((raw_fort as Dictionary).get("side", "")) == "axis" \
				else UI.SOVIET
			draw_circle(fort_pos, fort_radius + 1.2, Color("#141512", 0.9))
			draw_circle(fort_pos, fort_radius, fort_color)
			draw_string(_font, fort_pos + Vector2(-fort_radius * 0.62, fort_radius * 0.45), "环",
				HORIZONTAL_ALIGNMENT_LEFT, -1, int(maxf(8, 10 * _zoom)), Color("#141512"))
	## 通规 13.3c：铁路端头（Railhead）标记，随换轨网络自动推进。
	for raw_head: Variant in game.state.get("railHeads", []):
		var head_hex := str(raw_head)
		if not drawn.has(head_hex):
			continue
		var head_pos := _center(head_hex) + Vector2(-RADIUS * _zoom * 0.42, RADIUS * _zoom * 0.50)
		var head_radius := maxf(4.0, 5.0 * _zoom)
		draw_circle(head_pos, head_radius + 1.0, Color("#141512", 0.9))
		draw_circle(head_pos, head_radius, Color("#d9c27a"))
		draw_string(_font, head_pos + Vector2(-head_radius * 0.62, head_radius * 0.45), "端",
			HORIZONTAL_ALIGNMENT_LEFT, -1, int(maxf(8, 10 * _zoom)), Color("#141512"))
	if preview.size() > 1:
		_draw_route()
	if _boxing and _drag:
		var box := Rect2(_press, _box_end - _press).abs()
		draw_rect(box, Color("#68dbe52b"))
		draw_rect(box, Color("#8ceaf2"), false, 2)


func _draw_route() -> void:
	var points := PackedVector2Array()
	for hex: String in preview:
		points.append(_center(hex))
	draw_polyline(points, Color("#101d22c0"), 5.0, true)
	draw_polyline(points, Color("#b0f5cc"), 2.5, true)
	for point: Vector2 in points:
		draw_circle(point, 3.0, Color("#d7ffe4"))
	if preview_text == "":
		return
	var end := points[points.size() - 1]
	var width := _font.get_string_size(preview_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 20
	var box := _route_label_box(end, width)
	draw_rect(box, Color("#122323f5"))
	draw_string(_font, box.position + Vector2(10, 19), preview_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#c6fada"))


func _route_label_box(end: Vector2, width: float) -> Rect2:
	var offset_y := -55.0 if end.y > 58 else 23.0
	var at := Vector2(clampf(end.x - width / 2, 3, maxf(3, size.x - width - 3)), end.y + offset_y)
	var box := Rect2(at, Vector2(width, 28))
	if box.intersects(preview_obstacle):
		if end.x > preview_obstacle.end.x and preview_obstacle.end.x + width + 6 < size.x:
			box.position.x = preview_obstacle.end.x + 3
		else:
			box.position.y = maxf(end.y + 23, preview_obstacle.end.y + 3)
	return box


func _draw_schematic_features(drawn: Dictionary) -> void:
	for key: String in game.board.edges:
		var pair := key.split("|")
		if not drawn.has(pair[0]) and not drawn.has(pair[1]):
			continue
		var edge: Dictionary = game.board.edges[key]
		var a := _center(pair[0])
		var b := _center(pair[1])
		if edge.has("river"):
			var v := (b - a).normalized().orthogonal() * (RADIUS * 0.5 * _zoom)
			var mid := (a + b) / 2.0
			draw_line(mid - v, mid + v, Color("#657c78"), 2.0 if edge.river == "minor" else 4.0, true)
		if edge.has("road") or edge.get("rail", false):
			draw_line(a, b, Color("#20241a") if edge.get("rail") else Color("#9a8750"), 1.2, true)
	for hex: String in drawn:
		var cell: Dictionary = game.board.cells[hex]
		var p := _center(hex)
		if cell.has("city"):
			draw_circle(p, maxf(2, _zoom * 3), Color("#d0a776"))
			if _zoom > 0.75 and cell.city.has("name"):
				draw_string(_font, p + Vector2(3, -4), cell.city.name, HORIZONTAL_ALIGNMENT_LEFT, 84, 11, PAPER)
		if _zoom > 1.2:
			draw_string(_font, p + Vector2(-14, -RADIUS * _zoom * 0.65), hex, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, PAPER)


func _draw_underlay() -> void:
	var step := maxf(15.0, RADIUS * _zoom)
	var x_step := step * 1.5
	var y_step := step * sqrt(3.0)
	var ink := Color(0.12, 0.12, 0.065, 0.30)
	for col: int in range(ceili(size.x / x_step) + 2):
		for row: int in range(ceili(size.y / y_step) + 2):
			var point := Vector2(float(col) * x_step, (float(row) + 0.5 * float(col % 2)) * y_step)
			var outline := _polygon(point, step)
			outline.append(outline[0])
			draw_polyline(outline, ink, 1.0)


func _draw_stock(dump: Dictionary) -> void:
	var p := _center(dump.hex) + Vector2(-15, 12)
	var rect := Rect2(p, Vector2(29, 17))
	draw_rect(rect, Color("#c8c5b0"))
	draw_rect(rect, UI.TITLE if payment_hexes.has(dump.hex) else Color("#29281d"), false)
	draw_string(_font, p + Vector2(2, 12), "%dT" % dump.tokens, HORIZONTAL_ALIGNMENT_CENTER, 25,
		10, Color("#25251e"))


func _draw_pile(at: Vector2, pile: Array, hide_count := false) -> void:
	var w := clampf(43 * _zoom, 20.0, 66.0)
	var rect := Rect2(at - Vector2(w, w) / 2.0, Vector2(w, w))
	var unit: Dictionary = pile[0]
	var highlighted := false
	var picked := false
	for item: Dictionary in pile:
		var member: bool = formation != "" and item.side == game.actor() and item.get("formation") == formation
		var chosen := selected_ids.has(item.id)
		if item.id == focused_unit or (unit.id != focused_unit and (chosen or (member and not picked))):
			unit = item
		highlighted = highlighted or member
		picked = picked or chosen
	if highlighted:
		draw_rect(rect.grow(5), Color("#190e00da"), false, 6)
		draw_rect(rect.grow(5), Color("#ffbb44"), false, 3)
	for index: int in range(mini(pile.size(), 3) - 1, 0, -1):
		var back := Rect2(rect.position + Vector2(2, -3) * index, rect.size)
		draw_rect(back, Color("#7d795d"))
		draw_rect(back, Color("#1c1e14"), false)
	var definitions: Dictionary = game.catalog.aircraft if unit.kind == "aircraft" else game.catalog.groundUnits
	Face.draw_face(self, _font, rect, unit, definitions.get(unit.get("definitionId", ""), {}),
		unit.id == focused_unit or unit.hex == selected)
	if picked and selected_ids.size() > 1:
		draw_rect(rect.grow(1), Color("#66edff"), false, 2)
	if pile.any(Face.is_dg):
		Face.draw_dg(self, _font, rect.position - Vector2(6, 6), w)
	if pile.size() > 1 and not hide_count:
		var chip := Rect2(rect.end - Vector2(10, 10), Vector2(15, 14))
		draw_rect(chip, UI.PANEL)
		draw_rect(chip, GLOW, false)
		draw_string(_font, chip.position + Vector2(2, 11), str(pile.size()),
			HORIZONTAL_ALIGNMENT_CENTER, 11, 10, GLOW)


func _polygon(p: Vector2, r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index: int in range(6):
		points.append(p + Vector2.from_angle(TAU * float(index) / 6.0) * r)
	return points


func _pick(point: Vector2) -> String:
	var distance := RADIUS * _zoom
	var found := ""
	for id: String in game.board.area:
		var d := _center(id).distance_to(point)
		if d < distance and Geometry2D.is_point_in_polygon(point, _polygon(_center(id), RADIUS * _zoom)):
			distance = d
			found = id
	return found


func _clear_hover() -> void:
	if _hovered != "":
		_hovered = ""
		hovered.emit("")


func cancel_box() -> bool:
	if not _boxing:
		return false
	_mouse_down = false
	_boxing = false
	_drag = false
	queue_redraw()
	return true


func _box_hexes(end: Vector2) -> Array:
	var box := Rect2(_press, end - _press).abs().grow(0.01)
	var result: Array = []
	for hex: String in game.board.area:
		if box.has_point(_center(hex)):
			result.append(hex)
	return result


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			if _mouse_down:
				accept_event()
				return
			zoom_by(1.16 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.16, event.position)
			accept_event()
			return
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			if event.pressed:
				if event.button_index == MOUSE_BUTTON_LEFT and event.double_click \
						and not (event.ctrl_pressed or event.shift_pressed):
					var double_hex := _pick(event.position)
					if double_hex != "":
						hex_double_clicked.emit(double_hex)
					accept_event()
					return
				_mouse_down = true
				_drag = false
				_press = event.position
				_button = event.button_index
				_boxing = box_enabled and _button == MOUSE_BUTTON_LEFT
				_append = event.shift_pressed
				_toggle = event.ctrl_pressed
			elif _mouse_down and _button == event.button_index:
				_mouse_down = false
				var select := _boxing and box_enabled and (_drag or _append or _toggle)
				_boxing = false
				if select:
					var hexes := _box_hexes(event.position) if _drag else [_pick(event.position)]
					counters_selected.emit(hexes, _append, _toggle)
					queue_redraw()
				elif not _drag:
					var hex := _pick(event.position)
					if hex != "":
						if event.button_index == MOUSE_BUTTON_LEFT:
							hex_selected.emit(hex)
						elif event.button_index == MOUSE_BUTTON_RIGHT:
							inspect_requested.emit(hex)
			accept_event()
	elif event is InputEventMouseMotion:
		if not _mouse_down:
			var hex := _pick(event.position)
			if hex != _hovered:
				_hovered = hex
				hovered.emit(hex)
			return
		if _drag or event.position.distance_to(_press) > 6.0:
			_drag = true
			_clear_hover()
			if _boxing:
				_box_end = event.position
			else:
				_offset += event.relative
			queue_redraw()
			accept_event()
