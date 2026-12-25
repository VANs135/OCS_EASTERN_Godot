extends RefCounted

## 东线家族专规 UI（L2）契约：模块注册表、启停判断、投影校验与结构化动作构造。
## 本文件不读取任何作品状态，不判断规则，不引用作品层或会话外壳。

const MODULE_ORDER := [
	"front_posture", "fortification", "replacement", "rail", "logistics",
	"offmap_air", "weather_victory", "crossing", "reserve_box", "airdrop",
	"conditional_arrivals",
]

## 每个模块在 enabled=true 时必须提供的投影字段及类型。
const MODULE_SPECS := {
	"front_posture": {"fields": {"fronts": TYPE_ARRAY}},
	"fortification": {"fields": {"levels": TYPE_DICTIONARY}},
	"replacement": {"fields": {"window": TYPE_DICTIONARY}},
	"rail": {"fields": {"capacity": TYPE_DICTIONARY}},
	"logistics": {"fields": {"counters": TYPE_ARRAY}},
	"offmap_air": {"fields": {"boxes": TYPE_ARRAY}},
	"weather_victory": {"fields": {"weather": TYPE_DICTIONARY}},
	"crossing": {"fields": {"entries": TYPE_ARRAY}},
	"reserve_box": {"fields": {"boxes": TYPE_ARRAY}},
	"airdrop": {"fields": {"plans": TYPE_ARRAY}},
	"conditional_arrivals": {"fields": {"rows": TYPE_ARRAY}},
}

const COMMON_REQUIRED := {
	"date": TYPE_STRING, "turn": TYPE_INT, "phase": TYPE_STRING, "actor": TYPE_STRING,
	"footer": TYPE_DICTIONARY, "hex": TYPE_DICTIONARY, "stacks": TYPE_ARRAY,
}


static func module_ids() -> Array:
	return MODULE_ORDER.duplicate()


static func has_module(module_id: String) -> bool:
	return MODULE_SPECS.has(module_id)


static func required_fields(module_id: String) -> Dictionary:
	if not MODULE_SPECS.has(module_id):
		return {}
	return (MODULE_SPECS[module_id]["fields"] as Dictionary).duplicate()


## profile.modules 中显式 enabled=true 才算启用；未声明、非字典或非布尔值都按关闭处理。
static func profile_enabled(profile: Dictionary, module_id: String) -> bool:
	if not MODULE_SPECS.has(module_id):
		return false
	var modules: Variant = profile.get("modules", {})
	if not modules is Dictionary:
		return false
	var entry: Variant = (modules as Dictionary).get(module_id, {})
	if not entry is Dictionary:
		return false
	return (entry as Dictionary).get("enabled", false) == true


static func validate_profile(profile: Dictionary) -> Dictionary:
	var errors: Array = []
	var modules: Variant = profile.get("modules", {})
	if not modules is Dictionary:
		errors.append("profile.modules 必须是字典")
		return {"ok": false, "errors": errors}
	for module_id: Variant in (modules as Dictionary).keys():
		if not module_id is String or not MODULE_SPECS.has(module_id):
			errors.append("未知模块：%s" % str(module_id))
			continue
		var entry: Variant = (modules as Dictionary)[module_id]
		if not entry is Dictionary:
			errors.append("%s 配置必须是字典" % module_id)
			continue
		if not (entry as Dictionary).has("enabled"):
			errors.append("%s 缺少 enabled" % module_id)
			continue
		if not (entry as Dictionary)["enabled"] is bool:
			errors.append("%s.enabled 必须是布尔值" % module_id)
	return {"ok": errors.is_empty(), "errors": errors}


static func module_enabled(view: Dictionary, module_id: String) -> bool:
	if not MODULE_SPECS.has(module_id):
		return false
	var modules: Variant = view.get("modules", {})
	if not modules is Dictionary:
		return false
	var entry: Variant = (modules as Dictionary).get(module_id, {})
	if not entry is Dictionary:
		return false
	return (entry as Dictionary).get("enabled", false) == true


## 返回禁用模块的空模型；启用模块返回原字典引用，供 UI 只读绘制。
static func module_model(view: Dictionary, module_id: String) -> Dictionary:
	if not module_enabled(view, module_id):
		return {}
	var modules: Variant = view.get("modules", {})
	return (modules as Dictionary)[module_id] as Dictionary


static func validate_view(view: Dictionary) -> Dictionary:
	var errors: Array = []
	var common: Variant = view.get("common", {})
	if not common is Dictionary:
		errors.append("view.common 必须是字典")
	else:
		for key: String in COMMON_REQUIRED.keys():
			if not (common as Dictionary).has(key):
				errors.append("view.common 缺少 %s" % key)
			elif typeof((common as Dictionary)[key]) != COMMON_REQUIRED[key]:
				errors.append("view.common.%s 类型不符" % key)
	var modules: Variant = view.get("modules", {})
	if not modules is Dictionary:
		errors.append("view.modules 必须是字典")
		return {"ok": false, "errors": errors}
	for module_id: Variant in (modules as Dictionary).keys():
		if not module_id is String or not MODULE_SPECS.has(module_id):
			errors.append("未知模块：%s" % str(module_id))
			continue
		var entry: Variant = (modules as Dictionary)[module_id]
		if not entry is Dictionary:
			errors.append("%s 投影必须是字典" % module_id)
			continue
		if not (entry as Dictionary).has("enabled"):
			errors.append("%s 投影缺少 enabled" % module_id)
			continue
		if not (entry as Dictionary)["enabled"] is bool:
			errors.append("%s.enabled 必须是布尔值" % module_id)
			continue
		if not (entry as Dictionary)["enabled"]:
			continue
		var fields: Dictionary = MODULE_SPECS[module_id]["fields"]
		for field: String in fields.keys():
			if not (entry as Dictionary).has(field):
				errors.append("%s 缺少 %s" % [module_id, field])
			elif typeof((entry as Dictionary)[field]) != fields[field]:
				errors.append("%s.%s 类型不符" % [module_id, field])
	return {"ok": errors.is_empty(), "errors": errors}


## 共享模块回传给作品会话的结构化动作。payload 深拷贝，调用方后续修改不影响命令。
static func action(action_type: String, payload: Dictionary = {}) -> Dictionary:
	if action_type.strip_edges() == "":
		return {}
	var command: Dictionary = payload.duplicate(true)
	command["type"] = action_type
	return command