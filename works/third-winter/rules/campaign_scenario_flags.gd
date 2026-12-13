extends RefCounted

## 剧本级布尔开关：只读数据包 `view.scenario`，不做规则判定、不持有状态。
## 取值口径以各剧本原文的「玩家信息」段为准：
##   07 Hube's Pocket（p.49 苏军 / p.51 轴心）
##     苏军："There are no Replacements at all."（另 RVGK 不用、Dead Pile 无）
##     轴心："German Variable Reinforcements: 9 SP per turn and 1 Pax and 1 Alert unit per turn."
##           外加 p.52 的 5 Apr 起 "Roll a die to see how many AR5 Eq arrive at any Army HQ"
##     → 双方都不掷 1.7a 主表，但轴心有固定 1 Pax 与 5 Apr 起的日程 AR5 Eq。
##   09 Kirovograd：「不进行补员掷骰」（苏军）+「没有轴心国补员」（轴心），双方都挡。
##
## 因此这里是**按阵营**的清单 `view.scenario.noReplacementSides`；旧包的布尔 `noReplacements`
## 仍按「双方都挡」解释。


static func flag(data: Dictionary, key: String) -> bool:
	var scenario: Variant = data.get("view", {}).get("scenario", {})
	return scenario is Dictionary and bool((scenario as Dictionary).get(key, false))


static func no_replacement_sides(data: Dictionary) -> Array:
	var scenario: Variant = data.get("view", {}).get("scenario", {})
	if not (scenario is Dictionary):
		return []
	var listed: Variant = (scenario as Dictionary).get("noReplacementSides")
	if listed is Array:
		return listed
	return ["axis", "soviet"] if bool((scenario as Dictionary).get("noReplacements", false)) else []


## 该阵营本回合是否还有补员段内容（固定 Pax、日程补员或 1.7a 主表）。
static func has_replacements(data: Dictionary, side := "") -> bool:
	var blocked := no_replacement_sides(data)
	if side == "":
		return blocked.size() < 2
	return not blocked.has(side)


## 补给段之后的下一段：该阵营没有补员内容就直接进重建/整编。
static func after_supply_segment(data: Dictionary, side := "") -> String:
	return "variable-replacements" if has_replacements(data, side) else "rebuild-consolidate"