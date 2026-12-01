extends RefCounted

## 条款：§15.0a–d 空军基地、§15.1 整备、§15.2 简易机场。
## 用例只校验通规数值与资格；哪座基地在哪个格、库存扣减留在作品层。

const SeriesAirbase := preload("res://scripts/rules/series/airbase.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

const AIRBASE_PATH := "res://scripts/rules/series/airbase.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_stacking_and_unload(expect)
	_test_refit(expect)
	_test_defense_and_place(expect)
	_test_reduce_and_upgrade(expect)


static func _test_registration(expect: Callable) -> void:
	expect.call(SeriesRules.RULES.has("airbase.base"), "airbase.base 已是 L1 能力点")
	expect.call(str(SeriesRules.RULES["airbase.base"].get("source", "")).contains("§15.0"),
		"airbase.base 指向 §15.0")
	expect.call(FileAccess.get_file_as_string(AIRBASE_PATH).contains("§15.1"),
		"基地模块注明 §15.1 整备条文")
	expect.call(FileAccess.get_file_as_string(AIRBASE_PATH).contains("§15.2"),
		"基地模块注明 §15.2 简易机场条文")


static func _test_stacking_and_unload(expect: Callable) -> void:
	expect.call(SeriesAirbase.active_capacity(3) == 7, "三级基地可激活七架")
	expect.call(SeriesAirbase.active_stack_limit(3) == 7, "三级基地激活堆叠上限七架")
	expect.call(SeriesAirbase.active_stack_limit(3, true) == 4, "简易机场激活堆叠固定四架")
	expect.call(SeriesAirbase.unload_capacity(3) == 6, "三级基地每环节卸 6T")
	expect.call(SeriesAirbase.unload_capacity(1) == 2, "一级基地每环节卸 2T")
	expect.call(SeriesAirbase.airstrip_unload_capacity() == 2, "简易机场每环节卸 2T")


static func _test_refit(expect: Callable) -> void:
	expect.call(SeriesAirbase.refit_capacity(3) == 6, "三级基地可整备六架")
	expect.call(SeriesAirbase.refit_capacity(1) == 2, "一级基地可整备两架")
	expect.call(SeriesAirbase.refit_capacity(3, true) == 1, "简易机场每阶段只整备一架")
	expect.call(SeriesAirbase.refit_cost() == 1, "整备费用固定 1T")
	expect.call(SeriesAirbase.refit_once_per_phase(false), "本阶段还没整备时可以整备")
	expect.call(not SeriesAirbase.refit_once_per_phase(true), "同一阶段不能重复整备")
	expect.call(SeriesAirbase.refit_zoc_ok(false), "无敌方 ZOC 时可以整备")
	expect.call(not SeriesAirbase.refit_zoc_ok(true), "未抵消敌方 ZOC 内不能整备")
	expect.call(SeriesAirbase.weather_allows_refit(), "天气从不禁止整备")
	expect.call(SeriesAirbase.weather_allows_active(), "天气不妨碍飞机保持激活")


static func _test_defense_and_place(expect: Callable) -> void:
	expect.call(SeriesAirbase.flak_value(3) == 3, "三级基地防空值三点")
	expect.call(SeriesAirbase.flak_value(3, true) == 0, "简易机场不提供防空值")
	expect.call(SeriesAirbase.may_place_here(0), "空格可以放基地")
	expect.call(not SeriesAirbase.may_place_here(1), "一格只能放一个基地")
	expect.call(not SeriesAirbase.needs_trace_supply(), "空军基地从不需要追溯补给")
	expect.call(not SeriesAirbase.takes_attrition(), "空军基地不承受损耗")


static func _test_reduce_and_upgrade(expect: Callable) -> void:
	expect.call(SeriesAirbase.can_reduce(2), "二级基地可以缩减")
	expect.call(not SeriesAirbase.can_reduce(1), "一级基地不能再缩")
	expect.call(not SeriesAirbase.can_reduce(3, true), "简易机场不能缩减")
	expect.call(SeriesAirbase.can_upgrade(2), "二级基地可以升到三级")
	expect.call(not SeriesAirbase.can_upgrade(3), "三级基地无法再升")
	expect.call(SeriesAirbase.can_upgrade(0, true), "简易机场可以升为一级基地")
