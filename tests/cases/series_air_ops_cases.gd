extends RefCounted

## 条款：§14.1a–d/f/g、§14.11（飞机与基地转移）、§14.2b/§14.3d、§14.5、§14.6。

const Aircraft := preload("res://scripts/rules/series/aircraft.gd")
const AirIntercept := preload("res://scripts/rules/series/air_interception.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_aircraft(expect)
	_test_return(expect)
	_test_phases_and_transfer(expect)
	_test_interception(expect)
	_test_sweep(expect)


static func _test_registration(expect: Callable) -> void:
	expect.call(SeriesRules.RULES.has("air.aircraft"), "air.aircraft 已登记")
	expect.call(SeriesRules.RULES.has("air.interception"), "air.interception 已登记")
	expect.call(str(SeriesRules.RULES["air.interception"].get("source", "")).contains("§14.5"),
		"拦截能力点指向 §14.5")


static func _test_aircraft(expect: Callable) -> void:
	expect.call(Aircraft.steps_per_aircraft() == 2, "每个飞机算子两点军力")
	expect.call(not Aircraft.destroyed_at_steps(1), "只剩一点不摧毁")
	expect.call(Aircraft.destroyed_at_steps(0), "损失第二点即摧毁")
	expect.call(Aircraft.active_persists_indefinitely(), "激活可无限期保持")
	expect.call(Aircraft.can_do_mission(true), "激活机可执行任务")
	expect.call(not Aircraft.can_do_mission(false), "非激活机不能执行任务")
	expect.call(Aircraft.refit_is_only_supply_cost(), "整备是飞机唯一耗补给的环节")
	expect.call(Aircraft.weather_may_ban_flight(), "天气可以禁飞行")
	expect.call(Aircraft.weather_never_blocks_active_or_refit(), "禁飞行时仍可保持激活与整备")


static func _test_return(expect: Callable) -> void:
	expect.call(Aircraft.return_inactive_after_mission(), "执行任务后返基地即非激活")
	expect.call(not Aircraft.keeps_active_after("barrage"), "轰炸后必定非激活")
	expect.call(Aircraft.keeps_active_after("interception", true), "拦截获胜保持激活")
	expect.call(not Aircraft.keeps_active_after("interception", false), "拦截失败变非激活")
	expect.call(Aircraft.keeps_active_after("base-transfer", false, true), "正常航程内转场的战斗机保持激活")
	expect.call(not Aircraft.keeps_active_after("base-transfer", false, false), "超出正常航程转场即非激活")
	expect.call(Aircraft.returns_to_same_hex_base(), "基地格内空战返航必须回该基地")


static func _test_phases_and_transfer(expect: Callable) -> void:
	expect.call(Aircraft.mission_phase_ok("movement"), "移动阶段可飞行")
	expect.call(Aircraft.mission_phase_ok("exploitation"), "进击阶段可飞行")
	expect.call(Aircraft.mission_phase_ok("reaction"), "反应阶段可飞行")
	expect.call(not Aircraft.mission_phase_ok("combat"), "战斗阶段不飞行")
	expect.call(Aircraft.mission_phases().size() == 3, "飞行阶段共三个")
	expect.call(Aircraft.transfer_range(10) == 20, "转场距离为两倍印刷航程")
	expect.call(Aircraft.transfer_range_ok(20, 10), "二十格在两倍航程内")
	expect.call(not Aircraft.transfer_range_ok(21, 10), "二十一格超出转场距离")
	expect.call(Aircraft.transfer_keeps_active(true, true), "战斗机正常航程内转场保持激活")
	expect.call(not Aircraft.transfer_keeps_active(false, true), "轰炸机转场不保持激活")
	expect.call(not Aircraft.transfer_keeps_active(true, false), "超出正常航程不保持激活")


static func _test_interception(expect: Callable) -> void:
	expect.call(AirIntercept.interceptable("barrage", true), "巡逻区内的轰炸可被拦截")
	expect.call(not AirIntercept.interceptable("barrage", false), "巡逻区外不能拦截")
	expect.call(not AirIntercept.interceptable("interception", true), "不受防空影响的任务不可被拦截")
	expect.call(not AirIntercept.interceptable("fighter-sweep", true), "战机扫荡不可被拦截")
	expect.call(AirIntercept.may_intercept_again(false), "未被拦截过时可以拦")
	expect.call(not AirIntercept.may_intercept_again(true), "一个任务只能被拦截一次")
	expect.call(AirIntercept.interceptor_count() == 1, "拦截由单独一架战斗机执行")
	expect.call(AirIntercept.interception_never_banned(), "拦截不受天气与阶段限制")
	expect.call(AirIntercept.interceptor_keeps_active(true), "拦截获胜保持激活")
	expect.call(not AirIntercept.interceptor_keeps_active(false), "拦截失败回基地非激活")
	expect.call(not AirIntercept.interceptor_counts_as_mission(), "拦截不算执行过任务")
	expect.call(AirIntercept.voluntary_return_ok(1), "留一架应战即可让其余返航")
	expect.call(not AirIntercept.voluntary_return_ok(0), "不能全部返航")


static func _test_sweep(expect: Callable) -> void:
	expect.call(AirIntercept.sweep_segment() == "movement", "战机扫荡在移动环节")
	expect.call(AirIntercept.sweep_target_ok(2), "有激活敌机即可扫荡")
	expect.call(not AirIntercept.sweep_target_ok(0), "无激活敌机不能扫荡")
	expect.call(AirIntercept.sweep_hex_reusable(), "同格可被任意次扫荡")
	expect.call(AirIntercept.sweep_returns_inactive(), "扫荡机无论胜负都返航非激活")
	expect.call(AirIntercept.sweep_aircraft_per_mission() == 1, "每次扫荡一架即可")
