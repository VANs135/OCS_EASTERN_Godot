extends RefCounted

## 条款：§14.9a–f（空运容量、货类、航程模式、卸载限额）。
## 通规只回答：三档航程模式各自的距离倍数与容量倍数、什么货能上机、
## 被空运的战斗单位能花多少 MA、每个基地每环节能卸多少。
## 谁装、装多少、卸哪格由作品层的状态机决定。

const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")

const AirBase := preload("res://scripts/rules/series/airbase.gd")

## §14.9e — 三档航程模式：
## A) 目标在 2 倍距离内，飞机在目的地空军基地变非激活（extended）；
## B) 目标在正常距离内，任务后返回正常距离内任一空军基地（normal）；
## C) 目标在半距离内，运输容量翻倍，任务后返回半距离内任一空军基地（double-capacity）。
const MODES := {
	"normal": {"range": 1.0, "capacity": 1, "stay": false},
	"double-capacity": {"range": 0.5, "capacity": 2, "stay": false},
	"extended": {"range": 2.0, "capacity": 1, "stay": true},
}

## §14.9c — 可空运的战斗单位步行 MA 上限。
const MAX_AIRLIFT_WALK_MA := 10


## §14.9e — 某一档模式的参数；未知模式返回空字典。
static func mode_limits(mode: String) -> Dictionary:
	var limits: Variant = MODES.get(mode)
	return limits if limits is Dictionary else {}


## §14.9e — 模式名归一化；未知名返回空串（调用方据此拒绝）。
static func normalize_mode(value: Variant) -> String:
	var mode := str(value)
	return mode if MODES.has(mode) else ""


## §14.9e — 该模式允许的最大任务距离（飞机航程 × 距离倍数）。
static func max_task_distance(mode: String, aircraft_range: int) -> int:
	var limits := mode_limits(mode)
	if limits.is_empty():
		return -1
	return int(floor(float(aircraft_range) * float(limits.get("range", 1.0))))


## §14.9e — 距离是否落在这档模式的范围内。
static func distance_ok(mode: String, distance: int, aircraft_range: int) -> bool:
	var limit := max_task_distance(mode, aircraft_range)
	return limit >= 0 and distance >= 0 and distance <= limit


## §14.9e — 容量倍数：半距离模式翻倍，其余一倍。
static func capacity_multiplier(mode: String) -> int:
	return int(mode_limits(mode).get("capacity", 0))


## §14.9e A) — 是否在目的地空军基地变非激活（而不是返航）。
static func stays_at_destination(mode: String) -> bool:
	return bool(mode_limits(mode).get("stay", false))


## §14.9a — 同一基地的运输机容量加总；容量以 1/2T 为粒度（1 = 1/2T）。
static func capacity_sum(capacities: Array) -> int:
	var total := 0
	for value: Variant in capacities:
		total += int(value)
	return total


## §14.9b — 1/2T 容量不能存着以后用、也不能自行取整成 1T（货物损失 §14.4g 例外）。
static func half_capacity_rounds_up(merges_with_another: bool) -> bool:
	return merges_with_another


## §14.9c — 补给点数可直接空运；战斗单位须在移动模式且步行 MA ≤ 10。
static func cargo_ok(is_sp: bool, in_movement_mode: bool, walk_mp: int) -> bool:
	if is_sp:
		return true
	return in_movement_mode and walk_mp >= 0 and walk_mp <= MAX_AIRLIFT_WALK_MA


## §14.9d — 被空运的战斗单位最多花一半 MA；反应阶段再折半（1/4）。
## 返回该阶段允许消耗的 MP。
static func airlifted_mp_allowance(walk_mp: int, phase: String) -> int:
	var half := int(floor(float(walk_mp) / 2.0))
	if phase == PhaseNames.REACTION:
		return int(floor(float(half) / 2.0))
	return half


## §14.9f — 每个基地每个移动环节的空运卸载限额 = 2T × 基地等级。
## 超出的部分只有在对应运输机留在目的地变非激活时才能卸。
static func unload_capacity(level: int) -> int:
	return AirBase.unload_capacity(level)


## §14.9f — 超额卸载是否有资格：留在目的地的运输机容量是否够覆盖超出部分。
static func over_capacity_allowed(excess: int, capacity_staying: int) -> bool:
	return excess > 0 and capacity_staying >= excess
