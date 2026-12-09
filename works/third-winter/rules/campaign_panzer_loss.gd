extends RefCounted

## TTW §2.4c：战役前三个回合（1943-09-26 至 10-01）轴心增援阶段的装甲损失检定。
##
## 原文：掷 2 骰，7-12 承受 1 步损失；2-6 无事。损失时把 1 枚轴心黄色符号装甲单位
## 放入死人堆；优先选第聂伯河以东的单位，其余由轴心玩家自选。
##
## 数据包没有颜色/符号字段，这里按印刷名称认黄色符号坦克：`Pz Bn`、`Tiger Co`
## 为坦克（黄色符号）；`AG Bn`（突击炮）、`PzJ/PJ`（黄色方框反坦克）等不算装甲。
## 2.4c 只挂在剧本 01 的 `view.scenario.panzerLoss`，其余剧本不启用。
##
## 顺序：本回合必须先完成检定（先掷骰、损失时选定单位），才允许执行本段增援令。
## 这样候选池固定为检定当刻已在图上的单位，不受本回合新到单位影响。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Losses := preload("res://works/third-winter/rules/campaign_combat_losses.gd")
const DnieperBank := preload("res://works/third-winter/rules/campaign_east_bank.gd")

const TYPE_ROLL := "roll-campaign-panzer-loss"
const TYPE_CHOOSE := "choose-campaign-panzer-loss"
const LEDGER := "panzerLoss"
const FIRST_TURN := 1
const LAST_TURN := 3
const LOSS_MIN := 7
const LOSS_MAX := 12

const TANK_MARKERS := ["Pz Bn", "Tiger Co"]
const NOT_TANK := ["PzJ", "PJ", "StuG", "AG Bn", "SP Arty"]


static func flag(data: Dictionary) -> bool:
	return data.get("view", {}).get("scenario", {}).get("panzerLoss", false) == true


static func ledger(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get(LEDGER)
	return raw if raw is Dictionary else {}


static func rolled_this_turn(state: Dictionary) -> bool:
	var row := ledger(state)
	return not row.is_empty() and int(row.get("turn", -1)) == int(state.get("turn", 1))


## 本回合是否仍需处理：已掷但损失未选也算。
static func due(state: Dictionary, data: Dictionary, actor: String) -> bool:
	return required(state, data, actor) and not completed(state)


## 规则是否落在本回合：只看剧本开关、回合窗、阶段与段位，不看是否已掷。
static func required(state: Dictionary, data: Dictionary, actor: String) -> bool:
	if actor != "axis" or not flag(data):
		return false
	var turn := int(state.get("turn", 1))
	if turn < FIRST_TURN or turn > LAST_TURN:
		return false
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement" or str(cursor.get("phasing", "")) != "axis":
		return false
	var reinforcement: Dictionary = state.get("reinforcement", {})
	if str(reinforcement.get("stage", "")) != "ordinary":
		return false
	if str(reinforcement.get("window", {}).get("segment", "")) != "scheduled":
		return false
	return true


static func completed(state: Dictionary) -> bool:
	if not rolled_this_turn(state):
		return false
	var row := ledger(state)
	if row.get("loss", false) != true:
		return true
	if row.get("noCandidate", false) == true:
		return true
	return str(row.get("chosen", "")) != ""


static func pending(state: Dictionary) -> bool:
	return rolled_this_turn(state) and ledger(state).get("loss", false) == true \
		and str(ledger(state).get("chosen", "")) == "" \
		and ledger(state).get("noCandidate", false) != true


## 候选：在图上、仍有效、且按名称判定为黄色符号坦克的轴心陆军单位。
## 东岸优先由 `choices` 收口；`east`/`west` 保留原始分组供视图与审计。
static func candidates(state: Dictionary, data: Dictionary) -> Dictionary:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var east := []
	var west := []
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != "axis" or str(unit.get("kind", "")) != "land":
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or unit.get("deadPile", false) == true:
			continue
		if Losses.remaining(unit) <= 0:
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		if not _is_yellow_armor(str(definition.get("name", ""))):
			continue
		var row := {"id": id, "hex": hex, "name": str(definition.get("name", "")),
			"east": DnieperBank.is_east(hex, data)}
		if row.east:
			east.append(row)
		else:
			west.append(row)
	east.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	west.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return {"east": east, "west": west, "choices": east if not east.is_empty() else west}


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(action.get("type", ""))
	if kind == TYPE_ROLL:
		return roll(state, actor, data)
	if kind == TYPE_CHOOSE:
		return choose(state, actor, str(action.get("unitId", "")), data)
	return Result.failure("campaign_panzer_loss_action", "未知的装甲损失操作")


static func roll(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	if not due(state, data, actor):
		return Result.failure("campaign_panzer_loss_not_due", "当前不需要进行装甲损失检定")
	if rolled_this_turn(state):
		return Result.failure("campaign_panzer_loss_rolled", "本回合的装甲损失检定已经掷过")
	if not DnieperBank.configured(data):
		return Result.failure("dnieper_east_missing", "缺少第聂伯河东岸分界，无法执行 2.4c")
	var draw: Dictionary = Rng.roll_2d6(state.get("rng", {}))
	if not draw.ok:
		return draw
	var next: Dictionary = state.duplicate(true)
	next["rng"] = draw.value.rng
	var total := int(draw.value.value.total)
	var row := {"turn": int(state.get("turn", 1)), "total": total,
		"loss": total >= LOSS_MIN and total <= LOSS_MAX,
		"east": [], "west": [], "choices": [], "chosen": "", "noCandidate": false}
	if row.loss:
		var pool := candidates(state, data)
		row.east = pool.east
		row.west = pool.west
		row.choices = pool.choices
		row.noCandidate = (pool.choices as Array).is_empty()
	next[LEDGER] = row
	return Result.success(next)


static func choose(state: Dictionary, actor: String, unit_id: String, data: Dictionary) -> Dictionary:
	if actor != "axis" or not flag(data):
		return Result.failure("campaign_panzer_loss_not_due", "只有剧本 01 的轴心方执行 2.4c")
	if not pending(state):
		return Result.failure("campaign_panzer_loss_not_pending", "当前没有待选的装甲损失")
	var row := ledger(state)
	var chosen := {}
	for item: Variant in row.get("choices", []):
		if item is Dictionary and str((item as Dictionary).get("id", "")) == unit_id:
			chosen = item
	if chosen.is_empty():
		return Result.failure("campaign_panzer_loss_target", "只能从本次检定的候选单位中选择")
	var applied: Dictionary = Losses.apply(state, {unit_id: 1}, data)
	if not applied.ok:
		return applied
	var next: Dictionary = applied.value
	next[LEDGER].chosen = unit_id
	next[LEDGER].chosenHex = str(chosen.get("hex", ""))
	next[LEDGER].chosenEast = chosen.get("east", false)
	return Result.success(next)


static func _is_yellow_armor(name: String) -> bool:
	for marker: String in NOT_TANK:
		if marker in name:
			return false
	for marker: String in TANK_MARKERS:
		if marker in name:
			return true
	return false
