extends RefCounted

## 条款：§13.3a、§13.3e、§13.3f（铁路运输）、§13.3b 运量、§13.3c 火车卸货格、§13.3d 铁路端头、§13.3g 铁路修理单位；§4.7a–§4.7c（运输当量）
## OCS 13.3a/e/f 铁路运输的纯算法（TS packages/series/src/rail-transport.ts）。
## 只算路线合法性、复线/运输破坏倍率与运力当量；登车、卸货、控制与 ZOC 事实由调用方给。

const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")

## 4.7a-c：RE 当量。步行单位移动力 1–6 时按 RE/2，其余按 RE。
static func transport_equivalent(cargo: Dictionary) -> float:
	var kind := str(cargo.get("kind", ""))
	if kind == "unit":
		var re := float(cargo.get("re", 0.0))
		var mobility := str(cargo.get("mobility", ""))
		var move_ma := float(cargo.get("moveMa", 0.0))
		return re / 2.0 if mobility == "leg" and move_ma >= 1.0 and move_ma <= 6.0 else re
	if kind == "sp":
		return float(cargo.get("amount", 0.0))
	if kind == "transportPoint":
		return float(cargo.get("size", 0.0))
	return 0.0


## 13.3a：运输破坏区整笔翻倍，全程复线减半；两者相乘且只作用一次。
static func capacity_factor(has_trainbusting: bool, entire_path_multitrack: bool) -> float:
	return (2.0 if has_trainbusting else 1.0) * (0.5 if entire_path_multitrack else 1.0)


static func capacity_cost(cargo: Array, has_trainbusting: bool, entire_path_multitrack: bool) -> Dictionary:
	var equivalent := 0.0
	for item: Dictionary in cargo:
		equivalent += transport_equivalent(item)
	var factor := capacity_factor(has_trainbusting, entire_path_multitrack)
	return {"equivalent": equivalent, "factor": factor, "cost": equivalent * factor}


## 4.5a-C / 13.3e–f / 13.3h：逐格检查轨距、敌战斗单位、控制阻断与敌 ZOC，
## 全程记录是否复线与是否触运输破坏区。登车/卸货资格不在本函数。
static func inspect_route(path: Array, board: Dictionary) -> Dictionary:
	if path.size() < 2:
		return {"ok": false, "reason": "rail-route-too-short"}
	var entire_multitrack := true
	var has_trainbusting := false
	for index: int in path.size():
		var hex := str(path[index])
		if index > 0:
			var from := str(path[index - 1])
			var edge: Dictionary = {}
			if from != hex:
				edge = board.get("edge").call(from, hex)
			if edge.is_empty():
				return {"ok": false, "reason": "rail-not-connected", "hex": hex}
			if edge.get("usableGauge") != true:
				return {"ok": false, "reason": "rail-wrong-gauge", "hex": hex}
			entire_multitrack = entire_multitrack and edge.get("multiTrack") == true
		if board.get("enemyCombatAt").call(hex):
			return {"ok": false, "reason": "rail-enemy-combat", "hex": hex}
		if board.get("controlBlocksAt").call(hex):
			return {"ok": false, "reason": "rail-control-blocked", "hex": hex}
		if board.get("rawEnemyZocAt").call(hex):
			return {"ok": false, "reason": "rail-enemy-zoc", "hex": hex}
		has_trainbusting = has_trainbusting or board.get("trainbustingAt").call(hex)
	return {"ok": true, "entirePathMultiTrack": entire_multitrack, "hasTrainbustingZone": has_trainbusting}
## 13.3b — 铁路运量只在移动阶段可用，且不能"保存"到下一个移动阶段。
static func capacity_usable_in(phase: String) -> bool:
	return phase == PhaseNames.MOVEMENT


static func capacity_carries_over() -> bool:
	return false


## 13.3c — 卸货格须同时满足：有村庄/城市/港口/工程指挥部、己方控制、通往补给源且无敌方 ZOC 的铁路路径。
static func train_unload_ok(has_node: bool, controlled: bool, rail_path_to_source_clear: bool) -> bool:
	return has_node and controlled and rail_path_to_source_clear


## 13.3c — 延补队的连接可算作这条路径的一段，但延补队不能用于移动货物。
static func extender_link_counts_for_trace() -> bool:
	return true


static func extender_link_counts_for_cargo() -> bool:
	return false


## 13.3g D — 移动阶段最多转换 4 格；当前 MA 不足 4 时取 MA。
static func rail_repair_conversions(move_ma: float) -> int:
	if move_ma < 0.0:
		return 0
	return mini(4, int(floor(move_ma)))


## 13.3g A — 不得"接力"：本阶段刚做过轨距转换的格，不能再用于铁路移动。
static func rail_repair_relay_ok(hex_converted_this_phase: bool) -> bool:
	return not hex_converted_this_phase


## 13.3g C — 铁路修理单位可在任意铁路格登车与卸货，不必是卸货格。
static func rail_repair_needs_unload_hex() -> bool:
	return false
