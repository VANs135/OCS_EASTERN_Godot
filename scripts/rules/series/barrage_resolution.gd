extends RefCounted

## 通规 §10.0 — 轰炸结算的纯判定：列位取列、密度、独立 RE 折算、列位修正与设施轰炸结果码解析。
## 轰炸表（columns/costs/matrix）一律由作品注入；掷骰、状态机与历史账本留在作品层。

const Result := preload("res://scripts/core/result.gd")
const Barrage := preload("res://scripts/rules/series/barrage.gd")

const FACILITY_CODE_PATTERN := "^(?:([12]) )?(?:(S|\\*) )?\\(([3-6])\\)$"


## §10.0 — 由强度取初始列位与该列补给费用；强度不足 1 或表列不匹配即失败。
static func column(table: Dictionary, strength: float) -> Dictionary:
	if not is_finite(strength) or strength < 1:
		return Result.failure("barrage_table", "轰炸强度至少为 1 点")
	var columns: Array = table.get("columns", [])
	var index := match_row_index(columns, int(roundi(strength)))
	if index < 0:
		return Result.failure("barrage_table", "轰炸强度无匹配列位")
	var costs: Array = table.get("costs", [])
	var cost: int = int(costs[index]) if index < costs.size() else 0
	if cost <= 0:
		return Result.failure("barrage_table", "轰炸表补给费用无效")
	return Result.success({"initialColumn": index, "cost": cost})


## §10.0b / R-10 — 轰炸密度按实际 RE 累计；只有单个多步单位或多单位编队
## 才在合并后封顶 3 RE，其他单位按实际 RE。小数 RE 不得截断。
static func density(units: Array) -> float:
	var formations := {}
	var total := 0.0
	for entry: Dictionary in units:
		var re := maxf(0.0, float(entry.get("re", 0.0)))
		var formation := str(entry.get("formation", ""))
		if formation != "":
			formations[formation] = float(formations.get(formation, 0.0)) + re
		elif entry.get("multiStep", false) == true:
			total += minf(re, 3.0)
		else:
			total += re
	for re: float in formations.values():
		total += minf(re, 3.0)
	return total


## §10.0c — 独立 RE 炮兵按实射 RE/印刷 RE 折算强度；超出可用 RE 即失败。
## HR-7 可选（options.artilleryFactors）：非独立炮兵可用 firingFactors 只打部分轰炸值以省补给；
## 独立 RE 炮兵已经按 RE 收缩（§10.0c），不允许再叠一层因子，避免双重折减。
static func volley_strength(batteries: Array, options: Dictionary = {}) -> Dictionary:
	var strength := 0.0
	var fired: Array = []
	var allow_factors: bool = options.get("artilleryFactors", false) == true
	for battery: Dictionary in batteries:
		var remaining: int = (int(battery.get("remainingSteps", 0)) \
			if battery.get("independentRe") == true else 1) - int(battery.get("usedRe", 0))
		var firing: Variant = battery.get("firingRe")
		var firing_re: int = remaining if firing == null else int(firing)
		if firing_re < 1 or firing_re > remaining:
			return Result.failure("barrage_battery", "选择未使用过的可用炮兵 RE")
		var factors: Variant = battery.get("firingFactors")
		if factors != null and not allow_factors:
			return Result.failure("barrage_battery", "未启用 HR-7，炮兵必须打满全部轰炸值")
		if factors != null:
			if battery.get("independentRe") == true:
				return Result.failure("barrage_battery", "独立 RE 炮兵按 RE 选择发射量，不再另选因子")
			var total := int(battery.get("strength", 0))
			if not (factors is int or factors is float) or int(factors) < 1 or int(factors) > total:
				return Result.failure("barrage_battery", "选择 1 到印刷轰炸值之间的因子")
			strength += float(int(factors)) * float(battery.get("barrageFactor", 1))
			fired.append({"id": battery.get("id"), "re": firing_re, "factors": int(factors)})
			continue
		var divisor: int = int(battery.get("printedRe", 1)) if battery.get("independentRe") == true else 1
		strength += float(battery.get("strength", 0)) * float(firing_re) / float(divisor) \
			* float(battery.get("barrageFactor", 1))
		fired.append({"id": battery.get("id"), "re": firing_re})
	return Result.success({"strength": strength, "batteries": fired})


## §10.0b–e — 列位修正：密度、地形、环形工事、观察员、战略目标、近距空袭。
## facts 键：density、hedgehog、terrain、spotter、strategicBomber、strategicTarget、air{shortRange}。
static func shifts(facts: Dictionary) -> Dictionary:
	var density := float(facts.get("density", 0.0))
	var hedgehog: int = int(facts.get("hedgehog", 0))
	var terrain := str(facts.get("terrain", ""))
	var density_shift: float
	if density <= 1.0:
		density_shift = -1.0
	elif density <= 3.0:
		density_shift = 0.0
	else:
		density_shift = minf(ceil(density) - 3.0, 4.0)
	var terrain_shift: float
	if terrain == "Open":
		terrain_shift = 0.0
	elif terrain == "Extr Close":
		terrain_shift = -2.0
	else:
		terrain_shift = -1.0
	var spotter_shift := float(Barrage.spotter_column_shift({
		"has_spotter": facts.get("spotter", false) == true,
		"strategic_bomber": facts.get("strategicBomber") == true}))
	var air: Variant = facts.get("air")
	return {
		"density": density_shift,
		"terrain": terrain_shift,
		"hedgehog": -1.0 if hedgehog > 0 else 0.0,
		"spotter": spotter_shift,
		"strategicTarget": 3.0 if facts.get("strategicTarget") == true else 0.0,
		"shortRange": 1.0 if (air is Dictionary and air.get("shortRange") == true) else 0.0,
	}


## 列位修正合计（四舍五入取整）。
static func shift_sum(values: Dictionary) -> int:
	var total := 0.0
	for key: String in values:
		total += float(values[key])
	return int(roundi(total))


## §10.0a — 轰炸表结果码解析：`-` / `DG` / `#` / `1/2` / `[1/2]`。
## facts 键：hedgehogLevel、kind（artillery/air）、hasSpotter、strategicBomber、halfDie。
## 返回 {dg, stepLosses, needsHalfDie, rule}；缺省 halfDie 且需要取整骰时 needsHalfDie=true。
static func outcome_code(code: String, facts: Dictionary = {}) -> Dictionary:
	var trimmed := code.strip_edges()
	if trimmed == "-":
		return Result.success({"dg": false, "stepLosses": 0, "needsHalfDie": false, "rule": "10.0a"})
	if trimmed == "DG":
		return Result.success({"dg": true, "stepLosses": 0, "needsHalfDie": false, "rule": "10.0a"})
	var bracketed := trimmed.begins_with("[")
	if bracketed or trimmed == "1/2":
		var hedgehog: int = int(facts.get("hedgehogLevel", 0))
		var kind: String = str(facts.get("kind", "artillery"))
		var has_spotter: bool = facts.get("hasSpotter", true) != false
		var strategic: bool = facts.get("strategicBomber", false) == true
		var direct: bool = bracketed and (hedgehog >= 3 or kind == "air" or not has_spotter or strategic)
		if direct:
			return Result.success({"dg": true, "stepLosses": 0, "needsHalfDie": false, "rule": "10.0a"})
		var die: Variant = facts.get("halfDie")
		if die == null:
			return Result.success({"dg": true, "stepLosses": 0, "needsHalfDie": true, "rule": "10.0a"})
		var face: int = int(die)
		if face < 1 or face > 6:
			return Result.failure("barrage_table", "取整骰应为 1–6")
		return Result.success({"dg": true, "stepLosses": 1 if face >= 4 else 0, "needsHalfDie": false,
			"halfDie": face, "rule": "10.0a"})
	var digits: String = trimmed.trim_prefix("[").trim_suffix("]")
	if not digits.is_valid_int() or int(digits) <= 0:
		return Result.failure("barrage_table", "无法解析轰炸结果码：%s" % code)
	return Result.success({"dg": true, "stepLosses": int(digits), "needsHalfDie": false, "rule": "10.0a"})


## §10.0 设施轰炸（空军基地/运输破坏）结果码：`1 S (4)` 类；无效码返回失败。
static func facility_code(code: String) -> Dictionary:
	var found: Variant = RegEx.create_from_string(FACILITY_CODE_PATTERN).search(code)
	if found == null:
		return Result.failure("barrage_table", "设施轰炸表结果码无效：%s" % code)
	var damage := 0
	if found.get_string(1) != "":
		damage = int(found.get_string(1))
	return Result.success({"damage": damage, "trainbusting": found.get_string(2) != "",
		"aircraftLossAt": int(found.get_string(3))})


## 在列位标签表里找 value 落在的区间下标；越界返回 -1。
## 标签写法：`3`、`2-3`、`4+`（或 `4 or more`）、`3 or less`。
static func match_row_index(rows: Array, value: int) -> int:
	for index: int in rows.size():
		var span := numeric_range(str(rows[index]))
		if span.is_empty():
			continue
		if value >= float(span.get("min", 0)) and value <= float(span.get("max", 0)):
			return index
	return -1


## 列位标签 → {min, max}；无法解析返回空字典。
static func numeric_range(label: String) -> Dictionary:
	var found: Variant = RegEx.create_from_string("^(\\d+)$").search(label)
	if found:
		return {"min": float(found.get_string(1)), "max": float(found.get_string(1))}
	found = RegEx.create_from_string("^(\\d+)-(\\d+)$").search(label)
	if found:
		return {"min": float(found.get_string(1)), "max": float(found.get_string(2))}
	found = RegEx.create_from_string("^(\\d+)(?:\\+\\s*|\\s+or\\s+more)$").search(label)
	if found:
		return {"min": float(found.get_string(1)), "max": INF}
	found = RegEx.create_from_string("^(\\d+)\\s+or\\s+less$").search(label)
	if found:
		return {"min": -INF, "max": float(found.get_string(1))}
	return {}
