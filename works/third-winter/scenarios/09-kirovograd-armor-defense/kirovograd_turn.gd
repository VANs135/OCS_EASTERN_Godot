extends RefCounted

## TTW S09 p.62–64 — 玩家回合骨架：飞机整备 → 增援 → 移动 → 补给入口。
## 增援按 13.6 的印刷入场格落子；移动按 OCS 6.0 与 TTW TEC，29 坦克军按 p.62 在释放前不得移动。
## 补给收口后停在反应阶段入口。

const Result := preload("res://scripts/core/result.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignFuel := preload("res://works/third-winter/rules/campaign_fuel.gd")
const SupplyStage := preload("res://works/third-winter/rules/campaign_supply_stage.gd")
const FixedReinforcements := preload("res://works/third-winter/rules/fixed_reinforcements.gd")
const FormationHold := preload("res://works/third-winter/rules/formation_hold.gd")

const TYPE_REFIT := "complete-refit"
const TYPE_ARRIVAL := "place-arrival"
const TYPE_REINFORCEMENT := "complete-reinforcement"
const TYPE_MOVE := "ground-move"
const TYPE_FUEL := "fuel-campaign-unit"
const TYPE_END_MOVEMENT := "complete-movement"
const MOVE_TYPES := [TYPE_MOVE, TYPE_FUEL, TYPE_END_MOVEMENT]


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(action.get("type", ""))
	_canonical(state)
	# 12.6/12.8/12.10e 补给段：恢复 → trace/喂食 → 损耗 → 收口；收口后停在 reaction 入口。
	if str(state.get("cursor", {}).get("phase", "")) == "supply":
		return SupplyStage.apply(state, actor, action, data)
	match kind:
		TYPE_REFIT:
			return _complete_refit(state, actor)
		TYPE_ARRIVAL:
			return FixedReinforcements.place(state, actor, action, data)
		TYPE_REINFORCEMENT:
			return _complete_reinforcement(state, actor, data)
		TYPE_MOVE:
			return _move(state, actor, action, data)
		TYPE_FUEL:
			var fueled := CampaignFuel.apply(state, actor, action, data)
			if fueled.ok and fueled.value is Dictionary:
				# CampaignFuel 只改 opening.units；回合骨架以 units 为准，重新合流。
				(fueled.value as Dictionary)["units"] = (fueled.value as Dictionary)["opening"]["units"]
			return fueled
		TYPE_END_MOVEMENT:
			return _complete_movement(state, actor)
	return Result.failure("unsupported_action", "该机制尚未接入原生 09 对局")


## 外层 CommandLog 深拷贝会把 units 与 opening.units 拆成两份；本层以 units 为准重新合流。
static func _canonical(state: Dictionary) -> void:
	var opening: Variant = state.get("opening")
	var units: Variant = state.get("units")
	if opening is Dictionary and units is Dictionary:
		(opening as Dictionary)["units"] = units


static func _complete_refit(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "aircraft-refit":
		return Result.failure("refit_phase", "当前不是飞机整备阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("wrong_actor", "只有当前行动方可以结束飞机整备")
	state["cursor"] = {"phase": "reinforcement", "phasing": actor, "first": str(cursor.get("first", actor))}
	state["window"] = {"stage": "opening", "turn": int(state.get("turn", 1)), "side": actor, "placed": []}
	return Result.success(state)


static func _complete_reinforcement(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement":
		return Result.failure("reinforcement_phase", "当前不是增援阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("wrong_actor", "只有当前行动方可以结束增援")
	var window: Dictionary = state.get("window", {})
	if str(window.get("stage", "")) != "opening":
		return Result.failure("reinforcement_closed", "增援阶段已经结束")
	var pending := FixedReinforcements.pending_arrivals(state, data, actor)
	if not pending.is_empty():
		return Result.failure("arrivals_pending", "先落位本回合的增援算子")
	state["cursor"] = {"phase": "movement", "phasing": actor, "first": str(cursor.get("first", actor))}
	state["moved"] = []
	return Result.success(state)


static func _complete_movement(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement":
		return Result.failure("movement_phase", "当前不是移动阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("wrong_actor", "只有当前行动方可以结束移动阶段")
	# 补给阶段（12.6/12.8）尚未迁移；先把回合光标停在入口，后续切片从这里接。
	state["cursor"] = {"phase": "supply", "phasing": actor, "first": str(cursor.get("first", actor))}
	return Result.success(state)


static func _move(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var unit_id := str(action.get("unitId", ""))
	var path := []
	for hex: Variant in action.get("path", []):
		path.append(str(hex))
	var checked := check_move(state, actor, unit_id, path, data)
	if not checked.get("ok", false):
		return Result.failure(str(checked.get("errorCode", "movement")), str(checked.get("message", "移动失败")))
	state["units"][unit_id]["hex"] = str(checked.to)
	var moved: Array = (state.get("moved", []) as Array).duplicate()
	if not moved.has(unit_id):
		moved.append(unit_id)
	state["moved"] = moved
	return Result.success(state)


## 视图与规则共用同一套校验；不改盘面。
## 除本剧本的 29 坦克军扣留外，其余移动规则一律交 L2 `campaign_movement.check`，
## 剧本层不再维护第二份 ZOC／最低移动／横渡／天气／燃料实现。
static func check_move(state: Dictionary, actor: String, unit_id: String, path: Array, data: Dictionary) -> Dictionary:
	var units: Dictionary = state.get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	var city := str(state.get("kirovogradHex", ""))
	if city == "":
		city = str(data.get("setup", {}).get("kirovogradHex", ""))
	if FormationHold.blocks_move(unit, units, data, city):
		return _refuse("movement_hold", "29 坦克军尚未释放")
	# 回合骨架以 `units` 为准、移动进度记在 `moved`；L2 读 `opening.units` 与
	# `groundMovement.moved`，这里只做形状适配，规则本身不复制。
	var adapted: Dictionary = state.duplicate(true)
	if not (adapted.get("opening") is Dictionary):
		adapted["opening"] = {}
	adapted.opening["units"] = units
	adapted["movementSegment"] = "movement"
	adapted["groundMovement"] = {"moved": (state.get("moved", []) as Array).duplicate()}
	var checked: Dictionary = CampaignMovement.check(adapted, actor, unit_id, path, data)
	if not checked.get("ok", false):
		return _refuse(str(checked.get("errorCode", "movement")),
			str(checked.get("errorMessage", str(checked.get("message", "移动失败")))))
	return checked


static func _refuse(code: String, message: String) -> Dictionary:
	return {"ok": false, "errorCode": code, "message": message}
