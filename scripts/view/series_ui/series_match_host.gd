extends RefCounted

## 通规集对局宿主接口（共享 UI 侧）：只定义契约、点击消费与浮窗定位，不持有权威状态。
## 宿主要通过字典注入只读模型、合法候选、格心换算、算子工厂与会话回调；
## 本文件不引用作品层、剧本号、会话外壳，也不修改传入的模型或回调数据。

const PROVIDERS := {
	"model": true,
	"candidates": true,
	"hexCenter": true,
	"unitFactory": true,
	"submit": true,
	"cancel": true,
	"reject": true,
	"select": false,
	"close": false,
	"undo": false,
}

const OUTCOMES := ["select", "cancel", "close", "undo", "submit", "reject"]

## 浮窗种类到落点策略：战斗靠左，增援整栏靠右，其余普通任务靠右浮窗。
const PLACEMENT_RULES := {
	"combat": {"side": "left", "mode": "float", "full": false},
	"move": {"side": "left", "mode": "float", "full": false},
	"unit": {"side": "left", "mode": "float", "full": false},
	"reinforcement": {"side": "right", "mode": "sheet", "full": true},
	"arrival": {"side": "right", "mode": "sheet", "full": true},
	"default": {"side": "right", "mode": "float", "full": false},
}

var _providers: Dictionary = {}
var _click_window: Dictionary = {"open": false, "kind": "", "mandatory": false}
var _click_consumed: bool = false


func configure(providers: Dictionary) -> Dictionary:
	_providers = {}
	var missing: Array = []
	for key: String in PROVIDERS:
		var required := bool(PROVIDERS[key])
		var value: Variant = providers.get(key, null)
		if value is Callable and (value as Callable).is_valid():
			_providers[key] = value
		elif value is Object and value != null:
			_providers[key] = value
		elif value != null and key in ["model", "candidates"]:
			_providers[key] = value
		elif required:
			missing.append(key)
	return {"ok": missing.is_empty(), "missing": missing}


func has_provider(key: String) -> bool:
	return _providers.has(key)


func _call(key: String, args: Array = []) -> Variant:
	var value: Variant = _providers.get(key, null)
	if value is Callable and (value as Callable).is_valid():
		return (value as Callable).callv(args)
	if value is Object and value != null and (value as Object).has_method(key):
		return (value as Object).callv(key, args)
	return value


## 只读模型：对外一律返回深拷贝，窗口改自己的副本不会写回宿主权威状态。
func read_model() -> Dictionary:
	var model: Variant = _call("model")
	return (model as Dictionary).duplicate(true) if model is Dictionary else {}


func candidates(kind: String, query: Dictionary = {}) -> Array:
	var result: Variant = _call("candidates", [kind, query.duplicate(true)])
	if result is Array:
		return (result as Array).duplicate(true)
	var model := read_model()
	var raw: Variant = model.get("candidates", {})
	if raw is Dictionary:
		var rows: Variant = (raw as Dictionary).get(kind, [])
		if rows is Array:
			return (rows as Array).duplicate(true)
	return []


func hex_center(hex: String) -> Vector2:
	var value: Variant = _call("hexCenter", [hex])
	return value if value is Vector2 else Vector2.ZERO


## 算子格工厂：宿主可注入贴图工厂；缺省回落通用按钮格，保持共享层可独立运行。
func unit_tile(piece: Dictionary, definition: Dictionary, selected := false, size := 40.0) -> Control:
	var control: Variant = _call("unitFactory", [piece, definition, selected])
	var tile: Control
	if control is Control:
		tile = control
	else:
		var fallback := Button.new()
		fallback.text = str(piece.get("name", "?")).left(4)
		fallback.clip_text = true
		fallback.flat = not selected
		tile = fallback
	tile.custom_minimum_size = Vector2.ONE * size
	tile.tooltip_text = str(piece.get("name", ""))
	tile.accessibility_name = str(piece.get("name", ""))
	return tile


## 窗口打开期间的地图点击状态：必答项锁定普通地图操作；任务窗先消费一次点击。
func set_task_window(window: Dictionary) -> void:
	_click_window = {
		"open": bool(window.get("open", false)),
		"kind": str(window.get("kind", "")),
		"mandatory": bool(window.get("mandatory", false)),
	}
	_click_consumed = false


func clear_task_window() -> void:
	_click_window = {"open": false, "kind": "", "mandatory": false}
	_click_consumed = false


func click_window_state() -> Dictionary:
	return _click_window.duplicate(true)


## 地图点击入口：返回 {consumed, route, window, once}。
## 当前任务首次消费点击后不会再落入普通选格；必答窗直接锁住普通面板。
func route_map_click(_hex: String) -> Dictionary:
	var open := bool(_click_window.get("open", false))
	var mandatory := bool(_click_window.get("mandatory", false))
	if mandatory:
		return {"consumed": true, "route": "blocked", "window": str(_click_window.get("kind", "")),
			"once": false}
	if open and not _click_consumed:
		_click_consumed = true
		return {"consumed": true, "route": "window", "window": str(_click_window.get("kind", "")),
			"once": true}
	if open:
		return {"consumed": true, "route": "blocked", "window": str(_click_window.get("kind", "")),
			"once": false}
	return {"consumed": false, "route": "map", "window": "", "once": false}


## 窗口返回结果路由：选择、取消、关闭、撤回、提交、拒绝各自有独立回调，互不冒充。
func dispatch_result(result: Dictionary) -> Dictionary:
	var outcome := str(result.get("outcome", ""))
	if not OUTCOMES.has(outcome):
		return {"ok": false, "errorCode": "ui_window_outcome", "errorMessage": "无法识别的窗口结果"}
	var handler := outcome
	if outcome == "select":
		handler = "select" if _providers.has("select") else "submit"
	elif outcome == "close":
		handler = "close" if _providers.has("close") else "cancel"
	elif outcome == "undo":
		handler = "undo" if _providers.has("undo") else "submit"
	if not _providers.has(handler):
		return {"ok": false, "errorCode": "ui_window_provider", "errorMessage": "宿主未提供窗口回调"}
	var payload: Dictionary = (result.get("payload", {}) as Dictionary).duplicate(true) \
		if result.get("payload", {}) is Dictionary else {}
	var value: Variant = _call(outcome if _providers.has(outcome) else handler, [payload, result.duplicate(true)])
	return {"ok": true, "outcome": outcome, "handler": handler, "value": value}


## 浮窗落点：返回锚点、尺寸与可拖动/可折叠/复位策略，不写节点状态。
static func window_placement(kind: String, view_size: Vector2, width := 430.0,
		sheet_width := 320.0) -> Dictionary:
	var key := kind if PLACEMENT_RULES.has(kind) else "default"
	var rule: Dictionary = PLACEMENT_RULES[key]
	var view := Vector2(maxf(view_size.x, 240.0), maxf(view_size.y, 120.0))
	var w: float = sheet_width if str(rule.mode) == "sheet" else minf(width, view.x - 16.0)
	var h: float = view.y if bool(rule.full) else minf(view.y * 0.72, view.y - 8.0)
	var x: float = 12.0 if str(rule.side) == "left" else view.x - w - (0.0 if str(rule.mode) == "sheet" else 8.0)
	return {
		"kind": kind, "side": str(rule.side), "mode": str(rule.mode), "full": bool(rule.full),
		"x": x, "y": 8.0 if str(rule.mode) != "float" or str(rule.side) == "right" else 10.0,
		"width": w, "height": h, "draggable": true, "collapsible": true, "doubleClickReset": true,
	}


## 浮动窗拖动/复位/折叠的纯数据运算：调用方只把结果写回节点位置与可见性。
static func drag_window(origin: Vector2, delta: Vector2, bounds: Rect2, size: Vector2) -> Vector2:
	var max_x := maxf(bounds.position.x, bounds.end.x - size.x)
	var max_y := maxf(bounds.position.y, bounds.end.y - size.y)
	return Vector2(clampf(origin.x + delta.x, bounds.position.x, max_x),
		clampf(origin.y + delta.y, bounds.position.y, max_y))


static func collapse_window(collapsed: bool, header_height := 30.0) -> Dictionary:
	return {"collapsed": collapsed, "keepContent": true, "bodyVisible": not collapsed,
		"minHeight": header_height}


## 二次确认（可放弃项目）：首次请求返回待确认，第二次同键才放行；固定项目直接拒绝。
static func confirm_abandon(item: Dictionary, already_armed := false) -> Dictionary:
	if bool(item.get("locked", false)) or bool(item.get("fixed", false)):
		return {"ok": false, "needConfirm": false, "confirmed": false,
			"errorCode": "ui_setup_fixed", "message": "固定项目不可放弃"}
	if not bool(item.get("abandonable", false)):
		return {"ok": false, "needConfirm": false, "confirmed": false,
			"errorCode": "ui_setup_not_abandonable", "message": "该项目不可放弃"}
	if not already_armed:
		return {"ok": false, "needConfirm": true, "confirmed": false,
			"message": "再次确认放弃该项目"}
	return {"ok": true, "needConfirm": false, "confirmed": true, "message": "已放弃"}
