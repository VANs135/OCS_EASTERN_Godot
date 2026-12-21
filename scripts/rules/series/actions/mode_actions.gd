extends RefCounted

## §4.x / 初设段通规动作规划器：单位翻面（移动面/战斗面）与初设格内调整/翻面/预备标记。
## 只读 context.state，不改任何状态；返回摘要 + patch。

const Result := preload("res://scripts/core/result.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")


## 对局中开拔前翻面：须当前可行动、未花 MP、非预备/混乱，目标印刷面存在且阶段允许。
static func plan_flip(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty():
		return Result.failure("action:mode-unit", "请选择单位")
	var eligible: Variant = context.get("canAct", null)
	if eligible is Callable and (eligible as Callable).is_valid() \
			and not bool((eligible as Callable).call(unit)):
		return Result.failure("action:mode-window", "翻面须在开拔前进行")
	var spent: Dictionary = state.get("spent", {})
	if not unit.get("combat", false) or spent.has(unit_id):
		return Result.failure("action:mode-window", "翻面须在开拔前进行")
	var definition := Support.definition_of(context, unit)
	var face := "combat" if unit.get("moveMode", false) else "move"
	var factors: Variant = definition.get("factors", {})
	if not (factors is Dictionary) or not (factors as Dictionary).has(face):
		return Result.failure("action:mode-face", "该算子没有此印刷面")
	var check := Modes.can_switch_mode({"phase": str(state.get("phase", "")), "to": face,
		"orientation": face})
	if not check.ok or unit.get("reserve", false) or unit.get("disorganized", false):
		return Result.failure("action:mode", "此阶段或标记状态下无法改变模式")
	var face_data: Dictionary = (factors as Dictionary)[face]
	var mobility: Variant = definition.get("mobilityByFace", {})
	var updated := unit.duplicate(true)
	updated["mode"] = face
	updated["moveMode"] = face == "move"
	updated["allowance"] = face_data.get("ma", 0)
	updated["mobility"] = (mobility as Dictionary).get(face, "leg") if mobility is Dictionary else "leg"
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[unit_id] = updated
	(patch.logs as Array).append("%s 改为%s面" % [str(unit.get("name", "")),
		"移动" if face == "move" else "战斗"])
	return Result.success({"unitId": unit_id, "face": face, "patch": patch})


## 初设：格内移动。
static func plan_setup_move(context: Dictionary, unit_id: String, hex: String) -> Dictionary:
	var state := Support.state_of(context)
	if not bool(context.get("setupOpen", false)):
		return Result.failure("action:setup-closed", "初设已完成")
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or str(unit.get("side", "")) != str(context.get("actor", "")) \
			or str(unit.get("hex", "")) == "":
		return Result.failure("action:setup-unit", "只能移动本方盘上单位")
	if not Support.area_has(context, hex):
		return Result.failure("action:setup-area", "目的格不在初设范围内")
	var before := str(unit.get("hex", ""))
	var updated := unit.duplicate(true)
	updated["hex"] = hex
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[unit_id] = updated
	(patch.logs as Array).append("%s 初设移动 %s → %s" % [str(unit.get("name", unit_id)), before, hex])
	return Result.success({"unitId": unit_id, "from": before, "to": hex, "patch": patch})


## 初设：翻面（不检查阶段窗口）。
static func plan_setup_flip(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	if not bool(context.get("setupOpen", false)):
		return Result.failure("action:setup-closed", "初设已完成")
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or str(unit.get("side", "")) != str(context.get("actor", "")) \
			or str(unit.get("hex", "")) == "":
		return Result.failure("action:setup-unit", "只能翻动本方盘上单位")
	var definition := Support.definition_of(context, unit)
	var face := "combat" if unit.get("moveMode", false) else "move"
	var factors: Variant = definition.get("factors", {})
	if not (factors is Dictionary) or not (factors as Dictionary).has(face):
		return Result.failure("action:mode-face", "该算子没有此印刷面")
	var face_data: Dictionary = (factors as Dictionary)[face]
	var mobility: Variant = definition.get("mobilityByFace", {})
	var updated := unit.duplicate(true)
	updated["mode"] = face
	updated["moveMode"] = face == "move"
	updated["allowance"] = face_data.get("ma", 0)
	updated["mobility"] = (mobility as Dictionary).get(face, "leg") if mobility is Dictionary else "leg"
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[unit_id] = updated
	(patch.logs as Array).append("%s 初设翻面为%s" % [str(unit.get("name", unit_id)), face])
	return Result.success({"unitId": unit_id, "face": face, "patch": patch})


## 5.7b：反应/进击阶段释放本方预备（永久移除预备标记，本阶段按已释放计算机动）。
static func plan_release_reserve(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty():
		return Result.failure("action:reserve-unit", "请选择单位")
	var actor := str(context.get("actor", ""))
	if str(unit.get("side", "")) != actor:
		return Result.failure("action:reserve-owner", "只能释放本方预备")
	if bool(state.get("setupOpen", context.get("setupOpen", false))):
		return Result.failure("action:reserve-setup", "初设阶段不能释放预备")
	if str(state.get("outcome", "")) != "":
		return Result.failure("action:reserve-outcome", "对局已结束")
	var pending: Variant = state.get("pending", {})
	if pending is Dictionary and not (pending as Dictionary).is_empty():
		return Result.failure("action:reserve-pending", "先完成当前结算")
	if str(unit.get("hex", "")) == "":
		return Result.failure("action:reserve-hex", "只能释放盘面上的预备")
	var mode_state: Dictionary = _unit_mode_state(context, unit)
	var phase := str(state.get("phase", ""))
	var verdict := Modes.can_release_reserve({"state": mode_state, "side": actor,
		"activeSide": str(state.get("phasing", "")), "phase": phase})
	if not verdict.get("ok", false):
		return Result.failure("action:reserve-release", str(verdict.get("reason", "不能释放预备")))
	var updated := unit.duplicate(true)
	updated["reserve"] = false
	updated["released"] = true
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[unit_id] = updated
	(patch.logs as Array).append("%s 释放预备（%s）" % [str(unit.get("name", unit_id)),
		"进击阶段" if phase == "exploitation" else "反应阶段"])
	return Result.success({"unitId": unit_id, "phase": phase,
		"maMult": float(verdict.get("maMult", 1.0)), "patch": patch})


static func _unit_mode_state(context: Dictionary, unit: Dictionary) -> Dictionary:
	var cb: Variant = context.get("modeState", null)
	if cb is Callable and (cb as Callable).is_valid():
		var value: Variant = (cb as Callable).call(unit)
		if value is Dictionary:
			return value
	var marker: Variant = null
	if unit.get("disorganized", false):
		marker = "dg"
	elif unit.get("reserve", false):
		marker = "reserve"
	elif unit.get("exploit", false):
		marker = "exploit"
	return {"face": unit.get("mode", "combat"), "marker": marker,
		"released": unit.get("released", false)}


## 初设：切换预备标记。
static func plan_setup_toggle_reserve(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	if not bool(context.get("setupOpen", false)):
		return Result.failure("action:setup-closed", "初设已完成")
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or str(unit.get("side", "")) != str(context.get("actor", "")) \
			or str(unit.get("hex", "")) == "":
		return Result.failure("action:setup-unit", "只能调整本方盘上单位")
	var reserve := not bool(unit.get("reserve", false))
	var updated := unit.duplicate(true)
	updated["reserve"] = reserve
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[unit_id] = updated
	(patch.logs as Array).append("%s 初设%s预备" % [str(unit.get("name", unit_id)),
		"改为" if reserve else "取消"])
	return Result.success({"unitId": unit_id, "reserve": reserve, "patch": patch})