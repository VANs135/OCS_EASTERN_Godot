extends RefCounted

## 条款：§2.2 — 玩家回合由八个阶段按固定顺序执行；反应阶段由非阶段玩家执行（§2.2、§7.0）。
## §2.1 只规定"每个玩家各一个回合"，阶段清单与顺序出自 §2.2 的流程概览。
## 本模块只给阶段词汇表与推进口径；哪一段能做什么留给各阶段自己的模块。

const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")
const ReactionPhase := preload("res://scripts/rules/series/reaction_phase.gd")
const ExploitationPhase := preload("res://scripts/rules/series/exploitation_phase.gd")

## §2.2 — 段名一律取自 `phase_names.gd`，本模块只做转出，不再各写字符串。
const REACTION := PhaseNames.REACTION
const EXPLOITATION := PhaseNames.EXPLOITATION
const AIRCRAFT_REFIT := PhaseNames.AIRCRAFT_REFIT
const REINFORCEMENT := PhaseNames.REINFORCEMENT
const MOVEMENT := PhaseNames.MOVEMENT
const SUPPLY := PhaseNames.SUPPLY
const COMBAT := PhaseNames.COMBAT
const CLEANUP := PhaseNames.CLEANUP

## §2.2 — 顺序固定：先整备，再增援、移动、补给、反应、战斗、进击、清理。
const PHASES := [AIRCRAFT_REFIT, REINFORCEMENT, MOVEMENT, SUPPLY,
	REACTION, COMBAT, EXPLOITATION, CLEANUP]


static func phases() -> Array:
	return PHASES.duplicate()


static func is_phase(phase: String) -> bool:
	return PHASES.has(phase)


static func index_of(phase: String) -> int:
	return PHASES.find(phase)


## §2.2 — 下一阶段；清理阶段之后返回空串，表示本玩家回合结束。
static func next_phase(phase: String) -> String:
	var index := index_of(phase)
	if index < 0 or index + 1 >= PHASES.size():
		return ""
	return str(PHASES[index + 1])


## §2.2/§7.0 — 该阶段由谁执行：反应阶段归非阶段玩家，其余归阶段玩家。
static func conducted_by(phase: String, phasing: String) -> String:
	if phase != ReactionPhase.PHASE:
		return phasing
	return other_side(phasing)


## §2.2/§7.0 — `actor` 能不能执行这一段。
static func conducted_by_actor(phase: String, phasing: String, actor: String) -> bool:
	return conducted_by(phase, phasing) == actor


## §2.2 — 清理阶段是本方玩家回合的最后一段。
static func turn_ends_after(phase: String) -> bool:
	return phase == CLEANUP


static func other_side(side: String) -> String:
	if side == "axis":
		return "soviet"
	if side == "soviet":
		return "axis"
	return ""
