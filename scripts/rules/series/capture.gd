extends RefCounted

## 条款：§9.14b–§9.14c、§12.11a–§12.11b — 进格夺取表（1d6）。
##
## 夺取表是通规印刷表，只住 `scripts/rules/series/data/tables/ocs-v43-capture.json`：
## 补给站行（9.14b/12.11b）、卡车列（MA > 10）、马车列（MA ≤ 10）同表三列。
## 本模块给出按骰面取百分比、四舍五入到整点/整 T、运输点数按 MA 分列与转移上限；
## 进格资格、控制记录、骰序、位移窗口与历史写入留在作品层。

const Result := preload("res://scripts/core/result.gd")
const TableLoader := preload("res://scripts/rules/series/table_loader.gd")

const TABLE_ID := "capture"
const SERIES_TABLE_DIR_REL := "scripts/rules/series/data/tables"
const RULE := "OCS v4.3 §9.14b–§9.14c、§12.11b"

const DUMP := "dump"
const TRUCKS := "trucks"
const WAGONS := "wagons"

static var _cache: Dictionary = {}


## 通规表目录（相对于 Godot 工程根）。
static func series_table_dir() -> String:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	return (base + "/" + SERIES_TABLE_DIR_REL).simplify_path()


## 读取并解析夺取表；返回 Result.success(表字典) 或 Result.failure。
static func load_table(path: String = "") -> Dictionary:
	if not path.is_empty():
		if not FileAccess.file_exists(path):
			return Result.failure("capture", "找不到夺取表：%s" % path)
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary:
			return Result.failure("invalid_json", "夺取表无法解析：%s" % path)
		return Result.success(parsed)
	var loaded := TableLoader.load_table(TABLE_ID, [series_table_dir()], RULE)
	if not loaded.get("ok", false):
		return loaded
	return Result.success(loaded.value.value)


## 表字典（首次读盘，之后走缓存）；缺表返回空字典，调用方按 0 处理。
static func table() -> Dictionary:
	if _cache.is_empty():
		var loaded := load_table()
		if loaded.get("ok", false):
			_cache = loaded.value
	return _cache


## 测试用：丢掉缓存，让下一次 table() 重新读盘。
static func reset_cache() -> void:
	_cache = {}


## 某一列的骰面 1–6 百分比表（整型，JSON 里的数字统一落成 int）；列名不合法时返回空数组。
static func percents(kind: String) -> Array:
	var row := _row(kind)
	if row.is_empty():
		return []
	var out: Array = []
	for value: Variant in row:
		out.append(int(value))
	return out


## 原始行（JSON 数字可能是浮点）；只在本模块内部用。
static func _row(kind: String) -> Array:
	var columns: Variant = table().get("columns", {})
	if not columns is Dictionary:
		return []
	var row: Variant = (columns as Dictionary).get(kind, null)
	return row if row is Array else []


## 按骰面取该类（dump/trucks/wagons）的夺取百分比；骰面越界得 0。
static func percent(kind: String, die: int) -> int:
	var row := _row(kind)
	if die < 1 or die > row.size():
		return 0
	return int(row[die - 1])


## 通用夺取量：按骰面取百分比后四舍五入到最近整数（正数半值进位）。
## 运输点数目与 SP 数目都走这里：规则对两者同等作用，SP 永远取整到最近 T。
static func taken(quantity: int, kind: String, die: int) -> int:
	var share := percent(kind, die)
	if share <= 0:
		return 0
	return int(roundf(float(quantity) * float(share) / 100.0))


## 补给站行（9.14b/12.11b）：骰面 1–6 为 0/25/25/50/50/75。
static func dump_percents() -> Array:
	return percents(DUMP)


## 按骰面取可夺取 T 数；沿用 TS 的 Math.round（正数半值进位）。
static func dump_taken(tokens: int, die: int) -> int:
	return taken(tokens, DUMP, die)


## 夺取结果：taken 归夺取方，destroyed 从盘面移除。
static func dump_settlement(tokens: int, die: int) -> Dictionary:
	var got := dump_taken(tokens, die)
	return {"taken": got, "destroyed": tokens - got}


## 9.14c：运输点数的 MA 分列阈值（表下正文：MA > 10 用「卡车」列，MA ≤ 10 用「马车」列）。
static func class_threshold() -> int:
	var raw: Variant = table().get("transportClassByMoveAllowance", 10)
	return int(raw) if raw is int or raw is float else 10


## 9.14c：按印刷 MA 把运输点数分到卡车列 / 马车列。
static func transport_class(move_allowance: float) -> String:
	return TRUCKS if move_allowance > float(class_threshold()) else WAGONS


## 9.14c：运输点数夺取量（取整到最近整点；算式同表下正文）。
static func transport_taken(points: int, kind: String, die: int) -> int:
	return taken(points, kind, die)


## 9.14c 表头把表注号挂成列角标：补给站挂 1（剩余被消灭）、卡车挂 2/4、马车挂 3/4。
## 距离按列走，不随骰面变化。
static func footnotes(kind: String) -> Array:
	var all: Variant = table().get("footnotes", {})
	if not all is Dictionary:
		return []
	var row: Variant = (all as Dictionary).get(kind, null)
	if not row is Array:
		return []
	var out: Array = []
	for value: Variant in row:
		out.append(int(value))
	return out


## 9.14c 表注 2/3：剩余部分的转移距离上限（卡车 10 格、马车 5 格）。
## 表头把 2/3 挂成卡车列与马车列的角标，所以距离按列走，不随骰面变化。
static func displacement_limit(kind: String) -> int:
	var limits: Variant = table().get("displacementLimit", {})
	if limits is Dictionary:
		var raw: Variant = (limits as Dictionary).get(kind, null)
		if raw is int or raw is float:
			return int(raw)
	return 10 if kind == TRUCKS else 5