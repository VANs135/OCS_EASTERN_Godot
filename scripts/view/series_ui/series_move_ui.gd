extends RefCounted

## 通规集行军窗口模型：选择集/移动组、底栏与地图点击路由、路线预览、逐步撤销与暂停反馈。
## 只产出“下一步动作/命令形状/界面文案”，不自行算路径费用、不写权威状态；
## 路径与费用一律由宿主（运行时规划器）给出后传进来。

const STOP_COMMAND := "stop"
const MOVE_COMMAND := "move"


## 开拔组：从当前选中单位出发，同格、同方、可移动的单位进入同一移动组。
static func begin_group(unit_id: String, units_at_hex: Array, actor: String, movable: Dictionary = {}) -> Array:
	var out: Array = []
	for unit: Dictionary in units_at_hex:
		var id := str(unit.get("id", ""))
		if id == "" or str(unit.get("side", "")) != actor:
			continue
		if bool(unit.get("stopped", false)) or bool(unit.get("spent", false)):
			continue
		if bool(movable.get(id, true)):
			out.append(id)
	if not out.has(unit_id) and unit_id != "":
		out.push_front(unit_id)
	return out


static func can_stop(unit: Dictionary, actor: String, phase: String, moving: Array) -> bool:
	if unit.is_empty() or str(unit.get("side", "")) != actor:
		return false
	if phase not in ["movement", "reaction", "exploitation"]:
		return false
	if str(unit.get("hex", "")) == "":
		return false
	return moving.is_empty() or moving.has(str(unit.get("id", "")))


## 单枚停车命令（运行时必须真实落地；只取消高亮不算停车）。
static func stop_command(unit_id: String) -> Dictionary:
	return {"type": STOP_COMMAND, "unitId": unit_id}


## 运输点暂停与单枚停车同命令形状；暂停后仍保留在盘面并可被选中。
static func pause_command(unit_id: String, transport := true) -> Dictionary:
	var command := {"type": STOP_COMMAND, "unitId": unit_id}
	if transport:
		command["pause"] = true
	return command


static func after_stop(moving: Array, stopped_id: String) -> Dictionary:
	var remaining: Array = []
	for raw: Variant in moving:
		var id := str(raw)
		if id != stopped_id and not remaining.has(id):
			remaining.append(id)
	return {"remaining": remaining, "close": remaining.is_empty(), "stopped": stopped_id}


## 点底栏一枚：
## - 移动组进行中：点组内任一枚 = 让该枚停车（地图/底栏一致）；最后一枚停下才收窗。
## - 未组队：返回选择该枚。
static func tray_click(state: Dictionary, unit_id: String) -> Dictionary:
	var moving: Array = state.get("moving", []) if state.get("moving", []) is Array else []
	if not moving.has(unit_id):
		return {"action": "select", "unitId": unit_id, "command": {}, "close": false,
			"remaining": moving.duplicate()}
	var unit: Dictionary = {}
	var units: Variant = state.get("units", {})
	if units is Dictionary:
		var row: Variant = (units as Dictionary).get(unit_id, {})
		if row is Dictionary:
			unit = row
	if not can_stop(unit, str(state.get("actor", "")), str(state.get("phase", "")), moving):
		return {"action": "blocked", "unitId": unit_id, "command": {}, "close": false,
			"remaining": moving.duplicate()}
	if bool(state.get("transportPause", false)):
		var pause := pause_command(unit_id, true)
		return {"action": "pause", "unitId": unit_id, "command": pause,
			"close": false, "remaining": moving.duplicate()}
	var stopped := after_stop(moving, unit_id)
	return {"action": "stop", "unitId": unit_id, "command": stop_command(unit_id),
		"close": bool(stopped.close), "remaining": stopped.remaining}


## 跨格框选：按宿主给的单位格心落在框内收集选择集，同堆/跨格都去重且不越阵营。
static func box_selection(units: Array, centers: Dictionary, rect: Rect2, actor := "") -> Array:
	var out: Array = []
	var seen := {}
	for raw: Variant in units:
		var unit: Dictionary = raw if raw is Dictionary else {}
		var id := str(unit.get("id", ""))
		if id == "" or seen.has(id):
			continue
		if actor != "" and str(unit.get("side", "")) != actor:
			continue
		var hex := str(unit.get("hex", ""))
		var center: Variant = centers.get(hex, null)
		if not (center is Vector2):
			continue
		if rect.has_point(center as Vector2):
			seen[id] = true
			out.append(id)
	return out


## 地图点击：有合法候选就交给运行时执行 move；否则不抢普通选格。
static func map_click(state: Dictionary, hex: String, candidates: Dictionary) -> Dictionary:
	if state.get("pending", false):
		return {"action": "blocked", "hex": hex, "command": {}, "reason": "pending"}
	var unit_id := str(state.get("activeUnit", ""))
	if unit_id == "" or not candidates.has(hex):
		return {"action": "inspect", "hex": hex, "command": {}, "reason": ""}
	var path: Array = []
	var raw_paths: Variant = state.get("paths", {})
	if raw_paths is Dictionary and (raw_paths as Dictionary).get(hex) is Array:
		path = ((raw_paths as Dictionary).get(hex) as Array).duplicate()
	return {"action": "move", "hex": hex,
		"command": {"type": MOVE_COMMAND, "unitId": unit_id, "target": hex},
		"cost": float(candidates.get(hex, 0.0)), "path": path}


## 路线预览：路径/费用/余量全部来自宿主规划器返回值。
static func route_preview(path: Array, total_cost: float, budget: float, already_spent: float) -> Dictionary:
	var remaining := maxf(0.0, budget - already_spent - total_cost)
	return {"path": path.duplicate(), "cells": maxi(0, path.size() - 1), "cost": total_cost,
		"spent": already_spent + total_cost, "remaining": remaining,
		"label": "路径 %d 格  ·  累计 %s MP  ·  剩 %s MP" % [maxi(0, path.size() - 1),
			_number(total_cost), _number(remaining)]}


static func _number(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else str(value)


## 移动窗按需动作：有可撤销资源才出“撤销一步”；有运输点才出“暂停”；不设独立“结束移动”。
static func window_actions(state: Dictionary) -> Array:
	var actions: Array = []
	if bool(state.get("canUndoStep", false)):
		actions.append({"id": "undo-step", "label": "撤销一步", "enabled": true})
	if bool(state.get("transport", false)):
		actions.append({"id": "pause", "label": "暂停", "enabled": bool(state.get("pauseEnabled", true))})
	if bool(state.get("canCancel", true)):
		actions.append({"id": "cancel", "label": "取消", "enabled": true})
	return actions


## 撤销反馈：退一格、回到起点、封账后拒绝各自有明确文案与后续动作。
static func undo_feedback(result: Dictionary) -> Dictionary:
	if not bool(result.get("ok", false)):
		var reason := str(result.get("errorCode", ""))
		if reason == "sealed":
			return {"ok": false, "label": "已封账，不能撤回", "action": "none", "errorCode": reason}
		return {"ok": false, "label": str(result.get("message", "没有可撤销的一步")), "action": "none",
			"errorCode": reason}
	var at_origin := bool(result.get("atOrigin", false))
	var hex := str(result.get("hex", ""))
	return {"ok": true, "hex": hex, "atOrigin": at_origin,
		"label": "退回起点，可取消或改选" if at_origin else "已退回 %s" % hex,
		"action": "cancel-supported" if at_origin else "continue"}


## 底栏横向选择：第 13 枚及以后仍可被选中（滚动容器只负责露出，不改变选择语义）。
static func scroll_to_selection(ids: Array, selected_id: String) -> Dictionary:
	var index := ids.find(selected_id)
	return {"index": index, "count": ids.size(), "needsScroll": index >= 12}


## 移动中只跟随本组：点击组外单位不应把移动窗切走。
static func follow_group(moving: Array, clicked_id: String) -> Dictionary:
	if moving.is_empty():
		return {"allowed": true, "action": "select", "focus": clicked_id}
	if moving.has(clicked_id):
		return {"allowed": true, "action": "focus", "focus": clicked_id}
	return {"allowed": false, "action": "ignore", "focus": str(moving[0])}
