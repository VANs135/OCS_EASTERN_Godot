extends RefCounted

## 条款：§14.2a–§14.2f（飞机堆叠与任务流程）、§14.4a–§14.4g（防空）、§14.1e（战略轰炸机限制）、§14.7a–§14.7d（轰炸与低空扫射）。
## 通规只回答：一次任务最多几架、任务在哪个环节结算、防空是否影响该类任务、
## 巡逻区半径、防空掷骰是否命中、损失后的载货容量。盘面（哪格有基地、谁激活、
## 货载与掷骰流）由作品层注入。

const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")

## §14.2a — 最多四架激活飞机可一起执行同一次任务。
const MAX_AIRCRAFT_PER_MISSION := 4

const AirBase := preload("res://scripts/rules/series/airbase.gd")

## §14.2e — 任务在哪个环节结算：轰炸类在轰炸环节，其余在移动环节。
const MISSION_SEGMENTS := {
	"barrage": "barrage", "strafing": PhaseNames.MOVEMENT, "trainbusting": "barrage",
	"interdiction": "barrage",
	"interception": PhaseNames.MOVEMENT, "fighter-sweep": PhaseNames.MOVEMENT, "hip-shoot": PhaseNames.MOVEMENT,
	"base-transfer": PhaseNames.MOVEMENT, "transport": PhaseNames.MOVEMENT, "air-drop": PhaseNames.MOVEMENT,
}

## §14.4c — 巡逻区从拥有激活战斗机的空军基地向各方向延伸 10 格。
const PATROL_ZONE_RANGE := 10

## §14.4e — 防空掷两骰，修正后 ≥11 才造成一点军力损失。
const FLAK_HIT_THRESHOLD := 11

## §14.4a — 始终受防空影响的任务（低空扫射在作品里叫 hip-shoot）。
const FLAK_ALWAYS := ["barrage", "hip-shoot", "strafing", "trainbusting", "interdiction"]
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
## §10.2b/§14.7c — 近距离轰炸：全部任务飞机都在起飞基地 10 格内才成立。
const CLOSE_RANGE_HEXES := 10


## §14.1eA — 战略轰炸机的轰炸永远视为没有观察员。
static func strategic_bomber_has_observer() -> bool:
	return false


## §14.1eB/§14.7d — 战略轰炸机永远不能低空扫射，也不能执行反舰轰炸。
static func strategic_bomber_can_strafe() -> bool:
	return false


## §14.1eC/§14.7c — 战略轰炸机永远不获得近距离轰炸横移。
static func strategic_bomber_gets_close_range() -> bool:
	return false


## §14.7d-B — 低空扫射只能由单独一架飞机执行，且该国籍须在专规里具备此能力。
static func can_strafe(is_strategic_bomber: bool, aircraft_count: int, has_national_capability: bool) -> bool:
	if is_strategic_bomber or not has_national_capability:
		return false
	return aircraft_count == 1


## §10.2b/§14.7c — 所有飞机都在起飞基地 10 格以内时才有近距离横移；战略轰炸机永远没有。
static func close_range_bonus_ok(max_distance_from_takeoff: int, is_strategic_bomber: bool) -> bool:
	if is_strategic_bomber:
		return false
	return max_distance_from_takeoff >= 0 and max_distance_from_takeoff <= CLOSE_RANGE_HEXES


## §14.7a — 空军轰炸永远不能与火炮或舰船合并；轰炸本身不消耗补给。
static func combines_with_guns() -> bool:
	return false


## §14.7a — 空军轰炸从不需要任何补给消耗。
static func bombing_supply_cost() -> int:
	return 0


## §14.7/§14.7dA — 常规轰炸每阶段对同一格只能一次；低空扫射不计入该限制。
static func bombing_hex_limit_per_phase(kind: String) -> int:
	if kind == "hip-shoot" or kind == "strafing":
		return -1
	return 1

## §10.2a — 空军轰炸在轰炸环节把飞机放在目标格上结算；结算后必须返基地并立即非激活。
static func air_barrage_deactivates_after() -> bool:
	return true


## §10.2a — 执行轰炸的飞机先吃拦截（§14.5）与防空（§14.4）。
static func air_barrage_preceded_by_interception_and_flak() -> bool:
	return true


## §14.4e 表 17-3 — 防空修正合计。输入：aircraftCount / targetHasHQ / airBaseLevel /
## baseIsAirstrip / printedFlakValue / inEnemyPatrolZone / missionHasFighter /
## trainbustingInPatrolZone。
static func flak_drm(input: Dictionary) -> int:
	var drm := 0
	if int(input.get("aircraftCount", 0)) >= 3:
		drm += 1
	if bool(input.get("targetHasHQ", false)):
		drm += 1
	if not bool(input.get("baseIsAirstrip", false)):
		drm += maxi(0, int(input.get("airBaseLevel", 0)))
	drm += int(input.get("printedFlakValue", 0))
	if bool(input.get("inEnemyPatrolZone", false)):
		drm += 1 if bool(input.get("missionHasFighter", false)) else 2
	if bool(input.get("trainbustingInPatrolZone", false)):
		drm += 1
	return drm


## §14.10d 表 17-4 — 空运/空投成功率门槛：Friendly+Clear 5 / Friendly+Closed 6 /
## Enemy+Clear 6 / Enemy+Closed 7。
static func air_transport_threshold(friendly: bool, closed: bool) -> int:
	if friendly:
		return 6 if closed else 5
	return 7 if closed else 6


## §14.10d — 单个战斗单位或 1T 补给分别掷 2d6；空投方修正由 context.airdropSideDrm(side) 注入
## （OCS 表：部分阵营空投 −1）、滑翔机 +1、可选地形修正 optionalTerrainDrm；修正后 ≥ 门槛即成功。
static func air_transport_success(dice_total: int, friendly: bool, closed: bool,
		airdrop_side_drm := 0, glider := false, optional_terrain_drm := 0) -> Dictionary:
	var threshold := air_transport_threshold(friendly, closed)
	var drm := int(airdrop_side_drm)
	if glider:
		drm += 1
	drm += int(optional_terrain_drm)
	var modified := int(dice_total) + drm
	return {"success": modified >= threshold, "threshold": threshold,
		"modified": modified, "drm": drm}
