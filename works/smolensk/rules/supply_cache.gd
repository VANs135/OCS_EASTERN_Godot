extends RefCounted

## Smolensk Living Rules §1.7 / OCS §21.10。盘面核对投递范围后传入符合条件的 HQ。
const Result := preload("res://scripts/core/result.gd")
const Barrage := preload("res://scripts/rules/series/barrage_resolution.gd")


## 火力不足时沿同一张通规表降列。先花整枚缓存，再付缺口，缓存溢出不返还。
static func shells(table: Dictionary, strength: float, markers: int, held: int, sp_available: int,
		marker_value: int, uses_hq_throw: bool) -> Dictionary:
	if markers < 0 or markers > held or sp_available < 0 or marker_value <= 0 \
			or (markers > 0 and not uses_hq_throw):
		return Result.failure("smolensk:supply-cache-shells", "缓存只可用于友方 HQ 投递的炮击，且不能超出库存")
	var initial := Barrage.column(table, strength)
	if not initial.ok:
		return initial
	var face := markers * marker_value
	var column: int = int(initial.value.initialColumn)
	while column >= 0:
		var cost := int(table.costs[column])
		if cost > 0 and cost <= face + sp_available:
			var paid := mini(cost, face)
			return Result.success({"initialColumn": initial.value.initialColumn, "affordableColumn": column,
				"markersSpent": markers, "shellsPaidT": paid, "wasteT": face - paid, "spT": cost - paid})
		column -= 1
	return Result.failure("smolensk:supply-cache-cost", "缓存与可用补给不足以结算任何炮击列")
