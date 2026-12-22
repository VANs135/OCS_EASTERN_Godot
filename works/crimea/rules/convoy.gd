extends RefCounted

## Crimea v1.1 §§1.6、1.9h：护航航线与鱼雷机截击。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")


static func sail(facts: Dictionary, ledger: Dictionary) -> Dictionary:
	var direction := str(facts.get("direction", ""))
	var turn := int(facts.get("turn", 0))
	var tokens := int(facts.get("tokens", 0))
	var kind := str(facts.get("kind", ""))
	var ground: bool = kind == "unit"
	var re := float(facts.get("re", 0)) if kind in ["unit", "transportPoint"] else tokens / 4.0
	if turn < 1 or int(ledger.get("turn", 0)) > turn or direction not in ["into-crimea", "out-of-crimea"] \
			or facts.get("side") != "axis" or facts.get("phase") != Phase.MOVEMENT \
			or facts.get("era") != "1943-44" or facts.get("operation", "transport") != "transport" \
			or facts.get("fromTerminusAtPhaseStart") != true or facts.get("sevastopolControl") != "axis" \
			or kind not in ["unit", "supply", "transportPoint"] or not is_finite(re) or re <= 0 \
			or (ground and facts.get("mode") != "move"):
		return Result.failure("crimea:convoy-context", "护航运输须在轴方移动阶段从航线端点发运")
	if facts.get("sevastopolEnemyZoc") == true and facts.get("sevastopolZocNegated") != true:
		return Result.failure("crimea:convoy-zoc", "塞瓦斯托波尔处于未抵消的敌方 ZOC，护航路线不可运作")
	if ground and direction == "out-of-crimea" and facts.get("sovietAdjacentSevastopol") != true:
		return Result.failure("crimea:convoy-evacuation", "苏方单位邻接港口前不可用护航航线撤出地面单位")
	var usage: Dictionary = ledger.get("usage", {}).duplicate() if int(ledger.get("turn", 0)) == turn else {}
	var used := float(usage.get(direction, 0)) + re
	if used > 2:
		return Result.failure("crimea:convoy-cap", "每方向护航运输上限为 2 RE 或同等补给")
	usage[direction] = used
	return Result.success({"ledger": {"turn": turn, "usage": usage}, "stopMovement": true,
		"ignoresSevastopolEnemyZoc": true})


static func interdiction_target(side: String, torpedo: bool, hex: String, within_range: bool) -> String:
	if not torpedo or not within_range:
		return ""
	var cell := MapData.normalize_hex(hex)
	if side == "soviet" and cell == "4.01":
		return "convoy"
	if side == "axis" and cell == "47.01":
		return "soviet-sea-cap"
	return ""


static func losses(tokens: int, step_dice: Array, interdicted: bool) -> Dictionary:
	if tokens < 0:
		return Result.failure("crimea:convoy-cargo", "补给以非负整数 T 计")
	var lost := 0
	if interdicted:
		for die: Variant in step_dice:
			if not die is int or die < 1 or die > 6:
				return Result.failure("crimea:convoy-dice", "每个运送中的地面步使用一枚 1D6")
			lost += int(die <= 2)
	return Result.success({"tokensLost": ceili(tokens / 2.0) if interdicted else 0, "stepsLost": lost})
