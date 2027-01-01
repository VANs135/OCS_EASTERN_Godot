extends Button

const Assets := preload("res://works/smolensk/view/assets.gd")
const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")

var piece: Dictionary
var definition: Dictionary
var selected := false


func _draw() -> void:
	if piece.is_empty():
		return
	draw_face(self, get_theme_font("font"), Rect2(Vector2(2, 2), size - Vector2(4, 4)),
		piece, definition, selected or is_hovered())
	if is_dg(piece):
		draw_dg(self, get_theme_font("font"), Vector2(1, 1), size.x)


static func is_dg(unit: Dictionary) -> bool:
	return bool(unit.get("disorganized", unit.get("dg", false)))


## 状态标记与算子底图分离，地图按堆叠、底栏按单枚显示。
static func draw_dg(surface: CanvasItem, font: Font, at: Vector2, width: float) -> void:
	var font_size := clampi(roundi(width * 0.27), 10, 14)
	var badge := Rect2(at.round(), Vector2(font_size * 2.0 + 3, font_size + 5))
	surface.draw_rect(badge.grow(1), Color("#33130e"))
	surface.draw_rect(badge, Color("#9b291e"))
	surface.draw_rect(badge, Color("#ffbc72"), false, 1.0)
	surface.draw_string(font, badge.position + Vector2(0, font_size + 1), "DG",
		HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, font_size, Color("#fff2cd"))


## 棋面由实际单位字段排版，地图和堆叠栏共用。
static func draw_face(surface: CanvasItem, font: Font, rect: Rect2, unit: Dictionary,
		definition: Dictionary, active: bool) -> void:
	var axis: bool = unit.side == "axis"
	var paper := Color("#c9c8b5") if axis else Color("#c9a35d")
	var ink := Color("#25251e")
	var x := rect.position.x
	var y := rect.position.y
	var w := rect.size.x
	surface.draw_rect(Rect2(rect.position + Vector2(1, 2), rect.size), Color("#171810"))
	var texture := Assets.counter_texture(unit, definition)
	if texture != null:
		surface.draw_texture_rect(texture, rect, false)
		surface.draw_rect(rect, Style32.TITLE if active else Color("#666553"), false, 2.0 if active else 1.0)
		return
	surface.draw_rect(rect, paper)
	surface.draw_line(Vector2(x + 1, y + 1), Vector2(x + w - 1, y + 1), paper.lightened(0.32), 1)
	surface.draw_line(Vector2(x + 1, y + 1), Vector2(x + 1, y + w - 1), paper.lightened(0.20), 1)
	surface.draw_rect(rect, Style32.TITLE if active else Color("#666553"), false, 2.0 if active else 1.0)
	if w < 16:
		return

	var branch := str(definition.get("branch", ""))
	var icon := Rect2(Vector2(x + w * 0.25, y + w * 0.28), Vector2(w * 0.39, w * 0.21))
	if unit.kind == "transport":
		surface.draw_rect(icon, ink, false, 1.2)
		for dx: float in [0.22, 0.79]:
			surface.draw_circle(icon.position + Vector2(icon.size.x * dx, icon.size.y + 1), maxf(1, w * 0.037), ink)
	elif unit.kind == "aircraft":
		var at := icon.get_center()
		surface.draw_line(at - Vector2(0, w * 0.11), at + Vector2(0, w * 0.12), ink, 1.5)
		surface.draw_line(at - Vector2(w * 0.16, -2), at + Vector2(w * 0.16, 2), ink, 1.5)
	elif branch.contains("armor"):
		surface.draw_rect(icon.grow(1), ink, false, 1.1)
		surface.draw_circle(icon.get_center(), icon.size.y * 0.32, ink)
	elif branch == "artillery" or branch == "anti_tank":
		surface.draw_circle(icon.get_center(), w * 0.054, ink)
		surface.draw_rect(icon, ink, false, 1.0)
	elif branch == "hq":
		surface.draw_line(icon.position, icon.position + Vector2(0, icon.size.y + 3), ink, 1.2)
		surface.draw_rect(icon, ink, false, 1.0)
	else:
		surface.draw_rect(icon, ink, false, 1.0)
		surface.draw_line(icon.position, icon.end, ink, 1.0)
		surface.draw_line(Vector2(icon.end.x, icon.position.y), Vector2(icon.position.x, icon.end.y), ink, 1.0)
	var words := str(unit.name).trim_prefix("Ge ").trim_prefix("Ru ").split(" ", false)
	var code := ""
	for word: String in words:
		if _has_digit(word):
			code = word
	if code == "" and not words.is_empty():
		code = words[0]
	var number_size := maxi(7, roundi(w * 0.24))
	if w >= 27 and unit.kind != "aircraft":
		surface.draw_string(font, Vector2(x + 3, y + w * 0.24), code.left(8),
			HORIZONTAL_ALIGNMENT_RIGHT, w - 6, maxi(7, roundi(w * 0.16)), ink)
	var raw: Dictionary = definition.get("factors", {}).get(unit.get("mode", "combat"), {})
	var numbers := "%s·%s·%s" % [raw.get("attack", "–"), raw.get("ar", "–"), raw.get("ma", 0)]
	if unit.kind == "transport":
		numbers = "%dT" % int(unit.get("cargo", 0))
	elif unit.kind == "aircraft":
		numbers = str(definition.get("rangeHexes", ""))
	surface.draw_string(font, Vector2(x + 2, y + w * 0.87), numbers, HORIZONTAL_ALIGNMENT_CENTER,
		w - 4, number_size, ink)


static func _has_digit(value: String) -> bool:
	for character: String in value:
		if character.is_valid_int():
			return true
	return false
