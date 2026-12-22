extends RefCounted

## 克里米亚作品层（L2 专规）消费共享可选规则的入口。
## 21.2 / HR-7 的资格由通规判定负责；这里只把会话状态里的选项交给 L1，不改写判据。

const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const CombatTerrain := preload("res://scripts/rules/series/combat_terrain.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")


static func effective(state: Dictionary) -> Dictionary:
	return SeriesRules.options_from_state(state)


## §9.11d / §21.2：按当前会话已选选项计算地面战斗强度（含比例损失）。
static func combat_strength(facts: Dictionary, table: Dictionary, state: Dictionary) -> float:
	return CombatTerrain.strength(facts, table, effective(state))


## §10.0c / HR-7：按当前会话已选选项折算炮兵发射因子与轰炸强度。
static func barrage_volley(batteries: Array, state: Dictionary) -> Dictionary:
	return BarrageResolution.volley_strength(batteries, effective(state))