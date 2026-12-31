extends RefCounted

## 两套联动板与 TFB 单板的只读拓扑。每套地图的世界格号在本包内有效。
const Topology := preload("res://scripts/data/board_topology.gd")
const Result := preload("res://scripts/core/result.gd")
const MAPS := {
	"tfb": "res://works/tfb/data/map.json",
	"tfb-ttw": "res://works/linked-campaigns/data/tfb-ttw-map.json",
	"ttw-crimea": "res://works/linked-campaigns/data/ttw-crimea-map.json",
}

## 合并盘拼接底图（源库 `地图判读/out` 出的扫描拼接帧）。像素换算式与源库编辑器同一组常量：
##   `px = (center_px - (x0, y0)) * scale`
## 即底图左上角落在世界像素 `(x0, y0)`，图幅在世界坐标里宽 `width / scale`、高 `height / scale`。
## TFB 单库没有拼接帧（源库只出单幅原图），故缺项时模型不带底图。
const BASES := {
	"tfb-ttw": {
		"path": "res://works/linked-campaigns/assets/maps/tfb-ttw-base.jpg",
		"x0": -8.8, "y0": -29.8, "scale": 0.35, "width": 4153, "height": 5332,
	},
	"ttw-crimea": {
		"path": "res://works/linked-campaigns/assets/maps/ttw-crimea-base.jpg",
		"x0": 20.0, "y0": 7400.0, "scale": 0.4, "width": 5072, "height": 4444,
	},
}


## 缺图时返回带 `missing` 的元数据而不是空字典：盘面据此跳过绘制，几何仍可算。
static func base_of(id: String) -> Dictionary:
	if not BASES.has(id):
		return {}
	var row: Dictionary = (BASES[id] as Dictionary).duplicate(true)
	if not FileAccess.file_exists(str(row.get("path", ""))):
		row["missing"] = true
	return row


## 底图在世界像素里的矩形：`{x, y, w, h}`。盘面按这个矩形贴图，逐格按 `center_px` 叠加。
static func base_world_rect(base: Dictionary) -> Dictionary:
	if base.is_empty():
		return {}
	var scale_value := maxf(float(base.get("scale", 1.0)), 0.0001)
	return {
		"x": float(base.get("x0", 0.0)),
		"y": float(base.get("y0", 0.0)),
		"w": float(base.get("width", 0.0)) / scale_value,
		"h": float(base.get("height", 0.0)) / scale_value,
	}


static func load_map(id: String) -> Dictionary:
	if not MAPS.has(id):
		return Result.failure("link:map-id", "未知地图包 %s" % id)
	return Topology.load_snapshot(MAPS[id], id)


static func to_world(board: Dictionary, work: String, printed_hex: String) -> String:
	return Topology.to_world(board, work, printed_hex)


static func source_addresses(board: Dictionary, hex: String) -> Array:
	return Topology.source_addresses(board, hex)


static func edge(board: Dictionary, from: String, to: String) -> Dictionary:
	return Topology.edge(board, from, to)


const EDGE_WEATHERS := ["dry", "freeze", "mud"]


## 印面逐格边消耗（`road_mp` / `river_mp`）→ 通规 `GroundTerrain.chart_cost` 认的
## `{weather: [履带, 轮式, 步行]}` 行表。两者语义**不同**，不能混用：
##   `road_mp`  — 路线替代值（§6.1d）：沿这条边的道路/铁路线走时**就是**这个 MP，不进格内取费；
##   `river_mp` — 格边加成（叠加在格内取费之上），`+3` 即 3 MP，`P`/`All` 为禁行。
## 印面值形如 `{"dry": "1/2,1/2,1/2", "mud": "1,2,1"}`（三列 = 履带/轮式/步行）。
## `SPECIAL(dnieper)` 这类非字典值返回空：那是格边障碍判读（`barrier_of`），不是消耗值。
## 缺某一天气列时不补：`GroundTerrain.chart_cost` 自带回落 dry，补了反而会覆盖回落口径。
static func edge_costs(row: Dictionary) -> Dictionary:
	var out := {}
	var road := _weather_sets(row.get("road_mp", null))
	if not road.is_empty():
		out["roadCost"] = road
	var river := _weather_sets(row.get("river_mp", null))
	if not river.is_empty():
		out["riverAdd"] = river
	return out


static func _weather_sets(raw: Variant) -> Dictionary:
	var out := {}
	if not raw is Dictionary:
		return out
	for weather: String in EDGE_WEATHERS:
		if not (raw as Dictionary).has(weather):
			continue
		var cells := _split_cells(str((raw as Dictionary)[weather]))
		if cells.size() > 0:
			out[weather] = cells
	return out


static func _split_cells(text: String) -> Array:
	var out: Array = []
	for part: String in text.split(","):
		out.append(part.strip_edges())
	return out


static func edge_key(from: String, to: String) -> String:
	return Topology.edge_key(from, to)
