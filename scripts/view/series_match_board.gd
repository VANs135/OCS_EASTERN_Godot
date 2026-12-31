extends Control

## 通规集共享对局场景的六角格盘面：只消费作品层给出的展示模型，不读规则、不认作品。
## 模型：{hexOrientation:"flat-top"|"pointy-top",
##   hexes:[{id,x,y,fill,city}], units:[{hex,side,label}], dumps:[{hex,side,tokens}]}。
## 具体地图几何、地形色表由作品层 match_ui 投影，本控件只按模型绘制。

const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")

const DEFAULT_ORIENTATION := "flat-top"
const DEFAULT_HEX_FILL := Color("#2d332d")
const SIDE_FILL := {"axis": Style32.AXIS, "soviet": Style32.SOVIET}
const SIDE_INK := {"axis": Color("#16222e"), "soviet": Color("#2e1916")}

var _hexes: Array = []
var _by_id: Dictionary = {}
var _units: Array = []
var _dumps: Array = []
var _bounds := Rect2()
var _radius := 54.0
var _orientation := DEFAULT_ORIENTATION
var _zoom := 1.0
var _pan := Vector2.ZERO
var _drag := false
var _drag_moved := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(queue_redraw)


## `keep_view` 只给「每次重投影都重设模型」的宿主用（联动合并盘面）：保留玩家已调好的缩放与平移，
## 否则走子一步、推一个阶段，镜头就跳回全图。默认 false，单作对局壳行为不变。
func set_model(model: Dictionary, keep_view: bool = false) -> void:
	var keep := keep_view and not _hexes.is_empty()
	_hexes = []
	_by_id = {}
	_units = []
	_dumps = []
	_orientation = normalize_orientation(str(model.get("hexOrientation", DEFAULT_ORIENTATION)))
	for raw: Variant in model.get("hexes", []):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		if id.is_empty():
			continue
		var entry := {"id": id, "pos": Vector2(float(row.get("x", 0)), float(row.get("y", 0))),
			"fill": _parse_fill(row.get("fill", null)), "city": str(row.get("city", ""))}
		_hexes.append(entry)
		_by_id[id] = entry
	for raw: Variant in model.get("units", []):
		if raw is Dictionary and _by_id.has(str((raw as Dictionary).get("hex", ""))):
			_units.append((raw as Dictionary).duplicate(true))
	for raw: Variant in model.get("dumps", []):
		if raw is Dictionary and _by_id.has(str((raw as Dictionary).get("hex", ""))):
			_dumps.append((raw as Dictionary).duplicate(true))
	_bounds = _compute_bounds()
	_radius = _compute_radius()
	if not keep:
		_zoom = 1.0
		_pan = Vector2.ZERO
	queue_redraw()


func hex_count() -> int:
	return _hexes.size()


func unit_count() -> int:
	return _units.size()


func dump_count() -> int:
	return _dumps.size()


func orientation() -> String:
	return _orientation


func hex_fill(id: String) -> Color:
	if _by_id.has(id):
		return (_by_id[id] as Dictionary).fill
	return DEFAULT_HEX_FILL


static func normalize_orientation(value: String) -> String:
	return "pointy-top" if value == "pointy-top" else DEFAULT_ORIENTATION


static func vertex_angle(orientation_name: String, step: int) -> float:
	var base := -PI / 2.0 if normalize_orientation(orientation_name) == "pointy-top" else 0.0
	return base + float(step) * PI / 3.0


static func _parse_fill(raw: Variant) -> Color:
	if raw is Color:
		return raw
	if raw is String and not (raw as String).is_empty():
		return Color.from_string(str(raw), DEFAULT_HEX_FILL)
	return DEFAULT_HEX_FILL


func zoom_by(factor: float) -> void:
	_zoom = clampf(_zoom * factor, 0.35, 6.0)
	queue_redraw()


func fit_view() -> void:
	_zoom = 1.0
	_pan = Vector2.ZERO
	queue_redraw()


func _compute_bounds() -> Rect2:
	if _hexes.is_empty():
		return Rect2()
	var first: Dictionary = _hexes[0]
	var min_x := float(first.pos.x)
	var max_x := min_x
	var min_y := float(first.pos.y)
	var max_y := min_y
	for raw: Dictionary in _hexes:
		var p: Vector2 = raw.pos
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	return Rect2(min_x, min_y, maxf(max_x - min_x, 1.0), maxf(max_y - min_y, 1.0))


func _compute_radius() -> float:
	var best := INF
	for index in mini(_hexes.size(), 24):
		var a: Vector2 = _hexes[index].pos
		for other in _hexes.size():
			if other == index:
				continue
			var d := a.distance_to(_hexes[other].pos)
			if d > 1.0 and d < best:
				best = d
	if best == INF:
		return 54.0
	return best / sqrt(3.0)


func _fit_scale() -> float:
	if _hexes.is_empty():
		return 1.0
	var avail := size - Vector2(56.0, 48.0)
	if avail.x <= 1.0 or avail.y <= 1.0:
		return 0.5
	var span := _bounds.size + Vector2(_radius * 2.0, _radius * 2.0)
	return clampf(minf(avail.x / span.x, avail.y / span.y), 0.05, 4.0)


func _screen_scale() -> float:
	return _fit_scale() * _zoom


func _to_screen(board_point: Vector2) -> Vector2:
	return (board_point - _bounds.get_center()) * _screen_scale() + size * 0.5 + _pan


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style32.BACK)
	if _hexes.is_empty():
		return
	var scale_now := _screen_scale()
	var radius_now := _radius * scale_now
	var units_by_hex := {}
	for raw: Dictionary in _units:
		var key := str(raw.get("hex", ""))
		if not units_by_hex.has(key):
			units_by_hex[key] = []
		(units_by_hex[key] as Array).append(raw)
	var dumps_by_hex := {}
	for raw: Dictionary in _dumps:
		var key := str(raw.get("hex", ""))
		if not dumps_by_hex.has(key):
			dumps_by_hex[key] = []
		(dumps_by_hex[key] as Array).append(raw)
	for raw: Dictionary in _hexes:
		var id := str(raw.id)
		var center := _to_screen(raw.pos)
		if center.x < -radius_now * 2 or center.y < -radius_now * 2 \
				or center.x > size.x + radius_now * 2 or center.y > size.y + radius_now * 2:
			continue
		_draw_hex(center, radius_now, raw)
		if str(raw.city) != "":
			draw_circle(center + Vector2(0, radius_now * 0.42), maxf(radius_now * 0.11, 2.0), Style32.GOLD)
		var stack: Array = units_by_hex.get(id, [])
		if not stack.is_empty():
			_draw_stack(center, radius_now, stack)
		var piles: Array = dumps_by_hex.get(id, [])
		if not piles.is_empty():
			_draw_dumps(center, radius_now, piles)


func _draw_hex(center: Vector2, radius_now: float, hex: Dictionary) -> void:
	var points := PackedVector2Array()
	for step in 6:
		var angle := vertex_angle(_orientation, step)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius_now)
	var fill: Color = hex.fill
	draw_colored_polygon(points, fill)
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, Color(0.22, 0.25, 0.22, 0.9), 1.0, true)


func _draw_stack(center: Vector2, radius_now: float, stack: Array) -> void:
	var width := radius_now * 1.05
	var height := maxf(radius_now * 0.42, 12.0)
	var offset := minf(int(stack.size()) - 1, 3) * 2.5
	var origin := center - Vector2(width * 0.5, height * 0.5)
	for index in stack.size():
		if index >= 3:
			break
		var item: Dictionary = stack[index]
		var side := str(item.get("side", ""))
		var rect := Rect2(origin - Vector2(offset, offset) + Vector2(index * 1.5, index * 1.5), Vector2(width, height))
		draw_rect(rect, SIDE_FILL.get(side, Style32.TEXT), true)
		draw_rect(rect, Color(0.05, 0.06, 0.05, 0.9), false, 1.0)
	var lead: Dictionary = stack[0]
	var label := str(lead.get("label", "")).strip_edges()
	if label.is_empty():
		label = "?"
	if label.length() > 9:
		label = label.left(9)
	var font := get_theme_default_font()
	var font_size := int(clampf(radius_now * 0.24, 8.0, 12.0))
	var ink: Color = SIDE_INK.get(str(lead.get("side", "")), Style32.BACK)
	draw_string(font, Vector2(center.x - width * 0.5, center.y + font_size * 0.35), label,
		HORIZONTAL_ALIGNMENT_CENTER, width, font_size, ink)
	if stack.size() > 1:
		draw_string(font, Vector2(center.x + width * 0.28, center.y - height * 0.36), "×%d" % stack.size(),
			HORIZONTAL_ALIGNMENT_LEFT, radius_now, maxf(font_size - 1, 7),
			Style32.GOLD)


func _draw_dumps(center: Vector2, radius_now: float, piles: Array) -> void:
	var total := 0
	var side := ""
	for item: Dictionary in piles:
		total += int(item.get("tokens", 0))
		side = str(item.get("side", side))
	if total <= 0:
		return
	var marker_center := center + Vector2(-radius_now * 0.48, -radius_now * 0.46)
	draw_circle(marker_center, maxf(radius_now * 0.2, 6.0), SIDE_FILL.get(side, Style32.GOLD))
	var font := get_theme_default_font()
	var text := ("%dT" % int(ceil(total / 4.0))) if total % 4 == 0 else str(total)
	draw_string(font, Vector2(marker_center.x - radius_now * 0.22, marker_center.y + 3.5), text,
		HORIZONTAL_ALIGNMENT_CENTER, radius_now * 0.44, 9, SIDE_INK.get(side, Style32.BACK))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			if mouse.pressed:
				_drag = true
				_drag_moved = false
			else:
				_drag = false
				accept_event()
		elif mouse.pressed and mouse.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(1.12)
			accept_event()
		elif mouse.pressed and mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / 1.12)
			accept_event()
	elif event is InputEventMouseMotion and _drag:
		var motion := event as InputEventMouseMotion
		if motion.relative.length() > 0.0:
			_pan += motion.relative
			_drag_moved = true
			queue_redraw()
		accept_event()