extends RefCounted

## 剧本 01–07/09 初设（OCS IV-B / 5.7；TTW 各剧本 Set-Up 预备标记上限）。
## 初设阶段地面战斗算子可经右键「模式改变」设为战斗 / 移动 / 预备 / 战略模式；
## 与敌方攻击能力单位相邻时不能设为预备或战略（IV-B）。

const Result := preload("res://scripts/core/result.gd")
const Reserve := preload("res://works/third-winter/rules/campaign_reserve.gd")

const TYPE_MARK := "mark-campaign-reserve"
const TYPE_UNMARK := "unmark-campaign-reserve"
const TYPE_MODE := "set-campaign-mode"
const TYPE_END := "complete-campaign-setup"
const SIDES := ["axis", "soviet"]
const SETUP_MODES := ["combat", "move", "reserve", "strat"]
const MODE_LABELS := {"combat": "战斗", "move": "移动", "reserve": "预备", "strat": "战略"}


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "setup":
		return Result.failure("campaign_setup_closed", "初设已经结束")
	var kind := str(action.get("type", ""))
	match kind:
		TYPE_MARK:
			return _mark(state, actor, action, data)
		TYPE_UNMARK:
			return _unmark(state, actor, action)
		TYPE_MODE:
			return _set_mode(state, actor, action, data)
		TYPE_END:
			return _complete(state, actor, action)
		_:
			return Result.failure("campaign_action_unavailable", "这项初设操作尚未迁移")


static func marker_limit(data: Dictionary, side: String) -> int:
	return Reserve.marker_limit(data, side)


static func reserve_hexes(units: Dictionary, side: String) -> Dictionary:
	return Reserve.hexes(units, side)


static func current_mode(unit: Dictionary) -> String:
	if unit.has("reserve"):
		return "reserve"
	var mode := str(unit.get("mode", "combat"))
	return mode if mode in ["combat", "move", "strat"] else "combat"


static func reserve_orientation(unit: Dictionary) -> String:
	return "move" if str(unit.get("mode", "combat")) in ["move", "strat"] else "combat"


## 4.4：攻击能力单位 = 印有攻击值且未处于预备/战略模式的本方敌方地面战斗算子。
static func _adjacent_enemy_attack_capable(units: Dictionary, side: String, unit: Dictionary,
		data: Dictionary) -> bool:
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	for raw: Variant in neighbors.get(str(unit.get("hex", "")), []):
		var hex := str(raw)
		for other_id: String in units:
			var other: Dictionary = units[other_id]
			if str(other.get("side", "")) == side or str(other.get("hex", "")) != hex:
				continue
			if other.get("combat") != true or not (str(other.get("kind", "")) in ["land", "hq"]):
				continue
			if other.has("reserve") or str(other.get("mode", "combat")) == "strat":
				continue
			return true
	return false


## 初设预备的合格性：本方地面战斗算子、未 DG、不与敌方攻击能力单位相邻（OCS IV-B）。
static func reserve_check(state: Dictionary, side: String, unit_id: String, data: Dictionary) -> Dictionary:
	if not (side in SIDES):
		return {"ok": false, "errorCode": "campaign_setup_side", "message": "无法识别阵营"}
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side:
		return {"ok": false, "errorCode": "campaign_setup_unit", "message": "请选择本方的地面算子"}
	if unit.get("combat") != true or not (str(unit.get("kind", "")) in ["land", "hq"]):
		return {"ok": false, "errorCode": "campaign_setup_unit", "message": "只有地面战斗算子可以进入预备"}
	if unit.get("disorganized", false) == true:
		return {"ok": false, "errorCode": "campaign_setup_dg", "message": "混乱算子不能进入预备"}
	if str(unit.get("hex", "")) == "":
		return {"ok": false, "errorCode": "campaign_setup_unit", "message": "只有在盘面上的算子可以进入预备"}
	if _adjacent_enemy_attack_capable(units, side, unit, data):
		return {"ok": false, "errorCode": "campaign_setup_contact",
			"message": "与敌方攻击能力单位相邻的算子不能在初设进入预备"}
	return {"ok": true}


## 初设右键可选模式（IV-B）：只返回此刻真能设的模式，当前模式不列。
static func mode_options(state: Dictionary, data: Dictionary, side: String, unit_id: String) -> Array:
	var rows := []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side:
		return rows
	var current := current_mode(unit)
	for target: String in SETUP_MODES:
		if target == current:
			continue
		if bool(setup_mode_check(state, side, unit_id, target, data).get("ok", false)):
			rows.append({"mode": target, "label": "%s" % MODE_LABELS[target],
				"orientation": _target_orientation(unit, target)})
	return rows


static func _target_orientation(unit: Dictionary, target: String) -> String:
	if target == "reserve":
		return reserve_orientation(unit)
	return "combat" if target == "combat" else "move"


static func setup_mode_check(state: Dictionary, side: String, unit_id: String, target: String,
		data: Dictionary) -> Dictionary:
	if not (side in SIDES):
		return {"ok": false, "errorCode": "campaign_setup_side", "message": "无法识别阵营"}
	if not (target in SETUP_MODES):
		return {"ok": false, "errorCode": "campaign_setup_mode", "message": "未知的初设模式"}
	var done_value: Variant = state.get("setup", {}).get("done", {})
	var done: Dictionary = done_value if done_value is Dictionary else {}
	if bool(done.get(side, false)):
		return {"ok": false, "errorCode": "campaign_setup_done", "message": "该方初设已经完成"}
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side:
		return {"ok": false, "errorCode": "campaign_setup_unit", "message": "请选择本方的地面算子"}
	if unit.get("combat") != true or not (str(unit.get("kind", "")) in ["land", "hq"]):
		return {"ok": false, "errorCode": "campaign_setup_unit", "message": "只有地面战斗算子可以设定模式"}
	if str(unit.get("hex", "")) == "":
		return {"ok": false, "errorCode": "campaign_setup_unit", "message": "只有在盘面上的算子可以设定模式"}
	if target == current_mode(unit):
		return {"ok": true}
	if target == "reserve":
		var checked := reserve_check(state, side, unit_id, data)
		if not bool(checked.get("ok", false)):
			return checked
		if not Reserve.can_add(units, data, side, str(unit.get("hex", ""))):
			return {"ok": false, "errorCode": "campaign_setup_reserve_limit",
				"message": "本方预备标记已用完（%d）" % marker_limit(data, side)}
	elif target == "strat":
		if unit.get("disorganized", false) == true:
			return {"ok": false, "errorCode": "campaign_setup_dg", "message": "混乱算子不能进入战略模式"}
		if _adjacent_enemy_attack_capable(units, side, unit, data):
			return {"ok": false, "errorCode": "campaign_setup_contact",
				"message": "与敌方攻击能力单位相邻的算子不能在初设进入战略模式"}
	return {"ok": true}


static func _set_mode(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var side := str(action.get("side", actor))
	if side != actor:
		return Result.failure("campaign_setup_wrong_side", "只能改动本方的初设模式")
	var unit_id := str(action.get("unitId", ""))
	var target := str(action.get("mode", ""))
	var checked := setup_mode_check(state, side, unit_id, target, data)
	if not bool(checked.get("ok", false)):
		return Result.failure(str(checked.get("errorCode", "campaign_setup_mode")),
			str(checked.get("message", "初设模式设定不合法")))
	var next: Dictionary = state.duplicate(true)
	var unit: Dictionary = next.opening.units[unit_id]
	if target == current_mode(state.opening.units[unit_id]):
		return Result.success(next)
	var orientation := _target_orientation(state.opening.units[unit_id], target)
	unit.erase("strat")
	if target == "reserve":
		unit["mode"] = orientation
		unit["reserve"] = true
	else:
		unit["mode"] = target
		unit.erase("reserve")
	return Result.success(next)


static func _mark(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var side := str(action.get("side", actor))
	var unit_id := str(action.get("unitId", ""))
	var checked := reserve_check(state, side, unit_id, data)
	if not bool(checked.get("ok", false)):
		return Result.failure(str(checked.get("errorCode", "campaign_setup_unit")),
			str(checked.get("message", "预备放置不合法")))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if units[unit_id].has("reserve"):
		return Result.success(state.duplicate(true))
	if not Reserve.can_add(units, data, side, str(units[unit_id].hex)):
		return Result.failure("campaign_setup_reserve_limit",
			"本方预备标记已用完（%d）" % marker_limit(data, side))
	var next: Dictionary = state.duplicate(true)
	next.opening.units[unit_id]["reserve"] = true
	return Result.success(next)


static func _unmark(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var side := str(action.get("side", actor))
	var unit_id := str(action.get("unitId", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side or not unit.has("reserve"):
		return Result.failure("campaign_setup_reserve", "请选择本方处于预备的算子")
	var next: Dictionary = state.duplicate(true)
	next.opening.units[unit_id].erase("reserve")
	return Result.success(next)


static func _complete(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var side := str(action.get("side", actor))
	if not (side in SIDES):
		return Result.failure("campaign_setup_side", "无法识别阵营")
	var next: Dictionary = state.duplicate(true)
	var done_value: Variant = next.get("setup", {}).get("done")
	var done: Dictionary = done_value if done_value is Dictionary else {"axis": false, "soviet": false}
	done[side] = true
	next["setup"] = {"done": done}
	if bool(done.get("axis", false)) and bool(done.get("soviet", false)):
		var first := str(next.get("opening", {}).get("first", "soviet"))
		next.cursor = {"first": first, "phasing": first, "phase": "pre-turn", "segment": "weather"}
	return Result.success(next)
