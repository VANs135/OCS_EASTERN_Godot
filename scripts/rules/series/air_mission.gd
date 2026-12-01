extends RefCounted

## 条款：§14.2a–§14.2f（飞机堆叠与任务流程）、§14.4a–§14.4g（防空）。
## 通规只回答：一次任务最多几架、任务在哪个环节结算、防空是否影响该类任务、
## 巡逻区半径、防空掷骰是否命中、损失后的载货容量。盘面（哪格有基地、谁激活、
## 货载与掷骰流）由作品层注入。

## §14.2a — 最多四架激活飞机可一起执行同一次任务。
const MAX_AIRCRAFT_PER_MISSION := 4

const AirBase := preload("res://scripts/rules/series/airbase.gd")

## §14.2e — 任务在哪个环节结算：轰炸类在轰炸环节，其余在移动环节。
const MISSION_SEGMENTS := {
	"barrage": "barrage", "strafing": "barrage", "trainbusting": "barrage",
	"interception": "movement", "fighter-sweep": "movement", "hip-shoot": "movement",
	"base-transfer": "movement", "transport": "movement", "air-drop": "movement",
}

## §14.4c — 巡逻区从拥有激活战斗机的空军基地向各方向延伸 10 格。
const PATROL_ZONE_RANGE := 10

## §14.4e — 防空掷两骰，修正后 ≥11 才造成一点军力损失。
const FLAK_HIT_THRESHOLD := 11

## §14.4a — 始终受防空影响的任务（低空扫射在作品里叫 hip-shoot）。
const FLAK_ALWAYS := ["barrage", "hip-shoot", "strafing", "trainbusting"]
## §14.4a — 只有在敌巡逻区内才受防空影响的任务。
const FLAK_IN_PATROL_ZONE := ["transport", "air-drop", "base-transfer"]


## §14.2a — 一次任务可带的飞机上限；已在任务中的飞机随之计入。
static func mission_aircraft_limit() -> int:
	return MAX_AIRCRAFT_PER_MISSION


## §14.2a — 空军基地可容纳的激活飞机 = 4 + 等级（容量本体在 airbase.gd，这里只委托）。
static func active_base_capacity(level: int) -> int:
	return AirBase.active_capacity(level)


## §14.2a — 基地内激活飞机是否已满（非激活飞机不计）。
static func base_active_ok(level: int, active_aircraft: int) -> bool:
	return active_aircraft < active_base_capacity(level)


## §14.2e — 任务结算环节；未知任务返回空串。
static func mission_segment(kind: String) -> String:
	return str(MISSION_SEGMENTS.get(kind, ""))


## §14.2e — 同一个飞机不能执行多种任务，且每个阶段只能执行一次任务。
static func mission_once_per_phase(missions_this_phase: int) -> bool:
	return missions_this_phase <= 0


## §14.4a — 该类任务是否受防空影响：轰炸/低空扫射/运输破坏始终受；空运/空投/基地转移
## 只在敌巡逻区内受；战机扫荡与拦截永不受。
static func flak_affects(kind: String, in_patrol_zone: bool) -> bool:
	if kind in FLAK_ALWAYS:
		return true
	if kind in FLAK_IN_PATROL_ZONE:
		return in_patrol_zone
	return false


## §14.4c — 巡逻区半径 10 格；只有拥有至少一架激活战斗机的基地才建巡逻区。
static func in_patrol_zone(distance_to_base: int, base_has_active_fighter: bool) -> bool:
	if not base_has_active_fighter:
		return false
	return distance_to_base >= 0 and distance_to_base <= PATROL_ZONE_RANGE


## §14.4e — 防空结算：两骰合计加修正后 ≥11 命中，否则防空无效。
static func flak_hits(dice: Array, modifier := 0) -> bool:
	if dice.size() < 2:
		return false
	return int(dice[0]) + int(dice[1]) + int(modifier) >= FLAK_HIT_THRESHOLD


## §14.4f — 命中后由任务损失表选哪一架挨打；减损的飞机用减后的数值继续任务。
static func flak_loss_is_destroyed(reduced_before: bool) -> bool:
	return reduced_before


## §14.4g — 载货容量随军力损失减半，取整按有利于货物存留（1T → 1/2T 仍按 1T 算）。
static func cargo_capacity_after_loss(capacity: int, step_lost: bool) -> int:
	if not step_lost:
		return capacity
	if capacity <= 1:
		return capacity
	return int(ceil(float(capacity) / 2.0))
