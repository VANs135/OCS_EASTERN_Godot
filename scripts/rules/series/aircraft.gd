extends RefCounted

const SeriesPhaseOrder := preload("res://scripts/rules/series/phase_order.gd")

## 条款：§14.1a 激活与非激活、§14.1b 军力损失、§14.1c 返航与返回基地、§14.1d 整备、
## §14.1f 天气、§14.1g 阶段、§14.11 基地转移。
## 只回答"飞机这一层"的事实；哪架机在哪个基地、是否激活由作品层盘面给。

## §14.1b — 每个飞机算子两点军力，损失第二点即摧毁。
const STEPS_PER_AIRCRAFT := 2
## §14.1g — 激活飞机可在移动、进击、反应三个阶段执行飞行任务。
const MISSION_PHASES := [SeriesPhaseOrder.MOVEMENT, SeriesPhaseOrder.EXPLOITATION, SeriesPhaseOrder.REACTION]
## §14.11 — 转场可用两倍印刷航程。
const TRANSFER_RANGE_MULTIPLIER := 2


static func steps_per_aircraft() -> int:
	return STEPS_PER_AIRCRAFT


## §14.1b — 减损面即已损失一点；再损一点（归零）就被摧毁。
static func destroyed_at_steps(steps: int) -> bool:
	return steps <= 0


## §14.1a — 友方基地格内的激活飞机可以无限期保持激活；非激活不能执行任务。
static func active_persists_indefinitely() -> bool:
	return true


static func can_do_mission(is_active: bool) -> bool:
	return is_active


## §14.1c — 执行任务或从空战返航须回距离内友方基地并变非激活。
## 例外只两条：成功拦截的战斗机、在正常距离内完成基地转移的战斗机。
static func return_inactive_after_mission() -> bool:
	return true


static func keeps_active_after(kind: String, intercept_won: bool = false,
		transfer_within_normal_range: bool = false) -> bool:
	if kind == "interception":
		return intercept_won
	if kind == "base-transfer":
		return transfer_within_normal_range
	return false


## §14.1c — 友方基地格内的空战中，空战前或空战中返航的飞机必须回该基地。
static func returns_to_same_hex_base() -> bool:
	return true


## §14.1d — 整备是飞机唯一需要或消耗补给的情形（具体次数与费用见 §15.1）。
static func refit_is_only_supply_cost() -> bool:
	return true


## §14.1f — 天气可以禁止飞行、甚至把任务限制在某些阶段。
static func weather_may_ban_flight() -> bool:
	return true


## §14.1f — 但在不能飞行的天气里，飞机仍可保持激活，也可以整备。
static func weather_never_blocks_active_or_refit() -> bool:
	return true


## §14.1g — 该阶段是否允许执行飞行任务。
static func mission_phase_ok(phase: String) -> bool:
	return MISSION_PHASES.has(phase)


static func mission_phases() -> Array:
	return MISSION_PHASES.duplicate()


## §14.11 — 转场的可用距离 = 两倍印刷航程。
static func transfer_range(printed_range: int) -> int:
	return maxi(0, printed_range) * TRANSFER_RANGE_MULTIPLIER


static func transfer_range_ok(distance: int, printed_range: int) -> bool:
	return distance >= 0 and distance <= transfer_range(printed_range)


## §14.11 — 战斗机只有在正常航程内转场才保持激活；超出正常航程即按 §14.1c 非激活。
static func transfer_keeps_active(is_fighter: bool, within_normal_range: bool) -> bool:
	return is_fighter and within_normal_range
