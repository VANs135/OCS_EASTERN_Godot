extends RefCounted

## 条款：§9.12–§9.12g — 撤退与战后推进的通规判定。
## 原文要点：撤退格数等于剩余选项数且终点直线距离须等于该格数（9.12）；第二步进格即 DG（9.12a）；
## MA 为 0 可先切移动面、任何模式都动不了的单位被摧毁（9.12b）；可跟随的只有未参战战斗单位与编内卡车（9.12d）；
## 进敌方 ZOC 即 DG 且同格友方战斗单位同 DG、堆内原有 DG 单位损失一点军力（9.12e）；
## 不可穿越战斗开始时含敌方战斗单位的格（9.12f）；战后推进只有花过战斗补给的单位才可、攻击方选撤退则不可（9.12g）。
## 作品层负责盘面事实（哪格有 ZOC、谁在原格、剩余选项、补给是否已付）与本格结算顺序。

const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")

## §9.12 — "完整撤退距离"等于剩余选项数。
static func full_retreat_distance(options_remaining: int) -> int:
	return maxi(0, options_remaining)


## §9.12 — 终点与出发格的直线距离必须正好等于撤退格数（路径可曲折，终点不许偏）。
static func end_distance_ok(origin: String, end: String, distance: int) -> bool:
	if distance <= 0:
		return false
	return HexGrid.distance(origin, end) == distance


## §9.12 — 路径终点满足完整撤退距离；空路径或距离为 0 时不成立。
static func path_ends_at_distance(origin: String, path: Array, distance: int) -> bool:
	if path.is_empty():
		return false
	return end_distance_ok(origin, str(path[path.size() - 1]), distance)


## §9.12a — 撤退满两格以上时，战斗单位在进入第二个格的瞬间承受一次 DG。
static func dg_on_step(step_index: int, has_combat_unit: bool) -> bool:
	return step_index == 1 and has_combat_unit


## §9.12a/§9.12e — 本格是否要让整格失序：进敌方 ZOC（不可抵消、不受地形影响），或触发第二步 DG。
static func hex_takes_dg(enters_ezoc: bool, step_index: int, has_combat_unit: bool) -> bool:
	return enters_ezoc or dg_on_step(step_index, has_combat_unit)


## §9.12b — MA 为 0 的单位可以在撤退前切换到移动模式。
static func may_switch_to_move_before_retreat(allowance: int) -> bool:
	return allowance == 0


## §9.12b — 任何模式下都不可移动的单位被迫撤退时直接摧毁（也不能战后推进）。
static func destroyed_if_immobile(can_move_in_any_mode: bool) -> bool:
	return not can_move_in_any_mode


## §9.12c — 撤退可按整堆或分散；"向后方撤退"的具体方向允许通融，除以避免损失为目的。
static func may_split_retreat() -> bool:
	return true


## §9.12d — 可跟随的只有未参加战斗的战斗单位与编内卡车；
## 舰船、飞机、港口、环形工事、非编内卡车的运输点数与补给站必须留在原格。
static func may_follow(facts: Dictionary) -> bool:
	if facts.get("participated") == true:
		return false
	if facts.get("isOrganicTruck") == true:
		return true
	if facts.get("combat") == true:
		return true
	return false


## §9.12d — 编内卡车不能脱离战斗单位单独撤退（15.0 的随队口径，撤退处同样适用）。
static func truck_alone_illegal(has_organic_truck: bool, has_combat_unit: bool) -> bool:
	return has_organic_truck and not has_combat_unit


## §9.12e — 撤退进入敌方 ZOC 时，该单位立即 DG'''.Replace("''","")
## §9.12e — 撤退进入敌方 ZOC 时，该单位立即 DG，且同格全部友方战斗单位一起 DG。
static func ezoc_takes_dg(enters_ezoc: bool, has_combat_unit: bool) -> bool:
	return enters_ezoc and has_combat_unit


## §9.12e — 堆进 ZOC 之前就有 DG 单位时，整堆损失一点军力（由拥有者从该堆 DG 单位里选承受）。
static func ezoc_stack_loses_step(enters_ezoc: bool, had_disorganized_unit: bool) -> bool:
	return enters_ezoc and had_disorganized_unit


## §9.12f — 不可穿越在战斗开始时含敌方战斗单位的格（含被损失/选项腾空的格）。
static func entry_blocked(starts_with_enemy_combat_unit: bool) -> bool:
	return starts_with_enemy_combat_unit


## §9.12 — 穿过敌方占据的格或禁入地形时消灭该单位（有时会限制可选的撤退格数）。
static func crossing_destroys(enemy_occupied: bool, impassable: bool) -> bool:
	return enemy_occupied or impassable


## §9.12g — 战后推进：只有消耗了战斗补给的单位（含战斗值为零的）才能推进；
## 攻击方在选项里选了撤退就不能推进。
static func may_advance(facts: Dictionary) -> bool:
	if facts.get("spentCombatSupply") != true:
		return false
	if facts.get("attackerChoseRetreat") == true:
		return false
	return true


## §9.12g — 成功突袭后必须推进；常规战斗后由拥有者选择推不推进。
static func advance_required(is_overrun: bool) -> bool:
	return is_overrun
