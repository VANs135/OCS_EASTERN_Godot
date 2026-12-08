extends RefCounted

## 剧本可选方面军编成边界钩子。只有剧本目录下存在 `front_bounds.gd` 时启用；
## 当前仅 07 胡贝口袋有“每方面军 8 个多单位编成、必须留在本界内”的专规。
## 其他剧本没有该文件，所有入口原样放行。

const RESULT := preload("res://scripts/core/result.gd")

static var _cache := {}


static func rules(data: Dictionary) -> RefCounted:
	var scenario: Variant = data.get("view", {}).get("scenario", {})
	if not scenario is Dictionary:
		return null
	var scenario_id := str((scenario as Dictionary).get("id", ""))
	if scenario_id == "":
		return null
	if _cache.has(scenario_id):
		return _cache[scenario_id]
	var path := "res://works/third-winter/scenarios/%s/front_bounds.gd" % scenario_id
	if not ResourceLoader.exists(path):
		return null
	var script: Variant = load(path)
	if script == null:
		push_error("方面军边界脚本加载失败：%s" % path)
		return null
	_cache[scenario_id] = script
	return script


static func movement_error(state: Dictionary, data: Dictionary, unit: Dictionary, to: String) -> String:
	var script := rules(data)
	if script == null:
		return ""
	return str(script.call("movement_error", state, data, unit, to))


static func validate(state: Dictionary, data: Dictionary) -> Dictionary:
	var script := rules(data)
	if script == null:
		return RESULT.success({})
	return script.call("validate", state, data)


## 剧本若要求“必须先划方面军边界”，返回提示文本；未要求返回空串。
static func boundary_required(state: Dictionary, data: Dictionary) -> String:
	var script := rules(data)
	if script == null or not script.has_method("boundary_required"):
		return ""
	return str(script.call("boundary_required", state, data))


## 边界落定后的编成位置收口；剧本没有该钩子时返回空串。
static func boundary_error(state: Dictionary, data: Dictionary) -> String:
	var script := rules(data)
	if script == null or not script.has_method("boundary_error"):
		return ""
	return str(script.call("boundary_error", state, data))
