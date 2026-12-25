extends RefCounted

## L2 东线家族专规 UI 契约夹具：不加载任何作品数据、运行时或会话外壳。
## 证明模块注册、启停判断、投影校验和动作构造可脱离作品独立使用。

const Contract := preload("res://scripts/view/series_l2_ui/series_l2_contract.gd")
const CONTRACT_PATH := "res://scripts/view/series_l2_ui/series_l2_contract.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	_registry(expect, compare)
	_profile(expect, compare)
	_view_contract(expect, compare)
	_actions(expect, compare)
	_shared_boundary(expect)


static func _registry(expect: Callable, compare: Callable) -> void:
	var ids: Array = Contract.module_ids()
	compare.call(ids.size(), 11, "L2 模块数")
	compare.call(ids, [
		"front_posture", "fortification", "replacement", "rail", "logistics",
		"offmap_air", "weather_victory", "crossing", "reserve_box", "airdrop",
		"conditional_arrivals",
	], "L2 模块顺序")
	for module_id: String in ids:
		expect.call(Contract.has_module(module_id), "已注册模块 " + module_id)
		expect.call(not Contract.required_fields(module_id).is_empty(), "模块有必填字段 " + module_id)
	expect.call(not Contract.has_module("unknown"), "未注册模块被拒绝")
	expect.call(Contract.required_fields("unknown").is_empty(), "未知模块无必填字段")


static func _profile(expect: Callable, compare: Callable) -> void:
	var valid := {"modules": {"front_posture": {"enabled": true, "hasBoundary": true},
		"fortification": {"enabled": false}}}
	var checked: Dictionary = Contract.validate_profile(valid)
	expect.call(checked.ok, "合法 profile 通过")
	compare.call((checked.errors as Array).size(), 0, "合法 profile 无错误")
	expect.call(Contract.profile_enabled(valid, "front_posture"), "显式启用的模块打开")
	expect.call(not Contract.profile_enabled(valid, "fortification"), "显式关闭的模块关闭")
	expect.call(not Contract.profile_enabled(valid, "rail"), "未声明模块默认关闭")
	expect.call(not Contract.profile_enabled({"modules": {"front_posture": true}}, "front_posture"),
		"非字典模块配置按关闭处理")
	expect.call(not Contract.profile_enabled({"modules": []}, "front_posture"),
		"非字典 modules 按关闭处理")
	var unknown: Dictionary = Contract.validate_profile({"modules": {"bogus": {"enabled": true}}})
	expect.call(not unknown.ok, "未知模块配置拒绝")
	expect.call(str((unknown.errors as Array)[0]).contains("未知模块"), "未知模块错误说明")
	var missing: Dictionary = Contract.validate_profile({"modules": {"rail": {}}})
	expect.call(not missing.ok and str((missing.errors as Array)[0]).contains("enabled"),
		"模块配置缺 enabled 拒绝")
	var wrong_type: Dictionary = Contract.validate_profile({"modules": {"rail": {"enabled": "yes"}}})
	expect.call(not wrong_type.ok and str((wrong_type.errors as Array)[0]).contains("布尔"),
		"模块 enabled 非布尔拒绝")
	var bad_modules: Dictionary = Contract.validate_profile({"modules": []})
	expect.call(not bad_modules.ok, "profile.modules 非字典拒绝")


static func _view_contract(expect: Callable, compare: Callable) -> void:
	var view := _view()
	var checked: Dictionary = Contract.validate_view(view)
	expect.call(checked.ok, "合法 UiView 通过")
	compare.call((checked.errors as Array).size(), 0, "合法 UiView 无错误")
	expect.call(Contract.module_enabled(view, "front_posture"), "启用模块可见")
	expect.call(not Contract.module_enabled(view, "fortification"), "关闭模块不可见")
	compare.call(Contract.module_model(view, "fortification"), {}, "关闭模块返回空模型")
	expect.call(Contract.module_model(view, "front_posture") == view.modules.front_posture,
		"启用模块返回原投影")
	var missing_fronts := _view()
	missing_fronts.modules.front_posture.erase("fronts")
	var missing_err: Dictionary = Contract.validate_view(missing_fronts)
	expect.call(not missing_err.ok and str((missing_err.errors as Array)[0]).contains("fronts"),
		"启用模块缺字段拒绝")
	var wrong_fronts := _view()
	wrong_fronts.modules.front_posture["fronts"] = {}
	var type_err: Dictionary = Contract.validate_view(wrong_fronts)
	expect.call(not type_err.ok and str((type_err.errors as Array)[0]).contains("类型不符"),
		"启用模块字段类型不符拒绝")
	var disabled_missing := _view()
	disabled_missing.modules["fortification"] = {"enabled": false}
	expect.call(Contract.validate_view(disabled_missing).ok, "关闭模块不要求专有字段")
	var bad_common := _view()
	bad_common.common.erase("stacks")
	var common_err: Dictionary = Contract.validate_view(bad_common)
	expect.call(not common_err.ok and str((common_err.errors as Array)[0]).contains("stacks"),
		"公共段缺字段拒绝")
	var bad_common_type := _view()
	bad_common_type.common["turn"] = "1"
	expect.call(not Contract.validate_view(bad_common_type).ok, "公共段字段类型不符拒绝")
	var unknown_module := _view()
	unknown_module.modules["bogus"] = {"enabled": true}
	expect.call(not Contract.validate_view(unknown_module).ok, "UiView 未知模块拒绝")
	var wrong_enabled := _view()
	wrong_enabled.modules.front_posture["enabled"] = 1
	expect.call(not Contract.validate_view(wrong_enabled).ok, "UiView enabled 非布尔拒绝")


static func _actions(expect: Callable, compare: Callable) -> void:
	var payload := {"frontId": "f1", "posture": "offensive", "payment": {"sources": ["sp-1"]}}
	var command: Dictionary = Contract.action("front-posture-set", payload)
	compare.call(command.type, "front-posture-set", "动作写入类型")
	compare.call(command.frontId, "f1", "动作保留字段")
	payload["frontId"] = "changed"
	(payload.payment.sources as Array).append("sp-2")
	compare.call(command.frontId, "f1", "动作不共享顶层引用")
	compare.call(command.payment.sources, ["sp-1"], "动作深拷贝嵌套容器")
	compare.call(Contract.action("   ", {"x": 1}), {}, "空动作类型返回空字典")


static func _shared_boundary(expect: Callable) -> void:
	var text := FileAccess.get_file_as_string(CONTRACT_PATH)
	expect.call(text != "", "L2 契约文件存在")
	expect.call(not text.contains("res://works/"), "L2 契约不引用作品层")
	expect.call(not text.contains("scripts/session"), "L2 契约不引用会话外壳")
	expect.call(not text.contains("第三冬") and not text.contains("克里米亚"), "L2 契约不写作品名")
	expect.call(text.contains("validate_view") and text.contains("action("), "L2 契约暴露校验与动作构造")


static func _view() -> Dictionary:
	return {
		"common": {
			"date": "", "turn": 1, "phase": "movement", "actor": "a",
			"footer": {}, "hex": {}, "stacks": [],
		},
		"modules": {
			"front_posture": {"enabled": true, "fronts": []},
			"fortification": {"enabled": false},
		},
	}