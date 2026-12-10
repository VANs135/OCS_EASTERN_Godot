extends RefCounted

const Result := preload("res://scripts/core/result.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")


## §1.1b：安全边缘格允许普通战斗，但拒绝敌方地面进入和超越。
static func safe_edge_refusal(facts: Dictionary) -> Variant:
	if facts.sourceSide == facts.side or not facts.openEdgeSource:
		return null
	if facts.operation in ["ground-entry", "overrun"]:
		return {"code": "smolensk:safe-edge", "message": "敌方地面单位不得进入或超越仍开放的边缘补给源"}
	return null


## §1.1c：印刷沼泽须同时有沼泽符号与底色。
static func is_swamp(has_symbol: bool, has_colored_background: bool) -> bool:
	return has_symbol and has_colored_background


## §1.2：路线和容量消耗由通规裁决，斯摩棱斯克提供轨距及当日总容量。
static func rail_policy(data: Dictionary, side: String, date: String) -> Dictionary:
	var capacity: Dictionary = data.railAfter if date >= data.railBoostDate else data.railBefore
	return {"capacity": capacity[side], "usableGauge": data.railGauge.usableBySide[side],
		"printedGauge": data.railGauge.printed}


## §2.1a：输入按补给源格逐条判定。南缘由地图的邻接关系给出，含奇数列的 .01。
## hex 用印刷 NN.NN 格号；column 与 southEdge 来自地图事实。
static func source_open(data: Dictionary, side: String, date: String, source: Dictionary) -> bool:
	if side != "soviet":
		return true
	if date >= data.sourceShutdown.entryL and data.entryL.has(source.hex):
		return false
	return not (date >= data.sourceShutdown.southSources and source.southEdge
		and int(source.column) <= int(data.entryEEastColumn))


## §1.3：永久环形工事不可降低，通常建造仍走通规。
static func hedgehog_reduce_refusal(facts: Dictionary) -> Variant:
	if facts.printedPermanent:
		return {"code": "smolensk:permanent-hedgehog", "message": "印刷防御线的永久环形工事不可降低"}
	return null


static func hedgehog_build_refusal(facts: Dictionary, data: Dictionary) -> Variant:
	if int(facts.targetLevel) > int(data.hedgehogMaxLevel):
		return {"code": "smolensk:hedgehog-level", "message": "环形工事最高一级"}
	return null


## §1.4：这里的盒指地图外空军基地与苏军边缘盒。
static func off_map_attack_refusal(facts: Dictionary) -> Variant:
	if facts.offMapBox:
		return {"code": "smolensk:off-map-combat", "message": "地图外盒内禁止战斗及轰炸"}
	return null


## §1.4a：rangeCost 加在边界至目标格的地图航程上。
static func air_box_policy(data: Dictionary, side: String) -> Dictionary:
	var edge := "west" if side == "axis" else "east"
	return {"edge": edge, "rangeCost": data.airBoxRangeCost[side], "unlimitedBasing": true,
		"freeRefit": true, "unlimitedRefit": true, "extraSupplyViaAirTransport": true}


## §1.4b：棋盘端必须是与该盒连接的开放补给源。MP 或 Rail Cap 的余额由通规检查。
static func edge_box_move(data: Dictionary, facts: Dictionary) -> Dictionary:
	if facts.side != "soviet" or not facts.groundUnit or not facts.ownPhase or facts.phase != Phase.MOVEMENT:
		return Result.failure("smolensk:edge-box-phase", "仅苏军地面单位可在本方移动阶段进出边缘盒")
	var connected_edge := ""
	match facts.box:
		"northeast": connected_edge = "north"
		"southeast": connected_edge = "south"
	if connected_edge == "" or not facts.openSovietSource or (
			not facts.edges.has("east") and not facts.edges.has(connected_edge)):
		return Result.failure("smolensk:edge-box-source", "该格不是与此边缘盒相连的开放苏军补给源")
	if facts.direction not in ["enter", "exit"]:
		return Result.failure("smolensk:edge-box-direction", "边缘盒操作须为进盒或出盒")
	var use_rail: bool = facts.useRail
	var entering: bool = facts.direction == "enter"
	return Result.success({"mp": 0 if use_rail else data.edgeBoxMp, "useRailCapacity": use_rail,
		"stop": entering, "freeFuelTokens": 0 if entering else Fuel.single_unit_tokens(),
		"traceForUnitsInBox": true, "supplyForUnitsOnMap": false})


## §1.5：首回合使用剧本天气，全程地况良好。
static func weather(data: Dictionary, first_turn: bool, starting_air: String, die: int) -> Dictionary:
	if first_turn:
		if starting_air not in ["normal", "limited"]:
			return Result.failure("smolensk:first-weather", "首回合须声明空军天气")
		return Result.success({"ground": "good", "air": starting_air, "rollUsed": false})
	if die < 1 or die > 6:
		return Result.failure("smolensk:weather-die", "天气须使用一颗六面骰")
	return Result.success({"ground": "good", "air": "limited" if die <= int(data.weatherLimitedMaxDie)
		else "normal", "rollUsed": true})
