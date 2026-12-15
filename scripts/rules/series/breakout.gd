extends RefCounted

## OCS v4.3 §12.8e — 突围资格（作品/剧本中立）。
## 参照斯摩棱斯克 `canAttemptBreakout`：只判通规前提；是否允许突围由剧本覆盖层决定。

## 无追溯补给、印刷 MA ≥ 1 的战斗单位才能突围；发现断补的第一回合免除路径与 15 格条件，
## 并额外允许**运输点数**突围（12.8e）；其他非战斗单位（HQ、基地等）不在此列。
## 轮式单位在非第一回合还要求路径上没有未被抵消的 EZOC。
static func can_attempt(facts: Dictionary) -> bool:
	if bool(facts.get("hasTraceSupply", false)):
		return false
	var first_turn := bool(facts.get("isFirstTurnOutOfSupply", false))
	var transport_point := bool(facts.get("isTransportPoint", false))
	# 运输点数不是战斗单位、也没有印刷 MA，12.8e 只在断补首回合单独放行。
	if not transport_point and int(facts.get("baseMA", 0)) < 1:
		return false
	if not bool(facts.get("isCombatUnit", false)):
		if not first_turn or not transport_point:
			return false
	if first_turn:
		return true
	if not bool(facts.get("hasPathToSuppliedUnit", false)):
		return false
	if not bool(facts.get("within15HexesOfSuppliedUnit", false)):
		return false
	if str(facts.get("moveClass", "")) == "wheel" and bool(facts.get("pathHasUnnegatedEZOC", false)):
		return false
	return true
