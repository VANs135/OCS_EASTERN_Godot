extends RefCounted

## Crimea v1.1 §§1.6、1.9h：护航航线与鱼雷机截击。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
## §1.6 / §1.9h：一方鱼雷机封锁的海上设施格（苏军 → F4.01 护航航线；轴军 → F47.01 海军释放点）。
const INTERDICTION_HEXES := {"soviet": "4.01", "axis": "47.01"}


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
	## §1.6「任何地面单位」：单位与运输点（TP 是地面单位）在苏军邻接港口前都不得出向撤离；仅 SP 不受限。
	if kind in ["unit", "transportPoint"] and direction == "out-of-crimea" \
			and facts.get("sovietAdjacentSevastopol") != true:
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


## §1.6 / §1.9h：该方鱼雷轰炸机唯一可封锁的海上设施格（无则空串）。
static func interdiction_hex(side: String) -> String:
	return str(INTERDICTION_HEXES.get(side, ""))


## 盘面 state.markers 中该方封锁标志是否在场（kind=="interdiction"、side、hex 均匹配）。
static func interdiction_active(markers: Variant, side: String) -> bool:
	var hex := interdiction_hex(side)
	if hex.is_empty() or not markers is Array:
		return false
	for raw: Variant in (markers as Array):
		if not raw is Dictionary:
			continue
		var marker: Dictionary = raw
		if str(marker.get("kind", "")) == "interdiction" and str(marker.get("side", "")) == side \
				and MapData.normalize_hex(str(marker.get("hex", ""))) == hex:
			return true
	return false


## §1.6 / §1.9h：封锁任务的专规拒绝（年代、鱼雷机、目标格）；非封锁任务返回 null。
static func interdiction_refusal(facts: Dictionary) -> Variant:
	if str(facts.get("kind", "")) != "interdiction":
		return null
	if str(facts.get("era", "")) != "1943-44":
		return {"code": "crimea:convoy-interdiction", "message": "护航封锁只在 1943–44 年剧本可用"}
	if facts.get("torpedo") != true:
		return {"code": "crimea:convoy-interdiction", "message": "1.9h：只有鱼雷轰炸机可执行封锁任务"}
	var side := str(facts.get("side", ""))
	if side != "soviet" and side != "axis":
		return {"code": "crimea:convoy-interdiction", "message": "封锁任务须由苏军或轴心国执行"}
	if interdiction_target(side, true, str(facts.get("target", "")), true) == "":
		var who := "苏联" if side == "soviet" else "德国"
		return {"code": "crimea:convoy-interdiction",
			"message": "1.6 / 1.9h：%s鱼雷轰炸机只能封锁 F%s" % [who, interdiction_hex(side)]}
	return null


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
