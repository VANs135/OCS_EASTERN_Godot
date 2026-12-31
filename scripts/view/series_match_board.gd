extends Control

## 通规集共享对局场景的六角格盘面：只消费作品层给出的展示模型，不读规则、不认作品。
## 模型：{hexOrientation:"flat-top"|"pointy-top", hexRadius?:float,
##   hexes:[{id,x,y,fill,city}], units:[{hex,side,label,asset?}], dumps:[{hex,side,tokens}],
##   base?:{path,x0,y0,scale,width,height,crop?:{x,y,w,h}}, imageDirectories?:[String]}
## 具体地图几何、地形色表由作品层 match_ui 投影，本控件只按模型绘制。
## `base` 是作品层给出的扫描拼接底图：先按 `(x0,y0)`/`scale` 把图铺在 `center_px` 同一坐标系里，
## 再把矢量格画成半透明叠层。`crop`（贴图像素，左上原点）只画整图里的一块子图，取景框跟着缩到
## 这块子图对应的世界矩形（多幅拼接图只用到几幅的剧本靠它贴合图幅）。
## `hexRadius` 同理由作品层给（世界像素），不给时按最近邻反推。
## `units[].asset` 是印面算子贴图文件名，`imageDirectories` 是它的查找目录；
## 找得到图就画印面图（外加阵营色描边），找不到退回色条+代号，不会因为素材没装而空盘。

const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const AssetPaths := preload("res://scripts/view/asset_paths.gd")

const DEFAULT_ORIENTATION := "flat-top"
const DEFAULT_HEX_FILL := Color("#2d332d")
const SIDE_FILL := {"axis": Style32.AXIS, "soviet": Style32.SOVIET}
const SIDE_INK := {"axis": Color("#16222e"), "soviet": Color("#2e1916")}
## 印面图边长相对格半径的倍率（OCS 算子印面是正方形，边长约等于格宽）。
const ART_SPAN := 1.78

var _hexes: Array = []
var _by_id: Dictionary = {}
var _units: Array = []
var _dumps: Array = []
var _bounds := Rect2()
var _radius := 54.0
var _orientation := DEFAULT_ORIENTATION
var _base: Dictionary = {}
var _base_tex: Texture2D = null
var _base_path := ""
var _image_dirs: Array = []
var _art: Dictionary = {}
var _zoom := 1.0
var _pan := Vector2.ZERO
var _focus_pending := Vector2.ZERO
var _has_focus_pending := false
var _drag := false
var _drag_moved := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(_on_resized)


func _on_resized() -> void:
	_apply_focus_pending()
	queue_redraw()


## `keep_view` 只给「每次重投影都重设模型」的宿主用（联动合并盘面）：保留玩家已调好的缩放与平移，
## 否则走子一步、推一个阶段，镜头就跳回全图。默认 false，单作对局壳行为不变。
func set_model(model: Dictionary, keep_view: bool = false) -> void:
	var keep := keep_view and not _hexes.is_empty()
	_hexes = []
	_by_id = {}
	_units = []
	_dumps = []
	_orientation = normalize_orientation(str(model.get("hexOrientation", DEFAULT_ORIENTATION)))
	_base = {}
	if model.get("base") is Dictionary:
		_base = (model.get("base") as Dictionary).duplicate(true)
	var base_path := str(_base.get("path", ""))
	if base_path != _base_path:
		_base_path = base_path
		_base_tex = null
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
	_image_dirs = []
	for raw: Variant in model.get("imageDirectories", []):
		var directory := str(raw)
		if not directory.is_empty() and not _image_dirs.has(directory):
			_image_dirs.append(directory)
	for raw: Variant in model.get("dumps", []):
		if raw is Dictionary and _by_id.has(str((raw as Dictionary).get("hex", ""))):
			_dumps.append((raw as Dictionary).duplicate(true))
	_bounds = _with_base_bounds(_compute_bounds())
	_radius = _radius_for(model)
	if not keep:
		_zoom = 1.0
		_pan = Vector2.ZERO
	queue_redraw()


## 底图元数据可用（文件在盘上）时返回 true；纹理解码是惰性的，另见 `base_texture()`。
func has_base() -> bool:
	if _base.is_empty() or _base.get("missing", false) == true:
		return false
	return not str(_base.get("path", "")).is_empty()


func base_texture() -> Texture2D:
	if not has_base():
		return null
	if _base_tex != null:
		return _base_tex
	var path := str(_base.get("path", ""))
	var resolved := path
	if path.begins_with("res://") or path.begins_with("user://"):
		resolved = ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(resolved):
		return null
	var image := Image.load_from_file(resolved)
	if image == null:
		return null
	image.generate_mipmaps()
	_base_tex = ImageTexture.create_from_image(image)
	return _base_tex


## 底图在世界像素里的矩形（`center_px` 坐标系）；无底图时返回空矩形。
## 带 `crop` 时只算子图对应的世界矩形（左上角随子图平移，尺寸随子图缩放）。
func base_rect() -> Rect2:
	if _base.is_empty():
		return Rect2()
	var scale_value := maxf(float(_base.get("scale", 1.0)), 0.0001)
	var origin := Vector2(float(_base.get("x0", 0.0)), float(_base.get("y0", 0.0)))
	var size_value := Vector2(float(_base.get("width", 0.0)), float(_base.get("height", 0.0)))
	var crop := _base_crop()
	if crop.size.x > 0.0 and crop.size.y > 0.0:
		origin += crop.position / scale_value
		size_value = crop.size
	return Rect2(origin, size_value / scale_value)


## 底图的子图矩形（贴图像素）；没给 `crop` 或给得不合法时返回空矩形（画整幅）。
func _base_crop() -> Rect2:
	var raw: Variant = _base.get("crop", null)
	if not raw is Dictionary:
		return Rect2()
	var crop: Dictionary = raw
	return Rect2(float(crop.get("x", 0.0)), float(crop.get("y", 0.0)),
		float(crop.get("w", 0.0)), float(crop.get("h", 0.0)))


func hex_radius() -> float:
	return _radius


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


## 把镜头平移到某个世界格点（`center_px` 坐标系），倍率不动。
## 宿主要在 `_ready` 里调用时控件尺寸可能还没排布好，换算先挂起，等首次绘制或尺寸变化再落。
func focus_on(board_point: Vector2) -> void:
	_focus_pending = board_point
	_has_focus_pending = true
	_apply_focus_pending()
	queue_redraw()


func _apply_focus_pending() -> void:
	if not _has_focus_pending:
		return
	if size.x <= 1.0 or size.y <= 1.0:
		return
	_pan = -(_focus_pending - _bounds.get_center()) * _screen_scale()
	_has_focus_pending = false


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


func _with_base_bounds(bounds: Rect2) -> Rect2:
	var rect := base_rect()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return bounds
	if bounds.size.x <= 0.0:
		return rect
	return bounds.merge(rect)


## 作品层给 `hexRadius` 就用它（印面格半径是固定几何量，反推会偏小）；
## 只给格心时退回按最近邻距离反推。
func _radius_for(model: Dictionary) -> float:
	var declared := float(model.get("hexRadius", 0.0))
	if declared > 0.0:
		return declared
	return _compute_radius()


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
	_apply_focus_pending()
	draw_rect(Rect2(Vector2.ZERO, size), Style32.BACK)
	if _hexes.is_empty():
		return
	var scale_now := _screen_scale()
	var radius_now := _radius * scale_now
	var over_base := has_base() and _draw_base(radius_now >= 3.0) != null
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
	# 每格半径不足 3px 时（合并图上万格的全图视角）格面与格线只剩莫尔纹，
	# 只留算子与据点，省掉 1.7 万次多边形绘制。
	var draw_cells := radius_now >= 3.0
	for raw: Dictionary in _hexes:
		var id := str(raw.id)
		var center := _to_screen(raw.pos)
		if center.x < -radius_now * 2 or center.y < -radius_now * 2 \
				or center.x > size.x + radius_now * 2 or center.y > size.y + radius_now * 2:
			continue
		if draw_cells:
			_draw_hex(center, radius_now, raw, over_base)
		if str(raw.city) != "":
			draw_circle(center + Vector2(0, radius_now * 0.42), maxf(radius_now * 0.11, 2.0), Style32.GOLD)
		var stack: Array = units_by_hex.get(id, [])
		if not stack.is_empty():
			_draw_stack(center, radius_now, stack)
		var piles: Array = dumps_by_hex.get(id, [])
		if not piles.is_empty():
			_draw_dumps(center, radius_now, piles)


## 把拼接底图铺在 `center_px` 坐标系上；返回纹理（没底图没图源时返回 null）。
## `detail` 为假时（每格不足 3px 的全图视角）压到半透明：印刷格线缩成莫尔纹，留着只会干扰算子。
func _draw_base(detail: bool) -> Texture2D:
	var texture := base_texture()
	if texture == null:
		return null
	var rect := base_rect()
	var tint := Color(1.0, 1.0, 1.0, 1.0) if detail else Color(1.0, 1.0, 1.0, 0.35)
	var target := Rect2(_to_screen(rect.position), rect.size * _screen_scale())
	var crop := _base_crop()
	if crop.size.x > 0.0 and crop.size.y > 0.0:
		draw_texture_rect_region(texture, target, crop, tint)
	else:
		draw_texture_rect(texture, target, false, tint)
	return texture


func _draw_hex(center: Vector2, radius_now: float, hex: Dictionary, over_base: bool = false) -> void:
	var points := PackedVector2Array()
	for step in 6:
		var angle := vertex_angle(_orientation, step)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius_now)
	var fill: Color = hex.fill
	var outline := points.duplicate()
	outline.append(points[0])
	if over_base:
		# 压着扫描图时只留一层薄色标归属（印刷地形/河路本来就在图上），格线也淡下去。
		fill.a = 0.12
		draw_colored_polygon(points, fill)
		draw_polyline(outline, Color(0.08, 0.1, 0.08, 0.42), 1.0, true)
		return
	draw_colored_polygon(points, fill)
	draw_polyline(outline, Color(0.22, 0.25, 0.22, 0.9), 1.0, true)


func _draw_stack(center: Vector2, radius_now: float, stack: Array) -> void:
	var art := _stack_art(stack)
	if art != null and radius_now >= 3.0:
		_draw_stack_art(center, radius_now, stack, art)
		return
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


## 堆叠里第一张能取到的印面图；一件都没有时返回 null（退回色条口径）。
func _stack_art(stack: Array) -> Texture2D:
	for raw: Variant in stack:
		if not raw is Dictionary:
			continue
		var texture := _item_art(
			str((raw as Dictionary).get("asset", "")))
		if texture != null:
			return texture
	return null


func _item_art(asset: String) -> Texture2D:
	if asset.is_empty():
		return null
	if _art.has(asset):
		return _art[asset]
	return AssetPaths.load_texture(asset, _image_dirs, _art)


## 印面图口径：方图按格宽铺、阵营色描边，多于一件在右下角标总数（顶件即 stack[0]）。
func _draw_stack_art(center: Vector2, radius_now: float, stack: Array, art: Texture2D) -> void:
	var span := radius_now * ART_SPAN
	var rect := Rect2(center - Vector2(span * 0.5, span * 0.5), Vector2(span, span))
	var lead: Dictionary = stack[0]
	var edge: Color = SIDE_FILL.get(str(lead.get("side", "")), Style32.TEXT)
	if int(stack.size()) > 1:
		# 多件时露一道下沿错层，让玩家看得出这格是叠着的，不会误读成单件。
		var back := Rect2(rect.position + Vector2(span * 0.08, span * 0.08), rect.size)
		draw_rect(back, Color(0.05, 0.06, 0.05, 0.55), true)
		draw_rect(back, edge.darkened(0.35), false, maxf(span * 0.03, 1.0))
	draw_texture_rect(art, rect, false)
	draw_rect(rect, edge, false, maxf(span * 0.045, 1.0))
	if int(stack.size()) > 1:
		var font := get_theme_default_font()
		var font_size := int(clampf(span * 0.34, 8.0, 14.0))
		draw_string(font, Vector2(rect.end.x - font_size * 1.9, rect.end.y - font_size * 0.15),
			"×%d" % stack.size(), HORIZONTAL_ALIGNMENT_LEFT, font_size * 2.0, font_size, Style32.GOLD)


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