extends RefCounted

## 条款：§13.5、§13.5a–§13.5c — 补员单位（Repl）的通规判定：模式、RE 当量、
## 重建窗口（补员与目标同格、指挥部 2 格内且具工程资格、格内无敌方 ZOC）、
## 可重建资格（AR 后带黄点的单位与通用/拆分单位不可重建）。
##
## 重建费用表（Eq/Pax 每型每规模要多少）属于作品/剧本的重建表，留在作品层；
## 掷补员表、记奖励与花费写入同样留在作品层。

## §13.5 — 补员算子堆叠时计 1/4 RE。
const STACK_RE := 0.25

## §13.5a — 重建窗口是指挥部 2 格内（含 2 格）。
const HQ_REBUILD_RANGE := 2


## §13.5/§5.5c — 补员永远不能进入战斗模式，但可以进入其他主动模式（§5.3）；
## 进击与 DG 是被动模式，不作为可选目标。
static func allowed_modes() -> Array:
	return ["movement", "reserve", "strategy"]


## §13.5 — 补员用于承受战斗或轰炸损失、需要正常战斗补给与燃料补给，是独立战斗单位。
static func is_independent_combat_unit() -> bool:
	return true


## §13.5 — 补员堆叠当量。
static func stack_re(count := 1) -> float:
	return STACK_RE * float(maxi(1, count))


## §13.5a — 用于补充损失的补员必须处于移动模式。
static func repl_in_movement_mode(mode: String) -> bool:
	return mode == "movement"


## §13.5c — AR 后有黄点（不可重建）的单位无法重建。
static func rebuildable(unit: Dictionary) -> bool:
	if unit.get("noRebuild") == true:
		return false
	## §13.5b — 拆分单位这类通用单位被摧毁后回资源池，通常不可重建。
	if unit.get("generic") == true or unit.get("breakdown") == true:
		return false
	return true


## §13.5a — 重建落点：补员同格；若重建的是死亡堆单位，还要求指挥部 2 格内、
## 指挥部具工程资格（战斗模式，或 DG 朝战斗面）、该格不在敌方 ZOC 内。
static func rebuild_hex_ok(facts: Dictionary) -> bool:
	if facts.get("replInHex") != true:
		return false
	if facts.get("enemyZoc") == true:
		return false
	if facts.get("headquartersMode") != "combat" and facts.get("headquartersOperational") != true:
		return false
	var distance := int(facts.get("headquartersDistance", 99))
	return distance >= 0 and distance <= HQ_REBUILD_RANGE


## §13.5a-2 — 重建地图上有军力损失的单位时，目标单位必须与所用补员堆叠在一起。
static func lost_steps_rebuild_needs_stack(facts: Dictionary) -> bool:
	return facts.get("targetInHex") == true


## §13.5b — 一回合内可重建任意数量的军力，前提是补员够、且不超过该单位缺失的军力。
static func rebuildable_steps(lost_steps: int, available_repls: int) -> int:
	return maxi(0, mini(lost_steps, available_repls))


## §13.5b — 重建不消耗 MP，不改变补给状态，重建后可选任意主动模式。
static func rebuild_mp_cost() -> int:
	return 0


## §13.5b/§5.3 — 重建后可选任意主动模式（战斗、移动、战略、预备）。
static func rebuild_modes() -> Array:
	return ["combat", "movement", "strategy", "reserve"]
