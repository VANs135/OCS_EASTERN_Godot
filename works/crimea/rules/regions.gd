extends RefCounted
## 条款：§1.1a — 克里米亚地图区域判据（只读地图格数据，不读剧本号与剧本数据）。
## 原文：
##   crimea「F16.26 与 F27.23 以南(含)并延伸至 F47.11 的陆地」
##   taman_peninsula「刻赤海峡以东、F62.17 以南的陆地」
##   ukraine「地图顶缘、克里米亚以北的陆地」
## 口径：格心 (col, v)，v = (35 - print_row) + 0.5 * (col % 2)（与地图标定 odd-q 一致）。
## 克里米亚侧 = F16.26→F27.23 两格格心连线南侧（含线上）；塔曼按既有「自 F48.08 沿陆地洪泛且
## print_row ≤ 17」单列；水域（blocked_water、Blocked/Kerch Strait、sivash/sea/sea_box/
## kerch_strait 封锁格）不属陆地；乌克兰 = 陆地 − 克里米亚侧 − 塔曼。

const MapData := preload("res://works/crimea/data/map_data.gd")
const CRIMEA_LINE_A := "16.26"
const CRIMEA_LINE_B := "27.23"
const TAMAN_ANCHOR := "48.08"
const TAMAN_SOUTH_ROW := 17
const WATER_BLOCK_KINDS := ["sea", "sea_box", "sivash", "kerch_strait"]


static func _center(cell: Dictionary) -> Vector2:
	var col := int(cell.get("col", 0))
	var row := int(cell.get("print_row", 0))
	return Vector2(float(col), float(35 - row) + 0.5 * float(col % 2))


## 格是否在 F16.26→F27.23 分界线南侧（含线上）＝克里米亚一侧。
static func south_of_crimea_line(map: Dictionary, cell: Dictionary) -> bool:
	var a: Dictionary = MapData.hex_at(map, CRIMEA_LINE_A)
	var b: Dictionary = MapData.hex_at(map, CRIMEA_LINE_B)
	if a.is_empty() or b.is_empty():
		return false
	var pa := _center(a)
	var pb := _center(b)
	var p := _center(cell)
	if is_equal_approx(pa.x, pb.x):
		return p.y <= pa.y + 0.0001
	var line_y := pa.y + (p.x - pa.x) * (pb.y - pa.y) / (pb.x - pa.x)
	return p.y >= line_y - 0.0001


## 陆地格：图上、非 blocked_water、地形非 Blocked/Kerch Strait、格内无水域封锁。
static func is_land_hex(cell: Dictionary) -> bool:
	if not bool(cell.get("on_map", false)):
		return false
	if str(cell.get("terrain_status", "")) == "blocked_water":
		return false
	if str(cell.get("terrain", "")) in ["Blocked", "Kerch Strait"]:
		return false
	var raw_blocked: Variant = cell.get("blocked_kind", null)
	if raw_blocked != null and WATER_BLOCK_KINDS.has(str(raw_blocked)):
		return false
	return true


## §1.1a 塔曼半岛：刻赤海峡以东、F62.17 以南的陆地（南为 print_row ≤ 17）；
## 与既有 `_is_plain_land_hex` 同口径（只看 terrain_status 与地形，不细究格内水域封锁）。
static func is_taman_land(cell: Dictionary) -> bool:
	if not bool(cell.get("on_map", false)):
		return false
	if int(cell.get("print_row", 0)) > TAMAN_SOUTH_ROW:
		return false
	if str(cell.get("terrain_status", "")) == "blocked_water":
		return false
	return str(cell.get("terrain", "")) not in ["Blocked", "Kerch Strait"]


## 塔曼半岛格集：自 F48.08 沿陆地洪泛；挂在本次地图字典上缓存。
static func taman_hexes(map: Dictionary) -> Dictionary:
	var cached: Variant = map.get("_regionTaman", null)
	if cached is Dictionary:
		return cached
	var out := {}
	if not bool(MapData.hex_at(map, TAMAN_ANCHOR).get("on_map", false)):
		return out
	out[TAMAN_ANCHOR] = true
	var queue: Array = [TAMAN_ANCHOR]
	while not queue.is_empty():
		var hex := str(queue.pop_back())
		for raw_next: Variant in MapData.neighbors_at(map, hex):
			var next := str(raw_next)
			if out.has(next) or not is_taman_land(MapData.hex_at(map, next)):
				continue
			out[next] = true
			queue.append(next)
	map["_regionTaman"] = out
	return out


## 乌克兰格集：地图顶缘、克里米亚以北的陆地（陆地 − 克里米亚侧 − 塔曼）；挂在本次地图字典上缓存。
static func ukraine_hexes(map: Dictionary) -> Dictionary:
	var cached: Variant = map.get("_regionUkraine", null)
	if cached is Dictionary:
		return cached
	var taman := taman_hexes(map)
	var out := {}
	var raw_hexes: Variant = map.get("hexes", null)
	if raw_hexes is Dictionary:
		for raw_hex: Variant in (raw_hexes as Dictionary).keys():
			var hex := str(raw_hex)
			var raw_cell: Variant = (raw_hexes as Dictionary)[raw_hex]
			if not raw_cell is Dictionary:
				continue
			var cell: Dictionary = raw_cell
			if not is_land_hex(cell) or south_of_crimea_line(map, cell) or taman.has(hex):
				continue
			out[hex] = true
	map["_regionUkraine"] = out
	return out


static func is_ukraine_hex(map: Dictionary, hex: String) -> bool:
	return ukraine_hexes(map).has(MapData.normalize_hex(hex))