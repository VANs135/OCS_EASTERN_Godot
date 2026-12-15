extends RefCounted

## OCS v4.3 §9.14b–c、§12.11 — 进格夺取表（1d6）：补给站行、卡车列（MA > 10）、马车列（MA ≤ 10）。
## 表只住 `scripts/rules/series/data/tables/ocs-v43-capture.json`，由 `series/capture.gd` 取用；
## 进格资格、控制记录、骰序、位移窗口与历史写入留在作品层。

const SeriesCapture := preload("res://scripts/rules/series/capture.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const WorkCapture := preload("res://works/third-winter/rules/capture.gd")

const SERIES_PATH := "res://scripts/rules/series/capture.gd"
const WORK_PATH := "res://works/third-winter/rules/capture.gd"
const CAMPAIGN_PATH := "res://works/third-winter/rules/campaign_capture.gd"
const TABLE_PATH := "res://scripts/rules/series/data/tables/ocs-v43-capture.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_table_file(expect)
	_test_dump_row(expect)
	_test_transport_rows(expect)
	_test_settlement(expect)
	_test_work(expect)
	_test_work_delegates(expect)
	_test_campaign_adapter(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("supply.capture")
	expect.call(not clause.is_empty(), "规则集登记夺取表条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §9.14b–c、§12.11",
		"夺取表条款同时覆盖 9.14b–c 与 12.11")
	expect.call(SeriesRules.RULES.has("supply.capture"), "通规 supply.capture 已在 L1 登记为能力点")
	var special: Dictionary = SeriesRules.clause("combat.special")
	expect.call(not str(special.get("source", "")).contains("9.14c"),
		"9.14c 不再算在 combat.special 名下")


static func _test_table_file(expect: Callable) -> void:
	expect.call(FileAccess.file_exists(TABLE_PATH), "夺取表以通规数据文件存在")
	var loaded: Dictionary = SeriesCapture.load_table()
	expect.call(loaded.get("ok", false), "夺取表可由通规装载器读取")
	if loaded.get("ok", false):
		var table: Dictionary = loaded.value
		expect.call(str(table.get("seriesVersion", "")) == "4.3", "夺取表自带 v4.3 版本")
		expect.call(str(table.get("rule", "")).contains("9.14"), "夺取表自带条款号")
		SeriesCapture._reset_cache()
		var columns: Dictionary = table.get("columns", {})
		expect.call((columns.get("dump", []) as Array).size() == 6
			and (columns.get("trucks", []) as Array).size() == 6
			and (columns.get("wagons", []) as Array).size() == 6, "三列各有骰面 1–6 六个值")
	expect.call(SeriesCapture.transport_taken(4, "unknown", 4) == 0, "未知列按 0 处理")


static func _column(kind: String) -> Array:
	var columns: Variant = SeriesCapture.table().get("columns", {})
	if not columns is Dictionary:
		return []
	var row: Variant = (columns as Dictionary).get(kind, [])
	if not row is Array:
		return []
	var out: Array = []
	for value: Variant in row:
		out.append(int(value))
	return out


static func _notes(kind: String) -> Array:
	var notes: Variant = SeriesCapture.table().get("footnotes", {})
	if not notes is Dictionary:
		return []
	var row: Variant = (notes as Dictionary).get(kind, [])
	if not row is Array:
		return []
	var out: Array = []
	for value: Variant in row:
		out.append(int(value))
	return out


static func _test_dump_row(expect: Callable) -> void:
	expect.call(_column("dump") == [0, 25, 25, 50, 50, 75],
		"补给站列按骰面 1–6 为 0/25/25/50/50/75")
	expect.call(SeriesCapture.dump_taken(4, 1) == 0, "骰 1 不夺取")
	expect.call(SeriesCapture.dump_taken(4, 2) == 1, "骰 2 取 25% → 1T")
	expect.call(SeriesCapture.dump_taken(4, 4) == 2, "骰 4 取 50% → 2T")
	expect.call(SeriesCapture.dump_taken(4, 6) == 3, "骰 6 取 75% → 3T")
	expect.call(SeriesCapture.dump_taken(3, 4) == 2, "1.5T 按四舍五入进位到 2T")
	expect.call(SeriesCapture.dump_taken(1, 4) == 1, "0.5T 按四舍五入进位到 1T")
	expect.call(SeriesCapture.dump_taken(4, 0) == 0, "骰面 0 不夺取")
	expect.call(SeriesCapture.dump_taken(4, 7) == 0, "骰面 7 不夺取")


static func _test_transport_rows(expect: Callable) -> void:
	expect.call(_column("trucks") == [0, 0, 25, 50, 50, 75],
		"卡车列按骰面 1–6 为 0/0/25/50/50/75")
	expect.call(_column("wagons") == [0, 0, 25, 50, 75, 100],
		"马车列按骰面 1–6 为 0/0/25/50/75/100")
	expect.call(SeriesCapture.transport_class(45.0) == "trucks", "MA 45 走卡车列")
	expect.call(SeriesCapture.transport_class(11.0) == "trucks", "MA 11 已大于 10，走卡车列")
	expect.call(SeriesCapture.transport_class(10.0) == "wagons", "MA 10 走马车列")
	expect.call(SeriesCapture.transport_class(0.0) == "wagons", "无 MA 的运输点不冒充卡车")
	expect.call(SeriesCapture.displacement_limit("trucks") == 10, "卡车剩余部分移动最多 10 格")
	expect.call(SeriesCapture.displacement_limit("wagons") == 5, "马车剩余部分移动最多 5 格")
	var footnotes: Array = _notes("dump")
	expect.call(footnotes == [1], "补给站列挂表注 1（剩余被消灭）")
	expect.call(_notes("wagons") == [3, 4], "马车列挂表注 3、4（5 格 + 移动阶段可动）")
	expect.call(_notes("trucks") == [2, 4], "卡车列挂表注 2、4（10 格 + 移动阶段可动）")
	expect.call(SeriesCapture.transport_taken(4, "trucks", 2) == 0, "卡车骰 2 不夺取")
	expect.call(SeriesCapture.transport_taken(4, "trucks", 3) == 1, "4 点骰 3 取 25% → 1 点")
	expect.call(SeriesCapture.transport_taken(3, "wagons", 5) == 2, "3 点骰 5 取 75% → 2.25 取整 2 点")
	expect.call(SeriesCapture.transport_taken(3, "wagons", 3) == 1, "3 点骰 3 取 25% → 0.75 取整 1 点")
	expect.call(SeriesCapture.transport_taken(4, "wagons", 6) == 4, "马车骰 6 全夺")
	expect.call(SeriesCapture.transport_taken(6, "wagons", 5) == 5, "载货 SP 与点数同骰同口径：6T×75% → 5T")


static func _test_settlement(expect: Callable) -> void:
	var four: Dictionary = SeriesCapture.dump_settlement(4, 4)
	expect.call(int(four.taken) == 2 and int(four.destroyed) == 2, "4T 夺取 2T、销毁 2T")
	var exact: Dictionary = SeriesCapture.dump_settlement(4, 6)
	expect.call(int(exact.taken) == 3 and int(exact.destroyed) == 1, "4T 夺取 3T、销毁 1T")
	var zero: Dictionary = SeriesCapture.dump_settlement(4, 1)
	expect.call(int(zero.taken) == 0 and int(zero.destroyed) == 4, "骰 1 全部销毁")
	var empty: Dictionary = SeriesCapture.dump_settlement(0, 4)
	expect.call(int(empty.taken) == 0 and int(empty.destroyed) == 0, "空堆结算为零")


static func _test_work(expect: Callable) -> void:
	for die: int in range(1, 7):
		expect.call(WorkCapture.captured_amount(7, "dump", die) == SeriesCapture.dump_taken(7, die),
			"作品补给站夺取量复用通规表 · 骰 %d" % die)
		expect.call(WorkCapture.captured_amount(5, "trucks", die)
			== SeriesCapture.transport_taken(5, "trucks", die), "作品卡车夺取量复用通规表 · 骰 %d" % die)
		expect.call(WorkCapture.captured_amount(5, "wagons", die)
			== SeriesCapture.transport_taken(5, "wagons", die), "作品马车夺取量复用通规表 · 骰 %d" % die)


static func _test_work_delegates(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string(WORK_PATH)
	expect.call(source.contains("res://scripts/rules/series/capture.gd"), "作品夺取引用通规夺取模块")
	expect.call(source.contains("SeriesCapture.dump_taken"), "作品补给站夺取量调用通规判定")
	expect.call(source.contains("SeriesCapture.transport_taken"), "作品运输队夺取量调用通规判定")
	expect.call(source.contains("SeriesCapture.transport_class"), "作品运输分列调用通规阈值")
	expect.call(source.contains("SeriesCapture.displacement_limit"), "作品转移距离调用通规表注")
	expect.call(source.contains("SpecialCombat.resolve_special_combat"),
		"作品补给站结算经通规 9.14 整体判定")
	expect.call(not source.contains("CAPTURE_PERCENT"), "作品层不再保留第二份夺取表")
	expect.call(not source.contains("\"trucks\": [0, 0, 25, 50, 50, 75]"), "作品层没有卡车行副本")
	expect.call(not source.contains("\"wagons\": [0, 0, 25, 50, 75, 100]"), "作品层没有马车行副本")


static func _test_campaign_adapter(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string(CAMPAIGN_PATH)
	expect.call(not source.contains("tp_003") and not source.contains("tp_004")
		and not source.contains("tp_013") and not source.contains("tp_011"),
		"战役适配器不写死 TTW 运输算子 id")
	expect.call(source.contains("_captured_transport_templates"),
		"落点模板按目录定义推导")
	var series := FileAccess.get_file_as_string(SERIES_PATH)
	expect.call(series.contains("ocs-v43-capture.json") or series.contains("\"capture\""),
		"通规夺取模块从通规表目录取表")