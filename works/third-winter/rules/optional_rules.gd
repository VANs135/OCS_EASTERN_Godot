extends RefCounted

## TTW 4.0 "Optional Rules"：4.1–4.4 整节都是可选规则，开不开记在 `state.optionalRules`，
## 由增援段的 `enable-campaign-optional-rule` 打开（4.1 另记苏军 +2 VP）。
## 4.1 需要剧本里真有对应增援批次（数据包条目 `optional: "4.1"`），所以可选清单由数据决定；
## 4.2/4.3/4.4 不依赖兵力表，故作为"无需兵力数据"的可选规则常备于清单，但要显式启用才生效。
## TTW 4.5 推荐的两条通规可选（21.2 比例损失、HR-7 炮兵因子）同样走这张开关表，
## 只在本剧本由玩家启用后生效，默认关闭。

const JANSEN := "4.2"
const BRIDGEHEAD := "4.3"
const MOUNTAIN := "4.4"
## OCS v4.3 §21.2：多军力单位按比例折战斗值，替代 9.11d 的减半。
const PROPORTIONAL_LOSS := "21.2"
## OCS House Rule HR-7（10.1）：炮兵可少打因子以省补给。
const ARTILLERY_FACTORS := "HR-7"
## 不需要额外兵力数据的可选规则号。
const NO_FORCE_RULES := [JANSEN, BRIDGEHEAD, MOUNTAIN, PROPORTIONAL_LOSS, ARTILLERY_FACTORS]
## 属于"开局前双方约定"的系列规则：只在第 1 回合的增援窗口给启用入口。
const SERIES_RULES := [PROPORTIONAL_LOSS, ARTILLERY_FACTORS]


static func enabled(state: Dictionary, rule: String) -> bool:
	var list: Variant = state.get("optionalRules", [])
	return list is Array and (list as Array).has(rule)


static func enable(state: Dictionary, rule: String) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var list: Array = (next.get("optionalRules", []) as Array).duplicate()
	if list.has(rule):
		return {"ok": false, "errorCode": "campaign_optional_enabled", "message": "可选规则 %s 已经启用" % rule}
	list.append(rule)
	next["optionalRules"] = list
	return {"ok": true, "value": next}