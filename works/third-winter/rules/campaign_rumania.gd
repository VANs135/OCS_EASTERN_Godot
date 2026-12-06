extends RefCounted

## TTW SR §2.5b 罗马尼亚崩溃 + §5.0a `rumania_surrender`。
## 触发：① 苏军占 Iasi 两格 C25.20 / C26.20；② 苏军从 C13.1–C19.1 离图 3 RE 战斗单位（只一次）。
## 触发后每个轴心补员阶段掷 1 骰：1–3 投降（VP +2），4–6 下回合再掷。
## 罗军识别走 `view.catalog.rebuild[definition].nation == "Rum"`（01 包初设罗军 25 枚，无一缺失），
## 投降时立即把这些单位撤下盘面并置 withdrawn，`rumaniaWithdrawnCount` 记账。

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
	if _iasis_held(state):
		return true
	return exit_re(state) >= EXIT_RE


static func _iasis_held(state: Dictionary) -> bool:
	var occupied := {}
	for unit: Dictionary in state.get("opening", {}).get("units", {}).values():
		if unit.get("side") == "soviet" and unit.get("combat") == true:
			occupied[str(unit.get("hex", ""))] = true
	for hex: String in IASI:
		if not occupied.has(hex):
			return false
	return true


## 苏军经 C13.1–C19.1 离图的累计 RE（读 state.offMapExits）。
## 原文是 "3 RE of combat units"：运输、纯补给等非战斗单位不计；HQ 按印刷值算 1 RE。
## 旧存档的条目没有 combat 字段，按战斗单位处理，保持原判定。
static func exit_re(state: Dictionary) -> float:
	var total := 0.0
	for entry: Dictionary in state.get("offMapExits", []):
		if str(entry.get("side", "soviet")) != "soviet":
			continue
		if not in_exit_range(str(entry.get("hex", ""))):
			continue
		if not bool(entry.get("combat", true)) and str(entry.get("kind", "")) != "hq":
			continue
		total += float(entry.get("re", 0))
	return total


## 离图格必须在 C13.1–C19.1 这一行（数据格号不补零，行号按整数比）。
static func in_exit_range(hex: String) -> bool:
	var parts: PackedStringArray = hex.split(".")
	if parts.size() != 2 or not parts[0].begins_with("C"):
		return false
	var col := int(parts[0].substr(1))
	return col >= EXIT_COL_MIN and col <= EXIT_COL_MAX and int(parts[1]) == EXIT_ROW


## 罗军识别走 `view.catalog.rebuild[definition].nation == "Rum"`：该字段覆盖全部定义
## （初设 824 枚单位无一缺失，初设罗军 25 枚），不需要 nation 落到 opening.units。
static func rumanian_units(state: Dictionary, data: Dictionary) -> Array:
	var out: Array = []
	for id: Variant in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if is_rumanian(data, str(unit.get("definition", ""))):
			out.append(str(id))
	return out


static func is_rumanian(data: Dictionary, definition: String) -> bool:
	var catalog: Dictionary = data.get("view", {}).get("catalog", {})
	var nationality := str(catalog.get("rebuild", {}).get(definition, {}).get("nation", ""))
	if nationality != "":
		return nationality == "Rum"
	return str(catalog.get("definitions", {}).get(definition, {}).get("name", "")).begins_with("Rum ")


static func already_checked(state: Dictionary) -> bool:
	for row: Dictionary in state.get("reinforcement", {}).get("window", {}).get("rolls", []):
		if row.get("check") == "rumania-surrender" and int(row.get("turn", -1)) == int(state.get("turn", 1)):
			return true
	return false


static func due(state: Dictionary, actor: String) -> bool:
	var cursor: Dictionary = state.get("cursor", {})
	return actor == "axis" and cursor.get("phase") == "reinforcement" and cursor.get("phasing") == actor \
		and not state.get("rumaniaSurrendered", false) and not already_checked(state) and triggered(state)


static func roll(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	if actor != "axis":
		return Result.failure("rumania_wrong_side", "罗马尼亚检查在轴心补员阶段掷")
	if bool(state.get("rumaniaSurrendered", false)):
		return Result.failure("rumania_already_surrendered", "罗马尼亚已经投降")
	if already_checked(state):
		return Result.failure("rumania_already_checked", "本回合已完成罗马尼亚崩溃检查")
	if not triggered(state):
		return Result.failure("rumania_not_triggered", "2.5b 的触发条件尚未成立")
	# 检查骰台账挂在补员段的 window 上：缺这层结构说明这张盘不在补员段，干净拒绝。
	# 早先是 `next.reinforcement.window.rolls = rolls` 的点访问，缺键时 SCRIPT ERROR 会把
	# 调用方整个函数打回默认值（state 变空字典、后续断言静默不执行），所以改成先验后写。
	var reinf_state: Variant = state.get("reinforcement", null)
	var window_state: Variant = (reinf_state as Dictionary).get("window", null) if reinf_state is Dictionary else null
	if not window_state is Dictionary:
		return Result.failure("rumania_no_reinforcement_window", "罗马尼亚检查只能在补员段掷")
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
	var window: Dictionary = next.reinforcement.window
	var rolls: Array = (window.get("rolls", []) as Array).duplicate(true)
	rolls.append({"check": "rumania-surrender", "side": actor, "turn": int(next.get("turn", 1)),
		"phase": "reinforcement", "segment": "variable-replacements", "step": TYPE_ROLL,
		"dice": faces, "before": before, "after": int(next.rng.drawCount)})
	window["rolls"] = rolls
	if total <= 3:
		next["rumaniaSurrendered"] = true
		var withdrawn := 0
		for unit_id: String in rumanian_units(next, data):
			var unit: Dictionary = next.opening.units.get(unit_id, {})
			if unit.is_empty() or unit.get("withdrawn", false):
				continue
			unit["hex"] = ""
			unit["withdrawn"] = true
			unit.erase("deadPile")
			withdrawn += 1
		var aircraft := 0
		var remaining := []
		for piece: Dictionary in next.opening.get("pieces", []):
			if is_rumanian(data, str(piece.get("definition", ""))):
				if piece.get("kind") == "aircraft":
					aircraft += 1
				continue
			remaining.append(piece)
		next.opening["pieces"] = remaining
		campaign["rumaniaWithdrawalPending"] = false
		campaign["rumaniaWithdrawnCount"] = withdrawn
		campaign["rumaniaWithdrawnAircraft"] = aircraft
		next["campaign"] = campaign
		CampaignVictory.credit(next, "rumania_surrender", 2, "Rumania", "rumania-surrender")
		return Result.success(next)
	next["campaign"] = campaign
	return Result.success(next)
