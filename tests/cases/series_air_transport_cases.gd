extends RefCounted

## 条款：§14.9a–f 空运。用例只校验通规判定；装载与卸载的状态机留在作品层。

const SeriesAirTransport := preload("res://scripts/rules/series/air_transport.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

const AIR_TRANSPORT_PATH := "res://scripts/rules/series/air_transport.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_modes(expect)
	_test_capacity(expect)
	_test_cargo_and_mp(expect)
	_test_unload_limit(expect)


static func _test_registration(expect: Callable) -> void:
	expect.call(SeriesRules.RULES.has("air.transport"), "air.transport 已是 L1 能力点")
	expect.call(str(SeriesRules.RULES["air.transport"].get("source", "")).contains("§14.9"),
		"air.transport 指向 §14.9")
	expect.call(FileAccess.get_file_as_string(AIR_TRANSPORT_PATH).contains("§14.9e"),
		"空运模块注明 §14.9e 三档航程条文")
	expect.call(FileAccess.get_file_as_string(AIR_TRANSPORT_PATH).contains("§14.9f"),
		"空运模块注明 §14.9f 卸载限额条文")


static func _test_modes(expect: Callable) -> void:
	expect.call(SeriesAirTransport.mode_limits("normal") == {"range": 1.0, "capacity": 1, "stay": false},
		"normal 一倍距离一倍容量并返航")
	expect.call(SeriesAirTransport.mode_limits("extended") == {"range": 2.0, "capacity": 1, "stay": true},
		"extended 两倍距离且留在目的地")
	expect.call(SeriesAirTransport.mode_limits("double-capacity") == {"range": 0.5, "capacity": 2, "stay": false},
		"double-capacity 半距离翻倍容量")
	expect.call(SeriesAirTransport.mode_limits("fast").is_empty(), "未知模式没有参数")
	expect.call(SeriesAirTransport.normalize_mode("normal") == "normal", "模式名归一化")
	expect.call(SeriesAirTransport.normalize_mode("fast") == "", "未知模式归一化为空")
	expect.call(SeriesAirTransport.max_task_distance("extended", 10) == 20, "两倍距离：航程 10 可飞 20 格")
	expect.call(SeriesAirTransport.max_task_distance("normal", 10) == 10, "一倍距离：航程 10 可飞 10 格")
	expect.call(SeriesAirTransport.max_task_distance("double-capacity", 10) == 5, "半距离：航程 10 只飞 5 格")
	expect.call(SeriesAirTransport.max_task_distance("fast", 10) == -1, "未知模式距离无解")
	expect.call(SeriesAirTransport.distance_ok("extended", 20, 10), "20 格正好在两倍距离边界")
	expect.call(not SeriesAirTransport.distance_ok("extended", 21, 10), "21 格超出两倍距离")
	expect.call(SeriesAirTransport.distance_ok("double-capacity", 5, 10), "5 格正好在半距离边界")
	expect.call(not SeriesAirTransport.distance_ok("double-capacity", 6, 10), "6 格超出半距离")
	expect.call(SeriesAirTransport.stays_at_destination("extended"), "extended 在目的地变非激活")
	expect.call(not SeriesAirTransport.stays_at_destination("normal"), "normal 任务后返航")


static func _test_capacity(expect: Callable) -> void:
	expect.call(SeriesAirTransport.capacity_multiplier("double-capacity") == 2, "半距离模式容量翻倍")
	expect.call(SeriesAirTransport.capacity_multiplier("normal") == 1, "正常模式容量一倍")
	expect.call(SeriesAirTransport.capacity_multiplier("extended") == 1, "两倍距离模式容量一倍")
	expect.call(SeriesAirTransport.capacity_multiplier("fast") == 0, "未知模式没有容量")
	expect.call(SeriesAirTransport.capacity_sum([1, 1]) == 2, "两架 1/2T 加总为 1T")
	expect.call(SeriesAirTransport.capacity_sum([1, 2]) == 3, "1/2T 与 1T 加总为 1.5T")
	expect.call(not SeriesAirTransport.half_capacity_rounds_up(false), "1/2T 不能自行取整成 1T")
	expect.call(SeriesAirTransport.half_capacity_rounds_up(true), "两架 1/2T 合并才凑出 1T")


static func _test_cargo_and_mp(expect: Callable) -> void:
	expect.call(SeriesAirTransport.cargo_ok(true, false, -1), "补给点数不需要移动面")
	expect.call(SeriesAirTransport.cargo_ok(false, true, 10), "移动面 MA 10 可空运")
	expect.call(not SeriesAirTransport.cargo_ok(false, true, 11), "移动面 MA 11 不能空运")
	expect.call(not SeriesAirTransport.cargo_ok(false, false, 10), "未处于移动面不能空运")
	expect.call(SeriesAirTransport.airlifted_mp_allowance(10, "movement") == 5.0, "移动阶段可花一半 MA")
	expect.call(SeriesAirTransport.airlifted_mp_allowance(10, "reaction") == 2.5, "反应阶段再折半即 1/4 MA")
	expect.call(SeriesAirTransport.airlifted_mp_allowance(7, "movement") == 3.5, "7MA 一半为 3.5MP，4.2 不取整")
	expect.call(SeriesAirTransport.airlifted_mp_allowance(7, "reaction") == 1.75, "7MA 反应阶段为 1.75MP")


static func _test_unload_limit(expect: Callable) -> void:
	expect.call(SeriesAirTransport.unload_capacity(3) == 6, "三级基地每环节卸 6T")
	expect.call(SeriesAirTransport.unload_capacity(1) == 2, "一级基地每环节卸 2T")
	expect.call(SeriesAirTransport.over_capacity_allowed(2, 2), "留场容量够就允许超额卸载")
	expect.call(not SeriesAirTransport.over_capacity_allowed(2, 1), "留场容量不够不许超额")
	expect.call(not SeriesAirTransport.over_capacity_allowed(0, 2), "没有超出部分不算超额")
