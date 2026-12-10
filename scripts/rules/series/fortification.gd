extends RefCounted

## 条款：§16.0a–§16.0h 环形工事（Hog）。
## 只给等级、费用与资格；哪一格有环形工事、谁在建造、库存够不够，由作品层盘面给出。

const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")

const MAX_LEVEL := 4          ## 16.0a：质量递增，不可超过四级
const BUILD_COST := 2         ## 16.0b：修建或改进一级 2SP
const LEVELS_PER_TURN := 1    ## 16.0b/c：同一格每回合最多动一级
const BASES_PER_HEX := 1      ## 16.0g：一格一个
const SURPRISE_DRM := -1      ## 16.0d：奇袭固定 -1，不随等级变


## 16.0b — 只能在移动阶段修建/改进；需战斗模式的 1RE 且不移动，或有工程能力的单位；2SP。
static func build_ok(phase: String, mode_is_combat: bool, moved: bool, has_engineering: bool,
		supports_re: bool, sp_available: float) -> bool:
	if phase != PhaseNames.MOVEMENT:
		return false
	if sp_available < float(BUILD_COST):
		return false
	if has_engineering:
		return true
	return mode_is_combat and not moved and supports_re


## 16.0b — 四级封顶。
static func can_build(level: int) -> bool:
	return level >= 0 and level < MAX_LEVEL


## 16.0c — 只能在移动阶段缩减；资格同修建，但不耗 SP。
static func reduce_ok(phase: String, mode_is_combat: bool, moved: bool, has_engineering: bool,
		supports_re: bool) -> bool:
	if phase != PhaseNames.MOVEMENT:
		return false
	if has_engineering:
		return true
	return mode_is_combat and not moved and supports_re


## 16.0c — 缩减后小于一级即移除（返回缩减后的等级，0 表示移除）。
static func level_after_reduce(level: int) -> int:
	return maxi(0, level - LEVELS_PER_TURN)


## 16.0d — 防御掷骰修正等于等级（三级环形工事 -3）。
static func combat_drm(level: int) -> int:
	return -maxi(0, level)


## 16.0d — 奇袭固定 -1，不因等级改变。
static func surprise_drm(level: int) -> int:
	return SURPRISE_DRM if level > 0 else 0


## 16.0e — 有环形工事的格为格内战斗单位提供重型反坦克效果。
static func grants_heavy_at(level: int) -> bool:
	return level > 0


## 16.0f — 阶段结束时预备模式单位不可在环形工事内。
static func reserve_can_stay(level: int) -> bool:
	return level == 0


## 16.0g — 同格不能超过一个环形工事。
static func may_place(existing: int) -> bool:
	return existing < BASES_PER_HEX


## 16.0 — 环形工事不可移动、从不需要补给。
static func is_mobile() -> bool:
	return false


static func needs_supply() -> bool:
	return false


## 16.0 正文 — 非战斗单位：敌方须具备可攻击能力才能进入该格（夺取见 §9.14e）。
static func is_combat_unit() -> bool:
	return false


## 16.0h — 战斗与轰炸的结果不缩减、也不能摧毁环形工事。
static func survives_combat() -> bool:
	return true
