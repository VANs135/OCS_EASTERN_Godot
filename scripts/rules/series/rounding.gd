extends RefCounted

## 条款：§4.1 取整规则、§4.2 小数、§4.3 效果的累计。
## 通规只提供三种纯数值口径：半进位取整、先合并后取整、修正累乘。
## 具体在哪一步取整（战斗比、轰炸列、运输容量）由各判定模块按自己的条文决定，
## 本模块不替它们决定取整时机。

## §4.1 — 小数部分 < 0.5 向下、≥ 0.5 向上。
static func round_half_up(value: float) -> int:
	if value < 0.0:
		return -int(floor(-value + 0.5))
	return int(floor(value + 0.5))


## §4.1 — 值本身是否正好落在半格上（.5 必须进位，不能"四舍六入五成双"）。
static func is_half(value: float) -> bool:
	return absf(value - floor(value) - 0.5) < 0.000001


## §4.2 — 同类数值先合并、再取整（轰炸值取列走这条）。
static func sum_then_round(values: Array) -> int:
	var total := 0.0
	for value: Variant in values:
		total += float(value)
	return round_half_up(total)


## §4.2 — 移动力上限的小数永远不取整；调用方据此保留印刷的 1/2 MP。
static func mp_limit_keeps_fraction(value: float) -> float:
	return value


## §4.2 — 攻防比只在最终确定比值时取整，双方战斗值在合并前不取整。
## 返回按 §4.1 取整后的比值；守方为 0 时返回 INF，双方为 0 时返回 0。
static func ratio(attack: float, defend: float) -> float:
	if defend == 0.0:
		return INF if attack > 0.0 else 0.0
	if attack == 0.0:
		return 0.0
	# 守方更强时取倒数再取整，保证 1:2 得到 0.5、1:3 得到 0.33，与战斗取列口径一致。
	if defend > attack:
		return 1.0 / float(round_half_up(defend / attack))
	return float(round_half_up(attack / defend))


## §4.3 — 多种修正累乘（战斗值因地形减半、又因补给减半 → 1/4）。
static func accumulate(base: float, factors: Array) -> float:
	var value := base
	for factor: Variant in factors:
		value *= float(factor)
	return value


## §4.3 — 累乘后再按 §4.1 取整。
static func accumulate_rounded(base: float, factors: Array) -> int:
	return round_half_up(accumulate(base, factors))
