extends RefCounted

## 条款：§4.6（团级当量 RE）、§4.8a–§4.8c — 地面堆叠：每格上限取通规契约常量（战斗单位的印刷 RE 减步损），
## 非战斗算子免费堆叠。上限与超堆叠判定属于通规；作品/剧本如需覆盖，在自己的覆盖点调用本模块，
## 不在此处写作品名、剧本号或格号。

const Result := preload("res://scripts/core/result.gd")
const Constants := preload("res://scripts/rules/series/constants.gd")

const LIMIT_KEY := "stacking.combatReLimit"


## OCS v4.3 §4.8a — 堆叠上限取自通规契约常量（stacking.combatReLimit），本文件不写字面量。
static func limit() -> int:
	return int(Constants.value_of(LIMIT_KEY))


## OCS v4.3 §4.8a — 返回该方所有超过上限的格，附格号、合计 RE 与上限。
static func overstacked_hexes(state: Dictionary, side: String) -> Array:
	var max_re := limit()
	var hexes := {}
	var units := board_units(state)
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if unit.get("combat") != true or unit.side != side:
			continue
		var hex := str(unit.get("hex", ""))
		# 死人堆/已消灭单位不在盘面格内，不能形成超堆叠格。
		if hex == "" or unit.get("deadPile") == true:
			continue
		var re := unit_re(unit)
		if not hexes.has(hex):
			hexes[hex] = {"hex": hex, "re": 0.0, "limit": max_re}
		hexes[hex].re += re
	var illegal: Array = []
	for hex: String in hexes:
		if float(hexes[hex].re) > float(max_re):
			illegal.append(hexes[hex])
	return illegal


## OCS v4.3 §4.6 — 单位当前 RE：印刷 RE 减步损，最低为 0。
static func unit_re(unit: Dictionary) -> float:
	return maxf(0.0, float(unit.get("printedRe", 0.0)) - int(unit.get("stepsLost", 0)))


## OCS v4.3 §4.8a — 超堆叠格拥有者自选消灭单位，直到该格 ≤10 RE。
## 只允许消灭同一超堆叠格内、同方的战斗单位；可一次消灭多于最低需要量。
static func reduce(state: Dictionary, side: String, hex: String, unit_ids: Array) -> Dictionary:
	if hex == "":
		return Result.failure("overstack_hex", "请选择超堆叠格")
	if unit_ids.is_empty():
		return Result.failure("overstack_units", "请选择要消灭的单位")
	var target: Dictionary = {}
	for row: Dictionary in overstacked_hexes(state, side):
		if str(row.get("hex", "")) == hex:
			target = row
			break
	if target.is_empty():
		return Result.failure("overstack_target", "该格没有超堆叠")
	var units := board_units(state)
	var chosen := {}
	var removed := 0.0
	for raw_id: Variant in unit_ids:
		var unit_id := str(raw_id)
		if unit_id == "" or chosen.has(unit_id):
			return Result.failure("overstack_units", "消灭单位列表重复或为空")
		var unit: Dictionary = units.get(unit_id, {})
		if unit.is_empty() or str(unit.get("side", "")) != side:
			return Result.failure("overstack_units", "只能消灭本方单位")
		if str(unit.get("hex", "")) != hex or unit.get("deadPile") == true:
			return Result.failure("overstack_units", "只能消灭该超堆叠格内的单位")
		if unit.get("combat") != true:
			return Result.failure("overstack_units", "非战斗单位不计入堆叠，不能作为超堆叠消灭对象")
		var re := unit_re(unit)
		if re <= 0.0:
			return Result.failure("overstack_units", "零 RE 单位不能用于降低堆叠")
		chosen[unit_id] = true
		removed += re
	if float(target.get("re", 0.0)) - removed > float(limit()):
		return Result.failure("stacking_limit", "消灭后仍超过堆叠上限")
	var next: Dictionary = state.duplicate(true)
	var next_units := board_units(next)
	var destroyed_value: Variant = next.get("destroyedUnits", [])
	var destroyed: Array = []
	if destroyed_value is Array:
		destroyed = destroyed_value
	for unit_id: String in chosen:
		var unit: Dictionary = next_units[unit_id]
		unit["hex"] = ""
		unit["deadPile"] = true
		unit["outOfSupply"] = false
		unit["currentRe"] = 0
		unit["stepsLost"] = maxi(int(unit.get("stepsLost", 0)), int(unit.get("printedSteps", 1)))
		destroyed.append({"id": unit_id, "definition": str(unit.get("definition", "")),
			"side": str(unit.get("side", "")), "kind": str(unit.get("kind", "")),
			"cause": "overstack"})
	next["destroyedUnits"] = destroyed
	return Result.success(next)


## 盘面单位字典：08 等短剧本放在顶层 `units`，战役包放在 `opening.units`。
static func board_units(state: Dictionary) -> Dictionary:
	var top_value: Variant = state.get("units")
	if top_value is Dictionary:
		return top_value
	var opening_value: Variant = state.get("opening")
	if opening_value is Dictionary:
		var nested: Variant = (opening_value as Dictionary).get("units")
		if nested is Dictionary:
			return nested
	return {}


## OCS v4.3 §4.8a — 阶段收束前检查该方堆叠，返回首个超堆叠格的 rejection。
static func assert_phase_stacking(state: Dictionary, side: String) -> Dictionary:
	var illegal: Array = overstacked_hexes(state, side)
	if illegal.is_empty():
		return Result.success(state)
	var first: Dictionary = illegal[0]
	var re := float(first.re)
	var label := str(int(re)) if re == floorf(re) else str(re)
	return Result.failure("stacking_limit", "地面堆叠超过 %s 上限（%s/%d RE）" % [first.hex, label, first.limit])
