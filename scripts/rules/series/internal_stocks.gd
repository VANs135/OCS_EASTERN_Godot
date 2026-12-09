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
