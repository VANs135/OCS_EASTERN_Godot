extends RefCounted

## TTW 1.6e / OCS 20.0 — 战役层拆分接入（01–07 共用；09 走同一套 campaign 模块）。
## 判定本体是系列通规 `scripts/rules/series/breakdown.gd`；本模块只做三件事：
##   1) 把战役态（opening.units / groundMovement.moved / campaignGroundActivity / cursor）
##      适配成系列态，调用通规后再写回；
##   2) 20.0a 三个创建窗口：开始移动（本模块 detach）、战后推进与战后撤退（detach_orders，
##      由 campaign_combat 在推进/撤退前调用）；
##   3) 20.0d 阶段末强制吸收窗口：各阶段收口前调 open_window，有义务则挂 `breakdownAbsorb`
##      阻塞窗口（同 08 口径），由 `absorb-campaign-breakdown` 逐条并回后才允许推进。

const Result := preload("res://scripts/core/result.gd")
const Breakdown := preload("res://works/third-winter/rules/breakdown.gd")
const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")

const TYPE_DETACH := "detach-campaign-breakdown"
const TYPE_ABSORB := "absorb-campaign-breakdown"


static func handles(kind: String) -> bool:
	return kind == TYPE_DETACH or kind == TYPE_ABSORB


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var kind := str(action.get("type", ""))
	if kind == TYPE_DETACH:
		return detach(state, actor, action, data)
	if kind == TYPE_ABSORB:
		return absorb(state, actor, action, data)
	return Result.failure("campaign_action_unavailable", "这项拆分操作尚未迁移")


## 战役态 → 系列拆分模块读的形状（复制，不直接改原 state）。
static func _view(state: Dictionary) -> Dictionary:
	var opening: Dictionary = state.get("opening", {})
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	# 系列 at_start_of_move 只认普通移动阶段的 movement；战役的轰炸子段/突破段不开放拆分。
	if phase == PhaseNames.MOVEMENT and str(state.get("movementSegment", "")) != "movement":
		phase = str(state.get("movementSegment", "movement"))
	var moved: Array = []
	var progress: Variant = state.get("groundMovement")
	if progress is Dictionary:
		moved = (progress as Dictionary).get("moved", [])
	var activity: Variant = state.get("campaignGroundActivity")
	var view := {
		"units": (opening.get("units", {}) as Dictionary).duplicate(true),
		"pieces": (opening.get("pieces", []) as Array).duplicate(true),
		"moved": moved.duplicate(),
		"groundActivity": (activity as Dictionary).duplicate(true) if activity is Dictionary else {},
		"cursor": {"phase": phase, "phasing": str(cursor.get("phasing", ""))},
		"breakdownDetached": (state.get("breakdownDetached", []) as Array).duplicate(),
		"breakdownReturns": (state.get("breakdownReturns", {}) as Dictionary).duplicate(true),
	}
	if state.get("breakdownAbsorb") is Dictionary:
		view["breakdownAbsorb"] = (state["breakdownAbsorb"] as Dictionary).duplicate(true)
	return view


## 系列态 → 战役态：只写回单位表与拆分账本。
static func _sync(state: Dictionary, view: Dictionary) -> void:
	var opening: Dictionary = state.get("opening", {})
	opening["units"] = view.get("units", {})
	state["opening"] = opening
	state["breakdownDetached"] = view.get("breakdownDetached", [])
	state["breakdownReturns"] = view.get("breakdownReturns", {})
	if view.get("breakdownAbsorb") is Dictionary:
		state["breakdownAbsorb"] = view["breakdownAbsorb"]
	else:
		state.erase("breakdownAbsorb")


## 20.0a 开始移动窗口：移动阶段、本方（行动方即 phasing）、普通移动段。
static func in_detach_window(state: Dictionary, side: String) -> bool:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != PhaseNames.MOVEMENT or str(cursor.get("phasing", "")) != side:
		return false
	if str(state.get("movementSegment", "")) != "movement":
		return false
	return true


## 选中多步战斗单位时可拆出的 1 RE 拆分单位候选（开始移动窗口）。
static func options(state: Dictionary, side: String, parent_id: String, data: Dictionary) -> Array:
	if not in_detach_window(state, side):
		return []
	return Breakdown.options(_view(state), side, parent_id, data)


static func detach(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if not in_detach_window(state, side):
		return Result.failure("breakdown_window", "拆分只能在开始移动时进行")
	var parent_id := str(action.get("parentId", ""))
	var definitions: Variant = action.get("definitions", [])
	if not definitions is Array or (definitions as Array).is_empty():
		if str(action.get("definition", "")) != "":
			definitions = [str(action.get("definition", ""))]
	if not definitions is Array or (definitions as Array).is_empty():
		return Result.failure("breakdown_choice", "请选择要拆出的拆分单位")
	var view := _view(state)
	var order := {"parentId": parent_id, "definitions": (definitions as Array).duplicate()}
	var detached: Dictionary = Breakdown.detach(view, side, order, data)
	if not detached.ok:
		return detached
	var next: Dictionary = state.duplicate(true)
	_sync(next, detached.value)
	return Result.success(next)


## 战后推进 / 战后撤退窗口：orders=[{parentId, definitions}]，departing 为进击或撤退名单。
## 返回 {state, detachedIds, created:[{parentId, definition, id}]}；created 供调用方把拆分单位
## 随母单位一起送进目标格或沿撤退路线同行。
static func detach_orders(state: Dictionary, side: String, orders: Array, departing: Array,
		data: Dictionary) -> Dictionary:
	if orders.is_empty():
		return Result.success({"state": state, "detachedIds": [], "created": []})
	var view := _view(state)
	var result: Dictionary = Breakdown.detach_orders(view, side, orders, departing, data)
	if not result.ok:
		return result
	var value: Dictionary = result.value
	var next: Dictionary = state.duplicate(true)
	_sync(next, value.get("state", view))
	var detached_ids: Array = value.get("detachedIds", [])
	var flat: Array = []
	for raw_order: Variant in orders:
		if not raw_order is Dictionary:
			continue
		var order: Dictionary = raw_order
		var parent_id := str(order.get("parentId", ""))
		for definition: Variant in (order.get("definitions", []) as Array):
			flat.append({"parentId": parent_id, "definition": str(definition)})
	for index in mini(flat.size(), detached_ids.size()):
		flat[index]["id"] = str(detached_ids[index])
	return Result.success({"state": next, "detachedIds": detached_ids, "created": flat})


static func advance_options(state: Dictionary, side: String, parent_id: String, data: Dictionary,
		departing: Array) -> Array:
	return Breakdown.advance_options(_view(state), side, parent_id, data, departing)


static func retreat_options(state: Dictionary, side: String, parent_id: String, data: Dictionary,
		departing: Array) -> Array:
	return Breakdown.retreat_options(_view(state), side, parent_id, data, departing)


static func obligations(state: Dictionary, side: String) -> Array:
	return Breakdown.obligations(_view(state), side)


static func _opponent(side: String) -> String:
	return "axis" if side == "soviet" else "soviet"


## 20.0d：阶段收口前调用。只要有任一方存在同格可吸收义务，就把窗口挂到 next 上并返回 true
## （调用方原样返回这份 next，不再推进阶段）；没有义务返回 false。
## 原文没有行动方限定：减损的多军力单位在「任何」阶段结束时都必须吸收同格的拆分单位，
## 所以窗口同时收集双方义务，一次只交给一方（先收口方，清完切另一方），双方清完才撤窗。
static func open_window(next: Dictionary, actor: String) -> bool:
	var view := _view(next)
	var sides: Array = [actor]
	var other := _opponent(actor)
	if other != actor:
		sides.append(other)
	var pending := {}
	var first := ""
	for side: String in sides:
		var items: Array = Breakdown.obligations(view, side)
		if items.is_empty():
			continue
		pending[side] = items
		if first == "":
			first = side
	if first == "":
		return false
	next["breakdownAbsorb"] = {"side": first, "obligations": pending[first]}
	return true


static func absorb(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var window_value: Variant = state.get("breakdownAbsorb")
	if not window_value is Dictionary:
		return Result.failure("breakdown_absorb_window", "拆分单位只能在阶段结束时吸收")
	if str((window_value as Dictionary).get("side", "")) != side:
		return Result.failure("breakdown_absorb_side", "只有阶段收口的窗口方可以吸收拆分单位")
	var view := _view(state)
	var absorbed: Dictionary = Breakdown.absorb(view, side, action, data)
	if not absorbed.ok:
		return absorbed
	# 20.0d 双方义务：当前方清完还有义务则换成另一方；双方都清空才撤窗。
	var remaining: Array = Breakdown.obligations(view, side)
	if remaining.is_empty():
		var other := _opponent(side)
		var other_pending: Array = Breakdown.obligations(view, other)
		if other_pending.is_empty():
			view.erase("breakdownAbsorb")
		else:
			view["breakdownAbsorb"] = {"side": other, "obligations": other_pending}
	else:
		view["breakdownAbsorb"] = {"side": side, "obligations": remaining}
	var next: Dictionary = state.duplicate(true)
	_sync(next, view)
	return Result.success(next)