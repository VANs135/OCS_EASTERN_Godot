extends RefCounted

## TTW 1.4d Kherson 永久铁路渡轮（D14.3 ↔ D15.3）。
##
## 原文：河面 Normal 且两端都不在敌方 ZOC 时，SP 与移动面单位可以使用该渡轮；
## 必须在本阶段开始时位于渡口一端，并结束于另一端，此后本阶段不能再移动或运输；
## 双向合计最多 3 RE（不是每个方向各 3 RE）；这次渡运不占 Rail Cap；
## 双方都能使用，且渡轮不可摧毁。
##
## trace supply 的两岸铁路连通不在这里：见 campaign_supply.gd 的 Kherson 段。
## 本模块只管"人和补给点怎么过河"，账记在 groundMovement（每个移动段重建），
## 因此 3 RE 的额度按移动段清零。

const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const CampaignVolga := preload("res://works/third-winter/rules/campaign_volga.gd")

const WEST := "D14.3"
const EAST := "D15.3"
const EDGE := "D14.3|D15.3"
const RE_LIMIT := 3

const MESSAGES := {
	"kherson_ice": "冰封期不能使用赫松铁路渡轮",
	"kherson_zoc": "赫松渡轮任一端在敌方控制区，不能渡运",
	"kherson_move_face": "只有移动面单位可以渡运",
	"kherson_route": "渡运必须占满整段移动：本阶段起于一端、止于另一端",
	"kherson_capacity": "赫松渡轮本阶段双向合计已满 3 RE",
}


static func is_edge(from: String, to: String) -> bool:
	return TerrainCost.edge_key(from, to) == EDGE


static func other_hex(hex: String) -> String:
	if hex == WEST:
		return EAST
	if hex == EAST:
		return WEST
	return ""


## 河面 Normal：未冰封（campaign_volga.ice 来自天气历史的三回合冻结计数）。
static func river_normal(state: Dictionary) -> bool:
	return not CampaignVolga.ice(state)


## 两端都不在敌方 ZOC。取“未被友方抵消”的敌 ZOC；旧调用若只给 enemyZoc 则回退。
static func zoc_clear(facts: Dictionary) -> bool:
	var enemy_zoc: Array = facts.get("unnegatedEnemyZoc", facts.get("enemyZoc", []))
	return not enemy_zoc.has(WEST) and not enemy_zoc.has(EAST)


## 本阶段已用额度（RE，可含 0.25 —— 4 token = 1 SP = 1 RE）。
static func used(state: Dictionary) -> float:
	var progress_value: Variant = state.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary else {}
	return float(progress.get("khersonRe", 0.0))


static func capacity_error(state: Dictionary, extra_re: float) -> bool:
	return used(state) + extra_re > float(RE_LIMIT)


## 单枚单位的前置校验；返回错误码，"" 通过。
static func check_crossing(state: Dictionary, unit: Dictionary, profile: Dictionary,
		facts: Dictionary, index: int, total_steps: int) -> String:
	if not river_normal(state):
		return "kherson_ice"
	if not zoc_clear(facts):
		return "kherson_zoc"
	if str(profile.get("face", "")) != "move":
		return "kherson_move_face"
	if index != 0 or total_steps != 1:
		return "kherson_route"
	var from := str(unit.get("hex", ""))
	if from != WEST and from != EAST:
		return "kherson_route"
	return ""


static func message(code: String) -> String:
	return str(MESSAGES.get(code, "赫松渡轮不可用"))


## 记账：RE 双向累加 + 本阶段渡运名单（后续不能再走铁路运输）。
static func settle(state: Dictionary, re: float, unit_ids: Array) -> void:
	if re <= 0.0:
		return
	var progress_value: Variant = state.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary else {}
	progress["khersonRe"] = float(progress.get("khersonRe", 0.0)) + re
	var ids: Array = (progress.get("khersonUnits", []) as Array).duplicate()
	for raw: Variant in unit_ids:
		var id := str(raw)
		if not ids.has(id):
			ids.append(id)
	progress["khersonUnits"] = ids
	state["groundMovement"] = progress


static func ferried(state: Dictionary, unit_id: String) -> bool:
	var progress_value: Variant = state.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary else {}
	return (progress.get("khersonUnits", []) as Array).has(unit_id)


## TTW 1.4d：对象须在移动阶段开始时位于渡口一端。
## 快照按“回合 + 行动方”记在 `khersonStart`，每个移动阶段第一笔动作前落一次。
static func ensure_start(state: Dictionary, actor: String) -> void:
	var turn := int(state.get("turn", 1))
	var existing: Variant = state.get("khersonStart")
	if existing is Dictionary and int((existing as Dictionary).get("turn", -1)) == turn \
			and str((existing as Dictionary).get("actor", "")) == actor:
		return
	var units_on := {}
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != actor or bool(unit.get("deadPile", false)):
			continue
		var hex := str(unit.get("hex", ""))
		if hex == WEST or hex == EAST:
			units_on[str(raw_id)] = hex
	var tokens := {WEST: _tokens_at(state, actor, WEST), EAST: _tokens_at(state, actor, EAST)}
	state["khersonStart"] = {"turn": turn, "actor": actor, "units": units_on, "tokens": tokens}


static func started_with_unit(state: Dictionary, actor: String, unit_id: String, hex: String) -> bool:
	var start: Variant = state.get("khersonStart")
	if not start is Dictionary:
		return true
	var recorded: Dictionary = start
	if int(recorded.get("turn", -1)) != int(state.get("turn", 1)) \
			or str(recorded.get("actor", "")) != actor:
		return true
	return str((recorded.get("units", {}) as Dictionary).get(unit_id, "")) == hex


static func started_tokens(state: Dictionary, actor: String, hex: String) -> int:
	var start: Variant = state.get("khersonStart")
	if not start is Dictionary:
		return _tokens_at(state, actor, hex)
	var recorded: Dictionary = start
	if int(recorded.get("turn", -1)) != int(state.get("turn", 1)) \
			or str(recorded.get("actor", "")) != actor:
		return _tokens_at(state, actor, hex)
	return int((recorded.get("tokens", {}) as Dictionary).get(hex, 0))


## 本阶段从该端已渡走的 SP 会消耗“开始时就在该端”的份额，后补进格的 SP 不算。
static func supply_start_error(state: Dictionary, actor: String, hex: String, tokens: int) -> bool:
	var start: Variant = state.get("khersonStart")
	if not start is Dictionary:
		return false
	var recorded: Dictionary = start
	if int(recorded.get("turn", -1)) != int(state.get("turn", 1)) \
			or str(recorded.get("actor", "")) != actor:
		return false
	var at_start := int((recorded.get("tokens", {}) as Dictionary).get(hex, 0))
	var spent := int((recorded.get("spentTokens", {}) as Dictionary).get(hex, 0))
	return spent + tokens > at_start


static func note_supply_moved(state: Dictionary, actor: String, hex: String, tokens: int) -> void:
	var start_value: Variant = state.get("khersonStart")
	if not start_value is Dictionary:
		return
	var start: Dictionary = start_value
	if int(start.get("turn", -1)) != int(state.get("turn", 1)) \
			or str(start.get("actor", "")) != actor:
		return
	var spent: Dictionary = (start.get("spentTokens", {}) as Dictionary).duplicate()
	spent[hex] = int(spent.get(hex, 0)) + tokens
	start["spentTokens"] = spent
	state["khersonStart"] = start


static func _tokens_at(state: Dictionary, actor: String, hex: String) -> int:
	var dumps: Dictionary = state.get("supplyDumps", {}) if state.get("supplyDumps") is Dictionary else {}
	if dumps.has(actor):
		return int((dumps.get(actor, {}) as Dictionary).get(hex, 0))
	var total := 0
	var opening_dumps: Dictionary = state.get("opening", {}).get("dumps", {})
	for dump_id: Variant in opening_dumps:
		var dump: Dictionary = opening_dumps[dump_id]
		if str(dump.get("side", "")) == actor and str(dump.get("hex", "")) == hex:
			total += int(dump.get("tokens", 0))
	return total
