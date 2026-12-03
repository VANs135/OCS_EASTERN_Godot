extends RefCounted

## TTW SR §2.5b 罗马尼亚崩溃 + §5.0a `rumania_surrender`。
## 触发：① 苏军占 Iasi 两格 C25.20 / C26.20；② 苏军从 C13.1–C19.1 离图 3 RE 战斗单位（只一次）。
## 触发后每个轴心补员阶段掷 1 骰：1–3 投降（VP +2），4–6 下回合再掷。
## "罗军全部撤出"待单位国籍字段：01 包 opening.units 没有 nationality/country，
## 现在只能置 rumaniaSurrendered 并记 rumaniaWithdrawalPending，撤出动作等数据补齐。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const CampaignVictory := preload("res://works/third-winter/rules/campaign_victory.gd")

const TYPE_ROLL := "roll-campaign-rumania-check"
const IASI := ["C25.20", "C26.20"]
const EXIT_COL_MIN := 13
const EXIT_COL_MAX := 19
const EXIT_ROW := 1
const EXIT_RE := 3.0


## 2.5b 触发条件（任一成立；②的累计额看过一次就一直成立）。
static func triggered(state: Dictionary) -> bool:
	if bool(state.get("campaign", {}).get("rumaniaTriggered", false)):
		return true
	if _iasis_held(state):
		return true
	return exit_re(state) >= EXIT_RE


static func _iasis_held(state: Dictionary) -> bool:
	var control: Dictionary = state.get("opening", {}).get("hexControl", {})
	for hex: String in IASI:
		if str(control.get(hex, "")) != "soviet":
			return false
	return true


## 苏军经 C13.1–C19.1 离图的累计 RE（读 state.offMapExits）。
static func exit_re(state: Dictionary) -> float:
	var total := 0.0
	for entry: Dictionary in state.get("offMapExits", []):
		if str(entry.get("side", "soviet")) != "soviet":
			continue
		if in_exit_range(str(entry.get("hex", ""))):
			total += float(entry.get("re", 0))
	return total


## 离图格必须在 C13.1–C19.1 这一行（数据格号不补零，行号按整数比）。
static func in_exit_range(hex: String) -> bool:
	var parts: PackedStringArray = hex.split(".")
	if parts.size() != 2 or not parts[0].begins_with("C"):
		return false
	var col := int(parts[0].substr(1))
	return col >= EXIT_COL_MIN and col <= EXIT_COL_MAX and int(parts[1]) == EXIT_ROW


static func roll(state: Dictionary, actor: String) -> Dictionary:
	if actor != "axis":
		return Result.failure("rumania_wrong_side", "罗马尼亚检查在轴心补员阶段掷")
	if bool(state.get("rumaniaSurrendered", false)):
		return Result.failure("rumania_already_surrendered", "罗马尼亚已经投降")
	if not triggered(state):
		return Result.failure("rumania_not_triggered", "2.5b 的触发条件尚未成立")
	var draw := Rng.roll_dice(state.get("rng", {}), 1)
	if not draw.ok:
		return draw
	var faces: Dictionary = draw.value.value
	var next: Dictionary = state.duplicate(true)
	var before := int(state.get("rng", {}).get("drawCount", 0))
	next.rng = draw.value.rng
	var total := int(faces.total)
	var campaign: Dictionary = next.get("campaign", {})
	campaign["rumaniaTriggered"] = true
	var rolls: Array = (next.get("reinforcement", {}).get("window", {}).get("rolls", []) as Array).duplicate(true)
	rolls.append({"check": "rumania-surrender", "side": actor, "turn": int(next.get("turn", 1)),
		"phase": "reinforcement", "segment": "variable-replacements", "step": TYPE_ROLL,
		"dice": faces, "before": before, "after": int(next.rng.drawCount)})
	next.reinforcement.window.rolls = rolls
	if total <= 3:
		next["rumaniaSurrendered"] = true
		campaign["rumaniaWithdrawalPending"] = true
		next["campaign"] = campaign
		CampaignVictory.credit(next, "rumania_surrender", 2, "Rumania", "rumania-surrender")
		return Result.success(next)
	next["campaign"] = campaign
	return Result.success(next)
