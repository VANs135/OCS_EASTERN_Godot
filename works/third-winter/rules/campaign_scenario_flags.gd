extends RefCounted

## 剧本级布尔开关：只读数据包 `view.scenario`，不做规则判定、不持有状态。
## 取值口径以各剧本原文的「玩家信息」段为准：
##   07: "There are no replacements at all."（p.49/p.54）
##   09: 「不进行补员掷骰」（苏军）+「没有轴心国补员」（轴心），即双方都挡。


static func flag(data: Dictionary, key: String) -> bool:
	var scenario: Variant = data.get("view", {}).get("scenario", {})
	return scenario is Dictionary and bool((scenario as Dictionary).get(key, false))


## 本剧本是否还有补员表可掷（1.7a 主表）。
static func has_replacements(data: Dictionary) -> bool:
	return not flag(data, "noReplacements")


## 补给段之后的下一段：没有补员表就直接进重建/整编。
static func after_supply_segment(data: Dictionary) -> String:
	return "variable-replacements" if has_replacements(data) else "rebuild-consolidate"