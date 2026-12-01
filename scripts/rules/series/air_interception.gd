extends RefCounted

## 条款：§14.2b、§14.3d（空战前主动返航）、§14.5（拦截）、§14.6（战机扫荡）。
## 只给判定；候选枚举要读盘面（基地、激活机、任务格），由作品层按 Board 契约供数。

const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")

const AirMission := preload("res://scripts/rules/series/air_mission.gd")


## §14.5 — 只有"会受防空影响"的任务才能被拦截，且任务格必须落在巡逻区内。
## 巡逻区是否覆盖由调用方用 §14.4c 的 `in_patrol_zone` 判好再传进来。
static func interceptable(kind: String, target_in_patrol_zone: bool) -> bool:
	if not AirMission.flak_affects(kind, true):
		return false
	return target_in_patrol_zone


## §14.5 — 一个任务只能被拦截一次。
static func may_intercept_again(already_intercepted: bool) -> bool:
	return not already_intercepted


## §14.5 — 拦截由单独一架战斗机执行，且不强制。
static func interceptor_count() -> int:
	return 1


## §14.5 — 拦截永远不会因天气规则或阶段限制被禁止。
static func interception_never_banned() -> bool:
	return true


## §14.5 — 拦截失败：回起飞的基地并变非激活。
static func interceptor_keeps_active(won: bool) -> bool:
	return won


## §14.5 — 拦截获胜的飞机不算"执行过任务"，同一阶段可再拦截别的任务。
static func interceptor_counts_as_mission() -> bool:
	return false


## §14.2b/§14.3d — 空战开始前可让某些飞机主动返航以避免空战，但至少留一架保持激活应战。
static func voluntary_return_ok(remaining_active: int) -> bool:
	return remaining_active >= 1


## §14.6 — 战机扫荡在移动环节进行。
static func sweep_segment() -> String:
	return PhaseNames.MOVEMENT


## §14.6 — 目标格必须有激活的敌方飞机。
static func sweep_target_ok(enemy_active_aircraft: int) -> bool:
	return enemy_active_aircraft > 0


## §14.6 — 同一环节内同一格可以被任意次扫荡。
static func sweep_hex_reusable() -> bool:
	return true


## §14.6 — 无论胜负，扫荡机在空战轮结束后返航，按 §14.1c 变非激活。
static func sweep_returns_inactive() -> bool:
	return true


## §14.6 — 因此每次扫荡用一架战斗机就够，多派无收益。
static func sweep_aircraft_per_mission() -> int:
	return 1
