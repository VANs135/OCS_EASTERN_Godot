extends RefCounted

## TTW 4.0 "Optional Rules"：4.1–4.4 整节都是可选规则，按原文在开局前由双方议定，
## 开局请求把它们写进 `state.optionalRules`，进入对局后不再提供启用入口。
## 4.1 需要剧本里真有对应增援批次（数据包条目 `optional: "4.1"`），所以入册时按数据核一遍；
## 4.2/4.3/4.4 不依赖兵力表，勾选即入册，但要显式启用才生效。
## 4.5 推荐的两条通规可选（§21.2 比例损失、HR-7 炮兵因子）属于通规选项，
## 走 `seriesOptions`（`ruleset.gd::OPTIONS`），不在本清单里重复登记。

const MARGARETHE := "4.1"
const JANSEN := "4.2"
const BRIDGEHEAD := "4.3"
const MOUNTAIN := "4.4"
## 不需要额外兵力数据的专规可选规则号。
const NO_FORCE_RULES := [JANSEN, BRIDGEHEAD, MOUNTAIN]
## 本作可勾选的专规可选规则号（4.1 视剧本数据另判）。
const ALL_RULES := [MARGARETHE, JANSEN, BRIDGEHEAD, MOUNTAIN]


static func enabled(state: Dictionary, rule: String) -> bool:
	var list: Variant = state.get("optionalRules", [])
	return list is Array and (list as Array).has(rule)


## 开局请求里的勾选项落成开局状态：只收本作登记过的号；
## 4.1 另要求本剧本数据确有 `optional: "4.1"` 的增援批次，否则勾了也没有对应部队进场。
static func seed(requested: Variant, data: Dictionary) -> Array:
	var seeded := []
	if not requested is Array:
		return seeded
	var has_margarethe := _declares(data, MARGARETHE)
	for raw: Variant in requested:
		var rule := str(raw)
		if not ALL_RULES.has(rule) or seeded.has(rule):
			continue
		if rule == MARGARETHE and not has_margarethe:
			continue
		seeded.append(rule)
	return seeded


static func _declares(data: Dictionary, rule: String) -> bool:
	var schedule: Variant = data.get("view", {}).get("reinforcement", {}).get("schedule", {})
	if not schedule is Dictionary:
		return false
	for turn: Variant in (schedule as Dictionary):
		var window: Variant = (schedule as Dictionary)[turn]
		if not window is Dictionary:
			continue
		for side: Variant in (window as Dictionary):
			var orders: Variant = (window as Dictionary)[side]
			if not orders is Array:
				continue
			for order: Variant in (orders as Array):
				if order is Dictionary and str((order as Dictionary).get("optional", "")) == rule:
					return true
	return false