extends RefCounted

## 条款：§12.10a–§12.10h 部队储备；Low 每单位 2T。
## 多军力单位按当前存活 RE 数计，而不是按 RE × 2T：
## 2 RE Low 2T、3 RE Low 3T；Exhausted 为 Low 的两倍。
static func recovery_per_level(current_re: float) -> float:
	return maxf(2.0, current_re)


## §12.10b/e：兼容战役记录曾用的数字档和盘面使用的标记名。
static func missing_levels(marker: Variant) -> int:
	if marker is int or marker is float:
		return int(marker) if marker == 1 or marker == 2 else 0
	if str(marker) == "exhausted":
		return 2
	if str(marker) == "low":
		return 1
	return 0


## §12.10eC：精确恢复一档或两档；-1 表示付款不足或超过当前缺少的档数。
static func missing_levels_after_recovery(missing_levels: int, current_re: float, paid: int) -> int:
	if missing_levels < 1 or missing_levels > 2:
		return -1
	var base := recovery_per_level(current_re)
	if paid == base:
		return missing_levels - 1
	if missing_levels == 2 and paid == base * 2:
		return 0
	return -1


## §12.10e：恢复某一档所需的 T。多军力单位按当前存活 RE 数（最低 2T）；Exhausted 为 Low 的两倍。
static func recovery_cost(marker: Variant, current_re: float, multi_step: bool) -> int:
	var levels := missing_levels(marker)
	if levels <= 0:
		return 0
	var base := int(roundf(recovery_per_level(current_re))) if multi_step else 2
	if base < 2:
		base = 2
	return base * levels


## §12.10e：按可用 T 规划整批恢复（保持传入顺序，纯函数）。
## units 行：{id, marker, currentRe, multiStep, canDraw}。
## 不足全额时：按顺序能满则满、Exhausted 够 Low 先降 Low；不足的记 unmet；
## 有可恢复单位时必须耗尽现有全部 T（剩余记 wastedT）；没有可恢复单位时不浪费。
static func plan_recovery(units: Array, available_t: int) -> Dictionary:
	var pool: int = maxi(0, available_t)
	var eligible: Array = []
	for raw: Variant in units:
		if raw is Dictionary and bool((raw as Dictionary).get("canDraw", false)):
			eligible.append(raw)
	if eligible.is_empty():
		return {"recoveries": [], "unmet": units.duplicate(true), "spentT": 0, "wastedT": 0,
			"appliedT": 0}
	var full_total := 0
	for raw: Variant in eligible:
		var row: Dictionary = raw
		full_total += recovery_cost(row.get("marker", ""), float(row.get("currentRe", 0.0)),
			bool(row.get("multiStep", false)))
	var recoveries: Array = []
	var unmet: Array = []
	if pool >= full_total:
		for raw: Variant in units:
			var row: Dictionary = raw
			if not bool(row.get("canDraw", false)):
				unmet.append(row.duplicate(true))
				continue
			var cost := recovery_cost(row.get("marker", ""), float(row.get("currentRe", 0.0)),
				bool(row.get("multiStep", false)))
			recoveries.append({"id": str(row.get("id", "")), "from": _marker_name(row.get("marker", "")),
				"to": "ready", "costT": cost})
		return {"recoveries": recoveries, "unmet": unmet, "spentT": full_total, "wastedT": 0,
			"appliedT": full_total}
	var remaining := pool
	var applied := 0
	for raw: Variant in units:
		var row: Dictionary = raw
		if not bool(row.get("canDraw", false)):
			unmet.append(row.duplicate(true))
			continue
		var marker := _marker_name(row.get("marker", ""))
		var re := float(row.get("currentRe", 0.0))
		var multi := bool(row.get("multiStep", false))
		var full := recovery_cost(marker, re, multi)
		var low := recovery_cost("low", re, multi)
		if full > 0 and remaining >= full:
			recoveries.append({"id": str(row.get("id", "")), "from": marker, "to": "ready",
				"costT": full})
			remaining -= full
			applied += full
		elif marker == "exhausted" and remaining >= low:
			recoveries.append({"id": str(row.get("id", "")), "from": marker, "to": "low",
				"costT": low})
			remaining -= low
			applied += low
		else:
			unmet.append(row.duplicate(true))
	return {"recoveries": recoveries, "unmet": unmet, "spentT": pool, "wastedT": pool - applied,
		"appliedT": applied}


static func _marker_name(marker: Variant) -> String:
	match missing_levels(marker):
		1: return "low"
		2: return "exhausted"
		_: return "ready"
