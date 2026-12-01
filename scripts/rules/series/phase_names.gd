extends RefCounted

## 条款：§2.2（八阶段名称）；§7.0（反应阶段由非阶段玩家执行）。
## 段名词汇表的唯一出处：本模块不引用任何其它模块，供 L1 内部任意处直接取用。
## 顺序、推进与执行者判定在 `phase_order.gd`；这里只管"叫什么"。

const AIRCRAFT_REFIT := "aircraft-refit"
const REINFORCEMENT := "reinforcement"
const MOVEMENT := "movement"
const SUPPLY := "supply"
const REACTION := "reaction"
const COMBAT := "combat"
const EXPLOITATION := "exploitation"
const CLEANUP := "cleanup"

## §2.2 — 顺序固定：先整备，再增援、移动、补给、反应、战斗、进击、清理。
const ALL := [AIRCRAFT_REFIT, REINFORCEMENT, MOVEMENT, SUPPLY,
	REACTION, COMBAT, EXPLOITATION, CLEANUP]


static func all() -> Array:
	return ALL.duplicate()


static func is_phase_name(value: String) -> bool:
	return ALL.has(value)
