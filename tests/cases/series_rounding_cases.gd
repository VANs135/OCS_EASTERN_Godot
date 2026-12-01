extends RefCounted

## 条款：§4.1–§4.3 取整与累计、§4.4/§4.4a 可攻击单位。
## 用例校验数值口径本身；取整"在什么时候发生"仍由各判定模块按自己的条文决定。

const SeriesRounding := preload("res://scripts/rules/series/rounding.gd")
const SeriesModes := preload("res://scripts/rules/series/modes.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

const ROUNDING_PATH := "res://scripts/rules/series/rounding.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_round_half_up(expect)
	_test_ratio(expect)
	_test_accumulate(expect)
	_test_attackable(expect)


static func _test_registration(expect: Callable) -> void:
	expect.call(SeriesRules.RULES.has("numbers.rounding"), "numbers.rounding 已是 L1 能力点")
	expect.call(str(SeriesRules.RULES["numbers.rounding"].get("source", "")).contains("§4.1"),
		"取整模块指向 §4.1")
	expect.call(FileAccess.get_file_as_string(ROUNDING_PATH).contains("§4.2"),
		"取整模块注明 §4.2 小数条文")
	expect.call(FileAccess.get_file_as_string(ROUNDING_PATH).contains("§4.3"),
		"取整模块注明 §4.3 效果累计条文")


static func _test_round_half_up(expect: Callable) -> void:
	expect.call(SeriesRounding.round_half_up(2.5) == 3, "2.5 进位为 3")
	expect.call(SeriesRounding.round_half_up(2.49) == 2, "2.49 向下为 2")
	expect.call(SeriesRounding.round_half_up(4.875) == 5, "4.875 进位为 5")
	expect.call(SeriesRounding.round_half_up(1.5) == 2, "1.5 进位为 2")
	expect.call(SeriesRounding.round_half_up(7.0) == 7, "整数原样返回")
	expect.call(SeriesRounding.is_half(2.5), "2.5 正好落在半格")
	expect.call(not SeriesRounding.is_half(2.25), "2.25 不在半格")
	expect.call(SeriesRounding.is_half(0.5), "0.5 也算半格")


static func _test_ratio(expect: Callable) -> void:
	expect.call(SeriesRounding.ratio(15.0, 6.0) == 3.0, "15:6 取整为 3:1")
	expect.call(SeriesRounding.ratio(9.75, 2.0) == 5.0, "9.75:2 取整为 5:1")
	expect.call(SeriesRounding.ratio(1.0, 1.0) == 1.0, "1:1 保持 1:1")
	expect.call(SeriesRounding.ratio(6.0, 4.0) == 2.0, "6:4 的 1.5 取整为 2")
	expect.call(SeriesRounding.ratio(1.0, 0.0) == INF, "守方为零时比值无穷")
	expect.call(SeriesRounding.ratio(0.0, 5.0) == 0.0, "攻方为零时比值为零")
	expect.call(SeriesRounding.ratio(1.0, 2.0) == 0.5, "1:2 取倒数为 0.5")
	expect.call(is_equal_approx(SeriesRounding.ratio(1.0, 3.0), 1.0 / 3.0), "1:3 取倒数为三分之一")
	expect.call(SeriesRounding.ratio(4.0, 6.0) == 0.5, "4:6 取倒数为 0.5")
	expect.call(SeriesRounding.mp_limit_keeps_fraction(1.5) == 1.5, "移动力上限不取整")
	expect.call(SeriesRounding.sum_then_round([1.5, 1.5, 2.25]) == 5, "轰炸值先合并 5.25 再取整为 5")
	expect.call(SeriesRounding.sum_then_round([0.5, 0.5]) == 1, "两个 1/2T 合并为 1T")


static func _test_accumulate(expect: Callable) -> void:
	expect.call(SeriesRounding.accumulate(8.0, [0.5, 0.5]) == 2.0, "两次减半累计为四分之一")
	expect.call(SeriesRounding.accumulate_rounded(8.0, [0.5, 0.5]) == 2, "四分之一取整为 2")
	expect.call(SeriesRounding.accumulate_rounded(3.0, [0.5, 0.5]) == 1, "0.75 进位为 1")
	expect.call(SeriesRounding.accumulate(5.0, []) == 5.0, "没有修正时原值返回")
	expect.call(SeriesRounding.accumulate(5.0, [2.0, 1.5]) == 15.0, "修正可累乘放大")


static func _test_attackable(expect: Callable) -> void:
	expect.call(SeriesModes.attackable(true, false, "combat"), "战斗模式的可攻击单位")
	expect.call(SeriesModes.attackable(true, false, "move"), "移动模式的可攻击单位")
	expect.call(not SeriesModes.attackable(true, true, "combat"), "括号战斗值不是可攻击单位")
	expect.call(not SeriesModes.attackable(false, false, "combat"), "没有印刷战斗值不是可攻击单位")
	expect.call(not SeriesModes.attackable(true, false, "strategy"), "战略模式不是可攻击单位")
	expect.call(not SeriesModes.attackable(true, false, "reserve"), "预备模式不是可攻击单位")
