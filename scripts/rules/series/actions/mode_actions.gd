extends RefCounted

## §4.x / 初设段通规动作规划器：单位翻面（移动面/战斗面）与初设格内调整/翻面/预备标记。
## 只读 context.state，不改任何状态；返回摘要 + patch。

const Result := preload("res://scripts/core/result.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const Airbase := preload("res://scripts/rules/series/airbase.gd")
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


## 初设：格内移动（含飞机在基地与图外空军盒之间落位）。
static func plan_setup_move(context: Dictionary, unit_id: String, hex: String) -> Dictionary:
	var state := Support.state_of(context)
	if not bool(context.get("setupOpen", false)):
		return Result.failure("action:setup-closed", "初设已完成")
	var unit := Support.unit_by_id(state, unit_id)
	var aircraft: bool = str(unit.get("kind", "")) == "aircraft"
	if unit.is_empty() or str(unit.get("side", "")) != str(context.get("actor", "")) \
			or (str(unit.get("hex", "")) == "" and not aircraft):
		return Result.failure("action:setup-unit", "只能移动本方盘上单位")
	if _setup_fixed(unit):
		return Result.failure("action:setup-fixed", "固定初设不可改动")
	if hex == "" and not aircraft:
		return Result.failure("action:setup-area", "目的格不在初设范围内")
	if hex != "" and not Support.area_has(context, hex):
		return Result.failure("action:setup-area", "目的格不在初设范围内")
	if aircraft and hex != "":
		var base := {}
		for raw_base: Variant in state.get("airBases", []):
			if raw_base is Dictionary and str((raw_base as Dictionary).get("hex", "")) == hex \
					and str((raw_base as Dictionary).get("side", "")) == str(unit.get("side", "")):
				base = raw_base
				break
		if base.is_empty():
			return Result.failure("action:setup-airfield", "飞机只能落在本方空军基地或空军盒")
		if bool(unit.get("active", false)):
			var level := maxi(1, int((base as Dictionary).get("level", 1)))
			var airstrip := bool((base as Dictionary).get("airstrip", false))
			var active_count := 0
			for raw_id: Variant in state.get("units", {}):
				var other: Variant = (state.get("units", {}) as Dictionary)[raw_id]
				if raw_id == unit_id or not other is Dictionary:
					continue
				if str((other as Dictionary).get("kind", "")) == "aircraft" \
						and str((other as Dictionary).get("hex", "")) == hex \
						and bool((other as Dictionary).get("active", false)):
					active_count += 1
			if active_count >= Airbase.active_stack_limit(level, airstrip):
				return Result.failure("action:setup-air-capacity", "激活堆叠已达基地上限")
	var before := str(unit.get("hex", ""))
	var updated := unit.duplicate(true)
	updated["hex"] = hex
	if hex == "":
		updated["box"] = "air"
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[unit_id] = updated
	(patch.logs as Array).append("%s 初设移动 %s → %s" % [str(unit.get("name", unit_id)), before,
		hex if hex != "" else "空军盒"])
	return Result.success({"unitId": unit_id, "from": before, "to": hex, "patch": patch})


## 初设批量落位（含飞机批量入盒/上基地）：整批校验，任一单位不合法或容量不足则整批不落位。
static func plan_setup_move_batch(context: Dictionary, unit_ids: Array, hex: String) -> Dictionary:
	var state := Support.state_of(context)
	if not bool(context.get("setupOpen", false)):
		return Result.failure("action:setup-closed", "初设已完成")
	var actor := str(context.get("actor", ""))
	var ids: Array = []
	for raw: Variant in unit_ids:
		var id := str(raw)
		if id != "" and not ids.has(id):
			ids.append(id)
	if ids.is_empty():
		return Result.failure("action:setup-batch", "批量初设至少需要一枚单位")
	var units: Dictionary = state.get("units", {})
	var rows: Array = []
	var active_moving := 0
	for id: String in ids:
		var unit: Variant = units.get(id, null)
		if not unit is Dictionary:
			return Result.failure("action:setup-unit", "批量初设含不存在单位")
		var row: Dictionary = unit
		if str(row.get("side", "")) != actor:
			return Result.failure("action:setup-unit", "只能移动本方单位")
		if _setup_fixed(row):
			return Result.failure("action:setup-fixed", "固定初设不可改动")
		var aircraft: bool = str(row.get("kind", "")) == "aircraft"
		if hex == "" and not aircraft:
			return Result.failure("action:setup-area", "目的格不在初设范围内")
		if hex != "" and not Support.area_has(context, hex):
			return Result.failure("action:setup-area", "目的格不在初设范围内")
		if aircraft and hex != "":
			if _setup_air_base(state, hex, actor).is_empty():
				return Result.failure("action:setup-airfield", "飞机只能落在本方空军基地或空军盒")
			if bool(row.get("active", false)):
				active_moving += 1
		rows.append(row)
	if hex != "" and active_moving > 0:
		var base: Dictionary = _setup_air_base(state, hex, actor)
		var level := maxi(1, int(base.get("level", 1)))
		var airstrip := bool(base.get("airstrip", false))
		var active_at := 0
		for raw_id: Variant in units:
			if ids.has(str(raw_id)):
				continue
			var other: Variant = units[raw_id]
			if other is Dictionary and str((other as Dictionary).get("kind", "")) == "aircraft" \
					and str((other as Dictionary).get("hex", "")) == hex \
					and bool((other as Dictionary).get("active", false)):
				active_at += 1
		if active_at + active_moving > Airbase.active_stack_limit(level, airstrip):
			return Result.failure("action:setup-air-capacity", "激活堆叠超出基地上限，整批不落位")
	var patch := Support.base_patch()
	for row: Dictionary in rows:
		var updated := row.duplicate(true)
		updated["hex"] = hex
		if hex == "":
			updated["box"] = "air"
		(patch.unitUpserts as Dictionary)[str(row.get("id", ""))] = updated
		(patch.logs as Array).append("%s 初设批量移动 → %s" % [str(row.get("name", row.get("id", ""))),
			hex if hex != "" else "空军盒"])
	return Result.success({"unitIds": ids, "to": hex, "patch": patch})


static func _setup_air_base(state: Dictionary, hex: String, side: String) -> Dictionary:
	for raw_base: Variant in state.get("airBases", []):
		if raw_base is Dictionary and str((raw_base as Dictionary).get("hex", "")) == hex \
				and str((raw_base as Dictionary).get("side", "")) == side:
			return raw_base
	return {}


static func _setup_fixed(unit: Dictionary) -> bool:
	return bool(unit.get("setupFixed", false)) or bool(unit.get("fixedSetup", false))


## 初设：翻面（不检查阶段窗口）。
static func plan_setup_flip(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	if not bool(context.get("setupOpen", false)):
		return Result.failure("action:setup-closed", "初设已完成")
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or str(unit.get("side", "")) != str(context.get("actor", "")) \
			or str(unit.get("hex", "")) == "":
		return Result.failure("action:setup-unit", "只能翻动本方盘上单位")
	if _setup_fixed(unit):
		return Result.failure("action:setup-fixed", "固定初设不可改动")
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
	if _setup_fixed(unit):
		return Result.failure("action:setup-fixed", "固定初设不可改动")
	var reserve := not bool(unit.get("reserve", false))
	var updated := unit.duplicate(true)
	updated["reserve"] = reserve
	var patch := Support.base_patch()
	(patch.unitUpserts as Dictionary)[unit_id] = updated
	(patch.logs as Array).append("%s 初设%s预备" % [str(unit.get("name", unit_id)),
		"改为" if reserve else "取消"])
	return Result.success({"unitId": unit_id, "reserve": reserve, "patch": patch})