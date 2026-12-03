extends RefCounted

## Crimea v1.1 §§1.3c、1.5、1.8。配额与架桥台账按游戏回合计。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")


static func novorossiysk(facts: Dictionary) -> Dictionary:
	var gate := MapData.normalize_hex(str(facts.get("gateway", "")))
	if facts.get("side") != "soviet" or facts.get("phase") != Phase.MOVEMENT \
			or facts.get("direction") not in ["enter", "leave"] or gate not in ["58.00", "59.01"]:
		return Result.failure("crimea:novorossiysk-access", "只能在苏方移动段经指定格进出新罗西斯克")
	var rail: bool = facts.get("byRail") == true
	if rail and facts.get("routeValidated") != true:
		return Result.failure("crimea:novorossiysk-rail", "进出地图外盒须先校验苏轨线路")
	return Result.success({"mp": 0 if rail else 1, "requiresDetrainable": false,
		"stopMovement": facts.direction == "enter", "individualFuelCostT": 0 if facts.direction == "leave" else null})


static func sivash_cross(facts: Dictionary, ledger: Dictionary) -> Dictionary:
	var turn := int(facts.get("turn", 0))
	var re := float(facts.get("re", 0))
	var id := str(facts.get("unitId", ""))
	var operation := str(facts.get("operation", ""))
	if turn < 1 or int(ledger.get("turn", 0)) > turn or not is_finite(re) or re <= 0 or id.is_empty() \
			or operation not in ["move", "attack"] or facts.get("era") != "1943-44" or facts.get("side") != "soviet" \
			or facts.get("validSivashEdge") != true or facts.get("eligibleUnitType") != true \
			or facts.get("mobility") != "leg" or facts.get("destinationInTrace") != true \
			or (operation == "move" and facts.get("mode") != "move"):
		return Result.failure("crimea:sivash-crossing", "该单位不满足锡瓦什跨越的格边、兵种、模式或补给条件")
	var active := ledger if int(ledger.get("turn", 0)) == turn else {}
	var usage: Dictionary = active.get("usage", {}).duplicate()
	var key := "%s:%s" % [id, operation]
	var used := float(active.get("usedRE", 0))
	if usage.has(key) or used + re > 6:
		return Result.failure("crimea:sivash-cap", "该行动已登记或本回合超过 6 RE 锡瓦什配额")
	usage[key] = re
	return Result.success({"ledger": {"turn": turn, "usage": usage, "usedRE": used + re},
		"movementCost": "all" if operation == "move" else null,
		"combatFactor": 0.25 if operation == "attack" else 1.0})


## pontoonStation 由单位与驻地版本构成，移动后变更。一个格边每回合只结算一次。
static func sivash_bridge(facts: Dictionary, previous: Dictionary, available_from: String) -> Dictionary:
	var turn := int(facts.get("turn", 0))
	var edge := str(facts.get("edgeKey", ""))
	var station := str(facts.get("pontoonStation", ""))
	if turn < 1 or turn != int(previous.get("turn", turn - 1)) + 1 or edge.is_empty():
		return Result.failure("crimea:sivash-bridge-turn", "浮桥沿单一格边按连续回合推进")
	var same: bool = previous.get("edgeKey") == edge and previous.get("pontoonStation") == station
	var count := int(previous.get("completed", 0)) if same else 0
	var available: bool = str(facts.get("date", "")) >= available_from and not station.is_empty() \
		and facts.get("validSivashEdge") == true and facts.get("sovietPontoonCombatFace") == true
	var controlled: bool = facts.get("bothBanksSoviet") == true
	var open: bool = available and controlled and count >= 9
	if not available:
		count = 0
	elif controlled:
		count = mini(9, count + 1)
	return Result.success({"turn": turn, "edgeKey": edge, "pontoonStation": station,
		"completed": count, "open": open})
