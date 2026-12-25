extends RefCounted
## L3（克里米亚作品层，01「通往克里米亚之门/Rite of Passage」专规）：5.1 Phantom Threat & Group Batov
## 与轴心 22 Inf Div 的 Order of Arrival 释放。
## 原文：Crimea Playbook p1「The Phantom Threat Group & Batov」（Soviet ground units may not move or
## attack until they are activated：在轴心 ZOC 内/受攻击/进预备/Group Batov 29 Sep 41 第 2 回合/
## 第 3 回合苏军移动阶段逐格激活骰 1 = 满 MA、2–6 = 半 MA，该回合苏军移动阶段后全部正常）、
## p3 初设表脚注（三枚带 * 的 22 Inf Div 单位 may not move or attack until released per Order of
## Arrival；任一枚被攻击或炮击则全部立即释放）、p15–p16 Axis Order of Arrival（5/8/12/15/19 Oct
## 逐档释放骰 1 / 1–2 / 1–3 / 1–4 / 1–5，22 Oct 无条件释放）。
## 层级边界：本模块只做 01 剧本专属的「谁已激活/已释放」判定；移动力、ZOC、战斗、炮击、突袭、海运
## 与回合驱动全部属 L1 通规，作品层只在 match.gd 注入拒绝与判定回调。

## 原文「Soviet air and naval units, and wagons are not affected by this rule」：
## 飞机、舰船（含登陆艇）与运输车（Wagon，`kind == "transport"`）不参与 Phantom Threat。
const EXEMPT_KINDS := ["aircraft", "naval", "landingCraft", "transport"]

## 剧本数据键：`data.json.meta.phantom_threat` 与顶层 `restricted_release`。
## 重建激活截止日期必须来自剧本数据（`meta.phantom_threat.rebuild_active_before`），代码内不写字面日期。
const DEFAULT_BATOV_TURN := 2
const DEFAULT_ACTIVATION_ROLL_TURN := 3
## 三枚 22 Inf Div 带 * 单位在初设表里的 `release` 字段值。
const CH_OOA_RELEASE := "order_of_arrival"


static func _phantom_meta(scenario: Dictionary) -> Dictionary:
	var meta: Variant = scenario.get("meta", {})
	if not (meta is Dictionary):
		return {}
	var block: Variant = (meta as Dictionary).get("phantom_threat", {})
	return block if block is Dictionary else {}


static func has_phantom(scenario: Dictionary) -> bool:
	return not _phantom_meta(scenario).is_empty()


## Group Batov 全部激活的回合（29 Sep 41 = 第 2 回合）。
static func batov_turn(scenario: Dictionary) -> int:
	return int(_phantom_meta(scenario).get("group_batov_activation_turn", DEFAULT_BATOV_TURN))


## 第 3 回合（1 Oct 41）苏军移动阶段的逐格激活骰回合。
static func activation_roll_turn(scenario: Dictionary) -> int:
	return int(_phantom_meta(scenario).get("activation_roll_turn", DEFAULT_ACTIVATION_ROLL_TURN))


## 「Units rebuilt before 5 Oct 1941 are active when placed」的截止日期（不含当日；空串表示未配置）。
static func rebuild_active_before(scenario: Dictionary) -> String:
	return str(_phantom_meta(scenario).get("rebuild_active_before", ""))


## 原文豁免项：飞机、舰船（含登陆艇）与 Wagon；扩充器（extender）同样豁免。
static func exempt(unit: Dictionary) -> bool:
	if EXEMPT_KINDS.has(str(unit.get("kind", ""))):
		return true
	if str(unit.get("navalKind", "")) != "":
		return true
	return unit.get("extender") != null


## Phantom Threat 约束对象：苏军地面单位（豁免项除外）。印刷的 `restricted` 只标了 Group Batov，
## 原文约束的是全体苏军地面单位。
static func phantom_unit(unit: Dictionary) -> bool:
	return str(unit.get("side", "")) == "soviet" and not exempt(unit)


## 22 Inf Div 三个带 * 单位（初设表 `release: order_of_arrival`）。
static func ooa_unit(unit: Dictionary) -> bool:
	return str(unit.get("side", "")) == "axis" and str(unit.get("release", "")) == CH_OOA_RELEASE


static func ooa_flow(scenario: Dictionary) -> Dictionary:
	var raw: Variant = scenario.get("restricted_release", {})
	return raw if raw is Dictionary else {}


static func ooa_schedule(scenario: Dictionary) -> Array:
	var raw: Variant = ooa_flow(scenario).get("roll_schedule", [])
	return (raw as Array).duplicate(true) if raw is Array else []


static func ooa_row(scenario: Dictionary, date: String) -> Dictionary:
	for raw_row: Variant in ooa_schedule(scenario):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("date", "")) == date:
			return (raw_row as Dictionary).duplicate(true)
	return {}


static func row_automatic(row: Dictionary) -> bool:
	return bool(row.get("automatic", false))


## OOA 当日档掷骰：`releases_on` 命中即全部释放；`automatic` 档不掷。
static func row_releases(row: Dictionary, die: int) -> bool:
	if row_automatic(row):
		return true
	var raw: Variant = row.get("releases_on", [])
	if not (raw is Array):
		return false
	for value: Variant in (raw as Array):
		if int(value) == die:
			return true
	return false


## 第 3 回合苏军移动阶段的激活骰：1 = 该格全部激活且可用满 MA，2–6 = 激活但本回合仅半 MA。
static func activation_roll_full(die: int) -> bool:
	return die == 1


static func _ledger(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get("restricted", {})
	return raw if raw is Dictionary else {}


## 苏军地面单位是否已激活（第 ①–④ 条与重建条全部由 match.gd 写进 `state.restricted` 账本）。
static func is_phantom_active(state: Dictionary, unit: Dictionary) -> bool:
	var ledger := _ledger(state)
	if bool(ledger.get("allActive", false)):
		return true
	var active: Variant = ledger.get("active", {})
	return active is Dictionary and bool((active as Dictionary).get(str(unit.get("id", "")), false))


## 22 Inf Div 三个带 * 单位是否已按 Order of Arrival 释放。
static func is_ooa_released(state: Dictionary) -> bool:
	return bool(_ledger(state).get("released", false))


## 当前是否受限：未激活的苏军地面单位、未释放的 22 Inf Div 单位（都不得移动或攻击）。
static func is_restricted(scenario: Dictionary, state: Dictionary, unit: Dictionary) -> bool:
	if phantom_unit(unit) and has_phantom(scenario) and not is_phantom_active(state, unit):
		return true
	return ooa_unit(unit) and not is_ooa_released(state)