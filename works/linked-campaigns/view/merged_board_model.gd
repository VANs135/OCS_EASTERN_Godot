extends RefCounted

## L3（东线联动层）：把合并封版盘面投影成共享六角格盘面的展示模型。
## 只读 `game["board"]` 的格、`merged_projection` 的堆叠与 `game["dumps"]`；不判规则、不改状态、不绘制控件。
## 输出与 `scripts/view/series_match_board.gd::set_model` 的输入一致：
##   {hexOrientation, hexRadius, hexes:[{id,x,y,fill,city}], units:[{hex,side,label}],
##    dumps:[{hex,side,tokens}], base:{path,x0,y0,scale,width,height}}
## `x/y` 取印面中心像素（`center_px`），与 TFB 单作 `match_ui.gd::_scenario_hexes` 同一口径；
## `fill` 一律给 `#rrggbb` 字符串（盘面自己解析），本层不做颜色换算。
## `base` 是源库出的扫描拼接帧（`data/board.gd::BASES`）；给了它盘面就先把底图铺上，
## 再按同一套 `center_px` 叠矢量格与算子，两者天然对位。

const MergedView := preload("res://works/linked-campaigns/view/merged_projection.gd")
const BoardData := preload("res://works/linked-campaigns/data/board.gd")
const Faces := preload("res://works/linked-campaigns/data/counter_faces.gd")

const HEX_ORIENTATION := "flat-top"
## 算子印面贴图的查找目录，按此顺序铺（盘面自会跳过不存在的目录）：
## 仓库内的作品图集（盒面卡等）在前，gitignore 的 local_assets 扫描图在后。
const IMAGE_WORKS := ["third-winter", "tfb", "crimea"]
## 印面格半径（世界像素）。两套合并帧同帧：列距 95.0、行距 109.6 = √3·63.33，
## 盘面拿它定六角格大小，才能和底图印刷格线贴合（按最近邻反推会小一圈）。
const HEX_RADIUS := 63.33
const FALLBACK_FILL := "#2d332d"
## 合并库的 `terrain` 只有 7 类（tfb-ttw 实测：Open 8913 / Light Woods 3136 / Swamp 2328 /
## Hills 1268 / Rough 698 / Heavy Woods 448 / Mountain 321）；城市格按 `city_level` 另提亮，
## 免得 575 个聚落格和空野地一个颜色。
const TERRAIN_FILL := {
	"Open": "#313b32", "Light Woods": "#2c4032", "Heavy Woods": "#22372a", "Swamp": "#2c4142",
	"Hills": "#4b4434", "Rough": "#3d3a30", "Mountain": "#4a4038",
}
const CITY_FILL := {"Village": "#3a3a30", "Minor City": "#414133", "Major City": "#4a4638"}


static func terrain_fill(terrain: String) -> String:
	return str(TERRAIN_FILL.get(terrain, FALLBACK_FILL))


## `view` 可传入宿主刚算好的投影，省一次全量投影；留空则自己跑 `MergedView.project`。
static func build(game: Dictionary, view: Dictionary = {}) -> Dictionary:
	var cells := _cells(game)
	var hexes: Array = []
	for raw: Variant in cells.values():
		if not raw is Dictionary:
			continue
		var cell: Dictionary = raw
		if cell.get("on_map", true) != true:
			continue
		var id := str(cell.get("hex_id", ""))
		if id.is_empty():
			continue
		var center_row: Variant = cell.get("center_px", [])
		if not center_row is Array or (center_row as Array).size() < 2:
			continue
		var center: Array = center_row
		var terrain := str(cell.get("terrain", ""))
		var city := str(cell.get("city_level", ""))
		hexes.append({"id": id, "x": float(center[0]), "y": float(center[1]),
			"terrain": terrain,
			"fill": str(CITY_FILL.get(city, terrain_fill(terrain))),
			"city": str(cell.get("city_name", ""))})
	hexes.sort_custom(_by_xy)
	var projected: Dictionary = view if not view.is_empty() else MergedView.project(game)
	var units: Array = []
	for raw_stack: Variant in projected.get("stacks", []):
		if not raw_stack is Dictionary:
			continue
		var stack: Dictionary = raw_stack
		var hex := str(stack.get("hex", ""))
		if hex.is_empty():
			continue
		for section: String in ["units", "air"]:
			for raw_item: Variant in stack.get(section, []):
				if not raw_item is Dictionary:
					continue
				var item: Dictionary = raw_item
				var work := str(item.get("work", ""))
				var db := Faces.db_of(work)
				var move_face := str(item.get("mode", "combat")) == "move"
				units.append({"hex": hex, "side": str(item.get("side", "")),
					"label": str(item.get("ref", item.get("id", ""))),
					"work": work, "moveFace": move_face,
					"asset": Faces.face(db, str(item.get("ref", "")), move_face)})
	var dumps: Array = []
	var piles: Variant = game.get("dumps", {})
	if piles is Dictionary:
		for raw_pile: Variant in (piles as Dictionary).values():
			if not raw_pile is Dictionary:
				continue
			var pile: Dictionary = raw_pile
			var hex := str(pile.get("hex", ""))
			if hex.is_empty() or int(pile.get("tokens", 0)) <= 0:
				continue
			dumps.append({"hex": hex, "side": str(pile.get("side", "")),
				"tokens": int(pile.get("tokens", 0))})
	return {"hexOrientation": HEX_ORIENTATION, "hexRadius": HEX_RADIUS,
		"hexes": hexes, "units": units, "dumps": dumps, "imageDirectories": image_dirs(),
		"base": BoardData.base_of(_board_id(game))}


## 算子贴图目录（绝对路径，盘面直接按它找文件）。图纸按作品分目录：
## 仓库内的 `res://works/third-winter/assets/images` 放随仓库分发的盒面卡，
## `local_assets/<work>/images` 放不入库的刺绣扫描算子图（`tools/sync-counter-art.ps1` 同步）。
static func image_dirs() -> Array:
	var out: Array = []
	var candidates := ["res://works/third-winter/assets/images"]
	for work: String in IMAGE_WORKS:
		candidates.append("res://local_assets/".path_join(work).path_join("images"))
	for raw: String in candidates:
		if not DirAccess.dir_exists_absolute(raw) or out.has(raw):
			continue
		out.append(raw)
	return out


static func _board_id(game: Dictionary) -> String:
	var board: Variant = game.get("board", {})
	if not board is Dictionary:
		return ""
	var snapshot: Variant = (board as Dictionary).get("snapshot", {})
	if not snapshot is Dictionary:
		return ""
	return str((snapshot as Dictionary).get("id", ""))


static func _cells(game: Dictionary) -> Dictionary:
	var board: Variant = game.get("board", {})
	if not board is Dictionary:
		return {}
	var raw: Variant = (board as Dictionary).get("hexes", {})
	return raw if raw is Dictionary else {}


## 先纵后横，等于按盘面视觉顺序排，用例里比对首末格时不受字典遍历顺序影响。
static func _by_xy(a: Dictionary, b: Dictionary) -> bool:
	var ay := float(a.get("y", 0.0))
	var by := float(b.get("y", 0.0))
	if not is_equal_approx(ay, by):
		return ay < by
	return float(a.get("x", 0.0)) < float(b.get("x", 0.0))
