extends RefCounted

## 条款：§12.5a–§12.5g 燃料判定（作品/剧本中立）。
## 只回答「谁需要加油、谁是独立单位、谁是司令部、投送是否越阶段换格」；
## 付款、来源范围、标记写入与命令入口留在作品层。

const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")

const Constants := preload("res://scripts/rules/series/constants.gd")
const Hq := preload("res://scripts/rules/series/hq.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")


## 12.5a：战斗面 + 轮式/履带 MP + 本阶段未加油，才需要为移动付油。
## 传入 state 时按 `fueledPhase` 判阶段有效性；未传时沿用旧的两参调用口径。
static func needs_fuel(unit: Dictionary, side: String, state: Dictionary = {}) -> bool:
	var fueled: bool = unit.get("fueled") == true
	if fueled and not state.is_empty():
		fueled = has_phase_fuel(state, unit)
	return unit.get("combat") == true and str(unit.get("side", "")) == side \
		and UnitModel.is_fuel_mobility(unit.get("mobility", "")) and not fueled


## 12.5c(C)：无编队且印值 RE ≤ 1 的算子算独立单位。
## 缺 printedRe 的数据按"不独立"处理，与 TS `undefined <= 1` 为假一致。
static func is_independent(unit: Dictionary) -> bool:
	if not str(unit.get("formation", "")).is_empty():
		return false
	var printed: Variant = unit.get("printedRe")
	return (printed is int or printed is float) and int(printed) <= 1


static func is_headquarter(unit: Dictionary) -> bool:
	return Hq.is_headquarters(unit)


## 12.5c(C)：同一阶段同一司令部已从另一格投过油，则本阶段不能再投。
static func delivery_used_elsewhere(used: Variant, cursor: Dictionary, headquarters_hex: String) -> bool:
	if used == null or not used is Dictionary:
		return false
	var record: Dictionary = used
	var same_phase := int(record.get("turn", -1)) == int(cursor.get("turn", -2)) \
		and str(record.get("phasing", "")) == str(cursor.get("phasing", "")) \
		and str(record.get("phase", "")) == str(cursor.get("phase", ""))
	return same_phase and str(record.get("hex", "")) != headquarters_hex


## 12.5c(C)：单枚加油 1T（通规常量 fuel.singleUnitT）。
static func single_unit_tokens() -> int:
	return int(Constants.value_of("fuel.singleUnitT"))


## 12.5c(C)：单独单位燃料补给"只在当前阶段中有效"，所以先给阶段一个可比的标识：
## 回合 + 行动方 + 阶段 + 段。`lateTurnSegment`/`movementSegment` 让同阶段的
## 进击段与移动段分开算。
static func phase_key(state: Dictionary) -> String:
	var cursor: Dictionary = state.get("cursor", {})
	return "%d:%s:%s:%s" % [int(cursor.get("turn", state.get("turn", 0))),
		str(cursor.get("phasing", "")), str(cursor.get("phase", "")),
		str(state.get("lateTurnSegment", state.get("movementSegment", "")))]


## 12.5c(C)：带 `fueledPhase` 戳的油只在该阶段有效；编队油与指挥部油（12.5c-A/B）
## 持续到本方清理阶段，没有阶段戳（旧档亦然），这里一律当有效。
static func has_phase_fuel(state: Dictionary, unit: Dictionary) -> bool:
	if unit.get("fueled") != true:
		return false
	var stamp := str(unit.get("fueledPhase", ""))
	if stamp == "":
		return true
	return stamp == phase_key(state)


## 阶段交接时清掉已过期的单阶段油戳；无 `fueledPhase` 的批量油（12.5c-A/B）保持有效。
static func clear_expired_phase_fuel(state: Dictionary) -> void:
	var containers: Array = []
	var direct: Variant = state.get("units")
	if direct is Dictionary:
		containers.append(direct)
	var opening: Variant = state.get("opening")
	if opening is Dictionary and (opening as Dictionary).get("units") is Dictionary:
		containers.append((opening as Dictionary).get("units"))
	for raw_container: Variant in containers:
		var units: Dictionary = raw_container
		for raw_id: Variant in units:
			if not units[raw_id] is Dictionary:
				continue
			var unit: Dictionary = units[raw_id]
			if unit.get("fueled") != true:
				continue
			if str(unit.get("fueledPhase", "")) == "":
				continue
			if not has_phase_fuel(state, unit):
				unit.erase("fueled")
				unit.erase("fueledPhase")


## 12.5c(A–B)：批量油只能在现行动作序列的移动段买（非解冻、无在结算战斗/轰炸）。
static func bulk_window_open(kind: String, step_kind: String, phasing: String, phase: String,
		side: String, has_combat: bool, has_barrage: bool, ground: String, combat_targets: int) -> bool:
	if kind != "playing" or step_kind != "player-turn":
		return false
	var acting := phasing
	if phase == PhaseNames.REACTION:
		acting = "soviet" if phasing == "axis" else "axis"
	if acting != side or has_combat:
		return false
	if not [PhaseNames.MOVEMENT, PhaseNames.REACTION, PhaseNames.EXPLOITATION].has(phase):
		return false
	if ground == "thaw" or has_barrage:
		return false
	if phase == PhaseNames.EXPLOITATION and combat_targets > 0:
		return false
	return true


## 12.5c(A–B)：付款合计与不同油源数。
static func total_tokens(payments: Array) -> int:
	var total := 0
	for payment: Dictionary in payments:
		total += int(payment.get("tokens", 0))
	return total


static func distinct_sources(payments: Array) -> int:
	var seen := {}
	for payment: Dictionary in payments:
		seen[str(payment.get("dumpId", ""))] = true
	return seen.size()
