extends RefCounted

## TTW 4.0 "Optional Rules"：4.1–4.4 都是可选规则，开不开记在 `state.optionalRules`，
## 由增援段的 `enable-campaign-optional-rule` 打开（4.1 另记苏军 +2 VP）。
## 4.1 需要剧本里真有对应增援批次（数据包条目 `optional: "4.1"`），所以可选清单由数据决定；
## 4.2 不依赖任何兵力表（只要求编队本身在图），故作为"无需兵力数据"的可选规则常备。
## 4.3（第聂伯桥头堡）与 4.4（山地 +1）目前仍按常开处理，未接开关。

const JANSEN := "4.2"
## 不需要额外兵力数据的可选规则号。
const NO_FORCE_RULES := [JANSEN]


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