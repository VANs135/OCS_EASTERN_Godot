extends Button

## 第三冬 v32 顶栏线图标（取自 v32 图标集，独立副本避免跨作品依赖）。
const PATHS := {
	"advance": [[[7,3],[17,3]],[[7,21],[17,21]],[[8.6,3],[8.6,6.2],[12,10.6],[15.4,6.2],[15.4,3]],
		[[8.6,21],[8.6,17.8],[12,13.4],[15.4,17.8],[15.4,21]]],
	"undo": [[[9,14],[4,9],[9,4]],[[4,9],[13,9],[16,9.9],[18,12],[19,15],[18,18],[16,20],[13,21],[10,21]]],
	"settings": [[[4,7],[20,7]],[[4,17],[20,17]],[[9,4],[9,10]],[[15,14],[15,20]]],
	"close": [[[6,6],[18,18]],[[18,6],[6,18]]],
	"plus": [[[6,12],[18,12]],[[12,6],[12,18]]],
	"minus": [[[6,12],[18,12]]],
	"fit": [[[4,9],[4,4],[9,4]],[[15,4],[20,4],[20,9]],[[20,15],[20,20],[15,20]],[[9,20],[4,20],[4,15]]],
}

var glyph := ""
var tint := Color.WHITE


func _draw() -> void:
	var scale := (15.0 if size.x <= 30.0 else 18.0) / 24.0
	var origin := size / 2.0 - Vector2.ONE * (12.0 * scale)
	var color := tint if not disabled else Color(tint, 0.38)
	for path: Array in PATHS.get(glyph, []):
		var points := PackedVector2Array()
		for point: Array in path:
			points.append(origin + Vector2(float(point[0]), float(point[1])) * scale)
		draw_polyline(points, color, 1.55, true)