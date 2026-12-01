extends RefCounted

## 条款：§12.10a–§12.10h 部队储备；按当前存活 RE 计算。
static func recovery_per_level(current_re: float) -> float:
	return maxf(1.0, current_re) * 2.0
