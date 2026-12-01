extends RefCounted

## 条款：§9.7 — 取列口径的通规用例：比值怎么取整、列标怎么比。
## 这套口径原来埋在 `roll_combat` 里，第十二十三批抽成 `odds_value` / `column_index` 后单独钉住。

const CombatOutcome := preload("res://scripts/rules/series/combat_outcome.gd")
const Crt := preload("res://scripts/rules/series/crt.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_odds_value(expect)
	_test_column_index(expect)
	_test_real_table(expect)


static func _test_odds_value(expect: Callable) -> void:
	expect.call(CombatOutcome.odds_value(2.0, 2.0) == 1.0, "等强度取 1:1")
	expect.call(CombatOutcome.odds_value(0.0, 3.0) == 0.0, "攻方为 0 取 0")
	expect.call(CombatOutcome.odds_value(3.0, 0.0) == INF, "守方为 0 取无穷")
	expect.call(CombatOutcome.odds_value(4.0, 2.0) == 2.0, "4:2 归到 2:1")
	expect.call(CombatOutcome.odds_value(2.0, 4.0) == 0.5, "2:4 归到 1:2")
	expect.call(CombatOutcome.odds_value(2.5, 2.0) == 1.0, "2.5:2 归到 1:1（不先各自取整）")
	expect.call(CombatOutcome.odds_value(5.0, 2.0) == 3.0, "5:2 的 2.5 四舍五入进 3:1")
	expect.call(CombatOutcome.odds_value(3.0, 2.0) == 2.0, "3:2 的 1.5 四舍五入进 2:1")
	expect.call(is_equal_approx(CombatOutcome.odds_value(2.0, 5.0), 1.0 / 3.0), "2:5 归到 1:3")


static func _test_column_index(expect: Callable) -> void:
	var table := {"terrainColumns": {"Open": ["1:2", "1:1", "1.5:1", "2:1"]}}
	expect.call(CombatOutcome.column_index(table, "Open", 1.0, 1.0) == 1, "1:1 落在 1:1 列")
	expect.call(CombatOutcome.column_index(table, "Open", 1.0, 2.0) == 0, "1:2 落在最左列")
	expect.call(CombatOutcome.column_index(table, "Open", 4.0, 2.0) == 3, "2:1 落在最右列")
	expect.call(CombatOutcome.column_index(table, "Open", 6.0, 4.0) == 3, "6:4 的 1.5 进位后越过 1.5:1 列")
	expect.call(CombatOutcome.column_index(table, "Open", 3.0, 2.0) == 3, "3:2 进位后落 2:1 列")
	expect.call(CombatOutcome.column_index(table, "Bogus", 2.0, 1.0) == 0, "没有该地形时退回第 0 列")


static func _test_real_table(expect: Callable) -> void:
	var loaded: Dictionary = Crt.load_table("")
	expect.call(loaded.ok, "印刷 CRT 可读")
	if not loaded.ok:
		return
	var table: Dictionary = loaded.value
	var columns: Array = table.get("terrainColumns", {}).get("Open", [])
	expect.call(columns.size() > 0, "Open 地形有列标")
	var index := CombatOutcome.column_index(table, "Open", 6.0, 2.0)
	expect.call(index >= 0 and index < columns.size(), "取列落在列标范围内")
	expect.call(str(columns[index]) == "3:1", "6:2 归到 3:1 列")
