extends RefCounted

## Crimea v1.1 §1.4a–b 与勘误：永久渡轮、每条航线运量和自然水道追溯。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
const TAMAN := "48.08"
const WEST_BANKS := ["45.10", "44.09"]
const UNIT_LIMIT := 2
const CARGO_KINDS := ["unit", "supply", "transportPoint"]
## 地图印刷渡轮虚线经过的中间格（按格心读图核对，不含两端 terminus）。
## 键为西岸端点格；两条航线都经 47.09，塔曼—卡梅什布伦另经 46.08、45.09。
const ROUTE_HEXES := {
	"45.10": ["47.09", "46.09"],
	"44.09": ["47.09", "46.08", "45.09"],
}


static func empty_ledger(turn: int) -> Dictionary:
	return {"turn": turn, "routes": {}, "supplyReceivedT": {}}


## 出入口事实由盘面提供。跨河前须位于端点且未移动，成功后由调用方停止该次移动。
## ledger 以整回合为周期。两条船各记单位数与 SP 方向；接收港累计 SP 单独记。
## 运输点占一个名额。通过 supplyT 声明的随载 SP 也受接收港容量和运输方向限制。
static func ferry(facts: Dictionary, ledger: Dictionary) -> Dictionary:
	var from := MapData.normalize_hex(str(facts.get("from", "")))
	var to := MapData.normalize_hex(str(facts.get("to", "")))
	var bank := _west_bank(from, to)
	if bank.is_empty():
		return Result.failure("crimea:kerch-endpoints", "只能经塔曼与刻赤或卡梅什布伦间的印刷渡轮")
	if facts.get("phase") != Phase.MOVEMENT or facts.get("operation", "transport") != "transport":
		return Result.failure("crimea:kerch-phase", "刻赤渡轮仅用于移动阶段的运输")
	if facts.get("frozen") == true:
		return Result.failure("crimea:kerch-ice", "海峡结冰时渡轮停用")
	if facts.get("blockedTerminus") == true:
		return Result.failure("crimea:kerch-terminus", "端点被敌占或处于未抵消的敌方控制区")
	if facts.get("startsAtTerminus") != true or facts.get("movedBefore") == true:
		return Result.failure("crimea:kerch-start", "货载须从端点开始移动")
	if not facts.get("turn") is int or facts.turn <= 0 or ledger.get("turn") != facts.turn \
			or not ledger.get("routes") is Dictionary or not ledger.get("supplyReceivedT") is Dictionary:
		return Result.failure("crimea:kerch-ledger", "渡轮台账与当前回合不符")
	var kind: Variant = facts.get("kind")
	if kind not in CARGO_KINDS:
		return Result.failure("crimea:kerch-cargo", "渡轮货载须为单个单位、运输点或以 T 为单位的补给")
	var old: Dictionary = ledger.routes.get(bank, {"units": 0, "supplyFrom": ""})
	var route := old.duplicate()
	var next := ledger.duplicate(true)
	if kind != "supply":
		if kind == "unit" and (facts.get("mode") != "move" or facts.get("frontHq") == true):
			return Result.failure("crimea:kerch-unit", "单位须为移动模式，苏方方面军 HQ 不可乘渡轮")
		if int(old.units) >= UNIT_LIMIT:
			return Result.failure("crimea:kerch-unit-cap", "该渡轮本回合的两个单位名额已用完")
		route.units += 1
	var tokens: Variant = facts.get("supplyT", 0) if kind != "unit" else 0
	if not tokens is int or tokens < 0 or (kind == "supply" and tokens == 0):
		return Result.failure("crimea:kerch-supply", "补给量须按整数 T 提供")
	if tokens > 0:
		var capacity: Variant = facts.get("receivingCapacityT")
		if not capacity is int or capacity < 0:
			return Result.failure("crimea:kerch-supply", "接收港容量须按整数 T 提供")
		if old.supplyFrom != "" and old.supplyFrom != from:
			return Result.failure("crimea:kerch-direction", "同一渡轮的补给在一个回合只能单向渡运")
		var received: int = ledger.supplyReceivedT.get(to, 0)
		if received + tokens > capacity:
			return Result.failure("crimea:kerch-port-cap", "渡运补给超过接收港容量")
		route.supplyFrom = from
		next.supplyReceivedT[to] = received + tokens
	next.routes[bank] = route
	return Result.success({"ledger": next, "from": from, "to": to, "stopMovement": true,
		"riskRoll": facts.get("lineEnemyZoc") == true, "usesPortCapacity": false})


## 由回合机在航线受 EZOC 时按货载掷骰。运输点的 tokens 表示运输容量，以 T 计。
static func line_loss(kind: String, tokens: int, roll: int) -> Dictionary:
	if roll < 1 or roll > 6 or kind not in CARGO_KINDS or tokens < 0:
		return Result.failure("crimea:kerch-risk-roll", "渡轮风险须提供有效的货载和 1D6")
	return Result.success({"steps": 1 if kind == "unit" and roll >= 4 else 0,
		"tokens": floori(tokens / 2.0) if kind != "unit" and roll >= 4 else 0})


## §1.4b 只接塔曼—刻赤铁路。海峡线上的 EZOC 不切断这条追溯边。
static func rail_trace_open(frozen: bool, rail_connected: bool) -> bool:
	return not frozen and rail_connected


static func route_hexes(from: String, to: String) -> Array:
	var bank := _west_bank(MapData.normalize_hex(from), MapData.normalize_hex(to))
	if bank.is_empty():
		return []
	return (ROUTE_HEXES.get(bank, []) as Array).duplicate()


static func _west_bank(from: String, to: String) -> String:
	if from == TAMAN and WEST_BANKS.has(to):
		return to
	if to == TAMAN and WEST_BANKS.has(from):
		return from
	return ""
