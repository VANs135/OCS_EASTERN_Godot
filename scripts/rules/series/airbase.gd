extends RefCounted

## 条款：§15.0a–d（空军基地）、§15.1（飞机整备）、§15.2a–f（简易机场）、§14.2a（活跃容量）、§14.8（卸载运力）、§3.3c（非战斗条目）
## 通规只回答"一个基地能整备几架、要几吨、能不能整备、防空几点、堆几架、能不能缩"；
## 哪座基地在哪个格、库存扣减与状态写入留在作品/剧本层。

## §15.0a — 一格内不得超过一个空军基地。
const PER_HEX := 1
## §15.0c — 空军基地等级永远不低于 1 级（简易机场同样）。
const MIN_LEVEL := 1
## §15.3 — 空军基地等级上限三级。
const MAX_LEVEL := 3
## §15.1B — 每座空军基地的整备费用固定 1T，与等级和架数无关。
const REFIT_COST := 1
## §15.1A — 每座基地每个整备阶段只整备一次。
const REFIT_PER_PHASE := 1


## §14.2a/§15.0bD — 基地内激活飞机的堆叠上限：4 + 等级。
static func active_capacity(level: int) -> int:
	return 4 + maxi(MIN_LEVEL, level)


## §15.0bD/§15.2D — 按是否简易机场给出的激活堆叠上限：普通基地 4+等级，简易机场固定 4。
static func active_stack_limit(level: int, is_airstrip := false) -> int:
	if is_airstrip:
		return 4
	return 4 + maxi(MIN_LEVEL, level)


## §14.8/§15.0bC — 每个移动环节可卸载的货载运力：等级×2T。
static func unload_capacity(level: int) -> int:
	return 2 * maxi(MIN_LEVEL, level)


## §15.2C — 简易机场的卸载上限固定 2T。
static func airstrip_unload_capacity() -> int:
	return 2


## §15.0bA/§15.2B — 每个整备阶段可整备的飞机数：等级×2；简易机场 1 架；减损飞机同样计一架。
static func refit_capacity(level: int, is_airstrip := false) -> int:
	if is_airstrip:
		return 1
	return 2 * maxi(MIN_LEVEL, level)


## §15.1B — 整备费用固定 1T（与等级、架数无关）。
static func refit_cost() -> int:
	return REFIT_COST


## §15.1A — 每座基地每阶段只能整备一次。
static func refit_once_per_phase(already_refit: bool) -> bool:
	return not already_refit


## §15.1C — 未抵消的敌方 ZOC 内不能整备。
static func refit_zoc_ok(in_unnegated_enemy_zoc: bool) -> bool:
	return not in_unnegated_enemy_zoc


## §15.1D — 天气从不禁止整备，也不妨碍飞机保持激活。
static func weather_allows_refit() -> bool:
	return true


## §15.1D — 天气从不把飞机踢成非激活。
static func weather_allows_active() -> bool:
	return true


## §15.0bB/§15.2F — 防空点数等于基地等级；简易机场不提供任何防空值。
static func flak_value(level: int, is_airstrip := false) -> int:
	if is_airstrip:
		return 0
	return maxi(MIN_LEVEL, level)


## §15.0a — 一格只能放一个基地；已有一个时不能再放。
static func may_place_here(existing_bases: int) -> bool:
	return existing_bases < PER_HEX


## §15.0c/§15.2E — 能否被缩减：简易机场既不能因伤害缩减也不能自愿缩减；等级不低于 1。
static func can_reduce(level: int, is_airstrip := false) -> bool:
	if is_airstrip:
		return false
	return level > MIN_LEVEL


## §15.3 — 空军基地无法改进到超过三级。
static func can_upgrade(level: int, is_airstrip := false) -> bool:
	var base := MIN_LEVEL if is_airstrip else level
	return base < MAX_LEVEL


## §15.0d — 空军基地从不需要追溯补给，也不承受损耗。
static func needs_trace_supply() -> bool:
	return false


## §15.0d — 空军基地不承受损耗。
static func takes_attrition() -> bool:
	return false
